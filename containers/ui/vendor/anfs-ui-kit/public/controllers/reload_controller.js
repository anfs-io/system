import { Controller } from "../vendor/stimulus.js"
import { busy, servedAnew } from "../pwa.js"

// The page reloads itself when another process serves the app (anfs-k8nhl): a new version, or a
// restart, whose session secret the page's CSRF token is not. On <body>: served is the process that
// drew the page (Views::Shell, Anfs::UIKit.boot); the page updates send the one serving now each
// time they connect (Anfs::PageUpdates: the served target, replaced), so a reconnect after the ui
// came back says so. Then the page reloads at a quiet moment: no field holding what was not sent,
// no dialog, sheet, menu or popover open (pwa.js's busy), looked at again every `every` seconds;
// until then the next Turbo visit is a whole page load instead. Nothing for the person to do.
export default class extends Controller {
  static values = { served: String, every: { type: Number, default: 15 } }
  static targets = ["served"]

  servedTargetConnected(element) {
    if (servedAnew(this.servedValue, element.dataset.served)) this.due()
  }

  disconnect() { this.stop() }

  due() {
    if (!this.pending) {
      this.pending = true
      this.visit = (event) => {
        event.preventDefault()
        window.location.assign(event.detail.url)
      }
      document.addEventListener("turbo:before-visit", this.visit)
      this.timer = setInterval(() => this.attempt(), this.everyValue * 1000)
    }
    this.attempt()
  }

  attempt() {
    if (busy(document)) return
    this.stop()
    window.location.reload()
  }

  stop() {
    clearInterval(this.timer)
    if (this.visit) document.removeEventListener("turbo:before-visit", this.visit)
    this.pending = false
    this.visit = null
  }
}
