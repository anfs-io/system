#!/usr/bin/env bats
# ppm move (lib/ppm/move.sh over lib/anfs/move.sh): an installed package moves to another source;
# its links, tracker, claims, callback registration and backup entries follow it, and no hook
# runs. ppm's libs and anfs's are sourced from this clone; the sources are git repositories made
# here, with $HOME and the state in the temp dir.
# Run: bats packages/ppm/tests/move.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

teardown() { rm -f "${_PPM_MSG_FILE:-}" "${_PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  _ANFS_SOURCES_DIR="$HOME/.local/share/anfs/sources"
  GITSRC_LIST="$T/machine.yml" GITSRC_DEFAULT_LIST=""
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR" GITSRC_LINK_LOCAL=false
  printf 'organizations:\n' > "$GITSRC_LIST"
  ANFS_PPM_STATE_HOME="$HOME/.local/state/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  _ANFS_CORE_DIR="$_ANFS_SOURCES_DIR/anfs/kernel"
  PPM_REPO_DIR="$_ANFS_CORE_DIR"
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
  source "$anfs/link.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$anfs/repo.sh"
  source "$anfs/move.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"
  source "$lib/move.sh"
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
  force=false dry_run=false
  S="$_ANFS_SOURCES_DIR"
  MARK="$T/hooks"
  OUT="$T/outside"
  mkdir -p "$OUT"
}

# Organisations <label>..., highest priority first: each its default source, a git repository at
# sources/<label>/anfs with one commit
src() {
  local a
  for a in "$@"; do
    git init -q -b main "$S/$a/anfs"
    git -C "$S/$a/anfs" commit -q --allow-empty -m "init $a"
    printf '  %s: {resolve: auto, sources: {anfs: {origin: "file:///x/%s.git"}}}\n' "$a" "$a" >> "$GITSRC_LIST"
  done
}
put() { mkdir -p "$(dirname "$S/$1/anfs/$2")"; printf '%s\n' "${3:-$2}" > "$S/$1/anfs/$2"; }
commit() { git -C "$S/$1/anfs" add -A && git -C "$S/$1/anfs" commit -q -m "${2:-c}"; }

# a/tool: a file, a directory link, a link out of the tree, and hooks that leave a mark
tool() {
  src a b c
  mkdir -p "$S/a/anfs/packages/tool"
  cat > "$S/a/anfs/packages/tool/package.yml" <<EOF
version: 0.1.0
links:
  - .local/lib/tool/
  - {src: $OUT, dest: .outside}
EOF
  put a packages/tool/home/.toolrc rc
  put a packages/tool/home/.local/lib/tool/lib.sh lib
  cat > "$S/a/anfs/packages/tool/install.sh" <<EOF
pre_install() { echo pre_install >> "$MARK"; }
post_install() { echo post_install >> "$MARK"; }
pre_remove() { echo pre_remove >> "$MARK"; }
post_remove() { echo post_remove >> "$MARK"; }
install_$(os)() { echo install >> "$MARK"; }
EOF
  commit a tool
}

# What ppm install does for the links and the tracker (no hooks)
inst() {
  _PPM_SKIP_FILE=""
  _reset_skip_file
  local q
  for q in "$@"; do
    _PPM_CURRENT_PACKAGE="$q"
    stow_package "$S/${q%%/*}/anfs/packages/${q#*/}"
    meta_mark_installed "${q%%/*}" "${q#*/}" "$S/${q%%/*}/anfs/packages/${q#*/}" "$STOWED_FILES" "" "" "$STOWED_SRCS"
  done
  _PPM_CURRENT_PACKAGE=""
}

# Everything under $HOME but the sources, with what each link says
home_tree() {
  (cd "$HOME" && find . -path ./.local/share/anfs -prune -o -print | LC_ALL=C sort | while IFS= read -r p; do
    if [[ -L "$p" ]]; then echo "$p -> $(readlink "$p")"; else echo "$p"; fi
  done)
}
heads() { local a; for a in "$@"; do git -C "$S/$a/anfs" rev-parse HEAD; git -C "$S/$a/anfs" status --porcelain; done; }
inode() { ls -id "$1" | awk '{print $1}'; }

@test "an installed package: links relinked from the destination, relative; the tracker, claims, callback and backup follow" {
  tool
  inst a/tool
  local trk srcino
  trk=$(cat "$_PPM_INSTALLED_DIR/a/tool.yml")
  srcino=$(inode "$HOME/.outside")
  _claim_set .x a/tool c/other
  _claim_set .y c/z a/tool
  anfs_callback_register ppm a/tool tool_changed
  mkdir -p "$ANFS_PPM_STATE_HOME/backup"
  printf 'a/tool\t.foo\nc/z\t.bar\n' > "$ANFS_PPM_STATE_HOME/backup/manifest"

  run cmd_move a/tool b
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved packages/tool: a/anfs -> b/anfs, 1 commit replayed"* ]]
  [ "$(readlink "$HOME/.toolrc")" = ".local/share/anfs/sources/b/anfs/packages/tool/home/.toolrc" ]
  [ "$(readlink "$HOME/.local/lib/tool")" = "../../.local/share/anfs/sources/b/anfs/packages/tool/home/.local/lib/tool" ]
  [ "$(cat "$HOME/.local/lib/tool/lib.sh")" = lib ]
  [ "$(inode "$HOME/.outside")" = "$srcino" ]
  [ ! -e "$_PPM_INSTALLED_DIR/a" ]
  [ "$(cat "$_PPM_INSTALLED_DIR/b/tool.yml")" = "$trk" ]
  [ "$(_claim_get .x claimant)" = b/tool ] && [ "$(_claim_get .x owner)" = c/other ]
  [ "$(_claim_get .y owner)" = b/tool ] && [ "$(_claim_get .y claimant)" = c/z ]
  [ "$(yq -r '."b/tool"' "$(anfs_callback_file ppm)")" = tool_changed ]
  [ "$(yq -r 'has("a/tool")' "$(anfs_callback_file ppm)")" = false ]
  [ "$(cat "$ANFS_PPM_STATE_HOME/backup/manifest")" = "b/tool"$'\t'".foo"$'\n'"c/z"$'\t'".bar" ]
  [ ! -e "$MARK" ]
  [ ! -e "$S/a/anfs/packages/tool" ]

  _PPM_SKIP_FILE=""
  _reset_skip_file
  run plan_package "$S/b/anfs/packages/tool"
  [ "$status" -eq 0 ]
  [ -z "$(printf '%s\n' "$output" | grep -v '^  keep ' || true)" ]
}

@test "a layered package: only the files its layer had are relinked; the shared one stays with the higher layer" {
  src user stack rws
  put user packages/git/package.yml "version: 0.1.0"
  put user packages/git/home/.gitconfig user
  put stack packages/git/package.yml "version: 0.1.0"
  put stack packages/git/home/.gitconfig stack
  put stack packages/git/home/.gitignore stack
  commit user git && commit stack git
  inst user/git stack/git
  run cmd_move stack/git rws
  [ "$status" -eq 0 ]
  [[ "$(readlink "$HOME/.gitconfig")" == *"/sources/user/anfs/packages/git/home/.gitconfig" ]]
  [[ "$(readlink "$HOME/.gitignore")" == *"/sources/rws/anfs/packages/git/home/.gitignore" ]]
  [ "$(meta_installed_files rws git)" = ".gitignore" ]
}

@test "a link replaced by a real file: refused before anything changes" {
  tool
  inst a/tool
  rm "$HOME/.toolrc" && echo mine > "$HOME/.toolrc"
  local before trees
  before=$(heads a b) trees=$(home_tree)
  run cmd_move a/tool b
  [ "$status" -eq 1 ]
  [[ "$output" == *"~/.toolrc is not a/tool's link any more (conflict"* ]]
  [[ "$output" == *"ppm install -f a/tool, or ppm file protect them, then move"* ]]
  [ "$(heads a b)" = "$before" ]
  [ "$(home_tree)" = "$trees" ]
  [ -f "$_PPM_INSTALLED_DIR/a/tool.yml" ]
}

@test "the tree move fails (the origin's hook refuses): the links back into the origin, the tracker where it was" {
  tool
  inst a/tool
  printf '#!/bin/sh\nexit 1\n' > "$S/a/anfs/.git/hooks/pre-commit"
  chmod +x "$S/a/anfs/.git/hooks/pre-commit"
  local before trees
  before=$(heads a b) trees=$(home_tree)
  run cmd_move a/tool b
  [ "$status" -eq 1 ]
  [ "$(heads a b)" = "$before" ]
  [ "$(home_tree)" = "$trees" ]
  [ -f "$_PPM_INSTALLED_DIR/a/tool.yml" ] && [ ! -e "$_PPM_INSTALLED_DIR/b" ]
}

@test "not installed: the tree moves, the claims are renamed, no tracker, and how to install it is said" {
  tool
  _claim_set .x a/tool ""
  run cmd_move a/tool b
  [ "$status" -eq 0 ]
  [[ "$output" == *"a/tool was not installed: ppm install b/tool links it"* ]]
  [ -d "$S/b/anfs/packages/tool" ] && [ ! -e "$S/a/anfs/packages/tool" ]
  [ "$(_claim_get .x claimant)" = b/tool ]
  [ ! -e "$_PPM_INSTALLED_DIR/b" ]
  [ ! -e "$HOME/.toolrc" ]
}

@test "anfs/ppm is refused without -f" {
  src anfs b
  put anfs packages/ppm/package.yml "version: 0.1.0"
  commit anfs ppm
  run cmd_move anfs/ppm b
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs/ppm is a base package"*"(-f to move it anyway)"* ]]
  [ -d "$S/anfs/anfs/packages/ppm" ]
}

@test "-n: the checks, the commits and ppm's steps; nothing changes" {
  tool
  inst a/tool
  _claim_set .x a/tool ""
  anfs_callback_register ppm a/tool tool_changed
  local before trees claims
  before=$(heads a b) trees=$(home_tree) claims=$(cat "$PPM_CLAIMS_FILE")
  dry_run=true
  run cmd_move a/tool b
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"$'\t'"package"$'\t'"a/anfs/packages/tool"* ]]
  [[ "$output" == *"commits"$'\t'"1 to replay from a/anfs"* ]]
  [[ "$output" == *"replay"$'\t'"ok"* ]]
  [[ "$output" == *"unlink   2 links into a/anfs/packages/tool (no remove hooks)"* ]]
  [[ "$output" == *"relink   2 links from b/anfs/packages/tool (no install hooks)"* ]]
  [[ "$output" == *"tracker  installed/a/tool.yml -> installed/b/tool.yml"* ]]
  [[ "$output" == *"claims   1 entry (claimant or owner a/tool)"* ]]
  [[ "$output" == *"callback ppm: a/tool -> b/tool"* ]]
  [ "$(heads a b)" = "$before" ]
  [ "$(home_tree)" = "$trees" ]
  [ "$(cat "$PPM_CLAIMS_FILE")" = "$claims" ]
  [ -f "$_PPM_INSTALLED_DIR/a/tool.yml" ]
}

@test "to another of the organisation's sources: the id stays a/tool, the tracker and claims stay, the links follow" {
  tool
  git init -q -b main "$S/a/extra"
  git -C "$S/a/extra" commit -q --allow-empty -m "init a/extra"
  yq -i '.organizations.a.sources.extra = {"origin": "file:///x/extra.git"}' "$GITSRC_LIST"
  inst a/tool
  _claim_set .x a/tool ""
  run cmd_move a/tool a/extra
  [ "$status" -eq 0 ]
  [ -d "$S/a/extra/packages/tool" ] && [ ! -e "$S/a/anfs/packages/tool" ]
  [ "$(readlink "$HOME/.toolrc")" = ".local/share/anfs/sources/a/extra/packages/tool/home/.toolrc" ]
  [ -f "$_PPM_INSTALLED_DIR/a/tool.yml" ]
  [ "$(_claim_get .x claimant)" = a/tool ]
}

@test "a package two of its organisation's sources define is refused, naming both" {
  tool
  git init -q -b main "$S/a/extra"
  yq -i '.organizations.a.sources.extra = {"origin": "file:///x/extra.git"}' "$GITSRC_LIST"
  mkdir -p "$S/a/extra/packages/tool" && echo "version: 0.1.0" > "$S/a/extra/packages/tool/package.yml"
  git -C "$S/a/extra" add -A && git -C "$S/a/extra" commit -q -m tool
  run cmd_move a/tool b
  [ "$status" -ne 0 ]
  [[ "$output" == *"a/tool is defined by two of a's sources, a/anfs and a/extra"* ]]
}
