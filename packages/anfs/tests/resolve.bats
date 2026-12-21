#!/usr/bin/env bats
# lib/anfs/resolve.sh, the one lookup library: finding definitions in a tool's local origin and the
# sources that hold its directory, resolving a name (first match, or ppm's layers), and ordering
# them by dependency. One tool's directory stands in for all: the code never looks at which.
# Run: bats packages/anfs/tests/

load not

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  # shellcheck source=/dev/null
  export ANFS_LOG=off
  CLI_TOOL=tool
  source "$lib/log.sh"
  source "$lib/sources.sh"
  source "$lib/resolve.sh"

  T="$BATS_TEST_TMPDIR"
  GITSRC_USER_LIST="$T/user.list"
  GITSRC_SYSTEM_LIST="$T/system.list"
  GITSRC_REPOS_DIR="$T/sources"
  GITSRC_LINK_LOCAL=false
  # Priority order: hi, mid, lo
  printf 'file:///x/hi.git  hi\nfile:///x/mid.git  mid\nfile:///x/lo.git  lo\n' > "$GITSRC_USER_LIST"
}

# res <source> <name> [dep...]: a resource under things/, with its deps
res() {
  local dir="$T/sources/$1/things/$2" d
  mkdir -p "$dir"
  : > "$dir/deps"
  shift 2
  for d in "$@"; do echo "$d" >> "$dir/deps"; done
}
deps_of() { cat "$1/deps" 2>/dev/null || true; }

@test "sources: only the ones holding the directory, in priority order" {
  res hi a
  res lo b
  mkdir -p "$T/sources/mid/other"
  anfs_sources things
  [ "${ANFS_SRC_NAMES[*]}" = "hi lo" ]
  anfs_is_source lo
  not anfs_is_source mid
}

@test "find: a name matches every layer; source/name only that one" {
  res hi a; res lo a
  anfs_sources things
  run anfs_find things a
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == 0$'\t'hi$'\t'* ]]
  run anfs_find things lo/a
  [ "${#lines[@]}" -eq 1 ]
  run anfs_find things nope
  [ "$status" -ne 0 ]
}

@test "list: every resource, or a source's" {
  res hi a; res lo b; res lo c
  anfs_sources things
  run anfs_list things
  [ "$output" = "$(printf 'hi/a\nlo/b\nlo/c')" ]
  run anfs_list things lo
  [ "$output" = "$(printf 'lo/b\nlo/c')" ]
}

@test "resolve: dependencies first, each once" {
  res hi app lib util
  res hi lib util
  res hi util
  anfs_sources things
  anfs_resolve things deps_of app
  [ "${ANFS_ORDER[*]}" = "hi/util hi/lib hi/app" ]
}

@test "resolve: layers land together, highest priority first" {
  res hi git
  res lo git
  anfs_sources things
  ANFS_RESOLVE_LAYERS=true
  anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git lo/git" ]
}

@test "resolve: a dependency resolves to the same or a lower-priority source only" {
  res hi base
  res lo app base
  anfs_sources things
  run anfs_resolve things deps_of lo/app
  [ "$status" -ne 0 ]
  [[ "$output" == *"thing 'base' not found"* || "$output" == *"'base' not found"* ]]
}

@test "resolve: a dependency on a sibling layer is satisfied by the group" {
  res hi git lo/git
  res lo git
  anfs_sources things
  ANFS_RESOLVE_LAYERS=true
  anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git lo/git" ]
}

@test "resolve: a cycle is fatal" {
  res hi a b
  res hi b a
  anfs_sources things
  run anfs_resolve things deps_of a
  [ "$status" -ne 0 ]
  [[ "$output" == *"circular dependency"* ]]
}

@test "resolve: a name is its first match, a dependency the first at or below the dependent" {
  res hi org
  res mid tech org
  res mid org
  res lo org
  anfs_sources things
  anfs_resolve things deps_of mid/tech
  [ "${ANFS_ORDER[*]}" = "mid/org mid/tech" ]
  anfs_resolve things deps_of org
  [ "${ANFS_ORDER[*]}" = "hi/org" ]
  # a qualified dependency above the dependent is refused too
  res lo app hi/org
  run anfs_resolve things deps_of lo/app
  [ "$status" -ne 0 ]
}

@test "resolve: ANFS_RESOLVE_LAYERS (ppm's) takes every layer; the default the first" {
  res hi git
  res lo git
  anfs_sources things
  anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git" ]
  ANFS_RESOLVE_LAYERS=true anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git lo/git" ]
}

@test "find: ANFS_NAME_NEST takes the first segment as the source only when it is one" {
  res hi main/tech
  res lo main/org
  anfs_sources things
  ANFS_NAME_NEST=true run anfs_find things main/org
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == 1$'\t'lo$'\t'* ]]
  ANFS_NAME_NEST=true run anfs_find things lo/main/org
  [ "${lines[0]}" = 1$'\t'lo$'\t'"$T/sources/lo/things/main/org" ]
  ANFS_NAME_NEST=true run anfs_find things hi/main/org
  [ "$status" -ne 0 ]
  # a source's alone is no name without a marker
  ANFS_NAME_NEST=true run anfs_find things hi
  [ "$status" -ne 0 ]
}

@test "find: ANFS_RESOLVE_MARKER skips a directory without it; the source alone is its own directory" {
  res hi a/b/c
  touch "$T/sources/hi/things/a/b/c/marker"
  touch "$T/sources/hi/things/marker"
  anfs_sources things
  ANFS_NAME_NEST=true ANFS_RESOLVE_MARKER=marker run anfs_find things hi/a/b
  [ "$status" -ne 0 ]
  ANFS_NAME_NEST=true ANFS_RESOLVE_MARKER=marker run anfs_find things a/b/c
  [[ "${lines[0]}" == 0$'\t'hi$'\t'"$T/sources/hi/things/a/b/c" ]]
  ANFS_NAME_NEST=true ANFS_RESOLVE_MARKER=marker run anfs_find things hi
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 0$'\t'hi$'\t'"$T/sources/hi/things" ]
  ANFS_NAME_NEST=true ANFS_RESOLVE_MARKER=marker run anfs_find things mid
  [ "$status" -ne 0 ]
}

@test "resolve: nested names order as source/path, and a source alone as its alias" {
  res hi main/tech main/org lo
  res lo main/org
  touch "$T/sources/hi/things/main/tech/marker" "$T/sources/lo/things/main/org/marker" "$T/sources/lo/things/marker"
  anfs_sources things
  ANFS_NAME_NEST=true ANFS_RESOLVE_MARKER=marker anfs_resolve things deps_of hi/main/tech
  [ "${ANFS_ORDER[*]}" = "lo/main/org lo hi/main/tech" ]
  [ "${ANFS_ORDER_DIRS[1]}" = "$T/sources/lo/things" ]
}

@test "find: without ANFS_NAME_NEST a spec with a / is qualified, and a name is one segment" {
  res hi git
  res lo git
  res lo a/b
  anfs_sources things
  run anfs_find things lo/git
  [ "${#lines[@]}" -eq 1 ]
  run anfs_find things git
  [ "${#lines[@]}" -eq 2 ]
  run anfs_find things lo/a/b
  [ "$status" -ne 0 ]
}

@test "resolve: a bare dependency is every layer of the name, found at or below the dependent" {
  res hi base
  res lo base
  res lo app base
  anfs_sources things
  ANFS_RESOLVE_LAYERS=true
  anfs_resolve things deps_of lo/app
  [ "${ANFS_ORDER[*]}" = "hi/base lo/base lo/app" ]
  # source/name is that layer only
  res lo app2 lo/base
  anfs_resolve things deps_of lo/app2
  [ "${ANFS_ORDER[*]}" = "lo/base lo/app2" ]
  # a layer named already is not ordered twice
  anfs_resolve things deps_of hi/base lo/app
  [ "${ANFS_ORDER[*]}" = "hi/base lo/base lo/app" ]
}

# --- a local origin and a marker (anfs_catalog: pcm's services, pmm's images and machines) ---

# thing <name> <dir>: a definition, a directory with the marker file
thing() { mkdir -p "$2/$1"; : > "$2/$1/thing.yml"; }

# hi, lo hold things/ (lo also a directory without the marker); plain has none; mine is local
catalog() {
  printf 'file:///x/hi.git  hi\nfile:///x/lo.git  lo\nfile:///x/plain.git  plain\n' > "$GITSRC_USER_LIST"
  mkdir -p "$T/sources/plain"
  thing mine "$T/local"
  thing web "$T/sources/hi/things"
  thing web "$T/sources/lo/things"
  thing db "$T/sources/lo/things"
  mkdir -p "$T/sources/lo/things/not-one"
  anfs_catalog things thing.yml local "$T/local"
}

@test "catalog: the local origin first, then the sources that hold the kind, in priority order" {
  catalog
  [ "${ANFS_SRC_NAMES[*]}" = "local hi lo" ]
  [ "${ANFS_SRC_KDIRS[0]}" = "$T/local" ]
  [ -z "${ANFS_SRC_DIRS[0]}" ]
  [ "${ANFS_SRC_DIRS[2]}" = "$T/sources/lo" ]
  [ "$(anfs_source_kdir lo)" = "$T/sources/lo/things" ]
  [ "$(anfs_source_index local)" = 0 ]
  [ "$(anfs_source_index lo)" = 2 ]
  [ "$(anfs_source_index plain)" = 9999 ]
  run anfs_source_kdir plain
  [ "$status" -eq 1 ]
}

@test "catalog: a source whose alias is the local one is ignored, and said so" {
  printf 'file:///x/local.git  local\n' > "$GITSRC_SYSTEM_LIST"
  mkdir -p "$T/sources/local/things"
  catalog
  run anfs_catalog things thing.yml local "$T/local"
  [[ "$output" == *"ignoring source alias 'local'"* ]]
  [ "${ANFS_SRC_NAMES[*]}" = "local hi lo" ]
  [ "${ANFS_SRC_KDIRS[0]}" = "$T/local" ]
}

@test "id: a plain name is the highest-priority origin that has it; source/name is itself" {
  catalog
  [ "$(anfs_id web)" = hi/web ]
  [ "$(anfs_id lo/web)" = lo/web ]
  [ "$(anfs_id mine)" = local/mine ]
  [ "$(anfs_id db)" = lo/db ]
  [ "$(anfs_dir lo/db)" = "$T/sources/lo/things/db" ]
  [ "$(anfs_dir local/mine)" = "$T/local/mine" ]
}

@test "id refuses what is not a definition: unknown, without the marker, or too deep" {
  catalog
  run anfs_id nope
  [ "$status" -eq 1 ]
  run anfs_id lo/not-one
  [ "$status" -eq 1 ]
  run anfs_id hi/db
  [ "$status" -eq 1 ]
  run anfs_id a/b/c
  [ "$status" -eq 1 ]
  run anfs_id ""
  [ "$status" -eq 1 ]
}

@test "id from a priority index: only that origin or lower ones (the dependency rule)" {
  catalog
  [ "$(anfs_id web 2)" = lo/web ]
  run anfs_id hi/web 2
  [ "$status" -eq 1 ]
  run anfs_id mine 1
  [ "$status" -eq 1 ]
}

@test "ids: every definition, shadowed ones too; effective_ids one per name" {
  catalog
  run anfs_ids
  [ "${lines[*]}" = "local/mine hi/web lo/db lo/web" ]
  run anfs_effective_ids
  [ "${lines[*]}" = "local/mine hi/web lo/db" ]
  run anfs_list things lo
  [ "${lines[*]}" = "lo/db lo/web" ]
}

@test "resolve over a catalog: the local origin may depend on anything, a source not on local" {
  catalog
  printf 'web\n' > "$T/local/mine/deps"
  printf 'mine\n' > "$T/sources/lo/things/db/deps"
  anfs_resolve things deps_of local/mine
  [ "${ANFS_ORDER[*]}" = "hi/web local/mine" ]
  run anfs_resolve things deps_of lo/db
  [ "$status" -ne 0 ]
}

# --- inactive sources (anfs-xe2c) -----------------------------------------------------------------

# The same priority, mid inactive (YAML lists)
inactive_mid() {
  rm -f "$GITSRC_USER_LIST"
  GITSRC_USER_LIST="$T/user.yml"
  printf 'sources:\n  hi: {url: file:///x/hi.git}\n  mid: {url: file:///x/mid.git, active: false}\n  lo: {url: file:///x/lo.git}\n' > "$GITSRC_USER_LIST"
}

@test "inactive: a bare name passes over it, its full name reaches it" {
  inactive_mid
  res mid a; res lo a; res mid only
  anfs_sources things
  [ "${ANFS_SRC_NAMES[*]}" = "mid lo" ]
  [ "${ANFS_SRC_ACTIVE[*]}" = "false true" ]
  run anfs_find things a
  [ "$output" = "1"$'\t'"lo"$'\t'"$T/sources/lo/things/a" ]
  run anfs_find things mid/a
  [[ "$output" == 0$'\t'mid$'\t'* ]]
  run anfs_find things only
  [ "$status" -ne 0 ]
  [ "$(anfs_inactive_hint only)" = " (mid/only: in an inactive source, reached only by its full name)" ]
  [ -z "$(anfs_inactive_hint mid/only)" ]
  # listed in full, but no bare name resolves to it
  [ "$(anfs_ids)" = "$(printf 'mid/a\nmid/only\nlo/a')" ]
  [ "$(anfs_effective_ids)" = "lo/a" ]
}

@test "inactive: its layers are not a bare name's (ppm); its own bare dependencies are found in it" {
  inactive_mid
  res hi git; res mid git; res lo git
  res mid app helper git; res mid helper
  anfs_sources things
  ANFS_RESOLVE_LAYERS=true anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git lo/git" ]
  # by its full name: its definition, its own bare helper, and git's active layers at or below it
  # with its own
  ANFS_RESOLVE_LAYERS=true anfs_resolve things deps_of mid/app
  [ "${ANFS_ORDER[*]}" = "mid/helper hi/git mid/git lo/git mid/app" ]
  anfs_resolve things deps_of mid/app
  [ "${ANFS_ORDER[*]}" = "mid/helper mid/git mid/app" ]
  run anfs_resolve things deps_of app
  [ "$status" -ne 0 ]
  [[ "$output" == *"not found (mid/app: in an inactive source"* ]]
}
