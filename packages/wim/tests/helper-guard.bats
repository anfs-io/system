#!/usr/bin/env bats
# helper.bash's wim_setup when dsm_setup's guard fails (vjrs9p6vf0: a probe sourcing this helper,
# no errexit, emptied the real kinds register): the test's temp directory under the caller's home.
# wim_setup stops with dsm_setup: the caller's HOME, XDG_* and PATH are as they were and nothing is
# written under its home. The caller's home is a stand-in in this test's temp directory.
# Run: bats packages/wim/tests/helper-guard.bats </dev/null

@test "dsm_setup's guard fails: wim_setup stops, the caller's HOME, XDG_* and PATH kept, nothing written" {
  home=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/real
  mkdir -p "$home/tmp"
  run env -i PATH="$PATH" HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
    XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_RUNTIME_DIR="$home/run" \
    BATS_TEST_DIRNAME="$BATS_TEST_DIRNAME" BATS_TEST_TMPDIR="$home/tmp" TMPDIR="$home/tmp" \
    bash -c '
      before="$HOME|$XDG_CONFIG_HOME|$XDG_DATA_HOME|$XDG_STATE_HOME|$XDG_CACHE_HOME|$XDG_RUNTIME_DIR|$PATH"
      source "$BATS_TEST_DIRNAME/helper.bash"
      if wim_setup; then echo "setup: passed"; else echo "setup: failed"; fi
      after="$HOME|$XDG_CONFIG_HOME|$XDG_DATA_HOME|$XDG_STATE_HOME|$XDG_CACHE_HOME|${XDG_RUNTIME_DIR:-}|$PATH"
      [ "$before" = "$after" ] && echo "env: as it was" || echo "env: $after"
    ' </dev/null
  [[ "$output" == *"HOME is not a temp dir"* ]]
  [[ "$output" == *"setup: failed"* ]]
  [[ "$output" == *"env: as it was"* ]]
  [ -z "$(cd "$home" && find . -mindepth 1 ! -path ./tmp)" ]
  [ -z "$(ls -A "$home/tmp")" ]
}
