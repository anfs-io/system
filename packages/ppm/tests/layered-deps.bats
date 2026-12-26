#!/usr/bin/env bats
# A dependency on a layered package: a bare name in depends: means every layer of it, resolved as
# `ppm install <name>` resolves it, and a dependency installed and current (every layer) is left
# alone unless -r. ppm's libs and anfs's are sourced from this clone, with $HOME, every XDG dir,
# the sources and the state in the temp dir.
# Run: bats packages/ppm/tests/layered-deps.bats

unset ANFS_JOB ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

teardown() { rm -f "${PPM_MSG_FILE:-}" "${PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_SOURCES_HOME="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml"
  GITSRC_DEFAULT_LIST="$BATS_TEST_TMPDIR/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  # user (the person's) first, then core: user layers over core
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  PPM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/ppm"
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
  MARK="$BATS_TEST_TMPDIR/hooks"

  # core/base: two files and a hook that leaves a mark; user/base replaces one of them whole;
  # core/app depends on base by bare name
  pkg core base
  file core base .config/base/base.env core
  file core base .config/base/rc core
  echo "post_install() { echo base >> \"$MARK\"; }" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  pkg user base
  file user base .config/base/base.env user
  pkg core app
  echo "depends: [base]" >> "$ANFS_SOURCES_HOME/core/anfs/packages/app/package.yml"
  file core app .config/app/rc app
}

pkg() { mkdir -p "$ANFS_SOURCES_HOME/$1/anfs/packages/$2"; echo "version: 0.1.0" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/package.yml"; }
file() { mkdir -p "$(dirname "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3")"; echo "$4" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3"; }
owner() { readlink "$HOME/$1"; }

# Both layers in place: user's base.env, core's rc
both_layers() {
  [[ "$(owner .config/base/base.env)" == *"/user/anfs/packages/base/home/.config/base/base.env" ]]
  [[ "$(owner .config/base/rc)" == *"/core/anfs/packages/base/home/.config/base/rc" ]]
  [ "$(cat "$HOME/.config/base/base.env")" = user ]
  [ -f "$PPM_INSTALLED_DIR/user/base.yml" ]
  [ -f "$PPM_INSTALLED_DIR/core/base.yml" ]
}

@test "dependency list: a bare dependency resolves to every layer, highest first" {
  run cmd_dependency_list core/app
  [ "$status" -eq 0 ]
  collect_repos
  resolve_deps core/app
  [ "${RESOLVE_ORDER[*]}" = "user/base core/base core/app" ]
}

@test "install: a dependency not yet installed gets all its layers" {
  run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"  user/base "*"  core/base "*"  core/app "* ]]
  both_layers
  [[ "$(owner .config/app/rc)" == *"/core/anfs/packages/app/home/.config/app/rc" ]]
}

@test "install: the layered package, then one depending on it by bare name: no conflict, both layers kept" {
  run cmd_install base
  [ "$status" -eq 0 ]
  both_layers
  rm -f "$MARK"
  run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" != *"conflicts"* ]]
  [[ "$output" != *"  core/base "* ]]
  [[ "$output" != *"  user/base "* ]]
  [[ "$output" == *"  core/app "* ]]
  both_layers
  [ ! -e "$MARK" ]
  [[ "$(owner .config/app/rc)" == *"/core/anfs/packages/app/home/.config/app/rc" ]]
}

@test "install: an installed dependency that is outdated is installed again, every layer" {
  cmd_install base >/dev/null
  rm -f "$MARK"
  echo "version: 0.2.0" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/package.yml"
  run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"  user/base "*"  core/base "*"  core/app "* ]]
  [[ "$output" != *"conflicts"* ]]
  both_layers
  [ "$(cat "$MARK")" = base ]
}

@test "install: a dependency with only some layers installed is installed whole" {
  cmd_install core/base >/dev/null
  rm -f "$MARK"
  # core's base.env is linked; the user layer is not installed yet
  [[ "$(owner .config/base/base.env)" == *"/core/anfs/packages/base/"* ]]
  run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"  user/base "*"  core/base "*"  core/app "* ]]
  both_layers
}

@test "install -r: an installed dependency is installed again, every layer, no conflict" {
  cmd_install base >/dev/null
  rm -f "$MARK"
  reinstall=true run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"  user/base "*"  core/base "*"  core/app "* ]]
  [[ "$output" != *"conflicts"* ]]
  both_layers
  [ "$(cat "$MARK")" = base ]
}

@test "install: a package named is installed again even when installed and current" {
  cmd_install base >/dev/null
  rm -f "$MARK"
  run cmd_install base
  [ "$status" -eq 0 ]
  [[ "$output" == *"  user/base "*"  core/base "* ]]
  [ "$(cat "$MARK")" = base ]
  both_layers
}

@test "install -n: an installed and current dependency is not planned" {
  cmd_install base >/dev/null
  dry_run=true run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" != *"Install core/base"* ]]
  [[ "$output" == *"Install core/app"* ]]
}

# A layer installed in an earlier run than the layer above it: the higher one takes over the lower
# one's links of the same path (no -f), and the lower one, installed again, leaves them

core_layer_first() {
  cmd_install core/base >/dev/null
  [[ "$(owner .config/base/base.env)" == *"/core/anfs/packages/base/"* ]]
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/core/base.yml")" = ".config/base/base.env .config/base/rc" ]
}

@test "layers across runs: the user layer by name replaces the core layer's link, no conflict" {
  core_layer_first
  run cmd_install user/base
  [ "$status" -eq 0 ]
  [[ "$output" != *"conflicts"* ]]
  both_layers
  # the file is the user layer's now, not the core layer's
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/core/base.yml")" = ".config/base/rc" ]
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/user/base.yml")" = ".config/base/base.env" ]
}

@test "layers across runs: a bare dependency brings the user layer over the core layer, no -f" {
  core_layer_first
  run cmd_install core/app
  [ "$status" -eq 0 ]
  [[ "$output" != *"conflicts"* ]]
  [[ "$output" == *"  user/base "*"  core/app "* ]]
  both_layers
}

@test "layers across runs: the core layer again leaves the user layer's link (by name, and -n)" {
  core_layer_first
  cmd_install user/base >/dev/null
  dry_run=true run cmd_install core/base
  [ "$status" -eq 0 ]
  [[ "$output" == *"skip"*"~/.config/base/base.env"*"user's layer of it, a higher one"* ]]
  run cmd_install core/base
  [ "$status" -eq 0 ]
  [[ "$output" != *"conflicts"* ]]
  both_layers
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/core/base.yml")" = ".config/base/rc" ]
}

@test "layers across runs: -n plans the takeover as a replace" {
  core_layer_first
  dry_run=true run cmd_install user/base
  [ "$status" -eq 0 ]
  [[ "$output" == *"replace"*"~/.config/base/base.env"*"core's layer of it, a lower one"* ]]
  [[ "$(owner .config/base/base.env)" == *"/core/anfs/packages/base/"* ]]
}

@test "layers across runs: a real file in the way is still a conflict (-f moves it aside)" {
  core_layer_first
  file user base .config/base/user.list user
  echo mine > "$HOME/.config/base/user.list"
  run cmd_install user/base
  [ "$status" -eq 1 ]
  [[ "$output" == *"existing target is in the way (a file): .config/base/user.list"* ]]
  [[ "$output" != *"stowed to a different package"* ]]
  # nothing touched: the core layer's link is still there
  [[ "$(owner .config/base/base.env)" == *"/core/anfs/packages/base/"* ]]
  force=true run cmd_install user/base
  [ "$status" -eq 0 ]
  both_layers
}

@test "layers across runs: removing the user layer takes its file away, as when both came in one run; the core layer again puts its own back" {
  core_layer_first
  cmd_install user/base >/dev/null
  run remover user/base
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/base/base.env" ] && [ ! -L "$HOME/.config/base/base.env" ]
  [[ "$(owner .config/base/rc)" == *"/core/anfs/packages/base/"* ]]
  # the same as after `ppm install base` (one run) then removing user/base
  run cmd_install core/base
  [ "$status" -eq 0 ]
  [[ "$(owner .config/base/base.env)" == *"/core/anfs/packages/base/"* ]]
}

@test "layers in one run, then the user layer removed: its file is gone too (today's rule)" {
  cmd_install base >/dev/null
  remover user/base >/dev/null
  [ ! -e "$HOME/.config/base/base.env" ] && [ ! -L "$HOME/.config/base/base.env" ]
}

# --- what install prints (units/cli/03, 06-ux-review's A) ----------------------------------------

@test "install's output: what is about to happen, a line per package, a summary; a hook's output in the run's log" {
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/anfs-state"
  echo "post_install() { echo base >> \"$MARK\"; echo 'chatter from the hook'; }" \
    > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  run cmd_install core/app
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Installing core/app and 2 dependencies" ]
  [ "${lines[1]}" = "  user/base     installed  0.1.0" ]
  [ "${lines[2]}" = "  core/base     installed  0.1.0" ]
  [ "${lines[3]}" = "  core/app      installed  0.1.0" ]
  [[ "${lines[4]}" == "Installed 3 packages"* ]]
  [ "${#lines[@]}" -eq 5 ]
  [[ "$output" != *"chatter"* ]]
  grep -q 'chatter from the hook' "$ANFS_STATE_HOME"/runs/*.log
  # again, at a new version: updated, from and to
  echo "version: 0.2.0" > "$ANFS_SOURCES_HOME/core/anfs/packages/app/package.yml"
  echo "depends: [base]" >> "$ANFS_SOURCES_HOME/core/anfs/packages/app/package.yml"
  run cmd_install core/app
  [[ "$output" == *"  core/app      updated    0.1.0 → 0.2.0"* ]]
}

@test "install's output: a hook that fails is its package's failed line, its last lines and the log; next: -v" {
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/anfs-state"
  echo "post_install() { echo 'brew: SHA256 mismatch'; return 3; }" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  run cmd_install core/app
  [[ "$output" == *"  core/base     failed     its install hooks exited 3"*"brew: SHA256 mismatch"*"log: "*"/runs/"*".log"* ]]
  [[ "$output" == *"Installed 2 of 3 packages"* ]]
  [[ "$output" == *"next: ppm install -v core/base" ]]
  # any package failed is the run failed (anfs-eokn): pmm apply reads the exit
  [ "$status" -eq 1 ]
  # -v: the hook's output shown, indented (core/base was recorded: it runs again named)
  ANFS_VERBOSE=true run cmd_install core/base
  [[ "$output" == *"                brew: SHA256 mismatch"* ]]
}

@test "a package whose hooks failed is failed in its tracker and ppm list, and the next install does it again (anfs-2y2l)" {
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/anfs-state"
  echo "post_install() { echo 'no systemd user manager' >&2; return 1; }" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  run cmd_install core/app
  [[ "$output" == *"  core/base     failed     its install hooks exited 1"* ]]
  [ "$(yq -r '.failed' "$PPM_INSTALLED_DIR/core/base.yml")" = "its install hooks exited 1" ]
  _list_status core/base
  [ "$PPM_LS_STATUS" = failed ]
  # the next install of what depends on it (base not named): base again, not "left as is"
  echo "post_install() { echo base >> \"$MARK\"; }" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  run cmd_install core/app
  [[ "$output" == *"  core/base     reinstalled"* ]]
  grep -qx base "$MARK"
  [ "$(yq -r '.failed // "none"' "$PPM_INSTALLED_DIR/core/base.yml")" = none ]
  _list_status core/base
  [ "$PPM_LS_STATUS" = installed ]
  # --if-missing (a stack's claim, pcm's depends:) does it again too
  echo "post_install() { return 1; }" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  run cmd_install core/base
  : > "$MARK"
  echo "post_install() { echo base >> \"$MARK\"; }" > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh"
  if_missing=true run cmd_install core/base
  grep -qx base "$MARK"
}

# anfs-d7ro: a layer's link ownership from what is installed (the trackers), not only the sources
# listed in this run: a higher layer whose source is not listed now (a list being converted, an
# explicit source) still owns its link, -f or not

@test "layers: a higher layer installed whose source is not listed now keeps its link under -f" {
  cmd_install base >/dev/null
  both_layers
  printf 'organizations:\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  force=true run cmd_install core/base
  [ "$status" -eq 0 ]
  [[ "$output" != *"conflicts"* ]]
  both_layers
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/user/base.yml")" = ".config/base/base.env" ]
  dry_run=true run cmd_install core/base
  [ "$status" -eq 0 ]
  [[ "$output" == *"skip"*"~/.config/base/base.env"*"user's layer of it"* ]]
}

@test "layers: a link of a layer no longer installed (no tracker) is still another package's: -f removes it" {
  cmd_install base >/dev/null
  printf 'organizations:\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  rm "$PPM_INSTALLED_DIR/user/base.yml"
  run cmd_install core/base
  [ "$status" -eq 1 ]
  [[ "$output" == *"stowed to a different package"* ]]
  force=true run cmd_install core/base
  [ "$status" -eq 0 ]
  [[ "$(owner .config/base/base.env)" == *"/core/anfs/packages/base/"* ]]
}

# --- a layer's link across runs when the lists do not place both layers (anfs-ymo3) --------------

@test "layers: core again keeps a higher installed layer's link its tracker lost, and records it there (anfs-ymo3)" {
  cmd_install base >/dev/null
  both_layers
  # the user layer's tracker without the file (anfs-khyn run 3: neither tracker had anfs.env)
  yq -i '.files = []' "$PPM_INSTALLED_DIR/user/base.yml"
  force=true run cmd_install core/base
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  both_layers
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/user/base.yml")" = ".config/base/base.env" ]
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/core/base.yml")" = ".config/base/rc" ]
  # the same with the user source not listed now
  yq -i '.files = []' "$PPM_INSTALLED_DIR/user/base.yml"
  printf 'organizations:\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  force=true run cmd_install core/base
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  both_layers
  [ "$(yq -r '.files | join(" ")' "$PPM_INSTALLED_DIR/user/base.yml")" = ".config/base/base.env" ]
}
