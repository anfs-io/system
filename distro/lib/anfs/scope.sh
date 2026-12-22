#!/usr/bin/env bash
# anfs: scope — the organisation (and space) a directory is in, and the lists that follow it
# (anfs-xt1ee). With ANFS_SCOPE=directory (anfs.env; default all), a list run inside an
# organisation's folder lists only that organisation's: wsm ls lgat/ for `wsm ls` in ~/spaces/lgat.
#
#   anfs_scope_at [dir]   the organisation and space <dir> (default .) is in:
#       ANFS_SCOPE_ORG    the organisation: the first segment of the directory's wsm path (events.sh's
#                         _anfs_ev_path_of, the way wsm finds a space: below WSM_SPACES_HOME, or a
#                         source's spaces/), else the organisation of the source checkout it is in
#                         (<sources>/<org>/<label>/..., through links too); one with a directory
#                         under the sources (<sources>/<org>), else none
#       ANFS_SCOPE_SPACE  the nearest space at or above it (events.sh's anfs_event_space_at), its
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
#   anfs_scope_name <name>  a bare name (no /) against the directory, into REPLY: a child of the
#                         space the directory is in (ANFS_SCOPE_SPACE/<name>: marketing in
#                         ~/spaces/anfs is anfs/marketing, frontend in ~/spaces/anfs/technical
#                         anfs/technical/frontend), else of its organisation (<org>/<name>). Says
#                         nothing: the caller says what it did with it. 1 (REPLY "") when the name
#                         is not resolved: ANFS_SCOPE is not directory, the command was run by
#                         another, or the name has a / (as written, whatever the directory); 2 when
#                         it would be but the directory is in no organisation (the caller refuses
#                         it, or takes it as it always has).
#
# A sub-space's folder (~/spaces/lgat/marketing/web) scopes to its organisation, not to the space:
# ANFS_SCOPE_SPACE is there for a space-level scope later.
#
# ONLY THE COMMAND TYPED: cli_dispatch exports ANFS_SCOPE_RUN, the pid of the first tool of a run
# (anfs's forward to a tool is an exec: the same pid). A tool another tool runs (ppm list --json
# under wsm, an RPC method under anfs rpc) has another pid, and lists everything, so a program
# reading a list is never handed part of it. A program that is not a tool and reads a list from an
# organisation's folder passes --all, or ANFS_SCOPE=all in its environment.
#
# Functions only, the bash floor. Needs paths.sh (ANFS_SOURCES_HOME, anfs_conf_value); loads
# events.sh from ANFS_LIB_DIR when it is not loaded.

ANFS_SCOPE_ORG="" ANFS_SCOPE_SPACE="" ANFS_SCOPE_SID=""

# The organisation of source checkout <dir> is in (its canonical form <canon>), into REPLY; 1 when none
_anfs_scope_source_org() {
  local d="$1" c="$2" root="${ANFS_SOURCES_HOME:-}" cr s sc
  REPLY=""
  [[ -n "$root" && -d "$root" ]] || return 1
  if [[ "$d" == "$root"/*/* ]]; then REPLY="${d#"$root"/}"; REPLY="${REPLY%%/*}"; return 0; fi
  cr=$(cd -P -- "$root" 2>/dev/null && pwd -P) || cr="$root"
  if [[ -n "$c" && "$c" == "$cr"/*/* ]]; then REPLY="${c#"$cr"/}"; REPLY="${REPLY%%/*}"; return 0; fi
  # a local source: <sources>/<org>/<label> is a link to it
  [[ -n "$c" ]] || return 1
  for s in "$root"/*/*; do
    [[ -L "$s" ]] || continue
    sc=$(cd -P -- "$s" 2>/dev/null && pwd -P) || continue
    if [[ "$c" == "$sc" || "$c" == "$sc"/* ]]; then
      REPLY="${s#"$root"/}"; REPLY="${REPLY%%/*}"
      return 0
    fi
  done
  return 1
}

anfs_scope_at() {
  local d="${1:-$PWD}" c org=""
  ANFS_SCOPE_ORG="" ANFS_SCOPE_SPACE="" ANFS_SCOPE_SID=""
  [[ "$d" == /* ]] || d="$PWD/$d"
  d="${d%/}"
  if ! declare -F anfs_event_space_at >/dev/null; then
    # shellcheck source=/dev/null
    source "${ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/events.sh" || return 1
  fi
  _anfs_ev_path_of "${d:-/}"
  org="${REPLY%%/*}"
  if [[ -z "$org" ]]; then
    c=$(cd -P -- "${d:-/}" 2>/dev/null && pwd -P) || c=""
    _anfs_scope_source_org "$d" "$c" && org="$REPLY"
  fi
  [[ -n "$org" && "$org" != .* && -d "${ANFS_SOURCES_HOME:-/nonexistent}/$org" ]] || return 1
  ANFS_SCOPE_ORG="$org"
  if anfs_event_space_at "${d:-/}" && [[ "$ANFS_EV_SPATH" == "$org" || "$ANFS_EV_SPATH" == "$org"/* ]]; then
    ANFS_SCOPE_SPACE="$ANFS_EV_SPATH" ANFS_SCOPE_SID="$ANFS_EV_SID"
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

anfs_scope_name() {
  local name="$1"
  REPLY=""
  [[ -n "$name" && "$name" != */* ]] || return 1
  _anfs_scope_on || return 1
  anfs_scope_at "$PWD" || return 2
  REPLY="$ANFS_SCOPE_SPACE"
  [[ -n "$REPLY" ]] || REPLY="$ANFS_SCOPE_ORG"
  REPLY+="/$name"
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
