import { Controller } from "/vendor/stimulus.js"

// A session's message box: ⌘ Enter (Ctrl Enter) sends it; once it is sent the box is emptied.
export default class extends Controller {
  static targets = ["text"]

  key(event) {
    if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) {
      event.preventDefault()
      this.element.requestSubmit()
    }
  }

  sent(event) {
    if (event.detail.success) this.textTarget.value = ""
  }
}
