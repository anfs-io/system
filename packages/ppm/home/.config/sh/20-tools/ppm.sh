# ppm.sh — ppm's shell integration (anfs/ppm), in either shell.

command -v ppm >/dev/null 2>&1 || return 0

anfs_complete ppm

# Wrapper to handle `ppm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh); no package: the sources directory.
# After a successful install/remove the shell's own config is reloaded through _ppm_shell_reload.
ppm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd ppm "${XDG_DATA_HOME:-$HOME/.local/share}/anfs/sources" "$@"
  else
    command ppm "$@"
    local ret=$?
    if [ $ret -eq 0 ] && { [ "${1:-}" = install ] || [ "${1:-}" = remove ]; }; then
      command -v _ppm_shell_reload >/dev/null 2>&1 && _ppm_shell_reload
    fi
    return $ret
  fi
}

# The shell's reload, called by the ppm() and anfs() wrappers after a successful install, remove
# or src update. zsh: anfs/zsh's zsrc, which sources every snippet again and runs compinit. bash:
# ~/.bashrc again (only function definitions, aliases and `complete`s; anfs_complete does not
# source a completion twice).
_ppm_shell_reload() {
  case "${ANFS_CLI_SHELL:-}" in
    zsh) command -v zsrc >/dev/null 2>&1 && zsrc ;;
    bash) [ -r "$HOME/.bashrc" ] && . "$HOME/.bashrc" ;;
  esac
}
