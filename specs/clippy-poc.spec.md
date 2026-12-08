# Feature Specification: Clippy PoC — clip text from the browser and manage clippings

## Purpose / Big Picture

While reading on the web, people often come across passages they want to keep. Existing bookmarking and note-taking tools are either too complicated and noisy or too simple for this. Clippy lets a reader save the exact piece of text they care about, along with where it came from, in one gesture and without leaving the page, then come back to it later in a simple web app.

This Proof of Concept (PoC) tests the core loop end to end, with the smallest feature set that still makes sense:

1. A person registers and logs in to the Clippy web app.
2. While browsing in Chrome, they select text on a page, right-click, and choose **"Clip"**. The text is saved with its source: page URL, page title, host and the time it was clipped.
3. In the web app, they see their clippings (newest first) and can delete the ones they no longer want.

The PoC runs on the developer's own machine and is used by a single person. It is meant to validate the product and design, not to be a production release.

**Domain language**

| Term | Meaning |
|------|---------|
| **User** | A person with a Clippy account (email + password). |
| **Clip** (verb) | The act of saving selected text from a web page to Clippy. |
| **Clipping** (noun) | A saved piece of text plus its source metadata (URL, page title, host, clipped-at time). A clipping belongs to exactly one user. |
| **Source** | The web page a clipping came from, identified by its URL. Its title and host are shown alongside. |
| **Browser Extension** | The Clippy Chrome extension used to clip. |
| **Web App** | The Clippy website used to register, log in, and view or delete clippings. |
| **Web API** | The Clippy API used by browsers to manage clips (i.e. create) |

## User stories

### US-001: Register an account

As a new visitor, I want to create an account with my email and a password, so that I have a private place to keep my clippings.

#### Acceptance criteria

- **AC-001:** Given I am logged out on the login page, When I follow the "Sign up" link, Then I see a registration form with email, password and password confirmation fields.
- **AC-002:** Given I am on the registration form, When I submit a valid email, a password of at least 8 characters and a matching confirmation, Then my account is created, I am logged in, and I land on my (empty) clippings list.
- **AC-003:** Given an account already exists for `me@example.com`, When I try to register with `ME@example.com`, Then no account is created and I see an error saying the email is already taken.
- **AC-004:** Given I am on the registration form, When I submit an invalid email, a password shorter than 8 characters, or a confirmation that does not match, Then no account is created and I see an error message for each invalid field.

### US-002: Log in and log out

As a registered user, I want to log in and log out of the web app, so that only I can access my clippings.

#### Acceptance criteria

- **AC-005:** Given I am logged out, When I visit `/`, Then I am redirected to the login page, which links to sign-up.
- **AC-006:** Given I have an account, When I log in with the correct email and password, Then I land on my clippings list at `/` and the header shows my email and a "Log out" button.
- **AC-007:** Given I have an account, When I log in with a wrong password or an unknown email, Then I stay on the login page and see one generic "invalid email or password" error that does not reveal whether the email exists.
- **AC-008:** Given I am logged in, When I close and reopen Chrome and visit `/`, Then I am still logged in.
- **AC-009:** Given I am logged in, When I click "Log out", Then I am taken to the login page, and visiting `/` redirects me to the login page again.

### US-003: Clip selected text from a web page

As a logged-in user browsing the web in Chrome, I want to select text and save it with a right-click, so that I can keep interesting passages without leaving the page.

#### Acceptance criteria

- **AC-010:** Given the extension is installed and I have selected text on an `http://` or `https://` page, When I right-click the selection, Then the context menu shows "Clip to Clippy".
- **AC-011:** Given I have not selected any text, or I am on a page that is not `http(s)` (e.g. `chrome://`, `file://`, or the built-in PDF viewer), When I right-click, Then "Clip to Clippy" is not shown.
- **AC-012:** Given I am logged in to the web app and have selected text, When I choose "Clip to Clippy", Then a clipping is saved to my account with: the selected text (including line breaks), the page URL, the page title, the host derived from the URL, and the time it was clipped.
- **AC-013:** Given a clip was saved successfully, When the save completes, Then the extension icon briefly shows a success badge (✓) that clears by itself within a few seconds, and no notification is shown.
- **AC-014:** Given I have already clipped a passage from a page, When I clip the same text from the same page again, Then a second, separate clipping is saved.

### US-004: Be told when clipping fails

When a clip cannot be saved, I want a clear notification explaining why, so that I know my text was not kept and what to do about it.

#### Acceptance criteria

The common rule for every case below: nothing is saved and a Chrome notification explains the reason. Failed clips are not queued or retried.

| AC | Given | When I choose "Clip to Clippy" | Then the notification says |
|----|-------|-------------------------------|----------------------------|
| **AC-015** | I am not logged in to the web app (never logged in, or logged out) | — | I am not logged in. Clicking the notification opens the web app's login page. |
| **AC-016** | The web app is not running or cannot be reached | — | Clippy could not be reached. |
| **AC-017** | My selection is longer than 50,000 characters | — | The selection is too long to clip. |
| **AC-018** | My selection contains only whitespace | — | There is no text to clip. |
| **AC-019** | The web app rejects the clip for any other reason | — | The clip could not be saved. |

- **AC-020:** Given any request to save a clipping that does not come from the Clippy extension (for example a form or script on another website), When it reaches the web app, Then no clipping is saved, even if the browser holds a valid Clippy login.

### US-005: View my clippings

As a logged-in user, I want to see my clippings newest first, with their sources, so that I can reread what I saved and get back to where it came from.

#### Acceptance criteria

- **AC-021:** Given I am logged in and have clippings, When I visit `/`, Then I see my clippings as cards ordered by clipped-at time, newest first.
- **AC-022:** Given a clipping is shown, Then its card shows the clipping text, the source page title as a link that opens the source URL in a new tab, the source host, and a relative clipped-at time (e.g. "3 hours ago") whose exact date and time is available on hover.
- **AC-023:** Given a clipping's text is longer than 300 characters, When its card is shown, Then only the first 300 characters are shown followed by "Show more", and activating "Show more" reveals the full text in place without leaving the page.
- **AC-024:** Given a clipping has no page title, When its card is shown, Then the source URL is used as the link text.
- **AC-025:** Given I have more than 20 clippings, When I view the list, Then 20 clippings are shown per page with controls to move to older and newer pages.
- **AC-026:** Given I am logged in and have no clippings, When I visit `/`, Then I see an empty state explaining that I can install the Clippy extension and clip text by selecting it and choosing "Clip to Clippy" from the right-click menu.
- **AC-027:** Given another user has clippings, When I view my list, Then none of their clippings appear.
- **AC-028:** Given clipping text that contains HTML or script markup (e.g. `<script>alert(1)</script>`), When it is shown, Then it is displayed as literal text and nothing is executed or rendered as HTML.

### US-006: Delete a clipping

As a logged-in user, I want to delete a clipping I no longer need, so that my list only contains what I want to keep.

#### Acceptance criteria

- **AC-029:** Given I am viewing my clippings, When I click "Delete" on a clipping, Then I am asked to confirm the deletion.
- **AC-030:** Given the confirmation is shown, When I confirm, Then the clipping is permanently removed, its card disappears without a full page reload, and it does not come back after reloading the page.
- **AC-031:** Given the confirmation is shown, When I cancel, Then the clipping remains unchanged and still shows in the list.
- **AC-032:** Given a clipping belongs to another user, When I try to delete it (e.g. by sending a delete request with its id), Then it is not deleted and I get a "not found" response.

## Assumptions

- The PoC runs only on localhost and is used by a single person, the developer. Chrome is the only supported browser.
- The extension is loaded unpacked in Chrome developer mode, talks only to the local web app, and is not published to the Chrome Web Store.
- The extension uses the web app's login. Logging in to the web app in Chrome is enough to clip, and the extension has no login screen of its own. Logins last until the user logs out.
- Email addresses are compared case-insensitively and stored normalised (trimmed, lowercase).
- Inferred default: passwords must be at least 8 characters, and there are no further complexity rules.
- There is no email verification at registration.
- The clipped-at time is the time the web app receives the clip.
- The host is derived by the web app from the source URL (e.g. `https://www.example.com/a/b` → `www.example.com`), not trusted from the extension.
- Clipped text is stored and shown as plain text. Line breaks in the selection are preserved, and formatting, links and images are not.
- Inferred default: the selection-length check (AC-017) counts characters after trimming leading and trailing whitespace.
- Duplicate clippings (same text from the same URL) are allowed on purpose.
- Deleting a clipping is permanent, with no soft delete or undo.
- The product is called "Clippy" for the PoC only. This is a working name to be replaced before any public release.

## Out of Scope

- Search, labels or tags, and any other categorisation of clippings.
- Clipping anything other than text: images, HTML or rich formatting, whole pages, screenshots.
- Clipping from non-`http(s)` pages, including Chrome's PDF viewer and `file://` pages.
- Editing a clipping's text or metadata.
- Password reset ("forgot password"). Deferred to a later iteration; until then a forgotten password is reset from the Rails console.
- Account management beyond register, log in and log out: no changing email or password from a settings page, no account deletion.
- Email verification at registration.
- Bulk delete, soft delete or undo.
- Offline support, retry queues, or saving clips while the web app is unreachable.
- Export or import of clippings.
- Browsers other than Chrome. Publishing the extension. Deployment beyond localhost.
- Multi-user hardening for public use (rate limiting, abuse protection).

## Clarifications needed

- None outstanding. All material decisions were settled in the discovery interview; technical decisions are recorded in `docs/ARCHITECTURE.md`.
