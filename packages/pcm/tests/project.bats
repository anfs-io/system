#!/usr/bin/env bats
# pcm's project files (units/machines/07): any Compose file, found from here upwards, is a project:
# @/<project> inside pcm, compose project <project>, its services <project>/<service>; its
# volumes its own; a container.yml beside it, its depends_on into the catalog; init, -a. podman is a stub that records its
# calls; the compose runner is a script that records its arguments.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/project.bats

load helper

setup() {
  pcm_setup
  add_source a
  OSTYPE=linux-gnu
  ANFS_PCM_ATTACHED_SERVICES=""
  CALLS="$T/podman.calls" COMPOSE_LOG="$T/compose.log"
  export COMPOSE_LOG
  : > "$CALLS"
  : > "$COMPOSE_LOG"
  mkdir -p "$T/bin"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\nexit 0\n' > "$T/bin/compose"
  chmod +x "$T/bin/compose"
  RUNNER=("$T/bin/compose")
  PS_JSON='[]'
  P="$T/work/My App"
  mkdir -p "$P/src"
  unset _PCM_FILE
}

podman() {
  echo "$*" >> "$CALLS"
  case "$1" in
    ps) [[ "$*" != *"--format json"* ]] || echo "$PS_JSON"; return 0 ;;
    pod) [[ "$2" != exists ]]; return ;;
    volume|network) return 0 ;;
    *) return 1 ;;
  esac
}

DEFAULT_PROJECT='services:
  web:
    image: docker.io/library/nginx:alpine
  cache:
    image: docker.io/library/valkey:8
    volumes: ["data:/data"]
volumes:
  data: {}'
project() {
  printf '%s\n' "${2:-$DEFAULT_PROJECT}" > "$1/${3:-compose.yml}"
}

@test "found from here upwards, as Compose's files; named for its directory or name:; not at \$HOME, not in a resource" {
  project "$P"
  cd "$P/src"
  load_sources
  [ "$ANFS_PCM_PROJECT" = myapp ]
  [ "$PCM_PROJECT_FILE" = "$(cd -P "$P" && pwd)/compose.yml" ]
  # compose.yaml is Compose's first choice
  project "$P" "services: {x: {image: a}}" compose.yaml
  load_sources
  [ "$PCM_PROJECT_FILE" = "$(cd -P "$P" && pwd)/compose.yaml" ]
  # name: overrides the directory
  project "$P" "name: shop
services: {x: {image: a}}" compose.yaml
  load_sources
  [ "$ANFS_PCM_PROJECT" = shop ]
  # -f (_PCM_FILE) names one, a directory its file
  mkdir -p "$T/other"
  project "$T/other" "services: {y: {image: a}}" docker-compose.yml
  _PCM_FILE="$T/other" load_sources
  [ "$ANFS_PCM_PROJECT" = other ]
  _PCM_FILE="$T/nope.yml" run load_sources
  [ "$status" -eq 1 ]
  [[ "$output" == *"nope.yml: no such file (-f, _PCM_FILE)"* ]]
  # nothing at $HOME counts
  project "$HOME" "services: {h: {image: a}}"
  mkdir -p "$HOME/x"
  cd "$HOME/x"
  load_sources
  [ -z "$ANFS_PCM_PROJECT" ]
  # a resource's directory is the catalog's
  define "$T/src/a/containers" app
  cd "$T/src/a/containers/app"
  load_sources
  [ -z "$ANFS_PCM_PROJECT" ]
  # a checkout's container (containers/<name>/ with a container.yml) is a resource, not a project
  mkdir -p "$T/co/containers/def" && project "$T/co/containers/def" && touch "$T/co/containers/def/container.yml"
  cd "$T/co/containers/def"
  load_sources
  [ -z "$ANFS_PCM_PROJECT" ]
  # a project with a container.yml beside its file is still a project
  mkdir -p "$T/mine" && project "$T/mine" && echo 'depends_on: [postgres]' > "$T/mine/container.yml"
  cd "$T/mine"
  load_sources
  [ "$ANFS_PCM_PROJECT" = mine ]
}

@test "names: the project, <project>/<service>, a plain name of the file's first; the rest the catalog's" {
  define "$T/src/a/containers" web
  define "$T/src/a/containers" postgres
  project "$P"
  cd "$P"
  load_sources
  [ "$(canon myapp)" = @/myapp ]
  [ "$(canon @/myapp)" = @/myapp ]
  [ "$(canon myapp/cache)" = @/myapp ]
  [ "$(canon web)" = @/myapp ]
  [ "$(project_svc web)" = web ]
  [ "$(project_svc myapp/cache)" = cache ]
  [ -z "$(project_svc myapp)" ]
  [ "$(canon a/web)" = a/web ]
  [ "$(canon postgres)" = a/postgres ]
  run canon myapp/nope
  [ "$status" -ne 0 ]
  [ "$(svc_dir @/myapp)" = "$(cd -P "$P" && pwd)" ]
  [ "$(compose_file @/myapp)" = "$PCM_PROJECT_FILE" ]
  [ "$(svc_volumes @/myapp)" = "$ANFS_PCM_DATA_HOME/projects/myapp" ]
  [ "$(svc_volumes a/web)" = "$ANFS_PCM_VOLUMES_DIR/web" ]
  [ "$(pcm_state_dir @/myapp)" = "$ANFS_PCM_STATE_HOME/projects/myapp" ]
  [ "$(override_file @/myapp)" = "$ANFS_PCM_CACHE_HOME/projects/myapp.override.yml" ]
  # outside the directory the catalog's web is web
  cd "$T"
  load_sources
  [ "$(canon web)" = a/web ]
}

@test "up: none named is the project, as compose project <project>; a service of it is compose's argument" {
  project "$P"
  cd "$P/src"
  load_sources
  run cli_run up </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  local f
  f=$(cd -P "$P" && pwd)/compose.yml
  [ "$(tail -n1 "$COMPOSE_LOG")" = "-p myapp -f $f -f $ANFS_PCM_CACHE_HOME/projects/myapp.override.yml up -d" ]
  [ "$(yq '.services.web.labels["io.pcm.id"]' "$ANFS_PCM_CACHE_HOME/projects/myapp.override.yml")" = @/myapp ]
  [ "$(yq '.services.cache.labels["io.pcm.name"]' "$ANFS_PCM_CACHE_HOME/projects/myapp.override.yml")" = myapp ]
  run cli_run up web myapp/cache </dev/null
  [ "$status" -eq 0 ]
  [[ "$(tail -n1 "$COMPOSE_LOG")" == *" up -d web cache" ]]
  run cli_run down </dev/null
  [ "$status" -eq 0 ]
  # outside a project, a service is needed
  cd "$T"
  load_sources
  run cli_run up </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"up needs a <service>; or run it where a compose.yml is"* ]]
}

@test "build: none named is the project; <project>/<service> is compose's argument" {
  project "$P" 'services:
  web:
    build: .
  tests:
    build: {context: ., dockerfile: Tests.Containerfile}'
  cd "$P/src"
  load_sources
  run cli_run build </dev/null
  [ "$status" -eq 0 ]
  local f
  f=$(cd -P "$P" && pwd)/compose.yml
  [ "$(tail -n1 "$COMPOSE_LOG")" = "-p myapp -f $f -f $ANFS_PCM_CACHE_HOME/projects/myapp.override.yml build" ]
  [[ "$output" =~ @/myapp\ +built ]]
  run cli_run build myapp/tests </dev/null
  [ "$status" -eq 0 ]
  [[ "$(tail -n1 "$COMPOSE_LOG")" == *" build tests" ]]
}

@test "validate: a project's volumes are Compose's, its variables its .env; only an anonymous volume is refused" {
  project "$P" 'services:
  web:
    image: docker.io/library/nginx:${TAG:-alpine}
    volumes: ["data:/data", "./conf:/etc/nginx/conf.d:ro", "/srv/x:/x"]
volumes:
  data: {}'
  cd "$P"
  load_sources
  run pcm_validate container </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  # a project's rows are of its file
  [[ "$output" == *"$PCM_PROJECT_FILE"$'\t'"volumes"$'\t'"ok"* ]]
  [[ "$output" != *$'\t'"fail"$'\t'* ]]
  [[ "$output" != *"container.yml"* ]]
  project "$P" 'services:
  web:
    image: docker.io/library/nginx:alpine
    volumes: ["/data"]'
  run pcm_validate container </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"anonymous volume; name it (a top-level volumes: entry, made as <project>_<name>)"* ]]
}

@test "validate: a variable in another's default is refused with its line (podman-compose cannot read it); \$\$ and comments are not" {
  project "$P" 'services:
  web:
    image: docker.io/library/nginx:alpine
    # ${A:-${B}} in a comment is nothing
    command: ["sh", "-c", "echo $${A:-$${B}}"]
    volumes:
      - ${DATA:-${HOME}/x}:/data
    environment:
      E: ${A:-${B}/y}'
  cd "$P"
  load_sources
  run pcm_validate container </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"compose.yml line 7: '- \${DATA:-\${HOME}/x}:/data' has a variable in another's default, which podman-compose cannot read"* ]]
  [[ "$output" == *"compose.yml line 9: 'E: \${A:-\${B}/y}'"* ]]
  [[ "$output" != *"line 4"* && "$output" != *"line 5"* ]]
}

@test "depends_on: a project's container.yml names anything in the catalog; nothing in the catalog finds the project" {
  add_source b
  define "$T/src/b/containers" postgres
  define "$T/src/a/containers" app 'services:
  app: {image: docker.io/library/alpine:3}' 'version: 0.1.0
depends_on: [web]'
  project "$P" 'services:
  web: {image: docker.io/library/nginx:alpine}'
  printf 'depends_on: [postgres]\n' > "$P/container.yml"
  cd "$P"
  load_sources
  [ "$ANFS_PCM_PROJECT" = myapp ]
  [ "$(manifest_file @/myapp)" = "$(cd -P "$P" && pwd)/container.yml" ]
  [ "$(declared_deps @/myapp)" = postgres ]
  [ "$(dep_canon @/myapp postgres)" = b/postgres ]
  run dep_canon a/app web
  [ "$status" -ne 0 ]
}

@test "validate: a project without a container.yml, and with one (no version needed); an x-pcm in its file is refused" {
  define "$T/src/a/containers" postgres
  project "$P" 'services:
  web: {image: docker.io/library/nginx:alpine}'
  cd "$P"
  load_sources
  run pcm_validate container </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" != *"no container.yml"* ]]
  # one beside it: read, its keys checked, version not required
  printf 'depends_on: [postgres]\nservices: {web: {optional: true}}\n' > "$P/container.yml"
  run pcm_validate container </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" != *"version: is required"* ]]
  [ "$(optional_services @/myapp)" = web ]
  printf 'depends_on: [postgres]\nrouting: {}\n' > "$P/container.yml"
  run pcm_validate container </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"container.yml: unknown key 'routing'"* ]]
  # pcm's keys are never read from the Compose file
  rm "$P/container.yml"
  project "$P" 'services:
  web: {image: docker.io/library/nginx:alpine}
x-pcm:
  depends_on: [postgres]'
  load_sources
  [ -z "$(declared_deps @/myapp)" ]
  run pcm_validate container </dev/null
  echo "$output"
  [ "$status" -eq 1 ]
  [[ "$output" == *"compose.plain"$'\t'"fail"$'\t'"compose.yml: x-pcm.depends_on is container.yml's: move it to container.yml's depends_on:"* ]]
}

@test "list and ps: in a project only its services, <project>/<service>; -a everything" {
  define "$T/src/a/containers" postgres
  project "$P"
  cd "$P"
  load_sources
  PS_JSON='[{"Id":"1","Names":["myapp-web-1"],"State":"running","Status":"Up","Image":"nginx","Labels":{"io.pcm.id":"@/myapp","io.pcm.name":"myapp","io.pcm.source":"@","com.docker.compose.service":"web"}},
    {"Id":"2","Names":["postgres-db-1"],"State":"running","Status":"Up","Image":"pg","Labels":{"io.pcm.id":"a/postgres","io.pcm.name":"postgres","io.pcm.source":"a","com.docker.compose.service":"db"}}]'
  ANFS_JSON=true run cli_run list </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[] | .container + ":" + .status] | join(",")' <<< "$output")" = "myapp/cache:,myapp/web:running" ]
  [ "$(yq -p json -r '.[0].from' <<< "$output")" = "$(anfs_display "$PCM_PROJECT_FILE")" ]
  ANFS_JSON=true run cli_run list -a </dev/null
  [ "$(yq -p json -r '[.[] | .container] | join(",")' <<< "$output")" = "myapp/cache,myapp/web,a/postgres" ]
  ANFS_JSON=true run cli_run ps </dev/null
  echo "$output"
  [ "$(yq -p json -r '[.[] | .name + ":" + .service] | join(",")' <<< "$output")" = "myapp/web:web" ]
  ANFS_JSON=true run cli_run ps -a </dev/null
  [ "$(yq -p json -r '[.[] | .name] | join(",")' <<< "$output")" = "myapp/web,postgres" ]
  # outside the project its containers are still <project>/<service>
  cd "$T"
  load_sources
  ANFS_JSON=true run cli_run ps </dev/null
  [ "$(yq -p json -r '[.[] | .name + ":" + .from] | join(",")' <<< "$output")" = "myapp/web:project,postgres:source/a" ]
}

@test "remove: a project's data is never the catalog's of its name; snapshots are the catalog's" {
  project "$P"
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/myapp"
  touch "$ANFS_PCM_VOLUMES_DIR/myapp/keep"
  cd "$P"
  load_sources
  run cli_run remove -y myapp </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [ -f "$ANFS_PCM_VOLUMES_DIR/myapp/keep" ]
  run cli_run "snapshot create" myapp </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"myapp is a project: its volumes are podman's"* ]]
}

@test "init: a starter compose.yml that is a project; never over one" {
  mkdir -p "$T/fresh"
  cd "$T/fresh"
  run cli_run init </dev/null
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(yq '.services.nginx.image' compose.yml)" = docker.io/library/nginx:alpine ]
  load_sources
  [ "$ANFS_PCM_PROJECT" = fresh ]
  run pcm_validate container </dev/null
  [ "$status" -eq 0 ]
  run cli_run init </dev/null
  [ "$status" -eq 73 ]
  rm compose.yml
  run cli_run init --name db docker.io/library/postgres:17 </dev/null
  [ "$(yq '.services.db.image' compose.yml)" = docker.io/library/postgres:17 ]
}
