# Clippy Chrome extension

Adds a "Clip to Clippy" context-menu item that saves the selected text to the Clippy web app, using the web app's
session cookie (see [extension security ADR](../../docs/adrs/2026-11-06-extension-security.md)).

Clicking the toolbar icon opens a side panel. Logged out, it shows a "Log in" button that opens the web app's login
page (`/users/sign_in`) in a new tab. Logged in, it lists the user's newest 20 clippings of the page in the active tab
of its window, and follows that window as the user switches tabs or navigates. "Load more" adds the next 20 older
clippings below the list, and is there only while older ones exist. If that fails, the list stays, "Clippy could not be
reached." appears next to the button, and clicking it again retries. Texts over 300 characters are cut until "Show more"
is clicked. The labels of a clipping are shown below its text, in the web app's order. They can be changed only in the
web app.

An open panel asks for the newest 20 clippings again when a clip from its page is saved, also while "Log in" is shown,
and when the user returns to it. If they or their labels changed, it shows only those 20, with long texts cut again. If
not, or if the request fails, the list stays as the user left it, with expanded texts and clippings added by "Load
more". Those can therefore show outdated labels. If it fails with nothing listed, "Clippy could not be reached." is
shown. A rejected clip or one from another page causes no request. While "Log in" is shown, returning to the panel
checks the login instead.

Following tabs needs the `tabs` permission, for which packaged installs show the warning "Read your browsing history".
While the panel is open and the user is logged in, the web app receives the URL of each `http` or `https` page that is
shown, without its fragment. It does not log or store it.

A failed clip is reported three ways, because the OS may block Chrome's notifications: a notification, a red `!` badge
on the tab's icon, and "Your last clip was not saved." with the reason at the top of the side panel. The badge stays
until the next clip on that tab or until the panel is opened. The panel message goes away after the next saved clip.

## Extension ID

The ID is pinned by the public `key` in `src/manifest.json`:

```
gllcimlannaajggkaenonkfkloncnaee
```

The web app only accepts clips with `Origin: chrome-extension://<CLIPPY_EXTENSION_ID>`, so set it in `web/.env`:

```
CLIPPY_EXTENSION_ID=gllcimlannaajggkaenonkfkloncnaee
```

`web/.env.example` already holds this value. The ID is public, not a secret.

### Regenerating the key

Only needed to change the ID. The private key `clippy-key.pem` is git-ignored and must never be committed.

```sh
cd extensions/chrome
openssl genrsa -out clippy-key.pem 2048
# Public key for the manifest "key" field
openssl rsa -in clippy-key.pem -pubout -outform DER | base64 | tr -d '\n'
# Extension ID: first 32 hex chars of the SHA-256 of the DER public key, mapped 0-f to a-p
openssl rsa -in clippy-key.pem -pubout -outform DER | shasum -a 256 | head -c 32 | tr 0-9a-f a-p
```

Then update `key` in `src/manifest.json`, this README and `CLIPPY_EXTENSION_ID` in `web/.env` and `web/.env.example`.

## Loading it in Chrome

1. Start the web app on `http://localhost:3000` with `CLIPPY_EXTENSION_ID` set. See [web/README.md](../../web/README.md)
   for the other variables it needs to boot.
2. Open `chrome://extensions`, turn on Developer mode, click "Load unpacked" and pick `extensions/chrome/src/`.
3. Check the card shows the ID above.
4. Log in to the web app in the same Chrome profile. A new account must confirm its email first, through the link
   shown in Mailpit at http://localhost:8025, or log in with Google.

## Tests

```sh
pnpm install --frozen-lockfile
pnpm test
```

`pnpm test:coverage` runs the unit tests with a coverage report.

To run every check CI runs except the end-to-end tests (lint, formatting, type check, dependency audit and unit tests
with coverage), run `make chrome:check` from the repository root.

### End-to-end tests

`e2e/` drives Chromium with the real extension against the real web app, using Playwright. Playwright starts the web
app on port 3000 in development (`bin/rails db:prepare && bin/rails server`) with the env in `WEB_APP_ENV` from
`playwright.config.js`, or reuses one already running there outside CI. A reused app must have the same
`CLIPPY_EXTENSION_ID` and a `LOGIN_RATE_LIMIT` well above 50, such as the 1000 in `web/.env.example`, because a run logs
in about 50 times. Postgres must be running. `e2e/users.js` creates a batch of confirmed users with `bin/rails runner`
in the development database before the tests run, and another if they run out. Each login at `/users/sign_in` takes an
unused one, so Mailpit is not needed.

```sh
pnpm exec playwright install chromium
pnpm test:e2e
```

The native context menu and notification clicks cannot be automated, so the tests load a copy of the extension with a
blank `e2e.html` page and call the extension's own `clipSelection` and `handleNotificationClick` there, with the real
Chrome APIs. Two tests in `extension.e2e.js` instead dispatch the menu click in the real service worker. The real side
panel cannot be opened either, so the tests open `sidepanel/sidepanel.html` in a tab. Test pages are served by
Playwright, so the web app needs no test-only routes.

## Manual end-to-end checklist

`pnpm test:e2e` automates checks 1, 4, 6, 8, 9, 10, 13, 14, 15 and 18, and partly 16 (the click handler, not a real
click), 17 (the message, not the absence of a retry), 19 (the message, not the menu), 20 (the panel settings, not a
real click), 21 (the Close button closing its page, not the real panel), 22 (each step, in a tab instead of the real
panel), 24 (the message, not the badge clearing), 25, 26 and 27 (in a tab instead of the real panel, and 26 without
the address bar), 29 (in a tab, not from the menu) and 30 (in a tab, with a simulated focus). The rest are manual only.

Run in Chrome with the extension loaded and the web app running. Inspect requests in the service worker DevTools
(`chrome://extensions` > Clippy > "service worker"). Fill in Result (pass or fail) and Notes.

If check 4 fails (no `Cookie`, or `Origin` is not `chrome-extension://<id>`), STOP and escalate. Do not work around it,
because the fallback (a bearer token) changes an accepted ADR.

Date: \
Chrome version: \
Tester:

| # | Check | Result | Notes |
|---|-------|--------|-------|
| 1 | Remove and load the extension again. The ID stays the same and equals the ID above. | | |
| 2 | `git status --ignored` lists `clippy-key.pem` as ignored, and `git log --all -- '*.pem'` is empty. | | |
| 3 | `CLIPPY_EXTENSION_ID` in `web/.env` equals the ID above. | | |
| 4 | Logged in, clip on an `https://` page. The POST sends `Cookie` and the extension `Origin`, and gets `201`. | | |
| 5 | "Clip to Clippy" is shown when right-clicking a selection on an `http://` page and on an `https://` page. | | |
| 6 | A multi-line selection is stored with its line breaks. | | |
| 7 | The saved clipping has the page's URL and title, the host from the URL and the time of the clip. | | |
| 8 | After a clip, the icon shows a ✓ badge that clears by itself within a few seconds. | | |
| 9 | No notification is shown after a successful clip. | | |
| 10 | Clipping the same text from the same page twice gives two clippings. | | |
| 11 | The menu item is absent when right-clicking with no selection. | | |
| 12 | The menu item is absent on `chrome://` pages, `file://` pages and in the PDF viewer. | | |
| 13 | A selection inside a same-origin iframe is clipped, with line breaks. | | |
| 14 | A selection inside a cross-origin iframe is clipped (through the fallback, line breaks may be lost). | | |
| 15 | Logged out, clip a selection. A "not logged in" notification and a red `!` badge show. Nothing is saved. | | |
| 16 | Clicking the "not logged in" notification opens the web app's login page in a new tab. | | |
| 17 | Server stopped, clip. "Could not be reached" is shown. After a restart no clipping appears (no retry). | | |
| 18 | Clip a selection over 50,000 characters. "The selection is too long to clip" is shown and nothing is saved. | | |
| 19 | Clip a whitespace-only selection (e.g. only line breaks). "No text to clip" is shown. Note it if no menu. | | |
| 20 | Click the Clippy toolbar icon. The side panel opens next to the page. | | |
| 21 | Click X at the top right of the side panel. It closes. Clicking the icon again reopens it. | | |
| 22 | Logged out, open the panel, click "Log in", log in (confirmed account), click back. Clippings, no button. | | |
| 23 | Block Chrome's notifications in the OS settings, fail a clip. The icon shows a red `!` that does not clear. | | |
| 24 | After a failed clip, open the panel. It shows "Your last clip was not saved." and why. The `!` clears. | | |
| 25 | Panel open, fail a clip, then save one on the same tab. The message comes and goes, `!` becomes ✓. | | |
| 26 | Panel open, switch tabs, use a link, back, the address bar and an in-page URL change. The list follows. | | |
| 27 | Panel open in two windows. Browse in one. Only its list follows. Swap and repeat. | | |
| 28 | Close the panel and browse. The web app's log shows no `"GET","path":"/api/v1/clippings"`. | | |
| 29 | Panel open, clip from the page's context menu. The clip appears at the top without a click in the panel. | | |
| 30 | Click in the page, then "Show more" in the panel. One click expands the text, and it stays expanded. | | |
| 31 | Over 20 clippings, click in the page, then "Load more". One click adds the older ones once, and they stay. | | |
