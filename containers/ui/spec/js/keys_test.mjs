// public/keys.js under node: what a keydown is called, and how ? shows it.
import { test } from "node:test"
import assert from "node:assert/strict"
import { keyLabel, keyName } from "../../public/keys.js"

const ev = (key, code, mods = {}) => ({ key, code, metaKey: false, ctrlKey: false, shiftKey: false, ...mods })

test("plain keys, lower case", () => {
  assert.equal(keyName(ev("J", "KeyJ", { shiftKey: true })), "j")
  assert.equal(keyName(ev("s", "KeyS")), "s")
  assert.equal(keyName(ev("Enter", "Enter")), "enter")
  assert.equal(keyName(ev("/", "Slash")), "/")
  assert.equal(keyName(ev("?", "Slash", { shiftKey: true })), "?")
})

test("⌘ or Ctrl is mod; shift only with it; . by its place", () => {
  assert.equal(keyName(ev("k", "KeyK", { metaKey: true })), "mod+k")
  assert.equal(keyName(ev("k", "KeyK", { ctrlKey: true })), "mod+k")
  assert.equal(keyName(ev(".", "Period", { metaKey: true })), "mod+.")
  assert.equal(keyName(ev(">", "Period", { metaKey: true, shiftKey: true })), "mod+shift+.")
})

test("labels", () => {
  assert.equal(keyLabel("mod+shift+."), "⌘⇧.")
  assert.equal(keyLabel("mod+k", false), "Ctrl+K")
  assert.equal(keyLabel("s"), "S")
})
