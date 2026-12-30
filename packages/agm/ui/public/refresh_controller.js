import { Controller } from "/vendor/stimulus.js"

// A Turbo frame read again every `every` seconds while the page is in view: a space's agents, a
// session's screen. On the frame itself, or on a scroll box holding it (its frame target); with
// `bottom`, the box stays at its end while you are reading there. Not while you type in it, nor
// while a dialog is open (the page's busy moments).
export default class extends Controller {
  static targets = ["frame"]
  static values = { every: { type: Number, default: 5 }, bottom: Boolean }

  connect() {
    this.timer = setInterval(() => this.tick(), Math.max(1, this.everyValue) * 1000)
    this.loaded = () => this.settle()
    this.element.addEventListener("turbo:frame-load", this.loaded)
  }

  disconnect() {
    clearInterval(this.timer)
    this.element.removeEventListener("turbo:frame-load", this.loaded)
  }

  get frame() { return this.hasFrameTarget ? this.frameTarget : this.element }

  tick() {
    const frame = this.frame
    if (document.hidden || !frame.src || frame.hasAttribute("busy")) return
    if (document.querySelector("dialog[open]") && !this.element.closest("dialog")) return
    const active = document.activeElement
    if (active && frame.contains(active) && active.matches("input, textarea, select")) return
    this.atEnd = this.bottomValue && this.element.scrollTop + this.element.clientHeight >= this.element.scrollHeight - 16
    frame.reload()
  }

  settle() {
    if (this.bottomValue && (this.atEnd === undefined || this.atEnd)) this.element.scrollTop = this.element.scrollHeight
  }
}
