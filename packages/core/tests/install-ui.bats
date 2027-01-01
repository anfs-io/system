#!/usr/bin/env bats
# install.sh's last step (anfs-9hqnm): the dashboard (anfs ui) opened in the browser at its first
# page once it answers, where there is a desktop (macOS's GUI session, Linux's DISPLAY or
# WAYLAND_DISPLAY); never over SSH, in CI, with no display or with --no-ui (_ANFS_INSTALL_NO_UI=1);
# its URL said always; never a dead page. install.sh's functions are sourced; anfs, open, xdg-open
# and launchctl are fakes on PATH (the real open is never reached), the home a temp one.
# Run: bats packages/core/tests/install-ui.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset SSH_CONNECTION SSH_TTY SSH_CLIENT CI DISPLAY WAYLAND_DISPLAY _ANFS_INSTALL_NO_UI _ANFS_INSTALL_UI_WAIT ANFS_UI_BIND ANFS_UI_PORT

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ZDOTDIR _ANFS_INSTALL_NO_MODIFY_RC
  [ "$HOME" != /Users/robertroach ] || exit 1
  export _ANFS_INSTALL_SHELL=zsh _ANFS_INSTALL_UI_TICK=0
  TOOLS="$BATS_TEST_TMPDIR/tools"
  CALLS="$BATS_TEST_TMPDIR/calls"
  OPENED="$BATS_TEST_TMPDIR/opened"
  mkdir -p "$HOME" "$TOOLS"
  # anfs: setup is 0; ui status --json says the ui's URL (NO_UI_PKG: anfs ui is unknown, no
  # anfs/ui here); ui status answers from its ANSWER_AFTER+1th call on
  cat > "$TOOLS/anfs" <<SH
#!/bin/sh
echo "anfs \$*" >> "$CALLS"
[ "\$1" = ui ] || exit 0
[ -z "\${NO_UI_PKG:-}" ] || exit 64
if [ "\$2 \${3:-}" = "status --json" ]; then
  printf '{"service":"io.anfs.ui","status":"running","url":"http://127.0.0.1:9292","answering":"false"}\n'
  exit 1
fi
n=\$(cat "$BATS_TEST_TMPDIR/count" 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n > "$BATS_TEST_TMPDIR/count"
[ "\$n" -gt "\${ANSWER_AFTER:-0}" ]
SH
  # the browsers' openers record what they were asked to open; launchctl says the session's manager
  printf '#!/bin/sh\necho "open $*" >> "%s"\n' "$OPENED" > "$TOOLS/open"
  printf '#!/bin/sh\necho "xdg-open $*" >> "%s"\n' "$OPENED" > "$TOOLS/xdg-open"
  printf '#!/bin/sh\n[ "$1" = managername ] && echo "${MANAGER:-Aqua}"\nexit 0\n' > "$TOOLS/launchctl"
  chmod +x "$TOOLS"/*
  export PATH="$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
  [ "$(command -v open)" = "$TOOLS/open" ] && [ "$(command -v launchctl)" = "$TOOLS/launchctl" ]
  ANFS="$TOOLS/anfs"
}

# install.sh's functions, in this shell; the OS is <macos|linux>
ui_fns() {
  source "$REPO/distro/lib/anfs/platform.sh"
  source "$REPO/distro/lib/ppm/core.sh"
  source "$REPO/distro/lib/ppm/platform.sh"
  source <(sed '$d' "$REPO/install.sh")
  eval "os() { echo $1; }"
  if [ "$1" = macos ]; then platform() { echo macos; }; else platform() { echo debian; }; fi
}

@test "a desktop (macOS's GUI session): the URL said, a wait until the ui answers, then opened with open at its first page" {
  ui_fns macos
  ANSWER_AFTER=2 run ui_open "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"The dashboard: http://127.0.0.1:9292"* ]]
  [ "$(cat "$OPENED")" = "open http://127.0.0.1:9292" ]
  # asked until it answered: the third status
  [ "$(cat "$BATS_TEST_TMPDIR/count")" = 3 ]
}

@test "Linux with DISPLAY or WAYLAND_DISPLAY: opened with xdg-open; with neither, not opened, the URL said" {
  ui_fns linux
  DISPLAY=:0 run ui_open "$ANFS" true
  [ "$status" -eq 0 ]
  [ "$(cat "$OPENED")" = "xdg-open http://127.0.0.1:9292" ]
  rm -f "$OPENED"
  WAYLAND_DISPLAY=wayland-0 run ui_open "$ANFS" true
  [ "$(cat "$OPENED")" = "xdg-open http://127.0.0.1:9292" ]
  rm -f "$OPENED"
  run ui_open "$ANFS" true
  [ "$status" -eq 0 ]
  [[ "$output" == *"The dashboard: http://127.0.0.1:9292 (not opened: no display)"* ]] || { echo "$output"; false; }
  [ ! -e "$OPENED" ]
}

@test "headless: over SSH (SSH_CONNECTION, SSH_TTY), in CI, or a macOS with no GUI session: not opened, the URL said, no wait" {
  ui_fns macos
  SSH_CONNECTION="10.0.0.1 22 10.0.0.2 22" run ui_open "$ANFS" true
  [ "$status" -eq 0 ]
  [[ "$output" == *"http://127.0.0.1:9292 (not opened: over SSH)"* ]]
  SSH_TTY=/dev/ttys001 run ui_open "$ANFS" true
  [[ "$output" == *"(not opened: over SSH)"* ]]
  CI=true run ui_open "$ANFS" true
  [[ "$output" == *"(not opened: CI)"* ]]
  MANAGER=Background run ui_open "$ANFS" true
  [[ "$output" == *"(not opened: no GUI session)"* ]]
  ui_fns linux
  SSH_CONNECTION="10.0.0.1 22 10.0.0.2 22" DISPLAY=:0 run ui_open "$ANFS" true
  [[ "$output" == *"(not opened: over SSH)"* ]]
  [ ! -e "$OPENED" ] && [ ! -e "$BATS_TEST_TMPDIR/count" ]
}

@test "the ui never answers: a bounded wait, then said with how to start it; nothing opened" {
  ui_fns macos
  _ANFS_INSTALL_UI_WAIT=1 _ANFS_INSTALL_UI_TICK=0.2 ANSWER_AFTER=100000 run ui_open "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"the dashboard is not answering after 1s, so it was not opened: start it with anfs ui up"*"then open http://127.0.0.1:9292"* ]] || { echo "$output"; false; }
  [ ! -e "$OPENED" ]
  [ "$(cat "$BATS_TEST_TMPDIR/count")" -ge 2 ]
}

@test "no dashboard on the machine (anfs ui unknown: the fleet door, core alone): said, nothing opened" {
  ui_fns macos
  NO_UI_PKG=1 run ui_open "$ANFS" true
  [ "$status" -eq 0 ]
  [[ "$output" == *"No dashboard on this machine (ppm install anfs/ui brings it)"* ]]
  [ ! -e "$OPENED" ]
}

@test "main: on a desktop the install ends with the dashboard opened; --no-ui and _ANFS_INSTALL_NO_UI=1 say its URL only; Installation complete last" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  ui_fns macos
  source_libs() { :; }
  record_existing_homes() { :; }
  brew_env() { :; }
  install_anfs() { :; }
  run main --skip-deps
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$OPENED")" = "open http://127.0.0.1:9292" ]
  [[ "${lines[${#lines[@]}-1]}" == *"Installation complete!"* ]]
  rm -f "$OPENED"
  run main --skip-deps --no-ui
  [ "$status" -eq 0 ]
  [[ "$output" == *"The dashboard: http://127.0.0.1:9292 (not opened: --no-ui)"* ]] || { echo "$output"; false; }
  [ ! -e "$OPENED" ]
  _ANFS_INSTALL_NO_UI=1 run main --skip-deps
  [[ "$output" == *"(not opened: --no-ui)"* ]]
  [ ! -e "$OPENED" ]
  # setup failed: nothing opened, the ui not asked (anfs-8fwow)
  printf '#!/bin/sh\necho "anfs $*" >> "%s"\n[ "$1" != setup ] || exit 1\n' "$CALLS" > "$TOOLS/anfs"
  : > "$CALLS"
  run main --skip-deps
  [ "$status" -eq 1 ]
  [ ! -e "$OPENED" ]
  not grep -q "anfs ui" "$CALLS"
}

@test "install.sh --help: --no-ui, and the developer's line to copy-paste" {
  run "$BASH" "$REPO/install.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"--no-ui"* ]]
  [[ "$output" == *"curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/install.sh | bash -s -- --dev"* ]]
}
