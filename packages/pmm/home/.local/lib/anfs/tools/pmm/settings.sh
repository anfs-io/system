#!/usr/bin/env bash
# pmm library: what a machine is made of — its settings, sizes, what it needs to know of its
# image, and the record of what it was created from. Sourced by ~/.local/bin/pmm; functions only.

# --- the settings -------------------------------------------------------------------------------
# A machine's settings are its resource's machine.yml. A machine `pmm run` made from an image
# has no resource: what the command line said is `settings:` in its record (state.yml), the
# same keys, and its id is `-/<name>`, the source that is no source. A project's machine is an
# entry of its pmm.yml's machines:, the same keys again, and its id is `@/<project>/<name>`
# (project.sh). Everything below reads all three through mach_q, so nothing else knows which it is.
#
# The keys are Compose's where the meaning is the same (image, volumes, ports, networks,
# environment, depends_on; an x- key is an extension pmm ignores) and pmm's own otherwise (media,
# size, cpus, memory, disk, disks, user, arch, gui, nested, down, provision, and name: a catalog
# resource's machine name, sources.sh), and cloud-init's user_data (cloudinit.sh). The old shares:, interfaces: and profile:
# are not read: validate names what replaced them (PMM_OLD_KEYS). Compose's profiles: (a service
# started only when its profile is asked for) is not a machine key: the name stays free for it.

PMM_KEYS="version image media size cpus memory disk disks volumes ports networks environment depends_on user arch gui nested down provision user_data description name"
declare -gA PMM_OLD_KEYS=(
  [shares]="volumes: (HOST:GUEST[:ro], the guest path where it is mounted: \"./:/work\")"
  [interfaces]="networks: (a list of names, or name: {ipv4_address, mac_address}, as Compose's)"
  [profile]="size: (a named size: small, medium, large, xlarge; machines/sizes.yml)"
)
PMM_RUN_SOURCE=-

# True for the id of a machine that was run from an image
mach_is_run() { [[ "$1" == "$PMM_RUN_SOURCE/"* ]]; }

# The file a machine's settings are read from. MACH_DRAFT is where `run` keeps them until the
# machine is made and has a record.
mach_yml() {
  if mach_is_run "$1"; then echo "${MACH_DRAFT:-$(state_file "${1#*/}")}"
  elif mach_is_file "$1"; then file_of "${1#*/}"
  else echo "$(mach_def_dir "$1")/machine.yml"
  fi
}

# A yq expression over a machine's settings
# Usage: mach_q <id> <yq expression>
mach_q() {
  if mach_is_run "$1"; then yq -r "(.settings // {}) | ($2)" "$(mach_yml "$1")"
  elif mach_is_file "$1"; then PMM_MQ_NAME="${1##*/}" yq -r "(.machines[strenv(PMM_MQ_NAME)] // {}) | ($2)" "$(mach_yml "$1")"
  else yq -r "$2" "$(mach_yml "$1")"
  fi
}

# The directory a machine's relative paths are from: its file's for a project's machine (shares,
# provision steps), its resource's for the catalog's (provision steps); none for one run from
# an image
mach_base() {
  if mach_is_run "$1" || [[ -z "$1" ]]; then return 0
  elif mach_is_file "$1"; then dirname "$(mach_yml "$1")"
  else mach_def_dir "$1"
  fi
}

# A scalar setting, or <default> when it is missing or null
# Usage: mach_get <id> <yq path> [default]
mach_get() {
  local v
  v=$(mach_q "$1" "($2) | select(. != null)" 2>/dev/null) || v=""
  [[ -n "$v" ]] && echo "$v" || echo "${3:-}"
}

# A list setting, one item per line (a scalar is a one-item list)
mach_list() {
  mach_q "$1" "[($2)] | flatten | .[] | select(. != null)" 2>/dev/null || true
}

# Write settings as YAML: settings_write <file> <key> <value>... (a key ending in [] takes its
# value as one item of a list; an empty value is left out)
settings_write() {
  local f="$1" k v
  shift
  mkdir -p "$(dirname "$f")"
  : > "$f"
  while [[ $# -ge 2 ]]; do
    k="$1" v="$2"
    shift 2
    [[ -n "$v" ]] || continue
    if [[ "$k" == *"[]" ]]; then K="${k%\[\]}" V="$v" yq -i '.[strenv(K)] += [strenv(V)]' "$f"
    elif [[ "$v" =~ ^[0-9]+$ ]]; then K="$k" V="$v" yq -i '.[strenv(K)] = (strenv(V) | tonumber)' "$f"
    else K="$k" V="$v" yq -i '.[strenv(K)] = strenv(V)' "$f"
    fi
  done
}

# A machine's volumes, one per line: HOST<TAB>GUEST<TAB>ro (true|false). Compose's short syntax
# (HOST:GUEST[:ro|:rw]) or its long one ({source, target, read_only}). HOST is as written: see
# vol_host for where it is.
# Usage: mach_volumes <id>
mach_volumes() {
  local v host guest mode
  while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    vol_split "$v" || { printf '%s\t\t\n' "$v"; continue; }
    printf '%s\t%s\t%s\n' "$V_HOST" "$V_GUEST" "$V_RO"
  done < <(mach_q "$1" '.volumes[]? | select(tag == "!!map") |= ((.source // "") + ":" + (.target // "") + ((.read_only // false) | tostring | sub("true", ":ro") | sub("false", "")))' 2>/dev/null || true)
}

# Take a volume's short syntax apart: V_HOST, V_GUEST, V_RO (true|false). Fails when it is not
# HOST:GUEST[:ro|:rw].
vol_split() {
  local s="$1" mode=""
  V_HOST="" V_GUEST="" V_RO=false
  case "$s" in
    *:ro) mode=ro; s="${s%:ro}" ;;
    *:rw) mode=rw; s="${s%:rw}" ;;
  esac
  [[ "$s" == *:* ]] || return 1
  V_HOST="${s%:*}" V_GUEST="${s##*:}"
  [[ -n "$V_HOST" && -n "$V_GUEST" ]] || return 1
  [[ "$mode" != ro ]] || V_RO=true
}

# A HOST that starts with ${NAME}, NAME a variable of anfs's paths register (`anfs path list`'s
# VARIABLE: a root's ANFS_<BASE>_<WORD>_HOME, or a base's ANFS_<BASE>_HOME): its directory here
# into REPLY. 1: NAME is none of them (REPLY the name); 2: HOST does not start with ${NAME} alone
# or before a /.
# Usage: vol_var <host>
vol_var() {
  local name id b w
  REPLY=""
  [[ "$1" =~ ^\$\{([A-Za-z_][A-Za-z0-9_]*)\}(/|$) ]] || return 2
  name="${BASH_REMATCH[1]}"
  for b in config data state cache lib runtime; do
    [[ "$name" == "ANFS_${b^^}_HOME" ]] || continue
    anfs_base_dir "$b"
    return 0
  done
  while IFS=$'\t' read -r id b w; do
    anfs_root_env "$id"
    [[ "$REPLY" == "$name" ]] || continue
    anfs_root "$id"
    return 0
  done < <(anfs_roots)
  REPLY="$name"
  return 1
}

# Why a HOST that starts with $ is not a host path, on stdout (vol_var's 1 or 2)
# Usage: vol_var_err <host>
vol_var_err() {
  local rc=0
  vol_var "$1" || rc=$?
  case "$rc" in
    1) echo "'$1': \${$REPLY} is not a variable of anfs's paths register (anfs path list: VARIABLE)" ;;
    *) echo "'$1' is not a host path: a variable starts one as \${NAME} or \${NAME}/..., NAME of anfs's paths register (anfs path list)" ;;
  esac
}

# Where a volume's HOST is: ~ and a leading ${NAME} of the paths register (vol_var) expanded; with a
# <base> (the directory of the file it is from), a relative path is from there (`.` is the
# directory itself). A HOST that ends in /* is kept so: each directory in it is a volume of its own
# (vol_expand). A ${NAME} the register has not stays as written: validate refuses it.
# Usage: vol_host <host> [base]
vol_host() {
  local s="$1" base="${2:-}"
  if vol_var "$s"; then s="$REPLY${s#\$\{*\}}"; fi
  [[ "$s" != "~"* ]] || s="$HOME${s#\~}"
  if [[ -n "$base" && "$s" != /* ]]; then
    case "$s" in
      .|./) s="$base" ;;
      ./*) s="$base/${s#./}" ;;
      *) s="$base/$s" ;;
    esac
  fi
  echo "${s%/}"
}

# A machine's volumes as mounts, one per line: HOST<TAB>GUEST<TAB>ro, HOST resolved (vol_host)
# and a HOST/* made one line per directory in it, at GUEST/<its name>. Command-line ones first
# (already resolved, HOST:GUEST[:ro] each in VOL_EXTRA), then the resource's from <base>.
# Usage: vol_expand <id> <base>
vol_expand() {
  local id="$1" base="$2" host guest ro d v
  {
    for v in "${VOL_EXTRA[@]}"; do
      vol_split "$v" && printf '%s\t%s\t%s\n' "$V_HOST" "$V_GUEST" "$V_RO"
    done
    [[ -z "$id" ]] || mach_volumes "$id"
  } | while IFS=$'\t' read -r host guest ro; do
    [[ -n "$guest" ]] || continue
    host=$(vol_host "$host" "$base")
    if [[ "$host" == */\* ]]; then
      for d in "${host%/\*}"/*/; do
        [[ -d "$d" ]] || continue
        d="${d%/}"
        printf '%s\t%s\t%s\n' "$d" "${guest%/}/$(basename "$d")" "$ro"
      done
    else
      printf '%s\t%s\t%s\n' "$host" "$guest" "$ro"
    fi
  done
}

# A volume given on the command line (--volume HOST:GUEST[:ro]): its HOST from here, made whole
# Usage: vol_arg <spec>
vol_arg() {
  local h
  vol_split "$1" || cli_usage_err "--volume is HOST:GUEST[:ro] ('$1')"
  [[ "$V_HOST" != '$'* ]] || vol_var "$V_HOST" ||
    cli_usage_err "--volume: $(vol_var_err "$V_HOST")"
  h=$(vol_host "$V_HOST" "$(pwd -P)")
  echo "$h:$V_GUEST$([[ "$V_RO" != true ]] || echo :ro)"
}

# A machine's networks, one per line: NAME|ipv4_address|mac_address (| as the separator: read's
# IFS would fold two tabs into one). Compose's two forms: a list of names, or a map of name to
# {ipv4_address, mac_address} (or nothing).
# Usage: mach_nets <id>
mach_nets() {
  mach_q "$1" '(.networks | select(tag == "!!seq") | .[] | . + "||"),
    (.networks | select(tag == "!!map") | to_entries | .[] | .key + "|" + (.value.ipv4_address // "") + "|" + (.value.mac_address // ""))' 2>/dev/null |
    grep -v '^$' || true
}

# A machine's environment (Compose's: a map, or a list of KEY=VALUE), one KEY=VALUE per line
mach_env() {
  mach_q "$1" '(.environment | select(tag == "!!map") | to_entries | .[] | .key + "=" + ((.value // "") | tostring)),
    (.environment | select(tag == "!!seq") | .[] | tostring)' 2>/dev/null | grep -v '^$' || true
}

# The machines a machine waits for (Compose's depends_on: a list, or a map of name to {condition})
mach_deps() {
  mach_q "$1" '(.depends_on | select(tag == "!!seq") | .[]), (.depends_on | select(tag == "!!map") | keys | .[])' 2>/dev/null | grep -v '^$' || true
}

# How long `pmm down` waits for <id>'s machine to stop, in seconds (down:; anfs-epnzw): PMM_DOWN_TIMEOUT
# for the guest's own shutdown (qemu: its poweroff over ssh, 60 unless set; tart: from inside, 120),
# PMM_DOWN_ACPI_TIMEOUT for qemu's ACPI powerdown through QMP after it (30). An <id> of none (its
# resource is gone) has the defaults. Usage: mach_down_limits <id> <backend>
mach_down_limits() {
  local id="$1" backend="${2:-qemu}" def=60
  [[ "$backend" != tart ]] || def=120
  PMM_DOWN_TIMEOUT=$def PMM_DOWN_ACPI_TIMEOUT=30
  [[ -n "$id" ]] || return 0
  PMM_DOWN_TIMEOUT=$(mach_get "$id" .down.timeout "$def")
  PMM_DOWN_ACPI_TIMEOUT=$(mach_get "$id" .down.acpi_timeout 30)
  # validate refuses anything else; a file that was not validated stops in the default time
  [[ "$PMM_DOWN_TIMEOUT" =~ ^[1-9][0-9]*$ ]] || PMM_DOWN_TIMEOUT=$def
  [[ "$PMM_DOWN_ACPI_TIMEOUT" =~ ^[1-9][0-9]*$ ]] || PMM_DOWN_ACPI_TIMEOUT=30
  return 0
}

# True when a machine asks for nested virtualization (nested: true; nested_check, qemu.sh)
mach_nested() { [[ "$(mach_get "$1" .nested)" == true ]]; }

# --- extra disks ----------------------------------------------------------------------------------
# disks: a list of {name, size, format}, each a disk of the machine's own beside its disk.qcow2:
# disk-<name>.qcow2 (the default) or disk-<name>.raw. Made when the machine is (machine_create) or,
# added later, at its next up; attached at every up (qemu_argv_disks); kept across down; gone with
# remove, and new and empty again with a reset onto the build. In its snapshots: a qcow2 one as a
# layer beside the disk's, a raw one as a copy (snapshot.sh). Its size and format are what they
# were when it was made.

# A machine's disks, one per line: NAME<TAB>SIZE<TAB>FORMAT (qcow2 when not given)
mach_disks() {
  mach_q "$1" '.disks[]? | select(tag == "!!map") | (.name // "") + "\t" + ((.size // "") | tostring) + "\t" + (.format // "qcow2")' 2>/dev/null |
    grep -v '^$' || true
}

# The file of <name>'s disk <disk>: the one made (either format), else where <format> would be
# Usage: disk_file <name> <disk> <format>
disk_file() {
  local d f
  d=$(mdir "$1")
  for f in "$d/disk-$2.qcow2" "$d/disk-$2.raw"; do [[ ! -f "$f" ]] || { echo "$f"; return; }; done
  echo "$d/disk-$2.${3:-qcow2}"
}

# A disk file's format, from its name
disk_fmt() { [[ "$1" == *.raw ]] && echo raw || echo qcow2; }

# Make <name>'s disks that are not made yet (disks:); say which of its disk files its resource no
# longer names (they are not attached, and stay until reset or remove)
# Usage: mach_disks_ensure <name> <id>
mach_disks_ensure() {
  local name="$1" id="$2" n size fmt f
  local -A named=()
  while IFS=$'\t' read -r n size fmt; do
    [[ -n "$n" ]] || continue
    named[$n]=1
    f=$(disk_file "$name" "$n" "$fmt")
    [[ ! -f "$f" ]] || continue
    disk_create "$f" "$size" "$fmt" || die "could not make $name's disk $n ($size, $fmt)"
  done < <(mach_disks "$id")
  for f in "$(mdir "$name")"/disk-*.qcow2 "$(mdir "$name")"/disk-*.raw; do
    [[ -f "$f" ]] || continue
    n=${f##*/disk-}; n=${n%.*}
    [[ -n "${named[$n]:-}" ]] || warn "$name's ${f##*/} is not in its disks: any more, so it is not attached (pmm reset or pmm remove deletes it)"
  done
  return 0
}

# 8G -> 8192, 512M -> 512, 2048 -> 2048 (MB); fails on anything else
size_mb() {
  case "$1" in
    *[!0-9GM]*|"") return 1 ;;
  esac
  if [[ "$1" =~ ^([0-9]+)G$ ]]; then echo $(( BASH_REMATCH[1] * 1024 ))
  elif [[ "$1" =~ ^([0-9]+)M?$ ]]; then echo "${BASH_REMATCH[1]}"
  else return 1
  fi
}

# --- sizes --------------------------------------------------------------------------------------
# machines/sizes.yml in each source (and in $_PMM_MACHINES_DIR): a map of name to
# {cpus, memory, disk}. The first source in priority order that has the name is the size.
# (profiles.yml, its name before pmm 0.7, is not read: size_old_file finds one, for the message.)

size_file() {
  local i f
  for i in "${!ANFS_SRC_KDIRS[@]}"; do
    f="${ANFS_SRC_KDIRS[$i]}/sizes.yml"
    [[ -f "$f" ]] || continue
    [[ "$(P="$1" yq -r 'has(strenv(P))' "$f" 2>/dev/null)" == true ]] && { echo "$f"; return 0; }
  done
  return 1
}

# A profiles.yml (sizes.yml's name before pmm 0.7) that still defines <size>: what a "not found"
# names, so the rename is said rather than a size gone missing
size_old_file() {
  local i f
  for i in "${!ANFS_SRC_KDIRS[@]}"; do
    f="${ANFS_SRC_KDIRS[$i]}/profiles.yml"
    [[ -f "$f" ]] || continue
    [[ "$(P="$1" yq -r 'has(strenv(P))' "$f" 2>/dev/null)" == true ]] && { echo "$f"; return 0; }
  done
  return 1
}

# Why <size> is not found, for validate: the file it is still in under its old name, or where
# sizes are
size_missing() {
  local f
  if f=$(size_old_file "$1"); then echo "size '$1' not found: $(tilde "$f") is now sizes.yml (rename it)"
  else echo "size '$1' not found (machines/sizes.yml in a source)"
  fi
}

# Usage: size_get <size> <cpus|memory|disk>
size_get() {
  local f
  f=$(size_file "$1") || return 0
  P="$1" K="$2" yq -r '.[strenv(P)][strenv(K)] | select(. != null)' "$f" 2>/dev/null || true
}

# --- the image ----------------------------------------------------------------------------------
# The machines' catalog is the one loaded while a machine command runs, and there is one per
# process (lib/anfs/resolve.sh). So what a machine needs from its image is asked in a subshell
# that loads the images' catalog, and comes back as text.

# The resource directory of <image>; fails when nothing defines it
image_def_dir() {
  ( load_images; id=$(canon "$1") && img_dir "$id" )
}

# A value from the image resource's machine: block, which a build never reads (it is left out
# of the build key). Nothing when the image is not defined here.
# Usage: image_machine_get <image> <yq path under .machine>
image_machine_get() {
  local dir
  dir=$(image_def_dir "$1" 2>/dev/null) || return 0
  yq -r "(.machine$2) | select(. != null)" "$dir/image.yml" 2>/dev/null || true
}

# The current build of <image> for <arch> (build_read, registry.sh). Sets B_NAME B_SOURCE B_KEY
# B_DISK B_BACKEND B_USER B_SSHKEY B_BOOT_USER B_BOOT_PW; fails when there is none.
image_build() {
  local -a v=()
  B_NAME="" B_SOURCE="" B_KEY="" B_DISK="" B_BACKEND="" B_USER="" B_SSHKEY="" B_BOOT_USER="" B_BOOT_PW=""
  mapfile -t v < <(
    load_images
    id=$(canon "$1") && name=$(img_bname "$id") || name="${1#*/}"
    build_read "$name" "$2" 2>/dev/null || exit 0
    printf '%s\n' "$B_NAME" "${B_ID%%/*}" "$B_KEY" "$B_DISK" "$B_BACKEND" "$B_USER" "$B_SSHKEY" "$B_BOOT_USER" "$B_BOOT_PW")
  [[ ${#v[@]} -ge 9 ]] || return 1
  B_NAME="${v[0]}" B_SOURCE="${v[1]}" B_KEY="${v[2]}" B_DISK="${v[3]}" B_BACKEND="${v[4]}" B_USER="${v[5]}"
  B_SSHKEY="${v[6]}" B_BOOT_USER="${v[7]}" B_BOOT_PW="${v[8]}"
}

# Build <image> for <arch> unless its build is current (`pmm image build`, a no-op then)
image_ensure_built() {
  ( load_images; cli_run "image build" --arch "$2" "$1" )
}

# --- settings -----------------------------------------------------------------------------------

# The size a resource gets: its own, else the one its image names. A run machine's record
# written before pmm 0.7 says profile: (pmm wrote it, so it is still read there)
mach_size() {
  local p
  p=$(mach_get "$1" .size)
  if [[ -z "$p" ]] && mach_is_run "$1"; then p=$(mach_get "$1" .profile); fi
  [[ -n "$p" ]] || p=$(image_machine_get "$(mach_get "$1" .image)" .size)
  echo "$p"
}

# cpus, memory or disk: the machine's own value, else its size's; nothing when neither says
# Usage: mach_setting <id> <cpus|memory|disk>
mach_setting() {
  local v p
  v=$(mach_get "$1" ".$2")
  if [[ -z "$v" ]]; then
    p=$(mach_size "$1")
    [[ -z "$p" ]] || v=$(size_get "$p" "$2")
  fi
  echo "$v"
}

# --- the machine --------------------------------------------------------------------------------
# state.yml is what a machine was created from. Everything after create reads it, so a machine
# does not depend on its image's resource, or its own, still being there. For a machine run from
# an image it also holds `settings:` (above), and `rm: true` when it goes at its shutdown.

# A name is a catalog machine's `web1` or a project's `<project>/<name>` (project.sh), host-wide.
# Its directory is in the organisation that runs it (the paths register's machine, anfs-384f5):
# $_PMM_ORGS_DIR/<org>/machines/<name>/, a project's one level deeper; a job's test VM's in the
# job, $_PMM_ORGS_DIR/<org>/jobs/<job>/machines/<project>/<name>/ (its project's pmm.yml beside
# it, so the job's removal takes it). Its snapshots are inside it (snapshots/). A tart VM's name is
# one word (mach_flat).
mdir() {
  local d
  for d in "$_PMM_ORGS_DIR"/*/machines/"$1" "$_PMM_ORGS_DIR"/*/jobs/*/machines/"$1"; do
    [[ -f "$d/state.yml" ]] && { echo "$d"; return 0; }
  done
  mach_place "$1"
}
state_file() { echo "$(mdir "$1")/state.yml"; }
run_dir()    { echo "$ANFS_PMM_STATE_HOME/run/$1"; }
snap_dir()   { echo "$(mdir "$1")/snapshots"; }
tart_vm()    { echo "pmm-$(mach_flat "$1")"; }

mach_exists() { [[ -f "$(state_file "$1")" ]]; }

# Where a machine not made yet goes: a project's machine in the organisation of its project's
# directory (a job's machines/<project>/: the job itself; a space's: the space's organisation),
# every other in the organisation pmm acts in (pmm_org)
# Usage: mach_place <name>
mach_place() {
  local name="$1" d="${_PMM_PROJECT_DIR:-}" rest org r
  if [[ "$name" == */* && -n "$d" ]]; then
    d=$(anfs_canon "$d" 2>/dev/null) || d="$_PMM_PROJECT_DIR"
    local root
    root=$(anfs_canon "$_PMM_ORGS_DIR" 2>/dev/null) || root="$_PMM_ORGS_DIR"
    for r in "$root" "$_PMM_ORGS_DIR"; do
      case "$d" in
        "$r"/*/jobs/*/machines/*)
          rest="${d#"$r"/}"
          rest="${rest%%/machines/*}"
          echo "$_PMM_ORGS_DIR/$rest/machines/$name"
          return 0 ;;
      esac
    done
    if anfs_space_path "$d"; then
      echo "$_PMM_ORGS_DIR/${REPLY%%/*}/machines/$name"
      return 0
    fi
  fi
  pmm_org; org="$REPLY"
  echo "$_PMM_ORGS_DIR/$org/machines/$name"
}

# The organisation pmm acts in, into REPLY (anfs-0zvi6: the rule every tool keeps): the command's
# --organization, else ANFS_SPACE's (its first segment: a space id is resolved, scope.sh), else
# the person's own (the highest-priority organisation of the machine's list that a bare name
# reaches: anfs source), else local
pmm_org() {
  if [[ -z "${_PMM_ORG:-}" ]]; then
    _PMM_ORG=""
    if [[ -n "${_ANFS_ORG_OPT:-}" ]]; then
      _PMM_ORG="$_ANFS_ORG_OPT"
    elif [[ -n "${ANFS_SPACE:-}" ]]; then
      declare -F anfs_space_named >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
      if anfs_space_named "$ANFS_SPACE"; then _PMM_ORG="$_ANFS_ACTIVE_ORG"; else _PMM_ORG="${ANFS_SPACE%%/*}"; fi
    fi
    if [[ -z "$_PMM_ORG" ]] && declare -F gitsrc_collect >/dev/null; then
      gitsrc_collect >/dev/null 2>&1 && gitsrc_own_repo && _PMM_ORG="$GITSRC_OWN_ORG"
    fi
    _PMM_ORG="${_PMM_ORG:-local}"
  fi
  REPLY="$_PMM_ORG"
}

# Every machine's state.yml, one a line: each organisation's machines (a project's a level deeper)
# and its jobs' test VMs. Its snapshots' are not (they are deeper still)
mach_state_files() {
  local f
  for f in "$_PMM_ORGS_DIR"/*/machines/*/state.yml "$_PMM_ORGS_DIR"/*/machines/*/*/state.yml \
           "$_PMM_ORGS_DIR"/*/jobs/*/machines/*/*/state.yml; do
    [[ -f "$f" ]] && printf '%s\n' "$f"
  done
  return 0
}

# Every snapshot's state.yml, one a line: <machine dir>/snapshots/<snapshot>/state.yml
snap_state_files() {
  local f
  for f in "$_PMM_ORGS_DIR"/*/machines/*/snapshots/*/state.yml \
           "$_PMM_ORGS_DIR"/*/machines/*/*/snapshots/*/state.yml \
           "$_PMM_ORGS_DIR"/*/jobs/*/machines/*/*/snapshots/*/state.yml; do
    [[ -f "$f" ]] && printf '%s\n' "$f"
  done
  return 0
}

# A machine's name from its directory (below an organisation's machines/, or a job's)
# Usage: mach_dir_name <dir>
mach_dir_name() {
  local d="${1%/}"
  d="${d#"$_PMM_ORGS_DIR"/*/}"
  case "$d" in
    machines/*) echo "${d#machines/}" ;;
    jobs/*/machines/*) d="${d#jobs/*/machines/}"; echo "$d" ;;
    *) echo "$d" ;;
  esac
}

# A machine's directory emptied for its disk made again (create, reset), its snapshots and its key
# (ssh/) kept: they are in it (anfs-384f5), and a snapshot's record names the key. Usage:
# mach_dir_clear <dir>
mach_dir_clear() {
  local e
  mkdir -p "${1:?}"
  for e in "$1"/* "$1"/.[!.]*; do
    [[ -e "$e" || -L "$e" ]] || continue
    case "${e##*/}" in snapshots|ssh) ;; *) rm -rf "$e" ;; esac
  done
}

# Delete <name>'s directory, its snapshots in it, and its project's directory when that is left
# empty. Usage: mach_dir_rm <name>
mach_dir_rm() {
  local d
  d=$(mdir "$1")
  rm -rf "${d:?}"
  [[ "$1" != */* ]] || rmdir "${d%/*}" 2>/dev/null || true
}

# Delete <name>'s directory below <dir>, and its project's directory when that is left empty
# Usage: name_dir_rm <dir> <name>
name_dir_rm() {
  rm -rf "${1:?}/${2:?}"
  [[ "$2" != */* ]] || rmdir "$1/${2%%/*}" 2>/dev/null || true
}

# Every machine that is made, by name: the catalog's (and run ones) and the projects'
mach_made() {
  local f
  while IFS= read -r f; do
    mach_dir_name "${f%/state.yml}"
  done < <(mach_state_files)
}

# Every machine with a runtime record (running, or a record not pruned yet), by name
mach_run_names() {
  local f
  for f in "$ANFS_PMM_STATE_HOME"/run/*/pid "$ANFS_PMM_STATE_HOME"/run/*/*/pid; do
    [[ -f "$f" ]] || continue
    f="${f%/pid}"
    echo "${f#"$ANFS_PMM_STATE_HOME/run/"}"
  done
}

state_get() {
  local f="${3:-$(state_file "$1")}"
  [[ -f "$f" ]] || return 0
  yq -r "($2) | select(. != null)" "$f" 2>/dev/null || true
}

# Usage: state_write <file> <image id> <arch> <backend> <key> <base disk> <user> <sshkey> [boot user] [boot password]
state_write() {
  local f="$1"
  mkdir -p "$(dirname "$f")"
  IMAGE="$2" ARCH="$3" BACKEND="$4" KEY="$5" DISK="$6" USER_="$7" SSHKEY="$8" BU="${9:-}" BP="${10:-}" AT="$(now_iso)" \
    yq -n '.image = strenv(IMAGE) | .arch = strenv(ARCH) | .backend = strenv(BACKEND) | .key = strenv(KEY)
           | .base = strenv(DISK) | .user = strenv(USER_) | .sshkey = strenv(SSHKEY) | .created_at = strenv(AT)
           | with(select(strenv(BU) != ""); .boot = {"user": strenv(BU), "password": strenv(BP)})' > "$f.tmp"
  chmod 600 "$f.tmp"
  mv "$f.tmp" "$f"
}

# The image a machine is on (once made), or the one its resource names
mach_image() {
  local v
  v=$(state_get "$1" .image)
  [[ -n "$v" || -z "${2:-}" ]] || v=$(mach_get "$2" .image)
  echo "$v"
}

# The image's name in a machine's record: `source/name` -> name
state_image_name() { local v; v=$(state_get "$1" .image); echo "${v#*/}"; }
