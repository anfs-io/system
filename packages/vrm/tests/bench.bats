#!/usr/bin/env bats
# vrm perf list <release> --now (core's lib/anfs/bench.sh; anfs-vez6n, anfs-fzo46): the release's
# benchmark set timed here by hand (its tools' -h, its bench/run's rows), the rows on stdout and
# only they (BENCHMARK SIZE MS: piped, TSV a caller redirects; --header a first line of the keys;
# --json), and on stderr each row beside the history's last release of this host: over +20% warn,
# over +100% fail (exit 1), a change under 10 ms ok whatever its percent, a row with no last one
# new. Nothing written: the history is its release's (the freeze appends it), only read here.
#
# vrm's helper (a temp HOME, every XDG directory inside it; the release acme, its resource in the
# source mine); in core's first commit a package fast, a tool (its -h) and a bench/run that prints
# the test's fake timings, and the history releases/acme/perf.tsv.
# Run: bats packages/vrm/tests/bench.bats </dev/null

load helper
bats_require_minimum_version 1.5.0

HOST=$(uname -s | sed 's/Darwin/mac/; s/Linux/linux/')-$(uname -m)

bench_start() {
  mkdir -p packages/fast/home/.local/bin packages/fast/bench
  printf 'version: 0.1.0\ndescription: "fast: a tool to time"\n' > packages/fast/package.yml
  printf '#!/usr/bin/env bash\necho "fast: a tool to time"\n' > packages/fast/home/.local/bin/fast
  # bench/run: the contract's arguments recorded, the fake rows printed
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" > "$BENCH_T/run.args"\ncat "$BENCH_T/now.tsv"\n' > packages/fast/bench/run
  chmod +x packages/fast/home/.local/bin/fast packages/fast/bench/run
  # the last release's rows of this host: fast list at 100 and 1000 entries, a quick one at 5 ms;
  # an older release, and another host's, never compared with
  printf '%s\n' "$(printf 'release\tdate\thost\tbenchmark\tsize\tms')" \
    "$(printf '0.0.9\t2026-12-01\t%s\tfast list\t100\t10' "$HOST")" \
    "$(printf '0.1.0\t2026-12-10\tother-arm64\tfast list\t100\t1')" \
    "$(printf '0.1.0\t2026-12-10\t%s\tfast list\t100\t100' "$HOST")" \
    "$(printf '0.1.0\t2026-12-10\t%s\tfast list\t1000\t400' "$HOST")" \
    "$(printf '0.1.0\t2026-12-10\t%s\tfast quick\t-\t5' "$HOST")" > releases/acme/perf.tsv
}

setup() {
  vrm_setup
  export BENCH_T="$BATS_TEST_TMPDIR" _BENCH_FIXTURES="$BATS_TEST_TMPDIR/fixtures" ACME_START=bench_start
  acme_release
  P="$HOME/mine/packages/fast"
}

now() { printf '%s\n' "$@" | tr ' ' '\t' | sed 's/_/ /' > "$BENCH_T/now.tsv"; }
bench() { timeout 120 "$VRM" perf list acme --now -r 1 "$@" </dev/null; }
# every line of stdout a row: <benchmark> TAB <size> TAB <ms>
only_rows() { ! grep -vE $'^[^\t]+\t[^\t]+\t[0-9]+$' <<< "$1"; }

@test "--now: stdout the rows only; on stderr each row beside this host's last release, ok; the tool's -h new; bench/run given the contract" {
  now "fast_list 100 110" "fast_list 1000 380" "fast_quick - 5"
  run --separate-stderr bench
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  only_rows "$output" || { echo "$output"; false; }
  [ "$(grep -v '^fast -h' <<< "$output")" = "$(printf 'fast list\t100\t110\nfast list\t1000\t380\nfast quick\t-\t5')" ] || { echo "$output"; false; }
  [[ "$output" =~ ^fast\ -h$'\t'-$'\t'[0-9]+$'\n' ]] || { echo "$output"; false; }
  [[ "$stderr" == *"4 benchmarks against acme 0.1.0 on $HOST: 0 over +100%, 0 over +20%, 1 new; nothing written"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" != *warning* ]]
  [ "$(cat "$BENCH_T/run.args")" = "-r 1 -d $BENCH_T/fixtures/fast" ]
  # a package named: its set alone, the same rows
  run --separate-stderr bench "$P"
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [[ "$output" == *$'fast list\t1000\t380'* ]]
}

@test "--now: over +20% warns (exit 0); over +100% fails (exit 1); under the floor (10 ms) is ok whatever its percent; stdout the rows either way" {
  now "fast_list 100 130" "fast_list 1000 400" "fast_quick - 12"
  run --separate-stderr bench
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  only_rows "$output"
  [[ "$stderr" == *"warning: warn fast list 100: 130 ms, 100 ms at the last (+30%)"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" != *"fast quick"* ]]
  [[ "$stderr" == *"0 over +100%, 1 over +20%, 1 new"* ]]
  now "fast_list 100 130" "fast_list 1000 900" "fast_quick - 5"
  run --separate-stderr bench
  [ "$status" -eq 1 ]
  only_rows "$output" || { echo "$output"; false; }
  [[ "$output" == *$'fast list\t1000\t900'* ]]
  [[ "$stderr" == *"fail fast list 1000: 900 ms, 400 ms at the last (+125%)"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" == *"warn fast list 100: 130 ms, 100 ms at the last (+30%)"* ]]
}

@test "--now: the resource's perf thresholds; --json the list's keys; --sizes given to bench/run" {
  printf 'perf: {warn: 50}\n' >> "$HOME/mine/releases/acme/release.yml"
  now "fast_list 100 130"
  _ANFS_TABLE= run --separate-stderr bench --sizes 100 --json
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [ "$(jq -r '.[] | select(.benchmark == "fast list") | [.size, .ms] | join(" ")' <<< "$output")" = "100 130" ]
  [ "$(jq -r '.[0] | keys | join(",")' <<< "$output")" = "benchmark,ms,size" ]
  [ "$(cat "$BENCH_T/run.args")" = "-r 1 -d $BENCH_T/fixtures/fast -s 100" ]
  [[ "$stderr" != *warning* ]] || { echo "$stderr"; false; }
  [[ "$stderr" == *"0 over +100%, 0 over +50%"* ]] || { echo "$stderr"; false; }
}

@test "--now: --header piped, a first line of the keys; none in --json; a package without --now is refused" {
  now "fast_list 100 100"
  _ANFS_TABLE= run --separate-stderr bench --header
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [ "$(head -1 <<< "$output")" = "$(printf 'benchmark\tsize\tms')" ]
  only_rows "$(tail -n +2 <<< "$output")"
  [ "$(grep -c . <<< "$output")" = 3 ]
  _ANFS_TABLE= run --separate-stderr bench --header --json
  jq -e 'length == 2' <<< "$output" >/dev/null || { echo "$output"; false; }
  run vrm perf list acme "$P"
  [ "$status" -eq 64 ] || { echo "$status $output"; false; }
  [[ "$output" == *"--now"* ]]
}

@test "--now: the caller redirects: >> appends the rows, the lines before untouched" {
  now "fast_list 100 100" "fast_quick - 5"
  printf '%s\n' "# a history's note" "$(printf 'benchmark\tsize\tms')" "$(printf 'fast list\t100\t90')" > "$BENCH_T/h.tsv"
  before=$(cat "$BENCH_T/h.tsv")
  bench >> "$BENCH_T/h.tsv" 2>/dev/null
  bench >> "$BENCH_T/h.tsv" 2>/dev/null
  [ "$(head -n 3 "$BENCH_T/h.tsv")" = "$before" ]
  [ "$(grep -c . "$BENCH_T/h.tsv")" = 9 ]
  only_rows "$(tail -n +3 "$BENCH_T/h.tsv")" || { cat "$BENCH_T/h.tsv"; false; }
  [ "$(grep -c $'^fast quick\t-\t5$' "$BENCH_T/h.tsv")" = 2 ]
}

@test "--now: no history of this host: every row new, nothing to fail; the history never written" {
  rm "$HOME/mine/releases/acme/perf.tsv"
  now "fast_list 100 900"
  run --separate-stderr bench
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  only_rows "$output"
  [[ "$output" == *$'fast list\t100\t900'* ]] || { echo "$output"; false; }
  [[ "$stderr" == *"no release of $HOST in its history"* ]] || { echo "$stderr"; false; }
  [[ "$stderr" == *"against no release"*"2 new"* ]] || { echo "$stderr"; false; }
  [ ! -e "$HOME/mine/releases/acme/perf.tsv" ]
  # nothing in the source but the history the test took away
  [ "$(git -C "$HOME/mine" status --porcelain)" = " D releases/acme/perf.tsv" ] || { git -C "$HOME/mine" status --porcelain; false; }
}

@test "--now: a package's bench/run that fails is said on stderr, the rows it printed kept; a malformed row dropped" {
  printf '#!/usr/bin/env bash\nprintf "fast list\\t100\\t50\\nnot a row\\n"\necho "it broke" >&2\nexit 3\n' > "$P/bench/run"
  run --separate-stderr bench
  [ "$status" -eq 0 ] || { echo "$output$stderr"; false; }
  [[ "$stderr" == *"bench/run exits 3: it broke"* ]] || { echo "$stderr"; false; }
  only_rows "$output" || { echo "$output"; false; }
  [[ "$output" == *$'fast list\t100\t50'* ]]
  [[ "$output$stderr" != *"not a row"* ]]
}
