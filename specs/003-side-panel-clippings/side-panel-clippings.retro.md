# Retro: clippings for the current page in the side panel

- **Date:** 2026-12-22
- **Plan:** [side-panel-clippings.plan.json](side-panel-clippings.plan.json)
- **Pull request:** [#42](https://github.com/laskaridis/clippy2/pull/42)

Based on the plan, spec, design, trail, commits, pull request, CI logs and the feature's local session transcripts.
Times are local.

## What worked well

- Risky browser assumptions were tested before the design was written, so they became test criteria instead of late
  surprises. **Evidence:** The design's "Key risks" section records throwaway Chromium checks for tab following and the
  notification icon path, and TASK-002 and TASK-003 have criteria for both.
- Reviewers broke the code on purpose, which exposed gaps that passing tests hid. **Evidence:** The TASK-003 review
  removed the state reset after a logout and no unit test failed, although that would leak a page URL, so three tests
  were added.
- `verify-plan` in a fresh context caught a real contradiction before any code existed. **Evidence:** Its first run, at
  13:42 on 22 December, showed that the late answer rule broke AC-024 when focus and "Load more" overlap, and the design
  was fixed.
- Keeping task status in the plan made an interrupted run cheap to resume. **Evidence:** TASK-004 was cut off before its
  review, and a later session picked it up from `in_progress` and delivered it in `95d344f`.
- Pushing each task and waiting for CI kept the implementation run clean. **Evidence:** CI passed on every push from
  TASK-001 to TASK-005, and the 647 examples in the TASK-001 trail entry match CI run 51065414132.

## What didn't work well

- **Unclear guidance.** Nobody challenged unnecessary complexity in the design, so the user had to remove it in PR
  review. `verify-plan` says to assume a human approved the design. **Evidence:** The design required a microsecond
  cursor although `clipped_at` is set on creation, three `verify-plan` reports listed cursor precision as settled, the
  TASK-001 review praised the signed cursor, and `7fd1d4a` and `eca4e88` removed it.
- **Missing step.** `create-plan` wrote the tasks before the user had seen the module boundaries, so design and plan
  were reworked together. **Evidence:** The first design and plan were written together at 13:40, the user then sent 18
  messages between 13:46 and 14:09 to restructure the modules, and `verify-plan` ran four times.
- **Missing guidance.** Changes made after the plan was delivered left its records and documentation wrong.
  **Evidence:** TASK-001 is `completed` but still requires a microsecond test and a `400` for a malformed cursor, which
  no longer hold, and `docs/ARCHITECTURE.md` still shows `test/` and no `src/` after `67001ff`.
- **Missing guidance.** The trail was rewritten instead of extended, so it no longer shows what the agents first
  decided. `implement-plan` forbids this, but the review session did not run that skill. **Evidence:** `1d35493`,
  `7fd1d4a` and `eca4e88` replace TASK-001 entries, while its verification section still describes the old cursor.
- **Missing template section.** Problems left open in the trail did not reach the PR, including a privacy gap.
  **Evidence:** The TASK-001 review saw parts of a page URL logged for a raw `;` or `%ZZ`, which touches AC-028, and PR
  #42 mentions neither this nor the lost keyboard focus from TASK-004.

## What can be improved

- In `verify-plan`, drop the assumption that the design is approved and add one condition. For each design decision and
  plan criterion, try removing or simplifying it, and report it if every acceptance criterion would still hold.
  **Reasoning:** The reviewer already reads the design and the code in a fresh context, so this adds no step. This edit
  was discussed in an earlier retro, but the skill in this branch does not have it.
- In `create-plan`, end the Design step by showing the user the module list and key decisions, and wait for approval
  before decomposing. **Reasoning:** The boundary discussion would have happened once, before any tasks existed, and
  probably saved some of the three repeat `verify-plan` runs.
- In `AGENTS.md`, add a rule for changes to delivered work. Update the affected plan criteria, append a dated trail
  entry, and search `docs/` and `specs/` for the old paths or behaviour. **Reasoning:** Review sessions load `AGENTS.md`
  but not `implement-plan`. TASK-002 had a similar criterion for old paths and its documentation was updated, while the
  later move to `src/` had none.
- In the `create-pr` template, add a "Known issues left open" section, filled from trail entries whose resolution is
  "left open" or "skipped". **Reasoning:** The reviewer would then decide on the URL logging gap, instead of having to
  find it in a 304 line trail.

The PR has no written review comments, so user interventions come only from local transcripts. The test suites were not
rerun and the URL logging gap was not reproduced.
