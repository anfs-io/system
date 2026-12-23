// What the diagram controller decides (tested under node, test/js/diagram_test.mjs): mermaid's
// theme for the page's, and what a diagram that cannot be drawn says.

// The ui's theme is .dark or .light on <html> (the nav's toggle), else the system's
export function diagramTheme({ classes, prefersDark }) {
  if (classes.contains("dark")) return "dark"
  if (classes.contains("light")) return "default"
  return prefersDark ? "dark" : "default"
}

// mermaid's options: its strict security (the default, said here), nothing started on load (the
// controller draws), the page's theme
export function diagramOptions(theme) {
  return { startOnLoad: false, securityLevel: "strict", theme }
}

// The note over a source that did not draw: the error's first line, short
export function failureNote(error) {
  const line = String(error?.message ?? error ?? "").split("\n").find((l) => l.trim() !== "")?.trim() ?? ""
  const reason = line.length > 160 ? `${line.slice(0, 159)}…` : line
  return reason ? `Diagram not drawn: ${reason}` : "Diagram not drawn"
}
