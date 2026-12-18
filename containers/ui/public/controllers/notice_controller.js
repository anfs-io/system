import { Controller } from "../vendor/stimulus.js"
import { dismissCookie, dismissedIds, shownId } from "../notice.js"

// Home's notice (views/notice.rb): of the notices rendered in order, shows the first this browser
// has not dismissed in its session; its × dismisses it (the cookie) and shows the next. Runs again
// whenever the event stream renders Home anew.
export default class extends Controller {
  static targets = ["item"]
  static values = { cookie: String }

  connect() {
    this.show()
  }

  dismiss(event) {
    const item = event.target.closest("[data-notice-id]")
    if (!item) return
    document.cookie = dismissCookie(document.cookie, this.cookieValue, item.dataset.noticeId)
    this.show()
  }

  show() {
    const shown = shownId(this.itemTargets.map((item) => item.dataset.noticeId), dismissedIds(document.cookie, this.cookieValue))
    for (const item of this.itemTargets) item.hidden = item.dataset.noticeId !== shown
    this.element.hidden = shown === null
  }
}
