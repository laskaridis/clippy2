import { Controller } from "@hotwired/stimulus"

// Closes the popover that adds labels to a clipping, and keeps focus and its buttons right. The server opens it and
// shows it again when a label is refused.
export default class extends Controller {
  static targets = [ "openButton", "popover", "name", "submit" ]

  popoverTargetConnected(popover) {
    this.updateExpanded()
    this.updateSubmit()
    this.focusEndOfName()
    popover.scrollIntoView({ block: "nearest" })
  }

  popoverTargetDisconnected() {
    this.updateExpanded()
  }

  // The user goes on writing where a refused text ends.
  focusEndOfName() {
    this.nameTarget.focus({ preventScroll: true })
    this.nameTarget.setSelectionRange(-1, -1)
  }

  updateExpanded() {
    this.openButtonTarget.setAttribute("aria-expanded", this.hasPopoverTarget)
  }

  updateSubmit() {
    this.submitTarget.textContent = this.isWritten ? "Add 1 label" : "Add"
  }

  closeIfOpen(event) {
    if (!this.hasPopoverTarget) return

    event.preventDefault()
    this.close()
  }

  close() {
    this.popoverTarget.remove()
    this.openButtonTarget.focus()
  }

  // While an input method composes a character, Escape cancels only that character.
  closeWithEscape(event) {
    if (!event.isComposing) this.close()
  }

  closeWhenAdded({ detail }) {
    if (detail.success) this.close()
  }

  // A click outside must not lose what the user wrote.
  closeUnlessWritten({ target }) {
    if (!this.hasPopoverTarget || this.popoverTarget.contains(target) || this.isWritten) return

    this.popoverTarget.remove()
  }

  get isWritten() {
    return this.nameTarget.value.trim() !== ""
  }
}
