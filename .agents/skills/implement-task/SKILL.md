---
name: implement-task
description: "Implement a single assigned coding task end to end. Use when the user assigns a specific coding task to implement and deliver."
---

# Goal

Deliver one coding task as a reviewed and verified pull request.

## User input

The user is expected to provide the **TASK**: a description of a change to implement,
optionally with additional supporting resources that provide context.

If the task description is missing, is ambiguous or references resources you 
cannot access, stop and inform the user.

## Boundaries

- Assume that the user is AFK. When a decision is needed, pick the option that 
  best fits the requirements or the project's architecture and proceed. Record 
  each decision and its rationale in your report under "Assumptions made". Stop 
  only for the following reasons:
  * A gap or ambiguity is critical. It is critical when plausible interpretations
    lead to materially different externally observable behavior, data, or contracts,
    and neither the provided requirements nor the codebase clearly favors one.
  * No option is safe.
  * Your decision leads to a destructive or irreversible action.
  * Critical findings or verification command failures remain after the last round in step 4.
- Keep the changes scoped to the TASK provided. Do not add unrequested behavior or 
  unrelated changes.
- Give subagents a sparse brief. Do not replicate information that readily exists
  in the codebase. Use pointers instead, such as paths to files, commit hashes,
  etc.
- Do not add requirements to a subagent brief. If you see a risk that the task does
  not mention, pass it on as a question and say that it is not part of the task.
- Treat subagent reports as claims. Check key claims before acting on them.
- Never commit or merge pull requests into the mainline, unless explicitly asked by 
  the user.

## Workflow

### 1. Understand the task

- Read the task description and every resource provided by the user (specs, plans, issues, docs).
- Extract the expected behavior, acceptance criteria, constraints, and out-of-scope items.

### 2. Create a list of ground-truth test scenarios

Spawn a subagent with a fresh context to create a list of test scenarios. Instruct it to:

- Explore the codebase to identify files and contracts that are affected by the task.
- Identify the expected behavior directly from the specifications and acceptance criteria.
- Identify edge cases and failure modes.
- Create a list of vertical test scenarios that exhaustively cover the expected behavior and
  edge cases.
- Map each test scenario's expectations directly to specifications, requirements and acceptance
  criteria provided by the user.
- Align test scenarios with existing architecture/design and established contracts.
- Test scenarios must be independent of the implementation. Name them after the behavior they 
  enable, not implementation internals.
- Keep each test scenario focused on one behavior derived from the specification or acceptance
  criterion.
- Save the list of proposed test cases in a temporary session file outside the repository that 
  can be referenced by other subagents. Make sure that each test case can be traced back to 
  the requirement or acceptance criterion it enables.

### 3. Implement 

Make sure work happens on a feature branch, not the default branch. If no feature branch is 
available create one branched from the mainline, following a short description of the feature:
`feature/<feature-description>`.

Spawn a coding subagent with a fresh context instructing it to implement the task using the `tdd`
skill (if available). Brief it with:

- Pointers to the task, spec, design and context documents provided by the user. **Do not** copy 
  their content.
- Pointer to the test scenario list file from step 2.

### 4. Verify

Before delegating any work to the reviewers, make sure the codebase passes all checks. Run the
broadest verification command the project defines, as documented in project instructions or build
files. Have the coding subagent from step 3 fix any failures, for at most 2 rounds.

Once all checks pass, spawn 3 reviewer subagents in parallel, each with a fresh context:

| Reviewer | Perspective | Skill (if available) |
| --- | --- | --- |
| Product | Does the change deliver what the task asks for? | `verify-code` |
| Code | Is the code correct and free of bugs? | `code-review` |
| Security | Does the change introduce vulnerabilities? | `security-review` |

Brief each one with pointers to the task and the exact change to review, including uncommitted
work and excluding earlier tasks on the same branch. Ask for:

- Evidence-backed findings without file edits.
- Each finding marked as critical (cannot merge unless fixed) or non-critical.

Give each reviewer the verification command and its result, and tell them not to rerun it, even if
their skill asks for it. They may run targeted tests to confirm a specific finding.

Once all 3 have reported:

1. Delegate every finding to the same coding subagent to fix. Merge duplicates, but keep track of
   which reviewers raised each one. When it returns, make sure the codebase still passes all
   checks, with the same cap of 2 rounds.
2. Have the same reviewer subagent that raised a finding check its fix. If several raised it, each
   one checks it.
3. Repeat for findings that are still open or that the fixes introduced, for at most 2 rounds of
   fix and check per reviewer.

If checks still fail or critical findings remain after their 2 rounds, stop, report the task as
blocked and escalate to the user. List non-critical findings that remain under "Issues found" and
proceed.

## Reporting

When finished, report back using the following format.

```markdown
## <task id> <one line task objective>

- **Outcome:** completed | blocked. If blocked, why and what is needed to unblock.
- **Date:** <YYYY-MM-DD>
- **Branch:** <branch name>

### Test scenarios

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| <behavior under test> | <reference to requirement or acceptance criterion> | <file and test name> | pass / fail / not run |

### Files changed

| Path | Reason |
| --- | --- |
| <repository relative path> | <why it changed in 1 sentence> |

### Assumptions made

- <assumption or decision made without the user>. Rationale: <explain why in 1 sentence>.

### Issues found

- **<exploration | product review | code review | security review | CI | other>:** <issue>. Resolution: <how it was fixed, or why it was skipped or left open>.

### Verification

- `<command run>`: <result>, with a short excerpt of the relevant output.
- <acceptance criterion or completion criterion>: <evidence that it holds>.
```