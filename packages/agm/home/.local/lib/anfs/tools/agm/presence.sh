#!/usr/bin/env bash
# agm: which agent sessions are working in a job (anfs-1v8a2, dowel), for the person's job sandbox
# (lib/anfs/tools/agm/job.sh, agm sandbox): an interactive shell entering a job turns the sandbox on only
# when no agent works there. Sourced by agm's hot path (before-edit) and by job.sh.
#
# What agm knows of an agent in a job:
#   - its lifecycle hooks (agm hook run, every harness's adapter): before-edit's path, and start's
#     directory, in a job (organizations/<org>/jobs/<job>, core's anfs_job_dir) note the session there, a file
#     each: $ANFS_AGM_STATE_HOME/presence/<job>/<actor>, one line `<actor> TAB <epoch> TAB <path>`,
#     written again at each; stop (the session's end) takes its files away, in every job, wherever
#     its directory is; agm session remove those of the session it stops. The actor is who acts
#     (ANFS_ACTOR, agm:<ANFS_AGM_SESSION_NAME> in a session agm started, else the harnesses'
#     declarations: lib/anfs/actors.sh, <kind>:<8 of its session id>)
#   - the headless sessions anfsd started for the job (their records' job, not ended): job.sh
# A noted session counts as working for ANFS_AGM_JOB_AGENT_IDLE seconds after its last note: the window
# is only for a session that died without its stop; older files are taken away when the job's are
# read. agm job remove takes the job's; agm job update's rename finds none (it refuses while one is).
#
#   _agm_presence_note <path>             note this session in the job <path> is in (nothing
#                                         when it is in none); never fails
#   _agm_presence_end [actor]             take the notes of <actor> (default: this session) away,
#                                         in every job (stop; agm session remove)
#   _agm_presence_rows <job>              its live notes, a line each: actor TAB age (s) TAB path
#   _agm_presence_remove <job>            the job's notes, all of them

# The job <path> is in (an organisation's jobs/<job>/...), into REPLY; 1 when none
_agm_presence_job() {
  local home rest
  REPLY=""
  anfs_root data.organizations
  home="${REPLY%/}"
  REPLY=""
  case "$1" in "$home"/*/jobs/*/*) ;; *) return 1 ;; esac
  rest="${1#"$home"/}"
  local org="${rest%%/*}"
  rest="${rest#*/jobs/}"
  rest="${rest%%/*}"
  [[ -n "$rest" && "$rest" != .* && -f "$home/$org/jobs/$rest/.job.yml" ]] || return 1
  REPLY="$rest"
}

# Who acts (this process's session), into REPLY
_agm_presence_actor() {
  local k
  if [[ -n "${ANFS_ACTOR:-}" ]]; then REPLY="$ANFS_ACTOR"; return 0; fi
  if [[ -n "${ANFS_AGM_SESSION_NAME:-}" ]]; then REPLY="agm:$ANFS_AGM_SESSION_NAME"; return 0; fi
  if declare -F anfs_actors_load >/dev/null || source "$_ANFS_LIB_DIR/actors.sh" 2>/dev/null; then
    anfs_actors_load 2>/dev/null || true
    for k in "${ANFS_ACTOR_KINDS[@]}"; do
      anfs_actor_of "$k" && return 0
    done
  fi
  REPLY="agent"
}

# The file of <actor> in <job>'s notes, into REPLY
_agm_presence_file() {
  local key="${2//[^A-Za-z0-9._-]/_}"
  REPLY="$ANFS_AGM_STATE_HOME/presence/$1/$key"
}

_agm_presence_note() {
  local path="$1" job actor dir
  case "$path" in /*) ;; *) path="$PWD/$path" ;; esac
  _agm_presence_job "$path" || return 0
  job="$REPLY"
  _agm_presence_actor; actor="$REPLY"
  _agm_presence_file "$job" "$actor"
  dir="${REPLY%/*}"
  { mkdir -p -- "$dir" && printf '%s\t%s\t%s\n' "$actor" "$EPOCHSECONDS" "$path" > "$REPLY.$$" && mv -f -- "$REPLY.$$" "$REPLY"; } 2>/dev/null ||
    rm -f -- "$REPLY.$$" 2>/dev/null || true
  return 0
}

_agm_presence_end() {
  local actor="${1:-}" f
  if [[ -z "$actor" ]]; then _agm_presence_actor; actor="$REPLY"; fi
  _agm_presence_file x "$actor"
  for f in "$ANFS_AGM_STATE_HOME/presence"/*/"${REPLY##*/}"; do
    [[ -f "$f" ]] || continue
    rm -f -- "$f" 2>/dev/null || true
    rmdir -- "${f%/*}" 2>/dev/null || true
  done
  return 0
}

_agm_presence_rows() {
  local job="$1" f actor at path idle="${ANFS_AGM_JOB_AGENT_IDLE:-1800}" now="${_AGM_NOW:-$EPOCHSECONDS}"
  [[ "$idle" =~ ^[0-9]+$ ]] || idle=1800
  for f in "$ANFS_AGM_STATE_HOME/presence/$job"/*; do
    [[ -f "$f" ]] || continue
    IFS=$'\t' read -r actor at path < "$f" 2>/dev/null || true
    if [[ ! "$at" =~ ^[0-9]+$ ]] || (( now - at >= idle )); then
      rm -f -- "$f" 2>/dev/null || true
      continue
    fi
    printf '%s\t%s\t%s\n' "$actor" "$(( now - at ))" "$path"
  done
  rmdir -- "$ANFS_AGM_STATE_HOME/presence/$job" 2>/dev/null || true
}

_agm_presence_remove() {
  [[ -n "$1" && "$1" != */* && "$1" != .* ]] || return 0
  rm -rf -- "${ANFS_AGM_STATE_HOME:?}/presence/$1"
}
