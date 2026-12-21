// public/local_time.js under node's own runner: node --test test/js (sort_test.rb runs it; the dev image has node).
import { test } from "node:test"
import assert from "node:assert/strict"
import { full, short } from "../../public/local_time.js"

const now = new Date("2026-10-24T21:30:00Z")
const opts = (timeZone) => ({ now, locale: "en-GB", timeZone })

test("the time alone today, in the viewer's zone", () => {
  assert.equal(short(new Date("2026-10-24T21:12:04Z"), opts("UTC")), "21:12:04")
  assert.equal(short(new Date("2026-10-24T08:01:02Z"), opts("Europe/Madrid")), "10:01:02")
})

test("the date and time on another day, the zone deciding which day it is", () => {
  // 21:12 UTC is already the 25th in Tokyo, and now (21:30 UTC) too: today there
  assert.equal(short(new Date("2026-10-24T21:12:04Z"), opts("Asia/Tokyo")), "06:12:04")
  // 23:00 UTC on the 23rd is still the 23rd in New York, today is the 24th there
  assert.equal(short(new Date("2026-10-23T23:00:00Z"), opts("America/New_York")), "23 Oct, 19:00")
  assert.equal(short(new Date("2025-12-31T12:00:00Z"), opts("UTC")), "31 Dec 2025, 12:00")
})

test("the tooltip in full, with the zone", () => {
  const text = full(new Date("2026-10-24T08:01:02Z"), { locale: "en-GB", timeZone: "Europe/Madrid" })
  assert.match(text, /24 October 2026/)
  assert.match(text, /10:01:02/)
  assert.match(text, /\(Europe\/Madrid\)$/)
})

test("the day in words: today, yesterday, else the date, in the viewer's zone", async () => {
  const { dayStyle } = await import("../../public/local_time.js")
  assert.equal(dayStyle(new Date("2026-10-24T14:15:00Z"), opts("UTC")), "Today at 14:15")
  assert.equal(dayStyle(new Date("2026-10-23T09:02:00Z"), opts("UTC")), "Yesterday at 09:02")
  assert.equal(dayStyle(new Date("2026-10-16T14:15:00Z"), opts("UTC")), "16 Oct at 14:15")
  assert.equal(dayStyle(new Date("2025-10-16T14:15:00Z"), opts("UTC")), "16 Oct 2025 at 14:15")
  // 23:00 UTC on the 23rd is already the 24th, today, in Tokyo
  assert.equal(dayStyle(new Date("2026-10-23T23:00:00Z"), opts("Asia/Tokyo")), "Yesterday at 08:00")
})
