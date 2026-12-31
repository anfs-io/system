#!/usr/bin/env bash
# pmm library: a machine's interfaces on pmm networks, and the ssh config fragment.
# Sourced by ~/.local/bin/pmm; functions only.
#
# A machine's networks: (Compose's) lists them: [lab], or {lab: {ipv4_address: 10.20.0.11,
# mac_address: 52:54:...}}; in a pmm.yml a name is the file's own network or an external one.
# At create each gets a MAC, minted once and kept in the machine's record (state.yml), so a lease
# and a reservation survive down, up and reset. On a nat or isolated network each also gets an
# address to keep (its own, or the first one free), reserved in the network's DHCP under the
# machine's name; nothing is configured inside the guest. On a bridged network the address is
# whatever the LAN gives.
#
# ssh goes to the first interface with an address pmm knows, and such a machine has no user-mode
# nic. One whose interfaces are all bridged keeps it, and its forwarded port.

PMM_IFACE_KEYS="ipv4_address mac_address"

mac_ok()   { [[ "$1" =~ ^[0-9a-f]{2}(:[0-9a-f]{2}){5}$ ]]; }
# qemu's own prefix, and three random bytes
mac_mint() { printf '52:54:00:%02x:%02x:%02x\n' $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)); }

# A resource's interfaces, from its networks: (Compose's), in order, one per line:
# network|address|mac, the network by the name it has on this host (net_real)
# Usage: iface_defs <id>
iface_defs() {
  local net addr mac
  while IFS='|' read -r net addr mac; do
    [[ -n "$net" ]] || continue
    printf '%s|%s|%s\n' "$(net_real "$1" "$net")" "$addr" "$mac"
  done < <(mach_nets "$1")
}

# The name a machine's networks: entry <name> has on this host: a project's own network is
# <project>_<name> (or its name:), an external one the host network it names (project.sh); a
# source's or a run machine's names a host network as it is
# Usage: net_real <id> <name>
net_real() {
  if mach_is_file "$1"; then project_net_real "$(mach_yml "$1")" "$(cut -d/ -f2 <<< "$1")" "$2"
  else echo "$2"
  fi
}

# A machine's interfaces as made, one per line: network<TAB>bridge<TAB>mac<TAB>address (- for none)
mach_ifaces() {
  local f="${2:-$(state_file "$1")}"
  [[ -f "$f" ]] || return 0
  yq -r '.interfaces[]? | [.network, .bridge, .mac, .address // "-"] | @tsv' "$f" 2>/dev/null || true
}

# Check a resource's networks:, printing its problems; adds to V_ERRORS / V_WARNINGS
validate_networks() {
  local id="$1" t i=0 k name net kind addr mac line
  local -A seen=()
  t=$(mach_q "$id" '.networks | tag' 2>/dev/null)
  case "$t" in
    '!!null'|'') return 0 ;;
    '!!seq')
      [[ "$(mach_q "$id" '[.networks[] | select(tag != "!!str")] | length' 2>/dev/null)" == 0 ]] ||
        { _v_err "networks: a list holds names (- lan)"; return 0; } ;;
    '!!map')
      while IFS=$'\t' read -r name k; do
        [[ -z "$k" || " $PMM_IFACE_KEYS " == *" $k "* ]] || _v_err "networks.$name.$k: is not a machine's network setting ($PMM_IFACE_KEYS)"
      done < <(mach_q "$id" '.networks | to_entries | .[] | select(.value | tag == "!!map") | .key as $n | .value | keys | .[] | [$n, .] | @tsv' 2>/dev/null)
      [[ "$(mach_q "$id" '[.networks[] | select(tag != "!!map" and tag != "!!null")] | length' 2>/dev/null)" == 0 ]] ||
        { _v_err "networks: a map is name: {ipv4_address, mac_address}"; return 0; } ;;
    *) _v_err "networks: is a list of names, or name: {ipv4_address, mac_address} (Compose's)"; return 0 ;;
  esac
  while IFS='|' read -r name addr mac; do
    [[ -n "$name" ]] || continue
    [[ -z "${seen[$name]:-}" ]] || _v_err "networks: $name is listed twice"
    seen[$name]=1
    [[ -z "$mac" ]] || mac_ok "$mac" || _v_err "networks.$name: mac_address '$mac' (52:54:00:12:34:56, lowercase)"
    if mach_is_file "$id"; then
      if ! project_net_declared "$(mach_yml "$id")" "$name"; then
        _v_err "networks: '$name' is not one of the file's networks: (declare it there; external: true for a host network)"
        continue
      fi
      net=$(net_real "$id" "$name")
      if project_net_external "$(mach_yml "$id")" "$name"; then
        net_known "$net" || { _v_err "networks: $name is the host network '$net', which is not here (pmm network list)"; continue; }
        kind=$(net_setting "$net" kind) line=$(net_setting "$net" subnet)
      else
        kind=$(project_net_get "$(mach_yml "$id")" "$name" .kind) line=$(project_net_get "$(mach_yml "$id")" "$name" .subnet)
      fi
    else
      net="$name"
      if ! net_known "$net"; then
        _v_err "networks: '$net' not found (pmm network list; a host's are $(tilde "$_PMM_NETWORKS_FILE"))"
        continue
      fi
      kind=$(net_setting "$net" kind) line=$(net_setting "$net" subnet)
    fi
    [[ -z "$addr" ]] && continue
    if [[ "$kind" == bridged ]]; then _v_err "networks.$name: ipv4_address: $name is bridged, and its addresses are the LAN's"
    elif ! subnet_has "$line" "$addr"; then _v_err "networks.$name: $addr is not an address in $name ($line)"
    fi
  done < <(mach_nets "$id")
  [[ -z "$(mach_list "$id" .ports)" ]] || ! iface_known_address "$id" ||
    _v_warn "ports: are forwards on 127.0.0.1 for a machine with no network; this one is reached at its address"
  while IFS= read -r line; do [[ -z "$line" ]] || _v_err "$line"; done < <(net_host_problems)
  # a made machine whose record no longer agrees: what its next up changes (ifaces_sync)
  [[ "$V_ERRORS" -eq 0 ]] && ! mach_is_run "$id" || return 0
  if mach_is_file "$id"; then name="${id#*/}"; else name=$(mach_named "$id"); fi
  mach_exists "$name" && [[ "$(state_get "$name" .backend)" != tart ]] || return 0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    if mach_running "$name"; then _v_warn "networks: $line, against $name's interfaces: applies at the next up after pmm down"
    else _v_warn "networks: $line, against $name's interfaces: applies at the next up"
    fi
  done < <(ifaces_drift "$name" "$id")
  return 0
}

# True when a resource has an interface on a nat or isolated network: pmm will know its address
iface_known_address() {
  local id="$1" net name _a _m kind
  while IFS='|' read -r name _a _m; do
    [[ -n "$name" ]] || continue
    if mach_is_file "$id" && ! project_net_external "$(mach_yml "$id")" "$name"; then
      kind=$(project_net_get "$(mach_yml "$id")" "$name" .kind)
    else
      net=$(net_real "$id" "$name")
      net_known "$net" || continue
      kind=$(net_setting "$net" kind)
    fi
    [[ "$kind" == bridged ]] || return 0
  done < <(mach_nets "$id")
  return 1
}

# Give back what a machine holds on its networks: its reservations
# Usage: ifaces_release <name> [state file]
ifaces_release() {
  local name="$1" net bridge mac addr
  while IFS=$'\t' read -r net bridge mac addr; do
    [[ -n "$net" && "$addr" != - ]] || continue
    net_installed "$net" || continue
    net_reserve delete "$net" "$mac" "$(mach_flat "$name")" "$addr"
  done < <(mach_ifaces "$name" "${2:-}")
}

# Record a machine's interfaces from its resource, and reserve their addresses. Its networks
# are made first (the config's, or its project's own), as its image is built first. <old> is what mach_ifaces said before the
# record was rewritten (a reset): a network it was already on keeps its MAC, and its address
# unless the resource now names one.
# <old mac> is the user-mode nic's.
# Usage: ifaces_record <name> <id> <old> <old mac>
ifaces_record() {
  local name="$1" id="$2" old="$3" f net nid kind bridge mac addr was dmac daddr
  f=$(state_file "$name")
  # the user-mode nic's own MAC: qemu's default is the same on every machine
  mac="${4:-}"; [[ -n "$mac" ]] || mac=$(mac_mint)
  MAC="$mac" yq -i '.mac = strenv(MAC)' "$f"
  while IFS='|' read -r net daddr dmac; do
    [[ -n "$net" ]] || continue
    # one `pmm network create` made is there already, and has no definition to install it from
    if ! net_installed "$net"; then
      if nid=$(net_canon "$net"); then net_install "$nid" >&2
      elif mach_is_file "$id" && project_net_make "$id" "$net" >&2; then :
      else anfs_die_next "pmm network list" "$name: network '$net' not found"
      fi
    fi
    net_up "$net"
    kind=$(net_state_get "$net" .kind) bridge=$(net_state_get "$net" .bridge)
    was=$(awk -F'\t' -v n="$net" '$1 == n { print $3 "\t" $4; exit }' <<< "$old")
    mac="$dmac"; [[ -n "$mac" ]] || mac="${was%%$'\t'*}"; [[ -n "$mac" ]] || mac=$(mac_mint)
    addr=""
    if [[ "$kind" != bridged ]]; then
      addr="$daddr"
      [[ -n "$addr" || -z "$was" || "${was#*$'\t'}" == - ]] || addr="${was#*$'\t'}"
      if [[ -z "$addr" ]]; then
        addr=$(net_free_address "$net") || die "$net has no address left for $name"
      elif grep -qx "$addr" <<< "$(net_addresses "$net")"; then
        anfs_die_next "pmm network show $net" "$addr on $net is another machine's"
      fi
      net_reserve add "$net" "$mac" "$(mach_flat "$name")" "$addr"
    fi
    NET="$net" BRIDGE="$bridge" MAC="$mac" \
      yq -i '.interfaces += [{"network": strenv(NET), "bridge": strenv(BRIDGE), "mac": strenv(MAC)}]' "$f"
    [[ -z "$addr" ]] || ADDR="$addr" yq -i '.interfaces[-1].address = strenv(ADDR)' "$f"
  done < <(iface_defs "$id")
}

# An interface's address for a person: a bridged one's is the LAN's
_iface_addr() { [[ "$1" == - ]] && echo "(from the LAN)" || echo "$1"; }

# How a made machine's interfaces (its record) differ from its resource's networks:, one line
# per interface ("added <net>", "removed <net>", "<net>: <old> -> <new>" for its address or MAC),
# and "order: <net>, ..." when the networks both have are in another order. Nothing when they
# agree. An address or MAC the resource leaves out is the one kept: no difference.
# Usage: ifaces_drift <name> <id>
ifaces_drift() {
  local name="$1" id="$2" net addr mac _b
  local -a defo=() oldo=() dcommon=() ocommon=()
  local -A om=() oa=() dn=()
  while IFS=$'\t' read -r net _b mac addr; do
    [[ -n "$net" ]] || continue
    oldo+=("$net") om[$net]="$mac" oa[$net]="$addr"
  done < <(mach_ifaces "$name")
  while IFS='|' read -r net addr mac; do
    [[ -n "$net" ]] || continue
    defo+=("$net") dn[$net]=1
    if [[ -z "${om[$net]+x}" ]]; then echo "added $net${addr:+ $addr}"; continue; fi
    dcommon+=("$net")
    [[ -z "$addr" || "$addr" == "${oa[$net]}" ]] || echo "$net: $(_iface_addr "${oa[$net]}") -> $addr"
    [[ -z "$mac" || "$mac" == "${om[$net]}" ]] || echo "$net: ${om[$net]} -> $mac"
  done < <(iface_defs "$id")
  for net in "${oldo[@]}"; do
    if [[ -n "${dn[$net]:-}" ]]; then ocommon+=("$net")
    else echo "removed $net$([[ "${oa[$net]}" == - ]] || echo " ${oa[$net]}")"
    fi
  done
  [[ "${ocommon[*]:-}" == "${dcommon[*]:-}" ]] || echo "order: $(printf '%s\n' "${defo[@]}" | paste -sd, - | sed 's/,/, /g')"
}

# Bring a made machine's interfaces to its resource's, as disks: are at up (mach_disks_ensure):
# a network added gets a MAC and its reservation, one removed gives its reservation back, an
# address changed keeps the MAC and moves the reservation, and the order is the resource's,
# each MAC kept. Says what it changed, a line per interface; nothing when the record agrees. The
# guest is told nothing: it runs DHCP on every interface. Not for a running machine (its nics
# are qemu's command line) or a tart one (it has none of pmm's).
# Usage: ifaces_sync <name> <id>
ifaces_sync() {
  local name="$1" id="$2" old old_mac drift net _b mac addr was
  [[ "$(state_get "$name" .backend)" != tart ]] || return 0
  drift=$(ifaces_drift "$name" "$id")
  [[ -n "$drift" ]] || return 0
  old=$(mach_ifaces "$name") old_mac=$(state_get "$name" .mac)
  # an address another machine holds is refused before anything is given back
  while IFS='|' read -r net addr mac; do
    [[ -n "$net" && -n "$addr" ]] || continue
    was=$(awk -F'\t' -v n="$net" '$1 == n { print $4; exit }' <<< "$old")
    [[ "$addr" != "$was" ]] || continue
    ! grep -qx "$addr" <<< "$(net_addresses "$net")" ||
      anfs_die_next "pmm network show $net" "$name: $addr on $net is another machine's"
  done < <(iface_defs "$id")
  ifaces_release "$name"
  yq -i '.interfaces = []' "$(state_file "$name")"
  ifaces_record "$name" "$id" "$old" "$old_mac"
  # a line per interface changed: the record as it was against the record as it is
  local new
  new=$(mach_ifaces "$name")
  while IFS=$'\t' read -r net _b mac addr; do
    [[ -n "$net" ]] || continue
    was=$(awk -F'\t' -v n="$net" '$1 == n { print $3 "\t" $4; exit }' <<< "$old")
    if [[ -z "$was" ]]; then echo "$name: added $net $(_iface_addr "$addr") $mac"
    elif [[ "$was" != "$mac"$'\t'"$addr" ]]; then
      echo "$name: $net $(_iface_addr "${was#*$'\t'}") ${was%%$'\t'*} -> $(_iface_addr "$addr") $mac"
    fi
  done <<< "$new"
  while IFS=$'\t' read -r net _b mac addr; do
    [[ -n "$net" ]] || continue
    awk -F'\t' -v n="$net" '$1 == n { f = 1 } END { exit !f }' <<< "$new" ||
      echo "$name: removed $net $(_iface_addr "$addr") $mac"
  done <<< "$old"
  ! grep -q '^order: ' <<< "$drift" || echo "$name: interfaces in the resource's $(grep '^order: ' <<< "$drift")"
}

# Give a machine's networks the DNS their resources say (net_dns_apply): a network made since
# is so already, one whose dns: changed is defined again and restarted, unless a machine on it
# runs. One whose kind: changed is refused, naming `pmm network install -y` (net_kind_refuse): a
# change of kind is never made at an up. A host network is its config's; a project's own is the
# file's (an external one is its owner's to change); one `pmm network create` made has no
# definition to follow.
# Usage: ifaces_dns_sync <id>
ifaces_dns_sync() {
  local id="$1" key _a _m net f nid want
  [[ "$_PMM_NET_BACKEND" == libvirt ]] || return 0
  while IFS='|' read -r key _a _m; do
    [[ -n "$key" ]] || continue
    net=$(net_real "$id" "$key")
    net_installed "$net" || continue
    if mach_is_file "$id" && f=$(mach_yml "$id") && project_net_declared "$f" "$key" && ! project_net_external "$f" "$key"; then
      want=$(project_net_dns "$f" "$key") || continue
      net_kind_refuse "$net" "$(project_net_get "$f" "$key" .kind)" "$(project_net_get "$f" "$key" .subnet)" \
        "$(project_net_get "$f" "$key" .domain)" "$(project_net_get "$f" "$key" .interface)"
    elif nid=$(net_canon "$net"); then
      want=$(net_dns_want "$(net_get "$nid" .dns)" "$(net_get "$nid" "$PMM_NET_SERVERS_Q")" "$(net_get "$nid" .subnet)") || continue
      net_kind_refuse "$net" "$(net_get "$nid" .kind)" "$(net_get "$nid" .subnet)" "$(net_get "$nid" .domain)" "$(net_get "$nid" .interface)"
    else continue
    fi
    net_dns_apply "$net" "$want"
  done < <(mach_nets "$id")
}

# Fill QEMU_NICS with a machine's interfaces, in order, and set IFACE_SSH to the address ssh
# goes to (nothing when no interface has one pmm knows). Each network is started if it is not.
ifaces_argv() {
  local name="$1" net bridge mac addr
  QEMU_NICS=() IFACE_SSH=""
  while IFS=$'\t' read -r net bridge mac addr; do
    [[ -n "$net" ]] || continue
    net_require
    net_up "$net"
    qemu_nic_bridge "$bridge" "$mac"
    [[ -n "$IFACE_SSH" || "$addr" == - ]] || IFACE_SSH="$addr"
  done < <(mach_ifaces "$name")
}

# The address the guest has on the interface with <mac>, asked of its agent; nothing when the
# agent does not answer (a bridged interface, whose address is the LAN's to give)
ga_address() {
  local sock
  sock=$(mach_ga "$1")
  [[ -S "$sock" ]] && command -v socat >/dev/null 2>&1 || return 0
  # the agent answers a moment after it is asked, and only while the channel is held open; a
  # reply nobody waited for is still queued, so the last line is this one's
  { printf '{"execute":"guest-network-get-interfaces"}\n'; sleep 1; } | socat - "UNIX-CONNECT:$sock" 2>/dev/null | tail -n1 |
    MAC="$2" yq -p json -o yaml -r '.return[]? | select(."hardware-address" == strenv(MAC)) | ."ip-addresses"[]?
                            | select(."ip-address-type" == "ipv4") | ."ip-address"' 2>/dev/null | head -n1 || true
}

# A machine's interfaces for a person: network, mac, and the address it has or will have
# Usage: ifaces_show <name>   (one line per interface: network, address, mac, tab-separated)
ifaces_show() {
  local name="$1" net bridge mac addr
  while IFS=$'\t' read -r net bridge mac addr; do
    [[ -n "$net" ]] || continue
    if [[ "$addr" == - ]]; then
      addr=""
      ! mach_running "$name" || addr=$(ga_address "$name" "$mac")
      [[ -n "$addr" ]] || addr="(from the LAN)"
    fi
    printf '%s\t%s\t%s\n' "$net" "$addr" "$mac"
  done < <(mach_ifaces "$name")
}

# --- ssh by name --------------------------------------------------------------------------------

# Where a running machine's ssh is: the address and the port
mach_ssh_host() { cat "$(run_dir "$1")/host" 2>/dev/null || echo 127.0.0.1; }

# Rewrite $_PMM_SSH_CONFIG ($ANFS_PMM_STATE_HOME/ssh_config: STATE, never ~/.ssh): a Host entry per
# running machine, so `ssh <machine>` works wherever ~/.ssh/config includes config.d/*.conf
# (anfs/ssh), where anfs/pmm's 05-pmm.conf includes this file. ssh takes the first value it reads
# for a setting, so that fragment sorts ahead of a person's own (05-). Host keys are not
# recorded, as with pmm shell: a machine's key changes whenever it is recreated.
ssh_config_write() {
  local d name r
  [[ -n "$_PMM_SSH_CONFIG" ]] || return 0
  mkdir -p "$(dirname "$_PMM_SSH_CONFIG")" 2>/dev/null || return 0
  {
    echo "# pmm's running machines: rewritten by pmm up and down, not to be edited"
    # a project's machine is <name>.<project> (mach_flat): two projects may each have a mac
    while IFS= read -r name; do
      r=$(run_dir "$name")
      mach_running "$name" || continue
      [[ -f "$r/port" && -f "$r/user" && -f "$r/key" ]] || continue
      echo
      echo "Host $(mach_flat "$name")"
      if [[ "$(cat "$r/backend" 2>/dev/null)" == tart ]]; then echo "  HostName $(cat "$r/ip" 2>/dev/null)"
      else echo "  HostName $(mach_ssh_host "$name")"
      fi
      echo "  Port $(cat "$r/port")"
      # a blank machine has no login of pmm's: the entry still says where its ssh is forwarded
      if [[ -n "$(cat "$r/user")" ]]; then echo "  User $(cat "$r/user")"; fi
      if [[ -n "$(cat "$r/key")" ]]; then
        echo "  IdentityFile $(cat "$r/key")"
        echo "  IdentitiesOnly yes"
      fi
      echo "  StrictHostKeyChecking no"
      echo "  UserKnownHostsFile /dev/null"
      echo "  LogLevel ERROR"
    done < <(mach_run_names)
  } > "$_PMM_SSH_CONFIG.tmp" 2>/dev/null && mv "$_PMM_SSH_CONFIG.tmp" "$_PMM_SSH_CONFIG" || true
}
