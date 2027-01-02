#!/usr/bin/env bats
# lib/anfs/kinds.sh: the kinds register's cache ($ANFS_STATE_HOME/kinds/declared) is built from
# ppm's tracker, and only from it: a library that finds no tracker (none, or one it cannot read: a
# checkout looking for it at another path) keeps the cache as it is and writes nothing, so every
# store's record kinds are never lost to an empty register (anfs-vssaf).
# Run: timeout 120 bats packages/core/tests/kinds-cache.bats </dev/null

load not

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_STATE_HOME="$HOME/.local/state" ANFS_STATE_HOME="$HOME/.local/state/anfs"
  unset ANFS_PPM_STATE_HOME ANFS_PACKAGE_ROOT
  CACHE="$ANFS_STATE_HOME/kinds/declared"
  mkdir -p "${CACHE%/*}" "$BATS_TEST_TMPDIR/bin"
  printf '%s\n' "notes record note dsm - package=anfs/dsm -- Notes" > "$CACHE"
  # older than the library and everything else: a library newer than it would build it again
  touch -t 200001010000 "$CACHE"
  # a ppm that would answer nothing installed: what an empty register is made from
  printf '#!/bin/sh\necho "[]"\n' > "$BATS_TEST_TMPDIR/bin/ppm"
  chmod +x "$BATS_TEST_TMPDIR/bin/ppm"
  export _ANFS_DISTRO_BIN="$BATS_TEST_TMPDIR/bin"
  before=$(cat "$CACHE")
}

kinds() { bash -c 'source "$1/kinds.sh"; anfs_kinds record' _ "$LIB"; }

@test "no ppm tracker: the cache is read as it is and never written" {
  run kinds
  [ "$status" -eq 0 ]
  [ "$output" = notes ]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "a tracker it cannot read: the cache is kept, nothing written" {
  [[ $(id -u) -ne 0 ]] || skip "root reads any directory"
  mkdir -p "$ANFS_STATE_HOME/tools/ppm/installed"
  chmod 000 "$ANFS_STATE_HOME/tools/ppm/installed"
  run kinds
  chmod 755 "$ANFS_STATE_HOME/tools/ppm/installed"
  [ "$output" = notes ]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "the tracker at its place: the cache is built from ppm again" {
  mkdir -p "$ANFS_STATE_HOME/tools/ppm/installed"
  run kinds
  [ "$status" -eq 0 ]
  [ "$(cat "$CACHE")" != "$before" ]
  ! grep -q notes "$CACHE"
}

# A failed build keeps the register (anfs-vrahl): the tracker newer than the cache, ppm answering an
# installed package's kinds, and a step that fails; the cache is replaced only by a whole build
declaring() {
  mkdir -p "$ANFS_STATE_HOME/tools/ppm/installed/anfs"
  printf 'version: 1\n' > "$ANFS_STATE_HOME/tools/ppm/installed/anfs/hrm.yml"
  cat > "$BATS_TEST_TMPDIR/bin/ppm" <<'SH'
#!/bin/sh
echo '[{"package":"anfs/hrm","status":"installed","value":"[{\"name\":\"people\",\"noun\":\"person\"}]"}]'
SH
}

# yq on PATH that does <what> for the build's calls (-p json), the real one for every other
fake_yq() {
  local real
  real=$(command -v yq)
  printf '#!/bin/sh\nfor a; do [ "$a" = json ] && { %s; }; done\nexec %s "$@"\n' "$1" "$real" > "$BATS_TEST_TMPDIR/bin/yq"
  chmod +x "$BATS_TEST_TMPDIR/bin/yq"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  [ "$(command -v yq)" = "$BATS_TEST_TMPDIR/bin/yq" ]
}

build() { bash -c 'source "$1/kinds.sh"; _anfs_kinds_build "$2"' _ "$LIB" "$CACHE"; }

@test "the build's yq fails: the register is kept as it was, the build says 1" {
  declaring
  fake_yq 'exit 1'
  run build
  [ "$status" -ne 0 ]
  [ "$(cat "$CACHE")" = "$before" ]
  [ -z "$(ls "${CACHE%/*}" | grep -v '^declared$')" ]
  run kinds
  [ "$output" = notes ]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "the build's yq answers no kind of an installed package that declares one: kept, 1" {
  declaring
  fake_yq 'case "$*" in *")] | length") echo 1;; esac; exit 0'
  run build
  [ "$status" -ne 0 ]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "ppm fails: kept, 1" {
  declaring
  printf '#!/bin/sh\necho "[{"\nexit 1\n' > "$BATS_TEST_TMPDIR/bin/ppm"
  run build
  [ "$status" -ne 0 ]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "a whole build replaces it: the installed package's kinds" {
  declaring
  run build
  [ "$status" -eq 0 ]
  grep -qx 'people resource person hrm person.yml package=anfs/hrm' "$CACHE"
  ! grep -q notes "$CACHE"
}

@test "ppm's rows without their values (a column missing): kept, 1" {
  declaring
  printf '#!/bin/sh\necho %s\n' "'[{\"package\":\"anfs/hrm\",\"status\":\"installed\"}]'" > "$BATS_TEST_TMPDIR/bin/ppm"
  run build
  [ "$status" -ne 0 ]
  [ "$(cat "$CACHE")" = "$before" ]
}

# ppm caught mid-merge (its package.yml files changing under it) answers [] or nothing while an
# installed package's manifest declares kinds (anfs-rzsxm): no register, kept, 1
manifest_declaring() {
  local src="$BATS_TEST_TMPDIR/src/hrm"
  mkdir -p "$src/home/.local/bin" "$HOME/.local/bin" "$ANFS_STATE_HOME/tools/ppm/installed/anfs"
  printf 'name: hrm\nmeta:\n  kinds:\n    - {name: people, noun: person}\n' > "$src/package.yml"
  printf '#!/bin/sh\n' > "$src/home/.local/bin/hrm"
  ln -s "$src/home/.local/bin/hrm" "$HOME/.local/bin/hrm"
  printf 'version: 1\nfiles: [.local/bin/hrm]\n' > "$ANFS_STATE_HOME/tools/ppm/installed/anfs/hrm.yml"
  [ "$(bash -c 'source "$1/../ppm/installed.sh"; ppm_installed_manifests' _ "$LIB")" = "$src/package.yml" ]
}

@test "ppm answers [] while an installed package's manifest declares kinds: kept, 1" {
  manifest_declaring
  run build
  [ "$status" -ne 0 ]
  [ "$(cat "$CACHE")" = "$before" ]
  [ -z "$(ls "${CACHE%/*}" | grep -v '^declared$')" ]
}

@test "ppm answers nothing while an installed package's manifest declares kinds: kept, 1" {
  manifest_declaring
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/ppm"
  run build
  [ "$status" -ne 0 ]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "ppm answers [] and no installed manifest declares kinds: the register is written" {
  manifest_declaring
  printf 'name: hrm\n' > "$BATS_TEST_TMPDIR/src/hrm/package.yml"
  run build
  [ "$status" -eq 0 ]
  grep -qx "#watch $BATS_TEST_TMPDIR/src/hrm/package.yml" "$CACHE"
  ! grep -q notes "$CACHE"
}

# An empty or malformed cache is no register (vjrs9p6vf0: a test helper run outside its env emptied
# the real one, newer than ppm's tracker, and every index built from it had no record): with a
# package installed, a cache with neither a #watch line nor a kind's line is built again
all_kinds() { bash -c 'source "$1/kinds.sh"; anfs_kinds' _ "$LIB"; }

@test "an empty cache, newer than the tracker and the library: built again from ppm" {
  declaring
  : > "$CACHE"
  touch -t 203001010000 "$CACHE"
  run all_kinds
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'people$'\n'* ]]
  grep -qx 'people resource person hrm person.yml package=anfs/hrm' "$CACHE"
}

@test "a cache of no kind's line (malformed), newer than the tracker: built again from ppm" {
  declaring
  printf 'garbage\n\n' > "$CACHE"
  touch -t 203001010000 "$CACHE"
  run all_kinds
  [[ $'\n'"$output"$'\n' == *$'\n'people$'\n'* ]]
  grep -qx 'people resource person hrm person.yml package=anfs/hrm' "$CACHE"
  not grep -q garbage "$CACHE"
}

@test "a cache of kinds' lines, newer than the tracker: read as it is, not built again" {
  declaring
  touch -t 203001010000 "$CACHE"
  run all_kinds
  [[ $'\n'"$output"$'\n' == *$'\n'notes$'\n'* ]]
  [ "$(cat "$CACHE")" = "$before" ]
}

@test "an empty cache and nothing installed: read as it is (no kind to build from)" {
  mkdir -p "$ANFS_STATE_HOME/tools/ppm/installed"
  : > "$CACHE"
  touch -t 203001010000 "$CACHE"
  printf '#!/bin/sh\necho called >> "%s"\necho "[]"\n' "$BATS_TEST_TMPDIR/ppm.log" > "$BATS_TEST_TMPDIR/bin/ppm"
  run all_kinds
  [ "$status" -eq 0 ]
  [ ! -s "$CACHE" ]
  [ ! -e "$BATS_TEST_TMPDIR/ppm.log" ]
}
