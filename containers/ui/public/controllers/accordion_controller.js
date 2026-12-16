import { Controller } from "../vendor/stimulus.js"

// One group of an accordion (Views::Panel#groups): ruby_ui's Accordion controller pattern (an
// item with an open value, a trigger and an icon), on a table's <tbody>: its first row is the
// trigger, the rest its content, hidden by CSS while data-state is closed. No animation: rows
// have no height to animate. The groups open are kept per table (key) in localStorage, so the
// event stream's re-render and the next page keep them; forced is the filter's: a group it
// matches in shows while the filter does, and the remembered state comes back when it is cleared.
// A group with something to do (attention: outdated, missing) opens by itself until the person
// closes it, which is kept too (anfs-xhlj 8).
export default class extends Controller {
  static values = { key: String, name: String, open: Boolean, forced: Boolean, attention: Boolean }
  static targets = ["trigger"]

  connect() {
    this.openValue = this.load().includes(this.nameValue) ||
      (this.attentionValue && !this.load("closed").includes(this.nameValue))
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

  storageKey(which) { return `anfs-ui:${which}:${this.keyValue}` }

  load(which = "open") {
    try {
      const names = JSON.parse(localStorage.getItem(this.storageKey(which)))
      return Array.isArray(names) ? names : []
    } catch {
      return []
    }
  }

  // The groups open, and the groups with something to do that the person closed
  save() {
    this.store("open", this.openValue)
    if (this.attentionValue) this.store("closed", !this.openValue)
  }

  store(which, member) {
    const names = this.load(which).filter((name) => name !== this.nameValue)
    if (member) names.push(this.nameValue)
    try {
      localStorage.setItem(this.storageKey(which), JSON.stringify(names))
    } catch {
      // Storage refused (private window): the group stays as it is until the next re-render.
    }
  }
}
