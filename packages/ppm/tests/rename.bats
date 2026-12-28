#!/usr/bin/env bats
# A package its source renamed (lib/ppm/rename.sh, anfs-mku3m: anfs/anfs is anfs/core,
# anfs/anfs-temp anfs/agents): the old name a stub (meta.renamed, depends on the new one), and
# ppm upgrade's tidy folding an installed old name into the new one, its record and links, no
# hook; then the upgrade proper installs the new one as any newer version. The two ways an
# installed machine arrives: by this ppm (the old tracker as the old ppm left it), or after an
# older ppm upgraded through the stub (the new one installed as its dependency). A layer of the
# old name in another organisation; a formula its tap renamed (formula_renames.json). ppm's libs
# and anfs's are sourced from this clone, with $HOME, every XDG dir, the sources and the state in
# the temp dir; brew is a stub.
# Run: timeout 300 bats packages/ppm/tests/rename.bats </dev/null

load ../../core/tests/not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_VERBOSE ANFS_QUIET _ANFS_RUN_LOG HOMEBREW_NO_AUTO_UPDATE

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
  GITSRC_DEFAULT_LIST="$BATS_TEST_TMPDIR/default.yml"
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  me: {resolve: auto, sources: {anfs: {origin: "file:///x/me.git"}}}\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  ANFS_PPM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$_PPM_INSTALLED_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  CLI_TOOL=ppm
  _PPM_ROOT="$HOME"

  # brew: a stub that logs; --repository is a fake Homebrew whose tap anfs-io/tap renamed anfs
  STUBS="$BATS_TEST_TMPDIR/bin" LOG="$BATS_TEST_TMPDIR/calls.log" BREW_REPO="$BATS_TEST_TMPDIR/brew"
  mkdir -p "$STUBS" "$BREW_REPO/Library/Taps/anfs-io/homebrew-tap"
  : > "$LOG"
  export LOG BREW_REPO
  cat > "$STUBS/brew" <<'STUB'
#!/bin/sh
echo "brew $*" >> "$LOG"
case "$1" in
  --repository) echo "$BREW_REPO" ;;
  outdated) echo '{"formulae":[],"casks":[]}' ;;
esac
exit 0
STUB
  chmod +x "$STUBS/brew"
  export PATH="$STUBS:$PATH"

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/callbacks.sh"
  source "$anfs/link.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$anfs/record.sh"
  source "$anfs/table.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/by.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"
  source "$lib/software.sh"
  source "$lib/upgrade.sh"
  source "$lib/move.sh"
  source "$lib/rename.sh"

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
  brew_is_owner() { return 0; }
  cli_cmd list "Packages" --alias ls --opt "-a --all: Every package" --opt "--meta KEY: meta.KEY" \
    --table "PACKAGE:package STATUS:status VERSION:version LATEST:latest :description :categories[] :by[] :value"
  cli_group software "Software"
  cli_cmd "software list" "Software" --alias ls --opt "--greedy: Greedy" \
    --table "SOFTWARE:software STATUS:status KIND:kind VERSION:version LATEST:latest PACKAGES:packages[] :by_ppm"

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false
  _PPM_CLAIM=manual
  declare -gA CLI_OPT=()
  MARK="$BATS_TEST_TMPDIR/hooks"

  # core/base (what old depends on), core/old (two files, a hook), core/app (depends on old)
  pkg core base 0.1.0
  pkg core old 0.1.0 "depends: [base]"
  file core old .config/old/rc old
  file core old .config/old/more more
  hooks core old
  pkg core app 0.1.0 "depends: [old]"
  run cmd_install core/app
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  : > "$MARK"
}

src() { echo "$_ANFS_SOURCES_DIR/$1/anfs/packages"; }
# pkg <org> <name> <version> [package.yml lines]
pkg() { mkdir -p "$(src "$1")/$2"; printf 'version: %s\n%s\n' "$3" "${4:-}" > "$(src "$1")/$2/package.yml"; }
file() { mkdir -p "$(dirname "$(src "$1")/$2/home/$3")"; printf '%s\n' "$4" > "$(src "$1")/$2/home/$3"; }
hooks() {
  printf 'post_install() { echo "install %s/%s" >> "%s"; }\npost_remove() { echo "remove %s/%s" >> "%s"; }\n' \
    "$1" "$2" "$MARK" "$1" "$2" "$MARK" > "$(src "$1")/$2/install.sh"
}
tracker() { echo "$_PPM_INSTALLED_DIR/$1.yml"; }
by() { yq -r '(.by // []) | sort | join(" ")' "$(tracker "$1")"; }
# The source renames core/<old> to core/<new>: the directory moves (a newer version), and the old
# name is a stub that names the new one and depends on it
rename_src() {
  local org="$1" old="$2" new="$3"
  mv "$(src "$org")/$old" "$(src "$org")/$new"
  sed -i.bak 's/^version: .*/version: 0.2.0/' "$(src "$org")/$new/package.yml" && rm -f "$(src "$org")/$new/package.yml.bak"
  sed -i.bak "s|/$old\"|/$new\"|g" "$(src "$org")/$new/install.sh" 2>/dev/null && rm -f "$(src "$org")/$new/install.sh.bak"
  pkg "$org" "$old" 0.3.0 "depends: [$new]
meta: {renamed: $new}"
}
points() { readlink "$HOME/$1"; }

@test "an installed old name, as an older ppm left it: folded into the new one, every record follows; then upgraded as any newer version" {
  # what else names core/old: a claim, a callback registration, a backup, a stack's record
  printf -- '- {path: .config/x, claimant: me/x, owner: core/old}\n' > "$_PPM_INSTALLED_DIR/claims.yml"
  mkdir -p "$ANFS_STATE_HOME/callbacks" "$ANFS_STATE_HOME/stacks/core" "$ANFS_PPM_STATE_HOME/backup"
  printf 'core/old: old_ppm_changed\ncore/app: app_ppm_changed\n' > "$ANFS_STATE_HOME/callbacks/ppm.yml"
  printf 'core/old\t.config/old/orig\n' > "$ANFS_PPM_STATE_HOME/backup/manifest"
  printf 'stack: core/sys\nresources:\n  - { kind: packages, resource: "core/old", from: "core/sys" }\n  - { kind: skills, resource: "core/old", from: "core/sys" }\n  - { kind: packages, resource: "core/base", from: "core/sys" }\n' \
    > "$ANFS_STATE_HOME/stacks/core/sys.yml"
  anfs_record_claim "$(tracker core/old)" stack:core/sys . manual
  rename_src core old new
  # the old links dangle now: into where the old package was
  [ ! -e "$HOME/.config/old/rc" ] && [ -L "$HOME/.config/old/rc" ]

  run ppm_tidy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"core/old"*"renamed"*"-> core/new: its record, 2 links made again"* ]]
  # the tracker moved, who asks for it kept; whom it asks follows
  [ ! -e "$(tracker core/old)" ] && [ -f "$(tracker core/new)" ]
  [ "$(by core/new)" = "dep:core/app stack:core/sys" ]
  [ "$(by core/base)" = "dep:core/new" ]
  [ "$(yq -r '.version' "$(tracker core/new)")" = 0.1.0 ]
  # claims, callback, backup, stack record
  [ "$(yq -r '.[0].owner' "$_PPM_INSTALLED_DIR/claims.yml")" = core/new ]
  [ "$(yq -r 'keys | join(" ")' "$ANFS_STATE_HOME/callbacks/ppm.yml")" = "core/new core/app" ] ||
    [ "$(yq -r 'keys | sort | join(" ")' "$ANFS_STATE_HOME/callbacks/ppm.yml")" = "core/app core/new" ]
  [ "$(cut -f1 "$ANFS_PPM_STATE_HOME/backup/manifest")" = core/new ]
  [ "$(yq -r '[.resources[] | .kind + ":" + .resource] | join(" ")' "$ANFS_STATE_HOME/stacks/core/sys.yml")" = "packages:core/new skills:core/old packages:core/base" ]
  # the links, into the new package now; no hook ran
  [[ "$(points .config/old/rc)" == *"/core/anfs/packages/new/home/.config/old/rc" ]]
  [ "$(cat "$HOME/.config/old/more")" = more ]
  [ "$(yq -r '.files | sort | join(" ")' "$(tracker core/new)")" = ".config/old/more .config/old/rc" ]
  [ ! -s "$MARK" ]
  # again: nothing to do
  run ppm_tidy
  [ "$status" -eq 0 ] && [[ "$output" != *renamed* ]]

  # the upgrade: core/new is a newer version, installed as any (its hook runs); the stub never is
  run cmd_upgrade
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(yq -r '.version' "$(tracker core/new)")" = 0.2.0 ]
  grep -qx "install core/new" "$MARK"
  [ ! -e "$(tracker core/old)" ]
  [ "$(by core/new)" = "dep:core/app stack:core/sys" ]
}

@test "after an older ppm upgraded through the stub (the new one its dependency): the stub's record merges into the new one's" {
  rename_src core old new
  # what an older ppm leaves: core/new installed as the stub's dependency, its links over the old
  # ones; the stub's tracker, with no files, still asked for by the person and core/app
  run cmd_install core/old
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(by core/new)" = "dep:core/old" ]
  [[ "$(points .config/old/rc)" == *"/packages/new/home/.config/old/rc" ]]
  : > "$MARK"

  # called, not run: under set -e, as ppm runs it (no links to make again is no failure)
  ppm_tidy > "$BATS_TEST_TMPDIR/out" 2>&1
  output=$(cat "$BATS_TEST_TMPDIR/out")
  [[ "$output" == *"core/old"*"renamed"*"-> core/new: its record (merged into the one installed)"* ]]
  [ ! -e "$(tracker core/old)" ]
  # the stub's own claim on it gone; the person's and core/app's kept
  [ "$(by core/new)" = "dep:core/app manual" ]
  [ "$(by core/base)" = "dep:core/new" ]
  [ "$(yq -r '.files | sort | join(" ")' "$(tracker core/new)")" = ".config/old/more .config/old/rc" ]
  [[ "$(points .config/old/rc)" == *"/packages/new/home/.config/old/rc" ]]
  [ ! -s "$MARK" ]
}

@test "a layer of the old name in another organisation: named until its source renames it, then folded the same way" {
  pkg me old 0.1.0
  file me old .config/old/mine mine
  run cmd_install me/old
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  rename_src core old new
  run ppm_tidy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"me/old"*"waits"*"a layer of old, which is new now: rename it in its source"*"mv packages/old packages/new"*"then ppm upgrade"* ]]
  [ -f "$(tracker me/old)" ] && [[ "$(points .config/old/mine)" == *"/me/anfs/packages/old/home/"* ]]
  # its source renames it: gone by its old name, the name renamed: folded
  mv "$(src me)/old" "$(src me)/new"
  run ppm_tidy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"me/old"*"renamed"*"-> me/new: its record, 1 link made again"* ]]
  [ ! -e "$(tracker me/old)" ] && [ -f "$(tracker me/new)" ]
  [[ "$(points .config/old/mine)" == *"/me/anfs/packages/new/home/.config/old/mine" ]]
}

@test "a higher source's stub (the person's own rename): another organisation's package of the old name is never named, nor folded" {
  # me (the higher) renames its x to x-conf; core's x, a lower package of the same name, is core's
  pkg core x 0.1.0
  run cmd_install core/x
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  pkg me x-conf 0.1.0
  pkg me x 0.2.0 "depends: [x-conf]
meta: {renamed: x-conf}"
  run ppm_tidy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"core/x"* ]]
  [ -f "$(tracker core/x)" ] && [ ! -e "$(tracker core/x-conf)" ]
}

@test "a link the person repointed is left, said, and is no file of the new one" {
  rename_src core old new
  rm "$HOME/.config/old/more" && echo mine > "$HOME/.config/old/more"
  run ppm_tidy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"-> core/new: its record, 1 link made again; left (not its links): ~/.config/old/more"* ]]
  [ "$(cat "$HOME/.config/old/more")" = mine ]
  [ "$(yq -r '.files | join(" ")' "$(tracker core/new)")" = ".config/old/rc" ]
}

@test "a formula its tap renamed (formula_renames.json), in what the trackers say ppm installed: renamed, said" {
  echo '{"anfs": "anfs-agents", "old": "mid", "mid": "newest"}' > "$BREW_REPO/Library/Taps/anfs-io/homebrew-tap/formula_renames.json"
  yq -i '.installed_deps.brew = ["anfs-io/tap/anfs", "gum", "anfs-io/tap/old", "acme/tap/anfs"]' "$(tracker core/old)"
  yq -i '.installed_deps.brew = ["anfs-io/tap/anfs"]' "$(tracker core/app)"
  run ppm_tidy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"anfs-io/tap/anfs"*"renamed"*"-> anfs-io/tap/anfs-agents (its tap renamed it), in 2 trackers"* ]]
  [[ "$output" == *"anfs-io/tap/old"*"renamed"*"-> anfs-io/tap/newest (its tap renamed it), in 1 tracker"* ]]
  [ "$(yq -r '.installed_deps.brew | join(" ")' "$(tracker core/old)")" = "anfs-io/tap/anfs-agents gum anfs-io/tap/newest acme/tap/anfs" ]
  [ "$(yq -r '.installed_deps.brew | join(" ")' "$(tracker core/app)")" = "anfs-io/tap/anfs-agents" ]
  # no tap file, or no brew: nothing
  rm "$BREW_REPO/Library/Taps/anfs-io/homebrew-tap/formula_renames.json"
  yq -i '.installed_deps.brew = ["anfs-io/tap/anfs"]' "$(tracker core/app)"
  run ppm_tidy
  [ "$status" -eq 0 ] && [[ "$output" != *renamed* ]]
}

@test "kernel's stubs: anfs/anfs names anfs/core, anfs/anfs-temp anfs/agents, each depends on it alone and has nothing to link" {
  local k="$BATS_TEST_DIRNAME/../../.."
  [ "$(yq -r '.meta.renamed + " " + (.depends | join(","))' "$k/packages/anfs/package.yml")" = "core core" ]
  [ "$(yq -r '.meta.renamed + " " + (.depends | join(","))' "$k/packages/anfs-temp/package.yml")" = "agents agents" ]
  [ ! -e "$k/packages/anfs/home" ] && [ ! -e "$k/packages/anfs/install.sh" ]
  [ ! -e "$k/packages/anfs-temp/home" ] && [ ! -e "$k/packages/anfs-temp/install.sh" ]
  [ -d "$k/packages/core/home" ] && [ -f "$k/packages/agents/install.sh" ]
}
