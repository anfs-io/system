#!/usr/bin/env bash
# anfs: the bus, NATS with JetStream and anfsd, as their packages (core/nats, core/anfsd) install
# them and `anfs bus` (core/anfsd's anfs-bus) runs them. core/nats's, ~/.local/lib/anfs.d/nats/
# (one link): the base (core/system) has no bus and ships nothing of it (units/chorus.md decision
# 20); the chorus stack installs core/nats and core/anfsd. One definition of each service, of NATS's
# rendered config and of where anfsd's binary is, so the hooks and anfs bus never disagree.
#
#   NATS     ~/.local/state/nats/ (0700): server.conf (0600, rendered from nats.env: never edit),
#            users/{anfsd,admin,reader,<layer>...} (a password each, 64 hex, made once), port,
#            jetstream/ (the store), nats-server.log (macOS). Listens on 127.0.0.1:$ANFS_NATS_PORT
#            (47222: not 4222, which apps in containers publish), monitoring on
#            127.0.0.1:$ANFS_NATS_HTTP_PORT. Users: anfsd (publishes anfs.>, keeps the stream ANFS
#            and its consumers), admin (the person's CLI: anfs bus nats), reader (subscribes to
#            anfs.>, reads ANFS and keeps its own consumers; never publishes anfs.>: 03 hands it to
#            the ui), and a publisher per layer in ANFS_BUS_LAYERS (nats.env: cnfs, lgat), named
#            after its namespace: it publishes its layer's subjects only, anfs.*.<layer>.> (never
#            anfs's anfs.*.anfs.> or another layer's), and reads as reader does (the spec,
#            anfs-io/events SPEC.md "The publisher user per layer"). Subjects are
#            anfs.<scope>.<type without io.>: anfs.<id>.anfs.report.filed, anfs.<id>.cnfs.<...>.
#   anfsd    ~/.local/share/anfsd/<version>/anfsd (the pinned release, linked from ~/.local/bin),
#            or ANFSD_BIN (anfsd.local.env: one built from source); ~/.local/state/anfsd/
#            (cursors.json, anfsd.pid, anfsd.log on macOS).
#   LINK     several hosts, one bus (remote-agents/03; the event spec 0.50.0, "Several hosts";
#            core/dvm's joins, anfs-u8krt): alone (the default), a hub (ANFS_NATS_HUB=true: a
#            leaf node listener on ANFS_NATS_LEAF_LISTEN:ANFS_NATS_LEAF_PORT only, never a
#            wildcard address) or a leaf (a device with an active join: dvm's). Each host's NATS
#            is its own JetStream domain, named after the host (anfs_events_host: ANFS_HOST, else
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
#   JOINS    a device's joins (core/dvm: devices/<name>/device.yml, a join names a hub and the spaces
#            shared through it), the active ones, from `dvm __bus`. On their hub, each device is an
#            nkey user that only a leaf connection may use (the leafnode authorization takes no
#            nkey in nats-server 2.15, so the leaves authenticate against the server's users, the
#            local ones allowed STANDARD connections only). Its permissions are allow lists, all
#            named after its spaces or itself (anfs_bus_device_perms), so it can neither publish
#            into another device's or the hub's deliveries nor read a space it was not given. On
#            the device, a remote per joined hub signed with its key (its private half, dvm's,
#            read into server.conf).
#   units    io.anfs.nats / anfs-nats.service; io.anfs.anfsd / anfsd.service (after NATS,
#            KillMode=process). lib/anfs/service.sh writes, loads and asks them.
#
# Functions and variables only, the bash floor. Needs paths.sh and service.sh; anfs_bus_paths
# loads nats.env and anfsd.env (anfs_tool_paths).

ANFS_BUS_NATS_USERS="anfsd admin reader"
# A leaf's recorder's consumer on a hub it joined, for one space (anfsd's recorder.SpaceConsumer)
anfs_bus_space_consumer() { REPLY="anfsd-recorder-$1-$2"; }

# The active joins (dvm __bus, when dvm is installed) into
# ANFS_BUS_DEVICES (this host the hub: "<device>|<key>|<space ids, csv>" each), ANFS_BUS_JOINED
# (this host the device: "<hub>|<space ids, csv>" each) and ANFS_BUS_SEED (its key's private
# half's path). dvm's warnings pass through; dvm failing is a warning and no joins
anfs_bus_joins() {
  local dvm="${ANFS_BUS_DVM:-$ANFS_BIN_DIR/dvm}" json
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

# A device's permissions on this hub (anfs_bus_joins' "<device>|<key>|<ids>"; anfs-u8krt's
# proposal 8), allow lists only, every subject named after one of its spaces or itself:
#   publish    per space: its recorder's consumer on this hub's ANFS, by name and filter
#              (anfs_bus_space_consumer: create, fetch, info) and that consumer's acks
#              ($JS.ACK.ANFS.<consumer>.>); the replies to this hub's API requests of its stream
#              ($JSC.R.<device>.>: the hub's js_api_reply_v2 names them by the device's domain)
#              and its source's deliveries and heartbeats ($JS.S.<device>.>: anfsd stages a
#              device's stream under that deliver prefix, ANFS_SRC_<device>, and ANFS takes only
#              its spaces from there)
#   subscribe  this hub's requests of its stream ($JS.<device>.API.>: the hub trusts itself
#              towards the device); the flow-control replies to its source's consumer
#              ($JS.FC.ANFS.JS_SRC_*.*, and the v2 form $JS.FC.<device>.>: empty messages; the v1
#              form names no device); its own inboxes (_INBOX.<device>.>)
# Not its spaces' subjects (anfs.<id>.>): its events reach the hub by the sourcing, and a leaf may
# say another subject for a message than the one checked (a $JS.ACK reply's @<subject>), which
# would write into ANFS a space it was not given. Nothing else: no $JS.API or $JS.<hub>.API but
# its consumers', no other inbox, delivery or reply. NATS checks no permission on $JS.ACK.> from
# a leaf (proposal 12). Into ANFS_BUS_PUB and ANFS_BUS_SUB (bash arrays of subjects)
anfs_bus_device_perms() {
  local d key ids id c
  IFS='|' read -r d key ids <<< "$1"
  local -a sp=()
  IFS=',' read -ra sp <<< "$ids"
  ANFS_BUS_PUB=() ANFS_BUS_SUB=()
  for id in "${sp[@]}"; do
    anfs_bus_space_consumer "$d" "$id"; c="$REPLY"
    ANFS_BUS_PUB+=("\$JS.$ANFS_BUS_HOST.API.CONSUMER.CREATE.ANFS.$c.anfs.$id.>"
      "\$JS.$ANFS_BUS_HOST.API.CONSUMER.MSG.NEXT.ANFS.$c" "\$JS.$ANFS_BUS_HOST.API.CONSUMER.INFO.ANFS.$c"
      "\$JS.ACK.ANFS.$c.>")
  done
  ANFS_BUS_PUB+=("\$JSC.R.$d.>" "\$JS.S.$d.>")
  ANFS_BUS_SUB+=("\$JS.$d.API.>" "\$JS.FC.ANFS.JS_SRC_*.*" "\$JS.FC.$d.>" "_INBOX.$d.>")
}

# A device's user on this hub, its config text into REPLY
_anfs_bus_device_user() {
  local key s pubs="" subs=""
  key=$(cut -d'|' -f2 <<< "$1")
  anfs_bus_device_perms "$1"
  for s in "${ANFS_BUS_PUB[@]}"; do pubs+="
          \"$s\","; done
  for s in "${ANFS_BUS_SUB[@]}"; do subs+="
          \"$s\","; done
  REPLY="
    {
      nkey: \"$key\", allowed_connection_types: [\"LEAFNODE\"]
      permissions: {
        publish: {allow: [${pubs%,}
        ]}
        subscribe: {allow: [${subs%,}
        ]}
      }
    }"
}

# The JetStream API a consumer of ANFS needs (its own durable consumers, fetch, ack): reader's and
# every layer's publisher's; never stream management. The $JS.*.API forms reach another domain's
# ANFS over a leaf connection (a leaf reading its hub's: chorus-notify)
ANFS_BUS_CONSUMER_API='"$JS.API.INFO", "$JS.API.STREAM.INFO.ANFS",
          "$JS.API.CONSUMER.*.ANFS.>", "$JS.API.CONSUMER.DURABLE.CREATE.ANFS.>",
          "$JS.API.CONSUMER.MSG.NEXT.ANFS.>", "$JS.ACK.ANFS.>",
          "$JS.*.API.INFO", "$JS.*.API.STREAM.INFO.ANFS",
          "$JS.*.API.CONSUMER.*.ANFS.>", "$JS.*.API.CONSUMER.DURABLE.CREATE.ANFS.>",
          "$JS.*.API.CONSUMER.MSG.NEXT.ANFS.>"'

# The layers' publisher users (ANFS_BUS_LAYERS, nats.env: space-separated namespaces) into
# ANFS_BUS_LAYER_USERS; with "warn", one line for each name that cannot be one (not
# [a-z][a-z0-9-]*, anfs's own, or a user of the bus's)
anfs_bus_layers() {
  local l
  ANFS_BUS_LAYER_USERS=()
  for l in ${ANFS_BUS_LAYERS:-}; do
    if [[ ! "$l" =~ ^[a-z][a-z0-9-]*$ || " anfs $ANFS_BUS_NATS_USERS " == *" $l "* ]]; then
      [[ "${1:-}" != warn ]] || echo "anfs: ANFS_BUS_LAYERS: '$l' is not a layer's namespace (a-z, 0-9, -; not anfs, anfsd, admin or reader): no user for it" >&2
      continue
    fi
    [[ " ${ANFS_BUS_LAYER_USERS[*]} " == *" $l "* ]] || ANFS_BUS_LAYER_USERS+=("$l")
  done
  return 0
}

# --- several hosts, one bus ------------------------------------------------------------------

# This host's name (the host extension's, events.sh's anfs_events_host), into REPLY
_anfs_bus_host() {
  if ! declare -F anfs_events_host >/dev/null; then
    # shellcheck source=/dev/null
    source "$ANFS_LIB_DIR/events.sh"
  fi
  anfs_events_host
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

# The paths and settings of both (NATS_*_HOME, ANFSD_*_HOME; nats.env, anfsd.env), and the two
# service specs: ANFS_BUS_SVC_NATS, ANFS_BUS_SVC_ANFSD
anfs_bus_paths() {
  anfs_tool_paths nats
  anfs_tool_paths anfsd
  : "${ANFS_NATS_PORT:=47222}" "${ANFS_NATS_HTTP_PORT:=47223}"
  : "${ANFS_NATS_MAX_FILE:=2GiB}" "${ANFS_NATS_MAX_MEM:=64MiB}"
  declare -gA ANFS_BUS_SVC_NATS=(
    [label]=io.anfs.nats [unit]=anfs-nats.service [by]=core/nats
    [desc]="NATS with JetStream, the anfs bus" [log]="$NATS_STATE_HOME/nats-server.log"
  )
  declare -gA ANFS_BUS_SVC_ANFSD=(
    [label]=io.anfs.anfsd [unit]=anfsd.service [by]=core/anfsd
    [desc]="anfsd, the anfs daemon (the shipper)" [log]="$ANFSD_STATE_HOME/anfsd.log"
    [after]=anfs-nats.service [killmode]=process
  )
}

# A NATS config string: quoted, \ and " escaped
_anfs_bus_q() { local s="${1//\\/\\\\}"; printf '"%s"' "${s//\"/\\\"}"; }

# STATE for NATS: the directory (0700), a password per user (made once, kept by a reinstall)
anfs_bus_nats_users() {
  local u f
  mkdir -p -- "$NATS_STATE_HOME/users"
  chmod 700 "$NATS_STATE_HOME" "$NATS_STATE_HOME/users"
  anfs_bus_layers
  for u in $ANFS_BUS_NATS_USERS ${ANFS_BUS_LAYER_USERS[@]+"${ANFS_BUS_LAYER_USERS[@]}"}; do
    f="$NATS_STATE_HOME/users/$u"
    [[ -s "$f" ]] || ( umask 077; od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$f" )
    chmod 600 "$f"
  done
}

# Render server.conf (0600), link.env (0600) and the port file from the settings and the active
# joins; the users must exist. A link with a wrong setting writes nothing (1, the reason on stderr)
anfs_bus_nats_conf() {
  local f="$NATS_STATE_HOME/server.conf" tmp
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
  if [[ "$ANFS_BUS_ROLE" == hub ]]; then
    # the leaves authenticate against the server's users (the leafnode authorization takes no
    # nkey): the devices LEAFNODE only, the local users STANDARD only, so a hub without devices
    # takes no leaf at all
    for j in ${ANFS_BUS_DEVICES[@]+"${ANFS_BUS_DEVICES[@]}"}; do
      _anfs_bus_device_user "$j"; devices+="$REPLY"
      l="${j%%|*}" ids="${j##*|}"
      sources+="${sources:+ }$l"
      srcspaces+="${srcspaces:+ }$l=$ids"
    done
    std=", allowed_connection_types: [\"STANDARD\"]"
    leafnodes="
leafnodes {
  listen: $(_anfs_bus_q "$ANFS_BUS_LEAF_ADDR")
}"
    # the replies to this hub's API requests of a device's stream name the device's domain
    # ($JSC.R.<domain>.<account>.<stream>.<consumer>.<id>), so each device is allowed its own only
    [[ -z "$devices" ]] || flags="
feature_flags {
  js_api_reply_v2: true
}"
  fi
  # a device's remotes: one per joined hub, signed with its key (the private half, never printed)
  if [[ ${#ANFS_BUS_JOINED[@]} -gt 0 ]]; then
    local seed
    seed=$(< "$ANFS_BUS_SEED") || return 1
    seed="${seed%%$'\n'*}"
    for j in "${ANFS_BUS_JOINED[@]}"; do
      _anfs_bus_join_url "${j%%|*}"
      [[ -n "$hubdomain" ]] || { hubdomain="${j%%|*}" huburl="$REPLY"; }
      hubs+="${hubs:+ }${j%%|*}=${j#*|}"
      remotes+="
    {
      url: $(_anfs_bus_q "$REPLY")
      nkey: $(_anfs_bus_q "$seed")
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
  for u in $ANFS_BUS_NATS_USERS ${ANFS_BUS_LAYER_USERS[@]+"${ANFS_BUS_LAYER_USERS[@]}"}; do
    pw[$u]=$(< "$NATS_STATE_HOME/users/$u") || return 1
  done
  for u in ${ANFS_BUS_LAYER_USERS[@]+"${ANFS_BUS_LAYER_USERS[@]}"}; do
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
  tmp=$(mktemp "$NATS_STATE_HOME/.server.conf.XXXXXX") || return 1
  chmod 600 "$tmp"
  cat > "$tmp" <<CONF
# Written by core/nats (lib/anfs.d/nats/bus.sh) from ~/.config/nats/nats.env and nats.local.env;
# anfs bus restart nats writes it again. Never edit: change the settings.
listen: 127.0.0.1:$ANFS_NATS_PORT
http: 127.0.0.1:$ANFS_NATS_HTTP_PORT
server_name: $name
max_payload: 64KB
jetstream {
  store_dir: $(_anfs_bus_q "$NATS_STATE_HOME")
  max_file_store: $ANFS_NATS_MAX_FILE
  max_memory_store: $ANFS_NATS_MAX_MEM$domain
}
authorization {
  users: [
    {user: "anfsd", password: "${pw[anfsd]}"$std}
    {user: "admin", password: "${pw[admin]}"$std}
    {
      user: "reader", password: "${pw[reader]}"$std
      permissions: {
        subscribe: {allow: ["anfs.>", "_INBOX.>"]}
        publish: {allow: [
          $ANFS_BUS_CONSUMER_API
        ]}
      }
    }$layers$devices
  ]
}$leafnodes$flags
CONF
  mv -f -- "$tmp" "$f"
  printf '%s\n' "$ANFS_NATS_PORT" > "$NATS_STATE_HOME/port"
  tmp=$(mktemp "$NATS_STATE_HOME/.link.env.XXXXXX") || return 1
  chmod 600 "$tmp"
  {
    echo "# Written by core/nats (lib/anfs.d/nats/bus.sh) with server.conf: what anfsd and anfs bus read"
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
  mv -f -- "$tmp" "$NATS_STATE_HOME/link.env"
}

# link.env as rendered (what is in force: the settings may have changed since) into
# ANFS_BUS_LINK_IN (an associative array of its NAME=value lines); 1 when there is none
anfs_bus_link_read() {
  local line
  declare -gA ANFS_BUS_LINK_IN=()
  [[ -f "$NATS_STATE_HOME/link.env" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ ^([A-Z_]+)=(.*)$ ]] || continue
    ANFS_BUS_LINK_IN[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}"
  done < "$NATS_STATE_HOME/link.env"
}

# The client URL and the admin password (for anfs bus nats), into NATS_URL_FOR and NATS_ADMIN_PW;
# 1 when NATS is not set up here
anfs_bus_nats_admin() {
  local port
  port=$(cat "$NATS_STATE_HOME/port" 2>/dev/null) || return 1
  NATS_ADMIN_PW=$(cat "$NATS_STATE_HOME/users/admin" 2>/dev/null) || return 1
  NATS_URL_FOR="nats://127.0.0.1:$port"
}

# Write NATS's unit
anfs_bus_nats_unit() {
  local bin="$ANFS_BIN_DIR/nats-server"
  [[ -L "$bin" ]] && bin=$(readlink -- "$bin")
  anfs_service_write ANFS_BUS_SVC_NATS "$bin" -c "$NATS_STATE_HOME/server.conf"
}

# The anfsd the unit runs, into REPLY, and ANFS_BUS_ANFSD_FROM (source, release): ANFSD_BIN when
# set, else the release ~/.local/bin/anfsd links to. 1 when neither is there.
anfs_bus_anfsd_bin() {
  ANFS_BUS_ANFSD_FROM=""
  if [[ -n "${ANFSD_BIN:-}" ]]; then
    REPLY="$ANFSD_BIN" ANFS_BUS_ANFSD_FROM=source
    [[ -x "$REPLY" && ! -d "$REPLY" ]]
    return
  fi
  REPLY=""
  [[ -L "$ANFS_BIN_DIR/anfsd" ]] || return 1
  REPLY=$(readlink -- "$ANFS_BIN_DIR/anfsd") ANFS_BUS_ANFSD_FROM=release
  [[ -x "$REPLY" ]]
}

# Write anfsd's unit (for the anfsd anfs_bus_anfsd_bin names); 1 when there is none
anfs_bus_anfsd_unit() {
  anfs_bus_anfsd_bin || return 1
  mkdir -p -- "$ANFSD_STATE_HOME"
  chmod 700 "$ANFSD_STATE_HOME"
  anfs_service_write ANFS_BUS_SVC_ANFSD "$REPLY" run
}
