#!/usr/bin/env bats
# An item's name (FORMAT.md 2.4, anfs-w6ker, anfs-gzh5w, anfs-wzp7s): the word an active item is
# given (wim create, from a catalog's row too), one item's for ever, open or closed, never reused
# (two words joined by -, then three, once the list is spent); taken wherever an id is (show,
# update, log, ask: the one item that has it); shown in list (NAME), show and --json; set by update
# name=; a closed item made active again keeps its word (one with none is given one); the name rows
# of dsm validate (ids and names are dsm's store layer's, by the kind's alias:).
# The fixture: project acme, its source ~/docs (format 5), its code ~/code.
# Run: bats packages/wim/tests/names.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/store.yml 'prefix: acme\nformat: "5"\n'
  file docs/records/u000000001-alpha.md "---\ntype: document\nkind: unit\nid: u000000001\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: u000000001\nname: falcon\ncreated_at: 2026-12-01\n" "# One\n"
  item acme-d0n1-old-heron "id: acme-d0n1\ntitle: Old heron\nkind: idea\nstate: done\nname: heron\nclosed_at: \"2026-12-02T09:00:00+00:00\"\n" "# Old heron\n"
  item acme-d0n2-closed-unnamed "id: acme-d0n2\ntitle: Closed, no name\nkind: idea\nstate: dropped\nclosed_at: \"2026-12-10T09:00:00+00:00\"\n" "# Closed\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  wim render >/dev/null
  git add -A && git commit -qm init
}

@test "create: an active item is given a word no item has had, its name:; a closed one's is never reused; a done item none" {
  _DSM_ALIAS_TRY="falcon alpha acme-k3q7 heron osprey" run wim create --json --kind bug 'A new one'
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  # falcon is an active item's, alpha a unit's, acme-k3q7 an id, heron a closed item's: osprey
  [ "$(yq --front-matter=extract '.name' "$f")" = osprey ]
  # a word of dsm's list when none is tried
  run wim create --json --kind idea 'Another'
  f=$(jf "$output" .result.path)
  w=$(yq --front-matter=extract '.name' "$f")
  grep -qx "$w" "$ANFS_LIB/words"
  # --name gives it its word: none generated; one any item has, closed too, is refused (73)
  run wim create --json --name kestrel 'Named'
  [ "$(yq --front-matter=extract '.name' "$(jf "$output" .result.path)")" = kestrel ]
  run wim create --name falcon 'Again'
  [ "$status" -eq 73 ] && [[ "$output" == *"acme-k3q7 has it already"* ]]
  run wim create --name heron 'A closed one'
  [ "$status" -eq 73 ] && [[ "$output" == *"acme-d0n1 has it already"* ]]
  run wim create --name alpha 'A unit'
  [ "$status" -eq 73 ]
  # a done item is given no word
  run wim create --json --state done 'Closed at birth'
  [ "$(yq --front-matter=extract '.name // "none"' "$(jf "$output" .result.path)")" = none ]
  # a name is a word of a-z, or two or three joined by -: anything else is refused (64)
  run wim create --json --name quiet-otter 'Two words'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.name' "$(jf "$output" .result.path)")" = quiet-otter ]
  run wim create --name 'crm#a-row' 'From a row'
  [ "$status" -eq 64 ]
  run wim create --name 'a-b-c-d' 'Four'
  [ "$status" -eq 64 ]
}

@test "the words spent: two of them joined by -, then three (padlock anfs-60e8g Q2)" {
  printf '# a test list\nfalcon\nheron\n' > "$BATS_TEST_TMPDIR/words"
  export _DSM_ALIAS_WORDS="$BATS_TEST_TMPDIR/words"
  # falcon and heron are both had: two words
  run wim create --json 'Two words'
  [ "$status" -eq 0 ]
  w=$(yq --front-matter=extract '.name' "$(jf "$output" .result.path)")
  [[ "$w" =~ ^(falcon|heron)-(falcon|heron)$ ]]
  for i in 1 2 3; do run wim create --json "More $i"; [ "$status" -eq 0 ]; done
  # all four pairs had: three words
  run wim create --json 'Three words'
  [ "$status" -eq 0 ]
  w=$(yq --front-matter=extract '.name' "$(jf "$output" .result.path)")
  [[ "$w" =~ ^(falcon|heron)-(falcon|heron)-(falcon|heron)$ ]]
  [ "$(wim ls --json | jq '[.[].name // empty] | length == (unique | length)')" = true ]
  run dsm validate
  [[ "$output" != *$'name\tfail'* ]]
}

@test "taken wherever an id is: show, list's NAME, --json; a closed item's name is still its own" {
  run wim show falcon --json
  [ "$(jf "$output" '"\(.id) \(.name) \(has("aliases"))"')" = "acme-k3q7 falcon false" ]
  run wim show falcon
  [[ "$output" == *"Name: falcon"* ]]
  # the list: ITEM NAME KIND ...; --name filters
  run wim ls --state ready
  [ "$output" = $'acme-k3q7\tfalcon\tplan\tready\t-\tu000000001\tBuild the one' ]
  [ "$(wim ls --name falcon --json | jq -r '.[].id')" = acme-k3q7 ]
  [ "$(wim ls --json | jq -c '[.[] | select(.id == "acme-k3q7") | .name]')" = '["falcon"]' ]
  # heron: the closed item that has it, nothing said
  run --separate-stderr wim show heron --json
  [ "$(jf "$output" .id)" = acme-d0n1 ]
  [ -z "$stderr" ]
  run dsm show heron --json
  [ "$(jf "$output" .id)" = acme-d0n1 ]
  # the files' reading says the same (a write: update, log)
  run wim log create heron 'looked at'
  [ "$status" -eq 0 ]
  grep -q 'looked at' records/acme-d0n1-old-heron.md
  # a closed item with no name is given none by a write
  run wim log create acme-d0n2 'looked at too'
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.name // "none"' records/acme-d0n2-closed-unnamed.md)" = none ]
  # update, log and ask by name
  run wim update falcon priority=1
  [ "$status" -eq 0 ]
  grep -q '^priority: 1$' records/acme-k3q7-build-the-one.md
  [[ "$(git log -1 --format=%B)" == *"Dsm-Item: acme-k3q7"* ]]
  run dsm ask falcon --question 'Go?' --type bool --no-commit
  [ "$status" -eq 0 ]
  [ -f records/acme-k3q7.qa.yml ]
  # blocked_by_ids: keeps the id
  run wim update heron blocked_by_ids=falcon
  grep -q '^blocked_by_ids: \[acme-k3q7\]$' records/acme-d0n1-old-heron.md
}

@test "update name=: its word; another item's refused, closed too; made active again, it keeps its word; none, one given" {
  run wim update acme-k3q7 name=osprey
  [ "$status" -eq 0 ]
  grep -q '^name: osprey$' records/acme-k3q7-build-the-one.md
  run wim update acme-k3q7 name=alpha/01
  [ "$status" -eq 64 ]
  run wim update acme-k3q7 name=heron
  [ "$status" -eq 73 ] && [[ "$output" == *"acme-d0n1 has it already"* ]]
  run wim update acme-k3q7 name=alpha
  [ "$status" -eq 73 ]
  # dsm refuses it too, under any tool
  run dsm record update acme-k3q7 name=heron
  [ "$status" -eq 73 ]
  # acme-d0n1 made ready keeps its word
  run wim update acme-d0n1 state=ready
  [ "$status" -eq 0 ]
  grep -q '^name: heron$' records/acme-d0n1-old-heron.md
  # acme-d0n2, closed with none, made active: given a word, logged
  _DSM_ALIAS_TRY="heron osprey kestrel" run wim update acme-d0n2 state=draft
  [ "$status" -eq 0 ]
  grep -q '^name: kestrel$' records/acme-d0n2-closed-unnamed.md
  grep -q '^- name: none → kestrel$' records/acme-d0n2-closed-unnamed.md
  # one closed and made active again keeps it
  run wim update acme-k3q7 state=done
  run wim update acme-k3q7 state=ready
  grep -q '^name: osprey$' records/acme-k3q7-build-the-one.md
  run wim validate
  [ "$status" -eq 0 ]
}

@test "validate: a name two items have, open or closed, an id's, a unit's, not a word; an active item with none" {
  run dsm validate
  [ "$status" -eq 0 ]
  item acme-a1a1-twin "id: acme-a1a1\ntitle: Twin\nkind: idea\nstate: draft\nname: falcon\n"
  item acme-a2a2-unit "id: acme-a2a2\ntitle: Unit\nkind: idea\nstate: draft\nname: alpha\n"
  item acme-a3a3-none "id: acme-a3a3\ntitle: None\nkind: idea\nstate: draft\n"
  item acme-a4a4-heron "id: acme-a4a4\ntitle: A heron again\nkind: idea\nstate: ready\nname: heron\n"
  item acme-a5a5-old "id: acme-a5a5\ntitle: Old\nkind: idea\nstate: draft\nname: x01\naka: [x/01]\n"
  item acme-a6a6-two "id: acme-a6a6\ntitle: Two words\nkind: idea\nstate: draft\nname: quiet-otter\n"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'name\tfail\tname falcon is acme-'*"'s too"* ]]
  [[ "$output" == *$'name\tfail\tname heron is acme-'*"'s too: a name is one item's, never reused"* ]]
  # (a unit's id is the engine's, never a word; an item named as a unit is not flagged yet: spigot asks)
  [[ "$output" == *$'name\twarn\tno name: an active item has a word'* ]]
  [[ "$output" == *$'name\tfail\tname x01: a word of the letters a-z, or two or three joined by -'* ]]
  [[ "$output" != *"name quiet-otter"* ]]
  # an item's fields are wim's rules
  run wim validate
  [[ "$output" == *$'field\tfail\tunknown field: aka'* ]]
}

@test "create --from a catalog's row: the item's name a word (the row's Item cell names it)" {
  file docs/records/u000000001-alpha.md "---\ntype: document\nkind: unit\nid: u000000001\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | What | Item |\n|---|---|---|---|\n| P1 | Login | A login | |\n"
  git add -A && git commit -qm catalog
  _DSM_ALIAS_TRY=osprey run wim create --from 'u000000001#login'
  [ "$status" -eq 0 ]
  grep -q '^name: osprey$' records/*-login.md
}

@test "a store below format 3 (aliases, the old names): wim refuses it (no dsm moves it: anfs-89xei)" {
  printf 'prefix: acme\nformat: "2.6"\n' > store.yml
  git commit -qam "format 2.6"
  local c
  for c in list "show falcon" validate "list --kind unit"; do
    # shellcheck disable=SC2086 # the command's words
    run wim $c
    [ "$status" -eq 1 ]
    [[ "$output" == *"format 2.6"*"moves a store below 3"* ]]
  done
}

@test "a store at format 3 (after_ids, Blocked by): wim refuses it, naming dsm migrate --to 3.1" {
  printf 'prefix: acme\nformat: "3"\n' > store.yml
  git commit -qam "format 3"
  local c
  for c in list "show falcon" validate; do
    # shellcheck disable=SC2086 # the command's words
    run wim $c
    [ "$status" -eq 1 ]
    [[ "$output" == *"format 3:"*"dsm migrate --to 3.1"* ]]
  done
}
