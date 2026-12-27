# Feature Specification: Clippings for the current page in the side panel

## Purpose / Big Picture

When a reader goes back to a page they clipped from, nothing on it shows what they already saved. They have to open the
Web App and look through all their clippings to find out. The Browser Extension's side panel can't help, because it is
empty once the user is logged in.

With this change, the side panel lists the user's clippings for the page they are viewing, newest first. The list
updates when they switch tabs, go to another page or clip more text. Readers can check what they kept from a page
without leaving it, and they see a new clip appear once it is saved.

**Domain language** (extends [LANGUAGE.md](../../../LANGUAGE.md))

| Term | Meaning |
|------|---------|
| **Current page** | The page open in the active tab of the browser window that the side panel belongs to. |
| **Same page** | Two URLs that are identical once the fragment (`#` and all that follows) is removed from both. |

## User stories

### US-001: See my clippings for the current page

As a logged-in user, I want the side panel to list my clippings for the current page, so that I can see what I saved
from it without leaving it.

#### Acceptance criteria

- **AC-001:** Given I am logged in and have clippings from the current page and from other pages, When I open the side
  panel, Then I see only my clippings from the current page, ordered by clipped-at time, newest first.
- **AC-002:** Given I clipped text at `https://example.com/a?id=1#intro`, When the current page is
  `https://example.com/a?id=1` or `https://example.com/a?id=1#notes`, Then the clipping is listed. When it is
  `https://example.com/a?id=2`, `https://example.com/a` or `http://example.com/a?id=1`, Then it is not listed.
- **AC-003:** Given another user has clippings from the current page, When I view the panel, Then none of them appear.
- **AC-004:** Given a clipping is listed, Then it shows only its text, with line breaks kept. It has no title, link,
  host, time or "Delete" button.
- **AC-005:** Given a clipping's text is longer than 300 characters, When it is listed, Then only its first 300
  characters followed by "…" and a "Show more" button are shown. When I click "Show more", Then the full text replaces
  the preview and the button goes away. Text of 300 characters or fewer is shown in full without the button.
- **AC-006:** Given a clipping's text contains markup such as `<script>alert(1)</script>`, When it is listed, Then it is
  shown as literal text and nothing is executed or rendered as HTML.
- **AC-007:** Given I am logged in and have no clippings from the current page, When I view the panel, Then I see "No
  clippings for this page yet."
- **AC-008:** Given I am logged in and the current page is not `http` or `https` (e.g. `chrome://settings` or a local
  file), When I view the panel, Then I see "No clippings for this page yet." and no request for clippings is sent.
- **AC-009:** Given I am logged out, so the Web App answers `401`, When I view the panel, Then I see the "Log in"
  button. No clippings, no message from AC-007 and no "Clippy could not be reached." are shown.
- **AC-010:** Given no clippings are listed for the current page yet, When the Web App cannot be reached, or answers
  with an error other than `401` (e.g. `400`, `403` or `500`), Then I see "Clippy could not be reached." The message
  from AC-007 and the "Log in" button are not shown.
- **AC-011:** Given the clippings are still being loaded, Then the message from AC-007 is not shown.

### US-002: Load older clippings for the current page

As a user with many clippings from one page, I want to load the older ones when I need them, so that I can get to all of
them.

#### Acceptance criteria

- **AC-012:** Given I have more than 20 clippings from the current page, When the list loads, Then I see the newest 20
  and a "Load more" button below them. With 20 or fewer, there is no button.
- **AC-013:** Given the "Load more" button is shown, When I click it, Then up to 20 next older clippings are added below
  those already listed. The button stays only if older ones remain.
- **AC-014:** Given clippings from the current page were added or deleted elsewhere after the list loaded, When I click
  "Load more", Then no clipping appears twice and no older clipping is skipped.
- **AC-015:** Given "Load more" fails because the Web App cannot be reached or answers with an error other than `401`,
  Then the listed clippings stay, "Clippy could not be reached." is shown next to the button, and clicking the button
  again retries.
- **AC-016:** Given I was logged out since the list loaded, When I click "Load more", Then the clippings are removed and
  the "Log in" button is shown.

### US-003: Keep the list in step with what I am viewing

When I switch tabs, navigate, clip or come back to the panel, I want the list to update by itself, so that it always
matches the current page.

#### Acceptance criteria

- **AC-017:** Given the panel is open, When I switch to another tab in the same window, Then the list changes to the
  newest 20 clippings of that tab's page.
- **AC-018:** Given the panel is open, When the active tab moves to a different page, by a link, the address bar,
  back or forward, or a page that changes its URL without reloading, Then the list changes to the newest 20 clippings of
  the new page.
- **AC-019:** Given the panel is open, When only the fragment of the active tab's URL changes, Then the list stays as it
  is, including expanded texts and clippings added by "Load more".
- **AC-020:** Given the current page changed, When its clippings are still loading, Then the previous page's clippings
  are no longer shown. An answer for a previous page that arrives late is ignored.
- **AC-021:** Given the panel is open on a page, When I clip text from that page and it is saved, Then the list reloads
  by itself and shows the newest 20 clippings, with the new one at the top.
- **AC-022:** Given the panel is open, When a clip is rejected, Then the list stays as it is and the failure is shown
  above it, as today.
- **AC-023:** Given I logged in, logged out, or added or deleted a clipping in another tab, When the panel regains
  focus, Then it shows the "Log in" button or the newest 20 clippings of the current page, whichever now applies.
- **AC-024:** Given the panel regains focus, When the login, the newest 20 clippings and whether older ones exist are
  all unchanged, or the Web App is unreachable or answers with an error other than `401`, Then the list stays as it is.
  If I gave the panel focus by clicking "Show more" or "Load more", that click still takes effect and is not undone. If
  something did change, AC-023 wins over the click, and the panel ends up with the newest 20 clippings or the "Log in"
  button.
- **AC-025:** Given two browser windows each have the panel open, When I switch tabs or navigate in one, Then only that
  window's list changes to match its own active tab.

### US-004: Keep the pages I view private

As a user, I want Clippy to use the pages I view only to find my clippings, so that it keeps no record of my browsing.

#### Acceptance criteria

- **AC-026:** Given the panel is closed, or shows the "Log in" button, When I browse, Then the extension sends no page
  URL to the Web App, except when I clip. If I was logged out while the panel still listed clippings, the extension
  finds out from its next request, and that one request may carry the current page's URL.
- **AC-027:** Given the extension asks for a page's clippings, Then the URL it sends has no fragment.
- **AC-028:** Given the Web App receives a request for a page's clippings, Then the page URL is filtered out of the
  request path and parameters it logs, and is not stored.
- **AC-029:** Given a request for clippings without a valid login, Then the Web API answers with a JSON `401` and never
  a redirect. Given a foreign `Origin`, Then it answers `403`. Neither answer contains clippings.

## Assumptions

- The Web API gets a new endpoint, `GET /api/v1/clippings`. It takes the page URL and a position in the list, and
  returns up to 20 clippings with their full text and whether older ones exist. A request without a page URL gets a JSON
  `400`, like other malformed API requests. The exact parameters are left to the design.
- The Web App applies the same page rule to the URLs it has stored, so existing clippings match without being changed.
  Stored URLs keep their fragment.
- The extension needs Chrome's `tabs` permission, because `activeTab` does not reveal URLs as the user switches tabs or
  navigates. Packaged installs will show the warning "Read your browsing history", which we accept. `activeTab` stays,
  because reading the selection needs it.
- While the panel is open and the user is logged in, the Web App receives the URL of each `http` or `https` page they
  view. We accept this. Hashing the URLs or filtering in the extension would hide more, but we rejected both as too
  complex.
- AC-028 does not cover database query logs at debug level, which are used only in development.
- Inferred default: when the panel regains focus and nothing has changed, the list is left alone (AC-024). Otherwise,
  clicking "Show more" from the page would focus the panel, reload the list and collapse the text again. The cost is
  that a clipping deleted elsewhere, if it is beyond the newest 20, may stay visible until the list next reloads.
- Inferred default: if the refresh on focus fails, clippings already listed stay, as they do when "Load more" fails
  (AC-015).
- Inferred default: the extension does not check the login before every request for clippings. That would double the
  requests, and the login could still end between the two (AC-026).
- Inferred default: a page whose URL is too long for a `GET` request shows the message from AC-010.
- Text clipped inside an iframe belongs to the page in the tab, because the extension already stores the tab's URL.
- The last clip failure alert, the Close button and the badge work as they do today.
- Testing follows `docs/TESTING.md`. One existing e2e test expects an empty panel when logged in, and it is replaced.
  Anything the e2e tests cannot cover in the real side panel goes into the manual checklist in
  `extensions/chrome/README.md`.
- `CONTEXT.md`, `LANGUAGE.md`, `docs/ARCHITECTURE.md` and `extensions/chrome/README.md` are updated to describe the
  list. The extension security ADR is amended for the new `GET` endpoint and the `tabs` permission.

## Out of Scope

- Deleting, editing, searching or copying clippings in the panel.
- Collapsing a text again after "Show more".
- Showing a clipping's title, link, host or time in the panel.
- Ignoring tracking parameters (e.g. `utm_source`) or any other URL difference besides the fragment.
- Listing clippings for a whole site, or for any page other than the current one.
- A separate message for pages that cannot be clipped.
- Showing clippings added or deleted elsewhere while the panel keeps focus.
- Changes to the Web App's own clippings list.

## Clarifications needed

- None. We settled the open decisions in the discovery interview.
