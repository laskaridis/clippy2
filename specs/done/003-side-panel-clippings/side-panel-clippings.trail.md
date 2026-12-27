# Audit trail: clippings for the current page in the side panel

## TASK-001 A client can page through the user's clippings of one page with `GET /api/v1/clippings`

- **Outcome:** completed
- **Date:** 2026-12-22
- **Branch:** side-panel-clippings

### Test scenarios

Specs are in `web/spec/requests/api/v1/`. "Listing" is `listing_clippings_spec.rb` and "access" is
`listing_clippings_access_spec.rb`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| Newest 20 first, same fields as `POST`, `next_cursor` null for 20 and a string for 21 | AC-012 | listing, "the answer" | pass |
| Fragments are ignored, other URL differences are not | AC-002 | listing, "the page includes" and "the page excludes" | pass |
| Another user's clippings are never listed, with or without their cursor | AC-003 | listing, "another user's clippings of the page" | pass |
| Paging neither repeats nor skips with equal times, additions and deletions | AC-014 | listing, "lists every clipping of the page once" and "when clippings change" | pass |
| A missing `url`, and a blank or non-string `url` or `cursor`, answer `400` | Design, API changes | listing, "a malformed request" | pass |
| Without a valid login the answer is a JSON `401` and the session keeps no trace of the URL | AC-028, AC-029 | access, "without a login" and "with a login that ended" | pass |
| A foreign `Origin` answers `403`, a missing one is accepted | AC-029 | access, foreign `Origin` groups | pass |
| The page URL is in neither the logged path nor the logged parameters | AC-028 | access, "keeps the page URL out of the log" | pass |

### Files changed

| Path | Reason |
| --- | --- |
| `web/config/routes.rb` | Adds the endpoint. |
| `web/app/controllers/api/v1/clippings_controller.rb` | Lists clippings, and answers bad requests and refusals in JSON. |
| `web/app/models/clipping.rb` | Owns the page rule, the order and the cursor. |
| `web/config/initializers/filter_parameter_logging.rb` | Filters page URLs from the log. |
| `web/spec/requests/api/v1/listing_clippings*_spec.rb` | Prove the contract and its privacy rules. |
| `docs/adrs/2026-11-06-extension-security.md` | Amendment for the new `GET`. |
| `docs/ARCHITECTURE.md`, `LANGUAGE.md` | Describe the endpoint. |

### Assumptions made

- A blank `cursor`, a NUL byte and invalid UTF-8 answer `400`. Rationale: they are malformed, and PostgreSQL would
  otherwise fail with a `500`. A `cursor` that is not a number is not refused, and usually lists nothing. Rationale:
  decided in the PR review, because the extension only sends cursors the API issued.
- The cursor is the id of the last listed clipping, neither signed nor tied to a user. Rationale: decided in the PR
  review. Ids follow the clipped-at time, and the query is already limited to the user's clippings.
- The JSON `401` is forced in the routes for every `/api/v1` endpoint. Rationale: decided in the PR review, because it
  is simpler than forcing it only for the new `GET`. The extension already asks for JSON everywhere.
- The `:url` filter also hides the clipping URL of `POST` from the log. Rationale: filters apply to every endpoint.
- A same-site page could guess from response times whether the user clipped a URL. Rationale: the ADR amendment accepts
  this, because there are no sibling subdomains today.

### Issues found

- **exploration:** Rails answered invalid UTF-8 with an HTML `400` and logged the URL. Resolution: accepted in
  the PR review, because the extension never sends invalid UTF-8.
- **review:** a request with a badly encoded query, such as a raw `;` or `%ZZ`, can still log part of the URL.
  Resolution: left open in the Web App. TASK-003 encodes the URL and tests it.
- **review:** the access spec repeated the same cases. Resolution: trimmed from 118 to 78 examples.
- **exploration:** Puma refuses a query over 10 KB with a `400` that is not JSON. Resolution: skipped, the spec accepts
  that such pages show "Clippy could not be reached."

### Verification

- Every command of `make web:check`, run in parallel: all pass. RSpec has 647 examples, 0 failures.
- An independent review gave PASS with no critical findings. It followed 45 clippings over real HTTP in 3 pages with 45
  unique ids, and saw `url=[FILTERED]` in the logged path and parameters.
- Five defects injected on purpose, such as a millisecond cursor and a missing user scope, each made specs fail.
- Existing specs have no diff.

## TASK-002 The extension is split into `background/`, `sidepanel/` and `shared/`, with one module for the Web API

- **Outcome:** completed
- **Date:** 2026-12-22
- **Branch:** side-panel-clippings

### Test scenarios

Paths are relative to `extensions/chrome/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| Each API operation sends its request, maps every answer to a reason and never rejects | AC-009, AC-010 | `test/api.test.js` | pass |
| The last clip is replaced, can be read later, and two identical clips in a row are both reported | Completion criterion 5 | `test/last-clip.test.js` | pass |
| Each clip outcome shows the same badge and notification as before and is recorded | AC-022 | `test/clip.test.js` | pass |
| Messages, notifications, badge, menu and worker events work as before | Constraint 1 | `test/failure-messages.test.js`, `notifications`, `badge`, `menu`, `service-worker` | pass |
| A failed clip in the real service worker shows a notification with its icon | Completion criterion 7 | `e2e/extension.e2e.js` | pass |
| The panel shows no failure after a saved clip, and the latest failure after another one | AC-022 | `e2e/sidepanel.e2e.js`, "last clip failure" | pass |
| The panel sends only the session checks it sent before | Constraint 1 | `e2e/sidepanel.e2e.js`, "the panel asks for the session" | pass |

### Files changed

| Path | Reason |
| --- | --- |
| `extensions/chrome/background/` | Holds the service worker's modules, moved from the root and `lib/`. |
| `extensions/chrome/sidepanel/` | Holds the panel, moved from the root. |
| `extensions/chrome/shared/` | Holds the Clippy API, the last clip, the failure messages and the badge. |
| `extensions/chrome/manifest.json`, `tsconfig.json`, `eslint.config.js` | Name the new paths, and ESLint enforces the import rules. |
| `extensions/chrome/test/`, `extensions/chrome/e2e/` | Follow the modules they test and cover the new behaviour. |
| `docs/ARCHITECTURE.md`, `extensions/chrome/README.md` | Describe the layout, the import rules and the API module. |

### Assumptions made

- API operations return `{ ok: true }` or `{ ok: false, reason }`. Rationale: the design asks for a type checked result
  without naming its shape.
- `FailureReason` lives in `shared/api.js`. Rationale: the API is what produces the reasons.
- The last clip keeps the raw tab URL. Rationale: the design has the side panel remove fragments.
- A `201` with an unreadable body stays a success. Rationale: the clipping was saved, and this is today's behaviour.

### Issues found

- **exploration:** a relative icon path shows no notification from the new service worker folder. Resolution: the path is
  absolute, and a test in the real service worker covers it.
- **exploration:** that test uses `chrome.contextMenus.onClicked.dispatch`, which is undocumented. Resolution: accepted,
  because a service worker cannot `import()` the module under test.
- **exploration:** ESLint does not see types imported in JSDoc. Resolution: documented in `docs/ARCHITECTURE.md`.
- **review:** a screen reader may announce two identical failures in a row twice. Resolution: left as is, the design
  requires each clip to be reported.

### Verification

- `make chrome:check`: passes, with 135 unit tests in 9 files.
- `pnpm test:e2e`: 36 passed in 75 s, 31 existing and 5 new. Existing expectations changed only in file paths.
- A type error, a lint error and a forbidden import in each of the three folders were reported, then removed.
- An independent review gave PASS with no critical or optional findings. The unit tests caught all eight defects it
  injected.

## TASK-003 The side panel lists the newest 20 clippings of the current page and follows its window's active tab

- **Outcome:** completed
- **Date:** 2026-12-22
- **Branch:** side-panel-clippings

### Test scenarios

Paths are relative to `extensions/chrome/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| `listClippings` sends an encoded query and maps every answer to clippings or a reason | AC-002, AC-009, AC-010 | `test/api.test.js` | pass |
| Only the current page's clippings are listed, newest first, whatever the fragment | AC-001, AC-002, AC-003, AC-019 | `e2e/sidepanel.e2e.js` | pass |
| The list follows tab switches, closed tabs, links, back, forward and `pushState` | AC-017, AC-018 | `e2e/sidepanel.e2e.js` | pass |
| A panel follows only its own window | AC-025 | `e2e/sidepanel.e2e.js` | pass |
| Text only, with line breaks, literal markup and "Show more" over 300 characters | AC-004, AC-005, AC-006 | `test/clippings.test.js`, `e2e/sidepanel.e2e.js` | pass |
| The empty, "Log in" and unreachable states are shown alone, and nothing is claimed while loading | AC-007 to AC-011 | `test/sidepanel.test.js`, `test/clippings.test.js`, `e2e/sidepanel.e2e.js` | pass |
| A page change clears the list, and a late answer or a late `401` changes nothing | AC-020 | `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| Page URLs are sent only when logged in, and never with a fragment | AC-026, AC-027 | `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |

### Files changed

| Path | Reason |
| --- | --- |
| `extensions/chrome/shared/api.js` | Adds `listClippings`. |
| `extensions/chrome/sidepanel/clippings.js` | Loads and draws the clippings of one page. |
| `extensions/chrome/sidepanel/messages.js` | Holds the message builders both panel modules use. |
| `extensions/chrome/sidepanel/sidepanel.js`, `sidepanel.html` | Own the login and the current page, and style the list. |
| `extensions/chrome/manifest.json` | Adds the `tabs` permission. |
| `extensions/chrome/package.json`, `pnpm-lock.yaml` | Add `jsdom` for the unit tests. |
| `extensions/chrome/eslint.config.js`, `playwright.config.js` | Allow `http://` test URLs, and correct the login count in a comment. |
| `extensions/chrome/test/`, `extensions/chrome/e2e/` | Cover the list, the panel and the API. |
| `docs/`, `LANGUAGE.md`, `CONTEXT.md`, `extensions/chrome/README.md` | Describe the list, the permission and the page URLs sent. |

### Assumptions made

- A failed session check with nothing listed shows "Clippy could not be reached." on any page. Rationale: the design's
  failure rule has no exception for pages that are not `http` or `https`.
- After a failed session check the login counts as unknown. Rationale: the next page change then asks for the session
  before it sends a page URL.
- Only the latest session check and tab read count. Rationale: the design has no rule for them, and an older answer
  could show a wrong list or "Log in".
- The empty message stays visible during a refresh. Rationale: AC-011 is about clippings that were never loaded.
- `jsdom` is version 29. Rationale: newer versions need a newer Node than `package.json` asks for.
- `sidepanel/messages.js` is not in the design. Rationale: it avoids writing the unreachable message twice.

### Issues found

- **exploration:** one existing e2e test expected no clippings request from the panel. Resolution: it now expects the
  one request that the list adds.
- **review:** removing the state reset after a logout or a failed check broke no unit test, although it would leak a
  page URL. Resolution: three tests added, each shown to fail with its defect.
- **other:** opening a new tab in the real panel requested one page's clippings twice. Resolution: left open. The
  likely cause is a focus event, which refreshes by design. This was not confirmed.

### Verification

- `make chrome:check`: passes, with 263 unit tests.
- `pnpm test:e2e`: 47 passed in 1.6 minutes, and again in the independent review. Only tests and docs changed since.
- Without the `tabs` permission, all 10 e2e tests for the current page's clippings fail.
- A throwaway script drove real side panels in Chromium. All 17 checks passed, in one window and in two.
- An independent review gave PASS with no critical findings.
- Not run by hand: README checks 26 to 28 in branded Chrome.

## TASK-004 The user can load older clippings of the current page, 20 at a time, with "Load more"

- **Outcome:** completed
- **Date:** 2026-12-22
- **Branch:** side-panel-clippings

### Test scenarios

Paths are relative to `extensions/chrome/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| 45 clippings are listed 20, 40, then 45 in order, and exactly 20 show no button | AC-012, AC-013 | `e2e/sidepanel.e2e.js`, `test/clippings.test.js` | pass |
| Nothing is repeated or skipped after clippings are deleted and added elsewhere | AC-014 | `e2e/sidepanel.e2e.js` | pass |
| A failure keeps the list and shows one message, and a retry loads the clippings | AC-015 | `test/clippings.test.js` | pass |
| A `401` leaves only "Log in" | AC-016 | `test/clippings.test.js`, `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| Two clicks before the answer add the clippings once | AC-013, AC-014 | `test/clippings.test.js` | pass |
| An answer for a replaced list or a previous page is ignored | Design, "Late answers" | `test/clippings.test.js`, `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| Expanded texts and added clippings survive "Load more" and a fragment-only change | AC-019 | `test/clippings.test.js`, `e2e/sidepanel.e2e.js` | pass |

### Files changed

| Path | Reason |
| --- | --- |
| `extensions/chrome/sidepanel/clippings.js` | Adds "Load more" and its rules for failures and late answers. |
| `extensions/chrome/sidepanel/sidepanel.html` | Places the message next to the button. |
| `extensions/chrome/test/`, `extensions/chrome/e2e/` | Cover "Load more". |
| `extensions/chrome/playwright.config.js` | Corrects the login count in a comment. |
| `extensions/chrome/README.md`, `CONTEXT.md`, `LANGUAGE.md` | Describe "Load more". |

### Assumptions made

- The button looks the same while a load is pending, and further clicks do nothing. Rationale: the spec asks only that
  clippings are added once.
- The message of a failed load stays until a retry is answered. Rationale: the spec does not say when it goes away.
- A `401` to "Load more" is ignored if its list was replaced meanwhile. Rationale: the design drops every such answer,
  and the next request finds the logout.

### Issues found

- **other:** the first run was cut off before its review. Resolution: a second run checked and reviewed the work it left.
- **review:** no test covered a refresh that fails after another one emptied the list. Resolution: a test was added and
  shown to fail with the defect.
- **review:** a `401` to "Load more" had no e2e test. Resolution: added.
- **review:** a real outage during "Load more" has only unit tests. Resolution: left, the plan does not ask for e2e.
- **review:** keyboard focus is lost when the last load removes the button. Resolution: left open, the spec does not
  cover it.
- **exploration:** a refresh on focus still replaces the list, so it can undo "Load more" in the real panel.
  Resolution: TASK-005 covers it.

### Verification

- `make chrome:check`: passes, with 313 unit tests.
- `pnpm exec playwright test --fully-parallel --workers=4`: 53 passed in 1.1 minutes. An earlier `pnpm test:e2e`, before
  the last e2e test was added, had 52 passed.
- An independent review gave PASS with no critical findings. The tests caught 16 of the 17 defects it injected, and the
  added test catches the other one.

## TASK-005 The open side panel shows a saved clip by itself and picks up changes made elsewhere on focus

- **Outcome:** completed
- **Date:** 2026-12-22
- **Branch:** side-panel-clippings

### Test scenarios

Paths are relative to `extensions/chrome/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| A clip appears at the top without focus, and the same text again adds a second one | AC-021 | `e2e/sidepanel.e2e.js` | pass |
| Every panel on the page goes back to its newest 20, whatever the fragment, and others stay | AC-021 | `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| A saved clip from the current page replaces "Log in" with the list | AC-021 | `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| A rejected clip sends nothing and is reported above an untouched list | AC-022 | `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| Focus shows additions, deletions, a logout and a login made elsewhere | AC-023 | `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| Focus with an unchanged or failed answer keeps expanded texts and added clippings | AC-024 | `test/clippings.test.js`, `e2e/sidepanel.e2e.js` | pass |
| A failed focus refresh with nothing listed shows the unreachable message | AC-010 | `test/clippings.test.js` | pass |
| Focus together with "Load more" or "Show more" keeps the click's effect, in any order | AC-024 | `test/clippings.test.js`, `test/sidepanel.test.js`, `e2e/sidepanel.e2e.js` | pass |
| A failed focus refresh does not discard a saved clip's reload | Design, "Late answers" | `test/clippings.test.js` | pass |

### Files changed

| Path | Reason |
| --- | --- |
| `extensions/chrome/sidepanel/clippings.js` | Redraws only if the newest clippings changed. |
| `extensions/chrome/sidepanel/sidepanel.js` | Refreshes when a clip from the current page is saved. |
| `extensions/chrome/test/`, `extensions/chrome/e2e/` | Cover saved clips, focus and overlapping events. |
| `extensions/chrome/playwright.config.js` | Corrects the login count in a comment. |
| `extensions/chrome/README.md`, `docs/ARCHITECTURE.md` | Say when the list refreshes, and add manual checks 29 to 31. |

### Assumptions made

- A changed list is redrawn, so expanded texts are cut again. Rationale: the design says so and the spec is silent.
- A clip saved from the current page while the login is unknown shows the clippings directly. Rationale: saving a clip
  proves the login.
- A `401` sent before a new login can still show "Log in" until the next focus. Rationale: the design's rules are
  followed literally, and the case is rare.
- Scroll position and keyboard focus are not handled after a redraw. Rationale: neither is specified.

### Issues found

- **exploration:** one e2e test expected no clippings request after a saved clip. Resolution: it now expects one, and
  still none after a rejected clip.
- **review:** the README and `docs/ARCHITECTURE.md` left out what happens on focus while "Log in" is shown, and when a
  refresh fails with nothing listed. Resolution: added.

### Verification

- `make chrome:check`: passes, with 357 unit tests.
- `pnpm exec playwright test --fully-parallel --workers=4`: 61 passed in 59 s, run twice.
- A throwaway script passed manual checks 29 to 31 in a real side panel in Chromium. A real mouse press moved the focus
  into the panel, which refreshed the list, and the click still took effect. The native context menu was replaced by its
  click event.
- An independent review gave PASS with no critical findings. The unit tests caught 25 of the 26 defects it injected. The
  other one does not change behaviour.
