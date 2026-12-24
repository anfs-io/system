#!/usr/bin/env bats
# wsm home (anfs-46eb9, anfs-72pd1): the spaces' home and the work home are a standard, XDG's,
# beside the sources ($XDG_DATA_HOME/anfs/spaces and .../work), no setting; wsm home show says
# where each is. No old place is read, and wsm moves neither: elsewhere is the person's own link.
# Run: bats packages/wsm/tests/home.bats

bats_require_minimum_version 1.5.0
load helper
setup() {
  wsm_setup
  NEWS="$HOME/.local/share/anfs/spaces" NEWW="$HOME/.local/share/anfs/work"
  WEB=$(mkbare web)
  mksource acme >/dev/null
  space_def acme <<EOF
repositories:
  - url: file://$WEB
EOF
  space_def acme mkt <<<'repositories: []'
}

@test "show: both homes, XDG's; --json spaces and work" {
  run wsm home show
  [ "$status" -eq 0 ]
  [ "$output" = $'Spaces: ~/.local/share/anfs/spaces\nWork: ~/.local/share/anfs/work' ]
  run wsm home show --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.spaces' <<< "$output")" = "$NEWS" ]
  [ "$(yq -p json -r '.work' <<< "$output")" = "$NEWW" ]
  # the old commands are gone
  run wsm home list
  [ "$status" -ne 0 ]
  run wsm home path
  [ "$status" -ne 0 ]
}

@test "no setting: WSM_SPACES_HOME and ANFS_WORK_HOME, in the environment or wsm.local.env, are not read" {
  mkdir -p "$WSM_CONFIG_HOME"
  printf 'WSM_SPACES_HOME=%s\n' "$BATS_TEST_TMPDIR/s" > "$WSM_CONFIG_HOME/wsm.local.env"
  run env WSM_SPACES_HOME=/x ANFS_WORK_HOME='~/jobs' "$WSM" home show --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.spaces + " " + .work' <<< "$output")" = "$NEWS $NEWW" ]
}

@test "XDG_DATA_HOME moves both, beside the sources" {
  run env -u ANFS_DATA_HOME XDG_DATA_HOME="$BATS_TEST_TMPDIR/xd" "$WSM" home show --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.spaces + " " + .work' <<< "$output")" = "$BATS_TEST_TMPDIR/xd/anfs/spaces $BATS_TEST_TMPDIR/xd/anfs/work" ]
}

@test "a fresh machine: wsm install puts the spaces in XDG data, and nothing in home outside XDG; ~/spaces is not read" {
  # what an old install left at the old default changes nothing
  mkdir -p "$HOME/spaces/acme"
  ln -s "$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml" "$HOME/spaces/acme/space.yml"
  run wsm install -y acme/
  [ "$status" -eq 0 ]
  [ -L "$NEWS/acme/space.yml" ] && [ -d "$NEWS/acme/web/.git" ] && [ -f "$NEWS/acme/mkt/space.yml" ]
  rm -rf "$HOME/spaces"
  [ -z "$(ls -A "$HOME" | grep -vxE '\.config|\.local|\.cache')" ]
}
