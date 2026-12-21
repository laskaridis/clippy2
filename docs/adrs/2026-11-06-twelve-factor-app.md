# Adopt the Twelve-Factor App methodology

## Status

Accepted (2026-11-06)

## Context

The PoC runs only locally, but it is expected to grow (search, labelling) and eventually be deployed. Decisions made now about configuration, state and logging decide how painful that move will be. The [Twelve-Factor App](https://12factor.net/) methodology is a widely used baseline for building services that are portable across environments and easy to deploy and scale.

## Decision

The Rails web app (`web/`) follows all twelve factors from the start:

The Chrome extension is client software, not a service, so the methodology does not apply to it. Its backend URL stays a code constant for the PoC.

## Consequences

- The app can be deployed to any twelve-factor-friendly platform (container, PaaS) by setting env vars, with no code changes.
- Statelessness keeps the cookie-based session design ([Extension security ADR](2026-11-06-extension-security.md)) safe to scale horizontally, because sessions live in the database.
- Local setup needs an env file (copied from `.env.example`) and Docker for PostgreSQL. Missing required variables must fail fast at boot with a clear error.
- Not using Rails encrypted credentials departs from the Rails default. Secrets are managed by the environment or platform instead.
- Future additions (background jobs, file storage for images, search) must also be attached backing services configured by env vars, e.g. no images on local disk.

## Amendment (2026-12-21)

- The remark that sessions live in the database is superseded by the
  [Devise authentication ADR](2026-12-21-use-devise-for-authentication.md). Sessions are now held in cookies, which
  also keeps the app stateless server-side.
