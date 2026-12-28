#!/usr/bin/env bats
# The directories ppm made (anfs-ii85): linking a package records each directory it had to make
# ($ANFS_PPM_STATE_HOME/dirs), a hook may record its own (ppm_dirs_made), and a remove takes away those
# of them that are empty then, deepest first: never one that was there before, one that holds
# anything, or an XDG base directory (~/.config, ~/.local/lib...). Found by anfs-khyn's lifecycle
# run 3: implode left ~/.config/anfs/tools/wsm, ~/.local/lib/wsm.d and a stack tool's ~/.config/anfs/tools/<tool> and
# ~/.local/lib/<tool>.d.
# ppm's libs and anfs's are sourced from this clone, with $HOME, every XDG dir, the sources and the
# state in the temp dir.
# Run: bats packages/ppm/tests/dirs.bats
load ../../core/tests/not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset BIN_DIR "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}" "${!ANFS_WSM_@}"  # nor a shell's: implode removes under them (anfs-ycgo)

teardown() { rm -f "${_PPM_MSG_FILE:-}" "${_PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export _ANFS_SOURCES_DIR="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml"
  GITSRC_DEFAULT_LIST=""
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR"
  GITSRC_LINK_LOCAL=false
  # user (the person's) first, then core: user layers over core
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n' > "$GITSRC_LIST"
  printf '  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' >> "$GITSRC_LIST"
  ANFS_PPM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$_PPM_INSTALLED_DIR"
  export ANFS_LOG=off
  CLI_TOOL=ppm

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/callbacks.sh"
  source "$anfs/link.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"
  source "$lib/implode.sh"

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  update_ppm_if_needed() { :; }
  update_brew_if_needed() { :; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false
  DIRS="$ANFS_PPM_STATE_HOME/dirs"
  # core/widget: deep new directories, one under ~/.local/lib (a base dir, made here too)
  pkg core widget
  file core widget .config/widget/widget.env widget
  file core widget .local/lib/gadget.d/widget.sh widget
  # core/sh and core/tools share ~/.config/sh/20-tools
  pkg core sh
  file core sh .config/sh/20-tools/sh.sh sh
  pkg core tools
  file core tools .config/sh/20-tools/tools.sh tools
}

pkg() { mkdir -p "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2"; echo "version: 0.1.0" > "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/package.yml"; }
file() { mkdir -p "$(dirname "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3")"; echo "$4" > "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3"; }

@test "install records the directories linking made; remove takes them away, not the base dirs" {
  cmd_install core/widget >/dev/null
  grep -qx .config/widget "$DIRS"
  grep -qx .local/lib/gadget.d "$DIRS"
  run remover core/widget
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/widget" ] && [ ! -e "$HOME/.local/lib/gadget.d" ]
  [ -d "$HOME/.config" ] && [ -d "$HOME/.local/lib" ]
  not grep -qx .config/widget "$DIRS"
}

@test "a directory that was there before stays, empty or not" {
  mkdir -p "$HOME/.config/widget"
  cmd_install core/widget >/dev/null
  not grep -qx .config/widget "$DIRS"
  remover core/widget >/dev/null
  [ -d "$HOME/.config/widget" ]
  [ ! -e "$HOME/.local/lib/gadget.d" ]
}

@test "a directory that holds anything stays (and is still ppm's, for a later remove)" {
  cmd_install core/widget >/dev/null
  echo mine > "$HOME/.config/widget/mine"
  remover core/widget >/dev/null
  [ -f "$HOME/.config/widget/mine" ]
  grep -qx .config/widget "$DIRS"
}

@test "a directory two packages link into goes with the last of them" {
  cmd_install core/sh >/dev/null
  cmd_install core/tools >/dev/null
  remover core/sh >/dev/null
  [ -L "$HOME/.config/sh/20-tools/tools.sh" ]
  remover core/tools >/dev/null
  [ ! -e "$HOME/.config/sh" ]
}

@test "a reinstall (-r) keeps the directories" {
  cmd_install core/widget >/dev/null
  reinstall=true run cmd_install core/widget
  [ "$status" -eq 0 ]
  [ -L "$HOME/.config/widget/widget.env" ]
  grep -qx .config/widget "$DIRS"
}

@test "a hook's own directories: ppm_dirs_missing before, ppm_dirs_made after, ppm_prune_dirs on remove" {
  mkdir -p "$HOME/.config/systemd"
  local made
  made=$(ppm_dirs_missing .config/systemd/user/sockets.target.wants)
  [ "$made" = $'.config/systemd/user/sockets.target.wants\n.config/systemd/user' ]
  mkdir -p "$HOME/.config/systemd/user/sockets.target.wants"
  ppm_dirs_made $made
  ppm_prune_dirs .config/systemd/user/sockets.target.wants
  [ ! -e "$HOME/.config/systemd/user" ]
  [ -d "$HOME/.config/systemd" ]
}

@test "implode: what remove left for a package removed earlier (a stack's) is gone too" {
  cmd_install core/widget >/dev/null
  echo x > "$HOME/.config/widget/later"
  remover core/widget >/dev/null
  rm "$HOME/.config/widget/later"
  yes=true run cmd_implode
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/widget" ]
}

@test "implode removes ppm's own link in ~/.local/bin, never \$BIN_DIR's: a shell's BIN_DIR is the real one (anfs-ycgo)" {
  # this machine's zsh/bash rc exports BIN_DIR=~/.local/bin; here a decoy outside the test HOME
  mkdir -p "$BATS_TEST_TMPDIR/host-bin" "$HOME/.local/bin"
  ln -s /nonexistent/ppm "$BATS_TEST_TMPDIR/host-bin/ppm"
  ln -s /nonexistent/ppm "$HOME/.local/bin/ppm"
  BIN_DIR="$BATS_TEST_TMPDIR/host-bin" yes=true run cmd_implode
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$BATS_TEST_TMPDIR/host-bin/ppm" ]
  [ ! -L "$HOME/.local/bin/ppm" ]
}
