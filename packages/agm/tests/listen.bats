#!/usr/bin/env bats
# agm __listen (lib/anfs/tools/agm/coordinator.sh on lib/anfs/lease.sh and events.sh's cursors; wsm wait until
# anfs-5biq8): the batch, --hook, the window and the 50
# lines, self-exclusion, the cursor (late lines with older ids, .bus.jsonl, a month's rollover),
# the pending step, renewal (atomic, backing off when it fails), the exits (holder gone, another
# listener, the claim taken, --max). The idle CPU is listen-idle.bats. The tick is 0.05 s here
# (events.sh's _ANFS_EVENT_TICK; the holder test keeps the real second) and a test waits for the
# listener's rounds (_ANFS_EVENT_TICKS), not for a fixed time; the window, --max and the renewals
# follow the fake clock (_ANFS_LEASE_NOW) where a test is about them or has several events, and
# --window 0s (the round that reads the event ends it) where a test has one; the space's own
# wake set and window (agm.coordinator, through wsm ls --json). listen.bash: the space, holders,
# listeners.
# Run: bats packages/agm/tests/listen.bats

load listen

setup() {
  listen_setup
  export _ANFS_TEST=1 _ANFS_EVENT_TICK=0.05 _ANFS_EVENT_TICKS="$T/ticks"
}

teardown() { listen_teardown; }

@test "wakes on a listed type: the batch on stdout, exit 0; the lease working again, the pending cursor written" {
  claim
  listen 1 --claim "$C" --window 0s
  until_ 5 listening 1
  grep -q '"state":"listening"' "$L/coordinator.json"
  emit run.working 019a-x rule=r1           # not in the wake set
  emit run.failed 019a-z rule=fix-pcm
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 1 event since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ ^\ \ 20[0-9-]+T[0-9:]+Z\ run.failed\ +019a-z\ +acme\ +acme-agent:91be03aa\ +rule\ fix-pcm$ ]]
  [ "${#lines[@]}" -eq 2 ]
  [ ! -s "$T/l1.err" ]
  grep -q '"state":"working"' "$L/coordinator.json"
  not grep -q '"listener"' "$L/coordinator.json"
  grep -q "\"claim\":\"$C\"" "$L/coordinator.cursor.pending"
}

@test "the default wake set: what came of an approval (done, failed, expired, refused) wakes, approval.given does not; the step and its outcome shown" {
  clock 1792000000
  claim
  listen 1 --claim "$C" --window 1s
  until_ 5 listening 1
  emit ANFS_ACTOR=shell:t approval.given 019a-a1 step=merge via=cli job=fix-1    # not in the wake set
  emit ANFS_ACTOR=anfsd approval.done 019a-a1 step=merge result=core=f98e452..6d5753b job=fix-1
  emit ANFS_ACTOR=anfsd approval.failed 019a-a2 step=install reason=install 'detail=ppm install anfs/pcm -y: boom'
  emit ANFS_ACTOR=anfsd approval.expired 019a-a3 step=merge reason=moved 'detail=core: fix-1 moved'
  emit ANFS_ACTOR=shell:t approval.refused 019a-a4 step=push via=cli
  # every one read, then the window over (the fake clock)
  a_round
  clock 1792000001
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 4 events since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ approval.done\ +019a-a1\ +acme\ +anfsd\ +merge:\ core=f98e452..6d5753b\ \[job\ fix-1\]$ ]]
  [[ "${lines[2]}" =~ approval.failed\ +019a-a2\ +acme\ +anfsd\ +install\ \(install\):\ ppm\ install\ anfs/pcm\ -y:\ boom$ ]]
  [[ "${lines[3]}" =~ approval.expired\ +019a-a3\ +acme\ +anfsd\ +merge\ \(moved\):\ core:\ fix-1\ moved$ ]]
  [[ "${lines[4]}" =~ approval.refused\ +019a-a4\ +acme\ +shell:t\ +push$ ]]
  [ "${#lines[@]}" -eq 5 ]
}

@test "the default wake set: run.resolved (what anfsd did by itself) wakes; its outcome, verdict and why shown" {
  clock 1792000000
  claim
  listen 1 --claim "$C" --window 1s
  until_ 5 listening 1
  emit ANFS_ACTOR=anfsd run.resolved 019a-r1 rule=fix-core-report outcome=redispatched verdict=fixed 'detail=verify failed: exit 3'
  emit ANFS_ACTOR=anfsd run.resolved 019a-r2 rule=fix-core-report outcome=inbox verdict=fixed 'detail=verify failed again: exit 3'
  # every one read, then the window over (the fake clock)
  a_round
  clock 1792000001
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 2 events since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ run.resolved\ +019a-r1\ +acme\ +anfsd\ +rule\ fix-core-report:\ redispatched\ \(fixed\):\ verify\ failed:\ exit\ 3$ ]]
  [[ "${lines[2]}" =~ run.resolved\ +019a-r2\ +acme\ +anfsd\ +rule\ fix-core-report:\ inbox\ \(fixed\):\ verify\ failed\ again:\ exit\ 3$ ]]
}

@test "the default wake set: message.sent (a note or a report for the coordinator) wakes; its kind, sender, first line and how to read it shown" {
  clock 1792000000
  claim
  listen 1 --claim "$C" --window 1s
  until_ 5 listening 1
  emit ANFS_ACTOR=shell:t message.sent 01a2a673-f361-7481-ac65-4b1f50e9200a kind=report from=lgat/coordinator 'summary=agm apply drops a skill'
  emit ANFS_ACTOR=shell:t message.answered 01a2a673-f361-7481-ac65-4b1f50e9200a kind=report verb=done   # not in the wake set
  a_round
  clock 1792000001
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 1 event since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ message.sent\ +01a2a673-f361-7481-ac65-4b1f50e9200a\ +acme\ +shell:t\ +report\ from\ lgat/coordinator:\ agm\ apply\ drops\ a\ skill\ \(agm\ message\ show\ 50e9200a\)$ ]]
  [ "${#lines[@]}" -eq 2 ]
}

@test "--hook: the batch on stderr and exit 2, nothing on stdout" {
  claim
  listen 1 --claim "$C" --window 0s --hook
  until_ 5 listening 1
  emit run.failed 019a-y rule=fix-core
  until_ 10 ended 1
  [ "$(rc 1)" -eq 2 ]
  [ ! -s "$T/l1.out" ]
  grep -q 'run.failed .*rule fix-core' "$T/l1.err"
}

@test "the window gathers what comes within it; 50 lines, then a count and the command for the rest" {
  clock 1792000000
  claim
  listen 1 --claim "$C" --window 3s
  until_ 5 listening 1
  emit run.failed r-1 title=first
  a_round
  clock 1792000002
  env ANFS_ACTOR=acme-agent:91be03aa bash -c 'source "$ANFS_LIB/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"
    source "$_ANFS_LIB_DIR/events.sh"; for i in $(seq 2 60); do anfs_event_log --at "$1" run.failed "r-$i" title=t; done' _ "$SP"
  a_round
  # 2 s into the window: still gathering
  not ended 1
  clock 1792000003
  until_ 5 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 60 events since "* ]]
  [ "${#lines[@]}" -eq 52 ]
  [[ "${lines[50]}" == *" r-50 "* ]]
  [[ "${lines[51]}" =~ ^\ \ \.\.\.\ 10\ more:\ wsm\ event\ ls\ --after\ [0-9a-f]+$ ]] || { printf "%s\n" "${lines[@]:48}"; false; }
  # the cursor of the page's last: the ten after it (anfs-2osq0)
  run wsm event ls --after "${lines[51]##* }" --type run.failed --columns=subject
  [ "$status" -eq 0 ] && [ "$(paste -sd' ' - <<< "$output")" = "r-51 r-52 r-53 r-54 r-55 r-56 r-57 r-58 r-59 r-60" ]
}

@test "--type replaces the wake set; the holder's own events never wake it" {
  claim
  listen 1 --claim "$C" --window 0s --type 'container.*' --type io.anfs.run.working
  until_ 5 listening 1
  emit run.failed r-1 title=x
  emit ANFS_ACTOR=shell:tester run.working 019a-mine rule=mine
  # a round that read both: with --window 0s, either would have ended it
  a_round
  not ended 1
  emit run.working 019a-theirs rule=theirs
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  grep -q 019a-theirs "$T/l1.out"
  not grep -q 019a-mine "$T/l1.out"
  not grep -q r-1 "$T/l1.out"
}

@test "a line appended late with an older id is delivered (where a later page would skip it), and a .bus.jsonl line" {
  claim
  listen 1 --claim "$C" --window 0s
  until_ 5 listening 1
  now=$(( EPOCHSECONDS * 1000 ))
  emit _ANFS_EVENT_TEST_MS=$now run.failed r-new title=new
  until_ 10 ended 1
  grep -q r-new "$T/l1.out"
  # a run's event ingested late: created a minute before, appended now
  emit _ANFS_EVENT_TEST_MS=$(( now - 60000 )) run.failed r-late title=late
  listen 2 --claim "$C" --window 0s
  until_ 10 ended 2
  [ "$(rc 2)" -eq 0 ]
  grep -q r-late "$T/l2.out"
  not grep -q r-new "$T/l2.out"
  # the recorder's file: another layer's event, an older id still
  listen 3 --claim "$C" --window 0s --type 'cnfs.*'
  until_ 5 listening 3
  ms=$(( now - 120000 ))
  id=$(printf '%012x' "$ms"); id="${id:0:8}-${id:8:4}-7000-8000-000000000001"
  t=$(TZ=UTC printf '%(%Y-%m-%dT%H:%M:%S)T' $(( ms / 1000 ))).$(printf '%03d' $(( ms % 1000 )))Z
  printf '{"specversion":"1.0","id":"%s","source":"/cnfs/spaces/acmeroot22/partitia","type":"io.cnfs.partitia.report.filed","time":"%s","datacontenttype":"application/json","actor":"cnfs:partitia","anfsv":1,"data":{"title":"from cnfs"}}\n' "$id" "$t" >> "$EVF/$(month).bus.jsonl"
  until_ 10 ended 3
  [ "$(rc 3)" -eq 0 ]
  grep -q 'cnfs.partitia.report.filed .*cnfs:partitia *from cnfs' "$T/l3.out" || grep -q 'cnfs.partitia.report.filed .*cnfs:partitia' "$T/l3.out"
}

@test "a new month's file while waiting is read from its start" {
  claim
  listen 1 --claim "$C" --window 0s
  until_ 5 listening 1
  # next month: an event time in it
  ms=$(( (EPOCHSECONDS + 40 * 86400) * 1000 ))
  emit _ANFS_EVENT_TEST_MS=$ms run.failed r-next title=next
  [ "$(ls "$EVF"/*.jsonl | wc -l | tr -d ' ')" -ge 1 ]
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  grep -q r-next "$T/l1.out"
}

@test "pending: committed by the next listen of the same claim, discarded by another claim (delivered again)" {
  claim
  listen 1 --claim "$C" --window 0s
  until_ 5 listening 1
  emit run.failed r-a title=a
  until_ 10 ended 1
  [ -e "$L/coordinator.cursor.pending" ]
  # the same claim: committed, so r-a is not delivered again
  listen 2 --claim "$C" --window 0s
  until_ 5 listening 2
  [ ! -e "$L/coordinator.cursor.pending" ]
  emit run.failed r-b title=b
  until_ 10 ended 2
  grep -q r-b "$T/l2.out"
  not grep -q r-a "$T/l2.out"
  # the holder dies before its turn ends; the next holder gets r-b again
  kill "$HP"; wait "$HP" 2>/dev/null || true
  holder
  C2=$(agm coordinator claim --pid "$HP" --session s2)
  listen 3 --claim "$C2" --window 0s
  until_ 10 ended 3
  [ "$(rc 3)" -eq 0 ]
  grep -q r-b "$T/l3.out"
  not grep -q r-a "$T/l3.out"
}

@test "renewals while waiting are atomic: a reader polling the lease never sees it partial or missing" {
  clock 1792000000
  claim --ttl 3s
  listen 1 --claim "$C" --window 1s
  until_ 5 listening 1
  # the fake clock a second on every 0.05 s: a renewal (every third of the TTL) each round
  ( t=1792000000; while :; do t=$(( t + 1 )); clock "$t"; sleep 0.05; done ) 3>&- &
  PIDS+=("$!")
  # 10 renewals seen, the file whole every time it is read
  local line r prev="" seen=-1 n=0 re='"renewed":"([^"]*)"'
  while (( seen < 10 )); do
    IFS= read -r line < "$L/coordinator.json" || { echo "missing or empty"; return 1; }
    [[ "$line" == '{"v":1,'*'"ttl":3,'*'}}' ]] || { echo "partial: $line"; return 1; }
    [[ "$line" =~ $re ]]; r="${BASH_REMATCH[1]}"
    [[ "$r" == "$prev" ]] || { seen=$(( seen + 1 )) prev="$r"; }
    (( ++n < 500000 )) || { echo "$seen renewals in $n reads"; return 1; }
  done
  not ended 1
}

@test "a failing renewal backs off: 30s, 60s, 120s, then every 5m; logged once failing and once recovered; it keeps listening" {
  unset ANFS_LOG
  clock 1792000000
  claim
  listen 1 --claim "$C" --window 1s
  until_ 5 listening 1
  chmod 500 "$L"
  attempts() { grep -c 'wait: renewal [0-9]* failed' "$XDG_STATE_HOME/anfs/anfs.log" 2>/dev/null || true; }
  # the clock at +<s>, then a round of the listener's that read it
  at() { clock $(( 1792000000 + $1 )); a_round; }
  at 29;  [ "$(attempts)" -eq 0 ]
  at 30;  [ "$(attempts)" -eq 1 ]
  at 59;  [ "$(attempts)" -eq 1 ]
  at 60;  [ "$(attempts)" -eq 2 ]
  at 119; [ "$(attempts)" -eq 2 ]
  at 120; [ "$(attempts)" -eq 3 ]
  at 239; [ "$(attempts)" -eq 3 ]
  at 240; [ "$(attempts)" -eq 4 ]
  at 539; [ "$(attempts)" -eq 4 ]
  at 540; [ "$(attempts)" -eq 5 ]
  not ended 1
  chmod 700 "$L"
  at 840
  [ "$(attempts)" -eq 5 ]
  grep -q '"renewed":"2026-10-14T18:00:40Z"' "$L/coordinator.json"
  [ "$(grep -c "warn: wait: acme's coordinator: cannot renew the lease" "$XDG_STATE_HOME/anfs/anfs.log")" -eq 1 ]
  [ "$(grep -c "warn: wait: acme's coordinator: the lease is renewed again (after 5 failed renewals)" "$XDG_STATE_HOME/anfs/anfs.log")" -eq 1 ]
  not ended 1
}

@test "the holder's process ends: exit 1 within 2 s, nothing printed" {
  unset _ANFS_EVENT_TICK   # the real tick: the 2 s are its
  claim
  listen 1 --claim "$C"
  until_ 5 listening 1
  kill "$HP"
  until_ 3 ended 1
  [ "$(rc 1)" -eq 1 ]
  [ ! -s "$T/l1.out" ]
}

@test "another listener of the claim takes over: the older exits 1; a claim taken or released: exit 1" {
  claim
  listen 1 --claim "$C"
  until_ 5 listening 1
  listen 2 --claim "$C"
  until_ 5 listening 2
  until_ 3 ended 1
  [ "$(rc 1)" -eq 1 ]
  not ended 2
  agm coordinator release --claim "$C"
  until_ 3 ended 2
  [ "$(rc 2)" -eq 1 ]
  [ ! -s "$T/l2.out" ]
  run agm __listen --claim "$C"
  [ "$status" -eq 1 ]
}

@test "--max: exit 3, nothing printed; the lease working again" {
  clock 1792000000
  claim
  listen 1 --claim "$C" --max 2s
  until_ 5 listening 1
  clock 1792000001
  a_round
  not ended 1
  clock 1792000002
  until_ 5 ended 1
  [ "$(rc 1)" -eq 3 ]
  [ ! -s "$T/l1.out" ] && [ ! -s "$T/l1.err" ]
  grep -q '"state":"working"' "$L/coordinator.json"
  run agm __listen --claim "$C" --max soon
  [ "$status" -eq 64 ]
  run agm __listen
  [ "$status" -eq 64 ]
}

@test "a lease that is not this claim's, or a space without a lease: exit 1, nothing printed" {
  run agm __listen --claim 019a1f3c-5d2e-7b41-9c3a-0f4e2d1b7a66
  [ "$status" -eq 1 ]
  claim
  run agm __listen --hook --claim 019a1f3c-5d2e-7b41-9c3a-0f4e2d1b7a66
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "the coordinator's wake set and window from the space's agm.coordinator; --type and --window still win" {
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: claude, wake: [deploy.done], window: 1s}}'
  wsm install acme >/dev/null
  clock 1792000000
  claim
  listen 1 --claim "$C" --max 20s
  until_ 5 listening 1
  # not in the space's set: does not wake; deploy.done does, the batch after the window (1 s)
  emit report.created r-1 title=no
  emit deploy.done d-1
  a_round
  not ended 1
  clock 1792000001
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ] || { cat "$T/l1.out" "$T/l1.err"; false; }
  grep -q 'deploy.done' "$T/l1.out"
  not grep -q 'report.created' "$T/l1.out"
  # --type and --window over the space's
  listen 2 --claim "$C" --window 0s --type report.created
  until_ 5 listening 2
  emit report.created r-2 title=yes
  until_ 10 ended 2
  [ "$(rc 2)" -eq 0 ]
  grep -q 'r-2' "$T/l2.out"
  # a wake set that is no list of event types: warned, the default's
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {wake: ["Not A Type"]}}'
  wsm install acme >/dev/null
  listen 3 --claim "$C" --window 0s
  until_ 5 listening 3
  emit run.failed r-3 title=x
  until_ 10 ended 3
  [ "$(rc 3)" -eq 0 ]
  grep -q 'r-3' "$T/l3.out"
  grep -q 'agm.coordinator.wake: Not A Type is no event type' "$T/l3.err"
}
