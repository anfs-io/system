#!/usr/bin/env bats
# dsm view list and dsm record list --view (anfs-klmu0): a tool's declared view of the records,
# its SQL over the index run read-only, its rows' JSON by --where and --keys. The view is wim's
# (anfs/wim's meta.dsm.view: views.sql, its rows wim_list_json, its units' wim_unit_list_json:
# wim.units, anfs-a58qo), declared as ppm's installs
# declare it: core's declared cache (lib/anfs/declared.sh) seeded, no ppm tracker. wim and quire
# linked in as ppm links them, so wim list --json is there to compare with.
# Run: bats packages/dsm/tests/views.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

# item <id-slug> <front matter lines, \n-escaped> [body]: items/<id-slug>.md in ~/docs
item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

# acme's store (~/docs): items of every shape the view derives (a unit, tags, priority, tasks, a
# blocked_by_ids of an item and of words, needs), and a code repo whose commits are progress
setup() {
  dsm_setup
  local kpkg wim q
  kpkg=$(cd -P "$PKG/.." && pwd -P)
  wim="$kpkg/wim" q="$kpkg/quire"
  ln -s "$wim/home/.local/lib/anfs/tools/wim" "$HOME/.local/lib/anfs/tools/wim"
  ln -s "$wim/home/.local/bin/wim" "$HOME/.local/bin/wim"
  mkdir -p "$HOME/.local/share/anfs/tools"
  ln -sfn "$q/home/.local/bin/quire" "$HOME/.local/bin/quire"
  ln -sfn "$q/home/.local/share/anfs/tools/quire" "$HOME/.local/share/anfs/tools/quire"
  export PATH="$HOME/.local/bin:$PATH"
  WIM_PKG="$wim"
  declared "anfs/wim	$wim	{\"sql\":\"home/.local/lib/anfs/tools/wim/views.sql\",\"rows\":\"wim_list_json\",\"kinds\":{\"units\":\"wim_unit_list_json\"}}"

  repo code
  git init -q -b main "$HOME/docs"
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  file docs/units/zeta.md "---\ntype: unit\nid: zeta\nobjective: \"Two lines:\\\\nthe second\"\nstate: planned\n---\n\n# Zeta\n"
  file docs/units/beta.md "---\ntype: unit\nid: beta\nobjective: Nested\n---\n\n# Beta\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\nname: falcon\ncreated_at: 2026-12-01\ntags: [ui, cli]\npriority: 1\n" "# One\n\n## Tasks\n\n- [x] a\n- [ ] b\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: \"Two: quoted\"\nkind: bug\nstate: draft\nunit_id: alpha\nblocked_by_ids: [acme-k3q7]\nneeds: person\n" "**Needs the person:** a key.\n"
  item acme-d0n3-old "id: acme-d0n3\ntitle: Old\nkind: idea\nstate: done\nunit_id: alpha\nclosed_at: 2026-12-02\n"
  item acme-w4it-waits "id: acme-w4it\ntitle: Waits on words\nkind: task\nstate: ready\nblocked_by_ids: [acme-d0n3, the release]\n"
  git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code, ~/docs]\nprefix: acme\n"
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'work\n\nDsm-Item: acme-k3q7')"
  git -C "$HOME/code" checkout -qb acme-x9z2-fix
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'fix\n\nDsm-Item: acme-x9z2')"
  git -C "$HOME/code" checkout -q main
  cd "$HOME/docs"
}

# core's declared cache of meta.dsm.view: its lines (<org>/<pkg> TAB <dir> TAB <value JSON>)
declared() {
  mkdir -p "$XDG_STATE_HOME/anfs/declared"
  printf '%s\n' "$@" > "$XDG_STATE_HOME/anfs/declared/dsm.view"
}

jq_() { jq -c "$@"; }

# <view rows> <list rows>: the view's rows read as wim list reads them (anfs_rows_sql's cells: a
# record's own fields as written, a list's words, an empty string none), in the list's keys: what
# wim list --json gives of the same records (trinket, anfs-y3nnh: the view has the front matter
# whole, the list Quire's columns of it)
listed() {
  jq -cS --argjson l "$2" '
    def words: if . == null then [] else (if type == "array" then map(if type == "string" then . else tojson end) | join(" ")
      else tostring end | split(" ") | map(select(. != ""))) end;
    . as $v | [range(0; $l | length) as $i | $v[$i] as $r
      | $l[$i] | with_entries(.value as $x | .value = ($r[.key] as $y
          | if ($x | type) == "array" and (($y | type) != "array" or ($y | all(type == "string"))) then $y | words
            elif ($x | type) == "string" and ($y | type) == "array" then $y | map(tostring) | join(" ")
            elif $y == "" then null else $y end))]' <<< "$1"
}

@test "view list: each declared view, TOOL PACKAGE FROM; --json tool, package, rows and its SQL's file" {
  run dsm view list
  [ "$status" -eq 0 ]
  [ "$output" = $'wim\tanfs/wim\twim_list_json\nwim.units\tanfs/wim\twim_unit_list_json' ]
  run dsm view list --json
  f="$WIM_PKG/home/.local/lib/anfs/tools/wim/views.sql"
  [ "$(jq_ '.' <<< "$output")" = "[{\"tool\":\"wim\",\"package\":\"anfs/wim\",\"rows\":\"wim_list_json\",\"file\":\"$f\"},{\"tool\":\"wim.units\",\"package\":\"anfs/wim\",\"rows\":\"wim_unit_list_json\",\"file\":\"$f\"}]" ]
  # one whose file leaves its package, or is not there, or whose rows is no name: said, left out
  declared "anfs/wim	$WIM_PKG	{\"sql\":\"../dsm/package.yml\",\"rows\":\"x\"}" \
    "acme/bad	$WIM_PKG	{\"sql\":\"package.yml\",\"rows\":\"x; DROP\"}" \
    "acme/gone	$WIM_PKG	{\"sql\":\"nope.sql\",\"rows\":\"x\"}" \
    "acme/kinds	$WIM_PKG	{\"sql\":\"package.yml\",\"rows\":\"x\",\"kinds\":{\"Bad Kind\":\"y\",\"units\":\"y; DROP\"}}"
  run --separate-stderr dsm view list --json
  [ "$status" -eq 0 ]
  [ "$(jq_ 'map(.tool)' <<< "$output")" = '["kinds"]' ]
  [[ "$stderr" == *"acme/kinds: its view's kind Bad Kind ('y') is no kind and view's name: left out"* ]]
  [[ "$stderr" == *"acme/kinds: its view's kind units ('y; DROP') is no kind and view's name: left out"* ]]
  [[ "$stderr" == *"anfs/wim: its view's sql ('../dsm/package.yml') is no file of its package: left out"* ]]
  [[ "$stderr" == *"acme/bad: its view's rows ('x; DROP') is no view's name: left out"* ]]
  [[ "$stderr" == *"acme/gone: its view's sql ('nope.sql') is no file of its package: left out"* ]]
}

@test "record list --view wim: its rows equal wim list --json's on every item of the store" {
  run dsm record list --view wim --json
  [ "$status" -eq 0 ]
  view=$output
  run wim list --json
  [ "$status" -eq 0 ]
  list=$output
  [ "$(jq_ 'length' <<< "$view")" = 4 ]
  [ "$(jq_ 'map(.id)' <<< "$view")" = '["acme-d0n3","acme-k3q7","acme-w4it","acme-x9z2"]' ]
  # every item equal, every key of the list's: the same SQL, the same rows, the list's cells of them
  [ "$(listed "$view" "$list")" = "$(jq_ -S '.' <<< "$list")" ] || { diff <(listed "$view" "$list" | jq -S .) <(jq -S . <<< "$list"); false; }
  # the view's are the records as written: a list's entries whole (a blocked_by_ids of words)
  [ "$(jq_ '.[] | select(.id == "acme-w4it") | .blocked_by_ids' <<< "$view")" = '["acme-d0n3","the release"]' ]
  [ "$(jq_ '.[] | select(.id == "acme-w4it") | .blocked_by_ids' <<< "$list")" = '["acme-d0n3","the","release"]' ]
  # what the fixture holds: progress from the code repo, blocked by an open item, words never satisfied
  [ "$(jq_ '[.[] | [.id, .progress, .blocked]]' <<< "$view")" = '[["acme-d0n3",null,false],["acme-k3q7","merged",false],["acme-w4it",null,true],["acme-x9z2","active",true]]' ]
  # --up: the stores above too (none here): the same rows, as wim list --up --json's
  run dsm record list --view wim --json --up
  [ "$(listed "$output" "$(wim list --up --json)")" = "$(wim list --up --json | jq -cS '.')" ]
}

@test "record list --view wim.units: its rows equal wim list --kind unit --json's on every unit, --where id= the units" {
  run dsm record list --view wim.units --json
  [ "$status" -eq 0 ]
  view=$output
  run wim list --kind unit --json
  [ "$status" -eq 0 ]
  list=$output
  [ "$(jq_ 'map(.id)' <<< "$view")" = '["alpha","beta","zeta"]' ] || { echo "$view"; false; }
  [ "$(listed "$view" "$list")" = "$(jq_ -S '.' <<< "$list")" ] || { diff <(listed "$view" "$list" | jq -S .) <(jq -S . <<< "$list"); false; }
  # what the fixture holds: alpha's three items, one done; zeta's objective on one line; beta no state
  [ "$(jq_ '[.[] | [.id, .state, .items, .open, .done, .objective]]' <<< "$view")" = '[["alpha","active","3","2","1","The first unit"],["beta",null,"0","0","0","Nested"],["zeta","planned","0","0","0","Two lines: the second"]]' ]
  run dsm record list --view wim.units --json --where id=zeta,alpha
  [ "$(jq_ 'map(.id)' <<< "$output")" = '["alpha","zeta"]' ]
}

@test "record list --view: --where over the rows' JSON (record list's: a list holds one; KEY=: none; true is 1), --where id= the ids, --keys those keys alone" {
  run dsm record list --view wim --json --where id=acme-x9z2,acme-d0n3
  [ "$(jq_ 'map(.id)' <<< "$output")" = '["acme-d0n3","acme-x9z2"]' ]
  run dsm record list --view wim --json --where tags=cli
  [ "$(jq_ 'map(.id)' <<< "$output")" = '["acme-k3q7"]' ]
  run dsm record list --view wim --json --where blocked=1 --where kind=bug,task
  [ "$(jq_ 'map(.id)' <<< "$output")" = '["acme-w4it","acme-x9z2"]' ]
  run dsm record list --view wim --json --where needs=
  [ "$(jq_ 'map(.id)' <<< "$output")" = '["acme-d0n3","acme-k3q7","acme-w4it"]' ]
  run dsm record list --view wim --json --where priority=1
  [ "$(jq_ 'map(.id)' <<< "$output")" = '["acme-k3q7"]' ]
  run dsm record list --view wim --json --keys id,state,blocked_by_ids --where id=acme-w4it
  [ "$output" = '[{"id":"acme-w4it","state":"ready","blocked_by_ids":["acme-d0n3","the release"]}]' ]
  run dsm record list --view wim --json --where state=gone
  [ "$output" = "[]" ]
}

@test "record list --view: read-only (the index unchanged, safe mode); --json only, no --sql, --at, --type or a list flag; no such view 66 (dsm's not found)" {
  run dsm record list --view wim --json
  [ "$status" -eq 0 ]
  db=$(ls "$XDG_CACHE_HOME"/anfs/tools/dsm/*.sqlite3 | head -n 1)
  sum=$(cksum < "$db")
  run dsm record list --view wim --json --where id=acme-k3q7
  [ "$(cksum < "$db")" = "$sum" ]
  run dsm record list --view wim
  [ "$status" -eq 64 ]
  [[ "$output" == *"--view wim: a view's rows are JSON: with --json"* ]]
  for extra in "--sql -" "--at HEAD" "--type item" "--sort id" "--limit 1"; do
    # shellcheck disable=SC2086
    run dsm record list --view wim --json $extra </dev/null
    [ "$status" -eq 64 ] || { echo "$extra: $status $output"; false; }
  done
  run --separate-stderr dsm record list --view nope --json
  [ "$status" -eq 66 ]
  [[ "$stderr" == *"--view nope: no view of that name (wim wim.units)"* ]]
  run dsm record list --view wim --json --where 'bad key=1'
  [ "$status" -eq 64 ]
  # a view's SQL that writes the index is refused by SQLite's read-only, safe mode
  mkdir -p "$HOME/evil"
  printf 'CREATE TABLE gone(x);\nCREATE TEMP VIEW evil_rows AS SELECT 1 AS n, %s AS id, %s AS json;\n' "'x'" "'{}'" > "$HOME/evil/views.sql"
  declared "acme/evil	$HOME/evil	{\"sql\":\"views.sql\",\"rows\":\"evil_rows\"}"
  run dsm record list --view evil --json
  [ "$status" -eq 1 ]
  [ "$(cksum < "$db")" = "$sum" ]
}

# <space> <prefix> <store id> <files: path content ...>: a docs store's clone, committed, and wsm's
# record of it (wim's graph.bats' machine)
store() {
  local s="$1" p="$2" id="$3" d="spaces/$1/docs"
  shift 3
  repo "$d"
  file "$d/.anfs/store.yml" "prefix: $p\n"
  file "$d/.anfs/id" "$id\n"
  while [[ $# -ge 2 ]]; do file "$d/$1" "$2"; shift 2; done
  git -C "$HOME/$d" add -A && git -C "$HOME/$d" commit -q -m docs
  wsm_repo "$s/docs" "$HOME/$d" "$s"
  file "spaces/$s/space.yml" 'repositories: []\ndsm: {stores: {docs: docs}}\n'
}

@test "where wim list --json differs: another store's entries, which wim resolves (wim_ext) and the view does not" {
  cd "$HOME"
  store beta bet bbbbbbbbb1 \
    items/bet-b2b2-two.md '---\ntype: item\nid: bet-b2b2\ntitle: Beta two\nkind: plan\nstate: done\n---\n'
  store alpha alp aaaaaaaaa1 \
    items/alp-a1a1-one.md '---\ntype: item\nid: alp-a1a1\ntitle: One\nkind: plan\nstate: ready\nblocked_by_ids: [alp-a2a2]\n---\n' \
    items/alp-a2a2-two.md '---\ntype: item\nid: alp-a2a2\ntitle: Two\nkind: plan\nstate: done\n---\n' \
    items/alp-a8a8-eight.md '---\ntype: item\nid: alp-a8a8\ntitle: Eight\nkind: plan\nstate: ready\nblocked_by_ids: [bbbbbbbbb1:bet-b2b2]\n---\n'
  rm -f .cache/anfs/tools/dsm/projects.tsv .cache/anfs/tools/dsm/stores.tsv
  view=$(dsm record list --view wim --json --store alpha/docs)
  list=$(wim list --json --store alpha/docs)
  # the store's own entries: the same
  [ "$(listed "$view" "$list" | jq -cS '[.[] | select(.id != "alp-a8a8")]')" = "$(jq -cS '[.[] | select(.id != "alp-a8a8")]' <<< "$list")" ]
  # beta's done item: wim reads it from beta's clone (satisfied); the view has no other store
  [ "$(jq -c '.[] | select(.id == "alp-a8a8") | [.blocked, .depth]' <<< "$list")" = '[false,0]' ]
  [ "$(jq -c '.[] | select(.id == "alp-a8a8") | [.blocked, .depth]' <<< "$view")" = '[true,1]' ]
  # and nothing else of it
  [ "$(listed "$view" "$list" | jq -cS '.[] | select(.id == "alp-a8a8") | del(.blocked, .depth)')" = "$(jq -cS '.[] | select(.id == "alp-a8a8") | del(.blocked, .depth)' <<< "$list")" ]
}
