// The rail's open and closed (views/rail.rb, anfs-nqwgb 1): the rail controller feeds it the
// pointer and the focus, and it says when to open the menu or close it. spec/js/rail_test.mjs tests
// it under node with its own clock.
//
// The pointer opens it after OPEN_DELAY (passing over it does not flash it) and leaving closes it
// after CLOSE_GRACE (a slip off its edge does not); the keyboard's focus opens it at once and
// taking the focus out closes it at once. Esc closes it and keeps it closed (held) until the
// pointer or the focus leaves it: the icons' tooltips are what the narrow rail has then.
export const OPEN_DELAY = 150
export const CLOSE_GRACE = 300

export class RailState {
  // set(open): opens or closes the menu; timers: { setTimeout, clearTimeout }
  constructor(set, timers = globalThis) {
    this.set = set
    this.timers = timers
    this.open = false
    this.held = false
    this.timer = null
    this.pending = null // the state the timer will put it in
  }

  // The pointer came in: open after the delay (unless held, or open already)
  enter() {
    if (this.pending === false) this.cancel()
    if (this.held || this.open || this.pending === true) return
    this.later(OPEN_DELAY, true)
  }

  // The pointer left: close after the grace, unless the keyboard's focus is in it (keyboard)
  leave({ keyboard = false } = {}) {
    this.cancel()
    this.held = false
    if (this.open && !keyboard) this.later(CLOSE_GRACE, false)
  }

  // The focus came in: open at once (unless held)
  focus() {
    if (this.held) return
    this.cancel()
    this.apply(true)
  }

  // The focus went out of it: close at once, unless the pointer is over it (hovered)
  blur({ hovered = false } = {}) {
    this.held = false
    if (hovered) return
    this.cancel()
    this.apply(false)
  }

  // Esc: closed and held; true when it was open (or opening), so the key was the rail's
  escape() {
    const was = this.open || this.pending === true
    this.cancel()
    this.held = true
    this.apply(false)
    return was
  }

  // Whether the icons' tooltips may show: closed and not about to open
  get tips() {
    return !this.open && this.pending !== true
  }

  later(ms, open) {
    this.pending = open
    this.timer = this.timers.setTimeout(() => {
      this.timer = null
      this.pending = null
      this.apply(open)
    }, ms)
  }

  cancel() {
    if (this.timer !== null) this.timers.clearTimeout(this.timer)
    this.timer = null
    this.pending = null
  }

  apply(open) {
    if (open === this.open) return
    this.open = open
    this.set(open)
  }
}
