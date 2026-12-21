// The link's address at the window's foot (the link-status controller, anfs-ch4yp): what Chrome's
// status bubble shows in a tab, for the installed app, which has none. The decisions apart from
// the page; test/js/link_status_test.mjs tests them under node.

// Running as an installed app (a tab has Chrome's own bubble: two would show)
export const APP_MODES = "(display-mode: standalone), (display-mode: minimal-ui), (display-mode: window-controls-overlay)"

// How long the pill stays after the pointer or the focus leaves (Chrome's is about as short)
export const HIDE_DELAY = 300

// How close (px) the pointer comes to the pill at the bottom-left before it moves to the right
export const NEAR = 24

const decode = (text) => {
  try {
    return decodeURIComponent(text)
  } catch {
    return decodeURI(text.replace(/%(?![0-9a-f]{2})/gi, "%25"))
  }
}

// The text for a link's href (the attribute as written) on a page at base: this origin's path,
// query and fragment; another origin's whole address; decoded, so it reads. null for nothing to
// show: no href, "#" alone, a javascript: one, or one that does not parse.
export function linkText(href, base) {
  if (href == null) return null
  const raw = href.trim()
  if (raw === "#" || /^javascript:/i.test(raw.replace(/[\s\u0000-\u001f]/g, ""))) return null
  let url
  try {
    url = new URL(raw, base)
  } catch {
    return null
  }
  if (url.protocol === "javascript:") return null
  const here = new URL(base)
  if (url.origin === here.origin && url.origin !== "null") return decode(url.pathname + url.search + url.hash)
  return decode(url.href)
}

// Which corner the pill takes: the bottom-left, unless the pointer is on or near where it is
// there (pill: its size; viewport: the window's), as Chrome's moves out from under the pointer.
export function corner(pointer, pill, viewport, { margin = 0, near = NEAR } = {}) {
  if (!pointer) return "left"
  const right = margin + pill.width + near
  const top = viewport.height - margin - pill.height - near
  return pointer.x <= right && pointer.y >= top ? "right" : "left"
}
