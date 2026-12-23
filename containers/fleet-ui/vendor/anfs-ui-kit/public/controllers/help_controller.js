import { Controller } from "../vendor/stimulus.js"
import { place } from "../place.js"

// A column's ? (Views::Sortable#help_button). The browser opens and closes its popover
// (popovertarget: a click outside or Esc closes it, focus comes back to the button); this puts it
// under the button, in the viewport, once it is open. Without it the popover opens centred.
export default class extends Controller {
  place() {
    // The click's default action (opening the popover) runs after this handler.
    requestAnimationFrame(() => {
      const popover = this.element.popoverTargetElement
      if (!popover?.matches(":popover-open")) return
      const { top, left } = place(this.element.getBoundingClientRect(),
        { width: popover.offsetWidth, height: popover.offsetHeight }, { width: innerWidth, height: innerHeight })
      Object.assign(popover.style, { inset: "auto", margin: "0", top: `${top}px`, left: `${left}px` })
    })
  }
}
