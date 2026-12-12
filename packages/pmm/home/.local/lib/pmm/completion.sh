#!/usr/bin/env bash
# pmm library: what cli.sh asks for on a tab press (complete_<kind>): one candidate per line,
# quickly. They read file names only. Sourced by ~/.local/bin/pmm; functions only.

# Every machine: the project's (a pmm.yml here or above: its names under machines:, read as text),
# then the catalog's name and source/name, then the ones made: a definition gone, a project's
# <project>/<name>
complete_machine() {
  local f name line in=false
  {
    if f=$(project_find "$PWD"); then
      while IFS= read -r line; do
        if [[ "$line" =~ ^machines: ]]; then in=true
        elif [[ "$line" =~ ^[^[:space:]#] ]]; then in=false
        elif $in && [[ "$line" =~ ^\ \ ([a-z0-9][a-z0-9_.-]*): ]]; then printf '%s\n' "${BASH_REMATCH[1]}"
        fi
      done < "$f"
    fi
    for f in "$PMM_MACHINES_HOME"/*/machine.yml "$ANFS_SOURCES_HOME"/*/machines/*/machine.yml; do
      [[ -f "$f" ]] || continue
      f="${f%/machine.yml}"
      name="${f##*/}"
      printf '%s\n' "$name"
      [[ "$f" == "$PMM_MACHINES_HOME"/* ]] && continue
      f="${f%/machines/*}"
      printf '%s/%s\n' "${f##*/}" "$name"
    done
    for f in "$PMM_DATA_HOME"/machines/*/state.yml "$PMM_DATA_HOME"/machines/*/*/state.yml; do
      [[ -f "$f" ]] || continue
      f="${f%/state.yml}"
      printf '%s\n' "${f#"$PMM_DATA_HOME/machines/"}"
    done
  } | awk '!seen[$0]++'
}
# The snapshots of the machine already on the line. A qemu machine's only: a tart machine's are
# clones in tart's store, and asking tart is not for a tab press. A project's machine by its
# plain name is not found here (that would mean its id, a hash: not for a tab press either)
complete_snapshot() {
  local d m
  [[ ${#CLI_COMPLETE_ARGS[@]} -gt 0 ]] || return 0
  m="${CLI_COMPLETE_ARGS[0]}"
  [[ -d "$PMM_DATA_HOME/snapshots/$m" ]] || m="${m##*/}"
  for d in "$PMM_DATA_HOME/snapshots/$m"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}"
    printf '%s\n' "${d##*/}"
  done
}
# What install takes: a machine, or source/ for everything a source defines
complete_machine_spec() {
  local d
  complete_machine
  for d in "$ANFS_SOURCES_HOME"/*/machines; do
    [[ -d "$d" ]] || continue
    d="${d%/*}"
    printf '%s/\n' "${d##*/}"
  done | awk '!seen[$0]++'
}
# Every image: its name, and source/name
complete_image() {
  local f name
  for f in "$PMM_IMAGES_HOME"/*/image.yml "$ANFS_SOURCES_HOME"/*/machines/images/*/image.yml; do
    [[ -f "$f" ]] || continue
    f="${f%/image.yml}"
    name="${f##*/}"
    printf '%s\n' "$name"
    [[ "$f" == "$PMM_IMAGES_HOME"/* ]] && continue
    f="${f%/machines/images/*}"
    printf '%s/%s\n' "${f##*/}" "$name"
  done | awk '!seen[$0]++'
}
# Every source there is a clone of (image new --source)
complete_source() {
  local d
  for d in "$ANFS_SOURCES_HOME"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}"
    printf '%s\n' "${d##*/}"
  done
}
# The names at the top level of each profiles.yml
complete_profile() {
  local f line
  for f in "$PMM_MACHINES_HOME"/profiles.yml "$ANFS_SOURCES_HOME"/*/machines/profiles.yml; do
    [[ -f "$f" ]] || continue
    while IFS= read -r line; do
      [[ "$line" =~ ^([A-Za-z0-9][A-Za-z0-9_.-]*): ]] && printf '%s\n' "${BASH_REMATCH[1]}"
    done < "$f"
  done | awk '!seen[$0]++'
}
complete_arch() { printf '%s\n' arm64 amd64; }
# Every network: its name, and source/name; then the installed ones whose definition is gone
complete_network() {
  local f name
  {
    for f in "$PMM_NETWORKS_HOME"/*/network.yml "$ANFS_SOURCES_HOME"/*/machines/networks/*/network.yml; do
      [[ -f "$f" ]] || continue
      f="${f%/network.yml}"
      name="${f##*/}"
      printf '%s\n' "$name"
      [[ "$f" == "$PMM_NETWORKS_HOME"/* ]] && continue
      f="${f%/machines/networks/*}"
      printf '%s/%s\n' "${f##*/}" "$name"
    done
    for f in "$PMM_DATA_HOME"/networks/*/state.yml; do
      [[ -f "$f" ]] || continue
      f="${f%/state.yml}"
      printf '%s\n' "${f##*/}"
    done
  } | awk '!seen[$0]++'
}
complete_network_spec() {
  local d
  complete_network
  for d in "$ANFS_SOURCES_HOME"/*/machines/networks; do
    [[ -d "$d" ]] || continue
    d="${d%/machines/networks}"
    printf '%s/\n' "${d##*/}"
  done
}
complete_kind() { printf '%s\n' nat isolated bridged; }
