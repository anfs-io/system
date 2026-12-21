import { test } from "node:test"
import assert from "node:assert/strict"
import { copyText, copiedLabel, dismiss, dismissed } from "../../public/phone.js"

const memory = () => {
  const items = new Map()
  return { getItem: (k) => items.get(k) ?? null, setItem: (k, v) => items.set(k, String(v)) }
}

test("copies with the Clipboard API when there is one", async () => {
  const written = []
  const ok = await copyText("https://box.tail.ts.net/", { clipboard: { writeText: async (t) => written.push(t) } })
  assert.equal(ok, true)
  assert.deepEqual(written, ["https://box.tail.ts.net/"])
})

test("falls back when the Clipboard API is missing or refuses", async () => {
  const seen = []
  const fallback = (t) => { seen.push(t); return true }
  assert.equal(await copyText("a", { fallback }), true)
  const refusing = { writeText: async () => { throw new Error("NotAllowedError") } }
  assert.equal(await copyText("b", { clipboard: refusing, fallback }), true)
  assert.deepEqual(seen, ["a", "b"])
  assert.equal(await copyText("c", { clipboard: refusing }), false)
  assert.equal(await copyText("d", { fallback: () => false }), false)
})

test("the button says what happened", () => {
  assert.equal(copiedLabel(true), "Copied")
  assert.equal(copiedLabel(false), "Select and copy")
})

test("a hint closed stays closed; a storage that throws or is missing keeps it open", () => {
  const storage = memory()
  assert.equal(dismissed(storage, "k"), false)
  dismiss(storage, "k")
  assert.equal(dismissed(storage, "k"), true)
  assert.equal(dismissed(storage, "other"), false)
  const denied = { getItem: () => { throw new Error("SecurityError") }, setItem: () => { throw new Error("x") } }
  assert.equal(dismissed(denied, "k"), false)
  assert.doesNotThrow(() => dismiss(denied, "k"))
  assert.equal(dismissed(null, "k"), false)
  assert.doesNotThrow(() => dismiss(null, "k"))
})
