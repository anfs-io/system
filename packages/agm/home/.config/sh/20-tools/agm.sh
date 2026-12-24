# agm.sh — agm's shell integration, in either shell: its completion (anfs/core's
# anfs_complete asks `agm __complete`, so nothing here goes stale) and `agm job cd`.

command -v agm >/dev/null 2>&1 || return 0

anfs_complete agm

# Wrapper to handle `agm job cd <job> [repo]` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh),
# which asks `agm job path`; anything else is agm's.
agm() {
  if [ "${1:-}" = job ] && [ "${2:-}" = cd ]; then
    shift 2
    _anfs_cd -s job agm "" "$@"
  else
    command agm "$@"
  fi
}
