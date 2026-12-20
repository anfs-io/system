import { Controller } from "../vendor/stimulus.js"
import { closingOnRender } from "../facets.js"
import { FILTERS, isOn, set } from "../prefs.js"

// A filter sidebar (Views::FilterSidebar, anfs-wcnh2, anfs-oyg9s: Events', Work's items) and
// what opens and folds it, on the element around them (Views::FilterLayout). On a desktop it folds
// away and back: its « or × (close), the arrow at the table's top-left corner (toggle, pointing
// back out while folded), kept in this browser for every such page (public/prefs.js). On a phone it
// is a sheet over the page, opened from the Filters button (open) and closed by its × or Esc. Its
// state is on <html>, so the frame's reload after a choice (and the event stream's morph) keeps it;
// a visit to another page closes the sheet.
const DESKTOP = "(min-width: 768px)"
const root = document.documentElement

// A visit to another page closes the sheet as the new body goes in. Not every turbo:before-render is
// one (anfs-2zvbq): the sidebar's form advances the address bar, so each of its reloads is promoted
// to a page visit that renders nothing (Turbo's willRender: false) but still sends the event, which
// closed the sheet at the search's first pause. Its render is what only a real one calls; a morph
// (the event stream's refresh) keeps the page, and the sheet.
document.addEventListener("turbo:before-render", (event) =>
  closingOnRender(event.detail, () => delete root.dataset.filterSheet))

// On a desktop the sidebar is a pane that scrolls by itself (anfs-kygen); a choice in it reloads the
// frame around it, which would put a new sidebar at its top. Its scroll is taken as the frame is
// about to render and given to the new one as it connects; the list beside it starts at its top.
let kept = null
document.addEventListener("turbo:before-frame-render", (event) => {
  const sidebar = event.target.querySelector(".filter-sidebar[id]")
  kept = sidebar ? { id: sidebar.id, top: sidebar.scrollTop } : null
})

export default class extends Controller {
  static targets = ["sidebar", "fold"]

  connect() {
    this.show()
  }

  // The sidebar the frame's reload put in: where the one before it was scrolled to
  sidebarTargetConnected(sidebar) {
    if (kept?.id === sidebar.id) sidebar.scrollTop = kept.top
    kept = null
  }

  // The fold arrows: expanded or not, as the sidebar is
  foldTargetConnected() {
    this.show()
  }

  open(event) {
    event?.preventDefault()
    if (this.desktop()) set(root, this.storage(), FILTERS, false)
    else root.dataset.filterSheet = "open"
    this.show()
    this.search()?.focus()
  }

  close(event) {
    event?.preventDefault()
    if (this.desktop()) set(root, this.storage(), FILTERS, true)
    else delete root.dataset.filterSheet
    this.show()
  }

  // The arrow: fold it away, or bring it back
  toggle(event) {
    if (isOn(root, FILTERS)) this.open(event)
    else this.close(event)
  }

  // Esc on the sheet closes it, before the keys controller's Esc (back) hears it
  escape(event) {
    if (event.key !== "Escape" || this.desktop() || root.dataset.filterSheet !== "open") return
    event.stopPropagation()
    this.close(event)
  }

  show() {
    const folded = isOn(root, FILTERS)
    for (const fold of this.foldTargets) {
      fold.setAttribute("aria-expanded", String(!folded))
      const label = folded ? "Show the filters" : "Hide the filters"
      fold.setAttribute("aria-label", label)
      fold.title = label
    }
  }

  search() {
    return this.hasSidebarTarget ? this.sidebarTarget.querySelector("input[name=q]") : null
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
