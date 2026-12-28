#!/usr/bin/env bats
# agm's part of an upgrade (lib/agm/upgrade.sh, install.sh; anfs-c1d9b): install.sh registers
# `agm __upgrade` for core's anfs upgrade callbacks (remove takes it away); the before hook pauses
# dispatch (unless it is paused already), waits for the working runs (AGM_DRAIN_TIMEOUT: still
# working, exit 1); the after hook restarts anfsd when its binary changed (and nothing restarted
# it), and resumes only a pause it made: one the person made stays. A temp HOME; anfsd's run
# records are fixtures, its binary and `anfs bus` are stubs; the pause is on a real NATS of the
# temp HOME's (anfs/nats's real.bash: the pinned binaries, never this machine's NATS or dispatch).
#   bats packages/agm/tests/upgrade.bats </dev/null

unset ANFS_JOB ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

load ../../core/tests/not
load ../../nats/tests/real

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFSD_BIN ANFS_ACTOR AGM_DRAIN_TIMEOUT
  export ANFS_LOG=off ANFS_EVENT_LOG=off STUB="$T/stub" AGM_DRAIN_POLL=1 LANG=C
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib/anfs.d" "$HOME/.config/anfs" "$HOME/.config/anfs/tools/anfsd" "$STUB" "$T/bin"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$REPO/packages/agm/home/.local/lib/agm" "$HOME/.local/lib/agm"
  # anfsd's library (anfs/anfsd's ~/.local/lib/anfsd): agm's way to its state (anfs-72pd1)
  ln -s "$REPO/packages/anfsd/home/.local/lib/anfsd" "$HOME/.local/lib/anfsd"
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # anfsd's binary (a file whose mtime is its fingerprint) and anfs bus (what it was asked)
  printf '#!/bin/sh\n' > "$T/anfsd"
  printf '#!/bin/sh\necho "anfs bus $*" >> "$STUB/calls"\n' > "$HOME/.local/bin/anfs-bus"
  chmod +x "$T/anfsd" "$HOME/.local/bin/anfs-bus"
  printf 'ANFSD_BIN=%s\n' "$T/anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  # nothing of this machine's: bash and yq linked in, then the system's directories
  mkdir -p "$T/sys"; ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"
  export PATH="$HOME/.local/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  RUNS="$HOME/.local/state/anfs/tools/anfsd/runs"
  REC="$HOME/.local/state/anfs/tools/agm/upgrade"
  nats_real_up
  # dispatch running: agm resume's key, long ago
  pause_put '{"paused":false,"since":"2026-01-01T00:00:00Z","by":"shell:t"}'
}

teardown() { nats_real_down; }

# agm's dispatch.pause: written by hand, read as it is
pause_put() {
  nats_real_as agm kv add agm --history=1 >/dev/null 2>&1 || true
  nats_real_as agm kv put agm dispatch.pause "$1" >/dev/null
}
pause_get() { nats_real_as reader kv get agm dispatch.pause --raw; }
paused() { [[ "$(pause_get)" == '{"paused":true,'* ]]; }

# A run record of <id> in <state>
fixture() {
  mkdir -p "$RUNS/$1"
  printf '{"id":"%s","route":"r","space":"s","harness":"h","state":"%s","submitted":"2026-12-23T00:00:00.000Z"}\n' "$1" "$2" > "$RUNS/$1/run.json"
}

up() { run --separate-stderr agm __upgrade "$@" </dev/null; }

@test "install registers agm __upgrade for the upgrade's callbacks and loads agm's session watch service (anfs-1e99h Q8); -n says it; remove takes both away" {
  # launchctl a stub (never this machine's): what it was asked
  printf '#!/bin/sh\necho "launchctl $*" >> "%s/svc.log"\n' "$STUB" > "$T/sys/launchctl"
  chmod +x "$T/sys/launchctl"
  export ANFS_SERVICE_OS=macos
  local plist="$HOME/Library/LaunchAgents/io.anfs.agm-watch.plist"
  hook() { bash -c 'source "$1/paths.sh"; source "$1/log.sh"; source "$1/callbacks.sh"; PPM_CURRENT_PACKAGE=anfs/agm
               source "$2/install.sh"; '"$1"'; anfs_callback_list anfs' _ "$ANFS_LIB" "$REPO/packages/agm"; }
  run hook install_check
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "a launchd agent (~/Library/LaunchAgents/io.anfs.agm-watch.plist) running agm session watch (ppm remove anfs/agm takes it away)" ] || { echo "$output"; false; }
  [ ! -e "$plist" ]
  run hook post_install
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = "anfs	anfs/agm	ok	agm __upgrade	upgrade.started,upgrade.completed,upgrade.failed,upgrade.rolled-back" ] || { echo "$output"; false; }
  grep -q "<string>$HOME/.local/bin/agm</string>" "$plist"
  grep -q '<string>__watch</string>' "$plist"
  grep -q '<key>KeepAlive</key><true/>' "$plist"
  grep -q "<string>$HOME/.local/state/anfs/tools/agm/watch.log</string>" "$plist"
  grep -q "launchctl bootstrap gui/$(id -u) $plist" "$STUB/svc.log"
  # a reinstall's remove leaves it
  run bash -c 'source "$1/paths.sh"; source "$1/log.sh"; source "$1/callbacks.sh"; PPM_CURRENT_PACKAGE=anfs/agm keep_tracker=true
               source "$2/install.sh"; post_remove' _ "$ANFS_LIB" "$REPO/packages/agm"
  [ -f "$plist" ]
  run hook post_remove
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  [ ! -e "$plist" ]
  grep -q "launchctl bootout gui/$(id -u)/io.anfs.agm-watch" "$STUB/svc.log"
}

@test "before: paused for the upgrade, no run working: on at once; after: resumed, the record gone" {
  fixture 01a16a00-0000-7000-8000-00000000aaa1 completed
  up upgrade.started u-1
  [ "$status" -eq 0 ]
  [[ "$output" == *"agm: dispatch paused for the upgrade"*"agm: no run working: the upgrade may go on"* ]] || { echo "$output"; echo "$stderr"; false; }
  [[ "$(pause_get)" == '{"paused":true,'*'"reason":"upgrade u-1 (anfs upgrade): resumed after it"}' ]] || { pause_get; false; }
  grep -qx 'paused=yes' "$REC"
  up upgrade.completed u-1
  [ "$status" -eq 0 ]
  [[ "$output" == *"agm: dispatch resumed"* ]]
  not paused
  [ ! -e "$REC" ]
}

@test "a pause the person made stays paused after the upgrade" {
  pause_put '{"paused":true,"since":"2026-12-16T00:00:00Z","by":"shell:rob","reason":"paused by hand"}'
  up upgrade.started u-2
  [ "$status" -eq 0 ]
  [[ "$output" == *"dispatch was paused already (since 2026-12-16T00:00:00Z by shell:rob: paused by hand): it stays paused after"* ]] || { echo "$output"; false; }
  up upgrade.failed u-2
  [ "$status" -eq 0 ]
  [ "$(pause_get)" = '{"paused":true,"since":"2026-12-16T00:00:00Z","by":"shell:rob","reason":"paused by hand"}' ]
  not grep -q resumed <<< "$output"
}

@test "a run still working at the timeout: exit 1, so the upgrade stops; the after hook still resumes" {
  fixture 01a16a00-0000-7000-8000-00000000aaa1 working
  AGM_DRAIN_TIMEOUT=2 up upgrade.started u-3
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"agm: 1 run still working after 2s: the upgrade waits for none (agm session ls --headless; agm session rm)"* ]] || { echo "$stderr"; false; }
  paused
  up upgrade.failed u-3
  [ "$status" -eq 0 ]
  not paused
}

@test "a run that ends while waiting: the upgrade goes on" {
  fixture 01a16a00-0000-7000-8000-00000000aaa1 working
  ( sleep 2; sed -i.bak 's/"working"/"completed"/' "$RUNS/01a16a00-0000-7000-8000-00000000aaa1/run.json" ) &
  local ender=$!
  AGM_DRAIN_TIMEOUT=30 up upgrade.started u-4
  wait "$ender"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no run working"* ]]
}

@test "after: anfsd restarted when its binary changed and its process is the one before; not when unchanged" {
  # anfsd: a process resume's SIGHUP leaves running
  bash -c 'trap "" HUP; sleep 30' &
  pid=$!
  mkdir -p "$HOME/.local/state/anfs/tools/anfsd"
  echo "$pid" > "$HOME/.local/state/anfs/tools/anfsd/anfsd.pid"
  touch -t 202612200000 "$T/anfsd"
  up upgrade.started u-5
  [ "$status" -eq 0 ]
  up upgrade.completed u-5
  not grep -q 'anfs bus' "$STUB/calls"
  up upgrade.started u-6
  touch -t 202612230000 "$T/anfsd"
  up upgrade.completed u-6
  [ "$status" -eq 0 ]
  grep -qx 'anfs bus restart anfsd' "$STUB/calls"
  [[ "$output" == *"agm: anfsd restarted (it changed)"* ]]
  kill "$pid" 2>/dev/null || true
}

@test "other callbacks and a record of another upgrade are left alone" {
  up package.installed x
  [ "$status" -eq 0 ]
  up upgrade.started u-7
  up upgrade.completed u-8
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"the record is of upgrade u-7, not u-8: left as it is"* ]]
  paused
  [ -f "$REC" ]
}

@test "without anfs/anfsd (no ~/.local/lib/anfsd): neither hook does anything, the upgrade goes on; an older one's is said (anfs-72pd1)" {
  rm "$HOME/.local/lib/anfsd"
  # an anfs/anfsd older than its library (its anfs bus, no lib/anfsd): said, nothing paused
  up upgrade.started u-1
  [ "$status" -eq 0 ] && [[ "$stderr$output" == *"anfs/anfsd is older than agm"*"neither paused nor drained"*"ppm install anfs/anfsd"* ]] || { echo "$stderr$output"; false; }
  not paused && [ ! -e "$REC" ]
  rm "$HOME/.local/bin/anfs-bus"
  up upgrade.started u-1
  [ "$status" -eq 0 ] && [ -z "$stderr$output" ]
  not paused && [ ! -e "$REC" ]
  up upgrade.completed u-1
  [ "$status" -eq 0 ]
  not paused
}
