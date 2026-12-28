#!/usr/bin/env bats
# anfs's own formulas in a package's brew: (lib/ppm/anfs.sh, ppm_anfs_brew_own; anfs-k61py, the
# fleet door; the names, anfs-mku3m): anfs/fleet names the anfs-fleet formula, anfs/agents the
# anfs-agents one, so another door comes with its package. Homebrew's to install only where this anfs is Homebrew's: from a checkout
# (this one) ppm leaves them out and says so, and the install goes on; from a Homebrew keg (a fake
# one, as anfs-upgrade.bats makes it) they are brewed with the rest. brew is a stub that logs;
# nothing is installed for real. The real ppm in a temp HOME, one local source (t).
# Run: bats packages/ppm/tests/door-formulas.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB BIN_DIR ANFS_PACKAGE_ROOT "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}" "${!ANFS_WSM_@}"

load ../../core/tests/not

setup() {
  DISTRO="$(cd "$BATS_TEST_DIRNAME/../../../distro" && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  LOG="$T/calls.log"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources/t" "$T/bin" "$T/brew/opt"
  : > "$LOG"
  local t
  for t in yq jq bash git; do ln -s "$(command -v "$t")" "$T/bin/$t"; done
  # launchctl and systemctl never reach the service manager
  for t in launchctl systemctl; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$t"; chmod +x "$T/bin/$t"; done
  # brew: logs; its prefix the fake one (a keg's anfs is under its Cellar)
  printf '#!/bin/sh\necho "brew $*" >> "%s"\ncase "$1" in --prefix) echo "%s/brew" ;; esac\nexit 0\n' "$LOG" "$T" > "$T/bin/brew"
  chmod +x "$T/bin/brew"
  SRC="$T/srcs/t"
  mkdir -p "$SRC/packages/door" "$SRC/packages/other"
  ln -s "$SRC" "$HOME/.local/share/anfs/sources/t/anfs"
  printf 'organizations:\n  t: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
  # a door's package, as anfs/fleet's brew: names its formula, with another tap's formula beside it
  printf 'version: 1.0.0\nbrew: [anfs-io/tap/anfs-fleet, acme/tap/anfs-test-formula-zz]\n' > "$SRC/packages/door/package.yml"
  printf 'version: 1.0.0\nbrew: [anfs-io/tap/anfs-agents]\n' > "$SRC/packages/other/package.yml"
  # ppm install's own daily brew update just ran (its stamp)
  mkdir -p "$HOME/.cache/anfs/tools/ppm" && date +%s > "$HOME/.cache/anfs/tools/ppm/brew_last_update"
}

# <ppm> [args...]: that ppm in a clean environment (no ANFS_LIB: it finds its own lib), no terminal
run_ppm() {
  local ppm="$1"
  shift
  run timeout 120 env -i _ANFS_MACHINE_DEFAULT= HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER="$(id -un)" \
    TMPDIR="$T" LC_ALL=C ANFS_LOG=off ANFS_EVENT_LOG=off _PPM_PULL=off HOMEBREW_NO_AUTO_UPDATE=1 "$ppm" "$@" </dev/null
}

# A Homebrew keg of anfs-core whose ppm is this checkout's (anfs-upgrade.bats's mkkeg, at one version)
brew_keg() {
  local k="$T/brew/Cellar/anfs-core/0.51.0" f
  mkdir -p "$k/bin" "$k/lib/anfs"
  ln -s "$DISTRO/bin/ppm" "$k/bin/ppm"
  ln -s "$DISTRO/lib/ppm" "$k/lib/ppm"
  for f in "$DISTRO"/lib/anfs/*; do [[ "${f##*/}" == VERSION ]] || ln -s "$f" "$k/lib/anfs/"; done
  echo 0.51.0 > "$k/lib/anfs/VERSION"
  ln -sfn ../Cellar/anfs-core/0.51.0 "$T/brew/opt/anfs-core"
  BREW_PPM="$T/brew/opt/anfs-core/bin/ppm"
}

# A Homebrew prefix this user owns, for brew_require_owner (the formulas really missing from it)
owns_brew() {
  local p
  for p in /opt/homebrew /home/linuxbrew/.linuxbrew; do
    [ -x "$p/bin/brew" ] || continue
    [ ! -e "$p/opt/fleet" ] && [ ! -e "$p/opt/anfs-test-formula-zz" ] || return 1
    [ "$(stat -f %Su "$p/Homebrew" 2>/dev/null || stat -c %U "$p/Homebrew" 2>/dev/null || stat -f %Su "$p" 2>/dev/null || stat -c %U "$p")" = "$(id -un)" ] && return 0
  done
  return 1
}

@test "ppm_anfs_brew_own: anfs's formulas left out unless this anfs is Homebrew's; the rest kept; how asked only for them" {
  source "$DISTRO/lib/ppm/anfs.sh"
  local asked=0
  ppm_anfs_how() { asked=$((asked + 1)); _PPM_ANFS_HOW="$HOW"; }
  HOW=checkout ppm_anfs_brew_own gum acme/tap/x anfs-io/tap/anfs-fleet anfs-io/tap/anfs-agents anfs-io/tap/anfs-core
  [ "$REPLY" = "$(printf '%s\n' gum acme/tap/x)" ]
  [ "$PPM_ANFS_LEFT" = "anfs-io/tap/anfs-fleet anfs-io/tap/anfs-agents anfs-io/tap/anfs-core" ]
  [ "$asked" -eq 1 ]
  HOW="" ppm_anfs_brew_own anfs-io/tap/anfs-agents
  [ -z "$REPLY" ] && [ "$PPM_ANFS_LEFT" = anfs-io/tap/anfs-agents ]
  HOW=brew ppm_anfs_brew_own gum anfs-io/tap/anfs-fleet
  [ "$REPLY" = "$(printf '%s\n' gum anfs-io/tap/anfs-fleet)" ] && [ -z "$PPM_ANFS_LEFT" ]
  # the doors by their names before anfs-mku3m (a package not upgraded yet) are anfs's too
  HOW=checkout ppm_anfs_brew_own anfs-io/tap/anfs anfs-io/tap/fleet
  [ -z "$REPLY" ] && [ "$PPM_ANFS_LEFT" = "anfs-io/tap/anfs anfs-io/tap/fleet" ]
  # none of anfs's: how is never asked (no brew --prefix, no sources read)
  asked=0
  HOW=checkout ppm_anfs_brew_own gum fleet anfs-io/tap/fleetx
  [ "$asked" -eq 0 ] && [ "$REPLY" = "$(printf '%s\n' gum fleet anfs-io/tap/fleetx)" ]
}

@test "from a checkout: the door's formula is not brewed, said; the other tap's is; the install goes on" {
  owns_brew || skip "no Homebrew prefix this user owns, without the test formulas"
  run_ppm "$DISTRO/bin/ppm" install -y t/door
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Not brewed: anfs-io/tap/anfs-fleet. This anfs runs from"*"not Homebrew"* ]]
  grep -qx "brew install --yes acme/tap/anfs-test-formula-zz" "$LOG"
  not grep -q "anfs-io/tap" "$LOG"
  [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/door.yml" ]
  # nothing recorded for it: a remove uninstalls nothing of anfs's
  not grep -q "anfs-io/tap/anfs-fleet" "$HOME/.local/state/anfs/tools/ppm/installed/t/door.yml"
}

@test "from a checkout: a package whose only brew: is anfs's formula installs with no brew call" {
  run_ppm "$DISTRO/bin/ppm" install -y t/other
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Not brewed: anfs-io/tap/anfs-agents."* ]]
  not grep -q "^brew install" "$LOG"
  not grep -q "^brew trust" "$LOG"
  [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/other.yml" ]
}

@test "from a Homebrew keg: the door's formula is brewed with the rest, its tap trusted first, and recorded" {
  owns_brew || skip "no Homebrew prefix this user owns, without the test formulas"
  brew_keg
  run_ppm "$BREW_PPM" install -y t/door
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"Not brewed"* ]]
  grep -qx "brew install --yes anfs-io/tap/anfs-fleet acme/tap/anfs-test-formula-zz" "$LOG"
  grep -qx "brew trust anfs-io/tap" "$LOG"
  [ "$(yq -r '.installed_deps.brew | join(" ")' "$HOME/.local/state/anfs/tools/ppm/installed/t/door.yml")" = "anfs-io/tap/anfs-fleet acme/tap/anfs-test-formula-zz" ]
}

@test "ppm software list from a checkout: anfs's formula is not a missing row" {
  run_ppm "$DISTRO/bin/ppm" install -y t/other
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run_ppm "$DISTRO/bin/ppm" software list --json
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *'"anfs"'* ]] || { echo "$output"; return 1; }
}

@test "ppm install -n: a layer's install_check lines are the plan's hook lines; nothing runs, nothing changes" {
  mkdir -p "$SRC/packages/hooked"
  printf 'version: 1.0.0\n' > "$SRC/packages/hooked/package.yml"
  printf 'install_check() { echo "stm install t/stack (its post_install)"; }\npost_install() { touch "%s/ran"; }\n' "$T" > "$SRC/packages/hooked/install.sh"
  run_ppm "$DISTRO/bin/ppm" install -n t/hooked
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Install t/hooked"*"hook      stm install t/stack (its post_install)"* ]]
  [ ! -e "$T/ran" ] && [ ! -e "$HOME/.local/state/anfs/tools/ppm/installed/t/hooked.yml" ]
  # none: no hook line
  run_ppm "$DISTRO/bin/ppm" install -n t/other
  [ "$status" -eq 0 ] && [[ "$output" != *"hook "* ]]
}
