#!/usr/bin/env bats
# packages/anfs/tests/all, the runner: the order it starts files in (their last times, from the
# times file in XDG_CACHE_HOME, longest first; a file with no time first, largest first), the
# times file it writes (merged, a file gone dropped) and the per-test timeout it sets. A copy of
# the runner in a fake repo of stub suites, one at a time (-j 1); BATS is a stub that logs the
# file it was given, except for the timeout, which the real bats runs on a test that hangs.
# A temp HOME and XDG_CACHE_HOME.
# Run: bats packages/anfs/tests/runner.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL "${!CLAUDE@}"  # nor a run's (anfsd) or Claude Code's

bats_require_minimum_version 1.5.0

setup() {
  SRC="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_CACHE_HOME="$T/cache"
  unset ANFS_TESTS_PMM_PCM
  REPO="$T/repo"
  mkdir -p "$HOME" "$REPO/packages/anfs/tests" "$REPO/packages/anfs/home/.local/lib" "$REPO/packages/a/tests" \
    "$REPO/packages/b/tests"
  cp "$SRC/packages/anfs/tests/all" "$REPO/packages/anfs/tests/all"
  ln -s "$SRC/packages/anfs/home/.local/lib/anfs" "$REPO/packages/anfs/home/.local/lib/anfs"
  # sizes: x the largest, then y, then z
  printf '%3000s\n' > "$REPO/packages/a/tests/x.bats"
  printf '%2000s\n' > "$REPO/packages/a/tests/y.bats"
  printf '%1000s\n' > "$REPO/packages/a/tests/z.bats"
  printf '%10s\n' > "$REPO/packages/b/tests/w.bats"
  cat > "$T/bats" <<'STUB'
#!/bin/sh
case "$1" in --version) echo "Bats ${STUB_VERSION:-1.14.0}"; exit 0 ;; esac
echo "${2#"$REPO"/}" >> "$T/order"
echo "$BATS_TEST_TIMEOUT" > "$T/timeout"
printf '1..1\nok 1 t\n'
STUB
  chmod +x "$T/bats"
  export T REPO BATS="$T/bats"
  TIMES="$XDG_CACHE_HOME/anfs/test-times"
}

# the runner, one file at a time; BATS_TEST_TIMEOUT only as TO says (never unset in the test's own
# shell: bats ends the test's watchdog only when it is set)
all() {
  run --separate-stderr env -u BATS_TEST_TIMEOUT ${TO:+BATS_TEST_TIMEOUT=$TO} \
    "$REPO/packages/anfs/tests/all" -j 1 "$@" </dev/null
}

@test "no times file: largest first; every file's time written, from the repo's root" {
  all
  [ "$status" -eq 0 ] || { echo "$output $stderr"; return 1; }
  [ "$(cat "$T/order")" = "packages/a/tests/x.bats
packages/a/tests/y.bats
packages/a/tests/z.bats
packages/b/tests/w.bats" ]
  [ "$(cut -d' ' -f2 "$TIMES")" = "$(printf '%s\n' packages/a/tests/{x,y,z}.bats packages/b/tests/w.bats)" ]
  ! grep -vE '^[0-9]+ packages/' "$TIMES"
  [ "${lines[-1]%%,*}" = "4 passed" ]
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

@test "BATS_TEST_TIMEOUT: 120 unless set; a bats older than 1.7 is warned about" {
  all b
  [ "$(cat "$T/timeout")" = 120 ]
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
  [[ "$output" == *"not ok 2 hangs # timeout after 1s"* ]]
  [ "${lines[-1]%%,*}" = "2 passed" ]
}

@test "no test waits for every job or clears the per-test timeout: either holds the test until it times out" {
  # a bare wait also waits for bats' watchdog, a job of the test's shell; with BATS_TEST_TIMEOUT
  # unset, bats leaves the watchdog running after the test, holding the file's output
  run bash -c 'grep -nE "(^|[;&|{]|then|do)[[:space:]]*wait[[:space:]]*($|[;}&|#])|unset[^#]*[[:space:]]BATS_TEST_TIMEOUT" "$@" || true' _ \
    "$SRC"/packages/*/tests/*.bats "$SRC"/packages/*/tests/*.bash
  [ -z "$output" ] || { echo "$output"; return 1; }
}
