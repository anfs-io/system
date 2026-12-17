#!/usr/bin/env bats
# core.sh's EXIT trap chains the one already set, so a suite that sources it still reports its
# failures (it used to replace bats's: a failing test vanished, "Executed 7 instead of 10").
# Run: bats packages/ppm/tests/exit-trap.bats

setup() {
  lib="$BATS_TEST_DIRNAME/../home/.local/lib/ppm"
  anfs="$BATS_TEST_DIRNAME/../../anfs/home/.local/lib/anfs"
}

@test "a suite that sources core.sh reports a failing test as not ok, and runs the rest" {
  cat > "$BATS_TEST_TMPDIR/inner.bats" <<INNER
setup() { export ANFS_LOG=off; source "$anfs/log.sh"; source "$lib/core.sh"; }
@test "fails" { false; }
@test "passes" { true; }
INNER
  # without the per-test timeout tests/all exports: the inner run's timer (a sleep of that many
  # seconds) would hold run's output open, and this test would time out waiting for it
  run env -u BATS_TEST_TIMEOUT bats "$BATS_TEST_TMPDIR/inner.bats" </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"not ok 1 fails"* ]]
  [[ "$output" == *"ok 2 passes"* ]]
  [[ "$output" != *"Executed"* ]]
}

@test "core.sh's cleanup still runs, and keeps the exit status" {
  run bash -c "export ANFS_LOG=off; trap 'echo prev \$?' EXIT; source '$anfs/log.sh'; source '$lib/core.sh'; echo \"\$PPM_MSG_FILE\" > '$BATS_TEST_TMPDIR/f'; exit 3"
  [ "$status" -eq 3 ]
  [ "$output" = "prev 3" ]
  [ ! -e "$(cat "$BATS_TEST_TMPDIR/f")" ]
}

@test "sourced twice, core.sh does not chain itself" {
  run bash -c "export ANFS_LOG=off; source '$anfs/log.sh'; source '$lib/core.sh'; source '$lib/core.sh'; trap -p EXIT; echo \"prev=\${_PPM_EXIT_PREV:-}\""
  [ "$status" -eq 0 ]
  [[ "$output" == *"prev="* ]]
  [[ "$output" != *"prev=_ppm"* ]]
}
