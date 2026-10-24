import { Controller } from "../vendor/stimulus.js"
import { full, short } from "../local_time.js"

// <time datetime="<UTC ISO 8601>" data-controller="local-time">: its text and title in the
// browser's zone (public/local_time.js). Connects for every one written, the event stream's
// re-renders too. Sorting reads the cell's data-sort-value, never this text.
export default class extends Controller {
  connect() {
    const date = new Date(this.element.getAttribute("datetime"))
    if (Number.isNaN(date.getTime())) return
    this.element.textContent = short(date)
    this.element.title = full(date)
  }
}
