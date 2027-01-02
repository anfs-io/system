#!/usr/bin/env bats
# dsm migrate --to 3.1 (anfs-2zt2u; FORMAT.md 11): a format 3 store's items' after_ids made
# blocked_by_ids, and its items' and units' **Blocked by:** markers **Waiting on:**, at a line's or
# a list item's start outside fenced code, by format/names3.tsv's 3.1 rows; nothing else changes;
# one commit; a second run does nothing; a store at 3 is refused by every other command, naming
# --to 3.1, and one below 3 by every command, --to 3.1 too (no dsm moves it: anfs-89xei).
# Run: bats packages/dsm/tests/migrate31.bats </dev/null

load helper

setup() {
  dsm_setup
  export TZ=UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3"\n'
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first\nstate: active\n---\n\n# Alpha\n\n**Blocked by:** the vendor's release.\n"
  file docs/items/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nblocked_by_ids_x: keep\nafter_ids: [acme-x9z2]\nname: falcon\ncreated_at: \"2026-12-01T09:30:00+08:00\"\n---\n\n# One\n\n**Blocked by:** the person's go.\n\n- **Blocked by:** a list item's.\n  1. **Blocked by:** a numbered one's.\n\nSaid in prose: **Blocked by:** stays.\n\n\`\`\`\n**Blocked by:** fenced, stays.\n\`\`\`\n\nafter_ids: [not, a, key]\n"
  file docs/items/acme-x9z2-two.md "---\ntype: item\nid: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit_id: alpha\nname: heron\ncreated_at: \"2026-11-20T14:00:00+00:00\"\n---\n\n# Two\n"
  file docs/notes/old.md "---\ntype: note\ntitle: Old\ncreated_at: \"2026-11-01T14:00:00+00:00\"\n---\n\n# Old\n\n**Blocked by:** a note's, not a record's.\n"
  file docs/index.md "---\nokf_version: \"0.3\"\ntitle: acme\ndescription: The store.\n---\n\n# acme\n"
  cd "$HOME/docs"
  git add -A && git commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  fm() { awk 'NR == 1 { next } /^---$/ { exit } { print }' "$1"; }
}

@test "a format 3 store: every reader refuses it, naming dsm migrate --to 3.1" {
  run dsm list
  [ "$status" -eq 1 ]
  [[ "$output" == *"format 3"*"migrate it first"* ]]
  [[ "$output" == *"dsm migrate --to 3.1"* ]]
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"dsm migrate --to 3.1"* ]]
}

@test "migrate --to 3.1: the key and the markers, nothing else; one commit with the item's trailer" {
  local before i=items/acme-k3q7-build-the-one.md
  before=$(git rev-parse HEAD)
  cp "$i" "$BATS_TEST_TMPDIR/before.md"
  run dsm migrate --to 3.1 --commit --item acme-k3q7
  [ "$status" -eq 0 ]
  [[ "$output" == *"to format 3.1: 2 files"* ]]
  [ "$(git rev-list --count "$before..HEAD")" = 1 ]
  git log -1 --format=%B | grep -q '^Dsm-Item: acme-k3q7$'
  [ -z "$(git status --porcelain)" ]
  [ "$(fm "$i")" = "$(printf '%s\n' 'type: item' 'id: acme-k3q7' 'title: Build the one' 'kind: plan' 'state: ready' 'unit_id: alpha' \
    'blocked_by_ids_x: keep' 'blocked_by_ids: [acme-x9z2]' 'name: falcon' 'created_at: "2026-12-01T09:30:00+08:00"')" ]
  # the markers at a line's or a list item's start; prose, fenced code and a body's "after_ids:" kept
  [ "$(diff "$BATS_TEST_TMPDIR/before.md" "$i" | grep -c '^>')" = 4 ]
  grep -qx '\*\*Waiting on:\*\* the person.s go.' "$i"
  grep -qx -- '- \*\*Waiting on:\*\* a list item.s.' "$i"
  grep -qx -- '  1. \*\*Waiting on:\*\* a numbered one.s.' "$i"
  grep -qx 'Said in prose: \*\*Blocked by:\*\* stays.' "$i"
  grep -qx '\*\*Blocked by:\*\* fenced, stays.' "$i"
  grep -qx 'after_ids: \[not, a, key\]' "$i"
  grep -qx '\*\*Waiting on:\*\* the vendor.s release.' units/alpha.md
  # a document is no record: its marker is words, left as it is; an item without either unchanged
  grep -qx '\*\*Blocked by:\*\* a note.s, not a record.s.' notes/old.md
  [ "$(git diff --name-only "$before..HEAD" | sort | paste -sd' ' -)" = ".anfs/store.yml items/acme-k3q7-build-the-one.md units/alpha.md" ]
  [ "$(yq -r '.format' .anfs/store.yml)" = 3.1 ]
  # then validate reads it, by the new names; every other reader refuses it, naming the next
  # migration (dsm reads format 4 alone)
  old_validate
  [[ "$output" == *"dsm migrate --to 3.2"* ]]
  run dsm show acme-k3q7
  [ "$status" -eq 1 ] && [[ "$output" == *"dsm migrate --to 3.2"* ]]
}

@test "migrate --to 3.1: -n writes nothing; a second run does nothing" {
  run dsm migrate --to 3.1 -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would migrate"* ]]
  [[ "$output" == *"items/acme-k3q7-build-the-one.md"*"blocked_by_ids, 3 markers"* ]]
  [[ "$output" == *"units/alpha.md"*"1 marker"* ]]
  [ -z "$(git status --porcelain)" ]
  run dsm migrate --to 3.1 --commit
  [ "$status" -eq 0 ]
  local head
  head=$(git rev-parse HEAD)
  run dsm migrate --to 3.1 --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"format 3.1 already: nothing to do"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
}

@test "migrate --to 3.1: a store below 3 is refused, no migration named; changes not committed refused" {
  printf 'x\n' > stray.md
  run dsm migrate --to 3.1 --commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"changes not committed"* ]]
  rm stray.md
  printf 'prefix: acme\nformat: "2.6"\n' > .anfs/store.yml
  git commit -qam 'back to 2.6'
  run dsm migrate --to 3.1 --commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"format 2.6"*"no dsm since anfs-89xei moves a store below 3"* ]]
  [[ "$output" != *"dsm migrate --to"* ]]
  run dsm list
  [ "$status" -eq 1 ]
  [[ "$output" == *"no dsm since anfs-89xei moves a store below 3"* ]]
  run dsm migrate --to 3 --commit
  [ "$status" -ne 0 ]
  [[ "$output" == *"--to 3.1"* ]]
}
