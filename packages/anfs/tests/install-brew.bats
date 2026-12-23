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
