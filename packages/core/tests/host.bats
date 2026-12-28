#!/usr/bin/env bats
# A job's sandbox never changes the host's services or host-wide resources (anfs-xdfw1): agm's
# dowel (anfs-1v8a2) moves an interactive shell's XDG and ANFS homes into the job and sets
# ANFS_AGM_SANDBOX=<job>, and HOME stays, so a launchd agent, a systemd unit, podman's containers,
# tart's VMs and HOME's links are still the live ones. paths.sh's anfs_host_ok refuses with one
# message; service.sh and rpc.sh call it before every write, load, stop, removal and signal, and
# the host-wide tools before each --changes command (anfs_host_command_ok), -n and the reads
# allowed. Without ANFS_AGM_SANDBOX nothing changes. A temp HOME with every XDG and ANFS home inside;
# launchctl, systemctl, podman and tart are stubs that log what they are asked (never this
# machine's launchd, user manager, engine or VMs).
# Run: bats packages/core/tests/host.bats </dev/null

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  unset "${!ANFS_@}" "${!ANFS_PCM_@}" "${!ANFS_PMM_@}" "${!ANFS_TSM_@}" "${!ANFS_PPM_@}"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_LIB="$LIB" _ANFS_SVC_UNLOAD_WAIT=0 STUB="$T/stub"
  mkdir -p "$HOME/.config/anfs" "$STUB" "$T/bin" "$T/run"
  # the machine's list, empty: the suite leaves no tool's own (setup_suite), and ppm wants one
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  local t
  for t in launchctl systemctl podman tart tailscale brew; do
    printf '#!/bin/sh\necho "%s $*" >> "$STUB/calls.log"\n' "$t" > "$T/bin/$t"
  done
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$REPO/distro/bin:$PATH"
  SB="job sandbox-guard's sandbox"
  # this HOME is the user's own, as a sandbox's is (paths.sh's _anfs_home_own)
  export _ANFS_UNIT_USER_HOME="$HOME"
}

# lib/anfs's service.sh in a shell, <code> run with a spec for io.anfs.demo (anfs-demo.service)
svc() {
  bash -c 'source "$1/paths.sh"; source "$1/service.sh"
    declare -A S=([label]=io.anfs.demo [unit]=anfs-demo.service [by]=anfs/demo [desc]=demo [log]=/dev/null [every]=60)
    eval "$2"' _ "$LIB" "$1"
}

calls() { cat "$STUB/calls.log" 2>/dev/null || true; }

@test "anfs_host_ok: outside a sandbox yes, silent; in one no, naming the job, the live one and tailor" {
  run --separate-stderr bash -c 'source "$1/paths.sh"; anfs_host_ok io.anfs.ui' _ "$LIB"
  [ "$status" -eq 0 ] && [ -z "$output$stderr" ]
  ANFS_AGM_SANDBOX=sandbox-guard run --separate-stderr bash -c 'source "$1/paths.sh"; anfs_host_ok io.anfs.ui' _ "$LIB"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"io.anfs.ui left alone"* && "$stderr" == *"$SB"* && "$stderr" == *"the live one"* ]]
  [[ "$stderr" == *"tailor (anfs-f0rz0"* && "$stderr" == *"ports by the job's number"* ]]
  [ "$(grep -c . <<< "$stderr")" -eq 1 ]
  # a HOME of its own (a test's, under a harness a sandboxed shell started) is no sandbox's
  ANFS_AGM_SANDBOX=sandbox-guard _ANFS_UNIT_USER_HOME="$T/elsewhere" run --separate-stderr bash -c 'source "$1/paths.sh"; anfs_host_ok io.anfs.ui' _ "$LIB"
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
}

@test "anfs_bus_ok: outside a sandbox yes, silent; in one no, in one line naming the job and why anfsd would not see it (anfs-1e99h Q11)" {
  run --separate-stderr bash -c 'source "$1/paths.sh"; anfs_bus_ok "agm dispatch pause"' _ "$LIB"
  [ "$status" -eq 0 ] && [ -z "$output$stderr" ]
  ANFS_AGM_SANDBOX=sandbox-guard run --separate-stderr bash -c 'source "$1/paths.sh"; anfs_bus_ok "agm dispatch pause"' _ "$LIB"
  [ "$status" -eq 1 ]
  [[ "$stderr" == "anfs: agm dispatch pause refused: this shell is in $SB, whose event log and bus are the job's, so the host's anfsd would never see it; leave the job first (cd)" ]] || { echo "$stderr"; false; }
  ANFS_AGM_SANDBOX=sandbox-guard _ANFS_UNIT_USER_HOME="$T/elsewhere" run --separate-stderr bash -c 'source "$1/paths.sh"; anfs_bus_ok "agm dispatch pause"' _ "$LIB"
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
}

@test "service.sh (macOS): in a sandbox no write, load, stop, remove, signal or restart; the state is read" {
  export _ANFS_SERVICE_OS=macos ANFS_AGM_SANDBOX=sandbox-guard
  local f="$HOME/Library/LaunchAgents/io.anfs.demo.plist" fn
  run svc 'anfs_service_write S /bin/demo'
  [ "$status" -eq 1 ] && [[ "$output" == *"io.anfs.demo left alone"*"$SB"* ]]
  [ ! -e "$f" ]
  mkdir -p "${f%/*}"; echo live > "$f"
  for fn in anfs_service_load anfs_service_stop anfs_service_remove "anfs_service_kill S HUP #" anfs_timer_load anfs_timer_remove "anfs_timer_write S /bin/demo #"; do
    run svc "$fn S"
    [ "$status" -eq 1 ] || { echo "$fn: $status"; false; }
    [[ "$output" == *"io.anfs.demo left alone"* ]]
  done
  run svc 'anfs_service_restart S'
  [ "$status" -eq 2 ] && [[ "$output" == *"io.anfs.demo left alone"* ]]
  [ "$(cat "$f")" = live ]
  [ -z "$(calls)" ]
  run svc 'anfs_service_state S; echo "$REPLY"'
  [ "$status" -eq 0 ] && [[ "$output" == loaded* ]]
  [[ "$(calls)" == "launchctl print gui/"*"/io.anfs.demo" ]]
}

@test "service.sh (Linux): in a sandbox no unit or timer written, nothing asked of systemctl but its state" {
  export _ANFS_SERVICE_OS=linux ANFS_AGM_SANDBOX=sandbox-guard
  run svc 'anfs_service_write S /bin/demo'
  [ "$status" -eq 1 ] && [[ "$output" == *"anfs-demo.service left alone"* ]]
  run svc 'anfs_timer_write S /bin/demo'
  [ "$status" -eq 1 ]
  [ ! -e "$XDG_CONFIG_HOME/systemd/user/anfs-demo.service" ] && [ ! -e "$XDG_CONFIG_HOME/systemd/user/anfs-demo.timer" ]
  mkdir -p "$XDG_CONFIG_HOME/systemd/user"; echo live > "$XDG_CONFIG_HOME/systemd/user/anfs-demo.service"
  run svc 'anfs_service_load S'
  [ "$status" -eq 1 ]
  run svc 'anfs_service_remove S'
  [ "$status" -eq 1 ] && [ -f "$XDG_CONFIG_HOME/systemd/user/anfs-demo.service" ]
  [ -z "$(calls)" ]
  run svc 'anfs_service_state S; echo "$REPLY"'
  [ "$status" -eq 0 ]
  [[ "$(calls)" == "systemctl --user show"* ]]
}

@test "service.sh: without ANFS_AGM_SANDBOX, or with it in a HOME of its own (a test's), the same calls write and load as before" {
  export _ANFS_SERVICE_OS=macos
  local f="$HOME/Library/LaunchAgents/io.anfs.demo.plist"
  run svc 'anfs_service_write S /bin/demo && anfs_service_load S && anfs_service_stop S'
  [ "$status" -eq 0 ] && [ -f "$f" ]
  [[ "$(calls)" == *"launchctl bootstrap gui/$(id -u) $f"* && "$(calls)" == *"launchctl bootout gui/"*"/io.anfs.demo"* ]]
  run svc 'anfs_service_remove S'
  [ "$status" -eq 0 ] && [ ! -e "$f" ]
  rm -f "$STUB/calls.log"
  ANFS_AGM_SANDBOX=sandbox-guard _ANFS_UNIT_USER_HOME="$T/elsewhere" run svc 'anfs_service_write S /bin/demo && anfs_service_load S'
  [ "$status" -eq 0 ] && [ -f "$f" ]
  [[ "$(calls)" == *"launchctl bootstrap gui/$(id -u) $f"* ]] || { calls; false; }
}

@test "rpc.sh: in a sandbox the toolkit API's socket is neither written, loaded nor removed" {
  export _ANFS_RPC_OS=macos ANFS_AGM_SANDBOX=sandbox-guard
  local f="$HOME/Library/LaunchAgents/io.anfs.rpc.plist"
  run bash -c 'source "$1/paths.sh"; source "$1/rpc.sh"; anfs_rpc_socket_install' _ "$LIB"
  [ "$status" -eq 1 ] && [[ "$output" == *"io.anfs.rpc left alone"*"$SB"* ]]
  [ ! -e "$f" ]
  mkdir -p "${f%/*}"; echo live > "$f"
  run bash -c 'source "$1/paths.sh"; source "$1/rpc.sh"; anfs_rpc_socket_remove' _ "$LIB"
  [ "$status" -eq 1 ] && [ "$(cat "$f")" = live ]
  [ -z "$(calls)" ]
  unset ANFS_AGM_SANDBOX
  run bash -c 'source "$1/paths.sh"; source "$1/rpc.sh"; anfs_rpc_socket_remove' _ "$LIB"
  [ "$status" -eq 0 ] && [ ! -e "$f" ]
}

@test "anfs: implode and service restart refused in a sandbox, their -n and service list go on" {
  export _ANFS_SERVICE_OS=macos ANFS_AGM_SANDBOX=sandbox-guard
  run anfs implode -y </dev/null
  [ "$status" -eq 1 ] && [[ "$output" == *"anfs implode left alone"*"$SB"* ]]
  run anfs service restart demo </dev/null
  [ "$status" -eq 1 ] && [[ "$output" == *"anfs service restart left alone"* ]]
  run anfs service list </dev/null
  [ "$status" -eq 0 ]
  run anfs implode -n </dev/null
  [[ "$output" != *"left alone"* ]]
  [ -z "$(calls)" ]
}

@test "ppm: install, remove and implode refused in a sandbox; list and install -n go on" {
  export ANFS_AGM_SANDBOX=sandbox-guard
  local c
  for c in "install anfs/demo" "remove anfs/demo" "upgrade" "implode -y" "file adopt anfs/demo $HOME/x"; do
    run ppm $c </dev/null
    [ "$status" -eq 1 ] || { echo "ppm $c: $status: $output"; false; }
    [[ "$output" == *"ppm ${c%% *}"*"left alone"*"$SB"* ]]
  done
  run ppm list </dev/null
  [[ "$output" != *"left alone"* ]]
  run ppm install -n anfs/demo </dev/null
  [[ "$output" != *"left alone"* ]]
  [ -z "$(calls)" ]
}

@test "pcm: every change refused in a sandbox (podman is the host's); list, ps and up -n go on" {
  export ANFS_AGM_SANDBOX=sandbox-guard ANFS_PCM_LIB_HOME="$REPO/packages/pcm/home/.local/lib/anfs/tools/pcm"
  export PATH="$REPO/packages/pcm/home/.local/bin:$PATH"
  local c
  for c in "up demo" "down demo" "install demo" "remove demo" "reset demo" "upgrade demo" "implode -y"; do
    run pcm $c </dev/null
    [ "$status" -eq 1 ] || { echo "pcm $c: $status: $output"; false; }
    [[ "$output" == *"pcm ${c%% *} left alone"*"$SB"* ]]
  done
  [ -z "$(calls)" ]
  run pcm list </dev/null
  [[ "$output" != *"left alone"* ]]
  run pcm up -n demo </dev/null
  [[ "$output" != *"left alone"* ]]
  unset ANFS_AGM_SANDBOX
  run pcm up demo </dev/null
  [[ "$output" != *"left alone"* ]]
}

@test "anfs ui and anfs bus: up, down, restart, reload refused in a sandbox, nothing asked of launchd" {
  export _ANFS_SERVICE_OS=macos ANFS_AGM_SANDBOX=sandbox-guard ANFS_UI_PORT=1 _ANFS_UI_UP_TIMEOUT=1
  export PATH="$REPO/packages/ui/home/.local/bin:$REPO/packages/anfsd/home/.local/bin:$PATH"
  mkdir -p "$HOME/Library/LaunchAgents"; echo live > "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
  local c
  for c in up down restart; do
    run anfs-ui $c </dev/null
    [ "$status" -eq 1 ] || { echo "ui $c: $status: $output"; false; }
    [[ "$output" == *"anfs ui $c left alone"*"$SB"* ]]
    run anfs-bus $c </dev/null
    [ "$status" -eq 1 ] && [[ "$output" == *"anfs bus $c left alone"* ]]
  done
  run anfs-bus reload </dev/null
  [ "$status" -eq 1 ] && [[ "$output" == *"anfs bus reload left alone"* ]]
  [ "$(cat "$HOME/Library/LaunchAgents/io.anfs.ui.plist")" = live ]
  [ -z "$(calls)" ]
  run anfs-ui up -n </dev/null
  [ "$status" -eq 0 ] && [[ "$output" == *"would load"* ]]
  run anfs-ui status </dev/null
  [[ "$output" != *"left alone"* && "$output" == *io.anfs.ui* ]]
}

@test "tsm: node join and apply refused in a sandbox (the tailnet's node is the host's)" {
  export ANFS_AGM_SANDBOX=sandbox-guard PATH="$REPO/packages/tsm/home/.local/bin:$PATH"
  local c
  for c in "node join" "node apply" "serve apply"; do
    run tsm $c </dev/null
    [ "$status" -eq 1 ] || { echo "tsm $c: $status: $output"; false; }
    [[ "$output" == *"tsm ${c#node } left alone"*"$SB"* ]]
  done
  [ -z "$(calls)" ]
}

@test "pmm: tart's changes, the host's networks and implode refused in a sandbox; tart's reads go on" {
  export ANFS_AGM_SANDBOX=sandbox-guard ANFS_PMM_LIB_HOME="$REPO/packages/pmm/home/.local/lib/anfs/tools/pmm" _PMM_SOCK_DIR="$T/pmm-sock"
  export PATH="$REPO/packages/pmm/home/.local/bin:$PATH"
  run bash -c 'source "$1/paths.sh"; source "$2/tart.sh"; tart list --quiet; tart clone a b; echo after' _ "$LIB" "$ANFS_PMM_LIB_HOME"
  [ "$status" -eq 1 ] && [[ "$output" == *"tart clone"*"left alone"*"$SB"* && "$output" != *after* ]]
  [ "$(calls)" = "tart list --quiet" ]
  run bash -c 'source "$1/paths.sh"; source "$2/tart.sh"; _tart_run pmm-demo /dev/null' _ "$LIB" "$ANFS_PMM_LIB_HOME"
  [ "$status" -eq 1 ] && [[ "$output" == *"tart run pmm-demo"*"left alone"* ]]
  [ "$(calls)" = "tart list --quiet" ]
  local c
  for c in "network create demo" "network remove demo" "implode -y"; do
    run pmm $c </dev/null
    [ "$status" -eq 1 ] || { echo "pmm $c: $status: $output"; false; }
    [[ "$output" == *"pmm ${c% *} left alone"* || "$output" == *"pmm $c left alone"* ]]
  done
  unset ANFS_AGM_SANDBOX
  run bash -c 'source "$1/paths.sh"; source "$2/tart.sh"; tart clone a b' _ "$LIB" "$ANFS_PMM_LIB_HOME"
  [ "$status" -eq 0 ] && [[ "$(calls)" == *"tart clone a b"* ]]
}
