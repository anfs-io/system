#!/usr/bin/env bash
# pcm library: pcm upgrade (anfs-hsf3) and its -n (once pcm outdated, anfs-gptfs): a service's
# image tag against its registry, checked against what its dependents support, and the upgrade with its data migration.
# Sourced by ~/.local/bin/pcm; defines functions only.
#
#   pcm upgrade -n [container...]                   a row per image tag variable (read-only)
#   pcm upgrade [-n] [-y] [--to TAG] [--from DIR --from-tag TAG] <container>
#
# pcm owns the flow; a resource says how its data moves through executable hooks beside its
# compose.yml, as with bind and unbind (deps.sh):
#
#   upgrade <old-tag> <new-tag>        the data migration: run with the service stopped, its
#                                      volume backed up and the new tag pinned. A non-zero exit
#                                      rolls the upgrade back
#   upgrade_check <old-tag> <new-tag>  optional, read-only: a line per thing upgrade would do
#                                      (-n prints them); non-zero: it cannot run as things are
#
# Both run through hook_run (from the resource's directory, under varlock), with
# ANFS_PCM_DEPENDENT=pcm-upgrade and ANFS_PCM_UPGRADE_DATA (the volume dir), ANFS_PCM_UPGRADE_BACKUP (the run's
# backup dir; -n: empty), ANFS_PCM_UPGRADE_SOURCE (--from's dir; empty: the old data is in the volume),
# ANFS_PCM_UPGRADE_FROM_IMAGE and ANFS_PCM_UPGRADE_TO_IMAGE. Without a hook a minor or a patch is the new
# image and a restart, and a new major is refused.
#
# A dependent says which versions of a service it supports in its container.yml, `requires:
# {postgres: "17-18"}` (range_parse: "17-18", "15-", "-18", "7.2-", "18"; a bound compares at its
# own precision, so 17-18 takes 18.4). The flow refuses a target one of them excludes.
#
# Out of date is the registry's; out of support is the release line's, endoflife.date's (below:
# support).
#
# Tags: a compose image whose tag is one schema variable (`${POSTGRES_IMAGE}:${POSTGRES_TAG}`).
# A tag is its numeric prefix and the rest (18-alpine: 18 and -alpine); the registry's tags
# (podman search --list-tags) are compared with the same rest and as many numbers as the pin has,
# so 18-alpine looks at 19-alpine and 18.4-alpine at 18.7-alpine. The pin pcm upgrade writes is
# this host's, `<X>_TAG=` in ~/.config/anfs/tools/pcm/containers/<name>/local.env (an explicit command, so
# CONFIG: core's XDG rule); the source's own pin, the schema's default, is said when it is
# behind, for someone to bump for every host.

PCM_UPGRADE_DEPENDENT=pcm-upgrade

# --- versions and ranges ------------------------------------------------------------------------

# Split tag $1 into TAG_VER (its numeric prefix: 18, 18.4) and TAG_REST (-alpine); false when it
# has no numeric prefix (latest, a digest)
tag_parse() {
  [[ "$1" =~ ^([0-9]+(\.[0-9]+)*)(.*)$ ]] || return 1
  TAG_VER="${BASH_REMATCH[1]}" TAG_REST="${BASH_REMATCH[3]}"
}

# The number of parts of version $1 (18.4: 2)
ver_parts() {
  local -a p
  IFS=. read -ra p <<< "$1"
  echo "${#p[@]}"
}

# Version $1 cut or padded with zeros to $2 parts
ver_at() {
  local -a p
  local i out=""
  IFS=. read -ra p <<< "$1"
  for (( i = 0; i < $2; i++ )); do out+="${out:+.}${p[i]:-0}"; done
  echo "$out"
}

# Compare versions $1 and $2 part by part (missing parts are 0): prints -1, 0 or 1
ver_cmp() {
  local -a a b
  local i n x y
  IFS=. read -ra a <<< "$1"
  IFS=. read -ra b <<< "$2"
  n=${#a[@]}
  (( ${#b[@]} <= n )) || n=${#b[@]}
  for (( i = 0; i < n; i++ )); do
    x=$((10#${a[i]:-0})) y=$((10#${b[i]:-0}))
    (( x == y )) && continue
    (( x < y )) && { echo -1; return 0; }
    echo 1; return 0
  done
  echo 0
}

ver_major() { echo "${1%%.*}"; }

_ver_re='[0-9]+(\.[0-9]+)*'

# A range's bounds into RANGE_LO and RANGE_HI (empty: open); false when it does not parse or its
# low bound is above its high one. "18" alone is the major 18 (both bounds)
range_parse() {
  local r="$1"
  RANGE_LO="" RANGE_HI=""
  if [[ "$r" =~ ^($_ver_re)$ ]]; then
    RANGE_LO="$r" RANGE_HI="$r"
  elif [[ "$r" =~ ^($_ver_re)?-($_ver_re)?$ && "$r" != - ]]; then
    RANGE_LO="${r%%-*}" RANGE_HI="${r#*-}"
  else
    return 1
  fi
  [[ -z "$RANGE_LO" || -z "$RANGE_HI" ]] && return 0
  [[ "$(ver_cmp "$RANGE_LO" "$RANGE_HI")" != 1 ]]
}

# True when range $1 takes version $2; each bound compares at its own precision
range_allows() {
  range_parse "$1" || return 1
  local v="$2"
  if [[ -n "$RANGE_LO" && "$(ver_cmp "$(ver_at "$v" "$(ver_parts "$RANGE_LO")")" "$RANGE_LO")" == -1 ]]; then return 1; fi
  if [[ -n "$RANGE_HI" && "$(ver_cmp "$(ver_at "$v" "$(ver_parts "$RANGE_HI")")" "$RANGE_HI")" == 1 ]]; then return 1; fi
  return 0
}

# --- requires: (container.yml) ------------------------------------------------------------------

# Service $1's requires:, "name|range" lines as written
manifest_requires() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  yq eval '.requires // {} | select(tag == "!!map") | to_entries | .[] | .key + "|" + (.value | tostring)' "$file" 2>/dev/null || true
}

# validate: requires: is a map of services to ranges; a service not in x-pcm.depends_on is a
# warning (the range then constrains nothing it runs on)
check_requires() {
  local svc="$1" file name range dep deps
  file=$(manifest_file "$svc")
  [[ -f "$file" ]] || return 0
  [[ "$(yq eval '.requires | tag' "$file" 2>/dev/null)" != "!!null" ]] || return 0
  if [[ "$(yq eval '.requires | tag' "$file" 2>/dev/null)" != "!!map" ]]; then
    v_error "$svc" "container.yml: requires: is a map of services to version ranges ({postgres: \"17-18\"})"
    return 0
  fi
  deps=$'\n'"$(dep_ids "$svc")"$'\n'
  while IFS='|' read -r name range; do
    [[ -n "$name" ]] || continue
    range_parse "$range" ||
      v_error "$svc" "container.yml: requires: $name: '$range' is not a range (17-18, 15-, -18, 18)"
    if ! dep=$(dep_canon "$svc" "$name" 2>/dev/null); then
      v_error "$svc" "container.yml: requires: $name: no such service"
    elif [[ "$deps" != *$'\n'"$dep"$'\n'* ]]; then
      v_warn "$svc" "container.yml: requires: $name is not in x-pcm.depends_on"
    fi
  done < <(manifest_requires "$svc")
  return 0
}

# The range dependent $1 declares for service $2 (an id); empty when it states none
required_range() {
  local name range
  while IFS='|' read -r name range; do
    [[ -n "$name" ]] || continue
    [[ "$(dep_canon "$1" "$name" 2>/dev/null)" == "$2" ]] && { echo "$range"; return 0; }
  done < <(manifest_requires "$1")
  return 0
}

# The dependents of service $1 whose range excludes version $2: "<dependent>:<range>" lines
dependents_excluding() {
  local d r
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    r=$(required_range "$d" "$1")
    [[ -z "$r" ]] || range_allows "$r" "$2" || echo "$d:$r"
  done < <(service_dependents "$1")
  return 0
}

# --- tags and the registry ----------------------------------------------------------------------

# Service $1's image tag variables, "VAR|repository" lines, once each (the repository as its
# first image with that tag names it, expanded). Needs load_env "$1" in the calling shell
tag_vars() {
  local key image seen=" " var repo
  while IFS='|' read -r key image; do
    [[ "$image" =~ ^(.+):\$\{([A-Za-z_][A-Za-z0-9_]*)\}$ ]] || continue
    var="${BASH_REMATCH[2]}" repo="${BASH_REMATCH[1]}"
    [[ "$seen" != *" $var "* ]] || continue
    seen+="$var "
    echo "$var|$(expand_vars "$1" "$repo")"
  done < <(yq eval '.services // {} | to_entries | .[] | .key + "|" + (.value.image // "")' "$(compose_file "$1")" 2>/dev/null)
  return 0
}

# The default service $1's .env.schema gives variable $2: the source's own pin
schema_default() {
  local schema
  schema="$(svc_dir "$1")/.env.schema"
  [[ -f "$schema" ]] || return 0
  sed -n "s/^$2=//p" "$schema" | tail -n1 | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}

# The tags of repository $1, one per line, asked once per run; false when the registry cannot be
# asked
declare -gA PCM_REGISTRY_TAGS=()
registry_tags() {
  local out
  if [[ -z "${PCM_REGISTRY_TAGS[$1]+x}" ]]; then
    out=$(podman search --list-tags --limit 100000 --format '{{.Tag}}' "$1" 2>/dev/null) || out=$'\x01'
    PCM_REGISTRY_TAGS[$1]="$out"
  fi
  [[ "${PCM_REGISTRY_TAGS[$1]}" != $'\x01' ]] || return 1
  printf '%s\n' "${PCM_REGISTRY_TAGS[$1]}"
}

# The plan for service $1's tag variable $2 of repository $3, into UP_*: PINNED (what runs:
# local.env over the schema), SOURCE (the schema's), LATEST (the newest in the pinned major),
# NEXT (the newest major), TARGET (the newest every dependent allows), STATUS, DEPENDENTS and
# BLOCKED_BY (lists), SOURCE_BEHIND (true/false)
upgrade_plan() {
  local id="$1" var="$2" repo="$3" t ver rest parts major cand excl
  local -a cands=()
  UP_VAR="$var" UP_REPO="$repo"
  UP_PINNED=$(env_value "$id" "$var")
  UP_SOURCE=$(schema_default "$id" "$var")
  UP_LATEST="" _UP_NEXT="" UP_TARGET="" UP_STATUS=unknown UP_BEHIND_OF="" UP_BLOCKED_BY=() UP_DEPENDENTS=() UP_SOURCE_BEHIND=false
  UP_PRODUCT="" UP_CYCLE="" _UP_EOL="" UP_SUPPORT=""
  while IFS= read -r t; do [[ -n "$t" ]] && UP_DEPENDENTS+=("$t"); done < <(service_dependents "$id")

  tag_parse "$UP_PINNED" || return 0
  ver="$TAG_VER" rest="$TAG_REST" parts=$(ver_parts "$TAG_VER") major=$(ver_major "$TAG_VER")
  UP_LATEST="$UP_PINNED"
  local tags
  tags=$(registry_tags "$repo") || return 0
  # the newer tags at the pin's precision and with its rest, oldest first
  while IFS= read -r t; do
    tag_parse "$t" || continue
    [[ "$TAG_REST" == "$rest" && "$(ver_parts "$TAG_VER")" == "$parts" ]] || continue
    [[ "$(ver_cmp "$TAG_VER" "$ver")" == 1 ]] || continue
    cands+=("$TAG_VER")
  done <<< "$tags"
  _upgrade_source_behind "$ver" "$rest"
  if (( ${#cands[@]} == 0 )); then UP_STATUS=current; return 0; fi
  mapfile -t cands < <(printf '%s\n' "${cands[@]}" | sort -t. -n -k1,1 -k2,2 -k3,3 -k4,4 -u)

  for cand in "${cands[@]}"; do
    if [[ "$(ver_major "$cand")" == "$major" ]]; then UP_LATEST="$cand$rest"; else _UP_NEXT="$cand$rest"; fi
    [[ -n "$(dependents_excluding "$id" "$cand")" ]] || UP_TARGET="$cand$rest"
  done
  # what stops the newest: the newest major's excluders, else the newest's
  local newest="${cands[${#cands[@]}-1]}"
  [[ -z "$_UP_NEXT" ]] || { tag_parse "$_UP_NEXT"; newest="$TAG_VER"; }
  while IFS= read -r excl; do [[ -n "$excl" ]] && UP_BLOCKED_BY+=("$excl"); done < <(dependents_excluding "$id" "$newest")
  if (( ${#UP_BLOCKED_BY[@]} > 0 )); then UP_STATUS=blocked
  elif [[ "$(ver_major "${UP_TARGET%"$rest"}")" != "$major" ]]; then UP_STATUS=major
  else UP_STATUS=minor
  fi
  _upgrade_source_behind "$ver" "$rest"
}

# UP_SOURCE_BEHIND: the source's pin (same rest and precision) is older than the pin or the target
# (UP_BEHIND_OF: the tag it is behind)
_upgrade_source_behind() {
  local ver="$1" rest="$2" newest="$1"
  UP_SOURCE_BEHIND=false UP_BEHIND_OF="$UP_PINNED"
  [[ -z "$UP_TARGET" ]] || { tag_parse "$UP_TARGET"; newest="$TAG_VER"; UP_BEHIND_OF="$UP_TARGET"; }
  tag_parse "$UP_SOURCE" || return 0
  [[ "$TAG_REST" == "$rest" ]] || return 0
  [[ "$(ver_cmp "$TAG_VER" "$newest")" != -1 ]] || UP_SOURCE_BEHIND=true
}

# --- support: the release line's end of life (endoflife.date; anfs-pzce) ------------------------
#
# A registry says a newer tag exists; it cannot say the line a pin is on is past its end of life.
# endoflife.date's API does, for many products: GET $ANFS_PCM_EOL_API/<product>.json, the product's
# cycles, [{cycle, eol, latest, ...}], eol a date or a boolean. A resource names its product in
# container.yml (manifest.sh):
#
#   lifecycle:
#     product: postgresql   endoflife.date's id. With several tag variables, a map of them
#                           ({GRAFANA_TAG: grafana}); absent, the resource's name, when it has one
#     hold: "<reason>"      the pin is deliberate: validate does not warn of it
#
# A pin's cycle is the longest one its version starts with (17 for 17.2-alpine, 2026.5 for
# 2026.5.3). pcm upgrade -n (the network) writes what it learned into STATE, pcm_outdated_file:
# each product's cycles and each service's rows, dated; pcm validate reads that, never fetching.
# The cycles hold the dates, so a line whose end of life passes after the check is still caught,
# and a pin changed since (pcm upgrade) is judged by them too.

: "${ANFS_PCM_EOL_API:=https://endoflife.date/api}"
: "${ANFS_PCM_OUTDATED_MAX_AGE:=14}"

pcm_outdated_file() { echo "$ANFS_PCM_STATE_HOME/outdated.json"; }

# The endoflife.date product of service $1's tag variable $2 ($3: how many it has); empty: none
lifecycle_product() {
  local file tag
  file=$(manifest_file "$1")
  if [[ -f "$file" ]]; then
    tag=$(yq eval '.lifecycle.product | tag' "$file" 2>/dev/null) || tag=""
    case "$tag" in
      '!!str') yq eval '.lifecycle.product' "$file"; return 0 ;;
      '!!map') yq eval ".lifecycle.product[\"$2\"] // \"\" | select(tag == \"!!str\")" "$file"; return 0 ;;
    esac
  fi
  [[ "${3:-1}" != 1 ]] || svc_name "$1"
}

# Why service $1's pin is held (lifecycle.hold); empty: it is not
lifecycle_hold() {
  local file
  file=$(manifest_file "$1")
  [[ -f "$file" ]] || return 0
  yq eval '.lifecycle.hold // "" | select(tag == "!!str")' "$file" 2>/dev/null || true
}

# validate: lifecycle: is a map of product (a string, or a map of the tag variables to strings)
# and hold (a string); a string product on a resource with several tag variables is ambiguous
check_lifecycle() {
  local svc="$1" file tag n k
  file=$(manifest_file "$svc")
  [[ -f "$file" ]] || return 0
  tag=$(yq eval '.lifecycle | tag' "$file" 2>/dev/null)
  [[ "$tag" != "!!null" ]] || return 0
  if [[ "$tag" != "!!map" ]]; then
    v_error "$svc" "container.yml: lifecycle: is a map ({product: <endoflife.date id>, hold: <reason>})"
    return 0
  fi
  for k in $(yq eval '.lifecycle | keys | .[]' "$file"); do
    [[ " product hold " == *" $k "* ]] || v_error "$svc" "container.yml: lifecycle.$k: unknown (product, hold)"
  done
  case "$(yq eval '.lifecycle.hold | tag' "$file")" in '!!null'|'!!str') ;; *) false ;; esac ||
    v_error "$svc" "container.yml: lifecycle.hold: the reason the pin is kept, a string"
  n=$(tag_vars "$svc" | wc -l | tr -d ' ')
  case "$(yq eval '.lifecycle.product | tag' "$file")" in
    '!!null') ;;
    '!!str')
      _eol_product_ok "$(yq eval '.lifecycle.product' "$file")" ||
        v_error "$svc" "container.yml: lifecycle.product: an endoflife.date id (postgresql, authentik)"
      (( n <= 1 )) || v_warn "$svc" "container.yml: lifecycle.product: $n image tag variables; name each ({VAR: product})" ;;
    '!!map')
      while IFS='|' read -r k tag; do
        [[ -n "$k" ]] || continue
        tag_vars "$svc" | grep -q "^$k|" || v_error "$svc" "container.yml: lifecycle.product.$k: no image tag variable $k"
        _eol_product_ok "$tag" || v_error "$svc" "container.yml: lifecycle.product.$k: an endoflife.date id"
      done < <(yq eval '.lifecycle.product | to_entries | .[] | .key + "|" + (.value | tostring)' "$file") ;;
    *) v_error "$svc" "container.yml: lifecycle.product: an endoflife.date id, or a map of tag variables to ids" ;;
  esac
  return 0
}

_eol_product_ok() { [[ "$1" =~ ^[a-z0-9][a-z0-9._-]*$ ]]; }

# Ask endoflife.date for product $1's cycles, once per run, into PCM_EOL_CYCLES ("cycle|eol|latest"
# lines; \x01: it could not be asked; \x02: it has no such product). Call from the main shell
declare -gA PCM_EOL_CYCLES=()
eol_fetch() {
  local out code
  [[ -z "${PCM_EOL_CYCLES[$1]+x}" ]] || return 0
  _eol_product_ok "$1" || { PCM_EOL_CYCLES[$1]=$'\x02'; return 0; }
  out=$(curl -sSL --max-time 15 -w '\n%{http_code}' "$ANFS_PCM_EOL_API/$1.json" 2>/dev/null) || out=$'\n000'
  code="${out##*$'\n'}" out="${out%$'\n'*}"
  case "$code" in
    200) out=$(jq -r '.[] | [(.cycle | tostring), (.eol | tostring), ((.latest // "") | tostring)] | join("|")' <<< "$out" 2>/dev/null) || out=$'\x01' ;;
    404) out=$'\x02' ;;
    *) out=$'\x01' ;;
  esac
  PCM_EOL_CYCLES[$1]="$out"
}

# The cycle of version $1 among cycles on stdin ("cycle|eol|latest"): the longest it starts with,
# into SUP_CYCLE and SUP_EOL (a date, true or false); false when none takes it
support_match() {
  local ver="$1" c e p best=0
  SUP_CYCLE="" SUP_EOL=""
  while IFS='|' read -r c e _; do
    [[ "$c" =~ ^[0-9]+(\.[0-9]+)*$ ]] || continue
    p=$(ver_parts "$c")
    (( p > best )) && [[ "$(ver_cmp "$(ver_at "$ver" "$p")" "$c")" == 0 ]] || continue
    best=$p SUP_CYCLE="$c" SUP_EOL="$e"
  done
  (( best > 0 ))
}

# What SUP_EOL means on day $1 (YYYY-MM-DD): supported, ended or unknown
support_word() {
  case "$SUP_EOL" in
    false) echo supported ;;
    true) echo ended ;;
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) if [[ "$SUP_EOL" > "$1" ]]; then echo supported; else echo ended; fi ;;
    *) echo unknown ;;
  esac
}

# The support of service $1's tag variable $2 ($3: how many it has), from endoflife.date, into
# UP_PRODUCT, UP_CYCLE, _UP_EOL and UP_SUPPORT (supported, ended, unknown; empty: no product);
# after upgrade_plan (UP_PINNED). Asks the network
support_plan() {
  local cycles
  UP_PRODUCT=$(lifecycle_product "$1" "$2" "${3:-1}") UP_CYCLE="" _UP_EOL="" UP_SUPPORT=""
  [[ -n "$UP_PRODUCT" ]] || return 0
  eol_fetch "$UP_PRODUCT"
  cycles="${PCM_EOL_CYCLES[$UP_PRODUCT]}"
  case "$cycles" in
    $'\x02') UP_PRODUCT="" ; return 0 ;;   # not a product endoflife.date knows: nothing to say
    $'\x01') UP_SUPPORT=unknown; return 0 ;;
  esac
  UP_SUPPORT=unknown
  tag_parse "$UP_PINNED" && support_match "$TAG_VER" <<< "$cycles" || return 0
  UP_CYCLE="$SUP_CYCLE" _UP_EOL="$SUP_EOL" UP_SUPPORT=$(support_word "$(date -u +%Y-%m-%d)")
}

# The plan as a row (cli_cmd "container upgrade"'s --table)
_upgrade_row() {
  anfs_row "$1" "$UP_STATUS" "${UP_SUPPORT:-}" "$UP_PINNED" "$UP_TARGET" "$_UP_NEXT" "$UP_SOURCE" "$UP_SOURCE_BEHIND" \
    "$UP_VAR" "$UP_REPO" "$UP_LATEST" "${UP_DEPENDENTS[*]-}" "${UP_BLOCKED_BY[*]-}" \
    "${UP_PRODUCT:-}" "${UP_CYCLE:-}" "${_UP_EOL:-}"
}

# The row as a JSON line for pcm_outdated_file
_outdated_json() {
  jq -cn --arg service "$1" --arg variable "$UP_VAR" --arg pinned "$UP_PINNED" --arg status "$UP_STATUS" \
    --arg latest "$UP_LATEST" --arg target "$UP_TARGET" --arg next "$_UP_NEXT" \
    --arg product "${UP_PRODUCT:-}" --arg cycle "${UP_CYCLE:-}" --arg eol "${_UP_EOL:-}" --arg support "${UP_SUPPORT:-}" \
    '{service: $service, variable: $variable, pinned: $pinned, status: $status, latest: $latest,
      target: $target, next: $next, product: $product, cycle: $cycle, eol: $eol, support: $support}'
}

# Write what pcm upgrade -n learned into pcm_outdated_file, over what it held for the same services
# and products: rows (JSON lines, _outdated_json) on stdin, the products asked as arguments
_outdated_save() {
  local file old now epoch rows prods="" p
  file=$(pcm_outdated_file)
  rows=$(cat)
  for p in "$@"; do
    case "${PCM_EOL_CYCLES[$p]-$'\x01'}" in $'\x01'|$'\x02') continue ;; esac
    prods+=$(printf '%s\n' "${PCM_EOL_CYCLES[$p]}" | jq -cRs --arg p "$p" \
      '{product: $p, cycles: (split("\n") | map(select(length > 0) | split("|") | {cycle: .[0], eol: .[1], latest: .[2]}))}')$'\n'
  done
  [[ -n "$rows$prods" ]] || return 0
  old='{}'
  [[ ! -s "$file" ]] || ! jq -e 'type == "object"' "$file" >/dev/null 2>&1 || old=$(cat "$file")
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ) epoch=$(date -u +%s)
  mkdir -p "$(dirname "$file")"
  jq -n --argjson old "$old" --arg now "$now" --argjson at "$epoch" \
    --slurpfile rows <(printf '%s\n' "$rows" | sed '/^$/d') --slurpfile prods <(printf '%s' "$prods") '
    $old
    | .services = ((.services // {}) + ($rows | group_by(.service)
        | map({key: .[0].service, value: {checked: $now, at: $at, rows: map(del(.service))}}) | from_entries))
    | .products = ((.products // {}) + ($prods
        | map({key: .product, value: {checked: $now, at: $at, cycles: .cycles}}) | from_entries))' \
    > "$file.$$" && mv "$file.$$" "$file"
}

# validate: service $1's pins against what pcm upgrade -n last learned (pcm_outdated_file; never
# fetched): out of support (its cycle's end of life passed, today), out of date (a newer tag, while
# the pin is the one checked), and a result older than ANFS_PCM_OUTDATED_MAX_AGE days. Warnings only; a
# held pin (lifecycle.hold) none. Not for a tree's container (--staged, --at): this host's STATE
# is not its
check_support() {
  local svc="$1" name file n var repo pinned product cycles row today st target next at days="" newer
  [[ -z "${_ANFS_VALIDATE_TREE:-}" ]] || return 0
  file=$(pcm_outdated_file)
  [[ -s "$file" ]] && jq -e 'type == "object"' "$file" >/dev/null 2>&1 || return 0
  [[ -z "$(lifecycle_hold "$svc")" ]] || return 0
  name=$(svc_name "$svc") today=$(date -u +%Y-%m-%d)
  n=$(tag_vars "$svc" | wc -l | tr -d ' ')
  while IFS='|' read -r var repo; do
    [[ -n "$var" ]] || continue
    pinned=$(env_value "$svc" "$var")
    tag_parse "$pinned" || continue
    product=$(lifecycle_product "$svc" "$var" "$n")
    if [[ -n "$product" ]]; then
      cycles=$(jq -r --arg p "$product" '.products[$p].cycles // [] | .[] | [.cycle, .eol, .latest] | join("|")' "$file")
      if [[ -n "$cycles" ]] && support_match "$TAG_VER" <<< "$cycles" && [[ "$(support_word "$today")" == ended ]]; then
        v_warn "$svc" "$name: $pinned is out of support$([[ "$SUP_EOL" == true ]] || echo " since $SUP_EOL") ($product $SUP_CYCLE)" "pcm upgrade $name"
      fi
      at=$(jq -r --arg p "$product" '.products[$p].at // empty' "$file")
      [[ ! "$at" =~ ^[0-9]+$ ]] || days=$(( ($(date -u +%s) - at) / 86400 ))
    fi
    row=$(jq -r --arg s "$svc" --arg v "$var" '.services[$s] as $e | $e.rows // [] | map(select(.variable == $v)) | .[0] // empty
      | [.pinned, .status, .target, .next, ($e.at | tostring)] | join("|")' "$file")
    [[ -n "$row" ]] || continue
    IFS='|' read -r _ st target next at <<< "$row"
    [[ ! "$at" =~ ^[0-9]+$ ]] || days=$(( ($(date -u +%s) - at) / 86400 ))
    if [[ "${row%%|*}" == "$pinned" ]]; then
      case "$st" in
        minor|major|blocked) newer="${target:-$next}"
          v_warn "$svc" "$name: $pinned is out of date ($newer)" "pcm upgrade -n $name" ;;
      esac
    fi
  done < <(tag_vars "$svc")
  [[ -z "$days" ]] || (( days <= ANFS_PCM_OUTDATED_MAX_AGE )) ||
    v_warn "$svc" "$name: what pcm upgrade -n learned is $days days old" "pcm upgrade -n $name"
  return 0
}

# What the plan's text says beside its row, a line each: out of support, a blocked major, the
# source's pin behind
_upgrade_notes() {
  local svc="$1" b
  [[ "${UP_SUPPORT:-}" != ended ]] ||
    echo "$(svc_name "$svc"): $UP_PINNED is out of support$([[ "$_UP_EOL" == true ]] || echo " since $_UP_EOL") ($UP_PRODUCT $UP_CYCLE)$([[ -n "$UP_TARGET" ]] && echo ": pcm upgrade $(svc_name "$svc")")"
  if (( ${#UP_BLOCKED_BY[@]} > 0 )); then
    for b in "${UP_BLOCKED_BY[@]}"; do
      echo "$(svc_name "$svc"): ${_UP_NEXT:-a newer tag} is blocked: ${b%:*} requires $(svc_name "$svc") ${b##*:}"
    done
  fi
  ! $UP_SOURCE_BEHIND ||
    echo "$(svc_name "$svc"): the source pins $UP_VAR=$UP_SOURCE ($(tilde "$(svc_dir "$svc")/.env.schema")); $UP_BEHIND_OF is $([[ "$UP_BEHIND_OF" == "$UP_PINNED" ]] && echo "pinned here" || echo out): bump it there for every host"
}

# --- pcm upgrade -n: the survey ------------------------------------------------------------------

# `pcm upgrade -n [container...]` with none or several: a row per image tag variable of each (none:
# every one), its support from endoflife.date, written to pcm_outdated_file for validate; --json
# {"services": [the rows]}, as one container's plan
_upgrade_survey() {
  local -a ids=() notes=() products=()
  local svc id var repo st up="" out="" saved="" line n
  if [[ $# -eq 0 ]]; then
    while IFS= read -r svc; do [[ -n "$svc" ]] && ids+=("$svc"); done < <(effective_ids)
  else
    for svc in "$@"; do ids+=("$(svc_find "$svc")"); done
  fi
  for id in "${ids[@]}"; do
    load_env "$id" || { anfs_warn "$id: its environment does not load (pcm installation validate $(svc_name "$id"))"; continue; }
    n=$(tag_vars "$id" | wc -l | tr -d ' ')
    while IFS='|' read -r var repo; do
      [[ -n "$var" ]] || continue
      upgrade_plan "$id" "$var" "$repo"
      support_plan "$id" "$var" "$n"
      [[ -z "$UP_PRODUCT" || " ${products[*]-} " == *" $UP_PRODUCT "* ]] || products+=("$UP_PRODUCT")
      out+="$(_upgrade_row "$id")"$'\n'
      saved+="$(_outdated_json "$id")"$'\n'
      while IFS= read -r line; do [[ -n "$line" ]] && notes+=("$line"); done < <(_upgrade_notes "$id")
      case "$UP_STATUS" in minor|major) [[ -n "$up" ]] || up="$id" ;; esac
    done < <(tag_vars "$id")
  done
  printf '%s' "$saved" | _outdated_save "${products[@]}" ||
    anfs_warn "could not write $(tilde "$(pcm_outdated_file)"): pcm validate keeps what it had"
  if anfs_json_on || [[ "${_ANFS_TABLE:-}" == json ]]; then
    printf '{"services":%s}\n' "$(printf '%s' "$out" | _ANFS_TABLE=json anfs_table "${CLI_TABLE_HEADS[upgrade]}" "${CLI_TABLE_KEYS[upgrade]}")"
    return 0
  fi
  printf '%s' "$out" | anfs_table "${CLI_TABLE_HEADS[upgrade]}" "${CLI_TABLE_KEYS[upgrade]}"
  for line in "${notes[@]}"; do anfs_note "$line"; done
  [[ -z "$up" ]] || anfs_next "pcm upgrade -n $(svc_name "$up")"
}

# --- pcm upgrade --------------------------------------------------------------------------------

# -n's row for container $1 (upgrade_plan's), with the upgrade_check lines $2: --json one object,
# {"services": [the row], "steps": [the lines]}, and 1 (said); else the table and its notes
_upgrade_dry_row() {
  local line js=""
  if anfs_json_on || [[ "${_ANFS_TABLE:-}" == json ]]; then
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      _anfs_jstr "$line"; js+="${js:+,}$REPLY"
    done <<< "$2"
    printf '{"services":%s,"steps":[%s]}\n' "$(_upgrade_row "$1" | _ANFS_TABLE=json anfs_table "${CLI_TABLE_HEADS[upgrade]}" "${CLI_TABLE_KEYS[upgrade]}")" "$js"
    return 1
  fi
  _upgrade_row "$1" | anfs_table "${CLI_TABLE_HEADS[upgrade]}" "${CLI_TABLE_KEYS[upgrade]}"
  while IFS= read -r line; do [[ -z "$line" ]] || anfs_note "$line"; done < <(_upgrade_notes "$1")
}

# Run hook $1 of service $2 for an upgrade from tag $3 to $4, with the PCM_UPGRADE_* env
_upgrade_hook() {
  local hook="$1" id="$2" from="$3" to="$4"
  (
    export ANFS_PCM_UPGRADE_DATA="$UP_DATA" ANFS_PCM_UPGRADE_BACKUP="${UP_BACKUP:-}" ANFS_PCM_UPGRADE_SOURCE="${_UP_FROM_DIR:-}"
    export ANFS_PCM_UPGRADE_FROM_IMAGE="$UP_REPO:$from" ANFS_PCM_UPGRADE_TO_IMAGE="$UP_REPO:$to"
    hook_run "$hook" "$id" "$PCM_UPGRADE_DEPENDENT" "$from" "$to"
  )
}

# Set variable $2 to $3 in service $1's local.env (a line replaced, else added); $3 empty with
# $4 "unset": the line removed, and the file when nothing is left
_upgrade_pin() {
  local file tmp
  file=$(pcm_local_env "$1")
  mkdir -p "$(dirname "$file")"
  tmp="$file.pcm-upgrade.$$"
  if [[ "${4:-}" == unset ]]; then
    [[ -f "$file" ]] || return 0
    grep -v "^$2=" "$file" > "$tmp" || true
    if [[ -s "$tmp" ]]; then mv "$tmp" "$file"; else rm -f "$tmp" "$file"; fi
    return 0
  fi
  if [[ -f "$file" ]] && grep -q "^$2=" "$file"; then
    awk -v k="$2" -v v="$3" 'index($0, k "=") == 1 { print k "=" v; next } { print }' "$file" > "$tmp"
  else
    { [[ ! -f "$file" ]] || cat "$file"; echo "$2=$3"; } > "$tmp"
  fi
  mv "$tmp" "$file"
}

# Move a data dir, keeping ownership (rootless podman's subuid-owned files: podman unshare)
_upgrade_mv() {
  if [[ "$OSTYPE" != darwin* ]]; then podman unshare mv "$1" "$2"; else mv "$1" "$2"; fi
}

# Stop service $1 when it runs
_upgrade_stop() {
  [[ -n "$(project_containers "$1" -a)" ]] || return 0
  compose_flags "$1" || return 1
  anfs_run "down $(svc_name "$1")" -- _pcm_compose_down "$1" "${FLAGS[@]}" down
}

# Start service $1 and wait until it is healthy
_upgrade_start() {
  compose_flags "$1" || return 1
  ensure_mount_dirs "$1"
  anfs_run "up $(svc_name "$1")" -- _pcm_compose_up "$1" "${FLAGS[@]}" up -d || return 1
  wait_healthy "$1"
}

# Put service $1 back as it was: stopped, the failed data kept in the backup, the backup's data
# copied back, the old pin, started
_upgrade_rollback() {
  local id="$1" name ok=true
  name=$(svc_name "$id")
  _upgrade_stop "$id" || ok=false
  if [[ -e "$UP_DATA" ]]; then _upgrade_mv "$UP_DATA" "$UP_BACKUP/failed-data" || ok=false; fi
  if [[ -d "$UP_BACKUP/data" ]]; then _copy_data "$UP_BACKUP/data" "$UP_DATA" || ok=false; fi
  if [[ -n "$UP_OLD_PIN" ]]; then _upgrade_pin "$id" "$UP_VAR" "$UP_OLD_PIN"
  else _upgrade_pin "$id" "$UP_VAR" "" unset
  fi
  if $ok; then anfs_item "$name" restored "$(tilde "$UP_BACKUP/data") (the failed data: $(tilde "$UP_BACKUP/failed-data"))"
  else anfs_item "$name" failed "restoring $(tilde "$UP_BACKUP/data") into $(tilde "$UP_DATA")"
  fi
  if _upgrade_start "$id"; then anfs_item "$name" started "$UP_FROM (healthy)"
  else anfs_item "$name" failed "starting $UP_FROM again"
  fi
}

cmd_upgrade() {
  local dry=${CLI_OPT[dry-run]:-false} id name var repo n=0 major=false
  local to="${CLI_OPT[to]:-}" from_dir="${CLI_OPT[from]:-}" from_tag="${CLI_OPT[from-tag]:-}"
  # -n with none or several: the survey; a run takes one
  if $dry && [[ $# -ne 1 && -z "$to$from_dir$from_tag" ]]; then _upgrade_survey "$@"; return; fi
  [[ $# -eq 1 ]] || cli_usage_err "pcm upgrade takes one container (pcm upgrade -n takes any: none is every one)"
  id=$(svc_find "${1:-}")
  name=$(svc_name "$id")
  ! is_project "$id" || anfs_fail_next 64 "pcm help projects" "$id is a project: its images are its own Compose file's"
  if [[ -n "$from_dir" || -n "$from_tag" ]]; then
    [[ -n "$from_dir" && -n "$from_tag" ]] || cli_usage_err "--from DIR and --from-tag TAG go together: the old data and the version that left it"
    [[ -d "$from_dir" ]] || cli_usage_err "--from: '$from_dir' is not a directory"
    tag_parse "$from_tag" || cli_usage_err "--from-tag: '$from_tag' is not a version tag (17-alpine)"
    from_dir=$(cd "$from_dir" && pwd -P)
  fi
  [[ -z "$to" ]] || tag_parse "$to" || cli_usage_err "--to: '$to' is not a version tag (19-alpine)"

  load_env "$id" || anfs_fail_next 1 "pcm installation validate $name" "$id: its environment does not load"
  while IFS='|' read -r var repo; do [[ -n "$var" ]] && n=$((n + 1)); done < <(tag_vars "$id")
  (( n > 0 )) || anfs_fail_next 1 "pcm show $name" "$id has no image whose tag is a variable (image: \${X_IMAGE}:\${X_TAG}): nothing pcm can upgrade"
  if (( n > 1 )) && $dry; then _upgrade_survey "$1"; return; fi
  (( n == 1 )) || anfs_fail_next 1 "pcm upgrade -n $name" "$id has $n image tag variables: pcm upgrade takes one (not yet several)"
  IFS='|' read -r var repo < <(tag_vars "$id")
  upgrade_plan "$id" "$var" "$repo"
  if $dry; then
    support_plan "$id" "$var" 1
    # what it learned, for validate, as the survey keeps it
    _outdated_json "$id" | _outdated_save ${UP_PRODUCT:+"$UP_PRODUCT"} ||
      anfs_warn "could not write $(tilde "$(pcm_outdated_file)"): pcm validate keeps what it had"
  fi

  UP_FROM="${from_tag:-$UP_PINNED}" _UP_FROM_DIR="$from_dir" UP_DATA=$(svc_volumes "$id") UP_BACKUP=""
  if [[ -z "$to" ]]; then
    if [[ -n "$from_dir" ]]; then to="$UP_PINNED"; else to="$UP_TARGET"; fi
  fi
  if [[ -z "$to" ]]; then
    # -n: nothing newer to go to is a plan too: its row (blocked, unknown or current) and notes
    if $dry; then _upgrade_dry_row "$id" ""; return 0; fi
    case "$UP_STATUS" in
      blocked)
        local b
        for b in "${UP_BLOCKED_BY[@]}"; do anfs_warn "$name: $_UP_NEXT is out, and ${b%:*} requires $name ${b##*:}"; done
        anfs_fail_next 1 "pcm upgrade -n $name" "nothing $name's dependents allow is newer than $UP_PINNED" ;;
      unknown) anfs_fail_next 1 "pcm upgrade -n $name" "$name's registry could not be asked for the tags of $repo (or $UP_PINNED is not a version tag); --to TAG names one" ;;
    esac
    anfs_info "Nothing to upgrade: $name is current at $UP_PINNED"
    return 0
  fi
  [[ "$to" != "$UP_FROM" ]] || { anfs_info "Nothing to upgrade: $name is at $to"; return 0; }
  tag_parse "$UP_FROM"; local from_ver="$TAG_VER" from_rest="$TAG_REST"
  tag_parse "$to"; local to_ver="$TAG_VER"
  [[ "$TAG_REST" == "$from_rest" ]] || anfs_warn "$name: $to is not a $from_rest tag like $UP_FROM"
  # A refusal: the run stops at once; -n prints its row first, then says it (and is 1)
  local refusal="" refusal_next=""
  _up_refuse() {
    $dry || anfs_fail_next 1 "$1" "$2"
    [[ -n "$refusal" ]] || { refusal="$2" refusal_next="$1"; }
  }
  [[ "$(ver_cmp "$to_ver" "$from_ver")" == 1 ]] ||
    _up_refuse "pcm upgrade -n $name" "$to is not newer than $UP_FROM: pcm upgrade does not go back (pcm reset, a snapshot)"
  local excl refused=false
  while IFS= read -r excl; do
    [[ -n "$excl" ]] || continue
    anfs_warn "$name: ${excl%:*} requires $name ${excl##*:}, which $to is not"
    refused=true
  done < <(dependents_excluding "$id" "$to_ver")
  ! $refused || _up_refuse "pcm upgrade -n $name" "not upgrading $name to $to: a dependent does not support it"
  [[ "$(ver_major "$to_ver")" == "$(ver_major "$from_ver")" ]] || major=true
  if $major && ! has_hook upgrade "$id"; then
    _up_refuse "pcm help dependencies" "$name $UP_FROM → $to is a new major, and $name has no upgrade hook to carry its data over"
  fi

  # What the hook would do; a check that fails stops the run here
  local steps="" crc=0 line
  if [[ -z "$refusal" ]] && has_hook upgrade_check "$id"; then
    steps=$(_upgrade_hook upgrade_check "$id" "$UP_FROM" "$to") || crc=$?
  fi

  if $dry; then
    UP_TARGET="$to"
    if ! _upgrade_dry_row "$id" "$steps"; then
      [[ -z "$refusal" ]] || return 1
      return 0
    fi
    [[ -z "$refusal" ]] || anfs_fail_next 1 "$refusal_next" "$refusal"
    anfs_info ""
    anfs_info "$name $UP_FROM → $to$($major && echo " (a new major)")${from_dir:+, from $(tilde "$from_dir")} (-n: nothing is changed):"
    if [[ -n "$steps" ]]; then printf '%s\n' "$steps" | sed 's/^/  /'
    elif has_hook upgrade "$id" && ! has_hook upgrade_check "$id"; then echo "  its upgrade hook (it has no upgrade_check to say what it does)"
    elif has_hook upgrade "$id"; then echo "  its upgrade hook"
    else echo "  the new image and a restart (no upgrade hook)"
    fi
    (( crc == 0 )) || { anfs_warn "$name: its upgrade_check says it cannot run as things are (exit $crc)"; return 1; }
    local args=""
    [[ -z "${CLI_OPT[to]:-}" ]] || args+=" --to $to"
    [[ -z "$from_dir" ]] || args+=" --from $(tilde "$from_dir") --from-tag $from_tag"
    anfs_next "pcm upgrade$args $name"
    return 0
  fi
  if (( crc != 0 )); then
    [[ -z "$steps" ]] || printf '%s\n' "$steps" >&2
    anfs_fail_next 1 "pcm upgrade -n $name" "$name's upgrade_check says the upgrade cannot run as things are (exit $crc)"
  fi

  # A dependent running would lose its database under it
  local d running_deps=""
  for d in "${UP_DEPENDENTS[@]}"; do
    [[ -z "$(project_containers "$d")" ]] || running_deps+=" $(svc_name "$d")"
  done
  [[ -z "$running_deps" ]] ||
    anfs_fail_next 1 "pcm down$running_deps" "not upgrading $name while its dependents run:$running_deps (stop them first)"

  local stamp
  stamp=$(date +%Y%m%dT%H%M%S)
  UP_BACKUP="$ANFS_PCM_DATA_HOME/upgrades/$name/$UP_FROM-$stamp"
  anfs_confirm "upgrading $name $UP_FROM → $to stops it, backs up $(tilde "$UP_DATA") to $(tilde "$UP_BACKUP") and $(has_hook upgrade "$id" && echo "runs its upgrade hook" || echo "restarts it on the new image")" \
    "Upgrade $name from $UP_FROM to $to?"

  UP_OLD_PIN=""
  [[ ! -f "$(pcm_local_env "$id")" ]] || UP_OLD_PIN=$(sed -n "s/^$var=//p" "$(pcm_local_env "$id")" | tail -n1)
  UP_WAS_RUNNING=false
  [[ -z "$(project_containers "$id")" ]] || UP_WAS_RUNNING=true

  anfs_info "Upgrading $name: $UP_FROM → $to$($major && echo " (a new major)")"
  anfs_item_width "$name"
  local _ANFS_RUN_DEFER=true rc=0
  anfs_run "pull $repo:$to" -- podman pull "$repo:$to" || rc=$?
  if (( rc != 0 )); then anfs_item "$name" failed "pulling $repo:$to"; anfs_next "pcm upgrade -v $name"; return 1; fi
  anfs_item "$name" pulled "$repo:$to"
  _upgrade_stop "$id" || { anfs_item "$name" failed "stopping it"; anfs_next "pcm upgrade -v $name"; return 1; }
  ! $UP_WAS_RUNNING || anfs_item "$name" stopped
  mkdir -p "$UP_BACKUP"
  if [[ -d "$UP_DATA" ]]; then
    _copy_data "$UP_DATA" "$UP_BACKUP/data" || {
      anfs_item "$name" failed "backing up $(tilde "$UP_DATA")"
      ! $UP_WAS_RUNNING || _upgrade_start "$id" || true
      anfs_next "pcm upgrade -v $name"; return 1
    }
  fi
  printf 'FROM=%s\nTO=%s\nVARIABLE=%s\nPREVIOUS_PIN=%s\nSOURCE=%s\n' "$UP_FROM" "$to" "$var" "$UP_OLD_PIN" "$from_dir" > "$UP_BACKUP/upgrade.env"
  anfs_item "$name" "backed up" "$(tilde "$UP_DATA") to $(tilde "$UP_BACKUP")"

  if [[ "$to" != "$UP_PINNED" ]]; then
    _upgrade_pin "$id" "$var" "$to"
    anfs_item "$name" pinned "$var=$to in $(tilde "$(pcm_local_env "$id")")"
  fi

  local failed=""
  if has_hook upgrade "$id"; then
    anfs_run "upgrade hook $name $UP_FROM $to" -- _upgrade_hook upgrade "$id" "$UP_FROM" "$to" || rc=$?
    if (( rc == 0 )); then anfs_item "$name" migrated "its upgrade hook, $UP_FROM → $to"
    else failed="its upgrade hook exited $rc"; anfs_item "$name" failed "$failed"
    fi
  fi
  if [[ -z "$failed" ]]; then
    if _upgrade_start "$id"; then
      anfs_item "$name" started "$to (healthy)"
    else
      failed="starting $to"; anfs_item "$name" failed "$failed"
    fi
  fi

  if [[ -n "$failed" ]]; then
    _upgrade_rollback "$id"
    anfs_summary "Upgrade of $name failed ($failed): back on $UP_FROM"
    anfs_next "pcm upgrade -v $name"
    return 1
  fi
  anfs_summary "Upgraded $name $UP_FROM → $to (the backup: $(tilde "$UP_BACKUP"))"
  if (( ${#UP_DEPENDENTS[@]} > 0 )); then
    local names=""
    for d in "${UP_DEPENDENTS[@]}"; do names+=" $(svc_name "$d")"; done
    anfs_next "pcm up$names"
  else
    anfs_next "pcm logs $name --tail 50"
  fi
}
