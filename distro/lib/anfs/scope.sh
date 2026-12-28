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
#                         under --json or -q): ANFS_SPACE's organisation (whatever ANFS_SCOPE
#                         says, "from ANFS_SPACE"), else the directory's. 1 (REPLY "") when it
#                         does not: <all> is true (the list's --all), the command was run by
#                         another (below), or neither: no ANFS_SPACE, and ANFS_SCOPE is not
#                         directory or the current directory is in no organisation.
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
  local all="${1:-false}" from="the current directory"
  REPLY=""
  [[ "$all" != true ]] || return 1
  # a space named (ANFS_SPACE) narrows the typed command's list whatever ANFS_SCOPE says (anfs-0zvi6)
  if [[ -n "${ANFS_SPACE:-}" ]] && _anfs_active_typed && anfs_space_named "$ANFS_SPACE"; then
    REPLY="$_ANFS_ACTIVE_ORG" from=ANFS_SPACE
  else
    _anfs_scope_on || return 1
    anfs_scope_at "$PWD" || return 1
    REPLY="$ANFS_SCOPE_ORG"
  fi
  case "${ANFS_JSON:-}" in ""|0|false|no|off) ;; *) return 0 ;; esac
  case "${ANFS_QUIET:-}" in ""|0|false|no|off) ;; *) return 0 ;; esac
  printf '%s (from %s); --all for every organisation\n' "$REPLY" "$from" >&2
  return 0
}

# --- The active space (anfs-0zvi6) ----------------------------------------------------------------
#
# The active space (the consumers' glossary): the space a command acts in, one rule for every tool.
#
#   anfs_active_space [--space VALUE] [--list] [--quiet]
#       The first of:
#         1. the command line: --space VALUE (a command's SPACE argument), else the command's shared
#            --space option (cli_cmd --space: cli_dispatch puts its value in _ANFS_SPACE_OPT)
#         2. ANFS_SPACE: a space path (anfs, anfs/technical) or a space id (ten characters), never
#            a bare name; the organisation is the path's first segment
#         3. the directory: a job's worktree is its job's space (its .job.yml's space:, else its
#            organisation); else the nearest space.yml at or above it, the logical path first (a
#            source linked into a space is in that space), then the canonical; else the
#            organisation whose folder or source checkout it is in (anfs_scope_at)
#         4. none
#       On the command line a bare name (no /) is resolved from the directory as anfs_scope_name
#       walks it (a child of the space there, the space itself, a sibling, up to the organisation),
#       unless it is an organisation's name or a space id. Into REPLY and _ANFS_ACTIVE_SPACE (the
#       path), _ANFS_ACTIVE_ORG (its first segment), _ANFS_ACTIVE_SID (its space id, "" when it has
#       none), _ANFS_ACTIVE_DIR (its directory: installed, else in its source; "" for an
#       organisation with no root space) and _ANFS_ACTIVE_FROM (flag, environment, directory,
#       none). 0 when there is one; 1 when none (REPLY ""); 2 when the value named names no space
#       (_ANFS_ACTIVE_WHY says why: the caller says it, a usage error or a not-found).
#       When it came from ANFS_SPACE and the directory is another space's, one line on stderr,
#       once a run, for the command typed alone, not with -q or --quiet:
#         anfs/technical (from ANFS_SPACE; the directory is rws/technical's)
#       --list: a list's active space (ridge's rule, anfs-xt1ee): ANFS_SPACE and the directory
#       only for the command typed (ANFS_SCOPE_RUN), the directory only with ANFS_SCOPE=directory;
#       a tool another tool runs lists everything unless its command line names a space.
#   anfs_active_org [--organization ORG] [--list] [--quiet]
#       The organisation a command acts in: --organization ORG (else the command's shared
#       --organization option, _ANFS_ORG_OPT), else the active space's first segment. Into REPLY
#       and _ANFS_ACTIVE_ORG; the statuses as anfs_active_space's (2: no such organisation).
#   anfs_space_named <value>   a value as ANFS_SPACE takes one (a path or a space id) into the
#       same variables; 1 when it names no space (_ANFS_ACTIVE_WHY)
#   anfs_space_at <dir>        the directory step alone, into the same variables; 1 when none
#
# events.sh's anfs_event_space_at and anfs_event_space_named are its parts (the nearest space.yml,
# a path's space.yml); paths.sh's anfs_space_path the layout's (a directory under an organisation's
# spaces/). A tool asks these, never a walk of its own.

_ANFS_ACTIVE_SPACE="" _ANFS_ACTIVE_ORG="" _ANFS_ACTIVE_SID="" _ANFS_ACTIVE_DIR="" _ANFS_ACTIVE_FROM="" _ANFS_ACTIVE_WHY=""
_ANFS_SPACE_OPT="${_ANFS_SPACE_OPT:-}" _ANFS_ORG_OPT="${_ANFS_ORG_OPT:-}" _ANFS_ACTIVE_SAID=""

_anfs_active_reset() {
  _ANFS_ACTIVE_SPACE="" _ANFS_ACTIVE_ORG="" _ANFS_ACTIVE_SID="" _ANFS_ACTIVE_DIR="" _ANFS_ACTIVE_FROM="none" _ANFS_ACTIVE_WHY=""
}

_anfs_active_events() {
  declare -F anfs_event_space_at >/dev/null && return 0
  # shellcheck source=/dev/null
  source "${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/events.sh"
}

# Whether <org> is an organisation here: a directory under the sources or the organisations' root
_anfs_active_is_org() {
  [[ -n "$1" && "$1" != */* && "$1" != .* ]] || return 1
  [[ -d "${_ANFS_SOURCES_DIR:-/nonexistent}/$1" ]] && return 0
  anfs_root data.organizations && [[ -d "$REPLY/$1" ]]
}

# The space found by events.sh's functions (_ANFS_EV_*), as the active one, from <from>
_anfs_active_take() {
  local p="$1" from="$2"
  _ANFS_ACTIVE_SPACE="$p" _ANFS_ACTIVE_ORG="${p%%/*}" _ANFS_ACTIVE_FROM="$from"
  _ANFS_ACTIVE_SID="${_ANFS_EV_SID:-}" _ANFS_ACTIVE_DIR=""
  if [[ -n "$ANFS_EV_SFILE" ]]; then _ANFS_ACTIVE_DIR="${ANFS_EV_SFILE%/space.yml}"; fi
  anfs_space_dir "$p"
  [[ ! -d "$REPLY" ]] || _ANFS_ACTIVE_DIR="$REPLY"
  REPLY="$p"
}

# A space id's path: the installed space whose space.yml has it, into REPLY; 1 when none
_anfs_active_by_id() {
  local id="$1" org d f
  REPLY=""
  while IFS=$'\t' read -r org d; do
    while IFS= read -r f; do
      anfs_space_id_read "$f" || continue
      [[ "$REPLY" == "$id" ]] || continue
      anfs_space_path "${f%/space.yml}" && return 0
    done < <(find -L "$d" -maxdepth 6 -name space.yml 2>/dev/null)
  done < <(anfs_spaces_dirs)
  REPLY=""
  return 1
}

anfs_space_named() {
  local v="${1%/}" from="${2:-environment}"
  _anfs_active_reset
  _anfs_active_events || return 1
  if [[ -z "$v" || "$v" == /* || "$v" == *..* || "$v" == *//* ]]; then
    _ANFS_ACTIVE_WHY="'$1' is no space: a space path (anfs, anfs/technical) or a space id"
    return 1
  fi
  if [[ "$v" != */* ]] && ! _anfs_active_is_org "$v"; then
    if [[ "$v" =~ ^[a-z0-9]{10}$ ]] && _anfs_active_by_id "$v"; then
      v="$REPLY"
    else
      _ANFS_ACTIVE_WHY="'$v' names no space: a space path (anfs, anfs/technical) or a space id"
      return 1
    fi
  fi
  if anfs_event_space_named "$v"; then _anfs_active_take "$v" "$from"; return 0; fi
  # an organisation with no root space is still one
  if [[ "$v" != */* ]] && _anfs_active_is_org "$v"; then
    _ANFS_EV_SID="" ANFS_EV_SFILE=""
    _anfs_active_take "$v" "$from"
    return 0
  fi
  _ANFS_ACTIVE_WHY="'$v' names no space (wsm ls --space all)"
  return 1
}

# A job's space, for a directory in a job (organizations/<org>/jobs/<job>/...): its .job.yml's
# space:, else its organisation; into REPLY; 1 when <dir> is in no job
_anfs_active_job() {
  local d="$1" root r rest org job line sp=""
  anfs_root data.organizations || return 1
  root="$REPLY"
  for r in "$root" "$(cd -P -- "$root" 2>/dev/null && pwd -P)"; do
    [[ -n "$r" ]] || continue
    case "$d/" in
      "$r"/*/jobs/?*/*)
        rest="${d#"$r"/}" org="${rest%%/*}" rest="${rest#*/jobs/}" job="${rest%%/*}"
        if [[ -f "$r/$org/jobs/$job/.job.yml" ]]; then
          while IFS= read -r line || [[ -n "$line" ]]; do
            [[ "$line" =~ ^space:[[:space:]]*[\"\']?([^\"\'#[:space:]]+) ]] || continue
            sp="${BASH_REMATCH[1]}"; break
          done < "$r/$org/jobs/$job/.job.yml"
        fi
        REPLY="${sp:-$org}"
        return 0 ;;
    esac
  done
  return 1
}

anfs_space_at() {
  local d="${1:-$PWD}" c
  _anfs_active_reset
  _anfs_active_events || return 1
  [[ "$d" == /* ]] || d="$PWD/$d"
  d="${d%/}"
  if _anfs_active_job "${d:-/}"; then
    anfs_space_named "$REPLY" directory && return 0
    _anfs_active_reset
  fi
  # the logical path, then the canonical one
  if anfs_event_space_at "${d:-/}" && [[ -n "$_ANFS_EV_SPATH" ]]; then
    _anfs_active_take "$_ANFS_EV_SPATH" directory; return 0
  fi
  if _anfs_ev_canon "${d:-/}" && c="$REPLY" && [[ "$c" != "$d" ]] &&
     anfs_event_space_at "$c" && [[ -n "$_ANFS_EV_SPATH" ]]; then
    _anfs_active_take "$_ANFS_EV_SPATH" directory; return 0
  fi
  # a directory under an organisation's spaces/ with no space.yml at or above it: the nearest
  # space its place names (paths.sh's anfs_space_path), else its organisation
  if anfs_space_path "${d:-/}"; then
    c="$REPLY"
    while :; do
      anfs_space_named "$c" directory && return 0
      [[ "$c" == */* ]] || break
      c="${c%/*}"
    done
    _anfs_active_reset
    _ANFS_ACTIVE_SPACE="$c" _ANFS_ACTIVE_ORG="$c" _ANFS_ACTIVE_FROM=directory
    REPLY="$c"
    return 0
  fi
  # an organisation's folder or source checkout, in no space: the organisation
  if anfs_scope_at "${d:-/}"; then
    anfs_space_named "$ANFS_SCOPE_ORG" directory && return 0
  fi
  _anfs_active_reset
  REPLY=""
  return 1
}

# The command typed (scope.sh's ONLY THE COMMAND TYPED), not one another tool runs
_anfs_active_typed() { [[ -z "${ANFS_SCOPE_RUN:-}" || "$ANFS_SCOPE_RUN" == "$$" ]]; }

anfs_active_space() {
  local v="" list=false quiet=false p
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --space) v="${2:-}"; shift 2 ;;
      --list) list=true; shift ;;
      --quiet) quiet=true; shift ;;
      *) shift ;;
    esac
  done
  [[ -n "$v" ]] || v="${_ANFS_SPACE_OPT:-}"
  _anfs_active_reset
  REPLY=""
  # 1. the command line: a bare name from the directory
  if [[ -n "$v" ]]; then
    if [[ "${v%/}" != */* ]] && ! _anfs_active_is_org "${v%/}" && ! [[ "$v" =~ ^[a-z0-9]{10}$ ]]; then
      _anfs_active_bare "${v%/}" && return 0
      return 2
    fi
    anfs_space_named "$v" flag && return 0
    return 2
  fi
  # 2. the environment
  if [[ -n "${ANFS_SPACE:-}" ]] && { ! $list || _anfs_active_typed; }; then
    anfs_space_named "$ANFS_SPACE" environment || {
      _ANFS_ACTIVE_WHY="ANFS_SPACE=$ANFS_SPACE: ${_ANFS_ACTIVE_WHY#"'$ANFS_SPACE' "}"
      return 2
    }
    $quiet || _anfs_active_differs
    REPLY="$_ANFS_ACTIVE_SPACE"
    return 0
  fi
  # 3. the directory
  if ! $list || _anfs_scope_on; then
    anfs_space_at "$PWD" && return 0
  fi
  _anfs_active_reset
  REPLY=""
  return 1
}

# A bare name on the command line, against the directory (anfs_scope_name's walk, ANFS_SCOPE or not)
_anfs_active_bare() {
  local name="$1" l c
  _anfs_active_reset
  if anfs_scope_at "$PWD"; then
    anfs_scope_levels
    for l in "${ANFS_SCOPE_LEVELS[@]}"; do
      for c in "$l/$name" "$l"; do
        [[ "$c" != "$l" || "${l##*/}" == "$name" ]] || continue
        if anfs_space_named "$c" flag; then return 0; fi
      done
    done
  fi
  _anfs_active_reset
  _ANFS_ACTIVE_WHY="'$name' names no space here: a space path (anfs/technical), or run it in a space"
  return 1
}

# The line when ANFS_SPACE and the directory name different spaces (after a 0 from the environment)
_anfs_active_differs() {
  local s="$_ANFS_ACTIVE_SPACE" o="$_ANFS_ACTIVE_ORG" i="$_ANFS_ACTIVE_SID" dd="$_ANFS_ACTIVE_DIR" here
  [[ -z "$_ANFS_ACTIVE_SAID" ]] && _anfs_active_typed || return 0
  case "${ANFS_QUIET:-}" in ""|0|false|no|off) ;; *) return 0 ;; esac
  if anfs_space_at "$PWD"; then
    here="$_ANFS_ACTIVE_SPACE"
    if [[ "$here" != "$s" ]]; then
      printf '%s (from ANFS_SPACE; the directory is %s'"'"'s)\n' "$s" "$here" >&2
      _ANFS_ACTIVE_SAID=1
    fi
  fi
  _ANFS_ACTIVE_SPACE="$s" _ANFS_ACTIVE_ORG="$o" _ANFS_ACTIVE_SID="$i" _ANFS_ACTIVE_DIR="$dd"
  _ANFS_ACTIVE_FROM=environment _ANFS_ACTIVE_WHY=""
}

anfs_active_org() {
  local v="" rc=0
  local -a pass=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --organization) v="${2:-}"; shift 2 ;;
      *) pass+=("$1"); shift ;;
    esac
  done
  [[ -n "$v" ]] || v="${_ANFS_ORG_OPT:-}"
  if [[ -n "$v" ]]; then
    _anfs_active_reset
    if _anfs_active_is_org "$v"; then
      _ANFS_ACTIVE_ORG="$v" _ANFS_ACTIVE_FROM=flag REPLY="$v"
      return 0
    fi
    _ANFS_ACTIVE_WHY="'$v' is no organisation here (anfs organization list)"
    REPLY=""
    return 2
  fi
  anfs_active_space "${pass[@]}" || rc=$?
  REPLY="$_ANFS_ACTIVE_ORG"
  return "$rc"
}
