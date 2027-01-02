#!/usr/bin/env bash
# pcm library: container.yml, a service's manifest; its memory, which is the service's limit and
# what `pcm up` checks the host (or the podman machine) has room for; the machine resize command.
# Sourced by ~/.local/bin/pcm; defines functions only.
#
#   version: 0.1.0
#   description: The anfs dashboard
#   tags: [dashboard, area/ui]              words to find it by (pcm list --tag): lowercase letters,
#                                           digits and -, a / for a namespace (sage ndtesnoyxz Q14)
#   upstream: docker.io/library/node:22     what it is built from (attribution)
#   license: MIT
#   url: https://github.com/anfs-io/anfs-ui
#   memory: 512m                            what it needs; also its limit
#   toolkit: write                          the toolkit's API (anfs rpc), read or write: pcm hands
#                                           the service the address and its grant's token (macOS)
#                                           or the grant's socket (Linux); absent, nothing
#   depends: [nats, anfsd]                  packages it needs on the host: pcm has ppm install them
#                                           before it starts (packages.sh)
#   plugins: ui.plugin                      the installed packages whose meta: declares this path
#                                           mounted read-only at /plugins/<source>/<package>
#                                           (plugins.sh)
#   requires: {postgres: "17-18"}           the versions of the services it depends on that it
#                                           supports: pcm upgrade refuses a target outside one
#                                           (upgrade.sh)
#   lifecycle: {product: postgresql}        its endoflife.date product, and hold: "<reason>" for a
#                                           pin kept deliberately: pcm upgrade -n's SUPPORT, validate's
#                                           out of support (upgrade.sh: support)
#   bind: {settings: {...}, outputs: {...}} what its bind and unbind hooks take and what bind
#                                           prints (below: bind_check)
#   depends_on: [postgres]                  the services it needs running first, a list, or a map
#     (or {postgres: {database: app}})      of each to the settings its bind hook takes (deps.sh)
#   provides: proxy                         the role it provides (ingress.sh: proxy, edge)
#   ingress: {service, port, healthcheck, hosts}
#                                           a hostname routed to it by the active proxy (ingress.sh)
#   overrides: [extra.${SETTING}.yml]       compose files of its own merged after compose.yml
#                                           (runtime.sh)
#   allow_mounts: [${HOST_PATH}]            host paths it may mount beyond its volumes (validate.sh)
#   privileges: {cap_add: "<reason>"}       each elevated compose key it uses, with the reason
#   mounts: [{set: anfs-sources, target: /sources, service: app, readonly: true}]
#                                           mount sets pcm generates (validate.sh: mount_sets)
#   services: {worker: {optional: true}}    its compose services' own keys, by compose service:
#                                           optional (up starts it when it can; compose.sh)
#
# Every key is optional beside version; an unknown one is a validate error. container.yml is the
# kind's manifest: a container has one, and its compose.yml is plain Compose (no x-pcm: validate
# refuses one, saying where each key goes). A project (project.sh) may have one beside its
# Compose file, with what it wants of these keys (no version needed).

PCM_MANIFEST_KEYS="version description tags upstream license url memory toolkit depends plugins requires lifecycle bind depends_on provides ingress overrides allow_mounts privileges mounts services"

# A tag: lowercase words (letters, digits, -), / between a namespace and its word (report,
# area/billing): the records' grammar (sage ndtesnoyxz Q14)
PCM_TAG_RE='^[a-z0-9][a-z0-9-]*(/[a-z0-9][a-z0-9-]*)*$'

# The keys a compose service has under container.yml's services: <name>:
PCM_MANIFEST_SERVICE_KEYS="optional"

# MiB the podman machine gets on top of what its containers need: its own OS
: "${ANFS_PCM_MACHINE_HEADROOM:=1024}"

manifest_file() { echo "$(svc_dir "$1")/container.yml"; }

# yq expression $2 over service $1's container.yml (yq eval's output); nothing when it has none
manifest_yq() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  yq eval "$2" "$file"
}

# Field $2 of service $1's container.yml; empty when the file or the key is absent
manifest_get() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  yq eval ".$2 // \"\" | tostring" "$file" 2>/dev/null || true
}

# Service $1's manifest fields into the array MANIFEST: version, description, upstream, license,
# url, memory, toolkit, then its tags space-separated (empty strings when there is no container.yml)
manifest_fields() {
  local file
  file=$(manifest_file "$1")
  MANIFEST=("" "" "" "" "" "" "" "")
  [[ -f "$file" ]] || return 0
  mapfile -t MANIFEST < <(yq eval '[.version, .description, .upstream, .license, .url, .memory, .toolkit] | .[] | (. // "") | tostring' "$file" 2>/dev/null
    yq eval '.tags // [] | select(tag == "!!seq") | [.[] | tostring] | join(" ")' "$file" 2>/dev/null)
  [[ ${#MANIFEST[@]} -eq 8 ]] || MANIFEST=("" "" "" "" "" "" "" "")
}

# Whether service $1's tags have one of <tags> (a comma list: pcm list --tag's, any of)
manifest_has_tag() {
  local t want=",$2,"
  while IFS= read -r t; do
    [[ -z "$t" || "$want" != *",$t,"* ]] || return 0
  done < <(manifest_yq "$1" '.tags // [] | select(tag == "!!seq") | .[] | tostring' 2>/dev/null)
  return 1
}

# A memory size (512m, 2g, 1.5g, 1024k; a plain number is bytes, as in compose) in MiB, rounded
# up. Fails on anything else.
mem_mib() {
  local v="${1,,}" n unit
  v="${v%b}"
  [[ "$v" =~ ^([0-9]+(\.[0-9]+)?)([kmg]?)$ ]] || return 1
  n="${BASH_REMATCH[1]}" unit="${BASH_REMATCH[3]}"
  case "$unit" in
    "") awk -v n="$n" 'BEGIN { m = n / 1048576; printf "%d\n", (m == int(m)) ? m : int(m) + 1 }' ;;
    k)  awk -v n="$n" 'BEGIN { m = n / 1024; printf "%d\n", (m == int(m)) ? m : int(m) + 1 }' ;;
    m)  awk -v n="$n" 'BEGIN { printf "%d\n", (n == int(n)) ? n : int(n) + 1 }' ;;
    g)  awk -v n="$n" 'BEGIN { m = n * 1024; printf "%d\n", (m == int(m)) ? m : int(m) + 1 }' ;;
  esac
}

# Service $1's memory: in MiB, or empty when it declares none (or an invalid one: validate says so)
service_memory() {
  local m
  m=$(manifest_get "$1" memory)
  [[ -n "$m" ]] || return 0
  mem_mib "$m" 2>/dev/null || true
}

# MiB as a person reads it: 1536 -> 1.5G, 512 -> 512M
mib_human() {
  awk -v m="$1" 'BEGIN { if (m >= 1024) { g = m / 1024; if (g == int(g)) printf "%dG\n", g; else printf "%.1fG\n", g } else printf "%dM\n", m }'
}

# container validate: container.yml is a map of known keys with a version; memory parses and is
# what any compose mem_limit says (its depends:, plugins and requires: are rules of their own)
check_manifest() {
  local svc="$1" file k version memory want key limit toolkit
  file=$(manifest_file "$svc")
  if [[ ! -f "$file" ]]; then
    # a project has none unless it wants one: it is a Compose file
    is_project "$svc" && return 0
    v_error "$svc" "no container.yml: a container's manifest (version, description, depends_on, ingress, ...; pcm help manifest)"
    return 0
  fi
  if [[ "$(yq eval 'tag' "$file" 2>/dev/null)" != "!!map" ]]; then
    v_error "$svc" "container.yml is not a YAML map"
    return 0
  fi
  while IFS= read -r k; do
    [[ -z "$k" || " $PCM_MANIFEST_KEYS " == *" $k "* ]] ||
      v_error "$svc" "container.yml: unknown key '$k' (known: $PCM_MANIFEST_KEYS)"
  done < <(yq eval 'keys | .[]' "$file")
  version=$(manifest_get "$svc" version)
  [[ -n "$version" ]] || is_project "$svc" || v_error "$svc" "container.yml: version: is required"
  toolkit=$(manifest_get "$svc" toolkit)
  [[ -z "$toolkit" || "$toolkit" == read || "$toolkit" == write ]] ||
    v_error "$svc" "container.yml: toolkit '$toolkit' is read or write"
  case "$(yq eval '.tags | tag' "$file" 2>/dev/null)" in
    '!!null') ;;
    '!!seq')
      while IFS= read -r k; do
        [[ "$k" =~ $PCM_TAG_RE ]] ||
          v_error "$svc" "container.yml: tags: '$k' is not a tag (lowercase letters, digits and -; a / for a namespace: report, area/billing)"
      done < <(yq eval '.tags[] | tostring' "$file" 2>/dev/null) ;;
    *) v_error "$svc" "container.yml: tags: is a list ([report, area/billing])" ;;
  esac

  memory=$(manifest_get "$svc" memory)
  [[ -n "$memory" ]] || return 0
  if ! want=$(mem_mib "$memory"); then
    v_error "$svc" "container.yml: memory '$memory' is not a size (512m, 2g)"
    return 0
  fi
  # memory: is the limit; a compose mem_limit that says otherwise is a second answer
  while IFS='|' read -r key limit; do
    [[ -n "$key" && -n "$limit" ]] || continue
    limit=$(expand_vars "$svc" "$limit")
    [[ "$(mem_mib "$limit" 2>/dev/null)" == "$want" ]] ||
      v_error "$svc" "services.$key.mem_limit $limit differs from container.yml memory $memory (memory: is the limit; drop mem_limit)"
  done < <(yq eval '.services // {} | to_entries | .[] | .key + "|" + ((.value.mem_limit // "") | tostring)' "$(compose_file "$svc")")
  return 0
}

# The Compose file's top-level x-pcm keys and its services' (services.<name>.x-pcm), each where it
# goes in container.yml: pcm reads its keys there alone (sage ndtesnoyxz Q15), so one left in a
# Compose file is refused, never read
check_no_xpcm() {
  local svc="$1" file k csvc
  file=$(compose_file "$svc")
  if [[ "$(yq eval 'has("x-pcm")' "$file" 2>/dev/null)" == true ]]; then
    while IFS= read -r k; do
      [[ -n "$k" ]] || continue
      v_error "$svc" "$(basename "$file"): x-pcm.$k is container.yml's: move it to container.yml's $k:"
    done < <(yq eval '.["x-pcm"] | select(tag == "!!map") | keys | .[]' "$file" 2>/dev/null)
    [[ "$(yq eval '.["x-pcm"] | tag' "$file" 2>/dev/null)" == '!!map' ]] ||
      v_error "$svc" "$(basename "$file"): x-pcm: pcm's keys are container.yml's: move them there"
  fi
  while IFS= read -r csvc; do
    [[ -n "$csvc" ]] || continue
    v_error "$svc" "$(basename "$file"): services.$csvc.x-pcm is container.yml's: move its keys to container.yml's services.$csvc (optional: true)"
  done < <(yq -r '.services // {} | to_entries | .[] | select(.value | tag == "!!map") | select(.value | has("x-pcm")) | .key' "$file" 2>/dev/null)
  return 0
}

# The override line that makes memory: compose service $2's limit, whatever compose says
_override_memory() {
  local mib
  mib=$(service_memory "$1")
  [[ -n "$mib" ]] || return 0
  printf '    mem_limit: "%sm"\n' "$mib"
}

# --- the memory check before `pcm up` -----------------------------------------

# The pcm ids with a running container, one per line
running_ids() {
  local containers _cid _cname state pid _status
  containers=$(pcm_containers 2>/dev/null) || return 0
  while IFS='|' read -r _cid _cname state pid _status; do
    [[ -n "$pid" && "$state" == running ]] && echo "$pid"
  done <<< "$containers" | sort -u
}

# MiB the host has available (Linux): MemAvailable, via free
host_available_mib() {
  free -m 2>/dev/null | awk '/^Mem:/ { print $7; exit }'
}

# MiB the podman machine has (macOS)
machine_memory_mib() {
  podman machine inspect --format '{{.Resources.Memory}}' 2>/dev/null | head -n1
}

# Sum of the memory of ids $@, in MiB
sum_memory() {
  local id m total=0
  for id in "$@"; do
    m=$(service_memory "$id")
    total=$((total + ${m:-0}))
  done
  echo "$total"
}

# Before `pcm up`: is there room for services $@ (the closure), beside what already runs?
#   Linux: what starts must fit in the host's available memory (what runs already uses its own)
#   macOS: what runs plus what starts must fit in the podman machine. When it does not and no
#          container runs, the machine is resized (stop, set, start) to the sum plus headroom;
#          when something runs, refuse: a resize would stop it
# Services without memory: count as 0, so none declared means no check.
check_memory() {
  local id running_names=" " new=0 used=0 have want
  local -a running=() starting=()
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    running+=("$id")
    running_names+="$(svc_name "$id") "
  done < <(running_ids)
  for id in "$@"; do
    [[ "$running_names" == *" $(svc_name "$id") "* ]] || starting+=("$id")
  done
  new=$(sum_memory "${starting[@]}")
  (( new > 0 )) || return 0
  used=$(sum_memory "${running[@]}")

  if [[ "$OSTYPE" != darwin* ]]; then
    have=$(host_available_mib)
    [[ "$have" =~ ^[0-9]+$ ]] || return 0
    (( new <= have )) && return 0
    anfs_warn "not starting ${starting[*]}: they need $(mib_human "$new"), the host has $(mib_human "$have") available"
    return 1
  fi

  have=$(machine_memory_mib)
  [[ "$have" =~ ^[0-9]+$ ]] || return 0
  (( used + new <= have )) && return 0
  want=$((used + new + ANFS_PCM_MACHINE_HEADROOM))

  local others
  others=$(podman ps --format '{{.Names}}' 2>/dev/null | paste -sd ' ' -)
  if [[ -z "$others" ]]; then
    anfs_warn "the podman machine has $(mib_human "$have"); ${starting[*]} need $(mib_human "$new"): resizing it to $(mib_human "$want")"
    pcm_machine_resize "$want"
    return
  fi
  anfs_warn "not starting ${starting[*]}: they need $(mib_human "$new") beside the $(mib_human "$used") of what runs; the podman machine has $(mib_human "$have")"
  anfs_warn "a resize stops these containers: $others"
  anfs_warn "to resize it: pcm machine resize $(mib_human "$want")"
  return 1
}

# Stop the podman machine if it runs, give it $1 MiB, start it
pcm_machine_resize() {
  local mib="$1" others
  if $PCM_PLAN; then
    if [[ "$(podman machine inspect --format '{{.State}}' 2>/dev/null)" == running ]]; then
      others=$(podman ps --format '{{.Names}}' 2>/dev/null | paste -sd ' ' -)
      pcm_plan stop "the podman machine (running)${others:+: these containers stop with it: $others}"
    fi
    pcm_plan set "the podman machine's memory to $(mib_human "$mib")"
    pcm_plan start "the podman machine"
    return 0
  fi
  if [[ "$(podman machine inspect --format '{{.State}}' 2>/dev/null)" == running ]]; then
    anfs_run "podman machine stop" -- podman machine stop || { anfs_warn "podman machine stop failed"; return 1; }
  fi
  anfs_run "podman machine set" -- podman machine set --memory "$mib" || { anfs_warn "podman machine set --memory $mib failed"; return 1; }
  anfs_run "podman machine start" -- podman machine start || { anfs_warn "podman machine start failed"; return 1; }
}

# `pcm machine resize [size]` (macOS): stop, set, start the podman machine. No size: what runs
# needs, plus headroom. Confirms when containers run, since stopping the machine stops them.
cmd_machine_resize() {
  local size="${1:-}" mib id others have
  [[ "$OSTYPE" == darwin* ]] || { anfs_warn "there is no podman machine on Linux: podman runs natively"; return 1; }
  [[ -n "$(podman machine list --format '{{.Name}}' 2>/dev/null)" ]] ||
    { anfs_warn "there is no podman machine yet; pcm up creates it"; return 1; }
  if [[ -n "$size" ]]; then
    mib=$(mem_mib "$size") || { anfs_warn "'$size' is not a size (4g, 6144m)"; return "$CLI_EX_USAGE"; }
  else
    local -a running=()
    while IFS= read -r id; do [[ -n "$id" ]] && running+=("$id"); done < <(running_ids)
    mib=$(( $(sum_memory "${running[@]}") + ANFS_PCM_MACHINE_HEADROOM ))
  fi
  have=$(machine_memory_mib)
  if [[ "$have" == "$mib" ]]; then
    echo "pcm: the podman machine already has $(mib_human "$mib")"
    return 0
  fi
  others=$(podman ps --format '{{.Names}}' 2>/dev/null | paste -sd ' ' -)
  # the plan: -n's, and before the question (asked only when containers run)
  if ${CLI_OPT[dry-run]:-false} || { [[ -n "$others" ]] && ! ${CLI_OPT[yes]:-false}; }; then
    _pcm_plan_show "machine resize $(mib_human "$mib")" pcm_machine_resize "$mib"
    ! ${CLI_OPT[dry-run]:-false} || return 0
  fi
  [[ -z "$others" ]] || anfs_confirm "resizing stops these containers: $others" \
    "Stop the podman machine (and $others) to give it $(mib_human "$mib")?"
  pcm_machine_resize "$mib" || return 1
  echo "pcm: the podman machine has $(mib_human "$mib")${have:+ (was $(mib_human "$have"))}"
  [[ -z "$others" ]] || echo "pcm: stopped with it: $others (start them again with pcm up)"
}


# --- bind: the settings a bind hook takes and the keys it prints -------------------------------
#
#   bind:
#     settings:                            each key=value setting bind and unbind take
#       database: {type: string, description: ..., pattern: '^[a-z_]+$'}
#       slug: {type: string, required: true}
#       redirect: {type: array, items: {type: string, pattern: ...}}   given once or more
#       token: {type: string, enum: [read]}
#       password: {type: string, sensitive: true}                       a secret: never logged
#     outputs:                             the KEY=VALUE lines bind prints
#       URL: {description: ..., sensitive: true}
#
# JSON Schema's words, as rpc.discover describes a command's params: type (string, integer,
# boolean, array: a setting given more than once), description, required, default, enum,
# pattern (an extended regular expression, as bash's =~ reads it; unanchored unless it says
# ^...$), items (an array's: type, enum, pattern), sensitive. pcm show --json gives it as bind
# (the toolkit API's pcm.container.show); pcm bind, unbind and up refuse a setting it does not
# declare, or one it does that is not valid, before the hook runs (bind_check); pcm validate
# checks it and the hook (validate.sh's bind rule), and each dependent's depends_on settings
# against it (bind.settings).

PCM_BIND_SETTING_KEYS="type description required default enum pattern items sensitive"
PCM_BIND_OUTPUT_KEYS="description sensitive"
PCM_BIND_TYPES="string integer boolean array"

# Service $1's bind: as one line of JSON; empty when it declares none
manifest_bind() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  yq -o json -I0 '.bind // "" | select(. != "")' "$file" 2>/dev/null || true
}

# Service $1's declared settings, a line each: name US type US required US enum (RS-joined) US
# pattern US the items' type US their enum US their pattern; nothing when it declares no bind:
_bind_settings() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  US=$'\x1f' RS=$'\x1e' yq eval 'strenv(US) as $us | strenv(RS) as $rs | .bind.settings // {} | to_entries | .[]
    | [.key, (.value.type // "string"), ((.value.required // false) | tostring),
    ((.value.enum // []) | map(tostring) | join($rs)), (.value.pattern // ""), (.value.items.type // "string"),
    ((.value.items.enum // []) | map(tostring) | join($rs)), (.value.items.pattern // "")] | join($us)' "$file" 2>/dev/null
}

# Whether value $2 is a $1 (string integer boolean) in enum $3 (RS-joined) matching pattern $4;
# the reason it is not in REPLY
_bind_value_ok() {
  local type="$1" v="$2" enum="$3" pattern="$4" e
  REPLY=""
  case "$type" in
    integer) [[ "$v" =~ ^-?[0-9]+$ ]] || { REPLY="is an integer"; return 1; } ;;
    boolean) [[ "$v" == true || "$v" == false ]] || { REPLY="is true or false"; return 1; } ;;
  esac
  if [[ -n "$enum" ]]; then
    local -a es=()
    IFS=$'\x1e' read -r -a es <<< "$enum"
    for e in "${es[@]}"; do [[ "$v" != "$e" ]] || return 0; done
    REPLY="is one of: ${es[*]}"
    return 1
  fi
  if [[ -n "$pattern" ]] && ! [[ "$v" =~ $pattern ]]; then
    REPLY="matches $pattern"
    return 1
  fi
  return 0
}

# Check the key=value settings $3... for hook $2 (bind, unbind) of service $1 against its bind:
# before the hook runs: a setting it does not declare, a value that is not valid, one given twice
# that is no array, a required one missing. Nothing declared, nothing checked (pcm validate
# fails the hook). 1, with the reason in BIND_CHECK_ERR, the setting's name in BIND_CHECK_FIELD
# and cli_field_err's code in BIND_CHECK_CODE (unknown, invalid, required).
bind_check() {
  local svc="$1" hook="$2" s name v line type req enum pattern itype ienum ipattern known=""
  shift 2
  BIND_CHECK_ERR="" BIND_CHECK_FIELD="" BIND_CHECK_CODE=invalid
  [[ -n "$(manifest_bind "$svc")" ]] || return 0
  local -A decl=() given=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    decl[${line%%$'\x1f'*}]=$line
    known+="${known:+, }${line%%$'\x1f'*}"
  done < <(_bind_settings "$svc")
  for s in "$@"; do
    name=${s%%=*} v=${s#*=}
    BIND_CHECK_FIELD=$name
    if [[ -z "${decl[$name]+x}" ]]; then
      BIND_CHECK_ERR="$(svc_name "$svc")'s $hook takes no setting '$name' (container.yml's bind: ${known:-none})"
      BIND_CHECK_CODE=unknown
      return 1
    fi
    IFS=$'\x1f' read -r _ type req enum pattern itype ienum ipattern <<< "${decl[$name]}"
    if [[ "$type" == array ]]; then
      _bind_value_ok "$itype" "$v" "$ienum" "$ipattern" ||
        { BIND_CHECK_ERR="$(svc_name "$svc")'s $name $REPLY"; return 1; }
    else
      if [[ -n "${given[$name]:-}" ]]; then
        BIND_CHECK_ERR="$(svc_name "$svc")'s $name is given once (it is no array)"
        return 1
      fi
      _bind_value_ok "$type" "$v" "$enum" "$pattern" ||
        { BIND_CHECK_ERR="$(svc_name "$svc")'s $name $REPLY"; return 1; }
    fi
    given[$name]=1
  done
  for name in "${!decl[@]}"; do
    IFS=$'\x1f' read -r _ type req _ <<< "${decl[$name]}"
    if [[ "$req" == true && -z "${given[$name]:-}" ]]; then
      BIND_CHECK_FIELD=$name BIND_CHECK_CODE=required
      BIND_CHECK_ERR="$(svc_name "$svc")'s $hook needs $name= (container.yml's bind: says it is required)"
      return 1
    fi
  done
  BIND_CHECK_FIELD=""
  return 0
}

# What the hook's argument loop takes, a key a line: its case arms' <key>=*) patterns, and
# [[ "$arg" == <key>=* ]] tests. Nothing when it reads none so (pcm validate cannot tell)
_bind_hook_keys() {
  grep -oE '^[[:space:]]*[a-z_][a-z0-9_]*=\*(\|[a-z_][a-z0-9_]*=\*)*\)|== *"?[a-z_][a-z0-9_]*=\*' "$1" 2>/dev/null |
    grep -oE '[a-z_][a-z0-9_]*=\*' | sed 's/=\*$//' | sort -u
}

# pcm validate's bind: a service with a bind hook declares its bind: (settings and outputs, each
# key's words JSON Schema's), and the hook takes the settings it declares, no more; bind:
# without a hook is said
check_bind_schema() {
  local svc="$1" file json k bad hook
  file=$(manifest_file "$svc")
  hook="$(svc_dir "$svc")/bind"
  json=$(manifest_bind "$svc")
  if [[ -z "$json" ]]; then
    [[ ! -x "$hook" ]] || v_error "$svc" "it has a bind hook but container.yml declares no bind: (its settings and outputs)" \
      "add bind: {settings: {<key>: {type, description}}, outputs: {<KEY>: {description}}} (pcm help manifest)"
    return 0
  fi
  [[ -x "$hook" ]] || v_warn "$svc" "container.yml declares bind: but it has no bind hook"
  if [[ "$(yq eval '.bind | tag' "$file")" != '!!map' ]] ||
    [[ -n "$(yq eval '.bind | keys | .[] | select(. != "settings" and . != "outputs")' "$file")" ]]; then
    v_error "$svc" "container.yml: bind: is a map of settings and outputs"
    return 0
  fi
  while IFS=$'\t' read -r k bad; do
    [[ -n "$k" ]] || continue
    v_error "$svc" "container.yml: bind.settings.$k: $bad"
  done < <(yq eval '.bind.settings // {} | to_entries | .[] |
    select(.value | tag != "!!map") | .key + "\tis a map (type, description, ...)"' "$file"
    yq eval '.bind.settings // {} | to_entries | .[] | select(.value | tag == "!!map") | .key as $k | .value | keys | .[] |
      select(test("^('"${PCM_BIND_SETTING_KEYS// /|}"')$") | not) | $k + "\tunknown key " + . + " (known: '"$PCM_BIND_SETTING_KEYS"')"' "$file"
    yq eval '.bind.settings // {} | to_entries | .[] | select(.value | tag == "!!map") | select((.value.type // "string") | test("^('"${PCM_BIND_TYPES// /|}"')$") | not) |
      .key + "\ttype " + (.value.type | tostring) + " is one of '"$PCM_BIND_TYPES"'"' "$file"
    yq eval '.bind.settings // {} | to_entries | .[] | select(.value | tag == "!!map") | select(.value.items and .value.type != "array") |
      .key + "\titems is an array'"'"'s"' "$file"
    yq eval '.bind.settings // {} | to_entries | .[] | select(.key | test("^[a-z_][a-z0-9_]*$") | not) |
      .key + "\ta setting is named [a-z_][a-z0-9_]*"' "$file") 2>/dev/null
  while IFS=$'\t' read -r k bad; do
    [[ -n "$k" ]] || continue
    v_error "$svc" "container.yml: bind.outputs.$k: $bad"
  done < <(yq eval '.bind.outputs // {} | to_entries | .[] | select(.key | test("^[A-Z][A-Z0-9_]*$") | not) |
      .key + "\tan output is a KEY ([A-Z][A-Z0-9_]*), as the hook prints it"' "$file"
    yq eval '.bind.outputs // {} | to_entries | .[] | select(.value | tag == "!!map") | .key as $k | .value | keys | .[] |
      select(test("^('"${PCM_BIND_OUTPUT_KEYS// /|}"')$") | not) | $k + "\tunknown key " + . + " (known: '"$PCM_BIND_OUTPUT_KEYS"')"' "$file" 2>/dev/null)
  # the hook's own loop against what is declared
  [[ -x "$hook" ]] || return 0
  local -a takes=() declared=()
  mapfile -t takes < <(_bind_hook_keys "$hook")
  ((${#takes[@]})) || return 0
  mapfile -t declared < <(yq eval '.bind.settings // {} | keys | .[]' "$file" 2>/dev/null)
  for k in "${declared[@]}"; do
    [[ " ${takes[*]} " == *" $k "* ]] || v_error "$svc" "container.yml: bind.settings.$k: the bind hook does not take $k="
  done
  for k in "${takes[@]}"; do
    [[ " ${declared[*]} " == *" $k "* ]] || v_error "$svc" "the bind hook takes $k= but container.yml's bind.settings does not declare it (pcm refuses it)"
  done
}

# pcm validate's bind.settings: each dependency's settings in its depends_on (the map form) are
# what that dependency's bind: takes (bind_check), as pcm up checks them before the hook runs
check_bind_settings() {
  local svc="$1" spec dep line
  local -a settings=()
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    dep=$(dep_canon "$svc" "$spec" 2>/dev/null) && [[ -n "$dep" ]] || continue
    has_hook bind "$dep" || continue
    settings=()
    while IFS= read -r line; do
      [[ -n "$line" ]] && settings+=("$line")
    done < <(dep_settings "$svc" "$spec")
    bind_check "$dep" bind "${settings[@]}" ||
      v_error "$svc" "container.yml: depends_on.$spec: $BIND_CHECK_ERR"
  done < <(declared_deps "$svc")
}

# What service $1's bind: says, for pcm show: a line a setting (name, type, required, sensitive:
# its description) and an output
bind_text() {
  yq eval '(.bind.settings // {} | to_entries | .[] | "setting " + .key + " (" + (.value.type // "string")
      + (if .value.required == true then ", required" else "" end)
      + (if .value.sensitive == true then ", sensitive" else "" end) + ")"
      + (if (.value.description // "") != "" then ": " + .value.description else "" end)),
    (.bind.outputs // {} | to_entries | .[] | "output " + .key
      + (if .value.sensitive == true then " (sensitive)" else "" end)
      + (if (.value.description // "") != "" then ": " + .value.description else "" end))' "$(manifest_file "$1")" 2>/dev/null
}
