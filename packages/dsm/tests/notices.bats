#!/usr/bin/env bats
# The register (anfs-zil8n; anfs-ici0c "The register", "Where the register lives"; FORMAT.md 2.12):
# notices posted to the register a space resolves to (the top's docs store by default), RACI per
# notice, each addressed space's status computed from its response (a Q&A sidecar) and its items
# (refs: to the notice, every store's index), the register in order and what is in force. A temp
# tree: org (its docs: the register; its policy grants org/marketing), org/marketing (its own
# docs, the brand guideline), org/tech (its own docs), org/product (no docs: it reads org's).
# Run: bats packages/dsm/tests/notices.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() {
  dsm_setup
  # 2027-01-05 12:00 UTC
  export _DSM_NOW=1799150400
}

# <space> <prefix> <store id> <files: path content ...>: a docs store of <space>, committed
store() {
  local s="$1" p="$2" id="$3" d="spaces/$1/docs"
  shift 3
  repo "$d"
  file "$d/.anfs/store.yml" "prefix: $p\n"
  file "$d/.anfs/id" "$id\n"
  file "$d/README.md" "# $s\n"
  printf 'format: "3.1"\n' >> "$d/.anfs/store.yml"
  mkdir -p "$HOME/$d/items"
  while [[ $# -ge 2 ]]; do file "$d/$1" "$2"; shift 2; done
  git -C "$HOME/$d" add -A && git -C "$HOME/$d" commit -q -m docs
  wsm_repo "$s/docs" "$d" "$s"
}

item() { printf -- '---\ntype: item\nid: %s\ntitle: %s\nkind: plan\nstate: %s\n%s---\n\n# %s\n\n%s\n' "$1" "$2" "${3:-ready}" "${5:-}" "$2" "${4:-}"; }

tree() {
  store org org a1b2c3d4e5
  store org/marketing mkt m1m2m3m4m5 items/mkt-br4n-brand-guideline.md "$(item mkt-br4n 'Brand guideline' ready 'The logo and its colours.')"
  store org/tech tech f6g7h8i9j0
  local s
  for s in org org/marketing org/tech org/product; do wsm_space "$s" "spaces/$s"; done
  # the top grants marketing the right to demand of every department; org/product names no docs:
  # it reads its parent's
  file spaces/org/space.yml 'repositories: []\ndsm: {stores: {docs: docs}, notices: {demand: [org/marketing]}}\n'
  for s in org/marketing org/tech; do file "spaces/$s/space.yml" 'repositories: []\ndsm: {stores: {docs: docs}}\n'; done
  file spaces/org/product/space.yml 'repositories: []\n'
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
}

# An item of org/tech acting on notice <id>, in state <state>, committed
acts() {
  file spaces/org/tech/docs/items/tech-a1a1-apply-the-brand.md "$(item tech-a1a1 'Apply the brand' "$2" 'The pages follow it.' "refs: [{store_id: a1b2c3d4e5, record_id: $1}]\n")"
  git -C spaces/org/tech/docs add -A && git -C spaces/org/tech/docs commit -q -m "tech: the brand"
}

@test "ids: a store that is a docs store and the register both gives an item no notice's id, a notice no item's (anfs-2qwi5)" {
  tree
  cd spaces/org/docs
  _DSM_ID_TRY=aaaaaaaaaa run dsm notice post --json 'A notice' --summary 'Its summary.' --responsible org/tech
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .result.id)" = aaaaaaaaaa ]
  [ -f notices/aaaaaaaaaa.yml ]
  # the item's id skips the notice's
  printf -- '---\ntype: item\ntitle: An item\nkind: task\nstate: draft\n---\n\n# An item\n' > "$BATS_TEST_TMPDIR/item.md"
  _DSM_ID_TRY="aaaaaaaaaa bbbbbbbbbb" run dsm create --type items --from "$BATS_TEST_TMPDIR/item.md" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .result.id)" = bbbbbbbbbb ]
  git add -A && git commit -qm item
  # and the notice's the item's
  _DSM_ID_TRY="bbbbbbbbbb cccccccccc" run dsm notice post --json 'Another' --summary 'Its summary.' --responsible org/tech
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .result.id)" = cccccccccc ]
}

@test "post: a child's notice with Responsible and Consulted peers, in the top's register, one commit" {
  tree
  cd spaces/org/marketing/docs
  run dsm notice post --json 'Brand guideline v2' --summary 'Use the new logo from 1 February.' \
    --document mkt-br4n --responsible org/tech --consulted org/product
  [ "$status" -eq 0 ]
  local id; id=$(jf "$output" .result.id)
  [[ "$id" =~ ^[0-9a-z]{10}$ ]]
  [ "$(jf "$output" '.result | .state + "|" + .poster_id + "|" + .register')" = "final|org/marketing|org" ]
  # in the register (org's docs), the notice and its responses' sidecar, one commit with the trailer
  local reg="$HOME/spaces/org/docs"
  [ -f "$reg/notices/$id.yml" ] && [ -f "$reg/notices/$id.qa.yml" ]
  [ "$(git -C "$reg" log -1 --format=%B)" = "notice $id: Brand guideline v2 (final)"$'\n\n'"Dsm-Item: $id" ]
  [ "$(git -C "$reg" show --name-only --format= HEAD | sort | tr '\n' ' ')" = "notices/$id.qa.yml notices/$id.yml " ]
  [ "$(yq -r '.document.store_id + ":" + .document.record_id' "$reg/notices/$id.yml")" = "m1m2m3m4m5:mkt-br4n" ]
  [ "$(yq -r '.accountable_ids[0] + " " + .responsible_ids[0] + " " + .consulted_ids[0] + " " + .audience' "$reg/notices/$id.yml")" = "org/marketing org/tech org/product all" ]
  # the statuses: owed, none given yet
  run dsm notice show "$id" --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.statuses[] | .space + ":" + .role + ":" + (.status // "-")] | join(",")')" = \
    "org/tech:responsible:pending,org/product:consulted:pending,org/marketing:accountable:-" ]
  [ "$(jf "$output" '.role + "|" + (.pending | tostring)')" = "accountable|2" ]
  # the register's validate is clean
  run dsm validate --store org/docs
  [ "$status" -eq 0 ]
}

@test "statuses: Consulted respond through the sidecar; Responsible act through an item's refs:" {
  tree
  cd spaces/org/marketing/docs
  local id; id=$(dsm notice post --json 'Brand guideline v2' --summary 'Use it.' --responsible org/tech --consulted org/product | jq -r .result.id)
  cd "$HOME"
  # product (no docs of its own) owes a response
  run dsm notice list --space org/product --json
  [ "$(jf "$output" '.[0] | .role + "|" + .status + "|" + (.owed | tostring)')" = "consulted|pending|true" ]
  run dsm notice respond "$id" --space org/product --comment 'Fine; the icons need a week.'
  [ "$status" -eq 0 ]
  [ "$(git -C spaces/org/docs log -1 --format=%s)" = "notice $id: org/product (consulted) commented" ]
  [[ "$(git -C spaces/org/docs log -1 --format=%B)" == *"Dsm-Item: $id"* ]]
  run dsm notice list --space org/product --json
  [ "$(jf "$output" '.[0] | .status + "|" + (.owed | tostring)')" = "commented|false" ]
  # tech acknowledges, then acts: an item of its own whose refs: names the notice
  run dsm notice respond "$id" --space org/tech
  [ "$(dsm notice list --space org/tech --json | jq -r '.[0].status')" = acknowledged ]
  acts "$id" ready
  run dsm notice show "$id" --space org/tech --json
  [ "$(jf "$output" '[.statuses[] | .space + ":" + (.status // "-")] | join(",")')" = "org/tech:acting,org/product:commented,org/marketing:-" ]
  [ "$(jf "$output" '.statuses[0].items[0] | .id + "|" + .state')" = "tech-a1a1|ready" ]
  [ "$(jf "$output" '[.uptake[] | .id + "@" + .store] | join(",")')" = "tech-a1a1@tech" ]
  acts "$id" done
  [ "$(dsm notice show "$id" --space org/tech --json | jq -r '.statuses[0].status')" = done ]
  # the item's own refs: resolve to the notice (validate), and its show names it
  run dsm validate --store org/tech/docs
  [ "$status" -eq 0 ]
  run dsm show tech-a1a1 --store org/tech/docs --json
  [ "$(jf "$output" '.refs[0] | .id + "|" + .type + "|" + .title')" = "$id|notice|Brand guideline v2" ]
  # the text view
  run dsm notice show "$id" --space org/tech
  [[ "$output" == *"  - responsible  org/tech  done  (tech-a1a1 done)"* ]]
  [[ "$output" == *'  - consulted  org/product  commented  "Fine; the icons need a week."'* ]]
  # the sidecar is the panel's: --question answers it too
  run dsm notice respond "$id" --space org/product --question Q2 --comment -
  [ "$(dsm notice show "$id" --space org/product --json | jq -r '.statuses[1].status')" = acknowledged ]
  # a space that owes nothing has nothing to respond to
  run dsm notice respond "$id" --space org
  [ "$status" -eq 1 ] && [[ "$output" == *"is not Responsible or Consulted"* ]]
}

@test "who may post: anyone informs; demanding needs authority (an ancestor) or a policy grant" {
  tree
  # tech is not above marketing, and nothing grants it: refused, nothing written
  run dsm notice post 'Use our API' --summary 'x' --space org/tech --responsible org/marketing
  [ "$status" -eq 1 ]
  [[ "$output" == *"org/tech may not name org/marketing Responsible or Consulted"* ]]
  [ ! -d spaces/org/docs/notices ]
  # informing is anyone's
  run dsm notice post 'Our API is up' --summary 'x' --space org/tech --informed org/marketing
  [ "$status" -eq 0 ]
  # an ancestor may demand of anyone below it
  run dsm notice post 'Quarterly plans' --summary 'x' --space org --responsible org/tech,org/marketing --consulted org/product
  [ "$status" -eq 0 ]
  # a grant in the target's own policy (or one above it)
  file spaces/org/marketing/space.yml 'repositories: []\ndsm: {stores: {docs: docs}, notices: {demand: [org/tech]}}\n'
  run dsm notice post 'Use our API' --summary 'x' --space org/tech --consulted org/marketing
  [ "$status" -eq 0 ]
  # a space named twice, or no such space: usage
  run dsm notice post 'x' --summary 'x' --space org --responsible org/tech --consulted org/tech
  [ "$status" -eq 64 ]
  run dsm notice post 'x' --summary 'x' --space org --informed org/nowhere
  [ "$status" -eq 1 ] && [[ "$output" == *"org/nowhere: no such space"* ]]
}

@test "the register in order; in force: final, not superseded or expired, visible to the asker" {
  tree
  local v1 v2 old tech
  # posted in this order, a minute apart (the register's order is publication's)
  old=$(_DSM_NOW=1798675200 dsm notice post --json 'Holiday logo' --summary 'For December.' --space org/marketing --expires 2027-01-01 | jq -r .result.id)
  v1=$(_DSM_NOW=$(( _DSM_NOW - 180 )) dsm notice post --json 'Brand guideline' --summary 'v1' --space org/marketing | jq -r .result.id)
  tech=$(_DSM_NOW=$(( _DSM_NOW - 120 )) dsm notice post --json 'Deploy freeze' --summary 'Tech only.' --space org --audience org/tech | jq -r .result.id)
  # a proposal supersedes v1 only once it is final
  v2=$(_DSM_NOW=$(( _DSM_NOW - 60 )) dsm notice post --json 'Brand guideline v2' --summary 'v2' --space org/marketing --supersedes "$v1" --comment-by 2027-01-20 --consulted org/product | jq -r .result.id)
  run dsm notice list --space org/product --json
  [ "$(jf "$output" '[.[] | .id + ":" + .state] | join(",")')" = "$old:expired,$v1:final,$tech:final,$v2:proposed" ]
  [ "$(jf "$output" '[.[] | select(.in_force) | .id] | join(",")')" = "$v1" ]
  # visibility: a notice to tech is in force for tech, and for the top above it; not for a peer
  [ "$(dsm notice list --space org/tech --in-force --json | jq -r 'map(.id) | join(",")')" = "$v1,$tech" ]
  [ "$(dsm notice list --space org --in-force --json | jq -r 'map(.id) | join(",")')" = "$v1,$tech" ]
  # held while the comment period is open and product has not answered
  run dsm notice finalize "$v2" --space org/marketing
  [ "$status" -eq 1 ] && [[ "$output" == *"held until 2027-01-20: org/product (Consulted)"* ]]
  # only the poster (or a space above it) makes it final
  dsm notice respond "$v2" --space org/product
  run dsm notice finalize "$v2" --space org/tech
  [ "$status" -eq 1 ] && [[ "$output" == *"is org/marketing's"* ]]
  run dsm notice finalize "$v2" --space org/marketing
  [ "$status" -eq 0 ]
  run dsm notice list --space org/product --json
  [ "$(jf "$output" '[.[] | .id + ":" + .state] | join(",")')" = "$old:expired,$v1:superseded,$tech:final,$v2:final" ]
  [ "$(jf "$output" '[.[] | select(.in_force) | .id] | join(",")')" = "$v2" ]
  [ "$(jf "$output" ".[1].superseded_by | join(\",\")")" = "$v2" ]
  # before its expiry the old one was in force
  [ "$(_DSM_NOW=1798675200 dsm notice list --space org/product --json | jq -r --arg o "$old" '.[] | select(.id == $o) | .state')" = final ]
  # a withdrawal: the poster's, kept in the register, out of force
  run dsm notice withdraw "$v2" --space org/tech
  [ "$status" -eq 1 ]
  run dsm notice withdraw "$v2" --space org/marketing --reason 'v3 is coming'
  [ "$status" -eq 0 ]
  run dsm notice list --space org/product --state withdrawn
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "$v2"$'\t'withdrawn* ]]
  # the table: ID STATE DATE POSTED_BY ROLE STATUS TITLE; v1 in force again (what superseded it is withdrawn)
  run dsm notice list --space org/product
  [ "${lines[1]}" = "$v1"$'\t'"final"$'\t'"2027-01-05"$'\t'"org/marketing"$'\t'"-"$'\t'"-"$'\t'"Brand guideline" ]
  # validate: the register clean; a notice written by hand that is wrong is found
  run dsm validate --store org/docs
  [ "$status" -eq 0 ]
  file spaces/org/docs/notices/org-zzzz.yml 'type: notice\nid: org-zzzz\ntitle: x\nstate: superseded\nsuperseded_id: org-nope\n'
  run dsm validate --store org/docs --json
  [ "$status" -eq 1 ]
  [ "$(jf "$output" '[.[] | select(.rule == "notice") | .detail] | join("|")')" = \
    "posted_at: missing|poster_id: missing|state: superseded: one of proposed, final, withdrawn (superseded and expired are read, not written)|summary: missing|superseded_id: org-nope: no notice of this register" ]
}

@test "search finds notices; the url is the register's page" {
  tree
  local id
  id=$(dsm notice post --json 'Brand guideline' --summary 'The typeface is Inter.' --space org/marketing | jq -r .result.id)
  run dsm search typeface --store org/tech/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .type + ":" + .ref + ":" + .store] | join(",")')" = "notice:$id:org" ]
  ANFS_DSM_UI_URL=http://ui.test run dsm notice show "$id" --space org/tech --url
  [ "$output" = "http://ui.test/org/register/$id" ]
  # an empty register says so; its list is []
  run dsm notice list --space org/tech --in-force --state proposed --json
  [ "$output" = "[]" ]
}

@test "the register's reads come from its index (each refreshed first)" {
  tree
  local v1 v2 tech db="$HOME/.cache/anfs/tools/dsm/a1b2c3d4e5.sqlite3"
  v1=$(_DSM_NOW=$(( _DSM_NOW - 180 )) dsm notice post --json 'Brand guideline' --summary $'v1\nwith a second line' --space org/marketing | jq -r .result.id)
  tech=$(_DSM_NOW=$(( _DSM_NOW - 120 )) dsm notice post --json 'Deploy freeze' --summary 'Tech only.' --space org --audience org/tech --responsible org/tech | jq -r .result.id)
  v2=$(_DSM_NOW=$(( _DSM_NOW - 60 )) dsm notice post --json 'Brand guideline v2' --summary 'v2' --space org/marketing --supersedes "$v1" --comment-by 2027-01-20 --consulted org/product | jq -r .result.id)
  dsm notice respond "$v2" --space org/product --comment 'Fine.' >/dev/null
  # the spaces' tree is the store finder's cache's (#t lines), not wsm's each read
  grep -q $'^#t org/product\x1forg\x1forg/docs\x1f' .cache/anfs/tools/dsm/stores.tsv
  # every read, from the index: what each says of the three
  [ "$(dsm notice list --space org/product --json | jq -c 'map("\(.id) \(.state) \(.role) \(.status) \(.visible) \(.in_force) \(.superseded_by | join("+"))")')" = \
    "[\"$v1 final null null true true $v2\",\"$tech final null null false false \",\"$v2 proposed consulted commented true false \"]" ]
  [ "$(dsm notice list --space org/tech --in-force --json | jq -c 'map("\(.id) \(.role) \(.status) \(.owed)")')" = "[\"$v1 null null false\",\"$tech responsible pending true\"]" ]
  [ "$(dsm notice list --space org/product | awk -F'\t' '{ print $1 " " $2 " " $6 " " $7 }')" = \
    "$v1 final - Brand guideline"$'\n'"$tech final - Deploy freeze"$'\n'"$v2 proposed commented Brand guideline v2" ]
  [ "$(dsm notice show "$v2" --space org/product --json | jq -c '[.summary, .superseded_id, .comment_open, (.statuses | map("\(.space):\(.status)")), (.questions | map("\(.id):\(.value):\(.note)"))]')" = \
    "[\"v2\",\"$v1\",true,[\"org/product:commented\",\"org/marketing:null\"],[\"Q1:true:Fine.\"]]" ]
  run dsm notice show "$v2" --space org/product
  [[ "$output" == *"Title: Brand guideline v2"*"Supersedes: $v1"*"You: org/product (consulted, commented)"*'consulted  org/product  commented  "Fine."'* ]]
  [ "$(dsm notice list --space org/product --json | jq -r --arg v "$v1" '.[] | select(.id == $v) | .summary')" = "v1 with a second line" ]
  run dsm notice show "$tech" --space org/tech
  [[ "$output" == *"Title: Deploy freeze"*"You: org/tech (responsible, pending)"*"next: dsm notice respond $tech --space org/tech"* ]]
  # the index holds each notice whole, and the responses' sidecars
  [ "$(sqlite3 "$db" "SELECT count(*) FROM notices WHERE data IS NOT NULL; SELECT group_concat(notice_id) FROM notice_responses;" | tr '\n' ' ')" = "3 $tech,$v2 " ]
  # a response not committed yet is read (the working tree's), as dsm list reads an item's
  dsm notice respond "$tech" --space org/tech --no-commit >/dev/null
  [ -n "$(git -C spaces/org/docs status --porcelain -- "notices/$tech.qa.yml")" ]
  [ "$(dsm notice show "$tech" --space org/tech --json | jq -r '.statuses[0].status')" = acknowledged ]
  # a notice changed by hand in the working tree: the index follows it
  yq -i '.title = "Deploy freeze, extended"' "spaces/org/docs/notices/$tech.yml"
  [ "$(dsm notice list --space org/tech --json | jq -r --arg t "$tech" '.[] | select(.id == $t) | .title')" = "Deploy freeze, extended" ]
  [ "$(sqlite3 "$db" "SELECT json_extract(data, '\$.title') FROM notices WHERE id = '$tech';")" = "Deploy freeze, extended" ]
  # counts' notices are the register's, from the index too
  run dsm count --store org/tech/docs --json
  [ "$(jf "$output" '.[0].notices.count')" = 0 ]
  # a cache an older dsm wrote (its head v1, no tree's lines) is found again
  { echo '#dsm stores v1'; grep -v '^#t \|^#dsm ' .cache/anfs/tools/dsm/stores.tsv; } > stores.old && mv stores.old .cache/anfs/tools/dsm/stores.tsv
  touch -t 203001010000 .cache/anfs/tools/dsm/stores.tsv
  [ "$(dsm notice list --space org/product --in-force --json | jq -r 'map(.id) | join(",")')" = "$v1" ]
  [ "$(head -1 .cache/anfs/tools/dsm/stores.tsv)" = '#dsm stores v2' ]
  grep -q '^#t org/product' .cache/anfs/tools/dsm/stores.tsv
}
