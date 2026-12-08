# Rails monolith for the web app and backend

## Status

Accepted (2026-11-06)

## Context

Clippy needs a web app and a backend endpoint the browser extension posts clippings to.

## Decision

Build a single Ruby on Rails application that serves both:

- the web app, as server-rendered views with Hotwire (Turbo, Stimulus), and
- a small JSON API (`/api/...`) used by the browser extension.

There is no separate SPA frontend or standalone API service.

## Consequences

- Rails is a highly opinionated framework with strict conventions that may steer the coding agents effectively.
- Highly interactive UI later may push the limits of Hotwire. Stimulus can be extended, or individual components can be adopted, rather than splitting the app.
- Any future non-browser clients use the same JSON API, which will need its own auth story beyond the session cookie (see [Extension security ADR](2026-11-06-extension-security.md)).
