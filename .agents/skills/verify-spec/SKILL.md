---
name: verify-spec
description: Assess whether a specification document is actionable, i.e. ready to be planned and implemented by coding agents without further clarification. Use before running `create-plan` on a spec, or when the user asks if a spec is ready. Reports evidence-backed findings without editing the spec.
argument-hint: <path to spec>
---

# Verify Spec

## Goal

Decide whether a specification is actionable. A spec is actionable when a planner and coding agents can turn it into the intended feature without asking what to build, and every expected behavior can be verified as pass or fail.

## User input

The user is REQUIRED to provide a specification file. If none has been provided, stop and ask the user.

Optionally, the user may provide additional context documents (conversation notes, ADRs, domain docs). Treat them as part of the intent the spec must reflect.

## Core rules

- Assume a human has approved the spec's intent, assumptions and inferred decisions. Do not question them unless they contradict each other, the codebase or documented constraints.
- Leave the spec and the codebase unchanged. Return findings to the caller.
- Inspect the codebase as needed using exploration subagents with fresh contexts. Answer questions from the codebase instead of reporting them as gaps.
- Report only issues that materially affect scope, user-visible behavior, architecture or acceptance criteria. Exclude wording, style and low-impact gaps with obvious defaults.
- Do not invent requirements or flag potential future functionality as missing.

## Workflow

1. Read the spec and any user-provided context documents fully.
2. Explore the affected areas of the codebase. Identify the domain language, conventions, ADRs, contracts, invariants and compatibility requirements the feature touches.
3. Assess the spec against every condition in the checklist below. For each one, collect concrete evidence (section, story or AC references, file paths).
4. Return the report.

## Checklist

1. **No blocking clarifications.** "Clarifications needed" is empty, or holds only items that do not affect scope, user-visible behavior, architecture or acceptance criteria. Also look for unrecorded open decisions hidden elsewhere in the spec.
2. **Clear outcome.** The purpose states who benefits, what problem goes away and what user or system visible behavior changes.
3. **Bounded scope.** Assumptions and out of scope are explicit. No story or AC introduces scope beyond the stated purpose.
4. **Verifiable acceptance criteria.** Every story has acceptance criteria. Each is specific, deterministic and outcome oriented. Apply the two implementers test. If two implementers could satisfy a criterion with materially different behavior, report the unresolved decision behind it.
5. **Internally consistent and traceable.** Stories, ACs, assumptions and out of scope do not contradict each other. AC codes are unique and monotonically increasing across stories, and every cross reference resolves to the intended criterion.
6. **Consistent with the codebase.** The spec uses the project's domain language. It names the contracts, invariants, ADR constraints and compatibility requirements it must respect, and contradicts none of them.
7. **What, not how.** The spec describes behavior and constraints. It does not prescribe implementation without a stated reason.
8. **Sliceable stories.** Stories are vertical, independent and small enough to split into tasks without redesigning them first. Report horizontal, coupled or oversized stories.

## Verdict and report

Report using concise Markdown:

- **Verdict:** actionable | not actionable | blocked
- **Evidence:** outcome per checklist condition, with spec references and codebase evidence.
- **Findings:** for each issue, its location in the spec, the violated condition, evidence, impact on planning or implementation, and the decision or change needed to resolve it.
- **Blockers:** what could not be assessed, why, and what would unblock it.

Use `not actionable` when any finding remains under conditions 1 to 8.

Use `blocked` when missing inputs or inaccessible context prevent an assessment.

Use `actionable` only when every condition holds with evidence and no findings remain.

Omit empty findings and blockers. Do not report optional improvements.
