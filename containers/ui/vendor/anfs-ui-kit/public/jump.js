// Search or jump to's pure parts (Views::Jump, its controller): which key opens it, the next row,
// the search's address

// ⌘K (Ctrl+K elsewhere): opens it, anywhere, even from a field
export function opensJump(event) {
  return (event.metaKey || event.ctrlKey) && !event.altKey && !event.shiftKey && event.key?.toLowerCase() === "k"
}

// The row after (step 1) or before (-1) index among count, wrapping; none chosen (-1) starts at an end
export function nextRow(index, count, step) {
  if (count === 0) return -1
  if (index < 0) return step > 0 ? 0 : count - 1
  return (index + step + count) % count
}

// The search page's address for the words (the page's own query kept apart)
export function searchHref(path, words) {
  const url = new URL(path, "http://x")
  url.searchParams.set("q", words)
  return url.pathname + url.search
}
