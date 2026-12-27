#!/usr/bin/env bash
# agm's headless sessions (anfs-wro23 Q14 b: what was a run): an agent session anfsd started with a
# brief for an event (its route's), headless, in a job of its own; its brief, job and outcome are
# fields of the session. They are anfsd's records, read and asked through anfsd's library
# (~/.local/lib/anfsd: anfsd_runs, anfsd_run_read ...; its operations, never its files:
# anfs-72pd1), so they work with anfsd down. The session commands take them beside the host's
# (lib/agm/sessions.sh):
#
#   session list [--headless] [--all]   a row each (HOST headless): those not ended and those that
#                              ended in the last day (--all: every one); STATUS its state (held:rate
#                              or held:queue; a landing one's step: auth-required (merge) waits on
#                              agm message, working (verify)); --json its route, job, spent (USD;
#                              ~: estimated, its whole allowance: its harness said nothing)
#   session show <id>          the record, the trigger event, the command line (the brief cut), the
#                              job, its events (ingested, refused, bytes not ingested)
#   session logs <id> [-f]     out.log as text (its harness's stream rendered by anfsd; --json as it is)
#   session remove <id>|--all  the cancel marker, then SIGTERM to its process group, SIGKILL 30 s
#                              later; anfsd says run.canceled. One waiting on an approval: the
#                              marker and SIGUSR1 (it expires)
#   session create --event <id> [--route R]
#                              a headless session for an event after all (stale, rate and loop
#                              skipped; one held for the rate leaves that hold): what the routes
#                              would do, then a request to anfsd and SIGHUP. Asks first (-y does
#                              not); --again also when the route handled it; --note T appended to
#                              the brief. Refused with ANFS_RUN set
#
# A headless session is named by its id or the id's last 8 characters (ANFS_ACTOR's part). Sourced
# by agm after its libraries (log, cli, table, detail, events) and anfsd's (or agm's stand-ins for
# it: no anfsd installed).

# How long remove waits after SIGTERM before SIGKILL (a test hook; anfsd's is the same 30 s)
: "${AGM_STOP_GRACE:=30}"

# The bus's definitions are anfs/nats's (anfs_bus_anfsd_bin: where anfsd's binary is), loaded when a
# command needs anfsd's binary; 69 when they are not here
_ag_bus() {
  declare -F anfs_bus_anfsd_bin >/dev/null && return 0
  local lib
  lib="$(anfs_lib_dir anfs.d/nats)/bus.sh"
  [[ -f "$lib" ]] || anfs_fail_next 69 "ppm install anfs/anfsd" "no ${lib/#$HOME/\~}: anfsd is not installed (or anfs/nats is broken)"
  # shellcheck source=/dev/null
  source "$lib"
}

# The anfsd binary (anfs bus's: ANFSD_BIN or the release), into REPLY; 69 when there is none
_ag_anfsd() {
  _ag_bus
  anfs_bus_anfsd_bin && return 0
  anfs_fail 69 "no anfsd${ANFSD_BIN:+ at ANFSD_BIN=$ANFSD_BIN} (ppm install anfs/anfsd)"
}

# Whether <spec> is a headless session's id: its id (a UUID) or the id's last 8 characters (a
# host's session is a friendly name, with a /, or the host's <space id>-<4>)
_agm_headless_word() { [[ "$1" =~ ^[0-9a-f]{8}$ || "$1" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; }

# A headless session's id from its id or its last 8 characters, into REPLY; 1 (said) when none or
# several
_ag_run() {
  local q="$1" rc=0
  _agm_headless_word "$q" || anfs_fail 64 "'$q' is not a headless session's id (its last 8 characters do)"
  anfsd_run_find "$q" || rc=$?
  case "$rc" in
    0) ;;
    1) anfs_die_next "agm session ls --headless --all" "no headless session $q" ;;
    *) anfs_fail 2 "$q names $REPLY headless sessions: give more of the id" ;;
  esac
}

# Every record as tab-separated fields, oldest first (anfsd_runs: an empty one is -, as read
# splits on tabs and would merge two)
_ag_records() { anfsd_runs; }

_ag_v() { [[ "$1" == - ]] && REPLY="" || REPLY="$1"; }

# An ISO time (UTC) to epoch seconds, into REPLY
_ag_epoch() {
  local t="${1%%.*}"
  t="${t%Z}"
  if [[ "$(uname)" == Darwin ]]; then REPLY=$(TZ=UTC date -j -f '%Y-%m-%dT%H:%M:%S' "$t" +%s 2>/dev/null) || REPLY=0
  else REPLY=$(date -u -d "$t" +%s 2>/dev/null) || REPLY=0
  fi
}

_ag_age() {
  local s="$1"
  if (( s < 60 )); then REPLY="${s}s"
  elif (( s < 3600 )); then REPLY="$(( s / 60 ))m"
  elif (( s < 86400 )); then REPLY="$(( s / 3600 ))h"
  else REPLY="$(( s / 86400 ))d"
  fi
}

_ag_ended() { case "$1" in completed|failed|canceled|rejected) return 0 ;; esac; return 1; }

# A run's cost (_ag_records': -, 0.093 or ~0.25) for a person, into REPLY: USD to the cent, under a
# cent as <0.01; ~ kept
_ag_spent() {
  local c="$1" est=""
  [[ "$c" != - ]] || { REPLY=-; return 0; }
  [[ "$c" != "~"* ]] || { est="~"; c="${c#\~}"; }
  REPLY=$(awk -v c="$c" 'BEGIN { if (c < 0.005) print "<0.01"; else printf "%.2f\n", c }')
  REPLY="$est$REPLY"
}

# The headless sessions as session list's rows (anfs_row: SESSION SPACE HARNESS HOST COORDINATOR
# STATUS AGE, then name org since model route job spent spent_usd state reason). <all>: every one,
# else those not ended and those ended in the last day
_agm_headless_rows() {
  local all="${1:-false}" id state reason rule space h job sub ended held ev subj sid step cost now st spent usd
  # anfsd_runs is read in a subshell: an anfs/anfsd older than its library fails here
  [[ "$_AGM_ANFSD" != stale ]] || _agm_anfsd_stale
  now=$EPOCHSECONDS
  while IFS=$'\t' read -r id state reason rule space h job sub ended held ev subj sid step cost; do
    [[ -n "$id" ]] || continue
    _ag_v "$reason"; reason="$REPLY"
    _ag_v "$step"; step="$REPLY"
    _ag_v "$job"; job="$REPLY"
    _ag_v "$ended"; ended="$REPLY"
    _ag_v "$held"; held="$REPLY"
    if ! $all && _ag_ended "$state"; then
      _ag_epoch "${ended:-$sub}"
      (( now - REPLY < 86400 )) || continue
    fi
    _ag_spent "$cost"; spent="$REPLY"
    usd="${cost#\~}"; [[ "$usd" != - ]] || usd=""
    _ag_epoch "$sub"; _ag_age $(( now - REPLY ))
    st="$state${reason:+ ($reason)}"
    [[ "$state" != submitted || -z "$held" ]] || st="held:$held"
    # landing (04): what anfsd does for it after its harness ended, or the step it waits on
    [[ -z "$step" ]] || st="$state ($step)"
    anfs_row "${id: -8}" "$space" "$h" headless no "$st" "$REPLY" "$id" "${space%%/*}" "$sub" "" "$rule" "$job" "$spent" "$usd" "$state" "$reason"
  done < <(_ag_records)
}

_agm_headless_show() {
  local run rec id state reason detail rule space sid addr h model etype subj actor ev job repos cwd sub st en ex pid pgid att ret
  _ag_run "$1"; run="$REPLY"
  # the record, once: each field below is read from it
  rec=$(anfsd_run_read "$run" record)
  IFS=$'\t' read -r id state reason detail rule space sid h model etype subj actor ev job repos cwd sub st en ex pid pgid att ret < <(
    yq -p json -o tsv '[.id, .state, .reason, .detail, .route, .space, .space_id, .harness, .model,
      .event_type, .subject, .actor, .event, .job, ((.repos // []) | join(" ")), .cwd, .submitted, .started, .ended,
      .exit, .pid, .pgid, .attempt, .retries] | map(. // "" | tostring | sub("^$"; "-"))' <<< "$rec")
  _v() { [[ "$1" == - ]] && REPLY="" || REPLY="$1"; }
  anfs_field session "${id: -8}"
  anfs_field name "$id"
  anfs_field space "$space"
  anfs_field host headless
  anfs_field coordinator no
  _v "$reason"; local note="$REPLY"
  _v "$detail"; note+="${REPLY:+${note:+: }$REPLY}"
  anfs_field status "$state" "$note"
  anfs_field route "$rule" "in $space, $sid"
  anfs_field space_id "$sid"
  anfs_field harness "$h"
  _v "$model"; anfs_field model "$REPLY"
  anfs_field event "$etype $subj by $actor" "$ev"
  if [[ "$job" == - ]]; then anfs_field --text "none (the space's directory, read-only)" job ""
  else anfs_field job "$job"
  fi
  _v "$cwd"; anfs_field cwd "$REPLY"
  _v "$sub"; anfs_field submitted "$REPLY"
  _v "$st"; anfs_field started "$REPLY"
  _v "$ex"; local exn="${REPLY:+exit $REPLY}"
  _v "$en"; anfs_field ended "$REPLY" "$exn"
  # what it cost (its harness's figure; estimated: its whole allowance, the harness said nothing)
  local cost est
  IFS=$'\t' read -r cost est < <(yq -p json -o tsv '[(.cost_usd // 0), (.cost_estimated // false)]' <<< "$rec")
  if awk -v c="$cost" 'BEGIN { exit !(c > 0) }'; then
    anfs_field spent "$cost USD" "$( [[ "$est" != true ]] || echo "estimated: its whole allowance")"
  fi
  _v "$pid"; anfs_field pid "$REPLY" "${REPLY:+group $pgid}"
  _v "$att"; anfs_field attempt "${REPLY:+$REPLY of $(( ret + 1 ))}"
  local held hs rd
  IFS=$'\t' read -r held hs rd < <(yq -p json -o tsv '[.held, .held_since, .redispatch_by] | map(. // "" | sub("^$"; "-"))' <<< "$rec")
  [[ "$held" == - || "$state" != submitted ]] || anfs_field held "$held" "since $hs"
  [[ "$rd" == - ]] || anfs_field redispatch "by $rd"
  # landing (04): its route's land: steps, what anfsd does now, its approvals (agm message show)
  local land step a
  land=$(yq -p json -oy -r '(.land // []) | join(", ")' <<< "$rec") step=$(yq -p json -oy -r '.step // ""' <<< "$rec")
  if [[ -n "$land" ]]; then
    anfs_field land "$land" "verify: $(yq -p json -oy -r '(.verify // []) | join(" ")' <<< "$rec")${step:+; now: $step}"
  fi
  anfsd_run_pending "$run"
  anfs_field events "$(yq -p json -oy -r '.events_ingested // 0' <<< "$rec") ingested, $(yq -p json -oy -r '.events_refused // 0' <<< "$rec") refused$( (( REPLY == 0 )) || printf ', %s bytes not ingested' "$REPLY")"
  anfsd_run_where "$run"; anfs_field files "$REPLY"
  [[ "$job" == - ]] || anfs_items repos $repos
  if [[ -n "$land" ]]; then
    while IFS= read -r a; do
      [[ -z "$a" ]] || anfs_entry approvals "$a" "agm message show ${a: -8}"
    done < <(yq -p json -oy -r '(.approvals // [])[]' <<< "$rec")
    local -a landed=()
    mapfile -t landed < <(yq -p json -oy -r '(.landed // [])[]' <<< "$rec")
    anfs_items landed ${landed[@]+"${landed[@]}"}
  fi
  anfs_block summary "$(yq -p json -oy -r '.summary // ""' <<< "$rec")"
  anfs_block command "$(yq -p json -oy -r '(.argv // [])[] | sub("\n"; " ")' <<< "$rec" |
    awk '{ if (length($0) > 120) print substr($0, 1, 117) "..."; else print $0 }')"
  anfs_block event_record "$(anfsd_run_read "$run" event 2>/dev/null || echo -)"
  anfs_detail
}

_agm_headless_logs() {
  local run rec h follow="${CLI_OPT[follow]:-false}"
  _ag_run "$1"; run="$REPLY"
  rec=$(anfsd_run_read "$run" record)
  # its output stream: none yet while the run has not started
  anfsd_run_has "$run" log || { anfs_info "no output yet ($(yq -p json -oy -r '.state' <<< "$rec"))"; return 0; }
  h=$(yq -p json -oy -r '.harness' <<< "$rec")
  _ag_bus
  if anfs_json_on || ! anfs_bus_anfsd_bin; then
    if $follow; then anfsd_run_read "$run" log --follow; return; fi
    anfsd_run_read "$run" log; return
  fi
  if $follow; then anfsd_run_read "$run" log --follow | "$REPLY" render "$h"; return 0; fi
  anfsd_run_read "$run" log | "$REPLY" render "$h"
}

# A run's group is still there (some process in it)
_ag_group_alive() { kill -0 -- "-$1" 2>/dev/null; }

# Stop one headless session (its id): the marker, SIGTERM to the group, SIGKILL after the grace
_ag_stop_one() {
  local run="$1" rec by state pid pgid pss now i unit
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  rec=$(anfsd_run_read "$run" record)
  IFS=$'\t' read -r state pid pgid pss < <(yq -p json -o tsv -r '[.state, (.pid // 0), (.pgid // 0), (.ps_start // "")]' <<< "$rec")
  if _ag_ended "$state"; then
    _ag_say "$run" "already $state"
    return 0
  fi
  anfsd_run_cancel "$run" "$by"
  # landing (04): its harness ended; its approval expires (canceled) when anfsd next looks
  if [[ "$state" == auth-required || -n "$(yq -p json -oy -r '.step // ""' <<< "$rec")" ]]; then
    anfsd_wake || true
    _ag_say "$run" "canceled: its approval expires (agm message ls); a step being performed finishes first"
    return 0
  fi
  if [[ "$state" != working ]] || (( pgid <= 0 )); then
    _ag_say "$run" "canceled before it starts"
    return 0
  fi
  # a run that is a transient systemd unit (ANFSD_RUN_UNITS=systemd): every process of the unit
  unit=$(yq -p json -oy -r '.unit // ""' <<< "$rec")
  if [[ -n "$unit" ]]; then
    systemctl --user kill --kill-whom=all --signal=SIGTERM "$unit" 2>/dev/null || true
    for (( i = 0; i < AGM_STOP_GRACE * 5; i++ )); do
      systemctl --user is-active --quiet "$unit" 2>/dev/null || { _ag_say "$run" stopped; return 0; }
      sleep 0.2
    done
    systemctl --user kill --kill-whom=all --signal=SIGKILL "$unit" 2>/dev/null || true
    _ag_say "$run" "killed (SIGKILL after ${AGM_STOP_GRACE}s)"
    return 0
  fi
  # the recorded process, not one that took its pid since
  now=$(ps -o lstart= -p "$pid" 2>/dev/null | tr -s ' ' | sed 's/^ //;s/ $//') || now=""
  if [[ -n "$pss" && -n "$now" && "$now" != "$pss" ]]; then
    _ag_say "$run" "its process is gone (pid $pid is another one now)"
    return 0
  fi
  _ag_group_alive "$pgid" || { _ag_say "$run" "its process is gone"; return 0; }
  kill -TERM -- "-$pgid" 2>/dev/null || true
  for (( i = 0; i < AGM_STOP_GRACE * 5; i++ )); do
    _ag_group_alive "$pgid" || { _ag_say "$run" stopped; return 0; }
    sleep 0.2
  done
  kill -KILL -- "-$pgid" 2>/dev/null || true
  _ag_say "$run" "killed (SIGKILL after ${AGM_STOP_GRACE}s)"
}

_ag_say() { anfs_change "${1: -8}" remove done "$2"; }

# What session remove does to headless sessions <id>... (their rows: plan, then done), --all every
# one not ended
_agm_headless_remove() {
  local id state rest run rec st step pg
  # anfsd_runs is read in a subshell: an anfs/anfsd older than its library fails here
  [[ "$_AGM_ANFSD" != stale ]] || _agm_anfsd_stale
  local -a runs=()
  if (( $# == 0 )); then
    while IFS=$'\t' read -r id state rest; do
      [[ -n "$id" ]] && ! _ag_ended "$state" && runs+=("$id")
    done < <(_ag_records)
    (( ${#runs[@]} )) || { anfs_changes_end "No headless session to stop"; return; }
  else
    for id in "$@"; do _ag_run "$id"; runs+=("$REPLY"); done
  fi
  for run in "${runs[@]}"; do
    rec=$(anfsd_run_read "$run" record)
    IFS=$'\t' read -r st step pg < <(yq -p json -o tsv -r '[.state, (.step // "-"), (.pgid // 0)]' <<< "$rec")
    if _ag_ended "$st"; then anfs_change "${run: -8}" keep plan "already $st"
    elif [[ "$st" == auth-required || "$step" != - ]]; then anfs_change "${run: -8}" remove plan "the cancel marker: its approval expires (agm message ls)"
    elif [[ "$st" != working ]] || (( pg <= 0 )); then anfs_change "${run: -8}" remove plan "the cancel marker: canceled before it starts"
    else anfs_change "${run: -8}" remove plan "the cancel marker, TERM to its group $pg, KILL after ${AGM_STOP_GRACE}s (its job stays)"
    fi
  done
  anfs_changes_plan "Would stop ${#runs[@]} headless session$( (( ${#runs[@]} == 1 )) || echo s)" \
    "remove stops ${#runs[@]} headless session$( (( ${#runs[@]} == 1 )) || echo s) (their jobs stay)" "Stop them?"
  for run in "${runs[@]}"; do
    _ag_stop_one "$run"
    # its notes in the jobs it worked in (presence.sh: <harness>:<last 8>), ended or not
    _agm_presence_lib && _agm_presence_end "$(yq -p json -oy -r '.harness // "agent"' <<< "$(anfsd_run_read "$run" record)"):${run: -8}"
  done
  anfs_changes_end "Stopped ${#runs[@]} headless session$( (( ${#runs[@]} == 1 )) || echo s)"
}

# The event's line in the log, by its id, into REPLY: its UUIDv7 milliseconds give the month, then
# grep -F in each scope's file of that month (and the next, for a clock at a month's edge)
_ag_event_line() {
  local id="$1" ms m1 m2 f l
  [[ "$id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$ ]] || anfs_fail 64 "'$id' is not an event id (a UUIDv7: anfs event ls --json)"
  ms=$(( 16#${id:0:8}${id:9:4} ))
  TZ=UTC printf -v m1 '%(%Y-%m)T' $(( ms / 1000 ))
  TZ=UTC printf -v m2 '%(%Y-%m)T' $(( ms / 1000 + 86400 ))
  for f in "$ANFS_EVENT_HOME"/*/"$m1".jsonl "$ANFS_EVENT_HOME"/*/"$m2".jsonl; do
    [[ -f "$f" ]] || continue
    l=$(grep -F -m 1 -- "\"id\":\"$id\"" "$f") || continue
    REPLY="$l"
    return 0
  done
  anfs_die "no event $id in the log (anfs event ls --json)"
}

_agm_headless_create() {
  local id="$1" rule="${2:-}" again="${CLI_OPT[again]:-false}" note="${CLI_OPT[note]:-}" line by req
  # a headless session never asks for one (04: answers and a session for an event are the person's)
  [[ -z "${ANFS_RUN:-}" ]] || anfs_fail 1 "refused: ANFS_RUN is set (headless session $ANFS_RUN): it cannot ask for another"
  [[ "$rule" =~ ^[a-z0-9][a-z0-9-]*$ || -z "$rule" ]] || anfs_fail 64 "'$rule' is not a route's name"
  _ag_event_line "$id"; line="$REPLY"
  _ag_anfsd
  # what the routes would do with it (the guards as for a new event: this skips stale, rate and
  # loop)
  if ! anfs_json_on; then
    printf '%s\n' "$line" | "$REPLY" match --event - || true
    echo
  fi
  if ${CLI_OPT[dry-run]:-false}; then
    anfs_change "event ${id: -8}" create plan "a headless session of ${rule:-each route that matches} (stale, rate and loop skipped)"
    anfs_changes_end "Would ask anfsd for a headless session"
    return
  fi
  anfs_confirm "session create asks anfsd for a headless session of ${rule:-each route that matches} for event ${id: -8} (stale, rate and loop skipped)" \
    "Ask anfsd for a headless session for this event?"
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  anfsd_redispatch_request "$line" "$rule" "$by" "$again" "$note"; req="$REPLY"
  if anfsd_reload; then
    if anfs_json_on; then anfs_result event "$id" request "$req" status sent
    else anfs_info "asked anfsd (pid $REPLY): its log says what it did (anfs bus logs anfsd; agm session ls --headless)"
    fi
  else
    if anfs_json_on; then anfs_result event "$id" request "$req" status waiting
    else anfs_info "anfsd is not running: the request waits for anfsd's start ($(anfs_display "$req"))"
    fi
  fi
}
