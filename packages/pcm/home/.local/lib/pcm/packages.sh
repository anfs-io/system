#!/usr/bin/env bash
# pcm library: container.yml's depends:, the packages a service needs on the host (core/ui: the
# bus, nats and anfsd). Packages declare depends: in package.yml; a container declares it the same
# way, and pcm has ppm install them before the service starts, on every route that starts it
# (pcm up, install, run; anfs install of a stack, which runs pcm install):
#
#   depends: [nats, anfsd]      bare (every layer, as ppm's depends:) or source/name
#
# The dependency rule ("Source Precedence"): a name resolves in the service's own source or a
# lower-priority one; a local definition (or a project's) may depend on anything.
#
# Who asked is ppm's claim `container:<id>` (lib/anfs/record.sh: an opaque label): `ppm install -y
# --if-missing --by container:<id>` installs what is missing and claims what is there; `pcm remove`
# lets go of it (`ppm remove -y --by container:<id>`), so a package goes once nobody else asks for
# it (a stack, the person, another container), and `pcm implode` lets go of every container's.
# ppm is called by its name (tests define a ppm function). Sourced by ~/.local/bin/pcm; defines
# functions only.

# Service $1's depends:, one per line (none: nothing)
manifest_depends() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  yq eval '.depends // [] | .[] | tostring' "$file" 2>/dev/null || true
}

# The claim pcm records in ppm for service $1
pkg_claim() { echo "container:$1"; }

# Why depends: entry $2 of service $1 does not name a package it may depend on; nothing when it
# does. Usage: err=$(pkg_dep_error <id> <spec>)
pkg_dep_error() {
  local id="$1" spec="$2" src name min=0 i dir above=""
  if [[ ! "$spec" =~ ^([A-Za-z0-9._-]+/)?[A-Za-z0-9._@+-]+$ ]]; then
    echo "'$spec' is not a package name (name or source/name)"
    return 0
  fi
  [[ ${#GITSRC_NAMES[@]} -gt 0 ]] || gitsrc_collect
  # A source's definition depends on its own source or a lower one; local and a project on anything
  src=$(svc_src "$id")
  if ! is_project "$id" && [[ "$src" != "$PCM_LOCAL_SOURCE" ]]; then
    min=$(gitsrc_index "$src")
    (( min != 9999 )) || min=0
  fi
  name="${spec##*/}"
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "$spec" != */* || "${GITSRC_NAMES[$i]}" == "${spec%%/*}" ]] || continue
    # a bare name reaches no inactive source but the service's own (sources.sh, active: false)
    [[ "$spec" == */* || "${GITSRC_ACTIVE[$i]:-true}" == true || "${GITSRC_NAMES[$i]}" == "$src" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    dir="$REPLY/packages/$name"
    [[ -f "$dir/package.yml" ]] || continue
    if (( i >= min )); then return 0; fi
    above="${GITSRC_NAMES[$i]}/$name"
  done
  if [[ -n "$above" ]]; then
    echo "'$spec' is $above, above $src: a dependency is in the service's own source or a lower-priority one"
  elif [[ "$spec" == */* ]] && (( $(gitsrc_index "${spec%%/*}") == 9999 )); then
    echo "'$spec': no source '${spec%%/*}'"
  else
    echo "unknown package '$spec'"
  fi
}

# validate: depends: is a list of package names service $1 may depend on
check_package_deps() {
  local svc="$1" file spec err
  file=$(manifest_file "$svc")
  [[ -f "$file" ]] || return 0
  case "$(yq eval '.depends | tag' "$file" 2>/dev/null)" in
    '!!null') return 0 ;;
    '!!seq') ;;
    *) v_error "$svc" "container.yml: depends: is a list of packages ([nats, core/anfsd])"; return 0 ;;
  esac
  [[ "$(yq eval '[.depends[] | select(tag != "!!str")] | length' "$file")" == 0 ]] ||
    v_error "$svc" "container.yml: depends: lists package names (strings)"
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    err=$(pkg_dep_error "$svc" "$spec")
    [[ -z "$err" ]] || v_error "$svc" "container.yml: depends: $err"
  done < <(manifest_depends "$svc")
  return 0
}

# The installed package layers (source/name) whose by: holds claim $1, one per line
pkg_claimed_by() {
  local json
  json=$(ppm list --json --status=installed,outdated,gone 2>/dev/null) || return 0
  [[ -n "$json" ]] || return 0
  CLAIM="$1" yq -p json -o yaml eval '.[] | select((.by // []) | any_c(. == strenv(CLAIM))) | .package' - <<< "$json" 2>/dev/null || true
}

# Service $1's depends: that no installed layer satisfies (a bare name: any layer of it; source/
# name: that one), one per line; one `ppm list`. No ppm: every one. What validate asks of a file a
# dependency makes (core/nats's reader): missing while the dependency is not installed yet is
# what up's ensure_packages puts right, so not an error (anfs-khyn's run 4: an upgrade validated
# core/ui before core/nats was installed)
pkg_deps_not_installed() {
  local json have spec
  local -a specs=()
  while IFS= read -r spec; do [[ -n "$spec" ]] && specs+=("$spec"); done < <(manifest_depends "$1")
  (( ${#specs[@]} > 0 )) || return 0
  if command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null; then
    json=$(ppm list --json --status=installed,outdated 2>/dev/null) || json=""
  fi
  have=" "
  [[ -z "${json:-}" ]] ||
    have=" $(yq -p json -o yaml eval '.[] | .package' - <<< "$json" 2>/dev/null | paste -sd ' ' -) "
  for spec in "${specs[@]}"; do
    if [[ "$spec" == */* ]]; then [[ "$have" == *" $spec "* ]] || echo "$spec"
    else [[ "$have" == *"/$spec "* ]] || echo "$spec"; fi
  done
}

# Before `up` or `run` starts services $@ (the closure: what they depend on too): each one's
# depends: installed and claimed. One ppm run per service that declares any; none, no ppm. A
# service whose packages are all installed and already claimed by it needs no ppm install: one
# `ppm list` says so. Fails (1) when a name is wrong, ppm is missing or its install fails, so
# nothing starts against a half-installed dependency.
ensure_packages() {
  local id spec err claim have
  local -a specs=() missing=()
  for id in "$@"; do
    specs=()
    while IFS= read -r spec; do [[ -n "$spec" ]] && specs+=("$spec"); done < <(manifest_depends "$id")
    (( ${#specs[@]} > 0 )) || continue
    for spec in "${specs[@]}"; do
      err=$(pkg_dep_error "$id" "$spec")
      [[ -z "$err" ]] || { anfs_warn "not starting $id: container.yml depends: $err"; return 1; }
    done
    command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null ||
      { anfs_warn "not starting $id: it depends on ${specs[*]}, and ppm is not installed (install.sh installs it)"; return 1; }
    claim=$(pkg_claim "$id")
    have=" $(pkg_claimed_by "$claim" | paste -sd ' ' -) "
    missing=()
    for spec in "${specs[@]}"; do
      # a bare name: any layer of it the claim holds; source/name: that layer
      if [[ "$spec" == */* ]]; then
        [[ "$have" == *" $spec "* ]] || missing+=("$spec")
      else
        [[ "$have" == *"/$spec "* ]] || missing+=("$spec")
      fi
    done
    (( ${#missing[@]} > 0 )) || continue
    anfs_info "$id depends on ${specs[*]}: ppm install --if-missing ${missing[*]}"
    ppm install -y --if-missing --by "$claim" "${missing[@]}" ||
      { anfs_warn "not starting $id: installing what it depends on failed (ppm install ${missing[*]})"; return 1; }
  done
  return 0
}

# `pcm remove`: let go of what service $1 asked ppm for. ppm removes each package nobody else
# asks for, and says what it keeps (`keep   core/nats: still asked for by stack:stack/chorus`).
release_packages() {
  local claim
  local -a pkgs=()
  command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null || return 0
  claim=$(pkg_claim "$1")
  mapfile -t pkgs < <(pkg_claimed_by "$claim")
  (( ${#pkgs[@]} > 0 )) || return 0
  ppm remove -y --by "$claim" "${pkgs[@]}" || { anfs_warn "letting go of ${pkgs[*]} for $1 failed (ppm remove --by $claim)"; return 1; }
}

# `pcm implode`: let go of every container's claim, the definitions' or not. One line per
# "claim<TAB>package"
pkg_container_claims() {
  local json
  command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null || return 0
  json=$(ppm list --json --status=installed,outdated,gone 2>/dev/null) || return 0
  [[ -n "$json" ]] || return 0
  yq -p json -o yaml eval '.[] | .package as $p | (.by // [])[] | select(test("^container:")) | . + "	" + $p' - <<< "$json" 2>/dev/null || true
}
