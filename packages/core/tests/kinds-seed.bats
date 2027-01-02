#!/usr/bin/env bats
# The test helper kinds.bash's seed_kinds writes only into the test's own temp directory, compared
# as canonical paths (0ric1quwe8): a TMPDIR through a link (a job's /tmp/anfs-job-..., /tmp and
# /var being /private's on macOS) with a HOME a helper made canonical passes; a cache outside the
# temp directory, or reached through a link out of it, is refused and nothing is written.
# Run: timeout 120 bats packages/core/tests/kinds-seed.bats </dev/null

load not
load kinds

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  # a real directory and a link to it, as /tmp is to /private/tmp
  mkdir -p "$BATS_TEST_TMPDIR/real" "$BATS_TEST_TMPDIR/outside"
  ln -s real "$BATS_TEST_TMPDIR/link"
  REAL=$(cd -P "$BATS_TEST_TMPDIR/real" && pwd -P)
  OUTER="$BATS_TEST_TMPDIR"
  unset XDG_STATE_HOME
}

# seed_kinds wsm with the test's temp directory <tmp> and ANFS_STATE_HOME <state>
seed() {
  BATS_TEST_TMPDIR="$1" ANFS_STATE_HOME="$2" HOME="$1/home" seed_kinds wsm
}

@test "a linked temp directory, the state under its canonical path: seeded" {
  run seed "$OUTER/link" "$REAL/state/anfs"
  [ "$status" -eq 0 ]
  grep -q ' package=anfs/wsm' "$REAL/state/anfs/kinds/declared"
}

@test "a canonical temp directory, the state through a link into it: seeded" {
  run seed "$REAL" "$OUTER/link/state/anfs"
  [ "$status" -eq 0 ]
  grep -q ' package=anfs/wsm' "$REAL/state/anfs/kinds/declared"
}

@test "the state outside the temp directory: refused, nothing written" {
  run seed "$OUTER/link" "$OUTER/outside/state/anfs"
  [ "$status" -eq 1 ]
  [[ "$output" == *"seed_kinds: $OUTER/outside/state/anfs/kinds/declared is not in the test's temp directory"* ]]
  not test -e "$OUTER/outside/state"
}

@test "a link in the temp directory that leads out of it: refused, nothing written" {
  ln -s "$OUTER/outside" "$REAL/escape"
  run seed "$OUTER/link" "$REAL/escape/state/anfs"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is not in the test's temp directory"* ]]
  not test -e "$OUTER/outside/state"
}

@test "a .. in the state's path, a dangling link, no temp directory: refused" {
  run seed "$OUTER/link" "$REAL/state/../../outside/anfs"
  [ "$status" -eq 1 ]
  ln -s "$OUTER/nowhere" "$REAL/dangling"
  run seed "$OUTER/link" "$REAL/dangling/anfs"
  [ "$status" -eq 1 ]
  not test -e "$OUTER/nowhere"
  run seed "" "$REAL/state/anfs"
  [ "$status" -eq 1 ]
}
