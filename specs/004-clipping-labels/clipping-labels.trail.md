# Audit trail: labels for clippings

## TASK-001 A user can write a new label on a clipping from a popover in the Web App and see it below the clipping

- **Outcome:** completed
- **Date:** 2026-12-30
- **Branch:** feature/clipping-labels

### Test scenarios

Paths are relative to `web/spec/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| Whitespace, NFC, folding, accents, first spelling, 50 and 51 characters, longer folded form | AC-003, AC-004, AC-006 | `models/label_spec.rb` | pass |
| Labels are sorted in every alphabet, and a label is on a clipping once | AC-001, AC-005 | `models/clipping_spec.rb`, "labels" | pass |
| The same new label added twice at once leaves one, and neither request fails | Completion criterion | `models/adding_labels_at_once_spec.rb`, with two connections | pass |
| Unique indexes, foreign keys and cascades | Design, schema changes | `db/schema_spec.rb`, "labels" | pass |
| Added in place on that clipping only, expanded text kept, there after a reload | AC-002, AC-008 | `system/adding_labels_spec.rb`, "a new label" | pass |
| Refused labels show the error, keep the text and save nothing | AC-006, AC-012 | `system/adding_labels_spec.rb`, "a refused label" | pass |
| Markup is shown literally and does not run | AC-007 | `system/adding_labels_spec.rb`, "a label with markup" | pass |
| Opening, closing, focus and button text of the popover | Prototype D | `system/label_popover_spec.rb` | pass |
| Logged out in another tab, with forgery protection on | AC-028 | `system/labels_after_logging_out_spec.rb` | pass |
| Another user's or a deleted clipping, a missing token, two users with "Ruby" | AC-026, AC-027 | `requests/adding_labels_spec.rb` | pass |
| Deleting the account deletes its labels and keeps those of others | AC-029 | `requests/account_deletion_spec.rb` | pass |
| The number of queries does not grow with labelled clippings | Completion criterion | `requests/clippings_spec.rb` | pass |

### Files changed

Paths are relative to `web/` unless they start with a document name.

| Path | Reason |
| --- | --- |
| `db/migrate/20261230114500_create_labels.rb`, `db/schema.rb` | Add the two tables of the design. |
| `app/models/label.rb` | Cleans, folds and sorts names, and finds or creates a label safely. |
| `app/models/clipping_label.rb`, `app/models/clipping.rb`, `app/models/user.rb` | Join labels to clippings, add one, and delete them with the account. |
| `app/controllers/clippings/labels_controller.rb`, `config/routes.rb` | Open the popover and add a label. |
| `app/controllers/application_controller.rb` | Login never returns to the popover's path. |
| `app/controllers/clippings_controller.rb` | Preloads labels. |
| `app/views/clippings/`, `app/javascript/controllers/label_popover_controller.js` | Show the labels, "+ Add labels" and the popover. |
| `config/locales/en.yml` | The two error texts. |
| `.database_consistency.yml`, `.reek.yml` | Exceptions for the unique indexes, the derived column and the spec helpers. |
| `spec/` | The specs above and their helpers. |
| `LANGUAGE.md`, `CONTEXT.md`, `docs/ARCHITECTURE.md` | Define the label terms and rules, and cover labels and their authorization. |

### Assumptions made

- The folded name is put in NFC again after folding. Rationale: without it "ΤΑΪ́ΖΩ" does not match "ταΐζω", which AC-004
  requires.
- Adding a label locks its clipping. Rationale: a clipping deleted at the same moment then answers `404` and not `500`.
- "+ Add labels" is a `GET` form that asks for a Turbo Stream, without a Turbo Frame. Rationale: a redirect to the login
  is then a normal page visit.
- A click outside closes the popover on `click`, not on the prototype's `pointerdown` with a delay. Rationale: the
  clicked control still works and no timer is needed.
- NUL characters are dropped from names, and a `name` that is not text counts as nothing written. Rationale: PostgreSQL
  cannot store NUL, and the request would answer `500`.
- `clipping_labels` has an `id` and no timestamps. Rationale: the design lists no timestamps for it.

### Issues found

- **product review, code review:** the popover had no accessible name, because `form_with` drops `aria:`. Resolution:
  fixed, with a spec.
- **code review:** a clipping deleted during an add answered `500`. Resolution: fixed with the lock, with a spec.
- **code review:** Escape while composing a character closed the popover and lost the text. Resolution: fixed. The spec
  uses a made-up key event, and no real input method was tried.
- **code review:** a comment in a spec helper was outdated after the lock. Resolution: fixed.
- **code review:** "Cancel" or Escape while an add is being saved does not stop it, and hides its error if refused.
  Resolution: left open, because the request is already sent.
- **code review:** the account deletion texts mention clippings but not labels. Resolution: left open, because no
  criterion asks for it.
- **security review:** no findings. The first pass skipped steps of its skill and parts of the diff, so it was sent back
  and completed.

### Verification

- All steps of `make web:check`, run in parallel with the specs in 4 shards: all pass, 861 examples, 0 failures.
- `gitleaks` on the staged diff: no leaks.
- Screenshots at 1200 and 360 pixels match prototype D. Touch screen sizes were only checked in the CSS classes.
- Taking the conflict handling out of the label makes two of the three simultaneous add specs fail, and taking out the
  lock makes the deleted clipping spec fail.

## TASK-002 A user can choose labels from their label list in the popover, and add them with a newly written one

- **Outcome:** completed
- **Date:** 2026-12-30
- **Branch:** feature/clipping-labels

### Test scenarios

Paths are relative to `web/spec/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| The whole list in order, with labels on the clipping checked, disabled and marked "Added" | AC-009, AC-013, AC-026 | `system/adding_labels_spec.rb`, "the label list" | pass |
| A label written on one clipping is in the list of another without a reload | AC-014 | same group | pass |
| Chosen labels are added alone or with a written one | AC-010, AC-011 | `system/adding_labels_spec.rb`, "choosing labels" | pass |
| A refusal adds nothing and keeps the choices and the text | AC-011, AC-012, AC-015 | `system/adding_labels_spec.rb`, "refused choices" | pass |
| Focus, the number on the button and clicks outside follow the choices | Prototype D | `system/label_popover_spec.rb`, "with a label list" | pass |
| Another user's label id answers like a deleted one, and malformed ids are refused | AC-027 | `requests/adding_labels_spec.rb`, "with chosen labels" | pass |
| The page does not carry the label list | Constraint | `requests/clippings_spec.rb` | pass |
| A chosen or written label is deleted at the same moment | AC-015, AC-024 | `models/adding_labels_at_once_spec.rb` | pass |

### Files changed

Paths are relative to `web/` unless they start with a document name.

| Path | Reason |
| --- | --- |
| `app/models/clipping.rb` | `add_label` became `add_labels`, which adds chosen and written labels all or nothing. |
| `app/controllers/clippings/labels_controller.rb` | Loads the label list and accepts chosen ids. |
| `app/views/clippings/labels/` | Show the list, keep the choices after an error and announce every added label. |
| `app/javascript/controllers/label_popover_controller.js` | Focus, the number and clicks outside consider choices. |
| `config/locales/en.yml` | The error text for a deleted label. |
| `.database_consistency.yml` | A comment names the renamed method. |
| `spec/` | The specs above and their helper. |
| `CONTEXT.md`, `docs/ARCHITECTURE.md` | Describe the list and the all or nothing rule. |

### Assumptions made

- When a chosen label was deleted and the written one is refused too, the error is about the deleted one. Rationale:
  that choice disappears from the list, so the user needs to know why.
- Labels are locked with `FOR KEY SHARE` while they are added. Rationale: a deletion at the same moment then waits or
  comes first, and cannot make the add fail.
- The status message names chosen labels alphabetically and then the written one. Rationale: the server does not know
  the order of choosing.
- A malformed label id is refused like a deleted one, but "11abc" is read as 11. Rationale: only a forged request sends
  it, and it can only match the user's own labels.

### Issues found

- **exploration, code review:** writing the name of a label deleted at the same moment answered `500`. Resolution: fixed
  with the lock, with a spec.
- **security review, code review:** a comment on malformed ids was wrong. Resolution: fixed.
- **code review:** a line in `CONTEXT.md` was too long. Resolution: fixed.
- **exploration:** an add can answer `404` when three requests of one user create, refuse and delete the same label at
  once. Resolution: left open. Nothing is saved, and it needs several adds of the same new label at the same moment.
- **exploration, code review:** deleting a clipping, deleting a label and adding labels, all at once by one user, can
  deadlock. PostgreSQL then ends one deletion. Resolution: left open, because it never happened with only two of them.
- **exploration:** the label list scrolls back to the top after an error. Resolution: left open, the prototype does too.
- **code review:** deleting the account and one of its labels at the same moment might deadlock. It was read from the
  code and not reproduced. Resolution: passed on to TASK-004, which adds deleting labels.

### Verification

- All steps of `make web:check`, run in parallel with the specs in 4 shards: all pass, 908 examples, 0 failures.
- The product reviewer broke the code in 7 ways, and each one made a spec fail.
- Without the lock on the written label, its new spec fails with the foreign key error.
- Same keyboard steps in the app and in prototype D, with the same results. Touch devices were not checked.

## TASK-003 A user can remove a single label from a clipping in place, while the label stays in their label list

- **Outcome:** completed
- **Date:** 2026-12-30
- **Branch:** feature/clipping-labels

### Test scenarios

Paths are relative to `web/spec/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| Removes one of two labels in place, without a confirmation, also after a reload | AC-016, AC-017 | `system/removing_labels_spec.rb`, "one of two labels" | pass |
| A label stays in the label list after it was removed or its only clipping was deleted | AC-018 | same file, "a label that is on no clipping any more" | pass |
| A label that is already gone elsewhere goes away without an error | AC-019 | same file, "a label that is already gone elsewhere" | pass |
| An open popover keeps its choice and text, and offers the removed label again | Completion criterion | same file, "with an open popover that has a choice and a text" | pass |
| Accessible name, focus and status message | Prototype D | same file | pass |
| `404` for another user's clipping, one answer for every missing label, token required | AC-027 | `requests/removing_labels_spec.rb` | pass |
| Logged out in another tab, with forgery protection on | AC-028 | `system/labels_after_logging_out_spec.rb` | pass |
| Quick changes in a row are all shown, and logging out is final | AC-016, AC-028 | `system/quick_label_changes_spec.rb` | pass |
| A late refused login does not replace the sign-up page | Review finding | `system/session_spec.rb` | pass |

### Files changed

Paths are relative to `web/` unless they start with a document name.

| Path | Reason |
| --- | --- |
| `config/routes.rb`, `app/controllers/clippings/labels_controller.rb` | Remove a label from a clipping. |
| `app/views/clippings/_labels.html.erb` | The remove button. |
| `app/views/clippings/labels/` | One row of the list on its own, and the answer that touches only what changed. |
| `app/javascript/controllers/label_popover_controller.js` | Focus, the number and keyboard clicks. |
| `app/javascript/application.js` | A change in the list survives the next one, and is aborted when the user leaves. |
| `spec/` | The specs above and a helper that holds answers back. |
| `LANGUAGE.md`, `CONTEXT.md`, `docs/ARCHITECTURE.md` | Say that labels can be removed, and how quick changes work. |

### Assumptions made

- When the label is not one of the user's, the status message is "Removed the label from this clipping." Rationale: the
  answer must not tell a deleted label from another user's.
- The row of a label deleted elsewhere goes away from an open popover. Rationale: it is no longer in the label list.
- Two answers that arrive in the reverse order can show something outdated until a reload. Rationale: preventing it
  needs a queue, which was built, and removed because it was too complex and could lose a change.

### Issues found

- **code review:** critical. Turbo dropped the answer of a change when the next one started, so a removed label stayed
  on screen. Adding a label had the same defect since TASK-001. Resolution: fixed in `application.js`, with specs that
  hold the answer back.
- **code review:** critical, caused by the first version of that fix. A late answer logged the user in again after "Log
  out". Resolution: fixed by aborting changes when the user leaves the list, with a spec.
- **code review, product review:** from the same version, a late refused login replaced the page the user went on to.
  Resolution: fixed, all forms outside the list have Turbo's default again, with a spec.
- **code review:** removing a label before the JavaScript has loaded ended in an error. Resolution: fixed with a
  redirect.
- **product review:** "×" pressed with the keyboard closed an empty popover. Resolution: fixed, as in the prototype.
- **code review:** removing from a clipping deleted in another tab answers `404`, and the user sees the error page.
  Resolution: left open, because the design decides the `404` and no document says what to show.
- **security review:** no findings. It read the change before the fixes above, which the code reviewer checked.

### Verification

- All steps of `make web:check`, run in parallel with the specs in 4 shards: all pass, 946 examples, 0 failures.
- Taking the fix out of `application.js` makes four of the quick change specs fail. With its first version, the logout
  and the login spec fail.
- The code reviewer held answers back for removing, adding and deleting, and the user stayed logged out each time.
- The remove button has the prototype's size at 1200 and 360 pixels and with emulated touch. No real touch device was
  used.

## TASK-004 A user can delete a label from their label list, after a confirmation with the exact number of clippings

- **Outcome:** completed
- **Date:** 2026-12-30
- **Branch:** feature/clipping-labels

### Test scenarios

Paths are relative to `web/spec/`. Unless noted, the specs are in `system/deleting_labels_spec.rb`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| Every label in the list can be deleted, also those on the clipping | AC-020 | "the delete button" | pass |
| The exact text for no, one and several clippings on two pages | AC-021 | "for labels on clippings of two pages" | pass |
| The number is right after adding, removing and deleting a clipping, also with an open popover | AC-021 | "for a label on one clipping", "for a label on two clippings", "while a popover with a choice and a text is open" | pass |
| Deleting updates the list and every clipping in place, and keeps choices and text | AC-022 | "for a label on two clippings on screen", "with other choices and a text" | pass |
| Page 1 does not show the label after going back | AC-022 | "on the second page" | pass |
| Cancelling changes nothing | AC-023 | "cancelling the confirmation" | pass |
| Writing the label again creates a new one on that clipping only | AC-024 | "for a label on two clippings on screen" | pass |
| Already deleted elsewhere, or by two requests at once | AC-025 | same group, `models/deleting_labels_at_once_spec.rb` | pass |
| Markup and quotes are shown literally in the confirmation | AC-007 | "for a label with markup and quotes" | pass |
| Another user's label answers like a deleted one, their "Ruby" stays, token required | AC-026, AC-027 | `requests/deleting_labels_spec.rb` | pass |
| Logged out in another tab, and without a token | AC-028 | `system/labels_after_logging_out_spec.rb`, `requests/deleting_labels_spec.rb` | pass |
| Quick deletions, and logging out before the answer | AC-022, AC-028 | `system/quick_label_changes_spec.rb` | pass |
| The number of queries does not grow with the number of labels | Completion criterion | `requests/deleting_labels_spec.rb` | pass |

### Files changed

Paths are relative to `web/` unless they start with a document name.

| Path | Reason |
| --- | --- |
| `app/controllers/labels_controller.rb`, `config/routes.rb` | Delete a label. |
| `app/views/labels/` | The delete button with its confirmation, and the answer to a deletion. |
| `app/models/label.rb` | Counts the clippings of all labels in one query. |
| `app/controllers/clippings/labels_controller.rb`, `app/controllers/clippings_controller.rb` | Load labels with their number. |
| `app/views/clippings/` | Replace outdated delete buttons, mark labels with their id, and keep the list out of Turbo's cache. |
| `spec/`, `.reek.yml` | The specs above, their helpers and an exception for one helper. |
| `LANGUAGE.md`, `CONTEXT.md`, `docs/ARCHITECTURE.md` | Say that labels can be deleted, and how. |

### Assumptions made

- When the label is not one of the user's, the status message is "Deleted the label." Rationale: the answer must not
  tell a deleted label from another user's.
- The delete buttons submit a second, empty form in the popover. Rationale: unsent choices are not sent, Enter still
  adds, and no JavaScript is needed.
- A request that is not a Turbo Stream is redirected to the list. Rationale: removing a label does the same.

### Issues found

- **code review:** the number stayed too low in a popover opened before an add was answered. Resolution: fixed, with a
  spec.
- **product review:** no spec noticed when the login was no longer checked before the token. Resolution: fixed with a
  request spec, which fails without the check.
- **exploration:** a newly written label is missing from a popover opened before the add was answered. Resolution: left
  open, it is there when the popover is opened again.
- **code review:** deleting the account and one of its labels at the same moment might deadlock. Resolution: left open.
  The failed request can be repeated, and another lock order would bring the same risk to adding a label.
- **code review:** two older problems of deleting clippings, read from the code and not reproduced. After logging out in
  another tab it answers `422`, and the last clipping of page 2 leaves an empty list without a message. Resolution: left
  open, both are outside this feature.
- **security review:** no findings.

### Verification

- All steps of `make web:check`, run in parallel with the specs in 4 shards: all pass, 989 examples, 0 failures.
- The product reviewer broke the code in 5 ways. The specs caught 4, and the fifth led to the new request spec.
- The code reviewer held a deletion's answer back and acted again in six ways. All ended in the right state.
- Same texts, keyboard and focus as prototype D, in Chrome. No touch device or other browser was used.

## TASK-005 The side panel shows the labels of each clipping, and picks up label changes when it regains focus

- **Outcome:** completed
- **Date:** 2026-12-30
- **Branch:** feature/clipping-labels

### Test scenarios

Paths are relative to `extensions/chrome/` unless they start with `web/`.

| Scenario | Traces to | Test location | Result |
| --- | --- | --- | --- |
| The API returns label names in order, an empty list without labels, also with a cursor | AC-030, design | `web/spec/requests/api/v1/listing_clippings_spec.rb`, "the labels" | pass |
| The API never returns another user's labels, and takes the same number of queries for one and all clippings | AC-026, completion criterion | same group | pass |
| `listClippings` keeps the order, and reports `failed` for missing or invalid labels | Completion criterion | `src/shared/api.test.js` | pass |
| Labels are plain text below the clipping, stay after "Show more", and show markup literally | AC-031, AC-032, AC-033 | `src/sidepanel/clippings.test.js`, "labels" | pass |
| A refresh redraws the list when labels changed, and leaves it alone otherwise | AC-034, AC-035 | `src/sidepanel/clippings.test.js` | pass |
| The panel shows the Web App's order, also after "Load more" | AC-030 | `e2e/sidepanel.e2e.js` | pass |
| Labels added, removed and deleted in the Web App are shown on focus | AC-034 | `e2e/sidepanel.e2e.js` | pass |
| A 50 character label breaks inside the panel at 280 and 360 pixels | Completion criterion | `e2e/sidepanel.e2e.js` | pass |

### Files changed

| Path | Reason |
| --- | --- |
| `web/app/controllers/api/v1/clippings_controller.rb` | Returns the label names of listed clippings. |
| `extensions/chrome/src/shared/api.js` | Passes labels on, and refuses an answer without valid ones. |
| `extensions/chrome/src/sidepanel/clippings.js`, `sidepanel.html` | Show the labels and compare them on a refresh. |
| `extensions/chrome/e2e/`, `*.test.js`, `web/spec/` | The tests above and their helpers. |
| `extensions/chrome/pnpm-lock.yaml` | A `minimatch` version without a known vulnerability, in a commit of its own. |
| `docs/adrs/2026-11-06-extension-security.md` | Amendment, listed clippings include labels. |
| `docs/ARCHITECTURE.md`, `LANGUAGE.md`, `CONTEXT.md`, `extensions/chrome/README.md` | Describe the labels in the panel. |

### Assumptions made

- A refresh compares ids, labels and the cursor, but not texts. Rationale: a saved text cannot change.
- `CONTEXT.md` was updated too, although the task does not name it. Rationale: it describes what the panel lists.

### Issues found

- **other:** a new advisory for `minimatch`, which only the linter uses, made `pnpm audit` and so `make chrome:check`
  fail. Resolution: fixed in the lockfile only.
- **product review:** the manual checklist for the real side panel has no check for labels. Resolution: left open, the
  task does not ask for it.
- **code review, security review:** no findings.

### Verification

- All steps of `make web:check`, run in parallel with the specs in 4 shards: all pass, 995 examples, 0 failures.
- All steps of `make chrome:check`, run in parallel: all pass, 381 unit tests. `pnpm test:e2e`: 64 tests pass.
- The product reviewer broke the code in 8 ways, and each one made a test fail.
- Screenshots at 280 and 360 pixels match prototype B. The panel was opened in a tab, not as the real side panel.
