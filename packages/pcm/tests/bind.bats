#!/usr/bin/env bats
# pcm bind / pcm unbind (units/pcm/02-provision): a service's hooks for a consumer that
# is not a pcm resource. podman is a stub whose `ps` finds the service running when $T/running
# exists; the compose runner is a script that records its arguments and creates $T/running on up;
# varlock is a script that records its arguments and runs the hook with a schema variable set.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/bind.bats

load ../../core/tests/not  # not <command>: core/tests/not.bash

load helper
bats_require_minimum_version 1.5.0

setup() {
  pcm_setup
  add_source a
  OSTYPE=linux-gnu
  ANFS_PCM_ATTACHED_SERVICES=""
  ANFS_PCM_HEALTH_TIMEOUT=5
  CALLS="$T/podman.calls" COMPOSE_LOG="$T/compose.log" VARLOCK_LOG="$T/varlock.log"
  HOOK_LOG="$T/hook.log" RUNNING_FILE="$T/running"
  export COMPOSE_LOG VARLOCK_LOG HOOK_LOG RUNNING_FILE
  : > "$CALLS" ; : > "$COMPOSE_LOG" ; : > "$VARLOCK_LOG" ; : > "$HOOK_LOG"
  mkdir -p "$T/bin"
  cat > "$T/bin/compose" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$COMPOSE_LOG"
[[ " $* " != *" up "* ]] || touch "$RUNNING_FILE"
echo "compose says hello"
EOF
  cat > "$T/bin/varlock" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$VARLOCK_LOG"
case "$1" in
  load) echo "DB_SCHEMA_VAR=from-schema"; exit 0 ;;
  run) while [[ $# -gt 0 && "$1" != -- ]]; do shift; done; shift
       export DB_SCHEMA_VAR=from-schema; exec "$@" ;;
esac
exit 1
EOF
  chmod +x "$T/bin/compose" "$T/bin/varlock"
  PATH="$T/bin:$PATH"
  RUNNER=("$T/bin/compose")
  OTHER_ID=""   # the io.pcm.id a running container reports (another resource's)

  # The resource: one compose service, a schema, and hooks that record what they got
  define "$T/src/a/containers" db
  printf '# @type=string\nDB_SCHEMA_VAR=from-schema\n' > "$T/src/a/containers/db/.env.schema"
  hook bind 'echo "bind: working for $ANFS_PCM_DEPENDENT" >&2
echo "not a pair"
echo "URL=postgres://u:s3cret-value@db:5432/x"
echo "PASSWORD=s3cret-value"
echo "lower=ignored"'
  hook unbind 'echo "unbind: dropping for $ANFS_PCM_DEPENDENT"
echo "dropped" >&2'
  # what its hooks take and print (container.yml's bind:, manifest.sh)
  printf '%s\n' 'version: 0.1.0
bind:
  settings: {database: {type: string}}
  outputs: {URL: {sensitive: true}, PASSWORD: {sensitive: true}}' > "$T/src/a/containers/db/container.yml"
  load_sources
}

# hook <name> <body>: an executable hook in db's directory that logs its env and args first
hook() {
  printf '#!/usr/bin/env bash\nprintf "%%s|%%s|%%s|%%s|%%s\\n" "%s" "$ANFS_PCM_SERVICE" "$ANFS_PCM_PROJECT" "$ANFS_PCM_DEPENDENT" "$DB_SCHEMA_VAR $*" >> "$HOOK_LOG"\n%s\n' \
    "$1" "$2" > "$T/src/a/containers/db/$1"
  chmod +x "$T/src/a/containers/db/$1"
}

podman() {
  echo "$*" >> "$CALLS"
  case "$1" in
    ps) [[ -f "$RUNNING_FILE" && "$*" == *"label=io.pcm.name=db "* ]] && echo db_db_1; return 0 ;;
    inspect) [[ "$*" == *io.pcm.id* ]] && echo "${OTHER_ID:-a/db}"; return 0 ;;
    network|healthcheck) return 0 ;;
    *) return 1 ;;
  esac
}

@test "bind, running: the hook under varlock with pcm's env and the args; only KEY=VALUE on stdout" {
  touch "$RUNNING_FILE"
  run --separate-stderr cli_run bind db --as partitia/shop database=shop </dev/null
  [ "$status" -eq 0 ]
  [ "$output" == $'URL=postgres://u:s3cret-value@db:5432/x\nPASSWORD=s3cret-value' ]
  [[ "$stderr" == *"bind: working for partitia/shop"* ]]
  [[ "$stderr" == *"bound a/db for partitia/shop: URL PASSWORD"* ]]
  [ "$(cat "$HOOK_LOG")" == "bind|db|db|partitia/shop|from-schema database=shop" ]
  [[ "$(cat "$VARLOCK_LOG")" == *"run --inject vars --no-redact-stdout -- "*"/db/bind database=shop"* ]]
  [ ! -s "$COMPOSE_LOG" ]   # nothing started
}

@test "bind, stopped: started as up starts it (compose up -d), then bound" {
  run --separate-stderr cli_run bind db </dev/null
  [ "$status" -eq 0 ]
  grep -q -- ' up -d$' "$COMPOSE_LOG"
  [[ "$stderr" == *"compose says hello"* ]]   # compose's output is not the consumer's
  [ "$output" == $'URL=postgres://u:s3cret-value@db:5432/x\nPASSWORD=s3cret-value' ]
  [ "$(cat "$HOOK_LOG")" == "bind|db|db|external|from-schema " ]
}

@test "bind: --json is JSON Lines, the pairs its result (the note names the keys only)" {
  touch "$RUNNING_FILE"
  ANFS_JSON=true run --separate-stderr cli_run bind db </dev/null
  [ "$status" -eq 0 ]
  # stderr is the hook's own line only (the fixture's); pcm's lines are JSON on stdout
  [ "$stderr" == "bind: working for external" ]
  [ "${lines[0]}" == '{"note":"bound a/db for external: URL PASSWORD"}' ]
  [ "${lines[1]}" == '{"result":{"URL":"postgres://u:s3cret-value@db:5432/x","PASSWORD":"s3cret-value"}}' ]
}

@test "bind: no hook is an error, and nothing starts" {
  rm "$T/src/a/containers/db/bind"
  run cli_run bind db </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/db has no bind hook"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  [ ! -s "$HOOK_LOG" ]
}

@test "bind: a hook that fails prints nothing on stdout and exits 1" {
  hook bind 'echo "URL=half"; exit 3'
  touch "$RUNNING_FILE"
  run --separate-stderr cli_run bind db </dev/null
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"binding a/db for external failed"* ]]
}

@test "bind: refused while another resource of the name runs" {
  touch "$RUNNING_FILE"
  OTHER_ID=b/db
  run cli_run bind db </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"db is already running from b/db"* ]]
  [ ! -s "$HOOK_LOG" ]
}

@test "usage: a service, a known one, settings as key=value, a sane --as" {
  run cli_run bind </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"usage: pcm bind [--as NAME] [-n] <service> [setting...]"* ]]
  run cli_run bind ghost </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown service 'ghost'"* ]]
  run cli_run bind db notapair </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"not a key=value setting: 'notapair'"* ]]
  run cli_run unbind db --as 'two words' </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"--as"* ]]
  [ ! -s "$HOOK_LOG" ]
}

@test "unbind, running: the hook with the same env and args, its output on stderr" {
  touch "$RUNNING_FILE"
  run --separate-stderr cli_run unbind db --as smoke-test database=x </dev/null
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *"unbind: dropping for smoke-test"* ]]
  [ "$(cat "$HOOK_LOG")" == "unbind|db|db|smoke-test|from-schema database=x" ]
  # its stdout reaches a person: varlock redacts it (only the hooks pcm reads skip that)
  grep -q -- "run --inject vars -- .*/db/unbind" "$VARLOCK_LOG"
  not grep -q -- "--no-redact-stdout -- .*/db/unbind" "$VARLOCK_LOG"
  [ ! -s "$COMPOSE_LOG" ]
}

@test "unbind, stopped: not started, says what is left in place, exits 1" {
  run cli_run unbind db --as smoke-test database=x </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/db is not running; what it bound for smoke-test (database=x) is left in place"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  [ ! -s "$HOOK_LOG" ]
}

@test "unbind: no hook is an error" {
  rm "$T/src/a/containers/db/unbind"
  touch "$RUNNING_FILE"
  run cli_run unbind db </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/db has no unbind hook"* ]]
}

@test "the log: key names, never a value" {
  export ANFS_LOG=on ANFS_STATE_HOME="$T/anfs/state"
  touch "$RUNNING_FILE"
  run cli_run bind db --as smoke-test </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"s3cret-value"* ]]
  grep -q "bound a/db for smoke-test: URL PASSWORD" "$T/anfs/state/anfs.log"
  not grep -q "s3cret-value" "$T/anfs/state/anfs.log"
}

@test "up's binding is unchanged: a dependent gets ANFS_PCM_DB_* from the same hook" {
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on:
  db:
    database: app'
  load_sources
  touch "$RUNNING_FILE"
  PROVISIONED=()
  start_deps a/app
  [ "${PROVISIONED[*]}" == "ANFS_PCM_DB_URL=postgres://u:s3cret-value@db:5432/x ANFS_PCM_DB_PASSWORD=s3cret-value" ]
  [ "$(cat "$HOOK_LOG")" == "bind|db|db|app|from-schema database=app" ]
}

@test "a bound container sees its dependency's values: its compose renders ANFS_PCM_<DEP>_<KEY> (anfs-xgpo4)" {
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3
    environment:
      DATABASE_URL: ${ANFS_PCM_DB_URL}
      DB_PASSWORD: ${ANFS_PCM_DB_PASSWORD:-unset}' 'version: 0.1.0
depends_on:
  db:
    database: app'
  load_sources
  touch "$RUNNING_FILE"
  PROVISIONED=()
  start_deps a/app
  # what compose's interpolation reads: the environment pcm runs it in (in_service_dir)
  run in_service_dir a/app perl -pe 's/\$\{([A-Z_][A-Z0-9_]*)(?::-([^}]*))?\}/$ENV{$1} ne "" ? $ENV{$1} : $2/ge' compose.yml
  [ "$status" -eq 0 ]
  [[ "$output" == *"DATABASE_URL: postgres://u:s3cret-value@db:5432/x"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"DB_PASSWORD: s3cret-value"* ]]
}

# db's container.yml with a bind: (manifest.sh's bind_check), and a hook that reads its settings
declare_bind() {
  printf '%s\n' 'version: 0.1.0
bind:
  settings:
    database: {type: string, description: Its database, pattern: "^[a-z_]+$"}
    role: {type: string, enum: [owner, reader]}
    port: {type: integer}
    grant: {type: array, items: {type: string, enum: [select, insert]}}
    slug: {type: string, required: true}
  outputs:
    URL: {description: The URL, sensitive: true}
    PASSWORD: {description: Its password, sensitive: true}' > "$T/src/a/containers/db/container.yml"
  hook bind 'for arg in "$@"; do case "$arg" in database=*|role=*|port=*|grant=*|slug=*) ;; esac; done
echo "URL=postgres://u:s3cret-value@db:5432/x"
echo "PASSWORD=s3cret-value"'
}

@test "bind: a setting container.yml's bind: does not take, or a value it refuses, is a field error before anything starts" {
  declare_bind
  run cli_run bind db slug=s nope=1 </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"db's bind takes no setting 'nope' (container.yml's bind: database, role, port, grant, slug)"* ]]
  ANFS_JSON=true run --separate-stderr cli_run bind db slug=s database=Bad </dev/null
  [ "$status" -eq 64 ]
  [ "$(yq -p json -o json -I0 '[.field, .code]' <<< "$stderr")" = '["database","invalid"]' ]
  [[ "$(yq -p json -r .error <<< "$stderr")" == "db's database matches ^[a-z_]+\$" ]]
  run cli_run bind db slug=s role=admin </dev/null
  [[ "$output" == *"db's role is one of: owner reader"* ]]
  run cli_run bind db slug=s port=x </dev/null
  [[ "$output" == *"db's port is an integer"* ]]
  run cli_run bind db slug=s role=owner role=reader </dev/null
  [[ "$output" == *"db's role is given once (it is no array)"* ]]
  run cli_run bind db slug=s grant=drop </dev/null
  [[ "$output" == *"db's grant is one of: select insert"* ]]
  ANFS_JSON=true run --separate-stderr cli_run unbind db database=x </dev/null
  [ "$status" -eq 64 ]
  [ "$(yq -p json -o json -I0 '[.field, .code]' <<< "$stderr")" = '["slug","required"]' ]
  [ ! -s "$COMPOSE_LOG" ]
  [ ! -s "$HOOK_LOG" ]
  # what it declares runs; an array's setting may be given more than once
  touch "$RUNNING_FILE"
  run --separate-stderr cli_run bind db slug=s database=shop role=owner port=5 grant=select grant=insert </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$HOOK_LOG")" == "bind|db|db|external|from-schema slug=s database=shop role=owner port=5 grant=select grant=insert" ]
}

@test "up: a dependent's depends_on settings that its dependency's bind: does not take fail before the hook runs" {
  declare_bind
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on:
  db:
    slug: app
    database: app
    extra: 1'
  load_sources
  touch "$RUNNING_FILE"
  PROVISIONED=()
  run start_deps a/app
  [ "$status" -ne 0 ]
  [[ "$output" == *"app's depends_on: db's bind takes no setting 'extra'"* ]]
  [ ! -s "$HOOK_LOG" ]
}

@test "show: container.yml's bind:, as declared in --json, a line a setting and an output in the text" {
  declare_bind
  load_sources
  ANFS_JSON=true run cli_run show db </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '[.bind.settings.slug.required, .bind.outputs.URL.sensitive, (.bind.settings | keys)]' <<< "$output")" = '[true,true,["database","role","port","grant","slug"]]' ]
  run cli_run show db </dev/null
  [[ "$output" == *"Bind:"*"  setting slug (string, required)"*"  output URL (sensitive): The URL"* ]]
  [[ "$output" == *"  setting database (string): Its database"* ]]
}

@test "validate: a bind hook declares its bind:, takes what it declares, and a dependent's settings are what it takes" {
  rm "$T/src/a/containers/db/container.yml"
  load_sources
  run validate_services a/db
  [[ "$output" == *"a/db"*"bind"*"fail"*"it has a bind hook but container.yml declares no bind:"* ]]
  declare_bind
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on:
  db:
    slug: app
    role: admin'
  load_sources
  run validate_services a/db a/app
  [[ "$output" != *"a/db"*"bind "*"fail"* ]] || { echo "$output"; false; }
  [[ "$output" == *"a/app"*"bind.settings"*"fail"*"container.yml: depends_on.db: db's role is one of: owner reader"* ]]
  # the hook takes a key it does not declare; one it declares, the hook does not take
  hook bind 'for arg in "$@"; do
  case "$arg" in
    database=*|role=*) ;;
    port=*|grant=*) ;;
    other=*) ;;
  esac
done'
  printf '%s\n' 'version: 0.1.0
bind:
  settings:
    database: {type: strin}
    role: {wat: 1}
    port: {}
    grant: {}
    slug: {}
  outputs:
    url: {}' > "$T/src/a/containers/db/container.yml"
  load_sources
  run validate_services a/db
  [[ "$output" == *"bind.settings.database: type strin is one of string integer boolean array"* ]]
  [[ "$output" == *"bind.settings.role: unknown key wat"* ]]
  [[ "$output" == *"bind.outputs.url: an output is a KEY"* ]]
  [[ "$output" == *"bind.settings.slug: the bind hook does not take slug="* ]]
  [[ "$output" == *"the bind hook takes other= but container.yml's bind.settings does not declare it"* ]]
}

@test "completion: bind and unbind are commands, and take a service" {
  run cli_dispatch __complete "" </dev/null
  [[ "$output" == *$'\n'bind* && "$output" == *$'\n'unbind* ]]
  define "$_PCM_CONTAINERS_DIR" mine   # completion reads file names: the local source's here
  run cli_dispatch __complete bind "" </dev/null
  [[ "$output" == *mine* ]]
  run cli_dispatch __complete unbind "" </dev/null
  [[ "$output" == *mine* ]]
}

@test "the old names: pcm provision and deprovision name the new command; an old hook file fails validate" {
  # bin/pcm asks bind_old_form before dispatching
  grep -q '^bind_old_form "$cmd"$' "$PCM_PKG/home/.local/bin/pcm"
  run bind_old_form provision
  [ "$status" -eq 64 ]
  [[ "$output" == *"'pcm provision' is now 'pcm bind'"* ]]
  run bind_old_form deprovision
  [[ "$output" == *"'pcm deprovision' is now 'pcm unbind'"* ]]
  run bind_old_form bind
  [ "$status" -eq 0 ]
  hook provision 'echo URL=x'
  VALIDATE_ERRORS=0
  run v_rows check_old_hooks a/db
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/db"*"fail"*"its 'provision' hook is now 'bind' (rename the file: pcm help dependencies)"* ]]
}
