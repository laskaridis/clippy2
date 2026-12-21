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

The **TRAIL** is the audit trail of the run: a markdown file next to the plan, named after it
with `.plan.json` replaced by `.implement.md`. For example, `specs/checkout.plan.json` gets
`specs/checkout.implement.md`. It holds one record per task attempt, written by `implement-task`.

## Core rules

- Assume that the user is AFK once implementation starts. Plan validation in step 1 is the
  only point where the workflow waits for the user. Follow the core rules of `implement-task`
  for every task.
- Implement one task at a time. Finish a task completely (committed, pushed, CI green)
  before starting the next, because later tasks build on earlier ones.
- Run each task in this session, not in a subagent. The `implement-task` workflow spawns
  its own subagents, and subagents cannot spawn further subagents.
- Keep every task on the same feature branch and pull request.
- Never edit the plan except to update a task's `status`.
- The TRAIL is append only. Never edit or remove existing records.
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
  TRAIL records and the final report. A `blocked` verdict caused by a missing or invalid plan
  cannot be continued past, so stop.

Also check that the main checkout has no uncommitted changes, so unrelated changes do not end
up in the PR. If a worktree from a previous run is reused, it may hold uncommitted changes
from the stopped task. Keep them only if they belong to the task left `in_progress` or `blocked`,
otherwise stop and inform the user.

### 2. Create the worktree and branch

Isolate the implementation in its own git worktree, so the user's checkout stays untouched.

- If the branch or worktree already exists from a previous run, reuse it.
- Name the branch `feature/<spec-file-name>`.

Do all further work inside the worktree, and give subagents its path. This includes edits to
the plan and TRAIL files, so read and update their copies inside the worktree.

### 3. Implement tasks in order

Repeat until every task is `completed`:

1. Pick the task left `in_progress` or `blocked` by a previous run, if any. Otherwise pick the
   first `pending` task, in plan order, whose dependencies are all `completed`. If tasks remain
   but none is ready, the plan is inconsistent. Stop and report.
2. Set its `status` to `in_progress` and commit the plan with a message such as
   `Start TASK-001`.
3. Use the `implement-task` skill to implement it. Use as the TASK:
   - The task's `id`, `objective`, `completion_criteria` and `constraints`.
   - The task's `stories_enabled` and `acceptance_criteria_addressed`, as pointers into
     the specification.
   - Pointers to the specification, design and context documents. Do not copy their content.
   - The branch and PR from previous tasks, if any, so the work continues there.
   - An instruction to open or update the PR with the `create-pr` skill.
   - Unresolved plan findings from step 1 that concern the task.
   Pass the TRAIL path as the TRAIL, and say that you will push the record yourself.
4. When the task is done and CI is green, check that a record for the task was appended to the
   TRAIL. Set its `status` to `completed` in the plan and commit the plan file with a message
   such as `Mark TASK-001 completed`. Push it with the next task's changes, or on its own after
   the last task. Drop the task's detail from your working notes before moving on. The TRAIL
   keeps it.

If `implement-task` stops for any reason, check that it appended a record with the reason. If
not, append one from its report. Set the task's `status` to `blocked`, commit the plan and
TRAIL, push, and go to reporting.

### 4. Finalize the pull request

Use the `create-pr` skill to update the pull request title and description so they cover the
whole plan, not only the first task. Pass it the plan, the specification and the TRAIL.
Wait for CI to be green.

## Reporting

When done, or when stopped, report:

- The pull request link, the branch, the worktree path and the TRAIL path.
- Each task with its final status, and for completed tasks a one-line summary of the change.
- Decisions for review collected across tasks.
- Plan findings from step 1 that the user chose to continue past, and how each played out.
- Evidence that the plan's acceptance criteria are delivered, traced to tasks.
- If the run stopped: which task, why, and what the user needs to decide or fix. A rerun
  resumes from the `blocked` task.
- Anything left unresolved or needing the user's attention.
