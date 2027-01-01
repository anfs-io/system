#!/usr/bin/env bats
# install.sh's setup_brew: when Homebrew is not installed, who may create its prefix; when it is,
# nothing brewed (the formula's depends_on brings what anfs runs on). On Linux a
# prefix a person made for this user (mkdir, chown: what the exit-77 message asks for) is created,
# and Homebrew's installer runs into it with no sudo (the hands-off loop, anfs-dev's lifecycle
# remote). install.sh's functions are sourced; sudo, the installer and brew are stubs.
# Run: bats packages/core/tests/install-brew.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ZDOTDIR _ANFS_INSTALL_NO_MODIFY_RC _ANFS_INSTALL_SHELL_PKG
  [ "$HOME" != /Users/robertroach ] || exit 1
  # the login shell, never the account's (dscl, getent): its rc is the temp home's
  export _ANFS_INSTALL_SHELL=zsh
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

@test "linux_arch_check: x86_64 and arm64 pass; a 32-bit system on a 64-bit board's kernel, or armv7l, stops first, saying what to install" {
  install_fns
  _ANFS_INSTALL_ARCH=aarch64 _ANFS_INSTALL_BITS=64 run linux_arch_check
  [ "$status" -eq 0 ] && [ -z "$output" ]
  _ANFS_INSTALL_ARCH=x86_64 _ANFS_INSTALL_BITS=64 run linux_arch_check
  [ "$status" -eq 0 ]
  _ANFS_INSTALL_ARCH=aarch64 _ANFS_INSTALL_BITS=32 run linux_arch_check
  [ "$status" -eq 1 ]
  [[ "$output" == *"32-bit system on a 64-bit (aarch64) processor"*"its 64-bit edition (arm64: Debian"* ]] || { echo "$output"; false; }
  _ANFS_INSTALL_ARCH=armv7l _ANFS_INSTALL_BITS=32 run linux_arch_check
  [ "$status" -eq 1 ]
  [[ "$output" == *"x86_64 or arm64 (aarch64) Linux only; this machine is armv7l"* ]]
  # macOS: nothing asked
  platform() { echo macos; }
  _ANFS_INSTALL_ARCH=armv7l run linux_arch_check
  [ "$status" -eq 0 ]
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

@test "setup_brew, macOS: the Command Line Tools fail on a full disk (PackageKit's line in the install log): it says not enough disk space (anfs-7dsj)" {
  export _ANFS_CLT_LOG="$BATS_TEST_TMPDIR/install.log"
  echo "an older run: There is not enough space available" > "$_ANFS_CLT_LOG"
  # the installer: PackageKit's line in the log, then what the person sees, and a failure
  cat > "$TOOLS/curl" <<SH
#!/bin/sh
printf 'echo "PackageKit: Install Failed: There is not enough space available on the disk" >> "%s"; echo "xcode-select: error: invalid developer directory" >&2; exit 1\n' "$_ANFS_CLT_LOG"
SH
  printf '#!/bin/sh\nexit 2\n' > "$TOOLS/xcode-select"
  printf '#!/bin/sh\necho "Filesystem 1G-blocks Used Available Capacity"\necho "/dev/disk3s1s1 40 31 9 78%%"\n' > "$TOOLS/df"
  chmod +x "$TOOLS/curl" "$TOOLS/xcode-select" "$TOOLS/df"
  [ "$(command -v xcode-select)" = "$TOOLS/xcode-select" ] && [ "$(command -v df)" = "$TOOLS/df" ]
  install_fns
  platform() { echo macos; }
  _system_sudo() { :; }
  run setup_brew
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not enough disk space for the Xcode Command Line Tools (9 GB free on /"* ]]
  # another reason: the older line in the log is not this run's, so no disk space is named
  echo "an older run: There is not enough space available" > "$_ANFS_CLT_LOG"
  printf '#!/bin/sh\necho "echo other failure >&2; exit 1"\n' > "$TOOLS/curl"
  run setup_brew
  [ "$status" -ne 0 ]
  [[ "$output" == *"Homebrew's installer failed"* && "$output" != *"disk space"* ]]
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
  # the formula declares them (the tap's Formula/anfs-core.rb); install.sh names none of them to install
  not grep -nE 'brew install .*(yq|mise)|base_formulas' "$REPO/install.sh"
}

@test "install_anfs: the tap trusted, then brew install anfs-io/tap/anfs-agents (it brings anfs-core); both recorded, so implode --all takes both" {
  mkdir -p "$P/bin"
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n[ "$1" != list ] || exit 1\n' "$BATS_TEST_TMPDIR" > "$TOOLS/brew"
  chmod +x "$TOOLS/brew"
  install_fns
  brew_is_owner() { return 0; }
  run install_anfs ""
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "brew install anfs-io/tap/anfs-agents" "$BATS_TEST_TMPDIR/calls"
  not grep -q "brew install anfs-io/tap/anfs-core" "$BATS_TEST_TMPDIR/calls"
  # the tap trusted first: Homebrew refuses anfs-core, the dependency, from an untrusted tap
  [ "$(grep -n "brew trust anfs-io/tap$" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" -lt "$(grep -n "brew install" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" ]
  grep -qx "formulas=anfs-agents anfs-core" "$HOME/.local/state/anfs/bootstrap"
}

@test "install_anfs, --fleet: anfs-fleet instead of anfs-agents (it brings anfs-core); both recorded; --core: anfs-core alone, recorded once" {
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n[ "$1" != list ] || exit 1\n' "$BATS_TEST_TMPDIR" > "$TOOLS/brew"
  chmod +x "$TOOLS/brew"
  install_fns
  brew_is_owner() { return 0; }
  run install_anfs "" "$ANFS_FLEET_FORMULA"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Installing anfs-fleet (anfs-io/tap/anfs-fleet)"* ]]
  grep -qx "brew install anfs-io/tap/anfs-fleet" "$BATS_TEST_TMPDIR/calls"
  not grep -q "brew install anfs-io/tap/anfs-agents$" "$BATS_TEST_TMPDIR/calls"
  [ "$(grep -n "brew trust anfs-io/tap$" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" -lt "$(grep -n "brew install" "$BATS_TEST_TMPDIR/calls" | cut -d: -f1)" ]
  grep -qx "formulas=anfs-fleet anfs-core" "$HOME/.local/state/anfs/bootstrap"
  # --core: anfs-core itself, recorded once
  : > "$BATS_TEST_TMPDIR/calls"; rm -f "$HOME/.local/state/anfs/bootstrap"
  run install_anfs "" "$ANFS_CORE_FORMULA"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Installing anfs-core (anfs-io/tap/anfs-core)"* ]]
  grep -qx "brew install anfs-io/tap/anfs-core" "$BATS_TEST_TMPDIR/calls"
  grep -qx "formulas=anfs-core" "$HOME/.local/state/anfs/bootstrap"
  # installed already: said, nothing brewed
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n[ "$1" != list ] || { [ "$2" = --versions ] && echo "anfs-fleet 0.52.0"; exit 0; }\n' "$BATS_TEST_TMPDIR" > "$TOOLS/brew"
  : > "$BATS_TEST_TMPDIR/calls"
  run install_anfs "" "$ANFS_FLEET_FORMULA"
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs-fleet is installed: anfs-fleet 0.52.0"* ]]
  not grep -q "brew install" "$BATS_TEST_TMPDIR/calls"
}

# install.sh's functions, with what main calls before anfs setup stubbed: main_door [args...] runs
# main --skip-deps, logging the formula it installs and the setup it runs
main_fns() {
  install_fns
  source_libs() { :; }
  record_existing_homes() { :; }
  install_anfs() { echo "install_anfs [$1] $2" >> "$BATS_TEST_TMPDIR/calls"; }
  # (no dashboard: anfs ui is an unknown command, as on a machine without anfs/ui; install-ui.bats has
  # it; anfs shell path, the PATH block's, answered and not logged: install-path.bats has it)
  printf '#!/bin/sh\n[ "$1" != ui ] || exit 64\n[ "$1 ${2:-}" != "shell path" ] || { echo "$HOME/.local/bin"; exit 0; }\necho "anfs $*" >> "%s/calls"\n' "$BATS_TEST_TMPDIR" > "$TOOLS/anfs"
  chmod +x "$TOOLS/anfs"
}
main_door() { main --skip-deps "$@"; }

@test "main: the agents door by default; --fleet (or _ANFS_INSTALL_FLEET=1) the fleet door; --core (or _ANFS_INSTALL_CORE=1) core alone; then anfs setup, the packages named its --install (anfs-01kgg)" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  main_fns
  run main_door
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'install_anfs [] anfs-io/tap/anfs-agents' 'anfs setup')" ]
  : > "$BATS_TEST_TMPDIR/calls"
  run main_door --fleet --tap /x acme/extra
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'install_anfs [/x] anfs-io/tap/anfs-fleet' 'anfs setup --install acme/extra')" ]
  # several, and _ANFS_INSTALL_PACKAGES: one --install, comma-separated (setup's arguments are its steps)
  : > "$BATS_TEST_TMPDIR/calls"
  run main_door --repo git@example.com:me/anfs.git acme/extra acme/more
  [ "$status" -eq 0 ]
  grep -qx 'anfs setup --repo git@example.com:me/anfs.git --install acme/extra,acme/more' "$BATS_TEST_TMPDIR/calls"
  : > "$BATS_TEST_TMPDIR/calls"
  _ANFS_INSTALL_PACKAGES="acme/a acme/b" run main_door
  [ "$status" -eq 0 ]
  grep -qx 'anfs setup --install acme/a,acme/b' "$BATS_TEST_TMPDIR/calls"
  : > "$BATS_TEST_TMPDIR/calls"
  _ANFS_INSTALL_FLEET=1 run main_door
  [ "$status" -eq 0 ]
  grep -qx 'install_anfs \[\] anfs-io/tap/anfs-fleet' "$BATS_TEST_TMPDIR/calls"
  : > "$BATS_TEST_TMPDIR/calls"
  run main_door --core
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' 'install_anfs [] anfs-io/tap/anfs-core' 'anfs setup')" ]
  : > "$BATS_TEST_TMPDIR/calls"
  _ANFS_INSTALL_CORE=1 run main_door
  [ "$status" -eq 0 ]
  grep -qx 'install_anfs \[\] anfs-io/tap/anfs-core' "$BATS_TEST_TMPDIR/calls"
}

@test "main --shell (or _ANFS_INSTALL_SHELL_PKG=1): the login shell's package with the rest, setup's --install; a shell that is neither: said, none (anfs-h8y1b Q3)" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  main_fns
  _ANFS_INSTALL_SHELL=zsh run main_door --shell
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx 'anfs setup --install anfs/zsh' "$BATS_TEST_TMPDIR/calls" || { cat "$BATS_TEST_TMPDIR/calls"; false; }
  : > "$BATS_TEST_TMPDIR/calls"
  _ANFS_INSTALL_SHELL=bash _ANFS_INSTALL_SHELL_PKG=1 run main_door acme/extra
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx 'anfs setup --install acme/extra,anfs/bash' "$BATS_TEST_TMPDIR/calls" || { cat "$BATS_TEST_TMPDIR/calls"; false; }
  : > "$BATS_TEST_TMPDIR/calls"
  _ANFS_INSTALL_SHELL=fish run main_door --shell
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"--shell: your login shell is fish"*"so none is installed"* ]] || { echo "$output"; false; }
  grep -qx 'anfs setup' "$BATS_TEST_TMPDIR/calls"
  # without it: no shell package (the default: nothing of the shell but anfs's two blocks)
  : > "$BATS_TEST_TMPDIR/calls"
  _ANFS_INSTALL_SHELL=zsh run main_door
  grep -qx 'anfs setup' "$BATS_TEST_TMPDIR/calls"
}

@test "main: setup leaves the rc to install.sh, which puts anfs's line in the login shell's rc, naming anfs where it found it; --no-modify-rc says it instead (anfs-ly8tf)" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  main_fns
  printf '#!/bin/sh\n[ "$1" != ui ] || exit 64\n[ "$1 ${2:-}" != "shell path" ] || { echo "$HOME/.local/bin"; exit 0; }\necho "anfs $* rc_line=$_ANFS_SETUP_RC_LINE" >> "%s/calls"\n' "$BATS_TEST_TMPDIR" > "$TOOLS/anfs"
  run main_door
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx 'anfs setup rc_line=off' "$BATS_TEST_TMPDIR/calls"
  # anfs where install.sh found it: a new shell has no Homebrew on PATH before the line
  [ "$(cat "$HOME/.zshrc")" = "$(printf '%s\n' '# >>> anfs >>>' \
    "# Homebrew, ~/.local/bin and the tools' snippets in every new shell (anfs's installer wrote" \
    "# this block; anfs implode --all takes it out)" \
    "if [ -x $TOOLS/anfs ]; then eval \"\$($TOOLS/anfs shell init zsh)\"; fi" '# <<< anfs <<<')" ] || { cat "$HOME/.zshrc"; false; }
  [[ "$output" == *"Added anfs's line to ~/.zshrc"* ]]
  [[ "${lines[${#lines[@]}-1]}" == *"Installation complete!"*"Open a new shell"* ]]
  grep -qx "rc_blocks=.zshrc" "$HOME/.local/state/anfs/bootstrap"
  # and the PATH block, at the top of ~/.zshenv (install-path.bats)
  grep -qx "rc_path_blocks=.zshenv" "$HOME/.local/state/anfs/bootstrap"
  grep -qx "rc_created=.zshenv .zshrc" "$HOME/.local/state/anfs/bootstrap"
  # --no-modify-rc (or _ANFS_INSTALL_NO_MODIFY_RC=1): nothing written, the line said
  rm -rf "$HOME/.zshrc" "$HOME/.zshenv" "$HOME/.local/state"
  run main_door --no-modify-rc
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$HOME/.zshrc" ] && [ ! -e "$HOME/.zshenv" ]
  [[ "$output" == *"Add this line to ~/.zshrc, then open a new shell:"*"  eval \"\$($TOOLS/anfs shell init zsh)\""* ]] || { echo "$output"; false; }
  not grep -q '^rc_' "$HOME/.local/state/anfs/bootstrap"
  _ANFS_INSTALL_NO_MODIFY_RC=1 run main_door
  [ ! -e "$HOME/.zshrc" ]
}

@test "main: anfs setup failing is the install failing: setup's status, the command that finishes it, never complete, no rc line (anfs-8fwow)" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  main_fns
  printf '#!/bin/sh\necho "anfs $*" >> "%s/calls"\n[ "$1" != setup ] || exit 3\n' "$BATS_TEST_TMPDIR" > "$TOOLS/anfs"
  run main_door --repo git@example.com:me/anfs.git
  [ "$status" -eq 3 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"Installation not complete:"*"anfs setup failed (exit 3)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"finish the install with"*"  $TOOLS/anfs setup --repo git@example.com:me/anfs.git"* ]] || { echo "$output"; false; }
  not grep -q "Installation complete" <<< "$output"
  [ ! -e "$HOME/.zshrc" ]
  not grep -q "anfs ui" "$BATS_TEST_TMPDIR/calls"
}

@test "install.sh --help: the three doors and the other doors' packages; parses and runs under macOS's bash 3.2 (the bootstrap rule)" {
  run "$BASH" "$REPO/install.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs-io/tap/anfs-agents"*"--fleet"*"anfs-io/tap/anfs-fleet"*"--core"*"anfs-io/tap/anfs-core"* ]]
  [[ "$output" == *"--no-modify-rc"* ]]
  [[ "$output" == *"ppm install anfs/fleet"*"ppm install anfs/agents"* ]]
  run "$BASH" "$REPO/install.sh" --nope
  [ "$status" -eq 1 ] && [[ "$output" == *"Unknown option: --nope (install.sh --help)"* ]]
  [ -x /bin/bash ] && [[ "$(/bin/bash -c 'echo $BASH_VERSION')" == 3.* ]] || skip "no bash 3.2 at /bin/bash"
  /bin/bash -n "$REPO/install.sh"
  run /bin/bash "$REPO/install.sh" --help
  [ "$status" -eq 0 ] && [[ "$output" == *"--fleet"* ]]
}
