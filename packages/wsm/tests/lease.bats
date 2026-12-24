#!/usr/bin/env bats
# wsm lease (lib/anfs/lease.sh): claim, holder, ls, renew, release; liveness by pid, start time
# and TTL; the lease.* events; the lock. Holders are `sleep` processes the test starts; time is
# the fake clock (ANFS_TEST=1, ANFS_LEASE_NOW=@file) where a TTL matters. PATH is the system's
# directories and the ones bash and yq are in, nothing else.
# Run: bats packages/wsm/tests/lease.bats

load helper

UUID7='^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'

setup() {
  wsm_setup
  PATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH USER=tester
  mksource acme >/dev/null
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  export ANFS_EVENT_LOG=on
  SP="$WSM_SPACES_HOME/acme"
  L="$XDG_STATE_HOME/anfs/leases/acmeroot22"
  EVF="$XDG_STATE_HOME/anfs/events/acmeroot22"
  CLOCK="$BATS_TEST_TMPDIR/clock"
  PIDS=()
  cd "$SP"
}

teardown() {
  local p
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null || true; done
  chmod -R u+w "$XDG_STATE_HOME" 2>/dev/null || true
}

# A holder process; its pid into HP
holder() { sleep 1000 3>&- & HP=$!; PIDS+=("$HP"); }
# The fake clock at <epoch>
clock() { printf '%s\n' "$1" > "$CLOCK"; export ANFS_TEST=1 ANFS_LEASE_NOW="@$CLOCK"; }
# The lease events, one "<type> <data>" line each
lease_events() { cat "$EVF"/*.jsonl 2>/dev/null | grep '"type":"io.anfs.lease.' | sed 's/.*"type":"io.anfs.\([^"]*\)".*"data":\(.*\)}$/\1 \2/'; }
mode() { stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"; }

@test "the first claim: a UUIDv7, lease.claimed from=free as the role, the cursor at the ends; 0700 and 0600" {
  holder
  run wsm lease claim --pid "$HP" --session s1 coordinator
  [ "$status" -eq 0 ]
  [[ "$output" =~ $UUID7 ]]
  claim="$output"
  grep -q "\"claim\":\"$claim\"" "$L/coordinator.json"
  grep -q '"state":"working"' "$L/coordinator.json"
  [ "$(mode "$XDG_STATE_HOME/anfs/leases")" = 700 ]
  [ "$(mode "$L")" = 700 ]
  [ "$(mode "$L/coordinator.json")" = 600 ]
  [ "$(mode "$L/coordinator.cursor")" = 600 ]
  run lease_events
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == "lease.claimed {\"claim\":\"$claim\",\"kind\":\"shell\",\"session\":\"s1\",\"pid\":\"$HP\",\"from\":\"free\"}" ]]
  grep '"type":"io.anfs.lease.claimed"' "$EVF"/*.jsonl | grep -q '"subject":"coordinator".*"actor":"shell:tester","actorspace":"acmeroot22","actorrole":"coordinator","spacepath":"acme"'
  # the cursor is where the log ended before the claim's own event
  grep -q '"files":{"acmeroot22/' "$L/coordinator.cursor" || grep -q '"files":{}' "$L/coordinator.cursor"
}

@test "a live lease held by another is not taken: 75, the holder on stderr, no event" {
  holder; first=$HP
  wsm lease claim --pid "$first" --session s1 coordinator >/dev/null
  before=$(cat "$L/coordinator.json")
  holder
  run wsm lease claim --pid "$HP" --session s2 coordinator
  [ "$status" -eq 75 ]
  [[ "$output" == *"held by shell:tester (session s1, pid $first, working"* ]]
  [ "$(cat "$L/coordinator.json")" = "$before" ]
  [ "$(lease_events | wc -l | tr -d ' ')" -eq 1 ]
}

@test "the same holder claiming again renews: the same id, no event" {
  clock 1792000000
  holder
  a=$(wsm lease claim --pid "$HP" --session s1 coordinator)
  grep -q '"renewed":"2026-10-15T' "$L/coordinator.json" || grep -q '"renewed":"' "$L/coordinator.json"
  r1=$(sed 's/.*"renewed":"\([^"]*\)".*/\1/' "$L/coordinator.json")
  clock 1792000050
  b=$(wsm lease claim --pid "$HP" --session s1 coordinator)
  [ "$a" = "$b" ]
  r2=$(sed 's/.*"renewed":"\([^"]*\)".*/\1/' "$L/coordinator.json")
  [ "$r1" != "$r2" ]
  [ "$(lease_events | wc -l | tr -d ' ')" -eq 1 ]
}

@test "a dead holder's lease is taken: lease.expired why=dead, then lease.claimed from=dead previous" {
  holder
  old=$(wsm lease claim --pid "$HP" --session s1 coordinator)
  kill "$HP"; wait "$HP" 2>/dev/null || true
  run wsm lease holder coordinator
  [ "$status" -eq 1 ]
  [[ "$output" == *dead* ]]
  holder
  run wsm lease claim --pid "$HP" --session s2 coordinator
  [ "$status" -eq 0 ]
  new="$output"
  [ "$new" != "$old" ]
  run lease_events
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[1]}" == "lease.expired {\"claim\":\"$old\",\"holder\":\"shell:tester\",\"why\":\"dead\",\"renewed\":\""* ]]
  [[ "${lines[2]}" == "lease.claimed {\"claim\":\"$new\","*"\"from\":\"dead\",\"previous\":\"shell:tester\"}" ]]
  # an expired lease is a warning (the severity extension); a claim is info
  cat "$EVF"/*.jsonl | grep '"type":"io.anfs.lease.expired"' | grep -q '"severity":"warn"'
  cat "$EVF"/*.jsonl | grep '"type":"io.anfs.lease.claimed"' | grep -q '"severity":"info"'
}

@test "wsm ls: HARNESS and LEASE: - never held; live, its last renewal; expired, when; dead; - released" {
  # none: never held
  run wsm ls acme
  [ "$status" -eq 0 ] && [ "$output" = $'acme\tok\t-\t-\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.harness, .lease, .coordinator_kind, .coordinator_holder] | map(tag) | join(" ")')" = '!!null !!null !!null !!null' ]
  ANFS_TABLE=aligned run wsm ls acme
  [[ "${lines[0]}" == "SPACE"*"STATE"*"HARNESS"*"LEASE"*"NEXT" ]] || { echo "$output"; false; }
  # live: its kind, and its last renewal
  clock 1792000000
  holder
  claim=$(wsm lease claim --pid "$HP" --session s1 --kind acme-agent --ttl 90s --work-ttl 10m coordinator)
  renewed=$(yq -p json -r .renewed "$L/coordinator.json")
  clock 1792000150
  run wsm ls acme
  [ "$output" = $'acme\tok\tacme-agent\tlive, 2m ago\t-' ] || { echo "$output"; false; }
  run wsm ls acme --json
  [ "$(yq -p json -r '.[0].lease | to_json(0)' <<< "$output")" = "{\"state\":\"live\",\"last\":\"$renewed\",\"kind\":\"acme-agent\"}" ] || { echo "$output"; false; }
  # coordinator_kind and coordinator_holder as before: the live holder
  [ "$(yq -p json -r '.[0] | .harness + " " + .coordinator_kind + " " + (.coordinator_holder | to_json(0))' <<< "$output")" = "acme-agent acme-agent {\"kind\":\"acme-agent\",\"session\":\"s1\",\"pid\":$HP}" ] || { echo "$output"; false; }
  # another role is not the coordinator
  holder
  wsm lease claim --pid "$HP" --session s2 --kind widget writer >/dev/null
  [ "$(wsm ls acme --columns=harness)" = acme-agent ]
  # expired: working, its 10 minutes lapsed 3 hours ago; its kind still said
  clock $(( 1792000000 + 600 + 3 * 3600 + 30 ))
  run wsm ls acme
  [ "$output" = $'acme\tok\tacme-agent\texpired 3h ago\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | .lease.state + " " + (.coordinator_kind | tag)')" = 'expired !!null' ]
  # dead: its holder's process gone, as lease holder says
  clock 1792000150
  kill "${PIDS[0]}"; wait "${PIDS[0]}" 2>/dev/null || true
  run wsm lease holder coordinator
  [[ "$output" == *dead* ]]
  run wsm ls acme
  [ "$output" = $'acme\tok\tacme-agent\tdead\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | .lease.state + " " + .lease.last + " " + (.coordinator_holder | tag)')" = "dead $renewed !!null" ]
  # released: free, -
  holder
  claim=$(wsm lease claim --pid "$HP" --session s3 --kind shell coordinator)
  wsm lease release --claim "$claim" coordinator >/dev/null
  run wsm ls acme
  [ "$output" = $'acme\tok\t-\t-\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0].lease | tag')" = '!!null' ]
}

@test "a pid alive with another start time is not the holder: why=reused" {
  holder
  wsm lease claim --pid "$HP" --session s1 coordinator >/dev/null
  sed -i.bak 's/"pstart":"[^"]*"/"pstart":"Thu Jan  1 00:00:00 1970"/' "$L/coordinator.json"
  run wsm lease holder coordinator
  [ "$status" -eq 1 ]
  holder
  run wsm lease claim --pid "$HP" --session s2 coordinator
  [ "$status" -eq 0 ]
  lease_events | grep -q '^lease.expired .*"why":"reused"'
  lease_events | grep -q '^lease.claimed .*"from":"dead"'
}

@test "a stale renewal is taken even while the pid lives (why=ttl); working has its longer TTL" {
  clock 1792000000
  holder; first=$HP
  wsm lease claim --pid "$first" --session s1 --ttl 90s --work-ttl 10m coordinator >/dev/null
  # working: 10 minutes
  clock 1792000500
  holder
  run wsm lease claim --pid "$HP" --session s2 coordinator
  [ "$status" -eq 75 ]
  run wsm lease holder coordinator
  [ "$status" -eq 0 ]
  [[ "$output" == *working* ]]
  clock 1792000601
  run wsm lease holder coordinator
  [ "$status" -eq 1 ]
  [[ "$output" == *expired* ]]
  run wsm lease claim --pid "$HP" --session s2 coordinator
  [ "$status" -eq 0 ]
  lease_events | grep -q '^lease.expired .*"why":"ttl"'
  lease_events | grep -q '^lease.claimed .*"from":"expired","previous":"shell:tester"'
  kill -0 "$first"
}

@test "listening has the short TTL" {
  clock 1792000000
  holder
  wsm lease claim --pid "$HP" --session s1 coordinator >/dev/null
  sed -i.bak 's/"state":"working"/"state":"listening"/' "$L/coordinator.json"
  clock 1792000090
  run wsm lease holder coordinator
  [ "$status" -eq 0 ]
  [[ "$output" == *listening* ]]
  clock 1792000091
  run wsm lease holder coordinator
  [ "$status" -eq 1 ]
}

@test "renew and release with a claim that lost the lease change nothing (renew 1, release 0)" {
  holder
  old=$(wsm lease claim --pid "$HP" --session s1 coordinator)
  kill "$HP"; wait "$HP" 2>/dev/null || true
  holder
  wsm lease claim --pid "$HP" --session s2 coordinator >/dev/null
  before=$(cat "$L/coordinator.json")
  run wsm lease renew --claim "$old" coordinator
  [ "$status" -eq 1 ]
  [[ "$output" == *"no longer the holder's"* ]]
  run wsm lease release --claim "$old" coordinator
  [ "$status" -eq 0 ]
  [ "$(cat "$L/coordinator.json")" = "$before" ]
  not grep -q '^lease.released' < <(lease_events)
}

@test "renew: alive now; --working drops the listener" {
  clock 1792000000
  holder
  c=$(wsm lease claim --pid "$HP" --session s1 coordinator)
  sed -i.bak 's/"state":"working",\(.*\)}$/"state":"listening",\1,"listener":{"pid":1,"pstart":"x"}}/' "$L/coordinator.json"
  grep -q '"listener"' "$L/coordinator.json"
  clock 1792000040
  run wsm lease renew --claim "$c" coordinator
  [ "$status" -eq 0 ]
  grep -q '"state":"listening"' "$L/coordinator.json"
  grep -q '"renewed":"2026-10-14T17:47:20Z"' "$L/coordinator.json"
  run wsm lease renew --working --claim "$c" coordinator
  [ "$status" -eq 0 ]
  grep -q '"state":"working"' "$L/coordinator.json"
  not grep -q '"listener"' "$L/coordinator.json"
  [ "$(lease_events | wc -l | tr -d ' ')" -eq 1 ]
}

@test "release: lease.released with the reason, the cursor kept; the next claim is from=released" {
  holder
  c=$(wsm lease claim --pid "$HP" --session s1 coordinator)
  cursor=$(cat "$L/coordinator.cursor")
  run wsm lease release --claim "$c" --reason session-end coordinator
  [ "$status" -eq 0 ]
  grep -q '"state":"free"' "$L/coordinator.json"
  grep -q '"previous":"shell:tester"' "$L/coordinator.json"
  [ "$(cat "$L/coordinator.cursor")" = "$cursor" ]
  lease_events | grep -qx "lease.released {\"claim\":\"$c\",\"reason\":\"session-end\"}"
  grep '"type":"io.anfs.lease.released"' "$EVF"/*.jsonl | grep -q '"actorrole":"coordinator"'
  run wsm lease holder coordinator
  [ "$status" -eq 1 ]
  [[ "$output" == *free* ]]
  run wsm lease claim --pid "$HP" --session s1 coordinator
  [ "$status" -eq 0 ]
  lease_events | grep -q '^lease.claimed .*"from":"released","previous":"shell:tester"'
  run wsm lease release --claim "$c" --reason nope coordinator
  [ "$status" -eq 64 ]
}

@test "a dispatched run cannot claim: 77, nothing written" {
  holder
  ANFS_RUN=019a1f3c-5d2e-7b41-9c3a-0f4e2d1b7a66 run wsm lease claim --pid "$HP" coordinator
  [ "$status" -eq 77 ]
  [ ! -e "$L/coordinator.json" ]
  [ -z "$(lease_events)" ]
}

@test "usage: a bad role, kind, session, ttl or pid is 64; outside a space 1; no such process 1" {
  holder
  run wsm lease claim --pid "$HP" Coordinator
  [ "$status" -eq 64 ]
  run wsm lease claim --pid "$HP" --kind 'Acme Agent' coordinator
  [ "$status" -eq 64 ]
  run wsm lease claim --pid "$HP" --session 'a b' coordinator
  [ "$status" -eq 64 ]
  run wsm lease claim --pid "$HP" --ttl soon coordinator
  [ "$status" -eq 64 ]
  run wsm lease claim --pid x coordinator
  [ "$status" -eq 64 ]
  run wsm lease renew coordinator
  [ "$status" -eq 64 ]
  cd "$HOME"
  run wsm lease claim --pid "$HP" coordinator
  [ "$status" -eq 1 ]
  cd "$SP"
  run wsm lease claim --pid 999999 coordinator
  [ "$status" -eq 1 ]
}

@test "twenty claims at once on a free lease: one claim in the file, one lease.claimed" {
  holder
  local i
  local -a w=()
  for i in $(seq 20); do
    ( rc=0; wsm lease claim --pid "$HP" --session "s$i" coordinator > "$BATS_TEST_TMPDIR/claim.$i" 2>/dev/null || rc=$?
      echo "$rc" > "$BATS_TEST_TMPDIR/rc.$i" ) &
    w+=($!)
  done
  wait "${w[@]}" || true
  [ "$(cat "$BATS_TEST_TMPDIR"/rc.* | grep -cx 0)" -eq 1 ]
  [ "$(cat "$BATS_TEST_TMPDIR"/rc.* | grep -cx 75)" -eq 19 ]
  winner=$(cat "$BATS_TEST_TMPDIR"/claim.* | grep .)
  grep -q "\"claim\":\"$winner\"" "$L/coordinator.json"
  [ "$(lease_events | grep -c '^lease.claimed')" -eq 1 ]
  [ ! -e "$L/coordinator.lock" ]
}

@test "a stale lock (a dead pid inside) is broken" {
  holder
  mkdir -p "$L/coordinator.lock"
  echo 999999 > "$L/coordinator.lock/pid"
  run wsm lease claim --pid "$HP" coordinator
  [ "$status" -eq 0 ]
  [ ! -e "$L/coordinator.lock" ]
}

@test "ls and holder read only: no event, nothing written; ls shows every lease, --json the rest, the list flags" {
  holder
  wsm lease claim --pid "$HP" --session s1 coordinator >/dev/null
  wsm lease claim --pid "$HP" --session s1 reviewer >/dev/null
  n=$(lease_events | wc -l | tr -d ' ')
  before=$(ls -l "$L")
  run wsm lease ls
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "acme"$'\t'"coordinator"$'\t'"shell:tester"$'\t'"working"$'\t'*$'\t'*"s ago" ]]
  [ "${#lines[@]}" -eq 2 ]
  run wsm lease ls acme --json
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0].pid')" = "$HP" ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0].id')" = acmeroot22 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0].session')" = s1 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0].renewed_ago')" != null ]
  # the list flags
  run wsm lease ls --role='rev*'
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "acme"$'\t'"reviewer"$'\t'* ]]
  run wsm lease ls --session=s1 --sort=-role --columns=role,session
  [ "$output" = $'reviewer\ts1\ncoordinator\ts1' ]
  run wsm lease holder --space acme coordinator --json
  [ "$(printf '%s' "$output" | yq -p json -r '.[0].role + " " + .[0].session + " " + .[0].id')" = "coordinator s1 acmeroot22" ]
  run wsm lease holder --space acme coordinator
  [ "$status" -eq 0 ]
  [[ "$output" == "acme"$'\t'"coordinator"$'\t'"shell:tester"$'\t'"s1"$'\t'"$HP"$'\t'"working"$'\t'* ]]
  [ "$(lease_events | wc -l | tr -d ' ')" -eq "$n" ]
  [ "$(ls -l "$L")" = "$before" ]
}

@test "help says what a lease is and what the cursor is" {
  run wsm lease --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"one process at a time"* ]]
  [[ "$output" == *"claim [options] <role>"* || "$output" == *"claim "* ]]
  run wsm help wait
  [ "$status" -eq 0 ]
  [[ "$output" == *"byte positions in the log, not event"* ]]
}
