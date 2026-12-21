---
name: implement-task
description: "Implement a single assigned coding task end to end. Use when the user assigns a specific coding task to implement and deliver."
---

# Goal

Deliver one coding task as a reviewed and verified pull request.

## User input

The user is expected to provide the **TASK**: a description of a change to implement,
optionally with additional supporting resources that provide context.

The user may also provide a **TRAIL**: a path to a markdown file that keeps an audit trail of
implemented tasks.

If the task description is missing, is ambiguous or references resources you 
cannot access, stop and inform the user.

## Core rules

- Assume that the user is AFK. When a decision is needed, pick the option that 
  best fits the requirements or the project's architecture and proceed. Record 
  each decision and its rationale in the PR under "Decisions for review". Stop 
  only for the following reasons:
  * A gap or ambiguity is critical. It is critical when plausible interpretations
    lead to materially different externally observable behavior, data, or contracts,
    and neither the provided requirements nor the codebase clearly favors one.
  * No option is safe.
  * Your decision leads to a destructive or irreversible action.
- Keep the changes scoped to the TASK. Do not add unrequested behavior or 
  unrelated changes.
- Give subagents a sparse brief. Do not replicate information that already 
  exists in the codebase. Where possible use pointers instead, such as paths to
  files, commit hashes, etc.
- Treat subagent reports as claims. Check key claims before acting on them.
- Never merge pull requests into the mainline, unless explicitly asked by the
  user.
- If a TRAIL is given, append a record of the task to it before returning, whether the task
  is done or stopped (see step 7). The trail is append only. Never edit or remove existing
  content, and if the task was attempted before, append a new record rather than changing
  the old one. Never write secrets into the trail.

## Workflow

### 1. Understand the task

- Read the task description and every resource provided by the user (specs, plans, issues, docs).
- Extract the expected behavior, acceptance criteria, constraints, and out-of-scope items.

### 2. Explore the codebase

Spawn an exploration subagent with a fresh context to assess the impact of the changes in the
codebase. Ask to explore without editing any files:

- Files and modules the change affects with the reason for each.
- Existing tests that may be affected by the change.
- Documentation that must change with the behavior.
- Relevant contracts, architectural constraints, and patterns to follow.
- Save your notes in a temporary session file outside the repository that can be referenced
  by other subagents.

Call out any gaps, ambiguity or open questions that block development and if needed escalated
to the user. Don't proceed unless this step has finished. 

### 3. Create a list of ground-truth test scenarios

Spawn a subagent with a fresh context to create a list of test scenarios. Instruct it to:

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
  the requirement or acceptance criteria they enable. 

### 4. Implement 

Make sure work happens on a feature branch, not the default branch. If no
feature branch is available create one following the specification's name:
`feature/<spec-file-name>`.

Spawn a coding subagent with a fresh context instructing it to implement the task using the `tdd`
skill (if available). Brief it with:

- Pointers to the task, acceptance criteria, and constraints from step 1.
- Pointer to the test scenario list file from step 3.
- Pointers to the findings from step 2 (affected files, tests, docs, contracts). These 
  should be treated as a starting point not an authoritative list of files that need to change. 
  The subagent is free to explore the codebase as needed and revise the list if necessary.
- Ask to run pre-commit checks before returning and make sure they pass.

### 5. Verify

Spawn a verification subagent with a fresh context to review the generated code and identify 
critical problems that need fixing. Ask for:

- Use the `verify` skill if available.
- Evidence-backed findings without file edits. 
- Run the broadest verification command the project defines, as documented in project 
  instructions or build files.

Delegate findings to the previous coding subagent to fix them. Repeat the review if the fixes were
substantial, re-using the previous verification and coding subagents as needed.

### 6. Create or pull request (or update it)

- Commit the changes with a clear message following the project's conventions.
- Open a pull request (if one is not available) and push your changes. If a PR is already present use it.
- Wait until the CI/CD checks are all green. If they fail, spawn a troubleshooting subagent to 
  identify the cause. Delegate the fix back to the existing coding subagent. Then push upstream and 
  verify the fix.

### 7. Record the trail

Skip this step if no TRAIL was given. Otherwise, also run it when stopping at any earlier step.

- Append one record to the TRAIL using `references/task-record-template.md`. Create the file if
  it does not exist.
- Build it from the test scenario file (step 3), the checked subagent reports (steps 4 and 5)
  and the CI results (step 6). Record "Decisions for review" as assumptions. Leave out sections
  a stopped task never reached, and say so.
- Commit the record. Push it, unless the caller said it will push it.

## Reporting

When done, report:

- The pull request link.
- The TRAIL path, if a record was appended.
- A short summary of the change and the files affected.
- The list of identified test scenarios traced to the corresponding requirements and acceptance criteria. 
- Code review findings and how each was resolved or why it was skipped.
- Evidence that proves that the code delivers what was intended and why it works (including verification 
  commands run and their results).
- If the CI/CD pipeline failed, mention why and how it was fixed.
- Anything left unresolved or needing the user's attention.
