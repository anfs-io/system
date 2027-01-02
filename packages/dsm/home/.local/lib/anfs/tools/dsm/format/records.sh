#!/usr/bin/env bash
# shellcheck disable=SC2034 # the globals are the index's and the commands'
# dsm's store layer for the record types it keeps (anfs-rp3dk): every record kind of the kinds
# register whose store: is dsm (core's lib/anfs/kinds.sh: anfs_kinds_stored dsm), read and written
# from its declaration alone. dsm names no type's path or field here: where a record is (files:,
# place:), how it gets its id (id:), its name (alias:) and its links (links:) are the
# declaration's; its fields are its tool's, handed to dsm record create and update. Sourced by
# format.sh.
#
#   _rec_types              the types, once: REC_TYPES, REC_NOUN[t], REC_DIR[t] (where its records
#                           are), REC_GLOB[t] (their file names), REC_PLACE[t], REC_IDRULE[t],
#                           REC_AFIELDS[t] (the field holding its name: the first of the rule's;
#                           a name is its record's for ever, never released: anfs-wzp7s), REC_LINKS[t]
#   _rec_type_of <path>     the type a path of the store is a record of (its place, records/, and
#                           its front matter's type: and kind:), into REPLY; 1 none
#   _rec_classify <path>... their front matter's type and kind read, at once (_REC_TK)
#   _rec_find <ref> [type]  a record by id, name or path, from the index: RF_TYPE RF_ID RF_PATH
#                           (relative) RF_TITLE RF_BLOB; 1 none
#   _rec_cmd_list, _rec_cmd_create, _rec_cmd_update, _rec_cmd_commit, _rec_cmd_branches

# 0 when <dir> holds records (records/): a store of its own, not only a register
_rec_in_store() {
  [[ -d "$1/$DSM_RECORDS_DIR" ]]
}

# A record's type as its noun in SQL (CASE <col> WHEN <kind> THEN <noun> ... END), into REPLY: a
# row of the records table said as the commands say it (item, unit)
_rec_noun_sql() {
  local t
  _rec_types
  REPLY="CASE $1"
  for t in "${REC_TYPES[@]}"; do REPLY+=" WHEN '${t//\'/\'\'}' THEN '${REC_NOUN[$t]//\'/\'\'}'"; done
  REPLY+=" END"
}

# The record kinds dsm keeps, from the register (their declarations), once
_rec_types() {
  [[ -z "${_REC_TYPES_DONE:-}" ]] || return 0
  _REC_TYPES_DONE=1
  local t g a json
  REC_TYPES=()
  # the register in this shell (the list below is read in a subshell)
  anfs_kinds_load
  declare -gA REC_NOUN=() REC_DIR=() REC_GLOB=() REC_PLACE=() REC_IDRULE=() REC_AFIELDS=()
  declare -gA REC_LINKS=() REC_OF_NOUN=() REC_ROLE=() REC_QUIRE=() REC_BYQ=()
  # the items' directory, as declared: the type of id: engine whose kind gives a type of it (type:,
  # its meaning: wim's items; a report's ids are the store's too), else the first of id: engine
  # (REC_ITYPE the type); the units': the type whose kind has parts (decisions: or rows:, the
  # units' tool's catalog and decisions), else the first of id: name (REC_UTYPE)
  REC_IDIR="" REC_ITYPE="" REC_UDIR="" REC_UTYPE="" _REC_UPARTS=""
  local first="" firstt="" ro parts
  while IFS= read -r t; do
    [[ -n "$t" && -n "${ANFS_KIND_PLACE[$t]:-}" ]] || continue
    # its records' files: the first glob of files: (the others are its attachments' and
    # documents' homes), a name with no dot in its stem
    read -r g _ <<< "${ANFS_KIND_FILES[$t]:-}"
    [[ "$g" == */* ]] || g="${ANFS_KIND_PLACE[$t]%/*}/*.md"
    REC_TYPES+=("$t")
    REC_NOUN[$t]="${ANFS_KIND_NOUN[$t]:-${t%s}}" REC_OF_NOUN[${ANFS_KIND_NOUN[$t]:-${t%s}}]="$t"
    REC_DIR[$t]="${g%/*}" REC_GLOB[$t]="${g##*/}"
    REC_PLACE[$t]="${ANFS_KIND_PLACE[$t]}" REC_IDRULE[$t]="${ANFS_KIND_ID[$t]:-name}"
    REC_LINKS[$t]="${ANFS_KIND_LINKS[$t]:-}"
    # its Quire type and kind (quire:): what a record's front matter says it is
    REC_QUIRE[$t]="${ANFS_KIND_QUIRE[$t]:-}"
    [[ -z "${REC_QUIRE[$t]}" || -n "${REC_BYQ[${REC_QUIRE[$t]}]:-}" ]] || REC_BYQ[${REC_QUIRE[$t]}]="$t"
    parts="${ANFS_KIND_DECISIONS[$t]:-}${ANFS_KIND_ROWS[$t]:-}"
    if [[ -n "$parts" ]]; then
      [[ -n "$REC_UDIR" && -n "${_REC_UPARTS:-}" ]] || REC_UDIR="${REC_DIR[$t]}" REC_UTYPE="$t" _REC_UPARTS=1
    elif [[ "${REC_IDRULE[$t]}" == engine ]]; then
      [[ -n "$first" ]] || first="${REC_DIR[$t]}" firstt="$t"
      [[ -n "$REC_IDIR" || -z "${ANFS_KIND_TYPE[$t]:-}" ]] || REC_IDIR="${REC_DIR[$t]}" REC_ITYPE="$t"
    elif [[ -z "$REC_UDIR" ]]; then
      REC_UDIR="${REC_DIR[$t]}" REC_UTYPE="$t"
    fi
    # the fields it reads for what they are (roles:): REC_ROLE[<type>:<role>]=<field>
    for ro in ${ANFS_KIND_ROLES[$t]:-}; do [[ "$ro" != *:* ]] || REC_ROLE[$t:${ro%%:*}]="${ro#*:}"; done
    # its names' fields (alias:'s fields): a record's word is its own for ever, open or closed;
    # nothing here knows a field's value (FORMAT.md 2.4, anfs-wzp7s)
    json='{}'
    [[ -z "${ANFS_KIND_ALIAS[$t]:-}" ]] || json=$(printf '%s' "${ANFS_KIND_ALIAS[$t]}" | base64 -d 2>/dev/null) || json='{}'
    [[ "$json" == "{"* ]] || json='{}'
    a=$(jq -r '(.fields // []) | join(" ")' <<< "$json" 2>/dev/null) || a=""
    REC_AFIELDS[$t]="$a"
  done < <(anfs_kinds_stored dsm)
  [[ -n "$REC_IDIR" ]] || REC_IDIR="$first" REC_ITYPE="$firstt"
}

# The field the items' type reads as <role> (state, closed, unit: their kind's roles:), into REPLY
# ("" none declared: the store reads none for it); _rec_type_role <type> <role>, any type's
_rec_role() {
  _rec_types
  REPLY="${REC_ROLE[$REC_ITYPE:$1]:-}"
}
_rec_type_role() {
  _rec_types
  REPLY="${REC_ROLE[$1:$2]:-}"
}

# SQL for a records row's (<alias>, the index's records table) field for <role>, by its type's
# kind's roles: (CASE <alias>.type WHEN <type> THEN <its column> ...: schema.sh's _idx_field_sql),
# into REPLY; NULL when no type declares one
_rec_role_sql() {
  local a="$1" role="$2" t f out=""
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    f="${REC_ROLE[$t:$role]:-}"
    [[ "$f" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$t" =~ ^[A-Za-z0-9_-]+$ ]] || continue
    _index_lib
    _idx_field_sql "$a" "${REC_QUIRE[$t]%%/*}" "$f"
    out+=" WHEN '$t' THEN $REPLY"
  done
  if [[ -n "$out" ]]; then REPLY="CASE $a.type$out END"; else REPLY=NULL; fi
}

# The field kind <kind> (any record kind of the register, dsm's own too: its register) reads as
# <role>, into REPLY ("" none)
_rec_kind_role() {
  local ro
  REPLY=""
  anfs_kinds_load
  for ro in ${ANFS_KIND_ROLES[$1]:-}; do [[ "$ro" != "$2:"* ]] || { REPLY="${ro#*:}"; return 0; }; done
}

# The items' alias field (their kind's alias:'s first), into REPLY ("" none)
_rec_alias_field() {
  _rec_types
  REPLY="${REC_AFIELDS[$REC_ITYPE]:-}" REPLY="${REPLY%% *}"
}

# --- The store's rules, declared (anfs-89xei, sagebrush Q5 d) ---------------------------------
#
# A store's rules are declarations any client applies, never code a client copies: each record
# kind's place (its template, place:) and the ERE its records' paths match, the id grammar and the
# name grammar, given out by dsm index, store show and store list (--json's rules) with a version
# that moves when one of them does. dsm reads the same: _ref_exists's item and unit paths by
# _rec_place_re, the lint's names by DSM_NAME_PAT.

# Type <t>'s place (place:, e.g. items/{id}-{slug}.md) as the ERE its records' paths match, into
# REPLY ("" none declared): anchored, the record's id its group 1. {id} is the id by the type's id:
# rule (prefix: the store's id grammar; name: a name, as {name}), {name} a name (no / or .),
# -{slug} an optional slug, {slug} a slug; a . is literal. A path with a dot in its stem is an
# attachment, never a record (FORMAT.md 1), so no part matches a dot
declare -gA _REC_RE=()
_rec_place_re() {
  local t="$1" p id
  REPLY=""
  [[ -n "$t" ]] || return 0
  [[ -z "${_REC_RE[$t]+x}" ]] || { REPLY="${_REC_RE[$t]}"; return 0; }
  _rec_types
  p="${REC_PLACE[$t]:-}"
  if [[ -n "$p" ]]; then
    if [[ "$t" == "$REC_UTYPE" && "${REC_IDRULE[$t]}" == engine ]]; then id="([0-9a-z]{$DSM_ID_LEN})"
    elif [[ "${REC_IDRULE[$t]}" == engine ]]; then id="($DSM_ID_PAT)"; else id='([^/.]+)'; fi
    p="${p//./\\.}"
    p="${p//-\{slug\}/(-[^/.]+)?}"
    p="${p//\{slug\}/[^/.]+}"
    p="${p//\{name\}/$id}"
    p="${p//\{id\}/$id}"
    REPLY="^$p\$"
  fi
  _REC_RE[$t]="$REPLY"
}

# The store's rules as JSON (compact), into REPLY, once a run: {version, id_pattern, name_pattern,
# id_kind, kinds: [{kind, noun, dir, files, place, match, id, names, roles, links, quire}]}: id_pattern the
# store's ids (FORMAT.md 2.4), name_pattern an item's name, the word alias: gives it (2.4), id_kind
# the kind a bare id names (the items': REC_ITYPE, the kind of id: prefix with a meaning); each record kind
# dsm keeps, its directory and its files' glob, its place and the ERE of its paths (_rec_place_re:
# the id its group 1), its id rule (prefix or name), the fields its names are in, its roles (the
# fields read for what they are), its links and its Quire type and kind ({type, kind}: what a
# record's front matter says it is, its file in records/ with every other kind's). version: a digest of the rest, what a client keeps
# them by. Kept in $ANFS_DSM_CACHE_HOME/rules.json beside what it was made from (its first line),
# made again when that differs
_rec_rules() {
  [[ -z "${_REC_RULES:-}" ]] || { REPLY="$_REC_RULES"; return 0; }
  local t rows="" body v key ck="" cj="" cache="$ANFS_DSM_CACHE_HOME/rules.json"
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    _rec_place_re "$t"
    rows+="$t$US${REC_NOUN[$t]}$US${REC_DIR[$t]}$US${REC_GLOB[$t]}$US${REC_PLACE[$t]}$US$REPLY$US${REC_IDRULE[$t]}$US${REC_AFIELDS[$t]}$US${ANFS_KIND_ROLES[$t]:-}$US${REC_LINKS[$t]}$US${REC_QUIRE[$t]}"$'\n'
  done
  key="${rows//$'\n'/$RS}$GS$DSM_ID_PAT$GS$DSM_NAME_PAT$GS$REC_ITYPE"
  if [[ -f "$cache" ]]; then { IFS= read -r ck; IFS= read -r cj; } < "$cache" || true; fi
  if [[ "$ck" == "$key" && "$cj" == "{"* ]]; then _REC_RULES="$cj" REPLY="$cj"; return 0; fi
  body=$(printf '%s' "$rows" | jq -cRn --arg us "$US" --arg idp "^$DSM_ID_PAT\$" --arg np "^$DSM_NAME_PAT\$" --arg ik "$REC_ITYPE" '
    def words: split(" ") | map(select(. != ""));
    {id_pattern: $idp, name_pattern: $np, id_kind: (if $ik == "" then null else $ik end),
     kinds: [inputs | select(. != "") | split($us) |
       {kind: .[0], noun: .[1], dir: .[2], files: .[3], place: .[4], match: .[5], id: .[6],
        names: (.[7] | words),
        roles: (.[8] | words | map(select(contains(":")) | {key: (split(":")[0]), value: (split(":")[1:] | join(":"))}) | from_entries),
        links: (.[9] | words),
        quire: (.[10] // "" | if . == "" then null else (split("/") | {type: .[0], kind: (.[1] // null)}) end)}]}') || return 1
  v=$(printf '%s' "$body" | git hash-object --stdin) || return 1
  _REC_RULES=$(jq -c --arg v "${v:0:12}" '{version: $v} + .' <<< "$body") || return 1
  mkdir -p -- "${cache%/*}" 2>/dev/null && anfs_write_atomic "$cache" "$key"$'\n'"$_REC_RULES"$'\n' 2>/dev/null || true
  REPLY="$_REC_RULES"
}

# Where every record is (FORMAT.md 1; spigot, 43zj1tmiuo): records/ at the store's root, each
# record <id>-<slug>.md, its attachments beside it. What kind of record a file is comes from its
# front matter (type:, kind: Quire's), never its directory: REC_BYQ[<type>/<kind>] and
# REC_BYQ[<type>] the kind dsm keeps it as (its declaration's quire:, kinds.sh's ANFS_KIND_QUIRE)
DSM_RECORDS_DIR=records

# 0 when <rel> (relative to the store) is where a record may be: records/<stem>.md, no dot in its
# stem (one with a dot is an attachment: <id>-<slug>.research.md) and no directory below
_rec_path() {
  local p="$1" base="${1##*/}"
  if _rec_old_layout; then
    # a store before format 4 (dsm migrate's): a .md in a directory of the root, its kind its front matter's
    [[ "$p" == */* && "${p#*/}" != */* && "$p" != .* && "$base" == *.md ]] || return 1
  else
    [[ "$p" == "$DSM_RECORDS_DIR/"* && "${p#"$DSM_RECORDS_DIR"/}" != */* && "$base" == *.md ]] || return 1
  fi
  base="${base%.md}"
  [[ -n "$base" && "$base" != *.* ]]
}

# The front matter's type: and kind: of each file <rel>... (relative to the store; a record's
# place, _rec_path), into _REC_TK[<FMT_SRC>/<rel>]="<type>/<kind>" ("/" none): one awk over them all, the
# front matter alone (it stops at its end). A file read before is not read again (_rec_forget
# drops one the caller wrote)
declare -gA _REC_TK=()
_REC_TK_AWK='
function val(v) { sub(/^[^:]*:[ \t]*/, "", v); sub(/[ \t]+#.*$/, "", v); sub(/[ \t]+$/, "", v)
  if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) v = substr(v, 2, length(v) - 2); return v }
function out() { if (f != "") print f "\t" t "/" k; f = "" }
FNR == 1 { out(); f = FILENAME; t = k = ""; fm = ($0 == "---"); if (!fm) { out(); nextfile } ; next }
fm && /^(---|\.\.\.)[ \t]*$/ { out(); nextfile }
fm && /^type:/ { t = val($0); next }
fm && /^kind:/ { k = val($0); next }
END { out() }'
_rec_classify() {
  local rel tk
  local -a todo=()
  for rel in "$@"; do
    [[ -z "${_REC_TK[$FMT_SRC/$rel]+x}" ]] || continue
    if [[ -f "$FMT_SRC/$rel" ]]; then todo+=("$rel"); else _REC_TK[$FMT_SRC/$rel]="/"; fi
  done
  [[ ${#todo[@]} -gt 0 ]] || return 0
  for rel in "${todo[@]}"; do _REC_TK[$FMT_SRC/$rel]="/"; done
  while IFS=$'\t' read -r rel tk; do
    [[ -n "$rel" ]] && _REC_TK[$FMT_SRC/$rel]="$tk"
  done < <(cd "$FMT_SRC" && printf '%s\0' "${todo[@]}" | LC_ALL=C xargs -0 awk "$_REC_TK_AWK" 2>/dev/null)
  return 0
}
_rec_forget() { local rel; for rel in "$@"; do unset '_REC_TK[$FMT_SRC/$rel]'; done; }

# The kind dsm keeps a record of Quire's <type>/<kind> as (REC_BYQ: the document kind's own, else
# the type's), into REPLY; 1 when none (a document of a kind no tool keeps: dsm's docs)
_rec_kind_by_tk() {
  local tk="$1"
  _rec_types
  REPLY="${REC_BYQ[$tk]:-}"
  [[ -n "$REPLY" || "${tk%%/*}" == "" ]] || REPLY="${REC_BYQ[${tk%%/*}]:-}"
  # a type that is a document's kind (Quire 2's type: unit, before Quire 3): that kind's
  [[ -n "$REPLY" || "${tk%%/*}" == "" ]] || REPLY="${REC_BYQ[document/${tk%%/*}]:-}"
  [[ -n "$REPLY" ]]
}

# The type <path> (relative to the store) is a record of, into REPLY: a record's place (_rec_path)
# whose front matter is of a kind dsm keeps (_rec_kind_by_tk); 1 when none (an attachment, a
# document of dsm's, no file)
_rec_type_of() {
  local p="$1"
  REPLY=""
  _rec_path "$p" || return 1
  _rec_classify "$p"
  _rec_kind_by_tk "${_REC_TK[$FMT_SRC/$p]:-/}"
}

# The store's declared kinds (beret, 1o6wghg85q: the index is driven by the schemas): every kind
# of the schemas its store.yml names and the core, composed (schema/catalog.sh's _sch_load), each
# as <type>/<kind> in _REC_DECL, and a type's default kind as <type>/ too (a record of it that
# says no kind); once a source. None when the schemas cannot be read
declare -gA _REC_DECL=()
_REC_DECL_FOR=""
_rec_declared_load() {
  [[ "$_REC_DECL_FOR" != "$FMT_SRC" ]] || return 0
  _REC_DECL_FOR="$FMT_SRC" _REC_DECL=()
  declare -F _sch_load >/dev/null || return 0
  _sch_load "$FMT_SRC" 2>/dev/null || return 0
  local tk
  while IFS= read -r tk; do [[ -z "$tk" ]] || _REC_DECL[$tk]=1; done < <(jq -r '(.type_of // {}) as $t
    | ((.kind // {}) | to_entries[] | select(($t[.value] // "") != "") | "\($t[.value])/\(.key)"),
      ((.types // {}) | to_entries[] | select((.value.default_kind // "") != "") | "\(.key)/", "\(.key)/\(.value.default_kind)")' \
    <<< "${SCH_COMPOSED:-{\}}" 2>/dev/null)
}

# Whether the file <rel> (relative to the store; a .md of records/, or any other of the store's)
# is a record of a kind the store's schemas declare that no kind of the register keeps
# (_rec_type_of's): its front matter's <type>/<kind> in _REC_DECL. REPLY the register kind it is
# kept as, dsm's documents' (docs); 1 when it is not one
_rec_declared() {
  local p="$1" tk
  REPLY=""
  [[ "$p" == *.md && "$p" != .* && "$p" != */.* ]] || return 1
  _rec_declared_load
  (( ${#_REC_DECL[@]} )) || return 1
  # a child store's file (a directory below with its own store.yml: FORMAT.md 1.1) is its own
  local d
  _fmt_children
  for d in "${FMT_CHILDREN[@]}"; do [[ "$p" != "${d%/}/"* ]] || return 1; done
  _rec_classify "$p"
  tk="${_REC_TK[$FMT_SRC/$p]:-/}"
  [[ "$tk" != / && -n "${_REC_DECL[$tk]:-}" ]] || return 1
  REPLY=docs
}

# The key of a declared kind's record that has no id of its own (_rec_declared: a record's
# attachment, <id>-<slug>.<part>.md, is <id>.<part>; a document outside records/, its path): the
# index's key for its rows, into REPLY. A record file's is its id (_rec_stem_id)
_rec_declared_key() {
  local rel="$1"
  # (one whose name starts with no id, a store before ids: its path, never a word a name may be)
  if _rec_path "$rel"; then
    REPLY="${rel##*/}" REPLY="${REPLY%.md}"
    if [[ "$REPLY" =~ ^($FMT_ID_PAT)(-|$) ]]; then REPLY="${BASH_REMATCH[1]}"; else REPLY="$rel"; fi
    return 0
  fi
  _idx_attachment_of "$rel"
  if [[ -n "$IDX_ATT_ITEM" && -n "$IDX_ATT_PART" ]]; then REPLY="$IDX_ATT_ITEM.$IDX_ATT_PART"; else REPLY="$rel"; fi
}

# Every record file of the store (records/<stem>.md: _rec_path) classified, once a source:
# _REC_ALL (relative, sorted), _REC_KIND[<rel>] the kind dsm keeps it as ("" none: a document of
# dsm's), _REC_BYID[<id>] its file (the id its name starts with, else its stem). _rec_files
# <type> lists one kind's into REC_LIST (relative); _rec_docs_of_records the
# others (documents dsm keeps as docs) into REC_LIST
_rec_scan() {
  [[ "${_REC_SCANNED:-}" != "$FMT_SRC" ]] || return 0
  local f rel st
  _REC_ALL=()
  declare -gA _REC_KIND=() _REC_BYID=()
  _rec_types
  if _rec_old_layout; then
    # a store before format 4 (dsm migrate's to move): its records wherever they are, each .md
    # with no dot in its stem in no hidden directory nor child store, by its front matter
    _fmt_prune_args
    while IFS= read -r -d '' f; do
      rel="${f#"$FMT_SRC"/}" st="${rel##*/}"
      [[ "${st%.md}" != *.* ]] && _rec_path "$rel" && _REC_ALL+=("$rel")
    done < <(find "$FMT_SRC" -mindepth 2 -maxdepth 2 \( -name '.*' -o -name node_modules "${FMT_PRUNE[@]}" \) -prune -o \
               -type f -name '*.md' -print0 2>/dev/null | LC_ALL=C sort -z)
  elif [[ -d "$FMT_SRC/$DSM_RECORDS_DIR" ]]; then
    shopt -s nullglob
    for f in "$FMT_SRC/$DSM_RECORDS_DIR"/*.md; do
      rel="${f#"$FMT_SRC"/}"
      _rec_path "$rel" && [[ -f "$f" ]] && _REC_ALL+=("$rel")
    done
    shopt -u nullglob
  fi
  [[ ${#_REC_ALL[@]} -eq 0 ]] || _rec_classify "${_REC_ALL[@]}"
  for rel in "${_REC_ALL[@]}"; do
    if _rec_kind_by_tk "${_REC_TK[$FMT_SRC/$rel]:-/}"; then _REC_KIND[$rel]="$REPLY"; else _REC_KIND[$rel]=""; fi
    st="${rel##*/}" st="${st%.md}"
    if [[ "$st" =~ ^($FMT_ID_PAT)(-|$) ]]; then st="${BASH_REMATCH[1]}"; fi
    [[ -n "${_REC_BYID[$st]:-}" ]] || _REC_BYID[$st]="$rel"
  done
  _REC_SCANNED="$FMT_SRC"
}
_rec_files() {
  local rel
  REC_LIST=()
  [[ -n "${1:-}" ]] || return 0
  _rec_scan
  for rel in "${_REC_ALL[@]}"; do [[ "${_REC_KIND[$rel]}" != "$1" ]] || REC_LIST+=("$rel"); done
}
_rec_docs_of_records() {
  local rel
  REC_LIST=()
  _rec_scan
  for rel in "${_REC_ALL[@]}"; do [[ -n "${_REC_KIND[$rel]}" ]] || REC_LIST+=("$rel"); done
}
# 0 when the source is a store before format 4 (its settings in .anfs/, no store.yml): read where its
# files are, for dsm migrate (and validate's one error: not migrated)
_rec_old_layout() {
  [[ ! -f "$FMT_SRC/$DSM_STORE_FILE" && -f "$FMT_SRC/$DSM_OLD_FILE" ]]
}

# The scan forgotten (a writer made or moved a record file)
_rec_rescan() { _REC_SCANNED=""; _rec_forget "$@"; }

# Quire's type and kind of the record file <path> ("<type>/<kind>", "/" none), into REPLY
_rec_tk() {
  _rec_classify "$1"
  REPLY="${_REC_TK[$FMT_SRC/$1]:-/}"
}

# What the file <rel> of store directory <src> is, as a reference names it, into REPLY: item (the
# items' kind), unit, another kind's noun (a report), doc (any other record or file); 1 when it is
# no record (no file, no record's place)
_rec_noun_at() {
  local FMT_SRC="$1" rel="$2"
  REPLY=""
  [[ -f "$FMT_SRC/$rel" ]] || return 1
  if _rec_type_of "$rel"; then
    if [[ "$REPLY" == "$REC_ITYPE" ]]; then REPLY=item
    elif [[ "$REPLY" == "$REC_UTYPE" ]]; then REPLY=unit
    else REPLY="${REC_NOUN[$REPLY]}"; fi
  else
    REPLY=doc
  fi
}

# A record's id from its file's name, into REPLY: by its type's id: rule (engine: the leading id
# of the stem, else the stem; name: the stem). A unit's stem gives only an id of the engine's new
# shape: a unit named before units had ids is units/<name>.md, its name its id whatever it looks
# like (docs-cleanup)
_rec_stem_id() {
  local t="$1" stem="${2##*/}" pat="$FMT_ID_PAT"
  stem="${stem%.*}"
  REPLY="$stem"
  [[ "$t" != "$REC_UTYPE" ]] || pat="[0-9a-z]{$DSM_ID_LEN}"
  [[ "${REC_IDRULE[$t]}" == engine && "$stem" =~ ^($pat)(-|$) ]] && REPLY="${BASH_REMATCH[1]}"
  return 0
}

# --- The index's part: the records table ----------------------------------------------------

# What a record's body says, by markdown alone: its bold markers (a paragraph starting
# **<name>:**, the first of each: its text, the paragraph's lines joined, and its line) and the
# checkboxes of its ## Tasks section. One record a file: <file> US <markers JSON> US <done> US
# <total> ("" when it has no ## Tasks)
# shellcheck disable=SC2016
_REC_AWK_FACTS='
function js(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/[\001-\037]/, " ", s); return "\"" s "\"" }
function close_m() { if (mk != "") { mj = mj (mj == "" ? "" : ",") js(mk) ":{\"line\":" ml ",\"text\":" js(mt) "}"; mk = "" } }
function flush() { close_m(); if (f != "") printf "%s%s{%s}%s%s%s%s\n", f, US, mj, US, (tasks ? done : ""), US, (tasks ? total : "") }
FNR == 1 { flush(); f = FILENAME; mj = ""; mk = ""; delete seen; tasks = 0; done = 0; total = 0; sec = ""; fence = 0
           fm = ($0 ~ /^---[ \t]*$/); if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
{ sub(/\r$/, "") }
/^[ \t]*(```|~~~)/ { fence = !fence; close_m(); next }
fence { next }
/^## / { close_m(); sec = $0; sub(/^##[ \t]+/, "", sec); sub(/[ \t]+$/, "", sec); if (sec == "Tasks") tasks = 1; next }
# a marker paragraph goes on to a blank line, a heading or the next list item (lines joined by a space)
mk != "" && ($0 ~ /^[ \t]*$/ || $0 ~ /^#/ || $0 ~ /^[ \t]*([-*+] |[0-9]+\. )/) { close_m() }
mk != "" { s = $0; sub(/^[ \t]+/, "", s); gsub(/\t/, " ", s); mt = mt " " s; next }
{
  s = $0; sub(/^[ \t]*([-*+] |[0-9]+\. )?[ \t]*/, "", s)
  if (s ~ /^\*\*[^*:][^*]*:\*\*/) {
    k = substr(s, 3); k = substr(k, 1, index(k, ":**") - 1)
    if (!(k in seen)) { seen[k] = 1; mk = k; ml = FNR; mt = s; gsub(/\t/, " ", mt) }
  }
  if (sec == "Tasks" && $0 ~ /^[ \t]*[-*+] \[[ xX]\]/) { total++; if ($0 ~ /^[ \t]*[-*+] \[[xX]\]/) done++ }
}
END { flush() }
'

# The records <path>... (relative, each of a type: _rec_type_of) into the index's script: their
# row of records (id: the front matter's, else its name's; title: the front matter's, else its
# first # heading; kind and created_at the front matter's; name the first of the type's alias
# fields: one word), their fields in the tables Quire's schemas give (schema.sh: no front matter
# kept whole), what their bodies say (markers, tasks), their bodies (FTS5), and their link fields'
# entries (record_links). updated_at (the last commit that changed the file) and a created_at the
# front matter does not give (its first commit) are set once the commits are in (_idx_times_script)
_idx_records_script() {
  local rel t
  local -a abs=()
  _idx_schema_spec || { printf '.exit 1\n'; return 0; }
  printf 'CREATE TEMP TABLE IF NOT EXISTS rc_first(path, sha);\n'
  : > "$IDX_TMP/rec_in"
  for rel in "$@"; do
    if _rec_type_of "$rel"; then
      t="$REPLY"
      _rec_stem_id "$t" "$rel"
    elif _rec_declared "$rel"; then
      # a kind the schemas declare and no tool keeps (an ADR, a note, a release, a research
      # attachment): dsm's documents, its key its id, else _rec_declared_key's
      t="$REPLY"
      _rec_declared_key "$rel"
    else
      continue
    fi
    abs+=("$FMT_SRC/$rel")
    printf '%s\n' "$rel$US$t$US$REPLY$US${IDX_BLOB[$rel]:-}$US${IDX_COMMIT[$rel]:-}$US${IDX_FIRST[$rel]:-}" >> "$IDX_TMP/rec_in"
  done
  [[ ${#abs[@]} -gt 0 ]] || return 0
  # each type's alias and link fields and its Quire type, as the jq below reads them
  local spec='{}' ty q
  for ty in "${REC_TYPES[@]}"; do
    q="${REC_QUIRE[$ty]:-}"
    spec=$(jq -c --arg t "$ty" --arg a "${REC_AFIELDS[$ty]}" --arg l "${REC_LINKS[$ty]}" --arg q "$q" \
      '. + {($t): {a: ($a | split(" ") | map(select(. != ""))), l: ($l | split(" ") | map(select(. != ""))), q: ($q | split("/")[0]), k: ($q | split("/")[1] // "")}}' <<< "$spec")
  done
  # dsm's documents of the declared kinds: a name, no link fields, the type its front matter's
  spec=$(jq -c '. + {docs: {a: ["name"], l: [], q: "@", k: ""}}' <<< "$spec")
  _idx_schema_rows_jq
  # F <path> <kind> <created_at> <name> <id> <title>; L <path> <field> <position> <id> (lines);
  # then the tables' rows, each ended by RS (R: a value's newlines GS)
  # the specs from files, never arguments (the schemas' spec is past ARG_MAX in a large store)
  printf '%s\n' "$spec" > "$IDX_TMP/rec_spec.json"
  printf '%s\n' "$IDX_SPEC" > "$IDX_TMP/rec_schema.json"
  if ! _frontmatter "${abs[@]}" | jq -Rrjn --arg us "$US" --arg rs "$RS" --arg gs "$GS" --arg src "$FMT_SRC/" \
      --slurpfile specs "$IDX_TMP/rec_spec.json" --slurpfile qs "$IDX_TMP/rec_schema.json" --rawfile ins "$IDX_TMP/rec_in" "$REPLY"'
    def val($k; $v): if $k == "n" then null elif $k == "l" then ($v | if . == "" then [] else split($rs) end | map(gsub($gs; "\n")))
      else ($v | gsub($gs; "\n")) end;
    def one: if . == null then "" elif type == "array" then (.[0] // "" | tostring) else tostring end | gsub("[\n\u001e\u001f]"; " ");
    $specs[0] as $spec | $qs[0] as $q
    | (reduce (inputs | split($us)) as $r ({};
      if ($r[1] // "") == "" then (if ($r[2] // "") == "doc" and .[$r[0]] == null then .[$r[0]] = {} else . end)
      else .[$r[0]][$r[1]] = val($r[2] // ""; $r[3] // "") end)) as $m
    | [$ins | split("\n")[] | select(. != "") | split($us)] as $rs0
    | ($rs0[] | .[0] as $rel | .[1] as $t | .[2] as $sid
      | ($m[$src + $rel] // {}) as $fm | ($spec[$t] // {a: [], l: [], q: ""}) as $s
      | ([$s.a[0:1][] as $a | $fm[$a] | words[]][0] // "") as $nm
      | (($fm.id | one) | if . == "" then $sid else . end) as $id
      # its kind: the front matter one, else the type one (Quire 2 type: unit is a unit)
      | (["F", $rel, (($fm.kind | one) | if . == "" then ($s.k // "") else . end), ($fm.created_at | one), $nm, $id, ($fm.title | one)] | join($us)) + "\n",
        ($s.l[] as $l | ($fm[$l] | words) | to_entries[] | (["L", $rel, $l, (.key | tostring), .value] | join($us)) + "\n")),
      $rs,
      ($rs0[] | .[0] as $rel | .[1] as $t | .[2] as $sid
      | ($m[$src + $rel] // {}) as $fm | ($spec[$t] // {q: ""}) as $s
      | (if $s.q == "@" then ($fm.type | one) else $s.q end) as $ty | select($ty != "")
      | (($fm.id | one) | if . == "" then $sid else . end) as $id
      | rows($q; $id; (($fm.kind | one) | if . == "" then ($s.k // "") else . end); $fm; $ty; $us) | "R" + $us + (gsub("[\u001e]"; " ") | gsub("\n"; "\u001d")) + $rs)
  ' > "$IDX_TMP/rec_fm"; then
    anfs_warn "dsm index: the records' front matter could not be read"
    printf '.exit 1\n'
  fi
  # the lines (F and L) before the first row (R)
  awk -v RS="$RS" -v US="$US" 'substr($0, 1, 2) == "R" US { printf "%s%s", substr($0, 3), RS > "/dev/stderr"; next } { printf "%s", $0 }' \
    "$IDX_TMP/rec_fm" 2> "$IDX_TMP/rec_rows" > "$IDX_TMP/rec_lines"
  grep "^F$US" "$IDX_TMP/rec_lines" | cut -c3- > "$IDX_TMP/rec_f" || true
  grep "^L$US" "$IDX_TMP/rec_lines" | cut -c3- > "$IDX_TMP/rec_l" || true
  if ! printf '%s\0' "${abs[@]}" | xargs -0 awk -v US="$US" "$_REC_AWK_FACTS" > "$IDX_TMP/rec_facts"; then
    anfs_warn "dsm index: the records' bodies could not be read"
    printf '.exit 1\n'
  fi
  _idx_bodies "${abs[@]}" > "$IDX_TMP/rec_texts"
  {
    printf 'CREATE TEMP TABLE rc_in(path, type, sid, blob_sha, commit_sha, first_sha);\nCREATE TEMP TABLE rc_f(path, kind, created_at, name, id, title);\n'
    printf 'CREATE TEMP TABLE rc_l(path, field, position, target_id);\nCREATE TEMP TABLE rc_x(file, markers, done_tasks_count, tasks_count);\n'
    printf 'CREATE TEMP TABLE rc_t(file, heading, body);\n'
    printf ".import --ascii '%s' rc_in\n.import --ascii '%s' rc_f\n.import --ascii '%s' rc_l\n.import --ascii '%s' rc_x\n" \
      "$IDX_TMP/rec_in" "$IDX_TMP/rec_f" "$IDX_TMP/rec_l" "$IDX_TMP/rec_facts"
  } | _idx_ascii_rs $'\n'
  printf ".import --ascii '%s' rc_t\n" "$IDX_TMP/rec_texts" | _idx_ascii_rs "$RS"
  _idx_schema_import "$IDX_TMP/rec_rows" "$IDX_TMP"
  _idx_q "$FMT_SRC/"
  # its name as written (one word); the first commit kept (rc_first) for _idx_times_script
  printf "INSERT OR REPLACE INTO records(path, type, kind, id, title, name, created_at, markers, done_tasks_count, tasks_count, body, names, blob_sha, commit_sha)
  SELECT i.path, i.type, NULLIF(f.kind, ''), COALESCE(NULLIF(f.id, ''), i.sid),
    COALESCE(NULLIF(f.title, ''), NULLIF(t.heading, '')), NULLIF(f.name, ''),
    NULLIF(f.created_at, ''), COALESCE(x.markers, '{}'),
    CAST(NULLIF(x.done_tasks_count, '') AS INTEGER), CAST(NULLIF(x.tasks_count, '') AS INTEGER), t.body,
    trim(COALESCE(NULLIF(f.id, ''), i.sid) || char(32) || COALESCE(f.name, '')),
    i.blob_sha, NULLIF(i.commit_sha, '')
  FROM rc_in i LEFT JOIN rc_f f ON f.path = i.path LEFT JOIN rc_x x ON x.file = %s || i.path LEFT JOIN rc_t t ON t.file = %s || i.path;\n" "$REPLY" "$REPLY"
  printf 'INSERT INTO rc_first(path, sha) SELECT path, first_sha FROM rc_in WHERE first_sha <> %s;\n' "''"
  printf 'INSERT INTO record_links(path, field, position, target_id) SELECT path, field, CAST(position AS INTEGER), target_id FROM rc_l;\n'
  printf 'DROP TABLE rc_in; DROP TABLE rc_f; DROP TABLE rc_l; DROP TABLE rc_x; DROP TABLE rc_t;\n'
}

# --- Finding a record ---------------------------------------------------------------------------

# The record <ref> names in the source's index (brought current), of type <type> when given: an
# id; a path (relative to the store, or absolute in it; an attachment's: its record); a name
# (FORMAT.md 2.4: the one record that has it, never reused); <id>#<anchor> (a place in it: its
# record); an address (<org>/<space>/.../<type>/<name>: _fmt_address; its name, or its id, in
# the records of its Quire type, the caller's source the address's store: _fmt_source <dir> <ref>).
# Into RF_TYPE RF_ID RF_PATH (relative) RF_TITLE RF_BLOB; 1 when none. --no-refresh
# (record update's and commit's: a batch of writes, flannel): the index as it is, when there is
# one; brought current only when the record is not in it
_rec_find() {
  local ref="$1" want="${2:-}" t rel="" cond row tsel="1" stale=false
  RF_TYPE="" RF_ID="" RF_PATH="" RF_TITLE="" RF_BLOB=""
  [[ -n "$ref" ]] || return 1
  _rec_types
  _index_lib
  if [[ "${CLI_OPT[no-refresh]:-false}" == true && -z "${_REC_FIND_FRESH:-}" ]] && _idx_usable && [[ -s "$IDX_DB" ]]; then
    stale=true
  else
    _idx_ready
  fi
  # (dsm's documents, a declared kind's rows, are found as documents: _doc_find, dsm show's)
  tsel="type <> 'docs'"
  if [[ -n "$want" ]]; then _idx_q "$want"; tsel="type = $REPLY"; fi
  # an address: its name (or id) among the records of its type (item: the items' kind; document:
  # every other kind dsm keeps)
  if [[ "$ref" == */*/* ]] && _fmt_address "$ref"; then
    # (the address's store is the one read: another's name is never taken for it)
    [[ "${P_SCANON[$ADDR_PI]}" == "$FMT_SRC" || "$ADDR_PI" == "${FMT_PI:-}" ]] || return 1
    ref="$ADDR_NAME"
    _idx_q "$REC_ITYPE"
    if [[ "$ADDR_TYPE" == item ]]; then tsel+=" AND type = $REPLY"; else tsel+=" AND type <> $REPLY"; fi
  fi
  # a path: the store's (relative), or absolute in it
  if [[ "$ref" == */* ]]; then
    rel="$ref"
    [[ "$rel" != /* ]] || { anfs_canon_reply "$rel"; rel="${REPLY#"$FMT_SRC"/}"; }
    rel="${rel#./}"
  fi
  local q
  _idx_q "$ref"; q="$REPLY"
  local base="${ref%%#*}" qb qr qa="" qd=""
  _idx_q "$base"; qb="$REPLY"
  _idx_q "$rel"; qr="$REPLY"
  # an attachment of a record (<dir>/<id>-<slug>.<part>.md, <dir>/<id>.qa.yml): its record's id
  local att="" ad="${rel%/*}" ab="${rel##*/}"
  if [[ -n "$rel" ]]; then
    for t in "${REC_TYPES[@]}"; do
      [[ "$ad" == "${REC_DIR[$t]}" ]] || continue
      if [[ "${REC_IDRULE[$t]}" == engine && "$ab" =~ ^($FMT_ID_PAT)([-.]|$) ]]; then att="${BASH_REMATCH[1]}"
      elif [[ "$ab" == *.* ]]; then att="${ab%%.*}"
      fi
    done
  fi
  _idx_q "$att"; qa="$REPLY"
  _idx_q "$ad"; qd="$REPLY"
  # an id first, then a path (an attachment's: the record whose id its name starts with, in its
  # directory), then a name, then <id>#<anchor>'s id or name
  row=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' "
    WITH r AS (SELECT path, type, id, title, blob_sha, name FROM records WHERE $tsel)
    SELECT type, id, path, title, blob_sha FROM (
      SELECT 1 AS o, r.*, '' AS k FROM r WHERE id = $q
      UNION ALL SELECT 2, r.*, '' FROM r WHERE $qr <> '' AND path = $qr
      UNION ALL SELECT 3, r.*, '' FROM r WHERE $qa <> '' AND id = $qa AND path GLOB $qd || '/*'
      UNION ALL SELECT 4, r.*, '' FROM r WHERE r.name = $q
      UNION ALL SELECT 5, r.*, '' FROM r WHERE $qb <> $q AND id = $qb
      UNION ALL SELECT 6, r.*, '' FROM r WHERE $qb <> $q AND r.name = $qb
    ) ORDER BY o, path DESC LIMIT 1;" 2>/dev/null) || row=""
  if [[ -z "$row" ]]; then
    # not in the index as it was: brought current, and looked for again
    $stale || return 1
    _REC_FIND_FRESH=1 _rec_find "$ref" "$want"
    return
  fi
  IFS="$US" read -r RF_TYPE RF_ID RF_PATH RF_TITLE RF_BLOB <<< "$row"
  return 0
}

# Whether <word> is had by a record other than <id>, of any type, open or closed (a name is never
# reused, and unique in its store across types: thistle, anfs-mdzl4), or by a document (its
# name:), or names a record (an id), into REPLY (what has it); 1 when it is free. <type> is the
# asker's (kept for the callers: every type's names are one space)
_rec_alias_taken() {
  local w="$1" id="${3:-}" q qi
  REPLY=""
  _idx_q "$w"; q="$REPLY"
  _idx_q "$id"; qi="$REPLY"
  REPLY=$(_idx_sql -noheader -list "
    SELECT id FROM records WHERE id = $q AND id <> $qi
    UNION ALL SELECT r.id FROM records r WHERE r.name = $q AND r.id <> $qi
    UNION ALL SELECT coalesce(doc_id, path) FROM docs WHERE (name = $q OR doc_id = $q) AND coalesce(doc_id, '') <> $qi
    LIMIT 1;" 2>/dev/null) || REPLY=""
  [[ -n "$REPLY" ]]
}

# A name no record of type <type> holds into REPLY (FORMAT.md 2.4): a word of the list --words
# names (the tool's: a store's own, its quire.yml's words: egret), else core's (lib/anfs/words;
# _DSM_ALIAS_WORDS a test's), else, once every word is held, two of them joined by
# a dash (quiet-otter), then three; tried at random first, then in order. <taken>: more not to
# give. _DSM_ALIAS_TRY: the names tried first (tests)
_rec_new_alias() {
  local t="$1" taken=" ${2:-} " w tries=0 n i j k list="${CLI_OPT[words]:-${_DSM_ALIAS_WORDS:-$_ANFS_LIB_DIR/words}}"
  local -a tried=()
  if [[ "${FMT_WORDS_READ:-}" != "$list" ]]; then
    if [[ -n "${CLI_OPT[words]:-}" ]]; then [[ -f "$list" ]] || anfs_fail 1 "--words $(anfs_display "$list"): no such file"
    else [[ -f "$list" ]] || anfs_fail 1 "$list: core's word list is missing: upgrade anfs"
    fi
    mapfile -t FMT_WORDS < <(grep -v '^#' "$list" | grep -E '^[a-z]+$')
    FMT_WORDS_READ="$list"
  fi
  n=${#FMT_WORDS[@]}
  (( n > 0 )) || anfs_fail 1 "$(anfs_display "$list"): no word in it (one a line, the letters a-z)"
  (( n > 0 )) || anfs_fail 1 "$list: no words"
  read -ra tried <<< "${_DSM_ALIAS_TRY:-}"
  _rec_alias_try() {
    [[ "$taken" != *" $1 "* ]] || return 1
    _rec_alias_taken "$1" "$t" && return 1
    REPLY="$1"
  }
  for w in "${tried[@]}"; do _rec_alias_try "$w" && return 0; done
  # one word: at random, then every one; the words held are read once for the rest
  while (( tries < 100 )); do
    tries=$(( tries + 1 ))
    _rec_alias_try "${FMT_WORDS[SRANDOM % n]}" && return 0
  done
  local -A held=()
  local q
  _idx_q "$t"; q="$REPLY"
  while IFS= read -r w; do [[ -z "$w" ]] || held[$w]=1; done < <(_idx_sql -noheader -list \
    "SELECT name FROM records WHERE type = $q AND COALESCE(name, '') <> '' UNION SELECT id FROM records;" 2>/dev/null)
  _rec_alias_free() { [[ -z "${held[$1]:-}" && "$taken" != *" $1 "* ]] && REPLY="$1"; }
  for w in "${FMT_WORDS[@]}"; do _rec_alias_free "$w" && return 0; done
  # two words, then three: at random (most are free), then in order
  for k in 2 3; do
    for (( tries = 0; tries < 200; tries++ )); do
      w="${FMT_WORDS[SRANDOM % n]}-${FMT_WORDS[SRANDOM % n]}"
      (( k == 2 )) || w+="-${FMT_WORDS[SRANDOM % n]}"
      _rec_alias_free "$w" && return 0
    done
    for (( i = 0; i < n; i++ )); do
      for (( j = 0; j < n; j++ )); do
        if (( k == 2 )); then
          _rec_alias_free "${FMT_WORDS[i]}-${FMT_WORDS[j]}" && return 0
        else
          for w in "${FMT_WORDS[@]}"; do _rec_alias_free "${FMT_WORDS[i]}-${FMT_WORDS[j]}-$w" && return 0; done
        fi
      done
    done
  done
  anfs_fail 1 "no free name: every word of $n, and every two and three of them, is held"
}

# --- Writing a record's text --------------------------------------------------------------------

# A record's text <text> checked as its type's (front matter that opens and closes, as YAML): its
# front matter as JSON into REC_FM; 1 when it is not. The text goes to yq as a here-string, never
# through a pipe: yq stops reading at the front matter's end, and a writer into a pipe would take
# SIGPIPE on a text larger than the pipe's buffer (anfs-livyz)
_rec_fm_of() {
  local text="$1"
  REC_FM=""
  [[ "$text" == "---"$'\n'* ]] || return 1
  REC_FM=$(yq --front-matter=extract -o=json -I=0 '. // {}' 2>/dev/null <<< "$text") || return 1
  [[ "$REC_FM" == "{"* ]]
}

# FL (_fmt_lines') with front matter key <key> set to the value <yaml> (as written: "[a, b]",
# done; empty: the key taken out); a new key goes after <after> when it has it, else before the
# front matter's end, ahead of generated: and verified: (what a store writes, last)
_rec_fm_set() {
  local key="$1" yaml="$2" after="${3:-}" j at=-1 k
  local -a out=()
  for (( j = 1; j < FL_END; j++ )); do
    [[ "${FL[$j]}" =~ ^${key}[[:space:]]*: ]] && { at=$j; break; }
  done
  if (( at >= 0 )); then
    _fmt_fm_set "$key" "${yaml:+$key: $yaml}"
    return 0
  fi
  [[ -n "$yaml" ]] || return 0
  at=$FL_END
  for (( j = 1; j < FL_END; j++ )); do
    if [[ -n "$after" && "${FL[$j]}" =~ ^${after}[[:space:]]*: ]]; then
      at=$(( j + 1 ))
      while (( at < FL_END )) && [[ "${FL[$at]}" =~ ^[[:space:]] || "${FL[$at]}" =~ ^-[[:space:]] ]]; do at=$(( at + 1 )); done
      break
    fi
    if [[ "${FL[$j]}" =~ ^(generated|verified)[[:space:]]*: ]]; then at=$j; break; fi
  done
  out=("${FL[@]:0:$at}" "$key: $yaml" "${FL[@]:$at}")
  FL=("${out[@]}")
  FL_END=$(( FL_END + 1 ))
}

# The name of a record's front matter (REC_FM): its type's name field's value (one word; a list's
# first), into REPLY ("" none)
_rec_fm_aliases() {
  local t="$1" f="${REC_AFIELDS[$1]%% *}"
  REPLY=""
  [[ -n "$f" ]] || return 0
  REPLY=$(jq -r --arg f "$f" '.[$f] | if . == null then empty elif type == "array" then (.[0] // empty) | tostring else tostring end' <<< "$REC_FM")
}

# The name of a record being written (REC_FM; FL its lines) made right (FORMAT.md 2.4: a name is
# its record's for ever, open or closed, never reused): one another record has, or a record's id,
# refused (73) when <given> is it (a name the write sets), else left for [lint: name] to say; the
# name field there and empty (`name: ""`: its tool asks for one) given a word none has. The engine
# reads no other field to decide it. REC_WORD: the word it is said by ("" none)
_rec_aliases_fix() {
  local t="$1" id="$2" given="${3:-}" a first="${REC_AFIELDS[$1]%% *}"
  REC_WORD=""
  [[ -n "$first" ]] || return 0
  _rec_fm_aliases "$t"; a="$REPLY"
  if [[ -n "$a" ]]; then
    if _rec_alias_taken "$a" "$t" "$id" && [[ "$a" == "$given" ]]; then
      anfs_fail_next "$EX_EXISTS" "dsm show $a" "name $a: $REPLY has it already (a name is never reused)"
    fi
    REC_WORD="$a"
    return 0
  fi
  jq -e --arg f "$first" 'has($f)' <<< "$REC_FM" >/dev/null 2>&1 || return 0
  _rec_new_alias "$t"
  REC_WORD="$REPLY"
  _rec_fm_set "$first" "$REPLY"
}

# --- dsm record create ----------------------------------------------------------------------------

# The record kind <t>'s place in the store's schemas (its noun a type, item; else a kind of the
# document type, unit), through dsm's schemas (schema/reflect.sh): RQ_TYPE the type: its records are
# written with, RQ_KIND their kind: when the noun is a kind ("" when it is a type: its records'
# kind is theirs, kind=), once a process per type; a noun the schemas have neither of: its own, as
# declared, but a kind of a schema of the catalog the store has not: refused (dsm schema add)
_rec_quire_of() {
  local t="$1" noun="${REC_NOUN[$1]}" rc=0
  [[ "$(declare -p _RQ_TYPE 2>/dev/null)" == "declare -A"* ]] || declare -gA _RQ_TYPE=() _RQ_KIND=()
  if [[ -n "${_RQ_TYPE[$t]+x}" ]]; then RQ_TYPE="${_RQ_TYPE[$t]}" RQ_KIND="${_RQ_KIND[$t]}"; return 0; fi
  RQ_TYPE="$noun" RQ_KIND=""
  DSM_SCHEMA_STORE="${FMT_SRC:-}"
  dsm_schema_load "$noun" || rc=$?
  if (( rc == 1 )); then
    rc=0
    if dsm_schema_kind_type "$noun" document; then RQ_TYPE=document RQ_KIND="$noun"; else rc=$?; fi
    # a kind a schema of the catalog declares that the store's schemas have not: refused (beret,
    # sage Q11), naming the command that adds it
    if (( rc == 1 )) && _sch_kind_schema "$noun"; then
      local ks="$REPLY"
      _sch_store_name "${FMT_SRC:-}"
      anfs_fail_next 1 "dsm schema add $REPLY $ks" "kind $noun: in no schema of the store's (its store.yml's schemas:): its schema is $ks"
    fi
    (( rc != 1 )) || rc=0
  fi
  (( rc != 69 )) || anfs_fail 69 "${DSM_SCHEMA_WHY:-the schemas could not be read}: dsm writes a record's type and kind as its schemas have them"
  _RQ_TYPE[$t]="$RQ_TYPE" _RQ_KIND[$t]="$RQ_KIND"
}

# dsm record create --type <t> [key=value...] [--body-from <file> | --from <file>] [--slug s]
# [--name n] [--commit -m --items ids]: a new record of a type dsm keeps, from its values (key=value:
# _rec_values; the engine writes the front matter, type: first and Quire's (kind: next when its noun
# is a kind of the document type: a unit's type: document, kind: unit), the keys in the order given) and
# its body, or its text whole (--from: front matter and body, the values set on it), placed by the
# type's place:, its id given by its id: rule (engine: the store engine's, a fresh one; name: --name,
# else its front matter's id), its name by its alias: rule (--name gives an engine kind's record
# its name, and its file's slug), generated: written for an agent. Its front
# matter must be YAML; its type: and kind: Quire's for the type (_rec_quire_of; written when
# missing). 73 when its file is there, or a given name is held. --json: {id, type, name, path, url,
# commit}
_rec_cmd_create() {
  local t="${CLI_OPT[type]:-}" from="${CLI_OPT[from]:-}" bfrom="${CLI_OPT[body-from]:-}" text body="" id slug name file rel dir given commit=false a k
  local -a sets=()
  for a in "$@"; do
    [[ "$a" == *=* ]] || cli_usage_err "$a: key=value"
    k="${a%%=*}"
    [[ "$k" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_usage_err "$a: no front matter key"
    [[ "$k" != type ]] || cli_usage_err "type: its type's noun, written by dsm (--type)"
    sets+=("$a")
  done
  [[ -n "$t" ]] || cli_usage_err "--type: the record's type (dsm record list --type)"
  [[ -n "$from" || ${#sets[@]} -gt 0 ]] || cli_usage_err "its front matter: KEY=VALUE..., or --from its text whole (- is stdin)"
  [[ -z "$from" || -z "$bfrom" ]] || cli_usage_err "--from or --body-from, not both"
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}${CLI_OPT[items]:-}" ]] || cli_usage_err "-m, --items and --trailer are --commit's"
  if [[ "$from" == - ]]; then text=$(cat)
  elif [[ -n "$from" ]]; then [[ -f "$from" ]] || cli_usage_err "--from: no file $from"; text=$(< "$from")
  fi
  if [[ "$bfrom" == - ]]; then body=$(cat)
  elif [[ -n "$bfrom" ]]; then [[ -f "$bfrom" ]] || cli_usage_err "--body-from: no file $bfrom"; body=$(< "$bfrom")
  fi
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  _rec_types
  [[ -n "${REC_DIR[$t]:-}" ]] || t="${REC_OF_NOUN[$t]:-$t}"
  [[ -n "${REC_DIR[$t]:-}" ]] || cli_usage_err "--type $t: no record type dsm keeps (${REC_TYPES[*]:-none})"
  _rec_quire_of "$t"
  if [[ -n "$RQ_KIND" ]]; then
    for a in "${sets[@]}"; do [[ "${a%%=*}" != kind ]] || cli_usage_err "kind: a ${REC_NOUN[$t]}'s is $RQ_KIND, written by dsm"; done
  fi
  # its values (KEY=VALUE, in the order given, after type: and kind:) and its body, written by the engine
  if [[ -z "$from" ]]; then
    FL=("---" "type: $RQ_TYPE" "---") FL_END=2
    [[ -z "$RQ_KIND" ]] || { FL=("---" "type: $RQ_TYPE" "kind: $RQ_KIND" "---"); FL_END=3; }
    _rec_values "${sets[@]}"
    for a in "${REC_SET[@]}"; do _rec_fm_set "${a%%=*}" "${a#*=}"; done
    while [[ "$body" == $'\n'* ]]; do body="${body#$'\n'}"; done
    if [[ -n "$body" ]]; then local -a bl=(); mapfile -t bl <<< "$body"; FL+=("" "${bl[@]}"); fi
    text=$(printf '%s\n' "${FL[@]}")
  elif [[ ${#sets[@]} -gt 0 ]]; then
    _dsm_tmp record; printf '%s\n' "$text" > "$REPLY"
    _fmt_lines "$REPLY" || { rm -f -- "$REPLY"; anfs_fail 65 "--from: its front matter does not close"; }
    rm -f -- "$REPLY"
    _rec_values "${sets[@]}"
    for a in "${REC_SET[@]}"; do _rec_fm_set "${a%%=*}" "${a#*=}"; done
    text=$(printf '%s\n' "${FL[@]}")
  fi
  _rec_fm_of "$text" || anfs_fail 65 "its front matter is not YAML that opens and closes (---)"
  local ty ki
  ty=$(jq -r '.type // "" | tostring' <<< "$REC_FM") ki=$(jq -r '.kind // "" | tostring' <<< "$REC_FM")
  [[ -z "$ty" || "$ty" == "$RQ_TYPE" ]] || anfs_fail 65 "--from: type: $ty, not $RQ_TYPE${RQ_KIND:+ (a ${REC_NOUN[$t]} is type: $RQ_TYPE, kind: $RQ_KIND)}"
  [[ -z "$RQ_KIND" || -z "$ki" || "$ki" == "$RQ_KIND" ]] || anfs_fail 65 "--from: kind: $ki, not $RQ_KIND"
  _index_lib
  _idx_ready
  # its id: the store engine's (a fresh one), or its name (a kind of id: name)
  id=$(jq -r '.id // "" | tostring' <<< "$REC_FM")
  name="${CLI_OPT[name]:-}"
  local nf=""
  case "${REC_IDRULE[$t]}" in
    engine)
      if [[ -n "$name" ]]; then
        # --name: the record's name (its kind's name field), never its id
        nf="${REC_AFIELDS[$t]%% *}"
        [[ -n "$nf" ]] || cli_usage_err "--name: a ${REC_NOUN[$t]}'s id is given by the store, and it has no name field"
        [[ "$name" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || cli_usage_err "--name $name: lowercase letters, digits and . _ -"
        ! _rec_alias_taken "$name" "$t" || anfs_fail_next "$EX_EXISTS" "dsm show $name" "$name: $REPLY has that name already (a name is unique in its store)"
      fi
      if [[ -z "$id" ]]; then
        _rec_new_id; id="$REPLY"
      fi ;;
    *)
      id="${name:-$id}"
      [[ -n "$id" ]] || cli_usage_err "--name: the ${REC_NOUN[$t]}'s name (its id)"
      [[ "$id" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || cli_usage_err "--name $id: lowercase letters, digits and . _ -" ;;
  esac
  ! _rec_find "$id" "$t" 2>/dev/null || [[ "$RF_ID" != "$id" ]] ||
    anfs_fail_next "$EX_EXISTS" "dsm show $id" "$id: a ${REC_NOUN[$t]} has that id already"
  slug="${CLI_OPT[slug]:-}"
  [[ -n "$slug" || -z "$nf" ]] || { _fmt_slug "$name"; slug="$REPLY"; }
  if [[ -z "$slug" ]]; then _fmt_slug "$(jq -r '.title // "" | tostring' <<< "$REC_FM")"; slug="$REPLY"; fi
  rel="${REC_PLACE[$t]//\{id\}/$id}" rel="${rel//\{slug\}/$slug}" rel="${rel//\{name\}/$id}"
  file="$FMT_SRC/$rel"
  [[ ! -e "$file" ]] || anfs_fail_next "$EX_EXISTS" "dsm show $rel" "$(anfs_display "$file") exists"
  # the text with its id, its name, and generated:
  local tmp
  _dsm_tmp record; tmp="$REPLY"
  printf '%s\n' "$text" > "$tmp"
  _fmt_lines "$tmp" || { rm -f -- "$tmp"; anfs_fail 65 "--from: its front matter does not close"; }
  rm -f -- "$tmp"
  # its type: and kind:, Quire's, when its text has none
  if [[ -z "$ty" ]]; then FL=("${FL[0]}" "type: $RQ_TYPE" "${FL[@]:1}"); FL_END=$(( FL_END + 1 )); fi
  [[ -z "$RQ_KIND" || -n "$ki" ]] || _rec_fm_set kind "$RQ_KIND" type
  # its id after its kind (a document's), else its type: Quire's order (type, kind, id)
  [[ "${REC_IDRULE[$t]}" != engine ]] || _rec_fm_set id "$id" "$([[ -n "$RQ_KIND" ]] && echo kind || echo type)"
  [[ -z "$nf" ]] || _rec_fm_set "$nf" "$name" id
  _rec_fm_aliases "$t"; given="$REPLY"
  _rec_aliases_fix "$t" "$id" "$given"
  _dsm_generated
  if [[ -n "$REPLY" ]]; then
    local g="${REPLY#generated: }"
    _rec_fm_set generated "$g"
  fi
  mkdir -p -- "${file%/*}"
  anfs_write_atomic "$file" "$(printf '%s\n' "${FL[@]}")"$'\n' || anfs_fail 1 "cannot write $(anfs_display "$file")"
  _rec_rescan "$rel"
  local sha=""
  if $commit; then
    _rec_commit_paths "${CLI_OPT[message]:-$id: new ${REC_NOUN[$t]}}" "${CLI_OPT[items]:-$id}" "$rel"
    sha="$REPLY"
  fi
  _rec_url "$t" "$id"
  if anfs_json_on; then
    anfs_result id "$id" type "$t" name "$REC_WORD" path "$file" url "$REPLY" commit "$sha"
    return 0
  fi
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
  [[ -z "$sha" ]] || anfs_info "committed $sha"
}

# A fresh id (FORMAT.md 2.4; thistle, anfs-mdzl4): DSM_ID_LEN random characters of base36, a
# digit and a letter among them (_fmt_draw_id), no prefix, none a record's, a document's or a
# notice's of the store (its index, its files). Ten of 36 make a clash between stores as good as never: none is coordinated. _DSM_ID_TRY (tests): the
# ids to try first
_rec_new_id() {
  local tries=0 id t2 hit
  local -a tried=()
  read -ra tried <<< "${_DSM_ID_TRY:-}"
  while :; do
    if (( tries < ${#tried[@]} )); then id="${tried[$tries]}"
    else _fmt_draw_id; id="$REPLY"
    fi
    if ! _idx_sql -noheader -list "SELECT 1 FROM records WHERE id = '$id' UNION ALL SELECT 1 FROM docs WHERE doc_id = '$id' LIMIT 1;" 2>/dev/null | grep -q 1 &&
       ! compgen -G "$FMT_SRC/$DSM_RECORDS_DIR/$id.*" >/dev/null &&
       ! { [[ -f "$FMT_SRC/MIGRATION.md" ]] && grep -q -- "$id" "$FMT_SRC/MIGRATION.md"; }; then
      hit=false
      for t2 in "${REC_TYPES[@]}"; do compgen -G "$FMT_SRC/${REC_DIR[$t2]}/$id[-.]*" >/dev/null && hit=true; done
      $hit || { REPLY="$id"; return 0; }
    fi
    tries=$(( tries + 1 ))
    (( tries < 100 + ${#tried[@]} )) || anfs_fail 1 "no free id after 100 tries"
  done
}

# A record's page in the anfs ui into REPLY (its type's word in the path: /<space>/<type>/<id>);
# "" when ANFS_DSM_UI_URL is
_rec_url() {
  REPLY=""
  [[ -n "${ANFS_DSM_UI_URL:-}" ]] || return 0
  _fmt_ui_base "${FMT_PI:-}"
  REPLY+="/$1/$2"
}

# Commit <rel>... (the store's) with <message> and a Dsm-Item: trailer per id of <ids> (comma or
# space separated), REPLY its short hash
_rec_commit_paths() {
  local msg="$1" ids="$2" tr="" i
  shift 2
  for i in ${ids//,/ }; do tr+="${tr:+$'\n'}Dsm-Item: $i"; done
  local -a abs=()
  for i in "$@"; do abs+=("$FMT_SRC/$i"); done
  _dsm_commit "$msg" "$tr" "${abs[@]}"
}

# The values of KEY=VALUE assignments as the front matter is written with them, into REC_SET
# (KEY=its text; KEY= takes it out): the store engine writes the values a tool hands it, never
# the tool's text (zinc, anfs-o3ny7). A plain word is itself (double-quoted when YAML would read
# it as another thing: "a b", "true"); a value that opens with [ { " or ' is YAML (JSON is), read
# and written in one form: a list and a map in flow style, a string plain or double-quoted as a
# word is (a reference's one string, <store id>:<id>, plain), a reference's map {store_id,
# record_id} in that order (FORMAT.md 2.11), so a reference
# crosses as a map, never as text. 65 when such a value is not YAML. One jq for the JSON ones, a yq
# for each other
_REC_JQ_VALUE='
  def w: if type == "string" then
           (if (test("^[A-Za-z0-9_][A-Za-z0-9_./@+-]*$") and (ascii_downcase | IN("true", "false", "null", "yes", "no", "on", "off") | not))
               or test("^[A-Za-z0-9_]*[A-Za-z][A-Za-z0-9_./@+-]*:[A-Za-z0-9_][A-Za-z0-9_./@+-]*$")
            then . else tojson end)
         elif type == "array" then "[" + (map(w) | join(", ")) + "]"
         elif type == "object" then
           (if (keys == ["record_id", "store_id"]) then {store_id, record_id} else . end)
           | "{" + (to_entries | map("\(.key | w): \(.value | w)") | join(", ")) + "}"
         else tojson end;
  $ARGS.positional[] | (try (fromjson | "=" + w) catch "!")'
_rec_values() {
  local a k v j
  local -a raw=() at=() out=()
  REC_SET=()
  for a in "$@"; do
    k="${a%%=*}" v="${a#*=}"
    [[ "$v" != - ]] || v=""
    if [[ "$v" =~ ^[\[\{\"\'] ]]; then
      at+=("${#REC_SET[@]}") raw+=("$v")
      REC_SET+=("$k=")
    else
      [[ -z "$v" ]] || v=$(_fmt_yaml_scalar "$v")
      REC_SET+=("$k=$v")
    fi
  done
  (( ${#raw[@]} > 0 )) || return 0
  mapfile -t out < <(jq -nr "$_REC_JQ_VALUE" --args "${raw[@]}")
  for j in "${!raw[@]}"; do
    a="${REC_SET[${at[$j]}]}" v="${out[$j]:-!}"
    if [[ "$v" == "!" ]]; then
      # YAML that is not JSON ([a, b], 'a: b'): read by yq, written as the JSON ones are
      v=$(yq -p=yaml -o=json -I0 '.' <<< "${raw[$j]}" 2>/dev/null) && [[ -n "$v" ]] &&
        v=$(jq -nr "$_REC_JQ_VALUE" --args "$v") && [[ "$v" == "="* ]] ||
        anfs_fail 65 "${a%=}: ${raw[$j]}: not a YAML value (a list [a, b], a map {k: v}, a quoted string)"
    fi
    REC_SET[${at[$j]}]="$a${v#=}"
  done
}

# --- dsm record update, commit ------------------------------------------------------------------

# dsm record update <ref> [key=value | key=]... [--from file | --body-from file] [--if blob]: a
# record's front matter keys set (a value, _rec_values: done, "a: b", [a, b], JSON) or taken out (key=),
# its text replaced whole (--from: front matter and body, its id kept) or its body (--body-from:
# below the front matter); --if: refused (75) when its file is no longer that blob (a read gone
# stale). Its name made right by its type's rule (a word held by another given up for a new
# one). A title changed renames its file by its type's place: (_rec_place_follow). Written, not
# committed: dsm record commit, or --commit (-m, --items). --json: {id, type, path, name, blob,
# commit, changed, moved_from}
_rec_cmd_update() {
  local ref="$1" a k v text="" body="" commit=false
  shift
  REC_MOVED=""
  local -a sets=()
  for a in "$@"; do
    [[ "$a" == *=* ]] || cli_usage_err "$a: key=value (key= takes it out)"
    k="${a%%=*}"
    [[ "$k" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_usage_err "$a: no front matter key"
    [[ "$k" != id ]] || cli_usage_err "id: a record's id never changes"
    sets+=("$a")
  done
  [[ -z "${CLI_OPT[from]:-}" || -z "${CLI_OPT[body-from]:-}" ]] || cli_usage_err "--from or --body-from, not both"
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  if [[ -n "${CLI_OPT[from]:-}" ]]; then
    if [[ "${CLI_OPT[from]}" == - ]]; then text=$(cat); else text=$(< "${CLI_OPT[from]}"); fi
  elif [[ -n "${CLI_OPT[body-from]:-}" ]]; then
    if [[ "${CLI_OPT[body-from]}" == - ]]; then body=$(cat); else body=$(< "${CLI_OPT[body-from]}"); fi
  fi
  _fmt_source "${CLI_OPT[source]:-}" "$ref"
  _fmt_require_v2
  _rec_find "$ref" || anfs_fail_next "$EX_NOTFOUND" "dsm list" "$ref: no record of $(anfs_display "$FMT_SRC") has that id, name or path"
  local t="$RF_TYPE" id="$RF_ID" rel="$RF_PATH" old att=false
  # a path of an attachment of the record (<id>-<slug>.<part>.md, <unit>.features.md): its text
  # whole, --from, as its tool writes it (no front matter of dsm's)
  if [[ "$ref" == */* ]]; then
    local r2="$ref"
    [[ "$r2" != /* ]] || { anfs_canon_reply "$r2"; r2="${REPLY#"$FMT_SRC"/}"; }
    r2="${r2#./}"
    if [[ "$r2" != "$RF_PATH" ]]; then
      [[ -f "$FMT_SRC/$r2" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm show $id" "$ref: no file of $(anfs_display "$FMT_SRC")"
      [[ -n "$text" && ${#sets[@]} -eq 0 ]] || cli_usage_err "$ref: a record's attachment is written whole: --from, no key=value"
      rel="$r2" att=true
    fi
  fi
  local file="$FMT_SRC/$rel"
  old=$(git -C "$FMT_SRC" hash-object -- "$rel" 2>/dev/null) || old=""
  [[ -z "${CLI_OPT[if]:-}" || "${CLI_OPT[if]}" == "$old" || "${CLI_OPT[if]}" == "${old:0:${#CLI_OPT[if]}}" ]] ||
    anfs_fail_next 75 "dsm show $id --json" "$id: its file changed since it was read (--if ${CLI_OPT[if]}, now ${old:0:12}): read it again"
  local before
  before=$(< "$file")
  if $att; then
    REC_WORD=""
    _rec_write_text "$file" "$before" "$text"
    return
  fi
  if [[ -n "$text" ]]; then
    _rec_fm_of "$text" || anfs_fail 65 "--from: its front matter is not YAML that opens and closes (---)"
    local nid
    nid=$(jq -r '.id // "" | tostring' <<< "$REC_FM")
    [[ -z "$nid" || "$nid" == "$id" ]] || anfs_fail 65 "--from: id: $nid, not $id (a record's id never changes)"
    printf '%s\n' "$text" > "$file.dsm-tmp"
    _fmt_lines "$file.dsm-tmp" || true
    rm -f -- "$file.dsm-tmp"
  else
    _fmt_lines "$file" || anfs_fail 1 "$(anfs_display "$file"): its front matter does not close"
    if [[ -n "${CLI_OPT[body-from]:-}" ]]; then
      local -a fm=("${FL[@]:0:$(( FL_END + 1 ))}") bl=()
      mapfile -t bl <<< "$body"
      FL=("${fm[@]}" "" "${bl[@]}")
    fi
  fi
  _rec_values "${sets[@]}"
  for a in "${REC_SET[@]}"; do _rec_fm_set "${a%%=*}" "${a#*=}"; done
  # the name it had: one the write changes is given (refused when another has it)
  local was="" given="" otitle=""
  if _rec_fm_of "$before"; then _rec_fm_aliases "$t"; was="$REPLY"; otitle=$(jq -r '.title // "" | tostring' <<< "$REC_FM"); fi
  _rec_fm_of "$(printf '%s\n' "${FL[@]}")" || anfs_fail 65 "$id: its front matter would not be YAML"
  _rec_fm_aliases "$t"; [[ "$REPLY" == "$was" ]] || given="$REPLY"
  _rec_aliases_fix "$t" "$id" "$given"
  _rec_place_follow "$t" "$id" "$otitle"
  _rec_write_text "$file" "$before" "$(printf '%s\n' "${FL[@]}")"
}

# A record whose title changed, of a type whose place: has its slug (items/{id}-{slug}.md): its
# file renamed to the new title's slug, in the same directory (rel, file; REC_MOVED the old rel,
# its deletion committed with it). A file not named by the place (another directory, a name not
# <id>-...) keeps its name; one there already is refused (73)
_rec_place_follow() {
  local t="$1" id="$2" otitle="$3" ntitle place nrel
  REC_MOVED=""
  place="${REC_PLACE[$t]:-}"
  [[ "$place" == *"{slug}"* ]] || return 0
  ntitle=$(jq -r '.title // "" | tostring' <<< "$REC_FM")
  [[ -n "$ntitle" && "$ntitle" != "$otitle" ]] || return 0
  _fmt_slug "$ntitle"
  nrel="${place//\{id\}/$id}" nrel="${nrel//\{slug\}/$REPLY}" nrel="${nrel//\{name\}/$id}"
  [[ "$nrel" != "$rel" ]] || return 0
  [[ "${nrel%/*}" == "${rel%/*}" && "${rel##*/}" == "$id-"*.md ]] || return 0
  [[ ! -e "$FMT_SRC/$nrel" ]] || anfs_fail_next "$EX_EXISTS" "dsm show $nrel" "$(anfs_display "$FMT_SRC/$nrel") exists: $id keeps $rel"
  mv -- "$file" "$FMT_SRC/$nrel" || anfs_fail 1 "cannot rename $(anfs_display "$file")"
  REC_MOVED="$rel" rel="$nrel" file="$FMT_SRC/$nrel"
}

# The update's end: <file> (the store's, rel) written with <now> when it is not <before>, committed
# with --commit; the result said (t id rel: the update's)
_rec_write_text() {
  local file="$1" before="$2" now="$3" changed=false
  local -a moved=()
  # renamed (_rec_place_follow): the old path's deletion goes in its commit, when git has it
  [[ -z "${REC_MOVED:-}" ]] || ! git -C "$FMT_SRC" ls-files --error-unmatch -- "$REC_MOVED" >/dev/null 2>&1 || moved=("$REC_MOVED")
  if [[ "$now" != "$before" || -n "${REC_MOVED:-}" ]]; then
    anfs_write_atomic "$file" "$now"$'\n' || anfs_fail 1 "cannot write $(anfs_display "$file")"
    _rec_rescan "$rel" ${REC_MOVED:+"$REC_MOVED"}
    changed=true
  fi
  local sha=""
  if $commit && $changed; then
    _rec_commit_paths "${CLI_OPT[message]:-$id: updated}" "${CLI_OPT[items]:-$id}" "$rel" "${moved[@]}"
    sha="$REPLY"
  fi
  local blob
  blob=$(git -C "$FMT_SRC" hash-object -- "$rel" 2>/dev/null) || blob=""
  if anfs_json_on; then
    anfs_result id "$id" type "$t" name "$REC_WORD" path "$file" blob "$blob" commit "$sha" changed? "$changed" moved_from "${REC_MOVED:-}"
    return 0
  fi
  if $changed; then anfs_info "$id: written ($(anfs_display "$file"))${REC_MOVED:+, renamed from $REC_MOVED}"; else anfs_info "$id: unchanged"; fi
  [[ -z "$sha" ]] || anfs_info "committed $sha"
}

# dsm record commit <ref>... -m <message> [--items ids] [--trailer t]: the records' files (each
# a record's ref, or a path of the store) in one commit (git commit --only), a Dsm-Item: per id of
# --items (default: the records named). --json: {commit, paths}
_rec_cmd_commit() {
  local r ids="" rel
  local -a rels=()
  [[ $# -gt 0 ]] || cli_usage_err "the records to commit: an id, name or path each"
  [[ -n "${CLI_OPT[message]:-}" ]] || cli_usage_err "-m: the commit's subject"
  _fmt_source "${CLI_OPT[source]:-}" "$1"
  _fmt_require_v2
  for r in "$@"; do
    if _rec_find "$r" 2>/dev/null; then
      rel="$RF_PATH"; _fmt_in "$RF_ID" "$ids" || ids+="${ids:+ }$RF_ID"
      # a path of an attachment (its record found): the attachment's file
      if [[ "$r" == */* ]]; then
        rel="$r"; [[ "$rel" != /* ]] || { anfs_canon_reply "$rel"; rel="${REPLY#"$FMT_SRC"/}"; }
        rel="${rel#./}"
      fi
    else
      rel="$r"
      [[ "$rel" != /* ]] || { anfs_canon_reply "$rel"; rel="${REPLY#"$FMT_SRC"/}"; }
      [[ -e "$FMT_SRC/$rel" ]] || git -C "$FMT_SRC" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1 ||
        anfs_fail_next "$EX_NOTFOUND" "dsm list" "$r: no record or file of $(anfs_display "$FMT_SRC")"
    fi
    _fmt_in "$rel" "${rels[*]:-}" || rels+=("$rel")
  done
  [[ -z "${CLI_OPT[items]:-}" ]] || ids="${CLI_OPT[items]//,/ }"
  _rec_commit_paths "${CLI_OPT[message]}" "$ids" "${rels[@]}"
  local sha="$REPLY" p out=""
  for p in "${rels[@]}"; do out+="$FMT_SRC/$p"$'\n'; done
  if anfs_json_on; then anfs_result commit "$sha" "paths[]" "$out"; return 0; fi
  [[ -z "$sha" ]] || anfs_info "committed $sha"
}

# --- dsm record list ------------------------------------------------------------------------------

# The table of dsm record list (bin/dsm's --table): its columns in order
REC_LIST_COLS="id type name title path url store fields markers done_tasks_count tasks_count links commit blob body git"

# dsm record list [dir] [--type t,t] [--where key=v,v]... [--keys a,b] [--up] [--at rev]: the
# records of the types dsm keeps, from the index (brought current), by path: RECORD TYPE NAME
# TITLE. --type: only those types (a type or its noun); --where: only those whose front matter key
# is one of the values (a list: holds one; key=: has none); --keys: only those keys in fields,
# and body (its body), git (what git says of it: commits, the commits of the store's repos whose
# Dsm-Item: names it, its id, its name, or <id>#<anchor>, each {repo, sha, merged, subject,
# ref}; branches, the branches whose names name it, repo:branch). --up: the stores above too,
# nearest first; --at: as the store's commit rev held them (no git)
_rec_cmd_list() {
  _fmt_source "${1:-}"
  _fmt_require_v2
  _rec_types
  local -a chain=("${FMT_PI:-}")
  if [[ "${CLI_OPT[up]:-false}" == true ]]; then
    [[ -z "${CLI_OPT[at]:-}" ]] || cli_usage_err "--at reads one store's past: not with --up"
    _store_chain "${FMT_PI:-}"
    chain=("${CHAIN[@]}")
    [[ ${#chain[@]} -gt 0 ]] || chain=("")
  fi
  _index_lib
  if [[ -n "${CLI_OPT[sql]:-}" ]]; then _rec_list_tool_sql "${chain[@]}"; return; fi
  if [[ -n "${CLI_OPT[view]:-}" ]]; then _rec_list_view "${chain[@]}"; return; fi
  _rec_list_sql
  local k j rows="" one json=false
  if anfs_json_on && [[ -z "${_ANFS_TABLE:-}" || "$_ANFS_TABLE" == json ]] && [[ -z "${CLI_SORT:-}${CLI_COLUMNS:-}${CLI_LIMIT:-}${CLI_OFFSET:-}${CLI_AFTER:-}" ]] &&
     [[ ${#CLI_FILTER[@]} -eq 0 ]]; then json=true
  fi
  ! { $REC_SQL_TEXT || $REC_SQL_FILES; } || $json ||
    cli_usage_err "--keys text, files: the records' files as they are, in --json only (no --sort, --columns, a filter or a page)"
  _index_lib
  local -a objs=()
  for k in "${!chain[@]}"; do
    j="${chain[$k]}"
    if (( k > 0 )); then FMT_SRC="${P_SCANON[$j]}" FMT_PI="$j"; fi
    if [[ -n "${CLI_OPT[at]:-}" ]]; then _rec_at_db || continue
    else
      _idx_usable || { (( k > 0 )) && continue; anfs_fail 1 "$(anfs_display "$FMT_SRC") is not the top of a git work tree: it has no index"; }
      _idx_refresh || { (( k > 0 )) && continue; _idx_ready; }
    fi
    if $json; then
      one=$(_rec_list_query json) || anfs_fail_next 1 "dsm index --rebuild $(anfs_display "$FMT_SRC")" "the index of $(anfs_display "$FMT_SRC") could not be read"
      [[ -z "$one" ]] || objs+=("$one")
    else
      one=$(_rec_list_query rows) || anfs_fail_next 1 "dsm index --rebuild $(anfs_display "$FMT_SRC")" "the index of $(anfs_display "$FMT_SRC") could not be read"
      [[ -z "$one" ]] || rows+="$one"$'\n'
    fi
    [[ -z "${REC_AT_TMP:-}" ]] || { rm -rf -- "$REC_AT_TMP"; FMT_SRC="$REC_AT_REAL"; IDX_DB="$REC_AT_DB0"; REC_AT_TMP=""; }
  done
  if $json; then
    local IFS=,
    printf '[%s]\n' "${objs[*]}"
    return 0
  fi
  _ANFS_LIST_ORDER=path
  printf '%s' "$rows" | anfs_table
}

# --sql <file>: a tool's SQL over the index of each store of <chain...> (FMT_PI indexes; the
# first is FMT_SRC's), its index current first, run read-only in SQLite's safe mode (no file read
# or written, no ATTACH, no dot command that reaches outside), after temp.dsm_params: source (the
# store's directory, with its /), store (its name), url (its records' ui link base, or none). Its
# output is printed as it is, store after store, a row's columns US-separated (NULL empty): the
# tool's rows or JSON (wim's views: its rules)
_rec_list_tool_sql() {
  local f="${CLI_OPT[sql]}" tmp
  [[ -z "${CLI_OPT[view]:-}${CLI_OPT[at]:-}${CLI_OPT[where]:-}${CLI_OPT[keys]:-}${CLI_SORT:-}${CLI_COLUMNS:-}" ]] && ! anfs_list_filtering && ! anfs_list_paging ||
    cli_usage_err "--sql: the tool's SQL says what it reads and prints (not with --view, --at, --where, --keys or a list flag)"
  [[ "$f" == - || ( -f "$f" && -r "$f" ) ]] || cli_usage_err "--sql $f: no such file"
  _dsm_tmpdir sql; tmp="$REPLY"
  # shellcheck disable=SC2064 # its name now
  anfs_on_exit "rm -rf -- '$tmp'"
  # read once, for each store and its sum
  if [[ "$f" == - ]]; then cat > "$tmp/sql"; f="$tmp/sql"; fi
  _rec_sql_stores "$f" "$tmp" "$@"
}

# The SQL file <file> over the index of each store of <chain...>, as --sql runs it (above), its
# output printed store after store; <tmp> a directory of the run's own
_rec_sql_stores() {
  local f="$1" tmp="$2" k j src store url sum c dir gen old
  shift 2
  local -a chain=("$@")
  _rec_sqlite_escape
  for k in "${!chain[@]}"; do
    j="${chain[$k]}"
    if (( k > 0 )); then FMT_SRC="${P_SCANON[$j]}" FMT_PI="$j"; fi
    _idx_usable || { (( k > 0 )) && continue; anfs_fail 1 "$(anfs_display "$FMT_SRC") is not the top of a git work tree: it has no index"; }
    _idx_refresh || { (( k > 0 )) && continue; _idx_ready; }
    _idx_q "$FMT_SRC/"; src="$REPLY"
    store=""
    [[ -z "${FMT_PI:-}" ]] || store="${P_NAME[$FMT_PI]}"
    _idx_q "$store"; store="$REPLY"
    url=NULL
    if [[ -n "${ANFS_DSM_UI_URL:-}" ]]; then _fmt_ui_base "${FMT_PI:-}"; _idx_q "$REPLY"; url="$REPLY"; fi
    printf "CREATE TEMP TABLE dsm_params(key TEXT PRIMARY KEY, value TEXT);
INSERT INTO dsm_params VALUES ('source', %s), ('store', %s), ('url', %s);\n" "$src" "$store" "$url" > "$tmp/run"
    cat -- "$f" >> "$tmp/run"
    # what the same SQL printed at the index's generation, while nothing changed it since
    # (_idx_refresh's IDX_UNCHANGED): kept beside the index, under the SQL's sum; another
    # generation's are removed
    c=""
    if [[ -n "${IDX_UNCHANGED:-}" && -n "${IDX_M[generation]:-}" ]] && sum=$(cksum < "$tmp/run"); then
      gen="${IDX_M[generation]//[^0-9A-Za-z]/_}" sum="${sum// /_}"
      dir="${IDX_DB%.sqlite3}.sql" c="$dir/$gen.$sum"
      if [[ -f "$c" ]] && cat -- "$c"; then continue; fi
    fi
    sqlite3 -batch -bail -safe -readonly -noheader -list -separator "$US" -nullvalue '' "${REC_SQLITE_ESC[@]}" -cmd '.timeout 10000' "$IDX_DB" \
      < "$tmp/run" > "$tmp/out" || anfs_fail 1 "--sql: the SQL failed on the index of $(anfs_display "$FMT_SRC")"
    cat -- "$tmp/out"
    [[ -n "$c" ]] && mkdir -p -m 700 -- "$dir" 2>/dev/null || continue
    for old in "$dir"/*; do [[ "$old" == "$dir/$gen."* || ! -f "$old" ]] || rm -f -- "$old"; done
    mv -f -- "$tmp/out" "$c" 2>/dev/null || true
  done
}

# --- A tool's view (dsm record list --view, dsm view list; anfs-klmu0) --------------------------

# The views the installed packages declare (meta.dsm.view: {sql: <its file in the package>, rows:
# <the view whose rows the list gives>, kinds: {<kind>: <the view of that kind's rows>}}), each
# named for its package (anfs/wim's is wim), a kind's <package>.<kind> (wim.units: the same SQL,
# its units' rows): core's lib/anfs/declared.sh reads them (ppm list --meta, cached). Into
# REC_VIEWS (the names, in ppm's order, a package's kinds after it), REC_VIEW_PKG, REC_VIEW_FILE
# (its SQL, absolute) and REC_VIEW_ROWS, by name. One whose file is not in its package's
# directory or not there, or whose rows (or a kind's) is no SQL name, is said (anfs_warn) and left
# out; a name declared twice is the first's
_rec_views() {
  [[ -z "${REC_VIEWS_LOADED:-}" ]] || return 0
  REC_VIEWS_LOADED=1 REC_VIEWS=()
  declare -gA REC_VIEW_PKG=() REC_VIEW_FILE=() REC_VIEW_ROWS=()
  local pkg dir value name sql rows f kind krows
  declare -F anfs_declared >/dev/null || source "$ANFS_LIB/declared.sh"
  while IFS=$'\t' read -r pkg dir value; do
    [[ "$pkg" == */* && -n "$value" ]] || continue
    name="${pkg#*/}"
    [[ -z "${REC_VIEW_PKG[$name]:-}" ]] || continue
    IFS=$'\t' read -r sql rows < <(printf '%s' "$value" | yq -p json -r 'select(tag == "!!map")
      | [((.sql // "") | tostring), ((.rows // "") | tostring)] | join("\t")' 2>/dev/null) || true
    f="$dir/$sql"
    if [[ -z "$dir" || -z "$sql" || "$sql" == /* || "/$sql/" == */../* || ! -f "$f" || ! -r "$f" ]]; then
      anfs_warn "$pkg: its view's sql ('$sql') is no file of its package: left out"; continue
    fi
    [[ "$rows" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] ||
      { anfs_warn "$pkg: its view's rows ('$rows') is no view's name: left out"; continue; }
    REC_VIEWS+=("$name")
    REC_VIEW_PKG[$name]="$pkg" REC_VIEW_FILE[$name]="$f" REC_VIEW_ROWS[$name]="$rows"
    while IFS=$'\t' read -r kind krows; do
      [[ -n "$kind" ]] || continue
      if [[ ! "$kind" =~ ^[a-z][a-z0-9-]*$ || ! "$krows" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
        anfs_warn "$pkg: its view's kind $kind ('$krows') is no kind and view's name: left out"; continue
      fi
      [[ -z "${REC_VIEW_PKG[$name.$kind]:-}" ]] || continue
      REC_VIEWS+=("$name.$kind")
      REC_VIEW_PKG[$name.$kind]="$pkg" REC_VIEW_FILE[$name.$kind]="$f" REC_VIEW_ROWS[$name.$kind]="$krows"
    done < <(printf '%s' "$value" | yq -p json -r 'select(tag == "!!map") | (.kinds // {}) | select(tag == "!!map")
      | to_entries[] | [(.key | tostring), (.value | tostring)] | join("\t")' 2>/dev/null)
  done < <(anfs_declared dsm.view 2>/dev/null)
  return 0
}

# dsm view list: the declared views, VIEW PACKAGE ROWS; --json {tool, package, file, rows}
_rec_cmd_view_list() {
  local n
  _rec_views
  for n in "${REC_VIEWS[@]}"; do anfs_row "$n" "${REC_VIEW_PKG[$n]}" "${REC_VIEW_ROWS[$n]}" "${REC_VIEW_FILE[$n]}"; done | anfs_table
}

# dsm record list --view <tool> [--where k=v,v]... [--keys a,b] [--up]: the tool's view of each
# store of <chain...> (its SQL, then its rows view's json in n's order), as --sql runs it: read-only,
# safe mode, the store's dsm_params first. --where over each row's JSON as over a record's front
# matter, the same SQL (a list: holds one; KEY=: has none; true is 1); --keys: those keys alone,
# each as it is (null where a row has none), in the order asked. --json only: one array of the
# rows' objects, store after store
_rec_list_view() {
  local name="${CLI_OPT[view]}" tmp line k vs v w="1" in proj="v.json" fl=""
  local -a vals=() objs=()
  anfs_json_on && [[ -z "${_ANFS_TABLE:-}" || "$_ANFS_TABLE" == json ]] ||
    cli_usage_err "--view $name: a view's rows are JSON: with --json"
  [[ -z "${CLI_OPT[at]:-}${CLI_OPT[type]:-}${CLI_SORT:-}${CLI_COLUMNS:-}${CLI_LIMIT:-}${CLI_OFFSET:-}${CLI_AFTER:-}" ]] &&
    [[ ${#CLI_FILTER[@]} -eq 0 ]] ||
    cli_usage_err "--view $name: the view says what it gives (not with --at, --type or a list flag; --where, --keys and --up are its)"
  _rec_views
  [[ -n "${REC_VIEW_FILE[$name]:-}" ]] ||
    anfs_fail_next "$EX_NOTFOUND" "dsm view list" "--view $name: no view of that name (${REC_VIEWS[*]:-none declared})"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *=* ]] || cli_usage_err "--where $line: key=value[,value...] (key=: none)"
    k="${line%%=*}" vs="${line#*=}"
    [[ "$k" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_usage_err "--where $line: no key of the view's rows"
    if [[ -z "$vs" ]]; then
      w+=" AND COALESCE(CAST(json_extract(v.json, '\$.\"$k\"') AS TEXT), '') IN ('', '[]')"
      continue
    fi
    in=""
    IFS=, read -ra vals <<< "$vs"
    for v in "${vals[@]}"; do _idx_q "$v"; in+="${in:+, }$REPLY"; done
    w+=" AND EXISTS (SELECT 1 FROM json_each(v.json, '\$.\"$k\"') e WHERE CAST(e.value AS TEXT) IN ($in))"
  done <<< "${CLI_OPT[where]:-}"
  if [[ -n "${CLI_OPT[keys]:-}" ]]; then
    for k in ${CLI_OPT[keys]//,/ }; do
      [[ "$k" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_usage_err "--keys $k: no key of the view's rows"
      _idx_q "$k"; fl+="${fl:+, }$REPLY, json(v.json -> '\$.\"$k\"')"
    done
    proj="json_object($fl)"
  fi
  _dsm_tmpdir view; tmp="$REPLY"
  # shellcheck disable=SC2064 # its name now
  anfs_on_exit "rm -rf -- '$tmp'"
  { cat -- "${REC_VIEW_FILE[$name]}"
    printf '\n;\nSELECT coalesce(group_concat(j, %s), %s) FROM (SELECT %s AS j FROM %s v WHERE %s ORDER BY v.n);\n' \
      "','" "''" "$proj" "${REC_VIEW_ROWS[$name]}" "$w"
  } > "$tmp/sql"
  # into a file (a failure is the command's, not a subshell's), then each store's line
  _rec_sql_stores "$tmp/sql" "$tmp" "$@" > "$tmp/rows"
  while IFS= read -r line; do
    [[ -z "$line" ]] || objs+=("$line")
  done < "$tmp/rows"
  local IFS=,
  printf '[%s]\n' "${objs[*]}"
}

# REC_SQLITE_ESC: the sqlite3 shell's flags that print a value's control characters as they are
# (from 3.50 it writes them as ^X unless told), its version kept in dsm's cache beside the
# indexes until the binary changes
_rec_sqlite_escape() {
  local bin v="" c="$ANFS_DSM_CACHE_HOME/sqlite3.version" line
  REC_SQLITE_ESC=()
  bin=$(type -P sqlite3) || return 0
  if [[ -f "$c" && ! "$bin" -nt "$c" ]] && { IFS= read -r line < "$c"; } 2>/dev/null && [[ "${line%% *}" == "$bin" ]]; then
    v="${line#* }"
  else
    v=$(sqlite3 -version 2>/dev/null) || v=""
    v="${v%% *}"
    mkdir -p -- "$ANFS_DSM_CACHE_HOME" 2>/dev/null && printf '%s %s\n' "$bin" "$v" > "$c.$$" 2>/dev/null && mv -f -- "$c.$$" "$c" 2>/dev/null
    rm -f -- "$c.$$"
  fi
  [[ ! "$v" =~ ^3\.([0-9]+) ]] || (( BASH_REMATCH[1] < 50 )) || REC_SQLITE_ESC=(-escape off)
}

# The list's SQL pieces from its options: REC_SQL_WHERE, REC_SQL_FIELDS (the fields expression),
# REC_SQL_BODY, REC_SQL_GIT (whether body and git are asked)
_rec_list_sql() {
  local t ts="" line k vs v w="1" fl="" f
  local -a vals=()
  # --type: the table's filter of its type column, read here (a type or its noun) and done in the
  # query
  local want="${CLI_OPT[type]:-${CLI_FILTER[type]:-}}"
  unset 'CLI_FILTER[type]'
  if [[ -n "$want" ]]; then
    for t in ${want//[,$'\n']/ }; do
      [[ -n "${REC_DIR[$t]:-}" ]] || t="${REC_OF_NOUN[$t]:-$t}"
      [[ -n "${REC_DIR[$t]:-}" ]] || cli_usage_err "--type $t: no record type dsm keeps (${REC_TYPES[*]:-none})"
      _idx_q "$t"; ts+="${ts:+, }$REPLY"
    done
    w+=" AND r.type IN ($ts)"
  else
    # the documents are records of the index too (1o6wghg85q), listed by dsm document list
    w+=" AND r.type <> 'docs'"
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *=* ]] || cli_usage_err "--where $line: key=value[,value...] (key=: none)"
    k="${line%%=*}" vs="${line#*=}"
    [[ "$k" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_usage_err "--where $line: no front matter key"
    # on the fields' columns (schema.sh's tables; a list: one of its entries)
    local in=""
    if [[ -n "$vs" ]]; then
      IFS=, read -ra vals <<< "$vs"
      for v in "${vals[@]}"; do _idx_q "$v"; in+="${in:+, }$REPLY"; done
    fi
    _idx_where_sql r "$k" "$in"
    w+=" AND $REPLY"
  done <<< "${CLI_OPT[where]:-}"
  REC_SQL_WHERE="$w" REC_SQL_BODY=false REC_SQL_GIT=false REC_SQL_TEXT=false REC_SQL_FILES=false
  REC_SQL_FIELDS="json((SELECT rf.fields FROM record_fields rf WHERE rf.path = r.path))"
  # body, git, text and files of every type asked, or (<type>:<key>) of that type's records alone:
  # REC_SQL_ON[key] the SQL condition on r.type, REC_SQL_ONT[key] the types (space-separated; "":
  # all)
  declare -gA REC_SQL_ON=([body]=1 [git]=1 [text]=1 [files]=1) REC_SQL_ONT=([body]="" [git]="" [text]="" [files]="")
  local -A qual=()
  if [[ -n "${CLI_OPT[keys]:-}" ]]; then
    for f in ${CLI_OPT[keys]//,/ }; do
      t=""
      if [[ "$f" == *:* ]]; then
        t="${f%%:*}" f="${f#*:}"
        [[ -n "${REC_DIR[$t]:-}" ]] || t="${REC_OF_NOUN[$t]:-$t}"
        [[ -n "${REC_DIR[$t]:-}" ]] || cli_usage_err "--keys $t:$f: no record type dsm keeps (${REC_TYPES[*]:-none})"
        case "$f" in body|git|text|files) ;; *) cli_usage_err "--keys $t:$f: a type's own is body, git, text or files" ;; esac
      fi
      case "$f" in
        body|git|text|files)
          if [[ -z "$t" ]]; then qual[$f]=all
          elif [[ "${qual[$f]:-}" != all ]]; then qual[$f]+="${qual[$f]:+ }$t"
          fi ;;
        *) [[ "$f" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_usage_err "--keys $f: no front matter key"
           _idx_q "$f"; fl+="${fl:+, }$REPLY" ;;
      esac
    done
    for f in body git text files; do
      [[ -n "${qual[$f]:-}" ]] || continue
      case "$f" in body) REC_SQL_BODY=true ;; git) REC_SQL_GIT=true ;; text) REC_SQL_TEXT=true ;; files) REC_SQL_FILES=true ;; esac
      [[ "${qual[$f]}" != all ]] || continue
      REC_SQL_ONT[$f]="${qual[$f]}"
      local in=""
      for t in ${qual[$f]}; do _idx_q "$t"; in+="${in:+, }$REPLY"; done
      REC_SQL_ON[$f]="r.type IN ($in)"
    done
    [[ -z "$fl" ]] || REC_SQL_FIELDS="json((SELECT json_group_object(e.key, e.value) FROM record_fields rf, json_each(rf.fields) e WHERE rf.path = r.path AND e.key IN ($fl)))"
  fi
}

# The rows of the store in FMT_SRC (its index current, IDX_DB): <form> json (one JSON array's
# items, comma-joined) or rows (US-separated, REC_LIST_COLS's order)
_rec_list_query() {
  local form="$1" src base store="" body="NULL" git="NULL" sel
  _idx_q "$FMT_SRC/"; src="$REPLY"
  base="NULL"
  if [[ -n "${ANFS_DSM_UI_URL:-}" ]]; then _fmt_ui_base "${FMT_PI:-}"; _idx_q "$REPLY"; base="$REPLY"; fi
  [[ -z "${FMT_PI:-}" ]] || store="${P_NAME[$FMT_PI]}"
  _idx_q "$store"; store="$REPLY"
  ! $REC_SQL_BODY || body="r.body"
  if $REC_SQL_GIT && [[ -z "${REC_AT_TMP:-}" ]]; then
    git="json_object('commits', (SELECT json_group_array(json_object('repo', g.name, 'sha', g.short_sha, 'merged', json(CASE g.merged WHEN 1 THEN 'true' ELSE 'false' END), 'subject', g.subject, 'ref', g.record_id))
        FROM (SELECT name, short_sha, merged, subject, record_id FROM rg WHERE rg.path = r.path ORDER BY repo_position, merged DESC, position, item_position) g),
      'branches', (SELECT json_group_array(word) FROM (SELECT rp.name || ':' || b.branch_name AS word, min(rp.position * 1000000 + br.position) AS o
        FROM branch_records b JOIN branches br ON br.repo_path = b.repo_path AND br.name = b.branch_name JOIN rp ON rp.path = b.repo_path
        WHERE b.record_id = r.id GROUP BY word ORDER BY o)))"
  fi
  local links="(SELECT json_group_object(field, json(ts)) FROM (SELECT field, json_group_array(target_id) AS ts FROM (SELECT field, target_id FROM record_links l WHERE l.path = r.path ORDER BY field, position) GROUP BY field))"
  # its files beside it (its attachments, its questions: <id>-<slug>.<part>.<ext> or
  # <id>.<part>.<ext> in its directory), each {file, part}, from the index's documents,
  # attachments and questions
  local files="NULL" rd="$src" beside="SELECT path FROM docs UNION SELECT path FROM attachments UNION SELECT DISTINCT path FROM questions"
  # --at: the files as the commit held them (its tree's, at_files: _rec_at_db's), read from there
  if [[ -n "${REC_AT_TMP:-}" ]]; then _idx_q "$REC_AT_TMP/tree/"; rd="$REPLY" beside="SELECT path FROM at_files"; fi
  if $REC_SQL_FILES; then
    files="(SELECT COALESCE(json_group_array(json_object('file', f.path, 'part', rtrim(rtrim(substr(f.part, instr(f.part, '.') + 1), replace(substr(f.part, instr(f.part, '.') + 1), '.', '')), '.'), 'text', CAST(readfile($rd || f.path) AS TEXT))), '[]') FROM (
      SELECT a.path, CASE WHEN instr(substr(a.path, length(rtrim(r.path, replace(r.path, '/', ''))) + 1), '.') > 0
        THEN substr(a.path, length(rtrim(r.path, replace(r.path, '/', ''))) + 1) ELSE '' END AS part
      FROM ($beside) a
      WHERE a.path <> r.path AND a.path GLOB rtrim(r.path, replace(r.path, '/', '')) || '*'
        AND instr(substr(a.path, length(rtrim(r.path, replace(r.path, '/', ''))) + 1), '/') = 0
        AND (substr(a.path, length(rtrim(r.path, replace(r.path, '/', ''))) + 1) GLOB r.id || '.*'
          OR substr(a.path, length(rtrim(r.path, replace(r.path, '/', ''))) + 1) GLOB r.id || '-*.*')
      ORDER BY a.path) f)"
  fi
  local url="NULL"
  [[ "$base" == NULL ]] || url="$base || '/' || r.type || '/' || r.id"
  local pre=""
  if $REC_SQL_GIT && [[ -z "${REC_AT_TMP:-}" ]]; then
    pre="CREATE TEMP TABLE rp AS SELECT path, position, name FROM repos WHERE counted = 1;
CREATE TEMP TABLE named AS SELECT r.name AS name, max(r.path) AS path FROM records r WHERE COALESCE(r.name, '') <> '' GROUP BY r.name;
CREATE INDEX temp.named_name ON named(name);
CREATE TEMP TABLE rid AS SELECT id, min(path) AS path FROM records GROUP BY id;
CREATE INDEX temp.rid_id ON rid(id);
CREATE TEMP TABLE rg AS SELECT * FROM (SELECT COALESCE(
      CASE WHEN x.kind = 'id' THEN (SELECT path FROM rid WHERE rid.id = x.record_id) END,
      CASE WHEN x.kind = 'row' THEN (SELECT path FROM named WHERE name = x.record_id) END,
      CASE WHEN x.kind = 'row' AND instr(x.record_id, '#') > 1 THEN (SELECT path FROM rid WHERE rid.id = substr(x.record_id, 1, instr(x.record_id, '#') - 1)) END) AS path,
    rp.name, rp.position AS repo_position, c.short_sha, c.merged, c.position, c.subject, x.record_id, x.position AS item_position
  FROM commit_items x JOIN commits c ON c.repo_path = x.repo_path AND c.sha = x.commit_sha JOIN rp ON rp.path = x.repo_path$(_rec_git_one)) WHERE path IS NOT NULL;
CREATE INDEX temp.rg_path ON rg(path);"
  fi
  if [[ "$form" == json ]]; then
    _idx_sql -noheader -list <<< "$pre
SELECT group_concat(o, ',') FROM (SELECT json_object('id', r.id, 'type', r.type, 'name', r.name, 'title', r.title,
  'path', $src || r.path, 'url', $url, 'store', $store, 'fields', $REC_SQL_FIELDS,
  'markers', json(r.markers), 'done_tasks_count', r.done_tasks_count, 'tasks_count', r.tasks_count, 'links', json(COALESCE($links, '{}')),
  'commit', r.commit_sha, 'blob', r.blob_sha, 'file', r.path$( $REC_SQL_BODY && echo ", 'body', CASE WHEN ${REC_SQL_ON[body]} THEN $body END")$( $REC_SQL_TEXT && echo ", 'text', CASE WHEN ${REC_SQL_ON[text]} THEN CAST(readfile($rd || r.path) AS TEXT) END")$( [[ "$git" == NULL ]] || echo ", 'git', CASE WHEN ${REC_SQL_ON[git]} THEN json($git) END")$( $REC_SQL_FILES && echo ", 'files', CASE WHEN ${REC_SQL_ON[files]} THEN $files END")) AS o
  FROM records r WHERE $REC_SQL_WHERE ORDER BY r.path);"
  else
    _idx_sql -noheader -list -separator "$US" -nullvalue '' <<< "$pre
SELECT r.id, r.type, r.name, replace(r.title, char(10), ' '), $src || r.path, $url, $store,
  $REC_SQL_FIELDS, r.markers, r.done_tasks_count, r.tasks_count, COALESCE($links, '{}'), r.commit_sha, r.blob_sha,
  $( $REC_SQL_BODY && echo "replace(replace(r.body, char(10), '\\n'), char(31), ' ')" || echo "NULL"), $( [[ "$git" == NULL ]] && echo "NULL" || echo "$git")
  FROM records r WHERE $REC_SQL_WHERE ORDER BY r.path;"
  fi
}

# One record's commits only (_REC_SQL_ONE: its path, a show's): the trailers that can name it, its
# id, its name or <id>#<anchor>, in place of every commit's (the SQL's WHERE, or nothing)
_rec_git_one() {
  [[ -n "${_REC_SQL_ONE:-}" ]] || return 0
  local p id
  _idx_q "$_REC_SQL_ONE"; p="$REPLY"
  printf '%s' "
  WHERE x.record_id IN (SELECT r1.id FROM records r1 WHERE r1.path = $p UNION SELECT r1.name FROM records r1 WHERE r1.path = $p AND COALESCE(r1.name, '') <> '')
    OR (instr(x.record_id, '#') > 1 AND substr(x.record_id, 1, instr(x.record_id, '#') - 1) IN (SELECT r1.id FROM records r1 WHERE r1.path = $p))"
}

# --at <rev>: the records as the store's commit <rev> held them, in a throwaway index of their
# own (the records table only): FMT_SRC the tree (git archive of the types' directories), IDX_DB
# its database; REC_AT_TMP, REC_AT_REAL and REC_AT_DB0 to put them back. 1 (said) when there is no
# such commit
_rec_at_db() {
  local at="${CLI_OPT[at]}" sha t
  local -a dirs=() paths=()
  git -C "$FMT_SRC" rev-parse --is-inside-work-tree >/dev/null 2>&1 || anfs_fail 1 "$(anfs_display "$FMT_SRC") is not a git repository: no past to read"
  sha=$(git -C "$FMT_SRC" rev-parse -q --verify "$at^{commit}" 2>/dev/null) ||
    anfs_fail_next 1 "git -C $(anfs_display "$FMT_SRC") log" "--at $at: no commit of the store"
  _dsm_tmpdir dsm-at; REC_AT_TMP="$REPLY" REC_AT_REAL="$FMT_SRC" REC_AT_DB0="${IDX_DB:-}"
  for t in "${REC_TYPES[@]}"; do _fmt_in "${REC_DIR[$t]}" "${dirs[*]:-}" || dirs+=("${REC_DIR[$t]}"); done
  while IFS= read -r t; do paths+=("$t"); done < <(git -C "$FMT_SRC" ls-tree --name-only "$sha" -- "${dirs[@]}" 2>/dev/null)
  mkdir -p "$REC_AT_TMP/tree" "$REC_AT_TMP/x"
  if [[ ${#paths[@]} -gt 0 ]]; then
    git -C "$FMT_SRC" archive "$sha" -- "${paths[@]}" | tar -x -C "$REC_AT_TMP/tree" ||
      { rm -rf -- "$REC_AT_TMP"; anfs_fail 1 "--at $at: its files could not be read"; }
  fi
  _index_lib
  _idx_schema_spec || { rm -rf -- "$REC_AT_TMP"; anfs_fail 69 "--at $at: the records' tables are the schemas', and Quire could not be read"; }
  FMT_SRC="$REC_AT_TMP/tree" IDX_DB="$REC_AT_TMP/at.sqlite3" IDX_TMP="$REC_AT_TMP/x" _IDX_SPEC_KEY="$REC_AT_TMP/tree"
  local -a recs=() files=()
  while IFS= read -r t; do files+=("$t"); ! _rec_type_of "$t" || recs+=("$t"); done < <(cd "$FMT_SRC" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
  declare -gA IDX_BLOB=() IDX_COMMIT=() IDX_FIRST=()
  {
    printf '.bail on\n'
    printf '%s\n' "$IDX_SCHEMA_SQL" | awk '/^[A-Z]/ { on = ($0 ~ /^CREATE (TABLE|INDEX) [a-z_]+ ?(ON )?\(?(records|record_links)[ (]/ || $0 ~ /^CREATE TABLE (records|record_links)\(/) } on'
    _idx_schema_ddl
    [[ ${#recs[@]} -eq 0 ]] || _idx_records_script "${recs[@]}"
    # every file of the tree (the records' files beside them: --keys files)
    printf 'CREATE TABLE at_files(path TEXT PRIMARY KEY);\n'
    for t in "${files[@]}"; do _idx_q "$t"; printf 'INSERT INTO at_files VALUES (%s);\n' "$REPLY"; done
  } > "$REC_AT_TMP/script.sql"
  (cd "$REC_AT_TMP/x" && _idx_sql < "$REC_AT_TMP/script.sql") >/dev/null 2>"$REC_AT_TMP/err" ||
    { anfs_warn "--at $at: $(head -3 "$REC_AT_TMP/err")"; rm -rf -- "$REC_AT_TMP"; FMT_SRC="$REC_AT_REAL"; return 1; }
  # the rows' paths are the store's
  FMT_SRC="$REC_AT_REAL"
}

# --- dsm record show ------------------------------------------------------------------------------

# dsm record show <ref> [--text]: one record of a type dsm keeps: its id, name, type, path, url,
# title, what git says of it (commits naming it, branches naming it), its files (its
# attachments: <id>-<slug>.<part>.md, <id>.qa.yml beside it), the documents attached to it or
# naming it, refs and backlinks (FORMAT.md 2.11), its body and ## sections, its front matter
# (fields). --text: its file as it is. 1 when none
_rec_cmd_show() {
  local ref="$1" k j c also="" src0 pi0 found=false
  local -a chain=()
  _fmt_source "${CLI_OPT[source]:-}" "$ref"
  _fmt_require_v2
  src0="$FMT_SRC" pi0="${FMT_PI:-}"
  # a qualified ref, <store>:<id> (anfs-ivt4w: the store's id, or its wsm repository id), is read
  # from that store; a bare id from this store, else from each store on the machine that has it
  # (_rec_chain: those above this one first)
  if [[ "$ref" == *:* && "$ref" != *#* ]] && _ref_entry "$ref" && [[ -n "$RE_Q" ]]; then
    _ref_stores
    k="${REF_BYID[$RE_Q]:-}"
    [[ -n "$k" ]] || anfs_fail_next "$EX_NOSTORE" "dsm store list --json" "$ref: no store $RE_Q on this machine"
    FMT_SRC="${P_SCANON[$k]}" FMT_PI="$k" ref="$RE_T" src0="$FMT_SRC" pi0="$k"
  elif [[ "${CLI_OPT[up]:-false}" == true ]]; then
    # --up: any ref in the stores above this one too, nearest first
    if [[ -n "${FMT_PI:-}" ]]; then _store_chain "$FMT_PI"; chain=("${CHAIN[@]:1}"); fi
  elif _rec_chain "$ref"; then chain=("${CHAIN[@]:1}")
  fi
  if _rec_find "$ref"; then found=true
  else
    for j in "${chain[@]}"; do
      FMT_SRC="${P_SCANON[$j]}" FMT_PI="$j"
      _rec_in_store "$FMT_SRC" || continue
      if _rec_find "$ref"; then found=true; break; fi
    done
  fi
  $found || anfs_fail_next "$EX_NOTFOUND" "dsm list" "$ref: no record of $(anfs_display "$src0")$( [[ ${#chain[@]} -eq 0 ]] || echo " or of another store here") has that id, name or path"
  # a bare id two stores have (anfs-ivt4w: one given before ids were the engine's alone): say so
  if [[ ${#chain[@]} -gt 0 && "$ref" == "$RF_ID" && "${CLI_OPT[up]:-false}" != true ]]; then
    local fpi="${FMT_PI:-}" fsrc="$FMT_SRC"
    if _ref_resolve "" "$RF_ID" "$pi0" && [[ -n "$RR_ALSO" ]]; then
      for c in $RR_ALSO; do also+="${also:+, }${P_NAME[$c]} (${P_STORE[$c]:-${P_SID[$c]}})"; done
      anfs_warn "$RF_ID: several stores have it; shown from ${P_NAME[$fpi]}, it is also in $also: qualify it, <store id>:$RF_ID"
    fi
    FMT_PI="$fpi" FMT_SRC="$fsrc"
  fi
  _rec_show_found
}

# The stores a bare id is looked for in (anfs-ivt4w), into CHAIN: this store first (the caller's),
# then every other store on the machine, those above this one first (nearest first), then the
# others: an id says nothing of its store (thistle, anfs-mdzl4), each store's index is asked; 1
# when there is none but this one, or <ref> is no id
_rec_chain() {
  local ref="$1" c
  local -a near=()
  CHAIN=()
  [[ "$ref" =~ $FMT_ID_RE ]] || return 1
  _ref_stores
  if [[ -n "${FMT_PI:-}" ]]; then _store_chain "$FMT_PI"; near=("${CHAIN[@]}"); fi
  CHAIN=("${FMT_PI:-}")
  for c in "${near[@]:1}" "${REF_ORDER[@]}"; do
    [[ "$c" == "${FMT_PI:-}" || " ${CHAIN[*]:1} " == *" $c "* ]] || CHAIN+=("$c")
  done
  [[ ${#CHAIN[@]} -gt 1 ]]
}

# The record _rec_find found (RF_*), shown
_rec_show_found() {
  local row id="$RF_ID" t="$RF_TYPE" rel="$RF_PATH"
  if [[ "${CLI_OPT[text]:-false}" == true ]]; then cat -- "$FMT_SRC/$rel"; return 0; fi
  _rec_types
  CLI_OPT[where]="" CLI_OPT[type]="" CLI_OPT[keys]="body,git"
  _rec_list_sql
  _idx_q "$rel"
  REC_SQL_WHERE="r.path = $REPLY" _REC_SQL_ONE="$rel"
  row=$(_rec_list_query json) || anfs_fail 1 "$id: its index row could not be read"
  [[ -n "$row" ]] || anfs_fail 1 "$id: not in the index"
  if [[ "${CLI_OPT[url]:-false}" == true ]]; then _fmt_url_only "$(jq -r '.url // ""' <<< "$row")"; return 0; fi
  local k v
  while IFS=$'\t' read -r k v; do
    case "$k" in
      +*) anfs_items "${k#+}" ${v} ;;
      *) anfs_field "$k" "$v" ;;
    esac
  done < <(jq -r '["id", .id], ["name", (.name // "")], ["type", .type], ["path", .path], ["url", (.url // "")],
      ["title", (.title // "")], ["blob", (.blob // "")], ["commit", (.commit // "")],
      ["+branches", ((.git.branches // []) | join(" "))] | @tsv' <<< "$row")
  local repo sha m subj
  while IFS=$'\t' read -r repo sha m subj; do
    [[ -n "$sha" ]] || continue
    anfs_entry --text "$repo@$sha $subj" commit_log "$sha" "$([[ "$m" == true ]] || echo "not merged")" \
      repo="$repo" subject="$subj" merged="$m"
  done < <(jq -r '(.git.commits // [])[] | [.repo, .sha, (.merged | tostring), .subject] | @tsv' <<< "$row")
  # its files beside it: the attachments, its questions
  local f main="${rel##*/}" dir="${rel%/*}"
  local -a att=()
  shopt -s nullglob
  for f in "$FMT_SRC/$dir/$id"-* "$FMT_SRC/$dir/$id".*; do
    f="${f##*/}"
    [[ "$f" != "$main" ]] || continue
    _fmt_in "$f" "${att[*]:-}" || att+=("$f")
  done
  shopt -u nullglob
  anfs_items files "${att[@]}"
  # the documents attached to it or naming it, read alone (index.sh's)
  declare -p I_UNIT &>/dev/null || declare -gA I_UNIT=()
  _idx_show_docs "$id" records || anfs_fail 1 "$id: its documents could not be read"
  _doc_show_documents "$id" "${REC_NOUN[$t]}"
  _fmt_show_refs "$id" "$FMT_SRC/$rel"
  local body
  body=$(jq -r '.body // ""' <<< "$row")
  anfs_block body "$body"
  _fmt_sections "$body"
  for k in "${SECT_KEYS[@]}"; do anfs_block --label - "sections.$k" "${SECT[$k]}"; done
  # the front matter: fields{}, a key each as written
  while IFS=$'\t' read -r k v; do
    case "$k" in
      l:*) anfs_items --label - "fields.${k#l:}" ${v} ;;
      b:*) anfs_block --label - "fields.${k#b:}" "$(printf '%b' "$v")" ;;
      s:*) anfs_field --label - "fields.${k#s:}" "$v" ;;
    esac
  done < <(jq -r '.fields | to_entries[] | if (.value | type) == "array" then ["l:" + .key, (.value | map(tostring | gsub(" "; "\u00a0")) | join(" "))]
      elif .value == null then empty elif (.value | type) == "string" and (.value | test("\n")) then ["b:" + .key, (.value | gsub("\\\\"; "\\\\\\\\") | gsub("\n"; "\\n"))]
      else ["s:" + .key, (.value | tostring)] end | @tsv' <<< "$row")
  # the store's version (what a tool keeps what it derived from the records under)
  _idx_version || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be read"
  anfs_field --label - version "$REPLY"
  anfs_detail
}

# --- dsm git branch list --------------------------------------------------------------------------

# dsm git branch list [ID]: the branches of the store's repos (its space's tree, its sources) but
# each one's default: REPOSITORY BRANCH COMMIT RECORDS UNMERGED, RECORDS the store's records' ids
# its name holds (each word with the next: anfs-7k3q-cloud-init), UNMERGED those its commits not
# on the default branch name (their Dsm-Item:). ID: only the branches naming it either way
_rec_cmd_branches() {
  local want="${1:-}" r label def b sha ws k id ids unm
  local -a repos=() wl=()
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  [[ -n "${FMT_PI:-}" ]] || anfs_fail_next "$EX_NOSTORE" "dsm store list" "$(anfs_display "$FMT_SRC"): no store dsm finds: it has no repos"
  if [[ -n "$want" ]]; then
    _rec_find "$want" || anfs_fail_next "$EX_NOTFOUND" "dsm list" "$want: no record of $(anfs_display "$FMT_SRC")"
    want="$RF_ID"
  fi
  # the ids a branch's name may name: the store's records'
  local -A known=()
  _index_lib
  _idx_ready
  while IFS= read -r id; do [[ -z "$id" ]] || known[$id]=1; done < <(_idx_sql -noheader -list "SELECT DISTINCT id FROM records;" 2>/dev/null)
  IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
  local seen=" ${P_SCOMMON[$FMT_PI]} "
  {
    for r in "${repos[@]}"; do
      [[ -n "$r" && -d "$r" ]] || continue
      _locate "$r" || continue
      [[ "$seen" != *" $L_COMMON "* ]] || continue
      seen+="$L_COMMON "
      label="${r##*/}" def="$L_DEFAULT"
      git -C "$r" show-ref -q --verify "refs/heads/$def" 2>/dev/null || def=HEAD
      while IFS=' ' read -r sha b; do
        [[ -n "$b" && "$b" != "$def" ]] || continue
        ids=""
        IFS='/_-' read -ra wl <<< "$b"
        for (( k = 0; k + 1 < ${#wl[@]}; k++ )); do
          id="${wl[$k]}-${wl[$((k + 1))]}"
          [[ -n "${known[$id]:-}" ]] || continue
          _fmt_in "$id" "$ids" || ids+="${ids:+ }$id"
        done
        unm=""
        local vals v
        local -a vl=()
        while IFS="$US" read -r _ vals; do
          IFS="$RS" read -ra vl <<< "$vals" || true
          for v in "${vl[@]}"; do
            v="${v//[[:space:]]/}"
            [[ -n "$v" ]] || continue
            _fmt_in "$v" "$unm" || unm+="${unm:+ }$v"
          done
        done < <(git -C "$r" log "$b" --not "$def" --format="%x1e%H$US%B" 2>/dev/null | _dsm_trailers -v mode=index -v out=/dev/null)
        if [[ -n "$want" ]] && ! _fmt_in "$want" "$ids $unm"; then continue; fi
        anfs_row "$label" "$b" "${sha:0:7}" "$ids" "$unm" "$sha"
      done < <(git -C "$r" for-each-ref refs/heads --format='%(objectname) %(refname:short)' 2>/dev/null)
    done
  } | anfs_table
}

# --- dsm record resolve ---------------------------------------------------------------------------

# dsm record resolve <ref>...: where each reference is (FORMAT.md 2.11: an id, <store>:<id>, a
# record of another store by its prefix), as refs.sh resolves it from the source's store: REF
# STATUS STORE RECORD TYPE (its kind's name), STATUS found (OWN: the source's own), missing (no such record),
# nostore (its store is not on this machine), ambiguous (a bare id whose prefix is several
# stores'). --json adds own, store_id (its store's id), path and fields (its front matter: a
# tool's)
_rec_cmd_resolve() {
  local e home st own store sid id type path fields
  [[ $# -gt 0 ]] || cli_usage_err "the references to resolve: an id, <store>:<id>"
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  _rec_types
  home="${FMT_PI:-}"
  {
    for e in "$@"; do
      st="" own=false store="" sid="" id="" type="" path="" fields='{}'
      if ! _ref_entry "$e"; then st=missing
      elif [[ -n "$RE_Q" && -n "$home" ]] && [[ "$RE_Q" == "${P_STORE[$home]:-}" || "$RE_Q" == "${P_SID[$home]:-}" ]]; then
        st=found own=true id="$RE_T" store="${P_NAME[$home]}" sid="${P_STORE[$home]:-}"
      elif ! _ref_resolve "$RE_Q" "$RE_T" "$home"; then
        case "$RR_STATUS" in nostore) st=nostore ;; *) st=missing ;; esac
      elif [[ -n "$RR_ALSO" ]]; then st=ambiguous id="$RE_T"
      else
        st=found id="$RE_T" type="${REC_OF_NOUN[$RR_TYPE]:-$RR_TYPE}" store="${P_NAME[$RR_I]}" sid="${P_STORE[$RR_I]:-}" path="${P_SCANON[$RR_I]}/$RR_PATH"
        [[ "$RR_I" != "$home" ]] || own=true
        [[ ! -f "$path" ]] || fields=$(yq --front-matter=extract -o=json -I=0 '. // {}' "$path" 2>/dev/null) || fields='{}'
      fi
      anfs_row "$e" "$st" "$store" "$id" "$type" "$own" "$sid" "$path" "$fields"
    done
  } | anfs_table
}
