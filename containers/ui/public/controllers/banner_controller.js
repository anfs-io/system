import { Controller } from "../vendor/stimulus.js"
import { dismissCookie, dismissedIds, shownId } from "../banner.js"

// Home's banner (views/banner.rb): of the banners rendered in order, shows the first this browser
// has not dismissed in its session; its × dismisses it (the cookie) and shows the next. Runs again
// whenever the event stream renders Home anew.
export default class extends Controller {
  static targets = ["item"]
  static values = { cookie: String }

  connect() {
    this.show()
  }

  dismiss(event) {
    const item = event.target.closest("[data-banner-id]")
    if (!item) return
    document.cookie = dismissCookie(document.cookie, this.cookieValue, item.dataset.bannerId)
    this.show()
  }

  show() {
    const shown = shownId(this.itemTargets.map((item) => item.dataset.bannerId), dismissedIds(document.cookie, this.cookieValue))
    for (const item of this.itemTargets) item.hidden = item.dataset.bannerId !== shown
    this.element.hidden = shown === null
  }
}
