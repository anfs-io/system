#!/usr/bin/env bats
# quire's data: the item's JSON Schema (item.schema.yml) and its standard type (item.yml), read from
# the package's files: the schema reads in core's anfs_schema_check; the type's values hold
# together; FORMAT.md 2.3, the encoding, names exactly the schema's fields; the associations hold
# Quire's keys only; every field dsm's package.yml indexes as an item's link is a declared association.
# Run: _ANFS_TEST_UNSET=<a harness's variable prefix> timeout 120 /opt/homebrew/bin/bats packages/quire/tests/data.bats </dev/null

load helper

bats_require_minimum_version 1.5.0

setup() { quire_setup; }

# Quire's keys of x-quire-association (QUIRE.md, seaside anfs-2ie2u; polymorphic: hearth Q4; kind
# and same_kind: a type's kinds, yardstick anfs-6blnc)
ASSOC_KEYS="class_name inverse_of name external polymorphic kind same_kind"

@test "the schema reads in core's anfs_schema_check: an item passes, a bad one is refused by field" {
  # shellcheck source=/dev/null
  source "$ANFS_LIB/schema.sh"
  printf '%s\n' 'type: item' 'id: anfs-7k3q' 'title: A thing' 'kind: task' 'state: draft' \
    'unit_id: dsm' 'blocked_by_ids: [anfs-a1b2]' 'priority: 2' 'tags: [area/x]' \
    'created_at: "2026-12-29T10:04:37+08:00"' > "$T/ok.yml"
  anfs_schema_check "$DATA/item.schema.yml" "$T/ok.yml" . item
  [ "${#ANFS_SCHEMA_F_PATH[@]}" -eq 0 ]
  printf '%s\n' 'type: item' 'id: anfs-7k3q' 'kind: task' 'state: draft' 'priority: high' 'tags: area/x' > "$T/bad.yml"
  anfs_schema_check "$DATA/item.schema.yml" "$T/bad.yml" . item
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" item.title "* && "${ANFS_SCHEMA_F_MSG[0]}" == "is required"* ]]
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" item.priority "* ]]
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" item.tags "* ]]
}

@test "the type: every state's category is one of the four; the defaults are among the kinds and states" {
  local t
  t=$(type_json item)
  [ "$(jq -c '.categories' <<< "$t")" = '["open","active","done","dropped"]' ]
  [ "$(jq -r '[.states[] | select(.category as $c | ["open","active","done","dropped"] | index($c) | not)] | length' <<< "$t")" = 0 ]
  [ "$(jq -r '.states | map(.name) | unique | length' <<< "$t")" = "$(jq -r '.states | length' <<< "$t")" ]
  [ "$(jq -r '.default_kind as $d | .kinds | index($d) != null' <<< "$t")" = true ]
  [ "$(jq -r '.default_state as $d | .states | map(.name) | index($d) != null' <<< "$t")" = true ]
  [ "$(jq -r '[.tags[] | select((.tag // "") == "" or (.on // "") == "" or (.means // "") == "")] | length' <<< "$t")" = 0 ]
}

@test "the schema: every property and every \$defs entry has a description; kind and state are no enum" {
  local s
  s=$(schema_json item)
  [ "$(jq -r '[.properties | to_entries[] | select((.value.description // "") == "") | .key] | join(" ")' <<< "$s")" = "" ]
  [ "$(jq -r '[."$defs" | to_entries[] | select((.value.description // "") == "") | .key] | join(" ")' <<< "$s")" = "" ]
  # a store's own kinds and states (egret) need no second schema: the type's lists, not enums
  [ "$(jq -r '.properties.kind.enum, .properties.state.enum' <<< "$s")" = $'null\nnull' ]
  [ "$(jq -c '.required' <<< "$s")" = '["type","id","title","kind","state"]' ]
  [ "$(jq -r '."$schema"' <<< "$s")" = https://json-schema.org/draft/2020-12/schema ]
}

@test "FORMAT.md 2.3's table, the encoding, names exactly the schema's fields" {
  local fmt="$PKG/../dsm/FORMAT.md" table schema
  [ -f "$fmt" ]
  # the first cell of each row of 2.3's table: its backticked names (the last row holds four)
  table=$(awk '/^### 2\.3 /{on=1; next} /^### /{on=0} on && /^\| `/' "$fmt" |
    awk -F'|' '{print $2}' | grep -o '`[a-z_]*`' | tr -d '`' | LC_ALL=C sort | tr '\n' ' ')
  schema=$(schema_json item | jq -r '.properties | keys[]' | LC_ALL=C sort | tr '\n' ' ')
  [ -n "$table" ]
  [ "$table" = "$schema" ]
}

@test "the associations: on unit_id, epic_id, parent_id, blocked_by_ids, external_blocked_by and refs, Quire's keys only" {
  local s bad
  s=$(schema_json item)
  [ "$(jq -r '[.properties | to_entries[] | select(.value["x-quire-association"]) | .key] | join(" ")' <<< "$s")" = \
    "unit_id epic_id parent_id blocked_by_ids external_blocked_by refs" ]
  # only Quire's keys
  bad=$(jq -r --arg k "$ASSOC_KEYS" '($k | split(" ")) as $ok | .properties | to_entries[]
    | select(.value["x-quire-association"]) | .key as $f | .value["x-quire-association"] | keys[]
    | select(. as $x | $ok | index($x) | not) | "\($f): \(.)"' <<< "$s")
  [ -z "$bad" ]
  # an inverse is never a field of its own
  bad=$(jq -r '(.properties | keys) as $fs | .properties | to_entries[]
    | select(.value["x-quire-association"].inverse_of) | .value["x-quire-association"].inverse_of
    | select(. as $i | $fs | index($i))' <<< "$s")
  [ -z "$bad" ]
  # one that names no class is polymorphic (its kind comes with the value)
  bad=$(jq -r '.properties | to_entries[] | select(.value["x-quire-association"])
    | select((.value["x-quire-association"].class_name // "") == "" and (.value["x-quire-association"].polymorphic // false) != true) | .key' <<< "$s")
  [ -z "$bad" ]
  # Rails' words, verbatim: seaside's Decided example; refs Q4's
  [ "$(jq -c '.properties.blocked_by_ids["x-quire-association"]' <<< "$s")" = '{"class_name":"item","name":"blocked_by","inverse_of":"blocks"}' ]
  [ "$(jq -c '.properties.unit_id["x-quire-association"]' <<< "$s")" = '{"class_name":"document","kind":"unit","inverse_of":"items"}' ]
  [ "$(jq -c '.properties.refs["x-quire-association"]' <<< "$s")" = '{"external":true,"polymorphic":true}' ]
}

@test "the epic: a kind of the item; epic_id names an epic, on the other kinds; parent_id one of the item's own kind" {
  local s t bad
  s=$(schema_json item)
  t=$(type_json item)
  [ "$(jq -c '.kinds' <<< "$t")" = '["plan","bug","idea","task","epic"]' ]
  [ "$(jq -c '.properties.epic_id["x-quire-association"]' <<< "$s")" = '{"class_name":"item","kind":"epic","inverse_of":"items"}' ]
  [ "$(jq -c '.properties.parent_id["x-quire-association"]' <<< "$s")" = \
    '{"class_name":"item","same_kind":true,"name":"parent","inverse_of":"children"}' ]
  # crag Q2: plan, bug, idea and task may have epic_id; an epic's own group is its parent_id
  [ "$(jq -c '.properties.epic_id["x-quire-kinds"]' <<< "$s")" = '["plan","bug","idea","task"]' ]
  [ "$(jq -r '.properties.parent_id["x-quire-kinds"]' <<< "$s")" = null ]
  # every x-quire-kinds names kinds of the type; an association's kind one of its class_name's
  bad=$(jq -r --argjson k "$(jq -c '.kinds' <<< "$t")" --argjson d "$(type_json document | jq -c .kinds)" '.properties | to_entries[]
    | ((.value["x-quire-kinds"] // [])[] | select(. as $x | $k | index($x) | not)),
      (.value["x-quire-association"] // {} | select(.kind) | . as $a | select((if $a.class_name == "document" then $d else $k end) | index([$a.kind]) | not) | $a.kind)' <<< "$s")
  [ -z "$bad" ]
  [ "$(jq -r '.required | index("unit_id")' <<< "$s")" = null ]
}

@test "external is on a field of external_refs only, and external_ref is FORMAT 2.11's map" {
  local s bad
  s=$(schema_json item)
  bad=$(jq -r '.properties | to_entries[] | select(.value["x-quire-association"].external == true)
    | select(.value.type != "array" or ([.value.items, (.value.items.anyOf // [])[]] | map(."$ref"?) | index("#/$defs/external_ref") | not))
    | .key' <<< "$s")
  [ -z "$bad" ]
  # and every array of external_refs only is declared external
  bad=$(jq -r '.properties | to_entries[] | select(.value.items."$ref"? == "#/$defs/external_ref")
    | select(.value["x-quire-association"].external != true) | .key' <<< "$s")
  [ -z "$bad" ]
  [ "$(jq -c '."$defs".external_ref | [.required, (.properties | keys), .additionalProperties]' <<< "$s")" = \
    '[["store_id","record_id"],["record_id","store_id"],false]' ]
}

@test "dsm's package.yml indexes an item's links (links:) as exactly the schema's non-external associations" {
  local wim="$PKG/../dsm/package.yml" s links want
  [ -f "$wim" ]
  s=$(schema_json item)
  links=$(yq -r '.meta.kinds[] | select(.noun == "item") | (.links // [])[]' "$wim" | LC_ALL=C sort | tr '\n' ' ')
  want=$(jq -r '.properties | to_entries[] | select(.value["x-quire-association"] != null and (.value["x-quire-association"].external // false) == false) | .key' <<< "$s" | LC_ALL=C sort | tr '\n' ' ')
  [ -n "$want" ]
  [ "$links" = "$want" ] || { echo "dsm's item links: $links; the schema's non-external associations: $want" >&2; return 1; }
}

@test "QUIRE.md's table of the item names exactly the schema's fields" {
  local table schema
  table=$(awk '/^## The item/{on=1; next} /^## /{on=0} on && /^\| `/' "$PKG/QUIRE.md" |
    awk -F'|' '{print $2}' | grep -o '`[a-z_]*`' | tr -d '`' | LC_ALL=C sort | tr '\n' ' ')
  schema=$(schema_json item | jq -r '.properties | keys[]' | LC_ALL=C sort | tr '\n' ' ')
  [ "$table" = "$schema" ]
}

# --- the files; the report, the document's kind report (scholar, anfs-9w5zq; treasure, anfs-ax51s) ---

@test "the files: a pair a type, <type>.schema.yml and <type>.yml, each read as YAML" {
  local f t
  for t in document item; do
    for f in "$DATA/$t.schema.yml" "$DATA/$t.yml"; do
      yq -e 'type == "!!map"' "$f" >/dev/null || { echo "$f: not a YAML map" >&2; return 1; }
    done
  done
  [ "$(find "$DATA" -type f | sed 's|.*/||' | LC_ALL=C sort | tr '\n' ' ')" = \
    "document.schema.yml document.yml item.schema.yml item.yml " ]
}

@test "a report in anfs_schema_check: one dsm fact list drafts (type: document, kind: report) has no error, a bad one is refused" {
  # shellcheck source=/dev/null
  source "$ANFS_LIB/schema.sh"
  # core's checker reads a subset (lib/anfs/schema.sh): a map of values (the commits) and a list's
  # $ref'd objects (the findings) are warnings there, and a null (docs_accuracy) is left out: errors only
  printf '%s\n' 'type: document' 'kind: report' 'id: anfs-r2k8' 'title: Release notes' 'report_definition: anfs/release-notes' \
    'entry: release-notes' 'space_id: anfs/technical' 'store_id: vl3fvukzbv' 'item_ids: [anfs-7k3q]' \
    'window_from_at: "2026-12-23T21:27:00+08:00"' 'window_to_at: "2026-12-29T15:45:00+08:00"' \
    'window_to_commits: {kernel: ae3e29a909e8}' 'claims_count: 87' 'blocking_count: 0' 'coverage: 0.99' \
    'findings: [{check: untrailered, severity: minor, subject: kernel}]' > "$T/ok.yml"
  anfs_schema_check "$DATA/document.schema.yml" "$T/ok.yml" . report
  local i
  for i in "${!ANFS_SCHEMA_F_LEVEL[@]}"; do
    [[ "${ANFS_SCHEMA_F_LEVEL[$i]}" != error ]] || { echo "${ANFS_SCHEMA_F_PATH[$i]}: ${ANFS_SCHEMA_F_MSG[$i]}" >&2; return 1; }
  done
  printf '%s\n' 'type: report' 'id: anfs-r2k8' 'claims_count: many' 'item_ids: anfs-7k3q' > "$T/bad.yml"
  anfs_schema_check "$DATA/document.schema.yml" "$T/bad.yml" . report
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" report.type "* ]]
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" report.kind "* ]]
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" report.claims_count "* ]]
  [[ " ${ANFS_SCHEMA_F_PATH[*]} " == *" report.item_ids "* ]]
}

# the report kind's own fields: those whose x-quire-kinds names it
REPORT_OWN='.properties | with_entries(select((.value["x-quire-kinds"] // []) | index(["report"]) != null))'

@test "the report kind's fields: each described; no nested map of ours; a count _count, a reference _ids" {
  local s
  s=$(schema_json document | jq -c "$REPORT_OWN")
  [ "$(jq -r '[to_entries[] | select((.value.description // "") == "") | .key] | join(" ")' <<< "$s")" = "" ]
  # the naming standard: no object of our own but a {repo: sha} map of values
  [ "$(jq -r '[to_entries[] | select(.value.type == "object") | .key] | join(" ")' <<< "$s")" = "" ]
  [ "$(jq -r '[to_entries[] | select(.value."$ref" == "#/$defs/commits") | .key] | join(" ")' <<< "$s")" = \
    "window_from_commits window_to_commits" ]
  [ "$(jq -r '[to_entries[] | select(.value.type == "integer") | .key | select(endswith("_count") | not)] | length' <<< "$s")" = 0 ]
  [ -z "$(jq -r 'to_entries[] | select(.value["x-quire-association"]) | .key | select(endswith("_ids") | not)' <<< "$s")" ]
}

@test "the report kind's associations: item_ids (inverse documents), the claims' items, a rollup's child reports" {
  local s bad
  s=$(schema_json document | jq -c "$REPORT_OWN")
  [ "$(jq -r '[to_entries[] | select(.value["x-quire-association"]) | .key] | join(" ")' <<< "$s")" = \
    "item_ids done_item_ids dropped_item_ids added_item_ids child_report_ids" ]
  [ "$(jq -c '.item_ids["x-quire-association"]' <<< "$s")" = '{"class_name":"item","inverse_of":"documents"}' ]
  [ "$(jq -c '.child_report_ids["x-quire-association"]' <<< "$s")" = '{"class_name":"document","kind":"report","external":true}' ]
  # external only on external_refs, and every list of them external
  bad=$(jq -r 'to_entries[] | select((.value["x-quire-association"].external == true) != (.value.items."$ref"? == "#/$defs/external_ref")) | .key' <<< "$s")
  [ -z "$bad" ]
}

@test "the report kind: generated by dsm, no lifecycle; QUIRE.md's table of the report names exactly its own fields and type, kind" {
  local t table own
  t=$(type_json document)
  [ "$(jq -r '.capabilities.generated.by.report' <<< "$t")" = dsm ]
  [ "$(jq -r '.lifecycles | has("report")' <<< "$t")" = false ]
  table=$(awk '/^## The report/{on=1; next} /^## /{on=0} on && /^\| `/' "$PKG/QUIRE.md" |
    awk -F'|' '{print $2}' | grep -o '`[a-z_]*`' | tr -d '`' | LC_ALL=C sort | tr '\n' ' ')
  own=$( (printf '%s\n' type kind; schema_json document | jq -r "$REPORT_OWN"' | keys[]') | LC_ALL=C sort | tr '\n' ' ')
  [ -n "$table" ]
  [ "$table" = "$own" ]
}

@test "the document: every property described; x-quire-kinds, lifecycles and capabilities name its kinds; a lifecycle's field is the kind's" {
  local s t bad
  s=$(schema_json document)
  t=$(type_json document)
  bad=$(jq -r '.properties | to_entries[] | select((.value.description // "") == "") | .key' <<< "$s")
  [ -z "$bad" ]
  [ "$(jq -c '.properties.type.enum' <<< "$s")" = '["document"]' ]
  [ "$(jq -r '.properties.kind.enum' <<< "$s")" = null ]
  bad=$(jq -r --argjson k "$(jq -c '.kinds' <<< "$t")" '.properties | to_entries[] | (.value["x-quire-kinds"] // [])[] | select(. as $x | $k | index([$x]) | not)' <<< "$s")
  [ -z "$bad" ]
  bad=$(jq -r '.kinds as $k | ((.lifecycles | keys[]), (.capabilities[] | .kinds[])) | select(. as $x | $k | index([$x]) | not)' <<< "$t")
  [ -z "$bad" ]
  # a lifecycle's field is a field its kind has, a string
  bad=$(jq -r --argjson s "$s" '.lifecycles | to_entries[] | .key as $k | .value.field as $f | $s.properties[$f] as $p
    | select($p == null or ($p.type != "string") or (($p["x-quire-kinds"] // [$k]) | index([$k]) | not)) | "\($k).\($f)"' <<< "$t")
  [ -z "$bad" ]
  # a generated kind names its tool; a part names the kind it is of
  [ "$(jq -r '.capabilities.generated | (.kinds | sort) == (.by | keys | sort)' <<< "$t")" = true ]
  [ "$(jq -r '.capabilities.part.of as $o | .kinds | index([$o]) != null' <<< "$t")" = true ]
  # a kind is one type's: none of the item's is the document's
  [ "$(jq -n --argjson a "$(jq -c .kinds <<< "$t")" --argjson b "$(type_json item | jq -c .kinds)" '$a - ($a - $b) | length')" = 0 ]
}

@test "the schemas carry no extension of another's: every x- key, at any depth, is x-quire- (cove Q5)" {
  local t bad
  for t in item document; do
    bad=$(schema_json "$t" | jq -r '[paths | .[] | strings
      | select(startswith("x-") and (startswith("x-quire-") | not))] | unique | join(" ")')
    [ -z "$bad" ] || { echo "$t.schema.yml: $bad"; false; }
  done
  # and the check holds: a key of another's is found
  [ "$(jq -nr '{a: {"x-anfs-kinds": 1}} | [paths | .[] | strings | select(startswith("x-") and (startswith("x-quire-") | not))] | join(" ")')" = x-anfs-kinds ]
}

@test "x-quire-summary: each kind's default columns, named for the type's kinds (or default); a field's name each once" {
  local t s
  for t in item document; do
    s=$(schema_json "$t")
    # its keys: default and the type's kinds
    [ "$(jq -r --argjson k "$(type_json "$t" | jq -c '.kinds + ["default"]')" \
      '[."x-quire-summary" | keys[] | select(. as $x | $k | index($x) | not)] | join(" ")' <<< "$s")" = "" ]
    # each a list of <name>[:<HEADER>], no name twice
    [ "$(jq -r '[."x-quire-summary" | to_entries[] | select((.value | type) != "array"
      or (.value | map(tostring | test("^[a-z][a-z0-9_]*(:[A-Z][A-Z_]*)?$")) | all | not)
      or (.value | map(split(":")[0]) | unique | length) != (.value | length)) | .key] | join(" ")' <<< "$s")" = "" ]
  done
  # the item's default: its list (wim list's ITEM NAME KIND STATE PROGRESS UNIT TITLE; progress wim's)
  [ "$(schema_json item | jq -c '."x-quire-summary".default')" = '["id","name","kind","state","progress","unit_id","title"]' ]
}

@test "one id definition (thistle, anfs-mdzl4): \$defs/id the same in both schemas, the engine's pattern named never copied, every id field it" {
  local i d
  i=$(schema_json item) d=$(schema_json document)
  [ "$(jq -c '."$defs".id' <<< "$i")" = "$(jq -c '."$defs".id' <<< "$d")" ]
  [ "$(jq -r '."$defs".id["x-quire-pattern"]' <<< "$i")" = id_pattern ]
  [ "$(jq -r '."$defs".id.pattern // "none"' <<< "$i")" = none ]
  # no field holding a record's id is a string of its own: id, *_id, *_ids (a store's or a
  # space's id is no record's)
  local q='.properties | to_entries[]
    | select(.key == "id" or ((.key | test("_ids?$")) and (.key | test("^(space|store)_id$") | not)))
    | select((.value."$ref" // .value.items."$ref" // "") | test("^#/\\$defs/(id|external_ref)$") | not) | .key'
  [ "$(jq -r "$q" <<< "$i" | tr '\n' ' ')" = "" ]
  [ "$(jq -r "$q" <<< "$d" | tr '\n' ' ')" = "" ]
  # a unit and a document have a name; a part's D<n> is no id
  [ "$(jq -r '.properties.name.type' <<< "$d")" = string ]
}
