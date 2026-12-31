#!/usr/bin/env bats
# pmm down and a machine's pid (anfs-epnzw, rws/technical's 2638d7e7): a recorded pid is the
# machine only when it is the machine's own hypervisor process (qemu with its QMP socket, tart
# with its VM) and was written since this host booted; anything else is a stale record, removed
# and never signalled. The machines' processes are fakes (a sleep named for qemu or tart, exec -a);
# nothing boots.
# Run: ANFS_TESTS_PMM_PCM=1 timeout 300 bats packages/pmm/tests/down.bats </dev/null
load helper

setup() {
  setup_pmm
  fake_build deb
  PIDS=()
}

teardown() {
  local p
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
  return 0
}

# A process of this account that lives until the test ends; <argv0> is what ps shows as its
# command (a sleep's own, or one named for a hypervisor). Sets P. Usage: proc [argv0...]
proc() {
  if [[ $# -eq 0 ]]; then sleep 300 >/dev/null 2>&1 &
  else (exec -a "$*" sleep 300) >/dev/null 2>&1 &
  fi
  P=$!
  PIDS+=("$P")
  sleep 0.2
}

# <name>'s record says it runs as pid <pid> on <backend> (default qemu), written now
record() {
  local r
  r=$(run_dir "$1")
  mkdir -p "$r"
  echo "$2" > "$r/pid"
  echo "${3:-qemu}" > "$r/backend"
  echo 42399 > "$r/port"
}

made() { run cli_run run deb --name "$1" --no-start; [ "$status" -eq 0 ]; }

@test "a recorded pid that is another process of this account: stale, the record gone, the machine stopped, down signals nothing" {
  made web1
  proc
  record web1 "$P"
  not mach_running web1
  [ ! -e "$(run_dir web1)" ]
  [ "$(mach_state web1)" = stopped ]
  kill -0 "$P"
  # down, with a stop that would end it: nothing is signalled
  record web1 "$P"
  qemu_stop() { echo "qemu_stop $*" >> "$PMM_CALLS"; kill "$1"; }
  run cli_run down web1
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"web1 is not running"* ]]
  kill -0 "$P"
  not grep -q qemu_stop "$PMM_CALLS"
  # pmm ps and list say the same
  record web1 "$P"
  run cli_run ps
  [[ "$output" != *web1* ]]
  kill -0 "$P"
}

@test "the machine's own qemu (its QMP socket in its arguments) is running; a qemu of another machine is not" {
  made web1
  made web2
  proc qemu-system-aarch64 -qmp "unix:$(mach_sock web1),server=on,wait=off"
  record web1 "$P"
  mach_running web1
  [ "$(mach_state web1)" = running ]
  # web2's record with web1's qemu: not web2's
  record web2 "$P"
  not mach_running web2
  [ ! -e "$(run_dir web2)" ]
  mach_running web1
  # a process that names the machine but is no hypervisor
  proc vim "$(mach_sock web2)"
  record web2 "$P"
  not mach_running web2
  kill -0 "$P"
}

@test "a pid file older than this boot is stale, even when its pid is the machine's qemu now" {
  made web1
  proc qemu-system-aarch64 -qmp "unix:$(mach_sock web1),server=on,wait=off"
  record web1 "$P"
  _PMM_BOOT_TIME=$(( $(date +%s) - 60 )) mach_running web1
  _PMM_BOOT_TIME=$(( $(date +%s) + 60 )) run mach_running web1
  [ "$status" -ne 0 ]
  [ ! -e "$(run_dir web1)" ]
  kill -0 "$P"
}

@test "this host's boot time: macOS's kern.boottime, Linux's btime, as seconds" {
  unset _PMM_BOOT_TIME
  run host_boot_time
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^[0-9]+$ ]]
  (( output <= $(date +%s) ))
  : > "$T/f"
  [[ "$(file_mtime "$T/f")" =~ ^[0-9]+$ ]]
}

@test "tart: the machine's own tart run (its VM named) is running; another VM's tart is not" {
  fake_tart_build mac
  run cli_run run mac --name m1 --no-start
  [ "$status" -eq 0 ]
  proc tart run --no-graphics "$(tart_vm m1)"
  record m1 "$P" tart
  mach_running m1
  proc tart run --no-graphics "$(tart_vm m1)-snap-x"
  record m1 "$P" tart
  not mach_running m1
  kill -0 "$P"
}
