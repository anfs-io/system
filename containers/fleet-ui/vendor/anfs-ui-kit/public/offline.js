// The offline page's retry (offline.html, kept by the service worker): asks the host's heartbeat
// (/up) every few seconds; once it answers, the page the person asked for loads again (the
// address is still its own: the worker answered it with this page).
const EVERY = 5000

async function answers() {
  try {
    const response = await fetch("/up", { cache: "no-store" })
    return response.ok
  } catch {
    return false
  }
}

setInterval(async () => {
  if (await answers()) window.location.reload()
}, EVERY)
