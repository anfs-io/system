#!/usr/bin/env bats
# Sources and resolution: priority, qualified names, shadowing.
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  add_source a
  add_source b
  define "$_PCM_CONTAINERS_DIR" mine
  define "$T/src/a/containers" postgres
  define "$T/src/a/containers" only-a
  define "$T/src/b/containers" postgres
  load_sources
}

@test "sources: local first, then the lists in order" {
  [ "${ANFS_SRC_NAMES[*]}" = "local a b" ]
  [ "${ANFS_SRC_KDIRS[1]}" = "$T/src/a/containers" ]
}

@test "canon: a plain name resolves to the highest-priority source" {
  [ "$(canon postgres)" = "a/postgres" ]
  [ "$(canon mine)" = "local/mine" ]
}

@test "canon: source/name picks that resource; bad specs fail" {
  [ "$(canon b/postgres)" = "b/postgres" ]
  run canon b/only-a;  [ "$status" -eq 1 ]
  run canon nope;      [ "$status" -eq 1 ]
  run canon a/b/c;     [ "$status" -eq 1 ]
  run canon "";        [ "$status" -eq 1 ]
}

@test "a local resource shadows every source" {
  define "$_PCM_CONTAINERS_DIR" postgres
  [ "$(canon postgres)" = "local/postgres" ]
}

@test "all_ids lists shadowed resources; effective_ids one per name" {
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

@test "an organisation named local is ignored with a warning" {
  mkdir -p "$T/src/x/containers"
  [[ -s "$_ANFS_MACHINE_FILE" ]] || echo organizations: > "$_ANFS_MACHINE_FILE"
  printf '  local: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$T/src/x" >> "$_ANFS_MACHINE_FILE"
  run load_sources
  [[ "$output" == *"ignoring the organisation 'local': its label is reserved"* ]]
}

@test "path resolves; unknown fails; none: the containers' directory" {
  run cmd_path postgres
  [ "$output" = "$T/src/a/containers/postgres" ]
  run cmd_path
  [ "$status" -eq 0 ]
  [ "$output" = "$_PCM_CONTAINERS_DIR" ]
  run cmd_path nope
  [ "$status" -eq 1 ]
  [ "$output" = "pcm: service 'nope' not found"$'\n'"next: pcm list" ]
}

@test "list: CONTAINER STATUS VERSION, sorted by name then priority, shadowed marked; FROM on --columns" {
  # On a terminal (lib/anfs/table.sh): headers and aligned columns; FROM repeats CONTAINER's
  # source, so it is not a default column (units/cli/06's L3)
  _ANFS_TABLE=aligned run cli_run list
  [ "${lines[0]}" = "CONTAINER   STATUS    VERSION" ]
  [ "${lines[1]}" = "local/mine  -         0.1.0" ]
  [ "${lines[2]}" = "a/only-a    -         0.1.0" ]
  [ "${lines[3]}" = "a/postgres  -         0.1.0" ]
  [ "${lines[4]}" = "b/postgres  shadowed  0.1.0" ]
  # Piped: the rows, tab-separated
  run cli_run list
  [ "${lines[0]}" = "local/mine"$'\t'"-"$'\t'"0.1.0" ]
  [ "${#lines[@]}" -eq 4 ]
  run cli_run list --columns=container,from
  [ "${lines[3]}" = "b/postgres"$'\t'"source/b" ]
}

@test "list --json: container, status, for a tool that reads it" {
  ANFS_JSON=true run cli_run list
  [ "$status" -eq 0 ]
  run yq -p json -r '.[] | .container + "|" + (.status // "none") + "|" + .from' <<< "$output"
  [ "${lines[0]}" = "local/mine|none|local" ]
  [ "${lines[3]}" = "b/postgres|shadowed|source/b" ]
}

@test "list: STATUS comes from the io.pcm.id label" {
  podman() {
    [[ "$1 $2" == "ps -a" ]] || return 0
    echo '[{"Id":"1","Names":["postgres_db_1"],"State":"running","Status":"Up","Labels":{"io.pcm.id":"b/postgres"}}]'
  }
  run cli_run list
  [ "${lines[2]}" = "a/postgres"$'\t'"-"$'\t'"0.1.0" ]
  [ "${lines[3]}" = "b/postgres"$'\t'"running, shadowed"$'\t'"0.1.0" ]
}

@test "list: the list flags: patterns over CONTAINER, --status, --sort" {
  run cli_run list 'post*'
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "a/postgres b/postgres" ]
  run cli_run list --status=shadowed
  [ "$(cut -f1 <<< "$output")" = "b/postgres" ]
  run cli_run list --sort=-container --columns=container
  [ "$(paste -sd' ' - <<< "$output")" = "local/mine b/postgres a/postgres a/only-a" ]
}

@test "list's options: an unknown one is a usage error, not ignored; -a is pmm's (projects)" {
  run cli_run list -a
  [ "$status" -eq 0 ]
  run cli_run list --names
  [ "$status" -eq 64 ]
  [[ "$output" == *"pcm: unknown option '--names'"* ]]
  [[ "$output" == *"pcm: usage: pcm list"* ]]
}

@test "the names completion offers come from the list: every source/name, and each name that wins" {
  run bash -c 'awk -F"\t" "{ print \$1 } \$2 !~ /shadowed/ { sub(/^[^\/]*\//, \"\", \$1); print \$1 }"' < <(cli_run list)
  [ "${lines[*]}" = "local/mine mine a/only-a only-a a/postgres postgres b/postgres" ]
}

@test "an explicit source: what the host has is found by its name, what nothing defines is listed, the list never fails (anfs-l8k3)" {
  mkdir -p "$T/src/c/containers"
  define "$T/src/c/containers" twenty
  define "$T/src/c/containers" fresh
  define "$T/src/c/containers" made
  printf 'organizations:\n  a: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n  b: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n  c: {sources: {anfs: {origin: "%s"}}}\n' \
    "$T/src/a" "$T/src/b" "$T/src/c" > "$_ANFS_MACHINE_FILE"
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/twenty" "$ANFS_PCM_VOLUMES_DIR/gone"
  # c/made has containers; x/old's containers and gone's data have no resource anywhere
  podman() {
    [[ "$1" == ps ]] || return 1
    case "$*" in
      *"--format json"*) echo '[{"Id":"1","Names":["made_app_1"],"State":"running","Status":"Up","Labels":{"io.pcm.id":"c/made"}},{"Id":"2","Names":["old_app_1"],"State":"exited","Status":"Exited","Labels":{"io.pcm.id":"x/old"}}]' ;;
      *"io.pcm.id=c/made"*) echo 1 ;;
    esac
    return 0
  }
  load_sources
  run cli_run list
  [ "$status" -eq 0 ]
  [ "$(grep -E '^(c/|gone|x/)' <<< "$output" | cut -f1,2 | tr '\t' '|' | paste -sd' ' -)" = \
    "c/fresh|explicit gone|undefined c/made|running, explicit x/old|stopped, undefined c/twenty|explicit" ]
  [[ "$output" == *"a/postgres"* ]]
  # A service the host has (data, containers) is found by its bare name; a new one is not
  [ "$(canon twenty)" = c/twenty ]
  [ "$(canon made)" = c/made ]
  run cmd_path twenty
  [ "$output" = "$T/src/c/containers/twenty" ]
  ANFS_JSON=true run cli_run show twenty
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.container + "|" + .status' <<< "$output")" = "c/twenty|explicit" ]
  run cmd_path fresh
  [ "$status" -eq 1 ]
  [[ "$output" == *"service 'fresh' not found (c/fresh: in an explicit source (resolve: explicit), reached only by its full name)"* ]]
  [ "$(canon c/fresh)" = c/fresh ]
  # a resource of the name in an auto source still wins
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/postgres"
  define "$T/src/c/containers" postgres
  [ "$(canon postgres)" = a/postgres ]
}

@test "install source/: a whole source is asked about (77 without a terminal), after up's plan; a named one is not" {
  cmd_up() { if $PCM_PLAN; then echo "plan of up $*"; else echo "up $*"; fi; }
  run cli_run install b/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pcm install b/ will:"*"plan of up b/postgres"*"pass -y"* ]]
  not grep -q "^up " <<< "$output"
  run cli_run install -y b/
  [ "$status" -eq 0 ]
  [[ "$output" == *"up b/postgres"* ]]
  run cli_run install postgres </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "up postgres" ]
}

# --- ps: what runs --------------------------------------------------------------------------

# podman ps --format json, as podman 5 gives it: a service's container and a one-off
ps_json() {
  cat <<'JSON'
[{"Id":"1","Names":["postgres-db-1"],"State":"running","Status":"Up 2 hours (healthy)","Image":"docker.io/library/postgres:17","Ports":[{"host_ip":"127.0.0.1","container_port":5432,"host_port":5432,"range":1,"protocol":"tcp"}],"Labels":{"io.pcm.id":"a/postgres","io.pcm.name":"postgres","io.pcm.source":"a","com.docker.compose.service":"db"}},
 {"Id":"2","Names":["mine-run-ab12"],"State":"running","Status":"Up 1 second","Image":"localhost/mine:latest","Ports":null,"Labels":{"io.pcm.id":"local/mine","io.pcm.name":"mine","io.pcm.source":"local","com.docker.compose.service":"app","io.pcm.oneoff":"true"}}]
JSON
}

@test "ps: CONTAINER STATUS SERVICE IMAGE PORTS FROM, a row per running container; a one-off by its name" {
  podman() { [[ "$1" == ps && "$*" == *"--filter label=io.pcm.id"* && "$*" != *" -a"* ]] && ps_json; }
  _ANFS_TABLE=aligned run cli_run ps
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "CONTAINER  STATUS                SERVICE        IMAGE                          PORTS                     FROM" ]
  [ "${lines[1]}" = "mine       Up 1 second           mine-run-ab12  localhost/mine:latest          -                         local" ]
  [ "${lines[2]}" = "postgres   Up 2 hours (healthy)  db             docker.io/library/postgres:17  127.0.0.1:5432->5432/tcp  source/a" ]
  ANFS_JSON=true run cli_run ps
  run yq -p json -r '.[] | [.name, .service, (.ports | length), .from, .container, (.oneoff // "-")] | join("|")' <<< "$output"
  [ "${lines[0]}" = "mine|mine-run-ab12|0|local|mine-run-ab12|true" ]
  [ "${lines[1]}" = "postgres|db|1|source/a|postgres-db-1|-" ]
}

@test "ps: the list flags filter it (patterns over NAME, --from); podman's flags are not taken" {
  podman() { [[ "$1" == ps ]] && ps_json; }
  run cli_run ps 'post*'
  [ "$(cut -f1 <<< "$output")" = postgres ]
  run cli_run ps --from=local
  [ "$(cut -f1 <<< "$output")" = mine ]
  run cli_run ps --filter x
  [ "$status" -eq 64 ]
}

@test "ps: nothing running is an empty list; podman failing is a failure" {
  run cli_run ps
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  podman() { echo "Cannot connect to Podman" >&2; return 125; }
  run cli_run ps
  [ "$status" -ne 0 ]
}

@test "completion: <org>/<name> from sources/<org>/<source>/containers, and the name; never the source's label" {
  GITSRC_LINK_LOCAL=false
  define "$_ANFS_SOURCES_DIR/c/extra/containers" redis
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$_ANFS_MACHINE_FILE"
  run complete_container
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'redis$'\n'c/redis$'\n'* ]]
  [[ $'\n'"$output"$'\n' == *$'\n'mine$'\n'* ]]
  [[ "$output" != *extra* && "$output" != *local/* ]]
  run complete_container_spec
  [[ $'\n'"$output"$'\n' == *$'\n'c/$'\n'* ]]
}
