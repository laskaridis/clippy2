.PHONY: web\:check

# Runs every verification check for the web app. Expects the test database and Tailwind build to be ready.
web\:check:
	cd web && bin/rubocop
	cd web && bundle exec reek app lib config spec
	cd web && bin/brakeman --no-pager
	cd web && bin/bundler-audit
	cd web && bin/importmap audit
	cd web && bundle exec rspec

.PHONY: chrome\:check

# Runs every verification check for the Chrome extension, except the end-to-end tests, which need the web app.
chrome\:check:
	cd extensions/chrome && pnpm lint
	cd extensions/chrome && pnpm format:check
	cd extensions/chrome && pnpm typecheck
	cd extensions/chrome && pnpm audit
	cd extensions/chrome && pnpm test
