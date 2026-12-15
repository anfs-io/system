// The theme chosen with the nav's toggle (ruby_ui's ThemeToggle keeps it in localStorage.theme),
// put on <html> before the page paints, so a choice other than the system's does not flash. A
// classic script in the head, not a module (a module runs after the paint). No choice: the
// system's (app.css's light-dark(), color-scheme: light dark).
try {
  const theme = localStorage.getItem("theme")
  if (theme === "dark" || theme === "light") document.documentElement.classList.add(theme)
} catch {
  // storage refused (a private window): the system's theme
}
