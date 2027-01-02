#!/usr/bin/env bats
# What a resource may ask for beyond the default isolation, and what pcm generates for it:
# container.yml's privileges (declared, with reasons), mounts (generated mount sets) and the image a
# snapshot pins. podman is stubbed (helper.bash), so nothing runs.
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  add_source a
}

validate() {
  load_sources
  run validate_services "$@"
}

@test "privileges: an elevated key nobody declared is an error" {
  define "$T/src/a/containers" box 'services:
  box:
    image: docker.io/library/alpine:3
    privileged: true
    devices: [/dev/fuse]'
  validate a/box
  [ "$status" -ne 0 ]
  [[ "$output" == *"services.box uses privileged; declare it"* ]]
  [[ "$output" == *"services.box uses devices; declare it"* ]]
}

@test "privileges: declared with reasons, it is valid" {
  define "$T/src/a/containers" box 'services:
  box:
    image: docker.io/library/alpine:3
    privileged: true
    devices: [/dev/fuse]' 'version: 0.1.0
privileges:
  privileged: "runs podman inside"
  devices: "/dev/fuse for overlay storage"'
  validate a/box
  [ "$status" -eq 0 ]
}

@test "privileges: host namespaces count, the default ones do not" {
  define "$T/src/a/containers" net 'services:
  app:
    image: docker.io/library/alpine:3
    network_mode: host'
  define "$T/src/a/containers" plain 'services:
  app:
    image: docker.io/library/alpine:3
    network_mode: bridge'
  validate a/net
  [ "$status" -ne 0 ]
  [[ "$output" == *"uses network_mode"* ]]
  validate a/plain
  [ "$status" -eq 0 ]
}

@test "privileges: an unknown key or a missing reason is an error; an unused one a warning" {
  define "$T/src/a/containers" box 'services:
  box:
    image: docker.io/library/alpine:3
    cap_add: [NET_ADMIN]' 'version: 0.1.0
privileges:
  root: "because"
  cap_add: ""
  privileged: "not used"'
  validate a/box
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown privilege 'root'"* ]]
  [[ "$output" == *"container.yml: privileges.cap_add: give the reason"* ]]
  [[ "$output" == *"warn"*"container.yml: privileges.privileged is declared but no service uses it"* ]]
}

@test "mounts: an unknown set, a relative target or an unknown service is an error" {
  define "$T/src/a/containers" box 'services:
  box:
    image: docker.io/library/alpine:3' 'version: 0.1.0
mounts:
  - set: everything
    target: /src
  - set: anfs-sources
    target: src
  - set: anfs-sources
    target: /src
    service: nope'
  validate a/box
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown set 'everything'"* ]]
  [[ "$output" == *"target must be an absolute path"* ]]
  [[ "$output" == *"no service 'nope'"* ]]
}

@test "mounts: anfs-sources mounts every source at <target>/<org>/<dir> (the sources layout), resolved, read-only" {
  add_source b
  define "$T/src/a/containers" box 'services:
  box:
    image: docker.io/library/alpine:3
  other:
    image: docker.io/library/alpine:3' 'version: 0.1.0
mounts:
  - set: anfs-sources
    target: /src'
  load_sources
  compose_flags a/box
  run cat "$(override_file a/box)"
  local a b
  a=$(cd -P "$T/src/a" && pwd); b=$(cd -P "$T/src/b" && pwd)
  [[ "$output" == *"- \"$a:/src/a/anfs:ro\""* ]]
  [[ "$output" == *"- \"$b:/src/b/anfs:ro\""* ]]
  # No service named: every compose service gets them
  [ "$(grep -c "$a:/src/a/anfs:ro" "$(override_file a/box)")" -eq 2 ]
}

@test "mounts: readonly false and a single service" {
  define "$T/src/a/containers" box 'services:
  box:
    image: docker.io/library/alpine:3
  other:
    image: docker.io/library/alpine:3' 'version: 0.1.0
mounts:
  - set: anfs-sources
    target: /work/
    service: box
    readonly: false'
  load_sources
  compose_flags a/box
  local a
  a=$(cd -P "$T/src/a" && pwd)
  [ "$(grep -c "\"$a:/work/a/anfs\"" "$(override_file a/box)")" -eq 1 ]
}

@test "snapshot: the active snapshot's image is pinned in the override" {
  define "$T/src/a/containers" db
  mkdir -p "$ANFS_PCM_STATE_HOME/snapshots/db"
  echo "app localhost/pcm-snapshot/db-app:before" > "$ANFS_PCM_STATE_HOME/snapshots/db/before"
  load_sources
  compose_flags a/db
  not grep -q 'image:' "$(override_file a/db)"

  echo before > "$ANFS_PCM_STATE_HOME/snapshots/db/active"
  compose_flags a/db
  grep -q 'image: "localhost/pcm-snapshot/db-app:before"' "$(override_file a/db)"
}
