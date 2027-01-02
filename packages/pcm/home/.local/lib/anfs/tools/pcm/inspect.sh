#!/usr/bin/env bash
# pcm library: inspecting what pcm runs; the ps and show commands
# Sourced by ~/.local/bin/pcm; defines functions only.

# Every container pcm created for a service (running or not), one per line:
# id|name|state|pcm-id|status. Not `pcm run`'s one-offs: they are not the service's state.
# Fails when podman is unreachable, so callers can degrade instead of erroring.
pcm_containers() {
  local json
  json=$(podman ps -a --filter "label=$PCM_LABEL_ID" --filter "label!=$PCM_LABEL_ONEOFF" --format json 2>/dev/null) || return 1
  [[ -n "$json" ]] || return 0
  yq -p json -o tsv '.[] | [.Id, .Names[0], .State, .Labels["'"$PCM_LABEL_ID"'"], .Status] | join("|")' <<< "$json" |
    tr -d '\t'
}

# $HOME shown as ~
tilde() { anfs_display "$1"; }

# `pcm ps`: what runs, a row per running container pcm made: CONTAINER (the service's name; a
# project's <project>/<service>, and in a project only its own unless -a) STATUS
# (podman's: Up 2 hours (healthy)) SERVICE (the compose service; a one-off's own name, which
# `pcm logs -s` takes) IMAGE PORTS FROM (local or source/<org>, as in pcm list and pmm ps);
# --json adds container (podman's name) and oneoff. The list flags (patterns over NAME, --<key>)
# are the filters; for podman's own view, podman ps --filter label=io.pcm.id.
cmd_ps() {
  local json
  json=$(podman ps --filter "label=$PCM_LABEL_ID" --format json) || return 1
  [[ -n "$json" ]] || json='[]'
  yq -p json -o tsv '.[] | [
      .Labels["'"$PCM_LABEL_NAME"'"] // "",
      .Status // "",
      (select(.Labels["'"$PCM_LABEL_ONEOFF"'"] == "true") | .Names[0]) // .Labels["com.docker.compose.service"] // "",
      .Image // "",
      ((.Ports // []) | map((.host_ip | select(. != "") // "0.0.0.0") + ":" + (.host_port | tostring) + "->" + (.container_port | tostring) + "/" + (.protocol // "tcp")) | join(" ")),
      .Labels["'"$PCM_LABEL_SOURCE"'"] // "",
      .Names[0] // "",
      .Labels["'"$PCM_LABEL_ONEOFF"'"] // ""
    ] | join("|")' <<< "$json" | tr -d '\t' |
    while IFS='|' read -r name status csvc image ports src ctr oneoff; do
      [[ -n "$ctr" ]] || continue
      if [[ "$src" == "$PCM_FILE_SOURCE" ]]; then
        [[ "$oneoff" == true ]] || name="$name/$csvc"
        if [[ "${name%%/*}" == "$ANFS_PCM_PROJECT" ]]; then src=$(tilde "$PCM_PROJECT_FILE"); else src=project; fi
      elif [[ -n "$src" ]]; then
        src=$([[ "$src" == "$PCM_LOCAL_SOURCE" ]] && echo "$src" || echo "source/$src")
      fi
      pcm_in_view "$name" || continue
      anfs_row "$name $ctr" "$name" "$status" "$csvc" "$image" "$ports" "$src" "$ctr" "$oneoff"
    done | anfs_sorted | anfs_table
}

# State of a service name's containers: running, stopped (created but none running), or empty
name_state() {
  local name="$1" containers="$2" _id cname state pid _status any=false
  while IFS='|' read -r _id cname state pid _status; do
    [[ -n "$pid" && "$(svc_name "$pid")" == "$name" ]] || continue
    [[ "$state" == running ]] && { echo running; return; }
    any=true
  done <<< "$containers"
  $any && echo stopped
  return 0
}

# Images of service $1, one per line: compose-service|image, expanded with its resolved env;
# a service with build: gives "built from <context>/<dockerfile>" (Containerfile by default)
service_images() {
  local id="$1" key image ctx file
  while IFS='|' read -r key image ctx file; do
    [[ -n "$key" ]] || continue
    if [[ -n "$image" && -z "$ctx" ]]; then
      ctx=$(expand_vars "$id" "$image")
      # An env that does not resolve leaves ":"; the declared form says more
      [[ "$ctx" == :* || -z "$ctx" ]] && ctx="$image"
      echo "$key|$ctx"
    elif [[ -n "$ctx" ]]; then
      echo "$key|built from ${ctx%/}/${file:-Containerfile}"
    fi
  done < <(yq eval '.services // {} | to_entries | .[] | .key + "|" + (.value.image // "") + "|" +
    ((.value.build | select(tag == "!!str")) // .value.build.context // "") + "|" +
    (.value.build.dockerfile // "")' "$(compose_file "$id")" 2>/dev/null)
}

# Names service $1's .env.schema declares (never values): "env|NAME" or "secret|NAME" lines,
# secret when the item (or the header's @defaultSensitive=true) marks it sensitive
schema_names() {
  local schema line def=false sens=""
  schema="$(svc_dir "$1")/.env.schema"
  [[ -f "$schema" ]] || return 0
  while IFS= read -r line; do
    case "$line" in
      *@defaultSensitive=true*) def=true ;;
    esac
    if [[ "$line" =~ ^#.*@sensitive=false ]]; then sens=false
    elif [[ "$line" =~ ^#.*@sensitive([[:space:]]|=true|$) ]]; then sens=true
    elif [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)= ]]; then
      [[ "${sens:-$def}" == true ]] && echo "secret|${BASH_REMATCH[1]}" || echo "env|${BASH_REMATCH[1]}"
      sens=""
    elif [[ -z "$line" ]]; then sens=""
    fi
  done < "$schema"
}

# A container's mounts for `pcm show`, one per line: name<TAB>source -> destination [(ro)]. The
# name is bound before the range: inside it `$` is the template's data, which podman 6 makes the
# list of inspect results, so `{{$.Name}}` there fails
PCM_SHOW_MOUNTS_FORMAT='{{$n := .Name}}{{range .Mounts}}{{$n}}	{{.Source}} -> {{.Destination}}{{if not .RW}} (ro){{end}}
{{end}}'

# `pcm show <service>` (lib/anfs/detail.sh): pcm list's keys first (container, status: the list's
# word; version, from, and container.yml's fields), then where it is and what it needs, its
# containers with their ports and mounts, or what it declares when nothing is created
PCM_SHOW_DETAIL="container:Name status version from:- description upstream license url memory toolkit tags[] \
path running_from:- data data_size:- settings state_env:State shadowed_by also_in[] images[image,service] \
depends_on[container,state] packages[] plugins[package,dir] used_by[container,state] env[]:Reads_env secrets[] provides \
ingress{} ingress.hosts[] ingress.service ingress.port ingress.proxy \
bind{} privileges[name,reason] mounts[set,target,read_only?,service] snapshots[name,active?] oneoffs[]:One-offs \
containers[name,status,ports] container_mounts[container,source,destination,read_only?] \
declared[service,kind,value]:Declared_(not_created)"
! declare -F anfs_detail_declare >/dev/null || anfs_detail_declare show "$PCM_SHOW_DETAIL"

cmd_show() {
  local id
  id=$(svc_find "$1") || return 1

  local name dir winner other containers="" reachable=true
  name=$(svc_name "$id")
  dir=$(svc_dir "$id")
  # explicit: no bare name reaches its resource, only an explicit source has the name (canon's
  # svc_explicit finds it once the host has it)
  local explicit=false
  winner=$(canon "$name") || winner=""
  if ! project_canon "$name" >/dev/null && ! anfs_id "$name" >/dev/null; then explicit=true; fi
  containers=$(pcm_containers) || reachable=false

  local -a deps=() users=() others=()
  while IFS= read -r other; do [[ -n "$other" ]] && deps+=("$other"); done < <(dep_ids "$id")
  while IFS= read -r other; do [[ -n "$other" ]] && users+=("$other"); done < <(service_dependents "$id")
  while IFS= read -r other; do
    [[ "$other" != "$id" && "$(svc_name "$other")" == "$name" ]] && others+=("$other")
  done < <(all_ids)

  # The name's state (any resource's containers), which resource they came from when not this
  # one, and the list's word for this one: its own containers' state, shadowed
  local state from="" _cid _cname _state pid _status word="" mine=""
  state=$(name_state "$name" "$containers")
  while IFS='|' read -r _cid _cname _state pid _status; do
    [[ -n "$pid" ]] || continue
    if [[ "$pid" == "$id" ]]; then
      if [[ "$_state" == running ]]; then mine=running; elif [[ -z "$mine" ]]; then mine=stopped; fi
    fi
    [[ "$(svc_name "$pid")" == "$name" && "$pid" != "$id" && -z "$from" ]] && from="$pid"
  done <<< "$containers"
  word="$mine"
  if $explicit; then word="${word:+$word, }explicit"
  elif [[ "$winner" != "$id" ]]; then word="${word:+$word, }shadowed"
  fi

  manifest_fields "$id"
  anfs_field container "$id"
  anfs_field description "${MANIFEST[1]}"
  anfs_field version "${MANIFEST[0]}"
  if ! $reachable; then
    anfs_field --text unknown status "$word" "podman unreachable"
  else
    anfs_field --text "${state:-not created}" status "$word" "${from:+from $from}"
  fi
  anfs_field running_from "$from"
  anfs_field from "$(svc_from "$id")"
  anfs_field path "$dir"
  anfs_field upstream "${MANIFEST[2]}"
  anfs_field license "${MANIFEST[3]}"
  anfs_field url "${MANIFEST[4]}"
  anfs_field memory "${MANIFEST[5]}"
  anfs_field toolkit "${MANIFEST[6]}"
  # shellcheck disable=SC2086 # the tags, space-separated words
  anfs_items tags ${MANIFEST[7]}
  local data size=""
  data=$(svc_volumes "$id")
  [[ -d "$data" ]] && size=$(du -sh "$data" 2>/dev/null | cut -f1)
  anfs_field data "$data" "$([[ -d "$data" ]] && echo "$size" || echo 'none yet')"
  anfs_field data_size "$size"
  local settings
  settings=$(pcm_local_env "$id")
  [[ ! -f "$settings" ]] || anfs_field settings "$settings"
  settings=$(pcm_state_env "$id")
  [[ ! -f "$settings" ]] || anfs_field state_env "$settings"
  anfs_field provides "$(service_role "$id")"
  [[ -z "$winner" || "$winner" == "$id" ]] || anfs_field shadowed_by "$winner"

  anfs_items also_in "${others[@]}"
  load_env "$id" 2>/dev/null || true
  local images ikey img several=false
  images=$(service_images "$id")
  [[ $(grep -c . <<< "$images") -le 1 ]] || several=true
  while IFS='|' read -r ikey img; do
    [[ -n "$ikey" ]] || continue
    anfs_entry images "$img" "$($several && echo "$ikey")" "service=$ikey"
  done <<< "$images"
  local st
  for other in "${deps[@]}"; do
    st=$(name_state "$(svc_name "$other")" "$containers")
    anfs_entry depends_on "$other" "$st" "state=$st"
  done
  # container.yml depends: as written (pcm up has ppm install them)
  local -a pkgdeps=()
  mapfile -t pkgdeps < <(manifest_depends "$id")
  anfs_items packages "${pkgdeps[@]}"
  # container.yml plugins: the installed packages that declare it, and the directory pcm mounts
  local ppath psrc ppkg prel pdir
  ppath=$(manifest_plugins "$id")
  if [[ -n "$ppath" ]]; then
    while IFS='|' read -r psrc ppkg prel pdir; do
      [[ -n "$ppkg" ]] || continue
      anfs_entry plugins "$psrc/$ppkg" "${pdir:-missing: $prel}" "dir=${pdir:-}"
    done < <(plugin_list "$ppath")
  fi
  for other in "${users[@]}"; do
    st=$(name_state "$(svc_name "$other")" "$containers")
    anfs_entry used_by "$other" "$st" "state=$st"
  done
  local names
  local -a vars=() secrets=()
  names=$(schema_names "$id")
  mapfile -t vars < <(sed -n 's/^env|//p' <<< "$names")
  mapfile -t secrets < <(sed -n 's/^secret|//p' <<< "$names")
  anfs_items env "${vars[@]}"
  anfs_items secrets "${secrets[@]}"
  if has_ingress "$id"; then
    local icsvc iport proxy
    local -a hosts=()
    IFS='|' read -r icsvc iport _ _ < <(service_ingress "$id") || true
    proxy=$(active_proxy) || proxy=""
    IFS=, read -ra hosts <<< "$(ingress_hosts "$id" | tr -d ' ')"
    anfs_group ingress
    anfs_items hosts "${hosts[@]}"
    anfs_field service "$icsvc"
    anfs_field port "$iport"
    anfs_field --text "${proxy:-no proxy}" proxy "$proxy"
    anfs_group_end
  fi
  # container.yml's bind: what its hooks take and print (manifest.sh), its JSON as declared
  local bjson
  bjson=$(manifest_bind "$id")
  [[ -z "$bjson" ]] || anfs_block --text "$(bind_text "$id")" bind "$bjson" --json
  local pkey preason pset pcsvc ptarget pro
  while IFS='|' read -r pkey preason; do
    [[ -z "$pkey" ]] || anfs_entry --text "$pkey: $preason" privileges "$pkey" "" "reason=$preason"
  done < <(declared_privileges "$id")
  while IFS='|' read -r pset pcsvc ptarget pro; do
    [[ -n "$pset" ]] || continue
    anfs_entry --text "$pset at $ptarget$([[ "$pro" == true ]] && echo ' (read-only)')${pcsvc:+ in $pcsvc}" \
      mounts "$pset" "" "target=$ptarget" "read_only=$([[ "$pro" == true ]] && echo true || echo false)" "service=$pcsvc"
  done < <(mount_sets "$id")
  local active snap
  active=$(svc_snapshot_active "$id")
  while IFS= read -r snap; do
    [[ -z "$snap" ]] || anfs_entry snapshots "$snap" "$([[ "$snap" == "$active" ]] && echo active)" \
      "active=$([[ "$snap" == "$active" ]] && echo true || echo false)"
  done < <(svc_snapshots "$id")
  local -a oneoffs=()
  mapfile -t oneoffs < <(oneoff_containers "$id")
  anfs_items oneoffs "${oneoffs[@]}"

  if [[ -n "$state" ]]; then
    # podman ps: name, state, exited-at, status, ports. An exited container podman never gave a
    # finish time (ExitedAt is the zero time: it stopped with the podman machine) is `exited
    # (unclean)`: podman's own Status would be "Exited (0) 292 years ago"
    local cname cstate exited cstatus ports
    while IFS=$'\t' read -r cname cstate exited cstatus ports; do
      [[ -n "$cname" ]] || continue
      if [[ "$cstate" == exited && "$exited" =~ ^-?[0-9]+$ ]] && (( exited <= 0 )); then
        cstatus="exited (unclean)"
      fi
      anfs_entry containers "$cname" "$cstatus${ports:+; $ports}" "status=$cstatus" "ports=$ports"
    done < <(podman ps -a --filter "label=$PCM_LABEL_NAME=$name" --filter "label!=$PCM_LABEL_ONEOFF" \
      --format '{{.Names}}\t{{.State}}\t{{.ExitedAt}}\t{{.Status}}\t{{.Ports}}')
    local c mname mount src dst ro
    while IFS= read -r c; do
      while IFS=$'\t' read -r mname mount; do
        [[ -n "$mname" && -n "$mount" ]] || continue
        ro=false
        [[ "$mount" != *" (ro)" ]] || { ro=true; mount="${mount% (ro)}"; }
        src="${mount%% -> *}" dst="${mount#* -> }"
        anfs_entry --text "$mname: $(anfs_display "$src") -> $dst$($ro && echo ' (ro)')" \
          container_mounts "$mname" "" "source=$src" "destination=$dst" "read_only=$ro"
      done < <(podman inspect --format "$PCM_SHOW_MOUNTS_FORMAT" "$c")
    done < <(project_containers "$id" -a)
  else
    show_declared "$id"
  fi
  anfs_detail
}

# The ports and mounts service $1 declares, expanded with its resolved env (pcm show's Declared)
show_declared() {
  local id="$1" key entry type src target ro
  load_env "$id" 2>/dev/null || true
  while IFS='|' read -r key entry; do
    entry=$(expand_vars "$id" "$entry")
    anfs_entry --text "$key: port $entry" declared "$key" "" kind=port "value=$entry"
  done < <(compose_files "$id" | while IFS= read -r f; do yq eval '.services // {} | to_entries | .[] | .key as $k | (.value.ports // [])[] |
    ((select(tag != "!!map") | $k + "|" + tostring),
     (select(tag == "!!map") | $k + "|" + ((.published // "") | tostring) + ":" + (.target | tostring)))' "$f" 2>/dev/null; done)
  while IFS='|' read -r key type src target ro; do
    [[ "$type" == tmpfs ]] && continue
    src=$(expand_vars "$id" "$src")
    anfs_entry --text "$key: mount $(tilde "$src") -> $target$([[ "$ro" == true ]] && echo ' (ro)')" \
      declared "$key" "" kind=mount "value=$src -> $target$([[ "$ro" == true ]] && echo ' (ro)')"
  done < <(service_mounts "$id" 2>/dev/null)
}
