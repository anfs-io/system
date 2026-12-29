# anfs.sh — anfs's portable shell integration (anfs/core).
# Sourced by both the bash and the zsh rc. In 10-lib/ because it must run before any 20-tools/
# file: it drops the noglob aliases below, and defines _anfs_cd, which every tool's cd calls.

# zsh: anfs.zsh's noglob aliases (alias iso='noglob iso') would make each tool's wrapper below,
# and in the tools' own 20-tools/ files, parse as `noglob iso() {` when the rc files are sourced
# again in a running shell (zsrc, ppm install's reload): a parse error. So they go first (no
# 00-env/ or 10-lib/ file defines a tool's function), and anfs.zsh's precmd hook makes them again
# before the next prompt.
if [ -n "${ZSH_VERSION:-}" ]; then
  eval 'for _anfs_a in ${(k)aliases}; do [[ $aliases[$_anfs_a] == "noglob $_anfs_a" ]] && unalias -- $_anfs_a; done; unset _anfs_a'
fi

# Every tool's `cd` (ppm cd, pcm cd, agm job cd, dsm store cd, anfs source cd, ...) is a shell
# function, since a subshell can't change the parent's directory, and each goes through this one
# helper (anfs-glxb9):
#   _anfs_cd [-p WORDS] TOOL [ARG...]
# runs `command TOOL WORDS ARG...` (WORDS: the cd's resolver, its noun's path command, `path` by
# default: `job path`, `image path`, `path show`) and cds to the directory it prints on exit 0, or
# on exit 3 (stale: the path is still printed and the warning is already on stderr, so you can cd
# in to fix it); a file's path goes to its directory (a document's cd). Any other exit is returned
# and the directory is left alone. With no ARG it goes where the resolver with none says: the
# default is the tool's, never the shell's. In bash, the directory hooks zsh's chpwd would run
# (chpwd_functions: mise's, agm's sandbox) run at once, so `agm job cd x && cmd` runs cmd in the
# job's sandbox in bash as in zsh. It is defined before the guard below and the tools' functions
# look it up at call time, so sourcing order does not matter.
_anfs_cd() {
  local _anfs_via=path _anfs_tool _anfs_dir _anfs_rc _anfs_f
  if [ "${1:-}" = -p ]; then
    _anfs_via=$2
    shift 2
  fi
  _anfs_tool=$1
  shift
  case "$_anfs_tool $_anfs_via" in *[!A-Za-z0-9._\ -]*) echo "anfs: _anfs_cd: '$_anfs_tool $_anfs_via' is no command" >&2; return 64 ;; esac
  # eval: the resolver's words split in either shell (zsh splits no unquoted variable); checked above
  eval "_anfs_dir=\$(command \"\$_anfs_tool\" $_anfs_via \"\$@\")"
  _anfs_rc=$?
  [ "$_anfs_rc" -eq 0 ] || [ "$_anfs_rc" -eq 3 ] || return "$_anfs_rc"
  [ -n "$_anfs_dir" ] || return 1
  [ -d "$_anfs_dir" ] || [ ! -e "$_anfs_dir" ] || _anfs_dir=${_anfs_dir%/*}
  builtin cd -- "$_anfs_dir" || return
  if [ -n "${BASH_VERSION:-}" ] && [ -z "${ZSH_VERSION:-}" ]; then
    # eval: zsh never parses bash's array expansion
    eval 'for _anfs_f in "${chpwd_functions[@]}"; do "$_anfs_f"; done'
  fi
  return 0
}

# Whether "$@" after TOOL is one of TOOL's cd commands (core's shell init cached them from its
# __schema: anfs_complete, anfs-shell.sh's _anfs_cd_load, into _anfs_cds_<tool>, a line each: the
# words typed, the full words, the resolver's full words, a tab between): then it ran, through
# _anfs_cd, its status in _anfs_cd_rc, and this returns 0; else 1, nothing run. A tool's own
# function (agm's, wsm's, ppm's) calls it first:
#   agm() { if _anfs_cd_try agm "$@"; then return "$_anfs_cd_rc"; fi; ...; command agm "$@"; }
_anfs_cd_try() {
  local _anfs_t=$1 _anfs_l _anfs_rest _anfs_w _anfs_typed _anfs_full _anfs_via _anfs_nl='
' _anfs_tab='	'
  shift
  _anfs_cd_rc=0
  case "$_anfs_t" in ""|*[!A-Za-z0-9_-]*) return 1 ;; esac
  _anfs_w=${_anfs_t//-/_}
  eval "_anfs_rest=\${_anfs_cds_$_anfs_w:-}"
  [ -n "$_anfs_rest" ] || return 1
  _anfs_rest="$_anfs_rest$_anfs_nl"
  while [ -n "$_anfs_rest" ]; do
    _anfs_l=${_anfs_rest%%"$_anfs_nl"*}
    _anfs_rest=${_anfs_rest#*"$_anfs_nl"}
    [ -n "$_anfs_l" ] || continue
    _anfs_typed=${_anfs_l%%"$_anfs_tab"*}
    _anfs_l=${_anfs_l#*"$_anfs_tab"}
    _anfs_full=${_anfs_l%%"$_anfs_tab"*}
    _anfs_via=${_anfs_l#*"$_anfs_tab"}
    for _anfs_w in "$_anfs_typed" "$_anfs_full"; do
      [ -n "$_anfs_w" ] || continue
      _anfs_cd_words "$_anfs_w" "$@" || continue
      shift "$_anfs_cd_n"
      _anfs_cd -p "$_anfs_via" "$_anfs_t" "$@"
      _anfs_cd_rc=$?
      return 0
    done
  done
  return 1
}

# Whether the words of <cd> ("job cd") begin "$@": their count in _anfs_cd_n, else 1
_anfs_cd_words() {
  local _anfs_want=$1 _anfs_x
  shift
  _anfs_cd_n=0
  _anfs_want="$_anfs_want "
  while [ -n "$_anfs_want" ]; do
    _anfs_x=${_anfs_want%% *}
    _anfs_want=${_anfs_want#* }
    [ $# -gt 0 ] && [ "$1" = "$_anfs_x" ] || return 1
    shift
    _anfs_cd_n=$((_anfs_cd_n + 1))
  done
  return 0
}

command -v anfs >/dev/null 2>&1 || return 0

# anfs installs packages too (anfs source install <source>; stm install <stack>, stm's own wrapper), and a source
# update can bring new shell files, so both reload the shell like ppm install does. _ppm_shell_reload is anfs/ppm's (sh/20-tools/ppm.sh).
# `anfs <resource> ...` is the tool's line, through the tool's own shell function when it has one
# (each one's cd, and ppm's reload); a tool that is not installed goes to anfs, which says so.
# anfs's own cd's (source cd, organization cd, path cd: _anfs_cd_try, from its __schema) go where
# their path says; `anfs <name> cd` where `anfs <name> path` says (a package's anfs-<name>).
anfs() {
  local _anfs_tool=""
  case "${1:-}" in
    package) _anfs_tool=ppm ;;
    container) _anfs_tool=pcm ;;
    machine) _anfs_tool=pmm ;;
    skill) _anfs_tool=psm ;;
    space) _anfs_tool=wsm ;;
    stack) _anfs_tool=stm ;;
    iso) _anfs_tool=iso ;;
  esac
  if [ -n "$_anfs_tool" ] && command -v "$_anfs_tool" >/dev/null 2>&1; then
    shift
    "$_anfs_tool" "$@"
    return
  fi
  if _anfs_cd_try anfs "$@"; then return "$_anfs_cd_rc"; fi
  if [ "${2:-}" = cd ] && [ -n "${1:-}" ] && { [ -x "$HOME/.local/bin/anfs-$1" ] || [ -x "${ANFS_PACKAGE_ROOT:-$HOME}/.local/bin/anfs-$1" ]; }; then
    local _anfs_name="$1"
    shift 2
    _anfs_cd -p "$_anfs_name path" anfs "$@"
    return
  fi
  command anfs "$@"
  local ret=$?
  if [ $ret -eq 0 ] && [ "${1:-}" = source ] && { [ "${2:-}" = pull ] || [ "${2:-}" = install ]; }; then
    command -v _ppm_shell_reload >/dev/null 2>&1 && _ppm_shell_reload
  fi
  return $ret
}
