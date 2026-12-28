#!/usr/bin/env bash
# pmm library: implode — stop every machine and delete everything pmm created: machines, their
# snapshots, networks, image builds and keys. Sourced by ~/.local/bin/pmm; functions only.

cmd_implode() {
  local d dir name vm
  {
    echo "pmm implode removes:"
    while IFS= read -r name; do
      echo "  machine      $name$(mach_running "$name" && echo " (stopped first)")"
    done < <(mach_made)
    for d in "$ANFS_PMM_DATA_HOME"/networks/*/; do
      [[ -f "${d}state.yml" ]] || continue
      echo "  network      $(basename "$d")"
    done
    for d in "$_PMM_IMAGE_BUILDS"/*/*/; do
      [[ -d "$d" ]] && echo "  builds       $(basename "${d%/*/}")/$(basename "$d")"
    done
    command -v tart >/dev/null 2>&1 && [[ -d "${TART_HOME:-$HOME/.tart}" ]] && echo "  tart vms     pmm's machines and builds, in tart's store"
    for dir in "$ANFS_PMM_DATA_HOME" "$_PMM_IMAGE_BUILDS" "$ANFS_PMM_STATE_HOME" "$ANFS_PMM_CACHE_HOME" "$ANFS_PMM_CONFIG_HOME"; do
      [[ -e "$dir" ]] && echo "  directory    $(tilde "$dir")"
    done
  } >&2
  # tart's listing first: one that fails would stop implode halfway, its VMs left behind
  if command -v tart >/dev/null 2>&1 && [[ -d "${TART_HOME:-$HOME/.tart}" ]]; then
    _tart_names >/dev/null
  fi
  # -n: that list is the plan; nothing is changed
  ! ${CLI_OPT[dry-run]:-false} || { anfs_info "Nothing is changed (-n)"; return 0; }
  confirm "implode deletes every machine, snapshot and build, and every resource in $(tilde "$ANFS_PMM_CONFIG_HOME")" "Implode pmm?"
  # each machine's own removal, so that what it reserved on a network goes with it
  while IFS= read -r name; do mach_delete "$name"; done < <(mach_made)
  # networks after the machines that were on them
  for d in "$ANFS_PMM_DATA_HOME"/networks/*/; do
    [[ -f "${d}state.yml" ]] || continue
    net_delete "$(basename "$d")"
  done
  # the Host entries (in $ANFS_PMM_STATE_HOME unless moved); ~/.ssh/config.d/05-pmm.conf is a linked
  # file of anfs/pmm's, which ppm removes with the package
  [[ -z "$_PMM_SSH_CONFIG" ]] || rm -f "$_PMM_SSH_CONFIG"
  # tart creates its home on any command; a machine that never ran tart has none to clean
  if command -v tart >/dev/null 2>&1 && [[ -d "${TART_HOME:-$HOME/.tart}" ]]; then
    local vms
    vms=$(_tart_names) || exit 1
    while read -r vm; do
      [[ "$vm" == pmm-* ]] || continue
      tart stop "$vm" >/dev/null 2>&1 || true
      tart delete "$vm" >/dev/null 2>&1 || true
    done <<< "$vms"
  fi
  local sock
  sock=$(sock_dir_path) || exit 1
  for dir in "$ANFS_PMM_DATA_HOME" "$_PMM_IMAGE_BUILDS" "$ANFS_PMM_STATE_HOME" "$ANFS_PMM_CACHE_HOME" "$ANFS_PMM_CONFIG_HOME" "$sock"; do
    [[ -e "$dir" ]] || continue
    chmod -R u+w "$dir" 2>/dev/null || true
    rm -rf "${dir:?}"
  done
  echo "pmm imploded"
}
