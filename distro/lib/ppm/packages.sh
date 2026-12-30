#!/usr/bin/env bash
# Packages: discovery, dependency resolution, package.yml metadata, install trackers,
# and the list/show/path/deps commands
# Predates the bash floor (5.2), hence no associative arrays; new code need not avoid them

# Packages layer: every source's package of a name is a layer, installed together (resolve.sh's
# _ANFS_RESOLVE_LAYERS, ppm's alone; every other kind's name is its highest-priority resource)
_ANFS_RESOLVE_LAYERS=true

# The semver order outdated is read with (lib/anfs/version.sh): ppm sources it first; a test that
# sources this file alone gets it from the library beside this one (lib/anfs)
if ! declare -F anfs_version_cmp >/dev/null; then
  _ppm_v="${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}/../anfs}/version.sh"
  # shellcheck source=/dev/null
  if [[ -f "$_ppm_v" ]]; then source "$_ppm_v"; fi
  unset _ppm_v
fi

# --- Discovery ---

# Load the package sources unless they are (collect_repos)
_ppm_repos_loaded() {
  [[ "${_ANFS_SRC_KIND:-}" == packages ]] || collect_repos
}

# The directory of package <org>/<pkg>, into REPLY: the one of the organisation's sources that
# holds packages/<pkg>/package.yml. False, REPLY empty, when none does, or when two do (refused: resolve.sh
# warns, naming both). Forks nothing.
# Usage: ppm_pkg_dir_reply <org>/<pkg>
ppm_pkg_dir_reply() {
  local org="${1%%/*}" pkg="${1#*/}" i hit=""
  REPLY=""
  [[ "$1" == */* && -n "$pkg" && "$pkg" != */* ]] || return 1
  _ppm_repos_loaded
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "${ANFS_SRC_NAMES[$i]}" == "$org" && -f "${ANFS_SRC_KDIRS[$i]}/$pkg/package.yml" ]] || continue
    if [[ -n "$hit" ]]; then
      _anfs_dup "$1" "$hit" "$i"
      REPLY=""
      return 1
    fi
    hit="$i" REPLY="${ANFS_SRC_KDIRS[$i]}/$pkg"
  done
  [[ -n "$hit" ]]
}

# True when <arg> names a package by its directory, not its name: a path (/, ., ~) holding a
# package.yml (ppm show and validate take a checkout's package so, anfs-y7xwg)
# Usage: ppm_dir_arg <arg>
ppm_dir_arg() {
  case "$1" in /*|.|./*|..|../*|"~"|"~"/*) ;; *) return 1 ;; esac
  [[ -f "${1/#\~/$HOME}/package.yml" ]]
}

# True when package <org>/<pkg> is gone: one of the organisation's sources holds packages/ and none
# of them has it (one defined twice, refused, is not gone)
# Usage: ppm_pkg_gone <org>/<pkg>
ppm_pkg_gone() {
  local org="${1%%/*}" pkg="${1#*/}" i
  _ppm_repos_loaded
  anfs_is_source "$org" || return 1
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "${ANFS_SRC_NAMES[$i]}" == "$org" && -f "${ANFS_SRC_KDIRS[$i]}/$pkg/package.yml" ]] && return 1
  done
  return 0
}

# The id (<org>/<pkg>) of the package a path is in or under (a package's directory, its
# package.yml, a file of it), into REPLY; false for a path in no package source's packages/
# Usage: ppm_pkg_id_reply <path>
ppm_pkg_id_reply() {
  local i k rest
  REPLY=""
  _ppm_repos_loaded
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    k="${ANFS_SRC_KDIRS[$i]}"
    [[ "$1" == "$k"/?* ]] || continue
    rest="${1#"$k"/}"
    REPLY="${ANFS_SRC_NAMES[$i]}/${rest%%/*}"
    return 0
  done
  return 1
}


# Collect "<org>/<pkg>" names into PACKAGES, in priority order, optionally only those of the
# named organisations (across all of each one's sources; a name two of them define is refused:
# resolve.sh's anfs_list)
# Usage: collect_packages [org...]
collect_packages() {
  local p
  PACKAGES=()
  if [[ $# -eq 0 ]]; then collect_repos; else _ppm_repos_loaded; fi
  while IFS= read -r p; do
    [[ -n "$p" ]] && PACKAGES+=("$p")
  done < <(anfs_list packages "$@")
}

# --- Categories ---
#
# A package joins categories through `categories: [ai, ...]` in its package.yml. A category is
# only metadata: names, layering and depends: never see it. A name is in a category when any of
# its layers says so, so a user repo can add its own packages to a category.

# package.yml of every package in the loaded sources, one path per line, in source order
_package_metas() {
  collect_packages
  local p meta
  for p in "${PACKAGES[@]}"; do
    ppm_pkg_dir_reply "$p" || continue
    meta="$REPLY/package.yml"
    [[ -f "$meta" ]] && echo "$meta"
  done
}

# Evaluate a yq expression over many package.yml files in one call. One malformed file stops yq,
# so on failure fall back to a call per file, skipping and naming the ones yq can't read.
# Usage: _yq_metas <expression> <file>...
_yq_metas() {
  local expr="$1" out meta
  shift
  [[ $# -gt 0 ]] || return 0
  if out=$(yq -N -r "$expr" "$@" 2>/dev/null); then
    [[ -z "$out" ]] || printf '%s\n' "$out"
    return 0
  fi
  for meta in "$@"; do
    yq -N -r "$expr" "$meta" 2>/dev/null || echo "Warning: skipping unreadable $meta" >&2
  done
}

# Every layer ("<org>/<pkg>") that declares a category, in source order
# Usage: category_members <category>
category_members() {
  local metas=() meta
  while IFS= read -r meta; do metas+=("$meta"); done < <(_package_metas)
  # flatten also accepts `categories: ai`
  C="$1" _yq_metas 'select([.categories // []] | flatten | any_c(. == strenv(C))) | filename' \
    "${metas[@]}" | while IFS= read -r meta; do
    ppm_pkg_id_reply "$meta" && printf '%s\n' "$REPLY"
  done
}

# Every category declared in the loaded sources, with the number of packages in it ("<c> <n>",
# by name)
categories_list() {
  local metas=() meta
  while IFS= read -r meta; do metas+=("$meta"); done < <(_package_metas)
  # One count per name, however many layers declare it
  _yq_metas 'filename as $f | [.categories // []] | flatten | .[] | . + " " + ($f | sub(".*/packages/", "") | sub("/package.yml$", ""))' \
    "${metas[@]}" | sort -u | awk '{ n[$1]++ } END { for (c in n) printf "%s %d\n", c, n[c] }' | sort
}

# --- Expansion ---

# Expand the arguments into packages, skipping those this platform doesn't support: a selection
# (anfs-2fev4: a pattern, <org>/, a glob, !<glob>, or the list's --<key> filters) is what `ppm
# list` selects (install: every package, `--all`; remove: what is installed), cli.sh's
# cli_select; "@category" every name in a category. Other arguments pass through as names.
# Sets EXPANDED_PACKAGES array in caller's scope
expand_packages() {
  local verb="$1"; shift
  EXPANDED_PACKAGES=()
  local arg label p wide=false
  local -a named=()
  for arg in "$@"; do
    [[ "$arg" == @?* ]] && continue
    named+=("$arg")
    [[ "$arg" != *[][*?]* && "$arg" != */ && "$arg" != '!'* ]] || wide=true
  done
  (( ${#CLI_FILTER[@]} == 0 )) || wide=true
  # a selection: what the list selects (the names among it are patterns too), then the categories
  if $wide && declare -F cli_select >/dev/null; then
    cli_select "${named[@]}"
    PACKAGES=("${CLI_SELECTED[@]}")
    label="${named[*]}"
    for p in "${!CLI_FILTER[@]}"; do label+="${label:+ }--${p#meta.} ${CLI_FILTER[$p]//$'\n'/,}"; done
    _expand_selected "$verb" "$label" "$label"
  fi
  for arg in "$@"; do
    if [[ "$arg" != @?* ]]; then
      $wide || EXPANDED_PACKAGES+=("$arg")
      continue
    fi
    label="category '${arg#@}'"
    collect_repos
    PACKAGES=()
    while IFS= read -r p; do
      [[ -n "$p" ]] && PACKAGES+=("$p")
    done < <(category_members "${arg#@}" | sed 's|.*/||' | awk '!seen[$0]++')
    [[ ${#PACKAGES[@]} -eq 0 ]] && { anfs_warn "No packages found in $label"; exit 1; }
    _expand_selected "$verb" "$label" "$arg"
  done
}

# PACKAGES (a selection, more than was named) onto EXPANDED_PACKAGES: those this platform supports,
# said, and for install asked first unless -y (remove asks every run: cmd_remove).
# Usage: _expand_selected <verb> <label: what it is> <asked: as typed>
_expand_selected() {
  local verb="$1" label="$2" asked="$3" p dir
  local -a supported=()
  collect_repos
  for p in "${PACKAGES[@]}"; do
    # A category's bare name is judged by its highest-priority layer
    if [[ "$p" == */* ]]; then
      ppm_pkg_dir_reply "$p"
      dir="$REPLY"
    else
      dir=$(find_package_dir "$p") && dir="${dir##*$'\t'}"
    fi
    if meta_supported "$dir"; then
      supported+=("$p")
    else
      ppm_say "Skipping $p: not supported on $(platform)"
    fi
  done
  [[ ${#supported[@]} -gt 0 ]] || { anfs_warn "No packages in $label support $(platform)"; exit 1; }
  PACKAGES=("${supported[@]}")
  if [[ "$verb" == install ]]; then
    ppm_say "About to $verb all packages (${#PACKAGES[@]}) from $label:"
    for p in "${PACKAGES[@]}"; do ppm_say "  $p"; done
    ${dry_run:-false} || anfs_confirm "install $asked installs ${#PACKAGES[@]} packages" "Install them?"
  fi
  EXPANDED_PACKAGES+=("${PACKAGES[@]}")
}

# Find all package directories for a given package specifier
# "<org>/<pkg>" matches only that organisation (whichever of its sources holds it); "pkg" every
# organisation that has it, in source order. Multiple matches are layers: higher-priority layers
# link first and lower layers skip their files.
# Outputs one "repo_index<TAB>org<TAB>pkg_dir" line per match; returns 1 if none
# Optional second arg restricts search to repos at index >= min_index
# (enforces layered dependency rule: repos can only depend on same or lower-priority repos)
# The lookup is anfs's (lib/anfs/resolve.sh), over the sources collect_repos loaded.
# Usage: find_package_dirs <package_spec> [min_index]
find_package_dirs() {
  anfs_find packages "$@"
}

# Find the first (highest-priority) package directory for a given package specifier
# Outputs "repo_index<TAB>org<TAB>pkg_dir" on success
# Usage: find_package_dir <package_spec> [min_index]
find_package_dir() {
  local matches
  matches=$(find_package_dirs "$@") || return 1
  echo "${matches%%$'\n'*}"
}

# --- Dependency graph ---

# Resolve the full dependency tree for a list of packages into, deps first:
#   RESOLVE_ORDER  — "<org>/<pkg>" in install order
#   RESOLVE_DIRS   — parallel array of package directories
# Layers of one name land next to each other, highest priority first, so install() links them
# against one shared skip list (_PPM_SKIP_FILE). The algorithm is anfs's (anfs_resolve in
# lib/anfs/resolve.sh), which wsm uses for spaces too, taking the first match where ppm takes layers.
# Usage: resolve_deps pkg1 [pkg2 ...]
resolve_deps() {
  anfs_resolve packages meta_depends "$@"
  RESOLVE_ORDER=("${ANFS_ORDER[@]}")
  RESOLVE_DIRS=("${ANFS_ORDER_DIRS[@]}")
}

# --- package.yml ---

# Read the depends list from package.yml
# Returns one dependency per line (suitable for while-read loops)
# Usage: meta_depends <package_dir>
meta_depends() {
  local meta="$1/package.yml"
  [[ -f "$meta" ]] || return 0
  yq -r '.depends[]? // ""' "$meta" 2>/dev/null
}

# Read the version from package.yml
# Usage: meta_version <package_dir>
meta_version() {
  local meta="$1/package.yml"
  [[ -f "$meta" ]] || return 0
  yq -r '.version // ""' "$meta" 2>/dev/null
}

# The one line a package says it is for (`description:`), or nothing
# Usage: meta_description <package_dir>
meta_description() {
  local meta="$1/package.yml"
  [[ -f "$meta" ]] || return 0
  yq -r '.description // ""' "$meta" 2>/dev/null
}

# Categories a package declares, one per line
# Usage: meta_categories <package_dir>
meta_categories() {
  local meta="$1/package.yml"
  [[ -f "$meta" ]] || return 0
  yq -r '.categories[]? // ""' "$meta" 2>/dev/null
}

# Platforms a package supports (macos, linux, debian, fedora); nothing means every platform
# Usage: meta_platforms <package_dir>
meta_platforms() {
  local meta="$1/package.yml"
  [[ -f "$meta" ]] || return 0
  yq -r '.platforms[]? // ""' "$meta" 2>/dev/null
}

# True when the package supports this machine; "linux" covers every Linux distro
# Usage: meta_supported <package_dir>
meta_supported() {
  local platforms current p
  platforms=$(meta_platforms "$1")
  [[ -z "$platforms" ]] && return 0
  current=$(platform)
  for p in $platforms; do
    [[ "$p" == "$current" ]] && return 0
    [[ "$p" == "linux" && "$current" != "macos" ]] && return 0
  done
  return 1
}

# Dependencies a package declares for one manager (brew, cask or system), resolved for this platform.
# A list applies on every platform. A map is keyed by platform: the exact platform first, then
# "linux" on any Linux distro. Returns 1 for a system map that names other Linux distros but
# neither this one nor "linux", so callers can fail instead of skipping silently.
# Usage: meta_deps <package_dir> <brew|cask|system>
meta_deps() {
  local meta="$1/package.yml" key="$2" type current
  [[ -f "$meta" ]] || return 0

  type=$(K="$key" yq -r '.[strenv(K)] | type' "$meta" 2>/dev/null)
  case "$type" in
    '!!seq')
      K="$key" yq -r '.[strenv(K)][]' "$meta" 2>/dev/null
      ;;
    '!!map')
      current=$(platform)
      if K="$key" P="$current" yq -e '.[strenv(K)] | has(strenv(P))' "$meta" >/dev/null 2>&1; then
        K="$key" P="$current" yq -r '.[strenv(K)][strenv(P)][]?' "$meta" 2>/dev/null
      elif [[ "$current" != "macos" ]] && K="$key" yq -e '.[strenv(K)] | has("linux")' "$meta" >/dev/null 2>&1; then
        K="$key" yq -r '.[strenv(K)].linux[]?' "$meta" 2>/dev/null
      elif [[ "$key" == "system" && "$current" != "macos" ]] &&
           K="$key" yq -e '.[strenv(K)] | keys | map(select(. != "macos")) | length > 0' "$meta" >/dev/null 2>&1; then
        return 1
      fi
      ;;
  esac
  return 0
}

# --- The keys ppm reads ---
#
# Top-level package.yml keys ppm owns. Any other key makes the package.yml invalid (installer.sh,
# _pkg_key_errors): not installed, and `ppm show` says why.
# `title:` is the package's name for a person, what a choice shows a newcomer (`title: Acme Vault`
# for anfs/acme-vault: anfs setup's password managers); optional, the name otherwise.
# `meta:` is ppm's but ppm never reads it: a free-form map for other packages to read, such as the
# `meta.agent` anfs/psm syncs skills to (each skills-CLI id to its display name), or the
# `meta.ui.plugin` the ui mounts. Put package metadata there, not in a top-level key.
PPM_CORE_KEYS="version author title description depends platforms categories brew cask system meta onboard links files replaces"

# Top-level keys of a package.yml that ppm does not own (each an error), one per line
# Usage: meta_extra_keys <package_dir>
meta_extra_keys() {
  local meta="$1/package.yml" key
  [[ -f "$meta" ]] || return 0
  for key in $(yq -r 'keys | .[]' "$meta" 2>/dev/null); do
    [[ " $PPM_CORE_KEYS " == *" $key "* ]] || echo "$key"
  done
}

# A top-level key ppm does not own (PPM_CORE_KEYS) makes the package.yml invalid, one line each in
# ANFS_MF_ERR: metadata goes under meta:, and a typo is caught rather than ignored. 1 when any.
# Usage: _pkg_key_errors <package_dir>
_pkg_key_errors() {
  local key rc=0
  while IFS= read -r key; do
    [[ -n "$key" ]] || continue
    ANFS_MF_ERR="${ANFS_MF_ERR}unknown key '$key': not a key ppm reads (put metadata under meta:)"$'\n'
    rc=1
  done < <(meta_extra_keys "$1")
  return "$rc"
}

# Add items to a newline-separated list, skipping empty items and duplicates (keeps first-seen order)
# Usage: list=$(_list_add "$list" item...)
_list_add() {
  local list="$1" item
  shift
  for item in "$@"; do
    [[ -n "$item" ]] || continue
    grep -qxF -- "$item" <<< "$list" || list="${list:+$list$'\n'}$item"
  done
  printf '%s' "$list"
}

# --- Install trackers ($_PPM_INSTALLED_DIR/<org>/<pkg>.yml) ---

# Path to a package's tracker file
_tracker_path() {
  echo "$_PPM_INSTALLED_DIR/$1/$2.yml"
}

# A tracker's text, written atomically (lib/anfs/record.sh: temp, fsync, rename), so a reader or a
# crash never meets half a tracker. Plain when the record library is not loaded (a test's subset).
# Usage: _tracker_write <tracker> <text>
_tracker_write() {
  if declare -F anfs_record_write >/dev/null; then anfs_record_write "$1" "$2"
  else mkdir -p "$(dirname "$1")" && printf '%s' "$2" > "$1"; fi
}

# Record a package as installed with its stowed files and the brew formulas and casks ppm
# installed for it. Dependencies recorded by an earlier install are kept, so a later install that
# finds them already present doesn't lose track of who installed them. Who asks for it (by:) is
# what the tracker had (manual when it had none: written before by: existed; the legacy hand read
# as manual) and what this run adds (by.sh's _ppm_by_new: manual, --by's label, dep:<layer>); manual
# when that is nobody. config_only: true when this run is -c and the package was not installed in full before.
# Usage: meta_mark_installed <repo_name> <package_name> <package_dir> <files> [brew_names] [cask_names] [links]
# files are newline-separated (a directory link is one); brew/cask names are whitespace-separated;
# links are the links out of the tree (links: {src}), "<dest>\t<src>" lines
meta_mark_installed() {
  local repo_name="$1" pkg_name="$2" pkg_dir="$3" stowed_files="$4" new_brew="${5:-}" new_cask="${6:-}" links="${7:-}"
  local new_system="${8:-}" new_brought="${9:-}"
  local tracker
  tracker=$(_tracker_path "$repo_name" "$pkg_name")
  local version
  version=$(meta_version "$pkg_dir")
  [[ -z "$version" ]] && version="unknown"

  local timestamp
  timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

  # Read before the tracker is rewritten
  local brew cask system brought upgraded="" by="" had=false was_config=false c
  brew=$(_list_add "$(meta_installed_deps "$repo_name" "$pkg_name" brew)" $new_brew)
  cask=$(_list_add "$(meta_installed_deps "$repo_name" "$pkg_name" cask)" $new_cask)
  system=$(_list_add "$(meta_installed_deps "$repo_name" "$pkg_name" system)" $new_system)
  brought=$(_list_add "$(meta_installed_deps "$repo_name" "$pkg_name" system_brought)" $new_brought)
  if [[ -f "$tracker" ]]; then
    # What ppm upgrade recorded survives the rewrite (upgraded.<kind>.<name>: {version, at})
    upgraded=$(yq -r 'select(.upgraded != null) | {"upgraded": .upgraded}' "$tracker" 2>/dev/null)
    # A tracker with a version was an install; one without (a seed an older ppm's declared-resource
    # handler left; nothing writes one now) is no install of its own
    if yq -e 'has("version")' "$tracker" >/dev/null 2>&1; then
      had=true
      [[ "$(yq -r '.config_only // false' "$tracker" 2>/dev/null)" != true ]] || was_config=true
      by=$(yq -r '(.by // ["manual"]) | map(sub("^hand$"; "manual")) | unique | .[]' "$tracker" 2>/dev/null) || by=manual
      # _PPM_MISSING_BY=none (by.sh): a tracker with no by: is nobody's, not manual
      [[ "${_PPM_MISSING_BY:-manual}" != none ]] || yq -e 'has("by")' "$tracker" >/dev/null 2>&1 || by=""
    else
      by=$(yq -r '(.by // []) | map(sub("^hand$"; "manual")) | unique | .[]' "$tracker" 2>/dev/null) || by=""
    fi
  fi
  ! declare -F _ppm_by_new >/dev/null || by=$(_list_add "$by" $(_ppm_by_new "$repo_name/$pkg_name"))
  [[ -n "$by" ]] || by=manual

  local text
  text="version: $version"$'\n'"installed_at: \"$timestamp\""$'\n'
  text+="by:"$'\n'
  while IFS= read -r c; do
    [[ -z "$c" ]] || text+="  - \"$c\""$'\n'
  done <<< "$by"
  if ${config:-false} && { ! $had || $was_config; }; then
    text+="config_only: true"$'\n'
  fi
  if [[ -n "$stowed_files" ]]; then
    text+="files:"$'\n'
    # double-quoted, so a name YAML reads specially ([, -, *, &, !, #, :, a number) stays a
    # string; trackers written before this, unquoted, still read
    local f
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      f="${f//\\/\\\\}"
      text+="  - \"${f//\"/\\\"}\""$'\n'
    done <<< "$stowed_files"
  fi
  if [[ -n "$links" ]]; then
    text+="links:"$'\n'
    local dest src
    while IFS=$'\t' read -r dest src; do
      [[ -n "$dest" ]] || continue
      dest="${dest//\\/\\\\}" src="${src//\\/\\\\}"
      text+="  - {dest: \"${dest//\"/\\\"}\", src: \"${src//\"/\\\"}\"}"$'\n'
    done <<< "$links"
  fi
  # under a root, the home's links to its files there that another program reads (installer.sh)
  if [[ -n "${STOWED_HOME//$'\n'/}" ]]; then
    text+="home:"$'\n'
    local h
    while IFS= read -r h; do
      [[ -z "$h" ]] || text+="  - \"${h//\"/\\\"}\""$'\n'
    done <<< "$STOWED_HOME"
  fi
  if [[ -n "$brew$cask$system$brought" ]]; then
    text+="installed_deps:"$'\n'
    [[ -z "$brew" ]] || text+="  brew:"$'\n'"$(printf '    - %s\n' $brew)"$'\n'
    [[ -z "$cask" ]] || text+="  cask:"$'\n'"$(printf '    - %s\n' $cask)"$'\n'
    # the system packages an extension's install brought (installer.sh: ppm_extensions)
    [[ -z "$system" ]] || text+="  system:"$'\n'"$(printf '    - %s\n' $system)"$'\n'
    # and what the distro installed with them (system_brought), which the remove takes too
    [[ -z "$brought" ]] || text+="  system_brought:"$'\n'"$(printf '    - %s\n' $brought)"$'\n'
  fi
  [[ -z "$upgraded" ]] || text+="$upgraded"$'\n'

  _tracker_write "$tracker" "$text" || { ppm_fail "could not write $tracker"; return 1; }
}

# Mark an installed package's hooks as failed (anfs-2y2l): its tracker keeps what was placed, so
# remove undoes it, and says why; ppm list's status is then failed, and the next install (a
# dependency, --if-missing, a stack's) does it again rather than leave it as installed. The next
# install that passes writes the tracker anew, without it.
# Usage: meta_mark_failed <repo_name> <package_name> <why>
meta_mark_failed() {
  local tracker out
  tracker=$(_tracker_path "$1" "$2")
  [[ -s "$tracker" ]] || return 0
  out=$(W="$3" yq '.failed = strenv(W)' "$tracker") || return 1
  _tracker_write "$tracker" "$out"$'\n'
}

# Whether a tracker file says its install's hooks failed (a read, not yq: once per package in a
# list)
_tracker_failed() {
  local line
  [[ -f "$1" ]] || return 1
  while IFS= read -r line; do [[ "$line" != failed:* ]] || return 0; done < "$1"
  return 1
}

# Remove the tracker file for a package
# Usage: meta_mark_removed <repo_name> <package_name>
meta_mark_removed() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  rm -f "$tracker"
  # Clean up empty repo directory
  local repo_dir="$_PPM_INSTALLED_DIR/$1"
  [[ -d "$repo_dir" ]] && rmdir "$repo_dir" 2>/dev/null || true
}

# Check if a package is installed (tracker exists)
# Usage: meta_is_installed <repo_name> <package_name>
meta_is_installed() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]]
}

# Get installed version of a package
# Usage: meta_installed_version <repo_name> <package_name>
meta_installed_version() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]] || return 0
  yq -r '.version // ""' "$tracker" 2>/dev/null
}

# Read previously stowed files from tracker
# Usage: meta_installed_files <repo_name> <package_name>
meta_installed_files() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]] || return 0
  yq -r '.files[]? // ""' "$tracker" 2>/dev/null
}

# The links out of the tree a package made (links: {src}), "<dest>\t<src>" per line
# Usage: meta_installed_links <repo_name> <package_name>
meta_installed_links() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]] || return 0
  yq -r '.links[]? | .dest + "\t" + .src' "$tracker" 2>/dev/null
}

# The home's links to a package's files in the root (installer.sh's _ppm_home_places), one per line
meta_installed_home() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]] || return 0
  yq -r '.home[]?' "$tracker" 2>/dev/null
}

# Brew formulas or casks that ppm installed for a package, one per line
# Usage: meta_installed_deps <repo_name> <package_name> <brew|cask|system>
meta_installed_deps() {
  local tracker
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]] || return 0
  M="$3" yq -r '.installed_deps[strenv(M)][]?' "$tracker" 2>/dev/null
}

# Add a file to a package's install tracker (creating the tracker if needed)
_tracker_add_file() {
  local repo="$1" pkg="$2" pkg_dir="$3" rel="$4"
  local tracker out
  tracker=$(_tracker_path "$repo" "$pkg")
  if [[ -f "$tracker" ]]; then
    out=$(F="$rel" yq '.files = ((.files // []) + [strenv(F)] | unique)' "$tracker") || return 1
    _tracker_write "$tracker" "$out"$'\n'
  else
    local STOWED_HOME=""
    meta_mark_installed "$repo" "$pkg" "$pkg_dir" "$(_pkg_links "$pkg_dir")"
  fi
}

# Remove a file from a package's install tracker
_tracker_remove_file() {
  local tracker out
  tracker=$(_tracker_path "$1" "$2")
  [[ -f "$tracker" ]] || return 0
  out=$(F="$3" yq 'del(.files[] | select(. == strenv(F)))' "$tracker") || return 1
  _tracker_write "$tracker" "$out"$'\n'
}

# --- Commands ---

# ppm list: every package of the loaded sources, in their order, then each installed one no source
# has any more (its tracker's: gone). One row each: its name, its status and a version; --json adds
# its description, categories and who asked for it (by). The columns are the command's (cli_cmd
# --table): the patterns, the filters (--status=installed,outdated: what is installed;
# --categories=ai) and --sort are the standard list flags (lib/anfs/table.sh). Inside an
# organisation's folder with ANFS_SCOPE=directory (lib/anfs/scope.sh), only that organisation's
# packages (<org>/<pkg>); --all is every one's.
cmd_list() {
  local pkg line meta_key="${CLI_OPT[meta]:-}" org=""
  local -A PPM_LIST_ABOUT=() PPM_LIST_BY=() PPM_LIST_META=() PPM_LIST_TITLE=() PPM_LIST_METAJ=() seen=()
  _list_about
  _list_by
  collect_packages
  declare -F anfs_scope_org >/dev/null || source "${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}/../anfs}/scope.sh"
  ! anfs_scope_org "${CLI_OPT[all]:-false}" || org="$REPLY"
  # --meta KEY: only the packages that declare it, its value a column of its own on a terminal
  if [[ -n "$meta_key" ]]; then
    [[ "$meta_key" =~ ^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$ ]] ||
      cli_usage_err "--meta is a key under meta:, dotted (ui.plugin), not '$meta_key'"
    _list_meta "$meta_key"
    if [[ -z "${CLI_COLUMNS:-}" ]] && ! anfs_json_on && [[ "${_ANFS_TABLE:-}" != json ]]; then
      CLI_COLUMNS="package,status,version,value"
    fi
  fi
  # What is installed by default (06's L5); --all, a pattern or a filter (--status=, --categories=)
  # adds the rest. --json
  # is every package, always: other tools read it
  local have="" _ANFS_TABLE_EMPTY="${_ANFS_TABLE_EMPTY:-}" _ANFS_TABLE_EMPTY_NEXT="${_ANFS_TABLE_EMPTY_NEXT:-}"
  if ! anfs_json_on && [[ "${_ANFS_TABLE:-}" != json ]] && ! ${CLI_OPT[all]:-false} && ! anfs_list_filtering; then
    have=1 _ANFS_TABLE_EMPTY="no packages installed" _ANFS_TABLE_EMPTY_NEXT="ppm list --all"
  fi
  {
    for pkg in "${PACKAGES[@]}"; do
      seen[$pkg]=1
      [[ -z "$org" || "${pkg%%/*}" == "$org" ]] || continue
      if [[ -n "$have" && ! -f "$_PPM_INSTALLED_DIR/$pkg.yml" ]]; then continue; fi
      [[ -z "$meta_key" || -n "${PPM_LIST_META[$pkg]+set}" ]] || continue
      _list_row "$pkg"
    done
    for pkg in "$_PPM_INSTALLED_DIR"/*/*.yml; do
      [[ -f "$pkg" ]] || continue
      line="${pkg%.yml}"
      line="${line#"$_PPM_INSTALLED_DIR"/}"
      [[ -z "${seen[$line]:-}" ]] || continue
      [[ -z "$org" || "${line%%/*}" == "$org" ]] || continue
      [[ -z "$meta_key" || -n "${PPM_LIST_META[$line]+set}" ]] || continue
      _list_row "$line"
    done
  } | anfs_table
}

# PPM_LIST_BY["<org>/<pkg>"]: who asks for each installed layer, space-separated (by.sh's reading of
# the trackers, one yq call); nothing without by.sh (a test's subset)
_list_by() {
  declare -F _ppm_by_load >/dev/null || return 0
  _ppm_by_load
  local q
  for q in "${!PPM_BY_OF[@]}"; do PPM_LIST_BY[$q]="${PPM_BY_OF[$q]}"; done
}

# PPM_LIST_META["<org>/<pkg>"]: the value of meta.<key> (a dotted path) for every package of the
# loaded sources that declares it: a scalar as it is, a list of scalars space-separated, a map or a
# list of maps (meta: kinds) as JSON. One
# yq call. ppm never reads meta itself: this is for the tools that do (the ui's plugins).
_list_meta() {
  local -a metas=()
  local meta path="" part value
  while IFS= read -r meta; do metas+=("$meta"); done < <(_package_metas)
  for part in ${1//./ }; do path+="[\"$part\"]"; done
  while IFS=$'\t' read -r meta value; do
    ppm_pkg_id_reply "$meta" || continue
    PPM_LIST_META["$REPLY"]="${value#=}"
  done < <(_yq_metas "select(.meta$path != null) | .meta$path as \$v | filename + \"\\t=\" + ((\$v | select(kind == \"scalar\") | tostring) // (\$v | select(kind == \"seq\" and (map(kind == \"scalar\") | all)) | map(tostring) | join(\" \")) // (\$v | @json) | sub(\"[\\t\\n]+\", \" \"))" \
    "${metas[@]}")
}

# ppm category list: each category the loaded sources declare, with its number of names
cmd_category_list() {
  local c n
  collect_repos
  categories_list | while read -r c n; do anfs_row "$c" "$n"; done | anfs_table
}

# PPM_LIST_ABOUT["<org>/<pkg>"]: the package's description and its categories (space-separated),
# joined by $ANFS_US, for every package in the loaded sources: one yq call, not one per row.
# PPM_LIST_TITLE["<org>/<pkg>"]: its title (package.yml's title:, a person's name for it), when it
# has one.
_list_about() {
  local metas=() meta description categories title mj
  while IFS= read -r meta; do metas+=("$meta"); done < <(_package_metas)
  # Each field starts with "=", so an empty one is not folded away by read's tab splitting
  while IFS=$'\t' read -r meta description categories title mj; do
    ppm_pkg_id_reply "$meta" || continue
    PPM_LIST_ABOUT["$REPLY"]="${description#=}$ANFS_US${categories#=}"
    [[ "$title" == "=" || -z "$title" ]] || PPM_LIST_TITLE["$REPLY"]="${title#=}"
    [[ "$mj" == "=" || -z "$mj" ]] || PPM_LIST_METAJ["$REPLY"]="${mj#=}"
  done < <(_yq_metas 'filename + "\t=" + ((.description // "") | tostring | sub("[\t\n]+", " ")) + "\t=" + ([.categories // []] | flatten | join(" ")) + "\t=" + ((.title // "") | tostring | sub("[\t\n]+", " ")) + "\t=" + ((.meta | select(. != null) | @json) // "")' \
    "${metas[@]}")
}

# The state of "<org>/<pkg>" as ppm list says it, into PPM_LS_STATUS, PPM_LS_HAVE (the installed
# version) and PPM_LS_SRC (the source's): installed (the source's version is the tracker's, or not
# newer), outdated (the source's is newer: lib/anfs/version.sh's semver order, so 0.51.0-dev.3 is
# below 0.51.0 and above 0.50.0), failed (its hooks failed: the next install does it
# again), gone (installed, and no source has the package any
# more: ppm remove takes it away from its tracker) or empty (not installed). ppm upgrade asks the
# same (its packages are ppm list --status=outdated's rows).
_list_status() {
  local meta=""
  ! ppm_pkg_dir_reply "$1" 2>/dev/null || meta="$REPLY/package.yml"
  PPM_LS_SRC=$(_installed_version "$meta") PPM_LS_HAVE="" PPM_LS_STATUS=""
  [[ -f "$_PPM_INSTALLED_DIR/$1.yml" ]] || return 0
  PPM_LS_HAVE=$(_installed_version "$_PPM_INSTALLED_DIR/$1.yml")
  if [[ ! -f "$meta" ]]; then
    PPM_LS_STATUS=gone
  elif _tracker_failed "$_PPM_INSTALLED_DIR/$1.yml"; then
    PPM_LS_STATUS=failed
  elif [[ -n "$PPM_LS_SRC" && "$PPM_LS_SRC" != "$PPM_LS_HAVE" && "$PPM_LS_SRC" != "?" \
        && "$(anfs_version_cmp "$PPM_LS_SRC" "$PPM_LS_HAVE")" == 1 ]]; then
    PPM_LS_STATUS=outdated
  else
    PPM_LS_STATUS=installed
  fi
}

# One row of ppm list for "<org>/<pkg>" (_list_status; an empty status is - on a terminal, null in
# JSON); with --meta, its directory (dir). The version is the installed one when installed, else the source's; latest is the
# source's (null: gone).
_list_row() {
  local m="$ANFS_US${PPM_LIST_META[$1]:-}$ANFS_US${PPM_LIST_TITLE[$1]:-}" by="" version dir=""
  # With --meta (cmd_list's meta_key), the package's directory in its source's clone, links
  # followed: a reader joins it to a value that is a path inside the package (anfs/ui's plugins:
  # meta.ui.plugin), never reading the sources itself (anfs-0ha10)
  if [[ -n "${meta_key:-}" ]] && ppm_pkg_dir_reply "$1" 2>/dev/null; then
    dir=$(cd -P -- "$REPLY" 2>/dev/null && pwd) || dir=""
  fi
  m+="$ANFS_US$dir$ANFS_US${PPM_LIST_METAJ[$1]:-}"
  _list_status "$1"
  [[ -z "$PPM_LS_STATUS" ]] || by="${PPM_LIST_BY[$1]:-}"
  version="$PPM_LS_HAVE"
  [[ -n "$version" ]] || version="$PPM_LS_SRC"
  anfs_row "$1" "$PPM_LS_STATUS" "$version" "$PPM_LS_SRC" \
    "${PPM_LIST_ABOUT[$1]:-$ANFS_US}$ANFS_US$by$m"
}

# The version a file (tracker or package.yml) records, or nothing when there is no file
_installed_version() {
  local line
  [[ -f "$1" ]] || return 0
  # Read, not yq: this runs once per package in a list
  while IFS= read -r line; do
    [[ "$line" == version:* ]] || continue
    line="${line#version:}"
    line="${line//[ \"\']/}"
    printf '%s\n' "${line:-?}"
    return 0
  done < "$1"
  echo "?"
}

# show's keys (lib/anfs/detail.sh): ppm list's first (package, status, version: the installed
# one, else the source's; description, categories, by), then the rest. bin/ppm declares them
# with cli_cmd --detail; here too, for a caller that runs cmd_show itself (the tests)
PPM_SHOW_DETAIL="package:Name status version:- description categories[] by[]:Requested_by title \
source_version:Version installed_version:- config_only?:- dependencies[] platforms[] \
scripts[] kinds[name,type,noun,tool,manifest] questions:- \
brew[name,by_ppm?,declared?] cask[name,by_ppm?,declared?] system[] \
placed[path,kind,platforms,state,target] manifest_errors[]:Invalid_package.yml_(not_installed_by_ppm_install) \
upgraded[name,version,manager,at] stowed[]:Stowed_files files[]"
! declare -F anfs_detail_declare >/dev/null || anfs_detail_declare show "$PPM_SHOW_DETAIL" array

# The declared formulas (or casks) of a package, the exception marked: the tracker's
# installed_deps (when installed) is what this install brought in, which ppm remove uninstalls (no
# note); one that was already on the machine is `(not installed by ppm: kept on remove)`. Then
# any installed_deps holds that the package no longer declares, `(no longer declared)`. In
# --json the facts: by_ppm (null when not installed), declared.
# Usage: _show_ppm_marked <key> <label> <declared> <installed by ppm> <installed: true|false>
_show_ppm_marked() {
  local key="$1" label="$2" name
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    if ! $5; then
      anfs_entry --label "$label" "$key" "$name" "" declared=true
    elif grep -qxF -- "$name" <<< "$4"; then
      anfs_entry --label "$label" "$key" "$name" "" by_ppm=true declared=true
    else
      anfs_entry --label "$label" "$key" "$name" "not installed by ppm: kept on remove" by_ppm=false declared=true
    fi
  done <<< "$3"
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    grep -qxF -- "$name" <<< "$3" ||
      anfs_entry --label "$label" "$key" "$name" "no longer declared" by_ppm=true declared=false
  done <<< "$4"
}

# Show package information (lib/anfs/detail.sh): a header (name, description, version, status,
# categories), then a section per list, each after a blank line, who requested it last. Several
# sources with the package: one each (--json: always an array). Several packages: each in turn.
# A directory (a path: /, ., ~; ppm_dir_arg) is that package, a checkout's
# (anfs-y7xwg: what anfs tool validate reads of it): <org>/<name> and its install when it is a
# source's, else its directory and not installed
cmd_show() {
  if [[ $# -eq 0 ]]; then
    anfs_warn "show requires a package name"
    echo "Usage: ppm show [org/]package..."
    exit 1
  fi

  collect_repos

  local pkg matches="" m repo_index repo_name package_dir package_name
  for pkg in "$@"; do
    if ppm_dir_arg "$pkg"; then
      package_dir=$(anfs_canon "${pkg/#\~/$HOME}")
      # - for none: a tab is whitespace to read, two would be one
      repo_name=-
      ! ppm_pkg_id_reply "$package_dir" || repo_name="${REPLY%%/*}"
      matches+="0"$'\t'"$repo_name"$'\t'"$package_dir"$'\n'
      continue
    fi
    m=$(find_package_dirs "$pkg") || anfs_die_next "ppm list --all '${pkg##*/}*'" "package '$pkg' not found$(anfs_explicit_hint "$pkg")"
    matches+="$m"$'\n'
  done
  local files=${CLI_OPT[files]:-false} word
  local -A PPM_LIST_ABOUT=() PPM_LIST_BY=() PPM_LIST_META=() PPM_LIST_TITLE=() PPM_LIST_METAJ=()
  local -a items

  while IFS=$'\t' read -r -u 3 repo_index repo_name package_dir; do
    [[ -n "$package_dir" ]] || continue
    package_name="${package_dir##*/}"
    [[ "$repo_name" != - ]] || repo_name=""
    if [[ -n "$repo_name" ]]; then anfs_field package "$repo_name/$package_name"
    else anfs_field package "$package_dir"
    fi
    anfs_field title "$(yq -r '.title // ""' "$package_dir/package.yml" 2>/dev/null || true)"
    anfs_field description "$(meta_description "$package_dir")"

    local version
    version=$(meta_version "$package_dir")
    anfs_field source_version "$version"

    local installed=false tracker inst_version="" cfg="" config_only=false
    if [[ -n "$repo_name" ]] && meta_is_installed "$repo_name" "$package_name"; then
      installed=true
      tracker=$(_tracker_path "$repo_name" "$package_name")
      inst_version=$(meta_installed_version "$repo_name" "$package_name")
      if [[ "$(yq -r '.config_only // false' "$tracker" 2>/dev/null)" == true ]]; then
        config_only=true
        cfg=", config only (-c): no hooks, no declared software"
      fi
      # the word ppm list gives it (06's L8): installed, outdated
      word=$(_list_row "$repo_name/$package_name" | cut -d"$ANFS_US" -f2)
      anfs_field status "${word:-installed}" "v${inst_version}${cfg}"
      anfs_field version "$inst_version"
      anfs_field installed_version "$inst_version"
      anfs_field config_only "$config_only"
    else
      anfs_field --text "not installed" status ""
      anfs_field version "$version"
    fi

    mapfile -t items < <(meta_categories "$package_dir")
    anfs_items --header categories "${items[@]}"

    mapfile -t items < <(meta_depends "$package_dir")
    anfs_items dependencies "${items[@]}"
    mapfile -t items < <(meta_platforms "$package_dir")
    anfs_items platforms "${items[@]}"
    _show_manifest "$package_dir"

    local manager names label by_ppm=""
    for manager in brew cask system; do
      case "$manager" in
        brew) label="Brew" ;;
        cask) label="Cask" ;;
        system) label="System ($(platform))" ;;
      esac
      if ! names=$(meta_deps "$package_dir" "$manager"); then
        anfs_items --label "$label" --none "none declared for $(platform)" "$manager"
      elif [[ "$manager" == system ]]; then
        mapfile -t items <<< "$names"
        anfs_items --label "$label" system "${items[@]}"
      else
        ! $installed || by_ppm=$(meta_installed_deps "$repo_name" "$package_name" "$manager")
        _show_ppm_marked "$manager" "$label" "$names" "$by_ppm" "$installed"
      fi
    done
    _show_placement "$repo_name" "$package_name" "$package_dir"

    if $installed; then
      # what ppm upgrade brought up to date, and when (upgrade.sh's record)
      local m n v at
      while IFS=$'\t' read -r m n v at; do
        [[ -n "$n" ]] || continue
        anfs_entry --text "$n ${v:-?} ($m, ${at%%T*})" upgraded "$n" "" "version=$v" "manager=$m" "at=$at"
      done < <(yq -r '.upgraded // {} | to_entries[] | .key as $k | .value | to_entries[] |
        [$k, .key, (.value.version // ""), (.value.at // "")] | @tsv' "$tracker" 2>/dev/null)

      if $files; then
        mapfile -t items < <(meta_installed_files "$repo_name" "$package_name" | sed "/./s|^|$_PPM_ROOT/|")
        anfs_items stowed "${items[@]}"
      fi

      if declare -F _ppm_by >/dev/null; then
        mapfile -t items < <(_ppm_by "$repo_name" "$package_name")
        anfs_items by "${items[@]}"
      fi
    fi

    # --files: the package's own files, under its directory
    if $files && [[ -d "$package_dir/home" ]]; then
      mapfile -t items < <(cd "$package_dir" && find home -type f | LC_ALL=C sort)
      anfs_items files "${items[@]}"
    fi
    anfs_detail
  done 3<<< "$matches"
  anfs_detail_end
}

# What package <dir>'s package.yml says for those who check it (anfs tool validate, anfs-y7xwg):
# scripts (meta.scripts: executables that are not tools), kinds (meta.kinds' maps, the defaults
# filled in: class resource, noun the name less its s, tool the package's name, manifest
# <noun>.yml for a resource, else -; the class said as type, a word the SDKs keep: class is not)
# and, in --json only, questions (onboard's, as written)
# Usage: _show_manifest <package_dir>
_show_manifest() {
  local meta="$1/package.yml" name class noun tool manifest q
  local -a items=()
  [[ -f "$meta" ]] || return 0
  mapfile -t items < <(yq -r '(.meta.scripts // [])[]' "$meta" 2>/dev/null)
  anfs_items scripts "${items[@]}"
  while IFS=$'\t' read -r name class noun tool manifest; do
    [[ -n "$name" ]] || continue
    anfs_entry kinds "$name" "$class$([[ "$manifest" == - ]] || echo ", $manifest")" "type=$class" "noun=$noun" "tool=$tool" \
      "manifest=$manifest"
  done < <(P="${1##*/}" yq -r '[.meta.kinds // []] | flatten | .[] | select(tag == "!!map")
    | (.class // "resource") as $c | (.noun // ((.name // "") | sub("s$"; ""))) as $n
    | [(.name // ""), $c, $n, (.tool // strenv(P)), (.manifest // (if $c == "resource" then $n + ".yml" else "-" end))] | @tsv' \
    "$meta" 2>/dev/null)
  q=$(yq -o json -I0 '[.onboard.steps[]?.questions[]?]' "$meta" 2>/dev/null) || q=""
  [[ -z "$q" || "$q" == "[]" ]] || anfs_block questions "$q" --json
}

# What a package's links: and files: say (lib/anfs/manifest.sh), each entry with its platforms and,
# when the package is installed, its state here; or why the manifest is invalid. --json: path
# (whole), kind (link, copy), platforms, state, target (a src: link's)
# Usage: _show_placement <repo> <package> <package_dir>
_show_placement() {
  local repo="$1" pkg="$2" dir="$3" rows kind p dest plats line label state installed=false how
  [[ -f "$dir/package.yml" ]] || return 0
  rows=$(anfs_manifest_read "$dir/package.yml")
  [[ -z "$repo" ]] || ! meta_is_installed "$repo" "$pkg" || installed=true
  local plan_rc=0
  if [[ -n "$rows" ]]; then anfs_manifest_plan "$rows" "$dir/home" "$(platform)" || plan_rc=$?; else ANFS_MF_ERR=""; fi
  _pkg_key_errors "$dir" || plan_rc=2
  (( plan_rc != 0 )) || [[ -n "$rows" ]] || return 0
  if (( plan_rc != 0 )); then
    local -a errs=()
    while IFS= read -r line; do [[ -z "$line" ]] || errs+=("$line"); done <<< "$ANFS_MF_ERR"
    anfs_items manifest_errors "${errs[@]}"
    return 0
  fi
  local tab=$'\t'
  while IFS= read -r line; do
    line="${line#*$tab}"
    kind="${line%%$tab*}" line="${line#*$tab}"
    p="${line%%$tab*}" line="${line#*$tab}"
    dest="${line%%$tab*}" plats="${line#*$tab}"
    state="" how=link
    case "$kind" in
      dir) label="link  ~/$p/ (one link)" ;;
      path) label="link  ~/$p" ;;
      src) label="link  ~/${dest:-${p##*/}} -> $p" ;;
      file) label="copy  ~/$p" how=copy ;;
      *) continue ;;
    esac
    if [[ -n "$plats" ]] && ! anfs_manifest_match "$(platform)" "$plats"; then
      state="off here"
    elif $installed; then
      case "$kind" in
        dir|path)
          if [[ "$kind" == dir || ! -d "$dir/home/$p" ]]; then
            state=$(anfs_link_check "$dir/home" "$_PPM_ROOT" <(echo "$p") | cut -f1)
          fi
          ;;
        file) state=$(anfs_files_plan "$dir/home" "$_PPM_ROOT" <(echo "$p") 2>/dev/null | cut -f1) || true ;;
      esac
    fi
    if [[ "$kind" == src ]]; then
      anfs_entry --text "$label${plats:+  [$plats]}" placed "$_PPM_ROOT/${dest:-${p##*/}}" "$state" \
        kind=link "platforms=$plats" "state=$state" "target=$p"
    else
      anfs_entry --text "$label${plats:+  [$plats]}" placed "$_PPM_ROOT/$p" "$state" \
        "kind=$how" "platforms=$plats" "state=$state"
    fi
  done <<< "$rows"
  # src: entries wrong on their own: skipped by install
  while IFS=$'\t' read -r dest p line; do
    [[ -n "$dest" ]] || continue
    anfs_entry --text "$_PPM_ROOT_DISP/$dest: invalid, skipped ($line; src: $p)" placed "$_PPM_ROOT/$dest" "" \
      kind=link state=invalid "target=$p"
  done <<< "$ANFS_MF_INVALID"
  # links out of the tree, their state from the plan's own expansion
  if $installed && [[ -n "$ANFS_MF_SRCS" ]]; then
    while IFS=$'\t' read -r dest p; do
      [[ -n "$dest" ]] || continue
      state=$(anfs_link_src_state "$_PPM_ROOT/$dest" "$p")
      anfs_entry --text "$_PPM_ROOT_DISP/$dest: $state" placed "$_PPM_ROOT/$dest" "" kind=link "state=$state" "target=$p"
    done <<< "$ANFS_MF_SRCS"
  fi
}

# Output the path to a package directory (the highest-priority layer); none: the sources'
# directory, where ppm cd goes with no package
cmd_path() {
  local verbose=${CLI_OPT[all]:-false}

  if [[ $# -eq 0 ]]; then
    printf '%s\n' "$_ANFS_SOURCES_DIR"
    return 0
  fi

  collect_repos

  local pkg="$1" matches repo_index repo_name package_dir
  matches=$(find_package_dirs "$pkg") || anfs_die_next "ppm list --all '${pkg##*/}*'" "package '$pkg' not found$(anfs_explicit_hint "$pkg")"

  if $verbose && [[ "$matches" == *$'\n'* ]]; then
    echo "Warning: package '$pkg' found in more than one organisation, using the first:" >&2
    while IFS=$'\t' read -r repo_index repo_name package_dir; do
      echo "  $repo_name/${pkg##*/}" >&2
    done <<< "$matches"
  fi

  matches="${matches%%$'\n'*}"
  echo "${matches##*$'\t'}"
}

# Show resolved dependency tree without installing
cmd_dependency_list() {
  if [[ $# -eq 0 ]]; then
    echo "Usage: ppm dependency list <package> [package...]"
    exit 1
  fi

  collect_repos
  resolve_deps "$@"

  echo "Install order (${#RESOLVE_ORDER[@]} packages):"
  for pkg in "${RESOLVE_ORDER[@]}"; do
    echo "  $pkg"
  done
}
