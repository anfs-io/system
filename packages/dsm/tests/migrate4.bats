#!/usr/bin/env bats
# dsm migrate --to 4 (spigot, 43zj1tmiuo Q5; FORMAT.md 1, 11): a format 3.2 store moved in one
# commit: store.yml at its root (its id from .anfs/id, its settings from .anfs/store.yml),
# commits-map.tsv beside it, .anfs/ gone; every record, item or document, records/<id>-<slug>.md,
# its attachments and questions beside it; what --to 3.3 was (thistle, anfs-mdzl4): a unit named
# before units had ids an id and its name, a standalone document an id (and a name), each decision
# its id; created_at where a record has none, its first commit's; every reference and link
# rewritten. -n plans and writes nothing; a failing step writes nothing; again: nothing to do. The
# ids never carry meaning: the test's are given by _DSM_ID_TRY.
# Run: bats packages/dsm/tests/migrate4.bats </dev/null

load helper

setup() {
  dsm_setup
  export TZ=UTC
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml '# its settings\nprefix: acme\nformat: "3.2"\ndocs:\n  adr: {dir: adr, pattern: "acme-[0-9][0-9][0-9]-*.md"}\n'
  file docs/.anfs/commits-map.tsv '# the map\n# sha ref\n'
  file docs/units/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. Files win\n\n*Decided 2026-12-01 by the person.*\n\nText.\n\n### D2. Ids win\n\n*Decided 2026-12-02 by the person; supersedes D1.*\n"
  file docs/units/beta.md "---\ntype: document\nkind: unit\nobjective: The second\nstate: active\n---\n\n# Beta\n\n## Decisions (2026-11-01)\n\n1. **Lists first.** Before format 2.\n"
  file docs/units/alpha.features.md "# Alpha's features\n"
  file docs/items/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\n---\n\n# One\n\n**Decided:** units/alpha.md#d2, as [the unit](../units/alpha.md#d2) says; see [the guide](../notes/guide.md) and [its research](acme-k3q7-build-the-one.research.md).\n\nThe word alpha stays a word; \`items/acme-x9z2-two.md\` is the other.\n\nSigns: §units/alpha.md#d1, ×[alpha](../units/alpha.md).\n\n\`\`\`\nunits/alpha.md stays in fenced code\n\`\`\`\n"
  file docs/items/acme-k3q7-build-the-one.research.md "---\ntype: document\nkind: research\ncreated_at: \"2026-12-02T00:00:00+00:00\"\n---\n\n# Research\n\nBack to [the item](acme-k3q7-build-the-one.md).\n"
  file docs/items/acme-k3q7-build-the-one.review/shot.png "png"
  file docs/items/acme-k3q7.qa.yml "type: qa\nrecord_id: acme-k3q7\nrounds: []\n"
  file docs/items/acme-x9z2-two.md "---\ntype: item\nid: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit_id: beta\nname: heron\ncreated_at: \"2026-11-20T14:00:00+00:00\"\n---\n\n# Two\n"
  file docs/notes/guide.md "---\ntype: document\nkind: note\ntitle: Guide\n---\n\n# Guide\n\nIn [alpha](../units/alpha.md), see \`units/alpha.md\`, ![pic](guide/pic.png) and [the readme](../README.md).\n\n## [Its pictures](guide/)\n"
  file docs/notes/guide/pic.png "png"
  file docs/standards/std.md "---\ntype: document\nkind: standard\ntitle: Std\nstatus: draft\ncreated_at: \"2026-12-03T00:00:00+00:00\"\ndecision_ids: [units/alpha.md#d1]\nsuperseded_ids: [notes/guide.md]\n---\n\n# Std\n"
  file docs/adr/acme-001-files.md "---\ntype: document\nkind: adr\ntitle: Files\nstatus: accepted\ncreated_at: \"2026-12-04T00:00:00+00:00\"\n---\n\n# ADR acme-001: Files\n"
  file docs/notices/n000000001.yml "type: notice\nid: n000000001\ntitle: A rule\nsummary: Follow it.\nposter_id: acme\nposted_at: \"2026-12-01T00:00:00+00:00\"\nstate: final\n"
  file docs/GLOSSARY.md "---\ntype: document\nkind: glossary\nid: g000000001\nname: glossary\ntitle: Glossary\n---\n\n# Glossary\n"
  file docs/README.md "# acme\n\nSee [the guide](notes/guide.md) and \`units/alpha.md\`.\n"
  file docs/index.md "---\nokf_version: \"0.3\"\ntitle: acme\ndescription: The store.\n---\n\n# acme\n"
  # the units' decisions as wim gives them (decisions:)
  printf '[{"id":"D2","ref":"units/alpha.md#d2","path":"units/alpha.md","line":19},{"id":"D1","ref":"units/alpha.md#d1","path":"units/alpha.md","line":13},{"id":"D1","ref":"units/beta.md#d1","path":"units/beta.md","line":12}]\n' > "$BATS_TEST_TMPDIR/decisions.json"
  export _DSM_DECISIONS="$BATS_TEST_TMPDIR/decisions.json"
  cd "$HOME/docs"
  git add -A && GIT_COMMITTER_DATE=2026-11-01T08:00:00+00:00 git commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  git add -A && git commit -qm project
  sid=$(cat .anfs/id)
  export _DSM_ID_TRY="d000000003 d000000001 d000000002 u000000001 u000000002 p000000001 p000000002 p000000003"
  fm() { awk 'NR == 1 { next } /^---$/ { exit } { print }' "$1"; }
}

@test "a 3.2 store: every reader refuses it, validate names dsm migrate --to 4; a unit named before ids said" {
  run dsm list
  [ "$status" -eq 1 ]
  [[ "$output" == *"format 3.2"*"migrate it first"* && "$output" == *"dsm migrate --to 4"* ]]
  old_validate -a
  [[ "$output" == *$'units/alpha.md\tid\tok\talpha: a unit named before units had ids'*"dsm migrate --to 4"* ]]
}

@test "migrate --to 4 -n: the plan and its counts, nothing written" {
  run dsm migrate --to 4 -n --json
  [ "$status" -eq 0 ]
  [ -z "$(git status --porcelain)" ] && [ ! -e records ] && [ -f .anfs/store.yml ]
  r=$(grep '"result"' <<< "$output")
  # moved: 7 records and documents, 4 attachments (research, review/, features, the note's
  # directory), the questions, the notice; ids: 2 units, 3 documents, 3 decisions; created_at:
  # the 2 units, an item and the note that have none
  [ "$(jf "$r" '.result | [.moved, .ids, .units, .documents, .decisions, .created_at] | map(tostring) | join(" ")')" = "13 8 2 3 3 4" ]
  [[ "$output" == *"units/alpha.md"*"would write"*"id: u000000001, name: alpha"*"moved records/u000000001-alpha.md"* ]]
}

@test "migrate --to 4: store.yml, records/, ids, references and links; one commit with the trailer; again: nothing" {
  # in a UTF-8 locale (the person's): a character of two bytes beside a reference (§, ×) is no
  # failure of macOS's awk (towc), the reference rewritten
  local loc
  loc=$(locale -a 2>/dev/null | grep -ixm1 -e 'en_US.UTF-8' -e 'C.UTF-8' -e 'en_US.utf8' -e 'C.utf8') || loc=C
  LC_ALL="$loc" run dsm migrate --to 4 --item acme-k3q7
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ -z "$(git status --porcelain)" ]
  [ "$(git rev-list --count HEAD)" = 4 ]
  git log -1 --format=%B | grep -qx 'Dsm-Item: acme-k3q7'
  [[ "$(git log -1 --format=%s)" == "dsm migrate --to 4: store.yml and records/ (13 moved, 8 ids, "* ]]
  # the store's files: store.yml its id first, its settings, format 4, no adr dir; the map beside
  [ ! -e .anfs ] && [ -f commits-map.tsv ]
  [ "$(grep -v "^#" store.yml | head -1)" = "id: $sid" ]
  [ "$(yq -r '.format' store.yml)" = 4 ] && [ "$(yq -r '.prefix' store.yml)" = acme ]
  [ "$(yq -o=json -I0 '.docs' store.yml)" = '{"adr":{"pattern":"acme-[0-9][0-9][0-9]-*.md"}}' ]
  grep -qx '# its settings' store.yml
  # every record in records/, the kinds' directories gone; the root's glossary, README, index kept
  for d in items units notes standards adr releases notices; do [ ! -e "$d" ]; done
  [ "$(ls records | LC_ALL=C sort | tr '\n' ' ')" = "acme-k3q7-build-the-one.md acme-k3q7-build-the-one.research.md acme-k3q7-build-the-one.review acme-k3q7.qa.yml acme-x9z2-two.md d000000001-guide d000000001-guide.md d000000002-std.md d000000003-acme-001-files.md n000000001.yml u000000001-alpha.features.md u000000001-alpha.md u000000002-beta.md " ]
  [ -f GLOSSARY.md ] && [ -f README.md ] && [ -f index.md ] && [ -f records/d000000001-guide/pic.png ]
  # git saw a rename: an attachment moved as it was keeps its history
  [ "$(git log --follow --format=%s -- records/acme-k3q7-build-the-one.research.md | tail -1)" = init ]
  # the unit: its id, its name its old id, created_at its first commit's; its decisions' ids
  [ "$(fm records/u000000001-alpha.md)" = "$(printf 'type: document\nkind: unit\nid: u000000001\nname: alpha\nobjective: The first\nstate: active\ncreated_at: "%s"' "$(git log --reverse --format=%cI | head -1)")" ]
  [ "$(grep -A2 '^### D1\.' records/u000000001-alpha.md | tail -1)" = "<!-- id: p000000002 -->" ]
  grep -qxF '1. **Lists first.** Before format 2. <!-- id: p000000003 -->' records/u000000002-beta.md
  # the documents: an id each and a name
  [ "$(fm records/d000000001-guide.md | sed -n 3,4p)" = "$(printf 'id: d000000001\nname: guide')" ]
  grep -qx 'name: acme-001-files' records/d000000003-acme-001-files.md
  # an attachment's created_at is its own (it had one)
  grep -qx 'created_at: "2026-12-02T00:00:00+00:00"' records/acme-k3q7-build-the-one.research.md
  # the references: unit_id and Decided the ids; links relative from where the file is now
  [ "$(fm records/acme-k3q7-build-the-one.md | grep unit_id)" = "unit_id: u000000001" ]
  grep -qxF '**Decided:** p000000001, as [the unit](u000000001-alpha.md#d2) says; see [the guide](d000000001-guide.md) and [its research](acme-k3q7-build-the-one.research.md).' records/acme-k3q7-build-the-one.md
  grep -qxF 'The word alpha stays a word; `records/acme-x9z2-two.md` is the other.' records/acme-k3q7-build-the-one.md
  grep -qxF 'Signs: §p000000002, ×[alpha](u000000001-alpha.md).' records/acme-k3q7-build-the-one.md
  grep -qxF 'units/alpha.md stays in fenced code' records/acme-k3q7-build-the-one.md
  grep -qxF 'In [alpha](u000000001-alpha.md), see `records/u000000001-alpha.md`, ![pic](d000000001-guide/pic.png) and [the readme](../README.md).' records/d000000001-guide.md
  grep -qxF '## [Its pictures](d000000001-guide/)' records/d000000001-guide.md
  grep -qxF 'Back to [the item](acme-k3q7-build-the-one.md).' records/acme-k3q7-build-the-one.research.md
  grep -qxF 'See [the guide](records/d000000001-guide.md) and `records/u000000001-alpha.md`.' README.md
  [ "$(fm records/d000000002-std.md | grep _ids)" = "$(printf 'decision_ids: [p000000002]\nsuperseded_ids: [d000000001]')" ]
  # found by id, by name, by address; the store is clean
  run dsm show u000000001 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .name)" = alpha ]
  run dsm show acme/item/falcon --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .path)" = "$HOME/docs/records/acme-k3q7-build-the-one.md" ]
  # the units' tool gives the parts' ids now (wim list --kind decision's part_id)
  printf '[{"id":"D2","ref":"records/u000000001-alpha.md#d2","path":"records/u000000001-alpha.md","line":21,"part_id":"p000000001"},{"id":"D1","ref":"records/u000000001-alpha.md#d1","path":"records/u000000001-alpha.md","line":15,"part_id":"p000000002"},{"id":"D1","ref":"records/u000000002-beta.md#d1","path":"records/u000000002-beta.md","line":14,"part_id":"p000000003"}]\n' > "$_DSM_DECISIONS"
  # format 4: its one fail the next migration's (format 5, beret); moved on, clean
  run dsm validate
  [ "$status" -eq 1 ]
  [ "$(grep -c $'\tfail\t' <<< "$output")" -eq 1 ]
  [[ "$output" == *$'store.yml\tmigrate\tfail\tformat 4: dsm reads format 5'*"dsm migrate --to 5"* ]]
  run dsm migrate --to 4
  [ "$status" -eq 0 ] && [[ "$output" == *"nothing to do"* ]]
  run dsm migrate --to 5
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  run dsm validate
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "a store not at 3.2 is refused, naming its migration; changes not committed refused" {
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.1"\n'
  git commit -qam 3.1
  run dsm migrate --to 4
  [ "$status" -eq 1 ]
  [[ "$output" == *"--to 4 moves a 3.2 store"*"dsm migrate --to 3.2"* ]]
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.2"\n'
  run dsm migrate --to 4
  [ "$status" -eq 1 ]
  [[ "$output" == *"changes not committed"* ]]
  [ ! -e records ]
}

# a step that fails writes nothing: the references' awk (read before the first write), and the
# commit itself (after every write: the store put back as its last commit has it)
@test "migrate --to 4: a failing read of the references, or a failing commit, writes nothing" {
  local real before
  before=$(git rev-parse HEAD)
  real=$(command -v awk)
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != MAP=* ]] || exit 2; done\nexec "%s" "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/awk"
  chmod +x "$BATS_TEST_TMPDIR/bin/awk"
  run dsm migrate --to 4
  [ "$status" -eq 1 ]
  [[ "$output" == *"the references of ~/docs could not be read: nothing written"* ]]
  [ "$(git rev-parse HEAD)" = "$before" ] && [ -z "$(git status --porcelain)" ] && [ ! -e records ]
  rm "$BATS_TEST_TMPDIR/bin/awk"
  printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit && chmod +x .git/hooks/pre-commit
  run dsm migrate --to 4
  [ "$status" -eq 1 ]
  [[ "$output" == *"failed: ~/docs is as it was"* ]]
  [ "$(git rev-parse HEAD)" = "$before" ] && [ -z "$(git status --porcelain)" ] && [ ! -e records ]
  [ -f units/alpha.md ] && [ -f .anfs/store.yml ] && [ ! -e store.yml ]
}
