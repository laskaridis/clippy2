## When editing files

- Keep lines to 120 characters long.

## Environment setup

- Use `asdf` to manage tooling. Tools used are in `.tool-versions`.
- Use `bundler` to manage dependencies in web/. `Gemfile.lock` is an
  auto-generated file.
- Use `pnpm` to manage dependencies in extensions/chrome/. `pnpm-lock.yaml` is 
  an auto-generated file.
- The project uses a python virtual environment under `.venv/` for langfuse
  integration. Python is not used in this project other than that purpose.
- Use `.env` files to manage env variables:
  * env variables for `web/` application go in `web/.env`. They are loaded by 
    the application using `dotenv-rails`. They must match `deploy/local/.env`.
  * General purpose env variables for tooling go to `HOME/.env` and `HOME/.envrc`
    and are managed by `direnv`.

## Commands

- Use `make web:check` to run all pre-commit checks for `web/`.
- Use `make chrome:check` to run all pre-commit checks for `extensions/chrome`.

