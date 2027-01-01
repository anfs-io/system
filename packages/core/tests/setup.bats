#!/usr/bin/env bats
# anfs setup (lib/anfs/setup.sh): the source anfs/kernel (core), its base packages, the other sources, the
# toolkit; --sources DIR links each source DIR has instead of cloning it (never pulled:
# sources.bats, "linked"); --dev runs core's checkout. The real anfs runs only with --base, in a
# temp $HOME (core linked or cloned, the base packages installed, nothing else); the rest is
# setup.sh's functions, sourced, with anfs and ppm stubbed.
# Run: bats packages/core/tests/setup.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB _ANFS_SETUP_SOURCES ANFS_SETUP_CORE_URL

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  ANFS="$REPO/distro/bin/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  SOURCES="$HOME/.local/share/anfs/sources"
  DIR="$BATS_TEST_TMPDIR/src"
  TOOLS="$BATS_TEST_TMPDIR/tools"
  mkdir -p "$HOME" "$DIR" "$TOOLS"
  # DIR is laid out like the sources: DIR/anfs/kernel (core, the tool's own organisation's source
  # anfs/kernel) is this checkout; a clone would be a failure: git clone logs and fails (the
  # rest of git is git's). launchctl and systemctl never reach the real service manager
  mkdir -p "$DIR/anfs"
  ln -s "$REPO" "$DIR/anfs/kernel"
  # the tool's own list: the organisation anfs (anfs-io), its source kernel (repo system), at
  # sources/anfs/kernel; its default source anfs/anfs is nowhere (ANFS_GITHUB: a clone fails)
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/machine.yml" ANFS_GITHUB="file:///nowhere"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n' > "$_ANFS_MACHINE_DEFAULT"
  local t real_git
  real_git=$(command -v git)
  printf '#!/bin/sh\nif [ "$1" = clone ]; then echo "git $*" >> "%s/calls"; exit 1; fi\nexec "%s" "$@"\n' \
    "$BATS_TEST_TMPDIR" "$real_git" > "$TOOLS/git"
  for t in launchctl systemctl; do printf '#!/bin/sh\nexit 0\n' > "$TOOLS/$t"; done
  printf '#!/bin/sh\nexit 0\n' > "$TOOLS/brew"
  chmod +x "$TOOLS"/*
  for t in yq bash; do ln -s "$(command -v "$t")" "$TOOLS/$t"; done
  export PATH="$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
  export ANFS_LOG=off ANFS_EVENT_LOG=off HOMEBREW_NO_AUTO_UPDATE=1
  # the home's layout, chosen (ANFS_PACKAGE_ROOT=~): the package root's own tests unset it
  export ANFS_PACKAGE_ROOT="$HOME"
}

@test "the steps only (--steps, a step named, --check, -n): no install, and the install's options refused" {
  local o
  for o in "--steps --base" "--check --dev" "-n --sources $DIR" "repo --as me"; do
    run "$ANFS" setup $o </dev/null
    [ "$status" -eq 64 ] || { echo "$o: $output"; return 1; }
    [[ "$output" == *"is the install's: not with the steps only"* ]]
  done
  # nothing was set up: no source linked, no package installed
  [ ! -e "$SOURCES/anfs/kernel" ] && [ ! -d "$HOME/.local/state/anfs/tools/ppm/installed" ]
}

@test "--base: the install only, no steps; not at a terminal the steps wait, said" {
  run "$ANFS" setup --base --sources "$DIR" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"== packages"* && "$output" != *"anfs setup --steps at a terminal"* ]]
}

@test "--install is setup's own: taken on a fresh machine, before core's package.yml (the packages question) is there; declared once after it (anfs-01kgg)" {
  [ ! -e "$SOURCES/anfs/kernel" ]
  run "$ANFS" setup --base --sources "$DIR" --install acme/a,acme/b --install acme/c </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # core is there now, its packages question with it: the option once, setup's
  [ -e "$SOURCES/anfs/kernel/packages/core/package.yml" ]
  run "$ANFS" setup --help </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(grep -cE '^ +--install ' <<< "$output")" -eq 1 ] || { echo "$output"; false; }
  # the packages reach the install's toolkit step (no layer here: only they), a,b and the option
  # repeated alike; none of them is in a source, so ppm says so of each
  mkdir -p "$BATS_TEST_TMPDIR/nolayers"
  _ANFS_SETUP_LAYERS="$BATS_TEST_TMPDIR/nolayers" run "$ANFS" setup --sources "$DIR" --install acme/a,acme/b --install acme/c </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"acme/a"*"acme/b"*"acme/c"* ]] || { echo "$output"; false; }
}

@test "--base --sources: core linked from DIR, its base packages installed from there, core not cloned" {
  run "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"anfs/kernel"*"linked"*"$DIR/anfs/kernel"* ]]
  [ "$(readlink "$SOURCES/anfs/kernel")" = "$DIR/anfs/kernel" ]
  # (ppm's install tries the stale sources DIR lacks, as it always does; core is not one)
  not grep -q "system.git" "$BATS_TEST_TMPDIR/calls"
  [ -L "$HOME/.config/anfs/anfs.env" ]
  [ -L "$HOME/.config/sh/20-tools/anfs.sh" ]
  # the installed anfs's commands are not linked into ~/.local/bin, nor its library into
  # ~/.local/lib: ~/.local/lib/anfs holds the updater's copy alone (lib.updater, anfs-3zpg1)
  [ ! -e "$HOME/.local/bin/anfs" ]
  [ ! -e "$HOME/.local/bin/ppm" ]
  [ "$(ls "$HOME/.local/lib/anfs")" = updater ]
  # the base: ppm and core, then linger, the updater and the updates timer, whatever the door
  local p
  for p in ppm core linger updater updates; do
    [ -f "$HOME/.local/state/anfs/tools/ppm/installed/anfs/$p.yml" ] || { echo "anfs/$p not installed"; return 1; }
  done
  [[ "$output" == *"Installing anfs/ppm anfs/core anfs/linger anfs/updater anfs/updates"* ]]

  # a re-run keeps the link, quietly
  run "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ]
  [[ "$output" != *"warn"* ]]
  [ "$(readlink "$SOURCES/anfs/kernel")" = "$DIR/anfs/kernel" ]
}

@test "--base rerun: a higher layer's link (rws/anfs's anfs.env, installed) is left; exit 0 (anfs-d7ro)" {
  run "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  mkdir -p "$SOURCES/rws/anfs/packages/core/home/.config/anfs" "$HOME/.local/state/anfs/tools/ppm/installed/rws"
  echo "version: 0.1.0" > "$SOURCES/rws/anfs/packages/core/package.yml"
  echo "# rws" > "$SOURCES/rws/anfs/packages/core/home/.config/anfs/anfs.env"
  ln -sfn "../../.local/share/anfs/sources/rws/anfs/packages/core/home/.config/anfs/anfs.env" "$HOME/.config/anfs/anfs.env"
  printf 'version: 0.1.0\nfiles:\n  - .config/anfs/anfs.env\n' > "$HOME/.local/state/anfs/tools/ppm/installed/rws/core.yml"
  local before
  before=$(readlink "$HOME/.config/anfs/anfs.env")
  run "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"conflicts"* ]]
  [ "$(readlink "$HOME/.config/anfs/anfs.env")" = "$before" ]
  [ "$(cat "$HOME/.config/anfs/anfs.env")" = "# rws" ]
}

@test "--sources: _ANFS_SETUP_SOURCES, a relative DIR made absolute" {
  cd "$BATS_TEST_TMPDIR"
  _ANFS_SETUP_SOURCES=src run "$ANFS" setup --base
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(readlink "$SOURCES/anfs/kernel")" = "$DIR/anfs/kernel" ]
}

@test "--sources: not a directory stops before anything is done" {
  run "$ANFS" setup --base --sources "$BATS_TEST_TMPDIR/nowhere"
  [ "$status" -ne 0 ]
  [[ "$output" == *"--sources: $BATS_TEST_TMPDIR/nowhere is not a directory"* ]]
  [ ! -e "$SOURCES" ]
}

@test "--sources: a source already there is left; a warning when it is not DIR's" {
  mkdir -p "$SOURCES/anfs/kernel/packages"
  run "$ANFS" setup --base --sources "$DIR"
  [[ "$output" == *"/.local/share/anfs/sources/anfs/kernel is already there; not linking $DIR/anfs/kernel"* ]]
  [ ! -L "$SOURCES/anfs/kernel" ]
}

@test "without --sources: core is cloned from anfs's repo; a release at its tag, a pre-release the default branch" {
  local v ref=""
  IFS= read -r v < "$REPO/distro/lib/anfs/VERSION"
  [[ "$v" == *-* ]] || ref="--branch v$v "
  run "$ANFS" setup --base
  [ "$status" -ne 0 ]   # the git stub fails the clone
  grep -q "^git clone -q ${ref}https://github.com/anfs-io/system.git $SOURCES/anfs/kernel" "$BATS_TEST_TMPDIR/calls"
  [ ! -e "$SOURCES/anfs/kernel" ]
}

@test "--dev: ~/.local/bin/{anfs,ppm} are core's checkout's, ANFS_LIB its distro/lib/anfs" {
  run "$ANFS" setup --base --dev --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(readlink "$HOME/.local/bin/anfs")" = "$SOURCES/anfs/kernel/distro/bin/anfs" ]
  [ "$(readlink "$HOME/.local/bin/ppm")" = "$SOURCES/anfs/kernel/distro/bin/ppm" ]
  grep -qx "ANFS_LIB=$SOURCES/anfs/kernel/distro/lib/anfs" "$HOME/.config/anfs/anfs.local.env"
  run env PATH="$HOME/.local/bin:$PATH" anfs --version
  [ "$status" -eq 0 ]
  [[ "$output" == "anfs "* ]]
}

@test "a new machine: the base packages under anfs's package root, the root written; nothing in the home's ~/.local or ~/.config/anfs but the setting and the updater's copy" {
  unset ANFS_PACKAGE_ROOT
  local root="$HOME/.local/share/anfs/extensions" p
  run "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"packages"*"root"*"~/.local/share/anfs/extensions"* ]]
  # the line the home's rc needs, last (the packages' rc files stay in the root)
  [[ "$output" == *'eval "$(anfs shell init '* ]]
  grep -qx "ANFS_PACKAGE_ROOT=~/.local/share/anfs/extensions" "$HOME/.config/anfs/anfs.local.env"
  [ -L "$root/.config/anfs/anfs.env" ]
  [ -L "$root/.config/sh/20-tools/anfs.sh" ]
  for p in ppm core linger updater updates; do
    [ -f "$root/.local/state/anfs/tools/ppm/installed/anfs/$p.yml" ] || { echo "anfs/$p not installed"; return 1; }
  done
  [ ! -e "$HOME/.config/anfs/anfs.env" ]
  [ ! -e "$HOME/.local/state/anfs/tools/ppm" ]
  [ ! -e "$HOME/.config/sh" ]
  # the home's ~/.local/bin and ~/.local/lib: the updater's copy at the register's place (outside
  # the package root: a place no source holds and anfs migrate never moves, anfs-3zpg1) and its link
  [ "$(cd "$HOME/.local" && find bin lib ! -type d | sort | tr '\n' ' ')" = "bin/anfs-updater lib/anfs/updater/anfs-updater " ]
  [ "$(readlink "$HOME/.local/bin/anfs-updater")" = "$HOME/.local/lib/anfs/updater/anfs-updater" ]
  # the home's config dir holds the setting and nothing of a package's
  [ "$(cd "$HOME/.config/anfs" && find . ! -name . | sort)" = "./anfs.local.env" ]
  # anfs reads its shipped settings from the root, and a re-run keeps the root
  run env -u ANFS_PACKAGE_ROOT "$ANFS" config show ANFS_UPDATE_CACHE_DURATION
  [ "$output" = 86400 ]
  # (install.sh says the line itself, after setup: _ANFS_SETUP_RC_LINE=off)
  run env -u ANFS_PACKAGE_ROOT _ANFS_SETUP_RC_LINE=off "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *'anfs shell init'* ]]
  [ "$(grep -c ANFS_PACKAGE_ROOT "$HOME/.config/anfs/anfs.local.env")" = 1 ]
  [ "$(cd "$HOME/.local" && find bin lib ! -type d | sort | tr '\n' ' ')" = "bin/anfs-updater lib/anfs/updater/anfs-updater " ]
}

@test "a machine whose packages are in the home (the old layout) keeps it, said" {
  unset ANFS_PACKAGE_ROOT
  mkdir -p "$HOME/.local/state/anfs/tools/ppm/installed/lgat"
  printf 'version: 0.1.0\n' > "$HOME/.local/state/anfs/tools/ppm/installed/lgat/git.yml"
  run "$ANFS" setup --base --sources "$DIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"linked into your home (the old layout): they stay there"* ]]
  [ -L "$HOME/.config/anfs/anfs.env" ] && [ -f "$HOME/.local/state/anfs/tools/ppm/installed/anfs/core.yml" ]
  [ ! -e "$HOME/.local/share/anfs/extensions" ]
  not grep -q ANFS_PACKAGE_ROOT "$HOME/.config/anfs/anfs.local.env"
}

# setup.sh's functions, in this shell, with the installed anfs's commands stubbed (STUBS/bin)
setup_fns() {
  source "$REPO/distro/lib/anfs/paths.sh"
  source "$REPO/distro/lib/anfs/log.sh"
  source "$REPO/distro/lib/anfs/version.sh"
  source "$REPO/distro/lib/anfs/sources.sh"
  anfs_gitsrc_env
  source "$REPO/distro/lib/anfs/setup.sh"
  _ANFS_DISTRO_BIN="$BATS_TEST_TMPDIR/stubs/bin"
  mkdir -p "$_ANFS_DISTRO_BIN"
  # the stubs' prefix as a checkout's distro/ (every layer's setup file); a test of anfs-core
  # alone removes it
  mkdir -p "$BATS_TEST_TMPDIR/stubs/share/anfs/setup.d"
  cp "$REPO/distro/share/anfs/setup.d/"*.yml "$BATS_TEST_TMPDIR/stubs/share/anfs/setup.d/"
}
stub() {  # stub <cmd> <body>
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$_ANFS_DISTRO_BIN/$1"
  chmod +x "$_ANFS_DISTRO_BIN/$1"
}

@test "_setup_link_sources: every source the lists name that DIR has; others, and DIR's unlisted, are not" {
  # DIR/<org>/anfs an organisation's default source, DIR/<org>/<label> any other
  mkdir -p "$DIR/acme/anfs" "$DIR/anfs/extensions" "$DIR/rjayroach/anfs"
  setup_fns
  stub anfs '[ "$*" = "source list --json" ] || exit 9; echo "[{\"source\":\"acme/anfs\"},{\"source\":\"anfs/extensions\"},{\"source\":\"lgat/anfs\"},{\"source\":\"anfs/kernel\"}]"'
  _ANFS_SETUP_SOURCES="$DIR"
  _setup_link_sources
  [ "$(readlink "$SOURCES/acme/anfs")" = "$DIR/acme/anfs" ]
  [ "$(readlink "$SOURCES/anfs/extensions")" = "$DIR/anfs/extensions" ]
  [ "$(readlink "$SOURCES/anfs/kernel")" = "$DIR/anfs/kernel" ]
  [ ! -e "$SOURCES/lgat" ] && [ ! -e "$SOURCES/rjayroach" ]
  # without --sources it does nothing, and asks nothing
  rm -f "$SOURCES/acme/anfs"
  stub anfs 'exit 9'
  _ANFS_SETUP_SOURCES=""
  _setup_link_sources
  [ ! -e "$SOURCES/acme/anfs" ]
}

@test "_setup_core_ref: a release follows its tag, a pre-release and --dev the default branch" {
  setup_fns
  mkdir -p "$BATS_TEST_TMPDIR/stubs/lib/anfs"
  echo 0.52.0 > "$BATS_TEST_TMPDIR/stubs/lib/anfs/VERSION"
  _setup_core_ref
  [ "$REPLY" = v0.52.0 ]
  _ANFS_SETUP_DEV=true _setup_core_ref
  [ -z "$REPLY" ]
  echo 0.52.0-dev.3 > "$BATS_TEST_TMPDIR/stubs/lib/anfs/VERSION"
  _setup_core_ref
  [ -z "$REPLY" ]
}

@test "_setup_repo: your repo's layer of core installed from its org (<org>/core) into your home; by its old name (packages/anfs) too, the rename said; none installs nothing" {
  setup_fns
  stub anfs '[ "$1 $2" = "organization __own" ] && echo plain'
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  mkdir -p "$SOURCES/plain/anfs"
  run _setup_repo git@example.com:o/plain
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
  stub anfs '[ "$1 $2" = "organization __own" ] && echo rws'
  mkdir -p "$SOURCES/rws/anfs/packages/core"
  run _setup_repo git@example.com:o/rws
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "ppm install -y -f -s rws/core" ]
  # its name before anfs-mku3m
  stub anfs '[ "$1 $2" = "organization __own" ] && echo old'
  mkdir -p "$SOURCES/old/anfs/packages/anfs"
  : > "$BATS_TEST_TMPDIR/calls"
  run _setup_repo git@example.com:o/old
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "ppm install -y -f -s old/anfs" ]
  [[ "$output" == *"packages/anfs is core's layer by its name before: rename it"*"mv packages/anfs packages/core"* ]]
}

@test "_setup_toolkit: stm install system's 77 (sudo nobody here can give) is setup's 77, said; no extra package tried (anfs-d29d)" {
  setup_fns
  stub stm 'echo "anfs: installing anfs/system needs sudo (said above)" >&2; exit 77'
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  run _setup_toolkit acme/extra
  [ "$status" -eq 77 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"needs sudo"* ]]
  [[ "$output" == *"run anfs setup again"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
  # any other failure is the same as before: the run stops with it
  stub stm 'exit 3'
  run _setup_toolkit
  [ "$status" -eq 3 ]
}

@test "_setup_toolkit: a step that fails is setup's failure, the step named; the other packages still tried (anfs-8fwow)" {
  setup_fns
  stub stm 'exit 0'
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'; [ \"\$*\" != 'install -y anfs/herdr' ]"
  run _setup_toolkit acme/extra
  [ "$status" -ne 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"setup's toolkit step failed: ppm install anfs/herdr"* ]] || { echo "$output"; false; }
  grep -qx 'ppm install -y acme/extra' "$BATS_TEST_TMPDIR/calls"
  stub stm 'exit 1'
  run _setup_toolkit
  [ "$status" -eq 1 ]
  [[ "$output" == *"setup's toolkit step failed: stm install anfs/system (exit 1"* ]] || { echo "$output"; false; }
}

@test "_setup_toolkit: a checkout (every layer's setup file: agents and fleet): the stacks, then the packages, each door's package too, then the ones named" {
  setup_fns
  stub stm "echo \"stm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  run _setup_toolkit acme/extra
  [ "$status" -eq 0 ] || { echo "$status: $output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'stm install anfs/system -y' 'ppm __tidy' 'ppm install -y anfs/herdr' 'ppm install -y anfs/agents' 'ppm install -y anfs/ui' 'ppm install -y anfs/fleet' 'ppm install -y acme/extra')" ]
}

@test "_setup_toolkit: the dashboard, when installed, restarted after the packages (its menu read at its start); a restart that fails only warns (anfs-9hqnm)" {
  setup_fns
  stub stm 'exit 0'
  stub ppm 'exit 0'
  stub anfs "echo \"anfs \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  # no anfs-ui: nothing asked of it
  run _setup_toolkit
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/calls" ]
  mkdir -p "$_ANFS_BIN_DIR"
  printf '#!/bin/sh\nexit 0\n' > "$_ANFS_BIN_DIR/anfs-ui" && chmod +x "$_ANFS_BIN_DIR/anfs-ui"
  run _setup_toolkit
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "anfs ui restart" ]
  # a new host's package root, chosen by this run (_setup_root): its bin, not this run's
  rm "$_ANFS_BIN_DIR/anfs-ui" "$BATS_TEST_TMPDIR/calls"
  mkdir -p "$BATS_TEST_TMPDIR/root/.local/bin"
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/root/.local/bin/anfs-ui" && chmod +x "$BATS_TEST_TMPDIR/root/.local/bin/anfs-ui"
  ANFS_PACKAGE_ROOT="$BATS_TEST_TMPDIR/root" run _setup_toolkit
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "anfs ui restart" ]
  printf '#!/bin/sh\nexit 0\n' > "$_ANFS_BIN_DIR/anfs-ui" && chmod +x "$_ANFS_BIN_DIR/anfs-ui"
  stub anfs 'exit 1'
  run _setup_toolkit
  [ "$status" -eq 0 ]
  [[ "$output" == *"the dashboard could not be restarted"*"anfs ui restart"* ]]
}

# The prefix's setup.d with only the named layers' files (core's), as the formulas installed leave it
layers_only() {
  local l d="$BATS_TEST_TMPDIR/stubs/share/anfs/setup.d"
  rm -rf "$d" && mkdir -p "$d"
  for l in "$@"; do cp "$REPO/distro/share/anfs/setup.d/$l.yml" "$d/"; done
}

@test "_setup_layers: the fleet door alone (fleet.yml): no stack, the fleet tool; the agents door alone (agents.yml): anfs/system, herdr, its door package, the dashboard and the fleet tool" {
  setup_fns
  layers_only fleet
  _setup_layers
  [ "${#SETUP_STACKS[@]}" -eq 0 ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/fleet" ]
  layers_only agents
  _setup_layers
  [ "${SETUP_STACKS[*]}" = "anfs/system" ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/herdr anfs/agents anfs/ui anfs/fleet" ]
}

@test "_setup_layers: both doors (agents.yml and fleet.yml, either order installed): one machine, agents' then fleet's, each package once" {
  setup_fns
  layers_only fleet agents
  _setup_layers
  [ "${SETUP_STACKS[*]}" = "anfs/system" ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/herdr anfs/agents anfs/ui anfs/fleet" ]
  layers_only agents fleet
  _setup_layers
  [ "${SETUP_STACKS[*]}" = "anfs/system" ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/herdr anfs/agents anfs/ui anfs/fleet" ]
}

@test "_setup_toolkit: the fleet door alone: no stack, ppm install anfs/fleet, then the ones named" {
  setup_fns
  layers_only fleet
  stub stm "echo \"stm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  run _setup_toolkit acme/extra
  [ "$status" -eq 0 ] || { echo "$status: $output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'ppm __tidy' 'ppm install -y anfs/fleet' 'ppm install -y acme/extra')" ]
}

@test "_setup_toolkit: anfs-core alone (no layer's setup file): no stack, only the packages named" {
  setup_fns
  rm -rf "$BATS_TEST_TMPDIR/stubs/share"
  stub stm "echo \"stm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  run _setup_toolkit acme/extra
  [ "$status" -eq 0 ] || { echo "$status: $output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'ppm __tidy' 'ppm install -y acme/extra')" ]
}

@test "_setup_layers: the files in name order, _ANFS_SETUP_LAYERS another directory; one that is not YAML stops, naming it" {
  setup_fns
  local d="$BATS_TEST_TMPDIR/layers"
  mkdir -p "$d"
  printf 'stacks: [anfs/system]\npackages: [anfs/herdr]\n' > "$d/agents.yml"
  printf 'stacks: [acme/nodes]\n' > "$d/fleet.yml"
  _ANFS_SETUP_LAYERS="$d" _setup_layers
  [ "${SETUP_STACKS[*]}" = "anfs/system acme/nodes" ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/herdr" ]
  printf 'stacks: [\n' > "$d/zz.yml"
  _ANFS_SETUP_LAYERS="$d" run _setup_layers
  [ "$status" -ne 0 ]
  [[ "$output" == *"zz.yml: not a layer's setup file"* ]]
}

@test "_setup_layers --door: a checkout's one layer (agents, fleet), core none; a door no layer names stops before anything, naming those there (anfs-qu6ti)" {
  setup_fns
  _ANFS_SETUP_DOOR=agents _setup_layers
  [ "${SETUP_STACKS[*]}" = "anfs/system" ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/herdr anfs/agents anfs/ui anfs/fleet" ]
  _ANFS_SETUP_DOOR=fleet _setup_layers
  [ "${#SETUP_STACKS[@]}" -eq 0 ]
  [ "${SETUP_PACKAGES[*]}" = "anfs/fleet" ]
  _ANFS_SETUP_DOOR=core _setup_layers
  [ "${#SETUP_STACKS[@]}" -eq 0 ] && [ "${#SETUP_PACKAGES[@]}" -eq 0 ]
  _ANFS_SETUP_DOOR=nope run _setup_layers
  [ "$status" -ne 0 ]
  [[ "$output" == *"--door nope: no such layer here"*"has: agents fleet core)"* ]] || { echo "$output"; false; }
  # the toolkit with the agents door alone: the fleet tool too (every installation a fleet, anfs-zc92a)
  stub stm "echo \"stm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  stub ppm "echo \"ppm \$*\" >> '$BATS_TEST_TMPDIR/calls'"
  _ANFS_SETUP_DOOR=agents run _setup_toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'stm install anfs/system -y' 'ppm __tidy' 'ppm install -y anfs/herdr' 'ppm install -y anfs/agents' 'ppm install -y anfs/ui' 'ppm install -y anfs/fleet')" ]
}

@test "--door: a door no layer names stops the install before anything; not with the steps only" {
  run "$ANFS" setup --base --door nope --sources "$DIR"
  [ "$status" -ne 0 ]
  [[ "$output" == *"--door nope: no such layer"* ]]
  [ ! -e "$SOURCES/anfs/kernel" ]
  run "$ANFS" setup --check --door fleet
  [ "$status" -eq 64 ]
  [[ "$output" == *"--door is the install's"* ]]
}
