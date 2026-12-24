#!/usr/bin/env bats
# An item's aliases (FORMAT.md 2.4, anfs-w6ker): the word dsm gives an active item (dsm create, a
# catalog's row promoted, dsm migrate --to 2.6 for those before), unique among the active items and
# reused once its item is closed; taken wherever an id is (show, update, log, ask; an alias no
# active item has names the most recently closed one, its id said); shown in list (ALIAS), show
# and --json; set by update alias=; a closed item made active again keeps its word unless an
# active item has it now; validate's alias rows; migrate --to 2.6 (aka: ported, the words given).
# The fixture is commands.bats's: project acme, its source ~/docs (format 2.6), its code ~/code.
# Run: bats packages/dsm/tests/aliases.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC DSM_NOW=1797292800   # 2026-12-15 08:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "2.6"\n'
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\nalias: [falcon, alpha/01]\ncreated: 2026-12-01\n" "# One\n"
  item acme-d0n1-old-heron "id: acme-d0n1\ntitle: Old heron\nkind: idea\nstate: done\nalias: [heron]\nclosed: 2026-12-02\n" "# Old heron\n"
  item acme-d0n2-newer-heron "id: acme-d0n2\ntitle: Newer heron\nkind: idea\nstate: dropped\nalias: [heron]\nclosed: 2026-12-10\n" "# Newer heron\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm unit render >/dev/null
  git add -A && git commit -qm init
}

@test "create: an active item is given a word no active item has, first in alias:; a closed one's is reused; a done item none" {
  DSM_ALIAS_TRY="falcon alpha acme-k3q7 heron" run dsm create --json --kind bug 'A new one'
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  # falcon is an active item's, alpha a unit's, acme-k3q7 an id: heron, two closed items', is free
  [ "$(yq --front-matter=extract -o json -I0 '.alias' "$f")" = '["heron"]' ]
  # a word of dsm's list when none is tried
  run dsm create --json --kind idea 'Another'
  f=$(jf "$output" .result.path)
  w=$(yq --front-matter=extract '.alias[0]' "$f")
  grep -qx "$w" "$HOME/.local/lib/dsm/words"
  # --alias gives it its word: none generated; one an active item has is refused (73)
  run dsm create --json --alias osprey 'Named'
  [ "$(yq --front-matter=extract -o json -I0 '.alias' "$(jf "$output" .result.path)")" = '["osprey"]' ]
  run dsm create --alias falcon 'Again'
  [ "$status" -eq 73 ] && [[ "$output" == *"acme-k3q7 has it already"* ]]
  run dsm create --alias alpha 'A unit'
  [ "$status" -eq 73 ]
  # a done item is given no word (an alias names an active item)
  run dsm create --json --state done 'Closed at birth'
  [ "$(yq --front-matter=extract '.alias // "none"' "$(jf "$output" .result.path)")" = none ]
  # a name with a # is quoted in the flow list
  run dsm create --json --alias 'crm#a-row' 'From a row'
  grep -Eq '^alias: \[[a-z]+, "crm#a-row"\]$' "$(jf "$output" .result.path)"
}

@test "taken wherever an id is: show, list's ALIAS, --json; a closed item's alias names the most recently closed, its id said" {
  run dsm show falcon --json
  [ "$(jf "$output" '"\(.id) \(.alias) \(.aliases | join(","))"')" = "acme-k3q7 falcon falcon,alpha/01" ]
  run dsm show falcon
  [[ "$output" == *"Alias: falcon"* ]]
  run dsm show alpha/01 --json
  [ "$(jf "$output" .id)" = acme-k3q7 ]
  # the list: ITEM ALIAS KIND ...; --alias filters
  run dsm ls --state ready
  [ "$output" = $'acme-k3q7\tfalcon\tplan\tready\t-\talpha\tBuild the one' ]
  [ "$(dsm ls --alias falcon --json | jq -r '.[].id')" = acme-k3q7 ]
  [ "$(dsm ls --json | jq -c '[.[] | select(.id == "acme-k3q7") | .alias, .aliases]')" = '["falcon",["falcon","alpha/01"]]' ]
  # heron: no active item has it; the most recently closed one (acme-d0n2, 2026-12-10), said
  [ "$(dsm show heron --json 2>/dev/null | jq -r .id)" = acme-d0n2 ]
  run --separate-stderr dsm show heron --json
  [[ "$stderr" == *"heron: acme-d0n2, dropped on 2026-12-10 (no active item has it)"* ]]
  # the files' reading says the same (a write: update, log)
  run dsm log create heron 'looked at'
  [ "$status" -eq 0 ]
  grep -q 'looked at' items/acme-d0n2-newer-heron.md
  # update, log and ask by alias
  run dsm update falcon priority=1
  [ "$status" -eq 0 ]
  grep -q '^priority: 1$' items/acme-k3q7-build-the-one.md
  [[ "$(git log -1 --format=%B)" == *"Dsm-Item: acme-k3q7"* ]]
  run dsm ask falcon --question 'Go?' --type bool --no-commit
  [ "$status" -eq 0 ]
  [ -f items/acme-k3q7.qa.yml ]
  # after: keeps the id
  run dsm update heron after=falcon
  grep -q '^after: \[acme-k3q7\]$' items/acme-d0n2-newer-heron.md
}

@test "update alias=: its names; another active item's refused, a closed one's reused; made active again, a taken word replaced" {
  run dsm update acme-k3q7 alias=osprey,alpha/01
  [ "$status" -eq 0 ]
  grep -q '^alias: \[osprey, alpha/01\]$' items/acme-k3q7-build-the-one.md
  run dsm update acme-k3q7 alias=heron
  [ "$status" -eq 0 ]
  [ "$(dsm show heron --json 2>/dev/null | jq -r .id)" = acme-k3q7 ]
  run dsm update acme-k3q7 alias=alpha
  [ "$status" -eq 73 ]
  # acme-d0n1 made ready: heron is acme-k3q7's now, so it is given another word, logged
  DSM_ALIAS_TRY="heron kestrel" run dsm update acme-d0n1 state=ready
  [ "$status" -eq 0 ]
  grep -q '^alias: \[kestrel\]$' items/acme-d0n1-old-heron.md
  grep -q '^- alias: heron → kestrel (heron (acme-k3q7'"'"'s): an active item has it)$' items/acme-d0n1-old-heron.md
  # and the other: kestrel is acme-d0n1's now
  DSM_ALIAS_TRY="heron kestrel osprey" run dsm update acme-d0n2 state=draft
  grep -q '^alias: \[osprey\]$' items/acme-d0n2-newer-heron.md
  # one made active whose word is free keeps it
  run dsm update acme-k3q7 state=done
  run dsm update acme-k3q7 state=ready
  grep -q '^alias: \[heron\]$' items/acme-k3q7-build-the-one.md
  run dsm validate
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
  [[ "$output" == *$'field\twarn\tunknown field: aka'* ]]
  [[ "$output" != *"alias heron"* ]]
}

@test "migrate --to 2.6: aka: made alias: in place, every active item a word first, format 2.6; again, nothing; from 2.1 only" {
  file docs/.anfs/store.yml 'prefix: acme\nformat: "2.1"\n'
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\naka: [alpha/01]\ncreated: 2026-12-01\n" "# One\n"
  item acme-b1b1-block "id: acme-b1b1\ntitle: Block\nkind: idea\nstate: draft\naka:\n  - \"crm#row\"\n" "# Block\n"
  item acme-c1c1-plain "id: acme-c1c1\ntitle: Plain\nkind: idea\nstate: draft\n" "# Plain\n"
  item acme-d0n3-done "id: acme-d0n3\ntitle: Done\nkind: idea\nstate: done\naka: [beta/02]\nclosed: 2026-12-03\n" "# Done\n"
  git add -A && git commit -qm 2.1
  printf 'x\n' > untracked.md
  run dsm migrate --to 2.6 -n
  [ "$status" -eq 0 ]
  [ -z "$(git status --porcelain -- items .anfs)" ]
  # the words in the items' order (by file)
  DSM_ALIAS_TRY="falcon osprey kestrel" run dsm migrate --to 2.6 --commit --item acme-k3q7
  [ "$status" -eq 0 ]
  [ "$(grep -A2 '^alias:$' items/acme-b1b1-block.md | tr '\n' '|')" = 'alias:|  - falcon|  - "crm#row"|' ]
  grep -q '^alias: \[osprey\]$' items/acme-c1c1-plain.md
  [ "$(sed -n 's/^alias: //p' items/acme-k3q7-build-the-one.md)" = '[kestrel, alpha/01]' ]
  grep -q '^alias: \[beta/02\]$' items/acme-d0n3-done.md
  ! grep -q '^aka:' items/*.md
  grep -q '^format: "2.6"$' .anfs/store.yml
  # one commit, its trailer; the untracked file left alone
  [[ "$(git log -1 --format=%B)" == "format 2.6: every active item an alias (3 given a word)"*"Dsm-Item: acme-k3q7"* ]]
  [ "$(git status --porcelain)" = "?? untracked.md" ]
  run dsm validate
  [ "$status" -eq 0 ]
  [ "$(dsm show falcon --json 2>/dev/null | jq -r .id)" = acme-b1b1 ]
  [ "$(dsm show 'crm#row' --json 2>/dev/null | jq -r .id)" = acme-b1b1 ]
  # again: nothing to do
  run dsm migrate --to 2.6 --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"every active item has its alias"* ]]
  # from 2.1 only
  file docs/.anfs/store.yml 'prefix: acme\n'
  run dsm migrate --to 2.6
  [ "$status" -eq 1 ]
  [[ "$output" == *"--to 2.6 is from 2.1"* ]]
}

@test "promote a catalog's row: the item's aliases a word and the slug" {
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | What | Item |\n|---|---|---|---|\n| P1 | Login | A login | |\n"
  git add -A && git commit -qm catalog
  DSM_ALIAS_TRY=osprey run dsm promote 'alpha#login'
  [ "$status" -eq 0 ]
  grep -q '^alias: \[osprey, "alpha#login"\]$' items/acme-*-login.md
}
