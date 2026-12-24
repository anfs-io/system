#!/usr/bin/env bats
# ppm's part of the git group (lib/ppm/git.sh on lib/anfs/git.sh, anfs-0iq1y):
#   git diff [--repo <repo>] <base>..<head>: the installed packages a source's commit range touches
#   (anfs-cmkek, once ppm changed): install, by hand (meta.install.by_hand), gone; only installed
#   ones (a seed is not); the source by its name, its organisation or a directory in a worktree
#   of its clone; the merge-base diff (a change taken back is none); the range's and the repo's
#   errors
#   git history list: VERSION, each package's version at the commit, and was, its parent's
#   git history show: a package's version change as its summary
#   git check pre-commit: core's, ppm validate package --staged (lib/ppm/validate.sh) in the validate
#   group's rows: a staged package.yml that is no manifest ppm reads is refused, one deleted alone too
# ppm's libs and anfs's are sourced from this clone; HOME, the sources and the trackers are the
# test's. Run: bats packages/ppm/tests/git.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  T="$BATS_TEST_TMPDIR"
  ANFS_SOURCES_HOME="$HOME/.local/share/anfs/sources"
  mkdir -p "$ANFS_SOURCES_HOME"
  GITSRC_LIST="$T/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  # anfs: its default source and kernel; user: its default source
  printf 'organizations:\n  anfs: {resolve: auto, sources: {anfs: {origin: "file:///x/a.git"}, kernel: {origin: "file:///x/k.git"}}}\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/u.git"}}}\n' > "$GITSRC_LIST"

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/paths.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  export ANFS_LOG=off
  CLI_TOOL=ppm
  source "$lib/sources.sh"
  source "$lib/git.sh"
  # validate package's rules (the pre-commit check's)
  source "$anfs/version.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/validate.sh"
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  PPM_INSTALLED_DIR="$HOME/.local/state/ppm/installed"
  mkdir -p "$PPM_INSTALLED_DIR"
  # the register (core's kinds: packages is ppm's), loaded before any tracker is there
  anfs_kinds_load
  cli_standard

  K="$ANFS_SOURCES_HOME/anfs/kernel"
  mkdir -p "$K/packages" "$ANFS_SOURCES_HOME/anfs/anfs/packages" "$ANFS_SOURCES_HOME/user/anfs/packages"
  git -C "$K" init -q -b main
  for p in pcm anfsd tsm gone; do
    mkdir -p "$K/packages/$p/home"
    echo "version: 1.0.0" > "$K/packages/$p/package.yml"
    echo 1 > "$K/packages/$p/home/f"
  done
  printf 'version: 1.0.0\nmeta:\n  install:\n    by_hand: "it restarts the bus"\n' > "$K/packages/anfsd/package.yml"
  echo x > "$K/README.md"
  git -C "$K" add -A && git -C "$K" commit -qm base
  git -C "$K" tag base
  installed anfs pcm
  installed anfs anfsd
  installed anfs gone
  installed user pcm
  # tsm: a seed (no version), no install
  mkdir -p "$PPM_INSTALLED_DIR/anfs" && echo "by: [manual]" > "$PPM_INSTALLED_DIR/anfs/tsm.yml"
}

installed() {
  mkdir -p "$PPM_INSTALLED_DIR/$1"
  echo 'version: "1.0.0"' > "$PPM_INSTALLED_DIR/$1/$2.yml"
}

changed() { local repo="$1"; shift; cli_run "git diff" --repo "$repo" "$@"; }
history() { cli_run "git history list" "$@"; }

# commit <message>: what the working tree holds, on the branch checked out
commit() { git -C "$K" add -A && git -C "$K" commit -qm "$1"; }

@test "diff: each installed package the range touches; install, by hand, gone; a seed and the rest left out" {
  echo 2 > "$K/packages/pcm/home/f"
  echo 2 > "$K/packages/pcm/home/g"
  echo 2 > "$K/packages/anfsd/home/f"
  echo 2 > "$K/packages/tsm/home/f"
  git -C "$K" rm -rq packages/gone
  echo y > "$K/README.md"
  commit change
  ANFS_TABLE=tsv run changed anfs/kernel base..main
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'anfs/anfsd\tby hand\tit restarts the bus' ]
  [ "${lines[1]}" = $'anfs/gone\tgone\tmain has no packages/gone/package.yml' ]
  [ "${lines[2]}" = $'anfs/pcm\tinstall\t-' ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "diff: --json has the source and the number of paths changed" {
  echo 2 > "$K/packages/pcm/home/f"
  echo 2 > "$K/packages/pcm/home/g"
  commit change
  ANFS_JSON=1 run changed anfs/kernel base..main
  [ "$status" -eq 0 ]
  [ "$(jq -c . <<< "$output")" = '[{"package":"anfs/pcm","status":"install","note":null,"source":"anfs/kernel","files":2}]' ]
}

@test "diff: a directory in a worktree of the clone is its source; its branch's range" {
  git -C "$K" worktree add -q -b job "$T/wt" main
  echo 2 > "$T/wt/packages/pcm/home/f"
  git -C "$T/wt" commit -qam job
  mkdir -p "$T/wt/packages/pcm/sub"
  ANFS_TABLE=tsv run changed "$T/wt/packages/pcm/sub" main..HEAD
  [ "$status" -eq 0 ]
  [ "$output" = $'anfs/pcm\tinstall\t-' ]
  ANFS_TABLE=tsv run changed "$T/wt" main...job
  [ "$output" = $'anfs/pcm\tinstall\t-' ]
}

@test "diff: what head changes since the merge base: a change taken back, or main's own, is none" {
  git -C "$K" checkout -q -b job
  echo 2 > "$K/packages/pcm/home/f"
  commit there
  echo 1 > "$K/packages/pcm/home/f"
  commit back
  git -C "$K" checkout -q main
  echo 2 > "$K/packages/anfsd/home/f"
  commit main
  ANFS_TABLE=aligned run changed anfs/kernel main..job
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs/kernel main..job changes no installed package"* ]]
}

@test "diff: an organisation alone is its default source" {
  git -C "$ANFS_SOURCES_HOME/user/anfs" init -q -b main
  mkdir -p "$ANFS_SOURCES_HOME/user/anfs/packages/pcm"
  echo "version: 1.0.0" > "$ANFS_SOURCES_HOME/user/anfs/packages/pcm/package.yml"
  git -C "$ANFS_SOURCES_HOME/user/anfs" add -A
  git -C "$ANFS_SOURCES_HOME/user/anfs" commit -qm one
  git -C "$ANFS_SOURCES_HOME/user/anfs" commit -q --allow-empty -m two
  echo 2 >> "$ANFS_SOURCES_HOME/user/anfs/packages/pcm/package.yml"
  git -C "$ANFS_SOURCES_HOME/user/anfs" commit -qam three
  ANFS_TABLE=tsv run changed user HEAD~2..HEAD
  [ "$status" -eq 0 ]
  [ "$output" = $'user/pcm\tinstall\t-' ]
}

@test "diff: a range that is not <base>..<head> is a usage error" {
  run changed anfs/kernel main
  [ "$status" -eq 64 ]
  [[ "$output" == *"the range is <base>..<head>"* ]]
  run changed anfs/kernel ..main
  [ "$status" -eq 64 ]
}

@test "diff: a commit the source has not, a directory in no source's clone, a name no source has" {
  run changed anfs/kernel nope..main
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs/kernel has no commit 'nope'"* ]]
  mkdir -p "$T/other"
  git -C "$T/other" init -q
  run changed "$T/other" a..b
  [ "$status" -eq 1 ]
  [[ "$output" == *"is no clone of a source that holds packages"* ]]
  run changed nobody/here a..b
  [ "$status" -eq 1 ]
  [[ "$output" == *"'nobody/here' is no source that holds packages"* ]]
}

@test "history: VERSION, each package's version at the commit; was, its parent's; - for none" {
  echo "version: 1.1.0" > "$K/packages/pcm/package.yml"
  echo 2 > "$K/packages/tsm/home/f"
  commit "pcm 1.1.0"
  mkdir -p "$K/packages/new"
  echo "version: 0.1.0" > "$K/packages/new/package.yml"
  echo y > "$K/README.md"
  commit "new"
  cd "$K"
  ANFS_JSON=1 run history
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.[] | [.subject, .records, .versions, .was]]' <<< "$output")" = \
    '[["new",["new"],["0.1.0"],["-"]],["pcm 1.1.0",["pcm","tsm"],["1.1.0","1.0.0"],["1.0.0","1.0.0"]],["base",["anfsd","gone","pcm","tsm"],["1.0.0","1.0.0","1.0.0","1.0.0"],["-","-","-","-"]]]' ]
  # a package's own history; the README is no package's
  ANFS_TABLE=tsv run history pcm
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *$'\tpcm 1.1.0\tpcm\t1.1.0' ]]
}

@test "history: one git log for the list, one cat-file pair for the versions, not one a commit" {
  local i
  for i in 1 2 3 4 5; do echo "version: 1.0.$i" > "$K/packages/pcm/package.yml"; commit "pcm $i"; done
  mkdir -p "$T/bin"
  printf '#!/usr/bin/env bash\necho "$*" >> %q\nexec %q "$@"\n' "$T/git.log" "$(command -v git)" > "$T/bin/git"
  chmod +x "$T/bin/git"
  cd "$K"
  PATH="$T/bin:$PATH" ANFS_JSON=1 run history
  [ "$status" -eq 0 ]
  [ "$(jq length <<< "$output")" -eq 6 ]
  [ "$(grep -c ' log ' "$T/git.log")" -eq 1 ]
  [ "$(grep -c 'cat-file' "$T/git.log")" -eq 2 ]
}

@test "history show: a package's summary is its version's change, else how many files" {
  echo "version: 1.1.0" > "$K/packages/pcm/package.yml"
  echo 2 > "$K/packages/tsm/home/f"
  commit "pcm 1.1.0"
  cd "$K"
  ANFS_JSON=1 run cli_run "git history show" HEAD
  [ "$status" -eq 0 ]
  [ "$(jq -c '.records' <<< "$output")" = \
    '[{"record":"pcm","status":"changed","summary":"version 1.0.0 → 1.1.0"},{"record":"tsm","status":"changed","summary":"1 file"}]' ]
}

@test "check pre-commit: ppm validate package --staged, its rows not ok on stderr; a manifest ppm cannot read, or one deleted alone, refused" {
  cd "$K"
  run cli_run "git check" pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  printf 'version: 1.0.0\ndescription: "two\\nlines"\n' > packages/pcm/package.yml
  git add packages/pcm/package.yml
  run cli_run "git check" pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"THING"*"RULE"*"STATUS"* ]] || { echo "$output"; false; }
  [[ "$output" == *"/kernel/packages/pcm"*"description"*"fail"*"not one line"* ]] || { echo "$output"; false; }
  [[ "$output" == *"ppm git check pre-commit:"*"1 fail"* ]] || { echo "$output"; false; }
  # categories not a list
  printf 'version: 1.0.0\ncategories: a\n' > packages/pcm/package.yml
  git add packages/pcm/package.yml
  run cli_run "git check" pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"categories"*"fail"*"not a list"* ]] || { echo "$output"; false; }
  # good: nothing said
  printf 'version: 1.0.0\ndescription: "pcm"\ncategories: [a]\n' > packages/pcm/package.yml
  git add packages/pcm/package.yml
  run cli_run "git check" pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # a package.yml deleted on its own is refused; a package deleted whole is not
  git rm -qf packages/pcm/package.yml
  run cli_run "git check" pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"package.yml"*"fail"*"no package.yml"* ]] || { echo "$output"; false; }
  git rm -rqf packages/pcm
  run cli_run "git check" pre-commit
  [ "$status" -eq 0 ]
  # no check of its at another hook
  run cli_run "git check" commit-msg x
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
