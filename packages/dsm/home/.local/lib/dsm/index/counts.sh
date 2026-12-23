#!/usr/bin/env bash
# shellcheck disable=SC2034 # the globals are format.sh's and notice.sh's (FMT_*, NT_*)
# dsm counts (anfs-tfja3): what waits on the person in many stores, in one call: per store, the
# items waiting on the person, the open questions and the notices its space owes a response to,
# each as a count and its first few rows, and the store's version. Sourced by dsm after
# format.sh, index/index.sh and format/notice.sh, for the ui's rail and Home, which asked each of
# these by reading every store's whole list (dsm list, questions, notice list).
#
# Each count is a count(*) on the store's index (brought current first, as every read is). The
# notices are the register's: the register the store's space resolves to, which may be another
# store; its index says at once when nothing in it is proposed or final (nothing can be owed), the
# usual case; only then are its responses and the items acting on its notices read, as notice list
# reads them, for the owed ones.
#
# THE VERSION. What a reader keeps a store's list under: src_head (the commit the index was built
# from), a hash of what differed from it (src_dirty) and of the repos' branches the items'
# progress is derived from; any of them moving moves the version. indexed_at is when the index
# was last brought current (the time of its last change: a current index is not written).
#
#   _cn_cmd [--repo id...] [--limit n]

# One store's counts in SQL; __LIMIT__ the rows of each list
_CN_SQL="SELECT json_object(
  'head', (SELECT value FROM meta WHERE key = 'src_head'),
  'dirty', (SELECT value FROM meta WHERE key = 'src_dirty'),
  'indexed_at', coalesce((SELECT value FROM meta WHERE key = 'indexed_at'), (SELECT value FROM meta WHERE key = 'built')),
  'refs', (SELECT coalesce(group_concat(def_sha || ' ' || refs, char(10)), '') FROM (SELECT * FROM repos ORDER BY path)),
  'waiting', json_object(
    'count', (SELECT count(*) FROM items WHERE instr(' ' || needs || ' ', ' person ') > 0 AND state NOT IN ('done', 'dropped')),
    'rows', json((SELECT coalesce(json_group_array(json(r)), '[]') FROM (
      SELECT json_object('id', id, 'title', title, 'created', created, 'priority', priority, 'unit', unit) AS r
      FROM items WHERE instr(' ' || needs || ' ', ' person ') > 0 AND state NOT IN ('done', 'dropped')
      ORDER BY created, CASE WHEN priority GLOB '[0-9]' THEN cast(priority AS integer) ELSE 9 END, id LIMIT __LIMIT__)))),
  'questions', json_object(
    'count', (SELECT count(*) FROM questions WHERE state = 'open'),
    'rows', json((SELECT coalesce(json_group_array(json(r)), '[]') FROM (
      SELECT json_object('item', item, 'id', qid, 'prompt', prompt, 'asked_at', asked_at, 'asked_by', asked_by) AS r
      FROM questions WHERE state = 'open'
      ORDER BY asked_at, item, cast(substr(qid, 2) AS integer) LIMIT __LIMIT__)))));"

# The JSON of one store (CLI_OPT[repo]): its repo id, name, version and the three lists. Runs in a
# subshell of its own
_cn_store() {
  local limit="$1" sql row hash notices
  _fmt_source ""
  _fmt_require_v2
  _idx_usable || anfs_fail 1 "$(anfs_display "$FMT_SRC") has no index here (DSM_INDEX=off, no sqlite3, or not a git work tree)"
  _idx_refresh || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be brought current"
  sql="${_CN_SQL//__LIMIT__/$limit}"
  row=$(_idx_sql "$sql") || anfs_fail 1 "the index of $(anfs_display "$FMT_SRC") could not be read"
  hash=$(jq -r '[.dirty, .refs] | map(. // "") | join("\n")' <<< "$row" | git hash-object --stdin)
  notices=$(_cn_notices "$limit")
  jq -c --arg repo "${CLI_OPT[repo]}" --arg store "${P_NAME[${FMT_PI:-}]:-}" --arg hash "${hash:0:12}" --argjson notices "$notices" '
    {repo: $repo, store: $store, version: "\(.head // ""):\($hash)", src_head: .head, dirty_hash: $hash,
     indexed_at, waiting, questions, notices: $notices}' <<< "$row"
}

# 0 when any store dsm finds has a notice (a file of its notices/): the register the notices are
# read from is one of them
_cn_any_notices() {
  local i
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    ! compgen -G "${P_SCANON[$i]}/notices/*.yml" >/dev/null || return 0
  done
  return 1
}

# The notices the store's space owes a response or an action on, as {count, rows}: notice list's
# owed rows (id, title, asker, role, date, posted_at, register), the oldest posted first
_cn_notices() {
  local limit="$1" n
  if [[ "$_CN_NOTICES" != true ]]; then printf '{"count":0,"rows":[]}\n'; return 0; fi
  _nt_asker
  _nt_register "$NT_AS"
  # nothing proposed or final in the register: nothing is owed, and nothing more is read
  if _idx_usable && _idx_refresh; then
    n=$(_idx_sql "SELECT count(*) FROM notices WHERE state IN ('proposed', 'final');") || n=1
    if [[ "$n" == 0 ]]; then printf '{"count":0,"rows":[]}\n'; return 0; fi
  fi
  _nt_load
  _nt_uptake
  _nt_rows
  jq -c --argjson limit "$limit" --arg reg "${P_NAME[$NT_RI]}" --arg as "$NT_AS" '[.[] | select(.owed)] | sort_by(.posted_at // "") as $o
    | {count: ($o | length), key: "\($as)@\($reg)",
       rows: ($o | map({id, title, asker, role, date, posted_at, register: $reg}) | .[:$limit])}' <<< "$NT_ROWS"
}

# dsm counts [--repo id...] [--limit n]: an array, a store each, in the order asked; a store that
# could not be read is {repo, error}
_cn_cmd() {
  local limit="${CLI_OPT[limit]:-5}" repo out rows="" one err
  local -a repos=()
  [[ "$limit" =~ ^[0-9]+$ ]] || cli_usage_err "--limit: a number of rows (0: none)"
  [[ -n "${CLI_OPT[repo]:-}" ]] || cli_usage_err "--repo: the stores to count (a wsm repository id each; repeat it)"
  mapfile -t repos <<< "${CLI_OPT[repo]}"
  _index_lib || anfs_fail 69 "DSM_INDEX is off: dsm counts reads the index"
  _stores_load
  # a register is a store with notices/: none anywhere, nothing is owed, and the spaces' tree (which
  # says whose register is whose, and costs seconds) is not read; else it is, once for every store
  # (a subshell would read it again each)
  _CN_NOTICES=false
  if _cn_any_notices; then
    _CN_NOTICES=true
    _nt_need
    _nt_tree
  fi
  for repo in "${repos[@]}"; do
    err=$(mktemp "${TMPDIR:-/tmp}/dsm-counts.XXXXXX") || anfs_fail 1 "no temporary file"
    # a store at a time, in a subshell: every global of a read is its own, and a failure stops only it
    if ! one=$(CLI_OPT[repo]="$repo"; _cn_store "$limit" 2>"$err") || [[ -z "$one" ]]; then
      one=$(jq -nc --arg repo "$repo" --arg e "$(grep -v '^$' "$err" | head -1)" \
        '{repo: $repo, error: ($e | if . == "" then "could not be read" else . end)}')
    fi
    rm -f "$err"
    rows+="${rows:+,}$one"
  done
  # a register's notices count once however many stores of the one space ask for them
  out=$(jq -c 'reduce .[] as $e ({seen: [], out: []};
      if ($e.notices.key // null) == null then .out += [$e]
      elif (.seen | index($e.notices.key)) != null then .out += [$e | .notices = {count: 0, rows: []}]
      else .seen += [$e.notices.key] | .out += [$e] end) | .out | map(if .notices then .notices |= del(.key) else . end)' <<< "[$rows]")
  if anfs_json_on; then printf '%s\n' "$out"; return 0; fi
  jq -r --arg us "$US" '.[] | [.repo, (.error // ""), (.waiting.count // ""), (.questions.count // ""), (.notices.count // ""),
      (.indexed_at // ""), (.version // "")] | join($us)' <<< "$out" |
    anfs_table "STORE ERROR WAITING QUESTIONS NOTICES INDEXED VERSION" "repo error waiting questions notices indexed_at version"
}
