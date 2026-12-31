# Clippings

## Purpose and scope

Lets a reader keep the exact passages of web text they care about, together with where each passage came from, and
come back to them later. The context owns saving text from a web page as a [clipping](LANGUAGE.md#clipping) in one
gesture, listing and deleting a user's clippings, and describing them with [labels](LANGUAGE.md#label).

The boundary is **provisional**. The project has one coherent model and no established split. User accounts
(registration, confirmation, login and logout, password reset, lockout, account editing and deletion) are documented
here too, because nothing yet shows they form a separate model. The
Browser Extension and the Web App are channels into this one model, not separate contexts.

- Owns: clippings, their source metadata and their labels, the rules for accepting or rejecting a clip, who can see and
  delete a clipping, and user accounts and sessions.
- Participants: the [user](LANGUAGE.md#user), who reads on the web, clips passages and manages their clippings.

## Model and business rules

A [user](LANGUAGE.md#user) owns many [clippings](LANGUAGE.md#clipping). Each clipping holds the selected text and
metadata about its [source](LANGUAGE.md#source). A user creates clippings by [clipping](LANGUAGE.md#clip) text in the
[Browser Extension](LANGUAGE.md#browser-extension), and reads and deletes them in the [Web App](LANGUAGE.md#web-app).
The extension's side panel also lists the clippings of the [current page](LANGUAGE.md#current-page) with their labels.

**Users and sessions**

- A user is identified by an email address and authenticates with a password, a linked Google account, or both. A
  [Google-only user](LANGUAGE.md#google-only-user) has no password.
- Email addresses are compared case-insensitively and stored normalised (trimmed, lowercase). Only one account can
  exist per normalised email. For example, `ME@example.com` cannot register if `me@example.com` exists.
- Passwords must be 8 to 72 characters and have no other complexity rules.
- Emails are verified. Only a [confirmed user](LANGUAGE.md#confirmed-user) can log in. A user confirms by following
  the link emailed at registration, or by logging in with Google with the same verified email. The email cannot be
  changed after registration.
- A failed login never reveals whether the email belongs to an account. Nor do the password reset, confirmation and
  unlock forms. Registration does reveal that an email is taken, which is accepted.
- An account becomes a [locked account](LANGUAGE.md#locked-account) after 5 wrong passwords in a row. It unlocks after
  1 hour, through an emailed unlock link, or by resetting the password. A locked account cannot log in with Google
  either. Login attempts from one IP address are also limited within a 3-minute window.
- Logging in with Google logs in the user already linked to that Google account, even if its Google email changed since.
  Otherwise it needs an email Google has verified, and links the account with that email, or creates a new
  Google-only user. An account already linked to another Google account is refused. Linking an unconfirmed account
  confirms it and drops its password, because whoever set that password never proved they own the email.
- With [remember me](LANGUAGE.md#remember-me), a [session](LANGUAGE.md#session) survives browser restarts for 2
  weeks. Without it, the session ends when the browser closes. Google logins are always remembered. Any session ends
  after 2 weeks of inactivity.
- Logging out ends the session in the current browser and ends remember me in every browser. Other browsers stay
  logged in only until they close or the session times out. Changing or resetting the password logs out every other
  browser.
- Changing account details needs the current password, except for a Google-only user. Deleting the account needs the
  password too, except for a Google-only user, and permanently deletes all the user's clippings and labels.
- Being logged in to the Web App is the only way to be allowed to clip. The Browser Extension has no login of its own,
  so logging out also stops clipping.

**Clipping**

- Only text can be clipped, and only from `http` or `https` pages. Line breaks in the selection are kept. Formatting,
  links and images are dropped.
- A clip is accepted only if:
  - the user is logged in,
  - the clip comes from the Clippy Browser Extension, not from another website or script, even when the browser holds
    a valid login,
  - the selection is not whitespace only, and
  - the selection is at most 50,000 characters after leading and trailing whitespace is trimmed.
- An accepted clip creates a new clipping with the selected text, the source URL, the page title (if any), the host and
  the clipped-at time.
- The clipped-at time is when the Web App receives the clip, not when the user selected the text.
- The host is always derived from the source URL by the Web App, never taken from the extension. For example,
  `https://www.example.com/a/b` gives `www.example.com`.
- Clipping the same text from the same page again creates a second, separate clipping. Duplicates are intended.
- When a clip is rejected, nothing is saved and the user is told why: not logged in, Clippy cannot be reached, the
  selection is too long, there is no text, or the clip could not be saved for another reason. Rejected clips are not
  queued or retried.

**Clippings**

- A clipping belongs to exactly one user. Only that user can see or delete it. To anyone else it does not exist (shown
  as "not found").
- The text and source of a clipping cannot be edited after it is created. Only its labels can change.
- Deleting a clipping is permanent and needs the user's confirmation first. There is no soft delete or undo.
- Clippings are listed newest first by clipped-at time.
- The side panel lists the newest 20 clippings from the [same page](LANGUAGE.md#same-page) as the current one, and loads
  older ones 20 at a time when the user asks for more. While it is open and the user is logged in, Clippy learns the URL
  of each `http` or `https` page the user views in that window. It uses the URL only to find clippings and keeps no
  record of it.
- The side panel shows the labels of each clipping, but they can be changed only in the Web App. When the user returns
  to the panel, or saves a clip from the current page, it checks the newest 20 clippings again. If these, their labels
  or whether older clippings exist changed, it shows only the newest 20. Otherwise the list stays as the user left it.
- Clipping text and titles come from arbitrary pages and are always shown as plain text, never as markup.

**Labels**

- A label belongs to exactly one user, and only that user can see or change it. Two users who both write "Ruby" each
  have their own.
- A clipping can have any number of labels, and a label can be on any number of clippings or on none.
- Whitespace around a label is dropped, and whitespace between its words becomes one space. A label then has 1 to 50
  characters. A label that is refused changes nothing.
- A user has one label per spelling, whatever its upper and lower case, in every alphabet. Writing "ruby" when "Ruby"
  exists adds "Ruby", and the first spelling is kept. Accents count, so "ιδεα" and "ιδέα" are two labels.
- Labels chosen from the label list and a newly written one are added together. If one is refused, for example because
  it was deleted meanwhile, none is added.
- Adding a label that the clipping already has changes nothing and is not an error. Adding the same new label twice at
  the same moment leaves one label.
- Removing a label takes it off one clipping, without a confirmation. Removing one that is already gone is not an error.
- Deleting a label is permanent and takes it off every clipping that has it. The clippings stay. It needs the user's
  confirmation first, which tells how many clippings have the label. Deleting one that is already gone is not an error.
- Writing a deleted label again creates a new one, only on that clipping.
- Labels are listed in alphabetical order, ignoring upper and lower case.
- A label that is on no clipping, for example because it was removed or its only clipping was deleted, stays in the
  [label list](LANGUAGE.md#label-list).
- Labels are always shown as plain text, never as markup.

**Lifecycle of a clipping**

Clipped (created by an accepted clip) → deleted (permanently, by its owner). There are no other states.

Evidence: [Clippy PoC spec](specs/done/001-clippy-poc/clippy-poc.spec.md),
[Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md),
[Side panel clippings spec](specs/done/003-side-panel-clippings/side-panel-clippings.spec.md),
[Clipping labels spec](specs/004-clipping-labels/clipping-labels.spec.md),
[ADR: Extension security](docs/adrs/2026-11-06-extension-security.md),
[ADR: Devise for authentication](docs/adrs/2026-12-21-use-devise-for-authentication.md).

## Relationships

No external domain models are involved. Source pages are arbitrary third-party websites. Their content is captured as
untrusted plain text, and only the URL, title and host are kept.

## Open questions

- Is account management (users, sessions) a separate context from clippings? Password reset and account settings now
  exist, but they still touch clippings only through ownership and account deletion, so accounts stay here.
- Is the stored clipping text the selection as given, or trimmed of leading and trailing whitespace? The spec trims only
  for the length check.
- Does a clipping keep the page title as it was at clip time? The spec implies it does, but doesn't say so.
- The original product memo plans search and non-text content (images). These are out of the PoC's scope, and their
  rules are not yet defined.

## Language

See [Ubiquitous language](LANGUAGE.md).
