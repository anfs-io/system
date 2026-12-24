#!/usr/bin/env bats
# core's git hook runner (lib/anfs/git-hooks/run) and anfs/core's pre-commit piece
# (lib/anfs.d/anfs/hooks/pre-commit: the bands, layering, ownership and calls), in a repo whose
# core.hooksPath is the runner. Local repos in a temp HOME with the XDG variables inside it; no
# network. A source is wired by anfs source update (source-update.bats); the tools' checks
# (<tool> git check <hook>) are dsm's hooks.bats and ppm's git.bats. Was anfs/dev's (anfs-fzo46).
# Run: timeout 300 bats packages/core/tests/hooks.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
# nor a run's (anfsd), nor an agent harness's: AI_AGENT, and every variable under the prefixes
# ANFS_TEST_UNSET names (space-separated: configuration, which the harness's package exports)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  CORE=$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON ANFS_HOOKS_PIECES
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@t
  # no tool checks any hook here (lib/anfs/git.sh's anfs_git_checkers): the pieces alone
  export ANFS_GIT_CHECKERS=
  [[ "$HOME" == "$T"/* ]] || return 1
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib/anfs.d" "$HOME/.local/bin" "$HOME/.config/anfs" "$SOURCES"
  export ANFS_LIB="$CORE/distro/lib/anfs"
  ln -s "$CORE/packages/core/home/.local/lib/anfs.d/anfs" "$HOME/.local/lib/anfs.d/anfs"
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  RUNNER="$ANFS_LIB/git-hooks"
  git init -q -b main "$T/r"
  cd "$T/r"
}

commit() {
  local msg="$1"
  shift
  while [[ $# -ge 2 ]]; do mkdir -p "$(dirname "$1")"; printf '%b' "$2" > "$1"; git add -- "$1"; shift 2; done
  git commit -q -m "$msg"
}

@test "the runner: the repo's own hook first, then every package's piece; one turned off; the first failure is git's" {
  git config core.hooksPath "$RUNNER"
  mkdir -p "$HOME/.local/lib/anfs.d/zz/hooks" .git/hooks
  printf '#!/bin/sh\necho own >> "%s/ran"\n' "$T" > .git/hooks/pre-commit
  printf '#!/bin/sh\necho zz >> "%s/ran"\n[ ! -e "%s/fail" ]\n' "$T" "$T" > "$HOME/.local/lib/anfs.d/zz/hooks/pre-commit"
  chmod +x .git/hooks/pre-commit "$HOME/.local/lib/anfs.d/zz/hooks/pre-commit"
  commit a a.txt 'a\n'
  [ "$(tr '\n' ' ' < "$T/ran")" = "own zz " ]
  touch "$T/fail"
  echo b > b.txt; git add b.txt
  run git commit -q -m b
  [ "$status" -ne 0 ]
  git -c anfs.hook.zz=off commit -q -m b
}

@test "pre-commit: a shell snippet outside a band is refused" {
  git config core.hooksPath "$RUNNER"
  commit p packages/p/package.yml 'version: 0.1.0\n'
  mkdir -p packages/p/home/.config/sh
  echo x > packages/p/home/.config/sh/p.sh; git add packages/p/home/.config/sh/p.sh
  run git commit -q -m p
  [ "$status" -ne 0 ]
  [[ "$output" == *"a snippet goes in a band"* ]]
}

@test "pre-commit: the layering check where the repo declares it, refuse or warn" {
  git config core.hooksPath "$RUNNER"
  printf '#!/usr/bin/env bash\necho "layering: names a thing it must not" >&2\nexit 1\n' > "$T/check"
  git config anfs.layeringCheck "$T/check"
  commit a a.txt 'a\n'           # no .layering-allow: not checked
  : > .layering-allow
  echo b > b.txt
  git add .layering-allow b.txt
  run git commit -q -m b
  [ "$status" -ne 0 ]
  [[ "$output" == *"names a thing"*"commit refused"* ]]
  git -c anfs.layering=warn commit -q -m b
}

@test "pre-commit: the ownership check where the repo declares it, on the staged files; refuse or warn" {
  git config core.hooksPath "$RUNNER"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s/args"\necho "ownership: reads what zz keeps" >&2\nexit 1\n' "$T" > "$T/check"
  git config anfs.ownershipCheck "$T/check"
  commit a a.txt 'a\n'           # no .ownership-allow: not checked
  [ ! -e "$T/args" ]
  # the allowlist staged: the whole index is checked (no paths)
  : > .ownership-allow; echo a2 > a.txt; git add .ownership-allow a.txt
  run git commit -q -m allow
  [ "$status" -ne 0 ]
  [ "$(cat "$T/args")" = "--cached $T/r" ]
  git -c anfs.ownership=warn commit -q -m allow
  : > "$T/args"
  echo b > b.txt; git add b.txt
  run git commit -q -m b
  [ "$status" -ne 0 ]
  [[ "$output" == *"reads what zz keeps"*"ownership: commit refused"* ]]
  [ "$(cat "$T/args")" = "--cached $T/r -- :(literal)b.txt" ]
  git -c anfs.ownership=off commit -q -m b
}

@test "pre-commit: the calls check where the repo declares it (.calls-allow), on the staged files; refuse or warn" {
  git config core.hooksPath "$RUNNER"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s/args"\necho "calls: calls what it does not declare" >&2\nexit 1\n' "$T" > "$T/check"
  git config anfs.callsCheck "$T/check"
  commit a a.txt 'a\n'           # no .calls-allow: not checked
  [ ! -e "$T/args" ]
  : > .calls-allow; echo b > b.txt; git add .calls-allow b.txt
  run git commit -q -m b
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not declare"*"calls: commit refused"* ]]
  [ "$(cat "$T/args")" = "--cached $T/r" ]
  git -c anfs.calls=warn commit -q -m b
  : > "$T/args"
  echo c > c.txt; git add c.txt
  run git commit -q -m c
  [ "$status" -ne 0 ]
  [ "$(cat "$T/args")" = "--cached $T/r -- :(literal)c.txt" ]
  git -c anfs.calls=off commit -q -m c
}

@test "pre-commit: core's own checkers, found from the library the hook loaded (no anfs.*Check), pass a clean commit" {
  git config core.hooksPath "$RUNNER"
  # what core's tests/ownership.sh reads: the declarations of this repo and of core only
  export OWNERSHIP_DECLARED="$CORE" CALLS_DECLARED="$CORE"
  : > .ownership-allow; : > .calls-allow; printf '# none\n' > .layering-allow; echo c > c.txt
  git add .ownership-allow .calls-allow .layering-allow c.txt
  run git commit -q -m c
  [ "$status" -eq 0 ]
  [[ "$output" != *"not found"* ]] || { echo "$output"; false; }
  [ "$(git log -1 --format=%s)" = c ]
  # the core checker it ran is the library's checkout's: a broken copy at the old sources/core is never read
  mkdir -p "$SOURCES/core/tests"; printf 'exit 1\n' > "$SOURCES/core/tests/ownership.sh"
  commit d d.txt 'd\n'
  [ "$(git log -1 --format=%s)" = d ]
}

@test "the runner at pre-commit: each tool whose kinds' files the index changes, its git check pre-commit; none for a commit of no kind's" {
  unset ANFS_GIT_CHECKERS
  git config core.hooksPath "$RUNNER"
  # a kind of wtool's (the register: ANFS_KINDS_FILE) and wtool on PATH, saying what it was asked
  printf 'widgets resource widget wtool widget.yml -- Widgets\n' > "$T/kinds"
  export ANFS_KINDS_FILE="$T/kinds"
  printf '#!/bin/sh\necho "$*" >> "%s/asked"\n[ ! -e "%s/fail" ]\n' "$T" "$T" > "$HOME/.local/bin/wtool"
  chmod +x "$HOME/.local/bin/wtool"
  export PATH="$HOME/.local/bin:$PATH"
  commit readme README.md 'r\n'
  [ ! -e "$T/asked" ]
  commit widget widgets/x/widget.yml 'color: green\n'
  [ "$(cat "$T/asked")" = "git check pre-commit" ]
  # its 1 refuses the commit
  touch "$T/fail"
  echo 'color: red' > widgets/x/widget.yml; git add -A
  run git commit -q -m red
  [ "$status" -ne 0 ]
  git -c anfs.hook.wtool=off commit -q -m red
}
