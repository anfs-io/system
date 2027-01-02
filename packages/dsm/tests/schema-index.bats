#!/usr/bin/env bats
# The index's records tables, the schemas' (spigot, 43zj1tmiuo Q13): no front matter kept as JSON; a
# table per type and per kind with every field a column, a list's and a map's entries in child
# tables, x_keys; created_at and updated_at from git; the tables follow the store's schemas (what
# its store.yml's schemas: adds too), which a read never composes.
# Run: bats packages/dsm/tests/schema-index.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
commit_docs() { git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm "${1:-docs}"; }
IDX() { printf '%s/.cache/anfs/tools/dsm/%s.sqlite3' "$HOME" "$(sed -n "s/^id: *//p" "$HOME/docs/store.yml")"; }
DB() { sqlite3 "$(IDX)" "$@"; }

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  git init -q -b main "$HOME/docs"
  file docs/store.yml "id: acme2store\n"
  file docs/records/u1a2b3c4d5-alpha.md "---\ntype: document\nkind: unit\nid: u1a2b3c4d5\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item k3q7m2p9x1-build-the-one "id: k3q7m2p9x1\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: u1a2b3c4d5\ncreated_at: \"2026-12-01T09:00:00+00:00\"\npriority: 1\ntags: [a, b]\ngenerated:\n  by: process\n  at: \"2026-12-02T00:00:00+00:00\"\nverified:\n  - by: person\n    at: \"2026-12-03T00:00:00+00:00\"\nx-acme-colour: red\n" "# One\n"
  item x9z2w8v7u6-two "id: x9z2w8v7u6\ntitle: Two\nkind: bug\nstate: draft\nblocked_by_ids: [k3q7m2p9x1, zz99yy88xx]\nneeds: person\nrefs: [{store_id: other0001, record_id: r1r2r3r4r5}]\n" "# Two\n"
  GIT_COMMITTER_DATE="2026-12-10T10:00:00+00:00" commit_docs init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "the records' tables: a type's and a kind's columns, a list's, a map's and a list of maps' rows, x_keys; no front matter whole" {
  dsm index >/dev/null
  # no front matter kept whole: records has its own columns alone
  [ "$(DB "SELECT group_concat(name, ' ') FROM pragma_table_info('records')")" = "path type kind id title name created_at updated_at markers done_tasks_count tasks_count body names blob_sha commit_sha" ]
  [ "$(DB "SELECT count(*) FROM pragma_table_info('records') WHERE name = 'front_matter'")" = 0 ]
  # the type's table: every field it declares, as written; a list's count
  [ "$(DB "SELECT state || ' ' || kind || ' ' || priority || ' ' || unit_id || ' ' || tags_count FROM items WHERE id = 'k3q7m2p9x1'")" = "ready plan 1 u1a2b3c4d5 2" ]
  # a list of ids: item_blocked_by, in its order
  [ "$(DB "SELECT group_concat(blocked_by_id || ':' || position, ' ') FROM (SELECT * FROM item_blocked_by WHERE item_id = 'x9z2w8v7u6' ORDER BY position)")" = "k3q7m2p9x1:0 zz99yy88xx:1" ]
  # a value where a list may be (needs: person): one entry
  [ "$(DB "SELECT group_concat(value) FROM item_needs WHERE item_id = 'x9z2w8v7u6'")" = person ]
  # a map: its keys; a list of maps: each entry's keys by its position; a refs entry a map
  [ "$(DB "SELECT group_concat(key || '=' || value, ' ') FROM (SELECT * FROM item_generated WHERE item_id = 'k3q7m2p9x1' ORDER BY key)")" = "at=2026-12-02T00:00:00+00:00 by=process" ]
  [ "$(DB "SELECT group_concat(position || key || '=' || value, ' ') FROM (SELECT * FROM item_verified WHERE item_id = 'k3q7m2p9x1' ORDER BY key)")" = "0at=2026-12-03T00:00:00+00:00 0by=person" ]
  [ "$(DB "SELECT group_concat(key || '=' || value, ' ') FROM (SELECT * FROM item_refs WHERE item_id = 'x9z2w8v7u6' ORDER BY key)")" = "record_id=r1r2r3r4r5 store_id=other0001" ]
  # a kind's own fields in its table (units: state, objective)
  [ "$(DB "SELECT state || ' ' || objective FROM units WHERE id = 'u1a2b3c4d5'")" = "active The first unit" ]
  [ "$(DB "SELECT kind FROM records WHERE id = 'u1a2b3c4d5'")" = unit ]
  # an extension key: x_keys
  [ "$(DB "SELECT key || '=' || value FROM x_keys WHERE record_id = 'k3q7m2p9x1'")" = "x-acme-colour=red" ]
}

@test "fields: built from the tables, as dsm show and list give them; --where on the columns" {
  run dsm show k3q7m2p9x1 --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '.fields | {state, priority, tags, "x-acme-colour"}' <<< "$output")" = '{"state":"ready","priority":"1","tags":["a","b"],"x-acme-colour":"red"}' ]
  # a map and a list of maps: JSON in list's fields (show gives each field as text)
  run dsm ls --json
  [ "$(jq -c '.[] | select(.id == "k3q7m2p9x1") | .fields | {state, priority, tags, generated, verified, "x-acme-colour"}' <<< "$output")" = \
    '{"state":"ready","priority":"1","tags":["a","b"],"generated":{"by":"process","at":"2026-12-02T00:00:00+00:00"},"verified":[{"by":"person","at":"2026-12-03T00:00:00+00:00"}],"x-acme-colour":"red"}' ]
  # a key the record does not have is not in its fields
  [ "$(jq -c '.[] | select(.id == "k3q7m2p9x1") | .fields | has("blocked_by_ids")' <<< "$output")" = false ]
  [ "$(jq -c '.[] | select(.id == "x9z2w8v7u6") | .fields | {blocked_by_ids, needs, refs}' <<< "$output")" = \
    '{"blocked_by_ids":["k3q7m2p9x1","zz99yy88xx"],"needs":["person"],"refs":[{"store_id":"other0001","record_id":"r1r2r3r4r5"}]}' ]
  [ "$(dsm ls --where state=ready --json | jq -r 'map(.id) | join(" ")')" = k3q7m2p9x1 ]
  [ "$(dsm ls --where blocked_by_ids=zz99yy88xx --json | jq -r 'map(.id) | join(" ")')" = x9z2w8v7u6 ]
  [ "$(dsm ls --where blocked_by_ids= --type items --json | jq -r 'map(.id) | join(" ")')" = k3q7m2p9x1 ]
  [ "$(dsm ls --where x-acme-colour=red --json | jq -r 'map(.id) | join(" ")')" = k3q7m2p9x1 ]
  [ "$(dsm ls --where id=u1a2b3c4d5 --json | jq -r 'map(.id) | join(" ")')" = u1a2b3c4d5 ]
  [ "$(dsm ls --keys state,tags --json | jq -c '.[] | select(.id == "k3q7m2p9x1") | .fields')" = '{"state":"ready","tags":["a","b"]}' ]
}

@test "created_at: the front matter's, else the file's first commit; updated_at the last commit that changed it" {
  dsm index >/dev/null
  [ "$(DB "SELECT created_at FROM records WHERE id = 'k3q7m2p9x1'")" = "2026-12-01T09:00:00+00:00" ]
  [ "$(DB "SELECT created_at FROM records WHERE id = 'x9z2w8v7u6'")" = "2026-12-10T10:00:00Z" ]
  [ "$(DB "SELECT updated_at FROM records WHERE id = 'x9z2w8v7u6'")" = "2026-12-10T10:00:00Z" ]
  sed -i.bak 's/^state: draft$/state: ready/' records/x9z2w8v7u6-two.md && rm -f records/*.bak
  GIT_COMMITTER_DATE="2026-12-11T11:00:00+00:00" commit_docs change
  dsm index >/dev/null
  [ "$(DB "SELECT created_at || ' ' || updated_at FROM records WHERE id = 'x9z2w8v7u6'")" = "2026-12-10T10:00:00Z 2026-12-11T11:00:00Z" ]
  # a rebuild makes the same
  dsm index --rebuild >/dev/null
  [ "$(DB "SELECT created_at || ' ' || updated_at FROM records WHERE id = 'x9z2w8v7u6'")" = "2026-12-10T10:00:00Z 2026-12-11T11:00:00Z" ]
  # a change not committed: no last commit, its first kept
  printf '\nMore.\n' >> records/x9z2w8v7u6-two.md
  dsm index >/dev/null
  [ "$(DB "SELECT created_at || ' ' || coalesce(updated_at, '-') FROM records WHERE id = 'x9z2w8v7u6'")" = "2026-12-10T10:00:00Z -" ]
}

@test "a store adds no fields (beret Q13): its fields: refused, the key an x_key; a change of its declarations builds the index again; the tables kept under their hash" {
  dsm index >/dev/null
  printf 'schemas:\n  anfs/item:\n    fields:\n      effort: {type: integer, description: "The effort, in days."}\n  anfs/unit: {}\n' >> store.yml
  sed -i.bak 's/^priority: 1$/priority: 1\neffort: 3/' records/k3q7m2p9x1-build-the-one.md && rm -f records/*.bak
  commit_docs effort
  run dsm index
  [ "$status" -eq 0 ]
  [ "$(DB "SELECT count(*) FROM pragma_table_info('items') WHERE name = 'effort'")" = 0 ]
  [ "$(DB "SELECT count(*) FROM x_keys WHERE key = 'effort'")" = 1 ]
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs/item: fields: a store changes a schema's declarations"*"never its fields"* ]]
  # a change of what it declares over its schemas (validates): the index built again, its tables'
  # spec kept in dsm's cache under the new hash (a read composes nothing): one a set
  yq -i 'del(.schemas["anfs/item"].fields) | .schemas["anfs/item"].validates = {"priority": {"inclusion": [0, 1, 2]}}' store.yml
  commit_docs validates
  n=$(ls "$HOME"/.cache/anfs/tools/dsm/schema-*.json | wc -l | tr -d ' ')
  dsm index >/dev/null
  [ "$(ls "$HOME"/.cache/anfs/tools/dsm/schema-*.json | wc -l | tr -d ' ')" = $(( n + 1 )) ]
}
