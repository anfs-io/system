#!/usr/bin/env bash
# shellcheck disable=SC2034 # the globals are read by reflect.sh, the index and the commands
# dsm's schemas (beret, 1z8u88k7lm; sage ndtesnoyxz Q7, Q11): a schema is a catalog resource of
# the kind schemas, dsm's (package.yml meta.kinds), a directory <source>/schemas/<name>/ of two
# files: schema.yml, its manifest (name, version, description, depends; its behaviours: kinds,
# states, categories, lifecycles, capabilities, tags, store), and schema.json, its fields as plain
# JSON Schema, $id its address <org>/<name>, what it builds on allOf: [{$ref: <address>}]. Found
# by its address in the catalog (core's resolve.sh), never linked or copied; ordered by its
# depends: through core's anfs_resolve, the one resolver.
#
# A store's schemas: the core (anfs/record, anfs/item, anfs/document: always, never listed) and
# the keys of its store.yml's schemas: (each what the store adds to it, {} nothing: sage Q11, beret
# Q2 a), their depends followed. A store.yml with no schemas: key (one that declares no format:
# written by hand; a format 4 store is refused until dsm migrate --to 5 names them) reads the
# core and the schemas split out of the document type (SCH_UNNAMED), a dsm validate warning.
#
#   _sch_catalog                the sources' schemas/, once a process (anfs_sources)
#   _sch_find <address>         its directory into REPLY; 1 none (SCH_WHY: where it is, if anywhere)
#   _sch_manifest <dir>         its schema.yml as JSON into REPLY (read once a process)
#   _sch_resolve <address>...   the closure, dependency order: SCH_ORDER (addresses), SCH_ODIRS;
#                               1 with SCH_WHY (not found, a cycle)
#   _sch_load [store dir]       the store's set, composed (compose.jq), once a process a store:
#                               SCH_SET (addresses, dependency order), SCH_DIR[addr], SCH_HASH[addr]
#                               (its two files' content hash), SCH_MISSING (addresses named and not
#                               found, each with why: SCH_MISSING_WHY[addr]), SCH_PROBLEMS (lines),
#                               SCH_LISTED (its store.yml's, in order; SCH_LISTS: whether it has the
#                               key), SCH_COMPOSED (the composed JSON), SCH_TYPE_HASH[type], SCH_KINDOF
#                               [kind] (its schema's address). Kept in dsm's cache under the hash of
#                               the catalog's schema files and the store's store.yml (a read runs
#                               no yq)
#   _sch_type_json <type> [dir] the type's JSON into REPLY, SCH_ADDS its store's additions (JSON:
#                               {item, document}), SCH_ADDS_PROB its problems (lines); 69 with
#                               DSM_SCHEMA_WHY when the core is not in the catalog, 1 no such type
#   _sch_kind_schema <kind>     the catalog's schema that declares <kind> into REPLY; 1 none
[[ -z "${_DSM_SCHEMA_CATALOG_SH:-}" ]] || return 0
_DSM_SCHEMA_CATALOG_SH=1

SCH_KIND=schemas SCH_MANIFEST=schema.yml SCH_CONTENT=schema.json
SCH_CORE=(anfs/record anfs/item anfs/document)
# a store.yml naming no schemas: (no format: declared): the schemas split out of the document type
SCH_UNNAMED=(anfs/unit anfs/report anfs/release anfs/context anfs/adr)
# a new store's (dsm store create: beret Q5)
SCH_DEFAULT=(anfs/unit)
# what the composition is made by: a change of it makes the cached sets again
_SCH_COMPOSE="${BASH_SOURCE[0]%/*}/compose.jq"
declare -gA _SCH_MAN=() SCH_DIR=() SCH_HASH=() SCH_MISSING_WHY=() SCH_TYPE_HASH=() SCH_KINDOF=()
SCH_SET=() SCH_MISSING=() SCH_LISTED=() SCH_LISTS=false SCH_PROBLEMS="" SCH_COMPOSED="" SCH_WHY=""
_SCH_LOADED_FOR="" _SCH_CAT="" SCH_ENTRIES='{}'

_sch_catalog() {
  [[ -z "$_SCH_CAT" ]] || return 0
  declare -F anfs_sources >/dev/null || {
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/sources.sh"
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/resolve.sh"
  }
  # anfs's lists of sources (the machine's and its defaults)
  [[ -n "${GITSRC_LIST:-}" ]] || anfs_gitsrc_env
  anfs_sources "$SCH_KIND"
  _SCH_CAT=1
}

# Every schema manifest of the catalog's, a path a line (its sources in priority order), into
# SCH_FILES
_sch_files() {
  local i f
  SCH_FILES=()
  _sch_catalog
  for i in "${!ANFS_SRC_KDIRS[@]}"; do
    for f in "${ANFS_SRC_KDIRS[$i]}"/*/"$SCH_MANIFEST"; do [[ ! -f "$f" ]] || SCH_FILES+=("$f"); done
  done
}

_sch_find() {
  local ANFS_FOUND
  REPLY="" SCH_WHY=""
  [[ "$1" =~ ^[a-z0-9][a-z0-9._-]*/[a-z0-9][a-z0-9._-]*$ ]] || { SCH_WHY="$1: a schema's address is <org>/<name>"; return 1; }
  _sch_catalog
  if _ANFS_RESOLVE_MARKER="$SCH_MANIFEST" _ANFS_NAME_NEST=false anfs_find_into "$SCH_KIND" "$1" 0 -2 2>/dev/null; then
    REPLY="${ANFS_FOUND[0]##*$'\t'}"
    return 0
  fi
  if anfs_is_source "${1%%/*}"; then
    SCH_WHY="no schema $1: none of ${1%%/*}'s sources has schemas/${1#*/}/$SCH_MANIFEST (anfs source ls)"
  else
    SCH_WHY="no schema $1: no source of ${1%%/*} here holds schemas/ (anfs source ls; anfs source add)"
  fi
  return 1
}

# The manifests of <dir>... read at once (one yq), each once a process
_sch_read() {
  local -a want=()
  local d f json
  for d in "$@"; do [[ -n "${_SCH_MAN[$d]+x}" ]] || want+=("$d/$SCH_MANIFEST"); done
  (( ${#want[@]} )) || return 0
  while IFS=$'\t' read -r f json; do
    [[ -n "$f" ]] || continue
    _SCH_MAN[${f%/*}]="$json"
  done < <(yq -r -o=json -I0 '(filename) + "\t" + ((. // {}) | to_json(0))' "${want[@]}" 2>/dev/null)
  for d in "${want[@]}"; do [[ -n "${_SCH_MAN[${d%/*}]+x}" ]] || _SCH_MAN[${d%/*}]=null; done
}

_sch_manifest() {
  _sch_read "$1"
  REPLY="${_SCH_MAN[$1]}"
}

# anfs_resolve's <deps_fn>: the addresses a schema's depends: names, a line each
_sch_deps_of() {
  [[ -n "${_SCH_MAN[$1]+x}" ]] || _sch_read "$1"
  jq -r '(.depends // [])[] | tostring' <<< "${_SCH_MAN[$1]}" 2>/dev/null
}

_sch_resolve() {
  local out line rc=0
  SCH_ORDER=() SCH_ODIRS=() SCH_WHY=""
  _sch_catalog
  # its manifests read here, once, so the resolver's calls of _sch_deps_of (subshells) read none
  _sch_files
  local -a dirs=()
  local f
  for f in "${SCH_FILES[@]}"; do dirs+=("${f%/*}"); done
  (( ${#dirs[@]} == 0 )) || _sch_read "${dirs[@]}"
  # anfs_resolve stops the process on a name not found or a cycle: in a subshell, its reason kept
  out=$( { _ANFS_RESOLVE_MARKER="$SCH_MANIFEST" _ANFS_NAME_NEST=false GITSRC_TOOL=dsm ANFS_LOG=off ANFS_JSON="" \
      anfs_resolve "$SCH_KIND" _sch_deps_of "$@" || exit
    for i in "${!ANFS_ORDER[@]}"; do printf 'O\t%s\t%s\n' "${ANFS_ORDER[$i]}" "${ANFS_ORDER_DIRS[$i]}"; done; } 2>&1 </dev/null) || rc=$?
  while IFS= read -r line; do
    if [[ "$line" == O$'\t'* ]]; then
      line="${line#O$'\t'}"
      SCH_ORDER+=("${line%%$'\t'*}") SCH_ODIRS+=("${line#*$'\t'}")
    elif [[ -n "$line" ]]; then
      line="${line#dsm: }" line="${line#error: }"
      SCH_WHY+="${SCH_WHY:+; }$line"
    fi
  done <<< "$out"
  (( rc == 0 )) || { SCH_WHY="${SCH_WHY:-the schemas did not resolve}"; SCH_WHY="${SCH_WHY//schemas \'/schema \'}"; return 1; }
  [[ -z "$SCH_WHY" ]] || SCH_WHY=""
}

# The store's store.yml's schemas: (yq): SCH_LISTS, SCH_LISTED (its keys, in order), SCH_ENTRIES
# (the map, JSON), SCH_LIST_PROB (what is wrong with it, lines)
_sch_store_list() {
  local dir="$1" json
  SCH_LISTS=false SCH_LISTED=() SCH_ENTRIES='{}' SCH_LIST_PROB=""
  [[ -n "$dir" && -f "$dir/store.yml" ]] || return 0
  json=$(yq -o=json -I0 '.schemas' "$dir/store.yml" 2>/dev/null) || return 0
  [[ -n "$json" && "$json" != null ]] || return 0
  SCH_LISTS=true
  if [[ "$(jq -r 'type' <<< "$json")" != object ]]; then
    SCH_LIST_PROB="store.yml: schemas: a map, each schema's address what the store adds to it ({} nothing): dsm schema add"
    return 0
  fi
  SCH_ENTRIES="$json"
  mapfile -t SCH_LISTED < <(jq -r 'keys_unsorted[]' <<< "$json")
  SCH_LIST_PROB=$(jq -r 'to_entries[] | select((.value // {}) | type != "object") | "store.yml: schemas: \(.key): what the store adds to it, a map ({} nothing)"' <<< "$json")
}

# The key of the store's cached set: the catalog's schema files (each path and content), the
# store's store.yml and the composition's code, hashed; "" when git cannot hash
_sch_key() {
  local dir="$1"
  local -a files=()
  _sch_files
  files=("${SCH_FILES[@]}")
  local f
  for f in "${SCH_FILES[@]}"; do [[ ! -f "${f%/*}/$SCH_CONTENT" ]] || files+=("${f%/*}/$SCH_CONTENT"); done
  [[ ! -f "$dir/store.yml" ]] || files+=("$dir/store.yml")
  REPLY=$({ printf '%s\n' "${files[@]}" "$_SCH_COMPOSE"; cat -- "${files[@]}" "$_SCH_COMPOSE" 2>/dev/null; } | git hash-object --stdin 2>/dev/null) || REPLY=""
  REPLY="${REPLY:0:16}"
}

_sch_load() {
  local dir="${1-${DSM_SCHEMA_STORE:-${FMT_SRC:-}}}" key cf json a d
  [[ "$_SCH_LOADED_FOR" != "$dir"$'\x1f' ]] || return 0
  SCH_SET=() SCH_MISSING=() SCH_PROBLEMS="" SCH_COMPOSED=""
  SCH_DIR=() SCH_HASH=() SCH_MISSING_WHY=() SCH_TYPE_HASH=() SCH_KINDOF=()
  _sch_key "$dir"; key="$REPLY"
  cf="${ANFS_DSM_CACHE_HOME:-}/schemas-$key.json"
  if [[ -n "$key" && -n "${ANFS_DSM_CACHE_HOME:-}" && -s "$cf" ]]; then
    json=$(<"$cf")
  else
    json=$(_sch_build "$dir") || return 1
    if [[ -n "$key" && -n "${ANFS_DSM_CACHE_HOME:-}" ]] && mkdir -p -- "$ANFS_DSM_CACHE_HOME" 2>/dev/null; then
      printf '%s\n' "$json" > "$cf.$$" 2>/dev/null && mv -f -- "$cf.$$" "$cf" 2>/dev/null
      rm -f -- "$cf.$$"
    fi
  fi
  _sch_unpack "$json"
  _SCH_LOADED_FOR="$dir"$'\x1f'
}

# The store's set, composed, as JSON on stdout: {lists, entries, set: [{address, dir, hash}],
# missing: [{address, why}], problems, composed}
_sch_build() {
  local dir="$1" a d i why line
  local -a want=() set=() dirs=() missing=() why_of=() probs=()
  local -A seen=() dof=()
  _sch_store_list "$dir"
  [[ -z "$SCH_LIST_PROB" ]] || probs+=("$SCH_LIST_PROB")
  want=("${SCH_CORE[@]}")
  if $SCH_LISTS; then want+=("${SCH_LISTED[@]}"); else want+=("${SCH_UNNAMED[@]}"); fi
  for a in "${want[@]}"; do
    [[ -z "${seen[$a]:-}" ]] || continue
    seen[$a]=1
    if ! _sch_find "$a"; then missing+=("$a") why_of+=("$SCH_WHY"); continue; fi
    if ! _sch_resolve "$a"; then missing+=("$a") why_of+=("$SCH_WHY"); continue; fi
    for i in "${!SCH_ORDER[@]}"; do
      [[ -z "${dof[${SCH_ORDER[$i]}]:-}" ]] || continue
      dof[${SCH_ORDER[$i]}]="${SCH_ODIRS[$i]}"
      set+=("${SCH_ORDER[$i]}") dirs+=("${SCH_ODIRS[$i]}")
    done
  done
  # each schema's content hash: its two files (one git)
  local -a files=() hashes=()
  for d in "${dirs[@]}"; do files+=("$d/$SCH_MANIFEST" "$d/$SCH_CONTENT"); done
  if (( ${#files[@]} )); then
    # one git for them all (a file missing: its hash -)
    local -a have=() hv=()
    local -A hof=()
    for f in "${files[@]}"; do [[ ! -f "$f" ]] || have+=("$f"); done
    (( ${#have[@]} == 0 )) || mapfile -t hv < <(printf '%s\n' "${have[@]}" | git hash-object --stdin-paths 2>/dev/null)
    for i in "${!have[@]}"; do hof[${have[$i]}]="${hv[$i]:--}"; done
    for f in "${files[@]}"; do hashes+=("${hof[$f]:--}"); done
  fi
  (( ${#dirs[@]} == 0 )) || _sch_read "${dirs[@]}"
  # the input of the composition: each schema's manifest and content
  local tmp
  _dsm_tmp schemas; tmp="$REPLY"
  for i in "${!set[@]}"; do
    d="${dirs[$i]}"
    if ! jq -e . "$d/$SCH_CONTENT" >/dev/null 2>&1; then
      probs+=("${set[$i]}: its $SCH_CONTENT is not JSON")
      printf '{"address":%s,"dir":%s,"manifest":%s,"schema":{}}\n' "$(jq -Rn --arg v "${set[$i]}" '$v')" "$(jq -Rn --arg v "$d" '$v')" "${_SCH_MAN[$d]:-null}"
    else
      jq -c --arg a "${set[$i]}" --arg d "$d" --argjson m "${_SCH_MAN[$d]:-null}" '{address: $a, dir: $d, manifest: ($m // {}), schema: .}' "$d/$SCH_CONTENT"
    fi
  done > "$tmp"
  local composed
  composed=$(jq -s -c -f "$_SCH_COMPOSE" "$tmp" 2>/dev/null) || composed='{"types":{},"kind":{},"type_of":{},"problems":["the schemas could not be composed"]}'
  rm -f -- "$tmp"
  {
    printf '{"lists":%s,"entries":%s,"set":[' "$SCH_LISTS" "$SCH_ENTRIES"
    for i in "${!set[@]}"; do
      (( i == 0 )) || printf ','
      jq -n -c --arg a "${set[$i]}" --arg d "${dirs[$i]}" --arg h "${hashes[$((i * 2))]:--}${hashes[$((i * 2 + 1))]:--}" '{address: $a, dir: $d, hash: $h}'
    done
    printf '],"missing":['
    for i in "${!missing[@]}"; do
      (( i == 0 )) || printf ','
      jq -n -c --arg a "${missing[$i]}" --arg w "${why_of[$i]}" '{address: $a, why: $w}'
    done
    printf '],"problems":'
    printf '%s\n' "${probs[@]}" | jq -R -s -c 'split("\n") | map(select(. != ""))'
    printf ',"composed":%s}\n' "$composed"
  } | jq -c '.problems += (.composed.problems // [])' 2>/dev/null ||
  { SCH_WHY="the schemas could not be read"; return 1; }
}

# _sch_build's JSON into the globals (one jq): C the composed JSON, L lists, E the entries, N a
# listed address, S a schema (address, dir, hash), M a missing one (address, why), P a problem, K a
# kind and its schema's address, T a type and the schemas it is made of
_sch_unpack() {
  local tag a b c h t
  SCH_LISTED=()
  while IFS=$'\t' read -r tag a b c; do
    case "$tag" in
      C) SCH_COMPOSED="$a" ;;
      L) SCH_LISTS="$a" ;;
      E) SCH_ENTRIES="$a" ;;
      N) SCH_LISTED+=("$a") ;;
      S) SCH_SET+=("$a") SCH_DIR[$a]="$b" SCH_HASH[$a]="$c" ;;
      M) SCH_MISSING+=("$a") SCH_MISSING_WHY[$a]="$b" ;;
      P) SCH_PROBLEMS+="${SCH_PROBLEMS:+$'\n'}$a" ;;
      K) SCH_KINDOF[$a]="$b" ;;
      T) h="${SCH_HASH[anfs/record]:-}"
         for t in $b; do h+=" ${SCH_HASH[$t]:-}"; done
         SCH_TYPE_HASH[$a]="$h" ;;
    esac
  done < <(jq -r '"C\t\(.composed | tojson)", "L\t\(.lists)", "E\t\(.entries | tojson)",
      (.entries | keys_unsorted[] | "N\t\(.)"),
      (.set[] | "S\t\(.address)\t\(.dir)\t\(.hash)"),
      (.missing[] | "M\t\(.address)\t\(.why | gsub("[\t\n]"; " "))"),
      (.problems[] | "P\t\(gsub("[\t\n]"; " "))"),
      (.composed.kind // {} | to_entries[] | "K\t\(.key)\t\(.value)"),
      (.composed.types // {} | to_entries[] | "T\t\(.key)\t\(.value.schemas | join(" "))")' <<< "$1")
}

_sch_type_json() {
  local type="$1" dir="${2-${DSM_SCHEMA_STORE:-${FMT_SRC:-}}}" a
  REPLY="" SCH_ADDS=null SCH_ADDS_PROB=""
  _sch_load "$dir" || { DSM_SCHEMA_WHY="${SCH_WHY:-the schemas could not be read}"; return 69; }
  for a in "${SCH_CORE[@]}"; do
    [[ -z "${SCH_MISSING_WHY[$a]+x}" ]] ||
      { DSM_SCHEMA_WHY="${SCH_MISSING_WHY[$a]}: dsm reads every record through the core schemas"; return 69; }
  done
  REPLY=$(jq -c --arg t "$type" '.types[$t] // empty' <<< "$SCH_COMPOSED")
  [[ -n "$REPLY" ]] || { DSM_SCHEMA_WHY="no type $type in the store's schemas"; return 1; }
  # what the store adds: under the type's own schema (anfs/<type>); under another, not read (yet)
  local -a probs=()
  SCH_ADDS=$(jq -c '(.["anfs/item"] // null) as $i | (.["anfs/document"] // null) as $d
    | {} + (if $i == null then {} else {item: $i} end) + (if $d == null then {} else {document: $d} end)' <<< "$SCH_ENTRIES")
  # a store changes the model's declarations over a schema, never its fields (beret Q13; crag Q15):
  # the schema is the migration, a new field a new schema that depends on it. Its fields: are a
  # problem each, left out
  SCH_ADDS_PROB=$(jq -r --arg t "$type" '.[$t] // {} | select(type == "object" and has("fields"))
    | "store.yml: schemas: anfs/\($t): fields: a store changes a schema'"'"'s declarations (validates, states, moves, tags), never its fields: a new field is a new schema that depends on anfs/\($t) (dsm schema create --on anfs/\($t))"' <<< "$SCH_ADDS" 2>/dev/null)
  SCH_ADDS=$(jq -c 'with_entries(.value |= (if type == "object" then del(.fields) else . end)) | with_entries(select(.value != {}))' <<< "$SCH_ADDS")
  [[ "$SCH_ADDS" != '{}' ]] || SCH_ADDS=null
  local other
  other=$(jq -r 'to_entries[] | select(.key != "anfs/item" and .key != "anfs/document")
    | select((.value // {}) | type == "object" and length > 0)
    | "store.yml: schemas: \(.key): what a store adds is read under anfs/item and anfs/document alone (its kinds: x-anfs-kinds)"' <<< "$SCH_ENTRIES" 2>/dev/null)
  [[ "$type" != document || -z "$other" ]] || SCH_ADDS_PROB+="${SCH_ADDS_PROB:+$'\n'}$other"
}

_sch_kind_schema() {
  local f d k
  REPLY=""
  if [[ -z "${_SCH_KINDS_READ:-}" ]]; then
    _SCH_KINDS_READ=1
    declare -gA _SCH_KIND_ADDR=()
    _sch_files
    local -a dirs=()
    for f in "${SCH_FILES[@]}"; do dirs+=("${f%/*}"); done
    (( ${#dirs[@]} )) || return 1
    _sch_read "${dirs[@]}"
    for d in "${dirs[@]}"; do
      _sch_address_of "$d"
      for k in $(jq -r '(.kinds // [])[]' <<< "${_SCH_MAN[$d]:-null}" 2>/dev/null); do
        [[ -n "${_SCH_KIND_ADDR[$k]:-}" ]] || _SCH_KIND_ADDR[$k]="$REPLY"
      done
    done
    REPLY=""
  fi
  [[ -n "${_SCH_KIND_ADDR[$1]:-}" ]] || return 1
  REPLY="${_SCH_KIND_ADDR[$1]}"
}

# A schema directory's address (<org>/<name>), by the source it is in, into REPLY. A directory of a
# staged tree (validate --staged: _ANFS_VALIDATE_TREE, standing for ANFS_VALIDATE_REAL) is its
# repository's; a directory of another worktree of a source's clone (a job's) is that source's
# (its git common directory the source's, the kind's directory at the same path in it): then
# _SCH_AT_SRC is the source's index and _SCH_AT_KDIR that worktree's kind directory (a staged
# tree's: its worktree's, where what the schema depends on is)
_sch_address_of() {
  local i d="${1%/}" top common rel kd st
  _SCH_AT_SRC="" _SCH_AT_KDIR=""
  _sch_catalog
  for i in "${!ANFS_SRC_KDIRS[@]}"; do
    [[ "${d%/*}" != "${ANFS_SRC_KDIRS[$i]%/}" ]] || { REPLY="${ANFS_SRC_NAMES[$i]}/${d##*/}"; return 0; }
  done
  REPLY="${d##*/}"
  if [[ -n "${_ANFS_VALIDATE_TREE:-}" && -n "${ANFS_VALIDATE_REAL:-}" && "$d" == "${_ANFS_VALIDATE_TREE%/}"/* ]]; then
    d="${ANFS_VALIDATE_REAL%/}/${d#"${_ANFS_VALIDATE_TREE%/}"/}"
  fi
  [[ -d "${d%/*}" ]] || return 0
  top=$(git -C "${d%/*}" rev-parse --show-toplevel 2>/dev/null) || return 0
  common=$(cd "${d%/*}" && cd -P "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P) || return 0
  top=$(cd -P "$top" && pwd -P) d="$(cd -P "${d%/*}" && pwd -P)/${d##*/}" _SCH_AT_KDIR="${d%/*}"
  rel="${d#"$top"/}"
  for i in "${!ANFS_SRC_KDIRS[@]}"; do
    kd="${ANFS_SRC_KDIRS[$i]%/}"
    [[ -d "$kd" ]] || continue
    st=$(git -C "$kd" rev-parse --show-toplevel 2>/dev/null) || continue
    st=$(cd -P "$st" && pwd -P)
    [[ "$(cd "$kd" && cd -P "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P)" == "$common" ]] || continue
    [[ "$(cd -P "$kd" && pwd -P)/${d##*/}" == "$st/$rel" ]] || continue
    REPLY="${ANFS_SRC_NAMES[$i]}/${d##*/}" _SCH_AT_SRC="$i"
    return 0
  done
}

# A store's name as --store takes it (its store.yml's prefix:, else its directory), into REPLY
_sch_store_name() {
  REPLY=""
  [[ ! -f "$1/store.yml" ]] || REPLY=$(awk '/^prefix:/ { v = $0; sub(/^prefix:[ \t]*/, "", v); sub(/[ \t]+#.*$/, "", v); gsub(/^["\047]|["\047]$/, "", v); print v; exit }' "$1/store.yml")
  [[ -n "$REPLY" ]] || REPLY="$1"
}

# <address>... added to <store.yml>'s schemas: (an empty map each: no additions), sorted, the
# file's comments and the additions there kept as written (one yq)
_sch_store_write() {
  local f="$1"
  shift
  # none: the key, an empty map (the core alone: a store of format 5 names its schemas)
  (( $# )) || { yq -i '.schemas = (.schemas // {}) | .schemas style="flow"' "$f"; return; }
  L="$(printf '%s\n' "$@")" yq -i '. as $doc | (strenv(L) | split("\n") | .[] | select(. != "")) as $a
      ireduce ($doc; .schemas[$a] = (.schemas[$a] // {}))
    | .schemas style="" | .schemas |= sort_keys(.) | (.schemas[] | select(length == 0)) style="flow"' "$f"
}
