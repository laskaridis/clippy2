# Security

- **CSRF:** HTML forms use Rails' standard authenticity tokens. Backend API endpoints validate the `Origin` against `Origin: chrome-extension://<EXTENSION_ID>`.
  GET and HEAD may omit it, because Chrome does not send it on the extension's GET requests.
- **Session cookies:** logins live in the Rails cookie session (`_web_session`) through Warden. There is no
  `sessions` table. The session cookie is encrypted, `httponly` and `SameSite=Lax`, and `secure` in production
  through `force_ssl`. "Remember me" adds Devise's remember cookie, signed, `httponly` and `SameSite=Lax`, valid for
  2 weeks. Google logins are always remembered. Any login ends after 2 weeks of inactivity. Logout clears the
  current browser's cookies and expires the user's remember cookies, but a session cookie held elsewhere stays valid
  until it times out. Changing or resetting the password logs out other browsers. Chrome treats extension requests
  to hosts in `host_permissions` as same-site for cookie purposes, so the cookie is sent.
- **API authentication:** the `Origin` check in `Api::V1::BaseController` runs first. The `api` routes fix the format to
  JSON whatever the `Accept` header, so Devise's default failure app answers every refused `/api/v1` request with a
  JSON `401` instead of a redirect, which would store the requested path, including the page URL, in the session. This
  includes refusals by Warden hooks such as the session timeout or a locked or unconfirmed account. The extension reads
  only the status. HTML pages keep Devise's redirects to the login page.
  Action Cable identifies `current_user` from Warden and rejects other connections.
- **Page URLs:** `GET /api/v1/clippings` lists the user's clippings of the page in its `url` parameter, 20 at a time.
  That page is one the user visits, not necessarily one they clipped, so its URL is never stored. Request logs have no
  URL parameters, and the `:url` entry in `filter_parameter_logging.rb` filters it out of traces. Query logs at debug
  level still hold it. Rails logs a value with invalid UTF-8 in its error, but the extension never sends one.
- **XSS:** clip text and titles come from arbitrary web pages and are always HTML-escaped (AC-028 of the [Clippy PoC
  spec](../specs/done/001-clippy-poc/clippy-poc.spec.md)). Source links use `rel="noopener noreferrer"` and only
  `http(s)` URLs are accepted, so no `javascript:` links get through.
- **Authorization:** every clipping query is scoped through `current_user.clippings`
  (see the [Clippy PoC spec](../specs/done/001-clippy-poc/clippy-poc.spec.md)). Labels are reached only through
  `current_user.labels` or a clipping found that way, so another user's clipping answers `404`.
- **Logged out in another tab:** the label routes check the login before the authenticity token, because logging out
  makes the token of an open page invalid. The user then gets to the login page and not a `422`. The label popover is
  not a page of its own, so logging in leads to the clippings list and not to the popover's path.
- **Account enumeration:** Devise runs in paranoid mode, so the login error is generic and the password reset,
  confirmation and unlock forms answer the same whether or not the email exists. Registration still reveals a taken
  email, which is accepted (see the
  [Devise authentication spec](../specs/done/002-devise-authentication/devise-authentication.spec.md)).
- **Password guessing:** an account locks after 5 wrong passwords and unlocks after 1 hour, through an emailed link
  or by resetting the password. A locked account cannot log in with Google either. Login attempts are also limited per
  IP address to `LOGIN_RATE_LIMIT` (default 10) within 3 minutes.
- **Account emails:** confirmation, reset and unlock emails are sent with `deliver_later` through Active Job (`:async`
  in development, Solid Queue in production) over SMTP set by `SMTP_ADDRESS`, `SMTP_PORT` and `MAILER_FROM`. The
  production link host is still `example.com`, since there is no production deployment yet. A RuboCop rule in
  `lib/rubocop/` refuses `deliver_now` and `deliver_now!`, which hold up the request and leave failed emails out of
  the metrics.
- **Secrets:** come only from env vars (Twelve-Factor III), so no Rails credentials or `master.key` are used. The extension private key (`*.pem`) and `.env` files are git-ignored. Only `.env.example`, which holds no secrets, is committed.
