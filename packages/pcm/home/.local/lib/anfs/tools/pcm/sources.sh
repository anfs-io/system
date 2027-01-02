#!/usr/bin/env bash
# pcm library: container sources and service resolution; the list, path and install commands
# Sourced by ~/.local/bin/pcm; defines functions only.

# --- sources and service resolution -------------------------------------------
# Inside pcm a service is its id, `source/name`. The name alone is its runtime identity:
# compose project, its volumes (svc_volumes), the ANFS_PCM_<NAME>_* env its bind hooks give.

# Finding resources is anfs's one lookup library (lib/anfs/resolve.sh); these are pcm's names
# for it. A service is a directory with a compose.yml, in $_PCM_CONTAINERS_DIR (local, first) or a
# source's containers/.
# A project's file (project.sh) is the highest origin, outside the catalog: its id is @/<project>.
load_sources()  { anfs_catalog containers compose.yml "$PCM_LOCAL_SOURCE" "$_PCM_CONTAINERS_DIR"; pcm_project_load; }
source_dir()    { anfs_source_kdir "$1"; }
svc_name()      { echo "${1#*/}"; }
svc_src()       { echo "${1%%/*}"; }
svc_dir()       { if is_project "$1"; then echo "$PCM_PROJECT_DIR"; else anfs_dir "$1"; fi; }
# Resolve a service spec (name or source/name) to its id: in a project, the project's first
# (project_canon); else the highest-priority origin that defines it; else, for a service this
# host already has (svc_exists), its resource in an explicit source (svc_explicit). [min]
# searches the catalog from that priority index down (dep_canon), active sources only.
canon() {
  [[ $# -ne 1 ]] || ! project_canon "$1" || return 0
  anfs_id "$@" && return 0
  [[ $# -eq 1 ]] && svc_explicit "$1"
}

# The resource in an explicit source of a service named <name> that this host has: a bare name
# passes over an explicit source (resolve.sh), so a new service is never started from one, but
# one made before its source went explicit is still found by its name, to list, show, stop or
# remove. The first such source in priority order; 1 for none.
svc_explicit() {
  local id
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    svc_exists "$id" && { echo "$id"; return 0; }
  done < <(anfs_explicit_ids "$1")
  return 1
}

# True when the host has service <id>: its data directory, or containers labelled with its id
svc_exists() {
  [[ -d "$(svc_volumes "$1")" ]] && return 0
  [[ -n "$(podman ps -aq --filter "label=$PCM_LABEL_ID=$1" 2>/dev/null)" ]]
}
all_ids()       { anfs_ids; }
effective_ids() { anfs_effective_ids; }

# A dependency of service <id>, as its container.yml's depends_on names it, to its id: the dependency rule
# (resolve.sh): in the service's own origin or a lower-priority one, bare or source/name. What pcm
# adds itself (the active proxy, an edge: service_deps) is a host setting, not a resource's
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
  canon "${1:-}" || anfs_fail_next 1 "pcm list" "service '${1:-}' not found$(anfs_explicit_hint "${1:-}")"
}

# Where a resource is from, as pmm's FROM says it: local, or source/<org>
svc_from() {
  if is_project "$1"; then tilde "$PCM_PROJECT_FILE"
  elif [[ "$(svc_src "$1")" == "$PCM_LOCAL_SOURCE" ]]; then echo "$PCM_LOCAL_SOURCE"
  else echo "source/$(svc_src "$1")"
  fi
}

# Where service $1's data is on the host, that pcm makes and removes: the catalog's
# <its volumes' directory>/<name> (svc_volumes_home); a project's $ANFS_PCM_DATA_HOME/projects/<project>
# (its named volumes are podman's, <project>_<name>: remove takes them with compose down --volumes)
svc_volumes() {
  if is_project "$1"; then echo "$ANFS_PCM_DATA_HOME/projects/$(svc_name "$1")"
  else echo "$(svc_volumes_home "$1")/$(svc_name "$1")"
  fi
}

# A container's volumes' directory, what its definition's ${ANFS_PCM_VOLUMES_DIR} is: the setting
# ANFS_PCM_VOLUMES_DIR when set (one tree of this host's), else its directory's volumes/ (svc_home)
svc_volumes_home() {
  if [[ -n "${ANFS_PCM_VOLUMES_DIR:-}" ]]; then echo "$ANFS_PCM_VOLUMES_DIR"; return 0; fi
  echo "$(svc_home "$1")/volumes"
}

# A container's directory on this host, in the organisation that runs it (anfs-384f5): the one that
# has it, else the organisation pcm acts in (pcm_org): $_PCM_ORGS_DIR/<org>/containers/<name>. A container is
# run by one organisation and named by its address by the others (anfs-384f5 Q11 b), so a name is
# one container on the host
svc_home() {
  local name d
  name=$(svc_name "$1")
  for d in "$_PCM_ORGS_DIR"/*/containers/"$name"; do [[ -d "$d" ]] && { echo "$d"; return 0; }; done
  pcm_org
  echo "$_PCM_ORGS_DIR/$REPLY/containers/$name"
}

# The organisation pcm acts in, into REPLY (anfs-0zvi6: the rule every tool keeps): the command's
# --organization, else ANFS_SPACE's (its first segment: a space id is resolved, scope.sh), else
# the person's own (the highest-priority organisation a bare name reaches: anfs source), else local
pcm_org() {
  if [[ -z "${_PCM_ORG:-}" ]]; then
    _PCM_ORG=""
    if [[ -n "${_ANFS_ORG_OPT:-}" ]]; then
      _PCM_ORG="$_ANFS_ORG_OPT"
    elif [[ -n "${ANFS_SPACE:-}" ]]; then
      declare -F anfs_space_named >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
      if anfs_space_named "$ANFS_SPACE"; then _PCM_ORG="$_ANFS_ACTIVE_ORG"; else _PCM_ORG="${ANFS_SPACE%%/*}"; fi
    fi
    if [[ -z "$_PCM_ORG" ]]; then
      gitsrc_collect >/dev/null 2>&1 && gitsrc_own_repo && _PCM_ORG="$GITSRC_OWN_ORG"
    fi
    _PCM_ORG="${_PCM_ORG:-local}"
  fi
  REPLY="$_PCM_ORG"
}

# Its directory in its organisation gone once its data is (remove): the record, then what is
# left empty (volumes/, the directory, the organisation's containers/)
svc_forget() {
  local d
  [[ -z "${ANFS_PCM_VOLUMES_DIR:-}" ]] && ! is_project "$1" || return 0
  d=$(svc_home "$1")
  [[ -d "$d" ]] || return 0
  rm -f "$d/state.yml"
  rmdir "$d/volumes" "$d" "${d%/*}" 2>/dev/null || true
}

# The names of the containers this host has data for, one a line
svc_data_names() {
  local d
  if [[ -n "${ANFS_PCM_VOLUMES_DIR:-}" ]]; then
    for d in "$ANFS_PCM_VOLUMES_DIR"/*/; do [[ -d "$d" ]] && basename "$d"; done
  else
    for d in "$_PCM_ORGS_DIR"/*/containers/*/volumes/; do [[ -d "$d" ]] && basename "${d%/volumes/}"; done
  fi
  return 0
}

# Record a container's definition (its address, <org>/<name>) in its directory, state.yml,
# beside its volumes (the organisation's view of what it runs); nothing with ANFS_PCM_VOLUMES_DIR set
svc_record() {
  local f
  [[ -z "${ANFS_PCM_VOLUMES_DIR:-}" ]] && ! is_project "$1" || return 0
  f="$(svc_home "$1")/state.yml"
  [[ ! -f "$f" ]] || [[ "$(yq -r '.definition // ""' "$f" 2>/dev/null)" != "$1" ]] || return 0
  mkdir -p "${f%/*}" && D="$1" yq -n '.definition = strenv(D)' > "$f"
}

# `pcm list`: CONTAINER (source/name) STATUS VERSION FROM, by name then priority. In a project
# (project.sh) only its services, <project>/<service>, FROM its file; -a adds the catalog. VERSION is
# container.yml's (- without one); FROM is local or source/<org>, as in pmm list; --json also
# has its description, upstream, license, url, memory. STATUS: running or stopped when that
# resource's containers exist (from the io.pcm.id label), shadowed when a higher-priority
# source defines the name, explicit when its source is resolve: explicit and no other one defines the
# name (a bare name does not reach it: pcm up <source>/<name>). A service the host has (its data,
# its containers) that no source defines is listed too, by its id or its name, undefined. Blank
# STATUS if podman is unreachable; list never fails on it, nor on any one row.
# A tool that wants the names reads `pcm list --json` (lib/anfs/table.sh).
# Inside an organisation's folder with ANFS_SCOPE=directory (lib/anfs/scope.sh), the catalog is
# that organisation's sources' resources only (a project's services stay); -a is every one's. A
# stand-in until containers are scoped to organisations themselves (anfs-4s9vo).
cmd_list() {
  local id winner catalog=false org=""
  declare -F anfs_scope_org >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  ! anfs_scope_org "${CLI_OPT[all]:-false}" || org="$REPLY"

  local -a ids=()
  local -A win=() named=()
  if [[ -z "$ANFS_PCM_PROJECT" || "${CLI_OPT[all]:-false}" == true ]]; then
    catalog=true
    while IFS= read -r id; do ids+=("$id"); named[$(svc_name "$id")]=1; done < <(all_ids)
    # The one each bare name reaches, looked up once: never a lookup per row that can fail it
    while IFS= read -r id; do win[$(svc_name "$id")]="$id"; done < <(effective_ids)
  fi
  if [[ ${#ids[@]} -eq 0 && -z "$ANFS_PCM_PROJECT" && -z "$(svc_data_names)" ]]; then
    echo "No services found; add one with: anfs organization create <name> [<origin>], or anfs source create <org>/<label> [<origin>]" >&2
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

  # One row per resource, its sort key first (name, then priority index: anfs_sorted); the
  # manifest's fields after the status. The columns are the command's (cli_cmd --table): the
  # patterns, the filters and --sort are the standard list flags (lib/anfs/table.sh)
  local i status name word d
  local -A listed=()
  {
  project_list_rows
  for i in "${!ids[@]}"; do
    id="${ids[$i]}" name=$(svc_name "${ids[$i]}")
    [[ -z "$org" || "$(svc_src "$id")" == "$org" ]] || continue
    [[ -z "${CLI_OPT[tag]:-}" ]] || manifest_has_tag "$id" "${CLI_OPT[tag]}" || continue
    winner="${win[$name]:-}"
    [[ -z "$ANFS_PCM_PROJECT" ]] || ! project_canon "$name" >/dev/null || winner="$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"
    status=""
    case "$states" in
      *" $id=running "*) status=running ;;
      *" $id=stopped "*) status=stopped ;;
    esac
    word=""
    if [[ -z "$winner" ]]; then word=explicit
    elif [[ "$winner" != "$id" ]]; then word=shadowed
    fi
    [[ -z "$word" ]] || status="${status:+$status, }$word"
    manifest_fields "$id" || MANIFEST=("" "" "" "" "" "" "" "")
    anfs_row "1$name $(printf '%04d' "$i")" "$id" "$status" "${MANIFEST[0]}" "$(svc_from "$id")" "${MANIFEST[@]:1}"
  done
  if $catalog && [[ -z "$org" && -z "${CLI_OPT[tag]:-}" ]]; then
    # What the host has that no source defines: containers by their id, then data by its name
    for word in $states; do
      id="${word%=*}" name=$(svc_name "${word%=*}")
      ! is_project "$id" && [[ -z "${named[$name]:-}" && -z "${listed[$name]:-}" ]] || continue
      listed[$name]=1
      anfs_row "1$name 9999" "$id" "${word#*=}, undefined" "" ""
    done
    for name in $(svc_data_names); do
      [[ -z "${named[$name]:-}" && -z "${listed[$name]:-}" ]] || continue
      anfs_row "1$name 9999" "$name" undefined "" ""
    done
  fi
  } | anfs_sorted | anfs_table
}

# none: the containers' directory (the local source's), where pcm cd goes with none
cmd_path() {
  local id
  [[ $# -gt 0 ]] || { printf '%s\n' "$_PCM_CONTAINERS_DIR"; return 0; }
  id=$(svc_find "$1") || return 1
  svc_dir "$id"
}

# `pcm install <service|source/>...`: validate and start. source/ expands to every service that
# source defines (shadowed or not: naming the source asks for its resources). Starting is what
# installing a container means: there is nothing else to put in place, and up is idempotent.
# -n prints up's plan for them; without -y a source/ asks, after the same plan (on stderr).
cmd_install() {
  local arg id dir src whole=""
  local -a services=()
  for arg in "$@"; do
    if [[ "$arg" == */ ]]; then
      src="${arg%/}"
      dir=$(source_dir "$src") || anfs_fail_next 1 "anfs source list" "'$src' is not an organisation with containers"
      whole+="${whole:+ }$arg"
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
  if ${CLI_OPT[dry-run]:-false}; then
    _pcm_plan_show "install $*" cmd_up "${services[@]}"
    return
  fi
  if [[ -n "$whole" ]] && ! ${CLI_OPT[yes]:-false}; then
    _pcm_plan_show "install $*" cmd_up "${services[@]}" || true
    anfs_confirm "install $whole starts every service it defines" "Install them?"
  fi
  cmd_up "${services[@]}"
}
