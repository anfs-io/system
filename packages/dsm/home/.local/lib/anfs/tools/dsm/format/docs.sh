#!/usr/bin/env bash
# format 2.1: a source's documents (FORMAT.md 2.9), beside its work. Sourced by dsm after
# format.sh, for docs, decisions, show <path>, new doc, new item --attach, lint (a 2.1 source) and
# migrate --to 2.1.
#
#   _doc_load             every document of the source, into D_* (below); after _fmt_load
#   _doc_relations        what is derived: superseded_by, justifies, linked_from, links_to,
#                         updated (git), the documents of each unit and item
#   _doc_decisions        every ADR and every unit's D<n>, into DEC_*
#   _doc_lint             the 2.1 rules, into LINT (a 2.1 source only: _fmt_lint calls it)
#
# A document is a .md file of the source that is not a unit's or an item's own file, with a type:
# its front matter's, else the one its place gives it (an attachment's part name, adr/, standards/,
# releases/, context/, notes/, guides/, ROADMAP*.md, DELIVERABLE.md, GLOSSARY.md). A file in an attachment's directory, or
# in the directory beside a document of the same name (notes/dev-speed/ beside notes/dev-speed.md),
# is part of that one, never a document of its own. Its path, relative to the source, is its id.

# shellcheck disable=SC2034 # the globals here are read by format.sh, migrate.sh and dsm
FMT_DOC_TYPES="adr standard guide glossary research review findings release context log transcript note roadmap deliverable"
# The types a person or an agent writes with dsm doc create, at their homes
FMT_DOC_NEW="adr standard guide glossary note"
# The snapshots: dated, read-only, no status (their item's state is their lifecycle)
FMT_DOC_SNAPSHOTS="research review findings"
FMT_DOC_DATED="adr research review findings release context"
FMT_ADR_STATUS="proposed accepted rejected deprecated superseded"
FMT_DOC_STATUS="draft stable deprecated"
FMT_DOC_FIELDS="type title description created_at status unit_id item_ids decision_ids superseded_ids superseded_by decision_makers generated verified tags refs"
# The types an item's attachment may be written as (dsm create --attach)
FMT_ATTACH_TYPES="research review findings"

# --- The format a source declares ------------------------------------------------------------

# The version the store declares (format: 2.1 in its .anfs/store.yml; a store not migrated yet,
# the old tool's line in its README, "<tool>-format: 2.1") into FMT_DECLARED ("" none: format 3);
# FMT_V21 true when it has documents (2.1 or later, or none declared)
_doc_declared() {
  local v=""
  FMT_DECLARED="" FMT_V21=false
  if [[ -f "$FMT_SRC/$DSM_STORE_FILE" ]]; then
    v=$(awk '/^format:[ \t]*["'"'"']?[0-9]/ { sub(/^format:[ \t]*["'"'"']?/, ""); sub(/["'"'"']?([ \t].*)?$/, ""); print; exit }' "$FMT_SRC/$DSM_STORE_FILE")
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

# The directories of the record kinds dsm keeps beyond the units and items (the kinds register's,
# records.sh's REC_DIR), once: _DOC_REC_DIRS[<dir>]
_doc_record_dirs() {
  [[ -z "${_DOC_REC_DIRS_DONE:-}" ]] || return 0
  _DOC_REC_DIRS_DONE=1
  declare -gA _DOC_REC_DIRS=()
  local t
  declare -F _rec_types >/dev/null || return 0
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    case "${REC_DIR[$t]}" in units|items|"") ;; *) _DOC_REC_DIRS[${REC_DIR[$t]}]="$t" ;; esac
  done
}

# The project's homes: _CFG_ADR_DIR (adr/ by default), _CFG_STD_DIR (standards/ by default)
_doc_homes() {
  DOC_ADR_DIR="${_CFG_ADR_DIR:-adr}" DOC_STD_DIR="${_CFG_STD_DIR:-standards}"
}

# What a path's place says of it: REPLY its type ("" none), DC_ATT the item or unit it is attached
# to, DC_ATTKIND item or unit ("" standalone); 1 when it is no document's
# place at all (a unit's or an item's own file, a file in an attachment's directory)
_doc_place() {
  local rel="$1" base stem dir part id
  REPLY="" DC_ATT="" DC_ATTKIND=""
  base="${rel##*/}" stem="${base%.md}"
  dir=""; [[ "$rel" != */* ]] || dir="${rel%/*}"
  case "$dir" in
    units|items)
      [[ "$stem" == *.* ]] || return 1
      part="${stem#*.}"
      if [[ "$dir" == items ]]; then
        if [[ "$stem" =~ ^($FMT_ID_PAT)[-.] ]]; then id="${BASH_REMATCH[1]}"; DC_ATT="$id" DC_ATTKIND=item; fi
      else
        DC_ATT="${stem%%.*}" DC_ATTKIND=unit
      fi
      _doc_part_type "$part"
      return 0 ;;
    units/*|items/*) return 1 ;;
  esac
  # a record of another kind dsm keeps (its files: rsm's reports): no document, a record
  _doc_record_dirs
  [[ -z "$dir" || -z "${_DOC_REC_DIRS[$dir]:-}" || "$stem" == *.* ]] || return 1
  # in a directory beside a document of the same name (an attachment directory of a standalone
  # document: notes/dev-speed/ beside notes/dev-speed.md)
  local d="$dir"
  while [[ -n "$d" ]]; do
    [[ ! -f "$FMT_SRC/$d.md" ]] || return 1
    [[ "$d" == */* ]] || break
    d="${d%/*}"
  done
  if [[ -z "$dir" ]]; then
    case "$base" in
      ROADMAP*.md) REPLY=roadmap ;;
      DELIVERABLE.md) REPLY=deliverable ;;
      GLOSSARY.md) REPLY=glossary ;;
    esac
    return 0
  fi
  case "${base,,}" in readme.md|index.md) return 0 ;; esac
  if [[ "$dir" == "$DOC_ADR_DIR" ]]; then REPLY=adr
  elif [[ "$dir" == "$DOC_STD_DIR" ]]; then REPLY=standard
  else
    local t
    for t in "${!CFG_HOME[@]}"; do [[ "$dir" != "${CFG_HOME[$t]}" ]] || { REPLY="$t"; return 0; }; done
    case "$dir" in
      releases) REPLY=release ;;
      context) REPLY=context ;;
      reviews) REPLY=review ;;
      notes) REPLY=note ;;
      guides) REPLY=guide ;;
    esac
  fi
  return 0
}

# --- Loading ----------------------------------------------------------------------------------

# Every document of the source (after _fmt_load and _fmt_config), into:
#   DOCS (paths relative to the source, sorted), D_TYPE[p] (its type), D_TYPED[p] (1: front
#   matter's), D_FM[p] (1: it has front matter), D_PLACE[p] (the type its place gives), D_DOC[p]
#   (its DOC_* index; "" none), D_TITLE D_DESC D_DATE D_STATUS D_UNIT (written, else its item's or
#   unit's) D_ATT D_ATTKIND (what it is attached to) D_ITEMS D_DECISIONS D_SUPERSEDES D_SUPBY
#   (written) D_MAKERS D_TAGS (space-separated) D_GEN (generated's actor) D_GENAT D_VERIFIED
#   (verified's last at) D_H1 (its first # heading)
#   DOC_UNTYPED: the .md files of the source that are no document (no type)
#   DOC_ALL: every .md file read (relative), for the links
_doc_load() {
  local f rel i v base
  local -a files=() cand=()
  DOCS=() DOC_UNTYPED=() DOC_ALL=()
  declare -gA D_TYPE=() D_TYPED=() D_FM=() D_PLACE=() D_DOC=() D_TITLE=() D_DESC=() D_DATE=() D_STATUS=()
  declare -gA D_UNIT=() D_ATT=() D_ATTKIND=() D_ITEMS=() D_DECISIONS=() D_SUPERSEDES=() D_SUPBY=() D_MAKERS=()
  declare -gA D_TAGS=() D_GEN=() D_GENAT=() D_VERIFIED=() D_H1=() D_HEAD=()
  declare -gA _DC_PLACE=() _DC_ATT=() _DC_ATTKIND=()
  _doc_homes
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
      find "$FMT_SRC" \( -name '.*' -o -name node_modules \) -prune -o -type f -name '*.md' -print0 2>/dev/null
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
    local type="" typed=""
    if [[ -n "$i" ]]; then _val "$i" type; type="$REPLY"; [[ -z "$type" ]] || typed=1; fi
    [[ -n "$type" ]] || type="${_DC_PLACE[$rel]}"
    if [[ -z "$type" ]]; then DOC_UNTYPED+=("$rel"); continue; fi
    DOCS+=("$rel")
    D_TYPE[$rel]="$type" D_TYPED[$rel]="$typed" D_DOC[$rel]="$i" D_PLACE[$rel]="${_DC_PLACE[$rel]}"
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
    while IFS=$'\t' read -r from to; do
      [[ -n "$to" && "$to" != "$from" && -f "$FMT_SRC/$to" && "$to" == *.md ]] || continue
      [[ -z "${seen[$from$US$to]:-}" ]] || continue
      seen[$from$US$to]=1
      LINKS_TO[$from]+="${LINKS_TO[$from]:+ }$to"
      LINKED_FROM[$to]+="${LINKED_FROM[$to]:+ }$from"
    done < <(cd "$FMT_SRC" && awk "$_DOC_AWK_LINKS" "${DOC_ALL[@]}")
  fi
  for p in "${DOCS[@]}"; do
    for a in ${D_SUPBY[$p]}; do _doc_add D_SUPBYD "$p" "$a"; done
    for a in ${D_SUPERSEDES[$p]}; do _doc_add D_SUPBYD "${a#./}" "$p"; done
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
  if [[ "$r" == *#* ]]; then REPLY="${r%%#*}#${r#*#}"; REPLY="${REPLY,,}"; REPLY="${r%%#*}#${REPLY#*#}"; else REPLY="$r"; fi
}

# The links of the files named (relative to the source; run in it): <from> TAB <to>, to made
# relative to the source. A Markdown link's relative target (an #anchor dropped), and a backticked
# path that starts items/ or units/ (from the source's root). Front matter and fenced code are not
# read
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
  while (match(t, /`(items|units)\/[A-Za-z0-9_.\/-]+(#[A-Za-z0-9_-]+)?`/)) {
    target = substr(t, RSTART + 1, RLENGTH - 2); t = substr(t, RSTART + RLENGTH)
    sub(/#.*$/, "", target)
    print FILENAME "\t" target
  }
}
'

# --- Decisions --------------------------------------------------------------------------------

# Every decision: each ADR (a document of type adr) and each unit's ### D<n>. heading (FORMAT.md
# 3), newest first (then by name), into DECS (refs) and per ref: DEC_KIND (adr, unit) DEC_DATE
# DEC_STATUS (an ADR's; a unit's: superseded when a later one supersedes it, else accepted)
# DEC_UNIT DEC_TITLE DEC_PATH (the file, relative) DEC_BY DEC_SUP DEC_SUPBY DEC_ID (ADR's file
# stem, or D<n>) DEC_LINE. A unit's ref is units/<unit>.md#d<n>
_doc_decisions() {
  local p rel n title date by sup ln u key
  local -a rows=() files=()
  DECS=()
  declare -gA DEC_KIND=() DEC_DATE=() DEC_STATUS=() DEC_UNIT=() DEC_TITLE=() DEC_PATH=() DEC_BY=() DEC_SUP=() DEC_SUPBY=() DEC_ID=() DEC_LINE=()
  for p in "${DOCS[@]}"; do
    [[ "${D_TYPE[$p]}" == adr ]] || continue
    DEC_KIND[$p]=adr DEC_DATE[$p]="${D_DATE[$p]:0:10}" DEC_STATUS[$p]="${D_STATUS[$p]}" DEC_UNIT[$p]="${D_UNIT[$p]}"
    DEC_TITLE[$p]="${D_TITLE[$p]}" DEC_PATH[$p]="$p" DEC_BY[$p]="${D_MAKERS[$p]}" DEC_SUP[$p]="${D_SUPERSEDES[$p]}"
    DEC_SUPBY[$p]="${D_SUPBYD[$p]:-}" DEC_LINE[$p]=1
    key="${p##*/}"; DEC_ID[$p]="${key%.md}"
    rows+=("${DEC_DATE[$p]:-0000-00-00}$US$p")
  done
  for u in "${UNITS[@]}"; do files+=("$FMT_SRC/${U_FILE[$u]}"); done
  if [[ ${#files[@]} -gt 0 ]]; then
    while IFS="$US" read -r rel ln n title date by sup; do
      rel="${rel#"$FMT_SRC"/}"
      u="${rel#units/}"; u="${u%.md}"
      key="$rel#d$n"
      DEC_KIND[$key]=unit DEC_DATE[$key]="$date" DEC_UNIT[$key]="$u" DEC_TITLE[$key]="$title" DEC_PATH[$key]="$rel"
      DEC_BY[$key]="$by" DEC_SUP[$key]="${sup:+$rel#d$sup}" DEC_SUPBY[$key]="" DEC_ID[$key]="D$n" DEC_LINE[$key]="$ln"
      DEC_STATUS[$key]=accepted
      rows+=("${date:-0000-00-00}$US$key")
    done < <(awk -v US="$US" "$_DOC_AWK_DECISIONS" "${files[@]}")
  fi
  # a unit's decision superseded by a later one
  for key in "${!DEC_KIND[@]}"; do
    [[ "${DEC_KIND[$key]}" == unit && -n "${DEC_SUP[$key]}" ]] || continue
    sup="${DEC_SUP[$key]}"
    [[ -n "${DEC_KIND[$sup]:-}" ]] || continue
    DEC_STATUS[$sup]=superseded
    DEC_SUPBY[$sup]+="${DEC_SUPBY[$sup]:+ }$key"
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  mapfile -t DECS < <(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t"$US" -k1,1r -k2,2V | awk -F"$US" '{ print $2 }')
}

# A unit's decisions: <file> US <line> US <n> US <title> US <date> US <by> US <supersedes m>, from
# "### D<n>. <title>" and the first line under it, "*Decided YYYY-MM-DD by <actor>[ with
# <actor>][; supersedes D<m>].*". Fenced code is not read
# shellcheck disable=SC2016
_DOC_AWK_DECISIONS='
function flush() {
  if (n == "") return
  print file US ln US n US title US date US by US sup
  n = ""
}
FNR == 1 { flush(); fence = 0; want = 0; indec = 0 }
/^[ \t]*(```|~~~)/ { fence = !fence; next }
fence { next }
{ sub(/\r$/, "") }
/^### D[0-9]+\. / {
  flush()
  n = $0; sub(/^### D/, "", n); title = n; sub(/\..*$/, "", n)
  sub(/^[0-9]+\.[ \t]+/, "", title); gsub(US, " ", title)
  file = FILENAME; ln = FNR; date = by = sup = ""; want = 1; next
}
want && /^[ \t]*$/ { next }
# a decision numbered in a list before format 2 (FORMAT.md 3: they stay as they are), under a
# "## Decisions" heading: "<n>. **<title>** ...", dated by a date in the heading
indec && !want && /^[0-9]+\. \*\*[^*]+\*\*/ {
  flush()
  n = $0; sub(/\..*$/, "", n)
  title = $0; sub(/^[0-9]+\. \*\*/, "", title); sub(/\*\*.*$/, "", title); sub(/[.:][ \t]*$/, "", title); gsub(US, " ", title)
  file = FILENAME; ln = FNR; date = decdate; by = sup = ""
  if (match($0, /supersedes (decision |D)?[0-9]+/)) { sup = substr($0, RSTART, RLENGTH); sub(/^[^0-9]*/, "", sup) }
  flush(); next
}
want {
  want = 0
  if ($0 ~ /Decided/) {
    if (match($0, /[0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]/)) date = substr($0, RSTART, RLENGTH)
    if (match($0, / by [^;.*]+/)) { by = substr($0, RSTART + 4, RLENGTH - 4); sub(/[ \t]+$/, "", by) }
    if (match($0, /supersedes D[0-9]+/)) sup = substr($0, RSTART + 12, RLENGTH - 12)
  }
  flush()
}
/^#{1,2} / { flush(); indec = ($0 ~ /^## Decisions/); decdate = ""
             if (indec && match($0, /[0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]/)) decdate = substr($0, RSTART, RLENGTH) }
END { flush() }
'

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

# How many documents there are into REPLY, records (logs, transcripts) left out
_doc_count() {
  local p n=0
  for p in "${DOCS[@]}"; do case "${D_TYPE[$p]}" in log|transcript) ;; *) n=$(( n + 1 )) ;; esac; done
  REPLY=$n
}

# Whether ADR <path> is frozen (accepted: its body is not edited, FORMAT.md 2.9.4)
_doc_frozen() { [[ "${D_TYPE[$1]}" == adr && "${D_STATUS[$1]}" == accepted ]]; }

# --- The 2.1 rules ----------------------------------------------------------------------------

# The project's types and status words: _CFG_TYPES (space-separated), CFG_STATUS[type]
# The status words of <type> into REPLY ("" none checked)
_doc_status_words() {
  local t="$1"
  REPLY=""
  if [[ -n "${CFG_STATUS[$t]:-}" ]]; then REPLY="${CFG_STATUS[$t]}"; return 0; fi
  case "$t" in
    adr) REPLY="$FMT_ADR_STATUS" ;;
    standard|guide|note|roadmap|deliverable) REPLY="$FMT_DOC_STATUS" ;;
  esac
}

# Whether <ref> (a path, with an #anchor maybe) names something of the source: a file; a unit's
# decision (units/<unit>.md#d<n>) that exists
_doc_ref_ok() {
  local r="${1#./}" path anchor
  path="${r%%#*}"
  [[ -f "$FMT_SRC/$path" ]] || return 1
  [[ "$r" == *#* ]] || return 0
  anchor="${r#*#}"
  if [[ "$path" == units/*.md && "${anchor,,}" =~ ^d([0-9]+)$ ]]; then
    grep -q "^### D${BASH_REMATCH[1]}\. " "$FMT_SRC/$path"
    return
  fi
  return 0
}

# FORMAT.md 2.9's rules over the documents, into LINT (after _doc_load, _doc_relations)
_doc_lint() {
  local p t i key a typed place known rel wt
  local -a keys=()
  known="$FMT_DOC_TYPES ${_CFG_TYPES:-}"
  local -A named_sup=()
  for p in "${DOCS[@]}"; do
    for a in ${D_SUPERSEDES[$p]}; do named_sup[${a#./}]=1; done
  done
  for p in "${DOCS[@]}"; do
    t="${D_TYPE[$p]}" typed="${D_TYPED[$p]}" place="${D_PLACE[$p]}" i="${D_DOC[$p]}"
    # a log or a transcript is a record: no front matter needed, and its own when it has some
    [[ "$t" != log && "$t" != transcript ]] || continue
    # [lint: doc-type]
    if [[ -n "$typed" ]]; then
      _fmt_in "$t" "$known" || _lint "$p" 1 doc-type warning "type: $t is none of the format's ($FMT_DOC_TYPES) nor the project's (docs.types)"
      if [[ "$place" == adr && "$t" != adr ]]; then _lint "$p" 1 doc-type error "type: $t in $DOC_ADR_DIR/: it holds ADRs only (type: adr)"
      elif [[ "$place" == standard && "$t" != standard ]]; then _lint "$p" 1 doc-type error "type: $t in $DOC_STD_DIR/: it holds standards only (type: standard)"
      elif [[ -n "${D_ATTKIND[$p]}" && -n "$place" && "$place" != "$t" ]]; then
        _lint "$p" 1 doc-type warning "type: $t, and its part name says $place"
      fi
      [[ "$t" != adr || "$place" == adr ]] || _lint "$p" 1 doc-type error "type: adr outside $DOC_ADR_DIR/: an ADR lives there"
      [[ "$t" != standard || "$place" == standard ]] || _lint "$p" 1 doc-type error "type: standard outside $DOC_STD_DIR/: a standard lives there"
      # a store's glossary is one, its builders': GLOSSARY.md at its root (FORMAT.md 2.13)
      [[ "$t" != glossary || "$p" == GLOSSARY.md ]] || _lint "$p" 1 doc-type error "type: glossary: a store's glossary is GLOSSARY.md at its root, one a store"
      [[ "$p" != GLOSSARY.md || "$t" == glossary ]] || _lint "$p" 1 doc-type error "type: $t: GLOSSARY.md is the store's glossary (type: glossary)"
    fi
    # [lint: untyped]
    if [[ -z "${D_FM[$p]}" && -z "${D_ATTKIND[$p]}" ]]; then
      case "$place" in
        note|adr|standard|guide|release|context)
          _lint "$p" 1 untyped warning "no front matter: a document in ${p%/*}/ opens with its type (FORMAT.md 2.9.2)" ;;
      esac
    fi
    # [lint: doc-required]
    if _fmt_in "$t" "$FMT_DOC_DATED" && [[ -z "${D_DATE[$p]}" ]] && { [[ -n "${D_FM[$p]}" ]] || [[ -z "${D_ATTKIND[$p]}" ]]; }; then
      if [[ "$t" == adr ]]; then _lint "$p" 1 doc-required warning "no created_at: an adr says when it was decided"
      else _lint "$p" 1 doc-required warning "no created_at: a $t says when it was written"
      fi
    fi
    # its title as written (_doc_title_written's, in no subshell: one a document is seconds over
    # thousands): none, or newlines only (what $(...) made empty)
    wt=""; if [[ -n "$i" ]]; then _val "$i" title; wt="$REPLY"; fi
    if [[ -z "${D_ATTKIND[$p]}" && -z "${wt//$'\n'/}" && -z "${D_H1[$p]}" ]]; then
      _lint "$p" 1 doc-required warning "no title and no # heading"
    fi
    [[ -n "$i" ]] || continue
    # [lint: enum] status by type
    _doc_status_words "$t"
    if [[ -n "${D_STATUS[$p]}" ]]; then
      if _fmt_in "$t" "$FMT_DOC_SNAPSHOTS" && [[ -z "${CFG_STATUS[$t]:-}" ]]; then
        _lint "$p" 1 enum warning "status: a $t has none (its item's state is its lifecycle)"
      elif [[ -n "$REPLY" ]] && ! _fmt_in "${D_STATUS[$p]}" "$REPLY"; then
        _lint "$p" 1 enum error "status: ${D_STATUS[$p]} is not one of $REPLY"
      fi
    fi
    # [lint: ref]
    [[ -z "${DOC_VAL["$i$US"unit_id]:-}" || -n "${U_FILE[${D_UNIT[$p]}]:-}" ]] || _lint "$p" 1 ref error "unit_id: ${D_UNIT[$p]} is no unit (units/${D_UNIT[$p]}.md)"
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
    # [lint: field]; a release's or a context's fields beyond 2.9.2's are the tool's that wrote it
    # (vrm's, cxm's: FORMAT.md 2.9.2)
    IFS="$US" read -ra keys <<< "${DOC_KEYS[$i]:-}" || true
    [[ "$t" != release && "$t" != context ]] || keys=()
    for key in "${keys[@]}"; do
      [[ "$key" != x-* ]] || continue
      _fmt_in "$key" "$FMT_DOC_FIELDS" || _lint "$p" 1 field warning "unknown field: $key"
    done
  done
  # [lint: untyped], a file in a home with no type at all
  for p in "${DOC_UNTYPED[@]}"; do
    rel="${p%/*}"
    [[ "$p" == */* ]] || continue
    case "$rel" in notes|guides|releases|context|"$DOC_ADR_DIR"|"$DOC_STD_DIR")
      case "${p##*/}" in README.md|readme.md|index.md) continue ;; esac
      _lint "$p" 1 untyped warning "no type: a document here opens with front matter and its type" ;;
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
  _doc_load
  _doc_relations "${1:-}"
  _DOC_READY=1
}

# dsm doc list [dir]: the documents, DOCUMENT TYPE DATE STATUS UNIT TITLE; --json every key. Logs and
# transcripts (records, by the hundred) only when --type names them, or with --all. --front-matter:
# each one's front matter whole in fields (a tool's own keys, nested: vrm's releases), one yq for all
_fmt_cmd_doc() {
  local p rows=() all="${CLI_OPT[all]:-false}" want="${CLI_FILTER[type]:-}" fm=""
  local -a ps=()
  _fmt_source "${1:-}"
  _fmt_require_v2
  _fmt_load
  _doc_ready
  [[ "${CLI_OPT[front-matter]:-false}" != true ]] || fm=true
  for p in "${DOCS[@]}"; do
    case "${D_TYPE[$p]}" in
      log|transcript) [[ "$all" == true || "$want" == *"${D_TYPE[$p]}"* ]] || continue ;;
    esac
    ps+=("$p")
  done
  declare -gA DOC_FM=()
  [[ -z "$fm" || ${#ps[@]} -eq 0 ]] || _doc_front_matters "${ps[@]}"
  for p in "${ps[@]}"; do rows+=("$(_doc_row "$p")"); done
  if [[ ${#rows[@]} -gt 0 ]]; then printf '%s\n' "${rows[@]}" | anfs_table; else anfs_table < /dev/null; fi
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
    [[ "${DEC_KIND[$k]}" == adr ]] || continue
    just="${JUSTIFIES[$k]:-}"
    rows+=("$(anfs_row "${DEC_ID[$k]}" "${DEC_DATE[$k]}" "${DEC_STATUS[$k]}" "${DEC_UNIT[$k]}" "${DEC_TITLE[$k]}" \
      "$k" "${DEC_KIND[$k]}" "${DEC_PATH[$k]}" "${DEC_LINE[$k]}" "${DEC_BY[$k]}" "${DEC_SUP[$k]}" "${DEC_SUPBY[$k]}" "$just")")
  done
  if [[ ${#rows[@]} -gt 0 ]]; then printf '%s\n' "${rows[@]}" | anfs_table; else anfs_table < /dev/null; fi
}

# The documents of a unit or an item, as show's documents entries (path, type, date, status, title,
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
  for p in "${ps[@]}"; do
    case "${D_TYPE[$p]}" in log|transcript) continue ;; esac
    if [[ "${D_ATT[$p]}" == "$id" ]]; then rel=attached
    elif [[ " ${D_ITEMS[$p]} " == *" $id "* ]]; then rel=names
    elif [[ "$kind" == unit && "${D_ATTKIND[$p]}" == item ]]; then rel=item
    elif [[ "${D_UNIT[$p]}" == "$id" ]]; then rel=unit
    else rel=item
    fi
    anfs_entry --text "${D_TYPE[$p]}: ${D_TITLE[$p]}" documents "$p" "${D_DATE[$p]:-${D_UPDATED[$p]:-}}" \
      "type=${D_TYPE[$p]}" "created_at=${D_DATE[$p]}" "status=${D_STATUS[$p]}" "title=${D_TITLE[$p]}" \
      "description=${D_DESC[$p]}" "relation=$rel" "attached_to=${D_ATT[$p]}"
  done
}

# dsm show <path>: one document, its fields and both directions of every relation
_doc_show() {
  local p="$1" url="${2:-}" i a
  local -a items=()
  anfs_field id "$p"
  anfs_field kind document
  anfs_field path "$FMT_SRC/$p"
  anfs_field url "$url"
  anfs_field type "${D_TYPE[$p]}" "$([[ -n "${D_TYPED[$p]}" ]] || echo "by its place")"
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
  [[ "$ref" == */* || "$ref" == *.md ]] || return 1
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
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

# --- dsm attachment show ---------------------------------------------------------------------

# The media types an attachment's file is read as, by its extension (anfs-7hf2x): the images a
# document links
declare -gA DOC_MEDIA=([png]=image/png [jpg]=image/jpeg [jpeg]=image/jpeg [gif]=image/gif
  [webp]=image/webp [svg]=image/svg+xml)

# Whether <rel> (a path relative to the store, no .. or dot segment in it) is a file of a record's
# or a document's (FORMAT.md 1, 2.9): in items/ or units/, named for its record (an item's
# <id>-..., a unit's <unit>....); elsewhere in the directory beside a document of the same name,
# at any depth (notes/x/a.png beside notes/x.md)
_doc_attachment_place() {
  local rel="$1" d
  case "$rel" in
    items/*) [[ "${rel#items/}" =~ ^($FMT_ID_PAT)[-.] ]]; return ;;
    units/*) [[ "${rel#units/}" == [!.]*.* ]]; return ;;
  esac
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

# --- dsm doc create, doc create --attach -----------------------------------------------------

# The next ADR's file name for <slug> into REPLY: the project's pattern's numbering (docs.adr's
# pattern: 0008-<slug>.md), else <prefix>-NNN-<slug>.md, one past the highest there
_doc_adr_name() {
  local slug="$1" dir="$2" f base n max=0 width=3 pre=""
  _fmt_prefix
  if [[ -n "${_CFG_ADR_PATTERN:-}" && "$_CFG_ADR_PATTERN" =~ ^((\[0-9\])+) ]]; then
    width=$(( ${#BASH_REMATCH[1]} / 5 ))
  else
    pre="$FMT_PREFIX-"
  fi
  shopt -s nullglob
  for f in "$FMT_SRC/$dir"/*.md; do
    base="${f##*/}"
    if [[ -n "$pre" ]]; then [[ "$base" =~ ^$pre([0-9]+)- ]] || continue
    else [[ "$base" =~ ^([0-9]+)[-_] ]] || continue
    fi
    n=$(( 10#${BASH_REMATCH[1]} ))
    (( n <= max )) || max=$n
  done
  shopt -u nullglob
  printf -v REPLY '%s%0*d-%s.md' "$pre" "$width" $(( max + 1 )) "$slug"
}

# dsm doc create --type adr|standard|guide|glossary|note <title...>: the document at its type's home,
# its front matter written (an ADR: the next number, status proposed, and MADR's sections; the
# glossary: GLOSSARY.md at the root, its shape's first lines, FORMAT.md 2.13). -n: where it would
# be written, and whether a document is there (a tool's document: its path before it is written), the
# checks the write makes made (an existing one without --replace: 73), nothing written
_fmt_cmd_new_doc() {
  local title="$*" type="${CLI_OPT[type]:-}" unit="${CLI_OPT[unit]:-}" ids="${CLI_OPT[items]:-}"
  local desc="${CLI_OPT[description]:-}" dir file today body q a name from="${CLI_OPT[from]:-}" text="" commit=false
  local dry=false
  [[ -n "$type" ]] || cli_usage_err "--type: one of $FMT_DOC_NEW"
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
  _doc_homes
  if [[ -n "$from" ]] || $dry; then
    _fmt_in "$type" "$FMT_DOC_NEW $FMT_DOC_TOOLS ${_CFG_TYPES:-}" || cli_usage_err "--type: one of $FMT_DOC_NEW $FMT_DOC_TOOLS${_CFG_TYPES:+ (or of the project: $_CFG_TYPES)}"
  else
    _fmt_in "$type" "$FMT_DOC_NEW ${_CFG_TYPES:-}" || cli_usage_err "--type: one of $FMT_DOC_NEW${_CFG_TYPES:+ (or of the project: $_CFG_TYPES)} ($FMT_DOC_TOOLS: --from)"
  fi
  [[ -z "$unit" || -n "${U_FILE[$unit]:-}" ]] || anfs_fail_next 1 "dsm unit list" "$unit: no such unit"
  ids="${ids//,/ }"
  for a in $ids; do [[ -n "${I_FILE[$a]:-}" || -n "${ALIAS[$a]:-}" ]] || anfs_fail_next 1 "dsm list" "--items $a: no such item"; done
  case "$type" in
    adr) dir="$DOC_ADR_DIR" ;;
    standard) dir="$DOC_STD_DIR" ;;
    guide) dir=guides ;;
    glossary) dir=. ;;
    note) dir=notes ;;
    release) dir=releases ;;
    context) dir=context ;;
    *) dir="${CFG_HOME[$type]:-notes}" ;;
  esac
  _now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  if [[ -n "$from" ]]; then
    _doc_from "$text" "$type" "$title"; body="$REPLY"
    [[ -n "$title" ]] || title="$DOC_FROM_TITLE"
  fi
  if [[ -n "${CLI_OPT[name]:-}" ]]; then
    name="${CLI_OPT[name]}"
    [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*\.md$ ]] || cli_usage_err "--name $name: a file name, <name>.md (letters, digits, . _ -)"
    [[ "$type" != glossary || "$name" == GLOSSARY.md ]] || cli_usage_err "--name: the glossary is GLOSSARY.md"
  else
    _fmt_slug "$title"
    if [[ "$type" == adr ]]; then _doc_adr_name "$REPLY" "$dir"; name="$REPLY"
    elif [[ "$type" == glossary ]]; then name=GLOSSARY.md
    else name="$REPLY.md"; fi
  fi
  file="$FMT_SRC/$dir/$name"
  [[ "$dir" != . ]] || file="$FMT_SRC/$name"
  [[ ! -e "$file" || "${CLI_OPT[replace]:-false}" == true ]] || anfs_fail_next 73 "dsm doc create --replace" "$(anfs_display "$file") exists"
  if $dry; then
    local exists=false at="$dir/$name"
    [[ ! -e "$file" ]] || exists=true
    [[ "$dir" != . ]] || at="$name"
    _fmt_url doc "$at"
    if anfs_json_on; then anfs_result path "$file" type "$type" exists? "$exists" url "$REPLY"; return 0; fi
    printf '%s\n' "$(anfs_display "$file")"
    if $exists; then anfs_info "would write over it (-n: nothing written)"; else anfs_info "would write it (-n: nothing written)"; fi
    return 0
  fi
  if [[ -z "$from" ]]; then
    q="${title//\\/\\\\}"; q="${q//\"/\\\"}"
    body="---"$'\n'"type: $type"$'\n'"title: \"$q\""$'\n'
    if [[ -n "$desc" ]]; then q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; body+="description: \"$q\""$'\n'; fi
    case "$type" in
      adr) _now; _rp_iso_now "$REPLY"; body+="created_at: \"$REPLY\""$'\n'"status: proposed"$'\n' ;;
      standard|guide) body+="status: draft"$'\n' ;;
    esac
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
    if $commit; then anfs_result path "$file" type "$type" url "$REPLY" commit "$sha"; else anfs_result path "$file" type "$type" url "$REPLY"; fi
    return 0
  fi
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
  if $commit; then anfs_info "committed $sha"
  else anfs_next "git add -- $(anfs_display "$file") && git commit --only -m \"...\" -- <paths>"
  fi
}

# The types a tool writes whole (dsm doc create --from): vrm's release, cxm's context (a tool's
# record kind, as rsm's reports, is dsm record create's)
FMT_DOC_TOOLS="release context"

# A document given whole (new doc --from), checked, into REPLY: <text> <type> [<title>
# [<description>]]. Its front matter must be YAML, a map; its type: is <type> (written first when
# missing); a dated type's date: is today when missing; <description> its description: when it has
# none (one there and one given: 64); one of the types a person writes (FMT_DOC_NEW) holds only the
# format's fields (FMT_DOC_FIELDS), a tool's its own too (FORMAT.md 2.9.2). No front matter: one is
# made (type, title, description, date, generated). The title: <title>, else its title:, else its
# first # heading, into DOC_FROM_TITLE; its description into DOC_FROM_DESC
_doc_from() {
  local text="$1" type="$2" title="$3" desc="${4:-}" fm="" rest json t k bad="" q
  DOC_FROM_TITLE="" DOC_FROM_DESC=""
  [[ -n "${desc//[[:space:]]/}" ]] || desc=""
  if [[ "$text" == "---"$'\n'* ]]; then
    rest="${text#---$'\n'}"
    [[ "$rest" == *$'\n'"---"$'\n'* || "$rest" == *$'\n'"---" ]] || anfs_fail 65 "--from: its front matter does not close (---)"
    fm="${rest%%$'\n'---*}"
    rest="${rest#"$fm"$'\n'---}"
    json=$(yq -p yaml -o json -I=0 '.' <<< "$fm" 2>/dev/null) || anfs_fail 65 "--from: its front matter is not YAML"
    [[ "$(jq -r 'type' <<< "$json")" == object ]] || anfs_fail 65 "--from: its front matter is not a map of fields"
    t=$(jq -r '.type // ""' <<< "$json")
    [[ -z "$t" || "$t" == "$type" ]] || cli_usage_err "--from: its type: is $t, not --type's $type"
    if _fmt_in "$type" "$FMT_DOC_NEW"; then
      for k in $(jq -r 'keys[]' <<< "$json"); do _fmt_in "$k" "$FMT_DOC_FIELDS" || bad+="${bad:+, }$k"; done
      [[ -z "$bad" ]] || anfs_fail 65 "--from: $bad: no field of a $type (FORMAT.md 2.9.2: $FMT_DOC_FIELDS)"
    fi
    DOC_FROM_TITLE=$(jq -r '.title // "" | tostring' <<< "$json")
    DOC_FROM_DESC=$(jq -r '.description // "" | tostring' <<< "$json")
    [[ -z "$desc" || -z "$DOC_FROM_DESC" ]] || cli_usage_err "--from: its front matter has a description: give none"
    [[ -n "$t" ]] || fm="type: $type"$'\n'"$fm"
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
    fm="type: $type"$'\n'"title: \"$q\""
    if [[ -n "$desc" ]]; then
      q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; fm+=$'\n'"description: \"$q\""; DOC_FROM_DESC="$desc"
    fi
    if _fmt_in "$type" "$FMT_DOC_DATED"; then _now; _rp_iso_now "$REPLY"; fm+=$'\n'"created_at: \"$REPLY\""; fi
    _dsm_generated; [[ -z "$REPLY" ]] || fm+=$'\n'"$REPLY"
  fi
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

# dsm doc create --attach research|review|findings <id> [description...]: a typed attachment of
# an item, items/<id>-<slug>.<type>.md, its front matter written (type, date, the description: what
# it concluded). --from: the document whole, its front matter merged or made (_doc_from: type,
# date, the description given); --replace writes over one there (--from's); -n: where it would
# write, the checks made, nothing written; --commit: committed, Dsm-Item: <id>. Its type is
# --attach's and its place and unit its record's: --type, --name, --unit and --items are refused
_fmt_cmd_new_attach() {
  local type="${CLI_OPT[attach]}" ref="${1:-}" id rel file today body q desc o
  local from="${CLI_OPT[from]:-}" text="" dry=false commit=false replace=false sha=""
  shift || true
  desc="$*"
  for o in type name unit items; do
    [[ -z "${CLI_OPT[$o]:-}" ]] || cli_usage_err "--$o is not --attach's: its type is --attach's, its place and unit its record's"
  done
  if [[ -n "${CLI_OPT[description]:-}" ]]; then
    [[ -z "${desc//[[:space:]]/}" ]] || cli_usage_err "--attach: a description or --description, not both"
    desc="${CLI_OPT[description]}"
  fi
  [[ "${CLI_OPT[dry-run]:-false}" != true ]] || dry=true
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  [[ "${CLI_OPT[replace]:-false}" != true ]] || replace=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}" ]] || cli_usage_err "-m and --trailer are --commit's"
  _fmt_in "$type" "$FMT_ATTACH_TYPES" || cli_usage_err "--attach: one of $FMT_ATTACH_TYPES"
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
  _fmt_load
  _fmt_find "$ref" && [[ "$FOUND" == item ]] || anfs_fail_next 1 "dsm list" "$ref: no such item"
  id="$REPLY"
  rel="${I_FILE[$id]%.md}.$type.md"
  file="$FMT_SRC/$rel"
  if [[ -n "$from" ]]; then _doc_from "$text" "$type" "" "$desc"; body="$REPLY"; desc="$DOC_FROM_DESC"; fi
  [[ ! -e "$file" ]] || $replace ||
    anfs_fail_next 73 "dsm doc create --attach $type $id --replace --from <file>" "$(anfs_display "$file") exists: add to it, or write over it"
  if $dry; then
    local exists=false
    [[ ! -e "$file" ]] || exists=true
    _fmt_url doc "$rel"
    if anfs_json_on; then anfs_result id "$id" path "$file" type "$type" exists? "$exists" url "$REPLY"; return 0; fi
    printf '%s\n' "$(anfs_display "$file")"
    if $exists; then anfs_info "would write over it (-n: nothing written)"; else anfs_info "would write it (-n: nothing written)"; fi
    return 0
  fi
  if [[ -z "$from" ]]; then
    _now; _rp_iso_now "$REPLY"
    body="---"$'\n'"type: $type"$'\n'"created_at: \"$REPLY\""$'\n'
    if [[ -n "${desc//[[:space:]]/}" ]]; then q="${desc//\\/\\\\}"; q="${q//\"/\\\"}"; body+="description: \"$q\""$'\n'; fi
    _dsm_generated; [[ -z "$REPLY" ]] || body+="$REPLY"$'\n'
    local word="${type^}"
    body+="---"$'\n\n'"# $word: ${I_TITLE[$id]}"$'\n\n'"For [$id](${I_FILE[$id]#items/})."$'\n'
  fi
  anfs_write_atomic "$file" "$body" || anfs_fail 1 "cannot write $(anfs_display "$file")"
  if $commit; then _doc_commit "$rel" "$type: ${I_TITLE[$id]}" "$id"; sha="$REPLY"; fi
  _fmt_url doc "$rel"
  if anfs_json_on; then
    if $commit; then anfs_result id "$id" path "$file" type "$type" url "$REPLY" commit "$sha"
    else anfs_result id "$id" path "$file" type "$type" url "$REPLY"; fi
    return 0
  fi
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
  [[ -n "${desc//[[:space:]]/}" ]] || anfs_note "its description: one sentence, what it concluded (the ui lists it)"
  if $commit; then anfs_info "committed $sha"
  else anfs_next "git add -- $(anfs_display "$file") && git commit --only -m \"...\" -- <paths> (Dsm-Item: $id)"
  fi
}
