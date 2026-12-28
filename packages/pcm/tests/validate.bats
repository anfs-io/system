#!/usr/bin/env bats
# Validation rules that need neither podman nor varlock (pcm validate is static; a stub
# where a test of installation validate says so).
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  add_source a
}

# Validate service id $1 in the current shell; the errors are in $output via run
validate() {
  load_sources
  run validate_services "$@"
}

@test "a plain resource is valid" {
  define "$T/src/a/containers" plain
  validate a/plain
  [ "$status" -eq 0 ]
}

@test "variables without an .env.schema are an error" {
  define "$T/src/a/containers" vars 'services:
  app:
    image: ${IMAGE}'
  validate a/vars
  [ "$status" -eq 1 ]
  [[ "$output" == *"uses variables but there is no .env.schema"* ]]
}

@test "volumes: bind under ANFS_PCM_VOLUMES_DIR/<name> is fine, anything else is an error" {
  define "$T/src/a/containers" vols "services:
  app:
    image: docker.io/library/alpine:3
    volumes:
      - $ANFS_PCM_VOLUMES_DIR/vols/data:/data
      - ./conf:/conf:ro
      - named:/named
      - /anon
      - /etc:/host-etc
      - ./rw:/rw"
  validate a/vols
  [ "$status" -eq 1 ]
  [[ "$output" != *"/data"* ]]
  [[ "$output" != *"/conf"* ]]
  [[ "$output" == *"named volume 'named'"* ]]
  [[ "$output" == *"anonymous volume"* ]]
  [[ "$output" == *"'/etc' is outside"* ]]
  [[ "$output" == *"'./rw' is outside"* ]]
}

@test "volumes: the rule uses the name, not the source" {
  define "$T/src/a/containers" pg "services:
  db:
    image: docker.io/library/alpine:3
    volumes:
      - $ANFS_PCM_VOLUMES_DIR/pg:/var/lib/data"
  validate a/pg
  [ "$status" -eq 0 ]
}

@test "depends_on: unknown dependency is an error" {
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [ghost]'
  validate a/app
  [[ "$output" == *"unknown service 'ghost'"* ]]
}

@test "depends_on: the same name twice is an error" {
  add_source b
  define "$T/src/a/containers" db
  define "$T/src/b/containers" db
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on:
    db: {}
    b/db: {}'
  validate a/app
  [[ "$output" == *"depends on 'db' twice"* ]]
}

@test "depends_on: a cycle is an error" {
  define "$T/src/a/containers" one 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [two]'
  define "$T/src/a/containers" two 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [one]'
  validate a/one
  [[ "$output" == *"dependency cycle"* ]]
}

@test "dependencies resolve in the service's own source or a lower one, and dependents are found" {
  add_source b
  define "$T/src/b/containers" db
  define "$_PCM_CONTAINERS_DIR" db
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db]'
  load_sources
  # local/db is higher than a: the dependency rule (lib/anfs/resolve.sh) passes it by
  [ "$(dep_ids a/app)" = "b/db" ]
  [ "$(service_dependents b/db)" = "a/app" ]
  [ -z "$(service_dependents local/db)" ]
  # a local service may depend on anything below it
  define "$_PCM_CONTAINERS_DIR" mine 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db]'
  [ "$(dep_ids local/mine)" = "local/db" ]
}

@test "depends_on: a dependency only a higher-priority source has is an error, saying so" {
  add_source b
  define "$T/src/a/containers" db
  define "$T/src/b/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db]'
  validate b/app
  [ "$status" -eq 1 ]
  [[ "$output" == *"'db' is a/db, above b"* ]]
  define "$T/src/b/containers" app2 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [a/db]'
  validate b/app2
  [ "$status" -eq 1 ]
  [[ "$output" == *"'a/db' is a/db, above b"* ]]
}

@test "dependents are found when the dependency is not the last one listed" {
  define "$T/src/a/containers" db
  define "$T/src/a/containers" cache
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db, cache]'
  load_sources
  [ "$(service_dependents a/db)" = "a/app" ]
  [ "$(service_dependents a/cache)" = "a/app" ]
}

@test "up: a host port held by another program refuses with its name; podman's own and a running service's are fine" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:3
    ports:
      - "127.0.0.1:9292:9292"'
  load_sources
  port_holders() { [[ "$1" == 9292 ]] && printf '%s\n' "${HOLDERS[@]}"; }
  HOLDERS=("ruby 4242")
  run check_ports_free a/web
  [ "$status" -eq 1 ]
  [[ "$output" == *"not starting web: host port 9292 is in use by ruby (pid 4242)"* ]]
  HOLDERS=("gvproxy 10" "rootlessport 11" "pasta.avx2 12")
  run check_ports_free a/web
  [ "$status" -eq 0 ]
  HOLDERS=("ruby 4242")
  project_containers() { echo web_app_1; }
  run check_ports_free a/web
  [ "$status" -eq 0 ]
}

# --- pcm validate and installed (the validate group's rows) -----------------------------

@test "container validate: a row a rule, ok ones too; a fail exits 1" {
  define "$T/src/a/containers" plain
  define "$T/src/a/containers" bad 'services:
  app:
    image: docker.io/library/alpine:3
    volumes: [named:/data]'
  load_sources
  run pcm_validate container a/plain
  [ "$status" -eq 0 ]
  [[ "$output" == *"a/plain"$'\t'"volumes"$'\t'"ok"$'\t'* ]]
  [[ "$output" == *"a/plain"$'\t'"x-pcm.depends_on"$'\t'"ok"$'\t'* ]]
  run pcm_validate container a/bad
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/bad"$'\t'"volumes"$'\t'"fail"$'\t'"services.app.volumes /data: named volume 'named'"* ]]
}

@test "container validate: static: .env.schema's plain defaults, no varlock; a function's value is up's to check" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:${TAG}
    ports: ["${PORT}:80"]
    volumes:
      - ${DATA}:/data
      - ${PICKED}:/picked'
  printf 'TAG=3\nPORT=8080\nDATA=${ANFS_PCM_VOLUMES_DIR}/web/data\nPICKED=exec('"'"'./where'"'"')\n' > "$T/src/a/containers/web/.env.schema"
  define "$T/src/a/containers" other 'services:
  app:
    image: docker.io/library/alpine:3
    ports: ["8080:80"]'
  varlock() { echo "varlock ran" >&2; return 1; }
  load_sources
  run pcm_validate container a/web
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"varlock ran"* ]]
  [[ "$output" == *"a/web"$'\t'"volumes"$'\t'"ok"* ]]
  [[ "$output" == *"a/web"$'\t'"ports"$'\t'"warn"$'\t'"host port 8080 is also published by a/other"* ]]
}

@test "container validate: .env.schema's shape, and a variable it does not declare" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:${TAG}
    environment:
      A: ${UNDECLARED}
      B: ${WITH:-default}'
  printf '# @defaultRequired=false\nTAG=3\nnot a line\n' > "$T/src/a/containers/web/.env.schema"
  load_sources
  run pcm_validate container a/web
  [ "$status" -eq 1 ]
  [[ "$output" == *"env.schema"$'\t'"fail"$'\t'".env.schema line 3: 'not a line' is not NAME=value"* ]]
  [[ "$output" == *"env.schema"$'\t'"warn"$'\t'"compose.yml uses \${UNDECLARED} with no default"* ]]
  [[ "$output" != *"WITH"* ]]
}

@test "container validate: a checkout's container by its directory; its dependencies resolve beside it" {
  mkdir -p "$T/co/containers"
  define "$T/co/containers" db
  define "$T/co/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db]'
  load_sources
  run pcm_validate container "$T/co/containers/app"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"$T/co/containers/app"$'\t'"x-pcm.depends_on"$'\t'"ok"* ]]
  run pcm_validate container "$T/co/containers/nope"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is no container"* ]]
}

@test "installation validate: the env through varlock; nothing named is what this host has data for" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:${TAG}'
  echo 'TAG=' > "$T/src/a/containers/web/.env.schema"
  load_sources
  run pcm_validate installed
  [ "$status" -eq 0 ]
  [[ "$output" == *"pcm"$'\t'"installed"$'\t'"skip"* ]]
  varlock() { [[ "$1" == load && "${2:-}" == --format ]] && return 1; echo "TAG is required" >&2; return 1; }
  run pcm_validate installed a/web
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/web"$'\t'"env"$'\t'"fail"$'\t'"env does not pass .env.schema"* ]]
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/web"
  run pcm_validate installed
  [[ "$output" == *"a/web"$'\t'"env"$'\t'"fail"* ]]
}
