# Clippy PoC design: accounts, clip API, Chrome extension and clippings list

## References

* [Clippy PoC spec](clippy-poc.spec.md)
* [Architecture](../docs/ARCHITECTURE.md)
* [Domain context](../CONTEXT.md) and [ubiquitous language](../LANGUAGE.md)
* [Testing guide](../docs/TESTING.md)
* ADRs: [extension security](../docs/adrs/2026-11-06-extension-security.md),
  [REST web APIs](../docs/adrs/2026-11-06-use-rest-web-apis.md),
  [Twelve-Factor App](../docs/adrs/2026-11-06-twelve-factor-app.md),
  [plain JavaScript extensions](../docs/adrs/2026-12-08-use-plain-javascript-for-extensions.md)

## Key architectural drivers

* **Session reuse by the extension (ADR):** the extension has no login; the clip API authenticates with the web app's
  session cookie, so accounts must exist before clipping can be built or verified.
* **CSRF via Origin allow-list (ADR):** the clip API skips authenticity tokens and accepts only
  `Origin: chrome-extension://<CLIPPY_EXTENSION_ID>`, so the extension ID must be pinned and configured.
* **Untrusted page content:** clip text, titles and URLs come from arbitrary pages and must never render as markup or
  produce non-`http(s)` links.
* **Distinct failure messages (US-004):** the extension must tell apart unreachable, unauthenticated, too long, blank
  and other failures, which fixes the API's error contract.
* **Twelve-Factor config:** `CLIPPY_EXTENSION_ID` comes from the environment and a missing value fails fast at boot.

## Key decisions and trade-offs

- **One web app, three areas.** Accounts (Rails 8 authentication generator plus hand-written sign-up), clippings HTML
  (list and delete) and the clip API (`/api/v1/clippings`). The `Clipping` model owns all clip rules, so the HTML and
  API sides share one source of truth.
- **The server is the only validator.** Blank and too-long checks live on `Clipping`; the extension only maps API
  responses to messages. This avoids duplicating rules in JavaScript, at the cost of sending an oversized selection
  before it is rejected (acceptable on localhost).
- **Machine-readable API errors.** `422` responses carry an error code per invalid field so the extension can choose
  AC-017 or AC-018 messages without parsing human text. `401` and `403` are JSON, never redirects.
- **Endpoint path is `/api/v1/clippings`.** ARCHITECTURE.md's overview says `/api/clippings`, but the REST and
  extension-security ADRs, which are more specific, say `/api/v1`.
- **No CORS middleware.** An extension with `host_permissions` for `http://localhost:3000/*` bypasses CORS from its
  service worker, so the server only checks `Origin`.
- **Extension split into the service worker entry (`clippy.js`, Chrome wiring) and `lib/` modules (pure logic such as
  response-to-outcome mapping),** so logic is unit-testable with Vitest without a browser.
- **Selection text comes from the page.** The extension reads the selection with `scripting.executeScript` in
  `info.frameId` to keep line breaks, falling back to `info.selectionText` when the frame is not scriptable.
- **Password reset is removed.** The authentication generator adds a password-reset flow, which is out of scope.
- **Stored text is the selection as given.** Trimming applies only to the blank and length checks (spec assumptions).
  The page title is stored as it was at clip time.

## Alternatives considered

- **Client-side validation of blank/too-long selections in the extension:** rejected. It duplicates the domain rule
  in two codebases. The server must enforce it anyway because the API is the trust boundary.
- **Bearer token for the extension:** rejected by the extension-security ADR. It remains the fallback if the cookie or
  Origin spike fails.

## Module changes

### Accounts (web)

**Responsibility:** Register users, and log users in and out with persistent DB-backed sessions.

**Collaborators:**

- Clippings HTML and clip API: they rely on the current-user lookup and require authentication.

**Interfaces:**

- `GET/POST` sign-up, `GET/POST/DELETE /session` (log in, log out), current user (`Current.user`).
- An authentication guard that redirects HTML requests to the login page. The API overrides it to return `401` JSON.

**Scope of change and rationale:** New. Needed by every other story, and by the extension through the session cookie.

### Clippings (web)

**Responsibility:** Own the `Clipping` model and its rules, list a user's clippings and delete them.

**Collaborators:**

- Accounts: every query is scoped through `Current.user.clippings`.
- Clip API: creates clippings through the model.

**Interfaces:**

- `Clipping` model: validations for text (not blank, ≤ 50,000 chars after trimming) and URL (`http(s)` only), host
  derived from the URL, clipped-at time set on receipt.
- `GET /` (paginated list, 20 per page), `DELETE /clippings/:id`.

**Scope of change and rationale:** New. Holds the domain rules from CONTEXT.md in one place.

### Clip API (web)

**Responsibility:** Accept clips from the Clippy extension only.

**Collaborators:**

- Accounts: session cookie authentication.
- Clippings: creates a `Clipping` for the current user.

**Interfaces:** `POST /api/v1/clippings` (see API changes).

**Scope of change and rationale:** New. Isolates the token-less, Origin-checked endpoint from the CSRF-protected HTML
side.

### Chrome extension

**Responsibility:** Add the "Clip to Clippy" context menu, send the selection and report the outcome.

**Collaborators:**

- Clip API: `fetch` with `credentials: "include"`.

**Interfaces:** context menu item, action badge, Chrome notifications.

**Scope of change and rationale:** New. The manifest gets a pinned `key` (stable ID), the `action` key for the badge,
and the existing permissions.

## API changes

`POST /api/v1/clippings`, JSON body `{ "clipping": { "text", "url", "title" } }`:

| Status | When | Body |
|--------|------|------|
| `201` | created | `{ "id", "text", "url", "title", "host", "clipped_at" }` |
| `400` | the `clipping` key is missing or empty | `{ "error": "bad_request" }` |
| `401` | no valid session | `{ "error": "unauthenticated" }` |
| `403` | `Origin` is not exactly `chrome-extension://<CLIPPY_EXTENSION_ID>` | `{ "error": "forbidden_origin" }` |
| `422` | validation failed | `{ "errors": { "<field>": [ { "error": "<code>", ... } ] } }` |

The `Origin` check runs before authentication, so a wrong origin gets `403` even without a session.

`422` error codes (Rails `errors.details` style, extra keys such as `count` may appear):

| Field | Code | When |
|-------|------|------|
| `text` | `blank` | missing, empty or whitespace only |
| `text` | `too_long` | over 50,000 characters after trimming surrounding whitespace |
| `url` | `blank` | missing or empty |
| `url` | `invalid` | malformed, without a host, or not `http`/`https` |

The client never sends the host or clipped-at time, and the server ignores them if it does.

## Schema changes

- `users`: `email_address` (unique, normalised), `password_digest`.
- `sessions`: generator default (user, IP, user agent).
- `clippings`: `user_id` (FK, not null), `text` (not null), `url` (not null), `title` (nullable), `host` (not null),
  `clipped_at` (not null), with an index for listing a user's clippings by `clipped_at` descending.

## Flow of execution

1. The user right-clicks a selection on an `http(s)` page and chooses "Clip to Clippy".
2. The service worker reads the selection from the frame (or falls back to `selectionText`) and POSTs it with the tab
   URL and title.
3. Outcome: `201` → ✓ badge that clears itself. Network error → "could not be reached". `401` → "not logged in"
   (clicking opens the login page). `422` with a too-long or blank code → the matching message. Anything else → "could
   not be saved".

## Key risks and uncertainties

- **Cookie and Origin from the MV3 service worker.** Unverified: Chrome must send the `SameSite=Lax` session cookie and
  `Origin: chrome-extension://<id>` on the POST to `localhost:3000`. It is verified first, in the extension clip task.
  If it fails, stop and escalate: the fallback (bearer token) changes the ADR.
- **`Secure` session cookie over `http://localhost`.** Chrome treats localhost as a secure context, but test drivers
  may not. The implementor must confirm the login persists in both the browser and the system specs.
- **Iframes and the built-in PDF viewer.** Selections in cross-origin frames may not be scriptable, and the PDF viewer
  must not show the menu (AC-011). Verified manually.
