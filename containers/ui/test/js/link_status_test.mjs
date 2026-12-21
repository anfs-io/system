import { test } from "node:test"
import assert from "node:assert/strict"
import { corner, linkText } from "../../public/link_status.js"

const base = "https://box.tail.ts.net/events?severity=error"

test("this origin's links: the path and the query, decoded", () => {
  assert.equal(linkText("/items/anfs-ch4yp", base), "/items/anfs-ch4yp")
  assert.equal(linkText("/events?q=a%20b&type=package.installed", base), "/events?q=a b&type=package.installed")
  assert.equal(linkText("/docs/caf%C3%A9.md", base), "/docs/café.md")
  assert.equal(linkText("https://box.tail.ts.net/system#nats", base), "/system#nats")
  assert.equal(linkText("?page=2", base), "/events?page=2")
  assert.equal(linkText("", base), "/events?severity=error")
})

test("another origin's links: the whole address, decoded", () => {
  assert.equal(linkText("https://github.com/anfs-io/system/tree/main/docs", base),
    "https://github.com/anfs-io/system/tree/main/docs")
  assert.equal(linkText("https://example.com/a%20b?x=%E2%9C%93", base), "https://example.com/a b?x=✓")
  assert.equal(linkText("http://box.tail.ts.net/", base), "http://box.tail.ts.net/")
  assert.equal(linkText("mailto:ops@example.com", base), "mailto:ops@example.com")
})

test("a stray percent sign does not lose the address", () => {
  assert.equal(linkText("/search?q=100%25%20off%", base), "/search?q=100% off%")
})

test("nothing for #, javascript: and no href", () => {
  assert.equal(linkText("#", base), null)
  assert.equal(linkText(" # ", base), null)
  assert.equal(linkText("javascript:void(0)", base), null)
  assert.equal(linkText(" JavaScript:alert(1)", base), null)
  assert.equal(linkText("java\tscript:alert(1)", base), null)
  assert.equal(linkText(null, base), null)
  assert.equal(linkText("http://[bad", base), null)
})

test("bottom-left, unless the pointer is on or near it there", () => {
  const pill = { width: 200, height: 24 }
  const viewport = { width: 1440, height: 900 }
  assert.equal(corner(null, pill, viewport), "left")
  assert.equal(corner({ x: 700, y: 890 }, pill, viewport), "left")
  assert.equal(corner({ x: 100, y: 400 }, pill, viewport), "left")
  assert.equal(corner({ x: 100, y: 890 }, pill, viewport), "right")
  assert.equal(corner({ x: 220, y: 860 }, pill, viewport), "right")
  assert.equal(corner({ x: 230, y: 860 }, pill, viewport), "left")
  assert.equal(corner({ x: 220, y: 840 }, pill, viewport), "left")
})
