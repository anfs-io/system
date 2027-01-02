#!/usr/bin/env bash
# pcm library: up, down and the `podman compose --pcm` wrapper
# Sourced by ~/.local/bin/pcm; defines functions only.

# up and down as a person runs them (cmd_up, cmd_down; 06's A): a line per service, a summary,
# next:, and what podman compose prints in the run's log (anfs_run; -v shows it). The podman
# wrapper and bind keep compose's own output (_PCM_ITEMS unset).
_PCM_ITEMS=false

# A service's line in an up or down: the item, and a failure counted (PCM_FAILED)
_pcm_item() {
  local service="$1" verb="$2"
  shift 2
  [[ " ${PCM_SAID[*]-} " != *" $service "* ]] || return 0
  PCM_SAID+=("$service")
  anfs_item "$service" "$verb" "$@"
  if [[ "$verb" == failed ]]; then PCM_FAILED+=("$service"); else PCM_DONE+=("$service"); fi
}

# Each privilege a service declares, with the reason it was declared: nothing elevated starts
# unannounced
_pcm_privileges() {
  local key reason
  while IFS='|' read -r key reason; do
    [[ -n "$key" ]] && anfs_warn "$1 runs with $key: $reason"
  done < <(declared_privileges "$1")
  return 0
}

# Run a compose subcommand against each named service
# PRE holds compose global options that belong before the subcommand
compose_command() {
  local subcmd="$1"
  shift

  local -a services=() args=() picked=()
  local arg id s
  for arg in "$@"; do
    if [[ "$arg" != -* ]] && id=$(canon "$arg"); then
      # A project's compose service (<project>/<service>, or its plain name) is compose's argument
      if is_project "$id"; then
        s=$(project_svc "$arg")
        [[ -z "$s" ]] || picked+=("$s")
      fi
      in_list "$id" "${services[@]}" || services+=("$id")
    else
      args+=("$arg")
    fi
  done
  # A project named whole, beside its services: all of it
  if [[ -n "$ANFS_PCM_PROJECT" ]] && { in_list "$ANFS_PCM_PROJECT" "$@" || in_list "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT" "$@"; }; then picked=(); fi

  if [[ ${#services[@]} -eq 0 ]]; then
    local w
    for w in "${args[@]}"; do [[ "$w" == -* ]] || anfs_warn "service '$w' not found$(anfs_explicit_hint "$w")"; done
    anfs_next --err "pcm list"
    return 1
  fi

  if [[ "$subcmd" == "up" && " ${args[*]-} " != *" -d "* && " ${args[*]-} " != *" --detach "* ]]; then
    args+=(-d)
  fi

  # up --service: only those compose services, of the one resource named (anfs-epnzw)
  if [[ "$subcmd" == up && -n "${PCM_UP_SERVICES:-}" ]]; then
    (( ${#services[@]} == 1 )) || cli_usage_err "--service: one container at a time, and ${#services[@]} were named (${services[*]})"
    local known
    known=" $(yq -r '.services // {} | keys | .[]' "$(compose_file "${services[0]}")" 2>/dev/null | paste -sd ' ' -) "
    picked=()
    for s in $PCM_UP_SERVICES; do
      [[ "$known" == *" $s "* ]] || cli_usage_err "--service: $(svc_name "${services[0]}") has no compose service '$s' (it has:${known% })"
      in_list "$s" "${picked[@]}" || picked+=("$s")
    done
  fi

  # build: the services as validate sees them, podman there; what they depend on is not built
  if [[ "$subcmd" == "build" ]]; then
    pcm_podman_ready || return 1
    if ! validate_services "${services[@]}"; then
      anfs_warn "not building ${services[*]}: it does not validate"
      anfs_next --err "pcm validate $(_pcm_v_names "${services[@]}")"
      return 1
    fi
  fi

  # up: validate the services and everything they depend on before touching podman (pcm validate
  # container's rules, then installed's: validate.sh)
  if [[ "$subcmd" == "up" ]]; then
    pcm_podman_ready || return 1
    CLOSURE=()
    for arg in "${services[@]}"; do
      dep_closure "$arg"
    done
    export_podman_socket "${CLOSURE[@]}"
    # The packages they depend on (container.yml depends:) first: what they make (anfs/nats's
    # reader file) is what validate then finds and the service mounts
    ensure_packages "${CLOSURE[@]}" || return 1
    if ! validate_services "${CLOSURE[@]}"; then
      anfs_warn "not starting ${services[*]}: it does not validate"
      anfs_next --err "pcm validate $(_pcm_v_names "${CLOSURE[@]}")"
      return 1
    fi
    # what this host has for them: the env through varlock, the allowed mounts, the edges
    if ! validate_host_services "${CLOSURE[@]}"; then
      anfs_warn "not starting ${services[*]}: this host is not ready for it"
      anfs_next --err "pcm installation validate $(_pcm_v_names "${CLOSURE[@]}")"
      return 1
    fi
    # Room for what starts: memory: (container.yml), against the host or the podman machine
    check_memory "${CLOSURE[@]}" || return 1
    check_ports_free "${CLOSURE[@]}" || return 1
    # Nothing elevated starts unannounced (with items: under each service's line)
    if ! $_PCM_ITEMS; then
      for arg in "${CLOSURE[@]}"; do _pcm_privileges "$arg"; done
    fi
  fi

  # down: running dependents are stopped first, which needs --force unless they were named too
  if [[ "$subcmd" == "down" ]]; then
    local force=false
    local -a kept=()
    for arg in "${args[@]}"; do
      if [[ "$arg" == "--force" ]]; then force=true; else kept+=("$arg"); fi
    done
    args=("${kept[@]}")

    NAMED=" ${services[*]} "
    ORDER=()
    for arg in "${services[@]}"; do
      shutdown_order "$arg" || return 1
    done

    local -a dependents=()
    for arg in "${ORDER[@]}"; do
      [[ "$NAMED" == *" $arg "* ]] || dependents+=("$arg")
    done
    if [[ ${#dependents[@]} -gt 0 && "$force" != true ]]; then
      anfs_warn "not stopping ${services[*]}: running services depend on it: ${dependents[*]}"
      anfs_warn "stop those first, or pass --force to stop them before ${services[*]}"
      return 1
    fi

    services=("${ORDER[@]}")
  fi

  export_podman_socket "${services[@]}"

  # What is about to happen, when it is more than was named
  local -a named=("${services[@]}")
  PCM_SAID=() PCM_DONE=() PCM_FAILED=()
  if $_PCM_ITEMS; then
    local _ANFS_RUN_DEFER=true extra
    if [[ "$subcmd" == up ]]; then
      named=()
      for arg in "${services[@]}"; do named+=("$arg"); done
      extra=$(( ${#CLOSURE[@]} - ${#services[@]} ))
      (( extra <= 0 )) || anfs_info "Starting ${services[*]} and $extra $( ((extra == 1)) && echo dependency || echo dependencies)"
      anfs_item_width "${CLOSURE[@]}"
    elif [[ "$subcmd" == build ]]; then
      anfs_item_width "${services[@]}"
    else
      named=($NAMED)
      extra=$(( ${#services[@]} - ${#named[@]} ))
      (( extra <= 0 )) || anfs_info "Stopping ${named[*]} and $extra $( ((extra == 1)) && echo dependent || echo dependents)"
      anfs_item_width "${services[@]}"
    fi
  fi

  # One compose invocation per service so each keeps its own project
  local service rc=0 v
  local -a service_args
  for service in "${services[@]}"; do
    service_args=("${args[@]}")
    ! _pcm_picks "$service" || service_args+=("${picked[@]}")
    PROVISIONED=()
    if [[ "$subcmd" == "up" ]]; then
      check_not_running_elsewhere "$service" || { rc=1; ! $_PCM_ITEMS || _pcm_item "$service" failed "another resource runs"; continue; }
      # Before its dependencies start: an edge's own service may need what add sets up
      edges_add "$service" || { rc=1; ! $_PCM_ITEMS || _pcm_item "$service" failed "its edge"; continue; }
      start_deps "$service" || { rc=1; ! $_PCM_ITEMS || _pcm_item "$service" failed "a dependency"; continue; }
      ensure_mount_dirs "$service"
    elif [[ "$subcmd" == "down" && "$NAMED" != *" $service "* ]]; then
      # Options like -v apply only to the services the user named
      $_PCM_ITEMS || $PCM_PLAN || anfs_note "stopping dependent service $service"
      service_args=()
    fi
    # Already down: compose down would print an error per container and for the pod
    if [[ "$subcmd" == "down" && -z "$(project_containers "$service" -a)" ]]; then
      if $PCM_PLAN; then pcm_plan skip "$service (not running)"
      elif $_PCM_ITEMS; then _pcm_item "$service" stopped "(it was not running)"; else anfs_warn "$service is not running"; fi
      v=""
      [[ " ${service_args[*]-} " != *" -v "* && " ${service_args[*]-} " != *" --volumes "* ]] || v=-v
      project_objects_rm "$(svc_name "$service")" $v || { anfs_warn "failed to stop $service; not stopping the rest"; return 1; }
      continue
    fi
    compose_flags "$service" || { rc=1; ! $_PCM_ITEMS || _pcm_item "$service" failed "its compose flags"; continue; }
    if [[ "$subcmd" == build ]] && ! builds_images "$service"; then
      ! $PCM_PLAN || pcm_plan skip "$service (nothing to build: its images are pulled)"
      ! $_PCM_ITEMS || _pcm_item "$service" skipped "(nothing to build: its images are pulled)"
      continue
    fi
    # up: a container on an image its tag no longer names (pcm build since) is made again
    if [[ "$subcmd" == up ]] && _pcm_image_stale "$service"; then
      service_args+=(--force-recreate)
    fi
    # -n: what compose would do to it, said, not done
    if $PCM_PLAN; then
      _pcm_plan_compose "$subcmd" "$service" "${service_args[@]}"
      continue
    fi
    if $_PCM_ITEMS; then
      local crc=0 runner=compose_run
      [[ "$subcmd" != up ]] || runner=_pcm_compose_up
      [[ "$subcmd" != down ]] || runner=_pcm_compose_down
      anfs_run "$subcmd $service" -- "$runner" "$service" "${PRE[@]}" "${FLAGS[@]}" "$subcmd" "${service_args[@]}" || crc=$?
      if (( crc == 0 )); then
        if [[ "$subcmd" == up ]]; then
          _pcm_item "$service" started $(_pcm_up_fact)
          _pcm_optional_said "$service"
          _pcm_privileges "$service"
        elif [[ "$subcmd" == build ]]; then
          _pcm_item "$service" built
        else
          _pcm_item "$service" stopped
        fi
        continue
      fi
      rc=$crc
      if [[ -n "$PCM_UP_MISSING" ]]; then
        _pcm_item "$service" failed "$PCM_UP_MISSING"
      else
        _pcm_item "$service" failed "podman compose $subcmd exited $rc"
      fi
      if [[ "$subcmd" == "down" ]]; then
        _pcm_items_end down "${named[@]}"
        return $rc
      fi
      continue
    fi
    local runner=compose_run
    [[ "$subcmd" != up ]] || runner=_pcm_compose_up_split
    [[ "$subcmd" != down ]] || runner=_pcm_compose_down
    "$runner" "$service" "${PRE[@]}" "${FLAGS[@]}" "$subcmd" "${service_args[@]}" || {
      rc=$?
      # An orderly shutdown stops at the first failure
      if [[ "$subcmd" == "down" ]]; then
        anfs_warn "failed to stop $service; not stopping the rest"
        return $rc
      fi
    }
  done
  ! $_PCM_ITEMS || _pcm_items_end "$subcmd" "${named[@]}"
  return $rc
}

# -n's line for what compose <up|build|down> would do to service $2 (its arguments after):
# up starts or makes its containers (a stale image's again), build builds its images, down stops
# and removes them, a dependent's because it depends on what was named
# Usage: _pcm_plan_compose <subcmd> <service> [compose args]...
_pcm_plan_compose() {
  local subcmd="$1" service="$2" name image
  shift 2
  local given=" $* "
  name=$(svc_name "$service")
  case "$subcmd" in
    up)
      # reset's plan stops it first (PCM_PLAN_SAID's down:<service>): what up finds then is nothing
      if pcm_plan_up "$service"; then
        pcm_plan up "$service (started above, as a dependency: podman compose up -d again changes nothing)"
        return 0
      fi
      PCM_PLAN_SAID+=("up:$service")
      if [[ " ${PCM_PLAN_SAID[*]-} " == *" down:$service "* ]]; then
        pcm_plan create "$service: its containers, again, started (podman compose up -d)"
      elif [[ "$given" == *" --force-recreate "* ]]; then
        pcm_plan recreate "$service: its containers, on the image pcm build made since (podman compose up -d --force-recreate)"
      elif [[ -n "$(project_containers "$service")" ]]; then
        pcm_plan up "$service (running: podman compose up -d makes it match its definition)"
      elif [[ -n "$(project_containers "$service" -a)" ]]; then
        pcm_plan start "$service: its stopped containers (podman compose up -d)"
      else
        if ! is_project "$service" && podman pod exists "pod_$name" 2>/dev/null; then
          pcm_plan remove "pod pod_$name (a failed up's, with no container)"
        fi
        while IFS='|' read -r image _; do
          [[ -z "$image" ]] || podman image exists "$image" 2>/dev/null || pcm_plan build "$image ($service's build:, not built yet)"
        done < <(built_images "$service")
        pcm_plan create "$service: its containers, started (podman compose up -d)"
      fi
      ;;
    build)
      while IFS='|' read -r image _; do
        [[ -z "$image" ]] || pcm_plan build "$image ($service's build:; podman compose build${*:+ $*})"
      done < <(built_images "$service")
      ;;
    down)
      if [[ "$NAMED" == *" $service "* ]]; then
        if [[ "$given" == *" -v "* || "$given" == *" --volumes "* ]]; then
          pcm_plan stop "$service: its containers and named volumes removed (podman compose down -v)"
        else
          pcm_plan stop "$service: its containers removed, its data kept (podman compose down)"
        fi
      else
        pcm_plan stop "$service (running, and it depends on what is stopped: --force)"
      fi
      ;;
  esac
}

# compose up, then the proof: podman compose may exit 0 with the build failed and nothing
# created (anfs-p81v: podman-compose logs "Build command failed", tries to pull, and goes on), so
# up is done only when each of the service's compose services has a container and one runs.
# What is missing goes to stderr (the run's log, whose tail a failed item shows) and to
# PCM_UP_MISSING (the item's reason). Usage: _pcm_compose_up <service> <compose args>...
PCM_UP_MISSING=""
_pcm_compose_up() {
  local service="$1"
  PCM_UP_MISSING=""
  PCM_UP_OPTIONAL_FAILED=()
  # A pod with none of its containers is a leftover (a failed up; one made on cgroupfs before the
  # user's D-Bus, which fails every later up with "cgroup is not set": anfs-fn05): made again
  if [[ -z "$(project_containers "$service" -a)" ]] && ! is_project "$service"; then
    project_objects_rm "$(svc_name "$service")" || echo "pcm: could not remove what $service's last run left (podman pod ls)" >&2
  fi
  _pcm_compose_up_split "$@" || return
  local name want have running=0 c st s
  local -a missing=()
  name=$(svc_name "$service")
  have=$(podman ps -a --filter "label=$PCM_LABEL_NAME=$name" --filter "label!=$PCM_LABEL_ONEOFF" \
    --format '{{.Label "com.docker.compose.service"}} {{.State}}') || have=""
  while read -r c st; do
    [[ -n "$c" ]] || continue
    [[ "$st" != running ]] || running=$((running + 1))
  done <<< "$have"
  # The compose services up must start: those not behind a profile and not optional, or the
  # picked ones (a project's, --service's)
  want=$(_pcm_up_services "$service" false)
  if _pcm_picks "$service"; then want=$(printf '%s\n' "${picked[@]}"); fi
  while read -r s; do
    [[ -n "$s" ]] || continue
    grep -q "^$s " <<< "$have" || missing+=("$s")
  done <<< "$want"
  if (( ${#missing[@]} > 0 )); then
    PCM_UP_MISSING="no container for ${missing[*]}: its build or create failed (podman compose up exited 0)"
  elif (( running == 0 )); then
    PCM_UP_MISSING="no container running: it exited at once (pcm logs $name)"
  else
    return 0
  fi
  echo "pcm: $PCM_UP_MISSING" >&2
  return 1
}

# True when up's picks (picked: a project's compose services named, or --service's) are service
# $1's: only those start. A dependency has none (start_deps)
_pcm_picks() {
  [[ ${#picked[@]} -gt 0 ]] && { is_project "$1" || [[ -n "${PCM_UP_SERVICES:-}" ]]; }
}

# The compose services of service $1 that are not behind a profile, one a line: with <optional>
# true those its container.yml marks optional (services: {<name>: {optional: true}}), with false
# the others. Usage: _pcm_up_services <service> true|false
_pcm_up_services() {
  local opt s
  opt=" $(manifest_yq "$1" '.services // {} | to_entries | .[] | select(.value.optional == true) | .key' 2>/dev/null | paste -sd ' ' -) "
  while IFS= read -r s; do
    [[ -n "$s" ]] || continue
    if [[ "$opt" == *" $s "* ]]; then [[ "$2" != true ]] || echo "$s"
    elif [[ "$2" == false ]]; then echo "$s"
    fi
  done < <(yq -r '.services // {} | to_entries | .[] | select((.value.profiles // []) | length == 0) | .key' "$(compose_file "$1")" 2>/dev/null)
  return 0
}

# The compose services of service $1 marked optional (its container.yml's services: {<name>:
# {optional: true}}), one a line, those behind a profile left out: up starts them when it can,
# and their failure is said, never the service's (anfs-epnzw)
optional_services() { _pcm_up_services "$1" true; }

# compose up for service $1 (compose's arguments after it), its optional compose services apart:
# the others in one up, whose failure is the up's, then each optional one alone, its failure said
# on stderr (the run's log) and kept in PCM_UP_OPTIONAL_FAILED. With picks (_pcm_picks) or no
# optional service it is one compose up: what is named is not optional.
# Usage: _pcm_compose_up_split <service> <compose args>...
PCM_UP_OPTIONAL_FAILED=()
_pcm_compose_up_split() {
  local service="$1" s
  local -a opt=() req=()
  PCM_UP_OPTIONAL_FAILED=()
  if ! _pcm_picks "$service"; then
    while IFS= read -r s; do [[ -z "$s" ]] || opt+=("$s"); done < <(optional_services "$service")
  fi
  (( ${#opt[@]} > 0 )) || { compose_run "$@"; return; }
  while IFS= read -r s; do [[ -z "$s" ]] || req+=("$s"); done < <(_pcm_up_services "$service" false)
  if (( ${#req[@]} > 0 )); then compose_run "$@" "${req[@]}" || return; fi
  for s in "${opt[@]}"; do
    compose_run "$@" "$s" && continue
    PCM_UP_OPTIONAL_FAILED+=("$s")
    echo "pcm: $(svc_name "$service")'s optional service $s did not start (podman compose up $s failed); the rest runs" >&2
  done
  return 0
}

# What an up said of service $1's optional services that did not start: a warning each, naming
# their logs
_pcm_optional_said() {
  local s
  for s in "${PCM_UP_OPTIONAL_FAILED[@]}"; do
    anfs_warn "$(svc_name "$1"): its optional service $s did not start (pcm logs $(svc_name "$1") -s $s); the rest runs"
  done
  return 0
}

# compose down, then what it left: a stopped container (a crash-looping restart: policy) pins
# its image, so podman rmi and a rebuild's new image would fail on it (anfs-bt32)
_pcm_compose_down() {
  local service="$1" c
  compose_run "$@" || return
  # Some of a project's services: the others' containers are not this down's
  ! is_project "$service" || [[ ${#picked[@]} -eq 0 ]] || return 0
  for c in $(project_containers "$service" -a); do
    podman rm -f "$c" >/dev/null || { echo "pcm: could not remove $c" >&2; return 1; }
  done
  return 0
}

# True when a container of service $1 runs an image other than the one its image name (tag)
# names now: pcm build made a new one, and compose up alone would start the old container again
# (anfs-bt32)
_pcm_image_stale() {
  local c img ref now
  for c in $(project_containers "$1" -a); do
    read -r img ref < <(podman inspect --format '{{.Image}} {{.ImageName}}' "$c" 2>/dev/null) || continue
    [[ -n "$img" && -n "$ref" ]] || continue
    now=$(podman image inspect --format '{{.Id}}' "$ref" 2>/dev/null) || continue
    [[ -z "$now" || "$now" == "$img" ]] || return 0
  done
  return 1
}

# The fact on an up's line: the URL its ingress was given (PROVISIONED)
_pcm_up_fact() {
  local p
  for p in "${PROVISIONED[@]}"; do
    [[ "$p" != ANFS_PCM_INGRESS_URL=* ]] || { echo "${p#*=}"; return 0; }
  done
}

# The end of an up or down: a summary when more than one service or a failure, then next:
# (an up's logs, or the failed one again with -v). Usage: _pcm_items_end <up|down> <named>...
_pcm_items_end() {
  local subcmd="$1" verb=Started word=services
  shift
  case "$subcmd" in down) verb=Stopped ;; build) verb=Built ;; esac
  local n=$(( ${#PCM_DONE[@]} + ${#PCM_FAILED[@]} ))
  (( n != 1 )) || word=service
  if (( ${#PCM_FAILED[@]} > 0 )); then
    anfs_summary "$verb ${#PCM_DONE[@]} of $n $word"
    anfs_next "pcm $subcmd -v ${PCM_FAILED[0]#*/}"
  else
    (( n <= 1 )) || anfs_summary "$verb $n $word"
    [[ "$subcmd" != up || $# -eq 0 ]] || anfs_next "pcm logs ${1#*/} -f"
  fi
}

# Internal: entry point for `podman compose --pcm ...` (--pcm already stripped).
# Falls back to plain compose with a warning when no pcm service is named; logs is cmd_logs.
compose_wrapper() {
  PRE=()
  while [[ $# -gt 0 && "$1" == -* ]]; do PRE+=("$1"); shift; done

  local arg named=false
  for arg in "$@"; do
    is_service "$arg" && { named=true; break; }
  done

  if [[ $# -eq 0 || "$named" == false ]]; then
    anfs_warn "--pcm given but no pcm service named; running plain ${RUNNER[*]}"
    exec "${RUNNER[@]}" "${PRE[@]}" "$@"
  fi

  # logs is `pcm logs` (logs.sh): one service, the rest its options
  if [[ "$1" == logs ]]; then
    shift
    local -a svcs=() rest=()
    for arg in "$@"; do
      if is_service "$arg"; then svcs+=("$arg"); else rest+=("$arg"); fi
    done
    (( ${#svcs[@]} == 1 )) || { anfs_warn "logs: one service at a time (pcm logs <service>)"; return 64; }
    [[ ${#PRE[@]} -eq 0 ]] || anfs_warn "logs: ignoring ${PRE[*]}"
    cli_run logs "${svcs[0]}" "${rest[@]}"
    return
  fi

  compose_command "$@"
}

# True when a service is among the arguments (not only options); none named is the project's
# (project.sh), outside one a usage error
_pcm_named() {
  local a
  for a in "$@"; do [[ "$a" == -* ]] || return 0; done
  return 1
}
# up, build and down; -n (pcm_planning) walks the same steps and prints the plan (plan.sh)
cmd_up() {
  local _PCM_ITEMS=true PCM_UP_SERVICES="${CLI_OPT[service]:-}"
  PCM_UP_SERVICES="${PCM_UP_SERVICES//$'\n'/ }"
  _pcm_named "$@" || { project_default "up needs a <service>" >/dev/null; set -- "$@" "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"; }
  _pcm_compose_cmd up "$@"
}
cmd_build() {
  local _PCM_ITEMS=true
  _pcm_named "$@" || { project_default "build needs a <service>" >/dev/null; set -- "$@" "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"; }
  _pcm_compose_cmd build "$@"
}
cmd_down() {
  local _PCM_ITEMS=true
  _pcm_named "$@" || { project_default "down needs a <service>" >/dev/null; set -- "$@" "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"; }
  # --force is pcm's (dependents stop first), read by compose_command among the arguments
  if ${CLI_OPT[force]:-false}; then _pcm_compose_cmd down --force "$@"; else _pcm_compose_cmd down "$@"; fi
}

# compose_command <subcmd> <args>, or under -n its plan: the head (unless a plan is open: install's
# and reset's up), each step's line, the foot. Usage: _pcm_compose_cmd <subcmd> <args>...
_pcm_compose_cmd() {
  pcm_planning || { compose_command "$@"; return; }
  local PCM_PLAN=true _PCM_ITEMS=false rc=0 head=false
  ! pcm_plan_head "$*" || head=true
  compose_command "$@" || rc=$?
  ! $head || pcm_plan_end
  return "$rc"
}
