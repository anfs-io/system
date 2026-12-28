#!/usr/bin/env bats
# An item's aliases (FORMAT.md 2.4, anfs-w6ker): the word an active item is given (wim create, a
# catalog's row promoted), unique among the active items and reused once its item is closed;
# taken wherever an id is (show, update, log, ask; an alias no active item has names the most
# recently closed one, its id said); shown in list (ALIAS), show and --json; set by update
# alias=; a closed item made active again keeps its word unless an active item has it now; the
# alias rows of dsm validate (ids and aliases are dsm's store layer's, by the kind's alias:).
# The fixture: project acme, its source ~/docs (format 2.6), its code ~/code.
# Run: bats packages/wim/tests/aliases.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 08:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "2.6"\n'
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\nalias: [falcon, alpha/01]\ncreated: 2026-12-01\n" "# One\n"
  item acme-d0n1-old-heron "id: acme-d0n1\ntitle: Old heron\nkind: idea\nstate: done\nalias: [heron]\nclosed: 2026-12-02\n" "# Old heron\n"
  item acme-d0n2-newer-heron "id: acme-d0n2\ntitle: Newer heron\nkind: idea\nstate: dropped\nalias: [heron]\nclosed: 2026-12-10\n" "# Newer heron\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  wim unit render >/dev/null
  git add -A && git commit -qm init
}

@test "create: an active item is given a word no active item has, first in alias:; a closed one's is reused; a done item none" {
  _DSM_ALIAS_TRY="falcon alpha acme-k3q7 heron" run wim create --json --kind bug 'A new one'
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  # falcon is an active item's, alpha a unit's, acme-k3q7 an id: heron, two closed items', is free
  [ "$(yq --front-matter=extract -o json -I0 '.alias' "$f")" = '["heron"]' ]
  # a word of dsm's list when none is tried
  run wim create --json --kind idea 'Another'
  f=$(jf "$output" .result.path)
  w=$(yq --front-matter=extract '.alias[0]' "$f")
  grep -qx "$w" "$ANFS_LIB/words"
  # --alias gives it its word: none generated; one an active item has is refused (73)
  run wim create --json --alias osprey 'Named'
  [ "$(yq --front-matter=extract -o json -I0 '.alias' "$(jf "$output" .result.path)")" = '["osprey"]' ]
  run wim create --alias falcon 'Again'
  [ "$status" -eq 73 ] && [[ "$output" == *"acme-k3q7 has it already"* ]]
  run wim create --alias alpha 'A unit'
  [ "$status" -eq 73 ]
  # a done item is given no word (an alias names an active item)
  run wim create --json --state done 'Closed at birth'
  [ "$(yq --front-matter=extract '.alias // "none"' "$(jf "$output" .result.path)")" = none ]
  # a name with a # is quoted in the flow list
  run wim create --json --alias 'crm#a-row' 'From a row'
  grep -Eq '^alias: \[[a-z]+, "crm#a-row"\]$' "$(jf "$output" .result.path)"
}

@test "taken wherever an id is: show, list's ALIAS, --json; a closed item's alias names the most recently closed, its id said" {
  run wim show falcon --json
  [ "$(jf "$output" '"\(.id) \(.alias) \(.aliases | join(","))"')" = "acme-k3q7 falcon falcon,alpha/01" ]
  run wim show falcon
  [[ "$output" == *"Alias: falcon"* ]]
  run wim show alpha/01 --json
  [ "$(jf "$output" .id)" = acme-k3q7 ]
  # the list: ITEM ALIAS KIND ...; --alias filters
  run wim ls --state ready
  [ "$output" = $'acme-k3q7\tfalcon\tplan\tready\t-\talpha\tBuild the one' ]
  [ "$(wim ls --alias falcon --json | jq -r '.[].id')" = acme-k3q7 ]
  [ "$(wim ls --json | jq -c '[.[] | select(.id == "acme-k3q7") | .alias, .aliases]')" = '["falcon",["falcon","alpha/01"]]' ]
  # heron: no active item has it; the most recently closed one (acme-d0n2, 2026-12-10), said
  [ "$(wim show heron --json 2>/dev/null | jq -r .id)" = acme-d0n2 ]
  run --separate-stderr wim show heron --json
  [[ "$stderr" == *"heron: acme-d0n2, dropped on 2026-12-10 (no active item has it)"* ]]
  # the files' reading says the same (a write: update, log)
  run wim log create heron 'looked at'
  [ "$status" -eq 0 ]
  grep -q 'looked at' items/acme-d0n2-newer-heron.md
  # update, log and ask by alias
  run wim update falcon priority=1
  [ "$status" -eq 0 ]
  grep -q '^priority: 1$' items/acme-k3q7-build-the-one.md
  [[ "$(git log -1 --format=%B)" == *"Dsm-Item: acme-k3q7"* ]]
  run dsm ask falcon --question 'Go?' --type bool --no-commit
  [ "$status" -eq 0 ]
  [ -f items/acme-k3q7.qa.yml ]
  # after: keeps the id
  run wim update heron after=falcon
  grep -q '^after: \[acme-k3q7\]$' items/acme-d0n2-newer-heron.md
}

@test "update alias=: its names; another active item's refused, a closed one's reused; made active again, a taken word replaced" {
  run wim update acme-k3q7 alias=osprey,alpha/01
  [ "$status" -eq 0 ]
  grep -q '^alias: \[osprey, alpha/01\]$' items/acme-k3q7-build-the-one.md
  run wim update acme-k3q7 alias=heron
  [ "$status" -eq 0 ]
  [ "$(wim show heron --json 2>/dev/null | jq -r .id)" = acme-k3q7 ]
  run wim update acme-k3q7 alias=alpha
  [ "$status" -eq 73 ]
  # acme-d0n1 made ready: heron is acme-k3q7's now, so it is given another word, logged
  _DSM_ALIAS_TRY="heron kestrel" run wim update acme-d0n1 state=ready
  [ "$status" -eq 0 ]
  grep -q '^alias: \[kestrel\]$' items/acme-d0n1-old-heron.md
  grep -q '^- alias: heron → kestrel (heron (acme-k3q7'"'"'s): an active item has it)$' items/acme-d0n1-old-heron.md
  # and the other: kestrel is acme-d0n1's now
  _DSM_ALIAS_TRY="heron kestrel osprey" run wim update acme-d0n2 state=draft
  grep -q '^alias: \[osprey\]$' items/acme-d0n2-newer-heron.md
  # one made active whose word is free keeps it
  run wim update acme-k3q7 state=done
  run wim update acme-k3q7 state=ready
  grep -q '^alias: \[heron\]$' items/acme-k3q7-build-the-one.md
  run wim validate
  [ "$status" -eq 0 ]
}

@test "validate: an alias two active items have, an id's, a unit's; an active item with no word (2.6); a closed one's again is fine" {
  run dsm validate
  [ "$status" -eq 0 ]
  item acme-a1a1-twin "id: acme-a1a1\ntitle: Twin\nkind: idea\nstate: draft\nalias: [falcon]\n"
  item acme-a2a2-unit "id: acme-a2a2\ntitle: Unit\nkind: idea\nstate: draft\nalias: [alpha]\n"
  item acme-a3a3-none "id: acme-a3a3\ntitle: None\nkind: idea\nstate: draft\nalias: [old/01]\n"
  item acme-a4a4-heron "id: acme-a4a4\ntitle: A heron again\nkind: idea\nstate: ready\nalias: [heron]\n"
  item acme-a5a5-old "id: acme-a5a5\ntitle: Old\nkind: idea\nstate: draft\naka: [x/01]\n"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'alias\tfail\talias falcon is acme-'*"'s too"* ]]
  [[ "$output" == *$'alias\tfail\talias alpha is a unit\'s id'* ]]
  [[ "$output" == *$'alias\twarn\tno alias: an active item has a word'* ]]
  [[ "$output" != *"alias heron"* ]]
  # an item's fields are wim's rules
  run wim validate
  [[ "$output" == *$'field\twarn\tunknown field: aka'* ]]
}

@test "promote a catalog's row: the item's aliases a word and the slug" {
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | What | Item |\n|---|---|---|---|\n| P1 | Login | A login | |\n"
  git add -A && git commit -qm catalog
  _DSM_ALIAS_TRY=osprey run wim promote 'alpha#login'
  [ "$status" -eq 0 ]
  grep -q '^alias: \[osprey, "alpha#login"\]$' items/acme-*-login.md
}
