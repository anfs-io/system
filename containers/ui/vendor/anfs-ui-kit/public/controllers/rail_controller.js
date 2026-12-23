import { Controller } from "../vendor/stimulus.js"
import { RailState } from "../rail.js"

// The rail (views/rail.rb): its open and closed from rail.js, shown as data-expanded on the nav
// (app.css draws the menu from it), and its trees' chevrons. While it is open, or about to open,
// the icons' tooltips are off (data-tips-off: tip_controller.js) and the one showing is hidden. A
// Turbo morph (a page's refresh) puts the server's attributes back, so the state is applied again.
export default class extends Controller {
  connect() {
    this.state = new RailState((open) => this.render(open))
    this.reapply = () => this.render(this.state.open)
    document.addEventListener("turbo:morph", this.reapply)
    // A rail link followed with the pointer still on it: the new page's rail opens at once
    if (this.element.matches(":hover")) this.state.apply(true)
  }

  disconnect() {
    document.removeEventListener("turbo:morph", this.reapply)
    this.state.cancel()
  }

  enter() {
    this.state.enter()
    this.tips()
  }

  leave() {
    this.state.leave({ keyboard: this.element.querySelector(":focus-visible") !== null })
    this.tips()
  }

  focus() {
    this.state.focus()
  }

  blur(event) {
    if (event.relatedTarget && this.element.contains(event.relatedTarget)) return
    this.state.blur({ hovered: this.element.matches(":hover") })
  }

  key(event) {
    if (event.key !== "Escape") return
    if (this.state.escape()) event.preventDefault()
    this.tips()
  }

  // A chevron: its branch open or shut
  twist(event) {
    const button = event.currentTarget
    const open = button.getAttribute("aria-expanded") !== "true"
    button.setAttribute("aria-expanded", String(open))
    document.getElementById(button.getAttribute("aria-controls")).hidden = !open
    button.closest(".rail-item").toggleAttribute("data-open", open)
  }

  // Closed before Turbo keeps the page for its back button
  reset() {
    this.state.cancel()
    this.state.held = false
    this.state.apply(false)
  }

  render(open) {
    this.element.toggleAttribute("data-expanded", open)
    this.tips()
  }

  tips() {
    const off = !this.state.tips
    this.element.toggleAttribute("data-tips-off", off)
    const tip = document.getElementById("tooltip")
    if (off && tip) tip.hidden = true
  }
}
