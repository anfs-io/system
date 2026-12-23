#!/usr/bin/env bats
# install.sh's setup_brew: when Homebrew is not installed, who may create its prefix; when it is,
# nothing brewed (the formula's depends_on brings what anfs runs on). On Linux a
# prefix a person made for this user (mkdir, chown: what the exit-77 message asks for) is created,
# and Homebrew's installer runs into it with no sudo (the hands-off loop, anfs-dev's lifecycle
# remote). install.sh's functions are sourced; sudo, the installer and brew are stubs.
# Run: bats packages/anfs/tests/install-brew.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  TOOLS="$BATS_TEST_TMPDIR/tools"
  P="$BATS_TEST_TMPDIR/home/linuxbrew/.linuxbrew"
  mkdir -p "$HOME" "$TOOLS"
  # the Homebrew installer: curl prints a script that makes $P/bin/brew, and says it ran
  cat > "$TOOLS/curl" <<SH
#!/bin/sh
echo "curl \$*" >> "$BATS_TEST_TMPDIR/calls"
printf 'mkdir -p "%s/bin" && printf "#!/bin/sh\\\\n" > "%s/bin/brew" && chmod +x "%s/bin/brew" && echo installer ran\\n' "$P" "$P" "$P"
SH
  chmod +x "$TOOLS/curl"
  export PATH="$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
}

# install.sh's functions and the libraries it loads, in this shell; the platform is Linux, the
# prefixes are under the test's directory, and sudo is never there
install_fns() {
  source "$REPO/distro/lib/anfs/platform.sh"
  source "$REPO/distro/lib/ppm/core.sh"
  source "$REPO/distro/lib/ppm/platform.sh"
  source <(sed '$d' "$REPO/install.sh")
  platform() { echo debian; }
  os() { echo linux; }
  PPM_BREW_PREFIXES="$BATS_TEST_TMPDIR/opt/homebrew $P"
  _system_sudo() { echo "_system_sudo $*" >> "$BATS_TEST_TMPDIR/calls"; echo "${2:-}"; return 1; }
  brew_env() { :; }
  brew_missing() { :; }
}

@test "setup_brew, Linux: a prefix this user can write, with no Homebrew in it, is created: the installer runs, no sudo asked" {
  mkdir -p "$P"
  install_fns
  run setup_brew
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"installer ran"* ]]
  not grep -q _system_sudo "$BATS_TEST_TMPDIR/calls"
  grep -q "^curl .*Homebrew/install" "$BATS_TEST_TMPDIR/calls"
  grep -qx "homebrew=installed" "$HOME/.local/state/anfs/bootstrap"
}

@test "setup_brew, Linux: no prefix: sudo is asked, and the message says what makes it done (the prefix, owned by this user)" {
  install_fns
  run setup_brew
  [ "$status" -ne 0 ]
  grep -q "^_system_sudo create the Homebrew prefix" "$BATS_TEST_TMPDIR/calls"
  [[ "$output" == *"mkdir -p $P && sudo chown -R $(id -un) $(dirname "$P")"* ]]
  not grep -q "^curl" "$BATS_TEST_TMPDIR/calls"
}

@test "setup_brew, Linux: a prefix this user cannot write is not created: sudo is asked" {
  [ "$(id -u)" -ne 0 ] || skip "root writes anything"
  mkdir -p "$P"
  chmod 555 "$P"
  install_fns
  run setup_brew
  chmod 755 "$P"
  [ "$status" -ne 0 ]
  grep -q "^_system_sudo create the Homebrew prefix" "$BATS_TEST_TMPDIR/calls"
}

@test "setup_brew: Homebrew there: nothing is brewed by install.sh; what anfs runs on is the formula's depends_on" {
  mkdir -p "$P/bin"
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n' "$BATS_TEST_TMPDIR" > "$P/bin/brew"
  chmod +x "$P/bin/brew"
  install_fns
  unset -f brew_missing
  run setup_brew
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  not grep -q "^brew install" "$BATS_TEST_TMPDIR/calls"
  grep -qx "homebrew=existing" "$HOME/.local/state/anfs/bootstrap"
  not grep -q "^formulas=" "$HOME/.local/state/anfs/bootstrap"
  # the formula declares them (the tap's Formula/anfs.rb); install.sh names none of them to install
  not grep -nE 'brew install .*(yq|mise)|base_formulas' "$REPO/install.sh"
}

@test "install_anfs: the tap trusted, then brew install anfs-io/tap/anfs (it brings anfs-core); both recorded, so implode --all takes both" {
  mkdir -p "$P/bin"
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n[ "$1" != list ] || exit 1\n' "$BATS_TEST_TMPDIR" > "$TOOLS/brew"
  chmod +x "$TOOLS/brew"
  install_fns
  brew_is_owner() { return 0; }
  run install_anfs ""
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "brew install anfs-io/tap/anfs" "$BATS_TEST_TMPDIR/calls"
  not grep -q "brew install anfs-io/tap/anfs-core" "$BATS_TEST_TMPDIR/calls"
  # the tap trusted first: Homebrew refuses anfs-core, the dependency, from an untrusted tap
  [ "$(grep -n "brew trust anfs-io/tap$" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" -lt "$(grep -n "brew install" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" ]
  grep -qx "formulas=anfs anfs-core" "$HOME/.local/state/anfs/bootstrap"
}

@test "install_anfs, --fleet: the fleet formula instead of anfs's (it brings anfs-core); fleet and anfs-core recorded" {
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n[ "$1" != list ] || exit 1\n' "$BATS_TEST_TMPDIR" > "$TOOLS/brew"
  chmod +x "$TOOLS/brew"
  install_fns
  brew_is_owner() { return 0; }
  run install_anfs "" "$ANFS_FLEET_FORMULA"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Installing fleet (anfs-io/tap/fleet)"* ]]
  grep -qx "brew install anfs-io/tap/fleet" "$BATS_TEST_TMPDIR/calls"
  not grep -q "brew install anfs-io/tap/anfs$" "$BATS_TEST_TMPDIR/calls"
  [ "$(grep -n "brew trust anfs-io/tap$" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" -lt "$(grep -n "brew install" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" ]
  grep -qx "formulas=fleet anfs-core" "$HOME/.local/state/anfs/bootstrap"
  # installed already: said, nothing brewed
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n[ "$1" != list ] || { [ "$2" = --versions ] && echo "fleet 0.51.0"; exit 0; }\n' "$BATS_TEST_TMPDIR" > "$TOOLS/brew"
  : > "$BATS_TEST_TMPDIR/calls"
  run install_anfs "" "$ANFS_FLEET_FORMULA"
  [ "$status" -eq 0 ]
  [[ "$output" == *"fleet is installed: fleet 0.51.0"* ]]
  not grep -q "brew install" "$BATS_TEST_TMPDIR/calls"
}

# install.sh's functions, with what main calls before anfs setup stubbed: main_door [args...] runs
# main --skip-deps, logging the formula it installs and the setup it runs
main_fns() {
  install_fns
  source_libs() { :; }
  record_existing_homes() { :; }
  install_anfs() { echo "install_anfs [$1] $2" >> "$BATS_TEST_TMPDIR/calls"; }
  printf '#!/bin/sh\necho "anfs $*" >> "%s/calls"\n' "$BATS_TEST_TMPDIR" > "$TOOLS/anfs"
  chmod +x "$TOOLS/anfs"
}
main_door() { main --skip-deps "$@"; }

@test "main: the anfs door by default; --fleet (or ANFS_INSTALL_FLEET=1) the fleet door; then anfs setup either way" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  main_fns
  run main_door
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'install_anfs [] anfs-io/tap/anfs' 'anfs setup')" ]
  : > "$BATS_TEST_TMPDIR/calls"
  run main_door --fleet --tap /x acme/extra
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'install_anfs [/x] anfs-io/tap/fleet' 'anfs setup acme/extra')" ]
  : > "$BATS_TEST_TMPDIR/calls"
  ANFS_INSTALL_FLEET=1 run main_door
  [ "$status" -eq 0 ]
  grep -qx 'install_anfs \[\] anfs-io/tap/fleet' "$BATS_TEST_TMPDIR/calls"
}

@test "install.sh --help: both doors and the other door's package; parses and runs under macOS's bash 3.2 (the bootstrap rule)" {
  run "$BASH" "$REPO/install.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"--fleet"*"anfs-io/tap/fleet"* ]]
  [[ "$output" == *"ppm install anfs/fleet"*"ppm install anfs/anfs-temp"* ]]
  run "$BASH" "$REPO/install.sh" --nope
  [ "$status" -eq 1 ] && [[ "$output" == *"Unknown option: --nope (install.sh --help)"* ]]
  [ -x /bin/bash ] && [[ "$(/bin/bash -c 'echo $BASH_VERSION')" == 3.* ]] || skip "no bash 3.2 at /bin/bash"
  /bin/bash -n "$REPO/install.sh"
  run /bin/bash "$REPO/install.sh" --help
  [ "$status" -eq 0 ] && [[ "$output" == *"--fleet"* ]]
}
