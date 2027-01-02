#!/usr/bin/env bats
# References across stores (anfs-ivt4w; anfs-ici0c "References across stores"; FORMAT.md 2.11): a
# reference is {store_id: <store id>, record_id: <item id or doc path>} in front matter (refs:), an id in
# prose found through every store's index on the machine, never from the id (thistle, anfs-mdzl4;
# qualified, <store id>:<id>, when two stores have it: ids given before the engine's alone), or a
# link to an item's file. dsm show lists what an item names (refs) and what names it (backlinks,
# from each store's index ATTACHed); validate checks them. A temp machine of four top-level
# spaces, none above another: alpha and beta reference each other; gamma and delta share the
# prefix dup, and both have dup-0003.
# Run: bats packages/dsm/tests/refs.bats </dev/null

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

# (its name: its id in letters, so each is its own)
item() { printf -- '---\ntype: item\nid: %s\ntitle: %s\nkind: plan\nstate: ready\nname: %s\n%s---\n\n# %s\n\n%s\n' "$1" "$2" "$(tr '0-9-' 'a-jk' <<< "$1")" "${4:-}" "$2" "$3"; }

machine() {
  store alpha alp aaaaaaaaa1 \
    records/alp-a1a1-alpha-plan.md "$(item alp-a1a1 'Alpha plan' 'It builds on bet-b2b2, and dup-0001 says how. Not an id: alp-zzzz-ish, x/alp-zzzz, alp-zz.\n\n```\nbet-c0de in a fence\n```' 'refs: [{store_id: bbbbbbbbb1, record_id: bet-b1b1}, {store_id: bbbbbbbbb1, record_id: records/bguide0001-the-guide.md}]\n')" \
    records/alp-a2a2-alpha-follow-up.md "$(item alp-a2a2 'Alpha follow-up' 'After [the plan](alp-a1a1-alpha-plan.md).')"
  store beta bet bbbbbbbbb1 \
    records/bet-b1b1-beta-plan.md "$(item bet-b1b1 'Beta plan' 'Alpha asked for it: alp-a1a1.')" \
    records/bet-b2b2-beta-base.md "$(item bet-b2b2 'Beta base' 'The base.' 'refs:\n  - store_id: aaaaaaaaa1\n    record_id: alp-a1a1\n')" \
    records/bguide0001-the-guide.md '---\ntype: document\nkind: note\nid: bguide0001\nname: the-guide\ntitle: The guide\n---\n\n# The guide\n'
  store gamma dup ccccccccc1 records/dup-0001-gamma-one.md "$(item dup-0001 'Gamma one' 'One.')" \
    records/dup-0003-gamma-three.md "$(item dup-0003 'Gamma three' 'Three.')"
  store delta dup ddddddddd1 records/dup-0002-delta-two.md "$(item dup-0002 'Delta two' 'Two.')" \
    records/dup-0003-delta-three.md "$(item dup-0003 'Delta three' 'Three.')"
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
}

@test "show: refs out (front matter, prose, links) and backlinks in, across stores; --json" {
  machine
  run dsm show alp-a1a1 --store alpha/docs --json
  [ "$status" -eq 0 ]
  # out: the front matter's (a flow list of maps), then the body's; a word that only looks like an
  # id, a path and a fence are not references
  [ "$(jf "$output" '[.refs[] | .id + "@" + .store + ":" + .via + ":" + (.resolved | tostring) + ":" + (.ambiguous | tostring)] | join(",")')" = \
    "bet-b1b1@bet:refs:true:false,records/bguide0001-the-guide.md@bet:refs:true:false,bet-b2b2@bet:prose:true:false,dup-0001@dup:prose:true:false" ]
  [ "$(jf "$output" '.refs[0] | .title + "|" + .type + "|" + .store_id + "|" + .repo + "|" + .path + "|" + .state')" = \
    "Beta plan|item|bbbbbbbbb1|beta/docs|$HOME/spaces/beta/docs/records/bet-b1b1-beta-plan.md|ready" ]
  [ "$(jf "$output" '.refs[1] | .type + "|" + .title')" = "doc|The guide" ]
  [ "$(jf "$output" '.refs[3] | .store_id + "|" + .title')" = "ccccccccc1|Gamma one" ]
  # in: its own store's link first, then the others' (a bare id, a block map in refs:)
  [ "$(jf "$output" '[.backlinks[] | .id + "@" + .store + ":" + .via] | join(",")')" = \
    "alp-a2a2@alp:link,bet-b1b1@bet:prose,bet-b2b2@bet:refs" ]
  [ "$(jf "$output" '.backlinks[1] | .title + "|" + .type + "|" + .repo')" = "Beta plan|item|beta/docs" ]
  # the other way: beta's base names alpha's plan, and alpha's plan names it
  run dsm show bet-b2b2 --store beta/docs --json
  [ "$(jf "$output" '[.refs[] | .id + "@" + .store] | join(",")')" = "alp-a1a1@alp" ]
  [ "$(jf "$output" '[.backlinks[] | .id + "@" + .store] | join(",")')" = "alp-a1a1@alp" ]
  # the text, and each link to the ui names its store
  ANFS_DSM_UI_URL=http://ui.test run dsm show alp-a1a1 --store alpha/docs
  [[ "$output" == *$'References:\n  - bet-b1b1  (bet, refs: Beta plan)'* ]]
  [[ "$output" == *"  - dup-0001  (dup, prose: Gamma one)"* ]]
  [[ "$output" == *$'Backlinks:\n  - alp-a2a2  (alp, link: Alpha follow-up)'* ]]
  ANFS_DSM_UI_URL=http://ui.test run dsm show alp-a1a1 --store alpha/docs --json
  [ "$(jf "$output" '[.refs[0].url, .backlinks[1].url] | join(",")')" = "http://ui.test/beta/items/bet-b1b1,http://ui.test/beta/items/bet-b1b1" ]
}

@test "show: any store's id on the machine, found through the stores (never its prefix); qualified; one two stores have warns" {
  machine
  cd spaces/alpha/docs
  run dsm show bet-b1b1 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .path)" = "$HOME/spaces/beta/docs/records/bet-b1b1-beta-plan.md" ]
  run dsm show dup-0002 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "Delta two" ]
  run dsm show bbbbbbbbb1:bet-b2b2 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "Beta base" ]
  run dsm show beta/docs:bet-b2b2 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "Beta base" ]
  run dsm show ddddddddd1:dup-0003 --json
  [ "$(jf "$output" .title)" = "Delta three" ]
  run --separate-stderr dsm show dup-0003 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "Gamma three" ]
  [[ "$stderr" == *"dup-0003: several stores have it; shown from dup, it is also in dup.delta (ddddddddd1)"* ]]
  # an id says nothing of its store: one of the new shape is found wherever it is, and an old
  # one in a store whose prefix is another's is found too
  file spaces/beta/docs/records/vl3fvukzbv-beta-new.md "$(item vl3fvukzbv 'Beta new' 'New.')"
  file spaces/beta/docs/records/alp-f0f0-beta-old.md "$(item alp-f0f0 'Beta old' 'Old.')"
  git -C "$HOME/spaces/beta/docs" add -A && git -C "$HOME/spaces/beta/docs" commit -q -m new
  run dsm show vl3fvukzbv --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "Beta new" ]
  run dsm show alp-f0f0 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "Beta old" ]
  run dsm show zzzzzzzzz1:bet-b2b2
  [ "$status" -eq 1 ] && [[ "$output" == *"no store zzzzzzzzz1 on this machine"* ]]
  run dsm show bet-zzzz
  [ "$status" -eq 66 ]
}

# anfs-kkeka: a document was shown with its own store's links only; what other stores' refs: name
# (a guideline every department follows) was missing
@test "show of a document: its backlinks from every store, and its own refs" {
  machine
  file spaces/beta/docs/records/bguide0001-the-guide.md '---\ntype: document\nkind: note\nid: bguide0001\nname: the-guide\ntitle: The guide\nrefs: [{store_id: aaaaaaaaa1, record_id: alp-a2a2}]\n---\n\n# The guide\n'
  git -C spaces/beta/docs commit -qam "guide: refs"
  run dsm show records/bguide0001-the-guide.md --store beta/docs --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.backlinks[] | .id + "@" + .store + ":" + .via] | join(",")')" = "alp-a1a1@alp:refs" ]
  [ "$(jf "$output" '[.refs[] | .id + "@" + .store + ":" + (.resolved | tostring)] | join(",")')" = "alp-a2a2@alp:true" ]
  run dsm show records/bguide0001-the-guide.md --store beta/docs
  [[ "$output" == *$'Backlinks:\n  - alp-a1a1  (alp, refs: Alpha plan)'* ]]
}

@test "validate: references resolve; one two stores have warns; a store not here warns" {
  machine
  run dsm validate spaces/alpha/docs
  [ "$status" -eq 0 ]
  [ "$(grep -c xref <<< "$output")" = 0 ]
  file spaces/alpha/docs/records/alp-a3a3-alpha-dup.md "$(item alp-a3a3 'Alpha dup' 'D.' 'refs: [dup-0003]
')"
  run dsm validate spaces/alpha/docs
  [ "$(grep -c xref <<< "$output")" = 1 ]
  [[ "$output" == *"records/alp-a3a3-alpha-dup.md"*"xref"*"warn"*"dup-0003: several stores have it (dup (ccccccccc1), dup.delta (ddddddddd1)): qualify it"* ]]
  run dsm validate spaces/beta/docs
  [ "$status" -eq 0 ]
  file spaces/beta/docs/records/bet-b3b3-beta-bad.md "$(item bet-b3b3 'Beta bad' 'Qualified: aaaaaaaaa1:alp-nope and zzzzzzzzz1:alp-a1a1; bare alp-nope is a word.' 'refs:\n  - alp-nope\n  - {store_id: aaaaaaaaa1, record_id: records/bnone00001-none.md}\n  - nope-0000\n  - {store_id: aaaaaaaaa1}\n  - ccccccccc1:dup-0001\n')"
  run dsm validate --json spaces/beta/docs
  [ "$status" -eq 1 ]
  [ "$(jf "$output" '[.[] | select(.rule == "xref") | .status + ":" + .detail] | join("\n")')" = "$(printf '%s\n' \
    "fail:refs: alp-nope: no store on this machine has a record with that id" \
    "fail:refs: records/bnone00001-none.md is no item, unit or document of store alp" \
    "fail:refs: nope-0000: no store on this machine has a record with that id" \
    "fail:refs: {store_id: aaaaaaaaa1} is no reference: {store_id: <store id>, record_id: <item id or path>}, <store id>:<id>, or an id" \
    "fail:prose alp-nope is no item, unit or document of store alp" \
    "warn:prose zzzzzzzzz1:alp-a1a1: store zzzzzzzzz1 is not on this machine (dsm store list)")" ]
}

@test "index: links recorded per store, read again when a file changes; a bare id is one whichever store has it" {
  machine
  dsm index spaces/beta/docs >/dev/null
  local db="$HOME/.cache/anfs/tools/dsm/bbbbbbbbb1.sqlite3"
  [ "$(sqlite3 "$db" "SELECT path || '|' || via || '|' || store_id || '|' || target_id FROM links ORDER BY path, target_id")" = "$(printf '%s\n' \
    "records/bet-b1b1-beta-plan.md|prose||alp-a1a1" \
    "records/bet-b2b2-beta-base.md|refs|aaaaaaaaa1|alp-a1a1")" ]
  # an edit: its rows again
  file spaces/beta/docs/records/bet-b1b1-beta-plan.md "$(item bet-b1b1 'Beta plan' 'Now see [alpha](../../../alpha/docs/records/alp-a2a2-alpha-follow-up.md).')"
  dsm index spaces/beta/docs >/dev/null
  [ "$(sqlite3 "$db" "SELECT via || '|' || store_id || '|' || target_id FROM links WHERE path LIKE '%b1b1%'")" = "link|aaaaaaaaa1|alp-a2a2" ]
  run dsm show alp-a2a2 --store alpha/docs --json
  [ "$(jf "$output" '[.backlinks[] | .id + "@" + .store + ":" + .via] | join(",")')" = "bet-b1b1@bet:link" ]
  # a rebuild equals the refresh
  local before="$(sqlite3 "$db" 'SELECT * FROM links ORDER BY path, line, target_id')"
  dsm index --rebuild spaces/beta/docs >/dev/null
  [ "$(sqlite3 "$db" 'SELECT * FROM links ORDER BY path, line, target_id')" = "$before" ]
  # a bare word in prose is an id only when it cannot be an English one: an old id's prefix a
  # store's here, the engine's shape with a digit and a letter (never self-hosted, background,
  # 1234567890). A store that comes later (its prefix new) has the links read again: it finds
  # its backlinks
  file spaces/beta/docs/notes/new.md '---\ntype: document\nkind: note\ntitle: New\n---\n\nAbout eps-e1e1, self-hosted background work, 1234567890 and k3j5x9q2ab.\n'
  git -C spaces/beta/docs add -A && git -C spaces/beta/docs commit -q -m new
  dsm index spaces/beta/docs >/dev/null
  [ "$(sqlite3 "$db" "SELECT group_concat(target_id) FROM links WHERE path = 'notes/new.md'")" = k3j5x9q2ab ]
  store epsilon eps eeeeeeeee1 records/eps-e1e1-eps.md "$(item eps-e1e1 'Eps' 'E.')"
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
  run dsm show eps-e1e1 --store epsilon/docs --json
  [ "$(jf "$output" '[.backlinks[] | .id + "@" + .store] | join(",")')" = "notes/new.md@bet" ]
}

# thistle's merge (anfs-mdzl4): in a UTF-8 locale macOS's awk (20200816) failed the whole index
# ("towc: multibyte conversion failure") on a character of two bytes just before a word of the id
# grammar, `×10`, `§1`: the scan cut a byte of it off and matched a regex on it. The host's real
# stores have both; every store's index, and every command on it, failed
@test "index: prose with a multibyte character beside an id-shaped word, in a UTF-8 locale" {
  local loc
  loc=$(locale -a 2>/dev/null | grep -ixm1 -e 'en_US.UTF-8' -e 'C.UTF-8' -e 'en_US.utf8' -e 'C.utf8') || skip "no UTF-8 locale here"
  machine
  file spaces/beta/docs/records/bet-b4b4-beta-signs.md "$(item bet-b4b4 'Beta signs' 'Both ways (`zsh -i -c exit` ×10), as [network.md §1](bet-b1b1-beta-plan.md#1-how) says; ×alp-a1a1, §alp-a2a2 and «bet-b2b2».')"
  git -C spaces/beta/docs add -A && git -C spaces/beta/docs commit -q -m signs
  LC_ALL="$loc" run dsm index --rebuild spaces/beta/docs
  [ "$status" -eq 0 ]
  [[ "$output" != *towc* && "$output" != *"could not be read"* ]]
  local db="$HOME/.cache/anfs/tools/dsm/bbbbbbbbb1.sqlite3"
  [ "$(sqlite3 "$db" "SELECT via || '|' || target_id FROM links WHERE path LIKE '%b4b4%' ORDER BY line, via, target_id")" = "$(printf '%s\n' \
    'link|bet-b1b1' 'prose|alp-a1a1' 'prose|alp-a2a2' 'prose|bet-b2b2')" ]
  LC_ALL="$loc" run dsm show alp-a1a1 --store alpha/docs --json
  [ "$status" -eq 0 ]
  [[ "$(jf "$output" '[.backlinks[] | .id] | join(",")')" == *bet-b4b4* ]]
}
