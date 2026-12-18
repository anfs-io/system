// The layout's per-browser choices (anfs-wcnh2): a flag on <html> (data-<name>, which the Tailwind
// variants rail-on, filters-closed, sheet-open read) kept in localStorage, so the next page and the
// next visit have it (public/theme.js puts the kept ones back before the paint). The controllers
// (rail, filter-sidebar) call these; spec/js/prefs_test.mjs tests them under node.

// The icon rail (a trial): "on" or nothing
export const RAIL = { key: "anfs.rail", attr: "rail", on: "on" }
// A filter sidebar on a desktop (Views::FilterSidebar: Activity's, Work's items): "closed" or
// nothing, one choice for every page that has one (anfs-oyg9s; core/ui 0.18 kept Activity's as
// anfs.events-filters, which theme.js reads once)
export const FILTERS = { key: "anfs.filters", attr: "filters", on: "closed" }

// Whether a choice is on: its flag on the element
export function isOn(root, pref) {
  return root.dataset[pref.attr] === pref.on
}

// Sets a choice on the element and keeps it (storage: localStorage, or null where it is denied)
export function set(root, storage, pref, on) {
  if (on) root.dataset[pref.attr] = pref.on
  else delete root.dataset[pref.attr]
  try {
    if (on) storage?.setItem(pref.key, pref.on)
    else storage?.removeItem(pref.key)
  } catch {
    // private mode: this page only
  }
  return on
}

export function toggle(root, storage, pref) {
  return set(root, storage, pref, !isOn(root, pref))
}

// A date field's value (YYYY-MM-DD) as an ISO 8601 time in the viewer's zone: the start of that
// day, or its last millisecond (ending), with the zone's offset that day. Anything else as it is.
// offset: minutes east of UTC that day (the browser's, by default).
export function zonedDate(value, { ending = false, offset } = {}) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value ?? "")
  if (!m) return value
  const minutes = offset ?? -new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])).getTimezoneOffset()
  const sign = minutes < 0 ? "-" : "+"
  const abs = Math.abs(minutes)
  const zone = `${sign}${String(Math.floor(abs / 60)).padStart(2, "0")}:${String(abs % 60).padStart(2, "0")}`
  return `${value}T${ending ? "23:59:59.999" : "00:00:00"}${zone}`
}

// Whether a list's entry matches what is typed in its search: every word in its text
export function matches(text, query) {
  const words = (query ?? "").toLowerCase().split(/\s+/).filter(Boolean)
  const haystack = (text ?? "").toLowerCase()
  return words.every((word) => haystack.includes(word))
}
