#!/usr/bin/env bash
# anfs: the one lookup library — finding a kind's resources across a tool's origins, resolving a
# name to one (or, for ppm, to every layer), and ordering them by their dependencies
#
# A resource is a directory <origin>/<name>/: a source's <dir>/ (packages, containers,
# machines, images, skills, spaces, stacks: a kind, a top-level directory) or the tool's own local
# directory (pcm's $_PCM_CONTAINERS_DIR, pmm's machines and images), which comes first. Every tool
# names them the same three ways:
#
#   name           the highest-priority origin that has it; the others are shadowed
#                  (ppm alone, _ANFS_RESOLVE_LAYERS=true: every origin that has it, each a layer).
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
# with a warning naming both. For a kind whose names are paths (spaces, _ANFS_NAME_NEST), a source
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
#       anfs_sources with a local origin, and the file a resource holds (_ANFS_RESOLVE_MARKER):
#       pcm (containers, compose.yml), pmm (machines, machine.yml; images, image.yml). <old dir>:
#       where a source kept the kind before (pmm's machines/images), read for one release when
#       the source has no <dir>/, with a warning (ANFS_SRC_OLD_DIR; once per source and process)
#   anfs_find <dir> <spec> [min [own]]  every match: "index<TAB>origin<TAB>dir" lines
#   anfs_find_into <dir> <spec> [min [own]]  the same into the array ANFS_FOUND (no subshell)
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
# _ANFS_RESOLVE_MARKER names a file a resource must hold (compose.yml, image.yml, space.yml), so
# a plain directory (a directory on the way to a subspace, an old machines/images beside the
# machines) is not one. _ANFS_NAME_NEST=true is for a kind whose names nest to any depth (wsm's
# spaces); otherwise a name is one path segment.
#
# Requires sources.sh (and log.sh for anfs_warn). Functions only; written for the bash floor
# (5.2, see bash.sh).

# the kinds register (kinds.sh), when the caller sourced neither paths.sh nor sources.sh
# shellcheck source=/dev/null
declare -F anfs_kinds_load >/dev/null || source "${BASH_SOURCE[0]%/*}/kinds.sh"

# What anfs_sources filled last (see the header)
ANFS_SRC_NAMES=() ANFS_SRC_SOURCES=() ANFS_SRC_MOUNTS=() ANFS_SRC_DIRS=() ANFS_SRC_KDIRS=() ANFS_SRC_RESOLVE=() _ANFS_SRC_KIND=""
declare -gA _ANFS_DUP_SAID=()
# anfs_catalog's <old dir> (empty: none), and the sources already warned about it
ANFS_SRC_OLD_DIR=""
declare -gA _ANFS_SRC_OLD_SAID=()

# The word for one resource of a kind, for messages: its noun in the kinds register (paths.sh)
anfs_kind() {
  anfs_kinds_load
  echo "${ANFS_KIND_NOUN[$1]:-$1}"
}

# The file that marks a resource of a kind, its marker in the kinds register (paths.sh: the
# manifest unless the kind names another), into REPLY; 1 for a name that is no resource kind. A tool outside core declares its kind to resource.sh
# with it: anfs_kind_marker blueprints && anfs_res_type blueprints "$REPLY" <tool>
anfs_kind_marker() {
  anfs_kinds_load
  REPLY=""
  [[ "${ANFS_KIND_CLASS[$1]:-}" == resource ]] || return 1
  REPLY="${ANFS_KIND_MARKER[$1]:-${ANFS_KIND_MANIFEST[$1]}}"
}

# The resource kinds as a person reads them in a message: "packages, containers, ..."
anfs_kinds_said() {
  local k
  REPLY=""
  anfs_kinds_load
  for k in "${ANFS_KINDS[@]}"; do
    [[ "${ANFS_KIND_CLASS[$k]}" != resource ]] || REPLY+="${REPLY:+, }$k"
  done
}

# Fill ANFS_SRC_NAMES, ANFS_SRC_DIRS and ANFS_SRC_KDIRS with the local origin, when given, then
# the sources holding <dir>/, in priority order. An organisation named as the local origin is ignored.
# Usage: anfs_sources <dir> [<local name> <local dir>]
anfs_sources() {
  local tld="$1" local_name="${2:-}" local_dir="${3:-}" i name dir kdir org
  ANFS_SRC_NAMES=() ANFS_SRC_SOURCES=() ANFS_SRC_MOUNTS=() ANFS_SRC_DIRS=() ANFS_SRC_KDIRS=() ANFS_SRC_RESOLVE=() _ANFS_SRC_KIND="$tld"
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
  _ANFS_RESOLVE_MARKER="$2" ANFS_SRC_OLD_DIR="${5:-}"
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
  local i name want entry base pre marker="${_ANFS_RESOLVE_MARKER:-}" nest="${_ANFS_NAME_NEST:-false}"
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
  for entry in "${ids[@]}"; do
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
      anfs_warn "$1/$2: the source ${ANFS_SRC_SOURCES[$j]} is mounted there, so ${ANFS_SRC_SOURCES[$3]}'s $(anfs_kind "$_ANFS_SRC_KIND") $2 is not served (another source's label may not be a $(anfs_kind "$_ANFS_SRC_KIND") of the default source's)"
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
  anfs_warn "$(anfs_kind "$_ANFS_SRC_KIND") $1 is defined by two of ${1%%/*}'s sources, ${ANFS_SRC_SOURCES[$2]} and ${ANFS_SRC_SOURCES[$3]}: refused until one of them drops it"
}

# Every id, then the one each bare name resolves to (the first in priority order, of the auto
# origins)
anfs_ids() { anfs_list "$_ANFS_SRC_KIND"; }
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
  done < <(anfs_list "$_ANFS_SRC_KIND")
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
  local ANFS_FOUND
  anfs_find_into "$_ANFS_SRC_KIND" "$1" 0 -2 2>/dev/null || return 1
  echo "${ANFS_FOUND[0]##*$'\t'}"
}

# Split a spec into _ANFS_SRC (empty when unqualified) and _ANFS_NAME. A name is one path segment,
# so a spec with a / is source-qualified. _ANFS_NAME_NEST=true is for a kind whose names nest to
# any depth (spaces: lgat/tech/web): the first segment is the source when it is one
# (anfs_is_source), and the rest, possibly empty, is the name; otherwise the whole spec is a name.
_anfs_split() {
  local spec="$1"
  if [[ "${_ANFS_NAME_NEST:-false}" == true ]]; then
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
# dependencies are found in it). Call anfs_sources first. With _ANFS_RESOLVE_MARKER the directory must hold that file; with it and
# _ANFS_NAME_NEST, a source and an empty name (the spec is the source alone) is <source>/<dir>/.
# Without _ANFS_NAME_NEST a name is one segment: source/a/b names nothing.
# Usage: anfs_find <dir> <spec> [min_index [own_index]]
anfs_find() {
  local ANFS_FOUND
  anfs_find_into "$@" || return 1
  printf '%s\n' "${ANFS_FOUND[@]}"
}

# The same into the array ANFS_FOUND, a line each, with no subshell: for a caller that finds many
ANFS_FOUND=()
anfs_find_into() {
  ANFS_FOUND=()
  local spec="$2" min="${3:-0}" own="${4:--1}" src name i d sub mnt marker="${_ANFS_RESOLVE_MARKER:-}" nest="${_ANFS_NAME_NEST:-false}"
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
  local k
  for k in "${!out[@]}"; do
    [[ -z "${out[$k]}" ]] || ANFS_FOUND+=("${out[$k]}")
  done
  (( ${#ANFS_FOUND[@]} ))
}

# The ids bare <name> has in the explicit sources, one per line in priority order; nothing for a
# qualified spec. What a bare name passes over: a tool that finds something it already made under
# that name (pcm's service with data or containers) reaches its resource here, where a new one
# is never looked for. Call anfs_sources first.
anfs_explicit_ids() {
  local i d marker="${_ANFS_RESOLVE_MARKER:-}"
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
  m=$(anfs_find "$_ANFS_SRC_KIND" "$1" "${2:-0}") || return 1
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
# _ANFS_RESOLVE_LAYERS=true (ppm's alone) takes every match of a name instead: each is a layer,
# resolved together and landing next to each other, highest priority first, so a tool installing
# them in order can let higher layers win (ppm's shared skip list). A dependency on a sibling layer
# (user/git depends on anfs/git) is satisfied by the group itself; a bare dependency found at or
# below the dependent is then every layer of the name, the higher ones included (anfs/pmm's
# `core` is user/core and anfs/core), as the name alone resolves.
#
# _ANFS_NAME_NEST=true and _ANFS_RESOLVE_MARKER (see _anfs_split, anfs_find) are for wsm, whose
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

  if [[ "${_ANFS_RESOLVE_LAYERS:-false}" != true ]]; then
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
  _ANFS_RESOLVE_MARKER="${2:-}" _ANFS_NAME_NEST=false
  if [[ -n "${3:-}" ]]; then anfs_catalog "$1" "$2" "$3" "${4:-}" "${5:-}"
  else anfs_sources "$1"
  fi
}

anfs_complete_kind() { anfs_complete_load "$@" 2>/dev/null; anfs_complete_ids; }

anfs_complete_ids() {
  local id org name i
  local -A off=() mine=() seen=()
  for i in "${!ANFS_SRC_NAMES[@]}"; do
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
  done < <(anfs_list "$_ANFS_SRC_KIND" 2>/dev/null)
}

anfs_complete_origins() {
  local i
  local -A seen=()
  for i in "${!ANFS_SRC_NAMES[@]}"; do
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
  for n in "${GITSRC_NAMES[@]}"; do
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
    source "${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/scope.sh" 2>/dev/null || true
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

# --- anfs catalog: every resource kind, read from the sources (anfs-ky0g6, anfs-x11ls) ---------

# `anfs catalog list [kind...]`: every resource of the kinds named (none: every resource kind of
# the kinds register, paths.sh, in its order), each organisation's sources in priority order
# (<organization>: only its own), one row each (anfs_row, for anfs_table): its kind, id
# <org>/<name> (a nested kind's, spaces', its path: <org>/<a>/<b>; the root space's <org>), status (ok; refused: two of
# its organisation's sources define the name, or its manifest cannot be read), the source it comes
# from, what it says of itself, its organisation and name, categories, provider, directory, why it
# is refused, the manifest as JSON (spec: a Markdown manifest's front matter; an entries kind's
# entry), and its implementations: {<folder>: [<file>...]} for each folder of it that holds files
# (a blueprint's, one per provider). What the sources hold, nothing of this machine's: installed,
# running and the verbs are the kind's tool's list. Nothing is applied or checked beyond reading.
ANFS_CATALOG_TABLE="KIND:kind ID:id STATUS:status SOURCE:source DESCRIPTION:description :organization :name \
:categories[] :provider :path :error :spec{} :implementations{}"
anfs_catalog_rows() {
  local org="" k
  local -a kinds=()
  while (( $# )); do
    case "$1" in --organization) org="$2"; shift 2 ;; *) kinds+=("$1"); shift ;; esac
  done
  if (( ${#kinds[@]} == 0 )); then mapfile -t kinds < <(anfs_kinds resource); fi
  for k in "${kinds[@]}"; do
    anfs_kind_marker "$k" || { anfs_kinds_said; anfs_fail 64 "$k is not a resource kind (anfs kind list: $REPLY)"; }
  done
  for k in "${kinds[@]}"; do _anfs_catalog_kind "$k" "$org"; done
  return 0
}

# One kind's rows of anfs_catalog_rows: <kind> [<organization>]
_anfs_catalog_kind() {
  local kind="$1" org="${2:-}" marker i name entry base id rel
  local -A first=() also=() dirof=()
  local -a ids=() files=()
  anfs_kind_marker "$kind"
  marker="$REPLY"
  ANFS_SRC_OLD_DIR="" anfs_sources "$kind"
  for i in "${!ANFS_SRC_NAMES[@]}"; do
    name="${ANFS_SRC_NAMES[$i]}"
    [[ -z "$org" || "$name" == "$org" ]] || continue
    [[ -d "${ANFS_SRC_KDIRS[$i]}" ]] || continue
    if anfs_kind_has "$kind" entries; then
      [[ -f "${ANFS_SRC_KDIRS[$i]}/$marker" ]] || continue
      while IFS= read -r base; do
        [[ -n "$base" && "$base" != null ]] || continue
        _anfs_catalog_seen "$name/$base" "$i" "${ANFS_SRC_KDIRS[$i]}"
      done < <(yq -r '.[] | (.id // .name)' "${ANFS_SRC_KDIRS[$i]}/$marker" 2>/dev/null)
      continue
    fi
    if anfs_kind_has "$kind" nested; then
      # the organisation's root space is <name>/<marker> itself: its id the organisation's (wsm's)
      while IFS= read -r entry; do
        rel="${entry#"${ANFS_SRC_KDIRS[$i]}"}" rel="${rel#/}"
        _anfs_catalog_seen "$name${rel:+/$rel}" "$i" "$entry"
      done < <(find "${ANFS_SRC_KDIRS[$i]}" -name "$marker" -type f 2>/dev/null | sed 's|/[^/]*$||' | LC_ALL=C sort)
      continue
    fi
    for entry in "${ANFS_SRC_KDIRS[$i]}"/*/; do
      [[ -f "$entry$marker" ]] || continue
      base="${entry%/}" base="${base##*/}"
      _anfs_catalog_seen "$name/$base" "$i" "${entry%/}"
    done
  done
  (( ${#ids[@]} )) || return 0
  # what it says of itself is its manifest's (container.yml), found by its marker (compose.yml)
  local manifest="${ANFS_KIND_MANIFEST[$kind]:--}"
  [[ "$manifest" != - ]] || manifest="$marker"
  _anfs_catalog_specs "$kind" "$manifest"
  for id in "${ids[@]}"; do
    _anfs_catalog_row "$kind" "$id" "${first[$id]}" "$manifest" "${also[$id]:-}" "${dirof[$id]}"
  done
}

# A resource found (its id, the index of its source, its directory): the first is kept, a later
# source of the same organisation that has it too is one that also defines it
_anfs_catalog_seen() {
  if [[ -n "${first[$1]+x}" ]]; then
    [[ "${ANFS_SRC_NAMES[${first[$1]}]}" != "${ANFS_SRC_NAMES[$2]}" ]] || also[$1]+=" ${ANFS_SRC_SOURCES[$2]}"
    return 0
  fi
  first[$1]="$2" dirof[$1]="$3"
  ids+=("$1")
}

# Every manifest of the kind's ids read at once, into _AC_SPEC (dir, or dir#id for an entries
# kind's entry => its JSON; none: it cannot be read) and _AC_ABOUT (its description, categories
# and provider, ANFS_US between): one yq for them all, each file on its own when one does not
# parse. A Markdown manifest's front matter
declare -gA _AC_SPEC=() _AC_ABOUT=()
_ANFS_CATALOG_ABOUT='(.description // "" | tostring | sub("[\n\t]"; " ")) + "@US@" +
  ((.categories // []) | [.[] | tostring] | join(" ")) + "@US@" + (.provider // "" | tostring) + "@US@" + (. | to_json(0))'
_anfs_catalog_specs() {
  local kind="$1" marker="$2" id f
  local -a fm=() list=()
  local -A seen=()
  _AC_SPEC=() _AC_ABOUT=()
  [[ "$marker" != *.md ]] || fm=(--front-matter=extract)
  for id in "${ids[@]}"; do
    f="${dirof[$id]}/$marker"
    [[ -z "${seen[$f]:-}" ]] || continue
    seen[$f]=1
    list+=("$f")
  done
  if anfs_kind_has "$kind" entries; then
    for f in "${list[@]}"; do
      _anfs_catalog_specs_read "${f%/*}#" '.[] | select(tag == "!!map") | (.id // .name | tostring) + "@US@" + '"$_ANFS_CATALOG_ABOUT" "$f" || true
    done
    return 0
  fi
  if ! _anfs_catalog_specs_read "" '(filename | sub("/[^/]*$"; "")) + "@US@" + ((. // {}) | '"$_ANFS_CATALOG_ABOUT"')' "${list[@]}"; then
    for f in "${list[@]}"; do
      _anfs_catalog_specs_read "" '(filename | sub("/[^/]*$"; "")) + "@US@" + ((. // {}) | '"$_ANFS_CATALOG_ABOUT"')' "$f" || true
    done
  fi
}
# <key prefix> <expr: key@US@desc@US@cats@US@prov@US@json> <file>...
_anfs_catalog_specs_read() {
  local prefix="$1" expr="${2//@US@/$ANFS_US}" out key desc cats prov json
  shift 2
  out=$(yq "${fm[@]}" -r "$expr" "$@" 2>/dev/null) || return 1
  while IFS="$ANFS_US" read -r key desc cats prov json; do
    [[ -n "$key" ]] || continue
    key="$prefix$key"
    [[ -z "${_AC_SPEC[$key]+x}" || "${_AC_SPEC[$key]}" == "{}" ]] || continue
    _AC_SPEC[$key]="$json" _AC_ABOUT[$key]="$desc$ANFS_US$cats$ANFS_US$prov"
  done <<< "$out"
}

# One row of anfs_catalog_rows: <kind> <id>, the index of the source it is first found in, the
# manifest, the other sources that define it too, its directory
_anfs_catalog_row() {
  local kind="$1" id="$2" i="$3" marker="$4" also="$5" dir="$6" spec="" error="" status=ok desc="" cats="" prov="" key
  local impls
  key="$dir"
  ! anfs_kind_has "$kind" entries || key="$dir#${id#*/}"
  spec="${_AC_SPEC[$key]:-}"
  if [[ "$spec" != "{"* ]]; then
    spec="" status=refused
    error=$(yq '.' "$dir/$marker" 2>&1 >/dev/null | head -1) || true
    error="its $marker cannot be read as a mapping${error:+ (yq: $error)}"
  else
    IFS="$ANFS_US" read -r desc cats prov <<< "${_AC_ABOUT[$key]}"
  fi
  impls='{}'
  anfs_kind_has "$kind" entries || { _anfs_catalog_impls "$dir"; impls="$REPLY"; }
  if [[ -n "$also" ]]; then
    status=refused
    error="defined by two of ${id%%/*}'s sources (${ANFS_SRC_SOURCES[$i]},${also// /, }): refused until one of them drops it"
    error="${error//(${ANFS_SRC_SOURCES[$i]},, /(${ANFS_SRC_SOURCES[$i]}, }"
  fi
  anfs_row "$kind" "$id" "$status" "${ANFS_SRC_SOURCES[$i]}" "$desc" "${id%%/*}" "${id#*/}" "$cats" "$prov" \
    "$dir" "$error" "$spec" "$impls"
}

# `anfs kind list`: the kinds register (paths.sh), one row each: its name, class, noun, the
# tool that owns it, its manifest, the package that declares it (core for core's), its flags, and
# the file that marks a resource of it (its marker: the manifest unless it names another)
ANFS_CATALOG_KINDS_TABLE="KIND:kind CLASS:type NOUN:noun TOOL:tool MANIFEST:manifest PACKAGE:package :flags[] :path :marker"
anfs_catalog_kind_rows() {
  local k m mk
  anfs_kinds_load
  for k in "${ANFS_KINDS[@]}"; do
    m="${ANFS_KIND_MANIFEST[$k]}"
    [[ "$m" != - ]] || m=""
    mk="${ANFS_KIND_MARKER[$k]:-$m}"
    [[ "$mk" != - ]] || mk=""
    anfs_row "$k" "${ANFS_KIND_CLASS[$k]}" "${ANFS_KIND_NOUN[$k]}" "${ANFS_KIND_TOOL[$k]}" "$m" \
      "${ANFS_KIND_PACKAGE[$k]}" "${ANFS_KIND_FLAGS[$k]}" "${ANFS_KIND_PATH[$k]:-}" "$mk"
  done
}

# Its folders that hold files, as compact JSON into REPLY: {"cloudflare":["main.tf"]}. No fork:
# a fork a row and one a file were most of a catalog list's 3 s here (jersey anfs-6deiy)
_anfs_catalog_impls() {
  local sub f out="" files
  for sub in "$1"/*/; do
    [[ -d "$sub" ]] || continue
    files=""
    for f in "$sub"*; do
      [[ -f "$f" ]] || continue
      _anfs_json_q "${f##*/}"
      files+="${files:+,}$REPLY"
    done
    [[ -z "$files" ]] || { sub="${sub%/}"; _anfs_json_q "${sub##*/}"; out+="${out:+,}$REPLY:[$files]"; }
  done
  REPLY="{$out}"
}
