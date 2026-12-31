# Security

Clippy stores private text taken from any website. The extension has no login of its own and uses the web app's session
cookie, see [ADR: Extension security](adrs/2026-11-06-extension-security.md).

## Key threats

| Threat | How it is addressed |
|---|---|
| Script injection through clip text, titles or URLs | Output is escaped. Only `http(s)` URLs are saved |
| Forged requests from sites or other extensions | CSRF tokens for HTML. `Origin` check and `SameSite=Lax` for the API |
| Access to another user's data | Every record is reached through `current_user` |
| Passwords exposed by a stolen database | Only bcrypt hashes are stored, never the passwords |
| Password guessing | Accounts lock and logins are rate limited per IP address |
| Discovering who has an account | Devise paranoid mode. Sign-up is the exception, see below |
| Takeover through Google linking | Only verified emails link. A password set before confirmation is dropped |
| Leaking the pages a user visits | Page URLs are not stored and are filtered from request logs and traces |
| A stolen session taking over an account | The email is fixed. Deleting needs the password, if the account has one |
| Vulnerable dependencies | CI audits gems and packages and runs `brakeman`. Dependabot sends weekly updates |
| Leaked secrets | Secrets come only from env vars. `gitleaks` scans commits after `pre-commit install`, not in CI |

## Open threats

| Threat | Status |
|---|---|
| No Content Security Policy to limit an injected script | Open |
| Sign-up and the account email forms are not rate limited, so they can flood an inbox | Open |
| Clipping titles and URLs have no length limit, and users have no quotas | Open |
| A stolen session survives logout and lasts while it is used, until the password changes | Open |
| A stolen session can set a first password on a Google-only account, and the owner is not told | Open |
| A stolen session can delete a Google-only account and all its clippings | Open |
| Clippings are stored as plain text, so a stolen database exposes them | Open |
| Debug level query logs hold page URLs | Open |
| The extension calls the web app over plain HTTP (`localhost`) | Open until deployment |
| Anyone who knows an email can lock that account, Google login included | Accepted |
| Sign-up reveals that an email is taken | Accepted |
| A same-site page can tell whether the user is logged in, and may guess clipped URLs from timing | Accepted |

## Rules for changes

- Do not add CORS headers to `/api/v1`, or host untrusted content on a sibling subdomain, without revisiting the ADR.
  Both would weaken what protects the API's `GET` requests.
- `GET` and `HEAD` under `/api/v1` may arrive without an `Origin`, so they must never change anything.
- API refusals must stay JSON. A redirect to the login would store the requested page URL in the session.
- Never store or log the URL of a page the user only visits.
- Never commit the extension's private key (`*.pem`). It allows building an extension that passes the `Origin` check.
- Do not use Rails credentials or `master.key`.
