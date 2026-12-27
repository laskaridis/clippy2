## When editing files

- Keep lines to 120 characters long.

## Development environment

- Use `asdf` to manage tooling. Tools used are in `.tool-versions`.
- Use `bundler` to manage dependencies in web/. `Gemfile.lock` is an
  auto-generated file.
- Use `pnpm` to manage dependencies in extensions/chrome/. `pnpm-lock.yaml` is 
  an auto-generated file.
- The project uses a python virtual environment under `.venv/` for langfuse
  integration. Python is not used in this project other than that purpose.
- Use `deploy/local/docker-compose.yml` to deploy locally all external services needed
  by the application.
- Use `.env` files to manage env variables:
  * env variables for `web/` application go in `web/.env`. They are loaded by 
    the application using `dotenv-rails`. They must match `deploy/local/.env`.
  * General purpose env variables for tooling go to `HOME/.env` and `HOME/.envrc`
    and are managed by `direnv`.
- Use `pre-commit` to manage git hooks. Hooks are defined in `.pre-commit-config.yaml`. Run `pre-commit install`
  once per clone to enable them. The secrets scan hook requires `gitleaks` to be installed.

### Claude Code cloud sessions

- `bin/cloud-setup.sh` installs everything above at the start of each cloud session, from the `SessionStart` hook. It
  reads the versions from `.tool-versions`, `.pre-commit-config.yaml` and `packageManager` in
  `extensions/chrome/package.json`, so change a version there and not in the script. Only `gcx`, `direnv` and
  `pre-commit` are pinned in the script.
- `asdf` is not used in the cloud. The script downloads prebuilt binaries instead.
- Run `clippy-up` once per session to start Docker and the local services and to prepare the database.

## Telemetry

- Query the metrics, request logs and traces of `web/` with `gcx` when you investigate failing or slow requests. Read
  [docs/OBSERVABILITY.md](docs/OBSERVABILITY.md) first.

## Commands

- `make local:env:up` starts the local external services and `make local:env:down` stops them.
- `make web:check` runs all pre-commit checks for `web/`.
- `make chrome:check` runs all pre-commit checks for `extensions/chrome`.
- `make secrets:check` scans the whole git history for leaked secrets with `gitleaks`. Requires `gitleaks` installed.

## Environment troubleshooting

When you are facing an environment issue, first check this section to find a solution.

- When specs or the web app fail because the database or any other environment dependency is not running (e.g.
  connection refused):
  * **DO:** Run `make local:env:up` to start the environment.
  * **DON'T:** Launch a throwaway container using `docker run` or `docker compose` directly.
