#!/usr/bin/env bats
# dsm: a unit's feature catalog (FORMAT.md 2.7), tags with a meaning (2.8), the project's other
# settings (2.6: planned, priorities, adr) and the person's review (dsm item update verified=). The fixture is project acme's: a unit
# crm whose ## Features section holds a catalog as a product's FEATURES.md has it (P, Feature,
# What, Item, and a column of its own), a table that is not a catalog, and a code repo.
# Run: bats packages/dsm/tests/features.bats </dev/null

load helper

# item <id-slug> <front matter lines, \n-escaped> [body]: records/<id-slug>.md in ~/docs
item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

CATALOG='## Features\n\n### Records\n\n| P | Feature | What | Item | Where |\n|---|---|---|---|---|\n| P1 ✓ | Contacts | people | [acme-k3q7](../records/acme-k3q7-contacts.md) | crm |\n| P2 | Filters, sort \\| search | lists | | partitia |\n| Deferred | Merge | dupes | | |\n\n### Pipeline\n\n| P | Feature | What | Item | Area |\n|---|---|---|---|---|\n| P3 | Deal outcome | won or lost | | pipeline |\n\n## Survey\n\n| P | Feature |\n|---|---|\n| P1 | Not a row: not under ## Features |\n'

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/records/crm.md "---\ntype: document\nkind: unit\nid: crm\nobjective: CRM\nstate: active\ntags: [area/records, area/pipeline]\n---\n\n# crm\n\n$CATALOG"
  item acme-k3q7-contacts "id: acme-k3q7\ntitle: Contacts\nkind: plan\nstate: done\nunit_id: crm\npriority: 1\n" "# Contacts\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  repo code
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  dsm document render >/dev/null
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm sync
}

@test "features: the catalog's rows in build order; item, rank, priority, state, area; other tables are not read" {
  run dsm document list --kind feature --unit crm
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
  [ "${lines[0]}" = $'acme-k3q7\tcrm\t1\t1\tdone\t-\tContacts\tRecords' ]
  [ "${lines[1]}" = $'-\tcrm\t2\t2\t-\t-\tFilters, sort | search\tRecords' ]
  [ "${lines[2]}" = $'-\tcrm\t3\t-\tdeferred\t-\tMerge\tRecords' ]
  [ "${lines[3]}" = $'-\tcrm\t4\t3\t-\t-\tDeal outcome\tpipeline' ]
  run dsm document list --kind feature --json
  [ "$(jf "$output" 'map(.slug) | join(" ")')" = "crm#contacts crm#filters-sort-search crm#merge crm#deal-outcome" ]
  [ "$(jf "$output" '.[0] | "\(.kind) \(.deferred) \(.p) \(.what) \(.line)"')" = "feature false P1 ✓ people 18" ]
  [ "$(jf "$output" '.[2] | "\(.deferred) \(.priority)"')" = "true null" ]
  [[ "$(jf "$output" '.[0].path')" == */docs/records/crm.md ]]
  [ "$(jf "$output" '.[0] | has("file")')" = false ]
  run dsm document list --kind feature --unit nope
  [ "$status" -eq 66 ]
}

@test "features: a sibling records/<unit>.features.md, read whole; a unit with none" {
  file docs/records/ops.md "---\ntype: document\nkind: unit\nid: ops\nobjective: Ops\nstate: idea\n---\n\n# ops\n"
  file docs/records/ops.features.md "---\ntype: note\ntitle: ops features\n---\n\n# Ops features\n\n## Backups\n\n| Priority | Feature | Slug |\n|---|---|---|\n| 0 | Nightly | nightly |\n"
  run dsm document list --kind feature --unit ops
  [ "$output" = $'-\tops\t1\t0\t-\t-\tNightly\tBackups' ]
  file docs/records/empty.md "---\ntype: document\nkind: unit\nid: empty\nobjective: none\nstate: idea\n---\n"
  run dsm document list --kind feature --unit empty
  [ "$status" -eq 0 ]
  [[ "$output" == *"no feature catalog"* ]]
  run dsm --json document list --kind feature --unit empty
  [ "$output" = "[]" ]
}

@test "show: a unit lists its catalog; a row by its slug; a row with an item shows the item" {
  run dsm item show crm
  [[ "$output" == *"Features:"*"1. P1 Contacts  (acme-k3q7, done)"*"3. Merge  (deferred)"* ]]
  run dsm --json item show crm
  [ "$(jf "$output" '.features | length')" = 4 ]
  [ "$(jf "$output" '.features[1] | "\(.slug) \(.priority) \(.item)"')" = "crm#filters-sort-search 2 null" ]
  run dsm item show 'crm#merge'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Id: crm#merge"*"Kind: feature"*"State: deferred"*"area/records"*"deferred"* ]]
  run dsm item show 'crm#contacts'
  [[ "$output" == *"Id: acme-k3q7"* ]]
  run dsm item show 'crm#nothing'
  [ "$status" -eq 66 ]
}

@test "progress: Dsm-Item: <unit>#<slug> counts for the row, or for the item it names; dsm's history the same, asking wim" {
  git -C "$HOME/code" commit -q --allow-empty -m "merge dupes" -m "Dsm-Item: crm#merge"
  git -C "$HOME/code" commit -q --allow-empty -m "contacts" -m "Dsm-Item: crm#contacts"
  git -C "$HOME/code" checkout -q -b topic
  git -C "$HOME/code" commit -q --allow-empty -m "deal" -m "Dsm-Item: crm#deal-outcome"
  run dsm document list --kind feature --unit crm
  [[ "${lines[0]}" == $'acme-k3q7\tcrm\t1\t1\tdone\tmerged\t'* ]]
  [[ "${lines[2]}" == $'-\tcrm\t3\t-\tdeferred\tmerged\t'* ]]
  [[ "${lines[3]}" == $'-\tcrm\t4\t3\t-\tactive\t'* ]]
  run dsm --json item show acme-k3q7
  [ "$(jf "$output" '.merged')" = 1 ]
  run dsm --json item show 'crm#merge'
  [ "$(jf "$output" '.commit_log[0].subject')" = "merge dupes" ]
  # dsm parses no catalog: it asks wim its rows (the units' rows:, anfs-1vgw0), and counts the same
  run dsm git history ls --json
  [ "$(jf "$output" '[.[] | select(.repository == "code") | "\(.subject):\(.items | join("+"))"] | sort | join(",")')" = "contacts:acme-k3q7,init:,merge dupes:crm#merge" ]
}

@test "create --from <unit>#<slug>: a plan item from the row, the row's Item cell names it; one commit" {
  run dsm item create --from 'crm#filters-sort-search'
  [ "$status" -eq 0 ]
  f=$(ls records/*-filters-sort-search.md)
  id=$(basename "$f" | cut -d- -f1)
  grep -q '^kind: plan$' "$f"
  grep -q '^priority: 2$' "$f"
  grep -q '^tags: \[area/records\]$' "$f"
  grep -Eq '^name: [a-z]+$' "$f"
  grep -q '^lists$' "$f"
  grep -qF "| P2 | Filters, sort \\| search | lists | [$id](${f##*/}) | partitia |" records/crm.md
  [ "$(git log -1 --format=%s)" = "$id: new plan from crm#filters-sort-search" ]
  # its Spec the row's What, then the plan's sections (Quire's), its log
  grep -q '^## Plan$' "$f"
  grep -q '^## Tasks$' "$f"
  grep -q "made from the catalog's row crm#filters-sort-search" "$f"
  [ -z "$(git status --porcelain)" ]
  run dsm item show 'crm#filters-sort-search'
  [[ "$output" == *"Id: $id"* ]]
  run dsm validate
  [ "$status" -eq 0 ]
  # a row with an item already, a Deferred row (tagged), a row whose table has no Item column
  run dsm item create --from 'crm#contacts'
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme-k3q7 already"* ]]
  dsm item create --from 'crm#merge'
  grep -q '^tags: \[area/records, deferred\]$' records/*-merge.md
  file docs/records/ops.md "---\ntype: document\nkind: unit\nid: ops\nobjective: Ops\nstate: idea\n---\n\n## Features\n\n| P | Feature |\n|---|---|\n| P1 | Nightly |\n"
  run dsm item create --from 'ops#nightly'
  [ "$status" -eq 1 ]
  [[ "$output" == *"no Item column"* ]]
}

@test "validate features: no such item, an item on two rows, ✓ and done, priority, deferred, slugs, areas" {
  run dsm validate
  [ "$status" -eq 0 ]
  item acme-n0d3-two "id: acme-n0d3\ntitle: Two\nkind: plan\nstate: ready\nunit_id: crm\npriority: 3\n"
  local c="## Features\n\n| P | Feature | Item | Area | Slug |\n|---|---|---|---|---|\n"
  c+="| P1 | Gone | acme-zzzz | | |\n| P1 | A | acme-k3q7 | | |\n| P1 ✓ | B | acme-n0d3 | | |\n| Deferred | C | acme-n0d3 | | |\n"
  c+="| P2 | Dup | | | same |\n| P2 | Dup2 | | | same |\n| P2 | Bad slug | | | Bad_Slug |\n| P2 | Elsewhere | | billing | |\n| P9 | Odd | | | |\n"
  file docs/records/crm.md "---\ntype: document\nkind: unit\nid: crm\nobjective: CRM\nstate: active\ntags: [area/records]\n---\n\n# crm\n\n$c"
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'features\tfail\tacme-zzzz: no such item'* ]]
  [[ "$output" == *$'features\twarn\tacme-k3q7 is done: its row\'s P shows ✓'* ]]
  [[ "$output" == *$'features\twarn\tthe row shows ✓, and acme-n0d3 is ready'* ]]
  [[ "$output" == *$'features\twarn\tthe row is P1, acme-n0d3\'s priority 3'* ]]
  [[ "$output" == *$'features\tfail\tacme-n0d3 is row crm#b\'s item too'* ]]
  [[ "$output" == *$'features\twarn\tthe row is Deferred, and acme-n0d3 has no tag deferred'* ]]
  [[ "$output" == *$'features\tfail\tcrm#same again'* ]]
  [[ "$output" == *$'features\tfail\tslug \'Bad_Slug\''* ]]
  [[ "$output" == *$'features\twarn\tarea billing: records/crm.md declares no area/billing'* ]]
  [[ "$output" == *$'features\twarn\tP \'P9\''* ]]
}

@test "validate tags: an area/ its unit does not declare; deferred on an item that is not a draft" {
  item acme-t4g1-tagged "id: acme-t4g1\ntitle: Tagged\nkind: idea\nstate: ready\nunit_id: crm\ntags: [area/billing, area/records, deferred, ref/twenty]\n"
  run dsm validate
  [ "$status" -eq 0 ]
  [[ "$output" == *$'tags\twarn\ttag area/billing: records/crm.md does not declare it'* ]]
  [[ "$output" == *$'tags\twarn\ttag deferred on a ready item'* ]]
  [[ "$output" != *"area/records:"* && "$output" != *"ref/twenty"* ]]
}

@test "store.yml: planned, priorities, adr shown by store show; wrong ones and ADR names linted" {
  printf 'planned: [mail, "a b"]\npriorities:\n  1: a small team misses it in week one\n  7: nope\nadr: {dir: adrs, pattern: "[0-9][0-9][0-9][0-9]-*.md"}\n' >> store.yml
  mkdir -p adrs
  touch adrs/0002-sessions.md adrs/sessions.md adrs/README.md
  run dsm store show acme
  [[ "$output" == *"Planned:"*"- mail"*"Priorities:"*"P1: a small team misses it in week one"*"ADR directory: $HOME/docs/adrs"* || "$output" == *"ADR directory: ~/docs/adrs"* ]]
  run dsm --json store show acme
  [ "$(jf "$output" '.priorities["1"]')" = "a small team misses it in week one" ]
  [ "$(jf "$output" '.adr.pattern')" = "[0-9][0-9][0-9][0-9]-*.md" ]
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *$'project\tfail\tplanned: a b: not a repo name'* ]]
  [[ "$output" == *$'project\tfail\tpriorities: 7: a priority is 0-4'* ]]
  [[ "$output" == *$'adrs/sessions.md\tadr\twarn'* ]]
  # (a name the pattern takes: no adr row; the documents' own rules are theirs)
  [[ "$output" != *$'0002-sessions.md\tadr'* && "$output" != *"README"* ]]
  # a planned repo anfs knows now
  printf 'planned: [code]\n' > "$BATS_TEST_TMPDIR/p.yml"
  sed -i.bak '/^planned:/d; /^priorities:/,/^  7:/d' store.yml && rm -f store.yml.bak
  cat "$BATS_TEST_TMPDIR/p.yml" >> store.yml
  run dsm validate
  [[ "$output" == *$'project\twarn\tplanned: code is a repo anfs knows now'* ]]
  [[ "$output" != *"priorities"* ]]
}

@test "verified=: the person's review, a {by, at} entry each time; refused for an agent (77: x-quire-writer person)" {
  run dsm item update acme-k3q7 verified=true
  [ "$status" -eq 0 ]
  # a value of the store engine's, written in its flow form (zinc)
  grep -qE '^verified: \[\{by: human:tester, at: "20[0-9-]+T[0-9:]+[+-][0-9:]+"\}\]$' records/acme-k3q7-contacts.md
  dsm item update acme-k3q7 verified=human:rob
  [ "$(yq --front-matter=extract -o=json -I0 '[.verified[].by]' records/acme-k3q7-contacts.md)" = '["human:tester","human:rob"]' ]
  [ "$(git log -1 --format=%s)" = "acme-k3q7: verified human:rob" ]
  run dsm validate
  [ "$status" -eq 0 ]
  ANFS_ACTOR=agent-a run dsm item update acme-k3q7 verified=true
  [ "$status" -eq 77 ]
  [[ "$output" == *"verified is the person's to write"* ]]
}
