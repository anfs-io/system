#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and the commands' (I_*, U_*, R_*, PG_*, DV_*)
# wim's reads: the units' feature catalogs and generated lists, and the commands that read the
# store (list: its items, units, features and decisions; show, render, count). Sourced by bin/wim
# after wim.sh.
#
#   _itm_rows_load        every unit's feature catalog, into ROWS and R_* (below)
#   _itm_unit_block <u>   the generated list of a unit's items
#   _itm_cmd_list, _itm_cmd_show, _itm_cmd_feature, _itm_cmd_unit_list, _itm_cmd_unit_render,
#   _itm_cmd_count, _itm_cmd_decision

# A record's text on stdin, its body (below its front matter, the blank lines it opens with left
# out) on stdout: what dsm record update --body-from takes
_itm_body_of() {
  awk 'NR == 1 && /^---[[:space:]]*$/ { fm = 1; next }
       fm && /^(---|\.\.\.)[[:space:]]*$/ { fm = 0; lead = 1; next }
       fm { next }
       lead && /^[[:space:]]*$/ { next }
       { lead = 0; print }'
}

# What each item blocks: the items whose blocked_by_ids names it, into BLOCKS[id] (space-separated)
_itm_blocks() {
  local id a
  declare -gA BLOCKS=()
  for id in "${IT_IDS[@]}"; do
    for a in ${IT_BLOCKED_BY[$id]}; do BLOCKS[$a]="${BLOCKS[$a]:+${BLOCKS[$a]} }$id"; done
  done
}

# An item's trailered commits as "repo@sha" words into REPLY
_itm_commit_words() { REPLY="${PG_WORDS[$1]:-}"; }

# --- list ----------------------------------------------------------------------------------------

# --needs <who>: needs: is person or a list holding it (FORMAT.md 2.3), its field the list's words
# space-joined, so each value (a line of the filter, its commas or) also matches as one word of
# several
_itm_needs_filter() {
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

# The filter of a reference <key> (--epic_id falcon): each plain name in it the id of the item
# that has it (dsm's), so an item is named as wim names it anywhere; an id, a glob, a !<glob> kept
_itm_ref_filter() {
  local key="$1" line w out="" id
  [[ -n "${CLI_FILTER[$key]:-}" ]] || return 0
  while IFS= read -r line; do
    local -a ws=() got=()
    IFS=',' read -ra ws <<< "$line" || true
    for w in "${ws[@]}"; do
      if [[ "$w" =~ $IM_NAME_RE ]] && id=$(_dsm_self record show "$w" "${IM_SARGS[@]}" --json 2>/dev/null </dev/null | jq -r '.id // empty' 2>/dev/null) && [[ -n "$id" ]]; then
        got+=("$id")
      else
        got+=("$w")
      fi
    done
    local IFS=,
    out+="${out:+$'\n'}${got[*]}"
  done <<< "${CLI_FILTER[$key]}"
  CLI_FILTER[$key]="$out"
}

# What can start, first first (wim list --unblocked's order, and graph show's recommended item:
# its head): by priority, then by what it unblocks, then the oldest
_ITM_UNBLOCKED_SORT="priority,-unblocks_count,created_at"

# wim list [dir]: the items of the store and what is derived of them (progress, the graph); --up
# the stores above too, nearest first; --at as a commit held them (no progress)
# The kind wim list's rows are, from --kind (crag Q14: the type from the record, its kind's): item
# (none given, or the item's kinds), or a kind of Quire's document wim keeps (a unit, a unit's
# part: the index and part capabilities), into REPLY; the kinds of two types, or two of the
# document's (each its own columns), a usage error
_itm_list_kind() {
  local line v t="" k="" all=""
  REPLY=item
  [[ -n "${CLI_FILTER[kind]:-}" ]] || return 0
  while IFS= read -r line; do all+="${all:+,}$line"; done <<< "${CLI_FILTER[kind]}"
  for v in ${all//,/ }; do
    # a glob, a !: the items' (their kinds are words)
    [[ "$v" =~ ^[a-z][a-z0-9_-]*$ ]] || { t="${t:-item}"; [[ "$t" == item ]] || break; continue; }
    _itm_schema_document
    if dsm_schema_kind_type "$v" $IM_TYPES && [[ "$REPLY" == document ]]; then
      dsm_schema_capable document index "$v" || dsm_schema_capable document part "$v" ||
        cli_usage_err "--kind $v: a document's, listed by dsm document list --kind $v; the item engine's documents: ${IM_DOC_KINDS// /, }"
      [[ -z "$t" || "$t" == "$v" ]] || cli_usage_err "--kind: one kind of the document at a time (${IM_DOC_KINDS// /, }), or the items'"
      t="$v"
    else
      [[ -z "$t" || "$t" == item ]] || cli_usage_err "--kind: the items' kinds, or one of the document's (${IM_DOC_KINDS// /, }): not both"
      t=item
    fi
  done
  [[ -z "$t" || "$t" == item || "$all" == "$t" ]] || cli_usage_err "--kind: one kind of the document at a time (${IM_DOC_KINDS// /, }), or the items'"
  REPLY="${t:-item}"
}

_itm_cmd_list() {
  _itm_source "${1:-}"
  _itm_list_kind
  local kind="$REPLY"
  # a unit, its features and decisions are documents (dsm document list --kind); the items alone
  # are dsm item list's
  [[ "$kind" == item || "${CLI_COMMAND:-}" != "item list" ]] ||
    cli_usage_err "--kind $kind: a document's kind: dsm document list --kind $kind"
  [[ "$kind" != item || "${CLI_COMMAND:-}" != "document list" ]] ||
    cli_usage_err "--kind: the item engine's documents (${IM_DOC_KINDS// /, }), one at a time"
  case "$kind" in
    unit) cli_table_as unit "units"; _itm_list_doc_only; _itm_cmd_unit_list "$@"; return ;;
    feature) cli_table_as feature "features"; _itm_list_doc_only at; _itm_cmd_feature "$@"; return ;;
    decision) cli_table_as decision "decisions"; _itm_list_doc_only at; _itm_cmd_decision "$@"; return ;;
  esac
  _itm_source "${1:-}"
  # --unblocked: what can start now: the derived blocked false (graph.sh), the queue's state
  # (the store's last open state: ready) unless --state says, the first first (by priority, then by what it unblocks, then the oldest) unless --sort says
  if [[ "${CLI_OPT[unblocked]:-false}" == true ]]; then
    CLI_FILTER[blocked]="${CLI_FILTER[blocked]:+${CLI_FILTER[blocked]}$'\n'}false"
    if [[ -z "${CLI_FILTER[state]:-}" ]]; then _itm_schema; CLI_FILTER[state]="$IM_QUEUE"; fi
    [[ -n "${CLI_SORT:-}" ]] || CLI_SORT="$_ITM_UNBLOCKED_SORT"
  fi
  # --blocked-by: the blocked_by_ids key's filter (--after is the page's cursor)
  [[ -z "${CLI_OPT[blocked-by]:-}" ]] || CLI_FILTER[blocked_by_ids]="${CLI_FILTER[blocked_by_ids]:+${CLI_FILTER[blocked_by_ids]}$'\n'}${CLI_OPT[blocked-by]}"
  _itm_needs_filter
  _itm_ref_filter epic_id
  _itm_ref_filter parent_id
  _itm_ref_filter unit_id
  # --epic_id: the epic an item is in, its own or inherited from its parent (x-quire-inherit:
  # the list's effective_epic_id)
  if [[ -n "${CLI_FILTER[epic_id]:-}" ]]; then
    CLI_FILTER[effective_epic_id]="${CLI_FILTER[effective_epic_id]:+${CLI_FILTER[effective_epic_id]}$'\n'}${CLI_FILTER[epic_id]}"
    unset 'CLI_FILTER[epic_id]'
  fi
  if [[ "${CLI_OPT[up]:-false}" == true ]]; then
    [[ -z "${CLI_OPT[at]:-}" ]] || cli_usage_err "--at reads one store's past: not with --up"
    if [[ -z "${CLI_COLUMNS:-}" ]] && ! anfs_json_on && [[ "${_ANFS_TABLE:-}" != json ]]; then
      CLI_COLUMNS="id,store,kind,state,progress,unit,title"
    fi
  fi
  # --at: as a commit held the store (no git: wim's load); else the views. From a file: a pipe is
  # read a byte at a time
  if [[ -n "${CLI_OPT[at]:-}" ]]; then _itm_rows; anfs_rows_json $_ITM_LIST_OWN < "$REPLY" | anfs_table; return; fi
  _itm_list_views
}

# The list's statements after the views (views.sql): first what each store needs read again,
# ?<US><its directory><US><entry> (an entry of no item of it, unresolved) and !<US><its
# directory> (commits naming its catalogs' rows); then =<US><its directory> and its items' rows, a
# line each, the list's columns (Quire's, then wim's: anfs_rows_sql) from itm_list_json (the
# records as written and what wim derives)
_itm_list_query() {
  local src="(SELECT value FROM dsm_params WHERE key = 'source')"
  anfs_rows_sql w.json
  REPLY="SELECT '?', $src, entry FROM itm_unknown;
SELECT '!', $src FROM itm_row_commits LIMIT 1;
SELECT '=', $src;
SELECT $REPLY FROM itm_list_json w ORDER BY w.n;"
}

# wim list through the views: the store's items (--up: and those above it, nearest first, in one
# dsm call), each its record's JSON and what wim derives, SQLite's, read in the list's columns
# (anfs_rows_json: Quire's, then wim's) through anfs_table. A store with an entry of no item of it
# is read again with its entries resolved (dsm record resolve: another store's item, or its own
# qualified: itm_ext); one whose catalogs' rows commits name is wim's load's (the catalogs are not
# in the index: _itm_rows)
_itm_list_views() {
  local f line src e
  local -a up=()
  local -A unk=() load=()
  [[ "${CLI_OPT[up]:-false}" != true ]] || up=(--up)
  _itm_list_query
  _itm_views "$REPLY" "${up[@]}"; f="$REPLY"
  if LC_ALL=C grep -q '^[?!]' "$f"; then
    while IFS="$US" read -r line src e; do
      case "$line" in
        '?') unk[$src]+="${unk[$src]:+ }$e" ;;
        '!') load[$src]=1 ;;
      esac
    done < <(LC_ALL=C grep '^[?!]' "$f")
    _itm_list_redo "$f" unk load; f="$REPLY"
  fi
  # from a file: bash reads a pipe a byte at a time
  LC_ALL=C grep -v '^[?!=]' "$f" > "$f.rows" || true
  anfs_table < "$f.rows"
}

# The views' output <file> with the stores in <unk> (directory: its entries to resolve) read again
# with them resolved, and those in <load> by wim's load, each in its place: into the file REPLY
# names
_itm_list_redo() {
  local f="$1" src="" out="" line seg="" q
  local -n _unk="$2" _load="$3"
  local -a order=()
  local -A have=() part=()
  _itm_tmpdir
  # each store's lines (after its @ or = line), in the order the stores came
  while IFS= read -r line; do
    case "$line" in
      [?!]*) continue ;;
      "=$US"*) src="${line#?"$US"}" ;;
    esac
    [[ -n "${have[$src]:-}" ]] || { have[$src]=1; order+=("$src"); }
    [[ -z "$line" ]] || part[$src]+="$line"$'\n'
  done < "$f"
  for src in "${!_unk[@]}" "${!_load[@]}"; do [[ -n "${have[$src]:-}" ]] || { have[$src]=1; order+=("$src"); }; done
  for src in "${order[@]}"; do
    if [[ -n "${_load[$src]:-}" ]]; then
      seg=$(IM_LARGS=("${src%/}") IM_SARGS=(--source "${src%/}") IM_LOADED="" IM_STORE_DONE="" IM_KNOWN_VER="" IM_KNOWN_SRC="" IM_ROWS_DONE=""
        _itm_rows; anfs_rows_json $_ITM_LIST_OWN < "$REPLY")
      out+="${seg:+$seg$'\n'}"
    elif [[ -n "${_unk[$src]:-}" ]]; then
      _itm_list_query; q="$REPLY"
      seg=$(IM_LARGS=("${src%/}") IM_SARGS=(--source "${src%/}")
        # shellcheck disable=SC2086 # the entries, words
        _itm_vext ${_unk[$src]}
        _itm_views "$q"; LC_ALL=C grep -v '^[?!=]' "$REPLY" || true)
      out+="${seg:+$seg$'\n'}"
    else
      out+="${part[$src]:-}"
    fi
  done
  printf '%s' "$out" > "$IM_TMP/list.redo"
  REPLY="$IM_TMP/list.redo"
}

# The blocked_by_ids entries <e>... of the store (IM_SARGS's) that name no item of it, resolved
# (graph.sh's _gr_resolve and _gr_ext: another store's done or dropped item, X; this store's own,
# qualified, R and its id; else none, never satisfied) as itm_ext's rows, into IM_VEXT
_itm_vext() {
  local e
  IM_VEXT=""
  _gr_resolve "$@"
  declare -gA GR_WHY=() GR_EXT=()
  for e in "$@"; do
    _itm_sqlq "$e"; local q="$REPLY"
    if _gr_ext "$e"; then IM_VEXT+="INSERT OR IGNORE INTO itm_ext VALUES ($q, 'X', NULL);"$'\n'
    elif [[ -n "$GX_OWN" ]]; then _itm_sqlq "$GX_OWN"; IM_VEXT+="INSERT OR IGNORE INTO itm_ext VALUES ($q, 'R', $REPLY);"$'\n'
    fi
  done
}

# The list's rows of the store (_itm_list_rows'), in the file REPLY names: kept in wim's cache
# beside its records (<name>.rows, <name>.rows.version the version it holds), so a store
# unchanged since is not derived again. A store whose blocked_by_ids entries name another store's items
# is derived every time (their states are that store's)
_itm_rows() {
  local line="" f
  if [[ -z "${CLI_OPT[at]:-}" ]] && _itm_cached "git,units:text,units:files" && [[ -f "$IM_CNAME.rows" ]] &&
    { IFS= read -r line < "$IM_CNAME.rows.version"; [[ "$line" == "$IM_CVER" ]]; } 2>/dev/null; then
    REPLY="$IM_CNAME.rows"
    return 0
  fi
  _itm_load
  _itm_tmpdir
  f="$IM_TMP/rows.$RANDOM$RANDOM"
  _itm_list_rows > "$f"
  if [[ -z "${CLI_OPT[at]:-}" && -n "${IM_CNAME:-}" && ${#GR_UNK[@]} -eq 0 ]]; then
    # the rows, then the version they are of (a reader checks the version first, then reads the
    # rows: a version that names them is written after them)
    rm -f -- "$IM_CNAME.rows.version"
    cp -- "$f" "$IM_CNAME.rows.$$.new" 2>/dev/null && mv -- "$IM_CNAME.rows.$$.new" "$IM_CNAME.rows" 2>/dev/null &&
      printf '%s\n' "$IM_CVER" > "$IM_CNAME.rows.version" 2>/dev/null
    rm -f -- "$IM_CNAME.rows.$$.new"
  fi
  REPLY="$f"
}

# What wim derives of an item over its record (the views' itm_list_json gives the same), in the
# order _itm_list_rows gives it after the record's JSON (anfs_rows_json's keys)
_ITM_LIST_OWN="id name state progress path needs_line needs_at blocks merged unmerged branches commits done_tasks_count tasks_count url store blocked depth unblocks_count version effective_epic_id rollup_count rollup_done_count"

# The list's rows of the loaded store, a line each: its record's front matter as JSON, then
# _ITM_LIST_OWN's values (anfs_rows_json's form)
_itm_list_rows() {
  local id progress ee
  # what Quire's declarations derive (an epic's done and progress, an inherited epic), before the
  # graph: a derived done satisfies what it blocks
  _itm_derive_states
  _itm_blocks
  _gr_derive
  # _itm_progress_of and _itm_commit_words, inline (a row each: no call)
  for id in "${IT_IDS[@]}"; do
    if [[ -n "${RU_TOTAL[$id]+x}" ]]; then progress="${RU_DONE[$id]}/${RU_TOTAL[$id]}"
    elif [[ -n "${PG_BRANCH[$id]:-}" || ${PG_OPEN[$id]:-0} -gt 0 ]]; then progress=active
    elif [[ ${PG_MERGED[$id]:-0} -gt 0 ]]; then progress=merged
    else progress=""
    fi
    _itm_value_of "$id" epic_id; ee="$REPLY"
    REPLY="${PG_WORDS[$id]:-}"
    anfs_row "${IT_FM[$id]:-"{}"}" "$id" "${IT_WORD[$id]}" "${IT_STATE[$id]}" "$progress" "${IT_PATH[$id]}" "${B_NEEDS[$id]:-}" \
      "${B_NEEDS_AT[$id]:-}" "${BLOCKS[$id]:-}" "${PG_MERGED[$id]:-0}" "${PG_OPEN[$id]:-0}" "${PG_BRANCH[$id]:-}" \
      "$REPLY" "${B_DONE[$id]:-}" "${B_TOTAL[$id]:-}" "${IT_URL[$id]}" "${_IM_RSTORE:-}" \
      "${DV_BLOCKED[$id]}" "${DV_DEPTH[$id]}" "${DV_UNBLOCKS[$id]}" "${IT_BLOB[$id]:-}" \
      "$ee" "${RU_TOTAL[$id]:-}" "${RU_DONE[$id]:-}"
  done
}

# --- show ----------------------------------------------------------------------------------------

# Item <id> of the store through the views (views.sql), for a show: its arrays (I_*, B_*, PG_*,
# DV_*, BLOCKS; IT_STATE of the items its blocked_by_ids name, GR_WHY of those not satisfied) and
# IT_IDS of it alone, as _itm_load and _gr_derive would have them. Every item's lines are kept
# in wim's cache under the store's version (IM_KNOWN_VER: dsm record show's), so the next show
# at that version asks dsm nothing more; a store with entries of no item of it (another store's:
# resolved, dsm record resolve) is read for the item each time. 1 when the store's catalogs' rows
# are named by commits (their progress is wim's load's) or the views have no such item
_itm_load_views_one() {
  local id="$1" q f line all=true cf="" ver="" h src="(SELECT value FROM dsm_params WHERE key = 'source')"
  local -a v=() unk=()
  _itm_tmpdir
  declare -gA GR_WHY GR_EXT
  if [[ -n "${IM_KNOWN_VER:-}" && -n "${IM_KNOWN_SRC:-}" ]]; then
    h=$(printf '%s' "$IM_KNOWN_SRC" | git hash-object --stdin) || h=""
    cf="$ANFS_DSM_CACHE_HOME/items/${h:0:16}.show"
    ver="# dsm-item views $(_itm_views_sum) $IM_KNOWN_VER"
    if [[ -n "$h" && -f "$cf" ]] && { IFS= read -r line < "$cf"; [[ "$line" == "$ver" ]]; } 2>/dev/null; then
      f="$IM_TMP/show.one"
      LC_ALL=C grep -F -- "$US$id$US" "$cf" > "$f" || true
      _itm_views_one_read "$id" "$f"
      return
    fi
  fi
  _itm_sqlq "$id"; q="$REPLY"
  # every item's lines (for the cache), or this one's
  _itm_views_one_query "1"; local query="$REPLY"
  _itm_views "$query"; f="$REPLY"
  if LC_ALL=C grep -q '^[!?]' "$f"; then
    LC_ALL=C grep -q '^!' "$f" && return 1
    mapfile -t unk < <(LC_ALL=C grep '^?' "$f" | cut -d"$US" -f2)
    _itm_vext "${unk[@]}"
    _itm_views_one_query "x.id = $q" "i.id = $q" "h.x = $q"; _itm_views "$REPLY"; f="$REPLY"
    all=false
  fi
  if $all && [[ -n "$cf" ]]; then
    mkdir -p -m 700 -- "${cf%/*}" 2>/dev/null &&
      { printf '%s\n' "$ver"; cat -- "$f"; } > "$cf.$$.new" 2>/dev/null && mv -- "$cf.$$.new" "$cf" 2>/dev/null
    rm -f -- "$cf.$$.new"
  fi
  LC_ALL=C grep -F -- "$US$id$US" "$f" > "$IM_TMP/show.one" || true
  _itm_views_one_read "$id" "$IM_TMP/show.one"
}

# The sum of wim's views (views.sql) and the show's query: what makes the show's cache
_itm_views_sum() {
  [[ -n "${_IM_VIEWS:-}" ]] || _IM_VIEWS=$(< "$ANFS_DSM_LIB_HOME/commands/item-views.sql")
  _itm_views_one_query 1
  REPLY=$(printf '%s\n%s' "$_IM_VIEWS" "$REPLY" | git hash-object --stdin)
  printf '%s' "${REPLY:0:12}"
}

# The show's statements after the views, for the items <cond> chooses (an SQL condition on x.id,
# 1 for every item; [icond] the same on i.id; [hcond] on h.x, the item named): ! (commits name a
# catalog's row), ? (an entry of no item of the store), then each item's I (its values), N (the
# items its epic_id and parent_id name: id, name, title), H (the items naming it: items by
# epic_id, children by parent_id), E (its entries) and C (its commits) lines, each with the item's
# id second
_itm_views_one_query() {
  local c="$1" ic="${2:-1}" hc="${3:-1}" src="(SELECT value FROM dsm_params WHERE key = 'source')"
  REPLY="SELECT '!' FROM itm_row_commits LIMIT 1;
SELECT DISTINCT '?', x.e FROM itm_entries x WHERE $c AND x.e IN (SELECT entry FROM itm_unknown);
SELECT 'I', l.id, l.name, l.kind, l.path, substr(l.path, length($src) + 1), l.version, l.url, l.state, l.progress, l.title,
  l.unit_id, l.priority, l.needs, replace(coalesce(i.markers ->> '\$.\"Needs the person\".text', ''), char(10), char(30)),
  l.needs_at, l.created_at, l.closed_at, l.done_tasks_count, l.tasks_count, l.merged, l.unmerged, l.blocked_by_ids, l.blocks,
  l.tags, l.repo_names, l.branches, l.commits, l.blocked, l.depth, l.unblocks_count, l.store, l.epic_id, l.parent_id,
  l.effective_epic_id, l.rollup_count, l.rollup_done_count
FROM itm_list l JOIN itm_items i ON i.id = l.id WHERE $ic;
SELECT 'N', i.id, t.id, t.name, t.title FROM itm_items i JOIN itm_items t ON t.id IN (i.epic_id, i.parent_id, i.effective_epic_id) WHERE $ic;
SELECT 'H', h.x, h.rel, h.id, h.state, h.title FROM (
  SELECT epic_id AS x, 'items' AS rel, id, state, title, n FROM itm_items WHERE epic_id <> ''
  UNION ALL SELECT parent_id, 'children', id, state, title, n FROM itm_items WHERE parent_id <> '') h
WHERE $hc ORDER BY h.rel, h.n;
SELECT 'E', x.id, x.e, g.e, (u.x IS NOT NULL), coalesce(i.state, ''), (i.id IS NOT NULL)
FROM itm_entries x JOIN itm_edges g ON g.x = x.id AND g.e = coalesce((SELECT own FROM itm_ext t WHERE t.entry = x.e AND t.kind = 'R'), x.e)
  LEFT JOIN itm_unsat u ON u.x = g.x AND u.e = g.e LEFT JOIN itm_items i ON i.id = g.e
WHERE $c ORDER BY x.n, x.k;
SELECT 'C', id, repo, short_sha, CASE merged WHEN 1 THEN 'merged' ELSE 'open' END,
  replace(replace(replace(subject, char(29), ' '), char(31), ' '), char(10), ' ')
FROM itm_commits x WHERE $c ORDER BY id, rpos, merged DESC, cpos, xpos;"
}

# Item <id>'s lines of the show's query (file <f>: its I, E and C lines) into its arrays; 1 when
# there is no I line
_itm_views_one_read() {
  local id="$1" f="$2" line by="" found=false
  local -a v=()
  _itm_reset
  declare -gA DV_BLOCKED=() DV_BY=() DV_DEPTH=() DV_UNBLOCKS=() DV_CYCLE=() BLOCKS=() IM_HAS=()
  declare -gA IM_INH=() RU_TOTAL=() RU_DONE=()
  IM_DERIVED=1
  while IFS= read -r line; do
    IFS="$US" read -ra v <<< "$line" || true
    [[ "${v[1]:-}" == "$id" ]] || continue
    case "${v[0]}" in
      I)
        found=true
        v+=("" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "")
        IT_WORD[$id]="${v[2]}" IT_ALIAS[$id]="${v[2]}" IT_KIND[$id]="${v[3]}" IT_PATH[$id]="${v[4]}" IT_FILE[$id]="${v[5]}"
        IT_BLOB[$id]="${v[6]}" IT_URL[$id]="${v[7]}" IT_STATE[$id]="${v[8]}" IT_TITLE[$id]="${v[10]}" IT_UNIT[$id]="${v[11]}"
        IT_PRIORITY[$id]="${v[12]}" IT_NEEDS[$id]="${v[13]}" B_NEEDS[$id]="${v[14]//$'\x1e'/$'\n'}" B_NEEDS_AT[$id]="${v[15]}"
        IT_CREATED[$id]="${v[16]}" IT_CLOSED[$id]="${v[17]}" B_DONE[$id]="${v[18]}" B_TOTAL[$id]="${v[19]}"
        (( ${v[20]:-0} == 0 )) || PG_MERGED[$id]="${v[20]}"
        (( ${v[21]:-0} == 0 )) || PG_OPEN[$id]="${v[21]}"
        IT_BLOCKED_BY[$id]="${v[22]}" BLOCKS[$id]="${v[23]}" IT_TAGS[$id]="${v[24]}" IT_REPOS[$id]="${v[25]}"
        [[ -z "${v[26]}" ]] || PG_BRANCH[$id]="${v[26]}"
        [[ -z "${v[27]}" ]] || PG_WORDS[$id]="${v[27]}"
        DV_BLOCKED[$id]="${v[28]}" DV_DEPTH[$id]="${v[29]}" DV_UNBLOCKS[$id]="${v[30]}" DV_CYCLE[$id]=false
        _IM_RSTORE="${v[31]}"
        IT_LINKS[$id]="${v[32]:+epic_id=${v[32]}}${v[33]:+${v[32]:+ }parent_id=${v[33]}}"
        # what the views derive: an inherited epic, a rollup's counts (_itm_derive's arrays)
        [[ -n "${v[32]}" || -z "${v[34]}" ]] || IM_INH[$id]="epic_id=${v[34]}"
        [[ -z "${v[35]}" ]] || RU_TOTAL[$id]="${v[35]}" RU_DONE[$id]="${v[36]}" ;;
      N) IT_WORD[${v[2]}]="${v[3]:-}" IT_TITLE[${v[2]}]="${v[4]:-}" ;;
      H) IM_HAS[${v[2]}]+="${v[3]}$US${v[4]:-}$US${v[5]:-}$GS" ;;
      E)
        # an entry as written, the item it names (its own id when qualified), unsatisfied, that
        # item's state, whether it is one of the store's
        if [[ "${v[6]:-0}" == 1 ]]; then
          IT_STATE[${v[3]}]="${v[5]}"
          [[ "${v[4]}" != 1 ]] || GR_WHY[${v[3]}]="open: ${v[5]:-no state}"
        fi
        [[ "${v[4]}" != 1 ]] || by+="${by:+ }${v[3]}" ;;
      C) PG_COMMITS[$id]+="${v[2]}$US${v[3]}$US${v[4]}$US${v[5]:-}$GS" ;;
    esac
  done < "$f"
  $found || return 1
  DV_BY[$id]="$by"
  IT_IDS=("$id")
  IM_SRC="${IT_PATH[$id]%/"${IT_FILE[$id]}"}"
  IM_LOADED=1 IM_VIEWS_ONE="$id"
}

# wim show <ref>: one item, unit or catalog row: its fields, what git says of it (progress), what
# the graph derives of it, its files, documents and refs (dsm record show's)
_itm_cmd_show() {
  local ref="$1" id json="" t p
  FOUND=""
  _itm_source "${CLI_OPT[source]:-}" "$ref"
  # an item or unit dsm finds by the ref (its id, alias or path): its record and the store's
  # version at once (the load then wim's cache's, when it holds that version); else (a
  # catalog's row) found among what is loaded
  if [[ "$ref" != *#* ]] && json=$(_dsm_self record show "$ref" "${IM_SARGS[@]}" --json 2>/dev/null </dev/null) &&
    IFS="$US" read -r t id IM_KNOWN_VER p < <(jq -r --arg us "$US" '[.type // "", .id // "", .version // "", .path // ""] | join($us)' <<< "$json") &&
    [[ ( "$t" == items || "$t" == units ) && -n "$id" ]]; then
    # the store's directory: the record's less its place (items/, units/: the kinds')
    if [[ "$t" == units ]]; then IM_KNOWN_SRC="${p%/"$IM_UDIR"/*}" FOUND=unit; else IM_KNOWN_SRC="${p%/"$IM_IDIR"/*}" FOUND=item; fi
    [[ "$IM_KNOWN_SRC" != "$p" ]] || IM_KNOWN_SRC=""
    # an item: its values through the views (else every record, wim's load)
    [[ "$FOUND" == item ]] && _itm_load_views_one "$id" || _itm_load
    [[ -n "${IT_FILE[$id]+x}" || -n "${UT_FILE[$id]+x}" ]] || FOUND=""
  fi
  if [[ -z "${FOUND:-}" ]]; then
    json=""
    _itm_load
    if ! _itm_find "$ref"; then
      anfs_fail_next "$EX_NOTFOUND" "dsm item list" "$ref: no item, unit or feature of the store has that id, name or path"
    fi
    id="$REPLY"
  fi
  local url=""
  case "$FOUND" in
    row) url="${UT_URL[${R_UNIT[$id]}]:-}" ;;
    unit) url="${UT_URL[$id]}" ;;
    item) url="${IT_URL[$id]}" ;;
  esac
  if [[ "${CLI_OPT[url]:-false}" == true ]]; then
    [[ -n "$url" ]] || anfs_fail_next 69 "dsm config update ANFS_DSM_UI_URL=<the ui's address>" "no ui address here: ANFS_DSM_UI_URL is empty"
    printf '%s\n' "$url"
    return 0
  fi
  if [[ "$FOUND" == row ]]; then _itm_show_row "$id" "$url"; return 0; fi
  # what dsm says of the record: its files, documents, refs, backlinks, body, sections, fields
  [[ -n "$json" ]] || json=$(_itm_dsm record show "$id" "${IM_SARGS[@]}" --json)
  if [[ "$FOUND" == unit ]]; then _itm_show_unit "$id" "$url" "$json"; else _itm_show_item "$id" "$url" "$json"; fi
}

# dsm record show's JSON <json>: its documents, refs and backlinks as detail entries
_itm_show_dsm() {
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
      D) anfs_entry --text "${v[2]}: ${v[3]}" documents "${v[1]}" "${v[4]}" "kind=${v[2]}" "created_at=${v[5]}" "status=${v[6]}" \
           "title=${v[3]}" "description=${v[7]}" "relation=${v[8]}" "attached_to=${v[9]}" ;;
      R) anfs_entry refs "${v[1]}" "$note" "type=${v[2]}" "store=${v[3]}" "store_id=${v[4]}" "repo=${v[5]}" "path=${v[6]}" \
           "title=${v[7]}" "state=${v[8]}" "via=${v[9]}" "resolved=${v[10]}" "ambiguous=${v[11]}" "url=${v[12]}" ;;
      B) anfs_entry backlinks "${v[1]}" "$note" "type=${v[2]}" "store=${v[3]}" "store_id=${v[4]}" "repo=${v[5]}" "path=${v[6]}" \
           "title=${v[7]}" "state=${v[8]}" "via=${v[9]}" "url=${v[12]}" ;;
    esac
  done < <(jq -r --arg us "$US" 'def s: if . == null then "" else tostring | gsub("[\n\u001f]"; " ") end;
    ((.documents // [])[] | ["D", .path, .kind, .title, ((.created_at // .updated // "") | tostring | .[0:10]), .created_at, .status, .description, .relation, .attached_to]),
    ((.refs // [])[] | ["R", .id, .type, .store, .store_id, .repo, .path, .title, .state, .via, .resolved, .ambiguous, .url]),
    ((.backlinks // [])[] | ["B", .id, .type, .store, .store_id, .repo, .path, .title, .state, .via, "", "", .url])
    | map(s) | join($us)' <<< "$json")
}

# dsm record show's JSON <json>: its front matter as fields{} (but the keys <skip> names; those of
# <quiet>, for --json only)
_itm_show_fields() {
  local json="$1" skip=" $2 " quiet=" $3 " k t v
  local -a lbl=() items=()
  while IFS="$US" read -r t k v; do
    [[ "$skip" != *" $k "* ]] || continue
    lbl=()
    [[ "$quiet" != *" $k "* ]] || lbl=(--label -)
    case "$t" in
      l) items=(); [[ -z "$v" ]] || IFS="$RS" read -ra items <<< "$v" || true
         anfs_items "${lbl[@]}" "fields.$k" "${items[@]}" ;;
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

_itm_show_item() {
  local id="$1" url="$2" json="$3" note="" progress bn e key
  # the views' values (_itm_load_views_one), else derived from wim's load
  if [[ "${IM_VIEWS_ONE:-}" != "$id" ]]; then _itm_derive_states; _itm_blocks; _gr_derive "$id"; fi
  anfs_field id "$id"
  anfs_field name "${IT_WORD[$id]}"
  anfs_field kind "${IT_KIND[$id]}"
  anfs_field path "${IT_PATH[$id]}"
  # its version: its file's blob, what update --if takes (core AGENTS.md, "The toolkit API")
  anfs_field version "${IT_BLOB[$id]:-}"
  anfs_field url "$url"
  # a rollup record (an epic: capabilities.rollup): its done derived from the records under it,
  # its progress theirs (n/m done or dropped), never written
  local stored
  stored=$(jq -r '.fields.state // "" | tostring' <<< "$json" 2>/dev/null) || stored=""
  if [[ -n "${RU_TOTAL[$id]+x}" && -n "$stored" && "$stored" != "${IT_STATE[$id]}" ]]; then
    anfs_field state "${IT_STATE[$id]}" "derived: all ${RU_TOTAL[$id]} under it done or dropped; written $stored"
  else
    anfs_field state "${IT_STATE[$id]}"
  fi
  if [[ -n "${RU_TOTAL[$id]+x}" ]]; then
    anfs_field progress "${RU_DONE[$id]}/${RU_TOTAL[$id]}" "done or dropped, of the ${RU_TOTAL[$id]} under it"
    anfs_field rollup_count "${RU_TOTAL[$id]}"
    anfs_field rollup_done_count "${RU_DONE[$id]}"
  else
    _itm_progress_of "$id"; progress="$REPLY"
    [[ "$progress" != - ]] || progress=""
    (( ${PG_MERGED[$id]:-0} == 0 )) || note="${PG_MERGED[$id]} merged"
    (( ${PG_OPEN[$id]:-0} == 0 )) || note="${note:+$note, }${PG_OPEN[$id]} on branches"
    anfs_field progress "$progress" "$note"
  fi
  anfs_field title "${IT_TITLE[$id]}"
  anfs_field unit_id "${IT_UNIT[$id]}"
  # its epic and its parent (the items they name: their names and titles); an epic it has none of
  # its own of, inherited from its parent (x-quire-inherit), said so and never written
  for key in epic_id parent_id; do
    _itm_link_of "$id" "$key"; e="$REPLY"
    if [[ -z "$e" && "$key" == epic_id ]] && _itm_value_of "$id" epic_id && [[ -n "$REPLY" ]]; then
      e="$REPLY"
      anfs_field --text "$e" epic_id "" "${IT_WORD[$e]:+${IT_WORD[$e]}: }${IT_TITLE[$e]:-}${IT_TITLE[$e]:+; }from its parent"
      anfs_field effective_epic_id "$e"
      continue
    fi
    anfs_field "$key" "$e" "${e:+${IT_WORD[$e]:+${IT_WORD[$e]}: }${IT_TITLE[$e]:-}}"
    [[ "$key" != epic_id ]] || anfs_field effective_epic_id "$e"
  done
  anfs_field priority "${IT_PRIORITY[$id]}"
  # derived from blocked_by_ids (graph.sh): an open item's blocked, depth and unblocks N
  if [[ -n "${DV_DEPTH[$id]}" ]]; then
    bn=$(wc -w <<< "${DV_BY[$id]}")
    if [[ "${DV_BLOCKED[$id]}" == true ]]; then anfs_field --text yes blocked true "by ${bn// /}"
    else anfs_field --text no blocked false
    fi
    if [[ "${DV_DEPTH[$id]}" == 0 && "${DV_BLOCKED[$id]}" == false ]]; then anfs_field depth 0 "can start"
    else anfs_field depth "${DV_DEPTH[$id]}"
    fi
    anfs_field unblocks_count "${DV_UNBLOCKS[$id]}"
  else
    anfs_field --label - blocked false
  fi
  anfs_field needs "${IT_NEEDS[$id]}"
  anfs_field needs_line "${B_NEEDS[$id]:-}"
  anfs_field needs_at "${B_NEEDS_AT[$id]:-}"
  anfs_field created_at "${IT_CREATED[$id]}"
  anfs_field closed_at "${IT_CLOSED[$id]}"
  if [[ -n "${B_TOTAL[$id]:-}" ]]; then
    anfs_field --text "${B_DONE[$id]} of ${B_TOTAL[$id]} done" done_tasks_count "${B_DONE[$id]}"
    anfs_field tasks_count "${B_TOTAL[$id]}"
  fi
  anfs_field merged "${PG_MERGED[$id]:-0}"
  anfs_field unmerged "${PG_OPEN[$id]:-0}"
  # shellcheck disable=SC2086 # lists of words
  {
    # each entry, its note what it is: an open one's state (or why it is never satisfied), a
    # closed one's state (another store's as dsm resolved it; one not read here: closed)
    declare -gA GRR_STATE
    for e in ${IT_BLOCKED_BY[$id]}; do
      if [[ " ${DV_BY[$id]} " == *" $e "* ]]; then _gr_why "$e"
      else REPLY="${IT_STATE[$e]:-${GRR_STATE[$e]:-closed}}"
      fi
      anfs_entry blocked_by_ids "$e" "$REPLY"
    done
    anfs_items blocks ${BLOCKS[$id]:-}
    # what names it: an epic's items (by epic_id), an item's children (by parent_id), each with
    # its state and title
    _itm_has "$id"
    local rel rec x xs xt
    for rel in items children; do
      local -a recs=()
      IFS="$GS" read -ra recs <<< "${IM_HAS[$rel]:-}" || true
      for rec in "${recs[@]}"; do
        [[ -n "$rec" ]] || continue
        IFS="$US" read -r x xs xt <<< "$rec"
        anfs_entry "$rel" "$x" "${xs:-no state}: $xt"
      done
    done
    anfs_items tags ${IT_TAGS[$id]}
    anfs_items repo_names ${IT_REPOS[$id]}
    anfs_items branches ${PG_BRANCH[$id]:-}
    _itm_commit_words "$id"
    anfs_items commits $REPLY
  }
  _itm_show_commits "$id"
  local -a files=()
  mapfile -t files < <(jq -r '(.files // [])[]' <<< "$json")
  anfs_items files "${files[@]}"
  _itm_show_dsm "$json"
  local body
  body=$(jq -r '.body // ""' <<< "$json")
  anfs_block body "$body"
  _itm_sections "$body"
  for key in "${ISECT_KEYS[@]}"; do anfs_block --label - "sections.$key" "${SECT[$key]}"; done
  _itm_show_fields "$json" "type id title kind state unit_id epic_id parent_id" "priority needs created_at closed_at blocked_by_ids name tags repo_names"
  anfs_detail
}

# The items naming item <id> (IM_HAS: items, those whose epic_id names it; children, whose
# parent_id does; each id US state US title GS), the views' (_itm_views_one_read) or, when the
# store was loaded whole, found among its items
_itm_has() {
  local id="$1" i rel f
  [[ "${IM_VIEWS_ONE:-}" == "$id" ]] && return 0
  declare -gA IM_HAS=()
  for i in "${IT_IDS[@]}"; do
    [[ "${IT_LINKS[$i]:-}" == *"=$id"* ]] || continue
    for rel in items:epic_id children:parent_id; do
      f="${rel#*:}"
      _itm_link_of "$i" "$f"
      [[ "$REPLY" != "$id" ]] || IM_HAS[${rel%%:*}]+="$i$US${IT_STATE[$i]}$US${IT_TITLE[$i]}$GS"
    done
  done
}

# An item's (or a row slug's) commits as commit_log entries
_itm_show_commits() {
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
# unit (its unit_id:, attached to it, naming it) then its items' (each one's attachments and the
# documents naming it, or its name), each once, in dsm document list's order; none kept as written (a
# log, a transcript: dsm document list leaves them out)
_itm_unit_docs() {
  local id="$1" json="$2" docs it
  local -a its=()
  for it in "${IT_IDS[@]}"; do [[ "${IT_UNIT[$it]}" != "$id" ]] || its+=("$it"); done
  docs=$(_itm_dsm document list "${IM_LARGS[@]}" --json </dev/null)
  local alias=""
  if [[ ${#IT_NAMED[@]} -gt 0 ]]; then for it in "${!IT_NAMED[@]}"; do alias+="${it}${US}${IT_NAMED[$it]}"$'\n'; done; fi
  # a name read as the item that has it, an id as itself
  REPLY=$(jq -c --arg u "$id" --arg its "${its[*]}" --arg all "${IT_IDS[*]}" --arg alias "$alias" --argjson docs "$docs" '
    . as $r
    | ($all | split(" ") | map({key: ., value: .}) | from_entries) as $ids
    | ($alias | split("\n") | map(select(. != "") | split("\u001f") | select($ids[.[0]] | not) | {key: .[0], value: .[1]}) | from_entries) as $al
    | [$docs[] | . + {of: ([.unit_id, .attached_to] + ((.item_ids // []) | map($al[.] // .)) | map(select(. != null)))}] as $d
    | [($u, ($its | split(" ") | map(select(. != ""))[])) as $x | $d[] | select(.of | index($x))] as $l
    | reduce $l[] as $e ({seen: {}, l: []}; if .seen[$e.path] then . else .seen[$e.path] = true | .l += [$e] end) | .l as $l
    | $r | .documents = [$l[] | {path, kind, created_at, status, title, description,
        relation: (if .attached_to == $u then "attached" elif ((.item_ids // []) | index($u)) then "names"
                   elif .attached_kind == "item" then "item" elif .unit_id == $u then "unit" else "item" end),
        attached_to, updated}]' <<< "$json")
}

_itm_show_unit() {
  local id="$1" url="$2" json="$3" it r st pg note
  _itm_unit_docs "$id" "$json"; json="$REPLY"
  anfs_field id "$id"
  anfs_field name "${UT_NAME[$id]:-}"
  anfs_field kind unit
  anfs_field path "${UT_PATH[$id]}"
  anfs_field url "$url"
  anfs_field state "${UT_STATE[$id]}"
  anfs_field title "${UT_OBJ[$id]}"
  _itm_show_dsm "$json"
  for it in "${IT_IDS[@]}"; do
    [[ "${IT_UNIT[$it]}" == "$id" ]] || continue
    _itm_progress_of "$it"
    anfs_entry items "$it" "${IT_KIND[$it]}, ${IT_STATE[$it]}$( [[ "$REPLY" == - ]] || printf ', %s' "$REPLY"): ${IT_TITLE[$it]}"
  done
  # its feature catalog, in its order (wim list --kind feature has every column)
  _itm_rows_load
  anfs_field catalog "${UT_CATALOG[$id]:+$IM_SRC/${UT_CATALOG[$id]}}"
  for r in "${ROWS[@]}"; do
    [[ "${R_UNIT[$r]}" == "$id" ]] || continue
    _itm_row_state "$r"; st="$REPLY"
    _itm_row_progress "$r"; pg="$REPLY"; [[ "$pg" != - ]] || pg=""
    note="${R_ITEM[$r]}${st:+${R_ITEM[$r]:+, }$st}${pg:+, $pg}"
    anfs_entry --text "${R_N[$r]}. ${R_PRIO[$r]:+P${R_PRIO[$r]} }${R_FEATURE[$r]}" features "${R_SLUG[$r]}" "$note" \
      "priority=${R_PRIO[$r]}" "feature=${R_FEATURE[$r]}" "item=${R_ITEM[$r]}" "state=$st" "progress=$pg"
  done
  anfs_block body "$(jq -r '.body // ""' <<< "$json")"
  _itm_show_fields "$json" "type id title kind state unit_id" ""
  anfs_detail
}

# wim show <unit>#<slug>, a catalog's row with no item: its cells, what git says of its slug
_itm_show_row() {
  local r="$1" url="${2:-}" st pg note=""
  _itm_row_state "$r"; st="$REPLY"
  _itm_row_progress "$r"; pg="$REPLY"; [[ "$pg" != - ]] || pg=""
  anfs_field id "${R_SLUG[$r]}"
  anfs_field kind feature
  anfs_field path "$IM_SRC/${R_FILE[$r]}" "line ${R_LINE[$r]}, row ${R_N[$r]} of the unit's order"
  anfs_field url "$url"
  anfs_field state "$st"
  (( ${PG_MERGED[${R_SLUG[$r]}]:-0} == 0 )) || note="${PG_MERGED[${R_SLUG[$r]}]} merged"
  (( ${PG_OPEN[${R_SLUG[$r]}]:-0} == 0 )) || note="${note:+$note, }${PG_OPEN[${R_SLUG[$r]}]} on branches"
  anfs_field progress "$pg" "$note"
  anfs_field title "${R_FEATURE[$r]}"
  anfs_field unit_id "${R_UNIT[$r]}"
  anfs_field priority "${R_PRIO[$r]}"
  anfs_field merged "${PG_MERGED[${R_SLUG[$r]}]:-0}"
  anfs_field unmerged "${PG_OPEN[${R_SLUG[$r]}]:-0}"
  # shellcheck disable=SC2086
  anfs_items tags ${R_AREATAG[$r]:+"${R_AREATAG[$r]}"} ${R_DEFER[$r]:+deferred}
  _itm_show_commits "${R_SLUG[$r]}"
  anfs_block body "${R_WHAT[$r]}"
  anfs_detail
}

# --- features, units ------------------------------------------------------------------------------

# dsm document list --kind <a unit's kind>: what the items' flags are not ([what...]: --up, and
# those named, the kind's rows have not)
_itm_list_doc_only() {
  local o
  for o in unblocked blocked-by up "$@"; do
    [[ -z "${CLI_OPT[$o]:-}" || "${CLI_OPT[$o]}" == false ]] || cli_usage_err "--$o: the items' (dsm item list), not --kind ${CLI_FILTER[kind]}'s"
  done
}

# wim list --kind unit [dir]: UNIT STATE ITEMS OPEN DONE OBJECTIVE; --at as a commit held them
_itm_cmd_unit_list() {
  local u id rows=()
  _itm_source "${1:-}"
  _itm_load
  local -A cn=() co=() cd=()
  for id in "${IT_IDS[@]}"; do
    u="${IT_UNIT[$id]}"
    [[ -n "$u" ]] || continue
    cn[$u]=$(( ${cn[$u]:-0} + 1 ))
    if _itm_closed "${IT_STATE[$id]}"; then cd[$u]=$(( ${cd[$u]:-0} + 1 )); else co[$u]=$(( ${co[$u]:-0} + 1 )); fi
  done
  for u in "${UT_IDS[@]}"; do
    rows+=("$(anfs_row "${UT_FM[$u]:-"{}"}" "$u" "${UT_STATE[$u]}" "${cn[$u]:-0}" "${co[$u]:-0}" "${cd[$u]:-0}" "${UT_OBJ[$u]}" \
      unit "${UT_PATH[$u]}" "${UT_URL[$u]}")")
  done
  [[ ${#rows[@]} -gt 0 ]] || return 0
  # its front matter as written (Quire's fields), then what wim derives and reads (anfs_rows_json)
  printf '%s\n' "${rows[@]}" | anfs_rows_json id state items open done objective kind path url | anfs_table
}

# --- count, decisions ------------------------------------------------------------------------------

# wim count --store store... [--limit n]: per store, the items waiting on the person (needs: person,
# not done or dropped): {repo, store, waiting: {count, rows}}, a store that cannot be read {repo,
# error}
# wim count's rule as SQL over the index (dsm record list --sql): the items waiting on the person
# (needs: person, or a list holding it; not done or dropped), first by created_at, then priority
# (a number, else a digit's, else 9), then id
_ITM_SQL_WAITING="CREATE TEMP VIEW itm_waiting AS
SELECT r.id, json_quote(coalesce(i.title, r.title)) AS title, json_quote(i.created_at) AS created_at,
  json_quote(i.priority) AS priority, json_quote(i.unit_id) AS unit_id,
  coalesce(i.created_at, '') AS c,
  CASE WHEN CAST(i.priority AS TEXT) GLOB '[0-9]' THEN CAST(i.priority AS INTEGER) ELSE 9 END AS p,
  coalesce(i.state, '') NOT IN ('done', 'dropped') AS open
FROM records r JOIN items i ON i.id = r.id
WHERE r.type = 'items' AND EXISTS (SELECT 1 FROM item_needs n WHERE n.item_id = i.id AND n.value = 'person');"

# wim count's JSON of one store, <repo> (an SQL literal) as asked, its first <limit> rows
_itm_count_query() {
  REPLY="$_ITM_SQL_WAITING
SELECT json_object('repo', $1,
  'store', CASE WHEN EXISTS (SELECT 1 FROM itm_waiting) THEN (SELECT value FROM dsm_params WHERE key = 'store') END,
  'waiting', json_object('count', (SELECT count(*) FROM itm_waiting WHERE open),
    'rows', json(coalesce((SELECT json_group_array(json_object('id', id, 'title', json(title), 'created_at', json(created_at),
      'priority', json(priority), 'unit_id', json(unit_id)))
      FROM (SELECT * FROM itm_waiting WHERE open ORDER BY c, p, id LIMIT $2)), '[]'))));"
}

_itm_cmd_count() {
  local limit="${CLI_OPT[limit]:-5}" repo one rows="" err
  local -a repos=()
  [[ "$limit" =~ ^[0-9]+$ ]] || cli_usage_err "--limit: a number of rows (0: none)"
  [[ -n "${CLI_OPT[store]:-}" ]] || cli_usage_err "--store: the stores to count (any of a store's names each; repeat it)"
  mapfile -t repos <<< "${CLI_OPT[store]}"
  _itm_tmpdir
  for repo in "${repos[@]}"; do
    err="$IM_TMP/count.err"
    _itm_sqlq "$repo"
    _itm_count_query "$REPLY" "$limit"
    if one=$(_dsm_self record list --store "$repo" --sql - 2>"$err" <<< "$REPLY"); then
      :
    else
      one=$(jq -nc --arg repo "$repo" --arg e "$(grep -v '^$' "$err" | head -1)" '{repo: $repo, error: ($e | if . == "" then "could not be read" else . end)}')
    fi
    rows+="${rows:+,}$one"
  done
  if anfs_json_on; then printf '[%s]\n' "$rows"; return 0; fi
  jq -r --arg us "$US" '.[] | [.repo, (.error // ""), (.waiting.count // "" | tostring)] | join($us)' <<< "[$rows]" |
    anfs_table "STORE ERROR WAITING" "repo error waiting"
}
