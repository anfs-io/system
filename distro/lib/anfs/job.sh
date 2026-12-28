#!/usr/bin/env bash
# anfs: ANFS_JOB=<job>, a job's code on live data
#
# BOOTSTRAP SET: this file must parse and run under bash 3.2, the version macOS ships. Every entry
# script sources it before bash.sh, so it runs under whatever bash started the tool.
#
# With ANFS_JOB naming a job (<jobs home>/<job>/, agm's `agm job`), a tool installed from the
# sources runs the job's copy of itself instead, against the live install's sources, settings and
# data. Every entry script's first line after `set -euo pipefail` is the preamble:
#
#   [ -z "${ANFS_JOB:-}" ] || [ ! -f "${ANFS_LIB:-$HOME/.local/lib/anfs}/job.sh" ] || . "${ANFS_LIB:-$HOME/.local/lib/anfs}/job.sh"
#
# The rules (anfs_job_handover):
#   - Only the installed copy hands over: the one run as ~/.local/bin/<tool>. A job's copy, a
#     test's copy and a checkout run by path never do, so there is no loop and no marker.
#   - The job is organizations/<org>/jobs/$ANFS_JOB (anfs_job_dir: the one organisation that has
#     it), and has a .job.yml. A missing job, or a name with a / or starting with a dot: `anfs: no
#     job <job> in <dir> (agm job list)`, exit 64.
#   - `anfs: running job <job>` on stderr, once per run: _ANFS_JOB_SAID is exported, so the tools
#     this one runs stay quiet. Said whether or not this tool has a copy: its libraries may still
#     be the job's (paths.sh).
#   - The job's copy (anfs_job_map): the link at ~/.local/bin/<tool> reads
#     .../sources/<org>/<label>/<rest> (<label> anfs for an organisation's default source); the
#     copy is <job>/<wt>/<rest>, <wt> the job's worktree of that source (agm job: the source's
#     label, kernel for anfs/kernel; the organisation's name for its default source), when the
#     job has that worktree and the file. Then exec, arguments intact. No copy: the installed
#     tool goes on.
# ANFS_JOB and ANFS_JOB_TMP_DIR come from the environment only (paths.sh's
# anfs_conf_env_only): this runs before any settings file is read.
#
# paths.sh sources this file for the functions alone (_ANFS_JOB_LOAD_ONLY=1), to map the library
# directories (anfs_lib_dir, anfs_lib_ext) and to hand over to the job's paths.sh.

# The paths register's reader (roots.sh, bash 3.2 too), for the organisations' root; paths.sh sources its own
declare -F anfs_root >/dev/null 2>&1 || . "${BASH_SOURCE[0]%/*}/roots.sh"

# A job's directory (anfs-46eb9, anfs-61j5z, anfs-384f5): organizations/<org>/jobs/<job> under the
# paths register's data.organizations root, its organisation the one that has it (a job's name is
# host-wide, as its number is), into REPLY; 1 when no organisation has it (REPLY then the
# organisations' root). Read only: nothing is made. Bash 3.2, as the rest of this file.
# Usage: anfs_job_dir <job>
anfs_job_dir() {
  if anfs_job_org "$1"; then
    local org="$REPLY"
    anfs_root data.organizations
    REPLY="$REPLY/$org/jobs/$1"
    return 0
  fi
  anfs_root data.organizations
  return 1
}

# Each organisation's jobs directory there is, one a line: <org> TAB <dir>
anfs_jobs_dirs() {
  local org d
  anfs_orgs_dirs data | while IFS='	' read -r org d; do
    [ -d "$d/jobs" ] && printf '%s\t%s\n' "$org" "$d/jobs"
  done
  return 0
}

# The job's directory into REPLY, and _ANFS_JOB_DIR when it is a job. Returns 1 when ANFS_JOB is
# not a job's name or there is no such job; REPLY is then the directory jobs are in.
anfs_job_find() {
  case "${ANFS_JOB:-}" in
    ""|*/*|.*) anfs_root data.organizations; return 1 ;;
  esac
  anfs_job_dir "$ANFS_JOB" || return 1
  [ -f "$REPLY/.job.yml" ] || { anfs_root data.organizations; return 1; }
  _ANFS_JOB_DIR="$REPLY"
  return 0
}

# Where the job's copy of an installed link would be, into REPLY: the link's text holds
# .../sources/<org>/<dir>/<rest> (relative or absolute; read once, never resolved further), and the
# copy is $_ANFS_JOB_DIR/<wt>/<rest> when the job has the worktree <wt> (<dir>; <org> for anfs). Returns 1 when the
# path is no link into the sources, or the job lacks that repo; the copy itself may not exist.
anfs_job_where() {
  local text rest wt
  REPLY=""
  [ -n "${_ANFS_JOB_DIR:-}" ] && [ -L "$1" ] || return 1
  text=$(readlink "$1") || return 1
  case "$text" in
    sources/*)   rest="${text#sources/}" ;;
    */sources/*) rest="${text#*/sources/}" ;;
    *) return 1 ;;
  esac
  case "$rest" in */*/*) ;; *) return 1 ;; esac
  # the job's worktree of sources/<org>/<dir>: <dir>, or <org> for its default source (anfs)
  wt="${rest#*/}" wt="${wt%%/*}"
  [ "$wt" != anfs ] || wt="${rest%%/*}"
  rest="${rest#*/}"
  rest="${rest#*/}"
  [ -n "$wt" ] && [ -n "$rest" ] && [ "$rest" != "$wt" ] || return 1
  [ -d "$_ANFS_JOB_DIR/$wt" ] || return 1
  REPLY="$_ANFS_JOB_DIR/$wt/$rest"
  return 0
}

# The job's copy of an installed link (a tool, a library directory, a library file), into REPLY.
# Returns 1 when there is none (no link into the sources, no such worktree, no such file in it).
# Usage: anfs_job_map <path>
anfs_job_map() {
  anfs_job_where "$1" || return 1
  [ -e "$REPLY" ] && return 0
  REPLY=""
  return 1
}

# The job's copy of a library directory, by its path (the lib/anfs a tool loaded: ANFS_LIB, or
# the one beside the anfs on PATH), into REPLY: a path in the sources, .../sources/<org>/<dir>/<rest>,
# is $_ANFS_JOB_DIR/<wt>/<rest> (<wt>: <dir>, <org> for anfs) when the job has that directory. Returns 1 otherwise (a
# library outside the sources, Homebrew's, never hands over).
_anfs_job_lib() {
  local rest wt
  REPLY=""
  [ -n "${_ANFS_JOB_DIR:-}" ] || return 1
  case "$1" in
    */sources/*) rest="${1#*/sources/}" ;;
    *) return 1 ;;
  esac
  case "$rest" in */*/*) ;; *) return 1 ;; esac
  # the job's worktree of sources/<org>/<dir>: <dir>, or <org> for its default source (anfs)
  wt="${rest#*/}" wt="${wt%%/*}"
  [ "$wt" != anfs ] || wt="${rest%%/*}"
  rest="${rest#*/}"
  rest="${rest#*/}"
  [ -n "$wt" ] && [ -n "$rest" ] && [ "$rest" != "$wt" ] || return 1
  [ -d "$_ANFS_JOB_DIR/$wt/$rest" ] || return 1
  REPLY="$_ANFS_JOB_DIR/$wt/$rest"
  return 0
}

# Run by the preamble with the tool's arguments: exec the job's copy, or return
anfs_job_handover() {
  local bin="${0%/*}" home
  if [ "$bin" != "$HOME/.local/bin" ]; then
    home=$(cd -P -- "$HOME" 2>/dev/null && pwd -P) || return 0
    [ "$bin" = "$home/.local/bin" ] || return 0
  fi
  if ! anfs_job_find; then
    case "$REPLY" in
      "$HOME")   home="~" ;;
      "$HOME"/*) home="~/${REPLY#"$HOME"/}" ;;
      *)         home="$REPLY" ;;
    esac
    echo "anfs: no job $ANFS_JOB in $home (agm job list)" >&2
    exit 64
  fi
  if [ "${_ANFS_JOB_SAID:-}" != "$ANFS_JOB" ]; then
    echo "anfs: running job $ANFS_JOB" >&2
    _ANFS_JOB_SAID="$ANFS_JOB"
    export _ANFS_JOB_SAID
  fi
  anfs_job_map "$0" || return 0
  exec "$REPLY" "$@"
}

[ -n "${_ANFS_JOB_LOAD_ONLY:-}" ] || anfs_job_handover "$@"
# A sourced file's status is the preamble's: never fail it under set -e
true
