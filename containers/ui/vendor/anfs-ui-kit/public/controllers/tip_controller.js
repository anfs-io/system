import { Controller } from "../vendor/stimulus.js"
import { beside, place } from "../place.js"

// A tooltip for an element with a title (a package's description on its name): shown at once on
// hover or keyboard focus, beside it, and hidden on leaving, blur or Esc. The title moves into
// the tooltip so the browser's own does not show as well; without JS the title is the tooltip.
// One element serves the page, on the body, so a table's scroll box (or the rail) does not clip
// it. Below the element by default; data-tip-side-value="right" puts it to its right, centred
// (the rail's icons). Inside an element with data-tips-off (the rail while it is open, or about to
// open: its labels say the same) none shows.
export default class extends Controller {
  static values = { side: String }

  connect() {
    this.text = this.element.getAttribute("title") ?? ""
    this.element.removeAttribute("title")
    this.element.setAttribute("aria-description", this.text)
    this.show = this.show.bind(this)
    this.hide = this.hide.bind(this)
    this.escape = (event) => event.key === "Escape" && this.hide()
    for (const name of ["mouseenter", "focus"]) this.element.addEventListener(name, this.show)
    for (const name of ["mouseleave", "blur"]) this.element.addEventListener(name, this.hide)
    this.element.addEventListener("keydown", this.escape)
  }

  disconnect() {
    this.hide()
    this.element.setAttribute("title", this.text)
  }

  show() {
    if (this.element.closest("[data-tips-off]")) return
    const tip = tooltip()
    tip.textContent = this.text
    tip.hidden = false
    const at = this.sideValue === "right" ? beside : place
    const { top, left } = at(this.element.getBoundingClientRect(),
      { width: tip.offsetWidth, height: tip.offsetHeight }, { width: innerWidth, height: innerHeight })
    Object.assign(tip.style, { top: `${top}px`, left: `${left}px` })
  }

  hide() {
    const tip = document.getElementById("tooltip")
    if (tip && tip.textContent === this.text) tip.hidden = true
  }
}

function tooltip() {
  let tip = document.getElementById("tooltip")
  if (!tip) {
    tip = Object.assign(document.createElement("div"), { id: "tooltip", className: "tooltip", hidden: true })
    tip.setAttribute("role", "tooltip")
    document.body.append(tip)
  }
  return tip
}
