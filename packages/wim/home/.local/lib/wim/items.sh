#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and the commands' (I_*, U_*, R_*, PG_*, DV_*)
# wim's reads: the units' feature catalogs and generated lists, and the commands that read the
# store (list, show, feature list, unit list, unit render, count, decision list). Sourced by
# bin/wim after wim.sh.
#
#   _wim_rows_load        every unit's feature catalog, into ROWS and R_* (below)
#   _wim_unit_block <u>   the generated list of a unit's items
#   _wim_cmd_list, _wim_cmd_show, _wim_cmd_feature, _wim_cmd_unit_list, _wim_cmd_unit_render,
#   _wim_cmd_count, _wim_cmd_decision

# The catalogs' rows (see _wim_rows_load), one record per row: file US line US heading US P US
# feature US what US item cell US area cell US 1 (from an Area cell) US slug US ref US the Item
# column's place (1 the first cell; 0 none). In units/<unit>.md only the ## Features section is read (its ### headings name the
# areas); a .features.md file is read whole (its ## and ### headings). Front matter and fenced code
# are not read; \| in a cell is a |. The slug: the Slug cell, else the feature's name, lowercase
# words of a-z and 0-9 joined by -, at most 40 characters (an item's file name's rule)
# shellcheck disable=SC2016
_WIM_AWK_CATALOG='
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

# The items of unit <u>, open first (ready, draft), then done and dropped, each by created then
# old name then id; their lines into REPLY (newline-separated, no end newline). Every unit's at
# once, on the first call after _wim_load (one sort, not one pass over the items a unit: a store
# of 20k items in 1k units)
_wim_unit_block() {
  [[ -n "${WM_UBLOCKS_DONE:-}" ]] || _wim_unit_blocks
  REPLY="${WM_UBLOCK[$1]:-}"
}

# Every unit's generated list, into WM_UBLOCK[unit] (_wim_unit_block's lines)
_wim_unit_blocks() {
  local id st rank u line v
  local -a rows=()
  declare -gA WM_UBLOCK=()
  WM_UBLOCKS_DONE=1
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    [[ -n "${I_UNIT[$id]}" ]] || continue
    st="${I_STATE[$id]}"
    case "$st" in ready) rank=1 ;; draft) rank=2 ;; done) rank=3 ;; dropped) rank=4 ;; *) rank=5 ;; esac
    line="- [$id](../${I_FILE[$id]}) ${I_KIND[$id]:-?}, ${st:-?}: ${I_TITLE[$id]}"
    # by its old name (machines/09) when it has one: its first alias that is no word
    REPLY=""
    for v in ${I_ALIAS[$id]}; do [[ "$v" =~ ^[a-z]+$ ]] || { REPLY="$v"; break; }; done
    rows+=("${I_UNIT[$id]}$US$rank$US${I_CREATED[$id]:-9999}$US$REPLY$US$id$US$line")
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  # each unit's lines joined, made into assignments by awk (not a read a line)
  local code
  # shellcheck disable=SC2016
  code=$(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t"$US" -k1,1 -k2,2n -k3,3 -k4,4V -k5,5 | awk -F"$US" '
    function q(s) { gsub(/\047/, "\047\\\047\047", s); return "\047" s "\047" }
    { if (!($1 in b)) { o[++n] = $1; b[$1] = $6 } else b[$1] = b[$1] "\n" $6 }
    END { for (k = 1; k <= n; k++) print "WM_UBLOCK[" q(o[k]) "]=" q(b[o[k]]) }')
  eval "$code"
}

# The unit file <path>'s text with its generated list replaced by <lines> (an ## Items section
# added at the end when it has none), on stdout
_wim_unit_rewrite() {
  local file="$1" lines="$2"
  WM_L="$lines" awk -v B="$WM_ITEMS_BEGIN" -v E="$WM_ITEMS_END" '
    BEGIN { L = ENVIRON["WM_L"] }
    $0 == B { print B; if (L != "") print L; skip = 1; found = 1; next }
    $0 == E { skip = 0; print E; next }
    !skip { print }
    END {
      if (!found) {
        print ""
        print "## Items"
        print ""
        print B
        if (L != "") print L
        print E
      }
    }' "$file"
}

# The text of each <file>'s generated list, as _wim_unit_current says it, into WM_UCUR[file]
# (none: no key), from one awk
_wim_unit_currents() {
  local code
  declare -gA WM_UCUR=()
  [[ $# -gt 0 ]] || return 0
  # shellcheck disable=SC2016
  code=$(awk -v B="$WM_ITEMS_BEGIN" -v E="$WM_ITEMS_END" '
    function q(s) { gsub(/\047/, "\047\\\047\047", s); return "\047" s "\047" }
    function done() { if (f != "" && found) { sub(/\n+$/, "", out); print "WM_UCUR[" q(f) "]=" q(out) } }
    FNR == 1 { done(); f = FILENAME; on = 0; found = 0; out = "" }
    $0 == B { on = 1; found = 1; next } $0 == E { on = 0; next } on { out = out $0 "\n" }
    END { done() }' "$@" 2>/dev/null) || true
  eval "$code"
}

# The text of a file's generated list (the lines between its markers), into REPLY; 1 when it has
# none
_wim_unit_current() {
  local out
  out=$(awk -v B="$WM_ITEMS_BEGIN" -v E="$WM_ITEMS_END" '
    $0 == B { on = 1; found = 1; next } $0 == E { on = 0; next } on { print }
    END { exit !found }' "$1") || return 1
  REPLY="$out"
}

# Every unit's feature catalog, read once: the ## Features section of units/<unit>.md, else the
# whole of units/<unit>.features.md. Its rows are the rows of each Markdown table there whose
# header has a P (or Priority) column and a Feature column; other tables, and other columns (Where,
# a survey's), are the document's own. Row order is the build order. Into:
#   ROWS (indexes, in order: unit by unit, row by row), ROW_OF[<unit>#<slug>]=index
#   R_UNIT R_N (its place in the unit's order, from 1) R_FILE (relative) R_LINE R_P (the P cell as
#   written) R_PRIO (0-4; "" none) R_DONE R_DEFER (1 or "") R_FEATURE R_WHAT R_ITEM (the item id
#   its Item cell names; "" none) R_ITEMCOL (the Item column's place, from 1; 0 none) R_AREA (its Area
#   cell, else the heading above its table) R_AREACOL (1: from an Area cell) R_AREATAG (the area
#   as a tag: area/<its words, lowercase, joined by ->; "" none) R_REF R_SLUG
#   (<unit>#<slug>: its Slug cell, else the feature's name as a slug)
#   U_CATALOG[unit] (the file read; "" none), WM_CAT_BOTH (units with both: the section is read)
_wim_rows_load() {
  local u f file ln head p feat what icell area acol slug ref hasi idx n
  [[ -z "${WM_ROWS_DONE:-}" ]] || return 0
  WM_ROWS_DONE=1
  ROWS=() WM_CAT_BOTH=()
  declare -gA ROW_OF=() U_CATALOG=() R_UNIT=() R_N=() R_FILE=() R_LINE=() R_P=() R_PRIO=() R_DONE=() R_DEFER=()
  declare -gA R_FEATURE=() R_WHAT=() R_ITEM=() R_ITEMCOL=() R_AREA=() R_AREACOL=() R_AREATAG=() R_REF=() R_SLUG=()
  local -a files=()
  local -A unit_of=() has_section=() sect=()
  # the units' files with a ## Features section, from one grep
  for u in "${UNITS[@]}"; do files+=("$WM_TREE/${U_FILE[$u]}"); done
  if [[ ${#files[@]} -gt 0 ]]; then
    while IFS= read -r f; do [[ -z "$f" ]] || sect[$f]=1; done < <(grep -l '^## Features[[:space:]]*$' "${files[@]}" 2>/dev/null)
  fi
  files=()
  for u in "${UNITS[@]}"; do
    f="$WM_TREE/${U_FILE[$u]}"
    if [[ -n "${sect[$f]:-}" ]]; then
      has_section[$u]=1 U_CATALOG[$u]="${U_FILE[$u]}"
      [[ ! -f "$WM_TREE/$WM_UDIR/$u.features.md" ]] || WM_CAT_BOTH+=("$u")
    elif [[ -f "$WM_TREE/$WM_UDIR/$u.features.md" ]]; then
      U_CATALOG[$u]="$WM_UDIR/$u.features.md"
    else
      continue
    fi
    files+=("$WM_TREE/${U_CATALOG[$u]}") unit_of["$WM_TREE/${U_CATALOG[$u]}"]="$u"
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
    R_UNIT[$idx]="$u" R_N[$idx]="$n" R_FILE[$idx]="${file#"$WM_TREE"/}" R_LINE[$idx]="$ln" R_P[$idx]="$p"
    R_FEATURE[$idx]="$feat" R_WHAT[$idx]="$what" R_ITEMCOL[$idx]="$hasi" R_REF[$idx]="$ref"
    area="${area#area/}"
    if [[ -n "$area" ]]; then R_AREA[$idx]="$area" R_AREACOL[$idx]="$acol"; else R_AREA[$idx]="$head" R_AREACOL[$idx]=""; fi
    _wim_area_tag "${R_AREA[$idx]}"; R_AREATAG[$idx]="$REPLY"
    R_PRIO[$idx]="" R_DONE[$idx]="" R_DEFER[$idx]="" R_ITEM[$idx]=""
    [[ ! "$p" =~ (^|[^A-Za-z0-9])[Pp]?([0-4])([^0-9]|$) ]] || R_PRIO[$idx]="${BASH_REMATCH[2]}"
    [[ "$p" != *✓* && "$p" != *✔* ]] || R_DONE[$idx]=1
    [[ "${p,,}" != *deferred* ]] || R_DEFER[$idx]=1
    [[ ! "$icell" =~ ($WM_ID_PAT) ]] || R_ITEM[$idx]="${BASH_REMATCH[1]}"
    R_SLUG[$idx]="$u#$slug"
    [[ -n "${ROW_OF[$u#$slug]:-}" ]] || ROW_OF[$u#$slug]="$idx"
  done < <(awk -v US="$US" "$_WIM_AWK_CATALOG" "${files[@]}")
}

# <area> as its tag into REPLY: area/ and its words, lowercase a-z and 0-9 joined by - ("" none)
_wim_area_tag() {
  local a="${1,,}"
  a="${a//[^a-z0-9]/-}"
  while [[ "$a" == *--* ]]; do a="${a//--/-}"; done
  a="${a#-}" a="${a%-}"
  REPLY="${a:+area/$a}"
}

# A row's state word into REPLY: its item's state when it names one, else done (✓), deferred, or
# "" (a row not scheduled)
_wim_row_state() {
  local r="$1"
  if [[ -n "${R_ITEM[$r]}" && -n "${I_FILE[${R_ITEM[$r]}]:-}" ]]; then REPLY="${I_STATE[${R_ITEM[$r]}]}"
  elif [[ -n "${R_DONE[$r]}" ]]; then REPLY=done
  elif [[ -n "${R_DEFER[$r]}" ]]; then REPLY=deferred
  else REPLY=""
  fi
}

# A row's progress into REPLY: its item's (FORMAT.md 7), else its own slug's (commits whose
# Dsm-Item: is <unit>#<slug>), "-" none
_wim_row_progress() {
  local r="$1"
  if [[ -n "${R_ITEM[$r]}" ]]; then _wim_progress_of "${R_ITEM[$r]}"; else _wim_progress_of "${R_SLUG[$r]}"; fi
}

# What blocks each item: the items whose after: names it, into BLOCKS[id] (space-separated)
_wim_blocks() {
  local id a
  declare -gA BLOCKS=()
  for id in "${ITEMS[@]}"; do
    for a in ${I_AFTER[$id]}; do BLOCKS[$a]="${BLOCKS[$a]:+${BLOCKS[$a]} }$id"; done
  done
}

# An item's trailered commits as "repo@sha" words into REPLY
_wim_commit_words() { REPLY="${PG_WORDS[$1]:-}"; }

# The ## sections of an item's body, into SECT_KEYS (in order) and SECT[key] (the text under the
# heading, trimmed): the key the heading in lowercase, words joined by _ (Test spec: test_spec);
# a heading given twice is one section, its texts joined. Fenced code is the section's text
_wim_sections() {
  local body="$1" line key="" fence=false h
  SECT_KEYS=()
  declare -gA SECT=()
  while IFS= read -r line; do
    if [[ "$line" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then if $fence; then fence=false; else fence=true; fi; fi
    if ! $fence && [[ "$line" =~ ^##[[:space:]]+(.+)$ ]]; then
      h="${BASH_REMATCH[1],,}"
      h="${h//[^a-z0-9]/_}"
      while [[ "$h" == *__* ]]; do h="${h//__/_}"; done
      h="${h#_}" h="${h%_}"
      [[ "$h" =~ ^[a-z] ]] || h="s_$h"
      key="$h"
      if [[ -z "${SECT[$key]+x}" ]]; then SECT_KEYS+=("$key"); SECT[$key]=""; else SECT[$key]+=$'\n\n'; fi
      continue
    fi
    [[ -n "$key" ]] || continue
    SECT[$key]+="$line"$'\n'
  done <<< "$body"
  for key in "${SECT_KEYS[@]}"; do
    h="${SECT[$key]}"
    h="${h#"${h%%[![:space:]]*}"}" h="${h%"${h##*[![:space:]]}"}"
    SECT[$key]="$h"
  done
}

# A unit's decisions: <file> US <line> US <n> US <title> US <date> US <by> US <supersedes m>, from
# "### D<n>. <title>" and the first line under it, "*Decided YYYY-MM-DD by <actor>[ with
# <actor>][; supersedes D<m>].*". Fenced code is not read
# shellcheck disable=SC2016
_WIM_AWK_DECISIONS='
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

# --- list ----------------------------------------------------------------------------------------

# --needs <who>: needs: is person or a list holding it (FORMAT.md 2.3), its field the list's words
# space-joined, so each value (a line of the filter, its commas or) also matches as one word of
# several
_wim_needs_filter() {
  [[ -n "${CLI_FILTER[needs]:-}" ]] || return 0
  local line w out="" alts
  local -a ws=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    alts=""
    IFS=, read -ra ws <<< "$line"
    for w in "${ws[@]}"; do
      alts+="${alts:+,}$w"
      [[ "$w" == *[\*\?\[]* ]] || alts+=",$w *,* $w,* $w *"
    done
    out+="${out:+$'\n'}$alts"
  done <<< "${CLI_FILTER[needs]}"
  CLI_FILTER[needs]="$out"
}

# wim list [dir]: the items of the store and what is derived of them (progress, the graph); --up
# the stores above too, nearest first; --at as a commit held them (no progress)
_wim_cmd_list() {
  _wim_source "${1:-}"
  # --unblocked: what can start now: the derived blocked false (graph.sh), ready unless --state
  # says, the first first (by priority, then by what it unblocks, then the oldest) unless --sort says
  if [[ "${CLI_OPT[unblocked]:-false}" == true ]]; then
    CLI_FILTER[blocked]="${CLI_FILTER[blocked]:+${CLI_FILTER[blocked]}$'\n'}false"
    [[ -n "${CLI_FILTER[state]:-}" ]] || CLI_FILTER[state]=ready
    [[ -n "${CLI_SORT:-}" ]] || CLI_SORT="priority,-unblocks,created"
  fi
  # --after-item: the after key's filter (--after is the page's cursor)
  [[ -z "${CLI_OPT[after-item]:-}" ]] || CLI_FILTER[after]="${CLI_FILTER[after]:+${CLI_FILTER[after]}$'\n'}${CLI_OPT[after-item]}"
  _wim_needs_filter
  if [[ "${CLI_OPT[up]:-false}" == true ]]; then
    [[ -z "${CLI_OPT[at]:-}" ]] || cli_usage_err "--at reads one store's past: not with --up"
    _wim_list_up
    return
  fi
  # from a file: a pipe is read a byte at a time
  _wim_rows; anfs_table < "$REPLY"
}

# The list's rows of the store (_wim_list_rows'), in the file REPLY names: kept in wim's cache
# beside its records (<name>.rows, <name>.rows.version the version it holds), so a store
# unchanged since is not derived again. A store whose after: entries name another store's items
# is derived every time (their states are that store's)
_wim_rows() {
  local line="" f
  if [[ -z "${CLI_OPT[at]:-}" ]] && _wim_cached "git,units:text,units:files" && [[ -f "$WM_CNAME.rows" ]] &&
    { IFS= read -r line < "$WM_CNAME.rows.version"; [[ "$line" == "$WM_CVER" ]]; } 2>/dev/null; then
    REPLY="$WM_CNAME.rows"
    return 0
  fi
  _wim_load
  _wim_tmpdir
  f="$WM_TMP/rows.$RANDOM$RANDOM"
  _wim_list_rows > "$f"
  if [[ -z "${CLI_OPT[at]:-}" && -n "${WM_CNAME:-}" && ${#GR_UNK[@]} -eq 0 ]]; then
    # the rows, then the version they are of (a reader checks the version first, then reads the
    # rows: a version that names them is written after them)
    rm -f -- "$WM_CNAME.rows.version"
    cp -- "$f" "$WM_CNAME.rows.$$.new" 2>/dev/null && mv -- "$WM_CNAME.rows.$$.new" "$WM_CNAME.rows" 2>/dev/null &&
      printf '%s\n' "$WM_CVER" > "$WM_CNAME.rows.version" 2>/dev/null
    rm -f -- "$WM_CNAME.rows.$$.new"
  fi
  REPLY="$f"
}

# --up: the rows of the store and of each store above it (dsm store show's above), store by store
_wim_list_up() {
  local sid rows="" k=0
  local -a chain=()
  _wim_store
  chain=("${WM_LARGS[@]+"${WM_LARGS[*]}"}")
  rows=$(_wim_rows; cat -- "$REPLY")
  local json
  json=$(dsm store show ${WM_SID:+--repo "$WM_SID"} --json 2>/dev/null) || json='{}'
  while IFS= read -r sid; do
    [[ -n "$sid" ]] || continue
    k=$(( k + 1 ))
    rows+=$'\n'$(WM_LARGS=(--repo "$sid") WM_SARGS=(--repo "$sid") WM_LOADED="" WM_STORE_DONE="" WM_KNOWN_VER="" WM_KNOWN_SRC=""; _wim_rows; cat -- "$REPLY")
  done < <(jq -r '(.above // [])[] | .source_id // empty' <<< "$json")
  if [[ -z "${CLI_COLUMNS:-}" ]] && ! anfs_json_on && [[ "${ANFS_TABLE:-}" != json ]]; then
    CLI_COLUMNS="id,store,kind,state,progress,unit,title"
  fi
  _wim_tmpdir
  printf '%s\n' "$rows" | grep -v '^$' > "$WM_TMP/rows.up"
  anfs_table < "$WM_TMP/rows.up"
}

# The list's rows of the loaded store, one anfs_row each
_wim_list_rows() {
  local id progress
  _wim_blocks
  _gr_derive
  # _wim_progress_of and _wim_commit_words, inline (a row each: no call)
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    if [[ -n "${PG_BRANCH[$id]:-}" || ${PG_OPEN[$id]:-0} -gt 0 ]]; then progress=active
    elif [[ ${PG_MERGED[$id]:-0} -gt 0 ]]; then progress=merged
    else progress=""
    fi
    REPLY="${PG_WORDS[$id]:-}"
    anfs_row "$id" "${I_WORD[$id]}" "${I_KIND[$id]}" "${I_STATE[$id]}" "$progress" "${I_UNIT[$id]}" "${I_TITLE[$id]}" \
      "${I_PATH[$id]}" "${I_NEEDS[$id]}" "${B_NEEDS[$id]:-}" "${B_NEEDS_AT[$id]:-}" "${I_AFTER[$id]}" "${BLOCKS[$id]:-}" \
      "${I_ALIAS[$id]}" "${I_CREATED[$id]}" "${I_CLOSED[$id]}" "${I_PRIORITY[$id]}" "${I_ASSIGNEE[$id]}" \
      "${I_TAGS[$id]}" "${I_REPOS[$id]}" "${PG_MERGED[$id]:-0}" "${PG_OPEN[$id]:-0}" "${PG_BRANCH[$id]:-}" \
      "$REPLY" "${B_DONE[$id]:-}" "${B_TOTAL[$id]:-}" "${I_URL[$id]}" "${WM_RSTORE:-}" \
      "${DV_BLOCKED[$id]}" "${DV_BY[$id]}" "${DV_DEPTH[$id]}" "${DV_UNBLOCKS[$id]}" "${I_BLOB[$id]:-}"
  done
}

# --- show ----------------------------------------------------------------------------------------

# wim show <ref>: one item, unit or catalog row: its fields, what git says of it (progress), what
# the graph derives of it, its files, documents and refs (dsm record show's)
_wim_cmd_show() {
  local ref="$1" id json="" t p
  FOUND=""
  _wim_source "${CLI_OPT[source]:-}"
  # an item or unit dsm finds by the ref (its id, alias or path): its record and the store's
  # version at once (the load then wim's cache's, when it holds that version); else (a
  # catalog's row) found among what is loaded
  if [[ "$ref" != *#* ]] && json=$(dsm record show "$ref" ${WM_SARGS[@]+"${WM_SARGS[@]}"} --json 2>/dev/null </dev/null) &&
    IFS="$US" read -r t id WM_KNOWN_VER p < <(jq -r --arg us "$US" '[.type // "", .id // "", .version // "", .path // ""] | join($us)' <<< "$json") &&
    [[ ( "$t" == items || "$t" == units ) && -n "$id" ]]; then
    # the store's directory: the record's less its place (items/, units/: the kinds')
    if [[ "$t" == units ]]; then WM_KNOWN_SRC="${p%/"$WM_UDIR"/*}" FOUND=unit; else WM_KNOWN_SRC="${p%/"$WM_IDIR"/*}" FOUND=item; fi
    [[ "$WM_KNOWN_SRC" != "$p" ]] || WM_KNOWN_SRC=""
    # an item: its own line of wim's cache, when it holds the store's version (else every record)
    [[ "$FOUND" == item ]] && _wim_load_one "$id" || _wim_load
    [[ -n "${I_FILE[$id]+x}" || -n "${U_FILE[$id]+x}" ]] || FOUND=""
    # a word no active item has names the latest closed one: said (_wim_find's)
    if [[ "$FOUND" == item && "$ref" != "$id" && "$ref" != */* ]] && ! _wim_active "$id"; then
      anfs_note "$ref: $id, ${I_STATE[$id]:-closed}${I_CLOSED[$id]:+ on ${I_CLOSED[$id]}} (no active item has it)"
    fi
  fi
  if [[ -z "${FOUND:-}" ]]; then
    json=""
    _wim_load
    if ! _wim_find "$ref"; then
      anfs_fail_next "$EX_NOTFOUND" "wim list" "$ref: no item, unit or feature of the store has that id, alias or path"
    fi
    id="$REPLY"
  fi
  local url=""
  case "$FOUND" in
    row) url="${U_URL[${R_UNIT[$id]}]:-}" ;;
    unit) url="${U_URL[$id]}" ;;
    item) url="${I_URL[$id]}" ;;
  esac
  if [[ "${CLI_OPT[url]:-false}" == true ]]; then
    [[ -n "$url" ]] || anfs_fail_next 69 "dsm config update DSM_UI_URL=<the ui's address>" "no ui address here: DSM_UI_URL is empty"
    printf '%s\n' "$url"
    return 0
  fi
  if [[ "$FOUND" == row ]]; then _wim_show_row "$id" "$url"; return 0; fi
  # what dsm says of the record: its files, documents, refs, backlinks, body, sections, fields
  [[ -n "$json" ]] || json=$(_wim_dsm record show "$id" ${WM_SARGS[@]+"${WM_SARGS[@]}"} --json)
  if [[ "$FOUND" == unit ]]; then _wim_show_unit "$id" "$url" "$json"; else _wim_show_item "$id" "$url" "$json"; fi
}

# dsm record show's JSON <json>: its documents, refs and backlinks as detail entries
_wim_show_dsm() {
  local json="$1" line note
  local -a v=()
  while IFS= read -r line; do
    IFS="$US" read -ra v <<< "$line"
    v+=("" "" "" "" "" "" "" "" "" "" "" "" "")
    # a ref's note, as dsm says it: its store, how it names it, found or not, its title
    if [[ "${v[0]}" == [RB] ]]; then
      note="${v[3]:-${v[4]:-?}}, ${v[9]}"
      [[ "${v[10]}" != false ]] || note+=", not found"
      [[ "${v[11]}" != true ]] || note+=", ambiguous prefix"
      [[ -z "${v[7]}" ]] || note+=": ${v[7]}"
    fi
    case "${v[0]}" in
      D) anfs_entry --text "${v[2]}: ${v[3]}" documents "${v[1]}" "${v[4]}" "type=${v[2]}" "date=${v[5]}" "status=${v[6]}" \
           "title=${v[3]}" "description=${v[7]}" "relation=${v[8]}" "attached_to=${v[9]}" ;;
      R) anfs_entry refs "${v[1]}" "$note" "type=${v[2]}" "store=${v[3]}" "store_id=${v[4]}" "repo=${v[5]}" "path=${v[6]}" \
           "title=${v[7]}" "state=${v[8]}" "via=${v[9]}" "resolved=${v[10]}" "ambiguous=${v[11]}" "url=${v[12]}" ;;
      B) anfs_entry backlinks "${v[1]}" "$note" "type=${v[2]}" "store=${v[3]}" "store_id=${v[4]}" "repo=${v[5]}" "path=${v[6]}" \
           "title=${v[7]}" "state=${v[8]}" "via=${v[9]}" "url=${v[12]}" ;;
    esac
  done < <(jq -r --arg us "$US" 'def s: if . == null then "" else tostring | gsub("[\n\u001f]"; " ") end;
    ((.documents // [])[] | ["D", .path, .type, .title, (.date // .updated), .date, .status, .description, .relation, .attached_to]),
    ((.refs // [])[] | ["R", .id, .type, .store, .store_id, .repo, .path, .title, .state, .via, .resolved, .ambiguous, .url]),
    ((.backlinks // [])[] | ["B", .id, .type, .store, .store_id, .repo, .path, .title, .state, .via, "", "", .url])
    | map(s) | join($us)' <<< "$json")
}

# dsm record show's JSON <json>: its front matter as fields{} (but the keys <skip> names; those of
# <quiet>, for --json only)
_wim_show_fields() {
  local json="$1" skip=" $2 " quiet=" $3 " k t v
  local -a lbl=() items=()
  while IFS="$US" read -r t k v; do
    [[ "$skip" != *" $k "* ]] || continue
    lbl=()
    [[ "$quiet" != *" $k "* ]] || lbl=(--label -)
    case "$t" in
      l) items=(); [[ -z "$v" ]] || IFS="$RS" read -ra items <<< "$v" || true
         anfs_items "${lbl[@]}" "fields.$k" ${items[@]+"${items[@]}"} ;;
      b) anfs_block "${lbl[@]}" "fields.$k" "${v//$GS/$'\n'}" ;;
      s) anfs_field "${lbl[@]}" "fields.$k" "$v" ;;
    esac
  done < <(jq -r --arg us "$US" --arg rs "$RS" --arg gs "$GS" '(.fields // {}) | to_entries[]
    | if (.value | type) == "array" then ["l", .key, (.value | map(tostring) | join($rs))]
      elif .value == null then empty
      elif (.value | type) == "object" then ["s", .key, (.value | tojson)]
      elif (.value | type) == "string" and (.value | test("\n")) then ["b", .key, (.value | gsub("\n"; $gs))]
      else ["s", .key, (.value | tostring)] end | join($us)' <<< "$json")
}

_wim_show_item() {
  local id="$1" url="$2" json="$3" note="" progress bn e key
  _wim_blocks
  _gr_derive "$id"
  anfs_field id "$id"
  anfs_field alias "${I_WORD[$id]}"
  anfs_field kind "${I_KIND[$id]}"
  anfs_field path "${I_PATH[$id]}"
  # its version: its file's blob, what update --if takes (core AGENTS.md, "The toolkit API")
  anfs_field version "${I_BLOB[$id]:-}"
  anfs_field url "$url"
  anfs_field state "${I_STATE[$id]}"
  _wim_progress_of "$id"; progress="$REPLY"
  [[ "$progress" != - ]] || progress=""
  (( ${PG_MERGED[$id]:-0} == 0 )) || note="${PG_MERGED[$id]} merged"
  (( ${PG_OPEN[$id]:-0} == 0 )) || note="${note:+$note, }${PG_OPEN[$id]} on branches"
  anfs_field progress "$progress" "$note"
  anfs_field title "${I_TITLE[$id]}"
  anfs_field unit "${I_UNIT[$id]}"
  anfs_field priority "${I_PRIORITY[$id]}"
  anfs_field assignee "${I_ASSIGNEE[$id]}"
  # derived from after: (graph.sh): an open item's blocked, depth and unblocks N
  if [[ -n "${DV_DEPTH[$id]}" ]]; then
    bn=$(wc -w <<< "${DV_BY[$id]}")
    if [[ "${DV_BLOCKED[$id]}" == true ]]; then anfs_field --text yes blocked true "by ${bn// /}"
    else anfs_field --text no blocked false
    fi
    if [[ "${DV_DEPTH[$id]}" == 0 && "${DV_BLOCKED[$id]}" == false ]]; then anfs_field depth 0 "can start"
    else anfs_field depth "${DV_DEPTH[$id]}"
    fi
    anfs_field unblocks "${DV_UNBLOCKS[$id]}"
  else
    anfs_field --label - blocked false
  fi
  anfs_field needs "${I_NEEDS[$id]}"
  anfs_field needs_line "${B_NEEDS[$id]:-}"
  anfs_field needs_at "${B_NEEDS_AT[$id]:-}"
  anfs_field created "${I_CREATED[$id]}"
  anfs_field closed "${I_CLOSED[$id]}"
  if [[ -n "${B_TOTAL[$id]:-}" ]]; then
    anfs_field --text "${B_DONE[$id]} of ${B_TOTAL[$id]} done" tasks_done "${B_DONE[$id]}"
    anfs_field tasks_total "${B_TOTAL[$id]}"
  fi
  anfs_field merged "${PG_MERGED[$id]:-0}"
  anfs_field unmerged "${PG_OPEN[$id]:-0}"
  # shellcheck disable=SC2086 # lists of words
  {
    anfs_items after ${I_AFTER[$id]}
    anfs_items blocks ${BLOCKS[$id]:-}
    for e in ${DV_BY[$id]}; do _gr_why "$e"; anfs_entry blocked_by "$e" "$REPLY"; done
    anfs_items aliases ${I_ALIAS[$id]}
    anfs_items tags ${I_TAGS[$id]}
    anfs_items repos ${I_REPOS[$id]}
    anfs_items branches ${PG_BRANCH[$id]:-}
    _wim_commit_words "$id"
    anfs_items commits $REPLY
  }
  _wim_show_commits "$id"
  local -a files=()
  mapfile -t files < <(jq -r '(.files // [])[]' <<< "$json")
  anfs_items files ${files[@]+"${files[@]}"}
  _wim_show_dsm "$json"
  local body
  body=$(jq -r '.body // ""' <<< "$json")
  anfs_block body "$body"
  _wim_sections "$body"
  for key in "${SECT_KEYS[@]}"; do anfs_block --label - "sections.$key" "${SECT[$key]}"; done
  _wim_show_fields "$json" "type id title kind state unit" "priority assignee needs created closed after alias tags repos"
  anfs_detail
}

# An item's (or a row slug's) commits as commit_log entries
_wim_show_commits() {
  local rec repo sha m subj
  local -a recs=()
  IFS="$GS" read -ra recs <<< "${PG_COMMITS[$1]:-}" || true
  for rec in "${recs[@]}"; do
    [[ -n "$rec" ]] || continue
    IFS="$US" read -r repo sha m subj <<< "$rec"
    anfs_entry --text "$repo@$sha $subj" commit_log "$sha" "$([[ "$m" == merged ]] || echo "not merged")" \
      repo="$repo" subject="$subj" merged="$([[ "$m" == merged ]] && echo true || echo false)"
  done
}

# A unit's documents, as dsm had them for a unit (into <json>'s documents, REPLY): those of the
# unit (its unit:, attached to it, naming it) then its items' (each one's attachments and the
# documents naming it, or an old name of it), each once, in dsm doc list's order; no log or
# transcript
_wim_unit_docs() {
  local id="$1" json="$2" docs it
  local -a its=()
  for it in ${ITEMS[@]+"${ITEMS[@]}"}; do [[ "${I_UNIT[$it]}" != "$id" ]] || its+=("$it"); done
  docs=$(_wim_dsm doc list ${WM_LARGS[@]+"${WM_LARGS[@]}"} --json </dev/null)
  local alias=""
  if [[ ${#ALIAS[@]} -gt 0 ]]; then for it in "${!ALIAS[@]}"; do alias+="${it}${US}${ALIAS[$it]}"$'\n'; done; fi
  # an old name read as the item that had it, an id as itself
  REPLY=$(jq -c --arg u "$id" --arg its "${its[*]}" --arg all "${ITEMS[*]}" --arg alias "$alias" --argjson docs "$docs" '
    . as $r
    | ($all | split(" ") | map({key: ., value: .}) | from_entries) as $ids
    | ($alias | split("\n") | map(select(. != "") | split("\u001f") | select($ids[.[0]] | not) | {key: .[0], value: .[1]}) | from_entries) as $al
    | [$docs[] | . + {of: ([.unit, .attached_to] + ((.items // []) | map($al[.] // .)) | map(select(. != null)))}] as $d
    | [($u, ($its | split(" ") | map(select(. != ""))[])) as $x | $d[] | select(.of | index($x))
        | select(.type != "log" and .type != "transcript")] as $l
    | reduce $l[] as $e ({seen: {}, l: []}; if .seen[$e.path] then . else .seen[$e.path] = true | .l += [$e] end) | .l as $l
    | $r | .documents = [$l[] | {path, type, date, status, title, description,
        relation: (if .attached_to == $u then "attached" elif ((.items // []) | index($u)) then "names"
                   elif .attached_kind == "item" then "item" elif .unit == $u then "unit" else "item" end),
        attached_to, updated}]' <<< "$json")
}

_wim_show_unit() {
  local id="$1" url="$2" json="$3" it r st pg note
  _wim_unit_docs "$id" "$json"; json="$REPLY"
  anfs_field id "$id"
  anfs_field kind unit
  anfs_field path "${U_PATH[$id]}"
  anfs_field url "$url"
  anfs_field state "${U_STATE[$id]}"
  anfs_field title "${U_OBJ[$id]}"
  _wim_show_dsm "$json"
  for it in ${ITEMS[@]+"${ITEMS[@]}"}; do
    [[ "${I_UNIT[$it]}" == "$id" ]] || continue
    _wim_progress_of "$it"
    anfs_entry items "$it" "${I_KIND[$it]}, ${I_STATE[$it]}$( [[ "$REPLY" == - ]] || printf ', %s' "$REPLY"): ${I_TITLE[$it]}"
  done
  # its feature catalog, in its order (wim feature list <unit> has every column)
  _wim_rows_load
  anfs_field catalog "${U_CATALOG[$id]:+$WM_SRC/${U_CATALOG[$id]}}"
  for r in ${ROWS[@]+"${ROWS[@]}"}; do
    [[ "${R_UNIT[$r]}" == "$id" ]] || continue
    _wim_row_state "$r"; st="$REPLY"
    _wim_row_progress "$r"; pg="$REPLY"; [[ "$pg" != - ]] || pg=""
    note="${R_ITEM[$r]}${st:+${R_ITEM[$r]:+, }$st}${pg:+, $pg}"
    anfs_entry --text "${R_N[$r]}. ${R_PRIO[$r]:+P${R_PRIO[$r]} }${R_FEATURE[$r]}" features "${R_SLUG[$r]}" "$note" \
      "priority=${R_PRIO[$r]}" "feature=${R_FEATURE[$r]}" "item=${R_ITEM[$r]}" "state=$st" "progress=$pg"
  done
  anfs_block body "$(jq -r '.body // ""' <<< "$json")"
  _wim_show_fields "$json" "type id title kind state unit" ""
  anfs_detail
}

# wim show <unit>#<slug>, a catalog's row with no item: its cells, what git says of its slug
_wim_show_row() {
  local r="$1" url="${2:-}" st pg note=""
  _wim_row_state "$r"; st="$REPLY"
  _wim_row_progress "$r"; pg="$REPLY"; [[ "$pg" != - ]] || pg=""
  anfs_field id "${R_SLUG[$r]}"
  anfs_field kind feature
  anfs_field path "$WM_SRC/${R_FILE[$r]}" "line ${R_LINE[$r]}, row ${R_N[$r]} of the unit's order"
  anfs_field url "$url"
  anfs_field state "$st"
  (( ${PG_MERGED[${R_SLUG[$r]}]:-0} == 0 )) || note="${PG_MERGED[${R_SLUG[$r]}]} merged"
  (( ${PG_OPEN[${R_SLUG[$r]}]:-0} == 0 )) || note="${note:+$note, }${PG_OPEN[${R_SLUG[$r]}]} on branches"
  anfs_field progress "$pg" "$note"
  anfs_field title "${R_FEATURE[$r]}"
  anfs_field unit "${R_UNIT[$r]}"
  anfs_field priority "${R_PRIO[$r]}"
  anfs_field merged "${PG_MERGED[${R_SLUG[$r]}]:-0}"
  anfs_field unmerged "${PG_OPEN[${R_SLUG[$r]}]:-0}"
  # shellcheck disable=SC2086
  anfs_items tags ${R_AREATAG[$r]:+"${R_AREATAG[$r]}"} ${R_DEFER[$r]:+deferred}
  _wim_show_commits "${R_SLUG[$r]}"
  anfs_block body "${R_WHAT[$r]}"
  anfs_detail
}

# --- features, units ------------------------------------------------------------------------------

# wim feature list [unit]: the units' feature catalogs as one table, a row per feature in the build
# order (FORMAT.md 2.7): ITEM UNIT RANK PRIORITY STATE PROGRESS FEATURE AREA; --json every key
_wim_cmd_feature() {
  local unit="${1:-}" r st pg rows=()
  _wim_source "${CLI_OPT[source]:-}"
  _wim_load
  [[ -z "$unit" || -n "${U_FILE[$unit]:-}" ]] || anfs_fail_next "$EX_NOTFOUND" "wim unit list" "$unit: no such unit"
  _wim_rows_load
  if [[ -n "$unit" && -z "${U_CATALOG[$unit]:-}" ]] && ! anfs_json_on; then
    anfs_info "$unit has no feature catalog (a ## Features section in its file, or its <unit>.features.md)"
  fi
  for r in ${ROWS[@]+"${ROWS[@]}"}; do
    [[ -z "$unit" || "${R_UNIT[$r]}" == "$unit" ]] || continue
    _wim_row_state "$r"; st="$REPLY"
    _wim_row_progress "$r"; pg="$REPLY"; [[ "$pg" != - ]] || pg=""
    rows+=("$(anfs_row "${R_ITEM[$r]}" "${R_UNIT[$r]}" "${R_N[$r]}" "${R_PRIO[$r]}" "$st" "$pg" "${R_FEATURE[$r]}" \
      "${R_AREA[$r]}" "${R_SLUG[$r]}" "${R_WHAT[$r]}" "${R_REF[$r]}" "$([[ -n "${R_DONE[$r]}" ]] && echo true || echo false)" \
      "$([[ -n "${R_DEFER[$r]}" ]] && echo true || echo false)" "${R_P[$r]}" "$WM_SRC/${R_FILE[$r]}" "${R_LINE[$r]}")")
  done
  if [[ ${#rows[@]} -gt 0 ]]; then printf '%s\n' "${rows[@]}" | anfs_table; else anfs_table < /dev/null; fi
}

# wim unit list [dir]: UNIT STATE ITEMS OPEN DONE OBJECTIVE; --at as a commit held them
_wim_cmd_unit_list() {
  local u id rows=()
  _wim_source "${1:-}"
  _wim_load
  local -A cn=() co=() cd=()
  for id in ${ITEMS[@]+"${ITEMS[@]}"}; do
    u="${I_UNIT[$id]}"
    [[ -n "$u" ]] || continue
    cn[$u]=$(( ${cn[$u]:-0} + 1 ))
    case "${I_STATE[$id]}" in done|dropped) cd[$u]=$(( ${cd[$u]:-0} + 1 )) ;; *) co[$u]=$(( ${co[$u]:-0} + 1 )) ;; esac
  done
  for u in ${UNITS[@]+"${UNITS[@]}"}; do
    rows+=("$(anfs_row "$u" "${U_STATE[$u]}" "${cn[$u]:-0}" "${co[$u]:-0}" "${cd[$u]:-0}" "${U_OBJ[$u]}" "${U_PATH[$u]}" "${U_URL[$u]}")")
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  printf '%s\n' "${rows[@]}" | anfs_table
}

# wim unit render [dir]: each unit's generated list of its items, rewritten where it changed (dsm
# record update, its text whole: --if the blob it was read at)
_wim_cmd_unit_render() {
  local u file changed=0 dry=${CLI_OPT[dry-run]:-false} lines
  _wim_source "${1:-}"
  _wim_load
  for u in ${UNITS[@]+"${UNITS[@]}"}; do
    file="$WM_TREE/${U_FILE[$u]}"
    _wim_unit_block "$u"; lines="$REPLY"
    if _wim_unit_current "$file" && [[ "$REPLY" == "$lines" ]]; then continue; fi
    changed=$(( changed + 1 ))
    if $dry; then anfs_item "${U_FILE[$u]}" "would update"; continue; fi
    _wim_unit_rewrite "$file" "$lines" | _wim_dsm record update "$u" ${WM_SARGS[@]+"${WM_SARGS[@]}"} --from - ${U_BLOB[$u]:+--if "${U_BLOB[$u]}"} >/dev/null
    anfs_item "${U_FILE[$u]}" updated
  done
  [[ $changed -gt 0 ]] || anfs_info "every unit's list of items is up to date"
}

# --- count, decision list -------------------------------------------------------------------------

# wim count --repo id... [--limit n]: per store, the items waiting on the person (needs: person,
# not done or dropped): {repo, store, waiting: {count, rows}}, a store that cannot be read {repo,
# error}
_wim_cmd_count() {
  local limit="${CLI_OPT[limit]:-5}" repo one rows="" err
  local -a repos=()
  [[ "$limit" =~ ^[0-9]+$ ]] || cli_usage_err "--limit: a number of rows (0: none)"
  [[ -n "${CLI_OPT[repo]:-}" ]] || cli_usage_err "--repo: the stores to count (a wsm repository id each; repeat it)"
  mapfile -t repos <<< "${CLI_OPT[repo]}"
  _wim_tmpdir
  for repo in "${repos[@]}"; do
    err="$WM_TMP/count.err"
    if one=$(dsm record list --repo "$repo" --type items --where needs=person --keys title,state,created,priority,unit,needs --json 2>"$err"); then
      one=$(jq -c --arg repo "$repo" --argjson limit "$limit" '
        map(select((.fields.state // "") as $s | ["done", "dropped"] | index($s) | not)) as $w
        | {repo: $repo, store: ((.[0].store) // null),
           waiting: {count: ($w | length),
             rows: ($w | sort_by(.fields.created // "", (.fields.priority | if type == "number" then . elif (tostring | test("^[0-9]$")) then tonumber else 9 end), .id)
               | map({id, title: (.fields.title // .title), created: .fields.created, priority: .fields.priority, unit: .fields.unit}) | .[:$limit])}}' <<< "$one")
    else
      one=$(jq -nc --arg repo "$repo" --arg e "$(grep -v '^$' "$err" | head -1)" '{repo: $repo, error: ($e | if . == "" then "could not be read" else . end)}')
    fi
    rows+="${rows:+,}$one"
  done
  if anfs_json_on; then printf '[%s]\n' "$rows"; return 0; fi
  jq -r --arg us "$US" '.[] | [.repo, (.error // ""), (.waiting.count // "" | tostring)] | join($us)' <<< "[$rows]" |
    anfs_table "STORE ERROR WAITING" "repo error waiting"
}

# Every unit's decision (### D<n>. under ## Decisions, FORMAT.md 3), newest first (then by name),
# into DECS (refs: <unit's file>#d<n>) and per ref DEC_DATE DEC_STATUS (superseded when a later
# one supersedes it, else accepted) DEC_UNIT DEC_TITLE DEC_PATH (the file, relative) DEC_BY
# DEC_SUP DEC_SUPBY DEC_ID (D<n>) DEC_LINE
_wim_decisions() {
  local rel n title date by sup ln u key
  local -a rows=() files=()
  local -A unit_of=()
  DECS=()
  declare -gA DEC_DATE=() DEC_STATUS=() DEC_UNIT=() DEC_TITLE=() DEC_PATH=() DEC_BY=() DEC_SUP=() DEC_SUPBY=() DEC_ID=() DEC_LINE=()
  for u in ${UNITS[@]+"${UNITS[@]}"}; do files+=("$WM_TREE/${U_FILE[$u]}"); unit_of[${U_FILE[$u]}]="$u"; done
  [[ ${#files[@]} -gt 0 ]] || return 0
  while IFS="$US" read -r rel ln n title date by sup; do
    rel="${rel#"$WM_TREE"/}"
    u="${unit_of[$rel]:-}"
    key="$rel#d$n"
    DEC_DATE[$key]="$date" DEC_UNIT[$key]="$u" DEC_TITLE[$key]="$title" DEC_PATH[$key]="$rel"
    DEC_BY[$key]="$by" DEC_SUP[$key]="${sup:+$rel#d$sup}" DEC_SUPBY[$key]="" DEC_ID[$key]="D$n" DEC_LINE[$key]="$ln"
    DEC_STATUS[$key]=accepted
    rows+=("${date:-0000-00-00}$US$key")
  done < <(awk -v US="$US" "$_WIM_AWK_DECISIONS" "${files[@]}")
  for key in "${!DEC_ID[@]}"; do
    sup="${DEC_SUP[$key]}"
    [[ -n "$sup" && -n "${DEC_ID[$sup]:-}" ]] || continue
    DEC_STATUS[$sup]=superseded
    DEC_SUPBY[$sup]+="${DEC_SUPBY[$sup]:+ }$key"
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  mapfile -t DECS < <(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t"$US" -k1,1r -k2,2V | awk -F"$US" '{ print $2 }')
}

# wim decision list [dir]: every unit's D<n>, newest first: DECISION DATE STATUS UNIT TITLE; --json
# adds ref, kind (unit), path, line, by, supersedes, superseded_by
_wim_cmd_decision() {
  local k rows=()
  _wim_source "${1:-}"
  _wim_load
  _wim_decisions
  for k in ${DECS[@]+"${DECS[@]}"}; do
    rows+=("$(anfs_row "${DEC_ID[$k]}" "${DEC_DATE[$k]}" "${DEC_STATUS[$k]}" "${DEC_UNIT[$k]}" "${DEC_TITLE[$k]}" \
      "$k" unit "${DEC_PATH[$k]}" "${DEC_LINE[$k]}" "${DEC_BY[$k]}" "${DEC_SUP[$k]}" "${DEC_SUPBY[$k]}")")
  done
  if [[ ${#rows[@]} -gt 0 ]]; then printf '%s\n' "${rows[@]}" | anfs_table; else anfs_table < /dev/null; fi
}
