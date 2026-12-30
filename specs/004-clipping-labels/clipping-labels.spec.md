# Feature Specification: Labels for clippings

## Purpose / Big Picture

A user's clippings are one long list, ordered only by time. Nothing on a clipping says why it was kept or which subject
it belongs to, so the user has to read the text again to find out.

With this change, users can put labels on the clippings they already have, from the Web App. The labels of a clipping
are shown below it. A user writes a new label or chooses from the labels they wrote before, removes a label from a
single clipping, and deletes a label they no longer want. The side panel of the Browser Extension shows the labels too,
but they can only be changed in the Web App.

**Domain language** (extends [LANGUAGE.md](../../LANGUAGE.md))

| Term | Meaning |
|------|---------|
| **Label** | A short name a user writes to describe clippings. It belongs to one user. A clipping can have many labels, and a label can be on many clippings. |
| **Label list** | All the labels a user has written and not deleted, whether or not any clipping has them. |
| **Add a label** | To put a label on a clipping. |
| **Remove a label** | To take a label off one clipping. The label stays in the label list. |
| **Delete a label** | To take a label out of the label list, and so off every clipping that has it. |

## User stories

### US-001: Add a new label to a clipping

As a user, I want to write a new label on a clipping and see it below the clipping, so that I can tell later what the
clipping is about.

#### Acceptance criteria

- **AC-001:** Given I am logged in and view my clippings, When a clipping has labels, Then all of them are shown below
  it, in alphabetical order. A clipping without labels shows none.
- **AC-002:** Given one of my clippings, When I write "Ruby" as a new label and add it, Then "Ruby" is shown below that
  clipping only, and is still there after I reload the page.
- **AC-003:** Given I write a label with spaces around it or several spaces between its words, When I add it, Then the
  outer spaces are dropped and the inner ones become one. For example, "  read   later " becomes "read later".
- **AC-004:** Given my label list has "Ruby", When I write "ruby" or "RUBY" on a clipping, Then the clipping gets the
  existing "Ruby" and no second label is created. This holds for every alphabet with upper and lower case, so "ιδέα"
  matches "Ιδέα". Accents still count, so "ιδεα" is a different label.
- **AC-005:** Given a clipping already has "Ruby", When I write "ruby" on it, Then it still has "Ruby" once, and no
  error is shown.
- **AC-006:** Given I write a label longer than 50 characters after AC-003 is applied, When I add it, Then nothing is
  added and I see an error at that clipping that says the limit. A label of exactly 50 characters is accepted.
- **AC-007:** Given a label contains markup such as `<script>alert(1)</script>`, When it is shown anywhere, Then it
  appears as literal text and nothing is executed or rendered as HTML.
- **AC-008:** Given I add a label, When it is saved, Then the clipping updates in place. The page does not reload, and
  texts I expanded with "Show more" on other clippings stay expanded.

### US-002: Choose from the labels I already have

As a user, I want to choose one or more labels from my label list, so that I can label a clipping without writing the
same labels again.

#### Acceptance criteria

- **AC-009:** Given I have labels, When I go to add labels to a clipping, Then I see my whole label list in alphabetical
  order, including labels that no clipping has. Labels already on that clipping are marked as added and cannot be
  chosen again.
- **AC-010:** Given my label list has "Ideas", "Ruby" and "Work", When I choose "Ideas" and "Work" and add them, Then
  both are shown below the clipping.
- **AC-011:** Given I choose labels from the list and also write a new one, When I add them, Then the clipping gets all
  of them. If the written one is refused (AC-006), none is added and my choices are kept.
- **AC-012:** Given I chose nothing and wrote nothing, or only spaces, When I add, Then nothing changes and I see an
  error at that clipping that asks me to choose or write a label.
- **AC-013:** Given I have no labels, When I go to add labels to a clipping, Then I can only write a new one.
- **AC-014:** Given I wrote a new label on one clipping, When I then go to add labels to any other clipping, without
  reloading the page, Then the new label is in the list.
- **AC-015:** Given I chose a label that was deleted in another tab, When I add, Then nothing is added and I see an
  error at that clipping that says the label no longer exists.

### US-003: Remove a label from a clipping

As a user, I want to remove a single label from a clipping, so that the clipping keeps only the labels that fit it.

#### Acceptance criteria

- **AC-016:** Given a clipping has "Ruby" and "Work", When I remove "Ruby" from it, Then "Ruby" goes away at once,
  without a confirmation or a page reload, and "Work" stays.
- **AC-017:** Given other clippings have "Ruby", When I remove it from one clipping, Then the others keep it.
- **AC-018:** Given only one clipping has "Ruby", When I remove "Ruby" from it or delete that clipping, Then "Ruby"
  stays in my label list.
- **AC-019:** Given a label was already removed from a clipping in another tab, When I remove it here, Then it goes away
  and no error is shown.

### US-004: Delete a label from my label list

As a user, I want to delete a label from my label list, so that mistakes and labels I no longer use don't stay there.

#### Acceptance criteria

- **AC-020:** Given I see my label list while adding labels to a clipping, Then each label in it can be deleted from
  there, including those already on that clipping.
- **AC-021:** Given I choose to delete "Ruby", Then before anything is deleted I am asked to confirm, and told exactly
  how many of my clippings have it, on all pages of the list:
  - 12 clippings: "Delete the label "Ruby"? It will also be removed from 12 clippings. This cannot be undone."
  - 1 clipping: "Delete the label "Ruby"? It will also be removed from 1 clipping. This cannot be undone."
  - none: "Delete the label "Ruby"? No clippings have it. This cannot be undone."

  The number includes labels I added or removed, and clippings I deleted, since the page loaded.
- **AC-022:** Given the confirmation is shown, When I accept it, Then "Ruby" goes away from my label list and from every
  clipping that has it, on all pages of the list. The clippings on screen update without a page reload. The clippings
  themselves are not deleted.
- **AC-023:** Given the confirmation is shown, When I cancel it, Then nothing changes.
- **AC-024:** Given I deleted "Ruby", When I write "ruby" on a clipping, Then a new label "ruby" is created, and only
  that clipping has it.
- **AC-025:** Given "Ruby" was already deleted in another tab, When I delete it here and confirm, Then it goes away from
  the label list and the clippings on screen, and no error is shown.

### US-005: Keep my labels private

As a user, I want only me to see and change my labels, so that they stay as private as my clippings.

#### Acceptance criteria

- **AC-026:** Given another user has labels, When I view my clippings or my label list, Then none of theirs appear. If
  we both write "Ruby", each of us has our own, and deleting mine leaves theirs.
- **AC-027:** Given a clipping belongs to another user, When I try to add a label to it or remove one from it, Then the
  answer is "not found" and nothing changes. Given a label belongs to another user, When I try to add, remove or delete
  it, Then the answer is the same as for a label that was deleted (AC-015, AC-019, AC-025), and theirs does not change.
- **AC-028:** Given I am logged out, When I try to add, remove or delete a label, Then I am sent to the login page and
  nothing changes.
- **AC-029:** Given I delete my account, Then all my labels are permanently deleted with it.

### US-006: See my labels in the side panel

As a user, I want the side panel to show the labels of each clipping, so that I can tell what a clipping is about
without opening the Web App.

#### Acceptance criteria

- **AC-030:** Given I am logged in and the side panel lists my clippings of the current page, When a clipping has
  labels, Then all of them are shown below it, in the same alphabetical order as in the Web App. A clipping without
  labels shows none. This also holds for clippings added by "Load more".
- **AC-031:** Given a clipping in the side panel has labels, Then they are plain text. The panel has no way to add,
  remove or delete a label, and clicking a label does nothing.
- **AC-032:** Given a clipping in the side panel has a "Show more" button, When I click it, Then the full text replaces
  the preview and the labels stay below it.
- **AC-033:** Given a label contains markup such as `<script>alert(1)</script>`, When the side panel shows it, Then it
  appears as literal text and nothing is executed or rendered as HTML.
- **AC-034:** Given the labels of any of the newest 20 clippings of the current page changed in the Web App, because I
  added, removed or deleted a label, When the side panel regains focus, Then the list is redrawn with the newest 20
  clippings and their current labels. Expanded texts collapse and clippings added by "Load more" go away, as when a
  clipping was added or deleted.
- **AC-035:** Given neither the newest 20 clippings, their labels nor whether older clippings exist changed, When the
  side panel regains focus, Then the list stays as it is, including expanded texts and clippings added by "Load more".

## Assumptions

- A clipping's text and source still cannot be edited. Labels are the only thing about a clipping that can change.
- Labels are added, removed and deleted at the clipping, in the existing list of the Web App. There is no separate page
  for labels.
- When a label is written again with other upper or lower case, the first spelling is kept.
- Alphabetical order ignores upper and lower case.
- There is no limit on how many labels a user or a clipping can have.
- One new label can be written at a time. A comma is part of the label and does not separate labels.
- The confirmation is the same browser dialog used for deleting a clipping, so its buttons are the browser's own
  (e.g. "OK" and "Cancel").
- The number in the confirmation may miss changes made in another tab since the page loaded. Accepting still removes the
  label from every clipping that has it.
- Adding the same new label twice at the same moment, e.g. from two tabs, still leaves one label.
- Existing clippings start without labels. No clipping is changed or lost by the release.
- `GET /api/v1/clippings` also returns the labels of each clipping. Its parameters and other fields stay as they are.
- US-006 replaces two rules of the [side panel spec](../done/003-side-panel-clippings/side-panel-clippings.spec.md). A
  listed clipping shows its labels besides its text (its AC-004), and a changed label counts as a change when the panel
  regains focus (its AC-024).
- If only labels of clippings beyond the newest 20 changed, the side panel may show the old ones until the list next
  reloads.
- Testing follows `docs/TESTING.md`.
- `CONTEXT.md`, `LANGUAGE.md`, `docs/ARCHITECTURE.md` and `extensions/chrome/README.md` are updated to describe labels.

## Out of Scope

- Adding, removing or deleting labels in the Browser Extension, both when clipping and in the side panel.
- Changes to the Web API other than returning labels with the listed clippings.
- Updating labels in the side panel while it keeps focus.
- Filtering or searching clippings by label.
- Suggestions or autocompletion while writing a label.
- Renaming or merging labels, and label colors.
- Adding labels to several clippings at once.
- Labels defined by Clippy for all users.

## Clarifications needed

- None. We settled the open decisions in the discovery interview.
