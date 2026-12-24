#!/usr/bin/env bats
# dsm git check commit-msg, as core's git hook runner calls it (anfs-ov2uo, anfs-860hm,
# anfs-0iq1y): in a repo a docs store counts, a commit with no Dsm-Item: trailer gets a warning;
# one whose Dsm-Item: is in a paragraph above the last (git reads only the last) is refused; each
# a row of the validate group's (anfs-g2buy), on stderr. At pre-commit (core's) the items and
# units the index changes are held to their own rules (dsm validate item|unit --staged). The
# repos use the runner (distro/lib/anfs/git-hooks) through core.hooksPath, its checker dsm alone
# (ANFS_GIT_CHECKERS); dsm has no piece (the check took its place).
# Run: bats packages/dsm/tests/hooks.bats </dev/null

load helper

setup() {
  dsm_setup
  governed
  RUNNER=$(cd -P "$PKG/../../distro/lib/anfs/git-hooks" && pwd -P)
  mkdir -p "$BATS_TEST_TMPDIR/pieces"
  export ANFS_HOOKS_PIECES="$BATS_TEST_TMPDIR/pieces" ANFS_GIT_CHECKERS="dsm:commit-msg"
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
  [[ "$output" == *"commit message"*"trailer.none"*"warn"*"names no item: no Dsm-Item: trailer (a repo the store anfs counts)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"one line per item it serves"* ]]
  [[ "$output" == *"dsm git check commit-msg: 1 warn"* && "$output" == *"git commit --amend --no-edit --trailer 'Dsm-Item: <id>'"* ]] || { echo "$output"; false; }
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

@test "fails open: dsm failing (not with 1, a refusal), or not there, leaves the commit made and nothing said" {
  rm "$BATS_TEST_TMPDIR/bin/dsm"
  printf '#!/usr/bin/env bash\nexit 70\n' > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"
  commit repo "dsm broken"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  rm "$BATS_TEST_TMPDIR/bin/dsm"
  commit repo "no dsm"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a Dsm-Item: in a paragraph above the last (the split form) is refused, with the fix; the message kept; one block passes" {
  before=$(git -C "$HOME/repo" rev-list --count HEAD)
  commit repo "$(printf 'split\n\nDsm-Item: anfs-k3q7\n\nCo-Authored-By: A <a@example.com>')"
  [ "$status" -ne 0 ]
  [[ "$output" == *"trailer.block"*"fail"*"a Dsm-Item: trailer above its last paragraph"*"the store anfs counts"* ]] || { echo "$output"; false; }
  [[ "$output" == *"put the trailers in one block at the end"*"git commit --trailer"* ]]
  [[ "$output" == *"git commit -e -F "*"COMMIT_EDITMSG"* ]] || { echo "$output"; false; }
  [ "$(git -C "$HOME/repo" rev-list --count HEAD)" -eq "$before" ]
  grep -q '^Dsm-Item: anfs-k3q7$' "$HOME/repo/.git/COMMIT_EDITMSG"
  # in the last block and another too: refused
  commit repo "$(printf 'both\n\nDsm-Item: anfs-k3q7\n\nDsm-Item: anfs-x9z2\nCo-Authored-By: A <a@example.com>')"
  [ "$status" -ne 0 ]
  # one block, as --trailer writes it: nothing said
  run git -C "$HOME/repo" commit -q --allow-empty -m block --trailer "Dsm-Item: anfs-k3q7" --trailer "Co-Authored-By: A <a@example.com>"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # prose naming it, no trailer: the warning, the commit made
  commit repo "$(printf 'prose\n\nSee the Dsm-Item: trailer.\n\nCo-Authored-By: A <a@example.com>')"
  [ "$status" -eq 0 ]
  [[ "$output" == *"names no item"* ]]
  # in the store's own repo too; a repo no store counts: untouched
  commit docs "$(printf 'split\n\nDsm-Item: anfs-k3q7\n\nCo-Authored-By: A <a@example.com>')"
  [ "$status" -ne 0 ]
  repo other
  git -C "$HOME/other" config core.hooksPath "$RUNNER"
  commit other "$(printf 'split\n\nDsm-Item: anfs-k3q7\n\nCo-Authored-By: A <a@example.com>')"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "the runner: a tool that checks the hook runs, its piece does not; one that does not check it keeps its piece" {
  # a piece of dsm's that would say so: not run while dsm checks commit-msg
  mkdir -p "$BATS_TEST_TMPDIR/pieces2/dsm/hooks" "$BATS_TEST_TMPDIR/pieces2/other/hooks"
  printf '#!/usr/bin/env bash\necho "dsm piece ran" >&2\n' > "$BATS_TEST_TMPDIR/pieces2/dsm/hooks/commit-msg"
  printf '#!/usr/bin/env bash\necho "other piece ran" >&2\n' > "$BATS_TEST_TMPDIR/pieces2/other/hooks/commit-msg"
  chmod +x "$BATS_TEST_TMPDIR"/pieces2/*/hooks/commit-msg
  export ANFS_HOOKS_PIECES="$BATS_TEST_TMPDIR/pieces2"
  commit repo "$(printf 'block\n\nDsm-Item: anfs-k3q7')"
  [ "$status" -eq 0 ]
  [[ "$output" != *"dsm piece ran"* && "$output" == *"other piece ran"* ]]
  # dsm checks no commit-msg: its piece runs
  ANFS_GIT_CHECKERS="dsm:pre-push" commit repo "$(printf 'block\n\nDsm-Item: anfs-k3q7')"
  [[ "$output" == *"dsm piece ran"* ]]
  # the installed packages' checks, from ppm list --meta git.checks (no override): this
  # checkout's dsm says commit-msg; with none installed, none
  unset ANFS_GIT_CHECKERS
  run bash -c 'source "$1/paths.sh"; source "$1/git.sh"; anfs_git_checkers commit-msg' _ "$PKG/../../distro/lib/anfs"
  [ "$status" -eq 0 ]
}

@test "pre-commit: the items and units the index changes, their own rules (dsm validate item|unit --staged): a fail refuses, a warn is said" {
  export ANFS_GIT_CHECKERS="dsm:pre-commit,commit-msg"
  file docs/items/anfs-k3q7-one.md '---\ntype: item\nid: anfs-k3q7\ntitle: One\nkind: chore\nstate: ready\nunit: nope\n---\n# One\n'
  file docs/units/alpha.md '---\ntype: unit\nid: alpha\nobjective: The first.\nstate: active\ncolour: red\n---\n'
  git -C "$HOME/docs" add items units
  before=$(git -C "$HOME/docs" rev-list --count HEAD)
  commit docs "$(printf 'one\n\nDsm-Item: anfs-k3q7')"
  [ "$status" -ne 0 ]
  [[ "$output" == *"items/anfs-k3q7-one.md"*"enum"*"fail"*"kind: chore is not one of"* ]] || { echo "$output"; false; }
  [[ "$output" == *"units/alpha.md"*"field"*"warn"*"unknown field: colour"* ]]
  # a unit no file names is the store's rule (validate store), not the record's
  [[ "$output" != *"nope"* ]]
  [ "$(git -C "$HOME/docs" rev-list --count HEAD)" -eq "$before" ]
  # as the index holds it: fixed and staged, the commit is made, the warn said
  sed -i.bak 's/^kind: chore$/kind: task/' "$HOME/docs/items/anfs-k3q7-one.md" && rm -f "$HOME/docs/items/"*.bak
  git -C "$HOME/docs" add items
  commit docs "$(printf 'one\n\nDsm-Item: anfs-k3q7')"
  [ "$status" -eq 0 ]
  [[ "$output" == *"unknown field: colour"* && "$output" != *"kind: chore"* ]]
  # the rows of one record, by its file or id, and of every one
  cd "$HOME/docs"
  run dsm validate item items/anfs-k3q7-one.md --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | .thing + " " + .rule + " " + .status')" = "items/anfs-k3q7-one.md item ok" ]
  run dsm validate unit
  [ "$status" -eq 0 ]
  [[ "$output" == *$'units/alpha.md\tfield\twarn\tunknown field: colour'* ]]
  run dsm validate unit --strict
  [ "$status" -eq 1 ]
}
