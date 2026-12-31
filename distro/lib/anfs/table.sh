#!/usr/bin/env bash
# anfs: lists — one table for every tool, and its --json form
#
# A tool adds rows and names the columns; this decides how they are printed:
#
#   on a terminal   headers, then the rows, columns aligned
#   piped           the rows, tab-separated, no header
#   --json          a JSON array of objects, one per row
#
#   {
#     anfs_row "$id" "$dir" "$note"
#     ...
#   } | anfs_table "ID DIR NOTE" "id dir note"
#
#   anfs_row    <field>...                 one row, to stdout
#   anfs_table                             rows on stdin, in the columns the running command
#                                          declared (cli_cmd --table, cli.sh), with its list
#                                          flags applied (LISTS, below)
#   anfs_table  "<HEADERS>" "<json keys>"  rows on stdin; both lists space-separated, one per
#                                          field. Only for a command that prints more than one
#                                          table (a status screen): it takes no list flags
#   anfs_rows_json [key...]                a record's JSON a line (an object, or an array of them)
#                                          on stdin: a row each, the running list's keys in its
#                                          order (its --table's; --quire: Quire's, which a tool
#                                          never writes down), for a list whose records are JSON:
#                                          a key absent or null empty, a list's items space-
#                                          separated, a {} key's value and any map as JSON, a
#                                          newline, tab or US a blank. With keys, a line may go on
#                                          after its JSON with a value a key, US-separated, as a
#                                          row's field (what the tool derives over the record's
#                                          own). Pipe it to anfs_table
#   anfs_rows_sql <json>                   the SQL (SQLite's) of anfs_rows_json's row, for a command
#                                          whose records are JSON in a query: into REPLY, a select
#                                          list, a column each of the running list's keys in its
#                                          order, from the JSON text <json> (a column, an
#                                          expression): the same cells, for a query whose rows its
#                                          caller prints US-separated (dsm record list --sql)
#   anfs_sorted                            rows with a sort key as their first field: sorted by it
#                                          (stable), the key dropped. A list by name whose first
#                                          column is <org>/<name> keeps a name's rows together
#   anfs_result <key> <value>...           with --json, one line {"result":{...}} (what an action
#                                          did; units/cli/09; in a list or a detail view, declared
#                                          --detail text, the object alone); else nothing. Typed by the key's
#                                          end: key? a boolean (true/false, yes/no, 1/0), key# a
#                                          number, key[] a list (its items one per line); else a
#                                          string. Empty is null (a list: []). A wrong value: 70
#   anfs_json_on                           true when --json was given (cli.sh sets ANFS_JSON)
#   anfs_list_match <row>                  true when the row passes the running list's patterns
#                                          and filters: for a list whose --json is not the
#                                          table's (the records as written: event ls)
#   anfs_list_filtering                    true when the running list was given a pattern or a
#                                          filter
#   anfs_list_completing                   true while completion runs the list for its values
#                                          (cli.sh): a slow list may skip slow work
#   anfs_list_paging                       true when the running list was given --limit, --after
#                                          or --offset
#   anfs_list_filters                      the running list's patterns and filters, parsed, for a
#                                          command that says them in its own query (an index's
#                                          WHERE, the same meaning): one entry each in ANFS_LF_KEY
#                                          (the key), ANFS_LF_IDX (its column's index), ANFS_LF_LIST
#                                          (true: a list key, its items each) and ANFS_LF_VALUES
#                                          (its values, globs: any plain one and no !<glob>
#                                          one, US-separated; a meta.<name> key's index is past
#                                          the columns: no index has it); flags AND. The
#                                          patterns are an entry of the first column's
#   anfs_list_filtered                     the command applied the list's patterns and filters
#                                          itself (an index's WHERE): anfs_table does not again
#   anfs_list_paged [<next cursor> [<total>]]
#                                          the command applied the filters, --after or --offset and
#                                          --limit itself (an index's WHERE, LIMIT and OFFSET):
#                                          anfs_table neither filters nor pages, and says the next
#                                          cursor and the total given (the rows the filters match)
#   anfs_list_cursor <value>...            a cursor into REPLY: the row's values of the list's
#                                          order (--sort's keys, else _ANFS_LIST_ORDER's), then its
#                                          first column's
#   anfs_list_cursor_read                  --after's cursor into ANFS_CURSOR (those values); a
#                                          usage error (64) when it is no cursor of this list and
#                                          order
#   anfs_list_page_json <array>            a command's own JSON array of the rows, as anfs_table
#                                          prints a list: the array, or paged the page's object
#
# A row is its fields joined by $ANFS_US (0x1f): unlike a tab, bash's `read` does not fold empty
# fields away around it, so any field may be empty.
#
# Cells read the same on a terminal and piped: an empty field is `-`, a path at or under $HOME
# starts with `~`. JSON has the raw values: the whole path, null for an empty field, and a string
# for everything else. A key ending in [] is a list: its field holds the items separated by
# spaces, shown as they are and given as an array in JSON ("provides[]" -> "provides": ["a","b"]).
# A key ending in # is a number in JSON ("ahead#" -> "ahead": 2), in ? a boolean (true, yes, 1;
# false, no, 0), as anfs_result and detail.sh type theirs, in {} JSON as written, an object or a list
# (of maps: Quire's verified; the field holds it compact, given as it is: "ui{}" -> "ui": {"home":
# true}; a JSON string too, a flow map as a store's index keeps it, its text); a value that is not
# one is exit 70.
# The key is its name without the mark everywhere else (--ahead=, --sort=ahead, --columns=ahead).
#
# LISTS. A command whose output is one table declares it (cli_cmd --table "HEADER:key ...") and
# calls anfs_table bare. The rows are then, in this order:
#   kept in the cache completion reads, when no pattern and no filter was given: as received, one
#     per line, in ${XDG_CACHE_HOME:-~/.cache}/anfs/lists/<tool>/<command, spaces as _>.tsv (600;
#     never under bats outside the test's directories; _ANFS_TABLE_NOCACHE=1: not at all, as a
#     follow that prints a few rows at a time)
#   filtered: the patterns (CLI_PATTERNS) against the first column, any of them; then each
#     --<key> filter (CLI_FILTER), all of them. Globs, case-insensitive, against a field's value or
#     its cell (- for empty, ~ for HOME), a list key's items each; a glob with no / against a
#     <org>/<name> value's name too (deb* is anfs/debian-13). A comma list is any of its plain globs
#     and none of its !<glob> ones (anfs-2fev4; \! a literal !; a flag of ! ones only keeps every
#     row matching none); a glob ending in / is everything under it (rws/ is rws/*). A meta.<name>
#     filter (a list that declares meta{}) matches the row's meta.<name>, one jq for every row
#   sorted by --sort (CLI_SORT: k1,-k2; sort -V, -f, stable), else left in the command's order;
#     without --sort on the line, CLI_SORT is the list's setting's (<PREFIX>_<COMMAND>_SORT:
#     cli.sh's A LIST'S SETTINGS), and CLI_SORT_FROM its name
#   paged by --after or --offset, and --limit (CLI_AFTER, CLI_OFFSET, CLI_LIMIT; PAGES, below)
#   cut to --columns (CLI_COLUMNS, or the list's setting's but under --json), in that order: a key
#     with no header is headed KEY then
# then printed in the form below. A command may read CLI_PATTERNS and CLI_FILTER to skip work it
# need not do, but need not: what it prints is filtered here either way. One that applies them
# itself (an index's WHERE) says so (anfs_list_filtered, anfs_list_paged), and they are not
# applied again.
#
# PAGES (anfs-2osq0: as SQL pages). A list is all its rows: there is no default limit. A client
# pages it: --limit N, the first N rows (after the filters and the sort); --after CURSOR, the rows
# after the one the cursor names, or --offset N, the rows after the first N (a page by its number:
# the uis'; agents and scripts keep the cursor; not both). A cursor is opaque to the client (hex): the tool, the command,
# the list's order and the row's values of it, then its first column's (its id), so a page is
# stable while rows come and go before it. The order is --sort's keys or its setting's (paged, a tie is broken by
# the first column), else _ANFS_LIST_ORDER, the key the command gives its rows in (ascending, byte
# order: an index's ORDER BY), else the command's own (the cursor's row is found by its first
# column; a usage error when it is gone). A cursor of another list or order is a usage error.
# Paged, --json is an object: {"rows": [...], "total": N, "offset": N, "next_cursor": "..."}: total
# the rows the filters match (every page's), offset the rows before this page (not with --after),
# next_cursor only when there are more; else the rows as ever, and the next page's flag on stderr
# (next: ... --after CURSOR, or --offset N when the page was by offset).
#
# THE RULE: a tool that reads another tool's list reads it with --json. Keys may be added to a
# list; renaming or removing one breaks its readers. The piped form is for a person's own pipes,
# and no tool depends on it.
#
# On a terminal, and unless NO_COLOR is set, a STATUS cell that needs a person's attention is
# colored (_anfs_tone, the one map of 06-ux-review's C2): red for what failed (failed, invalid,
# missing, rejected, dirty), yellow for what needs attention (outdated, stale, partial,
# unpushed, pending, blocked, no upstream, detached, gone, orphan, warn); what is fine is not coloured.
# On a terminal a list fits its width: the flexible column (the last, or _ANFS_TABLE_FLEX) is cut
# with …; and an empty list says so on stderr ("ppm: no packages"; _ANFS_TABLE_EMPTY,
# _ANFS_TABLE_EMPTY_NEXT). Piped and --json: neither.
# A list may give its own, _ANFS_TABLE_TONES (iso ls: green verified, dim missing).
# Piped and --json are never colored.
#
# _ANFS_TABLE=aligned|tsv|json forces a form; colour in the aligned form is log.sh's anfs_color_on
# (a terminal; NO_COLOR, CLICOLOR=0 off; CLICOLOR_FORCE=1 on: tests).
#
# Like everything in lib/anfs/ but bash.sh: functions only, no tool's code, the bash floor (5.2).
# A bare anfs_table needs cli.sh (the declaration).

ANFS_US=$'\x1f'

anfs_rows_json() {
  local name="${CLI_COMMAND:-}"
  [[ -n "$name" && -n "${CLI_TABLE[$name]:-}" ]] ||
    { echo "${CLI_TOOL:-anfs}: anfs_rows_json: ${name:-this command} declares no --table" >&2; return 70; }
  jq -rR --arg keys "${CLI_TABLE_KEYS[$name]}" --arg types "${CLI_TABLE_TYPES[$name]:-}" --arg own "$*" '
    ($keys | split(" ") | map(select(. != "") | rtrimstr("[]"))) as $ks
    | ($types | split(" ") | map(select(endswith("{}")) | {(rtrimstr("{}")): true}) | add // {}) as $obj
    | ($own | split(" ") | map(select(. != ""))) as $os
    | def cell: if contains("\n") or contains("\t") or contains("\r") or contains("\u001f") then gsub("[\n\t\r\u001f]"; " ") else . end;
    select(. != "") | split("\u001f") as $f
    | ($f[0] | fromjson) as $j
    | (if ($j | type) == "array" then $j[] else $j end)
    | . as $o | ($f[1:] as $vs | [range(0; [($os | length), ($vs | length)] | min) | {($os[.]): $vs[.]}] | add // {}) as $w
    | [$ks[] as $b
       | if $w[$b] != null then $w[$b]
         else $o[$b] as $v
         | if $v == null then ""
           elif $obj[$b] or ($v | type) == "object" then $v | tojson
           elif ($v | type) == "array" then $v | map(if type == "string" then . else tojson end) | join(" ")
           else $v | tostring end end
       | cell]
    | join("\u001f")'
}

anfs_rows_sql() {
  local name="${CLI_COMMAND:-}" j="$1" k p out=""
  [[ -n "$name" && -n "${CLI_TABLE[$name]:-}" ]] ||
    { echo "${CLI_TOOL:-anfs}: anfs_rows_sql: ${name:-this command} declares no --table" >&2; return 70; }
  for k in ${CLI_TABLE_KEYS[$name]}; do
    k="${k%\[\]}" p="'\$.\"$k\"'"
    if [[ " ${CLI_TABLE_TYPES[$name]:-} " == *" $k{} "* ]]; then
      out+="${out:+, }CASE json_type($j, $p) WHEN 'object' THEN json_extract($j, $p) WHEN 'array' THEN json_extract($j, $p)"
      out+=" WHEN 'text' THEN json_quote(json_extract($j, $p)) ELSE '' END"
      continue
    fi
    out+="${out:+, }replace(replace(replace(CASE json_type($j, $p) WHEN 'null' THEN '' WHEN 'true' THEN 'true' WHEN 'false' THEN 'false'"
    out+=" WHEN 'object' THEN json_extract($j, $p) WHEN 'array' THEN coalesce((SELECT group_concat(CASE a.type WHEN 'true' THEN 'true'"
    out+=" WHEN 'false' THEN 'false' WHEN 'null' THEN 'null' WHEN 'object' THEN a.value WHEN 'array' THEN a.value"
    out+=" ELSE CAST(a.value AS TEXT) END, ' ') FROM json_each($j, $p) a), '')"
    out+=" ELSE coalesce(CAST(json_extract($j, $p) AS TEXT), '') END, char(10), ' '), char(9), ' '), char(13), ' ')"
  done
  REPLY="$out"
}

anfs_json_on() {
  case "${ANFS_JSON:-}" in ""|0|false|no|off) return 1 ;; *) return 0 ;; esac
}

anfs_row() {
  local IFS="$ANFS_US"
  printf '%s\n' "$*"
}

# A JSON string for <text>, quotes included
_anfs_json_str() {
  local REPLY
  _anfs_json_q "$1"
  printf '%s' "$REPLY"
}

# The same into REPLY, with no fork (_anfs_json_str leaves the caller's REPLY): for a caller that
# builds JSON a field at a time
_anfs_json_q() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\n'/\\n}"
  REPLY="\"$s\""
}

# The SGR color of a status cell, or nothing. _ANFS_TABLE_TONES, "status=SGR ...", is a list's
# own (lib/anfs/iso.sh's), looked at first; a _ in a status there is a space ("on_disk=32").
_anfs_tone() {
  local t
  for t in ${_ANFS_TABLE_TONES:-}; do
    [[ "${t%=*}" != "${1// /_}" ]] || { REPLY="${t##*=}"; return 0; }
  done
  # the one map (06-ux-review, C2): red fails, yellow needs attention; what is fine is not
  # coloured. A compound state ("dirty, unpushed", "running, orphan") by its first word
  case "${1%%,*}" in
    failed|invalid|missing|"missing src"|rejected|dirty|fail) REPLY=31 ;;
    outdated|stale|partial|unpushed|pending|blocked|"no upstream"|detached|gone|orphan|warn) REPLY=33 ;;
    *) REPLY="" ;;
  esac
}

# The terminal's width for a list, in REPLY: _ANFS_TABLE_WIDTH (tests), COLUMNS, tput's; 0 when
# none is known (nothing is cut)
_anfs_table_width() {
  local w="${_ANFS_TABLE_WIDTH:-${COLUMNS:-}}"
  [[ "$w" =~ ^[0-9]+$ ]] || { [[ -t 1 ]] && w=$(tput cols 2>/dev/null); } || w=""
  [[ "$w" =~ ^[0-9]+$ ]] || w=0
  REPLY="$w"
}

# What an empty list says on a terminal (L4), on stderr: "<tool>: no <kind>s" (or "... match"),
# the kind the first header's; _ANFS_TABLE_EMPTY says it instead, _ANFS_TABLE_EMPTY_NEXT adds the
# next: line
_anfs_table_empty() {
  local kind="${1,,}" msg
  case "$kind" in
    *y) kind="${kind%y}ies" ;;
    *s) ;;
    *) kind+=s ;;
  esac
  msg="${_ANFS_TABLE_EMPTY:-no $kind}"
  [[ -n "${_ANFS_TABLE_EMPTY:-}" ]] || ! anfs_list_filtering 2>/dev/null || msg+=" match"
  printf '%s: %s\n' "${CLI_TOOL:-anfs}" "$msg" >&2
  if [[ -n "${_ANFS_TABLE_EMPTY_NEXT:-}" ]]; then
    if declare -F anfs_next >/dev/null; then anfs_next --err "$_ANFS_TABLE_EMPTY_NEXT"
    else printf 'next: %s\n' "$_ANFS_TABLE_EMPTY_NEXT" >&2
    fi
  fi
}

# A cell as a person reads it
_anfs_cell() {
  case "$1" in
    "") REPLY=- ;;
    "$HOME") REPLY="~" ;;
    "$HOME"/*) REPLY="~/${1#"$HOME"/}" ;;
    *) REPLY="$1" ;;
  esac
}

# The JSON form's awk: rows on stdin (fields split on ANFS_US), keys and types (string, list,
# number, bool, object) one a line in ANFS_TABLE_KEYS_ and ANFS_TABLE_TYPES_; a value not of its
# type is said on stderr as _anfs_table_err says it (ANFS_TABLE_TOOL_), and exit 70
# shellcheck disable=SC2016
_ANFS_TABLE_AWK_JSON='
function js(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s); gsub(/\r/, "\\r", s); return "\"" s "\"" }
function bad(m) { printf "\n" ; print ENVIRON["ANFS_TABLE_TOOL_"] ": anfs_table: " m > "/dev/stderr"; err = 1; exit 70 }
BEGIN {
  nk = split(ENVIRON["ANFS_TABLE_KEYS_"], key, "\n") - 1; split(ENVIRON["ANFS_TABLE_TYPES_"], type, "\n")
  for (j = 1; j <= nk; j++) qk[j] = js(key[j]) ":"
  printf "%s[", ENVIRON["ANFS_TABLE_PRE_"]; nr = 0
}
{
  printf "%s{", (nr++ ? "," : "")
  for (j = 1; j <= nk; j++) {
    v = (j <= NF ? $j : ""); t = type[j]
    if (t == "list") {
      n = split(v, it, /[ \t]+/); l = ""; m = 0
      for (k = 1; k <= n; k++) if (it[k] != "") l = l (m++ ? "," : "") js(it[k])
      v = "[" l "]"
    } else if (v == "") v = "null"
    else if (t == "number") { if (v !~ /^-?(0|[1-9][0-9]*)([.][0-9]+)?$/) bad(key[j] "# is a number, not '"'"'" v "'"'"'") }
    else if (t == "object") { if (v !~ /^([{].*[}]|\[.*\]|".*")$/) bad(key[j] "{} is JSON, a map or a list, not '"'"'" v "'"'"'") }
    else if (t == "bool") {
      b = tolower(v)
      if (b == "true" || b == "yes" || b == "1") v = "true"
      else if (b == "false" || b == "no" || b == "0") v = "false"
      else bad(key[j] "? is true or false, not '"'"'" v "'"'"'")
    } else v = js(v)
    printf "%s%s%s", (j > 1 ? "," : ""), qk[j], v
  }
  printf "}"
}
END { if (!err) print "]" ENVIRON["ANFS_TABLE_POST_"] }
'

anfs_table() {
  local -a heads keys rows f widths items
  local form="${_ANFS_TABLE:-}" i j k row line n cell pad color="" status=-1 paged=false
  if [[ $# -eq 0 ]]; then
    _anfs_list_rows || return
    ! anfs_list_paging || paged=true
  else
    read -ra heads <<< "$1"
    read -ra keys <<< "$2"
    mapfile -t rows
  fi
  n=${#heads[@]}
  if [[ -z "$form" ]]; then
    if anfs_json_on; then form=json
    elif [[ -t 1 ]]; then form=aligned
    else form=tsv
    fi
  fi

  # a key's JSON type by its end: [] a list, # a number, ? a boolean; else a string. Declared
  # (CLI_TABLE_TYPES: the keys are names here), or on the key given (anfs_table "<H>" "<keys>")
  local -a jt=()
  local typed=" "
  if [[ $# -eq 0 && -n "${CLI_COMMAND:-}" ]] && declare -p CLI_TABLE_TYPES &>/dev/null; then
    typed=" ${CLI_TABLE_TYPES[$CLI_COMMAND]:-} "
  fi
  for j in "${!keys[@]}"; do
    case "${keys[$j]}" in
      *"[]") jt[j]=list ;;
      *'#') jt[j]=number keys[j]="${keys[$j]%?}" ;;
      *'?') jt[j]=bool keys[j]="${keys[$j]%?}" ;;
      *'{}') jt[j]=object keys[j]="${keys[$j]%\{\}}" ;;
      *) if [[ "$typed" == *" ${keys[$j]}#"* ]]; then jt[j]=number
         elif [[ "$typed" == *" ${keys[$j]}?"* ]]; then jt[j]=bool
         elif [[ "$typed" == *" ${keys[$j]}{}"* ]]; then jt[j]=object
         else jt[j]=string
         fi ;;
    esac
  done

  if [[ "$form" == json ]]; then
    # one awk for every row (a long list is thousands of fields): the same JSON the types say;
    # paged, inside the page's object
    local ks="" ts="" pre="" post=""
    if $paged; then
      _anfs_list_page_post
      pre='{"rows":' post="$REPLY"
    fi
    [[ ${#rows[@]} -gt 0 ]] || { printf '%s[]%s\n' "$pre" "$post"; return 0; }
    for j in "${!keys[@]}"; do ks+="${keys[$j]%\[\]}"$'\n' ts+="${jt[$j]}"$'\n'; done
    printf '%s\n' "${rows[@]}" | ANFS_TABLE_KEYS_="$ks" ANFS_TABLE_TYPES_="$ts" \
      ANFS_TABLE_PRE_="$pre" ANFS_TABLE_POST_="$post" \
      ANFS_TABLE_TOOL_="${CLI_TOOL:-${0##*/}}" LC_ALL=C awk -v FS="$ANFS_US" "$_ANFS_TABLE_AWK_JSON" || exit 70
    return 0
  fi
  ! $paged || _anfs_list_next_said
  if [[ ${#rows[@]} -eq 0 ]]; then
    [[ "$form" != aligned || $# -ne 0 ]] || _anfs_table_empty "${heads[0]:-row}"
    return 0
  fi

  if [[ "$form" == tsv ]]; then
    # one awk for every row: each cell as _anfs_cell shows it (- for empty, ~ for HOME)
    # shellcheck disable=SC2016
    printf '%s\n' "${rows[@]}" | ANFS_TABLE_HOME_="$HOME" LC_ALL=C awk -v FS="$ANFS_US" -v n="$n" '
      BEGIN { h = ENVIRON["ANFS_TABLE_HOME_"]; hl = length(h) }
      { line = ""
        for (j = 1; j <= n; j++) {
          c = (j <= NF ? $j : "")
          if (c == "") c = "-"
          else if (c == h) c = "~"
          else if (hl && substr(c, 1, hl + 1) == h "/") c = "~" substr(c, hl + 1)
          line = line (j > 1 ? "\t" : "") c
        }
        print line }'
    return 0
  fi

  # Aligned: the widest cell of each column, headers included; the last column is not padded.
  # A color goes on after the padding, so it does not count toward a width.
  if declare -F anfs_color_on >/dev/null; then anfs_color_on 1 && color=1
  elif [[ -z "${NO_COLOR+x}" && -t 1 ]]; then color=1
  fi
  if [[ -n "$color" ]]; then
    for (( j = 0; j < n; j++ )); do [[ "${heads[$j]}" != STATUS ]] || status=$j; done
  fi
  local -a cells=()
  for (( j = 0; j < n; j++ )); do widths[j]=${#heads[$j]}; done
  for row in "${rows[@]}"; do
    IFS="$ANFS_US" read -ra f <<< "$row" || true
    for (( j = 0; j < n; j++ )); do
      _anfs_cell "${f[$j]:-}"
      cells+=("$REPLY")
      (( ${#REPLY} <= widths[j] )) || widths[j]=${#REPLY}
    done
  done
  # Fit the terminal (L2): when the rows are wider, the flexible column (_ANFS_TABLE_FLEX, a
  # header; else the last, unless it is the first or STATUS) is cut, with …. Only aligned, only
  # with a width known
  local flex=-1 total=0 avail
  _anfs_table_width
  if (( REPLY > 0 && n > 1 )); then
    for (( j = 0; j < n; j++ )); do total=$(( total + widths[j] + (j < n - 1 ? 2 : 0) )); done
    if (( total > REPLY )); then
      for (( j = 0; j < n; j++ )); do [[ "${heads[$j]}" != "${_ANFS_TABLE_FLEX:-}" ]] || flex=$j; done
      (( flex >= 0 )) || [[ "${heads[n-1]}" == STATUS ]] || flex=$((n - 1))
      if (( flex > 0 )); then
        avail=$(( widths[flex] - (total - REPLY) ))
        (( avail >= ${#heads[$flex]} && avail >= 8 )) || avail=$(( ${#heads[$flex]} > 8 ? ${#heads[$flex]} : 8 ))
        if (( avail < widths[flex] )); then
          for (( i = 0; i < ${#rows[@]}; i++ )); do
            cell="${cells[$(( i * n + flex ))]}"
            (( ${#cell} <= avail )) || cells[$(( i * n + flex ))]="${cell:0:avail-1}…"
          done
          widths[flex]=$avail
        fi
      fi
    fi
  fi
  for (( i = -1; i < ${#rows[@]}; i++ )); do
    line=""
    for (( j = 0; j < n; j++ )); do
      if (( i < 0 )); then cell="${heads[$j]}"; else cell="${cells[$(( i * n + j ))]}"; fi
      pad=""
      (( j == n - 1 )) || printf -v pad '%*s  ' "$(( widths[j] - ${#cell} ))" ""
      if (( i >= 0 && j == status )); then
        _anfs_tone "$cell"
        [[ -z "$REPLY" ]] || cell=$'\033['"${REPLY}m$cell"$'\033[0m'
      fi
      line+="$cell$pad"
    done
    printf '%s\n' "$line"
  done
}

# --- Lists (cli_cmd --table) -------------------------------------------------------------------

anfs_list_completing() {
  [[ "${_ANFS_LIST_COMPLETING:-}" == 1 ]]
}

anfs_list_filtering() {
  local k
  [[ ${#CLI_PATTERNS[@]} -eq 0 ]] || return 0
  for k in "${!CLI_FILTER[@]}"; do return 0; done
  return 1
}

anfs_list_paging() {
  [[ -n "${CLI_LIMIT:-}${CLI_AFTER:-}${CLI_OFFSET:-}" ]]
}

anfs_list_filtered() {
  _AL_FILTERED=1
}

anfs_list_paged() {
  _AL_FILTERED=1 _AL_PAGED=1 _AL_NEXT="${1:-}" _AL_TOTAL="${2:-}"
}

# A page's object after its rows, into REPLY: ,"total":N,"offset":N,"next_cursor":"..."} (each
# when known: offset not after a cursor, next_cursor when there are more)
_anfs_list_page_post() {
  REPLY=""
  [[ -z "${_AL_TOTAL:-}" ]] || REPLY+=",\"total\":$_AL_TOTAL"
  [[ -n "${CLI_AFTER:-}" ]] || REPLY+=",\"offset\":${CLI_OFFSET:-0}"
  [[ -z "${_AL_NEXT:-}" ]] || REPLY+=",\"next_cursor\":\"$_AL_NEXT\""
  REPLY+="}"
}

# The running list's order, as a cursor names it, into REPLY: s:<--sort's keys>, o:<the key the
# command gives its rows in> (_ANFS_LIST_ORDER), or - (the command's own)
_anfs_list_spec() {
  if [[ -n "${CLI_SORT:-}" ]]; then REPLY="s:$CLI_SORT"
  elif [[ -n "${_ANFS_LIST_ORDER:-}" ]]; then REPLY="o:$_ANFS_LIST_ORDER"
  else REPLY=-
  fi
}

anfs_list_cursor() {
  local LC_ALL=C
  local s v h out="" i
  _anfs_list_spec
  s="1$ANFS_US${CLI_TOOL:-${0##*/}}$ANFS_US${CLI_COMMAND:-}$ANFS_US$REPLY"
  for v in "$@"; do s+="$ANFS_US$v"; done
  for (( i = 0; i < ${#s}; i++ )); do
    printf -v h '%02x' "'${s:i:1}"
    out+="$h"
  done
  REPLY="$out"
}

anfs_list_cursor_read() {
  local LC_ALL=C
  local c="${CLI_AFTER:-}" d="" s i want
  local -a f=()
  ANFS_CURSOR=()
  [[ -n "$c" ]] || return 0
  if [[ "$c" =~ ^([0-9a-f][0-9a-f])+$ ]]; then
    for (( i = 0; i < ${#c}; i += 2 )); do d+="\\x${c:i:2}"; done
    printf -v s '%b' "$d"
    IFS="$ANFS_US" read -ra f <<< "$s$ANFS_US" || true
  fi
  _anfs_list_spec; want="$REPLY"
  if [[ ${#f[@]} -lt 5 || "${f[0]}" != 1 || "${f[1]}" != "${CLI_TOOL:-${0##*/}}" || "${f[2]}" != "${CLI_COMMAND:-}" || "${f[3]}" != "$want" ]]; then
    cli_usage_err "--after: not a cursor of this list in this order (a page's next_cursor, given with the same --sort${CLI_SORT_FROM:+, or $CLI_SORT_FROM})"
  fi
  ANFS_CURSOR=("${f[@]:4}")
}

anfs_list_filters() {
  local i
  _anfs_list_prep
  ANFS_LF_KEY=() ANFS_LF_IDX=() ANFS_LF_LIST=() ANFS_LF_VALUES=()
  local -a ks=()
  read -ra ks <<< "${CLI_TABLE_KEYS[${CLI_COMMAND:-}]:-}"
  if [[ -n "$_AL_PATS" ]]; then
    ANFS_LF_KEY+=("${ks[0]%\[\]}") ANFS_LF_IDX+=(0) ANFS_LF_LIST+=("$_AL_FIRST_LIST") ANFS_LF_VALUES+=("$_AL_PATS")
  fi
  for i in "${!_AL_IDX[@]}"; do
    ANFS_LF_KEY+=("${ks[${_AL_IDX[$i]}]%\[\]}") ANFS_LF_IDX+=("${_AL_IDX[$i]}") ANFS_LF_LIST+=("${_AL_LIST[$i]}")
    ANFS_LF_VALUES+=("${_AL_GLOBS[$i]}")
  done
}

# A command's own JSON array of a list's rows (anfs_list_paged first, when it paged), printed as
# anfs_table prints a list's
anfs_list_page_json() {
  if ! anfs_list_paging; then printf '%s\n' "$1"; return 0; fi
  _anfs_list_page_post
  printf '{"rows":%s%s\n' "$1" "$REPLY"
}

# The next page's flag, on stderr (a terminal's, a pipe's: --json has it in the object)
_anfs_list_next_said() {
  [[ -n "${_AL_NEXT:-}" ]] || return 0
  local next="${CLI_TOOL:-${0##*/}} ${CLI_COMMAND:-} … --after $_AL_NEXT"
  [[ -z "${CLI_OFFSET:-}" ]] || next="${CLI_TOOL:-${0##*/}} ${CLI_COMMAND:-} … --offset $(( CLI_OFFSET + CLI_LIMIT ))"
  if declare -F anfs_next >/dev/null; then anfs_next --err "$next"
  elif [[ -z "${ANFS_QUIET:-}" ]]; then printf 'next: %s\n' "$next" >&2
  fi
}

# The order's keys' indexes in keys (anfs_table's, dynamic scope) into _AL_OIDX; their sort's
# arguments, the fields shifted by <offset>, into _AL_SARGS (--sort's)
_anfs_list_order_keys() {
  local off="${1:-0}" k d n
  local -a want=()
  _AL_OIDX=() _AL_SARGS=()
  if [[ -n "${CLI_SORT:-}" ]]; then IFS=, read -ra want <<< "$CLI_SORT"
  elif [[ -n "${_ANFS_LIST_ORDER:-}" ]]; then want=("$_ANFS_LIST_ORDER")
  fi
  for k in "${want[@]}"; do
    d=""
    [[ "$k" != -* ]] || { d=r; k="${k#-}"; }
    for n in "${!keys[@]}"; do
      [[ "${keys[$n]%\[\]}" != "$k" ]] || { _AL_OIDX+=("$n"); _AL_SARGS+=(-k "$((n + 1 + off)),$((n + 1 + off))fV$d"); break; }
    done
  done
}

# --after or --offset, and --limit over anfs_table's rows (filtered and sorted): the rows after the
# cursor's or the first --offset, the first --limit of them, _AL_NEXT the last one's cursor when
# there are more, _AL_TOTAL every row's count
_anfs_list_page() {
  local start="${CLI_OFFSET:-0}" n="${CLI_LIMIT:-}" i r spec cur=""
  local -a f=() p=()
  _AL_TOTAL=${#rows[@]}
  _anfs_list_spec; spec="$REPLY"
  _anfs_list_order_keys 1
  if [[ -n "${CLI_AFTER:-}" ]]; then
    anfs_list_cursor_read
    [[ ${#ANFS_CURSOR[@]} -eq $(( ${#_AL_OIDX[@]} + 1 )) ]] ||
      cli_usage_err "--after: not a cursor of this list in this order (a page's next_cursor, given with the same --sort${CLI_SORT_FROM:+, or $CLI_SORT_FROM})"
    case "$spec" in
      s:*)
        # the cursor as a row among the rows, sorted as they are (--sort's keys, then the first
        # column; a row the same as it first): the rows after it
        for i in "${!_AL_OIDX[@]}"; do p[${_AL_OIDX[$i]}]="${ANFS_CURSOR[$i]}"; done
        p[0]="${ANFS_CURSOR[-1]}"
        for (( i = 0; i < ${#keys[@]}; i++ )); do p[i]="${p[i]:-}"; done
        r=$(IFS="$ANFS_US"; printf '%s' "${p[*]}")
        start=$( { printf "0$ANFS_US%s\n" "${rows[@]}"; printf "1$ANFS_US%s\n" "$r"; } |
          LC_ALL=C sort -s -t"$ANFS_US" "${_AL_SARGS[@]}" -k2,2fV -k1,1n | LC_ALL=C awk -v FS="$ANFS_US" '$1 == 1 { print NR - 1; exit }') ;;
      o:*)
        # the rows are in the key's order: the first after the cursor's key and id
        cur="${ANFS_CURSOR[0]}$ANFS_US${ANFS_CURSOR[1]}"
        start=$(printf '%s\n' "${rows[@]}" | LC_ALL=C awk -v FS="$ANFS_US" -v K="$(( _AL_OIDX[0] + 1 ))" -v C="$cur" \
          '(($K "") FS $1) > C { print NR - 1; f = 1; exit } END { if (!f) print NR }') ;;
      *)
        # the command's order: after the row of the cursor's first column
        start=$(printf '%s\n' "${rows[@]}" | LC_ALL=C awk -v FS="$ANFS_US" -v C="${ANFS_CURSOR[0]}" '$1 == C { print NR; exit }')
        [[ -n "$start" ]] || cli_usage_err "--after: the cursor's row (${ANFS_CURSOR[0]}) is no longer in the list: page again from the start"
        ;;
    esac
    [[ ${#rows[@]} -gt 0 ]] || start=0
  fi
  rows=("${rows[@]:start}")
  _AL_NEXT=""
  [[ -n "$n" && ${#rows[@]} -gt $n ]] || return 0
  rows=("${rows[@]:0:n}")
  IFS="$ANFS_US" read -ra f <<< "${rows[-1]}$ANFS_US" || true
  p=()
  for i in "${_AL_OIDX[@]}"; do p+=("${f[$((i))]:-}"); done
  anfs_list_cursor "${p[@]}" "${f[0]:-}"
  _AL_NEXT="$REPLY"
}

# The running command's declaration, into anfs_table's heads, keys and rows (dynamic scope), the
# rows read from stdin, cached, filtered, sorted and cut to --columns
_anfs_list_rows() {
  local cmd="${CLI_COMMAND:-}" r
  if [[ -z "$cmd" || -z "${CLI_TABLE[$cmd]:-}" ]]; then
    echo "${CLI_TOOL:-anfs}: anfs_table: ${cmd:-this command} declares no --table (cli_cmd)" >&2
    return 70
  fi
  read -ra heads <<< "${CLI_TABLE_HEADS[$cmd]}"
  read -ra keys <<< "${CLI_TABLE_KEYS[$cmd]}"
  mapfile -t rows
  if ! anfs_list_filtering; then
    # the whole list, for completion: not a page of it
    [[ "${_ANFS_TABLE_NOCACHE:-}" == 1 ]] || anfs_list_paging || _anfs_list_cache_write
  elif [[ -z "${_AL_FILTERED:-}" ]]; then
    local -a kept=() f=()
    local nf=${#keys[@]} cut=false
    # a meta.<name> filter (a list with meta{}): the values, one jq for every row, as fields after
    # the row's, taken off again once filtered
    local mrc=0
    _anfs_list_meta_add || mrc=$?
    case $mrc in 0) cut=true ;; 1) ;; *) return "$mrc" ;; esac
    _anfs_list_prep
    for r in "${rows[@]}"; do
      ! _anfs_list_keep "$r" || kept+=("$r")
    done
    if $cut; then
      rows=()
      for r in "${kept[@]}"; do
        IFS="$ANFS_US" read -ra f <<< "$r$ANFS_US" || true
        rows+=("$(IFS="$ANFS_US"; printf '%s' "${f[*]:0:nf}")")
      done
    else
      rows=("${kept[@]}")
    fi
  fi
  [[ -z "${CLI_SORT:-}" || ${#rows[@]} -lt 2 ]] || _anfs_list_sort
  [[ -n "${_AL_PAGED:-}" ]] || ! anfs_list_paging || _anfs_list_page
  [[ -z "${CLI_COLUMNS:-}" ]] || _anfs_list_columns
  return 0
}

# The rows as received, for completion (cli.sh's cli_list_cache): written whole, then moved into
# place, readable by this user only. A cache that cannot be written is no failure.
_anfs_list_cache_write() {
  local f tmp mask
  declare -F cli_list_cache >/dev/null && cli_list_cache "$CLI_COMMAND" || return 0
  f="$REPLY" tmp="$REPLY.$$"
  mask=$(umask)
  umask 077
  if mkdir -p -- "${f%/*}" 2>/dev/null &&
    { [[ ${#rows[@]} -eq 0 ]] || printf '%s\n' "${rows[@]}"; } > "$tmp" 2>/dev/null; then
    mv -f -- "$tmp" "$f" 2>/dev/null || rm -f -- "$tmp"
  else
    rm -f -- "$tmp" 2>/dev/null
  fi
  umask "$mask"
  return 0
}

# The meta.<name> filters of the running list (a list that declares meta{}, anfs-2fev4): each row's
# meta.<name> values (a list's items space-separated, a map as JSON; none: empty) appended to the
# rows (anfs_table's, dynamic scope), one jq for them all, _AL_META_AT[meta.<name>] each one's
# field; 1 when there is none. A <name> no row's meta: has is no key at all: an unknown option, 64
# (a typo selects nothing, never everything)
_anfs_list_meta_add() {
  local k n mi="" i=0 line seen
  local -a names=() vals=()
  declare -gA _AL_META_AT=()
  for k in "${!CLI_FILTER[@]}"; do [[ "$k" != meta.* ]] || names+=("${k#meta.}"); done
  (( ${#names[@]} )) || return 1
  for n in "${!keys[@]}"; do [[ "${keys[$n]}" != meta ]] || mi=$n; done
  [[ -n "$mi" ]] || return 1
  for k in "${names[@]}"; do _AL_META_AT[meta.$k]=$(( ${#keys[@]} + i )); i=$((i + 1)); done
  (( ${#rows[@]} )) || return 0
  # each row's values, then a last line: the names some row's meta: has (1, else empty)
  mapfile -t vals < <(for line in "${rows[@]}"; do
      IFS="$ANFS_US" read -ra f <<< "$line$ANFS_US" || true
      printf '%s\n' "${f[$mi]:-}"
    done | jq -nrR --arg us "$ANFS_US" '[inputs | try fromjson catch null | if type == "object" then . else null end] as $ms |
      ($ms[] as $m | [$ARGS.positional[] | split(".") as $p | ($m | if . == null then null else (try getpath($p) catch null) end) |
        if . == null then "" elif type == "array" then map(if type == "string" then . else tojson end) | join(" ")
        elif type == "string" then . else tojson end | gsub("[\t\n\u001f]"; " ")] | join($us)),
      ([$ARGS.positional[] | split(".") as $p | if any($ms[]; . != null and ((try getpath($p) catch null) != null)) then "1" else "" end] | join($us))' --args "${names[@]}")
  IFS="$ANFS_US" read -ra seen <<< "${vals[-1]:-}$ANFS_US" || true
  unset 'vals[-1]'
  for i in "${!names[@]}"; do
    [[ -z "${seen[i]:-}" ]] || continue
    echo "${CLI_TOOL:-anfs}: unknown option '--${names[i]}' (no key of ${CLI_TOOL:-anfs} ${CLI_FULL[${CLI_COMMAND:-}]:-${CLI_COMMAND:-}}, nor a meta: key of any of its rows)" >&2
    return 64
  done
  for i in "${!rows[@]}"; do rows[i]+="$ANFS_US${vals[i]:-}"; done
}

# The filters of the running list, ready to test: the patterns in _AL_PATS (0x1f-separated); per
# filter flag its field's index (_AL_IDX), whether it is a list key (_AL_LIST), and its globs
# (_AL_GLOBS, 0x1f-separated)
_anfs_list_prep() {
  local cmd="${CLI_COMMAND:-}" k v n line
  local -a ks=()
  _AL_PATS="" _AL_IDX=() _AL_LIST=() _AL_GLOBS=() _AL_FIRST_LIST=false
  for v in "${CLI_PATTERNS[@]}"; do _AL_PATS+="${_AL_PATS:+$ANFS_US}$v"; done
  read -ra ks <<< "${CLI_TABLE_KEYS[$cmd]:-}"
  [[ "${ks[0]:-}" != *"[]" ]] || _AL_FIRST_LIST=true
  for k in "${!CLI_FILTER[@]}"; do
    if [[ "$k" == meta.* ]]; then n="${_AL_META_AT[$k]:-$(( ${#ks[@]} + 99 ))}"
    else for n in "${!ks[@]}"; do [[ "${ks[$n]%\[\]}" != "$k" ]] || break; done
    fi
    while IFS= read -r line; do
      v="$line"
      _AL_IDX+=("$n")
      if [[ "$k" == meta.* || "${ks[$n]}" == *"[]" ]]; then _AL_LIST+=(true); else _AL_LIST+=(false); fi
      _AL_GLOBS+=("${v//,/$ANFS_US}")
    done <<< "${CLI_FILTER[$k]}"
  done
}

# Whether one field matches <globs> (0x1f-separated): any of the plain ones (all, when it has
# none) and none of the !-ones (anfs-2fev4), its value or its cell, each item of a list; a glob
# ending in / is everything under it (rws/ is rws/*); for a glob with no /, a <org>/<name> value's
# name too (anfs/debian-13 for deb*). \! is a literal !
_anfs_list_field() {
  local value="$1" list="$2" g it pos=false hit=false
  local -a globs=() items=() neg=() plain=()
  IFS="$ANFS_US" read -ra globs <<< "$3"
  for g in "${globs[@]}"; do
    [[ "$g" != */ ]] || g+="*"
    if [[ "$g" == '!'?* ]]; then neg+=("${g#!}"); else plain+=("$g"); pos=true; fi
  done
  $pos || hit=true
  if $list; then read -ra items <<< "$value"; else items=("$value"); fi
  [[ ${#items[@]} -gt 0 ]] || items=("")
  for it in "${items[@]}"; do
    _anfs_cell "$it"
    for g in "${neg[@]}"; do _anfs_list_glob "$it" "$REPLY" "$g" && return 1; done
    $hit && continue
    for g in "${plain[@]}"; do _anfs_list_glob "$it" "$REPLY" "$g" && { hit=true; break; }; done
  done
  $hit
}

# Whether a value or its cell matches one glob (a glob with no /: a <org>/<name> value's name too)
_anfs_list_glob() {
  # shellcheck disable=SC2053 # the globs are globs
  [[ "$1" == $3 || "$2" == $3 ]] && return 0
  # shellcheck disable=SC2053 # <org>/<name>: a glob with no / is the name's too
  [[ "$3" != */* && "$1" == [!/~]*/* && "${1#*/}" == $3 ]]
}

# Whether a row passes the prepared filters (_anfs_list_prep)
_anfs_list_keep() {
  local -a f=()
  local i rc=0 nocase=false
  IFS="$ANFS_US" read -ra f <<< "$1" || true
  ! shopt -q nocasematch || nocase=true
  shopt -s nocasematch
  if [[ -n "$_AL_PATS" ]]; then
    _anfs_list_field "${f[0]:-}" "$_AL_FIRST_LIST" "$_AL_PATS" || rc=1
  fi
  for i in "${!_AL_IDX[@]}"; do
    (( rc == 0 )) || break
    _anfs_list_field "${f[${_AL_IDX[$i]}]:-}" "${_AL_LIST[$i]}" "${_AL_GLOBS[$i]}" || rc=1
  done
  $nocase || shopt -u nocasematch
  return "$rc"
}

anfs_list_match() {
  anfs_list_filtering || return 0
  [[ "${_AL_FOR:-}" == "${CLI_COMMAND:-}" ]] || { _anfs_list_prep; _AL_FOR="${CLI_COMMAND:-}"; }
  _anfs_list_keep "$1"
}

# --sort: anfs_table's rows by CLI_SORT's keys (-key descending): version-aware, case-insensitive,
# stable; paged, a tie by the first column (a cursor's order is total)
_anfs_list_sort() {
  local -a tie=()
  _anfs_list_order_keys 0
  ! anfs_list_paging || tie=(-k1,1fV)
  mapfile -t rows < <(printf '%s\n' "${rows[@]}" | LC_ALL=C sort -s -t"$ANFS_US" "${_AL_SARGS[@]}" "${tie[@]}")
}

# --columns: anfs_table's heads, keys and rows cut to CLI_COLUMNS's keys, in that order; a key
# with no header is headed by its name in capitals
_anfs_list_columns() {
  local k n r out
  local -a want=() idx=() nh=() nk=() f=() nr=()
  IFS=, read -ra want <<< "$CLI_COLUMNS"
  for k in "${want[@]}"; do
    for n in "${!keys[@]}"; do
      [[ "${keys[$n]%\[\]}" == "$k" ]] || continue
      idx+=("$n") nk+=("${keys[$n]}")
      nh+=("${heads[$n]:-${k^^}}")
      break
    done
  done
  for r in "${rows[@]}"; do
    IFS="$ANFS_US" read -ra f <<< "$r" || true
    out=""
    for n in "${!idx[@]}"; do
      (( n == 0 )) || out+="$ANFS_US"
      out+="${f[${idx[$n]}]:-}"
    done
    nr+=("$out")
  done
  heads=("${nh[@]}") keys=("${nk[@]}") rows=("${nr[@]}")
}

anfs_sorted() {
  LC_ALL=C sort -s -t"$ANFS_US" -k1,1 | cut -d"$ANFS_US" -f2-
}

anfs_result() {
  anfs_json_on || return 0
  local k v out="" item items
  while [[ $# -ge 2 ]]; do
    k="$1" v="$2"
    shift 2
    case "$k" in
      *\?)
        k="${k%\?}"
        case "${v,,}" in
          true|yes|1|on) v=true ;;
          false|no|0|off) v=false ;;
          "") v=null ;;
          *) _anfs_result_err "$k? is true or false, not '$v'" ;;
        esac ;;
      *\#)
        k="${k%\#}"
        if [[ -z "$v" ]]; then v=null
        elif [[ ! "$v" =~ ^-?(0|[1-9][0-9]*)(\.[0-9]+)?$ ]]; then _anfs_result_err "$k# is a number, not '$v'"
        fi ;;
      *\[\])
        k="${k%\[\]}" items=""
        while IFS= read -r item; do
          [[ -n "$item" ]] || continue
          items+=",$(_anfs_json_str "$item")"
        done <<< "$v"
        v="[${items#,}]" ;;
      *)
        if [[ -z "$v" ]]; then v=null; else v=$(_anfs_json_str "$v"); fi ;;
    esac
    out+=",$(_anfs_json_str "$k"):$v"
  done
  # a list's or a detail view's own JSON (a --detail text check's answer: report status) is the
  # object alone; an action's is a line of its JSON Lines
  if declare -F anfs_json_lines >/dev/null && ! anfs_json_lines; then printf '{%s}\n' "${out#,}"
  else printf '{"result":{%s}}\n' "${out#,}"
  fi
}

# A wrong anfs_result call is the tool's bug: exit 70 (EX_SOFTWARE)
# A row whose value is not its key's type: the tool's bug, 70
_anfs_table_err() {
  printf '%s: anfs_table: %s\n' "${CLI_TOOL:-${0##*/}}" "$1" >&2
  exit 70
}

_anfs_result_err() {
  printf '%s: anfs_result: %s\n' "${CLI_TOOL:-${0##*/}}" "$1" >&2
  exit 70
}
