# agm: a space's coordinator, the one standing position of a space (anfs-wro23; anfs-5biq8), sourced
# by agm. A noun of its own, every space having one (anfs-gptfs Q32): one session holds it at a
# time through its lease (lib/anfs/lease.sh: the files, their format and liveness, keyed by the
# space's id) and waits for the space's events. `wsm lease` and `wsm wait` were these until
# anfs-5biq8, `agm session claim|release` and `agm session show <space>` until anfs-gptfs.
#
#   coordinator claim          the space at . for the session it runs in (a harness's hook, you)
#   coordinator release        given up; the session goes on
#   coordinator show [space]   its lease (who holds it; 0 live, 1 not)
#   __listen                   plumbing, a harness adapter's: the events that wake the coordinator,
#                              a batch at a time (wsm wait until anfs-5biq8)
#
# Exit codes: 64 usage, 75 (EX_TEMPFAIL) held by another, 77 (EX_NOPERM) in a run, 1 the
# documented "no". A claim from a live holder is refused, naming it; the handover (a headless
# holder finishes its turn, then stops) is a follow-up of anfs-5biq8.

# shellcheck source=/dev/null
source "$_ANFS_LIB_DIR/files.sh"
# shellcheck source=/dev/null
source "$_ANFS_LIB_DIR/lease.sh"

# <spec> (a wsm space), else the active space (scope.sh's anfs_active_space: the command's
# --space, ANFS_SPACE, the directory): _CO_SID _CO_SPATH _CO_SDIR _CO_SFILE; fails when there is
# none or it has no id
_co_space() {
  local spec="${1:-}" rc=0
  if [[ -n "$spec" ]]; then
    [[ "$spec" != */ ]] || cli_usage_err "give one space, not a prefix"
    _agm_space "$spec"
    _CO_SID="$AGM_SID" _CO_SPATH="$AGM_SPACE" _CO_SDIR="$AGM_SDIR" _CO_SFILE="$AGM_SFILE"
    return 0
  fi
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  anfs_active_space || rc=$?
  (( rc != 2 )) || anfs_fail_next 1 "wsm ls" "$_ANFS_ACTIVE_WHY"
  (( rc == 0 )) && [[ -n "$_ANFS_ACTIVE_DIR" ]] || anfs_fail 1 "not inside a space; run it in one, or give --space${2:+ ($2)}"
  [[ -n "$_ANFS_ACTIVE_SID" ]] || anfs_fail_next 1 "wsm id create ${_ANFS_ACTIVE_SPACE:-<space>}" "${_ANFS_ACTIVE_SPACE:-this space} has no id, so no coordinator"
  _CO_SID="$_ANFS_ACTIVE_SID" _CO_SPATH="$_ANFS_ACTIVE_SPACE" _CO_SDIR="$_ANFS_ACTIVE_DIR" _CO_SFILE="$_ANFS_ACTIVE_DIR/space.yml"
}

_co_claim_opt() {
  local c="${CLI_OPT[claim]:-}"
  [[ -n "$c" ]] || cli_usage_err "--claim ID is required (the id coordinator claim printed)"
  [[ "$c" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] || cli_usage_err "--claim takes a claim id (a UUID)"
  REPLY="$c"
}

# How long ago <epoch> was at <now>, into REPLY: 12s ago, 3m ago, 2h ago, 4d ago
_co_ago() {
  local s=$(( $2 - $1 ))
  (( s >= 0 )) || s=0
  if (( s < 120 )); then REPLY="${s}s ago"
  elif (( s < 7200 )); then REPLY="$(( s / 60 ))m ago"
  elif (( s < 172800 )); then REPLY="$(( s / 3600 ))h ago"
  else REPLY="$(( s / 86400 ))d ago"
  fi
}

# A space's coordinator lease, as coordinator show gives it (the space resolved: _CO_*; CO_SESSION_NAME
# its session's name, when agm started it): its detail view; 0 live, 1 free, expired or dead
_co_show() {
  local now since="" renewed=""
  anfs_lease_paths "$_CO_SID"
  anfs_lease_read "$_L_FILE" || true
  _anfs_lease_now; now="$REPLY"
  anfs_lease_status "$now"
  if [[ -n "$L_CLAIMED" ]]; then
    since="$L_CLAIMED"
    _anfs_lease_epoch "$L_RENEWED"; _co_ago "$REPLY" "$now"; renewed="$REPLY"
  fi
  anfs_field space "$_CO_SPATH"
  # whose sessions take it: the space's agm.coordinator.harness by the cascade, and who says so
  _co_harness_of "$_CO_SPATH"
  anfs_field harness "$REPLY"
  anfs_field harness_from "$CO_HFROM"
  # the name its Remote Control takes (agm's one rule, _agm_remote_name: mx reads it here)
  _agm_remote_name "$_CO_SPATH"
  anfs_field remote_control_name "$REPLY"
  anfs_field coordinator "${L_ACTOR:--}"
  anfs_field status "$L_STATUS"
  anfs_field holder_session "$L_SESSION"
  anfs_field session "${CO_SESSION_NAME:-}"
  anfs_field pid "$L_PID"
  anfs_field kind "$L_KIND"
  anfs_field since "$since"
  anfs_field renewed "$renewed"
  anfs_field claim "$L_CLAIM"
  anfs_field ttl "$L_TTL"
  anfs_field work_ttl "$L_WTTL"
  anfs_field listener "$L_LPID"
  anfs_field space_id "$_CO_SID"
  anfs_detail
  [[ "$L_STATUS" == listening || "$L_STATUS" == working ]]
}

# -n's plan for claim or release (<verb> <session> <what>), in the plan shape: the lease, what would
# be done to it (refused: another live session holds it), the lease now in its detail
_co_plan() {
  local now held
  anfs_lease_paths "$_CO_SID"
  anfs_lease_read "$_L_FILE" || true
  _anfs_lease_now; now="$REPLY"
  anfs_lease_status "$now"
  held="now $L_STATUS${L_ACTOR:+, held by $L_ACTOR (session $L_SESSION, pid $L_PID)}"
  case "$1" in
    claim)
      if [[ "$L_STATUS" == listening || "$L_STATUS" == working ]] && [[ "$L_SESSION" != "$2" ]]; then
        anfs_change "$_CO_SPATH" update refused "$held (75): release it there, or wait for its lease to end"
      else
        anfs_change "$_CO_SPATH" update plan "the coordinator's lease for $3 (lease.claimed; a stale holder's lease.expired before it); $held"
      fi
      anfs_changes_end "Would claim $_CO_SPATH's coordinator" ;;
    release)
      anfs_change "$_CO_SPATH" update plan "the coordinator's lease released by $3 (lease.released); the session goes on; $held"
      anfs_changes_end "Would release $_CO_SPATH's coordinator" ;;
  esac
}

# The session a claim or release is for, when not given: the session host's name of the session
# agm runs in (ANFS_AGM_SESSION_NAME, agm:<name>), else its caller's process (pid:<pid>)
_co_session() {
  if [[ -n "${CLI_OPT[session]:-}" ]]; then REPLY="${CLI_OPT[session]}"
  elif [[ -n "${ANFS_AGM_SESSION_NAME:-}" ]]; then REPLY="agm:$ANFS_AGM_SESSION_NAME"
  else REPLY="pid:$1"
  fi
}

# `agm coordinator show [space]`: none, the space at .'s; CO_SESSION_NAME the session holding it,
# when agm started that one (the session host's labels)
cmd_coordinator_show() {
  local spec="${1:-}" host=""
  spec="${spec%/}"
  if [[ -n "$spec" ]]; then
    anfs_event_space_named "$spec" || anfs_fail_next 1 "wsm ls" "no space $spec"
    _co_space "$spec"
  else
    _co_space "" "or give a space: agm coordinator show <space>"
  fi
  CO_SESSION_NAME=""
  if host=$(_agm_host 2>/dev/null && printf %s "$REPLY"); then
    _agm_sessions "$host" --label "org=${_CO_SPATH%%/*}"
    ! _agm_session_coordinator "$_CO_SPATH" || CO_SESSION_NAME="$REPLY"
  fi
  _co_show
}

# `agm coordinator claim [options]`
cmd_coordinator_claim() {
  local kind="${CLI_OPT[kind]:-shell}" pid="${CLI_OPT[pid]:-$PPID}" session ttl wttl rc=0
  [[ -z "${ANFS_RUN:-}" ]] || anfs_fail 77 "a dispatched run cannot hold the coordinator (ANFS_RUN is set): it is a session's"
  [[ "$kind" =~ ^[a-z][a-z0-9-]*$ && ${#kind} -le 32 ]] || cli_usage_err "--kind takes a word (its adapter's, as shell)"
  [[ "$pid" =~ ^[1-9][0-9]*$ ]] || cli_usage_err "--pid takes a process id"
  _co_session "$pid"; session="$REPLY"
  [[ "$session" =~ ^[A-Za-z0-9._:@/-]{1,128}$ ]] || cli_usage_err "--session takes up to 128 of A-Za-z0-9._:@/-"
  anfs_lease_duration "${CLI_OPT[ttl]:-$ANFS_LEASE_TTL}" && (( REPLY > 0 )) || cli_usage_err "--ttl takes a duration: 90s, 10m, 2h"
  ttl="$REPLY"
  anfs_lease_duration "${CLI_OPT[work-ttl]:-$ANFS_LEASE_WORK_TTL}" && (( REPLY > 0 )) || cli_usage_err "--work-ttl takes a duration: 90s, 10m, 2h"
  wttl="$REPLY"
  anfs_pid_alive "$pid" || anfs_fail 1 "no process $pid"
  _co_space "" "agm coordinator claim works on the active space"
  if _agm_dry; then _co_plan claim "$session" "session $session, pid $pid, kind $kind"; return 0; fi
  anfs_lease_claim "$_CO_SID" "$_CO_SPATH" "$_CO_SDIR" "$kind" "$session" "$pid" "$ttl" "$wttl" || rc=$?
  case "$rc" in
    0) printf '%s\n' "$REPLY" ;;
    75) anfs_fail 75 "${_CO_SPATH:-$_CO_SID}'s coordinator is held by $L_ACTOR (session $L_SESSION, pid $L_PID, $L_STATUS since ${L_CLAIMED})" ;;
    *) anfs_fail 1 "${_CO_SPATH:-$_CO_SID}'s coordinator: not taken: $ANFS_LEASE_WHY" ;;
  esac
}

# `agm coordinator release [--claim ID] [--reason R]`: without --claim, the lease's own when its
# holder is this session (_co_session's), else refused naming the holder
cmd_coordinator_release() {
  local claim reason="${CLI_OPT[reason]:-explicit}" now
  case "$reason" in explicit|session-end|clear) ;; *) cli_usage_err "--reason takes explicit, session-end or clear" ;; esac
  _co_space "" "agm coordinator release works on the active space"
  if [[ -n "${CLI_OPT[claim]:-}" ]]; then _co_claim_opt; claim="$REPLY"
  else
    anfs_lease_paths "$_CO_SID"
    anfs_lease_read "$_L_FILE" || true
    _anfs_lease_now; now="$REPLY"
    anfs_lease_status "$now"
    [[ "$L_STATUS" == listening || "$L_STATUS" == working ]] || { anfs_info "${_CO_SPATH:-$_CO_SID} has no coordinator now ($L_STATUS)"; return 0; }
    _co_session "${CLI_OPT[pid]:-$PPID}"
    [[ "$L_SESSION" == "$REPLY" ]] ||
      anfs_fail 1 "${_CO_SPATH:-$_CO_SID}'s coordinator is $L_ACTOR (session $L_SESSION, pid $L_PID), not this session ($REPLY): --claim ID releases another's"
    claim="$L_CLAIM"
  fi
  if _agm_dry; then _co_plan release "" "claim $claim, reason $reason"; return 0; fi
  anfs_lease_release "$_CO_SID" "$_CO_SPATH" "$_CO_SDIR" "$claim" "$reason" ||
    anfs_fail 1 "${_CO_SPATH:-$_CO_SID}'s coordinator: not released: $ANFS_LEASE_WHY"
}

# --- agm __listen: the coordinator's wait (plumbing, a harness adapter's) -------------------------
#
# Registers itself in the lease (listen_start: the pending cursor committed or discarded), reads
# from the cursor (events.sh's anfs_event_follow_from: the backlog, then a tick a second), and on
# each tick: the holder's pid (kill -0: no fork), the lease file (still this claim and this
# listener), the batch's window, --max, and the renewal (every third of the TTL; on failure 30s,
# 60s, 120s, then every 5m: logged once when it starts failing and once when it recovers). Ends by
# writing the pending cursor (the positions past the batch) and the lease back to working.

_WL_BACKOFF=(30 60 120 300)

# The space's agm.coordinator wake and window (wsm ls --json's sections: agm reads no space.yml,
# anfs-860hm), into CO_WAKE (space-separated globs, "" for the default) and _CO_WINDOW ("" for 5s);
# CO_WARN says why a value is not used
_co_wake_of() {
  local c w win
  CO_WAKE="" _CO_WINDOW="" CO_WARN=""
  _agm_ls
  c=$(S="$1" yq -p json -o json -I0 '[.[] | select(.space == strenv(S))][0] | ((.sections // {}).agm | select(tag == "!!map") | .coordinator | select(tag == "!!map")) // {}' <<< "$REPLY" 2>/dev/null) || c='{}'
  w=$(yq -p json -oy -r '(.wake // []) | select(tag == "!!seq") | .[]' <<< "${c:-{\}}" 2>/dev/null) || w=""
  while IFS= read -r t; do
    [[ -n "$t" ]] || continue
    if [[ "$t" =~ ^[a-z0-9*][a-z0-9.*_-]*$ ]]; then CO_WAKE+="${CO_WAKE:+ }$t"
    else CO_WARN="agm.coordinator.wake: $t is no event type (approval.requested, run.*): the default wake set"; CO_WAKE=""; break
    fi
  done <<< "$w"
  win=$(yq -p json -oy -r '.window // ""' <<< "${c:-{\}}" 2>/dev/null) || win=""
  if [[ -n "$win" ]]; then
    if anfs_lease_duration "$win" && (( REPLY > 0 )); then _CO_WINDOW="$win"
    else CO_WARN="agm.coordinator.window: is a duration (5s, 1m): 5s"; fi
  fi
  return 0
}

# A line read from the cursor: kept for the batch when its type wakes and it is not the holder's
_wl_line() {
  local t
  _anfs_ev_parse "$1" || return 1
  for t in "${_WL_TYPES[@]}"; do
    if [[ "$EV_TYPE" == $t || "$EV_FULLTYPE" == $t ]]; then
      [[ "$EV_ACTOR" != "$_WL_ACTOR" ]] || return 1
      _WL_N=$(( _WL_N + 1 ))
      (( _WL_N > 50 )) || _WL_LINES+=("$1")
      _EV_LAST="$EV_ID"
      if [[ -z "$_WL_FIRST" ]]; then _anfs_lease_now; _WL_FIRST="$REPLY"; fi
      return 1
    fi
  done
  return 1
}

# Log a renewal's trouble: the log only with --hook (stderr is the batch's), else a warning too
_wl_warn() {
  if $_WL_HOOK; then _anfs_log warn "$*"; else anfs_warn "$*"; fi
}

# Each tick: 0 keep waiting; 1 stop, with _WL_END (batch, lost, dead, max)
_wl_tick() {
  local now line
  _anfs_lease_now; now="$REPLY"
  if ! anfs_pid_alive "$_WL_HPID"; then _WL_END=dead; return 1; fi
  { IFS= read -r line < "$_L_FILE"; } 2>/dev/null || line=""
  if [[ "$line" != *"\"claim\":\"$_WL_CLAIM\""* || "$line" != *"\"listener\":{\"pid\":$_WL_PID,"* ]]; then
    _WL_END=lost; return 1
  fi
  if [[ -n "$_WL_FIRST" ]] && (( now - _WL_FIRST >= _WL_WINDOW )); then _WL_END=batch; return 1; fi
  if [[ -n "$_WL_MAX" ]] && (( now - _WL_START >= _WL_MAX )); then _WL_END=max; return 1; fi
  (( now >= _WL_NEXT )) || return 0
  # The renewal: the holder's start time first (a reused pid is not the holder)
  anfs_pid_start "$_WL_HPID"
  if [[ "$REPLY" != "$_WL_HPSTART" ]]; then _WL_END=dead; return 1; fi
  local rc=0
  anfs_lease_renew "$_WL_SID" "$_WL_CLAIM" false "$_WL_PID" || rc=$?
  case "$rc" in
    0)
      if (( _WL_FAILS > 0 )); then
        _wl_warn "wait: ${_WL_SPACE}'s coordinator: the lease is renewed again (after $_WL_FAILS failed renewals)"
      fi
      _WL_FAILS=0 _WL_NEXT=$(( now + _WL_EVERY )) ;;
    1) _WL_END=lost; return 1 ;;
    *)
      local wait="${_WL_BACKOFF[_WL_FAILS < 3 ? _WL_FAILS : 3]}"
      _WL_FAILS=$(( _WL_FAILS + 1 ))
      (( _WL_FAILS > 1 )) || _wl_warn "wait: ${_WL_SPACE}'s coordinator: cannot renew the lease ($ANFS_LEASE_WHY): retrying after 30s, 60s, 120s, then every 5m; it expires if this lasts past its TTL"
      _anfs_log debug "wait: renewal $_WL_FAILS failed; the next in ${wait}s"
      _WL_NEXT=$(( now + wait )) ;;
  esac
  return 0
}

# A data value of an event line (a flat string), into REPLY
_wl_data() {
  local data="${2#*,\"data\":}" re='[{,]"'"$1"'":"(([^"\\]|\\.)*)"'
  REPLY=""
  [[ "$data" =~ $re ]] || return 1
  _anfs_ev_unq "${BASH_REMATCH[1]}"
}

# The batch, as an agent (or a person) reads it
_wl_print() {
  local l i w1=0 w2=0 w3=0 w4=0 since="$_WL_SINCE" what
  local -a c1=() c2=() c3=() c4=() c5=()
  for l in "${_WL_LINES[@]}"; do
    _anfs_ev_parse "$l"
    what=""
    case "$EV_TYPE" in
      run.resolved)
        # what anfsd did by itself: the outcome and the verdict, why
        _wl_data rule "$l" && what="rule $REPLY"
        _wl_data outcome "$l" && what+=": $REPLY"
        _wl_data verdict "$l" && what+=" ($REPLY)"
        _wl_data detail "$l" && what+=": $REPLY" ;;
      run.*) _wl_data rule "$l" && what="rule $REPLY" ;;
      approval.*)
        # the step, then what came of it: done's result, the reason and detail of the others
        _wl_data step "$l" && what="$REPLY"
        if _wl_data result "$l"; then what+=": $REPLY"
        else
          _wl_data reason "$l" && what+=" ($REPLY)"
          _wl_data detail "$l" && what+=": $REPLY"
        fi
        _wl_data job "$l" && what+=" [job $REPLY]" ;;
      message.sent)
        # a note or a report for the coordinator: its kind, sender and first line, how to read it
        _wl_data kind "$l" && what="$REPLY"
        _wl_data from "$l" && what+=" from $REPLY"
        _wl_data summary "$l" && what+=": $REPLY"
        what+=" (agm message show ${EV_SUBJECT: -8})" ;;
    esac
    c1+=("${EV_TIME:0:19}Z $EV_TYPE") c2+=("${EV_SUBJECT:--}") c3+=("${EV_SPATH:-${EV_SID:-machine}}")
    c4+=("$EV_ACTOR") c5+=("$what")
  done
  for i in "${!c1[@]}"; do
    (( ${#c1[i]} <= w1 )) || w1=${#c1[i]}
    (( ${#c2[i]} <= w2 )) || w2=${#c2[i]}
    (( ${#c3[i]} <= w3 )) || w3=${#c3[i]}
    (( ${#c4[i]} <= w4 )) || w4=${#c4[i]}
  done
  printf '%s: %d event%s since %s (coordinator)\n' "$_WL_SPACE" "$_WL_N" "$( (( _WL_N == 1 )) || echo s)" "$since"
  for i in "${!c1[@]}"; do
    printf '  %-*s  %-*s  %-*s  %-*s  %s\n' "$w1" "${c1[i]}" "$w2" "${c2[i]}" "$w3" "${c3[i]}" "$w4" "${c4[i]}" "${c5[i]}" | sed 's/ *$//'
  done
  if (( _WL_N > 50 )); then
    CLI_TOOL=wsm anfs_event_ls_cursor "${_WL_LINES[49]}"   # the cursor of wsm event ls, which reads it
    printf '  ... %d more: wsm event ls --after %s\n' $(( _WL_N - 50 )) "$REPLY"
  fi
}

# `agm __listen --claim ID [--type GLOB]... [--window D] [--max D] [--hook]` (each also as
# --opt=value): wait for the events that wake the coordinator of the space at ., then print them
# and exit 0. Resumes after the last event the coordinator was given (the lease's cursor: byte
# positions in the log, not event ids; from now at the very first take), so nothing that happened
# between two holders is missed. Renews the lease every third of its TTL (30s) while it waits; a
# failed renewal is retried after 30s, 60s, 120s, then every 5m. After the first event it waits the
# window (--window, else agm.coordinator.window, else 5s) for more and prints them together (at
# most 50 lines, then a count and the command that lists the rest). The types: --type's, else
# agm.coordinator.wake, else lease.sh's ANFS_LEASE_WAKE. Events by the holder itself never wake it.
# Exit: 0 events printed; 1 the claim is no longer the holder's, another holder took over, or the
# holder process ended (nothing printed); 2 --hook's form (the batch on stderr, nothing on stdout);
# 3 --max passed; 64 usage
cmd___listen() {
  local t rc=0 a v window="" max=""
  _WL_CLAIM="" _WL_HOOK=false _WL_TYPES=()
  while (( $# )); do
    a="$1"; shift
    case "$a" in
      --hook) _WL_HOOK=true; continue ;;
      --*=*) v="${a#*=}" a="${a%%=*}" ;;
      --claim|--type|--window|--max) (( $# )) || anfs_fail 64 "agm __listen: $a takes a value"; v="$1"; shift ;;
      *) anfs_fail 64 "usage: agm __listen --claim ID [--type GLOB]... [--window D] [--max D] [--hook]" ;;
    esac
    case "$a" in
      --claim) _WL_CLAIM="$v" ;;
      --type) [[ -z "$v" ]] || _WL_TYPES+=("$v") ;;
      --window) window="$v" ;;
      --max) max="$v" ;;
      *) anfs_fail 64 "agm __listen: no option $a" ;;
    esac
  done
  [[ -n "$_WL_CLAIM" ]] || anfs_fail 64 "agm __listen: --claim ID is required (the id coordinator claim printed)"
  [[ "$_WL_CLAIM" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] || anfs_fail 64 "agm __listen: --claim takes a claim id (a UUID)"
  if [[ -n "$window" ]]; then
    anfs_lease_duration "$window" || anfs_fail 64 "agm __listen: --window takes a duration: 5s, 1m"
  fi
  _WL_MAX=""
  if [[ -n "$max" ]]; then
    anfs_lease_duration "$max" && (( REPLY > 0 )) || anfs_fail 64 "agm __listen: --max takes a duration: 10m, 24h"
    _WL_MAX="$REPLY"
  fi
  _co_space "" "agm __listen works on the space at ."
  # The coordinator's wake set and window: the space's agm.coordinator, else the defaults
  CO_WAKE="" _CO_WINDOW=""
  if [[ ${#_WL_TYPES[@]} -eq 0 || -z "$window" ]]; then
    _co_wake_of "$_CO_SPATH"
    [[ -z "$CO_WARN" ]] || _wl_warn "wait: $CO_WARN"
  fi
  if [[ ${#_WL_TYPES[@]} -eq 0 ]]; then read -r -a _WL_TYPES <<< "${CO_WAKE:-$ANFS_LEASE_WAKE}"; fi
  anfs_lease_duration "${window:-${_CO_WINDOW:-5s}}"
  _WL_WINDOW="$REPLY"
  _WL_SID="$_CO_SID" _WL_SPACE="${_CO_SPATH:-$_CO_SID}"
  # Who listens: this process, with its start time
  _WL_PID=$$
  anfs_pid_start "$_WL_PID" || anfs_fail 1 "cannot read this process's start time (ps)"
  local lpstart="$REPLY"
  anfs_lease_listen_start "$_WL_SID" "$_WL_CLAIM" "$_WL_PID" "$lpstart" || rc=$?
  case "$rc" in
    0) ;;
    1) $_WL_HOOK || anfs_warn "$_WL_SPACE's coordinator: $_WL_CLAIM is not the live holder's claim"; exit 1 ;;
    *) anfs_fail 1 "$_WL_SPACE's coordinator: cannot wait: $ANFS_LEASE_WHY" ;;
  esac
  _WL_HPID="$L_PID" _WL_HPSTART="$L_PSTART" _WL_ACTOR="$L_ACTOR"
  _WL_EVERY=$(( L_TTL / 3 ))
  (( _WL_EVERY > 0 )) || _WL_EVERY=1
  _anfs_lease_now; _WL_START="$REPLY"
  _WL_NEXT=$(( _WL_START + _WL_EVERY )) _WL_FAILS=0 _WL_FIRST="" _WL_N=0 _WL_LINES=() _WL_END=""
  # Ended from outside (the hook's timeout, ^C): the lease back to working when it is still ours
  trap '_anfs_log debug "wait: ended by a signal"; anfs_lease_listen_end "$_WL_SID" "$_WL_CLAIM" "$_WL_PID" false || true; exit 143' TERM HUP
  trap 'anfs_lease_listen_end "$_WL_SID" "$_WL_CLAIM" "$_WL_PID" false || true; exit 130' INT
  anfs_event_cursor_read "$_L_CURSOR" >/dev/null 2>&1 || true
  if [[ -n "$_EV_CAT" ]]; then _WL_SINCE="${_EV_CAT:11:8}Z"; else _anfs_lease_iso "$_WL_START"; _WL_SINCE="${REPLY:11:8}Z"; fi
  ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/$_WL_SID") ANFS_EVENT_EVERY=false
  rc=0
  anfs_event_follow_from "$_L_CURSOR" _wl_line "" _wl_tick || rc=$?
  trap - TERM HUP INT
  case "$_WL_END" in
    batch)
      rc=0
      anfs_lease_listen_end "$_WL_SID" "$_WL_CLAIM" "$_WL_PID" || rc=$?
      if (( rc == 1 )); then exit 1; fi
      (( rc == 0 )) || _wl_warn "wait: $_WL_SPACE's coordinator: cannot save where this batch ends: it will be delivered again"
      if $_WL_HOOK; then _wl_print >&2; exit 2; fi
      _wl_print
      exit 0 ;;
    max)
      anfs_lease_listen_end "$_WL_SID" "$_WL_CLAIM" "$_WL_PID" || true
      exit 3 ;;
    *)
      _anfs_log debug "wait: $_WL_SPACE's coordinator: $_WL_END"
      exit 1 ;;
  esac
}

# --- the coordinator's harness: whose sessions take a space's coordinator ------------------------
#
# A space's agm.coordinator.harness (a harness's name, or none), else its parent space's, and so on
# up to its root space (the cascade is configuration only, anfs-wro23 Q5: every space's coordinator
# is its own), else this machine's: ANFS_AGM_COORDINATOR_HARNESS, else the installed harness whose
# package says it meets the coordinate contract (meta.harness.contracts) with the highest
# meta.harness.priority (a tie, or none: none, and the setting says which). agm names no harness.
# wsm install records the answer for the harnesses' adapters (agm __coordinator_harness, below).

CO_HARNESS_RE='^[a-z0-9][a-z0-9-]{0,31}$'

# This machine's coordinator harness into REPLY (a harness's name, or none); CO_HFROM the layer
# that says it, CO_HWARN why it is none when the machine meant one
_co_harness_host() {
  local want="${ANFS_AGM_COORDINATOR_HARNESS:-}" n name st pkg ver title cmd adapter sk ins mcp hooks con pri top="" best="" tie=""
  CO_HWARN=""
  if [[ -n "$want" ]]; then
    CO_HFROM="ANFS_AGM_COORDINATOR_HARNESS"
    if [[ "$want" == none || "$want" =~ $CO_HARNESS_RE ]]; then REPLY="$want"
    else REPLY=none CO_HWARN="ANFS_AGM_COORDINATOR_HARNESS=$want is no harness's name: none"
    fi
    return 0
  fi
  CO_HFROM="the installed harnesses (meta.harness.contracts: coordinate)"
  _agm_harnesses false
  for n in "${AGM_HN[@]}"; do
    IFS="$ANFS_US" read -r name st pkg ver title cmd adapter sk ins mcp hooks con pri <<< "${AGM_H[$n]}"
    [[ " $con " == *" coordinate "* ]] || continue
    [[ "$pri" =~ ^-?[0-9]+$ ]] || pri=0
    if [[ -z "$top" ]] || (( pri > top )); then top="$pri" best="$name" tie=""
    elif (( pri == top )); then tie+="${tie:+, }$name"
    fi
  done
  if [[ -n "$tie" ]]; then
    REPLY=none CO_HWARN="harnesses $best, $tie meet coordinate at the same priority: ANFS_AGM_COORDINATOR_HARNESS says which"
  elif [[ -n "$best" ]]; then REPLY="$best"
  else REPLY=none CO_HWARN="no installed harness meets the coordinate contract (meta.harness.contracts)"
  fi
}

# Space <path>'s coordinator harness by the cascade, into REPLY (a name, or none); CO_HFROM the
# space whose space.yml states it, else the machine's layer (_co_harness_host). <json>: the spaces
# as wsm ls --json gives them (default: agm's read of it)
_co_harness_of() {
  local path="$1" json="${2:-}" acc="" part n s h
  local -a parts=() chain=()
  local -A said=()
  if [[ -z "$json" ]]; then _agm_ls; json="$REPLY"; fi
  IFS=/ read -ra parts <<< "$path"
  for part in "${parts[@]}"; do acc="${acc:+$acc/}$part"; chain=("$acc" "${chain[@]}"); done
  while IFS=$'\t' read -r s h; do
    [[ -n "$s" && -n "$h" ]] && said[$s]="$h"
  done < <(yq -p json -o tsv '.[] | select(.space != null) | [.space,
      ((((.sections // {}).agm | select(tag == "!!map") | .coordinator) // null) |
       (if tag == "!!str" then . elif tag == "!!map" then ((.harness // "") | tostring) else "" end))]' <<< "$json" 2>/dev/null)
  CO_HWARN=""
  for n in "${chain[@]}"; do
    h="${said[$n]:-}"
    [[ -n "$h" ]] || continue
    CO_HFROM="$n"
    if [[ "$h" == none || "$h" =~ $CO_HARNESS_RE ]]; then REPLY="$h"
    else REPLY=none CO_HWARN="$n's agm.coordinator.harness: $h is no harness's name: none"
    fi
    return 0
  done
  _co_harness_host
}

# `agm __coordinator_harness` (plumbing, wsm install's): this machine's coordinator harness, for a
# space whose path states none: one word (a harness's name, or none) on stdout; why it is none on
# stderr
cmd___coordinator_harness() {
  (( $# == 0 )) || anfs_fail 64 "usage: agm __coordinator_harness"
  local h
  _co_harness_host
  h="$REPLY"
  [[ -z "$CO_HWARN" ]] || anfs_warn "$CO_HWARN"
  printf '%s\n' "$h"
}
