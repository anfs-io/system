#!/usr/bin/env bats
# dsm migrate --to 3.3 (thistle, anfs-mdzl4; FORMAT.md 11): a format 3.2 store's units, standalone
# documents and units' decisions given ids of the engine's, their words their name:, a unit's and a
# note's file {id}-{slug} (its attachments with it), every reference to them rewritten to the id (a
# link its new path); format "3.3"; one commit; again: nothing. The ids never carry meaning: the
# test's are given by _DSM_ID_TRY.
# Run: bats packages/dsm/tests/migrate33.bats </dev/null

load helper

setup() {
  dsm_setup
  export TZ=UTC
  git init -q -b main "$HOME/docs"
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.2"\n'
  file docs/units/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. Files win\n\n*Decided 2026-12-01 by the person.*\n\nText.\n\n### D2. Ids win\n\n*Decided 2026-12-02 by the person; supersedes D1.*\n"
  file docs/units/beta.md "---\ntype: document\nkind: unit\nobjective: The second\nstate: active\n---\n\n# Beta\n\n## Decisions (2026-11-01)\n\n1. **Lists first.** Before format 2.\n"
  file docs/units/alpha.features.md "# Alpha's features\n"
  file docs/items/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\ncreated_at: \"2026-12-01T09:30:00+08:00\"\n---\n\n# One\n\n**Decided:** units/alpha.md#d2, as [the unit](../units/alpha.md#d2) says; see [the guide](../notes/guide.md).\n\nThe word alpha stays a word.\n\nSigns: §units/alpha.md#d1, ×[alpha](../units/alpha.md).\n"
  file docs/notes/guide.md "---\ntype: document\nkind: note\ntitle: Guide\n---\n\n# Guide\n\nIn [alpha](../units/alpha.md), see \`units/alpha.md\` and ![pic](guide/pic.png).\n\n## [Its pictures](guide/)\n"
  file docs/notes/guide/pic.png "png"
  file docs/standards/std.md "---\ntype: document\nkind: standard\ntitle: Std\nstatus: draft\ndecision_ids: [units/alpha.md#d1]\nsuperseded_ids: [notes/guide.md]\n---\n\n# Std\n"
  # the units' decisions as wim gives them (decisions:)
  printf '[{"id":"D2","ref":"units/alpha.md#d2","path":"units/alpha.md","line":19},{"id":"D1","ref":"units/alpha.md#d1","path":"units/alpha.md","line":13},{"id":"D1","ref":"units/beta.md#d1","path":"units/beta.md","line":12}]\n' > "$BATS_TEST_TMPDIR/decisions.json"
  export _DSM_DECISIONS="$BATS_TEST_TMPDIR/decisions.json"
  cd "$HOME/docs"
  git add -A && git commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  export _DSM_ID_TRY="u000000001 u000000002 p000000001 p000000002 p000000003 d000000001 d000000002"
  fm() { awk 'NR == 1 { next } /^---$/ { exit } { print }' "$1"; }
}

@test "a 3.2 store: a unit named before units had ids is read by its name, a warning naming the migration" {
  run dsm validate --strict
  [ "$status" -eq 0 ]
  run dsm validate -a
  [[ "$output" == *$'units/alpha.md\tid\tok\talpha: a unit named before units had ids'*"dsm migrate --to 3.3"* ]]
  # at 3.3 it is an error
  sed -i.bak 's/"3.2"/"3.3"/' .anfs/store.yml
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'units/alpha.md\tid\tfail\talpha: a unit named before units had ids'* ]]
  mv .anfs/store.yml.bak .anfs/store.yml
  run dsm show alpha --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .id)" = alpha ]
}

@test "migrate --to 3.3 -n: the plan and its counts, nothing written" {
  run dsm migrate --to 3.3 -n --json
  [ "$status" -eq 0 ]
  [ -z "$(git status --porcelain)" ]
  [ ! -e units/alpha.md.mg33 ]
  r=$(grep '"result"' <<< "$output")
  [ "$(jf "$r" '.result | [.units, .documents, .decisions, .references] | map(tostring) | join(" ")')" = "2 2 3 12" ]
}

@test "migrate --to 3.3: ids, names and files; every reference the id, a link its new path; one commit; again: nothing" {
  # in a UTF-8 locale (the person's): a character of two bytes beside a reference (§, ×) is no
  # failure of macOS's awk (towc), the reference rewritten
  local loc
  loc=$(locale -a 2>/dev/null | grep -ixm1 -e 'en_US.UTF-8' -e 'C.UTF-8' -e 'en_US.utf8' -e 'C.utf8') || loc=C
  LC_ALL="$loc" run dsm migrate --to 3.3 --commit
  [ "$status" -eq 0 ]
  [ -z "$(git status --porcelain)" ]
  # the unit: its id, its name its old id, its file and its attachment renamed
  [ ! -e units/alpha.md ] && [ -f units/u000000001-alpha.md ] && [ -f units/u000000001-alpha.features.md ]
  [ "$(fm units/u000000001-alpha.md)" = "$(printf 'type: document\nkind: unit\nid: u000000001\nname: alpha\nobjective: The first\nstate: active')" ]
  # its decisions: an id under each heading
  [ "$(grep -A2 '^### D1\.' units/u000000001-alpha.md | tail -1)" = "<!-- id: p000000002 -->" ]
  [ "$(grep -A2 '^### D2\.' units/u000000001-alpha.md | tail -1)" = "<!-- id: p000000001 -->" ]
  # the documents: an id and a name each; the note renamed with its directory
  [ -f notes/d000000001-guide.md ] && [ -f notes/d000000001-guide/pic.png ] && [ -f standards/d000000002-std.md ]
  [ "$(fm notes/d000000001-guide.md | sed -n 3,4p)" = "$(printf 'id: d000000001\nname: guide')" ]
  # the references: the item's unit_id and Decided the ids, its links the new paths, a word a word
  [ "$(fm items/acme-k3q7-build-the-one.md | grep unit_id)" = "unit_id: u000000001" ]
  grep -qxF '**Decided:** p000000001, as [the unit](../units/u000000001-alpha.md#d2) says; see [the guide](../notes/d000000001-guide.md).' items/acme-k3q7-build-the-one.md
  grep -qxF 'The word alpha stays a word.' items/acme-k3q7-build-the-one.md
  grep -qxF 'Signs: §p000000002, ×[alpha](../units/u000000001-alpha.md).' items/acme-k3q7-build-the-one.md
  grep -qxF 'In [alpha](../units/u000000001-alpha.md), see `units/u000000001-alpha.md` and ![pic](d000000001-guide/pic.png).' notes/d000000001-guide.md
  # a link to the directory beside it (cnfs's notes/archive.md: `archive/adrs/`)
  grep -qxF '## [Its pictures](d000000001-guide/)' notes/d000000001-guide.md
  # a decision written as a list: its id at its line's end
  grep -qxF '1. **Lists first.** Before format 2. <!-- id: p000000003 -->' units/u000000002-beta.md
  [ "$(fm standards/d000000002-std.md | grep _ids)" = "$(printf 'decision_ids: [p000000002]\nsuperseded_ids: [d000000001]')" ]
  grep -qx 'format: "3.3"' .anfs/store.yml
  [ "$(git log --format=%s -1)" = "dsm migrate --to 3.3: every record has an id (2 units, 2 documents, 3 decisions)" ]
  # found by id, by name, by address
  run dsm show u000000001 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .name)" = alpha ]
  run dsm show alpha --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .id)" = u000000001 ]
  run dsm show acme/document/guide --json
  [ "$status" -eq 0 ] && [[ "$(jf "$output" .path)" == */notes/d000000001-guide.md ]]
  run dsm show acme/item/falcon --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .id)" = acme-k3q7 ]
  # the units' tool gives the parts' ids now (wim list --kind decision's part_id)
  printf '[{"id":"D2","ref":"units/u000000001-alpha.md#d2","path":"units/u000000001-alpha.md","line":20,"part_id":"p000000001"},{"id":"D1","ref":"units/u000000001-alpha.md#d1","path":"units/u000000001-alpha.md","line":14,"part_id":"p000000002"},{"id":"D1","ref":"units/u000000002-beta.md#d1","path":"units/u000000002-beta.md","line":14,"part_id":"p000000003"}]\n' > "$_DSM_DECISIONS"
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" != *"before units had ids"* ]]
  [[ "$output" != *$'\tfail\t'* ]]
  run dsm migrate --to 3.3
  [ "$status" -eq 0 ] && [[ "$output" == *"nothing to do"* ]]
}

@test "a reference holding a name or an address instead of an id is a fail" {
  dsm migrate --to 3.3 --commit >/dev/null
  file docs/items/acme-n4m3-named.md "---\ntype: item\nid: acme-n4m3\ntitle: Named\nkind: task\nstate: ready\nrefs: [guide, acme/document/guide]\n---\n\n# Named\n"
  git add -A && git commit -qm named
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"refs: guide is a name: a reference holds the id (d000000001)"* ]]
  [[ "$output" == *"refs: acme/document/guide is an address: a reference holds the record's id"* ]]
}

@test "a store below 3.2 is refused, naming --to 3.2" {
  file docs/.anfs/store.yml 'prefix: acme\nformat: "3.1"\n'
  run dsm migrate --to 3.3
  [ "$status" -eq 1 ]
  [[ "$output" == *"--to 3.3 moves a 3.2 store"* ]]
}

# the references' awk failing (thistle's merge: macOS's awk in a UTF-8 locale) stops the migration:
# nothing written, the store as it was; it once went on and committed the ids with their references
# left as they were
@test "migrate --to 3.3: a failing read of the references writes nothing" {
  local real
  real=$(command -v awk)
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != MAP=* ]] || exit 2; done\nexec "%s" "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/awk"
  chmod +x "$BATS_TEST_TMPDIR/bin/awk"
  [ "$(command -v awk)" = "$BATS_TEST_TMPDIR/bin/awk" ]
  local before
  before=$(git rev-parse HEAD)
  run dsm migrate --to 3.3 --commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"the references of ~/docs could not be read: nothing written"* ]]
  [ "$(git rev-parse HEAD)" = "$before" ] && [ -z "$(git status --porcelain)" ]
  [ -f units/alpha.md ] && grep -qx 'format: "3.2"' .anfs/store.yml
}
