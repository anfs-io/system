#!/usr/bin/env bats
# The commands other tools call instead of touching the store's files (anfs-860hm: one tool keeps
# each kind): create --body --alias --field --commit (an item a tool files), log create (a line in an item's
# log), an alias found (alias:, report:), store show --path (the store a file is in), doc create --from
# (rsm's, vrm's and cxm's documents written whole), doc create -n (where it would write: rsm's report's
# path before it is written), list --at (the items at a past commit: rsm's claims) and needs_at (the
# Needs the person line), doc list --front-matter (each document's whole: rsm's reports), store show
# with no store (the current directory's), store path (a store by its name or a space; cd's: core's
# cd.bats), and git history ls (core's git group, dsm's own: a
# window's commits, their trailers read: rsm's evidence; items, several; a Dsm-Item: above a
# blank line, and --trailer: anfs-860hm, anfs-0iq1y), git history show and git check commit-msg,
# and section (wsm create's: the dsm: block of a new space.yml, anfs-98gdy).
# The fixture is write.bats's: project acme, its source ~/docs, its code ~/code.
# Run: bats packages/dsm/tests/item-commands.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\ncreated_at: 2026-12-01\n" "# One\n\n## Spec\n\nIt.\n\n**Needs the person:** a key.\n"
  item acme-r3p0-a-report "id: acme-r3p0\ntitle: A report\nkind: bug\nstate: ready\nname: heron\ncreated_at: 2026-12-01\n" "# A report\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm document render >/dev/null
  git add -A && git commit -qm init
}

last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

@test "create --body --name --field --commit: its text, name and fields; one commit with the trailer and the unit's list; a name another item has is refused" {
  printf 'Filed by a tool.\n\n### What happened\n\nIt broke.\n' > "$BATS_TEST_TMPDIR/body.md"
  ANFS_ACTOR=process:anfs-bug _DSM_ALIAS_TRY=osprey run dsm item create --json --kind bug --state ready --unit alpha --name kestrel \
    --field priority=1 --field tags=a,b --field created_at=2026-12-14T09:00:00+00:00 --body - --commit --trailer "Generated-By: a test" \
    'ppm: it broke, "quoted"' < "$BATS_TEST_TMPDIR/body.md"
  [ "$status" -eq 0 ]
  id=$(jf "$output" .result.id) f=$(jf "$output" .result.path)
  [[ "$id" =~ ^[0-9a-z]{10}$ ]]
  [ -n "$(jf "$output" .result.commit)" ]
  [ "$(yq --front-matter=extract -o json -I0 '[.kind, .state, .unit_id, .priority, .tags, .name, .created_at, .generated.by]' "$f")" = \
    '["bug","ready","alpha",1,["a","b"],"kestrel","2026-12-14T09:00:00+00:00","process"]' ]
  [ "$(sed -n '/^---$/,/^---$/!p' "$f")" = "$(printf '\n# ppm: it broke, "quoted"\n\nFiled by a tool.\n\n### What happened\n\nIt broke.')" ]
  # one commit: the item and its unit's list, the trailers
  [ "$(last_files)" = "$(printf '%s\n' "${f#"$HOME/docs/"}" records/alpha.md | sort | tr '\n' ' ')" ]
  [[ "$(last_msg)" == *"Dsm-Item: $id"*"Generated-By: a test"* ]]
  [ -z "$(git status --porcelain)" ]
  run dsm validate
  [ "$status" -eq 0 ]
  # found by its name (the one given: none generated)
  [ "$(dsm item show kestrel --json | jq -r '"\(.id) \(.name)"')" = "$id kestrel" ]
  [ "$(dsm item list --name=kestrel --json | jq -r '.[].id')" = "$id" ]
  # the name again (a retry): refused, naming the item; nothing written
  run dsm item create --kind bug --name kestrel 'Again'
  [ "$status" -eq 73 ]
  [[ "$output" == *"$id has it already"* ]]
  [ -z "$(git status --porcelain)" ]
  # what it takes: a field of its own option, a bad value, front matter in the body
  run dsm item create --field state=done x
  [ "$status" -eq 64 ]
  run dsm item create --field priority=7 x
  [ "$status" -eq 64 ]
  run dsm item create --field created_at=2026-12-14 x
  [ "$status" -eq 64 ]
  run dsm item create --field assignee=me x
  [ "$status" -eq 64 ]
  run dsm item create --body - x <<< $'---\ntype: item\n---\n'
  [ "$status" -eq 64 ]
  run dsm item create -m subject x
  [ "$status" -eq 64 ]
}

@test "log: a line under today's entry, --more under it; a line the log has already changes nothing; one commit" {
  run dsm item log create acme-k3q7 'r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)' --more - <<< $'The failing test:\n\n  bats x'
  [ "$status" -eq 0 ]
  f=records/acme-k3q7-build-the-one.md
  [ "$(sed -n '/^## Log$/,$p' "$f")" = "$(printf '## Log\n\n### 2026-12-15\n\n- r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)\n  The failing test:\n\n    bats x')" ]
  [ "$(last_files)" = "records/acme-k3q7-build-the-one.md " ]
  [[ "$(last_msg)" == "acme-k3q7: log: r-20261201-1: fixed"*"Dsm-Item: acme-k3q7" ]]
  head=$(git rev-parse HEAD)
  run dsm item log create acme-k3q7 -- '- r-20261201-1: fixed in anfs/kernel 1a2b3c4 (2026-12-15)'
  [ "$status" -eq 0 ]
  [[ "$output" == *"has the line already"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
  # a second line the same day: under the same entry
  run dsm item log create acme-k3q7 'another' --no-commit
  [ "$(sed -n '/^### 2026-12-15$/,$p' "$f" | grep -c '^- ')" -eq 2 ]
  [ "$(git rev-parse HEAD)" = "$head" ]
  run dsm item log create acme-zzzz 'x'
  [ "$status" -eq 66 ]
  run dsm item log create acme-k3q7
  [ "$status" -eq 64 ]
  run dsm validate
  [ "$status" -eq 0 ]
  # the log is a noun of its own, the item its first argument (anfs-gptfs Q36): dsm.item.log.create
  [ "$(dsm __schema | jq -r '.methods[] | select(.name | test("log")) | .name')" = dsm.item.log.create ]
  [ "$(dsm __schema | jq -c '.methods[] | select(.name == "dsm.item.log.create") | [.params[].name] | map(select(. == "item" or . == "text"))')" = '["item","text"]' ]
}

@test "list --at, list --kind unit --at: the items and units as a past commit held them, from its files; no progress; each path the store's" {
  first=$(git rev-parse HEAD)
  dsm item update acme-k3q7 state=done --note x >/dev/null
  dsm item create --kind task --commit 'Later' >/dev/null
  run dsm item list --at "$first" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .id + ":" + .state] | sort | join(",")')" = "acme-k3q7:ready,acme-r3p0:ready" ]
  [ "$(jf "$output" '.[] | select(.id == "acme-k3q7") | .needs_line')" = "**Needs the person:** a key." ]
  [ "$(jf "$output" '.[] | select(.id == "acme-k3q7") | .path')" = "$HOME/docs/records/acme-k3q7-build-the-one.md" ]
  [ "$(jf "$output" '[.[].progress] | unique | join(",")')" = "" ]
  [ "$(dsm item list --json | jq -r '.[] | select(.id == "acme-k3q7") | .state')" = done ]
  # the units then: alpha's counts as its items were
  file docs/records/beta.md "---\ntype: document\nkind: unit\nid: beta\nobjective: Later\nstate: active\n---\n\n# Beta\n"
  git add records/beta.md && git commit -qm beta
  [ "$(dsm document list --kind unit --at "$first" --json | jq -c '[.[] | [.id, .open, .done]]')" = '[["alpha","1","0"]]' ]
  [ "$(dsm document list --kind unit --at "$first" --json | jq -r '.[0].path')" = "$HOME/docs/records/alpha.md" ]
  [ "$(dsm document list --kind unit --json | jq -r '[.[].id] | join(",")')" = "alpha,beta" ]
  run dsm item list --at nosuchrev
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$XDG_CACHE_HOME/anfs/tools/dsm/tmp")" ]
}

@test "list --kind unit (cove): a unit's rows, its own columns; show <unit> the whole; the per-type commands gone" {
  item acme-d0n3-old "id: acme-d0n3\ntitle: Old\nkind: idea\nstate: done\nunit_id: alpha\n"
  git add -A && git commit -qm old
  run dsm document list --kind unit --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '.[] | select(.id == "alpha") | [.id, .state, .items, .open, .done, .objective, .kind]' <<< "$output")" = \
    '["alpha","active","2","1","1","The first unit","unit"]' ]
  # Quire's unit's columns, then its other fields, then wim's (trinket, anfs-y3nnh)
  [ "$(jq -c '.[0] | keys_unsorted' <<< "$output")" = '["id","state","items","open","done","objective","type","kind","name","title","description","created_at","generated","verified","tags","refs","path","url"]' ]
  run dsm document list --kind unit
  [ "${lines[0]}" = $'alpha\tactive\t2\t1\t1\tThe first unit' ]
  # a filter of a key a unit's rows lack, a flag of the items': usage
  run --separate-stderr dsm document list --kind unit --epic_id x
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"epic_id"* ]]
  run --separate-stderr dsm document list --kind unit --unblocked
  [ "$status" -eq 64 ]
  # kinds of two types, or two of the document's: usage
  run --separate-stderr dsm document list --kind unit,plan
  [ "$status" -eq 64 ]
  run --separate-stderr dsm document list --kind unit,feature
  [ "$status" -eq 64 ]
  # a document kind of dsm's: said so
  run --separate-stderr dsm item list --kind adr
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"dsm document list --kind adr"* ]]
  # --unit: an item's unit_id
  [ "$(dsm item list --unit alpha --json | jq -r '[.[].id] | sort | join(",")')" = "acme-d0n3,acme-k3q7" ]
  run dsm item show alpha --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.kind, .state, (.items | length)] | join(" ")' <<< "$output")" = "unit active 2" ]
  for c in "unit list" "unit show alpha" "feature list" "item-type show" "promote acme-k3q7" "verify acme-k3q7"; do
    # shellcheck disable=SC2086
    run --separate-stderr dsm $c
    [ "$status" -eq 64 ] || { echo "$c: $status"; false; }
  done
  # one list method, kept by the store's version; no per-type methods
  [ "$(dsm __schema | jq -r '[.methods[].name | select(test("unit|feature|decision|promote|verify|item_type|type\\.show"))] | join(",")')" = dsm.decision.list,dsm.unit.validate ]
  # the documents' rows' kinds, each one's keys (x-anfs-kinds: the SDK's models read each kind's);
  # the items' rows one kind, no document's keys
  local rows
  rows=$(dsm __schema | jq -c '.methods[] | select(.name == "dsm.document.list") | .result.schema.anyOf[0].items')
  [ "$(jq -c '.["x-anfs-kinds"] | keys' <<< "$rows")" = '["decision","feature","record","unit"]' ]
  [ "$(jq -c '.["x-anfs-kinds"].unit' <<< "$rows")" = '["id","state","items","open","done","objective","type","kind","name","title","description","created_at","generated","verified","tags","refs","path","url"]' ]
  [ "$(jq -r '.properties | has("item_id") and has("unit_id") and has("superseded_by")' <<< "$rows")" = true ]
  rows=$(dsm __schema | jq -c '.methods[] | select(.name == "dsm.item.list") | .result.schema.anyOf[0].items')
  [ "$(jq -r '.properties | has("unit_id") and (has("superseded_by") | not)' <<< "$rows")" = true ]
}

@test "needs_at: the Needs the person line's number in the item's file, from the index and --at" {
  [ "$(dsm item list --json | jq -c '[.[] | {id, needs_at}] | sort_by(.id)')" = '[{"id":"acme-k3q7","needs_at":18},{"id":"acme-r3p0","needs_at":null}]' ]
  [ "$(dsm item list --at HEAD --json | jq -r '.[] | select(.id == "acme-k3q7") | .needs_at')" = 18 ]
  [ "$(dsm item show acme-k3q7 --json | jq -r .needs_at)" = 18 ]
  [ "$(sed -n 18p records/acme-k3q7-build-the-one.md)" = "**Needs the person:** a key." ]
}


@test "completion (anfs-glxb9 Q8): a ref is a record, an item an item (by id or name), a unit a unit: dsm's own" {
  run dsm __complete show ""
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | LC_ALL=C sort | paste -sd, -)" = "acme-k3q7,acme-r3p0,alpha,falcon,heron" ]
  run dsm __complete item log create ""
  [ "$(printf '%s\n' "$output" | LC_ALL=C sort | paste -sd, -)" = "acme-k3q7,acme-r3p0,falcon,heron" ]
  run dsm __complete item create --unit ""
  [ "$output" = alpha ]
}
