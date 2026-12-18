// public/prefs.js under node's own runner: node --test spec/js (sort_spec.rb runs it when node is on PATH).
import { test } from "node:test"
import assert from "node:assert/strict"
import { FILTERS, RAIL, isOn, matches, set, toggle, zonedDate } from "../../public/prefs.js"

const storage = () => {
  const map = new Map()
  return { map, getItem: (k) => map.get(k) ?? null, setItem: (k, v) => map.set(k, v), removeItem: (k) => map.delete(k) }
}

test("a choice is a flag on <html> and kept in storage, off removing both", () => {
  const root = { dataset: {} }
  const store = storage()
  assert.equal(toggle(root, store, RAIL), true)
  assert.equal(root.dataset.rail, "on")
  assert.equal(store.map.get("anfs.rail"), "on")
  assert.equal(isOn(root, RAIL), true)
  assert.equal(toggle(root, store, RAIL), false)
  assert.equal(root.dataset.rail, undefined)
  assert.equal(store.map.has("anfs.rail"), false)
  set(root, store, FILTERS, true)
  assert.equal(root.dataset.eventsFilters, "closed")
  assert.equal(store.map.get("anfs.events-filters"), "closed")
})

test("storage refused or missing: the page has the choice still", () => {
  const root = { dataset: {} }
  const refusing = { setItem() { throw new Error("denied") }, removeItem() { throw new Error("denied") } }
  assert.equal(set(root, refusing, RAIL, true), true)
  assert.equal(root.dataset.rail, "on")
  set(root, null, RAIL, false)
  assert.equal(root.dataset.rail, undefined)
})

test("a date field's value as the start or the end of that day in the viewer's zone", () => {
  assert.equal(zonedDate("2026-12-01", { offset: 480 }), "2026-12-01T00:00:00+08:00")
  assert.equal(zonedDate("2026-12-10", { ending: true, offset: 480 }), "2026-12-10T23:59:59.999+08:00")
  assert.equal(zonedDate("2026-12-10", { offset: -210 }), "2026-12-10T00:00:00-03:30")
  assert.equal(zonedDate("2026-12-10", { offset: 0 }), "2026-12-10T00:00:00+00:00")
  assert.equal(zonedDate("2026-12-10T08:00:00Z"), "2026-12-10T08:00:00Z")
  assert.match(zonedDate("2026-12-10"), /^2026-12-10T00:00:00[+-]\d{2}:\d{2}$/)
})

test("a list's search: every word, any case", () => {
  assert.equal(matches("package.failed", "PACK fail"), true)
  assert.equal(matches("package.failed", "pack died"), false)
  assert.equal(matches("anything", "  "), true)
})
