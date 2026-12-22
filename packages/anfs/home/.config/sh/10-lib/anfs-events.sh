# anfs-events.sh — in-shell events (anfs/anfs): one package's snippet hooks into another's
# functions without either knowing the other's load order. Sourced by the bash and zsh rc, so it
# is written in what bash 5.2 and zsh share (no associative arrays). ADR anfs-001 (anfs-io/docs).
#
#   anfs_on   <event> <function>        register; idempotent; handlers run in registration order
#   anfs_off  <event> <function>        unregister
#   anfs_emit <event> [args...]         call each handler with args
#   anfs_emit --once <event> [args...]  the same, and remember the event and its args: a later
#                                       anfs_on for it calls its handler at once with those args
#   anfs_on   --list [event]            "<event> <function>" per registration
#
# Event names are <tool>.<event>: lowercase letters, digits and single dashes, one dot
# (ssh.connecting, fnox.loaded). An event ending in "ing" fires before its action: a handler that
# returns non-zero stops the remaining handlers and anfs_emit returns that status, and the tool
# decides whether that aborts the action. Any other event (…ed, …loaded) runs every handler,
# ignores their failures and returns 0.
#
# Scope: a handler is a plain function call from anfs_emit, so it runs in the scope of the
# function that emitted and can change that function's locals (ssh_opts+=(-o ...)). Each
# before-event documents the variables its handlers may change. anfs_emit's own locals are
# prefixed _anfs_ so they don't shadow them.
#
# A handler that is not a function when its event fires is skipped, with one warning on stderr
# per name: the package that registered it has a bug. Registering for a tool that is not
# installed needs no guard; its event never fires.
#
# Storage: per event, _anfs_ev_<tool>__<event> (dashes as _) holds the handler names, each
# followed by a space; _anfs_ev_once_<...> the args of a --once emit, quoted for eval;
# _anfs_ev_events the events registered for, _anfs_ev_warned the handlers warned about. They are
# set only when unset, so sourcing this file again (zsrc) keeps every registration.

: "${_anfs_ev_events=}" "${_anfs_ev_warned=}"

# Validate an event name and put its storage suffix in _anfs_key (status 2 when invalid)
_anfs_ev_check() {
  case $1 in
    *[!a-z0-9.-]* | *.*.* | -* | *- | *--* | *-.* | *.-*) ;;
    [a-z]*.[a-z]*)
      _anfs_key=${1//./__}
      _anfs_key=${_anfs_key//-/_}
      return 0
      ;;
  esac
  echo "anfs: '$1' is not an event name (<tool>.<event>: lowercase, one dot)" >&2
  return 2
}

# Validate a handler name: one word, no quoting or glob characters
_anfs_ev_fn_ok() {
  case $1 in
    '' | -* | *[!A-Za-z0-9_:.@+-]*)
      echo "anfs: '$1' is not a function name" >&2
      return 2
      ;;
  esac
}

anfs_on() {
  local _anfs_key _anfs_list _anfs_once
  if [ "${1:-}" = --list ]; then
    local _anfs_evs _anfs_ev _anfs_fn
    if [ -n "${2:-}" ]; then
      _anfs_ev_check "$2" || return
      _anfs_evs="$2 "
    else
      _anfs_evs=$_anfs_ev_events
    fi
    while [ -n "$_anfs_evs" ]; do
      _anfs_ev=${_anfs_evs%% *}
      _anfs_evs=${_anfs_evs#* }
      _anfs_ev_check "$_anfs_ev" || continue
      eval "_anfs_list=\${_anfs_ev_$_anfs_key-}"
      while [ -n "$_anfs_list" ]; do
        _anfs_fn=${_anfs_list%% *}
        _anfs_list=${_anfs_list#* }
        printf '%s %s\n' "$_anfs_ev" "$_anfs_fn"
      done
    done
    return 0
  fi
  if [ $# -ne 2 ]; then
    echo "usage: anfs_on <event> <function> | anfs_on --list [event]" >&2
    return 2
  fi
  _anfs_ev_check "$1" || return
  _anfs_ev_fn_ok "$2" || return
  eval "_anfs_list=\${_anfs_ev_$_anfs_key-}"
  case " $_anfs_list" in
    *" $2 "*) return 0 ;;
  esac
  eval "_anfs_ev_$_anfs_key=\$_anfs_list\$2' '"
  case " $_anfs_ev_events" in
    *" $1 "*) ;;
    *) _anfs_ev_events="$_anfs_ev_events$1 " ;;
  esac
  # Already emitted with --once: call the handler now, with the args it was emitted with
  eval "_anfs_once=\${_anfs_ev_once_$_anfs_key-}"
  eval "[ -n \"\${_anfs_ev_once_$_anfs_key+x}\" ]" || return 0
  local _anfs_fn=$2
  eval "set -- $_anfs_once"
  _anfs_ev_call "$_anfs_fn" "$@" || :
  return 0
}

anfs_off() {
  local _anfs_key _anfs_list
  if [ $# -ne 2 ]; then
    echo "usage: anfs_off <event> <function>" >&2
    return 2
  fi
  _anfs_ev_check "$1" || return
  _anfs_ev_fn_ok "$2" || return
  eval "_anfs_list=\" \${_anfs_ev_$_anfs_key-}\""
  _anfs_list=${_anfs_list/" $2 "/ }
  eval "_anfs_ev_$_anfs_key=\${_anfs_list# }"
}

# Call handler <fn> with args, or warn once that it is not a function and return 0
_anfs_ev_call() {
  if typeset -f "$1" >/dev/null 2>&1; then
    "$@"
    return
  fi
  case " $_anfs_ev_warned" in
    *" $1 "*) ;;
    *)
      _anfs_ev_warned="$_anfs_ev_warned$1 "
      echo "anfs: event handler '$1' is not a function (skipped)" >&2
      ;;
  esac
  return 0
}

anfs_emit() {
  local _anfs_key _anfs_list _anfs_fn _anfs_rc _anfs_once=""
  if [ "${1:-}" = --once ]; then
    _anfs_once=1
    shift
  fi
  if [ $# -lt 1 ]; then
    echo "usage: anfs_emit [--once] <event> [args...]" >&2
    return 2
  fi
  _anfs_ev_check "$1" || return
  local _anfs_ev=$1
  shift
  if [ -n "$_anfs_once" ]; then
    _anfs_once=$(printf '%q ' "$@")
    [ $# -gt 0 ] || _anfs_once=""
    eval "_anfs_ev_once_$_anfs_key=\$_anfs_once"
  fi
  # A copy: a handler that registers or unregisters changes the next emit, not this one
  eval "_anfs_list=\${_anfs_ev_$_anfs_key-}"
  while [ -n "$_anfs_list" ]; do
    _anfs_fn=${_anfs_list%% *}
    _anfs_list=${_anfs_list#* }
    _anfs_ev_call "$_anfs_fn" "$@"
    _anfs_rc=$?
    case $_anfs_ev in
      *ing) [ "$_anfs_rc" -eq 0 ] || return "$_anfs_rc" ;;
    esac
  done
  return 0
}
