#!/usr/bin/env bats
# dsm ask, answer, wait and questions (anfs-nvjor; FORMAT.md 2.10): questions beside an item in
# records/<id>.qa.yml, one commit per ask and answer, the events that wake a wait, validate's check. The
# fixture is project acme's, its source ~/docs (a space: ~/space.yml), its code ~/code.
# Run: bats packages/dsm/tests/qa.bats </dev/null

load helper

setup() {
  dsm_setup
  export TZ=UTC _DSM_NOW=1797292800   # 2026-12-15 00:00 UTC
  repo code
  git init -q -b main "$HOME/docs"
  file docs/records/alpha.md "---\ntype: unit\nid: alpha\nobjective: The first unit\nstate: active\n---\n\n# Alpha\n"
  file docs/records/acme-k3q7-build-the-one.md "---\ntype: item\nid: acme-k3q7\ntitle: Build the one\nkind: plan\nstate: ready\nunit_id: alpha\ncreated_at: 2026-12-01\n---\n\n# One\n"
  file docs/records/acme-x9z2-two.md "---\ntype: item\nid: acme-x9z2\ntitle: Two\nkind: idea\nstate: draft\nunit_id: alpha\ncreated_at: 2026-12-02\n---\n\n# Two\n"
  project acme "source: {type: docs, path: ~/docs}\nrepos: [~/code]\nprefix: acme\n"
  cd "$HOME/docs"
  git add -A && git commit -qm init
}

QA=records/acme-k3q7.qa.yml
last_msg() { git log -1 --format=%B; }
last_files() { git show --name-only --format= HEAD | tr '\n' ' '; }
yqv() { yq -r "$1" "$QA"; }

ask_three() {
  printf '%s\n' "- {prompt: Ship it?, kind: bool}" "- {prompt: Which store?, kind: select, options: [sqlite, files]}" \
    "- {prompt: Which hosts?, kind: multi, options: [mac, linux, arm]}" > "$BATS_TEST_TMPDIR/q.yml"
  dsm ask acme-k3q7 --from "$BATS_TEST_TMPDIR/q.yml" >/dev/null
}

@test "ask: a round in records/<id>.qa.yml, the ids numbered on, one commit of the file with the trailer; validate clean" {
  export ANFS_ACTOR=agent-a:s-1
  run dsm ask acme-k3q7 --question "Ship it?" --type bool
  [ "$status" -eq 0 ]
  [[ "$output" == *"asked Q1 (round 1)"* ]]
  [ "$(yqv .type)" = qa ]
  [ "$(yqv .record_id)" = acme-k3q7 ]
  [ "$(yqv '.rounds[0].asked_by')" = agent-a ]
  [ "$(yqv '.rounds[0].session_id')" = s-1 ]
  [ "$(yqv '.rounds[0].questions[0].state')" = open ]
  [ "$(yqv '.rounds[0].questions[0] | has("value")')" = false ]
  [[ "$(last_msg)" == "acme-k3q7: asked Q1 (round 1)"*"Dsm-Item: acme-k3q7"* ]]
  [ "$(last_files)" = "$QA " ]
  # the item itself is not changed
  [ -z "$(git status --porcelain)" ]
  ask_three
  [ "$(yqv '[.rounds[1].questions[].id] | join(",")')" = "Q2,Q3,Q4" ]
  [ "$(yqv '.rounds[1].round')" = 2 ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "ask --json: id, round, questions, commit; a bad question is refused (64), nothing written" {
  run dsm --json ask acme-k3q7 --question "Which?" --type select --options "a, b"
  [ "$status" -eq 0 ]
  [ "$(jq -r '.result.questions | join(",")' <<< "$output")" = Q1 ]
  [ "$(jq -r '.result.round' <<< "$output")" = 1 ]
  [ "$(yqv '.rounds[0].questions[0].options | join(",")')" = "a,b" ]
  run dsm ask acme-k3q7 --question "Which?" --type select --options a
  [ "$status" -eq 64 ]
  [[ "$output" == *"needs options"* ]]
  run dsm ask acme-k3q7 --question "Ok?" --type bool --options a,b
  [ "$status" -eq 64 ]
  run dsm ask acme-k3q7 --question "Ok?" --type maybe
  [ "$status" -eq 64 ]
  run dsm ask acme-nope --question "Ok?"
  [ "$status" -eq 66 ]
  [ "$(yqv '.rounds | length')" = 1 ]
}

@test "answer: each type checked and written as its value, who and when; one commit each; a note; discuss; withdraw" {
  ask_three
  run dsm answer acme-k3q7 Q1 yes --note "behind a flag"
  [ "$status" -eq 0 ]
  [ "$(yqv '.rounds[0].questions[0].value')" = true ]
  [ "$(yqv '.rounds[0].questions[0].state')" = answered ]
  [ "$(yqv '.rounds[0].questions[0].note')" = "behind a flag" ]
  [ "$(yqv '.rounds[0].questions[0].answered_by')" = human:tester ]
  [[ "$(yqv '.rounds[0].questions[0].answered_at')" == 2026-12-15T00:00:00* ]]
  [[ "$(last_msg)" == "acme-k3q7: Q1 answered: true"*"Dsm-Item: acme-k3q7"* ]]
  run dsm answer acme-k3q7 Q2 postgres
  [ "$status" -eq 64 ]
  [[ "$output" == *"one of: sqlite, files"* ]]
  run dsm answer acme-k3q7 q2 files
  [ "$status" -eq 0 ]
  [ "$(yqv '.rounds[0].questions[1].value')" = files ]
  run dsm answer acme-k3q7 Q3 "arm, mac"
  [ "$status" -eq 0 ]
  # in the options' order
  [ "$(yqv '.rounds[0].questions[2].value | join(",")')" = "mac,arm" ]
  run dsm answer acme-k3q7 Q3 bsd
  [ "$status" -eq 64 ]
  run dsm answer acme-k3q7 Q1 maybe
  [ "$status" -eq 64 ]
  run dsm answer acme-k3q7 Q9 yes
  [ "$status" -eq 66 ]
  # a note alone changes only the note; - takes it out
  run dsm answer acme-k3q7 Q2 --note "for now"
  [ "$(yqv '.rounds[0].questions[1].note')" = "for now" ]
  [ "$(yqv '.rounds[0].questions[1].state')" = answered ]
  dsm answer acme-k3q7 Q2 --note -
  [ "$(yqv '.rounds[0].questions[1] | has("note")')" = false ]
  run dsm answer acme-k3q7 Q3 --discuss --note "talk first"
  [ "$(yqv '.rounds[0].questions[2].state')" = discuss ]
  [ "$(yqv '.rounds[0].questions[2].value | join(",")')" = "mac,arm" ]
  run dsm answer acme-k3q7 Q3 --withdraw
  [ "$(yqv '.rounds[0].questions[2].state')" = withdrawn ]
  [ "$(git log --format=%s -- "$QA" | wc -l | tr -d ' ')" = 8 ]
  [ "$(last_files)" = "$QA " ]
  run dsm validate
  [ "$status" -eq 0 ]
}

@test "answer: text keeps its lines; the same answer again changes nothing; --no-commit writes only" {
  dsm ask acme-k3q7 --question "Why?" >/dev/null
  run dsm answer acme-k3q7 Q1 "$(printf 'one: two\nthree')"
  [ "$status" -eq 0 ]
  [ "$(yqv '.rounds[0].questions[0].value')" = "$(printf 'one: two\nthree')" ]
  n=$(git rev-list --count HEAD)
  run dsm answer acme-k3q7 Q1 "$(printf 'one: two\nthree')" --by human:tester
  [[ "$output" == *"nothing changed"* ]]
  [ "$(git rev-list --count HEAD)" = "$n" ]
  run dsm answer acme-k3q7 Q1 --no-commit -- "-starts with a dash"
  [ "$status" -eq 0 ]
  [ "$(git rev-list --count HEAD)" = "$n" ]
  [ "$(yqv '.rounds[0].questions[0].value')" = "-starts with a dash" ]
}

@test "questions: every item's, the oldest first, --state filters; --json's values typed" {
  ask_three
  dsm ask acme-x9z2 --question "And two?" >/dev/null
  dsm answer acme-k3q7 Q1 no >/dev/null
  dsm answer acme-k3q7 Q3 mac >/dev/null
  run dsm --json question list
  [ "$status" -eq 0 ]
  [ "$(jq -r 'map(.record_id + ":" + .id) | join(",")' <<< "$output")" = "acme-k3q7:Q1,acme-k3q7:Q2,acme-k3q7:Q3,acme-x9z2:Q1" ]
  [ "$(jq -c '.[0].value' <<< "$output")" = false ]
  [ "$(jq -c '.[2].value' <<< "$output")" = '["mac"]' ]
  [ "$(jq -r '.[0].title + "|" + .[0].file + "|" + (.[0].round | tostring) + "|" + .[0].unit_id' <<< "$output")" = "Build the one|$QA|1|alpha" ]
  run dsm --json question list --state open
  [ "$(jq -r 'map(.record_id + ":" + .id) | join(",")' <<< "$output")" = "acme-k3q7:Q2,acme-x9z2:Q1" ]
  run dsm --json question list acme-x9z2
  [ "$(jq length <<< "$output")" = 1 ]
  run dsm question list acme-k3q7
  [ "$status" -eq 0 ]
  [[ "$output" == *"Q3"*"answered"*"multi"*"mac"*"Which hosts?"* ]]
  run dsm question list --state nope
  [ "$status" -eq 64 ]
}

@test "questions: from the index (anfs-2nyqr): no sidecar read once it is current, an answer seen at once, a name found" {
  local real
  ask_three
  # a yq on PATH before the real one, its calls said
  real=$(command -v yq)
  printf '#!/usr/bin/env bash\necho "yq $*" >> "%s"\nexec "%s" "$@"\n' "$HOME/yq.log" "$real" > "$BATS_TEST_TMPDIR/bin/yq"
  chmod +x "$BATS_TEST_TMPDIR/bin/yq"
  hash -r
  [ "$(command -v yq)" = "$BATS_TEST_TMPDIR/bin/yq" ]
  dsm --json question list >/dev/null
  : > "$HOME/yq.log"
  run dsm --json question list
  [ "$status" -eq 0 ]
  [ "$(grep -c 'qa\.yml' "$HOME/yq.log")" -eq 0 ]
  [ "$(jq -c '.[1].options' <<< "$output")" = '["sqlite","files"]' ]
  [ "$(jq -c '[.[] | .value]' <<< "$output")" = '[null,null,null]' ]
  # an answer: the index brought current, its sidecar alone read again
  dsm answer acme-k3q7 Q2 sqlite >/dev/null
  : > "$HOME/yq.log"
  run dsm --json question list acme-k3q7
  [ "$(jq -c '[.[] | .value]' <<< "$output")" = '[null,"sqlite",null]' ]
  [ "$(grep -c 'qa\.yml' "$HOME/yq.log")" -eq 1 ]
  # its name: the item it is
  sed -i.bak 's/^id: acme-k3q7$/id: acme-k3q7\nname: falcon/' records/acme-k3q7-build-the-one.md && rm -f records/*.bak
  git commit -qam name
  run dsm --json question list falcon
  [ "$status" -eq 0 ]
  [ "$(jq length <<< "$output")" = 3 ]
}

@test "question show: one question of an item, through detail.sh; q2 as Q2; none is 66 (not found)" {
  ask_three
  dsm answer acme-k3q7 Q3 mac >/dev/null
  run dsm question show acme-k3q7 q3
  [ "$status" -eq 0 ]
  [[ "$output" == "Name: Q3"* ]]
  [[ "$output" == *"Item: acme-k3q7"* && "$output" == *"State: answered"* && "$output" == *"Value: mac"* ]]
  [[ "$output" == *$'Options:\n  - mac'* ]]
  run dsm question show acme-k3q7 Q3 --json
  [ "$(jq -r '.id + ":" + .state + ":" + .value + ":" + (.round | tostring) + ":" + (.options | join(","))' <<< "$output")" = "Q3:answered:mac:1:mac,linux,arm" ]
  run dsm question show acme-k3q7 Q9
  [ "$status" -eq 66 ]
  run dsm question show acme-x9z2 Q1
  [ "$status" -eq 66 ]
  # a question is a noun of its own, its record the first argument (anfs-gptfs Q28): dsm.question.*
  [ "$(dsm __schema | jq -r '[.methods[].name | select(test("question\\.(list|show)$"))] | join(" ")')" = "dsm.question.list dsm.question.show" ]
}

@test "validate: a sidecar's problems are errors: its type, item, an answer that is none of its options, an id twice" {
  ask_three
  yq -i '.type = "x" | .rounds[0].questions[1].state = "answered" | .rounds[0].questions[1].value = "postgres"
    | .rounds[0].questions[2].id = "Q1" | .rounds[0].questions[0].options = ["a", "b"]' "$QA"
  printf 'type: qa\n' > records/acme-zzzz.qa.yml
  run dsm validate
  [ "$status" -eq 1 ]
  [[ "$output" == *"type: x: a Q&A sidecar has type: qa"* ]]
  [[ "$output" == *"Q2: the answer is none of its options"* ]]
  [[ "$output" == *"Q2: answered, with no answered_by"* ]]
  [[ "$output" == *"Q1: two questions have this id"* ]]
  [[ "$output" == *"options are for select and multi only"* ]]
  [[ "$output" == *"acme-zzzz.qa.yml"* ]]
}

# A space around the source, its events on: what an ask and an answer log
events_on() {
  file space.yml "id: sp1testabc\n"
  export ANFS_EVENT_LOG=on
  EVDIR="$HOME/.local/state/anfs/events/sp1testabc"
}

@test "events: question.asked and question.answered into the source's space, the item the subject" {
  events_on
  ask_three
  dsm answer acme-k3q7 Q2 sqlite >/dev/null
  log=$(cat "$EVDIR"/*.jsonl)
  [ "$(jq -sr 'map(.type) | join(",")' <<< "$log")" = "io.anfs.question.asked,io.anfs.question.answered" ]
  [ "$(jq -sr '.[1] | .subject + " " + .data.question + " " + .data.state + " " + .data.round' <<< "$log")" = "acme-k3q7 Q2 answered 1" ]
  [ "$(jq -sr '.[0].data.questions' <<< "$log")" = "Q1,Q2,Q3" ]
}

@test "wait: 0 at once when nothing is open; an error when nothing was asked; 1 at the timeout" {
  run timeout 20 "$DSM" wait acme-k3q7
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing asked"* ]]
  dsm ask acme-k3q7 --question "Ok?" --type bool >/dev/null
  run timeout 20 "$DSM" wait acme-k3q7 --timeout 1
  [ "$status" -eq 1 ]
  [[ "$output" == *"timed out"* ]]
  dsm answer acme-k3q7 Q1 yes >/dev/null
  run timeout 20 "$DSM" --json wait acme-k3q7 --timeout 1
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0].state' <<< "$output")" = answered ]
}

@test "wait: woken by an answer (its event, or the file changing): all waits for every open one, any for one" {
  events_on
  ask_three
  timeout 30 "$DSM" wait acme-k3q7 --answered any --timeout 20 > "$BATS_TEST_TMPDIR/any.out" 2>&1 &
  any=$!
  timeout 30 "$DSM" wait acme-k3q7 --timeout 20 > "$BATS_TEST_TMPDIR/all.out" 2>&1 &
  all=$!
  sleep 2
  dsm answer acme-k3q7 Q1 yes >/dev/null
  wait "$any"
  kill -0 "$all"
  dsm answer acme-k3q7 Q2 files >/dev/null
  sleep 2
  kill -0 "$all"
  # without its event: the file changed
  ANFS_EVENT_LOG=off dsm answer acme-k3q7 Q3 --withdraw >/dev/null
  wait "$all"
  grep -q "Q3.*withdrawn" "$BATS_TEST_TMPDIR/all.out"
}

@test "completion (anfs-glxb9 Q8): a record by id, name or unit; a question's ids; the records with questions; from the index" {
  printf -- "---\ntype: item\nid: acme-z7z7\ntitle: Three\nkind: idea\nstate: ready\nunit_id: alpha\nname: heron\ncreated_at: \"2026-12-02T09:00:00+00:00\"\n---\n\n# Three\n" > records/acme-z7z7-three.md
  git add -A && git commit -qm three
  ask_three
  run dsm __complete show ""
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | sort | paste -sd, -)" = "acme-k3q7,acme-x9z2,acme-z7z7,alpha,heron" ]
  run dsm __complete ask ""
  [ "$(printf '%s\n' "$output" | sort | paste -sd, -)" = "acme-k3q7,acme-x9z2,acme-z7z7,heron" ]
  run dsm __complete answer acme-k3q7 ""
  [ "$(printf '%s\n' "$output" | paste -sd, -)" = "Q1,Q2,Q3" ]
  run dsm __complete question validate ""
  [ "$output" = acme-k3q7 ]
  run dsm __complete document validate ""
  [ "$status" -eq 0 ]
}
