#!/usr/bin/env bash
# pcm library: the remove command
# Sourced by ~/.local/bin/pcm; defines functions only.

# Delete a service's data dir. Rootless podman on Linux leaves files owned by subuids, which only
# `podman unshare` can remove; on macOS the files are the user's.
remove_data_dir() {
  local dir="$1"
  [[ -e "$dir" ]] || return 0
  if [[ "$OSTYPE" != darwin* ]] && command -v podman >/dev/null 2>&1; then
    podman unshare rm -rf "$dir"
  else
    rm -rf "$dir"
  fi
}

# Whether service $1's resource builds an image (a service with build:)
builds_images() {
  yq eval -e '[.services[] | select(has("build"))] | length > 0' "$(compose_file "$1")" >/dev/null 2>&1
}

# The images service $1's compose services build, one per line: <image>|local or <image>|named.
# Compose's down --rmi local deletes a built image only when no image: names it (Docker's rule);
# podman-compose's, when the name has no registry or namespace (no /) or there is no image:, its
# own name then <project>_<service>. local: the down deletes it; named: it is kept.
built_images() {
  local id="$1" csvc image project
  project=$(svc_name "$id")
  load_env "$id" 2>/dev/null || true
  while IFS='|' read -r csvc image; do
    [[ -n "$csvc" ]] || continue
    if [[ -z "$image" ]]; then
      echo "${project}_$csvc|local"
      continue
    fi
    image=$(expand_vars "$id" "$image")
    if [[ "$image" == */* ]]; then echo "$image|named"; else echo "$image|local"; fi
  done < <(yq eval '.services // {} | to_entries | .[] | select(.value | has("build")) |
    .key + "|" + (.value.image // "")' "$(compose_file "$id")")
}

# What `remove` will do to service $1, for the confirmation
remove_summary() {
  local id="$1" name c spec dep size data users=""
  name=$(svc_name "$id")
  echo "$id:"

  local containers
  containers=$(project_containers "$id" -a | paste -sd ' ' -) || true
  echo "  containers   ${containers:-none}"
  containers=$(oneoff_containers "$id" | paste -sd ' ' -) || true
  [[ -z "$containers" ]] || echo "  one-offs     $containers"

  data=$(svc_volumes "$id")
  if [[ -d "$data" ]]; then
    size=$(du -sh "$data" 2>/dev/null | cut -f1)
    echo "  data         $(tilde "$data")  $size  (deleted)"
  fi
  [[ ! -f "$(pcm_state_env "$id")" ]] || echo "  state        $(tilde "$(pcm_state_env "$id")")  (deleted; fetched again on up)"

  local image kind
  while IFS='|' read -r image kind; do
    [[ -n "$image" ]] || continue
    if [[ "$kind" == local ]]; then
      echo "  image        $image  (built here; deleted)"
    else
      echo "  image        $image  (kept: image: names it, which compose's down keeps; podman rmi $image)"
    fi
  done < <(built_images "$id")

  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    dep=$(dep_canon "$id" "$spec") || continue
    has_hook unbind "$dep" || continue
    if [[ -n "$(project_containers "$dep")" ]]; then
      echo "  unbind       $dep $(dep_settings "$id" "$spec" | paste -sd ' ' -)"
    else
      echo "  unbind       $dep is not running; what it bound is left in place"
    fi
  done < <(service_deps "$id")

  local pkgs
  pkgs=$(pkg_claimed_by "$(pkg_claim "$id")" | paste -sd ' ' -)
  [[ -z "$pkgs" ]] || echo "  packages     $pkgs  (let go of: each removed once nobody else asks for it)"

  while IFS= read -r c; do users+="${users:+, }$c"; done < <(service_dependents "$id")
  [[ -z "$users" ]] || echo "  used by      $users  (anything they keep in $name goes with it)"
  return 0
}

# `pcm remove <service>... [-y] [-f|--force]`: stop the services and delete everything pcm created
# for them — containers (`pcm run`'s one-offs too), networks, anonymous volumes, images compose built, their data dir and
# generated override, what pcm recorded for them (state.env) — run each dependency's
# unbind hook, and let go of the packages it asked ppm for (packages.sh). Running dependents are stopped first, which needs --force. The resource, its
# local.env and its source are never touched.
cmd_remove() {
  local yes=${CLI_OPT[yes]:-false} force=${CLI_OPT[force]:-false} arg id
  local -a services=()
  for arg in "$@"; do
    id=$(svc_find "$arg") || return 1
    services+=("$id")
  done

  # Running dependents stop first, as with down
  NAMED=" ${services[*]} "
  ORDER=()
  for id in "${services[@]}"; do
    shutdown_order "$id" || return 1
  done
  local -a dependents=()
  for id in "${ORDER[@]}"; do
    [[ "$NAMED" == *" $id "* ]] || dependents+=("$id")
  done
  if [[ ${#dependents[@]} -gt 0 && "$force" != true ]]; then
    anfs_warn "not removing ${services[*]}: running services depend on it: ${dependents[*]}"
    anfs_warn "stop those first, or pass --force to stop them before removing"
    return 1
  fi

  {
    for id in "${services[@]}"; do remove_summary "$id"; done
    [[ ${#dependents[@]} -eq 0 ]] || echo "stopped first (not removed): ${dependents[*]}"
  } >&2

  if ${CLI_OPT[dry-run]:-false}; then
    for id in "${services[@]}"; do release_packages_plan "$id" >&2; done
    echo "Nothing is changed (-n)" >&2
    return 0
  fi
  $yes || anfs_confirm "remove deletes data" "Remove?"

  export_podman_socket "${ORDER[@]}"
  local spec dep oneoffs rc=0
  local -a rmi
  for id in "${ORDER[@]}"; do
    PROVISIONED=()
    compose_flags "$id" || return 1

    if [[ "$NAMED" != *" $id "* ]]; then
      anfs_note "stopping dependent service $id"
      compose_run "$id" "${FLAGS[@]}" down || { anfs_warn "failed to stop $id; nothing more removed"; return 1; }
      continue
    fi

    anfs_note "removing $id"
    # pcm run's one-offs first, whatever the compose provider's down does with them
    oneoffs=$(oneoff_containers "$id" | paste -sd ' ' -) || true
    [[ -z "$oneoffs" ]] || podman rm -f $oneoffs >/dev/null || { anfs_warn "failed to remove $id's one-offs: $oneoffs"; rc=1; }
    if [[ -n "$(project_containers "$id" -a)" ]]; then
      # --rmi local only with an image it deletes (built_images' local): podman-compose takes the
      # images from the project's containers and runs `podman rmi` even with none ("image name or
      # ID must be specified")
      rmi=()
      if built_images "$id" | grep -q "|local$"; then rmi=(--rmi local); fi
      compose_run "$id" "${FLAGS[@]}" down --volumes --remove-orphans ${rmi[@]+"${rmi[@]}"} || {
        anfs_warn "failed to remove $id's containers; its data is kept"
        rc=1
        continue
      }
    else
      # Already down: no compose down, which would print an error per container and the pod
      project_objects_rm "$(svc_name "$id")" -v || {
        anfs_warn "failed to remove $id's pod, networks or volumes; its data is kept"
        rc=1
        continue
      }
      # and the images compose's down --rmi local would have deleted
      local -a local_images=()
      mapfile -t local_images < <(built_images "$id" | sed -n 's/|local$//p')
      (( ${#local_images[@]} == 0 )) || podman rmi --ignore -f "${local_images[@]}" >/dev/null ||
        { anfs_warn "failed to remove $id's built images: ${local_images[*]}"; rc=1; }
    fi

    # After the service is down, so nothing holds what is being unbound open
    while IFS= read -r spec; do
      [[ -n "$spec" ]] || continue
      dep=$(dep_canon "$id" "$spec") || continue
      has_hook unbind "$dep" || continue
      [[ -n "$(project_containers "$dep")" ]] || continue
      run_hook unbind "$id" "$dep" "$spec" >&2 || { anfs_warn "unbinding $dep for $id failed"; rc=1; }
    done < <(service_deps "$id")
    edges_remove "$id" || rc=1

    remove_data_dir "$(svc_volumes "$id")" || { anfs_warn "could not delete $id's data"; rc=1; }
    svc_forget "$id"
    rm -f "$(override_file "$id")" "$(ONEOFF=true override_file "$id")"
    # what pcm recorded for it (a tunnel token: fetched again on the next up)
    rm -rf "$(pcm_state_dir "$id")"
    snapshot_forget "$id"
    # the packages it asked for (container.yml depends:), now nothing of it runs
    release_packages "$id" || rc=1
  done
  return $rc
}
