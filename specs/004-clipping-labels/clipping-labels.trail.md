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
