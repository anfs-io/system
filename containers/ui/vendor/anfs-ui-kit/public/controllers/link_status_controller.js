import { Controller } from "../vendor/stimulus.js"
import { APP_MODES, HIDE_DELAY, corner, linkText } from "../link_status.js"

// A link's address in a pill at the window's foot while a pointer is on it or the keyboard's focus
// is (anfs-ch4yp): the installed app (APP_MODES) has no status bubble of its own; in a tab Chrome's
// shows, so this does nothing there. On <body> (Views::Layout), one listener per event for the
// whole page (Turbo's swaps included), no work per link. Not for touch; not for "#" or javascript:.
// Hidden after HIDE_DELAY on leaving or blur, at once on a scroll or a visit; it moves to the
// bottom-right while the pointer is near it at the bottom-left, as Chrome's does.
export default class extends Controller {
  connect() {
    // One pill: a restored snapshot (Turbo's cache) may bring an old one
    for (const old of document.querySelectorAll("#link-status")) old.remove()
    this.app = window.matchMedia(APP_MODES)
    this.on = {
      pointerover: (event) => this.over(event),
      pointerout: (event) => this.out(event),
      pointermove: (event) => this.move(event),
      focusin: (event) => this.focus(event),
      focusout: () => this.later(),
      keydown: (event) => event.key === "Escape" && this.hide(),
    }
    for (const [name, handler] of Object.entries(this.on)) document.addEventListener(name, handler, true)
    this.now = () => this.hide()
    window.addEventListener("scroll", this.now, true)
    for (const name of ["turbo:before-visit", "turbo:before-render", "turbo:before-frame-render"]) {
      document.addEventListener(name, this.now)
    }
  }

  disconnect() {
    for (const [name, handler] of Object.entries(this.on)) document.removeEventListener(name, handler, true)
    window.removeEventListener("scroll", this.now, true)
    for (const name of ["turbo:before-visit", "turbo:before-render", "turbo:before-frame-render"]) {
      document.removeEventListener(name, this.now)
    }
    clearTimeout(this.timer)
    this.pill?.remove()
  }

  over(event) {
    if (event.pointerType === "touch") return
    const link = event.target.closest?.("a[href]")
    if (link) this.show(link, { x: event.clientX, y: event.clientY })
  }

  out(event) {
    if (!this.link) return
    if (this.link.contains(event.relatedTarget)) return
    this.later()
  }

  move(event) {
    if (!this.link || event.pointerType === "touch") return
    if (!this.link.isConnected) return this.hide()
    this.pointer = { x: event.clientX, y: event.clientY }
    this.place()
  }

  focus(event) {
    const link = event.target.closest?.("a[href]")
    if (!link || !link.matches(":focus-visible")) return
    this.pointer = null
    this.show(link)
  }

  show(link, pointer = this.pointer) {
    if (!this.app.matches) return
    const text = linkText(link.getAttribute("href"), document.baseURI)
    if (!text) return this.hide()
    clearTimeout(this.timer)
    this.link = link
    this.pointer = pointer
    const pill = this.pill ?? this.build()
    pill.textContent = text
    this.place()
    pill.classList.add("shown")
  }

  place() {
    const pill = this.pill
    if (!pill || !this.link) return
    pill.dataset.side = corner(this.pointer, { width: pill.offsetWidth, height: pill.offsetHeight },
      { width: innerWidth, height: innerHeight })
  }

  later() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.hide(), HIDE_DELAY)
  }

  hide() {
    clearTimeout(this.timer)
    this.link = null
    this.pill?.classList.remove("shown")
  }

  build() {
    this.pill = Object.assign(document.createElement("div"), { id: "link-status", className: "link-status" })
    this.pill.setAttribute("aria-hidden", "true")
    this.pill.dataset.turboTemporary = "" // left out of Turbo's snapshot
    this.pill.dataset.side = "left"
    this.element.append(this.pill)
    return this.pill
  }
}
