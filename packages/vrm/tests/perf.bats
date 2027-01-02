#!/usr/bin/env bats
# vrm's performance history (anfs-vez6n): releases/<name>/perf.tsv beside the resource, `vrm perf list`
# reading it, the gate's perf step (perf: in the resource) timing the benchmark set of the part
# that holds it (core's lib/anfs/bench.sh) and comparing with the last release's rows of this
# host: over +20% warns, over +100% stops the release unless --perf-why says why it goes on; the
# freeze's perf step appending the gate's rows, never rewriting one; the notes and the record
# with the table. The timings are fake: core's package fast has a bench/run that prints the
# test's rows (and counts its calls), and no tools (no -h rows).
# Run: bats packages/vrm/tests/perf.bats </dev/null

load helper

HOST=$(uname -s | sed 's/Darwin/mac/; s/Linux/linux/')-$(uname -m)

# core's fast package (a bench/run of fake timings) and the history, in core's first commit
perf_start() {
  mkdir -p packages/fast/bench
  printf 'version: 0.2.0-dev.1\ndescription: "fast: timed"\n' > packages/fast/package.yml
  printf '#!/usr/bin/env bash\necho run >> "$PERF_T/calls"\necho "fast: timing" >&2\ncat "$PERF_T/now.tsv"\n' > packages/fast/bench/run
  chmod +x packages/fast/bench/run
  printf '%s\n' "# baseline: the rows before any release ran the step" \
    "$(printf 'release\tdate\thost\tbenchmark\tsize\tms')" \
    "$(printf '0.0.9\t2026-12-01\tother-arm64\tfast list\t100\t10')" \
    "$(printf '0.1.0\t2026-12-10\t%s\tfast list\t100\t100' "$HOST")" \
    "$(printf '0.1.0\t2026-12-10\t%s\tfast lint\t100\t1000' "$HOST")" > releases/acme/perf.tsv
}

setup() {
  vrm_setup
  sums_server
  export PERF_T="$BATS_TEST_TMPDIR" _BENCH_FIXTURES="$BATS_TEST_TMPDIR/fixtures" ACME_START=perf_start
  acme_release 'perf: {}\n'
  HIST="$HOME/mine/releases/acme/perf.tsv"
  export ANFS_VRM_WAIT_TIMEOUT=5 ANFS_VRM_WAIT_INTERVAL=1
}
teardown() { sums_server_stop; }

# The fake timings bench/run prints: "<benchmark>=<ms>" words, each at size 100
now() {
  local w
  for w in "$@"; do printf '%s\t100\t%s\n' "${w%=*}" "${w#*=}"; done | sed 's/_/ /' > "$PERF_T/now.tsv"
}
calls() { grep -c . "$PERF_T/calls" 2>/dev/null || echo 0; }

@test "perf: the history's rows, header and notes left out; --last the last release's; --host one host's" {
  run vrm perf list acme
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" = 3 ] || { echo "$output"; false; }
  [[ "$output" != *baseline* && "$output" != *benchmark* ]]
  run vrm perf list acme --last --json
  [ "$(jq -r 'map("\(.release) \(.benchmark) \(.ms)") | join(",")' <<< "$output")" = "0.1.0 fast list 100,0.1.0 fast lint 1000" ]
  run vrm perf list acme --last --host other-arm64 --json
  [ "$(jq -r 'map("\(.release) \(.host) \(.ms)") | join(",")' <<< "$output")" = "0.0.9 other-arm64 10" ]
  run vrm perf list acme --last --host nowhere-x
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "perf: is checked (warn, fail, floor: numbers)" {
  printf 'perf: {warn: high}\n' >> "$HOME/mine/releases/acme/release.yml"
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"perf: is {warn: <percent>, fail: <percent>, floor: <ms>}"* ]]
}

@test "gate: over +20% warns, the release goes on; -n says it would time, and times nothing" {
  now fast_list=130 fast_lint=1010
  vrm cut acme
  run vrm gate acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would time"*"perf"*"warn +20%, fail +100%"* ]] || { echo "$output"; false; }
  [ "$(calls)" = 0 ]
  run vrm gate acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"fast list 100"$'\t'"perf"$'\t'"warn"$'\t'"130 ms, 100 ms at the last (+30%)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"perf"$'\t'"warn"$'\t'"warned: 2 benchmarks on $HOST against 0.1.0: 0 over +100%, 1 over +20%, 0 new"* ]]
  # the set's rows only (what it says is on stderr), kept for the freeze to append
  [ "$(jq -r '.perf.rows' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "$(printf 'fast list\t100\t130\nfast lint\t100\t1010')" ]
  [[ "$(cat "$HIST")" != *"0.2.0"* ]]
  run vrm status acme --json
  [ "$(jq -r '.[] | select(.step == "perf") | "\(.stage) \(.part) \(.outcome)"' <<< "$output")" = "gate core warned" ]
  run vrm freeze acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"core"*"pending"*"perf"* ]]
}

@test "gate: over +100% stops the release, and freeze with it; --perf-why goes on past it with the kept timings; --perf-again times again" {
  now fast_list=250 fast_lint=1000
  vrm cut acme
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"fast list 100"$'\t'"perf"$'\t'"fail"$'\t'"250 ms, 100 ms at the last (+150%)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"perf stopped the release: 1 benchmarks over +100%"* ]]
  [[ "$output" == *"--perf-why"* ]]
  [ "$(calls)" = 1 ]
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"the gate's perf has not passed (failed: --perf-why to go on past it)"* ]] || { echo "$output"; false; }
  [ -z "$(git -C "$HOME/mine" log --format=%s v0.1.0..main | grep '^release')" ]
  # the person goes on past it, saying why: the cut's timings compared again, not timed again
  run vrm gate acme --perf-why "the index's first build: once"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"the cut's timings"* ]]
  [[ "$output" == *"perf"$'\t'"warn"$'\t'"waived: "*"gone on past: the index's first build: once"* ]]
  [ "$(calls)" = 1 ]
  [ "$(jq -r '.perf | "\(.outcome) \(.why)"' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "waived the index's first build: once" ]
  # timed again: the fix shows, and it passes
  now fast_list=100 fast_lint=990
  run vrm gate acme --perf-again
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"perf"$'\t'"ok"$'\t'"ok: "* ]]
  [ "$(calls)" = 2 ]
}

@test "freeze: the gate's rows appended to the history in core, never a row rewritten; the notes and the record have the table" {
  now fast_list=105 fast_lint=1000 fast_new=7
  before=$(cat "$HIST")
  publish_sums v0.2.0
  vrm cut acme
  notes_write
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"core"*"perf"*"releases/acme/perf.tsv: 3 rows of 0.2.0 on $HOST"* ]] || { echo "$output"; false; }
  tagged=$(in_remote core v0.2.0 releases/acme/perf.tsv)
  # every line before is there, as it was, first; then the release's rows
  [ "$(head -n "$(grep -c '' <<< "$before")" <<< "$tagged")" = "$before" ]
  [ "$(tail -n 3 <<< "$tagged" | cut -f1,3- | tr '\t' ' ' | tr '\n' '|')" = "0.2.0 $HOST fast list 100 105|0.2.0 $HOST fast lint 100 1000|0.2.0 $HOST fast new 100 7|" ]
  [ "$(tail -n 1 <<< "$tagged" | cut -f2)" = 2026-12-15 ]
  [ "$(git -C "$HOME/mine" log --format=%s v0.1.0..v0.2.0 | grep -c '^release acme 0.2.0: perf$')" = 1 ]
  notes=$(in_remote core v0.2.0 docs/releases/0-2.md)
  [[ "$notes" == *"## Performance"*"timed on $HOST against 0.1.0: ok"* ]] || { echo "$notes"; false; }
  [[ "$notes" == *"| fast list | 100 | 105 | 100 | +5% | ok |"* ]]
  [[ "$notes" == *"| fast new | 100 | 7 | - | - | new |"* ]]
  # vrm perf list: the new release is the last
  run vrm perf list acme --last --host "$HOST" --json
  [ "$(jq -r 'map(.release) | unique | join(",")' <<< "$output")" = 0.2.0 ]
  run vrm record acme
  [ "$status" -eq 0 ]
  grep -q '^## Performance' "$(relrec acme-0-2-0.md)"
  grep -q '| fast lint | 100 | 1000 | 1000 | +0% | ok |' "$(relrec acme-0-2-0.md)"
  grep -q '| gate | core | perf | ok |' "$(relrec acme-0-2-0.md)"
}
