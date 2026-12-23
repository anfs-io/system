import { Controller } from "../vendor/stimulus.js"

// A search field's × (Views::SearchClear, anfs-2zvbq): shown while the field has words; a press
// empties it, keeps the focus in it (focused again in the press, so a phone's keyboard stays), and
// sends it an input event, so the field's own listeners (the filter sidebar's search, a kind's
// filter) act as on an emptied query.
export default class extends Controller {
  static targets = ["button"]

  connect() {
    this.toggle()
  }

  get field() {
    return this.element.querySelector("input[type=search]")
  }

  toggle() {
    if (this.hasButtonTarget) this.buttonTarget.hidden = !this.field?.value.trim()
  }

  // A desktop's press would take the focus from the field before the click
  hold(event) {
    event.preventDefault()
  }

  clear(event) {
    event.preventDefault()
    const field = this.field
    if (!field) return
    field.value = ""
    field.focus()
    field.dispatchEvent(new Event("input", { bubbles: true }))
  }
}
