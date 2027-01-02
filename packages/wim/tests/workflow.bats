#!/usr/bin/env bats
# A store's own workflow (egret, anfs-ucbxp; QUIRE.md, "A document store's quire.yml"): its
# quire.yml at the store's root over Quire's item type (item: states each in a category,
# default_state, moves, tags; words:), read by wim, never by the store engine; wim bound to a
# state's category, never its name (open, closed_at, blocked, what can start, a unit's counts);
# a move not listed refused; a tag none declared matches a warning; the words a name is given
# from (dsm record create --words); validate's quire rows.
# The fixture: project acme, its source ~/docs (format 3.1), its code ~/code; the store's states
# idea, triage (open), doing (active), shipped (done), dropped (dropped).
# Run: bats packages/wim/tests/workflow.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/quire.yml 'item:
  states:
    - {name: idea, category: open}
    - {name: triage, category: open}
    - {name: doing, category: active}
    - {name: shipped, category: done}
    - {name: dropped, category: dropped}
  default_state: idea
  moves:
    idea: [triage, dropped]
    triage: [doing, idea, dropped]
    doing: [shipped, triage]
    shipped: [triage]
    dropped: [idea]
  tags:
    - {tag: area/<x>, on: an item, means: its area}
    - {tag: deferred, on: an item, means: put off}
    - {tag: urgent, on: an item, means: now}
words: words.txt
'
  file docs/words.txt '# the store'"'"'s own\nquartz\nzephyr\n'
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-s001-shipped-one "id: acme-s001\ntitle: Shipped one\nkind: task\nstate: shipped\nunit_id: alpha\nname: falcon\ncreated_at: \"2026-12-01T09:00:00+00:00\"\nclosed_at: \"2026-12-02T09:00:00+00:00\"\n" "# Shipped one\n"
  item acme-t001-waits-on-it "id: acme-t001\ntitle: Waits on it\nkind: task\nstate: triage\nunit_id: alpha\nblocked_by_ids: [acme-s001]\nname: heron\ncreated_at: \"2026-12-03T09:00:00+00:00\"\n" "# Waits\n"
  item acme-i001-an-idea "id: acme-i001\ntitle: An idea\nkind: idea\nstate: idea\nunit_id: alpha\nblocked_by_ids: [acme-t001]\nname: osprey\ntags: [urgent]\ncreated_at: \"2026-12-04T09:00:00+00:00\"\n" "# Idea\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  wim render >/dev/null
  git add -A && git commit -qm init
}

@test "item-type show: the store's states, default, moves and tags over Quire's" {
  run wim type show --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.states[].name] | join(" ")')" = "idea triage doing shipped dropped" ]
  [ "$(jf "$output" '.states[] | select(.name == "doing") | .category')" = active ]
  [ "$(jf "$output" .default_state)" = idea ]
  [ "$(jf "$output" '.moves.doing | join(" ")')" = "shipped triage" ]
  [ "$(jf "$output" '[.tags[].tag] | join(" ")')" = "area/<x> deferred urgent" ]
  # Quire's kinds stand (no kinds: of a store's own)
  [ "$(jf "$output" '.kinds | join(" ")')" = "plan bug idea task epic" ]
}

@test "validate: the store's states pass; one of Quire's it lacks fails; a tag none declared warns" {
  run wim validate
  [ "$status" -eq 0 ]
  item acme-r001-ready "id: acme-r001\ntitle: Ready\nkind: task\nstate: ready\nname: kestrel\ntags: [urgnet]\n"
  run wim validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'enum\tfail\tstate: ready is not one of idea triage doing shipped dropped'* || "$output" == *"state: ready is not one of idea triage doing shipped dropped"* ]]
  [[ "$output" == *"tag urgnet: none of quire.yml's tags"* ]]
  [[ "$output" != *"tag urgent"* ]]
}

@test "validate: quire.yml's own rules (a category, a state twice, default, moves, a field, words)" {
  printf 'item:\n  states:\n    - {name: idea, category: open}\n    - {name: idea, category: done}\n    - {name: odd, category: later}\n  default_state: nope\n  moves: {idea: [gone]}\n  fields: {unit_id: {}}\nwords: missing.txt\nkinds: [epic]\n' > quire.yml
  run wim validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"quire.yml: kinds: not a key of it (item, document, words)"* ]]
  [[ "$output" == *"quire.yml: item.fields.unit_id: Quire's own field: a store declares only fields Quire has not"* ]]
  [[ "$output" == *"quire.yml: item.states: idea twice"* ]]
  [[ "$output" == *'"odd"'*"a category of open, active, done, dropped"* ]]
  [[ "$output" == *"quire.yml: words: missing.txt: no such file in the store"* ]]
  # a states key that is wrong is not applied: Quire's stand, and the default and moves are read
  # against them
  [[ "$output" == *"item.default_state: nope is no state"* ]]
  [[ "$output" == *"item.moves.idea: gone is no state"* ]]
  printf 'item: [a]\n' > quire.yml
  run wim validate
  [[ "$output" == *"quire.yml: item: not a mapping"* ]]
  printf 'item: {states: [\n' > quire.yml
  run wim validate
  [[ "$output" == *"quire.yml: its YAML does not parse"* ]]
}

@test "the category, never the name: a shipped item satisfies; closed_at; what can start; a unit's counts" {
  # acme-t001 waits on a shipped item: unblocked (shipped is of the done category)
  run wim list --json
  [ "$(jf "$output" '.[] | select(.id == "acme-t001") | .blocked')" = false ]
  [ "$(jf "$output" '.[] | select(.id == "acme-i001") | .blocked')" = true ]
  run wim show acme-t001 --json
  [ "$(jf "$output" .blocked)" = false ]
  # what can start: the store's last open state (triage)
  [ "$(wim list --unblocked --json | jq -r '[.[].id] | join(" ")')" = acme-t001 ]
  # a unit's open and done by category
  run wim list --kind unit --json
  [ "$(jf "$output" '.[0] | "\(.open) \(.done)"')" = "2 1" ]
  # graph's next: what can start
  run wim graph show --json
  [ "$status" -eq 0 ]
  # moves: triage → doing → shipped writes closed_at; shipped → triage takes it out
  run wim update acme-t001 state=doing
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.closed_at // "none"' records/acme-t001-waits-on-it.md)" = none ]
  run wim update acme-t001 state=shipped
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.closed_at' records/acme-t001-waits-on-it.md)" != null ]
  run wim update acme-t001 state=triage
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.closed_at // "none"' records/acme-t001-waits-on-it.md)" = none ]
  grep -q '^name: heron$' records/acme-t001-waits-on-it.md
}

@test "moves: one quire.yml does not list is refused (64), naming those allowed; none declared, any" {
  run wim update acme-i001 state=shipped
  [ "$status" -eq 64 ]
  [[ "$output" == *"idea → shipped is no move of the store's workflow"*"from idea, triage dropped"* ]]
  grep -q '^state: idea$' records/acme-i001-an-idea.md
  run wim update acme-i001 state=triage
  [ "$status" -eq 0 ]
  # a state of Quire's the store lacks: refused as no state
  run wim update acme-i001 state=ready
  [ "$status" -eq 64 ]
  # no moves: any move
  yq -i 'del(.item.moves)' quire.yml
  run wim update acme-i001 state=shipped
  [ "$status" -eq 0 ]
}

@test "create: the store's default state, its words; a closed state written closed_at and no name" {
  _DSM_ALIAS_TRY="" run wim create --json 'A new one'
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  [ "$(yq --front-matter=extract '.state' "$f")" = idea ]
  # the store's words: quartz or zephyr
  [[ "$(yq --front-matter=extract '.name' "$f")" =~ ^(quartz|zephyr)$ ]]
  run wim create --json --state shipped 'Shipped at birth'
  f=$(jf "$output" .result.path)
  [ "$(yq --front-matter=extract '.name // "none"' "$f")" = none ]
  [ "$(yq --front-matter=extract '.closed_at' "$f")" != null ]
  run wim create --state ready 'Not a state here'
  [ "$status" -eq 64 ]
}

@test "dsm record create --words: a name from the list given; a missing file fails" {
  printf 'acorn\n' > "$BATS_TEST_TMPDIR/w"
  run dsm record create --type items --words "$BATS_TEST_TMPDIR/w" --from - --json <<< $'---\ntype: item\ntitle: "W"\nkind: task\nstate: idea\nname: ""\n---\n\n# W\n'
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result.name // .name')" = acorn ]
  run dsm record create --type items --words "$BATS_TEST_TMPDIR/none" --from - <<< $'---\ntype: item\ntitle: "X"\nkind: task\nstate: idea\nname: ""\n---\n\n# X\n'
  [ "$status" -eq 1 ]
  [[ "$output" == *"--words"*"no such file"* ]]
}

@test "a store with no quire.yml: Quire's states, any move, tags open" {
  git rm -q quire.yml && git commit -qm "no quire.yml"
  run wim type show --json
  [ "$(jf "$output" '[.states[].name] | join(" ")')" = "draft ready done dropped" ]
  [ "$(jf "$output" '.moves | length')" = 0 ]
  item acme-q001-any "id: acme-q001\ntitle: Any\nkind: task\nstate: draft\nname: kestrel\ntags: [whatever]\n"
  run wim validate
  [[ "$output" != *"tag whatever"* ]]
}
