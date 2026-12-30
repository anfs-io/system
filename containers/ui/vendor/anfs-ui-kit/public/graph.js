// The item graph's and the peek's pure parts (Views::GraphMap, Views::Peek; elk Q5, Q7): what the
// graph and peek controllers compute, and what test/js/graph_test.mjs tests under node.

// A card's path: the card, its ancestors and its descendants (data-up, data-down: ids, spaces
// between), each way walked by the server alone, so a sibling is never in it
export function pathOf(dataset) {
  const ids = [dataset.id, ...words(dataset.up), ...words(dataset.down)]
  return new Set(ids.filter(Boolean))
}

// Whether an edge is on the path: both its ends are
export function lit(path, from, to) {
  return path.has(from) && path.has(to)
}

// The address with one parameter set to a value (?at=<id>, ?item=<id>), or taken away (null), the
// rest kept as it was, in its order
export function withParam(href, name, value) {
  const url = new URL(href)
  if (value === null || value === undefined || value === "") url.searchParams.delete(name)
  else url.searchParams.set(name, value)
  return url.pathname + (url.search === "?" ? "" : url.search) + url.hash
}

// Whether a click on a link should open the peek rather than follow it: a plain primary click,
// with no key held that asks for a tab, a window or a download
export function peeks(event) {
  return event.button === 0 && !event.metaKey && !event.ctrlKey && !event.shiftKey && !event.altKey
    && !event.defaultPrevented
}

function words(text) {
  return (text ?? "").split(/\s+/).filter(Boolean)
}
