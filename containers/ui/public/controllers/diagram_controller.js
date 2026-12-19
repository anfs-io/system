import { Controller } from "../vendor/stimulus.js"
import { diagramOptions, diagramTheme, failureNote } from "../diagram.js"

// A ```mermaid block (Views::Markdown's .diagram, anfs-zc5w2): draws its source as an SVG with the
// vendored mermaid, imported on the first diagram's connect (a page without one never loads it),
// and again when the theme changes (.dark/.light on <html>, or the system's). Under the ui's CSP
// (no inline styles but by nonce): mermaid 13 writes no <style>, its SVG's one style attribute (its
// size and colours as custom properties) is taken off before the SVG joins the page and set again
// through CSSOM, which the CSP allows. A source that does not draw stays, under a short note.
// One import for the page; one that failed (the ui restarting under it) is tried again on the next draw
let loading
const mermaid = () =>
  (loading ??= import("../vendor/mermaid.js").then((module) => module.default, (error) => {
    loading = undefined
    throw error
  }))
let drawn = 0
const MIN_WIDTH = 560
const dark = window.matchMedia("(prefers-color-scheme: dark)")

export default class extends Controller {
  connect() {
    this.source = this.element.querySelector("pre code")?.textContent ?? ""
    this.redraw = () => this.draw()
    this.watch = new MutationObserver(this.redraw)
    this.watch.observe(document.documentElement, { attributes: true, attributeFilter: ["class"] })
    dark.addEventListener("change", this.redraw)
    // Turbo's snapshot is a copy: the SVG's CSSOM style would be an inline style attribute there
    this.uncache = () => this.reset()
    document.addEventListener("turbo:before-cache", this.uncache)
    this.draw()
  }

  disconnect() {
    this.watch.disconnect()
    dark.removeEventListener("change", this.redraw)
    document.removeEventListener("turbo:before-cache", this.uncache)
  }

  async draw() {
    const theme = diagramTheme({ classes: document.documentElement.classList, prefersDark: dark.matches })
    if (theme === this.theme || !this.source.trim()) return
    this.theme = theme
    const turn = (this.turn = (this.turn ?? 0) + 1)
    try {
      const lib = await mermaid()
      lib.initialize(diagramOptions(theme))
      const { svg } = await lib.render(`diagram-${++drawn}`, this.source)
      if (turn === this.turn && this.element.isConnected) this.show(svg)
    } catch (error) {
      if (turn !== this.turn) return
      this.theme = undefined // drawn again on the next connect or theme change
      this.fail(error)
    }
  }

  show(markup) {
    const parsed = new DOMParser().parseFromString(markup, "image/svg+xml")
    const svg = parsed.documentElement
    if (svg.nodeName !== "svg" || parsed.querySelector("parsererror")) throw new Error("not an SVG")
    const style = svg.getAttribute("style")
    svg.removeAttribute("style")
    const node = document.importNode(svg, true)
    this.box().replaceChildren(node)
    if (style) node.style.cssText = style
    // Scaled to the box, but never below a readable width (a wide one scrolls in its box on a phone)
    const width = node.viewBox?.baseVal?.width
    if (width) node.style.minWidth = `${Math.round(Math.min(width, MIN_WIDTH))}px`
    this.note()?.remove()
    this.element.dataset.state = "drawn"
  }

  fail(error) {
    this.box(false)?.remove()
    const note = this.note() ?? document.createElement("p")
    note.className = "diagram-error"
    note.textContent = failureNote(error)
    this.element.prepend(note)
    this.element.dataset.state = "failed"
  }

  // As the server sent it: the source, nothing drawn (the next connect draws again)
  reset() {
    this.box(false)?.remove()
    this.note()?.remove()
    delete this.element.dataset.state
    this.theme = undefined
  }

  box(make = true) {
    let box = this.element.querySelector(":scope > .diagram-drawn")
    if (!box && make) {
      box = document.createElement("div")
      box.className = "diagram-drawn"
      this.element.prepend(box)
    }
    return box
  }

  note() {
    return this.element.querySelector(":scope > .diagram-error")
  }
}
