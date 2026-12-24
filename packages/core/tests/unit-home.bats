#!/usr/bin/env bats
# Units from a HOME other than the user's own (anfs-k61py, task 7): launchd's gui/<uid> domain and
# systemd's user manager are the user's, not a HOME's, so a test's temp HOME with the system's
# launchctl bootstrapped io.anfs.rpc on the person's Mac. paths.sh's anfs_unit_home_ok refuses it,
# and service.sh (anfsd, nats, a stack package's service) and rpc.sh (anfs/core's socket) ask it
# before every load, unload and signal. "The system's launchctl" here is a stub that logs: its
# directory is named the system's (_ANFS_UNIT_SYSTEM_DIRS), so nothing here reaches launchd or
# systemd; the user's own home is _ANFS_UNIT_USER_HOME, or the password database's.
# Run: bats packages/core/tests/unit-home.bats </dev/null

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFS_CONFIG_HOME \
    ANFS_RPC_PORT _ANFS_UNIT_USER_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_LINGER=false
  SYS="$T/sys"
  CALLS="$T/calls"
  mkdir -p "$HOME/.config/anfs" "$SYS" "$T/tools"
  : > "$CALLS"
  local t
  for t in bash yq; do ln -s "$(command -v "$t")" "$T/tools/$t"; done
  for t in launchctl systemctl loginctl; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$t" "$CALLS" > "$SYS/$t"
    chmod +x "$SYS/$t"
  done
  # the stubs are the system's tools (the guard's view); every one of them only logs
  export PATH="$T/tools:$SYS:/usr/bin:/bin:/usr/sbin:/sbin" _ANFS_UNIT_SYSTEM_DIRS="$SYS"
  : > "$T/ps"
  export ANFS_RPC_PS="cat $T/ps"
  PLIST="$HOME/Library/LaunchAgents/io.anfs.test.plist"
}

# A service of service.sh's, as a hook uses it: <os> <function...>
svc() {
  ANFS_SERVICE_OS="$1" bash -c 'source "$1/paths.sh"; source "$1/service.sh"; shift
    declare -A S=([label]=io.anfs.test [unit]=anfs-test.service [desc]="a test" [by]=core/test [log]=/dev/null)
    anfs_service_write S /bin/true
    for f in "$@"; do $f S HUP || exit; done' _ "$LIB" "${@:2}"
}

# anfs/core's hook (the toolkit API's socket), as ppm runs it: <os> <hook>
hook() {
  ANFS_RPC_OS="$1" ANFS_LIB_DIR="$LIB" bash -c 'user_message() { :; }; source "$1/install.sh"; "$2"' _ \
    "$REPO/packages/core" "$2"
}

@test "macOS, a HOME not the user's own, the system's launchctl: the load refused (exit 1, said), launchctl never called, the plist written" {
  run svc macos anfs_service_load </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"io.anfs.test left alone: HOME is $HOME, not "*"own home"* ]]
  [ -f "$PLIST" ]
  [ ! -s "$CALLS" ] || { cat "$CALLS"; return 1; }
}

@test "macOS, the user's own HOME: loaded as before" {
  _ANFS_UNIT_USER_HOME="$HOME" run svc macos anfs_service_load </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q "^launchctl bootstrap gui/$(id -u) $PLIST\$" "$CALLS"
}

@test "macOS, the HOME spelled through a link to the user's own: its own" {
  ln -s "$HOME" "$T/link"
  _ANFS_UNIT_USER_HOME="$T/link" run svc macos anfs_service_load </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q '^launchctl bootstrap' "$CALLS"
}

@test "a launchctl that is not the system's (a test's stub on PATH): allowed, as every other suite's" {
  _ANFS_UNIT_SYSTEM_DIRS=/nonexistent run svc macos anfs_service_load </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q '^launchctl bootstrap' "$CALLS"
}

@test "macOS, a HOME not the user's own: stop, kill and remove never call launchctl; remove deletes the plist" {
  run svc macos anfs_service_stop </dev/null
  [ "$status" -eq 0 ]
  run svc macos anfs_service_kill </dev/null
  [ "$status" -eq 1 ]
  run svc macos anfs_service_remove </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$PLIST" ]
  [ ! -s "$CALLS" ] || { cat "$CALLS"; return 1; }
}

@test "Linux, a HOME not the user's own, the system's systemctl: the load refused, remove deletes the unit, systemctl never called" {
  run svc linux anfs_service_load </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs-test.service left alone"* ]]
  [ -f "$HOME/.config/systemd/user/anfs-test.service" ]
  run svc linux anfs_service_remove </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/systemd/user/anfs-test.service" ]
  [ ! -s "$CALLS" ] || { cat "$CALLS"; return 1; }
}

@test "the toolkit API's socket on macOS, a HOME not the user's own: post_install refused (io.anfs.rpc), post_remove deletes; launchctl never called" {
  run hook macos post_install </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"io.anfs.rpc left alone"* ]]
  [ -f "$HOME/Library/LaunchAgents/io.anfs.rpc.plist" ]
  run hook macos post_install </dev/null   # again: the plist there now, still nothing unloaded
  [ "$status" -eq 1 ]
  run hook macos post_remove </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/Library/LaunchAgents/io.anfs.rpc.plist" ]
  [ ! -s "$CALLS" ] || { cat "$CALLS"; return 1; }
}

@test "the toolkit API's sockets on Linux, a HOME not the user's own: post_install refused, post_remove deletes; systemctl never called" {
  run hook linux post_install </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs-rpc.socket left alone"* ]]
  [ -f "$HOME/.config/systemd/user/anfs-rpc.socket" ]
  run hook linux post_remove </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/systemd/user/anfs-rpc.socket" ]
  [ ! -s "$CALLS" ] || { cat "$CALLS"; return 1; }
}

@test "the user's own home is the password database's: a temp HOME is not it" {
  local own
  own=$(eval "printf %s ~$(id -un)")
  run bash -c 'source "$1/paths.sh"; anfs_unit_home_ok launchctl io.anfs.test' _ "$LIB" </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"not $(id -un)'s own home ($own)"* ]]
}
