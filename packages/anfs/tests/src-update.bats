#!/usr/bin/env bats
# `anfs src update` never drops a commit (anfs-ox8c): a source whose branch has commits of its own
# and whose upstream moved is rebased when that applies cleanly, else left as it was, its commits
# named; a clean one is fast-forwarded; the update ends with a line per source with unpushed
# commits. The real anfs in a temp HOME (every XDG directory in it); every source is cloned from a
# temporary bare repo under the test's directory (file://), so nothing reaches the network.
# Run: bats packages/anfs/tests/src-update.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

load not

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/anfs/home/.local/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$SOURCES"
  ln -s "$(cd "$packages/anfs/home/.local/lib/anfs" && pwd)" "$HOME/.local/lib/anfs"
  for t in bash git yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" ANFS_SOURCES_HOME="$SOURCES"
  export WSM_CONFIG_HOME="$XDG_CONFIG_HOME/wsm" WSM_DATA_HOME="$XDG_DATA_HOME/wsm" WSM_CACHE_HOME="$XDG_CACHE_HOME/wsm"
  export WSM_STATE_HOME="$XDG_STATE_HOME/wsm" WSM_SPACES_HOME="$HOME/spaces" ANFSD_STATE_HOME="$XDG_STATE_HOME/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  : > "$HOME/.config/anfs/user.list"
  : > "$HOME/.config/anfs/system.list"
}

# Source <alias> in [list] (user): a bare remote with one commit on main (a package and a space in
# it), cloned into the sources
source_of() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare -b main "$bare"
  git init -q -b main "$work"
  mkdir -p "$work/packages/p1" "$work/packages/p2" "$work/spaces/a/b"
  echo "version: 0.1.0" > "$work/packages/p1/package.yml"
  echo "version: 0.1.0" > "$work/packages/p2/package.yml"
  echo "id: a" > "$work/spaces/a/space.yml"
  echo "id: a/b" > "$work/spaces/a/b/space.yml"
  git -C "$work" add -A
  git -C "$work" commit -qm "init $1"
  git -C "$work" push -q "$bare" main
  printf 'file://%s  %s\n' "$bare" "$1" >> "$HOME/.config/anfs/${2:-user}.list"
  git clone -q "file://$bare" "$SOURCES/$1"
}

# <n> commits pushed to source <alias>'s remote by someone else (its clone does not have them)
upstream_commits() {
  local i
  for (( i = 0; i < $2; i++ )); do git -C "$T/work/$1" commit -q --allow-empty -m "up$i"; done
  git -C "$T/work/$1" push -q "$T/remotes/$1.git" main
}

# A commit in source <alias>'s clone (not pushed) writing <file> <text>
local_commit() {
  echo "$3" > "$SOURCES/$1/$2"
  git -C "$SOURCES/$1" add "$2"
  git -C "$SOURCES/$1" commit -qm "mine: $2"
}

# A commit pushed to source <alias>'s remote by someone else, writing <file> <text>
upstream_commit() {
  echo "$3" > "$T/work/$1/$2"
  git -C "$T/work/$1" add "$2"
  git -C "$T/work/$1" commit -qm "theirs: $2"
  git -C "$T/work/$1" push -q "$T/remotes/$1.git" main
}

# The subjects of source <alias>'s HEAD history, oldest first, one line
subjects() { git -C "$SOURCES/$1" log --reverse --format=%s | paste -sd, -; }

@test "update: a clean source is fast-forwarded; nothing unpushed, no unpushed line" {
  source_of a
  upstream_commits a 2
  run "$ANFS" src update a </dev/null
  [ "$status" -eq 0 ]
  [ "$(git -C "$SOURCES/a" rev-parse HEAD)" = "$(git -C "$T/remotes/a.git" rev-parse main)" ]
  not grep -q unpushed <<< "$output"
}

@test "update: commits of yours and an upstream that moved, applying cleanly: rebased, kept, said" {
  source_of a
  local_commit a mine.txt mine
  upstream_commit a theirs.txt theirs
  run "$ANFS" src update a </dev/null
  [ "$status" -eq 0 ]
  grep -qx "Rebased a: 1 commit of yours onto origin/main (not pushed yet)" <<< "$output"
  [ "$(subjects a)" = "init a,theirs: theirs.txt,mine: mine.txt" ]
  [ "$(cat "$SOURCES/a/mine.txt")" = mine ]
  [ "$(cat "$SOURCES/a/theirs.txt")" = theirs ]
  [ "${lines[${#lines[@]}-2]}" = "a: 1 unpushed" ]
  [ "${lines[${#lines[@]}-1]}" = "Push them: anfs src push a" ]
}

@test "update: commits of yours that conflict with the upstream: nothing changed, the commits named, how to keep them" {
  source_of a
  source_of b
  local_commit a same.txt mine
  local_commit a other.txt mine2
  upstream_commit a same.txt theirs
  upstream_commits b 1
  local head
  head=$(git -C "$SOURCES/a" rev-parse HEAD)
  run "$ANFS" src update </dev/null
  [ "$status" -eq 1 ]
  # never dropped, never moved, no rebase left half done, the tree as it was
  [ "$(git -C "$SOURCES/a" rev-parse HEAD)" = "$head" ]
  [ "$(cat "$SOURCES/a/same.txt")" = mine ]
  [ -z "$(git -C "$SOURCES/a" status --porcelain)" ]
  [ ! -d "$SOURCES/a/.git/rebase-merge" ]
  [ ! -d "$SOURCES/a/.git/rebase-apply" ]
  local short
  short=$(git -C "$SOURCES/a" rev-parse --short HEAD)
  grep -qx "Not updating a: 2 commits here are not on origin/main, which moved too, and they do not rebase cleanly onto it:" <<< "$output"
  grep -qx "  $short mine: other.txt" <<< "$output"
  grep -qx "  [0-9a-f]* mine: same.txt" <<< "$output"
  grep -qx "Nothing was changed. Keep them before anything moves this branch:" <<< "$output"
  grep -qxF "  rebase them by hand, then push: git -C $SOURCES/a rebase origin/main; anfs src push a" <<< "$output"
  grep -qxF "  or keep them on a branch: git -C $SOURCES/a branch unpushed-$short $short" <<< "$output"
  # the other source was still updated
  [ "$(git -C "$SOURCES/b" rev-parse HEAD)" = "$(git -C "$T/remotes/b.git" rev-parse main)" ]
  [ "${lines[${#lines[@]}-2]}" = "a: 2 unpushed" ]
  [ "${lines[${#lines[@]}-1]}" = "Push them: anfs src push a" ]
}

@test "update: commits of yours and an upstream that has not moved: left alone, said as unpushed" {
  source_of a
  local_commit a mine.txt mine
  local head
  head=$(git -C "$SOURCES/a" rev-parse HEAD)
  run "$ANFS" src update a </dev/null
  [ "$status" -eq 0 ]
  [ "$(git -C "$SOURCES/a" rev-parse HEAD)" = "$head" ]
  grep -qx "a: 1 unpushed" <<< "$output"
}

@test "update: a branch that tracks no upstream fails, untouched, and is said" {
  source_of a
  git -C "$SOURCES/a" checkout -qb loose
  local_commit a mine.txt mine
  local head
  head=$(git -C "$SOURCES/a" rev-parse HEAD)
  run "$ANFS" src update a </dev/null
  [ "$status" -eq 1 ]
  [ "$(git -C "$SOURCES/a" rev-parse HEAD)" = "$head" ]
  grep -qx "a: branch loose tracks no upstream (unpushed)" <<< "$output"
}

@test "the automatic update only fast-forwards: diverged commits are never rewritten unasked" {
  source_of a
  local_commit a mine.txt mine
  upstream_commit a theirs.txt theirs
  local head
  head=$(git -C "$SOURCES/a" rev-parse HEAD)
  # what every command's stale-source update runs
  run bash -c 'source "$1"; GITSRC_TOOL=anfs GITSRC_USER_LIST="$2/user.list" GITSRC_SYSTEM_LIST="$2/system.list"
    GITSRC_REPOS_DIR="$3" GITSRC_CACHE_DIR="$4" GITSRC_LINK_LOCAL=false; gitsrc_update --auto a' \
    _ "$HOME/.local/lib/anfs/sources.sh" "$HOME/.config/anfs" "$SOURCES" "$ANFS_CACHE_HOME" </dev/null
  [ "$(git -C "$SOURCES/a" rev-parse HEAD)" = "$head" ]
  grep -q "^Not updated (commits of yours, and the upstream moved): a" <<< "$output"
}

@test "nothing in anfs resets a source" {
  local lib="$BATS_TEST_DIRNAME/../home/.local"
  not grep -rnE 'reset +--(hard|keep)' "$lib/lib/anfs/sources.sh" "$lib/lib/anfs/repo.sh" "$lib/bin/anfs"
}
