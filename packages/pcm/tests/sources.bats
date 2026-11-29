#!/usr/bin/env bats
# Sources and resolution: priority, qualified names, shadowing.
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  add_source a
  add_source b
  define "$PCM_CONTAINERS_HOME" mine
  define "$T/src/a/containers" postgres
  define "$T/src/a/containers" only-a
  define "$T/src/b/containers" postgres
  load_sources
}

@test "sources: local first, then the lists in order" {
  [ "${SRC_NAMES[*]}" = "local a b" ]
  [ "${SRC_DIRS[1]}" = "$T/src/a/containers" ]
}

@test "canon: a plain name resolves to the highest-priority source" {
  [ "$(canon postgres)" = "a/postgres" ]
  [ "$(canon mine)" = "local/mine" ]
}

@test "canon: source/name picks that definition; bad specs fail" {
  [ "$(canon b/postgres)" = "b/postgres" ]
  run canon b/only-a;  [ "$status" -eq 1 ]
  run canon nope;      [ "$status" -eq 1 ]
  run canon a/b/c;     [ "$status" -eq 1 ]
  run canon "";        [ "$status" -eq 1 ]
}

@test "a local definition shadows every source" {
  define "$PCM_CONTAINERS_HOME" postgres
  [ "$(canon postgres)" = "local/postgres" ]
}

@test "all_ids lists shadowed definitions; effective_ids one per name" {
  run all_ids
  [ "${lines[*]}" = "local/mine a/only-a a/postgres b/postgres" ]
  run effective_ids
  [ "${lines[*]}" = "local/mine a/only-a a/postgres" ]
}

@test "svc helpers split an id" {
  [ "$(svc_name a/postgres)" = postgres ]
  [ "$(svc_src a/postgres)" = a ]
  [ "$(svc_dir b/postgres)" = "$T/src/b/containers/postgres" ]
}

@test "a list alias named local is ignored with a warning" {
  mkdir -p "$T/src/x/containers"
  echo "$T/src/x  local" >> "$ANFS_USER_LIST"
  run load_sources
  [[ "$output" == *"ignoring source alias 'local'"* ]]
}

@test "path resolves; unknown fails" {
  run cmd_path postgres
  [ "$output" = "$T/src/a/containers/postgres" ]
  run cmd_path nope
  [ "$status" -eq 1 ]
}

@test "list: CONTAINER STATUS VERSION, sorted by name then priority, shadowed marked" {
  # On a terminal (lib/anfs/table.sh): headers and aligned columns
  ANFS_TABLE=aligned run cli_call list
  [ "${lines[0]}" = "CONTAINER   STATUS    VERSION" ]
  [ "${lines[1]}" = "local/mine  -         -" ]
  [ "${lines[2]}" = "a/only-a    -         -" ]
  [ "${lines[3]}" = "a/postgres  -         -" ]
  [ "${lines[4]}" = "b/postgres  shadowed  -" ]
  # Piped: the rows, tab-separated
  run cli_call list
  [ "${lines[0]}" = "local/mine"$'\t'"-"$'\t'"-" ]
  [ "${#lines[@]}" -eq 4 ]
}

@test "list --json: container, status, for a tool that reads it" {
  ANFS_JSON=true run cli_call list
  [ "$status" -eq 0 ]
  run yq -p json -r '.[] | .container + "|" + (.status // "none")' <<< "$output"
  [ "${lines[0]}" = "local/mine|none" ]
  [ "${lines[3]}" = "b/postgres|shadowed" ]
}

@test "list: STATUS comes from the io.pcm.id label" {
  podman() {
    [[ "$1 $2" == "ps -a" ]] || return 0
    echo '[{"Id":"1","Names":["postgres_db_1"],"State":"running","Status":"Up","Labels":{"io.pcm.id":"b/postgres"}}]'
  }
  run cli_call list
  [ "${lines[2]}" = "a/postgres"$'\t'"-"$'\t'"-" ]
  [ "${lines[3]}" = "b/postgres"$'\t'"running, shadowed"$'\t'"-" ]
}

@test "list: the list flags: patterns over CONTAINER, --status, --sort" {
  run cli_call list 'post*'
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "a/postgres b/postgres" ]
  run cli_call list --status=shadowed
  [ "$(cut -f1 <<< "$output")" = "b/postgres" ]
  run cli_call list --sort=-container --columns=container
  [ "$(paste -sd' ' - <<< "$output")" = "local/mine b/postgres a/postgres a/only-a" ]
}

@test "list takes no options: an unknown one is a usage error, not ignored" {
  run cli_call list --names
  [ "$status" -eq 64 ]
  [[ "$output" == *"pcm: unknown option '--names'"* ]]
  [[ "$output" == *"pcm: usage: pcm list"* ]]
}

@test "the names completion offers come from the list: every source/name, and each name that wins" {
  run bash -c 'awk -F"\t" "{ print \$1 } \$2 !~ /shadowed/ { sub(/^[^\/]*\//, \"\", \$1); print \$1 }"' < <(cli_call list)
  [ "${lines[*]}" = "local/mine mine a/only-a only-a a/postgres postgres b/postgres" ]
}

@test "install source/: a whole source is asked about (77 without a terminal); a named one is not" {
  cmd_up() { echo "up $*"; }
  run cli_call install b/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y"* ]]
  [[ "$output" != *"up "* ]]
  run cli_call install -y b/
  [ "$status" -eq 0 ]
  [[ "$output" == *"up b/postgres"* ]]
  run cli_call install postgres </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "up postgres" ]
}
