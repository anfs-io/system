#!/usr/bin/env bats
# dsm's store layer for the record types it keeps (anfs-rp3dk): dsm record list, show, create,
# update and commit, dsm git branch list, read and written by the types' declarations (a kind's
# store: dsm), never a type's path or field of dsm's own. The fixture is project acme's.
# Run: bats packages/dsm/tests/store-records.bats </dev/null

load helper

rec() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/records/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  rec acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\nblocked_by_ids: [acme-x9z2]\ncreated_at: 2026-12-01\n" "# One\n\n## Tasks\n\n- [x] a\n- [ ] b\n"
  rec acme-x9z2-two "id: acme-x9z2\ntitle: \"Two: quoted\"\nkind: bug\nstate: done\nclosed_at: 2026-12-02\nunit_id: alpha\nneeds: person\nname: heron\n" "**Needs the person:** a key\nand more.\n\n**Decided:** yes.\n"
  file docs/records/acme-k3q7-build-the-one.research.md "---\ntype: document\nkind: research\n---\n\n# R\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
}

@test "record list: every record of the kept types by path; --type, --where; --json's fields, name, markers, tasks, links" {
  run dsm record list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'acme-k3q7\titems\tfalcon\tBuild the one' ]
  [ "${lines[1]}" = $'acme-x9z2\titems\theron\tTwo: quoted' ]
  [ "${lines[2]}" = $'alpha\tunits\t-\tAlpha' ]
  run dsm record list --type unit
  [ "$output" = $'alpha\tunits\t-\tAlpha' ]
  run dsm record list --where state=done,dropped
  [ "$output" = $'acme-x9z2\titems\theron\tTwo: quoted' ]
  run dsm record list --where needs= --type items
  [ "$output" = $'acme-k3q7\titems\tfalcon\tBuild the one' ]
  run dsm record list --type items --json
  [ "$(jf "$output" '.[0] | "\(.name) \(.fields.kind) \(.done_tasks_count)/\(.tasks_count) \(.links.blocked_by_ids | join(","))"')" = "falcon plan 1/2 acme-x9z2" ]
  [ "$(jf "$output" '.[1].markers["Needs the person"] | "\(.line) \(.text)"')" = "13 **Needs the person:** a key and more." ]
  [ "$(jf "$output" '.[1] | has("body")')" = false ]
  run dsm record list --type items --keys text,files --json
  [ "$(jf "$output" '.[0] | "\(.file) \(.text | split("\n")[2]) \(.files | map("\(.file):\(.part):\(.text | split("\n")[1])") | join(","))"')" = "records/acme-k3q7-build-the-one.md id: acme-k3q7 records/acme-k3q7-build-the-one.research.md:research:type: document" ]
  run dsm record list --type items --keys text
  [ "$status" -eq 64 ]
  run dsm record list --type items --keys state,body --json
  [ "$(jf "$output" '.[0] | "\(.fields | keys | join(",")) \(.body | split("\n")[0])"')" = "state # One" ]
}

@test "record list --sql: a tool's SQL over the index, current first, read-only and safe; its params; US-separated" {
  printf '%s\n' "SELECT id, front_matter ->> '\$.state' FROM records WHERE type = 'items' ORDER BY path;" > "$BATS_TEST_TMPDIR/q.sql"
  run dsm record list --sql "$BATS_TEST_TMPDIR/q.sql"
  [ "$status" -eq 0 ]
  [ "$output" = "acme-k3q7"$'\x1f'"ready"$'\n'"acme-x9z2"$'\x1f'"done" ]
  # stdin; the store's params; a value's control characters as they are
  run dsm record list --sql - <<< "SELECT key, value FROM dsm_params ORDER BY key; SELECT 'a' || char(30) || 'b';"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "source"$'\x1f'"$HOME/docs/" ]
  [ "${lines[1]}" = "store"$'\x1f'"acme" ]
  [ "${lines[2]}" = "url"$'\x1f' ]
  [ "${lines[3]}" = "a"$'\x1e'"b" ]
  # the index current first: a record added since is there, an edit not committed too (what the
  # same SQL printed is kept for the index's generation alone)
  run dsm record list --sql - <<< "SELECT count(*) FROM records WHERE type = 'items';"
  [ "$output" = 2 ]
  run dsm record list --sql - <<< "SELECT count(*) FROM records WHERE type = 'items';"
  [ "$output" = 2 ]
  sed -i.bak 's/^title: Build the one$/title: Built/' records/acme-k3q7-build-the-one.md && rm records/acme-k3q7-build-the-one.md.bak
  run dsm record list --sql - <<< "SELECT front_matter ->> '\$.title' FROM records WHERE id = 'acme-k3q7';"
  [ "$output" = Built ]
  git checkout -q -- records/acme-k3q7-build-the-one.md
  run dsm record list --sql - <<< "SELECT front_matter ->> '\$.title' FROM records WHERE id = 'acme-k3q7';"
  [ "$output" = "Build the one" ]
  rec acme-p5w1-three "id: acme-p5w1\ntitle: Three\nkind: task\nstate: draft\n"
  git add -A && git commit -qm three
  run dsm record list --sql - <<< "SELECT count(*) FROM records WHERE type = 'items';"
  [ "$output" = 3 ]
  # read-only, safe: no write to the index, no file read, no ATTACH, no dot command outside
  run dsm record list --sql - <<< "DELETE FROM records;"
  [ "$status" -eq 1 ]
  run dsm record list --sql - <<< "SELECT count(*) FROM records WHERE type = 'items';"
  [ "$output" = 3 ]
  run dsm record list --sql - <<< "SELECT readfile('/etc/hosts');"
  [ "$status" -eq 1 ]
  run dsm record list --sql - <<< ".shell echo leaked > $BATS_TEST_TMPDIR/leak"
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/leak" ]
  run dsm record list --sql - <<< "ATTACH '$BATS_TEST_TMPDIR/x.db' AS x;"
  [ "$status" -eq 1 ]
  # temp tables are the SQL's own
  run dsm record list --sql - <<< "CREATE TEMP TABLE t(a); INSERT INTO t VALUES (7); SELECT a FROM t;"
  [ "$output" = 7 ]
  run dsm record list --sql - --type items <<< "SELECT 1;"
  [ "$status" -eq 64 ]
  run dsm record list --sql "$BATS_TEST_TMPDIR/none.sql"
  [ "$status" -eq 64 ]
}

@test "record list --at: as a commit held them; --keys git: the commits and branches naming each" {
  git -C "$HOME/docs" commit -q --allow-empty -m "work" -m "Dsm-Item: acme-k3q7"
  run dsm record list --at HEAD~1 --type items --json
  [ "$(jf "$output" 'map(.id) | join(" ")')" = "acme-k3q7 acme-x9z2" ]
  rm records/acme-x9z2-two.md
  run dsm record list --at HEAD --type items --json
  [ "$(jf "$output" 'map(.id) | join(" ")')" = "acme-k3q7 acme-x9z2" ]
  git -C "$HOME/docs" checkout -q -- records
  # the commits of the store's repos (not its own) naming each, the branches naming it
  repo code
  git -C "$HOME/code" commit -q --allow-empty -m "work" -m "Dsm-Item: acme-k3q7"
  git -C "$HOME/code" commit -q --allow-empty -m "a part" -m "Dsm-Item: acme-k3q7#tasks"
  git -C "$HOME/code" branch acme-x9z2-fix
  project acme "source: {type: docs, path: ~/docs}\nrepos:\n  - ~/code\nprefix: acme\n"
  run dsm record list --type items --keys git,state --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].git.commits | map("\(.repo) \(.sha | length) \(.merged) \(.subject) \(.ref)") | join(",")')" = "code 7 true a part acme-k3q7#tasks,code 7 true work acme-k3q7" ]
  [ "$(jf "$output" '.[1].git.branches | join(",")')" = "code:acme-x9z2-fix" ]
  [ "$(jf "$output" '.[1].fields | keys | join(",")')" = state ]
}

@test "record list --keys git: a source link's commits count, found by wsm ls's sources (with repo ls's rows or without: anfs-pdmzq)" {
  repo sources/code
  git -C "$HOME/sources/code" commit -q --allow-empty -m "work" -m "Dsm-Item: acme-k3q7"
  project acme "source: {type: docs, path: ~/docs}\nrepos:\n  - ~/sources/code\nprefix: acme\n"
  # the source linked into its space (~: its entry's path, sources-code), as wsm links source: entries
  ln -s "$HOME/sources/code" "$HOME/sources-code"
  run dsm record list --type items --keys git --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].git.commits | map("\(.repo) \(.subject) \(.ref)") | join(",")')" = "code work acme-k3q7" ]
  run dsm store show --json
  [ "$(jf "$output" '.repos | map("\(.id) \(.path)") | join(",")')" = "acme/sources-code $HOME/sources-code" ]
  # repo ls's source rows not read: wsm ls's sources alone
  touch "$STUB/repo-no-sources"
  run wsm repo list --json
  [ "$(jf "$output" 'map(select(.source != null)) | length')" = 0 ]
  run wsm ls --json
  [ "$(jf "$output" '[.[] | .sources // {} | to_entries[] | "\(.key) \(.value.status)"] | join(",")')" = "sources-code ok" ]
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  run dsm record list --type items --keys git --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].git.commits | map("\(.repo) \(.subject) \(.ref)") | join(",")')" = "code work acme-k3q7" ]
  run dsm store show --json
  [ "$(jf "$output" '.repos | map("\(.id) \(.path)") | join(",")')" = "acme/sources-code $HOME/sources-code" ]
  # not linked in yet: the source's own clone
  rm "$HOME/sources-code"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  run dsm record list --type items --keys git --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].git.commits | map("\(.repo) \(.subject) \(.ref)") | join(",")')" = "code work acme-k3q7" ]
  run dsm store show --json
  [ "$(jf "$output" '.repos | map("\(.id) \(.path)") | join(",")')" = "acme/sources-code $HOME/sources/code" ]
}

@test "the store's version: dsm index --json's and record show's, dsm count's; it moves with the store and its repos' branches" {
  run dsm index --json
  [ "$status" -eq 0 ]
  v=$(jf "$output" .result.version)
  [[ "$v" == "$(git -C "$HOME/docs" rev-parse HEAD):"* ]]
  [ "$(jf "$output" .result.source)" = "$HOME/docs" ]
  run dsm record show acme-k3q7 --json
  [ "$(jf "$output" .version)" = "$v" ]
  run dsm count --store acme/docs --limit 0 --json
  [ "$(jf "$output" '.[0].version')" = "$v" ]
  # a change in the work tree moves it, and so does a repo's branch
  printf 'more\n' >> records/acme-k3q7-build-the-one.md
  run dsm index --json
  v2=$(jf "$output" .result.version)
  [ "$v2" != "$v" ]
  repo code
  project acme "source: {type: docs, path: ~/docs}\nrepos:\n  - ~/code\nprefix: acme\n"
  run dsm index --json
  v3=$(jf "$output" .result.version)
  git -C "$HOME/code" branch acme-k3q7-more
  run dsm index --json
  [ "$(jf "$output" .result.version)" != "$v3" ]
}

@test "record show: by id, name, path; an attachment's path its document; its fields, files, body; --text" {
  run dsm record show falcon --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.id) \(.type) \(.name) \(.fields.state) \(.files | join(","))"')" = "acme-k3q7 items falcon ready acme-k3q7-build-the-one.research.md" ]
  [ "$(jf "$output" '.sections.tasks')" = $'- [x] a\n- [ ] b' ]
  run dsm record show records/acme-x9z2-two.md --json
  [ "$(jf "$output" .id)" = acme-x9z2 ]
  # an attachment's path: the document it is, attached to its record
  run dsm record show records/acme-k3q7-build-the-one.research.md --json
  [ "$(jf "$output" '"\(.type) \(.kind) \(.attached_to)"')" = "document research acme-k3q7" ]
  run dsm record show alpha --text
  [ "${lines[1]}" = "type: unit" ]
  run dsm record show nothing
  [ "$status" -eq 66 ]
}

@test "record create: placed by the type, its id and name given, generated: for an agent; a held name 73" {
  _DSM_ID_TRY=n3w1n3w1n3 _DSM_ALIAS_TRY="falcon otter" ANFS_ACTOR=agent-x run dsm record create --type items --from - --json <<'DOC'
---
type: item
title: "A new: one"
kind: idea
state: draft
name: ""
created_at: 2026-12-26
---

# A new: one
DOC
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result | "\(.id) \(.name) \(.path | sub(".*/docs/"; ""))"')" = "n3w1n3w1n3 otter records/n3w1n3w1n3-a-new-one.md" ]
  run cat records/n3w1n3w1n3-a-new-one.md
  [ "${lines[1]}" = "type: item" ]
  [ "${lines[2]}" = "id: n3w1n3w1n3" ]
  [ "${lines[6]}" = "name: otter" ]
  [[ "${lines[8]}" == "generated: {by: agent-x, at: "* ]]
  # a word a holding record has, given: refused
  run dsm record create --type items --from - <<'DOC'
---
type: item
title: Three
state: draft
name: falcon
---
DOC
  [ "$status" -eq 73 ]
  # a unit: the engine's id, --name its name, its file records/<id>-<name>.md (thistle, anfs-mdzl4)
  run dsm record create --type unit --name beta --from - --commit -m "beta: new" --json <<'DOC'
---
objective: The second
---
DOC
  [ "$status" -eq 0 ]
  uid=$(jf "$output" '.result.id')
  [[ "$uid" =~ ^[0-9a-z]{10}$ ]]
  [ "$(jf "$output" '.result.path | sub(".*/docs/"; "")')" = "records/$uid-beta.md" ]
  [ "$(git log -1 --format="%(trailers:key=Dsm-Item,valueonly)" | head -1)" = "$uid" ]
  # a kind of Quire's document type: its type and kind as Quire has them (cove, anfs-cfjg3)
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind, .name, .objective]' "records/$uid-beta.md")" = '["document","unit","beta","The second"]' ]
  run dsm record create --type units --name gamma objective=Third --json
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind]' records/*-gamma.md)" = '["document","unit"]' ]
  run dsm record create --type units --name delta --from - --json <<'DOC'
---
type: document
kind: unit
objective: The fourth
---
DOC
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind]' records/*-delta.md)" = '["document","unit"]' ]
  run dsm record create --type units --name eps --from - <<'DOC'
---
type: document
kind: adr
---
DOC
  [ "$status" -eq 65 ]
  # written before Quire 3 (type: unit): refused, its type Quire's
  run dsm record create --type units --name eps --from - <<'DOC'
---
type: unit
---
DOC
  [ "$status" -eq 65 ]
  [[ "$output" == *"a unit is type: document, kind: unit"* ]]
  run dsm record create --type units --name eps kind=adr
  [ "$status" -eq 64 ]
  # an item is Quire's item type: no kind of the document's
  run dsm record create --type items title=Plain kind=task state=draft --json
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind]' "$(jf "$output" .result.path)")" = '["item","task"]' ]
}

@test "record update: keys set and taken out, the body or the text replaced, --if stale 75; commit: several in one" {
  run dsm record update acme-k3q7 state=done closed_at=2026-12-26T10:00:00+00:00 blocked_by_ids= --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result.changed')" = true ]
  grep -q '^state: done$' records/acme-k3q7-build-the-one.md
  grep -q '^closed_at: "2026-12-26T10:00:00+00:00"$' records/acme-k3q7-build-the-one.md
  ! grep -q '^blocked_by_ids:' records/acme-k3q7-build-the-one.md
  # made active again, its word held by none: kept; the done one's word, now held: a new one
  _DSM_ALIAS_TRY=otter run dsm record update acme-x9z2 state=ready --json
  [ "$(jf "$output" .result.name)" = heron ]
  printf 'New body\n' | dsm record update alpha --body-from -
  [ "$(tail -1 records/alpha.md)" = "New body" ]
  run dsm record update alpha --if 0000000 state=paused
  [ "$status" -eq 75 ]
  run dsm record commit acme-k3q7 alpha acme-x9z2 -m "three at once" --json
  [ "$status" -eq 0 ]
  [ "$(git log -1 --format=%s)" = "three at once" ]
  [ "$(git log -1 --format=%B | grep -c '^Dsm-Item:')" -eq 3 ]
  [ -z "$(git status --porcelain -- items units)" ]
}

@test "record update title=: its file renamed by its type's place (records/{id}-{slug}.md), the old path's deletion committed with it" {
  run dsm record update acme-k3q7 'title="Build the first one"' --commit -m retitled --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result | "\(.path | sub(".*/docs/"; "")) \(.moved_from)"')" = \
    "records/acme-k3q7-build-the-first-one.md records/acme-k3q7-build-the-one.md" ]
  [ ! -e records/acme-k3q7-build-the-one.md ]
  grep -q '^title: "Build the first one"$' records/acme-k3q7-build-the-first-one.md
  [[ "$(git show --format= --name-status -M HEAD)" == R*"records/acme-k3q7-build-the-one.md"*"records/acme-k3q7-build-the-first-one.md"* ]]
  [ -z "$(git status --porcelain -- items)" ]
  run dsm record show acme-k3q7 --json
  [ "$(jf "$output" '.path | sub(".*/docs/"; "")')" = records/acme-k3q7-build-the-first-one.md ]
  # another key changed: the name stays; a file there already: refused (73), nothing moved
  run dsm record update acme-k3q7 state=draft --json
  [ "$(jf "$output" '.result.moved_from')" = null ]
  file docs/records/acme-x9z2-taken.md "x\n"
  run dsm record update acme-x9z2 title=Taken
  [ "$status" -eq 73 ]
  [ -e records/acme-x9z2-two.md ]
}

@test "record create KEY=VALUE --body-from: the engine writes the front matter (type: first, the order given) and the body (zinc)" {
  _DSM_ID_TRY=v4luv4luv4 _DSM_ALIAS_TRY=otter run dsm record create --type items title='"A new: one"' kind=idea state=draft \
    'blocked_by_ids=["acme-k3q7"]' 'name=""' created_at=2026-12-26T10:00:00+00:00 --body-from - --json <<'DOC'

# A new: one

Its text.
DOC
  [ "$status" -eq 0 ]
  f=records/v4luv4luv4-a-new-one.md
  [ "$(jf "$output" '.result | "\(.id) \(.name) \(.path | sub(".*/docs/"; ""))"')" = "v4luv4luv4 otter $f" ]
  [ "$(sed -n '1,10p' "$f")" = '---
type: item
id: v4luv4luv4
title: "A new: one"
kind: idea
state: draft
blocked_by_ids: [acme-k3q7]
name: otter
created_at: "2026-12-26T10:00:00+00:00"
---' ]
  [ "$(sed -n '11,$p' "$f")" = '
# A new: one

Its text.' ]
  # type: is the engine's; a value not YAML, refused (65), nothing written
  run dsm record create --type items type=unit title=X
  [ "$status" -eq 64 ]
  run dsm record create --type items title=X 'tags=[a, b'
  [ "$status" -eq 65 ]
  [[ "$output" == *"tags: [a, b: not a YAML value"* ]]
  [ "$(ls records | wc -l | tr -d ' ')" -eq 5 ]
}

@test "record update: a list and a map are values, written in one form: a reference's map {store_id, record_id}, never text (zinc)" {
  f=records/acme-k3q7-build-the-one.md
  run dsm record update acme-k3q7 'refs=[{"record_id":"rws-b1b1","store_id":"j5ftceiysh"},"j5ftceiysh:rws-x1y2"]' \
    'tags=["area/x","deferred"]' "note='a: b'" 'verified=[{"by":"human:rob","at":"2026-12-30T10:00:00+08:00"}]' priority=1
  [ "$status" -eq 0 ]
  grep -qx 'refs: \[{store_id: j5ftceiysh, record_id: rws-b1b1}, j5ftceiysh:rws-x1y2\]' "$f"
  grep -qx 'tags: \[area/x, deferred\]' "$f"
  grep -qx 'note: "a: b"' "$f"
  grep -qx 'verified: \[{by: human:rob, at: "2026-12-30T10:00:00+08:00"}\]' "$f"
  grep -qx 'priority: 1' "$f"
  # YAML that is not JSON is read the same; its value the map
  run dsm record update acme-k3q7 'refs=[{record_id: rws-b1b1, store_id: j5ftceiysh}]'
  [ "$status" -eq 0 ]
  grep -qx 'refs: \[{store_id: j5ftceiysh, record_id: rws-b1b1}\]' "$f"
  [ "$(yq --front-matter=extract -o=json -I0 .refs "$f")" = '[{"store_id":"j5ftceiysh","record_id":"rws-b1b1"}]' ]
  run dsm record update acme-k3q7 'refs={store_id: x'
  [ "$status" -eq 65 ]
  grep -qx 'refs: \[{store_id: j5ftceiysh, record_id: rws-b1b1}\]' "$f"
}

@test "record update --from: a text larger than a pipe's buffer is read whole (anfs-livyz)" {
  f=records/acme-k3q7-build-the-one.md
  { sed 's/^state: ready$/state: done/' "$f"; for i in $(seq 1 2000); do printf 'A line of the plan, number %d, long enough to fill the buffer up.\n' "$i"; done; } > "$BATS_TEST_TMPDIR/big.md"
  [ "$(wc -c < "$BATS_TEST_TMPDIR/big.md")" -gt 131072 ]
  run dsm record update acme-k3q7 --from - < "$BATS_TEST_TMPDIR/big.md"
  [ "$status" -eq 0 ]
  grep -q '^state: done$' "$f"
  [ "$(tail -1 "$f")" = "A line of the plan, number 2000, long enough to fill the buffer up." ]
}

@test "git branch list: the repos' branches and the ids their names and unmerged commits name" {
  repo code
  git -C "$HOME/code" checkout -q -b acme-k3q7-work
  git -C "$HOME/code" commit -q --allow-empty -m "w" -m "Dsm-Item: acme-x9z2"
  git -C "$HOME/code" checkout -q main
  project acme "source: {type: docs, path: ~/docs}\nrepos:\n  - ~/code\nprefix: acme\n"
  run dsm git branch list --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | "\(.repository) \(.branch) \(.records | join(",")) \(.unmerged | join(","))"')" = "code acme-k3q7-work acme-k3q7 acme-x9z2" ]
  run dsm git branch list acme-x9z2
  [ "${#lines[@]}" -eq 1 ]
}

@test "record resolve: where each reference is, its type the kind's name; --at's files from its tree (record list --keys text,files)" {
  run dsm record resolve acme-k3q7 alpha acme-zzzz --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | "\(.ref):\(.status):\(.type // "-"):\(.own)"] | join(" ")')" = "acme-k3q7:found:items:true alpha:found:units:true acme-zzzz:missing:-:false" ]
  run dsm record resolve acme-x9z2 --json
  [ "$(jf "$output" '.[0].fields.state')" = done ]
  # --at: a record's files and text as the commit held them
  first=$(git rev-parse HEAD)
  printf '\nLater.\n' >> records/acme-k3q7-build-the-one.research.md
  printf '\nLater.\n' >> records/acme-k3q7-build-the-one.md
  git commit -qam later
  run dsm record list --type items --keys text,files --at "$first" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | "\(.path) \(.text | test("Later")) \(.files | map("\(.file):\(.text | test("Later"))") | join(","))"')" = "$HOME/docs/records/acme-k3q7-build-the-one.md false records/acme-k3q7-build-the-one.research.md:false" ]
}

@test "record update: an x- key (OKF's extension) is kept where it is, its value as written (spigot Q13)" {
  sed -i.bak 's/^created_at: 2026-12-01$/created_at: 2026-12-01\nx-okf-source: "somewhere: else"\nx-okf-tags: [a, b]/' records/acme-k3q7-build-the-one.md && rm records/*.bak
  git commit -qam x
  run dsm record update acme-k3q7 state=done priority=1 --json
  [ "$status" -eq 0 ]
  grep -qx 'x-okf-source: "somewhere: else"' records/acme-k3q7-build-the-one.md
  grep -qx 'x-okf-tags: \[a, b\]' records/acme-k3q7-build-the-one.md
  grep -qx 'state: done' records/acme-k3q7-build-the-one.md
  grep -qx 'priority: 1' records/acme-k3q7-build-the-one.md
}
