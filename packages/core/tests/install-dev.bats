#!/usr/bin/env bats
# install.sh --dev (anfs-qu6ti): Homebrew only for what the door's formulas depend on (read from
# the tap's formulas, the OS's block included; none of anfs's formulas, no tap), the kernel cloned at main
# into its source path (the paths register's), the clone's `anfs setup --dev --door <door>` with
# the door's flags passed on; then anfs implode --all leaves the home as it was. install.sh's
# functions are sourced; brew, git and curl are fakes on PATH, the home a temp one. The last test
# runs the real setup and implode on a copy of this checkout (never this checkout: a source's
# git config is setup's to write).
# Run: bats packages/core/tests/install-dev.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB _ANFS_CORE_DIR _ANFS_INSTALL_DEV _ANFS_INSTALL_FLEET _ANFS_INSTALL_CORE _ANFS_INSTALL_TAP _ANFS_INSTALL_SOURCES ANFS_SETUP_CORE_URL ANFS_DATA_SOURCES_HOME

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME ZDOTDIR _ANFS_INSTALL_NO_MODIFY_RC
  [ "$HOME" != /Users/robertroach ] || exit 1
  # the login shell, never the account's (dscl, getent): its rc is the temp home's
  export _ANFS_INSTALL_SHELL=zsh
  TOOLS="$BATS_TEST_TMPDIR/tools"
  CALLS="$BATS_TEST_TMPDIR/calls"
  SRC="$HOME/.local/share/anfs/sources/anfs/kernel"
  mkdir -p "$HOME" "$TOOLS"
  # the tap: anfs-core's runtime dependencies (bash in the macOS block, a build one left out),
  # each door's on anfs-core and git
  TAP="$BATS_TEST_TMPDIR/tap"
  mkdir -p "$TAP/Formula"
  cat > "$TAP/Formula/anfs-core.rb" <<'RB'
class AnfsCore < Formula
  depends_on "jq"
  depends_on "yq"
  depends_on "shellcheck" => :build
  on_macos do
    depends_on arch: :arm64
    depends_on "bash"
  end
  on_linux do
    depends_on "procps"
  end
end
RB
  for d in agents fleet; do
    printf 'class X < Formula\n  depends_on "anfs-io/tap/anfs-core"\n  depends_on "git"\nend\n' > "$TAP/Formula/anfs-$d.rb"
  done
  # brew: logs; `list --formula <name>` is true for what HAVE names (here already)
  cat > "$TOOLS/brew" <<SH
#!/bin/sh
echo "brew \$*" >> "$CALLS"
if [ "\$1" = list ]; then case " \${HAVE:-} " in *" \$3 "*) exit 0 ;; esac; exit 1; fi
exit 0
SH
  # git: clone logs and makes a kernel whose anfs logs its arguments; the rest is git's (the real
  # tools found now, before PATH is the fakes')
  REAL_GIT=$(command -v git) REAL_YQ=$(command -v yq) REAL_JQ=$(command -v jq) REAL_BASH=$(command -v bash)
  cat > "$TOOLS/git" <<SH
#!/bin/sh
if [ "\$1" = clone ]; then
  echo "git \$*" >> "$CALLS"
  for a; do dest="\$a"; done
  mkdir -p "\$dest/distro/bin"
  printf '#!/bin/sh\necho "anfs \$* rc_line=\$_ANFS_SETUP_RC_LINE" >> "%s"\n' "$CALLS" > "\$dest/distro/bin/anfs"
  chmod +x "\$dest/distro/bin/anfs"
  exit 0
fi
exec "$REAL_GIT" "\$@"
SH
  # curl: the tap's formulas and core's libraries served from here (-fsSL URL -o FILE), logged
  cat > "$TOOLS/curl" <<SH
#!/bin/sh
echo "curl \$*" >> "$CALLS"
url="\$2" out="\$4"
case "\$url" in
  */homebrew-tap/refs/heads/main/Formula/*) cp "$TAP/Formula/\${url##*/}" "\$out" ;;
  */anfs-io/system/refs/heads/main/*) cp "$REPO/\${url#*/refs/heads/main/}" "\$out" ;;
  *) exit 22 ;;
esac
SH
  chmod +x "$TOOLS"/*
  export PATH="$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
}

# install.sh's functions and the libraries --dev loads (the paths register too), in this shell
dev_fns() {
  source "$REPO/distro/lib/anfs/platform.sh"
  source "$REPO/distro/lib/anfs/roots.sh"
  source "$REPO/distro/lib/ppm/core.sh"
  source "$REPO/distro/lib/ppm/platform.sh"
  source <(sed '$d' "$REPO/install.sh")
  PPM_BREW_PREFIXES="$BATS_TEST_TMPDIR/nobrew"
  brew_is_owner() { return 0; }
}

@test "prereq_formulas: the door's formula and anfs-core's runtime dependencies, from the tap's files, the OS's block only; none of anfs's formulas" {
  dev_fns
  os() { echo macos; }
  prereq_formulas "$TAP" anfs-io/tap/anfs-agents
  [ "$REPLY" = "git jq yq bash" ]
  os() { echo linux; }
  prereq_formulas "$TAP" anfs-io/tap/anfs-fleet
  [ "$REPLY" = "git jq yq procps" ]
  prereq_formulas "$TAP" anfs-io/tap/anfs-core
  [ "$REPLY" = "jq yq procps" ]
  # without --tap: the tap's files on GitHub, at main
  prereq_formulas "" anfs-io/tap/anfs-agents
  [ "$REPLY" = "git jq yq procps" ]
  grep -q "^curl -fsSL https://raw.githubusercontent.com/anfs-io/homebrew-tap/refs/heads/main/Formula/anfs-agents.rb" "$CALLS"
  grep -q "/Formula/anfs-core.rb" "$CALLS"
  # a formula the tap has not: said
  rm "$TAP/Formula/anfs-core.rb"
  run prereq_formulas "$TAP" anfs-io/tap/anfs-agents
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no Formula/anfs-core.rb"* ]]
}

@test "install_prereqs: what Homebrew has not is installed and recorded, what it has is left and not recorded; none of anfs's formulas, no tap" {
  dev_fns
  os() { echo macos; }
  HAVE="jq" run install_prereqs "$TAP" anfs-io/tap/anfs-agents
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"here already: jq"* ]]
  grep -qx "brew install git yq bash" "$CALLS"
  not grep -qE "brew (install|tap) .*anfs" "$CALLS"
  not grep -q "brew trust" "$CALLS"
  grep -qx "formulas=git yq bash" "$HOME/.local/state/anfs/bootstrap"
  # everything there: nothing installed, nothing recorded
  : > "$CALLS"; rm -f "$HOME/.local/state/anfs/bootstrap"
  HAVE="git jq yq bash" run install_prereqs "$TAP" anfs-io/tap/anfs-agents
  [ "$status" -eq 0 ]
  not grep -q "brew install" "$CALLS"
  [ ! -e "$HOME/.local/state/anfs/bootstrap" ]
  # another user's Homebrew: the command to ask them for
  brew_is_owner() { return 1; }
  brew_owner() { echo alice; }
  run install_prereqs "$TAP" anfs-io/tap/anfs-fleet
  [ "$status" -ne 0 ]
  [[ "$output" == *"owned by alice; ask them to run: brew install git jq yq bash"* ]]
}

@test "clone_core: the kernel at main into its source path (the paths register's, a moved root too); one there is used; something else there stops; --sources DIR's instead" {
  dev_fns
  clone_core
  [ "$REPLY" = "$SRC" ]
  grep -qx "git clone -q --branch main https://github.com/anfs-io/system.git $SRC" "$CALLS"
  # there already (a rerun): used as it is, nothing cloned
  : > "$CALLS"
  run clone_core
  [ "$status" -eq 0 ] && [[ "$output" == *"cloned already: $SRC"* ]]
  not grep -q "git clone" "$CALLS"
  # something that is not the kernel: stops, nothing touched
  rm -rf "$SRC" && mkdir -p "$SRC/x"
  run clone_core
  [ "$status" -ne 0 ] && [[ "$output" == *"is not anfs's kernel"* ]]
  [ -d "$SRC/x" ]
  # the sources' root moved (the environment's ANFS_DATA_SOURCES_HOME): there; ANFS_SETUP_CORE_URL's repo
  : > "$CALLS"
  ANFS_DATA_SOURCES_HOME="$BATS_TEST_TMPDIR/elsewhere" ANFS_CORE_URL=file:///repo clone_core
  [ "$REPLY" = "$BATS_TEST_TMPDIR/elsewhere/anfs/kernel" ]
  grep -qx "git clone -q --branch main file:///repo $BATS_TEST_TMPDIR/elsewhere/anfs/kernel" "$CALLS"
  # --sources DIR with anfs/kernel: that one, no clone (setup links it)
  : > "$CALLS"
  mkdir -p "$BATS_TEST_TMPDIR/src/anfs/kernel/distro/bin"
  printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/src/anfs/kernel/distro/bin/anfs"
  chmod +x "$BATS_TEST_TMPDIR/src/anfs/kernel/distro/bin/anfs"
  clone_core "$BATS_TEST_TMPDIR/src"
  [ "$REPLY" = "$BATS_TEST_TMPDIR/src/anfs/kernel" ]
  not grep -q "git clone" "$CALLS"
}

# main, with what comes before --dev's own steps stubbed: the libraries, Homebrew's setup
main_fns() {
  dev_fns
  source_libs() { :; }
  record_existing_homes() { :; }
  setup_prereqs() { :; }
  setup_brew() { :; }
  install_prereqs() { echo "install_prereqs [$1] $2" >> "$CALLS"; }
  install_anfs() { echo "install_anfs [$1] $2" >> "$CALLS"; }
}

@test "main --dev: what anfs runs on, the kernel cloned at main, its setup --dev with the door's layer and flags; no formula; the rc's line names ~/.local/bin/anfs" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  main_fns
  run main --dev --tap "$TAP" --repo git@example.com:me/anfs.git --as me acme/extra acme/more
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$CALLS")" = "$(printf '%s\n' "install_prereqs [$TAP] anfs-io/tap/anfs-agents" \
    "git clone -q --branch main https://github.com/anfs-io/system.git $SRC" \
    "anfs setup --dev --door agents --repo git@example.com:me/anfs.git --as me --install acme/extra,acme/more rc_line=off")" ] || { cat "$CALLS"; false; }
  [[ "$output" == *"dev: the kernel at main"* ]]
  grep -qx "if \[ -x $HOME/.local/bin/anfs \]; then eval \"\$($HOME/.local/bin/anfs shell init zsh)\"; fi" "$HOME/.zshrc" || { cat "$HOME/.zshrc"; false; }
  # --fleet, --core: their door's layer; _ANFS_INSTALL_DEV=1 is --dev; --skip-deps brews nothing
  rm -rf "$SRC"; : > "$CALLS"
  run main --dev --fleet
  [ "$status" -eq 0 ]
  grep -qx "install_prereqs \[\] anfs-io/tap/anfs-fleet" "$CALLS"
  grep -qx "anfs setup --dev --door fleet rc_line=off" "$CALLS"
  : > "$CALLS"
  _ANFS_INSTALL_DEV=1 run main --core --skip-deps
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "anfs setup --dev --door core rc_line=off" ]
  not grep -q install_anfs "$CALLS"
  # --sources DIR: its kernel's setup, the flag passed on, nothing cloned
  mkdir -p "$BATS_TEST_TMPDIR/src/anfs"
  cp -R "$SRC" "$BATS_TEST_TMPDIR/src/anfs/kernel"
  rm -rf "$SRC"; : > "$CALLS"
  run main --dev --skip-deps --sources "$BATS_TEST_TMPDIR/src"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$CALLS")" = "anfs setup --dev --door agents --sources $BATS_TEST_TMPDIR/src rc_line=off" ]
}

@test "source_libs --dev, piped: core's libraries and the paths register from main, read before the files go; on macOS's /bin/bash too" {
  dev_fns
  INSTALLER_PATH=""
  source_libs true
  anfs_path_reply source data org=anfs label=kernel
  [ "$REPLY" = "$SRC" ]
  grep -q "curl -fsSL https://raw.githubusercontent.com/anfs-io/system/refs/heads/main/distro/lib/anfs/roots.sh" "$CALLS"
  grep -q "/refs/heads/main/distro/lib/anfs/paths " "$CALLS"
  # without --dev: as before, no register
  : > "$CALLS"
  source_libs
  not grep -q "roots.sh" "$CALLS"
  [ -x /bin/bash ] && [[ "$(/bin/bash -c 'echo $BASH_VERSION')" == 3.* ]] || skip "no bash 3.2 at /bin/bash"
  # (3.2 cannot source a process substitution: a file)
  sed '$d' "$REPO/install.sh" > "$BATS_TEST_TMPDIR/fns.sh"
  run /bin/bash -c 'set -euo pipefail; source "$1"; INSTALLER_PATH=""; source_libs true
    anfs_path_reply source data org=anfs label=kernel; echo "$REPLY"
    prereq_formulas "$2" anfs-io/tap/anfs-agents; echo "$REPLY"' _ "$BATS_TEST_TMPDIR/fns.sh" "$TAP"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "${lines[0]}" = "$SRC" ]
  [ "${lines[1]}" = "git jq yq bash" ] || [ "${lines[1]}" = "git jq yq procps" ]
}

@test "install.sh --dev, then anfs implode --all: the clone's setup really runs (~/.local/bin/{anfs,ppm,stm} the clone's, anfs --version and validate say dev on main); implode leaves the home as it was" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  [[ "$(uname -s)" == Darwin ]] || skip "macOS's service manager is the one stubbed here"
  # git clone: a copy of this checkout, a repository of its own on main (setup writes its config)
  local real_git="$REAL_GIT"
  [[ "$real_git" != "$TOOLS"/* ]]
  cat > "$TOOLS/git" <<SH
#!/bin/sh
if [ "\$1" = clone ]; then
  echo "git \$*" >> "$CALLS"
  for a; do dest="\$a"; done
  case "\$*" in *system.git*) ;; *) exit 128 ;; esac
  mkdir -p "\$dest" && rsync -a --exclude .git "$REPO/" "\$dest/" &&
    "$real_git" -C "\$dest" init -q -b main && "$real_git" -C "\$dest" add -A &&
    "$real_git" -C "\$dest" -c user.name=t -c user.email=t@example.com commit -q --no-verify -m copy &&
    "$real_git" -C "\$dest" remote add origin "\$5"
  exit \$?
fi
exec "$real_git" "\$@"
SH
  chmod +x "$TOOLS/git"
  local t
  for t in launchctl systemctl; do printf '#!/bin/sh\nexit 0\n' > "$TOOLS/$t"; chmod +x "$TOOLS/$t"; done
  ln -s "$REAL_YQ" "$TOOLS/yq" && ln -s "$REAL_JQ" "$TOOLS/jq" && ln -s "$REAL_BASH" "$TOOLS/bash"
  # Homebrew here already, nothing of what anfs runs on in it (the fake's list is false)
  local P="$BATS_TEST_TMPDIR/brew"
  mkdir -p "$P/bin" && cp "$TOOLS/brew" "$P/bin/brew" && rm "$TOOLS/brew"
  export PATH="$TOOLS:$P/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  # the tool's own list: anfs's default source nowhere (a clone of it fails: no network)
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/machine.yml" ANFS_GITHUB="file:///nowhere"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n' > "$_ANFS_MACHINE_DEFAULT"
  export ANFS_LOG=off ANFS_EVENT_LOG=off HOMEBREW_NO_AUTO_UPDATE=1
  # a Mac's home: its LaunchAgents there before anfs
  mkdir -p "$HOME/Library/LaunchAgents"
  local before
  before=$(cd "$HOME" && find . | sort)
  # install.sh in a shell of its own (its set -e, never this test's), Homebrew's prefix the fake's
  sed '$d' "$REPO/install.sh" > "$BATS_TEST_TMPDIR/fns.sh"
  # (a bash login shell: its rc and its login file, both made here, both gone after implode)
  _ANFS_INSTALL_SHELL=bash run "$REAL_BASH" -c 'source "$1"; PPM_BREW_PREFIXES="$2"; setup_prereqs() { :; }; brew_is_owner() { return 0; }
    main --dev --core --tap "$3"' _ "$BATS_TEST_TMPDIR/fns.sh" "$P" "$TAP" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q "$HOME/.local/bin/anfs shell init bash" "$HOME/.bashrc"
  grep -qx '# >>> anfs >>>' "$HOME/.bash_profile"
  grep -qx "rc_created=.bashrc .bash_profile" "$HOME/.local/state/anfs/bootstrap"
  grep -q "^brew install jq yq bash$" "$CALLS"
  grep -qx "formulas=jq yq bash" "$HOME/.local/state/anfs/bootstrap"
  grep -qx "homebrew=existing" "$HOME/.local/state/anfs/bootstrap"
  grep -q "^git clone -q --branch main https://github.com/anfs-io/system.git $SRC$" "$CALLS"
  for t in anfs ppm stm; do [ "$(readlink "$HOME/.local/bin/$t")" = "$SRC/distro/bin/$t" ]; done
  grep -qx "ANFS_LIB=$SRC/distro/lib/anfs" "$HOME/.config/anfs/anfs.local.env"
  run "$HOME/.local/bin/anfs" --version
  [[ "$output" == "anfs "*" (dev, on main at "*")" ]] || { echo "$output"; false; }
  run "$HOME/.local/bin/anfs" installation validate --json
  [[ "$output" == *'"rule":"install"'*'"dev, on main at '* ]] || { echo "$output"; false; }
  run env _ANFS_TABLE=aligned "$HOME/.local/bin/anfs" validate
  [[ "$output" == *"anfs validate: "*" (dev, on main at "* ]] || { echo "$output"; false; }
  # implode --all: what install.sh added, and nothing else; the home as it was
  : > "$CALLS"
  run "$HOME/.local/bin/anfs" implode --all -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Removing anfs's line from ~/.bashrc"*"Deleting ~/.bashrc"* ]] || { echo "$output"; false; }
  grep -qx "brew uninstall --quiet jq yq bash" "$CALLS"
  [ "$(cd "$HOME" && find . | sort)" = "$before" ] || { (cd "$HOME" && find . | sort); false; }
}

@test "install.sh --dev with a package (the toolkit's step) on a host with nothing on PATH: setup's tools find anfs and its library in the one run (report 9b14d9a3)" {
  [ "$(id -u)" -ne 0 ] || skip "main refuses root"
  [[ "$(uname -s)" == Darwin ]] || skip "macOS's service manager is the one stubbed here"
  local real_git="$REAL_GIT"
  cat > "$TOOLS/git" <<SH
#!/bin/sh
if [ "\$1" = clone ]; then
  echo "git \$*" >> "$CALLS"
  for a; do dest="\$a"; done
  case "\$*" in *system.git*) ;; *) exit 128 ;; esac
  mkdir -p "\$dest" && rsync -a --exclude .git "$REPO/" "\$dest/" &&
    "$real_git" -C "\$dest" init -q -b main && "$real_git" -C "\$dest" add -A &&
    "$real_git" -C "\$dest" -c user.name=t -c user.email=t@example.com commit -q --no-verify -m copy &&
    "$real_git" -C "\$dest" remote add origin "\$5"
  exit \$?
fi
exec "$real_git" "\$@"
SH
  chmod +x "$TOOLS/git"
  local t
  for t in launchctl systemctl; do printf '#!/bin/sh\nexit 0\n' > "$TOOLS/$t"; chmod +x "$TOOLS/$t"; done
  ln -s "$REAL_YQ" "$TOOLS/yq" && ln -s "$REAL_JQ" "$TOOLS/jq" && ln -s "$REAL_BASH" "$TOOLS/bash"
  local P="$BATS_TEST_TMPDIR/brew"
  mkdir -p "$P/bin" && cp "$TOOLS/brew" "$P/bin/brew" && rm "$TOOLS/brew"
  # a new host: no ~/.local/bin, no anfs anywhere on PATH
  export PATH="$TOOLS:$P/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  not command -v anfs
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/machine.yml" ANFS_GITHUB="file:///nowhere"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n' > "$_ANFS_MACHINE_DEFAULT"
  export ANFS_LOG=off ANFS_EVENT_LOG=off HOMEBREW_NO_AUTO_UPDATE=1
  sed '$d' "$REPO/install.sh" > "$BATS_TEST_TMPDIR/fns.sh"
  # psm (its install's sync) runs from setup, before setup --dev's own links
  run "$REAL_BASH" -c 'source "$1"; PPM_BREW_PREFIXES="$2"; setup_prereqs() { :; }; brew_is_owner() { return 0; }
    main --dev --core --tap "$3" anfs/psm' _ "$BATS_TEST_TMPDIR/fns.sh" "$P" "$TAP" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  not grep -q "library is missing" <<< "$output" || { echo "$output"; false; }
  [[ "$output" == *"Installation complete (dev: the kernel at main)"* ]]
  not grep -q "psm apply reported failures" <<< "$output"
  [[ "$output" == *"anfs/psm      installed"* ]]
}
