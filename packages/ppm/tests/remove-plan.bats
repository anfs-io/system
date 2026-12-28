#!/usr/bin/env bats
# ppm remove's plan (-n, and before the question) and brew's autoremove (anfs-zcfzt): the plan names
# each package, the links it takes away, the software that goes or stays and why, and what brew's
# autoremove would take after it; -n changes nothing; the real run's brew runs with autoremove off
# (HOMEBREW_NO_AUTOREMOVE=1) and names what it would take; the run ends saying how to put it back.
# The real ppm in a temp $HOME, its libraries from this clone, one local source (t); brew is a
# stub that logs, and whose autoremove (when it is not turned off) would take libgit2 and libiconv.
# Run: bats packages/ppm/tests/remove-plan.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset BIN_DIR ANFS_PACKAGE_ROOT "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}" "${!ANFS_WSM_@}" "${!HOMEBREW_@}"

load ../../core/tests/not

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PPM="$PKGS/../distro/bin/ppm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$T/bin"
  ANFS_LIB="$(cd "$PKGS/../distro/lib/anfs" && pwd)"
  ln -s "$(command -v yq)" "$T/bin/yq"
  ln -s "$(command -v bash)" "$T/bin/bash"
  # mise: installs nothing (the tools a package's config names are never uninstalled by ppm)
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/mise" && chmod +x "$T/bin/mise"
  LOG="$T/brew.log"
  # brew: logs each call with whether autoremove is off; a dry run says what it would take
  cat > "$T/bin/brew" <<EOF
#!/bin/sh
echo "brew \$* autoremove=\${HOMEBREW_NO_AUTOREMOVE:+off}" >> "$LOG"
cascade() { printf '==> Would autoremove 2 unneeded formulae:\nlibgit2\nlibiconv\n'; }
case "\$1 \$2" in
  "uninstall --dry-run") shift 2; for f in "\$@"; do echo "Would uninstall \$f 1.0"; done
    [ -n "\${HOMEBREW_NO_AUTOREMOVE:-}" ] || cascade ;;
  "autoremove --dry-run") cascade ;;
  uninstall*) [ -n "\${HOMEBREW_NO_AUTOREMOVE:-}" ] || echo "AUTOREMOVED libgit2 libiconv" >> "$LOG" ;;
esac
exit 0
EOF
  chmod +x "$T/bin/brew"
  SRC="$T/srcs/t"
  mkdir -p "$SRC/packages"
  mkdir -p "$HOME/.local/share/anfs/sources/t" && ln -s "$SRC" "$HOME/.local/share/anfs/sources/t/anfs"
  printf 'organizations:\n  t: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
  # dev: a command, a mise config, a formula ppm installs for it, and one it shares with other
  pkg dev 'version: 1.0.0
brew: [anfs-test-bats-zz, anfs-test-shared-zz]'
  put dev .local/bin/dev '#!/bin/sh'
  put dev .config/mise/conf.d/dev.toml '[tools]
"npm:bats" = "latest"'
  printf 'remove_macos() { :; }\nremove_linux() { :; }\n' > "$SRC/packages/dev/install.sh"
  pkg other 'version: 1.0.0
brew: [anfs-test-shared-zz]'
}

pkg() { mkdir -p "$SRC/packages/$1"; printf '%s\n' "$2" > "$SRC/packages/$1/package.yml"; }
put() { mkdir -p "$(dirname "$SRC/packages/$1/home/$2")"; printf '%s\n' "$3" > "$SRC/packages/$1/home/$2"; }

# ppm in a clean environment: HOME and its XDG dirs the temp ones, brew the stub
ppm() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="$ANFS_LIB" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER="$(id -un)" TMPDIR="$T" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" \
    ANFS_LOG=off ANFS_EVENT_LOG=off _PPM_PULL=off ${AUTOREMOVE:+ANFS_PPM_BREW_AUTOREMOVE=$AUTOREMOVE} "$PPM" "$@" </dev/null
}

# ppm uninstalls formulae only as Homebrew's owner: a prefix this user owns
brew_owned() {
  local p
  for p in /opt/homebrew /home/linuxbrew/.linuxbrew; do
    [ -x "$p/bin/brew" ] || continue
    [ "$(stat -f %Su "$p" 2>/dev/null || stat -c %U "$p")" = "$(id -un)" ] && return 0
  done
  return 1
}

# the home and ppm's records, as one listing: what -n must leave as it was (anfs's caches of what
# it read, its kinds and its lists, aside)
state() { (cd "$HOME" && find . \( -path ./.local/share/anfs -o -path ./.cache -o -path ./.local/state/anfs \) -prune -o -print | LC_ALL=C sort | while IFS= read -r p; do printf '%s %s\n' "$p" "$(readlink "$p" 2>/dev/null; [ -f "$p" ] && cksum < "$p")"; done); }

installed() {
  ppm install t/dev t/other >/dev/null
  [ -L "$HOME/.local/bin/dev" ] && [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/dev.yml" ]
  : > "$LOG"
}

@test "remove -n: the plan, brew's cascade included, and nothing changed" {
  brew_owned || skip "no Homebrew prefix this user owns"
  installed
  before=$(state)
  run ppm remove -n t/dev
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for ppm remove t/dev; nothing is changed (-n):"* ]]
  [[ "$output" == *"Remove t/dev"* ]]
  [[ "$output" == *"unlink   ~/.local/bin/dev"* ]]
  [[ "$output" == *"run      its hooks: remove_$( [ "$(uname)" = Darwin ] && echo macos || echo linux)"* ]]
  [[ "$output" == *"remove   brew anfs-test-bats-zz: ppm installed it for t/dev, and no other installed package asks for it"* ]]
  [[ "$output" == *"keep     brew anfs-test-shared-zz: t/other asks for it too"* ]]
  [[ "$output" == *"keep     mise npm:bats: installed by mise, which ppm does not uninstall"* ]]
  [[ "$output" == *"brew autoremove would then take: libgit2, libiconv (no longer needed); ppm leaves them installed"* ]]
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  # brew was asked only for its dry run, with autoremove on for it (so it says the cascade)
  [ "$(cat "$LOG")" = "brew uninstall --dry-run anfs-test-bats-zz autoremove=" ]
  [ "$(state)" = "$before" ]
  run ppm remove --dry-run t/dev
  [ "$status" -eq 0 ] && [[ "$output" == *"Nothing is changed (-n)"* ]]
  [ "$(state)" = "$before" ]
}

@test "remove -n of what an installed package depends on: refused in the plan too, nothing written" {
  pkg lib 'version: 1.0.0'
  put lib .local/bin/lib '#!/bin/sh'
  pkg app 'version: 1.0.0
depends: [t/lib]'
  ppm install t/app >/dev/null
  ppm install --by stack:x t/lib >/dev/null
  before=$(state)
  run ppm remove -n t/lib
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # asked for by a stack and by t/app: the plan keeps it, and writes nothing (the run drops the claim)
  [[ "$output" == *"keep   t/lib: still asked for by "* ]]
  [[ "$output" != *"Remove t/lib"* ]]
  [ "$(state)" = "$before" ]
  ppm remove -y --by stack:x t/lib >/dev/null
  before=$(state)
  run ppm remove -n t/lib
  [[ "$output" == *"Not removed: t/lib is needed by t/app"* ]]
  # both go together, dependents first, as the run would
  run ppm remove -n t/lib t/app
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Remove t/app"*"Remove t/lib"*"unlink   ~/.local/bin/lib"* ]]
  [ "$(state)" = "$before" ]
}

@test "without -y and no terminal the plan is shown, then the question (77), nothing removed" {
  brew_owned || skip "no Homebrew prefix this user owns"
  installed
  run ppm remove t/dev
  [ "$status" -eq 77 ]
  [[ "$output" == *"ppm remove t/dev will:"*"Remove t/dev"*"brew autoremove would then take: libgit2, libiconv"*"pass -y"* ]]
  [ -L "$HOME/.local/bin/dev" ]
  not grep -q '^brew uninstall anfs' "$LOG"
}

@test "the real remove: brew uninstalls with autoremove off, names what it would take, and says how to put it back" {
  brew_owned || skip "no Homebrew prefix this user owns"
  installed
  run ppm remove -y t/dev
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx 'brew uninstall anfs-test-bats-zz autoremove=off' "$LOG"
  not grep -q AUTOREMOVED "$LOG"
  not grep -q 'brew uninstall anfs-test-shared-zz' "$LOG"
  [[ "$output" == *"brew autoremove would take: libgit2, libiconv (nothing installed needs them now; ppm leaves them"* ]]
  [[ "$output" == *"To put it back: ppm install t/dev"* ]]
  not test -e "$HOME/.local/bin/dev"
  # what it says puts it back: the links and the formula (missing again: the stub installs it)
  : > "$LOG"
  run ppm install t/dev
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.local/bin/dev" ]
  grep -q 'brew install --yes anfs-test-bats-zz' "$LOG"
  [[ " $(yq -r '.installed_deps.brew | join(" ")' "$HOME/.local/state/anfs/tools/ppm/installed/t/dev.yml") " == *" anfs-test-bats-zz "* ]]
}

@test "install's brew runs with autoremove off too (its periodic cleanup autoremoves)" {
  brew_owned || skip "no Homebrew prefix this user owns"
  ppm install t/dev >/dev/null
  grep -q '^brew install --yes anfs-test-bats-zz.* autoremove=off$' "$LOG"
}

@test "ANFS_PPM_BREW_AUTOREMOVE=true leaves it to brew, and the plan says it takes them" {
  brew_owned || skip "no Homebrew prefix this user owns"
  installed
  AUTOREMOVE=true run ppm remove -n t/dev
  [[ "$output" == *"brew's autoremove then takes: libgit2, libiconv (no longer needed; ANFS_PPM_BREW_AUTOREMOVE=true)"* ]]
  AUTOREMOVE=true run ppm remove -y t/dev
  [ "$status" -eq 0 ]
  grep -q AUTOREMOVED "$LOG"
  [[ "$output" != *"brew autoremove would take"* ]]
}

@test "prune -n shows the same plan for what nobody asks for" {
  pkg lib 'version: 1.0.0'
  put lib .local/bin/lib '#!/bin/sh'
  pkg app 'version: 1.0.0
depends: [t/lib]'
  ppm install t/app >/dev/null
  ppm remove -y t/app >/dev/null
  run ppm prune -n
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Nobody asks for:"*"Remove t/lib"*"unlink   ~/.local/bin/lib"*"Nothing removed (-n)"* ]]
  [ -L "$HOME/.local/bin/lib" ]
}

@test "implode -n: every package's plan, a gone one's links, brew's cascade, leftover links; nothing changed" {
  brew_owned || skip "no Homebrew prefix this user owns"
  installed
  # a package no source has any more, and a link into the sources no tracker knows
  pkg gone 'version: 1.0.0'
  put gone .local/bin/gone '#!/bin/sh'
  ppm install t/gone >/dev/null
  rm -rf "$SRC/packages/gone"
  ln -s "$HOME/.local/share/anfs/sources/t/anfs/packages/dev/home/.local/bin/dev" "$HOME/.local/bin/stray"
  : > "$LOG"
  before=$(state)
  run ppm implode -n
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for ppm implode; nothing is changed (-n):"* ]]
  [[ "$output" == *"Remove t/gone (package gone; unlinking recorded files)"*"unlink   ~/.local/bin/gone"* ]]
  [[ "$output" == *"Remove t/dev"*"unlink   ~/.local/bin/dev"* ]]
  [[ "$output" == *"Remove t/other"* ]]
  # whoever asked: both formulae go, the shared one too (t/other goes as well)
  [[ "$output" == *"remove   brew anfs-test-bats-zz"* ]]
  [[ "$output" == *"remove   brew anfs-test-shared-zz"* ]]
  [[ "$output" == *"brew autoremove would then take: libgit2, libiconv"* ]]
  [[ "$output" == *"Remove leftover link ~/.local/bin/stray"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  [[ "$output" != *"ppm imploded"* ]]
  # brew was asked only for its dry run
  not grep -v -- '--dry-run' "$LOG"
  [ "$(state)" = "$before" ]
  run ppm implode --dry-run
  [ "$status" -eq 0 ]
  [ "$(state)" = "$before" ]
}

@test "implode without -y and no terminal: the plan, then the question (77), nothing removed" {
  installed
  before=$(state)
  run ppm implode
  [ "$status" -eq 77 ]
  [[ "$output" == *"ppm implode removes:"*"Remove t/dev"*"pass -y"* ]]
  [ "$(state)" = "$before" ]
  run ppm help implode
  [[ "$output" == *"-n, --dry-run"* ]]
}

@test "the help says -n and how a remove is undone" {
  run ppm help remove
  [[ "$output" == *"-n, --dry-run"* ]]
  [[ "$output" == *"comes back with ppm install"* ]]
}
