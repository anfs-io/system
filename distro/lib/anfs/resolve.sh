#!/usr/bin/env bash
# anfs: the one lookup library — finding a kind's resources across a tool's origins, resolving a
# name to one (or, for ppm, to every layer), and ordering them by their dependencies
#
# A resource is a directory <origin>/<name>/: a source's <dir>/ (packages, containers,
# machines, images, skills, spaces, stacks: a kind, a top-level directory) or the tool's own local
# directory (pcm's $PCM_CONTAINERS_HOME, pmm's machines and images), which comes first. Every tool
# names them the same three ways:
#
#   name           the highest-priority origin that has it; the others are shadowed
#                  (ppm alone, ANFS_RESOLVE_LAYERS=true: every origin that has it, each a layer).
#                  resolve: auto sources only: an explicit one (resolve: explicit in the source
#                  lists, sources.sh) is passed over, so nothing of it is reached, nor layered, by
#                  a bare name; but a bare dependency of one of its own resources is found in it too
#   source/name    that origin only (an explicit one too)
#   source/        every resource of the kind in that origin
#
# The rule, for every kind:
#   1. the tool's local origin first, when it has one, then the sources in priority order
#      (sources.sh: gitsrc_collect); only the sources holding <dir>/ count;
#   2. the same name in two origins: the higher wins (ppm's layering is ppm's alone);
#   3. a dependency resolves in the dependent's origin or a lower one, bare or qualified.
# Positions in the filtered list (index 0 the highest) are what 2 and 3 compare.
#
# An origin is an organisation (anfs-t0r8s, option C): its name is the organisation's name, the
# namespace of a full name (anfs/pcm), and it has one entry per source of it (its default source anfs,
# then the others, sources.sh's order). A source never appears in an address: <org>/<name>
# is looked up across all the organisation's sources, and a name two of them define is refused,
# with a warning naming both. For a kind whose names are paths (spaces, ANFS_NAME_NEST), a source
# other than the default mounts at its label: lgat's marketing source serves lgat/marketing/...;
# a path of the default source's under another source's label is not served (warned).
#
#   anfs_sources <dir> [<local name> <local dir>]
#       ANFS_SRC_NAMES  each entry's origin, its organisation's name (the local one first; an
#                       organisation with two sources holding <dir>/ has two entries)
#       ANFS_SRC_SOURCES each entry's source id (sources.sh: <org>/<label>; the local: its name)
#       ANFS_SRC_MOUNTS each entry's mount, for a kind whose names are paths: a source's
#                       label (not the default source's), else empty
#       ANFS_SRC_DIRS   each source's root (empty for the local origin)
#       ANFS_SRC_KDIRS  each origin's directory of the kind, holding <name>/
#       ANFS_SRC_RESOLVE auto or explicit: whether a bare name reaches it (the local origin: auto)
#   anfs_catalog <dir> <marker> <local name> <local dir> [<old dir>]
#       anfs_sources with a local origin, and the file a resource holds (ANFS_RESOLVE_MARKER):
#       pcm (containers, compose.yml), pmm (machines, machine.yml; images, image.yml). <old dir>:
#       where a source kept the kind before (pmm's machines/images), read for one release when
#       the source has no <dir>/, with a warning (ANFS_SRC_OLD_DIR; once per source and process)
#   anfs_find <dir> <spec> [min [own]]  every match: "index<TAB>origin<TAB>dir" lines
#   anfs_id <spec> [min]              the id (origin/name) a spec names: the first match
#   anfs_explicit_ids <name>          the ids a bare name has in the explicit sources
#   anfs_explicit_hint <spec>         for a "not found": the explicit sources that have it
#   anfs_source_index <origin>        its index; 9999 for none
#   anfs_source_kdir <origin>         its directory of the kind; 1 for none
#   anfs_dir <id>                     a resource's directory
#   anfs_list <dir> [origin...]       every resource as origin/name, shadowed ones included
#   anfs_ids, anfs_effective_ids      every id; the one each bare name resolves to (auto only)
#   anfs_resolve <dir> <deps_fn> <spec>...   dependency order (below)
#
# Completion (what cli.sh asks a tool's complete_<kind> on a tab press), from anfs_list's walk, so
# the layout lives here alone; file names only, the source lists' view kept between tab presses
# (sources.sh's GITSRC_VIEW_FILE):
#   anfs_complete_load <dir> [<marker> [<local name> <local dir> [<old dir>]]]
#                                     load the kind: anfs_catalog with a local origin, else
#                                     anfs_sources (ANFS_SRC_KDIRS: where a tool reads a file
#                                     beside the kind's resources, pmm's sizes.yml)
#   anfs_complete_kind <same>         load it and print anfs_complete_ids
#   anfs_complete_ids                 the kind loaded: <name> once for each a bare name reaches
#                                     (an auto organisation's), then <org>/<name> for each
#                                     resource (the local origin's by name only)
#   anfs_complete_origins             <org>/ for each organisation holding the kind (install's
#                                     every-resource-of-it)
#   anfs_complete_sources             each source checked out, by its id: <org> for an
#                                     organisation's default source, <org>/<label> for any other
#   anfs_complete_scoped              ids on stdin, each once, and with them the bare name each
#                                     is reached by from where you are (scope.sh's anfs_scope_name
#                                     walk, ANFS_SCOPE=directory: its last segment when it is a
#                                     level of the walk or a child of one; marketing for
#                                     anfs/marketing in ~/spaces/anfs and in ~/spaces/anfs/marketing,
#                                     web for anfs/web there); a prefix (ending in /) is not one
#
# One kind per process at a time: anfs_sources sets what the others read. A tool with two kinds
# (pmm) loads one, uses it, then loads the other.
#
# ANFS_RESOLVE_MARKER names a file a resource must hold (compose.yml, image.yml, space.yml), so
# a plain directory (a directory on the way to a nested space, an old machines/images beside the
# machines) is not one. ANFS_NAME_NEST=true is for a kind whose names nest to any depth (wsm's
# spaces); otherwise a name is one path segment.
#
# Requires sources.sh (and log.sh for anfs_warn). Functions only; written for the bash floor
# (5.2, see bash.sh).

# What anfs_sources filled last (see the header)
ANFS_SRC_NAMES=() ANFS_SRC_SOURCES=() ANFS_SRC_MOUNTS=() ANFS_SRC_DIRS=() ANFS_SRC_KDIRS=() ANFS_SRC_RESOLVE=() ANFS_SRC_KIND=""
declare -gA _ANFS_DUP_SAID=()
# anfs_catalog's <old dir> (empty: none), and the sources already warned about it
ANFS_SRC_OLD_DIR=""
declare -gA _ANFS_SRC_OLD_SAID=()

# The word for one resource of a kind, for messages
anfs_kind() {
  case "$1" in
    packages) echo package ;;
    containers) echo container ;;
    machines) echo machine ;;
    skills) echo skill ;;
    spaces) echo space ;;
    releases) echo release ;;
    devices) echo device ;;
    blueprints) echo blueprint ;;
    targets) echo target ;;
    agents) echo agent ;;
    *) echo "$1" ;;
  esac
}

# The file a resource of a kind `anfs catalog list` reads holds (paths.sh's ANFS_CATALOG_LISTED:
# the kinds no core tool owns, and agm's agents), into REPLY; 1 for another kind. The tool outside core that applies the kind declares it to
# resource.sh with it: anfs_kind_marker blueprints && anfs_res_type blueprints "$REPLY" <tool>
anfs_kind_marker() {
  case "$1" in
    blueprints) REPLY=blueprint.yml ;;
    targets) REPLY=target.yml ;;
    agents) REPLY=agent.yml ;;
    *) REPLY=""; return 1 ;;
  esac
}

# Fill ANFS_SRC_NAMES, ANFS_SRC_DIRS and ANFS_SRC_KDIRS with the local origin, when given, then
# the sources holding <dir>/, in priority order. An organisation named as the local origin is ignored.
# Usage: anfs_sources <dir> [<local name> <local dir>]
anfs_sources() {
  local tld="$1" local_name="${2:-}" local_dir="${3:-}" i name dir kdir org
  ANFS_SRC_NAMES=() ANFS_SRC_SOURCES=() ANFS_SRC_MOUNTS=() ANFS_SRC_DIRS=() ANFS_SRC_KDIRS=() ANFS_SRC_RESOLVE=() ANFS_SRC_KIND="$tld"
  if [[ -n "$local_name" ]]; then
    ANFS_SRC_NAMES+=("$local_name") ANFS_SRC_SOURCES+=("$local_name") ANFS_SRC_MOUNTS+=("")
    ANFS_SRC_DIRS+=("") ANFS_SRC_KDIRS+=("$local_dir") ANFS_SRC_RESOLVE+=(auto)
  fi
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}" org="${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}"
    gitsrc_dir_reply "$name"
    dir="$REPLY"
    kdir="$dir/$tld"
    if [[ -n "$ANFS_SRC_OLD_DIR" && -d "$dir/$ANFS_SRC_OLD_DIR" ]]; then
      if [[ ! -d "$kdir" ]]; then
        kdir="$dir/$ANFS_SRC_OLD_DIR"
        _anfs_src_old_said "$name" "$name: $ANFS_SRC_OLD_DIR/ is deprecated, read for one release: move it to $tld/ (cd ${dir/#"$HOME"/\~} && git mv $ANFS_SRC_OLD_DIR $tld)"
      else
        _anfs_src_old_said "$name" "$name: $ANFS_SRC_OLD_DIR/ is not read beside $tld/: move what it holds into $tld/"
      fi
    fi
    [[ -d "$kdir" ]] || continue
    if [[ -n "$local_name" && "$org" == "$local_name" ]]; then
      anfs_warn "ignoring the organisation '$org': its label is reserved for $local_dir"
      continue
    fi
    ANFS_SRC_NAMES+=("$org") ANFS_SRC_SOURCES+=("$name") ANFS_SRC_DIRS+=("$dir") ANFS_SRC_KDIRS+=("$kdir")
    if [[ "${name#*/}" != "$GITSRC_DEFAULT_DIR" ]]; then ANFS_SRC_MOUNTS+=("${name#*/}"); else ANFS_SRC_MOUNTS+=(""); fi
    ANFS_SRC_RESOLVE+=("${GITSRC_RESOLVE[$i]:-auto}")
  done
}

# anfs_sources with a local origin, for a kind whose resources hold <marker>; <old dir>: where
# a source kept them before, read when it has no <dir>/ (deprecated: a warning, once)
# Usage: anfs_catalog <dir> <marker> <local name> <local dir> [<old dir>]
anfs_catalog() {
  ANFS_RESOLVE_MARKER="$2" ANFS_SRC_OLD_DIR="${5:-}"
  anfs_sources "$1" "$3" "$4"
  ANFS_SRC_OLD_DIR=""
}

# Warn about a source's old directory once per process (stderr; ANFS_SRC_OLD_QUIET=1: not at all)
_anfs_src_old_said() {
  [[ -z "${_ANFS_SRC_OLD_SAID[$1]:-}" ]] || return 0
  _ANFS_SRC_OLD_SAID[$1]=1
  [[ "${ANFS_SRC_OLD_QUIET:-}" == 1 ]] || anfs_warn "$2"
}

# True when <name> is a source holding <dir>/ (call anfs_sources first)
# Usage: anfs_is_source <name>
anfs_is_source() {
  local n
  for n in "${ANFS_SRC_NAMES[@]}"; do
    [[ "$n" == "$1" ]] && return 0
  done
  return 1
}

# Every resource of the kind as origin/name, in priority order, shadowed ones included,
# optionally only from the named origins (call anfs_sources first). A name two of an
# organisation's sources define is left out (refused: _anfs_dup); a path of a default source's
# under one of its other sources' names too.
# Usage: anfs_list <dir> [origin...]
anfs_list() {
  local i name want entry base pre marker="${ANFS_RESOLVE_MARKER:-}" nest="${ANFS_NAME_NEST:-false}"
  local -A first=() dup=()
  local -a ids=()
  shift
  want=" $* "
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    name="${ANFS_SRC_NAMES[$i]}"
    [[ $# -eq 0 || "$want" == *" $name "* ]] || continue
    pre=""
    [[ "$nest" != true || -z "${ANFS_SRC_MOUNTS[$i]:-}" ]] || pre="${ANFS_SRC_MOUNTS[$i]}/"
    for entry in "${ANFS_SRC_KDIRS[$i]}"/*/; do
      [[ -d "$entry" ]] || continue
      [[ -z "$marker" || -f "$entry$marker" ]] || continue
      base="${entry%/}" base="${base##*/}"
      if [[ "$nest" == true && -z "$pre" ]] && _anfs_mounted "$name" "$base" "$i"; then continue; fi
      if [[ -n "${first[$name/$pre$base]+x}" ]]; then
        _anfs_dup "$name/$pre$base" "${first[$name/$pre$base]}" "$i"
        dup[$name/$pre$base]=1
        continue
      fi
      first[$name/$pre$base]="$i"
      ids+=("$name/$pre$base")
    done
  done
  for entry in ${ids[@]+"${ids[@]}"}; do
    [[ -n "${dup[$entry]:-}" ]] || echo "$entry"
  done
  return 0
}

# True when organisation <org> has a source other than the default mounted at <segment> (other than entry
# <i>): a default source's path under it is not served, with a warning once
_anfs_mounted() {
  local j
  for j in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "$j" != "$3" && "${ANFS_SRC_NAMES[$j]}" == "$1" && "${ANFS_SRC_MOUNTS[$j]:-}" == "$2" ]] || continue
    if [[ -z "${_ANFS_DUP_SAID[mount:$1/$2]:-}" ]]; then
      _ANFS_DUP_SAID[mount:$1/$2]=1
      anfs_warn "$1/$2: the source ${ANFS_SRC_SOURCES[$j]} is mounted there, so ${ANFS_SRC_SOURCES[$3]}'s $(anfs_kind "$ANFS_SRC_KIND") $2 is not served (another source's label may not be a $(anfs_kind "$ANFS_SRC_KIND") of the default source's)"
    fi
    return 0
  done
  return 1
}

# <id> defined by two of its organisation's sources (entries <i> and <j>): refused, with a warning
# naming both, once per process
_anfs_dup() {
  [[ -z "${_ANFS_DUP_SAID[$1]:-}" ]] || return 0
  _ANFS_DUP_SAID[$1]=1
  anfs_warn "$(anfs_kind "$ANFS_SRC_KIND") $1 is defined by two of ${1%%/*}'s sources, ${ANFS_SRC_SOURCES[$2]} and ${ANFS_SRC_SOURCES[$3]}: refused until one of them drops it"
}

# Every id, then the one each bare name resolves to (the first in priority order, of the auto
# origins)
anfs_ids() { anfs_list "$ANFS_SRC_KIND"; }
anfs_effective_ids() {
  local id i
  local -A seen=() off=()
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "${ANFS_SRC_RESOLVE[$i]:-auto}" == auto ]] || off[${ANFS_SRC_NAMES[$i]}]=1
  done
  while IFS= read -r id; do
    [[ -z "${off[${id%%/*}]:-}" ]] || continue
    [[ -z "${seen[${id#*/}]:-}" ]] || continue
    seen[${id#*/}]=1
    echo "$id"
  done < <(anfs_list "$ANFS_SRC_KIND")
}

# An origin's priority index (0 is the highest), or 9999 for none
anfs_source_index() {
  local i
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "${ANFS_SRC_NAMES[$i]}" == "$1" ]] && { echo "$i"; return 0; }
  done
  echo 9999
}

# An origin's directory of the kind; 1 for none
anfs_source_kdir() {
  local i
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "${ANFS_SRC_NAMES[$i]}" == "$1" ]] && { echo "${ANFS_SRC_KDIRS[$i]}"; return 0; }
  done
  return 1
}

# A resource's directory, from its id (origin/name): the one of the organisation's sources that
# has it; 1 for none
anfs_dir() {
  local m
  m=$(anfs_find "$ANFS_SRC_KIND" "$1" 0 -2 2>/dev/null) || return 1
  m="${m%%$'\n'*}"
  echo "${m##*$'\t'}"
}

# Split a spec into _ANFS_SRC (empty when unqualified) and _ANFS_NAME. A name is one path segment,
# so a spec with a / is source-qualified. ANFS_NAME_NEST=true is for a kind whose names nest to
# any depth (spaces: lgat/tech/web): the first segment is the source when it is one
# (anfs_is_source), and the rest, possibly empty, is the name; otherwise the whole spec is a name.
_anfs_split() {
  local spec="$1"
  if [[ "${ANFS_NAME_NEST:-false}" == true ]]; then
    if anfs_is_source "${spec%%/*}"; then
      _ANFS_SRC="${spec%%/*}" _ANFS_NAME=""
      [[ "$spec" != */* ]] || _ANFS_NAME="${spec#*/}"
    else
      _ANFS_SRC="" _ANFS_NAME="$spec"
    fi
  elif [[ "$spec" == */* ]]; then
    _ANFS_SRC="${spec%%/*}" _ANFS_NAME="${spec#*/}"
  else
    _ANFS_SRC="" _ANFS_NAME="$spec"
  fi
}

# Every match for a spec: one "index<TAB>origin<TAB>dir" line per origin that has it, in priority
# order; false if none. min_index skips higher-priority origins (the dependency rule). A bare spec
# passes over the explicit origins but <own> (an index: the dependent's origin, whose own bare
# dependencies are found in it). Call anfs_sources first. With ANFS_RESOLVE_MARKER the directory must hold that file; with it and
# ANFS_NAME_NEST, a source and an empty name (the spec is the source alone) is <source>/<dir>/.
# Without ANFS_NAME_NEST a name is one segment: source/a/b names nothing.
# Usage: anfs_find <dir> <spec> [min_index [own_index]]
anfs_find() {
  local spec="$2" min="${3:-0}" own="${4:--1}" src name i d sub mnt marker="${ANFS_RESOLVE_MARKER:-}" nest="${ANFS_NAME_NEST:-false}"
  _anfs_split "$spec"
  src="$_ANFS_SRC" name="$_ANFS_NAME"
  if [[ "$nest" == true ]]; then
    [[ -n "$name" || ( -n "$src" && -n "$marker" ) ]] || return 1
  else
    [[ -n "$name" && "$name" != */* ]] || return 1
  fi
  local -a out=()
  local -A at=()
  # the dependent's organisation: its own bare dependencies are found in all of its sources
  local own_org=""
  (( own < 0 )) || own_org="${ANFS_SRC_NAMES[$own]:-}"
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    # the dependency rule (at or below the dependent), its own organisation's sources all one
    # namespace with it
    [[ $i -lt $min && ( -z "$own_org" || "${ANFS_SRC_NAMES[$i]}" != "$own_org" ) ]] && continue
    [[ -n "$src" && "${ANFS_SRC_NAMES[$i]}" != "$src" ]] && continue
    [[ -n "$src" || "${ANFS_SRC_RESOLVE[$i]:-auto}" == auto || $i -eq $own || ( -n "$own_org" && "${ANFS_SRC_NAMES[$i]}" == "$own_org" ) ]] || continue
    sub="$name" mnt="${ANFS_SRC_MOUNTS[$i]:-}"
    if [[ "$nest" == true && -n "$mnt" ]]; then
      # a source other than the default serves its mount and what is below it
      if [[ "$name" == "$mnt" ]]; then sub=""
      elif [[ "$name" == "$mnt"/* ]]; then sub="${name#"$mnt"/}"
      else continue
      fi
    elif [[ "$nest" == true && -n "$name" ]] && _anfs_mounted "${ANFS_SRC_NAMES[$i]}" "${name%%/*}" "$i" 2>/dev/null; then
      continue
    fi
    d="${ANFS_SRC_KDIRS[$i]}${sub:+/$sub}"
    [[ -d "$d" ]] || continue
    [[ -z "$marker" || -f "$d/$marker" ]] || continue
    # one organisation, two of its sources: refused, both left out
    if [[ -n "${at[${ANFS_SRC_NAMES[$i]}]+x}" ]]; then
      [[ "${at[${ANFS_SRC_NAMES[$i]}]}" == x* ]] ||
        _anfs_dup "${ANFS_SRC_NAMES[$i]}${name:+/$name}" "${out[${at[${ANFS_SRC_NAMES[$i]}]}]%%$'\t'*}" "$i"
      [[ "${at[${ANFS_SRC_NAMES[$i]}]}" == x* ]] || out[${at[${ANFS_SRC_NAMES[$i]}]}]=""
      at[${ANFS_SRC_NAMES[$i]}]=x
      continue
    fi
    at[${ANFS_SRC_NAMES[$i]}]=${#out[@]}
    out+=("$i"$'\t'"${ANFS_SRC_NAMES[$i]}"$'\t'"$d")
  done
  local k found=false
  for k in "${!out[@]}"; do
    [[ -n "${out[$k]}" ]] || continue
    printf '%s\n' "${out[$k]}"
    found=true
  done
  $found
}

# The ids bare <name> has in the explicit sources, one per line in priority order; nothing for a
# qualified spec. What a bare name passes over: a tool that finds something it already made under
# that name (pcm's service with data or containers) reaches its resource here, where a new one
# is never looked for. Call anfs_sources first.
anfs_explicit_ids() {
  local i d marker="${ANFS_RESOLVE_MARKER:-}"
  [[ -n "$1" && "$1" != */* ]] || return 0
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    [[ "${ANFS_SRC_RESOLVE[$i]:-auto}" != auto ]] || continue
    d="${ANFS_SRC_KDIRS[$i]}/$1"
    [[ -d "$d" && ( -z "$marker" || -f "$d/$marker" ) ]] || continue
    echo "${ANFS_SRC_NAMES[$i]}/$1"
  done | awk '!seen[$0]++'
}

# For a "not found": when bare <spec> is only in explicit sources, " (<source>/<name>: in an
# explicit source, reached only by its full name)"; else nothing. Call anfs_sources first.
anfs_explicit_hint() {
  local ids
  ids=$(anfs_explicit_ids "$1" | paste -sd, - | sed 's/,/, /g')
  [[ -z "$ids" ]] || printf ' (%s: in an explicit source (resolve: explicit), reached only by its full name)' "$ids"
}

# The id a spec names, the highest-priority match at or below <min>: origin/name; 1 for none
# Usage: id=$(anfs_id <spec> [min])
anfs_id() {
  local m src
  [[ -n "${1:-}" ]] || return 1
  m=$(anfs_find "$ANFS_SRC_KIND" "$1" "${2:-0}") || return 1
  m="${m%%$'\n'*}" m="${m#*$'\t'}" src="${m%%$'\t'*}"
  _anfs_split "$1"
  echo "$src${_ANFS_NAME:+/$_ANFS_NAME}"
}

# --- dependency order ----------------------------------------------------------------------------
#
# anfs_resolve <dir> <deps_fn> <spec>... fills, deps first:
#   ANFS_ORDER       origin/name
#   ANFS_ORDER_DIRS  the resources' directories
# <deps_fn> <resource dir> prints the names that resource depends on, one per line. A name is
# its first match (the higher wins). A dependency must be found in the dependent's origin or a
# lower-priority one; source/name is that origin only, and refused above the dependent.
# Unknown names and cycles are fatal: a half-ordered install is worse than none.
#
# ANFS_RESOLVE_LAYERS=true (ppm's alone) takes every match of a name instead: each is a layer,
# resolved together and landing next to each other, highest priority first, so a tool installing
# them in order can let higher layers win (ppm's shared skip list). A dependency on a sibling layer
# (user/git depends on anfs/git) is satisfied by the group itself; a bare dependency found at or
# below the dependent is then every layer of the name, the higher ones included (anfs/pmm's
# `anfs` is user/anfs and anfs/anfs), as the name alone resolves.
#
# ANFS_NAME_NEST=true and ANFS_RESOLVE_MARKER (see _anfs_split, anfs_find) are for wsm, whose
# names are paths of any depth: a resource is then source/path, or the source alone (its root).

anfs_resolve() {
  local tld="$1" deps_fn="$2" spec
  shift 2
  ANFS_ORDER=() ANFS_ORDER_DIRS=()
  # source/name -> 1: what is already ordered, and what is on the current dependency path
  declare -gA _ANFS_RESOLVED=() _ANFS_RESOLVING=()
  for spec in "$@"; do
    _anfs_resolve_one "$tld" "$deps_fn" "$spec" 0 -1
  done
}

# <own>: the dependent's index (-1 for a spec asked for), whose origin a bare name reaches even
# when it is explicit
_anfs_resolve_one() {
  local tld="$1" deps_fn="$2" spec="$3" min="$4" own="${5:--1}" name
  local matches idx src dir qualified
  _anfs_split "$spec"
  name="$_ANFS_NAME"
  matches=$(anfs_find "$tld" "$spec" "$min" "$own") || {
    _gitsrc_fail 1 "$(anfs_kind "$tld") '$spec' not found$(anfs_explicit_hint "$spec")"
  }

  if [[ "${ANFS_RESOLVE_LAYERS:-false}" != true ]]; then
    matches="${matches%%$'\n'*}"
  elif [[ "$min" -gt 0 && -z "$_ANFS_SRC" ]]; then
    # A bare dependency found at or below the dependent is that name with every layer, as the
    # name alone resolves: the layers above are the same resource, not another one
    matches=$(anfs_find "$tld" "$spec" 0 "$own")
  fi

  local -a names=() dirs=() idxs=()
  local -A group=()
  while IFS=$'\t' read -r idx src dir; do
    [[ -n "$idx" ]] || continue
    qualified="$src${name:+/$name}"
    [[ -n "${_ANFS_RESOLVED[$qualified]:-}" ]] && continue
    if [[ -n "${_ANFS_RESOLVING[$qualified]:-}" ]]; then
      _gitsrc_fail 1 "circular dependency: $qualified"
    fi
    _ANFS_RESOLVING[$qualified]=1 group[$qualified]=1
    names+=("$qualified") dirs+=("$dir") idxs+=("$idx")
  done <<< "$matches"
  [[ ${#names[@]} -gt 0 ]] || return 0

  local i dep
  local -a deps
  for i in "${!names[@]}"; do
    mapfile -t deps < <("$deps_fn" "${dirs[$i]}")
    for dep in "${deps[@]}"; do
      [[ -n "$dep" ]] || continue
      [[ "$dep" == "$name" ]] && continue
      [[ -n "${group[$dep]:-}" ]] && continue
      _anfs_resolve_one "$tld" "$deps_fn" "$dep" "${idxs[$i]}" "${idxs[$i]}"
    done
  done

  for i in "${!names[@]}"; do
    _ANFS_RESOLVED[${names[$i]}]=1
    ANFS_ORDER+=("${names[$i]}")
    ANFS_ORDER_DIRS+=("${dirs[$i]}")
  done
}

# --- Completion (see the header) ---------------------------------------------------------------

# The view of the source lists, kept for the next tab press
_anfs_complete_view() { REPLY="${GITSRC_CACHE_DIR:+$GITSRC_CACHE_DIR/sources-view}"; }

anfs_complete_load() {
  local ANFS_SRC_OLD_QUIET=1 GITSRC_VIEW_FILE
  _anfs_complete_view
  GITSRC_VIEW_FILE="$REPLY"
  ANFS_RESOLVE_MARKER="${2:-}" ANFS_NAME_NEST=false
  if [[ -n "${3:-}" ]]; then anfs_catalog "$1" "$2" "$3" "${4:-}" "${5:-}"
  else anfs_sources "$1"
  fi
}

anfs_complete_kind() { anfs_complete_load "$@" 2>/dev/null; anfs_complete_ids; }

anfs_complete_ids() {
  local id org name i
  local -A off=() mine=() seen=()
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    if [[ -z "${ANFS_SRC_DIRS[$i]}" ]]; then mine[${ANFS_SRC_NAMES[$i]}]=1
    elif [[ "${ANFS_SRC_RESOLVE[$i]:-auto}" != auto ]]; then off[${ANFS_SRC_NAMES[$i]}]=1
    fi
  done
  while IFS= read -r id; do
    org="${id%%/*}" name="${id#*/}"
    if [[ -z "${off[$org]:-}" && -z "${seen[$name]:-}" ]]; then
      seen[$name]=1
      printf '%s\n' "$name"
    fi
    [[ -n "${mine[$org]:-}" ]] || printf '%s\n' "$id"
  done < <(anfs_list "$ANFS_SRC_KIND" 2>/dev/null)
}

anfs_complete_origins() {
  local i
  local -A seen=()
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    [[ -n "${ANFS_SRC_DIRS[$i]}" && -z "${seen[${ANFS_SRC_NAMES[$i]}]:-}" ]] || continue
    seen[${ANFS_SRC_NAMES[$i]}]=1
    printf '%s/\n' "${ANFS_SRC_NAMES[$i]}"
  done
}

anfs_complete_sources() {
  local GITSRC_VIEW_FILE n
  _anfs_complete_view
  GITSRC_VIEW_FILE="$REPLY"
  gitsrc_collect 2>/dev/null
  for n in ${GITSRC_NAMES[@]+"${GITSRC_NAMES[@]}"}; do
    gitsrc_dir_reply "$n"
    [[ -d "$REPLY" ]] || continue
    if [[ "${n#*/}" == "$GITSRC_DEFAULT_DIR" ]]; then printf '%s\n' "${n%%/*}"; else printf '%s\n' "$n"; fi
  done
}

anfs_complete_scoped() {
  local id n l
  local -A seen=() level=()
  if ! declare -F anfs_scope_name >/dev/null; then
    # shellcheck source=/dev/null
    source "${ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/scope.sh" 2>/dev/null || true
  fi
  if declare -F anfs_scope_name >/dev/null && anfs_scope_name _ 2>/dev/null; then
    for l in "${ANFS_SCOPE_LEVELS[@]}"; do level[$l]=1; done
  fi
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    [[ -n "${seen[$id]:-}" ]] || { seen[$id]=1; printf '%s\n' "$id"; }
    [[ ${#level[@]} -gt 0 && "$id" != */ ]] || continue
    [[ -n "${level[$id]:-}" ]] || { [[ "$id" == */* && -n "${level[${id%/*}]:-}" ]]; } || continue
    n="${id##*/}"
    [[ -z "${seen[$n]:-}" ]] || continue
    seen[$n]=1
    printf '%s\n' "$n"
  done
}

# --- anfs catalog list: the kinds no core tool owns, read (anfs-ky0g6) ----------------------------

# `anfs catalog list <kind>`: every resource of a kind paths.sh's
# ANFS_CATALOG_LISTED names (blueprints, targets, agents), each organisation's sources in priority order
# (<organization>: only its own), one row each (anfs_row, for anfs_table): its id <org>/<name>, status (ok; refused: two of its
# organisation's sources define the name, or its file cannot be read), the source it comes from,
# what it says of itself, its organisation and name, categories, provider, directory, why it is
# refused, the file as JSON (spec), and its implementations: {<folder>: [<file>...]} for each
# folder of it that holds files (a blueprint's, one per provider). Nothing is applied or checked
# beyond reading: the tool that applies a kind is not core's, and is not named here.
ANFS_CATALOG_TABLE="ID:id STATUS:status SOURCE:source DESCRIPTION:description :organization :name \
:categories[] :provider :path :error :spec{} :implementations{}"
anfs_catalog_rows() {
  local kind="$1" org="${2:-}" marker i name entry base id
  local -A first=() also=()
  local -a ids=()
  anfs_kind_marker "$kind" || anfs_fail 64 "$kind is not a kind the catalog lists (${ANFS_CATALOG_LISTED// /, })"
  marker="$REPLY"
  anfs_sources "$kind"
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    name="${ANFS_SRC_NAMES[$i]}"
    [[ -z "$org" || "$name" == "$org" ]] || continue
    for entry in "${ANFS_SRC_KDIRS[$i]}"/*/; do
      [[ -f "$entry$marker" ]] || continue
      base="${entry%/}" base="${base##*/}" id="$name/$base"
      if [[ -n "${first[$id]+x}" ]]; then also[$id]+=" ${ANFS_SRC_SOURCES[$i]}"; continue; fi
      first[$id]="$i"
      ids+=("$id")
    done
  done
  for id in ${ids[@]+"${ids[@]}"}; do
    _anfs_catalog_row "$id" "${first[$id]}" "$marker" "${also[$id]:-}"
  done
  return 0
}

# One row of anfs_catalog_rows: <id>, the index of the source it is first found in, the marker
# file, the other sources that define it too
_anfs_catalog_row() {
  local id="$1" i="$2" marker="$3" also="$4" dir spec="" error="" status=ok desc="" cats="" prov=""
  dir="${ANFS_SRC_KDIRS[$i]}/${id#*/}"
  if ! spec=$(yq -o=json -I=0 '. // {}' "$dir/$marker" 2>/dev/null) || [[ "$spec" != "{"* ]]; then
    spec="" status=refused
    error=$(yq '.' "$dir/$marker" 2>&1 >/dev/null | head -1) || true
    error="its $marker cannot be read as a mapping${error:+ (yq: $error)}"
  fi
  if [[ -n "$also" ]]; then
    status=refused
    error="defined by two of ${id%%/*}'s sources (${ANFS_SRC_SOURCES[$i]},${also// /, }): refused until one of them drops it"
    error="${error//(${ANFS_SRC_SOURCES[$i]},, /(${ANFS_SRC_SOURCES[$i]}, }"
  fi
  if [[ -n "$spec" ]]; then
    desc=$(yq -p json -r '.description // ""' <<< "$spec")
    cats=$(yq -p json -r '(.categories // []) | join(" ")' <<< "$spec" 2>/dev/null) || cats=""
    prov=$(yq -p json -r '.provider // ""' <<< "$spec")
  fi
  anfs_row "$id" "$status" "${ANFS_SRC_SOURCES[$i]}" "${desc//$'\n'/ }" "${id%%/*}" "${id#*/}" "$cats" "$prov" \
    "$dir" "$error" "$spec" "$(_anfs_catalog_impls "$dir")"
}

# Its folders that hold files, as compact JSON: {"cloudflare":["main.tf"]}
_anfs_catalog_impls() {
  local sub f out="" files
  for sub in "$1"/*/; do
    [[ -d "$sub" ]] || continue
    files=""
    for f in "$sub"*; do
      [[ -f "$f" ]] || continue
      files+="${files:+,}$(_anfs_json_str "${f##*/}")"
    done
    [[ -z "$files" ]] || { sub="${sub%/}"; out+="${out:+,}$(_anfs_json_str "${sub##*/}"):[$files]"; }
  done
  printf '{%s}' "$out"
}
