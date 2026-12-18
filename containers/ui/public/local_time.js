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

// The day in words (Activity's events, anfs-wcnh2): "Today at 14:15", "Yesterday at 09:02", else
// the date ("16 Dec at 14:15", with the year when it is not this one), in the viewer's zone.
export function dayStyle(date, { now = new Date(), locale, timeZone } = {}) {
  const at = new Intl.DateTimeFormat(locale, { hour: "2-digit", minute: "2-digit", timeZone }).format(date)
  const today = day(now, timeZone)
  const yesterday = day(new Date(now.getTime() - 86_400_000), timeZone)
  const that = day(date, timeZone)
  if (that === today) return `Today at ${at}`
  if (that === yesterday) return `Yesterday at ${at}`
  const year = that.slice(0, 4) !== today.slice(0, 4) ? { year: "numeric" } : {}
  const shown = new Intl.DateTimeFormat(locale, { ...year, month: "short", day: "numeric", timeZone }).format(date)
  return `${shown} at ${at}`
}
