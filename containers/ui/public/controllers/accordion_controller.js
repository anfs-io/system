import { Controller } from "../vendor/stimulus.js"

// One group of an accordion (Views::Panel#groups): ruby_ui's Accordion controller pattern (an
// item with an open value, a trigger and an icon), on a table's <tbody>: its first row is the
// trigger, the rest its content, hidden by CSS while data-state is closed. No animation: rows
// have no height to animate. The groups open are kept per table (key) in localStorage, so the
// event stream's re-render and the next page keep them; forced is the filter's: a group it
// matches in shows while the filter does, and the remembered state comes back when it is cleared.
export default class extends Controller {
  static values = { key: String, name: String, open: Boolean, forced: Boolean }
  static targets = ["trigger"]

  connect() {
    this.openValue = this.load().includes(this.nameValue)
    this.render()
  }

  toggle() {
    this.openValue = !this.shown
    this.forcedValue = false
    this.save()
  }

  openValueChanged() { this.render() }
  forcedValueChanged() { this.render() }

  get shown() { return this.openValue || this.forcedValue }

  render() {
    this.element.dataset.state = this.shown ? "open" : "closed"
    if (this.hasTriggerTarget) this.triggerTarget.setAttribute("aria-expanded", String(this.shown))
  }

  get storageKey() { return `anfs-ui:open:${this.keyValue}` }

  load() {
    try {
      const names = JSON.parse(localStorage.getItem(this.storageKey))
      return Array.isArray(names) ? names : []
    } catch {
      return []
    }
  }

  save() {
    const names = this.load().filter((name) => name !== this.nameValue)
    if (this.openValue) names.push(this.nameValue)
    try {
      localStorage.setItem(this.storageKey, JSON.stringify(names))
    } catch {
      // Storage refused (private window): the group stays as it is until the next re-render.
    }
  }
}
