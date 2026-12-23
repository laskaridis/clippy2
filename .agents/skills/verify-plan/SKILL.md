---
name: verify-plan
description: Assess whether a task plan is actionable, i.e. ready to be implemented by autonomous coding agents without human steering. Use before running `implement-task` or `implement-plan` on a plan produced by the `create-plan` skill, or when the user asks if a plan is ready. Reports evidence-backed findings without editing the plan.
argument-hint: <path to plan>
---

# Verify Plan

## Goal

Decide whether a task plan is actionable. A plan is actionable when autonomous coding agents can implement every task in order without asking for clarification, and the completed tasks provably deliver the specified feature in line with the project's architecture.

## User input

The user is REQUIRED to provide a JSON task plan, as produced by the `create-plan` skill. If none has been provided, stop and ask the user.

The plan references its specification, design and context documents. Treat them as the intent the plan must deliver.

## Core rules

- Leave the plan, its documents and the codebase unchanged. Return findings to the caller.
- Inspect the codebase as needed using exploration subagents with fresh contexts. Answer questions from the codebase instead of reporting them as gaps.
- Report issues that would make an agent stall, ask for clarification, build the wrong thing, build something unnecessary or break architectural decisions. Exclude wording, style and low-impact gaps with obvious defaults.
- Do not invent requirements or flag potential future functionality as missing.

## Workflow

1. Run this skill's `scripts/check_plan.py <path to plan>` with `python3`, from inside the project's repository. It checks conditions 1, 2 and 9 deterministically. Exit code 2 means the plan is not readable JSON, so stop and report `blocked`. Exit code 1 means findings, prefixed with the condition number, which go into the report. If `python3` is unavailable, check these conditions manually.
2. Read the specification, the design and every context document fully.
3. Explore the areas of the codebase the tasks touch. Identify the architecture, domain language, conventions, contracts and compatibility requirements they must respect.
4. Assess the plan against the remaining checklist conditions, and the parts of 2 and 9 the script does not cover. For each one, collect concrete evidence (task ids, story and AC ids, document sections, file paths).
5. Return the report.

## Checklist

1. **Well formed.** The plan follows the `create-plan` skill schema: `specification_document`, `design_document`, `context_documents` (an array, possibly empty, where each entry has a `path` and a one sentence `purpose`) and `tasks`. Each task has `id`, `objective`, `status`, `stories_enabled`, `acceptance_criteria_addressed`, `completion_criteria`, `constraints` and `dependencies`. Every `status` is `pending`, `in_progress`, `blocked` or `completed`.
2. **Resolvable references.** All document paths are relative to the repository root and point to existing, readable files. Every story and AC id in a task exists in the specification.
3. **Complete coverage.** Every acceptance criterion in the specification is addressed by at least one task. Together, the tasks deliver the whole feature.
4. **No scope creep.** Every task enables at least one story or AC, or is a necessary prerequisite for one. No task introduces behavior the specification does not support.
5. **Nothing left open.** No significant ambiguity remains. No product or architectural decision is left to the implementor that cannot safely be delegated to them. The specification, design, context documents and plan do not contradict each other.
6. **Cohesive outcomes.** Each task has one cohesive, specific and unambiguous outcome. It is a vertical slice of observable value, not a horizontal layer and not a single AC split too thin. Apply the two implementers test. If two agents could complete a task with materially different results, report the unresolved decision behind it.
7. **Verifiable completion.** Each task's completion criteria are clear, can be checked locally, and verify observable behavior. They are specific to the task rather than copied acceptance criteria.
8. **What, not how.** Tasks state what must be true. Constraints prescribe implementation only where needed to preserve established architectural decisions, contracts or compatibility requirements.
9. **Sound ordering.** Every dependency references a valid task id. There are no circular dependencies. Each task's declared dependencies are enough to implement it. The highest risk tasks come as early as their dependencies allow.
10. **Architectural alignment.** Tasks follow the implementation boundaries, modules and decisions in the design document, and respect the project's architecture, domain language and conventions.
11. **Autonomously executable.** An agent with only the task, the referenced documents and the codebase can implement each task without human steering.
12. **No over-engineering.** Challenge the complexity of every decision and rule in the design. Try removing it entirely or if impossible replacing it with a simpler approach. If every acceptance criterion still holds without any meaningful change in observable behaviour or introduction of significant risk, report to either remove it or replace it with a simpler solution.

## Verdict and report

Report using concise Markdown:

- **Verdict:** actionable | not actionable | blocked
- **Evidence:** outcome per checklist condition, with task ids, document references and codebase evidence.
- **Findings:** for each issue, the task or document it concerns, the violated condition, evidence, impact on implementation, and the decision or change needed to resolve it.
- **Blockers:** what could not be assessed, why, and what would unblock it.

Use `not actionable` when any finding remains under conditions 1 to 11.

Use `blocked` when the plan is missing or not valid JSON, or when inaccessible context prevents an assessment.

Use `actionable` only when every condition holds with evidence and no findings remain.

Omit empty findings and blockers. Do not report optional improvements.
