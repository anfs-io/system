#!/usr/bin/env bats
# The workflow capability (beret, 1z8u88k7lm; caddy Q12; egret, anfs-ucbxp): a store's own
# declarations over the item schema, its store.yml's schemas: anfs/item entry (states each in a
# category, default_state, moves, tags: FORMAT.md 2.6), read by dsm's item engine; the engine
# bound to a state's category, never its name (open, closed_at, blocked, what can start, a unit's
# counts); a move not listed refused; a tag none declared matches a warning; validate's rows for
# the declarations.
# The fixture: project acme, its source ~/docs (format 5), its code ~/code; the store's states
# idea, triage (open), doing (active), shipped (done), dropped (dropped).
# Run: bats packages/dsm/tests/workflow.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/store.yml 'prefix: acme
format: "5"
schemas:
  anfs/item:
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
  anfs/unit: {}
  anfs/adr: {}
'
  file docs/records/u1a2b3c4d5-alpha.md "---\ntype: document\nkind: unit\nid: u1a2b3c4d5\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-s001-shipped-one "id: acme-s001\ntitle: Shipped one\nkind: task\nstate: shipped\nunit_id: u1a2b3c4d5\nname: falcon\ncreated_at: \"2026-12-01T09:00:00+00:00\"\nclosed_at: \"2026-12-02T09:00:00+00:00\"\n" "# Shipped one\n"
  item acme-t001-waits-on-it "id: acme-t001\ntitle: Waits on it\nkind: task\nstate: triage\nunit_id: u1a2b3c4d5\nblocked_by_ids: [acme-s001]\nname: heron\ncreated_at: \"2026-12-03T09:00:00+00:00\"\n" "# Waits\n"
  item acme-i001-an-idea "id: acme-i001\ntitle: An idea\nkind: idea\nstate: idea\nunit_id: u1a2b3c4d5\nblocked_by_ids: [acme-t001]\nname: osprey\ntags: [urgent]\ncreated_at: \"2026-12-04T09:00:00+00:00\"\n" "# Idea\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm document render >/dev/null
  git add -A && git commit -qm init
}

@test "schema show --store: the store's states, default, moves and tags over the schema's" {
  run dsm schema show anfs/item --store acme --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.states[].name] | join(" ")')" = "idea triage doing shipped dropped" ]
  [ "$(jf "$output" '.states[] | select(.name == "doing") | .category')" = active ]
  [ "$(jf "$output" .default_state)" = idea ]
  [ "$(jf "$output" '.moves.doing | join(" ")')" = "shipped triage" ]
  [ "$(jf "$output" '[.tags[].tag] | join(" ")')" = "area/<x> deferred urgent" ]
  # the schema's kinds stand (no kinds: of a store's own)
  [ "$(jf "$output" '.kinds | join(" ")')" = "plan bug idea task epic" ]
}

@test "validate: the store's states pass; one of the schema's it lacks fails; a tag none declared warns" {
  run dsm validate
  [ "$status" -eq 0 ]
  item acme-r001-ready "id: acme-r001\ntitle: Ready\nkind: task\nstate: ready\nname: kestrel\ntags: [urgnet]\n"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'enum\tfail\tstate: ready is not one of idea triage doing shipped dropped'* || "$output" == *"state: ready is not one of idea triage doing shipped dropped"* ]]
  [[ "$output" == *"tag urgnet: none of the store's tags"* ]]
  [[ "$output" != *"tag urgent"* ]]
}

@test "validate: the store's declarations' own rules (a category, a state twice, default, moves, a field)" {
  yq -i '.schemas["anfs/item"] = {"states": [{"name": "idea", "category": "open"}, {"name": "idea", "category": "done"}, {"name": "odd", "category": "later"}], "default_state": "nope", "moves": {"idea": ["gone"]}, "fields": {"unit_id": {}}}' store.yml
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"fields: a store changes a schema's declarations"* ]]
  [[ "$output" == *"states: idea twice"* ]]
  [[ "$output" == *'"odd"'*"a category of open, active, done, dropped"* ]]
  # a states key that is wrong is not applied: the schema's stand, and the default and moves are
  # read against them
  [[ "$output" == *"default_state: nope is no state"* ]]
  [[ "$output" == *"moves.idea: gone is no state"* ]]
}

@test "the category, never the name: a shipped item satisfies; closed_at; what can start; a unit's counts" {
  # acme-t001 waits on a shipped item: unblocked (shipped is of the done category)
  run dsm item list --json
  [ "$(jf "$output" '.[] | select(.id == "acme-t001") | .blocked')" = false ]
  [ "$(jf "$output" '.[] | select(.id == "acme-i001") | .blocked')" = true ]
  run dsm item show acme-t001 --json
  [ "$(jf "$output" .blocked)" = false ]
  # what can start: the store's last open state (triage)
  [ "$(dsm item list --unblocked --json | jq -r '[.[].id] | join(" ")')" = acme-t001 ]
  # a unit's open and done by category
  run dsm document list --kind unit --json
  [ "$(jf "$output" '.[0] | "\(.open) \(.done)"')" = "2 1" ]
  # graph's next: what can start
  run dsm item graph show --json
  [ "$status" -eq 0 ]
  # moves: triage → doing → shipped writes closed_at; shipped → triage takes it out
  run dsm item update acme-t001 state=doing
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.closed_at // "none"' records/acme-t001-waits-on-it.md)" = none ]
  run dsm item update acme-t001 state=shipped
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.closed_at' records/acme-t001-waits-on-it.md)" != null ]
  run dsm item update acme-t001 state=triage
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.closed_at // "none"' records/acme-t001-waits-on-it.md)" = none ]
  grep -q '^name: heron$' records/acme-t001-waits-on-it.md
}

@test "moves: one the store does not declare is refused (64), naming those allowed; none declared, any" {
  run dsm item update acme-i001 state=shipped
  [ "$status" -eq 64 ]
  [[ "$output" == *"idea → shipped is no move of the store's workflow"*"from idea, triage dropped"* ]]
  grep -q '^state: idea$' records/acme-i001-an-idea.md
  run dsm item update acme-i001 state=triage
  [ "$status" -eq 0 ]
  # a state of the schema's the store lacks: refused as no state
  run dsm item update acme-i001 state=ready
  [ "$status" -eq 64 ]
  # no moves: any move
  yq -i 'del(.schemas["anfs/item"].moves)' store.yml
  run dsm item update acme-i001 state=shipped
  [ "$status" -eq 0 ]
}

@test "create: the store's default state; a closed state written closed_at and no name" {
  _DSM_ALIAS_TRY="" run dsm item create --json 'A new one'
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  [ "$(yq --front-matter=extract '.state' "$f")" = idea ]
  [[ "$(yq --front-matter=extract '.name' "$f")" =~ ^[a-z]+$ ]]
  run dsm item create --json --state shipped 'Shipped at birth'
  f=$(jf "$output" .result.path)
  [ "$(yq --front-matter=extract '.name // "none"' "$f")" = none ]
  [ "$(yq --front-matter=extract '.closed_at' "$f")" != null ]
  run dsm item create --state ready 'Not a state here'
  [ "$status" -eq 64 ]
}

@test "a store that declares nothing over the item schema: its states, any move, tags open" {
  yq -i 'del(.schemas["anfs/item"])' store.yml && git commit -qam "no declarations"
  run dsm schema show anfs/item --store acme --json
  [ "$(jf "$output" '[.states[].name] | join(" ")')" = "draft ready done dropped" ]
  [ "$(jf "$output" '.moves | length')" = 0 ]
  item acme-q001-any "id: acme-q001\ntitle: Any\nkind: task\nstate: draft\nname: kestrel\ntags: [whatever]\n"
  run dsm validate
  [[ "$output" != *"tag whatever"* ]]
}

@test "item close: the first state of the done category (--drop: dropped's), as update state= would" {
  # triage → shipped is no move: refused, as update's
  run dsm item close acme-t001
  [ "$status" -eq 64 ]
  [[ "$output" == *"triage → shipped is no move"* ]]
  dsm item update acme-t001 state=doing >/dev/null
  run dsm item close acme-t001 --note "it shipped"
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.state' records/acme-t001-waits-on-it.md)" = shipped ]
  [ "$(yq --front-matter=extract '.closed_at' records/acme-t001-waits-on-it.md)" != null ]
  grep -q 'state: doing → shipped.*: it shipped$' records/acme-t001-waits-on-it.md
  [ "$(git log -1 --format=%s)" = "acme-t001: shipped: it shipped" ]
  run dsm item close acme-i001 --drop
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.state' records/acme-i001-an-idea.md)" = dropped ]
  # a store with no state of the category: said, nothing written
  yq -i '.schemas["anfs/item"].states = [{"name": "idea", "category": "open"}, {"name": "triage", "category": "open"}, {"name": "doing", "category": "active"}, {"name": "shipped", "category": "done"}] | del(.schemas["anfs/item"].moves)' store.yml
  run dsm item close acme-t001 --drop
  [ "$status" -eq 1 ]
  [[ "$output" == *"no state of the dropped category"* ]]
}

@test "a document's own workflow: capabilities.workflow.<kind>, its states each in a category" {
  run dsm schema show anfs/adr --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.capabilities.workflow.adr.field')" = status ]
  [ "$(jf "$output" '[.capabilities.workflow.adr.states[] | "\(.name)=\(.category)"] | join(" ")')" = "proposed=open accepted=done rejected=dropped deprecated=dropped superseded=dropped" ]
  run dsm schema show anfs/unit --json
  [ "$(jf "$output" '[.capabilities.workflow.unit.states[].name] | join(" ")')" = "idea active paused dropped" ]
  # no lifecycles: any more
  [ "$(jf "$output" '.lifecycles // "none"')" = none ]
  # the initial state: a new ADR's proposed, a standard's draft, a note's unsaid
  run dsm document create --kind adr --json "Sessions are leases"
  [ "$status" -eq 0 ]
  f=$(jf "$output" .result.path)
  [ "$(yq --front-matter=extract '.status' "$f")" = proposed ]
  run dsm document create --kind note --json "A note"
  f=$(jf "$output" .result.path)
  [ "$(yq --front-matter=extract '.status // "none"' "$f")" = none ]
}

@test "document update: its workflow's field to one of its states, a field of its kind, one commit" {
  run dsm document create --kind adr --json "Sessions are leases"
  f=$(jf "$output" .result.path)
  git add -A && git commit -qm adr
  run dsm document update "$f" status=accepted --note "agreed"
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.status' "$f")" = accepted ]
  [[ "$(git log -1 --format=%s)" == *": accepted: agreed" ]]
  git diff --quiet HEAD
  # not a state of its workflow: refused, nothing written
  run dsm document update "$f" status=shipped
  [ "$status" -eq 64 ]
  [[ "$output" == *"status"* ]]
  [ "$(yq --front-matter=extract '.status' "$f")" = accepted ]
  # an item is dsm item update's
  run dsm document update acme-t001 title=Other
  [ "$status" -eq 64 ]
  [[ "$output" == *"not a document"* ]]
  # a unit's state, its workflow's field
  run dsm document update u1a2b3c4d5 state=paused
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract '.state' records/u1a2b3c4d5-alpha.md)" = paused ]
  run dsm document update u1a2b3c4d5 state=shipped
  [ "$status" -eq 64 ]
}
