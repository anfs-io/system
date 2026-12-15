import { Controller } from "../vendor/stimulus.js"
import { keyLabel, keyName } from "../keys.js"

// The keyboard layer every page has (on <body>, Views::Layout). J/K (and the arrows) move the
// selection through the page's rows (data-keys-row, the visible ones), Enter opens the selected
// one (its data-href, else its first link), / focuses the page's filter (data-keys-filter, or the
// first search field), ? opens the list of keys (Views::KeysHelp, with this page's own), Esc
// leaves a field or closes what is open, else goes to data-keys-back on the page.
//
// A page's own keys are elements with data-key="<name>" (keys.js: "s", "mod+k", "mod+shift+.")
// and data-key-label: the key clicks the one inside the selected row first, else the page's.
// The selection is announced as a "keys:select" event on the row (bubbling), for a plugin's
// controllers to act on; the row has aria-selected="true".
export default class extends Controller {
  static targets = ["help", "list"]

  connect() {
    this.onKey = this.key.bind(this)
    window.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    window.removeEventListener("keydown", this.onKey)
  }

  key(event) {
    if (event.defaultPrevented || event.isComposing) return
    const name = keyName(event)
    // In a field only Esc (leave it) and the ⌘/Ctrl keys a page binds count
    if (this.typing(event.target)) {
      if (name === "escape") event.target.blur()
      else if (name.startsWith("mod+") && this.bound(name)) event.preventDefault()
      return
    }
    const handled = this.common(name) || this.bound(name)
    if (handled) event.preventDefault()
  }

  typing(target) {
    return target instanceof HTMLElement &&
      (target.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(target.tagName))
  }

  common(name) {
    switch (name) {
      case "j": case "arrowdown": return this.move(1)
      case "k": case "arrowup": return this.move(-1)
      case "enter": return this.open()
      case "/": return this.filter()
      case "?": return this.help()
      case "escape": return this.escape()
      default: return false
    }
  }

  // The data-key element for name: in the selected row first, then anywhere on the page
  bound(name) {
    const selector = `[data-key="${CSS.escape(name)}"]`
    const el = this.selected?.querySelector(selector) ?? document.querySelector(`main ${selector}`)
    if (!el) return false
    if (el.matches("input, textarea, select")) el.focus()
    else el.click()
    return true
  }

  get rows() {
    return Array.from(document.querySelectorAll("main [data-keys-row]")).filter((row) => row.offsetParent !== null)
  }

  get selected() {
    const row = document.querySelector('main [data-keys-row][aria-selected="true"]')
    return row && row.offsetParent !== null ? row : null
  }

  move(step) {
    const rows = this.rows
    if (rows.length === 0) return false
    const index = rows.indexOf(this.selected)
    const next = rows[index === -1 ? (step > 0 ? 0 : rows.length - 1) : Math.min(rows.length - 1, Math.max(0, index + step))]
    this.select(next)
    return true
  }

  select(row) {
    for (const other of document.querySelectorAll('main [data-keys-row][aria-selected="true"]')) {
      other.removeAttribute("aria-selected")
    }
    row.setAttribute("aria-selected", "true")
    row.scrollIntoView({ block: "nearest" })
    row.dispatchEvent(new CustomEvent("keys:select", { bubbles: true, detail: { row } }))
  }

  open() {
    const row = this.selected
    if (!row) return false
    const href = row.dataset.href ?? row.querySelector("a[href]")?.getAttribute("href")
    if (!href) return false
    window.Turbo ? window.Turbo.visit(href) : (location.href = href)
    return true
  }

  filter() {
    // data-keys-filter first, wherever it is: a page may have other search fields (a menu's)
    const input = document.querySelector("main [data-keys-filter]") ?? document.querySelector("main input[type=search]")
    if (!input) return false
    input.focus()
    input.select?.()
    return true
  }

  // The page's keys after the common ones, each once, from its data-key elements
  help() {
    if (!this.hasHelpTarget) return false
    if (this.helpTarget.matches(":popover-open")) {
      this.helpTarget.hidePopover()
      return true
    }
    for (const el of this.listTarget.querySelectorAll("[data-page-key]")) el.remove()
    const mac = /Mac|iPhone|iPad/.test(navigator.platform)
    const seen = new Set()
    for (const el of document.querySelectorAll("main [data-key][data-key-label]")) {
      const name = el.dataset.key
      if (seen.has(name)) continue
      seen.add(name)
      const dt = document.createElement("dt")
      const kbd = document.createElement("kbd")
      kbd.textContent = keyLabel(name, mac)
      dt.append(kbd)
      const dd = document.createElement("dd")
      dd.textContent = el.dataset.keyLabel
      dt.dataset.pageKey = dd.dataset.pageKey = ""
      this.listTarget.append(dt, dd)
    }
    this.helpTarget.showPopover()
    return true
  }

  escape() {
    const open = document.querySelector(":popover-open")
    if (open) {
      open.hidePopover()
      return true
    }
    const back = document.querySelector("main [data-keys-back]")?.dataset.keysBack
    if (!back) return false
    window.Turbo ? window.Turbo.visit(back) : (location.href = back)
    return true
  }
}
