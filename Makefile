# How many processes run the specs. CI sets its own number.
SPEC_PROCESSES := 4

# Created from the example only when missing, so local changes are kept.
web/.env:
	cp web/.env.example $@

.PHONY: web\:start

# Starts the web app on port 3000, or on PORT. Creates the database if it is missing and runs pending migrations first.
# Expects the local services to run.
web\:start: web/.env
	cd web && bin/rails db:prepare
	cd web && bin/dev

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
	cd web && RAILS_ENV=test bin/rails "parallel:create[$(SPEC_PROCESSES)]"
	cd web && COVERAGE=true bundle exec parallel_rspec -n $(SPEC_PROCESSES)

# The code to mutate, relative to web/. Set it to check less, e.g. SOURCES=app/models/label.rb.
SOURCES = $(patsubst web/%,%,$(shell find web/app -name '*.rb') web/lib/metrics_server.rb)

.PHONY: web\:mutate

# Changes the web app's code bit by bit and reports the changes that no spec notices. Leaves out the slow browser specs.
# Takes more options in ARGS, e.g. ARGS="--since main". Expects the local services to run.
web\:mutate:
	cd web && RAILS_ENV=test bundle exec mutineer run $(SOURCES) \
		--test 'spec/{models,requests,channels,lib}/**/*_spec.rb' $(ARGS)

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

.PHONY: local\:env\:kill

local\:env\:kill: deploy/local/.env
	cd deploy/local && docker compose down -v
