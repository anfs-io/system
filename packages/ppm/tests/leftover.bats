#!/usr/bin/env bats
# A package is a directory holding a package.yml: a leftover packages/<name>/ without one (a
# removed package's untracked __pycache__, rws/technical's report 05a9b927) is no package, in
# resolution, list, show, completion and the catalog. The real ppm in a temp $HOME (every XDG_*
# and ppm's homes under it), its libraries linked from this clone, two local sources: a (higher
# priority) holding only packages/base/__pycache__/, r holding the real base and app, which depends
# on it by bare name. PATH is stubs (brew, which does nothing) and links to yq and bash 5.
# Run: bats packages/ppm/tests/leftover.bats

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
  ln -s "$PKGS/../distro/lib/ppm" "$HOME/.local/lib/ppm"
  ln -s "$(command -v yq)" "$T/bin/yq"
  ln -s "$(command -v bash)" "$T/bin/bash"
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/brew"
  chmod +x "$T/bin/brew"
  local o
  for o in a r; do
    mkdir -p "$T/srcs/$o/packages" "$HOME/.local/share/anfs/sources/$o"
    ln -s "$T/srcs/$o" "$HOME/.local/share/anfs/sources/$o/anfs"
  done
  printf 'organizations:\n  a: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n  r: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' \
    "$T/srcs/a" "$T/srcs/r" > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$T/srcs/a/packages/base/__pycache__"
  echo x > "$T/srcs/a/packages/base/__pycache__/m.cpython-313.pyc"
  mkdir -p "$T/srcs/r/packages/base/home/.config/base" "$T/srcs/r/packages/app"
  printf 'version: 1.0.0\n' > "$T/srcs/r/packages/base/package.yml"
  echo r > "$T/srcs/r/packages/base/home/.config/base/rc"
  printf 'version: 1.0.0\ndepends: [base]\n' > "$T/srcs/r/packages/app/package.yml"
}

ppm() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER=tester TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENT_LOG=off "$PPM" "$@" </dev/null
}

@test "a bare dependency resolves to the real package, never a leftover directory" {
  run ppm install -n r/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"Install r/base"* ]]
  [[ "$output" == *"Install r/app"* ]]
  [[ "$output" != *"a/base"* ]]
  [[ "$output" == *"Plan for 2 package(s)"* ]]
  run ppm install r/app
  [ "$status" -eq 0 ]
  [ -f "$HOME/.local/state/anfs/tools/ppm/installed/r/base.yml" ]
  [ ! -e "$HOME/.local/state/anfs/tools/ppm/installed/a/base.yml" ]
  [ -L "$HOME/.config/base/rc" ]
  [ "$(cat "$HOME/.config/base/rc")" = r ]
}

@test "a leftover directory is in no list, show, completion or catalog" {
  run ppm list --all
  [ "$status" -eq 0 ]
  [[ "$output" == *"r/base"* ]]
  [[ "$output" != *"a/base"* ]]
  run ppm show base
  [ "$status" -eq 0 ]
  [[ "$output" == *"Name: r/base"* ]]
  [[ "$output" != *"a/base"* ]]
  run ppm show a/base
  [ "$status" -ne 0 ]
  run ppm __complete install ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"r/base"* ]]
  not grep -qx 'a/base' <<< "$output"
}

@test "the catalog lists the real package, never a leftover directory" {
  run env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="$ANFS_LIB" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER=tester TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=json "$PKGS/../distro/bin/anfs" catalog list packages </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"r/base"* ]]
  [[ "$output" != *"a/base"* ]]
}
