#!/usr/bin/env bats
# ppm install of a package that needs system packages when sudo is needed and nobody can give it
# (no terminal, no SUDO_ASKPASS): 77, the ask said, nothing installed, so a stack and install.sh
# can pass 77 on (anfs-d29d). ppm's libs and anfs's are sourced from this clone, with $HOME, every
# XDG dir, the sources and the state in the temp dir; sudo is a stub that refuses.
# Run: bats packages/ppm/tests/sudo-exit.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

teardown() { rm -f "${PPM_MSG_FILE:-}" "${PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_SOURCES_HOME="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/organizations.yml"
  GITSRC_DEFAULT_LIST=""
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  # user (the person's) first, then core: user layers over core
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n' > "$GITSRC_LIST"
  printf '  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' >> "$GITSRC_LIST"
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
  # Debian, two system packages missing, sudo refusing without a password, no terminal (anfs rpc)
  platform() { echo debian; }
  system_pkg_missing() { local p; for p in "$@"; do echo "$p"; done; }
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "sudo $*" >> "%s/sudo.log"\nexit 1\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/sudo"
  chmod +x "$BATS_TEST_TMPDIR/bin/sudo"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" ANFS_RPC=1
  unset SUDO_ASKPASS
  mkdir -p "$ANFS_SOURCES_HOME/core/anfs/packages/pod/home/.config/pod"
  printf 'version: 0.1.0\nsystem:\n  debian: [podman, uidmap]\n' > "$ANFS_SOURCES_HOME/core/anfs/packages/pod/package.yml"
  echo x > "$ANFS_SOURCES_HOME/core/anfs/packages/pod/home/.config/pod/pod.env"
}

@test "install: system packages need sudo nobody can give: 77, the ask said, nothing linked or tracked" {
  run cmd_install core/pod
  [ "$status" -eq 77 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"Installing system packages needs sudo; ask an admin to install: podman uidmap"* ]]
  [ ! -e "$HOME/.config/pod/pod.env" ] && [ ! -L "$HOME/.config/pod/pod.env" ]
  [ ! -f "$PPM_INSTALLED_DIR/core/pod.yml" ]
  [ "$(cat "$BATS_TEST_TMPDIR/sudo.log")" = "sudo -n true" ]
}

@test "install: system packages wait for the dpkg lock (a fresh Debian host's unattended-upgrades; anfs-khyn run 8)" {
  printf '#!/bin/sh\necho "sudo $*" >> "%s/sudo.log"\n[ "$1" = -n ] && exit 0\nexit 0\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/sudo"
  run cmd_install core/pod
  [ "$status" -eq 0 ] || { echo "$status: $output"; return 1; }
  grep -q "apt-get -o DPkg::Lock::Timeout=600 update -qq" "$BATS_TEST_TMPDIR/sudo.log" || { cat "$BATS_TEST_TMPDIR/sudo.log"; return 1; }
  grep -q "apt-get -o DPkg::Lock::Timeout=600 install -y podman uidmap" "$BATS_TEST_TMPDIR/sudo.log"
}
