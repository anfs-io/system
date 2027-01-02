#!/usr/bin/env bats
# One compose service of a resource, alone (anfs-epnzw, rws/technical's 2dc7232e): `pcm up
# <container> --service <name>...` starts only those, and a compose service its container.yml marks
# optional (services: {<name>: {optional: true}}) is started when it can, its failure said and not the resource's. podman and compose are
# fakes: compose up starts what it is given (every compose service when none is), and fails when
# one of them is $FAIL.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/optional.bats

load helper

setup() {
  pcm_setup
  add_source b
  define "$T/src/b/containers" bao "services:
  openbao:
    image: docker.io/openbao/openbao:2
  snapshots:
    image: docker.io/library/alpine:3" "version: 0.1.0
services:
  snapshots:
    optional: true"
  load_sources
  CALLS="$T/calls"
  : > "$CALLS"
  export ANFS_LOG_DIR="$T/log"
  # Everything before compose itself passes
  pcm_podman_ready() { return 0; }
  export_podman_socket() { :; }
  ensure_packages() { return 0; }
  validate_services() { return 0; }
  validate_host_services() { return 0; }
  check_memory() { return 0; }
  check_ports_free() { return 0; }
  edges_add() { return 0; }
  start_deps() { return 0; }
  ensure_mount_dirs() { :; }
  compose_flags() { FLAGS=(); }
  FAIL=""
  # compose up -d [service...]: what it starts is running (STARTED), unless it is $FAIL
  STARTED="$T/started"
  : > "$STARTED"
  compose_run() {
    echo "compose $*" >> "$CALLS"
    local -a svcs=() a seen=false
    for a in "$@"; do
      if $seen; then [[ "$a" == -* ]] || svcs+=("$a"); fi
      [[ "$a" != up ]] || seen=true
    done
    [[ ${#svcs[@]} -gt 0 ]] || svcs=(openbao snapshots)
    for a in "${svcs[@]}"; do
      [[ "$a" != "$FAIL" ]] || { echo "Error: $a: cannot reach the NAS"; return 1; }
    done
    for a in "${svcs[@]}"; do echo "$a running" >> "$STARTED"; done
  }
  podman() {
    echo "podman $*" >> "$CALLS"
    case "$1" in
      ps) [[ " $* " == *" -a "* ]] || return 0
          if [[ " $* " == *"{{.Names}}"* ]]; then sed 's/ .*//; s/^/bao_/' "$STARTED"; else cat "$STARTED"; fi ;;
      inspect|image) return 1 ;;
      pod) [[ "$2" != exists ]] ;;
      network|volume) [[ "$2" == ls ]] ;;
      *) return 1 ;;
    esac
  }
}

@test "up --service: only that compose service starts; one compose.yml lacks, or two containers, is a usage error" {
  run cli_run up b/bao --service openbao </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"started"* ]]
  grep -q "^compose .* up -d openbao$" "$CALLS"
  not grep -q snapshots "$CALLS"

  # the one it lacks: 64, nothing started
  : > "$CALLS"
  run cli_run up b/bao -s openbao -s vault </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"bao has no compose service 'vault'"* ]]
  not grep -q "^compose" "$CALLS"

  define "$T/src/b/containers" other
  load_sources
  run cli_run up b/bao b/other -s openbao </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"--service: one container at a time"* ]]
}

@test "optional: a failed optional service is said, the resource started; the others first, in one up" {
  FAIL=snapshots
  run cli_run up b/bao </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"bao"*"started"* ]]
  [[ "$output" == *"its optional service snapshots did not start (pcm logs bao -s snapshots)"* ]]
  [ "$(grep '^compose' "$CALLS" | sed 's/.* up -d/up -d/' | paste -sd, -)" = "up -d openbao,up -d snapshots" ]

  # it is started when it can
  FAIL="" ; : > "$STARTED"
  run cli_run up b/bao </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"did not start"* ]]
  grep -qx "snapshots running" "$STARTED"

  # a required one's failure is the resource's
  FAIL=openbao ; : > "$STARTED"
  run cli_run up b/bao </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"failed"* ]]
}

@test "optional: named by --service, it is what was asked for: its failure fails the up" {
  FAIL=snapshots
  run cli_run up b/bao -s snapshots </dev/null
  [ "$status" -ne 0 ]
}

@test "a dependency's optional service: started when it can, not waited for healthy" {
  # its health: the optional container is unhealthy, the other healthy
  podman() {
    case "$1" in
      ps) printf 'bao_openbao_1 openbao\nbao_snapshots_1 snapshots\n' ;;
      inspect) [[ "$*" == *bao_snapshots_1* ]] && echo unhealthy || echo healthy ;;
      *) return 0 ;;
    esac
  }
  ANFS_PCM_HEALTH_TIMEOUT=2
  run wait_healthy b/bao
  [ "$status" -eq 0 ]
  # not optional: waited for, and timed out
  define "$T/src/b/containers" bao "services:
  openbao:
    image: docker.io/openbao/openbao:2
  snapshots:
    image: docker.io/library/alpine:3"
  load_sources
  project_containers() { printf 'bao_openbao_1\nbao_snapshots_1\n'; }
  run wait_healthy b/bao
  [ "$status" -ne 0 ]
}

@test "validate: container.yml's services: compose services it has; optional true or false, alone; nothing required depends on an optional one" {
  run pcm_validate container b/bao
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"b/bao"$'\t'"services"$'\t'"ok"* ]]
  define "$T/src/b/containers" bad "services:
  app:
    image: docker.io/library/alpine:3
    depends_on: [snap]
  snap:
    image: docker.io/library/alpine:3
  side:
    image: docker.io/library/alpine:3" "version: 0.1.0
services:
  snap: {optional: yes please, restart: always}
  side: true
  ghost: {optional: true}"
  load_sources
  run pcm_validate container b/bad
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"container.yml: services.snap.optional is 'yes please': true or false"* ]]
  [[ "$output" == *"container.yml: services.snap.restart: unknown (known: optional)"* ]]
  [[ "$output" == *"container.yml: services.side is a map (optional: true)"* ]]
  [[ "$output" == *"container.yml: services.ghost: no service 'ghost' in compose.yml"* ]]
  define "$T/src/b/containers" list "services:
  app:
    image: docker.io/library/alpine:3" "version: 0.1.0
services: [app]"
  load_sources
  run pcm_validate container b/list
  [ "$status" -ne 0 ]
  [[ "$output" == *"container.yml: services: is a map of compose services"* ]]
  define "$T/src/b/containers" dep "services:
  app:
    image: docker.io/library/alpine:3
    depends_on: {snap: {condition: service_started}}
  snap:
    image: docker.io/library/alpine:3" "version: 0.1.0
services:
  snap: {optional: true}"
  load_sources
  run pcm_validate container b/dep
  [ "$status" -ne 0 ]
  [[ "$output" == *"services.app depends on snap, which is optional"* ]]
}
