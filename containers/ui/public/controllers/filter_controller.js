import { Controller } from "../vendor/stimulus.js"

// Hides table rows that do not contain every word typed. The words are
// matched against a row's text plus its data-tokens (source:x status:y category:z).
// A grouped table's groups (accordion controllers on its tbodies) show while
// something in them matches, opened (forced) while a filter is typed, and hide when nothing does.
// The absent rows (data-absent: not created, not installed, available) are hidden too until Show
// all (?all=1 in the address), or a status: word asks for them; when every row is absent they show.
export default class extends Controller {
  static targets = ["input", "row", "count", "group", "all"]

  connect() {
    this.all = new URL(location.href).searchParams.get("all") === "1"
    this.apply()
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
    const total = this.rowTargets.length
    this.countTarget.textContent = shown < total ? `${shown} of ${total}` : `${shown}`
    if (this.hasAllTarget) {
      this.allTarget.classList.toggle("hidden", absent === 0 || absent === total)
      this.allTarget.setAttribute("aria-pressed", String(this.all))
      this.allTarget.textContent = this.all ? "Hide the absent" : `Show all ${total}`
    }
    this.remember()
  }

  // Keep the filter in the address bar so a reload or a shared link keeps it.
  remember() {
    const url = new URL(location.href)
    const query = this.inputTarget.value.trim()
    query ? url.searchParams.set("q", query) : url.searchParams.delete("q")
    this.all ? url.searchParams.set("all", "1") : url.searchParams.delete("all")
    history.replaceState(history.state, "", url)
  }
}
