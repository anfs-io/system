#!/usr/bin/env bats
# pcm run (units/pcm/01-run): a one-off container from a container resource, through compose
# run with the one-off's override; what it starts first; the one-off label the other commands
# filter on; remove deleting one-offs; and pcm show's mounts format (podman 6). podman is a stub
# that records its calls; the compose runner is a script that records its arguments.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/run.bats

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
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\nexit "${FAKE_RC:-0}"\n' > "$T/bin/compose"
  chmod +x "$T/bin/compose"
  RUNNER=("$T/bin/compose")
  # RUNNING: compose services with a running container of their own; ONEOFFS: one-off names;
  # SHOWN: a pcm id whose container `pcm show` finds running; SHOWN_ROWS: its containers rows
  # (name, state, ExitedAt, Status, ports; tab-separated, \t and \n escapes)
  RUNNING="" ONEOFFS="" SHOWN="" SHOWN_ROWS=""
  # POD, VOLUMES, NETWORKS: what podman has of the project with its containers gone (pcm down)
  POD="" POD_RC="" VOLUMES="" NETWORKS=""
}

podman() {
  echo "$*" >> "$CALLS"
  case "$1" in
    ps)
      local s
      if [[ "$*" == *"--format json"* ]]; then
        [[ -z "$SHOWN" ]] || printf '[{"Id":"1","Names":["%s_app_1"],"State":"running","Status":"Up","Labels":{"io.pcm.id":"%s"}}]\n' "${SHOWN#*/}" "$SHOWN"
      elif [[ "$*" == *"label=io.pcm.oneoff "* ]]; then
        [[ -z "$ONEOFFS" ]] || printf '%s\n' $ONEOFFS
      elif [[ "$*" == *"com.docker.compose.service="* ]]; then
        for s in $RUNNING; do [[ "$*" != *"com.docker.compose.service=$s "* ]] || echo "app_${s}_1"; done
      elif [[ -n "$SHOWN" && "$*" == *"{{.ExitedAt}}"* ]]; then
        printf '%b' "${SHOWN_ROWS:-${SHOWN#*/}_app_1\\trunning\\t-62135596800\\tUp 2 hours\\t\\n}"
      elif [[ -n "$SHOWN" && "$*" == *"label=io.pcm.name=${SHOWN#*/} "* && "$*" == *"{{.Names}}"* ]]; then
        echo "${SHOWN#*/}_app_1"
      fi
      return 0 ;;
    inspect)
      [[ "$2" == --format ]] && printf '%s' "$3" > "$T/inspect.format"
      return 0 ;;
    pod)
      # POD: the project's pod exists; POD_RC: what `pod exists` returns otherwise (125: podman fails)
      if [[ "$2" == exists ]]; then [[ -z "$POD" ]] || return 0; return "${POD_RC:-1}"; fi
      return 0 ;;
    volume|network)
      if [[ "$2" == ls ]]; then
        if [[ "$1" == volume ]]; then [[ -z "$VOLUMES" ]] || printf '%s\n' $VOLUMES
        else [[ -z "$NETWORKS" ]] || printf '%s\n' $NETWORKS; fi
      fi
      return 0 ;;
    rm|rmi) return 0 ;;
    unshare) shift; command "$@" ;;
    *) return 1 ;;
  esac
}

# The compose line of the one-off (the last one)
run_line() { tail -n1 "$COMPOSE_LOG"; }
run_override() { yq "$1" "$ANFS_PCM_CACHE_HOME/$2.run.override.yml"; }

@test "usage: a service is needed and must exist" {
  define "$T/src/a/containers" app
  load_sources
  run cli_run run </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"usage: pcm run"* ]]
  run cli_run run ghost -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown service 'ghost'"* ]]
  [ ! -s "$COMPOSE_LOG" ]
}

@test "the compose line: the one-off's override, a name, --no-deps, --rm, -T without a terminal" {
  define "$T/src/a/containers" app
  load_sources
  run cli_run run app -- echo hi </dev/null
  [ "$status" -eq 0 ]
  local re='^-p app -f [^ ]*/a/containers/app/compose\.yml -f [^ ]*/app\.run\.override\.yml run --name app-run-[0-9a-f]{6} --no-deps --rm -T app echo hi$'
  [[ "$(run_line)" =~ $re ]]
}

@test "options: undeclared ones are the command's, --keep keeps it, -u is the user, no command runs the service's" {
  define "$T/src/a/containers" app
  load_sources
  run cli_run run app ls -la </dev/null
  [[ "$(run_line)" == *" --rm -T app ls -la" ]]
  run cli_run run --keep app -- sh -c 'exit 0' </dev/null
  [ "$status" -eq 0 ]
  [[ "$(run_line)" == *" --no-deps -T app sh -c exit 0" ]]
  [[ "$(run_line)" != *--rm* ]]
  [[ "$output" =~ kept\ app-run-[0-9a-f]{6}\ \(pcm\ remove\ app ]]
  run cli_run run -u bob app </dev/null
  [[ "$(run_line)" == *" --no-deps --rm -u bob -T app" ]]
}

# settings_app: app with a schema (APP_MODE, APP_SRC, a secret APP_KEY), varlock a script that
# runs the command, and compose one that logs the run's APP_MODE and APP_SRC
settings_app() {
  define "$T/src/a/containers" app
  printf '# @type=string\nAPP_MODE=dev\n# @type=string\nAPP_SRC=/tmp\n# @sensitive @type=string\nAPP_KEY=insecure\n# @required @type=string\nANFS_PCM_VOLUMES_DIR=\n' \
    > "$T/src/a/containers/app/.env.schema"
  printf '#!/usr/bin/env bash\ncase "$1" in\n  load) exit 0 ;;\n  run) while [[ $# -gt 0 && "$1" != -- ]]; do shift; done; shift; exec "$@" ;;\nesac\nexit 1\n' > "$T/bin/varlock"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\nprintf "mode=%%s src=%%s\\n" "${APP_MODE-unset}" "${APP_SRC-unset}" >> "$COMPOSE_LOG.env"\n' > "$T/bin/compose"
  chmod +x "$T/bin/varlock" "$T/bin/compose"
  PATH="$T/bin:$PATH"
  load_sources
}

@test "--setting: a variable the schema declares reaches the run, over local.env and the environment" {
  settings_app
  mkdir -p "$_PCM_CONTAINERS_DIR/app"
  printf 'APP_MODE=from-local\n' > "$_PCM_CONTAINERS_DIR/app/local.env"
  APP_SRC=from-env run cli_run run app --setting APP_MODE=ci --setting "APP_SRC=/src/a b" -- true </dev/null
  [ "$status" -eq 0 ]
  [ "$(tail -n1 "$COMPOSE_LOG.env")" = "mode=ci src=/src/a b" ]
  # the option is pcm's, never compose's
  [[ "$(run_line)" != *setting* ]]
  # without it: local.env's, and the environment's
  APP_SRC=from-env run cli_run run app -- true </dev/null
  [ "$(tail -n1 "$COMPOSE_LOG.env")" = "mode=from-local src=from-env" ]
}

@test "--setting: refused before anything runs: undeclared, a secret, pcm's own, not NAME=VALUE (field errors)" {
  settings_app
  run cli_run run app --setting NOPE=1 -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"app's .env.schema declares no NOPE"* ]]
  run cli_run run app --setting APP_KEY=x -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"APP_KEY is a secret"* ]]
  run cli_run run app --setting ANFS_PCM_VOLUMES_DIR=/x -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"ANFS_PCM_VOLUMES_DIR is pcm's to set"* ]]
  run cli_run run app --setting APP_MODE -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"a setting is NAME=VALUE, not 'APP_MODE'"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  # under --json the last line is the field's error (the toolkit API's message)
  ANFS_JSON=1 run cli_run run app --setting NOPE=1 -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "${lines[-1]}" == '{"error":"app'"'"'s .env.schema declares no NOPE","field":"setting","code":"unknown"}' ]]
}

@test "the exit status is the command's" {
  define "$T/src/a/containers" app
  load_sources
  FAKE_RC=3 run cli_run run app -- false </dev/null
  [ "$status" -eq 3 ]
}

@test "a command's non-zero exit: its status, without podman compose's own Error: executing line" {
  define "$T/src/a/containers" app
  load_sources
  printf '#!/usr/bin/env bash\necho "the command said no" >&2\necho "Error: executing /opt/homebrew/bin/podman-compose -p app run --rm -T app false: exit status 3" >&2\nexit 3\n' > "$T/bin/compose"
  run cli_run run app -- false </dev/null
  [ "$status" -eq 3 ]
  [[ "$output" == *"the command said no"* ]]
  [[ "$output" != *"Error: executing"* ]]
}

@test "a built image not there yet is built first, quietly (the run's log; -v shows it); one that is there is not" {
  export ANFS_STATE_HOME="$T/anfs/state"
  define "$T/src/a/containers" app 'services:
  app:
    build: .'
  load_sources
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\n[[ "$*" != *" build "* ]] || echo "STEP 1/9: FROM alpine"\n' > "$T/bin/compose"
  run cli_run run app -- true </dev/null
  [ "$status" -eq 0 ]
  [[ "$(sed -n 1p "$COMPOSE_LOG")" == *" build app" ]]
  [[ "$(run_line)" == *" run --name app-run-"* ]]
  [[ "$output" == *"building app of a/app"* ]]
  [[ "$output" != *"STEP 1/9"* ]]
  grep -q "STEP 1/9" "$T"/anfs/state/runs/pcm-*.log
  ANFS_VERBOSE=1 run cli_run run app -- true </dev/null
  [[ "$output" == *"    STEP 1/9"* ]]
  # there: podman has app_app (podman-compose's name for it)
  podman() { echo "$*" >> "$CALLS"; [[ "$1 $2 $3" == "image exists app_app" ]]; }
  : > "$COMPOSE_LOG"
  run cli_run run app -- true </dev/null
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$COMPOSE_LOG")" -eq 1 ]
}

@test "build: the services with build:, a line each, compose's output in the run's log; pulled ones are skipped" {
  export ANFS_STATE_HOME="$T/anfs/state"
  define "$T/src/a/containers" app 'services:
  app:
    build: .'
  define "$T/src/a/containers" stock
  echo "version: 0.1.0" | tee "$T/src/a/containers/app/container.yml" > "$T/src/a/containers/stock/container.yml"
  load_sources
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\necho "compose noise"\n' > "$T/bin/compose"
  run cli_run build app stock --no-cache </dev/null
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^\ \ a/app\ +built$ ]]
  [[ "${lines[1]}" =~ ^\ \ a/stock\ +skipped\ +\(nothing\ to\ build ]]
  [[ "$output" != *"compose noise"* ]]
  [ "$(wc -l < "$COMPOSE_LOG")" -eq 1 ]
  [[ "$(cat "$COMPOSE_LOG")" =~ ^-p\ app\ -f\ [^\ ]*/compose\.yml\ -f\ [^\ ]*/app\.override\.yml\ build\ --no-cache$ ]]
  run cli_run build </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"build needs a <service>"* ]]
}

@test "-s: the only compose service by default; several need one; an unknown one is an error" {
  define "$T/src/a/containers" app 'services:
  web:
    image: docker.io/library/alpine:3
  worker:
    image: docker.io/library/alpine:3'
  load_sources
  run cli_run run app -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"several compose services; pick one with -s: web worker"* ]]
  run cli_run run app -s nope -- true </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"no compose service 'nope' (it has: web worker)"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  run cli_run run app -s worker -- true </dev/null
  [ "$status" -eq 0 ]
  [[ "$(run_line)" == *" -T worker true" ]]
}

@test "the one-off's override: io.pcm.oneoff and pcm's labels; the service's own is not written" {
  define "$T/src/a/containers" app
  load_sources
  run cli_run run app -- true </dev/null
  [ "$(run_override '.services.app.labels["io.pcm.oneoff"]' app)" = true ]
  [ "$(run_override '.services.app.labels["io.pcm.id"]' app)" = a/app ]
  [ "$(run_override '.services.app.labels["io.pcm.name"]' app)" = app ]
  [ ! -e "$ANFS_PCM_CACHE_HOME/app.override.yml" ]
}

@test "an ingress service: no ingress labels on the one-off, and its proxy is not started" {
  define "$T/src/a/containers" traefik 'services:
  proxy:
    image: docker.io/library/alpine:3
x-pcm:
  provides: proxy'
  printf '#!/usr/bin/env bash\nfor a in "$@"; do echo "test.$a"; done\n' > "$T/src/a/containers/traefik/labels"
  chmod +x "$T/src/a/containers/traefik/labels"
  define "$T/src/a/containers" app 'services:
  web:
    image: docker.io/library/alpine:3
x-pcm:
  ingress:
    port: 3000'
  load_sources
  [ "$(dep_ids a/app)" = a/traefik ]
  run cli_run run app -- true </dev/null
  [ "$status" -eq 0 ]
  [ "$(run_override '.services.web.labels["io.pcm.ingress"]' app)" = null ]
  [ "$(run_override '.services.web.labels | keys | map(select(test("^test"))) | length' app)" = 0 ]
  not grep -q -- '-p traefik' "$COMPOSE_LOG"
}

@test "x-pcm.depends_on: a dependency not running is started first, as up starts it" {
  define "$T/src/a/containers" db
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db]'
  load_sources
  run cli_run run app -- true </dev/null
  [ "$status" -eq 0 ]
  [[ "$(sed -n 1p "$COMPOSE_LOG")" =~ ^-p\ db\ .*\ up\ -d$ ]]
  [[ "$(run_line)" == "-p app "*" run --name app-run-"* ]]
}

@test "compose depends_on: a sibling not running is started with the service's override; a running one is not" {
  define "$T/src/a/containers" app 'services:
  web:
    image: docker.io/library/alpine:3
    depends_on: [db]
  db:
    image: docker.io/library/alpine:3'
  load_sources
  run cli_run run app -s web -- true </dev/null
  [ "$status" -eq 0 ]
  [[ "$(sed -n 1p "$COMPOSE_LOG")" =~ ^-p\ app\ -f\ [^\ ]*/compose\.yml\ -f\ [^\ ]*/app\.override\.yml\ up\ -d\ db$ ]]
  [[ "$output" == *"starting db of a/app (required by web)"* ]]
  [ "$(wc -l < "$COMPOSE_LOG")" -eq 2 ]
  : > "$COMPOSE_LOG"
  RUNNING=db
  run cli_run run app -s web -- true </dev/null
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$COMPOSE_LOG")" -eq 1 ]
}

@test "the service's own containers leave one-offs out: project_containers, _box_container, pcm_containers" {
  define "$T/src/a/containers" app
  load_sources
  project_containers a/app -a
  _box_container a/app
  pcm_containers
  [ "$(grep -c -- 'label!=io.pcm.oneoff' "$CALLS")" -eq 3 ]
}

@test "remove: the one-offs go first and are in its summary; the run override goes" {
  define "$T/src/a/containers" app
  load_sources
  ONEOFFS="app-run-abc123 app-run-def456"
  mkdir -p "$ANFS_PCM_CACHE_HOME"
  touch "$ANFS_PCM_CACHE_HOME/app.run.override.yml"
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  # remove's summary (remove_summary), not show's detail view
  [[ "$output" == *$'\n  one-offs     app-run-abc123 app-run-def456\n'* ]]
  grep -qxF "rm -f app-run-abc123 app-run-def456" "$CALLS"
  [ ! -e "$ANFS_PCM_CACHE_HOME/app.run.override.yml" ]
}

@test "show: the kept one-offs are named" {
  define "$T/src/a/containers" app
  load_sources
  ONEOFFS="app-run-abc123"
  run cmd_show app
  [[ "$output" == *$'\nOne-offs:\n  - app-run-abc123'* ]]
}

@test "show: the mounts format binds the name before range (podman 6: \$ is the list of results)" {
  define "$T/src/a/containers" app
  load_sources
  SHOWN=a/app
  run cmd_show app
  [ "$status" -eq 0 ]
  [ "$(cat "$T/inspect.format")" = '{{$n := .Name}}{{range .Mounts}}{{$n}}	{{.Source}} -> {{.Destination}}{{if not .RW}} (ro){{end}}
{{end}}' ]
}

@test "show: an exited container podman gave no finish time is exited (unclean), others keep podman's Status" {
  define "$T/src/a/containers" app
  load_sources
  SHOWN=a/app
  SHOWN_ROWS='app_db_1\texited\t-62135596800\tExited (0) 292 years ago\t\napp_app_1\texited\t1790027654\tExited (143) 4 weeks ago\t0.0.0.0:80->80/tcp\napp_web_1\trunning\t-62135596800\tUp 2 hours\t\n'
  run cmd_show app
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nContainers:\n  - app_db_1  (exited (unclean))\n'* ]]
  [[ "$output" != *"292 years"* ]]
  [[ "$output" == *$'\n  - app_app_1  (Exited (143) 4 weeks ago; 0.0.0.0:80->80/tcp)\n'* ]]
  [[ "$output" == *$'\n  - app_web_1  (Up 2 hours)'* ]]
  ANFS_JSON=1 run cmd_show app
  [ "$(yq -p json -o json -I0 '.containers[1]' <<< "$output")" = '{"name":"app_app_1","status":"Exited (143) 4 weeks ago","ports":"0.0.0.0:80->80/tcp"}' ]
}

# A compose runner that, like podman-compose 1.6, runs `podman rmi` for down --rmi with the images
# of the project's containers, and with none prints podman's error (r-20261022-3)
rmi_runner() {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\n[[ " $* " != *" --rmi "* || -n "$BUILT" ]] || echo "Error: image name or ID must be specified" >&2\n' > "$T/bin/compose"
}

@test "remove: a stock image (no build:) asks compose for no --rmi; nothing from podman's rmi" {
  define "$T/src/a/containers" app
  load_sources
  rmi_runner
  SHOWN=a/app BUILT=""
  export BUILT
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error:"* ]]
  [[ "$output" != *"images "* ]]
  grep -q -- ' down --volumes --remove-orphans$' "$COMPOSE_LOG"
}

@test "remove: a built image goes with --rmi local while its containers exist; with none, no --rmi" {
  define "$T/src/a/containers" app 'services:
  app:
    build: .
    image: app'
  load_sources
  rmi_runner
  SHOWN=a/app BUILT=localhost/app
  export BUILT
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"  image        app  (built here; deleted)"* ]]
  grep -q -- ' down --volumes --remove-orphans --rmi local$' "$COMPOSE_LOG"
  : > "$COMPOSE_LOG"
  SHOWN="" BUILT=""
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error:"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  # already down, the image compose's down would have deleted goes all the same
  grep -qxF "rmi --ignore -f app" "$CALLS"
}

@test "remove: a built image image: names with a namespace is kept, as compose's down --rmi local keeps it, and said so" {
  define "$T/src/a/containers" app 'services:
  app:
    build: .
    image: localhost/app-tests:latest
  job:
    build: ./job'
  load_sources
  rmi_runner
  SHOWN=a/app BUILT=localhost/app
  export BUILT
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"  image        localhost/app-tests:latest  (kept: image: names it, which compose's down keeps; podman rmi localhost/app-tests:latest)"* ]]
  [[ "$output" == *"  image        app_job  (built here; deleted)"* ]]
  grep -q -- ' --rmi local$' "$COMPOSE_LOG"
  # only the named one: no --rmi (podman-compose's rmi of nothing is an error)
  define "$T/src/a/containers" app 'services:
  app:
    build: .
    image: localhost/app-tests:latest'
  : > "$COMPOSE_LOG"
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  grep -q -- ' down --volumes --remove-orphans$' "$COMPOSE_LOG"
}

# A compose runner that, like podman-compose 1.6, stops and removes every container it defines and
# the pod whether they exist or not, printing podman's errors when they don't (r-20261022-5)
down_runner() {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\n[[ -n "$UP" ]] || { for i in 1 2 3 4; do echo "Error: no container with name or ID \\"app_app_1\\" found: no such container" >&2; done; echo "Error: unable to find pod \\"pod_app\\": no such pod" >&2; }\n' > "$T/bin/compose"
}

@test "remove: already down, no compose down and no Error:; its pod, networks, volumes and data go" {
  define "$T/src/a/containers" app
  load_sources
  down_runner
  UP="" POD=1 VOLUMES="app_data" NETWORKS="app_default"
  export UP
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/app"
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error:"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  grep -qxF "pod rm -f pod_app" "$CALLS"
  grep -qxF "network rm -f app_default" "$CALLS"
  grep -qxF "volume rm -f app_data" "$CALLS"
  [ ! -d "$ANFS_PCM_VOLUMES_DIR/app" ]
}

@test "remove: already down with nothing left, podman is asked for nothing it does not have" {
  define "$T/src/a/containers" app
  load_sources
  down_runner
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error:"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  not grep -q " rm " "$CALLS"
}

@test "remove: running, compose down still runs" {
  define "$T/src/a/containers" app
  load_sources
  down_runner
  SHOWN=a/app UP=1
  export UP
  run cli_run remove -y app </dev/null
  [ "$status" -eq 0 ]
  grep -q -- ' down --volumes --remove-orphans$' "$COMPOSE_LOG"
  not grep -q "^pod " "$CALLS"
}

@test "remove: already down and podman fails, its error is not taken for nothing there; data kept" {
  define "$T/src/a/containers" app
  load_sources
  POD_RC=125
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/app"
  run cli_run remove -y app </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"its data is kept"* ]]
  [ -d "$ANFS_PCM_VOLUMES_DIR/app" ]
}

@test "down: already down, no compose down and no Error:; the pod goes, volumes only with -v" {
  define "$T/src/a/containers" app
  load_sources
  down_runner
  UP="" POD=1 VOLUMES="app_data"
  export UP
  run cli_run down app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"Error:"* ]]
  [[ "$output" == *"a/app"*"stopped"*"(it was not running)"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  grep -qxF "pod rm -f pod_app" "$CALLS"
  not grep -q "^volume rm" "$CALLS"
  run compose_command down -v app </dev/null
  [ "$status" -eq 0 ]
  grep -qxF "volume rm -f app_data" "$CALLS"
}

# units/cli/03 (06's A): pcm up and down as a person runs them say a line per service, a summary
# and next:; what podman compose prints is in the run's log (-v shows it)
@test "up: a line per service, the summary and next:; compose's output only in the run's log" {
  export ANFS_STATE_HOME="$T/anfs/state"
  define "$T/src/a/containers" db
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
x-pcm:
  depends_on: [db]'
  echo "version: 0.1.0" | tee "$T/src/a/containers/db/container.yml" > "$T/src/a/containers/app/container.yml"
  load_sources
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$COMPOSE_LOG"\necho "compose noise $*"\nexit "${FAKE_RC:-0}"\n' > "$T/bin/compose"
  run cli_run up app </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Starting a/app and 1 dependency" ]
  [[ "${lines[1]}" =~ ^\ \ a/db\ +started$ ]]
  [[ "${lines[2]}" =~ ^\ \ a/app\ +started$ ]]
  [[ "${lines[3]}" =~ ^Started\ 2\ services ]]
  [ "${lines[4]}" = "next: pcm logs app -f" ]
  [[ "$output" != *"compose noise"* ]]
  grep -q "compose noise" "$T"/anfs/state/runs/pcm-*.log
  # -v: compose's output too, indented
  ANFS_VERBOSE=1 run cli_run up app </dev/null
  [[ "$output" == *"    compose noise"* ]]
}

@test "up: a failed compose is the service's failed line, its last lines, the log and next: -v" {
  export ANFS_STATE_HOME="$T/anfs/state"
  define "$T/src/a/containers" app
  echo "version: 0.1.0" > "$T/src/a/containers/app/container.yml"
  load_sources
  printf '#!/usr/bin/env bash\necho "Error: image pull failed"\nexit 3\n' > "$T/bin/compose"
  run cli_run up app </dev/null
  [ "$status" -ne 0 ]
  [[ "${lines[0]}" =~ ^\ \ a/app\ +failed\ +podman\ compose\ up\ exited\ 3$ ]]
  [[ "$output" == *"  Error: image pull failed"* ]]
  [[ "$output" == *"log: "*"/runs/pcm-"*".log"* ]]
  [[ "$output" == *"Started 0 of 1 service"* ]]
  [[ "$output" == *"next: pcm up -v app" ]]
}

@test "down: a line per service" {
  export ANFS_STATE_HOME="$T/anfs/state"
  define "$T/src/a/containers" app
  load_sources
  RUNNING=app
  podman() { echo "$*" >> "$CALLS"; [[ "$1" != ps ]] || echo app_app_1; return 0; }
  run cli_run down app </dev/null
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^\ \ a/app\ +stopped$ ]]
  [ "${#lines[@]}" -eq 1 ]
}
