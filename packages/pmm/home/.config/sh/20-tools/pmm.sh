# pmm.sh — pmm's shell integration (core/pmm), in either shell: its completion and `pmm cd`.

command -v pmm >/dev/null 2>&1 || return 0

anfs_complete pmm

# Wrapper to handle `pmm cd` and `pmm image cd` through _anfs_cd (core/anfs's sh/10-lib/anfs.sh); no name: the machines
# directory, or its images directory.
pmm() {
  local _pmm_machines="${PMM_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/pmm}/machines"
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd pmm "$_pmm_machines" "$@"
  elif [ "${1:-}" = "image" ] && [ "${2:-}" = "cd" ]; then
    shift 2
    _anfs_cd -s image pmm "$_pmm_machines/images" "$@"
  else
    command pmm "$@"
  fi
}
