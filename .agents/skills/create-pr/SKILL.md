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
- **Issues found**. These are the problems listed in the `implement-task` reports, or in the audit trail (`<feature-slug>.trail.md`) if there is one.

## Workflow

1. First collect relevant inputs as listed above.
2. Identify changes that need human review using the heuristics below.
3. Trace every acceptance criterion to its evidence. A criterion without concrete evidence is **unverified**.
4. Identify known issues left open using the rules below.
5. Follow the template below, exactly. Keep every section. Write "None" when a section is empty, so reviewers know it was considered.
6. Call the project-specific tooling to create the PR (prefer CLI tooling over MCP):
   - If an MR exists, update its title and description, never open a second one.
   - Otherwise create one targeting the project's mainline or any other branch explicitly required by the user or by this project.
7. Report the MR URL back to the caller.

## Template

Use the following template for the MR description. Keep the headings and their order. Remove the guidance in angle brackets.

```markdown
# <MR title> 

## What changes and why

<2 to 4 sentences of the rationale, the user or business problem, the chosen approach, and the main trade-off. No file list, diff shows that.>

## Human review focus

1. **<What makes the change risky.>** <What could go wrong in production, who will be affected, and how will we notice.> <What a person needs to decide or check, and why.> <See: path/to/file, omit if not applicable.>
2. ...

## Assumptions made

- <List only assumptions and decisions that affect users, data, security or compatibility, explaining their source or reasoning and the consequences if wrong. Leave the rest in the task report or the audit trail.>

<Or "None".>

## How changes were verified

- <List how the changes were verified, including test names/plans, commands run and results.>
- <Provide links to any relevant pipelines, test runs, or deployed environments.>
- ...

**Not verified:**

- <Explicitly list criteria or behaviour without evidence, and what was not exercised (e.g. real Kafka, prod data volumes). Or "None".>

## Known issues left open

- <Issue, its effect on the user, and why it was not fixed. Link a ticket if there is one.>

<Or "None".>

## Scope deviations

- <List here any additional work that was added, dropped or changed beyond the initial task scope, with reason.>

<Or "None".>
```

## Known issues

- List every reported issue that is still present in the delivered code. Judge by the meaning of its resolution, not the wording. An issue marked "accepted", "left" or "skipped" may still be open.
- Leave out behavior that the specification explicitly accepts.
- Say when an issue can only be reached in some cases, such as by other clients.
- If an issue contradicts a claim elsewhere in the description, correct the claim.
- Keep known issues apart from "Not verified". That section is for what was not tested, this one is for what is known to be wrong.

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
