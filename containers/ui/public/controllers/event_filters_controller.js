import { Controller } from "../vendor/stimulus.js"
import { FILTERS, set } from "../prefs.js"

// Activity's filter sidebar (anfs-wcnh2, Views::EventSidebar): on a desktop folded away and back,
// kept in this browser (public/prefs.js); on a phone a sheet over the page, opened from the
// Filters button and closed by its × or Esc. Its state is on <html>, so the frame's reload after a
// choice (and the event stream's morph) keeps it; a visit to another page closes the sheet.
const DESKTOP = "(min-width: 768px)"
const root = document.documentElement

document.addEventListener("turbo:before-render", () => delete root.dataset.filterSheet)

export default class extends Controller {
  open(event) {
    event?.preventDefault()
    if (this.desktop()) set(root, this.storage(), FILTERS, false)
    else root.dataset.filterSheet = "open"
    this.element.querySelector("#event-filters input[name=q]")?.focus()
  }

  close(event) {
    event?.preventDefault()
    if (this.desktop()) set(root, this.storage(), FILTERS, true)
    else delete root.dataset.filterSheet
  }

  // Esc on the sheet closes it, before the keys controller's Esc (back) hears it
  escape(event) {
    if (event.key !== "Escape" || this.desktop() || root.dataset.filterSheet !== "open") return
    event.stopPropagation()
    this.close(event)
  }

  desktop() {
    return window.matchMedia(DESKTOP).matches
  }

  storage() {
    try {
      return window.localStorage
    } catch {
      return null
    }
  }
}
