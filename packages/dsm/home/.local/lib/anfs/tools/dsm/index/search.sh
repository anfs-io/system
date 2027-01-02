#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are dsm's, format.sh's and index.sh's (P_*, FMT_*, IDX_*, CHAIN)
# dsm search (anfs-yntw1, anfs-hw0r8): words looked for in the index's FTS5 tables (the records of
# the types the store keeps, documents, Q&A questions, the register's notices, commit subjects) and in the event log's lines, across the stores a
# reader sees: the source's store, then each store above it (its parent spaces' docs, up to the
# top), nearest first. Federated: each store's own index, brought current, ATTACHed to one query;
# nothing is copied. The records first (each type's, its noun: item, unit), documents, questions, then the history (commits,
# events), each the best matches first (FTS5's bm25; an event matches by its words, unranked).
# Sourced by dsm after format.sh and index.sh, for dsm search only.
#
#   _sr_cmd <word>...     dsm search: the rows (MATCH TYPE STORE SNIPPET, every key in --json)
#
# A query is words, each looked for as it is written (a phrase: anfs-hw0r8 is its two tokens in
# order), all of them (AND); a word ending in * is a prefix (orient*); OR and NOT, in capitals,
# are FTS5's. A snippet marks what matched with « and ».

# The search's result types (the records' first: _sr_types_init), and the tables each is read from
SR_TYPES="doc qa notice commit event"
# Per type, the FTS5 columns title: and body: name ("" none: a scoped word leaves the type out)
declare -gA SR_TCOL=([doc]=title [qa]=prompt [notice]=title [commit]=subject [event]=title)
declare -gA SR_BCOL=([doc]=body [qa]=note [notice]=summary [commit]="" [event]=body)
# A record's type by its noun (item: items), the grep's lines of them (dir:noun:kind:id rule)
declare -gA SR_REC=()
SR_RECS=""

# The record types the store keeps (records.sh's _rec_types), each by its noun, first in
# SR_TYPES; once
_sr_types_init() {
  [[ -z "${_SR_INIT:-}" ]] || return 0
  _SR_INIT=1
  local t n out=""
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    n="${REC_NOUN[$t]}"
    SR_REC[$n]="$t" SR_TCOL[$n]=title SR_BCOL[$n]=body
    out+="$n "
    SR_RECS+="${SR_RECS:+ }${REC_DIR[$t]}:$n:$t:${REC_IDRULE[$t]}:${REC_ROLE[$t:state]:-}:${REC_ROLE[$t:unit]:-}:${REC_QUIRE[$t]}"
  done
  SR_TYPES="$out$SR_TYPES"
}

# The query <word>... parsed into SR_TK (op or term), SR_TF (a term's field: "", title, body), SR_TS
# (* for a prefix) and SR_TT (its text, quotes dropped); SR_NOTOKEN the words with no letter or digit
# (FTS5 holds none of them). An operator first or last is dropped (FTS5 reads neither); two in a
# row are a usage error naming them
_sr_parse() {
  local w f star last=""
  SR_TK=() SR_TF=() SR_TS=() SR_TT=() SR_NOTOKEN=()
  for w in "$@"; do
    case "$w" in
      OR|AND|NOT)
        [[ -n "$last" ]] || continue
        [[ "$last" != op ]] ||
          cli_usage_err "two operators in a row (${SR_TT[-1]} $w): FTS5 reads neither; quote a word to look for it ('\"$w\"'), or dsm search --grep"
        SR_TK+=(op) SR_TF+=("") SR_TS+=("") SR_TT+=("$w") last=op
        continue ;;
    esac
    f=""
    if [[ "$w" =~ ^(title|body):(.+)$ ]]; then f="${BASH_REMATCH[1]}" w="${BASH_REMATCH[2]}"; fi
    star=""
    [[ "$w" != *\* ]] || { star="*"; w="${w%\*}"; }
    w="${w//\"/}"
    [[ -n "${w//[[:space:]]/}" ]] || continue
    if [[ "$w" != *[[:alnum:]]* ]]; then
      SR_NOTOKEN+=("$w")
      # the operator before it goes with it
      if [[ "$last" == op ]]; then
        unset 'SR_TK[-1]' 'SR_TF[-1]' 'SR_TS[-1]' 'SR_TT[-1]'
        if [[ ${#SR_TK[@]} -gt 0 ]]; then last=term; else last=""; fi
      fi
      continue
    fi
    SR_TK+=(term) SR_TF+=("$f") SR_TS+=("$star") SR_TT+=("$w") last=term
  done
  while [[ ${#SR_TK[@]} -gt 0 && "${SR_TK[-1]}" == op ]]; do
    unset 'SR_TK[-1]' 'SR_TF[-1]' 'SR_TS[-1]' 'SR_TT[-1]'
  done
}

# The FTS5 query of the parse for <type>'s table into REPLY: each term a phrase, a prefix with *, a
# field's term a column filter ({title} : "word"); "" when a term names a column the type has not
_sr_mq() {
  local t="$1" i col out="" w
  REPLY=""
  for i in "${!SR_TK[@]}"; do
    if [[ "${SR_TK[$i]}" == op ]]; then out+=" ${SR_TT[$i]}"; continue; fi
    w="\"${SR_TT[$i]}\"${SR_TS[$i]}"
    case "${SR_TF[$i]}" in
      title) col="${SR_TCOL[$t]:-}"; [[ -n "$col" ]] || return 0; w="{$col} : $w" ;;
      body) col="${SR_BCOL[$t]:-}"; [[ -n "$col" ]] || return 0; w="{$col} : $w" ;;
    esac
    out+="${out:+ }$w"
  done
  REPLY="$out"
}

# The events' condition (they have no FTS) into REPLY: each term in their type, subject or data, as
# written (any case; title: their type and subject, body: their data), joined as FTS5 joins them
# (two terms AND, OR, NOT as AND NOT: SQL's precedence is FTS5's); SR_EVW the first term not NOT'd,
# for the snippet
_sr_ev_sql() {
  local i hay out="" prev="" neg=false
  local all="lower(e.type || ' ' || COALESCE(e.subject, '') || ' ' || COALESCE(e.data, ''))"
  SR_EVW=""
  for i in "${!SR_TK[@]}"; do
    if [[ "${SR_TK[$i]}" == op ]]; then
      case "${SR_TT[$i]}" in OR) out+=" OR" ;; AND) out+=" AND" ;; NOT) out+=" AND NOT" ;; esac
      prev=op neg=false
      [[ "${SR_TT[$i]}" != NOT ]] || neg=true
      continue
    fi
    [[ "$prev" != term ]] || out+=" AND"
    case "${SR_TF[$i]}" in
      title) hay="lower(e.type || ' ' || COALESCE(e.subject, ''))" ;;
      body) hay="lower(COALESCE(e.data, ''))" ;;
      *) hay="$all" ;;
    esac
    _idx_q "${SR_TT[$i],,}"
    out+=" instr($hay, $REPLY) > 0"
    [[ -n "$SR_EVW" ]] || $neg || SR_EVW="${SR_TT[$i],,}"
    prev=term neg=false
  done
  REPLY="($out )"
}

# The date --since names (YYYY-MM-DD, or Nd / Nw ago) into REPLY; a usage error otherwise
_sr_since() {
  local v="$1" n
  if [[ "$v" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then REPLY="$v"; return 0; fi
  if [[ "$v" =~ ^([0-9]+)([dw])$ ]]; then
    n="${BASH_REMATCH[1]}"
    [[ "${BASH_REMATCH[2]}" == d ]] || n=$(( n * 7 ))
    _now
    printf -v REPLY '%(%Y-%m-%d)T' "$(( REPLY - n * 86400 ))"
    return 0
  fi
  cli_usage_err "--since $v: a date (2026-12-01) or an age (7d, 2w)"
}

# The types a --type filter names, when it is a plain comma list of them, into REPLY (space-
# separated); else every type (the list's filter then does the rest)
_sr_types() {
  local f="${CLI_FILTER[type]:-}" t out=""
  _sr_types_init
  REPLY="$SR_TYPES"
  [[ -n "$f" && "$f" != *$'\n'* && "$f" != *[\*\?\[]* ]] || return 0
  for t in ${f//,/ }; do
    t="${t,,}"
    [[ " $SR_TYPES " == *" $t "* ]] || return 0
    out+="${out:+ }$t"
  done
  REPLY="$out"
}

# The list's filters (--kind, --store, ...) as SQL over the ranked rows (t: temp.top's columns)
# into REPLY (index.sh's _idx_where: "1" none; every value bound, IDX_BIND); SR_BASHF true when one
# cannot be said in SQL (a glob SQL cannot say, the snippet: made after), then anfs_table's too
_sr_filter_sql() {
  # the table's keys, in order: MATCH TYPE STORE SNIPPET, then the rest (the row's fields)
  # shellcheck disable=SC2034 # read by _idx_where (its nameref)
  local -a cols=(t.ref t.type t.store "" "replace(t.title, char(10), ' ')" t.kind t.state t.unit_id t.date t.path t.url t.store_id)
  _idx_where cols
  SR_BASHF=false
  $IDX_WHERE_ALL || SR_BASHF=true
  REPLY="$IDX_WHERE"
}

# The SQL of record type <type>'s field for <role> (its kind's roles:), json_extract'd from the
# row r's front matter, into REPLY; NULL when it declares none
_sr_role_sql() {
  _rec_type_role "$1" "$2"
  if [[ "$REPLY" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then REPLY="json_extract(r.front_matter, '\$.$REPLY')"; else REPLY=NULL; fi
}

# One store's part of the ranking (schema <s>): a SELECT per type, UNION ALL'd, no snippet (made
# after, for the rows kept: _sr_snip_sql). The store's literals: <src> its directory (with /),
# <base> and <q> an item's link (the ui's address, ?repo=), <label> its label, <sid> its id, <ord>
# its place in the walk (0 nearest). Globals: SR_MQS[type] (the FTS5 query, a literal; none: the
# type left out), SR_EV (the events' condition), SR_SINCE (a literal or ""), SR_WANT
_sr_store_sql() {
  local s="$1" src="$2" base="$3" q="$4" label="$5" sid="$6" ord="$7" t sep="" mq rs ru rc
  local cols="$label, $sid, $ord"
  for t in $SR_WANT; do
    mq="${SR_MQS[$t]:-}"
    [[ -n "$mq" ]] || continue
    printf '%s' "$sep"
    sep=$'\nUNION ALL\n'
    case "$t" in
      doc|qa|notice|commit|event) ;;
      *)
        # a record of a type the store keeps: its fields' kind and created_at (its day), its state
        # and unit by its kind's roles: (none: NULL), when it has them
        _sr_role_sql "${SR_REC[$t]}" state; rs="$REPLY"
        _sr_role_sql "${SR_REC[$t]}" unit; ru="$REPLY"
        _sr_role_sql "${SR_REC[$t]}" closed; rc="$REPLY"
        _idx_q "${SR_REC[$t]}"
        printf "SELECT %s, r.id, r.title, NULL, bm25(records_fts, 4.0, 1.0, 8.0), json_extract(r.front_matter, '\$.kind'), %s, %s, substr(json_extract(r.front_matter, '\$.created_at'), 1, 10), %s || r.path, %s || '/' || r.type || '/' || r.id || %s, %s, records_fts.rowid FROM %s.records_fts JOIN %s.records r ON r.rowid = records_fts.rowid WHERE records_fts MATCH %s AND r.type = %s" \
          "'$t'" "$rs" "$ru" "$src" "$base" "$q" "$cols" "$s" "$s" "$mq" "$REPLY"
        if [[ -n "$SR_SINCE" ]]; then
          if [[ "$rc" != NULL ]]; then
            printf " AND (json_extract(r.front_matter, '\$.created_at') >= %s OR %s >= %s)" "$SR_SINCE" "$rc" "$SR_SINCE"
          else
            printf " AND json_extract(r.front_matter, '\$.created_at') >= %s" "$SR_SINCE"
          fi
        fi ;;
    esac
    case "$t" in
      doc)
        printf "SELECT 'doc', d.path, d.title, NULL, bm25(docs_fts, 4.0, 1.0), d.type, NULL, NULL, NULL, %s || d.path, %s || '/docs/' || d.path || %s, %s, docs_fts.rowid FROM %s.docs_fts JOIN %s.docs d ON d.id = docs_fts.rowid WHERE docs_fts MATCH %s" \
          "$src" "$base" "$q" "$cols" "$s" "$s" "$mq" ;;
      qa)
        printf "SELECT 'qa', x.record_id || '#' || x.label, x.prompt, NULL, bm25(questions_fts), x.kind, x.state, NULL, substr(x.asked_at, 1, 10), %s || x.path, %s || '/' || (SELECT r.type FROM %s.records r WHERE r.id = x.record_id LIMIT 1) || '/' || x.record_id || %s, %s, questions_fts.rowid FROM %s.questions_fts JOIN %s.questions x ON x.id = questions_fts.rowid WHERE questions_fts MATCH %s" \
          "$src" "$base" "$s" "$q" "$cols" "$s" "$s" "$mq"
        [[ -z "$SR_SINCE" ]] || printf ' AND substr(x.asked_at, 1, 10) >= %s' "$SR_SINCE" ;;
      notice)
        # a notice of the register (FORMAT.md 2.12): its page is the register's
        printf "SELECT 'notice', x.id, x.title, NULL, bm25(notices_fts, 4.0, 1.0), NULL, x.state, NULL, substr(x.posted_at, 1, 10), %s || x.path, %s || '/register/' || x.id || %s, %s, notices_fts.rowid FROM %s.notices_fts JOIN %s.notices x ON x.rowid = notices_fts.rowid WHERE notices_fts MATCH %s" \
          "$src" "$base" "$q" "$cols" "$s" "$s" "$mq"
        [[ -z "$SR_SINCE" ]] || printf ' AND substr(x.posted_at, 1, 10) >= %s' "$SR_SINCE" ;;
      commit)
        printf "SELECT 'commit', COALESCE(r.name, '') || '@' || c.short_sha, c.subject, NULL, bm25(commits_fts), NULL, CASE c.merged WHEN 1 THEN 'merged' ELSE 'unmerged' END, NULL, date(c.committed_at, 'unixepoch'), c.repo_path, NULL, %s, commits_fts.rowid FROM %s.commits_fts JOIN %s.commits c ON c.id = commits_fts.rowid LEFT JOIN %s.repos r ON r.path = c.repo_path WHERE commits_fts MATCH %s" \
          "$cols" "$s" "$s" "$s" "$mq"
        [[ -z "$SR_SINCE" ]] || printf " AND date(c.committed_at, 'unixepoch') >= %s" "$SR_SINCE" ;;
      event)
        # the event log has no FTS: its words (_sr_ev_sql), unranked
        printf "SELECT 'event', e.id, e.type || COALESCE(' ' || e.subject, ''), NULL, 0, NULL, e.severity, NULL, substr(e.time, 1, 10), NULL, NULL, %s, e.rowid FROM %s.events e WHERE %s" \
          "$cols" "$s" "$SR_EV"
        [[ -z "$SR_SINCE" ]] || printf ' AND substr(e.time, 1, 10) >= %s' "$SR_SINCE" ;;
    esac
  done
}

# One store's snippets (schema <s>, place <ord>): for the rows the ranking kept (temp.top) only,
# each FTS5 table's snippet() of them (MATCH and their rowids), an event's its data around the word.
# A record's snippet is never its names column's (the id is the REF): its body's, else its title's
_sr_snip_sql() {
  local s="$1" ord="$2" t sep="" mq kept
  local m="'«', '»', '…', 14"
  for t in $SR_WANT; do
    mq="${SR_MQS[$t]:-}"
    [[ -n "$mq" ]] || continue
    kept="rowid IN (SELECT rid FROM temp.top WHERE type = '$t' AND so = $ord)"
    printf '%s' "$sep"
    sep=$'\nUNION ALL\n'
    case "$t" in
      doc|qa|notice)
        local f="${t}s_fts"
        [[ "$t" != qa ]] || f=questions_fts
        printf "SELECT '%s', %s, rowid, snippet(%s, -1, %s) FROM %s.%s WHERE %s MATCH %s AND %s" \
          "$t" "$ord" "$f" "$m" "$s" "$f" "$f" "$mq" "$kept" ;;
      commit)
        printf "SELECT 'commit', %s, rowid, snippet(commits_fts, 0, %s) FROM %s.commits_fts WHERE commits_fts MATCH %s AND %s" \
          "$ord" "$m" "$s" "$mq" "$kept" ;;
      event)
        _idx_q "$SR_EVW"
        printf "SELECT 'event', %s, e.rowid, replace(substr(COALESCE(e.data, ''), max(1, instr(lower(COALESCE(e.data, '')), %s) - 40), 120), char(10), ' ') FROM %s.events e WHERE e.%s" \
          "$ord" "$REPLY" "$s" "$kept" ;;
      *)
        # a record: never its names column's snippet (the id is the REF): its body's, else its title's
        printf "SELECT '%s', %s, rowid, CASE WHEN snippet(records_fts, -1, %s) <> snippet(records_fts, 2, %s) THEN snippet(records_fts, -1, %s) WHEN instr(snippet(records_fts, 1, %s), '«') > 0 THEN snippet(records_fts, 1, %s) WHEN instr(snippet(records_fts, 0, %s), '«') > 0 THEN snippet(records_fts, 0, %s) END FROM %s.records_fts WHERE records_fts MATCH %s AND %s" \
          "$t" "$ord" "$m" "$m" "$m" "$m" "$m" "$m" "$m" "$s" "$mq" "$kept" ;;
    esac
  done
}

# dsm search <word>...: see the header. The stores: the source's (DIR, --store, --space, the
# current directory's), then those above it unless --here. --grep: _sr_grep_cmd
_sr_cmd() {
  local -a words=("$@") chain=() dbs=() parts=() ords=()
  local k j q out line t
  _sr_parse "${words[@]}"
  if [[ ${#SR_TK[@]} -eq 0 ]]; then
    [[ ${#SR_NOTOKEN[@]} -eq 0 ]] || cli_usage_err "${SR_NOTOKEN[*]}: no letter or digit, so no word the index holds; dsm search --grep -- '${SR_NOTOKEN[*]}' looks for it as written"
    cli_usage_err "give a word to look for"
  fi
  [[ ${#SR_NOTOKEN[@]} -eq 0 ]] || anfs_note "left out: ${SR_NOTOKEN[*]} (no letter or digit: the index holds none; --grep looks for it as written)"
  SR_SINCE=""
  if [[ -n "${CLI_OPT[since]:-}" ]]; then _sr_since "${CLI_OPT[since]}"; _idx_q "$REPLY"; SR_SINCE="$REPLY"; fi
  _sr_types; SR_WANT="$REPLY"
  # documents have no date here: --since leaves them out (a record without created or closed too)
  [[ -z "$SR_SINCE" ]] || { SR_WANT=" $SR_WANT "; SR_WANT="${SR_WANT/ doc / }"; }
  declare -gA SR_MQS=()
  for t in $SR_WANT; do
    if [[ "$t" == event ]]; then _sr_ev_sql; SR_EV="$REPLY"; SR_MQS[event]=1; continue; fi
    _sr_mq "$t"
    [[ -z "$REPLY" ]] || { _idx_q "$REPLY"; SR_MQS[$t]="$REPLY"; }
  done
  _ANFS_TABLE_EMPTY="nothing matches"
  [[ ${#SR_MQS[@]} -gt 0 ]] || { printf '' | anfs_table; return 0; }
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  if [[ "${CLI_OPT[here]:-false}" == true ]]; then CHAIN=(); else _store_chain "${FMT_PI:-}"; fi
  chain=("${CHAIN[@]}")
  [[ ${#chain[@]} -gt 0 ]] || chain=("${FMT_PI:-}")
  # each store's index, brought current; its part of the query
  for k in "${!chain[@]}"; do
    j="${chain[$k]}"
    if (( k > 0 )); then
      FMT_SRC="${P_SCANON[$j]}" FMT_PI="$j"
      _rec_in_store "$FMT_SRC" || continue
    fi
    if ! _idx_usable; then
      (( k > 0 )) && continue
      anfs_fail 1 "$(anfs_display "$FMT_SRC") is not the top of a git work tree: it has no index to search (dsm search --grep reads the files)"
    fi
    if ! _idx_refresh; then
      anfs_warn "the index of $(anfs_display "$FMT_SRC") could not be brought current: it is left out"
      continue
    fi
    local schema="main" src label="" sid="" bq="" qq=""
    if [[ ${#dbs[@]} -gt 0 ]]; then schema="s${#dbs[@]}"; fi
    dbs+=("$IDX_DB")
    _idx_q "$FMT_SRC/"; src="$REPLY"
    if [[ -n "${ANFS_DSM_UI_URL:-}" ]]; then
      _fmt_ui_base "$j"; q=""; _idx_q "$REPLY"; bq="$REPLY"
      _idx_q "$q"; qq="$REPLY"
    else
      bq="NULL" qq="''"
    fi
    [[ -z "$j" ]] || label="${P_NAME[$j]}" sid="${P_STORE[$j]}"
    _idx_q "$label"; label="$REPLY"
    _idx_q "$sid"; sid="$REPLY"
    parts+=("$(_sr_store_sql "$schema" "$src" "$bq" "$qq" "$label" "$sid" "$k")")
    ords+=("$schema $k")
  done
  [[ ${#parts[@]} -gt 0 ]] || { printf '' | anfs_table; return 0; }
  # the list's filters are SQL, and its page (--after or --offset, --limit: anfs-2osq0): the rows
  # after the cursor's in the ranking's order (its group, rank, store, type and ref; the cursor's
  # row itself never again, whatever its rank's last digit) or after the first --offset, LIMIT one
  # more than asked (whether there are more); its total every row the filters keep. A filter SQL
  # cannot say is anfs_table's, over every row the others keep, and it pages them (by MATCH)
  local where page="" lim="" off="" extra="" more="0" total=""
  IDX_BIND=()
  _sr_filter_sql; where="$REPLY"
  _ANFS_LIST_ORDER=""
  if ! $SR_BASHF && anfs_list_paging; then
    _ANFS_LIST_ORDER=rank
    if [[ -n "${CLI_AFTER:-}" ]]; then
      local -a cb=()
      anfs_list_cursor_read
      [[ ${#ANFS_CURSOR[@]} -eq 5 && "${ANFS_CURSOR[0]}" =~ ^[01]$ && "${ANFS_CURSOR[2]}" =~ ^[0-9]+$ ]] ||
        cli_usage_err "--after: not a cursor of this search (a page's next_cursor)"
      for t in "${ANFS_CURSOR[@]}"; do _idx_bind "$t" || cli_usage_err "--after: not a cursor of this search"; cb+=("$REPLY"); done
      page=" AND (t.type IN ('commit', 'event'), t.rank, t.so, t.type, t.ref) > (CAST(${cb[0]} AS INTEGER), CAST(${cb[1]} AS REAL), CAST(${cb[2]} AS INTEGER), ${cb[3]}, ${cb[4]}) AND NOT (t.type = ${cb[3]} AND t.ref = ${cb[4]})"
    fi
    if [[ -n "${CLI_LIMIT:-}" ]]; then
      _idx_bind "$CLI_LIMIT"
      lim=" LIMIT CAST($REPLY AS INTEGER) + 1"
      # the one more: whether there are more, then dropped (no snippet made of it)
      more="count(*) > CAST($REPLY AS INTEGER)"
      extra=", t.type IN ('commit', 'event'), printf('%.17g', t.rank), t.so"
    fi
    if [[ -n "${CLI_OFFSET:-}" ]]; then
      _idx_bind "$CLI_OFFSET"
      off=" OFFSET CAST($REPLY AS INTEGER)"
      [[ -n "$lim" ]] || off=" LIMIT -1$off"
    fi
  fi
  local tmp
  _dsm_tmp dsm-search; tmp="$REPLY"
  _idx_bind_pre
  {
    printf '.bail on\n.timeout 10000\n'
    printf '%s' "$REPLY"
    for k in "${!dbs[@]}"; do
      (( k > 0 )) || continue
      _idx_q "${dbs[$k]}"; printf 'ATTACH %s AS s%d;\n' "$REPLY" "$k"
      _idx_attach_persist "s$k"
    done
    # the ranking: every match's columns but its snippet, a ref once (the nearest store's), the
    # filters, the order, the limit
    printf 'CREATE TEMP TABLE ranked AS WITH r(type, ref, title, snippet, rank, kind, state, unit_id, date, path, url, store, store_id, so, rid) AS (\n'
    local sep=""
    for k in "${!parts[@]}"; do printf '%s%s' "$sep" "${parts[$k]}"; sep=$'\nUNION ALL\n'; done
    printf '\n)\n'
    printf "SELECT row_number() OVER (ORDER BY type IN ('commit', 'event'), rank, so, type, ref) AS pos, * FROM (\n"
    printf '  SELECT *, row_number() OVER (PARTITION BY type, ref ORDER BY so) AS dup FROM r\n'
    printf ") t WHERE dup = 1 AND %s;\n" "$where"
    # the page of them
    printf 'CREATE TEMP TABLE top AS SELECT * FROM temp.ranked t WHERE 1%s ORDER BY pos%s%s;\n' "$page" "$lim" "$off"
    printf 'CREATE TEMP TABLE more AS SELECT %s AS m FROM temp.top;\n' "$more"
    printf 'DELETE FROM temp.top WHERE (SELECT m FROM temp.more) AND pos = (SELECT max(pos) FROM temp.top);\n'
    # the snippets of those rows only
    printf 'CREATE TEMP TABLE snips(type, so, rid, snip);\nINSERT INTO snips\n'
    sep=""
    for k in "${!ords[@]}"; do
      read -r q j <<< "${ords[$k]}"
      printf '%s%s' "$sep" "$(_sr_snip_sql "$q" "$j")"
      sep=$'\nUNION ALL\n'
    done
    printf ';\n'
    # what was made: the rows ranked and kept, the snippets (dsm -d says)
    printf "SELECT 'counts', (SELECT count(*) FROM temp.top), (SELECT count(*) FROM temp.snips), (SELECT m FROM temp.more), (SELECT count(*) FROM temp.ranked);\n"
    # MATCH TYPE STORE SNIPPET, then the keys: the table's order; a snippet on one line, its runs of
    # blanks one space
    printf "SELECT t.ref, t.type, t.store, trim(replace(replace(replace(replace(replace(COALESCE(s.snip, t.title, ''), char(10), ' '), char(13), ''), '    ', ' '), '  ', ' '), '  ', ' ')), replace(t.title, char(10), ' '), t.kind, t.state, t.unit_id, t.date, t.path, t.url, t.store_id%s\n" "$extra"
    printf 'FROM temp.top t LEFT JOIN temp.snips s ON s.type = t.type AND s.so = t.so AND s.rid = t.rid ORDER BY t.pos;\n'
  } > "$tmp"
  out=$(_idx_sqlite -batch -noheader -list -separator "$US" -nullvalue '' "${dbs[0]}" < "$tmp" 2>&1) || {
    rm -f "$tmp"
    _idx_bind_end
    if [[ "$out" =~ (fts5: syntax error near \"[^\"]*\"|unterminated string|malformed MATCH[^$'\n']*) ]]; then
      cli_usage_err "the query is not one FTS5 reads (${BASH_REMATCH[1]}): ${words[*]}; quote a word to look for it as written, or dsm search --grep"
    fi
    anfs_fail 1 "dsm search: $(head -3 <<< "$out")"
  }
  rm -f "$tmp"
  _idx_bind_end
  line="${out%%$'\n'*}"
  if [[ "$out" == *$'\n'* ]]; then out="${out#*$'\n'}"; else out=""; fi
  IFS="$US" read -r _ k j more total <<< "$line"
  anfs_debug "search: $k rows kept, $j snippets made"
  # nothing found for one quoted argument of several words: it was one phrase (anfs-rbv2c). The
  # words' count first; emptiness without a substitution (one over the whole output is quadratic)
  if [[ ${#words[@]} -eq 1 && "${words[0]}" == *[[:space:]]* && "$out" != *[![:space:]]* ]]; then
    local -a split=()
    local phrase="${words[0]//\"/}"
    read -ra split <<< "$phrase"
    anfs_note "nothing has \"$phrase\" as one phrase, its words in that order: drop the quotes to look for each word (dsm search ${split[*]})"
  fi
  if $SR_BASHF; then
    # anfs_table's filters, and its page, over what the WHERE kept
    if [[ -n "$out" ]]; then printf '%s\n' "$out"; else printf ''; fi | anfs_table
    return 0
  fi
  if [[ -n "$lim" ]]; then
    # more after the page: its last row's cursor (its group, rank, store, type, ref), those columns
    # cut from every row
    local -a lines=() f=()
    local next="" i
    [[ -z "$out" ]] || mapfile -t lines <<< "$out"
    if [[ "$more" == 1 && ${#lines[@]} -gt 0 ]]; then
      IFS="$US" read -ra f <<< "${lines[-1]}$US" || true
      anfs_list_cursor "${f[12]:-}" "${f[13]:-}" "${f[14]:-}" "${f[1]:-}" "${f[0]:-}"
      next="$REPLY"
    fi
    for i in "${!lines[@]}"; do lines[i]="${lines[$i]%"$US"*"$US"*"$US"*}"; done
    out=""
    [[ ${#lines[@]} -eq 0 ]] || out=$(printf '%s\n' "${lines[@]}")
    anfs_list_paged "$next" "$total"
  else
    anfs_list_paged "" "$total"
  fi
  if [[ -n "$out" ]]; then printf '%s\n' "$out"; else printf ''; fi | anfs_table
}

# --- dsm search --grep: the files, through rg ---------------------------------------------------

# What a file of a store is to --grep (one line of awk per path read; the index's kinds,
# _idx_kind, and its rows' columns), and the row it makes: MATCH TYPE STORE SNIPPET and the keys,
# after a sort key (the store's place, the type's, the path). The front matter (or a notice's YAML)
# gives the id, title, kind, state, unit and date; a document's title is else its first heading; a
# question is the one whose entry the match is in. The match line is the snippet, its matches marked
# « » (rg's), cut to the words around the first
# shellcheck disable=SC2016
_SR_GREP_AWK='
function unq(v) {
  sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
  if (v ~ /^".*"$/) { v = substr(v, 2, length(v) - 2); gsub(/\\"/, "\"", v) }
  else if (v ~ /^\047.*\047$/) { v = substr(v, 2, length(v) - 2); gsub(/\047\047/, "\047", v) }
  else sub(/[ \t]+#.*$/, "", v)
  return v
}
# the records (RECS: dir:noun:kind:idrule:state:unit:quire, space-separated; state and unit the
# fields its kind names as roles, quire its Quire type/kind; NST the field of a notice state, the
# register kind role), all in records/ (RDIR): a .md with no dot in its stem is a record ("rec":
# its kind by its front matter, recof), <id>.qa.yml questions, <id>.yml a notice, another .md an
# attachment (a document), any other file nothing; a .md elsewhere a document
function kindof(rel,   base, stem, sub2) {
  base = rel; sub(/^.*\//, "", base); stem = base; sub(/\.md$/, "", stem)
  if (substr(rel, 1, length(RDIR) + 1) == RDIR "/") {
    sub2 = substr(rel, length(RDIR) + 2)
    if (sub2 ~ /^[^\/]+\/.*\.md$/) return "doc"
    if (sub2 ~ /\//) return ""
    if (sub2 ~ /\.qa\.yml$/) return "qa"
    if (sub2 ~ /\.yml$/) return "notice"
    if (sub2 ~ /\.md$/) return (stem ~ /\./) ? "doc" : "rec"
    return ""
  }
  if (rel ~ /\.md$/) return "doc"
  return ""
}
# the kind of the record whose front matter M holds (its Quire type and kind: RQ), into RI; its
# noun, or doc (a document of a kind no tool keeps)
function recof(   i, q) {
  q = M["type"] "/" M["kind"]
  for (i = 1; i <= NREC; i++) if (RQ[i] == q) { RI = i; return RN[i] }
  for (i = 1; i <= NREC; i++) if (RQ[i] == M["type"]) { RI = i; return RN[i] }
  # a type that is a kind (type: unit, of Quire 2)
  for (i = 1; i <= NREC; i++) if (RQ[i] == "document/" M["type"]) { RI = i; return RN[i] }
  return "doc"
}
# the file <f>: its keys into M[], a heading into H, the question around line <ln> into QID, QP
function meta(f, type, ln,   line, n, fm, k, v, yml) {
  split("", M); H = ""; QID = ""; QP = ""; n = 0; fm = 0; yml = (f ~ /\.yml$/)
  while ((getline line < f) > 0) {
    n++
    sub(/\r$/, "", line)
    if (!yml) {
      if (n == 1 && line ~ /^---[ \t]*$/) { fm = 1; continue }
      if (fm && line ~ /^(---|\.\.\.)[ \t]*$/) { fm = 0; if (M["title"] != "") break; continue }
      if (!fm) { if (line ~ /^# /) { H = line; sub(/^#[ \t]+/, "", H); break } if (n > 400) break; continue }
    }
    if (type == "qa") {
      if (n > ln) break
      if (line ~ /^[ \t]*- id:[ \t]/) { v = line; sub(/^[ \t]*- id:/, "", v); QID = unq(v); QP = "" }
      else if (line ~ /^[ \t]+prompt:[ \t]/) { v = line; sub(/^[ \t]+prompt:/, "", v); QP = unq(v) }
    }
    if (line ~ /^[A-Za-z_][A-Za-z0-9_]*:/) {
      k = line; sub(/:.*$/, "", k); v = line; sub(/^[^:]*:/, "", v)
      if (!(k in M)) M[k] = unq(v)
    }
    if (yml && type != "qa" && n > 200) break
  }
  close(f)
}
function cut(t,   n, w, i, at, a, b, out) {
  gsub(/[\t\r]/, " ", t); gsub(/  +/, " ", t); sub(/^ /, "", t); sub(/ $/, "", t)
  if (length(t) <= 200) return t
  n = split(t, w, " "); at = 1
  for (i = 1; i <= n; i++) if (index(w[i], "«")) { at = i; break }
  a = at - 8; if (a < 1) a = 1
  b = a + 22; if (b > n) b = n
  out = (a > 1) ? "…" : ""
  for (i = a; i <= b; i++) out = out (i > a ? " " : "") w[i]
  return out ((b < n) ? "…" : "")
}
BEGIN {
  FS = US
  NREC = split(RECS, rr, " ")
  for (i = 1; i <= NREC; i++) { split(rr[i], f, ":"); RD[i] = f[1]; RN[i] = f[2]; RK[i] = f[3]; RID[i] = f[4]; RSF[i] = f[5]; RUF[i] = f[6]; RQ[i] = f[7]; ORD[f[2]] = i }
  split("doc qa notice", o, " "); for (i in o) ORD[o[i]] = NREC + i
}
{
  path = $1; ln = $2 + 0; text = $0; sub(/^[^\037]*\037[^\037]*\037/, "", text)
  rel = substr(path, length(DIR) + 2)
  type = kindof(rel)
  if (type == "") next
  got = 0
  if (type == "rec") { meta(path, type, ln); got = 1; type = recof() }
  if (index(" " WANT " ", " " type " ") == 0) next
  if (!got) meta(path, type, ln)
  base = rel; sub(/^.*\//, "", base); stem = base; sub(/\.(md|qa\.yml|yml)$/, "", stem)
  nid = split(stem, ip, "-"); fid = (nid >= 2) ? ip[1] "-" ip[2] : stem
  ref = ""; title = ""; kind = ""; state = ""; unit = ""; date = ""; url = ""
  if (type == "doc") {
    # its kind: the kind of a Quire document (type document), else (before Quire 3) its type
    ref = rel; title = (M["title"] != "") ? M["title"] : H; kind = (M["type"] == "document") ? M["kind"] : M["type"]
    if (BASE != "") url = BASE "/docs/" rel Q
  } else if (type == "qa") {
    it = (M["record_id"] != "") ? M["record_id"] : fid
    ref = (QID != "") ? it "#" QID : it; title = QP
    d = rel; sub(/\/[^\/]*$/, "", d)
    for (i = 1; i <= NREC; i++) if (RD[i] == d && BASE != "") url = BASE "/" RK[i] "/" it Q
  } else if (type == "notice") {
    ref = (M["id"] != "") ? M["id"] : stem; title = M["title"]; state = (NST != "") ? M[NST] : ""
    date = substr(M["posted_at"], 1, 10); if (BASE != "") url = BASE "/register/" ref Q
  } else {
    # a record: its id (from the front matter, else from its name: a prefix id is two words, or the
    # stem), its title (else its heading), the kind and created_at (its day) of its fields, its
    # state and unit the fields its kind names as roles
    ref = (M["id"] != "") ? M["id"] : ((RID[RI] == "engine") ? fid : stem)
    title = (M["title"] != "") ? M["title"] : H; kind = M["kind"]; state = (RSF[RI] != "") ? M[RSF[RI]] : ""
    unit = (RUF[RI] != "") ? M[RUF[RI]] : ""; date = substr(M["created_at"], 1, 10); if (BASE != "") url = BASE "/" RK[RI] "/" ref Q
  }
  gsub(/[\037\n]/, " ", title)
  printf "%d%s%d%s%s%s", SO, US, ORD[type], US, rel, US
  printf "%s%s%s%s%s%s%s%s%s%s", ref, US, type, US, LABEL, US, cut(text), US, title, US
  printf "%s%s%s%s%s%s%s%s%s%s%s%s%s\n", kind, US, state, US, unit, US, date, US, path, US, url, US, SID
}
'

# dsm search --grep <pattern...> (the words one regular expression: rg's, smart case): the stores'
# files, the same walk as _sr_cmd's, the rows _SR_GREP_AWK makes, a ref once (the nearest store's),
# the list's filters and page (anfs_table's)
_sr_grep_cmd() {
  local -a words=("$@") chain=() rg=(rg --no-messages --no-heading --with-filename -n -m1 --color never)
  local k j w rc=0 out err pat
  [[ ${#words[@]} -gt 0 ]] || cli_usage_err "give a word to look for"
  [[ -z "${CLI_OPT[since]:-}" ]] || cli_usage_err "--since is the index's: dsm search without --grep"
  anfs_require rg "dsm search --grep: its system package, ripgrep"
  # the words: one pattern
  pat="${words[*]}"
  rg+=(-S)
  _sr_types; SR_WANT=" $REPLY "
  SR_WANT="${SR_WANT/ commit / }" SR_WANT="${SR_WANT/ event / }"
  _ANFS_TABLE_EMPTY="nothing matches"
  [[ -n "${SR_WANT// /}" ]] || { printf '' | anfs_table; return 0; }
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  if [[ "${CLI_OPT[here]:-false}" == true ]]; then CHAIN=(); else _store_chain "${FMT_PI:-}"; fi
  chain=("${CHAIN[@]}")
  [[ ${#chain[@]} -gt 0 ]] || chain=("${FMT_PI:-}")
  _dsm_tmp dsm-grep; err="$REPLY"
  _rec_kind_role register state; local nst="$REPLY"
  out=$(
    for k in "${!chain[@]}"; do
      j="${chain[$k]}"
      if (( k > 0 )); then
        FMT_SRC="${P_SCANON[$j]}"
        _rec_in_store "$FMT_SRC" || continue
      fi
      local base="" q="" label="" sid=""
      if [[ -n "${ANFS_DSM_UI_URL:-}" ]]; then
        _fmt_ui_base "$j"; base="$REPLY"
      fi
      [[ -z "$j" ]] || label="${P_NAME[$j]}" sid="${P_STORE[$j]}"
      "${rg[@]}" --field-match-separator "$US" -g '*.md' -g '*.yml' -r '«$0»' -e "$pat" -- "$FMT_SRC" 2>>"$err" | awk -v US="$US" -v DIR="$FMT_SRC" -v SO="$k" -v WANT="$SR_WANT" -v BASE="$base" -v Q="$q" -v RECS="$SR_RECS" -v RDIR="$DSM_RECORDS_DIR" -v NST="$nst" \
          -v LABEL="$label" -v SID="$sid" "$_SR_GREP_AWK"
    done | LC_ALL=C sort -t "$US" -k1,1n -k2,2n -k3,3 |
      awk -v US="$US" '
        BEGIN { FS = US }
        { key = $5 US $4; if (key in seen) next; seen[key] = 1
          sub(/^[^\037]*\037[^\037]*\037[^\037]*\037/, ""); print }'
  ) || rc=$?
  if [[ -s "$err" ]]; then
    local msg
    msg=$(head -5 "$err")
    rm -f "$err"
    # rg names what in the pattern it cannot read
    [[ "$msg" != *"regex parse error"* && "$msg" != *"error parsing"* ]] || cli_usage_err "the pattern is not one rg reads: $msg"
    anfs_warn "rg: ${msg%%$'\n'*}"
  fi
  rm -f "$err"
  # anfs_table's filters and page (by MATCH: the files' order)
  if [[ -n "$out" ]]; then printf '%s\n' "$out"; else printf ''; fi | anfs_table
}
