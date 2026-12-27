#!/usr/bin/env bash
# pcm library: the implode command
# Sourced by ~/.local/bin/pcm; defines functions only.

# `pcm implode [-n] [-y]`: delete everything pcm has created on this machine, whichever resource it
# came from. Unlike remove it works from the runtime labels, not the resources, so containers
# whose resource is gone (a source removed, a link dangling) go too. Unbind hooks are not
# run: whatever they would undo lives in a dependency that is being deleted as well.
#   - every container labelled io.pcm.name, and the pods, compose networks and volumes of those projects
#   - the shared network
#   - each container's directory in its organisation (its volumes and state.yml), $PCM_DATA_HOME,
#     $PCM_STATE_HOME, $PCM_CACHE_HOME, $PCM_CONFIG_HOME
#   - on macOS, the podman machine, when pcm created it (a machine that predates pcm is kept)
#   - every container's claim on a package (container.yml depends:, packages.sh): ppm removes each
#     package nobody else asks for
# Pulled images and podman itself are left alone (podman goes with ppm's implode).
cmd_implode() {
  local yes=${CLI_OPT[yes]:-false}

  local have_podman=false projects="" claims="" network="${PCM_SHARED_NETWORK:-dev-net}" machine=false
  [[ "$OSTYPE" == darwin* && -f "$PCM_STATE_HOME/machine-created" ]] && command -v podman >/dev/null 2>&1 && machine=true
  if command -v podman >/dev/null 2>&1 && podman info >/dev/null 2>&1; then
    have_podman=true
    projects=$(podman ps -a --filter "label=$PCM_LABEL_NAME" \
      --format "{{index .Labels \"$PCM_LABEL_NAME\"}}" 2>/dev/null | sort -u | paste -sd ' ' -) || true
  fi

  {
    echo "pcm implode removes:"
    if $have_podman; then
      echo "  services     ${projects:-none running or stopped} (containers, networks, volumes, snapshots)"
      echo "  network      $network"
    else
      echo "  services     podman is not reachable; containers, if any, are left"
    fi
    local dir
    $machine && echo "  machine      the podman machine pcm created"
    claims=$(pkg_container_claims)
    [[ -z "$claims" ]] || echo "  packages     $(cut -f2 <<< "$claims" | sort -u | paste -sd ' ' -)  (let go of: each removed once nobody else asks for it)"
    for dir in "$PCM_DATA_HOME" "$PCM_STATE_HOME" "$PCM_CACHE_HOME" "$PCM_CONFIG_HOME"; do
      [[ -e "$dir" ]] && echo "  directory    $(tilde "$dir")"
    done
    [[ -n "${PCM_VOLUMES_HOME:-}" ]] ||
      for dir in "$PCM_ORGS_HOME"/*/containers/*/; do
        [[ -d "$dir" ]] && echo "  directory    $(tilde "${dir%/}")"
      done
    echo "Kept: pulled images, podman$($machine || echo ' and its machine')"
  } >&2
  # -n: that list is the plan; nothing is changed
  ! ${CLI_OPT[dry-run]:-false} || { anfs_info "Nothing is changed (-n)"; return 0; }

  $yes || anfs_confirm "implode deletes all pcm data" "Implode pcm?"

  local rc=0 project ids
  if $have_podman; then
    for project in $projects; do
      anfs_note "removing $project"
      ids=$(podman ps -aq --filter "label=$PCM_LABEL_NAME=$project")
      [[ -z "$ids" ]] || podman rm -f -v $ids >/dev/null || rc=1
      project_objects_rm "$project" -v || rc=1
    done
    if podman network exists "$network" 2>/dev/null; then
      podman network rm -f "$network" >/dev/null || rc=1
    fi
    # Snapshot images are pcm's own (pulled images are not)
    ids=$(podman images -q --filter "label=$PCM_LABEL_SNAPSHOT" 2>/dev/null | sort -u)
    [[ -z "$ids" ]] || podman rmi -f $ids >/dev/null || rc=1
  fi

  # The packages containers asked for, by each container's claim
  local claim
  local -a pkgs=()
  while IFS= read -r claim; do
    [[ -n "$claim" ]] || continue
    mapfile -t pkgs < <(awk -F'\t' -v c="$claim" '$1 == c { print $2 }' <<< "$claims")
    ppm remove -y --by "$claim" "${pkgs[@]}" || { anfs_warn "letting go of ${pkgs[*]} for ${claim#container:} failed"; rc=1; }
  done < <([[ -z "$claims" ]] || cut -f1 <<< "$claims" | sort -u)

  # Service data first: rootless podman leaves subuid-owned files only `podman unshare` removes
  if [[ -n "${PCM_VOLUMES_HOME:-}" ]]; then remove_data_dir "$PCM_VOLUMES_HOME" || rc=1
  else
    # each container's directory, in the organisation that runs it, and its containers/ when that
    # is left empty
    local c
    for c in "$PCM_ORGS_HOME"/*/containers/*/; do
      [[ -d "$c" ]] || continue
      remove_data_dir "${c%/}" || rc=1
      rmdir "${c%/*/}" 2>/dev/null || true
    done
  fi
  if $machine; then
    anfs_note "removing the podman machine"
    podman machine rm -f >/dev/null 2>&1 || true
    if [[ -n "$(podman machine list --format '{{.Name}}' 2>/dev/null)" ]]; then
      anfs_warn "podman machine rm failed"; rc=1
    elif [[ "$(cat "$PCM_STATE_HOME/machine-created" 2>/dev/null)" == clean ]]; then
      # podman keeps the machine image cache and connection files after rm; they were not there
      # before pcm created the machine
      local c="${XDG_CONFIG_HOME:-$HOME/.config}/containers" d="${XDG_DATA_HOME:-$HOME/.local/share}/containers"
      rm -rf "$c/podman/machine" "$c/podman-connections.json" "$c/podman-connections.json.lock" \
        "$d/podman/machine" "$d/cache"
      rmdir "$c/podman" "$c" "$d/podman" "$d" 2>/dev/null || true
    fi
  fi
  for dir in "$PCM_DATA_HOME" "$PCM_STATE_HOME" "$PCM_CACHE_HOME" "$PCM_CONFIG_HOME"; do
    [[ -e "$dir" ]] || continue
    anfs_warn "deleting $(tilde "$dir")"
    rm -rf "${dir:?}" || rc=1
  done
  [[ $rc -eq 0 ]] && echo "pcm imploded" >&2
  return $rc
}
