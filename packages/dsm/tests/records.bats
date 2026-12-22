#!/usr/bin/env bats
# dsm: a store in format 2 (FORMAT.md): its items and units listed and shown, a new
# item, the units' generated lists, dsm lint, the GitHub issue forms. The fixture is project
# acme's (prefix acme), not anfs's: nothing in dsm is anfs's.
# Run: bats packages/dsm/tests/records.bats </dev/null

load helper

# item <id-slug> <front matter lines, \n-escaped> [body]: items/<id-slug>.md in ~/docs
item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  dsm_setup
  git init -q -b main "$HOME/docs"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Decisions\n\n### D1. A thing\n\n*Decided 2026-12-15 by human:person.*\n"
  file docs/units/beta.md "---\ntype: unit\nid: beta\nobjective: \"The second: quoted\"\nstate: idea\n---\n\n# Beta\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\naka: [alpha/01]\ncreated: 2026-12-01\n" "# One\n\nSee [two](acme-x9z2-two.md).\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: \"Two: quoted\"\nkind: bug\nstate: draft\nunit: alpha\nafter: [acme-k3q7]\nneeds: person\n" "**Needs the person:** a key.\n"
  item acme-d0n3-old "id: acme-d0n3\ntitle: Old\nkind: idea\nstate: done\nunit: beta\n"
  file docs/items/acme-k3q7-build-the-one.log.md "## 2026-12-15\n\nStarted.\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: []\nprefix: acme\n"
  cd "$HOME/docs"
  dsm units sync >/dev/null
  git -C "$HOME/docs" commit -qam sync
}

@test "list: ID KIND STATE PROGRESS UNIT TITLE, every item; --unit, --kind, --state filter" {
  run dsm ls
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'acme-d0n3\tidea\tdone\t-\tbeta\tOld' ]
  [ "${lines[1]}" = $'acme-k3q7\tplan\tready\t-\talpha\tBuild the one' ]
  [ "${lines[2]}" = $'acme-x9z2\tbug\tdraft\t-\talpha\tTwo: quoted' ]
  run dsm ls --unit alpha
  [ "${#lines[@]}" -eq 2 ]
  run dsm ls --kind bug
  [ "$output" = $'acme-x9z2\tbug\tdraft\t-\talpha\tTwo: quoted' ]
  run dsm ls --state done
  [ "${#lines[@]}" -eq 1 ]
}

@test "list --json: the fields, after, aka and needs; another directory; format 1 is refused" {
  run dsm ls --json
  [ "$(jf "$output" '.[1] | "\(.aka | join(",")) \(.created) \(.path | sub(".*/"; ""))"')" = "alpha/01 2026-12-01 acme-k3q7-build-the-one.md" ]
  [ "$(jf "$output" '.[2] | "\(.after | join(",")) \(.needs)"')" = "acme-k3q7 person" ]
  cd "$HOME"
  run dsm ls docs
  [ "${#lines[@]}" -eq 3 ]
  file old/units/a.md "---\nstatus: x\n---\n"
  file old/units/a/01-one/plan.md "# 01\n"
  run dsm ls old
  [ "$status" -eq 1 ]
  [[ "$output" == *"dsm migrate"* ]]
}

@test "show: by id, by an old name, by path; its fields, its files; a unit; no such ref is exit 1" {
  run dsm show acme-k3q7
  [ "$status" -eq 0 ]
  [[ "$output" == *"Id: acme-k3q7"*"Kind: plan"*"State: ready"*"Title: Build the one"*"Unit: alpha"* ]]
  [[ "$output" == *"acme-k3q7-build-the-one.log.md"* ]]
  run dsm show alpha/01
  [[ "$output" == *"Id: acme-k3q7"* ]]
  run dsm show items/acme-x9z2-two.md
  [[ "$output" == *"Needs: person"* ]]
  run dsm show alpha
  [ "$status" -eq 0 ]
  [[ "$output" == *"The first unit"* ]]
  run dsm show acme-zzzz
  [ "$status" -eq 1 ]
  run dsm show
  [ "$status" -eq 64 ]
}

@test "units: UNIT STATE ITEMS OPEN DONE OBJECTIVE; sync writes each unit's generated list" {
  run dsm units ls
  [ "${lines[0]}" = $'alpha\tactive\t2\t2\t0\tThe first unit' ]
  [ "${lines[1]}" = $'beta\tidea\t1\t0\t1\tThe second: quoted' ]
  grep -q '^<!-- dsm:items' units/alpha.md
  grep -q 'acme-k3q7' units/alpha.md
  run dsm units sync -n
  [ -z "$output" ] || [[ "$output" != *"would update"* ]]
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: task\nstate: draft\nunit: beta\n"
  run dsm units sync -n
  [[ "$output" == *"units/beta.md"*"would update"* ]]
  not grep -q acme-n3w1 units/beta.md
  dsm units sync
  grep -q acme-n3w1 units/beta.md
}

@test "new item: a fresh id with the project's prefix, the slug, its front matter; the commit it suggests" {
  run dsm new item --kind task --unit alpha --after acme-k3q7 --needs person Do a thing, now
  [ "$status" -eq 0 ]
  f=$(ls items/acme-*-do-a-thing-now.md)
  [[ "$f" =~ ^items/acme-[0-9a-z]{4}-do-a-thing-now\.md$ ]]
  grep -q '^kind: task$' "$f"
  grep -q '^unit: alpha$' "$f"
  grep -q '^state: draft$' "$f"
  grep -q '^title: "Do a thing, now"$' "$f"
  [[ "$output" == *"Dsm-Item: acme-"* ]]
  run dsm lint --warn-ok
  [ "$status" -eq 0 ]
  run dsm new item --kind chore x
  [ "$status" -eq 64 ]
}

@test "lint: clean; then each rule: enum, ref, field, marker, link, id" {
  run dsm lint
  [ "$status" -eq 0 ]
  [[ "$output" == *"clean (2 units, 3 items)"* ]]
  item acme-b4d1-bad "id: acme-b4d1\ntitle: Bad\nkind: chore\nstate: started\nunit: nope\nafter: [acme-zzzz]\ncolour: red\n" "**Status:** going.\n\nSee [gone](gone.md) and \`items/acme-0000-x.md\`.\n"
  item acme-q1q2-wrong "id: acme-q1q1\ntitle: Wrong name\nkind: idea\nstate: draft\n"
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *$'enum\terror\tkind: chore'* ]]
  [[ "$output" == *$'enum\terror\tstate: started'* ]]
  [[ "$output" == *$'ref\terror\tafter: acme-zzzz is no item'* ]]
  [[ "$output" == *$'ref\terror\tunit: nope is no unit'* ]]
  [[ "$output" == *$'field\twarning\tunknown field: colour'* ]]
  [[ "$output" == *$'marker\twarning\t**Status:**'* ]]
  [[ "$output" == *$'link\terror\tgone.md: no such file'* ]]
  [[ "$output" == *$'link\terror\titems/acme-0000-x.md: no such file'* ]]
  [[ "$output" == *$'id\terror\tid acme-q1q1'* ]]
  run dsm lint --json
  [ "$(jf "$output" 'map(.rule) | unique | join(" ")')" = "enum field id link marker ref" ]
}

@test "lint: warnings alone exit 2, 0 with --warn-ok; a renamed id is an error" {
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\naka: [alpha/01]\ncreated: 2026-12-01\nsize: big\n" "# One\n"
  run dsm lint
  [ "$status" -eq 2 ]
  run dsm lint --warn-ok
  [ "$status" -eq 0 ]
  git checkout -q -- items
  git mv items/acme-d0n3-old.md items/acme-d0n4-old.md
  sed -i.bak 's/acme-d0n3/acme-d0n4/' items/acme-d0n4-old.md && rm items/acme-d0n4-old.md.bak
  git commit -qam rename
  run dsm lint
  [ "$status" -eq 1 ]
  [[ "$output" == *"renamed"*"acme-d0n3"* ]]
}

@test "lint: a done item whose Dsm-Item commits are not merged is unmerged" {
  repo code
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  git -C "$HOME/code" checkout -q -b acme-d0n3-old
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'work\n\nDsm-Item: acme-d0n3')"
  run dsm lint
  [[ "$output" == *$'unmerged'*"acme-d0n3"* ]]
  run dsm ls --json
  [ "$(jf "$output" 'map(select(.id == "acme-d0n3"))[0].progress')" = active ]
  git -C "$HOME/code" checkout -q main
  git -C "$HOME/code" merge -q --ff-only acme-d0n3-old
  git -C "$HOME/code" branch -qd acme-d0n3-old
  run dsm lint
  [[ "$output" != *unmerged* ]]
  run dsm ls --json
  [ "$(jf "$output" 'map(select(.id == "acme-d0n3"))[0].progress')" = merged ]
}

@test "format github: the issue forms, valid YAML, the unit dropdown the source's units" {
  run dsm format github --out "$HOME/forms"
  [ "$status" -eq 0 ]
  for f in bug idea plan config; do yq -e '.' "$HOME/forms/$f.yml" >/dev/null; done
  [ "$(yq '.body[] | select(.id == "unit") | .attributes.options | join(" ")' "$HOME/forms/bug.yml")" = "(none) alpha beta" ]
  [ "$(yq '[.body[].attributes.label | select(. != null)] | join("|")' "$HOME/forms/bug.yml")" = "Unit|What was expected|What happened|Steps to reproduce|Diagnostics|Needs the person" ]
  [ "$(yq '[.body[].attributes.label | select(. != null)] | join("|")' "$HOME/forms/plan.yml")" = "Unit|Spec|Acceptance criteria|Plan|Tasks|Needs the person" ]
  [ "$(yq '.body[] | select(.id == "kind") | .attributes.options | join(" ")' "$HOME/forms/idea.yml")" = "idea task" ]
  [ "$(yq '.blank_issues_enabled' "$HOME/forms/config.yml")" = false ]
  [ "$(yq '.labels | join(",")' "$HOME/forms/bug.yml")" = bug ]
  not grep -q '^type:' "$HOME/forms/bug.yml"
  dsm format github --out "$HOME/forms" --types >/dev/null
  [ "$(yq '.type' "$HOME/forms/bug.yml")" = Bug ]
  run dsm format github
  [ "$status" -eq 64 ]
}

@test "the options every tool takes: help, --version, an unknown option or command" {
  run dsm help
  [ "$status" -eq 0 ]
  # core's sectioned help (units/cli/03): commands by name, one line each
  [[ "$output" == *"Commands:"*"list, ls"*"show"* ]]
  [[ "$output" == *"-d, --debug"* ]]
  [[ "$output" == *"dsm help documents"* ]]
  run dsm help documents
  [[ "$output" == *"FORMAT.md"* ]]
  run dsm --version
  [[ "$output" == "dsm "[0-9]* ]]
  run dsm ls --bogus
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown option '--bogus'"* ]]
  run dsm nope
  [ "$status" -eq 64 ]
  run dsm ls a b
  [ "$status" -eq 64 ]
}

@test "list --json is valid JSON: every list key an array, several values each an item (anfs-ay5g)" {
  item acme-m4ny-many "id: acme-m4ny\ntitle: Many\nkind: task\nstate: ready\nunit: alpha\naka: [alpha/02, old-name]\nafter:\n  - acme-k3q7\n  - acme-x9z2\ntags: [ui, cli]\nrepos: [code]\npriority: 1\nassignee: agent-a\nclosed: 2026-12-16\n" "# Many\n"
  run dsm ls --json
  [ "$status" -eq 0 ]
  jq -e . <<< "$output" >/dev/null
  [ "$(jf "$output" '.[] | select(.id == "acme-m4ny") | "\(.aka | join("|")) \(.after | join("|")) \(.tags | join("|")) \(.repos | join("|"))"')" = "alpha/02|old-name acme-k3q7|acme-x9z2 ui|cli code" ]
  [ "$(jf "$output" '.[] | select(.id == "acme-m4ny") | "\(.priority | type) \(.priority) \(.assignee) \(.closed)"')" = "number 1 agent-a 2026-12-16" ]
  [ "$(jf "$output" '[.[] | .aka, .after, .tags, .repos, .blocks, .branches, .commits | type] | unique | join(" ")')" = array ]
  # blocks: the reverse of after
  [ "$(jf "$output" '.[] | select(.id == "acme-k3q7") | .blocks | join(" ")')" = "acme-m4ny acme-x9z2" ]
  [ "$(jf "$output" '.[] | select(.id == "acme-x9z2") | .needs_line')" = "**Needs the person:** a key." ]
}

@test "needs_line is the whole needs paragraph, its hard-wrapped lines joined, to a blank line, a heading or a list item (anfs-xhlj)" {
  item acme-w7p2-wrapped "id: acme-w7p2\ntitle: Wrapped\nkind: task\nstate: draft\nunit: alpha\nneeds: person\n" "# Wrapped\n\n**Needs the person:** answer the questions\n  (or say which host has the docs),\nand choose: (c) or (d).\n\n## Spec\n\nNot this.\n- [ ] nor this\n"
  item acme-l1st-listed "id: acme-l1st\ntitle: Listed\nkind: task\nstate: draft\nunit: alpha\nneeds: person\n" "# Listed\n\n- **Needs the person:** pick one\n  of these\n- not this item\n"
  run dsm ls --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[] | select(.id == "acme-w7p2") | .needs_line')" = "**Needs the person:** answer the questions (or say which host has the docs), and choose: (c) or (d)." ]
  [ "$(jf "$output" '.[] | select(.id == "acme-l1st") | .needs_line')" = "**Needs the person:** pick one of these" ]
  run dsm show acme-w7p2 --json
  [[ "$(jf "$output" '.needs_line')" == *"and choose: (c) or (d)." ]]
}

@test "progress: an item's own docs commit is not progress; code repos only, the item's repos: when it names them (anfs-ay5g)" {
  repo code
  repo other
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code, ~/other, ~/docs]\nprefix: acme\n"
  # the docs commit that writes an item, with its trailer: governed or not, the source never counts
  run dsm new item --kind idea Fresh idea
  f=$(ls items/acme-*-fresh-idea.md); id=$(basename "$f"); id="${id:0:9}"
  git add -- "$f" && git commit -qm "$(printf 'new item\n\nDsm-Item: %s' "$id")"
  git checkout -qb "$id-docs-work" && git checkout -q main
  run dsm ls --json
  [ "$(jf "$output" ".[] | select(.id == \"$id\") | .progress")" = null ]
  run dsm ls --state draft --kind idea
  [[ "$output" == *$'\t'draft$'\t'-$'\t'*"Fresh idea"* ]]
  # a code commit is
  git -C "$HOME/other" commit -q --allow-empty -m "$(printf 'work\n\nDsm-Item: %s' "$id")"
  run dsm ls --json
  [ "$(jf "$output" ".[] | select(.id == \"$id\") | \"\(.progress) \(.merged) \(.commits[0] | sub(\"@.*\"; \"\"))\"")" = "merged 1 other" ]
  # an item that names its repos counts only theirs
  item acme-r3p0-scoped "id: acme-r3p0\ntitle: Scoped\nkind: task\nstate: ready\nrepos: [code]\n"
  git -C "$HOME/other" commit -q --allow-empty -m "$(printf 'elsewhere\n\nDsm-Item: acme-r3p0')"
  git -C "$HOME/other" branch acme-r3p0-other
  run dsm ls --json
  [ "$(jf "$output" '.[] | select(.id == "acme-r3p0") | "\(.progress) \(.branches | length)"')" = "null 0" ]
  git -C "$HOME/code" checkout -qb acme-r3p0-work
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'here\n\nDsm-Item: acme-r3p0')"
  run dsm ls --json
  [ "$(jf "$output" '.[] | select(.id == "acme-r3p0") | "\(.progress) \(.unmerged) \(.branches | join(","))"')" = "active 1 code:acme-r3p0-work" ]
}

@test "a source of the space (source:, anfs-mtsyn): its commits count from the link in the space and from its own path; stores.also is a lint warning" {
  repo lib
  src lib/anfs "$HOME/lib"
  # the space's link to the source, as wsm install makes it, and wsm's row for it
  ln -s "$HOME/lib" "$HOME/spacelib"
  jq --arg d "$HOME/spacelib" '. + [{repository: "acme/lib", status: "clean", space: "acme", path: "lib", dir: $d, role: "code", name: "lib", source: "lib"}]' \
    "$STUB/wsm.json" > "$STUB/wsm.tmp" && mv "$STUB/wsm.tmp" "$STUB/wsm.json"
  printf 'repositories:\n  - {source: lib}\nstores:\n  docs: docs\n' > "$HOME/space.yml"
  rm -f "$HOME/.cache/dsm/stores.tsv"
  git -C "$HOME/lib" commit -q --allow-empty -m "$(printf 'lib work\n\nDsm-Item: acme-k3q7')"
  run dsm show acme-k3q7 --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.merged')" = 1 ]
  # the store is found from either path
  cd "$HOME/lib"
  run dsm list --json
  [ "$(jf "$output" 'map(.id) | index("acme-k3q7") != null')" = true ]
  cd "$HOME/spacelib"
  run dsm list --json
  [ "$(jf "$output" 'map(.id) | index("acme-k3q7") != null')" = true ]
  # the old key: read by nothing, said
  cd "$HOME/docs"
  printf 'repositories: []\nstores:\n  docs: docs\n  also: [lib]\n' > "$HOME/space.yml"
  rm -f "$HOME/.cache/dsm/stores.tsv"
  run dsm lint
  [[ "$output" == *"stores.also is read by nothing now: a source the space works on is a repositories entry, {source: <org>/<label>} (wsm migrate)"* ]]
}

@test "list filters: the toolkit's list flags, comma lists; --needs, --assignee, --priority, --tags" {
  item acme-m4ny-many "id: acme-m4ny\ntitle: Many\nkind: task\nstate: ready\nunit: alpha\ntags: [ui, cli]\npriority: 1\nassignee: agent-a\n"
  run dsm ls --state ready,draft
  [ "${#lines[@]}" -eq 3 ]
  run dsm ls --needs person
  [ "${lines[*]}" = $'acme-x9z2\tbug\tdraft\t-\talpha\tTwo: quoted' ]
  run dsm ls --assignee 'agent*'
  [[ "$output" == acme-m4ny* && "${#lines[@]}" -eq 1 ]]
  run dsm ls --tags cli --priority 1
  [[ "$output" == acme-m4ny* && "${#lines[@]}" -eq 1 ]]
  run dsm ls --state ^done --kind bug,task
  [ "${#lines[@]}" -eq 2 ]
  run dsm ls --nope x
  [ "$status" -eq 64 ]
}

@test "show --json: the list's keys, the commits, the body's sections, the tasks' counts" {
  repo code
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\naka: [alpha/01]\ncreated: 2026-12-01\npriority: 2\n" \
    "# One\n\nIntro.\n\n## Spec\n\nWhen x, it shall y.\n\n## Plan\n\n1. Do it.\n\n## Tasks\n\n- [x] T001 one\n- [ ] T002 two\n\n\`\`\`\n## Not a heading\n- [ ] not a task\n\`\`\`\n\n## Log\n\n### 2026-12-15\n\nStarted.\n"
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'the first part\n\nDsm-Item: acme-k3q7')"
  run dsm show acme-k3q7 --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.priority) \(.tasks_done) \(.tasks_total) \(.merged) \(.unmerged) \(.progress)"')" = "2 1 2 1 0 merged" ]
  [ "$(jf "$output" '.commit_log[0] | "\(.repo) \(.subject) \(.merged)"')" = "code the first part true" ]
  [ "$(jf "$output" '.blocks | join(",")')" = acme-x9z2 ]
  [ "$(jf "$output" '.sections | keys_unsorted | join(",")')" = "spec,plan,tasks,log" ]
  [ "$(jf "$output" '.sections.spec')" = "When x, it shall y." ]
  [[ "$(jf "$output" '.sections.tasks')" == *"## Not a heading"* ]]
  [[ "$(jf "$output" '.body')" == "# One"*"Started." ]]
  [ "$(jf "$output" '.fields.priority')" = 2 ]
  run dsm show acme-k3q7
  [[ "$output" == *"Priority: 2"*"Tasks: 1 of 2 done"* ]]
  [[ "$output" == *"Blocks:"*"acme-x9z2"*"Commits:"*"code@"*"the first part"* ]]
  [[ "$output" != *"## Spec"* ]]
}

# A stub wsm: `wsm repo list --json` prints the repositories (wsm's keys), ignoring its filters
stub_wsm() {
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<STUB
#!/usr/bin/env bash
[[ "\$1 \$2" == "repo list" ]] || exit 64
printf '%s\n' '[{"repository":"acme/docs","status":"clean","space":"acme","path":"docs","dir":"$HOME/docs","role":"docs"},
 {"repository":"acme/code","status":"clean","space":"acme","path":"code","dir":"$HOME/code"},
 {"repository":"two/docs","status":"clean","space":"two","path":"docs","dir":"$HOME/docs"},
 {"repository":"two/more","status":"clean","space":"two","path":"more","dir":"$HOME/more"},
 {"repository":"acme/gone","status":"not installed","space":"acme","path":"gone","dir":null}]'
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/wsm"
}

@test "--repo, --space: list, show, units, lint and store read a source wsm names, from anywhere (the ui's anfs rpc runs in ~)" {
  stub_wsm
  repo code
  cd "$HOME"
  run dsm ls --repo acme/docs
  [ "${#lines[@]}" -eq 3 ]
  run dsm ls --space acme
  [ "${#lines[@]}" -eq 3 ]
  run dsm show acme-k3q7 --repo acme/docs --json
  [ "$(jf "$output" .id)" = acme-k3q7 ]
  run dsm units ls --space acme
  [[ "${lines[0]}" == alpha* ]]
  run dsm lint --repo acme/docs
  [ "$status" -eq 0 ]
  run dsm store show --repo acme/docs --json
  [ "$(jf "$output" .store)" = acme ]
  run dsm store ls --space acme
  [[ "$output" == acme* && "${#lines[@]}" -eq 1 ]]
  # none, not cloned, several, both, a directory too
  run dsm ls --repo acme/nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/nope: no such wsm repository"* ]]
  run dsm ls --repo acme/gone
  [ "$status" -eq 1 ]
  [[ "$output" == *"not cloned here"* ]]
  mkdir -p more/items
  run dsm ls --space two
  [ "$status" -eq 2 ]
  [[ "$output" == *"two/docs, two/more"* ]]
  run dsm ls --space nope
  [ "$status" -eq 1 ]
  run dsm ls --repo acme/docs --space acme
  [ "$status" -eq 64 ]
  run dsm ls docs --repo acme/docs
  [ "$status" -eq 64 ]
  run dsm store show acme --repo acme/docs
  [ "$status" -eq 64 ]
}
