# iso.sh (20-tools) — iso's completion and iso source cd, in either shell (anfs/iso). _anfs_cd is
# anfs/core's (sh/10-lib/anfs.sh); zsh's noglob alias is anfs/core's zsh/20-tools/anfs.zsh.

command -v iso >/dev/null 2>&1 || return 0

anfs_complete iso

# iso source cd [source|id]: to a catalog's directory (iso source path); none: yours
iso() {
  if [ "${1:-}" = source ] && [ "${2:-}" = cd ]; then
    shift 2
    _anfs_cd -s source iso "${XDG_CONFIG_HOME:-$HOME/.config}/anfs" "$@"
  else
    command iso "$@"
  fi
}
