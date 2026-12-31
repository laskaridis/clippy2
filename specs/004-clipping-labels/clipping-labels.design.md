# Put labels on clippings and show them in the Web App and the side panel

## References

* [Clipping labels spec](clipping-labels.spec.md)
* [Web App prototype D](prototypes/prototype-d-popover-small-labels.html) and
  [side panel prototype B](prototypes/extension-prototype-b-small-chips.html)
* [Architecture](../../docs/ARCHITECTURE.md) and [testing guide](../../docs/TESTING.md)
* [Domain context](../../CONTEXT.md) and [ubiquitous language](../../LANGUAGE.md)
* ADRs: [extension security](../../docs/adrs/2026-11-06-extension-security.md),
  [REST web APIs](../../docs/adrs/2026-11-06-use-rest-web-apis.md),
  [PostgreSQL](../../docs/adrs/2026-11-06-use-postgresql.md)

## Key architectural drivers

* **One label per spelling, in every alphabet (AC-004):** upper and lower case must match beyond ASCII, also when two
  tabs add the same new label at the same moment. This decides where case is compared and what keeps labels unique.
* **Updates in place (AC-008, AC-011, AC-014, AC-021, AC-022):** one change can affect many clippings on screen, the
  label list and the numbers in the confirmations, while expanded texts and unsent choices must survive.
* **Privacy (US-005):** another user's label must look the same as a deleted one.
* **One order in two clients (AC-001, AC-030):** the Web App and the side panel must agree on what alphabetical means.
* **Untrusted text (AC-007, AC-033):** labels are only ever shown as text.

## Key decisions and trade-offs

- **Labels are rows of their own, joined to clippings.** A label outlives the clippings that have it (AC-018), and
  deleting it is one operation however many clippings have it.
- **A label stores its name and a case-folded copy of it.** The copy is made in Ruby with Unicode case folding
  (`downcase(:fold)`), and is unique per user in the database. Plain lowercasing is not enough. It turns "ΙΔΈΕΣ" into
  "ιδέεσ", which does not match "ιδέες". Folding can lengthen a name ("ß" becomes "ss"), so the 50 character limit
  applies to the name only.
- **Names are cleaned before any check.** Unicode whitespace is trimmed and collapsed, and the name is put in Unicode
  NFC form, so an accented letter typed in two ways is one letter. The limit counts Unicode code points.
- **The database sorts labels.** The folded name is ordered with PostgreSQL's ICU root collation (`und-x-icu`). Sorting
  by code point would put "άρθρα" before "αθήνα" and "écru" after "zebra". The Web API returns labels in this order, and
  the extension keeps it and does not sort.
- **The database removes a label from its clippings.** Deleting a label or a clipping cascades to the join rows. A label
  added in one tab while it is deleted in another then cannot leave a broken row or make the deletion fail.
- **Adding is all or nothing.** Chosen labels and the written one are added in one transaction. Any refusal adds
  nothing and creates no label.
- **The popover comes from the server each time it opens.** The label list is then always current (AC-014), and the
  page does not carry the whole list once per clipping. The cost is one request before the popover shows. At most one
  popover is open at a time, as in the prototype.
- **Changes are answered with Turbo Streams that touch only what changed.** Removing a label or deleting a clipping
  does not redraw an open popover, because the server does not know its unsent choices. It replaces only the parts that
  are out of date, namely the confirmation of each affected label and, for the same clipping, the row of the removed
  label. The confirmation stays the existing `turbo_confirm` dialog.
- **The clippings list is not kept in Turbo's page cache.** Turbo does not clear that cache after a Turbo Stream answer,
  so going back to another page of the list would show labels that were deleted since (AC-022).
- **Removing or deleting something that is already gone succeeds.** The answer updates the page by the id in the
  request, whether the label was deleted, never existed or belongs to another user. This covers AC-019, AC-025 and
  AC-027 with one rule and reveals nothing. A clipping that is not the user's is always `404`.
- **The label routes check the login before the authenticity token.** Logging out clears the session, so the token in a
  page that is still open is no longer valid. In Rails' default order the request would answer `422` and not lead to the
  login page (AC-028). A logged-in request without a valid token is still refused.
- **Login never returns to the popover's URL.** Devise remembers the path of a refused `GET` and goes back to it after
  login. For the popover that would be a page without the clippings, so login leads to the clippings list instead.
- **The Web API returns label names only.** The side panel shows plain text and compares names, so it needs no ids. The
  answer to `POST /api/v1/clippings` stays as it is, because the spec adds labels only to listed clippings.
- **From the prototypes, only the labels are built.** Web App prototype D decides the look, texts, keyboard and focus
  behaviour, and spoken status messages of the labels, "+ Add labels" and the popover. Side panel prototype B decides
  the look of the labels. The rest of both pages stays as it is today. The prototypes' navigation bars, checkboxes to
  switch the example data, in-memory data and script are not part of the feature.
- **Error texts.** Prototype D has two: "Choose a label or write a new one." and "A label can have up to 50
  characters." The third, for AC-015, is "A label you chose no longer exists." After any of them the popover stays open
  with the written text and the choices, except that a deleted label is no longer in the list.

## Alternatives considered

- **Comparing case in PostgreSQL, with `lower()` or `citext`:** rejected. The result depends on the server's locale, and
  it does not match the two forms of the Greek small sigma.
- **Label names in an array column on clippings:** rejected. Labels that no clipping has would still need their own
  table, and deleting a label would rewrite every clipping that has it.
- **Asking the server for the number when the user clicks delete:** it would also count changes from other tabs, but
  rejected. It needs another endpoint and a custom confirmation, and the spec accepts missing those changes.
- **Rendering a popover into every clipping:** rejected. The page would hold the label list 20 times, and every change
  to a label would have to update all of them.

## Module changes

### Label (`web`, new)

**Responsibility:** Knows what a valid label is and when two spellings are the same label.

**Collaborators:**

- User: owns labels. All access goes through `current_user.labels`. Deleting the account deletes them.
- Clipping: has many labels, and a label is on many clippings.

**Interfaces:**

- Finding or creating a user's label from written text, safe when two requests do it at once.
- The alphabetical order, used wherever labels are listed.

**Scope of change and rationale:**

- New, because these rules have nothing to do with a clipping's text and source.

### Clipping (`web`)

**Responsibility:** Unchanged, plus which labels the clipping has.

**Collaborators:**

- Label: resolves the written text to a label.

**Interfaces:**

- `labels`: the clipping's labels in alphabetical order.
- Adding chosen labels and written text as one operation, which either adds them all or reports why it added none.

**Scope of change and rationale:**

- The add rules span chosen and written labels, so they live here and not in the controller.

### Web App clippings list (`web`)

**Responsibility:** Unchanged, plus showing and changing the labels of the listed clippings.

**Collaborators:**

- Clipping and Label: through `current_user`.

**Interfaces:**

- The HTML routes under API changes.

**Scope of change and rationale:**

- Labels below each clipping, the popover, and a Stimulus controller for what the server cannot do (closing, focus and
  the number on the "Add" button).
- Deleting a clipping also updates the confirmations in an open popover (AC-021).

### Web API (`web`)

**Responsibility:** Unchanged.

**Collaborators:** Unchanged.

**Interfaces:**

- `GET /api/v1/clippings` returns `labels`, described under API changes.

### Clippy API (`extensions/chrome/src/shared/api.js`)

**Responsibility:** Unchanged.

**Collaborators:** Unchanged.

**Interfaces:**

- `listClippings` returns each clipping with `id`, `text` and `labels`, an array of names. An answer without valid
  `labels` is malformed, as for the other fields.

### Clippings (`extensions/chrome/src/sidepanel/clippings.js`)

**Responsibility:** Unchanged.

**Collaborators:** Unchanged.

**Interfaces:** Unchanged.

**Scope of change and rationale:**

- Draws the labels below the text, and keeps them there after "Show more".
- A refresh also compares labels. Until now a saved clipping never changed, so comparing ids was enough.

## API changes

`GET /api/v1/clippings` adds `labels` to each clipping. It is always present, and empty for a clipping without labels.

```json
{
  "clippings": [
    {
      "id": 12,
      "text": "Make the change easy, then make the easy change.",
      "url": "https://example.com/a",
      "title": "Preparatory refactoring",
      "host": "example.com",
      "clipped_at": "2026-12-30T10:00:00.000Z",
      "labels": ["Ruby", "Work"]
    }
  ],
  "next_cursor": null
}
```

New HTML routes of the Web App, all behind the login and, except the `GET`, behind Rails' authenticity token:

| Route | Purpose | Answer |
| --- | --- | --- |
| `GET /clippings/:clipping_id/labels/new` | Open the popover | The popover with the label list |
| `POST /clippings/:clipping_id/labels` | Add the labels in `label_ids[]` and the one written in `name` | Turbo Stream, `422` when refused |
| `DELETE /clippings/:clipping_id/labels/:id` | Remove a label from the clipping | Turbo Stream |
| `DELETE /labels/:id` | Delete a label from the label list | Turbo Stream |

## Schema changes

| Table | Columns | Rules |
| --- | --- | --- |
| `labels` | `user_id`, `name`, `folded_name` (collation `und-x-icu`), timestamps | Foreign key to `users`. Unique on `user_id` and `folded_name`. |
| `clipping_labels` | `clipping_id`, `label_id` | Foreign keys to both, with `ON DELETE CASCADE`. Unique on the pair. Indexed by `label_id`. |

Both tables are new and start empty. `clippings` does not change.

## Key risks and uncertainties

- **Logged out while the page is open (AC-028).** Devise answers with a redirect to the login page. If the popover or
  its forms are in a Turbo Frame, Turbo looks for that frame in the login page and shows "Content missing" instead of
  going there. The order of the login and token checks, decided above, matters here too. The test environment turns the
  token check off, so specs must turn it on to notice a wrong order. This needs a system spec early.
- **Two tabs add the same new label.** Both pass a check for an existing label before either saves. The unique index
  stops the second, and that request must then use the first one's label instead of failing.
- **Nested list styles in the side panel.** `sidepanel.html` styles every `ul` and `li`, so a list of labels inside a
  clipping would inherit the clippings' padding and border.
- **Release order.** The new extension treats an answer without `labels` as malformed, so the Web App must be released
  first. The extension already released ignores the new field.
