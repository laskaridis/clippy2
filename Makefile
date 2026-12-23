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
	cd web && bundle exec rspec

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

.PHONY: local\:gcx\:env

# Prints the env variables gcx needs, with a new read only token for the local Grafana. See docs/OBSERVABILITY.md.
# Grafana refuses a name it already has. The blank line keeps the output apart from a last line without a newline.
local\:gcx\:env:
	@set -e; \
	accounts=http://localhost:3001/api/serviceaccounts; \
	body="{\"name\":\"gcx-$$(date +%s)-$$$$\",\"role\":\"Viewer\"}"; \
	id=$$(curl -sS --json "$$body" $$accounts | jq -er '.id // error(.message)'); \
	token=$$(curl -sS --json "$$body" $$accounts/$$id/tokens | jq -er '.key // error(.message)'); \
	printf '\nGRAFANA_SERVER=http://localhost:3001\nGRAFANA_ORG_ID=1\nGRAFANA_TOKEN=%s\n' "$$token"; \
	echo GCX_TELEMETRY=disabled
