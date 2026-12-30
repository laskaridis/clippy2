// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// Turbo aborts a form submission when the next one or a page visit starts. In the clippings list the server has then
// made the change, but the page keeps showing what was there before. So there a change is only aborted when the user
// leaves the list. It must be then, because a late answer could log the user in again or replace the new page.
let changes = new AbortController()

function abortChanges() {
  changes.abort()
  changes = new AbortController()
}

addEventListener("turbo:before-fetch-request", ({ target, detail: { fetchOptions } }) => {
  if (fetchOptions.method !== "GET" && target.closest("#clippings")) fetchOptions.signal = changes.signal
})
addEventListener("turbo:submit-start", ({ target }) => {
  if (!target.closest("#clippings")) abortChanges()
})
addEventListener("turbo:visit", abortChanges)
