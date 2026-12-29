#!/usr/bin/env bats
# anfs/updates's hooks (install.sh, anfs-c1d9b): post_install writes and loads the timer that runs
# `anfs __upgrade_tick` (a launchd agent with StartInterval, or a oneshot systemd user service and
# its .timer); post_remove unloads and deletes it, and drops an upgrade scheduled for the window; a
# reinstall changes nothing; install_check says it for -n. A temp HOME with its XDG homes inside;
# launchctl and systemctl are stubs (never this host's launchd or user manager).
#   bats packages/updates/tests/updates.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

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
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$STUB" "$T/bin" "$T/run"
  printf '#!/bin/sh\necho "launchctl $*" >> "$STUB/svc.log"\n' > "$T/bin/launchctl"
  printf '#!/bin/sh\necho "systemctl $*" >> "$STUB/svc.log"\ncase "$*" in *is-active*) echo active ;; esac\n' > "$T/bin/systemctl"
  # the anfs on PATH the timer runs
  printf '#!/bin/sh\n' > "$HOME/.local/bin/anfs"
  chmod +x "$T/bin/"* "$HOME/.local/bin/anfs"
  export PATH="$T/bin:$HOME/.local/bin:$PATH"
  PLIST="$HOME/Library/LaunchAgents/io.anfs.updates.plist"
  UNITS="$HOME/.config/systemd/user"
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

@test "macOS: -n says it; install writes the agent (anfs __upgrade_tick every 15m) and loads it; remove takes it away" {
  export _ANFS_SERVICE_OS=macos
  run hook install_check </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "a launchd agent every 15m (~/Library/LaunchAgents/io.anfs.updates.plist): anfs __upgrade_tick looks for upgrades per the host's update settings (anfs updates show); it installs only what was scheduled (ppm remove anfs/updates takes it away)" ]
  [ ! -e "$PLIST" ]
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"notice: the updates timer is on (~/Library/LaunchAgents/io.anfs.updates.plist)"* ]] || { echo "$output"; false; }
  grep -q "<string>$HOME/.local/bin/anfs</string>" "$PLIST"
  grep -q '<string>__upgrade_tick</string>' "$PLIST"
  grep -q '<key>StartInterval</key><integer>900</integer>' "$PLIST"
  grep -q '<key>RunAtLoad</key><false/>' "$PLIST"
  not grep -q KeepAlive "$PLIST"
  grep -q "<string>$HOME/.local/state/anfs/upgrade/timer.log</string>" "$PLIST"
  grep -q "launchctl bootstrap gui/$(id -u) $PLIST" "$STUB/svc.log"
  [ -d "$HOME/.local/state/anfs/upgrade" ]
  # a scheduled upgrade goes with the timer: nothing would run it
  printf '1\t2\tshell:t\n' > "$HOME/.local/state/anfs/upgrade/scheduled"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"notice: the updates timer is off (~/Library/LaunchAgents/io.anfs.updates.plist removed), and the upgrade scheduled for the window with it"* ]] || { echo "$output"; false; }
  [ ! -e "$PLIST" ]
  [ ! -e "$HOME/.local/state/anfs/upgrade/scheduled" ]
  grep -q "launchctl bootout gui/$(id -u)/io.anfs.updates" "$STUB/svc.log"
}

@test "Linux: a oneshot service and its timer, enabled; remove disables and deletes both" {
  export _ANFS_SERVICE_OS=linux
  run hook install_check </dev/null
  [[ "$output" == "a systemd user timer every 15m (~/.config/systemd/user/anfs-updates.timer): "* ]] || { echo "$output"; false; }
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'Type=oneshot' "$UNITS/anfs-updates.service"
  grep -qx "ExecStart=$HOME/.local/bin/anfs __upgrade_tick" "$UNITS/anfs-updates.service"
  not grep -q '^\[Install\]' "$UNITS/anfs-updates.service"
  grep -qx 'OnUnitActiveSec=900s' "$UNITS/anfs-updates.timer"
  grep -qx 'WantedBy=timers.target' "$UNITS/anfs-updates.timer"
  grep -qx 'systemctl --user enable --now anfs-updates.timer' "$STUB/svc.log"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  grep -qx 'systemctl --user disable --now anfs-updates.timer' "$STUB/svc.log"
  [ ! -e "$UNITS/anfs-updates.timer" ]
  [ ! -e "$UNITS/anfs-updates.service" ]
  [ ! -d "$HOME/.config/systemd" ]
}

@test "a reinstall leaves the timer; remove with none is quiet" {
  export _ANFS_SERVICE_OS=macos
  hook post_install </dev/null >/dev/null
  run hook post_remove keep_tracker=true </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  [ -f "$PLIST" ]
  rm "$PLIST"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
}

@test "anfs upgrade --tonight sees the timer installed (the same unit file)" {
  export _ANFS_SERVICE_OS=macos
  hook post_install </dev/null >/dev/null
  run bash -c 'source "$1/paths.sh"; source "$1/log.sh"; source "$1/service.sh"; source "$1/upgrade.sh"; _anfs_up_timer_on && echo on' _ "$_ANFS_LIB_DIR"
  [ "$output" = on ]
}
