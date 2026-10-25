// Where a popover or a tooltip goes beside the element it belongs to, apart from the page: the
// help and tip controllers' arithmetic, and what spec/js/place_test.mjs tests under node.
//
// anchor: the element's rect ({top, bottom, left}); size: the popover's {width, height};
// viewport: {width, height}. Below the anchor, its left edges aligned, kept MARGIN inside the
// viewport; above instead when it does not fit below and there is more room above.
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
