import { Controller } from "../vendor/stimulus.js"
import { dismiss, dismissed } from "../phone.js"

// A hint closed for good in this browser (Home's "Open on your phone"): its × keeps that in
// localStorage under the key value, and the hint is removed whenever it is rendered again.
export default class extends Controller {
  static values = { key: String }

  connect() {
    if (dismissed(this.storage(), this.keyValue)) this.element.remove()
  }

  dismiss() {
    dismiss(this.storage(), this.keyValue)
    this.element.remove()
  }

  storage() {
    try {
      return window.localStorage
    } catch {
      return null
    }
  }
}
