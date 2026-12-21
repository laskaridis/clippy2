# Feature Specification: Complete account experience with Devise

## Purpose / Big Picture

The PoC lets a person register, log in and log out, and nothing more. A user who forgets their password is stuck, nobody
checks that an email address belongs to the person who registered it, an account cannot be changed or deleted, and
nothing stops repeated password guessing against one account.

This feature gives Clippy the account experience people expect from a real product, by replacing the Rails 8
authentication generator with the Devise gem. After this change a user can:

1. Register and confirm their email address before using Clippy.
2. Log in with email and password, or with their Google account, and stay logged in across browser restarts.
3. Reset a forgotten password by email.
4. Change their email or password, or set a password if they only use Google.
5. Delete their account and all their clippings.

Accounts are protected against password guessing by a temporary lockout, and the web app never reveals whether an email
address has an account. The Browser Extension keeps working with the new login without a login screen of its own.

**Domain language** (extends the PoC's terms)

| Term | Meaning |
|------|---------|
| **User** | A person with a Clippy account. Identified by email. Has a password, a linked Google account, or both. |
| **Confirmed user** | A user who proved they own their email, via the confirmation link or by logging in with Google. |
| **Google-only user** | A user without a password, who logs in only with Google. |
| **Locked account** | An account that refuses logins for a while after too many wrong passwords. |
| **Log in / Log out** | Starting or ending an authenticated session in the Web App. Kept from the PoC. |
| **Remember me** | Keeps the user logged in for 2 weeks, also across browser restarts. |

## User stories

### US-001: Register and confirm my email

As a new visitor, I want to register with my email and a password and confirm that I own the email, so that my account
is mine and can be recovered later.

#### Acceptance criteria

- **AC-001:** Given I am logged out on the login page, When I follow the "Sign up" link, Then I see a registration form
  with email, password and password confirmation fields, served at `/users/sign_up`.
- **AC-002:** Given I am on the registration form, When I submit a valid email, a password of 8 to 72 characters and a
  matching confirmation, Then my account is created, I am not logged in, I see a message telling me to check my email,
  and a confirmation email with a link is sent to that address.
- **AC-003:** Given I registered but have not confirmed, When I log in with the correct email and password, Then I am
  not logged in and I see a message that I must confirm my email first.
- **AC-004:** Given I received a confirmation email, When I follow its link, Then my account is confirmed and I can log
  in.
- **AC-005:** Given I am on the "resend confirmation instructions" page, When I submit any email address, Then I see the
  same message whether or not an unconfirmed account exists for it, and an email is sent only if one does.
- **AC-006:** Given an account already exists for `me@example.com`, When I try to register with `ME@example.com`, Then
  no account is created and I see an error saying the email is already taken.
- **AC-007:** Given I am on the registration form, When I submit an invalid email, a password shorter than 8 or longer
  than 72 characters, or a confirmation that does not match, Then no account is created and I see an error per field.

### US-002: Log in and log out

As a confirmed user, I want to log in with my email and password and log out again, so that only I can access my
clippings.

#### Acceptance criteria

- **AC-008:** Given I am logged out, When I visit `/`, Then I am redirected to the login page at `/users/sign_in`, which
  links to sign up, "Forgot your password?" and "Log in with Google".
- **AC-009:** Given I am a confirmed user, When I log in with the correct email and password, Then I land on my
  clippings list at `/` and the header shows my email, an "Account" link and a "Log out" button.
- **AC-010:** Given I have an account, When I log in with a wrong password or an unknown email, Then I stay on the login
  page and see one generic "invalid email or password" error that does not reveal whether the email exists.
- **AC-011:** Given I am on the login page, Then the "Remember me" checkbox is checked by default.
- **AC-012:** Given I logged in with "Remember me" checked, When I close and reopen Chrome and visit `/` within 2 weeks,
  Then I am still logged in.
- **AC-013:** Given I logged in with "Remember me" unchecked, When I close and reopen Chrome and visit `/`, Then I am
  redirected to the login page.
- **AC-014:** Given I logged in with "Remember me" unchecked and Chrome stays open, When I make no request for 2 weeks,
  Then my next visit to `/` redirects me to the login page.
- **AC-015:** Given I am logged in, When I click "Log out", Then I am taken to the login page, and visiting `/`
  redirects me to the login page again, even after reopening Chrome.
- **AC-016:** Given one IP address made 10 login attempts within 3 minutes, When it tries again within that window, Then
  the attempt is refused with a "try again later" message.

### US-003: Reset a forgotten password

As a user who forgot my password, I want to reset it by email, so that I can get back into my account without help.

#### Acceptance criteria

- **AC-017:** Given I am on the login page, When I follow "Forgot your password?" and submit my email, Then I see a
  message that instructions are on their way, and a password reset email with a link is sent to me.
- **AC-018:** Given I submit an email that has no account, When the form is submitted, Then I see exactly the same
  message as in AC-017 and no email is sent.
- **AC-019:** Given I received a reset email, When I follow its link and submit a valid new password with a matching
  confirmation, Then my password is changed, I am logged in, and the old password no longer works.
- **AC-020:** Given I reset my password, When any other browser that was logged in to my account makes its next request,
  Then that browser is logged out.
- **AC-021:** Given a reset link is older than 6 hours or was already used, When I follow it and submit a new password,
  Then the password is not changed and I see an error that the link is invalid or expired.

### US-004: Lock an account after repeated wrong passwords

As a user, I want my account to lock temporarily after repeated wrong passwords, so that nobody can guess my password.

#### Acceptance criteria

- **AC-022:** Given my account has had 4 failed login attempts in a row, When a 5th attempt with a wrong password is
  made, Then my account is locked and an email with an unlock link is sent to me.
- **AC-023:** Given my account is locked, When I log in with the correct password, Then I am not logged in and I see the
  same generic error as AC-010.
- **AC-024:** Given my account is locked, When I follow the link in the unlock email, Then my account is unlocked and I
  can log in with the correct password.
- **AC-025:** Given my account was locked more than 1 hour ago, When I log in with the correct password, Then I am
  logged in without using the unlock link.
- **AC-026:** Given I had fewer than 5 failed attempts, When I log in successfully, Then the failed attempt count is
  reset to zero.
- **AC-027:** Given I am on the "resend unlock instructions" page, When I submit any email address, Then I see the same
  message whether or not a locked account exists for it, and an email is sent only if one does.

### US-005: Log in with Google

As a visitor with a Google account, I want to log in with Google, so that I do not need another password.

#### Acceptance criteria

- **AC-028:** Given I am logged out and no account exists for my Google email, When I click "Log in with Google" and
  approve, Then a confirmed account without a password is created for my Google email, and I land on `/` logged in.
- **AC-029:** Given a confirmed account with a password exists for my Google email, When I log in with Google, Then my
  Google account is linked to that existing account, its password keeps working, and I land on `/` logged in to it.
  Given the existing account is unconfirmed, When I log in with Google, Then it is linked and confirmed, its password is
  removed so it becomes a Google-only user, logging in with the password set before confirmation fails with the generic
  error from AC-010, and I land on `/` logged in to it.
- **AC-030:** Given my Google account is linked to a Clippy account, When I log in with Google again, Then I am logged
  in to the same account, even if I have since changed my Clippy email.
- **AC-031:** Given Google reports my email as not verified, When I log in with Google, Then no account is created or
  linked, I am not logged in, and I see an error on the login page.
- **AC-032:** Given I cancel on Google's consent screen, When I am sent back to Clippy, Then I am on the login page, not
  logged in, with an error message.
- **AC-033:** Given I logged in with Google, When I close and reopen Chrome within 2 weeks, Then I am still logged in.

### US-006: Manage my account

As a logged-in user, I want to change my email and password, so that my account stays up to date and secure.

#### Acceptance criteria

- **AC-034:** Given I am logged in, When I follow "Account" in the header, Then I see an account page with my email, a
  form to change email and password, and a "Delete account" button.
- **AC-035:** Given I have a password, When I submit a change of email or password without my correct current password,
  Then nothing is changed and I see an error.
- **AC-036:** Given I have a password, When I submit a new valid email with my correct current password, Then a
  confirmation email is sent to the new address, I see a message saying so, and I keep logging in with my old email.
- **AC-037:** Given I requested an email change, When I follow the link sent to the new address, Then the new email
  replaces the old one and I log in with the new email from then on.
- **AC-038:** Given I have a password, When I submit a valid new password, its confirmation and my correct current
  password, Then my password is changed and I stay logged in in this browser.
- **AC-039:** Given I changed my password, When any other browser that was logged in to my account makes its next
  request, Then that browser is logged out.
- **AC-040:** Given I am a Google-only user, Then the account page does not ask for a current password.
- **AC-041:** Given I am a Google-only user, When I set a valid password with a matching confirmation, Then I can log in
  with either my email and that password or with Google.
- **AC-042:** Given I am a Google-only user, When I submit a new valid email, Then a confirmation email is sent to the
  new address as in AC-036.

### US-007: Delete my account

As a logged-in user, I want to delete my account, so that Clippy no longer keeps my data.

#### Acceptance criteria

- **AC-043:** Given I have a password, When I click "Delete account" and confirm with my correct password, Then my
  account and all its clippings are permanently deleted, I am logged out, and I land on the login page with a message.
- **AC-044:** Given I have a password, When I try to delete my account with a wrong or empty password, Then nothing is
  deleted and I see an error.
- **AC-045:** Given I am a Google-only user, When I click "Delete account" and confirm the prompt, Then my account and
  all its clippings are permanently deleted, I am logged out, and I land on the login page with a message.
- **AC-046:** Given my account was deleted, When I log in with its old email and password, Then I see the generic error
  from AC-010. When I log in with its Google account, Then a new, empty account is created as in AC-028.

### US-008: Keep clipping from the extension with the new login

When the web app switches to the new login, I want the Browser Extension to keep using it, so that clipping still works
after logging in to the Web App once.

#### Acceptance criteria

- **AC-047:** Given I am logged in to the Web App, When I clip text with the extension, Then the clipping is saved to my
  account, as in the PoC.
- **AC-048:** Given I am logged in to the Web App, When the side panel asks `GET /api/v1/session`, Then it gets `204`.
  Given I am logged out, a timed-out session, or an unconfirmed or locked account, Then it gets `401` with
  `{"error":"unauthenticated"}` in JSON, never a redirect.
- **AC-049:** Given I am logged out, When I click the side panel's "Log in" button or the "not logged in" notification,
  Then the Web App's login page at `/users/sign_in` opens.
- **AC-050:** Given any `/api/v1` request with a foreign `Origin`, or a non GET or HEAD request without the extension's
  `Origin`, When it reaches the Web App, Then it gets `403` and nothing is saved, as before.
- **AC-051:** Given I am logged in, When the Web App opens an Action Cable connection, Then it is identified as my user.
  Given I am logged out, Then the connection is rejected.

### US-009: See account emails during local development

For local development, we need the Web App to deliver account emails to a local mail catcher, so that developers can
follow confirmation, reset and unlock links without a real mail provider.

#### Acceptance criteria

- **AC-052:** Given `deploy/local/docker-compose.yml` has a Mailpit service, and it and the Web App are running, When
  any account email is sent, Then it shows up in the Mailpit web UI with a working link back to `http://localhost:3000`.
- **AC-053:** Given the Web App sends an account email, When the request that triggered it completes, Then the email is
  delivered by a background job, not during the request.
- **AC-054:** Given the Web App runs in development or production, When it boots, Then it reads the SMTP host, port,
  credentials and sender address from env vars, and fails fast with a clear error if a required one is missing. In the
  test environment it boots without them.
- **AC-055:** Given a developer copies `web/.env.example` to `web/.env`, When they start the Web App and Mailpit, Then
  account emails reach Mailpit without further setup, because the template lists the SMTP vars with Mailpit's values.

## Assumptions

- Devise is used with these modules: database authenticatable, registerable, confirmable, recoverable, rememberable,
  lockable, timeoutable, and omniauthable with Google as the only provider.
- There are no users to keep. The `users` and `sessions` tables are dropped and `users` is recreated with the Devise
  schema. Existing clippings are dropped with them.
- The `Session` model, `Current.session`, the `Authentication` concern and the `session_id` cookie are removed. Logins
  are held in the Rails session cookie through Warden, and "Remember me" in Devise's remember cookie. Both stay signed
  or encrypted, `httponly` and `SameSite=Lax`, so the extension security ADR still holds.
- Accepted tradeoff: with cookie-held sessions, logging out clears only that browser's cookies. A copied session cookie
  stays valid until the 2 week timeout. Changing or resetting the password still logs out every other browser (AC-020,
  AC-039). No server-side session invalidation on logout is added.
- Devise is configured with `paranoid` mode on, so password reset, confirmation and unlock forms never reveal whether an
  email has an account. Registration still reveals a taken email (AC-006), which is accepted.
- Email addresses stay case-insensitive and stored trimmed and lowercase, as in the PoC.
- Inferred default: passwords are 8 to 72 characters. 72 is bcrypt's limit and matches the PoC's login form.
- Inferred default: Devise defaults apply where not decided otherwise, e.g. reset links expire after 6 hours and
  confirmation links do not expire.
- Remember me lasts 2 weeks and the inactivity timeout is 2 weeks.
- Inferred default: Google logins are always remembered, matching the checked by default "Remember me".
- Lockout locks after 5 failed attempts and unlocks by email link or after 1 hour, whichever comes first. Lockout only
  counts password logins. A locked account cannot log in with Google either until it is unlocked.
- Inferred default: the existing IP rate limit of 10 login attempts per 3 minutes is kept next to lockout.
- The number of login attempts allowed per 3 minutes is read from the optional env var `LOGIN_RATE_LIMIT`, default 10.
  `web/.env.example` documents it. The e2e suite logs in about 30 times from localhost within minutes, so Playwright's
  `webServer` env sets it high enough for the suite. A web app already running locally and reused by Playwright needs
  the same value in `web/.env`.
- Linking by email on Google login is safe only because Google verified the email (`email_verified`). The link is stored
  as the Google user id (`uid`), so it survives later email changes. A password set on an unconfirmed account was never
  proven to belong to the email owner, so linking removes it (AC-029). This prevents account pre-hijacking.
- Google OAuth credentials come from env vars (`GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`) per Twelve-Factor III. Like
  other required vars, they must be present at boot. Placeholder values are fine where Google login is not exercised,
  e.g. CI.
- SMTP vars are app-only, so `deploy/local/.env.template` does not change. Mailpit needs no configuration.
- Account emails are sent with `deliver_later`. Development uses Rails' default in-process `:async` adapter, production
  uses Solid Queue, so no extra process is needed locally.
- Devise's views and mailer templates are generated only for the pages in use and styled with Tailwind to match the
  existing pages. Labels keep the PoC's wording: "Log in", "Log out", "Sign up".
- Devise's default routes under `/users` are used. The extension's `LOGIN_URL` and its tests change to `/users/sign_in`.
- Registering no longer logs in, so the extension's Playwright `logIn` fixture (`extensions/chrome/e2e/fixtures.js`)
  changes. For each call it creates a fresh confirmed user with a random email by running `bin/rails runner` in `web/`,
  passing email and password as arguments and the same env as Playwright's `webServer`. It then logs in through the
  `/users/sign_in` page. Each test keeps its own empty account, the web app gets no test-only routes, and e2e does not
  need Mailpit. E2E users stay in the development database, as today.
- Testing follows `docs/TESTING.md`: request specs cover our own code (Google login and linking, account editing without
  a password, API `401`/`403` with Devise, Action Cable identification). System specs cover the journeys "register,
  confirm, log in", "reset password" and "log in with Google", with Google stubbed by OmniAuth test mode. Devise's
  built-in behaviour is not retested exhaustively.
- `docs/ARCHITECTURE.md` is updated to describe Devise authentication and cookie-held sessions. A new ADR records the
  switch to Devise, that sessions no longer live in the database (superseding that remark in the Twelve-Factor ADR), and
  the accepted logout tradeoff above.
- Delivery order: US-001, US-002, US-008 and US-009 ship together as the first slice, because replacing the PoC's
  authentication breaks login, registration, the extension API and Action Cable at once. US-003 to US-007 build on it
  independently.

## Out of Scope

- OAuth providers other than Google. Unlinking a Google account from the account page.
- A list of logged-in devices and logging out other devices on demand.
- Two-factor authentication, passkeys and magic links.
- Soft delete or a grace period for account deletion. Exporting data before deletion.
- Choosing and configuring a production mail provider. Production deployment.
- Migrating existing users or clippings.
- A login screen inside the Browser Extension.
- Trackable sign in history (Devise `trackable`).

## Clarifications needed

- None outstanding. All material decisions were settled in the discovery interview.
