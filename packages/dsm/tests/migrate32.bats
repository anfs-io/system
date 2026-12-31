#!/usr/bin/env bats
# dsm migrate --to 3.2 (okra anfs-blxeo; FORMAT.md 11): a format 3.1 store's documents written
# before Quire 3 (type: <kind>) made Quire's (type: document, kind: <kind>), nothing else changed;
# format "3.2"; one commit; a second run does nothing. Until then such a document is read as its
# kind with a warning; at 3.2 it is an error. A unit is wim's to move (wim migrate).
# Run: bats packages/dsm/tests/migrate32.bats </dev/null

load helper

setup() {
  dsm_setup
  export TZ=UTC
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first\nstate: active\n---\n\n# Alpha\n"
  file docs/items/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\ncreated_at: \"2026-12-01T09:30:00+08:00\"\n---\n\n# One\n"
  file docs/items/acme-k3q7-build-the-one.research.md "---\ntype: research\ncreated_at: \"2026-12-02T00:00:00+00:00\"\ndescription: \"Files win.\"\n---\n\n# Research\n\ntype: research, in the body, stays.\n"
  file docs/notes/old.md "---\n# a comment, kept\ntype: note # its kind\ntitle: Old\ntags: [type]\n---\n\n# Old\n"
  file docs/notes/new.md "---\ntype: document\nkind: note\ntitle: New\n---\n\n# New\n"
  cd "$HOME/docs"
  git add -A && git commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  fm() { awk 'NR == 1 { next } /^---$/ { exit } { print }' "$1"; }
}

@test "a 3.1 store: a document written before Quire 3 is read as its kind, a warning; dsm doc list --kind finds it" {
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *$'notes/old.md\tdoc-type\twarn\ttype: note is Quire 2\'s'*"dsm migrate --to 3.2"* ]]
  [[ "$output" != *"notes/new.md"* ]]
  run dsm doc list --kind note --json
  [ "$(jf "$output" 'map("\(.path) \(.kind)") | join(",")')" = "notes/new.md note,notes/old.md note" ]
}

@test "migrate --to 3.2: -n writes nothing; the documents moved, the rest byte for byte; one commit; again: nothing" {
  run dsm migrate --to 3.2 -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes/old.md"*"would write"* ]]
  [ -z "$(git status --porcelain)" ]
  run dsm migrate --to 3.2 --commit
  [ "$status" -eq 0 ]
  [ "$(fm notes/old.md)" = "$(printf '# a comment, kept\ntype: document\nkind: note\ntitle: Old\ntags: [type]')" ]
  [ "$(fm items/acme-k3q7-build-the-one.research.md | head -2)" = "$(printf 'type: document\nkind: research')" ]
  grep -qx 'type: research, in the body, stays.' items/acme-k3q7-build-the-one.research.md
  # what was Quire's already, the items and the units: as they were
  [ -z "$(git diff HEAD~1 -- notes/new.md items/acme-k3q7-build-the-one.md units/alpha.md)" ]
  grep -qx 'format: "3.2"' .anfs/store.yml
  [ -z "$(git status --porcelain)" ]
  [ "$(git show --name-only --format= HEAD | sort | tr '\n' ' ')" = ".anfs/store.yml items/acme-k3q7-build-the-one.research.md notes/old.md " ]
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" != *"Quire 2"* ]]
  run dsm migrate --to 3.2
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to do"* ]]
}

@test "a 3.2 store: a document written before Quire 3 is an error; a store below 3.1 is refused, naming --to 3.1" {
  dsm migrate --to 3.2 --commit >/dev/null
  printf -- '---\ntype: guide\ntitle: Late\n---\n\n# Late\n' > notes/late.md
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'notes/late.md\tdoc-type\tfail\ttype: guide is Quire 2\'s'* ]]
  printf 'prefix: acme\nformat: "3"\n' > .anfs/store.yml
  run dsm migrate --to 3.2
  [ "$status" -eq 1 ]
  [[ "$output" == *"--to 3.1"* ]]
}
