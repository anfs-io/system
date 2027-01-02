#!/usr/bin/env bats
# agm's routines (lib/anfs/tools/agm/routine.sh; beret, 1z8u88k7lm, Decided 27, 28): the catalog's
# routines/<name>/routine.yml (the routines kind), a space's agm.routines, and agm routine list,
# show, validate, run, due and migrate; agm __routine_skills. A temp HOME: a source of the test's
# (acme) with its routines and skills, the kernel's own routines (anfs), wsm a stub of the spaces'
# ls --json, dsm and anfs report check stubs, the skill command a stub; the bus a fake nats CLI
# (anfsd-state.bash's kv_fake): never this machine's bus, dispatch or agents.
#   bats packages/agm/tests/routines.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_AGM_SKILL_COMMAND $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

load ../../core/tests/not
load anfsd-state

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFS_HOST _ANFS_NATS_KV
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib/anfs/tools" "$HOME/.local/lib/anfs.d" "$HOME/.config/anfs" "$T/bin"
  export ANFS_LIB="$REPO/distro/lib/anfs"
  ln -s "$REPO/distro/bin/anfs" "$T/anfs-real"
  ln -s "$REPO/packages/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$REPO/packages/agm/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  # the sources: anfs (this checkout) and acme (the test's)
  ACME="$T/acme"
  mkdir -p "$HOME/.local/share/anfs/sources/anfs" "$HOME/.local/share/anfs/sources/acme" "$ACME/routines" "$ACME/skills/notes"
  printf 'organizations:\n  anfs: {origin: anfs-io, resolve: auto, sources: {kernel: {origin: "%s"}}}\n' "$REPO" > "$HOME/default-machine.yml"
  export _ANFS_MACHINE_DEFAULT="$HOME/default-machine.yml"
  ln -sfn "$REPO" "$HOME/.local/share/anfs/sources/anfs/kernel"
  printf 'organizations:\n  acme: {resolve: auto, sources: {acme: {origin: "%s"}}}\n' "$ACME" > "$HOME/.config/anfs/machine.yml"
  ln -sfn "$ACME" "$HOME/.local/share/anfs/sources/acme/acme"
  printf -- '---\nname: notes\ndescription: Notes of a test\n---\n# notes\n' > "$ACME/skills/notes/SKILL.md"
  # stubs: wsm (the spaces), dsm fact list, anfs report check and event ls (the rest: anfs itself)
  SP="$T/spaces"; mkdir -p "$SP/web" "$SP/ops"
  cat > "$T/bin/wsm" <<SH
#!/usr/bin/env bash
case "\$*" in "ls --json --space all") cat "$T/spaces.json" ;; *) echo "wsm stub: \$*" >&2; exit 64 ;; esac
SH
  cat > "$T/bin/dsm" <<SH
#!/usr/bin/env bash
printf 'dsm %s\n' "\$*" >> "$T/calls"
case "\$1 \$2" in "fact list") echo '{"facts":[{"id":"f1"}]}' ;; *) exit 64 ;; esac
SH
  cat > "$T/bin/anfs" <<SH
#!/usr/bin/env bash
case "\$1 \$2" in
  "report check") printf 'anfs %s\n' "\$*" >> "$T/calls"; echo ok ;;
  "event ls"|"event list") printf 'anfs %s\n' "\$*" >> "$T/calls"; cat "$T/events.jsonl" 2>/dev/null; : > "$T/events.jsonl" ;;
  *) exec "$T/anfs-real" "\$@" ;;
esac
SH
  # the agent step: its prompt kept, a record's JSON its last line
  cat > "$T/skill.sh" <<SH
#!/bin/sh
cat > "$T/prompt"; pwd -P > "$T/skill-pwd"
echo "wrote it"
mkdir -p docs/records; printf -- '---\\nid: r0001\\n---\\n# Week\\n' > docs/records/r0001-week.md
echo '{"result":{"path":"docs/records/r0001-week.md","kind":"report"}}'
SH
  chmod +x "$T/bin/wsm" "$T/bin/dsm" "$T/bin/anfs" "$T/skill.sh"
  mkdir -p "$T/sys"; ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"; ln -s "$(command -v jq)" "$T/sys/jq"
  export PATH="$T/bin:$HOME/.local/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  [ "$(command -v wsm)" = "$T/bin/wsm" ]
  [ "$(command -v anfs)" = "$T/bin/anfs" ]
  R="$HOME/.local/state/anfs/tools/agm/routines"
  spaces '[{"routine":"acme/week"}]'
  routine week <<'YML'
name: week
version: 1.0.0
description: A week of a test
tags: [reports]
on:
  schedule: every 1h
inputs:
  who: {description: Who it is for, default: owner}
steps:
  - id: facts
    run: [dsm, fact, list, --for, "${inputs.who}", --space, "${space}"]
  - id: write
    skill: acme/notes
    with: {facts: "${steps.facts.output}"}
  - id: check
    run: [anfs, report, check, "${steps.write.path}", --facts, "${steps.facts.output}", --id, "${steps.write.id}"]
YML
}

# spaces <acme/web's agm.routines JSON> [<acme/ops's>]: the installed spaces wsm ls gives
spaces() {
  jq -n --argjson w "$1" --argjson o "${2:-[]}" --arg sp "$SP" '[
    {space:"acme/web", id:"w1", status:"ok", dir:($sp + "/web"), sections:{agm:{routines:$w}}},
    {space:"acme/ops", id:"o1", status:"ok", dir:($sp + "/ops"), sections:{agm:{routines:$o}}}]' > "$T/spaces.json"
}

# routine <name>: acme's routines/<name>/routine.yml, from stdin
routine() { mkdir -p "$ACME/routines/$1"; cat > "$ACME/routines/$1/routine.yml"; }

# dispatch as the fake bus says: running or paused
dispatch() {
  mkdir -p "$KV/agm"
  printf '{"paused":%s,"since":"2027-01-01T00:00:00Z","by":"test"}\n' "$([ "$1" = paused ] && echo true || echo false)" > "$KV/agm/dispatch.pause"
}

# the newest run's run.json
last_run() { ls -t "$R"/runs/*/run.json | head -1 | xargs cat; }

@test "routines: the kind is agm's, a resource of the sources (routines/<name>/routine.yml), and the catalog lists its routines" {
  run yq -r '.meta.kinds[] | select(.name == "routines") | [.noun, .manifest, (.class // "resource")] | join(" ")' "$REPO/packages/agm/package.yml"
  [ "$output" = "routine routine.yml resource" ]
  run yq -r '[.meta.schedule[] | .name + ":" + (.run | join(" "))] | join(",")' "$REPO/packages/agm/package.yml"
  [ "$output" = "routes:agm route apply,routines:agm routine dispatch -a" ]
  # the register, as ppm builds it from agm's package.yml (anfs catalog list routine reads it)
  run bash -c 'source "$1/log.sh"; source "$1/kinds.sh"; anfs_kinds_declare agm "$2"
    echo "${ANFS_KIND_TOOL[routines]} ${ANFS_KIND_CLASS[routines]} ${ANFS_KIND_NOUN[routines]} ${ANFS_KIND_MANIFEST[routines]}"' _ "$ANFS_LIB" "$REPO/packages/agm/package.yml"
  echo "$output"
  [ "$output" = "agm resource routine routine.yml" ]
  # the catalog's routines, the kernel's and acme's
  run agm routine list -a --json
  echo "$output" | jq -e 'map(.routine) | (index("acme/week") != null) and (index("anfs/weekly-summary") != null) and (index("anfs/release-notes") != null)'
}

@test "routines: validate passes acme's and the kernel's routines and names what is wrong: a second id, a later step's variable, no kind, a command not on PATH, a skill no source has" {
  run agm routine validate acme/week anfs/weekly-summary anfs/digest anfs/rollup anfs/release-notes --json
  echo "$output"
  [ "$status" -eq 0 ]
  routine bad <<'YML'
name: bad
description: Wrong
steps:
  - id: a
    run: [no-such-tool-here, "${steps.b.output}"]
  - id: a
    skill: acme/missing
  - id: c
  - id: d
    run: [dsm, "${inputs.nope}"]
YML
  run agm routine validate acme/bad
  echo "$output"
  [ "$status" -eq 1 ]
  [[ "$output" == *"a: a second step of that id"* ]]
  [[ "$output" == *'${steps.b.output}: no earlier step b'* ]]
  [[ "$output" == *"c: one of run:, skill: or approval:"* ]]
  [[ "$output" == *"run: no-such-tool-here is not on PATH"* ]]
  [[ "$output" == *"skill: acme/missing is no source's skill"* ]]
  [[ "$output" == *'${inputs.nope}: no input nope'* ]]
  # the schema's: a key it does not know, a name not its directory's
  routine other <<'YML'
name: another
description: Misnamed
colour: blue
steps:
  - {id: a, run: [dsm]}
YML
  run agm routine validate "$ACME/routines/other"
  echo "$output"
  [ "$status" -eq 1 ]
  [[ "$output" == *"colour"* ]]
}

@test "routines: list shows each space's entries (ROUTINE SPACE ON LAST NEXT), the space's schedule over the routine's; -a the catalog's too; --space and --tag filter" {
  spaces '[{"routine":"acme/week","schedule":"daily 07:00"}]' '[{"routine":"anfs/digest"}]'
  run agm routine list
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$(grep 'acme/week' <<< "$output")" == *"acme/web"*"daily 07:00"* ]]
  [[ "$(grep 'anfs/digest' <<< "$output")" == *"acme/ops"*"manual"* ]]
  [[ "$output" != *"anfs/rollup"* ]]
  run agm routine list -a --json
  echo "$output" | jq -e 'map(select(.space == "-") | .routine) | index("anfs/rollup") != null'
  run agm routine list --space acme/ops --json
  [ "$(echo "$output" | jq -r 'map(.routine) | join(",")')" = "anfs/digest" ]
  run agm routine list -a --tag reports --json
  echo "$output" | jq -e 'length > 0 and all(.tags | index("reports") != null)'
}

@test "routines: show merges the space's changes (schedule, audience, inputs) over the definition and lists its runs" {
  spaces '[{"routine":"acme/week","schedule":"weekly fri 17:00","audience":"team","inputs":{"who":"ops"}}]'
  cd "$SP/web"
  run agm routine show week
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Routine: acme/week"* ]]
  [[ "$output" == *"Space: acme/web"* ]]
  [[ "$output" == *"On: weekly fri 17:00"* ]]
  [[ "$output" == *"Audience: team"* ]]
  [[ "$output" == *"who: ops"* ]]
  [[ "$output" == *"write: skill acme/notes"* ]]
  [[ "$output" == *"Runs: none"* ]]
  run agm routine show week --json
  [ "$(echo "$output" | jq -r '.on.schedule + " " + .audience + " " + .inputs.who.default')" = "weekly fri 17:00 team ops" ]
}

@test "routines: the space of the current directory when wsm gives its directory through a link (a TMPDIR under /var)" {
  ln -s "$SP" "$T/via"
  SP="$T/via" spaces '[{"routine":"acme/week"}]'
  cd "$T/spaces/web"
  run agm routine show week
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Space: acme/web"* ]]
}

@test "routines: run runs the steps in order in the space, gives the variables and the skill step's record, and records the run" {
  kv_fake; dispatch running
  export ANFS_AGM_SKILL_COMMAND="$T/skill.sh"
  run agm routine run week --space acme/web --input who=me
  echo "$output"
  [ "$status" -eq 0 ]
  run last_run
  echo "$output"
  echo "$output" | jq -e '.status == "completed" and .space == "acme/web" and .address == "acme/week" and .inputs.who == "me"
    and (.steps | map(.id + ":" + .status) | join(",")) == "facts:completed,write:completed,check:completed"
    and .record.id == "r0001" and .record.path == "docs/records/r0001-week.md"'
  d=$(echo "$output" | jq -r '.id'); d="$R/runs/$d"
  # in order, each given its variables
  run cat "$T/calls"
  [ "${lines[0]}" = "dsm fact list --for me --space acme/web" ]
  [ "${lines[1]}" = "anfs report check docs/records/r0001-week.md --facts $d/steps/facts.out --id r0001" ]
  grep -q 'facts: '"$d"'/steps/facts.out' "$T/prompt"
  grep -q 'acme/notes' "$T/prompt"
  [ "$(cat "$T/skill-pwd")" = "$(cd "$SP/web" && pwd -P)" ]
  [ "$(cat "$d/steps/facts.out")" = '{"facts":[{"id":"f1"}]}' ]
  # show lists it
  run agm routine show week --space acme/web
  [[ "$output" == *"completed"*"record r0001"* ]]
  # -n: the plan, nothing run
  : > "$T/calls"
  run agm routine run week --space acme/web -n
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"dsm fact list --for owner --space acme/web"* ]]
  [ ! -s "$T/calls" ]
}

@test "routines: a failed run: step stops the run (failed, exit 1); an input a routine lacks and a required one missing are refused" {
  kv_fake; dispatch running
  export ANFS_AGM_SKILL_COMMAND="$T/skill.sh"
  printf '#!/bin/sh\necho "no store" >&2; exit 3\n' > "$T/bin/dsm"; chmod +x "$T/bin/dsm"
  run agm routine run week --space acme/web
  echo "$output"
  [ "$status" -eq 1 ]
  run last_run
  echo "$output" | jq -e '.status == "failed" and (.steps | length) == 1 and .steps[0].exit == 3 and (.reason | test("exit 3: no store"))'
  [ ! -f "$T/prompt" ]
  run agm routine run week --space acme/web --input nope=1
  [ "$status" -eq 64 ]
  [[ "$output" == *"has no input nope"* ]]
  run agm routine run anfs/release-notes --space acme/web
  [ "$status" -eq 64 ]
  [[ "$output" == *"needs --input for: release"* ]]
}

@test "routines: a skill step with no ANFS_AGM_SKILL_COMMAND fails (69) naming the setting" {
  kv_fake; dispatch running
  run agm routine run week --space acme/web
  [ "$status" -eq 1 ]
  run last_run
  echo "$output" | jq -e '.status == "failed" and .steps[1].exit == 69 and (.reason | test("ANFS_AGM_SKILL_COMMAND"))'
}

@test "routines: while dispatch is paused (or there is no bus) a skill step is held, nothing started; --resume goes on once it runs" {
  kv_fake; dispatch paused
  export ANFS_AGM_SKILL_COMMAND="$T/skill.sh"
  run agm routine run week --space acme/web
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"held"* ]]
  run last_run
  echo "$output" | jq -e '.status == "held" and (.reason | test("paused")) and (.steps | map(.status) | join(",")) == "completed,held"'
  id=$(echo "$output" | jq -r .id)
  [ ! -f "$T/prompt" ]
  # no bus at all: held too
  rm -rf "$HOME/.local/lib/anfs.d/nats"
  dispatch running
  run agm routine run week --space acme/web --resume "${id: -8}"
  echo "$output"
  run last_run
  echo "$output" | jq -e '.status == "held" and (.reason | test("no bus"))'
  [ ! -f "$T/prompt" ]
  # the bus back, dispatch running: it goes on from the held step
  ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  run agm routine run week --space acme/web --resume "${id: -8}"
  echo "$output"
  [ "$status" -eq 0 ]
  run last_run
  echo "$output" | jq -e '.status == "completed" and (.steps | map(.id) | join(",")) == "facts,write,check" and .record.id == "r0001"'
  [ "$(grep -c '^dsm fact list' "$T/calls")" -eq 1 ]
  # a completed run does not go on
  run agm routine run week --space acme/web --resume "${id: -8}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"only a run held or waiting"* ]]
}

@test "routines: an approval step leaves the run waiting; --resume is the go and the run goes on after it" {
  routine gated <<'YML'
name: gated
description: Asks first
steps:
  - {id: one, run: [dsm, fact, list, --one]}
  - {id: go, approval: "Publish ${space}'s notes?"}
  - {id: two, run: [dsm, fact, list, --two, "${steps.one.output}"]}
YML
  spaces '[{"routine":"acme/gated"}]'
  run agm routine run gated --space acme/web
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"waits on the person's go: Publish acme/web's notes?"* ]]
  run last_run
  echo "$output" | jq -e '.status == "waiting" and .steps[-1].id == "go" and .steps[-1].status == "waiting"'
  id=$(echo "$output" | jq -r .id)
  [ "$(grep -c -- '--two' "$T/calls" || true)" -eq 0 ]
  run agm routine run gated --space acme/web --resume "$id"
  echo "$output"
  [ "$status" -eq 0 ]
  run last_run
  echo "$output" | jq -e '.status == "completed" and (.steps | map(.id + ":" + .status) | join(",")) == "one:completed,go:completed,two:completed" and .steps[1].approved.by != null'
  grep -q -- "--two $R/runs/$id/steps/one.out" "$T/calls"
}

@test "routines: dispatch runs a schedule due since the last run, and an event since the last look that on.event matches; nothing twice" {
  kv_fake; dispatch running
  export ANFS_AGM_SKILL_COMMAND="$T/skill.sh"
  routine onevent <<'YML'
name: onevent
description: On a report
on:
  event: {type: report.*, data: {kind: weekly}}
steps:
  - {id: one, run: [dsm, fact, list, --event]}
YML
  spaces '[{"routine":"acme/week"},{"routine":"acme/onevent"}]'
  export _AGM_NOW=1800000000
  run agm routine dispatch -a
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/web week"*"due"*"schedule"* ]]
  [[ "$output" != *"onevent"* ]]
  [ "$(cat "$R/last/acme/web/week" | cut -d' ' -f1)" = 1800000000 ]
  # not due again within the hour; the event of another space or kind does not match, this one does
  export _AGM_NOW=1800000600
  printf '%s\n' '{"id":"e1","type":"io.anfs.report.written","spacepath":"acme/ops","data":{"kind":"weekly"}}' \
    '{"id":"e2","type":"io.anfs.report.written","spacepath":"acme/web","data":{"kind":"daily"}}' > "$T/events.jsonl"
  run agm routine dispatch -a
  echo "$output"
  [[ "$output" == *"nothing is due"* ]]
  printf '%s\n' '{"id":"e3","type":"io.anfs.report.written","spacepath":"acme/web","data":{"kind":"weekly"}}' > "$T/events.jsonl"
  run agm routine dispatch -a
  echo "$output"
  [[ "$output" == *"acme/web onevent"*"event:e3"* ]]
  grep -q -- '--event' "$T/calls"
  grep -q -- '--cursor' "$T/calls"
  # the run's trigger recorded
  run last_run
  echo "$output" | jq -e '.routine == "onevent" and .trigger == "event:e3"'
}

@test "routines: dispatch claims the routine for its home host in agm's bucket: one host takes it, a second defers, the claim taken over once its lease ends" {
  kv_fake; dispatch running
  spaces '[{"routine":"acme/gated"}]'
  routine gated <<'YML'
name: gated
description: Timed
on: {schedule: every 1h}
steps:
  - {id: one, run: [dsm, fact, list, --one]}
YML
  export _AGM_NOW=1800000000
  run agm routine dispatch -a
  echo "$output"
  [[ "$output" == *"acme/web gated"*"due"* ]]
  jq -e '.host == "testhost" and .until_epoch == 1800000900' "$KV/agm/routine.acme.web.gated"
  # another host, the same hour's run not yet recorded there: it defers to testhost's claim
  rm -rf "$R/last"
  ANFS_HOST=otherhost run agm routine dispatch -a
  echo "$output"
  [[ "$output" == *"deferred"*"testhost's"* ]]
  [ "$(grep -c -- '--one' "$T/calls")" -eq 1 ]
  # its lease past: otherhost takes it over
  export _AGM_NOW=1800001000
  ANFS_HOST=otherhost run agm routine dispatch -a
  echo "$output"
  [[ "$output" == *"acme/web gated"*"due"* ]]
  jq -e '.host == "otherhost"' "$KV/agm/routine.acme.web.gated"
  [ "$(grep -c -- '--one' "$T/calls")" -eq 2 ]
  # -n: what is due, nothing claimed or run
  rm -rf "$R/last"
  run agm routine dispatch -a -n
  [[ "$output" == *"due"* ]]
  [ "$(grep -c -- '--one' "$T/calls")" -eq 2 ]
}

@test "routines: migrate -n prints each space's rsm: reports and cxm: context as agm.routines entries and writes nothing" {
  jq -n --arg sp "$SP" '[
    {space:"acme/web", id:"w1", status:"ok", dir:($sp + "/web"), sections:{
      agm:{routines:[{routine:"acme/week"}]},
      rsm:{reports:[{name:"weekly", report:"weekly-summary", schedule:"weekly mon 06:00", audience:"owner"},
        {name:"notes", report:"mine/release-notes", repos:["app"], waits:"all"}]},
      cxm:{context:{schedule:"every 6h"}}}},
    {space:"acme/ops", id:"o1", status:"ok", dir:($sp + "/ops"), sections:{agm:{}}}]' > "$T/spaces.json"
  cp "$T/spaces.json" "$T/before.json"
  run agm routine migrate -n
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/web: its rsm: block and cxm: block become agm.routines"* ]]
  [[ "$output" == *"routine: anfs/weekly-summary"* ]]
  [[ "$output" == *"schedule: weekly mon 06:00"* ]]
  [[ "$output" == *"routine: anfs/context"* ]]
  [[ "$output" == *"schedule: every 6h"* ]]
  [[ "$output" == *"routine: acme/week"* ]]
  # a definition with its source kept as it is; what the routine does not take said, not carried
  [[ "$output" == *"routine: mine/release-notes"* ]]
  [[ "$output" != *"anfs/mine/"* ]]
  [[ "$output" == *"(not carried, of the entry notes: repos, waits: the routine's steps set them"* ]] || { echo "$output"; false; }
  [[ "$output" == *"then: wsm section set acme/web agm --value"*"; wsm section set acme/web rsm --value null; wsm section set acme/web cxm --value null"* ]]
  [[ "$output" != *"acme/ops"* ]]
  cmp "$T/spaces.json" "$T/before.json"
  run agm routine migrate
  [ "$status" -eq 64 ]
}

@test "routines: __routine_skills gives the skills the space's routines run, from the blocks wsm hands it or from wsm ls" {
  spaces '[{"routine":"acme/week"},{"routine":"anfs/digest"}]'
  run agm __routine_skills acme/web </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$output" = "acme/notes
anfs/digest" ]
  run agm __routine_skills acme/web <<< '[{"space":"acme/web","sections":{"agm":{"routines":[{"routine":"anfs/rollup"}]}}}]'
  [ "$output" = "anfs/rollup" ]
  run agm __routine_skills acme/ops </dev/null
  [ -z "$output" ]
}
