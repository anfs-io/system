#!/usr/bin/env bats
# The derived ready queue (anfs-rbv2c; FORMAT.md 7.1): blocked from blocked_by_ids (a
# missing, ambiguous or unreachable entry is never satisfied), depth and unblocks N, in list (the
# index's and the files'), show and the ui's reads; dsm item list --unblocked (ready, not blocked, by
# priority then unblocks); dsm item graph show as layers and Mermaid; [lint: cycle] (and set refusing one) and
# [lint: blocked-by]; blocked_by_ids entries of another store (2.11's references), a store not cloned here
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
  file "$d/store.yml" "id: $id\nprefix: $p\n"
  while [[ $# -ge 2 ]]; do file "$d/$1" "$2"; shift 2; done
  git -C "$d" add -A && git -C "$d" commit -q -m docs
  wsm_repo "$s/docs" "$d" "$s"
  file "spaces/$s/space.yml" 'repositories: []\ndsm: {stores: {docs: docs}}\n'
}

# <id> <state> <blocked_by_ids, as the flow list's text, or ""> [priority] [unit]
item() {
  printf -- '---\ntype: item\nid: %s\ntitle: Item %s\nkind: plan\nstate: %s\n%s%s%screated_at: 2026-12-0%s\n---\n\n# Item %s\n' \
    "$1" "$1" "$2" "${3:+blocked_by_ids: [$3]\n}" "${4:+priority: $4\n}" "${5:+unit_id: $5\n}" "${6:-1}" "$1"
}

# alpha: a0 (done) <- a1 (ready) <- a2 (ready) <- a3 (draft); a1 <- a4 (ready, P1); a5 (ready, P1,
# alone); a6 (done, after a2: done before it); a7 (ready) after beta's b1 (ready) and a missing id;
# a8 (ready) after beta's b2 (done), qualified; a9 after a store not on this machine
machine() {
  store beta bet bbbbbbbbb1 \
    records/bet-b1b1-beta-one.md "$(item bet-b1b1 ready '')" \
    records/bet-b2b2-beta-two.md "$(item bet-b2b2 done '')"
  store alpha alp aaaaaaaaa1 \
    records/alp-a0a0-zero.md "$(item alp-a0a0 done '')" \
    records/alp-a1a1-one.md "$(item alp-a1a1 ready 'alp-a0a0' 2 core 2)" \
    records/alp-a2a2-two.md "$(item alp-a2a2 ready 'alp-a1a1' 2 core 3)" \
    records/alp-a3a3-three.md "$(item alp-a3a3 draft 'alp-a2a2' '' core)" \
    records/alp-a4a4-four.md "$(item alp-a4a4 ready 'alp-a1a1' 1 core)" \
    records/alp-a5a5-five.md "$(item alp-a5a5 ready '' 1 other 5)" \
    records/alp-a6a6-six.md "$(item alp-a6a6 done 'alp-a2a2')" \
    records/alp-a7a7-seven.md "$(item alp-a7a7 ready 'bet-b1b1, alp-zzzz')" \
    records/alp-a8a8-eight.md "$(item alp-a8a8 ready 'bbbbbbbbb1:bet-b2b2' 3 other 4)" \
    records/alp-a9a9-nine.md "$(item alp-a9a9 ready 'zzzzzzzzz9:zzz-q1q1')" \
    records/core.md '---\ntype: document\nkind: unit\nid: core\nobjective: The core\nstate: active\n---\n\n# core\n' \
    records/other.md '---\ntype: document\nkind: unit\nid: other\nobjective: Others\nstate: active\n---\n\n# other\n'
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
}

# Each item's "<id>:<blocked>:<blocked_by_ids joined by +>:<depth>:<unblocks>", in id order
derived() { jf "$1" '[sort_by(.id)[] | "\(.id):\(.blocked):\(.blocked_by_ids | join("+")):\(.depth // "-"):\(.unblocks_count // "-")"] | join(" ")'; }

@test "list: blocked_by_ids, blocked, depth, unblocks; through a filter; --unblocked; a page's rows as every item's" {
  machine
  run dsm item list --store alpha/docs --json
  [ "$status" -eq 0 ]
  want="alp-a0a0:false::-:- alp-a1a1:false:alp-a0a0:0:3 alp-a2a2:true:alp-a1a1:1:1 alp-a3a3:true:alp-a2a2:2:0 alp-a4a4:true:alp-a1a1:1:0 alp-a5a5:false::0:0 alp-a6a6:false:alp-a2a2:-:- alp-a7a7:true:bet-b1b1+alp-zzzz:1:0 alp-a8a8:false:bbbbbbbbb1:bet-b2b2:0:0 alp-a9a9:true:zzzzzzzzz9:zzz-q1q1:1:0"
  [ "$(derived "$output")" = "$want" ]
  # paged (anfs-2osq0): each page's the same as every item's (wim's cache derives the graph once,
  # for every item, under the store's version); the table's too
  local rows="" cur="" out
  while :; do
    run --separate-stderr dsm item list --store alpha/docs --json --limit 3 ${cur:+--after "$cur"}
    rows+="$(jq -c '.rows[]' <<< "$output")"$'\n'
    cur=$(jq -r '.next_cursor // empty' <<< "$output")
    [[ -n "$cur" ]] || break
  done
  [ "$(derived "$(jq -sc . <<< "$rows")")" = "$want" ]
  run --separate-stderr dsm item list --store alpha/docs --limit 4 --columns=id,blocked,blocked_by_ids,depth,unblocks_count
  [ "$output" = "$(_ANFS_TABLE=tsv dsm item list --store alpha/docs --columns=id,blocked,blocked_by_ids,depth,unblocks_count | head -4)" ]
  # a filter or a sort on a derived key, then the page
  run --separate-stderr dsm item list --store alpha/docs --unblocked --limit 2 --json
  # what can start now (it was dsm next): ready, the first first
  [ "$(jf "$output" '[.rows[].id] | join(" ")')" = "alp-a5a5 alp-a1a1" ]
  run --separate-stderr dsm item list --store alpha/docs --sort=-depth,id --limit 2 --columns=id
  [ "$output" = $'alp-a3a3\nalp-a2a2' ]
  # the index's rows through a filter
  run dsm item list --store alpha/docs --state ready --unblocked --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a5a5 alp-a1a1 alp-a8a8" ]
  run dsm item list --store alpha/docs --state ready --unblocked --sort=id --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a5a5 alp-a8a8" ]
  run dsm item list --store alpha/docs --state ready --blocked true --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a2a2 alp-a4a4 alp-a7a7 alp-a9a9" ]
  # beta's own: its done item unblocks nothing, its ready one nothing in beta
  run dsm item list --store beta/docs --json
  [ "$(derived "$output")" = "bet-b1b1:false::0:0 bet-b2b2:false::-:-" ]
}

@test "list: an item of another store that is done satisfies blocked_by_ids, once it is (read from its clone)" {
  machine
  run dsm item list --store alpha/docs --json
  [ "$(jf "$output" '.[] | select(.id == "alp-a8a8") | .blocked')" = false ]
  run dsm item show alp-a7a7 --store alpha/docs
  [[ "$output" == *"bet-b1b1  (bet:bet-b1b1, ready)"* ]]
  sed -i.bak 's/^state: ready/state: done/' spaces/beta/docs/records/bet-b1b1-beta-one.md && rm spaces/beta/docs/records/*.bak
  run dsm item show alp-a7a7 --store alpha/docs
  # which entries are open: show says each one's state; the missing id stays in the way
  [[ "$output" == *$'Blocked by:\n  - bet-b1b1  (done)\n  - alp-zzzz  (no such item)'* ]]
  [[ "$output" == *"Blocked: yes (by 1)"* ]]
  # the list's field is the entries as written, the open ones a filter by their states
  run dsm item list --store alpha/docs --json
  [ "$(jf "$output" '.[] | select(.id == "alp-a7a7") | "\(.blocked) \(.blocked_by_ids | join(" "))"')" = "true bet-b1b1 alp-zzzz" ]
}

@test "list --unblocked: ready and not blocked, by priority, then unblocks, then the oldest" {
  machine
  run dsm item list --unblocked --store alpha/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .id + ":" + ((.priority // "-") | tostring) + ":" + (.unblocks_count | tostring)] | join(" ")')" = \
    "alp-a5a5:1:0 alp-a1a1:2:3 alp-a8a8:3:0" ]
  run dsm item list --unblocked --store alpha/docs
  [[ "${lines[0]}" == alp-a5a5* ]]
}

@test "show: blocked, depth, unblocks, and why each entry blocks it" {
  machine
  run dsm item show alp-a7a7 --store alpha/docs
  [ "$status" -eq 0 ]
  [[ "$output" == *"Blocked: yes (by 2)"* ]]
  [[ "$output" == *$'Blocked by:\n  - bet-b1b1  (bet:bet-b1b1, ready)\n  - alp-zzzz  (no such item)'* ]]
  run dsm item show alp-a9a9 --store alpha/docs
  [[ "$output" == *"zzzzzzzzz9:zzz-q1q1  (its store is not on this machine)"* ]]
  run dsm item show alp-a1a1 --store alpha/docs --json
  [ "$(jf "$output" '"\(.blocked):\(.blocked_by_ids | join(" ")):\(.depth):\(.unblocks_count)"')" = "false:alp-a0a0:0:3" ]
  run dsm item show alp-a1a1 --store alpha/docs
  [[ "$output" == *$'Blocked by:\n  - alp-a0a0  (done)'* ]] && [[ "$output" == *$'Blocks:\n  - alp-a2a2\n  - alp-a4a4'* ]]
  run dsm item show alp-a1a1 --store alpha/docs
  [[ "$output" == *"Depth: 0 (can start)"* ]] && [[ "$output" == *"Unblocks: 3"* ]]
  run dsm item show alp-a6a6 --store alpha/docs --json
  [ "$(jf "$output" '"\(.blocked):\(.blocked_by_ids | join(" ")):\(.depth)"')" = "false:alp-a2a2:null" ]
}

@test "graph: an item's both ways, as layers; a unit's; Mermaid" {
  machine
  run dsm item graph show alp-a2a2 --store alpha/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | .id + ":" + ((.depth // "-") | tostring) + ":" + (.root | tostring)] | join(" ")')" = \
    "alp-a1a1:0:false alp-a2a2:1:true alp-a3a3:2:false alp-a0a0:-:false alp-a6a6:-:false" ]
  run dsm item graph show alp-a2a2 --store alpha/docs
  [[ "${lines[0]}" =~ ^alp-a1a1[[:space:]]+0[[:space:]]+ready[[:space:]]+3 ]]
  # a unit's: its open items with an edge, by depth then unblocks (the list flag chooses it)
  run dsm item graph show --unit core --store alpha/docs --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a2a2 alp-a4a4 alp-a3a3" ]
  run dsm item graph show --store alpha/docs --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a8a8 alp-a2a2 alp-a4a4 alp-a7a7 alp-a9a9 alp-a3a3" ]
  run dsm item graph show alp-a7a7 --store alpha/docs --format mermaid
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "flowchart LR" ]
  [[ "$output" == *'alp_a7a7["alp-a7a7: Item alp-a7a7<br/>ready, depth 1"]'* ]]
  [[ "$output" == *'x_bet_b1b1(["bet-b1b1: bet:bet-b1b1, ready"]) -.-> alp_a7a7'* ]]
  [[ "$output" == *"class alp_a7a7 blocked"* ]] && [[ "$output" == *"class alp_a7a7 root"* ]]
  run dsm item graph show alp-a2a2 --store alpha/docs --format mermaid
  [[ "$output" == *"alp_a1a1 --> alp_a2a2"* ]] && [[ "$output" == *"alp_a2a2 --> alp_a3a3"* ]]
  run dsm item graph show alp-nope --store alpha/docs
  [ "$status" -eq 66 ]
  run dsm item graph show --unit nope --store alpha/docs
  [ "$status" -eq 66 ]
  run dsm item graph show alp-a2a2 --store alpha/docs --format mermaid --json
  [ "$status" -eq 64 ]
}

@test "graph --all: every open item, with an edge or none; --unit's and what they wait on; an id with --all refused" {
  machine
  run dsm item graph show --all --store alpha/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[].id] | sort | join(" ")')" = "alp-a1a1 alp-a2a2 alp-a3a3 alp-a4a4 alp-a5a5 alp-a7a7 alp-a8a8 alp-a9a9" ]
  [ "$(jf "$(dsm item list --state draft,ready --store alpha/docs --json)" 'length')" = 8 ]
  run dsm item graph show --all --unit other --store alpha/docs --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a5a5 alp-a8a8" ]
  # a unit's item waiting on another unit's: that one comes too
  file spaces/alpha/docs/records/alp-b0b0-pear.md "$(item alp-b0b0 draft 'alp-a5a5' '' core 6)"
  git -C spaces/alpha/docs add -A && git -C spaces/alpha/docs commit -qm pear
  run dsm item graph show --all --unit core --store alpha/docs --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "alp-a1a1 alp-a5a5 alp-a2a2 alp-a4a4 alp-b0b0 alp-a3a3" ]
  run dsm item graph show alp-a2a2 --all --store alpha/docs
  [ "$status" -eq 64 ]
  [[ "$output" == *"give an id or --all, not both"* ]]
}

@test "graph --json: ready_next_ids, the items whose only open entry it is; in_scope false for a unit's prerequisites" {
  machine
  file spaces/alpha/docs/records/alp-b0b0-pear.md "$(item alp-b0b0 draft 'alp-a5a5, alp-a1a1' '' core 6)"
  file spaces/alpha/docs/records/alp-c0c0-plum.md "$(item alp-c0c0 draft 'alp-a5a5' '' core 7)"
  git -C spaces/alpha/docs add -A && git -C spaces/alpha/docs commit -qm fruit
  run dsm item graph show --all --store alpha/docs --json
  [ "$status" -eq 0 ]
  # a1 is the only open entry of a2 and a4 (b0 waits on a5 too); a5 of c0; a closed row has none
  [ "$(jf "$output" '[.[] | select(.ready_next_ids | length > 0) | "\(.id)=\(.ready_next_ids | join("+"))"] | sort | join(" ")')" = \
    "alp-a1a1=alp-a2a2+alp-a4a4 alp-a2a2=alp-a3a3 alp-a5a5=alp-c0c0" ]
  [ "$(jf "$output" '[.[].in_scope] | unique | map(tostring) | join(",")')" = true ]
  run dsm item graph show alp-a1a1 --store alpha/docs --json
  [ "$(jf "$output" '.[] | select(.id == "alp-a0a0") | .ready_next_ids | length')" = 0 ]
  # the unit's prerequisite of another unit: not in scope
  run dsm item graph show --all --unit core --store alpha/docs --json
  [ "$(jf "$output" '[.[] | select(.in_scope | not) | .id] | join(" ")')" = alp-a5a5 ]
}

@test "graph: the recommended item is list --unblocked's head, its reason in words, the text's Next line; none when nothing can start" {
  machine
  run dsm item graph show --all --store alpha/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | select(.recommended) | .id] | join(" ")')" = "$(jf "$(dsm item list --unblocked --limit 1 --store alpha/docs --json)" '.rows[0].id')" ]
  [ "$(jf "$output" '.[] | select(.recommended) | .reason')" = "ready, nothing open in its way; priority 1; unblocks 0, 0 ready next; created 2026-12-05" ]
  [ "$(jf "$output" '[.[] | select(.recommended | not) | .reason] | unique | map(tostring) | join(",")')" = null ]
  # among the unit's rows: a1, which unblocks three
  run dsm item graph show --unit core --store alpha/docs --json
  [ "$(jf "$output" '.[] | select(.recommended) | "\(.id): \(.reason)"')" = \
    "alp-a1a1: ready, nothing open in its way; priority 2; unblocks 3, 2 ready next; created 2026-12-02" ]
  run dsm item graph show --unit core --store alpha/docs
  [ "${lines[-1]}" = "Next: alp-a1a1 Item alp-a1a1 (ready, nothing open in its way; priority 2; unblocks 3, 2 ready next; created 2026-12-02)" ]
  # nothing can start: no row recommended, no Next line
  run dsm item graph show alp-a7a7 --store alpha/docs --json
  [ "$(jf "$output" '[.[] | select(.recommended)] | length')" = 0 ]
  run dsm item graph show alp-a7a7 --store alpha/docs
  [[ "$output" != *"Next:"* ]]
}

@test "validate: [lint: blocked-by] a done item before what blocked it; [lint: ref] another store's entries; [lint: cycle]" {
  machine
  run dsm validate spaces/alpha/docs --json
  [ "$(jf "$output" '[.[] | select(.rule == "blocked-by") | .file + ":" + .status + ":" + .detail] | join("|")')" = \
    "records/alp-a6a6-six.md:warn:done, but blocked_by_ids: alp-a2a2 is not (ready)" ]
  [ "$(jf "$output" '[.[] | select(.rule == "ref") | .status + ":" + .detail] | join("|")')" = \
    "fail:blocked_by_ids: alp-zzzz is no item|warn:blocked_by_ids: zzzzzzzzz9:zzz-q1q1: store zzzzzzzzz9 is not on this machine (dsm store list): it reads as blocked" ]
  [ "$(jf "$output" '[.[] | select(.rule == "cycle")] | length')" = 0 ]
  # a loop written by hand: a1 blocked by a3 (a3 by a2, a2 by a1)
  d=spaces/alpha/docs
  printf '%b' "$(item alp-a1a1 ready 'alp-a0a0, alp-a3a3' 2 core 2)" > "$d/records/alp-a1a1-one.md"
  run dsm validate "$d" --json
  [ "$status" -eq 1 ]
  [ "$(jf "$output" '[.[] | select(.rule == "cycle") | .file + ":" + .status + ":" + .detail] | join("|")')" = \
    "records/alp-a1a1-one.md:fail:blocked_by_ids: a cycle: alp-a1a1 → alp-a3a3 → alp-a2a2 → alp-a1a1 (each blocked by the next): no order can finish it" ]
  run dsm item graph show --store alpha/docs --json
  [ "$(jf "$output" '[.[] | select(.cycle) | .id] | sort | join(" ")')" = "alp-a1a1 alp-a2a2 alp-a3a3" ]
}

@test "set blocked_by_ids: another store's item; a cycle refused; new item --blocked-by the same" {
  machine
  d=spaces/alpha/docs
  run dsm item update alp-a5a5 blocked_by_ids=alp-a3a3 --store alpha/docs
  [ "$status" -eq 0 ]
  grep -qx 'blocked_by_ids: \[alp-a3a3\]' "$d/records/alp-a5a5-five.md"
  run dsm item update alp-a1a1 blocked_by_ids=alp-a3a3 --store alpha/docs --no-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"blocked_by_ids: a cycle: alp-a1a1 blocked by alp-a3a3 → alp-a2a2 → alp-a1a1"* ]]
  run dsm item update alp-a5a5 blocked_by_ids=alp-a5a5 --store alpha/docs --no-commit
  [ "$status" -eq 1 ]
  run dsm item update alp-a5a5 blocked_by_ids=bet-b1b1,bbbbbbbbb1:bet-b2b2 --store alpha/docs --no-commit
  [ "$status" -eq 0 ]
  grep -qx 'blocked_by_ids: \[bet-b1b1, bbbbbbbbb1:bet-b2b2\]' "$d/records/alp-a5a5-five.md"
  run dsm item update alp-a5a5 blocked_by_ids=bet-zzzz --store alpha/docs --no-commit
  [ "$status" -eq 1 ]
  run dsm item update alp-a5a5 blocked_by_ids=zzzzzzzzz9:zzz-q1q1 --store alpha/docs --no-commit
  [ "$status" -eq 1 ]
  run dsm item create --store alpha/docs --blocked-by bet-b1b1 --json 'Waits on beta'
  [ "$status" -eq 0 ]
  grep -qx 'blocked_by_ids: \[bet-b1b1\]' "$(jf "$output" .result.path)"
}

@test "search: one quoted phrase of several words that finds nothing says so" {
  store gamma gmm ccccccccc1 records/gmm-g1g1-a-thing.md '---\ntype: item\nid: gmm-g1g1\ntitle: Kit backlog gears\nkind: idea\nstate: draft\n---\n\n# Kit backlog gears\n'
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
  run --separate-stderr dsm search --store gamma/docs --here 'gears backlog kit'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *'nothing has "gears backlog kit" as one phrase'*"dsm search gears backlog kit"* ]]
  run --separate-stderr dsm search --store gamma/docs --here '"gears backlog kit"'
  [[ "$stderr" == *'nothing has "gears backlog kit" as one phrase'*"dsm search gears backlog kit)"* ]]
  run --separate-stderr dsm search --store gamma/docs --here gears backlog kit
  [[ "$output" == *gmm-g1g1* ]] && [ -z "$stderr" ]
  # one word, nothing found: no note
  run --separate-stderr dsm search --store gamma/docs --here nothingatall
  [ -z "$stderr" ]
}
