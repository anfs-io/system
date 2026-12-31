#!/usr/bin/env bash
# pmm library: checking machine resources, in the validate group's rows (core's
# lib/anfs/validate.sh, anfs-g2buy). Sourced by ~/.local/bin/pmm; functions only. (Images:
# image-validate.sh; networks: network.sh's validate_network. Each says what it finds with _v_err
# and _v_warn, which are rows here.)
#
#   pmm validate [machine|DIR...]   cli_validate_machine, the default: machine.yml or a
#                                           project's pmm.yml (none named in a project: the file
#                                           and its machines)
#   pmm image validate [image|DIR...]       cli_validate_image (image-validate.sh)
#   pmm network validate [network...]       cli_validate_network: networks.yml's (pmm's config:
#                                           no kind of the register, CLI_VALIDATE_KINDS)
#
# A row is THING RULE STATUS DETAIL: the thing the machine's id (<org>/<name>; a project's
# <project>/<name>), the image's, the network's (local/<name>), the pmm.yml, or a checkout's
# directory (a path: /, ., ~: the directory beside it an origin above the others for the run, so
# --staged and --at work); the rule the setting a message is about (its first word, when it is
# one: disks, iso, provision), else the file or the kind; a thing with nothing found, one ok row.
# up, run, install, image build (and network install) call the same in-process (validate_quiet,
# validate_image_quiet, validate_network_quiet): the rows not ok on stderr, refused on a fail,
# naming `pmm validate <kind> <name>` as next:.

V_ERRORS=0 V_WARNINGS=0
# The thing being checked (_v_begin), its kind and file, and the rows it has given
_pmm_v_thing="" _pmm_v_kind="" _pmm_v_file="" _pmm_v_n=0
# A checkout's resource's id -> its directory, the thing its rows are of (pmm_v_dirs)
declare -gA _pmm_v_dir=()
# The words a rule is named by: the settings of a machine, an image and a network
PMM_V_RULES="$PMM_KEYS $PMM_NET_KEYS backend from distro iso cloud_image base installer vars build machine scripts anfs answer files media networks machines"

# core's validate.sh, for anfs_finding outside the group's commands (up, build, a test)
_pmm_v_lib() {
  declare -F anfs_finding >/dev/null || source "$_ANFS_LIB_DIR/validate.sh"
}

# Open a thing's rows: what _v_err and _v_warn say is of it. Usage: _v_begin <thing> <kind> [file]
_v_begin() {
  _pmm_v_lib
  _pmm_v_thing="$1" _pmm_v_kind="$2" _pmm_v_file="${3:-}" _pmm_v_n=0 V_ERRORS=0 V_WARNINGS=0
}

# Close it: nothing said is one ok row
_v_end() {
  (( _pmm_v_n )) || anfs_finding "$_pmm_v_thing" "$_pmm_v_kind" ok "every rule passes" ${_pmm_v_file:+file="$_pmm_v_file"}
  _pmm_v_thing=""
}

# The rule a message is about, into REPLY: a file it names first (image.yml, answer.toml), the
# setting it starts with (disks: ..., cpus '4x', iso.arm64: ..., provision/10-x.sh: ...), else the kind
_v_rule_of() {
  local w=""
  REPLY="${_pmm_v_kind:-pmm}"
  if [[ "$1" =~ ^([a-z0-9_-]+\.(yml|toml|cfg|ks)) ]]; then REPLY="${BASH_REMATCH[1]}"; return 0; fi
  [[ "$1" != "the name "* ]] || { REPLY=name; return 0; }
  [[ "$1" =~ ^([a-z][a-z0-9_]*)([.:/ \']|$) ]] && w="${BASH_REMATCH[1]}"
  [[ -z "$w" || " $PMM_V_RULES " != *" $w "* ]] || REPLY="$w"
}

# A row of the thing being checked (one with none open: of pmm, the kind's)
_v_row() {
  local status="$1"
  shift
  _pmm_v_lib
  _v_rule_of "$*"
  anfs_finding "${_pmm_v_thing:-pmm}" "$REPLY" "$status" "$*" ${_pmm_v_file:+file="$_pmm_v_file"}
  _pmm_v_n=$((_pmm_v_n + 1))
}
_v_err()  { V_ERRORS=$((V_ERRORS + 1)); _v_row fail "$@"; }
_v_warn() { V_WARNINGS=$((V_WARNINGS + 1)); _v_row warn "$@"; }
# What this host lacks for a build of the thing (no provisioner or installer for its kind, or its
# check failing here): a fail of a work tree's resource, which is built here; a warn of a tree's
# (--staged, --at: the pre-commit hook, a release's gate), whose record is checked as it is, not
# against this host's packages (c4dbf876)
_v_host() { if [[ -n "${_ANFS_VALIDATE_TREE:-}" ]]; then _v_warn "$@"; else _v_err "$@"; fi; }

# The rows not ok so far, aligned on stderr with the counts (up's, build's, a test's); none when
# every one is ok. Usage: _pmm_v_said <what, for the counts: machine validate>
_pmm_v_said() {
  (( ${_ANFS_V_N[fail]:-0} + ${_ANFS_V_N[warn]:-0} )) || return 0
  local cmd="${CLI_COMMAND:-}" all="${CLI_OPT[all]:-false}" strict="${CLI_OPT[strict]:-false}"
  CLI_OPT[all]=false CLI_OPT[strict]=false CLI_COMMAND="$1"
  [[ -n "${CLI_TABLE[$CLI_COMMAND]:-}" ]] || _cli_table_declare "$CLI_COMMAND" "$_CLI_VALIDATE_TABLE"
  _ANFS_TABLE=aligned anfs_validate_end "pmm $1" >&2 || true
  CLI_OPT[all]="$all" CLI_OPT[strict]="$strict" CLI_COMMAND="$cmd"
}

# What a row about machine <id> is of: a checkout's directory, a project's <project>/<name>, a
# run machine's name, its id
pmm_v_thing() {
  if [[ -n "${_pmm_v_dir[$1]:-}" ]]; then echo "${_pmm_v_dir[$1]}"
  elif mach_is_file "$1"; then echo "${1#*/}"
  elif mach_is_run "$1"; then echo "${1##*/}"                # pmm run's: its name
  else echo "$1"
  fi
}

# A checkout's resources of the kind loaded (machines or images), by their directories (a path:
# /, ., ~), as an origin each directory beside them is, above every other, so a name (and an
# image's from:) resolves there first: their ids into REPLY_IDS, each one's directory in
# _pmm_v_dir. 1, saying so, for a path that is none. Usage: pmm_v_dirs <marker> <dir>...
pmm_v_dirs() {
  local marker="$1" d abs kdir i origin found n
  shift
  REPLY_IDS=()
  for d in "$@"; do
    abs=$(cd "$d" 2>/dev/null && pwd -P) && [[ -f "$abs/$marker" ]] ||
      anfs_fail_next 1 "pmm validate ${marker%.yml}" "$d is no ${marker%.yml} (a directory with its $marker)"
    kdir="${abs%/*}" origin=""
    for (( i = 0; i < ${#ANFS_SRC_NAMES[@]}; i++ )); do
      [[ "${ANFS_SRC_NAMES[$i]}" != .dir* || "${ANFS_SRC_KDIRS[$i]}" != "$kdir" ]] || { origin="${ANFS_SRC_NAMES[$i]}"; break; }
    done
    if [[ -z "$origin" ]]; then
      origin=".dir${#ANFS_SRC_NAMES[@]}"
      ANFS_SRC_NAMES=("$origin" "${ANFS_SRC_NAMES[@]}") ANFS_SRC_SOURCES=("$origin" "${ANFS_SRC_SOURCES[@]}")
      ANFS_SRC_MOUNTS=("" "${ANFS_SRC_MOUNTS[@]}") ANFS_SRC_DIRS=("" "${ANFS_SRC_DIRS[@]}")
      ANFS_SRC_KDIRS=("$kdir" "${ANFS_SRC_KDIRS[@]}") ANFS_SRC_RESOLVE=(auto "${ANFS_SRC_RESOLVE[@]}")
    fi
    found="$origin/${abs##*/}"
    _pmm_v_dir[$found]="$abs"
    REPLY_IDS+=("$found")
    # a machine: its name is the directory's (mach_instance), and this resource has it, above an
    # installed source's (the checkout of that source: no shadow; anfs-8hfoj)
    if [[ "$marker" == machine.yml ]]; then
      n=$(mach_instance "$found")
      PMM_ID_NAME[$found]="$n" PMM_NAME_ID[$n]="$found"
    fi
  done
}

# True for an argument that is a path (a checkout's resource), not a name
pmm_v_is_path() { case "$1" in /*|.|./*|..|../*|"~"*) return 0 ;; esac; return 1; }

# Check one machine resource, printing its problems; adds to V_ERRORS / V_WARNINGS. A source's
# machine.yml and an entry of a project's pmm.yml are checked alike: they are read alike (mach_q).
validate_machine() {
  local id="$1" yml k v image size path line what=machine.yml base
  yml=$(mach_yml "$id")
  ! mach_is_file "$id" || what="machines.${id##*/}"
  # yq missing is not the file's fault (anfs-5if9): "does not parse" would say it is
  anfs_require yq "not on PATH: anfs/system installs it with Homebrew; is Homebrew's bin on your PATH?"
  yq -e 'true' "$yml" >/dev/null 2>&1 || { _v_err "$what does not parse"; return; }
  [[ "$(mach_q "$id" tag)" == "!!map" ]] || { _v_err "$what is not a map"; return; }
  mach_name_ok "${id##*/}" || _v_err "the name '${id##*/}': $PMM_NAME_RULE"
  validate_name "$id"

  while IFS= read -r k; do
    [[ " $PMM_KEYS " != *" $k "* && "$k" != x-* ]] || continue
    # a run machine's record from before pmm 0.7: pmm wrote profile: there (mach_size reads it)
    ! { [[ "$k" == profile ]] && mach_is_run "$id"; } || continue
    if [[ -n "${PMM_OLD_KEYS[$k]:-}" ]]; then _v_err "$k: is now ${PMM_OLD_KEYS[$k]}"
    else _v_err "$k: is not a machine setting ($PMM_KEYS, or an x- extension)"
    fi
  done < <(mach_q "$id" 'keys | .[]')

  image=$(mach_get "$id" .image)
  while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    line=$(media_problem "$v")
    case "$line" in
      error*) _v_err "${line#error }" ;;
      warning*) _v_warn "${line#warning }" ;;
    esac
  done < <(mach_list "$id" .media)
  if [[ -z "$image" ]]; then
    [[ -n "$(mach_list "$id" .media)" ]] || _v_err "image: is required (or media:, for a machine installed from an ISO)"
  elif ! image_def_dir "$image" >/dev/null 2>&1; then
    _v_err "image '$image' not found (pmm image list)"
    image=""
  fi

  size=$(mach_get "$id" .size)
  [[ -z "$size" ]] || size_file "$size" >/dev/null || _v_err "$(size_missing "$size")"
  if [[ -z "$size" && -n "$image" ]]; then
    size=$(image_machine_get "$image" .size)
    [[ -z "$size" ]] || size_file "$size" >/dev/null || _v_warn "$image's $(size_missing "$size"): 2 cpus and 2048 MB unless set here"
  fi

  v=$(mach_setting "$id" cpus)
  [[ -z "$v" || "$v" =~ ^[1-9][0-9]*$ ]] || _v_err "cpus '$v' is not a number"
  v=$(mach_setting "$id" memory)
  [[ -z "$v" ]] || size_mb "$v" >/dev/null || _v_err "memory '$v' (8G, 512M, or a number of MB)"
  v=$(mach_setting "$id" disk)
  [[ -z "$v" || "$v" =~ ^[1-9][0-9]*[GM]$ ]] || _v_err "disk '$v' (40G, 512M)"
  v=$(mach_get "$id" .arch)
  case "$(arch_norm "$v")" in ""|arm64|amd64) ;; *) _v_err "arch '$v' (arm64 or amd64)" ;; esac

  while IFS= read -r v; do
    [[ -z "$v" || "$v" =~ ^[0-9]+:[0-9]+$ ]] || _v_err "ports: '$v' is not host:guest"
  done < <(mach_list "$id" .ports)
  validate_volumes "$id"
  validate_compose_keys "$id"

  v=$(mach_get "$id" .gui)
  case "$v" in ""|window|vnc|none) ;; *) _v_err "gui '$v' (window, vnc or none)" ;; esac
  v=$(mach_get "$id" .nested)
  case "$v" in ""|true|false) ;; *) _v_err "nested '$v' (true or false)" ;; esac
  validate_down "$id"
  validate_disks "$id"
  # a provisioner this host has not, or whose check fails here: this host's (_v_host)
  while IFS= read -r line; do
    case "$line" in
      "") ;;
      "provision: nothing provides "*|"provision: the "*" provisioner is not ready: "*) _v_host "$line" ;;
      *) _v_err "$line" ;;
    esac
  done < <(mach_steps_problems "$id")
  while IFS= read -r line; do
    case "$line" in
      error*) _v_err "${line#error }" ;;
      warning*) _v_warn "${line#warning }" ;;
    esac
  done < <(user_data_problems "$id")

  validate_networks "$id"

  if [[ -n "$image" && "$V_ERRORS" -eq 0 ]]; then
    while IFS= read -r line; do [[ -z "$line" ]] || _v_err "$line"; done < <(min_problems "$id")
  fi
  return 0
}

# down: {timeout, acpi_timeout}: how long pmm down waits, whole seconds above 0 (mach_down_limits)
validate_down() {
  local id="$1" k v
  case "$(mach_q "$id" '.down | tag' 2>/dev/null)" in
    '!!null'|'') return 0 ;;
    '!!map') ;;
    *) _v_err "down: is a map ({timeout: 300, acpi_timeout: 120}, in seconds)"; return 0 ;;
  esac
  while IFS= read -r k; do
    [[ -n "$k" ]] || continue
    case "$k" in
      timeout|acpi_timeout)
        v=$(mach_q "$id" ".down.$k" 2>/dev/null)
        [[ "$v" =~ ^[1-9][0-9]*$ ]] || _v_err "down.$k '$v' is not a whole number of seconds (300)" ;;
      *) _v_err "down.$k: is not a setting (timeout, acpi_timeout)" ;;
    esac
  done < <(mach_q "$id" '.down | keys | .[]' 2>/dev/null)
  return 0
}

# A machine's volumes: Compose's short syntax (HOST:GUEST[:ro|:rw]) or long ({source, target,
# read_only}); a guest path is absolute; a host path that starts with a variable is the paths
# register's (vol_var); a host path that is not a directory here is a warning
validate_volumes() {
  local id="$1" host guest ro path base
  case "$(mach_q "$id" '.volumes | tag' 2>/dev/null)" in
    '!!null'|''|'!!seq') ;;
    *) _v_err "volumes: is a list (- ./:/work)"; return 0 ;;
  esac
  base=$(mach_base "$id")
  while IFS=$'\t' read -r host guest ro; do
    [[ -n "$host$guest" ]] || continue
    if [[ -z "$guest" ]]; then _v_err "volumes: '$host' is not HOST:GUEST[:ro] (the guest path where it is mounted: ./:/work)"; continue; fi
    [[ "$guest" == /* ]] || _v_err "volumes: the guest path '$guest' is not absolute"
    case "$host" in
      .*|/*|~*) ;;
      '$'*) vol_var "$host" || { _v_err "volumes: $(vol_var_err "$host")"; continue; } ;;
      *) _v_err "volumes: '$host' is a named volume, which a machine has not: a host path (./, /, ~, \${ANFS_..._HOME} of anfs path list)"; continue ;;
    esac
    path=$(vol_host "$host" "$base"); path="${path%/\*}"
    [[ -d "$path" ]] || _v_warn "volumes: $path is not a directory here"
  done < <(mach_volumes "$id")
  return 0
}

# disks: a list of {name, size, format}. A name is what the guest sees (the disk's serial:
# /dev/disk/by-id/virtio-<name>, at most 20 characters) and its file's (disk-<name>.<format>)
validate_disks() {
  local id="$1" t n i k name size fmt
  local -A seen=()
  t=$(mach_q "$id" '.disks | tag' 2>/dev/null)
  case "$t" in
    '!!null'|'') return 0 ;;
    '!!seq') ;;
    *) _v_err "disks: is a list (- {name: osd, size: 20G})"; return 0 ;;
  esac
  n=$(mach_q "$id" '.disks | length')
  for (( i = 0; i < n; i++ )); do
    if [[ "$(mach_q "$id" ".disks[$i] | tag")" != '!!map' ]]; then
      _v_err "disks: '$(mach_q "$id" ".disks[$i]")' is not a map: {name, size, format}"
      continue
    fi
    name=$(mach_q "$id" ".disks[$i].name // \"\"")
    size=$(mach_q "$id" ".disks[$i].size // \"\"")
    fmt=$(mach_q "$id" ".disks[$i].format // \"\"")
    while IFS= read -r k; do
      case "$k" in name|size|format|"") ;; *) _v_err "disks: ${name:-an entry}'s $k: is not a disk setting (name, size, format)" ;; esac
    done < <(mach_q "$id" ".disks[$i] | keys | .[]")
    if [[ -z "$name" ]]; then _v_err "disks: an entry has no name"; continue; fi
    if [[ ! "$name" =~ ^[a-z0-9][a-z0-9_-]{0,19}$ ]]; then
      _v_err "disks: the name '$name' (lowercase letters, digits, - and _, at most 20: the guest's /dev/disk/by-id/virtio-<name>)"
      continue
    fi
    [[ -z "${seen[$name]:-}" ]] || _v_err "disks: $name is named twice"
    seen[$name]=1
    if [[ -z "$size" ]]; then _v_err "disks: $name has no size"
    elif [[ ! "$size" =~ ^[1-9][0-9]*[GMT]$ ]]; then _v_err "disks: $name's size '$size' (40G, 512M)"
    fi
    case "$fmt" in ""|qcow2|raw) ;; *) _v_err "disks: $name's format '$fmt' (qcow2 or raw)" ;; esac
  done
  return 0
}

# name: a catalog resource's machine name (sources.sh, mach_instance), one no other has
validate_name() {
  local id="$1" t n owner
  t=$(mach_q "$id" '.name | tag' 2>/dev/null)
  if [[ "$t" != '!!null' && -n "$t" ]]; then
    if mach_is_run "$id" || mach_is_file "$id"; then _v_err "name: is a source's machine's (a pmm.yml's machine is named by its key)"; return 0; fi
    [[ "$t" == '!!str' ]] || { _v_err "name: is a machine name ($PMM_NAME_RULE)"; return 0; }
  fi
  mach_is_run "$id" || mach_is_file "$id" && return 0
  n=$(mach_named "$id")
  mach_name_ok "$n" || { _v_err "name: '$n': $PMM_NAME_RULE"; return 0; }
  owner=$(mach_owner "$n") || owner="$id"
  [[ "$owner" == "$id" ]] || _v_warn "the machine $n is $owner's: this resource is shadowed"
  return 0
}

# environment: and depends_on:, Compose's shapes; depends_on: names machines of the same file
validate_compose_keys() {
  local id="$1" t d
  t=$(mach_q "$id" '.environment | tag' 2>/dev/null)
  case "$t" in '!!null'|''|'!!map'|'!!seq') ;; *) _v_err "environment: is a map (KEY: value) or a list (KEY=value)" ;; esac
  if [[ "$t" == '!!seq' ]]; then
    while IFS= read -r d; do
      [[ "$d" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || _v_err "environment: '$d' is not KEY=value"
    done < <(mach_env "$id")
  fi
  t=$(mach_q "$id" '.depends_on | tag' 2>/dev/null)
  case "$t" in '!!null'|'') return 0 ;; '!!map'|'!!seq') ;; *) _v_err "depends_on: is a list of machines"; return 0 ;; esac
  if ! mach_is_file "$id"; then _v_err "depends_on: is for a pmm.yml's machines (the same file's)"; return 0; fi
  while IFS= read -r d; do
    [[ "$d" != "${id##*/}" ]] || { _v_err "depends_on: $d is this machine"; continue; }
    project_has "$d" "$(mach_yml "$id")" || _v_err "depends_on: '$d' is not a machine of this file"
  done < <(mach_deps "$id")
  return 0
}

# One machine's rows. Usage: _pmm_v_machine <id>
_pmm_v_machine() {
  _v_begin "$(pmm_v_thing "$1")" machine "$(mach_yml "$1" 2>/dev/null)"
  validate_machine "$1" || true
  _v_end
}

# up's, run's, install's: machine <id> in this process, the rows not ok on stderr; 1 on a fail
validate_quiet() {
  _pmm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=()
  _pmm_v_machine "$1"
  _pmm_v_said "machine validate"
  (( ${_ANFS_V_N[fail]:-0} == 0 ))
}

# `pmm validate [machine|DIR...]` (the validate group's default): those named, or every
# resource; in a project, none named is its file and the file's machines
cli_validate_machine() {
  local spec id
  local -a ids=() dirs=()
  [[ "${_ANFS_SRC_KIND:-}" == machines ]] || load_machines
  for spec in "$@"; do ! pmm_v_is_path "$spec" || dirs+=("${spec/#\~/$HOME}"); done
  (( ${#dirs[@]} == 0 )) || pmm_v_dirs machine.yml "${dirs[@]}"
  if [[ $# -eq 0 && -n "$PMM_PROJECT" ]]; then
    _v_begin "$PMM_PROJECT_FILE" pmm.yml "$PMM_PROJECT_FILE"
    validate_project_file "$PMM_PROJECT_FILE" || true
    _v_end
    while IFS= read -r id; do [[ -z "$id" ]] || ids+=("$(project_mid "$id")"); done < <(project_names)
  elif [[ $# -eq 0 ]]; then
    while IFS= read -r id; do ids+=("$id"); done < <(effective_ids)
  else
    for spec in "$@"; do
      if pmm_v_is_path "$spec"; then id="${REPLY_IDS[0]}"; REPLY_IDS=("${REPLY_IDS[@]:1}")
      elif [[ -n "$PMM_PROJECT" && "$spec" != */* ]] && project_has "$spec"; then id=$(project_mid "$spec")
      elif [[ "$spec" != */* ]] && id=$(mach_owner "$spec"); then :     # a machine's name: lgat-solana
      else id=$(canon "$spec") || anfs_die_next "pmm list" "machine '$spec' is not defined$(anfs_explicit_hint "$spec")"
      fi
      ids+=("$id")
    done
  fi
  for id in "${ids[@]}"; do _pmm_v_machine "$id"; done
  return 0
}

# `pmm network validate [network...]`: the config's networks (networks.yml) named, or every one
cli_validate_network() {
  local spec id
  local -a nets=()
  if [[ $# -eq 0 ]]; then
    while IFS= read -r id; do
      [[ "$(net_canon "${id#*/}")" != "$id" ]] || nets+=("$id")
    done < <(net_all_ids)
  else
    for spec in "$@"; do
      id=$(net_canon "$spec") ||
        anfs_die_next "pmm network list" "network '$spec' is not in $(tilde "$_PMM_NETWORKS_FILE")"
      nets+=("$id")
    done
  fi
  for id in "${nets[@]}"; do
    _v_begin "$id" network "$_PMM_NETWORKS_FILE"
    validate_network "$id" || true
    _v_end
  done
  return 0
}
