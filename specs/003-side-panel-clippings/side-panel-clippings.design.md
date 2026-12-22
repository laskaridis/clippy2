# List the current page's clippings in the side panel

## References

* [Side panel clippings spec](side-panel-clippings.spec.md)
* [Architecture](../../docs/ARCHITECTURE.md) and [testing guide](../../docs/TESTING.md)
* [Domain context](../../CONTEXT.md) and [ubiquitous language](../../LANGUAGE.md)
* ADRs: [extension security](../../docs/adrs/2026-11-06-extension-security.md),
  [REST web APIs](../../docs/adrs/2026-11-06-use-rest-web-apis.md),
  [plain JavaScript extensions](../../docs/adrs/2026-12-08-use-plain-javascript-for-extensions.md)
* [Chrome extension README](../../extensions/chrome/README.md)

## Key architectural drivers

* **Privacy (US-004):** page URLs leave the browser only to find clippings, and the Web App neither logs nor stores
  them. This decides when the panel may send a URL and how the API refuses a request.
* **Overlapping events (US-003):** tab switches, navigation, saved clips, focus and "Load more" can overlap. Each piece
  of state needs one owner, and late answers need one rule.
* **Stable paging (AC-014):** clippings can be added or deleted between two pages, so a position cannot be a count.
* **Session cookie authentication ([ADR][extension-security-adr]):** the new `GET` follows the existing `Origin` and
  cookie rules. The extension still has no login of its own.
* **Untrusted text (AC-006):** clipping text is only ever written to the page as text.

## Key decisions and trade-offs

- **Cursor paging.** The API returns an opaque `next_cursor` that identifies the last returned clipping by clipped-at
  time and id, the existing list order. It must carry the full microsecond precision of the database, because the JSON
  form of a time has only milliseconds and would repeat or skip clippings. It must also work after that clipping is
  deleted.
- **The page rule is applied to stored URLs in the query.** Both sides are compared as exact strings after removing the
  fragment, with no other normalisation. There is no new column or index. The query is limited to one user's clippings,
  and long URLs would not fit in a B-tree index.
- **The API always answers in JSON.** Today a logged-out request without `Accept: application/json` gets Devise's
  redirect, which also stores the requested path, including the page URL, in the session cookie. That breaks AC-028 and
  AC-029, so the clippings `GET` must answer `401` in JSON whatever the `Accept` header.
- **The extension is split by where its code runs.** `background/` holds the service worker, which runs when the user
  clips. `sidepanel/` holds the panel, which runs while it is open. `shared/` holds what both use. The two parts never
  import from each other, `shared/` imports from neither, and they communicate only through `shared/last-clip.js`.
- **The side panel is a container, with one clippings component per page.** It owns what any content would need, the
  login and the current page. The component loads and draws itself. When the page changes, the side panel throws it away
  and creates a new one, so late answers for a previous page reach nothing the user can see. There is no general
  mechanism for adding other components.
- **The side panel checks the login only when it does not know it.** It asks `GET /api/v1/session`, which carries no
  page URL, when it opens, on focus while it shows "Log in", and before any other load while the login is still unknown.
  Once it is known to be logged in, it asks for clippings directly and a `401` means logged out. While "Log in" is
  shown, tab and URL changes send nothing.
  Pages that are not `http` or `https` never cause a clippings request. Moving to one while logged in shows the empty
  message without any request, and focusing the panel there makes the side panel check only the session.
- **One rule for failures.** If at least one clipping is listed, a failed request leaves the list alone, and only a
  failed "Load more" adds a message. If none is listed, "Clippy could not be reached." replaces the content. This
  settles AC-010 against AC-024 when a focus refresh fails while the empty message is shown. AC-010 wins, in line with
  the spec's assumption that "clippings already listed stay". The panel shows the same message for `failed` and
  `unreachable`, as AC-010 and AC-015 ask.
- **Late answers.** The side panel ignores a logout reported by a component it has thrown away. Within a component, any
  answer is dropped if a later request was already answered with a `401`. Beyond that, the two kinds of request differ:
  - A load of the newest page is dropped only if a later load of the newest page has already succeeded. A "Load more"
    answer never discards it, and neither does a failed request.
  - A "Load more" answer is dropped only if the list it extends has been replaced. A refresh that finds nothing changed
    does not replace the list.
- **A refresh compares newest pages.** The component keeps the newest page as last loaded and compares it with the
  refreshed one by clipping ids and `nextCursor`. If they are equal, nothing is redrawn, so expanded texts, clippings
  added by "Load more" and clicks in progress survive. A saved clip always changes the newest page, so the same refresh
  serves focus and saved clips.

## Alternatives considered

- **Paging by page number, as the Web App's list does:** rejected. A clipping added or deleted between two loads shifts
  every later page, which breaks AC-014.
- **Telling the panel about clips with `chrome.runtime.sendMessage`:** rejected. The message is lost when no panel is
  open, so failures would still need storage.
- **Keeping all modules in `lib/`:** rejected. It hides which part of the extension a module belongs to, and nothing
  stops the two parts from depending on each other.
- **Throwing errors from the Clippy API:** rejected. Being logged out or offline is an ordinary outcome here, and a type
  checked result makes each caller deal with it, while a forgotten `catch` would go unnoticed.
- **Testing `Clippings` only with Playwright:** it needs no new dependency, but rejected. It is slower, needs the web
  app and PostgreSQL running, and is not part of `make chrome:check`.
- **Separating the panel's state from its drawing:** it avoids `jsdom`, but rejected. Both change for the same reasons,
  so it would split one component over two modules.
- **Separate modules for the page and for tab tracking:** rejected. Only the side panel needs them, and they are small.
- **Letting the service worker track tabs and push pages to the panel:** rejected. It would run while the panel is
  closed and would have to map windows to panels. Each panel can observe its own window.

## Component interactions

How the side panel shows the current page's clippings to a logged-in user. Failures and late answers follow the rules
above.

```mermaid
sequenceDiagram
    actor User
    participant Panel as sidepanel.js
    participant List as clippings.js
    participant Api as api.js
    participant Web as Web API

    User->>Panel: Opens the panel, switches tab or navigates
    Panel->>List: new Clippings for the current page
    List->>Api: listClippings(url)
    Api->>Web: GET /api/v1/clippings
    Web-->>Api: Newest 20 and next_cursor
    Api-->>List: clippings and nextCursor
    List-->>User: Shows the clippings

    opt User clicks "Load more"
        List->>Api: listClippings(url, cursor)
        Api-->>List: Next 20 clippings
        List-->>User: Adds them below the list
    end

    opt A clip from this page is saved, or the panel regains focus
        Panel->>List: refresh()
        List->>Api: listClippings(url)
        Api-->>List: Newest 20 clippings
        List-->>User: Redraws the list if it changed
    end
```

How a clip is saved and reaches an open side panel.

```mermaid
sequenceDiagram
    actor User
    participant Clip as clip.js
    participant Api as api.js
    participant Web as Web API
    participant Last as last-clip.js
    participant Panel as sidepanel.js

    User->>Clip: Clicks "Clip to Clippy"
    Clip->>Api: createClipping(text, url, title)
    Api->>Web: POST /api/v1/clippings
    Web-->>Api: Saved
    Api-->>Clip: Success
    Clip-->>User: Shows ✓ on the toolbar icon
    Clip->>Last: saveLastClip(saved, url)
    Last->>Panel: The last clip changed
    Panel-->>User: Refreshes the clippings, if the clip is from the current page
```

## Module changes

### Web API (web)

**Responsibility:** Lets the extension create clippings, list a page's clippings and check the login.

**Collaborators:**

- Clipping model: owns the "same page" rule, the order and the position in the list, always through
  `current_user.clippings`.
- Devise: authenticates the request.

**Interfaces:**

- `GET /api/v1/clippings`, described under API changes. Existing endpoints are unchanged.

### New extension structure

```
extensions/chrome/
├── background/             Runs when the user clips
│   ├── service-worker.js   Entry point, connects Chrome events
│   ├── menu.js             The "Clip to Clippy" menu item
│   ├── clip.js             Reads the selection, saves it and reports the outcome
│   └── notifications.js    The failure notification and its click
├── sidepanel/              Runs while the panel is open
│   ├── sidepanel.html
│   ├── sidepanel.js        Container for the login, the current page and the last clip failure
│   └── clippings.js        The current page's clippings
├── shared/                 Used by both
│   ├── api.js              All calls to the Web API
│   ├── last-clip.js        The outcome of the last clip
│   ├── failure-messages.js What the user is told for each failure reason
│   └── badge.js            The badge on the toolbar icon
├── config.js
└── manifest.json
```

| Today | Becomes |
| --- | --- |
| `clippy.js` | `background/service-worker.js` |
| `lib/menu.js` | `background/menu.js`, unchanged |
| `lib/clip.js` | `background/clip.js`, without the HTTP call |
| `lib/notify.js` | `background/notifications.js`, without the reasons and their messages |
| `sidepanel.html`, `sidepanel.js` | The same names in `sidepanel/` |
| `lib/session.js` | `checkSession` in `shared/api.js` |
| `lib/last-failure.js` | `shared/last-clip.js`, which also covers saved clips |
| `lib/badge.js` | `shared/badge.js`, unchanged |

`lib/` goes away. Unit tests stay in `test/` and are named after the module they test. `manifest.json` points to the new
paths and gains the `tabs` permission. `package.json` gains `jsdom`.

"Load more" repeats the request from inside `clippings.js` with the cursor. On focus or a saved clip, `sidepanel.js`
calls `refresh()`, which loads the newest page again.

### Clip (`background/clip.js`)

**Responsibility:** Performs one clip, from the selected text to the reported outcome.

**Collaborators:**

- `background/service-worker.js`: its only caller, on a click on "Clip to Clippy".
- `shared/api.js`: saves the clipping.
- `shared/badge.js`, `background/notifications.js` and `shared/last-clip.js`: report the outcome.

**Interfaces:**

- `clipSelection(deps, info, tab)`: unchanged, except that `deps` holds the Clippy API instead of `fetch`.

### Clippy API (`shared/api.js`, new)

**Responsibility:** Is the extension's only way to call the Web API, and hides how the two communicate.

**Collaborators:**

- Web API: the endpoints under `/api/v1`, called with the session cookie through an injected `fetch`.
- `background/clip.js`: creates clippings.
- `sidepanel/sidepanel.js`: checks the login.
- `sidepanel/clippings.js`: lists clippings.

**Interfaces:**

- `createClippyApi(fetch)`: returns the Clippy API with the operations below.
- `checkSession()`: tells whether the user is logged in.
- `createClipping({ text, url, title })`: saves a clipping.
- `listClippings({ url, cursor })`: returns up to 20 `clippings` of the page, each with `id` and `text`, and
  `nextCursor`, which is null when there are no older ones. Without `cursor` it returns the newest.

Each operation returns either success or one of these reasons. Only `createClipping` can return `blank` or `too_long`.

| Reason | Meaning |
| --- | --- |
| `unauthenticated` | The Web API answered `401`. |
| `unreachable` | No answer arrived, because `fetch` was rejected. |
| `blank`, `too_long` | The Web API answered `422` with that error for the text. |
| `failed` | The operation did not succeed for any other reason, such as `400`, `403`, `500` or a malformed answer. |

- The returned promises never reject because of the network or an answer. Callers handle failures in the same way as
  results.
- A reason says why the operation did not succeed. The caller decides what that means to the user, because the same
  answer means different things for different operations.
- Callers never see a `Response`, a status code, a header or the API's JSON names, such as `next_cursor`.
- It has no user messages, retries, timeouts or caching. It sends `url` as given. The side panel has already
  removed the fragment.

### Last clip (`shared/last-clip.js`, new)

**Responsibility:** Remembers how the last clip went, and tells an open side panel when that changes. It does not clip.

**Collaborators:**

- `background/clip.js`: writes the outcome of every clip.
- `sidepanel/sidepanel.js`: reads it on opening and listens for changes.
- `chrome.storage.session`: keeps the record until the browser closes.

**Interfaces:**

- `saveLastClip(storage, outcome)`: records the outcome under a new id. The outcome is either saved, with the page's
  `url`, or not saved, with the `reason`.
- `findLastClip(storage)`: returns the last clip, if there is one.
- `onLastClipChange(storage, listener)`: calls `listener` with the last clip each time one is recorded.

| Last clip | Side panel |
| --- | --- |
| Saved, from the current page | Refreshes the clippings and hides any earlier failure |
| Saved, from the current page, while "Log in" is shown | Shows the clippings, because the user must be logged in |
| Saved, from another page | Only hides any earlier failure |
| Failed | Leaves the clippings alone and shows why above them |

### Failure messages (`shared/failure-messages.js`, new)

**Responsibility:** Says in words why a clip was not saved.

**Interfaces:**

- `describeFailureReason(reason)`: moved from `lib/notify.js` with its texts unchanged.

**Scope of change and rationale:**

- The notification and the side panel show the same messages, and `sidepanel/` may not import from `background/`.

### Side panel (`sidepanel/sidepanel.js` and `sidepanel/sidepanel.html`)

**Responsibility:** Is the container the user opens. It owns the login, the last clip failure and which page is current.

**Collaborators:**

- `shared/api.js`: checks the login.
- `sidepanel/clippings.js`: shows the current page's clippings.
- `shared/last-clip.js` and `shared/failure-messages.js`: how the last clip went, and in which words.
- `shared/badge.js`: clears the badge when the panel opens, as today.
- `chrome.tabs`: the active tab, its activation and its URL updates, which need the `tabs` permission.

**Interfaces:**

- None. It is an entry point that reacts to tab events, window focus and saved clips.
- It turns every URL it receives into a page, which is the URL without its fragment, or `null` when it is not `http` or
  `https`. Only that value is compared or passed on.
- It reads the active tab again on every tab event, with `chrome.tabs.query({ active: true, currentWindow: true })`, and
  does nothing unless the page differs. This covers switching, navigating, closing tabs and other windows' events
  without tracking tab or window ids.

### Clippings (`sidepanel/clippings.js`, new)

**Responsibility:** Loads and draws the clippings of one page.

**Collaborators:**

- `shared/api.js`: lists clippings.
- `sidepanel/sidepanel.js`: its only consumer.

**Interfaces:**

- `new Clippings({ api, url, onLoggedOut })`: starts loading the clippings of the page at `url`. A null `url` shows the
  empty message without a request.
- `element`: the DOM element that shows the clippings. The side panel puts it on the page.
- `refresh()`: loads the newest clippings again, and redraws only if something changed.
- `onLoggedOut` is called when the Web API answers that the user is logged out. The component never draws "Log in".
- "Show more" and "Load more" are buttons inside the component and are not published.

## API changes

`GET /api/v1/clippings`

| Aspect | Contract |
| --- | --- |
| `url` parameter | Required. The page URL. A fragment, if present, is ignored. |
| `cursor` parameter | Optional. The `next_cursor` of the previous answer. Opaque to clients. |
| `200` | `{ "clippings": [...], "next_cursor": "<string>" or null }`, at most 20, newest first. |
| Each clipping | The same fields as the `POST` answer: `id`, `text`, `url`, `title`, `host`, `clipped_at`. |
| `next_cursor` | `null` when no older clippings exist. |
| `400` | `{ "error": "bad_request" }` if `url` is missing, blank or not a string, or `cursor` is malformed. |
| `401` | JSON, never a redirect, whatever the `Accept` header. |
| `403` | `{ "error": "forbidden_origin" }` for a foreign `Origin`, checked before the login. No `Origin` is accepted. |

The extension gains the `tabs` permission. `activeTab` stays.

## Schema changes

None.

## Key risks and uncertainties

- **Following tabs from the real side panel.** Checked on 2026-12-22 with a throwaway extension in Playwright's
  Chromium. With `tabs`, two real side panels in two windows each saw their own window's active tab, including tab
  switches, closed tabs and `history.pushState`. Without `tabs`, URLs were missing.
- **Tests that pass without the `tabs` permission.** `host_permissions` already reveals the URLs of
  `http://localhost:3000` tabs. Tests that prove the panel follows tabs must use another origin, such as the
  `http://127.0.0.1:4000/e2e/` pages that `e2e/fixtures.js` already serves.
- **The notification icon after moving the service worker.** Its path is relative today, and Chrome resolves it against
  the service worker's folder. Checked on 2026-12-22: from `background/`, `icons/icon-128.png` fails and no notification
  is shown, while `/icons/icon-128.png` works. The e2e tests clip from a page at the root, so they would not notice.
- **Checks that silently skip moved files.** `tsconfig.json` and `eslint.config.js` name `lib` and `lib/menu.js`.
  Without an update, the type check would pass without looking at the new folders.
- **The panel is a tab in e2e tests.** When it is in front, the current page is the panel itself, which is not `http`.
  Tests must bring a web page's tab to the front and leave the panel in the background of the same window. The check
  above confirmed that `bringToFront()` triggers the tab events.

[extension-security-adr]: ../../docs/adrs/2026-11-06-extension-security.md
