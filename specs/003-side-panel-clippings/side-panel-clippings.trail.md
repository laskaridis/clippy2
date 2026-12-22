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
