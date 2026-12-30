# Extension uses session cookie to authenticate

## Status

Accepted (2026-11-06)

## Context

The Chrome extension must create clippings on behalf of the logged-in user. Options considered:

- its own login with a bearer token, which means duplicate login UI and token storage in the extension,
- a personal API token pasted into the extension, which is clunky, and
- reusing the web app's session.

Reusing the session cookie exposes the endpoint to cross-site request forgery. Rails' token-based CSRF protection would force the extension to fetch a token before every clip.

## Decision

- The extension calls `POST /api/v1/clippings` with `credentials: "include"`, so it sends the web app's existing session cookie. The extension has no login or token of its own.
- That endpoint skips Rails' authenticity-token check. Instead it accepts a request only if:
  1. the `Origin` header equals `chrome-extension://<extension id>`, taken from configuration (`CLIPPY_EXTENSION_ID`), and
  2. the session cookie identifies a valid session.
- The extension ID is pinned with a `key` in `manifest.json` so the allowed Origin stays stable.
- Failures return JSON (`401` unauthenticated, `403` forbidden origin), never a redirect.
- All other (HTML) endpoints keep standard Rails CSRF tokens.

## Consequences

- The user logs in once in the web app and clipping works. Each clip takes a single request.
- Web pages cannot forge an `Origin: chrome-extension://…` header, so other sites cannot create clippings with the user's cookie. Other installed extensions are rejected because their ID differs.
- The model depends on Chrome sending the session cookie (`SameSite=Lax`) and the `Origin` header from the extension's service worker. This must be verified early. If it fails, fall back to a bearer token issued to the extension.
- Logging out of the web app also disables clipping, which is intended.
- The private key behind the pinned ID must be kept out of the repo. Supporting another browser means adding its extension origin to the allow-list.
- Non-browser clients cannot use this mechanism and will need token auth when introduced.

## Amendment (2026-12-09)

- The decision covers every `/api/v1` endpoint and every extension page, not only the clippings POST from the service
  worker. The side panel calls `GET /api/v1/session` (`204` logged in, `401` logged out) to decide whether to offer a
  login button.
- Verified in Chromium 159: Chrome sends the session cookie on the extension's GET, but no `Origin`, because requests to
  `host_permissions` hosts bypass CORS. It does send the extension `Origin` on a POST.
- So GET and HEAD may omit `Origin`. A present foreign `Origin` is still rejected with `403`, and every other method
  still requires the extension's `Origin`.
- This is safe because GET has no side effects and the `SameSite=Lax` cookie is not sent on cross-site subresource
  requests, so they always get `401`. A top-level navigation from another site sends the cookie but cannot read the
  answer.
- A same-site page (e.g. a sibling subdomain) does get the cookie on a subresource GET without `Origin`, so it could
  tell logged in from logged out. This leaks nothing else and is accepted.

## Amendment (2026-12-22)

- `GET /api/v1/clippings` lists the user's own clippings of one page. It follows the same `Origin` and cookie rules, so
  it also accepts a request without an `Origin`.
- Until now a GET told only whether the user is logged in. This one returns the text, URL, title and time of clippings,
  so the 2026-12-09 claim that a same-site page learns nothing but the login no longer rests on there being nothing else
  to read. It now rests on the browser.
- A same-site page can send the request with the cookie, but cannot read the answer, because the Web App sends no CORS
  headers. It cannot load the answer as a script either, because it is a JSON object sent with `nosniff`. The status is
  `200` whether or not the page has clippings, so it does not reveal them.
- What remains is timing. A same-site page could try to guess from the response time whether the user clipped a given
  URL. This is accepted. Revisit it before hosting untrusted content on a sibling subdomain, and before adding any CORS
  header to `/api/v1`.
- Pages on other sites still get `401`, because `SameSite=Lax` withholds the cookie. A top-level navigation shows the
  answer to the user but not to the site that caused it.
- The request carries the URL of a page the user is viewing. The Web App filters it from its logs and does not store it.
  Every `/api/v1` endpoint refuses in JSON, whatever the `Accept` header, because Devise's login redirect would keep the
  requested path in the session.

## Amendment (2026-12-22, `tabs` permission)

- The extension asks for the `tabs` permission, so that the side panel can follow the page in the active tab of its
  window. `activeTab` does not reveal URLs as the user switches tabs or navigates. It stays, because reading the
  selection needs it.
- Packaged installs show the warning "Read your browsing history". This is accepted.
- While the side panel is open and the user is logged in, the Web App receives the URL, without its fragment, of each
  `http` or `https` page that becomes current in the panel's window. The Web App does not log or store it, as above.
- No page URL is sent while the panel is closed, before the login is confirmed or while "Log in" is shown, except when
  the user clips. If the user was logged out elsewhere, the extension learns it from its next request, and that one may
  carry a page URL.
- Hashing the URLs, or filtering all clippings in the extension, would hide more from the Web App. Both were rejected as
  too complex.

## Amendment (2026-12-30)

- The clippings listed by `GET /api/v1/clippings` now include the names of their labels, which are as private as the
  clippings. The `Origin` and cookie rules and the protection described in the first 2026-12-22 amendment cover them
  without a change.
- The answer to `POST /api/v1/clippings` has no labels, and the extension cannot change them. It needs no new
  permission or request.
