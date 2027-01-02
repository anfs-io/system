#!/usr/bin/env bash
# format 2.1: a source's documents (FORMAT.md 2.9), beside its work. Sourced by dsm after
# format.sh, for docs, decisions, show <path>, new doc, new item --attach, lint (a 2.1 source) and
# migrate --to 2.1.
#
#   _doc_load             every document of the source, into D_* (below); after _fmt_load
#   _doc_relations        what is derived: superseded_by, justifies, linked_from, links_to,
#                         updated (git), the documents of each unit and item
#   _doc_decisions        every ADR, into DEC_* (the units' D<n> are wim's: _doc_unit_decisions)
#   _doc_lint             the 2.1 rules, into LINT (a 2.1 source only: _fmt_lint calls it)
#
# A document is a .md file of the source that is not a unit's or an item's own file, with a type:
# its front matter's, else the one its place gives it (an attachment's part name, adr/, standards/,
# releases/, context/, notes/, guides/, ROADMAP*.md, DELIVERABLE.md, GLOSSARY.md). A file in an attachment's directory, or
# in the directory beside a document of the same name (notes/dev-speed/ beside notes/dev-speed.md),
# is part of that one, never a document of its own. Its path, relative to the source, is its id.

# shellcheck disable=SC2034 # the globals here are read by format.sh, migrate.sh and dsm
# A document is Quire's document type (type: document, kind: <its kind>; quire show document): its
# kinds, their fields, workflows and capabilities are read from it at run time through core's
# reflection library (schema/reflect.sh), never listed here. dsm keeps where each lives (its place,
# its home) and what it does with them: the store engine's behaviour, never their fields.
#
# _doc_schemas, once a process (after _fmt_source: the store's schemas, its store.yml's additions):
#   FMT_DOC_TYPES      the kinds dsm keeps as documents: every kind of the document type but a
#                      unit's and its parts' (the index and part capabilities: wim's)
#   FMT_DOC_RAW        the kinds kept as written (raw: logs, transcripts): never checked, listed
#                      only when asked for
#   FMT_ATTACH_TYPES   the kinds an attachment is written as (attached: research, review, findings)
#   FMT_DOC_DATED      the kinds created_at is required on (x-anfs-required)
#   FMT_DOC_GENERATED  the kinds a tool writes whole (generated: rsm's, vrm's, cxm's)
#   FMT_DOC_FROZEN, FMT_DOC_FROZEN_WHEN  the kinds whose body is frozen, and at which of their
#                      workflow's states (frozen: an accepted ADR)
#   FMT_DOC_NEW        the kinds a person or an agent writes with dsm document create: those with a
#                      home here (_doc_home), not generated
#   FMT_DOC_TOOLS      the generated kinds with a home here: written whole (dsm document create --from)
_doc_schemas() {
  [[ -z "${_DOC_SCHEMAS_DONE:-}" ]] || return 0
  local k rc=0
  DSM_SCHEMA_STORE="${FMT_SRC:-}"
  dsm_schema_load document || rc=$?
  (( rc == 0 )) || anfs_fail "$(( rc == 1 ? 69 : rc ))" "${DSM_SCHEMA_WHY:-the schemas could not be read}: dsm reads a document's kinds from the store's schemas"
  FMT_DOC_TYPES="" FMT_DOC_RAW="" FMT_ATTACH_TYPES="" FMT_DOC_GENERATED="" FMT_DOC_FROZEN="" FMT_DOC_NEW="" FMT_DOC_TOOLS=""
  dsm_schema_kinds document
  for k in $REPLY; do
    ! dsm_schema_capable document index "$k" && ! dsm_schema_capable document part "$k" || continue
    FMT_DOC_TYPES+="${FMT_DOC_TYPES:+ }$k"
    ! dsm_schema_capable document raw "$k" || FMT_DOC_RAW+="${FMT_DOC_RAW:+ }$k"
    ! dsm_schema_capable document attached "$k" || FMT_ATTACH_TYPES+="${FMT_ATTACH_TYPES:+ }$k"
    ! dsm_schema_capable document frozen "$k" || FMT_DOC_FROZEN+="${FMT_DOC_FROZEN:+ }$k"
    if dsm_schema_capable document generated "$k"; then
      FMT_DOC_GENERATED+="${FMT_DOC_GENERATED:+ }$k"
      ! _doc_home "$k" || FMT_DOC_TOOLS+="${FMT_DOC_TOOLS:+ }$k"
    elif _doc_home "$k"; then
      FMT_DOC_NEW+="${FMT_DOC_NEW:+ }$k"
    fi
  done
  dsm_schema_attr document created_at required; FMT_DOC_DATED="$REPLY"
  FMT_DOC_FROZEN_WHEN=""
  if dsm_schema_capability document frozen when; then FMT_DOC_FROZEN_WHEN="$REPLY"; fi
  _DOC_SCHEMAS_DONE=1
}

# Where a new document of <kind> goes, into REPLY: records/ (FORMAT.md 1: every record, item or
# document, there; spigot, 43zj1tmiuo), the glossary at the root (.); 1 when the kind has none
# (an attachment's is its record's; a roadmap is the root's ROADMAP*.md)
_doc_home() {
  REPLY=""
  case "$1" in
    glossary) REPLY=. ;;
    adr|standard|guide|note|release|context|report) REPLY="$DSM_RECORDS_DIR" ;;
    # a project's own kind (its store.yml's docs:): records/ too; any other (a roadmap, a kind a
    # tool keeps as its record: a unit; an attachment's) none
    *) [[ -n "${CFG_HOME[$1]:-}" ]] || return 1; REPLY="$DSM_RECORDS_DIR" ;;
  esac
}

# --- The format a source declares ------------------------------------------------------------

# The version the store declares (format: in its store.yml; a store before format 4, in its
# .anfs/store.yml; one older still, the old tool's line in its README, "<tool>-format: 2.1") into
# FMT_DECLARED ("" none: format 3);
# FMT_V21 true when it has documents (2.1 or later, or none declared)
_doc_declared() {
  local v=""
  FMT_DECLARED="" FMT_V21=false
  if _fmt_store_file; then
    v=$(awk '/^format:[ \t]*["'"'"']?[0-9]/ { sub(/^format:[ \t]*["'"'"']?/, ""); sub(/["'"'"']?([ \t].*)?$/, ""); print; exit }' "$FMT_SRC/$REPLY")
  elif [[ -f "$FMT_SRC/README.md" ]]; then
    v=$(awk -v P="^$DSM_OLD_TOOL-format:" '$0 ~ P "[ \t]*[0-9]" { sub(P "[ \t]*", ""); sub(/[ \t].*$/, ""); print; exit }' "$FMT_SRC/README.md")
  fi
  FMT_DECLARED="$v"
  case "$v" in ""|2.[1-9]*|[3-9]*|[1-9][0-9]*) FMT_V21=true ;; esac
}

# --- Types by place ---------------------------------------------------------------------------

# The type an attachment's part name gives it into REPLY ("" none): .research.md research;
# .review.md, .critique.md, .audit-*.md review; .findings.md, .inventory.md, .residue.md findings;
# *log.md log; a unit's .features.md note (2.7)
_doc_part_type() {
  local p="${1,,}"
  REPLY=""
  case "$p" in
    log|*-log|*.log) REPLY=log ;;
    research|research-*|research.*) REPLY=research ;;
    review|review-*|review.*|*-review|critique|critique-*|audit|audit-*) REPLY=review ;;
    findings|findings-*|inventory|inventory-*|residue|residue-*) REPLY=findings ;;
    features) REPLY=note ;;
  esac
}

# A top-level key's value of a text's front matter (<key> <text>; quotes dropped), into REPLY ("": none)
_doc_fm_key() {
  REPLY=$(awk -v K="$1" 'NR == 1 { if ($0 !~ /^---[ \t\r]*$/) exit; next }
    /^(---|\.\.\.)[ \t\r]*$/ { exit }
    index($0, K ":") == 1 { v = substr($0, length(K) + 2); sub(/^[ \t]+/, "", v); sub(/[ \t\r]+$/, "", v)
      if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) v = substr(v, 2, length(v) - 2); print v; exit }' <<< "$2")
}

# What a path's place says of it: REPLY its type ("" none: its front matter's), DC_ATT the record
# it is attached to (its id), DC_ATTKIND item, unit or doc ("" standalone); 1 when it is no
# document's place at all (a record's own file of a kind dsm keeps: an item, a unit, a report; a
# file in a record's attachment directory). A record of a kind no tool keeps is a document (its
# kind its front matter's); <stem>.<part>.md beside a record whose file its name starts with, an
# attachment of it (records/ in format 4, FORMAT.md 1; a store before 4, migrated, is read where its
# files are: records.sh's _rec_scan). At the root: ROADMAP*.md, DELIVERABLE.md, GLOSSARY.md,
# README.md and index.md. Anywhere else, a document of no record (validate fails one with Quire's
# type outside records/)
_doc_place() {
  local rel="$1" base stem dir part id pr
  # (the records' scan first: its first run leaves a REPLY of its own)
  _rec_scan
  REPLY="" DC_ATT="" DC_ATTKIND=""
  base="${rel##*/}" stem="${base%.md}"
  dir=""; [[ "$rel" != */* ]] || dir="${rel%/*}"
  # a record of a kind a tool keeps is no document
  [[ -z "${_REC_KIND[$rel]:-}" ]] || return 1
  if [[ "$stem" == *.* ]]; then
    part="${stem#*.}" id="${stem%%.*}"
    [[ ! "$id" =~ ^($FMT_ID_PAT)- ]] || id="${BASH_REMATCH[1]}"
    pr="${_REC_BYID[$id]:-}"
    if [[ -n "$pr" && "${pr%/*}" == "${rel%/*}" && "$pr" == */* ]]; then
      DC_ATT="$id"
      case "${_REC_KIND[$pr]:-}" in
        "") DC_ATTKIND=doc ;;
        "$REC_ITYPE") DC_ATTKIND=item ;;
        "$REC_UTYPE") DC_ATTKIND=unit ;;
        *) DC_ATTKIND="${REC_NOUN[${_REC_KIND[$pr]}]:-doc}" ;;
      esac
      _doc_part_type "$part"
      return 0
    fi
  fi
  [[ "$dir" != "$DSM_RECORDS_DIR" ]] || return 0
  # in a directory beside a record or a document of the same name (an attachment directory:
  # records/<id>-<slug>.transcripts/, notes/dev-speed/ beside notes/dev-speed.md)
  local d="$dir"
  while [[ -n "$d" ]]; do
    [[ ! -f "$FMT_SRC/$d.md" ]] || return 1
    [[ "$d" == */* ]] || break
    d="${d%/*}"
  done
  [[ "$dir" != "$DSM_RECORDS_DIR"/* ]] || return 1
  if [[ -z "$dir" ]]; then
    case "$base" in
      ROADMAP*.md) REPLY=roadmap ;;
      DELIVERABLE.md) REPLY=deliverable ;;
      GLOSSARY.md) REPLY=glossary ;;
    esac
  fi
  return 0
}

# The kinds of a standalone document (no record's attachment), each given an id of the engine's
# and a name (thistle, anfs-mdzl4); those whose files are {id}-{slug} (an ADR keeps its number's
# name, the glossary GLOSSARY.md, a roadmap or a deliverable its own: found by name)
DOC_ID_KINDS="glossary adr standard guide note roadmap deliverable"
DOC_ID_RENAMED="standard guide note"

# --- Loading ----------------------------------------------------------------------------------

# Every document of the source (after _fmt_load and _fmt_config), into:
#   DOCS (paths relative to the source, sorted), D_TYPE[p] (its kind: Quire's document's), D_TYPED[p]
#   (1: its front matter's), D_OLD[p] (1: written type: <its kind>, before Quire 3), D_FM[p] (1: it has front matter), D_PLACE[p] (the type its place gives), D_DOC[p]
#   (its DOC_* index; "" none), D_TITLE D_DESC D_DATE D_STATUS D_UNIT (written, else its item's or
#   unit's) D_ATT D_ATTKIND (what it is attached to) D_ITEMS D_DECISIONS D_SUPERSEDES D_SUPBY
#   (written) D_MAKERS D_TAGS (space-separated) D_GEN (generated's actor) D_GENAT D_VERIFIED
#   (verified's last at) D_H1 (its first # heading)
#   DOC_UNTYPED: the .md files of the source that are no document (no type)
#   DOC_ALL: every .md file read (relative), for the links
_doc_load() {
  local f rel i v base
  local -a files=() cand=()
  DOCS=() DOC_UNTYPED=() DOC_ALL=() DOC_MISPLACED=()
  declare -gA D_TYPE=() D_TYPED=() D_OLD=() D_FM=() D_PLACE=() D_DOC=() D_TITLE=() D_DESC=() D_DATE=() D_STATUS=()
  declare -gA D_UNIT=() D_ATT=() D_ATTKIND=() D_ITEMS=() D_DECISIONS=() D_SUPERSEDES=() D_SUPBY=() D_MAKERS=() D_BYID=()
  declare -gA D_TAGS=() D_GEN=() D_GENAT=() D_VERIFIED=() D_H1=() D_HEAD=()
  declare -gA _DC_PLACE=() _DC_ATT=() _DC_ATTKIND=()
  while IFS= read -r -d '' f; do
    rel="${f#"$FMT_SRC"/}"
    DOC_ALL+=("$rel")
    _doc_place "$rel" || continue
    _DC_PLACE[$rel]="$REPLY" _DC_ATT[$rel]="$DC_ATT" _DC_ATTKIND[$rel]="$DC_ATTKIND"
    cand+=("$rel") files+=("$f")
  done < <(
    # DOC_LOAD_ONLY: only DOC_LOAD_PATHS (relative), not the tree (dsm show from the index)
    if [[ -n "${DOC_LOAD_ONLY:-}" ]]; then
      for rel in "${DOC_LOAD_PATHS[@]}"; do [[ ! -f "$FMT_SRC/$rel" ]] || printf '%s\0' "$FMT_SRC/$rel"; done
    else
      _fmt_prune_args
      find "$FMT_SRC" \( -name '.*' -o -name node_modules "${FMT_PRUNE[@]}" \) -prune -o -type f -name '*.md' -print0 2>/dev/null
    fi | LC_ALL=C sort -zu)
  [[ ${#cand[@]} -gt 0 ]] || return 0
  # their front matter, after the units' and items' (whose indexes stay)
  local first="${_READ_LAST:--1}"
  _READ_APPEND=1 _read_docs "${files[@]}"
  local -A idx=()
  for (( i = first + 1; i <= ${_READ_LAST:--1}; i++ )); do
    [[ -n "${DOC_FILES[$i]:-}" ]] || continue
    idx["${DOC_FILES[$i]#"$FMT_SRC"/}"]="$i"
  done
  # their first heading and what their first lines say (dates, MADR's bullets)
  local file h1 hd hs hdate hmk hsup
  local -A H1=() HD=() HS=() HDATE=() HMK=() HSUP=()
  while IFS="$US" read -r file h1 hd hs hdate hmk hsup; do
    rel="${file#"$FMT_SRC"/}"
    H1[$rel]="$h1" HD[$rel]="$hd" HS[$rel]="$hs" HDATE[$rel]="$hdate" HMK[$rel]="$hmk" HSUP[$rel]="$hsup"
  done < <(awk -v US="$US" "$_DOC_AWK_HEAD" "${files[@]}")
  for rel in "${cand[@]}"; do
    i="${idx[$rel]:-}"
    # its kind: type: document's kind:, else (written before Quire 3: type: <its kind>) its type:,
    # D_OLD (validate's warning, dsm migrate --to 3.2's to move), else its place's
    local type="" typed="" old=""
    if [[ -n "$i" ]]; then
      _val "$i" type
      if [[ "$REPLY" == document ]]; then
        typed=1; _val "$i" kind; type="$REPLY"
        [[ -n "$type" ]] || type="${_DC_PLACE[$rel]:-${DS_KIND_DEFAULT[document]:-}}"
      elif [[ "$REPLY" == item ]]; then
        # an item is a record of records/ (FORMAT.md 1): one elsewhere is said by validate
        DOC_MISPLACED+=("$rel"); continue
      elif [[ -n "$REPLY" ]]; then
        type="$REPLY" typed=1 old=1
      fi
    fi
    [[ -n "$type" ]] || type="${_DC_PLACE[$rel]}"
    if [[ -z "$type" ]]; then DOC_UNTYPED+=("$rel"); continue; fi
    DOCS+=("$rel")
    D_TYPE[$rel]="$type" D_TYPED[$rel]="$typed" D_OLD[$rel]="$old" D_DOC[$rel]="$i" D_PLACE[$rel]="${_DC_PLACE[$rel]}"
    D_FM[$rel]=""; [[ -z "$i" ]] || D_FM[$rel]=1
    D_ATT[$rel]="${_DC_ATT[$rel]}" D_ATTKIND[$rel]="${_DC_ATTKIND[$rel]}"
    D_H1[$rel]="${H1[$rel]:-}"
    D_HEAD[$rel]="${HDATE[$rel]:-}$US${HS[$rel]:-}$US${HD[$rel]:-}$US${HMK[$rel]:-}$US${HSUP[$rel]:-}"
    local title="" desc="" date="" status="" unit=""
    if [[ -n "$i" ]]; then
      _val "$i" title; title="${REPLY//$'\n'/ }"
      _val "$i" description; desc="${REPLY//$'\n'/ }"
      _val "$i" created_at; date="$REPLY"
      _val "$i" status; status="$REPLY"
      _val "$i" unit_id; unit="$REPLY"
      v="${DOC_VAL["$i$US"item_ids]:-}"; v="${v//\"/}"; D_ITEMS[$rel]="${v//$RS/ }"
      v="${DOC_VAL["$i$US"decision_ids]:-}"; v="${v//\"/}"; D_DECISIONS[$rel]="${v//$RS/ }"
      v="${DOC_VAL["$i$US"superseded_ids]:-}"; v="${v//\"/}"; D_SUPERSEDES[$rel]="${v//$RS/ }"
      v="${DOC_VAL["$i$US"superseded_by]:-}"; v="${v//\"/}"; D_SUPBY[$rel]="${v//$RS/ }"
      v="${DOC_VAL["$i$US"decision_makers]:-}"; v="${v//\"/}"; D_MAKERS[$rel]="${v//$RS/, }"
      v="${DOC_VAL["$i$US"tags]:-}"; v="${v//\"/}"; D_TAGS[$rel]="${v//$RS/ }"
      v="${DOC_VAL["$i$US"id]:-}"; v="${v//\"/}"; [[ -z "$v" ]] || D_BYID[$v]="$rel"
      v="${DOC_VAL["$i$US"generated]:-}"
      [[ ! "$v" =~ by:[[:space:]]*\"?([^,\"}]+) ]] || D_GEN[$rel]="${BASH_REMATCH[1]% }"
      [[ ! "$v" =~ at:[[:space:]]*\"?([^,\"}]+) ]] || D_GENAT[$rel]="${BASH_REMATCH[1]% }"
      v="${DOC_VAL["$i$US"verified]:-}"
      [[ ! "$v" =~ at:[[:space:]]*\"?([^,\"}]+)[^$RS]*$ ]] || D_VERIFIED[$rel]="${BASH_REMATCH[1]% }"
    fi
    [[ -n "$title" ]] || title="${H1[$rel]:-}"
    if [[ -z "$title" ]]; then base="${rel##*/}"; title="${base%.md}"; fi
    # an attachment's unit is its item's or its unit's
    if [[ -z "$unit" ]]; then
      case "${D_ATTKIND[$rel]}" in
        item) unit="${I_UNIT[${D_ATT[$rel]}]:-}" ;;
        unit) unit="${D_ATT[$rel]}" ;;
      esac
    fi
    # an ADR not yet given front matter: its MADR or Nygard bullets
    if [[ "$type" == adr ]]; then
      [[ -n "$date" ]] || date="${HD[$rel]:-}"
      [[ -n "$status" ]] || { status="${HS[$rel]:-}"; status="${status,,}"; status="${status%%[ .,;(]*}"; }
    fi
    D_TITLE[$rel]="$title" D_DESC[$rel]="$desc" D_DATE[$rel]="$date" D_STATUS[$rel]="$status" D_UNIT[$rel]="$unit"
    : "${D_ITEMS[$rel]:=}" "${D_DECISIONS[$rel]:=}" "${D_SUPERSEDES[$rel]:=}" "${D_SUPBY[$rel]:=}" "${D_MAKERS[$rel]:=}" "${D_TAGS[$rel]:=}"
    : "${D_GEN[$rel]:=}" "${D_GENAT[$rel]:=}" "${D_VERIFIED[$rel]:=}"
  done
}

# Per file: <file> US <its first # heading> US <the date a **Date:** or Date: line gives> US <the
# status a **Status:** line gives> US <a date in the heading or the first lines below it> US
# <**Deciders:** or **Authors:**> US <**Supersedes:**>. Front matter and fenced code are not read;
# the first 40 lines of the body at most
# shellcheck disable=SC2016
_DOC_AWK_HEAD='
function flush() { if (f != "") print f US h1 US d US s US g US mk US sup }
function bullet(line, name,   v) {
  v = line; sub(/^[ \t]*([-*+][ \t]+)?/, "", v)
  if (tolower(v) !~ "^(\\*\\*)?" name "(\\*\\*)?:") return ""
  sub(/^[^:]*:[ \t]*(\*\*[ \t]*)?/, "", v); gsub(/\*\*/, "", v); sub(/[ \t]+$/, "", v)
  return v
}
function adate(t) { if (match(t, /[0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]/)) return substr(t, RSTART, RLENGTH); return "" }
FNR == 1 { flush(); f = FILENAME; h1 = d = s = g = mk = sup = ""; n = 0; fence = 0; after = 0
           fm = ($0 ~ /^---[ \t]*$/); if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
{ sub(/\r$/, "") }
/^[ \t]*(```|~~~)/ { fence = !fence; next }
fence { next }
n >= 40 { nextfile }
{ n++ }
h1 == "" && /^# / { h1 = $0; sub(/^#[ \t]+/, "", h1); sub(/[ \t]+#*$/, "", h1); gsub(US, " ", h1); if (g == "") g = adate(h1); after = 0; next }
{
  v = bullet($0, "date"); if (v != "" && d == "") d = adate(v)
  v = bullet($0, "status"); if (v != "" && s == "") s = v
  v = bullet($0, "deciders"); if (v == "") v = bullet($0, "decision-makers"); if (v == "") v = bullet($0, "authors")
  if (v != "" && mk == "") mk = v
  v = bullet($0, "supersedes"); if (v != "" && sup == "") sup = v
  if (g == "" && after < 6 && $0 !~ /^[ \t]*$/) { g = adate($0); after++ }
  gsub(US, " ", d); gsub(US, " ", s); gsub(US, " ", mk); gsub(US, " ", sup)
}
END { flush() }
'

# --- What is derived --------------------------------------------------------------------------

# Every relative link between the source's files, and what each document's relations give back
# (<lint>: all but LINKS_TO, LINKED_FROM and D_UPDATED, which lint does not read):
#   LINKS_TO[p] LINKED_FROM[p] (paths, space-separated; .md files of the source only)
#   D_SUPBYD[p] (its successors: the documents whose supersedes names it, and its own superseded_by)
#   JUSTIFIES[ref] (the standards and guides whose decisions name it: an ADR's path, or a unit's
#   decision as units/<unit>.md#d<n>)
#   D_UPDATED[p] (its last commit's date, from git)
#   DOCS_OF[<unit or item id>] (the documents of a unit or an item: those naming it in unit or
#   items, its attachments, and a unit's items' attachments)
_doc_relations() {
  local from to p a r lint="${1:-}"
  declare -gA LINKS_TO=() LINKED_FROM=() D_SUPBYD=() JUSTIFIES=() D_UPDATED=() DOCS_OF=()
  local -A seen=()
  if [[ -z "$lint" && ${#DOC_ALL[@]} -gt 0 ]]; then
    local rdirs="$DSM_RECORDS_DIR"
    while IFS=$'\t' read -r from to; do
      [[ -n "$to" && "$to" != "$from" && -f "$FMT_SRC/$to" && "$to" == *.md ]] || continue
      [[ -z "${seen[$from$US$to]:-}" ]] || continue
      seen[$from$US$to]=1
      LINKS_TO[$from]+="${LINKS_TO[$from]:+ }$to"
      LINKED_FROM[$to]+="${LINKED_FROM[$to]:+ }$from"
    done < <(cd "$FMT_SRC" && awk -v RDIRS="$rdirs" "$_DOC_AWK_LINKS" "${DOC_ALL[@]}")
  fi
  for p in "${DOCS[@]}"; do
    for a in ${D_SUPBY[$p]}; do _doc_ref_norm "$a"; _doc_add D_SUPBYD "$p" "$REPLY"; done
    for a in ${D_SUPERSEDES[$p]}; do _doc_ref_norm "$a"; _doc_add D_SUPBYD "$REPLY" "$p"; done
    for r in ${D_DECISIONS[$p]}; do _doc_ref_norm "$r"; _doc_add JUSTIFIES "$REPLY" "$p"; done
    [[ -z "${D_UNIT[$p]}" ]] || _doc_add DOCS_OF "${D_UNIT[$p]}" "$p"
    [[ -z "${D_ATT[$p]}" ]] || _doc_add DOCS_OF "${D_ATT[$p]}" "$p"
    for a in ${D_ITEMS[$p]}; do
      [[ -z "${ALIAS[$a]:-}" ]] || a="${ALIAS[$a]}"
      _doc_add DOCS_OF "$a" "$p"
    done
  done
  # the last commit of each, from one git log
  if [[ -z "$lint" ]] && git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1; then
    local line d=""
    while IFS= read -r line; do
      if [[ "$line" == @@* ]]; then d="${line#@@}"; continue; fi
      [[ -n "$line" && -z "${D_UPDATED[$line]:-}" ]] || continue
      D_UPDATED[$line]="$d"
    done < <(git -C "$FMT_SRC" log --format='@@%cs' --name-only --no-renames -- . 2>/dev/null)
  fi
}

# <array> <key> <word>: the word added to the array's value at key, once
_doc_add() {
  local -n _arr="$1"
  [[ " ${_arr[$2]:-} " == *" $3 "* ]] || _arr[$2]+="${_arr[$2]:+ }$3"
}

# A reference to a decision as its key into REPLY: a path as written (./ off), an anchor lowercase
# (units/records.md#D20 is units/records.md#d20)
_doc_ref_norm() {
  local r="${1#./}"
  # an id (a document's, a unit decision's: thistle, anfs-mdzl4): the place it names
  if [[ "$r" != */* && "$r" != *#* && -n "${D_BYID[$r]:-}" ]]; then REPLY="${D_BYID[$r]}"; return 0; fi
  if [[ "$r" != */* && "$r" != *#* && "$r" =~ ^[0-9a-z]{$DSM_ID_LEN}$ ]]; then
    _doc_unit_decisions
    if [[ -n "${UNIT_DEC_ID[$r]:-}" ]]; then REPLY="${UNIT_DEC_ID[$r]}"; return 0; fi
  fi
  if [[ "$r" == *#* ]]; then REPLY="${r%%#*}#${r#*#}"; REPLY="${REPLY,,}"; REPLY="${r%%#*}#${REPLY#*#}"; else REPLY="$r"; fi
}

# The links of the files named (relative to the source; run in it): <from> TAB <to>, to made
# relative to the source. A Markdown link's relative target (an #anchor dropped), and a backticked
# path that starts the items' or the units' directory (RDIRS, the two as an alternation: from the
# source's root). Front matter and fenced code are not read
# shellcheck disable=SC2016
_DOC_AWK_LINKS='
function norm(base, t,   n, parts, out, i, k) {
  if (base != "") t = base "/" t
  n = split(t, parts, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (parts[i] == "" || parts[i] == ".") continue
    if (parts[i] == "..") { if (k > 0) k--; else return ""; continue }
    out[++k] = parts[i]
  }
  t = ""
  for (i = 1; i <= k; i++) t = t (i > 1 ? "/" : "") out[i]
  return t
}
FNR == 1 { dir = FILENAME; if (dir ~ /\//) sub(/\/[^\/]*$/, "", dir); else dir = ""
           fm = ($0 ~ /^---[ \t]*$/); fence = 0; if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
/^[ \t]*(```|~~~)/ { fence = !fence; next }
fence { next }
{
  t = $0
  while (match(t, /\]\([^) \t]+\)/)) {
    target = substr(t, RSTART + 2, RLENGTH - 3); t = substr(t, RSTART + RLENGTH)
    if (target ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ || target ~ /^#/ || target ~ /^\//) continue
    sub(/^</, "", target); sub(/>$/, "", target); sub(/#.*$/, "", target)
    if (target == "") continue
    r = norm(dir, target); if (r != "") print FILENAME "\t" r
  }
  t = $0
  while (RDIRS != "" && match(t, "`(" RDIRS ")/[A-Za-z0-9_./-]+(#[A-Za-z0-9_-]+)?`")) {
    target = substr(t, RSTART + 1, RLENGTH - 2); t = substr(t, RSTART + RLENGTH)
    sub(/#.*$/, "", target)
    print FILENAME "\t" target
  }
}
'

# --- Decisions --------------------------------------------------------------------------------

# Every ADR (a document of type adr; FORMAT.md 3), newest first (then by name), into DECS (refs)
# and per ref: DEC_KIND (adr) DEC_DATE DEC_STATUS DEC_UNIT DEC_TITLE DEC_PATH (the file, relative)
# DEC_BY DEC_SUP DEC_SUPBY DEC_ID (its file's stem) DEC_LINE. The units' decisions are wim's (wim
# decision list): dsm reads none (anfs-l2a6f; a ref to one, _doc_ref_ok)
_doc_decisions() {
  local p key
  local -a rows=()
  DECS=()
  declare -gA DEC_KIND=() DEC_DATE=() DEC_STATUS=() DEC_UNIT=() DEC_TITLE=() DEC_PATH=() DEC_BY=() DEC_SUP=() DEC_SUPBY=() DEC_ID=() DEC_LINE=()
  for p in "${DOCS[@]}"; do
    [[ "${D_TYPE[$p]}" == adr ]] || continue
    DEC_KIND[$p]=adr DEC_DATE[$p]="${D_DATE[$p]:0:10}" DEC_STATUS[$p]="${D_STATUS[$p]}" DEC_UNIT[$p]="${D_UNIT[$p]}"
    DEC_TITLE[$p]="${D_TITLE[$p]}" DEC_PATH[$p]="$p" DEC_BY[$p]="${D_MAKERS[$p]}" DEC_SUP[$p]="${D_SUPERSEDES[$p]}"
    DEC_SUPBY[$p]="${D_SUPBYD[$p]:-}" DEC_LINE[$p]=1
    # its name: its file's, less the record's id (records/<id>-<number>-<slug>.md: FORMAT.md 1)
    key="${p##*/}"; key="${key%.md}"
    [[ "$p" != "$DSM_RECORDS_DIR"/* || ! "$key" =~ ^[0-9a-z]{$DSM_ID_LEN}-(.+)$ ]] || key="${BASH_REMATCH[1]}"
    DEC_ID[$p]="$key"
    rows+=("${DEC_DATE[$p]:-0000-00-00}$US$p")
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  mapfile -t DECS < <(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t"$US" -k1,1r -k2,2V | awk -F"$US" '{ print $2 }')
}

# The units' decisions, asked of the units' tool by their declaration (decisions:, wim's decision
# list --json: anfs-l2a6f), once and only when a ref is one's: UNIT_DEC[units/<unit>.md#d<n>]=1;
# a part's id (its part_id, the store engine's: thistle, anfs-mdzl4) UNIT_DEC_ID[<id>]=<its ref>.
# FMT_UDECS true when a tool answered; none: a unit decision's ref is its file's. _DSM_DECISIONS
# (tests): a file of the answer instead (empty: none)
_doc_unit_decisions() {
  [[ -z "${_DOC_UDECS_DONE:-}" ]] || return 0
  _DOC_UDECS_DONE=1
  declare -gA UNIT_DEC=() UNIT_DEC_ID=()
  FMT_UDECS=false
  local json="" ref pid
  if [[ -n "${_DSM_DECISIONS+x}" ]]; then
    [[ -z "$_DSM_DECISIONS" || ! -f "$_DSM_DECISIONS" ]] || json=$(< "$_DSM_DECISIONS")
  else
    _fmt_ask ANFS_KIND_DECISIONS decisions; json="$REPLY"
  fi
  _fmt_json_list "$json"; json="$REPLY"
  [[ -n "$json" ]] || return 0
  FMT_UDECS=true
  while IFS= read -r ref; do
    [[ -z "$ref" ]] || UNIT_DEC[$ref]=1
  done < <(jq -r '.[] | .ref // "" | select(contains("#")) | split("#") | .[0] + "#" + (.[1] | ascii_downcase)' <<< "$json" 2>/dev/null)
  while IFS="$US" read -r pid ref; do
    [[ -z "$pid" || -z "$ref" ]] || UNIT_DEC_ID[$pid]="$ref"
  done < <(jq -r --arg us "$US" '.[] | select((.part_id // "") != "" and ((.ref // "") | contains("#"))) | .part_id + $us + (.ref | split("#") | .[0] + "#" + (.[1] | ascii_downcase))' <<< "$json" 2>/dev/null)
}

# --- Reading one document's place -------------------------------------------------------------

# <ref> as a document of the source into REPLY (its path relative to the source); 1 when it is
# none. A path relative to the source, to the current directory, or absolute
_doc_find() {
  local ref="$1" p
  REPLY=""
  [[ ${#DOCS[@]} -gt 0 ]] || return 1
  for p in "${ref#./}" "$(cd -P "$(dirname -- "$ref")" 2>/dev/null && pwd -P)/${ref##*/}"; do
    p="${p#"$FMT_SRC"/}"
    if [[ -n "${D_TYPE[$p]:-}" ]]; then REPLY="$p"; return 0; fi
  done
  return 1
}

# How many documents there are into REPLY, those kept as written (raw: logs, transcripts) left out
_doc_count() {
  local p n=0
  _doc_schemas
  for p in "${DOCS[@]}"; do _fmt_in "${D_TYPE[$p]}" "$FMT_DOC_RAW" || n=$(( n + 1 )); done
  REPLY=$n
}

# Whether document <path> is frozen: of a kind whose body is frozen at its workflow's state (the
# frozen capability: an accepted ADR's body is not edited, FORMAT.md 2.9.4)
_doc_frozen() {
  _doc_schemas
  _fmt_in "${D_TYPE[$1]}" "$FMT_DOC_FROZEN" && [[ -n "${D_STATUS[$1]}" ]] && _fmt_in "${D_STATUS[$1]}" "$FMT_DOC_FROZEN_WHEN"
}

# --- The 2.1 rules ----------------------------------------------------------------------------

# Whether <ref> (a path, with an #anchor maybe) names something of the source: a file; a unit's
# decision (units/<unit>.md#d<n>) that the units' tool gives (_doc_unit_decisions; its file's
# when none answers)
_doc_ref_ok() {
  local r="${1#./}" path anchor n
  _doc_ref_norm "$r"; r="$REPLY"
  path="${r%%#*}"
  [[ -f "$FMT_SRC/$path" ]] || return 1
  [[ "$r" == *#* ]] || return 0
  anchor="${r#*#}"
  if [[ "$path" == "$DSM_RECORDS_DIR"/*.md && "${anchor,,}" =~ ^d([0-9]+)$ ]]; then
    n="${BASH_REMATCH[1]}"
    _doc_unit_decisions
    $FMT_UDECS || return 0
    [[ -n "${UNIT_DEC[$path#d$n]:-}" ]]
    return
  fi
  return 0
}

# FORMAT.md 2.9's rules over the documents, into LINT (after _doc_load, _doc_relations). A
# document's own rules are Quire's, by reflection (core's dsm_schema_record_rules over its front
# matter: its type and kind, the fields its kind has and requires, each value's check, its
# workflow's states): their rows named as dsm's (doc-type, doc-required, field, enum). One written
# before Quire 3 (type: <its kind>) is read as moved, with a warning (an error in a store at 3.2:
# dsm migrate --to 3.2 moves a store's). dsm's own are where a document lives (its place, its home),
# what it references (ref), and its workflow's history (frozen, superseded)
_doc_lint() {
  local p t i a typed place rel wt f rule lvl msg fm moved=false
  _doc_schemas
  ! _fmt_at_least "${FMT_DECLARED:-0}" 3.2 || moved=true
  local -A named_sup=()
  local -a withfm=()
  for p in "${DOCS[@]}"; do
    for a in ${D_SUPERSEDES[$p]}; do _doc_ref_norm "$a"; named_sup[$REPLY]=1; done
    [[ -z "${D_DOC[$p]}" ]] || _fmt_in "${D_TYPE[$p]}" "$FMT_DOC_RAW" || withfm+=("$p")
  done
  # their front matter as JSON, one yq for them all (Quire's rules read it)
  declare -gA DOC_FM=()
  [[ ${#withfm[@]} -eq 0 ]] || _doc_front_matters "${withfm[@]}"
  for p in "${DOCS[@]}"; do
    t="${D_TYPE[$p]}" typed="${D_TYPED[$p]}" place="${D_PLACE[$p]}" i="${D_DOC[$p]}"
    # a log or a transcript is kept as written (raw): no front matter needed, and its own when it
    # has some
    ! _fmt_in "$t" "$FMT_DOC_RAW" || continue
    # [lint: doc-type] where it lives
    if [[ -n "$typed" ]]; then
      if [[ -n "${D_OLD[$p]}" ]]; then
        if $moved; then _lint "$p" 1 doc-type error "type: $t is Quire 2's: a document is type: document, kind: $t"
        else _lint "$p" 1 doc-type warning "type: $t is Quire 2's: a document is type: document, kind: $t (dsm migrate --to 3.2 moves the store's)"
        fi
      fi
      if [[ -n "${D_ATTKIND[$p]}" && -n "$place" && "$place" != "$t" ]]; then
        _lint "$p" 1 doc-type warning "kind: $t, and its part name says $place"
      fi
      # every record, item or document, is in records/ (FORMAT.md 1; spigot): a document of Quire's
      # elsewhere fails, but the store's glossary (GLOSSARY.md), its roadmaps and deliverable, and
      # the old migration's record at the root (MIGRATION.md, chorus's: the ids' checks read it)
      if [[ "$p" != "$DSM_RECORDS_DIR"/* && "$p" != MIGRATION.md && -z "${D_OLD[$p]}" ]] && ! _rec_old_layout; then
        case "$t" in
          glossary|roadmap|deliverable) [[ "$p" != */* ]] || _lint "$p" 1 doc-type error "kind: $t: it is at the store's root" ;;
          *) _lint "$p" 1 doc-type error "type: document outside $DSM_RECORDS_DIR/: every record, item or document, is $DSM_RECORDS_DIR/<id>-<slug>.md (dsm migrate --to 4 moves a store's)" ;;
        esac
      fi
      # a store's glossary is one, its builders': GLOSSARY.md at its root (FORMAT.md 2.13)
      [[ "$t" != glossary || "$p" == GLOSSARY.md ]] || _lint "$p" 1 doc-type error "kind: glossary: a store's glossary is GLOSSARY.md at its root, one a store"
      [[ "$p" != GLOSSARY.md || "$t" == glossary ]] || _lint "$p" 1 doc-type error "kind: $t: GLOSSARY.md is the store's glossary (kind: glossary)"
    fi
    # [lint: untyped]
    if [[ -z "${D_FM[$p]}" && -z "${D_ATTKIND[$p]}" ]]; then
      case "$p" in
        "$DSM_RECORDS_DIR"/*)
          _lint "$p" 1 untyped warning "no front matter: a document in ${p%/*}/ opens with type: document and its kind (FORMAT.md 2.9.2)" ;;
      esac
    fi
    # [lint: doc-required] a standalone document of a dated kind with no front matter: when it was
    # written (with front matter, Quire's required fields below)
    if [[ -z "${D_FM[$p]}" && -z "${D_ATTKIND[$p]}" && -z "${D_DATE[$p]}" ]] && _fmt_in "$t" "$FMT_DOC_DATED"; then
      _lint "$p" 1 doc-required warning "no created_at: a $t says when it was written"
    fi
    # its title as written (_doc_title_written's, in no subshell: one a document is seconds over
    # thousands): none, or newlines only (what $(...) made empty)
    wt=""; if [[ -n "$i" ]]; then _val "$i" title; wt="$REPLY"; fi
    if [[ -z "${D_ATTKIND[$p]}" && -z "${wt//$'\n'/}" && -z "${D_H1[$p]}" ]]; then
      _lint "$p" 1 doc-required warning "no title and no # heading"
    fi
    [[ -n "$i" ]] || continue
    # Quire's rules over its front matter (as moved, when written before Quire 3): a kind of the
    # project's (docs.types) is no kind of Quire's, its status the project's words (docs.status)
    fm="${DOC_FM[$p]:-"{}"}"
    [[ -z "${D_OLD[$p]}" ]] || fm=$(jq -c '.kind = .type | .type = "document"' <<< "$fm")
    if [[ -n "${CFG_STATUS[$t]:-}" && -n "${D_STATUS[$p]}" ]] && ! _fmt_in "${D_STATUS[$p]}" "${CFG_STATUS[$t]}"; then
      _lint "$p" 1 enum error "status: ${D_STATUS[$p]} is not one of ${CFG_STATUS[$t]}"
    fi
    # a kind a schema of the catalog declares that the store's schemas have not (beret, sage Q11):
    # the record stays, indexed as a record, a warning naming the command that adds its schema
    if [[ -n "$t" ]] && ! _fmt_in "$t" "${DS_KINDS[document]:-}" && ! _fmt_in "$t" "${_CFG_TYPES:-}" && _sch_kind_schema "$t"; then
      local ks="$REPLY"
      _sch_store_name "$FMT_SRC"
      _lint "$p" 1 doc-type warning "kind $t: its schema $ks is not one of the store's (store.yml schemas:): dsm schema add $REPLY $ks"
      continue
    fi
    while IFS="$US" read -r f rule lvl msg; do
      [[ -n "$f" ]] || continue
      if ! _fmt_in "$t" "$FMT_DOC_TYPES" && _fmt_in "$t" "${_CFG_TYPES:-}"; then
        [[ "$f" != kind && "$rule" != field ]] || continue
      fi
      # the project's words for its status (docs.status), above; an x- key is an extension's (OKF)
      [[ "$f" != status || -z "${CFG_STATUS[$t]:-}" ]] || continue
      [[ "$rule" != field || "$f" != x-* ]] || continue
      case "$rule" in
        type|kind) rule=doc-type ;;
        required) rule=doc-required ;;
      esac
      _lint "$p" 1 "$rule" "$lvl" "$msg"
    done < <(dsm_schema_record_rules document "$fm")
    # [lint: ref]
    [[ -z "${D_UNIT[$p]:-}" || -n "${U_FILE[${D_UNIT[$p]}]:-}" ]] || _lint "$p" 1 ref error "unit_id: ${D_UNIT[$p]} is no unit of the store"
    for a in ${D_ITEMS[$p]}; do
      [[ -n "${I_FILE[$a]:-}" || -n "${ALIAS[$a]:-}" ]] || _lint "$p" 1 ref error "item_ids: $a is no item"
    done
    for a in ${D_DECISIONS[$p]}; do _doc_ref_ok "$a" || _lint "$p" 1 ref error "decision_ids: $a is no ADR or unit decision of the source"; done
    for a in ${D_SUPERSEDES[$p]}; do _doc_ref_ok "$a" || _lint "$p" 1 ref error "superseded_ids: $a is no document of the source"; done
    for a in ${D_SUPBY[$p]}; do _doc_ref_ok "$a" || _lint "$p" 1 ref error "superseded_by: $a is no document of the source"; done
    # [lint: superseded]
    if [[ "$t" == adr && "${D_STATUS[$p]}" == superseded && -z "${named_sup[$p]:-}" ]]; then
      _lint "$p" 1 superseded warning "status: superseded, and no document's superseded_ids names it"
    fi
    if [[ "$t" == standard && -n "${named_sup[$p]:-}" && "${D_STATUS[$p]}" != deprecated ]]; then
      _lint "$p" 1 superseded warning "superseded by ${D_SUPBYD[$p]:-another}: a superseded standard is deprecated"
    fi
  done
  # an item outside records/ (FORMAT.md 1)
  _rec_old_layout && DOC_MISPLACED=()
  for p in "${DOC_MISPLACED[@]}"; do
    _lint "$p" 1 doc-type error "type: item outside $DSM_RECORDS_DIR/: every record, item or document, is $DSM_RECORDS_DIR/<id>-<slug>.md (dsm migrate --to 4 moves a store's)"
  done
  # [lint: untyped], a file in a home with no type at all
  for p in "${DOC_UNTYPED[@]}"; do
    rel="${p%/*}"
    [[ "$p" == */* ]] || continue
    case "$rel" in "$DSM_RECORDS_DIR")
      case "${p##*/}" in README.md|readme.md|index.md) continue ;; esac
      # a record's attachment (<id>-<slug>.<part>.md), a part of no type dsm knows: kept as written
      if [[ "${p##*/}" =~ ^($FMT_ID_PAT)[-.].*\..*\.md$ && -n "${_REC_BYID[${BASH_REMATCH[1]}]:-}" ]]; then continue; fi
      _lint "$p" 1 untyped warning "no type: a document here opens with front matter, type: document and its kind" ;;
    esac
  done
  _doc_lint_frozen
}

# A document's title as written (front matter) on stdout
_doc_title_written() {
  local i="${D_DOC[$1]}"
  [[ -n "$i" ]] || return 0
  _val "$i" title; printf '%s' "$REPLY"
}

# [lint: frozen]: an accepted ADR whose body changed since it was accepted (its front matter's
# status, or a **Status:** Accepted line). The rule is 2.1's: what changed before the source declared
# 2.1 (the commit that first did: the old tool's line in its README, else format: in its
# .anfs/store.yml; not committed yet: HEAD) is history,
# so the body compared with is the ADR's at that commit when it was accepted then, else at its first
# commit after it that accepts it
#
# The commits of each ADR: one git log of them all when the history since that commit has no merge
# (each commit then changes a path exactly when git log -- <path> lists it), else one each. An ADR
# whose file is the commit's that accepted it, byte for byte, has the same body: no other reading
_doc_lint_frozen() {
  local p sha c base="" body now raw line batch=""
  local -a cands=() frozen=()
  local -A hist=()
  git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1 || return 0
  base=$(git -C "$FMT_SRC" log --reverse --format=%H -S"$DSM_OLD_TOOL-format: 2.1" -- README.md 2>/dev/null | awk 'NR == 1')
  [[ -n "$base" ]] || base=$(git -C "$FMT_SRC" log --reverse --format=%H -G'^format:[ \t]*["'"'"']?2\.[1-9]' -- "$DSM_STORE_FILE" 2>/dev/null | awk 'NR == 1')
  [[ -n "$base" ]] || base=$(git -C "$FMT_SRC" rev-parse -q --verify HEAD 2>/dev/null) || return 0
  for p in "${DOCS[@]}"; do _doc_frozen "$p" && frozen+=("$p"); done
  [[ ${#frozen[@]} -gt 0 ]] || return 0
  # one log when every path is printed as it is (no quoting) and the history is linear
  batch=1
  for p in "${frozen[@]}"; do [[ "$p" =~ ^[A-Za-z0-9._/@+=,-]+$ ]] || batch=""; done
  [[ -z "$batch" || "$(git -C "$FMT_SRC" rev-list --merges --count "$base..HEAD" 2>/dev/null)" == 0 ]] || batch=""
  if [[ -n "$batch" ]]; then
    c=""
    while IFS= read -r line; do
      if [[ "$line" == $'\001'* ]]; then c="${line#$'\001'}"
      elif [[ -n "$line" && -n "$c" ]]; then hist[$line]+="$c "
      fi
    done < <(git -C "$FMT_SRC" log --reverse --no-renames --format=$'\001%H' --name-only "$base..HEAD" -- "${frozen[@]}" 2>/dev/null)
    # every candidate's file, from one git cat-file
    local -a want=()
    for p in "${frozen[@]}"; do
      for c in "$base" ${hist[$p]:-}; do want+=("$c:$p"); done
    done
    _doc_blobs "${want[@]}"
  fi
  for p in "${frozen[@]}"; do
    if [[ -n "$batch" ]]; then
      # shellcheck disable=SC2206
      cands=("$base" ${hist[$p]:-})
    else
      mapfile -t cands < <(printf '%s\n' "$base"; git -C "$FMT_SRC" log --reverse --format=%H "$base..HEAD" -- "$p" 2>/dev/null)
    fi
    sha="" raw=""
    for c in "${cands[@]}"; do
      [[ -n "$c" ]] || continue
      if [[ -n "$batch" && -n "${_DOC_BLOB["$c:$p"]+x}" ]]; then body="${_DOC_BLOB["$c:$p"]}"
      elif [[ -n "$batch" && -n "${_DOC_NOBLOB["$c:$p"]+x}" ]]; then continue
      else body=$(git -C "$FMT_SRC" show "$c:$p" 2>/dev/null) || continue
      fi
      if awk 'NR == 1 && /^---[ \t]*$/ { fm = 1; next } fm && /^(---|\.\.\.)/ { fm = 0; next }
              fm && /^status:[ \t]*"?accepted/ { ok = 1 } !fm && tolower($0) ~ /^[ \t]*(- )?\*\*status:\*\*[ \t]*accepted/ { ok = 1 }
              END { exit !ok }' <<< "$body"; then
        sha="$c" raw="$body"; break
      fi
    done
    [[ -n "$sha" ]] || continue
    { now=$(<"$FMT_SRC/$p"); } 2>/dev/null || now=""
    [[ -z "$raw" || "$raw" != "$now" ]] || continue
    body=$(git -C "$FMT_SRC" show "$sha:$p" 2>/dev/null | _doc_body_text)
    now=$(_doc_body_text < "$FMT_SRC/$p")
    [[ "$body" == "$now" ]] ||
      _lint "$p" 1 frozen warning "an accepted ADR's body changed since it was accepted ($(git -C "$FMT_SRC" log -1 --format=%h "$sha")): a correction is a new ADR that supersedes it"
  done
}

# The files <commit>:<path>... as $(git show <commit>:<path>) gives them (trailing newlines left
# out), into _DOC_BLOB[<commit>:<path>]; one git show would fail for (no such file there) into
# _DOC_NOBLOB. One git cat-file --batch; an object that is not a file in neither (git show then)
_doc_blobs() {
  local LC_ALL=C hdr obj type size body rest k=0
  local -a req=("$@")
  declare -gA _DOC_BLOB=() _DOC_NOBLOB=()
  [[ $# -gt 0 ]] || return 0
  while IFS= read -r hdr; do
    [[ $k -lt ${#req[@]} ]] || break
    read -r obj type size <<< "$hdr"
    if [[ "$type" == missing ]]; then _DOC_NOBLOB["${req[$k]}"]=1; k=$(( k + 1 )); continue; fi
    [[ "$size" =~ ^[0-9]+$ ]] || break
    body=""
    [[ "$size" -eq 0 ]] || IFS= read -r -N "$size" body || break
    # the newline after the object; anything else, the stream is not read as git wrote it (a NUL
    # in a file, which read leaves out): the rest is git show's
    IFS= read -r rest || true
    [[ -z "$rest" ]] || break
    if [[ "$type" == blob ]]; then
      while [[ "$body" == *$'\n' ]]; do body="${body%$'\n'}"; done
      _DOC_BLOB["${req[$k]}"]="$body"
    fi
    k=$(( k + 1 ))
  done < <(printf '%s\n' "${req[@]}" | git -C "$FMT_SRC" cat-file --batch 2>/dev/null)
}

# A document's body on stdin, its front matter and blank lines at either end left out, on stdout;
# the lines MADR or Nygard keep in the body for its front matter's fields (Status, Date, Deciders,
# Authors, Supersedes) left out too, so a status changed there is not an edit of its body
_doc_body_text() {
  awk 'NR == 1 && /^---[ \t]*$/ { fm = 1; next } fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; next } fm { next }
       tolower($0) ~ /^[ \t]*(- )?(\*\*)?(status|date|deciders|decision-makers|authors|supersedes|superseded by)(\*\*)?:/ { next }
       { print }' | awk 'NF { s = 1 } s' | sed -e :a -e '/^[[:space:]]*$/{$d;N;ba' -e '}'
}

# --- Commands ---------------------------------------------------------------------------------

# The documents' reading, once: the source's units and items, its settings, the documents, what
# is derived. [lint]: what lint reads of them only (_doc_relations lint: not the links between
# files, nor git's dates)
_doc_ready() {
  [[ -z "${_DOC_READY:-}" ]] || return 0
  _fmt_config
  _doc_schemas
  _doc_load
  _doc_relations "${1:-}"
  _DOC_READY=1
}

# dsm document list [dir]: the documents, DOCUMENT KIND DATE STATUS UNIT TITLE; --json every key. Those
# kept as written (raw: logs and transcripts, by the hundred) only when --kind names them, or with
# --all. --front-matter: each one's front matter whole in fields (a tool's own keys, nested: vrm's
# releases), one yq for all
_fmt_cmd_doc() {
  local p rows=() all="${CLI_OPT[all]:-false}" want="${CLI_FILTER[kind]:-}" fm=""
  local -a ps=()
  _fmt_source "${1:-}"
  _fmt_require_v2
  # a document's columns (the list declares a unit's, a feature's and a decision's too)
  cli_table_as record "documents"
  # from the index alone, brought current first (1o6wghg85q): never the files nor git's log
  _doc_index_ready
  [[ "${CLI_OPT[front-matter]:-false}" != true ]] || fm=true
  for p in "${DOCS[@]}"; do
    if _fmt_in "${D_TYPE[$p]}" "$FMT_DOC_RAW"; then
      [[ "$all" == true || ",$want," == *",${D_TYPE[$p]},"* ]] || continue
    fi
    ps+=("$p")
  done
  declare -gA DOC_FM=()
  [[ -z "$fm" || ${#ps[@]} -eq 0 ]] || _doc_index_front_matters
  for p in "${ps[@]}"; do rows+=("$(_doc_row "$p")"); done
  if [[ ${#rows[@]} -gt 0 ]]; then printf '%s\n' "${rows[@]}" | anfs_table; else anfs_table < /dev/null; fi
}

# The documents as dsm document list gives them, from the index (index.sh's docs: each one's row
# as _doc_load makes it, kept when its file is read; doc_links: the links between the store's
# files; commits: each one's last), the index brought current first: DOCS and the D_* of
# _doc_load, LINKED_FROM, D_UPDATED (its last commit's date), and what _doc_relations derives of
# them (D_SUPBYD, JUSTIFIES). No file is read, nor git's log (1o6wghg85q)
_doc_index_ready() {
  [[ -z "${_DOC_READY:-}" ]] || return 0
  local p k t ty att attk ti de da st un it dc su sb ge ve ta id up rows
  _fmt_config
  _doc_schemas
  _index_lib
  _idx_ready || anfs_fail_next 1 "dsm index --rebuild" "the index of $(anfs_display "$FMT_SRC") could not be brought current"
  DOCS=() DOC_UNTYPED=() DOC_ALL=() DOC_MISPLACED=()
  declare -gA D_TYPE=() D_TYPED=() D_OLD=() D_FM=() D_PLACE=() D_DOC=() D_TITLE=() D_DESC=() D_DATE=() D_STATUS=()
  declare -gA D_UNIT=() D_ATT=() D_ATTKIND=() D_ITEMS=() D_DECISIONS=() D_SUPERSEDES=() D_SUPBY=() D_MAKERS=() D_BYID=()
  declare -gA D_TAGS=() D_GEN=() D_GENAT=() D_VERIFIED=() D_H1=() D_HEAD=()
  declare -gA LINKS_TO=() LINKED_FROM=() D_UPDATED=() D_SUPBYD=() JUSTIFIES=() DOCS_OF=()
  # an attachment's unit is its item's (the items' table) or its unit's; its last commit's date
  # as git log's %cs
  declare -p ALIAS >/dev/null 2>&1 || declare -gA ALIAS=()
  rows=$(_idx_sql -noheader -list -separator "$US" -nullvalue '' "
    SELECT d.path, d.kind, d.typed, coalesce(d.att_id, ''), coalesce(d.att_kind, ''), d.d_title, d.d_desc, d.d_date, d.d_status,
      CASE WHEN coalesce(d.d_unit, '') <> '' THEN d.d_unit
        WHEN d.att_kind = 'item' THEN coalesce((SELECT i.unit_id FROM items i WHERE i.id = d.att_id LIMIT 1), '')
        WHEN d.att_kind = 'unit' THEN d.att_id ELSE '' END,
      d.d_items, d.d_decisions, d.d_supersedes, d.d_supby, d.d_gen, d.d_verified, d.d_tags, coalesce(d.doc_id, ''),
      coalesce((SELECT date(c.committed_at, 'unixepoch', 'localtime') FROM commits c WHERE c.sha = d.commit_sha LIMIT 1), '')
    FROM docs d WHERE d.kind IS NOT NULL ORDER BY d.path;" 2>/dev/null) ||
    anfs_fail_next 1 "dsm index --rebuild" "the index of $(anfs_display "$FMT_SRC") could not be read"
  while IFS="$US" read -r p ty k att attk ti de da st un it dc su sb ge ve ta id up; do
    [[ -n "$p" ]] || continue
    DOCS+=("$p")
    D_TYPE[$p]="$ty" D_TYPED[$p]="" D_ATT[$p]="$att" D_ATTKIND[$p]="$attk" D_TITLE[$p]="$ti" D_DESC[$p]="$de"
    [[ "$k" != 1 ]] || D_TYPED[$p]=1
    D_DATE[$p]="$da" D_STATUS[$p]="$st" D_UNIT[$p]="$un" D_ITEMS[$p]="$it" D_DECISIONS[$p]="$dc"
    D_SUPERSEDES[$p]="$su" D_SUPBY[$p]="$sb" D_GEN[$p]="$ge" D_VERIFIED[$p]="$ve" D_TAGS[$p]="$ta"
    [[ -z "$id" ]] || D_BYID[$id]="$p"
    [[ -z "$up" ]] || D_UPDATED[$p]="$up"
    # what it is, known: no file read for it (_fmt_url's _rec_type_of: no record of a tool's)
    _REC_TK[$FMT_SRC/$p]="/"
  done <<< "$rows"
  # the links to each, from the store's Markdown files (those still there)
  while IFS="$US" read -r p t; do
    [[ -n "$p" && -n "$t" ]] || continue
    LINKED_FROM[$t]+="${LINKED_FROM[$t]:+ }$p"
  done < <(_idx_sql -noheader -list -separator "$US" "SELECT l.path, l.target FROM doc_links l
    WHERE l.target GLOB '*.md' AND (l.target IN (SELECT path FROM docs) OR l.target IN (SELECT path FROM records))
    ORDER BY l.path, l.rowid;" 2>/dev/null)
  # what is derived of their fields (its lint part: the links and the dates are the index's, kept)
  local lf up_s
  lf=$(declare -p LINKED_FROM) up_s=$(declare -p D_UPDATED)
  _doc_relations lint
  eval "${lf/declare -A/declare -gA}"; eval "${up_s/declare -A/declare -gA}"
  _DOC_READY=1
}

# Each listed document's front matter whole (--front-matter), as the index keeps it (docs.d_fm:
# yq's JSON of it, read with its file), into DOC_FM[path] ({} none)
_doc_index_front_matters() {
  local p f
  while IFS="$US" read -r p f; do
    [[ -z "$p" ]] || DOC_FM[$p]="${f:-\{\}}"
  done < <(_idx_sql -noheader -list -separator "$US" "SELECT path, coalesce(d_fm, '{}') FROM docs WHERE kind IS NOT NULL;" 2>/dev/null)
  for p in "${DOCS[@]}"; do : "${DOC_FM[$p]:={\}}"; done
}

# The front matter of documents <path>... (the source's), each whole as compact JSON ({} with none,
# or one that is no map), into DOC_FM[path]: one yq over the stream of them all, else (one does
# not parse) a yq each, the one that fails {}
_doc_front_matters() {
  local p i=0 out
  local -a abs=() lines=()
  for p in "$@"; do abs+=("$FMT_SRC/$p"); done
  # each file's front matter as one YAML document of a stream (none: an empty one)
  out=$(awk 'FNR == 1 { print "---"; fm = ($0 ~ /^---[ \t]*$/); next }
    fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; next } fm { print }' "${abs[@]}" |
    yq -o=json -I=0 'select(type == "!!map") // {}' 2>/dev/null) || out=""
  mapfile -t lines <<< "$out"
  if [[ -n "$out" && ${#lines[@]} -eq $# ]]; then
    for p in "$@"; do DOC_FM[$p]="${lines[$i]}"; i=$(( i + 1 )); done
    return 0
  fi
  for p in "$@"; do
    DOC_FM[$p]=$(yq --front-matter=extract -o=json -I=0 'select(type == "!!map") // {}' "$FMT_SRC/$p" 2>/dev/null) || DOC_FM[$p]='{}'
    [[ "${DOC_FM[$p]}" == "{"* ]] || DOC_FM[$p]='{}'
  done
}

# One document's row (the docs command's --table)
_doc_row() {
  local p="$1" just="${JUSTIFIES[$1]:-}"
  _fmt_url doc "$p"
  anfs_row "$p" "${D_TYPE[$p]}" "${D_DATE[$p]:0:10}" "${D_STATUS[$p]}" "${D_UNIT[$p]}" "${D_TITLE[$p]}" \
    "${D_DATE[$p]}" "${D_DESC[$p]}" "${D_ITEMS[$p]}" "${D_ATT[$p]}" "${D_ATTKIND[$p]}" "${D_DECISIONS[$p]}" "${D_SUPERSEDES[$p]}" \
    "${D_SUPBYD[$p]:-}" "$just" "${LINKED_FROM[$p]:-}" "${D_UPDATED[$p]:-}" "${D_GEN[$p]}" "${D_VERIFIED[$p]}" \
    "${D_TAGS[$p]}" "$([[ -n "${D_TYPED[$p]}" ]] && echo true || echo false)" "$(_doc_frozen "$p" && echo true || echo false)" \
    "$FMT_SRC/$p" "$REPLY" "${DOC_FM[$p]:-}"
}

# dsm decision list [dir]: every ADR, newest first: DECISION DATE STATUS UNIT TITLE; --json adds
# ref, kind, path, line, by, supersedes, superseded_by, justifies (the units' D<n>, which documents
# name too, are wim decision list's)
_fmt_cmd_decision() {
  local k rows=() just
  _fmt_source "${1:-}"
  _fmt_require_v2
  _fmt_load
  _doc_ready
  _doc_decisions
  for k in "${DECS[@]}"; do
    just="${JUSTIFIES[$k]:-}"
    rows+=("$(anfs_row "${DEC_ID[$k]}" "${DEC_DATE[$k]}" "${DEC_STATUS[$k]}" "${DEC_UNIT[$k]}" "${DEC_TITLE[$k]}" \
      "$k" "${DEC_KIND[$k]}" "${DEC_PATH[$k]}" "${DEC_LINE[$k]}" "${DEC_BY[$k]}" "${DEC_SUP[$k]}" "${DEC_SUPBY[$k]}" "$just")")
  done
  if [[ ${#rows[@]} -gt 0 ]]; then printf '%s\n' "${rows[@]}" | anfs_table; else anfs_table < /dev/null; fi
}

# The documents of a unit or an item, as show's documents entries (path, kind, date, status, title,
# description, relation: attached, names it, of its items)
_doc_show_documents() {
  local id="$1" kind="$2" p rel
  local -a ps=()
  _doc_ready
  for p in ${DOCS_OF[$id]:-}; do ps+=("$p"); done
  # a unit's: also its items' attachments and the documents naming them
  if [[ "$kind" == unit ]]; then
    local it
    for it in "${ITEMS[@]}"; do
      [[ "${I_UNIT[$it]}" == "$id" ]] || continue
      for p in ${DOCS_OF[$it]:-}; do [[ " ${ps[*]} " == *" $p "* ]] || ps+=("$p"); done
    done
  fi
  [[ ${#ps[@]} -eq 0 ]] || _doc_schemas
  for p in "${ps[@]}"; do
    ! _fmt_in "${D_TYPE[$p]}" "$FMT_DOC_RAW" || continue
    if [[ "${D_ATT[$p]}" == "$id" ]]; then rel=attached
    elif [[ " ${D_ITEMS[$p]} " == *" $id "* ]]; then rel=names
    elif [[ "$kind" == unit && "${D_ATTKIND[$p]}" == item ]]; then rel=item
    elif [[ "${D_UNIT[$p]}" == "$id" ]]; then rel=unit
    else rel=item
    fi
    anfs_entry --text "${D_TYPE[$p]}: ${D_TITLE[$p]}" documents "$p" "${D_DATE[$p]:-${D_UPDATED[$p]:-}}" \
      "kind=${D_TYPE[$p]}" "created_at=${D_DATE[$p]}" "status=${D_STATUS[$p]}" "title=${D_TITLE[$p]}" \
      "description=${D_DESC[$p]}" "relation=$rel" "attached_to=${D_ATT[$p]}"
  done
}

# dsm show <path>: one document, its fields and both directions of every relation
_doc_show() {
  local p="$1" url="${2:-}" i a
  local -a items=()
  anfs_field id "$p"
  anfs_field kind "${D_TYPE[$p]}" "$([[ -n "${D_TYPED[$p]}" ]] || echo "by its place")"
  anfs_field path "$FMT_SRC/$p"
  anfs_field url "$url"
  anfs_field type document
  anfs_field title "${D_TITLE[$p]}"
  anfs_field description "${D_DESC[$p]}"
  anfs_field created_at "${D_DATE[$p]}"
  anfs_field updated "${D_UPDATED[$p]:-}"
  anfs_field status "${D_STATUS[$p]}" "$(_doc_frozen "$p" && echo "frozen: its body is not edited")"
  anfs_field frozen "$(_doc_frozen "$p" && echo true || echo false)"
  anfs_field unit_id "${D_UNIT[$p]}"
  anfs_field attached_to "${D_ATT[$p]}" "${D_ATTKIND[$p]}"
  anfs_field generated "${D_GEN[$p]}" "${D_GENAT[$p]}"
  anfs_field verified "${D_VERIFIED[$p]}"
  anfs_field decision_makers "${D_MAKERS[$p]}"
  # shellcheck disable=SC2086 # lists of words
  {
    anfs_items item_ids ${D_ITEMS[$p]}
    anfs_items decision_ids ${D_DECISIONS[$p]}
    anfs_items justifies ${JUSTIFIES[$p]:-}
    anfs_items superseded_ids ${D_SUPERSEDES[$p]}
    anfs_items superseded_by ${D_SUPBYD[$p]:-}
    anfs_items linked_from ${LINKED_FROM[$p]:-}
    anfs_items links_to ${LINKS_TO[$p]:-}
    anfs_items tags ${D_TAGS[$p]}
  }
  # what it names and what names it, across stores (FORMAT.md 2.11): a document is a record a
  # {store, id} names (a notice's document, an item's refs:), as an item or a unit is
  _fmt_show_refs "$p" "$FMT_SRC/$p"
  _fmt_body_of "$FMT_SRC/$p"
  anfs_block body "$REPLY"
  anfs_detail
}

# dsm show <path> of a document (FORMAT.md 2.9; an attachment of a record is the document it is):
# its fields, relations and what names it (_doc_show); --front-matter, its front matter whole as
# JSON (a tool's document's own keys, nested ones too); --url its link. 1 (nothing said) when
# <ref> is no document's path: dsm show reads it as a record
_fmt_cmd_show_doc() {
  local ref="${1:-}" dp
  if [[ "$ref" == */*/* ]] && _fmt_address "$ref"; then
    # an address of a document: its name (or id) in its store's documents, else a record's (a unit)
    [[ "$ADDR_TYPE" == document ]] || return 1
    _fmt_source "${CLI_OPT[source]:-}" "$ref"
    _fmt_require_v2
    _doc_by_handle "$ADDR_NAME" || return 1
    ref="$REPLY"
  elif [[ "$ref" != */* && "$ref" != *.md ]]; then
    # an id or a name: a document's when the store's index has one by it (thistle, anfs-mdzl4)
    [[ -n "$ref" && "$ref" != *#* && "$ref" != *:* ]] || return 1
    _fmt_source "${CLI_OPT[source]:-}" "$ref"
    _fmt_require_v2
    _doc_by_handle "$ref" || return 1
    ref="$REPLY"
  else
    _fmt_source "${CLI_OPT[source]:-}"
    _fmt_require_v2
  fi
  _fmt_load
  _doc_ready
  _doc_find "$ref" || return 1
  dp="$REPLY"
  if [[ "${CLI_OPT[front-matter]:-false}" == true ]]; then
    yq --front-matter=extract -o=json -I=0 '. // {}' "$FMT_SRC/$dp" 2>/dev/null ||
      anfs_fail 65 "$dp: its front matter is not YAML"
    return 0
  fi
  _fmt_url doc "$dp"
  if [[ "${CLI_OPT[url]:-false}" == true ]]; then _fmt_url_only "$REPLY"; return 0; fi
  _doc_show "$dp" "$REPLY"
}

# The document of the store whose id or name is <word> (the index's docs: doc_id, name), its path
# (relative) into REPLY; 1 when none has it
_doc_by_handle() {
  local q
  REPLY=""
  _index_lib
  _idx_usable || return 1
  _idx_refresh 2>/dev/null || return 1
  _idx_q "$1"; q="$REPLY"
  REPLY=$(_idx_sql -noheader -list "SELECT path FROM docs WHERE doc_id = $q UNION ALL SELECT path FROM docs WHERE name = $q LIMIT 1;" 2>/dev/null) || REPLY=""
  [[ -n "$REPLY" ]]
}

# --- dsm attachment show ---------------------------------------------------------------------

# The media types an attachment's file is read as, by its extension (anfs-7hf2x): the images a
# document links
declare -gA DOC_MEDIA=([png]=image/png [jpg]=image/jpeg [jpeg]=image/jpeg [gif]=image/gif
  [webp]=image/webp [svg]=image/svg+xml)

# Whether <rel> (a path relative to the store, no .. or dot segment in it) is a file of a record's
# or a document's (FORMAT.md 1, 2.9): in records/, named for its record (<id>-<slug>.<part>, a
# directory of one too); elsewhere in the directory beside a
# document of the same name, at any depth (notes/x/a.png beside notes/x.md)
_doc_attachment_place() {
  local rel="$1" d
  if [[ "$rel" == "$DSM_RECORDS_DIR"/* ]]; then [[ "${rel#"$DSM_RECORDS_DIR"/}" == [!.]*.* ]]; return; fi
  d="${rel%/*}"
  [[ "$d" != "$rel" ]] || return 1
  while :; do
    [[ ! -f "$FMT_SRC/$d.md" ]] || return 0
    [[ "$d" == */* ]] || return 1
    d="${d%/*}"
  done
}

# dsm attachment show <path>: one file of a record's attachment or of a document's directory,
# inside the store only (its path canonical, and in it): its path, media type (by its extension)
# and size, and in --json its bytes, base64 (content). 1: outside the store, in no record's or
# document's place, a dot-directory's, not a file, or over ANFS_DSM_ATTACHMENT_MAX bytes; 64: a type
# it does not read
_fmt_cmd_attachment_show() {
  local ref="${1:-}" rel ext type real size max seg
  [[ -n "$ref" ]] || cli_usage_err "give an attachment's path (dsm attachment show <path>)"
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  ext="${ref##*/}"
  [[ "$ext" == *.* ]] && ext="${ext##*.}" || ext=""
  type="${DOC_MEDIA[${ext,,}]:-}"
  [[ -n "$type" ]] || cli_usage_err "$ref: not a type dsm reads (png, jpg, jpeg, gif, webp, svg)"
  rel="$ref"
  if [[ "$rel" == /* ]]; then
    anfs_canon_reply "${rel%/*}"
    rel="$REPLY/${rel##*/}"
    [[ "$rel" != "$FMT_SRC"/* ]] || rel="${rel#"$FMT_SRC"/}"
  fi
  rel="${rel#./}"
  # relative to the store, with no segment that climbs out or hides (.., ., .git, .anfs)
  local -a segs=()
  IFS=/ read -ra segs <<< "$rel"
  for seg in "${segs[@]}"; do
    [[ -n "$seg" && "$seg" != .* ]] || anfs_fail 1 "$ref: no attachment in $(anfs_display "$FMT_SRC")"
  done
  [[ "$rel" != /* ]] && _doc_attachment_place "$rel" ||
    anfs_fail 1 "$ref: no attachment in $(anfs_display "$FMT_SRC")"
  # the file itself, its directories' and its own links followed: still in the store, and a file
  local hops=0 link
  real="$FMT_SRC/$rel"
  while [[ -e "$real" ]]; do
    anfs_canon_reply "${real%/*}"
    real="$REPLY/${real##*/}"
    [[ -L "$real" ]] && (( hops++ < 8 )) || break
    link=$(readlink "$real")
    [[ "$link" == /* ]] || link="$REPLY/$link"
    real="$link"
  done
  [[ "$real" == "$FMT_SRC"/* && -f "$real" && ! -L "$real" ]] ||
    anfs_fail 1 "$ref: no attachment in $(anfs_display "$FMT_SRC")"
  size=$(wc -c < "$real")
  size="${size//[[:space:]]/}"
  max="${ANFS_DSM_ATTACHMENT_MAX:-5242880}"
  [[ "$max" =~ ^[0-9]+$ ]] || cli_usage_err "ANFS_DSM_ATTACHMENT_MAX=$max: a number of bytes"
  (( size <= max )) || anfs_fail 1 "$ref: $size bytes, over ANFS_DSM_ATTACHMENT_MAX ($max)"
  anfs_field path "$rel"
  anfs_field type "$type"
  anfs_field size "$size"
  if anfs_json_on; then anfs_field content "$(base64 < "$real" | tr -d '\n')"; fi
  anfs_detail
}

# --- dsm document create, doc create --attach -----------------------------------------------------

# The next ADR's file name for <slug> into REPLY: the project's pattern's numbering (docs.adr's
# pattern: 0008-<slug>.md), else <prefix>-NNN-<slug>.md, one past the highest of the store's ADRs
# (the index's documents of kind adr, never another kind's: a note's dated name is no number,
# 9d7df4ea). An ADR's number: its file's (after the record's id), else its title's or its first
# heading's ("ADR 0008: ...", "ADR acme-003: ..."; a file whose number was left out of its name,
# dsm migrate --to 4). After _idx_ready
_doc_adr_name() {
  local slug="$1" p title h1 base n max=0 width=3 pre="" fre tre
  _fmt_prefix
  if [[ -n "${_CFG_ADR_PATTERN:-}" && "$_CFG_ADR_PATTERN" =~ ^((\[0-9\])+) ]]; then
    width=$(( ${#BASH_REMATCH[1]} / 5 )) fre='^([0-9]+)[-_]' tre='^ADR[[:space:]]+([0-9]+)([^0-9]|$)'
  else
    pre="$FMT_PREFIX-" fre="^$FMT_PREFIX-([0-9]+)-" tre="^ADR[[:space:]]+$FMT_PREFIX-([0-9]+)([^0-9]|$)"
  fi
  while IFS="$US" read -r p title h1; do
    [[ -n "$p" ]] || continue
    base="${p##*/}"
    # in records/, after the record's id (<id>-<number>-<slug>.md)
    [[ ! "$base" =~ ^[0-9a-z]{$DSM_ID_LEN}-(.+)$ ]] || base="${BASH_REMATCH[1]}"
    [[ "$base" =~ $fre || "$title" =~ $tre || "$h1" =~ $tre ]] || continue
    n=$(( 10#${BASH_REMATCH[1]} ))
    (( n <= max )) || max=$n
  done < <(_idx_sql -noheader -list -separator "$US" -nullvalue '' \
    "SELECT path, title, CASE WHEN substr(body, 1, 2) = '# ' THEN substr(body, 3, instr(body || char(10), char(10)) - 3) ELSE '' END FROM docs WHERE type = 'adr';" 2>/dev/null)
  printf -v REPLY '%s%0*d-%s.md' "$pre" "$width" $(( max + 1 )) "$slug"
}

# dsm document create --kind adr|standard|guide|glossary|note <title...>: the document at its kind's home,
# its front matter written (type: document, its kind; an ADR: the next number, status proposed, and
# MADR's sections; the
# glossary: GLOSSARY.md at the root, its shape's first lines, FORMAT.md 2.13). -n: where it would
# be written, and whether a document is there (a tool's document: its path before it is written), the
# checks the write makes made (an existing one without --replace: 73), nothing written
_fmt_cmd_new_doc() {
  local title="$*" type="${CLI_OPT[kind]:-}" unit="${CLI_OPT[unit]:-}" ids="${CLI_OPT[items]:-}"
  local desc="${CLI_OPT[description]:-}" dir file today body q a name from="${CLI_OPT[from]:-}" text="" commit=false
  local dry=false
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  [[ "${CLI_OPT[dry-run]:-false}" != true ]] || dry=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}" ]] || cli_usage_err "-m and --trailer are --commit's"
  if [[ -n "$from" ]]; then
    if [[ "$from" == - ]]; then text=$(cat)
    else [[ -f "$from" ]] || cli_usage_err "--from: no file $from"; text=$(< "$from"); fi
    [[ -n "${text//[[:space:]]/}" ]] || cli_usage_err "--from: no document"
    [[ -z "$unit$ids$desc" ]] || cli_usage_err "--from: its front matter says unit, items and description"
  elif $dry; then
    [[ -n "${title//[[:space:]]/}${CLI_OPT[name]:-}" ]] || cli_usage_err "-n: a title or --name, for where it would be written"
  else
    [[ -z "${CLI_OPT[replace]:-}" ]] || cli_usage_err "--replace is --from's"
    [[ -n "${title//[[:space:]]/}" ]] || cli_usage_err "a document needs a title"
  fi
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  _fmt_load
  _fmt_config
  _doc_schemas
  # a kind a schema of the catalog declares that the store's schemas have not: refused (beret,
  # sage Q11), naming the command that adds it
  if ! _fmt_in "$type" "$FMT_DOC_TYPES ${_CFG_TYPES:-}" && _sch_kind_schema "$type"; then
    local ks="$REPLY"
    _sch_store_name "$FMT_SRC"
    anfs_fail_next 1 "dsm schema add $REPLY $ks" "kind $type: in no schema of the store's (its store.yml's schemas:): its schema is $ks"
  fi
  if [[ -n "$from" ]] || $dry; then
    _fmt_in "$type" "$FMT_DOC_NEW $FMT_DOC_TOOLS ${_CFG_TYPES:-}" || cli_usage_err "--kind: one of $FMT_DOC_NEW $FMT_DOC_TOOLS${_CFG_TYPES:+ (or of the project: $_CFG_TYPES)}"
  else
    _fmt_in "$type" "$FMT_DOC_NEW ${_CFG_TYPES:-}" || cli_usage_err "--kind: one of $FMT_DOC_NEW${_CFG_TYPES:+ (or of the project: $_CFG_TYPES)} ($FMT_DOC_TOOLS: --from)"
  fi
  [[ -z "$unit" || -n "${U_FILE[$unit]:-}" ]] || unit="${U_BYNAME[$unit]:-$unit}"
  [[ -z "$unit" || -n "${U_FILE[$unit]:-}" ]] || anfs_fail_next 1 "dsm document list --kind unit" "$unit: no such unit"
  ids="${ids//,/ }"
  for a in $ids; do [[ -n "${I_FILE[$a]:-}" || -n "${ALIAS[$a]:-}" ]] || anfs_fail_next 1 "dsm list" "--items $a: no such item"; done
  _doc_home "$type" || REPLY="$DSM_RECORDS_DIR"
  dir="$REPLY"
  _now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  if [[ -n "$from" ]]; then
    _doc_from "$text" "$type" "$title"; body="$REPLY"
    [[ -n "$title" ]] || title="$DOC_FROM_TITLE"
  fi
  # a standalone document's id (the store engine's: every one in records/ has one, FORMAT.md 1) and
  # its name (its title's words, unique in the store across types: thistle, anfs-mdzl4); a --from
  # text's own id kept
  local did="" dname="" prev=""
  if [[ "$dir" == "$DSM_RECORDS_DIR" ]] || _fmt_in "$type" "$DOC_ID_KINDS"; then
    [[ -z "$from" ]] || { _doc_fm_key id "$body"; did="$REPLY"; _doc_fm_key name "$body"; dname="$REPLY"; }
    _index_lib
    _idx_ready
    # --name in records/: the document's name (its file <id>-<name>.md); with --replace, the
    # document of that name written again (its id and file kept)
    if [[ "$dir" == "$DSM_RECORDS_DIR" && -n "${CLI_OPT[name]:-}" ]]; then
      [[ "${CLI_OPT[name]}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*\.md$ ]] || cli_usage_err "--name ${CLI_OPT[name]}: a file name, <name>.md (letters, digits, . _ -)"
      _fmt_slug "${CLI_OPT[name]%.md}"; dname="$REPLY"
      # a record's own file name given (<id>-<name>.md: a tool writing it again)
      if [[ "${CLI_OPT[name]}" =~ ^([0-9a-z]{10})-(.+)\.md$ && -f "$FMT_SRC/$DSM_RECORDS_DIR/${CLI_OPT[name]}" ]]; then
        prev="$DSM_RECORDS_DIR/${CLI_OPT[name]}" dname="${BASH_REMATCH[2]}"
        [[ -n "$did" ]] || did="${BASH_REMATCH[1]}"
      fi
      # the file of that name there: records/<id>-<name>.md (its id the engine's)
      local pf
      [[ -z "$prev" ]] || pf=""
      [[ -n "$prev" ]] || for pf in "$FMT_SRC/$DSM_RECORDS_DIR"/*-"$dname".md; do
        [[ -f "$pf" ]] || continue
        pf="${pf##*/}"
        [[ "${pf%%-*}" =~ ^[0-9a-z]{10}$ && "${pf#*-}" == "$dname.md" ]] || continue
        prev="$DSM_RECORDS_DIR/$pf"
        [[ -n "$did" ]] || did="${pf%%-*}"
        break
      done
    fi
    [[ -n "$did" ]] || { _rec_new_id; did="$REPLY"; }
    if [[ -z "$dname" ]]; then
      if [[ "$type" == glossary ]]; then dname=glossary; else _fmt_slug "$title"; dname="$REPLY"; fi
      local base="$dname" k=2
      while _rec_alias_taken "$dname" "" "$did"; do dname="$base-$k" k=$(( k + 1 )); done
    fi
  fi
  if [[ -n "$prev" ]]; then
    name="${prev##*/}"
  elif [[ "$dir" == "$DSM_RECORDS_DIR" && -n "${CLI_OPT[name]:-}" ]]; then
    name="$did-$dname.md"
  elif [[ -n "${CLI_OPT[name]:-}" ]]; then
    name="${CLI_OPT[name]}"
    [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*\.md$ ]] || cli_usage_err "--name $name: a file name, <name>.md (letters, digits, . _ -)"
    [[ "$type" != glossary || "$name" == GLOSSARY.md ]] || cli_usage_err "--name: the glossary is GLOSSARY.md"
  else
    _fmt_slug "$title"
    # records/<id>-<slug>.md; an ADR's number in its slug (<id>-0009-<slug>.md: cited "ADR 0009")
    if [[ "$type" == adr ]]; then _doc_adr_name "$REPLY"; name="${did:+$did-}$REPLY"
    elif [[ "$type" == glossary ]]; then name=GLOSSARY.md
    elif [[ -n "$did" ]]; then name="$did-$REPLY.md"
    else name="$REPLY.md"; fi
  fi
  # its id and name in its front matter, after its kind (a --from text with none)
  if [[ -n "$did" && -n "$from" ]]; then
    if ! grep -q '^id:' <<< "$(awk 'NR > 1 && /^(---|\.\.\.)/ { exit } NR > 1' <<< "$body")"; then
      # its name where its kind has one (Quire's: a tool's kind, a release, a context, has none)
      local nm="$dname"
      _fmt_in "$type" "$DOC_ID_KINDS" || nm=""
      body=$(awk -v ID="$did" -v NAME="$nm" '{ print } NR > 1 && !put && /^kind[ \t]*:/ { print "id: " ID; if (NAME != "") print "name: " NAME; put = 1 }' <<< "$body")
    fi
  fi
  file="$FMT_SRC/$dir/$name"
  [[ "$dir" != . ]] || file="$FMT_SRC/$name"
  [[ ! -e "$file" || "${CLI_OPT[replace]:-false}" == true ]] || anfs_fail_next 73 "dsm document create --replace" "$(anfs_display "$file") exists"
  if $dry; then
    local exists=false at="$dir/$name"
    [[ ! -e "$file" ]] || exists=true
    [[ "$dir" != . ]] || at="$name"
    _fmt_url doc "$at"
    if anfs_json_on; then anfs_result path "$file" kind "$type" exists? "$exists" url "$REPLY"; return 0; fi
    printf '%s\n' "$(anfs_display "$file")"
    if $exists; then anfs_info "would write over it (-n: nothing written)"; else anfs_info "would write it (-n: nothing written)"; fi
    return 0
  fi
  if [[ -z "$from" ]]; then
    q="${title//\\/\\\\}"; q="${q//\"/\\\"}"
    body="---"$'\n'"type: document"$'\n'"kind: $type"$'\n'
    [[ -z "$did" ]] || body+="id: $did"$'\n'"name: $dname"$'\n'
    body+="title: \"$q\""$'\n'
    if [[ -n "$desc" ]]; then q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; body+="description: \"$q\""$'\n'; fi
    # a dated kind's created_at; its workflow's initial state (the workflow capability's: an
    # ADR's proposed, a standard's or a guide's draft; a note's is unsaid)
    if _fmt_in "$type" "$FMT_DOC_DATED"; then _now; _rp_iso_now "$REPLY"; body+="created_at: \"$REPLY\""$'\n'; fi
    if dsm_schema_workflow document "$type" && [[ -n "$QL_INITIAL" && "$REPLY" =~ ^[a-z_]+$ ]]; then body+="$REPLY: $QL_INITIAL"$'\n'; fi
    [[ -z "$unit" ]] || body+="unit_id: $unit"$'\n'
    [[ -z "$ids" ]] || body+="item_ids: [${ids// /, }]"$'\n'
    _dsm_generated; [[ -z "$REPLY" ]] || body+="$REPLY"$'\n'
    body+="---"$'\n\n'"# $title"$'\n'
    case "$type" in
      adr) body+=$'\n'"## Context and Problem Statement"$'\n\n'"## Considered Options"$'\n\n'"## Decision Outcome"$'\n\n'"### Consequences"$'\n' ;;
      standard) body+=$'\n'"For <who follows it>: <what it rules, in one line>."$'\n' ;;
      glossary) body+=$'\n'"For <who reads it>: the words <the store's work> uses, one per concept."$'\n\n'"## <a group of terms>"$'\n\n'"### <term>"$'\n\n'"<What it is, in one or two sentences.>"$'\n\n'"- Avoid: <the words not to use for it>"$'\n'"- Decided: <the item or decision that settled it>"$'\n' ;;
    esac
  fi
  mkdir -p -- "$FMT_SRC/$dir"
  anfs_write_atomic "$file" "$body" || anfs_fail 1 "cannot write $(anfs_display "$file")"
  local at="$dir/$name" sha=""
  [[ "$dir" != . ]] || at="$name"
  if $commit; then _doc_commit "$at" "${CLI_OPT[message]:-$type: $title}" $ids; sha="$REPLY"; fi
  _fmt_url doc "$at"
  if anfs_json_on; then
    if $commit; then anfs_result path "$file" kind "$type" url "$REPLY" commit "$sha"; else anfs_result path "$file" kind "$type" url "$REPLY"; fi
    return 0
  fi
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
  if $commit; then anfs_info "committed $sha"
  else anfs_next "git add -- $(anfs_display "$file") && git commit --only -m \"...\" -- <paths>"
  fi
}

# A document given whole (new doc --from), checked, into REPLY: <text> <kind> [<title>
# [<description>]]. Its front matter must be YAML, a map; its type: document and its kind: <kind>
# (written first when missing; another type or kind refused, 65: one written before Quire 3,
# type: <kind>, too); a dated kind's created_at: now when missing; <description> its description:
# when it has none (one there and one given: 64). Then Quire's rules for its kind (core's
# dsm_schema_record_rules: the fields its kind has and requires, their values): an error refused
# (65), and for a kind a person writes (not generated) a field its kind has not too (a generated
# kind's tool writes the fields Quire declares for it). No front matter: one is made (type, kind,
# title, description, date, generated). The title: <title>, else its title:, else its first #
# heading, into DOC_FROM_TITLE; its description into DOC_FROM_DESC
_doc_from() {
  local text="$1" type="$2" title="$3" desc="${4:-}" fm="" rest json t k q f rule lvl msg
  DOC_FROM_TITLE="" DOC_FROM_DESC=""
  [[ -n "${desc//[[:space:]]/}" ]] || desc=""
  if [[ "$text" == "---"$'\n'* ]]; then
    rest="${text#---$'\n'}"
    [[ "$rest" == *$'\n'"---"$'\n'* || "$rest" == *$'\n'"---" ]] || anfs_fail 65 "--from: its front matter does not close (---)"
    fm="${rest%%$'\n'---*}"
    rest="${rest#"$fm"$'\n'---}"
    json=$(yq -p yaml -o json -I=0 '.' <<< "$fm" 2>/dev/null) || anfs_fail 65 "--from: its front matter is not YAML"
    [[ "$(jq -r 'type' <<< "$json")" == object ]] || anfs_fail 65 "--from: its front matter is not a map of fields"
    t=$(jq -r '.type // "" | tostring' <<< "$json") k=$(jq -r '.kind // "" | tostring' <<< "$json")
    if [[ -n "$t" && "$t" != document ]]; then
      if [[ "$t" == "$type" ]]; then anfs_fail 65 "--from: type: $t is Quire 2's: a document is type: document, kind: $t"; fi
      anfs_fail 65 "--from: type: $t: a document is type: document (kind: $type)"
    fi
    [[ -z "$k" || "$k" == "$type" ]] || cli_usage_err "--from: its kind: is $k, not --kind's $type"
    DOC_FROM_TITLE=$(jq -r '.title // "" | tostring' <<< "$json")
    DOC_FROM_DESC=$(jq -r '.description // "" | tostring' <<< "$json")
    [[ -z "$desc" || -z "$DOC_FROM_DESC" ]] || cli_usage_err "--from: its front matter has a description: give none"
    # type: document and its kind, first (kind: after type: when it has one)
    if [[ -z "$t" ]]; then fm="type: document"$'\n'"kind: $type"$'\n'"$fm"
    elif [[ -z "$k" ]]; then fm=$(awk -v K="$type" '{ print } !d && /^type[ \t]*:/ { print "kind: " K; d = 1 }' <<< "$fm")
    fi
    if [[ -n "$desc" ]]; then
      q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; fm+=$'\n'"description: \"$q\""; DOC_FROM_DESC="$desc"
    fi
    if _fmt_in "$type" "$FMT_DOC_DATED" && [[ "$(jq -r 'has("created_at")' <<< "$json")" != true ]]; then
      _now; _rp_iso_now "$REPLY"; fm+=$'\n'"created_at: \"$REPLY\""
    fi
  else
    rest="$text"
  fi
  while [[ "$rest" == $'\n'* ]]; do rest="${rest#$'\n'}"; done
  [[ -n "$title$DOC_FROM_TITLE" ]] || DOC_FROM_TITLE=$(awk '/^# / { sub(/^# +/, ""); print; exit }' <<< "$rest")
  [[ -n "$title" ]] || title="$DOC_FROM_TITLE"
  [[ -n "${title//[[:space:]]/}" ]] || cli_usage_err "--from: no title (give one, or a title: or a # heading in it)"
  if [[ -z "$fm" ]]; then
    q="${title//\\/\\\\}"; q="${q//\"/\\\"}"
    fm="type: document"$'\n'"kind: $type"$'\n'"title: \"$q\""
    if [[ -n "$desc" ]]; then
      q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; fm+=$'\n'"description: \"$q\""; DOC_FROM_DESC="$desc"
    fi
    if _fmt_in "$type" "$FMT_DOC_DATED"; then _now; _rp_iso_now "$REPLY"; fm+=$'\n'"created_at: \"$REPLY\""; fi
    _dsm_generated; [[ -z "$REPLY" ]] || fm+=$'\n'"$REPLY"
  fi
  # Quire's rules for its kind, over the front matter as it will be written (a kind of the
  # project's, docs.types, is no kind of Quire's: its own fields are its)
  json=$(yq -p yaml -o json -I=0 '.' <<< "$fm" 2>/dev/null) || anfs_fail 65 "--from: its front matter is not YAML"
  while IFS="$US" read -r f rule lvl msg; do
    [[ -n "$f" ]] || continue
    if ! _fmt_in "$type" "$FMT_DOC_TYPES" && _fmt_in "$type" "${_CFG_TYPES:-}"; then
      [[ "$f" != kind && "$rule" != field ]] || continue
    fi
    [[ "$f" != status || -z "${CFG_STATUS[$type]:-}" ]] || continue
    [[ "$rule" != field || "$f" != x-* ]] || continue
    [[ "$lvl" == error ]] || { [[ "$rule" == field ]] && ! _fmt_in "$type" "$FMT_DOC_GENERATED"; } || continue
    anfs_fail 65 "--from: $msg (a $type: dsm schema show anfs/document --kind $type)"
  done < <(dsm_schema_record_rules document "$json")
  while [[ "$rest" == *$'\n' ]]; do rest="${rest%$'\n'}"; done
  REPLY="---"$'\n'"$fm"$'\n'"---"$'\n'
  [[ -z "$rest" ]] || REPLY+=$'\n'"$rest"$'\n'
}

# Commit document <rel> of the source (git commit --only) with <message>, a Dsm-Item: per <id>
# (its items:), --trailer's after; its short hash into REPLY
_doc_commit() {
  local rel="$1" msg="$2" tr="" t
  shift 2
  for t in "$@"; do tr+="${tr:+$'\n'}Dsm-Item: $t"; done
  git -C "$FMT_SRC" rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC") is not a git repository: written, not committed"
  _dsm_commit "$msg" "$tr" "$rel"
}

# dsm document create --attach research|review|findings <id> [description...]: an attachment of an item
# (a kind with the attached capability), items/<id>-<slug>.<kind>.md, its front matter written
# (type: document, its kind, date, the description: what
# it concluded). --from: the document whole, its front matter merged or made (_doc_from: type,
# date, the description given); --replace writes over one there (--from's); -n: where it would
# write, the checks made, nothing written; --commit: committed, Dsm-Item: <id>. Its type is
# --attach's and its place and unit its record's: --type, --name, --unit and --items are refused
_fmt_cmd_new_attach() {
  local type="${CLI_OPT[attach]}" ref="${1:-}" id rel file today body q desc o
  local from="${CLI_OPT[from]:-}" text="" dry=false commit=false replace=false sha=""
  shift || true
  desc="$*"
  for o in kind name unit items; do
    [[ -z "${CLI_OPT[$o]:-}" ]] || cli_usage_err "--$o is not --attach's: its kind is --attach's, its place and unit its record's"
  done
  if [[ -n "${CLI_OPT[description]:-}" ]]; then
    [[ -z "${desc//[[:space:]]/}" ]] || cli_usage_err "--attach: a description or --description, not both"
    desc="${CLI_OPT[description]}"
  fi
  [[ "${CLI_OPT[dry-run]:-false}" != true ]] || dry=true
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  [[ "${CLI_OPT[replace]:-false}" != true ]] || replace=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}" ]] || cli_usage_err "-m and --trailer are --commit's"
  [[ -n "$ref" ]] || cli_usage_err "--attach $type <id>: the item it is an attachment of"
  if [[ -n "$from" ]]; then
    if [[ "$from" == - ]]; then text=$(cat)
    else [[ -f "$from" ]] || cli_usage_err "--from: no file $from"; text=$(< "$from"); fi
    [[ -n "${text//[[:space:]]/}" ]] || cli_usage_err "--from: no document"
  elif $replace && ! $dry; then
    cli_usage_err "--replace is --from's"
  fi
  _fmt_source "${CLI_OPT[source]:-}" "$ref"
  _fmt_require_v2
  _fmt_config
  _doc_schemas
  _fmt_in "$type" "$FMT_ATTACH_TYPES" || cli_usage_err "--attach: one of $FMT_ATTACH_TYPES"
  _fmt_load
  _fmt_find "$ref" && [[ "$FOUND" == item ]] || anfs_fail_next 1 "dsm list" "$ref: no such item"
  id="$REPLY"
  rel="${I_FILE[$id]%.md}.$type.md"
  file="$FMT_SRC/$rel"
  if [[ -n "$from" ]]; then _doc_from "$text" "$type" "" "$desc"; body="$REPLY"; desc="$DOC_FROM_DESC"; fi
  [[ ! -e "$file" ]] || $replace ||
    anfs_fail_next 73 "dsm document create --attach $type $id --replace --from <file>" "$(anfs_display "$file") exists: add to it, or write over it"
  if $dry; then
    local exists=false
    [[ ! -e "$file" ]] || exists=true
    _fmt_url doc "$rel"
    if anfs_json_on; then anfs_result id "$id" path "$file" kind "$type" exists? "$exists" url "$REPLY"; return 0; fi
    printf '%s\n' "$(anfs_display "$file")"
    if $exists; then anfs_info "would write over it (-n: nothing written)"; else anfs_info "would write it (-n: nothing written)"; fi
    return 0
  fi
  if [[ -z "$from" ]]; then
    _now; _rp_iso_now "$REPLY"
    body="---"$'\n'"type: document"$'\n'"kind: $type"$'\n'"created_at: \"$REPLY\""$'\n'
    if [[ -n "${desc//[[:space:]]/}" ]]; then q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; body+="description: \"$q\""$'\n'; fi
    _dsm_generated; [[ -z "$REPLY" ]] || body+="$REPLY"$'\n'
    local word="${type^}"
    body+="---"$'\n\n'"# $word: ${I_TITLE[$id]}"$'\n\n'"For [$id](${I_FILE[$id]##*/})."$'\n'
  fi
  anfs_write_atomic "$file" "$body" || anfs_fail 1 "cannot write $(anfs_display "$file")"
  if $commit; then _doc_commit "$rel" "$type: ${I_TITLE[$id]}" "$id"; sha="$REPLY"; fi
  _fmt_url doc "$rel"
  if anfs_json_on; then
    if $commit; then anfs_result id "$id" path "$file" kind "$type" url "$REPLY" commit "$sha"
    else anfs_result id "$id" path "$file" kind "$type" url "$REPLY"; fi
    return 0
  fi
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
  [[ -n "${desc//[[:space:]]/}" ]] || anfs_note "its description: one sentence, what it concluded (the ui lists it)"
  if $commit; then anfs_info "committed $sha"
  else anfs_next "git add -- $(anfs_display "$file") && git commit --only -m \"...\" -- <paths> (Dsm-Item: $id)"
  fi
}
