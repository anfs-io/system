// Core's Settings (anfs-x3638): a switch's form is sent the moment it is turned (Turbo's
// requestSubmit: a POST with the page's CSRF token), its Save button being for a page without
// script. The command runs as the ui's job; the page is drawn again when it ends, with the row's
// error under it when it failed (the tool's message, or "Run this in a terminal: ..."). A request
// the ui refused (403: a viewer who may not act; another session's token) or could not send says
// so here at once, and the switch goes back.
import { application } from "/app.js"

const { Controller } = await import("/vendor/stimulus.js")

export function refusal(status) {
  if (status === 403) return "Not saved: only this computer changes these settings (or reload the page)"
  if (status) return `Not saved: the dashboard answered ${status}`
  return "Not saved: the dashboard did not answer"
}

application.register("settings--toggle", class extends Controller {
  save(event) {
    this.switch = event.target
    this.say("")
    this.row = this.element.querySelector("[id^=setting-]")
    this.row?.setAttribute("aria-busy", "true")
    this.element.requestSubmit()
  }

  ended(event) {
    this.row?.removeAttribute("aria-busy")
    if (event.detail.success) return
    const status = event.detail.fetchResponse?.response?.status
    this.say(refusal(status))
    if (this.switch) this.switch.checked = !this.switch.checked
  }

  say(text) {
    const line = this.element.querySelector("[data-settings-error]")
    if (line) line.textContent = text
  }
})

// Quiet hours open, its times being typed: a page drawn again (a command's end, an upgrade.* event)
// keeps it open and the times as typed (Turbo's morph would put back the server's closed row)
document.addEventListener("turbo:before-morph-attribute", (event) => {
  const { attributeName } = event.detail
  const open = event.target.closest?.("details.settings-window[open]")
  if (!open) return
  if ((event.target === open && attributeName === "open") || (event.target.matches("input") && attributeName === "value")) {
    event.preventDefault()
  }
})

// Quiet hours saved: the row closes, its value the new one once the command has ended
document.addEventListener("turbo:submit-end", (event) => {
  const open = event.target.closest?.("details.settings-window[open]")
  if (open && event.detail.success) open.open = false
})
