#!/usr/bin/env bash
# pcm library: container sources and service resolution; the list, path and install commands
# Sourced by ~/.local/bin/pcm; defines functions only.

# --- sources and service resolution -------------------------------------------
# Inside pcm a service is its id, `source/name`. The name alone is its runtime identity:
# compose project, ${PCM_VOLUMES_HOME}/<name>/, the PCM_<NAME>_* provisioned env.

# Finding definitions is anfs's one lookup library (lib/anfs/resolve.sh); these are pcm's names
# for it. A service is a directory with a compose.yml, in $PCM_CONTAINERS_HOME (local, first) or a
# source's containers/.
load_sources()  { anfs_catalog containers compose.yml "$PCM_LOCAL_SOURCE" "$PCM_CONTAINERS_HOME"; }
source_dir()    { anfs_source_kdir "$1"; }
svc_name()      { echo "${1#*/}"; }
svc_src()       { echo "${1%%/*}"; }
svc_dir()       { anfs_dir "$1"; }
# Resolve a service spec (name or source/name) to its id: a plain name is the highest-priority
# origin that defines it. [min] searches from that priority index down (dep_canon).
canon()         { anfs_id "$@"; }
all_ids()       { anfs_ids; }
effective_ids() { anfs_effective_ids; }

# A dependency of service <id>, as x-pcm.depends_on names it, to its id: the dependency rule
# (resolve.sh): in the service's own origin or a lower-priority one, bare or source/name. What pcm
# adds itself (the active proxy, an edge: service_deps) is a host setting, not a definition's
# dependency, and resolves as the command line does.
# Usage: dep=$(dep_canon <id> <spec>)
dep_canon() {
  local d
  while IFS= read -r d; do
    [[ "$d" == "$2" ]] || continue
    canon "$2" "$(anfs_source_index "$(svc_src "$1")")"
    return
  done < <(declared_deps "$1" 2>/dev/null)
  canon "$2"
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
  [[ "$(svc_src "$1")" == "$PCM_LOCAL_SOURCE" ]] && echo "$PCM_LOCAL_SOURCE" || echo "source/$(svc_src "$1")"
}

# `pcm list`: CONTAINER (source/name) STATUS VERSION FROM, by name then priority. VERSION is
# container.yml's (- without one); FROM is local or source/<alias>, as in pmm list; --json also
# has its description, upstream, license, url, memory. STATUS: running or stopped when that
# definition's containers exist (from the io.pcm.id label), shadowed when a higher-priority
# source defines the name. Blank STATUS if podman is unreachable; list never fails on it.
# A tool that wants the names reads `pcm list --json` (lib/anfs/table.sh).
cmd_list() {
  local id winner

  local -a ids=()
  while IFS= read -r id; do ids+=("$id"); done < <(all_ids)
  if [[ ${#ids[@]} -eq 0 ]]; then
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
    anfs_row "$(svc_name "$id") $(printf '%04d' "$i")" "$id" "$status" "${MANIFEST[0]}" "$(svc_from "$id")" "${MANIFEST[@]:1}"
  done | anfs_sorted | anfs_table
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
