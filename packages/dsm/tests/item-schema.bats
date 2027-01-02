#!/usr/bin/env bats
# The item engine reads the schemas (beret, 1z8u88k7lm): an item's kinds, workflow states and
# fields come from the catalog's anfs/item as the store applies it (dsm schema show anfs/item
# --store <s>: its store.yml's schemas: declarations over it, workflow.bats), never a copy in the
# engine's code; item show's fields in dsm __schema are the item schema; a document kind's own
# workflow is its schema's capability (workflow), no lifecycles.
# Run: _ANFS_TEST_UNSET=<a harness's variable prefix> timeout 300 /opt/homebrew/bin/bats packages/dsm/tests/item-schema.bats </dev/null

load helper

bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  git init -q -b main "$HOME/docs"
  file docs/store.yml 'prefix: acme\nformat: "5"\nschemas:\n  anfs/unit: {}\n'
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-one "id: acme-k3q7\ntitle: One\nkind: plan\nstate: ready\nname: falcon\nunit_id: alpha\ncreated_at: \"2026-12-01T00:00:00+00:00\"\n" "# One\n"
  project acme "source: {type: docs, path: ~/docs}\nprefix: acme\n"
  cd "$HOME/docs"
  dsm document render >/dev/null
  git add -A && git commit -qm init
  STUB="$BATS_TEST_TMPDIR/stub"
}

@test "the kinds are the item schema's: create --kind chore refused, naming them; validate says the same of a file" {
  run --separate-stderr dsm item create --kind chore "A chore"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"--kind: one of plan bug idea task epic"* ]]
  [ "$(dsm schema show anfs/item --store acme --json | jq -r '.kinds | join(" ")')" = "plan bug idea task epic" ]
  sed -i.bak 's/^kind: plan$/kind: chore/' records/acme-k3q7-one.md && rm -f records/*.bak
  run --separate-stderr dsm item validate records/acme-k3q7-one.md
  [ "$status" -eq 1 ]
  [[ "$output" == *"kind: chore is not one of plan bug idea task epic"* ]]
}

@test "the engine's code holds no copy of the schema's lists (its help text aside)" {
  local lib="$PKG/home/.local/lib/anfs/tools/dsm" hits
  hits=$(grep -rnE 'plan bug idea task|draft ready done dropped|IM_(KINDS|STATES|ITEM_FIELDS)="[a-z]|type id name title kind state' \
    "$lib/commands" "$lib/capabilities" || true)
  [ -z "$hits" ] || { echo "$hits"; false; }
}

@test "dsm __schema: item show's fields are the item schema, its \$defs in place" {
  run --separate-stderr dsm __schema
  [ "$status" -eq 0 ]
  local f
  f=$(jq -c '.methods[] | select(.name == "dsm.item.show") | .result.schema.properties.fields' <<< "$output")
  [ "$(jq -r '.title' <<< "$f")" = Item ] || { echo "$f"; false; }
  [ "$(jq -r '.properties | has("blocked_by_ids") and has("state") and has("kind")' <<< "$f")" = true ]
  # no $ref is left to resolve against rpc.discover's root, and no $defs, $schema or $id
  [ "$(jq -r '[.. | objects | select(has("$ref"))] | length' <<< "$f")" = 0 ]
  [ "$(jq -r 'has("$defs"), has("$schema"), has("$id")' <<< "$f")" = $'false\nfalse\nfalse' ]
  [ "$(jq -r '.properties.id.type' <<< "$f")" = string ]
  # no method of the item type's own: dsm schema show is what gives it
  [ "$(jq -r '[.methods[].name | select(test("type\\.show"))] | length' <<< "$output")" = 0 ]
}

@test "dsm schema show anfs/document --store: the document kinds' workflows (a unit's state, an ADR's status), their capabilities; no lifecycles" {
  run --separate-stderr dsm schema show anfs/unit --store acme --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -c '.capabilities.workflow.unit | [.field, [.states[].name]]' <<< "$output")" = '["state",["idea","active","paused","dropped"]]' ]
  [ "$(jq -r 'has("lifecycles")' <<< "$output")" = false ]
  run --separate-stderr dsm schema show anfs/document --store acme --json
  [ "$(jq -c '.capabilities.workflow.standard | [.field, .initial]' <<< "$output")" = '["status","draft"]' ]
  run --separate-stderr dsm schema show anfs/item --store acme nope
  [ "$status" -eq 64 ]
}
