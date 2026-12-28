#!/usr/bin/env bats
# pcm up's proof and a rebuild (lib/anfs/tools/pcm/compose.sh): up is done only when the service's
# containers exist and one runs (anfs-p81v: podman compose exits 0 with the build failed); a
# container on an image its tag no longer names is made again, and down leaves no container that
# pins the image (anfs-bt32). podman and compose are stubbed.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/up.bats

load helper

setup() {
  pcm_setup
  add_source b
  define "$T/src/b/containers" ui "services:
  ui:
    build: .
    image: localhost/anfs-ui:dev"
  load_sources
  CALLS="$T/calls"
  : > "$CALLS"
  export ANFS_LOG_DIR="$T/log"
  # Everything before compose itself passes
  pcm_podman_ready() { return 0; }
  export_podman_socket() { :; }
  ensure_packages() { return 0; }
  validate_services() { return 0; }
  check_memory() { return 0; }
  check_ports_free() { return 0; }
  edges_add() { return 0; }
  start_deps() { return 0; }
  ensure_mount_dirs() { :; }
  compose_flags() { FLAGS=(); }
  # CONTAINERS: "<compose service> <state>" lines podman ps prints for the service's name
  CONTAINERS=""
  # compose up as podman-compose 1.x does it with a failed build: errors, exit 0
  compose_run() {
    echo "compose $*" >> "$CALLS"
    echo "Error: building at STEP \"RUN apt-get update\": exit status 1"
    echo "ERROR:podman_compose:Build command failed"
    return 0
  }
  podman() {
    echo "podman $*" >> "$CALLS"
    case "$1" in
      ps) [[ " $* " == *" -a "* ]] || return 0
          if [[ " $* " == *"{{.Names}}"* ]]; then [[ -z "$CONTAINERS" ]] || echo ui_ui_1
          else [[ -z "$CONTAINERS" ]] || echo "$CONTAINERS"; fi ;;
      inspect) echo "${CONTAINER_IMAGE:-sha256:old} localhost/anfs-ui:dev" ;;
      image) echo "${TAG_IMAGE:-sha256:old}" ;;
      rm) return 0 ;;
      pod) case "$2" in exists) [[ -n "${POD_EXISTS:-}" ]] ;; rm) return 0 ;; esac ;;
      network|volume) [[ "$2" == ls ]] ;;
      *) return 1 ;;
    esac
  }
}

@test "up: a build that failed under an exit 0 is a failure, not 'started', and names the build's error" {
  run cmd_up b/ui
  [ "$status" -eq 1 ]
  [[ "$output" != *"started"* ]]
  [[ "$output" == *"failed"*"no container for ui: its build or create failed"* ]]
  [[ "$output" == *"Build command failed"* ]]
  [[ "$output" == *"pcm up -v ui"* ]]
}

@test "up: a container that exists but does not run is a failure; one running is started" {
  CONTAINERS="ui exited"
  run cmd_up b/ui
  [ "$status" -eq 1 ]
  [[ "$output" == *"no container running: it exited at once (pcm logs ui)"* ]]

  CONTAINERS="ui running"
  run cmd_up b/ui
  [ "$status" -eq 0 ]
  [[ "$output" == *"started"* ]]
}

@test "up after build: a container on the image its tag no longer names is made again" {
  compose_run() { echo "compose $*" >> "$CALLS"; }
  CONTAINERS="ui running"
  run cmd_up b/ui
  [ "$status" -eq 0 ]
  not grep -q -- "--force-recreate" "$CALLS"

  TAG_IMAGE=sha256:new
  run cmd_up b/ui
  [ "$status" -eq 0 ]
  grep -q "^compose .*up -d --force-recreate" "$CALLS"
}

@test "down: a container compose left (stopped, holding the image) is removed" {
  compose_run() { echo "compose $*" >> "$CALLS"; }
  CONTAINERS="ui exited"
  shutdown_order() { ORDER+=("$1"); }
  run cmd_down b/ui
  [ "$status" -eq 0 ]
  grep -qxF "podman rm -f ui_ui_1" "$CALLS"
}

@test "up: a pod left with no container (a failed up, or one made on cgroupfs before the user bus: anfs-fn05) is removed first" {
  POD_EXISTS=1
  run cmd_up b/ui
  grep -qxF "podman pod rm -f pod_ui" "$CALLS"
  # removed before compose ran
  [ "$(grep -n "pod rm" "$CALLS" | cut -d: -f1)" -lt "$(grep -n "^compose" "$CALLS" | cut -d: -f1)" ]

  # a pod whose containers are there is compose's own: left alone
  : > "$CALLS"
  CONTAINERS="ui running"
  run cmd_up b/ui
  not grep -q "pod rm" "$CALLS"
}
