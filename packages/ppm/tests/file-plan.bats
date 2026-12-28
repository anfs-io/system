#!/usr/bin/env bats
# ppm file adopt, claim, reset, protect and unprotect -n (anfs-d955c): every check as for the run,
# then the plan (each package made, file copied, linked, unlinked or deleted, each record), and
# nothing changed: HOME and the sources as they were, nothing committed, no run lock. Without -y,
# reset's plan comes before its question. The real ppm in a temp $HOME, its libraries linked from
# this clone; two organisations: mine (a git repository, where claims go) and base (its package
# git's file linked into HOME, as ppm install links it).
# Run: bats packages/ppm/tests/file-plan.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_COMMIT ANFS_COMMIT_TRAILERS $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  local pkgs
  pkgs="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PPM="$pkgs/../distro/bin/ppm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME _ANFS_SOURCES_DIR ANFS_PPM_STATE_HOME
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources/mine" "$HOME/.local/state/anfs/tools/ppm/installed"
  export ANFS_LIB="$(cd "$pkgs/../distro/lib/anfs" && pwd)"
  ln -s "$pkgs/../distro/lib/ppm" "$HOME/.local/lib/ppm"
  export ANFS_LOG=off ANFS_EVENT_LOG=off GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
  git config --global user.name Test
  git config --global user.email t@example.com
  SRC="$HOME/.local/share/anfs/sources/mine/anfs"
  mkdir -p "$SRC/packages"
  git -C "$SRC" init -q -b main
  echo x > "$SRC/README"
  git -C "$SRC" add README
  git -C "$SRC" commit -q -m seed
  BASE="$HOME/.local/share/anfs/sources/base/anfs"
  mkdir -p "$BASE/packages/git/home"
  echo "version: 0.1.0" > "$BASE/packages/git/package.yml"
  echo "[user]" > "$BASE/packages/git/home/.gitrc"
  ln -s ".local/share/anfs/sources/base/anfs/packages/git/home/.gitrc" "$HOME/.gitrc"
  printf 'organizations:\n  mine:\n    resolve: auto\n    priority: 1\n    sources:\n      anfs: {origin: "%s"}\n  base:\n    resolve: auto\n    priority: 2\n    sources:\n      anfs: {origin: "%s"}\n' "$SRC" "$BASE" > "$HOME/.config/anfs/machine.yml"
}

# HOME's files (links with their targets), the claims and protected records, and mine's commits;
# not the caches every run keeps (~/.cache, anfs's kinds register)
state() {
  (cd "$HOME" && find . \( -path ./.local/share/anfs/sources/mine/anfs/.git -o -path ./.cache -o -path ./.local/state/anfs \) -prune -o -print | LC_ALL=C sort |
    while IFS= read -r f; do if [[ -L "$f" ]]; then echo "$f -> $(readlink "$f")"; else echo "$f"; fi; done)
  cat "$HOME/.local/state/anfs/tools/ppm/installed/claims.yml" "$HOME/.local/state/anfs/tools/ppm/installed/protected.yml" 2>/dev/null || true
  git -C "$SRC" rev-list --count HEAD
}

@test "file adopt -n: the package made, the file copied and linked, the claim; nothing changed" {
  echo hi > "$HOME/.notesrc"
  local before
  before=$(state)
  run "$PPM" file adopt -n mine/notes "$HOME/.notesrc" --commit </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for ppm file adopt mine/notes $HOME/.notesrc; nothing is changed (-n):"* ]]
  [[ "$output" == *"create package mine/notes: ~/.local/share/anfs/sources/mine/anfs/packages/notes/package.yml"* ]]
  [[ "$output" == *"copy   ~/.notesrc -> ~/.local/share/anfs/sources/mine/anfs/packages/notes/home/.notesrc"* ]]
  [[ "$output" == *"link   ~/.notesrc -> mine/notes (the plain file there replaced by the link)"* ]]
  [[ "$output" == *"record ~/.notesrc claimed by mine/notes"* ]]
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  [ "$(state)" = "$before" ]
  [ ! -e "$HOME/.local/state/anfs/tools/ppm/run.lock" ]
  # a refusal is the same as the run's
  run "$PPM" file adopt -n mine/notes "$HOME/.nothere" </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"File not found: ~/.nothere"* ]]
}

@test "file claim -n: base's linked file copied into mine and linked from there; nothing changed" {
  local before
  before=$(state)
  run "$PPM" file claim -n --repo mine "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for ppm file claim $HOME/.gitrc; nothing is changed (-n):"* ]]
  [[ "$output" == *"create package mine/git: ~/.local/share/anfs/sources/mine/anfs/packages/git/package.yml"* ]]
  [[ "$output" == *"copy   ~/.gitrc -> ~/.local/share/anfs/sources/mine/anfs/packages/git/home/.gitrc"* ]]
  [[ "$output" == *"link   ~/.gitrc -> mine/git (instead of base/git's link)"* ]]
  [[ "$output" == *"record ~/.gitrc claimed by mine/git from base/git"* ]]
  [ "$(state)" = "$before" ]
}

@test "file release -n: the link back, the copy and the empty package deleted; without -y the plan, then the question" {
  run "$PPM" file claim --repo mine "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local before
  before=$(state)
  run "$PPM" file release -n "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for ppm file release $HOME/.gitrc; nothing is changed (-n):"* ]]
  [[ "$output" == *"unlink ~/.gitrc (mine/git's)"*"link   ~/.gitrc -> base/git (its link back)"* ]]
  [[ "$output" == *"delete ~/.local/share/anfs/sources/mine/anfs/packages/git/home/.gitrc (the claimed copy)"* ]]
  [[ "$output" == *"record ~/.gitrc no longer claimed"*"delete package mine/git: ~/.local/share/anfs/sources/mine/anfs/packages/git (nothing left in it)"* ]]
  [ "$(state)" = "$before" ]
  # no -y, no terminal: the plan, then the question (77)
  run "$PPM" file release "$HOME/.gitrc" </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"ppm file release $HOME/.gitrc will:"*"unlink ~/.gitrc (mine/git's)"* ]]
  [ "$(state)" = "$before" ]
  # the run does what the plan said
  run "$PPM" file release -y "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(readlink "$HOME/.gitrc")" = ".local/share/anfs/sources/base/anfs/packages/git/home/.gitrc" ] ||
    [ "$(cd -P "$(dirname "$HOME/.gitrc")" && cd -P "$(dirname "$(readlink "$HOME/.gitrc")")" && pwd)" = "$(cd -P "$BASE/packages/git/home" && pwd)" ]
  [ ! -e "$SRC/packages/git" ]
}

@test "file protect -n and unprotect -n: the link made a plain file, the path protected or let go; nothing changed" {
  local before
  before=$(state)
  run "$PPM" file protect -n "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for ppm file protect $HOME/.gitrc; nothing is changed (-n):"* ]]
  [[ "$output" == *"detach ~/.gitrc: the link into base/git becomes a plain copy of what it shows"* ]]
  [[ "$output" == *"record ~/.gitrc protected (~/.local/state/anfs/tools/ppm/installed/protected.yml)"* ]]
  [ "$(state)" = "$before" ]
  [ -L "$HOME/.gitrc" ]
  run "$PPM" file protect "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -f "$HOME/.gitrc" ] && [ ! -L "$HOME/.gitrc" ]
  before=$(state)
  run "$PPM" file unprotect -n "$HOME/.gitrc" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"record ~/.gitrc no longer protected"*"Nothing is changed (-n)"* ]]
  [ "$(state)" = "$before" ]
}

@test "every ppm file command lists -n, --dry-run in its help" {
  local c
  for c in adopt claim release protect unprotect; do
    run "$PPM" file "$c" -h </dev/null
    [[ "$output" == *"-n, --dry-run"* ]] || { echo "file $c: $output"; return 1; }
  done
}
