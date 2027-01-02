#!/usr/bin/env bats
# The shared network (runtime.sh: compose_flags): a service with pcm dependencies joins it, and so
# does every dependency, whichever starts first, so a dependent reaches its dependencies'
# containers by name (anfs-38x8q). podman is stubbed.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/network.bats

load helper

setup() {
  pcm_setup
  add_source a
  ANFS_PCM_ATTACHED_SERVICES=""
  podman() { [[ "$1 $2" == "network exists" ]]; }
  define "$T/src/a/containers" telemetry 'services:
  collector:
    image: docker.io/library/alpine:3'
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
    depends_on: [side]
  side:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on:
  telemetry: {scrape: "app:9300"}'
  define "$T/src/a/containers" lone
}

# The networks the override of service $1 gives its compose service $2
networks() { yq eval ".services.$2.networks | ((select(tag == \"!!seq\") | .[]), (select(tag == \"!!map\") | keys | .[]))" "$(override_file "$1")"; }

@test "a dependency joins the shared network when it is started alone, not only as a dependency" {
  load_sources
  compose_flags a/telemetry
  [ "$(networks a/telemetry collector | paste -sd' ' -)" = "default dev-net" ]
  [ "$(yq eval '.networks.dev-net.external' "$(override_file a/telemetry)")" = true ]
}

@test "its dependent joins it too, every one of its compose services" {
  load_sources
  compose_flags a/app
  [ "$(networks a/app app | paste -sd' ' -)" = "default dev-net" ]
  [ "$(networks a/app side | paste -sd' ' -)" = "default dev-net" ]
}

@test "a service no resource names and with no dependency stays off it; compose's own depends_on names none" {
  load_sources
  compose_flags a/lone
  [ "$(yq eval '.networks // "none"' "$(override_file a/lone)")" = none ]
  ! service_is_dependency a/lone
  ! service_is_dependency a/app
  service_is_dependency a/telemetry
}

@test "ANFS_PCM_ATTACHED_SERVICES still attaches any other, by name" {
  ANFS_PCM_ATTACHED_SERVICES=lone
  load_sources
  compose_flags a/lone
  [ "$(yq eval '.networks.dev-net.external' "$(override_file a/lone)")" = true ]
}

@test "one start_deps starts for a dependent joins it though no resource names it (a project's)" {
  load_sources
  AS_DEPENDENCY=true compose_flags a/lone
  [ "$(yq eval '.networks.dev-net.external' "$(override_file a/lone)")" = true ]
}

@test "start_deps marks the dependency it starts as one" {
  load_sources
  local seen="$T/seen"
  project_containers() { :; }
  edges_add() { :; }
  ensure_mount_dirs() { :; }
  compose_run() { :; }
  wait_healthy() { :; }
  compose_flags() { echo "$1 ${AS_DEPENDENCY:-}" >> "$seen"; FLAGS=(); }
  start_deps a/app
  [ "$(cat "$seen")" = "a/telemetry true" ]
}
