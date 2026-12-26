#!/usr/bin/env bats
# ppm upgrade (lib/ppm/upgrade.sh): what the installed packages brought in, brought up to date.
# ppm's libs and anfs's are sourced from this clone, with $HOME, every XDG dir, the sources and
# the state in the temp dir. brew, mise, sudo and apt are stubs that log ($LOG) and answer from
# files ($STATE): nothing real is upgraded, and -n is checked to ask only read-only questions.
# What waits is ppm software list's rows (software.bats has the list itself); -n prints them, and
# ppm list's, as tables.
# Run: timeout 300 bats packages/ppm/tests/upgrade.bats </dev/null

load ../../core/tests/not

unset ANFS_JOB ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
unset ANFS_VERBOSE ANFS_QUIET ANFS_RUN_LOG HOMEBREW_NO_AUTO_UPDATE

teardown() { rm -f "${PPM_MSG_FILE:-}" "${PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  PPM_BIN="$BATS_TEST_DIRNAME/../../../distro/bin/ppm"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_SOURCES_HOME="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml"
  GITSRC_DEFAULT_LIST="$BATS_TEST_TMPDIR/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  PPM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/ppm"
  PPM_INSTALLED_DIR="$PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$PPM_INSTALLED_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  CLI_TOOL=ppm

  # the stubs: every call logged; answers from $STATE
  STATE="$BATS_TEST_TMPDIR/state" LOG="$BATS_TEST_TMPDIR/calls.log" STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STATE" "$STUBS"
  : > "$LOG"
  export STATE LOG
  cat > "$STUBS/brew" <<'STUB'
#!/bin/sh
echo "brew $*" >> "$LOG"
case "$1" in
  outdated) cat "$STATE/brew.json" 2>/dev/null || echo '{"formulae":[],"casks":[]}' ;;
  list)
    # brew list --versions --formula|--cask [name]: from $STATE/brew.list, "<kind> <name> <version>"
    k=brew; [ "$3" = --cask ] && k=cask
    awk -v k="$k" -v n="$4" '$1 == k && (n == "" || $2 == n) { print $2, $3; f = 1 } END { exit (n != "" && !f) }' "$STATE/brew.list" 2>/dev/null ;;
  upgrade)
    [ "${BREW_FAIL:-0}" = 1 ] && { echo "Error: podman: SHA256 mismatch"; exit 1; }
    if [ -f "$STATE/brew.after.json" ]; then cp "$STATE/brew.after.json" "$STATE/brew.json"; else rm -f "$STATE/brew.json"; fi ;;
esac
exit 0
STUB
  cat > "$STUBS/mise" <<'STUB'
#!/bin/sh
echo "mise $*" >> "$LOG"
case "$1" in
  outdated) cat "$STATE/mise.json" 2>/dev/null || echo '{}' ;;
  ls) cat "$STATE/mise.ls" 2>/dev/null || echo '{}' ;;
  upgrade) [ "${MISE_FAIL:-0}" = 1 ] && exit 1; rm -f "$STATE/mise.json" ;;
esac
exit 0
STUB
  cat > "$STUBS/sudo" <<'STUB'
#!/bin/sh
echo "sudo $*" >> "$LOG"
[ "$1" = -n ] && shift
[ "$1" = true ] || [ "$1" = -v ] && exit 0
exec "$@"
STUB
  cat > "$STUBS/apt" <<'STUB'
#!/bin/sh
echo "apt $*" >> "$LOG"
echo "Listing..."
cat "$STATE/apt.list" 2>/dev/null
STUB
  cat > "$STUBS/apt-get" <<'STUB'
#!/bin/sh
echo "apt-get $*" >> "$LOG"
[ "$1" = upgrade ] && rm -f "$STATE/apt.list"
exit 0
STUB
  chmod +x "$STUBS"/*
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

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  update_ppm_if_needed() { echo "pull" >> "$LOG"; }
  update_brew_if_needed() { echo "brew update (if needed)" >> "$LOG"; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }
  brew_is_owner() { [[ "${NOT_OWNER:-0}" != 1 ]]; }
  brew_owner() { echo admin; }

  # the lists -n prints, as bin/ppm declares them
  cli_cmd list "Packages" --alias ls --opt "-a --all: Every package" --opt "--meta KEY: meta.KEY" \
    --table "PACKAGE:package STATUS:status VERSION:version LATEST:latest :description :categories[] :by[] :value"
  cli_group software "Software"
  cli_cmd "software list" "Software" --alias ls --opt "--greedy: Greedy" \
    --table "SOFTWARE:software STATUS:status KIND:kind VERSION:version LATEST:latest PACKAGES:packages[] :by_ppm"

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false
  PPM_CLAIM=manual
  declare -gA CLI_OPT=()

  # core/base: brew podman, a mise toml (node), a dependency of core/app; core/app: brew bat and
  # a cask; core/other: brew jq, installed, not app's
  pkg core base 0.1.0 "brew: [podman]"
  file core base .config/mise/conf.d/node.toml '[tools]
node = "22"'
  pkg core app 0.1.0 "depends: [base]
brew: [bat]
cask:
  macos: [widget]
  linux: [widget]"
  pkg core other 0.1.0 "brew: [jq]"
  run cmd_install core/app core/other
  [ "$status" -eq 0 ]
  # what brew and mise have
  printf 'brew podman 5.6.1\nbrew bat 0.26\nbrew jq 1.6\nbrew wget 1.0\ncask widget 1.0\n' > "$STATE/brew.list"
  echo '{"node":[{"version":"22.1.0","installed":true,"active":true}]}' > "$STATE/mise.ls"
  : > "$LOG"
}

# pkg <repo> <name> <version> [package.yml lines]
pkg() {
  mkdir -p "$ANFS_SOURCES_HOME/$1/anfs/packages/$2"
  printf 'version: %s\n%s\n' "$3" "${4:-}" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/package.yml"
}
file() { mkdir -p "$(dirname "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3")"; printf '%s\n' "$4" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3"; }
bump() { sed -i.bak "s/^version: .*/version: $3/" "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/package.yml"; }
tracker() { cat "$PPM_INSTALLED_DIR/$1.yml"; }

# brew outdated's answer: "kind name from to [pinned]"...
brew_outdated() {
  local f="" c="" kind name from to pinned
  while read -r kind name from to pinned; do
    [[ -n "$kind" ]] || continue
    if [[ "$kind" == brew ]]; then
      f+="${f:+,}{\"name\":\"$name\",\"installed_versions\":[\"$from\"],\"current_version\":\"$to\",\"pinned\":${pinned:-false},\"pinned_version\":null}"
    else
      c+="${c:+,}{\"name\":\"$name\",\"installed_versions\":[\"$from\"],\"current_version\":\"$to\"}"
    fi
  done
  printf '{"formulae":[%s],"casks":[%s]}\n' "$f" "$c"
}
# mise outdated's answer: "tool current latest"...
mise_outdated() {
  local o="" tool from to
  while read -r tool from to; do
    [[ -n "$tool" ]] || continue
    o+="${o:+,}\"$tool\":{\"name\":\"$tool\",\"requested\":\"22\",\"current\":\"$from\",\"latest\":\"$to\"}"
  done
  printf '{%s}\n' "$o"
}

# A hook in core/<pkg>'s install.sh that upgrades "<thing>" from $STATE/<thing> to $STATE/<thing>.latest
hook_pkg() {
  pkg core "$1" 0.1.0
  cat > "$ANFS_SOURCES_HOME/core/anfs/packages/$1/install.sh" <<HOOK
upgrade_check() {
  [ "\${CHECK_FAIL:-0}" = 1 ] && return 2
  local have want
  have=\$(cat "\$STATE/$2"); want=\$(cat "\$STATE/$2.latest")
  [ "\$have" = "\$want" ] || echo "$2 \$have \$want"
}
upgrade() {
  echo "upgrade $1" >> "\$LOG"
  [ "\${HOOK_FAIL:-0}" = 1 ] && { echo "the installer failed"; return 3; }
  cp "\$STATE/$2.latest" "\$STATE/$2"
}
HOOK
  run cmd_install "core/$1"
  [ "$status" -eq 0 ]
  : > "$LOG"
}

@test "-n: nothing waits: one line, and only read-only questions" {
  run cmd_upgrade
  [ "$status" -eq 0 ]
  [ "$output" = "Nothing to upgrade: 3 packages checked, all current" ]
  dry_run=true run cmd_upgrade
  [ "$output" = "Nothing to upgrade: 3 packages checked, all current" ]
}

@test "-n: two tables, ppm list's outdated packages and ppm software list's outdated software; nothing changed or asked to change" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0
brew wget 1.0 1.1
cask widget 1.0 1.1
E
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  bump core app 0.2.0
  local before
  before=$(tracker core/app)
  ANFS_TABLE=aligned dry_run=true run cmd_upgrade
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "3 packages checked: 4 upgrades waiting (-n: nothing is changed)" ]
  [[ "${lines[1]}" =~ ^PACKAGE\ +STATUS\ +VERSION\ +LATEST$ ]]
  [[ "${lines[2]}" =~ ^core/app\ +outdated\ +0\.1\.0\ +0\.2\.0$ ]]
  [[ "${lines[3]}" =~ ^SOFTWARE\ +STATUS\ +KIND\ +VERSION\ +LATEST\ +PACKAGES$ ]]
  [[ "${lines[4]}" =~ ^podman\ +outdated\ +brew\ +5\.6\.1\ +5\.7\.0\ +core/base$ ]]
  [[ "${lines[5]}" =~ ^widget\ +outdated\ +cask\ +1\.0\ +1\.1\ +core/app$ ]]
  [[ "${lines[6]}" =~ ^node\ +outdated\ +mise\ +22\.1\.0\ +22\.2\.0\ +core/base$ ]]
  [ "${lines[7]}" = "next: ppm upgrade" ]
  # no free-text "old → new (mgr, pkg)" line
  [[ "$output" != *"→"* && "$output" != *"(brew,"* ]]
  # brew software no package declares is brew's
  [[ "$output" != *wget* ]]
  # read-only only: no pull, no brew update, no upgrade
  [ "$(sort -u "$LOG")" = "$(printf 'brew list --versions --cask\nbrew list --versions --formula\nbrew outdated --json=v2\nmise ls --json\nmise outdated --json node')" ]
  [ "$(tracker core/app)" = "$before" ]
}

@test "-n: the tables are the lists' own rows: ppm list --status=outdated, ppm software list --status=outdated" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  bump core base 0.2.0
  local plan pkgs sw
  dry_run=true run cmd_upgrade
  [ "$status" -eq 0 ]
  plan="$output"
  pkgs=$(cli_run list --status=outdated)
  sw=$(cli_run "software list" --status=outdated)
  # piped: the heading, the packages' rows, a blank line, the software's rows, next:
  [ "$plan" = "$(printf '3 packages checked: 3 upgrades waiting (-n: nothing is changed)\n%s\n\n%s\nnext: ppm upgrade' "$pkgs" "$sw")" ]
}

@test "-n --json: one object, the two lists' --json arrays" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  bump core app 0.2.0
  ANFS_JSON=1 dry_run=true run cmd_upgrade
  [ "$status" -eq 0 ]
  [ "$(yq -p json -oy -r 'keys | join(" ")' <<< "$output")" = "packages software" ]
  [ "$(yq -p json -oy -r '.packages[0].package + " " + .packages[0].version + " " + .packages[0].latest' <<< "$output")" = "core/app 0.1.0 0.2.0" ]
  [ "$(yq -p json -oy -r '.software[0] | [.software, .status, .kind, .version, .latest, (.packages | join(","))] | join(" ")' <<< "$output")" = "podman outdated brew 5.6.1 5.7.0 core/base" ]
  [ "$(yq -p json -oy -r '.packages' <<< "$output")" = "$(ANFS_JSON=1 cli_run list --status=outdated | yq -p json -oy -r '.')" ]
  [ "$(yq -p json -oy -r '.software' <<< "$output")" = "$(ANFS_JSON=1 cli_run "software list" --status=outdated | yq -p json -oy -r '.')" ]
  # nothing waits: empty arrays, not a sentence
  rm -f "$STATE/brew.json"
  bump core app 0.1.0
  ANFS_JSON=1 dry_run=true run cmd_upgrade
  [ "$output" = '{"packages":[],"software":[]}' ]
}

@test "a run: the package installed again first, then one brew upgrade, one cask upgrade, one mise upgrade; each recorded" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0
brew bat 0.26 0.27
cask widget 1.0 1.1
brew wget 1.0 1.1
E
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  bump core base 0.1.1
  run cmd_upgrade
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "3 packages checked: upgrading 5" ]
  [[ "${lines[1]}" == "  core/base     updated    0.1.0 → 0.1.1" ]]
  [[ "$output" == *"  podman        upgraded   5.6.1 → 5.7.0 (brew, core/base)"* ]]
  [[ "$output" == *"  bat           upgraded   0.26 → 0.27 (brew, core/app)"* ]]
  [[ "$output" == *"  widget        upgraded   1.0 → 1.1 (cask, core/app)"* ]]
  [[ "$output" == *"  node          upgraded   22.1.0 → 22.2.0 (mise, core/base)"* ]]
  [[ "${lines[-1]}" == "Upgraded 5"* ]]
  # the order, and only the declared formulas
  grep -q "^pull$" "$LOG"
  grep -qx "brew upgrade --yes --formula bat podman" "$LOG"
  grep -qx "brew upgrade --yes --cask widget" "$LOG"
  grep -qx "mise upgrade node" "$LOG"
  not grep -q "upgrade.*wget" "$LOG"
  # the record: the version upgraded to and when, in the tracker of the package that brought it
  [ "$(yq -r '.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 0.1.1 ]
  [ "$(yq -r '.upgraded.brew.podman.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 5.7.0 ]
  [[ "$(yq -r '.upgraded.brew.podman.at' "$PPM_INSTALLED_DIR/core/base.yml")" == 20*Z ]]
  [ "$(yq -r '.upgraded.mise.node.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 22.2.0 ]
  [ "$(yq -r '.upgraded.cask.widget.version' "$PPM_INSTALLED_DIR/core/app.yml")" = 1.1 ]
  # brew's and mise's own output is the run's log's
  grep -q "== brew upgrade: brew upgrade --yes --formula bat podman" "$ANFS_STATE_HOME"/runs/*.log
}

@test "a package installed again keeps who asked for it, and a later install keeps the record" {
  bump core base 0.2.0
  local by
  by=$(yq -r '.by | join(" ")' "$PPM_INSTALLED_DIR/core/base.yml")
  [ "$by" = "dep:core/app" ]
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  run cmd_upgrade core/base
  [ "$status" -eq 0 ]
  [ "$(yq -r '.by | join(" ")' "$PPM_INSTALLED_DIR/core/base.yml")" = "$by" ]
  [ "$(yq -r '.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 0.2.0 ]
  reinstall=true run cmd_install core/base
  [ "$(yq -r '.upgraded.brew.podman.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 5.7.0 ]
}

@test "names: a package's and its installed dependencies' things only" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0
brew jq 1.6 1.7
E
  dry_run=true run cmd_upgrade app
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "2 packages checked: 1 upgrade waiting"* ]]
  [[ "$output" == *$'podman\toutdated\tbrew\t5.6.1\t5.7.0\tcore/base'* ]]
  [[ "$output" != *jq* ]]
  [[ "${lines[-1]}" == "next: ppm upgrade app" ]]
  dry_run=true run cmd_upgrade core/other
  [[ "$output" == *$'jq\toutdated\tbrew\t1.6\t1.7\tcore/other'* ]]
  [[ "$output" != *podman* ]]
}

@test "names: one not installed is exit 1 with the command that installs it; a whole source is refused" {
  pkg core spare 0.1.0
  run cmd_upgrade spare
  [ "$status" -eq 1 ]
  [[ "$output" == *"ppm: 'spare' is not installed"* ]]
  [[ "$output" == *"next: ppm install spare"* ]]
  run cmd_upgrade core/
  [ "$status" -eq 64 ]
  [[ "$output" == *"upgrade takes installed packages"* ]]
}

@test "a pinned formula stays pinned: said, not upgraded, not counted" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0 true
brew bat 0.26 0.27
E
  dry_run=true run cmd_upgrade
  [[ "${lines[0]}" == "3 packages checked: 1 upgrade waiting"* ]]
  # in the software table, as ppm software list says it
  [[ "$output" == *$'podman\tpinned\tbrew\t5.6.1\t5.7.0\tcore/base'* ]]
  [[ "$output" == *$'bat\toutdated\tbrew\t0.26\t0.27\tcore/app'* ]]
  run cmd_upgrade
  [ "$status" -eq 0 ]
  grep -qx "brew upgrade --yes --formula bat" "$LOG"
  [[ "$output" == *"pinned"* ]]
}

@test "--greedy: brew is asked with --greedy, for outdated and the cask upgrade" {
  brew_outdated > "$STATE/brew.json" <<< "cask widget 1.0 1.1"
  CLI_OPT[greedy]=true
  run cmd_upgrade
  [ "$status" -eq 0 ]
  grep -qx "brew outdated --json=v2 --greedy" "$LOG"
  grep -qx "brew upgrade --yes --cask --greedy widget" "$LOG"
}

@test "a failed brew upgrade: the line says so with brew's last lines and the log, exit 1, next:" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  BREW_FAIL=1 run cmd_upgrade
  [ "$status" -eq 1 ]
  [[ "$output" == *"  podman        failed     5.6.1 → 5.7.0 (brew, core/base): brew upgrade exited 1"* ]]
  [[ "$output" == *"SHA256 mismatch"* ]]
  [[ "$output" == *"log: ~/.local/state/anfs/runs/"* ]]
  [[ "$output" == *"Upgraded 0 of 1"* ]]
  [[ "${lines[-1]}" == "next: ppm upgrade -v base" ]]
  [ "$(yq -r '.upgraded // "none"' "$PPM_INSTALLED_DIR/core/base.yml")" = none ]
}

@test "a cask brew upgraded (exit 0) that brew still lists as outdated is upgraded, brew's version said; a formula still listed fails (anfs-ugff)" {
  brew_outdated > "$STATE/brew.json" <<'E'
cask widget 1.0 1.1
brew podman 5.6.1 5.7.0
E
  cp "$STATE/brew.json" "$STATE/brew.after.json"
  run cmd_upgrade
  [ "$status" -eq 1 ]
  [[ "$output" == *"  widget        upgraded   1.0 → 1.1 (cask, core/app): brew upgrade exited 0; brew still says 1.0 is installed"* ]]
  [[ "$output" == *"  podman        failed     5.6.1 → 5.7.0 (brew, core/base): brew upgrade exited 0"* ]]
  [[ "$output" == *"Upgraded 1 of 2"* ]]
  [ "$(yq -r '.upgraded.cask.widget.version' "$PPM_INSTALLED_DIR/core/app.yml")" = 1.1 ]
}

@test "not Homebrew's owner: the formulas are skipped, the owner named, exit 1; mise still upgraded" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  NOT_OWNER=1 run cmd_upgrade
  [ "$status" -eq 1 ]
  not grep -q "^brew upgrade" "$LOG"
  [[ "$output" == *"  podman        skipped    5.6.1 → 5.7.0 (brew, core/base)"* ]]
  [[ "$output" == *"note: Homebrew is owned by admin; ask them to run: brew upgrade podman"* ]]
  [[ "$output" == *"  node          upgraded"* ]]
}

@test "a failed mise upgrade is that tool's failure" {
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  MISE_FAIL=1 run cmd_upgrade
  [ "$status" -eq 1 ]
  [[ "$output" == *"  node          failed     22.1.0 → 22.2.0 (mise, core/base): mise upgrade exited 1"* ]]
}

@test "an upgrade hook with upgrade_check: -n lists what it would change; a run runs it once and records it" {
  echo 0.1.23 > "$STATE/vendor"
  echo 0.1.24 > "$STATE/vendor.latest"
  hook_pkg tool vendor
  dry_run=true run cmd_upgrade tool
  [ "$status" -eq 0 ]
  [[ "$output" == *$'vendor\toutdated\thook\t0.1.23\t0.1.24\tcore/tool'* ]]
  not grep -q "upgrade tool" "$LOG"
  [ "$(cat "$STATE/vendor")" = 0.1.23 ]
  run cmd_upgrade tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"  vendor        upgraded   0.1.23 → 0.1.24 (hook, core/tool)"* ]]
  [ "$(grep -c "upgrade tool" "$LOG")" -eq 1 ]
  [ "$(yq -r '.upgraded.hook.vendor.version' "$PPM_INSTALLED_DIR/core/tool.yml")" = 0.1.24 ]
  # current now: the hook is not run again
  : > "$LOG"
  run cmd_upgrade tool
  [[ "$output" == "Nothing to upgrade:"* ]]
  not grep -q "upgrade tool" "$LOG"
}

@test "an upgrade hook that fails: failed, its output's last lines, exit 1" {
  echo 1 > "$STATE/vendor"
  echo 2 > "$STATE/vendor.latest"
  hook_pkg tool vendor
  HOOK_FAIL=1 run cmd_upgrade tool
  [ "$status" -eq 1 ]
  [[ "$output" == *"  vendor        failed     1 → 2 (hook, core/tool): upgrade exited 3"* ]]
  [[ "$output" == *"the installer failed"* ]]
  [[ "${lines[-1]}" == "next: ppm upgrade -v tool" ]]
}

@test "an upgrade hook without upgrade_check (or whose check fails) runs every time, said as such" {
  pkg core plain 0.1.0
  printf 'upgrade_%s() { echo "upgrade plain" >> "$LOG"; }\n' "$(os)" > "$ANFS_SOURCES_HOME/core/anfs/packages/plain/install.sh"
  run cmd_install core/plain
  : > "$LOG"
  dry_run=true run cmd_upgrade plain
  [[ "$output" == *"ppm: core/plain: its upgrade hook runs (it has no upgrade_check)"* ]]
  not grep -q "upgrade plain" "$LOG"
  run cmd_upgrade plain
  [ "$status" -eq 0 ]
  [[ "$output" == *"  core/plain    ran        its upgrade hook"* ]]
  grep -q "upgrade plain" "$LOG"

  echo 1 > "$STATE/vendor"
  echo 1 > "$STATE/vendor.latest"
  hook_pkg tool vendor
  CHECK_FAIL=1 dry_run=true run cmd_upgrade tool
  [[ "$output" == *"its upgrade hook runs (upgrade_check exited 2)"* ]]
}

@test "a package without an upgrade hook is left to its install: post_install is not run" {
  echo 'post_install() { echo "post_install" >> "$LOG"; }' > "$ANFS_SOURCES_HOME/core/anfs/packages/other/install.sh"
  run cmd_upgrade other
  [ "$status" -eq 0 ]
  not grep -q post_install "$LOG"
}

@test "a package installed again: its hooks' notes are said after the summary, not left in the run's log (anfs-bfq9)" {
  cat > "$ANFS_SOURCES_HOME/core/anfs/packages/base/install.sh" <<'HOOK'
post_install() { user_message "a note"; user_notice "linger enabled: the bus runs without a login"; }
HOOK
  bump core base 0.1.1
  run cmd_upgrade core/base
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"core/base"*"updated"*"note core/base: a note"*"note core/base: linger enabled: the bus runs without a login"* ]] || { echo "$output"; return 1; }
  bump core base 0.1.2
  ANFS_QUIET=1 run cmd_upgrade core/base
  [ "$status" -eq 0 ]
  [ "$output" = "note core/base: linger enabled: the bus runs without a login" ] || { echo "$output"; return 1; }
}

@test "-q: nothing said when all went well; a failure still is" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  ANFS_QUIET=1 run cmd_upgrade
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  ANFS_QUIET=1 BREW_FAIL=1 run cmd_upgrade
  [ "$status" -eq 1 ]
  [[ "$output" == *"podman"*"failed"* ]]
}

@test "-v: brew's output is shown, indented under the run" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  printf '#!/bin/sh\necho "brew $*" >> "$LOG"\ncase "$1" in outdated) cat "$STATE/brew.json" 2>/dev/null || echo {} ;; upgrade) echo "==> Upgrading podman"; rm -f "$STATE/brew.json" ;; esac\n' > "$STUBS/brew"
  ANFS_VERBOSE=1 run cmd_upgrade
  [ "$status" -eq 0 ]
  [[ "$output" == *"    ==> Upgrading podman"*"  podman        upgraded"* ]]
}

@test "--system: on macOS there is nothing to upgrade; on Debian apt, the whole host, with sudo" {
  CLI_OPT[system]=true
  platform() { echo macos; }
  run cmd_upgrade
  [[ "$output" == *"ppm: --system: macos has no system packages ppm upgrades"* ]]
  not grep -q "^apt" "$LOG"

  platform() { echo debian; }
  printf 'curl/stable 8.1 amd64 [upgradable from: 8.0]\nzlib1g/stable 1.3 amd64 [upgradable from: 1.2]\n' > "$STATE/apt.list"
  dry_run=true run cmd_upgrade
  [[ "$output" == *"ppm: --system: 2 packages of the whole host wait (apt)"* ]]
  not grep -q "apt-get\|^sudo" "$LOG"
  run cmd_upgrade
  [ "$status" -eq 0 ]
  [[ "$output" == *"  system        upgraded   2 packages (apt)"* ]]
  grep -q "apt-get -o DPkg::Lock::Timeout=600 update -qq" "$LOG"
  grep -q "apt-get -o DPkg::Lock::Timeout=600 upgrade -y" "$LOG"
  # without --system, apt is never asked
  : > "$LOG"
  CLI_OPT[system]=false
  dry_run=true run cmd_upgrade
  not grep -q "^apt" "$LOG"
}

@test "ppm show says what was upgraded and when" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  run cmd_upgrade
  run cmd_show core/base
  [[ "$output" == *$'\n\nUpgraded:\n  - podman 5.7.0 (brew, 20'* ]]
}

@test "the command: its help fits 80 columns, and it is in the bare help" {
  mkdir -p "$HOME/.local/lib"
  export ANFS_LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  ln -s "$BATS_TEST_DIRNAME/../../../distro/lib/ppm" "$HOME/.local/lib/ppm"
  run env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u ANFS_SOURCES_HOME \
    COLUMNS=80 "$PPM_BIN" upgrade -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: ppm upgrade [FLAGS] [INSTALLED…]"* ]]
  [[ "$output" == *"--greedy"*"--system"* ]]
  local w
  w=$(awk '{ if (length > m) m = length } END { print m }' <<< "$output")
  (( w <= 80 ))
  run "$PPM_BIN"
  [[ "$output" == *"  upgrade  "* ]]
}
