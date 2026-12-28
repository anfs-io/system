# anfs-shell.sh — the helpers every package's snippet may call as it loads (anfs/core). Portable:
# bash 5.2 and zsh, sourced by both rcs, in 10-lib/ so every 20-tools/ file finds them.
#
#   anfs_complete <cmd> [args...]   cache and load <cmd>'s completion, in either shell
#   os                              macos, linux or unknown
#   load_conf <ls|pwd|rm|bat|cd|name>   the *conf helpers' body (mconf, sconf, tconf, ...)
#
# Each rc sets ANFS_CLI_SHELL (zsh or bash, not exported) before it sources any snippet.

# anfs_complete <cmd> [args...]: run `<cmd> <args...> $ANFS_CLI_SHELL` (no args: `<cmd> completion
# $ANFS_CLI_SHELL`) and keep what it prints, regenerated only when it is missing or older than the
# command, the command's ~/.local/lib/<cmd>/completion.sh, or (for an anfs tool, one in
# ~/.local/bin) lib/anfs/cli.sh, which generates its script: a completion written by last month's
# version completes last month's commands. A command not on PATH, as a file, does nothing.
#   zsh:  $_PPM_FPATH/_<cmd> (anfs/zsh puts it on fpath; compinit, after every snippet, loads it)
#   bash: $XDG_CACHE_HOME/bash/completions/<cmd>, sourced; nothing at all when <cmd> already has
#         one (`complete -p`): a reload does not source it again (varlock's declares readonly
#         variables).
# `zsrc -c <cmd>` (zsh) regenerates one by hand; in bash, remove the file.
anfs_complete() {
  [ $# -gt 0 ] || return 0
  local _ac_cmd="$1" _ac_bin="" _ac_file _ac_lib _ac_cli="" _ac_rest _ac_dir
  shift
  case "$_ac_cmd" in ""|*/*) return 0 ;; esac
  case "${ANFS_CLI_SHELL:-}" in
    zsh)
      [ -n "${_PPM_FPATH:-}" ] || return 0
      _ac_file="$_PPM_FPATH/_$_ac_cmd"
      ;;
    bash)
      complete -p "$_ac_cmd" >/dev/null 2>&1 && return 0
      _ac_file="${XDG_CACHE_HOME:-$HOME/.cache}/bash/completions/$_ac_cmd"
      ;;
    *) return 0 ;;
  esac
  # The command's file on PATH, not a function or an alias of its name (ppm's wrapper is one).
  # Walked here rather than asked of `type -P` or `whence -p`: no fork, in a loop every tool runs.
  _ac_rest="$PATH:"
  while [ -n "$_ac_rest" ]; do
    _ac_dir="${_ac_rest%%:*}"
    _ac_rest="${_ac_rest#*:}"
    if [ -f "${_ac_dir:-.}/$_ac_cmd" ] && [ -x "${_ac_dir:-.}/$_ac_cmd" ]; then
      _ac_bin="${_ac_dir:-.}/$_ac_cmd"
      break
    fi
  done
  [ -n "$_ac_bin" ] || return 0
  _ac_lib="$HOME/.local/lib/$_ac_cmd/completion.sh"
  # (a tool of the package root's: anfs shell init's ANFS_PACKAGE_ROOT)
  case "$_ac_bin" in "${ANFS_PACKAGE_ROOT:-$HOME}/.local/bin/"*) _ac_lib="${ANFS_PACKAGE_ROOT:-$HOME}/.local/lib/$_ac_cmd/completion.sh" ;; esac
  # an anfs tool (~/.local/bin's, the package root's, or the installed anfs's own beside its
  # library) completes as the library the shell loaded does (anfs shell init)
  if [ -n "${_ANFS_SHELL_LIB:-}" ]; then
    case "$_ac_bin" in "$HOME/.local/bin/"*|"${ANFS_PACKAGE_ROOT:-$HOME}/.local/bin/"*|"${_ANFS_SHELL_LIB%/lib/anfs}/bin/"*) _ac_cli="$_ANFS_SHELL_LIB/cli.sh" ;; esac
  fi
  if [ ! -s "$_ac_file" ] || [ "$_ac_bin" -nt "$_ac_file" ] ||
     { [ -e "$_ac_lib" ] && [ "$_ac_lib" -nt "$_ac_file" ]; } ||
     { [ -n "$_ac_cli" ] && [ -e "$_ac_cli" ] && [ "$_ac_cli" -nt "$_ac_file" ]; }; then
    [ $# -gt 0 ] || set -- completion
    [ -d "${_ac_file%/*}" ] || mkdir -p "${_ac_file%/*}"
    if "$_ac_bin" "$@" "$ANFS_CLI_SHELL" >"$_ac_file.tmp" 2>/dev/null </dev/null && [ -s "$_ac_file.tmp" ]; then
      mv -f "$_ac_file.tmp" "$_ac_file"
    else
      rm -f "$_ac_file.tmp"
    fi
  fi
  if [ "$ANFS_CLI_SHELL" = bash ] && [ -s "$_ac_file" ]; then
    . "$_ac_file"
  fi
  return 0
}

os() {
  case "$(uname)" in
    Darwin) echo "macos" ;;
    Linux)  echo "linux" ;;
    *)      echo "unknown" ;;
  esac
}

# The body of every <x>conf helper. The caller sets its own locals and calls this, which reads and
# sets them (dynamic scope, which bash and zsh share):
#   xconf() { local dir=$XDG_CONFIG_HOME/x file="x.conf" ext="conf"; load_conf "$@"; }
# xconf (edit $file in $dir), xconf <name> (edit <name>.<ext>, or the directory <name>),
# xconf ls [flags] [subdir] [flags], xconf pwd, xconf rm <name>, xconf bat <name>, xconf cd.
load_conf() {
  if [[ ${1:-} == "ls" ]]; then
    shift
    local flags=() target_dir="$dir"
    while [[ $# -gt 0 ]]; do
      if [[ $1 == -* ]]; then
        flags+=("$1")
      elif [[ -d "$target_dir/$1" ]]; then
        target_dir="$target_dir/$1"
        shift
        # Remaining args are treated as flags
        flags+=("$@")
        break
      fi
      shift
    done
    ls "${flags[@]}" "$target_dir"
  elif [[ ${1:-} == "pwd" ]]; then
    echo "$dir"
  elif [[ ${1:-} == "rm" ]]; then
    file="$dir/${2:-}.${ext}"
    if [[ $# -eq 2 && ( -f $file || -L $file ) ]]; then
      rm "$file"
    else
      echo "Invalid file $file"
    fi
  elif [[ ${1:-} == "bat" ]]; then
    file="$dir/${2:-}.${ext}"
    if [[ -f $file ]]; then
      bat "$file"
    else
      echo "Invalid file $file"
    fi
  elif [[ ${1:-} == "cd" ]]; then
    cd "$dir"
  else
    if [[ $# -eq 1 ]]; then
      if [[ -d "$dir/$1" || -z ${ext} ]]; then
        file="${1}"
      else
        file="${1}.${ext}"
      fi
    fi
    # Into $dir without the cd hooks (zsh's chpwd_functions, bash's cd wrapper): mise's and other
    # tools' hook-env cost ~45ms in zsh, ~30ms in bash, most of the call, to set up a subshell that only
    # runs the editor. The editor inherits this shell's environment as it is.
    # ${file:+...}: no empty argument when there is no file
    (
      if [ -n "${ZSH_VERSION-}" ]; then builtin cd -q -- "$dir"; else builtin cd -- "$dir"; fi || exit
      ${EDITOR:-vi} ${file:+"$file"}
    )
  fi
}
