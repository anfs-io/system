#!/usr/bin/env bats
# A container's data in the organisation that runs it (anfs-384f5, planet): its volumes under
# organizations/<org>/containers/<name>/volumes, its definition recorded beside them; and
# pcm __migrate, which moves tools/pcm/volumes there: -n changes nothing, a second run nothing,
# --check refuses while one runs (podman is the helper's function: nothing real is reached).
# Run: bats packages/pcm/tests/

load helper
bats_require_minimum_version 1.5.0

setup() {
  pcm_setup
  unset PCM_VOLUMES_HOME
  export PCM_ORG=acme
  add_source a
  define "$T/src/a/containers" db 'services:
  db:
    image: docker.io/library/postgres:18
    volumes:
      - ${PCM_VOLUMES_HOME}/db/data:/var/lib/postgresql'
  printf '# @required @type=string\nPCM_VOLUMES_HOME=\n' > "$T/src/a/containers/db/.env.schema"
  load_sources
  source "$ANFS_LIB/migrate.sh"
  O="$PCM_ORGS_HOME/acme/containers"
}

@test "a container's volumes: in this host's organisation, its own directory's volumes/" {
  [ "$(svc_volumes a/db)" = "$O/db/volumes/db" ]
  [ "$(svc_volumes_home a/db)" = "$O/db/volumes" ]
  # its definition's \${PCM_VOLUMES_HOME} is that directory, in its run and in validate
  [ "$(in_service_dir a/db printenv PCM_VOLUMES_HOME)" = "$O/db/volumes" ]
  [ "$(in_service_dir a/db printenv PCM_VOLUMES_OF)" = a/db ]
  [ "$(expand_vars a/db '${PCM_VOLUMES_HOME}/db/data')" = "$O/db/volumes/db/data" ]
  # another organisation's that has it already: there
  mkdir -p "$PCM_ORGS_HOME/other/containers/db/volumes"
  [ "$(svc_volumes a/db)" = "$PCM_ORGS_HOME/other/containers/db/volumes/db" ]
  # the setting: one tree, <name>/ in it
  PCM_VOLUMES_HOME="$T/vols"
  [ "$(svc_volumes a/db)" = "$T/vols/db" ]
}

@test "up's mounts make the volume and record the definition; the host has it, list shows it" {
  PCM_PLAN=false
  ensure_mount_dirs a/db
  [ -d "$O/db/volumes/db/data" ]
  [ "$(yq -r .definition "$O/db/state.yml")" = a/db ]
  svc_exists a/db
  [ "$(svc_data_names)" = db ]
  # remove takes its data, then the rest of its directory
  remove_data_dir "$(svc_volumes a/db)"
  svc_forget a/db
  [ ! -e "$O" ] && [ -d "$PCM_ORGS_HOME/acme" ]
  ensure_mount_dirs a/db
  # the plan writes nothing
  rm -rf "$PCM_ORGS_HOME"
  PCM_PLAN=true
  ensure_mount_dirs a/db >/dev/null
  [ ! -e "$O" ]
}

@test "__migrate: -n says each move and changes nothing; the run moves and records; again, nothing" {
  mkdir -p "$PCM_DATA_HOME/volumes/db/data" "$PCM_DATA_HOME/volumes/ghost"
  echo rows > "$PCM_DATA_HOME/volumes/db/data/table"
  mkdir -p "$PCM_DATA_HOME/upgrades/db"
  printf 'data: %s\n' "$PCM_DATA_HOME/volumes/db" > "$PCM_DATA_HOME/upgrades/db/manifest.yml"
  export ANFS_MIGRATE_MAP="$T/map.tsv"
  : > "$ANFS_MIGRATE_MAP"

  run cmd___migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"volumes/db"*"definition a/db"* ]]
  [[ "$output" == *"state.yml"*"definition: a/db"* ]]
  [ -f "$PCM_DATA_HOME/volumes/db/data/table" ]
  [ ! -e "$PCM_ORGS_HOME" ]
  grep -q "^$PCM_DATA_HOME/volumes/db	$O/db/volumes/db\$" "$ANFS_MIGRATE_MAP"

  : > "$ANFS_MIGRATE_MAP"
  run cmd___migrate
  [ "$status" -eq 0 ]
  [ "$(cat "$O/db/volumes/db/data/table")" = rows ]
  [ "$(yq -r .definition "$O/db/state.yml")" = a/db ]
  # no source defines it: moved, its definition unrecorded
  [ -d "$O/ghost/volumes/ghost" ] && [ ! -e "$O/ghost/state.yml" ]
  [[ "$output" == *"no source defines ghost"* ]]
  [ ! -e "$PCM_DATA_HOME/volumes" ]
  [ "$(yq -r .data "$PCM_DATA_HOME/upgrades/db/manifest.yml")" = "$O/db/volumes/db" ]
  # what pcm reads now
  [ "$(svc_volumes a/db)" = "$O/db/volumes/db" ]

  : > "$ANFS_MIGRATE_MAP"
  run cmd___migrate
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ ! -s "$ANFS_MIGRATE_MAP" ]
}

@test "__migrate: the setting PCM_VOLUMES_HOME is the person's tree, never moved" {
  mkdir -p "$PCM_DATA_HOME/volumes/db"
  export PCM_VOLUMES_HOME="$PCM_DATA_HOME/volumes" ANFS_MIGRATE_MAP="$T/map.tsv"
  run cmd___migrate
  [ "$status" -eq 0 ] && [[ "$output" == *"kept"*"PCM_VOLUMES_HOME names it"* ]]
  [ -d "$PCM_DATA_HOME/volumes/db" ]
  # a tree elsewhere and nothing at the old place: nothing said
  rm -rf "$PCM_DATA_HOME/volumes"
  export PCM_VOLUMES_HOME="$T/mine"
  run cmd___migrate
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "__migrate --check: 75 while a container of one runs, naming pcm down; 0 once it is down" {
  mkdir -p "$PCM_DATA_HOME/volumes/db" "$PCM_DATA_HOME/volumes/cache"
  # podman (the helper's function) runs db's container
  podman() {
    [[ "$1" == ps && "$*" == *"label=$PCM_LABEL_NAME=db"* ]] && echo db-db-1
    return 0
  }
  run --separate-stderr cmd___migrate --check
  [ "$status" -eq 75 ]
  [ "$stderr" = "stop: the container db (pcm down db)" ]
  podman() { return 0; }
  run cmd___migrate --check
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ -d "$PCM_DATA_HOME/volumes/db" ]
}

@test "implode: each container's directory in its organisation, planned, then gone" {
  ppm() { echo "[]"; }
  mkdir -p "$O/db/volumes/db" "$PCM_ORGS_HOME/acme/spaces"
  echo 'definition: a/db' > "$O/db/state.yml"
  CLI_OPT[yes]=true
  run cmd_implode
  [ "$status" -eq 0 ]
  [[ "$output" == *"directory    "*"acme/containers/db"* ]]
  [ ! -e "$O" ] && [ -d "$PCM_ORGS_HOME/acme/spaces" ]
}

@test "the shell integration exports no PCM_VOLUMES_HOME: a login shell's pcm keeps each container's in its organisation" {
  run env -u PCM_VOLUMES_HOME bash -c 'anfs_complete() { :; }; source "$1"; echo "${PCM_VOLUMES_HOME-unset} $PCM_DATA_HOME"' _ \
    "$BATS_TEST_DIRNAME/../home/.config/sh/20-tools/pcm.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == "unset "*"/anfs/tools/pcm" ]]
}
