---
name: retro
description: Run an evidence-based process retrospective on a delivered task plan to find gaps in the development process and agent harness (skills, templates, project instructions, docs, tooling, checks). Use after `implement-plan` completes or stops, or when the user asks what went well, what didn't and what to improve.
argument-hint: <path to PLAN>
---

# Goal

Find gaps in the process and harness that produced a delivery, so that the next plan needs less rework and less human steering.

- **Process:** how work moves from spec to design, plan, implementation, verification and pull request.
- **Harness:** what steers and checks the agents, such as skills, templates, project instructions, documentation, tools, permissions, tests and CI.

The delivered code is evidence, not the subject. This is not another code review. A defect matters here for what let it through.

## User input

The user is REQUIRED to provide the **PLAN**: the JSON task plan that was implemented. If it is missing or unreadable, stop and ask the user.

## Core rules

- **Read-only.** Do not edit files, commit, or comment on the pull request. Propose improvements, don't apply them.
- **Evidence or nothing.** Every finding must cite something a reader can open or recall: a task id, acceptance criterion id, commit hash, `file:line`, trail entry, CI run or user intervention. Drop findings you cannot support.
- **The trail is a claim, not proof.** It was written by the agents under review. Check its key claims against the code, commits and CI.
- **Separate fact from inference.** A root cause is always an inference, so accept one only under the conditions in step 3.
- **Keep it lean.** Report at most 5 findings per section, highest impact first. Leave out anything that would not change how the next plan is run.

## Workflow

If this session created or implemented the plan, run the whole workflow in a subagent with a fresh context, so that the conclusions are not anchored to your own work. Give it the plan path, a pointer to this skill, and a factual list of user interventions and stops during the run. Do not pass your opinions. Relay its report unchanged.

### 1. Gather the evidence

Locate the feature branch (`feature/<spec-file-name>`) and its worktree. Read the plan and trail from there, as other checkouts may hold stale copies. If the branch is merged, read them from the mainline and find the changes through the pull request or merge commit.

| Question | Sources |
| --- | --- |
| What was asked? | The plan, plus the specification, design and context documents it references. |
| What was built? | The branch diff against its merge base with the mainline, plus any uncommitted changes in the worktree. A blocked task leaves its status, trail entry and code uncommitted. |
| How was it delivered? | The audit trail (`<feature-slug>.trail.md` next to the plan), commit history, pull request, review comments, CI runs and user interventions. |
| What steered the agents? | The skills used, and the project's agent instructions and documentation. |

If a source is missing, continue without it and say so in the report. If the changes cannot be identified, ask the user.

### 2. Find where the process struggled

- **Steering.** Where did the user have to step in, or a task stop? Could the harness have made that unnecessary?
- **Ambiguity.** Which assumptions did agents make, and what gap in the spec, design, plan or documentation forced them? Should any have been escalated instead?
- **Rework.** Which tasks were blocked, retried or fixed after review or CI?
- **Escaped problems.** Which problems were caught late or not at all, and which earlier check should have caught them? Start from the verification results in the trail and pull request instead of repeating the review. Check across the whole plan for criteria no task delivered, unrequested scope and departures from the design. Use task statuses to separate work not attempted from work that fell short.
- **False claims.** Where does the trail disagree with the code, commits or CI?
- **Waste.** Which steps cost effort without changing the outcome?

### 3. Find root causes

For each significant problem:

- Trace it to the earliest step that could have prevented it and the part of the harness responsible.
- Assume that the problem's root cause is initially **Unknown**.
- Then ask what may have caused the issue. Under which conditions would the agent's actions make sense given the available
  context at the time?
- Gather relevant evidence to answer your question: read instructions (skills, specs, plans, etc), the agent's outputs (code,
  audit trails, etc) and look for repeating patterns under the same conditions.
- Your first explanation is probably a symptom, not the root cause. Treat it as a hypothesis unless proved by facts.
- Try to produce at least one more reasonable alternate hypothesis about the root cause, grounded in evidence.
- Reject every hypothesis if ANY of the following is true:
  * Contradictory evidence exists.
  * There is no evidence linking the hypothesis to the agent's actions.
  * There is no convincing explanation that fixing this cause would have prevented the problem.

Things that may surface during your root cause analysis and what to do when that happens:

- **No strong alternative hypothesis can be found**. Not all issues have multiple causes, not finding one is an acceptable
  outcome. Test the one you have against the evidence. Don't fabricate a weak one just to fulfill the instruction.
- **Asking why leads to no clear gap**. Not all problems lead to fixable gaps in the process or harness. Not being
  able to find a strong one is an acceptable outcome. State that the root cause is **Unknown**, don't manufacture one.
- **Evidence may not be enough to reconstruct the context surrounding the issue**. You may not always have conclusive
  evidence. Flag your strongest hypothesis as **Unconfirmed** stating which facts are missing to confirm or reject it.

If the root cause is a gap in the harness or process, state which applies best:

- **Missing:** nothing covered this case.
- **Unclear or wrong:** guidance existed but misled the agent.
- **Ignored:** guidance was clear but not followed. Prefer an automated check over more instructions.

Otherwise report the cause as **Unknown**.

### 4. Propose improvements

Each improvement must:

- Address an accepted root cause from step 3, or extend something that worked. If the cause is unknown, propose no fix. An empty list is a valid result.
- Name the exact part of the process or harness to change, such as a skill section, template, project document, test or CI check. Fixes to the delivered code do not belong here.
- Be specific enough to act on. "Write better specs" is not an improvement.
- Be the simplest change that would have helped. Prefer removing or fixing a step over adding one. Do not add process for a one-off mistake.

### 5. Report

Check that every citation resolves and supports its finding. Then report in the conversation using exactly this format:

```markdown
## What worked well

- [Summary in 1 sentence explaining why]
  **Evidence:** [Cite evidence in 1 sentence]

## What didn't work well

- [What went wrong and its impact in 1 sentence]
  **Evidence the problem exists:** [Cite evidence that the problem happened - 1 sentence.]
  **Root cause hypothesis:** [The root cause of the problem in 1 sentence or "Unknown"]
  **Root cause proof:** [Cite evidence that links the root cause to what the agent did, or state what's missing]
- ...

## What can be improved

- [Proposed improvement in 1 to 2 sentences]
  **Reasoning:** [Describe why this would help, including evidence if available.]
- ...
```

Write "None" under a section with no supported findings. Never pad a section to fill it.

If any source was missing or could not be checked, add one closing line naming it and what it leaves uncertain.
