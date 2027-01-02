#!/usr/bin/env bats
# lib/anfs/resolve.sh, the one lookup library: finding resources in a tool's local origin and the
# sources that hold its directory, resolving a name (first match, or ppm's layers), and ordering
# them by dependency. One tool's directory stands in for all: the code never looks at which.
# Run: bats packages/core/tests/

load not
load orgs
load kinds

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  # shellcheck source=/dev/null
  export ANFS_LOG=off
  CLI_TOOL=tool
  source "$lib/log.sh"
  source "$lib/sources.sh"
  source "$lib/resolve.sh"

  T="$BATS_TEST_TMPDIR"
  GITSRC_LIST="$T/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$T/sources"
  GITSRC_LINK_LOCAL=false
  # Priority order: hi, mid, lo
  auto hi mid lo
}

# auto <org>...: the machine's list anew, these organisations in this order, each resolve: auto
auto() {
  local o
  rm -f "$GITSRC_LIST"
  for o in "$@"; do org "$o" resolve=auto; done
}

# res <source> <name> [dep...]: a resource under things/, with its deps
res() {
  local dir="$T/sources/$1" d
  [[ "$1" == */* ]] || dir="$dir/anfs"
  dir="$dir/things/$2"
  mkdir -p "$dir"
  : > "$dir/deps"
  shift 2
  for d in "$@"; do echo "$d" >> "$dir/deps"; done
}
deps_of() { cat "$1/deps" 2>/dev/null || true; }

@test "sources: only the ones holding the directory, in priority order" {
  res hi a
  res lo b
  mkdir -p "$T/sources/mid/anfs/other"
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
  _ANFS_RESOLVE_LAYERS=true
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
  _ANFS_RESOLVE_LAYERS=true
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

@test "resolve: _ANFS_RESOLVE_LAYERS (ppm's) takes every layer; the default the first" {
  res hi git
  res lo git
  anfs_sources things
  anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git" ]
  _ANFS_RESOLVE_LAYERS=true anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git lo/git" ]
}

@test "find: _ANFS_NAME_NEST takes the first segment as the source only when it is one" {
  res hi main/tech
  res lo main/org
  anfs_sources things
  _ANFS_NAME_NEST=true run anfs_find things main/org
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == 1$'\t'lo$'\t'* ]]
  _ANFS_NAME_NEST=true run anfs_find things lo/main/org
  [ "${lines[0]}" = 1$'\t'lo$'\t'"$T/sources/lo/anfs/things/main/org" ]
  _ANFS_NAME_NEST=true run anfs_find things hi/main/org
  [ "$status" -ne 0 ]
  # a source's alone is no name without a marker
  _ANFS_NAME_NEST=true run anfs_find things hi
  [ "$status" -ne 0 ]
}

@test "find: _ANFS_RESOLVE_MARKER skips a directory without it; the source alone is its own directory" {
  res hi a/b/c
  touch "$T/sources/hi/anfs/things/a/b/c/marker"
  touch "$T/sources/hi/anfs/things/marker"
  anfs_sources things
  _ANFS_NAME_NEST=true _ANFS_RESOLVE_MARKER=marker run anfs_find things hi/a/b
  [ "$status" -ne 0 ]
  _ANFS_NAME_NEST=true _ANFS_RESOLVE_MARKER=marker run anfs_find things a/b/c
  [[ "${lines[0]}" == 0$'\t'hi$'\t'"$T/sources/hi/anfs/things/a/b/c" ]]
  _ANFS_NAME_NEST=true _ANFS_RESOLVE_MARKER=marker run anfs_find things hi
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 0$'\t'hi$'\t'"$T/sources/hi/anfs/things" ]
  _ANFS_NAME_NEST=true _ANFS_RESOLVE_MARKER=marker run anfs_find things mid
  [ "$status" -ne 0 ]
}

@test "resolve: nested names order as source/path, and an organisation alone as its name" {
  res hi main/tech main/org lo
  res lo main/org
  touch "$T/sources/hi/anfs/things/main/tech/marker" "$T/sources/lo/anfs/things/main/org/marker" "$T/sources/lo/anfs/things/marker"
  anfs_sources things
  _ANFS_NAME_NEST=true _ANFS_RESOLVE_MARKER=marker anfs_resolve things deps_of hi/main/tech
  [ "${ANFS_ORDER[*]}" = "lo/main/org lo hi/main/tech" ]
  [ "${ANFS_ORDER_DIRS[1]}" = "$T/sources/lo/anfs/things" ]
}

@test "find: without _ANFS_NAME_NEST a spec with a / is qualified, and a name is one segment" {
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
  _ANFS_RESOLVE_LAYERS=true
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

# thing <name> <dir>: a resource, a directory with the marker file
thing() { mkdir -p "$2/$1"; : > "$2/$1/thing.yml"; }

# hi, lo hold things/ (lo also a directory without the marker); plain has none; mine is local
catalog() {
  auto hi lo plain
  mkdir -p "$T/sources/plain/anfs"
  thing mine "$T/local"
  thing web "$T/sources/hi/anfs/things"
  thing web "$T/sources/lo/anfs/things"
  thing db "$T/sources/lo/anfs/things"
  mkdir -p "$T/sources/lo/anfs/things/not-one"
  anfs_catalog things thing.yml local "$T/local"
}

@test "catalog: the local origin first, then the sources that hold the kind, in priority order" {
  catalog
  [ "${ANFS_SRC_NAMES[*]}" = "local hi lo" ]
  [ "${ANFS_SRC_KDIRS[0]}" = "$T/local" ]
  [ -z "${ANFS_SRC_DIRS[0]}" ]
  [ "${ANFS_SRC_DIRS[2]}" = "$T/sources/lo/anfs" ]
  [ "$(anfs_source_kdir lo)" = "$T/sources/lo/anfs/things" ]
  [ "$(anfs_source_index local)" = 0 ]
  [ "$(anfs_source_index lo)" = 2 ]
  [ "$(anfs_source_index plain)" = 9999 ]
  run anfs_source_kdir plain
  [ "$status" -eq 1 ]
}

@test "catalog: an organisation named as the local origin is ignored, and said so" {
  catalog
  auto local hi lo
  mkdir -p "$T/sources/local/anfs/things"
  run anfs_catalog things thing.yml local "$T/local"
  [[ "$output" == *"ignoring the organisation 'local'"* ]]
  [ "${ANFS_SRC_NAMES[*]}" = "local hi lo" ]
  [ "${ANFS_SRC_KDIRS[0]}" = "$T/local" ]
}

@test "id: a plain name is the highest-priority origin that has it; source/name is itself" {
  catalog
  [ "$(anfs_id web)" = hi/web ]
  [ "$(anfs_id lo/web)" = lo/web ]
  [ "$(anfs_id mine)" = local/mine ]
  [ "$(anfs_id db)" = lo/db ]
  [ "$(anfs_dir lo/db)" = "$T/sources/lo/anfs/things/db" ]
  [ "$(anfs_dir local/mine)" = "$T/local/mine" ]
}

@test "id refuses what is not a resource: unknown, without the marker, or too deep" {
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

@test "ids: every resource, shadowed ones too; effective_ids one per name" {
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
  printf 'mine\n' > "$T/sources/lo/anfs/things/db/deps"
  anfs_resolve things deps_of local/mine
  [ "${ANFS_ORDER[*]}" = "hi/web local/mine" ]
  run anfs_resolve things deps_of lo/db
  [ "$status" -ne 0 ]
}

# --- explicit sources (anfs-xe2c; resolve: explicit, anfs-25m4x) ---------------------------------

# The same priority, mid explicit
explicit_mid() {
  auto hi mid lo
  org mid resolve=explicit
}

@test "explicit: a bare name passes over it, its full name reaches it" {
  explicit_mid
  res mid a; res lo a; res mid only
  anfs_sources things
  [ "${ANFS_SRC_NAMES[*]}" = "mid lo" ]
  [ "${ANFS_SRC_RESOLVE[*]}" = "explicit auto" ]
  run anfs_find things a
  [ "$output" = "1"$'\t'"lo"$'\t'"$T/sources/lo/anfs/things/a" ]
  run anfs_find things mid/a
  [[ "$output" == 0$'\t'mid$'\t'* ]]
  run anfs_find things only
  [ "$status" -ne 0 ]
  [ "$(anfs_explicit_hint only)" = " (mid/only: in an explicit source (resolve: explicit), reached only by its full name)" ]
  [ -z "$(anfs_explicit_hint mid/only)" ]
  # listed in full, but no bare name resolves to it
  [ "$(anfs_ids)" = "$(printf 'mid/a\nmid/only\nlo/a')" ]
  [ "$(anfs_effective_ids)" = "lo/a" ]
}

@test "explicit: its layers are not a bare name's (ppm); its own bare dependencies are found in it" {
  explicit_mid
  res hi git; res mid git; res lo git
  res mid app helper git; res mid helper
  anfs_sources things
  _ANFS_RESOLVE_LAYERS=true anfs_resolve things deps_of git
  [ "${ANFS_ORDER[*]}" = "hi/git lo/git" ]
  # by its full name: its resource, its own bare helper, and git's auto layers at or below it
  # with its own
  _ANFS_RESOLVE_LAYERS=true anfs_resolve things deps_of mid/app
  [ "${ANFS_ORDER[*]}" = "mid/helper hi/git mid/git lo/git mid/app" ]
  anfs_resolve things deps_of mid/app
  [ "${ANFS_ORDER[*]}" = "mid/helper mid/git mid/app" ]
  run anfs_resolve things deps_of app
  [ "$status" -ne 0 ]
  [[ "$output" == *"not found (mid/app: in an explicit source"* ]]
}

# --- organisations: an address is <org>/<name>, across all the organisation's sources ---------

# orgs [<key>=<value> for anfs] [<key>=<value> for lo]: the machine's list with the organisation
# anfs (its default source, sources/anfs/anfs, and its sources anfs/kernel and anfs/extensions),
# then the organisation lo; both resolve: auto
orgs() {
  auto anfs lo
  src anfs/kernel origin=system
  src anfs/extensions origin=stack
  [[ -z "${1:-}" ]] || org anfs "$1"
  [[ -z "${2:-}" ]] || org lo "$2"
}

@test "orgs: a name two of an organisation's sources define is refused, the warning naming both" {
  orgs
  res anfs/kernel x
  res anfs/extensions x
  res anfs/kernel y
  anfs_sources things
  run anfs_find things anfs/x
  [ "$status" -ne 0 ]
  [[ "$output" == *"anfs/x is defined by two of anfs's sources, anfs/kernel and anfs/extensions"* ]]
  [ "$(anfs_list things 2>/dev/null)" = "anfs/y" ]
  [[ "$(anfs_list things 2>&1 >/dev/null)" == *"anfs/kernel and anfs/extensions"* ]]
}

@test "orgs: <org>/<name> reaches a package only another of its sources holds" {
  orgs
  res anfs a
  res anfs/extensions hammer
  anfs_sources things
  [ "$(anfs_id anfs/hammer)" = anfs/hammer ]
  [ "$(anfs_dir anfs/hammer)" = "$T/sources/anfs/extensions/things/hammer" ]
  [ "$(anfs_id anfs/a)" = anfs/a ]
  [ "$(anfs_list things | sort | paste -sd' ' -)" = "anfs/a anfs/hammer" ]
}

@test "orgs: core/x is not found: core is a source of anfs's, no organisation" {
  orgs
  res anfs/kernel x
  anfs_sources things
  run anfs_id core/x
  [ "$status" -ne 0 ]
  run anfs_id stack/x
  [ "$status" -ne 0 ]
  [ "$(anfs_id anfs/x)" = anfs/x ]
}

@test "orgs: a bare name resolves by organisation priority" {
  orgs priority=2 priority=1
  res anfs/kernel git
  res lo git
  anfs_sources things
  [ "${ANFS_SRC_NAMES[0]}" = lo ]
  [ "$(anfs_id git)" = lo/git ]
  orgs priority=1 priority=2
  anfs_sources things
  [ "$(anfs_id git)" = anfs/git ]
}

@test "orgs: an explicit organisation passes resolve: explicit to all its sources" {
  orgs resolve=explicit
  res anfs/extensions hammer
  res lo other
  anfs_sources things
  run anfs_id hammer
  [ "$status" -ne 0 ]
  [ "$(anfs_id anfs/hammer)" = anfs/hammer ]
  [[ "$(anfs_explicit_hint hammer)" == *"anfs/hammer"* ]]
  [ "$(anfs_id other)" = lo/other ]
}

# --- the kinds register (kinds.sh): core's, then the installed packages' (acme's blueprints/ and
# targets/, as its declarations' cache holds them) -------------------------------------------------

# declared: the cache of the installed packages' kinds, as ppm's declarations make it
declared() {
  export ANFS_STATE_HOME="$T/state"
  mkdir -p "$ANFS_STATE_HOME/kinds"
  printf '%s\n' "blueprints resource blueprint acme blueprint.yml package=anfs/acme" \
    "targets resource target acme target.yml package=anfs/acme" "items record item wim - package=anfs/wim" \
    "packages resource pkg other p.yml package=x/other" > "$ANFS_STATE_HOME/kinds/declared"
}

# kres <source> <kind> <name>: a resource of <kind> holding its marker (anfs_kind_marker)
kres() {
  local dir="$T/sources/$1"
  [[ "$1" == */* ]] || dir="$dir/anfs"
  anfs_kind_marker "$2"
  mkdir -p "$dir/$2/$3"
  echo "description: $3" > "$dir/$2/$3/$REPLY"
}

@test "kinds register: core's kinds, then the packages' declared; a record type has no marker; core's win a name" {
  declared
  [ "$(anfs_kind blueprints) $(anfs_kind targets) $(anfs_kind packages)" = "blueprint target package" ]
  anfs_kind_marker blueprints; [ "$REPLY" = blueprint.yml ]
  anfs_kind_marker targets; [ "$REPLY" = target.yml ]
  anfs_kind_marker packages; [ "$REPLY" = package.yml ]
  not anfs_kind_marker items
  not anfs_kind_marker nothing
  # core's kinds file names only its own (anfs-k61py): pmm's, wsm's, iso's are declarations
  [ "$(anfs_kinds resource | tr '\n' ' ')" = "packages stacks feeds blueprints targets " ]
  [ "$(anfs_kinds record)" = items ]
  not anfs_tool_dir pmm
  [ "$(anfs_tool_dir acme)" = "blueprints targets" ]
  not anfs_tool_dir dsm
  not anfs_kind_has packages nested
  [ "${ANFS_KIND_PACKAGE[packages]} ${ANFS_KIND_PACKAGE[targets]}" = "core anfs/acme" ]
  [ "$ANFS_TOOLS" = "ppm stm" ]
}

@test "kinds register: this checkout's packages declare pcm's, pmm's, psm's, wsm's and iso's kinds, in their order: (anfs-k61py)" {
  declared
  seed_kinds pcm pmm psm wsm iso
  [ "$(anfs_kinds resource | tr '\n' ' ')" = "packages stacks feeds skills containers machines images spaces isos " ]
  [ "$(anfs_tool_dir pmm)" = "machines images" ]
  anfs_kind_has spaces nested
  anfs_kind_has isos entries
  anfs_kind_marker containers; [ "$REPLY" = compose.yml ]
  # a container's manifest is container.yml, its marker compose.yml (sage ndtesnoyxz Q16)
  [ "${ANFS_KIND_MANIFEST[containers]} ${ANFS_KIND_MARKER[containers]}" = "container.yml compose.yml" ]
  anfs_kind_marker skills; [ "$REPLY" = SKILL.md ]
  [ "${ANFS_KIND_MARKER[packages]}" = package.yml ]
  [ -n "${ANFS_KIND_STACK[containers]}" ] && [ -z "${ANFS_KIND_STACK[spaces]}" ]
  [ "${ANFS_KIND_PACKAGE[containers]}" = anfs/pcm ]
  # the tools that install a kind, core's first and stm last; iso installs none
  [ "$ANFS_TOOLS" = "ppm psm pcm pmm wsm stm" ]
}

@test "kinds register: a record kind kept in a store says where, its id, its alias rule, its fields and links" {
  declared
  anfs_kinds_declare_json anfs/zw '[{"name": "zwork", "class": "record", "noun": "zw", "files": ["zwork/*.md"],
    "fields": ["state", "after"], "store": "zstore", "place": "zwork/{id}-{slug}.md", "id": "engine",
    "alias": {"while": {"state": ["draft", "ready"]}}, "links": ["after"]}, {"name": "zlogs", "class": "state"}]'
  [ "${ANFS_KIND_STORE[zwork]} ${ANFS_KIND_PLACE[zwork]} ${ANFS_KIND_ID[zwork]}" = "zstore zwork/{id}-{slug}.md engine" ]
  [ "${ANFS_KIND_FIELDS[zwork]}|${ANFS_KIND_LINKS[zwork]}|${ANFS_KIND_FILES[zwork]}" = "state after|after|zwork/*.md" ]
  [ "$(printf '%s' "${ANFS_KIND_ALIAS[zwork]}" | base64 -d)" = '{"while":{"state":["draft","ready"]}}' ]
  [ "$(anfs_kinds_stored zstore)" = zwork ]
  [ -z "$(anfs_kinds_stored dsm)" ] && [ -z "${ANFS_KIND_STORE[zlogs]}" ]
}

@test "kinds register: a tool run from its own package knows its kinds, with no declaration installed" {
  declared
  mkdir -p "$T/pkg/zz/home/.local/bin"
  printf 'version: 1\nmeta:\n  kinds:\n    - {name: zeds, installed: true, order: 5, summary: Zeds}\n' > "$T/pkg/zz/package.yml"
  printf '#!/usr/bin/env bash\nsource "$1/kinds.sh"; anfs_kinds_load; echo "${ANFS_KINDS[*]} | ${ANFS_KIND_TOOL[zeds]} ${ANFS_KIND_PACKAGE[zeds]} | $ANFS_TOOLS"\n' > "$T/pkg/zz/home/.local/bin/zz"
  chmod +x "$T/pkg/zz/home/.local/bin/zz"
  mkdir -p "$T/bin2" && ln -s "$T/pkg/zz/home/.local/bin/zz" "$T/bin2/zz"
  run "$T/bin2/zz" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  # core's own state kinds (organizations, sources ... services: anfs's nouns) after core's resource ones
  [ "$output" = "packages stacks feeds organizations sources catalog kinds events services paths zeds blueprints targets items | zz zz | ppm zz stm" ]
}

@test "kinds register: a state kind (a machine's working data: anfs-gptfs Q8) is read, with no manifest, no folder and no tool to install it" {
  declared
  printf '%s\n' "widgets state widget wt - package=anfs/wt" >> "$ANFS_STATE_HOME/kinds/declared"
  anfs_kinds_load
  [ "${ANFS_KIND_CLASS[widgets]} ${ANFS_KIND_NOUN[widgets]} ${ANFS_KIND_TOOL[widgets]}" = "state widget wt" ]
  [ "$(anfs_kinds state | tail -1)" = widgets ]   # after core's own (anfs's: organizations ... services)
  not anfs_kind_marker widgets
  not anfs_tool_dir wt
  [[ " $(anfs_kinds resource | tr '\n' ' ') " != *" widgets "* ]]
  [ "$ANFS_TOOLS" = "ppm stm" ]
}

@test "kinds register: the declarations are read again from ppm's list when its tracker changed" {
  export ANFS_STATE_HOME="$T/state" ANFS_PPM_STATE_HOME="$T/ppm" _ANFS_DISTRO_BIN="$T/bin"
  mkdir -p "$ANFS_PPM_STATE_HOME/installed/anfs" "$_ANFS_DISTRO_BIN"
  cat > "$_ANFS_DISTRO_BIN/ppm" <<'SH'
#!/usr/bin/env bash
[ -z "${_ANFS_KINDS_BUILDING:-}" ] && exit 9
printf '%s' '[{"package":"anfs/hrm","status":"installed","value":"[{\"name\":\"people\",\"noun\":\"person\"}]"},
 {"package":"anfs/wim","status":"outdated","value":"[{\"name\":\"items\",\"class\":\"record\",\"noun\":\"item\"}]"},
 {"package":"anfs/x","status":"missing","value":"[{\"name\":\"xs\"}]"},
 {"package":"anfs/y","status":"installed","value":"{\"name\":\"ys\",\"tool\":\"yy\",\"installed\":true,\"nested\":true,\"summary\":\"Ys: a summary\"}"}]'
SH
  chmod +x "$_ANFS_DISTRO_BIN/ppm"
  # an installed package: its tracker's first link leads to its package.yml, watched
  export HOME="$T/h"
  mkdir -p "$T/src/packages/hrm/home/.config/anfs/tools/hrm" "$HOME/.config/anfs/tools/hrm"
  echo 'version: 1' > "$T/src/packages/hrm/package.yml"
  : > "$T/src/packages/hrm/home/.config/anfs/tools/hrm/hrm.env"
  ln -s "$T/src/packages/hrm/home/.config/anfs/tools/hrm/hrm.env" "$HOME/.config/anfs/tools/hrm/hrm.env"
  printf 'files:\n  - ".config/anfs/tools/hrm/hrm.env"\n' > "$ANFS_PPM_STATE_HOME/installed/anfs/hrm.yml"
  anfs_kinds_load
  [ "$(grep '^#watch' "$ANFS_STATE_HOME/kinds/declared")" = "#watch $(cd -P "$T/src/packages/hrm" && pwd)/package.yml" ]
  [ "$(grep -v '^#watch' "$ANFS_STATE_HOME/kinds/declared")" = "$(printf '%s\n' "people resource person hrm person.yml package=anfs/hrm" \
    "items record item wim - package=anfs/wim" "ys resource y yy y.yml installed nested package=anfs/y -- Ys: a summary")" ]
  [ "${ANFS_KIND_MANIFEST[people]} ${ANFS_KIND_TOOL[people]} ${ANFS_KIND_PACKAGE[people]}" = "person.yml hrm anfs/hrm" ]
  # no marker declared: the manifest marks its folder
  [ "${ANFS_KIND_MARKER[people]}" = person.yml ]
  [ "${ANFS_KIND_FLAGS[ys]}" = "installed nested" ] && [ "${ANFS_KIND_SUMMARY[ys]}" = "Ys: a summary" ]
  [ -z "${ANFS_KIND_CLASS[xs]:-}" ]
  # fresh: not read again (the stub would now fail)
  printf 'touch "%s/called"; exit 1\n' "$T" > "$_ANFS_DISTRO_BIN/ppm"
  bash -c 'source "$1/kinds.sh"; anfs_kinds_load; echo "${ANFS_KIND_CLASS[people]}"' _ "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" > "$T/out"
  [ "$(cat "$T/out")" = resource ]
  [ ! -e "$T/called" ]
  # a pull that changed an installed package's package.yml: read again
  sleep 1; echo 'version: 2' > "$T/src/packages/hrm/package.yml"
  bash -c 'source "$1/kinds.sh"; anfs_kinds_load' _ "$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  [ -e "$T/called" ]
  # a package installed since: read again
  rm "$T/called"; touch "$ANFS_STATE_HOME/kinds/declared"; sleep 1; touch "$ANFS_PPM_STATE_HOME/installed/anfs"
  bash -c 'source "$1/kinds.sh"; anfs_kinds_load' _ "$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  [ -e "$T/called" ]
}

@test "kinds register: <org>/<name> across an organisation's sources, the higher organisation wins, defined twice is refused" {
  declared
  orgs
  local k
  for k in blueprints targets; do
    kres anfs/kernel "$k" a
    kres anfs/extensions "$k" b
    kres lo "$k" b
    kres anfs/kernel "$k" twice
    kres anfs/extensions "$k" twice
    mkdir -p "$T/sources/lo/anfs/$k/nomarker"
    anfs_kind_marker "$k"
    _ANFS_RESOLVE_MARKER="$REPLY"
    anfs_sources "$k"
    # one address, whichever of the organisation's sources has it
    [ "$(anfs_id anfs/a)" = anfs/a ]
    [ "$(anfs_id anfs/b)" = anfs/b ]
    # bare: the higher organisation's; the lower one's is shadowed, still named by its address
    [ "$(anfs_id b)" = anfs/b ]
    [ "$(anfs_id lo/b)" = lo/b ]
    [ "$(anfs_dir lo/b)" = "$T/sources/lo/anfs/$k/b" ]
    not anfs_id lo/nomarker
    run anfs_find "$k" anfs/twice
    [ "$status" -ne 0 ]
    [[ "$output" == *"$(anfs_kind "$k") anfs/twice is defined by two of anfs's sources, anfs/kernel and anfs/extensions: refused"* ]]
    [ "$(anfs_list "$k" 2>/dev/null | paste -sd' ' -)" = "anfs/a anfs/b lo/b" ]
    unset _ANFS_RESOLVE_MARKER
  done
}

# --- completion (anfs_complete_*) ------------------------------------------------------------------

@test "complete: <name> a bare name reaches, then <org>/<name>, from sources/<org>/<source>; local by name" {
  explicit_mid
  src lo/extra
  thing web "$T/sources/hi/anfs/things"
  thing web "$T/sources/lo/extra/things"
  thing db "$T/sources/lo/extra/things"
  thing only "$T/sources/mid/anfs/things"
  mkdir -p "$T/sources/lo/extra/things/not-one"
  thing mine "$T/local"
  run anfs_complete_kind things thing.yml local "$T/local"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'mine\nweb\nhi/web\nmid/only\ndb\nlo/db\nlo/web')" ]
  [[ "$output" != *extra* && "$output" != *not-one* ]]
  # install's <org>/: each organisation holding the kind, the local origin not
  anfs_complete_load things thing.yml local "$T/local"
  [ "$(anfs_complete_origins | paste -sd' ' -)" = "hi/ mid/ lo/" ]
  # no marker: every directory of the kind
  run anfs_complete_kind things
  [[ "$output" == *lo/not-one* ]]
  # the sources checked out (lo/anfs is not), by id: <org> for a default source
  mkdir -p "$T/sources/plain/anfs"
  [ "$(anfs_complete_sources | paste -sd' ' -)" = "hi mid lo/extra" ]
}

@test "complete: the source lists' view is kept between tab presses, and read again when a list changes" {
  thing web "$T/sources/hi/anfs/things"
  GITSRC_CACHE_DIR="$T/cache"
  run anfs_complete_kind things thing.yml
  [ "$output" = "$(printf 'web\nhi/web')" ]
  [ -s "$T/cache/sources-view" ]
  # a new process: the view comes from the file, no yq
  _GITSRC_VIEW_SIG="" _GITSRC_VIEW=""
  PATH="$T/noyq" run anfs_complete_kind things thing.yml
  [ "$output" = "$(printf 'web\nhi/web')" ]
  # the list changed: read again
  _GITSRC_VIEW_SIG="" _GITSRC_VIEW=""
  org mid resolve=explicit
  run anfs_complete_kind things thing.yml
  [ "${lines[*]}" = "web hi/web" ]
  thing only "$T/sources/mid/anfs/things"
  _GITSRC_VIEW_SIG="" _GITSRC_VIEW=""
  run anfs_complete_kind things thing.yml
  [[ "$output" == *mid/only* && "$output" != *$'\n'only* ]]
}
