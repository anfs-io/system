#!/usr/bin/env bash
# shellcheck disable=SC2034 # FMT_PI is format.sh's (the ui links)
# dsm schema list|show|resolve|create|validate|add|remove (beret, 1z8u88k7lm; sage Q7, Q11; caddy
# Q24): the catalog's schemas (schema/catalog.sh) and a store's, its store.yml's schemas: written
# by command alone, each change one commit of that file. Sourced by the dsm command when a schema
# command runs.
[[ -z "${_DSM_SCHEMA_COMMANDS_SH:-}" ]] || return 0
_DSM_SCHEMA_COMMANDS_SH=1

# the keys a manifest has: the head (sage Q7), the behaviours, the store's declarations (beret Q1)
SCH_HEAD_KEYS="name version description depends"
SCH_BEHAVIOUR_KEYS="kinds default_kind states default_state categories lifecycles capabilities tags store ui"
# the capabilities the engine has (a schema naming another: a fail)
SCH_CAPABILITIES="workflow log sections rollup progress graph generated attached frozen index part raw"
# the JSON Schema a schema.json may hold: what lib/anfs/schema.sh reads and what the reflection
# does (schema/reflect.sh), its annotations and the composition; another key is kept, a warning
SCH_JSON_KEYS='$schema $id $ref $defs $comment title description type enum const pattern minLength maxLength minItems maxItems minimum maximum format properties required items additionalProperties patternProperties propertyNames oneOf anyOf allOf deprecated default examples'
_SCH_SEMVER='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'

# The store --store (or <store>) names: FMT_SRC its directory, REPLY its name; 1 (a usage's
# failure) when none
_sch_store_arg() {
  local name="$1" i
  _stores_load
  if [[ -n "$name" ]]; then
    _store_named "$name" || anfs_fail_next "$EX_NOSTORE" "dsm store list" "$name: no such store or space"
  else
    _project_here || anfs_fail_next "$EX_NOSTORE" "dsm store list" "no document store here: give --store"
  fi
  i="$REPLY"
  [[ -d "${P_SPATH[$i]}" ]] || anfs_fail_next "$EX_NOSTORE" "dsm store show ${P_NAME[$i]}" "${P_NAME[$i]}: its clone is not here"
  FMT_SRC=$(cd -P "${P_SPATH[$i]}" && pwd -P) FMT_PI="$i"
  REPLY="${P_NAME[$i]}"
}

# --- list ----------------------------------------------------------------------------------------

_sch_cmd_list() {
  local f d a m
  if [[ -n "${CLI_OPT[store]:-}" ]]; then
    _sch_store_arg "${CLI_OPT[store]}"
    _sch_load "$FMT_SRC" || anfs_fail 1 "${SCH_WHY:-the schemas could not be read}"
    for a in "${SCH_SET[@]}"; do
      _sch_manifest "${SCH_DIR[$a]}"; m="$REPLY"
      IFS=$'\t' read -r v k < <(jq -r '[(.version // "" | tostring), ((.kinds // []) | join(","))] | @tsv' <<< "$m")
      anfs_row "$a" "$v" "${k//,/ }" ok "$(_sch_how "$a")" "$(_sch_source_of "${SCH_DIR[$a]}")" "${SCH_DIR[$a]}" \
        "$(_sch_hash_short "${SCH_HASH[$a]:-}")" "$(jq -c --arg a "$a" '.[$a] // {} | if type == "object" then . else {} end' <<< "$SCH_ENTRIES")"
    done
    for a in "${SCH_MISSING[@]}"; do
      anfs_row "$a" - "" missing "${SCH_MISSING_WHY[$a]}" - "" "" "{}"
    done
    return 0
  fi
  _sch_files
  local -a dirs=()
  for f in "${SCH_FILES[@]}"; do dirs+=("${f%/*}"); done
  (( ${#dirs[@]} == 0 )) || _sch_read "${dirs[@]}"
  for d in "${dirs[@]}"; do
    _sch_address_of "$d"; a="$REPLY"
    IFS=$'\t' read -r v k < <(jq -r '[(.version // "" | tostring), ((.kinds // []) | join(","))] | @tsv' <<< "${_SCH_MAN[$d]}")
    anfs_row "$a" "$v" "${k//,/ }" "" "" "$(_sch_source_of "$d")" "$d" "$(_sch_dir_hash "$d")" "{}"
  done
}

# A schema's content hash as a list gives it (a client's key for the model it builds of it): the
# heads of its two files' hashes (SCH_HASH's: schema.yml's, then schema.json's), into stdout
_sch_hash_short() {
  local h="$1"
  [[ ${#h} -ge 80 ]] || { printf '%s' "$h"; return; }
  printf '%s%s' "${h:0:8}" "${h:40:8}"
}

# The same of a directory of the catalog, its two files hashed (one git)
_sch_dir_hash() {
  local h
  h=$(git hash-object -- "$1/$SCH_MANIFEST" "$1/$SCH_CONTENT" 2>/dev/null | tr -d '\n') || h=""
  _sch_hash_short "$h"
}

# How a schema is in the store's set: core, listed (its store.yml's), or depends (another's)
_sch_how() {
  local a="$1" x
  for x in "${SCH_CORE[@]}"; do [[ "$x" != "$a" ]] || { echo core; return; }; done
  for x in "${SCH_LISTED[@]}"; do [[ "$x" != "$a" ]] || { echo listed; return; }; done
  if [[ "$SCH_LISTS" != true ]]; then echo unnamed; return; fi
  echo depends
}

# The source a directory of the catalog is in, its id (<org>/<label>)
_sch_source_of() {
  local i d="${1%/}"
  for i in "${!ANFS_SRC_KDIRS[@]}"; do
    [[ "${d%/*}" != "${ANFS_SRC_KDIRS[$i]%/}" ]] || { echo "${ANFS_SRC_SOURCES[$i]}"; return; }
  done
  echo -
}

# --- show ----------------------------------------------------------------------------------------

# dsm schema show <address> [--store s] [--kind k] [--json]: the schema and its fields merged down
# what it builds on; with --store, as the store applies it (its additions); the type it is of,
# kept to its kinds and those of the schemas built on it (anfs/document: every document kind)
_sch_cmd_show() {
  local addr="$1" kind="${CLI_OPT[kind]:-}" dir m type json a
  [[ -n "$addr" ]] || cli_usage_err "a schema's address: dsm schema list"
  _sch_find "$addr" || anfs_fail_next 1 "dsm schema list" "$SCH_WHY"
  dir="$REPLY"
  _sch_manifest "$dir"; m="$REPLY"
  if [[ -n "${CLI_OPT[store]:-}" ]]; then
    _sch_store_arg "${CLI_OPT[store]}"
    DSM_SCHEMA_STORE="$FMT_SRC"
    _sch_load "$FMT_SRC" || anfs_fail 1 "${SCH_WHY:-the schemas could not be read}"
    [[ -n "${SCH_DIR[$addr]:-}" ]] || anfs_fail_next 1 "dsm schema add $REPLY $addr" "$addr is not one of the store's schemas"
  else
    # its closure alone, as a store with no more than it has it
    _sch_resolve "$addr" || anfs_fail_next 1 "dsm schema validate $addr" "$SCH_WHY"
    local tmp
    _dsm_tmp schema; tmp="$REPLY"
    _sch_read "${SCH_ODIRS[@]}"
    for a in "${!SCH_ORDER[@]}"; do
      jq -c --arg a "${SCH_ORDER[$a]}" --arg d "${SCH_ODIRS[$a]}" --argjson m "${_SCH_MAN[${SCH_ODIRS[$a]}]:-null}" \
        '{address: $a, dir: $d, manifest: ($m // {}), schema: .}' "${SCH_ODIRS[$a]}/$SCH_CONTENT" 2>/dev/null ||
        anfs_fail_next 1 "dsm schema validate ${SCH_ORDER[$a]}" "${SCH_ORDER[$a]}: its $SCH_CONTENT is not JSON"
    done > "$tmp"
    SCH_COMPOSED=$(jq -s -c -f "$_SCH_COMPOSE" "$tmp") || anfs_fail 1 "$addr: its schemas could not be composed"
    rm -f -- "$tmp"
    SCH_ENTRIES='{}' _SCH_LOADED_FOR="$dir"$'\x1f' SCH_SET=("${SCH_ORDER[@]}") SCH_MISSING=()
    DSM_SCHEMA_STORE="$dir"
  fi
  type=$(jq -r --arg a "$addr" '.type_of[$a] // ""' <<< "$SCH_COMPOSED")
  if [[ -n "$type" ]]; then
    dsm_schema_load "$type" "$DSM_SCHEMA_STORE" || anfs_fail 1 "${DSM_SCHEMA_WHY:-$addr: its type could not be read}"
    json="${DS_JSON[$type]}"
  else
    # the record: no type of its own, its fields alone
    json=$(jq -c '{name: "record", kinds: [], schema: .}' "$dir/$SCH_CONTENT")
  fi
  # kept to its kinds and those of the schemas built on it (in the set), or the one --kind names
  json=$(jq -c --arg a "$addr" --arg k "$kind" --argjson c "$SCH_COMPOSED" --argjson m "$m" --arg src "$(_sch_source_of "$dir")" '
    def under($x): . as $s | ($c.by_dep // null) as $n | $s;
    ($c.type_of // {}) as $tof
    # the schemas built on it: each whose depends chain reaches it
    | . as $t
    | ($t.schemas // []) as $mem
    | (if ($m.depends // []) == [] or $tof[$a] == null then ($t.kinds // [])
       elif ($mem | index([$a])) == 0 then ($t.kinds // [])
       else ($m.kinds // []) end) as $mine
    | (if $k == "" then $mine elif ($t.kinds // [] | index([$k])) then [$k] else null end) as $ks
    | if $ks == null then error("no kind \($k) in \($a) (\($mine | join(", ")))") else . end
    | ($t.schema.properties // {}) as $p
    | [$p | to_entries[] | select((.value["x-anfs-kinds"] // null) == null or ([.value["x-anfs-kinds"][] | . as $x | $ks | index([$x])] | any)) | .key] as $fs
    | {address: $a, name: ($m.name // ""), version: ($m.version // "" | tostring), description: ($m.description // "" | gsub("\n"; " ") | sub("\\s+$"; "")),
       depends: ($m.depends // []), source: $src, type: ($t.name // ""), kind: (if $k == "" then null else $k end), kinds: $ks,
       default_kind: ($t.default_kind // ""), states: ($t.states // []), default_state: ($t.default_state // ""),
       categories: ($t.categories // []),
       lifecycles: (($t.lifecycles // {}) | with_entries(select(.key as $x | $ks | index([$x])))),
       capabilities: (($t.capabilities // {}) | with_entries(select(((.value.kinds // []) | map(. as $x | $ks | index([$x]) != null) | any)))),
       moves: ($t.moves // {}), validates: ($t.validates // {}), ui: ($m.ui // {}),
       tags: ($t.tags // []), store: ($m.store // {}), schemas: $mem,
       required: [($t.required // [])[] | select(. as $f | $fs | index([$f]))], fields: $fs,
       schema: (($t.schema // {}) | .properties = ($p | with_entries(select(.key as $f | $fs | index([$f])))))}' <<< "$json" 2>&1) ||
    anfs_fail_next 64 "dsm schema show $addr" "${json#jq: error (at <stdin>:0): }"
  # the detail view (detail.sh): its head, its lists, its objects as blocks (--json: the whole)
  local tk k v n
  while IFS=$'\t' read -r tk k v n; do
    case "$tk" in
      f) anfs_field "$k" "$v" ;;
      l) anfs_items "$k" ${v} ;;
      s) anfs_entry states "$k" "$v" category="$v" ;;
      g) anfs_entry tags "$k" "$n" on="$v" means="$n" ;;
      b) anfs_block "$k" "$v" --json ;;
    esac
  done < <(jq -r '(["address", "version", "description", "type", "source", "kind", "default_kind", "default_state"][] as $k
      | select(.[$k] != null and .[$k] != "") | "f\t\($k)\t\(.[$k] | tostring | gsub("[\t\n]"; " "))"),
    "l\tdepends\t\(.depends | join(" "))",
    "l\tkinds\t\(.kinds | join(" "))",
    (.states[] | "s\t\(.name)\t\(.category)"),
    "l\tcategories\t\(.categories | join(" "))",
    (select((.lifecycles // {}) != {}) | "b\tlifecycles\t\(.lifecycles | tojson)"),
    (.tags[] | "g\t\(.tag)\t\(.on | gsub("[\t\n]"; " "))\t\(.means | gsub("[\t\n]"; " "))"),
    (select((.capabilities // {}) != {}) | "b\tcapabilities\t\(.capabilities | tojson)"),
    (select((.moves // {}) != {}) | "b\tmoves\t\(.moves | tojson)"),
    (select((.validates // {}) != {}) | "b\tvalidates\t\(.validates | tojson)"),
    (select((.ui // {}) != {}) | "b\tui\t\(.ui | tojson)"),
    (select((.store // {}) != {}) | "b\tstore\t\(.store | tojson)"),
    "l\tschemas\t\(.schemas | join(" "))",
    "l\trequired\t\(.required | join(" "))",
    "l\tfields\t\(.fields | join(" "))",
    "b\tschema\t\(.schema | tojson)"' <<< "$json")
  anfs_detail
}

# --- resolve -------------------------------------------------------------------------------------

# dsm schema resolve <address>...: the closure, dependency order, through anfs_resolve (a cycle
# refused; one not found: where it is, if anywhere)
_sch_cmd_resolve() {
  local a i
  (( $# )) || cli_usage_err "a schema's address: dsm schema list"
  for a in "$@"; do _sch_find "$a" || anfs_fail_next 1 "anfs source ls" "$SCH_WHY"; done
  _sch_resolve "$@" || anfs_fail 1 "$SCH_WHY"
  for i in "${!SCH_ORDER[@]}"; do
    anfs_row "${SCH_ORDER[$i]}" "${SCH_ODIRS[$i]}" "$(_sch_source_of "${SCH_ODIRS[$i]}")"
  done
}

# --- new -----------------------------------------------------------------------------------------

# dsm schema create <name> --source <org>/<label> [--on <address>]: its two files in that source
# (default built on anfs/document), depends: and $ref agreeing; never a source of its own choice
_sch_cmd_new() {
  local name="$1" src="${CLI_OPT[source]:-}" on="${CLI_OPT[on]:-anfs/document}" path org d
  [[ "$name" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || cli_usage_err "$name: a schema's name is a-z, 0-9, ., _ and -, a letter or digit first"
  [[ -n "$src" ]] || cli_usage_err "--source <org>/<label>: the source to write it in (anfs source ls)"
  [[ "$src" == */* ]] || src="$src/$src"
  _sch_find "$on" || anfs_fail_next 1 "dsm schema list" "--on: $SCH_WHY"
  # the source's clone (core's sources library: the one anfs source ls lists), never a guess
  _sch_catalog
  local i
  path=""
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$src" ]] || continue
    gitsrc_dir_reply "$src"; path="$REPLY"
  done
  [[ -n "$path" && -d "$path" ]] || anfs_fail_next 1 "anfs source ls" "--source $src: no such source here"
  org="${src%%/*}"
  d="$path/$SCH_KIND/$name"
  [[ ! -e "$d" ]] || anfs_fail_next "$EX_EXISTS" "dsm schema show $org/$name" "$(anfs_display "$d") is there already"
  if [[ "${CLI_OPT[dry-run]:-false}" == true ]]; then
    anfs_item "$(anfs_display "$d/$SCH_MANIFEST")" "would write"
    anfs_item "$(anfs_display "$d/$SCH_CONTENT")" "would write"
    return 0
  fi
  mkdir -p -- "$d" || anfs_fail 1 "cannot make $(anfs_display "$d")"
  cat > "$d/$SCH_MANIFEST" <<EOF
# The schema $org/$name (schemas/README.md): its fields are $SCH_CONTENT's, built on $on
name: $name
version: 0.1.0
description: (to write) what a record of it is, one sentence.
depends: [$on]
kinds: [$name]
EOF
  jq -n --arg id "$org/$name" --arg on "$on" --arg t "$name" '{
    "$schema": "https://json-schema.org/draft/2020-12/schema", "$id": $id,
    title: (($t[0:1] | ascii_upcase) + $t[1:]), description: "(to write) what a record of it is.",
    type: "object", properties: {}, allOf: [{"$ref": $on}]}' > "$d/$SCH_CONTENT"
  anfs_item "$(anfs_display "$d")" written
  anfs_next "dsm schema validate $org/$name; then dsm schema add <store> $org/$name"
}

# --- validate ------------------------------------------------------------------------------------

# schema validate [<address>|<dir>...] (cli_validate_schema, the kind's): each schema's head,
# behaviours and fields (anfs_finding rows); none given: every schema of the catalog
_sch_validate() {
  local arg d f
  local -a dirs=()
  for arg in "$@"; do
    if [[ -d "${arg%/}" ]]; then
      dirs+=("$(cd -P "${arg%/}" && pwd -P)")
    else
      _sch_find "$arg" || { anfs_finding "$arg" schema fail "$SCH_WHY" fix="dsm schema list"; continue; }
      dirs+=("$REPLY")
    fi
  done
  if (( $# == 0 )); then
    _sch_files
    for f in "${SCH_FILES[@]}"; do dirs+=("${f%/*}"); done
  fi
  (( ${#dirs[@]} == 0 )) || _sch_read "${dirs[@]}"
  for d in "${dirs[@]}"; do _sch_validate_one "$d"; done
}

# One schema directory checked. One in another worktree of a source's clone (a job's, or the
# staged tree of one) is checked as that source's: its address the source's, what it depends on
# read beside it (the source's kind directory that worktree's for the check)
_sch_validate_one() {
  local saved=""
  _sch_address_of "$1"
  if [[ -n "$_SCH_AT_SRC" ]]; then
    saved="${ANFS_SRC_KDIRS[$_SCH_AT_SRC]}" ANFS_SRC_KDIRS[_SCH_AT_SRC]="$_SCH_AT_KDIR"
    _sch_validate_dir "$1" "$REPLY"
    ANFS_SRC_KDIRS[_SCH_AT_SRC]="$saved"
  else
    _sch_validate_dir "$1" "$REPLY"
  fi
}

_sch_validate_dir() {
  local d="$1" a="$2" m f j rc
  f="$d/$SCH_MANIFEST"
  if [[ ! -f "$f" ]]; then anfs_finding "$a" manifest fail "no $SCH_MANIFEST: a schema is schemas/<name>/$SCH_MANIFEST beside $SCH_CONTENT" file="$d"; return; fi
  _sch_manifest "$d"; m="$REPLY"
  if [[ "$(jq -r 'type' <<< "$m" 2>/dev/null)" != object ]]; then
    anfs_finding "$a" manifest fail "its $SCH_MANIFEST is not a YAML map" file="$f"; return
  fi
  # the head (sage Q7): the name the directory's, a semver version, a description, depends a list
  # of addresses
  while IFS=$'\t' read -r rule st msg; do
    [[ -n "$rule" ]] || continue
    anfs_finding "$a" "$rule" "$st" "$msg" file="$f"
  done < <(jq -r --arg n "${d##*/}" --arg sv "$_SCH_SEMVER" --arg head "$SCH_HEAD_KEYS" --arg beh "$SCH_BEHAVIOUR_KEYS" --arg caps "$SCH_CAPABILITIES" '
    ($head | split(" ")) as $h | ($beh | split(" ")) as $b | ($caps | split(" ")) as $cp
    | (if .name != $n then "name\tfail\tname: \(.name // "none"): a schema'"'"'s name is its directory'"'"'s (\($n))" else empty end),
      (if ((.version // "") | tostring | test($sv)) | not then "version\tfail\tversion: \(.version // "none"): a semantic version (1.0.0)" else empty end),
      (if ((.description // "") | type) != "string" or (.description // "") == "" then "description\tfail\tno description: one sentence, what a record of it is" else empty end),
      (if (.depends // []) | type != "array" or (map(type == "string" and test("^[a-z0-9][a-z0-9._-]*/[a-z0-9][a-z0-9._-]*$")) | all | not)
         then "depends\tfail\tdepends: a list of schemas'"'"' addresses (<org>/<name>)" else empty end),
      (keys[] | select(. as $k | ($h + $b) | index([$k]) | not) | "manifest\twarn\t\(.): not a key of a schema'"'"'s manifest (\(($h + $b) | join(", ")))"),
      (if (.kinds // []) | type != "array" then "kinds\tfail\tkinds: a list of words" else empty end),
      ((.capabilities // {}) | keys[] | select(. as $c | $cp | index([$c]) | not) | "capabilities\tfail\t\(.): no capability of the engine'"'"'s (\($cp | join(", ")))")' <<< "$m" 2>/dev/null)
  # a capability's kinds: the schema's own
  while IFS=$'\t' read -r c k; do
    [[ -n "$c" ]] || continue
    anfs_finding "$a" capabilities fail "$c: $k is no kind of $a (its kinds:)" file="$f"
  done < <(jq -r '(.kinds // []) as $ks | (.capabilities // {}) | to_entries[] | .key as $c | (.value.kinds // [])[] | select(. as $k | $ks | index([$k]) | not) | "\($c)\t\(.)"' <<< "$m" 2>/dev/null)
  # its fields: plain JSON, read by core's schema library, its $id the address, what it builds on
  # named twice (allOf $ref and depends: they agree)
  j="$d/$SCH_CONTENT"
  if [[ ! -f "$j" ]]; then anfs_finding "$a" content fail "no $SCH_CONTENT: its fields, JSON Schema" file="$d"; return; fi
  if ! jq -e 'type == "object"' "$j" >/dev/null 2>&1; then anfs_finding "$a" content fail "$SCH_CONTENT is not a JSON object" file="$j"; return; fi
  _sch_schema_readable "$j" || anfs_finding "$a" content fail "$SCH_CONTENT: core's schema library cannot read it (a type at its root, its properties)" file="$j"
  while IFS=$'\t' read -r rule st msg; do
    [[ -n "$rule" ]] || continue
    anfs_finding "$a" "$rule" "$st" "$msg" file="$j"
  done < <(jq -r --arg a "$a" --argjson dep "$(jq -c '.depends // []' <<< "$m")" --arg keys "$SCH_JSON_KEYS" '
    ($keys | split(" ")) as $ok
    | (if ."$id" != $a then "id\tfail\t$id: \(."$id" // "none"): a schema'"'"'s $id is its address (\($a))" else empty end),
      ([(.allOf // [])[] | ."$ref" // empty] | sort) as $refs
      | (if $refs != ($dep | sort) then "depends\tfail\tallOf $ref (\($refs | join(", ") | if . == "" then "none" else . end)) and schema.yml'"'"'s depends: (\($dep | join(", ") | if . == "" then "none" else . end)) name the same schemas" else empty end)
' "$j" 2>/dev/null)
  # keys outside the subset the readers read (beret Open 1): a warning each, once
  local k
  while IFS= read -r k; do
    [[ -n "$k" ]] || continue
    anfs_finding "$a" subset warn "$k: a JSON Schema key dsm's readers do not read (kept, not checked)" file="$j"
  done < <(jq -r --arg keys "$SCH_JSON_KEYS" '
    ($keys | split(" ")) as $ok
    | def kw: if type == "object" then
          (keys[] | select(startswith("x-") | not) | select(. as $k | $ok | index([$k]) | not)),
          (to_entries[] | if (.key == "properties" or .key == "$defs" or .key == "patternProperties") and (.value | type) == "object" then .value[] | kw
             elif (.key == "items" or .key == "additionalProperties" or .key == "propertyNames") then .value | kw
             elif (.key == "oneOf" or .key == "anyOf" or .key == "allOf") and (.value | type) == "array" then .value[] | kw
             else empty end)
        else empty end;
      [kw] | unique[]' "$j" 2>/dev/null)
  # a field a kind of it has: its kinds (x-anfs-kinds) its own, or the types' below it
  while IFS= read -r k; do
    [[ -n "$k" ]] || continue
    anfs_finding "$a" kinds warn "$k" file="$j"
  done < <(jq -r --argjson m "$m" '(.properties // {}) | to_entries[] | .key as $f | (.value["x-anfs-kinds"] // [])[] as $k
      | select((($m.kinds // []) | length) > 0 and (($m.kinds // []) | index([$k]) | not))
      | "\($f): x-anfs-kinds names \($k), no kind of this schema (\($m.kinds | join(", ")))"' "$j" 2>/dev/null)
  # its closure: every schema it depends on found, no cycle, no kind twice (compose.jq)
  if _sch_resolve "$a" 2>/dev/null; then
    _sch_validate_ui "$a" "$m" "$f"
  else
    anfs_finding "$a" resolve fail "$SCH_WHY" file="$f"
  fi
  _sch_validate_store_decl "$a" "$m" "$f"
  anfs_finding "$a" schema ok "$a ${SCH_HASH[$a]:-}" file="$d"
}

# The ui's display hints (beret Q11: schema.yml's ui:, data the generic pages read, no Ruby): a
# mapping of label (its list's name), icon (a rail icon's name or SVG path data), title (the field a
# row's link shows), columns and facets (fields), sort (a field, then asc or desc); each field one
# of the schema's, merged down what it builds on (SCH_ODIRS: _sch_resolve's closure)
SCH_UI_KEYS="label icon title columns facets sort"
_sch_validate_ui() {
  local a="$1" m="$2" f="$3" fields rule st msg d
  [[ "$(jq -r 'has("ui")' <<< "$m" 2>/dev/null)" == true ]] || return 0
  fields=$(for d in "${SCH_ODIRS[@]}"; do jq -c '(.properties // {}) | keys' "$d/$SCH_CONTENT" 2>/dev/null; done | jq -s -c 'add // [] | unique')
  while IFS=$'\t' read -r rule st msg; do
    [[ -n "$rule" ]] || continue
    anfs_finding "$a" "$rule" "$st" "$msg" file="$f"
  done < <(jq -r --argjson fs "$fields" --arg keys "$SCH_UI_KEYS" '
    ($keys | split(" ")) as $ok | .ui as $u
    | def field($k; $v): select(($fs | index([$v])) == null) | "ui\tfail\tui.\($k): \($v) is no field of the schema (\($fs | join(", ")))";
      if ($u | type) != "object" then "ui\tfail\tui: a mapping (\($ok | join(", ")))"
      else ($u | keys[] | select(. as $k | $ok | index([$k]) | not) | "ui\tfail\tui.\(.): not one of \($ok | join(", "))"),
        ((("label", "icon", "title")) as $k | select($u[$k] != null and ($u[$k] | type) != "string") | "ui\tfail\tui.\($k): a string"),
        (select($u.title != null and ($u.title | type) == "string") | field("title"; $u.title)),
        ((("columns", "facets")) as $k | select($u[$k] != null)
          | if ($u[$k] | type) != "array" or ([$u[$k][] | type == "string"] | all | not) then "ui\tfail\tui.\($k): a list of fields"
            else $u[$k][] | field($k; .) end),
        (select($u.sort != null) | ($u.sort | tostring | split(" ")) as $s
          | if ($u.sort | type) != "string" or ($s | length) > 2 or (($s | length) == 2 and ($s[1] | IN("asc", "desc") | not))
            then "ui\tfail\tui.sort: a field, then asc or desc (window_to_at desc)" else field("sort"; $s[0]) end)
      end' <<< "$m" 2>/dev/null)
}

# Whether core's schema library reads <file> (lib/anfs/schema.sh: its subset)
_sch_schema_readable() {
  declare -F anfs_schema_check >/dev/null || {
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/schema.sh"
  }
  local t
  _dsm_tmp sch; t="$REPLY"
  printf '{}\n' > "$t"
  anfs_schema_check "$1" "$t" . record >/dev/null 2>&1
  local rc=$?
  rm -f -- "$t"
  return "$rc"
}

# A schema's store declarations (beret Q1), held equal to the kinds register's until the record
# kinds' packages' declarations go (beret stage 3): place, id, alias, links and roles
_sch_validate_store_decl() {
  local a="$1" m="$2" f="$3" name key want have
  anfs_kinds_load
  while IFS=$'\t' read -r name key want; do
    [[ -n "$name" ]] || continue
    if [[ -z "${ANFS_KIND_CLASS[$name]:-}" ]]; then
      anfs_finding "$a" store warn "store: $name: no kind of the register's (anfs kind list): its package declares it until the fold" file="$f"
      continue
    fi
    case "$key" in
      place) have="${ANFS_KIND_PLACE[$name]:-}" ;;
      id) have="${ANFS_KIND_ID[$name]:-}" ;;
      links) have="${ANFS_KIND_LINKS[$name]:-}" ;;
      roles) have="${ANFS_KIND_ROLES[$name]:-}" ;;
      alias) have=$(printf '%s' "${ANFS_KIND_ALIAS[$name]:-}" | base64 -d 2>/dev/null | jq -c -S . 2>/dev/null) || have="" ;;
      *) continue ;;
    esac
    [[ "$have" == "$want" ]] ||
      anfs_finding "$a" store fail "store: $name.$key: $want, the register's ${ANFS_KIND_PACKAGE[$name]:-}'s $have" file="$f"
  done < <(jq -r '(.store // {}) | to_entries[] | .key as $n | .value
      | ("\($n)\tplace\t\(.place // "")"), ("\($n)\tid\t\(.id // "")"),
        ("\($n)\tlinks\t\((.links // []) | join(" "))"),
        ("\($n)\troles\t\((.roles // {}) | to_entries | map("\(.key):\(.value)") | join(" "))"),
        (if .alias then "\($n)\talias\t\(.alias | tojson)" else empty end)' <<< "$m" 2>/dev/null |
    while IFS=$'\t' read -r n k v; do
      if [[ "$k" == alias ]]; then v=$(jq -c -S . <<< "$v"); fi
      printf '%s\t%s\t%s\n' "$n" "$k" "$v"
    done)
}

# --- add, remove ---------------------------------------------------------------------------------

# dsm schema add <store> <address>...: each resolved (refused when missing, naming where it is),
# added to its store.yml's schemas: (sorted, its comments kept), that file alone committed; one
# there already, or the core: said, nothing done
_sch_cmd_add() {
  local store="$1" a x added=() core
  shift
  (( $# )) || cli_usage_err "<store> <address>...: the store, then each schema's address"
  _sch_store_arg "$store"; store="$REPLY"
  [[ -f "$FMT_SRC/store.yml" ]] || anfs_fail_next 1 "dsm migrate --to 4" "$store: no store.yml (a store before format 4)"
  _sch_store_list "$FMT_SRC"
  $SCH_LISTS || anfs_fail_next 1 "dsm migrate --to 5 $(anfs_display "$FMT_SRC")" "$store names no schemas: yet (format 4): its migration writes them from its records' kinds"
  [[ -z "$SCH_LIST_PROB" ]] || anfs_fail 1 "$SCH_LIST_PROB"
  for a in "$@"; do
    core=false
    for x in "${SCH_CORE[@]}"; do [[ "$x" != "$a" ]] || core=true; done
    if $core; then anfs_item "$a" "the core: always the store's"; continue; fi
    _sch_find "$a" || anfs_fail_next 1 "anfs source ls" "$SCH_WHY"
    _sch_resolve "$a" || anfs_fail 1 "$a: $SCH_WHY"
    if jq -e --arg a "$a" 'has($a)' <<< "$SCH_ENTRIES" >/dev/null; then anfs_item "$a" "the store's already"; continue; fi
    added+=("$a")
  done
  (( ${#added[@]} )) || return 0
  if [[ "${CLI_OPT[dry-run]:-false}" == true ]]; then
    for a in "${added[@]}"; do anfs_item "$a" "would add to $store's store.yml schemas:"; done
    return 0
  fi
  _sch_store_write "$FMT_SRC/store.yml" "${added[@]}" || anfs_fail 1 "$store: its store.yml could not be written"
  _sch_commit "$store: schemas ${added[*]} added" "${added[@]}"
  for a in "${added[@]}"; do anfs_item "$a" "added to $store"; done
}

# dsm schema remove <store> <address>: refused while records of its kinds (those leaving the set
# with it) remain, naming the first ten and the count; else out of store.yml, committed
_sch_cmd_remove() {
  local store="$1" a="$2" x k n ids
  [[ -n "$a" ]] || cli_usage_err "<store> <address>: the store, then the schema's address"
  _sch_store_arg "$store"; store="$REPLY"
  for x in "${SCH_CORE[@]}"; do [[ "$x" != "$a" ]] || anfs_fail 64 "$a: the core, always the store's: never removed"; done
  _sch_store_list "$FMT_SRC"
  $SCH_LISTS || anfs_fail_next 1 "dsm migrate --to 5 $(anfs_display "$FMT_SRC")" "$store names no schemas: yet (format 4)"
  jq -e --arg a "$a" 'has($a)' <<< "$SCH_ENTRIES" >/dev/null || { anfs_item "$a" "not one of $store's schemas"; return 0; }
  # the kinds that leave with it: the set's now, less the set's without it
  _sch_load "$FMT_SRC" || anfs_fail 1 "${SCH_WHY:-the schemas could not be read}"
  local -A now=()
  for k in "${!SCH_KINDOF[@]}"; do now[$k]=1; done
  local -a rest=()
  for x in "${SCH_LISTED[@]}"; do [[ "$x" == "$a" ]] || rest+=("$x"); done
  local -A still=()
  local d
  for x in "${SCH_CORE[@]}" "${rest[@]}"; do
    _sch_resolve "$x" 2>/dev/null || continue
    for d in "${SCH_ODIRS[@]}"; do
      _sch_manifest "$d"
      while IFS= read -r k; do [[ -z "$k" ]] || still[$k]=1; done < <(jq -r '(.kinds // [])[]' <<< "$REPLY")
    done
  done
  local -a gone=()
  for k in "${!now[@]}"; do [[ -n "${still[$k]:-}" ]] || gone+=("$k"); done
  if (( ${#gone[@]} )); then
    ids=$(_sch_records_of "${gone[@]}")
    if [[ -n "$ids" ]]; then
      n=$(wc -l <<< "$ids" | tr -d ' ')
      anfs_fail_next 1 "dsm list --where kind=${gone[0]}" "$a: $n record(s) of its kinds (${gone[*]}) remain: $(head -10 <<< "$ids" | paste -sd, - | sed 's/,/, /g')$( (( n > 10 )) && echo ", ...")"
    fi
  fi
  if [[ "${CLI_OPT[dry-run]:-false}" == true ]]; then anfs_item "$a" "would remove from $store's store.yml schemas:"; return 0; fi
  A="$a" yq -i 'del(.schemas[strenv(A)])' "$FMT_SRC/store.yml" || anfs_fail 1 "$store: its store.yml could not be written"
  _sch_commit "$store: schema $a removed" "$a"
  anfs_item "$a" "removed from $store"
}

# The ids of the store's records and documents of <kind>..., a line each: the index's (it keeps
# where a kind's records are, never this code)
_sch_records_of() {
  local k in=""
  for k in "$@"; do [[ "$k" =~ ^[a-z0-9_-]+$ ]] && in+="${in:+,}'$k'"; done
  [[ -n "$in" ]] || return 0
  _index_lib
  _idx_ready || anfs_fail 1 "the store's index could not be brought current: dsm index"
  _idx_sql "SELECT coalesce(id, path) FROM records WHERE kind IN ($in)
    UNION SELECT coalesce(doc_id, path) FROM docs WHERE type IN ($in) ORDER BY 1;"
}

# Commit the store's store.yml alone: <message> <schema>..., a Dsm-Item: per --item
_sch_commit() {
  local msg="$1" tr="" i
  if [[ -n "${CLI_OPT[item]:-}" ]]; then
    while IFS= read -r i; do [[ -z "$i" ]] || tr+="${tr:+$'\n'}Dsm-Item: $i"; done <<< "${CLI_OPT[item]}"
  fi
  _dsm_commit "$msg" "$tr" "$FMT_SRC/store.yml"
}
