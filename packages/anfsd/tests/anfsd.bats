#!/usr/bin/env bats
# anfs/anfsd's hooks: the pinned anfsd release fetched into DATA and linked, or ANFS_ANFSD_BIN (one built
# from source) run instead; the service written (after NATS, KillMode=process on Linux) and
# loaded; post_remove unloads and deletes it and the link, keeps STATE. A temp HOME; curl serves
# a fixture release whose sum this file pins (a copy of the package with its own pins.yml);
# launchctl and systemctl are stubs. Never the network, never a real service.
# Run: bats packages/anfsd/tests </dev/null

load ../../core/tests/not
load ../../nats/tests/real

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME FAIL ANFS_ANFSD_BIN \
    ANFS_ANFSD_STATE_HOME ANFS_ANFSD_CONFIG_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_PIN_PLATFORM=linux-amd64 STUB="$T/stub"
  mkdir -p "$HOME/.config/anfs/tools/anfsd" "$STUB/assets" "$T/bin" "$T/core/packages" "$T/fx"
  ln -s "$REPO/packages/anfsd/home/.config/anfs/tools/anfsd/anfsd.env" "$HOME/.config/anfs/tools/anfsd/anfsd.env"
  cp -R "$REPO/packages/anfsd" "$T/core/packages/anfsd"
  ln -s "$REPO/packages/core" "$T/core/packages/core"
  ln -s "$REPO/packages/nats" "$T/core/packages/nats"  # its bus.sh
  PKG="$T/core/packages/anfsd"
  V="$(yq -r .anfsd.version "$PKG/pins.yml")"  # the pinned version, whatever it is: the fixture is named after it
  printf '#!/bin/sh\necho %s\n' "$V" > "$T/fx/anfsd"
  chmod +x "$T/fx/anfsd"
  tar -czf "$STUB/assets/anfsd-$V-linux-amd64.tar.gz" -C "$T/fx" anfsd
  cat > "$T/bin/curl" <<'STUB'
#!/usr/bin/env bash
out="" url=""
while [[ $# -gt 0 ]]; do case "$1" in -o) out="$2"; shift 2 ;; -*) shift ;; *) url="$1"; shift ;; esac; done
echo "$url" >> "$STUB/curl.log"
[[ -f "$STUB/assets/${url##*/}" ]] || exit 22
cp "$STUB/assets/${url##*/}" "$out"
STUB
  for t in launchctl systemctl; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/svc.log"\ncase "$1" in print) exit 113 ;; esac\n[ -z "$FAIL" ]\n' "$t" "$STUB" > "$T/bin/$t"
  done
  # never this machine's linger or sudo (lib/anfs/service.sh turns linger on): linger off, both refuse
  printf '#!/bin/sh\ncase "$*" in *show-user*) echo no ;; *) echo "Access denied" >&2; exit 1 ;; esac\n' > "$T/bin/loginctl"
  printf '#!/bin/sh\necho "sudo: a password is required" >&2\nexit 1\n' > "$T/bin/sudo"
  # ppm list --meta schedule --json: $STUB/schedule.json (none by default): never this machine's ppm
  printf '#!/bin/sh\ncase "$*" in "list --meta schedule --json") cat "$STUB/schedule.json" 2>/dev/null || echo "[]" ;; *) exit 64 ;; esac\n' > "$T/bin/ppm"
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  # the processes the cutover sees (lib/anfs/rpc.sh): none, so a test never ends a real one
  export _ANFS_RPC_PS=true
  PLIST="$HOME/Library/LaunchAgents/io.anfs.anfsd.plist"
  UNIT="$HOME/.config/systemd/user/anfsd.service"
  REL="$HOME/.local/share/anfs/tools/anfsd/$V/anfsd"
}

sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }

# pins.yml with the fixture release's sum
pinned() {
  S="$(sha "$STUB/assets/anfsd-$V-linux-amd64.tar.gz")" yq -i '.anfsd.sha256 = {"linux-amd64": strenv(S)}' "$PKG/pins.yml"
}

hook() {
  _ANFS_LIB_DIR="$REPO/distro/lib/anfs" _PPM_CURRENT_PACKAGE=anfs/anfsd bash -c 'user_message() { printf "msg: %s\n" "$*"; }; ppm_fail() { printf "FAIL: %s\n" "$*"; }
           source "$1/install.sh"; "${@:2}"' _ "$PKG" "$@"
}

teardown() { nats_real_down; }

@test "the packages' handlers on the bus (anfs-1e99h): install publishes each meta.schedule into ppm's bucket and registers its ppm callback; one no longer declared is deleted; remove unregisters" {
  nats_real_up
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/fx/anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  cat > "$STUB/schedule.json" <<'JSON'
[{"package":"anfs/gadget","status":"installed","value":"{\"name\":\"context\",\"every\":\"15m\",\"run\":[\"gadget\",\"gather\",\"--due\"]}"},
 {"package":"anfs/widget","status":"outdated","value":"[{\"every\":\"1h\",\"run\":[\"widget\",\"run\"]}]"},
 {"package":"anfs/gone","status":"available","value":"{\"every\":\"1h\",\"run\":[\"gone\"]}"},
 {"package":"anfs/none","status":"installed","value":""}]
JSON
  _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" != *FAIL* && "$output" != *"not published"* ]] || { echo "$output"; false; }
  [ "$(nats_real_as reader kv get ppm handler.anfs.gadget --raw)" = '{"package":"anfs/gadget","schedule":{"name":"context","every":"15m","run":["gadget","gather","--due"]}}' ]
  [ "$(nats_real_as reader kv get ppm handler.anfs.widget --raw)" = '{"package":"anfs/widget","schedule":[{"every":"1h","run":["widget","run"]}]}' ]
  run nats_real_as reader kv ls ppm
  [ "$(sort <<< "$output" | tr '\n' ' ')" = "handler.anfs.gadget handler.anfs.widget " ]
  [[ "$(cat "$HOME/.local/state/anfs/callbacks/ppm.yml")" == *"anfs/anfsd: anfsd_ppm_changed"* ]]
  # widget removed: ppm's callback deletes its key
  yq -i -p json -o json 'del(.[] | select(.package == "anfs/widget"))' "$STUB/schedule.json"
  run hook anfsd_ppm_changed package.removed anfs/widget
  [ "$status" -eq 0 ]
  run nats_real_as reader kv ls ppm
  [ "$output" = handler.anfs.gadget ]
  _ANFS_SERVICE_OS=linux hook post_remove
  [[ "$(cat "$HOME/.local/state/anfs/callbacks/ppm.yml" 2>/dev/null)" != *anfsd_ppm_changed* ]]
}

@test "the handlers not published when the bus is away: a warning, the install goes on" {
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/fx/anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  printf '%s\n' '[{"package":"anfs/gadget","status":"installed","value":"{\"every\":\"15m\",\"run\":[\"gadget\"]}"}]' > "$STUB/schedule.json"
  _ANFS_SERVICE_OS=linux run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" != *FAIL* && "$output" == *"anfs/gadget's handlers not published to the bus: NATS is not set up here"* ]] || { echo "$output"; false; }
}

@test "the release: fetched by its pinned URL into DATA, linked; the agent runs it (macOS)" {
  pinned
  _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *"msg: anfsd ships the event log to NATS (release)"* ]]
  [ "$(cat "$STUB/curl.log")" = "https://github.com/anfs-io/runtime/releases/download/$V/anfsd-$V-linux-amd64.tar.gz" ]
  [ "$(readlink "$HOME/.local/bin/anfsd")" = "$REL" ]
  [ "$("$HOME/.local/bin/anfsd")" = "$V" ]
  grep -q '<key>Label</key><string>io.anfs.anfsd</string>' "$PLIST"
  tr -d ' \n' < "$PLIST" | grep -q "<array><string>$REL</string><string>run</string></array>"
  grep -q "<key>StandardErrorPath</key><string>$HOME/.local/state/anfs/tools/anfsd/anfsd.log</string>" "$PLIST"
  # normal priority: no background QoS, which its runs (and their tests) would inherit
  not grep -q ProcessType "$PLIST"
  grep -qx "launchctl bootstrap gui/$(id -u) $PLIST" "$STUB/svc.log"
  # the XDG rule: nothing in CONFIG but the linked settings
  [ "$(cd "$HOME/.config" && find . ! -type d | sort | tr '\n' ' ')" = "./anfs/tools/anfsd/anfsd.env " ]
}

@test "Linux: after NATS, KillMode=process, restarted on failure" {
  pinned
  _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" != *FAIL* ]]
  grep -qx 'Requires=anfs-nats.service' "$UNIT"
  grep -qx 'After=anfs-nats.service' "$UNIT"
  grep -qx 'KillMode=process' "$UNIT"
  grep -qx 'Restart=on-failure' "$UNIT"
  grep -qx "ExecStart=$REL run" "$UNIT"
  grep -qx "Environment=\"HOME=$HOME\"" "$UNIT"
  not grep -Eq '^(Nice|CPUSchedulingPolicy|IOSchedulingClass)=' "$UNIT"
}

@test "ANFS_ANFSD_BIN: its path in the unit, the release still fetched when pinned" {
  pinned
  mkdir -p "$HOME/.local/share/anfs/tools/anfsd/dev"
  printf '#!/bin/sh\necho dev\n' > "$HOME/.local/share/anfs/tools/anfsd/dev/anfsd"
  chmod +x "$HOME/.local/share/anfs/tools/anfsd/dev/anfsd"
  printf 'ANFS_ANFSD_BIN=~/.local/share/anfs/tools/anfsd/dev/anfsd\n' > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" == *"msg: anfsd ships the event log to NATS (source)"* ]]
  grep -qx "ExecStart=$HOME/.local/share/anfs/tools/anfsd/dev/anfsd run" "$UNIT"
  [ "$(readlink "$HOME/.local/bin/anfsd")" = "$REL" ]
}

@test "no release pinned: ANFS_ANFSD_BIN is enough; without it the install fails saying how" {
  yq -i '.anfsd.sha256 = {}' "$PKG/pins.yml"
  _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" == *"FAIL: anfsd $V has no sha256 for linux-amd64"*"set ANFS_ANFSD_BIN in ~/.config/anfs/tools/anfsd/anfsd.local.env"* ]]
  [ ! -e "$UNIT" ] && [ ! -s "$STUB/curl.log" ]
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/fx/anfsd" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" != *FAIL* ]]
  [[ "$output" == *"No anfsd release installed"*"runs ANFS_ANFSD_BIN=$T/fx/anfsd"* ]]
  grep -qx "ExecStart=$T/fx/anfsd run" "$UNIT"
  [ ! -e "$HOME/.local/bin/anfsd" ]
  printf 'ANFS_ANFSD_BIN=%s\n' "$T/nothing" > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
  _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" == *"FAIL: ANFS_ANFSD_BIN=$T/nothing is not an executable file"* ]]
}

@test "post_remove: unloaded, the unit and the link gone; STATE kept" {
  pinned
  _ANFS_SERVICE_OS=macos hook post_install
  mkdir -p "$HOME/.local/state/anfs/tools/anfsd" && echo '{}' > "$HOME/.local/state/anfs/tools/anfsd/cursors.json"
  : > "$STUB/svc.log"
  _ANFS_SERVICE_OS=macos run hook post_remove
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/svc.log")" = "launchctl bootout gui/$(id -u)/io.anfs.anfsd" ]
  [ ! -e "$PLIST" ] && [ ! -e "$HOME/.local/bin/anfsd" ]
  [ -f "$HOME/.local/state/anfs/tools/anfsd/cursors.json" ] && [ -x "$REL" ]
}

@test "the real pins: anfs-io/runtime at a v* tag, an archive per platform with anfsd at its root" {
  local p="$REPO/packages/anfsd/pins.yml"
  [ "$(yq -r '.anfsd.repo + " " + .anfsd.asset + " " + .anfsd.bin' "$p")" = \
    "anfs-io/runtime anfsd-{version}-{os}-{arch}.tar.gz anfsd" ]
  [[ "$(yq -r .anfsd.version "$p")" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
  yq -r '.anfsd.sha256[]' "$p" | while read -r s; do [[ "$s" =~ ^[0-9a-f]{64}$ ]]; done
}

@test "anfsd.env names the settings anfsd and anfs bus read" {
  local f="$REPO/packages/anfsd/home/.config/anfs/tools/anfsd/anfsd.env"
  [ "$(sed -nE 's/^#?(ANFS_ANFSD_[A-Z_]+)=.*/\1/p' "$f" | sort | tr '\n' ' ')" = \
    "ANFS_ANFSD_AGM ANFS_ANFSD_BIN ANFS_ANFSD_BREAKER ANFS_ANFSD_CLAUDE_BARE ANFS_ANFSD_DAILY_USD ANFS_ANFSD_DUP_WINDOW ANFS_ANFSD_HOOKS_PORT ANFS_ANFSD_MAX_RUNS ANFS_ANFSD_PODMAN ANFS_ANFSD_RPC ANFS_ANFSD_RPC_MAX ANFS_ANFSD_RPC_PORT ANFS_ANFSD_RUN_EVENTS_MAX ANFS_ANFSD_RUN_UNITS ANFS_ANFSD_SCHEDULE ANFS_ANFSD_SHIP_BURST ANFS_ANFSD_SHIP_RATE ANFS_ANFSD_STAGING_MAX_BYTES ANFS_ANFSD_STREAM_MAX_AGE ANFS_ANFSD_STREAM_MAX_BYTES " ]
}

# An anfsd that serves the toolkit API (anfs-rgori): `anfsd rpc check` says "anfsd rpc: on"
rpc_anfsd() {
  mkdir -p "$HOME/.local/share/anfs/tools/anfsd/dev"
  printf '#!/bin/sh\n[ "$1 $2" = "rpc check" ] && { echo "anfsd rpc: ${RPC_SAYS:-on}"; exit 0; }\necho dev\n' > "$HOME/.local/share/anfs/tools/anfsd/dev/anfsd"
  chmod +x "$HOME/.local/share/anfs/tools/anfsd/dev/anfsd"
  printf 'ANFS_ANFSD_BIN=~/.local/share/anfs/tools/anfsd/dev/anfsd\n' > "$HOME/.config/anfs/tools/anfsd/anfsd.local.env"
}
RPCD="$BATS_TEST_TMPDIR/home/.local/state/anfs/rpc"

@test "resident (macOS): an anfsd that serves the API takes it over: the marker, anfs rpc's agent unloaded and gone" {
  pinned
  rpc_anfsd
  mkdir -p "$HOME/Library/LaunchAgents" && : > "$HOME/Library/LaunchAgents/io.anfs.rpc.plist"
  _ANFS_SERVICE_OS=macos _ANFS_RPC_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [ -f "$RPCD/resident" ] && [ -s "$RPCD/token.read" ] && [ "$(cat "$RPCD/port")" = 47100 ]
  [ ! -e "$HOME/Library/LaunchAgents/io.anfs.rpc.plist" ]
  grep -qx "launchctl bootout gui/$(id -u)/io.anfs.rpc" "$STUB/svc.log"
  not grep -q "bootstrap gui/$(id -u) $HOME/Library/LaunchAgents/io.anfs.rpc.plist" "$STUB/svc.log"
  # post_remove: the marker gone, anfs rpc's agent back and loaded
  : > "$STUB/svc.log"
  _ANFS_SERVICE_OS=macos _ANFS_RPC_OS=macos run hook post_remove
  [ ! -e "$RPCD/resident" ]
  [ -f "$HOME/Library/LaunchAgents/io.anfs.rpc.plist" ]
  grep -qx "launchctl bootstrap gui/$(id -u) $HOME/Library/LaunchAgents/io.anfs.rpc.plist" "$STUB/svc.log"
}

@test "resident (Linux): systemd's two sockets given to anfsd.service (Sockets=), Accept=no" {
  pinned
  rpc_anfsd
  # anfs/core's own socket there before (its per-connection service)
  mkdir -p "$HOME/.config/systemd/user" && : > "$HOME/.config/systemd/user/anfs-rpc.socket"
  _ANFS_SERVICE_OS=linux _ANFS_RPC_OS=linux run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  grep -qx 'Sockets=anfs-rpc.socket anfs-rpc-write.socket' "$UNIT"
  grep -qx 'Service=anfsd.service' "$HOME/.config/systemd/user/anfs-rpc.socket"
  grep -qx 'Accept=no' "$HOME/.config/systemd/user/anfs-rpc-write.socket"
  [ ! -e "$HOME/.config/systemd/user/anfs-rpc@.service" ]
  # the old service's instances stopped before anfsd starts
  [ "$(grep -n 'stop anfs-rpc@\*.service anfs-rpc-write@\*.service' "$STUB/svc.log" | cut -d: -f1)" -lt "$(grep -n 'anfsd.service' "$STUB/svc.log" | head -1 | cut -d: -f1)" ] || { cat "$STUB/svc.log"; return 1; }
  # an anfs bus restart writes the unit again: still Sockets=
  _ANFS_SERVICE_OS=linux _ANFS_LIB_DIR="$REPO/distro/lib/anfs" bash -c 'source "$1/install.sh"; _anfsd_pkg; anfs_bus_anfsd_unit' _ "$PKG"
  grep -qx 'Sockets=anfs-rpc.socket anfs-rpc-write.socket' "$UNIT"
  _ANFS_SERVICE_OS=linux _ANFS_RPC_OS=linux run hook post_remove
  [ ! -e "$RPCD/resident" ]
  grep -qx 'Accept=yes' "$HOME/.config/systemd/user/anfs-rpc.socket"
  [ -f "$HOME/.config/systemd/user/anfs-rpc@.service" ]
}

@test "not resident: an anfsd without the API (an older release), or ANFS_ANFSD_RPC=off, leaves anfs rpc's socket as it is" {
  pinned
  _ANFS_SERVICE_OS=linux _ANFS_RPC_OS=linux run hook post_install
  [ ! -e "$RPCD/resident" ]
  not grep -q '^Sockets=' "$UNIT"
  [ ! -e "$HOME/.config/systemd/user/anfs-rpc.socket" ]
  # resident once, then an anfsd that says off: back to anfs rpc's own
  rpc_anfsd
  _ANFS_SERVICE_OS=linux _ANFS_RPC_OS=linux hook post_install
  [ -f "$RPCD/resident" ]
  RPC_SAYS="off (ANFS_ANFSD_RPC=off)" _ANFS_SERVICE_OS=linux _ANFS_RPC_OS=linux run hook post_install
  [ ! -e "$RPCD/resident" ]
  not grep -q '^Sockets=' "$UNIT"
  grep -qx 'Accept=yes' "$HOME/.config/systemd/user/anfs-rpc.socket"
}
