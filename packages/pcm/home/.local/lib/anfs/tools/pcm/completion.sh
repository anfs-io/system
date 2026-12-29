#!/usr/bin/env bash
# pcm library: what cli.sh asks for on a tab press (complete_<kind>): one candidate per line,
# quickly. They read file names only. Sourced by ~/.local/bin/pcm; functions only.

# Every container: <org>/<name>, and the name a bare one reaches (resolve.sh); $_PCM_CONTAINERS_DIR's
# by name. A resource is a directory with compose.yml: one in $_PCM_CONTAINERS_DIR without it is
# only settings (local.env), its name offered by its source. The kind of every container argument
# (--arg "container"; anfs-glxb9 Q8)
complete_container() { anfs_complete_kind containers compose.yml "$PCM_LOCAL_SOURCE" "$_PCM_CONTAINERS_DIR"; }
# What install takes: a container, or <org>/ for all of an organisation's
complete_container_spec() { complete_container; anfs_complete_origins; }
# The snapshots of the service already on the line (snapshot remove, reset): file names in
# $ANFS_PCM_STATE_HOME/snapshots/<name>/, as pmm's complete_snapshot
complete_snapshot() {
  local f
  [[ ${#CLI_COMPLETE_ARGS[@]} -gt 0 ]] || return 0
  for f in "$ANFS_PCM_STATE_HOME/snapshots/${CLI_COMPLETE_ARGS[0]##*/}"/*; do
    [[ -f "$f" && "${f##*/}" != active && "$f" != *.new ]] && printf '%s\n' "${f##*/}"
  done
  return 0
}
