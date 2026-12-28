#!/usr/bin/env bats
# ppm install of a package whose meta.anfs.min is above this anfs (lib/ppm/anfs.sh, anfs-flywa):
# the upgrade offered where it is available (-y: unasked; no terminal: 77), done the way this anfs
# was installed, and the new ppm run with the same arguments, once. Two installs, both fakes in a
# temp HOME: a Homebrew keg (brew is a stub that logs, and its upgrade makes the next keg), and a
# checkout of the source anfs/kernel (a clone of a local bare repo whose main is ahead; anfs is a
# stub whose source pull pulls it). Nothing calls the real brew or touches the real install.
# Run: bats packages/ppm/tests/anfs-upgrade.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB BIN_DIR ANFS_PACKAGE_ROOT "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}" "${!ANFS_WSM_@}"

load ../../core/tests/not

setup() {
  DISTRO="$(cd "$BATS_TEST_DIRNAME/../../../distro" && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  KERNEL="$SOURCES/anfs/kernel"
  LOG="$T/calls.log"
  mkdir -p "$HOME/.config/anfs" "$SOURCES/anfs" "$T/bin" "$T/brew/opt"
  : > "$LOG"
  local t
  for t in yq jq bash git; do ln -s "$(command -v "$t")" "$T/bin/$t"; done
  printf 'organizations:\n  anfs: {resolve: auto, sources: {kernel: {origin: "file://%s/origin.git"}}}\n' "$T" > "$HOME/.config/anfs/machine.yml"

  # the kernel: anfs 0.50.0 here, 0.51.0 on its origin's main; anfs/widget needs 0.51.0
  git init -q -b main "$T/work"
  mkdir -p "$T/work/releases/anfs" "$T/work/packages/core" "$T/work/packages/widget" "$T/work/distro/bin" "$T/work/distro/lib"
  ln -s "$DISTRO/bin/ppm" "$T/work/distro/bin/ppm"
  # its library: this checkout's, less its VERSION (anfs's version: the kernel's own, 0.50.0)
  mkdir -p "$T/work/distro/lib/anfs"
  for t in "$DISTRO"/lib/anfs/*; do [[ "${t##*/}" == VERSION ]] || ln -s "$t" "$T/work/distro/lib/anfs/"; done
  ln -s "$DISTRO/lib/ppm" "$T/work/distro/lib/ppm"
  printf '#!/bin/sh\necho "anfs $*" >> "%s"\n[ "$1 $2" != "source pull" ] || git -C "%s" pull -q --ff-only\n' "$LOG" "$KERNEL" > "$T/work/distro/bin/anfs"
  chmod +x "$T/work/distro/bin/anfs"
  echo 'version: 0.50.0' > "$T/work/releases/anfs/release.yml"
  echo 0.50.0 > "$T/work/distro/lib/anfs/VERSION"
  echo 'version: 0.50.0' > "$T/work/packages/core/package.yml"
  printf 'version: 1.0.0\nmeta: {anfs: {min: 0.51.0}}\n' > "$T/work/packages/widget/package.yml"
  git -C "$T/work" add -A && git -C "$T/work" -c user.name=t -c user.email=t@t commit -qm 0.50.0
  git -C "$T/work" tag v0.50.0
  git clone -q --bare "$T/work" "$T/origin.git"
  git clone -q "file://$T/origin.git" "$KERNEL"
  echo 'version: 0.51.0' > "$T/work/releases/anfs/release.yml"
  echo 0.51.0 > "$T/work/distro/lib/anfs/VERSION"
  git -C "$T/work" -c user.name=t -c user.email=t@t commit -qam 0.51.0
  git -C "$T/work" push -q "$T/origin.git" main

  # the Homebrew keg of anfs 0.50.0, and the one brew upgrade makes (0.51.0)
  printf '#!/bin/sh\nk="%s/brew/Cellar/anfs-core/$1"\nmkdir -p "$k/bin" "$k/lib/anfs"\nln -s "%s/bin/ppm" "$k/bin/ppm"\nln -s "%s/lib/ppm" "$k/lib/ppm"\nfor f in "%s"/lib/anfs/*; do [ "${f##*/}" = VERSION ] || ln -s "$f" "$k/lib/anfs/"; done\necho "$1" > "$k/lib/anfs/VERSION"\nprintf '"'"'#!/bin/sh\\necho "keg-anfs $*" >> "%s"\\n'"'"' > "$k/bin/anfs"\nchmod +x "$k/bin/anfs"\nln -sfn "../Cellar/anfs-core/$1" "%s/brew/opt/anfs-core"\n' \
    "$T" "$DISTRO" "$DISTRO" "$DISTRO" "$LOG" "$T" > "$T/mkkeg"
  chmod +x "$T/mkkeg"
  echo 0.51.0 > "$T/tap-version"
  printf '#!/bin/sh\necho "brew $*" >> "%s"\ncase "$1" in\n  --prefix) echo "%s/brew" ;;\n  info) printf '"'"'{"formulae":[{"versions":{"stable":"%%s"}}]}\\n'"'"' "$(cat "%s/tap-version")" ;;\n  upgrade) "%s/mkkeg" 0.51.0 ;;\n  update) [ ! -f "%s/tap-after" ] || cp "%s/tap-after" "%s/tap-version" ;;\nesac\nexit 0\n' \
    "$LOG" "$T" "$T" "$T" "$T" "$T" "$T" > "$T/bin/brew"
  chmod +x "$T/bin/brew"
}

# <ppm> [args...]: that ppm in a clean environment (no ANFS_LIB: it finds its own lib), no pull
# of the sources (the kernel stays behind its origin), no terminal. LC_ALL=C: with no locale at all,
# Homebrew's bash 5.3 on macOS 27 now and then dies in a subshell's setlocale (lib/anfs/version.sh's
# local LC_ALL=C), and a version compare comes back empty
run_ppm() {
  local ppm="$1"
  shift
  run timeout 120 env -i _ANFS_MACHINE_DEFAULT= HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER="$(id -un)" \
    TMPDIR="$T" LC_ALL=C ANFS_LOG=off ANFS_EVENT_LOG=off _PPM_PULL=off ${UPGRADED:+_PPM_ANFS_UPGRADE_RUN="$UPGRADED"} "$ppm" "$@" </dev/null
}

# the keg of 0.50.0; ppm install's own daily brew update just ran (its stamp), so only the
# upgrade's own runs one
brew_keg() {
  "$T/mkkeg" 0.50.0
  BREW_PPM="$T/brew/opt/anfs-core/bin/ppm"
  mkdir -p "$HOME/.cache/anfs/tools/ppm" && date +%s > "$HOME/.cache/anfs/tools/ppm/brew_last_update"
}
installed() { [ -f "$HOME/.local/state/anfs/tools/ppm/installed/anfs/$1.yml" ]; }
count() { grep -c "$1" "$LOG" || true; }

@test "brew: -y upgrades the formula, then the new ppm installs the package, once" {
  brew_keg
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 0 ]
  [[ "$output" == *"Upgrading anfs 0.50.0 → 0.51.0 (brew upgrade anfs-io/tap/anfs-core)"* ]]
  [ "$(count '^brew upgrade anfs-io/tap/anfs-core$')" -eq 1 ]
  installed widget
  [ "$(readlink "$T/brew/opt/anfs-core")" = ../Cellar/anfs-core/0.51.0 ]
  not grep -q '^anfs source pull' "$LOG"
}

@test "brew: the anfs-agents formula installed over anfs-core is upgraded with it, in one brew upgrade" {
  brew_keg
  mkdir -p "$T/brew/Cellar/anfs-agents/0.50.0" && ln -sfn ../Cellar/anfs-agents/0.50.0 "$T/brew/opt/anfs-agents"
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 0 ]
  [[ "$output" == *"(brew upgrade anfs-io/tap/anfs-core anfs-io/tap/anfs-agents)"* ]]
  [ "$(count '^brew upgrade anfs-io/tap/anfs-core anfs-io/tap/anfs-agents$')" -eq 1 ]
  # the tap trusted, once, first: Homebrew refuses a new dependency from an untrusted tap
  [ "$(count '^brew trust anfs-io/tap$')" -eq 1 ]
  installed widget
}

@test "brew: no terminal and no -y is 77 with the question; nothing upgraded" {
  brew_keg
  run_ppm "$BREW_PPM" install anfs/widget
  [ "$status" -eq 77 ]
  [[ "$output" == *"anfs/widget needs anfs 0.51.0 or later"*"the upgrade to anfs 0.51.0 is: brew upgrade anfs-io/tap/anfs-core"*"pass -y"* ]]
  not grep -q '^brew upgrade' "$LOG"
  not installed widget
}

@test "brew: the tap's formula too old: -y runs brew update and looks again; still too old, stopped saying why" {
  brew_keg
  echo 0.50.5 > "$T/tap-version"
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 1 ]
  [[ "$output" == *"this anfs is 0.50.0"*"anfs/widget needs anfs 0.51.0 or later"*"no upgrade: the newest anfs there is 0.50.5 (the tap's formula, after brew update)"* ]]
  [[ "$output" == *"brew upgrade anfs-io/tap/anfs-core"* ]]
  grep -qx 'brew update' "$LOG"
  not grep -q '^brew upgrade' "$LOG"
}

@test "brew: the tap's formula too old: no terminal asks for the brew update (77); -y updates, finds it, upgrades" {
  brew_keg
  echo 0.50.5 > "$T/tap-version"
  echo 0.51.0 > "$T/tap-after"
  run_ppm "$BREW_PPM" install anfs/widget
  [ "$status" -eq 77 ]
  [[ "$output" == *"the tap's formula is 0.50.5; a brew update may bring a newer one"*"pass -y"* ]]
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 0 ]
  [ "$(count '^brew upgrade anfs-io/tap/anfs-core$')" -eq 1 ]
  installed widget
}

@test "brew: a door's keg by its name before anfs-mku3m (opt/anfs, opt/fleet: not migrated yet) is upgraded by its new name" {
  brew_keg
  mkdir -p "$T/brew/Cellar/anfs/0.50.0" "$T/brew/Cellar/fleet/0.50.0"
  ln -sfn ../Cellar/anfs/0.50.0 "$T/brew/opt/anfs" && ln -sfn ../Cellar/fleet/0.50.0 "$T/brew/opt/fleet"
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(count '^brew upgrade anfs-io/tap/anfs-core anfs-io/tap/anfs-agents anfs-io/tap/anfs-fleet$')" -eq 1 ]
  installed widget
}

@test "ppm upgrade, a brew upgrade by hand before: the source core moves from the older release's tag to the installed one's" {
  printf 'organizations:\n  anfs: {resolve: auto, sources: {kernel: {origin: "file://%s/origin.git", ref: v0.50.0}}}\n' "$T" > "$HOME/.config/anfs/machine.yml"
  "$T/mkkeg" 0.51.0
  BREW_PPM="$T/brew/opt/anfs-core/bin/ppm"
  run_ppm "$BREW_PPM" upgrade
  grep -qx 'keg-anfs source update anfs/kernel ref=v0.51.0' "$LOG" || { echo "$output"; cat "$LOG"; false; }
  grep -qx 'keg-anfs source pull anfs/kernel' "$LOG"
  [[ "$output" == *"anfs/kernel follows v0.51.0 now (it followed v0.50.0)"* ]]
  # a ref the person set to a branch, or a newer tag, is theirs
  for ref in main v0.52.0; do
    : > "$LOG"
    printf 'organizations:\n  anfs: {resolve: auto, sources: {kernel: {origin: "file://%s/origin.git", ref: %s}}}\n' "$T" "$ref" > "$HOME/.config/anfs/machine.yml"
    run_ppm "$BREW_PPM" upgrade
    not grep -q 'source update' "$LOG"
  done
}

@test "brew: the source core follows a tag: moved to the new release's after the upgrade" {
  printf 'organizations:\n  anfs: {resolve: auto, sources: {kernel: {origin: "file://%s/origin.git", ref: v0.50.0}}}\n' "$T" > "$HOME/.config/anfs/machine.yml"
  brew_keg
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 0 ]
  grep -qx 'keg-anfs source update anfs/kernel ref=v0.51.0' "$LOG"
  grep -qx 'keg-anfs source pull anfs/kernel' "$LOG"
  [[ "$output" == *"anfs/kernel follows v0.51.0 now"* ]]
  installed widget
}

@test "a version compare that gives nothing refuses (fails closed), naming it" {
  brew_keg
  mkdir -p "$HOME/.local/lib/ppm.d/stub"
  echo 'anfs_version_cmp() { :; }' > "$HOME/.local/lib/ppm.d/stub/cmp.sh"
  run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not compare anfs versions 0.50.0 and 0.51.0"* ]]
  not grep -q '^brew upgrade' "$LOG"
  not installed widget
}

@test "checkout: -y updates the source, installs anfs/core, then the new ppm installs the package, once" {
  run_ppm "$KERNEL/distro/bin/ppm" install -y anfs/widget
  [ "$status" -eq 0 ]
  [[ "$output" == *"Upgrading anfs 0.50.0 → 0.51.0 (anfs source pull anfs/kernel && ppm install anfs/core)"* ]]
  [[ "$output" == *"next: ppm upgrade"* ]]
  [ "$(count '^anfs source pull anfs/kernel$')" -eq 1 ]
  grep -qx 'version: 0.51.0' "$KERNEL/releases/anfs/release.yml"
  installed core
  installed widget
  not grep -q '^brew upgrade' "$LOG"
}

@test "checkout: the hint is never brew's; no terminal is 77; -n changes nothing" {
  run_ppm "$KERNEL/distro/bin/ppm" install anfs/widget
  [ "$status" -eq 77 ]
  [[ "$output" == *"the upgrade to anfs 0.51.0 is: anfs source pull anfs/kernel && ppm install anfs/core"* ]]
  [[ "$output" != *"brew upgrade"* ]]
  run_ppm "$KERNEL/distro/bin/ppm" install -n anfs/widget
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs/widget needs anfs 0.51.0 or later"*"anfs source pull anfs/kernel && ppm install anfs/core"* ]]
  [[ "$output" != *"brew upgrade"* ]]
  [ "$(count '^anfs source pull')" -eq 0 ]
}

@test "checkout: the source's main is not new enough: stopped, saying why" {
  echo 'version: 0.50.1' > "$T/work/releases/anfs/release.yml"
  echo 0.50.1 > "$T/work/distro/lib/anfs/VERSION"
  git -C "$T/work" -c user.name=t -c user.email=t@t commit -qam 0.50.1
  git -C "$T/work" push -q "$T/origin.git" main
  run_ppm "$KERNEL/distro/bin/ppm" install -y anfs/widget
  [ "$status" -eq 1 ]
  [[ "$output" == *"no upgrade: the newest anfs there is 0.50.1 (anfs/kernel's upstream)"* ]]
  [ "$(count '^anfs source pull')" -eq 0 ]
}

@test "the run an upgrade made never upgrades again" {
  brew_keg
  UPGRADED=0.51.0 run_ppm "$BREW_PPM" install -y anfs/widget
  [ "$status" -eq 1 ]
  [[ "$output" == *"an upgrade to 0.51.0 ran, and this is still 0.50.0"* ]]
  not grep -q '^brew upgrade' "$LOG"
}
