---
name: create-pr
description: Create a merge request for the current branch, filling in the description with evidence and references to the ticket. Use when the coding task is finished, verified and ready for human review to merge.
---

## Inputs

Collect these before writing the PR. If an input is missing, say so in the MR. Never invent it.

- **Scope of initial request**. Locate the specification of the coding task(s). This can be one or more tickets, documents or a task prompt the user provided.
- **The diff of changes**. This comes from a git diff of the current branch against the mainline.
- **Verification reports**. These are what the coding and review/verified agents returned in this conversation: commands run, results, and test names.
- **Decisions**. These are key assumptions the coding agents made, plus anything they added, dropped or interpreted differently from the ticket.

## Workflow

1. First collect relevant inputs as listed above.
2. Identify changes that need human review using the heuristics below.
3. Trace every acceptance criterion to its evidence. A criterion without concrete evidence is **unverified**.
4. Follow the template below, exactly. Keep every section. Write "None" when a section is empty, so reviewers know it was considered.
5. Call the project-specific tooling to create the PR (prefer CLI tooling over MCP):
   - If an MR exists, update its title and description, never open a second one.
   - Otherwise create one targeting the project's mainline or any other branch explicitly required by the user or by this project.
6. Report the MR URL back to the caller.

## Template

Use the following template for the MR description. Keep the headings and their order. Remove the guidance in angle brackets.

```markdown
# <MR title> 

## What changes and why

<2 to 4 sentences of the rationale, the user or business problem, the chosen approach, and the main trade-off. No file list, diff shows that.>

## Human review focus

1. <List what needs human review and why (explain what could go wrong).>
2. ...

## Assumptions made

- <List any critical assumptions baked into this PR, explaining their source or reasoning and user-facing consequences (if wrong).>

<Or "None".>

## How changes were verified

- <List how the changes were verified, including test names/plans, commands run and results.>
- <Provide links to any relevant pipelines, test runs, or deployed environments.>
- ...

**Not verified:**

- <Explicitly list criteria or behaviour without evidence, and what was not exercised (e.g. real Kafka, prod data volumes). Or "None".>

## Scope deviations

- <List here any additional work that was added, dropped or changed beyond the initial task scope, with reason.>

<Or "None".>
```

## Heuristics 

This section provides heuristics to help you decide when to promote something for human review.

- Promote to human review what you cannot resolve yourself. Every item must carry one reason it was unanswerable:
  * Information lives outside the repo.
  * Trade-off with no clear right answer based on context.
  * Domain/tacit knowledge involved.
  * Unverifiable in your operating environment (no access to systems or data needed to verify).
- Always route to human review, regardless of size or confidence:
  * Security decisions
  * Schema and data migrations
  * PII
- Promote based on observed uncertainty not perceived difficulty.
- Promote when evidence is weak.
- Promote any impact beyond the diff:
  * Public interfaces and data shapes
  * Operational overhead
  * Cost
  * Backward compatibility
  * Blast radius
- Promote when deviating from or modifying the architecture or core design of the project.
- Promote for human review if gaps or conflicts across the diff and the task specification exist.
- Never promote on volume alone. Lines changed and complexity alone are not routing signals.
- Never route to human judgement what a machine can check mechanistically: linter, type checker, formatter, review agent, etc.
- "Nothing needs human judgment" is a valid output.
