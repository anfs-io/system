#!/usr/bin/env bats
# install.sh --sources DIR (the docs' units/setup/07-install-sources): each source install.sh would
# clone that DIR has is linked from DIR/<alias> instead, and never pulled (sources.bats, "linked").
# install.sh runs for real only with --script-only, in a temp $HOME (it clones core and links the
# base packages, nothing else); the rest is its functions, sourced, with anfs stubbed.
# Run: bats packages/anfs/tests/install-sources.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
unset ANFS_INSTALL_SOURCES ANFS_INSTALL_REPO ANFS_INSTALL_PACKAGES

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  SOURCES="$HOME/.local/share/anfs/sources"
  DIR="$BATS_TEST_TMPDIR/src"
  TOOLS="$BATS_TEST_TMPDIR/tools"
  mkdir -p "$HOME" "$DIR" "$TOOLS"
  # DIR/core is this checkout; a clone or a download would be a failure: git, curl and wget log
  # and fail. A brew on PATH keeps brew_env off the host's Homebrew.
  ln -s "$REPO" "$DIR/core"
  local t
  for t in git curl wget; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\nexit 1\n' "$t" "$BATS_TEST_TMPDIR" > "$TOOLS/$t"
    chmod +x "$TOOLS/$t"
  done
  printf '#!/bin/sh\nexit 0\n' > "$TOOLS/brew"; chmod +x "$TOOLS/brew"
  ln -s "$(command -v yq)" "$TOOLS/yq"
  export PATH="$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
}

@test "--script-only --sources: core linked from DIR, its base packages linked from there, nothing cloned" {
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Linked source core: $DIR"* ]]
  [ "$(readlink "$SOURCES/core")" = "$DIR/core" ]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
  [ -L "$HOME/.local/bin/anfs" ] && [ -L "$HOME/.local/bin/ppm" ]
  [ "$(cd -P "$HOME/.local/lib/anfs" && pwd)" = "$(cd -P "$REPO/packages/anfs/home/.local/lib/anfs" && pwd)" ]

  # a re-run keeps the link, quietly
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Warning"* ]]
  [ "$(readlink "$SOURCES/core")" = "$DIR/core" ]
}

@test "--script-only rerun: a higher layer's link (rws/anfs's anfs.env, installed) is left; exit 0 (anfs-d7ro)" {
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # the repo's anfs layer installed over core's: its anfs.env linked, its tracker written
  mkdir -p "$SOURCES/rws/packages/anfs/home/.config/anfs" "$HOME/.local/state/ppm/installed/rws"
  echo "version: 0.1.0" > "$SOURCES/rws/packages/anfs/package.yml"
  echo "# rws" > "$SOURCES/rws/packages/anfs/home/.config/anfs/anfs.env"
  ln -sfn "../../.local/share/anfs/sources/rws/packages/anfs/home/.config/anfs/anfs.env" "$HOME/.config/anfs/anfs.env"
  printf 'version: 0.1.0\nfiles:\n  - .config/anfs/anfs.env\n' > "$HOME/.local/state/ppm/installed/rws/anfs.yml"
  local before
  before=$(readlink "$HOME/.config/anfs/anfs.env")
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"conflicts"* ]]
  [ "$(readlink "$HOME/.config/anfs/anfs.env")" = "$before" ]
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# rws" ]
  [ -L "$HOME/.local/bin/anfs" ]
}

@test "--script-only rerun: an installed higher layer's live link its tracker lost is left too (anfs-ymo3)" {
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  mkdir -p "$SOURCES/rws/packages/anfs/home/.config/anfs" "$HOME/.local/state/ppm/installed/rws"
  echo "version: 0.1.0" > "$SOURCES/rws/packages/anfs/package.yml"
  echo "# rws" > "$SOURCES/rws/packages/anfs/home/.config/anfs/anfs.env"
  ln -sfn "../../.local/share/anfs/sources/rws/packages/anfs/home/.config/anfs/anfs.env" "$HOME/.config/anfs/anfs.env"
  printf 'version: 0.1.0\nfiles:\n  - .config/anfs/user.yml\n' > "$HOME/.local/state/ppm/installed/rws/anfs.yml"
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# rws" ]
}

@test "--sources: ANFS_INSTALL_SOURCES, a relative DIR made absolute" {
  cd "$BATS_TEST_TMPDIR"
  ANFS_INSTALL_SOURCES=src run /bin/bash "$REPO/install.sh" --script-only
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(readlink "$SOURCES/core")" = "$DIR/core" ]
}

@test "--sources: no value, or not a directory, stops before anything is done" {
  run /bin/bash "$REPO/install.sh" --script-only --sources
  [ "$status" -ne 0 ]
  [[ "$output" == *"--sources requires a directory"* ]]
  run /bin/bash "$REPO/install.sh" --script-only --sources "$BATS_TEST_TMPDIR/nowhere"
  [ "$status" -ne 0 ]
  [[ "$output" == *"--sources: $BATS_TEST_TMPDIR/nowhere is not a directory"* ]]
  [ ! -e "$SOURCES" ]
}

@test "--sources: piped, the bootstrap libraries come from DIR/core (no download)" {
  run /bin/bash -c 'cat "$1" | /bin/bash -s -- --script-only --sources "$2"' _ "$REPO/install.sh" "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(readlink "$SOURCES/core")" = "$DIR/core" ]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}

@test "--sources: a source already there is left; a warning when it is not DIR's" {
  mkdir -p "$SOURCES/core/packages"
  run /bin/bash "$REPO/install.sh" --script-only --sources "$DIR"
  [[ "$output" == *"$SOURCES/core is already there; not linking $DIR/core"* ]]
  [ ! -L "$SOURCES/core" ]
}

@test "without --sources: core is cloned as before" {
  run /bin/bash "$REPO/install.sh" --script-only
  [ "$status" -ne 0 ]   # the git stub fails the clone
  grep -q "^git clone https://github.com/anfs-io/system.git $SOURCES/core" "$BATS_TEST_TMPDIR/calls"
  [ ! -e "$SOURCES/core" ]
}

# install.sh's functions, in this shell (main is its last line and is left out)
install_fns() {
  source <(sed '$d' "$REPO/install.sh")
}

@test "link_sources: every source the lists name that DIR has; others, and DIR's unlisted, are not" {
  mkdir -p "$DIR/stack" "$DIR/anfs-dev"
  anfs() {
    [ "$*" = "src list --json" ] || return 9
    echo '[{"source":"stack"},{"source":"lgat"},{"source":"core"}]'
  }
  install_fns
  sources_dir="$DIR"
  link_sources
  [ "$(readlink "$SOURCES/stack")" = "$DIR/stack" ]
  [ "$(readlink "$SOURCES/core")" = "$DIR/core" ]
  [ ! -e "$SOURCES/lgat" ] && [ ! -e "$SOURCES/anfs-dev" ]

  # without --sources it does nothing, and asks nothing
  rm -f "$SOURCES/stack"
  anfs() { return 9; }
  sources_dir=""
  link_sources
  [ ! -e "$SOURCES/stack" ]
}

@test "main: the lists' sources are linked before --repo and again after it, then src update" {
  run grep -A9 '^  setup_known_hosts$' "$REPO/install.sh"
  [ "${lines[1]}" = "  link_sources   # before anything that may clone them: --repo's ppm install updates stale ones" ]
  [ "${lines[3]}" = "    install_repo" ]
  [[ "${lines[4]}" == "    link_sources"* ]]
  [[ "${lines[6]}" == "  anfs src update"* ]]
}

@test "install_repo: a repo with no anfs package says what your user.yml is, a link or a plain file" {
  anfs() { [ "$1 $2" = "src __own" ] && echo plain; }
  ppm() { echo "ppm $*" >> "$BATS_TEST_TMPDIR/calls"; }
  install_fns
  repo_url=git@example.com:o/plain
  mkdir -p "$HOME/.config/anfs" "$SOURCES/plain" "$SOURCES/rws/packages/anfs/home/.config/anfs"
  echo 'sources: {}' > "$SOURCES/rws/packages/anfs/home/.config/anfs/user.yml"
  ln -s "$SOURCES/rws/packages/anfs/home/.config/anfs/user.yml" "$HOME/.config/anfs/user.yml"
  run install_repo
  [ "$status" -eq 0 ]
  [[ "$output" == *"git@example.com:o/plain has no anfs package"* ]]
  [[ "$output" != *"plain file"* ]]
  [[ "$output" == *"stays a link"* ]]
  rm "$HOME/.config/anfs/user.yml"
  echo 'sources: {}' > "$HOME/.config/anfs/user.yml"
  run install_repo
  [[ "$output" == *"stays a plain file"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
}

@test "install_packages: anfs install system's 77 (sudo nobody here can give) is install.sh's 77, said; no extra package tried (anfs-d29d)" {
  anfs() { echo "anfs: installing core/system needs sudo (said above)" >&2; return 77; }
  ppm() { echo "ppm $*" >> "$BATS_TEST_TMPDIR/calls"; }
  install_fns
  run install_packages stack/extra
  [ "$status" -eq 77 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"needs sudo"* ]]
  [[ "$output" == *"run install.sh again"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
  # any other failure is the same as before: the run stops with it
  anfs() { return 3; }
  run install_packages
  [ "$status" -eq 3 ]
}
