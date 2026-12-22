#!/usr/bin/env bats
# `anfs src push` (lib/anfs/repo.sh: anfs_repo_push_cli, the command wsm repo push shares): names
# or --all, -n, one row per source, the exit status. The real anfs in a temp $HOME; every source is
# cloned from a temporary bare repo under the test's directory, so nothing is pushed anywhere else.
# Run: bats packages/anfs/tests/push.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash git; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON
  # Every XDG_* and anfs/wsm/anfsd home inside the test's directory (the defaults under HOME)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" ANFS_SOURCES_HOME="$SOURCES"
  export WSM_CONFIG_HOME="$XDG_CONFIG_HOME/wsm" WSM_DATA_HOME="$XDG_DATA_HOME/wsm" WSM_CACHE_HOME="$XDG_CACHE_HOME/wsm"
  export WSM_STATE_HOME="$XDG_STATE_HOME/wsm" WSM_SPACES_HOME="$HOME/spaces" ANFSD_STATE_HOME="$XDG_STATE_HOME/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  printf 'sources:\n' > "$HOME/.config/anfs/sources.yml"
}

# Source <alias>: a bare remote with one commit on main, cloned into the sources
source_of() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare -b main "$bare"
  git init -q -b main "$work"
  echo "$1" > "$work/README"
  git -C "$work" add README
  git -C "$work" commit -qm init
  git -C "$work" push -q "$bare" main
  printf '  %s: {url: "file://%s"}\n' "$1" "$bare" >> "$HOME/.config/anfs/sources.yml"
  git clone -q "file://$bare" "$SOURCES/$1"
}

# <n> commits in source <alias>'s clone
commits() { local i; for (( i = 0; i < $2; i++ )); do git -C "$SOURCES/$1" commit -q --allow-empty -m "c$i"; done; }

# The commit main is at in <alias>'s remote, and in its clone
at_remote() { git -C "$T/remotes/$1.git" rev-parse main; }
at_clone() { git -C "$SOURCES/$1" rev-parse HEAD; }

push() { "$ANFS" src push "$@" </dev/null; }

# A stub of anfs-dev's pre-push hook in <alias>'s clone (never the real one: GIT_CONFIG_GLOBAL is
# /dev/null, so no core.hooksPath). Each call is a line in $T/<alias>.calls. <mode>: once (the first
# push commits a bump on HEAD and refuses with `bumped: push again`, the next goes), always (every
# push does), still (refuses with that line but commits nothing).
pre_push_stub() {
  local hook="$SOURCES/$1/.git/hooks/pre-push" calls="$T/$1.calls"
  mkdir -p "${hook%/*}"
  cat > "$hook" <<SH
#!/usr/bin/env bash
echo call >> "$calls"
case $2 in
  once) [[ \$(wc -l < "$calls") -gt 1 ]] && exit 0 ;;
  still) echo "error: bumped: push again" >&2; exit 1 ;;
esac
echo bumped >> VERSION
git add VERSION
git commit --no-verify -qm "versions: $1 0.1.\$(wc -l < "$calls")"
echo "meta: committed" >&2
echo "error: bumped: push again" >&2
exit 1
SH
  chmod +x "$hook"
}
calls() { wc -l < "$T/$1.calls" | tr -d ' '; }

@test "names: each outcome is a row; one failure is exit 1, and every source is still tried" {
  source_of ahead; source_of same; source_of loose; source_of loose2; source_of moved; source_of dirty
  commits ahead 2
  git -C "$SOURCES/loose" checkout -qb topic
  commits loose 1
  git -C "$SOURCES/loose2" checkout -q --detach
  commits moved 1
  git -C "$T/work/moved" commit -q --allow-empty -m theirs
  git -C "$T/work/moved" push -q "$T/remotes/moved.git" main
  commits dirty 1
  echo mine >> "$SOURCES/dirty/README"
  run push ahead same loose loose2 moved dirty
  [ "$status" -eq 1 ]
  [[ "$output" == *$'ahead\tpushed 2\tmain\torigin/main'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'same\tup to date\tmain\torigin/main'* ]]
  [[ "$output" == *$'loose\tno upstream\ttopic\t-'* ]]
  [[ "$output" == *$'loose2\tdetached\t-\t-'* ]]
  [[ "$output" == *$'moved\trejected\tmain\torigin/main'* ]]
  [[ "$output" == *"anfs: warning: moved: rejected: ! [rejected] main -> main (fetch first)"* ]]
  [[ "$output" == *$'dirty\tpushed 1 (uncommitted changes left)\tmain\torigin/main'* ]]
  [ "$(at_remote ahead)" = "$(at_clone ahead)" ]
  [ "$(at_remote dirty)" = "$(at_clone dirty)" ]
  [ "$(tail -1 "$SOURCES/dirty/README")" = mine ]
  [ "$(at_remote moved)" != "$(at_clone moved)" ]
  [ -z "$(git -C "$T/remotes/loose.git" branch --list topic)" ]
  # all pushed or up to date: 0
  run push ahead same dirty
  [ "$status" -eq 0 ]
  [[ "$output" == *$'ahead\tup to date'* && "$output" == *$'dirty\tup to date'* ]]
}

@test "--all is every source ahead of its upstream, in list order; none ahead says so" {
  source_of a; source_of b; source_of c
  run push --all
  [ "$status" -eq 0 ]
  [ "$output" = "Nothing to push: no source is ahead of its upstream" ]
  run "$ANFS" --json src push --all </dev/null
  [ "$output" = "[]" ]
  commits c 1
  commits a 3
  run push --all
  [ "$status" -eq 0 ]
  [ "$output" = $'a\tpushed 3\tmain\torigin/main\nc\tpushed 1\tmain\torigin/main' ]
  [ "$(at_remote a)" = "$(at_clone a)" ] && [ "$(at_remote c)" = "$(at_clone c)" ]
}

@test "neither names nor --all is a usage error that lists the ahead sources; both too" {
  source_of a; source_of b; source_of c
  run push
  [ "$status" -eq 64 ]
  [[ "$output" == *"name the sources to push, or --all (none is ahead of its upstream)"* ]]
  commits a 1
  commits c 1
  run push
  [ "$status" -eq 64 ]
  [[ "$output" == *"anfs: name the sources to push, or --all for every one ahead of its upstream: a, c"* ]]
  [[ "$output" == *"usage: anfs src push"* ]]
  run push a --all
  [ "$status" -eq 64 ]
  [[ "$output" == *"names or --all, not both"* ]]
  [ "$(at_remote a)" != "$(at_clone a)" ]
}

@test "-n says what would be pushed (branch, upstream, commits) and pushes nothing" {
  local before
  source_of a; source_of b
  commits a 2
  echo x >> "$SOURCES/a/README"
  before=$(at_remote a)
  run push -n --all
  [ "$status" -eq 0 ]
  [ "$output" = $'a\twould push 2 (uncommitted changes left)\tmain\torigin/main' ]
  run push --dry-run a b
  [ "$status" -eq 0 ]
  [[ "$output" == *$'b\tup to date'* ]]
  [ "$(at_remote a)" = "$before" ]
}

@test "an unknown name is 1 before anything is pushed; a name given twice is pushed once" {
  local before
  source_of a
  commits a 1
  before=$(at_remote a)
  run push a nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"no source 'nope' (anfs src list)"* ]]
  [ "$(at_remote a)" = "$before" ]
  run push a a
  [ "$status" -eq 0 ]
  [ "$output" = $'a\tpushed 1\tmain\torigin/main' ]
}

@test "a source listed but not cloned is a row (not cloned), and a failure" {
  source_of a
  printf '  gone: {url: "file://%s/remotes/gone.git"}\n' "$T" >> "$HOME/.config/anfs/sources.yml"
  run push gone a
  [ "$status" -eq 1 ]
  [[ "$output" == *$'gone\tnot cloned\t-\t-'* && "$output" == *$'a\tup to date'* ]]
}

@test "--json: the keys, with commits and git's error line" {
  source_of a; source_of moved
  commits a 1
  commits moved 1
  git -C "$T/work/moved" commit -q --allow-empty -m theirs
  git -C "$T/work/moved" push -q "$T/remotes/moved.git" main
  ANFS_TABLE= run --separate-stderr "$ANFS" src push a moved --json </dev/null
  [ "$status" -eq 1 ]
  [ "$output" = '[{"source":"a","status":"pushed 1","branch":"main","upstream":"origin/main","commits":"1","error":null},{"source":"moved","status":"rejected","branch":"main","upstream":"origin/main","commits":"1","error":"! [rejected] main -> main (fetch first)"}]' ]
}

@test "the argument completes with the sources; the options are declared" {
  source_of a; source_of b
  run "$ANFS" __complete src push ""
  [ "$output" = $'a\nb' ]
  run "$ANFS" __complete src push -
  [[ "$output" == *--all* && "$output" == *--dry-run* && "$output" == *-n* ]]
  run "$ANFS" __complete src ""
  [[ "$output" == *$'push\tPush the current branch'* ]]
}

@test "bumped: push again: pushed once more, by itself, and the row says so" {
  source_of a
  commits a 2
  pre_push_stub a once
  run push a
  [ "$status" -eq 0 ]
  [ "$output" = $'a\tpushed 3 (after version bump)\tmain\torigin/main' ] || { echo "$output"; false; }
  [ "$(calls a)" = 2 ]
  [ "$(at_remote a)" = "$(at_clone a)" ]
  [[ "$(git -C "$SOURCES/a" log -1 --format=%s)" == "versions: a "* ]]
  ANFS_TABLE= run --separate-stderr "$ANFS" src push a --json </dev/null
  [ "$output" = '[{"source":"a","status":"up to date","branch":"main","upstream":"origin/main","commits":"0","error":null}]' ]
}

@test "bumped: push again twice is one retry, then rejected; without a new commit no retry at all" {
  source_of a; source_of b
  commits a 1; commits b 1
  pre_push_stub a always
  pre_push_stub b still
  ANFS_TABLE= run --separate-stderr "$ANFS" src push a b --json </dev/null
  [ "$status" -eq 1 ]
  [ "$output" = '[{"source":"a","status":"rejected (after version bump)","branch":"main","upstream":"origin/main","commits":"2","error":"error: bumped: push again"},{"source":"b","status":"rejected","branch":"main","upstream":"origin/main","commits":"1","error":"error: bumped: push again"}]' ] || { echo "$output"; false; }
  [ "$(calls a)" = 2 ]
  [ "$(calls b)" = 1 ]
  [ "$(at_remote a)" != "$(at_clone a)" ]
  [ "$(at_remote b)" != "$(at_clone b)" ]
}
