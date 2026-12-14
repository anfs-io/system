#!/usr/bin/env bats
# ppm upgrade (lib/ppm/upgrade.sh): what the installed packages brought in, brought up to date.
# ppm's libs and anfs's are sourced from this clone, with $HOME, every XDG dir, the sources and
# the state in the temp dir. brew, mise, sudo and apt are stubs that log ($LOG) and answer from
# files ($STATE): nothing real is upgraded, and -n is checked to ask only read-only questions.
# Run: timeout 300 bats packages/ppm/tests/upgrade.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL "${!CLAUDE@}"  # nor a run's (anfsd) or Claude Code's
unset ANFS_VERBOSE ANFS_QUIET ANFS_RUN_LOG HOMEBREW_NO_AUTO_UPDATE

teardown() { rm -f "${PPM_MSG_FILE:-}" "${PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../home/.local/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../anfs/home/.local/lib/anfs"
  PPM_BIN="$BATS_TEST_DIRNAME/../home/.local/bin/ppm"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_SOURCES_HOME="$XDG_DATA_HOME/anfs/sources"
  GITSRC_USER_LIST="$BATS_TEST_TMPDIR/user.list"
  GITSRC_SYSTEM_LIST="$BATS_TEST_TMPDIR/system.list"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  : > "$GITSRC_USER_LIST"
  printf 'file:///x/core.git  core\n' > "$GITSRC_SYSTEM_LIST"
  PPM_STATE_HOME="$XDG_STATE_HOME/ppm"
  PPM_INSTALLED_DIR="$PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$PPM_INSTALLED_DIR"
  export ANFS_LOG=off ANFS_EVENTS=off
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
  source "$lib/upgrade.sh"

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { [[ -d "$ANFS_SOURCES_HOME/$1/packages" ]]; }
  update_ppm_if_needed() { echo "pull" >> "$LOG"; }
  update_brew_if_needed() { echo "brew update (if needed)" >> "$LOG"; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }
  brew_is_owner() { [[ "${NOT_OWNER:-0}" != 1 ]]; }
  brew_owner() { echo admin; }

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
  macos: [ghostty]
  linux: [ghostty]"
  pkg core other 0.1.0 "brew: [jq]"
  run cmd_install core/app core/other
  [ "$status" -eq 0 ]
  : > "$LOG"
}

# pkg <repo> <name> <version> [package.yml lines]
pkg() {
  mkdir -p "$ANFS_SOURCES_HOME/$1/packages/$2"
  printf 'version: %s\n%s\n' "$3" "${4:-}" > "$ANFS_SOURCES_HOME/$1/packages/$2/package.yml"
}
file() { mkdir -p "$(dirname "$ANFS_SOURCES_HOME/$1/packages/$2/home/$3")"; printf '%s\n' "$4" > "$ANFS_SOURCES_HOME/$1/packages/$2/home/$3"; }
bump() { sed -i.bak "s/^version: .*/version: $3/" "$ANFS_SOURCES_HOME/$1/packages/$2/package.yml"; }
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
  cat > "$ANFS_SOURCES_HOME/core/packages/$1/install.sh" <<HOOK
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

@test "-n: a line per thing waiting, with the package that brought it; nothing changed or asked to change" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0
brew wget 1.0 1.1
cask ghostty 1.0 1.1
E
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  bump core app 0.2.0
  local before
  before=$(tracker core/app)
  dry_run=true run cmd_upgrade
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "3 packages checked: 4 upgrades waiting (-n: nothing is changed)" ]]
  [[ "$output" == *"  core/app      outdated   0.1.0 → 0.2.0"* ]]
  [[ "$output" == *"  podman        outdated   5.6.1 → 5.7.0 (brew, core/base)"* ]]
  [[ "$output" == *"  ghostty       outdated   1.0 → 1.1 (cask, core/app)"* ]]
  [[ "$output" == *"  node          outdated   22.1.0 → 22.2.0 (mise, core/base)"* ]]
  [[ "${lines[-1]}" == "next: ppm upgrade" ]]
  # brew software no package declares is brew's
  [[ "$output" != *wget* ]]
  # read-only only: no pull, no brew update, no upgrade
  [ "$(sort -u "$LOG")" = "$(printf 'brew outdated --json=v2\nmise outdated --json node')" ]
  [ "$(tracker core/app)" = "$before" ]
}

@test "a run: the package installed again first, then one brew upgrade, one cask upgrade, one mise upgrade; each recorded" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0
brew bat 0.26 0.27
cask ghostty 1.0 1.1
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
  [[ "$output" == *"  ghostty       upgraded   1.0 → 1.1 (cask, core/app)"* ]]
  [[ "$output" == *"  node          upgraded   22.1.0 → 22.2.0 (mise, core/base)"* ]]
  [[ "${lines[-1]}" == "Upgraded 5"* ]]
  # the order, and only the declared formulas
  grep -q "^pull$" "$LOG"
  grep -qx "brew upgrade --yes --formula podman bat" "$LOG"
  grep -qx "brew upgrade --yes --cask ghostty" "$LOG"
  grep -qx "mise upgrade node" "$LOG"
  ! grep -q "upgrade.*wget" "$LOG"
  # the record: the version upgraded to and when, in the tracker of the package that brought it
  [ "$(yq -r '.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 0.1.1 ]
  [ "$(yq -r '.upgraded.brew.podman.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 5.7.0 ]
  [[ "$(yq -r '.upgraded.brew.podman.at' "$PPM_INSTALLED_DIR/core/base.yml")" == 20*Z ]]
  [ "$(yq -r '.upgraded.mise.node.version' "$PPM_INSTALLED_DIR/core/base.yml")" = 22.2.0 ]
  [ "$(yq -r '.upgraded.cask.ghostty.version' "$PPM_INSTALLED_DIR/core/app.yml")" = 1.1 ]
  # brew's and mise's own output is the run's log's
  grep -q "== brew upgrade: brew upgrade --yes --formula podman bat" "$ANFS_STATE_HOME"/runs/*.log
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
  [[ "$output" == *"podman"*"(brew, core/base)"* ]]
  [[ "$output" != *jq* ]]
  [[ "${lines[-1]}" == "next: ppm upgrade app" ]]
  dry_run=true run cmd_upgrade core/other
  [[ "$output" == *"jq "*"1.6 → 1.7 (brew, core/other)"* ]]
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
  [[ "$output" == *"  podman        pinned     5.6.1, 5.7.0 waits (brew pin, core/base)"* ]]
  run cmd_upgrade
  [ "$status" -eq 0 ]
  grep -qx "brew upgrade --yes --formula bat" "$LOG"
  [[ "$output" == *"pinned"* ]]
}

@test "--greedy: brew is asked with --greedy, for outdated and the cask upgrade" {
  brew_outdated > "$STATE/brew.json" <<< "cask ghostty 1.0 1.1"
  CLI_OPT[greedy]=true
  run cmd_upgrade
  [ "$status" -eq 0 ]
  grep -qx "brew outdated --json=v2 --greedy" "$LOG"
  grep -qx "brew upgrade --yes --cask --greedy ghostty" "$LOG"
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

@test "not Homebrew's owner: the formulas are skipped, the owner named, exit 1; mise still upgraded" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  mise_outdated > "$STATE/mise.json" <<< "node 22.1.0 22.2.0"
  NOT_OWNER=1 run cmd_upgrade
  [ "$status" -eq 1 ]
  ! grep -q "^brew upgrade" "$LOG"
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
  [[ "$output" == *"  vendor        outdated   0.1.23 → 0.1.24 (hook, core/tool)"* ]]
  ! grep -q "upgrade tool" "$LOG"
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
  ! grep -q "upgrade tool" "$LOG"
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
  printf 'upgrade_%s() { echo "upgrade plain" >> "$LOG"; }\n' "$(os)" > "$ANFS_SOURCES_HOME/core/packages/plain/install.sh"
  run cmd_install core/plain
  : > "$LOG"
  dry_run=true run cmd_upgrade plain
  [[ "$output" == *"  core/plain    hook       its upgrade hook runs (it has no upgrade_check)"* ]]
  ! grep -q "upgrade plain" "$LOG"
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
  echo 'post_install() { echo "post_install" >> "$LOG"; }' > "$ANFS_SOURCES_HOME/core/packages/other/install.sh"
  run cmd_upgrade other
  [ "$status" -eq 0 ]
  ! grep -q post_install "$LOG"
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
  ! grep -q "^apt" "$LOG"

  platform() { echo debian; }
  printf 'curl/stable 8.1 amd64 [upgradable from: 8.0]\nzlib1g/stable 1.3 amd64 [upgradable from: 1.2]\n' > "$STATE/apt.list"
  dry_run=true run cmd_upgrade
  [[ "$output" == *"  system        outdated   2 packages (apt)"* ]]
  ! grep -q "apt-get\|^sudo" "$LOG"
  run cmd_upgrade
  [ "$status" -eq 0 ]
  [[ "$output" == *"  system        upgraded   2 packages (apt)"* ]]
  grep -q "apt-get update -qq" "$LOG"
  grep -q "apt-get upgrade -y" "$LOG"
  # without --system, apt is never asked
  : > "$LOG"
  CLI_OPT[system]=false
  dry_run=true run cmd_upgrade
  ! grep -q "^apt" "$LOG"
}

@test "ppm show says what was upgraded and when" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  run cmd_upgrade
  run cmd_show core/base
  [[ "$output" == *$'\n\nUpgraded:\n  - podman 5.7.0 (brew, 20'* ]]
}

@test "the command: its help fits 80 columns, and it is in the bare help" {
  mkdir -p "$HOME/.local/lib"
  ln -s "$BATS_TEST_DIRNAME/../../anfs/home/.local/lib/anfs" "$HOME/.local/lib/anfs"
  ln -s "$BATS_TEST_DIRNAME/../home/.local/lib/ppm" "$HOME/.local/lib/ppm"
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
