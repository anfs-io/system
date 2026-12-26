// The stale banner's Restart, polled (restart_controller.js): what the page does after each GET
// /restart. answer: its JSON ({boot, status}), or null when the ui did not answer (down, between
// its stop and its start); boot: the process that served the page; waited: milliseconds since the
// restart began; wait: the seconds the page waits before it says what to run.
//
// "reload" once another process answers (its boot is not the page's) or this one says the restart
// is no longer running (it failed: the reloaded page says so); else "late" once wait has passed
// (the page says what to run, and keeps asking: a start that installs its bundle first is slow),
// "wait" before.
export function step(answer, boot, waited, wait) {
  if (answer && (answer.boot !== boot || answer.status !== "running")) return "reload"
  return waited > wait * 1000 ? "late" : "wait"
}
