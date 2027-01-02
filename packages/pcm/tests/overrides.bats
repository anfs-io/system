#!/usr/bin/env bats
# container.yml's overrides: a resource's own compose files, picked by its env, merged after compose.yml
# (telemetry's grafana-socket.${GRAFANA_SOCKET}.yml). podman is stubbed (helper.bash), so
# nothing runs; the variables come from the environment (env_value's first place), except in
# the varlock test.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/overrides.bats

load helper

setup() {
  pcm_setup
  add_source a
  unset SOCK
}

# A resource app (compose services web, db) whose override is pick.${SOCK}.yml
define_app() {
  define "$T/src/a/containers" app 'services:
  web:
    image: docker.io/library/nginx:alpine
  db:
    image: docker.io/library/alpine:3' 'version: 0.1.0
overrides:
  - pick.${SOCK}.yml'
  D="$T/src/a/containers/app"
  printf 'services:\n  web:\n    ports:\n      - "127.0.0.1:18080:80"\n' > "$D/pick.false.yml"
  printf 'services:\n  web:\n    volumes:\n      - ${ANFS_PCM_VOLUMES_DIR}/app/run:/run/app:U\n' > "$D/pick.true.yml"
  load_sources
}

# FLAGS' files, one a line
flag_files() {
  local i
  for ((i = 1; i < ${#FLAGS[@]}; i += 2)); do echo "${FLAGS[$i]}"; done
}

@test "compose_flags: the override the env picks goes between compose.yml and pcm's" {
  define_app
  SOCK=false compose_flags a/app
  run flag_files
  [ "${lines[0]}" = "$D/compose.yml" ]
  [ "${lines[1]}" = "$D/pick.false.yml" ]
  [ "${lines[2]}" = "$(override_file a/app)" ]
  [ "${#lines[@]}" -eq 3 ]
  SOCK=true compose_flags a/app
  run flag_files
  [ "${lines[1]}" = "$D/pick.true.yml" ]
}

@test "compose_flags: a resource without overrides is compose.yml and pcm's override, as before" {
  define "$T/src/a/containers" plain
  load_sources
  compose_flags a/plain
  run flag_files
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "$T/src/a/containers/plain/compose.yml" ]
}

@test "compose_flags: a missing override file fails, naming it" {
  define_app
  SOCK=maybe run compose_flags a/app
  [ "$status" -ne 0 ]
  [[ "$output" == *"no pick.maybe.yml beside its compose.yml"* ]]
}

@test "the merged readers: ports and mounts come from the picked file only" {
  define_app
  export SOCK=false
  run service_ports a/app
  [ "$output" = 18080 ]
  run service_mounts a/app
  [ -z "$output" ]
  export SOCK=true
  run service_ports a/app
  [ -z "$output" ]
  run service_mounts a/app
  [ "$output" = 'web|bind|${ANFS_PCM_VOLUMES_DIR}/app/run|/run/app|false' ]
}

@test "validate: the picked file's mounts and privileges are checked as compose.yml's" {
  define_app
  printf 'services:\n  web:\n    privileged: true\n    volumes:\n      - /etc:/host-etc\n' > "$D/pick.true.yml"
  export SOCK=true
  run v_rows check_volumes a/app
  [[ "$output" == *"services.web.volumes /host-etc: '/etc' is outside"* ]]
  run v_rows check_privileges a/app
  [[ "$output" == *"services.web uses privileged; declare it"* ]]
  export SOCK=false
  VALIDATE_ERRORS=0
  check_volumes a/app 2>/dev/null
  check_privileges a/app 2>/dev/null
  [ "$VALIDATE_ERRORS" -eq 0 ]
}

@test "validate: an override must be beside compose.yml, exist, and hold only services' settings" {
  define_app
  export SOCK=false
  VALIDATE_ERRORS=0
  check_overrides a/app 2>/dev/null
  [ "$VALIDATE_ERRORS" -eq 0 ]

  SOCK=nope run v_rows check_overrides a/app
  [[ "$output" == *"there is no pick.nope.yml beside compose.yml"* ]]
  SOCK=../x run v_rows check_overrides a/app
  [[ "$output" == *"must name a compose file beside compose.yml"* ]]

  printf 'x-pcm:\n  allow_mounts: [/]\nvolumes:\n  v: {}\nservices:\n  cache:\n    image: docker.io/library/redis:7\n  web:\n    image: docker.io/library/nginx:1\n' > "$D/pick.false.yml"
  run v_rows check_overrides a/app
  [[ "$output" == *"pick.false.yml has top-level 'x-pcm'"* ]]
  [[ "$output" == *"pick.false.yml has top-level 'volumes'"* ]]
  [[ "$output" == *"has service 'cache', which compose.yml does not"* ]]
  [[ "$output" == *"sets services.web's image or build"* ]]
}

@test "validate: a resource with a plain override and no variables is valid" {
  define "$T/src/a/containers" fixed 'services:
  web:
    image: docker.io/library/nginx:alpine' 'version: 0.1.0
overrides: [extra.yml]'
  printf 'services:\n  web:\n    environment:\n      A: "1"\n' > "$T/src/a/containers/fixed/extra.yml"
  load_sources
  run validate_services a/fixed
  [ "$status" -eq 0 ]
  printf 'services:\n  web:\n    volumes:\n      - /var:/var\n' > "$T/src/a/containers/fixed/extra.yml"
  run validate_services a/fixed
  [ "$status" -ne 0 ]
  [[ "$output" == *"'/var' is outside"* ]]
}

@test "validate (varlock): the schema's default picks the file, local.env another" {
  command -v varlock >/dev/null 2>&1 || skip "varlock is not installed"
  define_app
  printf '# @defaultSensitive=false @defaultRequired=infer\n# ---\n# @type=enum(true, false)\nSOCK=false\n# @required @type=string\nANFS_PCM_VOLUMES_DIR=\n' > "$D/.env.schema"
  run validate_services a/app
  [ "$status" -eq 0 ]
  load_env a/app
  run service_ports a/app
  [ "$output" = 18080 ]
  mkdir -p "$_PCM_CONTAINERS_DIR/app"
  echo SOCK=true > "$_PCM_CONTAINERS_DIR/app/local.env"
  unset "RESOLVED_ENV_a_app"
  load_env a/app
  run service_ports a/app
  [ -z "$output" ]
  compose_flags a/app
  run flag_files
  [ "${lines[1]}" = "$D/pick.true.yml" ]
}
