# pcm.sh — pcm's shell integration (anfs/pcm), in either shell: completion, cconf, the `pcm cd`
# wrapper and the podman compose --pcm wrapper. It exports nothing: pcm's directories are the paths
# register's (anfs_tool_paths, ANFS_PCM_<BASE>_HOME), and a container's volumes' directory
# (ANFS_PCM_VOLUMES_DIR) is a context value pcm sets fresh for each container's run, never the
# shell's (anfs-5q0ek Q10; the planet case, anfs-384f5)

anfs_complete pcm

cconf() {
  local dir="${ANFS_PCM_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/pcm}/containers" file="../pcm.local.env" ext="compose.yml"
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
      ANFS_PCM_COMPOSE="podman compose" command pcm __compose "$@"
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
    ANFS_PCM_COMPOSE="podman-compose" command pcm __compose "$@"
    return $?
  fi

  command podman-compose "$@"
}

command -v pcm >/dev/null 2>&1 || return 0

# Wrapper to handle `pcm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh); no service: the containers directory.
pcm() {
  if [ "${1:-}" = "cd" ]; then
    shift
    _anfs_cd pcm "${_PCM_CONTAINERS_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/pcm/containers}" "$@"
  else
    command pcm "$@"
  fi
}
