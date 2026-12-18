import { test } from "node:test"
import assert from "node:assert/strict"
import { beside, place, GAP, MARGIN } from "../../public/place.js"

const viewport = { width: 1000, height: 800 }
const size = { width: 300, height: 200 }

test("below the anchor, left edges aligned", () => {
  assert.deepEqual(place({ top: 100, bottom: 120, left: 400 }, size, viewport), { top: 120 + GAP, left: 400 })
})

test("kept inside the viewport on the right and the left", () => {
  assert.equal(place({ top: 100, bottom: 120, left: 900 }, size, viewport).left, 1000 - 300 - MARGIN)
  assert.equal(place({ top: 100, bottom: 120, left: -20 }, size, viewport).left, MARGIN)
})

test("above when it does not fit below and there is more room above", () => {
  assert.equal(place({ top: 700, bottom: 720, left: 10 }, size, viewport).top, 700 - GAP - 200)
})

test("below when neither fits but below has more room; never above the top margin", () => {
  assert.equal(place({ top: 100, bottom: 120, left: 10 }, { width: 100, height: 900 }, viewport).top, 120 + GAP)
  assert.equal(place({ top: 150, bottom: 700, left: 10 }, { width: 100, height: 400 }, viewport).top, MARGIN)
})

test("a popover wider than the viewport starts at the margin", () => {
  assert.equal(place({ top: 0, bottom: 10, left: 50 }, { width: 2000, height: 10 }, viewport).left, MARGIN)
})

test("beside: to the right, centred on the anchor", () => {
  const anchor = { top: 100, bottom: 140, left: 8, right: 48 }
  assert.deepEqual(beside(anchor, { width: 80, height: 20 }, viewport), { top: 110, left: 48 + GAP })
})

test("beside: kept inside the viewport top and bottom; to the left when the right has no room", () => {
  assert.equal(beside({ top: 0, bottom: 10, left: 8, right: 48 }, { width: 80, height: 40 }, viewport).top, MARGIN)
  assert.equal(beside({ top: 780, bottom: 800, left: 8, right: 48 }, { width: 80, height: 40 }, viewport).top,
    800 - 40 - MARGIN)
  assert.equal(beside({ top: 100, bottom: 140, left: 900, right: 940 }, { width: 80, height: 20 }, viewport).left,
    900 - GAP - 80)
})
