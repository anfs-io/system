#!/usr/bin/env bash
# pcm library: x-pcm.depends_on: resolution, binding, start and shutdown order
# Sourced by ~/.local/bin/pcm; defines functions only.

# Services listed in x-pcm.depends_on (list or map form), as written, then the implicit ones of a
# service with x-pcm.ingress that it doesn't name already: the active proxy (ingress.sh) and what
# its hosts' edges run (edges.sh)
service_deps() {
  local deps implicit
  deps=$(declared_deps "$1")
  [[ -z "$deps" ]] || echo "$deps"
  has_ingress "$1" || return 0
  while IFS= read -r implicit; do
    [[ -n "$implicit" && "$(svc_name "$implicit")" != "$(svc_name "$1")" ]] || continue
    [[ $'\n'"$deps"$'\n' == *$'\n'"$(svc_name "$implicit")"$'\n'* || $'\n'"$deps"$'\n' == *$'\n'"$implicit"$'\n'* ]] && continue
    echo "$implicit"
    deps+=$'\n'"$implicit"
  done < <(ingress_dep "$1"; edge_deps "$1")
  return 0
}

# Only the services listed in x-pcm.depends_on, as written (`pcm run`: a one-off gets no route,
# so it needs no proxy or edge)
declared_deps() {
  yq eval '.["x-pcm"].depends_on | select(. != null) | ((select(tag == "!!seq") | .[]), (select(tag == "!!map") | keys | .[]))' "$(compose_file "$1")"
}

# Ids of service $1's dependencies. Unknown ones are skipped.
dep_ids() {
  local spec
  while IFS= read -r spec; do
    [[ -n "$spec" ]] && dep_canon "$1" "$spec"
  done < <(service_deps "$1")
  return 0
}

# key=value settings service $1 declares for dependency $2 (as written; map form only). For its
# implicit proxy dependency, the ingress (ingress_args).
dep_settings() {
  if is_ingress_dep "$1" "$2"; then
    ingress_args "$1"
    return 0
  fi
  yq eval ".[\"x-pcm\"].depends_on | select(tag == \"!!map\") | .[\"$2\"] | select(tag == \"!!map\") | to_entries | .[] | .key + \"=\" + (.value | tostring)" "$(compose_file "$1")"
}

# Hooks a resource may ship for the services that depend on it, each an executable file in
# its directory, run from there under varlock with the dependency's resolved env:
#   bind    on `up` of a dependent, once the dependency is healthy; prints KEY=VALUE
#   unbind  on `remove` of a dependent, after it is down; undoes what bind created (not on
#           `down`: a dependent that is stopped keeps its data and its credentials)
# Both get the dependent's settings for it (x-pcm.depends_on map form) as key=value args, and
# ANFS_PCM_SERVICE, ANFS_PCM_PROJECT (the dependency) and ANFS_PCM_DEPENDENT (the service) in the environment.
# A proxy's hooks get the service's ingress as their settings instead (ingress.sh). `pcm bind`
# and `pcm unbind` run them for a consumer that is not a pcm resource (bind.sh).

has_hook() {
  [[ -x "$(svc_dir "$2")/$1" ]]
}

# Run hook $1 of service $2 for a dependent named $3 (a pcm service's name, or what `pcm bind
# --as` says), with the key=value settings $4.... Prints the hook's stdout. `up`, `remove` and
# `pcm bind` all run hooks here. The service's secrets are varlock's (its .env.schema's
# @sensitive), so varlock masks them in what a hook prints, not anfs_mask (pcm never holds the
# values): stdout is left unredacted only for the hooks whose stdout pcm reads (bind's KEY=VALUE
# lines, the connection details; labels'; upgrade_check's steps), never for one whose output
# reaches a person or a log (unbind, upgrade) (anfs-atrus)
hook_run() {
  local hook_name="$1" dep="$2" dependent="$3" hook
  local -a redact=()
  shift 3
  hook="$(svc_dir "$dep")/$hook_name"
  [[ -x "$hook" ]] || return 0
  case "$hook_name" in bind|labels|upgrade_check) redact=(--no-redact-stdout) ;; esac
  (
    export ANFS_PCM_SERVICE="$(svc_name "$dep")" ANFS_PCM_PROJECT="$(project_name "$dep")" ANFS_PCM_DEPENDENT="$dependent"
    service_run "$dep" "${redact[@]}" -- "$hook" "$@"
  )
}

# Run hook $1 of dependency $3 for service $2, whose depends_on names it as $4
run_hook() {
  local hook_name="$1" service="$2" dep="$3" spec="$4" line
  local -a settings=()
  while IFS= read -r line; do
    [[ -n "$line" ]] && settings+=("$line")
  done < <(dep_settings "$service" "$spec")
  # a bind or unbind takes what the dependency's container.yml bind: declares (manifest.sh)
  if [[ "$hook_name" == bind || "$hook_name" == unbind ]] && has_hook "$hook_name" "$dep" &&
    ! bind_check "$dep" "$hook_name" "${settings[@]}"; then
    anfs_warn "$(svc_name "$service")'s x-pcm.depends_on: $BIND_CHECK_ERR"
    return 1
  fi
  hook_run "$hook_name" "$dep" "$(svc_name "$service")" "${settings[@]}"
}

# The KEY=VALUE lines of a bind hook's output (stdin); anything else it printed is dropped
hook_pairs() {
  local line
  while IFS= read -r line; do
    [[ "$line" =~ ^[A-Z][A-Z0-9_]*= ]] && printf '%s\n' "$line"
  done
  return 0
}

# Run dependency $2's bind hook for service $1 ($3: the spec as written).
# Hook output lines KEY=VALUE are appended to PROVISIONED as ANFS_PCM_<DEP>_<KEY>=VALUE, or
# under the role's prefix when the dependency provides one (ANFS_PCM_INGRESS_URL from the proxy):
# public context values pcm gives what it runs (anfs-xgpo4).
bind_dep() {
  local service="$1" dep="$2" spec="$3" output line
  has_hook bind "$dep" || return 0
  output=$(run_hook bind "$service" "$dep" "$spec") || {
    anfs_warn "binding $dep for $service failed"
    return 1
  }

  local prefix var role public=""
  role=$(service_role "$dep")
  prefix=$(role_prefix "$role")
  [[ -n "$prefix" ]] || prefix="ANFS_PCM_$(tr '[:lower:]-' '[:upper:]_' <<< "$(svc_name "$dep")")_"
  # An edge publishing the first host knows its public URL; the proxy only knows the local one
  [[ "$role" == proxy ]] && public=$(ingress_public_url "$service")
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ -n "$public" && "$line" == URL=* ]] && line="URL=$public"
    var="$prefix${line%%=*}"
    [[ -n "${!var+x}" ]] && continue  # a value already in the environment wins
    PROVISIONED+=("$var=${line#*=}")
  done < <(hook_pairs <<< "$output")
}

# A dependency's failed line, in an up a person runs (_PCM_ITEMS)
_pcm_dep_failed() { ! ${_PCM_ITEMS:-false} || _pcm_item "$1" failed "$2"; }

# Start and bind a service's x-pcm dependencies (recursively).
# Leaves the provisioned env for the service in PROVISIONED. $3 `declared`: only the ones
# x-pcm.depends_on lists, for the service itself (`pcm run`); its dependencies' in full.
start_deps() {
  local service="$1" chain="${2:-}" lister=service_deps
  local -a specs=() collected=() picked=()
  local spec dep
  [[ "${3:-}" == declared ]] && lister=declared_deps

  if [[ " $chain " == *" $service "* ]]; then
    anfs_warn "dependency cycle:$chain $service"
    return 1
  fi

  while IFS= read -r spec; do
    [[ -n "$spec" ]] && specs+=("$spec")
  done < <("$lister" "$service")

  for spec in "${specs[@]}"; do
    if ! dep=$(dep_canon "$service" "$spec"); then
      anfs_warn "$service: $(dep_unknown "$service" "$spec")"
      return 1
    fi

    local verb=running
    if $PCM_PLAN && pcm_plan_up "$dep"; then
      pcm_plan keep "$dep (started above; $service depends on it)"
    elif [[ -n "$(project_containers "$dep")" ]]; then
      check_not_running_elsewhere "$dep" || { _pcm_dep_failed "$dep" "another resource runs"; return 1; }
      ! $PCM_PLAN || pcm_plan keep "$dep (running; $service depends on it)"
    else
      edges_add "$dep" || { _pcm_dep_failed "$dep" "its edge"; return 1; }
      start_deps "$dep" "$chain $service" || return 1
      ${_PCM_ITEMS:-false} || $PCM_PLAN || anfs_note "starting $dep (required by $service)"
      AS_DEPENDENCY=true compose_flags "$dep" || { _pcm_dep_failed "$dep" "its compose flags"; return 1; }
      ensure_mount_dirs "$dep"
      if $PCM_PLAN; then
        pcm_plan start "$dep ($service depends on it: podman compose up -d)"
        PCM_PLAN_SAID+=("up:$dep")
      elif ${_PCM_ITEMS:-false}; then
        local rc=0
        anfs_run "up $dep" -- _pcm_compose_up_split "$dep" "${FLAGS[@]}" up -d || rc=$?
        (( rc == 0 )) || { _pcm_dep_failed "$dep" "podman compose up exited $rc"; return 1; }
      else
        _pcm_compose_up_split "$dep" "${FLAGS[@]}" up -d || return 1
      fi
      verb=started
    fi
    # -n: its bind hook would run once it is healthy; nothing waits, nothing runs
    if $PCM_PLAN; then
      ! has_hook bind "$dep" || pcm_plan bind "$dep for $service, once healthy (its bind hook$(dep_settings "$service" "$spec" | paste -sd ' ' - | sed 's/^./: &/'))"
      continue
    fi

    wait_healthy "$dep" || { _pcm_dep_failed "$dep" "not healthy after ${ANFS_PCM_HEALTH_TIMEOUT}s"; return 1; }
    PROVISIONED=()
    bind_dep "$service" "$dep" "$spec" || { _pcm_dep_failed "$dep" "its bind hook for $(svc_name "$service")"; return 1; }
    if ${_PCM_ITEMS:-false}; then
      _pcm_item "$dep" "$verb"
      [[ "$verb" != started ]] || _pcm_optional_said "$dep"
      _pcm_privileges "$dep"
    fi
    collected+=("${PROVISIONED[@]}")
  done

  PROVISIONED=("${collected[@]}")
}

# Append $1 and its x-pcm dependencies (recursively) to CLOSURE
dep_closure() {
  local dep
  local -a deps=()
  if [[ " ${CLOSURE[*]-} " == *" $1 "* ]]; then return 0; fi
  CLOSURE+=("$1")
  while IFS= read -r dep; do
    [[ -n "$dep" ]] && deps+=("$dep")
  done < <(dep_ids "$1")
  for dep in "${deps[@]}"; do
    dep_closure "$dep"
  done
  return 0
}

# Services whose x-pcm.depends_on includes $1
service_dependents() {
  local svc
  local deps
  while IFS= read -r svc; do
    # Not `dep_ids | grep -q`: grep exits at the first match, and under pipefail the SIGPIPE
    # dep_ids then takes on a later dependency makes the match look like a miss
    deps=$'\n'"$(dep_ids "$svc")"$'\n'
    [[ "$deps" == *$'\n'"$1"$'\n'* ]] && echo "$svc"
  done < <(effective_ids)
  return 0
}

# Whether a resource names service $1 in its x-pcm.depends_on (declared_deps: not the implicit
# proxy and edges, which join the shared network as role providers). Reads only the compose files
# that say depends_on at all
service_is_dependency() {
  local svc spec
  while IFS= read -r svc; do
    [[ "$svc" != "$1" ]] && grep -q 'depends_on' "$(compose_file "$svc")" 2>/dev/null || continue
    while IFS= read -r spec; do
      [[ -n "$spec" && "$(dep_canon "$svc" "$spec" 2>/dev/null)" == "$1" ]] && return 0
    done < <(declared_deps "$svc" 2>/dev/null)
  done < <(effective_ids)
  return 1
}

# Append to ORDER the running dependents of $1 (recursively, deepest first), then $1.
# Services not in NAMED are only included if running.
shutdown_order() {
  local service="$1" chain="${2:-}" dep
  local -a dependents=()

  if [[ " $chain " == *" $service "* ]]; then
    anfs_warn "dependency cycle:$chain $service"
    return 1
  fi
  if [[ " ${ORDER[*]-} " == *" $service "* ]]; then return 0; fi

  while IFS= read -r dep; do
    [[ -n "$dep" ]] && dependents+=("$dep")
  done < <(service_dependents "$service")

  for dep in "${dependents[@]}"; do
    shutdown_order "$dep" "$chain $service" || return 1
  done

  if [[ "$NAMED" == *" $service "* || -n "$(project_containers "$service")" ]]; then
    ORDER+=("$service")
  fi
}
