// A filter bar's arithmetic (controllers/facets_controller.js; stack/chorus's filters.js is the same),
// what spec/js/facets_test.mjs tests under node.

// The names a GET form should not send: those whose every value is blank (an empty search), so the
// address bar keeps only what filters. entries: [[name, value]] (a FormData's).
export function blankNames(entries) {
  const blank = new Map()
  for (const [name, value] of entries) {
    const empty = typeof value === "string" && value.trim() === ""
    blank.set(name, (blank.get(name) ?? true) && empty)
  }
  return [...blank].filter(([, empty]) => empty).map(([name]) => name)
}

// The control to give the focus back to after the frame is replaced: a CSS selector for the
// control that changed (a choice by name and value, the search by name).
export function focusSelector(control) {
  if (!control?.name) return null
  const name = `[name="${cssString(control.name)}"]`
  return control.type === "checkbox" ? `input${name}[value="${cssString(control.value)}"]` : `input${name}`
}

function cssString(text) {
  return String(text).replace(/["\\]/g, "\\$&")
}

// A frame's reload while the sidebar's search is typed in (anfs-2zvbq): its new content morphed in
// (morph: Turbo's morphChildren) with the field left as it is, so it keeps its value, caret and focus
// (a phone's keyboard). detail: turbo:before-frame-render's; frame: its target; field: the focused
// element. Whether it took over the render.
export function keepTyped(detail, frame, field, morph) {
  if (!field?.matches?.(".filter-sidebar input[name=q]") || !frame?.contains?.(field)) return false
  detail.render = (current, next) => morph(current, next, { callbacks: { beforeNodeMorphed: (node) => node !== field } })
  return true
}

// The phone's filter sheet closed (close) as a real page's body goes in (anfs-2zvbq): a form that advances the address bar promotes its
// frame's reload to a visit that renders nothing but still sends turbo:before-render; only a real
// render calls its render. A morph (the event stream's refresh) keeps the page. detail: the event's.
export function closingOnRender(detail, close) {
  const { render, renderMethod } = detail
  if (renderMethod === "morph" || !render) return
  detail.render = (...args) => {
    close()
    return render(...args)
  }
}
