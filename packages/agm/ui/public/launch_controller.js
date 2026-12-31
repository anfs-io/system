import { Controller } from "/vendor/stimulus.js"

// Launch agent: the dialog (a native <dialog>: it keeps the focus inside, Esc closes it). Start
// keeps it open: its answer puts the Start under way in the dialog's frame (Views::Sessions::Starting),
// which ends on the session's page or says why it did not start; a write refused says so above the
// buttons (the ui's write_errors.js). The space's agents are read again once the Start is sent.
export default class extends Controller {
  static targets = ["dialog"]

  open() {
    this.dialogTarget.showModal()
    const frame = this.dialogTarget.querySelector("turbo-frame#agm-launch")
    if (!frame) return
    // a Start still under way stays in view; one that ended gives way to the choices again
    if (frame.querySelector('[data-launch-state="running"]')) return
    if (!frame.getAttribute("src") && frame.dataset.choices) {
      frame.src = frame.dataset.choices
    } else if (this.opened && frame.getAttribute("src")) {
      // read again each time it opens: a sign-in done meanwhile shows
      frame.reload()
    }
    this.opened = true
  }

  close() { this.dialogTarget.close() }

  submitted(event) {
    if (!event.detail.success) return
    document.querySelectorAll("turbo-frame[data-agm-refresh]").forEach((frame) => frame.reload())
  }
}
