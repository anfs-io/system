#!/usr/bin/env bats
# wsm listen's idle CPU: a waiting listener, its renewals included, and one whose every renewal
# fails. The real tick and the real clock. Apart from listen.bats so the two run side by side;
# tagged slow (tests/all leaves them out unless --slow, or a --changed run's change touches what
# slow-when says) and timing (left out under anfsd). listen.bash: the space, holders, listeners.
# slow-when: packages/wsm/home/.local/bin/wsm packages/anfs/home/.local/lib/anfs/lease.sh packages/anfs/home/.local/lib/anfs/events.sh packages/wsm/tests/listen.bash
# Run: bats packages/wsm/tests/listen-idle.bats

load listen

setup() { listen_setup; }
teardown() { listen_teardown; }

# The CPU a listener uses waiting 5 s, its children (ps, perl) included, in ms: a wrapper starts
# it, stops it after <n> s and prints `times` (its second line: the reaped children); run for 2 s
# and for 7 s, the difference is 5 s of waiting, without the start and the end. <setup> runs in
# the background beside each (a chmod, say)
_cpu_run() {
  local secs="$1" setup="$2"
  shift 2
  [[ -z "$setup" ]] || ( eval "$setup" ) 3>&- &
  WSM="$WSM" bash -c 's=$1; shift; "$WSM" listen "$@" >/dev/null 2>&1 & p=$!; sleep "$s"; kill -TERM $p || exit 9; wait $p; times' _ "$secs" "$@" > "$T/times" || return 1
  sed -n 2p "$T/times" | awk '{ n = 0; for (i = 1; i <= 2; i++) { split($i, a, /m|s/); n += a[1] * 60 + a[2] } printf "%d\n", n * 1000 }'
}
cpu_5s() {
  local setup="$1" a b
  shift
  a=$(_cpu_run 2 "$setup" "$@") || return 1
  chmod -R u+w "$L"
  b=$(_cpu_run 7 "$setup" "$@") || return 1
  echo $(( b - a ))
}

# bats test_tags=slow,timing
@test "idle CPU of a waiting listener under 0.1 s in 5 s, renewals included (every 5 s: denser than the real 30 s)" {
  claim --ttl 15s
  ms=$(cpu_5s "" --claim "$C" coordinator)
  echo "cpu: ${ms} ms" >&3
  (( ms < 100 ))
  grep -q '"state":"working"' "$L/coordinator.json"
}

# bats test_tags=slow,timing
@test "idle CPU while every renewal fails, under 0.1 s in 5 s" {
  claim --ttl 3s
  # the lease's directory read-only once it listens: its first renewal (1 s) fails in both runs,
  # the next is 30 s later (a listener not started by then cannot listen: the kill fails the test)
  ms=$(cpu_5s 'sleep 0.6; chmod 500 "$L"' --claim "$C" coordinator)
  echo "cpu: ${ms} ms" >&3
  (( ms < 100 ))
}
