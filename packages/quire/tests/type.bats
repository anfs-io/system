#!/usr/bin/env bats
# quire show <type>: a document type from its two files, as text and as JSON (the schema whole
# in --json only), an unknown type, files missing, and its method (quire.type.show, a read).
# Run: _ANFS_TEST_UNSET=<a harness's variable prefix> timeout 120 /opt/homebrew/bin/bats packages/quire/tests/type.bats </dev/null

load helper

bats_require_minimum_version 1.5.0

setup() { quire_setup; }

@test "--json: the declared keys in order, the type's values from item.yml, its fields from the schema" {
  run --separate-stderr quire show item --json
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  local j="$output"
  [ "$(jq -c 'keys_unsorted' <<< "$j")" = \
    '["name","title","version","description","kind","kinds","default_kind","states","default_state","categories","lifecycle","lifecycles","tags","capabilities","required","fields","schema"]' ]
  # the kinds' capabilities (crag Q10, Q5), as item.yml declares them
  [ "$(jq -c '.capabilities | keys_unsorted' <<< "$j")" = '["workflow","log","sections","rollup"]' ]
  [ "$(jq -c '.capabilities.rollup' <<< "$j")" = '{"kinds":["epic"],"under":["epic_id","parent_id"]}' ]
  [ "$(jq -c '[.kind, .lifecycle, .lifecycles, .required]' <<< "$j")" = '[null,{},{},["type","id","title","kind","state"]]' ]
  [ "$(jq -r '.schema.properties.epic_id["x-quire-inherit"]' <<< "$j")" = parent_id ]
  [ "$(jq -r '.name, .title, .version, .default_kind, .default_state' <<< "$j")" = $'item\nItem\n1\nidea\ndraft' ]
  [ "$(jq -c '.kinds' <<< "$j")" = '["plan","bug","idea","task","epic"]' ]
  [ "$(jq -c '.states' <<< "$j")" = \
    '[{"name":"draft","category":"open"},{"name":"ready","category":"open"},{"name":"done","category":"done"},{"name":"dropped","category":"dropped"}]' ]
  [ "$(jq -c '.categories' <<< "$j")" = '["open","active","done","dropped"]' ]
  [ "$(jq -c '[.tags[].tag]' <<< "$j")" = '["area/<x>","ref/<x>","deferred"]' ]
  [ "$(jq -r '.tags[0] | .on != "" and .means != ""' <<< "$j")" = true ]
  [ "$(jq -r '.fields | length' <<< "$j")" = 22 ]
  [ "$(jq -c '.fields' <<< "$j")" = "$(schema_json item | jq -c '.properties | keys_unsorted')" ]
  # the short form: the first kind's noun implied
  run --separate-stderr quire show item --json
  [ "$output" = "$j" ]
}

@test "--json's schema is the file whole: its associations and \$defs kept" {
  run --separate-stderr quire show item --json
  [ "$status" -eq 0 ]
  [ "$(jq -cS '.schema' <<< "$output")" = "$(schema_json item | jq -cS .)" ]
  [ "$(jq -c '.schema.properties.blocked_by_ids["x-quire-association"]' <<< "$output")" = \
    '{"class_name":"item","name":"blocked_by","inverse_of":"blocks"}' ]
  [ "$(jq -r '.schema."$defs" | keys | join(" ")' <<< "$output")" = "external_ref id" ]
  [ "$(jq -r '.schema.properties.external_blocked_by.items."$ref"' <<< "$output")" = '#/$defs/external_ref' ]
}

@test "the text: the header, then each list a section; the schema in --json only" {
  run --separate-stderr quire show item
  [ "$status" -eq 0 ]
  [[ "$output" == $'Name: item\nTitle: Item\nVersion: 1\nDescription: '* ]]
  [[ "$output" == *$'\nDefault kind: idea\nDefault state: draft\n\nKinds:\n  - plan\n  - bug\n  - idea\n  - task\n  - epic\n'* ]]
  [[ "$output" == *$'\nStates:\n  - draft  (open)\n  - ready  (open)\n  - done  (done)\n  - dropped  (dropped)\n'* ]]
  [[ "$output" == *$'\nFields:\n  - type\n  - id\n'* ]]
  [[ "$output" != *'$defs'* && "$output" != *x-quire* ]]
}

@test "an unknown type: exit 1, the types there are, and next; none given: usage" {
  run --separate-stderr quire show unit
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"quire: no document type unit: one of document, item"* ]]
  [[ "$stderr" == *"next: quire show item"* ]]
  run --separate-stderr quire show
  [ "$status" -eq 64 ]
}

@test "its files missing or unreadable: exit 69, saying to install it again" {
  rm "$HOME/.local/share/anfs/tools/quire"
  mkdir -p "$HOME/.local/share/anfs/tools/quire"
  run --separate-stderr quire show item
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"ppm install anfs/quire"* ]]
  cp "$DATA/item.schema.yml" "$HOME/.local/share/anfs/tools/quire/"
  run --separate-stderr quire show item
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"item.yml is missing"* ]]
  printf 'kinds: [a\n' > "$HOME/.local/share/anfs/tools/quire/item.yml"
  run --separate-stderr quire show item --json
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"do not read"* ]]
}

@test "the type completes; quire __schema has quire.type.show, a read, its result declared" {
  run quire __complete type
  [[ "$output" == *item* ]] || {
    run quire __complete show ""
    [[ "$output" == *item* ]]
  }
  run --separate-stderr quire __schema
  [ "$status" -eq 0 ]
  local m
  m=$(jq -c '.methods[] | select(.name == "quire.type.show")' <<< "$output")
  [ -n "$m" ]
  [ "$(jq -r '."x-anfs-grant"' <<< "$m")" = read ]
  [ "$(jq -r '.params | map(select(.name == "type")) | .[0].required' <<< "$m")" = false ]
  [ "$(jq -r '.params | map(.name) | index("kind") != null' <<< "$m")" = true ]
  [ "$(jq -r '.result.schema.properties | keys_unsorted | join(" ")' <<< "$m")" = \
    "name title version description kind kinds default_kind states default_state categories lifecycle lifecycles tags capabilities required fields schema" ]
  [ "$(jq -c '.result.schema.properties.schema' <<< "$m")" = '{"type":"object","additionalProperties":true}' ]
  # quire names no store: no --store
  [ "$(jq -r '.params | map(.name) | index("store")' <<< "$m")" = null ]
}

# bats test_tags=timing
@test "its time from a temp HOME, recorded (it is on wim's path once a process)" {
  local t0 t1 ms best=999999 k
  for k in 1 2 3; do
    t0=$EPOCHREALTIME
    quire show item --json >/dev/null
    t1=$EPOCHREALTIME
    ms=$(( (${t1/./} - ${t0/./}) / 1000 ))
    (( ms >= best )) || best=$ms
  done
  echo "# quire show item --json: ${best} ms (best of 3)" >&3
  (( best < 2000 ))
}

@test "quire show report: the report type from its two files, no kinds and no workflow; its schema whole" {
  run --separate-stderr quire show report --json
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  local j="$output"
  [ "$(jq -c '[.name, .title, .version, .kinds, .default_kind, .states, .default_state, .categories, .tags, .capabilities]' <<< "$j")" = \
    '["report","Report",1,[],null,[],null,[],[],{}]' ]
  [ "$(jq -c '.fields' <<< "$j")" = "$(schema_json report | jq -c '.properties | keys_unsorted')" ]
  [ "$(jq -cS '.schema' <<< "$j")" = "$(schema_json report | jq -cS .)" ]
  run --separate-stderr quire show report
  [ "$status" -eq 0 ]
  [[ "$output" == $'Name: report\nTitle: Report\nVersion: 1\nDescription: '* ]]
  [[ "$output" != *Kinds:* && "$output" != *States:* ]]
  [[ "$output" == *$'\nFields:\n  - type\n  - id\n  - title\n'* ]]
  run --separate-stderr quire show unit
  [[ "$stderr" == *"one of document, item, report"* ]]
}

@test "quire show document: every kind, each kind's lifecycle, the capabilities; no workflow" {
  run --separate-stderr quire show document --json
  [ "$status" -eq 0 ]
  local j="$output"
  [ "$(jq -c '.kinds' <<< "$j")" = "$(type_json document | jq -c .kinds)" ]
  for k in unit feature decision report release context glossary adr standard guide note research review findings; do
    jq -e --arg k "$k" '.kinds | index([$k]) != null' <<< "$j" >/dev/null
  done
  [ "$(jq -c '[.states, .categories]' <<< "$j")" = '[[],[]]' ]
  [ "$(jq -c '.lifecycles.unit' <<< "$j")" = '{"field":"state","values":["idea","active","paused","dropped"]}' ]
  [ "$(jq -c '.lifecycles.adr.values' <<< "$j")" = '["proposed","accepted","rejected","deprecated","superseded"]' ]
  [ "$(jq -c '.capabilities | keys_unsorted' <<< "$j")" = '["generated","attached","frozen","index","part","raw"]' ]
  [ "$(jq -c '.capabilities.generated.by' <<< "$j")" = '{"report":"rsm","release":"vrm","context":"cxm"}' ]
  [ "$(jq -c '.required' <<< "$j")" = '["type","kind"]' ]
  [ "$(jq -cS '.schema' <<< "$j")" = "$(schema_json document | jq -cS .)" ]
}

@test "--kind: one kind's view (its fields, required, lifecycle, the capabilities naming it); the type found from it" {
  run --separate-stderr quire show --kind unit --json
  [ "$status" -eq 0 ]
  local j="$output"
  [ "$(jq -r '.name, .kind' <<< "$j")" = $'document\nunit' ]
  [ "$(jq -c '.kinds' <<< "$j")" = '["unit"]' ]
  [ "$(jq -c '.fields' <<< "$j")" = '["type","kind","id","title","description","created_at","state","objective","generated","verified","tags","refs"]' ]
  [ "$(jq -c '.lifecycle' <<< "$j")" = '{"field":"state","values":["idea","active","paused","dropped"]}' ]
  [ "$(jq -c '.capabilities' <<< "$j")" = '{"index":{"kinds":["unit"],"type":"item","by":"unit_id"}}' ]
  [ "$(jq -c '.schema.properties | keys_unsorted' <<< "$j")" = "$(jq -c '.fields' <<< "$j")" ]
  # an item kind: epic has no epic_id (x-quire-kinds), its capabilities workflow, log, rollup
  run --separate-stderr quire show item --kind epic --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.fields | index("epic_id")' <<< "$output")" = null ]
  [ "$(jq -c '.capabilities | keys' <<< "$output")" = '["log","rollup","workflow"]' ]
  [ "$(jq -c '.required' <<< "$output")" = '["type","id","title","kind","state"]' ]
  # a kind of another type, and none
  run --separate-stderr quire show item --kind unit
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"the document type item has no kind unit"* ]]
  run --separate-stderr quire show --kind nosuch
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no document type has the kind nosuch"* ]]
  run --separate-stderr quire show
  [ "$status" -eq 64 ]
}

@test "quire list: each type, its title and kinds" {
  run --separate-stderr quire list --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[].name' <<< "$output" | tr '\n' ' ')" = "document item report " ]
  [ "$(jq -c '.[] | select(.name == "item") | .kinds' <<< "$output")" = '["plan","bug","idea","task","epic"]' ]
}

@test "the report kind of document has exactly the report type's fields, until rsm moves onto it (treasure, anfs-ax51s)" {
  # one source once rsm writes type: document, kind: report; until then the two must not drift
  local a b
  a=$(schema_json report | jq -cS '.properties | del(.type, .id)')
  b=$(quire show --kind report --json | jq -cS --argjson r "$(schema_json report)" '.schema.properties | with_entries(select(.key as $k | $r.properties | has($k))) | del(.type, .id)
    | map_values(del(."x-quire-kinds", ."x-quire-required")) | .item_ids."x-quire-association".inverse_of = "reports"
    | .child_report_ids."x-quire-association" = {class_name: "report", external: true}')
  [ "$(jq -r 'keys | join(" ")' <<< "$a")" = "$(jq -r 'keys | join(" ")' <<< "$b")" ]
  [ "$(jq -cS 'map_values(del(.description))' <<< "$a")" = "$(jq -cS 'map_values(del(.description))' <<< "$b")" ]
}
