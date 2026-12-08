# PostgreSQL as the persistence engine

## Status

Accepted (2026-11-06)

## Context

Clippy stores users, sessions and clippings. The PoC only needs simple CRUD, but the next iterations will add search over clipped text and labelling. SQLite (the Rails 8 default) would need no setup, but it has more limited full-text search and would likely force a migration once search arrives.

## Decision

Use PostgreSQL as the only datastore for the Rails app, from the PoC onwards.

## Consequences

- Built-in full-text search (`tsvector`, GIN indexes) is available for the upcoming search feature without adding a search service.
- Rich types (e.g. arrays, JSONB) and constraints are available for labels and metadata later.
- Local development needs a running PostgreSQL server, which adds a setup step compared with SQLite.
- Production-grade from the start, so no database migration is needed when moving beyond the PoC.
