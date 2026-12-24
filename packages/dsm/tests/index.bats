#!/usr/bin/env bats
# dsm index (anfs-adru2): the source's SQLite index in dsm's cache, the only reader. dsm list
# reads it; a read finds a stale index and brings it current first;
# what an incremental refresh makes is what a rebuild makes. The fixture is project acme's: its
# source ~/docs, its code repo ~/code.
# Run: bats packages/dsm/tests/index.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

# item <id-slug> <front matter lines, \n-escaped> [body]: items/<id-slug>.md in ~/docs
item() { file "docs/items/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
commit_docs() { git -C "$HOME/docs" add -A && git -C "$HOME/docs" commit -qm "${1:-docs}"; }
code_commit() { git -C "$HOME/code" commit -q --allow-empty -m "$(printf '%s\n\nDsm-Item: %s' "$1" "$2")"; }
# The store's index: named by its id (.anfs/id, anfs-49apq)
IDX() { printf '%s/.cache/dsm/%s.sqlite3' "$HOME" "$(cat "$HOME/docs/.anfs/id")"; }
DB() { sqlite3 "$(IDX)" "$@"; }
event() { mkdir -p "$HOME/.local/state/anfs/events/machine"; printf '%s' "$2" >> "$HOME/.local/state/anfs/events/machine/$1"; }

# Every table as rows, in an order that is the data's (not the rowids'), positions as ranks: what
# a rebuild and an incremental refresh must agree on
dump() {
  DB <<'SQL'
.mode list
SELECT 'items', path, id, title, kind, state, unit, after, needs, alias, aliases, created, closed, priority, assignee, tags, repos, after_json, aliases_json, tags_json, repos_json, needs_line, tasks_done, tasks_total, needs_at, body, ids, blob, "commit" FROM items ORDER BY path;
SELECT 'units', path, id, state, objective, tags, body, blob, "commit" FROM units ORDER BY path;
SELECT 'features', unit, n, uord, ref, item, priority, feature, path, line FROM features ORDER BY unit, n;
SELECT 'docs', path, item, type, title, description, body, blob, "commit" FROM docs ORDER BY path;
SELECT 'attachments', * FROM attachments ORDER BY path;
SELECT 'questions', path, k, item, round, qid, prompt, type, options, state, value, note, asked_by, session, asked_at, answered_by, answered_at, blob, "commit" FROM questions ORDER BY path, k;
SELECT 'repos', path, ord, label, common, counts, def, def_sha, refs FROM repos ORDER BY path;
SELECT 'commits', repo, sha, short, merged, pos, time, author, subject FROM commits ORDER BY repo, merged, pos;
SELECT 'commit_items', * FROM commit_items ORDER BY repo, sha, k;
SELECT 'commit_trailers', * FROM commit_trailers ORDER BY repo, sha, k;
SELECT 'branches', * FROM branches ORDER BY repo, name;
SELECT 'branch_ids', * FROM branch_ids ORDER BY repo, name, k;
SELECT 'event_files', * FROM event_files ORDER BY file;
SELECT 'events', * FROM events ORDER BY file, off;
SELECT 'fts', (SELECT count(*) FROM items_fts), (SELECT count(*) FROM docs_fts), (SELECT count(*) FROM questions_fts), (SELECT count(*) FROM commits_fts), (SELECT count(*) FROM units_fts);
SELECT 'meta', key, value FROM meta WHERE key NOT IN ('gen', 'built', 'indexed_at', 'build_at', 'build_kind', 'build_ms') ORDER BY key;
SQL
}

# dsm list's forms from the index, each to a fixed expectation: <rows> (--json's, each item's "id
# state progress merged unmerged blocked", by path, as a jq -c array); the table the same items
# and progress; filtered with no --sort (SQLite's JSON, the filters anfs_list_match's:
# anfs-lpqdz) what the whole list's rows those filters keep are; --up this store's rows, labelled
lists() {
  local rows="$1" all args want
  all=$(dsm ls --json)
  [ "$(jq -c 'map("\(.id) \(.state) \(.progress) \(.merged) \(.unmerged) \(.blocked)")' <<< "$all")" = "$rows" ] ||
    { echo "dsm ls --json: $(jq -c 'map("\(.id) \(.state) \(.progress) \(.merged) \(.unmerged) \(.blocked)")' <<< "$all")" >&2; return 1; }
  [ "$(dsm ls | awk -F'\t' '{ print $1 " " $5 }')" = "$(jq -r '.[] | "\(.id) \(.progress // "-")"' <<< "$all")" ]
  [ "$(dsm ls --state draft,ready --sort=-id --json | jq -c 'map(.id)')" = "$(jq -c 'map(select(.state == "draft" or .state == "ready") | .id) | sort | reverse' <<< "$all")" ]
  for args in "--state draft,ready" "--kind bug,plan --needs person" "--state nosuch" "--up" "--up --unit alpha"; do
    case "$args" in
      "--state draft,ready") want=$(jq -c 'map(select(.state == "draft" or .state == "ready") | .id)' <<< "$all") ;;
      "--kind bug,plan --needs person") want=$(jq -c 'map(select((.kind == "bug" or .kind == "plan") and ((.needs // "") | split(" ") | index("person") != null)) | .id)' <<< "$all") ;;
      "--state nosuch") want='[]' ;;
      "--up") want=$(jq -c 'map(.id)' <<< "$all") ;;
      "--up --unit alpha") want=$(jq -c 'map(select(.unit == "alpha") | .id)' <<< "$all") ;;
    esac
    # shellcheck disable=SC2086 # the flags
    [ "$(dsm ls $args --json | jq -c 'map(.id)')" = "$want" ] || { echo "dsm ls $args --json: $(dsm ls $args --json)" >&2; return 1; }
  done
  [ "$(dsm ls --up --json | jq -r 'map(.store) | unique | join(",")')" = acme ]
}

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  git init -q -b main "$HOME/docs"
  repo code
  file docs/units/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | Item |\n|---|---|---|\n| P1 | Login | acme-k3q7 |\n| P2 | Search the store | |\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit: alpha\nalias: [alpha/01]\ncreated: 2026-12-01\npriority: 1\n" "# One\n\nThe sqlite index of a source.\n\n## Tasks\n\n- [x] a\n- [ ] b\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: \"Two: quoted\"\nkind: bug\nstate: draft\nunit: alpha\nafter: [acme-k3q7]\nneeds: person\n" "**Needs the person:** a key.\n"
  file docs/items/acme-k3q7-build-the-one.research.md "---\ntype: research\ndescription: What we found\n---\n\n# Found\n\nText.\n"
  file docs/notes/plan.md "# A note\n\nOn indexes.\n"
  file docs/.anfs/id "acme2store\n"
  commit_docs init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  code_commit "the first" acme-k3q7
  code_commit "a row's" "alpha#search-the-store"
  event 2026-12.jsonl '{"id":"e1","type":"io.anfs.package.installed","time":"2026-12-01T00:00:00Z","source":"/anfs/host","subject":"x","data":{"a":1}}
{"id":"e2","type":"io.anfs.package.failed","time":"2026-12-02T00:00:00Z","source":"/anfs/host"}
'
  cd "$HOME/docs"
}

@test "index: dsm list reads it" {
  lists '["acme-k3q7 ready merged 1 0 false","acme-x9z2 draft null 0 0 true"]'
  [ -f "$(IDX)" ]
  run dsm index --path
  [ "$output" = "$(IDX)" ]
  [ "$(DB "SELECT count(*) FROM items")" = 2 ]
  # progress from the code repo: the item's id, and a catalog row's slug (no item: its own)
  [ "$(jf "$(dsm ls --json)" '.[] | select(.id == "acme-k3q7") | "\(.progress) \(.merged) \(.tasks_done)/\(.tasks_total) \(.priority)"')" = "merged 1 1/2 1" ]
  [ "$(DB "SELECT ref FROM commit_items WHERE kind = 'row'")" = "alpha#search-the-store" ]
  # a branch named for an item, unmerged commits: active
  git -C "$HOME/code" checkout -qb acme-x9z2-fix
  code_commit "fixing" acme-x9z2
  git -C "$HOME/code" checkout -q main
  lists '["acme-k3q7 ready merged 1 0 false","acme-x9z2 draft active 0 1 true"]'
  [ "$(jf "$(dsm ls --json)" '.[] | select(.id == "acme-x9z2") | "\(.progress) \(.unmerged) \(.branches | join(","))"')" = "active 1 code:acme-x9z2-fix" ]
}

@test "index: dsm list pages (anfs-2osq0): the filters its WHERE, --limit and --after its keyset, the cursor stable as items come and go; --sort and --up page in anfs_table" {
  local k all got cur out n
  for k in 1 2 3 4 5 6 7 8 9; do
    item "acme-p00$k-page" "id: acme-p00$k\ntitle: Page $k\nkind: $( (( k % 2 )) && echo task || echo bug )\nstate: ready\nunit: alpha\n" "# Page $k\n"
  done
  commit_docs pages
  all=$(dsm ls --json | jq -r '[.[].id] | join(",")')
  [ "$all" = "acme-k3q7,acme-p001,acme-p002,acme-p003,acme-p004,acme-p005,acme-p006,acme-p007,acme-p008,acme-p009,acme-x9z2" ]
  # no limit: every row, the array as ever; paged, {rows, next_cursor} until the last page
  got="" cur="" n=0
  while :; do
    out=$(dsm ls --json --limit 4 ${cur:+--after "$cur"})
    got+="$(jq -r '[.rows[].id] | join(",")' <<< "$out"),"
    cur=$(jq -r '.next_cursor // empty' <<< "$out")
    n=$(( n + 1 ))
    [[ -n "$cur" ]] || break
  done
  [ "$n" = 3 ] && [ "${got%,}" = "$all" ]
  # by --offset (anfs-gptfs Q18): LIMIT and OFFSET in the query, the total the filters match
  [ "$(dsm ls --json --limit 4 --offset 4 | jq -c '[([.rows[].id] | join(",")), .total, .offset]')" = '["acme-p004,acme-p005,acme-p006,acme-p007",11,4]' ]
  [ "$(dsm ls --json --kind bug --limit 2 --offset 2 | jq -c '[([.rows[].id] | join(",")), .total, .offset, has("next_cursor")]')" = '["acme-p006,acme-p008",5,2,true]' ]
  [ "$(dsm ls --json --kind 'b\ug' --limit 2 --offset 2 | jq -c '[([.rows[].id] | join(",")), .total, .offset]')" = '["acme-p006,acme-p008",5,2]' ]
  [ "$(dsm ls --json --offset 9 | jq -c '[([.rows[].id] | join(",")), .total, has("next_cursor")]')" = '["acme-p009,acme-x9z2",11,false]' ]
  [ "$(dsm ls --json --limit 4 --offset 40 | jq -c '[(.rows | length), .total]')" = '[0,11]' ]
  [ "$(dsm ls --json --limit 4 | jq -c '[.total, .offset]')" = '[11,0]' ]
  # the same pages as a table: the next page's flag on stderr
  run --separate-stderr dsm ls --limit 4
  [ "${#lines[@]}" = 4 ] && [[ "$stderr" == *"next: dsm list … --after "* ]]
  cur="${stderr##*--after }"
  [ "$(dsm ls --after "$cur" | cut -f1 | paste -sd, -)" = "acme-p004,acme-p005,acme-p006,acme-p007,acme-p008,acme-p009,acme-x9z2" ]
  # filtered: a page of what passes (SQL's WHERE); one SQL cannot say (a \) the same, paged in bash
  for k in bug 'b\ug'; do
    out=$(dsm ls --json --kind "$k" --limit 3)
    [ "$(jq -r '[.rows[].id] | join(",")' <<< "$out")" = "acme-p002,acme-p004,acme-p006" ]
    [ "$(dsm ls --json --kind "$k" --after "$(jq -r .next_cursor <<< "$out")" | jq -r '[.rows[].id] | join(",")')" = "acme-p008,acme-x9z2" ]
  done
  # stable: rows before the cursor's come and go, and one after goes; the next page is after the
  # cursor's row all the same (an offset would skip or repeat)
  out=$(dsm ls --json --limit 4)
  cur=$(jq -r .next_cursor <<< "$out")
  item "acme-a000-first" "id: acme-a000\ntitle: First\nkind: task\nstate: ready\nunit: alpha\n"
  git -C "$HOME/docs" rm -q items/acme-p002-page.md items/acme-p004-page.md
  commit_docs churn
  [ "$(dsm ls --json --limit 4 --after "$cur" | jq -r '[.rows[].id] | join(",")')" = "acme-p005,acme-p006,acme-p007,acme-p008" ]
  # --sort: anfs_table pages, ties by the id; its cursor is its order's, refused in another
  out=$(dsm ls --json --sort=-id --limit 5)
  [ "$(jq -r '[.rows[].id] | join(",")' <<< "$out")" = "acme-x9z2,acme-p009,acme-p008,acme-p007,acme-p006" ]
  [ "$(dsm ls --json --sort=-id --after "$(jq -r .next_cursor <<< "$out")" | jq -r '[.rows[].id] | join(",")')" = "acme-p005,acme-p003,acme-p001,acme-k3q7,acme-a000" ]
  run dsm ls --json --after "$(jq -r .next_cursor <<< "$out")"
  [ "$status" -eq 64 ] && [[ "$output" == *"not a cursor of this list in this order"* ]]
  # --up: the stores' rows as one list, paged by anfs_table
  out=$(dsm ls --up --json --limit 6)
  [ "$(jq -r '.rows | length' <<< "$out")" = 6 ]
  [ "$(dsm ls --up --json --after "$(jq -r .next_cursor <<< "$out")" | jq -r '[.rows[].id] | join(",")')" = "acme-p007,acme-p008,acme-p009,acme-x9z2" ]
  # --limit is a number from 1; --after a cursor; the help says both
  run dsm ls --limit 0
  [ "$status" -eq 64 ]
  run dsm ls --after nonsense
  [ "$status" -eq 64 ]
  run dsm ls --help
  [[ "$output" == *"--limit=<N>"* && "$output" == *"--after=<CURSOR>"* ]]
}

@test "index: what it holds, each row stamped; FTS5 with snippets" {
  run dsm index
  [ "$status" -eq 0 ]
  [[ "$output" == *"2 items, 2 documents, 0 questions, 4 commits, 2 events"* ]]
  # an item's stamp: its blob as git hashes it, the commit that last changed it
  [ "$(DB "SELECT blob FROM items WHERE id = 'acme-x9z2'")" = "$(git hash-object items/acme-x9z2-two.md)" ]
  [ "$(DB "SELECT \"commit\" FROM items WHERE id = 'acme-x9z2'")" = "$(git rev-parse HEAD)" ]
  # an attachment: its item, its type; a document's title its heading when it has none
  [ "$(DB "SELECT item || ' ' || type FROM attachments")" = "acme-k3q7 research" ]
  [ "$(DB "SELECT title FROM docs WHERE path = 'notes/plan.md'")" = "A note" ]
  [[ "$(DB "SELECT snippet(items_fts, 1, '[', ']', '…', 4) FROM items_fts WHERE items_fts MATCH 'sqlite'")" == *"The [sqlite] index"* ]]
  [ "$(DB "SELECT severity FROM events WHERE id = 'e2'")" = error ]
  [ "$(DB "SELECT data ->> '\$.a' FROM events WHERE id = 'e1'")" = 1 ]
  # a file not yet committed: its commit is none
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\n"
  dsm index >/dev/null
  [ "$(DB "SELECT coalesce(\"commit\", 'none') FROM items WHERE id = 'acme-n3w1'")" = none ]
  # the Q&A sidecars' questions (FORMAT.md 2.10)
  file docs/items/acme-k3q7.qa.yml "type: qa\nitem: acme-k3q7\nrounds:\n  - round: 1\n    asked_by: {harness: agent-a, session: s1}\n    asked_at: \"2026-12-19T14:00:00+08:00\"\n    questions:\n      - id: Q1\n        prompt: Ship the index?\n        type: bool\n        state: answered\n        value: true\n        answered_by: human:rj\n        answered_at: \"2026-12-19T15:00:00+08:00\"\n      - id: Q2\n        prompt: Which store?\n        type: select\n        options: [sqlite, duckdb]\n        state: open\n"
  run dsm index
  [[ "$output" == *"2 questions"* ]]
  [ "$(DB "SELECT group_concat(qid || ':' || state || ':' || coalesce(value, '-') || ':' || asked_by, ' ') FROM questions")" = "Q1:answered:true:agent-a Q2:open:-:agent-a" ]
  [ "$(DB "SELECT type FROM attachments WHERE path = 'items/acme-k3q7.qa.yml'")" = qa ]
  [ "$(DB "SELECT qid FROM questions_fts JOIN questions ON questions.n = questions_fts.rowid WHERE questions_fts MATCH 'store'")" = Q2 ]
}

@test "index: every trailer of each commit (key, value, final: git's last paragraph); a Dsm-Item: above a blank line counts, one in prose never" {
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'split\n\nWhy it is.\n\nDsm-Item: acme-k3q7\n\nCo-Authored-By: A <a@example.com>\nAgent-Session: https://x/s1\n  folded')"
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'prose\n\nThe Dsm-Item: acme-x9z2 line, in a sentence.\n\nDsm-Item: acme-x9z2 and\nmore prose')"
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'one block\n\nDsm-Item: acme-x9z2\nco-authored-by: B <b@example.com>\nDsm-Item:')"
  dsm index >/dev/null
  sha=$(git -C "$HOME/code" rev-parse HEAD~2)
  [ "$(DB "SELECT group_concat(k || '|' || key || '|' || value || '|' || final, ',') FROM (SELECT * FROM commit_trailers WHERE sha = '$sha' ORDER BY k)")" = \
    "1|Dsm-Item|acme-k3q7|0,2|Co-Authored-By|A <a@example.com>|1,3|Agent-Session|https://x/s1 folded|1" ]
  # the prose commit has none
  [ "$(DB "SELECT count(*) FROM commit_trailers WHERE sha = '$(git -C "$HOME/code" rev-parse HEAD~1)'")" = 0 ]
  [ "$(DB "SELECT group_concat(key || '=' || value, ',') FROM (SELECT * FROM commit_trailers WHERE sha = '$(git -C "$HOME/code" rev-parse HEAD)' ORDER BY k)")" = \
    "Dsm-Item=acme-x9z2,co-authored-by=B <b@example.com>,Dsm-Item=" ]
  # the items: the split one's and the one block's; progress counts them
  [ "$(DB "SELECT group_concat(ref, ',') FROM (SELECT ref FROM commit_items x JOIN commits c USING (repo, sha) WHERE c.subject IN ('split', 'prose', 'one block') ORDER BY ref)")" = "acme-k3q7,acme-x9z2" ]
  [ "$(jf "$(dsm ls --json)" '[.[] | select(.id == "acme-k3q7" or .id == "acme-x9z2") | "\(.id):\(.merged)"] | sort | join(",")')" = "acme-k3q7:2,acme-x9z2:1" ]
  [ "$(jf "$(dsm ls --json)" '.[] | select(.id == "acme-k3q7") | .merged')" = 2 ]
}

@test "index: a stale index is found before a read, and brought current first" {
  dsm index >/dev/null
  run dsm index --check
  [ "$status" -eq 0 ]
  [[ "$output" == *current ]]
  # a commit in the source: stale; the next list has the new title without dsm index
  sed -i.bak 's/^title: Build the one/title: Build it now/' items/acme-k3q7-build-the-one.md && rm -f items/*.bak
  commit_docs retitle
  run dsm index --check
  [ "$status" -eq 1 ]
  [[ "$output" == *stale ]]
  [[ "$(dsm ls)" == *"Build it now"* ]]
  run dsm index --check
  [ "$status" -eq 0 ]
  # an edit not committed, then another edit of the same file
  sed -i.bak 's/^state: ready/state: done/' items/acme-k3q7-build-the-one.md && rm -f items/*.bak
  [ "$(dsm ls --json | jq -r '.[0].state')" = done ]
  sed -i.bak 's/^state: done/state: dropped/' items/acme-k3q7-build-the-one.md && rm -f items/*.bak
  [ "$(dsm ls --json | jq -r '.[0].state')" = dropped ]
  # and changed back: the file is as committed again
  git checkout -q -- items/acme-k3q7-build-the-one.md
  [ "$(dsm ls --json | jq -r '.[0].state')" = ready ]
  # a commit in a code repo, a branch, the event log growing
  code_commit "more" acme-x9z2
  run dsm index --check
  [ "$status" -eq 1 ]
  [ "$(jf "$(dsm ls --json)" '.[] | select(.id == "acme-x9z2") | .merged')" = 1 ]
  git -C "$HOME/code" branch acme-k3q7-next
  [ "$(jf "$(dsm ls --json)" '.[] | select(.id == "acme-k3q7") | .progress')" = active ]
  event 2026-12.jsonl '{"id":"e3","type":"io.anfs.package.installed","time":"2026-12-03T00:00:00Z"}
'
  run dsm index --check
  [ "$status" -eq 1 ]
  dsm ls >/dev/null
  [ "$(DB "SELECT count(*) FROM events")" = 3 ]
  run dsm index
  [[ "$output" == *"current"* ]]
}

@test "index: a rebuild makes what the incremental refreshes made" {
  dsm index >/dev/null
  # the source: an item added, one edited, one removed (each committed or not); a unit's catalog
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\nalias: [alpha#login-two]\n"
  dsm ls >/dev/null
  commit_docs new
  sed -i.bak 's/^needs: person/needs: [person, ops]/' items/acme-x9z2-two.md && rm -f items/*.bak
  dsm ls >/dev/null
  git rm -q items/acme-k3q7-build-the-one.research.md
  printf '| P3 | Login two | |\n' >> units/alpha.md
  dsm ls >/dev/null
  commit_docs more
  file docs/items/acme-x9z2.qa.yml "type: qa\nitem: acme-x9z2\nrounds:\n  - round: 1\n    questions:\n      - id: Q1\n        prompt: Which key?\n        type: text\n        state: open\n"
  dsm ls >/dev/null
  # the code repo: commits on main, one naming an old name, a branch; then main rewritten
  code_commit "via an alias" "alpha#login-two"
  git -C "$HOME/code" checkout -qb acme-n3w1-try
  code_commit "trying" acme-n3w1
  git -C "$HOME/code" checkout -q main
  dsm ls >/dev/null
  git -C "$HOME/code" commit -q --amend --allow-empty -m "$(printf 'via an alias, again\n\nDsm-Item: alpha#login-two')"
  code_commit "after the rewrite" acme-x9z2
  dsm ls >/dev/null
  # the split form: Dsm-Item: a paragraph above the other trailers (trailers.awk reads both)
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'split\n\nDsm-Item: acme-x9z2\n\nCo-Authored-By: A <a@example.com>')"
  dsm ls >/dev/null
  # the branch merged
  git -C "$HOME/code" merge -q --no-ff -m merge acme-n3w1-try
  git -C "$HOME/code" branch -qD acme-n3w1-try
  dsm ls >/dev/null
  # the event log: a line, then half of one (a writer mid-line), then its end; another month
  event 2026-12.jsonl '{"id":"e3","type":"io.anfs.run.working","time":"2026-12-03T00:00:00Z"}
{"id":"e4","type":"io.anfs.run.f'
  dsm ls >/dev/null
  [ "$(DB "SELECT count(*) FROM events")" = 3 ]
  event 2026-12.jsonl 'ailed","time":"2026-12-04T00:00:00Z"}
'
  event 2026-11.bus.jsonl '{"id":"e0","type":"io.anfs.bus.x","time":"2026-11-30T00:00:00Z"}
'
  lists '["acme-k3q7 ready merged 1 0 false","acme-n3w1 draft merged 3 0 false","acme-x9z2 draft merged 2 0 true"]'
  [ "$(DB "SELECT severity FROM events WHERE id = 'e4'")" = error ]
  incremental=$(dump)
  run dsm index --rebuild
  [ "$status" -eq 0 ]
  rebuilt=$(dump)
  [ "$incremental" = "$rebuilt" ] || { diff <(printf '%s\n' "$incremental") <(printf '%s\n' "$rebuilt") >&2; false; }
  lists '["acme-k3q7 ready merged 1 0 false","acme-n3w1 draft merged 3 0 false","acme-x9z2 draft merged 2 0 true"]'
  # and deleting it loses nothing: the next read builds it again
  rm -f "$(IDX)"
  lists '["acme-k3q7 ready merged 1 0 false","acme-n3w1 draft merged 3 0 false","acme-x9z2 draft merged 2 0 true"]'
  [ "$(dump)" = "$rebuilt" ]
}

@test "index: reads at once, each refreshing: one wins, the others are thrown away or redone; the index is whole" {
  dsm index >/dev/null
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\n"
  code_commit "more" acme-n3w1
  local pids=() p
  for p in 1 2 3 4; do dsm ls --json > "$BATS_TEST_TMPDIR/ls$p" & pids+=($!); done
  for p in "${pids[@]}"; do wait "$p"; done
  for p in 2 3 4; do cmp "$BATS_TEST_TMPDIR/ls1" "$BATS_TEST_TMPDIR/ls$p"; done
  [ "$(jf "$(cat "$BATS_TEST_TMPDIR/ls1")" '.[] | select(.id == "acme-n3w1") | .merged')" = 1 ]
  run dsm index --check
  [ "$status" -eq 0 ]
  incremental=$(dump)
  dsm index --rebuild >/dev/null
  [ "$incremental" = "$(dump)" ]
}

@test "index: a source that is not a git work tree has no index: its reads and dsm index say why" {
  rm -rf "$HOME/docs/.git"
  run dsm ls
  [ "$status" -eq 1 ]
  [[ "$output" == *"not the top of a git work tree"* ]]
  [ ! -f "$(IDX)" ]
  run dsm index
  [ "$status" -eq 1 ]
  [[ "$output" == *"not the top of a git work tree"* ]]
}
