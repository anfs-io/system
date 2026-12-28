#!/usr/bin/env bats
# `anfs source pull` never drops a commit (anfs-ox8c): a source whose branch has commits of its own
# and whose upstream moved is rebased when that applies cleanly, else left as it was, its commits
# named; a clean one is fast-forwarded; the update ends with a line per source with unpushed
# commits. The real anfs in a temp HOME (every XDG directory in it); every source is cloned from a
# temporary bare repo under the test's directory (file://), so nothing reaches the network.
# Run: bats packages/core/tests/source-pull.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

load not
load orgs

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash git yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" _ANFS_SOURCES_DIR="$SOURCES"
  export ANFS_WSM_CONFIG_HOME="$XDG_CONFIG_HOME/anfs/tools/wsm" ANFS_WSM_DATA_HOME="$XDG_DATA_HOME/anfs/tools/wsm" ANFS_WSM_CACHE_HOME="$XDG_CACHE_HOME/anfs/tools/wsm"
  export ANFS_WSM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/wsm" ANFS_ANFSD_STATE_HOME="$XDG_STATE_HOME/anfs/tools/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ANFS_GITHUB="file://$T/remotes"
}

# Organisation <org> on this machine's list, its default source <org>/anfs: a bare remote
# (<remotes>/<org>/.anfs) with one commit on main (a package and a space in it), cloned at
# sources/<org>/anfs
source_of() {
  local bare="$T/remotes/$1/.anfs" work="$T/work/$1"
  mkdir -p "$T/remotes/$1"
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
  org "$1"
  git clone -q "file://$bare" "$SOURCES/$1/anfs"
}

# <n> commits pushed to source <org>/anfs's remote by someone else (its clone does not have them)
upstream_commits() {
  local i
  for (( i = 0; i < $2; i++ )); do git -C "$T/work/$1" commit -q --allow-empty -m "up$i"; done
  git -C "$T/work/$1" push -q "$T/remotes/$1/.anfs" main
}

# A commit in source <org>/anfs's clone (not pushed) writing <file> <text>
local_commit() {
  echo "$3" > "$SOURCES/$1/anfs/$2"
  git -C "$SOURCES/$1/anfs" add "$2"
  git -C "$SOURCES/$1/anfs" commit -qm "mine: $2"
}

# A commit pushed to source <org>/anfs's remote by someone else, writing <file> <text>
upstream_commit() {
  echo "$3" > "$T/work/$1/$2"
  git -C "$T/work/$1" add "$2"
  git -C "$T/work/$1" commit -qm "theirs: $2"
  git -C "$T/work/$1" push -q "$T/remotes/$1/.anfs" main
}

# The subjects of source <org>/anfs's HEAD history, oldest first, one line
subjects() { git -C "$SOURCES/$1/anfs" log --reverse --format=%s | paste -sd, -; }

@test "update: a clean source is fast-forwarded; nothing unpushed, no unpushed line" {
  source_of a
  upstream_commits a 2
  run "$ANFS" source pull a </dev/null
  [ "$status" -eq 0 ]
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$(git -C "$T/remotes/a/.anfs" rev-parse main)" ]
  not grep -q unpushed <<< "$output"
}

@test "update: commits of yours and an upstream that moved, applying cleanly: rebased, kept, said" {
  source_of a
  local_commit a mine.txt mine
  upstream_commit a theirs.txt theirs
  run "$ANFS" source pull a </dev/null
  [ "$status" -eq 0 ]
  grep -qx "Rebased a/anfs: 1 commit of yours onto origin/main (not pushed yet)" <<< "$output"
  [ "$(subjects a)" = "init a,theirs: theirs.txt,mine: mine.txt" ]
  [ "$(cat "$SOURCES/a/anfs/mine.txt")" = mine ]
  [ "$(cat "$SOURCES/a/anfs/theirs.txt")" = theirs ]
  [ "${lines[${#lines[@]}-2]}" = "a/anfs: 1 unpushed" ]
  [ "${lines[${#lines[@]}-1]}" = "Push them: anfs source push a/anfs" ]
}

@test "update: commits of yours that conflict with the upstream: nothing changed, the commits named, how to keep them" {
  source_of a
  source_of b
  local_commit a same.txt mine
  local_commit a other.txt mine2
  upstream_commit a same.txt theirs
  upstream_commits b 1
  local head
  head=$(git -C "$SOURCES/a/anfs" rev-parse HEAD)
  run "$ANFS" source pull </dev/null
  [ "$status" -eq 1 ]
  # never dropped, never moved, no rebase left half done, the tree as it was
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$head" ]
  [ "$(cat "$SOURCES/a/anfs/same.txt")" = mine ]
  [ -z "$(git -C "$SOURCES/a/anfs" status --porcelain)" ]
  [ ! -d "$SOURCES/a/anfs/.git/rebase-merge" ]
  [ ! -d "$SOURCES/a/anfs/.git/rebase-apply" ]
  local short
  short=$(git -C "$SOURCES/a/anfs" rev-parse --short HEAD)
  grep -qx "Not updating a/anfs: 2 commits here are not on origin/main, which moved too, and they do not rebase cleanly onto it:" <<< "$output"
  grep -qx "  $short mine: other.txt" <<< "$output"
  grep -qx "  [0-9a-f]* mine: same.txt" <<< "$output"
  grep -qx "Nothing was changed. Keep them before anything moves this branch:" <<< "$output"
  grep -qxF "  rebase them by hand, then push: git -C $SOURCES/a/anfs rebase origin/main; anfs source push a/anfs" <<< "$output"
  grep -qxF "  or keep them on a branch: git -C $SOURCES/a/anfs branch unpushed-$short $short" <<< "$output"
  # the other source was still updated
  [ "$(git -C "$SOURCES/b/anfs" rev-parse HEAD)" = "$(git -C "$T/remotes/b/.anfs" rev-parse main)" ]
  [ "${lines[${#lines[@]}-2]}" = "a/anfs: 2 unpushed" ]
  [ "${lines[${#lines[@]}-1]}" = "Push them: anfs source push a/anfs" ]
}

@test "update: commits of yours and an upstream that has not moved: left alone, said as unpushed" {
  source_of a
  local_commit a mine.txt mine
  local head
  head=$(git -C "$SOURCES/a/anfs" rev-parse HEAD)
  run "$ANFS" source pull a </dev/null
  [ "$status" -eq 0 ]
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$head" ]
  grep -qx "a/anfs: 1 unpushed" <<< "$output"
}

@test "update: a branch that tracks no upstream fails, untouched, and is said" {
  source_of a
  git -C "$SOURCES/a/anfs" checkout -qb loose
  local_commit a mine.txt mine
  local head
  head=$(git -C "$SOURCES/a/anfs" rev-parse HEAD)
  run "$ANFS" source pull a </dev/null
  [ "$status" -eq 1 ]
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$head" ]
  grep -qx "a/anfs: branch loose tracks no upstream (unpushed)" <<< "$output"
}

@test "update: a source git fails on is named in one line with git's reason, counted at the end, exit 1; the others are updated (anfs-zpbb)" {
  source_of a
  source_of b
  upstream_commits a 1
  mv "$T/remotes/b/.anfs" "$T/remotes/b/gone"
  run --separate-stderr "$ANFS" source pull </dev/null
  [ "$status" -eq 1 ]
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$(git -C "$T/remotes/a/.anfs" rev-parse main)" ]
  grep -q "^anfs: b/anfs: update failed: fatal: .*does not appear to be a git repository" <<< "$stderr"
  [ "$(grep -c . <<< "$stderr")" -eq 1 ]
  grep -qx "Not updated (failed, 1 source): b/anfs" <<< "$output"

  # ssh's own line, before git's "Could not read from remote repository", is the reason given
  mv "$T/remotes/b/gone" "$T/remotes/b/.anfs"
  local real
  real=$(readlink "$T/tools/git")
  rm "$T/tools/git"
  printf '#!/bin/sh\ncase " $* " in *" fetch "*)\n  printf "%%s\\n" "git@github.com: Permission denied (publickey)." "fatal: Could not read from remote repository." "" "Please make sure you have the correct access rights" >&2; exit 128;;\nesac\nexec "%s" "$@"\n' "$real" > "$T/tools/git"
  chmod +x "$T/tools/git"
  [ "$(command -v git)" = "$T/tools/git" ]
  run --separate-stderr "$ANFS" source pull b </dev/null
  [ "$status" -eq 1 ]
  grep -qx "anfs: b/anfs: update failed: git@github.com: Permission denied (publickey)." <<< "$stderr"
  grep -qx "Not updated (failed, 1 source): b/anfs" <<< "$output"
}

@test "the automatic update only fast-forwards: diverged commits are never rewritten unasked" {
  source_of a
  local_commit a mine.txt mine
  upstream_commit a theirs.txt theirs
  local head
  head=$(git -C "$SOURCES/a/anfs" rev-parse HEAD)
  # what every command's stale-source pull runs
  run bash -c 'source "$1"; GITSRC_TOOL=anfs GITSRC_LIST="$2/machine.yml" GITSRC_GITHUB="$5"
    GITSRC_REPOS_DIR="$3" GITSRC_CACHE_DIR="$4" GITSRC_LINK_LOCAL=false; gitsrc_update --auto a' \
    _ "$ANFS_LIB/sources.sh" "$HOME/.config/anfs" "$SOURCES" "$ANFS_CACHE_HOME" "$ANFS_GITHUB" </dev/null
  [ "$(git -C "$SOURCES/a/anfs" rev-parse HEAD)" = "$head" ]
  grep -q "^Not updated (commits of yours, and the upstream moved): a/anfs" <<< "$output"
}

@test "nothing in anfs resets a source" {
  local lib="$BATS_TEST_DIRNAME/../../../distro"
  [ -f "$lib/lib/anfs/sources.sh" ] && [ -f "$lib/lib/anfs/repo.sh" ] && [ -f "$lib/bin/anfs" ]
  not grep -rnE 'reset +--(hard|keep)' "$lib/lib/anfs/sources.sh" "$lib/lib/anfs/repo.sh" "$lib/bin/anfs"
}

@test "a source whose core.hooksPath is core's runner where core no longer is: source list and show say so, update moves it to this library's" {
  source_of a
  source_of b
  # where core was before it moved (sources/core, anfs-mku3m): no hook runs there, and git says nothing
  git -C "$SOURCES/a/anfs" config core.hooksPath "$SOURCES/core/distro/lib/anfs/git-hooks"
  # a path of the repo's own that is not there: said, never changed
  git -C "$SOURCES/b/anfs" config core.hooksPath "$T/gone-hooks"
  run "$ANFS" source list </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"a/anfs: core.hooksPath ~/.local/share/anfs/sources/core/distro/lib/anfs/git-hooks does not exist: no git hook runs there (anfs source pull a/anfs repairs it)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"b/anfs: core.hooksPath $T/gone-hooks does not exist"*"config core.hooksPath <dir>)"* ]] || { echo "$output"; false; }
  _ANFS_TABLE= run --separate-stderr "$ANFS" source list --json </dev/null
  [ "$(yq -p json -r '[.[] | .source + "=" + .hooks] | join(" ")' <<< "$output")" = "a/anfs=missing b/anfs=missing" ]
  _ANFS_TABLE= run --separate-stderr "$ANFS" source show a/anfs --json </dev/null
  [ "$(yq -p json -r .hooks <<< "$output")" = "$SOURCES/core/distro/lib/anfs/git-hooks" ]
  run "$ANFS" source pull a/anfs b/anfs </dev/null
  [ "$status" -eq 0 ]
  grep -qx "a/anfs: core.hooksPath moved to $ANFS_LIB/git-hooks (~/.local/share/anfs/sources/core/distro/lib/anfs/git-hooks does not exist)" <<< "$output" || { echo "$output"; false; }
  [ "$(git -C "$SOURCES/a/anfs" config core.hooksPath)" = "$ANFS_LIB/git-hooks" ]
  [ "$(git -C "$SOURCES/b/anfs" config core.hooksPath)" = "$T/gone-hooks" ]
  # repaired: nothing more said, and a worktree of it (sharing its config) runs the hooks
  run "$ANFS" source list </dev/null
  [[ "$output" != *"a/anfs: core.hooksPath"* ]] || { echo "$output"; false; }
  run "$ANFS" source show a/anfs </dev/null
  [[ "$output" == *"Git hooks: $ANFS_LIB/git-hooks"* ]] || { echo "$output"; false; }
  git -C "$SOURCES/a/anfs" worktree add -q -b job "$T/wt" main
  [ "$(git -C "$T/wt" rev-parse --git-path hooks)" = "$ANFS_LIB/git-hooks" ]
}

@test "update: with the runner's fixed place there (anfs/core's link), a source on a checkout's runner is moved to it, and said" {
  source_of a
  mkdir -p "$HOME/.local/lib"; ln -s "$ANFS_LIB/git-hooks" "$HOME/.local/lib/anfs-git-hooks"
  git -C "$SOURCES/a/anfs" config core.hooksPath "$ANFS_LIB/git-hooks"
  run "$ANFS" source pull a/anfs </dev/null
  [ "$status" -eq 0 ]
  grep -qx "a/anfs: core.hooksPath moved to ~/.local/lib/anfs-git-hooks (from $ANFS_LIB/git-hooks, core's checkout)" <<< "$output" || { echo "$output"; false; }
  [ "$(git -C "$SOURCES/a/anfs" config core.hooksPath)" = "$HOME/.local/lib/anfs-git-hooks" ]
  run "$ANFS" source pull a/anfs </dev/null
  [[ "$output" != *"core.hooksPath moved"* ]]
}

@test "update wires a source with no core.hooksPath to core's runner (its own config, never the global one), said once; a path of its own is left; a commit then runs the hooks (anfs-fzo46)" {
  source_of a
  source_of b
  mkdir "$SOURCES/b/anfs/.husky"; git -C "$SOURCES/b/anfs" config core.hooksPath .husky
  mkdir -p "$HOME/.local/lib"; ln -s "$ANFS_LIB/git-hooks" "$HOME/.local/lib/anfs-git-hooks"
  _ANFS_TABLE= run --separate-stderr "$ANFS" source list --json </dev/null
  [ "$(yq -p json -r '[.[] | .source + "=" + .hooks] | join(" ")' <<< "$output")" = "a/anfs=none b/anfs=ok" ] || { echo "$output"; false; }
  run "$ANFS" source pull a/anfs b/anfs </dev/null
  [ "$status" -eq 0 ]
  grep -qx "a/anfs: core.hooksPath set to ~/.local/lib/anfs-git-hooks (core's git hook runner)" <<< "$output" || { echo "$output"; false; }
  [[ "$output" != *"b/anfs: core.hooksPath"* ]] || { echo "$output"; false; }
  [ "$(git -C "$SOURCES/a/anfs" config --local core.hooksPath)" = "$HOME/.local/lib/anfs-git-hooks" ]
  [ "$(git -C "$SOURCES/b/anfs" config --local core.hooksPath)" = .husky ]
  run git config --global --get core.hooksPath
  [ "$status" -ne 0 ]
  run "$ANFS" source show a/anfs </dev/null
  [[ "$output" == *"Git hooks: ~/.local/lib/anfs-git-hooks"* ]] || { echo "$output"; false; }
  # wired: nothing more said
  run "$ANFS" source pull a/anfs </dev/null
  [[ "$output" != *"core.hooksPath"* ]] || { echo "$output"; false; }
  # a commit runs the pieces through the fixed place (a piece of a package zz, as a package links it)
  mkdir -p "$HOME/.local/lib/anfs.d/zz/hooks"
  printf '#!/bin/sh\necho zz >> "%s/ran"\n' "$T" > "$HOME/.local/lib/anfs.d/zz/hooks/pre-commit"
  chmod +x "$HOME/.local/lib/anfs.d/zz/hooks/pre-commit"
  _ANFS_GIT_CHECKERS= git -C "$SOURCES/a/anfs" commit -q --allow-empty -m x
  [ "$(cat "$T/ran")" = zz ]
}
