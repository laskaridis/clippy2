---
name: create-adr
description: Capture a significant architectural decision into an ADR file. Use when you have made a decision that is architecturally significant and you want to document it for future reference.
---

# ADR

## What to capture?

Architecturally significant decisions. A decision is architecturally significant when it meets both criteria:

- It is costly to reverse or change after it is taken.
- It introduces an explicit trade-off that influences some of the product's core capabilities: maintainability,
  scalability, security, testability, etc.

Any decision that does not meet both criteria should not be captured in an ADR.

**GOOD ADR examples:**

- Choice of development platform (e.g. Spring Boot vs Quarkus).
- Choice of database (e.g. Postgres vs Elastic).
- Choice of a particular architectural style (e.g. modular monolith vs microservices).
- Choice of an API architecture (e.g. REST vs GraphQL vs gRPC).
- Choice of build platform and tooling (e.g. pnpm vs npm, Gradle vs Maven).
- Choice of platform infrastructure (e.g. Azure vs AWS).
- Choice of a security model (e.g. OAuth2 vs OpenID Connect).

**BAD ADR examples:**

- The API schema for a service endpoint.
- Routine database schema changes (e.g. adding a column or an index).
- Internal design of a single module that can be refactored without affecting others.
- Choice of a utility library that is easy to swap out (e.g. Lodash vs Ramda).
- Choice of a log message format.

## Workflow

1. Check the decision against the criteria above. If it does not qualify, say so and stop.
2. Read the existing ADRs in `docs/adrs`. Identify any that this decision supersedes.
3. Collect the context, the decision, the alternatives considered, the reasons for rejecting them and the
   consequences from the conversation, specs and code.
4. Ask the user for anything missing. Never invent rationale or alternatives.
5. Write the ADR as `Proposed` and show it to the user.
6. Set it to `Accepted` only when the user confirms.

## Content

- The goal of an ADR is to document the why behind the decision, not simply the what or how.
- The reasoning of a decision is more important than the decision itself.
- Each file must contain a single decision.
- After an ADR has been accepted, it must not be modified again, including its status. If the decision is revised, a
  new ADR must be created that supersedes it, referencing the superseded ADR.

## Format

- ADRs are kept under `docs/adrs` and follow `references/adr-template.md`.
- Each file is named `YYYY-MM-DD-title-slug.md`, where `YYYY-MM-DD` is the date the ADR was drafted.
- If an ADR supersedes another ADR, it must link to the old ADR in the `Status` section.
