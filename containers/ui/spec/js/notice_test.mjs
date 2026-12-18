import { test } from "node:test"
import assert from "node:assert/strict"
import { KEEP, dismissCookie, dismissedIds, shownId } from "../../public/notice.js"

const NAME = "anfs_ui_notices"

test("reads the dismissed ids from the cookies, ignoring others and anything malformed", () => {
  assert.deepEqual(dismissedIds("", NAME), [])
  assert.deepEqual(dismissedIds("theme=dark; anfs_ui_notices=bus-down-1a2b3c4d.items-x-0f0f0f0f; z=1", NAME),
    ["bus-down-1a2b3c4d", "items-x-0f0f0f0f"])
  assert.deepEqual(dismissedIds(`${NAME}=ok-1.<script>.Bad`, NAME), ["ok-1"])
})

test("a dismiss adds the id once, as a session cookie, keeping the last few", () => {
  const cookie = dismissCookie(`${NAME}=a-1`, NAME, "b-2")
  assert.equal(cookie, `${NAME}=a-1.b-2; path=/; samesite=strict`)
  assert.equal(dismissCookie(`${NAME}=a-1.b-2`, NAME, "a-1"), `${NAME}=b-2.a-1; path=/; samesite=strict`)
  const many = Array.from({ length: KEEP + 5 }, (_, i) => `n-${i}`).join(".")
  const kept = dismissedIds(dismissCookie(`${NAME}=${many}`, NAME, "new-1").split(";")[0], NAME)
  assert.equal(kept.length, KEEP)
  assert.equal(kept.at(-1), "new-1")
})

test("shows the first notice not dismissed, or none", () => {
  assert.equal(shownId(["a-1", "b-2", "c-3"], []), "a-1")
  assert.equal(shownId(["a-1", "b-2", "c-3"], ["a-1"]), "b-2")
  assert.equal(shownId(["a-1"], ["a-1"]), null)
})
