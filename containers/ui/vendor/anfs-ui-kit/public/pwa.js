// The installed web app's parts (anfs-k8nhl): the icon's badge, the service worker's registration,
// the reload when another process serves the app, and push's subscription. The decisions apart
// from the page and its controllers (badge, reload, push); test/js/pwa_test.mjs tests them under
// node. No side effect on import: app.js calls registerWorker.

// The service worker (public/sw.js): at the root, so its scope is the whole app
export const WORKER = "/sw.js"

// A count as the badge takes it: a whole number, 0 for anything else
export function badgeCount(value) {
  const n = Number(value)
  return Number.isInteger(n) && n > 0 ? n : 0
}

// The count on the installed app's icon (the Badging API): set, cleared at 0, nothing where the
// browser has no such API. Resolves to what it did: set, cleared, none or failed.
export async function setBadge(nav, value) {
  if (!nav || typeof nav.setAppBadge !== "function") return "none"
  const count = badgeCount(value)
  try {
    if (count > 0) await nav.setAppBadge(count)
    else if (typeof nav.clearAppBadge === "function") await nav.clearAppBadge()
    else await nav.setAppBadge(0)
    return count > 0 ? "set" : "cleared"
  } catch {
    return "failed"
  }
}

// Registers the service worker in a secure context (127.0.0.1, the tailnet's HTTPS) where the
// browser has them; nothing elsewhere. Resolves to the registration, or null.
export async function registerWorker(nav, win) {
  if (!nav || !("serviceWorker" in nav) || !win || !win.isSecureContext) return null
  try {
    return await nav.serviceWorker.register(WORKER, { scope: "/" })
  } catch {
    return null
  }
}

// The field types that hold nothing the person typed
const NOT_TYPED = new Set(["hidden", "submit", "button", "reset", "image"])

// Whether a form field holds what the person changed and has not sent: its value against the
// one the page came with (a checkbox's checked, a select's chosen options, a file chosen)
export function dirty(field) {
  if (!field || field.disabled) return false
  const type = String(field.type || "").toLowerCase()
  if (NOT_TYPED.has(type)) return false
  if (type === "file") return (field.files?.length || 0) > 0
  if (type === "checkbox" || type === "radio") return field.checked !== field.defaultChecked
  if (String(field.tagName).toUpperCase() === "SELECT") {
    const options = Array.from(field.options || [])
    if (field.multiple) return options.some((o) => o.selected !== o.defaultSelected)
    const given = options.findIndex((o) => o.defaultSelected)
    return field.selectedIndex !== (given < 0 ? (options.length ? 0 : -1) : given)
  }
  return field.value !== field.defaultValue
}

// What a dialog is drawn as: <dialog open>, ruby_ui's sheet and menus (data-state="open"), a modal
const OPEN = "dialog[open], [aria-modal='true'], [role='dialog'], [role='alertdialog'], [data-state='open']"

function shown(el) {
  if (String(el.tagName).toUpperCase() === "DIALOG") return el.open === true
  if (typeof el.checkVisibility === "function") return el.checkVisibility()
  return !el.hidden
}

// Why the page is not at a quiet moment for a reload, or null when it is: "input" (a field holds
// what was not sent), "dialog" (a dialog, a sheet, a menu or a popover is open)
export function busy(doc) {
  for (const field of doc.querySelectorAll("input, textarea, select")) if (dirty(field)) return "input"
  for (const el of doc.querySelectorAll(OPEN)) if (shown(el)) return "dialog"
  try {
    if (doc.querySelector(":popover-open")) return "dialog"
  } catch {
    // a browser without popovers has none open
  }
  return null
}

// Whether the process serving the app now (the page updates' served element) is another than the
// one that drew the page: a new version, or a restart (whose CSRF secret the page's token is not)
export function servedAnew(page, now) {
  return typeof page === "string" && typeof now === "string" && page !== "" && now !== "" && page !== now
}

// A push key (the VAPID public key, base64url) as PushManager.subscribe takes it
export function keyBytes(b64url) {
  const base64 = String(b64url).replace(/-/g, "+").replace(/_/g, "/")
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4)
  const binary = atob(padded)
  return Uint8Array.from(binary, (c) => c.charCodeAt(0))
}

// A subscription as the app's write takes it: its endpoint and keys (PushSubscription#toJSON),
// and a label for the list
export function subscriptionBody(json, label) {
  const keys = json?.keys || {}
  return { endpoint: json?.endpoint || "", p256dh: keys.p256dh || "", auth: keys.auth || "", label }
}

// What a person calls this browser in the list of what is notified: "Safari on iPhone", "Chrome on
// Mac", "Firefox on Linux"
export function browserLabel(ua) {
  const s = String(ua || "")
  const os = /iPhone/.test(s) ? "iPhone" : /iPad/.test(s) ? "iPad" : /Android/.test(s) ? "Android"
    : /Mac OS X|Macintosh/.test(s) ? "Mac" : /CrOS/.test(s) ? "ChromeOS" : /Windows/.test(s) ? "Windows"
    : /Linux/.test(s) ? "Linux" : "this device"
  const browser = /Edg\//.test(s) ? "Edge" : /Firefox\/|FxiOS/.test(s) ? "Firefox"
    : /Chrome\/|CriOS/.test(s) ? "Chrome" : /Safari\//.test(s) ? "Safari" : "A browser"
  return `${browser} on ${os}`
}

// Why this browser cannot be notified, or null when it can: an iPhone's or an iPad's Safari only
// from the Home Screen app (iOS 16.4+), and only over HTTPS
export function pushUnsupported(win, nav) {
  if (!win?.isSecureContext) return "Notifications need the app over HTTPS (the tailnet's address) or on this computer."
  const standalone = win.matchMedia?.("(display-mode: standalone)")?.matches || nav?.standalone === true
  const ios = /iPhone|iPad/.test(String(nav?.userAgent || ""))
  if (!("serviceWorker" in (nav || {})) || !("PushManager" in win) || !("Notification" in win)) {
    return ios && !standalone
      ? "On an iPhone or iPad, add the app to the Home Screen first (Share › Add to Home Screen), then open it from there."
      : "This browser cannot receive notifications."
  }
  return null
}
