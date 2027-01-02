#!/usr/bin/env bats
# helper.bash's dsm_setup when its guard fails (vjrs9p6vf0): the test's temp directory under the
# caller's home, so HOME would not be a temp dir. The setup stops before it sets or writes
# anything: the caller's HOME, XDG_* and PATH are as they were and nothing is written where they
# point, even for a caller that carries on (no errexit: a probe sourcing the helper). The caller's
# home is a stand-in in this test's temp directory, never the real one.
# Run: bats packages/dsm/tests/helper-guard.bats </dev/null

# In a shell of its own, with no errexit: HOME and every XDG_* in <home>, the test's temp directory
# <home>/tmp; source the helper, run dsm_setup, then print what the environment is and whether the
# setup failed
guarded() {
  local home="$1"
  mkdir -p "$home/tmp"
  env -i PATH="$PATH" HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
    XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_RUNTIME_DIR="$home/run" \
    BATS_TEST_DIRNAME="$BATS_TEST_DIRNAME" BATS_TEST_TMPDIR="$home/tmp" TMPDIR="$home/tmp" \
    bash -c '
      before="$HOME|$XDG_CONFIG_HOME|$XDG_DATA_HOME|$XDG_STATE_HOME|$XDG_CACHE_HOME|$XDG_RUNTIME_DIR|$PATH"
      source "$BATS_TEST_DIRNAME/helper.bash"
      if dsm_setup; then echo "setup: passed"; else echo "setup: failed"; fi
      after="$HOME|$XDG_CONFIG_HOME|$XDG_DATA_HOME|$XDG_STATE_HOME|$XDG_CACHE_HOME|${XDG_RUNTIME_DIR:-}|$PATH"
      [ "$before" = "$after" ] && echo "env: as it was" || echo "env: $after"
    ' </dev/null
}

# everything under <home> but the test's own temp directory (which the test made)
written() { (cd "$1" && find . -mindepth 1 ! -path ./tmp | sort); }

@test "the guard fails: dsm_setup stops, the caller's HOME, XDG_* and PATH kept, nothing written" {
  home=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/real
  run guarded "$home"
  [[ "$output" == *"HOME is not a temp dir"* ]]
  [[ "$output" == *"setup: failed"* ]]
  [[ "$output" == *"env: as it was"* ]]
  [ -z "$(written "$home")" ]
  [ -z "$(ls -A "$home/tmp")" ]
}

@test "the guard fails for a home named through a link (/tmp, /var on macOS): stopped the same" {
  real=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/real
  mkdir -p "$real"
  ln -s "$real" "$BATS_TEST_TMPDIR/link"
  run guarded "$BATS_TEST_TMPDIR/link"
  [[ "$output" == *"setup: failed"* ]]
  [[ "$output" == *"env: as it was"* ]]
  [ -z "$(written "$real")" ]
  [ -z "$(ls -A "$real/tmp")" ]
}

@test "the guard passes: every XDG_* and PATH in the test's temp directory, the caller's runtime dir dropped" {
  home=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/real
  t=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/run-tmp
  mkdir -p "$home" "$t"
  run env -i PATH="$PATH" HOME="$home" XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" \
    XDG_RUNTIME_DIR="$home/run" BATS_TEST_DIRNAME="$BATS_TEST_DIRNAME" BATS_TEST_TMPDIR="$t" TMPDIR="$t" \
    bash -c 'source "$BATS_TEST_DIRNAME/helper.bash"; dsm_setup || exit 1
      printf "%s\n" "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "${PATH%%:*}" "runtime=${XDG_RUNTIME_DIR:-}"' </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$t/home" ]
  for l in "${lines[@]:1:5}"; do [[ "$l" == "$t"/* ]]; done
  [ "${lines[6]}" = runtime= ]
  [ -z "$(cd "$home" && find . -mindepth 1)" ]
}
