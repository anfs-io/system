# anfs-hooks.sh — in-shell hooks (anfs/core): one package's snippet hooks into another's
# functions without either knowing the other's load order. Sourced by the bash and zsh rc, so it
# is written in what bash 5.2 and zsh share (no associative arrays). ADR anfs-001 (anfs-io/docs).
#
#   anfs_hook_add    <hook> <function>        add; idempotent; handlers run in the order added
#   anfs_hook_remove <hook> <function>        remove
#   anfs_hook_run    <hook> [args...]         call each handler with args
#   anfs_hook_run    --once <hook> [args...]  the same, and remember the hook and its args: a
#                                             later anfs_hook_add for it calls its handler at
#                                             once with those args
#   anfs_hook_add    --list [hook]            "<hook> <function>" per handler added
#
# Hook names are <tool>.<name>: lowercase letters, digits and single dashes, one dot
# (ssh.connecting, secrets.loaded). A hook ending in "ing" runs before its action: a handler that
# returns non-zero stops the remaining handlers and anfs_hook_run returns that status, and the
# tool decides whether that aborts the action. Any other hook (…ed, …loaded) runs every handler,
# ignores their failures and returns 0.
#
# Scope: a handler is a plain function call from anfs_hook_run, so it runs in the scope of the
# function that ran the hook and can change that function's locals (ssh_opts+=(-o ...)). Each
# before-hook documents the variables its handlers may change. anfs_hook_run's own locals are
# prefixed _anfs_ so they don't shadow them.
#
# A handler that is not a function when its hook runs is skipped, with one warning on stderr
# per name: the package that added it has a bug. Adding to a tool that is not installed needs
# no guard; its hook never runs.
#
# Storage: per hook, _anfs_hk_<tool>__<name> (dashes as _) holds the handler names, each
# followed by a space; _anfs_hk_once_<...> the args of a --once run, quoted for eval;
# _anfs_hk_hooks the hooks added to, _anfs_hk_warned the handlers warned about. They are set
# only when unset, so sourcing this file again (zsrc) keeps every handler.

: "${_anfs_hk_hooks=}" "${_anfs_hk_warned=}"

# Validate a hook name and put its storage suffix in _anfs_key (status 2 when invalid)
_anfs_hk_check() {
  case $1 in
    *[!a-z0-9.-]* | *.*.* | -* | *- | *--* | *-.* | *.-*) ;;
    [a-z]*.[a-z]*)
      _anfs_key=${1//./__}
      _anfs_key=${_anfs_key//-/_}
      return 0
      ;;
  esac
  echo "anfs: '$1' is not a hook name (<tool>.<name>: lowercase, one dot)" >&2
  return 2
}

# Validate a handler name: one word, no quoting or glob characters
_anfs_hk_fn_ok() {
  case $1 in
    '' | -* | *[!A-Za-z0-9_:.@+-]*)
      echo "anfs: '$1' is not a function name" >&2
      return 2
      ;;
  esac
}

anfs_hook_add() {
  local _anfs_key _anfs_list _anfs_once
  if [ "${1:-}" = --list ]; then
    local _anfs_hks _anfs_hk _anfs_fn
    if [ -n "${2:-}" ]; then
      _anfs_hk_check "$2" || return
      _anfs_hks="$2 "
    else
      _anfs_hks=$_anfs_hk_hooks
    fi
    while [ -n "$_anfs_hks" ]; do
      _anfs_hk=${_anfs_hks%% *}
      _anfs_hks=${_anfs_hks#* }
      _anfs_hk_check "$_anfs_hk" || continue
      eval "_anfs_list=\${_anfs_hk_$_anfs_key-}"
      while [ -n "$_anfs_list" ]; do
        _anfs_fn=${_anfs_list%% *}
        _anfs_list=${_anfs_list#* }
        printf '%s %s\n' "$_anfs_hk" "$_anfs_fn"
      done
    done
    return 0
  fi
  if [ $# -ne 2 ]; then
    echo "usage: anfs_hook_add <hook> <function> | anfs_hook_add --list [hook]" >&2
    return 2
  fi
  _anfs_hk_check "$1" || return
  _anfs_hk_fn_ok "$2" || return
  eval "_anfs_list=\${_anfs_hk_$_anfs_key-}"
  case " $_anfs_list" in
    *" $2 "*) return 0 ;;
  esac
  eval "_anfs_hk_$_anfs_key=\$_anfs_list\$2' '"
  case " $_anfs_hk_hooks" in
    *" $1 "*) ;;
    *) _anfs_hk_hooks="$_anfs_hk_hooks$1 " ;;
  esac
  # Already run with --once: call the handler now, with the args it was run with
  eval "_anfs_once=\${_anfs_hk_once_$_anfs_key-}"
  eval "[ -n \"\${_anfs_hk_once_$_anfs_key+x}\" ]" || return 0
  local _anfs_fn=$2
  eval "set -- $_anfs_once"
  _anfs_hk_call "$_anfs_fn" "$@" || :
  return 0
}

anfs_hook_remove() {
  local _anfs_key _anfs_list
  if [ $# -ne 2 ]; then
    echo "usage: anfs_hook_remove <hook> <function>" >&2
    return 2
  fi
  _anfs_hk_check "$1" || return
  _anfs_hk_fn_ok "$2" || return
  eval "_anfs_list=\" \${_anfs_hk_$_anfs_key-}\""
  _anfs_list=${_anfs_list/" $2 "/ }
  eval "_anfs_hk_$_anfs_key=\${_anfs_list# }"
}

# Call handler <fn> with args, or warn once that it is not a function and return 0
_anfs_hk_call() {
  if typeset -f "$1" >/dev/null 2>&1; then
    "$@"
    return
  fi
  case " $_anfs_hk_warned" in
    *" $1 "*) ;;
    *)
      _anfs_hk_warned="$_anfs_hk_warned$1 "
      echo "anfs: hook handler '$1' is not a function (skipped)" >&2
      ;;
  esac
  return 0
}

anfs_hook_run() {
  local _anfs_key _anfs_list _anfs_fn _anfs_rc _anfs_once=""
  if [ "${1:-}" = --once ]; then
    _anfs_once=1
    shift
  fi
  if [ $# -lt 1 ]; then
    echo "usage: anfs_hook_run [--once] <hook> [args...]" >&2
    return 2
  fi
  _anfs_hk_check "$1" || return
  local _anfs_hk=$1
  shift
  if [ -n "$_anfs_once" ]; then
    _anfs_once=$(printf '%q ' "$@")
    [ $# -gt 0 ] || _anfs_once=""
    eval "_anfs_hk_once_$_anfs_key=\$_anfs_once"
  fi
  # A copy: a handler that adds or removes one changes the next run, not this one
  eval "_anfs_list=\${_anfs_hk_$_anfs_key-}"
  while [ -n "$_anfs_list" ]; do
    _anfs_fn=${_anfs_list%% *}
    _anfs_list=${_anfs_list#* }
    _anfs_hk_call "$_anfs_fn" "$@"
    _anfs_rc=$?
    case $_anfs_hk in
      *ing) [ "$_anfs_rc" -eq 0 ] || return "$_anfs_rc" ;;
    esac
  done
  return 0
}
