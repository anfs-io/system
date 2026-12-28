#!/usr/bin/env bats
# remove's guards (no engine: podman is stubbed, nothing is running).
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  add_source a
  define "$T/src/a/containers" app
  load_sources
}

@test "remove: needs a service, rejects unknown services and options" {
  run cli_run remove
  [ "$status" -eq 64 ]
  [[ "$output" == *"pcm: usage: pcm remove [-y] [-f] [-n] <service>..."* ]]
  run cli_run remove ghost
  [ "$status" -eq 1 ]
  [[ "$output" == *"service 'ghost' not found"*"next: pcm list"* ]]
  run cli_run remove --bogus app
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown option '--bogus'"* ]]
}

@test "remove: without a terminal it needs -y, and deletes nothing" {
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/app"
  run cmd_remove app < /dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y"* ]]
  [ -d "$ANFS_PCM_VOLUMES_DIR/app" ]
}

@test "snapshot: one of that name is replaced only when asked, or with -y" {
  local dir
  dir=$(_snapshot_dir a/app)
  mkdir -p "$dir"
  echo "app localhost/pcm-snapshot/app-app:s1" > "$dir/s1"
  run cli_run "snapshot create" app s1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"s1 of a/app exists"* ]]
  [ "$(cat "$dir/s1")" = "app localhost/pcm-snapshot/app-app:s1" ]
}
