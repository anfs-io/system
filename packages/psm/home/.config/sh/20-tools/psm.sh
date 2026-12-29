# psm.sh — psm's shell integration (anfs/psm), in either shell: its export, completion (and with it
# `psm cd`, core's) and sconf.

export ANFS_PSM_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}/anfs/tools/psm"

anfs_complete psm

sconf() {
  local dir=$ANFS_PSM_CONFIG_HOME file="example.yml" ext="yml"
  load_conf "$@"
}

# `psm cd [skill]` is core's: anfs_complete above gives psm its function from its declared cd
# (where `psm path` says; none: the config directory)
