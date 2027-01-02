#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's (IM_*, CLI_*) and the commands'
# wim stats show (elk, anfs-m8uj0 Q8, Q15, Q16 c): what a store's items say now and over a window,
# counted once, here: the ui's Stats page and rsm's activity read it (padlock, anfs-60e8g Q14: rsm
# depends on wim, never the other way). Sourced by its command alone (bin/wim's cmd_stats_show).
#
# One views query (views.sql, through dsm record list --sql) over dsm's index: the items, their
# progress and graph as wim list derives them; each field's changes as commits made them (dsm's
# record_changes: elk Q16 c); the trailered commits' times (commits.committed_at); the questions'
# asked_at and answered_at. What done and dropped mean is Quire's: a state's category, as the
# store's item type gives it (wim type show; no state's name here but ready, which wim list
# --unblocked's "can start now" names).
#
#   created   an item's first record_changes row of its id (it appeared), else its created_at
#   closed    a closed item's (its state's category done or dropped) last change of its state to
#             that state, else its closed_at
#   window    --since <n>d (the n whole local days to the --until day; 14d by default), a date
#             (that day's local midnight), an instant (as given: rsm's exact windows) or all;
#             --until a date (to that day's end, inclusive), an instant (inclusive), else today
#   now       open (not done or dropped), its count per open state, waiting (needs the person),
#             questions (the open questions of open items), blocked, ready_now (wim list
#             --unblocked's), active (progress active)
#   weeks     the ISO weeks the window touches, from Monday (local): created, done and dropped in
#             the week and the window; open at the week's end (or the window's)
#   created, done, dropped   the items created or closed in the window, oldest first
#   lead_time the items done in the window with a trailered commit: days from the first to the
#             close (median, p85: nearest rank); without_commits those with none
#   wip_age   the open items with progress active: days from their first commit to now
#   answer_time  the questions answered in the window: hours from asked_at to answered_at
#   unblockers   the open items that unblock any, by unblocks_count, then ready_next_ids' length,
#             the first 10
#   --unit u  every figure over the unit's items (unblocks_count still the store's graph)

# The detail's object keys, each its JSON Schema in stats.schema.json (bin/wim's --detail-schema)
IM_STATS_KEYS="window now weeks created done dropped lead_time wip_age answer_time unblockers"

# The window's specs checked: --since <n>d|<date>|<time>|all, --until <date>|<time>
_itm_stats_spec() {
  local what="$1" v="$2"
  [[ "$v" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && return 0
  [[ "$v" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2})?(Z|[+-][0-9]{2}:[0-9]{2})?$ ]] && return 0
  if [[ "$what" == since ]]; then
    [[ "$v" == all || "$v" =~ ^[1-9][0-9]*d$ ]] && return 0
    cli_usage_err "--since $v: <n>d, a date (YYYY-MM-DD), a time (ISO 8601) or all"
  fi
  cli_usage_err "--until $v: a date (YYYY-MM-DD) or a time (ISO 8601)"
}

# The query (after the views): '?' the entries to resolve, then 'E' the window's fault (empty,
# reversed), then 'J' the object
_itm_stats_query() {
  local since="$1" until="$2" now="$3" unit="$4" s u n un cats="" st
  _itm_sqlq "$since"; s="$REPLY"
  _itm_sqlq "$until"; u="$REPLY"
  _itm_sqlq "$unit"; un="$REPLY"
  n="$now"
  for st in "${!IM_CATEGORY[@]}"; do
    _itm_sqlq "$st"; cats+="${cats:+, }($REPLY, "; _itm_sqlq "${IM_CATEGORY[$st]}"; cats+="$REPLY)"
  done
  [[ -n "$cats" ]] || cats="('', '')"
  REPLY="CREATE TEMP TABLE st_cat(state TEXT PRIMARY KEY, category TEXT);
INSERT INTO st_cat VALUES $cats;
SELECT '?', entry FROM itm_unknown;
CREATE TEMP TABLE st_w AS SELECT
  CASE WHEN $s = 'all' THEN NULL
       WHEN $s GLOB '[0-9]*d' THEN CAST(strftime('%s', date($n, 'unixepoch', 'localtime', '-' || (CAST(rtrim($s, 'd') AS INTEGER) - 1) || ' days'), 'utc') AS INTEGER)
       WHEN length($s) = 10 THEN CAST(strftime('%s', $s, 'utc') AS INTEGER)
       ELSE CAST(strftime('%s', $s) AS INTEGER) END AS since,
  CASE WHEN $u = '' THEN CAST(strftime('%s', date($n, 'unixepoch', 'localtime'), '+1 day', 'utc') AS INTEGER)
       WHEN length($u) = 10 THEN CAST(strftime('%s', $u, '+1 day', 'utc') AS INTEGER)
       ELSE CAST(strftime('%s', $u) AS INTEGER) + 1 END AS until,
  ($s GLOB '[0-9]*d' OR length($s) = 10 OR $s = 'all') AS sday, ($u = '' OR length($u) = 10) AS uday;
-- the items in scope, each one's category, created and closed (epoch seconds)
CREATE TEMP TABLE st_i AS
SELECT l.*, coalesce(c.category, 'open') AS category,
  coalesce((SELECT min(CAST(strftime('%s', r.changed_at) AS INTEGER)) FROM record_changes r
            WHERE r.record_id = l.id AND r.field = 'id' AND r.old_value IS NULL),
           CASE WHEN length(l.created_at) = 10 THEN CAST(strftime('%s', l.created_at, 'utc') AS INTEGER)
                ELSE CAST(strftime('%s', nullif(l.created_at, '')) AS INTEGER) END) AS created_ts,
  CASE WHEN coalesce(c.category, 'open') IN ('done', 'dropped') THEN
    coalesce((SELECT max(CAST(strftime('%s', r.changed_at) AS INTEGER)) FROM record_changes r
              WHERE r.record_id = l.id AND r.field = 'state' AND r.new_value = l.state),
             CASE WHEN length(l.closed_at) = 10 THEN CAST(strftime('%s', l.closed_at, 'utc') AS INTEGER)
                  ELSE CAST(strftime('%s', nullif(l.closed_at, '')) AS INTEGER) END) END AS closed_ts,
  (SELECT min(c2.committed_at) FROM commit_items x JOIN commits c2 ON c2.repo_path = x.repo_path AND c2.sha = x.commit_sha
     JOIN repos rp ON rp.path = x.repo_path AND rp.counted = 1
   WHERE x.record_id = l.id AND x.kind = 'id' AND (l.repo_names = '' OR instr(' ' || l.repo_names || ' ', ' ' || rp.name || ' ') > 0)) AS first_ts
FROM itm_list l LEFT JOIN st_cat c ON c.state = l.state
WHERE $un = '' OR l.unit_id = $un;
CREATE TEMP TABLE st_since AS SELECT coalesce(since, (SELECT min(created_ts) FROM st_i), until - 86400) AS t FROM st_w;
SELECT 'E', CASE WHEN (SELECT t FROM st_since) IS NULL OR (SELECT until FROM st_w) IS NULL THEN 'unreadable'
  WHEN (SELECT until FROM st_w) <= (SELECT t FROM st_since) THEN 'empty' END;
SELECT 'U', (SELECT count(*) FROM st_i), (SELECT count(*) FROM records WHERE type = 'units' AND id = $un);
-- an item's row in a list
CREATE TEMP VIEW st_obj AS SELECT id, n, created_ts, closed_ts, category, json_object('id', id, 'title', title, 'kind', nullif(kind, ''),
  'state', nullif(state, ''), 'unit_id', nullif(unit_id, ''), 'name', nullif(name, '')) AS o FROM st_i;
-- the ready next: the open items whose only unsatisfied entry is this one
CREATE TEMP TABLE st_next AS
SELECT u.e AS id, json_group_array(u.x) AS ids, count(*) AS c FROM (SELECT u.e, u.x FROM itm_unsat u JOIN itm_items y ON y.id = u.x AND y.open
  WHERE u.known AND (SELECT count(*) FROM itm_unsat w WHERE w.x = u.x) = 1 ORDER BY u.e, y.n) u GROUP BY u.e;
-- nearest-rank percentiles over a table of values (v)
CREATE TEMP TABLE st_lead AS SELECT max(0, (closed_ts - first_ts) / 86400.0) AS v FROM st_i, st_since, st_w
  WHERE category = 'done' AND closed_ts >= st_since.t AND closed_ts < st_w.until AND first_ts IS NOT NULL;
CREATE TEMP TABLE st_wip AS SELECT max(0, ($n - first_ts) / 86400.0) AS v FROM st_i WHERE category NOT IN ('done', 'dropped') AND progress = 'active' AND first_ts IS NOT NULL;
CREATE TEMP TABLE st_ans AS SELECT max(0, (CAST(strftime('%s', q.answered_at) AS INTEGER) - CAST(strftime('%s', q.asked_at) AS INTEGER)) / 3600.0) AS v
  FROM questions q, st_since, st_w WHERE q.answered_at IS NOT NULL AND q.asked_at IS NOT NULL
  AND CAST(strftime('%s', q.answered_at) AS INTEGER) >= st_since.t AND CAST(strftime('%s', q.answered_at) AS INTEGER) < st_w.until
  AND q.record_id IN (SELECT id FROM st_i);
CREATE TEMP VIEW st_lead_r AS SELECT v, row_number() OVER (ORDER BY v) AS k, count(*) OVER () AS c FROM st_lead;
CREATE TEMP VIEW st_wip_r AS SELECT v, row_number() OVER (ORDER BY v) AS k, count(*) OVER () AS c FROM st_wip;
CREATE TEMP VIEW st_ans_r AS SELECT v, row_number() OVER (ORDER BY v) AS k, count(*) OVER () AS c FROM st_ans;
CREATE TEMP TABLE st_bucket(position INTEGER, bucket TEXT, lo REAL, hi REAL);
INSERT INTO st_bucket VALUES (1, '<1d', 0, 1), (2, '1-3d', 1, 4), (3, '4-7d', 4, 8), (4, '8-14d', 8, 15), (5, '15-30d', 15, 31), (6, '30d+', 31, 1e18);
-- the weeks: each Monday (local) from the window's first day's to its last's
CREATE TEMP TABLE st_weeks AS
WITH RECURSIVE wk(d) AS (
  SELECT date((SELECT t FROM st_since), 'unixepoch', 'localtime', '-6 days', 'weekday 1')
  UNION ALL SELECT date(d, '+7 days') FROM wk WHERE CAST(strftime('%s', date(d, '+7 days'), 'utc') AS INTEGER) < (SELECT until FROM st_w))
SELECT d, strftime('%G-W%V', d) AS week,
  max(CAST(strftime('%s', d, 'utc') AS INTEGER), (SELECT t FROM st_since)) AS a,
  min(CAST(strftime('%s', date(d, '+7 days'), 'utc') AS INTEGER), (SELECT until FROM st_w)) AS b FROM wk;
SELECT 'J', json_object(
  'store', (SELECT value FROM dsm_params WHERE key = 'store'),
  'unit_id', nullif($un, ''),
  'window', json_object(
    'since', CASE WHEN (SELECT sday FROM st_w) THEN date((SELECT t FROM st_since), 'unixepoch', 'localtime') ELSE $s END,
    'until', CASE WHEN (SELECT uday FROM st_w) THEN date((SELECT until FROM st_w) - 1, 'unixepoch', 'localtime') ELSE $u END,
    'days', CAST(round(((SELECT until FROM st_w) - (SELECT t FROM st_since)) / 86400.0 + 0.4999) AS INTEGER)),
  'now', json_object(
    'open', (SELECT count(*) FROM st_i WHERE category NOT IN ('done', 'dropped')),
    'states', (SELECT json_group_object(state, c) FROM (SELECT state, count(*) AS c FROM st_i WHERE category NOT IN ('done', 'dropped') GROUP BY state ORDER BY min(n))),
    'waiting', (SELECT count(*) FROM st_i WHERE category NOT IN ('done', 'dropped') AND instr(' ' || needs || ' ', ' person ') > 0),
    'questions', (SELECT count(*) FROM questions q JOIN st_i i ON i.id = q.record_id WHERE q.state = 'open' AND i.category NOT IN ('done', 'dropped')),
    'blocked', (SELECT count(*) FROM st_i WHERE category NOT IN ('done', 'dropped') AND blocked = 'true'),
    'ready_now', (SELECT count(*) FROM st_i WHERE state = (SELECT state FROM itm_queue) AND blocked = 'false'),
    'active', (SELECT count(*) FROM st_i WHERE category NOT IN ('done', 'dropped') AND progress = 'active')),
  'weeks', (SELECT json_group_array(json_object('week', week, 'start', d,
      'created', (SELECT count(*) FROM st_i WHERE created_ts >= a AND created_ts < b),
      'done', (SELECT count(*) FROM st_i WHERE category = 'done' AND closed_ts >= a AND closed_ts < b),
      'dropped', (SELECT count(*) FROM st_i WHERE category = 'dropped' AND closed_ts >= a AND closed_ts < b),
      'open', (SELECT count(*) FROM st_i WHERE created_ts < b AND (closed_ts IS NULL OR closed_ts >= b)))) FROM (SELECT * FROM st_weeks ORDER BY d)),
  'created', (SELECT json_group_array(json(o)) FROM (SELECT o FROM st_obj, st_since, st_w WHERE created_ts >= st_since.t AND created_ts < st_w.until ORDER BY created_ts, n)),
  'done', (SELECT json_group_array(json(o)) FROM (SELECT o FROM st_obj, st_since, st_w WHERE category = 'done' AND closed_ts >= st_since.t AND closed_ts < st_w.until ORDER BY closed_ts, n)),
  'dropped', (SELECT json_group_array(json(o)) FROM (SELECT o FROM st_obj, st_since, st_w WHERE category = 'dropped' AND closed_ts >= st_since.t AND closed_ts < st_w.until ORDER BY closed_ts, n)),
  'lead_time', json_object('count', (SELECT count(*) FROM st_lead),
    'without_commits', (SELECT count(*) FROM st_i, st_since, st_w WHERE category = 'done' AND closed_ts >= st_since.t AND closed_ts < st_w.until AND first_ts IS NULL),
    'median_days', (SELECT round(v, 1) FROM st_lead_r WHERE k = max(1, CAST(ceil(c * 0.5) AS INTEGER))),
    'p85_days', (SELECT round(v, 1) FROM st_lead_r WHERE k = max(1, CAST(ceil(c * 0.85) AS INTEGER))),
    'buckets', (SELECT json_group_array(json_object('bucket', bucket, 'count', (SELECT count(*) FROM st_lead WHERE v >= lo AND v < hi))) FROM (SELECT * FROM st_bucket ORDER BY position))),
  'wip_age', json_object('count', (SELECT count(*) FROM st_wip),
    'median_days', (SELECT round(v, 1) FROM st_wip_r WHERE k = max(1, CAST(ceil(c * 0.5) AS INTEGER))),
    'p85_days', (SELECT round(v, 1) FROM st_wip_r WHERE k = max(1, CAST(ceil(c * 0.85) AS INTEGER))),
    'buckets', (SELECT json_group_array(json_object('bucket', bucket, 'count', (SELECT count(*) FROM st_wip WHERE v >= lo AND v < hi))) FROM (SELECT * FROM st_bucket ORDER BY position))),
  'answer_time', json_object('count', (SELECT count(*) FROM st_ans),
    'median_hours', (SELECT round(v, 1) FROM st_ans_r WHERE k = max(1, CAST(ceil(c * 0.5) AS INTEGER))),
    'p85_hours', (SELECT round(v, 1) FROM st_ans_r WHERE k = max(1, CAST(ceil(c * 0.85) AS INTEGER)))),
  'unblockers', (SELECT json_group_array(json_object('id', id, 'title', title, 'state', nullif(state, ''), 'unblocks_count', CAST(unblocks_count AS INTEGER),
      'ready_next_ids', json(coalesce(nx, '[]')))) FROM (
    SELECT i.id, i.title, i.state, i.unblocks_count, x.ids AS nx FROM st_i i LEFT JOIN st_next x ON x.id = i.id
    WHERE i.category NOT IN ('done', 'dropped') AND CAST(i.unblocks_count AS INTEGER) > 0
    ORDER BY CAST(i.unblocks_count AS INTEGER) DESC, coalesce(x.c, 0) DESC, i.n LIMIT 10)));"
}

# wim stats show [--unit u] [--since <n>d|<date>|<time>|all] [--until <date>|<time>]: the detail
# (detail.sh): store and unit_id, then each of IM_STATS_KEYS an object as SQLite made it (its
# schema stats.schema.json's): --json each one line of its JSON (no text made), the text the
# figures in words
_itm_cmd_stats() {
  local since="${CLI_OPT[since]:-14d}" until="${CLI_OPT[until]:-}" unit="${CLI_OPT[unit]:-}" f now line json k t
  local -a unk=()
  _itm_stats_spec since "$since"
  [[ -z "$until" ]] || _itm_stats_spec until "$until"
  [[ "$unit" != *[,\*\?\[]* ]] || cli_usage_err "--unit: one unit's id"
  _itm_source "${CLI_OPT[source]:-}"
  _itm_schema
  _itm_now; now="$REPLY"
  _itm_stats_query "$since" "$until" "$now" "$unit"
  local q="$REPLY"
  _itm_views "$q"; f="$REPLY"
  if LC_ALL=C grep -q '^?' "$f"; then
    mapfile -t unk < <(LC_ALL=C grep '^?' "$f" | cut -d"$US" -f2)
    _itm_vext "${unk[@]}"
    _itm_views "$q"; f="$REPLY"
  fi
  line=$(LC_ALL=C grep "^E$US" "$f" | head -1 | cut -d"$US" -f2)
  case "$line" in
    empty) cli_usage_err "the window is empty: --since ${since} is not before --until ${until:-today}" ;;
    unreadable) cli_usage_err "the window could not be read: --since ${since}${until:+ --until $until}" ;;
  esac
  json=$(LC_ALL=C grep "^J$US" "$f" | head -1 | cut -d"$US" -f2-)
  [[ -n "$json" ]] || anfs_fail 1 "the store's stats could not be read"
  # a unit no item and no unit file has
  if [[ -n "$unit" && "$(LC_ALL=C grep "^U$US" "$f" | head -1 | cut -d"$US" -f2-)" == "0${US}0" ]]; then
    anfs_fail_next "$EX_NOTFOUND" "dsm document list --kind unit" "$unit: no unit of $(anfs_display "$IM_SRC")"
  fi
  anfs_field store "$(jq -r '.store // ""' <<< "$json")"
  anfs_field unit_id "$unit"
  if anfs_json_on; then
    while IFS=$'\t' read -r k t; do
      anfs_block "$k" "$t" --json
    done < <(jq -r --arg keys "$IM_STATS_KEYS" '. as $o | ($keys | split(" "))[] | "\(.)\t\($o[.] | tojson)"' <<< "$json")
  else
    while IFS=$'\t' read -r k t; do
      anfs_block --text "$(printf '%b' "$t")" "$k" "-" --json
    done < <(jq -r --arg keys "$IM_STATS_KEYS" "$_ITM_STATS_JQ" <<< "$json")
  fi
  anfs_detail
}

# Each key's line: key TAB its text (\n for a newline, printf %b's)
# shellcheck disable=SC2016
_ITM_STATS_JQ='
def esc: gsub("\\\\"; "\\\\\\\\") | gsub("\t"; " ") | gsub("\n"; "\\n");
def num: if . == null then "-" else tostring end;
def times($u): "median \(.["median_" + $u] | num), p85 \(.["p85_" + $u] | num) (n \(.count))";
def items: if length == 0 then "none" else map("\(.id)  \(.title)") | join("\n") end;
def text($k):
  if $k == "window" then "\(.since) to \(.until) (\(.days) days)"
  elif $k == "now" then "open \(.open) (" + ([.states | to_entries[] | "\(.key) \(.value)"] | join(", ")) + "); waiting \(.waiting); questions \(.questions); blocked \(.blocked); ready now \(.ready_now); active \(.active)"
  elif $k == "weeks" then (["WEEK      START       CREATED  DONE  DROPPED  OPEN"] + map("\(.week)  \(.start)  \(.created | tostring | . + "        " | .[0:7])  \(.done | tostring | . + "    " | .[0:4])  \(.dropped | tostring | . + "       " | .[0:7])  \(.open)")) | join("\n")
  elif ($k == "created" or $k == "done" or $k == "dropped") then items
  elif $k == "lead_time" then "\(times("days")) days; \(.without_commits) done without commits; " + (.buckets | map("\(.bucket) \(.count)") | join(", "))
  elif $k == "wip_age" then "\(times("days")) days; " + (.buckets | map("\(.bucket) \(.count)") | join(", "))
  elif $k == "answer_time" then "\(times("hours")) hours"
  elif $k == "unblockers" then if length == 0 then "none" else map("\(.id)  unblocks \(.unblocks_count), \(.ready_next_ids | length) ready next  \(.title)") | join("\n") end
  else tojson end;
. as $o | ($keys | split(" "))[] as $k | "\($k)\t\($o[$k] | text($k) | esc)"
'
