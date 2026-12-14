#!/usr/bin/env bats
# exec, shell, snapshot (a group: list, create, remove) and reset: the forms pcm shares with pmm.
# podman is stubbed (helper.bash, and per test here): nothing runs.
# Run: bats packages/pcm/tests/box.bats

load helper

setup() {
  pcm_setup
  add_source a
  define "$T/src/a/containers" app
  load_sources
  SNAPS="$PCM_STATE_HOME/snapshots/app"
}

# Snapshot records as `pcm snapshot create` leaves them; the first name given is active when $ACTIVE
records() {
  local s
  mkdir -p "$SNAPS"
  for s in "$@"; do echo "app localhost/pcm-snapshot/app-app:$s" > "$SNAPS/$s"; done
  [[ -z "${ACTIVE:-}" ]] || echo "$ACTIVE" > "$SNAPS/active"
}

@test "snapshot is a group: list, create, remove, as pmm's" {
  [ "${CLI_KIND[snapshot]}" = group ]
  [ "${CLI_KIND[snapshot list]}" = cmd ]
  [ "${CLI_KIND[snapshot create]}" = cmd ]
  [ "${CLI_KIND[snapshot remove]}" = cmd ]
  [ "$(cli_resolve "snapshot ls")" = "snapshot list" ]
  [ "$(cli_resolve "snapshot rm")" = "snapshot remove" ]
}

@test "snapshot: the form before the group is an error naming the new one (64); a sub-command passes" {
  run snapshot_old_form app s1
  [ "$status" -eq 64 ]
  [[ "$output" == *"'pcm snapshot <service> [name]' is now 'pcm snapshot create <service> [name]'"* ]]
  [[ "$output" == *"'pcm snapshot list <service>' lists them"* ]]
  run snapshot_old_form -y app
  [ "$status" -eq 64 ]
  for w in list ls create remove rm -h --help; do
    run snapshot_old_form "$w" app
    [ "$status" -eq 0 ]
  done
  run snapshot_old_form
  [ "$status" -eq 0 ]
}

@test "snapshot list: NAME STATUS, active the one it runs from; --json" {
  ACTIVE=s2 records s1 s2
  : > "$SNAPS/s3.new"
  run cli_call "snapshot list" app
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "s1"$'\t'"-" ]
  [ "${lines[1]}" = "s2"$'\t'"active" ]
  [ "${#lines[@]}" -eq 2 ]
  ANFS_JSON=true run cli_call "snapshot list" app
  [ "$output" = '[{"name":"s1","status":null},{"name":"s2","status":"active"}]' ]
  ANFS_TABLE=aligned run cli_call "snapshot list" app
  [ "${lines[0]}" = "NAME  STATUS" ]
}

@test "snapshot list: none is an empty list; an unknown service is 1" {
  run cli_call "snapshot list" app
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run cli_call "snapshot list" ghost
  [ "$status" -eq 1 ]
  [[ "$output" == *"service 'ghost' not found"*"next: pcm list"* ]]
}

@test "snapshot create: with no name, named for the time; says how to go back to it" {
  project_containers() { echo app-app-1; }
  podman() {
    case "$1" in
      ps) echo app-app-1 ;;
      commit) echo "commit $*" >> "$T/calls" ;;
      *) return 0 ;;
    esac
  }
  run cli_call "snapshot create" app
  [ "$status" -eq 0 ]
  local snap
  snap=$(cd "$SNAPS" && ls)
  [[ "$snap" =~ ^[0-9]{8}-[0-9]{6}$ ]]
  [ "$(cat "$SNAPS/$snap")" = "app localhost/pcm-snapshot/app-app:$snap" ]
  [[ "$output" == *"Saved snapshot $snap of a/app (pcm reset app $snap)"* ]]
  grep -q "localhost/pcm-snapshot/app-app:$snap" "$T/calls"
}

@test "snapshot create: nothing to snapshot is 1; a bad name is refused" {
  run cli_call "snapshot create" app s1
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/app has no containers to snapshot"*"next: pcm up app"* ]]
  run cli_call "snapshot create" app Bad
  [ "$status" -eq 1 ]
  [[ "$output" == *"snapshot names are lowercase"* ]]
}

@test "snapshot remove: asks; with -y its record, data and images go" {
  records s1 s2
  mkdir -p "$PCM_DATA_HOME/snapshots/app/s1"
  podman() { echo "podman $*" >> "$T/calls"; [[ "$1" != images ]] || echo localhost/pcm-snapshot/app-app:s1; }
  run cli_call "snapshot remove" app s1 </dev/null
  [ "$status" -eq 77 ]
  [ -f "$SNAPS/s1" ]
  run cli_call "snapshot remove" -y app s1
  [ "$status" -eq 0 ]
  [ "$output" = "Removed snapshot s1 of a/app" ]
  [ ! -e "$SNAPS/s1" ]
  [ -f "$SNAPS/s2" ]
  [ ! -e "$PCM_DATA_HOME/snapshots/app/s1" ]
  grep -q "podman images --filter label=io.pcm.snapshot=app/s1" "$T/calls"
  grep -q "podman rmi -f localhost/pcm-snapshot/app-app:s1" "$T/calls"
}

@test "snapshot remove: an unknown snapshot is 1; the active one is refused" {
  ACTIVE=s1 records s1
  run cli_call "snapshot remove" -y app nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/app has no snapshot 'nope'"*"next: pcm snapshot list app"* ]]
  run cli_call "snapshot remove" -y app s1
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/app runs from snapshot s1"* ]]
  [ -f "$SNAPS/s1" ]
}

@test "reset: an unknown service or snapshot is 1, as pmm's; it asks before replacing data" {
  run cli_call reset ghost
  [ "$status" -eq 1 ]
  [[ "$output" == *"service 'ghost' not found"*"next: pcm list"* ]]
  run cli_call reset -y app nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/app has no snapshot 'nope'"*"next: pcm snapshot list app"* ]]
  run cli_call reset app </dev/null
  [ "$status" -eq 77 ]
}

@test "exec: an unknown service is 1; no command is 64, as pmm's; not running is 1" {
  run cli_call exec ghost -- ls
  [ "$status" -eq 1 ]
  [[ "$output" == *"service 'ghost' not found"*"next: pcm list"* ]]
  run cli_call exec app --
  [ "$status" -eq 64 ]
  run cmd_exec app --
  [[ "$output" == *"a command to run: pcm exec app -- <cmd>... (pcm shell app logs in)"* ]]
  run cli_call exec app -- ls
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/app is not running"*"next: pcm up app"* ]]
}

@test "shell: -- <cmd> is exec, as pmm's; -u and -s go with it" {
  _box_container() { echo app-app-1; }
  podman() { echo "podman $*" >> "$T/calls"; }
  run cli_call shell app -u owner -s app -- ls -l /tmp
  [ "$status" -eq 0 ]
  grep -q -- "-u owner .* app-app-1 ls -l /tmp" "$T/calls"
  : > "$T/calls"
  run cli_call shell app
  [ "$status" -eq 0 ]
  grep -q "app-app-1 /bin/sh -l" "$T/calls"
  run cli_call shell ghost
  [ "$status" -eq 1 ]
}

@test "exec and shell name the command cmd, as pmm's; down is stop too" {
  [ "$(cli_usage_line exec)" = "exec [-u USER] [-s NAME] [options] <service> <cmd>..." ]
  [ "$(cli_usage_line shell)" = "shell [-u USER] [-s NAME] [options] <service> [cmd...]" ]
  [ "$(cli_resolve stop)" = down ]
}

@test "complete_snapshot: the snapshots of the service on the line" {
  ACTIVE=s1 records s1 s2
  : > "$SNAPS/s3.new"
  CLI_COMPLETE_ARGS=(a/app)
  run complete_snapshot
  [ "$output" = "s1"$'\n'"s2" ]
  CLI_COMPLETE_ARGS=()
  run complete_snapshot
  [ -z "$output" ]
}
