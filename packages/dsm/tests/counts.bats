#!/usr/bin/env bats
# dsm count (anfs-tfja3): what waits on the person in many stores, in one call, from the stores'
# indexes: the open questions, the notices owed, each a count and its first rows (the items waiting
# are wim count's: wim's counts.bats),
# with the store's version and when its index was brought current. The tree is notices.bats's: org
# (its docs: the register), org/marketing, org/tech, org/product (no docs of its own).
# Run: bats packages/dsm/tests/counts.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  export _DSM_NOW=1799150400
}

store() {
  local s="$1" p="$2" id="$3" d="spaces/$1/docs"
  shift 3
  repo "$d"
  file "$d/.anfs/store.yml" "prefix: $p\nformat: \"3.1\"\n"
  file "$d/.anfs/id" "$id\n"
  file "$d/README.md" "# $s\n"
  mkdir -p "$HOME/$d/items"
  while [[ $# -ge 2 ]]; do file "$d/$1" "$2"; shift 2; done
  git -C "$HOME/$d" add -A && git -C "$HOME/$d" commit -q -m docs
  wsm_repo "$s/docs" "$d" "$s"
}

# item <id> <title> <state> <more front matter, \n-escaped>
item() { printf -- '---\ntype: item\nid: %s\ntitle: %s\nkind: plan\nstate: %s\ncreated_at: %s\n%s---\n\n# %s\n\nBody.\n' "$1" "$2" "$3" "${5:-2026-12-01}" "${4:-}" "$2"; }

# a Q&A sidecar of <item> with two questions asked at <time>, the first open
qa() { printf 'type: qa\nitem: %s\nrounds:\n  - round: 1\n    asked_by: {harness: agent-a, session: s1}\n    asked_at: "%s"\n    questions:\n      - id: Q1\n        prompt: Ship it?\n        type: bool\n        state: open\n      - id: Q2\n        prompt: Which?\n        type: text\n        state: answered\n        value: this\n        answered_by: human:x\n        answered_at: "%s"\n' "$1" "$2" "$2"; }

tree() {
  store org org a1b2c3d4e5
  store org/marketing mkt m1m2m3m4m5 \
    items/mkt-aaaa-one.md "$(item mkt-aaaa One ready 'needs: person\npriority: 2\n' 2026-12-03)" \
    items/mkt-bbbb-two.md "$(item mkt-bbbb Two ready 'needs: person\n' 2026-12-02)" \
    items/mkt-cccc-three.md "$(item mkt-cccc Three done 'needs: person\n' 2026-12-01)" \
    items/mkt-dddd-four.md "$(item mkt-dddd Four draft '' 2026-12-01)" \
    items/mkt-aaaa.qa.yml "$(qa mkt-aaaa 2026-12-04T10:00:00+08:00)"
  store org/tech tech f6g7h8i9j0 items/tech-eeee-five.md "$(item tech-eeee Five ready 'needs: person\npriority: 1\n' 2026-12-02)"
  local s
  for s in org org/marketing org/tech org/product; do wsm_space "$s" "spaces/$s"; done
  # org/product names no docs: it reads its parent's
  file spaces/org/space.yml 'repositories: []\ndsm: {stores: {docs: docs}, notices: {demand: [org/marketing]}}\n'
  for s in org/marketing org/tech; do file "spaces/$s/space.yml" 'repositories: []\ndsm: {stores: {docs: docs}}\n'; done
  file spaces/org/product/space.yml 'repositories: []\n'
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
}

@test "counts: the open questions and the owed notices of each store, as the lists say; no items waiting (wim count's)" {
  tree
  run dsm count --store org/marketing/docs --store org/tech/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map(.repo) | join(",")')" = "org/marketing/docs,org/tech/docs" ]
  [ "$(jf "$output" 'map("\(.questions.count)/\(.notices.count)") | join(",")')" = "1/0,0/0" ]
  [ "$(jf "$output" 'map(has("waiting")) | any')" = false ]
  [ "$(jf "$output" '.[0].questions.rows | map("\(.record_id) \(.id) \(.prompt)") | join(",")')" = "mkt-aaaa Q1 Ship it?" ]
  # what the list says
  [ "$(dsm question list --store org/marketing/docs --state open --json | jq length)" = 1 ]
  # --limit: the counts stay, the rows are the first n (0: none)
  run dsm count --store org/marketing/docs --limit 0 --json
  [ "$(jf "$output" '.[0].questions | "\(.count) \(.rows | length)"')" = "1 0" ]
  # the text
  run dsm count --store org/marketing/docs --store org/tech/docs
  [[ "$output" == *"org/marketing/docs"* ]]
  [[ "$output" == *"org/tech/docs"* ]]
}

@test "counts: the notices a store's space owes, from the register; once for the stores of one space" {
  tree
  cd spaces/org/marketing/docs
  id=$(dsm notice post --json 'Brand guideline v2' --summary 'Use it.' --responsible org/tech --consulted org/product | jq -r .result.id)
  cd "$HOME"
  run dsm count --store org/tech/docs --store org/marketing/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].notices | "\(.count) \(.rows[0].id) \(.rows[0].role) \(.rows[0].asker)"')" = "1 $id responsible org/tech" ]
  [ "$(jf "$output" '.[1].notices.count')" = 0 ]
  [ "$(jf "$output" '.[0].notices | has("key")')" = false ]
  # what notice list says of it
  [ "$(dsm notice list --store org/tech/docs --json | jq '[.[] | select(.owed)] | length')" = 1 ]
  # responded: not owed any more
  dsm notice respond "$id" --space org/tech >/dev/null
  run dsm count --store org/tech/docs --json
  [ "$(jf "$output" '.[0].notices.count')" = 0 ]
}

@test "counts: the version moves with the store's commits and what differs from them; indexed_at says when" {
  tree
  v1=$(dsm count --store org/tech/docs --json | jq -r '.[0].version')
  [ "$(dsm count --store org/tech/docs --json | jq -r '.[0].version')" = "$v1" ]
  [ "$(dsm count --store org/tech/docs --json | jq -r '.[0] | .version == "\(.source_head):\(.dirty_hash)"')" = true ]
  [[ "$(dsm count --store org/tech/docs --json | jq -r '.[0].indexed_at')" =~ ^20[0-9]{2}-[0-9]{2}-[0-9]{2}T ]]
  [ "$(sqlite3 "$HOME/.cache/anfs/tools/dsm/f6g7h8i9j0.sqlite3" "SELECT count(*) FROM internal_metadata WHERE key = 'built_at'")" = 1 ]
  # a file not yet committed: another version, and it is counted
  file spaces/org/tech/docs/items/tech-ffff-six.md "$(item tech-ffff Six ready 'needs: person\n')"
  run dsm count --store org/tech/docs --json
  v2=$(jf "$output" '.[0].version')
  [ "$v2" != "$v1" ]
  # the same change committed: another version again
  git -C spaces/org/tech/docs add -A && git -C spaces/org/tech/docs commit -q -m six
  [ "$(dsm count --store org/tech/docs --json | jq -r '.[0].version')" != "$v2" ]
}

@test "counts: a store that cannot be read is its error, and the others are counted" {
  tree
  run dsm count --store org/nowhere/docs --store org/tech/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | .repo + ": " + (.error | tostring)')" = "org/nowhere/docs: dsm: org/nowhere/docs: no such store (--store takes its id, its wsm repository id or its label)" ]
  [ "$(jf "$output" '.[1].questions.count')" = 0 ]
  run dsm count --json
  [ "$status" -eq 64 ]
  run dsm count --store org/tech/docs --limit many --json
  [ "$status" -eq 64 ]
}

@test "counts: through the toolkit's API as a read (rpc declares it)" {
  tree
  local argv
  argv=$(dsm __argv count <<< '{"store": ["org/tech/docs", "org/marketing/docs"], "limit": 2}' | tr '\0' ' ')
  [ "$argv" = "ok read  count --store=org/tech/docs --store=org/marketing/docs --limit=2 " ]
}
