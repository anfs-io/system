#!/usr/bin/env bats
# Epics and a store's model (yardstick, anfs-6blnc, step 1; crag, anfs-e1zqi, Q1, Q2, Q10, Q15):
# kind epic in Quire's item type; epic_id (an item of kind epic, on plan, bug, idea and task) and
# parent_id (an item of the same kind, never a cycle), checked by reflection over the schema's
# x-quire-association and x-quire-kinds on update, create and validate; wim list --epic_id, its
# column; wim show of an epic (its items) and of an item (its epic). A store's quire.yml
# validates: (presence, inclusion, format, length; if:/unless: a category), applied by create,
# update and validate; a field Quire's schema lacks refused, naming it.
# The fixture: project acme, its source ~/docs (format 3.1), Quire's own states; an epic (acme-e001,
# summit), a child epic (acme-e002, ridge), two tasks (acme-t001 open, acme-t002 done).
# Run: bats packages/wim/tests/epics.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

item() { file "docs/records/$1.md" "---\ntype: item\n$2---\n\n${3:-}"; }
fm() { yq --front-matter=extract "$1" "$2"; }

setup() {
  wim_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/store.yml 'prefix: acme\nformat: "3.1"\n'
  file docs/records/alpha.md "---\ntype: document\nkind: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  item acme-e001-launch "id: acme-e001\ntitle: Launch\nkind: epic\nstate: draft\nname: summit\ncreated_at: \"2026-12-01T09:00:00+00:00\"\n" "# Launch\n"
  item acme-e002-beta "id: acme-e002\ntitle: Beta\nkind: epic\nstate: draft\nname: ridge\nparent_id: acme-e001\ncreated_at: \"2026-12-01T10:00:00+00:00\"\n" "# Beta\n"
  item acme-t001-open-one "id: acme-t001\ntitle: Open one\nkind: task\nstate: ready\nunit_id: alpha\nname: heron\ncreated_at: \"2026-12-02T09:00:00+00:00\"\n" "# Open one\n"
  item acme-t002-done-one "id: acme-t002\ntitle: Done one\nkind: task\nstate: done\nunit_id: alpha\nname: falcon\ncreated_at: \"2026-12-02T10:00:00+00:00\"\nclosed_at: \"2026-12-03T09:00:00+00:00\"\n" "# Done one\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  wim render >/dev/null
  git add -A && git commit -qm init
}

@test "the item type: kind epic, epic_id and parent_id from Quire's schema" {
  run wim type show --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.kinds | join(" ")')" = "plan bug idea task epic" ]
  [ "$(jf "$output" '.fields | index("epic_id") != null and index("parent_id") != null')" = true ]
  [ "$(jf "$output" '.validates')" = "{}" ]
  run wim validate
  [ "$status" -eq 0 ]
}

@test "create --kind epic: no unit; --field epic_id by name, written as the epic's id" {
  run wim create --kind epic "Ship it"
  [ "$status" -eq 0 ]
  local f="${lines[0]/#\~/$HOME}"
  [ "$(fm .kind "$f")" = epic ]
  [ "$(fm '.unit_id // "none"' "$f")" = none ]
  run wim create --kind task --unit alpha --field epic_id=summit "A task of it"
  [ "$status" -eq 0 ]
  [ "$(fm .epic_id "${lines[0]/#\~/$HOME}")" = acme-e001 ]
  # one that is no epic, or none at all
  run --separate-stderr wim create --kind task --field epic_id=heron "Wrong"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"epic_id=heron: acme-t001 is of kind task, not epic"* ]]
  run --separate-stderr wim create --kind task --field epic_id=nowhere "Wrong"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"nowhere is no item of the store"* ]]
}

@test "update epic_id: by name or id, checked (an epic, not on an epic), taken out with -" {
  run wim update acme-t001 epic_id=summit
  [ "$status" -eq 0 ]
  [ "$(fm .epic_id records/acme-t001-open-one.md)" = acme-e001 ]
  [[ "$(git log -1 --format=%s)" == "acme-t001: epic_id acme-e001" ]]
  run --separate-stderr wim update acme-t001 epic_id=falcon
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"epic_id falcon: acme-t002 is of kind task, not epic"* ]]
  run --separate-stderr wim update acme-t001 epic_id=acme-t001
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"is the item itself"* ]]
  # an epic is in no epic: its group is parent_id (x-quire-kinds)
  run --separate-stderr wim update acme-e002 epic_id=summit
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"kind epic has no epic_id (the kinds that have it: plan, bug, idea, task)"* ]]
  run wim update acme-t001 epic_id=-
  [ "$status" -eq 0 ]
  [ "$(fm '.epic_id // "none"' records/acme-t001-open-one.md)" = none ]
}

@test "update parent_id: an item of its own kind; across kinds refused; a cycle refused" {
  run --separate-stderr wim update acme-t001 parent_id=summit
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-e001 is of kind epic, not task: parent_id names an item of its own kind"* ]]
  run wim update acme-t001 parent_id=falcon
  [ "$status" -eq 0 ]
  [ "$(fm .parent_id records/acme-t001-open-one.md)" = acme-t002 ]
  # summit is ridge's parent: summit under ridge comes back to it
  run --separate-stderr wim update acme-e001 parent_id=ridge
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"a cycle: acme-e001's parent_id acme-e002 leads back to acme-e001"* ]]
  [ "$(fm '.parent_id // "none"' records/acme-e001-launch.md)" = none ]
}

@test "list --epic_id: by the epic's id or name; the column on --columns, not by default" {
  wim update acme-t001 epic_id=acme-e001 >/dev/null
  run wim list --epic_id summit --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[].id] | join(" ")')" = acme-t001 ]
  run wim list --epic_id acme-e001 --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = acme-t001 ]
  run wim list --json
  [ "$(jf "$output" '.[] | select(.id == "acme-t001") | .epic_id')" = acme-e001 ]
  [ "$(jf "$output" '.[] | select(.id == "acme-e002") | .parent_id')" = acme-e001 ]
  [ "$(jf "$output" '.[] | select(.id == "acme-t002") | .epic_id')" = null ]
  run env _ANFS_TABLE=aligned "$WIM" list
  [[ "${lines[0]}" != *EPIC* ]]
  run env _ANFS_TABLE=aligned "$WIM" list --columns=id,epic_id
  [[ "${lines[0]}" == *EPIC_ID* ]]
  [[ "$output" == *acme-t001*acme-e001* ]]
}

@test "show: an epic's items and child epics; an item's epic, by name and title" {
  wim update acme-t001 epic_id=summit >/dev/null
  run wim show summit --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.items | join(" ")')" = acme-t001 ]
  [ "$(jf "$output" '.children | join(" ")')" = acme-e002 ]
  [ "$(jf "$output" '.epic_id')" = null ]
  run wim show summit
  [[ "$output" == *$'Items:\n  - acme-t001  (ready: Open one)'* ]]
  [[ "$output" == *$'Children:\n  - acme-e002  (draft: Beta)'* ]]
  run wim show acme-t001
  [[ "$output" == *"Epic: acme-e001 (summit: Launch)"* ]]
  run wim show ridge --json
  [ "$(jf "$output" .parent_id)" = acme-e001 ]
  [ "$(jf "$output" '.fields | has("parent_id")')" = false ]
}

@test "validate: an epic_id naming no epic, epic_id on an epic, a parent_id cycle: fails" {
  item acme-t003-bad "id: acme-t003\ntitle: Bad\nkind: task\nstate: draft\nname: kestrel\nepic_id: acme-t001\n"
  item acme-e003-bad "id: acme-e003\ntitle: Bad epic\nkind: epic\nstate: draft\nname: mesa\nepic_id: acme-e001\nparent_id: acme-e004\n"
  item acme-e004-bad "id: acme-e004\ntitle: Other epic\nkind: epic\nstate: draft\nname: butte\nparent_id: acme-e003\n"
  run wim validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"epic_id: acme-t001 is of kind task, not epic"* ]]
  [[ "$output" == *"epic_id: kind epic has no epic_id"* ]]
  [[ "$output" == *"parent_id: a cycle: acme-e003's parent_id acme-e004 leads back to acme-e003"* ]]
}

@test "quire.yml validates: an open item with no epic_id fails validate, naming it; closed and epics pass" {
  printf 'item:\n  validates:\n    epic_id: {presence: true, if: open}\n' > quire.yml
  run wim type show --json
  [ "$(jf "$output" '.validates | tojson')" = '{"epic_id":{"presence":true,"if":"open"}}' ]
  run wim validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme-t001: epic_id can't be blank (quire.yml: item.validates.epic_id, presence, if open): wim update acme-t001 epic_id=<value>"* ]]
  # done (closed) and the epics (no epic_id of their own) are not named
  [[ "$output" != *"acme-t002:"* && "$output" != *"acme-e001:"* && "$output" != *"acme-e002:"* ]]
  run wim validate --json
  [ "$(jf "$output" '[.[] | select(.rule == "validates")] | length')" = 1 ]
  [ "$(jf "$output" '.[] | select(.rule == "validates") | "\(.status) \(.file)"')" = "fail records/acme-t001-open-one.md" ]
  run wim update acme-t001 epic_id=summit
  [ "$status" -eq 0 ]
  run wim validate
  [ "$status" -eq 0 ]
}

@test "quire.yml validates: create and update refuse what breaks a rule (1), naming the field" {
  printf 'item:\n  validates:\n    epic_id: {presence: true, if: open}\n' > quire.yml
  local before; before=$(ls records)
  run --separate-stderr wim create --kind task "No epic"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"epic_id can't be blank (the store's quire.yml: item.validates.epic_id, presence, if open)"* ]]
  [ "$(ls records)" = "$before" ]
  run wim create --kind task --field epic_id=summit "With epic"
  [ "$status" -eq 0 ]
  # an epic has no epic_id: created without one
  run wim create --kind epic "Another epic"
  [ "$status" -eq 0 ]
  # an open item with none: a change to another field is refused; closing it, or giving it one, is not
  run --separate-stderr wim update acme-t001 priority=1 --json
  [ "$status" -eq 1 ]
  [ "$(jq -r .field <<< "$stderr")" = epic_id ]
  [ "$(fm '.priority // "none"' records/acme-t001-open-one.md)" = none ]
  run wim update acme-t001 priority=1 epic_id=summit
  [ "$status" -eq 0 ]
  run --separate-stderr wim update acme-t001 epic_id=-
  [ "$status" -eq 1 ]
}

@test "quire.yml validates: inclusion, format, length, unless" {
  printf 'item:\n  validates:\n    priority: {inclusion: [0, 1], unless: done}\n    title: {format: "^[A-Z]", length: {maximum: 12}}\n' > quire.yml
  item acme-t003-low "id: acme-t003\ntitle: lowercase and long\nkind: task\nstate: draft\nname: kestrel\npriority: 3\n"
  item acme-t004-closed "id: acme-t004\ntitle: Closed\nkind: task\nstate: done\nname: mesa\npriority: 4\n"
  run wim validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme-t003: priority is not included in the list (quire.yml: item.validates.priority, inclusion, unless done)"* ]]
  [[ "$output" == *"acme-t003: title is invalid (quire.yml: item.validates.title, format)"* ]]
  [[ "$output" == *"acme-t003: title is too long (maximum is 12 characters)"* ]]
  [[ "$output" != *"acme-t004:"* ]]
  run --separate-stderr wim update acme-t001 priority=2
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"priority is not included in the list"* ]]
  run wim update acme-t001 priority=1
  [ "$status" -eq 0 ]
}

@test "quire.yml validates: a field Quire's schema lacks, a rule or a category that is none: quire rows, not applied" {
  printf 'item:\n  validates:\n    owner: {presence: true}\n    epic_id: {presence: yes please, if: later, needed: true}\n    title: {length: {most: 3}}\n    tags: {}\n' > quire.yml
  run wim validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"quire.yml: item.validates.owner: no field of Quire's item schema nor of the store's item.fields"* ]]
  [[ "$output" == *"item.validates.epic_id: needed: not a rule"* ]]
  [[ "$output" == *"item.validates.epic_id: presence: true or false"* ]]
  [[ "$output" == *"item.validates.epic_id: if: a category, one of open, active, done, dropped"* ]]
  [[ "$output" == *"item.validates.title: length: {maximum: <n>, minimum: <n>}"* ]]
  [[ "$output" == *"item.validates.tags: no rule"* ]]
  # not applied: nothing is refused for them
  [[ "$output" != *"can't be blank"* ]]
  run wim type show --json
  [ "$(jf "$output" '.validates')" = "{}" ]
  run wim update acme-t001 priority=1
  [ "$status" -eq 0 ]
}

# crag Q2: a subtask inherits its parent's epic (x-quire-inherit: parent_id on epic_id), derived
@test "a subtask inherits its parent's epic: show (from its parent), list --epic_id, never written" {
  wim update acme-t001 epic_id=summit >/dev/null
  item acme-t003-sub "id: acme-t003\ntitle: Sub one\nkind: task\nstate: draft\nname: kestrel\nparent_id: acme-t001\n"
  item acme-t004-subsub "id: acme-t004\ntitle: Sub sub\nkind: task\nstate: draft\nname: mesa\nparent_id: acme-t003\n"
  git add -A && git commit -qm subtasks
  run wim show acme-t004
  [ "$status" -eq 0 ]
  [[ "$output" == *"Epic: acme-e001 (summit: Launch; from its parent)"* ]]
  run wim show kestrel --json
  [ "$(jf "$output" .epic_id)" = null ]
  [ "$(jf "$output" .effective_epic_id)" = acme-e001 ]
  [ "$(jf "$output" '.fields | has("epic_id")')" = false ]
  run wim show heron --json
  [ "$(jf "$output" '"\(.epic_id) \(.effective_epic_id)"')" = "acme-e001 acme-e001" ]
  run wim list --epic_id summit --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "acme-t001 acme-t003 acme-t004" ]
  run wim list --json
  [ "$(jf "$output" '.[] | select(.id == "acme-t004") | "\(.epic_id) \(.effective_epic_id)"')" = "null acme-e001" ]
  [ "$(jf "$output" '.[] | select(.id == "acme-t002") | .effective_epic_id')" = null ]
  # the parent's epic changed: the subtasks follow, nothing of theirs written
  wim update acme-t001 epic_id=ridge >/dev/null
  run wim list --epic_id ridge --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "acme-t001 acme-t003 acme-t004" ]
  [ "$(fm '.epic_id // "none"' records/acme-t004-subsub.md)" = none ]
}

@test "quire.yml validates presence: an inherited epic is present (validate, create, update); its own differing: a warning" {
  printf 'item:\n  validates:\n    epic_id: {presence: true, if: open}\n' > quire.yml
  wim update acme-t001 epic_id=summit >/dev/null
  item acme-t003-sub "id: acme-t003\ntitle: Sub one\nkind: task\nstate: draft\nname: kestrel\nparent_id: acme-t001\n"
  run wim validate
  [ "$status" -eq 0 ]
  [[ "$output" != *"acme-t003: epic_id"* ]]
  run wim update acme-t003 priority=1
  [ "$status" -eq 0 ]
  run wim create --kind task --field parent_id=kestrel "A subtask"
  [ "$status" -eq 0 ]
  # its parent has none: refused, as before
  run --separate-stderr wim create --kind task --field parent_id=falcon "Orphan"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"epic_id can't be blank"* ]]
  # a subtask naming another epic than its parent's: its own stands, a warning
  run wim update acme-t003 epic_id=ridge
  [ "$status" -eq 0 ]
  run wim validate --json
  [ "$(jf "$output" '.[] | select(.rule == "inherit") | "\(.status) \(.file)"')" = "warn records/acme-t003-sub.md" ]
  run wim validate
  [[ "$output" == *"epic_id: acme-e002, not its parent_id acme-t001's (acme-e001)"* ]]
}

# crag Q5, Q10: the rollup capability (Quire's item.yml capabilities.rollup, on kind epic)
@test "an epic's rollup: progress n/m over its items, its child epics' and subtasks; done derived, never set" {
  wim update acme-t001 epic_id=ridge >/dev/null
  wim update acme-t002 epic_id=summit >/dev/null
  item acme-t003-sub "id: acme-t003\ntitle: Sub one\nkind: task\nstate: draft\nname: kestrel\nparent_id: acme-t001\n"
  item acme-e003-empty "id: acme-e003\ntitle: Empty\nkind: epic\nstate: ready\nname: butte\n"
  git add -A && git commit -qm more
  run wim list --kind epic --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '[.[] | "\(.id)=\(.progress):\(.state):\(.rollup_done_count)/\(.rollup_count)"] | join(" ")')" = \
    "acme-e001=1/3:draft:1/3 acme-e002=0/2:draft:0/2 acme-e003=0/0:ready:0/0" ]
  [ "$(jf "$output" '.[0].effective_epic_id')" = null ]
  run env _ANFS_TABLE=aligned "$WIM" list --kind epic
  [[ "${lines[0]}" == *PROGRESS* ]]
  [[ "$output" == *"acme-e001"*"1/3"* ]]
  # a task's progress is still git's
  run wim list --kind task --json
  [ "$(jf "$output" '[.[].rollup_count] | unique | tojson')" = "[null]" ]
  run wim show summit
  [[ "$output" == *"Progress: 1/3 (done or dropped, of the 3 under it)"* ]]
  run wim show summit --json
  [ "$(jf "$output" '"\(.progress) \(.rollup_done_count) \(.rollup_count)"')" = "1/3 1 3" ]
  # done is derived: set by hand, refused (1), nothing written
  run --separate-stderr wim update summit state=done
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme-e001: done is derived for kind epic, never set"*"(1 of 3 now)"* ]]
  [ "$(fm .state records/acme-e001-launch.md)" = draft ]
  run --separate-stderr wim create --kind epic --state done "Done already"
  [ "$status" -eq 1 ]
  # dropped is intent: allowed
  run wim update butte state=dropped
  [ "$status" -eq 0 ]
  # ridge's items done: ridge is done (derived), summit 3/3 and done; nothing written
  wim update acme-t001 state=done >/dev/null 2>&1
  wim update acme-t003 state=done >/dev/null 2>&1
  run wim list --kind epic --json
  [ "$(jf "$output" '[.[] | "\(.id)=\(.progress):\(.state)"] | join(" ")')" = \
    "acme-e001=3/3:done acme-e002=2/2:done acme-e003=0/0:dropped" ]
  [ "$(fm .state records/acme-e002-beta.md)" = draft ]
  # wim's own load (--at: a commit's store) derives the same
  run wim list --at HEAD --kind epic --json
  [ "$(jf "$output" '[.[] | "\(.id)=\(.progress):\(.state)"] | join(" ")')" = \
    "acme-e001=3/3:done acme-e002=2/2:done acme-e003=0/0:dropped" ]
  run wim show ridge
  [[ "$output" == *"State: done (derived: all 2 under it done or dropped; written draft)"* ]]
  run wim list --state done --kind epic --json
  [ "$(jf "$output" '[.[].id] | join(" ")')" = "acme-e001 acme-e002" ]
  # an item made open again: open again
  wim update acme-t003 state=ready >/dev/null
  run wim show ridge --json
  [ "$(jf "$output" '"\(.state) \(.progress)"')" = "draft 1/2" ]
}

@test "the rollup: a derived done satisfies what it blocks; a store's states (quire.yml) and its done state; validate warns of a written done" {
  printf 'item:\n  states:\n    - {name: draft, category: open}\n    - {name: ready, category: open}\n    - {name: shipped, category: done}\n    - {name: dropped, category: dropped}\n' > quire.yml
  item acme-t002-done-one "id: acme-t002\ntitle: Done one\nkind: task\nstate: shipped\nunit_id: alpha\nname: falcon\nepic_id: acme-e002\n"
  item acme-e003-next "id: acme-e003\ntitle: Next\nkind: epic\nstate: draft\nname: butte\nblocked_by_ids: [acme-e002]\n"
  run wim list --kind epic --json
  [ "$(jf "$output" '[.[] | "\(.id)=\(.progress):\(.state):\(.blocked)"] | join(" ")')" = \
    "acme-e001=1/1:shipped:false acme-e002=1/1:shipped:false acme-e003=0/0:draft:false" ]
  run wim validate
  [[ "$output" != *rollup* ]]
  # written done by hand, its items open: a warning
  item acme-e004-hand "id: acme-e004\ntitle: By hand\nkind: epic\nstate: shipped\nname: mesa\n"
  wim update acme-t001 epic_id=mesa >/dev/null
  run wim validate --json
  [ "$(jf "$output" '.[] | select(.rule == "rollup") | "\(.status) \(.file)"')" = "warn records/acme-e004-hand.md" ]
}
