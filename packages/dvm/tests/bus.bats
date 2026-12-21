#!/usr/bin/env bats
# The joins on a real bus (anfs-u8krt), on loopback in the test's temp directory: core/nats's
# bus.sh renders each host's server.conf from dvm's joins and the pinned nats-server runs it.
#
#   alpha    the hub of acme's join of bravo (acme/ops), and of delta's old shared password
#   bravo    a leaf of alpha (its own key, acme/ops) and the hub of globex's join of charlie
#            (globex/lab): a leaf in one join and a hub in another
#   charlie  a leaf of bravo (its own key, globex/lab)
#   delta    a leaf of alpha on its shared password, from before the joins: never stranded
#
# Each host's stream ANFS is made as anfsd makes it from link.env (its sources, filtered to a
# join's spaces), with the nats CLI; anfsd's own side (its recorder by space) is runtime's Go
# test (internal/recorder, TestJoinSpaces). Skipped without the pinned nats-server and nats CLI
# (~/.local/share/nats) or python3 (free ports). Nothing of the real bus is touched: every port
# is a free one on 127.0.0.1, every file in the temp HOMEs, every server stopped at the end.
#   timeout 600 bats packages/dvm/tests/bus.bats </dev/null

load helper

setup() {
  dvm_setup
  real_nats
  command -v python3 >/dev/null || skip "no python3 for free ports"
  command -v curl >/dev/null || skip "no curl for the servers' monitoring"
  BUS="$PKG/../nats/home/.local/lib/anfs.d/nats/bus.sh"
  local p
  read -r P_A P_AH P_AL P_B P_BH P_BL P_C P_CH P_D P_DH < <(python3 -c '
import socket
ss=[socket.socket() for _ in range(10)]
for s in ss: s.bind(("127.0.0.1", 0))
print(" ".join(str(s.getsockname()[1]) for s in ss))')
  export ANFS_NATS_LEAF_DELTA=pw-delta-not-real
}

teardown() {
  local f
  for f in "$T"/hosts/*/nats.pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

# A host with its nats.env (core/nats's) and nats.local.env (stdin), the nats CLI in its bin
bus_host() {
  local name="$1"; shift
  host "$name" "$@"
  mkdir -p "$HOME/.config/nats"
  ln -sfn "$PKG/../nats/home/.config/nats/nats.env" "$HOME/.config/nats/nats.env"
  cat > "$HOME/.config/nats/nats.local.env"
  ln -sfn "$NATS_CLI" "$HOME/.local/bin/nats"
}

# core/nats's render of this host's server.conf and link.env (as anfs bus reload nats does)
render() {
  bash -c 'source "$1/bash.sh"; source "$1/paths.sh"; source "$1/service.sh"; source "$2"
    anfs_bus_paths; anfs_bus_nats_users; anfs_bus_nats_conf' _ "$LIB" "$BUS"
}

# (Re)start this host's nats-server on its server.conf; wait until it answers
up() {
  local pid
  [[ ! -f "$HOME/nats.pid" ]] || { kill "$(cat "$HOME/nats.pid")" 2>/dev/null || true; sleep 0.5; }
  "$NATS_SERVER" -c "$HOME/.local/state/nats/server.conf" -l "$HOME/nats.log" </dev/null >/dev/null 2>&1 &
  echo $! > "$HOME/nats.pid"
  for _ in $(seq 50); do curl -fs "http://127.0.0.1:$(http_port)/healthz" >/dev/null 2>&1 && return 0; sleep 0.1; done
  cat "$HOME/nats.log" >&2; return 1
}

http_port() { sed -nE 's/^ANFS_NATS_HTTP_PORT=//p' "$HOME/.config/nats/nats.local.env"; }

# The leaf connections this host's server has (its leafz): "<name>" per line
leafz() { curl -fs "http://127.0.0.1:$(http_port)/leafz" | yq -p json -r '.leafs[]? | .name'; }

# Wait until <host's> leafz lists <name> (or, with "gone", does not)
wait_leaf() {
  local want="$1" how="${2:-up}"
  for _ in $(seq 100); do
    if leafz | grep -qx "anfs-$want"; then [[ "$how" == up ]] && return 0; else [[ "$how" == gone ]] && return 0; fi
    sleep 0.1
  done
  echo "leafz of $ANFS_HOST: $(leafz | tr '\n' ' ') (want anfs-$want $how)" >&2
  return 1
}

# The nats CLI as this host's admin (its password from STATE, in the environment only)
nc_() {
  NATS_URL="nats://127.0.0.1:$(sed -nE 's/^ANFS_NATS_PORT=//p' "$HOME/.config/nats/nats.local.env")" \
    NATS_USER=admin NATS_PASSWORD="$(< "$HOME/.local/state/nats/users/admin")" "$NATS_CLI" "$@"
}

# The stream ANFS as anfsd makes it from link.env: a source per ANFS_NATS_SOURCES host, filtered
# to its ANFS_NATS_SOURCE_SPACES (a subject transform per space, to itself)
mkstream() {
  local le="$HOME/.local/state/nats/link.env" srcs spaces h w ids json=""
  srcs=$(sed -nE 's/^ANFS_NATS_SOURCES=//p' "$le")
  spaces=$(sed -nE 's/^ANFS_NATS_SOURCE_SPACES=//p' "$le")
  for h in $srcs; do
    ids=""
    for w in $spaces; do [[ "${w%%=*}" != "$h" ]] || ids="${w#*=}"; done
    local tr=""
    if [[ -n "$ids" ]]; then
      local id; local -a a=(); IFS=',' read -ra a <<< "$ids"
      for id in "${a[@]}"; do tr+="${tr:+,}{\"src\":\"anfs.$id.>\",\"dest\":\"anfs.$id.>\"}"; done
      tr=",\"subject_transforms\":[$tr]"
    fi
    json+="${json:+,}{\"name\":\"ANFS\",\"external\":{\"api\":\"\$JS.$h.API\"}$tr}"
  done
  printf '{"name":"ANFS","subjects":["anfs.>"],"storage":"file","retention":"limits","discard":"old","num_replicas":1,"duplicate_window":3600000000000,"sources":[%s]}\n' "$json" > "$HOME/stream.json"
  nc_ stream add --config "$HOME/stream.json" >/dev/null
}

pub() { nc_ pub "$1" "$2" -H "Nats-Msg-Id:$2" >/dev/null 2>&1; }

# The bodies in this host's ANFS, sorted, space-separated
bodies() {
  local n i out=""
  n=$(nc_ stream info ANFS -j | yq -p json -r '.state.messages')
  for (( i = 1; i <= n; i++ )); do out+="$(nc_ stream get ANFS "$i" -j 2>/dev/null | yq -p json -r '.data' | base64 -d 2>/dev/null) "; done
  tr ' ' '\n' <<< "$out" | awk NF | sort | paste -sd' ' -
}

# Wait until this host's ANFS holds <n> messages
wait_msgs() {
  for _ in $(seq 100); do
    [[ "$(nc_ stream info ANFS -j 2>/dev/null | yq -p json -r '.state.messages')" == "$1" ]] && return 0
    sleep 0.1
  done
  echo "$ANFS_HOST's ANFS: $(bodies) (want $1)" >&2; return 1
}

# The bus's apply on a hub, for dvm (DVM_BUS_RELOAD): render, then restart this host's server
apply_script() {
  cat > "$T/bin/apply" <<EOF
#!/usr/bin/env bash
set -e
bash -c 'source "\$1/bash.sh"; source "\$1/paths.sh"; source "\$1/service.sh"; source "\$2"
  anfs_bus_paths; anfs_bus_nats_users; anfs_bus_nats_conf' _ "$LIB" "$BUS"
[[ ! -f "\$HOME/nats.pid" ]] || { kill "\$(cat "\$HOME/nats.pid")" 2>/dev/null || true; sleep 0.5; }
"$NATS_SERVER" -c "\$HOME/.local/state/nats/server.conf" -l "\$HOME/nats.log" </dev/null >/dev/null 2>&1 &
echo \$! > "\$HOME/nats.pid"
sleep 1
EOF
  chmod +x "$T/bin/apply"
}

@test "invite, join, approve and revoke on a real bus: two hubs, a space not shared does not pass, an old leaf never stranded" {
  apply_script
  export DVM_TEST_APPLY="$T/bin/apply"

  # --- alpha: the hub, with delta's old shared password; delta joins on it -----------------
  bus_host alpha acme <<EOF
ANFS_NATS_PORT=$P_A
ANFS_NATS_HTTP_PORT=$P_AH
ANFS_NATS_HUB=true
ANFS_NATS_LEAF_LISTEN=127.0.0.1
ANFS_NATS_LEAF_PORT=$P_AL
ANFS_NATS_LEAVES=delta
EOF
  render; up
  grep -q '^  authorization {' "$HOME/.local/state/nats/server.conf"
  bus_host delta acme <<EOF
ANFS_NATS_PORT=$P_D
ANFS_NATS_HTTP_PORT=$P_DH
ANFS_NATS_LEAF_URL=nats-leaf://127.0.0.1:$P_AL
ANFS_NATS_HUB_NAME=alpha
EOF
  render; up
  host alpha; wait_leaf delta

  # --- acme's join: alpha invites bravo for acme/ops; bravo joins with a real key ----------
  host alpha
  run dvm invite bravo --owner jdoe --spaces acme/ops
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  code=$(code_of "$output")
  bus_host bravo acme globex <<EOF
ANFS_NATS_PORT=$P_B
ANFS_NATS_HTTP_PORT=$P_BH
ANFS_NATS_HUB=true
ANFS_NATS_LEAF_LISTEN=127.0.0.1
ANFS_NATS_LEAF_PORT=$P_BL
ANFS_NATS_JOIN_URLS=alpha=nats-leaf://127.0.0.1:$P_AL
EOF
  run dvm join "$code"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  bkey=$(rec acme bravo '.identities.bus')
  host alpha
  run dvm approve bravo
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"applied"* ]]
  # alpha: bravo's nkey with acme/ops's permissions; delta's password kept, local users STANDARD
  conf="$HOME/.local/state/nats/server.conf"
  grep -q "nkey: \"$bkey\", allowed_connection_types: \[\"LEAFNODE\"\]" "$conf"
  grep -q '"anfs.acmeops001.>", "\$JS.alpha.API.CONSUMER.CREATE.ANFS.anfsd-recorder-bravo-acmeops001.anfs.acmeops001.>"' "$conf"
  ! grep -q 'acmeweb001\|acmeroot01' "$conf"
  grep -q '{user: "delta", password: "pw-delta-not-real", allowed_connection_types: \["LEAFNODE"\]}' "$conf"
  grep -q '{user: "anfsd", password: "[0-9a-f]*", allowed_connection_types: \["STANDARD"\]}' "$conf"
  ! sed -n '/^leafnodes {/,/^}/p' "$conf" | grep -q authorization
  grep -qx 'ANFS_NATS_SOURCES=delta bravo' "$HOME/.local/state/nats/link.env"
  grep -qx 'ANFS_NATS_SOURCE_SPACES=bravo=acmeops001' "$HOME/.local/state/nats/link.env"
  # delta, on its shared password, is back after alpha's restart: never stranded
  wait_leaf delta

  # --- globex's join: bravo invites charlie for globex/lab ---------------------------------
  host bravo
  run dvm invite charlie --owner globex --spaces globex/lab
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  code=$(code_of "$output")
  bus_host charlie globex <<EOF
ANFS_NATS_PORT=$P_C
ANFS_NATS_HTTP_PORT=$P_CH
ANFS_NATS_JOIN_URLS=bravo=nats-leaf://127.0.0.1:$P_BL
EOF
  run dvm join "$code"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  ckey=$(rec globex charlie '.identities.bus')
  host bravo
  pull acme globex
  run dvm approve charlie
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # bravo: the hub of charlie and a leaf of alpha, in one server
  conf="$HOME/.local/state/nats/server.conf"
  grep -q "nkey: \"$ckey\"" "$conf"
  grep -q "url: \"nats-leaf://127.0.0.1:$P_AL\"" "$conf"
  grep -q '      nkey: "SU' "$conf"
  [ "$(grep -c '^leafnodes {' "$conf")" = 1 ]
  le="$HOME/.local/state/nats/link.env"
  grep -qx 'ANFS_NATS_ROLE=hub' "$le"
  grep -qx 'ANFS_NATS_SOURCE_SPACES=charlie=globexlab1' "$le"
  grep -qx 'ANFS_NATS_HUBS=alpha=acmeops001' "$le"
  [ "$(stat -f %Lp "$conf" 2>/dev/null || stat -c %a "$conf")" = 600 ]
  host alpha; wait_leaf bravo
  host charlie
  pull globex
  render; up
  grep -qx 'ANFS_NATS_ROLE=leaf' "$HOME/.local/state/nats/link.env"
  grep -qx 'ANFS_NATS_HUBS=bravo=globexlab1' "$HOME/.local/state/nats/link.env"
  host bravo; wait_leaf charlie

  # --- the streams, as anfsd makes them; events in shared and unshared spaces ---------------
  host charlie; mkstream
  host bravo; mkstream
  host alpha; mkstream
  host delta; mkstream
  host charlie
  pub anfs.globexlab1.x c-lab; pub anfs.acmeops001.x c-ops; pub anfs.host.x c-host
  host bravo
  pub anfs.acmeops001.x b-ops; pub anfs.globexlab1.x b-lab; pub anfs.acmeweb001.x b-web
  host delta
  pub anfs.acmeroot01.x d-root
  # bravo: its own three, and charlie's globex/lab only
  host bravo; wait_msgs 4
  [ "$(bodies)" = "b-lab b-ops b-web c-lab" ]
  # alpha: bravo's acme/ops only (not globex's, not acme/web), and delta's whole (its password)
  host alpha; wait_msgs 2
  sleep 1
  [ "$(bodies)" = "b-ops d-root" ]

  # --- charlie's consumers on bravo: its join's space only ---------------------------------
  host charlie
  local api='$JS.bravo.API.CONSUMER.CREATE.ANFS'
  cfg='{"stream_name":"ANFS","config":{"durable_name":"anfsd-recorder-charlie-globexlab1","filter_subject":"anfs.globexlab1.>","deliver_policy":"all","ack_policy":"explicit"}}'
  run nc_ --inbox-prefix _INBOX.charlie req --timeout 3s "$api.anfsd-recorder-charlie-globexlab1.anfs.globexlab1.>" "$cfg"
  [[ "$output" == *consumer_create_response* && "$output" == *'"name":"anfsd-recorder-charlie-globexlab1"'* ]] || { echo "$output"; false; }
  run nc_ --inbox-prefix _INBOX.charlie --js-domain bravo consumer next ANFS anfsd-recorder-charlie-globexlab1 --count 5 --timeout 2s
  [[ "$output" == *b-lab* && "$output" == *c-lab* ]] || { echo "$output"; false; }
  [[ "$output" != *b-ops* && "$output" != *b-web* ]]
  # a consumer of another space, of everything, or under another name: no answer (denied)
  for s in "anfsd-recorder-charlie-acmeops001.anfs.acmeops001.>" "anfsd-recorder-charlie.anfs.>" "x.anfs.globexlab1.>"; do
    run nc_ --inbox-prefix _INBOX.charlie req --timeout 2s "$api.$s" '{"stream_name":"ANFS","config":{"durable_name":"'"${s%%.*}"'","filter_subject":"'"${s#*.}"'"}}'
    [[ "$output" != *consumer_create_response* ]] || { echo "$s: $output"; false; }
  done
  # the default inboxes are not charlie's to receive
  run nc_ req --timeout 2s "$api.anfsd-recorder-charlie-globexlab1.anfs.globexlab1.>" "$cfg"
  [[ "$output" != *consumer_create_response* ]] || { echo "$output"; false; }
  # nor may it touch bravo's stream
  run nc_ --inbox-prefix _INBOX.charlie req --timeout 2s '$JS.bravo.API.STREAM.DELETE.ANFS' ''
  [[ "$output" != *stream_delete_response* ]] || { echo "$output"; false; }
  host bravo; [ "$(nc_ stream info ANFS -j | yq -p json -r '.state.messages')" = 4 ]

  # --- revoke: charlie's key leaves bravo; the link is refused --------------------------------
  host bravo
  run dvm revoke charlie
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  ! grep -q "$ckey" "$HOME/.local/state/nats/server.conf"
  ! grep -q 'ANFS_NATS_SOURCE_SPACES' "$HOME/.local/state/nats/link.env"
  wait_leaf charlie gone
  sleep 2
  ! leafz | grep -qx anfs-charlie
  # bravo's own join to alpha is untouched
  host alpha; wait_leaf bravo; wait_leaf delta

  # --- reversible: ANFS_NATS_JOINS=off renders as before the joins -------------------------
  host alpha
  echo ANFS_NATS_JOINS=off >> "$HOME/.config/nats/nats.local.env"
  render
  conf="$HOME/.local/state/nats/server.conf"
  ! grep -q 'nkey' "$conf"
  sed -n '/^leafnodes {/,/^}/p' "$conf" | grep -q '{user: "delta", password: "pw-delta-not-real"}'
  ! grep -q allowed_connection_types "$conf"
}
