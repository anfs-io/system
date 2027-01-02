#!/usr/bin/env bats
# dsm index (anfs-adru2): the source's SQLite index in dsm's cache, the only reader. dsm list (the
# records, their fields and what git says of them) reads it; a read finds a stale index and brings
# it current first;
# what an incremental refresh makes is what a rebuild makes. The fixture is project acme's: its
# source ~/docs, its code repo ~/code.
# Run: bats packages/dsm/tests/index.bats </dev/null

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

# Every table as rows, in an order that is the data's (not the rowids'), positions as ranks: what
# a rebuild and an incremental refresh must agree on
dump() {
  DB <<'SQL'
.mode list
SELECT 'records', path, type, kind, id, title, name, created_at, updated_at, markers, done_tasks_count, tasks_count, body, names, blob_sha, commit_sha FROM records ORDER BY path;
SELECT 'record_fields', * FROM record_fields ORDER BY path;
SELECT 'record_links', * FROM record_links ORDER BY path, field, position;
SELECT 'docs', path, record_id, type, title, description, body, blob_sha, commit_sha, unit_id, item_ids FROM docs ORDER BY path;
SELECT 'attachments', * FROM attachments ORDER BY path;
SELECT 'questions', path, position, record_id, round, label, prompt, kind, options, state, value, note, asked_by, session_id, asked_at, answered_by, answered_at, blob_sha, commit_sha FROM questions ORDER BY path, position;
SELECT 'repos', path, position, name, common_dir, counted, default_branch, default_branch_sha, git_refs FROM repos ORDER BY path;
SELECT 'commits', repo_path, sha, short_sha, merged, position, committed_at, author, subject FROM commits ORDER BY repo_path, merged, position;
SELECT 'commit_items', * FROM commit_items ORDER BY repo_path, commit_sha, position;
SELECT 'commit_trailers', * FROM commit_trailers ORDER BY repo_path, commit_sha, position;
SELECT 'branches', * FROM branches ORDER BY repo_path, name;
SELECT 'branch_records', * FROM branch_records ORDER BY repo_path, branch_name, position;
SELECT 'events', * FROM events ORDER BY id;
SELECT 'record_changes', r.record_id, c.sha, r.field, r.old_value, r.new_value, r.changed_at FROM record_changes r LEFT JOIN commits c ON c.id = r.commit_id ORDER BY r.id;
SELECT 'fts', (SELECT count(*) FROM records_fts), (SELECT count(*) FROM docs_fts), (SELECT count(*) FROM questions_fts), (SELECT count(*) FROM commits_fts);
SELECT 'internal_metadata', key, CASE key WHEN 'event_cursor' THEN json_remove(value, '$.at') ELSE value END FROM internal_metadata WHERE key NOT IN ('generation', 'built_at', 'build_at', 'build_kind', 'build_ms') ORDER BY key;
SQL
}

# dsm list's forms from the index, each to a fixed expectation: <rows> (--keys git --json's, each
# record's "id state merged unmerged branches": its state: field, the commits naming it on the
# default branches and on others, the branches naming it; by path, as a jq -c array); the table the
# same records; --where and --type what the whole list's rows those keep are; --up this store's
# rows, labelled
GITROWS='map("\(.id) \(.fields.state // "-") \(.git.commits | map(select(.merged)) | length) \(.git.commits | map(select(.merged | not)) | length) \(.git.branches | join("+"))")'
lists() {
  local rows="$1" all args want
  all=$(dsm ls --keys git,state --json)
  [ "$(jq -c "$GITROWS" <<< "$all")" = "$rows" ] ||
    { echo "dsm ls --keys git --json: $(jq -c "$GITROWS" <<< "$all")" >&2; return 1; }
  [ "$(dsm ls | awk -F'\t' '{ print $1 }')" = "$(jq -r '.[].id' <<< "$all")" ]
  for args in "--where state=draft,ready" "--type units" "--where state=nosuch" "--up"; do
    case "$args" in
      "--where state=draft,ready") want=$(jq -c 'map(select(.fields.state == "draft" or .fields.state == "ready") | .id)' <<< "$all") ;;
      "--type units") want=$(jq -c 'map(select(.type == "units") | .id)' <<< "$all") ;;
      "--where state=nosuch") want='[]' ;;
      "--up") want=$(jq -c 'map(.id)' <<< "$all") ;;
    esac
    # shellcheck disable=SC2086 # the flags
    [ "$(dsm ls $args --json | jq -c 'map(.id)')" = "$want" ] || { echo "dsm ls $args --json: $(dsm ls $args --json)" >&2; return 1; }
  done
  [ "$(dsm ls --up --json | jq -r 'map(.store) | unique | join(",")')" = acme ]
}
# a record's commits on the default branches (what wim's progress counts merged)
merged() { dsm ls --keys git --json | jq -r --arg id "$1" '.[] | select(.id == $id) | .git.commits | map(select(.merged)) | length'; }

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  git init -q -b main "$HOME/docs"
  repo code
  file docs/records/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n\n## Features\n\n| P | Feature | Item |\n|---|---|---|\n| P1 | Login | acme-k3q7 |\n| P2 | Search the store | |\n"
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

@test "index: what it holds, each row stamped; FTS5 with snippets" {
  run dsm index
  [ "$status" -eq 0 ]
  [[ "$output" == *"3 records, 2 documents, 0 questions, 4 commits, 2 events"* ]]
  # a record's stamp: its blob as git hashes it, the commit that last changed it
  [ "$(DB "SELECT blob_sha FROM records WHERE id = 'acme-x9z2'")" = "$(git hash-object records/acme-x9z2-two.md)" ]
  [ "$(DB "SELECT commit_sha FROM records WHERE id = 'acme-x9z2'")" = "$(git rev-parse HEAD)" ]
  # an attachment: its item, its type; a document's title its heading when it has none
  [ "$(DB "SELECT record_id || ' ' || type FROM attachments")" = "acme-k3q7 research" ]
  [ "$(DB "SELECT title FROM docs WHERE path = 'notes/plan.md'")" = "A note" ]
  [[ "$(DB "SELECT snippet(records_fts, 1, '[', ']', '…', 4) FROM records_fts WHERE records_fts MATCH 'sqlite'")" == *"The [sqlite] index"* ]]
  [ "$(DB "SELECT severity FROM events WHERE id = 'e2'")" = error ]
  [ "$(DB "SELECT data ->> '\$.a' FROM events WHERE id = 'e1'")" = 1 ]
  # a file not yet committed: its commit is none
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\n"
  dsm index >/dev/null
  [ "$(DB "SELECT coalesce(commit_sha, 'none') FROM records WHERE id = 'acme-n3w1'")" = none ]
  # the Q&A sidecars' questions (FORMAT.md 2.10)
  file docs/records/acme-k3q7.qa.yml "type: qa\nrecord_id: acme-k3q7\nrounds:\n  - round: 1\n    asked_by: agent-a\n    session_id: s1\n    asked_at: \"2026-12-19T14:00:00+08:00\"\n    questions:\n      - id: Q1\n        prompt: Ship the index?\n        kind: bool\n        state: answered\n        value: true\n        answered_by: human:rj\n        answered_at: \"2026-12-19T15:00:00+08:00\"\n      - id: Q2\n        prompt: Which store?\n        kind: select\n        options: [sqlite, duckdb]\n        state: open\n"
  run dsm index
  [[ "$output" == *"2 questions"* ]]
  [ "$(DB "SELECT group_concat(label || ':' || state || ':' || coalesce(value, '-') || ':' || asked_by, ' ') FROM questions")" = "Q1:answered:true:agent-a Q2:open:-:agent-a" ]
  [ "$(DB "SELECT type FROM attachments WHERE path = 'records/acme-k3q7.qa.yml'")" = qa ]
  [ "$(DB "SELECT label FROM questions_fts JOIN questions ON questions.id = questions_fts.rowid WHERE questions_fts MATCH 'store'")" = Q2 ]
}

@test "index: every trailer of each commit (key, value, final: git's last paragraph); a Dsm-Item: above a blank line counts, one in prose never" {
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'split\n\nWhy it is.\n\nDsm-Item: acme-k3q7\n\nCo-Authored-By: A <a@example.com>\nAgent-Session: https://x/s1\n  folded')"
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'prose\n\nThe Dsm-Item: acme-x9z2 line, in a sentence.\n\nDsm-Item: acme-x9z2 and\nmore prose')"
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'one block\n\nDsm-Item: acme-x9z2\nco-authored-by: B <b@example.com>\nDsm-Item:')"
  dsm index >/dev/null
  sha=$(git -C "$HOME/code" rev-parse HEAD~2)
  [ "$(DB "SELECT group_concat(position || '|' || key || '|' || value || '|' || final, ',') FROM (SELECT * FROM commit_trailers WHERE commit_sha = '$sha' ORDER BY position)")" = \
    "1|Dsm-Item|acme-k3q7|0,2|Co-Authored-By|A <a@example.com>|1,3|Agent-Session|https://x/s1 folded|1" ]
  # the prose commit has none
  [ "$(DB "SELECT count(*) FROM commit_trailers WHERE commit_sha = '$(git -C "$HOME/code" rev-parse HEAD~1)'")" = 0 ]
  [ "$(DB "SELECT group_concat(key || '=' || value, ',') FROM (SELECT * FROM commit_trailers WHERE commit_sha = '$(git -C "$HOME/code" rev-parse HEAD)' ORDER BY position)")" = \
    "Dsm-Item=acme-x9z2,co-authored-by=B <b@example.com>,Dsm-Item=" ]
  # the items: the split one's and the one block's; a record's commits count them
  [ "$(DB "SELECT group_concat(record_id, ',') FROM (SELECT x.record_id FROM commit_items x JOIN commits c ON c.repo_path = x.repo_path AND c.sha = x.commit_sha WHERE c.subject IN ('split', 'prose', 'one block') ORDER BY x.record_id)")" = "acme-k3q7,acme-x9z2" ]
  [ "$(merged acme-k3q7):$(merged acme-x9z2)" = "2:1" ]
}

@test "index: a stale index is found before a read, and brought current first" {
  dsm index >/dev/null
  run dsm index --check
  [ "$status" -eq 0 ]
  [[ "$output" == *current ]]
  # a commit in the source: stale; the next list has the new title without dsm index
  sed -i.bak 's/^title: Build the one/title: Build it now/' records/acme-k3q7-build-the-one.md && rm -f records/*.bak
  commit_docs retitle
  run dsm index --check
  [ "$status" -eq 1 ]
  [[ "$output" == *stale ]]
  [[ "$(dsm ls)" == *"Build it now"* ]]
  run dsm index --check
  [ "$status" -eq 0 ]
  # an edit not committed, then another edit of the same file
  sed -i.bak 's/^state: ready/state: done/' records/acme-k3q7-build-the-one.md && rm -f records/*.bak
  [ "$(dsm ls --json | jq -r '.[0].fields.state')" = done ]
  sed -i.bak 's/^state: done/state: dropped/' records/acme-k3q7-build-the-one.md && rm -f records/*.bak
  [ "$(dsm ls --json | jq -r '.[0].fields.state')" = dropped ]
  # and changed back: the file is as committed again
  git checkout -q -- records/acme-k3q7-build-the-one.md
  [ "$(dsm ls --json | jq -r '.[0].fields.state')" = ready ]
  # a commit in a code repo, a branch, the event log growing
  code_commit "more" acme-x9z2
  run dsm index --check
  [ "$status" -eq 1 ]
  [ "$(merged acme-x9z2)" = 1 ]
  git -C "$HOME/code" branch acme-k3q7-next
  [ "$(jf "$(dsm ls --keys git --json)" '.[] | select(.id == "acme-k3q7") | .git.branches | join(",")')" = code:acme-k3q7-next ]
  event 2026-12.jsonl '{"id":"e3","type":"io.anfs.package.installed","time":"2026-12-03T00:00:00Z"}
'
  run dsm index --check
  [ "$status" -eq 1 ]
  dsm ls >/dev/null
  [ "$(DB "SELECT count(*) FROM events")" = 3 ]
  run dsm index
  [[ "$output" == *"current"* ]]
}

@test "index: the record types changed (a tool that declares one installed or removed): its records read again, no rebuild asked" {
  items() { dsm record list --json | jq '[.[] | select(.type == "items")] | length'; }
  local cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/kinds/declared"
  version() { dsm index --json | jq -r '.result.version'; }
  n=$(items) v=$(version)
  [ "$n" -gt 0 ]
  # the items' kind gone from the register: they are no record type dsm keeps, and the index says
  # so; the store's version is another (a cache kept under it is not used)
  cp "$cache" "$cache.both"
  grep -v '^items ' "$cache.both" > "$cache"
  [ "$(items)" = 0 ]
  [ "$(version)" != "$v" ]
  # the kind back: the same items, from the index brought current, and the version as it was
  cp "$cache.both" "$cache"
  [ "$(items)" = "$n" ]
  [ "$(version)" = "$v" ]
  run dsm index --check
  [ "$status" -eq 0 ]
}

@test "index: a rebuild makes what the incremental refreshes made" {
  dsm index >/dev/null
  # (a catalog row's slug names the row's unit: an item has no old names, FORMAT 3)
  local WANT='["acme-k3q7 ready 1 0 ","acme-n3w1 draft 1 0 ","acme-x9z2 draft 2 0 ","alpha active 3 0 "]'
  # the source: an item added, one edited, one removed (each committed or not); a unit's catalog
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\n"
  dsm ls >/dev/null
  commit_docs new
  sed -i.bak 's/^needs: person/needs: [person, ops]/' records/acme-x9z2-two.md && rm -f records/*.bak
  dsm ls >/dev/null
  git rm -q records/acme-k3q7-build-the-one.research.md
  printf '| P3 | Login two | |\n' >> records/alpha.md
  dsm ls >/dev/null
  commit_docs more
  file docs/records/acme-x9z2.qa.yml "type: qa\nrecord_id: acme-x9z2\nrounds:\n  - round: 1\n    questions:\n      - id: Q1\n        prompt: Which key?\n        kind: text\n        state: open\n"
  dsm ls >/dev/null
  # the code repo: commits on main, one naming a catalog row, a branch; then main rewritten
  code_commit "via a row" "alpha#login-two"
  git -C "$HOME/code" checkout -qb acme-n3w1-try
  code_commit "trying" acme-n3w1
  git -C "$HOME/code" checkout -q main
  dsm ls >/dev/null
  git -C "$HOME/code" commit -q --amend --allow-empty -m "$(printf 'via a row, again\n\nDsm-Item: alpha#login-two')"
  code_commit "after the rewrite" acme-x9z2
  dsm ls >/dev/null
  # the split form: Dsm-Item: a paragraph above the other trailers (trailers.awk reads both)
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'split\n\nDsm-Item: acme-x9z2\n\nCo-Authored-By: A <a@example.com>')"
  dsm ls >/dev/null
  # the branch merged
  git -C "$HOME/code" merge -q --no-ff -m merge acme-n3w1-try
  git -C "$HOME/code" branch -qD acme-n3w1-try
  dsm ls >/dev/null
  # the event log (core's cursor, anfs-860hm): a line, then half of one (a writer mid-line), then
  # its end; a newer month's file, read from its start
  event 2026-12.jsonl '{"id":"e3","type":"io.anfs.run.working","time":"2026-12-03T00:00:00Z"}
{"id":"e4","type":"io.anfs.run.f'
  dsm ls >/dev/null
  [ "$(DB "SELECT count(*) FROM events")" = 3 ]
  event 2026-12.jsonl 'ailed","time":"2026-12-04T00:00:00Z"}
'
  event 2027-01.bus.jsonl '{"id":"e0","type":"io.anfs.bus.x","time":"2027-01-01T00:00:00Z"}
'
  lists "$WANT"
  [ "$(DB "SELECT severity FROM events WHERE id = 'e4'")" = error ]
  incremental=$(dump)
  run dsm index --rebuild
  [ "$status" -eq 0 ]
  rebuilt=$(dump)
  [ "$incremental" = "$rebuilt" ] || { diff <(printf '%s\n' "$incremental") <(printf '%s\n' "$rebuilt") >&2; false; }
  lists "$WANT"
  # and deleting it loses nothing: the next read builds it again
  rm -f "$(IDX)"
  lists "$WANT"
  [ "$(dump)" = "$rebuilt" ]
}

@test "index: record_changes: each field a commit changed; a rename none, a format's migration none; the old names read as now" {
  dsm index >/dev/null
  at() { local t="$1"; shift; GIT_COMMITTER_DATE="$t" GIT_AUTHOR_DATE="$t" "$@"; }
  rows() { DB "SELECT r.field || '|' || coalesce(r.old_value, '-') || '|' || coalesce(r.new_value, '-') || '|' || r.changed_at FROM record_changes r WHERE r.record_id = '$1' ORDER BY r.id"; }
  # the store's format declared (a commit of no record), then an item in format 2's names
  file docs/store.yml "id: acme2store\nprefix: acme\nformat: \"2.6\"\n"
  at 2026-12-02T09:00:00+08:00 commit_docs format
  item acme-p0p0-pear "id: acme-p0p0\ntitle: \"Pear: one\"\nkind: idea\nstate: draft\nunit: alpha\nafter:\n  - acme-k3q7\ncreated: 2026-12-02\n"
  at 2026-12-02T10:00:00+08:00 commit_docs pear
  sed -i.bak 's/^state: draft/state: ready/' records/acme-p0p0-pear.md && rm -f records/*.bak
  at 2026-12-03T11:00:00+08:00 commit_docs ready
  # the migration: the format moved, every key renamed, a value reshaped: no change recorded
  file docs/store.yml "id: acme2store\nprefix: acme\nformat: \"5\"\n"
  item acme-p0p0-pear "id: acme-p0p0\ntitle: \"Pear: one\"\nkind: idea\nstate: ready\nunit_id: alpha\nblocked_by_ids: [acme-k3q7]\ncreated_at: \"2026-12-02T14:00:00+08:00\"\n"
  at 2026-12-04T08:00:00+08:00 commit_docs migrate
  # a rename of its file: none either
  git mv records/acme-p0p0-pear.md records/acme-p0p0-pear-renamed.md
  at 2026-12-04T09:00:00+08:00 commit_docs rename
  awk '/^state: ready$/ { print "state: done"; print "closed_at: \"2026-12-05T09:30:00+08:00\""; next } { print }' records/acme-p0p0-pear-renamed.md > x && mv x records/acme-p0p0-pear-renamed.md
  at 2026-12-05T09:30:00+08:00 commit_docs done
  # an attachment of no record type beside them, NULs in it, then a record in the same commit
  local n
  for n in 1 2 3 4 5 6; do printf 'PNG%s\0\0\r\n\0bin\0\n---\nid: acme-zzzz\n---\n' "$n" > "records/acme-p0p0-$n.png"; done
  item acme-m1m1-melon "id: acme-m1m1\ntitle: Melon\nkind: idea\nstate: draft\n" "a NUL\0in its body\n"
  at 2026-12-05T10:00:00+08:00 commit_docs attachment
  git rm -q records/acme-x9z2-two.md
  at 2026-12-06T12:00:00+08:00 commit_docs gone
  want="type|-|item|2026-12-02T10:00:00+08:00
id|-|acme-p0p0|2026-12-02T10:00:00+08:00
title|-|Pear: one|2026-12-02T10:00:00+08:00
kind|-|idea|2026-12-02T10:00:00+08:00
state|-|draft|2026-12-02T10:00:00+08:00
unit_id|-|alpha|2026-12-02T10:00:00+08:00
blocked_by_ids|-|[acme-k3q7]|2026-12-02T10:00:00+08:00
created_at|-|2026-12-02|2026-12-02T10:00:00+08:00
state|draft|ready|2026-12-03T11:00:00+08:00
state|ready|done|2026-12-05T09:30:00+08:00
closed_at|-|2026-12-05T09:30:00+08:00|2026-12-05T09:30:00+08:00"
  dsm index >/dev/null
  [ "$(rows acme-p0p0)" = "$want" ] || { diff <(rows acme-p0p0) <(printf '%s\n' "$want") >&2; false; }
  # each row its commit's: the done one's is the commit that made it
  [ "$(DB "SELECT c.sha FROM record_changes r JOIN commits c ON c.id = r.commit_id WHERE r.record_id = 'acme-p0p0' AND r.field = 'closed_at'")" = "$(git rev-parse HEAD~2)" ]
  # a record gone: each of its fields gone; the setup's records appeared in its first commit
  [ "$(DB "SELECT count(*) FROM record_changes WHERE record_id = 'acme-x9z2' AND new_value IS NULL")" = 8 ]
  [ "$(DB "SELECT new_value FROM record_changes WHERE record_id = 'alpha' AND field = 'objective'")" = "The first unit" ]
  # the attachment is no record; the record beside it read whole
  [ "$(DB "SELECT count(*) FROM record_changes WHERE record_id = 'acme-zzzz' OR record_id LIKE 'acme-p0p0-%'")" = 0 ]
  [ "$(rows acme-m1m1 | cut -d'|' -f1,3 | tr '\n' ' ')" = "type|item id|acme-m1m1 title|Melon kind|idea state|draft " ]
  # read to HEAD; a rebuild makes the same rows
  [ "$(DB "SELECT value FROM internal_metadata WHERE key = 'changes_head'")" = "$(git rev-parse HEAD)" ]
  dsm index --rebuild >/dev/null
  [ "$(rows acme-p0p0)" = "$want" ]
  # an index read before the history was (no changes_head): filled at its next read
  DB "DELETE FROM record_changes; DELETE FROM internal_metadata WHERE key = 'changes_head'"
  run dsm index --check
  [ "$status" -eq 1 ]
  dsm ls >/dev/null
  [ "$(rows acme-p0p0)" = "$want" ]
}

@test "index: reads at once, each refreshing: one wins, the others are thrown away or redone; the index is whole" {
  dsm index >/dev/null
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\n"
  code_commit "more" acme-n3w1
  local pids=() p
  for p in 1 2 3 4; do dsm ls --json > "$BATS_TEST_TMPDIR/ls$p" & pids+=($!); done
  for p in "${pids[@]}"; do wait "$p"; done
  for p in 2 3 4; do cmp "$BATS_TEST_TMPDIR/ls1" "$BATS_TEST_TMPDIR/ls$p"; done
  [ "$(merged acme-n3w1)" = 1 ]
  run dsm index --check
  [ "$status" -eq 0 ]
  incremental=$(dump)
  dsm index --rebuild >/dev/null
  [ "$incremental" = "$(dump)" ]
}

@test "index: refreshers at once while the store changes under them (dsmd's, a write's, a read's): none fails; one at a time under the lock (flannel)" {
  dsm index >/dev/null
  local p k pids=() rc fails=0
  # the store changing (a migration's writes, one after another), with dsmd's refreshes and the
  # writes' own reads at once
  ( for k in $(seq 1 30); do
      item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\npriority: $k\n" "# One, $k\n"
      sleep 0.1
    done; : > "$BATS_TEST_TMPDIR/churned" ) &
  local churn=$!
  for p in 1 2 3 4; do
    ( n=0; while [ ! -e "$BATS_TEST_TMPDIR/churned" ] && (( n < 200 )); do
        n=$(( n + 1 ))
        dsm index >/dev/null 2>>"$BATS_TEST_TMPDIR/err$p" || { echo "refresh $n failed" >> "$BATS_TEST_TMPDIR/err$p"; exit 1; }
      done ) & pids+=($!)
  done
  wait "$churn"
  for p in "${pids[@]}"; do rc=0; wait "$p" || rc=$?; (( rc == 0 )) || fails=$(( fails + 1 )); done
  (( fails == 0 )) || { cat "$BATS_TEST_TMPDIR"/err* >&2; return 1; }
  [ ! -e "$(IDX).lock" ]
  [ "$(dsm ls --json | jq -r '.[] | select(.id == "acme-k3q7") | .fields.priority')" = 30 ]
  run dsm index --check
  [ "$status" -eq 0 ]
  incremental=$(dump)
  dsm index --rebuild >/dev/null
  [ "$incremental" = "$(dump)" ]
}

@test "index: rollback journal, never WAL (dsmd's read-only open); a WAL index is put back; a reader holding a read delays a refresh and a rebuild, never fails them (flannel)" {
  dsm index >/dev/null
  [ "$(DB "SELECT journal_mode FROM pragma_journal_mode;")" = delete ]
  # an index left in WAL (a dsm of 2026-12-31): its next refresh puts it back
  DB "PRAGMA journal_mode=WAL;" >/dev/null
  item acme-w4l1-wal "id: acme-w4l1\ntitle: Wal\nkind: idea\nstate: draft\n"
  run dsm index
  [ "$status" -eq 0 ]
  [ "$(DB "SELECT journal_mode FROM pragma_journal_mode;")" = delete ]
  # a reader (dsmd's copy, read-only as dsmd opens it): one read transaction held 2 s, under the
  # writer's 10 s busy wait
  local go="$BATS_TEST_TMPDIR/go" n0 k=0
  ( printf 'BEGIN;\nSELECT count(*) FROM records;\n.shell : > %s; sleep 2\nSELECT count(*) FROM records;\nCOMMIT;\n' "$go.ready" |
      sqlite3 -readonly -cmd '.timeout 10000' "$(IDX)" > "$BATS_TEST_TMPDIR/reader" 2>&1 ) &
  local reader=$!
  until [ -e "$go.ready" ] || (( k >= 300 )); do k=$(( k + 1 )); sleep 0.1; done
  [ -e "$go.ready" ]
  n0=$(sqlite3 -readonly -cmd '.timeout 10000' "$(IDX)" "SELECT count(*) FROM records;")
  item acme-n3w1-new "id: acme-n3w1\ntitle: New\nkind: idea\nstate: draft\n"
  run dsm index
  [ "$status" -eq 0 ]
  wait "$reader"
  [ "$(sort -u "$BATS_TEST_TMPDIR/reader")" = "$n0" ]
  [ "$(DB "SELECT count(*) FROM records;")" -eq $(( n0 + 1 )) ]
  run dsm index --rebuild
  [ "$status" -eq 0 ]
  [ "$(DB "SELECT journal_mode FROM pragma_journal_mode;")" = delete ]
  [ "$(sqlite3 -readonly "$(IDX)" "SELECT count(*) FROM records;")" -eq $(( n0 + 1 )) ]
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
