#!/usr/bin/env bats
# -c (config only) runs no hook at all, in either half of a reinstall (anfs-k0ski): `ppm install
# --reinstall -c` ran the remove half's post_remove, and two shell framework packages'
# post_remove removed the person's clones. Only links and files: no pre_install, install_<os>,
# post_install, pre_remove, remove_<os>, post_remove, callback, and -n -c plans no hook line
# (install_check is not run). Without -c a reinstall's remove half runs them, as before.
# ppm's libs and anfs's are sourced from this clone, with $HOME, every XDG dir, the sources and the
# state in the temp dir; brew, podman and ssh on PATH are fakes that record a call.
# Run: bats packages/ppm/tests/config-only.bats
load ../../core/tests/not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
unset BIN_DIR "${!PPM_@}" "${!PCM_@}" "${!PSM_@}" "${!WSM_@}"  # nor a shell's: a remove works under them (anfs-ycgo)

teardown() { rm -f "${PPM_MSG_FILE:-}" "${PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/bin"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_SOURCES_HOME="$XDG_DATA_HOME/anfs/sources"
  # nothing here reaches the machine's brew, podman or ssh
  FAKES="$BATS_TEST_TMPDIR/fakes.log"
  local f
  for f in brew podman ssh; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\nexit 1\n' "$f" "$FAKES" > "$BATS_TEST_TMPDIR/bin/$f"
    chmod +x "$BATS_TEST_TMPDIR/bin/$f"
  done
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml"
  GITSRC_DEFAULT_LIST=""
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  PPM_STATE_HOME="$XDG_STATE_HOME/ppm"
  PPM_INSTALLED_DIR="$PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$PPM_INSTALLED_DIR"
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

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  update_ppm_if_needed() { :; }
  update_brew_if_needed() { :; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false

  # core/fixture: a clone of its own (~/.fixture), made by post_install, removed by post_remove,
  # as a shell framework package's; every hook leaves a marker
  MARKS="$BATS_TEST_TMPDIR/marks"
  local d="$ANFS_SOURCES_HOME/core/anfs/packages/fixture"
  mkdir -p "$d/home/.config/fixture"
  echo "version: 0.1.0" > "$d/package.yml"
  echo fixture > "$d/home/.config/fixture/rc"
  cat > "$d/install.sh" <<SH
mark() { echo "\$1" >> "$MARKS"; }
pre_install() { mark pre_install; }
install_$(os)() { mark install_$(os); }
post_install() { mark post_install; mkdir -p "\$HOME/.fixture"; echo clone > "\$HOME/.fixture/clone"; }
install_check() { echo "would clone ~/.fixture"; }
pre_remove() { mark pre_remove; }
remove_$(os)() { mark remove_$(os); }
post_remove() { mark post_remove; rm -rf "\$HOME/.fixture"; }
SH
  cmd_install core/fixture >/dev/null
  [ -f "$HOME/.fixture/clone" ]
  rm -f "$MARKS"
}

@test "install --reinstall -c runs no hook in either half: the hook's directory stays" {
  config=true reinstall=true run cmd_install core/fixture
  [ "$status" -eq 0 ]
  [ -f "$HOME/.fixture/clone" ]
  [ ! -e "$MARKS" ]
  [ -L "$HOME/.config/fixture" ] || [ -L "$HOME/.config/fixture/rc" ]
  [ "$(cat "$HOME/.config/fixture/rc")" = fixture ]
  [ ! -e "$FAKES" ]
}

@test "install --reinstall without -c runs both halves' hooks: post_remove takes the directory" {
  reinstall=true run cmd_install core/fixture
  [ "$status" -eq 0 ]
  grep -qx post_remove "$MARKS"
  grep -qx pre_remove "$MARKS"
  grep -qx post_install "$MARKS"
  # post_install made it again after post_remove took it
  [ "$(grep -n . "$MARKS" | grep -E ':(post_remove|post_install)$' | cut -d: -f2 | paste -sd' ' -)" = "post_remove post_install" ]
  [ ! -e "$FAKES" ]
}

@test "install -c runs no install hook" {
  rm -rf "$HOME/.fixture"
  config=true run cmd_install core/fixture
  [ "$status" -eq 0 ]
  [ ! -e "$MARKS" ]
  [ ! -e "$HOME/.fixture" ]
}

@test "install -n -c (and with --reinstall) plans no hook line; without -c the plan has it" {
  config=true dry_run=true run cmd_install core/fixture
  [ "$status" -eq 0 ]
  not grep -q 'hook' <<< "$output"
  config=true reinstall=true dry_run=true run cmd_install core/fixture
  [ "$status" -eq 0 ]
  not grep -q 'hook' <<< "$output"
  [ ! -e "$MARKS" ]
  dry_run=true run cmd_install core/fixture
  [ "$status" -eq 0 ]
  grep -qE '^  hook +would clone ~/.fixture$' <<< "$output"
  [ ! -e "$MARKS" ]
}

@test "a reinstall's remove half with -c (_remove_layer) leaves pre_remove, remove_<os> and post_remove unrun" {
  config=true force=true keep_tracker=true run remover core/fixture
  [ "$status" -eq 0 ]
  [ ! -e "$MARKS" ]
  [ -f "$HOME/.fixture/clone" ]
}
