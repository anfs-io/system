#!/usr/bin/env bats
# ppm validate package (the validate group's, anfs-g2buy; lib/ppm/validate.sh): each package's
# manifest rows (package.yml, description, anfs.min: anfs-y7xwg, what anfs tool validate shows) and,
# a source's, its layer (meta: {layer: ...}, anfs-k61py task 2) against what it depends on; a
# directory's manifest rows alone. ppm's libs and anfs's are sourced from this clone, the sources in
# the temp dir; the rows THING RULE STATUS DETAIL.
# Run: timeout 120 bats packages/ppm/tests/validate.bats </dev/null

load ../../core/tests/not

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  ANFS_SOURCES_HOME="$T/sources"
  GITSRC_LIST="$T/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  me: {resolve: auto, sources: {anfs: {origin: "file:///x/me.git"}}}\n  anfs: {resolve: auto, sources: {anfs: {origin: "file:///x/anfs.git"}}}\n' > "$GITSRC_LIST"
  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  source "$anfs/version.sh"
  declare -F anfs_canon >/dev/null || anfs_canon() { (cd -P -- "$1" 2>/dev/null && pwd -P); }
  export ANFS_LOG=off ANFS_TABLE=tsv
  CLI_TOOL=ppm
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/validate.sh"
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  # the group's kind sub-command, as cli.sh declares it (no kinds register read here)
  cli_cmd "validate package" "Packages" --arg "[package...]" --opt "-a --all: Every row" \
    --opt "--strict: A warn fails" --opt "--staged: The index's" --opt "--repo dir: Its repository" \
    --table "$_CLI_VALIDATE_TABLE"
  cmd_validate_package() { _cli_validate kind:package "$@"; }
  export XDG_CACHE_HOME="$T/cache"
}

validate() { cli_run "validate package" "$@"; }

# pkg <org> <name> <layer|-> [dep...]: a package in the organisation's source
pkg() {
  local d="$ANFS_SOURCES_HOME/$1/anfs/packages/$2" l="$3" dep
  shift 3
  mkdir -p "$d"
  { echo "version: 0.1.0"
    [[ $# -eq 0 ]] || { echo "depends:"; for dep in "$@"; do echo "  - $dep"; done; }
    [[ "$l" == - ]] || printf 'meta:\n  layer: %s\n' "$l"
  } > "$d/package.yml"
}
# the layer row of <package>: its status and detail; the layer rows alone
row() { awk -F'\t' -v p="$1" '$1 == p && $2 == "layer" { print $3 "\t" $4 }' <<< "$output"; }
layers() { awk -F'\t' '$2 == "layer"' <<< "$output"; }

@test "each layer may depend on what the rule says: ok rows, exit 0" {
  pkg anfs core1 core
  pkg anfs comm common core1
  pkg anfs agentsy agents core1 comm
  pkg anfs harness agents-extensions agentsy comm
  pkg anfs fleety fleet comm
  pkg anfs node1 fleet-extensions fleety core1
  pkg me mine person harness node1 comm
  run validate
  [ "$status" -eq 0 ]
  [ "$(cut -f2 <<< "$output" | sort -u | tr '\n' ' ')" = "bash.bootstrap bash.shebang depends description layer package.yml " ]
  [ "$(layers | cut -f1,3,4 | sort)" = "$(printf '%s\n' "anfs/agentsy	ok	agents" "anfs/comm	ok	common" \
    "anfs/core1	ok	core" "anfs/fleety	ok	fleet" "anfs/harness	ok	agents-extensions" \
    "anfs/node1	ok	fleet-extensions" "me/mine	ok	person" | sort)" ]
  # a package with no description: optional (skip), but for one that ships a command
  [ "$(awk -F'\t' '$1 == "anfs/comm" && $2 == "description" { print $3 }' <<< "$output")" = skip ]
}

@test "a dependency the layer may not use fails, naming it and the rule; exit 1" {
  pkg anfs core1 core
  pkg anfs agentsy agents core1
  pkg anfs comm common agentsy
  pkg anfs core2 core comm
  pkg anfs fleety fleet-extensions agentsy
  run validate
  [ "$status" -eq 1 ]
  [ "$(row anfs/comm)" = $'fail\tcommon: depends on anfs/agentsy (agents): common may depend on core, common only' ]
  [ "$(row anfs/core2)" = $'fail\tcore: depends on anfs/comm (common): core may depend on core only' ]
  [[ "$(row anfs/fleety)" == $'fail\tfleet-extensions: depends on anfs/agentsy (agents):'* ]]
}

@test "no layer, or an unknown one, fails" {
  pkg anfs bare -
  pkg anfs odd sideways
  run validate
  [ "$status" -eq 1 ]
  [[ "$(row anfs/bare)" == $'fail\tno layer (package.yml meta: {layer: ...};'* ]]
  [[ "$(row anfs/odd)" == $'fail\tlayer \'sideways\' is not one of:'* ]]
}

@test "another organisation's package with no layer warns, unchecked; anfs's fails" {
  pkg me mine -
  pkg anfs bare -
  run validate me/mine
  [ "$status" -eq 0 ]
  [[ "$(row me/mine)" == $'warn\tno layer: unchecked (package.yml meta: {layer: ...};'* ]]
  run validate anfs/bare
  [ "$status" -eq 1 ]
}

@test "warnings: a dependency no source has or with no layer; an extension of nothing of its layer's" {
  pkg anfs bare -
  pkg anfs comm common
  pkg anfs harness agents-extensions comm
  pkg anfs uses common bare nowhere
  run validate harness uses
  [ "$status" -eq 0 ]
  [ "$(layers | wc -l | tr -d " ")" = 2 ] || { echo "$output"; false; }
  [ "$(row anfs/harness)" = $'warn\tagents-extensions: depends on no agents package: by the rule it is common' ]
  [ "$(row anfs/uses)" = $'warn\tcommon: depends on anfs/bare, which has no layer; depends on nowhere, which no source has' ]
}

@test "a layer by its name before anfs-mku3m (anfs, anfs-extensions) is read as the new one, and warns" {
  pkg anfs core1 core
  pkg anfs agentsy anfs core1
  pkg anfs harness anfs-extensions agentsy
  pkg anfs comm common agentsy
  run validate
  [ "$status" -eq 1 ]
  [ "$(row anfs/agentsy)" = $'warn\tagents: layer \'anfs\' is \'agents\' now (anfs-mku3m): mark it so' ]
  [ "$(row anfs/harness)" = $'warn\tagents-extensions: layer \'anfs-extensions\' is \'agents-extensions\' now (anfs-mku3m): mark it so' ]
  [ "$(row anfs/comm)" = $'fail\tcommon: depends on anfs/agentsy (agents): common may depend on core, common only' ]
}

# the depends row of <package>: its status and detail
deps_row() { awk -F'\t' -v p="$1" '$1 == p && $2 == "depends" { print $3 "\t" $4 }' <<< "$output"; }

@test "a two-package cycle in depends fails on each, naming the loop; one outside it is ok (anfs-vkbjd)" {
  pkg anfs core1 core
  pkg anfs a1 agents core1 b1
  pkg anfs b1 agents a1
  pkg anfs c1 agents a1
  run validate
  [ "$status" -eq 1 ]
  [ "$(deps_row anfs/a1)" = $'fail\ta cycle: anfs/a1 -> anfs/b1 -> anfs/a1 (ppm install cannot order it): drop one of these depends' ]
  [[ "$(deps_row anfs/b1)" == $'fail\ta cycle: anfs/b1 -> anfs/a1 -> anfs/b1 '* ]]
  # c1 depends on the loop, but is not on it
  [ "$(deps_row anfs/c1)" = $'ok\t1 dependency, no cycle' ]
  [ "$(deps_row anfs/core1)" = $'ok\t0 dependencies, no cycle' ]
  # named alone, the loop is still found: the graph is every source's
  run validate c1 b1
  [ "$status" -eq 1 ]
  [ "$(awk -F'\t' '$2 == "depends" { print $1 "\t" $3 }' <<< "$output" | sort)" = $'anfs/b1\tfail\nanfs/c1\tok' ]
}

@test "a longer cycle across organisations, by bare and full names, and one on itself (anfs-vkbjd)" {
  pkg anfs x1 common me/y1
  pkg me y1 person z1
  pkg anfs z1 common x1
  pkg anfs self common anfs/self
  # its own name bare is its other layers (me/lay over anfs/lay): no edge, no cycle
  pkg anfs lay common
  pkg me lay person lay
  run validate x1 self me/lay
  [ "$status" -eq 1 ]
  [ "$(deps_row me/lay)" = $'ok\t0 dependencies, no cycle' ]
  [[ "$(deps_row anfs/x1)" == $'fail\ta cycle: anfs/x1 -> me/y1 -> anfs/z1 -> anfs/x1 '* ]]
  [[ "$(deps_row anfs/self)" == $'fail\ta cycle: anfs/self -> anfs/self '* ]]
  ANFS_TABLE=json run validate x1
  [ "$(jq -r '.[] | select(.rule == "depends") | .field + " " + (.file | sub(".*/packages/"; ""))' <<< "$output")" = "depends x1/package.yml" ]
}

@test "a bare dependency is the package's own organisation's first, else the first organisation's" {
  pkg anfs dep common
  pkg me dep agents
  pkg anfs user common dep
  pkg me other person dep
  run validate anfs/user
  [ "$status" -eq 0 ]
  [ "$(row anfs/user)" = $'ok\tcommon' ]
}

@test "a name no source has fails, naming what lists them; an organisation's packages by <org>/" {
  pkg anfs comm common
  pkg me mine person
  run validate nowhere me/
  [ "$status" -eq 1 ]
  [ "$(awk -F'\t' '$1 == "nowhere" { print $2 "\t" $3 "\t" $4 }' <<< "$output")" = $'package.yml\tfail\tno source has a package nowhere' ]
  [ "$(cut -f1 <<< "$output" | sort -u | tr '\n' ' ')" = "me/mine nowhere " ]
  ANFS_TABLE=json run validate nowhere
  [ "$(jq -r '.[0].fix' <<< "$output")" = "ppm list --all 'nowhere'" ]
}

@test "this checkout's packages, and the extensions and anfs/anfs (the source) checkouts given, are all marked and none fails" {
  local repo ext="${ANFS_TEST_EXTENSIONS:-}" top="${ANFS_TEST_ANFS:-}"
  repo="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  [[ -n "$ext" && -d "$ext/packages" ]] || skip "ANFS_TEST_EXTENSIONS: an extensions checkout"
  mkdir -p "$ANFS_SOURCES_HOME/anfs"
  ln -s "$repo" "$ANFS_SOURCES_HOME/anfs/kernel"
  ln -s "$ext" "$ANFS_SOURCES_HOME/anfs/extensions"
  [[ -z "$top" ]] || ln -s "$top" "$ANFS_SOURCES_HOME/anfs/anfs"
  printf 'organizations:\n  anfs: {resolve: auto, sources: {anfs: {origin: "file:///x/a.git"}, kernel: {origin: "file:///x/k.git"}, extensions: {origin: "file:///x/e.git"}}}\n' > "$GITSRC_LIST"
  run validate
  printf "%s\n" "$output" > "${ANFS_TEST_VALIDATE_OUT:-/dev/null}"
  # no package unmarked
  [[ "$output" != *"no layer"* ]] || { grep 'no layer' <<< "$output"; false; }
  # no layer fails (anfs-k61py: git and ssh are common, the person's git helpers apart); the
  # manifests' rows are anfs tool validate's to hold a tool to (a long description, a tool's MUST)
  local bad
  bad=$(awk -F'\t' '$3 == "fail" && $2 != "description"' <<< "$output")
  [ -z "$bad" ] || { printf '%s\n' "$bad"; false; }
}

# co <dir> <package.yml lines...>: a package in a checkout (not a source), core's VERSION beside it
co() {
  local d="$T/co/packages/$1"
  shift
  mkdir -p "$d" "$T/co/distro/lib/anfs"
  echo 0.5.0 > "$T/co/distro/lib/anfs/VERSION"
  printf '%s\n' "$@" > "$d/package.yml"
}

@test "a directory: its package.yml's rows (package.yml, description, anfs.min), no layer row; ok exits 0" {
  co good 'version: 0.1.0' 'description: "A tool, quoted"' 'meta: {layer: common, anfs: {min: 0.4.0}}'
  run validate "$T/co/packages/good"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' "$T/co/packages/good	package.yml	ok	parses, version 0.1.0" \
    "$T/co/packages/good	description	ok	quoted, 14 characters" \
    "$T/co/packages/good	anfs.min	ok	min 0.4.0, at or below anfs 0.5.0" \
    "$T/co/packages/good	bash.shebang	ok	no /bin/bash shebang: the floor's bash" \
    "$T/co/packages/good	bash.bootstrap	ok	nothing written for the older bash outside the bootstrap set")" ]
  # its --json: the group's keys
  ANFS_TABLE=json run validate "$T/co/packages/good"
  [ "$(jq -c '.[1]' <<< "$output")" = "{\"thing\":\"$T/co/packages/good\",\"rule\":\"description\",\"status\":\"ok\",\"detail\":\"quoted, 14 characters\",\"file\":\"$T/co/packages/good/package.yml\",\"line\":null,\"field\":\"description\",\"fix\":null,\"tool\":\"ppm\"}" ]
  # relative (./) is a directory too; a bare word is a name
  cd "$T/co/packages"
  run validate ./good
  [ "$status" -eq 0 ]
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 5 ]
}

@test "a directory: no version (ok: the freeze's), no description, one too long, not quoted, not one line; anfs.min above warns" {
  co nover 'description: "x"'
  co nodesc 'version: 1.0.0'
  co long 'version: 1.0.0' "description: \"$(printf 'x%.0s' {1..80})\""
  co bare 'version: 1.0.0' 'description: plain words'
  co list 'version: 1.0.0' 'description: [a, b]'
  co ahead 'version: 1.0.0' 'description: "d"' 'meta: {anfs: {min: 0.6.0}}'
  # no version yet: the release's (vrm freeze), not a fault
  run validate "$T/co/packages/nover"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tpackage.yml\tok\tparses, no version yet (vrm freeze sets it)'* ]]
  run validate "$T/co/packages/nodesc"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tdescription\tskip\tno description: (optional)'* ]]
  run validate "$T/co/packages/long"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tdescription\twarn\t80 characters (under 80, SHOULD)'* ]]
  run validate "$T/co/packages/bare"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tdescription\twarn\t11 characters; not quoted (SHOULD)'* ]]
  run validate "$T/co/packages/list"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tdescription\tfail\tnot one line of text (!!seq)'* ]]
  run validate "$T/co/packages/ahead"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tanfs.min\twarn\tmin 0.6.0 is above anfs 0.5.0, the one it is developed against: ppm install refuses it there'* ]]
  # a package that ships a command: a description is a MUST, under 80
  mkdir -p "$T/co/packages/nodesc/home/.local/bin" "$T/co/packages/long/home/.local/bin"
  touch "$T/co/packages/nodesc/home/.local/bin/nodesc" "$T/co/packages/long/home/.local/bin/long"
  run validate "$T/co/packages/nodesc"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tdescription\tfail\tpackage.yml has no description: (it ships a command)'* ]]
  run validate "$T/co/packages/long"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tdescription\tfail\t80 characters (under 80: it ships a command)'* ]]
}

@test "a directory: not a map, categories not a list, no package.yml: each fails" {
  co listy 'version: 1.0.0' 'categories: one'
  run validate "$T/co/packages/listy"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tcategories\tfail\tnot a list (!!str)'* ]] || { echo "$output"; false; }
  mkdir -p "$T/co/packages/seq" "$T/co/packages/none/home"
  printf -- '- a\n' > "$T/co/packages/seq/package.yml"
  run validate "$T/co/packages/seq"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tpackage.yml\tfail\t'* ]]
  run validate "$T/co/packages/none"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tpackage.yml\tfail\tno package.yml'* ]] || { echo "$output"; false; }
}

@test "a directory that does not parse fails, saying why; a source's directory is its <org>/<name>" {
  co broken 'version: [1' 'description: "x"'
  run validate "$T/co/packages/broken"
  [ "$status" -eq 1 ]
  [[ "$output" == "$T/co/packages/broken"$'\tpackage.yml\tfail\tdoes not parse: '?* ]]
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 1 ]
  pkg anfs comm common
  run validate "$ANFS_SOURCES_HOME/anfs/anfs/packages/comm"
  [[ "${lines[0]}" == $'anfs/comm\tpackage.yml\tok\tparses, version 0.1.0' ]]
  # a name that does not parse, among others: its row, the others' rows still
  co2() { local d="$ANFS_SOURCES_HOME/anfs/anfs/packages/$1"; mkdir -p "$d"; printf '%s\n' "${@:2}" > "$d/package.yml"; }
  co2 broke 'version: [1'
  run validate broke comm
  [ "$status" -eq 1 ]
  [[ "$(awk -F'\t' '$1 == "anfs/broke"' <<< "$output")" == $'anfs/broke\tpackage.yml\tfail\tdoes not parse: '?* ]]
  [ "$(row anfs/comm)" = $'ok\tcommon' ]
}
