#!/usr/bin/env bash
# pcm library: a project's services — a Compose file in the current directory or the nearest
# parent (or named by -f / _PCM_FILE), as Compose finds one: compose.yaml, compose.yml,
# docker-compose.yaml, docker-compose.yml. Any Compose project is a pcm project; pcm's own keys
# (depends_on, ingress, privileges, mounts) are in an optional container.yml beside the file,
# never in it, so the file stays plain Compose and `podman compose` runs it as it is.
# Sourced by ~/.local/bin/pcm; functions only.
#
# A source's containers are the catalog; a file's services are the project's. The project is
# <project>, its directory's name as Compose normalizes it (a top-level name: overrides it), and
# its id inside pcm is @/<project>: one pcm service, run as compose project <project>, as
# `podman compose` in that directory would. Its compose services are <project>/<service>; in the
# directory (and below) a plain name is the file's service first, then the catalog's.
#
# Its volumes are its own: named volumes, as Compose makes them (<project>_<name>), and bind
# mounts where the file says; nothing under ${ANFS_PCM_VOLUMES_DIR}, which is the catalog's. Its
# settings on this machine are $ANFS_PCM_CONFIG_HOME/projects/<project>/local.env, what pcm records
# for it $ANFS_PCM_STATE_HOME/projects/<project>/, its override $ANFS_PCM_CACHE_HOME/projects/.
# A project's depends_on (its container.yml) names anything in the catalog (the highest origin).

PCM_FILE_SOURCE=@
ANFS_PCM_PROJECT="" PCM_PROJECT_FILE="" PCM_PROJECT_DIR=""
# Compose's names for its file, in its order of preference
PCM_COMPOSE_FILES="compose.yaml compose.yml docker-compose.yaml docker-compose.yml"

# True for a project's id
is_project() { [[ "$1" == "$PCM_FILE_SOURCE/"* ]]; }

# The project of a Compose file in <dir>: its top-level name:, else the directory's name
# normalized as Compose normalizes one (lowercase; letters, digits, _ and -; starting with a
# letter or digit). Usage: pcm_project_id <dir> <file>
pcm_project_id() {
  local d base
  base=$(yq -r '.name // "" | select(tag == "!!str")' "$2" 2>/dev/null) || base=""
  [[ -z "$base" ]] || { echo "$base"; return 0; }
  d=$(anfs_canon "$1") || d="$1"
  base=$(basename "$d" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_\n-')
  base="${base#"${base%%[a-z0-9]*}"}"
  echo "${base:-project}"
}

# True when <dir> is a pcm resource (a catalog entry, not a project): it is in $_PCM_CONTAINERS_DIR
# or a source's containers/ (load_sources' ANFS_SRC_KDIRS), or it is a checkout's container, a
# containers/<name>/ with a container.yml (a project may have a container.yml too: its place
# tells them apart)
_pcm_def_dir() {
  local k
  [[ "${1%/*}" != */containers || ! -f "$1/container.yml" ]] || return 0
  for k in "$_PCM_CONTAINERS_DIR" "${ANFS_SRC_KDIRS[@]}"; do
    [[ -n "$k" ]] || continue
    under "$1" "$(anfs_canon "$k" || echo "$k")" && return 0
  done
  return 1
}

# The Compose file of <dir>, in Compose's order; fails for none
_pcm_compose_in() {
  local n
  for n in $PCM_COMPOSE_FILES; do
    [[ -f "$1/$n" ]] && { echo "$1/$n"; return 0; }
  done
  return 1
}

# The Compose file for <dir>: there or in the nearest parent, short of $HOME and /. A resource's
# directory is the catalog's, not a project: none from inside one. Fails for none.
pcm_project_find() {
  local d="$1" home="${HOME%/}" real f
  real=$(cd -P "$home" 2>/dev/null && pwd -P) || real="$home"
  while [[ -n "$d" && "$d" != / && "$d" != "$home" && "$d" != "$real" ]]; do
    if f=$(_pcm_compose_in "$d"); then
      _pcm_def_dir "$d" && return 1
      echo "$f"
      return 0
    fi
    d="${d%/*}"
  done
  return 1
}

# The project, if there is one: _PCM_FILE (-f) names its file (or its directory), else the nearest
# Compose file. Sets ANFS_PCM_PROJECT, PCM_PROJECT_FILE, PCM_PROJECT_DIR; none found leaves them empty.
pcm_project_load() {
  local f="${_PCM_FILE:-}" d
  ANFS_PCM_PROJECT="" PCM_PROJECT_FILE="" PCM_PROJECT_DIR=""
  if [[ -n "$f" ]]; then
    if [[ -d "$f" ]]; then
      f=$(_pcm_compose_in "${f%/}") || anfs_fail 1 "${_PCM_FILE}: no Compose file there (-f, _PCM_FILE)"
    fi
    [[ -f "$f" ]] || anfs_fail 1 "$f: no such file (-f, _PCM_FILE)"
  else
    f=$(pcm_project_find "$(pwd -P)") || return 0
  fi
  d=$(anfs_canon "$(dirname "$f")")
  PCM_PROJECT_DIR="$d" PCM_PROJECT_FILE="$d/$(basename "$f")"
  ANFS_PCM_PROJECT=$(pcm_project_id "$d" "$PCM_PROJECT_FILE")
  anfs_debug "project $ANFS_PCM_PROJECT: $PCM_PROJECT_FILE"
}

# The compose services of the project's file, one per line
project_services() {
  [[ -n "$PCM_PROJECT_FILE" ]] || return 0
  yq -r '.services // {} | keys | .[]' "$PCM_PROJECT_FILE" 2>/dev/null || true
}

_project_has() { [[ $'\n'"$(project_services)"$'\n' == *$'\n'"$1"$'\n'* ]]; }

# The project's id for a spec naming it, or fail: <project>, @/<project>, <project>/<service>, or
# a plain name that is one of its compose services (the file's first, then the catalog's)
project_canon() {
  [[ -n "$ANFS_PCM_PROJECT" ]] || return 1
  case "$1" in
    "$ANFS_PCM_PROJECT"|"$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT") ;;
    "$ANFS_PCM_PROJECT"/*) _project_has "${1#*/}" || return 1 ;;
    */*|"") return 1 ;;
    *) _project_has "$1" || return 1 ;;
  esac
  echo "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"
}

# The compose service a spec picks in the project (<project>/<service>, or a plain name that is
# one), or nothing: the project as a whole, or not the project's
project_svc() {
  [[ -n "$ANFS_PCM_PROJECT" ]] || return 0
  case "$1" in
    "$ANFS_PCM_PROJECT"/*) _project_has "${1#*/}" && echo "${1#*/}" ;;
    */*|"$ANFS_PCM_PROJECT") ;;
    *) _project_has "$1" && echo "$1" ;;
  esac
  return 0
}

# The services a command with none named acts on: the project, outside one a usage error naming
# <what> the command wants. Usage: set -- $(project_default <what>)
project_default() {
  [[ -n "$ANFS_PCM_PROJECT" ]] || cli_usage_err "$1; or run it where a compose.yml is"
  echo "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"
}

# True when a row of <name> belongs in a list without -a: everything outside a project, the
# project's own inside one
pcm_in_view() {
  [[ -z "$ANFS_PCM_PROJECT" || "${CLI_OPT[all]:-false}" == true || "$1" == "$ANFS_PCM_PROJECT" || "$1" == "$ANFS_PCM_PROJECT/"* ]]
}

# The project's rows for `pcm list`: <project>/<service> STATUS - FROM (its file), a row each.
# STATUS from its containers (podman's compose service label): running, stopped, or none
project_list_rows() {
  [[ -n "$ANFS_PCM_PROJECT" ]] || return 0
  [[ -z "${CLI_OPT[tag]:-}" ]] || manifest_has_tag "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT" "${CLI_OPT[tag]}" || return 0
  local json states svc st
  json=$(podman ps -a --filter "label=$PCM_LABEL_ID=$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT" \
    --filter "label!=$PCM_LABEL_ONEOFF" --format json 2>/dev/null) || json=""
  [[ -n "$json" ]] || json='[]'
  states=$(yq -p json -o yaml -r '.[] | (.Labels["com.docker.compose.service"] // "") + "=" + .State' <<< "$json" 2>/dev/null) || states=""
  while IFS= read -r svc; do
    [[ -n "$svc" ]] || continue
    st=""
    if [[ $'\n'"$states"$'\n' == *$'\n'"$svc=running"$'\n'* ]]; then st=running
    elif [[ $'\n'"$states"$'\n' == *$'\n'"$svc="* ]]; then st=stopped
    fi
    anfs_row "0$ANFS_PCM_PROJECT/$svc" "$ANFS_PCM_PROJECT/$svc" "$st" "" "$(tilde "$PCM_PROJECT_FILE")"
  done < <(project_services)
}

# `pcm init [image]`: a starter compose.yml here, one service; where pcm's keys go commented
cmd_init() {
  local image="${1:-docker.io/library/nginx:alpine}" name="${CLI_OPT[name]:-}" f="${_PCM_FILE:-compose.yml}" n
  [[ ! -d "$f" ]] || f="${f%/}/compose.yml"
  for n in $PCM_COMPOSE_FILES; do
    [[ ! -e "$(dirname "$f")/$n" ]] || anfs_fail 73 "$(dirname "$f")/$n exists"
  done
  if [[ -z "$name" ]]; then
    name="${image##*/}" name="${name%%[:@]*}"
  fi
  [[ "$name" =~ ^[a-z0-9][a-z0-9_.-]*$ ]] || cli_usage_err "'$name' is not a compose service name (--name)"
  if ${CLI_OPT[dry-run]:-false}; then
    anfs_change "$f" create plan "a starter compose.yml: the service $name, image $image"
    anfs_changes_end "1 file to write"
    return 0
  fi
  cat > "$f" <<EOF
# compose.yml: the services of this directory (pcm help projects). podman compose runs it as is;
# pcm up starts it and what it depends on, pcm ps and pcm list show it, pcm down stops it. Its
# project is $(pcm_project_id "$(anfs_canon "$(dirname "$f")")" "$f"), a service here <name> in this directory and below.
# name: myproject                  the project's name (default: this directory's)
services:
  $name:
    image: $image
    # ports: ["8080:80"]
    # volumes: ["data:/var/lib/data", "./conf:/etc/app:ro"]   named volumes are <project>_<name>
    # environment: {KEY: value}
# volumes:
#   data: {}
#
# pcm's keys go in a container.yml beside this file (pcm help manifest), never here:
#   depends_on:                    catalog services this project needs (pcm list -a)
#     postgres: {database: app}    settings for its bind hook
#   ingress: {hosts: [app.localhost], service: $name, port: 80}
EOF
  anfs_info "Wrote $f"
  anfs_next "pcm up"
}
