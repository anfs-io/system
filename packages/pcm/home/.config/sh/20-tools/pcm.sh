# pcm.sh — pcm's shell integration (anfs/pcm), in either shell: exports, completion, cconf, the
# `pcm cd` wrapper and the podman compose --pcm wrapper.

export PCM_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/pcm"
export PCM_CONTAINERS_HOME="$PCM_CONFIG_HOME/containers"

export PCM_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/anfs/tools/pcm"
# No PCM_VOLUMES_HOME: set, it is one tree of the person's own for every container's volumes, which
# pcm never moves; unset, each container's are in the organisation that runs it (anfs-384f5)

export PCM_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}/anfs/tools/pcm"

anfs_complete pcm

cconf() {
  local dir=$PCM_CONTAINERS_HOME file="../pcm.local.env" ext="compose.yml"
  load_conf "$@"
}

# --- podman / podman-compose --pcm integration ------------------------------
# Plain podman commands pass straight through. Add `--pcm` anywhere to a compose
# command and it is handed to `pcm` to resolve pcm-provided services:
#
#   podman compose up postgres          # stock podman, cwd compose file
#   podman compose up --pcm postgres    # pcm-provided postgres (same as `pcm up postgres`)
#   podman compose --pcm logs -f postgres   # is `pcm logs -f postgres`
#
# The arguments without --pcm are rebuilt in "$@" (each one taken off the front and put back at
# the end, unless it is --pcm): no arrays, so the same code in both shells.
podman() {
  local _pcm_a _pcm_n=$# _pcm_found=""
  for _pcm_a in "$@"; do
    [ "$_pcm_a" = --pcm ] && _pcm_found=1
  done
  if [ -n "$_pcm_found" ]; then
    while [ "$_pcm_n" -gt 0 ]; do
      _pcm_a=$1
      shift
      [ "$_pcm_a" = --pcm ] || set -- "$@" "$_pcm_a"
      _pcm_n=$((_pcm_n - 1))
    done
    if [ "${1:-}" = "compose" ]; then
      shift
      PCM_COMPOSE="podman compose" command pcm __compose "$@"
      return $?
    fi
    echo "pcm: --pcm only applies to 'podman compose'; ignoring it" >&2
    command podman "$@"
    return $?
  fi

  command podman "$@"
}

podman-compose() {
  local _pcm_a _pcm_n=$# _pcm_found=""
  for _pcm_a in "$@"; do
    [ "$_pcm_a" = --pcm ] && _pcm_found=1
  done
  if [ -n "$_pcm_found" ]; then
    while [ "$_pcm_n" -gt 0 ]; do
      _pcm_a=$1
      shift
      [ "$_pcm_a" = --pcm ] || set -- "$@" "$_pcm_a"
      _pcm_n=$((_pcm_n - 1))
    done
    PCM_COMPOSE="podman-compose" command pcm __compose "$@"
    return $?
  fi

  command podman-compose "$@"
}

command -v pcm >/dev/null 2>&1 || return 0

# Wrapper to handle `pcm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh); no service: the containers directory.
pcm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd pcm "${PCM_CONTAINERS_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/pcm/containers}" "$@"
  else
    command pcm "$@"
  fi
}
