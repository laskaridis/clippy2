# Testing guide

## `web`

- Use `RSpec` with shoulda matchers for unit testing 
- Use `Capybara` with headless Chrome for end-to-end testing.
- `mutineer` used for mutation testing is reserved to be run exclusively by the user, manually.
  NEVER use it as a quality gate yourself.
- Use Devise's `sign_in` in capybara tests instead of going through the login form. The login
  form itself is covered by `session_spec.rb`. Example: `spec/support/label_popover.rb`

## `extensions/chrome`

- Use `vitest` for unit testing. Tests of modules that draw the side panel run in `jsdom`, set by a
  `@vitest-environment jsdom` comment at the top of the file.
- Use Playwright for end-to-end testing (`pnpm test:e2e`, tests in `e2e/*.e2e.js`). They drive Chromium with the
  real extension against the real web app. See
  [extensions/chrome/README.md](../extensions/chrome/README.md#end-to-end-tests).
- Check what cannot be automated (the native context menu, real notification clicks, the real side panel opening and
  closing) manually with the checklist
  in [extensions/chrome/README.md](../extensions/chrome/README.md#manual-end-to-end-checklist).