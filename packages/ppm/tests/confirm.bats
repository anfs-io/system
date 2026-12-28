#!/usr/bin/env bats
# What ppm asks before (anfs_confirm): remove, and file release. The real ppm in a temp $HOME, its
# libraries linked from this clone; nothing is installed or removed.
# Run: bats packages/ppm/tests/

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local pkgs
  pkgs="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PPM="$pkgs/../distro/bin/ppm"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME _ANFS_SOURCES_DIR ANFS_PPM_STATE_HOME
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$HOME/.local/state/anfs/tools/ppm/installed"
  export ANFS_LIB="$(cd "$pkgs/../distro/lib/anfs" && pwd)"
  ln -s "$pkgs/../distro/lib/ppm" "$HOME/.local/lib/ppm"
  printf 'organizations:\n' > "$HOME/.config/anfs/machine.yml"
  export ANFS_LOG=off
}

@test "remove asks: no terminal and no -y is 77, and nothing is removed" {
  run "$PPM" remove nothing </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"remove takes away nothing"*"pass -y"* ]]
}

@test "file release asks: no terminal and no -y is 77" {
  run "$PPM" file release "$HOME/.zshrc" </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"file release deletes the claimed copies"*"pass -y"* ]]
  run "$PPM" file release -y "$HOME/.zshrc" </dev/null
  [ "$status" -ne 77 ]
  [[ "$output" == *"is not claimed"* ]]
}

@test "the help says what -y skips" {
  run "$PPM" help remove
  [[ "$output" == *"Do not ask before removing"* ]]
  run "$PPM" help install
  [[ "$output" == *"Do not ask before installing a whole <org>/ or @category"* ]]
}
