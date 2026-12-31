#!/usr/bin/env bash
# pmm library: the plans -n (--dry-run) prints (core AGENTS.md, "Every change to the machine is
# shown and reversible"): what each command that changes the machine would do, each thing and
# why, nothing changed; without -y the same plan comes before the question. Everything here only
# reads: no qemu, no qemu-img create or convert, no virsh change, no tart create, clone or delete,
# no ssh into a guest, no fetch. pmm remove's own plan is _remove_plan (machine.sh). Sourced by
# ~/.local/bin/pmm; functions only.

# True under -n
plan_dry() { ${CLI_OPT[dry-run]:-false}; }

# A line of the plan's own; under --json a JSON line (log.sh's info), as an action's are
_plan_say() { if anfs_json_lines; then anfs_info "$1"; else printf '%s\n' "$1"; fi; }

# The plan's first line: -n's, or the one before a question
# Usage: plan_head <the command line, after pmm>
plan_head() {
  if plan_dry; then _plan_say "Plan for pmm $1; nothing is changed (-n):"
  else _plan_say "pmm $1 will:"; fi
}
plan_tail() { _plan_say "Nothing is changed (-n)"; }

# What the lines after it are of: a machine, an image, a network
plan_title() { _plan_say "$1"; }

# One thing that would change: its verb in a column, then what and why (pmm remove -n's shape);
# under --json a JSON line, {"item": <what and why>, "status": <verb>}
# Usage: plan_line <verb> <what and why>
plan_line() {
  if anfs_json_lines; then anfs_item "$2" "$1"; return 0; fi
  printf '  %-8s %s\n' "$1" "$2"
}

# The command line a plan is of: the command and its arguments
plan_cmd() { echo "$CLI_COMMAND${*:+ $*}"; }

# --- images -------------------------------------------------------------------------------------

# Where <image>'s <arch> build stands, read in the images' catalog: "built <key>", "stale <key>"
# (its resource changed since), "unbuilt", or "undefined"
# Usage: plan_build_state <image> <arch>
plan_build_state() {
  (
    load_images
    id=$(canon "$1" 2>/dev/null) || { echo undefined; exit 0; }
    name=$(img_bname "$id")
    if build_read "$name" "$2" 2>/dev/null; then echo "$(_build_state "$id" "$2") $B_KEY"; else echo unbuilt; fi
  ) 2>/dev/null || echo unbuilt
}

# The file of an ISO or cloud image reference in the store, there or not; nothing when the catalog
# cannot say offline
_plan_store_file() {
  _ANFS_ISO_OFFLINE=true anfs_iso_file --offline --arch "$2" "$1" 2>/dev/null || true
}

# What `pmm image build <id>` does for <arch>, as build_one decides it: each parent first, then
# this one: up to date, taken as it is, or built (from what, its steps, finalize). Images' catalog.
# Usage: plan_build <id> <arch> <force: true|false>
plan_build() {
  local id="$1" arch="$2" force="$3" name parent key rc=0 why src ref f s on
  name=$(img_bname "$id")
  parent=$(img_parent "$id") || parent=""
  if ! $force && build_imported_current "$id" "$arch"; then
    plan_line keep "$id ($arch): up to date ($(meta_get "$name" "$arch" .cache_key), imported)"
    return 0
  fi
  [[ -z "$parent" ]] || plan_build "$parent" "$arch" false
  key=$(build_key "$id" "$arch" 2>/dev/null) || rc=$?
  case $rc in
    0|1) ;;   # 1: its parent is built first, by this plan: the key is known then
    *) anfs_die_next "pmm image validate $id" "$id: no build key" ;;
  esac
  if [[ -n "$key" ]] && ! $force && build_present "$name" "$arch" "$key" "$(img_backend "$id")"; then
    if [[ "$(meta_get "$name" "$arch" .cache_key)" != "$key" || "$(meta_get "$name" "$arch" .id)" != "$id" ]]; then
      plan_line record "$id ($arch): its build $key is there; recorded as $id's current build, not built again"
    else
      plan_line keep "$id ($arch): up to date ($key)"
    fi
    return 0
  fi
  if [[ -n "$key" && "$(img_backend "$id")" == qemu && -f "$(meta_dir "$name" "$arch")/$key.qcow2" ]]; then
    on=$( { holders_of "$(img_name "$id")" "$arch" "$key"; dependents_of_disk "$(meta_dir "$name" "$arch")/$key.qcow2"; } | paste -sd' ' -)
    [[ -z "$on" ]] || die "$id ($arch): $on built on, or running from, its build $key; remove them first (-f replaces the disk)"
  fi
  if $force; then why="-f builds it again"
  elif [[ -z "$key" ]]; then why="its parent is built first"
  elif [[ -n "$(meta_get "$name" "$arch" .cache_key)" ]]; then why="its resource changed since its build (stale)"
  else why="no build yet"
  fi
  if [[ "$(img_backend "$id")" == tart ]]; then
    src="tart: a clone of $(img_get "$(img_root "$id")" .base "its parent's build")"
  elif [[ -n "$parent" ]]; then
    src="an overlay on $parent's build"
  elif img_cloud "$id"; then
    ref=$(img_cloud_id "$id" "$arch")
    src="from the cloud image $ref"
    f=$(_plan_store_file "$ref" "$arch")
    [[ -n "$f" && -f "$f" ]] || plan_line fetch "the cloud image $ref into the ISO store${f:+ ($(tilde "$f"))}: it is not there"
  else
    ref=$(img_iso_id "$id" "$arch")
    src="installed from the ISO $ref"
    [[ -z "$(img_installer "$id")" ]] || src+=" by its installer: $(img_installer "$id")"
    f=$(_plan_store_file "$ref" "$arch")
    [[ -n "$f" && -f "$f" ]] || plan_line fetch "the ISO $ref into the ISO store${f:+ ($(tilde "$f"))}: it is not there"
  fi
  plan_line build "$id ($arch)${key:+ as $key}: $why; $src, in $(tilde "$(meta_dir "$name" "$arch")")"
  while IFS= read -r s; do
    [[ -n "$s" ]] && plan_line run "provision/$(basename "$s") in the build's guest"
  done < <(img_steps "$id")
  [[ -n "$(img_installer "$id")" ]] || plan_line run "pmm's finalize step, then shut it down; the build is registered (meta.yml)"
  return 0
}

# --- machines -----------------------------------------------------------------------------------

# What project_adopt would record; sets PLAN_ADOPTED when the machine is made under its old name
# Usage: _plan_adopt <name> <id>
_plan_adopt() {
  local name="$1" id="$2" f old
  PLAN_ADOPTED=false
  mach_is_file "$id" && [[ "$name" == "$PMM_PROJECT/"* ]] || return 0
  if mach_exists "$name"; then
    f=$(state_get "$name" .file)
    [[ -z "$f" || "$f" == "$PMM_PROJECT_FILE" || ! -f "$f" ]] || ! project_has "${name#*/}" "$f" ||
      die "$name was made from $(tilde "$f"), another project of the name $PMM_PROJECT: give one of them a name: (pmm help projects)"
    [[ -z "$f" || "$f" == "$PMM_PROJECT_FILE" ]] ||
      plan_line record "$name is $(tilde "$PMM_PROJECT_FILE")'s from now (it was made from $(tilde "$f"))"
    return 0
  fi
  old="$(project_id_old "$_PMM_PROJECT_DIR")/${name#*/}"
  [[ "$old" != "$name" ]] && mach_exists "$old" || return 0
  [[ "$(state_get "$old" .file)" == "$PMM_PROJECT_FILE" ]] || return 0
  mach_running "$old" && anfs_die_next "pmm down $old" "$old is $name under the project's old name: stop it, and pmm up adopts it"
  plan_line rename "$old to $name: made under the project's old name, adopted (its disk, snapshots, record)"
  PLAN_ADOPTED=true
}

# What machine_create makes for <name> from its settings <id>: the image's build first when it is
# not current, its disk on it (or tart's clone, or a blank disk), its networks and their
# reservations, its record. A machine made again (reset) gives back what it reserved first.
# Usage: plan_create <name> <id>
plan_create() {
  local name="$1" id="$2" image arch state key disk net addr backend="" kind nid n size fmt
  image=$(mach_get "$id" .image)
  arch=$(arch_norm "$(mach_get "$id" .arch "$(host_arch)")")
  disk=$(mach_setting "$id" disk)
  while IFS=$'\t' read -r net _ _ addr; do
    [[ -n "$net" && "$addr" != - ]] || continue
    net_installed "$net" || continue
    plan_line release "$addr on $net (its reservation; reserved anew below)"
  done < <(mach_ifaces "$name")
  if [[ -z "$image" ]]; then
    plan_line make "$name: a blank machine, an empty ${disk:-$PMM_BLANK_DISK} disk in $(tilde "$(mdir "$name")")"
  else
    state=$(plan_build_state "$image" "$arch")
    key="${state#* }"
    case "$state" in
      built\ *) ;;
      undefined) die "$name's image $image is not defined (pmm image list)" ;;
      *) plan_line build "$image ($arch): ${state%% *}, so built first (pmm image build -n $image says how)" ; key="" ;;
    esac
    backend=$(_def_backend "$id")
    local on="build $key"
    [[ -n "$key" ]] || on="new build"
    if [[ "$backend" == tart ]]; then
      plan_line clone "tart VM $(tart_vm "$name") of $image's $on${disk:+, its disk $disk}"
    else
      plan_line make "$name: a disk over $image's $on ($arch)${disk:+, grown to $disk}, in $(tilde "$(mdir "$name")")"
    fi
  fi
  if [[ "${backend:-qemu}" != tart ]]; then
    while IFS='|' read -r net addr _; do
      [[ -n "$net" ]] || continue
      if ! net_installed "$net"; then
        if net_canon "$net" >/dev/null; then plan_line make "network $net, from $(tilde "$_PMM_NETWORKS_FILE")"
        else plan_line make "network $net, the project's own"
        fi
      fi
      kind=""
      if net_installed "$net"; then kind=$(net_state_get "$net" .kind)
      elif nid=$(net_canon "$net"); then kind=$(net_get "$nid" .kind)
      fi
      if [[ "$kind" == bridged ]]; then
        plan_line attach "$name to $net (bridged: its address is the LAN's)"
      else
        plan_line reserve "${addr:-a free address} on $net for $name"
      fi
    done < <(iface_defs "$id")
    while IFS=$'\t' read -r n size fmt; do
      [[ -n "$n" && ! -f "$(disk_file "$name" "$n" "$fmt")" ]] || continue
      plan_line make "$name's disk $n ($size, $fmt)"
    done < <(mach_disks "$id")
  fi
  plan_line record "$name's settings and build in $(tilde "$(state_file "$name")")"
}

# The steps `pmm apply` (or a first up) runs in <name>, and the log it writes
# Usage: plan_provision <name> <id> [when]
plan_provision() {
  local name="$1" id="$2" when="${3:-}" prov path
  while IFS=$'\t' read -r prov path _; do
    [[ -n "$prov" ]] && plan_line run "$prov: $path in $name over ssh${when:+ ($when)}"
  done < <(mach_steps "$id")
  plan_line write "$(tilde "$(mach_log_dir "$name")/provision.log"), and the time in its record"
}

# What `pmm up` does to the machine <spec> (cmd_up's decisions), or install's create with
# <start> false
# Usage: plan_up <spec> <start: true|false>
plan_up() {
  local spec="$1" start="$2" name id gui backend
  mach_find "$spec"
  name="$M_NAME" id="$M_ID"
  plan_title "Up $name"
  _plan_adopt "$name" "$id"
  if mach_running "$name"; then
    plan_line keep "$name: running ($(mach_address "$name"))"
    ! ${CLI_OPT[provision]:-false} || [[ -z "$id" || -z "$(mach_steps "$id")" ]] || plan_provision "$name" "$id" "--provision"
    return 0
  fi
  [[ -n "$id" ]] || die "$M_NAME's resource is gone: there is nothing to read its settings from"
  validate_quiet "$id" || anfs_die_next "pmm validate $name" "$id does not validate"
  if ! mach_exists "$name" && ! $PLAN_ADOPTED; then
    plan_create "$name" "$id"
  elif ! $PLAN_ADOPTED && [[ "$(state_get "$name" .backend)" != tart ]]; then
    local line
    while IFS= read -r line; do
      [[ -n "$line" ]] && plan_line change "$name's interfaces: $line (its networks: changed since it was made)"
    done < <(ifaces_drift "$name" "$id")
  fi
  $start || return 0
  backend=$(state_get "$name" .backend)
  [[ -n "$backend" ]] || backend=$(_def_backend "$id")
  gui=""
  ! ${CLI_OPT[gui]:-false} || gui=gui
  ! ${CLI_OPT[vnc]:-false} || gui=vnc
  [[ -n "$gui" ]] || gui=$(mach_get "$id" .gui none)
  case "$gui" in none) gui="no screen" ;; gui) gui="a screen" ;; *) gui="a screen: $gui" ;; esac
  ${CLI_OPT[console]:-false} && gui="on the console"
  plan_line start "$name on ${backend:-qemu}, $gui; then waits for its ssh"
  [[ -z "${CLI_OPT[media]:-}" ]] || plan_line boot "$name from $(paste -sd' ' - <<< "${CLI_OPT[media]}") first (--media, this run)"
  if [[ -n "$(mach_steps "$id")" ]] && { ${CLI_OPT[provision]:-false} || [[ -z "$(state_get "$name" .provisioned)" ]]; }; then
    plan_provision "$name" "$id" "$(${CLI_OPT[provision]:-false} && echo --provision || echo "its first up")"
  fi
  plan_line write "$(tilde "$_PMM_SSH_CONFIG") (the running machines' Host entries)"
}

# What `pmm down` does to the machine <spec>
plan_down() {
  local r
  mach_find "$1"
  if mach_running "$M_NAME"; then
    r=$(run_dir "$M_NAME")
    if [[ "$(cat "$r/backend" 2>/dev/null)" == tart ]]; then
      plan_line stop "$M_NAME (running, pid $(cat "$r/pid")): shut down from inside, then tart stop"
    else
      plan_line stop "$M_NAME (running, pid $(cat "$r/pid")): guest poweroff, then QMP, then kill"
    fi
    plan_line delete "$(tilde "$r") (its run state), and its Host entry in $(tilde "$_PMM_SSH_CONFIG")"
  else
    plan_line keep "$M_NAME: not running"
  fi
  [[ "$(state_get "$M_NAME" .rm)" != true ]] ||
    plan_line delete "$M_NAME (it was run with --rm): its disk, snapshots, run and log directories"
}

# What a snapshot of <name> named <snap> takes, alone (<together>: false) or with the project's
# others, stopped together when one cannot be paused
# Usage: plan_snapshot <name> <snap> <live: true|false>
plan_snapshot() {
  local name="$1" snap="$2" live="$3"
  [[ ! -d "$(snap_dir "$name")/$snap" ]] || plan_line replace "snapshot $snap of $name: it has one of that name"
  if [[ "$(state_get "$name" .backend)" == tart ]]; then
    ! mach_running "$name" || plan_line stop "$name for it, and start it again after (a tart machine always is)"
    plan_line clone "tart VM $(tart_vm "$name")-snap-$snap of $(tart_vm "$name")"
    return 0
  fi
  if mach_running "$name"; then
    if $live; then plan_line pause "$name a moment: its disk is saved as a power cut leaves it, not restarted"
    else plan_line stop "$name for it, and start it again after"
    fi
  fi
  plan_line save "$name's disk as snapshot $snap: frozen as a layer, the machine goes on over a new overlay ($(tilde "$(snap_dir "$name")/$snap"))"
}

# --- networks -----------------------------------------------------------------------------------

# What net_make does for a network not installed yet
# Usage: plan_net_make <name> <kind> <subnet> <domain> <interface> [dns]
plan_net_make() {
  local name="$1" kind="$2" subnet="$3" domain="$4" iface="$5" dns="${6:-}" bridge
  net_require
  bridge=$(net_bridge "$kind" "$name" "$iface")
  if [[ "$kind" == bridged ]]; then
    bridge_exists "$bridge" || die "$name: the host has no bridge '$bridge' (a bridged network uses one that is there; pmm does not make it)"
    plan_line use "the host's bridge $bridge (bridged: pmm makes none)"
  else
    plan_line define "libvirt network $(net_lv "$name") ($kind, $subnet${domain:+, names under $domain}${dns:+, DNS $(net_dns_text "$dns")})"
    plan_line start "it, and set it to start with the host"
  fi
  grep -qx "allow $bridge" "$_PMM_BRIDGE_CONF" 2>/dev/null ||
    plan_line allow "$bridge in $(tilde "$_PMM_BRIDGE_CONF") (qemu's bridge helper)"
  plan_line record "$(tilde "$(net_state_file "$name")")"
}

# The plan's rows for net_kind_apply: what stops, the definition, the restart, what starts again
# Usage: plan_net_kind <name> <kind> <want>
plan_net_kind() {
  local name="$1" kind="$2" want="$3" m dns=""
  local -a on=()
  while IFS= read -r m; do [[ -z "$m" ]] || on+=("$m"); done < <(net_on "$name")
  for m in "${on[@]}"; do plan_line stop "$m: it runs on $name, whose bridge is made again"; done
  [[ "$(net_dns_have "$name")" == "$want" ]] ||
    dns=", DNS $(net_dns_text "$(net_dns_have "$name")") -> $(net_dns_text "$want")"
  plan_line define "$name again: kind $(net_state_get "$name" .kind) -> $kind$dns (its uuid, bridge MAC and reservations kept)"
  [[ "$(net_status "$name")" != active ]] || plan_line restart "$name: its bridge is made again (its DHCP is down a moment)"
  for m in "${on[@]}"; do plan_line start "$m again"; done
}
