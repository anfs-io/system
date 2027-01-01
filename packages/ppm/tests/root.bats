#!/usr/bin/env bats
# The package root (ANFS_PACKAGE_ROOT, lib/anfs/paths.sh): ppm places a package's home/ under it as
# it would under $HOME, its records are the root's, and nothing is linked into the rest of the
# home; the software a package declares is shown and asked for before it is installed (-y: not
# asked), and a remove takes the packages only it brought, and their software, with it. Not set:
# $HOME, as before. The lookups follow: a tool's executable and library, its shipped settings,
# `anfs shell init`. The real ppm and anfs in a temp $HOME, their libraries from this clone, one
# local source (t); brew is a stub that logs (the software tests need a Homebrew prefix to own).
# Run: bats packages/ppm/tests/root.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset BIN_DIR ANFS_PACKAGE_ROOT "${!ANFS_PPM_@}" "${!ANFS_PCM_@}" "${!ANFS_PSM_@}" "${!ANFS_WSM_@}"

load ../../core/tests/not

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PPM="$PKGS/../distro/bin/ppm"
  ANFS="$PKGS/../distro/bin/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" "$T/bin"
  export ANFS_LIB="$(cd "$PKGS/../distro/lib/anfs" && pwd)"
  ln -s "$(command -v yq)" "$T/bin/yq"
  ln -s "$(command -v bash)" "$T/bin/bash"
  LOG="$T/brew.log"
  printf '#!/bin/sh\necho "brew $*" >> "%s"\nexit 0\n' "$LOG" > "$T/bin/brew"
  chmod +x "$T/bin/brew"
  SRC="$T/srcs/t"
  mkdir -p "$SRC/packages"
  mkdir -p "$HOME/.local/share/anfs/sources/t" && ln -s "$SRC" "$HOME/.local/share/anfs/sources/t/anfs"
  printf 'organizations:\n  t: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
  ROOT="$HOME/.local/share/anfs/extensions"
  # tool: a command, its library, its shipped settings, a shell snippet
  pkg tool 'version: 1.0.0
links: [.local/lib/anfs/tools/tool/]'
  put tool .local/bin/tool '#!/bin/sh
echo tool'
  chmod +x "$SRC/packages/tool/home/.local/bin/tool"
  put tool .local/lib/anfs/tools/tool/tool.sh 'tool_lib=1'
  put tool .config/anfs/tools/tool/tool.env '# tool settings
TOOL_GREETING=hello'
  put tool .config/sh/20-tools/tool.sh 'export TOOL_LOADED=1'
}

pkg() { mkdir -p "$SRC/packages/$1"; printf '%s\n' "$2" > "$SRC/packages/$1/package.yml"; }
put() { mkdir -p "$(dirname "$SRC/packages/$1/home/$2")"; printf '%s\n' "$3" > "$SRC/packages/$1/home/$2"; }

# ppm in a clean environment: HOME the temp one, no XDG_* or *_HOME from the caller; the root
# when ROOTED is set (the environment's ANFS_PACKAGE_ROOT, as `anfs setup` writes it in anfs.local.env)
ppm() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="$ANFS_LIB" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER="$(id -un)" TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENT_LOG=off ${ROOTED:+ANFS_PACKAGE_ROOT="$ROOT"} "$PPM" "$@" </dev/null
}
anfs() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="$ANFS_LIB" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER="$(id -un)" TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENT_LOG=off ${ROOTED:+ANFS_PACKAGE_ROOT="$ROOT"} "$ANFS" "$@" </dev/null
}

# What is in the home, but the sources and the root: one path per line
home_files() {
  (cd "$HOME" && find . \( -path ./.local/share/anfs/sources -o -path ./.local/share/anfs/extensions \) -prune -o -print | sort)
}

has_brew() { [ -x /opt/homebrew/bin/brew ] || [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; }

@test "under a root a package's files and its record are the root's; nothing reaches the rest of the home" {
  ROOTED=1
  before=$(home_files)
  run ppm install t/tool
  [ "$status" -eq 0 ]
  [ -L "$ROOT/.local/bin/tool" ] && [ -L "$ROOT/.local/lib/anfs/tools/tool" ] && [ -L "$ROOT/.config/anfs/tools/tool/tool.env" ]
  [ -f "$ROOT/.local/state/anfs/tools/ppm/installed/t/tool.yml" ]
  not test -e "$HOME/.local/bin/tool"
  not test -e "$HOME/.local/state/anfs/tools/ppm"
  # the home is as it was, but for the root (made now) and anfs's own state (its log, its events)
  [ "$(home_files | grep -v '^\./\.local/state\(/anfs.*\)*$' | grep -vxF './.local/share/anfs/extensions')" = "$(printf '%s\n' "$before" | grep -v '^\./\.local/state\(/anfs.*\)*$')" ]
  run ppm list
  [[ "$output" == *t/tool*installed*1.0.0* ]]
  run ppm show --files t/tool
  [[ "$output" == *"~/.local/share/anfs/extensions/.local/bin/tool"* ]]
  run ppm installation validate
  [ "$status" -eq 0 ]
  run ppm remove -y t/tool
  [ "$status" -eq 0 ]
  not test -e "$ROOT/.local/bin/tool"
  not test -e "$ROOT/.local/lib"
  # what is left is the root's records and cache (brew update's stamp)
  [ -z "$(find "$ROOT" -mindepth 1 ! -path "$ROOT/.local" ! -path "$ROOT/.local/state*" ! -path "$ROOT/.cache*")" ]
}

@test "without a root ppm links into the home, as before" {
  run ppm install t/tool
  [ "$status" -eq 0 ]
  [ -L "$HOME/.local/bin/tool" ] && [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/tool.yml" ]
  not test -e "$ROOT"
}

@test "the lookups read the root after the home: the executable, the library, the settings, the shell" {
  ROOTED=1
  ppm install t/tool >/dev/null
  run env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" ANFS_PACKAGE_ROOT="$ROOT" bash -c '
    source "'"$ANFS_LIB"'/bash.sh"; source "'"$ANFS_LIB"'/paths.sh"
    anfs_tool_bin tool; echo "bin $REPLY"
    echo "lib $(anfs_lib_dir tool)"
    anfs_tool_paths tool; echo "greeting ${TOOL_GREETING:-}"
    source "'"$ANFS_LIB"'/../ppm/installed.sh"; ppm_installed t/tool && echo "installed in the root"
    ppm_homes; echo "state $ANFS_PPM_STATE_HOME"'
  [ "$status" -eq 0 ]
  [[ "$output" == *"bin $ROOT/.local/bin/tool"* ]]
  [[ "$output" == *"lib $ROOT/.local/lib/anfs/tools/tool"* ]]
  [[ "$output" == *"greeting hello"* ]]
  [[ "$output" == *"installed in the root"* ]]
  [[ "$output" == *"state $ROOT/.local/state/anfs/tools/ppm"* ]]
  # the person's local settings stay in the home, over the shipped ones in the root
  mkdir -p "$HOME/.config/anfs/tools/tool"
  echo TOOL_GREETING=hi > "$HOME/.config/anfs/tools/tool/tool.local.env"
  run env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" ANFS_PACKAGE_ROOT="$ROOT" bash -c '
    source "'"$ANFS_LIB"'/bash.sh"; source "'"$ANFS_LIB"'/paths.sh"; anfs_tool_paths tool; echo "greeting $TOOL_GREETING"'
  [ "$output" = "greeting hi" ]
  # anfs shell init: the root's bin on PATH, its snippets loaded before the home's
  run anfs shell init bash
  [[ "$output" == *"export ANFS_PACKAGE_ROOT=$ROOT"* ]]
  [[ "$output" == *'anfs_shell_start bash "$ANFS_PACKAGE_ROOT/.config:${XDG_CONFIG_HOME:-$HOME/.config}"'* ]]
  run env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" bash -ic "$(anfs shell init bash)"'
    echo "path $(command -v tool) loaded ${TOOL_LOADED:-no}"' </dev/null
  [[ "$output" == *"path $ROOT/.local/bin/tool loaded 1"* ]]
  # without a root, nothing of it
  ROOTED=""
  run anfs shell init bash
  [[ "$output" != *ANFS_PACKAGE_ROOT* ]]
}

@test "what a package ships for a tool is found in the root after the home: its config files and directories, its adapters (3b5848eb)" {
  ROOTED=1
  put tool .config/anfs/tools/tool/kinds/k '#!/bin/sh'
  put tool .config/anfs/tools/tool/data.yml 'shipped: true'
  pkg ext 'version: 1.0.0
links: [.local/lib/tool.d/ext/]'
  put ext .local/lib/tool.d/ext/ext.sh 'ext=1'
  run ppm install t/tool t/ext
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ -e "$ROOT/.config/anfs/tools/tool/kinds/k" ] && [ -e "$ROOT/.local/lib/tool.d/ext/ext.sh" ]
  look() {
    env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" ANFS_PACKAGE_ROOT="$ROOT" bash -c '
      source "'"$ANFS_LIB"'/bash.sh"; source "'"$ANFS_LIB"'/paths.sh"; anfs_tool_paths tool
      anfs_conf_dirs tool kinds; printf "dir %s\n" "${ANFS_CONF_DIRS[@]}"
      anfs_conf_file tool data.yml; echo "file $REPLY"
      anfs_lib_ext tool | sed "s/^/ext /"'
  }
  run look
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "dir $HOME/.config/anfs/tools/tool/kinds" ]
  [ "${lines[1]}" = "dir $ROOT/.config/anfs/tools/tool/kinds" ]
  [ "${lines[2]}" = "file $ROOT/.config/anfs/tools/tool/data.yml" ]
  [ "${lines[3]}" = "ext $ROOT/.local/lib/tool.d/ext" ]
  [ "${#lines[@]}" -eq 4 ]
  # the person's own file in the home wins over the shipped one
  mkdir -p "$HOME/.config/anfs/tools/tool"
  echo 'mine: true' > "$HOME/.config/anfs/tools/tool/data.yml"
  run look
  [ "${lines[2]}" = "file $HOME/.config/anfs/tools/tool/data.yml" ]
  # without a root: the config directory only
  run env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" bash -c '
    source "'"$ANFS_LIB"'/bash.sh"; source "'"$ANFS_LIB"'/paths.sh"; anfs_tool_paths tool
    anfs_conf_dirs tool kinds; echo "${#ANFS_CONF_DIRS[@]} ${ANFS_CONF_DIRS[0]}"; rm "$HOME/.config/anfs/tools/tool/data.yml"
    anfs_conf_file tool data.yml; echo "$REPLY"'
  [ "${lines[0]}" = "1 $HOME/.config/anfs/tools/tool/kinds" ]
  [ "${lines[1]}" = "$HOME/.config/anfs/tools/tool/data.yml" ]
}

@test "anfs_home_path: a ~/ path is the home's, else the root's when it has it, else the home's and 1 (anfs-walj8)" {
  mkdir -p "$ROOT/.local/lib/x.d/p" "$HOME/.local/lib/y.d/p" "$ROOT/.local/lib/y.d/p"
  : > "$ROOT/.local/lib/x.d/p/migrate"; : > "$HOME/.local/lib/y.d/p/migrate"; : > "$ROOT/.local/lib/y.d/p/migrate"
  look() {
    env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" "$@" bash -c '
      source "'"$ANFS_LIB"'/bash.sh"; source "'"$ANFS_LIB"'/paths.sh"
      for p in x y z; do anfs_home_path ".local/lib/$p.d/p/migrate" && rc=0 || rc=$?; echo "$p $rc $REPLY"; done'
  }
  run look ANFS_PACKAGE_ROOT="$ROOT/"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "x 0 $ROOT/.local/lib/x.d/p/migrate" ]
  [ "${lines[1]}" = "y 0 $HOME/.local/lib/y.d/p/migrate" ]
  [ "${lines[2]}" = "z 1 $HOME/.local/lib/z.d/p/migrate" ]
  run look
  [ "${lines[0]}" = "x 1 $HOME/.local/lib/x.d/p/migrate" ]
  [ "${lines[1]}" = "y 0 $HOME/.local/lib/y.d/p/migrate" ]
}

@test "under a root the software a package brings is shown and asked for; -y installs it, recorded" {
  has_brew || skip "no Homebrew prefix to own"
  ROOTED=1
  pkg sw 'version: 1.0.0
brew: [anfs-test-formula-zz]'
  run ppm install t/sw
  [ "$status" -eq 77 ]
  [[ "$output" == *"Software to install first:"*"brew: anfs-test-formula-zz"* ]]
  [[ "$output" == *"pass -y"* ]]
  not grep -q 'brew install' "$LOG"
  not test -e "$ROOT/.local/state/anfs/tools/ppm/installed/t/sw.yml"
  run ppm install -y t/sw
  [ "$status" -eq 0 ]
  grep -q 'brew install --yes anfs-test-formula-zz' "$LOG"
  [ "$(yq -r '.installed_deps.brew[0]' "$ROOT/.local/state/anfs/tools/ppm/installed/t/sw.yml")" = anfs-test-formula-zz ]
}

@test "without a root the software is installed unasked, as before" {
  has_brew || skip "no Homebrew prefix to own"
  pkg sw 'version: 1.0.0
brew: [anfs-test-formula-zz]'
  run ppm install t/sw
  [ "$status" -eq 0 ]
  [[ "$output" != *"Software to install first"* ]]
  grep -q 'brew install --yes anfs-test-formula-zz' "$LOG"
}

@test "under a root a remove takes what only the package brought, and says so first" {
  has_brew || skip "no Homebrew prefix to own"
  ROOTED=1
  pkg base 'version: 1.0.0
brew: [anfs-test-formula-zz]'
  pkg app 'version: 1.0.0
depends: [base, tool]'
  ppm install -y t/app >/dev/null
  # tool is asked for by hand too: it stays
  ppm install t/tool >/dev/null
  for p in app base tool; do [ -f "$ROOT/.local/state/anfs/tools/ppm/installed/t/$p.yml" ]; done
  run ppm remove t/app
  [ "$status" -eq 77 ]
  [[ "$output" == *"And what only they brought: t/base"* ]]
  [[ "$output" == *"software: brew: anfs-test-formula-zz"* ]]
  run ppm remove -y t/app
  [ "$status" -eq 0 ]
  not test -e "$ROOT/.local/state/anfs/tools/ppm/installed/t/app.yml"
  not test -e "$ROOT/.local/state/anfs/tools/ppm/installed/t/base.yml"
  [ -f "$ROOT/.local/state/anfs/tools/ppm/installed/t/tool.yml" ]
  grep -q 'brew uninstall anfs-test-formula-zz' "$LOG"
}

@test "ppm file is the home's: refused under a root" {
  ROOTED=1
  run ppm file protect "$HOME/.zshrc"
  [ "$status" -eq 64 ]
  [[ "$output" == *"file is for the packages in your home"* ]]
}

@test "under a root a file another program reads in the home (~/.ssh/config.d) is the root's, linked from there; the remove unlinks it" {
  ROOTED=1
  pkg sshy 'version: 1.0.0'
  put sshy .ssh/config.d/05-sshy.conf 'Host sshy'
  put sshy .local/bin/sshy 'echo sshy'
  run ppm install -y sshy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$ROOT/.ssh/config.d/05-sshy.conf" ] && [ -L "$HOME/.ssh/config.d/05-sshy.conf" ]
  [ "$(readlink "$HOME/.ssh/config.d/05-sshy.conf")" = ../../.local/share/anfs/extensions/.ssh/config.d/05-sshy.conf ]
  [ "$(cat "$HOME/.ssh/config.d/05-sshy.conf")" = "Host sshy" ]
  [ ! -e "$HOME/.local/bin/sshy" ]
  [ "$(yq -r '.home[]' "$ROOT/.local/state/anfs/tools/ppm/installed/t/sshy.yml")" = .ssh/config.d/05-sshy.conf ]
  # one of the person's in the way is left, said
  pkg sshz 'version: 1.0.0'
  put sshz .ssh/config.d/06-sshz.conf 'Host sshz'
  echo mine > "$HOME/.ssh/config.d/06-sshz.conf"
  run ppm install -y sshz
  [ "$status" -eq 0 ] && [[ "$output" == *"Not linked: ~/.ssh/config.d/06-sshz.conf is in the way"* ]]
  [ "$(cat "$HOME/.ssh/config.d/06-sshz.conf")" = mine ]
  rm "$HOME/.ssh/config.d/06-sshz.conf"
  run ppm remove -y sshz
  run ppm remove -y sshy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$HOME/.ssh" ] && [ ! -L "$HOME/.ssh/config.d/05-sshy.conf" ]
}
