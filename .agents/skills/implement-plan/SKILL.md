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

This workflow needs the following skills:

- `implement-task`
- `tdd`
- `verify-code`
- `create-pr` 

Look for each one in the project's skills directory. Install any that are missing with
`npx skills add laskaridis/skills@<skill-name> -p -y`. If an install fails, stop and 
inform the user.

Commit any skill updates in a separate commit, unless git ignored from the project. 

## User input

The user is expected to provide an implementation **PLAN** file: a JSON task plan as 
produced by the `create-plan` skill. If the PLAN is missing, is not valid JSON, or does
not follow that schema, stop and inform the user.

## Boundaries 

- Assume that the user is AFK once implementation starts.
- Implement one task at a time. Finish a task before moving to the next. A task is 
  finished when it's committed, pushed and the CI is green.
- Run each task in this session, not in a subagent. `implement-task` will spawn 
  subagents for each task.
- Maintain the same feature branch and pull request for all tasks in the PLAN until
  completion.

## Workflow

### 1. Isolate work using a git worktree.

Ensure implementation is isolated in a git worktree.

- If the branch or worktree for the feature already exists, use it.
- Name the branch after `feature/<spec-file-name>`.

### 2. Implement tasks in order

Repeat the following steps in order until every task is `completed` or until you are 
blocked:

0. Check the CI status of the feature branch. If it is not green, first try to resolve the
   issues before proceeding. If you cannot, stop and escalate to the user.
1. Pick the task left `in_progress` or `blocked` by a previous run, if any. Otherwise pick 
   the first `pending` task, in plan order whose dependencies are all `completed`. If tasks
   remain but none is ready to be picked up, stop and escalate to the user that the plan is
   inconsistent.
2. Set the task status in the plan to `in_progress`. 
3. Invoke the `implement-task` skill to implement it. Use as the TASK:
   - The task's `id` along with **pointers** to the plan, specification, design and context 
     documents provided by the user. **Do not copy their content**.
   - The current working branch so the work continues there.
4. After the `implement-task` skill reports back, update:
   - The task `status` to `completed` if successful or `blocked` if it stopped for any reason.
   - Append the skill's report in the audit trail.
5. If implementation successfully completed, commit the changes and update the PR using the
   `create-pr` skill (create one if absent). Ignore this step if implementation was blocked.

## Audit trail

You ALWAYS maintain an audit trail log of your work as you go:

- Markdown file placed next to the plan in a file named after the spec file with a `trail.md` 
  extension: `<feature-slug>.trail.md`.
- ALWAYS append to the end.
- NEVER edit or remove previous content. If the task was attempted before ALWAYS append a 
  new record instead of changing the old one.
- Build it from the output of the `implement-task` skill.
- Must be committed and pushed to the feature branch along with the code delivering each task.

## Reporting

When done, or when stopped, report:

- The pull request link.
- Each task with its final status, and for completed tasks a one-line summary of the change.
- Assumptions made, including decisions taken without the user, collected across tasks.
  List first those that need the user's review, and say why.
- Findings that the user chose to continue past, and how each played out.
- Evidence that the plan's acceptance criteria are delivered, traced to tasks.
- If the run stopped: which task, why, and what the user needs to decide or fix. A rerun
  resumes from the `blocked` task.
- Anything left unresolved or needing the user's attention.
