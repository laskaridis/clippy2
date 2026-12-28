# Clippy web app

The Rails app behind Clippy. See [ARCHITECTURE.md](../docs/ARCHITECTURE.md).

## Local setup

1. Copy `web/.env.example` to `web/.env`. If you already have a `web/.env`, add the variables it lacks from the example.
   The app does not boot without the required ones.
2. Start PostgreSQL, Mailpit and Grafana, from the repository root. This creates `deploy/local/.env` from its template
   if it is missing. Its database values must match `web/.env`. Stop the services with `make local:env:down`.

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

`web/.env.example` lists the ones needed locally, with working values.

| Variable | Required | Purpose |
|----------|----------|---------|
| `CLIPPY_EXTENSION_ID` | Yes | Chrome extension allowed to call the API. |
| `SMTP_ADDRESS`, `SMTP_PORT` | Yes, except in tests | SMTP server for account emails. Mailpit is `localhost:1025`. |
| `MAILER_FROM` | Yes, except in tests | Sender address of account emails. |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | No | Login for an SMTP server that needs one. Mailpit does not. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Yes, tests included | OAuth client for logging in with Google. |
| `LOGIN_RATE_LIMIT` | No | Login attempts allowed per IP address within 3 minutes. Defaults to 10. |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | No | Where to send traces. None are sent without this or the next one, or in tests. |
| `OTEL_EXPORTER_OTLP_TRACES_ENDPOINT` | No | Full URL for traces, used instead of the one above. |
| `OTEL_SERVICE_NAME` | No | Name of the app in traces. The documented queries expect `clippy-web`. |
| `PROMETHEUS_EXPORTER_BIND` | No | Address that serves the metrics on port 9394. Defaults to `127.0.0.1`. |

The placeholder Google values let the app boot. To log in with Google locally, create an OAuth client in Google Cloud
with the redirect URI `http://localhost:3000/users/auth/google_oauth2/callback` and put its ID and secret in `web/.env`.

## API docs

`openapi/v1/openapi.yaml` describes the `/api/v1` endpoints. While the app runs in development, Swagger UI shows it at
http://localhost:3000/api-docs. Swagger UI cannot send the extension's `Origin`, so its "Try it out" gets a `403` for
requests other than `GET`.

The file is generated, so never edit it by hand. Its sources are the [rswag](https://github.com/rswag/rswag) specs in
`spec/requests/api_docs/` and the shared parts in `spec/swagger_helper.rb`. After changing them, generate it from the
repository root and commit it. `make web:check` fails if it is out of date.

```sh
make web:openapi
```

Edge cases that the docs do not need belong in `spec/requests/api/v1/`.

## Telemetry

Grafana at http://localhost:3001 shows the metrics, request logs and traces of the running app. Start with the "Clippy
web app" dashboard. To query from the shell, or if something is missing, see
[OBSERVABILITY.md](../docs/OBSERVABILITY.md).

- **Start the app with `bin/dev`.** With `bin/rails server` the request logs do not reach Grafana.
- **Terminal output.** Each request that reaches a controller logs one JSON line instead of Rails' usual ones. SQL and
  other messages still show. Commands such as `bin/rails runner` print their logs to the terminal too.
- **Log file.** `bin/dev` appends the app's output to `web/log/development.log`, which grows without limit. Empty it
  with `bin/rails log:clear` in `web/`, also while the app runs. This empties `test.log` too.
- **Linux.** The container cannot reach `127.0.0.1` on the host, so metrics need the address of Docker's bridge, usually
  `172.17.0.1`. Set it as `METRICS_HOST` in `deploy/local/.env` and as `PROMETHEUS_EXPORTER_BIND` in `web/.env`. Then
  run `make local:env:up` again and restart the app.

## Checks

Run `make web:check` from the repository root to run the linters, security audits, database consistency check, the
check of the OpenAPI file and the specs. It expects the test database and the Tailwind build to be ready.

`erb_lint` checks the views in `app/views` for style, accessibility and unsafe interpolation, and runs RuboCop on the
Ruby inside them. Its rules live in `.erb_lint.yml`. Run `bundle exec erb_lint --lint-all --autocorrect` to fix what it
can.

The database consistency check compares model validations with the schema. Justify any finding you choose not to fix
in `.database_consistency.yml`.
