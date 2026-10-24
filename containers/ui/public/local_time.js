// A time in the browser's own zone: the server runs in UTC and the viewer is often on another
// machine. The local-time controller's arithmetic, apart from the page; spec/js/local_time_test.mjs
// tests it under node. locale and timeZone default to the browser's.

const day = (date, timeZone) =>
  new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit" }).format(date)

// Compact, as the server's text: the time alone today, else the date and the time (and the year
// when it is not this one).
export function short(date, { now = new Date(), locale, timeZone } = {}) {
  const time = { hour: "2-digit", minute: "2-digit" }
  if (day(date, timeZone) === day(now, timeZone)) {
    return new Intl.DateTimeFormat(locale, { ...time, second: "2-digit", timeZone }).format(date)
  }
  const year = date.getUTCFullYear() !== now.getUTCFullYear() ? { year: "numeric" } : {}
  return new Intl.DateTimeFormat(locale, { ...year, month: "short", day: "numeric", ...time, timeZone }).format(date)
}

// The tooltip: the full date and time, with the zone's name and offset.
export function full(date, { locale, timeZone } = {}) {
  const zone = timeZone ?? new Intl.DateTimeFormat().resolvedOptions().timeZone
  const text = new Intl.DateTimeFormat(locale, { dateStyle: "full", timeStyle: "long", timeZone: zone }).format(date)
  return `${text} (${zone})`
}
