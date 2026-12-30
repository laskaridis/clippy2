# Retro: labels for clippings

- **Date:** 2026-12-30
- **Plan:** [clipping-labels.plan.json](clipping-labels.plan.json)
- **Pull request:** [#77](https://github.com/laskaridis/clippy2/pull/77)

## What worked well

- `verify-plan` in a fresh context found two login problems before any code existed, and neither came back during
  implementation.
  **Evidence:** Its report at 13:19 showed that a label change after a logout would answer `422`, and that specs would
  miss it because the test environment turns the token check off. The design and the TASK-001, TASK-003 and TASK-004
  criteria in `c6bb38f` cover both problems.
- Sending each fix back to the reviewer who raised the finding stopped a serious regression before it was committed.
  **Evidence:** In TASK-003 the code reviewer reproduced that a late label answer logged the user in again after "Log
  out". The fix and its spec are in `1723e07`.
- Passing the lesson of one task to the next review found a problem that ordinary tests missed.
  **Evidence:** The TASK-004 code reviewer was told to test slow answers, and found an outdated number in the delete
  confirmation (AC-021). It was fixed in `592d6f0`.
- Known problems now reach the pull request, which an earlier retro had asked for.
  **Evidence:** Retro 003 proposed a "Known issues left open" section, `create-pr` now has it, and the product issues
  left open in the trail are all listed in PR #77.
- The full local check before each commit predicted CI correctly, so no task needed a CI fix.
  **Evidence:** The trail's 861, 908, 946, 989 and 995 web examples match the CI logs of the five task commits, and all
  CI checks passed.

## What didn't work well

- Your three review comments on PR #77 were never read, so the PR was marked ready with all three unanswered.
  **Evidence the problem exists:** You commented between 14:10 and 14:16, during TASK-002, and all three threads are
  still unresolved, while the "Labels in the web app" section you asked to remove grew from 8 to 21 lines by `592d6f0`.
  **Root cause hypothesis:** Missing guidance, because `implement-plan` checks CI between tasks and before finishing but
  never asks for review comments.
  **Root cause proof:** The session only queried the PR's checks, commit, draft and merge state, and the final report
  guessed that the merge was blocked by a missing approval, although `main` requires resolved threads and its approval
  count is zero.
- Nobody considered a second action before the first answer arrives, which led to two critical findings and about 45
  minutes of fixes in TASK-003.
  **Evidence the problem exists:** The code reviewer reported a dropped answer at 15:02 and the undone logout at 15:33,
  and the trail says that adding labels had the first defect since TASK-001.
  **Root cause hypothesis:** Missing guidance, because neither `create-plan` nor the scenario step of `implement-task`
  asks what happens when user actions overlap or the user leaves early.
  **Root cause proof:** The design covers simultaneous requests from two tabs but not quick actions in one page, and
  none of the 23 TASK-003 scenarios has a slow answer. The TASK-004 scenarios, written after the defect was known, do.
- The implementation put details into `docs/ARCHITECTURE.md` that you consider out of place, so you had to correct it in
  review.
  **Evidence the problem exists:** Your comments ask to remove the labels section as "implementation detail" and to move
  the section at line 182, Security, to `docs/SECURITY.md`.
  **Root cause hypothesis:** Missing guidance, because the project does not say what belongs in the architecture
  document.
  **Root cause proof:** The last documentation criterion of TASK-001 requires that `docs/ARCHITECTURE.md` "covers
  labels", and neither `AGENTS.md` nor the skills set a limit on what goes in.
- The security reviewer never saw the final TASK-003 fix, although that fix decides whether a logout holds.
  **Evidence the problem exists:** The security review ended at 15:01, before `application.js` was changed, and the
  trail says it "read the change before the fixes above".
  **Root cause hypothesis:** Missing guidance, because step 4 of `implement-task` sends a fix only to the reviewers who
  raised the finding.
  **Root cause proof:** The security reviewer had no findings, so it got no recheck, and the code reviewer caught the
  logout problem instead.
- Whether the tests were proven by breaking the code depended on the reviewer, and you had to ask about it.
  **Evidence the problem exists:** The product reviewer ran 7, 5 and 8 mutations in TASK-002, TASK-004 and TASK-005, but
  none in TASK-001 and TASK-003.
  **Root cause hypothesis:** Unclear guidance, because `verify-code` asks whether tests "catch plausible defects" but
  not how to prove it.
  **Root cause proof:** All five product reviewers used the same skill and brief, and neither asks for mutations.

## What can be improved

- In `implement-plan`, read unresolved PR review threads in step 0 of each task and again before marking the PR ready.
  Address or answer each one, and list any still open in the final report.
  **Reasoning:** Your comments arrived before the TASK-002 commit, so this check would have found them at the start of
  TASK-003, before the disputed section grew further.
- In step 2 of `implement-task`, ask for scenarios where a user acts again, leaves the page or logs out before an answer
  arrives, when the task changes data from a page.
  **Reasoning:** This targets both critical findings of TASK-003. The same question, asked by hand in TASK-004, found a
  real defect.
- In `AGENTS.md`, say that `docs/ARCHITECTURE.md` holds only architecturally significant decisions and structure, that
  security goes to `docs/SECURITY.md`, and that implementation details stay in the code.
  **Reasoning:** This writes down the rule from your comments, so planners stop asking for such sections and
  implementers stop adding them.
- In step 4 of `implement-task`, also send a fix to the security reviewer when it touches login, sessions, authorization
  or code shared beyond the task.
  **Reasoning:** The first TASK-003 listener changed every Turbo form in the app, login and account forms included. The
  condition keeps the extra cost to risky fixes.
- Implement [laskaridis/skills#47](https://github.com/laskaridis/skills/issues/47), which adds a small, risk driven set
  of mutations to `verify-code`.
  **Reasoning:** The 20 mutations in this run exposed one real gap, a missing spec for the login order in TASK-004. The
  issue already limits the number and the cases.

Times are local. The list of interventions I was given did not include your PR comments, which I found on GitHub. I did
not rerun the test suites or reproduce the defects, so those claims rest on the reviewers' reports, the specs and CI.
