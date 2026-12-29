#!/usr/bin/env bats
# An item's name (FORMAT.md 2.4, anfs-w6ker, anfs-gzh5w): the word an active item is given (wim
# create, a catalog's row promoted), unique among the active items and reused once its item is
# closed; taken wherever an id is (show, update, log, ask; a name no active item has names the
# most recently closed one, its id said); shown in list (NAME), show and --json; set by update
# name=; a closed item made active again keeps its word unless an active item has it now; the
# name rows of dsm validate (ids and names are dsm's store layer's, by the kind's alias:).
# The fixture: project acme, its source ~/docs (format 3.1), its code ~/code.
# Run: bats packages/wim/tests/names.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\ncreated_at: 2026-12-01\n" "# One\n"
  item acme-d0n1-old-heron "id: acme-d0n1\ntitle: Old heron\nkind: idea\nstate: done\nname: heron\nclosed_at: \"2026-12-02T09:00:00+00:00\"\n" "# Old heron\n"
  item acme-d0n2-newer-heron "id: acme-d0n2\ntitle: Newer heron\nkind: idea\nstate: dropped\nname: heron\nclosed_at: \"2026-12-10T09:00:00+00:00\"\n" "# Newer heron\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  wim unit render >/dev/null
  git add -A && git commit -qm init
}

@test "create: an active item is given a word no active item has, its name:; a closed one's is reused; a done item none" {
  _DSM_ALIAS_TRY="falcon alpha acme-k3q7 heron" run wim create --json --kind bug 'A new one'
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  # falcon is an active item's, alpha a unit's, acme-k3q7 an id: heron, two closed items', is free
  [ "$(yq --front-matter=extract '.name' "$f")" = heron ]
  # a word of dsm's list when none is tried
  run wim create --json --kind idea 'Another'
  f=$(jf "$output" .result.path)
  w=$(yq --front-matter=extract '.name' "$f")
  grep -qx "$w" "$ANFS_LIB/words"
  # --name gives it its word: none generated; one an active item has is refused (73)
  run wim create --json --name osprey 'Named'
  [ "$(yq --front-matter=extract '.name' "$(jf "$output" .result.path)")" = osprey ]
  run wim create --name falcon 'Again'
  [ "$status" -eq 73 ] && [[ "$output" == *"acme-k3q7 has it already"* ]]
  run wim create --name alpha 'A unit'
  [ "$status" -eq 73 ]
  # a done item is given no word (a name names an active item)
  run wim create --json --state done 'Closed at birth'
  [ "$(yq --front-matter=extract '.name // "none"' "$(jf "$output" .result.path)")" = none ]
  # a name is one word of a-z: anything else is refused (64)
  run wim create --name 'crm#a-row' 'From a row'
  [ "$status" -eq 64 ]
}

@test "taken wherever an id is: show, list's NAME, --json; a closed item's name names the most recently closed, its id said" {
  run wim show falcon --json
  [ "$(jf "$output" '"\(.id) \(.name) \(has("aliases"))"')" = "acme-k3q7 falcon false" ]
  run wim show falcon
  [[ "$output" == *"Name: falcon"* ]]
  # the list: ITEM NAME KIND ...; --name filters
  run wim ls --state ready
  [ "$output" = $'acme-k3q7\tfalcon\tplan\tready\t-\talpha\tBuild the one' ]
  [ "$(wim ls --name falcon --json | jq -r '.[].id')" = acme-k3q7 ]
  [ "$(wim ls --json | jq -c '[.[] | select(.id == "acme-k3q7") | .name]')" = '["falcon"]' ]
  # heron: no active item has it; the most recently closed one (acme-d0n2, 2026-12-10), said
  [ "$(wim show heron --json 2>/dev/null | jq -r .id)" = acme-d0n2 ]
  run --separate-stderr wim show heron --json
  [[ "$stderr" == *"heron: acme-d0n2, dropped on 2026-12-10 (no active item has it)"* ]]
  # the files' reading says the same (a write: update, log)
  run wim log create heron 'looked at'
  [ "$status" -eq 0 ]
  grep -q 'looked at' items/acme-d0n2-newer-heron.md
  # update, log and ask by name
  run wim update falcon priority=1
  [ "$status" -eq 0 ]
  grep -q '^priority: 1$' items/acme-k3q7-build-the-one.md
  [[ "$(git log -1 --format=%B)" == *"Dsm-Item: acme-k3q7"* ]]
  run dsm ask falcon --question 'Go?' --type bool --no-commit
  [ "$status" -eq 0 ]
  [ -f items/acme-k3q7.qa.yml ]
  # blocked_by_ids: keeps the id
  run wim update heron blocked_by_ids=falcon
  grep -q '^blocked_by_ids: \[acme-k3q7\]$' items/acme-d0n2-newer-heron.md
}

@test "update name=: its word; another active item's refused, a closed one's reused; made active again, a taken word replaced" {
  run wim update acme-k3q7 name=osprey
  [ "$status" -eq 0 ]
  grep -q '^name: osprey$' items/acme-k3q7-build-the-one.md
  run wim update acme-k3q7 name=alpha/01
  [ "$status" -eq 64 ]
  run wim update acme-k3q7 name=heron
  [ "$status" -eq 0 ]
  [ "$(wim show heron --json 2>/dev/null | jq -r .id)" = acme-k3q7 ]
  run wim update acme-k3q7 name=alpha
  [ "$status" -eq 73 ]
  # acme-d0n1 made ready: heron is acme-k3q7's now, so it is given another word, logged
  _DSM_ALIAS_TRY="heron kestrel" run wim update acme-d0n1 state=ready
  [ "$status" -eq 0 ]
  grep -q '^name: kestrel$' items/acme-d0n1-old-heron.md
  grep -q '^- name: heron → kestrel (heron (acme-k3q7'"'"'s): an active item has it)$' items/acme-d0n1-old-heron.md
  # and the other: kestrel is acme-d0n1's now
  _DSM_ALIAS_TRY="heron kestrel osprey" run wim update acme-d0n2 state=draft
  grep -q '^name: osprey$' items/acme-d0n2-newer-heron.md
  # one made active whose word is free keeps it
  run wim update acme-k3q7 state=done
  run wim update acme-k3q7 state=ready
  grep -q '^name: heron$' items/acme-k3q7-build-the-one.md
  run wim validate
  [ "$status" -eq 0 ]
}

@test "validate: a name two active items have, an id's, a unit's, not a word; an active item with none; a closed one's again is fine" {
  run dsm validate
  [ "$status" -eq 0 ]
  item acme-a1a1-twin "id: acme-a1a1\ntitle: Twin\nkind: idea\nstate: draft\nname: falcon\n"
  item acme-a2a2-unit "id: acme-a2a2\ntitle: Unit\nkind: idea\nstate: draft\nname: alpha\n"
  item acme-a3a3-none "id: acme-a3a3\ntitle: None\nkind: idea\nstate: draft\n"
  item acme-a4a4-heron "id: acme-a4a4\ntitle: A heron again\nkind: idea\nstate: ready\nname: heron\n"
  item acme-a5a5-old "id: acme-a5a5\ntitle: Old\nkind: idea\nstate: draft\nname: x01\naka: [x/01]\n"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'name\tfail\tname falcon is acme-'*"'s too"* ]]
  [[ "$output" == *$'name\tfail\tname alpha is a unit\'s id'* ]]
  [[ "$output" == *$'name\twarn\tno name: an active item has a word'* ]]
  [[ "$output" == *$'name\tfail\tname x01: one word, the letters a-z only'* ]]
  [[ "$output" != *"name heron"* ]]
  # an item's fields are wim's rules
  run wim validate
  [[ "$output" == *$'field\twarn\tunknown field: aka'* ]]
}

@test "promote a catalog's row: the item's name a word (the row's Item cell names it)" {
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | What | Item |\n|---|---|---|---|\n| P1 | Login | A login | |\n"
  git add -A && git commit -qm catalog
  _DSM_ALIAS_TRY=osprey run wim promote 'alpha#login'
  [ "$status" -eq 0 ]
  grep -q '^name: osprey$' items/acme-*-login.md
}

@test "a store below format 3 (aliases, the old names): wim refuses it, naming dsm migrate --to 3" {
  printf 'prefix: acme\nformat: "2.6"\n' > .anfs/store.yml
  git commit -qam "format 2.6"
  local c
  for c in list "show falcon" validate "unit list"; do
    # shellcheck disable=SC2086 # the command's words
    run wim $c
    [ "$status" -eq 1 ]
    [[ "$output" == *"format 2.6"*"dsm migrate --to 3"* ]]
  done
}

@test "a store at format 3 (after_ids, Blocked by): wim refuses it, naming dsm migrate --to 3.1" {
  printf 'prefix: acme\nformat: "3"\n' > .anfs/store.yml
  git commit -qam "format 3"
  local c
  for c in list "show falcon" validate; do
    # shellcheck disable=SC2086 # the command's words
    run wim $c
    [ "$status" -eq 1 ]
    [[ "$output" == *"format 3:"*"dsm migrate --to 3.1"* ]]
  done
}
