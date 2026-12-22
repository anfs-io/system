#!/usr/bin/env bats
# A source follows a ref (anfs-lje1i): ref: in the tool's own list or this machine's sources.yml, a tag or a branch. `src
# update` fetches the tags (pruning the deleted ones) and checks a tag out detached at it, a branch
# tracking origin's; no ref is the default branch, as before. `src add --ref`, `src set-ref`
# (--unset), and list/show saying it. The real anfs in a temp HOME (every XDG directory in it);
# every source is cloned from a temporary bare repo under the test's directory (file://).
# Run: bats packages/anfs/tests/src-ref.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

bats_require_minimum_version 1.5.0

load not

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
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" ANFS_SOURCES_HOME="$SOURCES"
  export WSM_CONFIG_HOME="$XDG_CONFIG_HOME/wsm" WSM_DATA_HOME="$XDG_DATA_HOME/wsm" WSM_CACHE_HOME="$XDG_CACHE_HOME/wsm"
  export WSM_STATE_HOME="$XDG_STATE_HOME/wsm" WSM_SPACES_HOME="$HOME/spaces" ANFSD_STATE_HOME="$XDG_STATE_HOME/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  USER_YML="$HOME/.config/anfs/sources.yml" SYSTEM_YML="$T/default.yml"
  printf 'sources:\n' > "$USER_YML"
  printf 'sources:\n' > "$SYSTEM_YML"
  export ANFS_SOURCES_DEFAULT="$SYSTEM_YML"
}

# A bare remote <alias> with main at "one" tagged v1 and "two" tagged v2, and a branch release
# at "rel"; listed in [list] (system) as <alias>: {url: ...[, ref: <ref>]}
remote() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare -b main "$bare"
  git init -q -b main "$work"
  mkdir -p "$work/packages/p"
  echo "version: 0.1.0" > "$work/packages/p/package.yml"
  git -C "$work" add -A; git -C "$work" commit -qm one; git -C "$work" tag v1
  git -C "$work" commit -q --allow-empty -m two; git -C "$work" tag v2
  git -C "$work" checkout -q -b release v1
  git -C "$work" commit -q --allow-empty -m rel
  git -C "$work" checkout -q main
  git -C "$work" push -q --tags "$bare" main release
}
list_it() {  # <alias> <list> [ref]
  local f="$SYSTEM_YML"
  [[ "$2" != user ]] || f="$USER_YML"
  printf '  %s: {url: file://%s%s}\n' "$1" "$T/remotes/$1.git" "${3:+, ref: $3}" >> "$f"
}
head_of() { git -C "$SOURCES/$1" log -1 --format=%s; }
branch_of() { git -C "$SOURCES/$1" symbolic-ref -q --short HEAD || echo detached; }
json() { ANFS_TABLE= "$ANFS" "$@" --json; }

@test "update: a tag ref clones and checks out detached at it; list and show say it" {
  remote core; list_it core system v1
  run "$ANFS" src update core </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Cloning: file://$T/remotes/core.git (v1)"* ]]
  [ "$(head_of core)" = one ]
  [ "$(branch_of core)" = detached ]
  run json src list
  [ "$(yq -p json -r '.[0].ref + " " + .[0].branch + " " + .[0].status' <<< "$output")" = "v1 v1 clean" ]
  run "$ANFS" src show core
  [[ "$output" == *"v1"*"a tag: detached at it"* ]]
  run json src show core
  [ "$(yq -p json -r .ref <<< "$output")" = v1 ]
}

@test "update: no ref is today's: the default branch, pulled; ref is null, and show has no Ref line" {
  remote core; list_it core system
  run "$ANFS" src update core </dev/null
  [ "$status" -eq 0 ]
  [ "$(branch_of core)" = main ]
  [ "$(head_of core)" = two ]
  run json src list
  [ "$(yq -p json -r '.[0].ref' <<< "$output")" = null ]
  run "$ANFS" src show core
  not grep -q '^Ref:' <<< "$output"
  run json src show core
  [ "$(yq -p json -r .ref <<< "$output")" = null ]
}

@test "update: a moved ref follows; a tag the remote deleted is pruned; a missing ref fails, said" {
  remote core; list_it core system v1
  "$ANFS" src update core </dev/null >/dev/null
  sed -i.bak 's/ref: v1/ref: v2/' "$SYSTEM_YML"
  run "$ANFS" src update core </dev/null
  [ "$status" -eq 0 ]
  [ "$(head_of core)" = two ]
  git -C "$T/remotes/core.git" tag -d v1 >/dev/null
  run "$ANFS" src update core </dev/null
  not git -C "$SOURCES/core" show-ref -q --verify refs/tags/v1
  sed -i.bak 's/ref: v2/ref: v9/' "$SYSTEM_YML"
  run "$ANFS" src update core </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"Not updating core: origin has no tag or branch 'v9'"* ]]
  [ "$(head_of core)" = two ]
}

@test "update: a branch ref is checked out tracking origin's and pulled" {
  remote core; list_it core system release
  run "$ANFS" src update core </dev/null
  [ "$status" -eq 0 ]
  [ "$(branch_of core)" = release ]
  [ "$(git -C "$SOURCES/core" rev-parse --abbrev-ref '@{upstream}')" = origin/release ]
  git -C "$T/work/core" checkout -q release
  git -C "$T/work/core" commit -q --allow-empty -m rel2
  git -C "$T/work/core" push -q "$T/remotes/core.git" release
  run "$ANFS" src update core </dev/null
  [ "$status" -eq 0 ]
  [ "$(head_of core)" = rel2 ]
}

@test "update: a ref taken off puts a detached source back on its default branch" {
  remote core; list_it core system v1
  "$ANFS" src update core </dev/null >/dev/null
  sed -i.bak 's/, ref: v1//' "$SYSTEM_YML"
  run "$ANFS" src update core </dev/null
  [ "$status" -eq 0 ]
  [ "$(branch_of core)" = main ]
  [ "$(head_of core)" = two ]
}

@test "update: a detached HEAD with commits no branch has is not moved, the commits named" {
  remote core; list_it core system v1
  "$ANFS" src update core </dev/null >/dev/null
  git -C "$SOURCES/core" commit -q --allow-empty -m "mine at v1"
  sed -i.bak 's/ref: v1/ref: v2/' "$SYSTEM_YML"
  run "$ANFS" src update core </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"Not moving core: its detached HEAD has commits no branch or tag has:"*"mine at v1"* ]]
  [ "$(head_of core)" = "mine at v1" ]
}

@test "set-ref: a source only the tool's own list lists gets a ref-only entry in yours, in its place; --unset takes it off" {
  remote stack; remote core
  list_it stack system; list_it core system
  local before
  before=$(cat "$SYSTEM_YML")
  run "$ANFS" src set-ref core v1
  [ "$status" -eq 0 ]
  [[ "$output" == *"Source core: ref none -> v1"* ]]
  [ "$(cat "$SYSTEM_YML")" = "$before" ]
  [ "$(yq -r '.sources.core | to_entries | map(.key + "=" + .value) | join(",")' "$USER_YML")" = "ref=v1" ]
  run json src list
  # the order is the tool's own list's still: stack, then core
  [ "$(yq -p json -r 'map(.source + ":" + (.ref // "-")) | join(" ")' <<< "$output")" = "stack:- core:v1" ]
  "$ANFS" src update </dev/null >/dev/null
  [ "$(head_of core)" = one ]
  [ "$(head_of stack)" = two ]
  run "$ANFS" src set-ref core v2
  [ "$(yq -r .sources.core.ref "$USER_YML")" = v2 ]
  run "$ANFS" src set-ref --unset core
  [ "$status" -eq 0 ]
  [ "$(yq -r '.sources | has("core")' "$USER_YML")" = false ]
  "$ANFS" src update core </dev/null >/dev/null
  [ "$(branch_of core)" = main ]
}

@test "set-ref on your own source: only its line changes, ref: added, changed, taken off" {
  remote mine
  printf '# my list\nsources:\n  mine: {url: file://%s}  # mine\n  other: {url: https://example.com/o}\n' "$T/remotes/mine.git" > "$USER_YML"
  local before
  before=$(cat "$USER_YML")
  run "$ANFS" src set-ref mine v1
  [ "$status" -eq 0 ]
  [ "$(sed -n 3p "$USER_YML")" = "  mine: {url: file://$T/remotes/mine.git, ref: v1}  # mine" ]
  run "$ANFS" src set-ref mine release
  [ "$(sed -n 3p "$USER_YML")" = "  mine: {url: file://$T/remotes/mine.git, ref: release}  # mine" ]
  run "$ANFS" src set-ref mine release
  [[ "$output" == *"follows release already"* ]]
  run "$ANFS" src set-ref --unset mine
  [ "$(cat "$USER_YML")" = "$before" ]
  run "$ANFS" src set-ref nosuch v1
  [ "$status" -ne 0 ]
  run "$ANFS" src set-ref mine "bad..ref"
  [ "$status" -eq 64 ]
}

@test "add --ref: the entry has ref:, and the next update checks it out" {
  remote extra
  run "$ANFS" src add --ref v1 "file://$T/remotes/extra.git" extra
  [ "$status" -eq 0 ]
  [[ "$output" == *"Added source: file://$T/remotes/extra.git (extra, ref: v1)"* ]]
  [ "$(tail -n1 "$USER_YML")" = "  extra: {url: file://$T/remotes/extra.git, ref: v1}" ]
  "$ANFS" src update extra </dev/null >/dev/null
  [ "$(head_of extra)" = one ]
}

@test "a ref in your list wins over the tool's own list's for the same alias" {
  remote core; list_it core system v2
  printf '  core: {ref: v1}\n' >> "$USER_YML"
  "$ANFS" src update core </dev/null >/dev/null
  [ "$(head_of core)" = one ]
}
