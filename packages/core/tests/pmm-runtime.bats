#!/usr/bin/env bats
# pmm and the XDG rule (core AGENTS.md, "Where files go"): its sockets are RUNTIME (pmm/ under
# XDG_RUNTIME_DIR on Linux, /tmp/pmm-<uid> on macOS, _PMM_SOCK_DIR over both), and the Host
# entries of running machines are STATE ($ANFS_PMM_STATE_HOME/ssh_config), included from the
# ~/.ssh/config.d/05-pmm.conf core/pmm ships: nothing pmm runs writes into ~/.ssh.
#
# pmm's own suites (packages/pmm/tests) are off until further notice (ROADMAP, 2026-10-19). This
# file is not one of them: it sources the few pmm libraries it needs, boots nothing, and runs with
# anfs's suites. Linux is stubbed (_PMM_HOST_OS); no socket is made.
# Run: bats packages/core/tests/pmm-runtime.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  T="$BATS_TEST_TMPDIR"
  PMM_PKG="$(cd "$BATS_TEST_DIRNAME/../../pmm" && pwd)"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs" lib="$PMM_PKG/home/.local/lib/anfs/tools/pmm" f
  export HOME="$T/home" ANFS_LOG=off
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_PMM_CONFIG_HOME ANFS_PMM_DATA_HOME ANFS_PMM_STATE_HOME ANFS_PMM_CACHE_HOME _PMM_SOCK_DIR _PMM_SSH_CONFIG XDG_RUNTIME_DIR
  mkdir -p "$HOME"
  # shellcheck source=/dev/null
  source "$anfs/paths.sh"; source "$anfs/log.sh"
  CLI_TOOL=pmm
  anfs_tool_paths pmm
  for f in core settings machine interfaces project; do
    # shellcheck source=/dev/null
    source "$lib/$f.sh"
  done
  # the macOS default, the live directory isolation.bats keeps tests from naming: only compared
  # with what sock_dir_default and sock_dir_path print, never made
  printf -v UID_LIVE '/tmp/pmm-%s' "$(id -u)"
  RUN="$T/run"
}

@test "_PMM_SOCK_DIR wins over either default" {
  export _PMM_SOCK_DIR="$T/socks" _PMM_HOST_OS=linux XDG_RUNTIME_DIR="$RUN"
  mkdir -p "$RUN"
  [ "$(sock_dir_path)" = "$T/socks" ]
  _PMM_HOST_OS=darwin
  [ "$(sock_dir_path)" = "$T/socks" ]
}

@test "Linux with XDG_RUNTIME_DIR a directory: the default is pmm/ in it" {
  export _PMM_HOST_OS=linux XDG_RUNTIME_DIR="$RUN"
  mkdir -p "$RUN"
  [ "$(sock_dir_default)" = "$RUN/pmm" ]
  XDG_RUNTIME_DIR="$RUN/"
  [ "$(sock_dir_default)" = "$RUN/pmm" ]
}

@test "Linux without XDG_RUNTIME_DIR, or one that is not a directory, and macOS: /tmp/pmm-<uid>" {
  export _PMM_HOST_OS=linux
  [ "$(sock_dir_default)" = "$UID_LIVE" ]
  export XDG_RUNTIME_DIR="$RUN"            # not made
  [ "$(sock_dir_default)" = "$UID_LIVE" ]
  mkdir -p "$RUN"
  _PMM_HOST_OS=darwin                        # macOS ignores it even when set
  [ "$(sock_dir_default)" = "$UID_LIVE" ]
}

@test "under bats both live defaults are refused, set or defaulted" {
  export _PMM_HOST_OS=linux XDG_RUNTIME_DIR="$RUN"
  mkdir -p "$RUN"
  run sock_dir_path                         # defaulted: $RUN/pmm
  [ "$status" -eq 1 ]
  [[ "$output" == *"refusing $RUN/pmm under a test"* ]]
  _PMM_SOCK_DIR="$RUN/pmm/" run sock_dir_path
  [ "$status" -eq 1 ]
  _PMM_SOCK_DIR="$UID_LIVE" run sock_dir_path
  [ "$status" -eq 1 ]
  [[ "$output" == *"refusing $UID_LIVE under a test"* ]]
  _PMM_HOST_OS=darwin
  unset XDG_RUNTIME_DIR
  run sock_dir_path                         # defaulted: /tmp/pmm-<uid>
  [ "$status" -eq 1 ]
  [ ! -e "$RUN/pmm" ]
}

@test "bin/pmm's ssh config is \$ANFS_PMM_STATE_HOME/ssh_config; core/pmm ships the one Include" {
  grep -qx ': "${_PMM_SSH_CONFIG=$ANFS_PMM_STATE_HOME/ssh_config}"' "$PMM_PKG/home/.local/bin/pmm"
  f="$PMM_PKG/home/.ssh/config.d/05-pmm.conf"
  [ "$(grep -v '^#' "$f" | grep .)" = "Include ~/.local/state/anfs/tools/pmm/ssh_config" ]
}

@test "ssh_config_write writes \$ANFS_PMM_STATE_HOME/ssh_config and nothing under ~/.ssh" {
  _PMM_SSH_CONFIG="$ANFS_PMM_STATE_HOME/ssh_config"
  local r="$ANFS_PMM_STATE_HOME/run/web1"
  mkdir -p "$r"
  # its qemu, as pmm knows a machine's process (mach_pid_own: qemu, with its QMP socket)
  _PMM_SOCK_DIR="$T/s"
  (exec -a "qemu-system-aarch64 -qmp unix:$(mach_sock web1),server=on,wait=off" sleep 60) >/dev/null 2>&1 &
  echo $! > "$r/pid"; echo 2299 > "$r/port"; echo pmm > "$r/user"; echo "$T/key" > "$r/key"
  ssh_config_write
  kill "$(cat "$r/pid")"
  grep -qx "Host web1" "$_PMM_SSH_CONFIG"
  grep -qx "  Port 2299" "$_PMM_SSH_CONFIG"
  [ ! -e "$HOME/.ssh" ]
  # a stopped machine leaves the file with no entry
  echo 999999 > "$r/pid"
  ssh_config_write
  not grep -q "^Host" "$_PMM_SSH_CONFIG"
}
