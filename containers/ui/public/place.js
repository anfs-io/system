// Where a popover or a tooltip goes beside the element it belongs to, apart from the page: the
// help and tip controllers' arithmetic, and what spec/js/place_test.mjs tests under node.
//
// anchor: the element's rect ({top, bottom, left}; beside also right); size: the popover's
// {width, height}; viewport: {width, height}. place: below the anchor, its left edges aligned,
// kept MARGIN inside the viewport; above instead when it does not fit below and there is more room
// above. beside: to its right, centred on it (a rail icon's tooltip, anfs-pl69r).
export const GAP = 6
export const MARGIN = 8

export function place(anchor, size, viewport) {
  const below = viewport.height - anchor.bottom - GAP - MARGIN
  const above = anchor.top - GAP - MARGIN
  const top = size.height > below && above > below
    ? Math.max(MARGIN, anchor.top - GAP - size.height)
    : anchor.bottom + GAP
  const left = Math.min(Math.max(MARGIN, anchor.left), Math.max(MARGIN, viewport.width - size.width - MARGIN))
  return { top: Math.round(top), left: Math.round(left) }
}

// To the anchor's right, GAP from it, centred on it and kept MARGIN inside the viewport; to its
// left instead when it does not fit on the right and there is more room on the left.
export function beside(anchor, size, viewport) {
  const right = viewport.width - anchor.right - GAP - MARGIN
  const leftRoom = anchor.left - GAP - MARGIN
  const left = size.width > right && leftRoom > right
    ? Math.max(MARGIN, anchor.left - GAP - size.width)
    : anchor.right + GAP
  const middle = (anchor.top + anchor.bottom) / 2 - size.height / 2
  const top = Math.min(Math.max(MARGIN, middle), Math.max(MARGIN, viewport.height - size.height - MARGIN))
  return { top: Math.round(top), left: Math.round(left) }
}
