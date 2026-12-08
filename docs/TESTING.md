# Testing guide

## `web`

- Use `RSpec` with shoulda matchers for unit testing 
- Use `Capybara` with headless Chrome for end-to-end testing.

## `extensions/chrome`

- Use `vitest` for unit testing.
- Check the extension end-to-end manually with the checklist in
  [extensions/chrome/README.md](../extensions/chrome/README.md#manual-end-to-end-checklist).