#!/usr/bin/env bats
# The toolkit API's socket (units/toolkit-api/02-socket): core/anfs's post_install writes and
# loads a launchd agent (macOS) or two systemd user sockets (Linux); post_remove and anfs implode
# unload and delete them. A temp $HOME; launchctl and systemctl are stubs that log their argv:
# nothing here loads a unit or listens. The platform is _ANFS_RPC_OS.
# Run: bats packages/core/tests/socket.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  PKG="$REPO/packages/core"
  export HOME="$BATS_TEST_TMPDIR/home"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$tools"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  CALLS="$BATS_TEST_TMPDIR/svc.calls"
  : > "$CALLS"
  # FAIL=1: the stub fails (no GUI session, no user manager)
  for t in launchctl systemctl; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\n[ -z "$FAIL" ]\n' "$t" "$CALLS" > "$tools/$t"
    chmod +x "$tools/$t"
  done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFS_RPC_PORT FAIL
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1
  printf '# Your anfs sources\nsources:\n' > "$HOME/.config/anfs/sources.yml"
  # the processes anfs rpc's cutover sees (lib/anfs/rpc.sh's _ANFS_RPC_PS): this file's lines,
  # none by default, so a test never ends a real process
  PS="$BATS_TEST_TMPDIR/ps"
  : > "$PS"
  printf '#!/bin/sh\ncat "%s"\n' "$PS" > "$tools/ps-stub"
  chmod +x "$tools/ps-stub"
  export _ANFS_RPC_PS="$tools/ps-stub"
  RPC="$HOME/.local/state/anfs/rpc"
  PLIST="$HOME/Library/LaunchAgents/io.anfs.rpc.plist"
  UNITS="$HOME/.config/systemd/user"
}

# Run one of core/anfs's hooks, as ppm does: install.sh sourced in a subshell, user_message given
hook() { _ANFS_LIB_DIR="$REPO/distro/lib/anfs" bash -c 'user_message() { printf "%s" "$@"; echo; }; source "$1/install.sh"; "$2"' _ "$PKG" "$1"; }

mode() { stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"; }

@test "macOS post_install: the agent on 127.0.0.1:47100, inetd mode, anfs rpc --token; loaded" {
  _ANFS_RPC_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"127.0.0.1:47100"* ]]
  [ -f "$PLIST" ]
  ! command -v plutil >/dev/null || plutil -lint "$PLIST"
  grep -q '<key>Label</key><string>io.anfs.rpc</string>' "$PLIST"
  grep -q "<string>$REPO/distro/bin/anfs</string>" "$PLIST"
  tr -d ' \n' < "$PLIST" | grep -q '<string>rpc</string><string>--token</string></array>'
  grep -q '<key>SockNodeName</key><string>127.0.0.1</string>' "$PLIST"
  grep -q '<key>SockServiceName</key><string>47100</string>' "$PLIST"
  tr -d ' \n' < "$PLIST" | grep -q '<key>inetdCompatibility</key><dict><key>Wait</key><false/></dict>'
  # the fixed service PATH (anfs_service_path, anfs-k61py), never the installing shell's
  grep -q "<key>PATH</key><string>[^<]*:/usr/bin:/bin:/usr/sbin:/sbin</string>" "$PLIST"
  ! grep -q "<key>PATH</key><string>[^<]*$BATS_TEST_TMPDIR/tools" "$PLIST" || false
  [ "$(cat "$CALLS")" = "launchctl bootstrap gui/$(id -u) $PLIST" ]
  [ "$(cat "$RPC/port")" = 47100 ]
  [ ! -e "$UNITS" ]
}

@test "the tokens: one per grant, 64 hex, 0600 in a 0700 dir; a reinstall keeps them" {
  _ANFS_RPC_OS=macos hook post_install
  local r w
  r=$(cat "$RPC/token.read") w=$(cat "$RPC/token.write")
  [[ "$r" =~ ^[0-9a-f]{64}$ && "$w" =~ ^[0-9a-f]{64}$ && "$r" != "$w" ]]
  [ "$(mode "$RPC/token.read")" = 600 ] && [ "$(mode "$RPC/token.write")" = 600 ] && [ "$(mode "$RPC")" = 700 ]
  # ppm install --reinstall: post_remove, then post_install
  : > "$CALLS"
  _ANFS_RPC_OS=macos hook post_remove
  _ANFS_RPC_OS=macos hook post_install
  [ "$(cat "$RPC/token.read")" = "$r" ] && [ "$(cat "$RPC/token.write")" = "$w" ]
  [ "$(sed -n 1p "$CALLS")" = "launchctl bootout gui/$(id -u)/io.anfs.rpc" ]
  [ "$(sed -n 2p "$CALLS")" = "launchctl bootstrap gui/$(id -u) $PLIST" ]
}

@test "ANFS_RPC_PORT: the port the agent listens on, recorded for pcm" {
  _ANFS_RPC_OS=macos ANFS_RPC_PORT=47999 hook post_install
  grep -q '<key>SockServiceName</key><string>47999</string>' "$PLIST"
  [ "$(cat "$RPC/port")" = 47999 ]
}

@test "macOS: launchctl fails (no GUI session): the install goes on, with a warning" {
  FAIL=1 _ANFS_RPC_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"could not load io.anfs.rpc"* ]]
  [ -f "$PLIST" ]
}

@test "macOS post_remove: unloaded and deleted; the tokens stay" {
  _ANFS_RPC_OS=macos hook post_install
  : > "$CALLS"
  _ANFS_RPC_OS=macos run hook post_remove
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "launchctl bootout gui/$(id -u)/io.anfs.rpc" ]
  [ ! -e "$PLIST" ]
  [ -s "$RPC/token.read" ]
}

@test "remove with no plist in this HOME never calls launchctl (the label is per user, not per HOME)" {
  _ANFS_RPC_OS=macos run hook post_remove
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "Linux post_install: two sockets, Accept=yes, 0600, each starting anfs rpc with its grant; enabled" {
  _ANFS_RPC_OS=linux run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"rpc.sock (read) and rpc-write.sock (write)"* ]]
  [ "$(ls "$UNITS" | sort | tr '\n' ' ')" = "anfs-rpc-write.socket anfs-rpc-write@.service anfs-rpc.socket anfs-rpc@.service " ]
  grep -qx 'ListenStream=%t/anfs/rpc.sock' "$UNITS/anfs-rpc.socket"
  grep -qx 'ListenStream=%t/anfs/rpc-write.sock' "$UNITS/anfs-rpc-write.socket"
  for u in anfs-rpc anfs-rpc-write; do
    grep -qx 'Accept=yes' "$UNITS/$u.socket"
    grep -qx 'SocketMode=0600' "$UNITS/$u.socket"
    grep -qx 'StandardInput=socket' "$UNITS/$u@.service"
    grep -qx 'StandardOutput=socket' "$UNITS/$u@.service"
  done
  grep -qx "ExecStart=$REPO/distro/bin/anfs rpc --grant read" "$UNITS/anfs-rpc@.service"
  grep -qx "ExecStart=$REPO/distro/bin/anfs rpc --grant write" "$UNITS/anfs-rpc-write@.service"
  [ "$(cat "$CALLS")" = "systemctl --user daemon-reload
systemctl --user enable --now anfs-rpc.socket anfs-rpc-write.socket" ]
  [ ! -e "$PLIST" ]
}

@test "Linux post_remove: disabled, the units deleted, the dirs it made gone" {
  _ANFS_RPC_OS=linux hook post_install
  : > "$CALLS"
  _ANFS_RPC_OS=linux run hook post_remove
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "systemctl --user disable --now anfs-rpc.socket anfs-rpc-write.socket
systemctl --user daemon-reload" ]
  [ ! -e "$HOME/.config/systemd" ]
}

@test "Linux post_remove: the empty .wants dirs enable made go too; one holding another unit's link stays" {
  _ANFS_RPC_OS=linux hook post_install
  # what systemctl enable makes (the stub does not)
  mkdir -p "$UNITS/sockets.target.wants" "$UNITS/default.target.wants"
  _ANFS_RPC_OS=linux run hook post_remove
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/systemd" ] || { find "$HOME/.config/systemd"; return 1; }

  _ANFS_RPC_OS=linux hook post_install
  mkdir -p "$UNITS/sockets.target.wants" "$UNITS/default.target.wants"
  ln -s /usr/lib/systemd/user/podman.socket "$UNITS/sockets.target.wants/podman.socket"
  _ANFS_RPC_OS=linux run hook post_remove
  [ "$status" -eq 0 ]
  [ -L "$UNITS/sockets.target.wants/podman.socket" ]
  [ ! -e "$UNITS/default.target.wants" ]
  [ ! -e "$UNITS/anfs-rpc.socket" ]
}

@test "Linux: no user manager: the install goes on, with a warning" {
  FAIL=1 _ANFS_RPC_OS=linux run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"could not enable anfs-rpc.socket"* ]]
}

@test "anfs implode: the socket unloaded and deleted before anything else, the tokens with it" {
  _ANFS_RPC_OS=macos hook post_install
  : > "$CALLS"
  _ANFS_RPC_OS=macos run "$HOME/.local/bin/anfs" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "${lines[1]}" == *"the toolkit API's socket"* ]]
  [ "$(cat "$CALLS")" = "launchctl bootout gui/$(id -u)/io.anfs.rpc" ]
  [ ! -e "$PLIST" ] && [ ! -e "$RPC" ]
}

@test "anfs implode on Linux: the sockets disabled and deleted" {
  _ANFS_RPC_OS=linux hook post_install
  : > "$CALLS"
  _ANFS_RPC_OS=linux run "$HOME/.local/bin/anfs" implode -y </dev/null
  [ "$status" -eq 0 ]
  grep -q 'disable --now anfs-rpc.socket anfs-rpc-write.socket' "$CALLS"
  [ ! -e "$UNITS" ] && [ ! -e "$RPC" ]
}

# Resident (anfs-rgori): anfs/anfsd's marker, $ANFS_STATE_HOME/rpc/resident, says anfsd serves the API
resident() { mkdir -p "$RPC"; : > "$RPC/resident"; }

@test "resident, macOS: no agent of anfs's own (the one there unloaded and deleted); the tokens and the port kept for anfsd" {
  _ANFS_RPC_OS=macos hook post_install
  [ -f "$PLIST" ]
  resident
  : > "$CALLS"
  _ANFS_RPC_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"127.0.0.1:47100 (anfsd's: anfs/anfsd serves it)"* ]] || { echo "$output"; return 1; }
  [ "$(cat "$CALLS")" = "launchctl bootout gui/$(id -u)/io.anfs.rpc" ]
  [ ! -e "$PLIST" ]
  [ -s "$RPC/token.read" ] && [ -s "$RPC/token.write" ] && [ "$(cat "$RPC/port")" = 47100 ]
  # again: nothing loaded, nothing to unload
  : > "$CALLS"
  _ANFS_RPC_OS=macos hook post_install
  [ ! -s "$CALLS" ]
}

@test "resident, Linux: the two sockets anfsd's (Accept=no, Service=anfsd.service, a name per grant), no per-connection service" {
  _ANFS_RPC_OS=linux hook post_install
  resident
  : > "$CALLS"
  _ANFS_RPC_OS=linux run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"rpc-write.sock (write) (anfsd's: anfs/anfsd serves it)"* ]] || { echo "$output"; return 1; }
  [ "$(ls "$UNITS" | sort | tr '\n' ' ')" = "anfs-rpc-write.socket anfs-rpc.socket " ]
  grep -qx 'ListenStream=%t/anfs/rpc.sock' "$UNITS/anfs-rpc.socket"
  for u in anfs-rpc anfs-rpc-write; do
    grep -qx 'Accept=no' "$UNITS/$u.socket"
    grep -qx 'Service=anfsd.service' "$UNITS/$u.socket"
    grep -qx 'SocketMode=0600' "$UNITS/$u.socket"
    ! grep -q 'Accept=yes' "$UNITS/$u.socket"
  done
  grep -qx 'FileDescriptorName=rpc-read' "$UNITS/anfs-rpc.socket"
  grep -qx 'FileDescriptorName=rpc-write' "$UNITS/anfs-rpc-write.socket"
  # the old service's instances (a client's kept connection) stopped with their cgroups
  [ "$(cat "$CALLS")" = "systemctl --user disable --now anfs-rpc.socket anfs-rpc-write.socket
systemctl --user stop anfs-rpc@*.service anfs-rpc-write@*.service
systemctl --user daemon-reload
systemctl --user enable --now anfs-rpc.socket anfs-rpc-write.socket" ]
}

@test "resident: post_remove of anfs/core still unloads and deletes everything" {
  resident
  _ANFS_RPC_OS=linux hook post_install
  : > "$CALLS"
  _ANFS_RPC_OS=linux run hook post_remove
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/systemd" ]
}

# a process of its own (reparented, so it is reaped when it ends), its pid
detached() { ( "$@" >/dev/null 2>&1 </dev/null & echo $! ) ; }
alive() { local s; s=$(ps -o stat= -p "$1" 2>/dev/null) && [[ "$s" != Z* ]]; }

@test "resident, macOS: the old agent's instances still serving a kept connection end (and what runs under them), so the port is anfsd's" {
  _ANFS_RPC_OS=macos hook post_install
  local inst child stubborn other
  inst=$(detached sleep 60)
  child=$(detached sleep 60)
  stubborn=$(detached bash -c 'trap "" TERM; while :; do sleep 1; done')
  other=$(detached sleep 60)
  # an instance, a tool under it, one that ignores TERM; anfsd's fallback (--grant) and another
  # install's instance are not the old agent's
  printf '%s 1 /opt/homebrew/bin/bash %s rpc --token\n%s %s sleep 60\n%s 1 bash %s rpc --token\n%s 1 bash %s rpc --grant read\n1 0 /sbin/launchd\n' \
    "$inst" "$REPO/distro/bin/anfs" "$child" "$inst" "$stubborn" "$REPO/distro/bin/anfs" "$other" "$REPO/distro/bin/anfs" > "$PS"
  printf '%s 1 bash /elsewhere/bin/anfs rpc --token\n' "$other" >> "$PS"
  resident
  _ANFS_RPC_END_WAIT=1 _ANFS_RPC_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" == *"ending 3 process(es) of anfs rpc's own socket"* ]] || { echo "$output"; return 1; }
  sleep 0.2
  ! alive "$inst" && ! alive "$child" && ! alive "$stubborn" || { ps -o pid,stat,command -p "$inst,$child,$stubborn"; return 1; }
  alive "$other"
  kill "$other"
  # not resident, or no agent of this HOME's: never looked for
  _ANFS_RPC_OS=macos run hook post_install
  [[ "$output" != *ending* ]]
}

@test "not resident: the old agent's instances are left alone (a reinstall of anfs/core)" {
  _ANFS_RPC_OS=macos hook post_install
  local inst
  inst=$(detached sleep 60)
  printf '%s 1 bash %s rpc --token\n' "$inst" "$REPO/distro/bin/anfs" > "$PS"
  _ANFS_RPC_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  alive "$inst"
  kill "$inst"
}
