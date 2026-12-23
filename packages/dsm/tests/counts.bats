#!/usr/bin/env bats
# dsm counts (anfs-tfja3): what waits on the person in many stores, in one call, from the stores'
# indexes: the items waiting, the open questions, the notices owed, each a count and its first rows,
# with the store's version and when its index was brought current. The tree is notices.bats's: org
# (its docs: the register), org/marketing, org/tech, org/product (no docs of its own).
# Run: bats packages/dsm/tests/counts.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  export DSM_NOW=1799150400
}

store() {
  local s="$1" p="$2" id="$3" d="spaces/$1/docs"
  shift 3
  repo "$d"
  file "$d/.anfs/store.yml" "prefix: $p\nformat: \"2.1\"\n"
  file "$d/.anfs/id" "$id\n"
  file "$d/README.md" "# $s\n"
  mkdir -p "$HOME/$d/items"
  while [[ $# -ge 2 ]]; do file "$d/$1" "$2"; shift 2; done
  git -C "$HOME/$d" add -A && git -C "$HOME/$d" commit -q -m docs
  wsm_repo "$s/docs" "$d" docs "$s"
}

# item <id> <title> <state> <more front matter, \n-escaped>
item() { printf -- '---\ntype: item\nid: %s\ntitle: %s\nkind: plan\nstate: %s\ncreated: %s\n%s---\n\n# %s\n\nBody.\n' "$1" "$2" "$3" "${5:-2026-12-01}" "${4:-}" "$2"; }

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
  wsm_role org org/docs own
  wsm_role org/marketing org/marketing/docs own org
  wsm_role org/tech org/tech/docs own org
  wsm_role org/product org/docs org org
  local s
  for s in org org/marketing org/tech org/product; do wsm_space "$s" "spaces/$s"; done
  file spaces/org/space.yml 'repositories: []\npolicy: {guard: block, notices: {demand: [org/marketing]}}\n'
  for s in org/marketing org/tech org/product; do file "spaces/$s/space.yml" 'repositories: []\n'; done
  rm -f .cache/dsm/projects.tsv .cache/dsm/stores.tsv
}

@test "counts: what waits, the open questions and the owed notices of each store, as the lists say" {
  tree
  run dsm counts --repo org/marketing/docs --repo org/tech/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map(.repo) | join(",")')" = "org/marketing/docs,org/tech/docs" ]
  [ "$(jf "$output" 'map("\(.waiting.count)/\(.questions.count)/\(.notices.count)") | join(",")')" = "2/1/0,1/0/0" ]
  # the first rows: the longest waiting first, then the more urgent
  [ "$(jf "$output" '.[0].waiting.rows | map(.id) | join(",")')" = "mkt-bbbb,mkt-aaaa" ]
  [ "$(jf "$output" '.[0].questions.rows | map("\(.item) \(.id) \(.prompt)") | join(",")')" = "mkt-aaaa Q1 Ship it?" ]
  # what the lists say
  [ "$(dsm list --repo org/marketing/docs --json | jq '[.[] | select(.needs == "person" and (.state | IN("done", "dropped") | not))] | length')" = 2 ]
  [ "$(dsm question --repo org/marketing/docs --state open --json | jq length)" = 1 ]
  # --limit: the counts stay, the rows are the first n (0: none)
  run dsm counts --repo org/marketing/docs --limit 1 --json
  [ "$(jf "$output" '.[0].waiting | "\(.count) \(.rows | length)"')" = "2 1" ]
  run dsm counts --repo org/marketing/docs --limit 0 --json
  [ "$(jf "$output" '.[0] | "\(.waiting.rows | length) \(.questions.rows | length)"')" = "0 0" ]
  # the text
  run dsm counts --repo org/marketing/docs --repo org/tech/docs
  [[ "$output" == *"org/marketing/docs"* ]]
  [[ "$output" == *"org/tech/docs"* ]]
}

@test "counts: an item whose needs: is a list holding person waits on the person; list --needs person lists it, from the index and the files (anfs-2qwi5)" {
  tree
  local d=spaces/org/marketing/docs
  file "$d/items/mkt-ffff-six.md" "$(item mkt-ffff Six ready 'needs: [person, mkt-dddd]\n' 2026-12-01)"
  file "$d/items/mkt-gggg-seven.md" "$(item mkt-gggg Seven ready 'needs: [mkt-dddd]\n' 2026-12-01)"
  git -C "$d" add -A && git -C "$d" commit -qm more
  run dsm counts --repo org/marketing/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].waiting.count')" = 3 ]
  [ "$(jf "$output" '.[0].waiting.rows | map(.id) | join(",")')" = "mkt-ffff,mkt-bbbb,mkt-aaaa" ]
  local want="mkt-aaaa,mkt-bbbb,mkt-cccc,mkt-ffff"
  [ "$(dsm list --repo org/marketing/docs --needs person --json | jq -r 'map(.id) | sort | join(",")')" = "$want" ]
  [ "$(DSM_INDEX=off dsm list --repo org/marketing/docs --needs person --json | jq -r 'map(.id) | sort | join(",")')" = "$want" ]
}

@test "counts: the notices a store's space owes, from the register; once for the stores of one space" {
  tree
  cd spaces/org/marketing/docs
  id=$(dsm notice post --json 'Brand guideline v2' --summary 'Use it.' --responsible org/tech --consulted org/product | jq -r .result.id)
  cd "$HOME"
  run dsm counts --repo org/tech/docs --repo org/marketing/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].notices | "\(.count) \(.rows[0].id) \(.rows[0].role) \(.rows[0].asker)"')" = "1 $id responsible org/tech" ]
  [ "$(jf "$output" '.[1].notices.count')" = 0 ]
  [ "$(jf "$output" '.[0].notices | has("key")')" = false ]
  # what notice list says of it
  [ "$(dsm notice list --repo org/tech/docs --json | jq '[.[] | select(.owed)] | length')" = 1 ]
  # responded: not owed any more
  dsm notice respond "$id" --space org/tech >/dev/null
  run dsm counts --repo org/tech/docs --json
  [ "$(jf "$output" '.[0].notices.count')" = 0 ]
}

@test "counts: the version moves with the store's commits and what differs from them; indexed_at says when" {
  tree
  v1=$(dsm counts --repo org/tech/docs --json | jq -r '.[0].version')
  [ "$(dsm counts --repo org/tech/docs --json | jq -r '.[0].version')" = "$v1" ]
  [ "$(dsm counts --repo org/tech/docs --json | jq -r '.[0] | .version == "\(.src_head):\(.dirty_hash)"')" = true ]
  [[ "$(dsm counts --repo org/tech/docs --json | jq -r '.[0].indexed_at')" =~ ^20[0-9]{2}-[0-9]{2}-[0-9]{2}T ]]
  [ "$(sqlite3 "$HOME/.cache/dsm/f6g7h8i9j0.sqlite3" "SELECT count(*) FROM meta WHERE key = 'indexed_at'")" = 1 ]
  # a file not yet committed: another version, and it is counted
  file spaces/org/tech/docs/items/tech-ffff-six.md "$(item tech-ffff Six ready 'needs: person\n')"
  run dsm counts --repo org/tech/docs --json
  v2=$(jf "$output" '.[0].version')
  [ "$v2" != "$v1" ]
  [ "$(jf "$output" '.[0].waiting.count')" = 2 ]
  # the same change committed: another version again
  git -C spaces/org/tech/docs add -A && git -C spaces/org/tech/docs commit -q -m six
  [ "$(dsm counts --repo org/tech/docs --json | jq -r '.[0].version')" != "$v2" ]
}

@test "counts: a store that cannot be read is its error, and the others are counted" {
  tree
  run dsm counts --repo org/nowhere/docs --repo org/tech/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | .repo + ": " + (.error | tostring)')" = "org/nowhere/docs: dsm: org/nowhere/docs: no such wsm repository" ]
  [ "$(jf "$output" '.[1].waiting.count')" = 1 ]
  run dsm counts --json
  [ "$status" -eq 64 ]
  run dsm counts --repo org/tech/docs --limit many --json
  [ "$status" -eq 64 ]
}

@test "counts: through the toolkit's API as a read (rpc declares it)" {
  tree
  local argv
  argv=$(dsm __argv counts <<< '{"repo": ["org/tech/docs", "org/marketing/docs"], "limit": 2}' | tr '\0' ' ')
  [ "$argv" = "ok read counts --repo=org/tech/docs --repo=org/marketing/docs --limit=2 " ]
}
