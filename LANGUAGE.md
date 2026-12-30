# Clippings — Ubiquitous Language

These meanings apply within [Clippings](CONTEXT.md).

## Terms

### User

A person with a Clippy account, identified by a normalised (trimmed, lowercase) email address and authenticated by a
password, a linked Google account, or both.

- Related terms: [Confirmed user](#confirmed-user), [Google-only user](#google-only-user), [Session](#session),
  [Clipping](#clipping).
- Evidence: [PoC spec](specs/done/001-clippy-poc/clippy-poc.spec.md), domain language and US-001,
  [Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md).

### Confirmed user

A user whose email is verified, by following the link emailed at registration or by logging in with Google. Only a
confirmed user can log in.

- Usage: "You have to confirm your email address before continuing."
- Evidence: [Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md).

### Google-only user

A user who logs in only with Google and has no password. Changing or deleting the account needs no current password.
Setting a password, through the account page or a password reset, makes them a user with both.

- Related terms: [User](#user).
- Evidence: [Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md).

### Locked account

An account that cannot log in, with a password or with Google, after 5 wrong passwords in a row. It unlocks after 1
hour, through an emailed unlock link, or by resetting the password.

- Evidence: [Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md).

### Remember me

The login option that keeps a [session](#session) across browser restarts for 2 weeks. It is checked by default, and
Google logins are always remembered.

- Related terms: [Session](#session).
- Evidence: [Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md).

### Session

A user's login in the Web App. With [remember me](#remember-me) it survives browser restarts, otherwise it ends when
the browser closes. It also ends after 2 weeks of inactivity, on logging out in that browser, or when the password
is changed or reset in another browser. Logging out in any browser also ends remember me everywhere, so other sessions
then end when their browser closes. The Browser Extension uses the same session to clip.

- Usage: "Logging out ends the session, so clipping stops too."
- Synonyms / deprecated names: "login" is used informally for the same thing. "Log in" and "Log out" start and end
  it.
- Evidence: [PoC spec](specs/done/001-clippy-poc/clippy-poc.spec.md) assumptions,
  [Devise authentication spec](specs/done/002-devise-authentication/devise-authentication.spec.md),
  [ADR: Extension security](docs/adrs/2026-11-06-extension-security.md).

### Clip

(Verb) To save selected text from a web page to Clippy. The user selects text, right-clicks it and chooses "Clip to
Clippy" in the Browser Extension. A clip either creates exactly one new [clipping](#clipping) or is rejected and saves
nothing.

- Usage: "Clipping the same passage twice gives two clippings."
- Related terms: [Clipping](#clipping) is the result of an accepted clip.
- Synonyms / deprecated names: avoid "bookmark" and "note". A clip saves a passage of text, not a page or a free-form
  note.

### Clipping

(Noun) A saved piece of text plus metadata about its [source](#source): URL, page title (optional), host and clipped-at
time. It belongs to exactly one user. Its text and source cannot be edited. Its [labels](#label) are the only thing
about it that can change.

- Usage: "Delete the clipping."
- Related terms: [Clip](#clip), [Source](#source), [Clipped-at time](#clipped-at-time), [Label](#label).

### Label

A short name a user writes to describe clippings. It belongs to one user. A clipping can have many labels, and a label
can be on many clippings.

- Usage: "The clipping has the labels "Ruby" and "read later"."
- Related terms: [Label list](#label-list), [Add a label](#add-a-label), [Remove a label](#remove-a-label),
  [Delete a label](#delete-a-label).
- Evidence: [Clipping labels spec](specs/004-clipping-labels/clipping-labels.spec.md).

### Label list

All the labels a user has written and not deleted, whether or not any clipping has them.

- Related terms: [Label](#label).
- Evidence: [Clipping labels spec](specs/004-clipping-labels/clipping-labels.spec.md).

### Add a label

To put a label on a clipping.

- Usage: "Add "Ruby" to this clipping."
- Related terms: [Label](#label), [Remove a label](#remove-a-label).
- Evidence: [Clipping labels spec](specs/004-clipping-labels/clipping-labels.spec.md).

### Remove a label

To take a label off one clipping. The label stays in the [label list](#label-list).

- Related terms: [Delete a label](#delete-a-label) takes it off every clipping.
- Evidence: [Clipping labels spec](specs/004-clipping-labels/clipping-labels.spec.md).

### Delete a label

To take a label out of the [label list](#label-list), and so off every clipping that has it.

- Related terms: [Remove a label](#remove-a-label) takes it off one clipping only.
- Evidence: [Clipping labels spec](specs/004-clipping-labels/clipping-labels.spec.md).

### Source

The web page a clipping came from, identified by its URL. Its page title and host are shown with the clipping. The
source is part of each clipping, not something managed separately.

- Related terms: [Host](#host).

### Host

The host part of a source URL, such as `www.example.com` for `https://www.example.com/a/b`. The Web App always derives
it from the URL.

### Clipped-at time

The time the Web App received the clip. Clippings are ordered by it, newest first.

- Synonyms / deprecated names: "date retrieved" (product memo). Use clipped-at time.

### Current page

The page open in the active tab of the browser window that the side panel belongs to. Two windows can each have their
own current page.

- Related terms: [Same page](#same-page), [Browser Extension](#browser-extension).
- Evidence: [Side panel clippings spec](specs/done/003-side-panel-clippings/side-panel-clippings.spec.md).

### Same page

Two URLs are the same page when they are identical once the fragment (`#` and all that follows) is removed from both.
Any other difference, such as the query, makes them different pages.

- Usage: "`https://example.com/a#intro` and `https://example.com/a` are the same page."
- Related terms: [Current page](#current-page), [Source](#source).
- Evidence: [Side panel clippings spec](specs/done/003-side-panel-clippings/side-panel-clippings.spec.md).

### Selection

The text the user has highlighted on a page when they clip. It is plain text with line breaks kept. A selection that is
whitespace only, or longer than 50,000 characters after trimming, cannot be clipped.

### Browser Extension

The Clippy Chrome extension, the channel used to clip. It has no login of its own and relies on the user's
[session](#session). Its side panel, opened from the toolbar icon, lists the user's clippings of the
[current page](#current-page), newest first and 20 at a time, or offers to log in when the user is logged out. It shows
the [labels](#label) of each clipping, which can be changed only in the [Web App](#web-app).

### Web App

The Clippy website used to register, confirm the email, log in and out, reset a password, manage or delete the
account, view or delete clippings, add or remove their [labels](#label), and delete labels from the
[label list](#label-list).

### Web API

The Clippy API that the Browser Extension uses to create clippings, to list the user's clippings of one page and to
check whether the user is logged in. It accepts clips only from the Clippy extension.

## Open terminology questions

- "Clip" is also used as a noun in the spec ("a clip was saved", "failed clips", "the web app rejects the clip") to
  mean one attempt to save a clipping. The spec's Web API entry also says "manage clips". Should "clip" (noun) mean
  the attempt and "clipping" the saved result, or should the noun "clip" be avoided?
- The context-menu item is called "Clip" in the spec's purpose section and "Clip to Clippy" in its acceptance criteria.
  The acceptance criteria name is assumed.
- "Clippy" is a working product name to be replaced before any public release.
