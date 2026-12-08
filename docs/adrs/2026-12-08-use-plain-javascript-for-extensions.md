# Use plain JavaScript for browser extensions

## Status

Accepted (2026-12-08)

## Context

The Chrome extension (`extensions/chrome/`) captures selected text through a context menu and sends it to the Rails
API with a single `fetch` POST. It is loaded unpacked in developer mode. We need to choose between JavaScript and
TypeScript.

## Decision

Extensions are written in plain JavaScript (ES modules), with no build step. Type checking is optional and done through
JSDoc annotations, `// @ts-check` and `@types/chrome`.

## Alternatives considered

- **TypeScript.** Gives static types, but requires a compile or bundle step before Chrome can load the extension. For
  a few hundred lines of code, the cost outweighs the benefit (KISS, YAGNI).

## Consequences

- The `extensions/chrome/` directory can be loaded into Chrome as is, with no build tooling.
- Type safety is weaker. JSDoc with `// @ts-check` recovers part of it in editors.
- Revisit this decision if the extension grows significantly (more browsers, shared code, a complex API client).
  Migrating then is straightforward, since JSDoc-typed JavaScript converts easily to TypeScript.
