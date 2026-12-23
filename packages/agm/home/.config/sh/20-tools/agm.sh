# agm.sh — agm's shell integration, in either shell: its completion (anfs/anfs's
# anfs_complete asks `agm __complete`, so nothing here goes stale) and `agm work cd`.

command -v agm >/dev/null 2>&1 || return 0

anfs_complete agm

# Wrapper to handle `agm work cd <job> [repo]` through _anfs_cd (anfs/anfs's sh/10-lib/anfs.sh),
# which asks `agm work path`; anything else is agm's.
agm() {
  if [ "${1:-}" = work ] && [ "${2:-}" = cd ]; then
    shift 2
    _anfs_cd -s work agm "" "$@"
  else
    command agm "$@"
  fi
}
