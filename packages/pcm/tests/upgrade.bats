#!/usr/bin/env bats
# pcm upgrade and its -n (anfs-hsf3): a service's image tag against its registry, checked
# against its dependents' container.yml requires:, and the flow: pull, stop, back up, pin in
# local.env, the resource's upgrade hook, start, and a rollback when it fails. podman is a stub:
# `search --list-tags` prints $TAGS_FILE (none: the registry cannot be asked), `ps` finds db
# running while $RUNNING_FILE exists; compose is a script that records its arguments and makes
# or removes $RUNNING_FILE; varlock runs the command as is (local.env is exported by pcm first).
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/upgrade.bats

load helper
bats_require_minimum_version 1.5.0

setup() {
  pcm_setup
  add_source a
  OSTYPE=linux-gnu
  ANFS_PCM_ATTACHED_SERVICES=""
  ANFS_PCM_HEALTH_TIMEOUT=5
  COMPOSE_LOG="$T/compose.log" HOOK_LOG="$T/hook.log" RUNNING_FILE="$T/running" APP_RUNNING="$T/app.running"
  TAGS_FILE="$T/tags" PODMAN_LOG="$T/podman.log"
  export COMPOSE_LOG HOOK_LOG RUNNING_FILE
  : > "$COMPOSE_LOG"; : > "$HOOK_LOG"; : > "$PODMAN_LOG"
  mkdir -p "$T/bin"
  cat > "$T/bin/compose" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$COMPOSE_LOG"
case " $* " in
  *" up "*) touch "$RUNNING_FILE" ;;
  *" down "*) rm -f "$RUNNING_FILE" ;;
esac
EOF
  cat > "$T/bin/varlock" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  load) echo "DB_IMAGE=${DB_IMAGE:-docker.io/library/postgres}"; echo "DB_TAG=${DB_TAG:-18-alpine}"; exit 0 ;;
  run) while [[ $# -gt 0 && "$1" != -- ]]; do shift; done; shift
       : "${DB_IMAGE:=docker.io/library/postgres}" "${DB_TAG:=18-alpine}"; export DB_IMAGE DB_TAG
       exec "$@" ;;
esac
exit 1
EOF
  chmod +x "$T/bin/compose" "$T/bin/varlock"
  PATH="$T/bin:$PATH"
  RUNNER=("$T/bin/compose")

  # db: one image whose tag is DB_TAG (the schema's default 18-alpine); app depends on it
  define "$T/src/a/containers" db 'services:
  db:
    image: ${DB_IMAGE}:${DB_TAG}
    volumes:
      - ${ANFS_PCM_VOLUMES_DIR}/db:/data'
  printf '# @type=string\nDB_IMAGE=docker.io/library/postgres\n# @type=string\nDB_TAG=18-alpine\n# @required @type=string\nANFS_PCM_VOLUMES_DIR=\n' \
    > "$T/src/a/containers/db/.env.schema"
  printf 'version: 0.1.0\n' > "$T/src/a/containers/db/container.yml"
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on:
  db: {database: app}'
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\nrequires: {db: "17-18"}\n' > "$T/src/a/containers/app/container.yml"
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/db"
  echo old > "$ANFS_PCM_VOLUMES_DIR/db/data.txt"
  tags 17-alpine 18-alpine 18.4-alpine 18.7-alpine 19-alpine 19.0-alpine 19beta1-alpine latest
  load_sources
}

tags() { printf '%s\n' "$@" > "$TAGS_FILE"; }

# hook <name> <body>: an executable hook in db's directory that logs what it got first
hook() {
  printf '#!/usr/bin/env bash\necho "%s|$*|$DB_TAG|$ANFS_PCM_SERVICE|$ANFS_PCM_UPGRADE_DATA|$ANFS_PCM_UPGRADE_SOURCE|$ANFS_PCM_UPGRADE_FROM_IMAGE|$ANFS_PCM_UPGRADE_TO_IMAGE|${ANFS_PCM_UPGRADE_BACKUP:+backup}" >> "$HOOK_LOG"\n%s\n' \
    "$1" "$2" > "$T/src/a/containers/db/$1"
  chmod +x "$T/src/a/containers/db/$1"
}

podman() {
  echo "$*" >> "$PODMAN_LOG"
  case "$1" in
    search) [[ -f "$TAGS_FILE" ]] || return 125; cat "$TAGS_FILE" ;;
    unshare) shift; "$@" ;;  # rootless podman's user namespace: here, the command as is
    ps)
      if [[ -f "$RUNNING_FILE" && "$*" == *"label=io.pcm.name=db "* ]]; then
        if [[ "$*" == *"com.docker.compose.service"* ]]; then echo "db running"; else echo db_db_1; fi
      fi
      [[ ! -f "$APP_RUNNING" || "$*" != *"label=io.pcm.name=app "* ]] || echo app_app_1
      return 0 ;;
    inspect) [[ "$*" == *io.pcm.id* ]] && echo a/db; return 0 ;;
    pull|network|healthcheck|pod) [[ "$1 $2" != "pod exists" ]] || return 1; return 0 ;;
    *) return 1 ;;
  esac
}

# --- ranges -------------------------------------------------------------------------------------

@test "range_allows: a bound compares at its own precision; an open end is no bound" {
  range_allows 17-18 18
  range_allows 17-18 18.4
  range_allows 17-18 17
  not range_allows 17-18 19
  not range_allows 17-18 16.9
  range_allows 15- 19
  not range_allows 15- 14
  range_allows -18 9
  not range_allows -18 19
  range_allows 7.2- 9
  range_allows 7.2- 7.2.4
  not range_allows 7.2- 7.1
  range_allows 18 18.7
  not range_allows 18 19
  range_parse 14-18
  not range_parse "17 - 18"
  not range_parse abc
  not range_parse 18-17
}

# --- requires: in validate ----------------------------------------------------------------------

@test "validate: requires: is a known key; a range that does not parse and an unknown service are errors" {
  run pcm_validate container app </dev/null
  [ "$status" -eq 0 ]
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\nrequires: {db: "17 to 18", nosuch: "1-"}\n' > "$T/src/a/containers/app/container.yml"
  run pcm_validate container app </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"requires"$'\t'"fail"$'\t'*"requires: db: '17 to 18' is not a range"* ]]
  [[ "$output" == *"requires: nosuch: no such service"* ]]
}

@test "validate: requires: a service that is not in its depends_on is a warning" {
  define "$T/src/a/containers" lone
  printf 'version: 0.1.0\nrequires: {db: "17-18"}\n' > "$T/src/a/containers/lone/container.yml"
  run pcm_validate container lone </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"requires"$'\t'"warn"$'\t'*"requires: db is not in its depends_on"* ]]
}

# --- upgrade -n: the rows (once pcm outdated) ---------------------------------------------------

@test "upgrade -n: a newer major a dependent's range excludes is blocked, naming it; the newest allowed is the target" {
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '.services[0] | [.service, .status, .pinned, .target, .next, .latest, .source, .variable, .image] | join(" ")' <<< "$output")" == \
    "a/db blocked 18-alpine  19-alpine 18-alpine 18-alpine DB_TAG docker.io/library/postgres" ]
  [ "$(jq -c '.services[0].blocked_by' <<< "$output")" == '["a/app:17-18"]' ]
  [ "$(jq -c '.services[0].dependents' <<< "$output")" == '["a/app"]' ]
  [ "$(jq '.services[0].source_behind' <<< "$output")" == false ]
  grep -q 'search --list-tags' "$PODMAN_LOG"
  not grep -q '^pull' "$PODMAN_LOG"
}

@test "upgrade -n: no range against it, the newer major is the target; a pin at a minor's precision sees minors" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0] | [.status, .target] | join(" ")' <<< "$output")" == "major 19-alpine" ]
  mkdir -p "$_PCM_CONTAINERS_DIR/db"
  echo "DB_TAG=18.4-alpine" > "$_PCM_CONTAINERS_DIR/db/local.env"
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\nrequires: {db: "17-18"}\n' > "$T/src/a/containers/app/container.yml"
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0] | [.status, .pinned, .target, .latest, .next] | join(" ")' <<< "$output")" == \
    "blocked 18.4-alpine 18.7-alpine 18.7-alpine 19.0-alpine" ]
}

@test "upgrade -n: the source's pin behind this host's or the target is said, for every host" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"db"*"major"*"18-alpine"*"19-alpine"* ]]
  [[ "$stderr" == *"the source pins DB_TAG=18-alpine"*"19-alpine"* ]]
}

@test "upgrade -n: a registry that cannot be asked is unknown; current when nothing is newer" {
  rm -f "$TAGS_FILE"
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0].status' <<< "$output")" == unknown ]
  tags 17-alpine 18-alpine
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0].status' <<< "$output")" == current ]
}

@test "upgrade -n: every service with a tag variable; one without is not a row" {
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.services[].service] | join(" ")' <<< "$output")" == "a/db" ]
}

# --- upgrade -n and the refusals ----------------------------------------------------------------

@test "upgrade -n: the row and the hook's upgrade_check lines; nothing changed" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  hook upgrade 'exit 0'
  hook upgrade_check 'echo "dump the 18 cluster"; echo "restore into 19"'
  run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"major"*"19-alpine"* ]]
  [[ "$output" == *"dump the 18 cluster"* && "$output" == *"restore into 19"* ]]
  [[ "$output" == *"next: pcm upgrade db"* ]]
  [ ! -e "$_PCM_CONTAINERS_DIR/db/local.env" ]
  [ ! -s "$COMPOSE_LOG" ]
  grep -q '^upgrade_check|18-alpine 19-alpine|' "$HOOK_LOG"
  not grep -q '^upgrade|' "$HOOK_LOG"
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0].target' <<< "$output")" == 19-alpine ]
  [ "$(jq -c '.steps' <<< "$output")" == '["dump the 18 cluster","restore into 19"]' ]
}

@test "upgrade: a target a dependent's range excludes is refused, naming it; nothing changed" {
  hook upgrade 'exit 0'
  run --separate-stderr cli_run upgrade -y --to 19-alpine db </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"a/app requires db 17-18"* ]]
  [ ! -e "$_PCM_CONTAINERS_DIR/db/local.env" ]
  [ ! -s "$COMPOSE_LOG" ]
  [ ! -s "$HOOK_LOG" ]
}

@test "upgrade: with every newer major blocked and nothing else newer, it says so and exits 1" {
  tags 18-alpine 19-alpine
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"19-alpine"*"a/app requires db 17-18"* ]]
}

@test "upgrade: a new major without an upgrade hook is refused" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no upgrade hook"* ]]
  [ ! -s "$COMPOSE_LOG" ]
}

@test "upgrade: refused while a dependent runs" {
  echo "DB_TAG=18.4-alpine" > "$T/pin"; mkdir -p "$_PCM_CONTAINERS_DIR/db"; mv "$T/pin" "$_PCM_CONTAINERS_DIR/db/local.env"
  touch "$APP_RUNNING"
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"app"*"pcm down"* ]]
  [ "$(cat "$_PCM_CONTAINERS_DIR/db/local.env")" == "DB_TAG=18.4-alpine" ]
}

@test "upgrade: without -y and no terminal, it asks for -y (exit 77)" {
  echo "DB_TAG=18.4-alpine" > "$T/pin"; mkdir -p "$_PCM_CONTAINERS_DIR/db"; mv "$T/pin" "$_PCM_CONTAINERS_DIR/db/local.env"
  run --separate-stderr cli_run upgrade db </dev/null
  [ "$status" -eq 77 ]
  [ ! -s "$COMPOSE_LOG" ]
}

@test "upgrade: nothing newer is nothing to do" {
  tags 17-alpine 18-alpine
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Nothing to upgrade"* ]]
  [ ! -s "$COMPOSE_LOG" ]
}

# --- the flow -----------------------------------------------------------------------------------

@test "upgrade, a minor without a hook: pulled, stopped, backed up, pinned in local.env, started" {
  mkdir -p "$_PCM_CONTAINERS_DIR/db"
  printf 'OTHER=1\nDB_TAG=18.4-alpine\n' > "$_PCM_CONTAINERS_DIR/db/local.env"
  touch "$RUNNING_FILE"
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$_PCM_CONTAINERS_DIR/db/local.env")" == $'OTHER=1\nDB_TAG=18.7-alpine' ]
  grep -q '^pull docker.io/library/postgres:18.7-alpine' "$PODMAN_LOG"
  grep -q ' down' "$COMPOSE_LOG"
  grep -q ' up -d' "$COMPOSE_LOG"
  [ -f "$RUNNING_FILE" ]
  local bk
  bk=$(ls -d "$ANFS_PCM_DATA_HOME"/upgrades/db/18.4-alpine-*)
  [ "$(cat "$bk/data/data.txt")" == old ]
  [[ "$output" == *"Upgraded db 18.4-alpine → 18.7-alpine"* ]]
  [[ "$output" == *"next: pcm up app"* ]]
}

@test "upgrade, a major with a hook: the hook runs stopped, with the new pin, the tags and pcm's env" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  hook upgrade 'echo new > "$ANFS_PCM_UPGRADE_DATA/data.txt"'
  [ ! -f "$RUNNING_FILE" ]
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$HOOK_LOG")" == "upgrade|18-alpine 19-alpine|19-alpine|db|$ANFS_PCM_VOLUMES_DIR/db||docker.io/library/postgres:18-alpine|docker.io/library/postgres:19-alpine|backup" ]
  [ "$(cat "$_PCM_CONTAINERS_DIR/db/local.env")" == "DB_TAG=19-alpine" ]
  [ "$(cat "$ANFS_PCM_VOLUMES_DIR/db/data.txt")" == new ]
  [ -f "$RUNNING_FILE" ]
}

@test "upgrade: a hook that fails is rolled back: the data, the pin and the old version started" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  hook upgrade 'echo broken > "$ANFS_PCM_UPGRADE_DATA/data.txt"; echo "it went wrong" >&2; exit 3'
  touch "$RUNNING_FILE"
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 1 ]
  [ "$(cat "$ANFS_PCM_VOLUMES_DIR/db/data.txt")" == old ]
  [ ! -e "$_PCM_CONTAINERS_DIR/db/local.env" ]
  local bk
  bk=$(ls -d "$ANFS_PCM_DATA_HOME"/upgrades/db/18-alpine-*)
  [ "$(cat "$bk/failed-data/data.txt")" == broken ]
  [ -f "$RUNNING_FILE" ]
  [ "$(grep -c ' up -d' "$COMPOSE_LOG")" -eq 1 ]
  [[ "$output" == *"failed"* ]]
  [[ "$output$stderr" == *"it went wrong"* ]]
  [[ "$output" == *"back on 18-alpine"* ]]
}

@test "upgrade: rollback restores a pin local.env had" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  mkdir -p "$_PCM_CONTAINERS_DIR/db"
  printf 'DB_TAG=18-alpine\nOTHER=1\n' > "$_PCM_CONTAINERS_DIR/db/local.env"
  hook upgrade 'exit 1'
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 1 ]
  [ "$(cat "$_PCM_CONTAINERS_DIR/db/local.env")" == $'DB_TAG=18-alpine\nOTHER=1' ]
}

@test "upgrade --from DIR --from-tag: the hook gets the dir and the old tag; the target is the pin" {
  hook upgrade 'exit 0'
  mkdir -p "$T/old17"
  run --separate-stderr cli_run upgrade -y --from "$T/old17" --from-tag 17-alpine db </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$HOOK_LOG")" == "upgrade|17-alpine 18-alpine|18-alpine|db|$ANFS_PCM_VOLUMES_DIR/db|$(cd "$T/old17" && pwd -P)|docker.io/library/postgres:17-alpine|docker.io/library/postgres:18-alpine|backup" ]
  [ ! -e "$_PCM_CONTAINERS_DIR/db/local.env" ]
  [ -d "$T/old17" ]
}

@test "upgrade --from: needs --from-tag and a directory" {
  run --separate-stderr cli_run upgrade -y --from "$T/nosuch" --from-tag 17-alpine db </dev/null
  [ "$status" -eq 64 ]
  mkdir -p "$T/old17"
  run --separate-stderr cli_run upgrade -y --from "$T/old17" db </dev/null
  [ "$status" -eq 64 ]
}

@test "upgrade: an upgrade_check that fails stops the run before anything changes" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  hook upgrade 'exit 0'
  hook upgrade_check 'echo "a 19 cluster is there already" >&2; exit 1'
  run --separate-stderr cli_run upgrade -y db </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"a 19 cluster is there already"* ]]
  [ ! -s "$COMPOSE_LOG" ]
  not grep -q '^upgrade|' "$HOOK_LOG"
}

# --- support: endoflife.date (anfs-pzce); curl is helper.bash's, serving $T/eol ------------------

# eol <product> <cycle>:<eol>[:<latest>]...: endoflife.date's answer for <product>
eol() {
  local p="$1" c out="" cycle e l
  shift
  for c in "$@"; do
    IFS=: read -r cycle e l <<< "$c"
    [[ "$e" == true || "$e" == false ]] || e="\"$e\""
    out+="${out:+,}{\"cycle\":\"$cycle\",\"releaseDate\":\"2020-01-01\",\"eol\":$e,\"latest\":\"${l:-$cycle.9}\"}"
  done
  mkdir -p "$T/eol"
  echo "[$out]" > "$T/eol/$p.json"
}

@test "upgrade -n: SUPPORT from the pin's cycle at endoflife.date (its name, one tag variable); the note says an ended one" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  eol db 19:2031-11-01 18:2030-11-01 17:2001-11-08 1:true
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '.services[0] | [.support, .product, .cycle, .eol] | join(" ")' <<< "$output")" == "supported db 18 2030-11-01" ]
  grep -qx "https://eol.invalid/api/db.json" "$T/curl.log"
  mkdir -p "$_PCM_CONTAINERS_DIR/db"
  echo "DB_TAG=17-alpine" > "$_PCM_CONTAINERS_DIR/db/local.env"
  run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"db"*"major"*"ended"*"17-alpine"* ]]
  [[ "$stderr" == *"db: 17-alpine is out of support since 2001-11-08 (db 17): pcm upgrade db"* ]]
}

@test "upgrade -n: lifecycle.product maps it; the longest cycle a version starts with; unknown when endoflife.date cannot be asked" {
  printf 'version: 0.1.0\nlifecycle: {product: postgresql}\n' > "$T/src/a/containers/db/container.yml"
  eol postgresql 2026.5:2026-11-01 2026:2099-01-01 18:2030-11-01
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0] | [.product, .cycle, .support] | join(" ")' <<< "$output")" == "postgresql 18 supported" ]
  mkdir -p "$_PCM_CONTAINERS_DIR/db"
  echo "DB_TAG=2026.5.3" > "$_PCM_CONTAINERS_DIR/db/local.env"
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$(jq -r '.services[0] | [.cycle, .support] | join(" ")' <<< "$output")" == "2026.5 ended" ]
  touch "$T/eol/down"
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '.services[0].support' <<< "$output")" == unknown ]
}

@test "upgrade -n: no such product at endoflife.date is no SUPPORT; several tag variables and no map ask for none" {
  ANFS_JSON=true run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '.services[0] | [.support, .product] | join("|")' <<< "$output")" == "|" ]
  # a second tag variable: the name is no longer a guess at either
  define "$T/src/a/containers" db 'services:
  db:
    image: ${DB_IMAGE}:${DB_TAG}
  side:
    image: docker.io/library/alpine:${SIDE_TAG}'
  printf '# @type=string\nDB_IMAGE=docker.io/library/postgres\n# @type=string\nDB_TAG=18-alpine\n# @type=string\nSIDE_TAG=3\n' > "$T/src/a/containers/db/.env.schema"
  : > "$T/curl.log"
  load_sources
  run lifecycle_product a/db DB_TAG 2
  [ -z "$output" ]
  printf 'version: 0.1.0\nlifecycle: {product: {DB_TAG: postgresql}}\n' > "$T/src/a/containers/db/container.yml"
  [ "$(lifecycle_product a/db DB_TAG 2)" == postgresql ]
  [ -z "$(lifecycle_product a/db SIDE_TAG 2)" ]
}

@test "upgrade -n: what it learned goes to STATE, dated, merged over what was there" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  eol db 18:2030-11-01 17:2001-11-08
  mkdir -p "$ANFS_PCM_STATE_HOME"
  echo '{"services":{"a/other":{"checked":"x","at":1,"rows":[]}}}' > "$ANFS_PCM_STATE_HOME/outdated.json"
  run --separate-stderr cli_run upgrade -n db </dev/null
  [ "$status" -eq 0 ]
  local f="$ANFS_PCM_STATE_HOME/outdated.json"
  [ "$(jq -r '.services["a/db"].rows[0] | [.variable, .pinned, .status, .target, .support, .cycle] | join(" ")' "$f")" == "DB_TAG 18-alpine major 19-alpine supported 18" ]
  [ "$(jq -r '.products.db.cycles | map(.cycle + "=" + .eol) | join(" ")' "$f")" == "18=2030-11-01 17=2001-11-08" ]
  [[ "$(jq -r '.services["a/db"].checked' "$f")" == 20[0-9][0-9]-*Z ]]
  [ "$(jq -r '.services | keys | join(" ")' "$f")" == "a/db a/other" ]
}

@test "validate: out of support and out of date from STATE, never asking; a held pin and a tree's say nothing" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  eol db 18:2030-11-01 17:2001-11-08
  mkdir -p "$_PCM_CONTAINERS_DIR/db"
  echo "DB_TAG=17-alpine" > "$_PCM_CONTAINERS_DIR/db/local.env"
  # nothing learned yet: an ok row
  run pcm_validate container db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"support"$'\t'"ok"* ]]
  run cli_run upgrade -n db </dev/null
  : > "$T/curl.log"
  run pcm_validate container db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"support"$'\t'"warn"$'\t'"db: 17-alpine is out of support since 2001-11-08 (db 17)"* ]]
  [[ "$output" == *"support"$'\t'"warn"$'\t'"db: 17-alpine is out of date (19-alpine)"* ]]
  [ ! -s "$T/curl.log" ]
  # the pin changed since: support from the cycles still; out of date waits for the next check
  echo "DB_TAG=18-alpine" > "$_PCM_CONTAINERS_DIR/db/local.env"
  run pcm_validate container db </dev/null
  [[ "$output" == *"support"$'\t'"ok"* ]]
  echo "DB_TAG=17-alpine" > "$_PCM_CONTAINERS_DIR/db/local.env"
  printf 'version: 0.1.0\nlifecycle: {hold: "the data is not migrated yet"}\n' > "$T/src/a/containers/db/container.yml"
  run pcm_validate container db </dev/null
  [[ "$output" == *"support"$'\t'"ok"* ]]
  printf 'version: 0.1.0\n' > "$T/src/a/containers/db/container.yml"
  load_sources
  _pcm_static=1 _pcm_v_n=0
  _ANFS_VALIDATE_TREE=x check_support a/db
  [ "$_pcm_v_n" -eq 0 ]
  check_support a/db >/dev/null 2>&1
  [ "$_pcm_v_n" -gt 0 ]
}

@test "validate: a result older than ANFS_PCM_OUTDATED_MAX_AGE days is said, not fetched" {
  printf 'version: 0.1.0\ndepends_on: {db: {database: app}}\n' > "$T/src/a/containers/app/container.yml"
  eol db 18:2030-11-01
  run cli_run upgrade -n db </dev/null
  local f="$ANFS_PCM_STATE_HOME/outdated.json"
  jq '.services["a/db"].at = 1 | .products.db.at = 1' "$f" > "$f.t" && mv "$f.t" "$f"
  : > "$T/curl.log"
  run pcm_validate container db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"support"$'\t'"warn"$'\t'"db: what pcm upgrade -n learned is "*" days old"* ]]
  [ ! -s "$T/curl.log" ]
}

@test "validate: lifecycle: a map of product and hold; a product that is no id, a variable it lacks, an unknown key are errors" {
  printf 'version: 0.1.0\nlifecycle: {product: postgresql, hold: "a reason"}\n' > "$T/src/a/containers/db/container.yml"
  run pcm_validate container db </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"lifecycle"$'\t'"ok"* ]]
  printf 'version: 0.1.0\nlifecycle: {product: "Post Gres", when: 1}\n' > "$T/src/a/containers/db/container.yml"
  run pcm_validate container db </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"lifecycle.product: an endoflife.date id"* ]]
  [[ "$output" == *"lifecycle.when: unknown (product, hold)"* ]]
  printf 'version: 0.1.0\nlifecycle: {product: {NOPE_TAG: postgresql}}\n' > "$T/src/a/containers/db/container.yml"
  run pcm_validate container db </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"lifecycle.product.NOPE_TAG: no image tag variable NOPE_TAG"* ]]
  printf 'version: 0.1.0\nlifecycle: postgresql\n' > "$T/src/a/containers/db/container.yml"
  run pcm_validate container db </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"lifecycle: is a map"* ]]
}
