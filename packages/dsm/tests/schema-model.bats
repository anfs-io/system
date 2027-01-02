#!/usr/bin/env bats
# What a client builds a store's models from (beret stage 8, 1z8u88k7lm; Decided 24-26): dsm schema
# list --store --json's content hash of each schema (the key the sdk's classes are kept by, once per
# schema version) and what the store declares over it (the key its values are kept by, once per
# store); dsm schema show --store --json's values (states, moves, validates: read at run time); a
# schema.yml's ui: display hints (the ui's generic pages), shown and checked.
# Run: bats packages/dsm/tests/schema-model.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

setup() {
  dsm_setup
  dsm_catalog acme acme
  git init -q -b main "$HOME/docs"
  file docs/store.yml "id: acme2store\nprefix: acme\nformat: \"5\"\nschemas:\n  anfs/item:\n    states: [{name: draft, category: open}, {name: doing, category: active}, {name: done, category: done}]\n    moves: {draft: [doing], doing: [done, draft]}\n    validates: {priority: {inclusion: [1, 2]}}\n  anfs/unit: {}\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "schema list --store --json: each schema's content hash and what the store declares over it; a change of either moves its key" {
  run --separate-stderr dsm schema list --store acme --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '[.[] | .hash | test("^[0-9a-f]{16}$")] | all' <<< "$output")" = true ]
  [ "$(jq -c '.[] | select(.schema == "anfs/item") | .declared.moves' <<< "$output")" = '{"draft":["doing"],"doing":["done","draft"]}' ]
  [ "$(jq -c '.[] | select(.schema == "anfs/unit") | .declared' <<< "$output")" = '{}' ]
  h1=$(jq -r '.[] | select(.schema == "anfs/unit") | .hash' <<< "$output")
  # the catalog's list has the same hash for the same files
  [ "$(dsm schema list --json | jq -r '.[] | select(.schema == "anfs/unit") | .hash')" = "$h1" ]
  # a schema of the catalog's own, changed: its hash moves, the others' stay
  run --separate-stderr dsm schema create meeting --source acme/acme
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  m1=$(dsm schema list --json | jq -r '.[] | select(.schema == "acme/meeting") | .hash')
  jq '.properties.venue = {type: "string"}' "$HOME/acme/schemas/meeting/schema.json" > "$BATS_TEST_TMPDIR/s" && mv "$BATS_TEST_TMPDIR/s" "$HOME/acme/schemas/meeting/schema.json"
  m2=$(dsm schema list --json | jq -r '.[] | select(.schema == "acme/meeting") | .hash')
  [[ "$m1" =~ ^[0-9a-f]{16}$ && "$m2" =~ ^[0-9a-f]{16}$ && "$m1" != "$m2" ]]
  [ "$(dsm schema list --json | jq -r '.[] | select(.schema == "anfs/unit") | .hash')" = "$h1" ]
}

@test "schema show --store --json: the store's values over the type (states, moves, validates); without --store, the schema's own" {
  run --separate-stderr dsm schema show anfs/item --store acme --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -c '[.states[].name]' <<< "$output")" = '["draft","doing","done"]' ]
  [ "$(jq -c '.moves' <<< "$output")" = '{"draft":["doing"],"doing":["done","draft"]}' ]
  [ "$(jq -c '.validates' <<< "$output")" = '{"priority":{"inclusion":[1,2]}}' ]
  run --separate-stderr dsm schema show anfs/item --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.states[].name]' <<< "$output")" = '["draft","ready","done","dropped"]' ]
  [ "$(jq -c '.moves, .validates' <<< "$output" | tr '\n' ' ')" = '{} {} ' ]
  # the text view shows them too
  run --separate-stderr dsm schema show anfs/item --store acme
  [[ "$output" == *"Moves:"*"doing"* ]]
  [[ "$output" == *"Validates:"*"priority"* ]]
}

@test "schema.yml's ui: shown (--json's ui), checked: its keys, its fields the schema's, sort a field and a way" {
  run --separate-stderr dsm schema show anfs/report --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '.ui.columns | index("window_to_at") != null' <<< "$output")" = true ]
  [ "$(jq -r '.ui.sort' <<< "$output")" = "window_to_at desc" ]
  run --separate-stderr dsm schema validate anfs/report anfs/adr
  [[ "$output" != *$'\tui\t'* ]]
  run --separate-stderr dsm schema create meeting --source acme/acme
  [ "$status" -eq 0 ]
  m="$HOME/acme/schemas/meeting/schema.yml"
  jq '.properties.venue = {type: "string"}' "$HOME/acme/schemas/meeting/schema.json" > "$BATS_TEST_TMPDIR/s" && mv "$BATS_TEST_TMPDIR/s" "$HOME/acme/schemas/meeting/schema.json"
  yq -i '.version = "1.0.0" | .description = "A meeting." | .kinds = ["meeting"] | .ui = {"label": "Meetings", "title": "title", "columns": ["venue", "created_at"], "facets": ["venue"], "sort": "created_at desc"}' "$m"
  run --separate-stderr dsm schema validate acme/meeting
  [[ "$output" != *$'\tui\t'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/meeting\tschema\tok'* ]]
  yq -i '.ui = {"colour": "red", "columns": ["venue", "room"], "facets": "venue", "sort": "venue sideways", "label": 3}' "$m"
  run --separate-stderr dsm schema validate acme/meeting
  [[ "$output" == *$'\tui\tfail\tui.colour: not one of label, icon, title, columns, facets, sort'* ]]
  [[ "$output" == *$'\tui\tfail\tui.columns: room is no field of the schema'* ]]
  [[ "$output" == *$'\tui\tfail\tui.facets: a list of fields'* ]]
  [[ "$output" == *$'\tui\tfail\tui.sort: a field, then asc or desc'* ]]
  [[ "$output" == *$'\tui\tfail\tui.label: a string'* ]]
  yq -i '.ui = "big"' "$m"
  run --separate-stderr dsm schema validate acme/meeting
  [[ "$output" == *$'\tui\tfail\tui: a mapping'* ]]
}

@test "schema validate in another worktree of a source's clone (a job's), and --staged there: the source's addresses" {
  git init -q -b main "$HOME/acme" && git -C "$HOME/acme" commit -q --allow-empty -m init
  git -C "$HOME/acme" worktree add -q -b job "$HOME/job-acme"
  mkdir -p "$HOME/job-acme/schemas/meeting"
  printf 'name: meeting\nversion: 1.0.0\ndescription: A meeting.\ndepends: [anfs/document]\nkinds: [meeting]\nui: {columns: [venue]}\n' > "$HOME/job-acme/schemas/meeting/schema.yml"
  printf '{"$schema": "https://json-schema.org/draft/2020-12/schema", "$id": "acme/meeting", "type": "object", "properties": {"venue": {"type": "string"}}, "allOf": [{"$ref": "anfs/document"}]}\n' > "$HOME/job-acme/schemas/meeting/schema.json"
  run --separate-stderr dsm schema validate "$HOME/job-acme/schemas/meeting"
  [[ "$output" == *$'acme/meeting\tschema\tok'* ]] || { echo "$output"; false; }
  [[ "$output" != *$'\tfail\t'* ]] || { echo "$output"; false; }
  cd "$HOME/job-acme"
  git add schemas
  run --separate-stderr dsm schema validate --staged
  [[ "$output" == *"acme/meeting"*"ok"* ]] || { echo "$output$stderr"; false; }
  [[ "$output" != *$'\tfail\t'* && "$output" != *"FAIL"*"\$id"* ]] || { echo "$output"; false; }
}
