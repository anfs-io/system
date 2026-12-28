#!/usr/bin/env bats
# ppm's own libraries and its extensions (core AGENTS.md, "Linking"): lib/ppm is the installed
# anfs's, beside its lib/anfs; another package extends ppm in lib/ppm.d/<package>/, one directory link of its
# own, sourced after ppm's libraries at startup and again right after the install that links it.
# The real ppm in a temp $HOME (every XDG_* and ppm's homes under it), its libraries linked from
# this clone, one local source (t); PATH is stubs (brew, which does nothing) and links to yq and
# bash 5, then the system dirs.
# Run: bats packages/ppm/tests/extensions.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

load ../../core/tests/not

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PPM="$PKGS/../distro/bin/ppm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" \
    "$HOME/.local/state/anfs/tools/ppm/installed" "$T/bin"
  export ANFS_LIB="$(cd "$PKGS/../distro/lib/anfs" && pwd)"
  ln -s "$(command -v yq)" "$T/bin/yq"
  ln -s "$(command -v bash)" "$T/bin/bash"
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/brew"
  chmod +x "$T/bin/brew"
  # The source t: a local path, linked where anfs keeps its sources
  SRC="$T/srcs/t"
  mkdir -p "$SRC/packages"
  mkdir -p "$HOME/.local/share/anfs/sources/t" && ln -s "$SRC" "$HOME/.local/share/anfs/sources/t/anfs"
  printf 'organizations:\n  t: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
}

# ext: a package extending ppm with a command (ppm hello) and a function another package's hook calls
ext() {
  local d="$SRC/packages/ext/home/.local/lib/ppm.d/ext"
  mkdir -p "$d"
  printf 'version: 1.0.0\nlinks: [.local/lib/ppm.d/ext/]\n' > "$SRC/packages/ext/package.yml"
  cat > "$d/ext.sh" <<'SH'
cli_cmd hello "Say hello"
cmd_hello() { echo "hello from ext (ppm's own: $(declare -F install_single_package))"; }
ext_greeting() { echo "greeting for $1" > "$HOME/greeted"; }
SH
}

# ppm in a clean environment: HOME the temp one, no XDG_* or *_HOME from the caller
ppm() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER=tester TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENT_LOG=off "$PPM" "$@" </dev/null
}

@test "an extension in lib/ppm.d/<package>/ is one directory link, sourced in the run that links it and at startup after" {
  ext
  # greet's hook needs the function ext brings, in the same run
  mkdir -p "$SRC/packages/greet/home/.config/greet"
  printf 'version: 1.0.0\ndepends: [ext]\n' > "$SRC/packages/greet/package.yml"
  printf 'post_install() { ext_greeting t/greet; }\n' > "$SRC/packages/greet/install.sh"
  echo x > "$SRC/packages/greet/home/.config/greet/conf"
  run ppm hello
  [ "$status" -ne 0 ]
  run ppm install t/greet
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/greeted")" = "greeting for t/greet" ]
  # ppm.d is a real directory; the package's own directory in it is one link into the source
  [ -d "$HOME/.local/lib/ppm.d" ] && not test -L "$HOME/.local/lib/ppm.d"
  [ -L "$HOME/.local/lib/ppm.d/ext" ]
  [ "$(cd -P "$HOME/.local/lib/ppm.d/ext" && pwd -P)" = "$SRC/packages/ext/home/.local/lib/ppm.d/ext" ]
  [[ "$(readlink "$HOME/.local/lib/ppm.d/ext")" != /* ]]
  # at startup: after ppm's own libraries, so it sees them
  run ppm hello
  [ "$status" -eq 0 ]
  [ "$output" = "hello from ext (ppm's own: install_single_package)" ]
  [[ "$(ppm help)" == *"hello"*"Say hello"* ]]
  # a file the source gains is there at once, with no reinstall
  echo 'cmd_bye() { echo bye; }; cli_cmd bye "Say bye"' > "$SRC/packages/ext/home/.local/lib/ppm.d/ext/more.sh"
  run ppm bye
  [ "$output" = bye ]
  run ppm remove -y t/greet t/ext
  [ "$status" -eq 0 ]
  not test -e "$HOME/.local/lib/ppm.d/ext"
  run ppm hello
  [ "$status" -ne 0 ]
}

@test "a top-level key ppm does not own makes the package.yml invalid, naming meta: (no declared resources)" {
  mkdir -p "$SRC/packages/odd/home/.config/odd"
  echo x > "$SRC/packages/odd/home/.config/odd/conf"
  printf 'version: 1.0.0\ngreeting: hi\nmeta: {fine: yes}\n' > "$SRC/packages/odd/package.yml"
  run ppm install t/odd
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown key 'greeting'"*"meta:"* ]]
  [[ "$output" != *"unknown key 'meta'"* ]]
  not test -e "$HOME/.config/odd/conf"
  run ppm show t/odd
  [[ "$output" == *"unknown key 'greeting'"* ]]
}

@test "only lib/ppm.d/<package>/*.sh is sourced: not a file in ppm.d itself, nor one in a subdirectory" {
  # a stray file in ppm.d itself, and a subdirectory of an extension, are not sourced
  mkdir -p "$HOME/.local/lib/ppm.d/x/sub"
  echo 'echo stray' > "$HOME/.local/lib/ppm.d/stray.sh"
  echo 'echo sub' > "$HOME/.local/lib/ppm.d/x/sub/s.sh"
  echo 'echo x' > "$HOME/.local/lib/ppm.d/x/x.sh"
  run ppm list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = x ]
  [[ "$output" != *stray* && "$output" != *sub* ]]
}
