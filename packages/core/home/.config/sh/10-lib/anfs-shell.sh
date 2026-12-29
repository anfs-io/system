# anfs-shell.sh — the helpers every package's snippet may call as it loads (anfs/core). Portable:
# bash 5.2 and zsh, sourced by both rcs, in 10-lib/ so every 20-tools/ file finds them.
#
#   anfs_complete <cmd> [args...]   cache and load <cmd>'s completion, in either shell, and an
#                                   anfs tool's cd commands (its function, when it has none)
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
  local _ac_cmd="$1" _ac_bin="" _ac_file="" _ac_lib _ac_cli="" _ac_rest _ac_dir
  shift
  case "$_ac_cmd" in ""|*/*) return 0 ;; esac
  case "${ANFS_CLI_SHELL:-}" in
    zsh) [ -z "${_PPM_FPATH:-}" ] || _ac_file="$_PPM_FPATH/_$_ac_cmd" ;;
    bash)
      # one already loaded is kept (its cd's are read again below)
      complete -p "$_ac_cmd" >/dev/null 2>&1 || _ac_file="${XDG_CACHE_HOME:-$HOME/.cache}/bash/completions/$_ac_cmd"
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
  [ -z "$_ac_cli" ] || _anfs_cd_load "$_ac_cmd" "$_ac_bin" "$_ac_cli"
  [ -n "$_ac_file" ] || return 0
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

# An anfs tool's cd commands (anfs-glxb9), for sh/10-lib/anfs.sh's _anfs_cd_try: read from its
# __schema (each method whose command's verb is cd: the words typed, the full words and its
# resolver's, its noun's path, else its show: a tab between), kept
# in $XDG_CACHE_HOME/anfs/shell/cd/<tool> and regenerated when it is missing or older than the
# tool, cli.sh or a file of the tool's library (~/.local/lib/anfs/tools/<tool>/*.sh, where its
# declarations may be); loaded into _anfs_cds_<tool> (- as _). When it has a cd and no function
# of its own yet, the tool gets one: a cd goes to _anfs_cd, anything else to the tool. A tool whose
# function does more (agm's sandbox, wsm's exec, ppm's reload) defines it after this, calling
# _anfs_cd_try first. Usage: _anfs_cd_load <tool> <its file> <cli.sh>
_anfs_cd_load() {
  local _acd_t=$1 _acd_bin=$2 _acd_cli=$3 _acd_file _acd_lib _acd_f _acd_stale="" _acd_v="" _acd_l _acd_nl='
'
  local -a _acd_fs
  _acd_file="${XDG_CACHE_HOME:-$HOME/.cache}/anfs/shell/cd/$_acd_t"
  _acd_lib="${_acd_bin%/bin/*}/lib/anfs/tools/$_acd_t"
  if [ ! -f "$_acd_file" ] || [ "$_acd_bin" -nt "$_acd_file" ] || [ "$_acd_cli" -nt "$_acd_file" ]; then
    _acd_stale=1
  elif [ -d "$_acd_lib" ]; then
    _acd_fs=()
    if [ -n "${ZSH_VERSION:-}" ]; then
      eval '_acd_fs=( "$_acd_lib"/*.sh(N) )'
    else
      for _acd_f in "$_acd_lib"/*.sh; do [ -e "$_acd_f" ] && _acd_fs+=("$_acd_f"); done
    fi
    for _acd_f in "${_acd_fs[@]}"; do
      [ "$_acd_f" -nt "$_acd_file" ] || continue
      _acd_stale=1
      break
    done
  fi
  if [ -n "$_acd_stale" ]; then
    [ -d "${_acd_file%/*}" ] || mkdir -p "${_acd_file%/*}"
    if "$_acd_bin" __schema 2>/dev/null </dev/null | jq -r '
        (.tool // "" | gsub(" "; ".")) as $p | [.methods[]?.name] as $all |
        def words: ltrimstr($p + ".") | gsub("[.]"; " ");
        .methods[]? | select((."x-anfs-command" // "") | test("(^| )cd$")) |
        (.name | rtrimstr("cd")) as $n |
        (if ($all | index($n + "path")) then $n + "path" else $n + "show" end) as $via |
        ."x-anfs-command" + "\t" + (.name | words) + "\t" + ($via | words)' >"$_acd_file.tmp" 2>/dev/null; then
      mv -f "$_acd_file.tmp" "$_acd_file"
    else
      rm -f "$_acd_file.tmp"
    fi
  fi
  if [ -f "$_acd_file" ]; then
    while IFS= read -r _acd_l || [ -n "$_acd_l" ]; do
      [ -n "$_acd_l" ] && _acd_v="$_acd_v$_acd_l$_acd_nl"
    done < "$_acd_file"
  fi
  eval "_anfs_cds_${_acd_t//-/_}=\$_acd_v"
  [ -n "$_acd_v" ] || return 0
  typeset -f "$_acd_t" >/dev/null 2>&1 && return 0
  # `function NAME`: zsh expands no alias there (anfs.zsh's noglob ones, made again at a prompt)
  eval "function $_acd_t { if _anfs_cd_try $_acd_t \"\$@\"; then return \"\$_anfs_cd_rc\"; fi; command $_acd_t \"\$@\"; }"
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
