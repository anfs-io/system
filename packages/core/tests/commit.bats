#!/usr/bin/env bats
# lib/anfs/commit.sh and cli.sh's --writes-source: --commit, --no-commit and ANFS_COMMIT; only
# the paths a command recorded (anfs_wrote) are committed, per repository, with a generated message
# and ANFS_COMMIT_TRAILERS; a repository mid-merge or -rebase, detached, or with the paths staged
# is refused (anfs-cgaui).
# Run: bats packages/core/tests/commit.bats </dev/null

load not

bats_require_minimum_version 1.5.0

unset ANFS_WORK ANFS_WORK_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$HOME"
  unset ANFS_JSON NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_QUIET ANFS_COMMIT ANFS_COMMIT_TRAILERS
  export ANFS_LOG=off
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig" GIT_CONFIG_NOSYSTEM=1
  git config --global user.name Test
  git config --global user.email test@example.com
  git config --global init.defaultBranch main
  A="$BATS_TEST_TMPDIR/a" B="$BATS_TEST_TMPDIR/b"
  for r in "$A" "$B"; do
    git init -q "$r"
    echo seed > "$r/seed"
    git -C "$r" add seed
    git -C "$r" commit -q -m seed
  done
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/paths.sh"
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo
cli_cmd new "Write files into repositories" --arg "path..." --writes-source --opt "--fail: Fail after writing"
cmd_new() {
  local p
  for p in "\$@"; do
    mkdir -p "\$(dirname "\$p")"
    echo new > "\$p"
    anfs_wrote "\$p"
  done
  ! \${CLI_OPT[fail]:-false} || anfs_die "it failed"
  [[ -z "\${MSG:-}" ]] || anfs_commit_message "\$MSG"
}
cli_cmd gone "Remove a file" --arg "path" --writes-source
cmd_gone() { rm -f "\$1"; anfs_wrote "\$1"; [[ -z "\${MSG:-}" ]] || anfs_commit_message "\$MSG"; }
cli_cmd plain "Writes, declares nothing" --arg "path"
cmd_plain() { echo x > "\$1"; anfs_wrote "\$1"; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

demo() { "$TOOL" "$@" </dev/null; }
head_msg() { git -C "$1" log -1 --format=%B; }
count() { git -C "$1" rev-list --count HEAD; }

@test "without --commit: written, not committed, and where to commit it said" {
  run demo new "$A/x/one.yml"
  [ "$status" -eq 0 ]
  [[ "$output" == *"next: commit it in $A (--commit does it)"* ]]
  [ "$(count "$A")" -eq 1 ]
  [ -f "$A/x/one.yml" ]
}

@test "--commit: only the paths written, a generated message, committed <sha> in <repo>" {
  echo other > "$A/other"
  git -C "$A" add other            # someone else's staged change: left staged
  echo dirty >> "$A/seed"          # and an unstaged one: left as it is
  run demo new "$A/x/one.yml" --commit
  [ "$status" -eq 0 ]
  sha=$(git -C "$A" rev-parse --short HEAD)
  [[ "$output" == *"committed $sha in $A"* ]]
  [ "$(head_msg "$A")" = "demo new $A/x/one.yml" ]
  [ "$(git -C "$A" show --name-only --format= HEAD)" = "x/one.yml" ]
  [ "$(git -C "$A" diff --cached --name-only)" = other ]
  [ "$(git -C "$A" diff --name-only)" = seed ]
}

@test "--commit over several repositories: one commit in each" {
  run demo new "$A/one" "$B/two" "$A/three" --commit
  [ "$status" -eq 0 ]
  [ "$(count "$A")" -eq 2 ] && [ "$(count "$B")" -eq 2 ]
  [ "$(git -C "$A" show --name-only --format= HEAD | sort | tr '\n' ' ')" = "one three " ]
  [ "$(git -C "$B" show --name-only --format= HEAD)" = two ]
  [[ "$output" == *"in $A"* && "$output" == *"in $B"* ]]
}

@test "a path written through a link is committed in the repository it is in" {
  ln -s "$A" "$BATS_TEST_TMPDIR/link"
  run demo new "$BATS_TEST_TMPDIR/link/via" --commit
  [ "$status" -eq 0 ]
  [ "$(git -C "$A" show --name-only --format= HEAD)" = via ]
}

@test "a file reached through a link to it is committed where the link leads" {
  echo old > "$A/space.yml"
  git -C "$A" add space.yml && git -C "$A" commit -q -m space
  mkdir -p "$BATS_TEST_TMPDIR/spaces"
  ln -s "$A/space.yml" "$BATS_TEST_TMPDIR/spaces/space.yml"
  run demo new "$BATS_TEST_TMPDIR/spaces/space.yml" --commit
  [ "$status" -eq 0 ]
  [ "$(git -C "$A" show --name-only --format= HEAD)" = space.yml ]
}

@test "a removal is committed; the message is the command's own when it sets one" {
  MSG="demo: away" run demo gone "$A/seed" --commit
  [ "$status" -eq 0 ]
  [ "$(head_msg "$A")" = "demo: away" ]
  [ "$(git -C "$A" show --name-status --format= HEAD)" = "D	seed" ]
}

@test "ANFS_COMMIT=auto commits; --no-commit leaves it; both flags is a usage error" {
  ANFS_COMMIT=auto run demo new "$A/one"
  [ "$status" -eq 0 ] && [ "$(count "$A")" -eq 2 ]
  ANFS_COMMIT=auto run demo new "$A/two" --no-commit
  [ "$status" -eq 0 ] && [ "$(count "$A")" -eq 2 ]
  [[ "$output" == *"commit it in"* ]]
  run demo new "$A/three" --commit --no-commit
  [ "$status" -eq 64 ]
  [ ! -e "$A/three" ]
}

@test "ANFS_COMMIT_TRAILERS: each trailer on the commit; none by default" {
  run demo new "$A/one" --commit
  [ "$(git -C "$A" log -1 --format="%(trailers)")" = "" ]
  ANFS_COMMIT_TRAILERS='Co-Authored-By: A <a@example.com>; Dsm-Item: x-1' run demo new "$A/two" --commit
  [ "$status" -eq 0 ]
  [ "$(git -C "$A" log -1 --format='%(trailers:key=Co-Authored-By,valueonly)' | head -n1)" = "A <a@example.com>" ]
  [ "$(git -C "$A" log -1 --format='%(trailers:key=Dsm-Item,valueonly)' | head -n1)" = "x-1" ]
}

@test "a failed command commits nothing" {
  run demo new "$A/one" --commit --fail
  [ "$status" -eq 1 ]
  [ "$(count "$A")" -eq 1 ]
}

@test "refused: the path staged by someone else; exit 1, the file left, nothing staged changed" {
  echo theirs > "$A/one"
  git -C "$A" add one
  run demo new "$A/one" --commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"not committed in $A: one is staged already"* ]]
  [ "$(count "$A")" -eq 1 ]
  [ "$(git -C "$A" diff --cached --name-only)" = one ]
}

@test "refused under ANFS_COMMIT=auto is a warning: the command still succeeds" {
  echo theirs > "$A/one"
  git -C "$A" add one
  ANFS_COMMIT=auto run demo new "$A/one"
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: not committed in $A"* ]]
}

@test "refused mid-merge, mid-rebase and on a detached HEAD; the other repository still committed" {
  : > "$(git -C "$A" rev-parse --absolute-git-dir)/MERGE_HEAD"
  run demo new "$A/one" "$B/two" --commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"not committed in $A: a merge is under way"* ]]
  [ "$(count "$A")" -eq 1 ] && [ "$(count "$B")" -eq 2 ]
  rm "$(git -C "$A" rev-parse --absolute-git-dir)/MERGE_HEAD"
  mkdir "$(git -C "$A" rev-parse --absolute-git-dir)/rebase-merge"
  run demo new "$A/two" --commit
  [ "$status" -eq 1 ] && [[ "$output" == *"a rebase is under way"* ]]
  rmdir "$(git -C "$A" rev-parse --absolute-git-dir)/rebase-merge"
  git -C "$A" checkout -q --detach
  run demo new "$A/three" --commit
  [ "$status" -eq 1 ] && [[ "$output" == *"detached HEAD"* ]]
}

@test "a worktree's own state counts: a rebase in the main checkout does not refuse a worktree" {
  git -C "$A" worktree add -q -b wt "$BATS_TEST_TMPDIR/wt"
  mkdir "$(git -C "$A" rev-parse --absolute-git-dir)/rebase-merge"
  run demo new "$BATS_TEST_TMPDIR/wt/one" --commit
  [ "$status" -eq 0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/wt" rev-parse --abbrev-ref HEAD)" = wt ]
  [ "$(git -C "$BATS_TEST_TMPDIR/wt" show --name-only --format= HEAD)" = one ]
}

@test "a path in no repository is said, and nothing else happens" {
  run demo new "$BATS_TEST_TMPDIR/loose/one" --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"is in no git repository"* ]]
}

@test "--json: the commit is a line of JSON, nothing else on stdout" {
  run --separate-stderr demo new "$A/one" --commit --json
  [ "$status" -eq 0 ]
  while IFS= read -r l; do yq -p json -e . <<< "$l" >/dev/null; done <<< "$output"
  [[ "$output" == *'"info":"committed '* ]]
}

@test "the declaration: --commit and --no-commit in the command's help, __commits names it, no -C" {
  run demo new -h
  [[ "$output" == *"--commit"* && "$output" == *"--no-commit"* ]]
  run demo plain -h
  [[ "$output" != *"--commit"* ]]
  run demo plain "$A/x" --commit
  [ "$status" -eq 64 ]
  [ "$("$TOOL" __commits | tr '\0' ' ')" = "new gone " ]
  run demo new "$A/one" -C
  [ "$status" -eq 64 ]
}

@test "a command that declares nothing is never committed and gets no hint" {
  ANFS_COMMIT=auto run demo plain "$A/x"
  [ "$status" -eq 0 ]
  [ "$(count "$A")" -eq 1 ]
  [[ "$output" != *"commit it"* ]]
}
