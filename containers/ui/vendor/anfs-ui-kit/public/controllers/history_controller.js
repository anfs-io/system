import { Controller } from "../vendor/stimulus.js"

// The installed app's back, forward and reload (Views::Layout#history_buttons, anfs-ch4yp): the
// window has no such buttons of its own. Back and forward are disabled when there is nowhere to go,
// where the browser says (the Navigation API's canGoBack and canGoForward); else left enabled.
// Reload is a whole reload, not a Turbo visit.
export default class extends Controller {
  static targets = ["back", "forward"]

  connect() {
    this.update = () => this.state()
    window.navigation?.addEventListener("currententrychange", this.update)
    window.addEventListener("popstate", this.update)
    document.addEventListener("turbo:load", this.update)
    this.state()
  }

  disconnect() {
    window.navigation?.removeEventListener("currententrychange", this.update)
    window.removeEventListener("popstate", this.update)
    document.removeEventListener("turbo:load", this.update)
  }

  back() { history.back() }
  forward() { history.forward() }
  reload() { location.reload() }

  state() {
    const nav = window.navigation
    if (!nav || !("canGoBack" in nav)) return
    if (this.hasBackTarget) this.backTarget.disabled = !nav.canGoBack
    if (this.hasForwardTarget) this.forwardTarget.disabled = !nav.canGoForward
  }
}
