#!/usr/bin/env bash
# anfsd's state as agm reads it (anfs-1e99h Q7). anfsd publishes its records' state in its own KV
# bucket (runtime's internal/land: summary, unhandled, run, approval and anfsd keys, each this
# host's; events REGISTRY.md), and agm's watch (agm's service, agm __watch) keeps a copy of this
# host's keys in agm's state as they change (agm __mirror): $ANFS_AGM_STATE_HOME/anfsd/<key>, the key
# without its host token (summary, unhandled, run.<id>, approval.<id>, anfsd). agm's commands read
# the copy: the last-known state, with anfsd down or the bus away, never anfsd's files (core
# AGENTS.md, "One tool keeps each kind"). What agm asks of anfsd (a headless session for an event,
# one stopped) is a key in agm's own bucket, session.create.<host>.<uuid7> and
# session.remove.<host>.<run id>, which anfsd answers with the same key in its bucket; the watch
# removes agm's key once the answer is there. A run's output stream is anfsd's command's (anfsd
# log). Sourced by agm after its libraries (log, cli, events) and dispatch.sh (_ag_kv).
#
#   _agm_ad_runs               every run as tab-separated fields, oldest first (ids sort by time):
#                              id state reason rule space harness job submitted ended held event
#                              subject space_id step cost (cost_usd, ~ before it when estimated);
#                              an empty one is -
#   _agm_ad_run_find <q>       the run's id (its id or its last 8 characters) into REPLY; 1 when
#                              none, 2 (the count into REPLY) when several
#   _agm_ad_run <id>           its record (the key's value: anfsd's run record with dir, has_log,
#                              pending, trigger, dismissed, verify_tail) into REPLY; 1 when none
#   _agm_ad_approvals          every approval as tab-separated fields, oldest first: id step state
#                              space space_id run requested terminal what; an empty one is -
#   _agm_ad_approval_find <q>  as _agm_ad_run_find
#   _agm_ad_approval <id>      its record (anfsd's approval with dir, commits, diffstat,
#                              verify_tail) into REPLY; 1 when there is none
#   _agm_ad_unhandled          the unhandled work, a line each, fields split by ANFS_US: id state
#                              reason rule space space_id event_type subject held time dismissed
#                              (0|1) outcome_detail
#   _agm_ad_summary            the summary's line into REPLY (the empty one when there is none)
#   _agm_ad_running            anfsd's pid into REPLY while anfsd says it runs (its anfsd key); 1
#   _agm_ad_ask create|remove <id> <value>
#                              the request into agm's bucket: 0; 69 (said) when the bus cannot
#                              take it
#   cmd___mirror               the copy: the bucket's keys now, then each change, until the watch
#                              ends (1)

AGM_ANFSD_DIR="$ANFS_AGM_STATE_HOME/anfsd"

# --- the copy (agm __mirror, run by agm __watch beside the session watch) -----------------------

# A key of anfsd's bucket as the copy's file name, into REPLY: the host's token taken out; 1 when
# the key is not this host's (<host>)
_agm_ad_file() {
  local k="$1" h="$2"
  if [[ "$k" == *".$h."* ]]; then REPLY="${k%%".$h."*}.${k#*".$h."}"
  elif [[ "$k" == *".$h" ]]; then REPLY="${k%".$h"}"
  else return 1
  fi
  [[ -n "$REPLY" && "$REPLY" != */* && "$REPLY" != .* ]]
}

cmd___mirror() {
  local host dir rc key f
  _ag_kv
  declare -F anfs_event_host >/dev/null || source "$_ANFS_LIB_DIR/events.sh"
  anfs_event_host; host="$REPLY"
  [[ -n "$host" ]] || anfs_fail 69 "no host name to read anfsd's keys by (ANFS_HOST)"
  dir="$AGM_ANFSD_DIR"
  mkdir -p -- "$dir" && chmod 700 "$dir"
  # what the bucket has now: a copy it lacks is gone (removed while the watch was not running)
  rc=0
  anfs_kv_keys agm anfsd || rc=$?
  (( rc != 2 )) || anfs_fail 69 "anfsd's bucket cannot be read: $ANFS_KV_ERR"
  local -A have=()
  for key in "${ANFS_KV_KEYS[@]}"; do _agm_ad_file "$key" "$host" && have[$REPLY]=1; done
  for f in "$dir"/*; do
    [[ -f "$f" && -z "${have[${f##*/}]:-}" ]] || continue
    rm -f -- "$f"
  done
  AGM_AD_HOST="$host"
  anfs_kv_watch agm anfsd _agm_ad_kept || true
  anfs_warn "agm __mirror: $ANFS_KV_ERR"
  return 1
}

# One change of anfsd's bucket in the copy: <op> (PUT, DEL) <key> <value>
_agm_ad_kept() {
  local f
  _agm_ad_file "$2" "$AGM_AD_HOST" || return 0
  f="$AGM_ANFSD_DIR/$REPLY"
  case "$1" in
    PUT)
      printf '%s\n' "$3" > "$f.$$.tmp" && mv -f -- "$f.$$.tmp" "$f"
      # anfsd's answer to agm's request: agm's key goes (anfsd then removes its answer)
      case "$REPLY" in session.create.*|session.remove.*) anfs_kv_del agm "$2" || true ;; esac ;;
    DEL) rm -f -- "$f" ;;
  esac
  return 0
}

# --- reading the copy ----------------------------------------------------------------------------

# The copy's files of a kind (run, approval), oldest first, into AGM_AD_FILES
_agm_ad_files() {
  local f
  AGM_AD_FILES=()
  for f in "$AGM_ANFSD_DIR/$1".*; do [[ -f "$f" && "$f" != *.tmp ]] && AGM_AD_FILES+=("$f"); done
  return 0
}

_agm_ad_runs() {
  _agm_ad_files run
  (( ${#AGM_AD_FILES[@]} )) || return 0
  yq -p json -o tsv '[.id, .state, (.reason // "" | sub("^$"; "-")), .route, .space, .harness,
    (.job // "" | sub("^$"; "-")), .submitted, (.ended // "" | sub("^$"; "-")), (.held // "" | sub("^$"; "-")),
    (.event // "" | sub("^$"; "-")), (.subject // "" | sub("^$"; "-")), (.space_id // "" | sub("^$"; "-")),
    (.step // "" | sub("^$"; "-")),
    ((select(.cost_usd > 0) | (.cost_estimated // false | tostring | sub("true"; "~") | sub("false"; "")) + (.cost_usd | tostring)) // "-")]' \
    "${AGM_AD_FILES[@]}" | LC_ALL=C sort
}

# <kind> <q>: the one record of the kind whose id is q or ends with it, into REPLY
_agm_ad_find() {
  local kind="$1" q="$2" f id
  local -a found=()
  for f in "$AGM_ANFSD_DIR/$kind".*"$q"; do
    [[ -f "$f" && "$f" != *.tmp ]] || continue
    id="${f##*/}"; found+=("${id#"$kind."}")
  done
  case "${#found[@]}" in
    1) REPLY="${found[0]}" ;;
    0) REPLY=""; return 1 ;;
    *) REPLY="${#found[@]}"; return 2 ;;
  esac
}
_agm_ad_run_find() { _agm_ad_find run "$1"; }
_agm_ad_approval_find() { _agm_ad_find approval "$1"; }

# <kind> <id>: the record into REPLY; 1 when there is none
_agm_ad_read() {
  REPLY=""
  [[ -n "$2" && "$2" != */* && "$2" != .* ]] || return 1
  { IFS= read -r REPLY < "$AGM_ANFSD_DIR/$1.$2"; } 2>/dev/null || return 1
  [[ -n "$REPLY" ]]
}
_agm_ad_run() { _agm_ad_read run "$1"; }
_agm_ad_approval() { _agm_ad_read approval "$1"; }

_agm_ad_approvals() {
  local id step state space sid run req term merged pkgs pushed now what
  _agm_ad_files approval
  (( ${#AGM_AD_FILES[@]} )) || return 0
  while IFS=$'\t' read -r id step state space sid run req term merged pkgs pushed now; do
    case "$step" in
      merge)   what="$merged" ;;
      install) what="$pkgs" ;;
      push)    what="$pushed" ;;
      policy)  what="anfsd.approvals: $now" ;;
      *)       what=- ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$step" "$state" "$space" "$sid" "$run" "$req" "$term" "$what"
  done < <(yq -p json -o tsv '[.id, .step, .state, .space, (.space_id // ""), (.run // ""), .requested, (.terminal // false | tostring),
    ([(.repos // [])[] | .name + " +" + (.commits | tostring)] | join(", ")), ((.packages // []) | join(", ")),
    ([(.repos // [])[] | .name + ": " + (.remote // "")] | join(", ")), (.now // "")] | map(. // "" | tostring | sub("^$"; "-"))' \
    "${AGM_AD_FILES[@]}" | LC_ALL=C sort)
}

_agm_ad_unhandled() {
  local line id dis
  local -a files=()
  local -A dismissed=()
  { IFS= read -r line < "$AGM_ANFSD_DIR/unhandled"; } 2>/dev/null || return 0
  while IFS=$'\t' read -r id dis; do
    [[ -n "$id" && -f "$AGM_ANFSD_DIR/run.$id" ]] || continue
    files+=("$AGM_ANFSD_DIR/run.$id")
    dismissed[$id]="$dis"
  done < <(yq -p json -o tsv '(.runs // [])[] | [.id, (.dismissed // false | tostring)]' <<< "$line")
  (( ${#files[@]} )) || return 0
  local state reason rule space sid etype subj held at odet
  while IFS=$'\t' read -r id state reason rule space sid etype subj held at odet; do
    [[ "${dismissed[$id]:-}" == true ]] && dis=1 || dis=0
    printf '%s\n' "$id$ANFS_US$state$ANFS_US$reason$ANFS_US$rule$ANFS_US$space$ANFS_US$sid$ANFS_US$etype$ANFS_US$subj$ANFS_US$held$ANFS_US$at$ANFS_US$dis$ANFS_US$odet"
  done < <(yq -p json -o tsv '[.id, .state, (.reason // ""), .route, .space, (.space_id // ""), (.event_type // ""),
    (.subject // ""), (.held // ""), (if (.ended // "") == "" then .submitted else .ended end), (.outcome_detail // "")] |
    map(. // "" | tostring | sub("[\t\n]"; " ") | sub("^$"; "-"))' "${files[@]}" | LC_ALL=C sort)
}

_agm_ad_summary() {
  REPLY=""
  { IFS= read -r REPLY < "$AGM_ANFSD_DIR/summary"; } 2>/dev/null || REPLY=""
  [[ "$REPLY" == '{"v":1,'* ]] || REPLY='{"v":1,"total":0,"spaces":{}}'
}

_agm_ad_running() {
  local line
  REPLY=""
  { IFS= read -r line < "$AGM_ANFSD_DIR/anfsd"; } 2>/dev/null || return 1
  [[ "$line" =~ \"pid\":([0-9]+) ]] || return 1
  REPLY="${BASH_REMATCH[1]}"
}

_agm_ad_ask() {
  local kind="$1" id="$2" value="$3" host rc=0
  _ag_kv
  declare -F anfs_event_host >/dev/null || source "$_ANFS_LIB_DIR/events.sh"
  anfs_event_host; host="$REPLY"
  [[ -n "$host" ]] || anfs_fail 69 "no host name to key the request by (ANFS_HOST)"
  anfs_kv_put agm "session.$kind.$host.$id" "$value" || rc=$?
  (( rc == 0 )) || anfs_fail 69 "the request is not on the bus: $ANFS_KV_ERR"
  REPLY="session.$kind.$host.$id"
}
