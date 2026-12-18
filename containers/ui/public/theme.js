// The theme chosen with the nav's toggle (ruby_ui's ThemeToggle keeps it in localStorage.theme),
// put on <html> before the page paints, so a choice other than the system's does not flash. A
// classic script in the head, not a module (a module runs after the paint). No choice: the
// system's (app.css's light-dark(), color-scheme: light dark).
//
// The layout's other per-browser choices too (anfs-wcnh2; public/prefs.js keeps them, the same
// keys): a filter sidebar folded away (localStorage["anfs.filters"] = "closed"; Activity's
// "anfs.events-filters" of core/ui 0.18 taken over).
try {
  const theme = localStorage.getItem("theme")
  if (theme === "dark" || theme === "light") document.documentElement.classList.add(theme)
  localStorage.removeItem("anfs.rail") // the rail's old switch (core/ui 0.22: always shown)
  const kept = localStorage.getItem("anfs.events-filters")
  if (kept) {
    localStorage.setItem("anfs.filters", kept)
    localStorage.removeItem("anfs.events-filters")
  }
  if (localStorage.getItem("anfs.filters") === "closed") document.documentElement.dataset.filters = "closed"
} catch {
  // storage refused (a private window): the system's theme, the sidebar open
}
