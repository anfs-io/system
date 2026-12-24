#!/usr/bin/env bats
# wsm home (anfs-46eb9): the spaces' home and the work home are XDG's, beside the sources
# ($XDG_DATA_HOME/anfs/spaces and .../work); wsm home list and path say where each is and why. No
# old place is read, and wsm moves neither (anfs-72pd1): elsewhere is the person's own link.
# Run: bats packages/wsm/tests/home.bats

bats_require_minimum_version 1.5.0
load helper
setup() {
  wsm_setup
  unset WSM_SPACES_HOME ANFS_WORK_HOME
  NEWS="$HOME/.local/share/anfs/spaces" NEWW="$HOME/.local/share/anfs/work"
  WEB=$(mkbare web)
  mksource acme >/dev/null
  space_def acme <<EOF
repositories:
  - url: file://$WEB
EOF
  space_def acme mkt <<<'repositories: []'
}

@test "the defaults are XDG's; spaces left at ~/spaces and jobs at ~/work are not read" {
  run wsm home ls --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.home == "spaces") | .status' <<< "$output")" = default ]
  [ "$(yq -p json -r '.[] | select(.home == "work") | .status' <<< "$output")" = default ]
  [ "$(yq -p json -r '.[] | select(.home == "spaces") | .default' <<< "$output")" = "$NEWS" ]
  [ "$(wsm home path)" = "$NEWS" ] && [ "$(wsm home path work)" = "$NEWW" ]
  # what an old install left at the old defaults changes nothing
  mkdir -p "$HOME/spaces/acme" "$HOME/work/j1"
  ln -s "$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml" "$HOME/spaces/acme/space.yml"
  echo 'branch: j1' > "$HOME/work/j1/.job.yml"
  [ "$(wsm home path)" = "$NEWS" ] && [ "$(wsm home path work)" = "$NEWW" ]
  run wsm home move
  [ "$status" -ne 0 ]
}

@test "a fresh machine: wsm install puts the spaces in XDG data, and nothing in home outside XDG" {
  run wsm install -y acme/
  [ "$status" -eq 0 ]
  [ -L "$NEWS/acme/space.yml" ] && [ -d "$NEWS/acme/web/.git" ] && [ -f "$NEWS/acme/mkt/space.yml" ]
  [ -z "$(ls -A "$HOME" | grep -vxE '\.config|\.local|\.cache')" ]
}

@test "the environment wins, then the setting; each said in the list" {
  [ "$(WSM_SPACES_HOME=/x wsm home path)" = /x ]
  [ "$(WSM_SPACES_HOME=/x wsm home ls --json | yq -p json -r '.[] | select(.home == "spaces") | .status')" = environment ]
  [ "$(ANFS_WORK_HOME='~/jobs' wsm home path work)" = "$HOME/jobs" ]
  mkdir -p "$WSM_CONFIG_HOME"
  printf 'WSM_SPACES_HOME=%s\n' "$BATS_TEST_TMPDIR/s" > "$WSM_CONFIG_HOME/wsm.local.env"
  [ "$(wsm home path)" = "$BATS_TEST_TMPDIR/s" ]
  [ "$(wsm home ls --json | yq -p json -r '.[] | select(.home == "spaces") | .status')" = setting ]
  run wsm home path elsewhere
  [ "$status" -ne 0 ]
}
