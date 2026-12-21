import { test } from "node:test"
import assert from "node:assert/strict"
import { diagramOptions, diagramTheme, failureNote } from "../../public/diagram.js"

const classes = (...names) => ({ contains: (name) => names.includes(name) })

test("the theme is the page's: .dark or .light on <html>, else the system's", () => {
  assert.equal(diagramTheme({ classes: classes("dark"), prefersDark: false }), "dark")
  assert.equal(diagramTheme({ classes: classes("light"), prefersDark: true }), "default")
  assert.equal(diagramTheme({ classes: classes(), prefersDark: true }), "dark")
  assert.equal(diagramTheme({ classes: classes(), prefersDark: false }), "default")
})

test("mermaid draws strictly, only when asked, in the theme", () => {
  assert.deepEqual(diagramOptions("dark"), { startOnLoad: false, securityLevel: "strict", theme: "dark" })
})

test("a diagram that does not draw says why, in a line", () => {
  assert.equal(failureNote(new Error("Error at line 2, column 8: Expected a node id\n2 |  A -->\n  ^")),
    "Diagram not drawn: Error at line 2, column 8: Expected a node id")
  assert.equal(failureNote(new Error("")), "Diagram not drawn")
  assert.equal(failureNote(new Error("x".repeat(300))).length, "Diagram not drawn: ".length + 160)
})
