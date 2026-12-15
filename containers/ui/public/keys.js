// What a keydown is called in a page's key map (data-key="..."): the key, lower case, after
// "mod+" (⌘ on a Mac, Ctrl elsewhere) and "shift+" when held with a modifier. "." and "/" are
// read from the key's place (event.code), as Shift changes what they type (⌘⇧. is "mod+shift+.").
// spec/js/keys_test.mjs tests it under node.
const CODES = { Period: ".", Slash: "/", Comma: ",", Enter: "enter", Escape: "escape" }

export function keyName(event) {
  const mod = event.metaKey || event.ctrlKey
  const key = CODES[event.code] ?? event.key.toLowerCase()
  if (!mod && event.key === "?") return "?"
  if (!mod && event.shiftKey && key === "/") return "?"
  const parts = []
  if (mod) parts.push("mod")
  if (mod && event.shiftKey) parts.push("shift")
  parts.push(key)
  return parts.join("+")
}

// What a key is shown as in the ? list: mod+shift+. as ⌘⇧. (Ctrl+Shift+. off a Mac)
export function keyLabel(name, mac = true) {
  return name.split("+").map((part) => {
    if (part === "mod") return mac ? "⌘" : "Ctrl+"
    if (part === "shift") return mac ? "⇧" : "Shift+"
    return part.length === 1 ? part.toUpperCase() : part[0].toUpperCase() + part.slice(1)
  }).join("")
}
