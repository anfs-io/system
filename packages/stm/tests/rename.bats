#!/usr/bin/env bats
# A stack core renamed (lib/anfs/stacks.sh, stack_tidy_renamed; anfs-mku3m: the stack anfs/agents
# is anfs/bus): an installed one's record moves to the new name, every record's from: and the
# claims on what it installed (ppm's trackers', psm's skills' by:) follow, nothing installed or
# removed; stm's install and remove run it first, ppm upgrade's tidy through `stm __tidy`. The real
# stm (and ppm's tidy) in a temp $HOME, psm (`psm __reclaim`, the skills' claims) the checkout's.
# Run: timeout 300 bats packages/stm/tests/rename.bats </dev/null

load ../../core/tests/not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  STM="$packages/../distro/bin/stm"
  PPM="$packages/../distro/bin/ppm"
  export HOME="$BATS_TEST_TMPDIR/home"
  RECORDS="$HOME/.local/state/anfs/stacks"
  TRACKERS="$HOME/.local/state/anfs/tools/ppm/installed"
  SKILLS="$HOME/.local/state/anfs/tools/psm/skills.yml"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$tools" "$RECORDS/anfs" "$TRACKERS/anfs" "${SKILLS%/*}"
  ln -s "$(cd "$packages/psm/home/.local/bin" && pwd)/psm" "$HOME/.local/bin/psm"
  export ANFS_LIB="$(cd "$packages/../distro/lib/anfs" && pwd)"
  for t in bash yq git; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON
  unset ANFS_PPM_STATE_HOME ANFS_PCM_STATE_HOME ANFS_PMM_STATE_HOME ANFS_PSM_STATE_HOME ANFS_WSM_STATE_HOME ANFS_STATE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 _PPM_PULL=off
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"

  # an installed agents stack (and ui on it), as stm left them before anfs-mku3m
  cat > "$RECORDS/anfs/agents.yml" <<'YML'
stack: anfs/agents
version: "0.51.0"
claims: true
resources:
  - {kind: packages, resource: "anfs/core", from: "anfs/system"}
  - {kind: packages, resource: "anfs/nats", from: "anfs/agents"}
  - {kind: skills, resource: "anfs/agm", from: "anfs/agents"}
YML
  cat > "$RECORDS/anfs/ui.yml" <<'YML'
stack: anfs/ui
version: "0.51.0"
claims: true
resources:
  - {kind: packages, resource: "anfs/nats", from: "anfs/agents"}
  - {kind: packages, resource: "anfs/ui", from: "anfs/ui"}
YML
  printf 'version: 0.1.0\nby:\n  - stack:anfs/agents\n  - stack:anfs/ui\n' > "$TRACKERS/anfs/nats.yml"
  printf 'version: 0.1.0\nby:\n  - stack:anfs/agents\n  - stack:anfs/bus\n' > "$TRACKERS/anfs/agm.yml"
  printf 'version: 0.1.0\nby:\n  - manual\n' > "$TRACKERS/anfs/pcm.yml"
  cat > "$SKILLS" <<'YML'
skills:
  - address: anfs/agm
    by:
      - stack:anfs/agents
  - address: anfs/dsm
    by:
      - manual
  - address: anfs/orient
YML
}

from_of() { yq -r '[.resources[] | .from] | join(" ")' "$RECORDS/anfs/$1.yml"; }
by_of() { yq -r '.by | join(" ")' "$TRACKERS/anfs/$1.yml"; }

@test "stm __tidy: the agents stack's record is bus's, every from: and every claim follow; said once, then nothing" {
  run timeout 60 "$STM" __tidy </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"anfs/agents"*"renamed"*"-> anfs/bus (the stack): its record, the claims of 2 packages and 1 skill"* ]]
  [ ! -e "$RECORDS/anfs/agents.yml" ]
  [ "$(yq -r '.stack' "$RECORDS/anfs/bus.yml")" = anfs/bus ]
  [ "$(from_of bus)" = "anfs/system anfs/bus anfs/bus" ]
  [ "$(from_of ui)" = "anfs/bus anfs/ui" ]
  [ "$(by_of nats)" = "stack:anfs/bus stack:anfs/ui" ]
  [ "$(by_of agm)" = "stack:anfs/bus" ]
  [ "$(by_of pcm)" = manual ]
  [ "$(yq -r '[.skills[] | (.by // []) | join(",")] | join(" ")' "$SKILLS")" = "stack:anfs/bus manual " ]
  run timeout 60 "$STM" __tidy </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "both installed: said, nothing moved" {
  cp "$RECORDS/anfs/agents.yml" "$RECORDS/anfs/bus.yml"
  run timeout 60 "$STM" __tidy </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs/agents"*"waits"*"both are installed: stm remove anfs/agents"* ]]
  [ -f "$RECORDS/anfs/agents.yml" ] && [ "$(by_of nats)" = "stack:anfs/agents stack:anfs/ui" ]
}

@test "psm running: the rename waits, nothing of it moved; then it is the next run's" {
  mkdir -p "${SKILLS%/*}/run.lock"
  sleep 300 & echo $! > "${SKILLS%/*}/run.lock/pid"
  run timeout 60 "$STM" __tidy </dev/null
  kill %1 2>/dev/null || true
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs/agents"*"waits"*"psm is running: its rename to anfs/bus is the next run's"* ]]
  [ -f "$RECORDS/anfs/agents.yml" ] && [ ! -e "$RECORDS/anfs/bus.yml" ] && [ "$(by_of nats)" = "stack:anfs/agents stack:anfs/ui" ]
  [ "$(yq -r '.skills[0].by[0]' "$SKILLS")" = stack:anfs/agents ]
  rm -rf "${SKILLS%/*}/run.lock"
  run timeout 60 "$STM" __tidy </dev/null
  [[ "$output" == *"the claims of 2 packages and 1 skill"* ]]
}

@test "psm not installed: the record and the trackers move, no skill's claim" {
  rm "$HOME/.local/bin/psm"
  run timeout 60 "$STM" __tidy </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"the claims of 2 packages and 0 skills"* ]]
  [ "$(yq -r '.skills[0].by[0]' "$SKILLS")" = stack:anfs/agents ]
}

@test "ppm upgrade's tidy runs it (ppm __tidy): the record moved, the trackers' claims with it" {
  run timeout 120 "$PPM" __tidy </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"-> anfs/bus (the stack)"* ]]
  [ -f "$RECORDS/anfs/bus.yml" ] && [ ! -e "$RECORDS/anfs/agents.yml" ]
  [ "$(by_of nats)" = "stack:anfs/bus stack:anfs/ui" ]
}

@test "the stacks: bus is in this checkout, agents is not; ui is on bus" {
  local k="$BATS_TEST_DIRNAME/../../.."
  [ -f "$k/stacks/bus/stack.yml" ] && [ ! -e "$k/stacks/agents" ]
  [ "$(yq -r '.stacks | join(" ")' "$k/stacks/ui/stack.yml")" = anfs/bus ]
}
