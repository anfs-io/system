#!/usr/bin/env bats
# ppm and a package.yml's links:, files: and platforms: (lib/anfs/manifest.sh): directory links,
# per-platform paths, links out of the tree, copies, what mise installs, and the refusals. ppm's
# libs and anfs's are sourced from this clone, with $HOME, the sources and the state in the temp
# dir; platform, brew and mise are stubs.
# Run: bats packages/ppm/tests/manifest.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

teardown() { rm -f "${_PPM_MSG_FILE:-}" "${_PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  _ANFS_SOURCES_DIR="$HOME/.local/share/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml"
  GITSRC_DEFAULT_LIST="$BATS_TEST_TMPDIR/default.yml"
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  stack: {resolve: auto, sources: {anfs: {origin: "file:///x/stack.git"}}}\n' > "$GITSRC_LIST"
  ANFS_PPM_STATE_HOME="$HOME/.local/state/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$HOME/.local/state/anfs"
  mkdir -p "$_PPM_INSTALLED_DIR"
  export ANFS_LOG=off
  CLI_TOOL=ppm

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/callbacks.sh"
  source "$anfs/platform.sh"
  source "$anfs/link.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$lib/core.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  # no pull, no Homebrew, no real mise: mise's calls are logged
  update_ppm_if_needed() { :; }
  update_brew_if_needed() { :; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }
  MISELOG="$BATS_TEST_TMPDIR/mise.log"
  mise() { echo "$*" >> "$MISELOG"; }
  PLATFORM=macos
  platform() { echo "$PLATFORM"; }

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false
}

pkg() {
  local d="$_ANFS_SOURCES_DIR/$1/anfs/packages/$2"
  mkdir -p "$d"
  shift 2
  { echo "version: 0.1.0"; printf '%s\n' "$@"; } > "$d/package.yml"
}
file() { mkdir -p "$(dirname "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3")"; printf '%s\n' "$4" > "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3"; }
tracker() { cat "$_PPM_INSTALLED_DIR/$1.yml"; }
tracker_files() { yq -r '.files[]' "$_PPM_INSTALLED_DIR/$1.yml"; }
src_of() { echo "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3"; }

# --- directory links -------------------------------------------------------------------------

@test "a directory link: one link, one tracker entry; a file added upstream is there with no reinstall" {
  pkg stack lib "links: [.local/lib/x/]"
  file stack lib .local/lib/x/a.sh a
  file stack lib .local/bin/x x
  run cmd_install stack/lib
  [ "$status" -eq 0 ]
  [ -L "$HOME/.local/lib/x" ]
  [ "$(readlink "$HOME/.local/lib/x")" = ../../.local/share/anfs/sources/stack/anfs/packages/lib/home/.local/lib/x ]
  [ -L "$HOME/.local/bin/x" ]
  [ "$(tracker_files stack/lib | LC_ALL=C sort | tr '\n' ' ')" = ".local/bin/x .local/lib/x " ]
  file stack lib .local/lib/x/new.sh new
  [ "$(cat "$HOME/.local/lib/x/new.sh")" = new ]
  run cmd_install stack/lib
  [ "$status" -eq 0 ]
  dry_run=true run cmd_install stack/lib
  [[ "$output" == *"keep      ~/.local/lib/x"* ]]
}

@test "another package's file inside a directory link is a conflict, either order, and -f does not clear it" {
  pkg stack lib "links: [.local/lib/x/]"
  file stack lib .local/lib/x/a.sh a
  pkg stack other
  file stack other .local/lib/x/y.sh y
  cmd_install stack/lib >/dev/null
  run cmd_install stack/other
  [ "$status" -eq 1 ]
  [[ "$output" == *"inside a directory link: .local/lib/x -> stack/packages/lib/home/.local/lib/x: .local/lib/x/y.sh"* ]]
  force=true run cmd_install stack/other
  [ "$status" -eq 1 ]
  [ ! -e "$(src_of stack lib .local/lib/x/y.sh)" ]
  [ -L "$HOME/.local/lib/x" ]

  # the other order: the directory holds another package's links
  remover stack/lib >/dev/null
  [ ! -e "$HOME/.local/lib/x" ]
  cmd_install stack/other >/dev/null
  [ -L "$HOME/.local/lib/x/y.sh" ]
  run cmd_install stack/lib
  [ "$status" -eq 1 ]
  [[ "$output" == *"a directory, with links into another package: stack/packages/other/home/.local/lib/x/y.sh"* ]]
  force=true run cmd_install stack/lib
  [ "$status" -eq 1 ]
  [ -L "$HOME/.local/lib/x/y.sh" ] && [ ! -e "$ANFS_PPM_STATE_HOME/backup" ]
}

@test "the per-file directory of an older install: -f moves it aside, then one link" {
  pkg stack lib "links: [.local/lib/x/]"
  file stack lib .local/lib/x/a.sh a
  mkdir -p "$HOME/.local/lib/x"
  ln -s ../../../.local/share/anfs/sources/stack/anfs/packages/lib/home/.local/lib/x/a.sh "$HOME/.local/lib/x/a.sh"
  run cmd_install stack/lib
  [ "$status" -eq 1 ]
  [[ "$output" == *"existing target is in the way (a directory): .local/lib/x"* ]]
  force=true run cmd_install stack/lib
  [ "$status" -eq 0 ]
  [ -L "$HOME/.local/lib/x" ]
  [ -L "$ANFS_PPM_STATE_HOME/backup/files/.local/lib/x/a.sh" ]
}

@test "ppm file protect and claim refuse a path inside a directory link" {
  pkg stack lib "links: [.local/lib/x/]"
  file stack lib .local/lib/x/a.sh a
  cmd_install stack/lib >/dev/null
  run cmd_file protect "$HOME/.local/lib/x/a.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"~/.local/lib/x/a.sh is inside stack/lib's directory link ~/.local/lib/x"* ]]
  run cmd_file add user/mine "$HOME/.local/lib/x/a.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"inside stack/lib's directory link"* ]]
  [ "$(cat "$(src_of stack lib .local/lib/x/a.sh)")" = a ]
}

@test "remove takes the one link, with the tracker or without it" {
  pkg stack lib "links: [.local/lib/x/]"
  file stack lib .local/lib/x/a.sh a
  cmd_install stack/lib >/dev/null
  remover stack/lib >/dev/null
  [ ! -e "$HOME/.local/lib/x" ] && [ ! -L "$HOME/.local/lib/x" ]
  [ -f "$(src_of stack lib .local/lib/x/a.sh)" ]
  cmd_install stack/lib >/dev/null
  rm "$_PPM_INSTALLED_DIR/stack/lib.yml"
  unstow_package "$_ANFS_SOURCES_DIR/stack/anfs/packages/lib"
  [ ! -L "$HOME/.local/lib/x" ]
}

# --- platforms ---------------------------------------------------------------------------------

op_pkg() {
  pkg stack acme "links:" \
    "  - {path: .ssh/config.d/99-op.conf, platforms: [macos]}" \
    "  - {path: .config/mise/conf.d/op.toml, platforms: [linux]}" \
    "  - {path: docs, platforms: [linux]}"
  file stack acme .ssh/config.d/99-op.conf "Include x"
  file stack acme .config/mise/conf.d/op.toml $'[tools]\n"aqua:acme/cli" = "latest"'
  file stack acme docs/a.md a
  file stack acme docs/sub/b.md b
  file stack acme .local/bin/widget widget
}

@test "platform entries: macOS links the macos file, not the linux ones; -n says off; no mise install" {
  op_pkg
  dry_run=true run cmd_install stack/acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"link      ~/.ssh/config.d/99-op.conf"* ]]
  [[ "$output" == *"off       ~/.config/mise/conf.d/op.toml  (linux)"* ]]
  [[ "$output" == *"off       ~/docs  (linux)"* ]]
  run cmd_install stack/acme
  [ "$status" -eq 0 ]
  [ -L "$HOME/.ssh/config.d/99-op.conf" ] && [ -L "$HOME/.local/bin/widget" ]
  [ ! -e "$HOME/.config/mise/conf.d/op.toml" ] && [ ! -e "$HOME/docs" ]
  [ ! -e "$MISELOG" ]
}

@test "platform entries: Debian and Fedora link the linux ones (a directory per file) and mise installs" {
  op_pkg
  PLATFORM=debian
  run cmd_install stack/acme
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.ssh/config.d/99-op.conf" ]
  [ -L "$HOME/.config/mise/conf.d/op.toml" ]
  [ -d "$HOME/docs/sub" ] && [ ! -L "$HOME/docs" ] && [ -L "$HOME/docs/sub/b.md" ]
  [ "$(cat "$MISELOG")" = "install aqua:acme/cli" ]
  remover stack/acme >/dev/null
  rm -f "$MISELOG"
  PLATFORM=fedora
  cmd_install stack/acme >/dev/null
  [ -L "$HOME/.config/mise/conf.d/op.toml" ]
  [ "$(cat "$MISELOG")" = "install aqua:acme/cli" ]
}

@test "mise: a higher layer's toml replacing a lower one's: only the higher one's tools" {
  pkg user tool
  pkg stack tool
  file user tool .config/mise/conf.d/tool.toml $'[tools]\nmine = "1"'
  file stack tool .config/mise/conf.d/tool.toml $'[tools]\ntheirs = "1"'
  file stack tool .config/mise/conf.d/extra.toml $'[tools]\nextra = "1"'
  run cmd_install tool
  [ "$status" -eq 0 ]
  [ "$(cat "$MISELOG")" = "install mine extra" ]
}

@test "mise absent (anfs-k61py: core needs none): the package's links are made, its tools named, how to get mise said" {
  pkg stack tool
  file stack tool .config/mise/conf.d/tool.toml $'[tools]\nsome = "1"'
  unset -f mise
  local bin="$BATS_TEST_TMPDIR/nomise" t
  mkdir -p "$bin"
  for t in bash yq git jq; do ! command -v "$t" >/dev/null || ln -sf "$(command -v "$t")" "$bin/$t"; done
  PATH="$bin:/usr/bin:/bin" run cmd_install tool
  [ -L "$HOME/.config/mise/conf.d/tool.toml" ]
  [[ "$output" == *"mise is not installed, so these tools were not: some"* ]]
  [[ "$output" == *"ppm install mise"* ]]
  [ ! -e "$MISELOG" ]
}

@test "a macos/ directory beside home/ is never linked, and PPM_GROUP_ID changes nothing; no warning" {
  pkg stack host
  file stack host .hostrc h
  mkdir -p "$_ANFS_SOURCES_DIR/stack/anfs/packages/host/macos/.config"
  echo old > "$_ANFS_SOURCES_DIR/stack/anfs/packages/host/macos/.config/old"
  PPM_GROUP_ID=macos run cmd_install stack/host
  [ "$status" -eq 0 ]
  [[ "$output" != *"macos/"* && "$output" != *arning* ]]
  [ -L "$HOME/.hostrc" ] && [ ! -e "$HOME/.config/old" ]
  [ "$(tracker_files stack/host)" = .hostrc ]
}

# --- links out of the tree ---------------------------------------------------------------------

@test "src: a link out of the tree, relative, in the tracker's links; removed only while it points at src" {
  # canonical: a src reached through a link (macOS's /var) is linked as given, absolute
  local vault
  vault="$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/outside/apex"
  mkdir -p "$vault"
  pkg user gadget "links: [{src: '$vault', dest: vaults/apex, platforms: [macos]}]"
  run cmd_install user/gadget
  [ "$status" -eq 0 ]
  [ -L "$HOME/vaults/apex" ] && [[ "$(readlink "$HOME/vaults/apex")" == ../* ]]
  [ "$(cd -P "$HOME/vaults/apex" && pwd -P)" = "$(cd -P "$vault" && pwd -P)" ]
  [ "$(yq -r '.links[0].dest + " " + .links[0].src' "$_PPM_INSTALLED_DIR/user/gadget.yml")" = "vaults/apex $vault" ]
  dry_run=true run cmd_install user/gadget
  [[ "$output" == *"keep      ~/vaults/apex  (-> $vault)"* ]]
  remover user/gadget >/dev/null
  [ ! -L "$HOME/vaults/apex" ] && [ -d "$vault" ]

  # repointed by the user: left
  cmd_install user/gadget >/dev/null
  rm "$HOME/vaults/apex"; ln -s "$BATS_TEST_TMPDIR" "$HOME/vaults/apex"
  remover user/gadget >/dev/null
  [ -L "$HOME/vaults/apex" ]
}

@test "src: anfs/core's link to the git hook runner's fixed place (paths.sh's _ANFS_GIT_HOOKS), from its own package.yml" {
  local core="$BATS_TEST_DIRNAME/../../core/package.yml" entry
  export _ANFS_LIB_INSTALLED
  _ANFS_LIB_INSTALLED=$(cd -P "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd -P)
  entry=$(yq -o json -I0 '[.links[] | select(has("src"))]' "$core")
  pkg user coreish "links: $entry"
  run cmd_install user/coreish
  [ "$status" -eq 0 ]
  [ -L "$HOME/.local/lib/anfs-git-hooks" ]
  [ "$(cd -P "$HOME/.local/lib/anfs-git-hooks" && pwd -P)" = "$_ANFS_LIB_INSTALLED/git-hooks" ]
  [ -x "$HOME/.local/lib/anfs-git-hooks/run" ]
  # the path a repo's core.hooksPath names is that link (paths.sh)
  [ "$(HOME="$HOME" bash -c 'source "$1/paths.sh" >/dev/null 2>&1; echo "$_ANFS_GIT_HOOKS"' _ "$_ANFS_LIB_INSTALLED")" = "$HOME/.local/lib/anfs-git-hooks" ]
}

# A Homebrew-like install: <prefix>/lib/anfs a link into the versioned keg, as brew makes it
_brew_keg() {
  local prefix="$1" v="$2"
  mkdir -p "$prefix/Cellar/anfs-core/$v/lib/anfs/git-hooks" "$prefix/lib"
  printf '#!/bin/sh\n' > "$prefix/Cellar/anfs-core/$v/lib/anfs/git-hooks/run"
  chmod +x "$prefix/Cellar/anfs-core/$v/lib/anfs/git-hooks/run"
  rm -f "$prefix/lib/anfs"
  ln -s "../Cellar/anfs-core/$v/lib/anfs" "$prefix/lib/anfs"
}

@test "src: a link through brew's prefix names the prefix, so an upgrade keeps it (report 7c7e22a7)" {
  local core="$BATS_TEST_DIRNAME/../../core/package.yml" prefix entry
  prefix="$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/linuxbrew"
  _brew_keg "$prefix" 0.51.0
  export _ANFS_LIB_INSTALLED="$prefix/lib/anfs"
  entry=$(yq -o json -I0 '[.links[] | select(has("src"))]' "$core")
  pkg user coreish "links: $entry"
  pkg user tool "depends: [coreish]"
  file user tool .toolrc t
  run cmd_install user/tool
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # the declared path, not the keg it resolved to that day
  [ "$(readlink "$HOME/.local/lib/anfs-git-hooks")" = "$prefix/lib/anfs/git-hooks" ]
  # brew upgrade: the new keg linked, the old one cleaned up
  _brew_keg "$prefix" 0.52.0
  rm -rf "$prefix/Cellar/anfs-core/0.51.0"
  dry_run=true run cmd_install user/coreish
  [[ "$output" == *"keep      ~/.local/lib/anfs-git-hooks  (-> $prefix/lib/anfs/git-hooks)"* ]] || { echo "$output"; false; }
  reinstall=true run cmd_install user/tool
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cd -P "$HOME/.local/lib/anfs-git-hooks" && pwd -P)" = "$prefix/Cellar/anfs-core/0.52.0/lib/anfs/git-hooks" ]
  [ -L "$HOME/.toolrc" ]
}

@test "src: core's own link left at another install of anfs (its keg gone, or a checkout) is taken over, no -f (report 7c7e22a7)" {
  local core="$BATS_TEST_DIRNAME/../../core/package.yml" prefix entry
  prefix="$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/linuxbrew"
  _brew_keg "$prefix" 0.51.0
  export _ANFS_LIB_INSTALLED="$prefix/lib/anfs"
  entry=$(yq -o json -I0 '[.links[] | select(has("src"))]' "$core")
  pkg user coreish "links: $entry"
  pkg user tool "depends: [coreish]"
  file user tool .toolrc t
  cmd_install user/tool >/dev/null
  # what an earlier release left: the link to the keg itself, and its keg cleaned up since
  mkdir -p "$HOME/.local/lib"
  rm -f "$HOME/.local/lib/anfs-git-hooks"
  ln -s "$prefix/Cellar/anfs-core/0.50.0/lib/anfs/git-hooks" "$HOME/.local/lib/anfs-git-hooks"
  dry_run=true run cmd_install user/coreish
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"relink    ~/.local/lib/anfs-git-hooks  (-> $prefix/lib/anfs/git-hooks; ppm's link to $prefix/Cellar/anfs-core/0.50.0/lib/anfs/git-hooks, which is gone)"* ]] || { echo "$output"; false; }
  reinstall=true run cmd_install user/tool
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(readlink "$HOME/.local/lib/anfs-git-hooks")" = "$prefix/lib/anfs/git-hooks" ]
  [ -L "$HOME/.toolrc" ]

  # a live link to another install's runner (a source checkout's), that this package's tracker holds
  local checkout="$BATS_TEST_TMPDIR/checkout/distro/lib/anfs"
  mkdir -p "$checkout/git-hooks"
  export _ANFS_LIB_INSTALLED="$checkout"
  cmd_install user/coreish >/dev/null
  [ "$(cd -P "$HOME/.local/lib/anfs-git-hooks" && pwd -P)" = "$(cd -P "$checkout/git-hooks" && pwd -P)" ]
  export _ANFS_LIB_INSTALLED="$prefix/lib/anfs"
  run cmd_install user/coreish
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(readlink "$HOME/.local/lib/anfs-git-hooks")" = "$prefix/lib/anfs/git-hooks" ]
}

@test "src: a link an earlier release pinned to today's keg is relinked to brew's prefix before an upgrade breaks it (report 7c7e22a7)" {
  local core="$BATS_TEST_DIRNAME/../../core/package.yml" prefix entry
  prefix="$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/linuxbrew"
  _brew_keg "$prefix" 0.52.0
  export _ANFS_LIB_INSTALLED="$prefix/lib/anfs"
  entry=$(yq -o json -I0 '[.links[] | select(has("src"))]' "$core")
  pkg user coreish "links: $entry"
  cmd_install user/coreish >/dev/null
  rm -f "$HOME/.local/lib/anfs-git-hooks"
  ln -s "$prefix/Cellar/anfs-core/0.52.0/lib/anfs/git-hooks" "$HOME/.local/lib/anfs-git-hooks"
  dry_run=true run cmd_install user/coreish
  [[ "$output" == *"relink    ~/.local/lib/anfs-git-hooks  (-> $prefix/lib/anfs/git-hooks; was a link to $prefix/Cellar/anfs-core/0.52.0/lib/anfs/git-hooks)"* ]] || { echo "$output"; false; }
  [ "$(readlink "$HOME/.local/lib/anfs-git-hooks")" = "$prefix/Cellar/anfs-core/0.52.0/lib/anfs/git-hooks" ]
  run cmd_install user/coreish
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(readlink "$HOME/.local/lib/anfs-git-hooks")" = "$prefix/lib/anfs/git-hooks" ]
}

@test "src: a live link of no package's in the way stops the run, says what is not installed, and -r leaves the asked package linked (report 7c7e22a7)" {
  local core="$BATS_TEST_DIRNAME/../../core/package.yml" prefix entry
  prefix="$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)/linuxbrew"
  _brew_keg "$prefix" 0.52.0
  export _ANFS_LIB_INSTALLED="$prefix/lib/anfs"
  entry=$(yq -o json -I0 '[.links[] | select(has("src"))]' "$core")
  pkg user coreish "links: $entry"
  pkg user tool "depends: [coreish]"
  file user tool .toolrc t
  cmd_install user/tool >/dev/null
  # the person's own link there, which no tracker holds
  yq -i '.links = []' "$_PPM_INSTALLED_DIR/user/coreish.yml"
  rm -f "$HOME/.local/lib/anfs-git-hooks"
  mkdir -p "$BATS_TEST_TMPDIR/mine"
  ln -s "$BATS_TEST_TMPDIR/mine" "$HOME/.local/lib/anfs-git-hooks"
  reinstall=true run cmd_install user/tool
  [ "$status" -eq 1 ]
  [[ "$output" == *"existing target is in the way (wrong; a link to $prefix/lib/anfs/git-hooks goes there): .local/lib/anfs-git-hooks"* ]] || { echo "$output"; false; }
  [[ "$output" == *"Not installed: user/coreish user/tool"* ]] || { echo "$output"; false; }
  # -r took nothing of the asked package's away before the run stopped
  [ -L "$HOME/.toolrc" ]
  [ "$(readlink "$HOME/.local/lib/anfs-git-hooks")" = "$BATS_TEST_TMPDIR/mine" ]
}

@test "src: a missing src is said and not made; on another platform it is off" {
  pkg user gadget "links: [{src: '$BATS_TEST_TMPDIR/nowhere', dest: vaults/apex}]"
  run cmd_install user/gadget
  [ "$status" -eq 0 ]
  [[ "$output" == *"missing src ~/vaults/apex -> $BATS_TEST_TMPDIR/nowhere (not linked)"* ]]
  [ ! -e "$HOME/vaults/apex" ] && [ ! -L "$HOME/vaults/apex" ]
  pkg user gadget "links: [{src: '$BATS_TEST_TMPDIR/nowhere', dest: vaults/apex, platforms: [linux]}]"
  dry_run=true run cmd_install user/gadget
  [[ "$output" == *"off       ~/vaults/apex  (linux)"* ]]
}

@test "src: an entry with an unset variable (or a relative src) is invalid and skipped; the good one is linked" {
  local vault="$BATS_TEST_TMPDIR/outside/apex"
  mkdir -p "$vault"
  unset PPM_T_UNSET
  pkg user gadget "links: [{src: \$PPM_T_UNSET/x, dest: bad}, {src: ../rel, dest: rel}, {src: '$vault', dest: good}]"
  file user gadget .obsrc o
  dry_run=true run cmd_install user/gadget
  [ "$status" -eq 0 ]
  [[ "$output" == *'invalid   ~/bad  ($PPM_T_UNSET is not set (src: $PPM_T_UNSET/x); skipped)'* ]]
  [[ "$output" == *"invalid   ~/rel  (a src: here is absolute"* ]]
  [[ "$output" == *"link      ~/good  (-> $vault)"* ]]
  run cmd_install user/gadget
  [ "$status" -eq 0 ]
  [[ "$output" == *"[user/gadget] ERROR: invalid link ~/bad, skipped: \$PPM_T_UNSET is not set"* ]]
  [ -L "$HOME/good" ] && [ -L "$HOME/.obsrc" ] && [ ! -e "$HOME/bad" ] && [ ! -L "$HOME/bad" ]
  [ "$(yq -r '.links[].dest' "$_PPM_INSTALLED_DIR/user/gadget.yml")" = good ]
  run cmd_show user/gadget
  [[ "$output" == *"  - ~/bad: invalid, skipped"* ]]
}

# --- files: ------------------------------------------------------------------------------------

@test "files: copied once; edited: left, -n says differs; deleted: copied again; remove leaves it" {
  pkg stack conf "files: [.config/conf/defaults.conf]"
  file stack conf .config/conf/defaults.conf defaults
  file stack conf .confrc rc
  cmd_install stack/conf >/dev/null
  [ -f "$HOME/.config/conf/defaults.conf" ] && [ ! -L "$HOME/.config/conf/defaults.conf" ]
  [ "$(tracker_files stack/conf)" = .confrc ]
  echo mine > "$HOME/.config/conf/defaults.conf"
  cmd_install stack/conf >/dev/null
  [ "$(cat "$HOME/.config/conf/defaults.conf")" = mine ]
  dry_run=true run cmd_install stack/conf
  [[ "$output" == *"differs   ~/.config/conf/defaults.conf  (yours; left as is)"* ]]
  rm "$HOME/.config/conf/defaults.conf"
  dry_run=true run cmd_install stack/conf
  [[ "$output" == *"copy      ~/.config/conf/defaults.conf"* ]]
  cmd_install stack/conf >/dev/null
  [ "$(cat "$HOME/.config/conf/defaults.conf")" = defaults ]
  remover stack/conf >/dev/null
  [ "$(cat "$HOME/.config/conf/defaults.conf")" = defaults ] && [ ! -e "$HOME/.confrc" ]
}

@test "files: in the way stops the install in the same block as the links' conflicts; -f moves it aside and copies" {
  pkg stack conf "files: [.config/conf/defaults.conf]"
  file stack conf .config/conf/defaults.conf defaults
  file stack conf .confrc rc
  mkdir -p "$HOME/.config/conf/defaults.conf"
  echo mine > "$HOME/.confrc"
  run cmd_install stack/conf
  [ "$status" -eq 1 ]
  [[ "$output" == *"WARNING! stowing stack/conf would cause conflicts:"*"(a file): .confrc"*"(a directory): .config/conf/defaults.conf"*"All operations aborted."* ]]
  [ ! -L "$HOME/.confrc" ]
  force=true run cmd_install stack/conf
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.config/conf/defaults.conf")" = defaults ]
  [ -d "$ANFS_PPM_STATE_HOME/backup/files/.config/conf/defaults.conf" ]
}

@test "files: a protected path is skipped" {
  pkg stack conf "files: [.config/conf/defaults.conf]"
  file stack conf .config/conf/defaults.conf defaults
  _protected_add .config/conf/defaults.conf
  _reset_skip_file
  run cmd_install stack/conf
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/conf/defaults.conf" ]
}

# --- validation --------------------------------------------------------------------------------

@test "an invalid links: stops that package's install with every error; the others in the run install" {
  pkg stack bad "links: [.badrc, {path: nowhere, platforms: [beos]}]"
  file stack bad .badrc b
  pkg stack good "depends: [bad]"
  file stack good .goodrc g
  run cmd_install stack/good
  # the others install; the run failed (anfs-eokn)
  [ "$status" -eq 1 ]
  # its line says it failed; the errors are its note, after the summary (06's A8)
  [[ "$output" == *"  stack/bad "*"failed     invalid package.yml"* ]]
  [[ "$output" == *"note stack/bad: ERROR: invalid package.yml, not installed:"* ]]
  [[ "$output" == *"says nothing the default does not: .badrc"* ]]
  [[ "$output" == *"unknown platform (beos)"* ]]
  [ ! -e "$HOME/.badrc" ] && [ ! -e "$_PPM_INSTALLED_DIR/stack/bad.yml" ]
  [ -L "$HOME/.goodrc" ]
  dry_run=true run cmd_install stack/bad
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid package.yml: not installed"* ]]
}

@test "ppm show: the entries, their platforms and state" {
  op_pkg
  cmd_install stack/acme >/dev/null
  run cmd_show stack/acme
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\n\nPlaced:\n  - link  ~/.ssh/config.d/99-op.conf  [macos]  (ok)\n'* ]]
  [[ "$output" == *$'\n  - link  ~/.config/mise/conf.d/op.toml  [linux]  (off here)\n'* ]]
}
