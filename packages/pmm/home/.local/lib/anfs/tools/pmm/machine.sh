#!/usr/bin/env bash
# pmm library: a machine's life — run, up, shell, exec, down, ps, show, remove.
# Sourced by ~/.local/bin/pmm; functions only.
#
# A qemu machine's disk is a qcow2 overlay on the build it was created from
# (its directory, mdir: $_PMM_ORGS_DIR/<org>/machines/<name>/), so the build is never booted read-write and any number of
# machines share it. That keeps the build: `pmm image prune` and `image remove` read every
# machine's record for the build it is on (holders_of, registry.sh). A tart machine is a clone of
# the build in tart's own store, pmm-<name>. Runtime state is in $ANFS_PMM_STATE_HOME/run/<name>/
# (pid, port, arch, backend, user, key); the QMP socket is in a short /tmp dir.

mach_sock() { echo "$(sock_dir)/$(mach_flat "$1").qmp"; }
mach_ga()   { echo "$(sock_dir)/$(mach_flat "$1").ga"; }

# True when <name> is running; a stale record is pruned (mach_pid_own)
mach_running() {
  local r
  r=$(run_dir "$1")
  [[ -f "$r/pid" ]] || return 1
  mach_pid_own "$1" && return 0
  name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$1"
  return 1
}

# True when the pid in <name>'s record is that machine's own process, and so may be signalled
# (anfs-epnzw): written since this host booted (an older one is another boot's number, which any
# process may have now), alive, and its command the hypervisor naming the machine: qemu
# (qemu-system-*) with the machine's QMP socket, or tart (the process that runs the machine on
# Apple's Virtualization framework) with the machine's VM. Anything else is a stale record.
mach_pid_own() {
  local name="$1" r pid booted written args cmd
  r=$(run_dir "$name")
  pid=$(cat "$r/pid" 2>/dev/null) || return 1
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
  booted=$(host_boot_time) written=$(file_mtime "$r/pid")
  if [[ -n "$booted" && -n "$written" ]] && (( written < booted )); then
    anfs_debug "$name: its pid file is older than this boot: stale"
    return 1
  fi
  pid_alive "$pid" || return 1
  args=$(pid_args "$pid")
  cmd="${args%% *}" cmd="${cmd##*/}"
  if [[ "$(cat "$r/backend" 2>/dev/null)" == tart ]]; then
    [[ "$cmd" == tart && " $args " == *" $(tart_vm "$name") "* ]] && return 0
  else
    [[ "$cmd" == qemu-system-* && "$args" == *"unix:$(mach_sock "$name"),"* ]] && return 0
  fi
  anfs_debug "$name: pid $pid is not its machine (${args:-no command}): stale"
  return 1
}

# running | stopped | defined (not made yet)
mach_state() {
  if mach_running "$1"; then echo running
  elif mach_exists "$1"; then echo stopped
  else echo defined
  fi
}

# Where a running machine's ssh is: 127.0.0.1:<port> (qemu, no network), or its address (qemu on
# a network, tart)
mach_address() {
  local r
  r=$(run_dir "$1")
  mach_running "$1" || return 0
  if [[ "$(cat "$r/backend" 2>/dev/null)" == tart ]]; then cat "$r/ip" 2>/dev/null || true
  elif [[ -f "$r/host" ]]; then cat "$r/host"
  else echo "127.0.0.1:$(cat "$r/port" 2>/dev/null)"
  fi
}

# Stop <name>: guest poweroff over ssh, then QMP, then kill (qemu); from inside, then tart (tart),
# each waited for as long as its down: says (mach_down_limits). <id>, where its settings are, is
# found from the name when not given. Usage: mach_stop <name> [id]
mach_stop() {
  local name="$1" id="${2:-}" r ip PMM_DOWN_TIMEOUT PMM_DOWN_ACPI_TIMEOUT
  r=$(run_dir "$name")
  [[ -d "$r" ]] || return 0
  [[ -n "$id" ]] || id=$(mach_find "$name" >/dev/null 2>&1; echo "$M_ID")
  mach_down_limits "$id" "$(cat "$r/backend" 2>/dev/null)"
  # a record whose pid is not the machine's (mach_pid_own) is gone: nothing is signalled
  if ! mach_running "$name"; then
    :
  elif [[ "$(cat "$r/backend" 2>/dev/null)" == tart ]]; then
    BOOT_USER=$(state_get "$name" .boot.user) BOOT_PW=$(state_get "$name" .boot.password)
    ip=$(tart ip "$(tart_vm "$name")" --wait 10 2>/dev/null || cat "$r/ip")
    _tart_shutdown "$(tart_vm "$name")" "$(cat "$r/pid")" "$(cat "$r/key")" "$ip"
  else
    if [[ -n "$(cat "$r/key" 2>/dev/null)" ]]; then
      _PMM_SSH_HOST=$(mach_ssh_host "$name") qemu_stop "$(cat "$r/pid")" "$(mach_sock "$name")" ssh_poweroff "$(cat "$r/key")" "$(cat "$r/port")" "$(cat "$r/user")"
    else
      # no login of pmm's (a blank machine, an installer image's): ACPI at once, not after ssh's wait
      qemu_stop "$(cat "$r/pid")" "$(mach_sock "$name")"
    fi
  fi
  name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$name"
  rm -f "$(mach_sock "$name")" "$(mach_ga "$name")" "$(qemu_serial_sock "$(mach_sock "$name")")"
  ssh_config_write
  # a snapshot taken running left its disks under live/: theirs again now qemu is gone
  disk_settle "$name"
}

# --- create -------------------------------------------------------------------------------------

# Apple allows _PMM_MACOS_LIMIT (2) macOS guests running at once, whoever started them. Refuse
# before anything is cloned or booted, naming what is up.
# Which are up needs tart's full listing, which fails while a guest has its disk open (_tart_names):
# then pmm cannot count them, says so, and goes on (tart run itself refuses one too many).
macos_limit() {
  local name="$1" vm list err msg
  local -a up=()
  err=$(mktemp)
  if ! list=$(tart list --source local --format json 2>"$err"); then
    msg=$(grep -m1 . "$err" || true)
    rm -f "$err"
    warn "could not count the macOS guests that are up (tart list failed${msg:+: $msg}); going on: Apple allows $_PMM_MACOS_LIMIT at once"
    return 0
  fi
  rm -f "$err"
  while IFS= read -r vm; do
    [[ -n "$vm" && "$vm" != "$(tart_vm "$name")" ]] || continue
    [[ "$(tart get "$vm" --format json 2>/dev/null | yq -p json -o yaml -r '.OS // "darwin"' 2>/dev/null || echo darwin)" == darwin ]] || continue
    up+=("${vm#pmm-}")
  done < <(yq -p json -o yaml -r '.[] | select(.Source == "local" and .Running == true) | .Name' <<< "$list" 2>/dev/null)
  (( ${#up[@]} < _PMM_MACOS_LIMIT )) ||
    die "macOS runs $_PMM_MACOS_LIMIT macOS guests at once and ${#up[@]} are up (${up[*]}); pmm down one first"
}

# What the image asks of its machines (image.yml machine.min), against this resource's settings
# Usage: min_problems <id>   (prints one line per setting that is below the minimum)
min_problems() {
  local id="$1" image k want have
  image=$(mach_get "$id" .image)
  for k in cpus memory disk; do
    want=$(image_machine_get "$image" ".min.$k")
    have=$(mach_setting "$id" "$k")
    [[ -n "$want" && -n "$have" ]] || continue
    if [[ "$k" == cpus ]]; then (( have >= want )) || echo "cpus $have is below $image's minimum of $want"
    else (( $(size_mb "$have") >= $(size_mb "$want") )) || echo "$k $have is below $image's minimum of $want"
    fi
  done
}

# What a machine run from an image keeps when its record is written again: its settings, which
# are nowhere else, and whether it goes at its shutdown
# Usage: _state_keep <name> <yaml>
_state_keep() {
  [[ -z "$2" ]] || KEEP="$2" yq -i '. * (strenv(KEEP) | from_yaml)' "$(state_file "$1")"
}

# A project's machine's record says which file it came from, so it can be found, and known for
# an orphan, from anywhere (project.sh)
# Usage: _state_origin <name> <id>
_state_origin() {
  mach_is_file "$2" || return 0
  F="$(mach_yml "$2")" P="${1%%/*}" yq -i '.file = strenv(F) | .project = strenv(P)' "$(state_file "$1")"
}

# Refuse a machine that asks for nested virtualization on a host that cannot give it, saying why
# and what would (nested_check, qemu.sh)
# Usage: mach_nested_ok <name> <id> <arch>
mach_nested_ok() {
  local why
  mach_nested "$2" || return 0
  why=$(nested_check "$3") && return 0
  die "$1 asks for nested virtualization (nested: true), and $why"
}

# A tart machine has neither extra disks nor nested virtualization here: both are qemu's
# Usage: tart_lab_refuse <name> <id>
tart_lab_refuse() {
  [[ -z "$(mach_disks "$2")" ]] || die "$1 is a tart machine: disks: is qemu's"
  ! mach_nested "$2" || die "$1 is a tart machine: nested: is qemu's"
}

# Make <name> from its settings <id>: its disk on the image's current build, and its record.
# The image is built first unless its build is current (image build is a no-op then).
machine_create() {
  local name="$1" id="$2" image arch disk cpus mem user d old old_mac keep=""
  ! mach_is_run "$id" || keep=$(yq 'pick(["settings", "rm"])' "$(mach_yml "$id")")
  user=$(mach_get "$id" .user)
  image=$(mach_get "$id" .image)
  arch=$(arch_norm "$(mach_get "$id" .arch "$(host_arch)")")
  d=$(mdir "$name")
  disk=$(mach_setting "$id" disk) cpus=$(mach_setting "$id" cpus) mem=$(mach_setting "$id" memory)
  # a machine made again (reset) keeps its MACs; what it reserved is given back and reserved anew
  old=$(mach_ifaces "$name") old_mac=$(state_get "$name" .mac)
  if [[ -z "$image" ]]; then
    # a blank machine: an empty disk for what its media install (media.sh)
    mach_nested_ok "$name" "$id" "$arch"
    ifaces_release "$name"
    mach_dir_clear "$d"
    disk_create "$d/disk.qcow2" "${disk:-$PMM_BLANK_DISK}"
    efivars_new "$arch" "$d/efivars.fd"
    state_write "$(state_file "$name")" "" "$arch" qemu "" "" "$user" ""
    _state_keep "$name" "$keep"
    _state_origin "$name" "$id"
    ifaces_record "$name" "$id" "$old" "$old_mac"
    mach_disks_ensure "$name" "$id"
    return 0
  fi
  qemu_accel_warn "$arch"
  # not in an || list: errexit must stay on inside the build
  image_ensure_built "$image" "$arch" >&2
  [[ $? -eq 0 ]] || anfs_die_next "pmm image build $image" "$image did not build"
  image_build "$image" "$arch" || anfs_die_next "pmm image build $image" "$image has no $arch build"
  if [[ "$B_BACKEND" == tart ]]; then tart_lab_refuse "$name" "$id"; else mach_nested_ok "$name" "$id" "$arch"; fi
  ifaces_release "$name"
  if [[ "$B_BACKEND" == tart ]]; then
    anfs_require tart "ppm install anfs/pmm"
    tart delete "$(tart_vm "$name")" >/dev/null 2>&1 || true
    tart clone "$B_DISK" "$(tart_vm "$name")" || die "tart clone $B_DISK failed"
    [[ -z "$cpus$mem$disk" ]] ||
      tart set "$(tart_vm "$name")" ${cpus:+--cpu "$cpus"} ${mem:+--memory "$(size_mb "$mem")"} ${disk:+--disk-size "${disk%G}"}
  else
    mach_dir_clear "$d"
    disk_overlay "$d/disk.qcow2" "$B_DISK"
    [[ "$arch" == arm64 ]] && { cp "${B_DISK%.qcow2}-efivars.fd" "$d/efivars.fd"; chmod u+w "$d/efivars.fd"; }
    [[ -z "$disk" ]] || qemu-img resize -q "$d/disk.qcow2" "$disk" || die "could not grow $name's disk to $disk"
  fi
  # its own copy of its image's key (the image's stays beside its builds, in the cache: anfs-384f5),
  # so the machine logs in with what is in it whatever becomes of the builds
  local mkey="$B_SSHKEY"
  if [[ -n "$B_SSHKEY" && -f "$B_SSHKEY" ]]; then
    mkdir -p "$d/ssh" && chmod 700 "$d/ssh" && cp "$B_SSHKEY" "$d/ssh/id_ed25519" && chmod 600 "$d/ssh/id_ed25519" ||
      die "could not copy $name's key into $(tilde "$d/ssh")"
    [[ ! -f "$B_SSHKEY.pub" ]] || cp "$B_SSHKEY.pub" "$d/ssh/id_ed25519.pub"
    mkey="$d/ssh/id_ed25519"
  fi
  state_write "$(state_file "$name")" "$B_SOURCE/$B_NAME" "$arch" "$B_BACKEND" "$B_KEY" "$B_DISK" "$B_USER" "$mkey" "$B_BOOT_USER" "$B_BOOT_PW"
  _state_keep "$name" "$keep"
  _state_origin "$name" "$id"
  [[ "$B_BACKEND" == tart ]] || ifaces_record "$name" "$id" "$old" "$old_mac"
  # its extra disks, after the record: a run machine's settings are in it (disks:)
  [[ "$B_BACKEND" == tart ]] || mach_disks_ensure "$name" "$id"
  # a cloud image's machine: its first boot's seed (cloudinit.sh), for the user pmm logs in as; a
  # tart one's user_data, applied over ssh at its first up
  if [[ "$B_BACKEND" == tart ]]; then tart_seed_make "$name" "$id"
  else mach_seed_make "$name" "$id" "${user:-$B_USER}"
  fi
}

# Make <name> from its settings <id> without starting it, and say so. What `pmm install` does
# with ANFS_PMM_INSTALL=create, and the first half of `pmm run`.
machine_make() {
  local name="$1" id="$2"
  validate_quiet "$id" || anfs_die_next "pmm validate $name" "$name does not validate"
  machine_create "$name" "$id"
  if [[ -z "$(state_get "$name" .image)" ]]; then
    echo "Created $name, blank ($(mach_setting "$id" disk | grep . || echo "$PMM_BLANK_DISK") disk); pmm up --gui $name"
  else
    echo "Created $name from $(state_get "$name" .image) ($(state_get "$name" .key)); pmm up $name"
  fi
}

# --- run ----------------------------------------------------------------------------------------

# `pmm run [image] [--name N] [--rm] [--no-start] [settings...]`: a machine from an image, started.
# No resource is written: the settings given here go into the machine's record, and live as
# long as its disk. Without --name it is the image's name, then <image>-2, <image>-3: a second
# run is a second machine. With --media and no image, a blank machine.
cmd_run() {
  local image="${1:-}" name="${CLI_OPT[name]:-}" start=true rm=${CLI_OPT[rm]:-false} id n k
  local -a args=()
  ! ${CLI_OPT[no-start]:-false} || start=false
  [[ -n "$image${CLI_OPT[media]:-}" ]] || cli_usage_err "an image (pmm image list), or --media for a blank machine"
  $start || ! $rm || cli_usage_err "--rm removes a machine when it is shut down: not with --no-start"
  if [[ -z "$name" ]]; then
    [[ -n "$image" ]] || cli_usage_err "--name is required for a blank machine"
    name="${image#*/}" n=1
    while canon "$name" >/dev/null || mach_owner "$name" >/dev/null || mach_exists "$name"; do
      n=$((n + 1))
      name="${image#*/}-$n"
    done
  fi
  mach_name_ok "$name" || die "machine names are $PMM_NAME_RULE"
  ! id=$(canon "$name") || anfs_fail 73 "$name is defined ($id): pmm up $name"
  ! id=$(mach_owner "$name") || anfs_fail 73 "$name is $id's machine: pmm up $name"
  ! mach_exists "$name" || anfs_fail_next 73 "pmm show $name" "$name already exists"

  args=(image "$image" size "${CLI_OPT[size]:-}" cpus "${CLI_OPT[cpus]:-}" memory "${CLI_OPT[memory]:-}"
        disk "${CLI_OPT[disk]:-}" user "${CLI_OPT[user]:-}" arch "${CLI_OPT[arch]:-}")
  while IFS= read -r k; do [[ -z "$k" ]] || args+=("volumes[]" "$(vol_arg "$k")"); done <<< "${CLI_OPT[volume]:-}"
  while IFS= read -r k; do [[ -z "$k" ]] || args+=("ports[]" "$k"); done <<< "${CLI_OPT[publish]:-}"
  while IFS= read -r k; do [[ -z "$k" ]] || args+=("media[]" "$k"); done <<< "${CLI_OPT[media]:-}"
  # the settings wait in a draft until the machine has a record to hold them (mach_yml); -n's
  # is outside pmm's directories, and goes with the plan
  id="$PMM_RUN_SOURCE/$name"
  local plan_tmp=""
  if plan_dry; then
    plan_tmp=$(mktemp -d "${TMPDIR:-/tmp}/pmm-plan.XXXXXX")
    MACH_DRAFT="$plan_tmp/$name.yml"
  else
    MACH_DRAFT="$ANFS_PMM_STATE_HOME/draft/$name.yml"
  fi
  settings_write "$MACH_DRAFT" "${args[@]}"
  yq -i '{"settings": .}' "$MACH_DRAFT"
  ! $rm || yq -i '.rm = true' "$MACH_DRAFT"
  if ! validate_quiet "$id"; then
    _draft_drop
    [[ -z "$plan_tmp" ]] || rm -rf "$plan_tmp"
    die "$name was not made: its settings do not validate"
  fi
  if [[ -n "$plan_tmp" ]]; then
    plan_head "$(plan_cmd "$@")"
    plan_title "Run $name"
    plan_create "$name" "$id"
    if $start; then
      plan_line start "$name on $(_def_backend "$id" | grep . || echo qemu), then waits for its ssh"
    fi
    ! $rm || plan_line note "$name is removed when it is shut down (--rm)"
    rm -rf "$plan_tmp"
    MACH_DRAFT=""
    plan_tail
    return 0
  fi
  # In a subshell, so that the draft goes whatever stops the making (an image that does not
  # build dies in there). Not in an || list: errexit must stay on inside it.
  set +e
  (
    set -e
    # the limit is checked before anything is cloned
    ! $start || [[ "$(_def_backend "$id")" != tart ]] || macos_limit "$name"
    machine_make "$name" "$id"
  )
  n=$?
  set -e
  _draft_drop
  [[ $n -eq 0 ]] || exit "$n"
  if $start; then
    local -a up=()
    ! ${CLI_OPT[gui]:-false} || up+=(--gui)
    ! ${CLI_OPT[vnc]:-false} || up+=(--vnc)
    cli_run up "${up[@]}" "$name"
  fi
  anfs_result name "$name" image "$(state_get "$name" .image)" key "$(state_get "$name" .key)"
}

# The draft is gone once the machine has its record, or was not made; so is its directory, which
# is nothing a run should leave behind
_draft_drop() {
  rm -f "$MACH_DRAFT"
  rmdir "$ANFS_PMM_STATE_HOME/draft" 2>/dev/null || true
  MACH_DRAFT=""
}

# A machine `run --rm` made goes when it is shut down
mach_gone_if_rm() {
  [[ "$(state_get "$1" .rm)" == true ]] || return 0
  mach_delete "$1"
  echo "Removed $1 (it was run with --rm)"
}

# --- up -----------------------------------------------------------------------------------------

# `pmm up [--console] [--gui|--vnc] [--provision] [--media M] [--volume V]... [-p H:G]... [machine...]`:
# start machines that are defined, or that an earlier `run` made. A defined one is made first.
# In a project, none named is every machine of its file; a machine's depends_on: start before it
# (Compose's). A machine with provision: steps has them run after its first up (recorded in its
# state.yml); --provision runs them again.
cmd_up() {
  local console=${CLI_OPT[console]:-false} spec gui flag="" v
  local -a specs=("$@") ports=()
  VOL_EXTRA=()
  # what _up_qemu reads for this run: the media to boot first, and the screen to show
  UP_MEDIA=() _UP_GUI=""
  ! ${CLI_OPT[gui]:-false} || flag=gui
  ! ${CLI_OPT[vnc]:-false} || { [[ -z "$flag" ]] || cli_usage_err "--gui or --vnc, not both"; flag=vnc; }
  [[ -z "${CLI_OPT[media]:-}" ]] || mapfile -t UP_MEDIA <<< "${CLI_OPT[media]}"
  [[ -z "$flag" ]] || ! $console || cli_usage_err "--console or --$flag, not both"
  while IFS= read -r v; do [[ -z "$v" ]] || VOL_EXTRA+=("$(vol_arg "$v")"); done <<< "${CLI_OPT[volume]:-}"
  [[ -z "${CLI_OPT[publish]:-}" ]] || mapfile -t ports <<< "${CLI_OPT[publish]}"
  if [[ ${#specs[@]} -eq 0 ]]; then
    project_specs "a machine (pmm list); pmm run <image> makes one from an image"
    specs=("${PROJECT_SPECS[@]}")
  fi
  # a project's machines after what they depend on (depends_on:, the file's own)
  if [[ -n "$PMM_PROJECT" ]]; then project_order "${specs[@]}"; specs=("${PROJECT_ORDER[@]}"); fi
  ! $console || [[ ${#specs[@]} -eq 1 ]] || cli_usage_err "--console takes one machine"
  [[ ${#UP_MEDIA[@]} -eq 0 ]] || [[ ${#specs[@]} -eq 1 ]] || cli_usage_err "--media takes one machine"
  [[ -z "$flag" ]] || [[ ${#specs[@]} -eq 1 ]] || cli_usage_err "--$flag takes one machine"
  if plan_dry; then
    plan_head "$(plan_cmd "$@")"
    for spec in "${specs[@]}"; do plan_up "$spec" true; done
    plan_tail
    return 0
  fi

  for spec in "${specs[@]}"; do
    mach_find "$spec"
    project_adopt "$M_NAME" "$M_ID"
    if mach_running "$M_NAME"; then
      # a network's dns: changed: it says it waits for the machines on it to be down; its kind:
      # changed: it says what changes it
      [[ -z "$M_ID" ]] || _PMM_NET_KIND_WARN=true ifaces_dns_sync "$M_ID"
      echo "$M_NAME is running ($(mach_address "$M_NAME"); pmm shell $M_NAME)"
      ! ${CLI_OPT[provision]:-false} || mach_provision "$M_NAME" "$M_ID"
      continue
    fi
    [[ -n "$M_ID" ]] || die "$M_NAME's resource is gone: there is nothing to read its settings from"
    validate_quiet "$M_ID" || anfs_die_next "pmm validate $M_NAME" "$M_ID does not validate"
    # the limit is checked before a machine that is not made yet is cloned
    if ! mach_exists "$M_NAME"; then
      [[ "$(_def_backend "$M_ID")" != tart ]] || macos_limit "$M_NAME"
      machine_create "$M_NAME" "$M_ID"
    else
      # its interfaces: networks: changed since it was made (ifaces_sync), as disks: are
      ifaces_sync "$M_NAME" "$M_ID"
    fi
    # its networks' DNS: dns: changed since a network was made (restarts it; none of its machines runs)
    ifaces_dns_sync "$M_ID"
    # the screen: the flag's, else the resource's gui:
    gui="$flag"
    [[ -n "$gui" ]] || gui=$(mach_get "$M_ID" .gui none)
    case "$(state_get "$M_NAME" .backend)" in
      tart) [[ ${#UP_MEDIA[@]} -eq 0 ]] || die "$M_NAME is a tart machine: it takes no media"
            case "$gui" in gui) gui=window ;; none) gui="" ;; esac
            macos_limit "$M_NAME"; TART_GUI="$gui" _up_tart "$M_NAME" "$M_ID" ;;
      *) case "$gui" in gui) _UP_GUI=$(display_kind) ;; none) _UP_GUI="" ;; *) _UP_GUI="$gui" ;; esac
         _up_qemu "$M_NAME" "$M_ID" "$console" "${ports[@]}" ;;
    esac
    # a first up's provisioning, once it is up and pmm can log in
    mach_running "$M_NAME" && [[ -n "$(cat "$(run_dir "$M_NAME")/key" 2>/dev/null)" ]] || continue
    if ${CLI_OPT[provision]:-false} || [[ -z "$(state_get "$M_NAME" .provisioned)" ]]; then
      mach_provision "$M_NAME" "$M_ID"
    fi
  done
}

# The backend of the image a resource names, when it has a build; nothing otherwise
_def_backend() {
  image_build "$(mach_get "$1" .image)" "$(arch_norm "$(mach_get "$1" .arch "$(host_arch)")")" 2>/dev/null || return 0
  echo "$B_BACKEND"
}

# Usage: _up_qemu <name> <id> <console> [port...]   (VOL_EXTRA: this run's volumes)
_up_qemu() {
  local name="$1" id="$2" console="$3"
  shift 3
  local -a ports=("$@")
  local d arch user sshkey cpus mem port sock r p tag vars host m kind="" blank=false vnc host_dir guest ro seed
  local -a first=() later=()
  d=$(mdir "$name")
  # one that stopped by itself (a crash, the host's reboot) after a snapshot taken running
  disk_settle "$name"
  [[ -f "$d/disk.qcow2" ]] || anfs_die_next "pmm reset $name" "$name has no disk"
  arch=$(state_get "$name" .arch)
  qemu_accel_warn "$arch"
  mach_nested_ok "$name" "$id" "$arch"
  local -x QEMU_NESTED=""
  ! mach_nested "$id" || QEMU_NESTED=true
  sshkey=$(state_get "$name" .sshkey)
  user=$(mach_get "$id" .user "$(state_get "$name" .user)")
  cpus=$(mach_setting "$id" cpus); cpus="${cpus:-2}"
  mem=$(mach_setting "$id" memory); mem=$(size_mb "${mem:-2048}")
  while IFS= read -r p; do [[ -n "$p" ]] && ports+=("$p"); done < <(mach_list "$id" .ports)

  # On a network with an address pmm knows, ssh goes there and there is no user-mode nic
  ifaces_argv "$name"
  host="$IFACE_SSH"
  r=$(run_dir "$name")
  mkdir -p "$r"
  sock=$(mach_sock "$name")
  rm -f "$sock"
  vars="$d/efivars.fd"
  if [[ -n "$host" ]]; then
    [[ ${#ports[@]} -eq 0 ]] || warn "$name is reached at $host: its ports are not forwarded"
    port=22
    QEMU_MAC="" qemu_argv "$arch" "$cpus" "$mem" "$d/disk.qcow2" "$vars" ""
    printf '%s\n' "$host" > "$r/host"
  else
    port=$(free_port)
    QEMU_MAC=$(state_get "$name" .mac) qemu_argv "$arch" "$cpus" "$mem" "$d/disk.qcow2" "$vars" "$port" "${ports[@]}"
  fi
  QEMU_NICS=()
  SHARE_TAGS=() SHARE_GUESTS=()
  [[ -n "$(state_get "$name" .image)" ]] || blank=true
  # an installer image's machine has no login of pmm's either (install.sh): nothing to wait for
  [[ -n "$sshkey" ]] || blank=true
  for m in "${UP_MEDIA[@]}"; do first+=("$(media_file "$m")"); done
  while IFS= read -r m; do [[ -z "$m" ]] || later+=("$(media_file "$m")"); done < <(mach_list "$id" .media)
  qemu_argv_media "$d/disk.qcow2" "${#first[@]}" "${first[@]}" "${later[@]}"
  # a cloud image's machine boots with its NoCloud seed every time (cloudinit.sh)
  seed=$(mach_seed "$name" "$id")
  [[ -z "$seed" ]] || qemu_argv_seed "$seed" "$d/disk.qcow2"
  # its extra disks: made if added since, attached after its own (disks:)
  mach_disks_ensure "$name" "$id"
  qemu_argv_disks "$name" "$id"
  kind="${_UP_GUI:-}"
  [[ -z "$kind" ]] || qemu_argv_display "$arch" "$kind"
  # the volumes: the command line's (from where it ran), the resource's (from its file's
  # directory); each mounted at its guest path once the guest is up
  while IFS=$'\t' read -r host_dir guest ro; do
    [[ -n "$guest" ]] || continue
    qemu_argv_share "$host_dir" "$guest" "$ro"
  done < <(vol_expand "$id" "$(mach_base "$id")")
  # The guest agent channel, for a later pmm that asks the guest for its addresses
  QEMU_ARGV+=(-device virtio-serial-pci
              -chardev "socket,path=$(mach_ga "$name"),server=on,wait=off,id=ga0"
              -device virtserialport,chardev=ga0,name=org.qemu.guest_agent.0)

  printf '%s\n' "$port" > "$r/port"
  printf '%s\n' "$arch" > "$r/arch"
  printf '%s\n' qemu > "$r/backend"
  printf '%s\n' "$user" > "$r/user"
  printf '%s\n' "$sshkey" > "$r/key"
  printf '%s\n' "${QEMU_ARGV[*]}" > "$r/argv"

  if [[ "$console" == true ]]; then
    qemu_argv_io true "" "$sock"
    echo "Starting $name on the console (power the guest off to return)"
    "${QEMU_ARGV[@]}" &
    echo $! > "$r/pid"
    wait "$(cat "$r/pid")" || true
    name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$name"
    mach_gone_if_rm "$name"
    return 0
  fi
  local slog
  slog="$(mach_log_dir "$name")/serial.log"
  mkdir -p "$(dirname "$slog")"
  qemu_argv_io false "$slog" "$sock"
  if [[ "$kind" == window ]]; then
    # a window is qemu's own, in the foreground: closing it, or the guest powering off, ends the run
    echo "Starting $name in a window (close it, or power the guest off, to return)"
    "${QEMU_ARGV[@]}" &
    echo $! > "$r/pid"
    wait "$(cat "$r/pid")" || true
    name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$name"
    mach_gone_if_rm "$name"
    return 0
  fi
  "${QEMU_ARGV[@]}" -daemonize -pidfile "$r/pid" || { name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$name"; die "qemu failed to start"; }
  if [[ "$kind" == vnc ]]; then
    vnc=$(vnc_port "$sock")
    printf 'vnc://127.0.0.1:%s\n' "${vnc:-5900}" > "$r/screen"
    echo "$name's screen: VNC at 127.0.0.1:${vnc:-5900}, vnc://127.0.0.1:${vnc:-5900} (from another host: ssh -L ${vnc:-5900}:127.0.0.1:${vnc:-5900} <this host>)"
  fi
  # Nothing to wait for where pmm has no login (a blank machine) or the disk is not what boots
  if $blank || [[ ${#first[@]} -gt 0 ]]; then
    ssh_config_write
    echo "Started $name ($arch, $(qemu_accel "$arch")), booting $([[ ${#first[@]} -gt 0 ]] && basename "${first[0]}" || echo "its disk, then its media"); serial: pmm logs $name; pmm down $name"
    return 0
  fi
  echo "Started $name ($arch, $(qemu_accel "$arch")); waiting for ssh${host:+ at $host}"
  _PMM_SSH_HOST="${host:-127.0.0.1}" wait_ssh "$sshkey" "$port" "$user" "$ANFS_PMM_SSH_TIMEOUT" "$(cat "$r/pid")" ||
    die "no ssh; see $(tilde "$slog") (pmm logs $name)"
  for p in "${!SHARE_TAGS[@]}"; do
    tag="${SHARE_TAGS[$p]}" guest="${SHARE_GUESTS[$p]}"
    _PMM_SSH_HOST="${host:-127.0.0.1}" pmm_ssh "$sshkey" "$port" "$user" "sudo -n mkdir -p $(shq "$guest") && sudo -n mount -t 9p -o trans=virtio,version=9p2000.L,msize=512000 $tag $(shq "$guest")" ||
      warn "could not mount the volume $tag at $guest"
  done
  # a seeded first boot is done when up returns: user_data has run (or failed, said here)
  [[ -z "$seed" ]] || _PMM_SSH_HOST="${host:-127.0.0.1}" seed_wait "$name" "$sshkey" "$port" "$user"
  ssh_config_write
  if [[ -n "$host" ]]; then echo "$name is up: pmm shell $name  (ssh $user@$host -i $(tilde "$sshkey"))"
  else echo "$name is up: pmm shell $name  (ssh -p $port $user@127.0.0.1 -i $(tilde "$sshkey"))"
  fi
}

# Usage: _up_tart <name> <id>   (VOL_EXTRA: this run's volumes, which win over the resource's)
# TART_GUI is the screen: window (tart's own), vnc (the guest's Screen Sharing), or none.
_up_tart() {
  local name="$1" id="$2" vm r pid ip sshkey user
  vm=$(tart_vm "$name")
  tart_lab_refuse "$name" "$id"
  tart_exists "$vm" || anfs_die_next "pmm reset $name" "$name has no tart VM"
  sshkey=$(state_get "$name" .sshkey)
  user=$(mach_get "$id" .user "$(state_get "$name" .user)")
  # before its user_data has run, the users it makes are not there: the image's user is
  [[ "$(state_get "$name" .user_data)" != pending ]] || user=$(state_get "$name" .user)
  _tart_volumes "$id"
  r=$(run_dir "$name")
  mkdir -p "$r"
  local tlog
  tlog="$(mach_log_dir "$name")/tart.log"
  mkdir -p "$(dirname "$tlog")"
  pid=$(_tart_run "$vm" "$tlog" "${TART_DIRS[@]}") || exit 1
  printf '%s\n' "$pid" > "$r/pid"
  printf '%s\n' tart > "$r/backend"
  printf '%s\n' arm64 > "$r/arch"
  printf '%s\n' "$user" > "$r/user"
  printf '%s\n' "$sshkey" > "$r/key"
  ip=$(tart ip "$vm" --wait 180 2>/dev/null) || die "$vm got no address; see $(tilde "$tlog") (pmm logs $name)"
  printf '%s\n' "$ip" > "$r/ip"
  printf '%s\n' 22 > "$r/port"
  case "${TART_GUI:-}" in
    window) echo window > "$r/screen" ;;
    vnc) printf 'vnc://%s\n' "$ip" > "$r/screen" ;;
  esac
  _tart_wait "$ANFS_PMM_SSH_TIMEOUT" _tart_ssh "$sshkey" "$ip" "$user" true || die "no ssh to $user@$ip"
  # its first boot (user_data, cloudinit.sh) before the volumes: a path it makes (a synthetic
  # /src) is where they link
  TART_LOGIN=""
  tart_first_boot "$name" "$id" "$sshkey" "$ip"
  if [[ -n "$TART_LOGIN" ]]; then
    user=$(mach_get "$id" .user "$TART_LOGIN")
    printf '%s\n' "$user" > "$r/user"
  fi
  _tart_link_volumes "$name" "$sshkey" "$ip"
  ssh_config_write
  echo "$name is up: pmm shell $name  (ssh $user@$ip -i $(tilde "$sshkey"))"
  case "${TART_GUI:-}" in
    window) echo "$name's screen: tart's window" ;;
    vnc) echo "$name's screen: vnc://$ip (open vnc://$ip; the guest's Screen Sharing)" ;;
  esac
}

# --- shell, down, ps ----------------------------------------------------------------------------

# Log in to a running machine, or run a command in it when there are words
# Usage: _mach_ssh <name> <argv|line> [word...]
# argv (exec): each word is one argument, quoted for the guest's shell, which so runs exactly
# that argv: `pmm exec x -- printf '%s\n' 'a b' '$HOME'` prints a b and $HOME as given. line
# (shell -- ...): like ssh itself, the words are joined and the guest's shell parses them, so
# `pmm shell x -- 'cd /tmp && ls'` works.
_mach_ssh() {
  local name="$1" how="$2" r user cmd="" ip a
  shift 2
  mach_running "$name" || anfs_die_next "pmm up $name" "$name is not running"
  r=$(run_dir "$name")
  [[ -n "$(cat "$r/key" 2>/dev/null)" ]] || die "pmm has no login in $name (no image, or one an installer kind installed): use its screen (pmm up --gui), its own ssh or its web UI"
  user=$(cat "$r/user")
  [[ -z "${CLI_OPT[user]:-}" ]] || user="${CLI_OPT[user]}"
  if [[ "$how" == argv ]]; then
    for a in "$@"; do cmd+="${cmd:+ }$(shq "$a")"; done
  else
    cmd="$*"
  fi
  if [[ "$(cat "$r/backend")" == tart ]]; then
    ip=$(tart ip "$(tart_vm "$name")" --wait 30 2>/dev/null) || die "$name has no address"
    if [[ -n "$cmd" ]]; then _tart_ssh "$(cat "$r/key")" "$ip" "$user" "$cmd"
    elif [[ -t 0 ]]; then _tart_ssh "$(cat "$r/key")" "$ip" "$user" -t
    else _tart_ssh "$(cat "$r/key")" "$ip" "$user" bash -s
    fi
    return
  fi
  local -x _PMM_SSH_HOST
  _PMM_SSH_HOST=$(mach_ssh_host "$name")
  if [[ -n "$cmd" ]]; then
    pmm_ssh "$(cat "$r/key")" "$(cat "$r/port")" "$user" "$cmd"
  elif [[ -t 0 ]]; then
    pmm_ssh "$(cat "$r/key")" "$(cat "$r/port")" "$user" -t
  else
    pmm_ssh "$(cat "$r/key")" "$(cat "$r/port")" "$user" bash -s
  fi
}

# `pmm shell <machine>`: log in. With `-- cmd...` it runs a command line, which the guest's shell
# parses (as ssh's); `pmm exec` passes argv instead
cmd_shell() {
  local w
  mach_find "$1"
  shift
  [[ "${1:-}" == "--" ]] && shift
  # words that were quoted to stay one (a space or a quote in one) are joined and parsed again by
  # the guest's shell, by design (as ssh does): exec is what keeps them (anfs-rztt)
  if [[ $# -gt 1 ]]; then
    for w; do
      [[ "$w" != *[[:space:]\'\"]* ]] || { anfs_note "shell joins words into one line (as ssh); for exact argv: pmm exec $M_NAME -- ..."; break; }
    done
  fi
  _mach_ssh "$M_NAME" line "$@"
}

# `pmm exec <machine> -- <cmd>...`: run a command in it, its argv as given: no word is parsed again
# by the guest's shell (a shell line: exec x -- sh -c '...', or shell x -- '...')
cmd_exec() {
  mach_find "$1"
  shift
  [[ "${1:-}" == "--" ]] && shift
  [[ $# -gt 0 ]] || cli_usage_err "a command to run: pmm exec $M_NAME -- <cmd>... (pmm shell $M_NAME logs in)"
  _mach_ssh "$M_NAME" argv "$@"
}

# `pmm down [machine...]`: in a project, none named is every machine of its file
cmd_down() {
  local spec
  local -a specs=("$@")
  if [[ ${#specs[@]} -eq 0 ]]; then project_specs "a machine (pmm ps)"; specs=("${PROJECT_SPECS[@]}"); fi
  if plan_dry; then
    plan_head "$(plan_cmd "$@")"
    for spec in "${specs[@]}"; do plan_down "$spec"; done
    plan_tail
    return 0
  fi
  for spec in "${specs[@]}"; do
    mach_find "$spec"
    if mach_running "$M_NAME"; then
      echo "Stopping $M_NAME"
      mach_stop "$M_NAME" "$M_ID"
    else
      echo "$M_NAME is not running"
      disk_settle "$M_NAME"
    fi
    mach_gone_if_rm "$M_NAME"
  done
}

# `pmm ps [-a]`: MACHINE ARCH BACKEND PID SSH FROM. In a project, its machines; -a, all of them
cmd_ps() {
  local d name
  while IFS= read -r name; do
    mach_in_view "$name" || continue
    mach_running "$name" || continue
    d=$(run_dir "$name")
    anfs_row "$name" "$(cat "$d/arch" 2>/dev/null)" "$(cat "$d/backend" 2>/dev/null)" "$(cat "$d/pid")" "$(mach_address "$name")" "$(mach_from "$name")"
  done < <(mach_run_names) | anfs_table
}

# --- show, remove -------------------------------------------------------------------------------

# `pmm show <machine>` (lib/anfs/detail.sh): pmm list's keys first (machine, status, image,
# address, from), then its settings and where they are from, the build it is on, its snapshots.
# A setting left to its default is the default's word in the text, null in --json
PMM_SHOW_DETAIL="machine:Name status image address from:- resource size cpus memory \
disk_size gui nested? screen build arch backend:- newer_build?:- provisioned vm disk created \
volumes[] ports[] media[] disks[name,size,format,file] provision[provisioner,path] networks[] interfaces[network,address,mac] snapshots[]"
! declare -F anfs_detail_declare >/dev/null || anfs_detail_declare show "$PMM_SHOW_DETAIL"

cmd_show() {
  local name id v key image backend arch st machine
  local -a items=()
  mach_find "$1"
  name="$M_NAME" id="$M_ID"
  # the machine's name (lgat-solana); its resource (lgat/solana) is Resource's source
  machine="$name"
  st=$(mach_state "$name")
  [[ -n "$id" || "$name" != */* ]] || { [[ "$st" == running ]] && st="running, orphan" || st=orphan; }
  anfs_field machine "$machine"
  if mach_is_run "$id"; then anfs_field --text "none: it was run from an image, and its settings are in its record" resource ""
  elif mach_is_file "$id"; then anfs_field resource "$(mach_yml "$id")" "machines.${name##*/}"
  elif [[ -n "$id" ]]; then anfs_field resource "$(mach_def_dir "$id")" "$(mach_src "$id")"
  elif [[ "$name" == */* ]]; then anfs_field --text "gone: an orphan of $(tilde "$(file_of "$name")")" resource ""
  else anfs_field --text gone resource ""
  fi
  anfs_field from "$(if [[ -n "$id" && "$name" != */* ]]; then mach_from "$name" "$id"; else mach_from "$name"; fi)"
  image=$(mach_image "$name" "$id")
  anfs_field --text "${image:-none (a blank machine: what its media install)}" image "$image"
  v=""
  ! mach_running "$name" || v="ssh $(mach_address "$name")"
  anfs_field status "$st" "$v"
  anfs_field address "$(mach_address "$name")"
  if [[ -n "$id" ]]; then
    v=$(mach_size "$id"); anfs_field size "$v" "$([[ -z "$v" ]] || size_file "$v" >/dev/null || echo "not found")"
    # With nothing set a qemu machine gets 2 cpus and 2048 MB, a tart one what its build has
    backend=$(state_get "$name" .backend); [[ -n "$backend" ]] || backend=$(_def_backend "$id")
    v=$(mach_setting "$id" cpus); anfs_field --text "${v:-$([[ "$backend" == tart ]] && echo "the build's" || echo 2)}" cpus "$v"
    v=$(mach_setting "$id" memory); anfs_field --text "${v:-$([[ "$backend" == tart ]] && echo "the build's" || echo 2048)}" memory "$v"
    anfs_field disk_size "$(mach_setting "$id" disk)"
    anfs_field gui "$(mach_get "$id" .gui)"
    if mach_nested "$id"; then anfs_field nested true; else anfs_field --label - nested false; fi
  fi
  if mach_running "$name" && [[ -f "$(run_dir "$name")/screen" ]]; then
    v=$(cat "$(run_dir "$name")/screen")
    if [[ "$v" == window ]]; then anfs_field --text "a window" screen "$v"; else anfs_field screen "$v" "open $v"; fi
  fi
  if mach_exists "$name"; then
    key=$(state_get "$name" .key) arch=$(state_get "$name" .arch) backend=$(state_get "$name" .backend)
    v=""
    # by its id: the build of the resource it was made from, which a higher source may shadow
    if [[ -n "$image" ]] && image_build "$image" "$arch" && [[ "$B_KEY" != "$key" ]]; then
      v="$image has a newer build (pmm reset $name)"
      anfs_field newer_build true
    elif [[ -n "$image" ]]; then
      anfs_field newer_build false
    fi
    if [[ -n "$image" ]]; then
      anfs_field --text "$key ($arch, $backend)${v:+; $v}" build "$key"
      anfs_field --label - arch "$arch"
    else
      anfs_field arch "$arch" "$backend"
    fi
    anfs_field backend "$backend"
    anfs_field provisioned "$(state_get "$name" .provisioned)"
    if [[ "$backend" == tart ]]; then
      anfs_field vm "$(tart_vm "$name")" tart
    else
      anfs_field disk "$(disk_dir "$name")/disk.qcow2" "$(file_size "$(disk_dir "$name")/disk.qcow2")"
    fi
    anfs_field created "$(state_get "$name" .created_at)"
  fi
  if [[ -n "$id" ]]; then
    mapfile -t items < <(mach_volumes "$id" | awk -F'\t' '{ print $1 ":" $2 ($3 == "true" ? ":ro" : "") }')
    anfs_items volumes "${items[@]}"
    mapfile -t items < <(mach_list "$id" .ports); anfs_items ports "${items[@]}"
    mapfile -t items < <(mach_list "$id" .media); anfs_items media "${items[@]}"
    local dn ds df dfile
    while IFS=$'\t' read -r dn ds df; do
      [[ -n "$dn" ]] || continue
      dfile=$(disk_file "$name" "$dn" "$df")
      [[ -f "$dfile" ]] || dfile=""
      [[ -z "$dfile" ]] || df=$(disk_fmt "$dfile")
      anfs_entry disks "$dn" "$ds, $df" "size=$ds" "format=$df" "file=$dfile"
    done < <(mach_disks "$id")
    local prov path
    while IFS=$'\t' read -r prov path _; do
      [[ -n "$prov" ]] || continue
      anfs_entry --text "$prov $path" provision "$prov" "" "path=$path"
    done < <(mach_steps "$id")
    if ! mach_exists "$name"; then
      mapfile -t items < <(mach_nets "$id" | cut -d'|' -f1 | while IFS= read -r v; do net_real "$id" "$v"; done)
      anfs_items networks "${items[@]}"
    fi
  fi
  if mach_exists "$name"; then
    local net addr mac
    while IFS=$'\t' read -r net addr mac; do
      [[ -n "$net" ]] || continue
      anfs_entry --text "$net $addr $mac" interfaces "$net" "" \
        "address=$([[ "$addr" == "(from the LAN)" ]] || echo "$addr")" "mac=$mac"
    done < <(ifaces_show "$name")
    local snaps
    snaps=$(mach_snapshots "$name") || exit 1
    mapfile -t items < <([[ -z "$snaps" ]] || printf '%s\n' "$snaps")
    anfs_items snapshots "${items[@]}"
  fi
  anfs_detail
}

# Delete what pmm made for <name>: its disk or tart VM, its snapshots, its record. With them goes
# what kept its image's build (holders_of)
mach_delete() {
  local name="$1" vm
  mach_running "$name" && mach_stop "$name"
  if [[ "$(state_get "$name" .backend)" == tart ]]; then
    if command -v tart >/dev/null 2>&1; then
      local vms
      vms=$(tart_machine_vms "$name") || exit 1
      while read -r vm; do [[ -z "$vm" ]] || tart delete "$vm" >/dev/null 2>&1 || true; done <<< "$vms"
    fi
  else
    ifaces_release "$name"
  fi
  mach_dir_rm "$name"
  name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$name"
  rm -rf "$(mach_log_dir "$name")"
}

# --- logs ---------------------------------------------------------------------------------------

# A machine's logs, kept after it stops (its run dir is not): what its last up wrote, and its
# provision steps' (provision.sh)
mach_log_dir() { echo "$ANFS_PMM_STATE_HOME/logs/machine-$(mach_flat "$1")"; }

# `pmm logs <machine> [-f] [-n N]`: what the machine's last up logged. qemu: the guest's serial
# console (the boot, the kernel, getty: what the guest itself writes there). tart has no serial
# console: there it is pmm's own log of the run, what `tart run` printed. Neither is the guest's
# journal (pmm exec <machine> -- journalctl). --provision: the provision steps' log instead.
cmd_logs() {
  local name log n="${CLI_OPT[lines]:-}" backend
  mach_find "${1:-}"
  name="$M_NAME"
  if ${CLI_OPT[provision]:-false}; then
    log="$(mach_log_dir "$name")/provision.log"
  else
    backend=$(state_get "$name" .backend)
    if [[ "$backend" == tart ]]; then log="$(mach_log_dir "$name")/tart.log"
    else log="$(mach_log_dir "$name")/serial.log"
    fi
  fi
  [[ -f "$log" ]] || anfs_fail_next 1 "pmm up $name" "$name has no $(basename "$log" .log) log yet: it is written by its up"
  [[ -z "$n" || "$n" =~ ^[0-9]+$ ]] || cli_usage_err "-n takes a number of lines, not '$n'"
  if ${CLI_OPT[follow]:-false}; then
    tail -n "${n:-+1}" -f "$log"
  elif [[ -n "$n" ]]; then
    tail -n "$n" "$log"
  else
    cat "$log"
  fi
}

# `pmm rm [-y] <machine>...`: stop and delete machines and their snapshots. A resource is never
# touched: it is a person's, and `pmm up` makes the machine again from it.
cmd_remove() {
  local spec
  local -a names=() ids=()
  for spec in "$@"; do
    mach_find "$spec"
    names+=("$M_NAME") ids+=("$M_ID")
  done
  # the plan: -n's, and before the question
  if ${CLI_OPT[dry-run]:-false} || ! ${CLI_OPT[yes]:-false}; then
    if ${CLI_OPT[dry-run]:-false}; then echo "Plan for pmm remove ${names[*]}; nothing is changed (-n):"
    else echo "pmm remove ${names[*]} will:"; fi
    _remove_plan "${names[@]}"
    if ${CLI_OPT[dry-run]:-false}; then echo "Nothing is changed (-n)"; return 0; fi
  fi
  confirm "rm deletes machines' disks and snapshots" "Delete ${names[*]}?"
  local i name id net
  local -a nets=()
  for i in "${!names[@]}"; do
    name="${names[$i]}" id="${ids[$i]}"
    while IFS=$'\t' read -r net _; do [[ -z "$net" ]] || nets+=("$net"); done < <(mach_ifaces "$name")
    mach_exists "$name" && mach_delete "$name"
    if mach_is_file "$id"; then
      echo "Removed $name (still defined in $(tilde "$(mach_yml "$id")"))"
    elif [[ -n "$id" ]] && ! mach_is_run "$id"; then
      echo "Removed $name (still defined by $(mach_src "$id"))"
    else
      echo "Removed $name"
    fi
  done
  # a project's own networks go with the last of its machines on them
  project_nets_gc "${nets[@]}"
}

# What `pmm remove <name>...` would do, nothing changed: per machine, its stop, its tart VMs or
# its address reservations, the directories that go; then each project network that no machine
# would be on any more (project_nets_gc's, with these gone: of the networks these are on). Asks
# only read-only questions.
_remove_plan() {
  local name d net bridge mac addr vm left m
  local -A going=() on=()
  for name in "$@"; do going[$name]=1; done
  for name in "$@"; do
    echo "Remove $name"
    if ! mach_exists "$name"; then echo "  nothing made (no disk, no state)"; continue; fi
    while IFS=$'\t' read -r net _; do [[ -z "$net" ]] || on[$net]=1; done < <(mach_ifaces "$name")
    ! mach_running "$name" || echo "  stop     $name (running)"
    if [[ "$(state_get "$name" .backend)" == tart ]]; then
      if command -v tart >/dev/null 2>&1; then
        local vms
        vms=$(tart_machine_vms "$name") || exit 1
        while IFS= read -r vm; do
          [[ -z "$vm" ]] || echo "  delete   tart VM $vm"
        done <<< "$vms"
      fi
    else
      while IFS=$'\t' read -r net bridge mac addr; do
        [[ -n "$net" && "$addr" != - ]] || continue
        net_installed "$net" || continue
        echo "  release  $addr on $net (its reservation)"
      done < <(mach_ifaces "$name")
    fi
    for d in "$(mdir "$name")" "$ANFS_PMM_STATE_HOME/run/$name" "$(mach_log_dir "$name")"; do
      [[ ! -e "$d" ]] || echo "  delete   $(tilde "$d")"
    done
  done
  for net in "${!on[@]}"; do
    net_installed "$net" && [[ -n "$(net_state_get "$net" .project)" ]] || continue
    left=""
    while IFS= read -r m; do [[ -z "$m" || -n "${going[$m]:-}" ]] || left+="$m "; done < <(net_machines "$net")
    [[ -z "$left" ]] || continue
    echo "Remove network $net (the project $(net_state_get "$net" .project)'s; no machine would be on it)"
  done
  return 0
}

# Plumbing for a relocation (lib/anfs/rename.sh, anfs source pull's: a checkout moved to
# its place in its organisation): each machine's record follows it, a project's too. When the
# organisation's label changes, the image it was made from (<old org>/x is <new org>/x); always,
# each path into the old checkout. A machine's name (<org>-<name>, a VM and its disk) stays. One
# line, "<records>\t<verb>\t<what>", when any changed (rename.sh's anfs_relocate_args); -n says it
# and changes nothing.
# Usage: pmm __relocate [-n] <old org> <new org> <old checkout> <new checkout>
cmd___relocate() {
  local f n=0 e
  # shellcheck source=/dev/null
  source "$_ANFS_LIB_DIR/files.sh"
  # shellcheck source=/dev/null
  source "$_ANFS_LIB_DIR/link.sh"
  # shellcheck source=/dev/null
  source "$_ANFS_LIB_DIR/rename.sh"
  anfs_relocate_args "$@" || return
  e="$ANFS_RN_PATHS"
  $RN_IDS && e="(select(has(\"image\")) | .image | select(tag == \"!!str\")) |= $ANFS_RN_ID | $ANFS_RN_PATHS"
  while IFS= read -r f; do
    anfs_relocate_edit "$f" "$e" && n=$((n + 1))
  done < <(mach_state_files)
  if (( n > 0 )); then
    printf '%s\t%s\t%s\n' "$(anfs_display "$_PMM_ORGS_DIR")/*/machines/*/state.yml" "$($RN_DRY && echo rewrite || echo rewritten)" \
      "$n machine$( ((n == 1)) || echo s): image $_RN_OLD/... -> $_RN_NEW/... (machine names stay)"
  fi
  (( ${#RN_FAILED[@]} == 0 ))
}
