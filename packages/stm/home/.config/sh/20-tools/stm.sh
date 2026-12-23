# stm.sh — stm's shell integration (anfs/stm), in either shell.

command -v stm >/dev/null 2>&1 || return 0

anfs_complete stm

# stm's install and remove bring and take packages: the shell's config is reloaded after a
# successful one, as ppm's (_ppm_shell_reload, anfs/ppm's sh/20-tools/ppm.sh)
stm() {
  command stm "$@"
  local ret=$?
  if [ $ret -eq 0 ] && { [ "${1:-}" = install ] || [ "${1:-}" = remove ] || [ "${1:-}" = rm ]; }; then
    command -v _ppm_shell_reload >/dev/null 2>&1 && _ppm_shell_reload
  fi
  return $ret
}
