import { Controller } from "../vendor/stimulus.js"
import { nextRow, opensJump, searchHref } from "../jump.js"

// Search or jump to (Views::Jump; elk Q12): ⌘K opens the dialog; what is typed fills its frame from
// the search page (the frame `jump`, after a pause); the page's own commands (main
// [data-jump-command]) are its first group while a row is selected. Arrows move through the rows,
// Enter opens the chosen one (none chosen: the search page), Esc and a click outside close it and
// the focus goes back. Before Turbo keeps the page for Back, it closes.
export default class extends Controller {
  static targets = ["input", "frame", "commands", "hint"]
  static values = { path: String }

  connect() {
    this.onKey = (event) => {
      if (!opensJump(event)) return
      event.preventDefault()
      this.open()
    }
    this.onCache = () => this.element.open && this.element.close()
    this.onOpen = () => this.open()
    // before the page's keys (keys_controller.js): ⌘K is this dialog's, never a page's own
    window.addEventListener("keydown", this.onKey, { capture: true })
    document.addEventListener("turbo:before-cache", this.onCache)
    document.addEventListener("jump:open", this.onOpen)
  }

  disconnect() {
    window.removeEventListener("keydown", this.onKey, { capture: true })
    document.removeEventListener("turbo:before-cache", this.onCache)
    document.removeEventListener("jump:open", this.onOpen)
    clearTimeout(this.timer)
  }

  open() {
    if (!this.element.open) {
      this.opener = document.activeElement
      this.commands()
      this.element.showModal()
    }
    this.index = -1
    this.inputTarget.select()
  }

  // The page's commands for its selected row, each a button that clicks the page's own
  commands() {
    const list = this.commandsTarget.querySelector("ul")
    list.replaceChildren()
    const selected = document.querySelector("main [data-keys-row][aria-selected='true']")
    const sources = selected ? [...document.querySelectorAll("main [data-jump-command]")].filter(el => !el.disabled) : []
    for (const source of sources) {
      const button = Object.assign(document.createElement("button"), { type: "button", className: "jump-row" })
      button.textContent = source.dataset.jumpCommand
      button.dataset.jumpRow = ""
      button.addEventListener("click", () => { this.element.close(); source.click() })
      const item = document.createElement("li")
      item.append(button)
      list.append(item)
    }
    this.commandsTarget.hidden = sources.length === 0
  }

  type() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.search(), 160)
  }

  search() {
    if (!this.hasFrameTarget) return
    const words = this.inputTarget.value.trim()
    this.index = -1
    if (!words) {
      this.frameTarget.removeAttribute("src")
      this.frameTarget.replaceChildren()
      return
    }
    this.frameTarget.src = searchHref(this.pathValue, words)
  }

  rows() {
    return [...this.element.querySelectorAll("[data-jump-row]")].filter(row => !row.closest("[hidden]"))
  }

  key(event) {
    // no search plugin, no form: Enter is the chosen row's here
    if (event.key === "Enter" && !event.target.form) return this.submit(event)
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key]
    if (!step) return
    event.preventDefault()
    const rows = this.rows()
    rows[this.index]?.removeAttribute("aria-selected")
    this.index = nextRow(this.index, rows.length, step)
    const row = rows[this.index]
    if (!row) return
    row.setAttribute("aria-selected", "true")
    row.scrollIntoView({ block: "nearest" })
  }

  // Enter: the chosen row; none chosen, the search page for the words (the form's own GET)
  submit(event) {
    const row = this.rows()[this.index]
    if (row) {
      event.preventDefault()
      row.click()
    } else if (!this.pathValue || !this.inputTarget.value.trim()) {
      event.preventDefault()
    }
  }

  veil(event) {
    if (event.target === this.element) this.element.close()
  }

  closed() {
    clearTimeout(this.timer)
    const opener = this.opener
    this.opener = null
    if (opener?.isConnected) opener.focus({ preventScroll: true })
  }
}
