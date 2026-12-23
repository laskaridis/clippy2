# Clippy web app

The Rails app behind Clippy. See [ARCHITECTURE.md](../docs/ARCHITECTURE.md).

## Local setup

1. Copy `web/.env.example` to `web/.env`. An existing `web/.env` needs the variables added since it was copied, or the
   app does not boot.
2. Start PostgreSQL and Mailpit, from the repository root. This creates `deploy/local/.env` from its template if it is
   missing. Its database values must match `web/.env`. Stop the services with `make local:env:down`.

   ```sh
   make local:env:up
   ```

3. Install gems, prepare the database and start the app, from the repository root.

   ```sh
   cd web
   bundle install
   bin/rails db:prepare
   bin/dev
   ```

4. Open http://localhost:3000/users/sign_in. Account emails, such as the confirmation link sent on sign up, show in
   Mailpit at http://localhost:8025.

## Environment variables

`web/.env.example` lists them all with working local values.

| Variable | Required | Purpose |
|----------|----------|---------|
| `CLIPPY_EXTENSION_ID` | Yes | Chrome extension allowed to call the API. |
| `SMTP_ADDRESS`, `SMTP_PORT` | Yes, except in tests | SMTP server for account emails. Mailpit is `localhost:1025`. |
| `MAILER_FROM` | Yes, except in tests | Sender address of account emails. |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | No | Login for an SMTP server that needs one. Mailpit does not. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Yes, tests included | OAuth client for logging in with Google. |
| `LOGIN_RATE_LIMIT` | No | Login attempts allowed per IP address within 3 minutes. Defaults to 10. |

The placeholder Google values let the app boot. To log in with Google locally, create an OAuth client in Google Cloud
with the redirect URI `http://localhost:3000/users/auth/google_oauth2/callback` and put its ID and secret in `web/.env`.

## Checks

Run `make web:check` from the repository root to run the linters, security audits, database consistency check and
specs. It expects the test database and the Tailwind build to be ready.

`erb_lint` checks the views in `app/views` for style, accessibility and unsafe interpolation, and runs RuboCop on the
Ruby inside them. Its rules live in `.erb_lint.yml`. Run `bundle exec erb_lint --lint-all --autocorrect` to fix what it
can.

The database consistency check compares model validations with the schema. Justify any finding you choose not to fix
in `.database_consistency.yml`.
