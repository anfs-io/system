# psm.sh — psm's shell integration (anfs/psm), in either shell: its export, completion, sconf and
# `psm cd`.

export ANFS_PSM_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/psm"

anfs_complete psm

sconf() {
  local dir=$ANFS_PSM_CONFIG_HOME file="example.yml" ext="yml"
  load_conf "$@"
}

command -v psm >/dev/null 2>&1 || return 0

# Wrapper to handle `psm cd` through _anfs_cd (anfs/core's sh/10-lib/anfs.sh): the config directory, as `psm path`
# prints it. It takes no argument.
psm() {
  if [ "${1:-}" = "cd" ]; then
    _anfs_cd psm ""
  else
    command psm "$@"
  fi
}
