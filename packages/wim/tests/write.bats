#!/usr/bin/env bats
# wim update, log create (anfs-zr85): an item changed by a command, one commit each with
# its trailer, its unit's list rewritten, validate left clean. The fixture is project acme's, its
# source ~/docs, its code ~/code.
# Run: bats packages/wim/tests/write.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  # format 3.1, as every store is now (an active item is given a word: FORMAT.md 2.4)
  file docs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  file docs/records/beta.md "---\ntype: document\nkind: unit\nid: beta\nobjective: The second\nstate: idea\n---\n\n# Beta\n"
  item acme-k3q7-build-the-one "id: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\ncreated_at: 2026-12-01\ngenerated: {by: agent-a, at: \"2026-12-01T00:00:00+08:00\"}\n" "# One\n\n## Spec\n\nIt.\n\n## Log\n\n### 2026-12-01\n\nStarted.\n"
  item acme-x9z2-two "id: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit_id: alpha\ncreated_at: 2026-12-02\n" "# Two\n\nAn idea, in one paragraph.\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  wim render >/dev/null
  git add -A && git commit -qm init
}

# The last commit's message, its files
last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | sort | tr '\n' ' '; }

@test "state done: state, closed_at, a log line, the unit's list; one commit of those files with the trailer; validate clean" {
  file docs/notes/scratch.md "unrelated, uncommitted\n"
  run wim update acme-k3q7 state=done --note "shipped in 1.0"
  [ "$status" -eq 0 ]
  f=records/acme-k3q7-build-the-one.md
  grep -q '^state: done$' "$f"
  # closed_at: after created_at, the time now, the generated map untouched
  [ "$(sed -n '/^created_at:/{n;p;}' "$f")" = 'closed_at: "2026-12-15T00:00:00+00:00"' ]
  grep -q '^generated: {by: agent-a' "$f"
  [ "$(sed -n '/^## Log/,$p' "$f")" = "$(printf '## Log\n\n### 2026-12-15\n\n- state: ready → done (human:tester): shipped in 1.0\n\n### 2026-12-01\n\nStarted.')" ]
  grep -q 'acme-k3q7.*plan, done: Build the one' records/alpha.md
  [[ "$(last_msg)" == "acme-k3q7: done: shipped in 1.0"*"Dsm-Item: acme-k3q7"* ]]
  [ "$(last_files)" = "records/acme-k3q7-build-the-one.md records/alpha.md " ]
  [ -z "$(git status --porcelain -- items units)" ]
  [ "$(git status --porcelain -- notes)" = "?? notes/" ]
  run wim validate
  [ "$status" -eq 0 ]
  # the same day again: under today's entry
  _DSM_ALIAS_TRY=emblem run wim update acme-k3q7 state=ready
  [ "$(sed -n '/^## Log/,/^### 2026-12-01/p' "$f" | grep -c '^- state')" -eq 2 ]
  # made active again with no word: given one, logged first
  [ "$(sed -n '/^### 2026-12-15/{n;n;p;}' "$f")" = "- name: none → emblem" ]
  grep -q '^name: emblem$' "$f"
  [ "$(sed -n '/^### 2026-12-15/,/^### 2026-12-01/p' "$f" | grep '^- state' | head -1)" = "- state: done → ready (human:tester)" ]
  not grep -q '^closed_at:' "$f"
  run wim validate
  [ "$status" -eq 0 ]
}

@test "state: a log section added when there is none; the agent named; dropped closes; --no-commit commits nothing" {
  export ANFS_ACTOR=agent-a
  before=$(git rev-parse HEAD)
  run wim update acme-x9z2 state=dropped --no-commit
  [ "$status" -eq 0 ]
  [ "$(git rev-parse HEAD)" = "$before" ]
  f=records/acme-x9z2-two.md
  grep -q '^closed_at: "2026-12-15T00:00:00+00:00"$' "$f"
  [ "$(tail -5 "$f")" = "$(printf '## Log\n\n### 2026-12-15\n\n- state: draft → dropped (agent-a)')" ]
  grep -q 'acme-x9z2.*idea, dropped' records/alpha.md
  # the same state again changes nothing
  run wim update acme-x9z2 state=dropped
  [[ "$output" == *"dropped already"* ]]
}

@test "state done is refused while its commits are on a branch not merged, naming it" {
  git -C "$HOME/code" checkout -qb acme-k3q7-work
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'work\n\nDsm-Item: acme-k3q7')"
  git -C "$HOME/code" checkout -q main
  before=$(git rev-parse HEAD)
  run wim update acme-k3q7 state=done
  [ "$status" -eq 1 ]
  [[ "$output" == *"code:acme-k3q7-work"* ]]
  grep -q '^state: ready$' records/acme-k3q7-build-the-one.md
  [ "$(git rev-parse HEAD)" = "$before" ]
  git -C "$HOME/code" merge -q --ff-only acme-k3q7-work
  git -C "$HOME/code" branch -qd acme-k3q7-work
  run wim update acme-k3q7 state=done
  [ "$status" -eq 0 ]
}

@test "state done warns when no commit in the space's repos names the item yet; says nothing when one does (anfs-ov2uo)" {
  # a commit naming it only in its message, its trailer another item's: unbacked
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'acme-k3q7 and acme-x9z2\n\nDsm-Item: acme-x9z2')"
  run wim update acme-k3q7 state=done
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning:"*"acme-k3q7: no commit in the space's repos names it yet (Dsm-Item: acme-k3q7)"* ]]
  grep -q '^state: done$' records/acme-k3q7-build-the-one.md
  # a commit with both trailers backs both
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'both\n\nDsm-Item: acme-x9z2\nDsm-Item: acme-k3q7')"
  wim update acme-k3q7 state=ready >/dev/null 2>&1
  run wim update acme-k3q7 state=done
  [ "$status" -eq 0 ]
  [[ "$output" != *"no commit"* ]]
  # dropped is never warned of
  run wim update acme-x9z2 state=dropped
  [[ "$output" != *"no commit"* ]]
}

@test "state, ask and new document are refused while the store is mid-rebase or on no branch, the files left written (anfs-2qwi5)" {
  local head
  head=$(git rev-parse HEAD)
  mkdir "$(git rev-parse --git-path rebase-merge)"
  run wim update acme-x9z2 state=ready
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot take a commit now: a rebase is under way"* ]]
  grep -q '^state: ready$' records/acme-x9z2-two.md
  run dsm ask acme-k3q7 --question "Which one?" --type text
  [ "$status" -eq 1 ]
  [[ "$output" == *"a rebase is under way"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
  rmdir "$(git rev-parse --git-path rebase-merge)"
  git checkout -q --detach
  run dsm doc create --kind standard --commit "A rule"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no branch is checked out"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
}

@test "state: used wrongly is 64; no such item is 66; --json is the result object" {
  run wim update acme-k3q7 state=started
  [ "$status" -eq 64 ]
  run wim update acme-k3q7
  [ "$status" -eq 64 ]
  run wim update acme-zzzz state=done
  [ "$status" -eq 66 ]
  run wim update alpha state=done
  [ "$status" -eq 66 ]
  # a commit backs it: no warning on stderr beside the JSON
  git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'one\n\nDsm-Item: acme-k3q7')"
  run wim update acme-k3q7 state=done --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.result | "\(.id) \(.field) \(.from) \(.to) \(.units | length)"')" = "acme-k3q7 state ready done 1" ]
  [ "$(jf "$output" .result.commit)" = "$(git rev-parse --short HEAD)" ]
}

@test "kind=plan (cove: promote folded): the plan's sections it lacks below the body (Quire's sections), nothing removed, state unchanged; one commit" {
  run wim update acme-x9z2 kind=plan
  [ "$status" -eq 0 ]
  f=records/acme-x9z2-two.md
  grep -q '^kind: plan$' "$f"
  grep -q '^state: draft$' "$f"
  grep -q 'An idea, in one paragraph.' "$f"
  [ "$(grep '^## ' "$f" | tr '\n' '|')" = "## Spec|## Plan|## Tasks|## Log|" ]
  grep -q '^- kind: idea → plan (human:tester)$' "$f"
  grep -q 'acme-x9z2.*plan, draft: Two' records/alpha.md
  [[ "$(last_msg)" == *"Dsm-Item: acme-x9z2"* ]]
  run wim validate
  [ "$status" -eq 0 ]
  # a plan that has its sections: nothing; one with some: the rest, before its log
  before=$(git rev-parse HEAD)
  run wim update acme-x9z2 kind=plan
  [[ "$output" == *"kind plan already: nothing changed"* ]]
  [ "$(git rev-parse HEAD)" = "$before" ]
  run wim update acme-k3q7 kind=plan
  [ "$(grep '^## ' records/acme-k3q7-build-the-one.md | tr '\n' '|')" = "## Spec|## Plan|## Tasks|## Log|" ]
  grep -q '^- sections added: ' records/acme-k3q7-build-the-one.md
  grep -q '^It\.$' records/acme-k3q7-build-the-one.md
}

@test "set: priority, unit_id, blocked_by_ids, tags, name; each checked; - takes a field out; a unit change rewrites both lists" {
  run wim update acme-x9z2 priority=1
  [ "$status" -eq 0 ]
  # a key it lacks: the store engine's place, before generated: or the front matter's end (zinc)
  [ "$(sed -n '/^priority:/{n;p;}' records/acme-x9z2-two.md)" = "---" ]
  [[ "$(last_msg)" == "acme-x9z2: priority 1"*"Dsm-Item: acme-x9z2"* ]]
  run wim update acme-x9z2 priority=5
  [ "$status" -eq 64 ]
  run wim update acme-x9z2 assignee="human:rob jones"
  [ "$status" -eq 64 ]
  run wim update acme-x9z2 blocked_by_ids="acme-k3q7, acme-k3q7"
  grep -q '^blocked_by_ids: \[acme-k3q7\]$' records/acme-x9z2-two.md
  run wim update acme-x9z2 blocked_by_ids=acme-zzzz
  [ "$status" -eq 1 ]
  run wim update acme-x9z2 blocked_by_ids=acme-x9z2
  [ "$status" -eq 1 ]
  run wim update acme-x9z2 tags=ui,cli
  grep -q '^tags: \[ui, cli\]$' records/acme-x9z2-two.md
  run wim update acme-x9z2 tags="two words"
  [ "$status" -eq 64 ]
  run wim update acme-x9z2 unit_id=nope
  [ "$status" -eq 1 ]
  run wim update acme-x9z2 unit_id=beta
  [ "$status" -eq 0 ]
  not grep -q acme-x9z2 records/alpha.md
  grep -q acme-x9z2 records/beta.md
  [ "$(last_files)" = "records/acme-x9z2-two.md records/alpha.md records/beta.md " ]
  run wim update acme-x9z2 tags=-
  not grep -q '^tags:' records/acme-x9z2-two.md
  run wim update acme-x9z2 colour=red
  [ "$status" -eq 64 ]
  run wim ls --json
  [ "$(jf "$output" '.[] | select(.id == "acme-x9z2") | "\(.priority) \(.unit_id) \(.blocked_by_ids | join(",")) \(.tags | length)"')" = "1 beta acme-k3q7 0" ]
  run wim validate
  [ "$status" -eq 0 ]
}

@test "set: needs=person puts the person's step on, needs= takes it off; another value is refused" {
  run wim update acme-x9z2 needs=person
  [ "$status" -eq 0 ]
  grep -q '^needs: person$' records/acme-x9z2-two.md
  [[ "$(last_msg)" == "acme-x9z2: needs person"*"Dsm-Item: acme-x9z2"* ]]
  run wim ls --needs person --json
  [ "$(jf "$output" '[.[] | .id] | join(",")')" = "acme-x9z2" ]
  run wim update acme-x9z2 needs=agent
  [ "$status" -eq 64 ]
  [[ "$output" == *"needs: person, or empty"* ]]
  run wim update acme-x9z2 needs=
  [ "$status" -eq 0 ]
  not grep -q '^needs:' records/acme-x9z2-two.md
  [[ "$(last_msg)" == "acme-x9z2: needs unset"* ]]
  run wim update acme-x9z2 needs=
  [ "$status" -eq 0 ]
  [[ "$output" == *"already: nothing changed"* ]]
}

@test "--store: state, kind and set from anywhere (a stub wsm); --trailer and --message on the commit" {
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<STUB
#!/usr/bin/env bash
printf '%s\n' '[{"repository":"acme/docs","space":"acme","path":"docs","dir":"$HOME/docs"}]'
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/wsm"
  cd "$HOME"
  run wim update acme-x9z2 priority=0 --store acme/docs --trailer "Co-Authored-By: a <a@example.com>" -m "two: first"
  [ "$status" -eq 0 ]
  msg=$(git -C "$HOME/docs" log -1 --format=%B)
  [[ "$msg" == "two: first"*"Dsm-Item: acme-x9z2"*"Co-Authored-By: a <a@example.com>"* ]]
  run wim update acme-x9z2 kind=plan --space acme --json
  [ "$(jf "$output" .result.to)" = plan ]
  run wim update acme-x9z2 state=ready --store acme/docs
  [ "$status" -eq 0 ]
  grep -q '^state: ready$' "$HOME/docs/records/acme-x9z2-two.md"
  run wim update acme-x9z2 state=ready --project acme
  [ "$status" -eq 64 ]
}

@test "version: show's and list's are the item's blob; update --if refuses another (75), nothing written (anfs-sbfx0)" {
  f=records/acme-x9z2-two.md
  blob=$(git hash-object "$f")
  run wim show acme-x9z2 --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .version)" = "$blob" ]
  run wim ls --json
  [ "$(jf "$output" '.[] | select(.id == "acme-x9z2") | .version')" = "$blob" ]
  head=$(git rev-parse HEAD)
  run wim update acme-x9z2 priority=2 --if 0000000000000000000000000000000000000000
  [ "$status" -eq 75 ]
  [[ "$output" == *"acme-x9z2 changed since it was read"* ]]
  [ "$(git rev-parse HEAD)" = "$head" ]
  [ "$(git hash-object "$f")" = "$blob" ]
  run wim update acme-x9z2 priority=2 --if "$blob"
  [ "$status" -eq 0 ]
  grep -q '^priority: 2$' "$f"
  run wim show acme-x9z2 --json
  [ "$(jf "$output" .version)" = "$(git hash-object "$f")" ]
  [ "$(jf "$output" .version)" != "$blob" ]
}

@test "a refused value names its field: under --json stderr's last line is {error, field, code} (anfs-sbfx0)" {
  bats_require_minimum_version 1.5.0
  run --separate-stderr wim update acme-x9z2 state=started --json
  [ "$status" -eq 64 ]
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code) \(.error)"')" = "state invalid a state is one of: draft ready done dropped" ]
  run --separate-stderr wim update acme-x9z2 colour=red --json
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "colour unknown" ]
  run --separate-stderr wim update acme-x9z2 unit_id=nope --json
  [ "$status" -eq 1 ]
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "unit_id unknown" ]
  run --separate-stderr wim update acme-x9z2 name=alpha --json
  [ "$status" -eq 73 ]
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "name taken" ]
  run --separate-stderr wim create --json --kind nope "A title"
  [ "$status" -eq 64 ]
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "kind invalid" ]
  run --separate-stderr wim create --json "$(printf 'x%.0s' {1..101})"
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "title too_long" ]
  run --separate-stderr wim log create acme-x9z2 " " --json
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "text required" ]
  # on a terminal: the message and the usage line, as before
  run --separate-stderr wim update acme-x9z2 state=started
  [[ "$stderr" == *"wim: a state is one of: draft ready done dropped"* && "$stderr" == *"usage: wim"* ]]
}

@test "log create on an item larger than a pipe's buffer (anfs-livyz): the line written, one commit, --trailer on it" {
  f=records/acme-k3q7-build-the-one.md
  # 200 KiB of body: more than a pipe holds (64 KiB), so a reader that stops early would break it
  { cat "$f"; for i in $(seq 1 2000); do printf 'A line of the plan, number %d, long enough to fill the buffer up.\n' "$i"; done; } > "$f.big"
  mv "$f.big" "$f"
  git commit -qam big
  [ "$(wc -c < "$f")" -gt 131072 ]
  run --separate-stderr wim log create acme-k3q7 'a line on a large item' \
    --trailer "Co-Authored-By: a <a@example.com>" --trailer "Session: https://example.com/s"
  [ "$status" -eq 0 ]
  grep -qx -- '- a line on a large item' "$f"
  [ "$(last_files)" = "$f " ]
  msg=$(last_msg)
  [[ "$msg" == *"Dsm-Item: acme-k3q7"*"Co-Authored-By: a <a@example.com>"*"Session: https://example.com/s"* ]]
  [ -z "$(git status --porcelain -- items)" ]
  # update reads the same way
  run wim update acme-k3q7 priority=1
  [ "$status" -eq 0 ]
  grep -qx 'priority: 1' "$f"
}

# cnfs's report f7878792 (crag Q10: every schema field through the one verb)
@test "title=: the title and the body's heading that was it; the file renamed by the store's place in the same commit" {
  item acme-m4n5-old-name "id: acme-m4n5\ntitle: Old name\nkind: task\nstate: draft\nunit_id: alpha\nname: heron\n" "# Old name\n\nIts text.\n"
  git add -A && git commit -qm another
  run wim update acme-m4n5 title="A new name, at last"
  [ "$status" -eq 0 ]
  [ ! -e records/acme-m4n5-old-name.md ]
  f=records/acme-m4n5-a-new-name-at-last.md
  grep -q '^title: "A new name, at last"$' "$f"
  [ "$(sed -n '/^---$/,/^---$/!p' "$f" | sed -n 2p)" = "# A new name, at last" ]
  # one commit: the rename (git sees it), the unit's list; its trailer; nothing left over
  [ "$(git show --format= --name-status -M HEAD | sort | tr '\t\n' '  ')" = "M records/alpha.md R100 records/acme-m4n5-old-name.md records/acme-m4n5-a-new-name-at-last.md " ] ||
    [[ "$(git show --format= --name-status -M HEAD)" == *"records/acme-m4n5-old-name.md"*"records/acme-m4n5-a-new-name-at-last.md"* ]]
  [[ "$(last_msg)" == "acme-m4n5: title A new name, at last"*"Dsm-Item: acme-m4n5"* ]]
  [ -z "$(git status --porcelain)" ]
  grep -q 'A new name, at last' records/alpha.md
  # found by id and name as before; the heading a person changed is left
  run wim show heron --json
  [ "$(jf "$output" '"\(.id) \(.title)"')" = "acme-m4n5 A new name, at last" ]
  run wim update acme-k3q7 title="Build the first" --json
  [ "$status" -eq 0 ]
  [[ "$(jf "$output" .result.path)" == */docs/records/acme-k3q7-build-the-first.md ]]
  [ "$(sed -n '/^---$/,/^---$/!p' records/acme-k3q7-build-the-first.md | sed -n 2p)" = "# One" ]
  run wim validate
  [ "$status" -eq 0 ]
  # refused: empty, two lines, over 100
  run wim update acme-x9z2 title=
  [ "$status" -eq 64 ]
  run wim update acme-x9z2 title="$(printf 'x%.0s' {1..101})"
  [ "$status" -eq 64 ]
}

@test "kind=: by the new kind's rules (a field it cannot have, parent_id, what names it), a log line; promote by the same rule" {
  item acme-e001-launch "id: acme-e001\ntitle: Launch\nkind: epic\nstate: draft\nname: summit\n"
  item acme-p001-plan "id: acme-p001\ntitle: A plan\nkind: plan\nstate: draft\nname: heron\nepic_id: acme-e001\n"
  item acme-p002-sub "id: acme-p002\ntitle: A sub plan\nkind: plan\nstate: draft\nname: falcon\nparent_id: acme-p001\n"
  git add -A && git commit -qm epics
  # an epic has no epic_id: refused, naming it, nothing written
  run --separate-stderr wim update acme-p001 kind=epic
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-p001: kind epic has no epic_id (the kinds that have it: plan, bug, idea, task): take it out with it, epic_id=-"* ]]
  grep -q '^kind: plan$' records/acme-p001-plan.md
  # its sub plan names it in parent_id, a plan's
  run --separate-stderr wim update acme-p001 kind=epic epic_id=-
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-p001: kind epic: named in parent_id by acme-p002, of kind plan"* ]]
  # a sub plan's parent is a plan: a task's would be a task
  run --separate-stderr wim update acme-p002 kind=task
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-p002: parent_id acme-p001 is of kind plan, not task"* ]]
  # an epic that items name: no other kind
  run --separate-stderr wim update acme-e001 kind=plan
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-e001: kind plan: named in epic_id by acme-p001, which names an item of kind epic"* ]]
  # a kind none of the store's: 64
  run wim update acme-p002 kind=story
  [ "$status" -eq 64 ]
  # made an epic: nothing it needs lost; the log says it; one commit, the trailer
  run wim update acme-p002 kind=epic parent_id=- --note "an outcome"
  [ "$status" -eq 0 ]
  f=records/acme-p002-sub.md
  grep -q '^kind: epic$' "$f"
  grep -q -- '- kind: plan → epic (human:tester): an outcome' "$f"
  [[ "$(last_msg)" == "acme-p002: kind epic, parent_id unset: an outcome"*"Dsm-Item: acme-p002"* ]]
  run wim update acme-p001 epic_id=acme-p002
  [ "$status" -eq 0 ]
  # an epic written done may not be made one: its done is derived
  item acme-t009-done "id: acme-t009\ntitle: Done task\nkind: task\nstate: done\n"
  git add -A && git commit -qm done
  run --separate-stderr wim update acme-t009 kind=epic
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"its state done is derived for kind epic"* ]]
  # kind plan: the same rule
  run --separate-stderr wim update acme-p002 kind=plan
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-p002: kind plan: named in epic_id by acme-p001, which names an item of kind epic"* ]]
  grep -q '^kind: epic$' "$f"
  run wim update acme-e001 kind=plan
  [ "$status" -eq 0 ]
  grep -q '^kind: plan$' records/acme-e001-launch.md
  run wim validate
  [ "$status" -eq 0 ]
}

@test "migrate (cove): -n plans the units written type: unit; the run writes type: document, kind: unit, one commit; again, nothing to do; validate warns before" {
  file docs/records/gamma.md "---\ntype: unit\nid: gamma\nobjective: Old\nstate: idea\n---\n\n# Gamma\n"
  git add -A && git commit -qm gamma
  run wim validate
  [[ "$output" == *"type: unit is Quire 2's"* ]]
  [[ "$output" == *"wim migrate"* ]]
  run wim migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" == *records/gamma.md* ]]
  [[ "$output" != *records/alpha.md* ]]
  grep -q '^type: unit$' records/gamma.md
  run wim migrate --item acme-k3q7
  [ "$status" -eq 0 ]
  [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind, .id, .objective, .state]' records/gamma.md)" = '["document","unit","gamma","Old","idea"]' ]
  [ "$(last_files)" = "records/gamma.md " ]
  [[ "$(last_msg)" == *"Dsm-Item: acme-k3q7"* ]]
  [ -z "$(git status --porcelain)" ]
  run wim migrate
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to move"* ]]
  run wim validate
  [ "$status" -eq 0 ]
}

# three units written before Quire 3, committed, the index current
old_units() {
  local u
  for u in gamma delta epsilon; do file "docs/records/$u.md" "---\ntype: unit\nid: $u\nobjective: Old $u\nstate: idea\n---\n\n# $u\n"; done
  git add -A && git commit -qm "old units"
  dsm index >/dev/null
}
moved_all() {
  local u
  for u in gamma delta epsilon; do
    [ "$(yq --front-matter=extract -o json -I0 '[.type, .kind, .id]' "records/$u.md")" = "[\"document\",\"unit\",\"$u\"]" ] || return 1
  done
}

@test "migrate (flannel): an index that cannot be brought current between the writes never ends it: every unit moved, the index rebuilt once after, one commit" {
  old_units
  # the index can no longer be written in place (as a refresh another holds fails): each write's
  # refresh would fail
  db=$(dsm index --path)
  chmod 444 "$db"
  run wim migrate --item acme-k3q7
  chmod 644 "$db" 2>/dev/null || true
  [ "$status" -eq 0 ]
  moved_all
  [ "$(last_files)" = "records/delta.md records/epsilon.md records/gamma.md " ]
  [[ "$(last_msg)" == *"Dsm-Item: acme-k3q7"* ]]
  [ -z "$(git status --porcelain)" ]
  # brought current once, after (rebuilt: it could not be written in place)
  run dsm index --check
  [ "$status" -eq 0 ]
}

@test "migrate (flannel): an index another process holds past the wait: the units moved and committed, its failure said, not the move's" {
  old_units
  db=$(dsm index --path)
  # a refresher that never finishes (its lock, a live pid)
  sleep 60 & holder=$!
  mkdir "$db.lock" && printf '%s\n' "$holder" > "$db.lock/pid"
  ANFS_DSM_INDEX_WAIT=0 run wim migrate --item acme-k3q7
  kill "$holder" 2>/dev/null || true
  [ "$status" -eq 0 ]
  [[ "$output" == *"could not be brought current"*"the units are moved"* ]]
  moved_all
  [ "$(last_files)" = "records/delta.md records/epsilon.md records/gamma.md " ]
  [ -z "$(git status --porcelain)" ]
}

@test "migrate (flannel): a rerun commits the units an earlier run moved and left uncommitted" {
  old_units
  run wim migrate --no-commit
  [ "$status" -eq 0 ]
  moved_all
  [ "$(git status --porcelain | wc -l | tr -d ' ')" -eq 3 ]
  # a unit still to move beside them
  file docs/records/zeta.md "---\ntype: unit\nid: zeta\nobjective: Old zeta\nstate: idea\n---\n\n# zeta\n"
  git add records/zeta.md && git commit -qm zeta
  run wim migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"records/gamma.md"*"earlier run"* ]]
  run wim migrate --item acme-k3q7
  [ "$status" -eq 0 ]
  [[ "$output" == *"1 of 1 unit(s) moved"*"3 moved before committed"* ]]
  [ "$(last_files)" = "records/delta.md records/epsilon.md records/gamma.md records/zeta.md " ]
  [ -z "$(git status --porcelain)" ]
  run wim migrate
  [[ "$output" == *"nothing to move"* ]]
}
