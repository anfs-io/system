// The installed web app's service worker (anfs-k8nhl), registered by pwa.js at the root. It keeps
// only what cannot go stale: the scripts and styles by their content (Anfs::Assets' ?v=<digest>,
// Tailwind's ?v=<time>: a new file is a new URL), and the offline page. A page with data is never
// kept: every page comes from the host, and when the host does not answer, the offline page says
// what to run (the app's public/offline.html; the toolkit's says it in general). It shows the
// host's push notifications (anfs notification send's web-push channel: a title and a link, nothing else) and
// opens the link, on this app's origin only, when one is clicked; a push's app_badge (anfs notification send
// --badge: what waits on the person) goes on the app's icon, so it is right while the app is
// closed (anfs-mhofg).
//
// A classic script, its decisions functions at the top: test/js/sw_test.mjs loads it in a context
// of its own and tests them. The listeners are added only in a service worker.

const ASSETS = "anfs-assets-v1"
const SHELL = "anfs-shell-v1"
const OFFLINE = "/offline.html"
// The offline page and what it needs, kept when the worker installs
const SHELL_FILES = [OFFLINE, "/offline.css", "/offline.js", "/icon.svg"]
// A notification's title at most this long (the host's are shorter)
const TITLE_MAX = 200

// Whether a URL (of this origin) is an asset by its content: ?v=<hex digest or a time>, nothing else
function hashedAsset(url) {
  return /^\?v=[0-9a-f]{6,64}$/.test(url.search) && !url.pathname.startsWith("/updates")
}

// The link a notification opens: a path of this origin; "/" for anything else (another origin, a
// protocol, //host)
function safeLink(link, origin) {
  if (typeof link !== "string" || !link.startsWith("/") || link.startsWith("//")) return "/"
  try {
    const url = new URL(link, origin)
    return url.origin === origin ? url.pathname + url.search + url.hash : "/"
  } catch {
    return "/"
  }
}

// A push's notification: its title and link from the payload ({"title","link"}), anything else left
function notice(data, origin) {
  const title = typeof data?.title === "string" && data.title.trim() ? data.title.slice(0, TITLE_MAX) : "anfs"
  return { title, link: safeLink(data?.link, origin) }
}

// A push's badge: app_badge as a whole number (0 clears it), null when it has none (the icon is
// left as it is)
function badgeOf(data) {
  const n = data?.app_badge
  return Number.isInteger(n) && n >= 0 ? n : null
}

// The icon's badge set from a push (nav: the worker's navigator): "set", "cleared", or "none"
// (no badge in the push, no Badging API, or it refused)
async function applyBadge(nav, count) {
  if (count === null || !nav || typeof nav.setAppBadge !== "function") return "none"
  try {
    if (count > 0) {
      await nav.setAppBadge(count)
      return "set"
    }
    if (typeof nav.clearAppBadge === "function") await nav.clearAppBadge()
    else await nav.setAppBadge(0)
    return "cleared"
  } catch {
    return "none"
  }
}

// What to do with a request: "asset" (kept, from the cache first), "page" (the host, else the
// offline page), "shell" (the offline page's own files: the host, else what was kept), or null
// (the host, as if there were no worker)
function route(request, origin) {
  if (request.method !== "GET") return null
  const url = new URL(request.url)
  if (url.origin !== origin) return null
  if (request.mode === "navigate") return "page"
  if (hashedAsset(url)) return "asset"
  return SHELL_FILES.includes(url.pathname) && url.search === "" ? "shell" : null
}

async function asset(request) {
  const cache = await caches.open(ASSETS)
  const kept = await cache.match(request)
  if (kept) return kept
  const response = await fetch(request)
  if (response.ok) {
    // one version of each file: the older ones go
    const url = new URL(request.url)
    for (const old of await cache.keys()) {
      if (new URL(old.url).pathname === url.pathname) await cache.delete(old)
    }
    await cache.put(request, response.clone())
  }
  return response
}

async function page(request) {
  try {
    return await fetch(request)
  } catch {
    return (await caches.match(OFFLINE, { cacheName: SHELL })) || Response.error()
  }
}

async function shell(request) {
  try {
    return await fetch(request)
  } catch {
    return (await caches.match(request, { cacheName: SHELL })) || Response.error()
  }
}

if (typeof ServiceWorkerGlobalScope !== "undefined" && self instanceof ServiceWorkerGlobalScope) {
  self.addEventListener("install", (event) => {
    event.waitUntil((async () => {
      const cache = await caches.open(SHELL)
      // each on its own: an app without one of them still installs
      await Promise.all(SHELL_FILES.map((file) => cache.add(new Request(file, { cache: "reload" })).catch(() => null)))
      await self.skipWaiting()
    })())
  })

  self.addEventListener("activate", (event) => {
    event.waitUntil((async () => {
      for (const key of await caches.keys()) if (![ASSETS, SHELL].includes(key)) await caches.delete(key)
      await self.clients.claim()
    })())
  })

  self.addEventListener("fetch", (event) => {
    const what = route(event.request, self.location.origin)
    if (what === "asset") event.respondWith(asset(event.request))
    else if (what === "page") event.respondWith(page(event.request))
    else if (what === "shell") event.respondWith(shell(event.request))
  })

  self.addEventListener("push", (event) => {
    let data = {}
    try {
      data = event.data ? event.data.json() : {}
    } catch {
      // not JSON: the default title
    }
    const { title, link } = notice(data, self.location.origin)
    event.waitUntil(Promise.all([
      self.registration.showNotification(title, { data: { link }, icon: "/icon-192.png" }),
      applyBadge(self.navigator, badgeOf(data))
    ]))
  })

  self.addEventListener("notificationclick", (event) => {
    event.notification.close()
    const link = safeLink(event.notification.data?.link, self.location.origin)
    const target = new URL(link, self.location.origin).href
    event.waitUntil((async () => {
      for (const client of await self.clients.matchAll({ type: "window", includeUncontrolled: true })) {
        if ("focus" in client) {
          await client.focus()
          if ("navigate" in client) await client.navigate(target)
          return
        }
      }
      await self.clients.openWindow(target)
    })())
  })
}
