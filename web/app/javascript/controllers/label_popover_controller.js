import { Controller } from "@hotwired/stimulus"

// Closes the popover that adds labels to a clipping, and keeps focus and its buttons right, also when a label is
// removed from the clipping. The server opens it and shows it again when a label is refused.
export default class extends Controller {
  static targets = [ "openButton", "popover", "choice", "name", "submit" ]

  popoverTargetConnected(popover) {
    this.updateExpanded()
    this.updateSubmit()
    this.focusFirstField()
    popover.scrollIntoView({ block: "nearest" })
  }

  popoverTargetDisconnected() {
    this.updateExpanded()
  }

  // Removing a label can take away or reset a choice while the popover is open.
  choiceTargetDisconnected() {
    if (this.hasPopoverTarget) this.updateSubmit()
  }

  // The first label that can be chosen when the popover opens. After an error, or without such a label, the text field.
  focusFirstField() {
    const hasError = this.nameTarget.getAttribute("aria-invalid") === "true"
    if (this.hasChoiceTarget && !hasError) this.choiceTarget.focus()
    else this.focusEndOfName()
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
    const count = this.labelCount
    this.submitTarget.textContent = count === 0 ? "Add" : `Add ${count} ${count === 1 ? "label" : "labels"}`
  }

  closeIfOpen(event) {
    if (!this.hasPopoverTarget) return

    event.preventDefault()
    this.close()
  }

  close() {
    this.popoverTarget.remove()
    this.focusOpenButton()
  }

  focusOpenButton() {
    this.openButtonTarget.focus()
  }

  // While an input method composes a character, Escape cancels only that character.
  closeWithEscape(event) {
    if (!event.isComposing) this.close()
  }

  closeWhenAdded({ detail }) {
    if (detail.success) this.close()
  }

  // A click outside must not lose what the user chose or wrote. Pressing a button with the keyboard is also a click,
  // with a detail of 0, and does not close the popover.
  closeUnlessFilledIn({ target, detail }) {
    if (!this.hasPopoverTarget || detail === 0) return
    if (this.popoverTarget.contains(target) || this.labelCount > 0) return

    this.popoverTarget.remove()
  }

  // How many labels the user chose and wrote.
  get labelCount() {
    const chosen = this.choiceTargets.filter((choice) => choice.checked).length
    return this.nameTarget.value.trim() === "" ? chosen : chosen + 1
  }
}
