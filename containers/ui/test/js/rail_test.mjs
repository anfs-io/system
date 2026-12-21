import { test } from "node:test"
import assert from "node:assert/strict"
import { CLOSE_GRACE, OPEN_DELAY, RailState } from "../../public/rail.js"

// A clock of its own: timers run when the test moves it on
function clock() {
  let now = 0
  let id = 0
  const due = new Map()
  return {
    setTimeout(fn, ms) { due.set(++id, { at: now + ms, fn }); return id },
    clearTimeout(timer) { due.delete(timer) },
    tick(ms) {
      now += ms
      for (const [timer, { at, fn }] of [...due].sort((a, b) => a[1].at - b[1].at)) {
        if (at <= now) { due.delete(timer); fn() }
      }
    }
  }
}

function rail() {
  const timers = clock()
  const seen = []
  const state = new RailState((open) => seen.push(open), timers)
  return { state, timers, seen }
}

test("the pointer opens it after the delay, not at once; passing over it opens nothing", () => {
  const { state, timers, seen } = rail()
  state.enter()
  assert.equal(state.tips, false) // about to open: no tooltip flashes first
  timers.tick(OPEN_DELAY - 1)
  assert.deepEqual(seen, [])
  timers.tick(1)
  assert.deepEqual(seen, [true])

  const pass = rail()
  pass.state.enter()
  pass.timers.tick(OPEN_DELAY / 2)
  pass.state.leave()
  pass.timers.tick(1000)
  assert.deepEqual(pass.seen, [])
  assert.equal(pass.state.tips, true)
})

test("leaving closes it after the grace; coming back within it keeps it open", () => {
  const { state, timers, seen } = rail()
  state.enter()
  timers.tick(OPEN_DELAY)
  state.leave()
  timers.tick(CLOSE_GRACE - 1)
  state.enter()
  timers.tick(1000)
  assert.deepEqual(seen, [true])
  state.leave()
  timers.tick(CLOSE_GRACE)
  assert.deepEqual(seen, [true, false])
})

test("the keyboard's focus opens it at once; taking it out closes it at once, unless the pointer is over it", () => {
  const { state, seen } = rail()
  state.focus()
  assert.deepEqual(seen, [true])
  state.blur({ hovered: true })
  assert.deepEqual(seen, [true])
  state.blur()
  assert.deepEqual(seen, [true, false])
})

test("leaving with the keyboard's focus inside keeps it open", () => {
  const { state, timers, seen } = rail()
  state.focus()
  state.leave({ keyboard: true })
  timers.tick(1000)
  assert.deepEqual(seen, [true])
})

test("Esc closes it and holds it closed, tooltips on, until the pointer or the focus leaves", () => {
  const { state, timers, seen } = rail()
  state.focus()
  assert.equal(state.escape(), true)
  assert.deepEqual(seen, [true, false])
  assert.equal(state.tips, true)
  state.focus() // Tab to the next icon
  state.enter()
  timers.tick(1000)
  assert.deepEqual(seen, [true, false])
  assert.equal(state.escape(), false) // closed already: the key is the page's
  state.leave()
  state.enter()
  timers.tick(OPEN_DELAY)
  assert.deepEqual(seen, [true, false, true])
})

test("Esc while it is about to open stops it", () => {
  const { state, timers, seen } = rail()
  state.enter()
  assert.equal(state.escape(), true)
  timers.tick(1000)
  assert.deepEqual(seen, [])
})
