# anfs: the shell loader, the one place the band order is written (ADR anfs-001 and its
# 2026-12-12 addendum). Sourced by an interactive shell, not by a tool: portable, it parses and
# runs in zsh and in bash (5.2, the floor the rcs load snippets under), defines one function and
# one variable, and prints nothing. `anfs shell init <shell>` prints the lines that source it and
# call it; a shell package's rc may call it itself (stack's bash and zsh rcs eval that line).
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
    # shellcheck source=/dev/null
    . "$_asl_f"
  done
  return 0
}
