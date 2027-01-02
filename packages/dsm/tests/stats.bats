#!/usr/bin/env bats
# dsm item stats show (elk, anfs-m8uj0 Q8, Q15, Q16 c): what a store's items say now and over a window.
# A store of eight items made over five commits at fixed times (dsm's record_changes: when each
# appeared and closed), a code repo whose commits name them (lead time, work-in-progress age), a
# Q&A sidecar (answer time), today fixed (_DSM_NOW), the clock in UTC.
# Run: bats packages/dsm/tests/stats.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

# item <id> <state> [unit] [blocked_by_ids] [more front matter, \n-escaped]: records/<id>-x.md
item() {
  file "docs/records/$1-x.md" "---\ntype: item\nid: $1\ntitle: Item $1\nkind: task\nstate: $2\n${3:+unit_id: $3\n}${4:+blocked_by_ids: [$4]\n}${5:-}---\n\n# Item $1\n"
}
# at <ISO time> <cmd...>: a git command at that time (author and committer)
at() { local t="$1"; shift; GIT_COMMITTER_DATE="$t" GIT_AUTHOR_DATE="$t" "$@"; }
commit_docs() { git -C "$HOME/docs" add -A && at "$1" git -C "$HOME/docs" commit -qm "${2:-docs}"; }
code() { at "$1" git -C "$HOME/code" commit -q --allow-empty -m "$(printf 'work\n\nDsm-Item: %s' "$2")"; }
# state <id> <from> <to> [closed_at]
state() {
  local f="$HOME/docs/records/$1-x.md"
  awk -v a="state: $2" -v b="state: $3" -v c="${4:-}" '$0 == a { print b; if (c != "") print "closed_at: \"" c "\""; next } { print }' "$f" > "$f.n" && mv "$f.n" "$f"
}

setup() {
  dsm_setup
  export TZ=UTC
  _DSM_NOW=$(date -u -j -f %Y-%m-%dT%H:%M:%S 2026-12-30T12:00:00 +%s 2>/dev/null || date -u -d 2026-12-30T12:00:00 +%s)
  export _DSM_NOW
  git init -q -b main "$HOME/docs"
  repo code
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first\nstate: active\n---\n\n# Alpha\n"
  file docs/records/beta.md "---\ntype: document\nkind: unit\nid: beta\nobjective: The second\nstate: active\n---\n\n# Beta\n"
  file docs/records/gamma.md "---\ntype: document\nkind: unit\nid: gamma\nobjective: None yet\nstate: active\n---\n\n# Gamma\n"
  item acme-a1a1 ready alpha '' 'priority: 1\n'
  item acme-a2a2 draft alpha acme-a1a1 'needs: person\n'
  item acme-a3a3 ready beta
  item acme-b1b1 ready alpha
  file docs/store.yml "id: acmestats1\n"
  commit_docs 2026-12-01T10:00:00Z init
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  git -C "$HOME/docs" add -A && at 2026-12-01T11:00:00Z git -C "$HOME/docs" commit -qm store
  item acme-a4a4 draft beta
  item acme-a5a5 ready alpha acme-a3a3
  commit_docs 2026-12-20T10:00:00Z two
  code 2026-12-21T10:00:00Z acme-a3a3
  state acme-a3a3 ready done 2026-12-22T10:00:00Z
  commit_docs 2026-12-22T10:00:00Z done
  state acme-b1b1 ready dropped 2026-12-24T10:00:00Z
  commit_docs 2026-12-24T10:00:00Z dropped
  file docs/records/acme-a2a2.qa.yml "type: qa\nrecord_id: acme-a2a2\nrounds:\n  - round: 1\n    asked_by: test\n    asked_at: \"2026-12-25T10:00:00Z\"\n    questions:\n      - id: Q1\n        prompt: Which?\n        kind: text\n        state: answered\n        answered_by: human:me\n        answered_at: \"2026-12-26T16:00:00Z\"\n        value: this\n      - id: Q2\n        prompt: And?\n        kind: text\n        state: open\n"
  item acme-a6a6 ready alpha acme-a1a1
  item acme-a7a7 ready alpha acme-a1a1
  commit_docs 2026-12-28T10:00:00Z more
  # a1's work on a branch, not merged: active
  git -C "$HOME/code" checkout -qb acme-a1a1-work
  code 2026-12-27T12:00:00Z acme-a1a1
  git -C "$HOME/code" checkout -q main
  cd "$HOME/docs"
}

@test "stats: now's counts are dsm item list's own" {
  run dsm item stats show --json
  [ "$status" -eq 0 ]
  local list
  list=$(dsm item list --json)
  [ "$(jf "$output" '.now.open')" = "$(jf "$list" 'map(select(.state == "draft" or .state == "ready")) | length')" ]
  [ "$(jf "$output" '.now.states | to_entries | map("\(.key)=\(.value)") | join(" ")')" = "ready=4 draft=2" ]
  [ "$(jf "$output" '.now.blocked')" = "$(jf "$list" 'map(select(.blocked and .state != "done" and .state != "dropped")) | length')" ]
  [ "$(jf "$output" '.now.ready_now')" = "$(jf "$(dsm item list --unblocked --json)" 'length')" ]
  [ "$(jf "$output" '.now.waiting')" = "$(jf "$list" 'map(select(.needs == "person" and .state != "done")) | length')" ]
  [ "$(jf "$output" '.now.active')" = "$(jf "$list" 'map(select(.progress == "active")) | length')" ]
  [ "$(jf "$output" '"\(.now.questions) \(.store) \(.unit_id)"')" = "1 acme null" ]
  # the declared detail's keys, in its order
  [ "$(jf "$output" 'keys_unsorted | join(" ")')" = "store unit_id window now weeks created done dropped lead_time wip_age answer_time unblockers" ]
}

@test "stats: the window's lists and weeks; --since 7d, a date, an instant, all; --until; an empty window 64" {
  run dsm item stats show --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.window.since) \(.window.until) \(.window.days)"')" = "2026-12-17 2026-12-30 14" ]
  [ "$(jf "$output" '[.created[].id] | join(" ")')" = "acme-a4a4 acme-a5a5 acme-a6a6 acme-a7a7" ]
  [ "$(jf "$output" '[.done[].id, .dropped[].id] | join(" ")')" = "acme-a3a3 acme-b1b1" ]
  [ "$(jf "$output" '.created[0] | "\(.kind) \(.state) \(.unit_id) \(.title)"')" = "task draft beta Item acme-a4a4" ]
  # the weeks: W51 from the 17th, W52, W53; open at each one's end
  [ "$(jf "$output" '[.weeks[] | "\(.week):\(.start):\(.created):\(.done):\(.dropped):\(.open)"] | join(" ")')" = \
    "2026-W51:2026-12-14:2:0:0:6 2026-W52:2026-12-21:0:1:1:4 2026-W53:2026-12-28:2:0:0:6" ]
  run dsm item stats show --since 7d --json
  [ "$(jf "$output" '"\(.window.since) \([.created[].id] | join(","))"')" = "2026-12-24 acme-a6a6,acme-a7a7" ]
  run dsm item stats show --since 2026-12-21 --until 2026-12-22 --json
  [ "$(jf "$output" '"\(.window.days) \([.done[].id] | join(",")) \(.created | length)"')" = "2 acme-a3a3 0" ]
  # an instant, as given (rsm's): the dropped one is at 10:00
  run dsm item stats show --since 2026-12-24T10:00:00Z --until 2026-12-24T10:00:00Z --json
  [ "$(jf "$output" '"\(.window.since) \([.dropped[].id] | join(","))"')" = "2026-12-24T10:00:00Z acme-b1b1" ]
  run dsm item stats show --since 2026-12-24T10:00:01Z --until 2026-12-25 --json
  [ "$(jf "$output" '.dropped | length')" = 0 ]
  run dsm item stats show --since all --json
  [ "$(jf "$output" '"\(.window.since) \(.created | length)"')" = "2026-12-01 8" ]
  run dsm item stats show --since 2026-12-25 --until 2026-12-20
  [ "$status" -eq 64 ]
  [[ "$output" == *"the window is empty"* ]]
  run dsm item stats show --since yesterday
  [ "$status" -eq 64 ]
}

@test "stats: lead time and work-in-progress age from the commits, a done item with none apart; answer time" {
  run dsm item stats show --json
  [ "$(jf "$output" '.lead_time | "\(.count) \(.without_commits) \(.median_days) \(.p85_days)"')" = "1 0 1 1" ]
  [ "$(jf "$output" '[.lead_time.buckets[] | "\(.bucket)=\(.count)"] | join(" ")')" = "<1d=0 1-3d=1 4-7d=0 8-14d=0 15-30d=0 30d+=0" ]
  [ "$(jf "$output" '.wip_age | "\(.count) \(.median_days)"')" = "1 3" ]
  [ "$(jf "$output" '.answer_time | "\(.count) \(.median_hours) \(.p85_hours)"')" = "1 30 30" ]
  # a done item with no commit: counted apart
  state acme-a4a4 draft done 2026-12-29T10:00:00Z
  commit_docs 2026-12-29T10:00:00Z "done, no work"
  run dsm item stats show --json
  [ "$(jf "$output" '.lead_time | "\(.count) \(.without_commits)"')" = "1 1" ]
}

@test "stats: the unblockers and their ready next, cut at 10; --unit; the text; the schema" {
  run dsm item stats show --json
  [ "$(jf "$output" '[.unblockers[] | "\(.id):\(.unblocks_count):\(.ready_next_ids | join("+"))"] | join(" ")')" = \
    "acme-a1a1:3:acme-a2a2+acme-a6a6+acme-a7a7" ]
  # eleven more that unblock one each: the first 10 by unblocks, then ready next, then the store's order
  local i
  for i in 1 2 3 4 5 6 7 8 9 10 11; do item "acme-e${i}e$i" ready gamma; item "acme-d${i}d$i" draft gamma "acme-e${i}e$i"; done
  commit_docs 2026-12-29T11:00:00Z many
  run dsm item stats show --json
  [ "$(jf "$output" '.unblockers | length')" = 10 ]
  [ "$(jf "$output" '[.unblockers[0:2][] | "\(.id):\(.unblocks_count)"] | join(" ")')" = "acme-a1a1:3 acme-e10e10:1" ]
  # --unit: its items only; one no item or unit file has, refused
  run dsm item stats show --unit beta --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.unit_id) \(.now.open) \([.done[].id] | join(","))"')" = "beta 1 acme-a3a3" ]
  run dsm item stats show --unit nope
  [ "$status" -eq 66 ]
  # the text: the now line and the window
  run dsm item stats show
  [ "$status" -eq 0 ]
  [[ "$output" == *"open 28 (ready 15, draft 13); waiting 1; questions 1; blocked 14; ready now 13; active 1"* ]]
  [[ "$output" == *"2026-12-17 to 2026-12-30 (14 days)"* ]]
  [[ "$output" == *"acme-a1a1  unblocks 3, 3 ready next  Item acme-a1a1"* ]]
  # the toolkit API: dsm.item.stats.show, a read, its result declared
  run dsm __schema
  [ "$(jf "$output" '.methods[] | select(.name == "dsm.item.stats.show") | "\(."x-anfs-grant") \(.result.schema.properties.lead_time.properties.buckets.type)"')" = "read array" ]
}
