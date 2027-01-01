#!/usr/bin/env bats
# Post-run callbacks (anfs_callback_register ppm ..., invoked by _ppm_callback_invoke) and the `meta:`
# package.yml key.
# ppm's core libs are sourced from this clone, with sources and state redirected into the temp dir.
# Run: bats packages/ppm/tests/

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"

  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"

  _ANFS_SOURCES_DIR="$BATS_TEST_TMPDIR/sources"
  ANFS_PPM_STATE_HOME="$BATS_TEST_TMPDIR/state"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/state/anfs"
  REGISTRATIONS="$ANFS_STATE_HOME/callbacks/ppm.yml"
  mkdir -p "$_PPM_INSTALLED_DIR"
  export ANFS_LOG=off
  CLI_TOOL=ppm

  # The mechanism is anfs's; ppm's part is in installer.sh: invoking, and how a handler runs
  # shellcheck source=/dev/null
  source "$anfs/log.sh"
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/callbacks.sh"
  source "$lib/core.sh"
  source "$lib/packages.sh"
  source "$lib/installer.sh"

  CALLS="$BATS_TEST_TMPDIR/calls"
  # the organisations the subscribers are of, in the machine's list (subscriber adds them)
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml" GITSRC_DEFAULT_LIST="" GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n' > "$GITSRC_LIST"
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
}

messages() { cat "$_PPM_MSG_FILE" 2>/dev/null; }

# An installed package (its package.yml) whose install.sh defines <fn>, which logs its arguments to $CALLS
# Usage: subscriber <repo> <pkg> <fn>
subscriber() {
  local dir="$_ANFS_SOURCES_DIR/$1/anfs/packages/$2"
  grep -q "^  $1:" "$GITSRC_LIST" || printf '  %s: {resolve: auto, sources: {anfs: {origin: "file:///x/%s.git"}}}\n' "$1" "$1" >> "$GITSRC_LIST"
  mkdir -p "$dir" "$_PPM_INSTALLED_DIR/$1"
  echo "version: 0.1.0" > "$dir/package.yml"
  echo "version: 0.1.0" > "$_PPM_INSTALLED_DIR/$1/$2.yml"
  cat > "$dir/install.sh" <<EOF
$3() { echo "\$_PPM_CURRENT_PACKAGE \$*" >> "$CALLS"; }
EOF
}

# As a package's post_install does it
# Usage: register <repo/pkg> <function> [--on <event>...]
register() {
  local pkg="$1"
  shift
  _PPM_CURRENT_PACKAGE="$pkg" anfs_callback_register ppm "$pkg" "$@"
}

@test "a callback that exits is reported like one that fails" {
  subscriber ai psm a
  subscriber pde other c
  echo 'a() { exit 4; }' >> "$_ANFS_SOURCES_DIR/ai/anfs/packages/psm/install.sh"
  register ai/psm a
  register pde/other c

  _ppm_callback_invoke package.installed ai/acme-agent 2>/dev/null

  run cat "$CALLS"
  [ "$output" = "pde/other package.installed ai/acme-agent" ]
  run messages
  [[ "$output" == *"[ai/psm] ERROR: callback 'a' failed"* ]]
}

@test "a callback that fails is counted, so an install run with one fails (anfs-8fwow)" {
  subscriber ai psm a
  subscriber pde other c
  echo 'a() { return 1; }' >> "$_ANFS_SOURCES_DIR/ai/anfs/packages/psm/install.sh"
  register ai/psm a
  register pde/other c
  _ppm_callback_invoke package.installed ai/acme-agent 2>/dev/null
  [ "$_ANFS_CALLBACK_FAILED" = 1 ]
  # none failed: 0, the previous run's count not kept
  echo 'a() { :; }' >> "$_ANFS_SOURCES_DIR/ai/anfs/packages/psm/install.sh"
  _ppm_callback_invoke package.installed ai/acme-agent 2>/dev/null
  [ "$_ANFS_CALLBACK_FAILED" = 0 ]
}

@test "callbacks get the event and every package, as their own package" {
  subscriber ai psm psm_changed
  register ai/psm psm_changed

  _ppm_callback_invoke package.installed ai/acme ai/node ai/psm

  run cat "$CALLS"
  [ "$output" = "ai/psm package.installed ai/acme ai/node ai/psm" ]
}

@test "every subscriber is called once" {
  subscriber ai psm a
  subscriber pde other b
  register ai/psm a
  register pde/other b

  _ppm_callback_invoke package.removed ai/acme-agent

  run cat "$CALLS"
  [ "${lines[0]}" = "ai/psm package.removed ai/acme-agent" ]
  [ "${lines[1]}" = "pde/other package.removed ai/acme-agent" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "nothing runs with -c or an empty list" {
  subscriber ai psm a
  register ai/psm a

  config=true _ppm_callback_invoke package.installed ai/acme-agent
  _ppm_callback_invoke package.removed

  [ ! -f "$CALLS" ]
}

@test "a subscriber that is not installed is skipped" {
  subscriber ai psm a
  register ai/psm a
  rm "$_PPM_INSTALLED_DIR/ai/psm.yml"

  _ppm_callback_invoke package.installed ai/acme-agent

  [ ! -f "$CALLS" ]
}

@test "an undefined or failing callback is reported and the others still run" {
  subscriber ai psm a
  subscriber pde broken b
  subscriber pde other c
  echo 'b() { return 3; }' >> "$_ANFS_SOURCES_DIR/pde/anfs/packages/broken/install.sh"
  register ai/psm missing_fn
  register pde/broken b
  register pde/other c

  _ppm_callback_invoke package.installed ai/acme-agent 2>/dev/null

  run cat "$CALLS"
  [ "$output" = "pde/other package.installed ai/acme-agent" ]
  run messages
  [[ "$output" == *"[ai/psm] ERROR: registered callback 'missing_fn' is not defined"* ]]
  [[ "$output" == *"[pde/broken] ERROR: callback 'b' failed"* ]]
}

@test "a subscriber registered --on package.removed hears only removals" {
  subscriber ai psm a
  subscriber pde other b
  register ai/psm a --on package.removed
  register pde/other b

  _ppm_callback_invoke package.installed ai/acme-agent
  _ppm_callback_invoke package.removed ai/acme-agent

  run cat "$CALLS"
  [ "${lines[0]}" = "pde/other package.installed ai/acme-agent" ]
  [ "${lines[1]}" = "ai/psm package.removed ai/acme-agent" ]
  [ "${lines[2]}" = "pde/other package.removed ai/acme-agent" ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "meta is a core key; any other top-level key is unknown" {
  local pkg="$BATS_TEST_TMPDIR/pkg"
  mkdir -p "$pkg"
  printf 'version: 0.1.0\nmeta:\n  agent: acme-agent\nwsm: []\n' > "$pkg/package.yml"

  run meta_extra_keys "$pkg"
  [ "$output" = "wsm" ]
}
