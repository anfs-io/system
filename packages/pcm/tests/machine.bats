#!/usr/bin/env bats
# pcm_podman_ready on macOS: ANFS_PCM_MACHINE_MEMORY sizes the podman machine, restarting it when it
# runs with another amount; a Mac without hardware virtualization (a VM) fails at once, 69.
# podman is a stub that records what it was asked; pcm_hv_support (the sysctl) is one too.
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  OSTYPE=darwin24
  CALLS="$T/podman.calls"
  : > "$CALLS"
  # The stub machine: MEM MiB, STATE running|stopped; EXISTS=false for none at all
  MEM=2048 STATE=running EXISTS=true
  unset ANFS_PCM_MACHINE_MEMORY
  # A Mac with hardware virtualization unless a test says otherwise (HV=0: a Mac VM)
  HV=1
  # after pcm_setup, which sources the real one
  pcm_hv_support() { echo "$HV"; }
}

podman() {
  echo "$*" >> "$CALLS"
  case "$1 ${2:-}" in
    "machine list") [[ "$EXISTS" == true ]] && echo podman-machine-default; return 0 ;;
    "machine inspect")
      [[ "$EXISTS" == true ]] || return 125
      case "$*" in
        *Memory*) echo "$MEM" ;;
        *State*) echo "$STATE" ;;
      esac ;;
    "machine stop") STATE=stopped ;;
    "machine set") MEM="${4}" ;;
    "machine start") STATE=running ;;
    "machine init") EXISTS=true STATE=stopped ;;
    "info ") [[ "$STATE" == running ]] ;;
    "ps --format") echo "postgres_postgres_1"; echo "traefik_traefik_1" ;;
    *) return 0 ;;
  esac
}

called() { grep -qxF -- "$1" "$CALLS"; }

@test "unset: a running machine is left alone" {
  pcm_podman_ready
  not grep -q "machine stop\|machine set" "$CALLS"
}

@test "the same amount: nothing is restarted" {
  ANFS_PCM_MACHINE_MEMORY=2048
  pcm_podman_ready
  not grep -q "machine stop\|machine set\|machine start" "$CALLS"
}

@test "another amount: stop, set, start, naming the containers it stops" {
  ANFS_PCM_MACHINE_MEMORY=4096
  run pcm_podman_ready
  [ "$status" -eq 0 ]
  [[ "$output" == *"has 2048 MiB; ANFS_PCM_MACHINE_MEMORY is 4096"* ]]
  [[ "$output" == *"stops these containers: postgres_postgres_1 traefik_traefik_1"* ]]
  [ "$(grep -n 'machine stop' "$CALLS" | cut -d: -f1)" -lt "$(grep -n 'machine set' "$CALLS" | cut -d: -f1)" ]
  called "machine set --memory 4096"
  called "machine start"
}

@test "a stopped machine of another size is resized and started without a stop" {
  ANFS_PCM_MACHINE_MEMORY=4096 STATE=stopped
  pcm_podman_ready
  not called "machine stop"
  called "machine set --memory 4096"
  called "machine start"
}

@test "a new machine is created with the memory" {
  ANFS_PCM_MACHINE_MEMORY=4096 EXISTS=false
  pcm_podman_ready 2>/dev/null
  called "machine init --memory 4096"
  called "machine start"
}

@test "a value that isn't MiB is an error, before touching the machine" {
  ANFS_PCM_MACHINE_MEMORY=4G
  run pcm_podman_ready
  [ "$status" -eq 1 ]
  [[ "$output" == *"memory in MiB (e.g. 4096), not '4G'"* ]]
  [ ! -s "$CALLS" ]
}

@test "Linux has no machine: nothing to do" {
  OSTYPE=linux-gnu ANFS_PCM_MACHINE_MEMORY=4096
  pcm_podman_ready
  [ ! -s "$CALLS" ]
}

@test "a Mac without hardware virtualization: 69 at once, saying so; no machine created or started" {
  HV=0 EXISTS=false
  run pcm_podman_ready
  [ "$status" -eq 69 ]
  [[ "$output" == *"this Mac has no hardware virtualization (a VM?), so podman's machine can't run; containers are unavailable here"* ]]
  [ ! -s "$CALLS" ]
  [ ! -e "$ANFS_PCM_STATE_HOME/machine-created" ]
}

@test "machine show: 0 with virtualization, 69 without, always 0 on Linux" {
  run cmd_machine_show
  [ "$status" -eq 0 ]
  HV=0 run cmd_machine_show
  [ "$status" -eq 69 ]
  [[ "$output" == *"no hardware virtualization"* ]]
  HV="" run cmd_machine_show
  [ "$status" -eq 69 ]
  OSTYPE=linux-gnu HV=0 run cmd_machine_show
  [ "$status" -eq 0 ]
}

@test "Linux without /dev/kvm still runs containers: the check is macOS only" {
  OSTYPE=linux-gnu HV=0
  pcm_podman_ready
  [ ! -s "$CALLS" ]
}
