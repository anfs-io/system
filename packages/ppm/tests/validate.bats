#!/usr/bin/env bats
# ppm validate (anfs-k61py, task 2): each package's layer (meta: {layer: ...}) against what it
# depends on. ppm's libs and anfs's are sourced from this clone, the sources in the temp dir.
# Run: timeout 120 bats packages/ppm/tests/validate.bats </dev/null

load ../../core/tests/not

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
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
  cli_cmd validate "Layers" --arg "[package...]" --table "PACKAGE:package STATUS:status LAYER:layer DETAIL:detail"
  export XDG_CACHE_HOME="$T/cache"
}

validate() { cli_run validate "$@"; }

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
row() { grep "^$1"$'\t' <<< "$output"; }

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
  [ "$(cut -f1-3 <<< "$output" | sort)" = "$(printf '%s\n' "anfs/agentsy	ok	agents" "anfs/comm	ok	common" \
    "anfs/core1	ok	core" "anfs/fleety	ok	fleet" "anfs/harness	ok	agents-extensions" \
    "anfs/node1	ok	fleet-extensions" "me/mine	ok	person" | sort)" ]
}

@test "a dependency the layer may not use fails, naming it and the rule; exit 1" {
  pkg anfs core1 core
  pkg anfs agentsy agents core1
  pkg anfs comm common agentsy
  pkg anfs core2 core comm
  pkg anfs fleety fleet-extensions agentsy
  run validate
  [ "$status" -eq 1 ]
  [[ "$(row anfs/comm)" == *$'\tfail\tcommon\tdepends on anfs/agentsy (agents): common may depend on core, common only' ]]
  [[ "$(row anfs/core2)" == *$'\tfail\tcore\tdepends on anfs/comm (common): core may depend on core only' ]]
  [[ "$(row anfs/fleety)" == *$'\tfail\tfleet-extensions\tdepends on anfs/agentsy (agents):'* ]]
}

@test "no layer, or an unknown one, fails" {
  pkg anfs bare -
  pkg anfs odd sideways
  run validate
  [ "$status" -eq 1 ]
  [[ "$(row anfs/bare)" == *$'\tfail\t-\tno layer (package.yml meta: {layer: ...};'* ]]
  [[ "$(row anfs/odd)" == *$'\tfail\tsideways\tlayer \'sideways\' is not one of:'* ]]
}

@test "another organisation's package with no layer warns, unchecked; anfs's fails" {
  pkg me mine -
  pkg anfs bare -
  run validate me/mine
  [ "$status" -eq 0 ]
  [[ "$(row me/mine)" == *$'\twarn\t-\tno layer: unchecked (package.yml meta: {layer: ...};'* ]]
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
  [ "$(wc -l <<< "$output" | tr -d " ")" = 2 ] || { echo "$output"; false; }
  [[ "$(row anfs/harness)" == *$'\twarn\tagents-extensions\tdepends on no agents package: by the rule it is common' ]]
  [[ "$(row anfs/uses)" == *$'\twarn\tcommon\tdepends on anfs/bare, which has no layer; depends on nowhere, which no source has' ]]
}

@test "a layer by its name before anfs-mku3m (anfs, anfs-extensions) is read as the new one, and warns" {
  pkg anfs core1 core
  pkg anfs agentsy anfs core1
  pkg anfs harness anfs-extensions agentsy
  pkg anfs comm common agentsy
  run validate
  [ "$status" -eq 1 ]
  [[ "$(row anfs/agentsy)" == *$'\twarn\tagents\tlayer \'anfs\' is \'agents\' now (anfs-mku3m): mark it so' ]]
  [[ "$(row anfs/harness)" == *$'\twarn\tagents-extensions\tlayer \'anfs-extensions\' is \'agents-extensions\' now (anfs-mku3m): mark it so' ]]
  [[ "$(row anfs/comm)" == *$'\tfail\tcommon\tdepends on anfs/agentsy (agents): common may depend on core, common only' ]]
}

@test "a bare dependency is the package's own organisation's first, else the first organisation's" {
  pkg anfs dep common
  pkg me dep agents
  pkg anfs user common dep
  pkg me other person dep
  run validate anfs/user
  [ "$status" -eq 0 ]
  [[ "$(row anfs/user)" == *$'\tok\t'* ]]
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
  # no fails (anfs-k61py: git and ssh are common, the person's git helpers apart)
  local bad
  bad=$(awk -F'\t' '$2 == "fail"' <<< "$output")
  [ -z "$bad" ] || { printf '%s\n' "$bad"; false; }
  [ "$status" -eq 0 ]
}
