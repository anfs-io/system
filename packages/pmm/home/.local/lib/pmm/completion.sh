#!/usr/bin/env bash
# pmm library: what cli.sh asks for on a tab press (complete_<kind>): one candidate per line,
# quickly. They read file names only. Sourced by ~/.local/bin/pmm; functions only.

# Every machine: the project's (a pmm.yml here or above: its names under machines:, read as text),
# then the catalog's (resolve.sh: <org>/<name>, the name a bare one reaches, the local ones by
# name) with each one's machine name (<org>-<name>; a name: in a machine.yml is not read
# here), then the ones made: a resource gone, a project's <project>/<name>
complete_machine() {
  local f line in=false
  {
    if f=$(project_find "$PWD"); then
      while IFS= read -r line; do
        if [[ "$line" =~ ^machines: ]]; then in=true
        elif [[ "$line" =~ ^[^[:space:]#] ]]; then in=false
        elif $in && [[ "$line" =~ ^\ \ ([a-z0-9][a-z0-9_.-]*): ]]; then printf '%s\n' "${BASH_REMATCH[1]}"
        fi
      done < "$f"
    fi
    while IFS= read -r line; do
      printf '%s\n' "$line"
      [[ "$line" == */* ]] || continue
      # the machine name, an explicit organisation's too: <org>-<name>, or a name that has it
      if [[ "${line#*/}" == "${line%%/*}"-* ]]; then printf '%s\n' "${line#*/}"
      else printf '%s-%s\n' "${line%%/*}" "${line#*/}"
      fi
    done < <(anfs_complete_kind machines machine.yml "$PMM_LOCAL_SOURCE" "$PMM_MACHINES_HOME")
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
# What install takes: a machine, or <org>/ for everything an organisation defines
complete_machine_spec() { complete_machine; anfs_complete_origins; }
# Every image: <org>/<name>, and the name a bare one reaches (resolve.sh); the local ones by name
complete_image() { anfs_complete_kind images image.yml "$PMM_LOCAL_SOURCE" "$PMM_IMAGES_HOME" machines/images; }
# Every source there is a checkout of, by its id (image new --source): <org> for an
# organisation's default source, <org>/<label> for any other
complete_source() { anfs_complete_sources; }
# The names at the top level of each sizes.yml beside the machines (resolve.sh's kind dirs)
complete_size() {
  local d f line
  anfs_complete_load machines machine.yml "$PMM_LOCAL_SOURCE" "$PMM_MACHINES_HOME" 2>/dev/null
  for d in ${ANFS_SRC_KDIRS[@]+"${ANFS_SRC_KDIRS[@]}"}; do
    f="$d/sizes.yml"
    [[ -f "$f" ]] || continue
    while IFS= read -r line; do
      [[ "$line" =~ ^([A-Za-z0-9][A-Za-z0-9_.-]*): ]] && printf '%s\n' "${BASH_REMATCH[1]}"
    done < "$f"
  done | awk '!seen[$0]++'
}
complete_arch() { printf '%s\n' arm64 amd64; }
# Every network: the host's (networks.yml, read as text), then the installed ones
complete_network() {
  local f line
  {
    f="${PMM_NETWORKS_FILE:-$PMM_CONFIG_HOME/networks.yml}"
    if [[ -f "$f" ]]; then
      while IFS= read -r line; do
        [[ "$line" =~ ^([A-Za-z0-9][A-Za-z0-9_.-]*): ]] && printf '%s\n' "${BASH_REMATCH[1]}"
      done < "$f"
    fi
    for f in "$PMM_DATA_HOME"/networks/*/state.yml; do
      [[ -f "$f" ]] || continue
      f="${f%/state.yml}"
      printf '%s\n' "${f##*/}"
    done
  } | awk '!seen[$0]++'
}
complete_network_spec() { complete_network; }
complete_kind() { printf '%s\n' nat isolated bridged; }
