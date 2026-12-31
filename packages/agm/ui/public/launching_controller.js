import { Controller } from "/vendor/stimulus.js"

// Launch agent's Start under way (Views::Sessions::Launching): while it runs, its frame is read
// again every `every` seconds; once it has started a session, `url` is the session's page, opened.
export default class extends Controller {
  static values = { every: Number, url: String }

  connect() {
    if (this.urlValue) {
      window.Turbo ? window.Turbo.visit(this.urlValue) : window.location.assign(this.urlValue)
      return
    }
    if (!this.everyValue) return
    this.timer = setTimeout(() => this.element.closest("turbo-frame")?.reload(), this.everyValue * 1000)
  }

  disconnect() { clearTimeout(this.timer) }
}
