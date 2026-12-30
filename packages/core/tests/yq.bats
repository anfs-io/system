#!/usr/bin/env bats
# lib/anfs/paths.sh: the yq floor (report 70c5f942). Every tool that loads paths.sh checks the yq
# first on PATH against ANFS_YQ_MIN once a command (_ANFS_YQ_CHECKED, exported) and, below it,
# says `<tool>: needs yq >= X, found Y` and exits 69, never a silent 1 from a yq expression the old
# yq cannot parse. The yq here is a fake whose --version is the test's; anything else it hands to
# the real one.
# Run: timeout 120 bats packages/core/tests/yq.bats </dev/null

load not
bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$ROOT/distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME ANFS_LIB _ANFS_YQ_CHECKED
  mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
  CALLS="$BATS_TEST_TMPDIR/version-calls"
  REAL_YQ=$(command -v yq)
  fake_yq 4.55.1
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  [ "$(command -v yq)" = "$BATS_TEST_TMPDIR/bin/yq" ]
}

# yq on PATH whose --version says <version> (a whole line when it has a space) and is logged
fake_yq() {
  local line="yq (https://github.com/mikefarah/yq/) version v$1"
  [[ "$1" != *" "* ]] || line="$1"
  printf '#!/bin/sh\nif [ "$1" = --version ]; then echo x >> "%s"; echo "%s"; exit 0; fi\nexec "%s" "$@"\n' \
    "$CALLS" "$line" "$REAL_YQ" > "$BATS_TEST_TMPDIR/bin/yq"
  chmod +x "$BATS_TEST_TMPDIR/bin/yq"
}

calls() { if [ -f "$CALLS" ]; then wc -l < "$CALLS" | tr -d ' '; else echo 0; fi; }

load_paths() { bash -c 'source "$1/paths.sh"; echo loaded' _ "$LIB" </dev/null; }

@test "below the floor: a tool's help says which yq it needs (69), never a silent 1" {
  fake_yq 4.52.4
  run --separate-stderr "$ROOT/distro/bin/anfs" -h </dev/null
  [ "$status" -eq 69 ]
  [ -z "$output" ]
  [[ "$stderr" == "anfs: needs yq >= 4.54.1, found 4.52.4 ("*"): brew upgrade yq" ]]
  # a package's tool, run from its checkout, as the report's was
  run --separate-stderr env ANFS_LIB="$LIB" "$ROOT/packages/hrm/home/.local/bin/hrm" -h </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == "hrm: needs yq >= 4.54.1, found 4.52.4 "* ]]
  [ "$(calls)" -eq 2 ]
}

@test "the floor is compared field by field as numbers" {
  for v in 4.53.6 4.9.99 3.99.99; do
    fake_yq "$v"
    run load_paths
    [ "$status" -eq 69 ] || { echo "$v: $status $output"; false; }
    [[ "$output" == *"needs yq >= 4.54.1, found $v "* ]]
  done
  for v in 4.54.1 4.54.10 4.100.0 5.0.0; do
    fake_yq "$v"
    run load_paths
    [ "$status" -eq 0 ] || { echo "$v: $status $output"; false; }
    [ "$output" = loaded ]
  done
}

@test "a yq that is not mikefarah's: its own words, found" {
  fake_yq "yq 3.4.3"
  run load_paths
  [ "$status" -eq 69 ]
  [[ "$output" == *"needs yq >= 4.54.1, found yq 3.4.3 ("* ]]
}

@test "once a command: what it starts is not asked again; another yq is; nothing is written" {
  before=$(cd "$HOME" && find . | LC_ALL=C sort)
  run bash -c 'source "$1/paths.sh"; echo "$_ANFS_YQ_CHECKED"; bash -c "source \"\$1/paths.sh\"; echo child" _ "$1"' _ "$LIB" </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "$BATS_TEST_TMPDIR/bin/yq"$'\n'child ]
  [ "$(calls)" -eq 1 ]
  # the check leaves the home as it was (a dry run writes nothing)
  [ "$before" = "$(cd "$HOME" && find . | LC_ALL=C sort)" ]
  # a tool started by one that checked this yq: not asked
  run env _ANFS_YQ_CHECKED="$BATS_TEST_TMPDIR/bin/yq" "$ROOT/distro/bin/anfs" -h </dev/null
  [ "$status" -eq 0 ]
  [ "$(calls)" -eq 1 ]
  # what was checked was another yq: this one is asked, and is below the floor
  fake_yq 4.52.4
  run env _ANFS_YQ_CHECKED=/elsewhere/yq bash -c 'source "$1/paths.sh"' _ "$LIB" </dev/null
  [ "$status" -eq 69 ]
  [ "$(calls)" -eq 2 ]
}

@test "no yq on PATH: paths.sh loads; the commands that need it say so" {
  [ ! -e /usr/bin/yq ] && [ ! -e /bin/yq ] || skip "the system has a yq of its own"
  mkdir -p "$BATS_TEST_TMPDIR/nobin"
  ln -s "$BASH" "$BATS_TEST_TMPDIR/nobin/bash"
  run env PATH="$BATS_TEST_TMPDIR/nobin:/usr/bin:/bin" bash -c 'source "$1/paths.sh"; echo loaded' _ "$LIB" </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = loaded ]
}

@test "the minimum is declared where yq is: ppm's package.yml names ANFS_YQ_MIN's value" {
  min=$(bash -c 'source "$1/paths.sh"; echo "$ANFS_YQ_MIN"' _ "$LIB" </dev/null)
  [ -n "$min" ]
  grep -q "yq $min or newer" "$ROOT/packages/ppm/package.yml"
}
