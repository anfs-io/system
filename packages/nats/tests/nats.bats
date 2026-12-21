#!/usr/bin/env bats
# core/nats's hooks (lib/anfs/{pins,service}.sh, its own lib/anfs.d/nats/bus.sh): the pinned nats-server and nats CLI fetched
# into DATA and linked, ~/.local/state/nats rendered (users, server.conf, port), the service
# written and loaded; post_remove unloads and deletes it and the links, keeps STATE. A temp HOME;
# curl serves fixture archives whose sums this file pins (a copy of the package with its own
# pins.yml); launchctl and systemctl are stubs that log their argv. Never the network, never a
# real service. ANFS_SERVICE_OS picks the platform, ANFS_PIN_PLATFORM the release's.
# Run: bats packages/nats/tests </dev/null

load ../../anfs/tests/not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME FAIL \
    ANFS_NATS_PORT ANFS_NATS_HTTP_PORT ANFS_NATS_MAX_FILE ANFS_NATS_MAX_MEM NATS_STATE_HOME NATS_CONFIG_HOME
  export ANFS_LOG=off ANFS_EVENTS=off ANFS_PIN_PLATFORM=darwin-arm64 STUB="$T/stub"
  mkdir -p "$HOME/.config/nats" "$STUB/assets" "$T/bin" "$T/core/packages"
  ln -s "$REPO/packages/nats/home/.config/nats/nats.env" "$HOME/.config/nats/nats.env"
  # the package, beside core/anfs as in a source, with pins of the fixtures
  cp -R "$REPO/packages/nats" "$T/core/packages/nats"
  ln -s "$REPO/packages/anfs" "$T/core/packages/anfs"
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
  # never this host's linger or sudo (lib/anfs/service.sh turns linger on): linger off, both refuse
  printf '#!/bin/sh\ncase "$*" in *show-user*) echo no ;; *) echo "Access denied" >&2; exit 1 ;; esac\n' > "$T/bin/loginctl"
  printf '#!/bin/sh\necho "sudo: a password is required" >&2\nexit 1\n' > "$T/bin/sudo"
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  NS="$HOME/.local/state/nats"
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

# One of the hooks, as ppm runs it: install.sh sourced in a subshell, ppm's helpers given
hook() {
  bash -c 'user_message() { printf "msg: %s\n" "$*"; }; ppm_fail() { printf "FAIL: %s\n" "$*"; }
           source "$1/install.sh"; "$2"' _ "$PKG" "$1"
}

mode() { stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"; }

@test "macOS post_install: both programs in DATA, linked; STATE rendered; the agent written and loaded" {
  ANFS_SERVICE_OS=macos run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *"msg: NATS listens on 127.0.0.1:47222 (monitoring 47223)"* ]]
  [ -x "$HOME/.local/share/nats/v2.15.1/nats-server" ]
  [ -x "$HOME/.local/share/nats/v0.5.0/nats" ]
  [ "$(readlink "$HOME/.local/bin/nats-server")" = "$HOME/.local/share/nats/v2.15.1/nats-server" ]
  [ "$(readlink "$HOME/.local/bin/nats")" = "$HOME/.local/share/nats/v0.5.0/nats" ]
  [ "$("$HOME/.local/bin/nats" x)" = "nats cli x" ]
  [ -f "$HOME/.cache/nats/v2.15.1/nats-server-v2.15.1-darwin-arm64.tar.gz" ]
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
  tr -d ' \n' < "$PLIST" | grep -q "<array><string>$HOME/.local/share/nats/v2.15.1/nats-server</string><string>-c</string><string>$NS/server.conf</string></array>"
  tr -d ' \n' < "$PLIST" | grep -q '<key>KeepAlive</key><true/><key>ThrottleInterval</key><integer>10</integer>'
  not grep -q ProcessType "$PLIST"
  grep -q "<key>StandardErrorPath</key><string>$NS/nats-server.log</string>" "$PLIST"
  grep -q "<key>HOME</key><string>$HOME</string>" "$PLIST"
  [ "$(cat "$STUB/svc.log")" = "launchctl print gui/$(id -u)/io.anfs.nats
launchctl bootstrap gui/$(id -u) $PLIST" ]
  [ ! -e "$HOME/.config/systemd" ]
  # the XDG rule: nothing in CONFIG but the linked settings
  [ "$(cd "$HOME/.config" && find . ! -type d | sort | tr '\n' ' ')" = "./nats/nats.env " ]
}

@test "nats.local.env: the ports and caps rendered; a bad value writes nothing and fails" {
  printf 'ANFS_NATS_PORT=47999\nANFS_NATS_HTTP_PORT=47998\nANFS_NATS_MAX_FILE=5GiB\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]]
  grep -qx 'listen: 127.0.0.1:47999' "$NS/server.conf"
  grep -qx 'http: 127.0.0.1:47998' "$NS/server.conf"
  grep -qx '  max_file_store: 5GiB' "$NS/server.conf"
  [ "$(cat "$NS/port")" = 47999 ]
  printf 'ANFS_NATS_PORT=nope\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: server.conf not written"* ]]
  grep -qx 'listen: 127.0.0.1:47999' "$NS/server.conf"
}

@test "ANFS_BUS_LAYERS: a publisher user per layer, its subjects only (anfs.*.<layer>.>) and reader's consumer API; a bad name warned and left out" {
  printf 'ANFS_BUS_LAYERS=cnfs anfs Bad-1 lgat reader cnfs\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  [[ "$output" == *"ANFS_BUS_LAYERS: 'anfs' is not a layer's namespace"* ]]
  [[ "$output" == *"ANFS_BUS_LAYERS: 'Bad-1' is not a layer's namespace"* ]]
  [[ "$output" == *"ANFS_BUS_LAYERS: 'reader' is not a layer's namespace"* ]]
  [ "$(ls "$NS/users" | tr '\n' ' ')" = "admin anfsd cnfs lgat reader " ]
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
  rm "$HOME/.config/nats/nats.local.env"
  ANFS_SERVICE_OS=macos hook post_install
  not grep -q 'user: "cnfs"' "$NS/server.conf"
}

@test "a reinstall keeps the passwords and fetches nothing again; the loaded agent goes out, then in" {
  ANFS_SERVICE_OS=macos hook post_install
  local a
  a=$(cat "$NS/users/admin")
  [ "$(wc -l < "$STUB/curl.log" | tr -d ' ')" = 2 ]
  : > "$STUB/svc.log"
  ANFS_SERVICE_OS=macos hook post_remove
  ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]]
  [ "$(cat "$NS/users/admin")" = "$a" ]
  [ "$(wc -l < "$STUB/curl.log" | tr -d ' ')" = 2 ]
  grep -qx "launchctl bootout gui/$(id -u)/io.anfs.nats" "$STUB/svc.log"
  [ "$(tail -1 "$STUB/svc.log")" = "launchctl bootstrap gui/$(id -u) $PLIST" ]
}

@test "a wrong sum: both sums named, the download deleted, nothing linked or written" {
  printf 'tampered' >> "$STUB/assets/nats-0.5.0-darwin-arm64.zip"
  ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: nats-0.5.0-darwin-arm64.zip: sha256 $(sha "$STUB/assets/nats-0.5.0-darwin-arm64.zip"), pinned $S2"* ]]
  [ ! -e "$HOME/.local/bin/nats" ] && [ ! -e "$HOME/.local/bin/nats-server" ]
  [ -z "$(ls -A "$HOME/.cache/nats/v0.5.0")" ]
  [ ! -e "$HOME/.local/share/nats/v0.5.0" ]
  [ ! -e "$NS" ] && [ ! -e "$PLIST" ]
}

@test "an unpinned platform, and no curl, fail saying what is missing" {
  ANFS_PIN_PLATFORM=freebsd-riscv64 ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: nats-server v2.15.1 has no sha256 for freebsd-riscv64"*"no release is pinned for this platform"* ]]
  [ ! -e "$HOME/.local/bin/nats-server" ]
  # a PATH with what the hook needs before the download, and no curl
  mkdir -p "$T/nocurl"
  for t in bash yq dirname; do ln -s "$(command -v "$t")" "$T/nocurl/$t"; done
  PATH="$T/nocurl" ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"FAIL: curl is not installed"* ]] || { echo "$output"; false; }
}

@test "Linux post_install: the user unit written, enabled and restarted" {
  ANFS_SERVICE_OS=linux run hook post_install
  [ "$status" -eq 0 ]
  [[ "$output" != *FAIL* ]]
  grep -qx "ExecStart=$HOME/.local/share/nats/v2.15.1/nats-server -c $NS/server.conf" "$UNIT"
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
  FAIL=1 ANFS_SERVICE_OS=linux run hook post_install
  [[ "$output" == *"could not enable anfs-nats.service: no systemd user manager (log in as the user, or sudo loginctl enable-linger"* ]]
  [[ "$output" == *"FAIL: the bus's service anfs-nats.service is not running"* ]]
  [ -f "$UNIT" ]
  FAIL=1 ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"could not load io.anfs.nats (no GUI session?); it loads at the next login"* ]]
  [[ "$output" != *FAIL* ]]
}

@test "post_remove: unloaded, the unit and the links deleted; STATE and DATA kept" {
  for os in macos linux; do
    ANFS_SERVICE_OS=$os hook post_install
    : > "$STUB/svc.log"
    ANFS_SERVICE_OS=$os run hook post_remove
    [ "$status" -eq 0 ]
    [ ! -e "$HOME/.local/bin/nats" ] && [ ! -e "$HOME/.local/bin/nats-server" ]
    [ -s "$NS/users/admin" ] && [ -f "$NS/server.conf" ]
    [ -x "$HOME/.local/share/nats/v2.15.1/nats-server" ]
  done
  [ ! -e "$PLIST" ] && [ ! -e "$HOME/.config/systemd" ]
  [ "$(cat "$STUB/svc.log")" = "systemctl --user disable --now anfs-nats.service
systemctl --user daemon-reload" ]
}

@test "remove with no unit in this HOME calls neither launchctl nor systemctl" {
  ANFS_SERVICE_OS=macos run hook post_remove
  ANFS_SERVICE_OS=linux run hook post_remove
  [ ! -s "$STUB/svc.log" ]
}

@test "nats.env documents every setting bus.sh reads for NATS, and nothing else" {
  local lib="$REPO/packages/nats/home/.local/lib/anfs.d/nats/bus.sh" n
  local read shipped
  read=$(grep -oE '\$\{ANFS_NATS_[A-Z_]+:?[-=]' "$lib" | sed -E 's/^\$\{//; s/:?[-=]$//' | sort -u)
  shipped=$(sed -nE 's/^#?(ANFS_NATS_[A-Z_]+)=.*/\1/p' "$REPO/packages/nats/home/.config/nats/nats.env" | sort -u)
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

# fnox: get NAME prints $STUB/secrets/NAME, logs the name (never a value)
fnox_stub() {
  mkdir -p "$STUB/secrets"
  cat > "$T/bin/fnox" <<'STUB'
#!/usr/bin/env bash
echo "fnox $*" >> "$STUB/fnox.log"
# NAME.locked: the provider could not be read (1Password's Touch ID timed out), as fnox says it
if [[ "$1" == get && -f "$STUB/secrets/$2.locked" ]]; then
  printf 'Error: fnox::provider::error\n\n  x 1Password: authorization timeout\n' >&2; exit 1
fi
[[ "$1" == get && -f "$STUB/secrets/$2" ]] || {
  printf "Error: fnox::secret::not_found\n\n  x Secret '%s' not found in profile 'default'\n" "$2" >&2; exit 1; }
cat "$STUB/secrets/$2"
STUB
  chmod +x "$T/bin/fnox"
}

@test "alone (the default): no leafnodes, no domain, server_name anfs; link.env says alone" {
  ANFS_HOST=mini ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]]
  grep -qx 'server_name: anfs' "$NS/server.conf"
  not grep -q 'leafnodes\|domain:' "$NS/server.conf"
  [ "$(grep -v '^#' "$NS/link.env")" = $'ANFS_NATS_ROLE=alone\nANFS_NATS_HOST=mini' ]
  [ "$(mode "$NS/link.env")" = 600 ]
}

@test "a hub: the leaf listener on the one address named, a user per leaf from its secret, its domain; link.env names the sources" {
  fnox_stub
  printf 'p4ss-mbp2\n' > "$STUB/secrets/ANFS_NATS_LEAF_MBP2"
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\nANFS_NATS_LEAVES=mbp2 air-2 mbp2\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mini ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  # air-2 has no secret: a warning naming it, never a value
  [[ "$output" == *"no password for the leaf air-2 (the secret ANFS_NATS_LEAF_AIR_2: vsm secret add ANFS_NATS_LEAF_AIR_2): it cannot join"* ]]
  [[ "$output" != *p4ss* ]]
  grep -qx 'server_name: anfs-mini' "$NS/server.conf"
  grep -qx '  domain: mini' "$NS/server.conf"
  grep -qx '  listen: "100.64.1.2:7422"' "$NS/server.conf"
  [ "$(grep -c '{user: "mbp2", password: "p4ss-mbp2"}' "$NS/server.conf")" = 1 ]
  not grep -q 'user: "air-2"' "$NS/server.conf"
  # user and password only: the leafnode authorization takes nothing else (nats-server 2.15)
  [ "$(sed -n '/^leafnodes {/,/^}/p' "$NS/server.conf" | grep -c permissions)" = 0 ]
  [ "$(grep -v '^#' "$NS/link.env")" = $'ANFS_NATS_ROLE=hub\nANFS_NATS_HOST=mini\nANFS_NATS_DOMAIN=mini\nANFS_NATS_SOURCES=mbp2 air-2\nANFS_NATS_LEAF_ADDR=100.64.1.2:7422\nANFS_NATS_NO_PASSWORD=air-2' ]
  grep -qx 'fnox get ANFS_NATS_LEAF_MBP2' "$STUB/fnox.log"
  # the environment wins over fnox (fnox exec, a test)
  ANFS_NATS_LEAF_MBP2=fromenv ANFS_HOST=mini ANFS_SERVICE_OS=macos hook post_install
  grep -q '{user: "mbp2", password: "fromenv"}' "$NS/server.conf"
}

@test "a hub refuses a wildcard or missing address, a bad leaf name, and hub with a leaf URL; nothing is written" {
  ANFS_HOST=mini ANFS_SERVICE_OS=macos hook post_install
  cp "$NS/server.conf" "$T/before"
  for bad in 'ANFS_NATS_HUB=true' 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=0.0.0.0' 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=::' \
             'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=10.0.0.1\nANFS_NATS_LEAVES=Bad_Name' \
             'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=10.0.0.1\nANFS_NATS_LEAVES=mini' \
             'ANFS_NATS_HUB=yes' 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=10.0.0.1\nANFS_NATS_LEAF_URL=nats-leaf://x:7422' \
             'ANFS_NATS_LEAF_URL=nats-leaf://mbp2:secret@mini:7422' 'ANFS_NATS_LEAF_URL=nats://mini:7422'; do
    printf "$bad\n" > "$HOME/.config/nats/nats.local.env"
    ANFS_HOST=mini ANFS_SERVICE_OS=macos run hook post_install
    [[ "$output" == *"FAIL: server.conf not written"* ]] || { echo "$bad: $output"; false; }
    cmp -s "$NS/server.conf" "$T/before"
  done
  [[ "$output" == *"no user or password in it"* ]]
}

@test "a leaf: one remote to the hub as this host, its password from the secret (URL-encoded), anfs.> denied both ways; link.env names the hub's domain" {
  fnox_stub
  printf 'a/b+c\n' > "$STUB/secrets/ANFS_NATS_LEAF_MBP2"
  printf 'ANFS_NATS_LEAF_URL=nats-leaf://mini.tail1234.ts.net:7422\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=MBP2 ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  grep -qx 'server_name: anfs-mbp2' "$NS/server.conf"
  grep -qx '  domain: mbp2' "$NS/server.conf"
  grep -qx '      url: "nats-leaf://mbp2:a%2Fb%2Bc@mini.tail1234.ts.net:7422"' "$NS/server.conf"
  grep -qx '      deny_imports: \["anfs.>"\]' "$NS/server.conf"
  grep -qx '      deny_exports: \["anfs.>"\]' "$NS/server.conf"
  not grep -q 'listen: "' "$NS/server.conf"
  [ "$(grep -v '^#' "$NS/link.env")" = $'ANFS_NATS_ROLE=leaf\nANFS_NATS_HOST=mbp2\nANFS_NATS_DOMAIN=mbp2\nANFS_NATS_HUB_DOMAIN=mini\nANFS_NATS_HUB_URL=nats-leaf://mini.tail1234.ts.net:7422' ]
  # the hub's name when its tailnet name is not its host name
  printf 'ANFS_NATS_LEAF_URL=nats-leaf://100.64.1.2\nANFS_NATS_HUB_NAME=studio\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mbp2 ANFS_SERVICE_OS=macos hook post_install
  grep -qx 'ANFS_NATS_HUB_DOMAIN=studio' "$NS/link.env"
  grep -qx 'ANFS_NATS_HUB_URL=nats-leaf://100.64.1.2:7422' "$NS/link.env"
  printf 'ANFS_NATS_LEAF_URL=nats-leaf://100.64.1.2\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mbp2 ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"set ANFS_NATS_HUB_NAME"* ]]
  # no secret: no remote, a warning; still a leaf (anfs bus status says why it is not joined)
  rm "$STUB/secrets/ANFS_NATS_LEAF_MBP2"
  printf 'ANFS_NATS_LEAF_URL=nats-leaf://mini:7422\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mbp2 ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"no password for this host at the hub (the secret ANFS_NATS_LEAF_MBP2"* && "$output" != *FAIL* ]]
  not grep -q 'remotes' "$NS/server.conf"
  grep -qx 'ANFS_NATS_NO_PASSWORD=mbp2' "$NS/link.env"
}

@test "leaf and hub: a secret fnox could not read (locked, Touch ID) is not 'no password', and never says vsm secret add (anfs-x8pq)" {
  fnox_stub
  touch "$STUB/secrets/ANFS_NATS_LEAF_MBP2.locked"
  printf 'ANFS_NATS_LEAF_URL=nats-leaf://mini:7422\nANFS_NATS_HUB_NAME=mini\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mbp2 ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"could not read the secret ANFS_NATS_LEAF_MBP2 (1Password locked, or Touch ID not approved? fnox: Error: fnox::provider::error): unlock, then anfs bus restart nats"* ]] || { echo "$output"; false; }
  [[ "$output" != *"vsm secret add"* && "$output" != *"no password"* ]]
  grep -qx 'ANFS_NATS_UNREAD=mbp2' "$NS/link.env"
  not grep -q 'NO_PASSWORD' "$NS/link.env"
  # the hub, for a leaf whose secret it could not read
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.0.1\nANFS_NATS_LEAVES=mbp2\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mini ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"could not read the secret ANFS_NATS_LEAF_MBP2 for the leaf mbp2"* && "$output" != *"vsm secret add"* ]] || { echo "$output"; false; }
  grep -qx 'ANFS_NATS_UNREAD=mbp2' "$NS/link.env"
}

# dvm __bus: a stub printing $STUB/bus.json (core/dvm's joins, as it says them)
dvm_stub() {
  printf '#!/bin/sh\ncat "%s/bus.json"\n' "$STUB" > "$T/bin/dvm"
  chmod +x "$T/bin/dvm"
  export ANFS_BUS_DVM="$T/bin/dvm"
}

@test "joins (dvm): a hub's device is an nkey user, its spaces its only permissions, leaves authenticated by the server's users; off renders as before" {
  fnox_stub
  printf 'p4ss-mbp2\n' > "$STUB/secrets/ANFS_NATS_LEAF_MBP2"
  printf 'ANFS_NATS_HUB=true\nANFS_NATS_LEAF_LISTEN=100.64.1.2\nANFS_NATS_LEAVES=mbp2\n' > "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mini ANFS_SERVICE_OS=macos hook post_install
  cp "$NS/server.conf" "$T/before"
  dvm_stub
  key=UAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
  printf '{"host":"mini","key":null,"seed":null,"leaves":[{"device":"third","key":"%s","spaces":["acmeops001","acmeweb001"]},{"device":"mbp2","key":"%s","spaces":["tkj76y3nfx"]}],"hubs":[]}\n' "$key" "${key/A/B}" > "$STUB/bus.json"
  ANFS_HOST=mini ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* ]] || { echo "$output"; false; }
  # mbp2 has a join and its password: kept, with a warning to take it out once its key is up
  [[ "$output" == *"mbp2 has an active join and is in ANFS_NATS_LEAVES"* ]]
  c="$NS/server.conf"
  grep -q "nkey: \"$key\", allowed_connection_types: \[\"LEAFNODE\"\]" "$c"
  grep -q '"anfs.acmeops001.>", "\$JS.mini.API.CONSUMER.CREATE.ANFS.anfsd-recorder-third-acmeops001.anfs.acmeops001.>"' "$c"
  grep -q '"\$JS.mini.API.CONSUMER.MSG.NEXT.ANFS.anfsd-recorder-third-acmeweb001"' "$c"
  grep -q 'subscribe: {allow: \["anfs.acmeops001.>", "anfs.acmeweb001.>", "\$JS.third.API.>", "\$JS.FC.>", "_INBOX.third.>"\]}' "$c"
  grep -q '{user: "mbp2", password: "p4ss-mbp2", allowed_connection_types: \["LEAFNODE"\]}' "$c"
  grep -q '{user: "anfsd", password: "[0-9a-f]*", allowed_connection_types: \["STANDARD"\]}' "$c"
  [ "$(sed -n '/^leafnodes {/,/^}/p' "$c")" = $'leafnodes {\n  listen: "100.64.1.2:7422"\n}' ]
  grep -qx 'ANFS_NATS_SOURCES=mbp2 third' "$NS/link.env"
  grep -qx 'ANFS_NATS_SOURCE_SPACES=third=acmeops001,acmeweb001 mbp2=tkj76y3nfx' "$NS/link.env"
  # off: byte for byte as before the joins
  printf 'ANFS_NATS_JOINS=off\n' >> "$HOME/.config/nats/nats.local.env"
  ANFS_HOST=mini ANFS_SERVICE_OS=macos hook post_install
  cmp "$NS/server.conf" "$T/before"
  # no dvm: as before too
  sed -i.bak '/ANFS_NATS_JOINS/d' "$HOME/.config/nats/nats.local.env"
  rm "$T/bin/dvm"
  ANFS_HOST=mini ANFS_SERVICE_OS=macos hook post_install
  cmp "$NS/server.conf" "$T/before"
}

@test "joins (dvm): a device's remote per joined hub, signed with its key (never printed), the hub's password remote replaced; alone becomes a leaf" {
  fnox_stub
  printf 'pw\n' > "$STUB/secrets/ANFS_NATS_LEAF_SAPPHIRE"
  printf 'ANFS_NATS_LEAF_URL=nats-leaf://mbp2.tail1234.ts.net:7422\nANFS_NATS_JOIN_URLS=lab=nats-leaf://100.64.9.9:7422\n' > "$HOME/.config/nats/nats.local.env"
  dvm_stub
  mkdir -p "$T/dvm"; printf 'SUSEEDNOTREALSEEDNOTREAL\n' > "$T/dvm/bus.nk"
  printf '{"host":"sapphire","key":"Ux","seed":"%s","leaves":[],"hubs":[{"hub":"mbp2","spaces":["tkj76y3nfx"]},{"hub":"lab","spaces":["acmeops001"]}]}\n' "$T/dvm/bus.nk" > "$STUB/bus.json"
  ANFS_HOST=sapphire ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" != *FAIL* && "$output" != *SUSEED* ]] || { echo "$output"; false; }
  c="$NS/server.conf"
  [ "$(grep -c '      nkey: "SUSEEDNOTREALSEEDNOTREAL"' "$c")" = 2 ]
  grep -q 'url: "nats-leaf://mbp2.tail1234.ts.net:7422"' "$c"
  grep -q 'url: "nats-leaf://100.64.9.9:7422"' "$c"
  not grep -q 'sapphire:pw@' "$c"
  [ "$(grep -c 'deny_exports: \["anfs.>"\]' "$c")" = 2 ]
  [ "$(mode "$c")" = 600 ]
  grep -qx 'ANFS_NATS_ROLE=leaf' "$NS/link.env"
  grep -qx 'ANFS_NATS_HUB_DOMAIN=mbp2' "$NS/link.env"
  grep -qx 'ANFS_NATS_HUBS=mbp2=tkj76y3nfx lab=acmeops001' "$NS/link.env"
  # a join to another hub only: the password remote to mbp2 stays beside it
  printf '{"host":"sapphire","seed":"%s","leaves":[],"hubs":[{"hub":"lab","spaces":["acmeops001"]}]}\n' "$T/dvm/bus.nk" > "$STUB/bus.json"
  ANFS_HOST=sapphire ANFS_SERVICE_OS=macos hook post_install
  grep -q 'url: "nats-leaf://sapphire:pw@mbp2.tail1234.ts.net:7422"' "$c"
  [ "$(grep -c '      nkey:' "$c")" = 1 ]
  # alone, with a join: a leaf of it, named for the bus
  printf '' > "$HOME/.config/nats/nats.local.env"
  printf '{"host":"third","seed":"%s","leaves":[],"hubs":[{"hub":"sapphire","spaces":["acmeops001"]}]}\n' "$T/dvm/bus.nk" > "$STUB/bus.json"
  ANFS_HOST=third ANFS_SERVICE_OS=macos hook post_install
  grep -qx 'server_name: anfs-third' "$c"
  grep -q 'url: "nats-leaf://sapphire:7422"' "$c"
  grep -qx 'ANFS_NATS_HUB_DOMAIN=sapphire' "$NS/link.env"
  # no key: not joined, said
  rm "$T/dvm/bus.nk"
  ANFS_HOST=third ANFS_SERVICE_OS=macos run hook post_install
  [[ "$output" == *"this device has no bus key"* ]]
  not grep -q 'remotes' "$c"
}
