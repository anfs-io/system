import { test } from "node:test"
import assert from "node:assert/strict"
import { normalize, refetch, countText } from "../../public/filter.js"

const href = "http://localhost:9292/packages?q=old&page=3&per=20"

test("words compare as the server splits them", () => {
  assert.equal(normalize("  Source:Stack   ruby "), "source:stack ruby")
})

test("nothing to fetch while the page shows this filter", () => {
  assert.equal(refetch(href, "OLD ", false, { query: "old" }), null)
  assert.equal(refetch(href, "", true, { query: "", all: "1" }), null)
})

test("new words fetch page 1 with them, per kept", () => {
  assert.equal(refetch(href, "ruby", false, { query: "old" }), "http://localhost:9292/packages?q=ruby&per=20")
})

test("cleared words and Show all", () => {
  assert.equal(refetch(href, " ", true, { query: "old" }), "http://localhost:9292/packages?per=20&all=1")
})

test("the count says shown of total when some are left out", () => {
  assert.equal(countText(3, 3), "3")
  assert.equal(countText(50, 83), "50 of 83")
})
