#!/usr/bin/env bash
# agm's run commands: the runs anfsd's dispatch started and the rules that start them, read and
# asked through anfsd's library (~/.local/lib/anfsd: anfsd_runs, anfsd_run_read, anfsd_pause ...;
# its operations, never its files: anfs-72pd1), so they work with anfsd down; the rules come from
# `anfsd rules --json` (one parser: anfsd's). They were `anfs agent` (anfs/anfsd's anfs-agent)
# until agm (anfs-1msga).
#
#   run list [--all]           RUN STATUS RULE ROLE SPACE HARNESS JOB SPENT AGE: the runs not
#                              ended, and those that ended in the last day (--all: every one);
#                              SPENT is the run's cost_usd in USD (~: estimated, its whole
#                              allowance: its harness said nothing; -: none recorded); a held run's
#                              STATUS is held:rate or held:queue; a landing one's (04) the step:
#                              auth-required (merge) waits on agm message, working (verify)
#   unhandled                  EVENT SUBJECT RULE REASON AGE: the events a rule rejected for its
#                              queue or rate and never ran (what redispatch takes)
#   run show <run>             the record, the trigger event, the command line (the prompt cut),
#                              the job, its events (ingested, refused, bytes not ingested)
#   redispatch <event> [rule]  a run for an event after all (stale, rate and loop skipped; a run
#                              held for the rate leaves that hold): what would happen, then a
#                              request to anfsd and SIGHUP. Asks first (-y does not); --again also
#                              when the rule handled it; --note T appended to the run's prompt.
#                              Refused with ANFS_RUN set
#   run logs <run> [-f]        out.log as text (its harness's stream rendered by anfsd; --json as it is)
#   run stop <run>|--all [-y]  the cancel marker, then SIGTERM to the run's process group,
#                              SIGKILL 30 s later; anfsd says run.canceled. Asks first. A run
#                              waiting on an approval: the marker and SIGUSR1 (it expires)
#   rules                      RULE STATUS SPACE ON AS HARNESS TOOLS, through anfsd rules --json
#   match [event options]      what the rules would do with an event, starting nothing (anfsd match)
#   pause [--reason TEXT]      no run starts until resume, and no long-running agent runs
#                              (anfsd's pause flag, anfsd_pause; its breaker sets it too, after
#                              ANFSD_BREAKER runs failing in a row)
#   resume                     the flag removed, SIGHUP: what waits starts
#   paused                     paused or not, and why
#
# A run is named by its id or the id's last 8 characters (ANFS_ACTOR's part). Sourced by agm after
# its libraries (log, cli, table, detail, events) and anfsd's (or agm's stand-ins for it: no anfsd
# installed).

# How long stop waits after SIGTERM before SIGKILL (a test hook; anfsd's is the same 30 s)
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

cli_group run "The runs anfsd's dispatch started"
cli_cmd "run list" "The runs: RUN STATUS RULE ROLE SPACE HARNESS JOB SPENT AGE

The runs: RUN STATUS RULE ROLE SPACE HARNESS JOB SPENT AGE. Without --all, the
runs not ended and those that ended in the last day; a held run is held:rate or
held:queue (agm unhandled: the events no run took). SPENT is what the
run cost in USD (~: estimated, its whole allowance; -: nothing recorded)" --alias ls \
  --opt "-a --all: Every run" \
  --table "RUN:run STATUS:status RULE:rule ROLE:role SPACE:space HARNESS:harness JOB:job SPENT:spent AGE:age :id :state :reason :spent_usd" --grant read
cli_cmd unhandled "Events a rule rejected for its queue or rate, never run

The events a rule rejected for its queue or its rate and never ran: EVENT
SUBJECT RULE (space/rule) REASON AGE (agm redispatch takes them)" \
  --table "EVENT:event SUBJECT:subject RULE:rule REASON:reason AGE:age :space" --grant read
# show's text through lib/anfs/detail.sh; its --json is the run's records as written
cli_cmd "run show" "A run: its record, the event that started it, its command line, its job" --arg "run" \
  --detail-json records --detail "run:Name status rule as event job repos[] cwd submitted started ended spent pid \
attempt held redispatch land landed[] events files approvals[] summary command event_record:Event_record" --grant read
cli_cmd "run logs" "A run's output, or a long-running agent's session (<space>/<role>)" \
  --opt "-f --follow: Keep printing" --arg "run" --example "agm run logs anfs/coordinator -f" --grant read --result records --grant-write-if follow
cli_cmd "run stop" "Stop a run

Stop a run: the cancel marker, SIGTERM to its process group (a run that is a
systemd unit: to every process of the unit), SIGKILL 30 s later; anfsd says
run.canceled. A run that has not started is canceled before it starts" \
  --opt "-a --all: Every run not ended" --opt "-y --yes: Do not ask" --arg "[run]"
cli_cmd rules "The dispatch rules of the installed spaces

The dispatch rules of the installed spaces: RULE STATUS SPACE ON AS HARNESS TOOLS
(ok, invalid, disabled, unavailable: valid, but this machine lacks its harness or
anfs work, or its harness cannot be held to a tool set; off: the space's
dispatcher is none; the reason, overflow and hold in --json). TOOLS is what a run
may use: the rule's or its role's tools:, or the read-only default" \
  --table "RULE:rule STATUS:status SPACE:space ON:on AS:as HARNESS:harness TOOLS:tools :reason :job :space_id :tools_from" --grant read
cli_cmd redispatch "A run for an event after all, found by its id in the log

A run for an event after all: the event found by its id in the log,
what the rules would do shown, then a request left for anfsd and SIGHUP. The run
skips stale, rate and loop (it may still wait for its role's queue). Refused by
anfsd: a disabled rule, a space whose dispatcher is none, an event the rule handled
(unless --again) or has a run of not ended. With anfsd down the request waits for
its start" \
  --opt "--again: Also when the rule already handled the event (a failed run's second try)" \
  --opt "--note TEXT: Appended to the run's prompt" \
  --opt "-y --yes: Do not ask" --arg "event" --arg "[rule]"
cli_cmd pause "Start no run and run no long-running agent until resume

Pause dispatch: anfsd starts no run until agm resume; what is queued
waits, nothing is dropped, working runs go on (agm run stop for them). The
long-running agents stop, and start again on resume. The flag is
anfsd's (anfs bus status says it); anfsd's breaker sets it too, after
ANFSD_BREAKER runs failing in a row" \
  --opt "--reason TEXT: Why (said by anfs bus status and anfsd's log)"
cli_cmd resume "Start runs again after a pause (or the breaker)"
cli_cmd paused "Whether dispatch is paused, and why" --detail "status paused?:- since by reason" --grant read
cli_cmd match "What each rule would do with an event, writing nothing

What each rule would do with an event, starting and writing nothing: an event
line (--event FILE, - for stdin) or one built from --type, --subject, --data K=V
(again for more) and --space; the space.yml files to read instead of the installed
spaces' may follow" \
  --passthrough --arg "[args...]" --grant read --result records

complete_run() {
  local id
  while IFS=$'\t' read -r id _; do
    [[ -z "$id" ]] || printf '%s\n' "${id: -8}"
  done < <(anfsd_runs 2>/dev/null)
}

# The anfsd binary (anfs bus's: ANFSD_BIN or the release), into REPLY; 69 when there is none
_ag_anfsd() {
  _ag_bus
  anfs_bus_anfsd_bin && return 0
  anfs_fail 69 "no anfsd${ANFSD_BIN:+ at ANFSD_BIN=$ANFSD_BIN} (ppm install anfs/anfsd)"
}

# A run's id from its id or its last 8 characters, into REPLY; 1 (said) when none or several
_ag_run() {
  local q="$1" rc=0
  [[ "$q" =~ ^[0-9a-f-]{8,36}$ ]] || anfs_fail 64 "'$q' is not a run id (its last 8 characters do)"
  anfsd_run_find "$q" || rc=$?
  case "$rc" in
    0) ;;
    1) anfs_die "no run $q (agm run ls --all)" ;;
    *) anfs_fail 2 "$q names $REPLY runs: give more of the id" ;;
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

cmd_run_list() {
  local all="${CLI_OPT[all]:-false}" id state reason rule role space h job sub ended held ev subj sid step cost now st spent usd
  # anfsd_runs is read in a subshell: an anfs/anfsd older than its library fails here
  [[ "$_AGM_ANFSD" != stale ]] || _agm_anfsd_stale
  now=$EPOCHSECONDS
  {
    while IFS=$'\t' read -r id state reason rule role space h job sub ended held ev subj sid step cost; do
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
      anfs_row "${id: -8}" "$st" "$rule" "$role" "$space" "$h" "$job" "$spent" "$REPLY" "$id" "$state" "$reason" "$usd"
    done < <(_ag_records)
  } | anfs_table
}

# unhandled: per rule and event, the records are only rejections for queue or rate (02d)
cmd_unhandled() {
  local id state reason rule role space h job sub ended held ev subj sid step cost k now
  # anfsd_runs is read in a subshell: an anfs/anfsd older than its library fails here
  [[ "$_AGM_ANFSD" != stale ]] || _agm_anfsd_stale
  local -A handled=() why=() subject=() rulename=() spaceof=() first=() order=()
  local -a keys=()
  now=$EPOCHSECONDS
  while IFS=$'\t' read -r id state reason rule role space h job sub ended held ev subj sid step cost; do
    [[ -n "$id" && "$ev" != - ]] || continue
    k="$sid/$rule|$ev"
    if [[ -z "${order[$k]:-}" ]]; then order[$k]=1; keys+=("$k"); first[$k]="$sub"; fi
    if [[ "$state" == rejected && ( "$reason" == queue || "$reason" == rate ) ]]; then
      why[$k]="$reason"
    else
      handled[$k]=1
    fi
    _ag_v "$subj"; subject[$k]="$REPLY"
    rulename[$k]="$rule" spaceof[$k]="$space"
  done < <(_ag_records)
  {
    for k in ${keys[@]+"${keys[@]}"}; do
      [[ -z "${handled[$k]:-}" && -n "${why[$k]:-}" ]] || continue
      _ag_epoch "${first[$k]}"; _ag_age $(( now - REPLY ))
      anfs_row "${k#*|}" "${subject[$k]}" "${spaceof[$k]}/${rulename[$k]}" "${why[$k]}" "$REPLY" "${spaceof[$k]}"
    done
  } | anfs_table
}

cmd_run_show() {
  local run rec id state reason detail rule space sid addr h model etype subj actor ev job repos cwd sub st en ex pid pgid att ret
  _ag_run "$1"; run="$REPLY"
  if anfs_json_on; then
    printf '{"run":%s,"event":%s}\n' "$(anfsd_run_read "$run" record)" "$(anfsd_run_read "$run" event 2>/dev/null || echo null)"
    return 0
  fi
  # the record, once: each field below is read from it
  rec=$(anfsd_run_read "$run" record)
  IFS=$'\t' read -r id state reason detail rule space sid addr h model etype subj actor ev job repos cwd sub st en ex pid pgid att ret < <(
    yq -p json -o tsv '[.id, .state, .reason, .detail, .rule, .space, .space_id, .address, .harness, .model,
      .event_type, .subject, .actor, .event, .job, ((.repos // []) | join(" ")), .cwd, .submitted, .started, .ended,
      .exit, .pid, .pgid, .attempt, .retries] | map(. // "" | tostring | sub("^$"; "-"))' <<< "$rec")
  _v() { [[ "$1" == - ]] && REPLY="" || REPLY="$1"; }
  anfs_field run "$id"
  _v "$reason"; local note="$REPLY"
  _v "$detail"; note+="${REPLY:+${note:+: }$REPLY}"
  anfs_field status "$state" "$note"
  anfs_field rule "$rule" "in $space, $sid"
  _v "$model"; anfs_field as "$addr" "$h${REPLY:+, $REPLY}"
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
  # landing (04): its rule's land: steps, what anfsd does now, its approvals (agm message show)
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

cmd_run_logs() {
  local run rec h follow="${CLI_OPT[follow]:-false}"
  # a long-running agent (<space>/<role>): its session's, or its headless log (agm's)
  if [[ "$1" == */* ]]; then _agm_agent_logs "$1" "$follow"; return; fi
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

# Stop one run (its id): the marker, SIGTERM to the group, SIGKILL after the grace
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

_ag_say() {
  if anfs_json_on; then anfs_result run "$1" status "$2"; else anfs_info "${1: -8}: $2"; fi
}

cmd_run_stop() {
  local q="${1:-}" all="${CLI_OPT[all]:-false}" id state rest run
  # anfsd_runs is read in a subshell: an anfs/anfsd older than its library fails here
  [[ "$_AGM_ANFSD" != stale ]] || _agm_anfsd_stale
  local -a runs=()
  if $all; then
    [[ -z "$q" ]] || cli_usage_err "a run or --all, not both"
    while IFS=$'\t' read -r id state rest; do
      [[ -n "$id" ]] && ! _ag_ended "$state" && runs+=("$id")
    done < <(_ag_records)
    (( ${#runs[@]} )) || { anfs_info "no run to stop"; return 0; }
    anfs_confirm "stop ends ${#runs[@]} runs (their jobs stay)" "Stop ${#runs[@]} runs?"
  else
    [[ -n "$q" ]] || cli_usage_err "which run (agm run ls), or --all"
    _ag_run "$q"; runs=("$REPLY")
    anfs_confirm "stop ends run ${q: -8} (its job stays)" "Stop it?"
  fi
  for run in "${runs[@]}"; do _ag_stop_one "$run"; done
}

cmd_rules() {
  local json rule st space on as h reason job sid tools from
  _ag_anfsd
  json=$("$REPLY" rules --json) || anfs_die "anfsd rules failed"
  while IFS=$'\t' read -r rule st space on as h reason job sid tools from; do
    [[ -n "$rule" ]] || continue
    _ag_v "$on"; on="$REPLY"; _ag_v "$as"; as="$REPLY"; _ag_v "$h"; h="$REPLY"; _ag_v "$reason"; reason="$REPLY"; _ag_v "$job"; job="$REPLY"; _ag_v "$sid"; sid="$REPLY"
    _ag_v "$from"; from="$REPLY"; _ag_v "$tools"; tools="$REPLY"
    # the tool set (anfsd v0.8.0, anfs-f03d): - from an older anfsd, which says none
    [[ "$from" != default ]] || tools+=" (default)"
    anfs_row "$rule" "$st" "$space" "$on" "$as" "$h" "$tools" "$reason" "$job" "$sid" "$from"
  done < <(yq -p json -o tsv '.[] | [.rule, .status, .space, (.on | sub("^$"; "-")), (.as | sub("^$"; "-")), (.harness | sub("^$"; "-")),
      (.reason | sub("^$"; "-")), (.job | sub("^$"; "-")), (.space_id | sub("^$"; "-")),
      ((.tools // []) | join(" ") | sub("^$"; "-")), (.tools_from // "" | sub("^$"; "-"))]' <<< "$json") | anfs_table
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

cmd_redispatch() {
  local id="$1" rule="${2:-}" again="${CLI_OPT[again]:-false}" note="${CLI_OPT[note]:-}" line by req
  # a run never asks for runs (04: answers and redispatch are the person's)
  [[ -z "${ANFS_RUN:-}" ]] || anfs_fail 1 "refused: ANFS_RUN is set (run $ANFS_RUN): a run cannot redispatch"
  [[ "$rule" =~ ^[a-z0-9][a-z0-9-]*$ || -z "$rule" ]] || anfs_fail 64 "'$rule' is not a rule's name"
  _ag_event_line "$id"; line="$REPLY"
  _ag_anfsd
  # what the rules would do with it (the guards as for a new event: redispatch skips stale, rate
  # and loop)
  if ! anfs_json_on; then
    printf '%s\n' "$line" | "$REPLY" match --event - || true
    echo
  fi
  anfs_confirm "redispatch asks anfsd for a run of ${rule:-each rule that matches} for event ${id: -8} (stale, rate and loop skipped)" \
    "Ask anfsd for a run of this event?"
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  anfsd_redispatch_request "$line" "$rule" "$by" "$again" "$note"; req="$REPLY"
  if anfsd_reload; then
    if anfs_json_on; then anfs_result event "$id" request "$req" status sent
    else anfs_info "asked anfsd (pid $REPLY): its log says what it did (anfs bus logs anfsd; agm run ls)"
    fi
  else
    if anfs_json_on; then anfs_result event "$id" request "$req" status waiting
    else anfs_info "anfsd is not running: the request waits for anfsd's start ($(anfs_display "$req"))"
    fi
  fi
}

# dispatch's pause flag (anfsd's: anfsd_pause, anfsd_paused; guard.go reads its first line)
cmd_pause() {
  local reason="${CLI_OPT[reason]:-paused by hand}" by
  by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
  [[ "$reason" != *$'\n'* ]] || anfs_fail 64 "--reason is one line"
  if ! anfsd_pause "$by" "$reason"; then
    if anfs_json_on; then anfs_result paused? true status already; else anfs_info "already paused: $REPLY"; fi
    return 0
  fi
  if anfs_json_on; then anfs_result paused? true status paused
  else anfs_info "paused: no run starts and no long-running agent runs until agm resume (working runs go on: agm run stop)"
  fi
}

cmd_resume() {
  # the flag removed and SIGHUP: anfsd's reload wakes its scheduler (what waits starts, the
  # breaker's count reset)
  if ! anfsd_resume; then
    if anfs_json_on; then anfs_result paused? false status "not paused"; else anfs_info "not paused"; fi
    return 0
  fi
  if anfs_json_on; then anfs_result paused? false status resumed; else anfs_info "resumed"; fi
}

# The flag's first line is pause's: since <time> by <actor>: <reason> (anfsd's breaker writes it too)
cmd_paused() {
  local line
  if anfsd_paused; then
    line="$REPLY"
    anfs_field status paused
    anfs_field paused true
    if [[ "$line" =~ ^since\ ([^ ]+)\ by\ ([^ ]+):\ ?(.*)$ ]]; then
      anfs_field since "${BASH_REMATCH[1]}"
      anfs_field by "${BASH_REMATCH[2]}"
      anfs_field reason "${BASH_REMATCH[3]}"
    else
      anfs_field reason "$line"
    fi
  else
    anfs_field status "not paused"
    anfs_field paused false
  fi
  anfs_detail
}

cmd_match() {
  local -a args=()
  _ag_anfsd
  [[ "${1:-}" != -- ]] || shift
  ! anfs_json_on || args+=(--json)
  exec "$REPLY" match ${args[@]+"${args[@]}"} "$@"
}

