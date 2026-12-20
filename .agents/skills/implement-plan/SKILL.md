---
name: implement-plan
description: "Implement every pending task of a task plan, one task at a time, using the implement-task workflow. Use when the user wants a whole plan delivered end to end."
argument-hint: <path to PLAN>
disable-model-invocation: true
---

# Goal

Deliver every pending task of a task plan as one reviewed and verified pull request,
implementing tasks one at a time in dependency order.

## Prerequisites

This workflow needs the `verify-plan`, `implement-task`, `tdd`, `verify` and `create-pr` skills in the user's project.
Look for each one in the project's skills directory. Install any that are missing with
`npx skills add laskaridis/skills@<skill-name> -p -y`, and do not commit the installed files with
task changes. If an install fails, stop and inform the user.

## User input

The user is expected to provide the **PLAN**: a JSON task plan as produced by the `create-plan` skill.

If the plan is missing, is not valid JSON, or does not follow that schema, stop and inform the user.

## Core rules

- Assume that the user is AFK once implementation starts. Plan validation in step 1 is the
  only point where the workflow waits for the user. Follow the core rules of `implement-task`
  for every task.
- Implement one task at a time. Finish a task completely (committed, pushed, CI green)
  before starting the next, because later tasks build on earlier ones.
- Run each task in this session, not in a subagent. The `implement-task` workflow spawns
  its own subagents, and subagents cannot spawn further subagents.
- Keep every task on the same feature branch and pull request.
- Never edit the plan except to set a task's `status` to `completed`.
- If any task cannot be completed, stop the whole run. Do not skip ahead, because later
  tasks may depend on it, and a partial plan is easier to resume than a tangled one.

## Workflow

### 1. Validate the plan

Spawn one subagent to run the `verify-plan` skill on the plan. Give it:

- The plan path and the repository root. All paths in the plan are relative to the root.
- An instruction to explore the codebase as needed, itself rather than through further subagents.
- An instruction to not edit anything.

Act on the verdict:

- **actionable:** continue.
- **not actionable** or **blocked:** escalate to the user. Present the findings and blockers
  as the subagent reported them, each with the decision or change needed to resolve it. Ask
  the user to either fix the plan and rerun this workflow, or continue with the plan as is.
  Wait for their answer. If they choose to continue, carry the unresolved findings into the
  task records and the final report. A `blocked` verdict caused by a missing or invalid plan
  cannot be continued past, so stop.

Also check that the main checkout has no uncommitted changes, so unrelated changes do not end
up in the PR. If a worktree from a previous run is reused, it may hold uncommitted changes
from the stopped task. Keep them only if they belong to the first pending task, otherwise stop
and inform the user.

### 2. Create the worktree and branch

Isolate the implementation in its own git worktree, so the user's checkout stays untouched.

- If the branch or worktree already exists from a previous run, reuse it.
- Name the branch `feature/<spec-file-name>`.

Do all further work inside the worktree, and give subagents its path. This includes edits to
the plan file, so read and update the plan's copy inside the worktree.

### 3. Implement tasks in order

Repeat until no task is `pending`:

1. Pick the first `pending` task, in plan order, whose dependencies are all `completed`.
   If pending tasks remain but none is ready, the plan is inconsistent. Stop and report.
2. Use the `implement-task` skill to implement it. Use as the TASK:
   - The task's `id`, `objective`, `completion_criteria` and `constraints`.
   - The task's `stories_enabled` and `acceptance_criteria_addressed`, as pointers into
     the specification.
   - Pointers to the specification, design and context documents. Do not copy their content.
   - The branch and PR from previous tasks, if any, so the work continues there.
   - An instruction to open or update the PR with the `create-pr` skill.
3. When the task is done and CI is green, set its `status` to `completed` in the plan and
   commit the plan file with a message such as `Mark TASK-001 completed`. Push it with the
   next task's changes, or on its own after the last task.
4. Keep a short record of the task: PR link, commits, decisions for review, verification
   evidence and anything unresolved. Drop the rest of the task's detail from your working
   notes before moving on.

If `implement-task` stops for any reason, stop the run here and go to reporting.

### 4. Finalize the pull request

Use the `create-pr` skill to update the pull request title and description so they cover the
whole plan, not only the first task. Pass it the plan, the specification and the task records.
Wait for CI to be green.

## Reporting

When done, or when stopped, report:

- The pull request link, the branch and the worktree path.
- Each task with its final status, and for completed tasks a one-line summary of the change.
- Decisions for review collected across tasks.
- Plan findings from step 1 that the user chose to continue past, and how each played out.
- Evidence that the plan's acceptance criteria are delivered, traced to tasks.
- If the run stopped: which task, why, and what the user needs to decide or fix. A rerun
  resumes from the first pending task.
- Anything left unresolved or needing the user's attention.
