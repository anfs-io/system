#!/usr/bin/env bats
# ppm's own libraries and its extensions (core AGENTS.md, "Linking"): lib/ppm is core/ppm's, one
# directory link; another package extends ppm in lib/ppm.d/<package>/, one directory link of its
# own, sourced after ppm's libraries at startup and again right after the install that links it.
# The real ppm in a temp $HOME (every XDG_* and ppm's homes under it), its libraries linked from
# this clone, one local source (t); PATH is stubs (brew, which does nothing) and links to yq and
# bash 5, then the system dirs.
# Run: bats packages/ppm/tests/extensions.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

load ../../anfs/tests/not

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  PPM="$PKGS/ppm/home/.local/bin/ppm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" \
    "$HOME/.local/state/ppm/installed" "$T/bin"
  ln -s "$PKGS/anfs/home/.local/lib/anfs" "$HOME/.local/lib/anfs"
  ln -s "$PKGS/ppm/home/.local/lib/ppm" "$HOME/.local/lib/ppm"
  ln -s "$(command -v yq)" "$T/bin/yq"
  ln -s "$(command -v bash)" "$T/bin/bash"
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/brew"
  chmod +x "$T/bin/brew"
  # The source t: a local path, linked where anfs keeps its sources
  SRC="$T/srcs/t"
  mkdir -p "$SRC/packages"
  ln -s "$SRC" "$HOME/.local/share/anfs/sources/t"
  printf '%s  t\n' "$SRC" > "$HOME/.config/anfs/user.list"
  : > "$HOME/.config/anfs/system.list"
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
  env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER=tester TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENTS=off "$PPM" "$@" </dev/null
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

@test "core/ppm installs lib/ppm as one directory link, relative, into its source" {
  # core/ppm from a copy of this clone's package, its lib/ppm first linked absolute (as by hand)
  cp -R "$PKGS/ppm" "$SRC/packages/ppm"
  rm "$HOME/.local/lib/ppm"
  ln -s "$SRC/packages/ppm/home/.local/lib/ppm" "$HOME/.local/lib/ppm"
  run ppm install t/ppm
  [ "$status" -eq 0 ]
  [ -L "$HOME/.local/lib/ppm" ]
  [[ "$(readlink "$HOME/.local/lib/ppm")" != /* ]]
  [ "$(cd -P "$HOME/.local/lib/ppm" && pwd -P)" = "$SRC/packages/ppm/home/.local/lib/ppm" ]
  # the tracker has the one link, no file inside it
  [ "$(yq '.files[]' "$HOME/.local/state/ppm/installed/t/ppm.yml" | grep '^\.local/lib/ppm')" = .local/lib/ppm ]
  not test -e "$HOME/.local/lib/ppm.d"
  # a real directory there (the old per-file layout) is in the way
  rm "$HOME/.local/lib/ppm"
  mkdir "$HOME/.local/lib/ppm"
  ln -s "$PKGS/ppm/home/.local/lib/ppm/"*.sh "$HOME/.local/lib/ppm/"
  run ppm install t/ppm
  [ "$status" -ne 0 ]
  [[ "$output" == *"conflict"* || "$output" == *"in the way"* ]]
}
