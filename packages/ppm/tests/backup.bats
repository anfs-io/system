#!/usr/bin/env bats
# What -f moves out of the way: backed up under the state dir, put back on remove and implode. And
# how ppm links a package (stow_package over lib/anfs/link.sh): layers, conflicts, taking over what
# stow linked. ppm's core libs are sourced from this clone, with $HOME, sources and state in the
# temp dir.
# Run: bats packages/ppm/tests/

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

teardown() { rm -f "${_PPM_MSG_FILE:-}" "${_PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  # canonical, as the paths the linker compares are (macOS: /var is /private/var)
  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  _ANFS_SOURCES_DIR="$HOME/.local/share/anfs/sources"
  ANFS_PPM_STATE_HOME="$HOME/.local/state/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$HOME/.local/state/anfs"
  mkdir -p "$_PPM_INSTALLED_DIR"
  export ANFS_LOG=off
  CLI_TOOL=ppm

  # shellcheck source=/dev/null
  source "$anfs/log.sh"
  source "$anfs/callbacks.sh"
  source "$anfs/link.sh"
  source "$anfs/platform.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$lib/core.sh"
  source "$lib/packages.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"

  BACKUP="$ANFS_PPM_STATE_HOME/backup"
  PKG="$_ANFS_SOURCES_DIR/stack/anfs/packages/tool"
  mkdir -p "$PKG/home/.config/tool"
  echo "from the package" > "$PKG/home/.config/tool/rc"
  _PPM_SKIP_FILE=""
  _reset_skip_file
  _PPM_CURRENT_PACKAGE=stack/tool
}

messages() { cat "$_PPM_MSG_FILE" 2>/dev/null; }

# Link the package's home/ the way `ppm install -f` does
force_stow() { force=true stow_package "$PKG"; }

mine() {
  mkdir -p "$HOME/.config/tool"
  echo "${1:-mine}" > "$HOME/.config/tool/rc"
}

@test "-f moves a real file to the backup dir and records it against the package" {
  mine
  force_stow

  [ -L "$HOME/.config/tool/rc" ]
  [ "$(cat "$BACKUP/files/.config/tool/rc")" = "mine" ]
  [ "$(cat "$BACKUP/manifest")" = "stack/tool"$'\t'".config/tool/rc" ]
  [[ "$(messages)" == *"Moved your existing ~/.config/tool/rc aside"* ]]
}

@test "removing the package puts the file back and clears the manifest" {
  mine
  force_stow
  unstow_package "$PKG"
  _backup_restore stack/tool

  [ ! -L "$HOME/.config/tool/rc" ]
  [ "$(cat "$HOME/.config/tool/rc")" = "mine" ]
  [ ! -e "$BACKUP/manifest" ]
  [ ! -e "$BACKUP/files/.config/tool/rc" ]
}

@test "another package's backups are left alone" {
  mine
  force_stow
  unstow_package "$PKG"
  _backup_restore stack/other

  [ ! -e "$HOME/.config/tool/rc" ]
  [ -e "$BACKUP/files/.config/tool/rc" ]
  [ -s "$BACKUP/manifest" ]
}

@test "a second -f keeps the first backup: it is the pre-ppm original" {
  mine original
  force_stow
  unstow_package "$PKG"
  mine later
  _reset_skip_file
  force_stow

  [ "$(cat "$BACKUP/files/.config/tool/rc")" = "original" ]
  [ "$(cat "$BACKUP/files/.config/tool/rc.1")" = "later" ]
  [ "$(wc -l < "$BACKUP/manifest" | tr -d ' ')" = "1" ]
}

@test "a link into the sources is ppm's own: deleted, not backed up" {
  local other="$_ANFS_SOURCES_DIR/stack/anfs/packages/old/home/.config/tool"
  mkdir -p "$other" "$HOME/.config/tool"
  echo old > "$other/rc"
  ln -s "$other/rc" "$HOME/.config/tool/rc"
  force_stow

  [ "$(cat "$HOME/.config/tool/rc")" = "from the package" ]
  [ ! -e "$BACKUP" ]
}

@test "a link to somewhere else is the user's: backed up as a link" {
  mkdir -p "$HOME/.config/tool" "$HOME/dotfiles"
  echo theirs > "$HOME/dotfiles/rc"
  ln -s "$HOME/dotfiles/rc" "$HOME/.config/tool/rc"
  force_stow

  [ -L "$BACKUP/files/.config/tool/rc" ]
  [ "$(cat "$BACKUP/files/.config/tool/rc")" = "theirs" ]
}

@test "a protected (ignored) file is neither backed up nor replaced" {
  mine
  echo .config/tool/rc > "$_PPM_SKIP_FILE"
  force_stow

  [ "$(cat "$HOME/.config/tool/rc")" = "mine" ]
  [ ! -e "$BACKUP" ]
}

@test "a path that is taken keeps its backup, until implode lands it beside as .pre-ppm" {
  mine
  force_stow

  _backup_restore stack/tool
  [ -L "$HOME/.config/tool/rc" ]
  [ -e "$BACKUP/files/.config/tool/rc" ]
  [ -s "$BACKUP/manifest" ]

  _backup_restore "" .pre-ppm
  [ "$(cat "$HOME/.config/tool/rc.pre-ppm")" = "mine" ]
  [ ! -e "$BACKUP/manifest" ]
}

@test "a backup that is a dangling link is dropped with a note, not restored" {
  # the backup was made before ppm knew better: a link into a pre-anfs clone that is gone
  mkdir -p "$BACKUP/files/.config/tool" "$HOME/.config/tool"
  ln -s ../../.local/share/ppm/pde-ppm/zsh/home/.config/tool/rc "$BACKUP/files/.config/tool/rc"
  printf 'stack/tool\t.config/tool/rc\n' > "$BACKUP/manifest"
  _backup_restore stack/tool

  [ ! -e "$HOME/.config/tool/rc" ] && [ ! -L "$HOME/.config/tool/rc" ]
  [ ! -L "$BACKUP/files/.config/tool/rc" ]
  [ ! -e "$BACKUP/manifest" ]
  [[ "$(messages)" == *"Dropped the backup of ~/.config/tool/rc"*"~/.local/share/ppm/pde-ppm/zsh/home/.config/tool/rc"* ]]
  [[ "$(messages)" != *"Restored"* ]]
}

@test "a backup link is read from where it was: a relative one that resolves there is restored" {
  mkdir -p "$HOME/dotfiles" "$BACKUP/files/.config/tool"
  echo theirs > "$HOME/dotfiles/rc"
  ln -s ../../dotfiles/rc "$BACKUP/files/.config/tool/rc"
  printf 'stack/tool\t.config/tool/rc\n' > "$BACKUP/manifest"
  _backup_restore stack/tool

  [ "$(cat "$HOME/.config/tool/rc")" = theirs ]
  [[ "$(messages)" == *"Restored your original ~/.config/tool/rc"* ]]
}

@test "a backup that is a link into the sources is ppm's own: dropped, even when it resolves" {
  local old="$_ANFS_SOURCES_DIR/stack/anfs/packages/old/home/.config/tool"
  mkdir -p "$old" "$BACKUP/files/.config/tool"
  echo old > "$old/rc"
  ln -s "$old/rc" "$BACKUP/files/.config/tool/rc"
  printf 'stack/tool\t.config/tool/rc\n' > "$BACKUP/manifest"
  _backup_restore stack/tool

  [ ! -e "$HOME/.config/tool/rc" ]
  [ ! -L "$BACKUP/files/.config/tool/rc" ]
  [[ "$(messages)" == *"Dropped the backup of ~/.config/tool/rc"* ]]
}

@test "implode drops a dangling backup link too, rather than landing it as .pre-ppm" {
  mkdir -p "$BACKUP/files/.config/tool" "$HOME/.config/tool"
  ln -s /nowhere/rc "$BACKUP/files/.config/tool/rc"
  printf 'stack/tool\t.config/tool/rc\n' > "$BACKUP/manifest"
  echo taken > "$HOME/.config/tool/rc"
  _backup_restore "" .pre-ppm

  [ ! -e "$HOME/.config/tool/rc.pre-ppm" ] && [ ! -L "$HOME/.config/tool/rc.pre-ppm" ]
  [ ! -e "$BACKUP/manifest" ]
}

@test "restore with nothing backed up does nothing" {
  run _backup_restore stack/tool
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "without -f, every file in the way is named and nothing is linked" {
  echo two > "$PKG/home/.config/tool/two"
  echo free > "$PKG/home/.config/tool/free"
  mine
  echo mine > "$HOME/.config/tool/two"
  force=false run stow_package "$PKG"
  [ "$status" -eq 1 ]
  [[ "$output" == *"WARNING! stowing stack/tool would cause conflicts:"* ]]
  [[ "$output" == *"existing target is in the way (a file): .config/tool/rc"* ]]
  [[ "$output" == *"existing target is in the way (a file): .config/tool/two"* ]]
  [ ! -e "$HOME/.config/tool/free" ]
  [ ! -e "$BACKUP" ]
}

@test "a dangling link into the sources is replaced without -f (a file moved between packages)" {
  mkdir -p "$HOME/.config/tool"
  ln -s ../../.local/share/anfs/sources/stack/anfs/packages/gone/home/.config/tool/rc "$HOME/.config/tool/rc"
  force=false stow_package "$PKG"
  [ "$(cat "$HOME/.config/tool/rc")" = "from the package" ]
}

# Another package's live link at .config/tool/rc, installed: <org>/<name>, its tracker holding it
other_pkg() {
  local p="$_ANFS_SOURCES_DIR/$1/anfs/packages/$2"
  mkdir -p "$p/home/.config/tool" "$HOME/.config/tool" "$_PPM_INSTALLED_DIR/$1"
  echo "from $1/$2" > "$p/home/.config/tool/rc"
  ln -s "../../.local/share/anfs/sources/$1/anfs/packages/$2/home/.config/tool/rc" "$HOME/.config/tool/rc"
  printf 'version: 1\nfiles:\n  - .config/tool/rc\n  - .config/tool/other\n' > "$_PPM_INSTALLED_DIR/$1/$2.yml"
}

@test "replaces: a live link of a package it names is taken over without -f, and off that package's tracker (anfs-7834)" {
  printf 'version: 0.1.0\nreplaces: [dev]\n' > "$PKG/package.yml"
  other_pkg extra dev
  force=false run stow_package "$PKG"
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.config/tool/rc")" = "from the package" ]
  [ "$(meta_installed_files extra dev)" = .config/tool/other ]
  # -n says so, and would not stop
  rm "$HOME/.config/tool/rc"
  other_pkg extra dev
  _reset_skip_file
  force=false run plan_package "$PKG"
  [ "$status" -eq 0 ]
  [[ "$output" == *"replace   ~/.config/tool/rc  (extra/dev's, which this package replaces)"* ]]
}

@test "replaces: <org>/<name> names only that organisation's; a package it does not name is still in the way" {
  printf 'version: 0.1.0\nreplaces: [extra/dev]\n' > "$PKG/package.yml"
  other_pkg more dev
  force=false run stow_package "$PKG"
  [ "$status" -eq 1 ]
  [[ "$output" == *"existing target is stowed to a different package: .config/tool/rc"* ]]
  [[ "$(readlink "$HOME/.config/tool/rc")" == */more/anfs/packages/dev/* ]]
  printf 'version: 0.1.0\nreplaces: [other]\n' > "$PKG/package.yml"
  force=false run stow_package "$PKG"
  [ "$status" -eq 1 ]
  printf 'version: 0.1.0\nreplaces: [more/dev]\n' > "$PKG/package.yml"
  force=false run stow_package "$PKG"
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.config/tool/rc")" = "from the package" ]
}

@test "replaces is ppm's own key, not an unknown one" {
  printf 'version: 0.1.0\nreplaces: [dev]\n' > "$PKG/package.yml"
  [ -z "$(meta_extra_keys "$PKG")" ]
}

@test "layers: the higher layer's files are skipped by exact name, + and . included" {
  local user="$_ANFS_SOURCES_DIR/user/anfs/packages/tool"
  mkdir -p "$user/home/.config/tool"
  echo user > "$user/home/.config/tool/rc"
  echo user > "$user/home/.config/tool/a+b.c"
  echo stack > "$PKG/home/.config/tool/a+b.c"
  echo stack > "$PKG/home/.config/tool/aab.c"
  echo stack > "$PKG/home/.config/tool/a+bxc"
  # each layer as install_single_package stows it: _PPM_CURRENT_PACKAGE its own
  _PPM_CURRENT_PACKAGE=user/tool force=false stow_package "$user"
  [ "$(sort <<< "$STOWED_FILES")" = "$(printf '%s\n' .config/tool/a+b.c .config/tool/rc)" ]
  force=false stow_package "$PKG"
  [ "$(sort <<< "$STOWED_FILES")" = "$(printf '%s\n' .config/tool/a+bxc .config/tool/aab.c)" ]
  [ "$(cat "$HOME/.config/tool/rc")" = user ]
  [ "$(cat "$HOME/.config/tool/a+b.c")" = user ]
  [ "$(cat "$HOME/.config/tool/aab.c")" = stack ]
  [ "$(cat "$HOME/.config/tool/a+bxc")" = stack ]
}

@test "README.md and .gitignore under home/ are linked; .DS_Store is not" {
  echo readme > "$PKG/home/README.md"
  echo ignore > "$PKG/home/.config/tool/.gitignore"
  echo junk > "$PKG/home/.config/tool/.DS_Store"
  force=false stow_package "$PKG"
  [ -L "$HOME/README.md" ] && [ -L "$HOME/.config/tool/.gitignore" ]
  [ ! -e "$HOME/.config/tool/.DS_Store" ]
  [[ "$STOWED_FILES" == *README.md* ]] && [[ "$STOWED_FILES" != *.DS_Store* ]]
}

@test "an install stow made is taken over with no link rewritten" {
  command -v stow >/dev/null || skip "stow is not installed"
  mkdir -p "$PKG/home/.local/bin"
  echo bin > "$PKG/home/.local/bin/tool"
  stow --no-folding -d "$PKG" -t "$HOME" home
  local before after
  before=$(ls -li "$HOME/.config/tool/rc" "$HOME/.local/bin/tool" | awk '{print $1}')
  force=false stow_package "$PKG"
  after=$(ls -li "$HOME/.config/tool/rc" "$HOME/.local/bin/tool" | awk '{print $1}')
  [ "$before" = "$after" ]
}

@test "unstow_package takes the tracker's files, or the package's tree with no tracker" {
  echo x > "$PKG/home/.config/tool/extra"
  force=false stow_package "$PKG"
  # a tracker that lists rc only: extra stays
  mkdir -p "$_PPM_INSTALLED_DIR/stack"
  printf 'version: 1\nfiles:\n  - .config/tool/rc\n' > "$_PPM_INSTALLED_DIR/stack/tool.yml"
  unstow_package "$PKG"
  [ ! -e "$HOME/.config/tool/rc" ] && [ -L "$HOME/.config/tool/extra" ]
  rm "$_PPM_INSTALLED_DIR/stack/tool.yml"
  unstow_package "$PKG"
  [ ! -L "$HOME/.config/tool/extra" ]
}

@test "meta_cleanup_stale unlinks what the tracker had and the package no longer ships" {
  echo x > "$PKG/home/.config/tool/old"
  force=false stow_package "$PKG"
  mkdir -p "$_PPM_INSTALLED_DIR/stack"
  printf 'version: 1\nfiles:\n  - .config/tool/rc\n  - .config/tool/old\n' > "$_PPM_INSTALLED_DIR/stack/tool.yml"
  rm "$PKG/home/.config/tool/old"
  meta_cleanup_stale stack tool "$PKG" ".config/tool/rc"
  [ ! -L "$HOME/.config/tool/old" ] && [ -L "$HOME/.config/tool/rc" ]
}

@test "the tracker keeps any name: quoted, so [, -, *, &, !, #, :, quotes and numbers read back" {
  local names
  names=$(printf '%s\n' '[x]' '-lead' '*star' '&amp' '!bang' '#hash' 'a: b' '"dq"' "it's" 'back\slash' '123' 'true' '.config/plain')
  meta_mark_installed stack tool "$PKG" "$names"
  [ "$(meta_installed_files stack tool)" = "$names" ]
}

@test "a tracker written unquoted (before) still reads" {
  mkdir -p "$_PPM_INSTALLED_DIR/stack"
  printf 'version: 1\nfiles:\n  - .config/tool/rc\n  - .toolrc\n' > "$_PPM_INSTALLED_DIR/stack/tool.yml"
  [ "$(meta_installed_files stack tool)" = "$(printf '%s\n' .config/tool/rc .toolrc)" ]
}
