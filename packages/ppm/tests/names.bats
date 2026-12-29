#!/usr/bin/env bats
# A package's name may start with a digit (t/1pkg): ppm installs, lists, shows, depends on
# and removes it, a lib/<tool>.d/<package>/ directory link included. The real ppm in a temp $HOME
# (every XDG_* and ppm's homes under it), its libraries linked from this clone, one local source
# (t); PATH is stubs (brew, which does nothing) and links to yq and bash 5, then the system dirs.
# Run: bats packages/ppm/tests/names.bats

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
  SRC="$T/srcs/t"
  mkdir -p "$SRC/packages"
  mkdir -p "$HOME/.local/share/anfs/sources/t" && ln -s "$SRC" "$HOME/.local/share/anfs/sources/t/anfs"
  printf 'organizations:\n  t: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
  # 1pkg: a digit first, a file, a tool extension directory and a hook
  local p="$SRC/packages/1pkg"
  mkdir -p "$p/home/.config/1pkg" "$p/home/.local/lib/tool.d/1pkg"
  printf 'version: 0.6.0\ndescription: A package whose name starts with a digit\nlinks: [.local/lib/tool.d/1pkg/]\nmeta:\n  tool:\n    backend: 1pkg\n' > "$p/package.yml"
  echo x > "$p/home/.config/1pkg/conf"
  echo 'plugin() { :; }' > "$p/home/.local/lib/tool.d/1pkg/1pkg.sh"
  printf 'post_install() { touch "$HOME/hook-ran"; }\n' > "$p/install.sh"
  # user: depends on it
  mkdir -p "$SRC/packages/user"
  printf 'version: 1.0.0\ndepends: [1pkg]\n' > "$SRC/packages/user/package.yml"
}

ppm() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER=tester TMPDIR="$T" \
    ANFS_LOG=off ANFS_EVENT_LOG=off "$PPM" "$@" </dev/null
}

@test "a name that starts with a digit: install, list, show, remove" {
  run ppm install t/1pkg
  [ "$status" -eq 0 ]
  [ -e "$HOME/hook-ran" ]
  [ -L "$HOME/.config/1pkg/conf" ]
  [ -L "$HOME/.local/lib/tool.d/1pkg" ]
  [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/1pkg.yml" ]
  run ppm list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.package == "t/1pkg") | .status' <<< "$output")" = installed ]
  run ppm list --all --meta tool.backend --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.package == "t/1pkg") | .value' <<< "$output")" = 1pkg ]
  run ppm show 1pkg
  [ "$status" -eq 0 ]
  [[ "$output" == "Name: t/1pkg"$'\n'"Description: "*"starts with a digit"*$'\n'"Version: 0.6.0"$'\n'* ]]
  run ppm path 1pkg
  [ "$status" -eq 0 ]
  [ "$output" = "$HOME/.local/share/anfs/sources/t/anfs/packages/1pkg" ]
  # none: the sources' directory, where ppm cd goes with none (anfs-glxb9)
  run ppm path
  [ "$status" -eq 0 ]
  [ "$output" = "$HOME/.local/share/anfs/sources" ]
  run ppm remove -y t/1pkg
  [ "$status" -eq 0 ]
  not test -e "$HOME/.config/1pkg/conf"
  not test -e "$HOME/.local/lib/tool.d/1pkg"
  not test -e "$HOME/.local/state/anfs/tools/ppm/installed/t/1pkg.yml"
}

@test "a name that starts with a digit as a dependency: installed with its dependent, kept while needed" {
  run ppm install t/user
  [ "$status" -eq 0 ]
  [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/1pkg.yml" ]
  run ppm dependency list user
  [ "$status" -eq 0 ]
  [[ "$output" == *1pkg* ]]
  run ppm remove -y 1pkg
  [ "$status" -eq 1 ]
  [[ "$output" == *"is needed by t/user"* ]]
  run ppm remove -y t/user
  [ "$status" -eq 0 ]
  run ppm prune -y
  [ "$status" -eq 0 ]
  not test -e "$HOME/.local/state/anfs/tools/ppm/installed/t/1pkg.yml"
}

@test "an explicit source (anfs-xe2c, resolve: explicit): a bare name installs no layer of it; its full name does" {
  local org="$T/srcs/org"
  mkdir -p "$org/packages/1pkg/home/.config/1pkg" "$org/packages/solo/home"
  printf 'version: 0.1.0\n' > "$org/packages/1pkg/package.yml"
  echo org > "$org/packages/1pkg/home/.config/1pkg/org"
  printf 'version: 0.1.0\n' > "$org/packages/solo/package.yml"
  echo solo > "$org/packages/solo/home/.solo"
  mkdir -p "$HOME/.local/share/anfs/sources/org" && ln -s "$org" "$HOME/.local/share/anfs/sources/org/anfs"
  printf 'organizations:\n  org: {sources: {anfs: {origin: %s}}}\n  t: {resolve: auto, sources: {anfs: {origin: %s}}}\n' "$org" "$SRC" > "$HOME/.config/anfs/machine.yml"
  run ppm install 1pkg
  [ "$status" -eq 0 ]
  [ -f "$HOME/.local/state/anfs/tools/ppm/installed/t/1pkg.yml" ]
  [ ! -e "$HOME/.local/state/anfs/tools/ppm/installed/org/1pkg.yml" ]
  not test -e "$HOME/.config/1pkg/org"
  run ppm install solo
  [ "$status" -ne 0 ]
  [[ "$output" == *"package 'solo' not found (org/solo: in an explicit source (resolve: explicit), reached only by its full name)"* ]]
  run ppm install org/solo
  [ "$status" -eq 0 ]
  [ -L "$HOME/.solo" ]
}

@test "a package's completion offers <org>/<name> from sources/<org>/<source>/packages" {
  run "$PPM" __complete cd ''
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\n't/1pkg$'\n'* || "$output" == *$'\n't/1pkg ]]
  [[ "$output" == 1pkg$'\n'* ]]
  [[ "$output" != *sources/* ]]
}
