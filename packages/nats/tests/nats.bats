#!/usr/bin/env bats
# anfs/nats's hooks (lib/anfs/{pins,service}.sh, its own lib/anfs.d/nats/bus.sh): the pinned nats-server and nats CLI fetched
# into DATA and linked, ~/.local/state/anfs/tools/nats rendered (users, server.conf, port), the service
# written and loaded; post_remove unloads and deletes it and the links, keeps STATE. A temp HOME;
# curl serves fixture archives whose sums this file pins (a copy of the package with its own
# pins.yml); launchctl and systemctl are stubs that log their argv. Never the network, never a
# real service. _ANFS_SERVICE_OS picks the platform, _ANFS_PIN_PLATFORM the release's.
# Run: bats packages/nats/tests </dev/null

load ../../core/tests/not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME FAIL \
    ANFS_NATS_PORT ANFS_NATS_HTTP_PORT ANFS_NATS_MAX_FILE ANFS_NATS_MAX_MEM ANFS_NATS_STATE_HOME ANFS_NATS_CONFIG_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_PIN_PLATFORM=darwin-arm64 STUB="$T/stub"
  mkdir -p "$HOME/.config/anfs/tools/nats" "$STUB/assets" "$T/bin" "$T/core/packages"
  ln -s "$REPO/packages/nats/home/.config/anfs/tools/nats/nats.env" "$HOME/.config/anfs/tools/nats/nats.env"
  # the package, beside anfs/core as in a source, with pins of the fixtures
  cp -R "$REPO/packages/nats" "$T/core/packages/nats"
  ln -s "$REPO/packages/core" "$T/core/packages/core"
  PKG="$T/core/packages/nats"
  fixtures
  # curl -fsSL --retry 3 -o <file> <url>: the asset named by the URL's last part, logged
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
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  NS="$HOME/.local/state/anfs/tools/nats"
  PLIST="$HOME/Library/LaunchAgents/io.anfs.nats.plist"
  UNIT="$HOME/.config/systemd/user/anfs-nats.service"
}

sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }

# A tar.gz holding nats-server-v2.15.1-darwin-arm64/nats-server and a zip holding
# nats-0.5.0-darwin-arm64/nats, each a script that says what it is; pins.yml pins their sums
fixtures() {
  local d="$T/fx"
  mkdir -p "$d/nats-server-v2.15.1-darwin-arm64" "$d/nats-0.5.0-darwin-arm64"
  printf '#!/bin/sh\necho "nats-server: v2.15.1 $*"\n' > "$d/nats-server-v2.15.1-darwin-arm64/nats-server"
  printf '#!/bin/sh\necho "nats cli $*"\n' > "$d/nats-0.5.0-darwin-arm64/nats"
  chmod +x "$d"/*/*
  tar -czf "$STUB/assets/nats-server-v2.15.1-darwin-arm64.tar.gz" -C "$d" nats-server-v2.15.1-darwin-arm64
  if command -v zip >/dev/null; then
    (cd "$d" && zip -qr "$STUB/assets/nats-0.5.0-darwin-arm64.zip" nats-0.5.0-darwin-arm64)
  else
    (cd "$d" && python3 -m zipfile -c "$STUB/assets/nats-0.5.0-darwin-arm64.zip" nats-0.5.0-darwin-arm64)
  fi
  S1=$(sha "$STUB/assets/nats-server-v2.15.1-darwin-arm64.tar.gz")
  S2=$(sha "$STUB/assets/nats-0.5.0-darwin-arm64.zip")
  S1="$S1" S2="$S2" yq -i '.["nats-server"].sha256 = {"darwin-arm64": strenv(S1)} | .nats.sha256 = {"darwin-arm64": strenv(S2)}' "$PKG/pins.yml"
}

# One of the hooks, as ppm runs it: install.sh sourced in a subshell, ppm's helpers and library given
hook() {
  _ANFS_LIB_DIR="$REPO/distro/lib/anfs" bash -c 'user_message() { printf "msg: %s\n" "$*"; }; ppm_fail() { printf "FAIL: %s\n" "$*"; }
           source "$1/install.sh"; "$2"' _ "$PKG" "$1"
}

mode() { stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"; }

@test "macOS post_install: both programs in DATA, linked; STATE rendered; the agent written and loaded" {
  _ANFS_SERVICE_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *"msg: NATS listens on 127.0.0.1:47222 (monitoring 47223)"* ]]
  [ -x "$HOME/.local/share/anfs/tools/nats/v2.15.1/nats-server" ]
  [ -x "$HOME/.local/share/anfs/tools/nats/v0.5.0/nats" ]
  [ "$(readlink "$HOME/.local/bin/nats-server")" = "$HOME/.local/share/anfs/tools/nats/v2.15.1/nats-server" ]
  [ "$(readlink "$HOME/.local/bin/nats")" = "$HOME/.local/share/anfs/tools/nats/v0.5.0/nats" ]
  [ "$("$HOME/.local/bin/nats" x)" = "nats cli x" ]
  [ -f "$HOME/.cache/anfs/tools/nats/v2.15.1/nats-server-v2.15.1-darwin-arm64.tar.gz" ]
  [ "$(mode "$NS")" = 700 ] && [ "$(mode "$NS/server.conf")" = 600 ] && [ "$(mode "$NS/users")" = 700 ]
  [ "$(cat "$NS/port")" = 47222 ]
  grep -qx 'listen: 127.0.0.1:47222' "$NS/server.conf"
  grep -qx 'http: 127.0.0.1:47223' "$NS/server.conf"
  grep -qx "  store_dir: \"$NS\"" "$NS/server.conf"
  grep -qx '  max_file_store: 2GiB' "$NS/server.conf"
  for u in anfsd admin reader; do
    [[ "$(cat "$NS/users/$u")" =~ ^[0-9a-f]{64}$ ]]
    [ "$(mode "$NS/users/$u")" = 600 ]
    grep -q "user: \"$u\", password: \"$(cat "$NS/users/$u")\"" "$NS/server.conf"
  done
  # reader: subscribe anfs.>, never publish it
  grep -q 'subscribe: {allow: \["anfs.>", "_INBOX.>"\]}' "$NS/server.conf"
  not grep -q 'publish: {allow: \[[^]]*"anfs\.' "$NS/server.conf"
  # the agent
  ! command -v plutil >/dev/null || plutil -lint "$PLIST"
  grep -q '<key>Label</key><string>io.anfs.nats</string>' "$PLIST"
  tr -d ' \n' < "$PLIST" | grep -q "<array><string>$HOME/.local/share/anfs/tools/nats/v2.15.1/nats-server</string><string>-c</string><string>$NS/server.conf</string></array>"
  tr -d ' \n' < "$PLIST" | grep -q '<key>KeepAlive</key><true/><key>ThrottleInterval</key><integer>10</integer>'
  not grep -q ProcessType "$PLIST"
  grep -q "<key>StandardErrorPath</key><string>$NS/nats-server.log</string>" "$PLIST"
  grep -q "<key>HOME</key><string>$HOME</string>" "$PLIST"
  [ "$(cat "$STUB/svc.log")" = "launchctl print gui/$(id -u)/io.anfs.nats
launchctl bootstrap gui/$(id -u) $PLIST" ]
  [ ! -e "$HOME/.config/systemd" ]
  # the XDG rule: nothing in CONFIG but the linked settings
  [ "$(cd "$HOME/.config" && find . ! -type d | sort | tr '\n' ' ')" = "./anfs/tools/nats/nats.env " ]
}

@test "nats.local.env: the ports and caps rendered; a bad value writes nothing and fails" {
  printf 'ANFS_NATS_PORT=47999\nANFS_NATS_HTTP_PORT=47998\nANFS_NATS_MAX_FILE=5GiB\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]]
  grep -qx 'listen: 127.0.0.1:47999' "$NS/server.conf"
  grep -qx 'http: 127.0.0.1:47998' "$NS/server.conf"
  grep -qx '  max_file_store: 5GiB' "$NS/server.conf"
  [ "$(cat "$NS/port")" = 47999 ]
  printf 'ANFS_NATS_PORT=nope\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: server.conf not written"* ]]
  grep -qx 'listen: 127.0.0.1:47999' "$NS/server.conf"
}

@test "ANFS_NATS_ORGANIZATIONS: a publisher user per layer, its subjects only (anfs.*.<layer>.>) and reader's consumer API; a bad name warned and left out" {
  printf 'ANFS_NATS_ORGANIZATIONS=cnfs anfs Bad-1 lgat reader cnfs\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *"ANFS_NATS_ORGANIZATIONS: 'anfs' is not a layer's namespace"* ]]
  [[ "$output" == *"ANFS_NATS_ORGANIZATIONS: 'Bad-1' is not a layer's namespace"* ]]
  [[ "$output" == *"ANFS_NATS_ORGANIZATIONS: 'reader' is not a layer's namespace"* ]]
  [ "$(ls "$NS/users" | tr '\n' ' ')" = "admin agm anfsd cnfs lgat ppm reader wsm " ]
  for u in cnfs lgat; do
    [[ "$(cat "$NS/users/$u")" =~ ^[0-9a-f]{64}$ ]] && [ "$(mode "$NS/users/$u")" = 600 ]
  done
  [ "$(grep -c 'user: "cnfs"' "$NS/server.conf")" = 1 ]
  # cnfs's block: subscribe anfs.> and inboxes; publish its layer's subjects and the consumer API
  block=$(sed -n '/user: "cnfs"/,/^    }/p' "$NS/server.conf")
  [[ "$block" == *'subscribe: {allow: ["anfs.>", "_INBOX.>"]}'* ]]
  [[ "$block" == *'"anfs.*.cnfs.>",'* ]]
  for p in '$JS.API.INFO' '$JS.API.STREAM.INFO.ANFS' '$JS.API.CONSUMER.*.ANFS.>' '$JS.API.CONSUMER.DURABLE.CREATE.ANFS.>' '$JS.API.CONSUMER.MSG.NEXT.ANFS.>' '$JS.ACK.ANFS.>'; do
    [[ "$block" == *"\"$p\""* ]]
  done
  # never anfs's subjects, all of anfs.>, or stream management
  pub="${block#*publish: }"
  [[ "$pub" != *'"anfs.>"'* && "$pub" != *'*.anfs.>'* && "$pub" != *STREAM.CREATE* && "$pub" != *STREAM.DELETE* && "$pub" != *STREAM.UPDATE* ]]
  [ "$(sed -n '/user: "lgat"/,/^    }/p' "$NS/server.conf" | grep -c '"anfs.\*.lgat.>"')" = 1 ]
  # the reader's block is unchanged: it publishes no anfs. subject (it subscribes to anfs.>)
  block=$(sed -n '/user: "reader"/,/^    }/p' "$NS/server.conf")
  [[ "$block" == *'subscribe: {allow: ["anfs.>", "_INBOX.>"]}'* && "${block#*publish: }" != *'"anfs.'* ]]
  # none by default
  rm "$HOME/.config/anfs/tools/nats/nats.local.env"
  _ANFS_SERVICE_OS=macos hook post_install
  not grep -q 'user: "cnfs"' "$NS/server.conf"
}

@test "a reinstall keeps the passwords and fetches nothing again; the loaded agent goes out, then in" {
  _ANFS_SERVICE_OS=macos hook post_install
  local a
  a=$(cat "$NS/users/admin")
  [ "$(wc -l < "$STUB/curl.log" | tr -d ' ')" = 2 ]
  : > "$STUB/svc.log"
  _ANFS_SERVICE_OS=macos hook post_remove
  _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]]
  [ "$(cat "$NS/users/admin")" = "$a" ]
  [ "$(wc -l < "$STUB/curl.log" | tr -d ' ')" = 2 ]
  grep -qx "launchctl bootout gui/$(id -u)/io.anfs.nats" "$STUB/svc.log"
  [ "$(tail -1 "$STUB/svc.log")" = "launchctl bootstrap gui/$(id -u) $PLIST" ]
}

@test "a wrong sum: both sums named, the download deleted, nothing linked or written" {
  printf 'tampered' >> "$STUB/assets/nats-0.5.0-darwin-arm64.zip"
  _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: nats-0.5.0-darwin-arm64.zip: sha256 $(sha "$STUB/assets/nats-0.5.0-darwin-arm64.zip"), pinned $S2"* ]]
  [ ! -e "$HOME/.local/bin/nats" ] && [ ! -e "$HOME/.local/bin/nats-server" ]
  [ -z "$(ls -A "$HOME/.cache/anfs/tools/nats/v0.5.0")" ]
  [ ! -e "$HOME/.local/share/anfs/tools/nats/v0.5.0" ]
  [ ! -e "$NS" ] && [ ! -e "$PLIST" ]
}

@test "an unpinned platform, and no curl, fail saying what is missing" {
  _ANFS_PIN_PLATFORM=freebsd-riscv64 _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: nats-server v2.15.1 has no sha256 for freebsd-riscv64"*"no release is pinned for this platform"* ]]
  [ ! -e "$HOME/.local/bin/nats-server" ]
  # a PATH with what the hook needs before the download, and no curl
  mkdir -p "$T/nocurl"
  for t in bash yq dirname; do ln -s "$(command -v "$t")" "$T/nocurl/$t"; done
  PATH="$T/nocurl" _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: curl is not installed"* ]] || { echo "$output"; false; }
}

@test "Linux post_install: the user unit written, enabled and restarted" {
  _ANFS_SERVICE_OS=linux run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" != *FAIL* ]]
  grep -qx "ExecStart=$HOME/.local/share/anfs/tools/nats/v2.15.1/nats-server -c $NS/server.conf" "$UNIT"
  grep -qx 'Restart=on-failure' "$UNIT"
  grep -qx 'RestartSec=5' "$UNIT"
  grep -qx 'WantedBy=default.target' "$UNIT"
  not grep -q '^KillMode' "$UNIT"
  [ "$(cat "$STUB/svc.log")" = "systemctl --user daemon-reload
systemctl --user enable anfs-nats.service
systemctl --user restart anfs-nats.service" ]
  [ ! -e "$PLIST" ]
}

@test "Linux, no user manager: the install fails, saying why and how (anfs-2y2l); macOS, no GUI session: a warning" {
  FAIL=1 _ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" == *"could not enable anfs-nats.service: no systemd user manager (log in as the user, or sudo loginctl enable-linger"* ]]
  [[ "$output" == *"FAIL: the bus's service anfs-nats.service is not running"* ]]
  [ -f "$UNIT" ]
  FAIL=1 _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"could not load io.anfs.nats (no GUI session?); it loads at the next login"* ]]
  [[ "$output" != *FAIL* ]]
}

@test "post_remove: unloaded, the unit and the links deleted; STATE and DATA kept" {
  for os in macos linux; do
    _ANFS_SERVICE_OS=$os hook post_install
    : > "$STUB/svc.log"
    _ANFS_SERVICE_OS=$os run hook post_remove
    [ "$status" -eq 0 ]
    [ ! -e "$HOME/.local/bin/nats" ] && [ ! -e "$HOME/.local/bin/nats-server" ]
    [ -s "$NS/users/admin" ] && [ -f "$NS/server.conf" ]
    [ -x "$HOME/.local/share/anfs/tools/nats/v2.15.1/nats-server" ]
  done
  [ ! -e "$PLIST" ] && [ ! -e "$HOME/.config/systemd" ]
  [ "$(cat "$STUB/svc.log")" = "systemctl --user disable --now anfs-nats.service
systemctl --user daemon-reload" ]
}

@test "remove with no unit in this HOME calls neither launchctl nor systemctl" {
  _ANFS_SERVICE_OS=macos run hook post_remove
  _ANFS_SERVICE_OS=linux run hook post_remove
  [ ! -s "$STUB/svc.log" ]
}

@test "nats.env documents every setting bus.sh reads for NATS, and nothing else" {
  local lib="$REPO/packages/nats/home/.local/lib/anfs.d/nats/bus.sh" n
  local read shipped
  read=$(grep -oE '\$\{ANFS_NATS_[A-Z_]+:?[-=]' "$lib" | sed -E 's/^\$\{//; s/:?[-=]$//' | sort -u)
  shipped=$(sed -nE 's/^#?(ANFS_NATS_[A-Z_]+)=.*/\1/p' "$REPO/packages/nats/home/.config/anfs/tools/nats/nats.env" | sort -u)
  [ -n "$read" ]
  [ "$read" = "$shipped" ]
}

@test "the real pins: four platforms each, 64-hex sums, the versions the plan pins" {
  local p="$REPO/packages/nats/pins.yml"
  [ "$(yq -r '.["nats-server"].version' "$p")" = v2.15.1 ]
  [ "$(yq -r '.nats.version' "$p")" = v0.5.0 ]
  for n in nats-server nats; do
    [ "$(N=$n yq -r '.[strenv(N)].sha256 | keys | sort | join(" ")' "$p")" = "darwin-amd64 darwin-arm64 linux-amd64 linux-arm64" ]
    N=$n yq -r '.[strenv(N)].sha256[]' "$p" | while read -r s; do [[ "$s" =~ ^[0-9a-f]{64}$ ]]; done
  done
}

# --- several hosts, one bus (remote-agents/03) ---------------------------------------------------

# fnox: never asked by anfs/nats any more (no leaf passwords); a call is logged
fnox_stub() {
  printf '#!/bin/sh\necho "fnox $*" >> "%s/fnox.log"\nexit 1\n' "$STUB" > "$T/bin/fnox"
  chmod +x "$T/bin/fnox"
}

@test "alone (the default): no leafnodes, no domain, server_name anfs; link.env says alone" {
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]]
  grep -qx 'server_name: anfs' "$NS/server.conf"
  not grep -q 'leafnodes\|domain:' "$NS/server.conf"
  [ "$(grep -v '^#' "$NS/link.env")" = $'ANFS_NATS_ROLE=alone\nANFS_NATS_HOST=mini' ]
  [ "$(mode "$NS/link.env")" = 600 ]
}

@test "a hub: the leaf listener on the one address named, its domain, its users in its account HOST, STANDARD only, and no device account without a device; the old leaf settings warned and not read" {
  fnox_stub
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\nANFS_NATS_LEAVES=mbp2\nANFS_NATS_JOINS=off\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *"ANFS_NATS_LEAVES is no longer read (a host joins a hub with anfs device join, on its own key): take it out of nats.local.env"* ]]
  [[ "$output" == *"ANFS_NATS_JOINS is no longer read"* ]]
  grep -qx 'server_name: anfs-mini' "$NS/server.conf"
  grep -qx '  domain: mini' "$NS/server.conf"
  [ "$(sed -n '/^leafnodes {/,/^}/p' "$NS/server.conf")" = $'leafnodes {\n  listen: "100.64.1.2:7422"\n}' ]
  # anfsd, admin, reader and the buckets' owners (agm, ppm, wsm)
  [ "$(grep -c 'allowed_connection_types: \["STANDARD"\]' "$NS/server.conf")" = 6 ]
  not grep -q 'mbp2\|LEAFNODE\|nkey\|feature_flags\|DEVICE_\|NONE: {\|exports\|imports' "$NS/server.conf"
  # a hub's own users are in its account HOST (its devices, when it has some, in theirs)
  grep -qx '  HOST: {' "$NS/server.conf" && grep -qx '    jetstream: enabled' "$NS/server.conf"
  not grep -q '^authorization {' "$NS/server.conf"
  [ ! -e "$STUB/fnox.log" ]
  [ "$(grep -v '^#' "$NS/link.env")" = $'ANFS_NATS_ROLE=hub\nANFS_NATS_HOST=mini\nANFS_NATS_DOMAIN=mini\nANFS_NATS_SOURCES=\nANFS_NATS_LEAF_ADDR=100.64.1.2:7422' ]
}

@test "a hub refuses a wildcard or missing address and a bad switch; nothing is written" {
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos hook post_install
  cp "$NS/server.conf" "$T/before"
  for bad in 'ANFS_NATS_HUB=true' 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=0.0.0.0' 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=::' \
             'ANFS_NATS_HUB=yes' 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=10.0.0.1\nANFS_NATS_LEAF_PORT=99999' \
             'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=a/b'; do
    printf "$bad\n" > "$HOME/.config/anfs/tools/nats/nats.local.env"
    ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
    [[ "$output" == *"FAIL: server.conf not written"* ]] || { echo "$bad: $output"; false; }
    cmp -s "$NS/server.conf" "$T/before"
  done
}

# dvm __bus: a stub printing $STUB/bus.json (anfs/dvm's joins, as it says them)
dvm_stub() {
  printf '#!/bin/sh\ncat "%s/bus.json"\n' "$STUB" > "$T/bin/dvm"
  chmod +x "$T/bin/dvm"
  export _ANFS_NATS_DVM="$T/bin/dvm"
}

@test "joins (dvm): a hub's device is its own account (anfs-u8krt, proposal 12), its nkey a leaf's only; only its spaces' recorder consumers and its own names cross; link.env names the sources and their spaces" {
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  dvm_stub
  key=UAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
  printf '{"host":"mini","key":null,"seed":null,"leaves":[{"device":"third","key":"%s","spaces":["acmeops001","acmeweb001"]},{"device":"mbp2","key":"%s","spaces":["tkj76y3nfx"]}],"hubs":[]}\n' "$key" "${key/A/B}" > "$STUB/bus.json"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  c="$NS/server.conf"
  # third's account, whole: its nkey, leaf connections only; it gives this hub its stream's API,
  # its source's deliveries and flow control; it gets its recorder's consumers of its two spaces
  # and their acks; $JS.API.INFO from NONE, which answers nothing
  want='  DEVICE_third: {
    users: [
      {nkey: "'"$key"'", allowed_connection_types: ["LEAFNODE"]}
    ]
    exports: [
      {service: "$JS.third.API.>", accounts: ["HOST"]}
      {stream: "$JS.S.third.>", accounts: ["HOST"]}
      {service: "$JS.FC.third.>", accounts: ["HOST"]}
    ]
    imports: [
      {service: {account: "HOST", subject: "$JS.API.CONSUMER.CREATE.ANFS.anfsd-recorder-third-acmeops001.anfs.acmeops001.>"}}
      {service: {account: "HOST", subject: "$JS.API.CONSUMER.MSG.NEXT.ANFS.anfsd-recorder-third-acmeops001"}}
      {service: {account: "HOST", subject: "$JS.API.CONSUMER.INFO.ANFS.anfsd-recorder-third-acmeops001"}}
      {service: {account: "HOST", subject: "$JS.ACK.ANFS.anfsd-recorder-third-acmeops001.>"}}
      {service: {account: "HOST", subject: "$JS.API.CONSUMER.CREATE.ANFS.anfsd-recorder-third-acmeweb001.anfs.acmeweb001.>"}}
      {service: {account: "HOST", subject: "$JS.API.CONSUMER.MSG.NEXT.ANFS.anfsd-recorder-third-acmeweb001"}}
      {service: {account: "HOST", subject: "$JS.API.CONSUMER.INFO.ANFS.anfsd-recorder-third-acmeweb001"}}
      {service: {account: "HOST", subject: "$JS.ACK.ANFS.anfsd-recorder-third-acmeweb001.>"}}
      {service: {account: "NONE", subject: "$ANFS.NONE"}, to: "$JS.API.INFO"}
    ]
  }'
  [[ "$(cat "$c")" == *"$want"* ]] || { cat "$c"; false; }
  # HOST's side: those exported to third's account only (the fetch a stream of replies), its
  # stream's API, deliveries and flow control imported from it
  for l in '{service: "$JS.API.CONSUMER.CREATE.ANFS.anfsd-recorder-third-acmeops001.anfs.acmeops001.>", accounts: ["DEVICE_third"]}' \
    '{service: "$JS.API.CONSUMER.MSG.NEXT.ANFS.anfsd-recorder-third-acmeops001", accounts: ["DEVICE_third"], response_type: stream}' \
    '{service: "$JS.ACK.ANFS.anfsd-recorder-third-acmeweb001.>", accounts: ["DEVICE_third"]}' \
    '{service: {account: "DEVICE_third", subject: "$JS.third.API.>"}}' \
    '{stream: {account: "DEVICE_third", subject: "$JS.S.third.>"}}' \
    '{service: {account: "DEVICE_third", subject: "$JS.FC.third.>"}}' \
    '{service: "$JS.API.CONSUMER.CREATE.ANFS.anfsd-recorder-mbp2-tkj76y3nfx.anfs.tkj76y3nfx.>", accounts: ["DEVICE_mbp2"]}'; do
    grep -qxF "      $l" "$c" || { echo "not in HOST: $l"; false; }
  done
  [ "$(sed -n '/^  NONE: {/,/^  }/p' "$c")" = $'  NONE: {\n    exports: [\n      {service: "$ANFS.NONE"}\n    ]\n  }' ]
  # nothing wider: no device is given the hub's whole API, its acks, inboxes or any subject;
  # no permissions, no feature flag (this hub joined no hub)
  not grep -q '"\$JS.API.>"\|"\$JS.ACK.ANFS.>", accounts\|"\$JS.ACK.>"\|"_INBOX\.[^"]*", accounts\|"anfs\.[^"]*", accounts\|JSC.R\|js_api_reply' "$c"
  not grep -q 'feature_flags' "$c"
  # reader's and the buckets' owners' (agm, ppm, wsm)
  [ "$(grep -c 'permissions: {' "$c")" = 4 ]
  grep -q '{user: "anfsd", password: "[0-9a-f]*", allowed_connection_types: \["STANDARD"\]}' "$c"
  [ "$(sed -n '/^leafnodes {/,/^}/p' "$c")" = $'leafnodes {\n  listen: "100.64.1.2:7422"\n}' ]
  grep -qx 'ANFS_NATS_SOURCES=third mbp2' "$NS/link.env"
  grep -qx 'ANFS_NATS_SOURCE_SPACES=third=acmeops001,acmeweb001 mbp2=tkj76y3nfx' "$NS/link.env"
  # no dvm: no devices, no device account, no leaf user; HOST stays
  rm "$T/bin/dvm"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos hook post_install
  not grep -q 'nkey\|feature_flags\|LEAFNODE\|DEVICE_\|NONE: {' "$c"
  grep -qx '  HOST: {' "$c"
}

@test "joins (dvm): a device's remote per joined hub, signed with its key (never printed), anfs.> denied both ways; alone becomes a leaf; no key, not joined" {
  printf 'ANFS_NATS_JOIN_URLS=lab=nats-leaf://100.64.9.9:7422\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  dvm_stub
  mkdir -p "$T/dvm"; printf 'SUSEEDNOTREALSEEDNOTREAL\n' > "$T/dvm/bus.nk"
  printf '{"host":"sapphire","key":"Ux","seed":"%s","leaves":[],"hubs":[{"hub":"mbp2","spaces":["tkj76y3nfx"]},{"hub":"lab","spaces":["acmeops001"]}]}\n' "$T/dvm/bus.nk" > "$STUB/bus.json"
  ANFS_HOST=sapphire _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* && "$output" != *SUSEED* ]] || { echo "$output"; false; }
  c="$NS/server.conf"
  grep -qx 'server_name: anfs-sapphire' "$c"
  grep -qx '  domain: sapphire' "$c"
  [ "$(grep -c '      nkey: "SUSEEDNOTREALSEEDNOTREAL"' "$c")" = 2 ]
  grep -q 'url: "nats-leaf://mbp2:7422"' "$c"
  grep -q 'url: "nats-leaf://100.64.9.9:7422"' "$c"
  not grep -q '@' "$c"
  [ "$(grep -c 'deny_imports: \["anfs.>"\]' "$c")" = 2 ]
  [ "$(grep -c 'deny_exports: \["anfs.>"\]' "$c")" = 2 ]
  not grep -q 'listen: "\|^accounts {\|account: ' "$c"
  # its source's flow control named by its domain, so each hub can send it back to this device
  [ "$(sed -n '/^feature_flags {/,/^}/p' "$c")" = $'feature_flags {\n  js_ack_fc_v2: true\n}' ]
  [ "$(mode "$c")" = 600 ]
  [ "$(grep -v '^#' "$NS/link.env")" = $'ANFS_NATS_ROLE=leaf\nANFS_NATS_HOST=sapphire\nANFS_NATS_DOMAIN=sapphire\nANFS_NATS_HUB_DOMAIN=mbp2\nANFS_NATS_HUB_URL=nats-leaf://mbp2:7422\nANFS_NATS_HUBS=mbp2=tkj76y3nfx lab=acmeops001' ]
  # no key: not joined, said; alone again
  rm "$T/dvm/bus.nk"
  ANFS_HOST=sapphire _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"this device has no bus key"* ]]
  not grep -q 'remotes\|leafnodes\|feature_flags' "$c"
  grep -qx 'ANFS_NATS_ROLE=alone' "$NS/link.env"
}

@test "joins (dvm): a hub that joined another binds its account HOST to its remotes, and is given the v2 acks of its devices' consumers" {
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  dvm_stub
  mkdir -p "$T/dvm"; printf 'SUSEEDNOTREALSEEDNOTREAL\n' > "$T/dvm/bus.nk"
  key=UAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
  printf '{"host":"bravo","key":"Ux","seed":"%s","leaves":[{"device":"charlie","key":"%s","spaces":["globexlab1"]}],"hubs":[{"hub":"alpha","spaces":["acmeops001"]}]}\n' "$T/dvm/bus.nk" "$key" > "$STUB/bus.json"
  ANFS_HOST=bravo _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* && "$output" != *SUSEED* ]] || { echo "$output"; false; }
  c="$NS/server.conf"
  [ "$(grep -c '^leafnodes {' "$c")" = 1 ]
  grep -qx '      account: "HOST"' "$c"
  grep -qx '  js_ack_fc_v2: true' "$c"
  grep -qxF '      {service: "$JS.ACK.bravo.*.ANFS.anfsd-recorder-charlie-globexlab1.>", accounts: ["DEVICE_charlie"]}' "$c"
  grep -qxF '      {service: {account: "HOST", subject: "$JS.ACK.bravo.*.ANFS.anfsd-recorder-charlie-globexlab1.>"}}' "$c"
  grep -qx 'ANFS_NATS_ROLE=hub' "$NS/link.env"
}

# NATS's store, as the hooks load it: a hub's streams in jetstream/HOST, NATS stopped first to move
# them when they are in the other account's directory (a host that became a hub), and loaded
@test "the store moves to server.conf's account with NATS stopped (a host become a hub, and back); nothing moved when both hold streams" {
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos hook post_install
  js="$NS/jetstream"
  mkdir -p "$js/\$G/streams/ANFS/obs/ui"; echo m > "$js/\$G/streams/ANFS/meta.inf"
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  : > "$STUB/svc.log"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *'store moved from jetstream/$G to jetstream/HOST'* ]]
  [ -f "$js/HOST/streams/ANFS/meta.inf" ] && [ -d "$js/HOST/streams/ANFS/obs/ui" ] && [ ! -e "$js/\$G" ]
  # stopped (bootout) before the move, loaded after
  grep -q "launchctl bootout gui/$(id -u)/io.anfs.nats" "$STUB/svc.log"
  [ "$(tail -n 1 "$STUB/svc.log")" = "launchctl bootstrap gui/$(id -u) $PLIST" ]
  # again: nothing due, no stop
  : > "$STUB/svc.log"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *moved* ]]
  not grep -q 'bootout' "$STUB/svc.log"
  # alone again: back to $G
  : > "$HOME/.config/anfs/tools/nats/nats.local.env"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *'store moved from jetstream/HOST to jetstream/$G'* ]]
  [ -f "$js/\$G/streams/ANFS/meta.inf" ] && [ ! -e "$js/HOST" ]
  # both hold streams: nothing moved, said; NATS loaded on server.conf's
  mkdir -p "$js/HOST/streams/X"
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\n' > "$HOME/.config/anfs/tools/nats/nats.local.env"
  : > "$STUB/svc.log"
  ANFS_HOST=mini _ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* && "$output" == *'streams in both jetstream/$G and jetstream/HOST: left as they are (server.conf uses HOST)'* ]] || { echo "$output"; false; }
  not grep -q 'bootout' "$STUB/svc.log"
  [ -f "$js/\$G/streams/ANFS/meta.inf" ] && [ -d "$js/HOST/streams/X" ]
}
