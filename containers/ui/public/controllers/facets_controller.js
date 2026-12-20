import { Controller } from "../vendor/stimulus.js"
import { morphChildren } from "../vendor/turbo.js"
import { blankNames, focusSelector, keepTyped } from "../facets.js"
import { matches, zonedDate } from "../prefs.js"

// A filter form (Views::FilterSidebar's: Events', and Work's items in stack/chorus):
// a GET form whose submission reloads the page's Turbo
// frame and advances the address bar. Without JS its Apply button sends it; here a ticked choice in
// the form (a domain, an event type, group similar, a column) or a custom date sends it at once (a
// date as the start or the end of that day in the viewer's zone) and the search after a pause, Apply
// goes, blank fields are left out of the URL, and the control that changed has the focus again
// once the frame is replaced (the menu opened again when the change was in it), from `pending`: the
// form is a new element by then.
const PAUSE = 300
let pending = null

// The search keeps its element while it is typed in (anfs-2zvbq). A pause in the typing reloads the
// frame, which replaced the form and the field in it: the focus went (on a phone the keyboard closed
// with it) and what was typed during the fetch was lost. While the focus is in the sidebar's search,
// the frame's new content is morphed into it instead, the field itself left as it is (its value,
// caret, focus, keyboard), the form and its controller kept; the list, the counts and the rest
// change as a replace would. A tick, a link or Back still replaces the frame.
document.addEventListener("turbo:before-frame-render", (event) => {
  // the form stays connected: nothing to give back
  if (keepTyped(event.detail, event.target, document.activeElement, morphChildren)) pending = null
})

export default class extends Controller {
  static targets = ["apply", "menu", "add", "find"]

  connect() {
    // The choices the list was made with: a page Back restores is Turbo's copy of it taken as the
    // change was sent (a box ticked on the way out shows ticked), and its markup is the list's own
    this.element.reset()
    const restore = pending
    pending = null
    if (restore) requestAnimationFrame(() => this.restore(restore))
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  // A change sends the form, so no Apply ([hidden] would lose to its utilities); a morph brings it back
  applyTargetConnected(button) {
    button.remove()
  }

  // formdata: drop what is blank, so ?q= never reaches the address bar
  prune(event) {
    for (const name of blankNames(event.formData.entries())) event.formData.delete(name)
    for (const name of ["from", "to"]) {
      const value = event.formData.get(name)
      if (value) event.formData.set(name, zonedDate(value, { ending: name === "to" }))
    }
  }

  // A list's own search (the event types'): its entries that do not match hidden, nothing sent
  narrow(event) {
    const list = this.element.querySelector(event.target.dataset.list)
    if (!list) return
    for (const entry of list.querySelectorAll("[data-text]")) entry.hidden = !matches(entry.dataset.text, event.target.value)
  }

  changed(event) {
    const control = event.target
    if (control.type !== "checkbox" && control.type !== "date") return
    this.send(control)
  }

  typed(event) {
    const control = event.target
    if (control.type !== "search" || control.name !== "q") return
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.send(control), PAUSE)
  }

  send(control) {
    pending = {
      selector: focusSelector(control),
      menu: this.hasMenuTarget && this.menuTarget.matches(":popover-open"),
      find: this.hasFindTarget ? this.findTarget.value : "",
      caret: control.name === "q" ? control.selectionStart : null,
    }
    this.element.requestSubmit()
  }

  restore({ selector, menu, find, caret }) {
    if (menu && this.hasAddTarget) {
      this.restoring = true // the menu's toggle event comes later: opened() leaves the focus to this
      this.findTarget.value = find
      this.findTarget.dispatchEvent(new Event("search"))
      this.addTarget.click()
    }
    const control = selector && this.element.querySelector(selector)
    if (!control) return
    control.focus()
    if (caret !== null && caret !== undefined) control.setSelectionRange?.(caret, caret)
  }

  // A chip's values: the menu, searched for that filter ("State: ")
  reveal(event) {
    if (!this.hasAddTarget) return
    this.findTarget.value = `${event.currentTarget.dataset.filter}: `
    this.findTarget.dispatchEvent(new Event("search"))
    if (!this.menuTarget.matches(":popover-open")) this.addTarget.click()
  }

  // The menu opened: the focus in its search, unless a change is being given back its focus
  opened(event) {
    if (event.newState !== "open") return
    if (this.restoring) {
      this.restoring = false
      return
    }
    this.findTarget.focus()
  }
}
