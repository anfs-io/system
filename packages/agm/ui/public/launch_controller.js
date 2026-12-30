import { Controller } from "/vendor/stimulus.js"

// Launch agent: the dialog (a native <dialog>: it keeps the focus inside, Esc closes it), shut once
// the start is under way, the space's agents read again at once.
export default class extends Controller {
  static targets = ["dialog"]

  open() {
    this.dialogTarget.showModal()
    const frame = this.dialogTarget.querySelector("turbo-frame[src]")
    // read again each time it opens: a sign-in done meanwhile shows
    if (this.opened && frame) frame.reload()
    this.opened = true
  }

  close() { this.dialogTarget.close() }

  submitted(event) {
    if (!event.detail.success) return
    this.close()
    document.querySelectorAll("turbo-frame[data-agm-refresh]").forEach((frame) => frame.reload())
  }
}
