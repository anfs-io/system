import { Controller } from "../vendor/stimulus.js"
import { RAIL, isOn, toggle } from "../prefs.js"

// The top bar's switch for the icon rail (anfs-wcnh2, a trial): the areas as icons down the left,
// on or off in this browser (public/prefs.js), the button pressed while it is on.
export default class extends Controller {
  connect() {
    this.show()
  }

  toggle() {
    toggle(document.documentElement, this.storage(), RAIL)
    this.show()
  }

  show() {
    this.element.setAttribute("aria-pressed", String(isOn(document.documentElement, RAIL)))
  }

  storage() {
    try {
      return window.localStorage
    } catch {
      return null
    }
  }
}
