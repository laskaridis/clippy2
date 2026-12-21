# Replace the PoC authentication with Devise for a complete account experience

## References

* [Devise authentication spec](devise-authentication.spec.md)
* [Architecture](../../docs/ARCHITECTURE.md) and [testing guide](../../docs/TESTING.md)
* [Domain context](../../CONTEXT.md) and [ubiquitous language](../../LANGUAGE.md)
* ADRs: [extension security](../../docs/adrs/2026-11-06-extension-security.md),
  [Twelve-Factor App](../../docs/adrs/2026-11-06-twelve-factor-app.md),
  [REST web APIs](../../docs/adrs/2026-11-06-use-rest-web-apis.md),
  [plain JavaScript extensions](../../docs/adrs/2026-12-08-use-plain-javascript-for-extensions.md)
* [Devise 5.0.4 README](https://github.com/heartcombo/devise/blob/v5.0.4/README.md)

## Key architectural drivers

* **Extension reuses the web session ([ADR][extension-security-adr]):** the API must keep authenticating with the
  browser's cookies and keep the `Origin` checks, and must answer `401` as JSON, never a redirect, whatever the
  reason.
* **Cookie attributes ([ADR][extension-security-adr]):** the Rails session cookie and Devise's remember cookie must stay
  signed or encrypted, `httponly` and `SameSite=Lax`. Otherwise the extension loses its login and the API loses its CSRF
  protection.
* **No account enumeration:** reset, confirmation and unlock forms and the login error must not reveal whether an
  email has an account. Devise `paranoid` mode provides this.
* **Account pre-hijacking:** linking Google by email is safe only with a verified Google email and only after dropping
  an unconfirmed account's password.
* **Twelve-Factor config ([ADR][twelve-factor-adr]):** SMTP and Google OAuth settings come from env vars and missing
  required ones fail at boot.
* **Single-slice cutover:** removing the PoC authentication breaks login, registration, the API and Action Cable at
  once, so US-001, US-002, US-008 and US-009 ship together.

## Key decisions and trade-offs

- **Devise 5 with its built-in modules does the work.** Custom code is limited to the Google callback and linking, the
  account page for Google-only users, password-confirmed deletion, the login rate limit, the API `401` and Action Cable
  identification. Devise's own behaviour is configured, not reimplemented or retested exhaustively.
- **Logins live in the cookie session through Warden.** The `sessions` table, `Session`, `Current`, the
  `Authentication` concern and the `session_id` cookie go away. Password changes log out other browsers because
  Devise ties the session and remember cookie to the password salt. Logout clears only the current browser (spec
  tradeoff).
- **One `users` table in Devise's schema.** The email column becomes Devise's `email`. Google linking is stored on the
  user as `provider` and `uid` with a unique index, because Google is the only provider. A Google-only user has an
  empty `encrypted_password`.
- **Devise's default failure app returns the API's `401`.** Devise's timeoutable and inactive-account checks throw
  to Warden outside controller code. The extension sends `Accept: application/json`, so Devise answers with a JSON
  `401` and the extension reads only the status. HTML requests keep Devise's redirects.
- **Google login is a POST button** protected by `omniauth-rails_csrf_protection`, as OmniAuth 2 requires.
- **Google logins are always remembered** (spec), so they survive browser restarts like a checked "Remember me".
  Devise's remember cookie needs a password salt, which Google-only users lack, so `rememberable_value` falls back
  to a value derived from the Google `uid`. Setting a password switches it to the salt, invalidating old cookies.
- **Google OAuth vars are required in every environment**, including test, like `CLIPPY_EXTENSION_ID`. CI and
  Playwright use placeholders. Agents export them into the process env and never edit `web/.env`.
- **Account emails go through Active Job.** Devise notifications are sent with `deliver_later`. Development uses the
  in-process `:async` adapter and production Solid Queue.
- **SMTP config names.** `SMTP_ADDRESS`, `SMTP_PORT` and `MAILER_FROM` are required in development and production.
  `SMTP_USERNAME` and `SMTP_PASSWORD` are optional because Mailpit needs no login. Tests need none of these vars.
- **E2E users are created out of band.** Playwright's `logIn` creates a confirmed user with `bin/rails runner` and
  logs in through the real form. The web app gets no test-only routes.

## Alternatives considered

- **Keep `Api::V1::BaseController` rendering its own `401` only:** rejected. Timeouts and locked or unconfirmed
  accounts are rejected by Warden hooks that bypass the controller and would reach Devise's default failure response.
- **Remember tokens for Google-only users:** a `remember_token` column was rejected because it does not rotate on
  password change, breaking AC-020 and AC-039. A random password was rejected because it hides who is Google-only.
- **A separate `identities` table for OAuth links:** rejected. Google is the only provider and unlinking is out of
  scope, so two columns on `users` are enough.

## Module changes

### Accounts (web)

**Responsibility:** Register, confirm, authenticate, lock, recover, edit and delete user accounts, by password or
Google.

**Collaborators:**

- Clippings HTML and API: read the current user through Devise's `current_user` and `authenticate_user!`.
- Action Cable connection: identifies the user from the Warden user in the request env.
- Action Mailer and Active Job: deliver Devise's confirmation, reset, unlock and email-change emails.
- Google via OmniAuth: supplies a verified email and a stable `uid`.

**Interfaces:**

- Devise routes under `/users` (`/users/sign_in`, `/users/sign_up`, `/users/edit`, `/users/password/new`,
  `/users/confirmation/new`, `/users/unlock/new`, `/users/auth/google_oauth2`).
- `User` model: Devise modules database authenticatable, registerable, confirmable, recoverable, rememberable,
  lockable, timeoutable, validatable and omniauthable, plus a way to find or link a user from a Google auth hash.

**Scope of change and rationale:**

- Replace the Rails 8 authentication generator and hand-written sign-up with Devise, and add the missing account
  journeys. Views are generated only for the pages in use and styled with Tailwind using the PoC's labels.
- Add an IP rate limit on login, configurable by `LOGIN_RATE_LIMIT` (default 10 per 3 minutes).

### Clip API (web)

**Responsibility:** Unchanged.

**Interfaces:** Unchanged. `GET /api/v1/session` and `POST /api/v1/clippings` keep their status codes and JSON.

**Scope of change and rationale:**

- Authenticate through Devise instead of the removed concern, keeping the `Origin` rules and the JSON `401`.

### Browser Extension

**Responsibility:** Unchanged.

**Scope of change and rationale:**

- `LOGIN_URL` points to `/users/sign_in`. The e2e `logIn` fixture creates a confirmed user and logs in through the
  form, and Playwright's `webServer` gets the env the app now needs, including a high `LOGIN_RATE_LIMIT`.

### Local deployment

**Scope of change and rationale:**

- `deploy/local/docker-compose.yml` gains a Mailpit service (SMTP on 1025, UI on 8025). `web/.env.example` lists the
  SMTP vars with Mailpit's values, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` and `LOGIN_RATE_LIMIT`.

## Schema changes

- Drop `sessions`. Delete all clippings, drop `users` and recreate it with Devise's columns for the modules above
  (`email` unique, `encrypted_password` defaulting to empty, reset, remember, confirmation with `unconfirmed_email`,
  lockable with failed attempts, unlock token and `locked_at`) plus `provider` and `uid` with a unique index.
  `clippings.user_id` keeps its foreign key to `users`.

## Flow of execution

Google login: request phase by POST, then the callback finds the user by `uid`. Failing that it finds one by email
only if Google says `email_verified`, links it, and when that account was unconfirmed confirms it and clears its
password. Failing both it creates a confirmed Google-only user. The user is remembered and signed in through Devise,
so locked accounts are refused by Devise's active-for-authentication check.

## Key risks and uncertainties

- **Devise 5 on Rails 8.1 with Turbo:** responder statuses and form error rendering must work with Turbo. Validate in
  the first task.
- **Warden throws outside controllers:** timeoutable or inactive-account hooks may throw while Action Cable reads the
  Warden user, which could raise instead of rejecting the connection. The cable task must prove a clean rejection.
- **Rate limit in tests:** Rails `rate_limit` uses the cache store, which is `:null_store` in tests, so the rate limit
  spec needs a real store for that example.
- **E2E env drift:** the development app now refuses to boot without SMTP and Google vars, so Playwright's `webServer`,
  the `bin/rails runner` call and both CI workflows must all set them.

[extension-security-adr]: ../../docs/adrs/2026-11-06-extension-security.md
[twelve-factor-adr]: ../../docs/adrs/2026-11-06-twelve-factor-app.md
