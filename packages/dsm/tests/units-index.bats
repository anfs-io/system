#!/usr/bin/env bats
# dsm index (anfs-adru2): the source's SQLite index in dsm's cache, the only reader. dsm item list
# reads it; a read finds a stale index and brings it current first;
# what an incremental refresh makes is what a rebuild makes. The fixture is project acme's: its
# source ~/docs, its code repo ~/code.
# Run: bats packages/dsm/tests/units-index.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

# item <id-slug> <front matter lines, \n-escaped> [body]: records/<id-slug>.md in ~/docs
item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
commit_docs() { git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm "${1:-docs}"; }
code_commit() { git -C "$HOME/code" commit -q --allow-empty -m "$(printf '%s\n\nDsm-Item: %s' "$1" "$2")"; }
# The store's index: named by its id (store.yml's id:, anfs-49apq)
IDX() { printf '%s/.cache/anfs/tools/dsm/%s.sqlite3' "$HOME" "$(sed -n "s/^id: *//p" "$HOME/docs/store.yml")"; }
DB() { sqlite3 "$(IDX)" "$@"; }
event() { mkdir -p "$HOME/.local/state/anfs/events/machine"; printf '%s' "$2" >> "$HOME/.local/state/anfs/events/machine/$1"; }

# dsm item list's forms from the index, each to a fixed expectation: <rows> (--json's, each item's "id
# state progress merged unmerged blocked", by path, as a jq -c array); the table the same items
# and progress; filtered with no --sort (SQLite's JSON, the filters anfs_list_match's:
# anfs-lpqdz) what the whole list's rows those filters keep are; --up this store's rows, labelled
lists() {
  local rows="$1" all args want
  all=$(dsm item ls --json)
  [ "$(jq -c 'map("\(.id) \(.state) \(.progress) \(.merged) \(.unmerged) \(.blocked)")' <<< "$all")" = "$rows" ] ||
    { echo "dsm item ls --json: $(jq -c 'map("\(.id) \(.state) \(.progress) \(.merged) \(.unmerged) \(.blocked)")' <<< "$all")" >&2; return 1; }
  [ "$(dsm item ls | awk -F'\t' '{ print $1 " " $5 }')" = "$(jq -r '.[] | "\(.id) \(.progress // "-")"' <<< "$all")" ]
  [ "$(dsm item ls --state draft,ready --sort=-id --json | jq -c 'map(.id)')" = "$(jq -c 'map(select(.state == "draft" or .state == "ready") | .id) | sort | reverse' <<< "$all")" ]
  for args in "--state draft,ready" "--kind bug,plan --needs person" "--state nosuch" "--up" "--up --unit alpha"; do
    case "$args" in
      "--state draft,ready") want=$(jq -c 'map(select(.state == "draft" or .state == "ready") | .id)' <<< "$all") ;;
      "--kind bug,plan --needs person") want=$(jq -c 'map(select((.kind == "bug" or .kind == "plan") and ((.needs // "") | split(" ") | index("person") != null)) | .id)' <<< "$all") ;;
      "--state nosuch") want='[]' ;;
      "--up") want=$(jq -c 'map(.id)' <<< "$all") ;;
      "--up --unit alpha") want=$(jq -c 'map(select(.unit_id == "alpha") | .id)' <<< "$all") ;;
    esac
    # shellcheck disable=SC2086 # the flags
    [ "$(dsm item ls $args --json | jq -c 'map(.id)')" = "$want" ] || { echo "dsm item ls $args --json: $(dsm item ls $args --json)" >&2; return 1; }
  done
  [ "$(dsm item ls --up --json | jq -r 'map(.store) | unique | join(",")')" = acme ]
}

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  git init -q -b main "$HOME/docs"
  repo code
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | Item |\n|---|---|---|\n| P1 | Login | acme-k3q7 |\n| P2 | Search the store | |\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\ncreated_at: 2026-12-01\npriority: 1\n" "# One\n\nThe sqlite index of a source.\n\n## Tasks\n\n- [x] a\n- [ ] b\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: \"Two: quoted\"\nkind: bug\nstate: draft\nunit_id: alpha\nblocked_by_ids: [acme-k3q7]\nneeds: person\n" "**Needs the person:** a key.\n"
  file docs/records/acme-k3q7-build-the-one.research.md "---\ntype: document\nkind: research\ndescription: What we found\n---\n\n# Found\n\nText.\n"
  file docs/notes/plan.md "# A note\n\nOn indexes.\n"
  file docs/store.yml "id: acme2store\n"
  commit_docs init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  code_commit "the first" acme-k3q7
  code_commit "a row's" "alpha#search-the-store"
  event 2026-12.jsonl '{"id":"e1","type":"io.anfs.package.installed","time":"2026-12-01T00:00:00Z","source":"/anfs/host","subject":"x","data":{"a":1}}
{"id":"e2","type":"io.anfs.package.failed","time":"2026-12-02T00:00:00Z","source":"/anfs/host"}
'
  cd "$HOME/docs"
}

@test "index: dsm item list reads it" {
  lists '["acme-k3q7 ready merged 1 0 false","acme-x9z2 draft null 0 0 true"]'
  [ -f "$(IDX)" ]
  run dsm index --path
  [ "$output" = "$(IDX)" ]
  [ "$(DB "SELECT count(*) FROM records WHERE type = 'items'")" = 2 ]
  # progress from the code repo: the item's id, and a catalog row's slug (no item: its own)
  [ "$(jf "$(dsm item ls --json)" '.[] | select(.id == "acme-k3q7") | "\(.progress) \(.merged) \(.done_tasks_count)/\(.tasks_count) \(.priority)"')" = "merged 1 1/2 1" ]
  [ "$(DB "SELECT record_id FROM commit_items WHERE kind = 'row'")" = "alpha#search-the-store" ]
  # a branch named for an item, unmerged commits: active
  git -C "$HOME/code" checkout -qb acme-x9z2-fix
  code_commit "fixing" acme-x9z2
  git -C "$HOME/code" checkout -q main
  lists '["acme-k3q7 ready merged 1 0 false","acme-x9z2 draft active 0 1 true"]'
  [ "$(jf "$(dsm item ls --json)" '.[] | select(.id == "acme-x9z2") | "\(.progress) \(.unmerged) \(.branches | join(","))"')" = "active 1 code:acme-x9z2-fix" ]
}

@test "index: dsm item list pages (anfs-2osq0): the filters its WHERE, --limit and --after its keyset, the cursor stable as items come and go; --sort and --up page in anfs_table" {
  local k all got cur out n
  for k in 1 2 3 4 5 6 7 8 9; do
    item "acme-p00$k-page" "id: acme-p00$k\ntitle: Page $k\nkind: $( (( k % 2 )) && echo task || echo bug )\nstate: ready\nunit_id: alpha\n" "# Page $k\n"
  done
  commit_docs pages
  all=$(dsm item ls --json | jq -r '[.[].id] | join(",")')
  [ "$all" = "acme-k3q7,acme-p001,acme-p002,acme-p003,acme-p004,acme-p005,acme-p006,acme-p007,acme-p008,acme-p009,acme-x9z2" ]
  # no limit: every row, the array as ever; paged, {rows, next_cursor} until the last page
  got="" cur="" n=0
  while :; do
    out=$(dsm item ls --json --limit 4 ${cur:+--after "$cur"})
    got+="$(jq -r '[.rows[].id] | join(",")' <<< "$out"),"
    cur=$(jq -r '.next_cursor // empty' <<< "$out")
    n=$(( n + 1 ))
    [[ -n "$cur" ]] || break
  done
  [ "$n" = 3 ] && [ "${got%,}" = "$all" ]
  # by --offset (anfs-gptfs Q18): LIMIT and OFFSET in the query, the total the filters match
  [ "$(dsm item ls --json --limit 4 --offset 4 | jq -c '[([.rows[].id] | join(",")), .total, .offset]')" = '["acme-p004,acme-p005,acme-p006,acme-p007",11,4]' ]
  [ "$(dsm item ls --json --kind bug --limit 2 --offset 2 | jq -c '[([.rows[].id] | join(",")), .total, .offset, has("next_cursor")]')" = '["acme-p006,acme-p008",5,2,true]' ]
  [ "$(dsm item ls --json --kind 'b\ug' --limit 2 --offset 2 | jq -c '[([.rows[].id] | join(",")), .total, .offset]')" = '["acme-p006,acme-p008",5,2]' ]
  [ "$(dsm item ls --json --offset 9 | jq -c '[([.rows[].id] | join(",")), .total, has("next_cursor")]')" = '["acme-p009,acme-x9z2",11,false]' ]
  [ "$(dsm item ls --json --limit 4 --offset 40 | jq -c '[(.rows | length), .total]')" = '[0,11]' ]
  [ "$(dsm item ls --json --limit 4 | jq -c '[.total, .offset]')" = '[11,0]' ]
  # the same pages as a table: the next page's flag on stderr
  run --separate-stderr dsm item ls --limit 4
  [ "${#lines[@]}" = 4 ] && [[ "$stderr" == *"next: dsm item list … --after "* ]]
  cur="${stderr##*--after }"
  [ "$(dsm item ls --after "$cur" | cut -f1 | paste -sd, -)" = "acme-p004,acme-p005,acme-p006,acme-p007,acme-p008,acme-p009,acme-x9z2" ]
  # filtered: a page of what passes (SQL's WHERE); one SQL cannot say (a \) the same, paged in bash
  for k in bug 'b\ug'; do
    out=$(dsm item ls --json --kind "$k" --limit 3)
    [ "$(jq -r '[.rows[].id] | join(",")' <<< "$out")" = "acme-p002,acme-p004,acme-p006" ]
    [ "$(dsm item ls --json --kind "$k" --after "$(jq -r .next_cursor <<< "$out")" | jq -r '[.rows[].id] | join(",")')" = "acme-p008,acme-x9z2" ]
  done
  # stable: rows before the cursor's come and go, and one after goes; the next page is after the
  # cursor's row all the same (an offset would skip or repeat)
  out=$(dsm item ls --json --limit 4)
  cur=$(jq -r .next_cursor <<< "$out")
  item "acme-a000-first" "id: acme-a000\ntitle: First\nkind: task\nstate: ready\nunit_id: alpha\n"
  git -C "$HOME/docs" rm -q records/acme-p002-page.md records/acme-p004-page.md
  commit_docs churn
  [ "$(dsm item ls --json --limit 4 --after "$cur" | jq -r '[.rows[].id] | join(",")')" = "acme-p005,acme-p006,acme-p007,acme-p008" ]
  # --sort: anfs_table pages, ties by the id; its cursor is its order's, refused in another
  out=$(dsm item ls --json --sort=-id --limit 5)
  [ "$(jq -r '[.rows[].id] | join(",")' <<< "$out")" = "acme-x9z2,acme-p009,acme-p008,acme-p007,acme-p006" ]
  [ "$(dsm item ls --json --sort=-id --after "$(jq -r .next_cursor <<< "$out")" | jq -r '[.rows[].id] | join(",")')" = "acme-p005,acme-p003,acme-p001,acme-k3q7,acme-a000" ]
  run dsm item ls --json --after "$(jq -r .next_cursor <<< "$out")"
  [ "$status" -eq 64 ] && [[ "$output" == *"not a cursor of this list in this order"* ]]
  # --up: the stores' rows as one list, paged by anfs_table
  out=$(dsm item ls --up --json --limit 6)
  [ "$(jq -r '.rows | length' <<< "$out")" = 6 ]
  [ "$(dsm item ls --up --json --after "$(jq -r .next_cursor <<< "$out")" | jq -r '[.rows[].id] | join(",")')" = "acme-p007,acme-p008,acme-p009,acme-x9z2" ]
  # --limit is a number from 1; --after a cursor; the help says both
  run dsm item ls --limit 0
  [ "$status" -eq 64 ]
  run dsm item ls --after nonsense
  [ "$status" -eq 64 ]
  run dsm item ls --help
  [[ "$output" == *"--limit=<N>"* && "$output" == *"--after=<CURSOR>"* ]]
}

