#!/usr/bin/env bats
# A source follows a ref (anfs-lje1i): ref: on a source in the tool's own list or this machine's
# machine.yml, a tag or a branch. `source pull` fetches the tags (pruning the deleted
# ones) and checks a tag out detached at it, a branch tracking origin's; no ref is the default
# branch. `source update <id> ref=<ref>` (an empty value takes it off), and list/show saying it. The
# real anfs in a temp HOME (every XDG directory in it); every source is cloned from a bare repo
# under the test's directory, reached as ANFS_GITHUB=file://<remotes>/<owner>/<repo>.
# Run: bats packages/core/tests/source-ref.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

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
  MINE="$HOME/.config/anfs/machine.yml" SYSTEM_YML="$T/default.yml"
  # the tool's own list, as lib/anfs/machine.yml: anfs (anfs-io), kernel and extensions
  ORGS_LIST="$SYSTEM_YML" org anfs origin=anfs-io resolve=auto
  ORGS_LIST="$SYSTEM_YML" src anfs/kernel origin=system
  ORGS_LIST="$SYSTEM_YML" src anfs/extensions origin=stack
  export _ANFS_MACHINE_DEFAULT="$SYSTEM_YML" ANFS_GITHUB="file://$T/remotes"
  refremote anfs-io .anfs; declares anfs-io anfs
}

# A bare remote <owner>/<repo> with main at "one" tagged v1 and "two" tagged v2, and a branch
# release at "rel"
refremote() {
  local bare="$T/remotes/$1/$2" work="$T/work/$1/$2"
  mkdir -p "$T/remotes/$1"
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
# <owner>/.anfs's organization.yml: name: <name> (the organisation's own name)
declares() {
  local work="$T/work/$1/.anfs"
  printf 'name: %s\n' "$2" > "$work/organization.yml"
  git -C "$work" add -A; git -C "$work" commit -qm declared
  git -C "$work" push -q "$T/remotes/$1/.anfs" main
}
# <ref> on the tool's own list's anfs/kernel (empty: none)
tool_ref() {
  if [[ -n "$1" ]]; then R="$1" yq -i '.organizations.anfs.sources.kernel.ref = strenv(R)' "$SYSTEM_YML"
  else yq -i 'del(.organizations.anfs.sources.kernel.ref)' "$SYSTEM_YML"
  fi
}
head_of() { git -C "$SOURCES/$1" log -1 --format=%s; }
branch_of() { git -C "$SOURCES/$1" symbolic-ref -q --short HEAD || echo detached; }
json() { _ANFS_TABLE= "$ANFS" "$@" --json; }
row() { yq -p json -r ".[] | select(.source == \"$1\") | $2" <<< "$output"; }

@test "update: a tag ref clones and checks out detached at it; list and show say it" {
  refremote anfs-io system; tool_ref v1
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Cloning: file://$T/remotes/anfs-io/system (v1)"* ]]
  [ "$(head_of anfs/kernel)" = one ]
  [ "$(branch_of anfs/kernel)" = detached ]
  run json source list
  [ "$(row anfs/kernel '.ref + " " + .branch + " " + .status')" = "v1 v1 clean" ]
  run "$ANFS" source show anfs/kernel
  [[ "$output" == *"v1"*"a tag: detached at it"* ]]
  run json source show anfs/kernel
  [ "$(yq -p json -r .ref <<< "$output")" = v1 ]
}

@test "update: no ref: the default branch, pulled; ref is null, and show has no Ref line" {
  refremote anfs-io system
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [ "$(branch_of anfs/kernel)" = main ]
  [ "$(head_of anfs/kernel)" = two ]
  run json source list
  [ "$(row anfs/kernel .ref)" = null ]
  run "$ANFS" source show anfs/kernel
  not grep -q '^Ref:' <<< "$output"
  run json source show anfs/kernel
  [ "$(yq -p json -r .ref <<< "$output")" = null ]
}

@test "update: a moved ref follows; a tag the remote deleted is pruned; a missing ref fails, said" {
  refremote anfs-io system; tool_ref v1
  "$ANFS" source pull anfs/kernel </dev/null >/dev/null
  tool_ref v2
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [ "$(head_of anfs/kernel)" = two ]
  git -C "$T/remotes/anfs-io/system" tag -d v1 >/dev/null
  run "$ANFS" source pull anfs/kernel </dev/null
  not git -C "$SOURCES/anfs/kernel" show-ref -q --verify refs/tags/v1
  tool_ref v9
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"Not updating anfs/kernel: origin has no tag or branch 'v9'"* ]]
  [ "$(head_of anfs/kernel)" = two ]
}

@test "update: a branch ref is checked out tracking origin's and pulled" {
  refremote anfs-io system; tool_ref release
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [ "$(branch_of anfs/kernel)" = release ]
  [ "$(git -C "$SOURCES/anfs/kernel" rev-parse --abbrev-ref '@{upstream}')" = origin/release ]
  git -C "$T/work/anfs-io/system" checkout -q release
  git -C "$T/work/anfs-io/system" commit -q --allow-empty -m rel2
  git -C "$T/work/anfs-io/system" push -q "$T/remotes/anfs-io/system" release
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [ "$(head_of anfs/kernel)" = rel2 ]
}

@test "update: a ref taken off puts a detached source back on its default branch" {
  refremote anfs-io system; tool_ref v1
  "$ANFS" source pull anfs/kernel </dev/null >/dev/null
  tool_ref ""
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -eq 0 ]
  [ "$(branch_of anfs/kernel)" = main ]
  [ "$(head_of anfs/kernel)" = two ]
}

@test "update: a detached HEAD with commits no branch has is not moved, the commits named" {
  refremote anfs-io system; tool_ref v1
  "$ANFS" source pull anfs/kernel </dev/null >/dev/null
  git -C "$SOURCES/anfs/kernel" commit -q --allow-empty -m "mine at v1"
  tool_ref v2
  run "$ANFS" source pull anfs/kernel </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"Not moving anfs/kernel: its detached HEAD has commits no branch or tag has:"*"mine at v1"* ]]
  [ "$(head_of anfs/kernel)" = "mine at v1" ]
}

@test "set ref: a source of the tool's own list gets an override in this machine's list; an empty value takes it off" {
  refremote anfs-io system; refremote anfs-io stack
  local before
  before=$(cat "$SYSTEM_YML")
  run "$ANFS" source update anfs/kernel ref=v1
  [ "$status" -eq 0 ]
  [[ "$output" == *"Source anfs/kernel: ref: v1"* ]]
  [ "$(cat "$SYSTEM_YML")" = "$before" ]
  [ "$(yq -o json -I0 '.organizations' "$MINE")" = '{"anfs":{"sources":{"kernel":{"ref":"v1"}}}}' ]
  run json source list
  # the order is the tool's own list's still: the default source, kernel, extensions
  [ "$(yq -p json -r 'map(.source + ":" + (.ref // "-")) | join(" ")' <<< "$output")" = "anfs/anfs:- anfs/kernel:v1 anfs/extensions:-" ]
  "$ANFS" source pull </dev/null >/dev/null
  [ "$(head_of anfs/kernel)" = one ]
  [ "$(head_of anfs/extensions)" = two ]
  run "$ANFS" source update anfs/kernel ref=v2
  [ "$(yq -r '.organizations.anfs.sources.kernel.ref' "$MINE")" = v2 ]
  run "$ANFS" source update anfs/kernel ref=
  [ "$status" -eq 0 ]
  [ "$(yq -r '.organizations | has("anfs")' "$MINE")" = false ]
  "$ANFS" source pull anfs/kernel </dev/null >/dev/null
  [ "$(branch_of anfs/kernel)" = main ]
}

@test "set ref on this machine's own source: only its ref changes, the list's comments kept; refused: bad ref, no such source" {
  refremote mine .anfs; declares mine mine; refremote mine tools
  printf '# my list\norganizations:\n  mine:  # mine\n    sources:\n      tools: {}\n' > "$MINE"
  run "$ANFS" source update mine/tools ref=v1
  [ "$status" -eq 0 ]
  [ "$(yq -r '.organizations.mine.sources.tools.ref' "$MINE")" = v1 ]
  grep -q '^# my list' "$MINE"
  grep -q 'mine:.*# mine' "$MINE"
  run "$ANFS" source update mine/tools ref=release
  [ "$(yq -r '.organizations.mine.sources.tools.ref' "$MINE")" = release ]
  "$ANFS" source pull mine/tools </dev/null >/dev/null
  [ "$(branch_of mine/tools)" = release ]
  run "$ANFS" source update mine/tools ref=
  [ "$(yq -o json -I0 '.organizations.mine.sources.tools' "$MINE")" = '{}' ]
  run "$ANFS" source update mine/nosuch ref=v1
  [ "$status" -eq 69 ]
  run "$ANFS" source update mine/tools "ref=bad..ref"
  [ "$status" -eq 64 ]
}

@test "add, then set ref: the next update checks it out" {
  refremote mine .anfs; declares mine mine; refremote mine extra
  org mine
  run "$ANFS" source create mine/extra
  [ "$status" -eq 0 ]
  run "$ANFS" source update mine/extra ref=v1
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.mine.sources.extra' "$MINE")" = '{"ref":"v1"}' ]
  "$ANFS" source pull mine/extra </dev/null >/dev/null
  [ "$(head_of mine/extra)" = one ]
}

@test "a ref in this machine's list wins over the tool's own list's for the same source" {
  refremote anfs-io system; tool_ref v2
  src anfs/kernel ref=v1
  "$ANFS" source pull anfs/kernel </dev/null >/dev/null
  [ "$(head_of anfs/kernel)" = one ]
}
