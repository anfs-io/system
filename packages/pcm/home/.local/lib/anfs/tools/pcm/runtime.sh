#!/usr/bin/env bash
# pcm library: running compose for a service: flags, env, fnox/varlock, health, mounts
# Sourced by ~/.local/bin/pcm; defines functions only.

compose_file() {
  if is_project "$1"; then echo "$PCM_PROJECT_FILE"; else echo "$(svc_dir "$1")/compose.yml"; fi
}

# container.yml's overrides: compose files of the resource's own, beside its compose.yml, that compose
# merges after it (and before pcm's generated override). Each name may hold ${VAR}, expanded
# with the service's env, so a setting picks the file (telemetry's
# grafana-socket.${GRAFANA_SOCKET}.yml: the published port is in the false one). The entries as
# written, one a line
compose_override_specs() {
  manifest_yq "$1" '.overrides // [] | .[]'
}

# The paths of service $1's override files, their names expanded (its env loaded: load_env),
# whether or not they exist (validate says which do not)
compose_overrides() {
  local spec dir
  dir=$(dirname "$(compose_file "$1")")
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    echo "$dir/$(expand_vars "$1" "$spec")"
  done < <(compose_override_specs "$1")
}

# The compose files that exist for service $1, in compose's order: compose.yml, its overrides.
# What a reader of the merged resource (mounts, ports, privileges) goes through
compose_files() {
  local f
  compose_file "$1"
  while IFS= read -r f; do
    [[ -f "$f" ]] && echo "$f"
  done < <(compose_overrides "$1")
  return 0
}

# Everything pcm creates carries these labels (set by the override compose_flags writes):
#   io.pcm.id      source/name of the resource it was started from (@/<project>: a project's)
#   io.pcm.name    the service name, its runtime identity
#   io.pcm.source  the source
#   io.pcm.oneoff  "true" on a one-off from `pcm run` (run.sh), and only there
# and runs as compose project <name>: pcm passes -p, so a resource's `name:` is ignored.
PCM_LABEL_ID=io.pcm.id
PCM_LABEL_NAME=io.pcm.name
PCM_LABEL_SOURCE=io.pcm.source
PCM_LABEL_ONEOFF=io.pcm.oneoff

# Compose project name: the service name
project_name() {
  svc_name "$1"
}

# Names of the containers of service $1's name, whichever resource started them ([-a]: stopped
# too). Its own containers: `pcm run`'s one-offs are not the service running
project_containers() {
  local all=()
  [[ "${2:-}" == "-a" ]] && all=(-a)
  podman ps "${all[@]}" --filter "label=$PCM_LABEL_NAME=$(svc_name "$1")" \
    --filter "label!=$PCM_LABEL_ONEOFF" --format '{{.Names}}'
}

# What compose down removes besides the containers, for project $1 (a service name) once it has
# none: its pod (podman-compose's default, pod_<project>), its networks and, with -v, its named
# volumes; each only if it exists. Compose down itself would still stop and remove every container
# it defines and print podman's "no container with name or ID" and "no such pod" for each
# (r-20261022-5). A podman that fails is an error, not "nothing there".
project_objects_rm() {
  local project="$1" volumes="${2:-}" rc=0 st=0 obj objs
  podman pod exists "pod_$project" || st=$?
  case $st in
    0) if $PCM_PLAN; then pcm_plan remove "pod pod_$project (left with no container)"
       else podman pod rm -f "pod_$project" >/dev/null || rc=1; fi ;;
    1) ;;
    *) return 1 ;;
  esac
  objs=$(podman network ls -q --filter "label=com.docker.compose.project=$project") || return 1
  for obj in $objs; do
    if $PCM_PLAN; then pcm_plan remove "network $obj ($project's, left)"; else podman network rm -f "$obj" >/dev/null || rc=1; fi
  done
  if [[ "$volumes" == -v ]]; then
    objs=$(podman volume ls -q --filter "label=com.docker.compose.project=$project") || return 1
    for obj in $objs; do
      if $PCM_PLAN; then pcm_plan remove "volume $obj ($project's: -v)"; else podman volume rm -f "$obj" >/dev/null || rc=1; fi
    done
  fi
  return $rc
}

# The pcm id a container was started from
container_pcm_id() {
  podman inspect --format "{{index .Config.Labels \"$PCM_LABEL_ID\"}}" "$1" 2>/dev/null
}

# Refuse to start service $1 while its name runs from another resource (e.g. other/postgres
# while anfs/postgres is up). One service of a name runs at a time.
check_not_running_elsewhere() {
  local id="$1" container running
  container=$(project_containers "$id" | head -n1) || true
  [[ -n "$container" ]] || return 0
  running=$(container_pcm_id "$container") || true
  [[ -z "$running" || "$running" == "$id" ]] && return 0
  anfs_warn "$(svc_name "$id") is already running from $running; stop it first (pcm down $(svc_name "$id"))"
  return 1
}

# The generated override for service $1; a one-off's (ONEOFF=true, run.sh) is its own file,
# so a concurrent up or down reads the service's
override_file() {
  local kind=override
  [[ "${ONEOFF:-}" == true ]] && kind=run.override
  if is_project "$1"; then echo "$ANFS_PCM_CACHE_HOME/projects/$(svc_name "$1").$kind.yml"
  else echo "$ANFS_PCM_CACHE_HOME/$(svc_name "$1").$kind.yml"
  fi
}

# Resolve compose -f flags for a service into FLAGS: its compose.yml, then a generated override
# that labels every compose service and, when attached, joins the shared network. With
# ONEOFF=true (`pcm run`), the one-off's: labelled io.pcm.oneoff, and without the ingress
# labels and the network alias, which would make the proxy and the network's DNS send the
# service's traffic to it
compose_flags() {
  local service="$1" name
  local file
  file=$(compose_file "$service")
  name=$(svc_name "$service")

  FLAGS=(-f "$file")

  # The resource's own overrides (container.yml's overrides), their names from its env
  local ov
  if [[ -n "$(compose_override_specs "$service")" ]]; then
    load_env "$service" 2>/dev/null || true
    while IFS= read -r ov; do
      [[ -f "$ov" ]] || { anfs_warn "$name: container.yml: overrides: no $(basename "$ov") beside its compose.yml (pcm validate $name)"; return 1; }
      FLAGS+=(-f "$ov")
    done < <(compose_overrides "$service")
  fi

  # The shared network: a service with pcm dependencies joins it, and so does each dependency,
  # so a dependent reaches its dependencies' containers by name whichever started first
  # (anfs-38x8q): one a resource names in its depends_on (service_is_dependency), or one
  # start_deps starts for a dependent (AS_DEPENDENCY: a project's, which no resource names).
  # ANFS_PCM_ATTACHED_SERVICES (by name or source/name) attaches any other.
  local attached=false network="" s
  for s in ${ANFS_PCM_ATTACHED_SERVICES-postgres valkey}; do
    [[ "$s" == "$name" || "$s" == "$service" ]] && attached=true
  done
  [[ "${AS_DEPENDENCY:-}" == true ]] && attached=true
  [[ "$attached" == true || -z "$(service_deps "$service")" ]] || attached=true
  [[ "$attached" == true ]] || ! service_is_dependency "$service" || attached=true
  # A role provider (the proxy) reaches the services that use it over the shared network
  [[ -n "$(service_role "$service")" ]] && attached=true
  if [[ "$attached" == true ]]; then
    network="${ANFS_PCM_SHARED_NETWORK:-dev-net}"
    if $PCM_PLAN; then
      # -n: said once, whichever service would make it
      podman network exists "$network" 2>/dev/null || ! pcm_plan_once "network:$network" ||
        pcm_plan create "network $network (the shared network $name joins)"
    else
      podman network exists "$network" 2>/dev/null || podman network create "$network" >/dev/null || return 1
    fi
  fi
  # -n: no override is written (compose does not run)
  ! $PCM_PLAN || return 0

  # The ingress hosts may come from the service's env
  has_ingress "$service" && { load_env "$service" 2>/dev/null || true; }

  # A role provider is reachable on the shared network by its name (http://traefik:80 for an
  # edge), whatever the compose provider names its container. One compose service only, so the
  # alias is unambiguous.
  local alias="" oneoff=false
  [[ "${ONEOFF:-}" == true ]] && oneoff=true
  if ! $oneoff && [[ -n "$network" && -n "$(service_role "$service")" && "$(yq eval '.services // {} | length' "$file")" == 1 ]]; then
    alias="$name"
  fi

  # Compose providers run as separate processes, so the override must be a real file.
  # Labels are in map form; compose merges them with the resource's own (list or map).
  # Attached services keep the project's default network; podman-compose requires it declared.
  local override key
  override=$(override_file "$service")
  mkdir -p "$(dirname "$override")"
  plugin_override "$service"
  {
    echo "services:"
    while IFS= read -r key; do
      [[ -n "$key" ]] || continue
      printf '  %s:\n    labels:\n      %s: "%s"\n      %s: "%s"\n      %s: "%s"\n' "$key" \
        "$PCM_LABEL_ID" "$service" "$PCM_LABEL_NAME" "$name" "$PCM_LABEL_SOURCE" "$(svc_src "$service")"
      if $oneoff; then
        printf '      %s: "true"\n' "$PCM_LABEL_ONEOFF"
      else
        ingress_labels "$service" "$key"
      fi
      if [[ -n "$network" && -n "$alias" ]]; then
        printf '    networks:\n      default: {}\n      %s:\n        aliases:\n          - %s\n' "$network" "$alias"
      elif [[ -n "$network" ]]; then
        printf '    networks:\n      - default\n      - %s\n' "$network"
      fi
      _override_env "$service"
      _override_mount_sets "$service" "$key"
      _override_memory "$service"
      _override_snapshot_image "$service" "$key"
    done < <(yq eval '.services | keys | .[]' "$file")
    [[ -n "$network" ]] && printf 'networks:\n  default: {}\n  %s:\n    external: true\n' "$network"
  } > "$override"

  FLAGS+=(-f "$override")
}

# The volumes container.yml's mounts generates for compose service $2 of service $1, as override lines
_override_mount_sets() {
  local svc="$1" key="$2" set csvc target ro lines=""
  while IFS='|' read -r set csvc target ro; do
    [[ -n "$set" && ( -z "$csvc" || "$csvc" == "$key" ) ]] || continue
    case "$set" in
      anfs-sources) lines+="$(mount_set_anfs_sources "$target" "$ro")"$'\n' ;;
    esac
  done < <(mount_sets "$svc")
  lines+="$(_override_toolkit_volume "$svc")"$'\n'
  lines+="${PLUGIN_VOLUMES:-}"
  [[ -n "${lines//$'\n'/}" ]] || return 0
  printf '    volumes:\n%s' "$lines"
}

# Every anfs source, at <target>/<org>/<dir>, the layout of the host's sources directory
# (sources.sh: gitsrc_subdir; an organisation's default source at <org>/anfs): the clone (or the
# directory a local source links to) resolved, since a link inside the container would point at a
# host path
mount_set_anfs_sources() {
  local target="${1%/}" ro="$2" i name dir suffix=""
  [[ "$ro" == true ]] && suffix=":ro"
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    dir=$(cd -P "$(gitsrc_dir "$name")" 2>/dev/null && pwd) || continue
    gitsrc_subdir "$name"
    printf '      - "%s:%s/%s%s"\n' "$dir" "$target" "$REPLY" "$suffix"
  done
}

# --- toolkit: the toolkit's API (anfs rpc), for a service whose container.yml asks ------------
# macOS: the socket is TCP on the host's loopback, which a container reaches at
# host.containers.internal; the grant's token is in the environment compose runs with
# (compose_run), and the override says only ${ANFS_RPC_TOKEN}: never the token on disk.
# Linux: the grant's unix socket (rpc.sock, rpc-write.sock) mounted at /run/anfs/rpc.sock.

# read, write, or empty
toolkit_grant() { manifest_get "$1" toolkit; }

_toolkit_macos() { [[ "${_PCM_TOOLKIT_OS:-$OSTYPE}" == darwin* || "${_PCM_TOOLKIT_OS:-}" == macos ]]; }

# The socket's port, as anfs/core wrote it
toolkit_port() {
  local f="$ANFS_STATE_HOME/rpc/port"
  if [[ -s "$f" ]]; then cat "$f"; else echo "${ANFS_RPC_PORT:-47100}"; fi
}

# The host's socket for grant $1
toolkit_socket() {
  local name=rpc.sock
  [[ "$1" == write ]] && name=rpc-write.sock
  echo "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/anfs/$name"
}

# Service $1's grant's token (macOS), or fails with a warning when anfs/core made none
toolkit_token() {
  local g f
  g=$(toolkit_grant "$1")
  [[ -n "$g" ]] && _toolkit_macos || return 1
  f="$ANFS_STATE_HOME/rpc/token.$g"
  [[ -s "$f" ]] || { anfs_warn "$1 asks for toolkit: $g, but there is no $(tilde "$f") (ppm install anfs/core)"; return 1; }
  cat "$f"
}

_override_toolkit_env() {
  [[ -n "$(toolkit_grant "$1")" ]] || return 0
  if _toolkit_macos; then
    printf '      ANFS_RPC_URL: "tcp://host.containers.internal:%s"\n      ANFS_RPC_TOKEN: "${ANFS_RPC_TOKEN:-}"\n' "$(toolkit_port)"
  else
    printf '      ANFS_RPC_URL: "unix:///run/anfs/rpc.sock"\n'
  fi
}

# The override's one environment: block for service $1: the toolkit's and the plugins' (PLUGIN_ENV,
# from plugin_override)
_override_env() {
  local lines
  lines="$(_override_toolkit_env "$1")"$'\n'"${PLUGIN_ENV:-}"
  [[ -n "${lines//$'\n'/}" ]] || return 0
  printf '    environment:\n%s' "$lines"
}

_override_toolkit_volume() {
  local g
  g=$(toolkit_grant "$1")
  [[ -n "$g" ]] && ! _toolkit_macos || return 0
  printf '      - "%s:/run/anfs/rpc.sock"\n' "$(toolkit_socket "$g")"
}

# The image a snapshot saved for compose service $2, while service $1 runs from a snapshot
_override_snapshot_image() {
  local image
  image=$(snapshot_active_image "$1" "$2") || return 0
  printf '    image: "%s"\n' "$image"
}

# True if a fnox config applies to service directory $1
uses_fnox() {
  local dir name
  for dir in "$1" "$ANFS_PCM_CONFIG_HOME" "$_PCM_CONTAINERS_DIR"; do
    for name in fnox.toml .fnox.toml fnox.local.toml; do
      [[ -f "$dir/$name" ]] && return 0
    done
  done
  return 1
}

# Service $1's settings on this machine: $_PCM_CONTAINERS_DIR/<name>/local.env. Keyed by the
# name, so it applies to whichever source's resource of the name wins; beside a local
# resource's compose.yml it is the same file
pcm_local_env() {
  if is_project "$1"; then echo "$ANFS_PCM_CONFIG_HOME/projects/$(svc_name "$1")/local.env"
  else echo "$_PCM_CONTAINERS_DIR/$(svc_name "$1")/local.env"
  fi
}

# What pcm itself recorded for service $1 on this machine: $ANFS_PCM_STATE_HOME/containers/<name>/
# state.env (mode 0600: the cloudflare-tunnel edge's TUNNEL_TOKEN, fetched and fetched again, and
# anfs/postgres's bind's ROLE_PASSWORD_<role>, generated once: STATE, not the person's
# local.env). Keyed by the name, like local.env
pcm_state_env() {
  echo "$(pcm_state_dir "$1")/state.env"
}
# What pcm records for service $1: $ANFS_PCM_STATE_HOME/containers/<name>, a project's
# $ANFS_PCM_STATE_HOME/projects/<project>
pcm_state_dir() {
  if is_project "$1"; then echo "$ANFS_PCM_STATE_HOME/projects/$(svc_name "$1")"
  else echo "$ANFS_PCM_STATE_HOME/containers/$(svc_name "$1")"
  fi
}

# Export service $1's local.env, then its state.env (KEY=VALUE lines, read by lib/anfs's
# anfs_conf_read, never sourced; nothing expanded), each name only when it is not set yet: they
# sit where a .env would, so environment > local.env > state.env > the .env.schema defaults
export_env_overrides() {
  local file key val
  for file in "$(pcm_local_env "$1")" "$(pcm_state_env "$1")"; do
    [[ -f "$file" ]] || continue
    while IFS=$'\t' read -r key val; do
      [[ -n "${!key+x}" ]] || export "$key=$val"
    done < <(anfs_conf_read "$file")
  done
}

# Run a command from service $1's directory with PROVISIONED and the local env overrides
# exported and, when fnox is installed and configured, fnox secrets loaded
in_service_dir() {
  local dir id="$1"
  dir=$(svc_dir "$id")
  shift
  (
    cd "$dir"
    [[ ${#PROVISIONED[@]} -eq 0 ]] || export "${PROVISIONED[@]}"
    export_env_overrides "$id"
    # its own volumes' directory, what its definition's ${ANFS_PCM_VOLUMES_DIR} names (sources.sh)
    if ! is_project "$id"; then
      ANFS_PCM_VOLUMES_DIR="$(svc_volumes_home "$id")"
      export ANFS_PCM_VOLUMES_DIR _PCM_VOLUMES_OF="$id"
    fi
    if command -v fnox >/dev/null 2>&1 && uses_fnox "$dir"; then
      exec fnox exec -- "$@"
    fi
    exec "$@"
  )
}

# Run a command for service $1 with its env resolved and validated by varlock.
# varlock refuses a directory with nothing to load, so a service without an
# .env.schema (one whose compose.yml uses no variables) runs the command as is.
# Extra `varlock run` options may come before a `--`.
service_run() {
  local service="$1"
  shift
  local -a opts=()
  while [[ $# -gt 0 && "$1" != "--" ]]; do opts+=("$1"); shift; done
  [[ "${1:-}" == "--" ]] && shift

  if [[ -f "$(svc_dir "$service")/.env.schema" ]]; then
    in_service_dir "$service" varlock run --inject vars "${opts[@]}" -- "$@"
  else
    in_service_dir "$service" "$@"
  fi
}

# Run compose for service $1, as project <name>
compose_run() {
  local service="$1" token
  shift
  # The toolkit's token, in compose's environment only (the override says ${ANFS_RPC_TOKEN})
  if token=$(toolkit_token "$service"); then
    ANFS_RPC_TOKEN="$token" service_run "$service" -- "${RUNNER[@]}" -p "$(svc_name "$service")" "$@"
  else
    service_run "$service" -- "${RUNNER[@]}" -p "$(svc_name "$service")" "$@"
  fi
}

# Wait until every container in a service's project that has a healthcheck is healthy; an
# optional compose service's (container.yml's services: {<name>: {optional: true}}) is not waited for
wait_healthy() {
  local service="$1" deadline=$((SECONDS + ANFS_PCM_HEALTH_TIMEOUT))
  local name status waiting opt csvc
  opt=" $(optional_services "$service" | paste -sd ' ' -) "
  while true; do
    waiting=""
    while IFS=' ' read -r name csvc; do
      [[ -n "$name" ]] || continue
      [[ -z "$csvc" || "$opt" != *" $csvc "* ]] || continue
      status=$(podman inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$name" 2>/dev/null || true)
      if [[ -n "$status" && "$status" != "healthy" ]]; then
        waiting+=" $name"
        # Rootless podman without systemd timers never runs checks on its own
        podman healthcheck run "$name" >/dev/null 2>&1 || true
      fi
    done < <(if [[ -n "${opt// /}" ]]; then
               podman ps --filter "label=$PCM_LABEL_NAME=$(svc_name "$service")" --filter "label!=$PCM_LABEL_ONEOFF" \
                 --format '{{.Names}} {{.Label "com.docker.compose.service"}}'
             else project_containers "$service"; fi)

    [[ -z "$waiting" ]] && return 0
    if (( SECONDS >= deadline )); then
      anfs_warn "timed out after ${ANFS_PCM_HEALTH_TIMEOUT}s waiting for${waiting} to become healthy"
      return 1
    fi
    sleep 2
  done
}

# Whether this machine can run the podman machine: on macOS, hardware virtualization
# (sysctl kern.hv_support is 1); a Mac VM without nested virtualization has none, and podman's
# machine then fails to start (krunkit exits). Linux runs containers natively: always true.
# pcm_hv_support is the sysctl, a function so tests stub it.
PCM_EX_NO_MACHINE=69
PCM_NO_MACHINE_MSG="this Mac has no hardware virtualization (a VM?), so podman's machine can't run; containers are unavailable here"
pcm_hv_support() { sysctl -n kern.hv_support 2>/dev/null; }
pcm_machine_supported() {
  [[ "$OSTYPE" == darwin* ]] || return 0
  [[ "$(pcm_hv_support)" == 1 ]]
}

# `pcm machine show`: 0 when containers can run here, 69 (said) when they can't (above).
# What anfs install asks before a stack's containers (its package.yml's supported:).
cmd_machine_show() {
  pcm_machine_supported || anfs_fail "$PCM_EX_NO_MACHINE" "$PCM_NO_MACHINE_MSG"
  if [[ "$OSTYPE" == darwin* ]]; then echo "Containers can run here: in podman's machine"
  else echo "Containers can run here: podman runs them natively"; fi
}

# Make sure podman can run containers. On macOS that needs the podman machine VM, which nothing
# creates at install time: the first `pcm up` initializes it and every later one starts it if it
# is stopped, after sizing it to ANFS_PCM_MACHINE_MEMORY. On Linux podman runs natively and there is
# nothing to do.
pcm_podman_ready() {
  command -v podman >/dev/null 2>&1 || { anfs_warn "podman is not installed (it ships with anfs: ppm install anfs/podman)"; return 1; }
  [[ "$OSTYPE" == darwin* ]] || return 0
  pcm_machine_supported || anfs_fail "$PCM_EX_NO_MACHINE" "$PCM_NO_MACHINE_MSG"
  if [[ -n "${ANFS_PCM_MACHINE_MEMORY:-}" && ! "$ANFS_PCM_MACHINE_MEMORY" =~ ^[0-9]+$ ]]; then
    anfs_warn "ANFS_PCM_MACHINE_MEMORY is the podman machine's memory in MiB (e.g. 4096), not '$ANFS_PCM_MACHINE_MEMORY'"
    return 1
  fi
  if [[ -n "$(podman machine list --format '{{.Name}}' 2>/dev/null)" ]]; then
    pcm_machine_memory || return 1
    podman info >/dev/null 2>&1 && return 0
  elif $PCM_PLAN; then
    pcm_plan create "the podman machine (none yet: podman machine init${ANFS_PCM_MACHINE_MEMORY:+ --memory $ANFS_PCM_MACHINE_MEMORY}, once; pcm implode removes it)"
  else
    anfs_note "creating the podman machine (once)"
    # Ours to remove on implode (a machine that was already there is not), recorded before init so
    # a machine that fails to init or start is still removed. "clean": podman had no machine state
    # before this, so implode may delete what podman wrote for it too.
    mkdir -p "$ANFS_PCM_STATE_HOME"
    # A machine's config is a json file; `podman machine list` (above) creates the empty dirs itself
    if ls "${XDG_CONFIG_HOME:-$HOME/.config}"/containers/podman/machine/*/*.json >/dev/null 2>&1; then
      echo existing > "$ANFS_PCM_STATE_HOME/machine-created"
    else
      echo clean > "$ANFS_PCM_STATE_HOME/machine-created"
    fi
    anfs_run "podman machine init" -- podman machine init ${ANFS_PCM_MACHINE_MEMORY:+--memory "$ANFS_PCM_MACHINE_MEMORY"} ||
      { anfs_warn "podman machine init failed"; return 1; }
  fi
  if $PCM_PLAN; then pcm_plan start "the podman machine (not running)"; return 0; fi
  anfs_note "starting the podman machine"
  anfs_run "podman machine start" -- podman machine start || { anfs_warn "podman machine start failed"; return 1; }
}

# Give the podman machine ANFS_PCM_MACHINE_MEMORY MiB when it has another amount. Memory can only be
# set on a stopped machine, so a running one is stopped first, which stops every container in it;
# pcm_podman_ready starts it again. Unset means leave the machine as it is.
pcm_machine_memory() {
  local want="${ANFS_PCM_MACHINE_MEMORY:-}" have running
  [[ -n "$want" ]] || return 0
  have=$(podman machine inspect --format '{{.Resources.Memory}}' 2>/dev/null) || return 0
  [[ "$have" == "$want" ]] && return 0

  if $PCM_PLAN; then
    if [[ "$(podman machine inspect --format '{{.State}}' 2>/dev/null)" == running ]]; then
      running=$(podman ps --format '{{.Names}}' 2>/dev/null | paste -sd ' ' -)
      pcm_plan stop "the podman machine (memory is set on a stopped one)${running:+: these containers stop with it: $running}"
      pcm_plan set "the podman machine's memory: $have to $want MiB (ANFS_PCM_MACHINE_MEMORY)"
      pcm_plan start "the podman machine"
    else
      pcm_plan set "the podman machine's memory: $have to $want MiB (ANFS_PCM_MACHINE_MEMORY)"
    fi
    return 0
  fi
  anfs_warn "the podman machine has $have MiB; ANFS_PCM_MACHINE_MEMORY is $want: resizing it"
  if [[ "$(podman machine inspect --format '{{.State}}' 2>/dev/null)" == running ]]; then
    running=$(podman ps --format '{{.Names}}' 2>/dev/null | paste -sd ' ' -)
    [[ -z "$running" ]] || anfs_warn "restarting the machine stops these containers: $running"
    anfs_run "podman machine stop" -- podman machine stop || { anfs_warn "podman machine stop failed"; return 1; }
  fi
  anfs_run "podman machine set" -- podman machine set --memory "$want" || { anfs_warn "podman machine set --memory $want failed"; return 1; }
}

# Export ANFS_PCM_PODMAN_SOCKET if any of the given services use it: the podman API
# socket as seen by the engine running containers (local on Linux, inside the
# podman machine VM on macOS)
export_podman_socket() {
  [[ -z "${ANFS_PCM_PODMAN_SOCKET:-}" ]] || return 0
  local svc
  for svc in "$@"; do
    if grep -q 'ANFS_PCM_PODMAN_SOCKET' "$(compose_file "$svc")"; then
      ANFS_PCM_PODMAN_SOCKET=$(podman info --format '{{.Host.RemoteSocket.Path}}' 2>/dev/null) || true
      ANFS_PCM_PODMAN_SOCKET="${ANFS_PCM_PODMAN_SOCKET#unix://}"
      export ANFS_PCM_PODMAN_SOCKET
      return 0
    fi
  done
  return 0
}

# Create missing bind mount directories under its volume (svc_volumes), and its record
ensure_mount_dirs() {
  local key type src target ro path
  $PCM_PLAN || svc_record "$1" || true
  while IFS='|' read -r key type src target ro; do
    [[ "$type" == "bind" ]] || continue
    path=$(expand_vars "$1" "$src")
    if under "$path" "$(svc_volumes "$1")" && [[ ! -e "$path" ]]; then
      if ! $PCM_PLAN; then mkdir -p "$path"
      elif pcm_plan_once "mkdir:$path"; then pcm_plan mkdir "$(tilde "$path") ($(svc_name "$1")'s bind mount $target)"; fi
    fi
  done < <(service_mounts "$1")
  return 0
}
