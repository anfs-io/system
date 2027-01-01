#!/usr/bin/env bash
# pcm library: container.yml's depends:, the packages a service needs on the host (anfs/ui: the
# bus, nats and anfsd). Packages declare depends: in package.yml; a container declares it the same
# way, and pcm has ppm install them before the service starts, on every route that starts it
# (pcm up, install, run; anfs install of a stack, which runs pcm install):
#
#   depends: [nats, anfsd]      bare (every layer, as ppm's depends:) or source/name
#
# The dependency rule ("Source Precedence"): a name resolves in the service's own source or a
# lower-priority one; a local resource (or a project's) may depend on anything. A checkout's
# container (pcm validate DIR, the pre-commit hook) finds one in its own checkout first, so a
# package new on the same branch is no second merge (report f2034728).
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

# True when service $1 is a checkout's container (<root>/containers/<name>: pcm validate DIR,
# pcm_v_dirs) and that checkout has package $2 (<root>/packages/$2/package.yml): the repository or
# worktree holding the container, so a package new on its branch is found before it is merged.
# In a staged tree (--staged, the pre-commit hook) the repository's index holds it, with --at that
# commit: what the commit will have, not the work tree. A source's resource: false (its source's
# packages are the sources' own). Usage: pkg_in_checkout <id> <name>
pkg_in_checkout() {
  local dir="${_pcm_v_dir[$1]:-}" root rel
  [[ -n "$dir" && "${dir%/*}" == */containers ]] || return 1
  root="${dir%/*/*}"
  if [[ -n "${_ANFS_VALIDATE_TREE:-}" && ( "$root" == "$_ANFS_VALIDATE_TREE" || "$root" == "$_ANFS_VALIDATE_TREE"/* ) ]]; then
    rel="${root#"$_ANFS_VALIDATE_TREE"}" rel="${rel#/}"
    git -C "$ANFS_VALIDATE_REAL" cat-file -e "${CLI_OPT[at]:-}:${rel:+$rel/}packages/$2/package.yml" 2>/dev/null
    return
  fi
  [[ -f "$root/packages/$2/package.yml" ]]
}

# Why depends: entry $2 of service $1 does not name a package it may depend on; nothing when it
# does. Usage: err=$(pkg_dep_error <id> <spec>)
pkg_dep_error() {
  local id="$1" spec="$2" src name min=0 i dir above=""
  if [[ ! "$spec" =~ ^([A-Za-z0-9._-]+/)?[A-Za-z0-9._@+-]+$ ]]; then
    echo "'$spec' is not a package name (name or source/name)"
    return 0
  fi
  [[ ${#GITSRC_NAMES[@]} -gt 0 ]] || gitsrc_collect
  # A source's resource depends on its own organisation or a lower one; local and a project on
  # anything. An organisation's sources are one namespace: its first source's index is its own.
  src=$(svc_src "$id")
  local org known=false
  if ! is_project "$id" && [[ "$src" != "$PCM_LOCAL_SOURCE" ]]; then
    min=9999
    for i in "${!GITSRC_NAMES[@]}"; do
      [[ "${GITSRC_ORGS[$i]}" == "$src" ]] || continue
      min="$i"
      break
    done
    (( min != 9999 )) || min=0
  fi
  name="${spec##*/}"
  # a checkout's container (pcm validate DIR, the pre-commit hook's staged tree) finds a package in
  # its own checkout first, as its services resolve there (pcm_v_dirs): one new on its branch is
  # its own. source/name too, when the organisation is one (else: no organisation, below)
  if pkg_in_checkout "$id" "$name"; then
    [[ "$spec" == */* ]] || return 0
    for org in "${GITSRC_ORGS[@]}"; do [[ "$org" != "${spec%%/*}" ]] || return 0; done
  fi
  for i in "${!GITSRC_NAMES[@]}"; do
    org="${GITSRC_ORGS[$i]}"
    [[ "$spec" != */* || "$org" == "${spec%%/*}" ]] || continue
    known=true
    # a bare name reaches no explicit source but the service's own organisation's (sources.sh,
    # resolve: explicit)
    [[ "$spec" == */* || "${GITSRC_RESOLVE[$i]:-auto}" == auto || "$org" == "$src" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    dir="$REPLY/packages/$name"
    [[ -f "$dir/package.yml" ]] || continue
    if (( i >= min )) || [[ "$org" == "$src" ]]; then return 0; fi
    above="$org/$name"
  done
  if [[ -n "$above" ]]; then
    echo "'$spec' is $above, above $src: a dependency is in the service's own organisation or a lower-priority one"
  elif [[ "$spec" == */* ]] && ! $known; then
    echo "'$spec': no organisation '${spec%%/*}' (anfs source list)"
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
    *) v_error "$svc" "container.yml: depends: is a list of packages ([nats, anfs/anfsd])"; return 0 ;;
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
# dependency makes (anfs/nats's reader): missing while the dependency is not installed yet is
# what up's ensure_packages puts right, so not an error (anfs-khyn's run 4: an upgrade validated
# anfs/ui before anfs/nats was installed)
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
    if $PCM_PLAN; then
      # -n: ppm's own plan for them (ppm install -n)
      pcm_plan install "${missing[*]} for $id (its container.yml depends: on ${specs[*]}; claimed $claim): ppm's plan:"
      ppm install -n --if-missing --by "$claim" "${missing[@]}" || true
      continue
    fi
    anfs_info "$id depends on ${specs[*]}: ppm install --if-missing ${missing[*]}"
    ppm install -y --if-missing --by "$claim" "${missing[@]}" ||
      { anfs_warn "not starting $id: installing what it depends on failed (ppm install ${missing[*]})"; return 1; }
  done
  return 0
}

# `pcm remove`: let go of what service $1 asked ppm for. ppm removes each package nobody else
# asks for, and says what it keeps (`keep   anfs/nats: still asked for by stack:anfs/bus`).
release_packages() {
  local claim
  local -a pkgs=()
  command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null || return 0
  claim=$(pkg_claim "$1")
  mapfile -t pkgs < <(pkg_claimed_by "$claim")
  (( ${#pkgs[@]} > 0 )) || return 0
  ppm remove -y --by "$claim" "${pkgs[@]}" || { anfs_warn "letting go of ${pkgs[*]} for $1 failed (ppm remove --by $claim)"; return 1; }
}

# `pcm remove -n`: ppm's plan for letting go of what service $1 asked it for (ppm remove -n: each
# package, its links, the software that goes and what brew's autoremove would take)
release_packages_plan() {
  local claim
  local -a pkgs=()
  command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null || return 0
  claim=$(pkg_claim "$1")
  mapfile -t pkgs < <(pkg_claimed_by "$claim")
  (( ${#pkgs[@]} > 0 )) || return 0
  ppm remove -n --by "$claim" "${pkgs[@]}" || true
}

# `pcm implode`: let go of every container's claim, the resources' or not. One line per
# "claim<TAB>package"
pkg_container_claims() {
  local json
  command -v ppm >/dev/null 2>&1 || declare -F ppm >/dev/null || return 0
  json=$(ppm list --json --status=installed,outdated,gone 2>/dev/null) || return 0
  [[ -n "$json" ]] || return 0
  yq -p json -o yaml eval '.[] | .package as $p | (.by // [])[] | select(test("^container:")) | . + "	" + $p' - <<< "$json" 2>/dev/null || true
}
