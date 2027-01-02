#!/usr/bin/env bats
# `anfs ui shell` (banner, rdhmn0j5j2): the app's console (containers/ui/bin/console) on the
# service's Ruby and bundle, in the app's environment, the space resolved as every tool resolves it
# (the argument, ANFS_SPACE, the directory); --write passed on; the bundle checked, never installed:
# missing or out of date, it says what to run. A temp HOME with its XDG homes inside; the Ruby, its
# bundle and ppm are stubs (the stub ruby records its arguments and the console's environment).
#   bats packages/ui/tests/shell.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_UI_CONFIG_HOME ANFS_UI_DATA_HOME ANFS_UI_STATE_HOME \
    ANFS_UI_BIND ANFS_UI_PORT _ANFS_UI_PLUGINS ANFS_UI_WRITERS ANFS_UI_RUBY _ANFS_UI_APP \
    ANFS_SCOPE ANFS_SCOPE_RUN _ANFS_SOURCES_DIR _ANFS_SPACE_OPT _ANFS_ORG_OPT _ANFS_UI_CONSOLE_HISTORY
  export ANFS_LOG=off ANFS_EVENT_LOG=off STUB="$T/stub" ANFS_LIB="$KERNEL/distro/lib/anfs"
  export _ANFS_LIB_DIR="$ANFS_LIB"
  mkdir -p "$HOME/.config/anfs" "$STUB" "$T/bin" "$T/run" "$T/ruby/bin" "$T/out"
  # Homebrew's Ruby, a stub: ruby says what it ran, where, and the console's environment
  cat > "$T/ruby/bin/ruby" <<'SH'
#!/bin/sh
echo "ruby $* (in $PWD)" >> "$STUB/ruby.log"
env | grep -E '^(_?ANFS_UI_|RACK_ENV|BUNDLE_)' | sort > "$STUB/console.env"
SH
  cat > "$T/ruby/bin/bundle" <<'SH'
#!/bin/sh
echo "bundle $*" >> "$STUB/bundle.log"
case "$1" in check) [ -f "$STUB/bundled" ] ;; *) exit 1 ;; esac
SH
  printf '#!/bin/sh\necho "[]"\n' > "$T/bin/ppm"
  chmod +x "$T/bin/"* "$T/ruby/bin/"*
  export _ANFS_UI_BREW_PREFIXES="$T/brew"
  mkdir -p "$T/brew/opt"
  ln -s "$T/ruby" "$T/brew/opt/ruby"
  export PATH="$T/bin:$PKG/home/.local/bin:$PATH"
  BUNDLE="$HOME/.local/share/anfs/tools/anfs-ui/bundle"
  # the spaces acme and acme/tech, installed
  SPACES="$HOME/.local/share/anfs/organizations/acme/spaces"
  mkdir -p "$SPACES/tech" "$HOME/.local/share/anfs/sources/acme"
  printf 'id: aaaaaaaaaa\n' > "$SPACES/space.yml"
  printf 'id: bbbbbbbbbb\n' > "$SPACES/tech/space.yml"
}

bundled() { mkdir -p "$BUNDLE"; touch "$STUB/bundled"; }

@test "shell: the argument's space, on the service's Ruby, in the app's directory and environment; read only" {
  bundled
  cd "$T/out"
  run anfs-ui shell acme/tech </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$STUB/ruby.log")" = "ruby bin/console acme/tech (in $KERNEL/containers/ui)" ]
  grep -q "^BUNDLE_GEMFILE=$KERNEL/containers/ui/Gemfile$" "$STUB/console.env"
  grep -q "^BUNDLE_PATH=$BUNDLE$" "$STUB/console.env"
  grep -q '^BUNDLE_FROZEN=true$' "$STUB/console.env"
  grep -q '^_ANFS_UI_NATIVE=1$' "$STUB/console.env"
  grep -q '^_ANFS_UI_PLUGINS=$' "$STUB/console.env"
  grep -q "^_ANFS_UI_CONSOLE_HISTORY=$HOME/.local/state/anfs/tools/anfs-ui/console_history$" "$STUB/console.env"
  # the bundle checked, never installed
  [ "$(cat "$STUB/bundle.log")" = "bundle check" ]
}

@test "shell --write: passed on to the console" {
  bundled
  run anfs-ui shell acme --write </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$STUB/ruby.log")" = "ruby bin/console acme --write (in $KERNEL/containers/ui)" ]
}

@test "shell: no argument, ANFS_SPACE's, else the directory's, else none (a note)" {
  bundled
  cd "$SPACES/tech"
  run anfs-ui shell </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(tail -1 "$STUB/ruby.log")" = "ruby bin/console acme/tech (in $KERNEL/containers/ui)" ]
  ANFS_SPACE=acme run anfs-ui shell </dev/null
  [ "$(tail -1 "$STUB/ruby.log")" = "ruby bin/console acme (in $KERNEL/containers/ui)" ]
  cd "$T/out"
  run --separate-stderr anfs-ui shell </dev/null
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"no space here"* ]] || { echo "$stderr"; false; }
  [ "$(tail -1 "$STUB/ruby.log")" = "ruby bin/console (in $KERNEL/containers/ui)" ]
}

@test "shell: a space that names none is 66, the console not started" {
  bundled
  cd "$T/out"
  run --separate-stderr anfs-ui shell acme/nope </dev/null
  [ "$status" -eq 66 ]
  [[ "$stderr" == *"'acme/nope' names no space"* ]] || { echo "$stderr"; false; }
  [ ! -e "$STUB/ruby.log" ]
  run anfs-ui shell a b </dev/null
  [ "$status" -eq 64 ]
  run anfs-ui shell acme --force </dev/null
  [ "$status" -eq 64 ]
  [ ! -e "$STUB/ruby.log" ]
}

@test "shell: no bundle says ppm install anfs/ui; an out-of-date one anfs ui restart; no Ruby says so" {
  run --separate-stderr anfs-ui shell acme </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"the dashboard's bundle is not installed"* && "$stderr" == *"ppm install anfs/ui"* ]] || { echo "$stderr"; false; }
  mkdir -p "$BUNDLE"
  run --separate-stderr anfs-ui shell acme </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"not the app's lock"* && "$stderr" == *"anfs ui restart"* ]] || { echo "$stderr"; false; }
  [ ! -e "$STUB/ruby.log" ]
  _ANFS_UI_BREW_PREFIXES="$T/none" run --separate-stderr anfs-ui shell acme </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no Ruby for the dashboard"* ]] || { echo "$stderr"; false; }
}
