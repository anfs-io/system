import { Controller } from "../vendor/stimulus.js"
import { step } from "../restart.js"

// The stale banner's "Restarting…" (Views::StaleBanner, anfs-zpilh): the app is being restarted
// on the host (its restart: anfs ui restart natively), so this page's server goes away and another
// one comes. It asks GET /restart every second and does what restart.js's step says: reload (the
// new app, or the banner with the failure), or, once it has waited wait seconds, say late (what
// to run, the banner's words) and keep asking.
export default class extends Controller {
  static values = { boot: String, url: String, wait: { type: Number, default: 60 }, late: String }
  static targets = ["status"]

  connect() {
    this.started = Date.now()
    this.timer = setTimeout(() => this.poll(), 1000)
  }

  disconnect() { clearTimeout(this.timer) }

  async poll() {
    let answer = null
    try {
      const response = await fetch(this.urlValue, { cache: "no-store", headers: { accept: "application/json" } })
      if (response.ok) answer = await response.json()
    } catch {
      // the app is down, between its stop and its start
    }
    const next = step(answer, this.bootValue, Date.now() - this.started, this.waitValue)
    if (next === "reload") return window.location.reload()
    if (next === "late" && this.hasStatusTarget && this.lateValue) this.statusTarget.textContent = this.lateValue
    this.timer = setTimeout(() => this.poll(), 1000)
  }
}
