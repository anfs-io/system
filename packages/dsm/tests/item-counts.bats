#!/usr/bin/env bats
# dsm count: the items waiting on the person in many stores, in one call (needs: person, not done
# or dropped), a count and the first rows of each, the longest waiting first; the questions and
# notices are dsm count's (dsm's counts.bats). The tree is dsm's notices.bats's: org (its docs: the
# register), org/marketing, org/tech, org/product (no docs of its own).
# Run: bats packages/dsm/tests/item-counts.bats </dev/null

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
  file "$d/store.yml" "id: $id\nprefix: $p\nformat: \"5\"\n"
  file "$d/README.md" "# $s\n"
  mkdir -p "$HOME/$d/records"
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
    records/mkt-aaaa-one.md "$(item mkt-aaaa One ready 'needs: person\npriority: 2\n' 2026-12-03)" \
    records/mkt-bbbb-two.md "$(item mkt-bbbb Two ready 'needs: person\n' 2026-12-02)" \
    records/mkt-cccc-three.md "$(item mkt-cccc Three done 'needs: person\n' 2026-12-01)" \
    records/mkt-dddd-four.md "$(item mkt-dddd Four draft '' 2026-12-01)" \
    records/mkt-aaaa.qa.yml "$(qa mkt-aaaa 2026-12-04T10:00:00+08:00)"
  store org/tech tech f6g7h8i9j0 records/tech-eeee-five.md "$(item tech-eeee Five ready 'needs: person\npriority: 1\n' 2026-12-02)"
  local s
  for s in org org/marketing org/tech org/product; do wsm_space "$s" "spaces/$s"; done
  # org/product names no docs: it reads its parent's
  file spaces/org/space.yml 'repositories: []\ndsm: {stores: {docs: docs}, notices: {demand: [org/marketing]}}\n'
  for s in org/marketing org/tech; do file "spaces/$s/space.yml" 'repositories: []\ndsm: {stores: {docs: docs}}\n'; done
  file spaces/org/product/space.yml 'repositories: []\n'
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
}

@test "count: the items waiting on the person of each store, the longest waiting first; as the list says" {
  tree
  run dsm count --store org/marketing/docs --store org/tech/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" 'map(.repo) | join(",")')" = "org/marketing/docs,org/tech/docs" ]
  [ "$(jf "$output" 'map("\(.waiting.count)") | join(",")')" = "2,1" ]
  # the first rows: the longest waiting first, then the more urgent
  [ "$(jf "$output" '.[0].waiting.rows | map(.id) | join(",")')" = "mkt-bbbb,mkt-aaaa" ]
  # what the list says
  [ "$(dsm item list --store org/marketing/docs --json | jq '[.[] | select(.needs == "person" and (.state | IN("done", "dropped") | not))] | length')" = 2 ]
  # --limit: the count stays, the rows are the first n (0: none)
  run dsm count --store org/marketing/docs --limit 1 --json
  [ "$(jf "$output" '.[0].waiting | "\(.count) \(.rows | length)"')" = "2 1" ]
  run dsm count --store org/marketing/docs --limit 0 --json
  [ "$(jf "$output" '.[0].waiting.rows | length')" = 0 ]
  run dsm count --store org/marketing/docs --store org/tech/docs
  [[ "$output" == *"org/marketing/docs"* && "$output" == *"org/tech/docs"* ]]
}

@test "count: an item whose needs: is a list holding person waits on the person; list --needs person lists it, from the index and the files (anfs-2qwi5)" {
  tree
  local d=spaces/org/marketing/docs
  file "$d/records/mkt-ffff-six.md" "$(item mkt-ffff Six ready 'needs: [person, mkt-dddd]\n' 2026-12-01)"
  file "$d/records/mkt-gggg-seven.md" "$(item mkt-gggg Seven ready 'needs: [mkt-dddd]\n' 2026-12-01)"
  git -C "$d" add -A && git -C "$d" commit -qm more
  run dsm count --store org/marketing/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0].waiting.count')" = 3 ]
  [ "$(jf "$output" '.[0].waiting.rows | map(.id) | join(",")')" = "mkt-ffff,mkt-bbbb,mkt-aaaa" ]
  local want="mkt-aaaa,mkt-bbbb,mkt-cccc,mkt-ffff"
  [ "$(dsm item list --store org/marketing/docs --needs person --json | jq -r 'map(.id) | sort | join(",")')" = "$want" ]
}
