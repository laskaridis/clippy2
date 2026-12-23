---
paths:
  - "docs/adrs/**/*.md"
---

# Accepted ADRs are immutable

- NEVER edit, rename or delete an ADR under `docs/adrs` whose status is `Accepted`. This includes its status, small
  corrections and amendments.
- To revise or supersede a decision in an accepted ADR, create a new proposal with the `create-adr` skill and link to
  the old ADR in the new one's `Status` section. Leave the old ADR unchanged.
