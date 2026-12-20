.PHONY: web\:check

# Runs every verification check for the web app. Expects the test database and Tailwind build to be ready.
web\:check:
	cd web && bundle exec bin/rubocop
	cd web && bundle exec reek app lib config spec
	cd web && bundle exec bin/brakeman --no-pager
	cd web && bundle exec bin/bundler-audit check --update
	cd web && bundle exec bin/importmap audit
	cd web && bundle exec rspec

.PHONY: chrome\:check

# Runs every verification check for the Chrome extension, except the end-to-end tests, which need the web app.
chrome\:check:
	cd extensions/chrome && pnpm lint
	cd extensions/chrome && pnpm format:check
	cd extensions/chrome && pnpm typecheck
	cd extensions/chrome && pnpm audit
	cd extensions/chrome && pnpm test

.PHONY: hooks\:install

# Points git at the versioned hooks in .githooks, which scan staged changes for secrets.
hooks\:install:
	git config core.hooksPath .githooks

.PHONY: secrets\:check

# Scans the git history for leaked secrets.
secrets\:check:
	gitleaks git --no-banner --redact
