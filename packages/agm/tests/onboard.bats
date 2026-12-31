#!/usr/bin/env bats
# agm's anfs setup step, phone (package.yml's onboard; install.sh's onboard_phone_detect and
# onboard_phone; anfs-foxoq): "Do you want to use your agents from your phone?" only collects the
# answer, into agm's ANFS_AGM_REMOTE (yes on, no off); the harnesses' packages act on it (their
# install, agm apply). The step's functions run as ppm __onboard runs them (lib/ppm/onboard.sh's
# helpers, the run's facts file), in a temp HOME.
# Run: bats packages/agm/tests/onboard.bats

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_AGM_REMOTE ANFS_ACTOR
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.local/bin" "$HOME/.config/anfs/tools/agm" "$HOME/.local/lib/anfs/tools" "$T/sys"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  ln -s "$REPO/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$REPO/packages/agm/home/.local/bin/agm" "$HOME/.local/bin/agm"
  ln -s "$REPO/packages/agm/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$REPO/packages/agm/home/.config/anfs/tools/agm/agm.env" "$HOME/.config/anfs/tools/agm/agm.env"
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"; ln -s "$(command -v jq)" "$T/sys/jq"
  export PATH="$HOME/.local/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  [ "$HOME" != "${_ANFS_REAL_HOME:-/nonexistent}" ]
  export _ANFS_ONBOARD_FACTS="$T/facts"
  : > "$_ANFS_ONBOARD_FACTS"
}

# <function> with the answer <yes|no|""> given, as ppm __onboard runs it
step() {
  : > "$_ANFS_ONBOARD_FACTS"
  [[ -z "$2" ]] || printf 'opt.phone\t%s\n' "$2" >> "$_ANFS_ONBOARD_FACTS"
  run bash -c 'source "$ANFS_LIB/bash.sh"; source "$1/distro/lib/ppm/onboard.sh"; source "$1/packages/agm/install.sh"; "$2"' _ "$REPO" "$1"
}
fact() { awk -F'\t' -v k="$1" '$1 == k { v = $2 } END { print v }' "$_ANFS_ONBOARD_FACTS"; }
local_env() { cat "$HOME/.config/anfs/tools/agm/agm.local.env" 2>/dev/null || true; }

@test "the question: a newcomer's words, no harness named, yes by default, its answer the --phone option" {
  run yq -o json -I0 '.onboard.steps[] | select(.name == "phone") | .questions[0]' "$REPO/packages/agm/package.yml"
  [ "$status" -eq 0 ]
  [ "$(jq -r .prompt <<< "$output")" = "Do you want to use your agents from your phone?" ]
  [ "$(jq -r .type <<< "$output")" = confirm ] && [ "$(jq -r .default <<< "$output")" = yes ] && [ "$(jq -r .name <<< "$output")" = phone ]
  not_named=$(jq -r '.prompt + " " + .help' <<< "$output")
  [[ ! "$not_named" =~ [Cc]laude|agm|ANFS_ ]]
  # in both setups: the short one and the full one
  grep -q 'anfs/agm' "$REPO/stacks/onboard-minimal/stack.yml"
  grep -q 'anfs/agm' "$REPO/stacks/onboard-full/stack.yml"
}

@test "yes: ANFS_AGM_REMOTE=on in agm.local.env, nothing else; then done" {
  step onboard_phone_detect yes
  [ "$status" -eq 1 ] && [[ "$(fact _detail)" == "your agents from your phone: off now, on asked" ]]
  [ -z "$(local_env)" ]
  step onboard_phone yes
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -qx 'ANFS_AGM_REMOTE=on' <<< "$(local_env)" || { local_env; false; }
  [ "$(agm config show ANFS_AGM_REMOTE)" = on ]
  # no harness here: agm apply is not run, no next: line
  [ -z "$(fact _next)" ]
  step onboard_phone_detect yes
  [ "$status" -eq 0 ] && [ "$(fact _detail)" = "your agents can be used from your phone" ]
}

@test "no: off, the default, so nothing to write; no after yes sets it off" {
  step onboard_phone no
  [ "$status" -eq 0 ] && [ -z "$(local_env)" ]
  step onboard_phone yes
  step onboard_phone no
  [ "$status" -eq 0 ] && [ "$(agm config show ANFS_AGM_REMOTE)" = off ]
  # --check with no answer: says what is set, done
  step onboard_phone_detect ""
  [ "$status" -eq 0 ] && [ "$(fact _detail)" = "your agents are not set up for your phone" ]
}
