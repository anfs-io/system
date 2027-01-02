#!/usr/bin/env bats
# dsm schema list|show|resolve|new|validate (beret, 1z8u88k7lm; sage Q7, Q11): the catalog's
# schemas (the schemas kind, dsm's), each schemas/<name>/schema.yml and schema.json in a source,
# found by its address, ordered by its depends: through core's anfs_resolve. The kernel checkout is
# the source anfs/kernel (its schemas/); acme's a test's own (dsm_catalog).
# Run: bats packages/dsm/tests/schemas.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

# a schema of acme's: <name> <depends (a YAML list)> [kinds] [the $ref list, JSON; default depends']
schema() {
  local n="$1" dep="$2" kinds="${3:-[$1]}" refs="${4:-}" d="$HOME/acme/schemas/$1"
  mkdir -p "$d"
  printf 'name: %s\nversion: 1.0.0\ndescription: The %s schema.\ndepends: %s\nkinds: %s\n' "$n" "$n" "$dep" "$kinds" > "$d/schema.yml"
  [[ -n "$refs" ]] || refs=$(printf '%s\n' "$dep" | yq -o=json -I0 'map({"$ref": .})')
  jq -n --arg id "acme/$n" --argjson r "$refs" '{"$id": $id, type: "object", properties: {}, allOf: $r}' > "$d/schema.json"
}

setup() {
  dsm_setup
  dsm_catalog acme acme
  git init -q -b main "$HOME/docs"
  file docs/store.yml "id: acme2store\nprefix: acme\nformat: \"5\"\nschemas:\n  anfs/unit: {}\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "schema list: every schema of the catalog, its source, version and kinds; --store: the store's set, how each is in it" {
  run --separate-stderr dsm schema list --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '[.[].schema] | sort | join(" ")' <<< "$output")" = "anfs/adr anfs/context anfs/document anfs/item anfs/record anfs/release anfs/report anfs/unit" ]
  [ "$(jq -r '.[] | select(.schema == "anfs/item") | "\(.source) \(.version) \(.kinds | join(","))"' <<< "$output")" = "anfs/kernel 1.0.0 plan,bug,idea,task,epic" ]
  run --separate-stderr dsm schema list --store acme --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '[.[] | "\(.schema):\(.how)"] | join(" ")' <<< "$output")" = "anfs/record:core anfs/item:core anfs/document:core anfs/unit:listed" ]
  # one the store names that no source has: missing, and why
  printf '  acme/nothing: {}\n' >> store.yml
  run --separate-stderr dsm schema list --store acme --json
  [ "$(jq -r '.[] | select(.schema == "acme/nothing") | .status' <<< "$output")" = missing ]
}

@test "schema show: a schema's kinds and fields merged down what it builds on; --kind one kind's; --json the whole" {
  run --separate-stderr dsm schema show anfs/report --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '.type + " " + (.kinds | join(","))' <<< "$output")" = "document report" ]
  # the record's fields, the document's, its own
  jq -e '.fields | index("id") and index("title") and index("report_definition")' <<< "$output" >/dev/null
  # never another kind's of its type (a release's)
  jq -e '.fields | index("gate") | not' <<< "$output" >/dev/null
  run --separate-stderr dsm schema show anfs/item --kind epic --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '.kinds | join(",")' <<< "$output")" = epic ]
  run --separate-stderr dsm schema show anfs/item --kind nope
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"no kind nope"* ]]
  run --separate-stderr dsm schema show anfs/item
  [ "$status" -eq 0 ]
  [[ "$output" == "Schema: anfs/item"* ]]
  [[ "$output" == *"States:"*"- draft"* ]]
  run --separate-stderr dsm schema show acme/none
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/none"* ]]
}

@test "schema resolve: dependency order; one no source has said; a cycle refused" {
  run --separate-stderr dsm schema resolve anfs/adr --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '[.[].schema] | join(" ")' <<< "$output")" = "anfs/record anfs/document anfs/adr" ]
  schema meeting "[acme/agenda]"
  run --separate-stderr dsm schema resolve acme/meeting
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/agenda"* ]]
  schema agenda "[acme/meeting]"
  run --separate-stderr dsm schema resolve acme/meeting
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"circular dependency"* ]]
}

@test "schema create: its two files in the source given, built on --on, depends: and \$ref agreeing; validate passes it" {
  run --separate-stderr dsm schema create meeting
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"--source"* ]]
  run --separate-stderr dsm schema create meeting --source acme/acme -n
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ ! -e "$HOME/acme/schemas/meeting" ]
  run --separate-stderr dsm schema create meeting --source acme/acme
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -r '.depends[0]' "$HOME/acme/schemas/meeting/schema.yml")" = anfs/document ]
  [ "$(jq -r '.allOf[0]["$ref"] + " " + ."$id"' "$HOME/acme/schemas/meeting/schema.json")" = "anfs/document acme/meeting" ]
  run --separate-stderr dsm schema validate acme/meeting
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  run --separate-stderr dsm schema create meeting --source acme/acme
  [ "$status" -eq 73 ]
}

@test "schema validate: the catalog's pass; the head, depends: and \$ref, a capability and a kind two schemas declare fail" {
  run --separate-stderr dsm schema validate --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -r '[.[] | select(.rule == "schema" and .status == "ok")] | length' <<< "$output")" -ge 8 ]
  schema odd "[anfs/document]" "[odd]" '[{"$ref": "anfs/item"}]'
  yq -i '.name = "other" | .version = "1" | .capabilities = {"teleport": {"kinds": ["odd"]}, "frozen": {"kinds": ["nope"]}}' "$HOME/acme/schemas/odd/schema.yml"
  run dsm schema validate acme/odd
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tname\tfail\t'* ]]
  [[ "$output" == *$'\tversion\tfail\t'* ]]
  [[ "$output" == *$'\tdepends\tfail\t'*'name the same schemas'* ]]
  [[ "$output" == *$'\tcapabilities\tfail\tteleport: no capability'* ]]
  [[ "$output" == *$'\tcapabilities\tfail\tfrozen: nope is no kind'* ]]
  # a key the readers do not read: a warning
  schema extra "[anfs/document]"
  jq '.properties.x = {type: "string", contentMediaType: "text/plain"}' "$HOME/acme/schemas/extra/schema.json" > "$BATS_TEST_TMPDIR/x" && mv "$BATS_TEST_TMPDIR/x" "$HOME/acme/schemas/extra/schema.json"
  run dsm schema validate acme/extra -a
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tsubset\twarn\tcontentMediaType'* ]]
  # a kind of a store's set two schemas declare: dsm validate's error
  schema dup "[anfs/document]" "[report]"
  printf '  acme/dup: {}\n  anfs/report: {}\n' >> store.yml
  git add -A && git commit -qm dup
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"store.yml"*$'\tschemas\tfail\t'*"report"* ]]
}

@test "the drift: the core and the split schemas compose to the old quire types (until stage 4 retires quire)" {
  command -v quire >/dev/null || skip "no quire"
  # a store naming them all, so the type has every kind (their order the set's: compared as sets)
  printf '  anfs/report: {}\n  anfs/release: {}\n  anfs/context: {}\n  anfs/adr: {}\n' >> store.yml
  git add -A && git commit -qm all
  for t in item document; do
    old=$(quire show "$t" --json | jq -S '{kinds: (.kinds | sort), states, fields: (.schema.properties | with_entries(.value = ((.value["x-quire-kinds"] // null) | if . then sort else . end)))}')
    new=$(dsm schema show "anfs/$t" --store acme --json | jq -S '{kinds: (.kinds | sort), states, fields: (.schema.properties | with_entries(.value = ((.value["x-anfs-kinds"] // null) | if . then sort else . end)))}')
    [ "$old" = "$new" ] || { diff <(echo "$old") <(echo "$new"); false; }
  done
}
