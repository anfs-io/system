#!/usr/bin/env bats
# dsm migrate --to 5 (beret, 1z8u88k7lm; FORMAT.md 11): a format 4 store's store.yml given
# schemas: from the kinds its records hold (anfs/unit when it holds units), a quire.yml's item: and document:
# (its validates, states, moves, tags: never fields, beret Q13) moved under schemas: anfs/item and
# anfs/document and the file removed, format: "5"; one commit.
# A format 4 store is refused by every reader until then, naming the migration.
# Run: bats packages/dsm/tests/migrate5.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/store.yml "# the store's settings\nid: acme2store\nprefix: acme\nformat: \"4\"\n"
  file docs/records/u1a2b3c4d5-alpha.md "---\ntype: document\nkind: unit\nid: u1a2b3c4d5\nname: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  file docs/records/k3q7m2p9x1-one.md "---\ntype: item\nkind: plan\nid: k3q7m2p9x1\ntitle: One\nstate: ready\nunit_id: u1a2b3c4d5\npriority: 1\n---\n\n# One\n"
  file docs/records/a000000001-use-git.md "---\ntype: document\nkind: adr\nid: a000000001\ntitle: Use git\nstatus: accepted\ncreated_at: \"2026-12-01T00:00:00Z\"\n---\n\n# Use git\n"
  file docs/records/r000000001-week.md "---\ntype: document\nkind: report\nid: r000000001\ntitle: The week\ncreated_at: \"2026-12-01T00:00:00Z\"\n---\n\n# The week\n"
  file docs/records/n000000001-idea.md "---\ntype: document\nkind: note\nid: n000000001\ntitle: An idea\n---\n\n# An idea\n"
  file docs/quire.yml "item:\n  validates:\n    priority: {inclusion: [0, 1, 2]}\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  # (its store.yml as the project's helper writes it, committed: the store clean)
  git -C "$HOME/docs" commit -qam settings || true
  cd "$HOME/docs"
}

@test "a format 4 store: every reader refuses it, naming --to 5; validate says so, and its quire.yml" {
  run --separate-stderr dsm list
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"dsm migrate --to 5"* ]]
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tmigrate\tfail\tformat 4: dsm reads format 5'*"dsm migrate --to 5"* ]]
  [[ "$output" == *$'quire.yml\tmigrate\tfail\t'*"dsm migrate --to 5"* ]]
}

@test "migrate --to 5: schemas: from its records' kinds, quire.yml moved under anfs/item and removed, format 5, one commit; then read" {
  before=$(git rev-parse HEAD)
  run --separate-stderr dsm migrate --to 5 --item k3q7m2p9x1
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -o=json -I0 '.schemas | keys' store.yml)" = '["anfs/adr","anfs/item","anfs/report","anfs/unit"]' ]
  [ "$(yq -o=json -I0 '.schemas["anfs/item"].validates.priority.inclusion' store.yml)" = '[0,1,2]' ]
  [ "$(yq -r '.format' store.yml)" = 5 ]
  grep -qxF "# the store's settings" store.yml
  [ ! -e quire.yml ]
  [ "$(git rev-list --count "$before..HEAD")" -eq 1 ]
  [ "$(git show --name-only --format= HEAD | sort | paste -sd' ' -)" = "quire.yml store.yml" ]
  git log -1 --format=%B | grep -qxF 'Dsm-Item: k3q7m2p9x1'
  [ -z "$(git status --porcelain)" ]
  # read now, validate clean
  run --separate-stderr dsm show k3q7m2p9x1 --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '.fields.priority' <<< "$output")" = 1 ]
  run dsm validate
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # again: nothing to do
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 0 ]
  [[ "$stderr$output" == *"nothing to do"* ]]
  [ "$(git rev-list --count "$before..HEAD")" -eq 1 ]
}

@test "migrate --to 5: -n writes nothing; a quire.yml with words: refused; a store not clean refused; below 4 refused" {
  run --separate-stderr dsm migrate --to 5 -n
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [[ "$output$stderr" == *"anfs/adr anfs/report anfs/unit"* ]]
  [ "$(yq -r '.format' store.yml)" = 4 ] && [ -e quire.yml ]
  touch stray.md
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"not committed"* ]]
  rm stray.md
  printf 'words:\n  plan: a plan\n' >> quire.yml && git commit -qam words
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"words:"* ]]
  # a store adds no fields (beret Q13): a quire.yml declaring one refused, naming dsm schema create
  printf 'item:\n  fields:\n    effort: {type: integer}\n' > quire.yml && git commit -qam fields
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"item.fields.effort: a store adds no fields"*"dsm schema create"* ]]
  git rm -q quire.yml && yq -i '.format = "3.2"' store.yml && git commit -qam old
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"--to 5 moves a format 4 store"* ]]
}

@test "migrate --to 5: anfs/unit only when the store holds units, as every kind" {
  git rm -q records/u1a2b3c4d5-alpha.md records/r000000001-week.md quire.yml
  sed -i.bak '/^unit_id:/d' records/k3q7m2p9x1-one.md && rm -f records/*.bak
  git commit -qam "no units, no reports"
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -o=json -I0 '.schemas | keys' store.yml)" = '["anfs/adr"]' ]
}

@test "migrate --to 5: a store of the core's kinds alone: schemas: {}, read clean" {
  git rm -q records/u1a2b3c4d5-alpha.md records/r000000001-week.md records/a000000001-use-git.md quire.yml
  sed -i.bak '/^unit_id:/d' records/k3q7m2p9x1-one.md && rm -f records/*.bak
  git commit -qam "the core alone"
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -o=json -I0 '.schemas' store.yml)" = '{}' ]
  run dsm validate
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "migrate --to 5: a kind a tool declares (its record type, no document of dsm's): its schema all the same" {
  # a tool's record type kept by dsm (store: dsm), as rsm's reports were and a context keeper's
  # are: dsm's documents leave it out, but the store's schemas: name its schema (the live anfs
  # and rws stores lost anfs/report this way)
  printf '%s\n' "reports record report acme - files=records/*.md store=dsm place=records/{id}-{slug}.md id=engine quire=document/report package=acme/reports -- A tool's reports" \
    >> "${XDG_STATE_HOME:-$HOME/.local/state}/anfs/kinds/declared"
  git rm -q quire.yml && git commit -qm "no quire.yml"
  run --separate-stderr dsm migrate --to 5
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(yq -o=json -I0 '.schemas | keys' store.yml)" = '["anfs/adr","anfs/report","anfs/unit"]' ]
}
