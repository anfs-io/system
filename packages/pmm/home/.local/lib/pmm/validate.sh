#!/usr/bin/env bash
# pmm library: checking machine definitions; the validate command. Sourced by ~/.local/bin/pmm;
# functions only. (Images: image-validate.sh, which counts with _v_err and _v_warn too.)

V_ERRORS=0 V_WARNINGS=0

_v_err()  { echo "  error    $*"; V_ERRORS=$((V_ERRORS + 1)); }
_v_warn() { echo "  warning  $*"; V_WARNINGS=$((V_WARNINGS + 1)); }

# Check one machine definition, printing its problems; adds to V_ERRORS / V_WARNINGS. A source's
# machine.yml and an entry of a project's pmm.yml are checked alike: they are read alike (mach_q).
validate_machine() {
  local id="$1" yml k v image size path line what=machine.yml base
  yml=$(mach_yml "$id")
  ! mach_is_file "$id" || what="machines.${id##*/}"
  # yq missing is not the file's fault (anfs-5if9): "does not parse" would say it is
  anfs_require yq "not on PATH: core/system installs it with Homebrew; is Homebrew's bin on your PATH?"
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
  validate_disks "$id"
  while IFS= read -r line; do [[ -z "$line" ]] || _v_err "$line"; done < <(mach_steps_problems "$id")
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

# A machine's volumes: Compose's short syntax (HOST:GUEST[:ro|:rw]) or long ({source, target,
# read_only}); a guest path is absolute; a host path that is not a directory here is a warning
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
      .*|/*|~*|'${ANFS_SOURCES_HOME}'*) ;;
      *) _v_err "volumes: '$host' is a named volume, which a machine has not: a host path (./, /, ~)"; continue ;;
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

# name: a catalog definition's machine name (sources.sh, mach_instance), one no other has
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
  [[ "$owner" == "$id" ]] || _v_warn "the machine $n is $owner's: this definition is shadowed"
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

# Validate one machine silently; on failure print its errors to stderr
validate_quiet() {
  local out
  V_ERRORS=0 V_WARNINGS=0
  out=$(validate_machine "$1"; echo "rc:$V_ERRORS")
  [[ "${out##*rc:}" == 0 ]] && return 0
  printf '%s\n' "${out%rc:*}" | grep '  error' >&2
  return 1
}

# `pmm validate [machine...]`: with none named, every definition and network; in a project, its
# file and the file's machines
cmd_validate() {
  local spec id total_e=0 total_w=0 out counts
  local -a ids=()
  if [[ $# -eq 0 && -n "$PMM_PROJECT" ]]; then
    V_ERRORS=0 V_WARNINGS=0
    out=$(validate_project_file "$PMM_PROJECT_FILE"; echo "rc:$V_ERRORS")
    if [[ "${out##*rc:}" != 0 ]]; then
      echo "$(tilde "$PMM_PROJECT_FILE")"; printf '%s' "${out%rc:*}"
      echo "the file: ${out##*rc:} error(s)"
      return 1
    fi
    echo "$(tilde "$PMM_PROJECT_FILE") ok"
    # its warnings (a network's DNS to change at the next up)
    printf '%s' "${out%rc:*}" | grep '  warning' || true
    while IFS= read -r id; do [[ -z "$id" ]] || ids+=("$(project_mid "$id")"); done < <(project_names)
  elif [[ $# -eq 0 ]]; then
    while IFS= read -r id; do ids+=("$id"); done < <(effective_ids)
  else
    for spec in "$@"; do
      if [[ -n "$PMM_PROJECT" && "$spec" != */* ]] && project_has "$spec"; then id=$(project_mid "$spec")
      elif [[ "$spec" != */* ]] && id=$(mach_owner "$spec"); then :     # a machine's name: lgat-solana
      else id=$(canon "$spec") || anfs_die_next "pmm list" "machine '$spec' is not defined$(anfs_inactive_hint "$spec")"
      fi
      ids+=("$id")
    done
  fi
  # with no machine named, every network too (not in a project: its file names none)
  local -a nets=()
  if [[ $# -eq 0 && -z "$PMM_PROJECT" ]]; then
    while IFS= read -r id; do
      [[ "$(net_canon "${id#*/}")" != "$id" ]] || nets+=("$id")
    done < <(net_all_ids)
  fi
  [[ $(( ${#ids[@]} + ${#nets[@]} )) -gt 0 ]] || { echo "No machines to validate"; return 0; }
  for id in ${nets[@]+"${nets[@]}"}; do
    V_ERRORS=0 V_WARNINGS=0
    out=$(validate_network "$id"; echo "rc:$V_ERRORS:$V_WARNINGS")
    counts="${out##*rc:}"
    out="${out%rc:*}"
    total_e=$((total_e + ${counts%%:*}))
    total_w=$((total_w + ${counts##*:}))
    if [[ -n "${out//[$'\n']/}" ]]; then echo "network $id"; printf '%s' "$out"
    else echo "network $id ok"
    fi
  done
  for id in ${ids[@]+"${ids[@]}"}; do
    V_ERRORS=0 V_WARNINGS=0
    out=$(validate_machine "$id"; echo "rc:$V_ERRORS:$V_WARNINGS")
    counts="${out##*rc:}"
    out="${out%rc:*}"
    total_e=$((total_e + ${counts%%:*}))
    total_w=$((total_w + ${counts##*:}))
    ! mach_is_file "$id" || id="${id#*/}"
    if [[ -n "${out//[$'\n']/}" ]]; then echo "$id"; printf '%s' "$out"
    else echo "$id ok"
    fi
  done
  echo "${#ids[@]} machine(s)$([[ ${#nets[@]} -eq 0 ]] || echo ", ${#nets[@]} network(s)"): $total_e error(s), $total_w warning(s)"
  [[ $total_e -eq 0 ]]
}
