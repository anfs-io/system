#!/usr/bin/env bats
# The git group every tool has (lib/anfs/git.sh, declared by cli.sh's cli_standard; anfs-0iq1y):
# git history list, git history show, git diff, git status and git check, scoped to the files
# the tool's kinds declare, through table.sh and detail.sh, and the tool's hooks. The tool is a
# fixture, notes, a package of the test's whose package.yml declares a record kind with files
# (notes/*.md) and a resource kind (boxes/<name>/); its repository is the test's. A tool with no
# kind of its has no scope: nothing, exit 0. Run: bats packages/core/tests/git-api.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

load not

setup() {
  local lib
  lib="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ANFS_LOG=off ANFS_LIB="$lib"
  unset ANFS_JSON _ANFS_TABLE

  # the fixture tool: a package whose executable is its home/.local/bin/notes (the register knows
  # a tool's own kinds from its package.yml: kinds.sh's _anfs_kinds_self)
  P="$T/pkgs/notes"
  mkdir -p "$P/home/.local/bin"
  printf '%s\n' 'version: 0.1.0' 'meta:' '  kinds:' \
    '    - {name: notes, class: record, files: ["notes/*.md", "notes/*.qa.yml"]}' \
    '    - {name: boxes, noun: box}' > "$P/package.yml"
  cat > "$P/home/.local/bin/notes" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$lib/bash.sh"
source "$lib/paths.sh"
source "$lib/cli.sh"
source "$lib/log.sh"
source "$lib/table.sh"
CLI_TOOL=notes
# a test's hooks (cli_git_*), and what they declare
[[ -z "\${NOTES_HOOKS:-}" ]] || source "\$NOTES_HOOKS"
cli_standard
cli_dispatch "\$@"
EOF
  chmod +x "$P/home/.local/bin/notes"
  notes() { "$P/home/.local/bin/notes" "$@"; }

  # the repository: four commits, the last none of its records'
  R="$T/repo"
  git init -q -b main "$R"
  mkdir -p "$R/notes" "$R/boxes/x" "$R/other"
  echo a > "$R/notes/a.md"
  echo b > "$R/notes/b.md"
  echo "version: 1.0.0" > "$R/boxes/x/box.yml"
  echo r > "$R/README.md"
  commit "one" --trailer "Dsm-Item: t-1"
  echo a2 > "$R/notes/a.md"
  echo f > "$R/boxes/x/f"
  echo o > "$R/other/file"
  commit "two" --trailer "Dsm-Item: t-2" --trailer "Co-Authored-By: A Person <a@x>"
  git -C "$R" rm -q notes/b.md
  mkdir -p "$R/boxes/y"
  echo "version: 0.1.0" > "$R/boxes/y/box.yml"
  echo q > "$R/notes/a.qa.yml"
  commit "three"
  echo r2 > "$R/README.md"
  commit "readme only"
  cd "$R"
}

# commit <subject> [git commit args...]: everything in the working tree
commit() { git -C "$R" add -A && git -C "$R" commit -q -m "$1" "${@:2}"; }

@test "history list: the commits that touched its records, newest first, each one's records; none of its others" {
  _ANFS_TABLE=tsv run notes git history list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  # each commit's records in the order git lists its files
  [[ "${lines[0]}" == *$'\tt\tthree\ty a b' ]]
  [[ "${lines[1]}" == *$'\tt\ttwo\tx a' ]]
  [[ "${lines[2]}" == *$'\tt\tone\tx a b' ]]
  # ls, and the group alone with a list flag, are the list
  _ANFS_TABLE=tsv run notes git history ls
  [ "${#lines[@]}" -eq 3 ]
  _ANFS_TABLE=tsv run notes git history --records=y
  [ "${#lines[@]}" -eq 1 ]
}

@test "history list --json: sha, time, the trailers as an object of lists, the files in scope" {
  ANFS_JSON=1 run notes git history list
  [ "$status" -eq 0 ]
  [ "$(jq -c '.[1] | [.subject, .records, .trailers, .files]' <<< "$output")" = \
    '["two",["x","a"],{"Dsm-Item":["t-2"],"Co-Authored-By":["A Person <a@x>"]},["boxes/x/f","notes/a.md"]]' ]
  [ "$(jq -c '.[0].trailers' <<< "$output")" = '{}' ]
  [ "$(jq -r '.[0].sha' <<< "$output")" = "$(git rev-parse HEAD~1)" ]
  [ "$(jq -r '.[0].time | type' <<< "$output")" = number ]
  [ "$(jq -r '.[0].commit' <<< "$output")" = "$(git rev-parse --short HEAD~1)" ]
}

@test "history list NAME, --rev, --trailer KEY[=VALUE], --since: only those commits" {
  ANFS_JSON=1 run notes git history list a
  [ "$(jq -c '[.[] | [.subject, .records]]' <<< "$output")" = '[["three",["a"]],["two",["a"]],["one",["a"]]]' ]
  ANFS_JSON=1 run notes git history list x
  [ "$(jq -c '[.[] | .subject]' <<< "$output")" = '["two","one"]' ]
  ANFS_JSON=1 run notes git history list --rev HEAD~3..HEAD
  [ "$(jq -c '[.[] | .subject]' <<< "$output")" = '["three","two"]' ]
  ANFS_JSON=1 run notes git history list --trailer Dsm-Item
  [ "$(jq -c '[.[] | .subject]' <<< "$output")" = '["two","one"]' ]
  ANFS_JSON=1 run notes git history list --trailer dsm-item=t-1
  [ "$(jq -c '[.[] | .subject]' <<< "$output")" = '["one"]' ]
  ANFS_JSON=1 run notes git history list --trailer Dsm-Item --trailer "Co-Authored-By=A Person <a@x>"
  [ "$(jq -c '[.[] | .subject]' <<< "$output")" = '["two"]' ]
  ANFS_JSON=1 run notes git history list --trailer Dsm-Item=t-9
  [ "$output" = "[]" ]
  ANFS_JSON=1 run notes git history list --since "@$(( $(git log -1 --format=%ct) + 10 ))"
  [ "$output" = "[]" ]
  # a commit it has not
  run notes git history list --rev nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"has no commit 'nope'"* ]]
}

@test "history list: one git log a call, never one a record or a commit" {
  mkdir -p "$T/bin"
  printf '#!/usr/bin/env bash\necho "$*" >> %q\nexec %q "$@"\n' "$T/git.log" "$(command -v git)" > "$T/bin/git"
  chmod +x "$T/bin/git"
  PATH="$T/bin:$PATH" ANFS_JSON=1 run notes git history list
  [ "$status" -eq 0 ]
  # where the repository is, that the revision is one, then the log
  [ "$(grep -c "" "$T/git.log")" -eq 3 ]
  [ "$(grep -c ' log ' "$T/git.log")" -eq 1 ]
  grep -q 'rev-parse --show-toplevel' "$T/git.log"
}

@test "history list: the tool's columns after RECORDS (cli_git_history_cells), aligned with its rows" {
  cat > "$T/hooks.sh" <<'EOF'
CLI_GIT_COLUMNS="COUNT:count#"
cli_git_history_cells() { local r; while IFS="$ANFS_US" read -r _ _ _ _ r _; do set -- $r; echo "$#"; done; }
EOF
  NOTES_HOOKS="$T/hooks.sh" _ANFS_TABLE=tsv run notes git history list
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *$'\tthree\ty a b\t3' ]]
  [[ "${lines[1]}" == *$'\ttwo\tx a\t2' ]]
  NOTES_HOOKS="$T/hooks.sh" ANFS_JSON=1 run notes git history list
  [ "$(jq -c '[.[] | .count]' <<< "$output")" = '[3,2,3]' ]
}

@test "history show: the commit, its message without the trailers, each record's status and summary" {
  printf 'four\n\nThe body, two\nlines.\n\nDsm-Item: t-4\n' > "$T/msg"
  echo a3 > "$R/notes/a.md"
  git -C "$R" add -A && git -C "$R" commit -q -F "$T/msg"
  ANFS_JSON=1 run notes git history show HEAD
  [ "$status" -eq 0 ]
  [ "$(jq -r .subject <<< "$output")" = four ]
  [ "$(jq -r .body <<< "$output")" = $'The body, two\nlines.' ]
  [ "$(jq -c .trailers <<< "$output")" = '{"Dsm-Item":["t-4"]}' ]
  [ "$(jq -c .records <<< "$output")" = '[{"record":"a","status":"changed","summary":"1 file"}]' ]
  # a resource is added and removed with its manifest; a file record with its file (three)
  ANFS_JSON=1 run notes git history show HEAD~2
  [ "$(jq -c '[.records[] | [.record, .status]]' <<< "$output")" = '[["y","added"],["a","added"],["b","removed"]]' ]
  [ "$(jq -c .files <<< "$output")" = '["boxes/y/box.yml","notes/a.qa.yml","notes/b.md"]' ]
  # the text: its header, then the records
  run notes git history show HEAD~2
  [[ "$output" == *"Subject: three"* ]]
  [[ "$output" == *"  - b  (removed: 1 file)"* ]]
  # a commit that touched none of its records: the commit, no records, none of its files
  ANFS_JSON=1 run notes git history show HEAD~1
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.subject, .records, .files]' <<< "$output")" = '["readme only",[],[]]' ]
}

@test "history show: the tool's summary (cli_git_show_summary)" {
  cat > "$T/hooks.sh" <<'EOF'
cli_git_show_summary() { REPLY=""; [[ "$1" != x ]] || REPLY="$2 at ${3:0:7}"; }
EOF
  NOTES_HOOKS="$T/hooks.sh" ANFS_JSON=1 run notes git history show HEAD~2
  [ "$(jq -c '[.records[] | [.record, .summary]]' <<< "$output")" = "[[\"x\",\"changed at $(git rev-parse --short=7 HEAD~2)\"],[\"a\",\"1 file\"]]" ]
}

@test "diff: what a range changes of its records, by its merge base; the default is the default branch...HEAD" {
  git checkout -q -b job
  echo a4 > notes/a.md
  echo z > notes/c.md
  git rm -q -r boxes/y
  echo z > other/file
  commit job
  _ANFS_TABLE=tsv run notes git diff
  [ "$status" -eq 0 ]
  [ "$output" = $'y\tremoved\t-\na\tchanged\t-\nc\tadded\t-' ]
  ANFS_JSON=1 run notes git diff main..job
  [ "$(jq -c '.[1]' <<< "$output")" = '{"record":"a","status":"changed","note":null,"files":1}' ]
  # main's own change after the branch is none of the range's
  git checkout -q main
  echo b > notes/b.md
  commit main
  _ANFS_TABLE=tsv run notes git diff main...job
  [ "${#lines[@]}" -eq 3 ]
  _ANFS_TABLE=tsv run notes git diff job..main
  [ "$output" = $'b\tadded\t-' ]
}

@test "diff: what each needs, the tool's (cli_git_diff_needs), its table (CLI_GIT_DIFF_TABLE)" {
  cat > "$T/hooks.sh" <<'EOF'
CLI_GIT_DIFF_TABLE="NOTE:note STATUS:status :base"
cli_git_diff_needs() { local r s; while IFS="$ANFS_US" read -r r s _; do [[ $r == y ]] || anfs_row "n/$r" "review" "$ANFS_GIT_BASE"; done; }
EOF
  NOTES_HOOKS="$T/hooks.sh" _ANFS_TABLE=tsv run notes git diff HEAD~3..HEAD
  [ "$status" -eq 0 ]
  [ "$output" = $'n/x\treview\nn/a\treview\nn/b\treview' ]
}

@test "diff: a range that is not BASE..HEAD is 64; a commit not there, or no common history, 1" {
  run notes git diff main
  [ "$status" -eq 64 ]
  [[ "$output" == *"the range is <base>..<head>"* ]]
  run notes git diff nope..main
  [ "$status" -eq 1 ]
  [[ "$output" == *"has no commit 'nope'"* ]]
  git checkout -q --orphan lone
  git rm -rqf .
  echo l > lone && commit lone
  run notes git diff main..lone
  [ "$status" -eq 1 ]
  [[ "$output" == *"have no common history"* ]]
}

@test "status: its records with uncommitted changes, staged or not, and new ones" {
  _ANFS_TABLE=tsv run notes git status
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  echo a5 > notes/a.md
  echo n > notes/new.md
  git rm -q --cached boxes/x/f
  rm boxes/x/f
  mkdir -p boxes/z && echo "version: 0.1.0" > boxes/z/box.yml
  echo z > other/file
  ANFS_JSON=1 run notes git status
  [ "$(jq -c '[.[] | [.record, .status, .files]] | sort' <<< "$output")" = \
    '[["a","changed",["notes/a.md"]],["new","new",["notes/new.md"]],["x","changed",["boxes/x/f"]],["z","new",["boxes/z/box.yml"]]]' ]
}

@test "check: the tool's check at a hook (cli_git_check_<hook>), its status; none: nothing, 0" {
  run notes git check pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  cat > "$T/hooks.sh" <<'EOF'
cli_git_check_commit_msg() { grep -q '^Ok' "$1" || { echo "notes: not ok" >&2; return 1; }; }
EOF
  echo "Ok then" > "$T/m"
  NOTES_HOOKS="$T/hooks.sh" run notes git check commit-msg "$T/m"
  [ "$status" -eq 0 ]
  echo "no" > "$T/m"
  NOTES_HOOKS="$T/hooks.sh" run notes git check commit-msg "$T/m"
  [ "$status" -eq 1 ]
  [[ "$output" == *"notes: not ok"* ]]
  run notes git check Bad_Hook
  [ "$status" -eq 64 ]
}

@test "a tool with no kind of its: every command prints nothing (--json []) and exits 0" {
  local lib="$ANFS_LIB"
  mkdir -p "$T/pkgs/bare/home/.local/bin"
  echo "version: 0.1.0" > "$T/pkgs/bare/package.yml"
  printf '#!/usr/bin/env bash\nset -euo pipefail\nsource %q/bash.sh; source %q/paths.sh; source %q/cli.sh; source %q/log.sh; source %q/table.sh\nCLI_TOOL=bare\ncli_standard\ncli_dispatch "$@"\n' \
    "$lib" "$lib" "$lib" "$lib" "$lib" > "$T/pkgs/bare/home/.local/bin/bare"
  chmod +x "$T/pkgs/bare/home/.local/bin/bare"
  local c
  for c in "git history list" "git diff" "git status" "git check pre-commit" "git history show HEAD"; do
    # shellcheck disable=SC2086
    run "$T/pkgs/bare/home/.local/bin/bare" $c
    [ "$status" -eq 0 ]
    [ -z "$output" ]
  done
  ANFS_JSON=1 run "$T/pkgs/bare/home/.local/bin/bare" git history list
  [ "$output" = "[]" ]
}

@test "the group: help at each level, an unknown sub-command 64, the methods read-only in the schema" {
  run notes git
  [ "$status" -eq 0 ]
  [[ "$output" == *"history"*"diff"*"status"*"check"* ]]
  run notes git history
  [ "$status" -eq 0 ]
  [[ "$output" == *"list, ls"*"show"* ]]
  run notes git history -h
  [ "$status" -eq 0 ]
  run notes git history nope
  [ "$status" -eq 64 ]
  [[ "$output" == *"git history nope"* ]]
  run notes git history list -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"--trailer"* ]]
  run notes -h
  [[ "$output" == *"  git "* ]]
  run notes __complete git history ""
  [[ "$output" == *"list"*"show"* ]]
  run notes __schema
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.methods[] | select(.name | startswith("notes.git.")) | .name] | sort | join(" ")' <<< "$output")" = \
    "notes.git.check notes.git.diff notes.git.history.list notes.git.history.show notes.git.status" ]
  run notes __grant git history list
  [[ "$output" == read* ]]
}
