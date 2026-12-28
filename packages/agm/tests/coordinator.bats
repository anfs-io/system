#!/usr/bin/env bats
# agm coordinator claim, show and release (lib/anfs/tools/agm/coordinator.sh on lib/anfs/lease.sh; wsm lease until
# anfs-5biq8): a space's coordinator held by one session at a time; liveness by pid, start time and
# TTL; the lease.* events; the lock; and wsm ls's HARNESS and LEASE, which read the lease. Holders
# are `sleep` processes the test starts; time is the fake clock (_ANFS_TEST=1, _ANFS_LEASE_NOW=@file)
# where a TTL matters. The spaces are wsm's (the worktree's wsm, installed from a test source: its
# helper.bash); agm and wsm run from this checkout (listen.bash's agm_setup). PATH is a bin of links
# (bash, yq, wsm) and the system's directories, nothing else: no ppm, no session host, no harness.
# Run: bats packages/agm/tests/coordinator.bats

load listen   # agm_setup: agm and wsm from this checkout, the bin first on PATH

UUID7='^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'

setup() {
  agm_setup
  mksource acme >/dev/null
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  export ANFS_EVENT_LOG=on
  SP="$(sp acme)"
  L="$XDG_STATE_HOME/anfs/leases/acmeroot22"
  EVF="$XDG_STATE_HOME/anfs/events/acmeroot22"
  CLOCK="$BATS_TEST_TMPDIR/clock"
  PIDS=()
  cd "$SP"
}

teardown() {
  local p
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
  chmod -R u+w "$XDG_STATE_HOME" 2>/dev/null || true
}

# holder (its pid into HP) and clock <epoch>: listen.bash's
# The lease events, one "<type> <data>" line each
lease_events() { cat "$EVF"/*.jsonl 2>/dev/null | grep '"type":"io.anfs.lease.' | sed 's/.*"type":"io.anfs.\([^"]*\)".*"data":\(.*\)}$/\1 \2/'; }
mode() { stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"; }

@test "the first take: a UUIDv7, lease.claimed from=free, subject coordinator (no actorrole, no actorspace), the cursor at the ends; 0700 and 0600" {
  holder
  run agm coordinator claim --pid "$HP" --session s1
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" =~ $UUID7 ]]
  claim="$output"
  grep -q "\"claim\":\"$claim\"" "$L/coordinator.json"
  grep -q '"state":"working"' "$L/coordinator.json"
  not grep -q '"role"' "$L/coordinator.json"
  [ "$(mode "$XDG_STATE_HOME/anfs/leases")" = 700 ]
  [ "$(mode "$L")" = 700 ]
  [ "$(mode "$L/coordinator.json")" = 600 ]
  [ "$(mode "$L/coordinator.cursor")" = 600 ]
  run lease_events
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == "lease.claimed {\"claim\":\"$claim\",\"kind\":\"shell\",\"session\":\"s1\",\"pid\":\"$HP\",\"from\":\"free\"}" ]] || { echo "${lines[0]}"; false; }
  grep '"type":"io.anfs.lease.claimed"' "$EVF"/*.jsonl | grep -q '"subject":"coordinator".*"actor":"shell:tester","spacepath":"acme"'
  # the cursor is where the log ended before the claim's own event
  grep -q '"files":{"acmeroot22/' "$L/coordinator.cursor" || grep -q '"files":{}' "$L/coordinator.cursor"
}

@test "the session's default: agm:<ANFS_AGM_SESSION_NAME> in an agm session, else pid:<pid>" {
  holder
  ANFS_AGM_SESSION_NAME=acmeroot22-k3f9 agm coordinator claim --pid "$HP" >/dev/null
  grep -q '"session":"agm:acmeroot22-k3f9"' "$L/coordinator.json"
  agm coordinator release --claim "$(yq -p json -r .claim "$L/coordinator.json")" >/dev/null
  agm coordinator claim --pid "$HP" >/dev/null
  grep -q "\"session\":\"pid:$HP\"" "$L/coordinator.json"
}

@test "a live lease held by another is not taken: 75, the holder on stderr, no event" {
  holder; first=$HP
  agm coordinator claim --pid "$first" --session s1 >/dev/null
  before=$(cat "$L/coordinator.json")
  holder
  run agm coordinator claim --pid "$HP" --session s2
  [ "$status" -eq 75 ]
  [[ "$output" == *"acme's coordinator is held by shell:tester (session s1, pid $first, working"* ]] || { echo "$output"; false; }
  [ "$(cat "$L/coordinator.json")" = "$before" ]
  [ "$(lease_events | wc -l | tr -d ' ')" -eq 1 ]
}

@test "the same holder taking again renews: the same id, no event" {
  clock 1792000000
  holder
  a=$(agm coordinator claim --pid "$HP" --session s1)
  r1=$(sed 's/.*"renewed":"\([^"]*\)".*/\1/' "$L/coordinator.json")
  clock 1792000050
  b=$(agm coordinator claim --pid "$HP" --session s1)
  [ "$a" = "$b" ]
  r2=$(sed 's/.*"renewed":"\([^"]*\)".*/\1/' "$L/coordinator.json")
  [ "$r1" != "$r2" ]
  [ "$(lease_events | wc -l | tr -d ' ')" -eq 1 ]
}

@test "a dead holder's lease is taken: lease.expired why=dead, then lease.claimed from=dead previous" {
  holder
  old=$(agm coordinator claim --pid "$HP" --session s1)
  kill "$HP"; wait "$HP" 2>/dev/null || true
  run agm coordinator show
  [ "$status" -eq 1 ]
  [[ "$output" == *dead* ]]
  holder
  run agm coordinator claim --pid "$HP" --session s2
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
  _ANFS_TABLE=aligned run wsm ls acme
  [[ "${lines[0]}" == "SPACE"*"STATE"*"HARNESS"*"LEASE"*"NEXT" ]] || { echo "$output"; false; }
  # live: its kind, and its last renewal
  clock 1792000000
  holder
  claim=$(agm coordinator claim --pid "$HP" --session s1 --kind acme-agent --ttl 90s --work-ttl 10m)
  renewed=$(yq -p json -r .renewed "$L/coordinator.json")
  clock 1792000150
  run wsm ls acme
  [ "$output" = $'acme\tok\tacme-agent\tlive, 2m ago\t-' ] || { echo "$output"; false; }
  run wsm ls acme --json
  [ "$(yq -p json -r '.[0].lease | to_json(0)' <<< "$output")" = "{\"state\":\"live\",\"last\":\"$renewed\",\"kind\":\"acme-agent\"}" ] || { echo "$output"; false; }
  # coordinator_kind and coordinator_holder: the live holder
  [ "$(yq -p json -r '.[0] | .harness + " " + .coordinator_kind + " " + (.coordinator_holder | to_json(0))' <<< "$output")" = "acme-agent acme-agent {\"kind\":\"acme-agent\",\"session\":\"s1\",\"pid\":$HP}" ] || { echo "$output"; false; }
  # expired: working, its 10 minutes lapsed 3 hours ago; its kind still said
  clock $(( 1792000000 + 600 + 3 * 3600 + 30 ))
  run wsm ls acme
  [ "$output" = $'acme\tok\tacme-agent\texpired 3h ago\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | .lease.state + " " + (.coordinator_kind | tag)')" = 'expired !!null' ]
  # dead: its holder's process gone, as coordinator show says
  clock 1792000150
  kill "${PIDS[0]}"; wait "${PIDS[0]}" 2>/dev/null || true
  run agm coordinator show
  [[ "$output" == *dead* ]]
  run wsm ls acme
  [ "$output" = $'acme\tok\tacme-agent\tdead\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | .lease.state + " " + .lease.last + " " + (.coordinator_holder | tag)')" = "dead $renewed !!null" ]
  # released: free, -
  holder
  claim=$(agm coordinator claim --pid "$HP" --session s3 --kind shell)
  agm coordinator release --claim "$claim" >/dev/null
  run wsm ls acme
  [ "$output" = $'acme\tok\t-\t-\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0].lease | tag')" = '!!null' ]
}

@test "a pid alive with another start time is not the holder: why=reused" {
  holder
  agm coordinator claim --pid "$HP" --session s1 >/dev/null
  sed -i.bak 's/"pstart":"[^"]*"/"pstart":"Thu Jan  1 00:00:00 1970"/' "$L/coordinator.json"
  run agm coordinator show
  [ "$status" -eq 1 ]
  holder
  run agm coordinator claim --pid "$HP" --session s2
  [ "$status" -eq 0 ]
  lease_events | grep -q '^lease.expired .*"why":"reused"'
  lease_events | grep -q '^lease.claimed .*"from":"dead"'
}

@test "a stale renewal is taken even while the pid lives (why=ttl); working has its longer TTL" {
  clock 1792000000
  holder; first=$HP
  agm coordinator claim --pid "$first" --session s1 --ttl 90s --work-ttl 10m >/dev/null
  # working: 10 minutes
  clock 1792000500
  holder
  run agm coordinator claim --pid "$HP" --session s2
  [ "$status" -eq 75 ]
  run agm coordinator show
  [ "$status" -eq 0 ]
  [[ "$output" == *working* ]]
  clock 1792000601
  run agm coordinator show
  [ "$status" -eq 1 ]
  [[ "$output" == *expired* ]]
  run agm coordinator claim --pid "$HP" --session s2
  [ "$status" -eq 0 ]
  lease_events | grep -q '^lease.expired .*"why":"ttl"'
  lease_events | grep -q '^lease.claimed .*"from":"expired","previous":"shell:tester"'
  kill -0 "$first"
}

@test "listening has the short TTL" {
  clock 1792000000
  holder
  agm coordinator claim --pid "$HP" --session s1 >/dev/null
  sed -i.bak 's/"state":"working"/"state":"listening"/' "$L/coordinator.json"
  clock 1792000090
  run agm coordinator show
  [ "$status" -eq 0 ]
  [[ "$output" == *listening* ]]
  clock 1792000091
  run agm coordinator show
  [ "$status" -eq 1 ]
}

@test "release with a claim that lost the lease changes nothing (0)" {
  holder
  old=$(agm coordinator claim --pid "$HP" --session s1)
  kill "$HP"; wait "$HP" 2>/dev/null || true
  holder
  agm coordinator claim --pid "$HP" --session s2 >/dev/null
  before=$(cat "$L/coordinator.json")
  run agm coordinator release --claim "$old"
  [ "$status" -eq 0 ]
  [ "$(cat "$L/coordinator.json")" = "$before" ]
  not grep -q '^lease.released' < <(lease_events)
}

@test "release: lease.released with the reason, the cursor kept; the next take is from=released" {
  holder
  c=$(agm coordinator claim --pid "$HP" --session s1)
  cursor=$(cat "$L/coordinator.cursor")
  run agm coordinator release --claim "$c" --reason session-end
  [ "$status" -eq 0 ]
  grep -q '"state":"free"' "$L/coordinator.json"
  grep -q '"previous":"shell:tester"' "$L/coordinator.json"
  [ "$(cat "$L/coordinator.cursor")" = "$cursor" ]
  lease_events | grep -qx "lease.released {\"claim\":\"$c\",\"reason\":\"session-end\"}"
  grep '"type":"io.anfs.lease.released"' "$EVF"/*.jsonl | grep -q '"subject":"coordinator".*"actor":'
  not grep -q actorrole "$EVF"/*.jsonl
  run agm coordinator show
  [ "$status" -eq 1 ]
  [[ "$output" == *free* ]]
  run agm coordinator claim --pid "$HP" --session s1
  [ "$status" -eq 0 ]
  lease_events | grep -q '^lease.claimed .*"from":"released","previous":"shell:tester"'
  run agm coordinator release --claim "$c" --reason nope
  [ "$status" -eq 64 ]
}

@test "release without --claim: this session's lease released; another session's refused, naming the holder; none held is 0" {
  holder
  ANFS_AGM_SESSION_NAME=acmeroot22-k3f9 agm coordinator claim --pid "$HP" >/dev/null
  run agm coordinator release --session s2
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme's coordinator is shell:tester (session agm:acmeroot22-k3f9, pid $HP), not this session (s2)"* ]] || { echo "$output"; false; }
  grep -q '"state":"working"' "$L/coordinator.json"
  ANFS_AGM_SESSION_NAME=acmeroot22-k3f9 run agm coordinator release
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q '"state":"free"' "$L/coordinator.json"
  lease_events | grep -q '^lease.released .*"reason":"explicit"'
  run agm coordinator release
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme has no coordinator now (free)"* ]] || { echo "$output"; false; }
}

@test "show: a detail view of the space's coordinator (here, or by its path); 0 live, 1 not; --json" {
  clock 1792000000
  holder
  c=$(agm coordinator claim --pid "$HP" --session s1 --kind acme-agent)
  run agm coordinator show
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme"* && "$output" == *"shell:tester"* && "$output" == *working* && "$output" == *"$c"* ]] || { echo "$output"; false; }
  cd "$HOME"
  run agm --json coordinator show acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(yq -p json -r '[.space, .coordinator, .status, .holder_session, .pid, .kind, .claim, .space_id] | join(" ")' <<< "$output")" = "acme shell:tester working s1 $HP acme-agent $c acmeroot22" ] || { echo "$output"; false; }
  run agm coordinator show nowhere
  [ "$status" -eq 1 ]
}

@test "a dispatched run cannot take it: 77, nothing written" {
  holder
  ANFS_RUN=019a1f3c-5d2e-7b41-9c3a-0f4e2d1b7a66 run agm coordinator claim --pid "$HP"
  [ "$status" -eq 77 ]
  [ ! -e "$L/coordinator.json" ]
  [ -z "$(lease_events)" ]
}

@test "usage: a bad kind, session, ttl or pid is 64; outside a space 1; no such process 1" {
  holder
  run agm coordinator claim --pid "$HP" --kind 'Acme Agent'
  [ "$status" -eq 64 ]
  run agm coordinator claim --pid "$HP" --session 'a b'
  [ "$status" -eq 64 ]
  run agm coordinator claim --pid "$HP" --ttl soon
  [ "$status" -eq 64 ]
  run agm coordinator claim --pid x
  [ "$status" -eq 64 ]
  run agm coordinator release --claim nope
  [ "$status" -eq 64 ]
  cd "$HOME"
  run agm coordinator claim --pid "$HP"
  [ "$status" -eq 1 ]
  cd "$SP"
  run agm coordinator claim --pid 999999
  [ "$status" -eq 1 ]
}

@test "twenty takes at once on a free lease: one claim in the file, one lease.claimed" {
  holder
  local i
  local -a w=()
  for i in $(seq 20); do
    ( rc=0; "$AGM" coordinator claim --pid "$HP" --session "s$i" > "$BATS_TEST_TMPDIR/claim.$i" 2>/dev/null || rc=$?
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
  run agm coordinator claim --pid "$HP"
  [ "$status" -eq 0 ]
  [ ! -e "$L/coordinator.lock" ]
}

@test "show reads only: no event, nothing written" {
  holder
  agm coordinator claim --pid "$HP" --session s1 >/dev/null
  n=$(lease_events | wc -l | tr -d ' ')
  before=$(ls -l "$L")
  run agm coordinator show
  [ "$status" -eq 0 ]
  run agm coordinator show acme
  [ "$status" -eq 0 ]
  [ "$(lease_events | wc -l | tr -d ' ')" -eq "$n" ]
  [ "$(ls -l "$L")" = "$before" ]
}

@test "help: the coordinator topic says what a lease is; coordinator claim, release and show are there; session's are gone" {
  run agm help coordinators
  [ "$status" -eq 0 ]
  [[ "$output" == *"lease"* ]]
  run agm coordinator claim --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Prints the claim id"* && "$output" == *"--work-ttl"* ]]
  run agm coordinator release --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Never ends the session"* ]]
  run agm coordinator show --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"its lease"* ]]
  run agm session claim --pid "$$"
  [ "$status" -eq 64 ]
  run agm session release
  [ "$status" -eq 64 ]
}
