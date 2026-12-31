// The recorder (stencil, anfs-60csf): loaded only while this browser's consent is on (the layout's
// <meta name="anfs-recording" content="on">), it records this tab with rrweb (vendor/rrweb, a
// global) and posts its events in batches to the ui's own endpoint, never anywhere else. Every
// input's text is masked; a [data-sensitive] element, the CSRF token and hidden inputs are left
// out. A tab is one recording (its id in sessionStorage, kept across a full load); each page it
// opens is a full snapshot (Turbo's visits keep the document). Recordings' own pages, and a frame,
// are never recorded. A refused batch (consent withdrawn elsewhere, the ui restarted: its token
// changed) stops it.

const meta = document.querySelector('meta[name="anfs-recording"]')
const BASE = meta?.dataset.url || "/admin/recordings"
const KEY = "anfs-recording-id"
const BLOCK = '[data-sensitive], meta[name="csrf-token"], meta[name="csp-nonce"], input[type="hidden"]'
const FLUSH_MS = 5000
const FLUSH_EVENTS = 300
// fetch's keepalive (a page closing) carries at most 64 KiB
const KEEPALIVE_MAX = 60000

let stopRecording = null
let buffer = []
let timer = null
let snapshotHref = null
let refused = false

function recordingId() {
  let id = sessionStorage.getItem(KEY)
  if (!/^[0-9a-f]{16}$/.test(id || "")) {
    const bytes = crypto.getRandomValues(new Uint8Array(8))
    id = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("")
    sessionStorage.setItem(KEY, id)
  }
  return id
}

function excluded() {
  return window.top !== window || location.pathname.startsWith(BASE)
}

function token() {
  return document.querySelector('meta[name="csrf-token"]')?.content || ""
}

function flush({ closing = false } = {}) {
  // a page with no token (a 404's text): kept until the next page that has one
  const csrf = token()
  if (buffer.length === 0 || refused || !csrf) return
  const body = JSON.stringify(buffer)
  buffer = []
  fetch(`${BASE}/${recordingId()}/events`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-CSRF-Token": csrf },
    body,
    credentials: "same-origin",
    keepalive: closing && body.length < KEEPALIVE_MAX
  }).then((response) => {
    if (response.status === 403 || response.status === 404) stop({ refuse: true })
  }).catch(() => {})
}

function emit(event) {
  buffer.push(event)
  // a full snapshot is the largest: sent on its own, at once
  if (event.type === 2 || buffer.length >= FLUSH_EVENTS) flush()
}

function start() {
  if (stopRecording || refused || excluded() || !window.rrweb) return
  stopRecording = window.rrweb.record({
    emit,
    maskAllInputs: true,
    blockSelector: BLOCK,
    // the page's stylesheets by their address (versioned, this ui's own), not their text in every
    // snapshot: a tenth of the file, and of the snapshot's time
    inlineStylesheet: false,
    slimDOMOptions: "all",
    recordCanvas: false,
    collectFonts: false,
    inlineImages: false,
    sampling: { mousemove: 50, scroll: 150, input: "last" }
  })
  snapshotHref = location.href
  timer = setInterval(flush, FLUSH_MS)
}

function stop({ refuse = false } = {}) {
  if (refuse) { refused = true; buffer = [] }
  if (!stopRecording) return
  stopRecording()
  stopRecording = null
  clearInterval(timer)
  flush()
}

// Each page a Turbo visit opens: a full snapshot (its address and viewport, rrweb's Meta) when the
// address changed; a page's own refresh (its updates, morphed) is its mutations
function visited() {
  if (excluded()) return stop()
  if (!stopRecording) return start()
  if (location.href === snapshotHref) return
  snapshotHref = location.href
  window.rrweb.record.takeFullSnapshot(true)
}

// rrweb is a classic script beside this module: deferred (a full load), or added by Turbo after it
function whenRrweb(callback, tries = 100) {
  if (window.rrweb) return callback()
  if (tries > 0) setTimeout(() => whenRrweb(callback, tries - 1), 50)
}

if (meta?.content === "on") {
  document.addEventListener("turbo:load", () => whenRrweb(visited))
  if (document.readyState === "complete") whenRrweb(visited)
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "hidden") flush({ closing: true })
  })
  window.addEventListener("pagehide", () => flush({ closing: true }))
}
