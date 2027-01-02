#!/usr/bin/env bash
# pcm library: a container against pcm's conventions, in the validate group's rows (core's
# lib/anfs/validate.sh, anfs-g2buy). Sourced by ~/.local/bin/pcm; defines functions only.
#
#   pcm validate [svc|DIR...]   cli_validate_container: static, the definition alone
#                                         (compose.yml, container.yml, .env.schema's shape,
#                                         the host ports and hosts it shares with others, from the
#                                         schema's plain defaults): no varlock, no .env, no podman
#   pcm installation validate [svc...]       cli_validate_installed: what this host has for it (its
#                                         .env through varlock, the allowed mounts, the pulled
#                                         images' VOLUMEs, the edges' providers' checks)
#
# up (install), build and run call the same in-process first (validate_services, then
# validate_host_services for up and run): the rows not ok on stderr, refused on a fail, naming
# `pcm validate <name>` (or installed) as next:. A DIR is a checkout's container (a path:
# /, ., ~): the directory beside it is an origin above the others for the run, so its depends_on
# resolve there first; the thing is the directory. --staged and --at (the group's) give such paths.

# Cache service $1's env as resolved by varlock (KEY=value lines); fails if the
# env doesn't pass its .env.schema. Call from the main shell: $(...) loses the cache.
# Static (_pcm_static, validate_services): no varlock; the schema's plain defaults instead
load_env() {
  local var="RESOLVED_ENV_${1//[^A-Za-z0-9_]/_}" out
  if [[ -n "${_pcm_static:-}" ]]; then schema_env "$1"; return 0; fi
  [[ -z "${!var+x}" ]] || return 0
  out=$(in_service_dir "$1" varlock load --format env 2>/dev/null) || return 1
  printf -v "$var" '%s' "$out"
}

# Service $1's .env.schema's defaults and its local.env, NAME=value lines, cached as load_env caches (a value naming
# another, ${X}, is expanded as it is read: env_value); a value that is a function's (exec(),
# fallback(), ref()) is varlock's to resolve, so left out, its name in SCHEMA_FN_<svc> (env_unknown).
# Reads neither .env nor state.env (pcm's secrets)
schema_env() {
  local var="SCHEMA_ENV_${1//[^A-Za-z0-9_]/_}" fn="SCHEMA_FN_${1//[^A-Za-z0-9_]/_}" f all
  [[ -z "${!var+x}" ]] || return 0
  f="$(svc_dir "$1")/.env.schema"
  all=$( [[ ! -f "$f" ]] || sed -nE 's/^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$/\2=\3/p' "$f" |
    sed -E 's/[[:space:]]+#.*$//' )
  # the person's settings for it here (local.env, over the schema's: export_env_overrides' order;
  # never state.env, pcm's secrets)
  f=$(pcm_local_env "$1")
  [[ ! -f "$f" ]] || all+=$'\n'"$(anfs_conf_read "$f" | tr '\t' '=')"
  printf -v "$var" '%s' "$(grep -vE '^[^=]*=.*[(]' <<< "$all")"
  # a function's value is unknown here, unless local.env sets the name (the last line wins)
  printf -v "$fn" '%s' " $(awk -F= '{ last[$1] = $0 } END { for (k in last) if (last[k] ~ /^[^=]*=.*[(]/) print k }' <<< "$all" | paste -sd ' ' -) "
}

# Static (_pcm_static): true when <string> names a variable only up knows the value of: one
# pcm sets (ANFS_PCM_*, not in the environment: ANFS_PCM_PODMAN_SOCKET, a binding's) or one .env.schema
# gives by a function (exec(), fallback()). A rule leaves such a value alone: up checks it
# Usage: env_unknown <svc> <string>
env_unknown() {
  [[ -n "${_pcm_static:-}" ]] || return 1
  local s="$2" name var="SCHEMA_FN_${1//[^A-Za-z0-9_]/_}"
  local re='\$\{([A-Za-z_][A-Za-z0-9_]*)'
  [[ -n "${!var+x}" ]] || schema_env "$1"
  while [[ "$s" =~ $re ]]; do
    name="${BASH_REMATCH[1]}" s="${s#*"${BASH_REMATCH[0]}"}"
    [[ -z "${!name+x}" ]] || continue
    [[ "$name" != ANFS_PCM_* && "${!var-}" != *" $name "* ]] || return 0
  done
  return 1
}

# Value of variable $2 for service $1: the environment first, then the env
# load_env resolved (.env over .env.schema defaults); static, local.env's, else the schema's default
env_value() {
  local name="$2" var="RESOLVED_ENV_${1//[^A-Za-z0-9_]/_}" line static=false
  # its own volumes' directory, as its run has it (runtime.sh's in_service_dir)
  if [[ "$name" == ANFS_PCM_VOLUMES_DIR ]] && ! is_project "$1"; then
    svc_volumes_home "$1"
    return 0
  fi
  if [[ -n "${!name+x}" ]]; then
    echo "${!name}"
    return 0
  fi
  if [[ -z "${!var+x}" && -n "${_pcm_static:-}" ]]; then
    static=true var="SCHEMA_ENV_${1//[^A-Za-z0-9_]/_}"
    [[ -n "${!var+x}" ]] || schema_env "$1"
  fi
  line=$(grep -E "^${name}=" <<< "${!var-}" | tail -n1) || true
  line="${line#*=}"
  line="${line%\"}"; line="${line#\"}"
  line="${line%\'}"; line="${line#\'}"
  # a default naming another (${ANFS_PCM_VOLUMES_DIR}/x): as varlock expands it, a few levels deep
  if $static && [[ "$line" == *'${'* ]] && (( ${_pcm_v_depth:-0} < 4 )); then
    _pcm_v_depth=$(( ${_pcm_v_depth:-0} + 1 )) expand_vars "$1" "$line"
    return 0
  fi
  echo "$line"
}

# Expand ${VAR} and ${VAR:-default} in $2 as compose would for service $1
expand_vars() {
  local svc="$1" s="$2" out="" name def val
  local re='^([^$]*)\$\{([A-Za-z_][A-Za-z0-9_]*)(:?-([^}]*))?\}(.*)$'
  while [[ "$s" =~ $re ]]; do
    out+="${BASH_REMATCH[1]}"
    name="${BASH_REMATCH[2]}"
    def="${BASH_REMATCH[4]}"
    s="${BASH_REMATCH[5]}"
    val=$(env_value "$svc" "$name")
    out+="${val:-$def}"
  done
  echo "$out$s"
}

# Mounts for service $1, one per line: key|type|source|target|read_only
# type is tmpfs, anonymous, invalid, or the declared/short-syntax type; source is unexpanded
service_mounts() {
  local file kind key a b c d
  local re='^((\$\{[^}]*\}|[^:$])*):([^:]+)(:([^:]*))?$'
  while IFS= read -r file; do
    while IFS='|' read -r kind key a b c d; do
      if [[ "$kind" == "M" ]]; then
        if [[ -z "$b" && "$a" != "tmpfs" ]]; then a="anonymous"; fi
        echo "$key|$a|$b|$c|$d"
      elif [[ "$a" != *:* ]]; then
        echo "$key|anonymous||$a|false"
      elif [[ "$a" =~ $re ]]; then
        if [[ ",${BASH_REMATCH[5]}," == *,ro,* ]]; then d=true; else d=false; fi
        echo "$key|bind|${BASH_REMATCH[1]}|${BASH_REMATCH[3]}|$d"
      else
        echo "$key|invalid|$a||false"
      fi
    done < <(yq eval '.services // {} | to_entries | .[] | .key as $k | (.value.volumes // [])[] |
      ((select(tag == "!!str") | "S|" + $k + "|" + .),
       (select(tag == "!!map") | "M|" + $k + "|" + (.type // "volume") + "|" + (.source // "") + "|" + (.target // "") + "|" + ((.read_only // false) | tostring)))' "$file")
  done < <(compose_files "$1")
}

# Host ports published by service $1, one per line
service_ports() {
  service_binds "$1" | awk '{ print $2 }'
}

# Host ports published by service $1, "<address> <port> <protocol>" a line: the address as written
# ("*" when none is), the port a number or a range (lo-hi), the protocol tcp, udp or sctp. Short
# syntax ([ip:]host:container[/protocol], an IPv6 address bracketed or not) and long (host_ip,
# published, protocol)
service_binds() {
  local svc="$1" key ip entry addr port proto rest file
  while IFS= read -r file; do
    while IFS='|' read -r key ip entry; do
      entry=$(expand_vars "$svc" "$entry")
      ip=$(expand_vars "$svc" "$ip")
      if [[ -n "$ip" ]]; then
        if [[ "$ip" == *:* && "$ip" != \[* ]]; then entry="[$ip]:$entry"; else entry="$ip:$entry"; fi
      fi
      proto=tcp
      if [[ "$entry" == */* ]]; then proto="${entry##*/}" entry="${entry%/*}"; fi
      addr=""
      if [[ "$entry" == \[* ]]; then
        addr="${entry%%]*}" addr="${addr#\[}" rest="${entry#*]}" rest="${rest#:}"
        [[ "$rest" == *:* ]] || continue
        port="${rest%%:*}"
      else
        case "$entry" in
          *:*:*) addr="${entry%:*:*}"; port="${entry%:*}"; port="${port##*:}" ;;
          *:*)   port="${entry%%:*}" ;;
          *)     continue ;;
        esac
      fi
      [[ -n "$port" ]] && echo "${addr:-*} $port ${proto,,}"
    done < <(yq eval '.services // {} | to_entries | .[] | .key as $k | (.value.ports // [])[] |
      ((select(tag != "!!map") | $k + "||" + tostring),
       (select(tag == "!!map" and .published != null) | $k + "|" + ((.host_ip // "") | tostring) + "|" + (.published | tostring) + ":" + (.target | tostring) + "/" + ((.protocol // "tcp") | tostring)))' "$file")
  done < <(compose_files "$svc")
  return 0
}

# A host address as compared: no brackets, zone or IPv4-mapped prefix, lower case; "*" for a
# wildcard (none, *, 0.0.0.0, ::)
pcm_host_addr() {
  local a="${1#\[}"
  a="${a%]}" a="${a%%\%*}" a="${a,,}"
  [[ "$a" != ::ffff:*.* ]] || a="${a#::ffff:}"
  case "$a" in ""|"*"|0.0.0.0|::) a="*" ;; esac
  echo "$a"
}

# Two host addresses clash on one port when either is a wildcard or both are the same
pcm_addrs_clash() {
  local a b
  a=$(pcm_host_addr "$1") b=$(pcm_host_addr "$2")
  [[ "$a" == "*" || "$b" == "*" || "$a" == "$b" ]]
}

# A port as messages name it: 53 (tcp), 53/udp
pcm_port_label() {
  if [[ "${2:-tcp}" == tcp ]]; then echo "$1"; else echo "$1/$2"; fi
}

# --- the rows (core's anfs_finding) -------------------------------------------------------------

# The rule being checked (_pcm_v), its file, and the rows it has given
_pcm_v_rule="" _pcm_v_file="" _pcm_v_n=0
# A checkout's container's id -> its directory, the thing its rows are of (pcm_v_dirs)
declare -gA _pcm_v_dir=()
# Other services' host ports and ingress hosts, read once a run (check_ports, check_ingress)
declare -gA _pcm_v_ports=() _pcm_v_hosts=()

# core's validate.sh, for anfs_finding outside the group's commands (up, build, run, a test)
_pcm_v_lib() {
  declare -F anfs_finding >/dev/null || source "$_ANFS_LIB_DIR/validate.sh"
}

# What a row about service $1 is of: a checkout's directory, a project's file, else its id
pcm_v_thing() {
  if [[ -n "${_pcm_v_dir[$1]:-}" ]]; then echo "${_pcm_v_dir[$1]}"
  elif is_project "$1"; then echo "$PCM_PROJECT_FILE"
  else echo "$1"
  fi
}

# A fail (v_error) or warn (v_warn) row of the rule being checked, about service $1
v_error() {
  _pcm_v_lib
  anfs_finding "$(pcm_v_thing "$1")" "${_pcm_v_rule:-container}" fail "$2" ${_pcm_v_file:+file="$_pcm_v_file"} ${3:+fix="$3"}
  VALIDATE_ERRORS=$((VALIDATE_ERRORS + 1)) _pcm_v_n=$((_pcm_v_n + 1))
}

v_warn() {
  _pcm_v_lib
  anfs_finding "$(pcm_v_thing "$1")" "${_pcm_v_rule:-container}" warn "$2" ${_pcm_v_file:+file="$_pcm_v_file"} ${3:+fix="$3"}
  _pcm_v_n=$((_pcm_v_n + 1))
}

# One rule on service <svc>: <fn> says what it finds (v_error, v_warn); nothing said is an ok row
# Usage: _pcm_v <rule> <file> <ok detail> <fn> <svc>
_pcm_v() {
  local n=$_pcm_v_n
  _pcm_v_rule="$1" _pcm_v_file="$2"
  "$4" "$5" || true
  (( _pcm_v_n > n )) || anfs_finding "$(pcm_v_thing "$5")" "$1" ok "$3" ${2:+file="$2"}
  _pcm_v_rule="" _pcm_v_file=""
}

# The rows not ok so far, aligned on stderr with the counts (up's, build's, run's, a test's); none
# when every one is ok. Usage: _pcm_v_said <what, for the counts>
_pcm_v_said() {
  (( ${_ANFS_V_N[fail]:-0} + ${_ANFS_V_N[warn]:-0} )) || return 0
  local cmd="${CLI_COMMAND:-}" all="${CLI_OPT[all]:-false}" strict="${CLI_OPT[strict]:-false}"
  CLI_OPT[all]=false CLI_OPT[strict]=false CLI_COMMAND="$1"
  [[ -n "${CLI_TABLE[$CLI_COMMAND]:-}" ]] || _cli_table_declare "$CLI_COMMAND" "$_CLI_VALIDATE_TABLE"
  _ANFS_TABLE=aligned anfs_validate_end "pcm $1" >&2 || true
  CLI_OPT[all]="$all" CLI_OPT[strict]="$strict" CLI_COMMAND="$cmd"
}

# --- the rules ------------------------------------------------------------------------------------

# Static: the rule's file (_pcm_v's) is there and parses as a YAML map (yq's first error line when
# it does not), of service $1
check_parses() {
  local f="$_pcm_v_file" err
  [[ -f "$f" ]] || { v_error "$1" "${f##*/}: not there"; return 0; }
  if ! err=$(yq -e 'tag == "!!map"' "$f" 2>&1 >/dev/null); then
    v_error "$1" "${f##*/} does not parse as a YAML map${err:+: ${err%%$'\n'*}}"
  fi
  return 0
}

# Static: an .env.schema when compose.yml or container.yml uses variables (a project's are
# Compose's: its .env, the environment); each of its lines a comment or NAME=value; a variable
# they use with no default that it does not declare (but pcm's own, ANFS_PCM_*, and the
# environment's, HOME) a warning
check_env_schema() {
  local svc="$1" schema file n line name
  local -A declared=() said=()
  schema="$(svc_dir "$svc")/.env.schema"
  if [[ ! -f "$schema" ]]; then
    if ! is_project "$svc"; then
      for file in "$(compose_file "$svc")" "$(manifest_file "$svc")"; do
        [[ -f "$file" ]] && grep -q '\${' "$file" || continue
        v_error "$svc" "$(basename "$file") uses variables but there is no .env.schema"
        break
      done
    fi
    return 0
  fi
  n=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -n "$line" && "$line" != "#"* ]] || continue
    line="${line#export }"
    if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)= ]]; then declared[${BASH_REMATCH[1]}]=1
    else v_error "$svc" ".env.schema line $n: '$line' is not NAME=value (or a # comment)"
    fi
  done < "$schema"
  while IFS= read -r file; do
    while IFS= read -r name; do
      [[ -n "$name" && "$name" != ANFS_PCM_* && -z "${!name+x}" && -z "${declared[$name]:-}" && -z "${said[$name]:-}" ]] || continue
      said[$name]=1
      v_warn "$svc" "$(basename "$file") uses \${$name} with no default, and .env.schema does not declare it"
    done < <(sed 's/\$\$//g; s/^[[:space:]]*#.*//' "$file" | grep -oE '\$\{[A-Za-z_][A-Za-z0-9_]*\}' | sed 's/^..//; s/.$//' | sort -u)
  done < <(compose_files "$svc"; [[ ! -f "$(manifest_file "$svc")" ]] || manifest_file "$svc")
  return 0
}

# Installed: the service's env resolves through varlock and passes its .env.schema
check_env() {
  local svc="$1"
  [[ -f "$(svc_dir "$svc")/.env.schema" ]] || return 0
  if ! command -v varlock >/dev/null 2>&1; then
    v_error "$svc" "varlock is not installed; it resolves .env.schema" "ppm install varlock"
    return 0
  fi
  if ! load_env "$svc"; then
    in_service_dir "$svc" varlock load >&2 || true
    v_error "$svc" "env does not pass .env.schema (details above: varlock load)"
  fi
  return 0
}

# A variable inside another's default (${A:-${B}/x}) is Compose's, but podman-compose (pcm's
# runner) does not read it: a volume becomes "volume [...] not defined in top level" and any
# other value is left half-expanded (${B/x}). Refused with the line, before compose sees it.
check_nested_vars() {
  local svc="$1" n line file
  while IFS= read -r file; do
      while IFS=: read -r n line; do
        [[ -n "$n" ]] || continue
        line="${line#"${line%%[![:space:]]*}"}"
        [[ "$line" != "#"* ]] || continue
        v_error "$svc" "$(basename "$file") line $n: '$line' has a variable in another's default, which podman-compose cannot read; make the default a plain value"
      done < <(sed 's/\$\$//g' "$file" | grep -nE '\$\{[^}]*\$\{' || true)
  done < <(compose_files "$svc")
  return 0
}

# container.yml's overrides: each a file beside compose.yml (a plain name once expanded: no
# directory, not compose.yml), that exists, and changes only what compose.yml's services run
# with: top-level services: alone (no volumes, networks or name), none that compose.yml lacks, and no
# image or build (the image is compose.yml's, which pcm upgrade pins)
check_overrides() {
  local svc="$1" spec name path base key keys services
  base=$(compose_file "$svc")
  services=" $(yq eval '.services // {} | keys | .[]' "$base" | paste -sd ' ' -) "
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    # a name only up knows (a function's default picks the file): up checks it
    ! env_unknown "$svc" "$spec" || continue
    name=$(expand_vars "$svc" "$spec")
    if [[ ! "$name" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ || "$name" == "$(basename "$base")" ]]; then
      v_error "$svc" "container.yml: overrides: '$spec' ($name) must name a compose file beside compose.yml"
      continue
    fi
    path="$(dirname "$base")/$name"
    if [[ ! -f "$path" ]]; then
      v_error "$svc" "container.yml: overrides: '$spec': there is no $name beside compose.yml"
      continue
    fi
    if ! keys=$(yq eval 'keys | .[]' "$path" 2>/dev/null); then
      v_error "$svc" "container.yml: overrides: $name is not YAML"
      continue
    fi
    for key in $keys; do
      [[ "$key" == services ]] || v_error "$svc" "container.yml: overrides: $name has top-level '$key'; an override holds services: alone"
    done
    while IFS='|' read -r key keys; do
      [[ -n "$key" ]] || continue
      if [[ "$services" != *" $key "* ]]; then
        v_error "$svc" "container.yml: overrides: $name has service '$key', which compose.yml does not"
      elif [[ "$keys" == *" image "* || "$keys" == *" build "* ]]; then
        v_error "$svc" "container.yml: overrides: $name sets services.$key's image or build, which are compose.yml's"
      fi
    done < <(yq eval '.services // {} | to_entries | .[] | .key + "| " + ((.value // {}) | keys | join(" ")) + " "' "$path")
  done < <(compose_override_specs "$svc")
  return 0
}

# Volumes must be bind mounts under ${ANFS_PCM_VOLUMES_DIR}/<service>/,
# or read-only mounts from the service directory
check_volumes() {
  local svc="$1" key type src target ro path where name line dir vols
  local -a allowed=()
  if is_project "$svc"; then check_project_volumes "$svc"; return 0; fi
  dir=$(svc_dir "$svc")
  name=$(svc_name "$svc")
  vols=$(svc_volumes "$svc")

  # container.yml's allow_mounts: extra host paths this service may mount
  while IFS= read -r line; do
    [[ -n "$line" ]] && allowed+=("$(expand_vars "$svc" "$line")")
  done < <(manifest_yq "$svc" '.allow_mounts // [] | .[]')

  while IFS='|' read -r key type src target ro; do
    where="services.$key.volumes $target"
    case "$type" in
      tmpfs) continue ;;
      invalid) v_error "$svc" "services.$key.volumes: can't parse '$src'"; continue ;;
      anonymous) v_error "$svc" "$where: anonymous volume; bind mount it from \${ANFS_PCM_VOLUMES_DIR}/$name/"; continue ;;
    esac

    # a path only up knows (a socket pcm finds, a function's default): up checks it
    ! env_unknown "$svc" "$src" || continue
    path=$(expand_vars "$svc" "$src")
    case "$path" in
      "~"*) path="$HOME${path:1}" ;;
      .*)   path="$dir/$path" ;;
    esac

    if [[ -z "$path" ]]; then
      v_error "$svc" "$where: '$src' expands to an empty path"
      continue
    fi

    # an allowed mount: whether it is there is this host's (check_allowed_mounts)
    if in_list "$path" "${allowed[@]}"; then
      continue
    fi

    if [[ "$path" != /* ]]; then
      v_error "$svc" "$where: named volume '$src'; bind mount it from \${ANFS_PCM_VOLUMES_DIR}/$name/"
    elif [[ "$path" == */../* || "$path" == */.. ]]; then
      v_error "$svc" "$where: '$src' must not contain '..'"
    elif under "$path" "$vols"; then
      :
    elif [[ "$ro" == "true" ]] && under "$path" "$dir"; then
      :
    elif [[ "$ro" == "true" ]]; then
      v_error "$svc" "$where: read-only mount '$src' must come from the service directory"
    else
      v_error "$svc" "$where: '$src' is outside \${ANFS_PCM_VOLUMES_DIR}/$name/ (read-only mounts may use the service directory)"
    fi
  done < <(service_mounts "$svc")

  while IFS= read -r line; do
    [[ -n "$line" ]] && v_error "$svc" "declares named volume '$line' under top-level volumes:"
  done < <(yq eval '.volumes // {} | keys | .[]' "$(compose_file "$svc")")
  return 0
}

# Installed: each allow_mounts path (container.yml) a service mounts is there. On macOS sources live in the
# podman machine VM, so they can't be checked from here. One under the service's own volumes is
# pcm's to make: up creates it (ensure_mount_dirs) after validate, so missing on a first run is not
# an error (telemetry's default GRAFANA_DASHBOARDS_DIR, an allowed mount so a project's directory
# can replace it)
check_allowed_mounts() {
  local svc="$1" key type src target ro path where line vols
  local -a allowed=()
  [[ "$OSTYPE" != darwin* ]] || return 0
  is_project "$svc" && return 0
  vols=$(svc_volumes "$svc")
  while IFS= read -r line; do
    [[ -n "$line" ]] && allowed+=("$(expand_vars "$svc" "$line")")
  done < <(manifest_yq "$svc" '.allow_mounts // [] | .[]')
  (( ${#allowed[@]} )) || return 0
  while IFS='|' read -r key type src target ro; do
    [[ "$type" != tmpfs && "$type" != invalid && "$type" != anonymous ]] || continue
    where="services.$key.volumes $target"
    path=$(expand_vars "$svc" "$src")
    case "$path" in
      "~"*) path="$HOME${path:1}" ;;
      .*)   path="$(svc_dir "$svc")/$path" ;;
    esac
    in_list "$path" "${allowed[@]}" || continue
    [[ ! -e "$path" ]] && ! under "$path" "$vols" || continue
    if [[ "$path" == */podman.sock ]]; then
      v_error "$svc" "$where: podman API socket $path not found; enable it with: systemctl --user enable --now podman.socket"
    else
      # A file a package it depends on makes (anfs/ui's anfs/nats reader): up installs them
      # before it validates, so while one is not installed yet it is a warning, not an error
      # (an upgrade, a validate of everything); with them all installed it is an error
      local pdeps pending
      pdeps=$(manifest_depends "$svc" | paste -sd ' ' -)
      pending=""
      [[ -z "$pdeps" ]] || pending=$(pkg_deps_not_installed "$svc" | paste -sd ' ' -)
      if [[ -n "$pending" ]]; then
        v_warn "$svc" "$where: allowed mount '$src' ($path) does not exist yet: it depends on $pending, not installed (pcm up $(svc_name "$svc") installs them first)"
      elif [[ -n "$pdeps" ]]; then
        v_error "$svc" "$where: allowed mount '$src' ($path) does not exist, though $pdeps (what it depends on) are installed" "ppm install -r $pdeps"
      else
        v_error "$svc" "$where: allowed mount '$src' ($path) does not exist"
      fi
    fi
  done < <(service_mounts "$svc")
  return 0
}

# A project's volumes are Compose's: named ones (declared under the top-level volumes:, made as
# <project>_<name>) and bind mounts where the file says. Only an anonymous one is refused: a new
# one for every container, data that nothing finds again.
check_project_volumes() {
  local svc="$1" key type src target ro
  while IFS='|' read -r key type src target ro; do
    case "$type" in
      invalid) v_error "$svc" "services.$key.volumes: can't parse '$src'" ;;
      anonymous) v_error "$svc" "services.$key.volumes $target: anonymous volume; name it (a top-level volumes: entry, made as <project>_<name>)" ;;
    esac
  done < <(service_mounts "$svc")
  return 0
}

# VOLUMEs declared by an image (if pulled) must be covered by a mount,
# otherwise podman creates a new anonymous volume on every container create
check_image_volumes() {
  local svc="$1" key image vol target covered
  local -a targets
  while IFS='|' read -r key image; do
    [[ -n "$image" ]] || continue
    image=$(expand_vars "$svc" "$image")
    podman image exists "$image" 2>/dev/null || continue

    targets=()
    while IFS='|' read -r _ _ _ target _; do
      [[ -n "$target" ]] && targets+=("${target%/}")
    done < <(service_mounts "$svc" | grep "^$key|")

    while IFS= read -r vol; do
      [[ -n "$vol" ]] || continue
      covered=false
      for target in "${targets[@]}"; do
        if under "$vol" "$target"; then covered=true; break; fi
      done
      if [[ "$covered" != true ]]; then
        v_warn "$svc" "services.$key: image $image declares VOLUME $vol but nothing is mounted there; podman creates a new anonymous volume for every container"
      fi
    done < <(podman image inspect --format '{{json .Config.Volumes}}' "$image" | yq -p json -o yaml '. // {} | keys | .[]')
  done < <(yq eval '.services // {} | to_entries | .[] | .key + "|" + (.value.image // "")' "$(compose_file "$svc")")
  return 0
}

# Print a dependency path from $2 back to $1, if one exists
find_cycle() {
  local start="$1" cur="$2" chain="$3" dep
  local -a deps=()
  while IFS= read -r dep; do
    [[ -n "$dep" ]] && deps+=("$dep")
  done < <(dep_ids "$cur")
  for dep in "${deps[@]}"; do
    if [[ "$dep" == "$start" ]]; then
      echo "$chain $dep"
      return 0
    fi
    if [[ " $chain " != *" $dep "* ]] && find_cycle "$start" "$dep" "$chain $dep"; then
      return 0
    fi
  done
  return 1
}

# container.yml's depends_on must name existing services, at most one per name, without cycles
check_deps() {
  local svc="$1" spec dep cycle names=" "
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    if ! dep=$(dep_canon "$svc" "$spec"); then
      v_error "$svc" "container.yml: depends_on: $(dep_unknown "$svc" "$spec")"
    elif [[ "$names" == *" $(svc_name "$dep") "* ]]; then
      v_error "$svc" "container.yml: depends_on: depends on '$(svc_name "$dep")' twice; only one runs at a time"
    else
      names+="$(svc_name "$dep") "
    fi
  done < <(service_deps "$svc")
  if cycle=$(find_cycle "$svc" "$svc" "$svc"); then
    v_error "$svc" "container.yml: depends_on: dependency cycle: $cycle"
  fi
  return 0
}

# Host ports shouldn't clash with other pcm services: the same port and protocol, on addresses
# that clash (pcm_addrs_clash)
check_ports() {
  local svc="$1" other bind addr port proto oaddr oport oproto label
  local -a mine=()
  local -A said=()
  while IFS= read -r bind; do
    [[ -n "$bind" ]] && mine+=("$bind")
  done < <(service_binds "$svc")
  [[ ${#mine[@]} -gt 0 ]] || return 0

  while IFS= read -r other; do
    [[ -n "$other" && "$(svc_name "$other")" != "$(svc_name "$svc")" ]] || continue
    if [[ -z "${_pcm_v_ports[$other]+x}" ]]; then
      load_env "$other" || true
      _pcm_v_ports[$other]=$(service_binds "$other")
    fi
    for bind in "${mine[@]}"; do
      read -r addr port proto <<<"$bind"
      while read -r oaddr oport oproto; do
        [[ -n "$oport" && "$oport" == "$port" && "$oproto" == "$proto" ]] || continue
        pcm_addrs_clash "$addr" "$oaddr" || continue
        label=$(pcm_port_label "$port" "$proto")
        [[ -z "${said[$other $label]+x}" ]] || break
        said[$other $label]=1
        v_warn "$svc" "host port $label is also published by $other"
        break
      done <<<"${_pcm_v_ports[$other]}"
    done
  done < <(effective_ids)
  return 0
}

# What listens on host port $1 (a number or lo-hi) for protocol $2 (tcp, the default, or udp;
# nothing for another), "<pid> <address> <name>" a line, the address as the system says it
# (*, 0.0.0.0, [::], 127.0.0.1, [::1], 127.0.0.53%lo); nothing when it is free. "- <address> ?" for
# a listener ss cannot name (another user's)
port_holders() {
  local port="$1" proto="${2:-tcp}"
  case "$proto" in tcp|udp) ;; *) return 0 ;; esac
  if command -v lsof >/dev/null 2>&1; then
    pcm_holders_lsof "$port" "$proto"
  elif command -v ss >/dev/null 2>&1; then
    pcm_holders_ss "$port" "$proto"
  fi
}

# port_holders from lsof (macOS; Linux without ss). -iUDP also matches a socket whose remote port
# it is (a client's), so only a local port in the range counts
pcm_holders_lsof() {
  local port="$1" proto="$2"
  local -a sel=(-iTCP:"$port" -sTCP:LISTEN)
  [[ "$proto" == tcp ]] || sel=(-iUDP:"$port")
  lsof -nP "${sel[@]}" -Fpcn 2>/dev/null |
    awk -v lo="${port%-*}" -v hi="${port#*-}" '
      /^p/ { pid = substr($0, 2) }
      /^c/ { cmd = substr($0, 2) }
      /^n/ {
        n = substr($0, 2); sub(/->.*/, "", n)
        p = n; sub(/.*:/, "", p); a = n; sub(/:[^:]*$/, "", a)
        if (p ~ /^[0-9]+$/ && p + 0 >= lo + 0 && p + 0 <= hi + 0) print pid, a, cmd
      }' | sort -u
}

# port_holders from ss (Linux): the local address is the field that ends in :<port>
pcm_holders_ss() {
  local port="$1" proto="$2" filter="sport = :$1" kind=t
  [[ "$port" != *-* ]] || filter="sport >= :${port%-*} and sport <= :${port#*-}"
  [[ "$proto" == tcp ]] || kind=u
  ss -Hl${kind}np "$filter" 2>/dev/null |
    awk '{
      a = ""
      for (i = 1; i <= NF; i++) if ($i ~ /:[0-9]+$/) { a = $i; sub(/:[0-9]+$/, "", a); break }
      name = "?"; pid = "-"
      if (match($0, /users:\(\("[^"]*",pid=[0-9]+/)) {
        u = substr($0, RSTART + 9, RLENGTH - 9)
        name = u; sub(/".*/, "", name); pid = u; sub(/.*pid=/, "", pid)
      }
      if (a != "") print pid, a, name
    }' | sort -u
}

# up: every host port the services publish is free on its address (pcm_addrs_clash: a wildcard
# on either side, or the same address), for its protocol. Something holding one on one address
# family while podman takes the other gives no error, and half the clients reach the wrong
# program. A service already running holds its own ports, and podman's forwarders are podman's to
# report.
check_ports_free() {
  local svc addr port proto pid where name label rc=0
  local -A said=()
  for svc in "$@"; do
    [[ -z "$(project_containers "$svc")" ]] || continue
    load_env "$svc" || true
    while read -r addr port proto; do
      [[ -n "$port" ]] || continue
      while read -r pid where name; do
        case "$name" in
          ""|gvproxy|rootlessport*|pasta*|slirp4netns|conmon|podman|krunkit|vfkit) continue ;;
        esac
        pcm_addrs_clash "$addr" "$where" || continue
        label=$(pcm_port_label "$port" "$proto")
        [[ -z "${said[$svc $label $pid $name]+x}" ]] || continue
        said[$svc $label $pid $name]=1
        anfs_warn "not starting $(svc_name "$svc"): host port $label is in use by $name (pid $pid)"
        rc=1
      done < <(port_holders "$port" "$proto")
    done < <(service_binds "$svc" | sort -u)
  done
  return $rc
}

# pcm runs every service as compose project <name>, so a different top-level name: is ignored
check_project_name() {
  local svc="$1" declared
  ! is_project "$svc" || return 0
  declared=$(yq eval '.name // ""' "$(compose_file "$svc")")
  if [[ -n "$declared" && "$declared" != "$(svc_name "$svc")" ]]; then
    v_warn "$svc" "top-level name: '$declared' is ignored; pcm runs it as project '$(svc_name "$svc")'"
  fi
  return 0
}

# Compose keys that give a container more than the default isolation. Each must be declared under
# container.yml's privileges with the reason it is needed, so nothing elevated runs without someone having
# said why. pid, network_mode and ipc only count when they share the host's namespace.
PCM_PRIVILEGE_KEYS="privileged devices cap_add security_opt pid network_mode ipc userns_mode"

# The elevated keys service $1's compose services use, one "key|compose-service" per line.
# yq only reads the fields; the decisions are bash's (yq prints a literal even after an empty
# select, so `select(cond) | "key|" + $k` would report every key).
service_privileges() {
  local k priv dev cap sec pid net ipc userns file
  while IFS= read -r file; do
    while IFS='|' read -r k priv dev cap sec pid net ipc userns; do
      [[ -n "$k" ]] || continue
      [[ "$priv" == true ]] && echo "privileged|$k"
      [[ "$dev" != 0 ]] && echo "devices|$k"
      [[ "$cap" != 0 ]] && echo "cap_add|$k"
      [[ "$sec" != 0 ]] && echo "security_opt|$k"
      [[ "$pid" == host ]] && echo "pid|$k"
      [[ "$net" == host ]] && echo "network_mode|$k"
      [[ "$ipc" == host ]] && echo "ipc|$k"
      [[ -n "$userns" ]] && echo "userns_mode|$k"
    done < <(yq eval '.services // {} | to_entries | .[] | [.key,
        ((.value.privileged // false) | tostring),
        ((.value.devices // []) | length | tostring),
        ((.value.cap_add // []) | length | tostring),
        ((.value.security_opt // []) | length | tostring),
        (.value.pid // ""), (.value.network_mode // ""), (.value.ipc // ""), (.value.userns_mode // "")] | join("|")' "$file")
  done < <(compose_files "$1")
  return 0
}

# The privileges service $1 declares, one "key|reason" per line
declared_privileges() {
  manifest_yq "$1" '.privileges // {} | to_entries | .[] | .key + "|" + (.value | tostring)'
}

# Every elevated key must be declared with a reason; a declaration nothing uses is a warning
check_privileges() {
  local svc="$1" key csvc reason declared used=" "
  declared=$(declared_privileges "$svc")
  while IFS='|' read -r key reason; do
    [[ -n "$key" ]] || continue
    if [[ " $PCM_PRIVILEGE_KEYS " != *" $key "* ]]; then
      v_error "$svc" "container.yml: privileges: unknown privilege '$key' (known: $PCM_PRIVILEGE_KEYS)"
    elif [[ -z "$reason" || "$reason" == null ]]; then
      v_error "$svc" "container.yml: privileges.$key: give the reason it is needed"
    fi
  done <<< "$declared"
  while IFS='|' read -r key csvc; do
    [[ -n "$key" ]] || continue
    used+="$key "
    grep -q "^$key|" <<< "$declared" ||
      v_error "$svc" "services.$csvc uses $key; declare it with the reason under container.yml's privileges.$key"
  done < <(service_privileges "$svc")
  while IFS='|' read -r key reason; do
    [[ -n "$key" && " $PCM_PRIVILEGE_KEYS " == *" $key "* && "$used" != *" $key "* ]] &&
      v_warn "$svc" "container.yml: privileges.$key is declared but no service uses it"
  done <<< "$declared"
  return 0
}

# Mount sets pcm generates (container.yml's mounts), one "set|compose-service|target|readonly" per line;
# an empty compose-service means every service of the resource. readonly is true unless it says
# false (not `// true`: yq's // treats an explicit false as missing)
mount_sets() {
  manifest_yq "$1" '.mounts // [] | .[] | (.set // "") + "|" + (.service // "") + "|" + (.target // "") + "|" + ((.readonly == false) | not | tostring)'
}

PCM_MOUNT_SETS="anfs-sources"

check_mount_sets() {
  local svc="$1" set csvc target ro services
  services=" $(yq eval '.services // {} | keys | .[]' "$(compose_file "$svc")" | paste -sd ' ' -) "
  while IFS='|' read -r set csvc target ro; do
    [[ -n "$set$target" ]] || continue
    if [[ " $PCM_MOUNT_SETS " != *" $set "* ]]; then
      v_error "$svc" "container.yml: mounts: unknown set '$set' (known: $PCM_MOUNT_SETS)"
    elif [[ "$target" != /* ]]; then
      v_error "$svc" "container.yml: mounts ($set): target must be an absolute path in the container"
    elif [[ -n "$csvc" && "$services" != *" $csvc "* ]]; then
      v_error "$svc" "container.yml: mounts ($set): no service '$csvc' in compose.yml"
    fi
  done < <(mount_sets "$svc")
  return 0
}

# container.yml's services: a map of compose services (each one compose.yml has) to their own keys,
# optional (true or false) alone. An optional service is started when it can (up:
# _pcm_compose_up_split), so one that is not optional must not depend on it (compose
# depends_on): its up would start it, and fail with it
check_services() {
  local svc="$1" file csvc key val opt dep services
  file=$(compose_file "$svc")
  [[ -n "$(manifest_yq "$svc" '.services // ""')" ]] || return 0
  if [[ "$(manifest_yq "$svc" '.services | tag')" != '!!map' ]]; then
    v_error "$svc" "container.yml: services: is a map of compose services ({worker: {optional: true}})"
    return 0
  fi
  services=" $(yq eval '.services // {} | keys | .[]' "$file" 2>/dev/null | paste -sd ' ' -) "
  while IFS='|' read -r csvc key; do
    [[ -n "$csvc" ]] || continue
    [[ "$services" == *" $csvc "* ]] || v_error "$svc" "container.yml: services.$csvc: no service '$csvc' in $(basename "$file")"
    [[ "$key" == '!!map' ]] || v_error "$svc" "container.yml: services.$csvc is a map (optional: true)"
  done < <(manifest_yq "$svc" '.services | to_entries | .[] | .key + "|" + (.value | tag)' 2>/dev/null)
  while IFS='|' read -r csvc key val; do
    [[ -n "$csvc" ]] || continue
    if [[ " $PCM_MANIFEST_SERVICE_KEYS " != *" $key "* ]]; then
      v_error "$svc" "container.yml: services.$csvc.$key: unknown (known: $PCM_MANIFEST_SERVICE_KEYS)"
    elif [[ "$val" != true && "$val" != false ]]; then
      v_error "$svc" "container.yml: services.$csvc.optional is '$val': true or false"
    fi
  done < <(manifest_yq "$svc" '.services | to_entries | .[] | .key as $s | .value | select(tag == "!!map") | to_entries | .[] | $s + "|" + .key + "|" + (.value | tostring)' 2>/dev/null)
  opt=" $(manifest_yq "$svc" '.services | to_entries | .[] | select(.value.optional == true) | .key' 2>/dev/null | paste -sd ' ' -) "
  [[ -n "${opt// /}" ]] || return 0
  while IFS='|' read -r csvc dep; do
    [[ -n "$csvc" && -n "$dep" && "$opt" != *" $csvc "* && "$opt" == *" $dep "* ]] || continue
    v_error "$svc" "services.$csvc depends on $dep, which is optional: make $csvc optional too, or $dep not"
  done < <(yq -r '.services // {} | to_entries | .[] | .key as $s | .value.depends_on | select(tag == "!!seq") | .[] | $s + "|" + .' "$file" 2>/dev/null
           yq -r '.services // {} | to_entries | .[] | .key as $s | .value.depends_on | select(tag == "!!map") | keys | .[] | $s + "|" + .' "$file" 2>/dev/null)
  return 0
}

# --- what the commands run -----------------------------------------------------------------------

# A container's static rules (the definition alone: _pcm_static), a row each
_pcm_v_container() {
  local svc="$1" compose manifest _pcm_static=1
  compose=$(compose_file "$svc") manifest=$(manifest_file "$svc")
  # each file parses first: the rules below read them with yq, and say nothing of one that does not
  local n0=$VALIDATE_ERRORS
  _pcm_v compose.yml "$compose" "parses as a YAML map" check_parses "$svc"
  [[ ! -f "$manifest" ]] || _pcm_v container.yml "$manifest" "parses as a YAML map" check_parses "$svc"
  (( VALIDATE_ERRORS == n0 )) || return 0
  load_env "$svc"
  _pcm_v container.yml "$manifest" "a map of known keys, with a version" check_manifest "$svc"
  _pcm_v compose.plain "$compose" "plain Compose: pcm's keys are container.yml's" check_no_xpcm "$svc"
  _pcm_v depends "$manifest" "depends: names packages it may depend on" check_package_deps "$svc"
  _pcm_v plugins "$manifest" "its plugins are there" check_plugins "$svc"
  _pcm_v requires "$manifest" "requires: ranges of services it depends on" check_requires "$svc"
  _pcm_v lifecycle "$manifest" "lifecycle: its endoflife.date product, a hold's reason" check_lifecycle "$svc"
  _pcm_v bind "$manifest" "bind: declares what its hooks take and print, and they take it" check_bind_schema "$svc"
  _pcm_v bind.settings "$manifest" "its depends_on settings are what each dependency's bind: takes" check_bind_settings "$svc"
  _pcm_v support "$manifest" "in support and up to date, as pcm upgrade -n last found" check_support "$svc"
  _pcm_v name "$compose" "no top-level name: of another" check_project_name "$svc"
  _pcm_v env.schema "$(svc_dir "$svc")/.env.schema" "declares what compose.yml and container.yml use" check_env_schema "$svc"
  _pcm_v variables "$compose" "no variable in another's default" check_nested_vars "$svc"
  _pcm_v overrides "$manifest" "each a file beside compose.yml, services: alone" check_overrides "$svc"
  _pcm_v volumes "$compose" "bind mounts under its volumes, or read-only from its directory" check_volumes "$svc"
  _pcm_v privileges "$manifest" "each elevated key declared, with its reason" check_privileges "$svc"
  _pcm_v mount.sets "$manifest" "known sets, absolute targets" check_mount_sets "$svc"
  _pcm_v services "$manifest" "compose services it has; optional true or false, none another needs" check_services "$svc"
  _pcm_v depends_on "$manifest" "services it reaches, once each, no cycle" check_deps "$svc"
  _pcm_v hooks "$(svc_dir "$svc")" "no hook under an old name" check_old_hooks "$svc"
  _pcm_v ingress "$manifest" "a known role, a route the proxy can take, hosts its own" check_ingress "$svc"
  _pcm_v ports "$compose" "host ports no other publishes" check_ports "$svc"
}

# What this host has for a container (installed's, up's preflight), a row each
_pcm_v_host() {
  local svc="$1" compose
  compose=$(compose_file "$svc")
  _pcm_v env "$(svc_dir "$svc")/.env.schema" "its env passes .env.schema (varlock)" check_env "$svc"
  _pcm_v mounts "$compose" "its allowed mounts are there" check_allowed_mounts "$svc"
  _pcm_v image.volumes "$compose" "its images' VOLUMEs are mounted" check_image_volumes "$svc"
  _pcm_v edges "$compose" "its edges' providers have what they need" check_edges_host "$svc"
}

# The names a next: line gives for services: those that have a fail row, else all of them (a
# project's, @/<project>, as it is). Usage: _pcm_v_names <svc>...
_pcm_v_names() {
  local svc row out=""
  for svc in "$@"; do
    for row in "${_ANFS_V_ROWS[@]}"; do
      [[ "$row" == "fail$ANFS_US$(pcm_v_thing "$svc")$ANFS_US"* ]] || continue
      out+="${out:+ }$svc"
      break
    done
  done
  echo "${out:-$*}"
}

# up's, build's and run's (and the tests'): the static rules on services, in this process, the rows
# not ok on stderr; 1 on a fail (a warning does not stop them)
validate_services() {
  local svc
  _pcm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=() VALIDATE_ERRORS=0
  for svc in "$@"; do _pcm_v_container "$svc"; done
  _pcm_v_said validate
  [[ $VALIDATE_ERRORS -eq 0 ]]
}

# up's and run's preflight after validate_services: what this host has for them, the same way
validate_host_services() {
  local svc
  _pcm_v_lib
  _ANFS_V_ROWS=() _ANFS_V_N=() VALIDATE_ERRORS=0
  export_podman_socket "$@"
  for svc in "$@"; do _pcm_v_host "$svc"; done
  _pcm_v_said "installation validate"
  [[ $VALIDATE_ERRORS -eq 0 ]]
}

# Directories in $_PCM_CONTAINERS_DIR that are no resource (no compose.yml): local.env for a name
# no source defines, or nothing pcm reads at all. Warnings only
check_local_dirs() {
  local d name
  for d in "$_PCM_CONTAINERS_DIR"/*/; do
    [[ -d "$d" && ! -f "${d}compose.yml" ]] || continue
    name=$(basename "$d")
    if [[ -f "${d}local.env" ]]; then
      canon "$name" >/dev/null || v_warn "$name" "local.env for a container no source defines"
    else
      v_warn "$name" "$(tilde "${d%/}") has neither compose.yml nor local.env"
    fi
  done
  return 0
}

# A checkout's containers, by their directories (a path: /, ., ~), as an origin each directory
# beside them is, above every other, so a name and its dependencies resolve there first: their
# ids into REPLY_IDS, each one's directory in _pcm_v_dir. 1, saying so, for a path that is no
# container. Usage: pcm_v_dirs <dir>...
pcm_v_dirs() {
  local d abs kdir i=0 origin found
  REPLY_IDS=()
  for d in "$@"; do
    abs=$(cd "$d" 2>/dev/null && pwd -P) && [[ -f "$abs/compose.yml" ]] ||
      anfs_fail_next 1 "pcm validate" "$d is no container (a directory with a compose.yml)"
    kdir="${abs%/*}" origin=""
    for (( i = 0; i < ${#ANFS_SRC_NAMES[@]}; i++ )); do
      [[ "${ANFS_SRC_NAMES[$i]}" != .dir* || "${ANFS_SRC_KDIRS[$i]}" != "$kdir" ]] || { origin="${ANFS_SRC_NAMES[$i]}"; break; }
    done
    if [[ -z "$origin" ]]; then
      origin=".dir${#ANFS_SRC_NAMES[@]}"
      ANFS_SRC_NAMES=("$origin" "${ANFS_SRC_NAMES[@]}") ANFS_SRC_SOURCES=("$origin" "${ANFS_SRC_SOURCES[@]}")
      ANFS_SRC_MOUNTS=("" "${ANFS_SRC_MOUNTS[@]}") ANFS_SRC_DIRS=("" "${ANFS_SRC_DIRS[@]}")
      ANFS_SRC_KDIRS=("$kdir" "${ANFS_SRC_KDIRS[@]}") ANFS_SRC_RESOLVE=(auto "${ANFS_SRC_RESOLVE[@]}")
    fi
    found="$origin/${abs##*/}"
    _pcm_v_dir[$found]="$abs"
    REPLY_IDS+=("$found")
  done
}

# `pcm validate [svc|DIR...]` (the validate group's, the default): those named, or every
# one pcm resolves, and the local directories that are no resource; in a project, none named is
# the project
cli_validate_container() {
  local svc id
  local -a services=() dirs=()
  [[ $# -gt 0 || -z "$ANFS_PCM_PROJECT" ]] || set -- "$PCM_FILE_SOURCE/$ANFS_PCM_PROJECT"
  # the local directories that are no resource, a warning each (not at --staged, --at: a tree's)
  [[ -n "$_ANFS_VALIDATE_TREE" ]] || { _pcm_v_rule=local.dir; check_local_dirs; _pcm_v_rule=""; }
  if [[ $# -eq 0 ]]; then
    while IFS= read -r svc; do
      [[ -n "$svc" ]] && services+=("$svc")
    done < <(effective_ids)
  else
    for svc in "$@"; do
      case "$svc" in /*|.|./*|..|../*|"~"*) dirs+=("${svc/#\~/$HOME}") ;; esac
    done
    (( ${#dirs[@]} == 0 )) || pcm_v_dirs "${dirs[@]}"
    for svc in "$@"; do
      case "$svc" in
        /*|.|./*|..|../*|"~"*) id="${REPLY_IDS[0]}"; REPLY_IDS=("${REPLY_IDS[@]:1}") ;;
        *) id=$(svc_find "$svc") || return 1 ;;
      esac
      services+=("$id")
    done
  fi
  for svc in "${services[@]}"; do
    _pcm_v_container "$svc"
    # the bash floor's rules over its hooks and tests (core's validate.sh, anfs-s6ld2); a
    # project's directory is the person's code, never looked at
    is_project "$svc" || anfs_validate_bash "$(pcm_v_thing "$svc")" "${_pcm_v_dir[$svc]:-$(svc_dir "$svc")}"
  done
  return 0
}

# `pcm installation validate [svc...]`: what this host has for each one named, or for every one it has
# data for (its volume, svc_volumes: what up made): its env through varlock, its allowed mounts,
# its pulled images' VOLUMEs, its edges' providers
cli_validate_installed() {
  local svc
  local -a services=()
  if [[ $# -eq 0 ]]; then
    while IFS= read -r svc; do
      [[ -n "$svc" && -d "$(svc_volumes "$svc")" ]] && services+=("$svc")
    done < <(effective_ids)
  else
    for svc in "$@"; do services+=("$(svc_find "$svc")") || return 1; done
  fi
  export_podman_socket "${services[@]}"
  for svc in "${services[@]}"; do _pcm_v_host "$svc"; done
  return 0
}
