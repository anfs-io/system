import { Controller } from "../vendor/stimulus.js"
import { peekLink, peeks, withParam } from "../graph.js"

// The peek (Views::Peek; elk Q7): a click on a link marked data-peek="<id>" opens its record in the
// dialog (the frame's src the link's href) instead of leaving the page, and the page's ?item=<id>
// opens it when the page loads. Esc (the dialog's own cancel), x and a click on the veil close it:
// the focus goes back to its opener and ?item= leaves the address. Before Turbo keeps the page for
// Back, the peek closes, so a restored page never shows it open. A peek's link is never prefetched
// (graph.js's peekLink).
export default class extends Controller {
  static targets = ["frame", "expand"]
  static values = { href: String, param: { type: String, default: "item" }, open: String }

  connect() {
    this.onClick = (event) => this.click(event)
    this.onCache = () => this.element.open && this.element.close()
    this.onPrefetch = (event) => peekLink(event.target) && event.preventDefault()
    document.addEventListener("click", this.onClick)
    document.addEventListener("turbo:before-prefetch", this.onPrefetch)
    document.addEventListener("turbo:before-cache", this.onCache)
    if (this.openValue) this.show(this.openValue, this.hrefFor(this.openValue), null)
  }

  disconnect() {
    document.removeEventListener("click", this.onClick)
    document.removeEventListener("turbo:before-prefetch", this.onPrefetch)
    document.removeEventListener("turbo:before-cache", this.onCache)
  }

  click(event) {
    const link = event.target.closest?.("a[data-peek]")
    if (!link || !peeks(event) || this.element.contains(link)) return
    event.preventDefault()
    this.show(link.dataset.peek, link.getAttribute("href"), link)
  }

  hrefFor(id) {
    return this.hrefValue.replace("__ID__", encodeURIComponent(id))
  }

  show(id, href, opener) {
    this.opener = opener ?? (document.activeElement === document.body ? null : document.activeElement)
    this.expandTarget.href = href
    if (this.frameTarget.getAttribute("src") !== href) this.frameTarget.src = href
    if (!this.element.open) this.element.showModal()
    history.replaceState(history.state, "", withParam(location.href, this.paramValue, id))
  }

  close() {
    this.element.close()
  }

  // A click on the veil: the dialog itself is the target (its content is not)
  veil(event) {
    if (event.target === this.element) this.close()
  }

  closed() {
    history.replaceState(history.state, "", withParam(location.href, this.paramValue, null))
    this.frameTarget.removeAttribute("src")
    const loading = Object.assign(document.createElement("p"), { className: "peek-loading muted text-sm" })
    loading.textContent = "Loading…"
    this.frameTarget.replaceChildren(loading)
    const opener = this.opener
    this.opener = null
    if (opener?.isConnected) opener.focus({ preventScroll: true })
  }
}
