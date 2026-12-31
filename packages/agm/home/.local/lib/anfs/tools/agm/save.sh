#!/usr/bin/env bash
# agm's part of `anfs service down --save` and `anfs service up --saved` (core's
# lib/anfs/service-save.sh; anfs-r161v): package.yml meta: {save: {order: 20, run: [agm, __save]}},
# called `agm __save save|restore --json -n|-y`, its state in the file _ANFS_SERVICE_STATE (JSON:
# save writes it, restore reads it). Core names no package: it reaches this by the declaration.
# It works through agm's own commands, as a person would type them (_AGM_SAVE_AGM: the agm to run,
# a test's), so what it does is what they say.
#
#   save     refused (75, nothing changed) while a job is mid-merge: a job's worktree, or the
#            clone it is of, with a merge, a rebase or a cherry-pick under way. Then it records
#              dispatch   agm dispatch show's
#              sessions   every session of the session host (agm session list): its name, space,
#                         harness and model, and the space's directory to resume it in
#              outside    the interactive sessions outside the host: a coordinator's lease held
#                         by a harness's own session (not agm:<name>), live: its space, harness and
#                         directory
#            then pauses dispatch when it runs (agm dispatch pause, AGM_SAVE_REASON), waits for
#            the headless sessions working to end and for each host session to finish its step
#            (agm session wait --timeout), ANFS_AGM_SAVE_WAIT seconds in all; one still working:
#            dispatch put back as it was, nothing removed, 75. Then each host session is removed
#            (agm session remove -y). A session outside the host is never touched: it is said.
#   restore  each saved session started again in its directory (agm session create <harness>
#            --dir <dir> [--model <m>] --continue: the harness's continue, the directory's last
#            conversation); dispatch exactly as saved: `agm dispatch resume` only when it ran when
#            saved and the pause now is still the save's (another made since stays); then each
#            session outside the host, with the line that resumes it (cd <dir> && <command>
#            <continue words>).
# Exit 0, 75 refused, 1 failed (a row says which); -n says what it would do and changes nothing.
# Sourced by agm.

: "${ANFS_AGM_SAVE_WAIT:=600}"
: "${_AGM_SAVE_POLL:=5}"
AGM_SAVE_REASON="anfs service down --save: up --saved resumes it"

_ag_sv_agm() { ANFS_LOG=off "${_AGM_SAVE_AGM:-$_agm_self}" "$@" </dev/null; }

# The jobs mid-merge, a line each: <job> TAB <repo> TAB <what>
_ag_sv_midmerge() {
  local home org jd wt g c what d
  anfs_root data.organizations; home="$REPLY"
  for jd in "$home"/*/jobs/*/; do
    [[ -f "$jd.job.yml" ]] || continue
    for wt in "$jd"*/; do
      [[ -e "$wt.git" ]] || continue
      g=$(git -C "$wt" rev-parse --absolute-git-dir 2>/dev/null) || continue
      c=$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || c="$g"
      for d in "$g" "$c"; do
        what=""
        if [[ -d "$d/rebase-merge" || -d "$d/rebase-apply" ]]; then what="a rebase"
        elif [[ -f "$d/MERGE_HEAD" ]]; then what="a merge"
        elif [[ -f "$d/CHERRY_PICK_HEAD" ]]; then what="a cherry-pick"
        fi
        [[ -z "$what" ]] || { wt="${wt%/}"; jd="${jd%/}"; printf '%s\t%s\t%s\n' "${jd##*/}" "${wt##*/}" "$what${d:+ in $(anfs_display "${d%/.git}")}"; break; }
      done
    done
  done
}

# The live coordinators' sessions outside the host, a JSON object a line: space, harness, dir
_ag_sv_outside() {
  local f now dir
  _anfs_lease_now; now="$REPLY"
  for f in "$ANFS_LEASES_HOME"/*/coordinator.json; do
    [[ -f "$f" ]] || continue
    anfs_lease_read "$f" || continue
    anfs_lease_status "$now"
    [[ "$L_STATUS" == listening || "$L_STATUS" == working ]] || continue
    [[ -n "$L_SPATH" && -n "$L_KIND" && "$L_SESSION" != agm:* ]] || continue
    anfs_space_dir "$L_SPATH"; dir="$REPLY"
    S="$L_SPATH" H="$L_KIND" D="$dir" jq -nc '{space: env.S, harness: env.H, dir: env.D}'
  done
}

# Whether host session <name> works (agm session show's status): 0 working
_ag_sv_working() {
  local st
  st=$(_ag_sv_agm session show "$1" --json 2>/dev/null | jq -r '.status // ""' 2>/dev/null) || st=""
  [[ "$st" == running || "$st" == working ]]
}

# The headless sessions not ended, how many, into REPLY
_ag_sv_headless() {
  REPLY=$(_ag_sv_agm session list --headless --json 2>/dev/null |
    jq '[.[] | select((.state // .status // "") as $s | ($s | test("^(completed|failed|canceled|rejected)$")) | not)] | length' 2>/dev/null) || REPLY=0
  [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0
}

_ag_sv_save() {
  local f="$_ANFS_SERVICE_STATE" disp sess outside line job repo what name n rc=0 deadline left paused=false
  local -a names=()
  # a job mid-merge: refused, nothing changed
  while IFS=$'\t' read -r job repo what; do
    [[ -n "$job" ]] || continue
    anfs_change "$job" run refused "mid-merge: $repo, $what (finish it: agm job merge $job)" kind=job
    rc=75
  done < <(_ag_sv_midmerge)
  (( rc == 0 )) || return 75
  disp=$(_ag_sv_agm dispatch show --json 2>/dev/null) || disp=""
  jq -e 'type == "object"' >/dev/null 2>&1 <<< "$disp" || disp='{"status":"unknown"}'
  sess=$(_ag_sv_agm session list --json 2>/dev/null | jq -c '[.[] | select(.host != "headless")]' 2>/dev/null) || sess='[]'
  [[ -n "$sess" ]] || sess='[]'
  # each host session's directory: its space's
  local -a dirs=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    anfs_space_dir "$line"; dirs+=("$REPLY")
  done < <(jq -r '.[].space // ""' <<< "$sess")
  sess=$(jq -c --args '[to_entries[] | .value + {dir: $ARGS.positional[.key]}]' "${dirs[@]}" <<< "$sess" 2>/dev/null) || sess='[]'
  outside=$(_ag_sv_outside | jq -sc '.' 2>/dev/null) || outside='[]'
  jq -n --argjson d "$disp" --argjson s "$sess" --argjson o "$outside" \
    '{dispatch: $d, sessions: [$s[] | {session, name, space, harness, model: (.model // ""), dir}], outside: $o}' > "$f"
  mapfile -t names < <(jq -r '.[].name' <<< "$sess")
  local paused_now
  paused_now=$(jq -r '.paused | tostring' <<< "$disp")
  if [[ "$paused_now" == false ]]; then
    anfs_change dispatch.pause update - "paused for the upgrade (it runs now): up --saved resumes it" kind=dispatch
  else
    anfs_change dispatch.pause keep - "$(jq -r '.status // "unknown"' <<< "$disp"): left as it is, and so after" kind=dispatch
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    anfs_change "$(jq -r '.session' <<< "$line")" remove - "after its step; resumed by up --saved ($(jq -r '.harness' <<< "$line") in $(anfs_display "$(jq -r '.dir' <<< "$line")"))" kind=session
  done < <(jq -c '.[]' <<< "$sess")
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    anfs_change "$(jq -r '.space' <<< "$line")" skip - "an interactive $(jq -r '.harness' <<< "$line") session outside the session host: end it yourself; up --saved says how to resume it" kind=session
  done < <(jq -c '.[]' <<< "$outside")
  anfs_dry_run && return 0
  if [[ "$paused_now" == false ]]; then
    _ag_sv_agm dispatch pause --reason "$AGM_SAVE_REASON" -y >/dev/null 2>&1 || {
      anfs_change dispatch.pause update failed "agm dispatch pause failed: nothing else done" kind=dispatch; return 1; }
    paused=true
  fi
  deadline=$((SECONDS + ANFS_AGM_SAVE_WAIT))
  while :; do
    _ag_sv_headless; n="$REPLY"
    (( n > 0 )) || break
    if (( SECONDS >= deadline )); then rc=75; break; fi
    sleep "$_AGM_SAVE_POLL"
  done
  if (( rc == 0 )); then
    for name in "${names[@]}"; do
      left=$((deadline - SECONDS)); (( left > 0 )) || left=1
      _ag_sv_agm session wait "$name" --timeout "$left" >/dev/null 2>&1 || true
      _ag_sv_working "$name" || continue
      anfs_change "$name" remove refused "still working after ${ANFS_AGM_SAVE_WAIT}s (ANFS_AGM_SAVE_WAIT): nothing removed" kind=session
      rc=75
    done
  else
    anfs_change headless run refused "$n headless session(s) still working after ${ANFS_AGM_SAVE_WAIT}s (agm session ls --headless): nothing removed" kind=session
  fi
  if (( rc != 0 )); then
    ! $paused || _ag_sv_agm dispatch resume -y >/dev/null 2>&1 ||
      anfs_change dispatch.pause update failed "not resumed again: agm dispatch resume" kind=dispatch
    return "$rc"
  fi
  rc=0
  for name in "${names[@]}"; do
    if _ag_sv_agm session remove "$name" -y >/dev/null 2>&1; then
      anfs_change "$name" remove done "stopped" kind=session
    else
      anfs_change "$name" remove failed "agm session remove $name failed" kind=session; rc=1
    fi
  done
  ! $paused || anfs_change dispatch.pause update done "paused" kind=dispatch
  return "$rc"
}

# The harness <name>'s command and its continue words, into AGM_SV_CMD (words; empty: none known)
_ag_sv_resume_words() {
  AGM_SV_CMD=()
  [[ -n "${AGM_HCMD+x}" ]] || _agm_harnesses true
  [[ -z "${AGM_HCMD[$1]:-}" ]] || AGM_SV_CMD=("${AGM_HCMD[$1]}")
  _agm_harness_words "$1" start.continue
  AGM_SV_CMD+=("${REPLY_WORDS[@]}")
}

_ag_sv_restore() {
  local f="$_ANFS_SERVICE_STATE" line h dir model space s rc=0 was now reason q w
  [[ -s "$f" ]] || { anfs_note "agm: nothing saved"; return 0; }
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    s=$(jq -r '.session // .name' <<< "$line") h=$(jq -r '.harness // ""' <<< "$line")
    dir=$(jq -r '.dir // ""' <<< "$line") model=$(jq -r '.model // ""' <<< "$line")
    space=$(jq -r '.space // ""' <<< "$line")
    # its space named (pigeon, anfs-0zvi6): never the ANFS_SPACE this run has, which beats --dir
    local -a m=()
    [[ -z "$space" ]] || m=(--space "$space")
    [[ -z "$model" ]] || m+=(--model "$model")
    if anfs_dry_run; then
      anfs_change "$s" create plan "agm session create $h --dir $(anfs_display "$dir")${space:+ --space $space}${model:+ --model $model} --continue" kind=session
      continue
    fi
    if [[ -z "$h" || ! -d "$dir" ]]; then
      anfs_change "$s" create failed "cannot be resumed: ${h:-no harness}, ${dir:-no directory} (agm session create)" kind=session; rc=1; continue
    fi
    if _ag_sv_agm session create "$h" --dir "$dir" "${m[@]}" --continue -y >/dev/null 2>&1; then
      anfs_change "$s" create done "$h in $(anfs_display "$dir"), its last conversation" kind=session
    else
      anfs_change "$s" create failed "agm session create $h --dir $(anfs_display "$dir") --continue failed" kind=session; rc=1
    fi
  done < <(jq -c '.sessions[]?' "$f")
  was=$(jq -r '.dispatch.paused | tostring' "$f")
  if [[ "$was" == false ]]; then
    now=$(_ag_sv_agm dispatch show --json 2>/dev/null) || now='{}'
    reason=$(jq -r '.reason // ""' <<< "$now" 2>/dev/null) || reason=""
    if [[ "$(jq -r '.paused | tostring' <<< "$now" 2>/dev/null)" == false ]]; then
      anfs_change dispatch.pause keep - "running, as saved" kind=dispatch
    elif [[ "$reason" != "$AGM_SAVE_REASON" ]]; then
      anfs_change dispatch.pause keep - "paused since by another (${reason:-no reason}): left paused" kind=dispatch
    elif anfs_dry_run; then
      anfs_change dispatch.pause update plan "resumed: it ran when saved (agm dispatch resume)" kind=dispatch
    elif _ag_sv_agm dispatch resume -y >/dev/null 2>&1; then
      anfs_change dispatch.pause update done "resumed: it ran when saved" kind=dispatch
    else
      anfs_change dispatch.pause update failed "agm dispatch resume failed" kind=dispatch; rc=1
    fi
  else
    anfs_change dispatch.pause keep - "$(jq -r '.dispatch.status // "unknown"' "$f"), as saved: left as it is" kind=dispatch
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    space=$(jq -r '.space' <<< "$line") h=$(jq -r '.harness' <<< "$line") dir=$(jq -r '.dir' <<< "$line")
    _ag_sv_resume_words "$h"
    q=""
    for w in "${AGM_SV_CMD[@]}"; do q+=" $(printf '%q' "$w")"; done
    [[ -n "$q" ]] || q=" $h"
    anfs_change "$space" skip - "outside the session host, yours to resume: cd $(printf '%q' "$dir") &&$q" kind=session
  done < <(jq -c '.outside[]?' "$f")
  return "$rc"
}

cmd___save() {
  local phase="${1:-}" a
  (( $# )) && shift
  _ANFS_DRY_RUN=false
  for a in "$@"; do
    case "$a" in
      -n|--dry-run) _ANFS_DRY_RUN=true ;;
      -y|--yes) ;;
      *) echo "agm: usage: agm __save save|restore [-n|-y]" >&2; return 64 ;;
    esac
  done
  [[ -n "${_ANFS_SERVICE_STATE:-}" ]] || { echo "agm: __save runs under anfs service down --save and up --saved (_ANFS_SERVICE_STATE)" >&2; return 64; }
  [[ "$ANFS_AGM_SAVE_WAIT" =~ ^[0-9]+$ ]] || anfs_fail 64 "ANFS_AGM_SAVE_WAIT is seconds: $ANFS_AGM_SAVE_WAIT"
  case "$phase" in
    save) _ag_sv_save ;;
    restore) _ag_sv_restore ;;
    *) echo "agm: usage: agm __save save|restore [-n|-y]" >&2; return 64 ;;
  esac
}
