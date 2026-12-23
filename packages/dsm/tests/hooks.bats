#!/usr/bin/env bats
# dsm's commit-msg piece of core's git hook runner (anfs-ov2uo): in a repo a docs store counts, a
# commit with no Dsm-Item: trailer gets a warning, never a refusal. The repos use the runner
# (distro/lib/anfs/git-hooks) through core.hooksPath, its pieces dsm's alone (ANFS_HOOKS_PIECES).
# Run: bats packages/dsm/tests/hooks.bats </dev/null

load helper

setup() {
  dsm_setup
  governed
  RUNNER=$(cd -P "$PKG/../../distro/lib/anfs/git-hooks" && pwd -P)
  mkdir -p "$BATS_TEST_TMPDIR/pieces"
  ln -s "$PKG/home/.local/lib/anfs.d/dsm" "$BATS_TEST_TMPDIR/pieces/dsm"
  export ANFS_HOOKS_PIECES="$BATS_TEST_TMPDIR/pieces"
  ln -s "$DSM" "$BATS_TEST_TMPDIR/bin/dsm"
  git -C "$HOME/repo" config core.hooksPath "$RUNNER"
  git -C "$HOME/docs" config core.hooksPath "$RUNNER"
}

# commit in <repo> with <message>: its stderr into $output, its status into $status
commit() { run git -C "$HOME/$1" commit -q --allow-empty -m "$2"; }

@test "a governed repo: a commit with no Dsm-Item: is warned of, naming the store, and made" {
  before=$(git -C "$HOME/repo" rev-list --count HEAD)
  commit repo "work, no trailer"
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: dsm: this commit names no item: no Dsm-Item: trailer (this repo is one the store anfs counts)"* ]]
  [[ "$output" == *"one line per item it serves"* ]]
  [ "$(git -C "$HOME/repo" rev-list --count HEAD)" -eq $(( before + 1 )) ]
  # the store's own repo too
  commit docs "a doc, no trailer"
  [ "$status" -eq 0 ]
  [[ "$output" == *"the store anfs counts"* ]]
}

@test "a trailer, two trailers, or a lowercase one: nothing said" {
  commit repo "$(printf 'work\n\nDsm-Item: anfs-k3q7')"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  commit repo "$(printf 'both\n\nDsm-Item: anfs-k3q7\nDsm-Item: anfs-x9z2')"
  [ -z "$output" ]
  commit repo "$(printf 'lower\n\ndsm-item: anfs-k3q7')"
  [ -z "$output" ]
  # a Dsm-Item: in the body, not the trailers, is no trailer
  commit repo "$(printf 'x\n\nDsm-Item: anfs-k3q7 is in the body\nand more text')"
  [[ "$output" == *"names no item"* ]]
}

@test "a worktree of a governed repo is governed; a repo no store counts, a fixup, and anfs.hook.dsm off are untouched" {
  git -C "$HOME/repo" worktree add -q -b job "$HOME/wt"
  commit wt "in a worktree"
  [ "$status" -eq 0 ]
  [[ "$output" == *"names no item"* ]]
  repo other
  git -C "$HOME/other" config core.hooksPath "$RUNNER"
  commit other "not governed"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  commit repo "fixup! work"
  [ -z "$output" ]
  git -C "$HOME/repo" config anfs.hook.dsm off
  commit repo "off"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "fails open: dsm failing, or not there, leaves the commit made and nothing said" {
  rm "$BATS_TEST_TMPDIR/bin/dsm"
  printf '#!/usr/bin/env bash\nexit 1\n' > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"
  commit repo "dsm broken"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  rm "$BATS_TEST_TMPDIR/bin/dsm"
  commit repo "no dsm"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
