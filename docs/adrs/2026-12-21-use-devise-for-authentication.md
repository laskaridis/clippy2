# Use Devise for authentication, with sessions held in cookies

## Status

Accepted (2026-12-21). Supersedes the remark in the [Twelve-Factor App ADR](2026-11-06-twelve-factor-app.md) that
sessions live in the database.

## Context

The PoC used the Rails 8 authentication generator with a hand-written sign-up and a `sessions` table. Users need email
confirmation, password reset, remember me, lockout after failed logins, account editing and deletion, and logging in
with Google. Writing each of these by hand means more security-sensitive code to own and test.

## Decision

- The web app uses Devise 5 with the `database_authenticatable`, `registerable`, `confirmable`, `recoverable`,
  `rememberable`, `timeoutable`, `validatable`, `lockable` and `omniauthable` modules. Google login goes through
  OmniAuth (`google_oauth2`). Custom code is limited to Google linking, the account page for Google-only users,
  password-confirmed deletion, the login rate limit per IP and Action Cable identification.
- Logins are held in the Rails cookie session through Warden, plus Devise's remember cookie. There is no `sessions`
  table. Both cookies are `httponly` and `SameSite=Lax`, so the
  [Extension security ADR](2026-11-06-extension-security.md) still holds. The session cookie is encrypted and the
  remember cookie signed.
- Devise's default failure app answers refused API requests. The extension always sends `Accept: application/json`,
  so every refusal is a JSON `401` and never a redirect, including refusals from Warden hooks such as the session
  timeout. This keeps the contract of the [Extension security ADR](2026-11-06-extension-security.md). The body is
  Devise's localised message, and the extension reads only the status. HTML requests keep Devise's redirects.
- Logout clears only the current browser's cookies, and expires the user's remember cookies in every browser. A
  copied session cookie stays valid until the 2-week inactivity timeout. Changing or resetting the password logs out
  other browsers, because Devise ties the session and the remember cookie to the password salt. No server-side
  session invalidation is added. This tradeoff is accepted.

## Alternatives considered

- **Keep the PoC authentication and hand-write each journey.** Rejected. It means owning confirmation, reset, lockout
  and OAuth code that Devise already provides and maintains.
- **Keep DB-backed sessions.** Rejected. Devise keeps logins in the cookie session, and server-side session revocation
  was not required.
- **A `remember_token` column for Google-only users.** Rejected. It does not rotate on password change. Their remember
  cookie uses a keyed digest of the Google uid instead.
- **A separate `identities` table for OAuth links.** Rejected. Google is the only provider, so `provider` and `uid`
  columns on `users` are enough.
- **Render the API `401` in `Api::V1::BaseController` only.** Rejected. Timeouts and locked or unconfirmed accounts
  are refused by Warden hooks that never reach the controller.
- **A custom failure app that always answers `/api/` with `{"error":"unauthenticated"}`.** Rejected. The extension
  sends `Accept: application/json` and checks only the status, so Devise's default answer is enough.

## Consequences

- Most authentication behaviour is Devise configuration in `web/config/initializers/devise.rb`, not project code.
- The app stays stateless server-side, so it can scale horizontally without shared session storage.
- A stolen session cookie cannot be revoked from the server before it times out, except by changing the password.
- Account emails need an SMTP server. Locally this is Mailpit from `deploy/local/docker-compose.yml`.
- Google login needs `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` in every environment. Placeholders let the app boot.
