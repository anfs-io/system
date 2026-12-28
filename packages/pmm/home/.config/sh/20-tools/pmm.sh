# pmm.sh — pmm's shell integration (anfs/pmm), in either shell: its completion and `pmm cd`.

command -v pmm >/dev/null 2>&1 || return 0

anfs_complete pmm

# Wrapper to handle `pmm cd` and `pmm image cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh); no name: the local
# machines directory, or the local images directory (~/.config/anfs/tools/pmm/images; machines/images before pmm 0.15).
pmm() {
  local _pmm_home="${ANFS_PMM_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/pmm}"
  local _pmm_machines="$_pmm_home/machines" _pmm_images="${_PMM_IMAGES_DIR:-$_pmm_home/images}"
  [ -n "${_PMM_IMAGES_DIR:-}" ] || [ -d "$_pmm_images" ] || [ ! -d "$_pmm_machines/images" ] || _pmm_images="$_pmm_machines/images"
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd pmm "$_pmm_machines" "$@"
  elif [ "${1:-}" = "image" ] && [ "${2:-}" = "cd" ]; then
    shift 2
    _anfs_cd -s image pmm "$_pmm_images" "$@"
  else
    command pmm "$@"
  fi
}
