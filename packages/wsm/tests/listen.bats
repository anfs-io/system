#!/usr/bin/env bats
# wsm listen (lib/anfs/lease.sh, events.sh's cursors): the batch, --hook, the window and the 50
# lines, self-exclusion, the cursor (late lines with older ids, .bus.jsonl, a month's rollover),
# the pending step, renewal (atomic, backing off when it fails), the exits (holder gone, another
# listener, the claim taken, --max) and the idle CPU. Holders are `sleep` processes; listeners run
# in the background with their output, exit status and pid in files. PATH is the system's
# directories and the ones bash and yq are in.
# Run: bats packages/wsm/tests/listen.bats

load helper

setup() {
  wsm_setup
  PATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH USER=tester TMPDIR="$BATS_TEST_TMPDIR"
  mksource acme >/dev/null
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  export ANFS_EVENTS=on
  SP="$WSM_SPACES_HOME/acme"
  L="$XDG_STATE_HOME/anfs/leases/acmeroot22"
  EVF="$XDG_STATE_HOME/anfs/events/acmeroot22"
  T="$BATS_TEST_TMPDIR"
  CLOCK="$T/clock"
  PIDS=()
  cd "$SP"
}

teardown() {
  local p f
  for f in "$T"/l*.pid; do [[ -f "$f" ]] && PIDS+=("$(cat "$f")"); done
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null || true; done
  chmod -R u+w "$XDG_STATE_HOME" 2>/dev/null || true
}

holder() { sleep 1000 3>&- & HP=$!; PIDS+=("$HP"); }
clock() { printf '%s\n' "$1" > "$CLOCK"; export ANFS_TEST=1 ANFS_LEASE_NOW="@$CLOCK"; }
# claim [args]: a holder and its claim (C)
claim() { holder; C=$(wsm lease claim --pid "$HP" --session s1 "$@" coordinator); }
# listen <n> [args...]: wsm listen in the background; l<n>.out .err .rc .pid
listen() {
  local n="$1"
  shift
  ( "$WSM" listen "$@" > "$T/l$n.out" 2> "$T/l$n.err" 3>&- &
    echo $! > "$T/l$n.pid"
    rc=0; wait $! || rc=$?
    echo "$rc" > "$T/l$n.rc" ) 3>&- &
}
# until <seconds> <command...>: true once the command is, checked every 0.1 s
until_() {
  local n=$(( $1 * 10 )) i
  shift
  for (( i = 0; i < n; i++ )); do "$@" && return 0; sleep 0.1; done
  return 1
}
ended() { [[ -s "$T/l$1.rc" ]]; }
listening() { grep -q "\"listener\":{\"pid\":$(cat "$T/l$1.pid" 2>/dev/null)," "$L/coordinator.json" 2>/dev/null; }
rc() { cat "$T/l$1.rc"; }
# emit [VAR=value...] <type> <subject> [k=v...]: an event in acme, by claude:91be03aa unless said
emit() {
  local -a vars=(ANFS_ACTOR=claude:91be03aa)
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  env "${vars[@]}" bash -c 'source "$HOME/.local/lib/anfs/paths.sh"; source "$ANFS_LIB_DIR/log.sh"
    source "$ANFS_LIB_DIR/events.sh"; anfs_emit --at "$1" "${@:2}"' _ "$SP" "$@"
}
month() { TZ=UTC printf '%(%Y-%m)T' -1; }

@test "wakes on a listed type: the batch on stdout, exit 0; the lease working again, the pending cursor written" {
  claim
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  grep -q '"state":"listening"' "$L/coordinator.json"
  emit run.working 019a-x rule=r1           # not in the wake set
  emit report.filed r-20261024-3 title='core/pcm: compose up ignores x-pcm.depends_on'
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 1 event since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ ^\ \ 20[0-9-]+T[0-9:]+Z\ report.filed\ +r-20261024-3\ +acme\ +claude:91be03aa\ +core/pcm:\ compose\ up\ ignores\ x-pcm.depends_on$ ]]
  [ "${#lines[@]}" -eq 2 ]
  [ ! -s "$T/l1.err" ]
  grep -q '"state":"working"' "$L/coordinator.json"
  ! grep -q '"listener"' "$L/coordinator.json"
  grep -q "\"claim\":\"$C\"" "$L/coordinator.cursor.pending"
}

@test "the default wake set: what came of an approval (done, failed, expired, refused) wakes, approval.given does not; the step and its outcome shown" {
  claim
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  emit ANFS_ACTOR=shell:t approval.given 019a-a1 step=merge via=cli job=fix-1    # not in the wake set
  emit ANFS_ACTOR=anfsd approval.done 019a-a1 step=merge result=core=f98e452..6d5753b job=fix-1
  emit ANFS_ACTOR=anfsd approval.failed 019a-a2 step=install reason=install 'detail=ppm install core/pcm -y: boom'
  emit ANFS_ACTOR=anfsd approval.expired 019a-a3 step=merge reason=moved 'detail=core: fix-1 moved'
  emit ANFS_ACTOR=shell:t approval.refused 019a-a4 step=push via=cli
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 4 events since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ approval.done\ +019a-a1\ +acme\ +anfsd\ +merge:\ core=f98e452..6d5753b\ \[job\ fix-1\]$ ]]
  [[ "${lines[2]}" =~ approval.failed\ +019a-a2\ +acme\ +anfsd\ +install\ \(install\):\ ppm\ install\ core/pcm\ -y:\ boom$ ]]
  [[ "${lines[3]}" =~ approval.expired\ +019a-a3\ +acme\ +anfsd\ +merge\ \(moved\):\ core:\ fix-1\ moved$ ]]
  [[ "${lines[4]}" =~ approval.refused\ +019a-a4\ +acme\ +shell:t\ +push$ ]]
  [ "${#lines[@]}" -eq 5 ]
}

@test "the default wake set: run.resolved (what anfsd did by itself) wakes; its outcome, report, verdict and why shown" {
  claim
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  emit ANFS_ACTOR=anfsd run.resolved 019a-r1 rule=fix-core-report outcome=closed report=r-1 verdict=not-a-bug 'detail=closed r-1'
  emit ANFS_ACTOR=anfsd run.resolved 019a-r2 rule=fix-core-report outcome=inbox report=r-2 verdict=fixed 'detail=verify failed again: exit 3'
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 2 events since "*"Z (coordinator)" ]]
  [[ "${lines[1]}" =~ run.resolved\ +019a-r1\ +acme\ +anfsd\ +rule\ fix-core-report:\ closed\ r-1\ \(not-a-bug\):\ closed\ r-1$ ]]
  [[ "${lines[2]}" =~ run.resolved\ +019a-r2\ +acme\ +anfsd\ +rule\ fix-core-report:\ inbox\ r-2\ \(fixed\):\ verify\ failed\ again:\ exit\ 3$ ]]
}

@test "--hook: the batch on stderr and exit 2, nothing on stdout" {
  claim
  listen 1 --claim "$C" --window 1s --hook coordinator
  until_ 5 listening 1
  emit run.failed 019a-y rule=fix-core
  until_ 10 ended 1
  [ "$(rc 1)" -eq 2 ]
  [ ! -s "$T/l1.out" ]
  grep -q 'run.failed .*rule fix-core' "$T/l1.err"
}

# bats test_tags=timing
@test "the window gathers what comes within it; 50 lines, then a count and the command for the rest" {
  claim
  listen 1 --claim "$C" --window 3s coordinator
  until_ 5 listening 1
  emit report.filed r-1 title=first
  env ANFS_ACTOR=claude:91be03aa bash -c 'source "$HOME/.local/lib/anfs/paths.sh"; source "$ANFS_LIB_DIR/log.sh"
    source "$ANFS_LIB_DIR/events.sh"; for i in $(seq 2 60); do anfs_emit --at "$1" report.filed "r-$i" title=t; done' _ "$SP"
  until_ 15 ended 1
  [ "$(rc 1)" -eq 0 ]
  run cat "$T/l1.out"
  [[ "${lines[0]}" == "acme: 60 events since "* ]]
  [ "${#lines[@]}" -eq 52 ]
  [[ "${lines[50]}" == *" r-50 "* ]]
  [[ "${lines[51]}" =~ ^\ \ \.\.\.\ 10\ more:\ wsm\ events\ ls\ --after\ [0-9a-f-]{36}$ ]]
}

@test "--type replaces the wake set; the holder's own events never wake it" {
  claim
  listen 1 --claim "$C" --window 1s --type 'container.*' --type io.anfs.run.working coordinator
  until_ 5 listening 1
  emit report.filed r-1 title=x
  emit ANFS_ACTOR=shell:tester run.working 019a-mine rule=mine
  sleep 2
  ! ended 1
  emit run.working 019a-theirs rule=theirs
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  grep -q 019a-theirs "$T/l1.out"
  ! grep -q 019a-mine "$T/l1.out"
  ! grep -q r-1 "$T/l1.out"
}

@test "a line appended late with an older id is delivered (where --after would skip it), and a .bus.jsonl line" {
  claim
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  now=$(( EPOCHSECONDS * 1000 ))
  emit ANFS_EVENTS_TEST_MS=$now report.filed r-new title=new
  until_ 10 ended 1
  grep -q r-new "$T/l1.out"
  newid=$(grep r-new "$EVF"/*.jsonl | sed 's/.*"id":"\([^"]*\)".*/\1/')
  # a run's event ingested late: created a minute before, appended now
  emit ANFS_EVENTS_TEST_MS=$(( now - 60000 )) report.filed r-late title=late
  run wsm events ls --after "$newid"
  [[ "$output" != *r-late* ]]
  listen 2 --claim "$C" --window 1s coordinator
  until_ 10 ended 2
  [ "$(rc 2)" -eq 0 ]
  grep -q r-late "$T/l2.out"
  ! grep -q r-new "$T/l2.out"
  # the recorder's file: another layer's event, an older id still
  listen 3 --claim "$C" --window 1s --type 'cnfs.*' coordinator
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
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  # next month: an event time in it
  ms=$(( (EPOCHSECONDS + 40 * 86400) * 1000 ))
  emit ANFS_EVENTS_TEST_MS=$ms report.filed r-next title=next
  [ "$(ls "$EVF"/*.jsonl | wc -l | tr -d ' ')" -ge 1 ]
  until_ 10 ended 1
  [ "$(rc 1)" -eq 0 ]
  grep -q r-next "$T/l1.out"
}

@test "pending: committed by the next listen of the same claim, discarded by another claim (delivered again)" {
  claim
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  emit report.filed r-a title=a
  until_ 10 ended 1
  [ -e "$L/coordinator.cursor.pending" ]
  # the same claim: committed, so r-a is not delivered again
  listen 2 --claim "$C" --window 1s coordinator
  until_ 5 listening 2
  [ ! -e "$L/coordinator.cursor.pending" ]
  emit report.filed r-b title=b
  until_ 10 ended 2
  grep -q r-b "$T/l2.out"
  ! grep -q r-a "$T/l2.out"
  # the holder dies before its turn ends; the next holder gets r-b again
  kill "$HP"; wait "$HP" 2>/dev/null || true
  holder
  C2=$(wsm lease claim --pid "$HP" --session s2 coordinator)
  listen 3 --claim "$C2" --window 1s coordinator
  until_ 10 ended 3
  [ "$(rc 3)" -eq 0 ]
  grep -q r-b "$T/l3.out"
  ! grep -q r-a "$T/l3.out"
}

@test "renewals while waiting are atomic: a reader polling the lease never sees it partial or missing" {
  claim --ttl 3s
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  r0=$(sed 's/.*"renewed":"\([^"]*\)".*/\1/' "$L/coordinator.json")
  local end=$(( EPOCHSECONDS + 4 )) line n=0
  while (( EPOCHSECONDS < end )); do
    IFS= read -r line < "$L/coordinator.json" || { echo "missing or empty"; return 1; }
    [[ "$line" == '{"v":1,'*'"ttl":3,'*'}}' ]] || { echo "partial: $line"; return 1; }
    n=$(( n + 1 ))
  done
  (( n > 100 ))
  r1=$(sed 's/.*"renewed":"\([^"]*\)".*/\1/' "$L/coordinator.json")
  [ "$r0" != "$r1" ]
  ! ended 1
}

@test "a failing renewal backs off: 30s, 60s, 120s, then every 5m; logged once failing and once recovered; it keeps listening" {
  unset ANFS_LOG
  clock 1792000000
  claim
  listen 1 --claim "$C" --window 1s coordinator
  until_ 5 listening 1
  chmod 500 "$L"
  attempts() { grep -c 'listen: renewal [0-9]* failed' "$XDG_STATE_HOME/anfs/anfs.log" 2>/dev/null || true; }
  at() { clock $(( 1792000000 + $1 )); sleep 1.6; }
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
  ! ended 1
  chmod 700 "$L"
  at 840
  [ "$(attempts)" -eq 5 ]
  grep -q '"renewed":"2026-10-14T18:00:40Z"' "$L/coordinator.json"
  [ "$(grep -c 'warn: listen: acme/coordinator: cannot renew the lease' "$XDG_STATE_HOME/anfs/anfs.log")" -eq 1 ]
  [ "$(grep -c 'warn: listen: acme/coordinator: the lease is renewed again (after 5 failed renewals)' "$XDG_STATE_HOME/anfs/anfs.log")" -eq 1 ]
  ! ended 1
}

@test "the holder's process ends: exit 1 within 2 s, nothing printed" {
  claim
  listen 1 --claim "$C" coordinator
  until_ 5 listening 1
  kill "$HP"
  until_ 3 ended 1
  [ "$(rc 1)" -eq 1 ]
  [ ! -s "$T/l1.out" ]
}

@test "another listener of the claim takes over: the older exits 1; a claim taken or released: exit 1" {
  claim
  listen 1 --claim "$C" coordinator
  until_ 5 listening 1
  listen 2 --claim "$C" coordinator
  until_ 5 listening 2
  until_ 3 ended 1
  [ "$(rc 1)" -eq 1 ]
  ! ended 2
  wsm lease release --claim "$C" coordinator
  until_ 3 ended 2
  [ "$(rc 2)" -eq 1 ]
  [ ! -s "$T/l2.out" ]
  run wsm listen --claim "$C" coordinator
  [ "$status" -eq 1 ]
}

@test "--max: exit 3, nothing printed; the lease working again" {
  claim
  run wsm listen --claim "$C" --max 2s coordinator
  [ "$status" -eq 3 ]
  [ -z "$output" ]
  grep -q '"state":"working"' "$L/coordinator.json"
  run wsm listen --claim "$C" --max soon coordinator
  [ "$status" -eq 64 ]
  run wsm listen coordinator
  [ "$status" -eq 64 ]
}

# The CPU a listener uses waiting 10 s, its children (ps, perl) included, in ms: a wrapper starts
# it, stops it after <n> s and prints `times` (its second line: the reaped children); run for 4 s
# and for 14 s, the difference is 10 s of waiting, without the start and the end. <setup> runs in
# the background beside each (a chmod, say)
_cpu_run() {
  local secs="$1" setup="$2"
  shift 2
  [[ -z "$setup" ]] || ( eval "$setup" ) 3>&- &
  WSM="$WSM" bash -c 's=$1; shift; "$WSM" listen "$@" >/dev/null 2>&1 & p=$!; sleep "$s"; kill -TERM $p || exit 9; wait $p; times' _ "$secs" "$@" > "$T/times" || return 1
  sed -n 2p "$T/times" | awk '{ n = 0; for (i = 1; i <= 2; i++) { split($i, a, /m|s/); n += a[1] * 60 + a[2] } printf "%d\n", n * 1000 }'
}
cpu_10s() {
  local setup="$1" a b
  shift
  a=$(_cpu_run 4 "$setup" "$@") || return 1
  chmod -R u+w "$L"
  b=$(_cpu_run 14 "$setup" "$@") || return 1
  echo $(( b - a ))
}

# bats test_tags=timing
@test "idle CPU of a waiting listener under 0.2 s in 10 s, renewals included (every 5 s: denser than the real 30 s)" {
  claim --ttl 15s
  ms=$(cpu_10s "" --claim "$C" coordinator)
  echo "cpu: ${ms} ms" >&3
  (( ms < 200 ))
  grep -q '"state":"working"' "$L/coordinator.json"
}

# bats test_tags=timing
@test "idle CPU while every renewal fails, under 0.2 s in 10 s" {
  claim --ttl 3s
  ms=$(cpu_10s 'sleep 1.5; chmod 500 "$L"' --claim "$C" coordinator)
  echo "cpu: ${ms} ms" >&3
  (( ms < 200 ))
}

@test "a lease that is not this claim's, or a space without a lease: exit 1, nothing printed" {
  run wsm listen --claim 019a1f3c-5d2e-7b41-9c3a-0f4e2d1b7a66 coordinator
  [ "$status" -eq 1 ]
  claim
  run wsm listen --hook --claim 019a1f3c-5d2e-7b41-9c3a-0f4e2d1b7a66 coordinator
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}
