#!/usr/bin/env bats
# lib/anfs/shell.sh (anfs_shell_load, the shell loader: the one place the band order is written)
# and `anfs shell init`, the line an rc evals. Each case runs under bash 5.2+ (Homebrew's when
# present) and under `zsh -f`, in a temp HOME with every XDG_* inside it.
# Run: bats packages/core/tests/shell.bats </dev/null

load not  # not <command>: core/tests/not.bash

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_LIB $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  LIB="$(cd "$PKG/../../distro/lib/anfs" && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$XDG_CONFIG_HOME/anfs"
  ln -s "${LIB%/lib/anfs}/bin/anfs" "$HOME/.local/bin/anfs"
  BASH5="$(command -v bash)"
  if [ -x "${HOMEBREW_PREFIX:-/nonexistent}/bin/bash" ]; then BASH5="$HOMEBREW_PREFIX/bin/bash"; fi
  "$BASH5" -c '[ "${BASH_VERSINFO[0]}${BASH_VERSINFO[1]}" -ge 52 ]' || skip "$BASH5 is older than 5.2"
  command -v zsh >/dev/null || skip "no zsh"
}

# snippet <tier> <band> <file> <line>: a snippet under ~/.config
snippet() {
  mkdir -p "$XDG_CONFIG_HOME/$1/$2"
  printf '%s\n' "$4" > "$XDG_CONFIG_HOME/$1/$2/$3"
}

# insh <zsh|bash> [-i] <script>: the script in that shell, with no rc of its own
insh() {
  local sh="$1" i=""
  shift
  if [ "$1" = -i ]; then i=-i; shift; fi
  case "$sh" in
    zsh) zsh -f $i -c "$1" 2>&1 ;;
    bash) "$BASH5" --norc --noprofile $i -c "$1" 2>&1 | grep -v -e 'cannot set terminal process group' -e 'no job control' ;;
  esac
}

bands_fixture() {
  snippet sh 00-env a.sh 'echo sh/00-env'
  snippet zsh 00-env a.zsh 'echo zsh/00-env'
  snippet bash 00-env a.bash 'echo bash/00-env'
  snippet sh 10-lib b.sh 'echo sh/10-lib'
  snippet zsh 10-lib b.zsh 'echo zsh/10-lib'
  snippet bash 10-lib b.bash 'echo bash/10-lib'
  snippet sh 30-ui c.sh 'echo sh/30-ui'
  snippet sh 90-local d.sh 'echo sh/90-local'
  snippet sh 30-ui c.zsh 'echo not-a-tier-file'
  snippet sh 40-none e.sh 'echo not-a-band'
  mkdir -p "$XDG_CONFIG_HOME/sh/10-lib/deeper"
  printf 'echo too-deep\n' > "$XDG_CONFIG_HOME/sh/10-lib/deeper/x.sh"
}

@test "anfs_shell_load: band by band, sh/ then the shell's tier, in both shells (interactive)" {
  bands_fixture
  for sh in zsh bash; do
    run insh "$sh" -i ". '$LIB/shell.sh'; anfs_shell_load '$XDG_CONFIG_HOME' $sh"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'sh/00-env\n%s/00-env\nsh/10-lib\n%s/10-lib\nsh/30-ui\nsh/90-local' "$sh" "$sh")" ] ||
      { echo "$sh: $output"; false; }
  done
}

@test "anfs_shell_load: a non-interactive shell gets the 00-env band only" {
  bands_fixture
  for sh in zsh bash; do
    run insh "$sh" ". '$LIB/shell.sh'; anfs_shell_load '$XDG_CONFIG_HOME' $sh"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'sh/00-env\n%s/00-env' "$sh")" ] || { echo "$sh: $output"; false; }
  done
}

@test "anfs_shell_load: the bands named, in the order named; the root is a parameter" {
  bands_fixture
  mkdir -p "$T/tree"
  cp -R "$XDG_CONFIG_HOME/sh" "$T/tree/sh"
  for sh in zsh bash; do
    run insh "$sh" ". '$LIB/shell.sh'; anfs_shell_load '$T/tree' $sh 30-ui 10-lib"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'sh/30-ui\nsh/10-lib')" ] || { echo "$sh: $output"; false; }
  done
}

@test "anfs_shell_load: nothing to load is no error, no option left changed, another shell is 64" {
  for sh in zsh bash; do
    run insh "$sh" -i ". '$LIB/shell.sh'; anfs_shell_load '$T/none' $sh; echo rc=\$?"
    [ "$output" = rc=0 ] || { echo "$sh: $output"; false; }
    run insh "$sh" ". '$LIB/shell.sh'; anfs_shell_load '$T/none' fish; echo rc=\$?"
    [[ "$output" == *"zsh or bash, not 'fish'"*"rc=64" ]] || { echo "$sh: $output"; false; }
  done
  run insh bash ". '$LIB/shell.sh'; anfs_shell_load '$T/none' bash; shopt -p nullglob"
  [ "$output" = "shopt -u nullglob" ]
  run insh zsh ". '$LIB/shell.sh'; anfs_shell_load '$T/none' zsh; [[ -o nullglob ]] && echo on || echo off"
  [ "$output" = off ]
}

@test "anfs_shell_load: a snippet's global and its setopt stay; a local of the loader's does not leak" {
  snippet sh 10-lib g.sh 'T_GLOBAL=yes'
  snippet zsh 10-lib o.zsh 'setopt extended_glob; typeset -g T_TYPESET=yes'
  run insh zsh -i ". '$LIB/shell.sh'; anfs_shell_load '$XDG_CONFIG_HOME' zsh; echo \$T_GLOBAL \$T_TYPESET \${_asl_files-unset}; [[ -o extended_glob ]] && echo glob"
  [ "${lines[0]}" = "yes yes unset" ]
  [ "${lines[1]}" = glob ]
}

@test "the band order is written once: the pre-commit hook's bands are the loader's" {
  run grep -c 'ANFS_SHELL_BANDS' "$PKG/home/.local/lib/anfs.d/anfs/hooks/pre-commit"
  [ "$output" -ge 1 ]
  not grep -q '20-tools/\*|30-ui' "$PKG/home/.local/lib/anfs.d/anfs/hooks/pre-commit"
}

@test "anfs shell init: the lines an rc evals load the snippets, in either shell" {
  bands_fixture
  for sh in zsh bash; do
    run insh "$sh" -i "PATH='$HOME/.local/bin:/usr/bin:/bin'; HOMEBREW_PREFIX=/nonexistent; eval \"\$(anfs shell init $sh)\"; echo ANFS_CLI_SHELL=\$ANFS_CLI_SHELL"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'sh/00-env\n%s/00-env\nsh/10-lib\n%s/10-lib\nsh/30-ui\nsh/90-local\nANFS_CLI_SHELL=%s' "$sh" "$sh" "$sh")" ] ||
      { echo "$sh: $output"; false; }
  done
}

@test "anfs shell init: the XDG base directories exported, the spec's defaults where unset or empty, a set one left alone, in either shell" {
  # what a child process sees after the rc's line: exported, not only set in the shell
  printf '%s\n' "PATH='$HOME/.local/bin:/usr/bin:/bin'; HOMEBREW_PREFIX=/nonexistent" \
    'eval "$(anfs shell init $1)"' '/usr/bin/env | grep "^XDG_[A-Z]*_HOME=" | sort' > "$T/probe"
  for sh in zsh bash; do
    case "$sh" in zsh) run_sh=(zsh -f) ;; bash) run_sh=("$BASH5" --norc --noprofile) ;; esac
    # unset (in this test's environment only), and set but empty: the defaults
    run env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME XDG_CACHE_HOME= "${run_sh[@]}" "$T/probe" "$sh"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' "XDG_CACHE_HOME=$HOME/.cache" "XDG_CONFIG_HOME=$HOME/.config" "XDG_DATA_HOME=$HOME/.local/share" "XDG_STATE_HOME=$HOME/.local/state")" ] ||
      { echo "$sh, unset: $output"; false; }
    # set: left as it is
    run env XDG_CONFIG_HOME="$T/c" XDG_DATA_HOME="$T/d" XDG_STATE_HOME="$T/s" XDG_CACHE_HOME="$T/k" "${run_sh[@]}" "$T/probe" "$sh"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' "XDG_CACHE_HOME=$T/k" "XDG_CONFIG_HOME=$T/c" "XDG_DATA_HOME=$T/d" "XDG_STATE_HOME=$T/s")" ] ||
      { echo "$sh, set: $output"; false; }
  done
  # first: before anything it prints that reads them
  run "$HOME/.local/bin/anfs" shell init zsh
  [ "${lines[1]}" = 'export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"' ]
}

@test "anfs shell init: names the library as a shell finds it, ANFS_LIB from anfs's settings exported" {
  run "$HOME/.local/bin/anfs" shell init zsh
  [ "$status" -eq 0 ]
  # ANFS_LIB as the shell has it, else the library this anfs runs on (its own, beside it)
  [[ "$output" == *"_ANFS_SHELL_LIB=\"\${ANFS_LIB:-$LIB}\""* ]]
  [[ "$output" == *'. "$_ANFS_SHELL_LIB/shell.sh" && anfs_shell_load "${XDG_CONFIG_HOME:-$HOME/.config}" zsh'* ]]
  [[ "$output" != *"export ANFS_LIB"* ]]
  printf 'ANFS_LIB=~/lib/anfs\n' > "$XDG_CONFIG_HOME/anfs/anfs.local.env"
  run "$HOME/.local/bin/anfs" shell init bash
  [ "$status" -eq 0 ]
  [[ "$output" == *"export ANFS_LIB=$HOME/lib/anfs"* ]]
  [[ "$output" == *"export -n ANFS_CLI_SHELL"* ]]
  # a tool never exports the file's ANFS_LIB into its own run
  run env -u ANFS_LIB "$BASH5" -c "source '$LIB/paths.sh'; echo \"\${ANFS_LIB-unset}\""
  [ "$output" = unset ]
  run "$HOME/.local/bin/anfs" shell init fish
  [ "$status" -eq 64 ]
}

@test "anfs shell init: Homebrew's environment only where the shell has none" {
  mkdir -p "$T/brew/bin"
  printf '#!/bin/sh\necho "export HOMEBREW_PREFIX=%s"\n' "$T/brew" > "$T/brew/bin/brew"
  chmod +x "$T/brew/bin/brew"
  run env HOMEBREW_PREFIX="$T/brew" "$HOME/.local/bin/anfs" shell init zsh
  [[ "$output" == *"if [ -z \"\${HOMEBREW_PREFIX:-}\" ]; then eval \"\$($T/brew/bin/brew shellenv zsh)\"; fi"* ]]
}
