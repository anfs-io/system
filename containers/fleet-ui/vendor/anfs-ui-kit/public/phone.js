// The phone section's browser side (views/phone.rb): copying an address or a command, and Home's
// hint closed for good. The controllers (copy, dismiss) call these; test/js/phone_test.mjs tests
// them under node.

// Copies text with the Clipboard API (a secure context: localhost and the tailnet's https), else
// by selecting it in a field and execCommand("copy") (an http LAN address). True when copied.
export async function copyText(text, { clipboard, fallback } = {}) {
  if (clipboard?.writeText) {
    try {
      await clipboard.writeText(text)
      return true
    } catch {
      // refused (no permission, not focused): try the fallback
    }
  }
  return fallback ? Boolean(fallback(text)) : false
}

// What the button says after a copy, and for how long (ms) before it says Copy again
export const COPIED = { ok: "Copied", failed: "Select and copy", ms: 1500 }

export function copiedLabel(ok) {
  return ok ? COPIED.ok : COPIED.failed
}

// Whether a hint was closed in this browser (storage: localStorage, or null where it is denied)
export function dismissed(storage, key) {
  try {
    return storage?.getItem(key) === "1"
  } catch {
    return false
  }
}

export function dismiss(storage, key) {
  try {
    storage?.setItem(key, "1")
  } catch {
    // private mode: closed for this page only
  }
}
