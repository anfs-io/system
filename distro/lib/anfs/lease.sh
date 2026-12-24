#!/usr/bin/env bash
# anfs: leases — a space's coordinator held by one process at a time (agents/06a; keyed by the
# space alone since anfs-5biq8: a space has one standing position, its coordinator). The mechanism
# only: who holds it, until when, and where its holder resumes reading the space's events. Nothing
# here knows a harness: a holder's kind is a word its adapter gives (a harness's hook, a session
# host, a shell). agm's are the commands: agm session take|release|show, agm __listen.
#
# THE FILES, by space id (a lease survives wsm move), directories 0700, files 0600:
#
#   $ANFS_STATE_HOME/leases/<space id>/coordinator.json            the lease
#   $ANFS_STATE_HOME/leases/<space id>/coordinator.cursor          where its holder resumes (events.sh's
#                                                                  cursor: a byte offset per month file)
#   $ANFS_STATE_HOME/leases/<space id>/coordinator.cursor.pending  a delivered batch's end, committed
#                                                                  by the next listen of the same claim
#   $ANFS_STATE_HOME/leases/<space id>/coordinator.lock/           the mkdir lock (files.sh's anfs_lock)
#
# Beside them, wsm install records the space's policy for the adapters: coordinator.policy (its
# coordinator:) and anfs.policy (its anfs:, when it says; anfs_space_enabled below reads it).
#
# Every write is under the lock and atomic (files.sh's anfs_write_atomic: temp, fsync, rename).
# The lease, one line of JSON, v 1:
#
#   {"v":1,"space":"<id>","spacepath":"anfs-dev","claim":"<UUIDv7>",
#    "holder":{"actor":"acme:5a52e1c0","kind":"acme","session":"<opaque>","pid":21363,
#              "pstart":"Wed Oct 21 15:26:45 2026"},
#    "state":"listening","claimed":"<UTC>","renewed":"<UTC>","ttl":90,"work_ttl":7200,
#    "listener":{"pid":48211,"pstart":"..."}}
#
# released: {"v":1,"space":..,"spacepath":..,"state":"free","released":"<UTC>",
# "previous":"<the last holder's actor>"} (the cursor stays). `claim` is the fencing token: every
# renew, release and listener write checks it is still its own. `pstart` is `ps -o lstart=` with
# its whitespace squeezed (anfsd's psStart), so a reused pid is not the holder. `state`: working
# (claimed, or woken and busy: `work_ttl` applies) or listening (a listener renews it: `ttl`).
#
# LIVE when the file parses, holder.pid exists (kill -0; EPERM counts) with its pstart, and
# `renewed` is within the state's TTL. Otherwise takeable: free (no file, released, or a file that
# does not parse), dead (the pid is gone, or reused: another start time), or expired (a stale
# renewal, even when the pid lives).
#
# EVENTS (scope the lease's space, subject coordinator, actor the caller's: events.sh's
# _anfs_ev_actor): lease.claimed (claim kind session pid from previous; actorrole coordinator),
# lease.released (claim reason; actorrole coordinator), lease.expired (claim holder why renewed:
# written by the taker just before its lease.claimed). No event for a renewal.
#
# TIME: _anfs_lease_now, the epoch seconds; with ANFS_TEST=1, ANFS_LEASE_NOW (a number, or @FILE:
# the number in FILE, read each time) is the clock, so TTLs are tested without sleeping.
#
# Functions only, the bash floor (5.2). Needs paths.sh, log.sh, files.sh (anfs_lock,
# anfs_write_atomic) and events.sh.

ANFS_LEASES_HOME="$ANFS_STATE_HOME/leases"
ANFS_LEASE_TTL=90 ANFS_LEASE_WORK_TTL=7200
# What wakes a holder when the space says nothing else (06b reads coordinator: wake from space.yml):
# runs ending or waiting on the person, unhandled work, runs anfsd resolved by itself
# (run.resolved: redispatched, closed, left to the person), approvals requested, what came of an
# answer (done, failed, expired, refused; not given: its done or failed follows), and a note or a
# report sent to the space's coordinator (message.sent: agm message send)
ANFS_LEASE_WAKE="run.completed run.failed run.canceled run.rejected run.auth-required run.resolved approval.requested approval.done approval.failed approval.expired approval.refused message.sent"

# --- time and processes ---------------------------------------------------------------------

_anfs_lease_now() {
  if [[ "${ANFS_TEST:-}" == 1 && -n "${ANFS_LEASE_NOW:-}" ]]; then
    if [[ "$ANFS_LEASE_NOW" == @* ]]; then
      { IFS= read -r REPLY < "${ANFS_LEASE_NOW#@}"; } 2>/dev/null || REPLY=$EPOCHSECONDS
    else
      REPLY="$ANFS_LEASE_NOW"
    fi
    [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=$EPOCHSECONDS
    return 0
  fi
  REPLY=$EPOCHSECONDS
}

# <epoch> as UTC, YYYY-MM-DDTHH:MM:SSZ, into REPLY
_anfs_lease_iso() { TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"; }

# YYYY-MM-DDTHH:MM:SSZ as epoch seconds, into REPLY (days from the civil date: no date(1), which
# differs between BSD and GNU); 1 and 0 when it is not one
_anfs_lease_epoch() {
  local re='^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})Z$' y m d era yoe doy
  REPLY=0
  [[ "$1" =~ $re ]] || return 1
  y=$(( 10#${BASH_REMATCH[1]} )) m=$(( 10#${BASH_REMATCH[2]} )) d=$(( 10#${BASH_REMATCH[3]} ))
  (( m > 2 )) || y=$(( y - 1 ))
  era=$(( y / 400 )) yoe=$(( y - y / 400 * 400 ))
  doy=$(( (153 * ((m + 9) % 12) + 2) / 5 + d - 1 ))
  REPLY=$(( (era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468) * 86400 \
    + 10#${BASH_REMATCH[4]} * 3600 + 10#${BASH_REMATCH[5]} * 60 + 10#${BASH_REMATCH[6]} ))
}

# A duration (90, 90s, 10m, 2h, 1d) as seconds into REPLY; 1 when it is not one
anfs_lease_duration() {
  [[ "$1" =~ ^([0-9]+)([smhd]?)$ ]] || return 1
  local n=$(( 10#${BASH_REMATCH[1]} )) m=1
  case "${BASH_REMATCH[2]}" in m) m=60 ;; h) m=3600 ;; d) m=86400 ;; esac
  REPLY=$(( n * m ))
}

# Whether <pid> exists (kill -0; another user's counts)
anfs_pid_alive() {
  [[ "$1" =~ ^[0-9]+$ ]] || return 1
  kill -0 "$1" 2>/dev/null || _anfs_pid_eperm "$1"
}

# <pid>'s start time, `ps -o lstart=` with its whitespace squeezed (C locale: the same words on
# macOS and procps), into REPLY; 1 and "" when there is no such process
anfs_pid_start() {
  local out
  REPLY=""
  [[ "$1" =~ ^[0-9]+$ ]] || return 1
  out=$(LC_ALL=C ps -o lstart= -p "$1" 2>/dev/null) || return 1
  read -r -a out <<< "$out"
  REPLY="${out[*]}"
  [[ -n "$REPLY" ]]
}

# --- the file ---------------------------------------------------------------------------------

# What a lease is of: the space's coordinator. Its files' name, its events' subject and the
# actorrole its holder's lease events carry
ANFS_LEASE_OF=coordinator

# The paths of <space id>'s coordinator lease: _L_DIR _L_FILE _L_CURSOR _L_PENDING _L_LOCK
anfs_lease_paths() {
  _L_DIR="$ANFS_LEASES_HOME/$1"
  _L_FILE="$_L_DIR/$ANFS_LEASE_OF.json" _L_CURSOR="$_L_DIR/$ANFS_LEASE_OF.cursor"
  _L_PENDING="$_L_DIR/$ANFS_LEASE_OF.cursor.pending" _L_LOCK="$_L_DIR/$ANFS_LEASE_OF.lock"
}

# A string member of the lease line into REPLY (unescaped)
_anfs_lease_str() {
  local re='[{,]"'"$1"'":"(([^"\\]|\\.)*)"'
  REPLY=""
  [[ "$2" =~ $re ]] || return 1
  _anfs_ev_unq "${BASH_REMATCH[1]}"
}
_anfs_lease_num() {
  local re='[{,]"'"$1"'":([0-9]+)[,}]'
  REPLY=""
  [[ "$2" =~ $re ]] || return 1
  REPLY="${BASH_REMATCH[1]}"
}

# Read a lease file into L_*: L_SPACE L_SPATH L_STATE (free, working, listening) L_CLAIM
# L_ACTOR L_KIND L_SESSION L_PID L_PSTART L_CLAIMED L_RENEWED L_TTL L_WTTL L_LPID L_LPSTART
# L_RELEASED L_PREVIOUS. 0 read; 1 no file; 2 a file that does not parse (L_* empty)
anfs_lease_read() {
  local f="$1" line s='"(([^"\\]|\\.)*)"' re
  L_SPACE="" L_SPATH="" L_STATE="" L_CLAIM="" L_ACTOR="" L_KIND="" L_SESSION="" L_PID=""
  L_PSTART="" L_CLAIMED="" L_RENEWED="" L_TTL="" L_WTTL="" L_LPID="" L_LPSTART="" L_RELEASED=""
  L_PREVIOUS=""
  [[ -e "$f" ]] || return 1
  { IFS= read -r line < "$f"; } 2>/dev/null || [[ -n "${line:-}" ]] || return 2
  [[ "$line" == '{"v":1,'*'}' ]] || return 2
  _anfs_lease_str state "$line" && L_STATE="$REPLY"
  _anfs_lease_str space "$line" && L_SPACE="$REPLY"
  _anfs_lease_str spacepath "$line" && L_SPATH="$REPLY"
  case "$L_STATE" in
    free)
      _anfs_lease_str released "$line" && L_RELEASED="$REPLY"
      _anfs_lease_str previous "$line" && L_PREVIOUS="$REPLY"
      return 0 ;;
    working|listening) ;;
    *) L_STATE=""; return 2 ;;
  esac
  re='"holder":\{"actor":'"$s"',"kind":"([a-z][a-z0-9-]*)","session":'"$s"',"pid":([0-9]+),"pstart":'"$s"'\}'
  [[ "$line" =~ $re ]] || { L_STATE=""; return 2; }
  _anfs_ev_unq "${BASH_REMATCH[1]}"; L_ACTOR="$REPLY"
  L_KIND="${BASH_REMATCH[3]}"
  _anfs_ev_unq "${BASH_REMATCH[4]}"; L_SESSION="$REPLY"
  L_PID="${BASH_REMATCH[6]}"
  _anfs_ev_unq "${BASH_REMATCH[7]}"; L_PSTART="$REPLY"
  re='"listener":\{"pid":([0-9]+),"pstart":'"$s"'\}'
  if [[ "$line" =~ $re ]]; then
    L_LPID="${BASH_REMATCH[1]}"
    _anfs_ev_unq "${BASH_REMATCH[2]}"; L_LPSTART="$REPLY"
  fi
  _anfs_lease_str claim "$line" && L_CLAIM="$REPLY"
  _anfs_lease_str claimed "$line" && L_CLAIMED="$REPLY"
  _anfs_lease_str renewed "$line" && L_RENEWED="$REPLY"
  _anfs_lease_num ttl "$line" && L_TTL="$REPLY"
  _anfs_lease_num work_ttl "$line" && L_WTTL="$REPLY"
  if [[ -z "$L_CLAIM" || -z "$L_RENEWED" || -z "$L_TTL" || -z "$L_WTTL" ]]; then L_STATE=""; return 2; fi
  return 0
}

# The L_* as the file's line, into REPLY
_anfs_lease_line() {
  local l
  _anfs_ev_str "$L_SPATH"
  l="{\"v\":1,\"space\":\"$L_SPACE\",\"spacepath\":$REPLY"
  if [[ "$L_STATE" == free ]]; then
    l+=",\"state\":\"free\",\"released\":\"$L_RELEASED\""
    if [[ -n "$L_PREVIOUS" ]]; then _anfs_ev_str "$L_PREVIOUS"; l+=",\"previous\":$REPLY"; fi
    REPLY="$l}"
    return 0
  fi
  l+=",\"claim\":\"$L_CLAIM\""
  _anfs_ev_str "$L_ACTOR"; l+=",\"holder\":{\"actor\":$REPLY,\"kind\":\"$L_KIND\""
  _anfs_ev_str "$L_SESSION"; l+=",\"session\":$REPLY,\"pid\":$L_PID"
  _anfs_ev_str "$L_PSTART"; l+=",\"pstart\":$REPLY}"
  l+=",\"state\":\"$L_STATE\",\"claimed\":\"$L_CLAIMED\",\"renewed\":\"$L_RENEWED\",\"ttl\":$L_TTL,\"work_ttl\":$L_WTTL"
  if [[ -n "$L_LPID" ]]; then _anfs_ev_str "$L_LPSTART"; l+=",\"listener\":{\"pid\":$L_LPID,\"pstart\":$REPLY}"; fi
  REPLY="$l}"
}

# Write the L_* to the lease file (atomic, 0600); 1 when it cannot be written
_anfs_lease_write() {
  _anfs_lease_line
  anfs_write_atomic "$_L_FILE" "$REPLY"$'\n' 600
}

# Make the space's lease directory (0700, and leases/ itself); 1 when it cannot be made
_anfs_lease_mkdir() {
  [[ -d "$_L_DIR" ]] && return 0
  { mkdir -p -m 700 -- "$ANFS_LEASES_HOME" && mkdir -p -m 700 -- "$_L_DIR"; } 2>/dev/null
}

# What the lease read last is now, into L_STATUS: listening or working (live), free, dead or
# expired (takeable); L_WHY for dead and expired: dead, reused, ttl. <now> in epoch seconds.
# With <pidcheck> false, the pid's start time is not compared (no ps: the listener's tick)
anfs_lease_status() {
  local now="$1" pidcheck="${2:-true}" ttl
  L_WHY=""
  if [[ -z "$L_STATE" || "$L_STATE" == free ]]; then L_STATUS=free; return 0; fi
  if ! anfs_pid_alive "$L_PID"; then L_STATUS=dead L_WHY=dead; return 0; fi
  if $pidcheck; then
    anfs_pid_start "$L_PID"
    if [[ "$REPLY" != "$L_PSTART" ]]; then L_STATUS=dead L_WHY=reused; return 0; fi
  fi
  ttl="$L_TTL"
  [[ "$L_STATE" != working ]] || ttl="$L_WTTL"
  _anfs_lease_epoch "$L_RENEWED"
  if (( now - REPLY > ttl )); then L_STATUS=expired L_WHY=ttl; return 0; fi
  L_STATUS="$L_STATE"
}

# Lock the lease (_L_LOCK); 1 with ANFS_LEASE_WHY
_anfs_lease_lock() {
  anfs_lock "$_L_LOCK" "${1:-200}" && return 0
  ANFS_LEASE_WHY="the lease's lock is $ANFS_LOCK_WHY"
  return 1
}

# Log a lease event into the space at <dir>; with <as> true, as the space's coordinator (actorrole)
_anfs_lease_event_log() {
  local dir="$1" as="$2"
  shift 2
  if [[ "$as" == true && -n "$L_SPATH_LOG" ]]; then
    ANFS_AS="$L_SPATH_LOG/$ANFS_LEASE_OF" anfs_event_log --at "$dir" "$@"
  else
    anfs_event_log --at "$dir" "$@"
  fi
}

# --- claim, renew, release --------------------------------------------------------------------

# Take the coordinator of the space <space id> (path <space path>, directory <space dir>) for the holder
# <kind> <session> <pid>, with <ttl> <work ttl> seconds. The claim id into REPLY.
#   0 claimed (or claimed again by the same holder: renewed, the same id, no event)
#   75 live and held by another (L_* hold the lease)
#   1 failure, with ANFS_LEASE_WHY
# Usage: anfs_lease_claim <space id> <space path> <space dir> <kind> <session> <pid> <ttl> <work ttl>
anfs_lease_claim() {
  local sid="$1" spath="$2" sdir="$3" kind="$4" session="$5" pid="$6" ttl="$7" wttl="$8"
  local now iso pstart actor from previous rc=0 old_claim="" old_actor old_renewed why
  ANFS_LEASE_WHY="" L_SPATH_LOG="$spath"
  anfs_lease_paths "$sid"
  anfs_pid_start "$pid" || { ANFS_LEASE_WHY="no process $pid"; return 1; }
  pstart="$REPLY"
  _anfs_lease_mkdir || { ANFS_LEASE_WHY="cannot make $(anfs_display "$_L_DIR")"; return 1; }
  _anfs_lease_lock || return 1
  _anfs_ev_actor; actor="$REPLY"
  _anfs_lease_now; now="$REPLY"
  _anfs_lease_iso "$now"; iso="$REPLY"
  anfs_lease_read "$_L_FILE" || rc=$?
  anfs_lease_status "$now"
  case "$L_STATUS" in
    listening|working)
      if [[ "$L_SESSION" == "$session" && "$L_PID" == "$pid" && "$L_PSTART" == "$pstart" ]]; then
        L_RENEWED="$iso" L_TTL="$ttl" L_WTTL="$wttl"
        if ! _anfs_lease_write; then
          anfs_unlock "$_L_LOCK"
          ANFS_LEASE_WHY="cannot write $(anfs_display "$_L_FILE")"
          return 1
        fi
        REPLY="$L_CLAIM"
        anfs_unlock "$_L_LOCK"
        return 0
      fi
      anfs_unlock "$_L_LOCK"
      return 75 ;;
    free) from=free; (( rc != 0 )) || from=released; previous="$L_PREVIOUS" ;;
    *) from="$L_STATUS" why="$L_WHY" previous="$L_ACTOR" old_claim="$L_CLAIM" old_actor="$L_ACTOR" old_renewed="$L_RENEWED" ;;
  esac
  (( rc != 2 )) || anfs_warn "$(anfs_display "$_L_FILE") does not parse: taken as free"

  local ms="${EPOCHREALTIME//[!0-9]/}"
  anfs_uuid7 $(( 10#$ms / 1000 ))
  L_CLAIM="$REPLY" L_SPACE="$sid" L_SPATH="$spath" L_ACTOR="$actor" L_KIND="$kind"
  L_SESSION="$session" L_PID="$pid" L_PSTART="$pstart" L_STATE=working L_CLAIMED="$iso" L_RENEWED="$iso"
  L_TTL="$ttl" L_WTTL="$wttl" L_LPID="" L_LPSTART="" L_RELEASED="" L_PREVIOUS=""
  if ! _anfs_lease_write; then
    anfs_unlock "$_L_LOCK"
    ANFS_LEASE_WHY="cannot write $(anfs_display "$_L_FILE")"
    return 1
  fi
  # The very first claim of the coordinator here: the holder starts from now
  if [[ ! -e "$_L_CURSOR" ]]; then
    ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/$sid") ANFS_EVENT_EVERY=false
    anfs_event_cursor_init "$_L_CURSOR" || anfs_warn "cannot write $(anfs_display "$_L_CURSOR"): the next listen starts from now"
  fi
  if [[ -n "$old_claim" ]]; then
    _anfs_lease_event_log "$sdir" false --severity warn lease.expired "$ANFS_LEASE_OF" claim="$old_claim" holder="$old_actor" why="$why" renewed="$old_renewed"
  fi
  local claim="$L_CLAIM"
  _anfs_lease_event_log "$sdir" true lease.claimed "$ANFS_LEASE_OF" claim="$claim" kind="$kind" session="$session" \
    pid="$pid" from="$from" ${previous:+previous="$previous"}
  anfs_unlock "$_L_LOCK"
  REPLY="$claim"
  return 0
}

# Mark the coordinator's lease alive now (with <working> true: busy, no listener, the longer TTL).
# 0 renewed; 1 the claim is not the lease's; 2 failure (ANFS_LEASE_WHY)
# Usage: anfs_lease_renew <space id> <claim> <working: true|false> [listener pid]
# With a listener pid, the renewal is that listener's: 1 also when another listener took over.
anfs_lease_renew() {
  local sid="$1" claim="$2" working="$3" lpid="${4:-}"
  ANFS_LEASE_WHY=""
  anfs_lease_paths "$sid"
  _anfs_lease_lock 50 || return 2
  if ! anfs_lease_read "$_L_FILE" || [[ "$L_STATE" == free || "$L_CLAIM" != "$claim" ]] ||
     [[ -n "$lpid" && "$L_LPID" != "$lpid" ]]; then
    anfs_unlock "$_L_LOCK"
    return 1
  fi
  _anfs_lease_now; _anfs_lease_iso "$REPLY"; L_RENEWED="$REPLY"
  if $working; then L_STATE=working L_LPID="" L_LPSTART=""; fi
  if ! _anfs_lease_write; then
    anfs_unlock "$_L_LOCK"
    ANFS_LEASE_WHY="cannot write $(anfs_display "$_L_FILE")"
    return 2
  fi
  anfs_unlock "$_L_LOCK"
}

# Give the coordinator up with <reason> (explicit, session-end, clear). 0 also when <claim> had already
# lost the lease (nothing written, no event); 1 failure (ANFS_LEASE_WHY)
# Usage: anfs_lease_release <space id> <space path> <space dir> <claim> <reason>
anfs_lease_release() {
  local sid="$1" spath="$2" sdir="$3" claim="$4" reason="$5"
  ANFS_LEASE_WHY="" L_SPATH_LOG="$spath"
  anfs_lease_paths "$sid"
  [[ -e "$_L_FILE" ]] || return 0
  _anfs_lease_lock || return 1
  if ! anfs_lease_read "$_L_FILE" || [[ "$L_STATE" == free || "$L_CLAIM" != "$claim" ]]; then
    anfs_unlock "$_L_LOCK"
    return 0
  fi
  L_PREVIOUS="$L_ACTOR" L_STATE=free
  [[ -n "$L_SPATH" ]] || L_SPATH="$spath"
  _anfs_lease_now; _anfs_lease_iso "$REPLY"; L_RELEASED="$REPLY"
  if ! _anfs_lease_write; then
    anfs_unlock "$_L_LOCK"
    ANFS_LEASE_WHY="cannot write $(anfs_display "$_L_FILE")"
    return 1
  fi
  _anfs_lease_event_log "$sdir" true lease.released "$ANFS_LEASE_OF" claim="$claim" reason="$reason"
  anfs_unlock "$_L_LOCK"
}

# --- the listener -----------------------------------------------------------------------------

# A listener of <claim> starts: under the lock, the claim checked (and its holder alive), the
# pending cursor committed (the same claim: the session that was woken has had its turn) or
# discarded (another claim: the batch is delivered again), the cursor made from now when there is
# none, and the lease marked listening with this listener (newest wins). 0; 1 the claim is not the
# lease's or its holder is gone; 2 failure (ANFS_LEASE_WHY)
# Usage: anfs_lease_listen_start <space id> <claim> <listener pid> <listener pstart>
anfs_lease_listen_start() {
  local sid="$1" claim="$2" lpid="$3" lpstart="$4" now
  ANFS_LEASE_WHY=""
  anfs_lease_paths "$sid"
  [[ -e "$_L_FILE" ]] || return 1
  _anfs_lease_lock || return 2
  _anfs_lease_now; now="$REPLY"
  if ! anfs_lease_read "$_L_FILE" || [[ "$L_STATE" == free || "$L_CLAIM" != "$claim" ]]; then
    anfs_unlock "$_L_LOCK"
    return 1
  fi
  anfs_lease_status "$now"
  if [[ "$L_STATUS" == dead ]]; then anfs_unlock "$_L_LOCK"; return 1; fi
  if [[ -e "$_L_PENDING" ]]; then
    anfs_event_cursor_read "$_L_PENDING" >/dev/null 2>&1 || true
    if [[ "$_EV_CCLAIM" == "$claim" ]]; then
      mv -f -- "$_L_PENDING" "$_L_CURSOR" 2>/dev/null || { anfs_unlock "$_L_LOCK"; ANFS_LEASE_WHY="cannot commit $(anfs_display "$_L_PENDING")"; return 2; }
    else
      rm -f -- "$_L_PENDING"
    fi
  fi
  if [[ ! -e "$_L_CURSOR" ]]; then
    ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/$sid") ANFS_EVENT_EVERY=false
    anfs_warn "$(anfs_display "$_L_CURSOR") is missing: listening from now"
    anfs_event_cursor_init "$_L_CURSOR" || { anfs_unlock "$_L_LOCK"; ANFS_LEASE_WHY="cannot write $(anfs_display "$_L_CURSOR")"; return 2; }
  fi
  _anfs_lease_iso "$now"; L_RENEWED="$REPLY"
  L_STATE=listening L_LPID="$lpid" L_LPSTART="$lpstart"
  if ! _anfs_lease_write; then
    anfs_unlock "$_L_LOCK"
    ANFS_LEASE_WHY="cannot write $(anfs_display "$_L_FILE")"
    return 2
  fi
  anfs_unlock "$_L_LOCK"
}

# A listener of <claim> ends having delivered a batch (or passed --max): the positions it reached
# into the pending cursor (with the claim), and the lease working again (woken: no listener),
# when it is still this listener's. 0; 1 the lease is no longer its own (nothing written); 2
# failure
# Usage: anfs_lease_listen_end <space id> <claim> <listener pid> [pending: true|false]
anfs_lease_listen_end() {
  local sid="$1" claim="$2" lpid="$3" pending="${4:-true}" rc=0
  anfs_lease_paths "$sid"
  _anfs_lease_lock 50 || return 2
  if ! anfs_lease_read "$_L_FILE" || [[ "$L_STATE" == free || "$L_CLAIM" != "$claim" ]]; then
    anfs_unlock "$_L_LOCK"
    return 1
  fi
  if $pending; then anfs_event_cursor_save "$_L_PENDING" "$claim" || rc=2; fi
  if [[ "$L_LPID" == "$lpid" ]]; then
    _anfs_lease_now; _anfs_lease_iso "$REPLY"; L_RENEWED="$REPLY"
    L_STATE=working L_LPID="" L_LPSTART=""
    _anfs_lease_write || rc=2
  fi
  anfs_unlock "$_L_LOCK"
  return "$rc"
}

# --- whether anfs acts in a space ------------------------------------------------------------

# Whether anfs acts for agents' sessions in space <id> (agents/06's anfs-key), for every
# harness's adapter: the space's anfs: as wsm install recorded it ($ANFS_LEASES_HOME/<id>/
# anfs.policy, enabled or none), else the machine's WSM_ANFS (wsm's setting for a space with no
# anfs: key; the environment, then wsm.local.env, then wsm.env, read by paths.sh's
# anfs_conf_value), else enabled. Anything but enabled is none. An empty id (a space with none)
# has no record: the machine's value. Plain reads, no fork (a status line calls it). 0 enabled,
# 1 none; the effective value into REPLY
# Usage: anfs_space_enabled <space id>
anfs_space_enabled() {
  REPLY=""
  [[ -z "$1" ]] || { IFS= read -r REPLY < "$ANFS_LEASES_HOME/$1/anfs.policy"; } 2>/dev/null || REPLY=""
  [[ -n "$REPLY" ]] || anfs_conf_value wsm WSM_ANFS || true
  [[ -n "$REPLY" ]] || REPLY=enabled
  [[ "$REPLY" == enabled ]] && return 0
  REPLY=none
  return 1
}
