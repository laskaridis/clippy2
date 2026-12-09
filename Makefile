.PHONY: web\:check

# Runs every verification check for the web app. Expects the test database and Tailwind build to be ready.
web\:check:
	cd web && bin/rubocop
	cd web && bundle exec reek app lib config spec
	cd web && bin/brakeman --no-pager
	cd web && bin/bundler-audit
	cd web && bin/importmap audit
	cd web && bundle exec rspec
