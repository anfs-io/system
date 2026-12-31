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
    '["name","title","version","description","kinds","default_kind","states","default_state","categories","tags","capabilities","fields","schema"]' ]
  # the kinds' capabilities (crag Q10, Q5), as item.yml declares them
  [ "$(jq -c '.capabilities' <<< "$j")" = '{"rollup":{"kinds":["epic"],"under":["epic_id","parent_id"]}}' ]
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
  [[ "$stderr" == *"quire: no document type unit: one of item"* ]]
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
  [ "$(jq -r '.params | map(select(.name == "type")) | .[0].required' <<< "$m")" = true ]
  [ "$(jq -r '.result.schema.properties | keys_unsorted | join(" ")' <<< "$m")" = \
    "name title version description kinds default_kind states default_state categories tags capabilities fields schema" ]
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
  [ "$(jq -c 'keys_unsorted' <<< "$j")" = \
    '["name","title","version","description","kinds","default_kind","states","default_state","categories","tags","capabilities","fields","schema"]' ]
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
  [[ "$stderr" == *"one of item, report"* ]]
}
