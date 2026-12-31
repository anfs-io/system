#!/usr/bin/env bash
# agm: the agent sessions agm did not start (a harness run in a terminal), as their start hook
# recorded them, and the coordinators held by such a session (anfs-5np6d, firefly), for agm
# session list|show: a space's agents are every live one, the session host's and these. Sourced by
# agm.
#
# What agm records of a session started outside agm:
#   - its start hook (agm hook run start --pid PID, a harness's adapter: PID the harness's own
#     process) writes $ANFS_AGM_STATE_HOME/sessions/<actor>, one line `<actor> TAB <pid> TAB <its
#     start time> TAB <epoch> TAB <space path> TAB <dir> TAB <harness>`, again at each start (a
#     resume, a compact); its stop takes it away. The actor is who acts (presence.sh's: the
#     harnesses' declarations, <kind>:<8 of its session id>), its kind the harness. None is written
#     for a session agm started (ANFS_AGM_SESSION_NAME: the host lists it), a subagent (its actor
#     has a /), without --pid, or outside an installed space
#   - a space's coordinator lease (lib/anfs/lease.sh), whose holder is not agm:<name>: a session the
#     harness's own adapter made the holder, recorded or not (one started
#     before its adapter passed --pid)
# A session is live as a coordinator's holder is (lease.sh: its process there, with the same start
# time); a record whose process is gone is taken away when they are read. Nothing here joins one:
# it runs where it was started (agm session attach and open are the host's).
#
#   _agm_terminal_note <space> <dir> <pid>   record this session (never fails)
#   _agm_terminal_end [actor]                take its record away (stop)
#   _agm_terminal_sessions                   the live ones into AGM_TERM (below)

# The file of <actor>'s record, into REPLY
_agm_terminal_file() { REPLY="$ANFS_AGM_STATE_HOME/sessions/${1//[^A-Za-z0-9._-]/_}"; }

_agm_terminal_note() {
  local space="$1" dir="$2" pid="${3:-}" actor pstart
  [[ -n "$pid" && -z "${ANFS_AGM_SESSION_NAME:-}" ]] || return 0
  _agm_presence_actor; actor="$REPLY"
  [[ "$actor" == *:* && "$actor" != agm:* && "$actor" != */* ]] || return 0
  anfs_pid_start "$pid" || return 0
  pstart="$REPLY"
  _agm_terminal_file "$actor"
  { mkdir -p -- "${REPLY%/*}" &&
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$actor" "$pid" "$pstart" "$EPOCHSECONDS" "$space" "$dir" "${actor%%:*}" > "$REPLY.$$" &&
    mv -f -- "$REPLY.$$" "$REPLY"; } 2>/dev/null || rm -f -- "$REPLY.$$" 2>/dev/null || true
  return 0
}

_agm_terminal_end() {
  local actor="${1:-}"
  if [[ -z "$actor" ]]; then _agm_presence_actor; actor="$REPLY"; fi
  _agm_terminal_file "$actor"
  rm -f -- "$REPLY" 2>/dev/null || true
}

# The live sessions agm did not start, into AGM_TERM: a line each, tab-separated: actor (its name
# in agm session list), space path, harness, start (epoch), pid, coordinator (yes when it holds its
# space's), by start: the records', and each live lease's holder that has none
_agm_terminal_sessions() {
  local f actor pid pstart at space dir h now co key
  local -A lease_of=() lease_pid=() lease_row=() seen=()
  AGM_TERM=""
  _anfs_lease_now; now="$REPLY"
  # the live coordinators held by a session agm did not start: by space, its actor and pid
  for f in "$ANFS_LEASES_HOME"/*/coordinator.json; do
    [[ -f "$f" ]] || continue
    anfs_lease_read "$f" || continue
    anfs_lease_status "$now"
    [[ "$L_STATUS" == listening || "$L_STATUS" == working ]] || continue
    [[ -n "$L_SPATH" && "$L_SESSION" != agm:* ]] || continue
    lease_of[$L_SPATH]="$L_ACTOR" lease_pid[$L_SPATH]="$L_PID"
    _anfs_lease_epoch "$L_CLAIMED"
    lease_row[$L_SPATH]="${L_ACTOR:-${L_KIND:-agent}:${L_SESSION:0:8}}"$'\t'"$L_SPATH"$'\t'"${L_KIND:--}"$'\t'"$REPLY"$'\t'"$L_PID"$'\t'yes
  done
  for f in "$ANFS_AGM_STATE_HOME/sessions"/*; do
    [[ -f "$f" ]] || continue
    IFS=$'\t' read -r actor pid pstart at space dir h < "$f" 2>/dev/null || true
    # live as a holder is: its process, started when it was
    if ! anfs_pid_alive "$pid" || ! anfs_pid_start "$pid" || [[ "$REPLY" != "$pstart" ]]; then
      rm -f -- "$f" 2>/dev/null || true
      continue
    fi
    co=-
    if [[ -n "${lease_of[$space]:-}" ]] && [[ "${lease_of[$space]}" == "$actor" || "${lease_pid[$space]}" == "$pid" ]]; then
      co=yes seen[$space]=1
    fi
    AGM_TERM+="$actor"$'\t'"$space"$'\t'"${h:--}"$'\t'"$at"$'\t'"$pid"$'\t'"$co"$'\n'
  done
  for key in "${!lease_row[@]}"; do
    [[ -n "${seen[$key]:-}" ]] || AGM_TERM+="${lease_row[$key]}"$'\n'
  done
  AGM_TERM=$(sort -t $'\t' -k4,4n <<< "$AGM_TERM" | sed '/^$/d')
}

# The live session <actor> agm did not start, among them (_agm_terminal_sessions), into AGM_ROW
# (AGM_TERM's fields); 1 when none
_agm_terminal_row() {
  local n rest
  AGM_ROW=""
  [[ "$1" == *:* ]] || return 1
  _agm_terminal_sessions
  while IFS=$'\t' read -r n rest; do [[ "$n" != "$1" ]] || { AGM_ROW="$n"$'\t'"$rest"; return 0; }; done <<< "$AGM_TERM"
  return 1
}

# agm session show's detail of AGM_ROW (_agm_terminal_row)
_agm_terminal_show() {
  local n p h cr pid c
  IFS=$'\t' read -r n p h cr pid c <<< "$AGM_ROW"
  _agm_since $(( cr * 1000 ))
  anfs_field session "$n"
  anfs_field name "$n"
  anfs_field space "$p"
  anfs_field harness "${h/#-/}"
  anfs_field host terminal
  anfs_field coordinator "${c/#-/no}"
  anfs_field status unknown
  anfs_field since "$REPLY"
  anfs_field model ""
  anfs_field attach false
  anfs_field remote_control false
  anfs_field remote_control_name ""
  anfs_field pid "$pid"
  anfs_detail
}

# agm session attach and open of <spec>, one agm did not start: refused, said (it is joined where
# it runs); nothing when it is none of them
_agm_terminal_refuse() {
  local n p h cr pid c
  _agm_terminal_row "$1" || return 0
  IFS=$'\t' read -r n p h cr pid c <<< "$AGM_ROW"
  anfs_fail_next 1 "agm session show $1" "$1 was started outside agm (its process $pid): join it where it runs"
}
