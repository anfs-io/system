#!/usr/bin/env bats
# A store's schemas (beret, 1z8u88k7lm; sage Q11): its store.yml's schemas:, written by dsm schema
# add|remove alone, each one commit of that file; a record of a kind in no schema of the store's
# refused on write and warned of when there; a schema's change builds the index again.
# Run: bats packages/dsm/tests/store-schemas.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

IDX() { printf '%s/.cache/anfs/tools/dsm/%s.sqlite3' "$HOME" "$(sed -n "s/^id: *//p" "$HOME/docs/store.yml")"; }

setup() {
  dsm_setup
  dsm_catalog acme acme
  git init -q -b main "$HOME/docs"
  file docs/store.yml "# the store\nid: acme2store\nprefix: acme\nformat: \"5\"\n# its schemas\nschemas:\n  anfs/unit: {}\n"
  file docs/records/u1a2b3c4d5-alpha.md "---\ntype: document\nkind: unit\nid: u1a2b3c4d5\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "schema add: resolved, sorted into store.yml's schemas: (its comments kept), that file alone committed; again, or the core: said" {
  touch stray.txt
  run --separate-stderr dsm schema add acme anfs/report anfs/adr --item k3q7m2p9x1
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -o=json -I0 '.schemas | keys' store.yml)" = '["anfs/adr","anfs/report","anfs/unit"]' ]
  grep -qxF '# its schemas' store.yml
  [ "$(git log -1 --format=%s)" = "acme: schemas anfs/report anfs/adr added" ]
  git log -1 --format=%B | grep -qxF 'Dsm-Item: k3q7m2p9x1'
  [ "$(git show --name-only --format= HEAD)" = store.yml ]
  [ "$(git status --porcelain)" = "?? stray.txt" ]
  run --separate-stderr dsm schema add acme anfs/report anfs/item
  [ "$status" -eq 0 ]
  [[ "$output$stderr" == *"anfs/report"*"already"* ]]
  [[ "$output$stderr" == *"anfs/item"*"core"* ]]
  [ "$(git rev-list --count HEAD)" -eq 2 ]
  # one no source has: refused, nothing written
  run --separate-stderr dsm schema add acme acme/nothing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/nothing"* ]]
  [ "$(git rev-list --count HEAD)" -eq 2 ]
  # -n: said, nothing written
  run --separate-stderr dsm schema add acme anfs/release -n
  [ "$status" -eq 0 ]
  [ "$(yq -r '.schemas | has("anfs/release")' store.yml)" = false ]
}

@test "the refusal on write: a kind in no schema of the store's refused, naming dsm schema add; one there already warned of, indexed" {
  run --separate-stderr dsm document create --kind report "A report"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"kind report"*"anfs/report"* ]]
  [[ "$stderr" == *"dsm schema add acme anfs/report"* ]]
  # a record there already, of such a kind: kept, indexed, a warning
  file docs/records/r000000001-old.md "---\ntype: document\nkind: report\nid: r000000001\ntitle: Old\ncreated_at: \"2026-12-01T00:00:00Z\"\n---\n\n# Old\n"
  git add -A && git commit -qm old
  run dsm validate
  [[ "$output" == *"records/r000000001-old.md"*$'\tdoc-type\twarn\tkind report: its schema anfs/report'*"dsm schema add acme anfs/report"* ]]
  dsm index >/dev/null
  [ "$(sqlite3 "$(IDX)" "SELECT count(*) FROM docs WHERE path = 'records/r000000001-old.md'")" = 1 ]
}

@test "schema remove: refused while records of its kinds remain (the first ten, the count); else out of store.yml, committed; the core never" {
  dsm schema add acme anfs/report >/dev/null
  for i in 01 02 03 04 05 06 07 08 09 10 11; do
    file "docs/records/r0000000$i-r$i.md" "---\ntype: document\nkind: report\nid: r0000000$i\ntitle: R$i\ncreated_at: \"2026-12-01T00:00:00Z\"\n---\n\n# R$i\n"
  done
  git add -A && git commit -qm reports
  run --separate-stderr dsm schema remove acme anfs/report
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"11 record(s) of its kinds (report) remain: r000000001, "*"r000000010, ..."* ]]
  git rm -q records/r0000000*.md && git commit -qm gone
  run --separate-stderr dsm schema remove acme anfs/report --item k3q7m2p9x1
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -r '.schemas | has("anfs/report")' store.yml)" = false ]
  [ "$(git log -1 --format=%s)" = "acme: schema anfs/report removed" ]
  run --separate-stderr dsm schema remove acme anfs/document
  [ "$status" -eq 64 ]
}

@test "a schema's change: the index built again, the tables it shapes; the same store.yml, the same set" {
  dsm index >/dev/null
  v1=$(sqlite3 "$(IDX)" "SELECT value FROM internal_metadata WHERE key = 'types'")
  # a field added to a schema of the store's (its content hash moves)
  schema_dir="$HOME/acme/schemas/meeting"
  [ "$(sqlite3 "$(IDX)" "SELECT count(*) FROM sqlite_master WHERE name = 'meetings'")" = 0 ]
  run --separate-stderr dsm schema create meeting --source acme/acme
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  jq '.properties.venue = {type: "string", description: "Where."}' "$schema_dir/schema.json" > "$BATS_TEST_TMPDIR/s" && mv "$BATS_TEST_TMPDIR/s" "$schema_dir/schema.json"
  dsm schema add acme acme/meeting >/dev/null
  file docs/records/m000000001-standup.md "---\ntype: document\nkind: meeting\nid: m000000001\ntitle: Standup\nvenue: Room 1\n---\n\n# Standup\n"
  git add -A && git commit -qm meeting
  dsm index >/dev/null
  v2=$(sqlite3 "$(IDX)" "SELECT value FROM internal_metadata WHERE key = 'types'")
  [ "$v1" != "$v2" ]
  # the kind's table, shaped by its schema (a column per field); the document indexed
  [ "$(sqlite3 "$(IDX)" "SELECT count(*) FROM pragma_table_info('meetings') WHERE name = 'venue'")" = 1 ]
  [ "$(sqlite3 "$(IDX)" "SELECT count(*) FROM docs WHERE path = 'records/m000000001-standup.md'")" = 1 ]
  jq '.properties.room = {type: "integer", description: "Its number."}' "$schema_dir/schema.json" > "$BATS_TEST_TMPDIR/s" && mv "$BATS_TEST_TMPDIR/s" "$schema_dir/schema.json"
  dsm index >/dev/null
  v3=$(sqlite3 "$(IDX)" "SELECT value FROM internal_metadata WHERE key = 'types'")
  [ "$v2" != "$v3" ]
  [ "$(sqlite3 "$(IDX)" "SELECT count(*) FROM pragma_table_info('meetings') WHERE name = 'room'")" = 1 ]
}
