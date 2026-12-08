# Clippings

## Purpose and scope

Lets a reader keep the exact passages of web text they care about, together with where each passage came from, and
come back to them later. The context owns saving text from a web page as a [clipping](LANGUAGE.md#clipping) in one
gesture, and listing and deleting a user's clippings.

The boundary is **provisional**. The project has one coherent model and no established split. User accounts
(registration, login and logout) are documented here too, because nothing yet shows they form a separate model. The
Browser Extension and the Web App are channels into this one model, not separate contexts.

- Owns: clippings and their source metadata, the rules for accepting or rejecting a clip, who can see and delete a
  clipping, and user accounts and sessions.
- Participants: the [user](LANGUAGE.md#user), who reads on the web, clips passages and manages their clippings.

## Model and business rules

A [user](LANGUAGE.md#user) owns many [clippings](LANGUAGE.md#clipping). Each clipping holds the selected text and
metadata about its [source](LANGUAGE.md#source). A user creates clippings by [clipping](LANGUAGE.md#clip) text in the
[Browser Extension](LANGUAGE.md#browser-extension), and reads and deletes them in the [Web App](LANGUAGE.md#web-app).

**Users and sessions**

- A user is identified by an email address and authenticates with a password.
- Email addresses are compared case-insensitively and stored normalised (trimmed, lowercase). Only one account can
  exist per normalised email. For example, `ME@example.com` cannot register if `me@example.com` exists.
- Passwords must be at least 8 characters and have no other complexity rules. Emails are not verified.
- A failed login never reveals whether the email belongs to an account.
- A [session](LANGUAGE.md#session) lasts until the user logs out, including across browser restarts.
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
- A clipping cannot be edited after it is created.
- Deleting a clipping is permanent and needs the user's confirmation first. There is no soft delete or undo.
- Clippings are listed newest first by clipped-at time.
- Clipping text and titles come from arbitrary pages and are always shown as plain text, never as markup.

**Lifecycle of a clipping**

Clipped (created by an accepted clip) → deleted (permanently, by its owner). There are no other states.

Evidence: [Clippy PoC spec](specs/clippy-poc.spec.md),
[ADR: Extension security](docs/adrs/2026-11-06-extension-security.md).

## Relationships

No external domain models are involved. Source pages are arbitrary third-party websites. Their content is captured as
untrusted plain text, and only the URL, title and host are kept.

## Open questions

- Is account management (users, sessions) a separate context from clippings? It is kept here until the model grows
  (e.g. password reset or account settings).
- Is the stored clipping text the selection as given, or trimmed of leading and trailing whitespace? The spec trims only
  for the length check.
- Does a clipping keep the page title as it was at clip time? The spec implies it does, but doesn't say so.
- The original product memo plans labels, search and non-text content (images). These are out of the PoC's scope, and
  their rules (e.g. whether labels are chosen when clipping) are not yet defined.

## Language

See [Ubiquitous language](LANGUAGE.md).
