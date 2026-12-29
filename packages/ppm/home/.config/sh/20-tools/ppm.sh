# ppm.sh — ppm's shell integration (anfs/ppm), in either shell.

command -v ppm >/dev/null 2>&1 || return 0

anfs_complete ppm

# ppm's own function: its cd is core's (_anfs_cd_try: where `ppm path` says); after a successful
# install or remove the shell's own config is reloaded through _ppm_shell_reload.
ppm() {
  if _anfs_cd_try ppm "$@"; then return "$_anfs_cd_rc"; fi
  command ppm "$@"
  local ret=$?
  if [ $ret -eq 0 ] && { [ "${1:-}" = install ] || [ "${1:-}" = remove ]; }; then
    command -v _ppm_shell_reload >/dev/null 2>&1 && _ppm_shell_reload
  fi
  return $ret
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
