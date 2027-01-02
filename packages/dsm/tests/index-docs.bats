#!/usr/bin/env bats
# The index driven by the store's schemas (1o6wghg85q; the person, 2027-01-02): every record of
# every kind the store's schemas declare is in the index (records, its type's table, its kind's),
# whichever tool (or none) writes it, on rebuild and on change; dsm document list reads the index
# alone; dsm index validate (0ny367akjt) compares the index with the files and the schemas, never
# through the loader.
# Run: bats packages/dsm/tests/index-docs.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

IDX() { printf '%s/.cache/anfs/tools/dsm/%s.sqlite3' "$HOME" "$(sed -n "s/^id: *//p" "$HOME/docs/store.yml")"; }
q() { sqlite3 "$(IDX)" "$1"; }

# a schema of acme's: <name> <depends (a YAML list)> <kinds> <its fields' JSON (properties)>
schema() {
  local d="$HOME/acme/schemas/$1"
  mkdir -p "$d"
  printf 'name: %s\nversion: 1.0.0\ndescription: The %s schema.\ndepends: %s\nkinds: %s\n' "$1" "$1" "$2" "$3" > "$d/schema.yml"
  jq -n --arg id "acme/$1" --argjson p "$4" --argjson r "$(printf '%s\n' "$2" | yq -o=json -I0 'map({"$ref": .})')" \
    '{"$id": $id, type: "object", properties: $p, allOf: $r}' > "$d/schema.json"
}

setup() {
  dsm_setup
  dsm_catalog acme acme
  # memo: a kind of the store's own schema, no tool's, a field of its own (topic: its kind's table)
  schema memo "[anfs/document]" "[memo]" '{"topic": {"type": "string", "description": "What it is about."}}'
  git init -q -b main "$HOME/docs"
  file docs/store.yml "id: acme2store\nprefix: acme\nformat: \"5\"\nschemas:\n  anfs/adr: {}\n  anfs/unit: {}\n  acme/memo: {}\n"
  file docs/records/u1a2b3c4d5-alpha.md "---\ntype: document\nkind: unit\nid: u1a2b3c4d5\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  file docs/records/k3q7m2p9x1-falcon.md "---\ntype: item\nid: k3q7m2p9x1\nname: falcon\ntitle: Falcon\nkind: plan\nstate: ready\nunit_id: u1a2b3c4d5\ncreated_at: \"2026-12-01T00:00:00Z\"\n---\n\n# Falcon\n"
  file docs/records/k3q7m2p9x1-falcon.research.md "---\ntype: document\nkind: research\ncreated_at: \"2026-12-02T00:00:00Z\"\ndescription: What was found\n---\n\n# Research: Falcon\n\nSee [the decision](a1b2c3d4e5-first.md).\n"
  file docs/records/a1b2c3d4e5-first.md "---\ntype: document\nkind: adr\nid: a1b2c3d4e5\nname: first\ntitle: \"ADR 0001: The first\"\nstatus: accepted\ncreated_at: \"2026-12-03T00:00:00Z\"\ndecision_makers: [\"Ada, with Grace\"]\n---\n\n# ADR 0001: The first\n"
  file docs/records/n1o2t3e4s5-notes.md "---\ntype: document\nkind: note\nid: n1o2t3e4s5\nname: notes\ntitle: Notes\ncreated_at: \"2026-12-04T00:00:00Z\"\n---\n\n# Notes\n"
  file docs/records/m1e2m3o4x5-memo.md "---\ntype: document\nkind: memo\nid: m1e2m3o4x5\nname: memo\ntitle: A memo\ntopic: the index\ncreated_at: \"2026-12-05T00:00:00Z\"\n---\n\n# A memo\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "a kind no tool keeps (an ADR, a note, a research attachment, a schema of the store's own): in records, its type's table and its kind's" {
  run --separate-stderr dsm index
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  # every record of the schemas' kinds, a row each: the item's, the unit's and the four documents'
  [ "$(q "SELECT kind FROM records ORDER BY kind;" | paste -sd, -)" = "adr,memo,note,plan,research,unit" ]
  [ "$(q "SELECT id FROM records WHERE path = 'records/a1b2c3d4e5-first.md';")" = a1b2c3d4e5 ]
  # an attachment has no id of its own: the index's key is its record's and its part
  [ "$(q "SELECT id FROM records WHERE path = 'records/k3q7m2p9x1-falcon.research.md';")" = k3q7m2p9x1.research ]
  # its type's table and its kind's
  [ "$(q "SELECT id FROM documents ORDER BY id;" | paste -sd, -)" = "a1b2c3d4e5,k3q7m2p9x1.research,m1e2m3o4x5,n1o2t3e4s5,u1a2b3c4d5" ]
  [ "$(q "SELECT status FROM documents WHERE id = 'a1b2c3d4e5';")" = accepted ]
  [ "$(q "SELECT count(*) FROM adrs WHERE id = 'a1b2c3d4e5';")" = 1 ]
  [ "$(q "SELECT topic FROM memos WHERE id = 'm1e2m3o4x5';")" = "the index" ]
  # the documents are still documents (dsm show), and in the docs table too
  run --separate-stderr dsm show a1b2c3d4e5 --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(q "SELECT count(*) FROM docs WHERE kind IS NOT NULL;")" = 4 ]
  # on change: one edited, one added, one removed
  sed -i.bak 's/^topic: the index$/topic: the loader/' records/m1e2m3o4x5-memo.md && rm -f records/m1e2m3o4x5-memo.md.bak
  file docs/records/g1u2i3d4e5-guide.md "---\ntype: document\nkind: guide\nid: g1u2i3d4e5\nname: guide\ntitle: A guide\ncreated_at: \"2026-12-06T00:00:00Z\"\n---\n\n# A guide\n"
  git rm -q records/n1o2t3e4s5-notes.md
  git add -A && git commit -qm change
  dsm index >/dev/null
  [ "$(q "SELECT topic FROM memos WHERE id = 'm1e2m3o4x5';")" = "the loader" ]
  [ "$(q "SELECT kind FROM records ORDER BY kind;" | paste -sd, -)" = "adr,guide,memo,plan,research,unit" ]
  [ "$(q "SELECT count(*) FROM documents WHERE id = 'n1o2t3e4s5';")" = 0 ]
  # rows equal to the files: dsm index validate, every row ok
  run --separate-stderr dsm index validate --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -s -r '[.[] | if type == "array" then .[] else . end | select(.status != "ok")] | length' <<< "$output")" = 0 ]
  [ "$(jq -s -r '[.[] | if type == "array" then .[] else . end | select(.rule == "index.records") | .detail] | .[0]' <<< "$output")" = "6 records of the schemas' kinds, each with its rows" ]
}

@test "dsm document list reads the index alone: no walk, no git log; its rows the same, --front-matter too" {
  dsm index >/dev/null
  run --separate-stderr dsm document list --all --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  local before="$output"
  [ "$(jq -r '[.[].kind] | sort | join(",")' <<< "$output")" = "adr,memo,note,research" ]
  [ "$(jq -r '.[] | select(.kind == "research") | "\(.attached_to) \(.attached_kind) \(.unit_id) \(.date)"' <<< "$output")" = "k3q7m2p9x1 item u1a2b3c4d5 2026-12-02" ]
  [ "$(jq -r '.[] | select(.kind == "adr") | "\(.status) \(.frozen) \(.linked_from | join(","))"' <<< "$output")" = "accepted true records/k3q7m2p9x1-falcon.research.md" ]
  [ "$(jq -r '.[] | select(.kind == "adr") | .updated' <<< "$output")" = "$(git log -1 --format=%cs)" ]
  run --separate-stderr dsm document list --all --front-matter --json
  local fm="$output"
  [ "$(jq -c '.[] | select(.kind == "adr") | .fields.decision_makers' <<< "$output")" = '["Ada, with Grace"]' ]
  # a walk of the files and git's log refused: the same rows (the index is current: git status alone)
  mkdir -p "$BATS_TEST_TMPDIR/nowalk"
  printf '#!/usr/bin/env bash\necho "find: refused" >&2; exit 1\n' > "$BATS_TEST_TMPDIR/nowalk/find"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != log ]] || { echo "git log: refused" >&2; exit 1; }; done\nexec %s "$@"\n' "$(command -v git)" > "$BATS_TEST_TMPDIR/nowalk/git"
  chmod +x "$BATS_TEST_TMPDIR/nowalk/find" "$BATS_TEST_TMPDIR/nowalk/git"
  PATH="$BATS_TEST_TMPDIR/nowalk:$PATH" run --separate-stderr dsm document list --all --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$output" = "$before" ]
  [[ "$stderr" != *refused* ]]
  PATH="$BATS_TEST_TMPDIR/nowalk:$PATH" run --separate-stderr dsm document list --all --front-matter --json
  [ "$output" = "$fm" ]
  [[ "$stderr" != *refused* ]]
  # a stale index is brought current first, as every read's
  file docs/records/g1u2i3d4e5-guide.md "---\ntype: document\nkind: guide\nid: g1u2i3d4e5\nname: guide\ntitle: A guide\ncreated_at: \"2026-12-06T00:00:00Z\"\n---\n\n# A guide\n"
  git add -A && git commit -qm guide
  run --separate-stderr dsm document list --kind guide --json
  [ "$(jq -r '[.[].path] | join(",")' <<< "$output")" = records/g1u2i3d4e5-guide.md ]
}

@test "dsm schema add: the records of its kinds there already are in the index once it is read again" {
  file docs/records/r000000001-old.md "---\ntype: document\nkind: report\nid: r000000001\ntitle: Old\ncreated_at: \"2026-12-01T00:00:00Z\"\n---\n\n# Old\n"
  git add -A && git commit -qm old
  dsm index >/dev/null
  # a kind of no schema of the store's: a document (docs), no record
  [ "$(q "SELECT count(*) FROM records WHERE path = 'records/r000000001-old.md';")" = 0 ]
  [ "$(q "SELECT count(*) FROM docs WHERE path = 'records/r000000001-old.md';")" = 1 ]
  run --separate-stderr dsm schema add acme anfs/report
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  dsm index >/dev/null
  [ "$(q "SELECT kind FROM records WHERE path = 'records/r000000001-old.md';")" = report ]
  [ "$(q "SELECT count(*) FROM reports WHERE id = 'r000000001';")" = 1 ]
  run --separate-stderr dsm index validate
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
}

@test "dsm index validate: a record with no row, a row with no file, a stale blob, a changed schema: each a fail naming dsm index --rebuild; rebuilt, ok" {
  dsm index >/dev/null
  run --separate-stderr dsm index validate
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  # read only: the index as it was
  local sum
  sum=$(shasum "$(IDX)")
  q "DELETE FROM records WHERE path = 'records/a1b2c3d4e5-first.md';
     DELETE FROM memos WHERE id = 'm1e2m3o4x5';
     INSERT INTO records(path, type, kind, id) VALUES ('records/zzzzzzzzzz-gone.md', 'docs', 'note', 'zzzzzzzzzz');
     UPDATE records SET blob_sha = '0000000000000000000000000000000000000000' WHERE path = 'records/n1o2t3e4s5-notes.md';
     UPDATE internal_metadata SET value = replace(value, 'schema acme/memo ', 'schema acme/memo-old ') WHERE key = 'types';"
  sum=$(shasum "$(IDX)")
  run --separate-stderr dsm index validate --json
  [ "$status" -eq 1 ]
  [ "$(shasum "$(IDX)")" = "$sum" ]
  rows=$(jq -s -c '[.[] | if type == "array" then .[] else . end | select(.status == "fail")]' <<< "$output")
  [ "$(jq -r '[.[] | "\(.thing) \(.rule)"] | sort | join(";")' <<< "$rows")" = "acme/memo index.schemas;acme/memo-old index.schemas;records/a1b2c3d4e5-first.md index.records;records/m1e2m3o4x5-memo.md index.records;records/n1o2t3e4s5-notes.md index.blobs;records/zzzzzzzzzz-gone.md index.orphans" ] || { echo "$rows"; false; }
  [ "$(jq -r '[.[].fix] | unique | join(",")' <<< "$rows")" = "dsm index --rebuild" ]
  dsm index --rebuild >/dev/null
  run --separate-stderr dsm index validate
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  # a child store's records are its own (FORMAT.md 1.1): never this index's, never missed
  file docs/team/store.yml "id: acme3child\nprefix: acme\nformat: \"5\"\nschemas:\n  anfs/adr: {}\n"
  file docs/team/records/c1h2i3l4d5-theirs.md "---\ntype: document\nkind: adr\nid: c1h2i3l4d5\nname: theirs\ntitle: \"ADR 0001: Theirs\"\nstatus: proposed\ncreated_at: \"2026-12-07T00:00:00Z\"\n---\n\n# Theirs\n"
  git add -A && git commit -qm child
  dsm index >/dev/null
  [ "$(q "SELECT count(*) FROM records WHERE path LIKE 'team/%';")" = 0 ]
  run --separate-stderr dsm index validate
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  # another schema's index: said, the rest compared all the same
  q "UPDATE internal_metadata SET value = '1' WHERE key = 'schema_version';"
  run --separate-stderr dsm index validate --json
  [ "$status" -eq 1 ]
  [ "$(jq -s -r '[.[] | if type == "array" then .[] else . end | select(.status == "fail") | .rule] | join(",")' <<< "$output")" = index.schema ]
}
