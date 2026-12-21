#!/usr/bin/env bats
# packages/anfs/tests/affected, tests/all --changed's map: each rule on a fake repo (a temp git
# repo: a copy of affected and bash.sh, stub libraries, tools and suites), with a branch off main
# and a change on it, committed, staged or untracked; the slow tests a change touches (slow-when).
# A temp HOME; nothing runs a suite.
# Run: bats packages/anfs/tests/affected.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

SMOKE="packages/anfs/tests/cd.bats
packages/anfs/tests/isolation.bats
packages/anfs/tests/registry.bats
packages/anfs/tests/rpc.bats
packages/anfs/tests/settings.bats
packages/anfs/tests/stacks.bats
packages/anfs/tests/system.bats
packages/anfs/tests/work.bats"

setup() {
  SRC="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
  R="$T/repo"
  local lib="$R/packages/anfs/home/.local/lib/anfs"
  mkdir -p "$HOME" "$lib" "$R/packages/anfs/home/.local/bin" "$R/packages/tool/home/.local/bin" \
    "$R/packages/tool/home/.local/lib/tool" "$R/packages/tool/tests/fixtures" "$R/packages/svc/home/.local/bin" \
    "$R/packages/svc/tests" "$R/packages/other/tests" "$R/packages/bare/tests" "$R/packages/anfs/tests"
  cp "$SRC/packages/anfs/tests/affected" "$SRC/packages/anfs/tests/all" "$R/packages/anfs/tests/"
  cp "$SRC/packages/anfs/home/.local/lib/anfs/bash.sh" "$lib/bash.sh"
  # libraries: log (one every tool loads), nar (narrow), sub (loaded by nar only), uni (loaded by log)
  printf '%s\n' '# log' 'source "$ANFS_LIB_DIR/uni.sh"' > "$lib/log.sh"
  printf '%s\n' '# uni' > "$lib/uni.sh"
  printf '%s\n' '# nar: needs sub.sh' 'source "$ANFS_LIB_DIR/sub.sh"' > "$lib/nar.sh"
  printf '%s\n' '# sub' > "$lib/sub.sh"
  printf '%s\n' '# lone: nothing loads it (the comment names nar.sh, which does not count)' > "$lib/lone.sh"
  printf '%s\n' '#!/bin/sh' 'source "$ANFS_LIB_DIR/log.sh"' > "$R/packages/anfs/home/.local/bin/anfs"
  # tool loads nar through a list; svc's anfs-svc is run as anfs svc
  printf '%s\n' '#!/bin/sh' 'for _l in log nar; do' '  source "$ANFS_LIB_DIR/$_l.sh"' 'done' > "$R/packages/tool/home/.local/bin/tool"
  printf '%s\n' '# part of tool' > "$R/packages/tool/home/.local/lib/tool/part.sh"
  printf '%s\n' '#!/bin/sh' 'source "$ANFS_LIB_DIR/log.sh"' > "$R/packages/svc/home/.local/bin/anfs-svc"
  printf '%s\n' 'version: 0.1.0' 'depends: []' > "$R/packages/tool/package.yml"
  printf '%s\n' 'version: 0.1.0' > "$R/packages/bare/package.yml"
  local f
  for f in system cd stacks settings rpc work isolation registry; do
    printf '%s\n' '@test "s" { true; }' > "$R/packages/anfs/tests/$f.bats"
  done
  printf '%s\n' '@test "u" { source "$LIB/nar.sh"; }' > "$R/packages/anfs/tests/nar-unit.bats"
  printf '%s\n' '@test "a" { run anfs ls; }' > "$R/packages/anfs/tests/runs-anfs.bats"
  printf '%s\n' '@test "l" { source "$LIB/log.sh"; }' > "$R/packages/anfs/tests/lib-only.bats"
  printf '%s\n' '@test "t" { true; }' > "$R/packages/tool/tests/t1.bats"
  printf '%s\n' 'load helper' '@test "t" { h; }' > "$R/packages/tool/tests/t2.bats"
  printf '%s\n' 'h() { true; }' > "$R/packages/tool/tests/helper.bash"
  printf '%s\n' 'data' > "$R/packages/tool/tests/fixtures/x"
  printf '%s\n' 'load ../../tool/tests/helper' '@test "o" { run tool x; }' > "$R/packages/other/tests/calls.bats"
  printf '%s\n' '@test "o" { echo "no tool here"; }' > "$R/packages/other/tests/names.bats"
  printf '%s\n' '@test "o" { HOME=x "$HOME/.local/bin/tool" y; }' > "$R/packages/other/tests/path.bats"
  printf '%s\n' '@test "o" { cat "$REPO/packages/tool/tests/fixtures/x"; }' > "$R/packages/other/tests/fixture.bats"
  printf '%s\n' '@test "o" { run anfs svc ls; }' > "$R/packages/other/tests/svc.bats"
  printf '%s\n' '@test "v" { true; }' > "$R/packages/svc/tests/v.bats"
  git -C "$R" init -q -b main
  git -C "$R" add -A
  git -C "$R" commit -qm base
  git -C "$R" checkout -q -b work
}

# a line added to each file, committed on the branch
change() {
  local f
  for f in "$@"; do mkdir -p "$(dirname "$R/$f")"; echo "# changed" >> "$R/$f"; done
  git -C "$R" add -A
  git -C "$R" commit -qm change
}

aff() { run --separate-stderr "$R/packages/anfs/tests/affected" "$@" </dev/null; }

# the map's files, less the smoke set
picked() { comm -23 <(printf '%s\n' "${lines[@]}") <(printf '%s\n' "$SMOKE"); }

everything() { [ "$output" = "$(git -C "$R" ls-files 'packages/*/tests/*.bats' | LC_ALL=C sort)" ]; }

@test "docs: the smoke set" {
  change README.md packages/tool/README.md
  aff
  [ "$status" -eq 0 ]
  [ "$output" = "$SMOKE" ]
}

@test "nothing changed: the smoke set" {
  aff
  [ "$output" = "$SMOKE" ]
}

@test "a test file: itself and the smoke set" {
  change packages/tool/tests/t1.bats
  aff
  [ "$(picked)" = packages/tool/tests/t1.bats ]
}

@test "a helper: the files that load it, from any package" {
  change packages/tool/tests/helper.bash
  aff
  [ "$(picked)" = "packages/other/tests/calls.bats
packages/tool/tests/t2.bats" ]
}

@test "a fixture: the package's test files and those that name its tests directory (a load of its helper too)" {
  change packages/tool/tests/fixtures/x
  aff
  [ "$(picked)" = "packages/other/tests/calls.bats
packages/other/tests/fixture.bats
packages/tool/tests/t1.bats
packages/tool/tests/t2.bats" ]
}

@test "a library every tool loads, or one it loads: everything" {
  change packages/anfs/home/.local/lib/anfs/log.sh
  aff
  everything
  git -C "$R" reset -q --hard main
  change packages/anfs/home/.local/lib/anfs/uni.sh
  aff
  everything
  aff --explain
  [[ "$output" == *"uni.sh: everything (loaded by log.sh, which every tool loads)"* ]]
}

@test "a narrow library: the tests of the tools that load it, its unit suite, the smoke set; followed through a library that loads it" {
  local want="packages/anfs/tests/nar-unit.bats
packages/tool/tests/t1.bats
packages/tool/tests/t2.bats
packages/other/tests/calls.bats
packages/other/tests/path.bats"
  want=$(LC_ALL=C sort <<< "$want")
  change packages/anfs/home/.local/lib/anfs/nar.sh
  aff
  [ "$(picked)" = "$want" ]
  git -C "$R" reset -q --hard main
  change packages/anfs/home/.local/lib/anfs/sub.sh
  aff
  [ "$(picked)" = "$want" ]
}

@test "a library nothing loads (a comment does not count): the smoke set" {
  change packages/anfs/home/.local/lib/anfs/lone.sh
  aff
  [ "$output" = "$SMOKE" ]
}

@test "a tool: its own tests and the files that run it (bare or by path), not those that only name it" {
  change packages/tool/home/.local/lib/tool/part.sh
  aff
  [ "$(picked)" = "packages/other/tests/calls.bats
packages/other/tests/path.bats
packages/tool/tests/t1.bats
packages/tool/tests/t2.bats" ]
}

@test "anfs: of its own directory, only the files that run anfs; and the others that do" {
  change packages/anfs/home/.local/bin/anfs
  aff
  [ "$(picked)" = "packages/anfs/tests/runs-anfs.bats
packages/other/tests/svc.bats" ]
}

@test "anfs-<x> is also run as anfs <x>" {
  change packages/svc/home/.local/bin/anfs-svc
  aff
  [ "$(picked)" = "packages/other/tests/svc.bats
packages/svc/tests/v.bats" ]
}

@test "package.yml: the version only is nothing; any other line is the tool" {
  sed -i.bak 's/^version: .*/version: 0.1.1/' "$R/packages/tool/package.yml"; rm "$R/packages/tool/package.yml.bak"
  git -C "$R" commit -qam bump
  aff
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$R/packages/anfs/tests/all" --changed </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "all: nothing to run for the change since main" ]
  change packages/tool/package.yml
  aff
  [[ "$(picked)" == *packages/tool/tests/t1.bats* ]]
}

@test "everything: an unmapped path, a package with no test file, the runner, no merge base" {
  change Makefile
  aff
  everything
  git -C "$R" reset -q --hard main
  change packages/bare/install.sh
  aff
  everything
  git -C "$R" reset -q --hard main
  change packages/anfs/tests/all
  aff
  everything
  aff nosuch
  everything
  aff --explain nosuch
  [[ "$output" == "no merge base with nosuch"* ]]
}

@test "what is uncommitted counts: staged, unstaged and untracked" {
  echo x >> "$R/packages/tool/tests/t1.bats"
  printf '%s\n' '@test "n" { true; }' > "$R/packages/svc/tests/new.bats"
  git -C "$R" add packages/svc/tests/new.bats
  printf '%s\n' '@test "n" { true; }' > "$R/packages/other/tests/untracked.bats"
  aff
  [ "$(picked)" = "packages/other/tests/untracked.bats
packages/svc/tests/new.bats
packages/tool/tests/t1.bats" ]
}

@test "--explain: each changed path, its rule and its files, then the set" {
  change packages/tool/tests/t1.bats README.md
  aff --explain
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^changed\ against\ main\ \([0-9a-f]{7}\):\ 2\ paths$ ]]
  [[ "$output" == *"  README.md: docs: the smoke set"* ]]
  [[ "$output" == *"  packages/tool/tests/t1.bats: a test file: 1 file, and the smoke set"$'\n'"      packages/tool/tests/t1.bats"* ]]
  [[ "$output" == *"files: 9"* ]]
  run "$R/packages/anfs/tests/all" --changed main --explain </dev/null
  [[ "$output" == *"files: 9"* ]]
}

@test "slow tests: in when the change touches the file or matches its slow-when line (a glob); --slow marks them" {
  git -C "$R" checkout -q main
  printf '%s\n' '# slow-when: packages/tool/home/.local/lib/tool/*.sh packages/nosuch' '# bats test_tags=other,slow' \
    '@test "s" { true; }' > "$R/packages/svc/tests/slow.bats"
  git -C "$R" add -A
  git -C "$R" commit -qm slow
  git -C "$R" checkout -q -B work
  # the slow-when glob: picked, and marked
  change packages/tool/home/.local/lib/tool/part.sh
  aff --slow
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\n'"packages/svc/tests/slow.bats slow"$'\n'* ]]
  [[ "$output" == *$'\n'"packages/tool/tests/t1.bats"$'\n'* ]]
  aff
  [[ "$output" == *$'\n'"packages/svc/tests/slow.bats"$'\n'* ]]
  [[ "$output" != *" slow"* ]]
  aff --explain
  [[ "$output" == *"  slow tests in packages/svc/tests/slow.bats (packages/tool/home/.local/lib/tool/part.sh)"* ]]
  # picked by its tool's rule, but not what it is slow about: not marked
  git -C "$R" reset -q --hard main
  change packages/svc/home/.local/bin/anfs-svc
  aff --slow
  [[ "$output" == *$'\n'"packages/svc/tests/slow.bats"$'\n'* ]]
  [[ "$output" != *" slow"* ]]
  # the file itself
  git -C "$R" reset -q --hard main
  change packages/svc/tests/slow.bats
  aff --slow
  [ "$(picked)" = "packages/svc/tests/slow.bats slow" ]
  # everything: marked only where the change touches it
  git -C "$R" reset -q --hard main
  change Makefile
  aff --slow
  everything
  change packages/tool/home/.local/lib/tool/part.sh
  aff --slow
  [ "$output" = "$(git -C "$R" ls-files 'packages/*/tests/*.bats' | LC_ALL=C sort | sed 's|^packages/svc/tests/slow.bats$|& slow|')" ]
  aff --bogus
  [ "$status" -eq 64 ]
}
