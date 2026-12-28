#!/usr/bin/env bats
# update_brew_if_needed (lib/ppm/platform.sh): `brew update` at most every
# ANFS_PPM_BREW_UPDATE_CACHE_DURATION seconds (ppm.env; default 86400). brew is a stub that logs.
# Run: bats packages/ppm/tests/brew.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  mkdir -p "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/bin"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  # every XDG dir in the temp HOME: anfs_run writes its run log under the state dir
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_STATE_HOME _ANFS_RUN_LOG
  export ANFS_LOG=off
  unset ANFS_PPM_BREW_UPDATE_CACHE_DURATION HOMEBREW_UPDATE_CACHE_DURATION
  ANFS_PPM_CACHE_HOME="$HOME/.cache/anfs/tools/ppm"
  LOG="$BATS_TEST_TMPDIR/brew.log"
  printf '#!/bin/sh\necho "brew $*" >> "%s"\n' "$LOG" > "$BATS_TEST_TMPDIR/bin/brew"
  chmod +x "$BATS_TEST_TMPDIR/bin/brew"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  source "$anfs/log.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  brew_is_owner() { return 0; }
  mkdir -p "$ANFS_PPM_CACHE_HOME"
}

teardown() { rm -f "${_PPM_MSG_FILE:-}"; }

stamp() { echo $(( $(date +%s) - $1 )) > "$ANFS_PPM_CACHE_HOME/brew_last_update"; }

@test "no stamp: brew update runs and the stamp is written" {
  update_brew_if_needed
  [ "$(cat "$LOG")" = "brew update" ]
  [ -s "$ANFS_PPM_CACHE_HOME/brew_last_update" ]
}

@test "the default is a day: an hour-old stamp runs nothing, a two-day-old one updates" {
  stamp 3600
  update_brew_if_needed
  [ ! -e "$LOG" ]
  stamp 172800
  update_brew_if_needed
  [ "$(cat "$LOG")" = "brew update" ]
}

@test "ANFS_PPM_BREW_UPDATE_CACHE_DURATION sets the interval; HOMEBREW_UPDATE_CACHE_DURATION is not read" {
  stamp 120
  ANFS_PPM_BREW_UPDATE_CACHE_DURATION=60 update_brew_if_needed
  [ "$(cat "$LOG")" = "brew update" ]
  rm -f "$LOG"
  stamp 120
  HOMEBREW_UPDATE_CACHE_DURATION=60 update_brew_if_needed
  [ ! -e "$LOG" ]
}
