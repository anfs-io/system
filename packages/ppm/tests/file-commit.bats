#!/usr/bin/env bats
# ppm file adopt, claim and reset write into a source's package: --commit commits what they wrote
# there, and only that (lib/anfs/commit.sh, anfs-cgaui). The real ppm in a temp $HOME, its
# libraries linked from this clone; one source, mine, a git repository
# where ppm keeps its clone.
# Run: bats packages/ppm/tests/file-commit.bats </dev/null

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
  # the clone where ppm keeps one, under sources/ (a claimed file's owner is read from its path)
  SRC="$HOME/.local/share/anfs/sources/mine/anfs"
  mkdir -p "$SRC/packages"
  git -C "$SRC" init -q -b main
  echo x > "$SRC/README"
  git -C "$SRC" add README
  git -C "$SRC" commit -q -m seed
  printf 'organizations:\n  mine:\n    resolve: auto\n    priority: 1\n    sources:\n      anfs: {origin: "%s"}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
}

@test "file adopt --commit: the package and the file committed in the source, a ~ message; release --commit takes them away" {
  echo hi > "$HOME/.notesrc"
  echo y > "$SRC/other"
  run "$PPM" file adopt mine/notes "$HOME/.notesrc" --commit </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"committed $(git -C "$SRC" rev-parse --short HEAD) in "* ]]
  [ "$(git -C "$SRC" log -1 --format=%s)" = "ppm file adopt mine/notes ~/.notesrc" ] || { git -C "$SRC" log -1 --format=%s; false; }
  [ "$(git -C "$SRC" show --name-only --format= HEAD | sort | tr '\n' ' ')" = \
    "packages/notes/home/.notesrc packages/notes/package.yml " ]
  [ "$(git -C "$SRC" status --porcelain)" = "?? other" ]
  [ -L "$HOME/.notesrc" ]
  run "$PPM" file release -y "$HOME/.notesrc" --commit </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git -C "$SRC" log -1 --format=%s)" = "ppm file release ~/.notesrc" ]
  [ ! -e "$SRC/packages/notes" ]
  [ "$(git -C "$SRC" status --porcelain)" = "?? other" ]
}

@test "file adopt without --commit: where to commit it said, nothing committed" {
  echo hi > "$HOME/.notesrc"
  run "$PPM" file adopt mine/notes "$HOME/.notesrc" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"next: commit it in "*"(--commit does it)"* ]]
  [ "$(git -C "$SRC" rev-list --count HEAD)" -eq 1 ]
}
