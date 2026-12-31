// Recordings' pages (stencil, anfs-60csf): a recording's replay and a page's heat map, both over
// rrweb's Replayer (vendor/rrweb, a global), which draws the recorded page in an iframe of its own
// at the recorded viewport, scaled here to the page's width. Loaded on Recordings' pages only.
import { application } from "/app.js"
import { Controller } from "/vendor/stimulus.js"

function whenRrweb() {
  return new Promise((resolve, reject) => {
    let tries = 100
    const look = () => {
      if (window.rrweb) return resolve(window.rrweb)
      if (--tries < 0) return reject(new Error("rrweb did not load"))
      setTimeout(look, 50)
    }
    look()
  })
}

async function fetchEvents(url) {
  const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
  if (!response.ok) throw new Error(`the events could not be read (${response.status})`)
  return inert(await response.json())
}

// The recorded page made inert before it is drawn: Turbo's elements are this page's custom
// elements too, so a replayed <turbo-stream-source> would open the page's own updates (an
// EventSource to its address) and a <turbo-frame src> would load one; the first becomes a
// <template>, the second loses its src
function inertNode(node) {
  if (!node || typeof node !== "object") return
  if (node.tagName === "turbo-stream-source") { node.tagName = "template"; node.attributes = {}; delete node.isCustom }
  if (node.tagName === "turbo-frame" && node.attributes) { delete node.attributes.src; delete node.attributes.loading }
  for (const child of node.childNodes || []) inertNode(child)
}

function inert(events) {
  for (const event of events) {
    if (event.type === 2) inertNode(event.data?.node)
    if (event.type === 3 && event.data?.source === 0) for (const add of event.data.adds || []) inertNode(add.node)
  }
  return events
}

// The Replayer's wrapper scaled to the stage's width; the stage as tall as the scaled viewport
function fit(stage, wrapper, width, height) {
  if (!wrapper || !width) return 1
  const scale = Math.min(1, stage.clientWidth / width)
  wrapper.style.transformOrigin = "0 0"
  wrapper.style.transform = `scale(${scale})`
  stage.style.height = `${Math.ceil(height * scale)}px`
  return scale
}

function viewport(events) {
  const meta = events.find((e) => e.type === 4)
  return { width: meta?.data?.width || 1280, height: meta?.data?.height || 800 }
}

function clock(ms) {
  const s = Math.max(0, Math.floor(ms / 1000))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`
}

class ReplayController extends Controller {
  static values = { url: String }
  static targets = ["stage", "status", "play", "scrub", "time"]

  async connect() {
    try {
      const [rrweb, events] = await Promise.all([whenRrweb(), fetchEvents(this.urlValue)])
      if (events.length < 2) return this.say("Nothing to replay yet: this recording has no page.")
      this.statusTarget.remove()
      this.size = viewport(events)
      this.replayer = new rrweb.Replayer(events, {
        root: this.stageTarget, skipInactive: true, showWarning: false, mouseTail: true
      })
      this.total = this.replayer.getMetaData().totalTime
      this.scrubTarget.max = String(this.total)
      this.replayer.on("resize", (size) => { this.size = size; this.refit() })
      this.replayer.on("finish", () => { this.playing = false; this.show() })
      this.resized = () => this.refit()
      window.addEventListener("resize", this.resized)
      this.replayer.pause(0)
      this.refit()
      this.show()
      this.ticker = setInterval(() => this.tick(), 200)
    } catch (error) {
      this.say(`The replay could not start: ${error.message || error}`)
    }
  }

  disconnect() {
    clearInterval(this.ticker)
    window.removeEventListener("resize", this.resized)
    this.replayer?.destroy?.()
  }

  refit() {
    fit(this.stageTarget, this.replayer?.wrapper, this.size.width, this.size.height)
  }

  toggle() {
    if (!this.replayer) return
    const at = this.replayer.getCurrentTime()
    if (this.playing) this.replayer.pause()
    else this.replayer.play(at >= this.total ? 0 : at)
    this.playing = !this.playing
    this.show()
  }

  seek() { this.go(Number(this.scrubTarget.value)) }

  jump({ params }) { this.go(Number(params.offset) || 0) }

  go(offset) {
    if (!this.replayer) return
    if (this.playing) this.replayer.play(offset)
    else this.replayer.pause(offset)
    this.tick()
  }

  speed(event) { this.replayer?.setConfig({ speed: Number(event.target.value) || 1 }) }

  tick() {
    if (!this.replayer) return
    const at = Math.min(this.replayer.getCurrentTime(), this.total)
    if (document.activeElement !== this.scrubTarget) this.scrubTarget.value = String(at)
    this.timeTarget.textContent = `${clock(at)} / ${clock(this.total)}`
  }

  show() { this.playTarget.textContent = this.playing ? "Pause" : "Play" }

  say(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text
    else this.stageTarget.textContent = text
  }
}

// A heat map's colours, low to high: blue, yellow, red (each at the cell's weight's opacity)
const RAMP = [[59, 130, 246], [250, 204, 21], [220, 38, 38]]

function colour(t) {
  const at = Math.min(1, Math.max(0, t)) * (RAMP.length - 1)
  const i = Math.min(RAMP.length - 2, Math.floor(at))
  const f = at - i
  return RAMP[i].map((c, k) => Math.round(c + (RAMP[i + 1][k] - c) * f))
}

// The page as it was opened: just after its full snapshot, before its first click (which may
// have left it: Turbo's visit changes the page before the next one's snapshot)
function openedAt(events) {
  const start = events[0].timestamp
  const snapshot = events.find((e) => e.type === 2)?.timestamp ?? start
  const click = events.find((e) => e.type === 3 && e.data?.source === 2 && e.data.type === 2 && e.timestamp > snapshot)
  const end = events[events.length - 1].timestamp
  return Math.max(snapshot + 1, Math.min(snapshot + 800, click ? click.timestamp - 1 : end, end)) - start
}

class HeatmapController extends Controller {
  static values = { url: String, cells: Array, show: String, cell: Number }
  static targets = ["stage", "status"]

  async connect() {
    try {
      const [rrweb, events] = await Promise.all([whenRrweb(), fetchEvents(this.urlValue)])
      if (events.length < 2) return this.say("The page's snapshot could not be read.")
      this.statusTarget.remove()
      this.size = viewport(events)
      this.replayer = new rrweb.Replayer(events, { root: this.stageTarget, showWarning: false, mouseTail: false })
      this.replayer.pause(openedAt(events))
      this.replayer.wrapper.querySelector(".replayer-mouse")?.remove()
      this.draw()
      this.resized = () => fit(this.stageTarget, this.replayer.wrapper, this.size.width, this.size.height)
      window.addEventListener("resize", this.resized)
      this.resized()
    } catch (error) {
      this.say(`The heat map could not be drawn: ${error.message || error}`)
    }
  }

  disconnect() {
    window.removeEventListener("resize", this.resized)
    this.replayer?.destroy?.()
  }

  // Each cell a soft spot, its weight the cell's clicks or dwell over the largest; drawn on a
  // canvas over the replayed page, in the page's own coordinates
  draw() {
    const { width, height } = this.size
    const canvas = document.createElement("canvas")
    canvas.width = width
    canvas.height = height
    canvas.className = "heatmap-canvas"
    canvas.setAttribute("aria-hidden", "true")
    Object.assign(canvas.style, { position: "absolute", left: "0", top: "0", pointerEvents: "none" })
    const index = this.showValue === "dwell" ? 3 : 2
    const cells = this.cellsValue.filter((c) => c[index] > 0)
    const max = Math.max(1, ...cells.map((c) => c[index]))
    const ctx = canvas.getContext("2d")
    const radius = this.showValue === "dwell" ? 36 : 26
    const half = this.cellValue / 2
    for (const c of cells) {
      const t = c[index] / max
      const [r, g, b] = colour(t)
      const x = c[0] + half
      const y = c[1] + half
      const spot = ctx.createRadialGradient(x, y, 0, x, y, radius)
      spot.addColorStop(0, `rgba(${r}, ${g}, ${b}, ${0.35 + 0.5 * t})`)
      spot.addColorStop(1, `rgba(${r}, ${g}, ${b}, 0)`)
      ctx.fillStyle = spot
      ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2)
    }
    this.replayer.wrapper.appendChild(canvas)
    this.canvas = canvas
  }

  say(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text
    else this.stageTarget.textContent = text
  }
}

application.register("recording-replay", ReplayController)
application.register("recording-heatmap", HeatmapController)
