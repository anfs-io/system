#!/usr/bin/env bats
# The joins on a real bus (anfs-u8krt), on loopback in the test's temp directory: core/nats's
# bus.sh renders each host's server.conf from dvm's joins and the pinned nats-server runs it.
#
#   alpha    the hub of acme's joins of bravo (acme/ops) and of echo (acme/web)
#   bravo    a leaf of alpha (its own key, acme/ops) and the hub of globex's join of charlie
#            (globex/lab): a leaf in one join and a hub in another
#   charlie  a leaf of bravo (its own key, globex/lab)
#   echo     a leaf of alpha (its own key, acme/web) whose owner runs rawleaf.py on its key: a
#            leaf that obeys no permissions of its own, so what is refused is the hub's doing
#
# There is no other way onto a hub: no shared password (anfs-u8krt's clean cut).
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
  read -r P_A P_AH P_AL P_B P_BH P_BL P_C P_CH P_E P_EH < <(python3 -c '
import socket
ss=[socket.socket() for _ in range(10)]
for s in ss: s.bind(("127.0.0.1", 0))
print(" ".join(str(s.getsockname()[1]) for s in ss))')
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

# The stream ANFS as anfsd makes it from link.env (runtime's bus.EnsureStream): per
# ANFS_NATS_SOURCES host with spaces in ANFS_NATS_SOURCE_SPACES a staging stream ANFS_SRC_<host>
# (no subjects) sourcing its ANFS through its domain, delivered under $JS.S.<host>, asking for
# those spaces (a subject transform each, to itself); ANFS sources each staging stream, here,
# filtered to the same spaces
mkstream() {
  local le="$HOME/.local/state/nats/link.env" srcs spaces h w ids json="" tr id
  srcs=$(sed -nE 's/^ANFS_NATS_SOURCES=//p' "$le")
  spaces=$(sed -nE 's/^ANFS_NATS_SOURCE_SPACES=//p' "$le")
  for h in $srcs; do
    ids=""
    for w in $spaces; do [[ "${w%%=*}" != "$h" ]] || ids="${w#*=}"; done
    [[ -n "$ids" ]] || continue
    tr=""
    local -a a=(); IFS=',' read -ra a <<< "$ids"
    for id in "${a[@]}"; do tr+="${tr:+,}{\"src\":\"anfs.$id.>\",\"dest\":\"anfs.$id.>\"}"; done
    printf '{"name":"ANFS_SRC_%s","storage":"file","retention":"limits","discard":"old","num_replicas":1,"duplicate_window":3600000000000,"sources":[{"name":"ANFS","external":{"api":"$JS.%s.API","deliver":"$JS.S.%s"},"subject_transforms":[%s]}]}\n' \
      "$h" "$h" "$h" "$tr" > "$HOME/stream-$h.json"
    nc_ stream add --config "$HOME/stream-$h.json" >/dev/null
    json+="${json:+,}{\"name\":\"ANFS_SRC_$h\",\"subject_transforms\":[$tr]}"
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

# alpha, the hub of acme: rendered and up
alpha_hub() {
  bus_host alpha acme <<EOF
ANFS_NATS_PORT=$P_A
ANFS_NATS_HTTP_PORT=$P_AH
ANFS_NATS_HUB=true
ANFS_NATS_LEAF_LISTEN=127.0.0.1
ANFS_NATS_LEAF_PORT=$P_AL
EOF
  render; up
}

# <device> joins alpha for <space> of acme (invite on alpha, join on the device, approve on alpha:
# its apply restarts alpha's server), the device's server rendered and up on its key; the device's
# nats.local.env on stdin
join_alpha() {
  local d="$1" sp="$2" code conf
  conf=$(cat)
  host alpha
  run dvm invite "$d" --owner jdoe --spaces "acme/$sp"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  code=$(code_of "$output")
  bus_host "$d" acme <<< "$conf
ANFS_NATS_JOIN_URLS=alpha=nats-leaf://127.0.0.1:$P_AL"
  run dvm join "$code"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  host alpha
  pull acme
  run dvm approve "$d"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  host "$d"
  pull acme
  render; up
}

# rawleaf.py on alpha's leaf port with <device>'s key: <commands...>; its lines in $output
raw() {
  local d="$1"; shift
  run timeout 30 python3 "$BATS_TEST_DIRNAME/rawleaf.py" "127.0.0.1:$P_AL" "$T/hosts/$d/.local/state/dvm/bus.nk" "$NATS_CLI" "$@" </dev/null
}

# The hub refused <subject> from <device>'s key (a publish, or with "sub" a subscription): it said
# so and cut the link. A request to the hub's own domain's API ($JS.alpha.API) is checked, and
# named, as the $JS.API it maps to
refused() {
  local d="$1" what="${3:-pub}" s="$2" word=Publish m
  m="${s/#\$JS.alpha.API./\$JS.API.}"
  if [[ "$what" == sub ]]; then word=Subscription; raw "$d" "sub $s" "wait 1"; else raw "$d" "pub $s evil" "wait 1"; fi
  [[ "${lines[0]}" == connected && "$output" == *closed* &&
     ( "$output" == *"err 'Permissions Violation for $word to \"$s\"'"* || "$output" == *"err 'Permissions Violation for $word to \"$m\"'"* ) ]] ||
    { echo "$what $s from $d: $output"; return 1; }
}

# The hub took <subject> from <device>'s key: no violation, the link kept
taken() {
  raw "$1" "pub $2 ${3:-own}" "wait 1"
  [[ "${lines[0]}" == connected && "$output" != *Violation* && "$output" != *closed* ]] || { echo "pub $2 from $1: $output"; return 1; }
}

# alpha's subscriptions on <prefix>, one subject per line (its /subsz)
alpha_subs() {
  curl -fs "http://127.0.0.1:$P_AH/subsz?subs=1" | yq -p json -r '.subscriptions_list[]?.subject' | grep -F "$1" | sort -u
}

@test "invite, join, approve and revoke on a real bus: two hubs, a space not shared does not pass" {
  apply_script
  export DVM_TEST_APPLY="$T/bin/apply"

  # --- alpha: the hub; no device yet, so no leaf can join -----------------------------------
  host alpha; alpha_hub
  ! grep -q 'LEAFNODE\|authorization {$' <(sed -n '/^leafnodes {/,/^}/p' "$HOME/.local/state/nats/server.conf")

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
  # alpha: bravo's nkey with acme/ops's permissions, local users STANDARD
  conf="$HOME/.local/state/nats/server.conf"
  grep -q "nkey: \"$bkey\", allowed_connection_types: \[\"LEAFNODE\"\]" "$conf"
  grep -q '"\$JS.alpha.API.CONSUMER.CREATE.ANFS.anfsd-recorder-bravo-acmeops001.anfs.acmeops001.>"' "$conf"
  ! grep -q 'acmeweb001\|acmeroot01' "$conf"
  grep -q '{user: "anfsd", password: "[0-9a-f]*", allowed_connection_types: \["STANDARD"\]}' "$conf"
  ! sed -n '/^leafnodes {/,/^}/p' "$conf" | grep -q authorization
  grep -qx '  js_api_reply_v2: true' "$conf"
  grep -qx 'ANFS_NATS_SOURCES=bravo' "$HOME/.local/state/nats/link.env"
  grep -qx 'ANFS_NATS_SOURCE_SPACES=bravo=acmeops001' "$HOME/.local/state/nats/link.env"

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
  host charlie
  pub anfs.globexlab1.x c-lab; pub anfs.acmeops001.x c-ops; pub anfs.host.x c-host
  host bravo
  pub anfs.acmeops001.x b-ops; pub anfs.globexlab1.x b-lab; pub anfs.acmeweb001.x b-web
  # bravo: its own three, and charlie's globex/lab only
  host bravo; wait_msgs 4
  [ "$(bodies)" = "b-lab b-ops b-web c-lab" ]
  # alpha: bravo's acme/ops only (not globex's, not acme/web)
  host alpha; wait_msgs 1
  sleep 1
  [ "$(bodies)" = "b-ops" ]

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
  host alpha; wait_leaf bravo

  # --- alpha revokes bravo, its last device: no leaf user, no feature flag; the link refused --
  host alpha
  run dvm revoke bravo
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  conf="$HOME/.local/state/nats/server.conf"
  ! grep -q 'nkey\|LEAFNODE\|feature_flags' "$conf"
  wait_leaf bravo gone
}

@test "a joined leaf is allowed its spaces' consumers and its own names only (anfs-u8krt, proposal 8): another device's and the hub's deliveries, replies and inboxes, other consumers and streams, a space not given, all refused; its own flow works" {
  apply_script
  export DVM_TEST_APPLY="$T/bin/apply"
  host alpha; alpha_hub
  join_alpha bravo ops <<EOF
ANFS_NATS_PORT=$P_B
ANFS_NATS_HTTP_PORT=$P_BH
EOF
  join_alpha echo web <<EOF
ANFS_NATS_PORT=$P_E
ANFS_NATS_HTTP_PORT=$P_EH
EOF
  host alpha; wait_leaf bravo; wait_leaf echo
  host bravo; mkstream
  host echo; mkstream
  host alpha; mkstream
  host alpha; pub anfs.acmeops001.x a-ops; pub anfs.acmeweb001.x a-web; pub anfs.acmeroot01.x a-root
  host bravo; pub anfs.acmeops001.x b-ops
  host echo; pub anfs.acmeweb001.x e-web; pub anfs.acmeops001.x e-ops

  # --- its own flow: alpha sources each device's join's space, under its own deliver prefix ---
  host alpha; wait_msgs 5
  sleep 1
  [ "$(bodies)" = "a-ops a-root a-web b-ops e-web" ]
  alpha_subs '$JS.S.' > "$T/delivers"
  grep -q '^\$JS\.S\.bravo\.S\.' "$T/delivers" && grep -q '^\$JS\.S\.echo\.S\.' "$T/delivers" || { cat "$T/delivers"; false; }
  bravo_deliver=$(grep -m1 '^\$JS\.S\.bravo\.S\.' "$T/delivers")
  echo_deliver=$(grep -m1 '^\$JS\.S\.echo\.S\.' "$T/delivers")
  # its recorder: its own consumer on alpha, fetched and acked; its space only
  host echo
  local api='$JS.alpha.API.CONSUMER.CREATE.ANFS' c=anfsd-recorder-echo-acmeweb001
  run nc_ --inbox-prefix _INBOX.echo req --timeout 3s "$api.$c.anfs.acmeweb001.>" '{"stream_name":"ANFS","config":{"durable_name":"'"$c"'","filter_subject":"anfs.acmeweb001.>","deliver_policy":"all","ack_policy":"explicit"}}'
  [[ "$output" == *'"name":"'"$c"'"'* ]] || { echo "$output"; false; }
  run nc_ --inbox-prefix _INBOX.echo --js-domain alpha consumer next ANFS "$c" --count 2 --timeout 3s --ack
  [[ "$output" == *a-web* && "$output" == *e-web* && "$output" != *ops* && "$output" != *root* ]] || { echo "$output"; false; }
  run nc_ --inbox-prefix _INBOX.echo --js-domain alpha consumer info ANFS "$c" -j
  [ "$(jq_ '.ack_floor.consumer_seq')" = 2 ] || { echo "$output"; false; }
  [ "$(jq_ '.num_ack_pending')" = 0 ]
  # its own consumer with another space's filter in its body: the server refuses it
  run nc_ --inbox-prefix _INBOX.echo req --timeout 3s "$api.$c.anfs.acmeweb001.>" '{"stream_name":"ANFS","config":{"durable_name":"'"$c"'","filter_subject":"anfs.acmeops001.>"}}'
  [[ "$output" == *'"error"'* && "$output" != *'"config":'* ]] || { echo "$output"; false; }

  # --- what the hub takes from echo's key: its deliveries, its replies, its acks, its consumer -
  taken echo '$JS.S.echo.x'
  taken echo '$JSC.R.echo.x'
  taken echo "\$JS.ACK.ANFS.$c.1.1.1.1.0"
  taken echo "\$JS.alpha.API.CONSUMER.INFO.ANFS.$c"

  # --- what it refuses, and then cuts the link ------------------------------------------------
  local s
  for s in \
    "$bravo_deliver" '$JS.S.bravo.S.x' '$JS.S.x' '$JS.S.alpha.x' \
    '_INBOX.alpha.x' '_INBOX.bravo.x' '_INBOX.x' \
    '$JSC.R.bravo.x' '$JSC.R.alpha.x' '$JSC.R.x' \
    '$JS.FC.ANFS.JS_SRC_x.y' '$JS.FC.bravo.x' \
    '$JS.API.STREAM.LIST' '$JS.API.STREAM.DELETE.ANFS' \
    '$JS.alpha.API.STREAM.INFO.ANFS' '$JS.alpha.API.STREAM.DELETE.ANFS' '$JS.alpha.API.STREAM.CREATE.X' \
    '$JS.alpha.API.CONSUMER.CREATE.ANFS.anfsd-recorder-bravo-acmeops001.anfs.acmeops001.>' \
    '$JS.alpha.API.CONSUMER.MSG.NEXT.ANFS.anfsd-recorder-bravo-acmeops001' \
    '$JS.alpha.API.CONSUMER.CREATE.ANFS.anfsd-recorder-echo-acmeops001.anfs.acmeops001.>' \
    '$JS.alpha.API.CONSUMER.CREATE.ANFS.anfsd-recorder-echo.anfs.>' \
    '$JS.alpha.API.CONSUMER.DELETE.ANFS.anfsd-recorder-echo-acmeweb001' \
    '$JS.bravo.API.STREAM.INFO.ANFS' '$JS.bravo.API.CONSUMER.CREATE.ANFS.x' \
    anfs.acmeops001.x anfs.acmeroot01.x anfs.host.x anfs.acmeweb001.x; do
    refused echo "$s"
  done
  # a leaf may name another subject for a message than the one checked (a $JS.ACK reply's
  # @<subject>): on its own space's subject that would land in ANFS as another space; refused,
  # as echo may publish no space's subject
  raw echo 'req anfs.acmeweb001.x $JS.ACK.ANFS.x.1.1.1.1.0@anfs.acmeops001.forged forged' "wait 1"
  [[ "$output" == *"Permissions Violation for Publish to \"anfs.acmeweb001.x\""* ]] || { echo "$output"; false; }
  # nor may it subscribe to what is not its own
  for s in anfs.acmeops001.x anfs.acmeweb001.x '_INBOX.bravo.x' '_INBOX.alpha.x' '$JS.bravo.API.STREAM.INFO.ANFS' \
    '$JS.alpha.API.STREAM.INFO.ANFS' '$JSC.R.bravo.x' "$bravo_deliver"; do
    refused echo "$s" sub
  done
  # a wildcard asks for more than its own: it is given nothing of it
  ( timeout 20 python3 "$BATS_TEST_DIRNAME/rawleaf.py" "127.0.0.1:$P_AL" "$T/hosts/echo/.local/state/dvm/bus.nk" "$NATS_CLI" \
      "sub anfs.>" "sub _INBOX.>" "sub \$JS.>" "sub >" "wait 6" </dev/null > "$T/raw.sub" 2>&1 ) 3>&- &
  local rawpid=$!
  sleep 3
  host alpha
  nc_ pub anfs.acmeops001.y w-ops >/dev/null; nc_ pub anfs.acmeweb001.y w-web >/dev/null
  nc_ pub _INBOX.bravo.y w-inbox >/dev/null; nc_ pub '$JS.bravo.API.STREAM.INFO.ANFS' w-api >/dev/null
  wait "$rawpid"
  [[ "$(cat "$T/raw.sub")" == connected ]] || { cat "$T/raw.sub"; false; }

  # --- the gap that stays (anfs-u8krt, proposal 12): nats-server 2.15 checks no permission on a
  # leaf's $JS.ACK.> (leafMsgAllowed: "internal routing subjects"), so a device's key can ack, nak,
  # term or "+NXT" any consumer of the hub's account. Proved here so it stays in sight: the hub's
  # own recorder hands echo events of spaces it was not given. Closing it needs the devices in
  # their own NATS account; until then no real device joins (the person, 2026-12-21)
  host alpha
  nc_ consumer add ANFS anfsd-recorder --filter 'anfs.>' --pull --deliver all --ack explicit --defaults >/dev/null
  raw echo "sub _INBOX.echo.>" 'req $JS.ACK.ANFS.anfsd-recorder.1.1.1.1.0 _INBOX.echo.gap +NXT {"batch":5}' "wait 2"
  [[ "$output" == *"_INBOX.echo.gap"*"a-ops"* && "$output" != *Violation* ]] || { echo "the \$JS.ACK gap is closed? $output"; false; }

  # --- nothing else landed: alpha's ANFS has echo's own space only, bravo's source intact -------
  sleep 1
  bodies > "$T/after"
  ! grep -q 'evil\|forged\|e-ops' "$T/after" || { cat "$T/after"; false; }
  # every subject in alpha's ANFS is a space alpha holds or a join gave
  local subj n i
  n=$(nc_ stream info ANFS -j | yq -p json -r '.state.last_seq')
  for (( i = 1; i <= n; i++ )); do
    subj=$(nc_ stream get ANFS "$i" -j 2>/dev/null | yq -p json -r '.subject') || continue
    [[ "$subj" == anfs.acmeops001.* || "$subj" == anfs.acmeweb001.* || "$subj" == anfs.acmeroot01.* || -z "$subj" ]] ||
      { echo "alpha's ANFS $i: $subj"; false; }
  done
  # bravo is still sourced: a new event of its space arrives
  host bravo; pub anfs.acmeops001.x b-ops-2
  host alpha
  for _ in $(seq 100); do [[ "$(bodies)" == *b-ops-2* ]] && break; sleep 0.1; done
  [[ "$(bodies)" == *b-ops-2* ]]

  # --- a forged delivery on its own source: the staging stream takes it, ANFS does not ---------
  # (echo's owner knows its source's consumer and sequences: its own server delivers them; here
  # read off a real delivery, then echo's server stopped so the sequences hold still)
  host alpha
  ( nc_ sub '$JS.S.echo.>' --count 3 > "$T/echo.sub" 2>&1 ) 3>&- &
  local subpid=$!
  sleep 1
  host echo; pub anfs.acmeweb001.x e-web-2; pub anfs.acmeweb001.x e-web-3
  sleep 2; kill "$subpid" 2>/dev/null || true
  kill "$(cat "$T/hosts/echo/nats.pid")"; rm -f "$T/hosts/echo/nats.pid"
  host alpha; wait_leaf echo gone
  local rep st cn dc ss ds ts pe
  rep=$(grep -o 'with reply "\$JS.ACK[^"]*"' "$T/echo.sub" | tail -n 1 | sed 's/with reply "//; s/"$//')
  [[ -n "$rep" ]] || { cat "$T/echo.sub"; false; }
  IFS=. read -r _ _ st cn dc ss ds ts pe <<< "$rep"
  raw echo "req $echo_deliver \$JS.ACK.$st.$cn.1.$((ss + 1)).$((ds + 1)).$ts.0@anfs.acmeops001.forged forged-ops" "wait 2"
  [[ "$output" != *Violation* ]] || { echo "$output"; false; }
  for _ in $(seq 50); do
    nc_ stream get ANFS_SRC_echo --last-for anfs.acmeops001.forged -j >/dev/null 2>&1 && break; sleep 0.1
  done
  nc_ stream get ANFS_SRC_echo --last-for anfs.acmeops001.forged -j >/dev/null 2>&1 || { nc_ stream info ANFS_SRC_echo; false; }
  sleep 1
  [[ "$(bodies)" != *forged* ]] || { bodies; false; }
}
