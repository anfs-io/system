import { Controller } from "../vendor/stimulus.js"
import { WORKER, browserLabel, keyBytes, pushUnsupported, subscriptionBody } from "../pwa.js"

// "Notify me here" (anfs-k8nhl): this browser's push subscription for the host's notifications
// (anfs notification send's web-push channel). The browser's own prompt first (Notification.requestPermission,
// from the click), then PushManager.subscribe with the host's key, then the app's write (url: POST
// the endpoint and keys, DELETE to stop; the app calls anfs subscription create or remove
// through the toolkit API, never anything of its own). Stop unsubscribes here and removes it there.
export default class extends Controller {
  static values = { key: String, url: String }
  static targets = ["button", "status"]

  async connect() {
    const why = pushUnsupported(window, navigator)
    if (why) return this.say(why, { hide: true })
    this.subscription = await this.current()
    this.show()
    this.say(this.on() ? "This browser is notified of messages and approvals." : "This browser is not notified.")
  }

  on() { return !!this.subscription && Notification.permission === "granted" }

  async current() {
    const registration = await navigator.serviceWorker.getRegistration("/")
    return (await registration?.pushManager.getSubscription()) || null
  }

  show() {
    this.buttonTarget.textContent = this.on() ? "Stop notifying here" : "Notify me here"
    this.buttonTarget.hidden = false
    this.buttonTarget.disabled = false
  }

  async toggle() {
    this.buttonTarget.disabled = true
    try {
      if (this.on()) await this.stop()
      else await this.start()
    } catch (error) {
      this.say(`Could not: ${error.message || error}`)
    }
    this.show()
  }

  async start() {
    const permission = await Notification.requestPermission()
    if (permission !== "granted") {
      return this.say("Notifications are blocked for this site: allow them in the browser's settings, then try again.")
    }
    const registration = (await navigator.serviceWorker.getRegistration("/")) || (await navigator.serviceWorker.register(WORKER, { scope: "/" }))
    await navigator.serviceWorker.ready
    const options = { userVisibleOnly: true, applicationServerKey: keyBytes(this.keyValue) }
    let subscription
    try {
      subscription = await registration.pushManager.subscribe(options)
    } catch {
      // one made with another key (the host's key changed): made again with this one
      await (await registration.pushManager.getSubscription())?.unsubscribe()
      subscription = await registration.pushManager.subscribe(options)
    }
    const answer = await this.send("POST", subscriptionBody(subscription.toJSON(), browserLabel(navigator.userAgent)))
    if (!answer.ok) {
      await subscription.unsubscribe()
      this.subscription = null
      return this.say(answer.error)
    }
    this.subscription = subscription
    this.say("This browser is notified of messages and approvals.")
    this.refresh()
  }

  async stop() {
    const endpoint = this.subscription.endpoint
    await this.subscription.unsubscribe()
    this.subscription = null
    const answer = await this.send("DELETE", { endpoint })
    this.say(answer.ok ? "This browser is no longer notified." : answer.error)
    this.refresh()
  }

  async send(method, body) {
    const token = document.querySelector('meta[name="csrf-token"]')?.content || ""
    const response = await fetch(this.urlValue, {
      method,
      headers: { "content-type": "application/json", accept: "application/json", "x-csrf-token": token },
      body: JSON.stringify(body),
      credentials: "same-origin",
    })
    let json = {}
    try {
      json = await response.json()
    } catch {
      // no JSON: the status says it
    }
    return { ok: response.ok, error: json.error || `The host said ${response.status}.` }
  }

  // The list of what is notified, drawn again (a morph keeps this control)
  refresh() { window.Turbo?.visit(window.location.href, { action: "replace" }) }

  say(text, { hide = false } = {}) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text
    if (hide && this.hasButtonTarget) this.buttonTarget.hidden = true
  }
}
