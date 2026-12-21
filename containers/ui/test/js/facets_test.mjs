// Activity's filter bar's arithmetic (public/facets.js), under node: node --test test/js
import { test } from "node:test"
import assert from "node:assert/strict"
import { blankNames, closingOnRender, focusSelector, keepTyped } from "../../public/facets.js"

test("blank fields are left out of the URL, filled ones kept", () => {
  assert.deepEqual(blankNames([["q", ""], ["state", "ready"], ["group", " "]]), ["q", "group"])
  assert.deepEqual(blankNames([["q", "rpc"], ["state", "ready"], ["state", "draft"]]), [])
})

test("a name with any value is kept", () => {
  assert.deepEqual(blankNames([["tags", ""], ["tags", "toolkit"]]), [])
})

test("the focus goes back to the choice that changed, or the search", () => {
  assert.equal(focusSelector({ type: "checkbox", name: "state", value: "ready" }), 'input[name="state"][value="ready"]')
  assert.equal(focusSelector({ type: "search", name: "q", value: "x" }), 'input[name="q"]')
  assert.equal(focusSelector({ type: "checkbox", name: "tags", value: 'a"b' }), 'input[name="tags"][value="a\\"b"]')
  assert.equal(focusSelector(null), null)
})

// anfs-2zvbq: typing in the sidebar's search keeps the field; the phone's sheet stays open
test("a frame's reload morphs around the sidebar's search while it has the focus", () => {
  const field = { matches: (selector) => selector === ".filter-sidebar input[name=q]" }
  const frame = { contains: (node) => node === field }
  const calls = []
  const morph = (current, next, options) => calls.push([current, next, options])
  const detail = {}
  assert.equal(keepTyped(detail, frame, field, morph), true)
  detail.render("old", "new")
  const [[current, next, { callbacks }]] = calls
  assert.deepEqual([current, next], ["old", "new"])
  assert.equal(callbacks.beforeNodeMorphed(field), false)
  assert.equal(callbacks.beforeNodeMorphed({}), true)
})

test("a reload replaces the frame when the focus is elsewhere", () => {
  const other = { matches: () => false }
  const field = { matches: () => true }
  const detail = {}
  assert.equal(keepTyped(detail, { contains: () => true }, other, () => {}), false)
  assert.equal(keepTyped(detail, { contains: () => false }, field, () => {}), false)
  assert.equal(keepTyped(detail, { contains: () => true }, null, () => {}), false)
  assert.equal(detail.render, undefined)
})

test("the sheet closes when a page's body goes in, not on a promoted frame's visit or a morph", () => {
  let closed = 0
  const close = () => closed++
  const detail = { render: (a, b) => `${a}>${b}`, renderMethod: "replace" }
  closingOnRender(detail, close)
  assert.equal(closed, 0) // a visit that renders nothing never calls it
  assert.equal(detail.render("old", "new"), "old>new")
  assert.equal(closed, 1)
  const morph = { render: () => {}, renderMethod: "morph" }
  const before = morph.render
  closingOnRender(morph, close)
  assert.equal(morph.render, before)
})
