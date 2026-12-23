import { Controller } from "../vendor/stimulus.js"
import { COPIED, copiedLabel, copyText } from "../phone.js"

// A Copy button beside an address or a command (views/phone.rb): copies the source target's text,
// says Copied for a moment, then Copy again. Over plain http (no Clipboard API) it selects the
// text in a hidden field and copies that.
export default class extends Controller {
  static targets = ["source", "button"]

  async copy() {
    const text = this.sourceTarget.textContent.trim()
    const ok = await copyText(text, { clipboard: navigator.clipboard, fallback: (value) => this.fallback(value) })
    const button = this.buttonTarget
    const label = button.dataset.label ?? button.textContent
    button.dataset.label = label
    button.textContent = copiedLabel(ok)
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { button.textContent = label }, COPIED.ms)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  fallback(value) {
    const field = document.createElement("textarea")
    field.value = value
    field.setAttribute("readonly", "")
    field.className = "sr-only"
    document.body.append(field)
    field.select()
    try {
      return document.execCommand("copy")
    } catch {
      return false
    } finally {
      field.remove()
    }
  }
}
