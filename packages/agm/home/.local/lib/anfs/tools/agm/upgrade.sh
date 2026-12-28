#!/usr/bin/env bash
# agm's part of an upgrade (anfs-c1d9b): the anfs layer's before and after hooks of core's `anfs
# upgrade`. Core names nothing above it: it invokes its callbacks (lib/anfs/callbacks.sh, tool
# anfs), and anfs/agm's install.sh registers `agm __upgrade` for them.
#
#   __upgrade upgrade.started <run>      before the steps: dispatch paused (agm dispatch pause) unless it is
#                                        already, then a wait for the headless sessions working to end (the
#                                        count from anfsd's run records), at most
#                                        ANFS_AGM_DRAIN_TIMEOUT; still working then: exit 1, and core
#                                        stops the upgrade before it changed anything
#   __upgrade upgrade.completed|failed|rolled-back <run>
#                                        after: anfsd restarted when its binary changed and nothing
#                                        restarted it meanwhile (it was running), then agm dispatch resume,
#                                        only when the before hook made the pause: a pause the
#                                        person (or the breaker) made stays
#
# What the before hook did is $ANFS_AGM_STATE_HOME/upgrade (run, paused, anfsd, pid), which the after
# hook reads and removes. Without anfs/anfsd (no anfsd binary here: no dispatch) both hooks do
# nothing. The runs working and anfsd's pid are the bus's (anfsd's run and anfsd keys, as agm's
# watch keeps them: lib/anfs/tools/agm/anfsd.sh).
# Sourced by agm after anfsd.sh, headless.sh and dispatch.sh (_ag_records, _ag_pause_read,
# _ag_pause_write: the bus's pause).

: "${ANFS_AGM_DRAIN_TIMEOUT:=1800}"
: "${_AGM_DRAIN_POLL:=5}"

# anfsd's binary as a fingerprint (its path and mtime), into REPLY; empty when there is none
_ag_up_anfsd() {
  local lib bin m
  REPLY=""
  if ! declare -F anfs_bus_anfsd_bin >/dev/null; then
    lib="$(anfs_lib_dir anfs.d/nats)/bus.sh"
    [[ -f "$lib" ]] || return 0
    # shellcheck source=/dev/null
    source "$lib"
    ! anfs_conf_value anfsd ANFS_ANFSD_BIN || ANFS_ANFSD_BIN="$REPLY"
  fi
  anfs_bus_anfsd_bin || { REPLY=""; return 0; }
  bin="$REPLY"
  m=$(stat -f %m "$bin" 2>/dev/null || stat -c %Y "$bin" 2>/dev/null) || m=""
  REPLY="$bin@$m"
}

# How many runs are working (anfsd's run records: state working), into REPLY
_ag_up_working() {
  local id state n=0
  while IFS=$'\t' read -r id state _; do
    [[ "$state" != working ]] || n=$((n + 1))
  done < <(_ag_records 2>/dev/null)
  REPLY=$n
}

_ag_up_before() {
  local run="$1" f="$ANFS_AGM_STATE_HOME/upgrade" paused=no fp pid="" n start=$SECONDS
  [[ "$ANFS_AGM_DRAIN_TIMEOUT" =~ ^[0-9]+$ ]] || anfs_fail 64 "ANFS_AGM_DRAIN_TIMEOUT is seconds: $ANFS_AGM_DRAIN_TIMEOUT"
  _ag_up_anfsd; fp="$REPLY"
  [[ -n "$fp" ]] || return 0
  _ag_pause_read
  case "$AG_PAUSE" in
    running)
      _ag_pause_write true "${ANFS_ACTOR:-shell:${USER:-$(id -un)}}" "upgrade $run (anfs upgrade): resumed after it"
      paused=yes ;;
    unknown) anfs_info "agm: the bus cannot be asked ($_AG_PAUSE_WHY): anfsd starts no run while it cannot read it" ;;
  esac
  ! _agm_ad_running || pid="$REPLY"
  mkdir -p -- "$ANFS_AGM_STATE_HOME"
  printf 'run=%s\npaused=%s\nanfsd=%s\npid=%s\n' "$run" "$paused" "$fp" "$pid" > "$f"
  if [[ "$paused" == yes ]]; then anfs_info "agm: dispatch paused for the upgrade"
  elif [[ "$AG_PAUSE" == paused ]]; then _ag_pause_line; anfs_info "agm: dispatch was paused already ($REPLY): it stays paused after"
  elif [[ "$AG_PAUSE" != unknown ]]; then anfs_info "agm: dispatch was paused already (${_AG_PAUSE_WHY:-no pause key on the bus}): it stays paused after"
  fi
  while :; do
    _ag_up_working; n="$REPLY"
    (( n > 0 )) || break
    if (( SECONDS - start >= ANFS_AGM_DRAIN_TIMEOUT )); then
      anfs_warn "agm: $n run$( ((n == 1)) || echo s) still working after ${ANFS_AGM_DRAIN_TIMEOUT}s: the upgrade waits for none (agm session ls --headless; agm session rm)"
      return 1
    fi
    anfs_debug "agm: $n run(s) working: waiting"
    sleep "$_AGM_DRAIN_POLL"
  done
  anfs_info "agm: no run working: the upgrade may go on"
}

_ag_up_after() {
  local run="$1" f="$ANFS_AGM_STATE_HOME/upgrade" line k v paused=no fp="" pid="" was="" now
  [[ -f "$f" ]] || return 0
  while IFS= read -r line; do
    k="${line%%=*}" v="${line#*=}"
    case "$k" in run) was="$v" ;; paused) paused="$v" ;; anfsd) fp="$v" ;; pid) pid="$v" ;; esac
  done < "$f"
  [[ -z "$run" || -z "$was" || "$run" == "$was" ]] || { anfs_warn "agm: the record is of upgrade $was, not $run: left as it is"; return 0; }
  _ag_up_anfsd; now="$REPLY"
  if [[ -n "$fp" && -n "$now" && "$now" != "$fp" && -n "$pid" ]] && _agm_ad_running && [[ "$REPLY" == "$pid" ]]; then
    if "$_ANFS_DISTRO_BIN/anfs" bus restart anfsd </dev/null >/dev/null 2>&1; then anfs_info "agm: anfsd restarted (it changed)"
    else anfs_warn "agm: anfsd changed and could not be restarted: anfs bus restart anfsd"
    fi
  fi
  if [[ "$paused" == yes ]]; then
    _ag_pause_read
    [[ "$AG_PAUSE" == running ]] || _ag_pause_write false "${ANFS_ACTOR:-shell:${USER:-$(id -un)}}" ""
    anfs_info "agm: dispatch resumed"
  fi
  rm -f -- "$f"
}

cmd___upgrade() {
  case "${1:-}" in
    upgrade.started) _ag_up_before "${2:-}" ;;
    upgrade.completed|upgrade.failed|upgrade.rolled-back) _ag_up_after "${2:-}" ;;
    *) return 0 ;;
  esac
}
