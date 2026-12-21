#!/usr/bin/env bats
# packages/anfs/tests/all, the runner: the order it starts files in (their last times, from the
# times file in XDG_CACHE_HOME, longest first; a file with no time first, largest first), the
# times file it writes (merged, a file gone dropped), the per-test timeout it sets, --rerun, the
# timing and slow tags, --changed, the lock a full run takes, the history (jsonl, the months it
# keeps) and the slowest files. A copy of the runner in a fake repo of stub
# suites, one at a time (-j 1); BATS is a stub that logs the file and the options it was given
# (a file that says FLAKY fails its first time, BROKEN every time), except for the timeout, which
# the real bats runs on a test that hangs. A temp HOME, XDG_CACHE_HOME and XDG_STATE_HOME.
# Run: bats packages/anfs/tests/runner.bats </dev/null

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  SRC="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state"
  unset ANFS_TESTS_PMM_PCM
  REPO="$T/repo"
  mkdir -p "$HOME" "$REPO/packages/anfs/tests" "$REPO/packages/anfs/home/.local/lib" "$REPO/packages/a/tests" \
    "$REPO/packages/b/tests"
  cp "$SRC/packages/anfs/tests/all" "$SRC/packages/anfs/tests/affected" "$REPO/packages/anfs/tests/"
  ln -s "$SRC/packages/anfs/home/.local/lib/anfs" "$REPO/packages/anfs/home/.local/lib/anfs"
  # sizes: x the largest, then y, then z
  printf '%3000s\n' > "$REPO/packages/a/tests/x.bats"
  printf '%2000s\n' > "$REPO/packages/a/tests/y.bats"
  printf '%1000s\n' > "$REPO/packages/a/tests/z.bats"
  printf '%10s\n' > "$REPO/packages/b/tests/w.bats"
  cat > "$T/bats" <<'STUB'
#!/bin/sh
case "$1" in --version) echo "Bats ${STUB_VERSION:-1.14.0}"; exit 0 ;; --help) exit 0 ;; esac
for f; do :; done
echo "${f#"$REPO"/}" >> "$T/order"
echo "$*" > "$T/args"
echo "$BATS_TEST_TIMEOUT" > "$T/timeout"
if grep -q FLAKY "$f" && [ ! -e "$f.ran" ]; then : > "$f.ran"; printf '1..1\nnot ok 1 t\n'; exit 1; fi
if grep -q BROKEN "$f"; then printf '1..1\nnot ok 1 t\n'; exit 1; fi
printf '1..1\nok 1 t\n'
STUB
  chmod +x "$T/bats"
  export T REPO BATS="$T/bats"
  TIMES="$XDG_CACHE_HOME/anfs/test-times"
  HIST="$XDG_STATE_HOME/anfs/tests/$(date -u +%Y-%m).jsonl"
  LOCK="$XDG_CACHE_HOME/anfs/tests.lock"
}

# the runner, one file at a time; BATS_TEST_TIMEOUT only as TO says (never unset in the test's own
# shell: bats ends the test's watchdog only when it is set)
all() {
  run --separate-stderr env -u BATS_TEST_TIMEOUT ${TO:+BATS_TEST_TIMEOUT=$TO} \
    "$REPO/packages/anfs/tests/all" -j 1 "$@" </dev/null
  # the summary line (N passed, ...) into SUM, the line before it into PRE
  local k
  SUM="" PRE=""
  for (( k = 0; k < ${#lines[@]}; k++ )); do
    [[ "${lines[k]}" =~ ^[0-9]+\ passed,\  ]] || continue
    SUM="${lines[k]}"; (( k == 0 )) || PRE="${lines[k-1]}"
  done
}

@test "no times file: largest first; every file's time written, from the repo's root" {
  all
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(cat "$T/order")" = "packages/a/tests/x.bats
packages/a/tests/y.bats
packages/a/tests/z.bats
packages/b/tests/w.bats" ]
  [ "$(cut -d' ' -f2 "$TIMES")" = "$(printf '%s\n' packages/a/tests/{x,y,z}.bats packages/b/tests/w.bats)" ]
  not grep -vE '^[0-9]+ packages/' "$TIMES"
  [ "${SUM%%,*}" = "4 passed" ]
}

@test "times: the longest first; a file with no time before them, largest first" {
  mkdir -p "${TIMES%/*}"
  printf '%s\n' '1 packages/a/tests/x.bats' '5 packages/a/tests/y.bats' '9 packages/b/tests/w.bats' > "$TIMES"
  printf '%500s\n' > "$REPO/packages/a/tests/v.bats"
  all
  [ "$status" -eq 0 ]
  [ "$(cat "$T/order")" = "packages/a/tests/z.bats
packages/a/tests/v.bats
packages/b/tests/w.bats
packages/a/tests/y.bats
packages/a/tests/x.bats" ]
}

@test "the times file: this run's times over the old, a file not run keeps its time, a file gone is dropped, a bad line skipped" {
  mkdir -p "${TIMES%/*}"
  printf '%s\n' '7 packages/a/tests/x.bats' '9 packages/b/tests/w.bats' '3 packages/gone/tests/q.bats' 'junk' > "$TIMES"
  all a
  [ "$status" -eq 0 ]
  # a stub file takes 0 s, or 1 across a second's edge
  [ "$(sed 's/^[01] /t /' "$TIMES")" = "t packages/a/tests/x.bats
t packages/a/tests/y.bats
t packages/a/tests/z.bats
9 packages/b/tests/w.bats" ] || { cat "$TIMES"; return 1; }
  [ -z "$(find "${TIMES%/*}" -name 'test-times.*')" ]
}

@test "BATS_TEST_TIMEOUT: 60 unless set; a bats older than 1.7 is warned about" {
  all b
  [ "$(cat "$T/timeout")" = 60 ]
  [ -z "$stderr" ]
  TO=7 STUB_VERSION=1.5.0 all b
  [ "$(cat "$T/timeout")" = 7 ]
  [[ "$stderr" == *"bats 1.5.0 has no per-test timeout (1.7+)"* ]]
}

@test "a test that hangs fails by its name in its own time; the run goes on" {
  command -v bats >/dev/null || skip "no bats on PATH"
  BATS="$(command -v bats)"
  rm -f "$REPO"/packages/*/tests/*.bats
  printf '%s\n' '@test "quick" { true; }' '@test "hangs" { sleep 30; }' '@test "after" { true; }' > "$REPO/packages/b/tests/h.bats"
  local t0=$SECONDS
  TO=1 all
  [ "$status" -eq 1 ]
  (( SECONDS - t0 < 20 ))
  [[ "$output" == *"FAIL    2 ok   1 failed"*"packages/b/tests/h.bats"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"not ok 2 hangs in "*"ms # timeout after 1s"* ]]
  [ "${SUM%%,*}" = "2 passed" ]
}

@test "no test waits for every job or clears the per-test timeout: either holds the test until it times out" {
  # a bare wait also waits for bats' watchdog, a job of the test's shell; with BATS_TEST_TIMEOUT
  # unset, bats leaves the watchdog running after the test, holding the file's output
  run bash -c 'grep -nE "(^|[;&|{]|then|do)[[:space:]]*wait[[:space:]]*($|[;}&|#])|unset[^#]*[[:space:]]BATS_TEST_TIMEOUT" "$@" || true' _ \
    "$SRC"/packages/*/tests/*.bats "$SRC"/packages/*/tests/*.bash
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "no test line starts with a bare !: mid-test, errexit ignores a negated command (not <command> instead, tests/not.bash)" {
  # a line that starts with `! cmd`, or has `&& ! cmd` or `; ! cmd`; `! a || b` (a guard), a
  # condition (if, while) and the test and find operators (`! -e`) are left alone
  bang() {
    grep -nE '(^|&&|;)[[:space:]]*![[:space:]]+[^-[:space:]]' "$@" | grep -v '||' |
      grep -vE '^([^:]+:)?[0-9]+:[[:space:]]*(if|elif|while|until)[[:space:]]' || true
  }
  local amp='&&' probe
  probe=('  ! grep -q x f' "  a $amp ! b" '  ! a || b' "  if a $amp ! b; then" "  [[ -n x $amp ! -e y ]]" '  not grep -q x f' '  find . ! -name x')
  printf '%s\n' "${probe[@]}" > "$T/probe.bats"
  run bang "$T/probe.bats"
  [ "$output" = "1:${probe[0]}"$'\n'"2:${probe[1]}" ]
  run bang "$SRC"/packages/*/tests/*.bats "$SRC"/packages/*/tests/*.bash
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "--rerun: a file that failed runs again alone; a pass counts and is said as flaky" {
  echo FLAKY >> "$REPO/packages/a/tests/x.bats"
  all a
  [ "$status" -eq 1 ]
  rm "$REPO/packages/a/tests/x.bats.ran"
  all --rerun a
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"ok      1 ok   0 failed    "*"s  packages/a/tests/x.bats (rerun alone)"* ]]
  [[ "$output" == *"== packages/a/tests/x.bats (flaky: its first run)"$'\n'"not ok 1 t"* ]]
  [[ "$output" == *"flaky: packages/a/tests/x.bats (failed, then passed alone)"* ]]
  [ "${SUM%%,*}" = "3 passed" ]
  echo BROKEN >> "$REPO/packages/b/tests/w.bats"
  all --rerun b
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL    0 ok   1 failed"*"packages/b/tests/w.bats (rerun alone)"* ]]
  [[ "$output" != *flaky:* ]]
}

@test "timing: run unless --no-timing or ANFS_RUN (a dispatched run) says not" {
  all b
  [[ "$(cat "$T/args")" != *--filter-tags* ]]
  [[ "$output" != *"timing tests left out"* ]]
  all --no-timing b
  [ "$(cat "$T/args")" = "--tap --timing --filter-tags !timing $REPO/packages/b/tests/w.bats" ]
  [ "$PRE" = "timing tests left out (--no-timing)" ]
  rm "$T/args"
  ANFS_RUN=r-1 all b
  [ "$(cat "$T/args")" = "--tap --timing --filter-tags !timing $REPO/packages/b/tests/w.bats" ]
  [ "$PRE" = "timing tests left out (ANFS_RUN is set)" ]
}

@test "slow: left out unless --slow, said above the summary; with --no-timing both" {
  mkdir -p "$REPO/packages/c/tests"
  printf '%s\n' '# bats test_tags=slow' '@test "s" { true; }' > "$REPO/packages/c/tests/s.bats"
  all c
  [ "$(cat "$T/args")" = "--tap --timing --filter-tags !slow $REPO/packages/c/tests/s.bats" ]
  [ "$PRE" = "slow tests left out (--slow runs them)" ]
  all --slow c
  [ "$(cat "$T/args")" = "--tap --timing $REPO/packages/c/tests/s.bats" ]
  [[ "$output" != *"slow tests"* ]]
  all --no-timing c
  [ "$(cat "$T/args")" = "--tap --timing --filter-tags !timing,!slow $REPO/packages/c/tests/s.bats" ]
  # a file with no slow test: no filter, nothing said
  all b
  [[ "$(cat "$T/args")" != *--filter-tags* ]]
  [[ "$output" != *"slow tests"* ]]
  # a whole run
  all
  [ "$PRE" = "slow tests left out (--slow runs them)" ]
}

@test "a file whose every test is left out passes (the real bats: no \"Found no tests\")" {
  command -v bats >/dev/null || skip "no bats on PATH"
  BATS="$(command -v bats)"
  mkdir -p "$REPO/packages/c/tests"
  printf '%s\n' '# bats test_tags=slow' '@test "s" { true; }' > "$REPO/packages/c/tests/s.bats"
  all c
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$SUM" =~ ^0\ passed,\ 0\ failed,\ 1\ files, ]]
  all --slow c
  [[ "$SUM" =~ ^1\ passed,\ 0\ failed,\ 1\ files, ]]
}

@test "--changed: a file's slow tests when the change touches the file or what its slow-when names" {
  mkdir -p "$REPO/packages/c/tests"
  printf '%s\n' '# slow-when: packages/c/lib.sh' '# bats test_tags=slow' '@test "s" { true; }' > "$REPO/packages/c/tests/s.bats"
  printf '%s\n' '# lib' > "$REPO/packages/c/lib.sh"
  printf '%s\n' '# other' > "$REPO/packages/c/other.sh"
  git -C "$REPO" init -q -b main
  git -C "$REPO" -c user.name=t -c user.email=t@example.com add -A
  git -C "$REPO" -c user.name=t -c user.email=t@example.com commit -qm base
  echo changed >> "$REPO/packages/c/lib.sh"
  all --changed
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(cat "$T/args")" = "--tap --timing $REPO/packages/c/tests/s.bats" ]
  [ "$PRE" = "slow tests run where the change touches them: packages/c/tests/s.bats" ]
  git -C "$REPO" checkout -q -- packages/c/lib.sh
  echo changed >> "$REPO/packages/c/other.sh"
  all --changed
  [ "$(cat "$T/args")" = "--tap --timing --filter-tags !slow $REPO/packages/c/tests/s.bats" ]
  [ "$PRE" = "slow tests left out (--slow runs them)" ]
  all --changed --slow
  [ "$(cat "$T/args")" = "--tap --timing $REPO/packages/c/tests/s.bats" ]
}

@test "the history keeps the last ANFS_TESTS_KEEP_MONTHS months (12: this one and the 11 before)" {
  local d="$XDG_STATE_HOME/anfs/tests" y m k
  mkdir -p "$d"
  # ago <k>: the UTC month k months before this one
  ago() { y=$(date -u +%Y) m=$(date -u +%m); k=$(( 10#$y * 12 + 10#$m - 1 - $1 )); printf '%04d-%02d' $(( k / 12 )) $(( k % 12 + 1 )); }
  for k in 1 11 12 30; do echo '{}' > "$d/$(ago "$k").jsonl"; done
  echo keep > "$d/notes.txt"
  all b
  [ "$status" -eq 0 ]
  [ "$(cd "$d" && ls | paste -sd' ' -)" = "$(ago 11).jsonl $(ago 1).jsonl $(ago 0).jsonl notes.txt" ]
  ANFS_TESTS_KEEP_MONTHS=1 all b
  [ "$(cd "$d" && ls | paste -sd' ' -)" = "$(ago 0).jsonl notes.txt" ]
  ANFS_TESTS_KEEP_MONTHS=0 all b
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"ANFS_TESTS_KEEP_MONTHS is a number of months (1 or more): keeping 12"* ]]
}

@test "--changed: only the map's files (tests/affected); not with tools" {
  git -C "$REPO" init -q -b main
  git -C "$REPO" -c user.name=t -c user.email=t@example.com add -A
  git -C "$REPO" -c user.name=t -c user.email=t@example.com commit -qm base
  echo changed >> "$REPO/packages/a/tests/y.bats"
  all --changed
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(cat "$T/order")" = packages/a/tests/y.bats ]
  [ "$PRE" = "--changed main: 1 of 4 files" ]
  [[ "$SUM" =~ ^1\ passed,\ 0\ failed,\ 1\ files,\ 1\ at\ a\ time,\ [0-9]+s$ ]]
  all --changed main a
  [ "$status" -eq 64 ]
}

# a holder that stays until it is killed, its pid in HOLDER
hold() { mkdir -p "$LOCK"; sleep 60 & HOLDER=$!; echo "$HOLDER" > "$LOCK/pid"; }

@test "a full run waits for the one holding the lock, says so, and starts when it ends; then frees it" {
  hold
  "$REPO/packages/anfs/tests/all" -j 1 > "$T/out" 2> "$T/err" </dev/null &
  local p=$! i
  for (( i = 0; i < 50; i++ )); do grep -q waiting "$T/err" && break; sleep 0.1; done
  grep -q "all: waiting for another full run (held by pid $HOLDER, $LOCK)" "$T/err"
  [ ! -e "$T/order" ]
  kill "$HOLDER"; wait "$HOLDER" || true
  wait "$p"
  grep -q "the other full run ended; starting" "$T/err"
  [ "$(wc -l < "$T/order")" -eq 4 ]
  [ ! -e "$LOCK" ]
}

@test "a dead holder's lock is broken at once; a run of some files takes no lock" {
  mkdir -p "$LOCK"
  sh -c 'exit 0' & local dead=$!
  wait "$dead"
  echo "$dead" > "$LOCK/pid"
  all
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ ! -e "$LOCK" ]
  hold
  all b
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$(cat "$LOCK/pid")" = "$HOLDER" ]
  kill "$HOLDER"; wait "$HOLDER" || true
}

@test "every test that measures CPU or a latency budget is tagged timing (tests/all leaves them out under anfsd)" {
  run awk '
    FNR == 1 { tagged = 0; prev = "" }
    /^@test / { intest = 1; tagged = (prev ~ /^# bats test_tags=.*timing/) || ftag; name = FILENAME ":" FNR }
    /^# bats file_tags=.*timing/ { ftag = 1 }
    FNR == 1 { ftag = 0 }
    intest && !tagged && /ps -o time=|cpu_[0-9]+s|EPOCHREALTIME|\/proc\/[^ ]*\/stat/ { print name; intest = 0 }
    /^}/ { intest = 0 }
    /[^[:space:]]/ { prev = $0 }
  ' $(ls "$SRC"/packages/*/tests/*.bats | grep -v /runner.bats)
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "every file with slow tests says what they test (slow-when), each path there to match" {
  local f w bad=""
  for f in $(grep -lE '^# bats (test|file)_tags=(.*,)?slow(,|$)' "$SRC"/packages/*/tests/*.bats); do
    grep -q '^# slow-when: ' "$f" || { bad+=" ${f#"$SRC"/}: no slow-when"; continue; }
    for w in $(sed -n 's/^# slow-when:[[:space:]]*//p' "$f" | head -n 1); do
      (cd "$SRC" && compgen -G "$w" >/dev/null) || bad+=" ${f#"$SRC"/}: $w matches nothing"
    done
  done
  [ -z "$bad" ] || { echo "$bad"; return 1; }
}

@test "the history: a run line, a line per file and per test, appended to the UTC month's jsonl; the slowest files after the totals" {
  all a
  [ "$status" -eq 0 ]
  [ "$(jq -r .kind "$HIST" | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' -)" = "file=3 run=1 test=3" ]
  run jq -c 'select(.kind == "run") | del(.at, .id, .secs, .host)' "$HIST"
  [ "$output" = '{"kind":"run","repo":"repo","head":null,"dirty":false,"mode":"files","base":null,"selected":3,"total":4,"passed":3,"failed":0,"skipped":0,"flaky":[],"jobs":1,"slow":false,"anfs_run":null}' ]
  id=$(jq -r 'select(.kind == "run") | .id' "$HIST")
  run jq -c 'select(.kind == "file" and .file == "packages/a/tests/x.bats") | del(.secs)' "$HIST"
  [ "$output" = '{"kind":"file","run":"'"$id"'","file":"packages/a/tests/x.bats","passed":1,"failed":0,"timed_out":0}' ]
  run jq -c 'select(.kind == "test") | [.file, .n, .name, .ms, .ok, .skip]' "$HIST"
  [ "${lines[0]}" = '["packages/a/tests/x.bats",1,"t",null,true,false]' ]
  # a second run appends
  ANFS_RUN=r-9 all --no-timing b
  [ "$(jq -r 'select(.kind == "run") | .anfs_run' "$HIST")" = "null
r-9" ]
  [[ "$output" == *"$SUM"$'\n\n'"slowest files:"$'\n'*"s  packages/b/tests/w.bats"* ]]
}

@test "the history from the real bats: each test's ms, a skip, a failure, a timeout, a name that needs escaping; every line JSON, under 4 KB" {
  command -v bats >/dev/null || skip "no bats on PATH"
  BATS="$(command -v bats)"
  rm -f "$REPO"/packages/*/tests/*.bats
  printf '%s\n' '@test "a \"q\" \\ b	tab" { true; }' '@test "s" { skip "why"; }' '@test "f" { false; }' '@test "h" { sleep 5; }' > "$REPO/packages/b/tests/h.bats"
  TO=1 all
  [ "$status" -eq 1 ]
  while IFS= read -r l; do
    (( ${#l} < 4096 ))
    jq -e . <<< "$l" >/dev/null
  done < "$HIST"
  run jq -c 'select(.kind == "test") | [.n, .name, .ok, .skip, (.ms | type)]' "$HIST"
  [ "$output" = '[1,"a \"q\" \\ b\ttab",true,false,"number"]
[2,"s",true,true,"number"]
[3,"f",false,false,"number"]
[4,"h",false,false,"number"]' ] || { echo "$output"; return 1; }
  run jq -c 'select(.kind != "test") | [.kind, .passed, .failed, .skipped, .timed_out, .mode, .dirty]' "$HIST"
  [ "$output" = '["file",1,2,null,1,null,null]
["run",1,2,1,null,"full",false]' ] || { echo "$output"; return 1; }
}
