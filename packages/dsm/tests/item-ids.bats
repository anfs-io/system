#!/usr/bin/env bats
# Ids carry no meaning (thistle, anfs-mdzl4): a unit's id is the store engine's, its name its
# name:, its file records/<id>-<slug>.md and its attachments beside it; a unit is found by its id or
# its name, a name written as a unit_id is written as the id; a decision's id (its part_id) under
# its heading; a record found by its address, <space>/<type>/<name>, from anywhere.
# Run: bats packages/dsm/tests/item-ids.bats </dev/null

load helper

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC _DSM_NOW=1797292800
  git init -q -b main "$HOME/docs"
  file docs/records/u1a2b3c4d5-alpha.md "---\ntype: document\nkind: unit\nid: u1a2b3c4d5\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. Ids win\n\n<!-- id: p1a2b3c4d5 -->\n\n*Decided 2026-12-01 by the person.*\n\n### D2. Names too\n\n<!-- id: p2a2b3c4d5 -->\n\n*Decided 2026-12-02 by the person; supersedes D1.*\n"
  file docs/records/u1a2b3c4d5-alpha.features.md "# Alpha features\n\n## Core\n\n| Priority | Feature | Slug |\n|---|---|---|\n| 0 | One | one |\n"
  file docs/records/u9z8y7x6w5-beta.md "---\ntype: document\nkind: unit\nid: u9z8y7x6w5\nname: beta\nobjective: The second unit\nstate: active\n---\n\n# Beta\n"
  item k3j5x9q2ab-build-the-one "id: k3j5x9q2ab\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: u1a2b3c4d5\nname: falcon\ncreated_at: 2026-12-01\n" "# One\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
  git add -A && git commit -qm init
}

@test "a unit by its id or its name; its catalog beside its file; its decision's id" {
  run dsm item show alpha --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" '.id')" = u1a2b3c4d5 ]
  run dsm item show u1a2b3c4d5 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" '.name')" = alpha ]
  run dsm document list --kind feature --unit u1a2b3c4d5 --json
  [ "$(jf "$output" 'length')" = 1 ]
  run dsm document list --kind decision --json
  [ "$(jf "$output" 'map("\(.id) \(.part_id)") | sort | join(",")')" = "D1 p1a2b3c4d5,D2 p2a2b3c4d5" ]
  # a supersedes read under the id line (the decisions rule: D2 supersedes D1, above it)
  [ "$(jf "$output" 'map(select(.id == "D2"))[0].supersedes | join(",")')" = 'records/u1a2b3c4d5-alpha.md#d1' ]
  run dsm validate
  [ "$status" -eq 0 ]
  run dsm item list --unit alpha --json
  [ "$(jf "$output" 'map(.id) | join(" ")')" = k3j5x9q2ab ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "unit_id=<a unit's name> writes its id; an unknown unit is refused" {
  run dsm item update falcon unit_id=beta
  [ "$status" -eq 0 ]
  grep -qx 'unit_id: u9z8y7x6w5' records/k3j5x9q2ab-build-the-one.md
  run dsm item update falcon unit_id=gamma
  [ "$status" -eq 1 ]
}

@test "an address: the record by its name in its space's store, from anywhere" {
  cd "$HOME"
  run dsm item show acme/item/falcon --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" '.id')" = k3j5x9q2ab ]
  run dsm show acme/document/alpha --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" '.id')" = u1a2b3c4d5 ]
  run dsm show acme/item/nothing
  [ "$status" -ne 0 ]
}

@test "a new unit: the store engine's id, its name given, its file records/<id>-<name>.md" {
  run dsm record create --type units --name gamma objective="The third" state=idea --json
  [ "$status" -eq 0 ]
  id=$(jf "$output" '.result.id')
  [[ "$id" =~ ^[0-9a-z]{10}$ ]]
  [ -f "records/$id-gamma.md" ]
  grep -qx 'name: gamma' "records/$id-gamma.md"
  run dsm record create --type units --name alpha objective="Again" state=idea
  [ "$status" -eq 73 ]
}

@test "an id of another store: resolved from any store through the stores' indexes (the ui's Admin)" {
  git init -q -b main "$HOME/other"
  file other/records/w7p2m4x9qz-theirs.md "---\ntype: item\nid: w7p2m4x9qz\ntitle: Theirs\nkind: task\nstate: ready\nname: heron\ncreated_at: 2026-12-01\n---\n\n# Theirs\n"
  project zed "source: {type: docs, path: ~/other}\nrepos: []\nprefix: zed\n"
  (cd "$HOME/other" && git add -A && git commit -qm init)
  cd "$HOME"
  run dsm record resolve w7p2m4x9qz --store acme/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | "\(.status) \(.store) \(.id)"')" = "found zed w7p2m4x9qz" ]
  run dsm show w7p2m4x9qz --store acme/docs --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" '.name')" = heron ]
}

@test "a document: the engine's id and a name; found by either, by its address, and record show's path" {
  run dsm document create --kind note "A note" --json
  [ "$status" -eq 0 ]
  f=$(ls records/*-a-note.md)
  [[ "$f" =~ ^records/([0-9a-z]{10})-a-note\.md$ ]]
  id="${BASH_REMATCH[1]}"
  grep -qx "id: $id" "$f" && grep -qx 'name: a-note' "$f"
  git add -A && git commit -qm note
  run dsm show a-note --json
  [ "$status" -eq 0 ]
  run dsm show "$id" --json
  [ "$status" -eq 0 ]
  cd "$HOME"
  run dsm show acme/document/a-note --json
  [ "$status" -eq 0 ]
  run dsm record show a-note --store acme/docs --json
  echo "$output" >&2
  [ "$status" -eq 0 ] && [ "$(jf "$output" '.path | sub(".*/docs/"; "")')" = "$f" ]
}
