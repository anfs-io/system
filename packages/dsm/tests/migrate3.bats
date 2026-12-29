#!/usr/bin/env bats
# dsm migrate --to 3 (anfs-gzh5w; FORMAT.md 11): a format 2.6 store's front matter moved to the
# naming standard's names by format/names3.tsv, times from git (14:00 local where git has none on
# the recorded day, counted), the bodies byte for byte, one commit; a second run does nothing; a
# store below 3 is refused by every other command, naming the migration (then 3.1: migrate31.bats).
# Run: bats packages/dsm/tests/migrate3.bats </dev/null

load helper

# a commit of everything at <ISO time> (author and committer)
at() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -qm "$2"; }

setup() {
  dsm_setup
  export TZ=UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "2.6"\n'
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first\nstate: active\nmilestones: [m1]\n---\n\n# Alpha\n\n## Decisions\n\n### D1. Files are plain\n\nThey are.\n"
  file docs/notes/old.md "---\ntype: note\ntitle: Old\ndate: 2026-11-01\n---\n\n# Old\n"
  file docs/items/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\nassignee: agent\nafter: [acme-x9z2]\nrepos: [core, stack, anfs-dev, docs]\nalias: [falcon, machines/09]\ncreated: 2026-12-01\nrefs: [{store: a1b2c3d4e5, id: acme-x9z2}]\n---\n\n# One\n\nunit: not a key here.\n"
  file docs/items/acme-x9z2-two.md "---\ntype: item\nid: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit: alpha\nalias: [machines/10]\nreport: r-20261201-1\nissue: 12\ncreated: 2026-11-20\n---\n\n# Two\n"
  file docs/standards/files.md "---\ntype: standard\ntitle: Files\ndate: 2026-12-01\nunit: alpha\nitems: [acme-k3q7]\ndecisions: [units/alpha.md#d1]\nsupersedes: [notes/old.md]\ndecision-makers: [Ann]\n---\n\n# Files\n"
  file docs/items/acme-k3q7.qa.yml "# questions\ntype: qa\nitem: acme-k3q7\nrounds:\n  - round: 1\n    asked_by: {harness: agent-a, session: s-1}\n    asked_at: \"2026-12-01T10:00:00+00:00\"\n    questions:\n      - {id: Q1, prompt: Ship it?, type: bool, state: open}\n"
  cd "$HOME/docs"
  git add -A && at 2026-12-01T09:30:00+08:00 init
  # the item made done on the 12th: its closed: the commit that set it
  sed -i.bak 's/^state: ready$/state: done/; s/^created: 2026-12-01$/created: 2026-12-01\nclosed: 2026-12-12/' items/acme-k3q7-build-the-one.md && rm -f items/*.bak
  git add -A && at 2026-12-12T16:45:00+00:00 done
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  fm() { awk 'NR == 1 { next } /^---$/ { exit } { print }' "$1"; }
}

@test "migrate --to 3: every name of the map, times from git, the fallback counted, one commit" {
  local before
  before=$(git rev-parse HEAD)
  run dsm migrate --to 3 --commit --item acme-k3q7
  [ "$status" -eq 0 ]
  [[ "$output" == *"to format 3: 5 files' front matter, 1 sidecars, 0 notices; 2 times git had none for (14:00 local, 2 days)"* ]]
  # one commit, with the item's trailer
  [ "$(git rev-list --count "$before..HEAD")" = 1 ]
  git log -1 --format=%B | grep -q '^Dsm-Item: acme-k3q7$'
  [ -z "$(git status --porcelain)" ]
  local i=items/acme-k3q7-build-the-one.md
  [ "$(fm "$i")" = "$(printf '%s\n' 'type: item' 'id: acme-k3q7' 'title: Build the one' 'kind: plan' 'state: done' 'unit_id: alpha' \
    'after_ids: [acme-x9z2]' 'repo_names: [kernel, extensions, anfs, docs]' 'name: falcon' 'created_at: "2026-12-01T09:30:00+08:00"' \
    'closed_at: "2026-12-12T16:45:00Z"' 'refs: [{store_id: a1b2c3d4e5, record_id: acme-x9z2}]')" ]
  # the body as it was
  [ "$(sed -n '/^# One$/,$p' "$i")" = "$(printf '# One\n\nunit: not a key here.')" ]
  # no word among its names: none kept; report, issue dropped; a day git has nothing on: 14:00
  [ "$(fm items/acme-x9z2-two.md)" = "$(printf '%s\n' 'type: item' 'id: acme-x9z2' 'title: Two' 'kind: idea' 'state: draft' 'unit_id: alpha' \
    'created_at: "2026-11-20T14:00:00+00:00"')" ]
  [ "$(fm units/alpha.md)" = "$(printf '%s\n' 'type: unit' 'id: alpha' 'objective: The first' 'state: active')" ]
  [ "$(fm standards/files.md)" = "$(printf '%s\n' 'type: standard' 'title: Files' 'created_at: "2026-12-01T09:30:00+08:00"' 'unit_id: alpha' \
    'item_ids: [acme-k3q7]' 'decision_ids: [units/alpha.md#d1]' 'superseded_ids: [notes/old.md]' 'decision_makers: [Ann]')" ]
  [ "$(fm notes/old.md)" = "$(printf '%s\n' 'type: note' 'title: Old' 'created_at: "2026-11-01T14:00:00+00:00"')" ]
  # the sidecar: record_id, a flat asked_by and session_id, a question's kind; its comment kept
  [ "$(head -1 items/acme-k3q7.qa.yml)" = "# questions" ]
  [ "$(yq -r '.record_id' items/acme-k3q7.qa.yml)" = acme-k3q7 ]
  [ "$(yq -r '.item // "none"' items/acme-k3q7.qa.yml)" = none ]
  [ "$(yq -r '.rounds[0].asked_by' items/acme-k3q7.qa.yml)" = agent-a ]
  [ "$(yq -r '.rounds[0].session_id' items/acme-k3q7.qa.yml)" = s-1 ]
  [ "$(yq -r '.rounds[0].questions[0].kind' items/acme-k3q7.qa.yml)" = bool ]
  # the store: format 3, a root index.md (OKF's)
  [ "$(yq -r '.format' .anfs/store.yml)" = 3 ]
  [ "$(yq --front-matter=extract -r '.okf_version' index.md)" = 0.3 ]
  # then 3.1 is asked for (blocked_by_ids, Waiting on: migrate31.bats), and every command reads it
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"dsm migrate --to 3.1"* ]]
  run dsm migrate --to 3.1 --commit
  [ "$status" -eq 0 ]
  grep -qx 'blocked_by_ids: \[acme-x9z2\]' "$i"
  run dsm validate
  [ "$status" -eq 0 ]
  # a done item's name still finds it (its id said on stderr)
  local out
  out=$(dsm show falcon --json 2>/dev/null)
  [ "$(jf "$out" '.id + " " + .name')" = "acme-k3q7 falcon" ]
}

@test "migrate --to 3: a second run does nothing; -n writes nothing" {
  run dsm migrate --to 3 -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would migrate"* ]]
  [ -z "$(git status --porcelain)" ]
  [ "$(yq -r '.format' .anfs/store.yml)" = 2.6 ]
  run dsm migrate --to 3 --commit
  [ "$status" -eq 0 ]
  local head
  head=$(git rev-parse HEAD)
  run dsm migrate --to 3 --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"format 3 already: nothing to do"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
}

@test "migrate --to 3: refused with changes not committed; --to anything else is usage" {
  printf 'x\n' > stray.md
  run dsm migrate --to 3 --commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"changes not committed"* ]]
  run dsm migrate --to 2.1
  [ "$status" -eq 64 ]
}

@test "a store below format 3: every command but migrate refuses it, naming dsm migrate --to 3" {
  run dsm list
  [ "$status" -eq 1 ]
  [[ "$output" == *"format 2.6"*"migrate it first"* ]]
  [[ "$output" == *"dsm migrate --to 3"* ]]
  run dsm show acme-k3q7
  [ "$status" -eq 1 ]
  [[ "$output" == *"dsm migrate --to 3"* ]]
}

@test "migrate --to 3: a notice's and its responses' names (names3.tsv's notice rows)" {
  mkdir -p notices
  printf '%s\n' '# a notice' 'type: notice' 'id: acme-n0t1' 'title: A rule' 'state: withdrawn' 'poster: acme' \
    'raci: {responsible: [acme/tech], consulted: [acme/product]}' 'comment_by: 2026-12-20' 'supersedes: acme-n0t0' \
    'expires: 2027-01-31' 'withdrawn: {at: "2026-12-21T10:00:00+00:00", by: "human:ann", space: acme, reason: moot}' \
    'document: {store: a1b2c3d4e5, id: standards/files.md}' > notices/acme-n0t1.yml
  printf '%s\n' 'type: qa' 'item: acme-n0t1' 'rounds:' '  - round: 1' '    asked_by: {harness: dsm, session: s-2}' \
    '    questions:' '      - {id: Q1, prompt: Agreed?, type: bool, space: acme/product}' > notices/acme-n0t1.qa.yml
  git add -A && at 2026-12-13T10:00:00+00:00 notice
  run dsm migrate --to 3 --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"2 sidecars, 1 notices"* ]]
  [ "$(head -1 notices/acme-n0t1.yml)" = "# a notice" ]
  [ "$(yq -o json -I0 'del(.type, .id, .title, .state)' notices/acme-n0t1.yml)" = \
    '{"poster_id":"acme","responsible_ids":["acme/tech"],"consulted_ids":["acme/product"],"comments_due_on":"2026-12-20","superseded_id":"acme-n0t0","expires_on":"2027-01-31","withdrawn_at":"2026-12-21T10:00:00+00:00","withdrawn_by":"human:ann","withdrawn_space_id":"acme","withdrawn_reason":"moot","document":{"store_id":"a1b2c3d4e5","record_id":"standards/files.md"}}' ]
  [ "$(yq -o json -I0 '[.record_id, .rounds[0].asked_by, .rounds[0].session_id, .rounds[0].questions[0].kind, .rounds[0].questions[0].space_id]' notices/acme-n0t1.qa.yml)" = \
    '["acme-n0t1","dsm","s-2","bool","acme/product"]' ]
}
