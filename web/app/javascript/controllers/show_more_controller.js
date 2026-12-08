import { Controller } from "@hotwired/stimulus"

// Reveals a long clipping's full text in place of its truncated preview.
export default class extends Controller {
  static targets = [ "preview", "full", "button" ]

  reveal() {
    this.fullTarget.hidden = false
    this.previewTarget.hidden = true
    this.buttonTarget.hidden = true
  }
}
