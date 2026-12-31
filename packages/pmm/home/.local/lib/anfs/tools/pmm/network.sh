#!/usr/bin/env bash
# pmm library: networks — the host's, and a project's — and the `network` commands.
# Sourced by ~/.local/bin/pmm; functions only.
#
# Networks are not in sources (units/resources.md, decided 2026-12-15): no network definition is
# portable, its subnet or bridge being the host's and its LAN's. A host's networks are its pmm
# config, $_PMM_NETWORKS_FILE (~/.config/anfs/tools/pmm/networks.yml: name -> {kind, subnet, interface,
# domain}), each `local/<name>`, or made with `pmm network create`. A project's pmm.yml declares
# its own under its top-level networks: (Compose's): made with its machines, named
# <project>_<name>, and `external: true` names a host network instead (project.sh).
#
# On Linux a nat, open or isolated network is a libvirt network on a bridge of the same name,
# pmm-<name> (net_lv; a name too long for an interface's 15 characters is pmm-<a hash of it>):
# libvirt makes the bridge and runs dnsmasq on it for DHCP and DNS. nat is libvirt's
# <forward mode='nat'/> (out through the host, and nothing in but answers), open its
# <forward mode='open'/> (routed by the host both ways, with no firewall rules of libvirt's: the
# host's routing and firewall decide what passes; rws-xno2), isolated no forward at all. A
# bridged network is a bridge the host already has; pmm defines nothing for it. Either way the
# bridge is added to the list qemu's bridge helper is allowed ($_PMM_BRIDGE_CONF), since pmm
# starts qemu itself. What was installed is recorded in
# $ANFS_PMM_DATA_HOME/networks/<name>/state.yml, so a network can be listed, used and removed with
# no definition: one that has gone, or one there never was.
#
# A nat, open or isolated network's DNS is libvirt's dnsmasq on its host address by default. `dns:
# false` turns that off and keeps its DHCP, so the host's own DNS server (a site's) can have the
# host address's port 53: libvirt then runs dnsmasq with port=0, and dnsmasq, not listening on 53,
# names no DNS server in its leases (option 6), so pmm has it name `dns_servers:` (an address or a
# list), else the host address, where the site's DNS listens (net_xml). An installed network whose
# DNS setting changes is defined again and restarted at its next up (net_dns_apply). One whose
# kind changes (between nat, open and isolated) is changed only by `pmm network install -y`, which
# stops the machines on it that run, and starts them again after (net_kind_apply): a change of
# kind opens or closes the machines to the host's LAN, so it is never done at an up.
#
# What the host needs for any of this (libvirt, the helper's setuid bit, the allow list) is the
# pmm-network package's to set up, once and as root. _PMM_NET_BACKEND is libvirt on Linux and none
# elsewhere.

PMM_NET_KEYS="kind subnet interface domain dns dns_servers description"
# dns_servers: an address or a list of them, read as one comma-separated line
PMM_NET_SERVERS_Q='.dns_servers | [.] | flatten | join(",")'
PMM_NET_KINDS="nat open isolated bridged"
# The kinds that are libvirt networks of pmm's own: one can become another (net_kind_apply)
PMM_NET_LV_KINDS="nat open isolated"

# The host's network <name> from the config: local/<name>; a spec is a name or local/<name>
net_canon() {
  local spec="$1" n
  [[ -n "$spec" && "$spec" != */*/* ]] || return 1
  if [[ "$spec" == */* ]]; then
    [[ "${spec%%/*}" == "$PMM_LOCAL_SOURCE" ]] || return 1
  fi
  n="${spec#*/}"
  [[ -f "$_PMM_NETWORKS_FILE" ]] || return 1
  [[ "$(N="$n" yq -r 'select(tag == "!!map") | has(strenv(N))' "$_PMM_NETWORKS_FILE" 2>/dev/null)" == true ]] || return 1
  echo "$PMM_LOCAL_SOURCE/$n"
}

# Every network the config defines, as local/<name>
net_all_ids() {
  [[ -f "$_PMM_NETWORKS_FILE" ]] || return 0
  yq -r 'select(tag == "!!map") | keys | .[]' "$_PMM_NETWORKS_FILE" 2>/dev/null | sed "s|^|$PMM_LOCAL_SOURCE/|" || true
}

# A setting of the config's network <id>, or <default>
# Usage: net_get <id> <yq path> [default]
net_get() {
  local v
  v=$(N="${1#*/}" yq -r "(.[strenv(N)]$2) | select(. != null)" "$_PMM_NETWORKS_FILE" 2>/dev/null) || v=""
  [[ -n "$v" ]] && echo "$v" || echo "${3:-}"
}

# The libvirt network and bridge of network <name>: pmm-<name>, or pmm-<8 hex of its sha256>
# when that is longer than an interface name's 15 characters (a project's <project>_<name>)
net_lv() {
  if [[ ${#1} -le 11 ]]; then echo "pmm-$1"
  else echo "pmm-$(printf '%s' "$1" | _sha256 | cut -c1-8)"
  fi
}

# The kernel caps an interface name at 15 characters, and the bridge is pmm-<name>
net_name_ok() { name_ok "$1" && [[ ${#1} -le 11 ]]; }

# Resolve a network spec. Sets N_NAME, and N_ID to its config's id (local/<name>), or to nothing
# for an installed network the config does not define (made with network create, or a project's).
# Dies when there is neither.
net_find() {
  local spec="$1" id
  N_ID="" N_NAME="${spec#*/}"
  if id=$(net_canon "$spec"); then
    N_ID="$id"
    return 0
  fi
  [[ "$spec" != */* ]] && net_installed "$spec" && return 0
  anfs_die_next "pmm network list" "network '$spec' not found"
}

# True for a name machines can be on: a defined network, or an installed one with no definition
net_known() { net_canon "$1" >/dev/null || net_installed "$1"; }

# A network's kind, subnet, interface or domain: its definition's, else what its record says
# Usage: net_setting <name> <kind|subnet|interface|domain>
net_setting() {
  local id
  if id=$(net_canon "$1"); then net_get "$id" ".$2"
  elif [[ "$2" == interface ]]; then
    [[ "$(net_state_get "$1" .kind)" != bridged ]] || net_state_get "$1" .bridge
  else net_state_get "$1" ".$2"
  fi
}

# --- addresses ----------------------------------------------------------------------------------

# 10.20.0.11 -> an integer; fails on anything that is not a dotted quad
ip_int() {
  local a b c d
  [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  a=${BASH_REMATCH[1]} b=${BASH_REMATCH[2]} c=${BASH_REMATCH[3]} d=${BASH_REMATCH[4]}
  (( 10#$a < 256 && 10#$b < 256 && 10#$c < 256 && 10#$d < 256 )) || return 1
  echo $(( (10#$a << 24) | (10#$b << 16) | (10#$c << 8) | 10#$d ))
}
int_ip() { echo "$(( ($1 >> 24) & 255 )).$(( ($1 >> 16) & 255 )).$(( ($1 >> 8) & 255 )).$(( $1 & 255 ))"; }

# Take a subnet apart: 10.20.0.0/24 sets SN_BASE and SN_SIZE (integers) and SN_MASK (dotted).
# Fails unless it is a network address with a prefix of 16 to 28.
# The host is the first address. The upper half is what DHCP hands out to whoever asks; the rest,
# from the second address, is where a machine with no address of its own is given one to keep.
subnet_parse() {
  local base prefix
  [[ "$1" == */* ]] || return 1
  base=$(ip_int "${1%/*}") || return 1
  prefix="${1#*/}"
  [[ "$prefix" =~ ^[0-9]+$ ]] && (( prefix >= 16 && prefix <= 28 )) || return 1
  SN_SIZE=$(( 1 << (32 - prefix) ))
  (( base % SN_SIZE == 0 )) || return 1
  SN_BASE=$base
  SN_MASK=$(int_ip $(( (0xffffffff << (32 - prefix)) & 0xffffffff )))
}

# True when <address> is one a machine may have in <subnet>: inside it, not the network's own,
# the host's or the broadcast address
subnet_has() {
  local a
  subnet_parse "$1" || return 1
  a=$(ip_int "$2") || return 1
  (( a > SN_BASE + 1 && a < SN_BASE + SN_SIZE - 1 ))
}

# --- what is installed --------------------------------------------------------------------------

net_state_file() { echo "$ANFS_PMM_DATA_HOME/networks/$1/state.yml"; }
net_installed()  { [[ -f "$(net_state_file "$1")" ]]; }
net_state_get() {
  [[ -f "$(net_state_file "$1")" ]] || return 0
  yq -r "($2) | select(. != null)" "$(net_state_file "$1")" 2>/dev/null || true
}

# The bridge machines attach to: pmm's own for nat and isolated, the host's for bridged
# Usage: net_bridge <kind> <name> <interface>
net_bridge() { [[ "$1" == bridged ]] && echo "$3" || net_lv "$2"; }

net_virsh() { "${_PMM_VIRSH:-virsh}" -c "$ANFS_PMM_LIBVIRT_URI" "$@"; }

bridge_exists() { [[ -d "$_PMM_SYS_NET/$1/bridge" ]]; }

# What this host lacks for networks, one line each; nothing when it is ready
net_host_problems() {
  [[ "$_PMM_NET_CHECK" == true ]] || return 0
  if [[ "$_PMM_NET_BACKEND" != libvirt ]]; then
    echo "networks are built on Linux only so far; this host has none"
    return 0
  fi
  if ! command -v "${_PMM_VIRSH:-virsh}" >/dev/null 2>&1; then
    echo "libvirt is not installed"
  elif ! net_virsh net-list --name >/dev/null 2>&1; then
    echo "libvirt's system daemon does not answer $(id -un) (the libvirt group; log in again after it is added)"
  fi
  [[ -u "$_PMM_BRIDGE_HELPER" ]] || echo "qemu's bridge helper is not setuid ($_PMM_BRIDGE_HELPER)"
  [[ -w "$_PMM_BRIDGE_CONF" ]] || echo "$_PMM_BRIDGE_CONF is missing or not writable by $(id -un)"
}

net_require() {
  local problems
  problems=$(net_host_problems)
  [[ -z "$problems" ]] && return 0
  printf '%s\n' "$problems" | sed 's/^/  /' >&2
  die "this host is not set up for networks (ppm install anfs/pmm-network)"
}

# Let qemu's bridge helper use a bridge, or stop letting it. The file is rewritten in place: its
# directory is root's.
bridge_allow() {
  grep -qx "allow $1" "$_PMM_BRIDGE_CONF" 2>/dev/null && return 0
  echo "allow $1" >> "$_PMM_BRIDGE_CONF" || die "could not add $1 to $_PMM_BRIDGE_CONF (ppm install anfs/pmm-network)"
}
bridge_disallow() {
  local rest
  [[ -w "$_PMM_BRIDGE_CONF" ]] || return 0
  rest=$(grep -vx "allow $1" "$_PMM_BRIDGE_CONF" || true)
  printf '%s' "${rest:+$rest$'\n'}" > "$_PMM_BRIDGE_CONF"
}

# The libvirt network for a nat, open or isolated definition. <dns servers> (comma-separated) turns
# libvirt's DNS off and has DHCP name them instead; nothing keeps libvirt's. A network defined
# again keeps its <uuid>, its bridge's <mac> and its reservations (<hosts>: <host .../> lines).
# Usage: net_xml <name> <kind> <subnet> <domain> [dns servers] [uuid] [mac] [hosts]
net_xml() {
  local name="$1" kind="$2" domain="$4" dns="${5:-}" uuid="${6:-}" mac="${7:-}" hosts="${8:-}" h
  subnet_parse "$3" || return 1
  if [[ -n "$dns" ]]; then echo "<network xmlns:dnsmasq='http://libvirt.org/schemas/network/dnsmasq/1.0'>"
  else echo "<network>"
  fi
  echo "  <name>$(net_lv "$name")</name>"
  [[ -z "$uuid" ]] || echo "  <uuid>$uuid</uuid>"
  case "$kind" in nat|open) echo "  <forward mode='$kind'/>" ;; esac
  echo "  <bridge name='$(net_lv "$name")' stp='on' delay='0'/>"
  [[ -z "$mac" ]] || echo "  <mac address='$mac'/>"
  [[ -z "$domain" ]] || echo "  <domain name='$domain' localOnly='yes'/>"
  [[ -z "$dns" ]] || echo "  <dns enable='no'/>"
  echo "  <ip address='$(int_ip $((SN_BASE + 1)))' netmask='$SN_MASK'>"
  echo "    <dhcp>"
  echo "      <range start='$(int_ip $((SN_BASE + SN_SIZE / 2)))' end='$(int_ip $((SN_BASE + SN_SIZE - 2)))'/>"
  while IFS= read -r h; do [[ -z "$h" ]] || echo "      $h"; done <<< "$hosts"
  echo "    </dhcp>"
  echo "  </ip>"
  if [[ -n "$dns" ]]; then
    echo "  <dnsmasq:options>"
    echo "    <dnsmasq:option value='dhcp-option=option:dns-server,$dns'/>"
    echo "  </dnsmasq:options>"
  fi
  echo "</network>"
}

# What a definition's dns: and dns_servers: come to: the servers DHCP is to name, comma-separated,
# when libvirt's DNS is off (dns_servers:, else the host address); nothing for libvirt's own.
# Fails on settings that do not validate: nothing is to follow them.
# Usage: net_dns_want <dns> <dns_servers> <subnet>
net_dns_want() {
  local s
  case "$1" in
    ""|true) [[ -z "$2" ]] ;;
    false)
      if [[ -n "$2" ]]; then
        for s in ${2//,/ }; do ip_int "$s" >/dev/null || return 1; done
        echo "$2"
      else
        subnet_parse "$3" || return 1
        int_ip $((SN_BASE + 1))
      fi ;;
    *) return 1 ;;
  esac
}

# A network's DNS for a person, from what net_dns_want says
net_dns_text() {
  if [[ -n "$1" ]]; then echo "off (DHCP names ${1//,/, })"; else echo "libvirt's"; fi
}

# The DNS an installed network has, as net_dns_want says it
net_dns_have() { net_state_get "$1" .dns_servers; }

# Record an installed network's DNS
net_dns_record() {
  local f
  f=$(net_state_file "$1")
  if [[ -n "$2" ]]; then W="$2" yq -i '.dns = false | .dns_servers = strenv(W)' "$f"
  else yq -i 'del(.dns) | del(.dns_servers)' "$f"
  fi
}

# The machines on a network that run, one per line
net_on() {
  local m
  while IFS= read -r m; do
    [[ -z "$m" ]] || ! mach_running "$m" || echo "$m"
  done < <(net_machines "$1")
  return 0
}

# The machines on a network that run, comma-separated
net_running() { net_on "$1" | paste -sd, - | sed 's/,/, /g'; }

# Define an installed libvirt network of pmm's again, from its record, as <kind> with the DNS
# <want> (net_dns_want's), keeping libvirt's <uuid>, its bridge's <mac> and every reservation
# (<host .../>), record both, and restart it when it was running. A restart deletes and remakes
# the bridge, so its callers see that no machine on it runs. On a failure NR_ERR says what, 1.
# Usage: net_redefine <name> <kind> <want>
net_redefine() {
  local name="$1" kind="$2" want="$3" lv xml uuid mac hosts tmp was
  NR_ERR=""
  lv=$(net_lv "$name")
  xml=$(net_virsh net-dumpxml --inactive "$lv" 2>/dev/null) ||
    { NR_ERR="network $name: libvirt has no $lv (pmm network show $name)"; return 1; }
  uuid=$(sed -n 's:.*<uuid>\(.*\)</uuid>.*:\1:p' <<< "$xml" | head -n1)
  mac=$(sed -n "s:.*<mac address=['\"]\([^'\"]*\)['\"].*:\1:p" <<< "$xml" | head -n1)
  hosts=$(grep -o "<host [^>]*/>" <<< "$xml" || true)
  was=$(net_status "$name")
  tmp=$(mktemp "${TMPDIR:-/tmp}/pmm-net.XXXXXX")
  net_xml "$name" "$kind" "$(net_state_get "$name" .subnet)" "$(net_state_get "$name" .domain)" \
    "$want" "$uuid" "$mac" "$hosts" > "$tmp"
  net_virsh net-define "$tmp" >/dev/null || { rm -f "$tmp"; NR_ERR="libvirt did not take $name's new definition; it is as it was"; return 1; }
  rm -f "$tmp"
  K="$kind" yq -i '.kind = strenv(K)' "$(net_state_file "$name")"
  net_dns_record "$name" "$want"
  [[ "$was" == active ]] || return 0
  net_virsh net-destroy "$lv" >/dev/null ||
    { NR_ERR="network $name did not stop (virsh net-destroy $lv); its new definition applies when it is restarted"; return 1; }
  net_virsh net-start "$lv" >/dev/null || { NR_ERR="network $name did not start again (virsh net-start $lv)"; return 1; }
}

# Give an installed network the DNS its definition says (<want>, as net_dns_want): libvirt's
# network is defined again and restarted (net_redefine). A running machine's qemu tap is not
# attached to the new bridge, so it is not done while a machine on the network runs: it says
# which, and waits for an up when none does. Nothing when the network has it already; once per
# network a run.
# Usage: net_dns_apply <name> <want>
declare -gA PMM_NET_DNS_SEEN=()
net_dns_apply() {
  local name="$1" want="$2" have on
  [[ -z "${PMM_NET_DNS_SEEN[$name]:-}" ]] || return 0
  PMM_NET_DNS_SEEN[$name]=1
  [[ "$_PMM_NET_BACKEND" == libvirt && "$(net_state_get "$name" .kind)" != bridged ]] || return 0
  have=$(net_dns_have "$name")
  [[ "$have" != "$want" ]] || return 0
  on=$(net_running "$name")
  if [[ -n "$on" ]]; then
    warn "network $name: DNS $(net_dns_text "$have") -> $(net_dns_text "$want") restarts the network, which drops the links of the machines on it: not while $on run$( [[ "$on" == *,* ]] || echo s) on it. pmm down them, then pmm up"
    return 0
  fi
  echo "Network $name: DNS $(net_dns_text "$have") -> $(net_dns_text "$want"); defining it again and restarting it (its DHCP is down a moment; reservations kept)"
  net_redefine "$name" "$(net_state_get "$name" .kind)" "$want" || die "$NR_ERR"
}

# validate's warning for an installed network whose DNS its definition changes
# Usage: net_dns_drift_warn <label> <name> <want>
net_dns_drift_warn() {
  local have on
  net_installed "$2" && [[ "$(net_state_get "$2" .kind)" != bridged ]] || return 0
  have=$(net_dns_have "$2")
  [[ "$have" != "$3" ]] || return 0
  on=$(net_running "$2")
  _v_warn "$1: DNS $(net_dns_text "$have") -> $(net_dns_text "$3"): applies at the next up, which restarts $2 (its DHCP is down a moment)$([[ -z "$on" ]] || echo "; not while machines on it run ($on): pmm down them first")"
}

# --- a change of kind ---------------------------------------------------------------------------

# How an installed network differs from what its definition says: nothing (the same, or not
# installed), "kind" (only its kind, and both are libvirt networks of pmm's: net_kind_apply changes
# it), or "other" (its subnet, domain or bridge, or to or from bridged: removed and installed again)
# Usage: net_drift <name> <kind> <subnet> <domain> <interface>
net_drift() {
  local name="$1" kind="$2" have
  net_installed "$name" || return 0
  have=$(net_state_get "$name" .kind)
  if [[ "$(net_state_get "$name" .subnet)" != "$3" || "$(net_state_get "$name" .domain)" != "$4" ||
        "$(net_state_get "$name" .bridge)" != "$(net_bridge "$kind" "$name" "$5")" ]]; then echo other
  elif [[ "$have" == "$kind" ]]; then return 0
  elif [[ " $PMM_NET_LV_KINDS " == *" $have "* && " $PMM_NET_LV_KINDS " == *" $kind "* ]]; then echo kind
  else echo other
  fi
}

# What a change of kind stops, for a person: ", which stops a, b (started again after)", or
# nothing when no machine on it runs
net_kind_stops() {
  local on
  on=$(net_running "$1")
  [[ -z "$on" ]] || echo ", which stops $on (started again after)"
}

# Give an installed network the kind its definition says, and its DNS with it: the machines on it
# that run are stopped (all at once), and it is defined again and restarted (net_redefine). The
# ones stopped are left in NK_STOPPED, for the caller to start again once the network is up.
# `pmm network install -y`'s alone: a change of kind opens or closes the machines to the host's
# LAN, so it is never done at an up.
# Usage: net_kind_apply <name> <kind> <want>
net_kind_apply() {
  local name="$1" kind="$2" want="$3" have m
  NK_STOPPED=()
  have=$(net_state_get "$name" .kind)
  while IFS= read -r m; do [[ -z "$m" ]] || NK_STOPPED+=("$m"); done < <(net_on "$name")
  [[ ${#NK_STOPPED[@]} -eq 0 ]] || mach_stop_all "${NK_STOPPED[@]}"
  anfs_json_on || echo "Network $name: kind $have -> $kind; defining it again and restarting it (reservations kept)"
  net_redefine "$name" "$kind" "$want" ||
    die "$NR_ERR${NK_STOPPED[0]:+; stopped for it: ${NK_STOPPED[*]} (pmm up them)}"
  PMM_NET_DNS_SEEN[$name]=1
}

# Refuse to go on with an installed network whose kind its definition changes (net_drift: kind),
# naming the command that changes it: at an up, and in net_make. With _PMM_NET_KIND_WARN=true (up
# of a machine that runs already: nothing is started) it is a warning
# Usage: net_kind_refuse <name> <kind> <subnet> <domain> <interface>
net_kind_refuse() {
  local msg
  [[ "$(net_drift "$@")" == kind ]] || return 0
  msg="network $1 is $(net_state_get "$1" .kind) here and $2 in its definition: pmm network install $1 -y changes it$(net_kind_stops "$1")"
  if ${_PMM_NET_KIND_WARN:-false}; then warn "$msg"; else anfs_die_next "pmm network install $1 -n" "$msg"; fi
}

# validate's warning for an installed network whose kind its definition changes
# Usage: net_kind_drift_warn <label> <name> <kind> <subnet> <domain> <interface>
net_kind_drift_warn() {
  [[ "$(net_drift "$2" "$3" "$4" "$5" "$6")" == kind ]] || return 0
  _v_warn "$1: kind $(net_state_get "$2" .kind) -> $3: applies only at pmm network install $2 -y$(net_kind_stops "$2")"
}

# active | inactive | missing, for an installed network
net_status() {
  local name="$1"
  if [[ "$(net_state_get "$name" .kind)" == bridged ]]; then
    bridge_exists "$(net_state_get "$name" .bridge)" && echo active || echo missing
  elif [[ "$_PMM_NET_BACKEND" != libvirt ]]; then echo missing
  elif net_virsh net-list --name 2>/dev/null | grep -x "$(net_lv "$name")" >/dev/null; then echo active
  elif net_virsh net-list --all --name 2>/dev/null | grep -x "$(net_lv "$name")" >/dev/null; then echo inactive
  else echo missing
  fi
}

# The machines on a network, from their records, one per line
net_machines() {
  local f n m
  while IFS= read -r m; do
    f=$(state_file "$m")
    n=$(N="$1" yq -r '[.interfaces[]? | select(.network == strenv(N))] | length' "$f" 2>/dev/null) || n=0
    [[ "${n:-0}" == 0 ]] || echo "$m"
  done < <(mach_made)
  return 0
}

# Install a network from its definition. Again on an installed one only makes sure it is up.
net_install() {
  local id="$1"
  validate_network_quiet "$id" || anfs_die_next "pmm network validate ${id#*/}" "$id does not validate"
  net_make "${id#*/}" "$id" "$(net_get "$id" .kind)" "$(net_get "$id" .subnet)" "$(net_get "$id" .domain)" "$(net_get "$id" .interface)" \
    "$(net_dns_want "$(net_get "$id" .dns)" "$(net_get "$id" "$PMM_NET_SERVERS_Q")" "$(net_get "$id" .subnet)")"
}

# Make a network: define it in libvirt, have it start with the host, start it, let qemu attach to
# its bridge, and record it. <id> is its config's (local/<name>), a project's (@/<project>/<name>:
# its record says the project, and it goes with the project's last machine), or nothing (`pmm
# network create`). <dns> is net_dns_want's: an installed network whose DNS differs is given it.
# Usage: net_make <name> <id> <kind> <subnet> <domain> <interface> [dns]
net_make() {
  local name="$1" id="$2" kind="$3" subnet="$4" domain="$5" iface="$6" dns="${7:-}" bridge f tmp lv
  net_require
  bridge=$(net_bridge "$kind" "$name" "$iface") lv=$(net_lv "$name")
  if net_installed "$name"; then
    net_kind_refuse "$name" "$kind" "$subnet" "$domain" "$iface"
    [[ "$(net_drift "$name" "$kind" "$subnet" "$domain" "$iface")" != other ]] ||
      die "$name is installed with other settings; pmm network remove $name, then install it again"
    net_dns_apply "$name" "$dns"
    net_up "$name"
    echo "$name is installed ($kind, $(net_status "$name"))"
    return 0
  fi
  if [[ "$kind" == bridged ]]; then
    bridge_exists "$bridge" || die "$name: the host has no bridge '$bridge' (a bridged network uses one that is there; pmm does not make it)"
  else
    tmp=$(mktemp "${TMPDIR:-/tmp}/pmm-net.XXXXXX")
    net_xml "$name" "$kind" "$subnet" "$domain" "$dns" > "$tmp"
    net_virsh net-define "$tmp" >/dev/null || { rm -f "$tmp"; die "libvirt did not take $name's definition"; }
    rm -f "$tmp"
    net_virsh net-autostart "$lv" >/dev/null || warn "$name will not start with the host"
    net_virsh net-start "$lv" >/dev/null ||
      { net_virsh net-undefine "$lv" >/dev/null 2>&1 || true; die "$name did not start (is $subnet in use on this host?)"; }
  fi
  bridge_allow "$bridge"
  f=$(net_state_file "$name")
  mkdir -p "$(dirname "$f")"
  ID="$id" KIND="$kind" SUBNET="$subnet" BRIDGE="$bridge" DOMAIN="$domain" AT="$(now_iso)" \
    yq -n '.id = (strenv(ID) | select(. != "")) | .kind = strenv(KIND) | .bridge = strenv(BRIDGE) | .created_at = strenv(AT)
           | .subnet = (strenv(SUBNET) | select(. != "")) | .domain = (strenv(DOMAIN) | select(. != ""))' > "$f"
  [[ "$id" != "$PMM_FILE_SOURCE/"* ]] || P="$(cut -d/ -f2 <<< "$id")" yq -i '.project = strenv(P)' "$f"
  [[ -z "$dns" ]] || net_dns_record "$name" "$dns"
  echo "Installed network $name ($kind, ${subnet:-on $bridge}$([[ -z "$dns" ]] || echo ", DNS $(net_dns_text "$dns")"))"
}

# Make sure an installed network is there to attach to: start a stopped one
net_up() {
  local name="$1"
  case "$(net_status "$name")" in
    active) ;;
    inactive) net_virsh net-start "$(net_lv "$name")" >/dev/null || die "network $name did not start" ;;
    *) anfs_die_next "pmm network remove $name" "network $name is gone from this host: remove it, then install it again" ;;
  esac
  bridge_allow "$(net_state_get "$name" .bridge)"
}

# Take a network away: stop and undefine it, and forget its bridge
net_delete() {
  local name="$1"
  if [[ "$(net_state_get "$name" .kind)" != bridged && "$_PMM_NET_BACKEND" == libvirt ]]; then
    net_virsh net-destroy "$(net_lv "$name")" >/dev/null 2>&1 || true
    net_virsh net-undefine "$(net_lv "$name")" >/dev/null 2>&1 || true
    bridge_disallow "$(net_lv "$name")"
  fi
  rm -rf "${ANFS_PMM_DATA_HOME:?}/networks/$name"
}

# --- reservations -------------------------------------------------------------------------------

# A fixed address is a DHCP reservation in the network's dnsmasq, and the machine's name there
# Usage: net_reserve <add|delete> <network> <mac> <machine> <address>
net_reserve() {
  local verb="$1" name="$2" xml="<host mac='$3' name='$4' ip='$5'/>"
  local -a flags=(--config)
  [[ "$(net_status "$name")" != active ]] || flags+=(--live)
  if [[ "$verb" == add ]]; then
    net_virsh net-update "$(net_lv "$name")" delete ip-dhcp-host "<host mac='$3'/>" "${flags[@]}" >/dev/null 2>&1 || true
    net_virsh net-update "$(net_lv "$name")" add ip-dhcp-host "$xml" "${flags[@]}" >/dev/null ||
      die "could not reserve $5 for $4 on $name"
  else
    net_virsh net-update "$(net_lv "$name")" delete ip-dhcp-host "$xml" "${flags[@]}" >/dev/null 2>&1 || true
  fi
}

# The addresses machines hold on a network, from their records, one per line
net_addresses() {
  local f
  for f in $(mach_state_files); do
    [[ -f "$f" ]] || continue
    N="$1" yq -r '.interfaces[]? | select(.network == strenv(N)) | .address | select(. != null and . != "")' "$f" 2>/dev/null || true
  done
}

# The first address of an installed network nothing holds, from its second upward
net_free_address() {
  local name="$1" taken a
  subnet_parse "$(net_state_get "$name" .subnet)" || return 1
  taken=" $(net_addresses "$name" | paste -sd' ' -) "
  for (( a = SN_BASE + 2; a < SN_BASE + SN_SIZE / 2; a++ )); do
    [[ "$taken" == *" $(int_ip "$a") "* ]] || { int_ip "$a"; return 0; }
  done
  return 1
}

# --- validate -----------------------------------------------------------------------------------

# Check one of the config's networks, saying its problems (_v_err, _v_warn: validate.sh's rows)
validate_network() {
  local id="$1" k errs
  [[ "$(N="${id#*/}" yq -r '.[strenv(N)] | tag' "$_PMM_NETWORKS_FILE" 2>/dev/null)" == "!!map" ]] ||
    { _v_err "${id#*/}: is not a map of settings ($PMM_NET_KEYS)"; return; }
  net_name_ok "${id#*/}" || _v_err "the name '${id#*/}': lowercase letters, digits, . _ - and at most 11 characters"
  while IFS= read -r k; do
    [[ " $PMM_NET_KEYS " == *" $k "* ]] || _v_err "$k: is not a network setting ($PMM_NET_KEYS)"
  done < <(N="${id#*/}" yq -r '.[strenv(N)] | keys | .[]' "$_PMM_NETWORKS_FILE")

  errs=$V_ERRORS
  validate_network_settings "${id#*/}" "$(net_get "$id" .kind)" "$(net_get "$id" .subnet)" "$(net_get "$id" .interface)" "$(net_get "$id" .domain)" \
    "$(net_get "$id" .dns)" "$(net_get "$id" "$PMM_NET_SERVERS_Q")"
  [[ "$V_ERRORS" -gt "$errs" ]] || {
    net_dns_drift_warn dns "${id#*/}" "$(net_dns_want "$(net_get "$id" .dns)" "$(net_get "$id" "$PMM_NET_SERVERS_Q")" "$(net_get "$id" .subnet)")"
    net_kind_drift_warn kind "${id#*/}" "$(net_get "$id" .kind)" "$(net_get "$id" .subnet)" "$(net_get "$id" .domain)" "$(net_get "$id" .interface)"
  }
}

# The checks on a network's settings, wherever they are from: a definition, or the command line
# of `pmm network create`
# Usage: validate_network_settings <name> <kind> <subnet> <interface> <domain> [dns] [dns_servers]
validate_network_settings() {
  local name="$1" kind="$2" subnet="$3" iface="$4" domain="$5" dns="${6:-}" servers="${7:-}" other f s
  case "$kind" in
    nat|open|isolated)
      if [[ -z "$subnet" ]]; then _v_err "subnet: is required for $([[ "$kind" == open ]] && echo an || echo a) $kind network (10.20.0.0/24)"
      elif ! subnet_parse "$subnet"; then _v_err "subnet '$subnet' is not a network address with a prefix of 16 to 28 (10.20.0.0/24)"
      else
        while IFS= read -r other; do
          [[ "${other#*/}" != "$name" ]] || continue
          [[ "$(net_get "$other" .subnet)" != "$subnet" ]] || _v_err "subnet $subnet is also $other's"
        done < <(net_all_ids)
        # and the networks the config does not define (network create, a project's)
        for f in "$ANFS_PMM_DATA_HOME"/networks/*/state.yml; do
          [[ -f "$f" ]] || continue
          other=$(basename "$(dirname "$f")")
          [[ "$other" != "$name" ]] && ! net_canon "$other" >/dev/null || continue
          [[ "$(net_state_get "$other" .subnet)" != "$subnet" ]] || _v_err "subnet $subnet is also the network $other's"
        done
      fi
      [[ -z "$iface" ]] || _v_err "interface: is for a bridged network"
      [[ -z "$servers" || "$dns" == false ]] ||
        _v_err "dns_servers: is for dns: false (what DHCP names when libvirt's DNS is off)"
      for s in ${servers//,/ }; do
        ip_int "$s" >/dev/null || _v_err "dns_servers: '$s' is not an IPv4 address"
      done
      ;;
    bridged)
      [[ -n "$iface" ]] || _v_err "interface: is required for a bridged network (a bridge the host has)"
      [[ -z "$subnet" ]] || _v_err "subnet: a bridged network's addresses are the LAN's"
      [[ -z "$domain" ]] || _v_err "domain: a bridged network's names are the LAN's"
      [[ -z "$dns$servers" ]] || _v_err "dns: a bridged network's DNS is the LAN's"
      [[ -z "$iface" || "$iface" =~ ^[A-Za-z0-9_.-]{1,15}$ ]] || _v_err "interface '$iface' is not an interface name"
      ;;
    "") _v_err "kind: is required (${PMM_NET_KINDS// /, })" ;;
    *) _v_err "kind '$kind' (${PMM_NET_KINDS// /, })" ;;
  esac
  [[ -z "$domain" || "$domain" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || _v_err "domain '$domain': lowercase letters, digits, . -"
  case "$dns" in
    ""|true|false) ;;
    *) _v_err "dns '$dns': true (libvirt's dnsmasq answers DNS on the host address, the default) or false (DHCP only: the host's own DNS can have it)" ;;
  esac
  return 0
}

# network install's: network <id> in this process, the rows not ok on stderr; 1 on a fail
validate_network_quiet() {
  _pmm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=()
  _v_begin "$1" network "$_PMM_NETWORKS_FILE"
  validate_network "$1" || true
  _v_end
  _pmm_v_said "network validate"
  (( ${_ANFS_V_N[fail]:-0} == 0 ))
}

# --- commands -----------------------------------------------------------------------------------

# `pmm network list`: NETWORK STATUS KIND SUBNET MACHINES. NETWORK is local/<name> for the
# config's (networks.yml); one made with `network create`, a project's (<project>_<name>), or one
# the config no longer has, is its plain name. STATUS: active, inactive (installed, not started),
# missing (installed, and gone from the host), defined (not installed).
cmd_network_list() {
  local id name d
  local -A seen=()
  {
    while IFS= read -r id; do
      name="${id#*/}"
      seen[$name]=1
      anfs_row "$name" "$id" "$(net_installed "$name" && net_status "$name" || echo defined)" \
        "$(net_get "$id" .kind)" "$(net_get "$id" .subnet "$(net_get "$id" .interface)")" "$(net_machines "$name" | paste -sd, -)"
    done < <(net_all_ids)
    for d in "$ANFS_PMM_DATA_HOME"/networks/*/; do
      [[ -f "${d}state.yml" ]] || continue
      name=$(basename "$d")
      [[ -z "${seen[$name]:-}" ]] || continue
      anfs_row "$name" "$name" "$(net_status "$name")" "$(net_setting "$name" kind)" "$(net_setting "$name" subnet | grep . || net_setting "$name" interface)" "$(net_machines "$name" | paste -sd, -)"
    done
  } | anfs_sorted | anfs_table
}

# `pmm network show <network>` (lib/anfs/detail.sh): pmm network list's keys first (network,
# status, kind, subnet, machines: comma-separated, as the list's), then what it is and who is on it
PMM_NETWORK_SHOW_DETAIL="network:Name status kind subnet machines:- definition bridge interface:- host:- \
dhcp dhcp_from:- dhcp_to:- machines_from:- domain dns dns_servers:- members[machine,mac,address]:Machines"
! declare -F anfs_detail_declare >/dev/null || anfs_detail_declare "network show" "$PMM_NETWORK_SHOW_DETAIL"

cmd_network_show() {
  local name id kind subnet m f mac addr dns=""
  net_find "$1"
  name="$N_NAME" id="$N_ID"
  anfs_field network "${id:-$name}"
  if [[ -n "$id" ]]; then anfs_field definition "$_PMM_NETWORKS_FILE" "$name"
  elif [[ "$(net_state_get "$name" .id)" == "$PMM_FILE_SOURCE/"* ]]; then
    anfs_field --text "the project $(net_state_get "$name" .project)'s (its pmm.yml's networks:)" definition ""
  elif [[ -n "$(net_state_get "$name" .id)" ]]; then anfs_field --text gone definition ""
  else anfs_field --text "none: it was made with pmm network create" definition ""
  fi
  kind=$(net_setting "$name" kind) subnet=$(net_setting "$name" subnet)
  anfs_field kind "$kind"
  anfs_field status "$(net_installed "$name" && net_status "$name" || echo defined)"
  if [[ "$kind" == bridged ]]; then
    anfs_field bridge "$(net_setting "$name" interface)" "the host's"
    anfs_field interface "$(net_setting "$name" interface)"
    anfs_field --label - subnet "$(net_setting "$name" interface)"
  else
    anfs_field bridge "$(net_lv "$name")"
    if subnet_parse "$subnet"; then
      anfs_field subnet "$subnet" "host $(int_ip $((SN_BASE + 1)))"
      anfs_field host "$(int_ip $((SN_BASE + 1)))"
      anfs_field --text "$(int_ip $((SN_BASE + SN_SIZE / 2))) to $(int_ip $((SN_BASE + SN_SIZE - 2))); machines from $(int_ip $((SN_BASE + 2)))" \
        dhcp "$(int_ip $((SN_BASE + SN_SIZE / 2)))-$(int_ip $((SN_BASE + SN_SIZE - 2)))"
      anfs_field dhcp_from "$(int_ip $((SN_BASE + SN_SIZE / 2)))"
      anfs_field dhcp_to "$(int_ip $((SN_BASE + SN_SIZE - 2)))"
      anfs_field machines_from "$(int_ip $((SN_BASE + 2)))"
    else
      anfs_field subnet "$subnet"
    fi
    anfs_field domain "$(net_setting "$name" domain)"
    if net_installed "$name"; then dns=$(net_dns_have "$name")
    elif [[ -n "$id" ]]; then dns=$(net_dns_want "$(net_get "$id" .dns)" "$(net_get "$id" "$PMM_NET_SERVERS_Q")" "$subnet")
    fi
    anfs_field --text "$(net_dns_text "$dns")" dns "$([[ -n "$dns" ]] && echo off || echo libvirt)"
    anfs_field dns_servers "$dns"
  fi
  anfs_field machines "$(net_machines "$name" | paste -sd, -)"
  while IFS= read -r m; do
    [[ -n "$m" ]] || continue
    f=$(state_file "$m")
    while IFS=$'\t' read -r mac addr; do
      anfs_entry --text "$m $mac${addr:+ $addr}" members "$m" "" "mac=$mac" "address=$addr"
    done < <(N="$name" yq -r '.interfaces[] | select(.network == strenv(N)) | [.mac, (.address // "")] | @tsv' "$f")
  done < <(net_machines "$name")
  anfs_detail
}

cmd_network_path() {
  net_find "$1"
  [[ -n "$N_ID" ]] || anfs_die_next "pmm network show $N_NAME" "$N_NAME has no definition in $(tilde "$_PMM_NETWORKS_FILE") (show prints its settings)"
  echo "$_PMM_NETWORKS_FILE"
}

# `pmm network create <network> --kind K [--subnet CIDR] [--interface IF] [--domain D]`: make a
# network now. No definition is written: it is recorded with pmm's data, as an installed one is.
cmd_network_create() {
  local name="$1" kind="${CLI_OPT[kind]:-}" subnet="${CLI_OPT[subnet]:-}" iface="${CLI_OPT[interface]:-}" domain="${CLI_OPT[domain]:-}"
  net_name_ok "$name" || die "network names are lowercase letters, digits, . _ - and at most 11 characters"
  ! net_canon "$name" >/dev/null || anfs_fail 73 "$name is in $(tilde "$_PMM_NETWORKS_FILE"): pmm network install $name"
  ! net_installed "$name" || anfs_fail_next 73 "pmm network show $name" "$name already exists"
  [[ -n "$kind" ]] || cli_usage_err "--kind is required (${PMM_NET_KINDS// /, })"
  # the same rules as a definition's (network validate), on the command line's settings
  _pmm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=()
  _v_begin "$name" network
  validate_network_settings "$name" "$kind" "$subnet" "$iface" "$domain" || true
  _v_end
  _pmm_v_said "network validate"
  (( ${_ANFS_V_N[fail]:-0} == 0 )) || die "$name was not made: its settings do not validate"
  if plan_dry; then
    plan_head "$(plan_cmd "$@")"
    plan_title "Make network $name"
    plan_net_make "$name" "$kind" "$subnet" "$domain" "$iface"
    plan_tail
    return 0
  fi
  net_make "$name" "" "$kind" "$subnet" "$domain" "$iface"
  anfs_result name "$name" kind "$kind"
}

# The definition an installed or defined network <name> is made from, in ND_*: networks.yml's
# (ND_ID local/<name>), or for a project's own network, its project's pmm.yml's (ND_ID
# @/<project>/<key>, ND_FILE: the file a machine of that project on it was made from, else the
# current project's, which is how one is installed before any machine of it: by its name,
# <project>_<key>, where its pmm.yml is). ND_DNS is what its dns: and dns_servers: come to, once it
# validates (net_def_ok). 1 when there is none: a network made with network create, or a
# project's whose file is neither a machine's on it nor the current project's.
# Usage: net_def <name>
net_def() {
  local name="$1" id p key="" m f=""
  ND_NAME="$name" ND_ID="" ND_FILE="" ND_DNS=""
  if id=$(net_canon "$name"); then
    ND_ID="$id"
    ND_KIND=$(net_get "$id" .kind) ND_SUBNET=$(net_get "$id" .subnet) ND_DOMAIN=$(net_get "$id" .domain)
    ND_IFACE=$(net_get "$id" .interface) ND_DNS_SET=$(net_get "$id" .dns) ND_SERVERS=$(net_get "$id" "$PMM_NET_SERVERS_Q")
    return 0
  fi
  if net_installed "$name"; then
    id=$(net_state_get "$name" .id)
    [[ "$id" == "$PMM_FILE_SOURCE"/*/* ]] || return 1
    p=$(cut -d/ -f2 <<< "$id") key="${id#"$PMM_FILE_SOURCE/$p/"}"
    while IFS= read -r m; do
      [[ -n "$m" && "$(state_get "$m" .project)" == "$p" ]] || continue
      f=$(state_get "$m" .file)
      [[ -f "$f" ]] && project_net_declared "$f" "$key" && ! project_net_external "$f" "$key" && break
      f=""
    done < <(net_machines "$name")
    if [[ -z "$f" && "$PMM_PROJECT" == "$p" && "$(project_net_key "$PMM_PROJECT_FILE" "$p" "$name")" == "$key" ]]; then
      f="$PMM_PROJECT_FILE"
    fi
  elif [[ -n "$PMM_PROJECT" ]] && key=$(project_net_key "$PMM_PROJECT_FILE" "$PMM_PROJECT" "$name"); then
    p="$PMM_PROJECT" f="$PMM_PROJECT_FILE" id="$PMM_FILE_SOURCE/$PMM_PROJECT/$key"
  fi
  [[ -n "$f" ]] || return 1
  ND_ID="$id" ND_FILE="$f"
  ND_KIND=$(project_net_get "$f" "$key" .kind) ND_SUBNET=$(project_net_get "$f" "$key" .subnet)
  ND_DOMAIN=$(project_net_get "$f" "$key" .domain) ND_IFACE=$(project_net_get "$f" "$key" .interface)
  ND_DNS_SET=$(project_net_get "$f" "$key" .dns) ND_SERVERS=$(project_net_get "$f" "$key" "$PMM_NET_SERVERS_Q")
}

# True when net_def's definition validates (its rows not ok on stderr), and then ND_DNS is set
net_def_ok() {
  if [[ -z "$ND_FILE" ]]; then
    validate_network_quiet "$ND_ID" || return 1
  else
    _pmm_v_lib
    _ANFS_V_ROWS=() _ANFS_V_N=()
    _v_begin "$ND_NAME" network "$ND_FILE"
    validate_network_settings "$ND_NAME" "$ND_KIND" "$ND_SUBNET" "$ND_IFACE" "$ND_DOMAIN" "$ND_DNS_SET" "$ND_SERVERS" || true
    _v_end
    _pmm_v_said "validate"
    (( ${_ANFS_V_N[fail]:-0} == 0 )) || return 1
  fi
  ND_DNS=$(net_dns_want "$ND_DNS_SET" "$ND_SERVERS" "$ND_SUBNET")
}

# What to run to see why net_def's definition does not validate
net_def_check() { if [[ -z "$ND_FILE" ]]; then echo "pmm network validate $ND_NAME"; else echo "pmm validate -f $(tilde "$ND_FILE")"; fi; }

# `pmm network install [-y] <network>...`: make the host's networks (networks.yml) now, and give
# an installed one, or a project's own, what its definition says. A machine's networks are made
# with it anyway; a project's own is made here before any machine of it is (its name,
# <project>_<key>, where its pmm.yml is), so what the host needs around it (its firewall's rules)
# can be there first. A change of kind (between nat, open and isolated) is done on -y alone: it
# stops the machines on the network that run and starts them again after; without -y its plan,
# and no.
cmd_network_install() {
  local arg name m why=""
  local -a names=() changes=() restart=()
  for arg in "$@"; do
    [[ "$arg" != */ ]] || cli_usage_err "networks are not in sources: a host's are $(tilde "$_PMM_NETWORKS_FILE") (pmm help networks)"
    # the current project's own network, not made yet
    if [[ "$arg" != */* && -n "$PMM_PROJECT" ]] && ! net_known "$arg" &&
       project_net_key "$PMM_PROJECT_FILE" "$PMM_PROJECT" "$arg" >/dev/null; then
      N_NAME="$arg"
    else
      net_find "$arg"
    fi
    net_def "$N_NAME" ||
      die "$N_NAME is not in $(tilde "$_PMM_NETWORKS_FILE"): nothing to install it from (nor is it a project's own network)"
    names+=("$N_NAME")
  done
  [[ ${#names[@]} -gt 0 ]] || { echo "No networks to install"; return 0; }
  if plan_dry; then
    plan_head "$(plan_cmd "$@")"
    for name in "${names[@]}"; do _net_install_plan "$name"; done
    plan_tail
    return 0
  fi
  if [[ "$ANFS_PMM_INSTALL" == validate ]]; then
    for name in "${names[@]}"; do
      net_def "$name"
      net_def_ok && echo "$ND_ID ok" || anfs_die_next "$(net_def_check)" "$ND_ID does not validate"
    done
    return 0
  fi
  for name in "${names[@]}"; do
    net_def "$name"
    net_def_ok || anfs_die_next "$(net_def_check)" "$ND_ID does not validate"
    [[ "$(net_drift "$name" "$ND_KIND" "$ND_SUBNET" "$ND_DOMAIN" "$ND_IFACE")" == kind ]] || continue
    changes+=("$name")
    why+="${why:+; }$name: kind $(net_state_get "$name" .kind) -> $ND_KIND restarts it$(net_kind_stops "$name" | sed 's/^, which/ and/')"
  done
  # a change of kind: the plan before the refusal, naming what it would stop
  if [[ ${#changes[@]} -gt 0 ]] && ! ${CLI_OPT[yes]:-false}; then
    plan_head "$(plan_cmd "$@")"
    for name in "${changes[@]}"; do _net_install_plan "$name"; done
    anfs_die_next "pmm network install -y $*" "$why: not without -y"
  fi
  for name in "${names[@]}"; do
    net_def "$name"
    net_def_ok >/dev/null 2>&1
    NK_STOPPED=()
    [[ " ${changes[*]-} " != *" $name "* ]] || net_kind_apply "$name" "$ND_KIND" "$ND_DNS"
    net_make "$name" "$ND_ID" "$ND_KIND" "$ND_SUBNET" "$ND_DOMAIN" "$ND_IFACE" "$ND_DNS"
    restart+=("${NK_STOPPED[@]}")
  done
  # what a change of kind stopped, started again on the network it is now
  for m in "${restart[@]}"; do
    if anfs_json_on; then cli_run up "$m" >&2; else cli_run up "$m"; fi
  done
}

# What cmd_network_install does for network <name> (net_def's), nothing changed
_net_install_plan() {
  local name="$1"
  net_def "$name"
  plan_title "Install network $name"
  if [[ "$ANFS_PMM_INSTALL" == validate ]]; then
    net_def_ok || die "$ND_ID does not validate"
    plan_line keep "$ND_ID: validated only (ANFS_PMM_INSTALL=validate)"
    return 0
  fi
  net_def_ok || anfs_die_next "$(net_def_check)" "$ND_ID does not validate"
  if net_installed "$name"; then
    case "$(net_drift "$name" "$ND_KIND" "$ND_SUBNET" "$ND_DOMAIN" "$ND_IFACE")" in
      kind)
        plan_net_kind "$name" "$ND_KIND" "$ND_DNS"
        return 0 ;;
      other)
        plan_line refuse "$name: installed with other settings than its definition's (pmm network remove $name, then install it again)"
        return 0 ;;
    esac
    plan_line keep "$name: installed ($(net_status "$name")); started if it is stopped"
    [[ "$_PMM_NET_BACKEND" != libvirt || "$(net_state_get "$name" .kind)" == bridged || "$(net_dns_have "$name")" == "$ND_DNS" ]] ||
      plan_line define "$name again: DNS $(net_dns_text "$(net_dns_have "$name")") -> $(net_dns_text "$ND_DNS"), and restart it (unless a machine on it runs)"
    return 0
  fi
  plan_net_make "$name" "$ND_KIND" "$ND_SUBNET" "$ND_DOMAIN" "$ND_IFACE" "$ND_DNS"
}

# `pmm network rm [-y] <network>...`: refused while machines are on it. A definition is never
# touched: `pmm network install` makes the network again from it.
cmd_network_remove() {
  local spec on i
  local -a names=() ids=()
  for spec in "$@"; do
    net_find "$spec"
    on=$(net_machines "$N_NAME" | paste -sd' ' -)
    [[ -z "$on" ]] || die "$N_NAME has machines on it ($on); pmm rm them first"
    names+=("$N_NAME") ids+=("$N_ID")
  done
  # the plan: -n's, and before the question
  if plan_dry || ! ${CLI_OPT[yes]:-false}; then
    plan_head "$(plan_cmd "$@")"
    for i in "${!names[@]}"; do
      plan_title "Remove network ${names[$i]}"
      if ! net_installed "${names[$i]}"; then
        plan_line keep "${names[$i]}: not installed here"
        continue
      fi
      if [[ "$(net_state_get "${names[$i]}" .kind)" != bridged && "$_PMM_NET_BACKEND" == libvirt ]]; then
        plan_line stop "libvirt network $(net_lv "${names[$i]}"), and undefine it"
        plan_line disallow "$(net_lv "${names[$i]}") in $(tilde "$_PMM_BRIDGE_CONF") (qemu's bridge helper)"
      fi
      plan_line delete "$(tilde "$ANFS_PMM_DATA_HOME/networks/${names[$i]}") (its record)"
      [[ -z "${ids[$i]}" ]] || plan_line keep "its definition in $(tilde "$_PMM_NETWORKS_FILE")"
    done
    if plan_dry; then plan_tail; return 0; fi
  fi
  confirm "rm takes networks away from this host" "Remove ${names[*]}?"
  for i in "${!names[@]}"; do
    net_installed "${names[$i]}" && net_delete "${names[$i]}"
    if [[ -n "${ids[$i]}" ]]; then
      echo "Removed network ${names[$i]} (still in $(tilde "$_PMM_NETWORKS_FILE"))"
    else
      echo "Removed network ${names[$i]}"
    fi
  done
}
