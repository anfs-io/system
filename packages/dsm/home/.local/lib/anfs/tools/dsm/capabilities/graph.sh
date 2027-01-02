#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's (I_*, IM_*) and the commands
# The dependency graph of a store's items (anfs-rbv2c; FORMAT.md 2.3's blocked_by_ids, 7.1): what is
# blocked, what can start, how deep each open item sits and how much finishing it unblocks.
# Derived at every read, never written, like progress: from each item's state and blocked_by_ids, and for
# a blocked_by_ids entry of another store (2.11: <store id>:<id>, or an id whose prefix is another
# store's) that store's item's state, as dsm resolves it (dsm record resolve). Sourced by bin/wim.
#
#   _gr_derive            what _itm_load's I_* (and GR_FEED, GR_UNK) say: DV_BLOCKED, DV_BY, DV_DEPTH, DV_UNBLOCKS, DV_CYCLE, GR_CYCLES
#   _gr_lint              [lint: cycle] and [lint: blocked-by] (after _gr_derive)
#   _gr_cmd_graph         wim graph show
#
# THE RULES. An item is open while its state is draft or ready. A blocked_by_ids entry is satisfied when
# the item it names is done or dropped; an entry that names no item, or one whose bare id is
# found in several stores (ambiguous), or of a store not on this machine, is never satisfied
# (Backlog.md's rule: unknown is not done). blocked_by: an item's unsatisfied entries;
# blocked: an open item with any. depth (an open item's): the longest chain of open items before
# it, 0 when none (an unsatisfied entry of another store, or a missing one, counts as one step);
# the item can start at depth 0. unblocks (an open item's): how many open items wait on it,
# directly or through others, in its own store. A cycle is a loop of blocked_by_ids edges among the
# store's items, whatever their states.
#
#   IT_IDS (in file order), IT_STATE IT_BLOCKED_BY (as written, space-separated) IT_TITLE IT_PRIORITY
#   IT_UNIT IT_KIND IT_CREATED IT_FILE (relative)
#   DV_BLOCKED[id] (true, false) DV_BY[id] (space-separated) DV_DEPTH[id] DV_UNBLOCKS[id] ("" for
#   a closed item) DV_CYCLE[id] (true, false); GR_WHY[entry] what an unsatisfied entry is (open:
#   <state>, missing, ambiguous, nostore: not on this machine); GR_EXT[entry] the item of another
#   store it names (<store label>:<id>); GR_CYCLES: each cycle once, its ids in order (each blocked by
#   the next, the last after the first)

# The graph's awk: lines X<US>entry (an entry of another store that is satisfied), R<US>entry<US>id
# (this store's own item, qualified: read as its id), O<US>id (an item whose values alone are
# wanted: a list's page), then I<US>id<US>state<US>blocked_by (the store's items); out a bash script
# setting DV_BLOCKED DV_BY DV_DEPTH DV_UNBLOCKS DV_CYCLE per item, GR_WHY of each unsatisfied entry
# that is one of the store's items (open: <state>) and GR_CYCLES, a cycle each. ONLY=<id> (a
# show's), or O lines (a list's page): their values alone, the cycle false unread (no cycles):
# their depth and unblocks walk their own chains, not every item's
# shellcheck disable=SC2016
_GR_AWK='
BEGIN { FS = US }
$1 == "X" { ext[$2] = 1; next }
$1 == "R" { rew[$2] = $3; next }
$1 == "O" { only[$2] = 1; nonly++; next }
$1 == "I" { n++; ids[n] = $2; st[$2] = $3; af[$2] = $4; known[$2] = 1; next }
function dfs(x, d,   j, y, i, path, key, m, a, s) {
  color[x] = 1; stack[d] = x; pos[x] = d
  for (j = 1; j <= ne[x]; j++) {
    y = edge[x, j]
    if (color[y] == 1) {
      path = ""
      for (i = pos[y]; i <= d; i++) { path = path (path == "" ? "" : " ") stack[i]; incyc[stack[i]] = 1 }
      # the same loop found from another start: one key, its ids sorted
      m = split(path, a, " "); key = sortw(a, m)
      if (!(key in seen)) { seen[key] = 1; ncyc++; cyc[ncyc] = path }
    } else if (!color[y]) dfs(y, d + 1)
  }
  color[x] = 2
}
function sortw(a, m,   i, j, t, s) {
  for (i = 2; i <= m; i++) { t = a[i]; for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]; a[j + 1] = t }
  s = ""; for (i = 1; i <= m; i++) s = s " " a[i]
  return s
}
function depthof(x,   j, p, d, best) {
  if (x in dep) return dep[x]
  if (onp[x]) return 0
  onp[x] = 1
  best = xd[x] ? 1 : 0
  for (j = 1; j <= np[x]; j++) { p = pred[x, j]; d = depthof(p) + 1; if (d > best) best = d }
  onp[x] = 0; dep[x] = best
  return best
}
END {
  for (k = 1; k <= n; k++) { x = ids[k]; open[x] = (index(CLOSED, " " st[x] " ") == 0) }
  for (k = 1; k <= n; k++) {
    x = ids[k]; m = split(af[x], a, " "); by = ""; np[x] = 0; xd[x] = 0; ne[x] = 0
    delete got
    for (j = 1; j <= m; j++) {
      e = a[j]
      if (e in rew) e = rew[e]
      if (e == "" || (e in got)) continue
      got[e] = 1
      if (e in known) {
        ne[x]++; edge[x, ne[x]] = e
        if (open[e]) {
          by = by (by == "" ? "" : " ") e
          if (open[x] && e != x) { np[x]++; pred[x, np[x]] = e; ns[e]++; succ[e, ns[e]] = x }
        }
      } else if (!(e in ext)) { by = by (by == "" ? "" : " ") e; xd[x] = 1 }
    }
    blk[x] = by
  }
  if (ONLY == "" && !nonly) for (k = 1; k <= n; k++) if (!color[ids[k]]) dfs(ids[k], 0)
  for (k = 1; k <= n; k++) {
    x = ids[k]
    if ((ONLY != "" && x != ONLY) || (nonly && !(x in only))) continue
    d = ""; u = ""
    if (open[x]) {
      d = depthof(x)
      gen++; u = 0; h = 1; t = 1; q[1] = x; mark[x] = gen
      while (h <= t) {
        y = q[h++]
        for (j = 1; j <= ns[y]; j++) { z = succ[y, j]; if (mark[z] != gen) { mark[z] = gen; u++; q[++t] = z } }
      }
    }
    k1 = "[" shq(x) "]="
    ob = ob " " k1 shq((open[x] && blk[x] != "") ? "true" : "false"); oy = oy " " k1 shq(blk[x])
    od = od " " k1 shq(d); ou = ou " " k1 shq(u); oc = oc " " k1 shq((x in incyc) ? "true" : "false")
    m = split(blk[x], a, " ")
    for (j = 1; j <= m; j++) { e = a[j]; if ((e in known) && !(e in why)) { why[e] = 1; ow = ow " [" shq(e) "]=" shq("open: " (st[e] == "" ? "no state" : st[e])) } }
  }
  printf "DV_BLOCKED=(%s)\nDV_BY=(%s)\nDV_DEPTH=(%s)\nDV_UNBLOCKS=(%s)\nDV_CYCLE=(%s)\nGR_WHY=(%s)\n", ob, oy, od, ou, oc, ow
  oc = ""
  for (k = 1; k <= ncyc; k++) oc = oc " " shq(cyc[k])
  printf "GR_CYCLES=(%s)\n", oc
  # a show'"'"'s item: what names it in blocked_by_ids (as written), in the items'"'"' order
  if (ONLY != "") {
    ob = ""
    for (k = 1; k <= n; k++) { x = ids[k]; m = split(af[x], a, " "); for (j = 1; j <= m; j++) if (a[j] == ONLY) { ob = ob (ob == "" ? "" : " ") x; break } }
    if (ob != "") printf "BLOCKS[%s]=%s\n", shq(ONLY), shq(ob)
  }
}
function shq(v,   o, i) { o = ""; while ((i = index(v, "\047")) > 0) { o = o substr(v, 1, i - 1) "\047\\\047\047"; v = substr(v, i + 1) } return "\047" o v "\047" }
'

# What the items say (_itm_load's I_*, GR_FEED and GR_UNK), into DV_* and GR_CYCLES (above);
# [only]: one item's values alone (a show's: no cycles)
_gr_derive() {
  local only="${1:-}" id e
  local -a ext=()
  declare -gA DV_BLOCKED=() DV_BY=() DV_DEPTH=() DV_UNBLOCKS=() DV_CYCLE=() GR_WHY=() GR_EXT=()
  local -A rew=()
  GR_CYCLES=()
  # open and closed by the state's category (the store's: _itm_schema)
  _itm_schema
  # each entry that is not one of the store's ids, once (GR_UNK, _itm_load's): another store's
  # item, or this store's qualified (rewritten to its id: R lines), else never satisfied;
  # resolved by dsm, all at once (dsm record resolve)
  if [[ ${#GR_UNK[@]} -gt 0 ]]; then
    _gr_resolve "${GR_UNK[@]}"
    for e in "${GR_UNK[@]}"; do
      if _gr_ext "$e"; then ext+=("$e")
      elif [[ -n "$GX_OWN" ]]; then rew[$e]="$GX_OWN"
      fi
    done
  fi
  {
    for e in "${ext[@]}"; do printf 'X%s%s\n' "$US" "$e"; done
    for e in "${!rew[@]}"; do printf 'R%s%s%s%s\n' "$US" "$e" "$US" "${rew[$e]}"; done
    # the items (GR_FEED, _itm_load's: I<US>id<US>state<US>blocked_by each)
    printf "%s" "$GR_FEED"
  } > "${TMPDIR:-/tmp}/dsm-graph.$$"
  local script
  script=$(LC_ALL=C awk -v US="$US" -v ONLY="$only" -v CLOSED=" $IM_CLOSED " "$_GR_AWK" "${TMPDIR:-/tmp}/dsm-graph.$$") || anfs_fail 1 "the blocked-by graph could not be derived"
  rm -f "${TMPDIR:-/tmp}/dsm-graph.$$"
  # GR_WHY's own entries are the awk's; another store's (_gr_ext's) are kept
  local -A whyx=()
  for e in "${!GR_WHY[@]}"; do whyx[$e]="${GR_WHY[$e]}"; done
  eval "$script"
  for e in "${!whyx[@]}"; do GR_WHY[$e]="${whyx[$e]}"; done
}

# After: entries <e>... (none of the store's ids) as dsm resolves them (dsm record resolve: an id of
# another store by its prefix, <store id>:<id>): GRR_STATUS[e] (found, missing, nostore,
# ambiguous), GRR_OWN[e] (true: this store's, qualified), GRR_ID, GRR_STORE (its store's name),
# GRR_SID (its store's id), GRR_TYPE, GRR_STATE (its state:)
_gr_resolve() {
  local e st store id type own sid state
  declare -gA GRR_STATUS=() GRR_OWN=() GRR_ID=() GRR_STORE=() GRR_SID=() GRR_TYPE=() GRR_STATE=()
  while IFS="$US" read -r e st store id type own sid state; do
    [[ -n "$e" ]] || continue
    GRR_STATUS[$e]="$st" GRR_STORE[$e]="$store" GRR_ID[$e]="$id" GRR_TYPE[$e]="$type" GRR_OWN[$e]="$own"
    GRR_SID[$e]="$sid" GRR_STATE[$e]="$state"
  done < <(_dsm_self record resolve "$@" "${IM_SARGS[@]}" --json 2>/dev/null | jq -r --arg us "$US" \
    '.[] | [.ref, .status, (.store // ""), (.id // ""), (.type // ""), (.own | tostring), (.store_id // ""), ((.fields.state // "") | tostring)] | join($us)')
}

# Whether blocked_by_ids entry <e> (not one of the store's ids; _gr_resolve's) is satisfied: 0 when it
# names a done or dropped item of another store. GR_WHY[e] says why not; GX_OWN the id it is in
# this store when it is this store's own, qualified (<this store's id>:<id>), else ""
_gr_ext() {
  local e="$1"
  GX_OWN=""
  case "${GRR_STATUS[$e]:-missing}" in
    found) ;;
    nostore) GR_WHY[$e]=nostore; return 1 ;;
    ambiguous) GR_WHY[$e]=ambiguous; return 1 ;;
    *) GR_WHY[$e]=missing; return 1 ;;
  esac
  if [[ "${GRR_OWN[$e]}" == true ]]; then GX_OWN="${GRR_ID[$e]}"; return 1; fi
  [[ "${GRR_TYPE[$e]}" == items ]] || { GR_WHY[$e]=missing; return 1; }
  GR_EXT[$e]="${GRR_STORE[$e]}:${GRR_ID[$e]}"
  case "${GRR_STATE[$e]}" in
    done|dropped) return 0 ;;
    *) GR_WHY[$e]="open: ${GRR_STATE[$e]:-no state}"; return 1 ;;
  esac
}

# What an unsatisfied entry is, in words, into REPLY
_gr_why() {
  case "${GR_WHY[$1]:-missing}" in
    open:*) REPLY="${GR_WHY[$1]#open: }"; [[ -z "${GR_EXT[$1]:-}" ]] || REPLY="${GR_EXT[$1]}, $REPLY" ;;
    nostore) REPLY="its store is not on this machine" ;;
    ambiguous) REPLY="found in several stores: qualify it" ;;
    *) REPLY="no such item" ;;
  esac
}

# [lint: cycle] each loop of blocked_by_ids once, on its first item's file (error); [lint: blocked-by] a done
# item with an open blocked_by_ids entry (a warning: done before what blocked it)
_gr_lint() {
  local id c e rel
  local -a ids=()
  for c in "${GR_CYCLES[@]}"; do
    read -ra ids <<< "$c"
    rel="${IT_FILE[${ids[0]}]:-$IM_IDIR/${ids[0]}.md}"
    _ilint "$rel" 1 cycle error "blocked_by_ids: a cycle: ${c// / → } → ${ids[0]} (each blocked by the next): no order can finish it"
  done
  for id in "${IT_IDS[@]}"; do
    [[ "${IM_CATEGORY[${IT_STATE[$id]}]:-}" == done && -n "${DV_BY[$id]:-}" ]] || continue
    for e in ${DV_BY[$id]}; do
      _gr_why "$e"
      _ilint "${IT_FILE[$id]:-${IT_FILE[$id]}}" 1 blocked-by warning "done, but blocked_by_ids: $e is not ($REPLY)"
    done
  done
}

# --- wim graph show --------------------------------------------------------------------------

# The items <root> reaches both ways (what it waits on, and what waits on it, transitively), into
# GR_SEL[id]=1; every edge counts, whatever the states
_gr_reach() {
  local root="$1" x e
  local -a q=("$root")
  local -A back=()
  declare -gA GR_SEL=()
  for x in "${IT_IDS[@]}"; do for e in ${IT_BLOCKED_BY[$x]}; do back[$e]+=" $x"; done; done
  GR_SEL[$root]=1
  # up: what it is blocked by
  while [[ ${#q[@]} -gt 0 ]]; do
    x="${q[0]}" q=("${q[@]:1}")
    for e in ${IT_BLOCKED_BY[$x]:-}; do
      [[ -n "${IT_STATE[$e]+x}" && -z "${GR_SEL[$e]:-}" ]] || continue
      GR_SEL[$e]=1 q+=("$e")
    done
  done
  # down: what it blocks
  q=("$root")
  local -A down=([$root]=1)
  while [[ ${#q[@]} -gt 0 ]]; do
    x="${q[0]}" q=("${q[@]:1}")
    for e in ${back[$x]:-}; do
      [[ -z "${down[$e]:-}" ]] || continue
      down[$e]=1 GR_SEL[$e]=1 q+=("$e")
    done
  done
}

# The graph wim graph show draws, through the views (views.sql): <ref> (an id or a name: its graph
# both ways) or <unit> (its open items with an edge, and the open items they wait on) or neither
# (every open item with an edge), its items into IT_IDS (the store's order) and GR_SEL, each one's
# I_* and DV_* (DV_CYCLE: in a loop of blocked_by_ids), IT_STATE of the items their entries name,
# GR_WHY of those not satisfied, GR_ROOT the item <ref> names; its entries of no item of the store
# resolved first (dsm record resolve). 1 when the views cannot say it (a ref that is no item's id
# or active name, a unit no item has): wim's load says it, or why not
_gr_load_views() {
  local ref="$1" unit="$2" all="${3:-false}" f q u a line by e order
  local -a v=() unk=()
  _itm_sqlq "$ref"; q="$REPLY"
  _itm_sqlq "$unit"; u="$REPLY"
  a=0; [[ "$all" != true ]] || a=1
  _gr_sort_sql "$_ITM_UNBLOCKED_SORT"; order="$REPLY"
  local query="CREATE TEMP TABLE gr_root AS SELECT id FROM itm_items WHERE $q <> '' AND id = $q
  UNION ALL SELECT * FROM (SELECT id FROM itm_items WHERE $q <> '' AND name = $q AND open AND NOT EXISTS (SELECT 1 FROM itm_items WHERE id = $q) ORDER BY n DESC LIMIT 1);
CREATE TEMP TABLE gr_sel AS
WITH RECURSIVE up(id) AS (SELECT id FROM gr_root UNION SELECT x.e FROM up JOIN itm_entries x ON x.id = up.id JOIN itm_items i ON i.id = x.e),
  down(id) AS (SELECT id FROM gr_root UNION SELECT x.id FROM down JOIN itm_entries x ON x.e = down.id)
SELECT id FROM up UNION SELECT id FROM down;
INSERT INTO gr_sel SELECT i.id FROM itm_items i WHERE $q = '' AND i.open AND ($u = '' OR i.unit_id = $u)
  AND ($a OR EXISTS (SELECT 1 FROM itm_entries x WHERE x.id = i.id) OR EXISTS (SELECT 1 FROM itm_entries x WHERE x.e = i.id));
INSERT INTO gr_sel SELECT DISTINCT n.e FROM itm_unsat n WHERE $q = '' AND n.known AND n.x IN (SELECT id FROM gr_sel) AND n.e NOT IN (SELECT id FROM gr_sel);
CREATE TEMP TABLE gr_cyc AS
WITH RECURSIVE r(root, node) AS (SELECT g.x, g.e FROM itm_edges g WHERE g.known AND g.x IN (SELECT id FROM gr_sel)
  UNION SELECT r.root, g.e FROM r JOIN itm_edges g ON g.x = r.node AND g.known)
SELECT DISTINCT root AS id FROM r WHERE node = root;
CREATE TEMP TABLE gr_next AS
SELECT u.e AS id, group_concat(u.x, ' ') AS ids FROM (SELECT u.e, u.x FROM itm_unsat u JOIN itm_items y ON y.id = u.x AND y.open
  WHERE u.known AND (SELECT count(*) FROM itm_unsat w WHERE w.x = u.x) = 1 ORDER BY u.e, y.n) u GROUP BY u.e;
SELECT 'X', CASE WHEN $q <> '' AND NOT EXISTS (SELECT 1 FROM gr_root) THEN 'noref' END,
  CASE WHEN $u <> '' AND NOT EXISTS (SELECT 1 FROM itm_items WHERE unit_id = $u) THEN 'nounit' END, (SELECT id FROM gr_root),
  (SELECT value FROM dsm_params WHERE key = 'store');
SELECT DISTINCT '?', x.e FROM itm_entries x JOIN gr_sel s ON s.id = x.id WHERE x.e IN (SELECT entry FROM itm_unknown);
SELECT 'S', l.id, l.state, l.title, l.unit_id, l.priority, l.path, l.url, l.blocked_by_ids, l.blocked, l.depth, l.unblocks_count,
  CASE WHEN EXISTS (SELECT 1 FROM gr_cyc c WHERE c.id = l.id) THEN 'true' ELSE 'false' END,
  (SELECT group_concat(e, ' ') FROM (SELECT n.e FROM itm_unsat n JOIN itm_entries x ON x.id = n.x
     AND coalesce((SELECT own FROM itm_ext t WHERE t.entry = x.e AND t.kind = 'R'), x.e) = n.e WHERE n.x = l.id GROUP BY n.e ORDER BY min(x.k))),
  CASE WHEN l.depth <> '' THEN coalesce((SELECT ids FROM gr_next WHERE gr_next.id = l.id), '') ELSE '' END,
  CASE WHEN $u = '' OR l.unit_id = $u THEN 'true' ELSE 'false' END, l.created_at
FROM itm_list l JOIN gr_sel s ON s.id = l.id GROUP BY l.id ORDER BY l.n;
SELECT 'R', id FROM (SELECT l.id, l.priority, l.unblocks_count, l.created_at FROM itm_list l JOIN gr_sel s ON s.id = l.id
  WHERE ($u = '' OR l.unit_id = $u) AND l.state = (SELECT state FROM itm_queue) AND l.blocked = 'false' GROUP BY l.id) ORDER BY $order LIMIT 1;
SELECT DISTINCT 'K', i.id, i.state FROM itm_entries x JOIN gr_sel s ON s.id = x.id JOIN itm_items i ON i.id = x.e;"
  declare -gA GR_WHY GR_EXT
  _itm_views "$query"; f="$REPLY"
  if LC_ALL=C grep -q '^?' "$f"; then
    mapfile -t unk < <(LC_ALL=C grep '^?' "$f" | cut -d"$US" -f2)
    _itm_vext "${unk[@]}"
    _itm_views "$query"; f="$REPLY"
  fi
  _itm_reset
  declare -gA DV_BLOCKED=() DV_BY=() DV_DEPTH=() DV_UNBLOCKS=() DV_CYCLE=() GR_SEL=() GR_NEXT=() GR_SCOPE=()
  GR_ROOT="" GR_REC=""
  while IFS= read -r line; do
    IFS="$US" read -ra v <<< "$line" || true
    v+=("" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "" "")
    case "${v[0]}" in
      X) [[ -z "${v[1]}${v[2]}" ]] || return 1
         GR_ROOT="${v[3]}" _IM_RSTORE="${v[4]}" ;;
      S) IT_IDS+=("${v[1]}") GR_SEL[${v[1]}]=1
         IT_STATE[${v[1]}]="${v[2]}" IT_TITLE[${v[1]}]="${v[3]}" IT_UNIT[${v[1]}]="${v[4]}" IT_PRIORITY[${v[1]}]="${v[5]}"
         IT_PATH[${v[1]}]="${v[6]}" IT_URL[${v[1]}]="${v[7]}" IT_BLOCKED_BY[${v[1]}]="${v[8]}" DV_BLOCKED[${v[1]}]="${v[9]}"
         DV_DEPTH[${v[1]}]="${v[10]}" DV_UNBLOCKS[${v[1]}]="${v[11]}" DV_CYCLE[${v[1]}]="${v[12]}" DV_BY[${v[1]}]="${v[13]}"
         GR_NEXT[${v[1]}]="${v[14]}" GR_SCOPE[${v[1]}]="${v[15]}" IT_CREATED[${v[1]}]="${v[16]}" ;;
      R) GR_REC="${v[1]}" ;;
      K) [[ -n "${IT_STATE[${v[1]}]+x}" ]] || IT_STATE[${v[1]}]="${v[2]}" ;;
    esac
  done < "$f"
  # an entry not satisfied that is one of the store's items: open, its state
  for line in "${IT_IDS[@]}"; do
    for e in ${DV_BY[$line]}; do [[ -z "${IT_STATE[$e]+x}" ]] || GR_WHY[$e]="open: ${IT_STATE[$e]:-no state}"; done
  done
  [[ -z "$ref" || -n "$GR_ROOT" ]] || return 1
  IM_LOADED=1
}

# A Mermaid node's id: the item's id, - made _
_gr_mid() { REPLY="${1//[^a-zA-Z0-9]/_}"; }

# The order of a --sort spec (k1,-k2: _ITM_UNBLOCKED_SORT) as an SQL ORDER BY's terms over the
# list's columns, into REPLY: as anfs_table's sort orders them (version order: an empty value
# first, last when descending; a number by its value), the id last
_gr_sort_sql() {
  local k d out="" n
  local -a ks=()
  IFS=, read -ra ks <<< "$1"
  for k in "${ks[@]}"; do
    d=""
    [[ "$k" != -* ]] || { d=" DESC"; k="${k#-}"; }
    case "$k" in priority|unblocks_count|depth) n="CAST($k AS INTEGER)" ;; *) n="$k" ;; esac
    if [[ -n "$d" ]]; then out+="${out:+, }($k = '') ASC, $n DESC"; else out+="${out:+, }($k <> '') ASC, $n"; fi
  done
  REPLY="${out:+$out, }id"
}

# The recommended item's reason in words (graph show's reason), into REPLY: why it can start, its
# priority, what finishing it unblocks, when it was created
_gr_reason() {
  local id="$1" p="${IT_PRIORITY[$1]:-}" u="${DV_UNBLOCKS[$1]:-0}" n=0 w
  for w in ${GR_NEXT[$id]:-}; do n=$(( n + 1 )); done
  REPLY="ready, nothing open in its way; "
  if [[ -n "$p" ]]; then REPLY+="priority $p"; else REPLY+="no priority"; fi
  REPLY+="; unblocks $u, $n ready next"
  [[ -z "${IT_CREATED[$id]:-}" ]] || REPLY+="; created ${IT_CREATED[$id]:0:10}"
}

# wim graph show [<id>] [--unit u] [--all] [--format mermaid]: the graph as layers (a row per item,
# DEPTH first: depth 0 can start; a layer's items may run in parallel), or Mermaid. <id>: that
# item's graph both ways, closed items too (marked); --unit: the unit's open items with a blocked_by_ids
# edge, and the open items outside it they wait on; neither: every open item with an edge; --all:
# every open item (the unit's), edge or none. Each row its ready_next_ids, in_scope and, on one,
# recommended with its reason (list --unblocked's head among the rows in scope)
_gr_cmd_graph() {
  # --unit is the table's list flag (its key unit_id): here it chooses the graph, so its rows are
  # not filtered by it again (what they wait on is outside the unit)
  local unit="${CLI_FILTER[unit_id]:-}"
  [[ "$unit" != *$'\n'* && "$unit" != *,* && "$unit" != *[\*\?\[]* ]] || cli_usage_err "--unit: one unit's id"
  unset 'CLI_FILTER[unit_id]'
  local ref="${1:-}" fmt="${CLI_OPT[format]:-text}" all="${CLI_OPT[all]:-false}" id e url store="" root=""
  case "$fmt" in text|mermaid) ;; *) cli_usage_err "--format $fmt: text or mermaid" ;; esac
  [[ -z "$ref" || -z "$unit" ]] || cli_usage_err "give an id or --unit, not both"
  [[ -z "$ref" || "$all" != true ]] || cli_usage_err "give an id or --all, not both"
  _itm_source "${CLI_OPT[source]:-}" "$ref"
  local -A sel=() has=()
  declare -gA GR_NEXT=() GR_SCOPE=()
  GR_REC=""
  # through the views: the graph's items alone, the rows' order theirs
  if _gr_load_views "$ref" "$unit" "$all"; then
    store="${_IM_RSTORE:-}" root="$GR_ROOT"
    for id in "${!GR_SEL[@]}"; do sel[$id]=1; done
    if [[ "$fmt" == mermaid ]]; then _gr_mermaid sel "$root"; return 0; fi
    _gr_rows sel "$root" "$store"
    return 0
  fi
  _itm_load
  store="${_IM_RSTORE:-}"
  _gr_derive
  for id in "${IT_IDS[@]}"; do
    for e in ${IT_BLOCKED_BY[$id]}; do
      has[$id]=1
      [[ -z "${IT_STATE[$e]+x}" ]] || has[$e]=1
    done
  done
  if [[ -n "$ref" ]]; then
    root="$ref"
    if [[ -z "${IT_STATE[$root]+x}" ]]; then
      _itm_find "$ref" && [[ "$FOUND" == item ]] || anfs_fail_next "$EX_NOTFOUND" "dsm item list" "$ref: no item of $(anfs_display "$IM_SRC") has that id or name"
      root="$REPLY"
    fi
    _gr_reach "$root"
    for id in "${!GR_SEL[@]}"; do sel[$id]=1; done
  else
    if [[ -n "$unit" ]]; then
      local u=false
      for id in "${IT_IDS[@]}"; do [[ "${IT_UNIT[$id]}" != "$unit" ]] || { u=true; break; }; done
      $u || [[ -n "${UT_FILE[$unit]:-}" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm document list --kind unit" "$unit: no unit of $(anfs_display "$IM_SRC")"
    fi
    for id in "${IT_IDS[@]}"; do
      [[ -n "${DV_DEPTH[$id]}" && -n "${has[$id]:-}" ]] || continue
      [[ -z "$unit" || "${IT_UNIT[$id]}" == "$unit" ]] || continue
      sel[$id]=1
      # what it waits on, outside the unit too
      for e in ${DV_BY[$id]}; do [[ -z "${IT_STATE[$e]+x}" ]] || sel[$e]=1; done
    done
  fi
  if [[ "$fmt" == mermaid ]]; then _gr_mermaid sel "$root"; return 0; fi
  _gr_rows sel "$root" "$store"
}

# The graph's rows of the selected items (the name of an assoc array: id -> 1), <root> its root:
# open items by depth, then what they unblock (most first); closed ones last
_gr_rows() {
  local -n _sr="$1"
  local root="$2" store="$3" id url isroot rec reason="" k by e2 d
  {
    for id in "${IT_IDS[@]}"; do
      [[ -n "${_sr[$id]:-}" ]] || continue
      d="${DV_DEPTH[$id]}" by=""
      if [[ -n "$d" ]]; then printf -v k '%04d%s%05d' "$d" "$US" "$(( 99999 - ${DV_UNBLOCKS[$id]:-0} ))"; else k="9999${US}99999"; fi
      for e2 in ${IT_BLOCKED_BY[$id]}; do by+="${by:+ }$e2"; done
      url="${IT_URL[$id]:-}" isroot=false rec=false reason=""
      [[ "$id" != "$root" ]] || isroot=true
      if [[ -n "$GR_REC" && "$id" == "$GR_REC" ]]; then rec=true; _gr_reason "$id"; reason="$REPLY"; fi
      printf '%s%s' "$k" "$US"
      anfs_row "$id" "$d" "${IT_STATE[$id]}" "${DV_UNBLOCKS[$id]}" "${IT_TITLE[$id]}" \
        "$by" "${DV_BLOCKED[$id]}" "${DV_CYCLE[$id]}" "${IT_UNIT[$id]}" "${IT_PRIORITY[$id]}" \
        "$isroot" "${IT_PATH[$id]}" "$url" "$store" "${GR_NEXT[$id]:-}" "${GR_SCOPE[$id]:-true}" "$rec" "$reason"
    done
  } | LC_ALL=C sort -t"$US" -k1,1 -k2,2 -s | cut -d"$US" -f3- | anfs_table
  if [[ -n "$GR_REC" && -n "${_sr[$GR_REC]:-}" ]] && ! anfs_json_on; then
    _gr_reason "$GR_REC"
    anfs_info "Next: $GR_REC ${IT_TITLE[$GR_REC]} ($REPLY)"
  fi
}

# The selected items (the name of an assoc array: id -> 1) as a Mermaid flowchart: an edge from
# what blocks to what it blocks; a node's label its id and title, its class its state (open,
# blocked, done, the root: <root>), the depth and unblocks N in the label
_gr_mermaid() {
  local -n _s="$1"
  local root="${2:-}"
  local id e t m n lbl
  printf 'flowchart LR\n'
  for id in "${IT_IDS[@]}"; do
    [[ -n "${_s[$id]:-}" ]] || continue
    _gr_mid "$id"; m="$REPLY"
    t="${IT_TITLE[$id]}"
    (( ${#t} <= 48 )) || t="${t:0:47}…"
    t="${t//\"/#quot;}"
    lbl="$id: $t"
    if [[ -n "${DV_DEPTH[$id]}" ]]; then
      lbl+="<br/>${IT_STATE[$id]}, depth ${DV_DEPTH[$id]}"
      (( ${DV_UNBLOCKS[$id]:-0} == 0 )) || lbl+=", unblocks ${DV_UNBLOCKS[$id]}"
    else
      lbl+="<br/>${IT_STATE[$id]}"
    fi
    printf '  %s["%s"]\n' "$m" "$lbl"
  done
  for id in "${IT_IDS[@]}"; do
    [[ -n "${_s[$id]:-}" ]] || continue
    _gr_mid "$id"; m="$REPLY"
    for e in ${IT_BLOCKED_BY[$id]}; do
      if [[ -n "${IT_STATE[$e]+x}" ]]; then
        [[ -n "${_s[$e]:-}" ]] || continue
        _gr_mid "$e"; n="$REPLY"
        printf '  %s --> %s\n' "$n" "$m"
      else
        # an entry of another store, or none: a node of its own, dashed
        _gr_mid "x_$e"; n="$REPLY"
        _gr_why "$e"
        [[ -n "${DV_BY[$id]}" && " ${DV_BY[$id]} " == *" $e "* ]] || REPLY=done
        printf '  %s(["%s: %s"]) -.-> %s\n' "$n" "${e//\"/#quot;}" "${REPLY//\"/#quot;}" "$m"
        printf '  class %s ext\n' "$n"
      fi
    done
  done
  local -a open=() blocked=() closed=() cyc=()
  for id in "${IT_IDS[@]}"; do
    [[ -n "${_s[$id]:-}" ]] || continue
    _gr_mid "$id"; m="$REPLY"
    if [[ -z "${DV_DEPTH[$id]}" ]]; then closed+=("$m")
    elif [[ "${DV_BLOCKED[$id]}" == true ]]; then blocked+=("$m")
    else open+=("$m")
    fi
    [[ "${DV_CYCLE[$id]}" != true ]] || cyc+=("$m")
  done
  printf '  classDef done stroke-dasharray:3 3,opacity:0.6\n  classDef blocked stroke-width:2px,stroke-dasharray:6 3\n  classDef ext stroke-dasharray:2 2,opacity:0.7\n  classDef cycle stroke-width:3px\n  classDef root stroke-width:3px\n'
  [[ ${#closed[@]} -eq 0 ]] || printf '  class %s done\n' "$(IFS=,; echo "${closed[*]}")"
  [[ ${#blocked[@]} -eq 0 ]] || printf '  class %s blocked\n' "$(IFS=,; echo "${blocked[*]}")"
  [[ ${#cyc[@]} -eq 0 ]] || printf '  class %s cycle\n' "$(IFS=,; echo "${cyc[*]}")"
  if [[ -n "$root" ]]; then _gr_mid "$root"; printf '  class %s root\n' "$REPLY"; fi
}

# --- Writing blocked_by_ids (wim update, wim create --blocked-by) --------------------------------------

# A blocked_by_ids entry as given (an id or old name of the store's, <store id>:<id>, or an id whose
# prefix is another store's) as written into REPLY: the store's own id, a bare id of another store
# whose prefix is that store's alone, else <store id>:<id>. A failure for one that names no item
# here, or one found in several stores unqualified
_gr_blocked_by_entry() {
  local a="$1"
  if [[ -n "${IT_FILE[$a]:-}" ]]; then REPLY="$a"; return 0; fi
  if [[ -n "${IT_NAMED[$a]:-}" ]]; then REPLY="${IT_NAMED[$a]}"; return 0; fi
  _gr_resolve "$a"
  case "${GRR_STATUS[$a]:-missing}" in
    found) ;;
    ambiguous) anfs_fail_next 1 "dsm store list" "blocked_by_ids: $a: in several stores; qualify it, <store id>:$a" ;;
    *) anfs_fail_next 1 "dsm item list" "blocked_by_ids: $a: no such item, here or in another store on this machine (dsm store list)" ;;
  esac
  if [[ "${GRR_OWN[$a]}" == true ]]; then
    [[ -n "${IT_FILE[${GRR_ID[$a]}]:-}" ]] || anfs_fail_next 1 "dsm item list" "blocked_by_ids: $a: no such item"
    REPLY="${GRR_ID[$a]}"
    return 0
  fi
  [[ "${GRR_TYPE[$a]}" == items ]] || anfs_fail_next 1 "dsm item list" "blocked_by_ids: $a: no such item, here or in another store on this machine (dsm store list)"
  if [[ "$a" != *:* ]]; then REPLY="${GRR_ID[$a]}"; else REPLY="${GRR_SID[$a]:-${a%%:*}}:${GRR_ID[$a]}"; fi
}

# Whether giving item <id> the blocked_by_ids entries <entries> (space-separated) makes a loop: one of them
# is, through the store's blocked_by_ids edges, blocked by <id> already. REPLY the path found (<entry> ... <id>)
_gr_would_cycle() {
  local id="$1" e x n
  local -a q=()
  local -A from=() seen=()
  for e in $2; do
    [[ "$e" != "$id" ]] || { REPLY="$id"; return 0; }
    [[ -n "${IT_FILE[$e]:-}" ]] || continue
    q+=("$e") seen[$e]=1
  done
  while [[ ${#q[@]} -gt 0 ]]; do
    x="${q[0]}" q=("${q[@]:1}")
    for n in ${IT_BLOCKED_BY[$x]:-}; do
      if [[ "$n" == "$id" ]]; then
        REPLY="$id"
        while [[ -n "$x" ]]; do REPLY="$x → $REPLY"; x="${from[$x]:-}"; done
        return 0
      fi
      [[ -n "${IT_FILE[$n]:-}" && -z "${seen[$n]:-}" ]] || continue
      seen[$n]=1 from[$n]="$x" q+=("$n")
    done
  done
  return 1
}
