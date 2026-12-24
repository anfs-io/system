#!/usr/bin/env bats
# The derived ready queue (anfs-rbv2c; FORMAT.md 7.1): blocked and blocked_by from after: (a
# missing, ambiguous or unreachable entry is never satisfied), depth and unblocks N, in list (the
# index's and the files'), show and the ui's reads; dsm list --unblocked (ready, not blocked, by
# priority then unblocks); dsm graph show as layers and Mermaid; [lint: cycle] (and set refusing one) and
# [lint: after]; after: entries of another store (2.11's references), a store not cloned here
# reading as blocked. A temp machine of two top-level spaces: alpha's store holds a chain and a
# fork, beta's one item alpha's wait on.
# Run: bats packages/dsm/tests/graph.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() { dsm_setup; }

# <space> <prefix> <store id> <files: path content ...>: a docs store's clone, committed, and wsm's
# record of it (its space's docs)
store() {
  local s="$1" p="$2" id="$3" d="spaces/$1/docs"
  shift 3
  repo "$d"
  file "$d/.anfs/store.yml" "prefix: $p\n"
  file "$d/.anfs/id" "$id\n"
  while [[ $# -ge 2 ]]; do file "$d/$1" "$2"; shift 2; done
  git -C "$d" add -A && git -C "$d" commit -q -m docs
  wsm_repo "$s/docs" "$d" "$s"
  file "spaces/$s/space.yml" 'repositories: []\ndsm: {stores: {docs: docs}}\n'
}

# <id> <state> <after, as the flow list's text, or ""> [priority] [unit]
item() {
  printf -- '---\ntype: item\nid: %s\ntitle: Item %s\nkind: plan\nstate: %s\n%s%s%screated: 2026-12-0%s\n---\n\n# Item %s\n' \
    "$1" "$1" "$2" "${3:+after: [$3]\n}" "${4:+priority: $4\n}" "${5:+unit: $5\n}" "${6:-1}" "$1"
}

# alpha: a0 (done) <- a1 (ready) <- a2 (ready) <- a3 (draft); a1 <- a4 (ready, P1); a5 (ready, P1,
# alone); a6 (done, after a2: done before it); a7 (ready) after beta's b1 (ready) and a missing id;
# a8 (ready) after beta's b2 (done), qualified; a9 after a store not on this machine
machine() {
  store beta bet bbbbbbbbb1 \
    items/bet-b1b1-beta-one.md "$(item bet-b1b1 ready '')" \
    items/bet-b2b2-beta-two.md "$(item bet-b2b2 done '')"
  store alpha alp aaaaaaaaa1 \
    items/alp-a0a0-zero.md "$(item alp-a0a0 done '')" \
    items/alp-a1a1-one.md "$(item alp-a1a1 ready 'alp-a0a0' 2 core 2)" \
    items/alp-a2a2-two.md "$(item alp-a2a2 ready 'alp-a1a1' 2 core 3)" \
    items/alp-a3a3-three.md "$(item alp-a3a3 draft 'alp-a2a2' '' core)" \
    items/alp-a4a4-four.md "$(item alp-a4a4 ready 'alp-a1a1' 1 core)" \
    items/alp-a5a5-five.md "$(item alp-a5a5 ready '' 1 other 5)" \
    items/alp-a6a6-six.md "$(item alp-a6a6 done 'alp-a2a2')" \
    items/alp-a7a7-seven.md "$(item alp-a7a7 ready 'bet-b1b1, alp-zzzz')" \
    items/alp-a8a8-eight.md "$(item alp-a8a8 ready 'bbbbbbbbb1:bet-b2b2' 3 other 4)" \
    items/alp-a9a9-nine.md "$(item alp-a9a9 ready 'zzzzzzzzz9:zzz-q1q1')" \
    units/core.md '---\ntype: unit\nid: core\nobjective: The core\nstate: active\n---\n\n# core\n' \
    units/other.md '---\ntype: unit\nid: other\nobjective: Others\nstate: active\n---\n\n# other\n'
  rm -f .cache/dsm/projects.tsv .cache/dsm/stores.tsv
}

# Each item's "<id>:<blocked>:<blocked_by joined by +>:<depth>:<unblocks>", in id order
derived() { jf "$1" '[sort_by(.id)[] | "\(.id):\(.blocked):\(.blocked_by | join("+")):\(.depth // "-"):\(.unblocks // "-")"] | join(" ")'; }

@test "list: blocked, blocked_by, depth, unblocks; through a filter; --unblocked; a page's worked out for its rows alone" {
  machine
  run dsm list --repo alpha/docs --json
  [ "$status" -eq 0 ]
  want="alp-a0a0:false::-:- alp-a1a1:false::0:3 alp-a2a2:true:alp-a1a1:1:1 alp-a3a3:true:alp-a2a2:2:0 alp-a4a4:true:alp-a1a1:1:0 alp-a5a5:false::0:0 alp-a6a6:false:alp-a2a2:-:- alp-a7a7:true:bet-b1b1+alp-zzzz:1:0 alp-a8a8:false::0:0 alp-a9a9:true:zzzzzzzzz9:zzz-q1q1:1:0"
  [ "$(derived "$output")" = "$want" ]
  # paged (anfs-2osq0): each page's derived for its rows alone (as dsm show does for one), the
  # same as every item's; the table's too
  local rows="" cur="" out
  while :; do
    run --separate-stderr dsm -d list --repo alpha/docs --json --limit 3 ${cur:+--after "$cur"}
    [[ "$stderr" == *"list: the graph derived for the page's "[0-9]" rows"* && "$stderr" != *"for every item"* ]]
    rows+="$(jq -c '.rows[]' <<< "$output")"$'\n'
    cur=$(jq -r '.next_cursor // empty' <<< "$output")
    [[ -n "$cur" ]] || break
  done
  [ "$(derived "$(jq -sc . <<< "$rows")")" = "$want" ]
  run --separate-stderr dsm -d list --repo alpha/docs --limit 4 --columns=id,blocked,blocked_by,depth,unblocks
  [[ "$stderr" == *"list: the graph derived for the page's 4 rows"* ]]
  [ "$output" = "$(ANFS_TABLE=tsv dsm list --repo alpha/docs --columns=id,blocked,blocked_by,depth,unblocks | head -4)" ]
  # a filter or a sort on a derived key: every item's first, then the page
  run --separate-stderr dsm -d list --repo alpha/docs --unblocked --limit 2 --json
  [[ "$stderr" == *"list: the graph derived for every item"* ]]
  # what can start now (it was dsm next): ready, the first first
  [ "$(jf "$output" '[.rows[].id] | join(" ")')" = "alp-a5a5 alp-a1a1" ]
  run --separate-stderr dsm -d list --repo alpha/docs --sort=-depth,id --limit 2 --columns=id
  [[ "$stderr" == *"list: the graph derived for every item"* ]]
  [ "$output" = $'alp-a3a3\nalp-a2a2' ]
  # the index's rows through a filter
  run dsm list --repo alpha/docs --state ready --unblocked --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a5a5 alp-a1a1 alp-a8a8" ]
  run dsm list --repo alpha/docs --state ready --unblocked --sort=id --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a5a5 alp-a8a8" ]
  run dsm list --repo alpha/docs --state ready --blocked true --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a2a2 alp-a4a4 alp-a7a7 alp-a9a9" ]
  # beta's own: its done item unblocks nothing, its ready one nothing in beta
  run dsm list --repo beta/docs --json
  [ "$(derived "$output")" = "bet-b1b1:false::0:0 bet-b2b2:false::-:-" ]
}

@test "list: an item of another store that is done satisfies after:, once it is (read from its clone)" {
  machine
  run dsm list --repo alpha/docs --json
  [ "$(jf "$output" '.[] | select(.id == "alp-a7a7") | .blocked_by | join(" ")')" = "bet-b1b1 alp-zzzz" ]
  sed -i.bak 's/^state: ready/state: done/' spaces/beta/docs/items/bet-b1b1-beta-one.md && rm spaces/beta/docs/items/*.bak
  run dsm list --repo alpha/docs --json
  # the missing id stays in the way
  [ "$(jf "$output" '.[] | select(.id == "alp-a7a7") | .blocked_by | join(" ")')" = "alp-zzzz" ]
}

@test "list --unblocked: ready and not blocked, by priority, then unblocks, then the oldest" {
  machine
  run dsm list --unblocked --repo alpha/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .id + ":" + ((.priority // "-") | tostring) + ":" + (.unblocks | tostring)] | join(" ")')" = \
    "alp-a5a5:1:0 alp-a1a1:2:3 alp-a8a8:3:0" ]
  run dsm list --unblocked --repo alpha/docs
  [[ "${lines[0]}" == alp-a5a5* ]]
}

@test "show: blocked, depth, unblocks, and why each entry blocks it" {
  machine
  run dsm show alp-a7a7 --repo alpha/docs
  [ "$status" -eq 0 ]
  [[ "$output" == *"Blocked: yes (by 2)"* ]]
  [[ "$output" == *$'Blocked by:\n  - bet-b1b1  (bet:bet-b1b1, ready)\n  - alp-zzzz  (no such item)'* ]]
  run dsm show alp-a9a9 --repo alpha/docs
  [[ "$output" == *"zzzzzzzzz9:zzz-q1q1  (its store is not on this machine)"* ]]
  run dsm show alp-a1a1 --repo alpha/docs --json
  [ "$(jf "$output" '"\(.blocked):\(.blocked_by | length):\(.depth):\(.unblocks)"')" = "false:0:0:3" ]
  run dsm show alp-a1a1 --repo alpha/docs
  [[ "$output" == *"Depth: 0 (can start)"* ]] && [[ "$output" == *"Unblocks: 3"* ]]
  run dsm show alp-a6a6 --repo alpha/docs --json
  [ "$(jf "$output" '"\(.blocked):\(.blocked_by | join(" ")):\(.depth)"')" = "false:alp-a2a2:null" ]
}

@test "graph: an item's both ways, as layers; a unit's; Mermaid" {
  machine
  run dsm graph show alp-a2a2 --repo alpha/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .id + ":" + ((.depth // "-") | tostring) + ":" + (.root | tostring)] | join(" ")')" = \
    "alp-a1a1:0:false alp-a2a2:1:true alp-a3a3:2:false alp-a0a0:-:false alp-a6a6:-:false" ]
  run dsm graph show alp-a2a2 --repo alpha/docs
  [[ "${lines[0]}" =~ ^alp-a1a1[[:space:]]+0[[:space:]]+ready[[:space:]]+3 ]]
  # a unit's: its open items with an edge, by depth then unblocks (the list flag chooses it)
  run dsm graph show --unit core --repo alpha/docs --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a2a2 alp-a4a4 alp-a3a3" ]
  run dsm graph show --repo alpha/docs --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a8a8 alp-a2a2 alp-a4a4 alp-a7a7 alp-a9a9 alp-a3a3" ]
  run dsm graph show alp-a7a7 --repo alpha/docs --format mermaid
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "flowchart LR" ]
  [[ "$output" == *'alp_a7a7["alp-a7a7: Item alp-a7a7<br/>ready, depth 1"]'* ]]
  [[ "$output" == *'x_bet_b1b1(["bet-b1b1: bet:bet-b1b1, ready"]) -.-> alp_a7a7'* ]]
  [[ "$output" == *"class alp_a7a7 blocked"* ]] && [[ "$output" == *"class alp_a7a7 root"* ]]
  run dsm graph show alp-a2a2 --repo alpha/docs --format mermaid
  [[ "$output" == *"alp_a1a1 --> alp_a2a2"* ]] && [[ "$output" == *"alp_a2a2 --> alp_a3a3"* ]]
  run dsm graph show alp-nope --repo alpha/docs
  [ "$status" -eq 1 ]
  run dsm graph show --unit nope --repo alpha/docs
  [ "$status" -eq 1 ]
  run dsm graph show alp-a2a2 --repo alpha/docs --format mermaid --json
  [ "$status" -eq 64 ]
}

@test "validate: [lint: after] a done item before its after; [lint: ref] another store's entries; [lint: cycle]" {
  machine
  run dsm validate spaces/alpha/docs --json
  [ "$(jf "$output" '[.[] | select(.rule == "after") | .file + ":" + .status + ":" + .detail] | join("|")')" = \
    "items/alp-a6a6-six.md:warn:done, but after: alp-a2a2 is not (ready)" ]
  [ "$(jf "$output" '[.[] | select(.rule == "ref") | .status + ":" + .detail] | join("|")')" = \
    "fail:after: alp-zzzz is no item|warn:after: zzzzzzzzz9:zzz-q1q1: store zzzzzzzzz9 is not on this machine (dsm store list): it reads as blocked" ]
  [ "$(jf "$output" '[.[] | select(.rule == "cycle")] | length')" = 0 ]
  # a loop written by hand: a1 after a3 (a3 after a2 after a1)
  d=spaces/alpha/docs
  printf '%b' "$(item alp-a1a1 ready 'alp-a0a0, alp-a3a3' 2 core 2)" > "$d/items/alp-a1a1-one.md"
  run dsm validate "$d" --json
  [ "$status" -eq 1 ]
  [ "$(jf "$output" '[.[] | select(.rule == "cycle") | .file + ":" + .status + ":" + .detail] | join("|")')" = \
    "items/alp-a1a1-one.md:fail:after: a cycle: alp-a1a1 → alp-a3a3 → alp-a2a2 → alp-a1a1 (each after the next): no order can finish it" ]
  run dsm graph show --repo alpha/docs --json
  [ "$(jf "$output" '[.[] | select(.cycle) | .id] | sort | join(" ")')" = "alp-a1a1 alp-a2a2 alp-a3a3" ]
}

@test "set after: another store's item; a cycle refused; new item --after the same" {
  machine
  d=spaces/alpha/docs
  run dsm update alp-a5a5 after=alp-a3a3 --repo alpha/docs
  [ "$status" -eq 0 ]
  grep -qx 'after: \[alp-a3a3\]' "$d/items/alp-a5a5-five.md"
  run dsm update alp-a1a1 after=alp-a3a3 --repo alpha/docs --no-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"after: a cycle: alp-a1a1 after alp-a3a3 → alp-a2a2 → alp-a1a1"* ]]
  run dsm update alp-a5a5 after=alp-a5a5 --repo alpha/docs --no-commit
  [ "$status" -eq 1 ]
  run dsm update alp-a5a5 after=bet-b1b1,bbbbbbbbb1:bet-b2b2 --repo alpha/docs --no-commit
  [ "$status" -eq 0 ]
  grep -qx 'after: \[bet-b1b1, bbbbbbbbb1:bet-b2b2\]' "$d/items/alp-a5a5-five.md"
  run dsm update alp-a5a5 after=bet-zzzz --repo alpha/docs --no-commit
  [ "$status" -eq 1 ]
  run dsm update alp-a5a5 after=zzzzzzzzz9:zzz-q1q1 --repo alpha/docs --no-commit
  [ "$status" -eq 1 ]
  run dsm create --repo alpha/docs --after bet-b1b1 --json 'Waits on beta'
  [ "$status" -eq 0 ]
  grep -qx 'after: \[bet-b1b1\]' "$(jf "$output" .result.path)"
}

@test "search: one quoted phrase of several words that finds nothing says so" {
  store gamma gmm ccccccccc1 items/gmm-g1g1-a-thing.md '---\ntype: item\nid: gmm-g1g1\ntitle: Kit backlog gears\nkind: idea\nstate: draft\n---\n\n# Kit backlog gears\n'
  rm -f .cache/dsm/projects.tsv .cache/dsm/stores.tsv
  run --separate-stderr dsm search --repo gamma/docs --here 'gears backlog kit'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *'nothing has "gears backlog kit" as one phrase'*"dsm search gears backlog kit"* ]]
  run --separate-stderr dsm search --repo gamma/docs --here '"gears backlog kit"'
  [[ "$stderr" == *'nothing has "gears backlog kit" as one phrase'*"dsm search gears backlog kit)"* ]]
  run --separate-stderr dsm search --repo gamma/docs --here gears backlog kit
  [[ "$output" == *gmm-g1g1* ]] && [ -z "$stderr" ]
  # one word, nothing found: no note
  run --separate-stderr dsm search --repo gamma/docs --here nothingatall
  [ -z "$stderr" ]
}
