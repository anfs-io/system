#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's part capability (beret, 1z8u88k7lm): the parts of a record of a kind whose schema names
# part (capabilities.part: of <kind>): a unit's feature catalog (its rows, each <unit>#<slug>) and
# its decisions (### D<n>.), read from the record's text; a row made an item.

# The catalogs' rows (see _itm_rows_load), one record per row: file US line US heading US P US
# feature US what US item cell US area cell US 1 (from an Area cell) US slug US ref US the Item
# column's place (1 the first cell; 0 none). In units/<unit>.md only the ## Features section is read (its ### headings name the
# areas); a .features.md file is read whole (its ## and ### headings). Front matter and fenced code
# are not read; \| in a cell is a |. The slug: the Slug cell, else the feature's name, lowercase
# words of a-z and 0-9 joined by -, at most 40 characters (an item's file name's rule)
# shellcheck disable=SC2016
_ITM_AWK_CATALOG='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function cells(line, arr,   n, i, t) {
  gsub(/\\\|/, "\001", line)
  sub(/^[ \t]*\|/, "", line); sub(/\|[ \t]*$/, "", line)
  n = split(line, arr, "|")
  for (i = 1; i <= n; i++) { t = trim(arr[i]); gsub(/\001/, "|", t); gsub(US, " ", t); arr[i] = t }
  return n
}
function slugify(s,   t) {
  t = tolower(s); gsub(/`[^`]*`/, "", t); gsub(/\[[^]]*\]\([^)]*\)/, "", t)
  gsub(/[^a-z0-9]+/, "-", t); sub(/^-+/, "", t); sub(/-+$/, "", t)
  if (length(t) > 40) { t = substr(t, 1, 41); sub(/-[^-]*$/, "", t) }
  sub(/-+$/, "", t)
  return t == "" ? "row" : t
}
function reset() { cp = cf = cw = ci = ca = cs = cr = 0; intable = 0; pend = 0 }
FNR == 1 { whole = (FILENAME ~ /\.features\.md$/); on = whole; head = ""; fence = 0; reset()
           fm = ($0 ~ /^---[ \t]*$/); if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
{ sub(/\r$/, "") }
/^[ \t]*(```|~~~)/ { fence = !fence; reset(); next }
fence { next }
/^#+[ \t]/ {
  reset()
  if (!whole && $0 ~ /^## /) { on = ($0 ~ /^## Features[ \t]*$/); head = ""; next }
  if (on && $0 ~ /^##+[ \t]/) { head = $0; sub(/^#+[ \t]+/, "", head); sub(/[ \t]+#*$/, "", head); if (head == "Features") head = "" }
  next
}
!on { next }
/^[ \t]*\|/ {
  if (intable) {
    n = cells($0, c)
    if (cp && cf && c[cf] != "") {
      slug = (cs && c[cs] != "") ? c[cs] : slugify(c[cf])
      print FILENAME US FNR US head US c[cp] US c[cf] US (cw ? c[cw] : "") US (ci ? c[ci] : "") US (ca ? c[ca] : "") US \
        (ca && c[ca] != "" ? 1 : "") US slug US (cr ? c[cr] : "") US ci
    }
    next
  }
  if (pend && $0 ~ /^[ \t]*\|[ \t:|-]+$/) { intable = 1; pend = 0; next }
  n = cells($0, c)
  cp = cf = cw = ci = ca = cs = cr = 0
  for (i = 1; i <= n; i++) {
    h = tolower(c[i])
    if (h == "p" || h == "priority") cp = i
    else if (h == "feature") cf = i
    else if (h == "what") cw = i
    else if (h == "item") ci = i
    else if (h == "area") ca = i
    else if (h == "slug") cs = i
    else if (h == "ref" || h == "refs" || h == "provenance") cr = i
  }
  pend = 1
  next
}
{ if (intable || pend) reset() }
'

# Every unit's feature catalog, read once: the ## Features section of units/<unit>.md, else the
# whole of units/<unit>.features.md. Its rows are the rows of each Markdown table there whose
# header has a P (or Priority) column and a Feature column; other tables, and other columns (Where,
# a survey's), are the document's own. Row order is the build order. Into:
#   ROWS (indexes, in order: unit by unit, row by row), IROW_OF[<unit>#<slug>]=index
#   R_UNIT R_N (its place in the unit's order, from 1) R_FILE (relative) R_LINE R_P (the P cell as
#   written) R_PRIO (0-4; "" none) R_DONE R_DEFER (1 or "") R_FEATURE R_WHAT R_ITEM (the item id
#   its Item cell names; "" none) R_ITEMCOL (the Item column's place, from 1; 0 none) R_AREA (its Area
#   cell, else the heading above its table) R_AREACOL (1: from an Area cell) R_AREATAG (the area
#   as a tag: area/<its words, lowercase, joined by ->; "" none) R_REF R_SLUG
#   (<unit>#<slug>: its Slug cell, else the feature's name as a slug)
#   UT_CATALOG[unit] (the file read; "" none), IM_CAT_BOTH (units with both: the section is read)
_itm_rows_load() {
  local u f file ln head p feat what icell area acol slug ref hasi idx n
  [[ -z "${IM_ROWS_DONE:-}" ]] || return 0
  IM_ROWS_DONE=1
  _itm_id_grammar
  ROWS=() IM_CAT_BOTH=()
  declare -gA IROW_OF=() UT_CATALOG=() R_UNIT=() R_N=() R_FILE=() R_LINE=() R_P=() R_PRIO=() R_DONE=() R_DEFER=()
  declare -gA R_FEATURE=() R_WHAT=() R_ITEM=() R_ITEMCOL=() R_AREA=() R_AREACOL=() R_AREATAG=() R_REF=() R_SLUG=()
  local -a files=()
  local -A unit_of=() has_section=() sect=()
  # the units' files with a ## Features section, from one grep
  for u in "${UT_IDS[@]}"; do files+=("$IM_TREE/${UT_FILE[$u]}"); done
  if [[ ${#files[@]} -gt 0 ]]; then
    while IFS= read -r f; do [[ -z "$f" ]] || sect[$f]=1; done < <(grep -l '^## Features[[:space:]]*$' "${files[@]}" 2>/dev/null)
  fi
  files=()
  for u in "${UT_IDS[@]}"; do
    f="$IM_TREE/${UT_FILE[$u]}"
    if [[ -n "${sect[$f]:-}" ]]; then
      has_section[$u]=1 UT_CATALOG[$u]="${UT_FILE[$u]}"
      [[ ! -f "$IM_TREE/${UT_FILE[$u]%.md}.features.md" ]] || IM_CAT_BOTH+=("$u")
    elif [[ -f "$IM_TREE/${UT_FILE[$u]%.md}.features.md" ]]; then
      UT_CATALOG[$u]="${UT_FILE[$u]%.md}.features.md"
    else
      continue
    fi
    files+=("$IM_TREE/${UT_CATALOG[$u]}") unit_of["$IM_TREE/${UT_CATALOG[$u]}"]="$u"
  done
  [[ ${#files[@]} -gt 0 ]] || return 0
  idx=0
  local -A count=()
  while IFS="$US" read -r file ln head p feat what icell area acol slug ref hasi; do
    u="${unit_of[$file]:-}"
    [[ -n "$u" ]] || continue
    n=$(( ${count[$u]:-0} + 1 )); count[$u]=$n
    idx=$(( idx + 1 ))
    ROWS+=("$idx")
    R_UNIT[$idx]="$u" R_N[$idx]="$n" R_FILE[$idx]="${file#"$IM_TREE"/}" R_LINE[$idx]="$ln" R_P[$idx]="$p"
    R_FEATURE[$idx]="$feat" R_WHAT[$idx]="$what" R_ITEMCOL[$idx]="$hasi" R_REF[$idx]="$ref"
    area="${area#area/}"
    if [[ -n "$area" ]]; then R_AREA[$idx]="$area" R_AREACOL[$idx]="$acol"; else R_AREA[$idx]="$head" R_AREACOL[$idx]=""; fi
    _itm_area_tag "${R_AREA[$idx]}"; R_AREATAG[$idx]="$REPLY"
    R_PRIO[$idx]="" R_DONE[$idx]="" R_DEFER[$idx]="" R_ITEM[$idx]=""
    [[ ! "$p" =~ (^|[^A-Za-z0-9])[Pp]?([0-4])([^0-9]|$) ]] || R_PRIO[$idx]="${BASH_REMATCH[2]}"
    [[ "$p" != *✓* && "$p" != *✔* ]] || R_DONE[$idx]=1
    [[ "${p,,}" != *deferred* ]] || R_DEFER[$idx]=1
    [[ ! "$icell" =~ ($IM_ID_PAT) ]] || R_ITEM[$idx]="${BASH_REMATCH[1]}"
    R_SLUG[$idx]="$u#$slug"
    [[ -n "${IROW_OF[$u#$slug]:-}" ]] || IROW_OF[$u#$slug]="$idx"
  done < <(awk -v US="$US" "$_ITM_AWK_CATALOG" "${files[@]}")
}

# <area> as its tag into REPLY: area/ and its words, lowercase a-z and 0-9 joined by - ("" none)
_itm_area_tag() {
  local a="${1,,}"
  a="${a//[^a-z0-9]/-}"
  while [[ "$a" == *--* ]]; do a="${a//--/-}"; done
  a="${a#-}" a="${a%-}"
  REPLY="${a:+area/$a}"
}

# A row's state word into REPLY: its item's state when it names one, else done (✓), deferred, or
# "" (a row not scheduled)
_itm_row_state() {
  local r="$1"
  if [[ -n "${R_ITEM[$r]}" && -n "${IT_FILE[${R_ITEM[$r]}]:-}" ]]; then REPLY="${IT_STATE[${R_ITEM[$r]}]}"
  elif [[ -n "${R_DONE[$r]}" ]]; then REPLY=done
  elif [[ -n "${R_DEFER[$r]}" ]]; then REPLY=deferred
  else REPLY=""
  fi
}

# A row's progress into REPLY: its item's (FORMAT.md 7), else its own slug's (commits whose
# Dsm-Item: is <unit>#<slug>), "-" none
_itm_row_progress() {
  local r="$1"
  if [[ -n "${R_ITEM[$r]}" ]]; then _itm_progress_of "${R_ITEM[$r]}"; else _itm_progress_of "${R_SLUG[$r]}"; fi
}

# A unit's decisions: <file> US <line> US <n> US <title> US <date> US <by> US <supersedes m> US
# <id>, from "### D<n>. <title>", its id's line under it when it has one ("<!-- id: <id> -->",
# the store engine's: a part's id, D<n> its label in its unit; thistle, anfs-mdzl4) and the first
# line under them, "*Decided YYYY-MM-DD by <actor>[ with <actor>][; supersedes D<m>].*". Fenced
# code is not read
# shellcheck disable=SC2016
_ITM_AWK_DECISIONS='
function flush() {
  if (n == "") return
  print file US ln US n US title US date US by US sup US pid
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
  file = FILENAME; ln = FNR; date = by = sup = pid = ""; want = 1; next
}
want && /^[ \t]*$/ { next }
want && /^<!-- id: [0-9a-z-]+ -->[ \t]*$/ { pid = $3; next }
# a decision numbered in a list before format 2 (FORMAT.md 3: they stay as they are), under a
# "## Decisions" heading: "<n>. **<title>** ...", dated by a date in the heading
indec && !want && /^[0-9]+\. \*\*[^*]+\*\*/ {
  flush()
  n = $0; sub(/\..*$/, "", n)
  title = $0; sub(/^[0-9]+\. \*\*/, "", title); sub(/\*\*.*$/, "", title); sub(/[.:][ \t]*$/, "", title); gsub(US, " ", title)
  file = FILENAME; ln = FNR; date = decdate; by = sup = pid = ""
  if (match($0, /<!-- id: [0-9a-z-]+ -->/)) { pid = substr($0, RSTART + 9, RLENGTH - 13) }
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

# Every unit's decision (### D<n>. under ## Decisions, FORMAT.md 3), newest first (then by name),
# into DECS (refs: <unit's file>#d<n>) and per ref IDEC_DATE IDEC_STATUS (superseded when a later
# one supersedes it, else accepted) IDEC_UNIT IDEC_TITLE IDEC_PATH (the file, relative) IDEC_BY
# IDEC_SUP IDEC_SUPBY IDEC_ID (D<n>, its label) IDEC_LINE IDEC_PID (its id, the store engine's; "" one
# written before parts had ids)
_itm_decisions() {
  local rel n title date by sup ln u key
  local -a rows=() files=()
  local -A unit_of=()
  DECS=()
  declare -gA IDEC_DATE=() IDEC_STATUS=() IDEC_UNIT=() IDEC_TITLE=() IDEC_PATH=() IDEC_BY=() IDEC_SUP=() IDEC_SUPBY=() IDEC_ID=() IDEC_LINE=() IDEC_PID=()
  for u in "${UT_IDS[@]}"; do files+=("$IM_TREE/${UT_FILE[$u]}"); unit_of[${UT_FILE[$u]}]="$u"; done
  [[ ${#files[@]} -gt 0 ]] || return 0
  local pid
  while IFS="$US" read -r rel ln n title date by sup pid; do
    rel="${rel#"$IM_TREE"/}"
    u="${unit_of[$rel]:-}"
    key="$rel#d$n"
    IDEC_DATE[$key]="$date" IDEC_UNIT[$key]="$u" IDEC_TITLE[$key]="$title" IDEC_PATH[$key]="$rel"
    IDEC_BY[$key]="$by" IDEC_SUP[$key]="${sup:+$rel#d$sup}" IDEC_SUPBY[$key]="" IDEC_ID[$key]="D$n" IDEC_LINE[$key]="$ln" IDEC_PID[$key]="$pid"
    IDEC_STATUS[$key]=accepted
    rows+=("${date:-0000-00-00}$US$key")
  done < <(awk -v US="$US" "$_ITM_AWK_DECISIONS" "${files[@]}")
  for key in "${!IDEC_ID[@]}"; do
    sup="${IDEC_SUP[$key]}"
    [[ -n "$sup" && -n "${IDEC_ID[$sup]:-}" ]] || continue
    IDEC_STATUS[$sup]=superseded
    IDEC_SUPBY[$sup]+="${IDEC_SUPBY[$sup]:+ }$key"
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  mapfile -t DECS < <(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t"$US" -k1,1r -k2,2V | awk -F"$US" '{ print $2 }')
}

# wim list --kind feature [--unit unit]: the units' feature catalogs as one table, a row per
# feature in the build order (FORMAT.md 2.7): its columns Quire's feature's (ITEM UNIT RANK PRIORITY
# STATE PROGRESS FEATURE AREA); --json every key (kind feature; path the catalog's file, line its row's). One unit named (--unit,
# a plain word): no such unit is EX_NOTFOUND, one with no catalog said
_itm_cmd_feature() {
  local unit="" r st pg rows=()
  [[ ! "${CLI_FILTER[unit_id]:-}" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || unit="${CLI_FILTER[unit_id]}"
  _itm_source "${1:-${CLI_OPT[source]:-}}"
  _itm_load
  [[ -z "$unit" || -n "${UT_FILE[$unit]:-}" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm document list --kind unit" "$unit: no such unit"
  _itm_rows_load
  if [[ -n "$unit" && -z "${UT_CATALOG[$unit]:-}" ]] && ! anfs_json_on; then
    anfs_info "$unit has no feature catalog (a ## Features section in its file, or its <unit>.features.md)"
  fi
  for r in "${ROWS[@]}"; do
    [[ -z "$unit" || "${R_UNIT[$r]}" == "$unit" ]] || continue
    _itm_row_state "$r"; st="$REPLY"
    _itm_row_progress "$r"; pg="$REPLY"; [[ "$pg" != - ]] || pg=""
    rows+=("$(anfs_row "{}" "${R_ITEM[$r]}" "${R_UNIT[$r]}" "${R_N[$r]}" "${R_PRIO[$r]}" "$st" "$pg" "${R_FEATURE[$r]}" \
      "${R_AREA[$r]}" feature "${R_SLUG[$r]}" "${R_WHAT[$r]}" "${R_REF[$r]}" \
      "$([[ -n "${R_DEFER[$r]}" ]] && echo true || echo false)" "${R_P[$r]}" "$IM_SRC/${R_FILE[$r]}" "${R_LINE[$r]}")")
  done
  # a catalog's row has no front matter: its values by Quire's names (anfs_rows_json)
  { [[ ${#rows[@]} -eq 0 ]] || printf '%s\n' "${rows[@]}"; } |
    anfs_rows_json item_id unit_id n priority state progress title area kind slug what ref deferred p path line | anfs_table
}

# wim list --kind decision [dir]: every unit's D<n>, newest first: DECISION DATE STATUS UNIT TITLE;
# --json adds ref, kind (decision), path, line, by, supersedes, superseded_by, part_id (its id:
# the store engine's, given by dsm migrate --to 4; D<n> is its label in its unit)
_itm_cmd_decision() {
  local k rows=()
  _itm_source "${1:-}"
  _itm_load
  _itm_decisions
  for k in "${DECS[@]}"; do
    rows+=("$(anfs_row "{}" "${IDEC_ID[$k]}" "${IDEC_DATE[$k]}" "${IDEC_STATUS[$k]}" "${IDEC_UNIT[$k]}" "${IDEC_TITLE[$k]}" \
      "$k" decision "${IDEC_PATH[$k]}" "${IDEC_LINE[$k]}" "${IDEC_BY[$k]}" "${IDEC_SUP[$k]}" "${IDEC_SUPBY[$k]}" "${IDEC_PID[$k]}")")
  done
  # a unit's decision has no front matter: its values by Quire's names (anfs_rows_json)
  { [[ ${#rows[@]} -eq 0 ]] || printf '%s\n' "${rows[@]}"; } |
    anfs_rows_json id date status unit_id title ref kind path line by supersedes superseded_by part_id | anfs_table
}

# <file>'s text with line <n>'s cell <k> (a table row's, from 1) set to <text>, on stdout
_itm_row_with_item() {
  IM_T="$4" awk -v N="$2" -v K="$3" '
    BEGIN { T = ENVIRON["IM_T"] }
    FNR == N {
      line = $0; gsub(/\\\|/, "\001", line)
      lead = line; sub(/\|.*/, "", lead)
      rest = substr(line, length(lead) + 2)
      n = split(rest, c, "|")
      if (K > n) exit 1
      c[K] = " " T " "
      out = lead "|" c[1]
      for (i = 2; i <= n; i++) out = out "|" c[i]
      gsub(/\001/, "\\|", out)
      print out; next
    }
    { print }' "$1"
}

# wim create --from <unit>#<slug>: the row becomes an item (FORMAT.md 2.7), of --kind (a plan by
# default): its title the feature, its Spec the row's What (then its kind's sections, Quire's), its
# unit, priority, area tag (one the unit declares), deferred, state done for a ✓ row, and its
# name: a fresh word (an active one: dsm's); the row's Item cell then names it. One commit: the
# item, the catalog, the unit's list
_itm_create_from_row() {
  local ref="$1" kind="${CLI_OPT[kind]:-plan}" r u title now state st tags="" line cat q json id rel
  _itm_source "${CLI_OPT[source]:-}"
  _itm_load
  _itm_rows_load
  r="${IROW_OF[$ref]:-}"
  [[ -n "$r" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm document list --kind feature --unit ${ref%%#*}" "$ref: no row of a feature catalog has that slug"
  if [[ -n "${R_ITEM[$r]}" ]]; then
    anfs_fail_next 1 "dsm item show ${R_ITEM[$r]}" "$ref is ${R_ITEM[$r]} already (its Item cell)"
  fi
  (( ${R_ITEMCOL[$r]:-0} > 0 )) ||
    anfs_fail 1 "${R_FILE[$r]}:${R_LINE[$r]}: its table has no Item column, where the item is named: add one (| Item |)"
  u="${R_UNIT[$r]}" title="${R_FEATURE[$r]}"
  [[ ${#title} -le 100 ]] || title="${title:0:97}..."
  _itm_now; _itm_iso "$REPLY"; now="$REPLY"
  # the store's new item's state; a done row's, its first state of the done category
  _itm_schema
  _itm_in "$kind" "$IM_KINDS" || cli_field_err kind invalid "--kind: one of $IM_KINDS"
  state="${CLI_OPT[state]:-$IM_STATE_DEFAULT}"
  _itm_in "$state" "$IM_STATES" || cli_field_err state invalid "--state: one of $IM_STATES"
  if [[ -n "${R_DONE[$r]}" ]]; then
    for st in $IM_STATES; do [[ "${IM_CATEGORY[$st]}" != done ]] || { state="$st"; break; }; done
  fi
  [[ -z "${R_AREATAG[$r]}" ]] || ! _itm_in "${R_AREATAG[$r]}" "${UT_TAGS[$u]:-}" || tags="${R_AREATAG[$r]}"
  [[ -z "${R_DEFER[$r]}" ]] || tags+="${tags:+ }deferred"
  # its values, the store engine's to write (zinc), and its body
  local -a sets=()
  _itm_json_str "$title"; sets=("title=$REPLY" "kind=$kind" "state=$state" "unit_id=$u")
  [[ -z "${R_PRIO[$r]}" ]] || sets+=("priority=${R_PRIO[$r]}")
  # shellcheck disable=SC2086 # the words
  if [[ -n "$tags" ]]; then _itm_json_list $tags; sets+=("tags=$REPLY"); fi
  _itm_closed "$state" || sets+=('name=""')
  sets+=("created_at=$now")
  ! _itm_closed "$state" || sets+=("closed_at=$now")
  IFL=("---" "---" "# $title" "" "## Spec" "" "${R_WHAT[$r]:-(to write)}" "") IFL_END=1
  [[ -z "${R_REF[$r]}" ]] || IFL+=("Surveyed from: ${R_REF[$r]}." "")
  IFL+=("Row ${R_N[$r]} of [$u's feature catalog](${R_FILE[$r]##*/}) (\`$ref\`).")
  # the kind's sections it has not (a plan's Plan and Tasks; its Spec is the row's)
  _itm_sections_add "$kind"
  _itm_actor
  _itm_log_add "- made from the catalog's row $ref ($REPLY)"
  # the item, its id and word dsm's
  json=$(_itm_body_lines | _itm_dsm record create "${sets[@]}" "${IM_SARGS[@]}" --type items --body-from - --json)
  IFS="$US" read -r id rel < <(jq -r --arg us "$US" '.result // . | [.id, .path] | join($us)' <<< "$json")
  # the row's Item cell
  cat="$IM_TREE/${R_FILE[$r]}"
  line=$(_itm_row_with_item "$cat" "${R_LINE[$r]}" "${R_ITEMCOL[$r]}" "[$id](${rel##*/})") ||
    anfs_fail 1 "${R_FILE[$r]}:${R_LINE[$r]}: the row could not be read again"
  printf '%s\n' "$line" | _itm_dsm record update "${R_FILE[$r]}" "${IM_SARGS[@]}" --from - >/dev/null
  W_ID="$id" W_FILE="$rel" W_REL="$IM_IDIR/${rel##*/}" W_UNITS=() W_EXTRA=("${R_FILE[$r]}") W_COMMIT=""
  _itm_units_render "$u"
  _itm_commit "$id: new $kind from $ref" "$id" "$W_REL" "${W_UNITS[@]}" "${W_EXTRA[@]}"
  _itm_write_said "new $kind from $ref" kind "" "$kind"
}
