# Clippy Architecture

The application consists of a monorepo with two separate components:
- A monolithic rails Web application
- One (or more) browser extensions

## Overview

```
┌──────────────────────────── Chrome ─────────────────────────────┐
│                                                                 │
│  Web page ──(selection)──► Clippy extension (MV3)               │
│                              service worker                     │
│                              • context menu "Clip to Clippy"    │
│                              • badge / notifications            │
│                              side panel (toolbar icon)          │
│                              • "Log in" when logged out         │
│                              • current page's clippings         │
│                              • last clip failure                │
│                                   │                             │
│                                   │ POST /api/v1/clippings JSON │
│                                   │ GET /api/v1/clippings       │
│                                   │ GET /api/v1/session         │
│                                   │ + session cookie            │
│                                   ▼                             │
│  Web app tab ◄──── HTML (Hotwire) ── Rails app ── PostgreSQL    │
│                     localhost:3000      (web/)     (Docker)     │
└─────────────────────────────────────────────────────────────────┘
```

## Tech stack

- **Web app & backend:** Ruby on Rails 8.x. See [ADR: Rails monolith](adrs/2026-11-06-use-rails-monolith.md).
- **Frontend:** server-rendered ERB views with Hotwire (Turbo, Stimulus). Tailwind CSS via `tailwindcss-rails`.
- **Authentication:** Devise 5 with the `database_authenticatable`, `registerable`, `confirmable`, `recoverable`,
  `rememberable`, `timeoutable`, `validatable`, `lockable` and `omniauthable` modules. Google login through OmniAuth
  (`google_oauth2`). Logins are held in cookies, not the database. See
  [ADR: Devise for authentication](adrs/2026-12-21-use-devise-for-authentication.md).
- **Database:** PostgreSQL 16. See [ADR: PostgreSQL](adrs/2026-11-06-use-postgresql.md).
- **Browser extension:** Chrome Manifest V3 in plain JavaScript, Node ≥ 22.13 and pnpm.
- **Security:** session cookies plus `Origin` whitelisting in the server side for the API. See [ADR: Extension security](adrs/2026-11-06-extension-security.md).
- **Testing:** RSpec, plus Capybara system specs run in headless Chrome for the web app. Vitest for unit tests of the
  extension, Playwright for its end-to-end tests, plus a manual checklist in Chrome.
- **Observability:** OpenTelemetry traces, Lograge request logs and Yabeda metrics, viewed in Grafana. Local
  development only. See [Observability](#observability).
- **CI/CD:** GitHub Actions.
- **Web APIs:** RESTful JSON. See [ADR: REST for web APIs](adrs/2026-11-06-use-rest-web-apis.md).
- **Methodology:** the web app follows [Twelve-Factor App](https://12factor.net/). See [ADR: Twelve-Factor
  App](adrs/2026-11-06-twelve-factor-app.md).

## Deliverables

There are two independently built and released deliverables in this monorepo:

- **web/**: a Ruby on Rails app. It serves the web app (register and confirm the email, log in with a password or
  Google, reset a password, unlock an account, edit or delete the account, list and delete clippings, add and
  remove their labels, delete labels) and a REST-ful API the extension uses to manage clippings.
- **extensions/chrome/**: a Chrome Manifest V3 extension in plain JavaScript that captures selected text and sends it to the Rails app. Chrome is the first target browser. Extensions for other browsers, if added later, will live next to it under `extensions/<browser>/`.

## Project layout

```
clippy2/
├── .github/
│   └── workflows/                  # GitHub Actions CI/CD workflows
│       ├── ci-web.yml              # CI for web/
│       ├── ci-extension-chrome.yml # CI for extensions/chrome/
│       └── ci-e2e-chrome.yml       # End-to-end tests of the extension against web/
├── docs/                           # All project documentation goes here
│   └── adrs/                       # Architecture Decision Records
│       └── ...
├── specs/                      # feature specifications
├── deploy/                     # All deployment scripts go here
│   └── local/                  # Deployment scripts for local environment
│       ├── docker-compose.yml  # Local service dependencies (PostgreSQL, Mailpit and the Grafana stack)
│       ├── otelcol-config.yaml # Collector that receives the telemetry of web/
│       └── grafana/            # Grafana dashboards
├── web/                        # Monolithic rails app
│   ├── app/controllers/
│   ├── app/models/
│   ├── spec/                              
│   ├── Procfile.dev                       
│   └── .env.example                       
└── extensions/                 # Browser extension apps
    └── chrome/                 # Chrome browser extension app
        ├── package.json
        ├── pnpm-lock.yaml
        ├── e2e/                # End-to-end tests
        └── src/                # The extension Chrome loads, with unit tests (*.test.js) beside the modules
            ├── manifest.json
            ├── config.js
            ├── background/     # Service worker, runs when the user clips
            ├── sidepanel/      # Side panel, runs while it is open
            ├── shared/         # Used by both
            └── icons/          # Assets
```

### Chrome extension modules

```
extensions/chrome/src/
├── background/
│   ├── service-worker.js       # Entry point, connects Chrome events
│   ├── menu.js                 # The "Clip to Clippy" menu item
│   ├── clip.js                 # Reads the selection, saves it and reports the outcome
│   └── notifications.js        # The failure notification and its click
├── sidepanel/
│   ├── sidepanel.html
│   ├── sidepanel.js            # Container for the login, the current page and the last clip failure
│   ├── clippings.js            # The current page's clippings
│   └── messages.js             # Messages the two above share
└── shared/
    ├── api.js                  # All calls to the Web API
    ├── last-clip.js            # The outcome of the last clip
    ├── failure-messages.js     # What the user is told for each failure reason
    └── badge.js                # The badge on the toolbar icon
```

- **Import rules:** `background/` and `sidepanel/` never import from each other, and `shared/` imports from neither.
  ESLint enforces this for `import` statements, but not for types imported in JSDoc. The two parts communicate only
  through `shared/last-clip.js`, which keeps the last clip in `chrome.storage.session`.
- **Web API access:** `shared/api.js` is the extension's only way to call the Web API. Entry points pass `fetch` to
  `createClippyApi`, and no other module calls `fetch` or sees a `Response`, a status code or an `/api/v1` path. Its
  operations return `{ ok: true }`, with the result if there is one, or `{ ok: false, reason }` and do not throw when
  a request fails.
- **Side panel:** `sidepanel.js` reads the active tab of its own window again on every tab event, which needs the `tabs`
  permission. When the page changes, it replaces the `Clippings` component with a new one, so late answers for the
  previous page change nothing the user sees. It sends no page URL before the user is known to be logged in, nor while
  "Log in" is shown. A saved clip proves the login, so one from the current page also replaces "Log in".
- **Refreshing the list:** a saved clip from the current page, which `shared/last-clip.js` reports, and the panel
  regaining focus both load the newest clippings again. The list is redrawn only if their ids, their labels or the
  cursor changed, so an unchanged list keeps expanded texts and clippings added by "Load more". A failed refresh leaves
  the list alone, and shows "Clippy could not be reached." if nothing is listed.
- **Labels in the side panel:** `GET /api/v1/clippings` returns the label names of each clipping in alphabetical order,
  and the panel shows them as plain text in that order. They are changed only in the web app.

### Labels in the web app

- **One label per spelling:** `Label` stores the name and a case-folded copy, made in Ruby because PostgreSQL's
  `lower()` depends on the locale. The copy is unique per user and sorted with the ICU root collation. Two requests that
  add the same label at once both succeed, because the one refused by a unique index uses the other's row.
- **Popover:** the server renders it with the label list into the clipping each time it opens, so the list is current,
  and answers changes with Turbo Streams that touch only that clipping. `label_popover_controller.js` closes it, moves
  the focus and counts the labels to add on the button.
- **Removing a label:** the answer replaces only that label's row in an open popover, because the server does not know
  the unsent choices. It succeeds for a label id that is not one of the user's, without telling why there is no label.
- **Deleting a label:** `LabelsController` answers in the same way, and takes the label off every clipping on the page.
  The number of clippings in the confirmation is part of the delete button, so adding or removing a label and deleting a
  clipping also replace the buttons that are out of date. Turbo does not cache the clippings list, because it would show
  deleted labels when the user goes back to another page.
- **Quick changes:** Turbo aborts a form submission when the next one or a page visit starts, and its answer is lost.
  In the clippings list, `application.js` lets a change survive the next submission from the list, and aborts it only
  when the user leaves. Two answers can arrive in the reverse order, and the page may then show something outdated
  until it is reloaded.
- **Adding is all or nothing:** `Clipping#add_labels` adds the chosen labels and the written one in one transaction. It
  locks the chosen labels, so one that is deleted at the same moment is either refused or added before the deletion.

## Observability

In local development the web app's telemetry goes through an OpenTelemetry collector to the stores behind Grafana, all
in the `otel-lgtm` container. The app also runs without it. Code paths below are in `web/`. See
[ADR: Grafana stack](adrs/2026-12-23-use-grafana-stack-for-observability.md),
[ADR: OpenTelemetry for traces only](adrs/2026-12-23-use-opentelemetry-for-traces-only.md) and
[how to query the telemetry](OBSERVABILITY.md).

- **Traces:** the app pushes them to the collector on port 4318, which stores them in Tempo. See
  `config/initializers/tracing.rb`.
- **Request logs:** the app writes JSON lines to `stdout`, and `bin/dev` copies all output to `log/development.log`. The
  collector reads that file and stores only the request lines in Loki. See `config/initializers/request_log.rb` and
  `Procfile.dev`.
- **Metrics:** the app serves them on port 9394, and the collector scrapes them into Prometheus. See
  `lib/metrics_server.rb`, and `request_metrics.rb` and `clippy_metrics.rb` in `config/initializers/`.
- **Requests refused by Devise:** Devise answers them outside the controller, so the controller's event has no status.
  The middleware in `config/initializers/refused_requests.rb` holds the event until the answer is known, then publishes
  it again for the request log and the metrics. To skip the first event, `request_metrics.rb` prepends a module to an
  internal class of `yabeda-rails`, which an upgrade of the gem can break.
- **Sensitive values:** `tracing.rb` filters sensitive URL parameters and keeps only the type of exceptions before
  traces leave the app. Request lines have no URL parameters or exception messages. All other output can hold SQL
  values, emails and tokens, so the filter in `deploy/local/otelcol-config.yaml` must match the shape of the request
  lines.

## Security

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

## Deployment

## Local (`deploy/local`)

- Use docker compose to deploy the external services, PostgreSQL, Mailpit and the Grafana stack. Mailpit catches
  account emails on SMTP port 1025 and shows them at http://localhost:8025. Grafana is at http://localhost:3001.
- Use `.env` for environment variables used by the web app. Copy `web/.env.example` to `web/.env`. See
  [web/README.md](../web/README.md).

## CI/CD

- Use GitHub Actions 
- Pipelines:
  * A release pipeline that runs on every  (TBD)
  * A release pipeline for the chrome extension (TBD)

## Risks (verify early)

- **Cookie + Origin behaviour from the MV3 service worker.** Confirm with a quick spike that Chrome sends the `SameSite=Lax` session cookie and an `Origin: chrome-extension://<id>` header on the `fetch` POST to `localhost:3000`. If either is not true, fall back to D5's alternative (bearer token issued to the extension).
- **Selection inside iframes and cross-origin frames.** Run `executeScript` against `info.frameId`. If a frame is not scriptable, fall back to `info.selectionText`, which loses line breaks.
