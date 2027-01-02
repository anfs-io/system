#!/usr/bin/env bats
# wim at core's pre-commit (anfs-g2buy): the items and units the index changes are held to their
# own rules (wim item|unit validate --staged, the runner's for the tools whose kinds the index
# changes), each a row of the validate group's, on stderr; a fail refuses the commit. The repos
# use the runner (distro/lib/anfs/git-hooks) through core.hooksPath, its checkers wim's pre-commit
# and dsm's commit-msg (_ANFS_GIT_CHECKERS).
# Run: bats packages/wim/tests/hooks.bats </dev/null

load helper

setup() {
  wim_setup
  governed
  RUNNER=$(cd -P "$PKG/../../distro/lib/anfs/git-hooks" && pwd -P)
  mkdir -p "$BATS_TEST_TMPDIR/pieces"
  export _ANFS_HOOKS_PIECES="$BATS_TEST_TMPDIR/pieces" _ANFS_GIT_CHECKERS="wim:pre-commit dsm:commit-msg"
  ln -s "$WIM" "$BATS_TEST_TMPDIR/bin/wim"
  ln -sfn "$DSM" "$BATS_TEST_TMPDIR/bin/dsm"
  git -C "$HOME/repo" config core.hooksPath "$RUNNER"
  git -C "$HOME/docs" config core.hooksPath "$RUNNER"
}

# commit in <repo> with <message>: its stderr into $output, its status into $status
commit() { run git -C "$HOME/$1" commit -q --allow-empty -m "$2"; }

@test "pre-commit: the items and units the index changes, their own rules (wim item|unit validate --staged): a fail refuses, a warn is said" {
  file docs/records/anfs-k3q7-one.md '---\ntype: item\nid: anfs-k3q7\ntitle: One\nkind: chore\nstate: ready\nunit_id: nope\n---\n# One\n'
  file docs/records/alpha.md '---\ntype: document\nkind: unit\nid: alpha\nobjective: The first.\nstate: active\ncolour: red\n---\n'
  git -C "$HOME/docs" add records
  before=$(git -C "$HOME/docs" rev-list --count HEAD)
  commit docs "$(printf 'one\n\nDsm-Item: anfs-k3q7')"
  [ "$status" -ne 0 ]
  [[ "$output" == *"records/anfs-k3q7-one.md"*"enum"*"fail"*"kind: chore is not one of"* ]] || { echo "$output"; false; }
  # every key declared (Quire's closed types, spigot Q13): an undeclared one a fail
  [[ "$output" == *"records/alpha.md"*"field"*"fail"*"unknown field: colour"* ]]
  # a unit no file names is the store's rule (wim validate), not the record's
  [[ "$output" != *"nope"* ]]
  [ "$(git -C "$HOME/docs" rev-list --count HEAD)" -eq "$before" ]
  # as the index holds it: fixed and staged, the commit is made, the warn said
  sed -i.bak 's/^kind: chore$/kind: task/' "$HOME/docs/records/anfs-k3q7-one.md" && rm -f "$HOME/docs/records/"*.bak
  # a field of another kind is a warning; an x- key (OKF's extension) is never checked
  sed -i.bak 's/^colour: red$/item_ids: [anfs-k3q7]\nx-colour: red/' "$HOME/docs/records/alpha.md" && rm -f "$HOME/docs/records/"*.bak
  git -C "$HOME/docs" add records
  commit docs "$(printf 'one\n\nDsm-Item: anfs-k3q7')"
  [ "$status" -eq 0 ]
  [[ "$output" == *"item_ids: kind unit has none"* && "$output" != *"kind: chore"* && "$output" != *colour* ]]
  # the rows of one record, by its file or id, and of every one
  cd "$HOME/docs"
  run wim item validate records/anfs-k3q7-one.md --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.[0] | .thing + " " + .rule + " " + .status')" = "records/anfs-k3q7-one.md item ok" ]
  run wim unit validate
  [ "$status" -eq 0 ]
  [[ "$output" == *$'records/alpha.md\tfield\twarn\titem_ids: kind unit has none'* ]]
  run wim unit validate --strict
  [ "$status" -eq 1 ]
}
