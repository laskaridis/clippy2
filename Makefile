.PHONY: web\:check

# Runs every verification check for the web app. Expects the test database and Tailwind build to be ready.
web\:check:
	cd web && bundle exec bin/rubocop
	cd web && bundle exec erb_lint --lint-all
	cd web && bundle exec reek app lib config spec
	cd web && bundle exec bin/brakeman --no-pager
	cd web && bundle exec bin/bundler-audit check --update
	cd web && bundle exec bin/importmap audit
	cd web && RAILS_ENV=test bundle exec database_consistency
	$(MAKE) web:openapi:check
	cd web && bundle exec rspec

.PHONY: web\:openapi

# Generates the OpenAPI file of the Web API from its specs in web/spec/requests/api_docs.
web\:openapi:
	cd web && RAILS_ENV=test bundle exec rake rswag:specs:swaggerize

.PHONY: web\:openapi\:check

# Fails if the committed OpenAPI file differs from a new one, which is generated aside to leave the committed one alone.
web\:openapi\:check:
	cd web && RAILS_ENV=test OPENAPI_ROOT=tmp/openapi bundle exec rake rswag:specs:swaggerize
	@cd web && diff -u openapi/v1/openapi.yaml tmp/openapi/v1/openapi.yaml || \
		{ echo "web/openapi/v1/openapi.yaml is out of date. Run make web:openapi and commit it."; exit 1; }

.PHONY: chrome\:check

# Runs every verification check for the Chrome extension, except the end-to-end tests, which need the web app.
chrome\:check:
	cd extensions/chrome && pnpm lint
	cd extensions/chrome && pnpm format:check
	cd extensions/chrome && pnpm typecheck
	cd extensions/chrome && pnpm audit
	cd extensions/chrome && pnpm test:coverage

.PHONY: secrets\:check

# Scans the git history for leaked secrets.
secrets\:check:
	gitleaks git --no-banner --redact

# Created from the template only when missing, so local changes are kept.
deploy/local/.env:
	cp deploy/local/.env.template $@

.PHONY: local\:env\:up

# Starts the external services the app needs locally and waits until they are ready.
local\:env\:up: deploy/local/.env
	cd deploy/local && docker compose up -d --wait

.PHONY: local\:env\:down

# Stops the local services. Keeps the database, but not the telemetry. Compose needs the .env file to stop them too.
local\:env\:down: deploy/local/.env
	cd deploy/local && docker compose down
