#!/usr/bin/env bash
# pcm library: container sources and service resolution; the list, path and install commands
# Sourced by ~/.local/bin/pcm; defines functions only.

# --- sources and service resolution -------------------------------------------
# Inside pcm a service is its id, `source/name`. The name alone is its runtime identity:
# compose project, ${PCM_VOLUMES_HOME}/<name>/, the PCM_<NAME>_* env its bind hooks give.

# Finding definitions is anfs's one lookup library (lib/anfs/resolve.sh); these are pcm's names
# for it. A service is a directory with a compose.yml, in $PCM_CONTAINERS_HOME (local, first) or a
# source's containers/.
# A project's file (project.sh) is the highest origin, outside the catalog: its id is @/<project>.
load_sources()  { anfs_catalog containers compose.yml "$PCM_LOCAL_SOURCE" "$PCM_CONTAINERS_HOME"; pcm_project_load; }
source_dir()    { anfs_source_kdir "$1"; }
svc_name()      { echo "${1#*/}"; }
svc_src()       { echo "${1%%/*}"; }
svc_dir()       { if is_project "$1"; then echo "$PCM_PROJECT_DIR"; else anfs_dir "$1"; fi; }
# Resolve a service spec (name or source/name) to its id: in a project, the project's first
# (project_canon); else the highest-priority origin that defines it. [min] searches the catalog
# from that priority index down (dep_canon).
canon() {
  [[ $# -ne 1 ]] || ! project_canon "$1" || return 0
  anfs_id "$@"
}
all_ids()       { anfs_ids; }
effective_ids() { anfs_effective_ids; }

# A dependency of service <id>, as x-pcm.depends_on names it, to its id: the dependency rule
# (resolve.sh): in the service's own origin or a lower-priority one, bare or source/name. What pcm
# adds itself (the active proxy, an edge: service_deps) is a host setting, not a definition's
# dependency, and resolves as the command line does.
# Usage: dep=$(dep_canon <id> <spec>)
dep_canon() {
  local d
  # A project depends on anything in the catalog: it is the highest origin
  if is_project "$1"; then anfs_id "$2"; return; fi
  while IFS= read -r d; do
    [[ "$d" == "$2" ]] || continue
    canon "$2" "$(anfs_source_index "$(svc_src "$1")")"
    return
  done < <(declared_deps "$1" 2>/dev/null)
  anfs_id "$2"
}

# Why dep_canon found nothing: no such service, or only above the service's own origin
dep_unknown() {
  local id
  if id=$(canon "$2"); then
    echo "'$2' is $id, above $(svc_src "$1"): a dependency is in the service's own source or a lower-priority one"
  else
    echo "unknown service '$2'"
  fi
}

is_service() {
  canon "$1" >/dev/null
}

# The id a service spec names, or exit 1 saying it is not there, as pmm's mach_find does
# Usage: id=$(svc_find <spec>) || return 1
svc_find() {
  canon "${1:-}" || anfs_fail_next 1 "pcm list" "service '${1:-}' not found"
}

# Where a definition is from, as pmm's FROM says it: local, or source/<alias>
svc_from() {
  if is_project "$1"; then tilde "$PCM_PROJECT_FILE"
  elif [[ "$(svc_src "$1")" == "$PCM_LOCAL_SOURCE" ]]; then echo "$PCM_LOCAL_SOURCE"
  else echo "source/$(svc_src "$1")"
  fi
}

# Where service $1's data is on the host, that pcm makes and removes: the catalog's
# ${PCM_VOLUMES_HOME}/<name>; a project's $PCM_DATA_HOME/projects/<project> (its named volumes
# are podman's, <project>_<name>: remove takes them with compose down --volumes)
svc_volumes() {
  if is_project "$1"; then echo "$PCM_DATA_HOME/projects/$(svc_name "$1")"
  else echo "$PCM_VOLUMES_HOME/$(svc_name "$1")"
  fi
}

# `pcm list`: CONTAINER (source/name) STATUS VERSION FROM, by name then priority. In a project
# (project.sh) only its services, <project>/<service>, FROM its file; -a adds the catalog. VERSION is
# container.yml's (- without one); FROM is local or source/<alias>, as in pmm list; --json also
# has its description, upstream, license, url, memory. STATUS: running or stopped when that
# definition's containers exist (from the io.pcm.id label), shadowed when a higher-priority
# source defines the name. Blank STATUS if podman is unreachable; list never fails on it.
# A tool that wants the names reads `pcm list --json` (lib/anfs/table.sh).
cmd_list() {
  local id winner

  local -a ids=()
  if [[ -z "$PCM_PROJECT" || "${CLI_OPT[all]:-false}" == true ]]; then
    while IFS= read -r id; do ids+=("$id"); done < <(all_ids)
  fi
  if [[ ${#ids[@]} -eq 0 && -z "$PCM_PROJECT" ]]; then
    echo "No services found; add a source with: anfs src add <git-url> [alias]" >&2
    anfs_table < /dev/null
    return 0
  fi

  # Container states by pcm id: "id=running" / "id=stopped" words
  local containers="" states=" " _cid _cname state pid _status
  containers=$(pcm_containers 2>/dev/null) || containers=""
  while IFS='|' read -r _cid _cname state pid _status; do
    [[ -n "$pid" ]] || continue
    if [[ "$state" == running ]]; then
      states="${states// $pid=stopped / }"
      [[ "$states" == *" $pid=running "* ]] || states+="$pid=running "
    elif [[ "$states" != *" $pid="* ]]; then
      states+="$pid=stopped "
    fi
  done <<< "$containers"

  # One row per definition, its sort key first (name, then priority index: anfs_sorted); the
  # manifest's fields after the status. The columns are the command's (cli_cmd --table): the
  # patterns, the filters and --sort are the standard list flags (lib/anfs/table.sh)
  local i status
  {
  project_list_rows
  for i in "${!ids[@]}"; do
    id="${ids[$i]}"
    winner=$(canon "$(svc_name "$id")")
    status=""
    case "$states" in
      *" $id=running "*) status=running ;;
      *" $id=stopped "*) status=stopped ;;
    esac
    [[ "$winner" != "$id" ]] && status="${status:+$status, }shadowed"
    manifest_fields "$id"
    anfs_row "1$(svc_name "$id") $(printf '%04d' "$i")" "$id" "$status" "${MANIFEST[0]}" "$(svc_from "$id")" "${MANIFEST[@]:1}"
  done
  } | anfs_sorted | anfs_table
}

cmd_path() {
  local id
  id=$(svc_find "$1") || return 1
  svc_dir "$id"
}

# `pcm install <service|source/>...`: validate and start. source/ expands to every service that
# source defines (shadowed or not: naming the source asks for its definitions). Starting is what
# installing a container means: there is nothing else to put in place, and up is idempotent.
cmd_install() {
  local arg id dir src
  local -a services=()
  for arg in "$@"; do
    if [[ "$arg" == */ ]]; then
      src="${arg%/}"
      dir=$(source_dir "$src") || anfs_fail_next 1 "anfs src list" "'$src' is not a source with containers"
      anfs_confirm "install $arg starts every service $src defines" "Install them?"
      for id in $(all_ids); do
        [[ "$(svc_src "$id")" == "$src" ]] && services+=("$id")
      done
    else
      services+=("$arg")
    fi
  done
  if [[ ${#services[@]} -eq 0 ]]; then
    cli_usage_err "install needs a <service> or a <source/>"
  fi
  cmd_up "${services[@]}"
}
