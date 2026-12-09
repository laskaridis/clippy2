# Clippings — Ubiquitous Language

These meanings apply within [Clippings](CONTEXT.md).

## Terms

### User

A person with a Clippy account, identified by a normalised (trimmed, lowercase) email address and authenticated by a
password.

- Related terms: [Session](#session), [Clipping](#clipping).
- Evidence: [spec](specs/clippy-poc.spec.md), domain language and US-001.

### Session

A user's login in the Web App. It lasts until the user logs out and survives browser restarts. The Browser Extension
uses the same session to clip.

- Usage: "Logging out ends the session, so clipping stops too."
- Synonyms / deprecated names: "login" is used informally for the same thing.
- Evidence: [spec](specs/clippy-poc.spec.md) assumptions,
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
time. It belongs to exactly one user and cannot be edited.

- Usage: "Delete the clipping."
- Related terms: [Clip](#clip), [Source](#source), [Clipped-at time](#clipped-at-time).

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

### Selection

The text the user has highlighted on a page when they clip. It is plain text with line breaks kept. A selection that is
whitespace only, or longer than 50,000 characters after trimming, cannot be clipped.

### Browser Extension

The Clippy Chrome extension, the channel used to clip. It has no login of its own and relies on the user's
[session](#session). Its side panel, opened from the toolbar icon, offers to log in when the user is logged out.

### Web App

The Clippy website used to register, log in and out, and view or delete clippings.

### Web API

The Clippy API that the Browser Extension uses to create clippings and to check whether the user is logged in. It
accepts clips only from the Clippy extension.

## Open terminology questions

- "Clip" is also used as a noun in the spec ("a clip was saved", "failed clips", "the web app rejects the clip") to
  mean one attempt to save a clipping. The spec's Web API entry also says "manage clips". Should "clip" (noun) mean
  the attempt and "clipping" the saved result, or should the noun "clip" be avoided?
- The context-menu item is called "Clip" in the spec's purpose section and "Clip to Clippy" in its acceptance criteria.
  The acceptance criteria name is assumed.
- "Clippy" is a working product name to be replaced before any public release.
