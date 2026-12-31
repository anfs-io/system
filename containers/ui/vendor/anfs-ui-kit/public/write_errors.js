// A write that failed says so where the person acted (anfs-iwhln): every Turbo form submission whose
// answer is not a success and that Turbo itself does not draw (no HTML: the toolkit's refusals and
// a write's error are plain text, roda.rb's refuse and write_failed) gets a message beside its
// form, in its dialog when it is in one: the answer's own words, else the status's. A page out of
// date (its session or CSRF token from before: the anfs-reload header, or an empty 403) says so
// with a Reload. A form that is sent again clears its message first.

export const STALE = "This page is out of date: reload and try again."
export const UNREACHABLE = "The ui did not answer: check that it is running, then try again."
// The longest answer shown as it is (a longer one is cut)
export const MAX = 300

// What to say for an answer: { status, reload (the anfs-reload header), type (its content type),
// text (its body) }, or none at all (the request never reached the ui). Null when Turbo draws the
// answer itself (an HTML body: a form drawn again with its errors).
export function failure(answer) {
  if (!answer || !answer.status) return { message: UNREACHABLE, reload: false }
  const type = (answer.type || "").toLowerCase()
  const text = (answer.text || "").trim()
  if (text && /html/.test(type)) return null
  const said = type.startsWith("text/plain") ? cut(text) : type.includes("json") ? cut(jsonError(text)) : ""
  if (answer.reload) return { message: said || STALE, reload: true }
  if (said) return { message: said, reload: false }
  if (answer.status === 403) return { message: STALE, reload: true }
  if (answer.status >= 500) return { message: `Something went wrong in the ui (${answer.status}). Try again; its log says more.`, reload: false }
  return { message: `This could not be done (the ui answered ${answer.status}).`, reload: false }
}

function cut(text) {
  return text.length > MAX ? `${text.slice(0, MAX - 1)}…` : text
}

function jsonError(text) {
  try {
    const value = JSON.parse(text)
    return typeof value?.error === "string" ? value.error : ""
  } catch {
    return ""
  }
}

// The answer of a Turbo submit-end's detail, as failure takes it
export async function answerOf(detail) {
  const response = detail?.fetchResponse
  if (!response) return null
  let text = ""
  try {
    text = await response.responseText
  } catch {
    // no body to read
  }
  const headers = response.response?.headers
  return {
    status: response.statusCode,
    reload: headers?.get("anfs-reload") === "1",
    type: headers?.get("content-type") || "",
    text,
  }
}

// The message's element for a form (made once, before the form: in its dialog when it is in one)
function slotFor(form, doc) {
  const id = form.dataset.writeError
  const found = id && doc.getElementById(id)
  if (found) return found
  const slot = doc.createElement("div")
  slot.id = `write-error-${Math.random().toString(36).slice(2, 10)}`
  slot.className = "write-error"
  slot.setAttribute("role", "alert")
  slot.dataset.writeErrorSlot = ""
  form.dataset.writeError = slot.id
  form.before(slot)
  return slot
}

export function show(form, said, { doc = document, win = window } = {}) {
  const slot = slotFor(form, doc)
  slot.replaceChildren()
  const text = doc.createElement("p")
  text.className = "write-error-text"
  text.textContent = said.message
  slot.append(text)
  if (said.reload) {
    const button = doc.createElement("button")
    button.type = "button"
    button.className = "write-error-reload"
    button.textContent = "Reload"
    button.addEventListener("click", () => win.location.reload())
    slot.append(button)
  }
  slot.hidden = false
  return slot
}

export function clear(form, { doc = document } = {}) {
  const id = form?.dataset?.writeError
  const slot = id && doc.getElementById(id)
  if (!slot) return
  slot.replaceChildren()
  slot.hidden = true
}

// Listens on the document: a form sent clears its message, a failed answer shows one
export function install(doc = document, win = window) {
  doc.addEventListener("turbo:submit-start", (event) => clear(event.target, { doc }))
  doc.addEventListener("turbo:submit-end", async (event) => {
    const form = event.target
    if (event.detail?.success || !(form instanceof win.HTMLFormElement)) return
    const said = failure(await answerOf(event.detail))
    if (said) show(form, said, { doc, win })
  })
}
