#!/usr/bin/env bash
# anfs: callbacks — a tool tells whoever registered that something changed, without knowing them
#
# A tool INVOKES CALLBACKS by calling anfs_callback_invoke at the end of a command. A LISTENER is
# whatever registered a handler with that tool. A callback is named for its moment, <thing>.<verb>ed,
# as the event logged for the same moment is: ppm invokes package.installed and package.removed with
# the packages a run touched (anfs/psm and anfs/wsm listen, to sync skills); wsm invokes
# space.installed and space.removed with the spaces' ids. A callback is synchronous and on this
# machine; it is never sent anywhere (the event log and the bus are lib/anfs/events.sh and anfsd).
#
#   anfs_callback_register   <tool> <name> <handler> [--on <callback>...]
#                                                    add or replace <name>'s registration; with
#                                                    --on, it hears only those callbacks
#   anfs_callback_unregister <tool> <name>
#   anfs_callback_invoke     <tool> <callback> <arg>... call every listener of <tool> for <callback>;
#                                                    _ANFS_CALLBACK_FAILED: how many handlers failed,
#                                                    _ANFS_CALLBACK_FAILED_NAMES: their names
#                                                    (a tool that lets a listener stop it reads it:
#                                                    anfs upgrade's upgrade.started)
#   anfs_callback_list       [tool]                  tool, name, state, handler, callbacks (tab-separated)
#   anfs_callback_file       <tool>                  the registrations file
#
# Registrations live in $ANFS_STATE_HOME/callbacks/<tool>.yml, one file per invoking tool, keyed
# by name: `name: handler` for one that hears every callback, `name: {handler: ..., on: [...]}` for
# one with --on. They are anfs's, not the tool's, because a registration belongs to the listener:
# it lasts as long as the listener is installed, so a tool's own implode (which deletes that
# tool's state, and leaves both it and its listeners installed) must not drop it.
#
# A handler is a command line: it runs as `<handler> <callback> <arg>...`. A tool whose handlers are
# something else defines <tool>_callback_run <name> <handler> <callback> <arg>... to run one
# (ppm's are functions of the registering package's install.sh), and may define
# <tool>_callback_state <name> <handler> to say `ok` or `stale` for anfs_callback_list.
#
# Each handler runs in a subshell. One that fails is reported and the rest still run.
#
# A listener in another package registers from its install.sh, which ppm runs with this loaded:
#
#   post_install() { anfs_callback_register wsm "$_PPM_CURRENT_PACKAGE" "acme space apply --callback"; }
#   post_remove()  { anfs_callback_unregister wsm "$_PPM_CURRENT_PACKAGE"; }
#
# Requires log.sh. Functions only; written for the bash floor (5.2, see bash.sh).

# Usage: anfs_callback_file <tool>   Prints the registrations file
anfs_callback_file() {
  printf '%s/callbacks/%s.yml\n' "${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}" "$1"
}

anfs_callback_register() {
  local tool="${1:-}" name="${2:-}" handler="${3:-}" file arg
  local -a on=()
  [[ -n "$tool" && -n "$name" && -n "$handler" ]] ||
    { anfs_warn "anfs_callback_register needs <tool> <name> <handler> [--on <callback>...]"; return 1; }
  shift 3
  if [[ $# -gt 0 ]]; then
    [[ "$1" == --on ]] || { anfs_warn "anfs_callback_register: unexpected '$1' (--on <callback>...)"; return 1; }
    for arg in "$@"; do
      [[ "$arg" == --on ]] && continue
      [[ -n "$arg" && "$arg" != *[[:space:]]* ]] ||
        { anfs_warn "anfs_callback_register: '$arg' is not a callback name"; return 1; }
      on+=("$arg")
    done
    [[ ${#on[@]} -gt 0 ]] || { anfs_warn "anfs_callback_register: --on needs a callback"; return 1; }
  fi
  file=$(anfs_callback_file "$tool")
  mkdir -p "${file%/*}"
  [[ -s "$file" ]] || echo '{}' > "$file"
  if [[ ${#on[@]} -eq 0 ]]; then
    N="$name" H="$handler" yq -i '.[strenv(N)] = strenv(H)' "$file"
  else
    N="$name" H="$handler" E="${on[*]}" yq -i \
      '.[strenv(N)] = {"handler": strenv(H), "on": (strenv(E) | split(" "))} | .[strenv(N)].on style="flow"' "$file"
  fi
  anfs_debug "callbacks: $name registered with $tool: $handler${on[*]:+ (on ${on[*]})}"
}

anfs_callback_unregister() {
  local tool="${1:-}" name="${2:-}" file
  [[ -n "$tool" && -n "$name" ]] || return 0
  file=$(anfs_callback_file "$tool")
  [[ -f "$file" ]] || return 0
  N="$name" yq -i 'del(.[strenv(N)])' "$file"
  anfs_debug "callbacks: $name unregistered from $tool"
}

# A file's registrations, one per line: name, handler, its callbacks space-separated ("" for
# every one), tab-separated
_anfs_callback_entries() {
  yq -r 'to_entries | .[] | [.key,
    ((.value | select(tag == "!!map") | .handler) // .value),
    (((.value | select(tag == "!!map") | .on) // []) | join(" "))] | @tsv' "$1" 2>/dev/null
}

# The default: the handler is a command line. Returns 127 when its command is not on PATH.
_anfs_callback_run() {
  local name="$1" handler="$2"
  shift 2
  local -a words
  read -ra words <<< "$handler"
  if ! command -v -- "${words[0]:-}" >/dev/null 2>&1; then
    anfs_debug "callbacks: $name is stale: '${words[0]:-}' is not on PATH"
    return 127
  fi
  eval "$handler"' "$@"'
}

_anfs_callback_state() {
  local -a words
  read -ra words <<< "$2"
  command -v -- "${words[0]:-}" >/dev/null 2>&1 && echo ok || echo stale
}

anfs_callback_invoke() {
  local tool="${1:-}" callback="${2:-}" file name handler on invoke rc
  _ANFS_CALLBACK_FAILED=0 _ANFS_CALLBACK_FAILED_NAMES=()
  [[ -n "$tool" && -n "$callback" ]] || return 0
  shift 2
  [[ $# -gt 0 ]] || return 0
  file=$(anfs_callback_file "$tool")
  [[ -s "$file" ]] || return 0
  invoke=_anfs_callback_run
  ! declare -F "${tool}_callback_run" >/dev/null || invoke="${tool}_callback_run"

  # fd 3 keeps a handler that reads stdin from consuming the registrations
  while IFS=$'\t' read -r -u 3 name handler on; do
    [[ -n "$name" && -n "$handler" ]] || continue
    [[ -z "$on" || " $on " == *" $callback "* ]] || continue
    anfs_debug "callbacks: $tool $callback -> $name ($# arg(s)): $handler"
    rc=0
    ( "$invoke" "$name" "$handler" "$callback" "$@" ) || rc=$?
    case "$rc" in
      0) ;;
      127) [[ "$invoke" == _anfs_callback_run ]] ||
        { _ANFS_CALLBACK_FAILED=$((_ANFS_CALLBACK_FAILED + 1)); _ANFS_CALLBACK_FAILED_NAMES+=("$name"); anfs_warn "callback of $name for $tool $callback failed (exit 127)"; } ;;
      *) _ANFS_CALLBACK_FAILED=$((_ANFS_CALLBACK_FAILED + 1)); _ANFS_CALLBACK_FAILED_NAMES+=("$name"); anfs_warn "callback of $name for $tool $callback failed (exit $rc): $handler" ;;
    esac
  done 3< <(_anfs_callback_entries "$file")
  return 0
}

# Every registration, of <tool> or of every tool that has any: tool, name, state, handler, and
# the callbacks it hears, comma-separated (empty: every one)
anfs_callback_list() {
  local tool file name handler on state
  local -a tools=()
  if [[ -n "${1:-}" ]]; then
    tools=("$1")
  else
    file=$(anfs_callback_file x)
    for file in "${file%/*}"/*.yml; do
      [[ -f "$file" ]] || continue
      tool="${file##*/}"
      tools+=("${tool%.yml}")
    done
  fi
  for tool in "${tools[@]}"; do
    file=$(anfs_callback_file "$tool")
    [[ -s "$file" ]] || continue
    while IFS=$'\t' read -r name handler on; do
      [[ -n "$name" ]] || continue
      if declare -F "${tool}_callback_state" >/dev/null; then
        state=$("${tool}_callback_state" "$name" "$handler")
      else
        state=$(_anfs_callback_state "$name" "$handler")
      fi
      printf '%s\t%s\t%s\t%s\t%s\n' "$tool" "$name" "$state" "$handler" "${on// /,}"
    done < <(_anfs_callback_entries "$file")
  done
}
