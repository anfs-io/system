#!/usr/bin/env bats
# wim reads Quire (hearth, anfs-vpwr0): an item's kinds, workflow states and fields come from quire's
# command (quire show item --json), never a copy in wim's code. A stub quire with a kind and a
# state of its own is obeyed by create, update, validate and item validate; with no quire those
# say so (69) while list and show still run; item show's fields in wim __schema are Quire's schema.
# Run: _ANFS_TEST_UNSET=<a harness's variable prefix> timeout 300 /opt/homebrew/bin/bats packages/wim/tests/quire.bats </dev/null

load helper

bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  git init -q -b main "$HOME/docs"
  file docs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-one "id: acme-k3q7\ntitle: One\nkind: plan\nstate: ready\nname: falcon\nunit_id: alpha\ncreated_at: \"2026-12-01T00:00:00+00:00\"\n" "# One\n"
  project acme "source: {type: docs, path: ~/docs}\nprefix: acme\n"
  cd "$HOME/docs"
  wim render >/dev/null
  git add -A && git commit -qm init
  STUB="$BATS_TEST_TMPDIR/stub"
}

# A quire first on PATH whose item type adds the kind chore and the state doing (category active);
# its other types the real quire's
stub_quire() {
  local real
  real=$(quire show item --json)
  mkdir -p "$STUB"
  jq -c '.kinds += ["chore"] | .states += [{"name": "doing", "category": "active"}]' <<< "$real" > "$STUB/item.json"
  printf '#!/usr/bin/env bash\n[ "$*" = "show item --json" ] || exec "%s" "$@"\ncat "%s"\n' "$(command -v quire)" "$STUB/item.json" > "$STUB/quire"
  chmod +x "$STUB/quire"
  export PATH="$STUB:$PATH"
  [ "$(command -v quire)" = "$STUB/quire" ]
}

# No quire anywhere on PATH
no_quire() {
  rm -f "$HOME/.local/bin/quire"
  not command -v quire
}

@test "a stub quire's kind and state: create --kind chore, update state=doing, validate and item validate pass" {
  run --separate-stderr wim create --kind chore "A chore"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"--kind: one of plan bug idea task epic"* ]]
  stub_quire
  run --separate-stderr wim create --kind chore --commit "A chore"
  [ "$status" -eq 0 ]
  local f
  f=$(grep -l 'A chore' records/*.md)
  grep -q '^kind: chore$' "$f"
  run --separate-stderr wim update acme-k3q7 state=doing
  [ "$status" -eq 0 ]
  grep -q '^state: doing$' records/acme-k3q7-one.md
  run --separate-stderr wim validate
  [ "$status" -eq 0 ]
  [[ "$output" != *"is not one of"* ]]
  run --separate-stderr wim item validate records/acme-k3q7-one.md
  [ "$status" -eq 0 ]
  # without the stub, the same item's state is refused: the values are the command's, not wim's
  PATH="${PATH#"$STUB:"}" run --separate-stderr wim item validate records/acme-k3q7-one.md
  [ "$status" -eq 1 ]
  [[ "$output" == *"state: doing is not one of draft ready done dropped"* ]]
}

@test "the defaults are Quire's: create with no --kind or --state takes default_kind and default_state" {
  stub_quire
  jq -c '.default_kind = "chore" | .default_state = "ready"' "$STUB/item.json" > "$STUB/x" && mv "$STUB/x" "$STUB/item.json"
  run --separate-stderr wim create --commit "Defaults"
  [ "$status" -eq 0 ]
  local f
  f=$(grep -l 'Defaults' records/*.md)
  grep -q '^kind: chore$' "$f"
  grep -q '^state: ready$' "$f"
}

@test "no quire: create, update's state, validate, item validate and list exit 69 saying so; show and graph too (the index is Quire's)" {
  no_quire
  run --separate-stderr wim create "No quire"
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"wim: quire is not installed: ppm install anfs/quire"* ]]
  run --separate-stderr wim update acme-k3q7 state=done
  [ "$status" -eq 69 ]
  run --separate-stderr wim validate
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"ppm install anfs/quire"* ]]
  run --separate-stderr wim item validate records/acme-k3q7-one.md
  [ "$status" -eq 69 ]
  # a list's columns are Quire's (trinket, anfs-y3nnh): none without it
  run --separate-stderr wim list
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"ppm install anfs/quire"* ]]
  # the index's tables are Quire's (spigot, 43zj1tmiuo Q13): no read without it, said
  run --separate-stderr wim show acme-k3q7
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"its records' tables are the schemas': quire is not installed: ppm install anfs/quire"* ]]
  run --separate-stderr wim graph show --json
  [ "$status" -eq 69 ]
  # a change: its fields are Quire's schema's (cove), so none without it
  run --separate-stderr wim update acme-k3q7 priority=1
  [ "$status" -eq 69 ]
}

@test "wim's code holds no copy of Quire's lists (its help text aside)" {
  local code="$PKG/home/.local/lib/anfs/tools/wim" hits
  hits=$(grep -rnE 'plan bug idea task|draft ready done dropped|WM_(KINDS|STATES|ITEM_FIELDS)="[a-z]|type id name title kind state' \
    "$code" "$PKG/home/.local/bin/wim" || true)
  [ -z "$hits" ]
}

@test "wim __schema: item show's fields are Quire's item schema, its \$defs in place; no quire, the open object" {
  run --separate-stderr wim __schema
  [ "$status" -eq 0 ]
  local f
  f=$(jq -c '.methods[] | select(.name == "wim.item.show") | .result.schema.properties.fields' <<< "$output")
  [ "$(jq -r '.title' <<< "$f")" = Item ]
  [ "$(jq -r '.properties | keys | length' <<< "$f")" = 22 ]
  [ "$(jq -c '.properties.blocked_by_ids["x-quire-association"]' <<< "$f")" = \
    '{"class_name":"item","name":"blocked_by","inverse_of":"blocks"}' ]
  # no $ref is left to resolve against rpc.discover's root, and no $defs, $schema or $id
  [ "$(jq -r '[.. | objects | select(has("$ref"))] | length' <<< "$f")" = 0 ]
  [ "$(jq -r 'has("$defs"), has("$schema"), has("$id")' <<< "$f")" = $'false\nfalse\nfalse' ]
  [ "$(jq -c '.properties.external_blocked_by.items.required' <<< "$f")" = '["store_id","record_id"]' ]
  [ "$(jq -r '.properties.id.type' <<< "$f")" = string ]
  no_quire
  run --separate-stderr wim __schema
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wim: __schema: item show's fields: its schema (_wim_item_schema) failed"* ]]
  [ "$(jq -c '.methods[] | select(.name == "wim.item.show") | .result.schema.properties.fields' <<< "$output")" = \
    '{"type":"object","additionalProperties":true}' ]
  # and the list's rows: wim's own columns, open (Quire's unread)
  [[ "$stderr" == *"wim: list: Quire's columns (item) unread: its rows the tool's own, open"* ]]
  [ "$(jq -c '.methods[] | select(.name == "wim.item.list") | .result.schema.anyOf[0].items | [.additionalProperties, .properties.progress.type, (.properties | has("title"))]' <<< "$output")" = \
    '[true,["string","null"],false]' ]
}

@test "wim type show: quire's item type passed through (a stub's, its moves and validates added: none); text by detail.sh; a store" {
  stub_quire
  run --separate-stderr wim type show --json
  [ "$status" -eq 0 ]
  [ "$(jq -cS . <<< "$output")" = "$(jq -cS '. + {moves: {}, validates: {}, store_fields: []}' "$STUB/item.json")" ]
  [ "$(jq -r '.schema.properties.blocked_by_ids["x-quire-association"].inverse_of' <<< "$output")" = blocks ]
  run --separate-stderr wim type show
  [ "$status" -eq 0 ]
  [[ "$output" == $'Name: item\nTitle: Item\nVersion: 1\n'* ]]
  [[ "$output" == *$'\nKinds:\n  - plan\n  - bug\n  - idea\n  - task\n  - epic\n  - chore\n'* ]]
  [[ "$output" == *$'  - doing  (active)\n'* ]]
  # --store names the store, from anywhere; an unknown one fails
  cd "$HOME"
  run --separate-stderr wim type show --store acme --json
  [ "$status" -eq 0 ]
  run --separate-stderr wim type show --store nosuch --json
  [ "$status" -ne 0 ]
}

@test "wim __schema: wim.type.show, a read; no quire: 69" {
  run --separate-stderr wim __schema
  local m
  m=$(jq -c '.methods[] | select(.name == "wim.type.show")' <<< "$output")
  [ -n "$m" ]
  [ "$(jq -r '."x-anfs-grant"' <<< "$m")" = read ]
  [ "$(jq -r '.params | map(.name) | index("store") != null' <<< "$m")" = true ]
  no_quire
  run --separate-stderr wim type show --json
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"ppm install anfs/quire"* ]]
}

@test "wim type show document: Quire's document as the store applies it: wim's kinds of it, a unit's lifecycle, its capabilities" {
  run --separate-stderr wim type show document --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.name' <<< "$output")" = document ]
  [ "$(jq -c '.lifecycles.unit' <<< "$output")" = '{"field":"state","values":["idea","active","paused","dropped"]}' ]
  [ "$(jq -c '.capabilities.index.kinds, .capabilities.part.kinds' <<< "$output")" = $'["unit"]\n["feature","decision"]' ]
  run --separate-stderr wim type show document
  [[ "$output" == *$'Lifecycles:\n  {"unit":{"field":"state"'* ]] && [[ "$output" == *$'Capabilities:\n'* ]]
  run --separate-stderr wim type show nope
  [ "$status" -eq 64 ]
}

@test "wim __schema: type show's result is typed (kinds, states' name and category), its schema the open object" {
  run --separate-stderr wim __schema
  local r
  r=$(jq -c '.methods[] | select(.name == "wim.type.show") | .result.schema' <<< "$output")
  [ "$(jq -r '.properties | keys | join(" ")' <<< "$r")" = "capabilities categories default_kind default_state description fields kinds lifecycles name schema states tags title version" ]
  [ "$(jq -r '.properties.states.items.properties | keys | join(" ")' <<< "$r")" = "category name" ]
  [ "$(jq -r '.properties.schema.type' <<< "$r")" = object ]
  [ "$(jq -r '.properties.schema.properties // "open"' <<< "$r")" = open ]
}
