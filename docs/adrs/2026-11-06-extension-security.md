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
