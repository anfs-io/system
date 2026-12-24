#!/usr/bin/env bats
# anfs inbox (anfs/anfsd's anfs-inbox, agents/04): ls and show from fixture records as anfsd
# leaves them (approvals/<id>/approval.json and its files; runs/<id>/run.json for unhandled work),
# with anfsd down; the answers through a stub anfsd that records its argv (the inbox path, whose
# checks are anfsd's own Go tests); redispatch through a stub agm; the toolkit API's
# grants. A temp HOME; PATH is the stubs, yq, bash, git and the system's.
# Run: bats packages/anfsd/tests </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFSD_BIN ANFS_ACTOR ANFS_AS ANFS_RUN ANFS_RPC AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv USER=t STUB="$T/stub"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.config/anfsd" "$STUB" "$T/sys"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  mkdir -p "$HOME/.local/lib/anfs.d" && ln -s "$REPO/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/anfsd/home/.local/bin/anfs-inbox" "$HOME/.local/bin/anfs-inbox"
  ln -s "$REPO/packages/anfsd/home/.config/anfsd/anfsd.env" "$HOME/.config/anfsd/anfsd.env"
  printf '# Your anfs organisations\norganizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # anfsd inbox: its argv, one per line, then exit $STUB/rc (0)
  cat > "$T/anfsd" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB/anfsd.calls"
[ ! -f "$STUB/rc" ] || exit "$(cat "$STUB/rc")"
echo '{"status":"sent"}'
SH
  # agm redispatch: its argv
  cat > "$HOME/.local/bin/agm" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB/agents.calls"
SH
  chmod +x "$T/anfsd" "$HOME/.local/bin/agm"
  printf 'ANFSD_BIN=%s\n' "$T/anfsd" > "$HOME/.config/anfsd/anfsd.local.env"
  for t in yq bash git; do ln -s "$(command -v "$t")" "$T/sys/$t"; done
  export PATH="$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  ST="$HOME/.local/state/anfsd"
  NOW=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
  OLD=$(date -u -v-40d +%Y-%m-%dT%H:%M:%S.000Z 2>/dev/null || date -u -d '40 days ago' +%Y-%m-%dT%H:%M:%S.000Z)
}

ib() { run --separate-stderr "$HOME/.local/bin/anfs-inbox" "$@" </dev/null; }

H40=$(printf 'b%.0s' {1..40})
B40=$(printf 'a%.0s' {1..40})
RUN1=01a16a00-0000-7000-8000-00000000aaa1
EV1=01a169de-e9bb-7000-8000-000000000001

# An approval: <id> <step> <state> [requested] [more JSON members]
approval() {
  local id="$1" step="$2" state="$3" req="${4:-$NOW}" more="${5:-}"
  mkdir -p "$ST/approvals/$id"
  cat > "$ST/approvals/$id/approval.json" <<JSON
{"id":"$id","step":"$step","state":"$state","space":"anfs-dev","space_id":"abcde23456","to":"person","policy":"person",
 "terminal":false,"run":"$RUN1","rule":"fix-core-report","job":"fix-r-1","trigger":"$EV1","trigger_type":"report.created","report":"r-1",
 "repos":[{"name":"core","origin":"$T/origin","main":"main","base":"$B40","head":"$H40","commits":3,"files":7,"source":"core"}],
 "packages":["anfs/pcm","anfs/anfs"],
 "commands":[["git","-C","$T/origin","merge","--ff-only","$H40"]],"requested":"$req"${more:+,$more}}
JSON
}

# A run record: <id> <state> [reason] [held] [submitted] [event] [subject]
runrec() {
  local id="$1" state="$2" reason="${3:-}" held="${4:-}" sub="${5:-$NOW}" ev="${6:-$EV1}" subj="${7:-r-1}"
  mkdir -p "$ST/runs/$id"
  cat > "$ST/runs/$id/run.json" <<JSON
{"id":"$id","rule":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","event":"$ev","event_type":"report.created",
 "subject":"$subj","actor":"shell:t","role":"maintainer","address":"anfs-dev/maintainer","harness":"acme-agent","state":"$state",
 "reason":"$reason","held":"$held","held_since":"$sub","detail":"the event is 31h old (stale: 24h0m0s)","submitted":"$sub","ended":"$sub","summary":"Fixed it."}
JSON
  printf '{"specversion":"1.0","id":"%s","type":"io.anfs.report.created","data":{"title":"It broke"}}\n' "$ev" > "$ST/runs/$id/event.json"
}

A1=01a16b00-0000-7000-8000-0000000a0001
A2=01a16b00-0000-7000-8000-0000000a0002
A3=01a16b00-0000-7000-8000-0000000a0003
A4=01a16b00-0000-7000-8000-0000000a0004

@test "ls: approvals waiting and unhandled work, from the files with anfsd down; --all; --space and --step (the list flags); --json" {
  rm "$HOME/.config/anfsd/anfsd.local.env"   # no anfsd at all: ls still reads
  approval "$A1" merge requested
  approval "$A2" install done
  approval "$A3" policy requested "$NOW" '"was":"merge=person,install=person,push=person","now":"merge=auto,install=person,push=person","terminal":true,"run":""'
  approval "$A4" merge refused "$OLD"
  runrec "$RUN1" auth-required
  # unhandled: a stale reject; a loop reject; a held run; a queue reject later handled by another
  # run (not work); a rate reject dismissed (gone from ls)
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  runrec 01a16a00-0000-7000-8000-0000000000b2 rejected loop "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e2 r-3
  runrec 01a16a00-0000-7000-8000-0000000000b3 submitted "" rate "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  runrec 01a16a00-0000-7000-8000-0000000000b4 rejected queue "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e4 r-5
  runrec 01a16a00-0000-7000-8000-0000000000b5 completed "" "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e4 r-5
  runrec 01a16a00-0000-7000-8000-0000000000b6 rejected rate "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e6 r-6
  echo '{"verb":"dismiss","actor":"shell:t"}' > "$ST/runs/01a16a00-0000-7000-8000-0000000000b6/dismissed.json"
  ib ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[0]}" == "000a0001	merge	anfs-dev	core +3 (r-1)	0000aaa1	"*"	requested" ]]
  [[ "${lines[1]}" == "000a0003	policy	anfs-dev	approvals: merge=auto,install=person,push=person	-	"*"	requested (at a terminal)" ]]
  [[ "${lines[2]}" == "000000b1	dispatch	anfs-dev	report.created r-2 for fix-core-report (stale)	-	"*"	rejected" ]]
  [[ "${lines[3]}" == "000000b2	dispatch	anfs-dev	report.created r-3 for fix-core-report (loop)	-	"*"	rejected" ]]
  [[ "${lines[4]}" == "000000b3	dispatch	anfs-dev	report.created r-4 for fix-core-report (held: rate)	-	"*"	held" ]]
  ib ls --all
  [ "${#lines[@]}" -eq 7 ]
  [[ "$output" == *"000a0002	install	anfs-dev	anfs/pcm, anfs/anfs	0000aaa1	"*"	done"* ]]
  [[ "$output" == *"000000b6	dispatch	anfs-dev	report.created r-6 for fix-core-report (rate)	-	"*"	dismissed"* ]]
  [[ "$output" != *"000a0004"* ]]   # older than 30 days
  ib ls --space='lgat,lgat/*'
  [ -z "$output" ]
  ib ls --step=dispatch --status=^held
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "000000b1	"* && "${lines[1]}" == "000000b2	"* ]]
  ANFS_TABLE= ib --json
  run yq -p json -o json -I0 '[.[] | [.id, .step, .kind, .state]] | (.[0], .[4])' <<< "$output"
  [ "${lines[0]}" = "[\"000a0001\",\"merge\",\"approval\",\"requested\"]" ]
  [ "${lines[1]}" = "[\"000000b3\",\"dispatch\",\"dispatch\",\"held\"]" ]
  # a delayed run that starts leaves by itself
  runrec 01a16a00-0000-7000-8000-0000000000b3 working "" "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  ib ls
  [ "${#lines[@]}" -eq 4 ]
  rm -rf "$ST"
  ib
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "ls on a terminal ends with the count of the rows shown (N waiting; --all: N in the last 30 days, 0 when empty); piped and --json never" {
  approval "$A1" merge requested
  approval "$A2" install done
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  ANFS_TABLE=aligned ib ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
  [[ "${lines[0]}" == "ITEM "*"STATUS" ]]
  [ "${lines[3]}" = "2 waiting" ]
  ANFS_TABLE=aligned ib
  [ "${lines[3]}" = "2 waiting" ]
  ANFS_TABLE=aligned ib ls --all
  [ "${lines[4]}" = "3 in the last 30 days" ]
  ANFS_TABLE=aligned ib ls --space='lgat,lgat/*'
  [ "$output" = "0 waiting" ]
  ANFS_TABLE=aligned ib ls --step=merge
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[2]}" = "1 waiting" ]
  # piped (not a terminal): the rows alone; --json: the array alone
  ANFS_TABLE= ib ls
  [ "${#lines[@]}" -eq 2 ] && [[ "$output" != *waiting* ]]
  ANFS_TABLE= ib --json
  [[ "$output" == "["*"]" && "$output" != *waiting* ]]
  # (a forced form wins over --json in table.sh; the count still never follows --json)
  ANFS_TABLE=aligned ib ls --json
  [[ "$output" != *waiting* ]]
  rm -rf "$ST"
  ANFS_TABLE= ib ls
  [ -z "$output" ]
  ANFS_TABLE=aligned ib ls
  [ "$output" = "0 waiting" ]
}

@test "show: why it is yours, the trigger, the run, the repos, verify, the exact commands, what follows" {
  git init -q -b main "$T/origin"
  approval "$A1" merge requested "$NOW" '"close":["anfs","report","close","r-1","--commit","'"$H40"'","--source","core"],"then":["install: ppm install anfs/pcm -y"],"by_hand":["core: containers/ui changed: pcm down ui && pcm up ui, by hand"],"space_yml":["core: spaces/space.yml (approvals)"],"verify":{"argv":["agm","work","run","fix-r-1","core","--","packages/core/tests/all"],"exit":0,"log":"verify.log"}'
  printf 'core aaaaaaa..bbbbbbb\nbbbbbbb fix it\n' > "$ST/approvals/$A1/commits.txt"
  printf 'core\n x | 2 +-\n' > "$ST/approvals/$A1/diffstat.txt"
  printf '$ agm work run fix-r-1 core\n747 passed\nexit 0\n' > "$ST/approvals/$A1/verify.log"
  runrec "$RUN1" auth-required
  ib show 000a0001
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]  # yq 4.48+ warns on -p json of a .json file with no -o (r-20261024-3)
  [ "${lines[0]}" = "Name: $A1" ]
  [ "${lines[1]}" = "Step: merge (yours: person)" ]
  [[ "$output" == *$'\nTrigger: report.created r-1 "It broke" ('"$EV1)"* ]]
  [[ "$output" == *$'\nRun: '"$RUN1 (rule fix-core-report, anfs-dev/maintainer (acme-agent), auth-required)"* ]]
  [[ "$output" == *$'\nSummary:\n  Fixed it.'* ]]
  [[ "$output" == *$'\nRepos:\n  - core aaaaaaa..bbbbbbb  3 commits, 7 files  ('*"source core; would expire: gone (no branch fix-r-1))"* ]]
  [[ "$output" == *$'\nCommits:\n  core aaaaaaa..bbbbbbb\n  bbbbbbb fix it'* ]]
  [[ "$output" == *$'\nWARNING: this merge changes a space.yml (what agents may do, who answers):\n  core: spaces/space.yml (approvals)'* ]]
  [[ "$output" == *$'\nVerify: agm work run fix-r-1 core -- packages/core/tests/all: exit 0'*"747 passed"* ]]
  [[ "$output" == *$'\nApprove runs:\n  git -C '"$T/origin merge --ff-only $H40"$'\n  then anfs bug close r-1 --commit '"$H40"' --source core'* ]]
  [[ "$output" == *$'\nBy hand (anfsd does not):\n  - core: containers/ui changed'* ]]
  [[ "$output" == *$'\nThen (each its own approval):\n  - install: ppm install anfs/pcm -y'* ]]
  ib --json show 000a0001
  run yq -p json -r '.approval.step + " " + .run.state + " " + (.verify_tail | length | tostring)' <<< "$output"
  [ "$output" = "merge auth-required 3" ]
  # a policy: the values, terminal only
  approval "$A3" policy requested "$NOW" '"was":"merge=person,install=person,push=person","now":"merge=auto,install=person,push=person","terminal":true,"run":""'
  ib show 000a0003
  [[ "$output" == *$'\nTerminal: answered only at a terminal: anfs inbox approve 000a0003, the id typed back\n'* ]]
  [[ "$output" == *$'\nPolicy of anfs-dev:\n  In force: merge=person,install=person,push=person\n  The file: merge=auto,install=person,push=person'* ]]
  # unhandled work
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  ib show 000000b1
  [ "${lines[0]}" = "Name: 01a16a00-0000-7000-8000-0000000000b1 (unhandled dispatch work)" ]
  [[ "$output" == *$'\nState: rejected (stale: the event is 31h old'* ]]
  [[ "$output" == *$'\nRedispatch: anfs inbox redispatch 000000b1'* ]]
  ib show ffffffff
  [ "$status" -eq 2 ]
  ib show 'x;y'
  [ "$status" -eq 64 ]
}

@test "approve: asks (no terminal: 77), -y answers through anfsd inbox with the actor; --through; --via ui" {
  approval "$A1" merge requested
  ib approve 000a0001
  [ "$status" -eq 77 ]
  [ ! -f "$STUB/anfsd.calls" ]
  ib approve 000a0001 -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 60" ]
  rm "$STUB/anfsd.calls"
  ANFS_ACTOR=acme-agent:5a52abcd ib approve 000a0001 -y --through install --via ui
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor acme-agent:5a52abcd --via ui --wait 60 --through install" ]
  ib approve 000a0001 -y --through deploy
  [ "$status" -eq 64 ]
  ib approve ffffffff -y
  [ "$status" -eq 2 ]
  # --wait: how long anfsd's outcome is waited for (0: not); passed on
  rm "$STUB/anfsd.calls"
  ib approve 000a0001 -y --wait 0
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 0" ]
  ib approve 000a0001 -y --wait soon
  [ "$status" -eq 64 ]
  # what anfsd inbox answer says (the outcome) and its exit pass through
  printf '#!/bin/sh\necho "merged core f98e452..6d5753b (fast-forward)"\necho "install failed: boom"\nexit 1\n' > "$T/anfsd"
  ib approve 000a0001 -y
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "merged core f98e452..6d5753b (fast-forward)" ]
  [ "${lines[1]}" = "install failed: boom" ]
}

@test "approve a policy, or a push under push: person: no y/N here, anfsd asks at the terminal; its 77 passed on" {
  approval "$A3" policy requested "$NOW" '"terminal":true'
  echo 77 > "$STUB/rc"
  ib approve 000a0003 -y
  [ "$status" -eq 77 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A3 approve --actor shell:t --via cli --wait 60 -y" ]
  rm "$STUB/anfsd.calls" "$STUB/rc"
  ib approve 000a0003
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A3 approve --actor shell:t --via cli --wait 60" ]
  # --through push too
  approval "$A1" merge requested
  rm "$STUB/anfsd.calls"
  ib approve 000a0001 --through push
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 60 --through push" ]
}

@test "refuse --reason; dismiss --reason; redispatch through agm (--again for stale and loop); ask" {
  approval "$A1" merge requested
  ib refuse 000a0001 --reason "not this way" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 refuse --actor shell:t --via cli --wait 60 --reason not this way" ]
  rm "$STUB/anfsd.calls"
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  runrec 01a16a00-0000-7000-8000-0000000000b3 submitted "" rate "$NOW" 01a169de-e9bb-7000-8000-0000000000e3 r-4
  ib dismiss 000000b1 --reason "old news"
  [ "$status" -eq 77 ]
  ib dismiss 000000b1 --reason "old news" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer 01a16a00-0000-7000-8000-0000000000b1 dismiss --actor shell:t --via cli --reason old news" ]
  ib redispatch 000000b1 000000b3 -y
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$STUB/agents.calls")" = "redispatch 01a169de-e9bb-7000-8000-0000000000e1 fix-core-report --again -y" ]
  [ "$(sed -n 2p "$STUB/agents.calls")" = "redispatch 01a169de-e9bb-7000-8000-0000000000e3 fix-core-report -y" ]
  # an approval is not unhandled work, nor the other way
  ib dismiss 000a0001 -y
  [ "$status" -eq 2 ]
  ib approve 000000b1 -y
  [ "$status" -eq 2 ]
  rm "$STUB/anfsd.calls"
  cd "$T"
  ib ask merge --job hand-1 --repo core --repo stack
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox ask merge --job hand-1 --actor shell:t --repo core --repo stack" ]
  # asked in a space (below its directory): that space's, by id and path
  rm "$STUB/anfsd.calls"
  mkdir -p "$HOME/.local/share/anfs/spaces/sp/sub"
  printf 'id: abcde23456\n' > "$HOME/.local/share/anfs/spaces/sp/space.yml"
  cd "$HOME/.local/share/anfs/spaces/sp/sub"
  ib ask merge --job hand-1
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox ask merge --job hand-1 --actor shell:t --space abcde23456 --space-path sp" ]
  ib ask deploy --job hand-1
  [ "$status" -eq 64 ]
  ib ask merge
  [ "$status" -eq 64 ]
}

# A run record anfsd ended with an outcome: <id> <state> <reason> <outcome> <detail> <event> <subject>
outrec() {
  local id="$1" state="$2" reason="$3" out="$4" det="$5" ev="$6" subj="$7"
  mkdir -p "$ST/runs/$id"
  cat > "$ST/runs/$id/run.json" <<JSON
{"id":"$id","rule":"fix-core-report","space":"anfs-dev","space_id":"abcde23456","event":"$ev","event_type":"report.created",
 "subject":"$subj","actor":"shell:t","role":"maintainer","address":"anfs-dev/maintainer","harness":"acme-agent","state":"$state",
 "reason":"$reason","job":"fix-$subj","submitted":"$NOW","ended":"$NOW","summary":"Tried.","verdict":"fixed","verdict_reason":"the flag",
 "redispatch_by":"anfsd","outcome":"$out","outcome_detail":"$det"}
JSON
  printf '{"specversion":"1.0","id":"%s","type":"io.anfs.report.created","data":{"title":"It broke"}}\n' "$ev" > "$ST/runs/$id/event.json"
}

@test "outcomes: a verify: that failed again and a needs-decision are dispatch items (failed, decide); a redispatched or closed one is not; show tails verify.log; redispatch --note with --again; dismiss" {
  outrec 01a16a00-0000-7000-8000-0000000000c1 failed verify inbox "verify failed again: exit 3: the tests broke" 01a169de-e9bb-7000-8000-0000000000f1 r-7
  printf '$ agm work run fix-r-7 core -- packages/core/tests/all\nnot ok 3 it\n12 passed, 1 failed\nexit 3\n' > "$ST/runs/01a16a00-0000-7000-8000-0000000000c1/verify.log"
  outrec 01a16a00-0000-7000-8000-0000000000c2 completed "" inbox "needs-decision: keep the flag?" 01a169de-e9bb-7000-8000-0000000000f2 r-8
  outrec 01a16a00-0000-7000-8000-0000000000c3 failed verify redispatched "verify failed: exit 3" 01a169de-e9bb-7000-8000-0000000000f3 r-9
  outrec 01a16a00-0000-7000-8000-0000000000c4 completed "" closed "closed r-10" 01a169de-e9bb-7000-8000-0000000000f4 r-10
  ib ls
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "000000c1	dispatch	anfs-dev	report.created r-7 for fix-core-report (verify failed again: exit 3: the tests broke)	-	"*"	failed" ]]
  [[ "${lines[1]}" == "000000c2	dispatch	anfs-dev	report.created r-8 for fix-core-report (needs-decision: keep the flag?)	-	"*"	decide" ]]
  ANFS_TABLE= ib show 000000c1
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nState: failed (verify; yours: verify failed again: exit 3: the tests broke)\n'* ]]
  [[ "$output" == *$'\nVerdict: fixed (the flag)\n'* ]]
  [[ "$output" == *$'\nRedispatched by: anfsd\n'* ]]
  [[ "$output" == *$'\n  12 passed, 1 failed'* ]]
  [[ "$output" == *$'\nRedispatch: anfs inbox redispatch 000000c1 [--note TEXT] (a run after all, in the same job'* ]]
  ib redispatch 000000c2 --note "keep it" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/agents.calls")" = "redispatch 01a169de-e9bb-7000-8000-0000000000f2 fix-core-report --again --note keep it -y" ]
  ib dismiss 000000c1 --reason "by hand" -y
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer 01a16a00-0000-7000-8000-0000000000c1 dismiss --actor shell:t --via cli --reason by hand" ]
  ib dismiss 000000c3 -y
  [ "$status" -eq 2 ]
}

@test "ANFS_RUN set: approve, refuse, redispatch, dismiss and ask refused, nothing asked of anfsd" {
  approval "$A1" merge requested
  runrec 01a16a00-0000-7000-8000-0000000000b1 rejected stale "" "$NOW" 01a169de-e9bb-7000-8000-0000000000e1 r-2
  export ANFS_RUN=01a16a00-0000-7000-8000-00000000ffff
  for c in "approve 000a0001 -y" "refuse 000a0001 -y" "redispatch 000000b1 -y" "dismiss 000000b1 -y" "ask merge --job j"; do
    ib $c
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"refused: ANFS_RUN is set"*"a run cannot"* ]]
  done
  [ ! -f "$STUB/anfsd.calls" ] && [ ! -f "$STUB/agents.calls" ]
  # reads are fine
  ib ls
  [ "$status" -eq 0 ]
}

@test "the toolkit API: ls and show are reads; approve, refuse, redispatch and dismiss refused under --grant read" {
  unset ANFS_TABLE
  approval "$A1" merge requested
  run bash -c 'printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"anfs.inbox.list\"}" "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"anfs.inbox.show\",\"params\":{\"id\":\"000a0001\"}}" \
    "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"anfs.inbox.approve\",\"params\":{\"id\":\"000a0001\",\"yes\":true}}" "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"anfs.inbox.refuse\",\"params\":{\"id\":\"000a0001\"}}" \
    "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"anfs.inbox.redispatch\",\"params\":{\"id\":\"000000b1\"}}" "{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"anfs.inbox.dismiss\",\"params\":{\"id\":\"000000b1\"}}" |
    "$HOME/.local/bin/anfs" rpc --grant read'
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == '{"jsonrpc":"2.0","id":1,"result":[{"id":"000a0001",'* ]]
  [[ "${lines[1]}" == '{"jsonrpc":"2.0","id":2,"result":{"approval":{"id":"'"$A1"'"'* ]]
  local n w=(approve refuse redispatch dismiss)
  for n in 0 1 2 3; do
    [ "${lines[$((n + 2))]}" = '{"jsonrpc":"2.0","id":'"$((n + 3))"',"error":{"code":-32002,"message":"refused: a write method ('"${w[$n]}"') under the read grant"}}' ]
  done
  [ ! -f "$STUB/anfsd.calls" ]
  # under --grant write the answer goes on (anfsd's own 77 for what needs a terminal)
  run bash -c 'printf "%s\n" "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"anfs.inbox.approve\",\"params\":{\"id\":[\"000a0001\"],\"yes\":true}}" | "$HOME/.local/bin/anfs" rpc --grant write'
  [[ "${lines[0]}" == '{"jsonrpc":"2.0","id":1,"result":'* ]]
  # the API runs a command under --json, which the answer passes on to anfsd
  [ "$(cat "$STUB/anfsd.calls")" = "inbox answer $A1 approve --actor shell:t --via cli --wait 60 --json" ]
}

@test "summary: anfsd's summary.json as it is (--json, the prompt hook's fast read, and ANFS_JSON), the empty one without; text per space" {
  ib summary --json
  [ "$status" -eq 0 ] && [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
  mkdir -p "$ST/inbox"
  printf '%s\n' '{"v":1,"total":3,"spaces":{"abcde23456":{"space":"acme","approvals":2,"unhandled":1,"oldest":"2026-10-24T09:00:00Z","items":["merge core +3","install anfs/pcm"]}}}' > "$ST/inbox/summary.json"
  ib summary --json
  [ "$output" = "$(cat "$ST/inbox/summary.json")" ]
  ANFS_JSON=1 ib summary
  [ "$output" = "$(cat "$ST/inbox/summary.json")" ]
  ANFS_JSON= ib summary
  [ "$status" -eq 0 ]
  [[ "$output" == *acme*"2 approval(s), 1 unhandled"*"since 2026-10-24T09:00:00Z: merge core +3, install anfs/pcm"* ]]
  [[ "$output$stderr" == *"3 waiting"* ]]
  # a summary that is not anfsd's line reads as empty
  echo 'nope' > "$ST/inbox/summary.json"
  ib summary --json
  [ "$output" = '{"v":1,"total":0,"spaces":{}}' ]
}
