#!/usr/bin/env bash
# pcm library: what cli.sh asks for on a tab press (complete_<kind>): one candidate per line,
# quickly. They read file names only. Sourced by ~/.local/bin/pcm; functions only.

# Every service: its name, and <org>/name. A resource is a directory with compose.yml; one in
# $PCM_CONTAINERS_HOME without it is only settings (local.env), its name offered by its source.
# The sources are checked out at $ANFS_SOURCES_HOME/<org>/<dir> (sources.sh: gitsrc_subdir), so
# a resource's organisation is the directory two above its containers/
complete_service() {
  local d name
  for d in "$PCM_CONTAINERS_HOME"/*/ "$ANFS_SOURCES_HOME"/*/*/containers/*/; do
    [[ -f "${d}compose.yml" ]] || continue
    d="${d%/}"
    name="${d##*/}"
    printf '%s\n' "$name"
    [[ "$d" == "$PCM_CONTAINERS_HOME"/* ]] && continue
    d="${d%/*/containers/*}"
    printf '%s/%s\n' "${d##*/}" "$name"
  done | awk '!seen[$0]++'
}
# What install takes: a service, or <org>/ for all of an organisation's
complete_service_spec() {
  local d
  complete_service
  for d in "$ANFS_SOURCES_HOME"/*/*/containers; do
    [[ -d "$d" ]] || continue
    d="${d%/*/containers}"
    printf '%s/\n' "${d##*/}"
  done | awk '!seen[$0]++'
}
# The snapshots of the service already on the line (snapshot remove, reset): file names in
# $PCM_STATE_HOME/snapshots/<name>/, as pmm's complete_snapshot
complete_snapshot() {
  local f
  [[ ${#CLI_COMPLETE_ARGS[@]} -gt 0 ]] || return 0
  for f in "$PCM_STATE_HOME/snapshots/${CLI_COMPLETE_ARGS[0]##*/}"/*; do
    [[ -f "$f" && "${f##*/}" != active && "$f" != *.new ]] && printf '%s\n' "${f##*/}"
  done
  return 0
}
