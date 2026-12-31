# anfs: the shell's start, and its loader, the one place the band order is written (ADR anfs-001
# and its 2026-12-12 addendum). Sourced by an interactive or a login shell, not by a tool:
# portable, it parses and runs in zsh and in bash, prints nothing, and defines three functions and
# a variable. `anfs shell init <shell>` prints the lines that source it and call anfs_shell_start;
# a shell package's rc does the same when anfs cannot run. Everything a shell needs from anfs and
# its packages at its start is here or in a band's snippet, never in an rc file a package owns:
# under a package root (anfs-u2r9o) the packages' rc files are in the root, where no shell reads
# them, and the home's rc is the person's, with anfs's line in it (anfs-6pqzc).
#
#   anfs_shell_start <shell> <root>[:<root>...] [brew]
#
# the base environment, then the snippets: the four XDG base directories (the spec's defaults where
# unset or empty, a set one left alone), ANFS_CLI_SHELL (a shell variable, never exported: a child
# shell of the other kind sets its own), Homebrew's environment where the shell has none (<brew>,
# the brew anfs found, else the first of the usual prefixes'), then PATH, put first on every
# start, whatever a login shell's path_helper did (macOS runs it in every login shell, nested ones
# too, and it puts /etc/paths ahead: /bin/bash, 3.2, would win over Homebrew's): Homebrew's sbin
# and bin, the package root's bin (ANFS_PACKAGE_ROOT, when it is not the home), ~/.local/bin, the
# last first. Then anfs_shell_load over the roots. Under a bash older than 5.2 (macOS's /bin/bash)
# the environment only, no snippets: the floor (said in an interactive shell).
#
#   ensure_path <dir>
#
# <dir> first on PATH, any other occurrence taken out: a repeat (a reload) never duplicates it. A
# snippet of any band calls it as it loads (anfs/ruby's and anfs/go's 00-env files do).
#
#   anfs_shell_load <root>[:<root>...] <shell> [band...]
#
# sources, band by band, <root>/sh/<band>/*.sh (the portable tier) and then
# <root>/<shell>/<band>/*.<shell> (the shell's own tier): each file one level down, in glob order,
# nothing else of a tier. Several roots (a :-list) are read band by band, each band's files root
# by root in the list's order: the package root's .config, then ~/.config (anfs shell init). With no band: 00-env, the environment, in every shell (a login shell's
# command, ssh's, cron's need the tools on PATH: anfs-l64j), then the other bands of
# ANFS_SHELL_BANDS, in that order, in an interactive shell only (one whose $- has i). <root> is a
# directory laid out like ~/.config (where ppm links a package's home/.config/{sh,zsh,bash}); the
# root is a parameter, so the same loader reads an installed tree's snippets in place. A missing
# root, tier or band is nothing to load. Within a band, order must not matter: a file never calls,
# as it loads, a function another file of its band defines.
#
# While a snippet loads, ANFS_SHELL_ROOT is the root it is in: where its package's files are
# (~/.config, or the package root's .config), so a snippet names its package's other files from
# it, never from a layout (a framework's custom directory). ANFS_SHELL_ROOTS is the roots the last
# load read, for a reload (anfs/zsh's zsrc). Both are shell variables, never exported.
#
# The files are sourced inside this function, as a reload (zsrc, ppm's) always did: a snippet's
# variable is global unless it says local, its typeset or declare global only with -g, and its
# setopt global (the loader sets no option of its own while a snippet runs). Returns 64 for a
# shell that is neither zsh nor bash, else 0 (a snippet's own status is not the loader's).

ANFS_SHELL_BANDS="00-env 10-lib 20-tools 30-ui 80-user 90-local"

anfs_shell_load() {
  local _asl_roots="${1:-}" _asl_root _asl_rest _asl_shell="${2:-}" _asl_band _asl_tier _asl_ng _asl_f
  local -a _asl_files
  case "$_asl_shell" in zsh|bash) ;; *) echo "anfs_shell_load: zsh or bash, not '$_asl_shell'" >&2; return 64 ;; esac
  shift 2
  if [ $# -eq 0 ]; then
    # eval: the bands are words in either shell (zsh splits no unquoted variable)
    case $- in *i*) eval "set -- $ANFS_SHELL_BANDS" ;; *) set -- 00-env ;; esac
  fi
  _asl_files=()
  ANFS_SHELL_ROOTS="$_asl_roots"
  if [ -n "${ZSH_VERSION:-}" ]; then
    # (N): a pattern with no match is nothing, with no option changed (eval: bash never parses it)
    for _asl_band in "$@"; do
      _asl_rest="$_asl_roots:"
      while [ -n "$_asl_rest" ]; do
        _asl_root="${_asl_rest%%:*}" _asl_rest="${_asl_rest#*:}"
        [ -n "$_asl_root" ] || continue
        for _asl_tier in sh "$_asl_shell"; do
          eval '_asl_files+=( "$_asl_root/$_asl_tier/$_asl_band"/*."$_asl_tier"(N) )'
        done
      done
    done
  else
    _asl_ng=$(shopt -p nullglob)
    shopt -s nullglob
    for _asl_band in "$@"; do
      _asl_rest="$_asl_roots:"
      while [ -n "$_asl_rest" ]; do
        _asl_root="${_asl_rest%%:*}" _asl_rest="${_asl_rest#*:}"
        [ -n "$_asl_root" ] || continue
        for _asl_tier in sh "$_asl_shell"; do
          _asl_files+=( "$_asl_root/$_asl_tier/$_asl_band"/*."$_asl_tier" )
        done
      done
    done
    eval "$_asl_ng"
  fi
  for _asl_f in "${_asl_files[@]}"; do
    [ -f "$_asl_f" ] || continue
    # the root: the file is <root>/<tier>/<band>/<name>
    ANFS_SHELL_ROOT="${_asl_f%/*/*/*}"
    # shellcheck source=/dev/null
    . "$_asl_f"
  done
  unset ANFS_SHELL_ROOT
  return 0
}

ensure_path() {
  local _ep_path=":$PATH:"
  [ -n "${1:-}" ] || return 0
  _ep_path="${_ep_path//:$1:/:}"
  _ep_path="${_ep_path#:}"
  _ep_path="${_ep_path%:}"
  export PATH="$1${_ep_path:+:$_ep_path}"
}

anfs_shell_start() {
  local _ass_shell="${1:-}" _ass_roots="${2:-}" _ass_brew="${3:-}" _ass_p
  case "$_ass_shell" in zsh|bash) ;; *) echo "anfs_shell_start: zsh or bash, not '$_ass_shell'" >&2; return 64 ;; esac
  export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
  export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}" XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
  if [ -n "${ZSH_VERSION:-}" ]; then
    typeset -g ANFS_CLI_SHELL="$_ass_shell"
    typeset -g +x ANFS_CLI_SHELL
  else
    ANFS_CLI_SHELL="$_ass_shell"
    export -n ANFS_CLI_SHELL
  fi
  # brew shellenv forks, and all it exports but PATH survives being inherited: once a session
  if [ -z "${HOMEBREW_PREFIX:-}" ]; then
    if [ -z "$_ass_brew" ]; then
      for _ass_p in /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew; do
        [ -x "$_ass_p/bin/brew" ] && { _ass_brew="$_ass_p/bin/brew"; break; }
      done
    fi
    [ -z "$_ass_brew" ] || [ ! -x "$_ass_brew" ] || eval "$("$_ass_brew" shellenv "$_ass_shell")"
  fi
  if [ -n "${HOMEBREW_PREFIX:-}" ]; then
    [ ! -d "$HOMEBREW_PREFIX/sbin" ] || ensure_path "$HOMEBREW_PREFIX/sbin"
    [ ! -d "$HOMEBREW_PREFIX/bin" ] || ensure_path "$HOMEBREW_PREFIX/bin"
  fi
  [ -z "${ANFS_PACKAGE_ROOT:-}" ] || [ "$ANFS_PACKAGE_ROOT" = "$HOME" ] || ensure_path "$ANFS_PACKAGE_ROOT/.local/bin"
  ensure_path "$HOME/.local/bin"
  if [ -n "${BASH_VERSION:-}" ] && { [ "${BASH_VERSINFO[0]}" -lt 5 ] ||
     { [ "${BASH_VERSINFO[0]}" -eq 5 ] && [ "${BASH_VERSINFO[1]}" -lt 2 ]; }; }; then
    case $- in *i*) echo "anfs: bash $BASH_VERSION is older than 5.2, so no snippets are loaded" >&2 ;; esac
    return 0
  fi
  anfs_shell_load "$_ass_roots" "$_ass_shell"
}
