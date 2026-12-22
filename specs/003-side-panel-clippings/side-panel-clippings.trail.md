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
| Paging neither repeats nor skips with equal times, microseconds, additions and deletions | AC-014 | listing, "lists every clipping of the page once" and "when clippings change" | pass |
| A missing, blank or malformed `url` or `cursor` answers `400` | Design, API changes | listing, "a malformed request" | pass |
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
  otherwise fail with a `500`.
- The cursor is signed, but not tied to a user. Rationale: only cursors the API issued reach the query, and the query is
  already limited to the user's clippings. Changing `SECRET_KEY_BASE` invalidates cursors in use.
- The JSON `401` is forced only for the new `GET`. Rationale: the design leaves existing endpoints unchanged.
- The `:url` filter also hides the clipping URL of `POST` from the log. Rationale: filters apply to every endpoint.
- A same-site page could guess from response times whether the user clipped a URL. Rationale: the ADR amendment accepts
  this, because there are no sibling subdomains today.

### Issues found

- **exploration:** Rails answered invalid UTF-8 with an HTML `400` and logged the URL. Resolution: the endpoint handles
  it itself.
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
