import { Controller } from "../vendor/stimulus.js"

// The stale banner's "Restarting…" (Views::StaleBanner, anfs-zpilh): the ui is being restarted on
// the host (pcm down ui, then pcm up ui), so this page's server goes away and another one comes. It
// asks GET /restart every second, a failed fetch being the ui down; once another process answers
// (its boot is not this page's), or this one says the restart is no longer running (it failed),
// the page reloads: the new ui, or the banner with the failure. After wait seconds it says what to
// run instead.
export default class extends Controller {
  static values = { boot: String, url: String, wait: { type: Number, default: 180 } }
  static targets = ["status"]

  connect() {
    this.started = Date.now()
    this.timer = setTimeout(() => this.poll(), 1000)
  }

  disconnect() { clearTimeout(this.timer) }

  async poll() {
    try {
      const response = await fetch(this.urlValue, { cache: "no-store", headers: { accept: "application/json" } })
      if (response.ok) {
        const answer = await response.json()
        if (answer.boot !== this.bootValue || answer.status !== "running") return window.location.reload()
      }
    } catch {
      // the ui is down, between its stop and its start
    }
    if (Date.now() - this.started > this.waitValue * 1000) return this.giveUp()
    this.timer = setTimeout(() => this.poll(), 1000)
  }

  giveUp() {
    if (this.hasStatusTarget) {
      this.statusTarget.textContent = "anfs-ui has not come back: run pcm up ui in a terminal (pcm logs ui says why)"
    }
  }
}
