import { Controller } from "../vendor/stimulus.js"
import { refetch, countText } from "../filter.js"

// A kind page's filter. The server filters and pages the list (anfs-i1rk: Views::Panel with
// Anfs::Pager): ?q= words, ?all=1 for the absent too, ?page= and ?per=. Typing hides at once the rows
// of this page that do not contain every word (a row's text plus its data-tokens: source:x status:y
// category:z), then, after a pause, fetches the page again with the words, from page 1 (a Turbo
// visit that replaces the address: a morph, the field and the scroll kept). Show all does the same
// with all=1. A grouped table's groups (accordion controllers on its tbodies) show while something
// in them matches, opened (forced) while a filter is typed. The absent rows (data-absent: not
// created, not installed, available) are hidden until Show all, or a status: word asks for them;
// when every row is absent they show. The count and Show all are the server's (the panel's data-*)
// once the page shows the words typed.
export default class extends Controller {
  static targets = ["input", "row", "count", "group", "all"]
  static values = { delay: { type: Number, default: 300 } }

  connect() {
    this.all = new URL(location.href).searchParams.get("all") === "1"
    this.apply()
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  // The event stream replaces the whole table, so rows arrive again unfiltered.
  rowTargetConnected() {
    if (this.pending) return
    this.pending = requestAnimationFrame(() => {
      this.pending = null
      this.apply()
    })
  }

  toggleAll() {
    this.all = !this.all
    this.apply()
  }

  // What the server rendered: the panel's counts and the filter it applied
  get server() {
    return this.element.querySelector("section.panel[data-total]")?.dataset
  }

  apply() {
    const words = this.inputTarget.value.toLowerCase().split(/\s+/).filter(Boolean)
    const absent = this.rowTargets.filter((row) => row.dataset.absent).length
    const hideAbsent = !this.all && !words.some((word) => word.startsWith("status:")) &&
      absent < this.rowTargets.length
    let shown = 0
    for (const row of this.rowTargets) {
      const text = `${row.textContent} ${row.dataset.tokens}`.toLowerCase()
      row.hidden = (hideAbsent && row.dataset.absent) || !words.every((word) => text.includes(word))
      if (!row.hidden) shown++
    }
    for (const group of this.groupTargets) {
      const matched = Array.from(group.rows).some((row) => row.dataset.filterTarget === "row" && !row.hidden)
      group.hidden = (words.length > 0 || hideAbsent) && !matched
      group.setAttribute("data-accordion-forced-value", String(words.length > 0 && matched))
    }
    const server = this.server
    const next = server ? refetch(location.href, this.inputTarget.value, this.all, server) : null
    if (server && !next) {
      this.show(Number(server.shown), Number(server.total), Number(server.absent), Number(server.matched))
    } else {
      this.show(shown, this.rowTargets.length, absent, this.rowTargets.length)
    }
    this.remember()
    if (next) this.fetch(next)
  }

  show(shown, total, absent, matched) {
    this.countTarget.textContent = countText(shown, total)
    if (this.hasAllTarget) {
      this.allTarget.classList.toggle("hidden", absent === 0 || absent === matched)
      this.allTarget.setAttribute("aria-pressed", String(this.all))
      this.allTarget.textContent = this.all ? "Hide the absent" : `Show all ${matched}`
    }
  }

  // Keep the filter in the address bar so a reload or a shared link keeps it.
  remember() {
    const url = new URL(location.href)
    const query = this.inputTarget.value.trim()
    query ? url.searchParams.set("q", query) : url.searchParams.delete("q")
    this.all ? url.searchParams.set("all", "1") : url.searchParams.delete("all")
    history.replaceState(history.state, "", url)
  }

  // The page again with the filter, after a pause in the typing
  fetch(href) {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      if (window.Turbo) window.Turbo.visit(href, { action: "replace" })
      else location.replace(href)
    }, this.delayValue)
  }
}
