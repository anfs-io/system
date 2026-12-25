# dsm.sh — dsm's shell integration (anfs/dsm), in either shell: its completion, and `dsm store
# cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh), which asks `dsm store path`; no store:
# the current directory's.

command -v dsm >/dev/null 2>&1 || return 0

anfs_complete dsm

dsm() {
  if [ "${1:-}" = store ] && [ "${2:-}" = cd ]; then
    shift 2
    _anfs_cd -s store dsm "" "$@"
  else
    command dsm "$@"
  fi
}
