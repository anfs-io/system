#!/usr/bin/env bats
# Events: wsm tells whoever registered with it (lib/anfs/callbacks.sh) which spaces a run
# installed or removed, by id, once, when the command is over. The listener here is a script that logs
# its arguments.
# Run: bats packages/wsm/tests/events.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  space_def acme <<<'repositories: []'
  space_def acme main/tech <<<'repositories: []'
  space_def acme main/org <<<'repositories: []' 
  CALLS="$BATS_TEST_TMPDIR/calls"
  REGISTRATIONS="$XDG_STATE_HOME/anfs/callbacks/wsm.yml"
  mkdir -p "$BATS_TEST_TMPDIR/bin" "${REGISTRATIONS%/*}"
  cat > "$BATS_TEST_TMPDIR/bin/listener" <<SH
#!/bin/sh
echo "\$*" >> "$CALLS"
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/listener"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  printf 'test/listener: listener heard\n' > "$REGISTRATIONS"
}

@test "install emits once, with every space that became installed; the root space is its organisation" {
  run wsm install acme acme/main/tech
  [ "$status" -eq 0 ]
  run cat "$CALLS"
  [ "$output" = "heard space.installed acme acme/main/tech" ]
}

@test "installing what is installed emits nothing; a new space emits only itself" {
  wsm install acme/main/tech >/dev/null
  rm "$CALLS"
  wsm install acme/main/tech >/dev/null
  [ ! -f "$CALLS" ]
  wsm install acme/main/org >/dev/null
  run cat "$CALLS"
  [ "$output" = "heard space.installed acme/main/org" ]
}

@test "--dry-run emits nothing" {
  run wsm install acme/main/tech --dry-run
  [ "$status" -eq 0 ]
  [ ! -f "$CALLS" ]
}

@test "remove emits the spaces that went" {
  wsm install acme/main/tech >/dev/null
  wsm install acme/main/org >/dev/null
  rm "$CALLS"
  run wsm remove -y acme/main/tech
  [ "$status" -eq 0 ]
  run cat "$CALLS"
  [ "$output" = "heard space.removed acme/main/tech" ]
}

@test "new inside an installed space emits install for the space it installs" {
  wsm install acme/main/tech >/dev/null
  rm "$CALLS"
  run wsm create acme/main/tech/web
  [ "$status" -eq 0 ]
  run cat "$CALLS"
  [ "$output" = "heard space.installed acme/main/tech/web" ]
}

@test "new that only creates the space in the source emits nothing" {
  run wsm create acme/main/web
  [ "$status" -eq 0 ]
  [ ! -f "$CALLS" ]
}

@test "implode emits remove, and the registrations outlive wsm's state" {
  wsm install acme acme/main/tech >/dev/null
  rm "$CALLS"
  run wsm implode -y
  [ "$status" -eq 0 ]
  run cat "$CALLS"
  [ "$output" = "heard space.removed acme/main/tech acme" ]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/wsm" ]
  # They are the listener's, kept by anfs: a later install is heard without registering again
  [ -f "$REGISTRATIONS" ]
  rm "$CALLS"
  wsm install acme acme/main/tech >/dev/null
  run cat "$CALLS"
  [ "$output" = "heard space.installed acme acme/main/tech" ]
}

@test "a listener that fails or is gone does not fail the command" {
  printf 'test/broken: false\ntest/gone: no-such-command x\ntest/listener: listener heard\n' > "$REGISTRATIONS"
  run wsm install acme acme/main/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"callback of test/broken for wsm space.installed failed"* ]]
  [[ "$output" != *"test/gone"* ]]
  run cat "$CALLS"
  [ "$output" = "heard space.installed acme acme/main/tech" ]
}

@test "a listener registered --on space.removed hears only removals" {
  printf 'test/listener:\n  handler: listener heard\n  on: [space.removed]\n' > "$REGISTRATIONS"
  wsm install acme/main/tech >/dev/null
  [ ! -f "$CALLS" ]
  wsm remove -y acme/main/tech >/dev/null
  run cat "$CALLS"
  [ "$output" = "heard space.removed acme/main/tech" ]
}

@test "the options every tool takes come before the command" {
  run wsm -d install acme/main/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"wsm: debug: callbacks: wsm space.installed -> test/listener"* ]]
  run wsm --debug --version
  [ "$status" -eq 0 ]
  [[ "$output" == wsm\ * ]]
  # one version: the package's
  run wsm --version
  [ "$output" = "wsm $(sed -n 's/^version: *//p' "$BATS_TEST_DIRNAME/../package.yml")" ]
}
