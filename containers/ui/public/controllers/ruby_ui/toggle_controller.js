// ruby_ui 1.6.0's (MIT, rubyui.com) lib/ruby_ui/toggle/toggle_controller.js as published, its import pointed at the
// ui's vendored Stimulus (no import map).
import { Controller } from "../../vendor/stimulus.js"

// Connects to data-controller="ruby-ui--toggle"
// Sits on a wrapper element; the visible <button> and optional hidden <input>
// are descendants so Stimulus can target them.
export default class extends Controller {
  static targets = ["button", "input"]
  static values = {
    pressed: Boolean,
    value: String,
    unpressedValue: String
  }

  toggle(event) {
    if (this.buttonTarget.disabled) return
    this.pressedValue = !this.pressedValue
  }

  pressedValueChanged(current, previous) {
    if (this.hasButtonTarget) {
      this.buttonTarget.setAttribute("aria-pressed", current ? "true" : "false")
      this.buttonTarget.dataset.state = current ? "on" : "off"
    }

    if (this.hasInputTarget) {
      this.inputTarget.value = current ? this.valueValue : this.unpressedValueValue
    }

    if (previous !== undefined) {
      this.dispatch("change", { detail: { pressed: current }, bubbles: true })
    }
  }
}
