#!/usr/bin/env bash
# agm dispatch: anfsd's dispatch, which agm pauses, resumes, shows and asks (anfs-gptfs (B)). The
# routes are space.yml's anfsd.routes (anfs-gptfs (A): a route says which events wake the
# coordinator, or run a handler), read through `anfsd routes --json` (one parser: anfsd's).
#
#   dispatch pause [--reason TEXT]   no headless session starts until resume (the bus's
#                              dispatch.pause in agm's bucket; anfsd's breaker writes anfsd's, after
#                              ANFSD_BREAKER failing in a row: anfs-1e99h)
#   dispatch resume            a newer dispatch.pause, not paused: what waits starts
#   dispatch show              paused or not, and why, as anfsd reads the bus (fail closed)
#   dispatch route list        ROUTE STATUS SPACE ON HARNESS TOOLS, through anfsd routes --json
#   dispatch -n [event options] what the routes would do with an event, starting nothing (anfsd
#                              match); without -n refused: a headless session for an event of the
#                              log is agm session create --event <id>
#
# Sourced by agm after lib/agm/headless.sh (_ag_anfsd, _ag_v).

cli_group dispatch "anfsd's dispatch: its pause, its routes, what it would do with an event" --default dispatch
cli_cmd "dispatch pause" "Start no headless session until resume

Pause dispatch: anfsd starts no headless session until agm dispatch resume;
what is queued waits, nothing is dropped, working sessions go on (agm session
rm for them). The pause is on the bus (dispatch.pause in agm's bucket), so it
holds with anfsd down; anfsd's breaker pauses too, after ANFSD_BREAKER failing
in a row. Without the bus nothing is written (anfsd starts none while it cannot
read it)" \
  --opt "--reason TEXT: Why (said by anfs bus status and anfsd's log)" \
  --opt "-n --dry-run: Print the plan: the pause it would write; change nothing" --changes \
  --example "agm dispatch pause --reason 'the release'"
cli_cmd "dispatch resume" "Start headless sessions again after a pause (or the breaker)" \
  --opt "-n --dry-run: Print the plan: the resume it would write; change nothing" --changes
cli_cmd "dispatch show" "Whether dispatch is paused, and why, as anfsd reads the bus" --detail "status paused?:- since by reason from"
cli_group "dispatch route" "The routes of the installed spaces: which events wake a coordinator or run a handler"
cli_cmd "dispatch route list" "The routes of the installed spaces (space.yml's anfsd.routes)

The routes of the installed spaces: ROUTE STATUS SPACE ON HARNESS TOOLS (ok,
invalid, disabled, unavailable: valid, but this machine lacks its harness or
agm, or its harness cannot be held to a tool set; off: the space's dispatcher
is none; the reason, overflow and hold in --json). TOOLS is what a headless
session may use: the route's or the coordinator's tools:, or the read-only
default" \
  --table "ROUTE:route STATUS:status SPACE:space ON:on HARNESS:harness TOOLS:tools :reason :job :space_id :tools_from"
cli_cmd "dispatch dispatch" "What each route would do with an event (-n), writing nothing

What each route would do with an event, starting and writing nothing: an
event line (--event FILE, - for stdin) or one built from --type, --subject,
--data K=V (again for more) and --space; the space.yml files to read instead
of the installed spaces' may follow. Typed agm dispatch -n. It takes -n only:
anfsd dispatches an event as it arrives, and a headless session for an event of
the log is agm session create --event <id>" \
  --passthrough --arg "[args...]" --result records \
  --example "agm dispatch -n --type report.created --space anfs"

cmd_dispatch_route_list() {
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

# The pause as the bus says it, into AG_PAUSE: paused, running, none (no pause key: anfsd holds
# dispatch until agm dispatch resume), bad (a key that cannot be read: anfsd holds it) or unknown (the bus
# could not be asked: AG_PAUSE_WHY); and of the newest key AG_PAUSE_{SINCE,BY,REASON,FROM} (its
# bucket) and AG_PAUSE_T (its since, epoch seconds; -1 with none)
_ag_pause_read() {
  local b rc p since by reason
  AG_PAUSE=none AG_PAUSE_WHY="" AG_PAUSE_SINCE="" AG_PAUSE_BY="" AG_PAUSE_REASON="" AG_PAUSE_FROM="" AG_PAUSE_T=-1
  _ag_kv
  for b in $AGM_PAUSE_BUCKETS; do
    rc=0
    anfs_kv_get agm "$b" "$AGM_PAUSE_KEY" || rc=$?
    case "$rc" in
      0) ;;
      1) continue ;;
      *) AG_PAUSE=unknown AG_PAUSE_WHY="$ANFS_KV_ERR"; return 0 ;;
    esac
    IFS=$'\t' read -r p since by reason < <(yq -p json -o tsv '[.paused, .since, .by, (.reason // "")]' <<< "$REPLY" 2>/dev/null) || p=""
    if [[ "$p" != true && "$p" != false || ! "$since" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ || -z "$by" ]]; then
      AG_PAUSE=bad AG_PAUSE_WHY="$b's $AGM_PAUSE_KEY cannot be read" AG_PAUSE_FROM="$b"
      return 0
    fi
    _am_epoch "$since"
    if (( REPLY > AG_PAUSE_T )) || { (( REPLY == AG_PAUSE_T )) && [[ "$p" == true ]]; }; then
      AG_PAUSE_T="$REPLY" AG_PAUSE_SINCE="$since" AG_PAUSE_BY="$by" AG_PAUSE_REASON="$reason" AG_PAUSE_FROM="$b"
      if [[ "$p" == true ]]; then AG_PAUSE=paused; else AG_PAUSE=running; fi
    fi
  done
}

# The pause's line: since <time> by <who>: <why> (anfsd's log and dispatch.json say it so)
_ag_pause_line() { REPLY="since $AG_PAUSE_SINCE by $AG_PAUSE_BY: ${AG_PAUSE_REASON:-paused}"; }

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
  AG_PAUSE_SINCE="$t" AG_PAUSE_BY="$by" AG_PAUSE_REASON="$reason" AG_PAUSE_FROM=agm
}

cmd_dispatch_pause() {
  local reason="${CLI_OPT[reason]:-paused by hand}" by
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
    anfs_fail_next 69 "anfs bus status" "the bus cannot be asked ($AG_PAUSE_WHY): nothing written (anfsd starts no headless session while it cannot read the bus)"
  anfs_change dispatch.pause update plan "paused, by $by: $reason (agm's bucket)"
  anfs_changes_plan "Would pause dispatch"
  _ag_pause_write true "$by" "$reason"
  anfs_change dispatch.pause update done "paused: no headless session starts until agm dispatch resume (working ones go on: agm session rm)"
  anfs_changes_end "Paused dispatch" "agm dispatch resume"
}

cmd_dispatch_resume() {
  local by
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  _ag_pause_read
  if [[ "$AG_PAUSE" == running ]]; then
    anfs_change dispatch.pause keep - "not paused"
    anfs_changes_end "Dispatch is not paused"
    return
  fi
  [[ "$AG_PAUSE" != unknown ]] ||
    anfs_fail_next 69 "anfs bus status" "the bus cannot be asked ($AG_PAUSE_WHY): nothing written"
  anfs_change dispatch.pause update plan "resumed, by $by (agm's bucket, newer than every pause)"
  anfs_changes_plan "Would resume dispatch"
  # newer than every pause key, so it holds (anfsd's watch wakes its scheduler: what waits starts,
  # the breaker's count reset); a key of anfsd's that cannot be read still holds dispatch
  _ag_pause_write false "$by" ""
  if [[ "$AG_PAUSE" == bad && "$AG_PAUSE_FROM" != agm ]]; then
    anfs_warn "resumed in agm's bucket; $AG_PAUSE_WHY, so anfsd still starts no headless session (anfs bus nats -- kv get $AG_PAUSE_FROM $AGM_PAUSE_KEY)"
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
      anfs_field reason "$AG_PAUSE_REASON" ;;
    none)
      anfs_field status paused
      anfs_field paused true
      anfs_field reason "no $AGM_PAUSE_KEY on the bus: anfsd starts no headless session until agm dispatch resume" ;;
    *)
      anfs_field status paused
      anfs_field paused true
      anfs_field reason "$AG_PAUSE_WHY: anfsd starts no headless session while it cannot read it (anfs bus status)" ;;
  esac
  [[ -z "$AG_PAUSE_FROM" || "$AG_PAUSE" != paused ]] || anfs_field from "$AG_PAUSE_FROM"
  anfs_detail
}

cmd_dispatch_dispatch() {
  local a dry=false
  local -a args=()
  [[ "${1:-}" != -- ]] || shift
  for a in "$@"; do
    case "$a" in -n|--dry-run) dry=true ;; *) args+=("$a") ;; esac
  done
  $dry || anfs_fail_next 64 "agm session create --event <id>" "agm dispatch takes -n (what the routes would do): anfsd dispatches an event as it arrives; a headless session for an event of the log"
  _ag_anfsd
  ! anfs_json_on || args=(--json ${args[@]+"${args[@]}"})
  exec "$REPLY" match ${args[@]+"${args[@]}"}
}
