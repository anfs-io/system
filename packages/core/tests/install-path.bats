#!/usr/bin/env bats
# install.sh's PATH block (anfs-h8y1b, Q2): anfs's bin directories (anfs shell path's) at the top of
# the login shell's file a non-interactive shell reads, in a block of its own (# >>> anfs path >>>),
# no shell start and no eval: zsh's ~/.zshenv; bash's ~/.bashrc, above a distro's interactive-only
# guard, and the file a login bash reads. So ssh <host> <command>, zsh -c, zsh -lc and bash -lc find
# the tools. A rerun writes nothing twice, --no-modify-rc says it instead, a link is never written
# through, and anfs implode --all takes it out, leaving each file as it was, byte for byte (a file
# it made, once empty, deleted). install.sh's functions are sourced; anfs is this checkout's (its
# shell path, Homebrew a fake), the home a temp one.
# Run: bats packages/core/tests/install-path.bats </dev/null

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB ANFS_PACKAGE_ROOT _ANFS_INSTALL_NO_MODIFY_RC _ANFS_INSTALL_SHELL_PKG HOMEBREW_PREFIX HOMEBREW_CELLAR HOMEBREW_REPOSITORY

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ZDOTDIR ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME
  [ "$HOME" != /Users/robertroach ] || exit 1
  mkdir -p "$HOME"
  REAL_BASH=$(command -v bash)
  # Homebrew at a fake prefix (never the machine's); the package root anfs's own, in the home
  FB="$BATS_TEST_TMPDIR/brew"
  ROOT="$HOME/.local/share/anfs/extensions"
  mkdir -p "$FB/bin" "$FB/sbin" "$BATS_TEST_TMPDIR/bin" "$ROOT/.local/bin" "$HOME/.local/bin"
  printf '#!/bin/sh\necho "export HOMEBREW_PREFIX=%s; export PATH=%s/bin:\\$PATH"\n' "$FB" "$FB" > "$FB/bin/brew"
  ANFS="$BATS_TEST_TMPDIR/bin/anfs"
  printf '#!/bin/sh\nHOMEBREW_PREFIX=%s ANFS_PACKAGE_ROOT=%s exec %s/distro/bin/anfs "$@"\n' "$FB" "$ROOT" "$REPO" > "$ANFS"
  # what a non-interactive shell must find: anfs in ~/.local/bin, a package's tool in the root's bin
  printf '#!/bin/sh\necho anfs\n' > "$HOME/.local/bin/anfs"
  printf '#!/bin/sh\necho tool\n' > "$ROOT/.local/bin/ptool"
  chmod +x "$FB/bin/brew" "$ANFS" "$HOME/.local/bin/anfs" "$ROOT/.local/bin/ptool"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  # implode's reach beyond the home: fakes first on PATH, never the machine's
  TOOLS="$BATS_TEST_TMPDIR/tools"
  mkdir -p "$TOOLS"
  local t
  for t in brew launchctl systemctl podman; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$t" "$BATS_TEST_TMPDIR" > "$TOOLS/$t"
    chmod +x "$TOOLS/$t"
  done
  export PATH="$TOOLS:$PATH"
  [ "$(command -v brew)" = "$TOOLS/brew" ] && [ "$(command -v launchctl)" = "$TOOLS/launchctl" ]
}

# install.sh's functions, in this shell
rc_fns() {
  source "$REPO/distro/lib/anfs/platform.sh"
  source "$REPO/distro/lib/ppm/core.sh"
  source "$REPO/distro/lib/ppm/platform.sh"
  source <(sed '$d' "$REPO/install.sh")
}

# anfs implode in the temp home: the tool's own list, its source nowhere (no network)
implode_env() {
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/machine.yml" ANFS_GITHUB="file:///nowhere"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n' > "$_ANFS_MACHINE_DEFAULT"
}

# A shell with nothing of this one's: the temp home, no PATH of its own (the shell's default)
bare() { env -i HOME="$HOME" TERM=dumb "$@" </dev/null 2>&1; }

@test "anfs shell path: ~/.local/bin, the package root's bin, Homebrew's bin and sbin, in PATH's order (the first first)" {
  run "$ANFS" shell path
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$output" = "$(printf '%s\n' "$HOME/.local/bin" "$ROOT/.local/bin" "$FB/bin" "$FB/sbin")" ] || { echo "$output"; false; }
  # the home as the root (the old layout): no second bin; no Homebrew: none of its
  run env HOMEBREW_PREFIX= ANFS_PACKAGE_ROOT="$HOME" PATH=/usr/bin:/bin "$REPO/distro/bin/anfs" shell path
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == "$HOME/.local/bin"* ]]
  not grep -qx "$ROOT/.local/bin" <<< "$output"
  not grep -qx "$FB/bin" <<< "$output"
}

@test "zsh: the PATH block at the top of ~/.zshenv, the person's lines after it; zsh -c and zsh -lc find anfs and a package's tool; recorded; a rerun writes nothing" {
  command -v zsh >/dev/null || skip "no zsh"
  rc_fns
  printf 'export MINE=1\n' > "$HOME/.zshenv"
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Added anfs's PATH to the top of ~/.zshenv"* ]] || { echo "$output"; false; }
  [ "$(head -n 1 "$HOME/.zshenv")" = "# >>> anfs path >>>" ]
  [ "$(tail -n 1 "$HOME/.zshenv")" = "export MINE=1" ]
  # the rc's block stays the rc's: ~/.zshrc
  grep -qx "# >>> anfs >>>" "$HOME/.zshrc"
  not grep -q "anfs path" "$HOME/.zshrc"
  grep -qx "rc_path_blocks=.zshenv" "$HOME/.local/state/anfs/bootstrap"
  not grep -q "^rc_created=.*zshenv" "$HOME/.local/state/anfs/bootstrap"
  run bare zsh -c 'command -v anfs; command -v ptool; print -r -- "mine=$MINE"'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"$HOME/.local/bin/anfs"*"$ROOT/.local/bin/ptool"*"mine=1"* ]] || { echo "$output"; false; }
  run bare zsh -lc 'command -v anfs'
  [ "$output" = "$HOME/.local/bin/anfs" ] || { echo "$output"; false; }
  # ~/.local/bin first (the last the block puts first), never twice on a nested shell
  run bare zsh -c 'print -r -- "${PATH%%:*}"; zsh -c "print -r -- \$PATH"'
  [ "${lines[0]}" = "$HOME/.local/bin" ] || { echo "$output"; false; }
  [ "$(tr ':' '\n' <<< "${lines[1]}" | grep -cx "$HOME/.local/bin")" -eq 1 ]
  local before
  before=$(cat "$HOME/.zshenv")
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [[ "$output" == *"~/.zshenv has anfs's PATH block already"* ]] || { echo "$output"; false; }
  [ "$(cat "$HOME/.zshenv")" = "$before" ]
}

@test "zsh: no ~/.zshenv: made, with the block alone, and recorded as made" {
  rc_fns
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(head -n 1 "$HOME/.zshenv")" = "# >>> anfs path >>>" ]
  [ "$(tail -n 1 "$HOME/.zshenv")" = "# <<< anfs path <<<" ]
  grep -qx "rc_created=.zshenv .zshrc" "$HOME/.local/state/anfs/bootstrap"
}

@test "bash: Debian's ~/.bashrc, its interactive-only guard first: the block above it, so a non-interactive bash reading it (sshd's, BASH_ENV) finds the tools; anfs's line still at the end; bash -lc through ~/.profile" {
  rc_fns
  os() { echo linux; }
  # Debian's: the guard returns early for a non-interactive shell; ~/.profile sources ~/.bashrc
  cat > "$HOME/.bashrc" <<'RC'
# ~/.bashrc: executed by bash(1) for non-login shells.

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac
HISTCONTROL=ignoreboth
RC
  printf '# ~/.profile\nif [ -n "$BASH_VERSION" ]; then\n    if [ -f "$HOME/.bashrc" ]; then\n\t. "$HOME/.bashrc"\n    fi\nfi\n' > "$HOME/.profile"
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Added anfs's PATH to the top of ~/.bashrc"*"Added anfs's PATH to the top of ~/.profile"* ]] || { echo "$output"; false; }
  [ "$(head -n 1 "$HOME/.bashrc")" = "# >>> anfs path >>>" ]
  [ "$(grep -n '^case \$- in$' "$HOME/.bashrc" | cut -d: -f1)" -gt "$(grep -n '^# <<< anfs path <<<$' "$HOME/.bashrc" | cut -d: -f1)" ]
  [ "$(tail -n 1 "$HOME/.bashrc")" = "# <<< anfs <<<" ]
  [ "$(head -n 1 "$HOME/.profile")" = "# >>> anfs path >>>" ]
  # ~/.profile sourced ~/.bashrc already: no second block of anfs's in it
  not grep -qx "# >>> anfs >>>" "$HOME/.profile"
  grep -qx "rc_path_blocks=.bashrc .profile" "$HOME/.local/state/anfs/bootstrap"
  # sshd's bash reads ~/.bashrc for a command (BASH_ENV stands in for it here): the guard returns,
  # after the block
  run bare BASH_ENV="$HOME/.bashrc" "$REAL_BASH" -c 'command -v anfs; command -v ptool; echo "hist=${HISTCONTROL:-}"'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"$HOME/.local/bin/anfs"*"$ROOT/.local/bin/ptool"*"hist="* ]] || { echo "$output"; false; }
  [[ "$output" != *"hist=ignoreboth"* ]]
  run bare "$REAL_BASH" -lc 'command -v anfs'
  [ "$output" = "$HOME/.local/bin/anfs" ] || { echo "$output"; false; }
  # a rerun: nothing twice
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ "$(grep -c '^# >>> anfs path >>>$' "$HOME/.bashrc")" -eq 1 ]
  [ "$(grep -c '^# >>> anfs path >>>$' "$HOME/.profile")" -eq 1 ]
  [ "$(grep -c '^# >>> anfs >>>$' "$HOME/.bashrc")" -eq 1 ]
}

@test "--no-modify-rc, a file that is a link: nothing written, the block said; a shell that is neither: no block" {
  rc_fns
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" false
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.zshenv" ]
  [[ "$output" == *"add these lines at the top of ~/.zshenv:"*"# >>> anfs path >>>"*'"$HOME/.local/bin"; do'*"# <<< anfs path <<<"* ]] || { echo "$output"; false; }
  [ ! -e "$HOME/.local/state/anfs/bootstrap" ]
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" false
  [ ! -e "$HOME/.bashrc" ] && [ ! -e "$HOME/.profile" ] && [ ! -e "$HOME/.bash_profile" ]
  [[ "$output" == *"at the top of ~/.bashrc:"* ]] || { echo "$output"; false; }
  # a link (anfs/zsh's .zshenv, in the old layout): never written through
  printf 'export ZDOTDIR=x\n' > "$BATS_TEST_TMPDIR/pkg-zshenv"
  ln -s "$BATS_TEST_TMPDIR/pkg-zshenv" "$HOME/.zshenv"
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [[ "$output" == *"~/.zshenv is a link: nothing written through it"* ]] || { echo "$output"; false; }
  [ "$(cat "$BATS_TEST_TMPDIR/pkg-zshenv")" = "export ZDOTDIR=x" ]
  rm "$HOME/.zshenv"
  _ANFS_INSTALL_SHELL=fish run rc_setup "$ANFS" true
  [ ! -e "$HOME/.zshenv" ]
}

@test "implode --all: the PATH blocks and the rc's out, each file as it was, byte for byte (no final newline, a leading blank line); a file install.sh made deleted; listed by -n" {
  rc_fns
  implode_env
  os() { echo linux; }
  # the person's files: a ~/.bashrc with no final newline, a ~/.profile that starts with a blank line
  printf 'alias ll="ls -l"\ncase $- in *i*) ;; *) return;; esac\nexport LAST=1' > "$HOME/.bashrc"
  printf '\n# mine\n. "$HOME/.bashrc"\n' > "$HOME/.profile"
  cp "$HOME/.bashrc" "$BATS_TEST_TMPDIR/bashrc"
  cp "$HOME/.profile" "$BATS_TEST_TMPDIR/profile"
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "# >>> anfs path >>>" "$HOME/.bashrc" && grep -qx "# >>> anfs path >>>" "$HOME/.profile"
  # zsh's too, in a ~/.zshenv install.sh made
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ -f "$HOME/.zshenv" ]
  run "$REPO/distro/bin/anfs" implode -n --all </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"path block   anfs's PATH in ~/.bashrc ~/.profile ~/.zshenv (# >>> anfs path >>>)"* ]] || { echo "$output"; false; }
  run "$REPO/distro/bin/anfs" implode --all -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Removing anfs's PATH from ~/.bashrc"*"Removing anfs's PATH from ~/.profile"*"Deleting ~/.zshenv"* ]] || { echo "$output"; false; }
  cmp "$HOME/.profile" "$BATS_TEST_TMPDIR/profile" || { od -c "$HOME/.profile"; false; }
  [ ! -e "$HOME/.zshenv" ] && [ ! -e "$HOME/.zshrc" ]
  # ~/.bashrc had anfs's line at its end too, after the newline it gave the file: taken out again
  cmp "$HOME/.bashrc" "$BATS_TEST_TMPDIR/bashrc" || { od -c "$HOME/.bashrc"; false; }
}

@test "implode --all: the PATH block alone in a file without a final newline: that file byte for byte" {
  rc_fns
  implode_env
  printf 'export MINE=1' > "$HOME/.zshenv"
  cp "$HOME/.zshenv" "$BATS_TEST_TMPDIR/zshenv"
  printf 'x\n' > "$BATS_TEST_TMPDIR/pkg-zshrc"
  ln -s "$BATS_TEST_TMPDIR/pkg-zshrc" "$HOME/.zshrc"      # (no rc block: the rc is a link)
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(head -n 1 "$HOME/.zshenv")" = "# >>> anfs path >>>" ]
  run "$REPO/distro/bin/anfs" implode --all -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cmp "$HOME/.zshenv" "$BATS_TEST_TMPDIR/zshenv" || { od -c "$HOME/.zshenv"; false; }
}
