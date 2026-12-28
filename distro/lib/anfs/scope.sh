#!/usr/bin/env bash
# anfs: scope — the organisation (and space) a directory is in, and the lists that follow it
# (anfs-xt1ee). With ANFS_SCOPE=directory (anfs.env; default all), a list run inside an
# organisation's folder lists only that organisation's: wsm ls lgat/ for `wsm ls` in ~/spaces/lgat.
#
#   anfs_scope_at [dir]   the organisation and space <dir> (default .) is in:
#       ANFS_SCOPE_ORG    the organisation: the first segment of the directory's wsm path (events.sh's
#                         _anfs_ev_path_of, the way wsm finds a space: below the spaces' home, or a
#                         source's spaces/), else the organisation of the source checkout it is in
#                         (<sources>/<org>/<label>/..., through links too); one with a directory
#                         under the sources (<sources>/<org>), else none
#       _ANFS_SCOPE_SPACE  the nearest space at or above it (events.sh's anfs_event_space_at), its
#                         wsm path, when it is the organisation's; else ""
#       ANFS_SCOPE_SID    that space's id ("" when none)
#     1 when the directory is in no organisation (~, /tmp, ~/spaces itself)
#   anfs_scope_org <all>  the organisation a list scopes to, into REPLY, and its line on stderr
#                         ("lgat (from the current directory); --all for every organisation"; not
#                         under --json or -q). 1 (REPLY "") when it does not: ANFS_SCOPE is not
#                         directory, <all> is true (the list's --all), the command was run by
#                         another (below), or the current directory is in no organisation.
#                         A list that takes an organisation (wsm ls [spec]) calls it only when none
#                         is named: what the line names always wins over the directory.
#   anfs_scope_name <name> [<exists>]  a bare name (no /) against the directory, into REPLY.
#                         With <exists> (a function: 0 when the id it is given names something),
#                         the first that does of the walk up from the space the directory is in:
#                         a child of it (marketing in ~/spaces/anfs is anfs/marketing), the space
#                         itself when the name is its last segment (marketing in
#                         ~/spaces/anfs/marketing), a child of its parent (a sibling), and so on up
#                         to the organisation (<org>/<name>, and <org> for its own name); 3 when
#                         none does, _ANFS_SCOPE_TRIED the ids tried (", "-separated), REPLY "".
#                         Without <exists>, the first of the walk (a child of the space there).
#                         Says nothing: the caller says it (anfs_scope_note). 1 (REPLY "") when the
#                         name is not resolved: ANFS_SCOPE is not directory, the command was run by
#                         another, or the name has a / (as written, whatever the directory); 2 when
#                         it would be but the directory is in no organisation (the caller refuses
#                         it, or takes it as it always has).
#   anfs_scope_note <text>  what a bare name was taken as ("anfs/marketing (from the current
#                         directory)"), on stderr (log.sh's anfs_note), only with -v (ANFS_VERBOSE)
#                         or in a dry run (cli.sh's _ANFS_DRY_RUN, -n): a command that changes
#                         things is silent when it is done. The list's line of anfs_scope_org is
#                         not one: without it a list gives no sign it is part of one
#   anfs_scope_levels     the walk's levels, into ANFS_SCOPE_LEVELS: the space the directory is
#                         in, its parent, ... up to the organisation (after a 0 of anfs_scope_at);
#                         completion offers <name> for each id a level is, or is the parent of
#
# A subspace's folder (~/spaces/lgat/marketing/web) scopes to its organisation, not to the space:
# _ANFS_SCOPE_SPACE is there for a space-level scope later.
#
# ONLY THE COMMAND TYPED: cli_dispatch exports ANFS_SCOPE_RUN, the pid of the first tool of a run
# (anfs's forward to a tool is an exec: the same pid). A tool another tool runs (ppm list --json
# under wsm, an RPC method under anfs rpc) has another pid, and lists everything, so a program
# reading a list is never handed part of it. A program that is not a tool and reads a list from an
# organisation's folder passes --all, or ANFS_SCOPE=all in its environment.
#
# Functions only, the bash floor. Needs paths.sh (_ANFS_SOURCES_DIR, anfs_conf_value); loads
# events.sh from _ANFS_LIB_DIR when it is not loaded.

ANFS_SCOPE_ORG="" _ANFS_SCOPE_SPACE="" ANFS_SCOPE_SID=""

# The organisation of source checkout <dir> is in (its canonical form <canon>), into REPLY; 1 when none
_anfs_scope_source_org() {
  local d="$1" c="$2" root="${_ANFS_SOURCES_DIR:-}" cr s sc
  REPLY=""
  [[ -n "$root" && -d "$root" ]] || return 1
  if [[ "$d" == "$root"/*/* ]]; then REPLY="${d#"$root"/}"; REPLY="${REPLY%%/*}"; return 0; fi
  if _anfs_ev_canon "$root"; then cr="$REPLY"; else cr="$root"; fi
  REPLY=""
  if [[ -n "$c" && "$c" == "$cr"/*/* ]]; then REPLY="${c#"$cr"/}"; REPLY="${REPLY%%/*}"; return 0; fi
  # a local source: <sources>/<org>/<label> is a link to it
  [[ -n "$c" ]] || return 1
  for s in "$root"/*/*; do
    [[ -L "$s" ]] || continue
    _anfs_ev_canon "$s" || continue
    sc="$REPLY"
    if [[ "$c" == "$sc" || "$c" == "$sc"/* ]]; then
      REPLY="${s#"$root"/}"; REPLY="${REPLY%%/*}"
      return 0
    fi
  done
  return 1
}

anfs_scope_at() {
  local d="${1:-$PWD}" c org=""
  ANFS_SCOPE_ORG="" _ANFS_SCOPE_SPACE="" ANFS_SCOPE_SID=""
  [[ "$d" == /* ]] || d="$PWD/$d"
  d="${d%/}"
  if ! declare -F anfs_event_space_at >/dev/null; then
    # shellcheck source=/dev/null
    source "${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/events.sh" || return 1
  fi
  _anfs_ev_path_of "${d:-/}"
  org="${REPLY%%/*}"
  # what an organisation runs here (its jobs, machines, containers: organizations/<org>/...) is its
  if [[ -z "$org" ]] && anfs_root data.organizations; then
    case "$d/" in "$REPLY"/?*/*) org="${d#"$REPLY"/}" org="${org%%/*}" ;; esac
  fi
  if [[ -z "$org" ]]; then
    if _anfs_ev_canon "${d:-/}"; then c="$REPLY"; else c=""; fi
    _anfs_scope_source_org "$d" "$c" && org="$REPLY"
  fi
  [[ -n "$org" && "$org" != .* && -d "${_ANFS_SOURCES_DIR:-/nonexistent}/$org" ]] || return 1
  ANFS_SCOPE_ORG="$org"
  if anfs_event_space_at "${d:-/}" && [[ "$_ANFS_EV_SPATH" == "$org" || "$_ANFS_EV_SPATH" == "$org"/* ]]; then
    _ANFS_SCOPE_SPACE="$_ANFS_EV_SPATH" ANFS_SCOPE_SID="$_ANFS_EV_SID"
  fi
  return 0
}

# Whether this run follows the directory: ANFS_SCOPE=directory, and the command typed (the
# header's ONLY THE COMMAND TYPED); a value neither directory nor all is warned about, as all
_anfs_scope_on() {
  [[ -z "${ANFS_SCOPE_RUN:-}" || "$ANFS_SCOPE_RUN" == "$$" ]] || return 1
  if declare -F anfs_conf_value >/dev/null; then anfs_conf_value anfs ANFS_SCOPE || true
  else REPLY="${ANFS_SCOPE:-}"; fi
  case "${REPLY:-all}" in
    directory) REPLY=""; return 0 ;;
    all) REPLY=""; return 1 ;;
  esac
  printf '%s: ANFS_SCOPE is directory or all, not %s: taken as all\n' "${CLI_TOOL:-anfs}" "$REPLY" >&2
  REPLY=""
  return 1
}

anfs_scope_levels() {
  local l="${_ANFS_SCOPE_SPACE:-$ANFS_SCOPE_ORG}"
  ANFS_SCOPE_LEVELS=()
  [[ -n "$l" ]] || return 0
  while :; do
    ANFS_SCOPE_LEVELS+=("$l")
    [[ "$l" == */* ]] || break
    l="${l%/*}"
  done
}

anfs_scope_name() {
  local name="$1" exists="${2:-}" l c
  REPLY="" _ANFS_SCOPE_TRIED=""
  [[ -n "$name" && "$name" != */* ]] || return 1
  _anfs_scope_on || return 1
  anfs_scope_at "$PWD" || return 2
  anfs_scope_levels
  if [[ -z "$exists" ]]; then REPLY="${ANFS_SCOPE_LEVELS[0]}/$name"; return 0; fi
  for l in "${ANFS_SCOPE_LEVELS[@]}"; do
    for c in "$l/$name" "$l"; do
      [[ "$c" != "$l" || "${l##*/}" == "$name" ]] || continue
      _ANFS_SCOPE_TRIED+="${_ANFS_SCOPE_TRIED:+, }$c"
      if "$exists" "$c"; then REPLY="$c"; return 0; fi
    done
  done
  return 3
}

anfs_scope_note() {
  local v
  for v in "${ANFS_VERBOSE:-}" "${_ANFS_DRY_RUN:-}"; do
    case "$v" in ""|0|false|no|off) ;; *) anfs_note "$*"; return 0 ;; esac
  done
  return 0
}

anfs_scope_org() {
  local all="${1:-false}"
  REPLY=""
  [[ "$all" != true ]] || return 1
  _anfs_scope_on || return 1
  anfs_scope_at "$PWD" || return 1
  REPLY="$ANFS_SCOPE_ORG"
  case "${ANFS_JSON:-}" in ""|0|false|no|off) ;; *) return 0 ;; esac
  case "${ANFS_QUIET:-}" in ""|0|false|no|off) ;; *) return 0 ;; esac
  printf '%s (from the current directory); --all for every organisation\n' "$REPLY" >&2
  return 0
}
