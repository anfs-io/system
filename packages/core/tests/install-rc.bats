#!/usr/bin/env bats
# install.sh puts anfs's line in the login shell's rc (anfs-ly8tf): a marked block at the end of
# zsh's ~/.zshrc or bash's ~/.bashrc (and bash's login file sourcing ~/.bashrc when it does not),
# created when missing, never twice, never through a link, recorded; anfs implode --all takes out
# exactly the block. Then a new interactive shell, the rc as written: Homebrew's environment comes
# through anfs shell init, the snippets load, and a prompt the rc set before the block (the
# distro's coloured one, a framework's theme hook) is still the prompt. install.sh's functions are
# sourced; anfs is this checkout's (its shell init, Homebrew a fake), the home a temp one.
# Run: bats packages/core/tests/install-rc.bats

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_LIB ANFS_PACKAGE_ROOT _ANFS_INSTALL_NO_MODIFY_RC HOMEBREW_PREFIX HOMEBREW_CELLAR HOMEBREW_REPOSITORY

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ZDOTDIR ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME
  [ "$HOME" != /Users/robertroach ] || exit 1
  mkdir -p "$HOME"
  REAL_BASH=$(command -v bash)
  # anfs: this checkout's shell init, Homebrew found at a fake prefix (never the machine's)
  FB="$BATS_TEST_TMPDIR/brew"
  mkdir -p "$FB/bin" "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "export HOMEBREW_PREFIX=%s; export PATH=%s/bin:\\$PATH"\n' "$FB" "$FB" > "$FB/bin/brew"
  ANFS="$BATS_TEST_TMPDIR/bin/anfs"
  printf '#!/bin/sh\nHOMEBREW_PREFIX=%s exec %s/distro/bin/anfs "$@"\n' "$FB" "$REPO" > "$ANFS"
  chmod +x "$FB/bin/brew" "$ANFS"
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

# <file> without install.sh's PATH block at its top (install-path.bats has it), as the person wrote it
sans_path() {
  awk '!s && !d && $0 == "# >>> anfs path >>>" { s = 1; next }
    s { if ($0 == "# <<< anfs path <<<") { s = 0; d = 1 }; next }
    d { d = 0; if ($0 == "") next }
    { print }' "$1"
}

# anfs implode in the temp home: the tool's own list, its source nowhere (no network)
implode_env() {
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/machine.yml" ANFS_GITHUB="file:///nowhere"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n' > "$_ANFS_MACHINE_DEFAULT"
}

@test "rc_setup, zsh: the block at the end of ~/.zshrc after a blank line, the rc's lines kept; a rerun writes nothing; recorded, not as created" {
  rc_fns
  printf 'PROMPT="%%F{green}%%n%%f %%# "\n' > "$HOME/.zshrc"
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(sed -n 1p "$HOME/.zshrc")" = 'PROMPT="%F{green}%n%f %# "' ]
  [ "$(sed -n 2p "$HOME/.zshrc")" = "" ]
  [ "$(sed -n 3p "$HOME/.zshrc")" = "# >>> anfs >>>" ]
  [ "$(tail -n 2 "$HOME/.zshrc" | head -n 1)" = "if [ -x $ANFS ]; then eval \"\$($ANFS shell init zsh)\"; fi" ]
  [ "$(tail -n 1 "$HOME/.zshrc")" = "# <<< anfs <<<" ]
  grep -qx "rc_blocks=.zshrc" "$HOME/.local/state/anfs/bootstrap"
  # (~/.zshenv, the PATH block's, was made: install-path.bats)
  not grep -q "^rc_created=.*zshrc" "$HOME/.local/state/anfs/bootstrap"
  local before
  before=$(cat "$HOME/.zshrc")
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [[ "$output" == *"~/.zshrc has anfs's line already"* ]]
  [ "$(cat "$HOME/.zshrc")" = "$before" ]
  # a line of the person's own: left as it is, nothing added
  printf 'eval "$(anfs shell init zsh)"\n' > "$HOME/.zshrc"
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ "$(cat "$HOME/.zshrc")" = 'eval "$(anfs shell init zsh)"' ]
  # a commented one is not it
  printf '# eval "$(anfs shell init zsh)"\n' > "$HOME/.zshrc"
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  grep -qx "# >>> anfs >>>" "$HOME/.zshrc"
}

@test "rc_setup, zsh: ZDOTDIR's .zshrc when it is in the home, never one outside it" {
  rc_fns
  mkdir -p "$HOME/.config/zsh" "$BATS_TEST_TMPDIR/outside"
  ZDOTDIR="$HOME/.config/zsh" _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  grep -qx "# >>> anfs >>>" "$HOME/.config/zsh/.zshrc"
  [ ! -e "$HOME/.zshrc" ]
  grep -qx "rc_blocks=.config/zsh/.zshrc" "$HOME/.local/state/anfs/bootstrap"
  ZDOTDIR="$BATS_TEST_TMPDIR/outside" _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [ ! -e "$BATS_TEST_TMPDIR/outside/.zshrc" ]
  grep -qx "# >>> anfs >>>" "$HOME/.zshrc"
}

@test "rc_setup, bash: ~/.bashrc, and the login file sources it: Debian's ~/.profile does already (left); a ~/.bash_profile that does not gets a block; none: ~/.profile on Linux, ~/.bash_profile on macOS, created" {
  rc_fns
  os() { echo linux; }
  # Debian's: ~/.profile sources ~/.bashrc
  printf '# ~/.profile\nif [ -n "$BASH_VERSION" ]; then\n    if [ -f "$HOME/.bashrc" ]; then\n\t. "$HOME/.bashrc"\n    fi\nfi\n' > "$HOME/.profile"
  cp "$HOME/.profile" "$BATS_TEST_TMPDIR/profile"
  printf '# ~/.bashrc\n' > "$HOME/.bashrc"
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "if \[ -x $ANFS \]; then eval \"\\\$($ANFS shell init bash)\"; fi" "$HOME/.bashrc"
  # (the PATH block at its top aside: install-path.bats)
  cmp <(sans_path "$HOME/.profile") "$BATS_TEST_TMPDIR/profile"
  grep -qx "rc_blocks=.bashrc" "$HOME/.local/state/anfs/bootstrap"
  # a ~/.bash_profile, read first, that does not source it: a block that does
  printf 'export X=1\n' > "$HOME/.bash_profile"
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [[ "$output" == *"Added to ~/.bash_profile: a login bash sources ~/.bashrc"* ]] || { echo "$output"; false; }
  grep -qxF 'if [ -n "${BASH_VERSION:-}" ] && [ -f "$HOME/.bashrc" ]; then . "$HOME/.bashrc"; fi' "$HOME/.bash_profile"
  [ "$(sans_path "$HOME/.bash_profile" | head -n 1)" = "export X=1" ]
  grep -qx "rc_blocks=.bashrc .bash_profile" "$HOME/.local/state/anfs/bootstrap"
  cmp <(sans_path "$HOME/.profile") "$BATS_TEST_TMPDIR/profile"
  # again: nothing twice
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ "$(grep -c '^# >>> anfs >>>$' "$HOME/.bash_profile")" -eq 1 ]
  [ "$(grep -c '^# >>> anfs >>>$' "$HOME/.bashrc")" -eq 1 ]
  # none at all: Linux's ~/.profile, created (with ~/.bashrc), both recorded as made
  rm -rf "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" "$HOME/.local/state"
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ -f "$HOME/.bashrc" ] && grep -qx "# >>> anfs >>>" "$HOME/.profile"
  [ ! -e "$HOME/.bash_profile" ]
  grep -qx "rc_created=.bashrc .profile" "$HOME/.local/state/anfs/bootstrap"
  # macOS: ~/.bash_profile (Terminal's shells are login shells)
  rm -rf "$HOME/.bashrc" "$HOME/.profile" "$HOME/.local/state"
  os() { echo macos; }
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  grep -qx "# >>> anfs >>>" "$HOME/.bash_profile"
  [ ! -e "$HOME/.profile" ]
}

@test "rc_setup: --no-modify-rc, an rc that is a link, a shell that is neither: nothing written, the line said" {
  rc_fns
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" false
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.bashrc" ] && [ ! -e "$HOME/.bash_profile" ] && [ ! -e "$HOME/.profile" ]
  [[ "$output" == *"Add this line to ~/.bashrc, then open a new shell:"*"  eval \"\$($ANFS shell init bash)\""* ]] || { echo "$output"; false; }
  [[ "$output" == *"A login bash reads ~/."*", not ~/.bashrc: add this line to it:"* ]]
  [ ! -e "$HOME/.local/state/anfs/bootstrap" ]
  # a link (a package's rc, a source's file): never written through
  printf 'x\n' > "$BATS_TEST_TMPDIR/pkg-zshrc"
  ln -s "$BATS_TEST_TMPDIR/pkg-zshrc" "$HOME/.zshrc"
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  [[ "$output" == *"~/.zshrc is a link: nothing written through it"*"Add this line to ~/.zshrc"* ]] || { echo "$output"; false; }
  [ "$(cat "$BATS_TEST_TMPDIR/pkg-zshrc")" = x ]
  _ANFS_INSTALL_SHELL=fish run rc_setup "$ANFS" true
  [[ "$output" == *"Your login shell is fish"*"shell init <zsh|bash>"* ]]
}

@test "implode --all: exactly the block out of each rc (the rc's own lines as they were), a file install.sh made deleted once empty; listed first by plain implode and -n" {
  rc_fns
  implode_env
  os() { echo linux; }
  printf 'alias ll="ls -l"\n# mine\n' > "$HOME/.bashrc"
  cp "$HOME/.bashrc" "$BATS_TEST_TMPDIR/bashrc"
  _ANFS_INSTALL_SHELL=bash run rc_setup "$ANFS" true
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "# >>> anfs >>>" "$HOME/.profile"
  # the person adds a line after the block: kept
  printf 'export AFTER=1\n' >> "$HOME/.bashrc"
  printf 'export AFTER=1\n' >> "$BATS_TEST_TMPDIR/bashrc"
  run "$REPO/distro/bin/anfs" implode -n --all </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"rc block     anfs's line in ~/.bashrc ~/.profile (# >>> anfs >>>)"* ]] || { echo "$output"; false; }
  grep -qx "# >>> anfs >>>" "$HOME/.bashrc"
  # plain implode: the block stays (Homebrew stays too, which it loads), said with the rest
  run "$REPO/distro/bin/anfs" implode -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Still on this machine, added by anfs's installer:"*"rc block     anfs's line in ~/.bashrc ~/.profile"*"anfs implode --all"* ]] || { echo "$output"; false; }
  grep -qx "# >>> anfs >>>" "$HOME/.bashrc"
  run "$REPO/distro/bin/anfs" implode --all -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Removing anfs's line from ~/.bashrc"*"Removing anfs's line from ~/.profile"*"Deleting ~/.profile"* ]] || { echo "$output"; false; }
  cmp "$HOME/.bashrc" "$BATS_TEST_TMPDIR/bashrc" || { cat -A "$HOME/.bashrc"; false; }
  [ ! -e "$HOME/.profile" ]
}

@test "implode --all: a block in an rc that became a link is left, and said" {
  rc_fns
  implode_env
  _ANFS_INSTALL_SHELL=zsh run rc_setup "$ANFS" true
  mv "$HOME/.zshrc" "$BATS_TEST_TMPDIR/zshrc"
  ln -s "$BATS_TEST_TMPDIR/zshrc" "$HOME/.zshrc"
  run "$REPO/distro/bin/anfs" implode --all -y </dev/null
  [[ "$output" == *"~/.zshrc is a link now: take anfs's block"* ]] || { echo "$output"; false; }
  grep -qx "# >>> anfs >>>" "$BATS_TEST_TMPDIR/zshrc"
}

# A new interactive shell in the temp home: the rc as rc_setup wrote it, its last line the block
bash_i() { env -u HOMEBREW_PREFIX TERM=xterm-256color PATH=/usr/bin:/bin "$REAL_BASH" -i -c "$1" 2>&1 </dev/null; }

@test "bash -i, the rc as written (Debian's coloured prompt before the block): Homebrew through anfs shell init, the snippets loaded, the prompt the rc's own" {
  rc_fns
  # Debian's ~/.bashrc, the prompt part: coloured for a 256-colour terminal
  cat > "$HOME/.bashrc" <<'RC'
case $- in *i*) ;; *) return ;; esac
case "$TERM" in xterm-color|*-256color) color_prompt=yes ;; esac
if [ "$color_prompt" = yes ]; then
  PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
else
  PS1='\u@\h:\w\$ '
fi
RC
  mkdir -p "$HOME/.config/sh/00-env" "$HOME/.config/bash/20-tools"
  echo 'export SNIPPET_ENV=1' > "$HOME/.config/sh/00-env/t.sh"
  echo 'snippet_tool() { :; }' > "$HOME/.config/bash/20-tools/t.bash"
  _ANFS_INSTALL_SHELL=bash rc_setup "$ANFS" true >/dev/null
  run bash_i 'echo "brew=$HOMEBREW_PREFIX"; echo "env=$SNIPPET_ENV"; type -t snippet_tool; echo "xdg=$XDG_CONFIG_HOME"; printf "ps1=%s\n" "$PS1"'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"brew=$FB"* ]] || { echo "$output"; false; }
  [[ "$output" == *"env=1"* && "$output" == *"function"* && "$output" == *"xdg=$HOME/.config"* ]]
  [[ "$output" == *'ps1=\[\033[01;32m\]\u@\h'* ]] || { echo "$output"; false; }
  # Homebrew there already (the person's own shellenv first): kept, not loaded again
  sed -i.bak "1i\\
export HOMEBREW_PREFIX=/elsewhere
" "$HOME/.bashrc"
  run bash_i 'echo "brew=$HOMEBREW_PREFIX"'
  [[ "$output" == *"brew=/elsewhere"* ]] || { echo "$output"; false; }
}

@test "bash -i, a framework's template before the block (its theme sets PS1 from a PROMPT_COMMAND hook): its prompt, in colour, still the prompt; a snippet's PROMPT_COMMAND entry chained after it" {
  rc_fns
  mkdir -p "$HOME/.framework"
  # the framework's script, its part that makes the prompt: the theme's hook appended to PROMPT_COMMAND
  cat > "$HOME/.framework/framework.sh" <<'FW'
_fw_theme_prompt() { PS1='\[\e[0;32m\]\u\[\e[0m\] \[\e[0;36m\]\w\[\e[0m\] \$ '; }
PROMPT_COMMAND+=(_fw_theme_prompt)
FW
  cat > "$HOME/.bashrc" <<'RC'
case $- in *i*) ;; *) return ;; esac
export FW="$HOME/.framework"
FW_THEME="font"
source "$FW"/framework.sh
RC
  mkdir -p "$HOME/.config/sh/00-env"
  echo 'PROMPT_COMMAND+=(snippet_hook); snippet_hook() { :; }' > "$HOME/.config/sh/00-env/hook.sh"
  _ANFS_INSTALL_SHELL=bash rc_setup "$ANFS" true >/dev/null
  run bash_i 'for c in "${PROMPT_COMMAND[@]}"; do eval "$c"; done; printf "ps1=%s\n" "$PS1"; printf "pc=%s\n" "${PROMPT_COMMAND[*]}"'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *'ps1=\[\e[0;32m\]\u'* ]] || { echo "$output"; false; }
  [[ "$output" == *"pc=_fw_theme_prompt snippet_hook"* ]] || { echo "$output"; false; }
}

@test "bash -l -i (macOS's Terminal): the login file install.sh wrote sources ~/.bashrc, so the block runs" {
  rc_fns
  os() { echo macos; }
  _ANFS_INSTALL_SHELL=bash rc_setup "$ANFS" true >/dev/null
  [ -f "$HOME/.bash_profile" ]
  run env -u HOMEBREW_PREFIX PATH=/usr/bin:/bin "$REAL_BASH" -l -i -c 'echo "brew=$HOMEBREW_PREFIX"' </dev/null
  [[ "$output" == *"brew=$FB"* ]] || { echo "$output"; false; }
}

@test "zsh -i, the rc as written (a framework's coloured PROMPT before the block): Homebrew through anfs shell init, the snippets loaded, the prompt the rc's own" {
  command -v zsh >/dev/null || skip "no zsh"
  rc_fns
  printf 'PROMPT="%%F{green}%%n%%f %%F{blue}%%~%%f %%# "\n' > "$HOME/.zshrc"
  mkdir -p "$HOME/.config/zsh/30-ui"
  echo 'SNIPPET_UI=1' > "$HOME/.config/zsh/30-ui/t.zsh"
  _ANFS_INSTALL_SHELL=zsh rc_setup "$ANFS" true >/dev/null
  run env -u HOMEBREW_PREFIX -u ZDOTDIR PATH=/usr/bin:/bin zsh -i -c 'print -r -- "brew=$HOMEBREW_PREFIX ui=$SNIPPET_UI"; print -r -- "prompt=$PROMPT"' </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"brew=$FB ui=1"* ]] || { echo "$output"; false; }
  [[ "$output" == *"prompt=%F{green}%n%f %F{blue}%~%f %# "* ]] || { echo "$output"; false; }
}
