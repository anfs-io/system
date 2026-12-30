#!/usr/bin/env bats
# Categories: `categories:` in package.yml, `ppm list --categories=`, `ppm category list`, and
# @category expansion for
# install/remove. ppm's libs and anfs's resolver are sourced from this clone, with the sources
# redirected into the temp dir.
# Run: bats packages/ppm/tests/

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  T="$BATS_TEST_TMPDIR"
  _ANFS_SOURCES_DIR="$T/sources"
  GITSRC_LIST="$T/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR"
  GITSRC_LINK_LOCAL=false
  # Priority order: user, stack
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  stack: {resolve: auto, sources: {anfs: {origin: "file:///x/stack.git"}}}\n' > "$GITSRC_LIST"

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  # the lists are the commands bin/ppm declares (cli_cmd --table), run as typed (cli_run)
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  export ANFS_LOG=off
  CLI_TOOL=ppm
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"

  # sources.sh sources anfs's libs from $HOME; collect_repos is all of it the tests need
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }

  # @category asks (anfs_confirm); -y is what the tests give
  force=false
  CLI_OPT[yes]=true
  _PPM_INSTALLED_DIR="$T/state/installed"
  cli_cmd list "Packages" --alias ls \
    --table "PACKAGE:package STATUS:status VERSION:version LATEST:latest :description :categories[] :by[]"
  cli_cmd "category list" "Categories" --table "CATEGORY:category PACKAGES:packages"
  export XDG_CACHE_HOME="$T/cache" _ANFS_TABLE=tsv
}

# The rows' first column, one line
firsts() { cut -f1 <<< "$output" | paste -sd' ' -; }

# pkg <repo> <name> [package.yml lines...]
pkg() {
  local dir="$_ANFS_SOURCES_DIR/$1/anfs/packages/$2"
  mkdir -p "$dir"
  shift 2
  { echo "version: 0.1.0"; printf '%s\n' "$@"; } > "$dir/package.yml"
}

@test "list --categories=: every layer that declares one, in source order" {
  pkg stack acme 'categories: [ai]'
  pkg stack widget 'categories: [ai, pde]'
  pkg stack git 'categories: [pde]'
  pkg user acme
  pkg user mine 'categories: [ai]'
  run cli_run list --categories=ai
  [ "$(firsts)" = "user/mine stack/acme stack/widget" ]
  run cli_run list --categories=pde
  [ "$(firsts)" = "stack/git stack/widget" ]
  run cli_run list --categories=nope
  [ -z "$output" ]
}

@test "list refuses an option it does not take, and has no [filter] any more" {
  run cli_run list --bogus
  [ "$status" -eq 64 ]
  [[ "$output" == *"ppm: unknown option '--bogus'"* ]]
  run cli_run list --installed
  [ "$status" -eq 64 ]
}

@test "category list: each category once, with its number of names" {
  pkg stack acme 'categories: [ai]'
  pkg stack widget 'categories: [ai, pde]'
  pkg user acme 'categories: [ai]'
  run cli_run "category list"
  [ "$output" = "$(printf 'ai\t2\npde\t1')" ]
  run cli_run "category list" 'p*'
  [ "$output" = "$(printf 'pde\t1')" ]
}

@test "expand @category: bare names once, so layers still apply" {
  pkg stack acme 'categories: [ai]'
  pkg user acme 'categories: [ai]'
  pkg stack widget 'categories: [ai]'
  pkg stack git
  expand_packages install @ai git
  [ "${EXPANDED_PACKAGES[*]}" = "acme widget git" ]
}

@test "expand @category: skips packages this platform doesn't support" {
  pkg stack acme 'categories: [ai]'
  pkg stack other 'categories: [ai]' 'platforms: [nowhere]'
  run expand_packages install @ai
  [[ "$output" == *"Skipping other"* ]]
  expand_packages install @ai >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "acme" ]
}

@test "expand @category: install asks, so no terminal and no -y is 77; remove leaves it to cmd_remove" {
  pkg stack acme 'categories: [ai]'
  CLI_OPT[yes]=false
  run expand_packages install @ai </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"install @ai installs 1 packages; pass -y"* ]]
  run expand_packages remove @ai </dev/null
  [ "$status" -eq 0 ]
}

@test "expand @category: an empty category is an error" {
  pkg stack acme
  run expand_packages install @ai
  [ "$status" -ne 0 ]
  [[ "$output" == *"No packages found in category 'ai'"* ]]
}

@test "categories is a key ppm owns, not an unknown one" {
  pkg stack acme 'categories: [ai]'
  run meta_extra_keys "$_ANFS_SOURCES_DIR/stack/anfs/packages/acme"
  [ -z "$output" ]
}

@test "a malformed package.yml is skipped, not the whole category" {
  pkg stack acme 'categories: [ai]'
  pkg stack broken 'categories: [ai'
  pkg stack widget 'categories: ai'
  run cli_run list --categories=ai
  [[ "$output" == *"stack/acme"* ]]
  [[ "$output" == *"stack/widget"* ]]
  [[ "$output" == *"skipping unreadable"*"broken"* ]]
}

@test "expand a selection (anfs-2fev4): <org>/, a glob, a --<key> filter, !<glob>: what ppm list selects; install asks" {
  pkg stack acme 'categories: [ai]'
  pkg stack widget 'categories: [ai, pde]'
  pkg user mine 'categories: [pde]'
  cli_cmd install "Install" --arg "spec..." --selects "list"
  CLI_COMMAND=install
  expand_packages install stack/ >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "stack/acme stack/widget" ]
  expand_packages install 'stack/w*' >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "stack/widget" ]
  # the filters alone select; a name among them is a pattern too (its name part)
  CLI_FILTER[categories]=pde
  expand_packages install >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "user/mine stack/widget" ]
  expand_packages install mine >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "user/mine" ]
  CLI_FILTER[categories]='!ai'
  expand_packages install >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "user/mine" ]
  # names alone are as given, for ppm's own lookup (layers)
  CLI_FILTER=()
  expand_packages install acme user/mine >/dev/null
  [ "${EXPANDED_PACKAGES[*]}" = "acme user/mine" ]
  # a selection asks before installing (no terminal, no -y: 77); nothing selected is 69
  CLI_OPT[yes]=false
  run expand_packages install stack/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"About to install all packages (2) from stack/"*"install stack/ installs 2 packages; pass -y"* ]]
  run expand_packages install none/ </dev/null
  [ "$status" -eq 69 ] && [[ "$output" == *"nothing in ppm list matches none/"* ]]
}
