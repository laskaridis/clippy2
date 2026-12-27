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
  each decision and its rationale in the PR under "Decisions for review". Stop 
  only for the following reasons:
  * A gap or ambiguity is critical. It is critical when plausible interpretations
    lead to materially different externally observable behavior, data, or contracts,
    and neither the provided requirements nor the codebase clearly favors one.
  * No option is safe.
  * Your decision leads to a destructive or irreversible action.
- Keep the changes scoped to the TASK provided. Do not add unrequested behavior or 
  unrelated changes.
- Give subagents a sparse brief. Do not replicate information that readily exists
  in the codebase. Use pointers instead, such as paths to files, commit hashes,
  etc.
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

Spawn a verification subagent with a fresh context to review the generated code and identify 
critical problems that need fixing. Ask for:

- Use the `verify-code` skill if available.
- Evidence-backed findings without file edits. 
- Run the broadest verification command the project defines, as documented in project 
  instructions or build files.

Delegate findings to the previous coding subagent to fix them. Repeat the review if the fixes
were substantial, re-using the previous verification and coding subagents as needed.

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

- **<exploration | review | CI | other>:** <issue>. Resolution: <how it was fixed, or why it was skipped or left open>.

### Verification

- `<command run>`: <result>, with a short excerpt of the relevant output.
- <acceptance criterion or completion criterion>: <evidence that it holds>.
```