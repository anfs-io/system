#!/usr/bin/env bash
# pmm library: a project's machines — a pmm.yml in the current directory or the nearest parent
# (or named by -f / _PMM_FILE), in Compose's terms: machines: as Compose's services:, each with the
# keys a source's machine.yml has, and the project's own networks:. Sourced by ~/.local/bin/pmm;
# functions only.
#
#   name: lab                       # optional: the project's name (else its directory's)
#   machines:
#     mac: {image: anfs-test-macos, volumes: ["./:/work"], gui: window, provision: [{sh: setup.sh}]}
#     deb: {image: debian-13, networks: [back], depends_on: [mac]}
#   networks:
#     back: {kind: isolated, subnet: 10.30.0.0/24}   # made with it: <project>_back
#     lan: {external: true}                          # a host network (pmm network list)
#
# A source's machines are the catalog; a file's are the project's. A file's machine is
# <project>/<name>, where <project> is the directory's name, as Compose's (a top-level name:
# overrides it). That full name is the machine everywhere a name is a place: its disk and record
# (its organisation's machines/<project>/<name>/, mdir), its runtime record, its snapshots. Where a name must
# be one word (a tart VM, a socket, an ssh Host) it is <name>.<project> (mach_flat). Its id, for
# mach_q and the rest of settings.sh, is @/<project>/<name>: the source that is a file.
#
# Moving or deleting the directory leaves the machine an orphan: `pmm list` says so, and `pmm
# remove <project>/<name>` still removes it. Its record keeps the file it came from (file:).
# Until pmm 0.5 a project was <directory>-<8 hex of its path's sha256>; a machine made under that
# name is `renamed` in `pmm list -a`, and the project's next `pmm up` adopts it (project_adopt).

PMM_FILE_SOURCE=@
PMM_PROJECT="" PMM_PROJECT_FILE="" _PMM_PROJECT_DIR=""

# True for the id of a file's machine
mach_is_file() { [[ "$1" == "$PMM_FILE_SOURCE/"* ]]; }

# The project of a pmm.yml: its top-level name:, else its directory's name normalized as
# Compose normalizes one (lowercase; letters, digits, _ and -; starting with a letter or digit)
# Usage: project_id <dir> [file]
project_id() {
  local d base f="${2:-$1/pmm.yml}"
  if [[ -f "$f" ]]; then
    base=$(yq -r '.name // "" | select(tag == "!!str")' "$f" 2>/dev/null) || base=""
    [[ -z "$base" ]] || { echo "$base"; return 0; }
  fi
  d=$(anfs_canon "$1") || d="$1"
  base=$(basename "$d" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_\n-')
  base="${base#"${base%%[a-z0-9]*}"}"
  echo "${base:-project}"
}

# A project's name before pmm 0.5: the directory's name, cut to 24, and the first 8 hex of the
# sha256 of its physical path (what project_adopt looks for)
# Usage: project_id_old <dir>
project_id_old() {
  local d base
  d=$(anfs_canon "$1") || d="$1"
  base=$(basename "$d" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9_.\n-' '-')
  base="${base#"${base%%[a-z0-9]*}"}"
  base="${base:0:24}"
  echo "${base:-project}-$(printf '%s' "$d" | _sha256 | cut -c1-8)"
}

# A project's name is what a machine name allows, and a word: no dot (the one-word form is
# <name>.<project>), no slash
project_name_ok() { [[ "$1" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; }

# The pmm.yml for <dir>: there or in the nearest parent, short of $HOME and /. Fails for none.
# One fork (where $HOME really is: /var is /private/var on macOS): completion asks it on a tab press.
project_find() {
  local d="$1" home="${HOME%/}" real
  real=$(cd -P "$home" 2>/dev/null && pwd -P) || real="$home"
  while [[ -n "$d" && "$d" != / && "$d" != "$home" && "$d" != "$real" ]]; do
    [[ -f "$d/pmm.yml" ]] && { echo "$d/pmm.yml"; return 0; }
    d="${d%/*}"
  done
  return 1
}

# The project, if there is one: _PMM_FILE (-f) names its file (or its directory), else the
# nearest pmm.yml. Sets PMM_PROJECT, PMM_PROJECT_FILE, _PMM_PROJECT_DIR; none found leaves them
# empty and pmm is what it is without one.
project_load() {
  local f="${_PMM_FILE:-}" d
  PMM_PROJECT="" PMM_PROJECT_FILE="" _PMM_PROJECT_DIR=""
  if [[ -n "$f" ]]; then
    [[ ! -d "$f" ]] || f="${f%/}/pmm.yml"
    [[ -f "$f" ]] || anfs_fail 1 "$f: no such file (-f, _PMM_FILE)"
  else
    f=$(project_find "$(pwd -P)") || return 0
  fi
  d=$(anfs_canon "$(dirname "$f")")
  _PMM_PROJECT_DIR="$d" PMM_PROJECT_FILE="$d/$(basename "$f")"
  PMM_PROJECT=$(project_id "$d" "$PMM_PROJECT_FILE")
  anfs_debug "project $PMM_PROJECT: $PMM_PROJECT_FILE"
}

# The names a pmm.yml defines, one per line (the current project's when no file is given)
project_names() {
  local f="${1:-$PMM_PROJECT_FILE}"
  [[ -n "$f" && -f "$f" ]] || return 0
  yq -r '.machines // {} | select(tag == "!!map") | keys | .[]' "$f" 2>/dev/null || true
}

# True when <file> defines the machine <name>
project_has() {
  local f="${2:-$PMM_PROJECT_FILE}"
  [[ -n "$f" && -f "$f" ]] || return 1
  [[ "$(N="$1" yq -r '.machines // {} | select(tag == "!!map") | has(strenv(N))' "$f" 2>/dev/null)" == true ]]
}

# The id of the current project's machine <name>
project_mid() { echo "$PMM_FILE_SOURCE/$PMM_PROJECT/$1"; }

# The file a file's machine is read from: the current project's, else the one its record names
# Usage: file_of <project>/<name>
file_of() {
  if [[ -n "$PMM_PROJECT" && "${1%%/*}" == "$PMM_PROJECT" ]]; then echo "$PMM_PROJECT_FILE"
  else state_get "$1" .file
  fi
}

# True when a file's machine has lost its resource: its file is gone or moved (the
# directory's project is another now), or no longer defines it
# Usage: mach_orphan <project>/<name>
mach_orphan() {
  local f
  [[ "$1" == */* ]] || return 1
  f=$(file_of "$1")
  [[ -n "$f" && -f "$f" ]] || return 0
  project_has "${1#*/}" "$f" || return 0
  [[ "$(project_id "$(dirname "$f")" "$f")" == "${1%%/*}" ]] || return 0
  return 1
}

# True when a made machine is a project's under the name the project had before pmm 0.5: its file
# is there, defines it, and is now the project of another name. `pmm up` there adopts it.
# Usage: mach_renamed <project>/<name>
mach_renamed() {
  local f p="${1%%/*}"
  [[ "$1" == */* && "$p" =~ -[0-9a-f]{8}$ ]] || return 1
  f=$(state_get "$1" .file)
  [[ -n "$f" && -f "$f" ]] && project_has "${1#*/}" "$f" || return 1
  [[ "$(project_id_old "$(dirname "$f")")" == "$p" && "$(project_id "$(dirname "$f")" "$f")" != "$p" ]]
}

# The once-only step from a project's old name to its own (pmm 0.5): when the current project's
# machine <project>/<name> is not made and <old project>/<name> is, from this same file, it is
# moved to the new name (its disk or tart VM, snapshots, record, reservations). A running one is
# left: it is stopped first. Also refuses a machine of this name another project's file made (two
# directories of one name: Compose's rule; name: tells them apart).
# Usage: project_adopt <name> <id>
project_adopt() {
  local name="$1" id="$2" old f
  mach_is_file "$id" && [[ "$name" == "$PMM_PROJECT/"* ]] || return 0
  if mach_exists "$name"; then
    f=$(state_get "$name" .file)
    [[ -z "$f" || "$f" == "$PMM_PROJECT_FILE" || ! -f "$f" ]] || ! project_has "${name#*/}" "$f" ||
      die "$name was made from $(tilde "$f"), another project of the name $PMM_PROJECT: give one of them a name: (pmm help projects)"
    # Its file moved (or no longer has it) and this one is the project's now: Compose's identity
    # is the name, so this file is its file from here on
    if [[ -n "$f" && "$f" != "$PMM_PROJECT_FILE" ]]; then
      F="$PMM_PROJECT_FILE" yq -i '.file = strenv(F)' "$(state_file "$name")"
      anfs_note "$name is $(tilde "$PMM_PROJECT_FILE")'s now (it was made from $(tilde "$f"))"
    fi
    return 0
  fi
  old="$(project_id_old "$_PMM_PROJECT_DIR")/${name#*/}"
  [[ "$old" != "$name" ]] && mach_exists "$old" || return 0
  [[ "$(state_get "$old" .file)" == "$PMM_PROJECT_FILE" ]] || return 0
  mach_running "$old" && anfs_die_next "pmm down $old" "$old is $name under the project's old name: stop it, and pmm up adopts it"
  mach_rename "$old" "$name"
  anfs_note "adopted $old as $name: a project is named for its directory now, as Compose's"
}

# Move a stopped machine to another name: its directory, snapshots, tart VMs, record and
# reservations. Usage: mach_rename <old> <new>
mach_rename() {
  local old="$1" new="$2" vm net bridge mac addr i
  local -a vms=() moved=()
  # its disks at their names first: what snap_repath points again at the layers' new paths
  [[ "$(state_get "$old" .backend)" == tart ]] || disk_settle "$old"
  if [[ "$(state_get "$old" .backend)" == tart ]]; then
    # The machine and its snapshots move together or not at all: a snapshot left under the old
    # name would be one the new name does not list
    local list
    list=$(tart_machine_vms "$old") || exit 1
    mapfile -t vms <<< "$list"
    for vm in "${vms[@]}"; do
      [[ -n "$vm" ]] || continue
      if ! tart rename "$vm" "$(tart_vm "$new")${vm#"$(tart_vm "$old")"}" >/dev/null; then
        for (( i = ${#moved[@]} - 1; i >= 0; i-- )); do
          tart rename "$(tart_vm "$new")${moved[i]#"$(tart_vm "$old")"}" "${moved[i]}" >/dev/null 2>&1 || true
        done
        die "could not rename the tart VM $vm; $old is as it was"
      fi
      moved+=("$vm")
    done
  else
    while IFS=$'\t' read -r net bridge mac addr; do
      [[ -n "$net" && "$addr" != - ]] && net_installed "$net" || continue
      net_reserve delete "$net" "$mac" "$(mach_flat "$old")" "$addr"
      net_reserve add "$net" "$mac" "$(mach_flat "$new")" "$addr"
    done < <(mach_ifaces "$old")
  fi
  # its snapshots are inside its directory, and move with it
  local od nd
  od=$(mdir "$old") nd=$(mach_place "$new")
  mkdir -p "$(dirname "$nd")"
  mv "$od" "$nd"
  [[ "$old" != */* ]] || rmdir "${od%/*}" 2>/dev/null || true
  name_dir_rm "$ANFS_PMM_STATE_HOME/run" "$old"
  # A disk and the layers under it name them by their paths, which moved with the snapshots
  [[ "$(state_get "$new" .backend)" == tart ]] || snap_repath "$new"
  P="${new%%/*}" yq -i '.project = strenv(P)' "$(state_file "$new")"
}

# The machines named, each after what it depends on (depends_on:, the file's own; Compose's
# order), into PROJECT_ORDER. A name not of the file keeps its place. Dies on a cycle.
# Usage: project_order <name>...
project_order() {
  local n
  local -A state=()
  PROJECT_ORDER=()
  _project_visit() {
    local m="$1" d
    case "${state[$m]:-}" in
      done) return 0 ;;
      busy) die "depends_on: a cycle through $m ($(tilde "$PMM_PROJECT_FILE"))" ;;
    esac
    state[$m]=busy
    if [[ "$m" != */* ]] && project_has "$m"; then
      while IFS= read -r d; do [[ -z "$d" ]] || _project_visit "$d"; done < <(mach_deps "$(project_mid "$m")")
    fi
    state[$m]=done
    PROJECT_ORDER+=("$m")
  }
  for n in "$@"; do _project_visit "$n"; done
}

# --- a project's networks (Compose's top-level networks:) -----------------------------------------

# True when <file>'s top-level networks: has <key>
project_net_declared() {
  [[ "$(K="$2" yq -r '.networks // {} | select(tag == "!!map") | has(strenv(K))' "$1" 2>/dev/null)" == true ]]
}
# True when <file>'s network <key> is external: true (a host network)
project_net_external() {
  [[ "$(K="$2" yq -r '.networks[strenv(K)].external // false' "$1" 2>/dev/null)" == true ]]
}
# A setting of <file>'s network <key>. Usage: project_net_get <file> <key> <yq path>
project_net_get() {
  K="$2" yq -r "(.networks[strenv(K)] // {})$3 | select(. != null)" "$1" 2>/dev/null || true
}
# The host's name for <file>'s network <key> in <project>: its name:, the host network an external
# one names (name:, else the key), or <project>_<key> (Compose's)
# Usage: project_net_real <file> <project> <key>
project_net_real() {
  local n
  n=$(project_net_get "$1" "$3" .name)
  if [[ -n "$n" ]]; then echo "$n"
  elif project_net_external "$1" "$3"; then echo "$3"
  else echo "${2}_$3"
  fi
}

# The key of <file>'s own network (not external) whose host name in <project> is <real name>;
# 1 for none
# Usage: project_net_key <file> <project> <real name>
project_net_key() {
  local k
  while IFS= read -r k; do
    [[ -n "$k" && "$(project_net_real "$1" "$2" "$k")" == "$3" ]] && ! project_net_external "$1" "$k" && { echo "$k"; return 0; }
  done < <(yq -r '.networks // {} | select(tag == "!!map") | keys | .[]' "$1" 2>/dev/null)
  return 1
}

# Make the project's own network <real name> a machine <id> of it is on, from the file
# Usage: project_net_make <id> <real name>
project_net_make() {
  local id="$1" real="$2" f p key
  f=$(mach_yml "$id") p=$(cut -d/ -f2 <<< "$id")
  key=$(project_net_key "$f" "$p" "$real") || return 1
  net_make "$real" "$PMM_FILE_SOURCE/$p/$key" "$(project_net_get "$f" "$key" .kind)" "$(project_net_get "$f" "$key" .subnet)" \
    "$(project_net_get "$f" "$key" .domain)" "$(project_net_get "$f" "$key" .interface)" "$(project_net_dns "$f" "$key")"
}

# What <file>'s network <key> says of its DNS, as net_dns_want does
project_net_dns() {
  net_dns_want "$(project_net_get "$1" "$2" .dns)" "$(project_net_get "$1" "$2" "$PMM_NET_SERVERS_Q")" "$(project_net_get "$1" "$2" .subnet)"
}

# Take away those of <network>... that are a project's own and that no made machine is on any
# more (after a pmm rm: the networks the removed machines were on). One no machine was ever on
# (installed ahead of its first, `pmm network install`) is not one of them, and stays.
# Usage: project_nets_gc [<network>...]
project_nets_gc() {
  local name p
  for name in "$@"; do
    net_installed "$name" || continue
    p=$(net_state_get "$name" .project)
    [[ -n "$p" && -z "$(net_machines "$name")" ]] || continue
    net_delete "$name"
    echo "Removed network $name (the project $p's; no machine is on it)"
  done
}

# The one word for a machine: <name>.<project> for a file's, the name for the catalog's
mach_flat() {
  if [[ "$1" == */* ]]; then echo "${1#*/}.${1%%/*}"; else echo "$1"; fi
}

# Where a machine came from, for list and ps: source/<org>, local, or its file's path.
# Nothing for a machine run from an image, or a catalog machine whose resource is gone.
# Usage: mach_from <name> [id]
mach_from() {
  local name="$1" id="${2-}"
  if [[ "$name" == */* ]]; then file_of "$name"; return 0; fi
  [[ $# -ge 2 ]] || id=$(mach_owner "$name") || id=""
  case "$id" in
    "") ;;
    "$PMM_RUN_SOURCE"/*) ;;
    "$PMM_LOCAL_SOURCE"/*) echo "$PMM_LOCAL_SOURCE" ;;
    *) echo "source/${id%%/*}" ;;
  esac
}

# True when <name> belongs in a list without -a: everything outside a project, the project's
# own inside one
mach_in_view() {
  [[ -z "$PMM_PROJECT" || "${CLI_OPT[all]:-false}" == true || "$1" == "$PMM_PROJECT/"* ]]
}

# The machines a command with none named acts on: the project's, into PROJECT_SPECS; outside a
# project a usage error naming <what> the command wants
# Usage: project_specs <what>
project_specs() {
  PROJECT_SPECS=()
  [[ -n "$PMM_PROJECT" ]] || cli_usage_err "$1; or run it where a pmm.yml is"
  mapfile -t PROJECT_SPECS < <(project_names)
  [[ ${#PROJECT_SPECS[@]} -gt 0 ]] || anfs_fail 1 "$(tilde "$PMM_PROJECT_FILE") defines no machines"
}

# The file's own checks, beside each machine's: it parses; name:, machines: (a map of names) and
# networks: (the project's own, or external: true), and x- extensions, are its keys
PMM_PROJECT_KEYS="name machines networks"
PMM_PROJECT_NET_KEYS="$PMM_NET_KEYS external name"
validate_project_file() {
  local f="$1" k n t p errs
  # yq missing is not the file's fault (anfs-5if9): "does not parse" would say it is
  anfs_require yq "not on PATH: anfs/system installs it with Homebrew; is Homebrew's bin on your PATH?"
  yq -e 'true' "$f" >/dev/null 2>&1 || { _v_err "it does not parse"; return; }
  [[ "$(yq -r 'tag' "$f")" == "!!map" ]] || { _v_err "it is not a map"; return; }
  while IFS= read -r k; do
    [[ -z "$k" || " $PMM_PROJECT_KEYS " == *" $k "* || "$k" == x-* ]] ||
      _v_err "$k: is not a pmm.yml key ($PMM_PROJECT_KEYS, or an x- extension)"
  done < <(yq -r 'keys | .[]' "$f" 2>/dev/null)
  n=$(yq -r '.name // "" | select(tag == "!!str")' "$f" 2>/dev/null) || n=""
  [[ "$(yq -r '.name | tag' "$f")" =~ ^(!!str|!!null)$ ]] || _v_err "name: is the project's name, a word"
  [[ -z "$n" ]] || project_name_ok "$n" || _v_err "name '$n': lowercase letters, digits, _ and -, starting with a letter or digit"
  case "$(yq -r '.machines | tag' "$f")" in
    '!!map') ;;
    '!!null') _v_err "machines: is empty or missing" ;;
    *) _v_err "machines: is not a map of names to settings" ;;
  esac
  t=$(yq -r '.networks | tag' "$f")
  case "$t" in
    '!!null') return 0 ;;
    '!!map') ;;
    *) _v_err "networks: is a map of names to settings (Compose's top-level networks:)"; return 0 ;;
  esac
  p=$(project_id "$(dirname "$f")" "$f")
  while IFS= read -r n; do
    [[ -n "$n" ]] || continue
    [[ "$(K="$n" yq -r '.networks[strenv(K)] | tag' "$f")" =~ ^(!!map|!!null)$ ]] || { _v_err "networks.$n: is a map of settings"; continue; }
    while IFS= read -r k; do
      [[ " $PMM_PROJECT_NET_KEYS " == *" $k "* ]] || _v_err "networks.$n.$k: is not a network setting ($PMM_PROJECT_NET_KEYS)"
    done < <(K="$n" yq -r '.networks[strenv(K)] // {} | keys | .[]' "$f" 2>/dev/null)
    if project_net_external "$f" "$n"; then
      [[ -z "$(project_net_get "$f" "$n" .kind)$(project_net_get "$f" "$n" .subnet)$(project_net_get "$f" "$n" .dns)$(project_net_get "$f" "$n" .dns_servers)" ]] ||
        _v_err "networks.$n: an external network is the host's: its settings are its own (pmm network show)"
      net_known "$(project_net_real "$f" "$p" "$n")" ||
        _v_err "networks.$n: the host network '$(project_net_real "$f" "$p" "$n")' is not here (pmm network list)"
    else
      errs=$V_ERRORS
      validate_network_settings "$(project_net_real "$f" "$p" "$n")" "$(project_net_get "$f" "$n" .kind)" \
        "$(project_net_get "$f" "$n" .subnet)" "$(project_net_get "$f" "$n" .interface)" "$(project_net_get "$f" "$n" .domain)" \
        "$(project_net_get "$f" "$n" .dns)" "$(project_net_get "$f" "$n" "$PMM_NET_SERVERS_Q")"
      [[ "$V_ERRORS" -gt "$errs" ]] || {
        net_dns_drift_warn "networks.$n.dns" "$(project_net_real "$f" "$p" "$n")" "$(project_net_dns "$f" "$n")"
        net_kind_drift_warn "networks.$n.kind" "$(project_net_real "$f" "$p" "$n")" "$(project_net_get "$f" "$n" .kind)" \
          "$(project_net_get "$f" "$n" .subnet)" "$(project_net_get "$f" "$n" .domain)" "$(project_net_get "$f" "$n" .interface)"
      }
    fi
  done < <(yq -r '.networks | keys | .[]' "$f" 2>/dev/null)
  return 0
}

# `pmm init [image] [--name NAME]`: a starter pmm.yml here (or at -f), one machine, every other
# key there commented. It only creates: a file there already is 73.
cmd_init() {
  local image="${1:-debian-13}" name="${CLI_OPT[name]:-}" f="${_PMM_FILE:-pmm.yml}"
  [[ ! -d "$f" ]] || f="${f%/}/pmm.yml"
  [[ -n "$name" ]] || name="${image##*/}"
  mach_name_ok "$name" || cli_usage_err "machine names are $PMM_NAME_RULE (--name)"
  [[ ! -e "$f" ]] || anfs_fail 73 "$f exists"
  image_def_dir "$image" >/dev/null 2>&1 || warn "image '$image' is not defined here (pmm image list): pmm validate will say so"
  if ${CLI_OPT[dry-run]:-false}; then
    anfs_change "$f" create plan "a starter pmm.yml: the machine $name, image $image"
    anfs_changes_end "1 file to write"
    return 0
  fi
  cat > "$f" <<EOF
# pmm.yml: the machines of this directory, in Compose's terms (pmm help projects). pmm up starts
# them, pmm ps and pmm list show them, pmm down stops them; a machine here is <name> in this
# directory and below, $(project_id "$(anfs_canon "$(dirname "$f")")")/<name> from anywhere.
# name: myproject                the project's name (default: this directory's)
machines:
  $name:
    image: $image
    # size: medium               a named size (machines/sizes.yml): small, medium, large, xlarge
    # cpus: 4                    each of these overrides the size
    # memory: 8G
    # disk: 40G
    # volumes: ["./:/work"]      HOST:GUEST[:ro], HOST relative to this file, mounted at GUEST
    # ports: ["8080:80"]         host:guest, on 127.0.0.1 (qemu)
    # environment: {KEY: value}  what the provision steps see
    # depends_on: [db]           machines of this file that start first
    # networks: [back]           the file's networks: below (Linux, qemu)
    # user: admin                who pmm shell logs in as (default: the image's user)
    # gui: window                a screen: window | vnc | none (the default); up --gui / --vnc
    # provision:                 run once, after the first up; pmm apply runs them again
    #   - sh: provision.sh       <provisioner>: <path relative to this file>
    # user_data: |               its first boot, cloud-init's (a cloud image: pmm help user-data);
    #   #cloud-config            run once; pmm reset onto the build runs it again
    #   users:
    #     - name: tester
    #       sudo: ALL=(ALL) NOPASSWD:ALL
    #       shell: /bin/bash
    #   packages: [git]
    #   write_files: [{path: /etc/motd, content: "hello"}]
    #   runcmd: [[touch, /var/tmp/first-boot]]
# networks:                      the project's own, made with its machines (<project>_<name>)
#   back: {kind: isolated, subnet: 10.30.0.0/24}
#   mgmt: {kind: nat, subnet: 10.40.0.0/24, dns: false}
#                                dns: false: libvirt's DHCP only; this host's DNS answers at .1
#   lan: {external: true}        a host network (pmm network list)
EOF
  echo "Wrote $(tilde "$(anfs_canon "$(dirname "$f")")/$(basename "$f")"): $name from $image; pmm up $name"
}
