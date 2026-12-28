#!/usr/bin/env bash
# agm dispatch and agm route: anfsd's dispatch, which agm pauses, resumes and shows (anfs-gptfs
# (B)), and the routes, which agm publishes, lists and checks an event against (anfs-gptfs Q25: a
# noun of their own, `agm route`). The routes are space.yml's agm.routes (anfs-gptfs Q25 with Q33
# b: a route says which events wake the coordinator; the notify routes stay anfsd's, anfsd.routes,
# anfs bus route list), read through `anfsd routes --json` and `anfsd match` (one parser: anfsd's).
#
# A block is read only by its package (anfs-1e99h Q5, Q13): anfsd reads agm's coordinator and
# routes from agm's projection on the bus, never from the file. agm publishes it (agm route apply),
# a key a space in agm's KV bucket, built host-ready (Q14):
#
#   routes.<host>.<space id>   {"space","id","host","published","agm":{"coordinator","routes"}}
#                              (agm: null when the space has neither)
#
# in full, on a change (wsm's space.installed and space.removed: agm __routes; agm job merge, a
# source moved), when the bus is installed or anfsd started (meta.projection: anfs bus up, restart
# and reload run it), and on request. A space with no key dispatches nothing (anfsd fails closed).
#
#   dispatch pause [--reason TEXT]   no headless session starts until resume (the bus's
#                              dispatch.pause in agm's bucket; anfsd's breaker writes anfsd's, after
#                              ANFS_ANFSD_BREAKER failing in a row: anfs-1e99h)
#   dispatch resume            a newer dispatch.pause, not paused: what waits starts
#   dispatch show              paused or not, and why, as anfsd reads the bus (fail closed)
#   route apply [-n]           agm's projection of each installed space's coordinator and routes
#                              onto the bus: a key published, kept (unchanged) or removed (a space
#                              gone), a row each; 69 without the bus
#   route list                 ROUTE STATUS SPACE ON HARNESS TOOLS, through anfsd routes --json
#   route check [event options] [space.yml...]
#                              what the routes would do with an event, starting and writing
#                              nothing (anfsd match): a read. A headless session for an event of
#                              the log is agm session create --event <id>
#
# Sourced by agm after lib/anfs/tools/agm/headless.sh (_ag_anfsd, _ag_v).

cli_group dispatch "anfsd's dispatch: its pause (agm route: its routes)"
cli_cmd "dispatch pause" "Start no headless session until resume

Pause dispatch: anfsd starts no headless session until agm dispatch resume;
what is queued waits, nothing is dropped, working sessions go on (agm session
rm for them). The pause is on the bus (dispatch.pause in agm's bucket), so it
holds with anfsd down; anfsd's breaker pauses too, after ANFS_ANFSD_BREAKER failing
in a row. Without the bus nothing is written (anfsd starts none while it cannot
read it)" \
  --opt "--reason TEXT: Why (said by anfs bus status and anfsd's log)" \
  --opt "-n --dry-run: Print the plan: the pause it would write; change nothing" --changes \
  --example "agm dispatch pause --reason 'the release'"
cli_cmd "dispatch resume" "Start headless sessions again after a pause (or the breaker)" \
  --opt "-n --dry-run: Print the plan: the resume it would write; change nothing" --changes
cli_cmd "dispatch show" "Whether dispatch is paused, and why, as anfsd reads the bus" --detail "status paused?:- since by reason from"
cli_group route "The routes of the installed spaces: which events wake a coordinator"
cli_cmd "route apply" "Publish each installed space's coordinator and routes on the bus

Make the bus hold what the installed spaces' files declare: agm's projection
of each space's coordinator and routes (space.yml's agm.coordinator and
agm.routes), the key routes.<host>.<space id> in agm's KV bucket, where
anfsd reads them. A row each: published (new or changed), kept (as it is) or
removed (the space is no longer installed). A space with no key dispatches
nothing. Run by anfs bus up, restart and reload, and when wsm installs or
removes a space; 69 without the bus. -n prints the plan" \
  --opt "-n --dry-run: Print the plan: each key it would publish or remove; change nothing" --changes \
  --example "agm route apply -n"
cli_cmd "route list" "The routes of the installed spaces (space.yml's agm.routes)

The routes of the installed spaces, as anfsd reads them from agm's
projection on the bus (agm route apply): ROUTE STATUS SPACE ON HARNESS
TOOLS (ok, invalid, disabled, unavailable: valid, but this machine lacks its
harness or agm, or its harness cannot be held to a tool set; off: the space's
dispatcher is none; missing: the space's projection is not on the bus, so
none of its routes dispatches; the reason, overflow and hold in --json).
TOOLS is what a headless session may use: the route's or the coordinator's
tools:, or the read-only default. The notify routes are anfsd's (anfs bus
route list)" \
  --example "agm route ls" \
  --table "ROUTE:route STATUS:status SPACE:space ON:on HARNESS:harness TOOLS:tools :reason :job :space_id :tools_from"
cli_cmd "route check" "What each route would do with an event, starting and writing nothing

What each route would do with an event, starting and writing nothing (anfsd
match): an event line (--event FILE, - for stdin) or one built from --type,
--subject, --data K=V (again for more) and --space; the space.yml files to
read instead of the installed spaces' may follow. anfsd dispatches an event
as it arrives; a headless session for an event of the log is agm session
create --event <id>" \
  --passthrough --arg "[event...]: --event FILE, or --type, --subject, --data K=V, --space; then space.yml files" --result records \
  --example "agm route check --type report.created --space anfs"

cmd_route_list() {
  local json rule st space on h reason job sid tools from
  _ag_anfsd
  json=$("$REPLY" routes --json) || anfs_die "anfsd routes failed"
  while IFS=$'\t' read -r rule st space on h reason job sid tools from; do
    [[ -n "$rule" ]] || continue
    _ag_v "$on"; on="$REPLY"; _ag_v "$h"; h="$REPLY"; _ag_v "$reason"; reason="$REPLY"; _ag_v "$job"; job="$REPLY"; _ag_v "$sid"; sid="$REPLY"
    _ag_v "$from"; from="$REPLY"; _ag_v "$tools"; tools="$REPLY"
    # the tool set (anfsd v0.8.0, anfs-f03d): - from an older anfsd, which says none
    [[ "$from" != default ]] || tools+=" (default)"
    anfs_row "$rule" "$st" "$space" "$on" "$h" "$tools" "$reason" "$job" "$sid" "$from"
  done < <(yq -p json -o tsv '.[] | [.route, .status, .space, (.on | sub("^$"; "-")), (.harness | sub("^$"; "-")),
      (.reason | sub("^$"; "-")), (.job | sub("^$"; "-")), (.space_id | sub("^$"; "-")),
      ((.tools // []) | join(" ") | sub("^$"; "-")), (.tools_from // "" | sub("^$"; "-"))]' <<< "$json") | anfs_table
}


# --- the pause: the bus's (anfs-1e99h) ---------------------------------------------------------
# dispatch.pause in agm's KV bucket (agm dispatch pause, agm dispatch resume) and in anfsd's (its breaker; an older
# anfsd's flag, anfsd migrate): {"paused":true|false,"since":"<UTC>","by":"<actor>","reason":"..."};
# the newest by since holds, a pause winning a tie, as anfsd reads it. anfsd fails closed: the bus
# unread, or no pause key anywhere, and it starts no headless session. Through anfs/nats's kv.sh (agm's user).

AGM_PAUSE_KEY=dispatch.pause
AGM_PAUSE_BUCKETS="agm anfsd"

# kv.sh (anfs/nats's): 69 when the bus is not installed here
_ag_kv() {
  declare -F anfs_kv_get >/dev/null && return 0
  local lib
  lib="$(anfs_lib_dir anfs.d/nats)/kv.sh"
  [[ -f "$lib" ]] || anfs_fail_next 69 "ppm install anfs/nats" "no ${lib/#$HOME/\~}: the bus (anfs/nats) is not installed here"
  # shellcheck source=/dev/null
  source "$lib"
}

# An act anfsd must see (an event it acts on, a key in agm's bucket), refused in a job's sandbox
# in one line (core's anfs_bus_ok; anfs-1e99h Q11); -n, which changes nothing, goes on
_agm_bus_ok() { ${CLI_OPT[dry-run]:-false} || anfs_bus_ok "agm $1" || exit 1; }

# The pause as the bus says it, into AG_PAUSE: paused, running, none (no pause key: anfsd holds
# dispatch until agm dispatch resume), bad (a key that cannot be read: anfsd holds it) or unknown (the bus
# could not be asked: _AG_PAUSE_WHY); and of the newest key AG_PAUSE_{SINCE,BY,REASON,FROM} (its
# bucket) and AG_PAUSE_T (its since, epoch seconds; -1 with none)
_ag_pause_read() {
  local b rc p since by reason
  AG_PAUSE=none _AG_PAUSE_WHY="" AG_PAUSE_SINCE="" AG_PAUSE_BY="" _AG_PAUSE_REASON="" AG_PAUSE_FROM="" AG_PAUSE_T=-1
  _ag_kv
  for b in $AGM_PAUSE_BUCKETS; do
    rc=0
    anfs_kv_get agm "$b" "$AGM_PAUSE_KEY" || rc=$?
    case "$rc" in
      0) ;;
      1) continue ;;
      *) AG_PAUSE=unknown _AG_PAUSE_WHY="$ANFS_KV_ERR"; return 0 ;;
    esac
    IFS=$'\t' read -r p since by reason < <(yq -p json -o tsv '[.paused, .since, .by, (.reason // "")]' <<< "$REPLY" 2>/dev/null) || p=""
    if [[ "$p" != true && "$p" != false || ! "$since" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ || -z "$by" ]]; then
      AG_PAUSE=bad _AG_PAUSE_WHY="$b's $AGM_PAUSE_KEY cannot be read" AG_PAUSE_FROM="$b"
      return 0
    fi
    _am_epoch "$since"
    if (( REPLY > AG_PAUSE_T )) || { (( REPLY == AG_PAUSE_T )) && [[ "$p" == true ]]; }; then
      AG_PAUSE_T="$REPLY" AG_PAUSE_SINCE="$since" AG_PAUSE_BY="$by" _AG_PAUSE_REASON="$reason" AG_PAUSE_FROM="$b"
      if [[ "$p" == true ]]; then AG_PAUSE=paused; else AG_PAUSE=running; fi
    fi
  done
}

# The pause's line: since <time> by <who>: <why> (anfsd's log and dispatch.json say it so)
_ag_pause_line() { REPLY="since $AG_PAUSE_SINCE by $AG_PAUSE_BY: ${_AG_PAUSE_REASON:-paused}"; }

# Write agm's pause key (<paused> <by> <reason>), its since now or, when the newest key is not
# older, a second after it (so it is the newest); 69 when it was not written
_ag_pause_write() {
  local paused="$1" by="$2" reason="$3" t json
  t=$(date -u +%s)
  (( t > AG_PAUSE_T )) || t=$((AG_PAUSE_T + 1))
  if [[ "$(uname)" == Darwin ]]; then t=$(date -u -r "$t" +%Y-%m-%dT%H:%M:%SZ); else t=$(date -u -d "@$t" +%Y-%m-%dT%H:%M:%SZ); fi
  json=$(P="$paused" S="$t" B="$by" R="$reason" yq -n -o json -I0 \
    '.paused = (strenv(P) == "true") | .since = strenv(S) | .by = strenv(B) | .reason = strenv(R) | with(select(.reason == ""); del(.reason))')
  anfs_kv_put agm "$AGM_PAUSE_KEY" "$json" ||
    anfs_fail_next 69 "anfs bus status" "the pause not written to the bus: $ANFS_KV_ERR"
  AG_PAUSE_SINCE="$t" AG_PAUSE_BY="$by" _AG_PAUSE_REASON="$reason" AG_PAUSE_FROM=agm
}

cmd_dispatch_pause() {
  local reason="${CLI_OPT[reason]:-paused by hand}" by
  _agm_bus_ok "dispatch pause"
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  [[ "$reason" != *[$'
	']* ]] || anfs_fail 64 "--reason is one line"
  _ag_pause_read
  if [[ "$AG_PAUSE" == paused ]]; then
    _ag_pause_line
    anfs_change dispatch.pause keep - "already paused: $REPLY"
    anfs_changes_end "Dispatch is paused already"
    return
  fi
  [[ "$AG_PAUSE" != unknown ]] ||
    anfs_fail_next 69 "anfs bus status" "the bus cannot be asked ($_AG_PAUSE_WHY): nothing written (anfsd starts no headless session while it cannot read the bus)"
  anfs_change dispatch.pause update plan "paused, by $by: $reason (agm's bucket)"
  anfs_changes_plan "Would pause dispatch"
  _ag_pause_write true "$by" "$reason"
  anfs_change dispatch.pause update done "paused: no headless session starts until agm dispatch resume (working ones go on: agm session rm)"
  anfs_changes_end "Paused dispatch" "agm dispatch resume"
}

cmd_dispatch_resume() {
  local by
  _agm_bus_ok "dispatch resume"
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  _ag_pause_read
  if [[ "$AG_PAUSE" == running ]]; then
    anfs_change dispatch.pause keep - "not paused"
    anfs_changes_end "Dispatch is not paused"
    return
  fi
  [[ "$AG_PAUSE" != unknown ]] ||
    anfs_fail_next 69 "anfs bus status" "the bus cannot be asked ($_AG_PAUSE_WHY): nothing written"
  anfs_change dispatch.pause update plan "resumed, by $by (agm's bucket, newer than every pause)"
  anfs_changes_plan "Would resume dispatch"
  # newer than every pause key, so it holds (anfsd's watch wakes its scheduler: what waits starts,
  # the breaker's count reset); a key of anfsd's that cannot be read still holds dispatch
  _ag_pause_write false "$by" ""
  if [[ "$AG_PAUSE" == bad && "$AG_PAUSE_FROM" != agm ]]; then
    anfs_warn "resumed in agm's bucket; $_AG_PAUSE_WHY, so anfsd still starts no headless session (anfs bus nats -- kv get $AG_PAUSE_FROM $AGM_PAUSE_KEY)"
  fi
  anfs_change dispatch.pause update done resumed
  anfs_changes_end "Resumed dispatch" "agm dispatch pause"
}

# Whether dispatch is paused, as anfsd reads the bus (fail closed: none, bad and unknown are paused)
cmd_dispatch_show() {
  _ag_pause_read
  case "$AG_PAUSE" in
    running)
      anfs_field status "not paused"
      anfs_field paused false ;;
    paused)
      anfs_field status paused
      anfs_field paused true
      anfs_field since "$AG_PAUSE_SINCE"
      anfs_field by "$AG_PAUSE_BY"
      anfs_field reason "$_AG_PAUSE_REASON" ;;
    none)
      anfs_field status paused
      anfs_field paused true
      anfs_field reason "no $AGM_PAUSE_KEY on the bus: anfsd starts no headless session until agm dispatch resume" ;;
    *)
      anfs_field status paused
      anfs_field paused true
      anfs_field reason "$_AG_PAUSE_WHY: anfsd starts no headless session while it cannot read it (anfs bus status)" ;;
  esac
  [[ -z "$AG_PAUSE_FROM" || "$AG_PAUSE" != paused ]] || anfs_field from "$AG_PAUSE_FROM"
  anfs_detail
}

# --- the projection: agm's coordinator and routes on the bus (anfs-1e99h Q5) -------------------

AGM_ROUTES_PREFIX=routes.

# The value of <space> <id> <host> <agm block JSON> into REPLY, published now; AG_ROUTES_SAME the
# value without its time, to compare with the key on the bus
_ag_routes_value() {
  local now
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  REPLY=$(S="$1" I="$2" H="$3" T="$now" yq -p json -o json -I0 \
    '{"space": strenv(S), "id": strenv(I), "host": strenv(H), "published": strenv(T),
      "agm": ((.coordinator // null) as $c | (.routes // null) as $r
        | with(select($c == null and $r == null); . = null)
        | with(select(. != null); . = ({"coordinator": $c, "routes": $r} | with_entries(select(.value != null)))))}' <<< "${4:-null}")
  _ag_routes_same "$REPLY"
}
_ag_routes_same() {
  AG_ROUTES_SAME=$(yq -p json -o json -I0 '{"space": .space, "id": .id, "host": .host, "agm": .agm}' <<< "$1" 2>/dev/null) || AG_ROUTES_SAME=""
}

# What agm's projection on the bus should be against what it is, into AG_PLAN: a row each,
# <label> TAB <keep|create|update|remove> TAB <key> TAB <value> (keep and remove: no value), and
# AG_HOST. 0; 69 with AG_PLAN_WHY when there is no bus to compare with, or it cannot be asked
_ag_routes_plan() {
  local json sp id st agm key rc k
  local -A want=()
  AG_PLAN=() AG_PLAN_WHY="" AG_HOST=""
  if ! declare -F anfs_kv_get >/dev/null; then
    [[ -f "$(anfs_lib_dir anfs.d/nats)/kv.sh" ]] || { AG_PLAN_WHY="the bus (anfs/nats) is not installed here"; return 69; }
    # shellcheck source=/dev/null
    source "$(anfs_lib_dir anfs.d/nats)/kv.sh"
  fi
  declare -F anfs_event_host >/dev/null || source "$_ANFS_LIB_DIR/events.sh"
  anfs_event_host; AG_HOST="$REPLY"
  [[ -n "$AG_HOST" ]] || { AG_PLAN_WHY="no host name to key the projection by (ANFS_HOST)"; return 69; }
  # the bus asked once before anything is planned
  rc=0
  anfs_kv_keys agm agm || rc=$?
  (( rc != 2 )) || { AG_PLAN_WHY="the bus cannot be asked: $ANFS_KV_ERR"; return 69; }
  local -a have=("${ANFS_KV_KEYS[@]}")
  json=$(ANFS_LOG=off wsm ls --json --space all </dev/null) || { AG_PLAN_WHY="the installed spaces cannot be listed (wsm ls --json failed)"; return 69; }
  while IFS=$'\t' read -r sp id st agm; do
    [[ -n "$id" && "$id" != null ]] || continue
    # what anfsd does not load has no projection (wsm ls: invalid, not in the source)
    [[ "$st" != invalid && "$st" != "not in the source" ]] || continue
    key="$AGM_ROUTES_PREFIX$AG_HOST.$id"
    want[$key]=1
    _ag_routes_value "$sp" "$id" "$AG_HOST" "$agm"
    local value="$REPLY" same="$AG_ROUTES_SAME" old=""
    rc=0
    anfs_kv_get agm agm "$key" || rc=$?
    (( rc != 2 )) || { AG_PLAN_WHY="the bus cannot be asked: $ANFS_KV_ERR"; return 69; }
    if (( rc == 0 )); then _ag_routes_same "$REPLY"; old="$AG_ROUTES_SAME"; fi
    if [[ -n "$old" && "$old" == "$same" ]]; then AG_PLAN+=("$sp"$'\t'keep$'\t'"$key"$'\t')
    elif (( rc == 0 )); then AG_PLAN+=("$sp"$'\t'update$'\t'"$key"$'\t'"$value")
    else AG_PLAN+=("$sp"$'\t'create$'\t'"$key"$'\t'"$value")
    fi
  done < <(TAB=$'\t' yq -p json -oy -r '.[] | (.space // "") + strenv(TAB) + (.id // "" | tostring) + strenv(TAB) + (.status // "")
      + strenv(TAB) + ((.sections.agm // null) | to_json(0))' <<< "$json")
  for k in "${have[@]}"; do
    [[ "$k" == "$AGM_ROUTES_PREFIX$AG_HOST".* && -z "${want[$k]:-}" ]] || continue
    AG_PLAN+=("${k#"$AGM_ROUTES_PREFIX$AG_HOST".}"$'\t'remove$'\t'"$k"$'\t')
  done
  return 0
}

cmd_route_apply() {
  local rc=0 row label change key value n=0 kept=0 gone=0
  _agm_bus_ok "route apply"
  _ag_kv
  _ag_routes_plan || rc=$?
  (( rc == 0 )) || anfs_fail_next 69 "anfs bus status" "$AG_PLAN_WHY"
  local -a pub=() del=()
  for row in "${AG_PLAN[@]}"; do
    IFS=$'\t' read -r label change key value <<< "$row"
    case "$change" in
      keep) anfs_change "$label" keep done "as it is ($key)"; kept=$((kept + 1)) ;;
      remove) anfs_change "$label" remove plan "$key (the space is not installed)"; del+=("$label" "$key") ;;
      *) anfs_change "$label" "$change" plan "$key"; pub+=("$label" "$key" "$value" "$change") ;;
    esac
  done
  anfs_changes_plan "Would publish $(( ${#pub[@]} / 4 )) and remove $(( ${#del[@]} / 2 )) of agm's projections ($kept as they are)"
  local i
  for (( i = 0; i < ${#pub[@]}; i += 4 )); do
    if anfs_kv_put agm "${pub[i+1]}" "${pub[i+2]}"; then
      anfs_change "${pub[i]}" "${pub[i+3]}" done "published (${pub[i+1]})"
      n=$((n + 1))
    else
      anfs_change "${pub[i]}" "${pub[i+3]}" failed "${pub[i+1]}: $ANFS_KV_ERR"
    fi
  done
  for (( i = 0; i < ${#del[@]}; i += 2 )); do
    if anfs_kv_del agm "${del[i+1]}"; then
      anfs_change "${del[i]}" remove done "${del[i+1]}"
      gone=$((gone + 1))
    else
      anfs_change "${del[i]}" remove failed "${del[i+1]}: $ANFS_KV_ERR"
    fi
  done
  anfs_changes_end "Published $n, removed $gone of agm's projections ($kept as they are)" "agm route list"
}

# agm installation validate's rows of agm's projection (anfs-1e99h Q13: validate compares each
# projection with its file): a space's in step (ok), not on the bus or not as its file says
# (fail: anfsd dispatches it as the bus says, or not at all), a key of a space no longer installed
# (warn); skip without the bus
_ag_routes_findings() {
  local rc=0 row label change key value
  _ag_routes_plan || rc=$?
  if (( rc != 0 )); then
    anfs_finding projection routes skip "$AG_PLAN_WHY"
    return 0
  fi
  for row in "${AG_PLAN[@]}"; do
    IFS=$'\t' read -r label change key value <<< "$row"
    case "$change" in
      keep) anfs_finding "$label" projection ok "$key as its space.yml says" ;;
      create) anfs_finding "$label" projection fail "not on the bus ($key): anfsd dispatches none of its routes" fix="agm route apply" ;;
      update) anfs_finding "$label" projection fail "$key is not as its space.yml says: anfsd dispatches it as the bus says" fix="agm route apply" ;;
      remove) anfs_finding "$label" projection warn "$key: the space is not installed" fix="agm route apply" ;;
    esac
  done
}

# wsm's callback (space.installed, space.removed) and agm job merge's: the projection published
# again, quietly; a warning, never a failure, when the bus cannot take it (the next anfs bus reload
# publishes it)
cmd___routes() {
  local out rc=0
  # in a subshell of this agm (no agm on PATH needed): its rows and failures captured, said only
  # when it fails for another reason than the bus missing (69)
  out=$(export ANFS_LOG=off _ANFS_DRY_RUN=false; cmd_route_apply </dev/null 2>&1) || rc=$?
  case "$rc" in
    0) ;;
    69) ;;
    *) anfs_warn "agm: the routes not published to the bus (agm route apply: $rc): ${out##*$'\n'}" ;;
  esac
  return 0
}

cmd_route_check() {
  local -a args=("$@")
  [[ "${args[0]:-}" != -- ]] || args=("${args[@]:1}")
  _ag_anfsd
  ! anfs_json_on || args=(--json "${args[@]}")
  exec "$REPLY" match "${args[@]}"
}
