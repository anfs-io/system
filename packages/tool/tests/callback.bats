#!/usr/bin/env bats
# anfs callback list (anfs/tool's anfs-callback): who listens to which tool's callbacks, read
# from core's registrations (lib/anfs/callbacks.sh, which ppm and wsm invoke). A temp HOME with the
# XDG variables inside it; core: this checkout.
# Run: timeout 120 bats packages/tool/tests/callback.bats </dev/null

load helper

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  tool_setup
  export ANFS_LIB="$CORE/distro/lib/anfs"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/paths.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/log.sh"
  # shellcheck source=/dev/null
  source "$ANFS_LIB/callbacks.sh"
  CALLBACK="$TOOL_PKG/home/.local/bin/anfs-callback"
  # a handler on PATH is ok (one that is not: stale)
  mkdir -p "$T/bin"
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/listener"
  chmod +x "$T/bin/listener"
  export PATH="$T/bin:$PATH"
}

@test "anfs callback list: every registration; ppm's are ok while the package is installed" {
  run "$CALLBACK" list
  [ "$status" -eq 0 ]
  [ "$output" = "no callbacks registered" ]
  anfs_callback_register wsm acme/notes "listener x" --on space.installed space.removed
  anfs_callback_register ppm core/psm psm_ppm_changed
  anfs_callback_register ppm core/gone old_fn
  mkdir -p "$XDG_STATE_HOME/anfs/tools/ppm/installed/core"
  echo "version: 0.1.0" > "$XDG_STATE_HOME/anfs/tools/ppm/installed/core/psm.yml"
  run "$CALLBACK" list
  [ "$status" -eq 0 ]
  [[ "$output" == *"ppm"$'\t'"core/psm"$'\t'"ok"$'\t'"psm_ppm_changed"* ]]
  [[ "$output" == *"ppm"$'\t'"core/gone"$'\t'"stale"$'\t'"old_fn"* ]]
  [[ "$output" == *"wsm"$'\t'"acme/notes"$'\t'"ok"$'\t'"listener x"$'\t'"space.installed,space.removed"* ]]
  run "$CALLBACK" list wsm
  [ "${#lines[@]}" -eq 1 ]
}

@test "list and check are reads: the read grant, so a run's derived denials leave them open" {
  g() { "$@" | tr '\0' ' ' | cut -d' ' -f1; }   # __grant prints the grant, then the argv, NUL-separated
  [ "$(g "$CALLBACK" __grant list)" = read ]
  [ "$(g "$TOOL_PKG/home/.local/bin/anfs-tool" __grant check ppm)" = read ]
  [ "$(g "$TOOL_PKG/home/.local/bin/anfs-tool" __grant new x)" = write ]
}
