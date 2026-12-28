#!/usr/bin/env bash
# anfs: the bus, NATS with JetStream and anfsd, as their packages (anfs/nats, anfs/anfsd) install
# them and `anfs bus` (anfs/anfsd's anfs-bus) runs them. anfs/nats's, ~/.local/lib/anfs.d/nats/
# (one link): the base (anfs/system) has no bus and ships nothing of it (the person,
# 2026-12-15); the bus stack installs anfs/nats and anfs/anfsd. One definition of each service, of NATS's
# rendered config and of where anfsd's binary is, so the hooks and anfs bus never disagree.
#
#   NATS     ~/.local/state/anfs/tools/nats/ (0700): server.conf (0600, rendered from nats.env: never edit),
#            users/{anfsd,admin,reader,<layer>...} (a password each, 64 hex, made once), port,
#            jetstream/ (the store), nats-server.log (macOS). Listens on 127.0.0.1:$ANFS_NATS_PORT
#            (47222: not 4222, which apps in containers publish), monitoring on
#            127.0.0.1:$ANFS_NATS_HTTP_PORT. Users: anfsd (publishes anfs.>, keeps the stream ANFS
#            and its consumers), admin (the person's CLI: anfs bus nats), reader (subscribes to
#            anfs.>, reads ANFS and keeps its own consumers; never publishes anfs.>: 03 hands it to
#            the ui; it reads the KV buckets too), an owner per KV bucket (ANFS_BUS_KV_OWNERS:
#            agm, ppm, wsm; anfs-1e99h): it writes its own bucket only (KV_<owner>, $KV.<owner>.>),
#            reads every bucket and watches them (kv.sh, the tools' client), and a publisher
#            per layer in ANFS_NATS_ORGANIZATIONS (nats.env: cnfs, lgat), named
#            after its namespace: it publishes its layer's subjects only, anfs.*.<layer>.> (never
#            anfs's anfs.*.anfs.> or another layer's), and reads as reader does (the spec,
#            anfs-io/events SPEC.md "The publisher user per layer"). Subjects are
#            anfs.<scope>.<type without io.>: anfs.<id>.anfs.run.completed, anfs.<id>.cnfs.<...>.
#   anfsd    ~/.local/share/anfs/tools/anfsd/<version>/anfsd (the pinned release, linked from ~/.local/bin),
#            or ANFS_ANFSD_BIN (anfsd.local.env: one built from source). Its state (cursors.json,
#            anfsd.pid, anfsd.log on macOS) is its own: anfs/anfsd's code gives the unit its log.
#   LINK     several hosts, one bus (remote-agents/03; the event spec 0.50.0, "Several hosts";
#            anfs/dvm's joins, anfs-u8krt): alone (the default), a hub (ANFS_NATS_HUB=true: a
#            leaf node listener on ANFS_NATS_LEAF_LISTEN:ANFS_NATS_LEAF_PORT only, never a
#            wildcard address) or a leaf (a device with an active join: dvm's). Each host's NATS
#            is its own JetStream domain, named after the host (anfs_event_host: ANFS_HOST, else
#            the short host name), its server anfs-<host>; nothing on anfs.> crosses the link by
#            itself (the device's remote denies it both ways): the hub's ANFS sources each
#            device's, filtered to its join's spaces; a device's anfsd records the hub's, by
#            space. A host reaches a hub only through an approved join with its own key: no
#            shared password, no other leaf user. link.env (0600) says what anfsd and anfs bus
#            need: ANFS_NATS_ROLE, ANFS_NATS_HOST (this host's name, any role: anfsd's host when
#            its environment has no ANFS_HOST), ANFS_NATS_DOMAIN, ANFS_NATS_SOURCES and
#            ANFS_NATS_SOURCE_SPACES (hub: the devices sourced, and each one's spaces),
#            ANFS_NATS_HUB_DOMAIN and ANFS_NATS_HUB_URL (a leaf: its first joined hub),
#            ANFS_NATS_HUBS (the hubs joined and their spaces, recorded by space).
#   JOINS    a device's joins (anfs/dvm: devices/<name>/device.yml, a join names a hub and the spaces
#            shared through it), the active ones, from `dvm __bus`. ACCOUNTS (config-file
#            accounts; anfs-u8krt's proposal 12): a hub's users and streams are in its account
#            HOST (jetstream/HOST in the store; a host's store is moved there when it becomes a
#            hub, anfs_bus_nats_load), each device in its own, DEVICE_<device>: its nkey, leaf
#            connections only (the local users STANDARD only, so a hub without devices takes no
#            leaf). Nothing crosses between the accounts but what they export and import, all
#            named after the device's spaces or itself (anfs_bus_device_names): the device gets
#            its recorder's consumers and their acks, HOST gets the device's stream's API, its
#            source's deliveries and flow control. A host with no devices renders no device
#            account; a host that is no hub has no accounts (NATS's global one). On the device,
#            a remote per joined hub signed with its key (its private half, dvm's, read into
#            server.conf), binding HOST when it is a hub too, and js_ack_fc_v2 (its source's flow
#            control named by its domain, so a hub can send it back to its account).
#   units    io.anfs.nats / anfs-nats.service; io.anfs.anfsd / anfsd.service (after NATS,
#            KillMode=process). lib/anfs/service.sh writes, loads and asks them.
#
# Functions and variables only, the bash floor. Needs paths.sh and service.sh; anfs_bus_paths
# loads nats.env and anfsd.env (anfs_tool_paths).

ANFS_BUS_NATS_USERS="anfsd admin reader"
# The owners of a KV bucket each (anfs-1e99h: current state, one bucket per owner, named after it):
# agm (its pause, its projection of the spaces' coordinators and routes), ppm (the packages'
# handlers, published at install and remove), wsm (its projection of the installed spaces,
# anfs-1e99h Q6). A user each, named after it: its own bucket written, every bucket read (kv.sh)
ANFS_BUS_KV_OWNERS="agm ppm wsm"
# A leaf's recorder's consumer on a hub it joined, for one space (anfsd's recorder.SpaceConsumer)
anfs_bus_space_consumer() { REPLY="anfsd-recorder-$1-$2"; }

# The active joins (dvm __bus, when dvm is installed) into
# ANFS_BUS_DEVICES (this host the hub: "<device>|<key>|<space ids, csv>" each), ANFS_BUS_JOINED
# (this host the device: "<hub>|<space ids, csv>" each) and ANFS_BUS_SEED (its key's private
# half's path). dvm's warnings pass through; dvm failing is a warning and no joins
anfs_bus_joins() {
  local dvm="${_ANFS_NATS_DVM:-}" json
  [[ -n "$dvm" ]] || { anfs_tool_bin dvm; dvm="$REPLY"; }
  ANFS_BUS_DEVICES=() ANFS_BUS_JOINED=() ANFS_BUS_SEED=""
  [[ -x "$dvm" ]] || return 0
  json=$(ANFS_LOG=off "$dvm" __bus </dev/null) || { echo "anfs: dvm __bus failed: no device joins rendered" >&2; return 0; }
  mapfile -t ANFS_BUS_DEVICES < <(yq -p json -r '.leaves[] | [.device, .key, (.spaces | join(","))] | join("|")' <<< "$json" | grep -v '^$')
  mapfile -t ANFS_BUS_JOINED < <(yq -p json -r '.hubs[] | [.hub, (.spaces | join(","))] | join("|")' <<< "$json" | grep -v '^$')
  ANFS_BUS_SEED=$(yq -p json -r '.seed // ""' <<< "$json")
}

# A joined hub's leaf URL, into REPLY: ANFS_NATS_JOIN_URLS's (<hub>=<url> ...), else
# nats-leaf://<hub>:7422 (its tailnet name)
_anfs_bus_join_url() {
  local w
  for w in ${ANFS_NATS_JOIN_URLS:-}; do
    [[ "${w%%=*}" != "$1" ]] || { REPLY="${w#*=}"; return 0; }
  done
  REPLY="nats-leaf://$1:7422"
}

# What crosses between this hub's account and a device's (anfs_bus_joins' "<device>|<key>|<ids>";
# anfs-u8krt's proposal 12), every subject named after one of the device's spaces or itself:
#   ANFS_BUS_GETS   what HOST exports to the device's account, per space: its recorder's consumer on
#                   ANFS by name and filter (anfs_bus_space_consumer: create, fetch, info) and that
#                   consumer's acks ($JS.ACK.ANFS.<consumer>.>, and the v2 form
#                   $JS.ACK.<hub>.*.ANFS.<consumer>.> when this hub is itself a device: its
#                   js_ack_fc_v2). The device asks for them as $JS.<hub>.API..., which NATS maps to
#                   $JS.API... in the device's account before the imports are matched
#   ANFS_BUS_GIVES  what the device's account exports to HOST, "<service|stream> <subject>": its
#                   JetStream API ($JS.<device>.API.>: the hub's requests of its stream, the hub
#                   trusting itself towards the device), its source's deliveries and heartbeats
#                   ($JS.S.<device>.>, a stream: anfsd stages a device's stream under that deliver
#                   prefix, ANFS_SRC_<device>, and ANFS takes only its spaces from there) and the flow
#                   control replies to its source ($JS.FC.<device>.>: the device's js_ack_fc_v2 names
#                   them by its domain)
# Nothing else crosses: HOST's JetStream API, its acks ($JS.ACK.> is not permission-checked from a
# leaf, which is why the devices have accounts), its inboxes and its subjects are not in a
# device's account at all, nor another device's. A device's events reach the hub by the sourcing
# only, never as anfs.> (a leaf may name another subject for a delivery than the one sent: a
# $JS.ACK reply's @<subject>; the staging stream's second, local filter is the one that counts)
anfs_bus_device_names() {
  local d key ids id c
  IFS='|' read -r d key ids <<< "$1"
  local -a sp=()
  IFS=',' read -ra sp <<< "$ids"
  ANFS_BUS_GETS=() ANFS_BUS_GIVES=()
  for id in "${sp[@]}"; do
    anfs_bus_space_consumer "$d" "$id"; c="$REPLY"
    ANFS_BUS_GETS+=("\$JS.API.CONSUMER.CREATE.ANFS.$c.anfs.$id.>" "\$JS.API.CONSUMER.MSG.NEXT.ANFS.$c"
      "\$JS.API.CONSUMER.INFO.ANFS.$c" "\$JS.ACK.ANFS.$c.>")
    [[ -z "${_ANFS_NATS_ACK_V2:-}" ]] || ANFS_BUS_GETS+=("\$JS.ACK.$ANFS_BUS_HOST.*.ANFS.$c.>")
  done
  ANFS_BUS_GIVES=("service \$JS.$d.API.>" "stream \$JS.S.$d.>" "service \$JS.FC.$d.>")
}

# A device's account on this hub, its config text into REPLY; HOST's side of it added to
# ANFS_BUS_HOST_EXPORTS and ANFS_BUS_HOST_IMPORTS (config lines)
_anfs_bus_device_account() {
  local d key s acc rt exports="" imports=""
  IFS='|' read -r d key _ <<< "$1"
  acc="DEVICE_$d"
  anfs_bus_device_names "$1"
  for s in "${ANFS_BUS_GETS[@]}"; do
    rt=""
    [[ "$s" != *.MSG.NEXT.* ]] || rt=", response_type: stream"
    ANFS_BUS_HOST_EXPORTS+=("{service: \"$s\", accounts: [\"$acc\"]$rt}")
    imports+="
      {service: {account: \"HOST\", subject: \"$s\"}}"
  done
  for s in "${ANFS_BUS_GIVES[@]}"; do
    ANFS_BUS_HOST_IMPORTS+=("{${s%% *}: {account: \"$acc\", subject: \"${s#* }\"}}")
    exports+="
      {${s%% *}: \"${s#* }\", accounts: [\"HOST\"]}"
  done
  REPLY="
  $acc: {
    users: [
      {nkey: \"$key\", allowed_connection_types: [\"LEAFNODE\"]}
    ]
    exports: [$exports
    ]
    imports: [$imports
      {service: {account: \"NONE\", subject: \"\$ANFS.NONE\"}, to: \"\$JS.API.INFO\"}
    ]
  }"
}

# The account this host's own users and streams are in: HOST on a hub (it has accounts, so its
# devices can have theirs), else NATS's global account $G; by server.conf as rendered, into REPLY
anfs_bus_nats_account() {
  REPLY='$G'
  ! grep -q '^accounts {' "$ANFS_NATS_STATE_HOME/server.conf" 2>/dev/null || REPLY=HOST
}

# 0 when this host's JetStream store is in the other account's directory than server.conf's
# (jetstream/$G or jetstream/HOST: a host that became a hub, or stopped being one), so NATS must
# stop for anfs_bus_nats_store before it starts on this server.conf; 2 when both hold streams
# (nothing can be moved), 1 when nothing is to move
anfs_bus_nats_store_due() {
  local js="$ANFS_NATS_STATE_HOME/jetstream" other
  anfs_bus_nats_account
  if [[ "$REPLY" == HOST ]]; then other='$G'; else other=HOST; fi
  [[ -d "$js/$other/streams" && -n "$(ls -A "$js/$other/streams" 2>/dev/null)" ]] || return 1
  [[ ! -d "$js/$REPLY/streams" || -z "$(ls -A "$js/$REPLY/streams" 2>/dev/null)" ]] || return 2
}

# Move this host's JetStream store to server.conf's account (its streams and consumers, as they
# are: NATS keeps no account name in them), with NATS stopped. Both holding streams: a warning,
# nothing moved (1)
anfs_bus_nats_store() {
  local js="$ANFS_NATS_STATE_HOME/jetstream" want other
  anfs_bus_nats_account; want="$REPLY"
  if [[ "$want" == HOST ]]; then other='$G'; else other=HOST; fi
  [[ -d "$js/$other/streams" && -n "$(ls -A "$js/$other/streams" 2>/dev/null)" ]] || return 0
  if [[ -d "$js/$want/streams" && -n "$(ls -A "$js/$want/streams" 2>/dev/null)" ]]; then
    echo "anfs: NATS's store has streams in both jetstream/$other and jetstream/$want: left as they are (server.conf uses $want)" >&2
    return 1
  fi
  rm -rf -- "${js:?}/$want"
  mv -- "$js/$other" "$js/$want" || return 1
  echo "anfs: NATS's store moved from jetstream/$other to jetstream/$want (this host's account)" >&2
}

# Load NATS's service on server.conf as rendered: when its store is in the other account's
# directory (anfs_bus_nats_store_due), NATS is stopped first (and waited for, up to 30 s) and the
# store moved
anfs_bus_nats_load() {
  local due=0
  anfs_bus_nats_store_due || due=$?
  # both hold streams: said, and NATS loaded on server.conf's (the other left as it is)
  [[ "$due" != 2 ]] || anfs_bus_nats_store || true
  if [[ "$due" == 0 ]]; then
    anfs_service_stop ANFS_BUS_SVC_NATS
    local i
    for (( i = 0; i < 60; i++ )); do
      anfs_service_state ANFS_BUS_SVC_NATS
      [[ "$REPLY" == running\ * ]] || break
      sleep 0.5
    done
    [[ "$REPLY" != running\ * ]] || { echo "anfs: NATS did not stop: its store not moved" >&2; return 1; }
    anfs_bus_nats_store || return 1
  fi
  anfs_service_load ANFS_BUS_SVC_NATS
}

# The JetStream API a consumer of ANFS needs (its own durable consumers, fetch, ack): reader's and
# every layer's publisher's; never stream management. The $JS.*.API forms reach another domain's
# ANFS over a leaf connection (a leaf reading its hub's: anfsd's notify)
ANFS_BUS_CONSUMER_API='"$JS.API.INFO", "$JS.API.STREAM.INFO.ANFS",
          "$JS.API.CONSUMER.*.ANFS.>", "$JS.API.CONSUMER.DURABLE.CREATE.ANFS.>",
          "$JS.API.CONSUMER.MSG.NEXT.ANFS.>", "$JS.ACK.ANFS.>", "$JS.ACK.*.*.ANFS.>",
          "$JS.*.API.INFO", "$JS.*.API.STREAM.INFO.ANFS",
          "$JS.*.API.CONSUMER.*.ANFS.>", "$JS.*.API.CONSUMER.DURABLE.CREATE.ANFS.>",
          "$JS.*.API.CONSUMER.MSG.NEXT.ANFS.>"'

# The JetStream API reading the KV buckets needs (anfs-1e99h): their names, a key's value, a
# watch (an ordered consumer and its flow control): reader's and every owner's. A bucket's stream
# is KV_<name>, one token, so a bucket is named by * (any stream's info and direct get, never a
# write: the buckets' and ANFS's alike)
ANFS_BUS_KV_READ_API='"$JS.API.STREAM.NAMES", "$JS.API.STREAM.LIST", "$JS.API.STREAM.INFO.*",
          "$JS.API.DIRECT.GET.*", "$JS.API.DIRECT.GET.*.>", "$JS.API.STREAM.MSG.GET.*",
          "$JS.API.CONSUMER.CREATE.*", "$JS.API.CONSUMER.CREATE.*.>", "$JS.API.CONSUMER.DELETE.*.>",
          "$JS.FC.*.>"'

# The layers' publisher users (ANFS_NATS_ORGANIZATIONS, nats.env: space-separated namespaces) into
# ANFS_BUS_LAYER_USERS; with "warn", one line for each name that cannot be one (not
# [a-z][a-z0-9-]*, anfs's own, or a user of the bus's)
anfs_bus_layers() {
  local l
  ANFS_BUS_LAYER_USERS=()
  for l in ${ANFS_NATS_ORGANIZATIONS:-}; do
    if [[ ! "$l" =~ ^[a-z][a-z0-9-]*$ || " anfs $ANFS_BUS_NATS_USERS $ANFS_BUS_KV_OWNERS " == *" $l "* ]]; then
      [[ "${1:-}" != warn ]] || echo "anfs: ANFS_NATS_ORGANIZATIONS: '$l' is not a layer's namespace (a-z, 0-9, -; not anfs, anfsd, admin, reader or a bucket's owner: $ANFS_BUS_KV_OWNERS): no user for it" >&2
      continue
    fi
    [[ " ${ANFS_BUS_LAYER_USERS[*]} " == *" $l "* ]] || ANFS_BUS_LAYER_USERS+=("$l")
  done
  return 0
}

# --- several hosts, one bus ------------------------------------------------------------------

# This host's name (the host extension's, events.sh's anfs_event_host), into REPLY
_anfs_bus_host() {
  if ! declare -F anfs_event_host >/dev/null; then
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/events.sh"
  fi
  anfs_event_host
}

# The link's settings into ANFS_BUS_ROLE (alone or hub: a leaf is a device with an active join,
# anfs_bus_nats_conf's), ANFS_BUS_HOST, ANFS_BUS_LEAF_ADDR (the hub's listener, host:port); 1 with
# ANFS_BUS_LINK_ERR when a setting is wrong
anfs_bus_link() {
  local hub="${ANFS_NATS_HUB:-false}" listen="${ANFS_NATS_LEAF_LISTEN:-}" port="${ANFS_NATS_LEAF_PORT:-7422}"
  ANFS_BUS_ROLE=alone ANFS_BUS_LEAF_ADDR="" ANFS_BUS_LINK_ERR=""
  _anfs_bus_host; ANFS_BUS_HOST="$REPLY"
  case "$hub" in
    true) ;;
    false) return 0 ;;
    *) ANFS_BUS_LINK_ERR="ANFS_NATS_HUB is true or false: $hub"; return 1 ;;
  esac
  if [[ -z "$ANFS_BUS_HOST" ]]; then
    ANFS_BUS_LINK_ERR="this host has no name for the bus (set ANFS_HOST in ~/.config/anfs/anfs.local.env)"; return 1
  fi
  [[ "$port" =~ ^[0-9]+$ ]] && (( port > 0 && port < 65536 )) ||
    { ANFS_BUS_LINK_ERR="ANFS_NATS_LEAF_PORT is a port: $port"; return 1; }
  # an address of this host's, never every one: the tailnet's (tailscale ip -4) or its name
  case "$listen" in
    "") ANFS_BUS_LINK_ERR="ANFS_NATS_HUB=true needs ANFS_NATS_LEAF_LISTEN, the one address the leaf listener takes (the tailnet's: tailscale ip -4)"; return 1 ;;
    0.0.0.0|::|"[::]"|"*"|0|::0)
      ANFS_BUS_LINK_ERR="ANFS_NATS_LEAF_LISTEN=$listen listens on every address: name one (the tailnet's: tailscale ip -4)"; return 1 ;;
  esac
  [[ "$listen" =~ ^[A-Za-z0-9.:-]+$ || "$listen" =~ ^\[[0-9A-Fa-f:]+\]$ ]] ||
    { ANFS_BUS_LINK_ERR="ANFS_NATS_LEAF_LISTEN is an address or a host name: $listen"; return 1; }
  if [[ "$listen" == *:*:* && "$listen" != \[* ]]; then listen="[$listen]"; fi
  ANFS_BUS_ROLE=hub ANFS_BUS_LEAF_ADDR="$listen:$port"
}

# The paths and settings of both (ANFS_NATS_*_HOME, ANFS_ANFSD_*_HOME; nats.env, anfsd.env), and the two
# service specs: ANFS_BUS_SVC_NATS, ANFS_BUS_SVC_ANFSD (its [log] is anfs/anfsd's to give, from its
# own state: anfs bus and its install set it before anfs_bus_anfsd_unit or a log is read)
anfs_bus_paths() {
  anfs_tool_paths nats
  anfs_tool_paths anfsd
  : "${ANFS_NATS_PORT:=47222}" "${ANFS_NATS_HTTP_PORT:=47223}"
  : "${ANFS_NATS_MAX_FILE:=2GiB}" "${ANFS_NATS_MAX_MEM:=64MiB}"
  # where the person changes NATS's settings, for a message (anfs bus's)
  ANFS_BUS_NATS_SETTINGS="$(anfs_display "$ANFS_NATS_CONFIG_HOME/nats.local.env")"
  declare -gA ANFS_BUS_SVC_NATS=(
    [label]=io.anfs.nats [unit]=anfs-nats.service [by]=anfs/nats
    [desc]="NATS with JetStream, the anfs bus" [log]="$ANFS_NATS_STATE_HOME/nats-server.log"
  )
  declare -gA ANFS_BUS_SVC_ANFSD=(
    [label]=io.anfs.anfsd [unit]=anfsd.service [by]=anfs/anfsd
    [desc]="anfsd, the anfs daemon (the shipper)"
    [after]=anfs-nats.service [killmode]=process
  )
}

# A NATS config string: quoted, \ and " escaped
_anfs_bus_q() { local s="${1//\\/\\\\}"; printf '"%s"' "${s//\"/\\\"}"; }

# STATE for NATS: the directory (0700), a password per user (made once, kept by a reinstall)
anfs_bus_nats_users() {
  local u f
  mkdir -p -- "$ANFS_NATS_STATE_HOME/users"
  chmod 700 "$ANFS_NATS_STATE_HOME" "$ANFS_NATS_STATE_HOME/users"
  anfs_bus_layers
  for u in $ANFS_BUS_NATS_USERS $ANFS_BUS_KV_OWNERS "${ANFS_BUS_LAYER_USERS[@]}"; do
    f="$ANFS_NATS_STATE_HOME/users/$u"
    [[ -s "$f" ]] || ( umask 077; od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$f" )
    chmod 600 "$f"
  done
}

# Render server.conf (0600), link.env (0600) and the port file from the settings and the active
# joins; the users must exist. A link with a wrong setting writes nothing (1, the reason on stderr)
anfs_bus_nats_conf() {
  local f="$ANFS_NATS_STATE_HOME/server.conf" tmp
  local -A pw=()
  local u layers="" name="anfs" domain="" leafnodes="" devices="" remotes="" std="" flags=""
  local sources="" srcspaces="" hubs="" hubdomain="" huburl="" j l ids v
  anfs_bus_link || { echo "anfs: $ANFS_BUS_LINK_ERR" >&2; return 1; }
  # the shared-password leaves are gone (anfs-u8krt): a host joins a hub only by dvm's join
  for v in ANFS_NATS_LEAVES ANFS_NATS_LEAF_URL ANFS_NATS_HUB_NAME ANFS_NATS_JOINS; do
    [[ -z "${!v:-}" ]] || echo "anfs: $v is no longer read (a host joins a hub with anfs device join, on its own key): take it out of nats.local.env" >&2
  done
  anfs_bus_joins
  if [[ ${#ANFS_BUS_DEVICES[@]} -gt 0 && "$ANFS_BUS_ROLE" != hub ]]; then
    echo "anfs: dvm has active joins with this host as their hub (${ANFS_BUS_DEVICES[*]%%|*}), and ANFS_NATS_HUB is not true: no leaf listener for them" >&2
    ANFS_BUS_DEVICES=()
  fi
  if [[ ${#ANFS_BUS_JOINED[@]} -gt 0 && ! -s "$ANFS_BUS_SEED" ]]; then
    echo "anfs: dvm's joins name hubs (${ANFS_BUS_JOINED[*]%%|*}), and this device has no bus key (dvm join makes it): not joined" >&2
    ANFS_BUS_JOINED=()
  fi
  # a device joined to a hub is a leaf of it (or a hub that is also a leaf of another)
  if [[ ${#ANFS_BUS_JOINED[@]} -gt 0 && "$ANFS_BUS_ROLE" == alone ]]; then
    [[ -n "$ANFS_BUS_HOST" ]] || { echo "anfs: this host has no name for the bus (set ANFS_HOST in ~/.config/anfs/anfs.local.env)" >&2; return 1; }
    ANFS_BUS_ROLE=leaf
  fi
  if [[ "$ANFS_BUS_ROLE" != alone ]]; then
    name="anfs-$ANFS_BUS_HOST"
    domain="
  domain: $ANFS_BUS_HOST"
  fi
  # a device's source delivers to its hubs with flow control, whose replies a hub can send back
  # only to a subject named after the device: NATS's v2 form ($JS.FC.<domain>.<hash>...), which
  # this flag turns on (and $JS.ACK.<domain>.<hash>... for this host's consumers' acks with it)
  _ANFS_NATS_ACK_V2=""
  [[ ${#ANFS_BUS_JOINED[@]} -eq 0 ]] || _ANFS_NATS_ACK_V2=1
  if [[ "$ANFS_BUS_ROLE" == hub ]]; then
    # a hub's users are in its account HOST, each device in its own (DEVICE_<device>, its nkey,
    # leaf connections only); the local users STANDARD only, so a hub without devices takes no
    # leaf at all. Only what the accounts export and import crosses between them
    ANFS_BUS_HOST_EXPORTS=() ANFS_BUS_HOST_IMPORTS=()
    for j in "${ANFS_BUS_DEVICES[@]}"; do
      _anfs_bus_device_account "$j"; devices+="$REPLY"
      l="${j%%|*}" ids="${j##*|}"
      sources+="${sources:+ }$l"
      srcspaces+="${srcspaces:+ }$l=$ids"
    done
    std=", allowed_connection_types: [\"STANDARD\"]"
    leafnodes="
leafnodes {
  listen: $(_anfs_bus_q "$ANFS_BUS_LEAF_ADDR")
}"
    # NONE answers nothing: a device account's $JS.API.INFO import from it keeps NATS from giving
    # that account JetStream's default import ($JS.API.> to the system account, which would answer
    # "not enabled" before HOST's exports do)
    [[ -z "$devices" ]] || devices+="
  NONE: {
    exports: [
      {service: \"\$ANFS.NONE\"}
    ]
  }"
  fi
  # a device's remotes: one per joined hub, signed with its key (the private half, never printed)
  if [[ ${#ANFS_BUS_JOINED[@]} -gt 0 ]]; then
    local seed remacc=""
    # a hub's own streams are in HOST: its remotes bind that account to the device's on each hub
    [[ "$ANFS_BUS_ROLE" != hub ]] || remacc="
      account: \"HOST\""
    seed=$(< "$ANFS_BUS_SEED") || return 1
    seed="${seed%%$'\n'*}"
    for j in "${ANFS_BUS_JOINED[@]}"; do
      _anfs_bus_join_url "${j%%|*}"
      [[ -n "$hubdomain" ]] || { hubdomain="${j%%|*}" huburl="$REPLY"; }
      hubs+="${hubs:+ }${j%%|*}=${j#*|}"
      remotes+="
    {
      url: $(_anfs_bus_q "$REPLY")
      nkey: $(_anfs_bus_q "$seed")$remacc
      deny_imports: [\"anfs.>\"]
      deny_exports: [\"anfs.>\"]
    }"
    done
    if [[ -n "$leafnodes" ]]; then
      # a hub that joined another: its listener and its remotes, one block
      leafnodes="${leafnodes%\}}  remotes: [$remotes
  ]
}"
    else
      leafnodes="
leafnodes {
  remotes: [$remotes
  ]
}"
    fi
  fi
  [[ "$ANFS_NATS_PORT" =~ ^[0-9]+$ && "$ANFS_NATS_HTTP_PORT" =~ ^[0-9]+$ ]] ||
    { echo "anfs: ANFS_NATS_PORT and ANFS_NATS_HTTP_PORT are ports: $ANFS_NATS_PORT, $ANFS_NATS_HTTP_PORT" >&2; return 1; }
  [[ "$ANFS_NATS_MAX_FILE" =~ ^[0-9]+([KMGT]i?B?)?$ && "$ANFS_NATS_MAX_MEM" =~ ^[0-9]+([KMGT]i?B?)?$ ]] ||
    { echo "anfs: ANFS_NATS_MAX_FILE and ANFS_NATS_MAX_MEM are sizes (2GiB, 64MiB): $ANFS_NATS_MAX_FILE, $ANFS_NATS_MAX_MEM" >&2; return 1; }
  anfs_bus_layers warn
  for u in $ANFS_BUS_NATS_USERS $ANFS_BUS_KV_OWNERS "${ANFS_BUS_LAYER_USERS[@]}"; do
    pw[$u]=$(< "$ANFS_NATS_STATE_HOME/users/$u") || return 1
  done
  # a bucket's owner: its own bucket made and written ($KV.<owner>.>: put, delete), every bucket read
  local owners=""
  for u in $ANFS_BUS_KV_OWNERS; do
    owners+="
    {
      user: \"$u\", password: \"${pw[$u]}\"$std
      permissions: {
        subscribe: {allow: [\"_INBOX.>\"]}
        publish: {allow: [
          \"\$JS.API.INFO\", \"\$JS.API.STREAM.CREATE.KV_$u\", \"\$JS.API.STREAM.UPDATE.KV_$u\", \"\$KV.$u.>\",
          $ANFS_BUS_KV_READ_API
        ]}
      }
    }"
  done
  for u in "${ANFS_BUS_LAYER_USERS[@]}"; do
    layers+="
    {
      user: \"$u\", password: \"${pw[$u]}\"$std
      permissions: {
        subscribe: {allow: [\"anfs.>\", \"_INBOX.>\"]}
        publish: {allow: [
          \"anfs.*.$u.>\",
          $ANFS_BUS_CONSUMER_API
        ]}
      }
    }"
  done
  local users="    {user: \"anfsd\", password: \"${pw[anfsd]}\"$std}
    {user: \"admin\", password: \"${pw[admin]}\"$std}
    {
      user: \"reader\", password: \"${pw[reader]}\"$std
      permissions: {
        subscribe: {allow: [\"anfs.>\", \"_INBOX.>\"]}
        publish: {allow: [
          $ANFS_BUS_CONSUMER_API,
          $ANFS_BUS_KV_READ_API
        ]}
      }
    }$owners$layers" auth x
  if [[ "$ANFS_BUS_ROLE" == hub ]]; then
    local hostx=""
    if [[ ${#ANFS_BUS_HOST_EXPORTS[@]} -gt 0 ]]; then
      hostx="
    exports: ["
      for x in "${ANFS_BUS_HOST_EXPORTS[@]}"; do hostx+="
      $x"; done
      hostx+="
    ]
    imports: ["
      for x in "${ANFS_BUS_HOST_IMPORTS[@]}"; do hostx+="
      $x"; done
      hostx+="
    ]"
    fi
    auth="accounts {
  HOST: {
    jetstream: enabled
    users: [
$users
    ]$hostx
  }$devices
}"
  else
    auth="authorization {
  users: [
$users
  ]
}"
  fi
  [[ -z "$_ANFS_NATS_ACK_V2" ]] || flags="
feature_flags {
  js_ack_fc_v2: true
}"
  tmp=$(mktemp "$ANFS_NATS_STATE_HOME/.server.conf.XXXXXX") || return 1
  chmod 600 "$tmp"
  cat > "$tmp" <<CONF
# Written by anfs/nats (lib/anfs.d/nats/bus.sh) from ~/.config/anfs/tools/nats/nats.env and nats.local.env;
# anfs bus restart nats writes it again. Never edit: change the settings.
listen: 127.0.0.1:$ANFS_NATS_PORT
http: 127.0.0.1:$ANFS_NATS_HTTP_PORT
server_name: $name
max_payload: 64KB
jetstream {
  store_dir: $(_anfs_bus_q "$ANFS_NATS_STATE_HOME")
  max_file_store: $ANFS_NATS_MAX_FILE
  max_memory_store: $ANFS_NATS_MAX_MEM$domain
}
$auth$leafnodes$flags
CONF
  mv -f -- "$tmp" "$f"
  printf '%s\n' "$ANFS_NATS_PORT" > "$ANFS_NATS_STATE_HOME/port"
  tmp=$(mktemp "$ANFS_NATS_STATE_HOME/.link.env.XXXXXX") || return 1
  chmod 600 "$tmp"
  {
    echo "# Written by anfs/nats (lib/anfs.d/nats/bus.sh) with server.conf: what anfsd and anfs bus read"
    echo "ANFS_NATS_ROLE=$ANFS_BUS_ROLE"
    [[ -z "$ANFS_BUS_HOST" ]] || echo "ANFS_NATS_HOST=$ANFS_BUS_HOST"
    [[ "$ANFS_BUS_ROLE" == alone ]] || echo "ANFS_NATS_DOMAIN=$ANFS_BUS_HOST"
    [[ "$ANFS_BUS_ROLE" != hub ]] || echo "ANFS_NATS_SOURCES=$sources"
    [[ "$ANFS_BUS_ROLE" != hub ]] || echo "ANFS_NATS_LEAF_ADDR=$ANFS_BUS_LEAF_ADDR"
    [[ -z "$srcspaces" ]] || echo "ANFS_NATS_SOURCE_SPACES=$srcspaces"
    if [[ "$ANFS_BUS_ROLE" == leaf ]]; then
      echo "ANFS_NATS_HUB_DOMAIN=$hubdomain"
      echo "ANFS_NATS_HUB_URL=$huburl"
    fi
    [[ -z "$hubs" ]] || echo "ANFS_NATS_HUBS=$hubs"
  } > "$tmp"
  mv -f -- "$tmp" "$ANFS_NATS_STATE_HOME/link.env"
}

# link.env as rendered (what is in force: the settings may have changed since) into
# ANFS_BUS_LINK_IN (an associative array of its NAME=value lines); 1 when there is none
anfs_bus_link_read() {
  local line
  declare -gA ANFS_BUS_LINK_IN=()
  [[ -f "$ANFS_NATS_STATE_HOME/link.env" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ ^([A-Z_]+)=(.*)$ ]] || continue
    ANFS_BUS_LINK_IN[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}"
  done < "$ANFS_NATS_STATE_HOME/link.env"
}

# link.env as rendered, its text into REPLY ("" when there is none): what anfs bus reload nats
# compares before and after rendering
anfs_bus_link_text() {
  REPLY=""
  [[ ! -f "$ANFS_NATS_STATE_HOME/link.env" ]] || REPLY=$(< "$ANFS_NATS_STATE_HOME/link.env")
}

# When anfs bus status last saw the hub <name> up, into REPLY ("" never); with <time>, that time
# recorded instead (link.seen.<name>)
anfs_bus_link_seen() {
  local f="$ANFS_NATS_STATE_HOME/link.seen.$1"
  if [[ -n "${2:-}" ]]; then
    REPLY="$2"
    printf '%s\n' "$2" > "$f" 2>/dev/null || true
    return 0
  fi
  REPLY=""
  [[ ! -s "$f" ]] || REPLY=$(< "$f")
}

# What of server.conf NATS is restarted for rather than told by SIGHUP, into REPLY: the leaf
# listener's address, the feature flags (a device's first join turns js_ack_fc_v2 on), and the
# accounts and what crosses between them (a hub's devices, each one's spaces: NATS's reload keeps a
# leaf connection on the account it was bound to, even one revoked). "" with no server.conf
anfs_bus_nats_shape() {
  REPLY=""
  [[ -f "$ANFS_NATS_STATE_HOME/server.conf" ]] || return 0
  REPLY=$(sed -n -e '/^leafnodes {/,/^}/p' -e '/^feature_flags {/,/^}/p' -e '/^accounts {/,/^}/p' "$ANFS_NATS_STATE_HOME/server.conf" |
    grep -E '^  (listen:|js_|[A-Z][A-Za-z0-9_-]*: \{)|^accounts \{|nkey:|\{(service|stream): ' || true)
}

# The client URL and the admin password (for anfs bus nats), into NATS_URL_FOR and NATS_ADMIN_PW;
# 1 when NATS is not set up here
anfs_bus_nats_admin() {
  local port
  port=$(cat "$ANFS_NATS_STATE_HOME/port" 2>/dev/null) || return 1
  NATS_ADMIN_PW=$(cat "$ANFS_NATS_STATE_HOME/users/admin" 2>/dev/null) || return 1
  NATS_URL_FOR="nats://127.0.0.1:$port"
}

# Write NATS's unit
anfs_bus_nats_unit() {
  local bin="${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}/nats-server"
  [[ -L "$bin" ]] && bin=$(readlink -- "$bin")
  anfs_service_write ANFS_BUS_SVC_NATS "$bin" -c "$ANFS_NATS_STATE_HOME/server.conf"
}

# The anfsd the unit runs, into REPLY, and _ANFS_NATS_ANFSD_FROM (source, release): ANFS_ANFSD_BIN when
# set, else the release ~/.local/bin/anfsd links to. 1 when neither is there.
anfs_bus_anfsd_bin() {
  _ANFS_NATS_ANFSD_FROM=""
  if [[ -n "${ANFS_ANFSD_BIN:-}" ]]; then
    REPLY="$ANFS_ANFSD_BIN" _ANFS_NATS_ANFSD_FROM=source
    [[ -x "$REPLY" && ! -d "$REPLY" ]]
    return
  fi
  REPLY=""
  [[ -L "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}/anfsd" ]] || return 1
  REPLY=$(readlink -- "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}/anfsd") _ANFS_NATS_ANFSD_FROM=release
  [[ -x "$REPLY" ]]
}

# Write anfsd's unit (for the anfsd anfs_bus_anfsd_bin names); 1 when there is none. Its state
# directory and its spec's [log] are anfs/anfsd's, made and set by the caller (anfs bus, its install)
anfs_bus_anfsd_unit() {
  anfs_bus_anfsd_bin || return 1
  # anfsd serves the toolkit API (anfs-rgori; lib/anfs/rpc.sh, resident): on Linux systemd's two
  # sockets are given to it, so they outlive its restarts
  if [[ -f "$ANFS_STATE_HOME/rpc/resident" ]]; then
    ANFS_BUS_SVC_ANFSD[sockets]="anfs-rpc.socket anfs-rpc-write.socket"
  else
    unset 'ANFS_BUS_SVC_ANFSD[sockets]'
  fi
  anfs_service_write ANFS_BUS_SVC_ANFSD "$REPLY" run
}

# The projections (anfs-1e99h Q5, Q13): what a tool keeps on the bus of a file that stays the
# truth (agm's of the spaces' routes, routes.<host>.<id>), published in full by its owner. Every
# installed package's meta.projection, {run: [<tool>, <args>...]} (agm's: agm route apply), run
# now: when the bus is installed (anfs/nats's post_install) and anfsd started or told to read again
# (anfs bus up, restart, reload). Into ANFS_BUS_PROJECTIONS a line each, "<package>\t<exit>\t<its
# last line>"; 0 when every one ran, 1 when one failed (69 included: its tool lacks something),
# 2 when the packages could not be listed. The command's own output is not shown. Names no tool.
anfs_bus_projections_publish() {
  local json pkg run out rc bad=0
  local -a argv
  ANFS_BUS_PROJECTIONS=()
  command -v ppm >/dev/null 2>&1 || return 2
  json=$(ANFS_LOG=off ppm list --meta projection --json </dev/null 2>/dev/null) || return 2
  while IFS=$'\t' read -r pkg run; do
    [[ -n "$pkg" && -n "$run" ]] || continue
    mapfile -t argv < <(yq -p json -oy -r '.[]' <<< "$run" 2>/dev/null)
    # a tool's bare name, found on PATH, never a path (as anfsd's schedule runs a package's command)
    if [[ ${#argv[@]} -eq 0 || "${argv[0]}" == */* ]] || ! command -v "${argv[0]}" >/dev/null 2>&1; then
      ANFS_BUS_PROJECTIONS+=("$pkg"$'\t'127$'\t'"meta.projection.run: no tool ${argv[0]:-} on PATH")
      bad=1
      continue
    fi
    rc=0
    out=$(ANFS_LOG=off "${argv[@]}" </dev/null 2>&1) || rc=$?
    # its last line that says something (a tool's summary, not its next:)
    out=$(grep -v -E '^(next: |$)' <<< "$out" | tail -n 1) || out=""
    ANFS_BUS_PROJECTIONS+=("$pkg"$'\t'"$rc"$'\t'"$out")
    (( rc == 0 )) || bad=1
  done < <(TAB=$'\t' yq -p json -oy -r '.[] | select(.status == "installed" or .status == "outdated")
    | select(.value != "" and .value != "null" and .value != "false")
    | .package + strenv(TAB) + (.value | from_json | .run | to_json(0))' <<< "$json" 2>/dev/null)
  return "$bad"
}
