#!/usr/bin/env bats
# anfs/updater's hooks (install.sh, anfs-zv09d, anfs-3zpg1): post_install copies anfs-updater to the
# paths register's lib.updater (~/.local/lib/anfs/updater/anfs-updater; a copy: a different file
# there kept aside), links ~/.local/bin/anfs-updater to it, removes the first spike's ~/anfs-updater,
# and puts its own service on (a launchd agent,
# io.anfs-updater; systemd user units, anfs-updater.service and .path); post_remove takes the
# service away, deletes the copy (a changed one kept), puts back what was there; a reinstall
# changes nothing of it; install_check says it for -n. And the runner's own tests (its self-test,
# under this bash). A temp HOME with its XDG homes inside; launchctl and systemctl are stubs
# (never this machine's launchd or user manager).
#   bats packages/updater/tests/updater.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_UPDATER_BIN ANFS_UPDATER_OS $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

load ../../core/tests/not

bats_require_minimum_version 1.5.0

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_LIB
  export ANFS_LOG=off ANFS_EVENT_LOG=off STUB="$T/stub" _ANFS_LIB_DIR="$KERNEL/distro/lib/anfs"
  mkdir -p "$HOME/.config/anfs" "$STUB" "$T/bin" "$T/run"
  # launchctl: print answers while it is loaded ($STUB/loaded)
  cat > "$T/bin/launchctl" <<'S'
#!/bin/sh
echo "launchctl $*" >> "$STUB/svc.log"
case "$1" in print) [ -f "$STUB/loaded" ] ;; bootstrap) touch "$STUB/loaded" ;; bootout) rm -f "$STUB/loaded" ;; esac
S
  cat > "$T/bin/systemctl" <<'S'
#!/bin/sh
echo "systemctl $*" >> "$STUB/svc.log"
case "$*" in *is-enabled*) [ -f "$STUB/enabled" ] ;; *"enable --now"*) touch "$STUB/enabled" ;; *"disable --now"*) rm -f "$STUB/enabled" ;; esac
S
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  [ "$(command -v launchctl)" = "$T/bin/launchctl" ]
  [ "$(command -v systemctl)" = "$T/bin/systemctl" ]
  PLIST="$HOME/Library/LaunchAgents/io.anfs-updater.plist"
  UNITS="$HOME/.config/systemd/user"
  KEPT="$HOME/.local/state/anfs/tools/updater/kept/anfs-updater"
  C="$HOME/.local/lib/anfs/updater/anfs-updater" L="$HOME/.local/bin/anfs-updater"
  # the services' PATH without asking ppm for the packages' dirs
  export _ANFS_SERVICE_PATH_DECLARED=
}

# A hook of install.sh as ppm runs it: a subshell with it sourced, ppm's user_notice and ppm_fail
# given; VAR=value words set first (keep_tracker=true: a reinstall)
hook() {
  local h="$1"; shift
  bash -c 'for v in "${@:3}"; do declare "$v"; done
           user_notice() { printf "notice: %s\n" "$*"; }
           ppm_fail() { printf "failed: %s\n" "$*"; }
           source "$1/install.sh"; "$2"' _ "$PKG" "$h" "$@"
}

@test "macOS: -n says it; install copies the runner and loads its agent; remove takes both away" {
  export _ANFS_SERVICE_OS=macos
  run hook install_check </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "~/.local/lib/anfs/updater/anfs-updater (a copy; ~/.local/bin/anfs-updater links to it), and a launchd agent (io.anfs-updater) that runs it at login and when anfs upgrade hands it a plan (ppm remove anfs/updater takes it away)" ] || { echo "$output"; false; }
  [ ! -e "$C" ]
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "notice: the updater is on (~/.local/lib/anfs/updater/anfs-updater, ~/.local/bin/anfs-updater): anfs upgrade and anfs upgrade --tonight hand it their steps; "* ]] || { echo "$output"; false; }
  [ -x "$C" ] && [ ! -L "$C" ] && [ "$(readlink "$L")" = "$C" ]
  cmp -s "$PKG/anfs-updater" "$C"
  grep -q "<string>$C</string><string>service</string><string>run</string>" "$PLIST"
  # its PATH the services', never this shell's (the stubs' directory)
  not grep -q "$T/bin" "$PLIST"
  grep -q "launchctl bootstrap gui/$(id -u) $PLIST" "$STUB/svc.log"
  # not one of lib/anfs/service.sh's: anfs service down --all never lists it
  not grep -q "lib/anfs/service.sh" "$PLIST"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"notice: the updater is off (~/.local/lib/anfs/updater/anfs-updater removed"* ]] || { echo "$output"; false; }
  [ ! -e "$C" ] && [ ! -e "$L" ] && [ ! -L "$L" ] && [ ! -e "$PLIST" ]
  grep -q "launchctl bootout gui/$(id -u)/io.anfs-updater" "$STUB/svc.log"
}

@test "Linux: its .service and .path, enabled; remove disables and deletes both" {
  export _ANFS_SERVICE_OS=linux
  run hook install_check </dev/null
  [[ "$output" == *"systemd user units (anfs-updater.service and .path)"* ]] || { echo "$output"; false; }
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'Type=oneshot' "$UNITS/anfs-updater.service"
  grep -qx "ExecStart=$C service run" "$UNITS/anfs-updater.service"
  grep -q '^Environment="PATH=.*/usr/bin' "$UNITS/anfs-updater.service"
  not grep -q "$T/bin" "$UNITS/anfs-updater.service"
  grep -qx "DirectoryNotEmpty=$HOME/.local/state/anfs-updater/queue" "$UNITS/anfs-updater.path"
  grep -qx 'systemctl --user enable --now anfs-updater.path' "$STUB/svc.log"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'systemctl --user disable --now anfs-updater.path' "$STUB/svc.log"
  [ ! -e "$UNITS/anfs-updater.path" ] && [ ! -e "$UNITS/anfs-updater.service" ] && [ ! -e "$C" ] && [ ! -L "$L" ]
}

@test "a different file at the copy's place is kept aside and put back; a changed copy is kept on remove" {
  export _ANFS_SERVICE_OS=macos
  mkdir -p "${C%/*}"
  printf '#!/bin/sh\necho mine\n' > "$C"; chmod +x "$C"
  run hook install_check </dev/null
  [[ "$output" == *"the ~/.local/lib/anfs/updater/anfs-updater there now kept aside, put back by its remove"* ]] || { echo "$output"; false; }
  hook post_install </dev/null >/dev/null
  [ "$(cat "$KEPT")" = "$(printf '#!/bin/sh\necho mine')" ]
  cmp -s "$PKG/anfs-updater" "$C"
  # a reinstall keeps what was kept aside, and the copy
  run hook post_remove keep_tracker=true </dev/null
  [ "$output" = "" ] && [ -f "$KEPT" ]
  hook post_install </dev/null >/dev/null
  [ -f "$KEPT" ]
  run hook post_remove </dev/null
  [[ "$output" == *"~/.local/lib/anfs/updater/anfs-updater is the one that was there before again"* ]] || { echo "$output"; false; }
  [ "$("$C")" = mine ]
  # a copy changed since its install: kept
  rm "$C"
  hook post_install </dev/null >/dev/null
  echo '# mine now' >> "$C"
  run hook post_remove </dev/null
  [[ "$output" == *"~/.local/lib/anfs/updater/anfs-updater was changed since its install: kept"* ]] || { echo "$output"; false; }
  [ -f "$C" ]
}

@test "the first spike's ~/anfs-updater: removed when it is an anfs-updater, kept while its run goes on, never another file" {
  export _ANFS_SERVICE_OS=macos
  cp "$PKG/anfs-updater" "$HOME/anfs-updater"
  run hook install_check </dev/null
  [[ "$output" == *"; the old ~/anfs-updater removed"* ]] || { echo "$output"; false; }
  run hook post_install </dev/null
  [[ "$output" == *"; the old ~/anfs-updater removed" ]] || { echo "$output"; false; }
  [ ! -e "$HOME/anfs-updater" ] && [ -x "$C" ]
  grep -q "<string>$C</string>" "$PLIST"
  # a run of it going on: kept, said
  cp "$PKG/anfs-updater" "$HOME/anfs-updater"
  mkdir -p "$HOME/.local/state/anfs-updater/lock"; echo $$ > "$HOME/.local/state/anfs-updater/lock/pid"
  run hook post_install </dev/null
  [[ "$output" == *"~/anfs-updater kept while its run goes on: remove it after"* ]] || { echo "$output"; false; }
  [ -f "$HOME/anfs-updater" ]
  rm -rf "$HOME/.local/state/anfs-updater/lock"
  # a file of the person's own there: never touched
  printf '#!/bin/sh\necho mine\n' > "$HOME/anfs-updater"
  run hook post_install </dev/null
  [[ "$output" != *"~/anfs-updater"*removed* ]] || { echo "$output"; false; }
  [ "$(cat "$HOME/anfs-updater")" = "$(printf '#!/bin/sh\necho mine')" ]
}

@test "~/.local/bin/anfs-updater that is no anfs-updater refuses the install; a place in a source is refused" {
  export _ANFS_SERVICE_OS=macos
  mkdir -p "${L%/*}"; printf 'mine\n' > "$L"
  run hook post_install </dev/null
  [[ "$output" == "failed: anfs/updater: ~/.local/bin/anfs-updater is there and is no anfs-updater"* ]] || { echo "$output"; false; }
  [ ! -e "$C" ] && [ "$(cat "$L")" = mine ]
  rm "$L"
  mkdir -p "$HOME/.local/share/anfs/sources/o/k"
  run env ANFS_LIB_UPDATER_HOME="$HOME/.local/share/anfs/sources/o/k/u" bash -c 'user_notice() { printf "notice: %s\n" "$*"; }; ppm_fail() { printf "failed: %s\n" "$*"; }; source "$1/install.sh"; post_install' _ "$PKG" </dev/null
  [[ "$output" == "failed: anfs/updater: "*"is inside a source's checkout"* ]] || { echo "$output"; false; }
  [ ! -e "$HOME/.local/share/anfs/sources/o/k/u" ]
}

@test "remove during a run: refused, the service stays" {
  export _ANFS_SERVICE_OS=macos
  hook post_install </dev/null >/dev/null
  mkdir -p "$HOME/.local/state/anfs-updater/lock"
  echo $$ > "$HOME/.local/state/anfs-updater/lock/pid"
  run hook post_remove </dev/null
  [[ "$output" == "failed: anfs/updater: its service stays: "*"a run is going on"* ]] || { echo "$output"; false; }
  [ -f "$PLIST" ] && [ -f "$C" ]
}

@test "anfs upgrade sees the updater on (its service status)" {
  export _ANFS_SERVICE_OS=macos
  hook post_install </dev/null >/dev/null
  run bash -c 'source "$1/paths.sh"; source "$1/log.sh"; source "$1/upgrade.sh"; _anfs_up_updater_on && echo on' _ "$_ANFS_LIB_DIR"
  [ "$output" = on ]
  rm "$STUB/loaded"
  run bash -c 'source "$1/paths.sh"; source "$1/log.sh"; source "$1/upgrade.sh"; _anfs_up_updater_on || echo off' _ "$_ANFS_LIB_DIR"
  [ "$output" = off ]
}

@test "the runner's self-test passes (fake anfs, git, launchctl, systemctl)" {
  run env TMPDIR="$T" bash "$PKG/anfs-updater" self-test </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *" passed, 0 failed "* ]]
}
