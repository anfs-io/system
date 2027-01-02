#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's index capability (beret, 1z8u88k7lm): a record of a kind whose schema names index (a
# unit: capabilities.index, its type and by field) holds the generated list of the records naming it
# (between the dsm:items markers), rewritten where it changed (dsm document render, and every write
# that changes a list).

# The items of unit <u>, open first (ready, draft), then done and dropped, each by created then
# old name then id; their lines into REPLY (newline-separated, no end newline). Every unit's at
# once, on the first call after _itm_load (one sort, not one pass over the items a unit: a store
# of 20k items in 1k units)
_itm_unit_block() {
  [[ -n "${IM_UBLOCKS_DONE:-}" ]] || _itm_unit_blocks
  REPLY="${IM_UBLOCK[$1]:-}"
}

# Every unit's generated list, into IM_UBLOCK[unit] (_itm_unit_block's lines)
_itm_unit_blocks() {
  local id st rank u line v
  local -a rows=()
  declare -gA IM_UBLOCK=()
  IM_UBLOCKS_DONE=1
  _itm_schema
  for id in "${IT_IDS[@]}"; do
    [[ -n "${IT_UNIT[$id]}" ]] || continue
    st="${IT_STATE[$id]}"
    # by the state's category: what can start (the queue's state) first, then the open and active,
    # the done, the dropped, a state of none
    if [[ -n "$st" && "$st" == "$IM_QUEUE" ]]; then rank=1
    else case "${IM_CATEGORY[${st:-?}]:-}" in open|active) rank=2 ;; done) rank=3 ;; dropped) rank=4 ;; *) rank=5 ;; esac
    fi
    # (the unit and its items beside each other in records/, FORMAT.md 1: the link its file's name)
    line="- [$id](${IT_FILE[$id]##*/}) ${IT_KIND[$id]:-?}, ${st:-?}: ${IT_TITLE[$id]}"
    rows+=("${IT_UNIT[$id]}$US$rank$US${IT_CREATED[$id]:-9999}$US$US$id$US$line")
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  # each unit's lines joined, made into assignments by awk (not a read a line)
  local code
  # shellcheck disable=SC2016
  code=$(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -t"$US" -k1,1 -k2,2n -k3,3 -k4,4V -k5,5 | awk -F"$US" '
    function q(s) { gsub(/\047/, "\047\\\047\047", s); return "\047" s "\047" }
    { if (!($1 in b)) { o[++n] = $1; b[$1] = $6 } else b[$1] = b[$1] "\n" $6 }
    END { for (k = 1; k <= n; k++) print "IM_UBLOCK[" q(o[k]) "]=" q(b[o[k]]) }')
  eval "$code"
}

# The unit file <path>'s text with its generated list replaced by <lines> (an ## Items section
# added at the end when it has none), on stdout
_itm_unit_rewrite() {
  local file="$1" lines="$2"
  IM_L="$lines" awk -v B="$IM_ITEMS_BEGIN" -v E="$IM_ITEMS_END" '
    BEGIN { L = ENVIRON["IM_L"] }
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

# The text of each <file>'s generated list, as _itm_unit_current says it, into IM_UCUR[file]
# (none: no key), from one awk
_itm_unit_currents() {
  local code
  declare -gA IM_UCUR=()
  [[ $# -gt 0 ]] || return 0
  # shellcheck disable=SC2016
  code=$(awk -v B="$IM_ITEMS_BEGIN" -v E="$IM_ITEMS_END" '
    function q(s) { gsub(/\047/, "\047\\\047\047", s); return "\047" s "\047" }
    function done() { if (f != "" && found) { sub(/\n+$/, "", out); print "IM_UCUR[" q(f) "]=" q(out) } }
    FNR == 1 { done(); f = FILENAME; on = 0; found = 0; out = "" }
    $0 == B { on = 1; found = 1; next } $0 == E { on = 0; next } on { out = out $0 "\n" }
    END { done() }' "$@" 2>/dev/null) || true
  eval "$code"
}

# The text of a file's generated list (the lines between its markers), into REPLY; 1 when it has
# none
_itm_unit_current() {
  local out
  out=$(awk -v B="$IM_ITEMS_BEGIN" -v E="$IM_ITEMS_END" '
    $0 == B { on = 1; found = 1; next } $0 == E { on = 0; next } on { print }
    END { exit !found }' "$1") || return 1
  REPLY="$out"
}

# wim render [dir]: each unit's generated list of its items, rewritten where it changed (dsm
# record update, its body: --if the blob it was read at)
_itm_cmd_unit_render() {
  local u file changed=0 dry=${CLI_OPT[dry-run]:-false} lines
  _itm_source "${1:-}"
  _itm_load
  for u in "${UT_IDS[@]}"; do
    file="$IM_TREE/${UT_FILE[$u]}"
    _itm_unit_block "$u"; lines="$REPLY"
    if _itm_unit_current "$file" && [[ "$REPLY" == "$lines" ]]; then continue; fi
    changed=$(( changed + 1 ))
    if $dry; then anfs_item "${UT_FILE[$u]}" "would update"; continue; fi
    _itm_unit_rewrite "$file" "$lines" | _itm_body_of | _itm_dsm record update "$u" "${IM_SARGS[@]}" --body-from - ${UT_BLOB[$u]:+--if "${UT_BLOB[$u]}"} >/dev/null
    anfs_item "${UT_FILE[$u]}" updated
  done
  [[ $changed -gt 0 ]] || anfs_info "every unit's list of items is up to date"
}

# The lists of units <unit>... rewritten where they changed, read again from what was written
# (the store read again); their files into W_UNITS
_itm_units_render() {
  local u lines file
  local -A seen=()
  [[ $# -gt 0 ]] || return 0
  # read again: the version it was read at is gone (the write moved it)
  IM_LOADED="" IM_KNOWN_VER="" IM_KNOWN_SRC=""
  _itm_load
  for u in "$@"; do
    [[ -n "$u" && -z "${seen[$u]:-}" && -n "${UT_FILE[$u]:-}" ]] || continue
    seen[$u]=1
    file="$IM_TREE/${UT_FILE[$u]}"
    _itm_unit_block "$u"; lines="$REPLY"
    if _itm_unit_current "$file" && [[ "$REPLY" == "$lines" ]]; then continue; fi
    _itm_unit_rewrite "$file" "$lines" | _itm_body_of | _itm_dsm record update "$u" "${IM_SARGS[@]}" --body-from - ${UT_BLOB[$u]:+--if "${UT_BLOB[$u]}"} >/dev/null
    W_UNITS+=("${UT_FILE[$u]}")
  done
}
