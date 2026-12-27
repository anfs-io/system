#!/usr/bin/env bats
# ppm list follows the directory (anfs-xt1ee, lib/anfs/scope.sh): with ANFS_SCOPE=directory, inside
# an organisation's folder only its packages (<org>/<pkg>), --json too, one line on stderr; --all
# is every one's. As list.bats runs it (cli_run, the libraries from this clone), in a temp HOME with
# every XDG directory in it.
# Run: timeout 300 bats packages/ppm/tests/scope.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  unset ANFS_JOB ANFS_JOB_SAID ANFS_SCOPE ANFS_SCOPE_RUN ANFS_SOURCES_HOME
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share"
  export XDG_STATE_HOME="$T/home/.local/state" XDG_CACHE_HOME="$T/home/.cache"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.config/anfs"
  # shellcheck source=/dev/null
  source "$anfs/paths.sh"
  [[ "$ANFS_SOURCES_HOME" == "$T"/* ]] || return 1
  GITSRC_LIST="$T/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  acme: {resolve: auto, sources: {anfs: {origin: "file:///x/acme.git"}}}\n  beta: {resolve: auto, sources: {anfs: {origin: "file:///x/beta.git"}}}\n' > "$GITSRC_LIST"
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  CLI_TOOL=ppm
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  PPM_INSTALLED_DIR="$T/state/installed"
  mkdir -p "$PPM_INSTALLED_DIR"
  force=false yes=true
  cli_cmd list "Packages" --alias ls --opt "-a --all: Every package" --opt "--meta KEY: meta.KEY" \
    --table "PACKAGE:package STATUS:status VERSION:version LATEST:latest :description :categories[] :by[] :value :title"
  pkg acme git 0.1.0; installed acme git 0.1.0
  pkg acme web 0.1.0
  pkg beta zsh 0.2.0; installed beta zsh 0.2.0
  installed beta old 0.1.0   # gone: no source has it
}

list() { cli_run list "$@"; }
pkg() {
  mkdir -p "$ANFS_SOURCES_HOME/$1/anfs/packages/$2"
  echo "version: $3" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/package.yml"
}
installed() {
  mkdir -p "$PPM_INSTALLED_DIR/$1"
  echo "version: \"$3\"" > "$PPM_INSTALLED_DIR/$1/$2.yml"
}
ids() { cut -f1 <<< "$output" | sort | xargs; }

@test "list: inside an organisation's folder, its packages; --all and outside, every one" {
  export ANFS_SCOPE=directory
  mkdir -p "$HOME/.local/share/anfs/organizations/beta/spaces/x"
  cd "$HOME/.local/share/anfs/organizations/beta/spaces/x"
  ANFS_TABLE=tsv run --separate-stderr list
  [ "$status" -eq 0 ]
  [ "$(ids)" = "beta/old beta/zsh" ]
  [ "$stderr" = "beta (from the current directory); --all for every organisation" ]
  ANFS_JSON=true ANFS_TABLE=json run --separate-stderr list
  [ "$(yq -p json -r '.[].package' <<< "$output" | sort | xargs)" = "beta/old beta/zsh" ]
  [ -z "$stderr" ]
  ANFS_TABLE=tsv run --separate-stderr list --all
  [ "$(ids)" = "acme/git acme/web beta/old beta/zsh" ]
  [ -z "$stderr" ]
  # a pattern within the organisation: what it has, installed or not
  cd "$ANFS_SOURCES_HOME/acme/anfs/packages"
  ANFS_TABLE=tsv run --separate-stderr list 'acme/*'
  [ "$(ids)" = "acme/git acme/web" ]
  cd "$HOME"
  ANFS_TABLE=tsv run --separate-stderr list
  [ "$(ids)" = "acme/git beta/old beta/zsh" ]
  [ -z "$stderr" ]
}

@test "list: ANFS_SCOPE=all (the default) and a ppm another tool runs list every one" {
  mkdir -p "$HOME/.local/share/anfs/organizations/beta/spaces"
  cd "$HOME/.local/share/anfs/organizations/beta/spaces"
  ANFS_TABLE=tsv run --separate-stderr list
  [ "$(ids)" = "acme/git beta/old beta/zsh" ]
  ANFS_SCOPE=directory ANFS_SCOPE_RUN=1 ANFS_TABLE=tsv run --separate-stderr list
  [ "$(ids)" = "acme/git beta/old beta/zsh" ]
  [ -z "$stderr" ]
}
