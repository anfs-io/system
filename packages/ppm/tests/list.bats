#!/usr/bin/env bats
# ppm list: PACKAGE STATUS VERSION LATEST, the three statuses, the list flags and the --json keys. ppm's
# libs and anfs's are sourced from this clone, sources and trackers redirected into the temp dir.
# Run: bats packages/ppm/tests/list.bats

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
  # Priority order: user, stack
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  stack: {resolve: auto, sources: {anfs: {origin: "file:///x/stack.git"}}}\n' > "$GITSRC_LIST"

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  # the list is the command bin/ppm declares (cli_cmd --table), run as typed (cli_run)
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  export ANFS_LOG=off
  CLI_TOOL=ppm
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  # show reads links: and files: (_show_placement)
  source "$anfs/manifest.sh"
  # show <dir> (paths.sh's, which the tests do not source)
  declare -F anfs_canon >/dev/null || anfs_canon() { (cd -P -- "$1" 2>/dev/null && pwd -P); }

  # sources.sh sources anfs's libs from $HOME; collect_repos is all of it the tests need
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }

  PPM_INSTALLED_DIR="$T/state/installed"
  mkdir -p "$PPM_INSTALLED_DIR"
  force=false yes=true
  cli_cmd list "Packages" --alias ls --opt "-a --all: Every package" --opt "--meta KEY: meta.KEY" \
    --table "PACKAGE:package STATUS:status VERSION:version LATEST:latest :description :categories[] :by[] :value :title :dir"
  # completion's cache, kept in the test's directories
  export XDG_CACHE_HOME="$T/cache"
}

list() { cli_run list "$@"; }

# pkg <repo> <name> <version>: a package in a source
pkg() {
  mkdir -p "$ANFS_SOURCES_HOME/$1/anfs/packages/$2"
  echo "version: $3" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/package.yml"
}

# installed <repo> <name> <version>: its install tracker
installed() {
  mkdir -p "$PPM_INSTALLED_DIR/$1"
  echo "version: \"$3\"" > "$PPM_INSTALLED_DIR/$1/$2.yml"
}

fixture() {
  pkg stack git 0.2.0; installed stack git 0.2.0      # installed
  pkg stack zsh 0.10.0; installed stack zsh 0.9.0     # outdated: the source was bumped
  pkg stack nimbus 1.0.0                              # not installed
}

@test "list: the header is PACKAGE STATUS VERSION LATEST" {
  fixture
  ANFS_TABLE=aligned run list
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^PACKAGE\ +STATUS\ +VERSION\ +LATEST$ ]]
}

@test "list --all: installed, outdated and -, with the installed version, else the source's" {
  fixture
  ANFS_TABLE=tsv run list --all
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'stack/git\tinstalled\t0.2.0\t0.2.0\nstack/nimbus\t-\t1.0.0\t1.0.0\nstack/zsh\toutdated\t0.9.0\t0.10.0')" ]
}

@test "list: what is installed by default (06's L5); empty on a terminal says so, and what to run" {
  fixture
  ANFS_TABLE=tsv run list
  [ "$output" = "$(printf 'stack/git\tinstalled\t0.2.0\t0.2.0\nstack/zsh\toutdated\t0.9.0\t0.10.0')" ]
  rm -rf "$PPM_INSTALLED_DIR"
  ANFS_TABLE=aligned run list
  [ "$output" = $'ppm: no packages installed\nnext: ppm list --all' ]
}

@test "list: a source older than the tracker is still installed" {
  pkg stack git 0.1.0; installed stack git 0.2.0
  ANFS_TABLE=tsv run list
  [ "$output" = "$(printf 'stack/git\tinstalled\t0.2.0\t0.1.0')" ]
}

@test "list: a pre-release orders below its release (semver, not sort -V)" {
  pkg stack a 0.51.0; installed stack a 0.51.0-dev.3        # the release is newer
  pkg stack b 0.51.0-dev.1; installed stack b 0.50.0        # main after a release is newer
  pkg stack c 0.51.0-dev.10; installed stack c 0.51.0-dev.2 # dev.10 is above dev.2
  pkg stack d 0.51.0-dev.3; installed stack d 0.51.0        # a release is above its pre-release
  ANFS_TABLE=tsv run list
  [ "$output" = "$(printf 'stack/a\toutdated\t0.51.0-dev.3\t0.51.0\nstack/b\toutdated\t0.50.0\t0.51.0-dev.1\nstack/c\toutdated\t0.51.0-dev.2\t0.51.0-dev.10\nstack/d\tinstalled\t0.51.0\t0.51.0-dev.3')" ]
}

@test "list --status=installed,outdated: only what is installed, with its status" {
  fixture
  ANFS_TABLE=tsv run list --status=installed,outdated
  [ "$output" = "$(printf 'stack/git\tinstalled\t0.2.0\t0.2.0\nstack/zsh\toutdated\t0.9.0\t0.10.0')" ]
  ANFS_TABLE=tsv run list --status=-
  [ "$output" = "$(printf 'stack/nimbus\t-\t1.0.0\t1.0.0')" ]
}

@test "list: an installed package no source has any more is listed, after the sources' ones: gone" {
  fixture
  installed gone old 1.0.0
  ANFS_TABLE=tsv run list --all
  [ "${lines[3]}" = "$(printf 'gone/old\tgone\t1.0.0\t-')" ]
  ANFS_TABLE=tsv run list --status=installed,gone
  [ "$output" = "$(printf 'stack/git\tinstalled\t0.2.0\t0.2.0\ngone/old\tgone\t1.0.0\t-')" ]
}

@test "list: patterns over PACKAGE (a glob with no / the name too), --sort" {
  fixture
  ANFS_TABLE=tsv run list 'z*' 'stack/g*'
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "stack/git stack/zsh" ]
  ANFS_TABLE=tsv run list --all --sort=-version
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "stack/nimbus stack/zsh stack/git" ]
  run list nimbus --bogus=x
  [ "$status" -eq 64 ]
}

@test "list --json: package, status (null when not installed), version, latest, description, categories, by; no installed key" {
  fixture
  ANFS_TABLE=json run list
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '[.[] | keys | sort] | unique' <<< "$output")" = '[["by","categories","description","dir","latest","package","status","title","value","version"]]' ]
  [ "$(yq -p json -r '.[] | select(.package == "stack/nimbus") | .status' <<< "$output")" = "null" ]
  [ "$(yq -p json -r '.[] | select(.package == "stack/zsh") | .status + " " + .version' <<< "$output")" = "outdated 0.9.0" ]
  # latest: the source's version (what ppm upgrade installs)
  [ "$(yq -p json -r '.[] | select(.package == "stack/zsh") | .latest' <<< "$output")" = "0.10.0" ]
  [ "$(yq -p json -r '.[] | select(.package == "stack/git") | .status + " " + .version' <<< "$output")" = "installed 0.2.0" ]
}

@test "list --json: description and categories from package.yml, null and [] when none" {
  fixture
  printf 'version: 0.2.0\ndescription: "Git, with its config: aliases and hooks"\ncategories: [pde, ai]\n' \
    > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  printf 'version: 1.0.0\ncategories: pdt\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/nimbus/package.yml"
  ANFS_TABLE=json run list
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I0 '[.[] | keys | sort] | unique' <<< "$output")" = '[["by","categories","description","dir","latest","package","status","title","value","version"]]' ]
  [ "$(yq -p json -o json -I0 '.[] | select(.package == "stack/git") | [.description, .categories]' <<< "$output")" = '["Git, with its config: aliases and hooks",["pde","ai"]]' ]
  [ "$(yq -p json -o json -I0 '.[] | select(.package == "stack/nimbus") | [.description, .categories]' <<< "$output")" = '[null,["pdt"]]' ]
  [ "$(yq -p json -o json -I0 '.[] | select(.package == "stack/zsh") | [.description, .categories]' <<< "$output")" = '[null,[]]' ]
}

@test "list --meta: only the packages declaring meta.<dotted key>, installed or not with --all, with its value" {
  fixture
  printf 'version: 0.2.0\nmeta: {secrets: {backend: acme}}\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  printf 'version: 1.0.0\nmeta: {secrets: {backend: [zzvault, zzwarden]}, agent: nimbus}\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/nimbus/package.yml"
  pkg user odd 0.1.0
  printf 'version: 0.1.0\nmeta: {secrets: {backend: {kind: x}}}\n' > "$ANFS_SOURCES_HOME/user/anfs/packages/odd/package.yml"
  ANFS_TABLE=json run list --meta secrets.backend
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | .package + "=" + .value' <<< "$output" | sort | paste -sd' ' -)" = 'stack/git=acme stack/nimbus=zzvault zzwarden user/odd={"kind":"x"}' ]
  # a person's table: what is installed, the value as VALUE; --all the rest
  ANFS_TABLE=aligned run list --meta secrets.backend
  [[ "${lines[0]}" =~ ^PACKAGE\ +STATUS\ +VERSION\ +VALUE$ ]]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[1]}" =~ ^stack/git\ +installed\ +0.2.0\ +acme$ ]]
  ANFS_TABLE=tsv run list --all --meta secrets.backend
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[2]}" = "$(printf 'stack/nimbus\t-\t1.0.0\tzzvault zzwarden')" ]
  # a key nobody declares: nothing; one that is no key: a usage error
  ANFS_TABLE=json run list --meta nope
  [ "$output" = "[]" ]
  run list --meta 'secrets..x'
  [ "$status" -eq 64 ]
  # a list of maps (meta: kinds) is JSON, as a map is: a list of scalars only is space-separated
  printf 'version: 0.1.0\nmeta: {kinds: [{name: people, noun: person}, {name: units, class: record}]}\n' > "$ANFS_SOURCES_HOME/user/anfs/packages/odd/package.yml"
  ANFS_TABLE=json run list --all --meta kinds
  [ "$(yq -p json -r '.[0].value' <<< "$output")" = '[{"name":"people","noun":"person"},{"name":"units","class":"record"}]' ]
}

@test "list --meta --json: each package's directory, links followed, for a value that is a path in it (anfs-0ha10)" {
  fixture
  printf 'version: 0.2.0\nmeta: {ui: {plugin: ui}}\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  mkdir -p "$T/real"
  mv "$ANFS_SOURCES_HOME/stack/anfs/packages/zsh" "$T/real/zsh"
  ln -s "$T/real/zsh" "$ANFS_SOURCES_HOME/stack/anfs/packages/zsh"
  printf 'version: 0.10.0\nmeta: {ui: {plugin: ui}}\n' > "$T/real/zsh/package.yml"
  ANFS_TABLE=json run list --meta ui.plugin
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.package == "stack/git") | .dir' <<< "$output")" = "$(cd -P "$ANFS_SOURCES_HOME/stack/anfs/packages/git" && pwd)" ]
  [ "$(yq -p json -r '.[] | select(.package == "stack/zsh") | .dir' <<< "$output")" = "$(cd -P "$T/real/zsh" && pwd)" ]
  # without --meta, none
  ANFS_TABLE=json run list
  [ "$(yq -p json -r '.[] | select(.package == "stack/git") | .dir' <<< "$output")" = null ]
}

@test "list: title, a package's name for a person, in --json and --columns (onboarding's choices)" {
  fixture
  printf 'version: 0.2.0\ntitle: Acme\nmeta: {secrets: {backend: acme}}\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  printf 'version: 1.0.0\nmeta: {secrets: {backend: zzvault}}\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/nimbus/package.yml"
  ANFS_TABLE=json run list --all
  [ "$(yq -p json -r '.[] | select(.package == "stack/git") | .title' <<< "$output")" = Acme ]
  [ "$(yq -p json -r '.[] | select(.package == "stack/nimbus") | .title' <<< "$output")" = null ]
  ANFS_TABLE=tsv run list --all --meta secrets.backend --columns=package,title
  [ "${lines[0]}" = "$(printf 'stack/git\tAcme')" ]
  [ "${lines[1]}" = "$(printf 'stack/nimbus\t-')" ]
}

@test "list: the description stays out of the table a person reads" {
  fixture
  printf 'version: 0.2.0\ndescription: Git and its config\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  ANFS_TABLE=tsv run list
  [ "${lines[0]}" = "$(printf 'stack/git\tinstalled\t0.2.0\t0.2.0')" ]
}

@test "show: the description under the package's name; description is ppm's key, not an unknown one" {
  mkdir -p "$ANFS_SOURCES_HOME/stack/anfs/packages/git"
  printf 'version: 0.2.0\ndescription: Git and its config\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  run meta_extra_keys "$ANFS_SOURCES_HOME/stack/anfs/packages/git"
  [ -z "$output" ]
  run cmd_show stack/git
  [ "$status" -eq 0 ]
  [ "$output" = $'Name: stack/git\nDescription: Git and its config\nVersion: 0.2.0\nStatus: not installed' ]
  # none: no line
  printf 'version: 0.2.0\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/git/package.yml"
  run cmd_show stack/git
  [ "$output" = $'Name: stack/git\nVersion: 0.2.0\nStatus: not installed' ]
}

@test "show: a header, then each list after a blank line, Requested by last; what ppm did not install marked" {
  mkdir -p "$ANFS_SOURCES_HOME/stack/anfs/packages/op"
  printf '%s\n' 'version: 0.6.0' 'description: Acme plumbing' 'categories: [pde]' 'depends: [ssh, gadget]' \
    'brew: [gum, jq]' 'cask: [acme, acme-cli]' > "$ANFS_SOURCES_HOME/stack/anfs/packages/op/package.yml"
  mkdir -p "$PPM_INSTALLED_DIR/stack"
  printf '%s\n' 'version: "0.6.0"' 'by: [manual, "dep:stack/gadget"]' \
    'installed_deps: {brew: [gum, fzf], cask: [acme-cli]}' > "$PPM_INSTALLED_DIR/stack/op.yml"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/record.sh"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/ppm/by.sh"
  run cmd_show stack/op
  [ "$status" -eq 0 ]
  local want
  want=$(printf '%s\n' 'Name: stack/op' 'Description: Acme plumbing' 'Version: 0.6.0' \
    'Status: installed (v0.6.0)' 'Categories:' '  - pde' '' \
    'Dependencies:' '  - ssh' '  - gadget' '' \
    'Brew:' '  - gum' '  - jq  (not installed by ppm: kept on remove)' '  - fzf  (no longer declared)' '' \
    'Cask:' '  - acme  (not installed by ppm: kept on remove)' '  - acme-cli' '' \
    'Requested by:' '  - manual' '  - dep:stack/gadget')
  [ "$output" = "$want" ]
  # no inline list anywhere: a label with a value is a single value
  not grep -E '^(Categories|Dependencies|Brew|Cask|Requested by): .' <<< "$output"
}

@test "show --json: ppm list's keys first, then the sections; the exceptions as facts; an array" {
  mkdir -p "$ANFS_SOURCES_HOME/stack/anfs/packages/op"
  printf '%s\n' 'version: 0.6.0' 'description: Acme plumbing' 'categories: [pde]' 'depends: [ssh]' \
    'brew: [gum, jq]' > "$ANFS_SOURCES_HOME/stack/anfs/packages/op/package.yml"
  mkdir -p "$PPM_INSTALLED_DIR/stack"
  printf '%s\n' 'version: "0.5.0"' 'by: [manual]' 'installed_deps: {brew: [gum, fzf]}' > "$PPM_INSTALLED_DIR/stack/op.yml"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/record.sh"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/ppm/by.sh"
  ANFS_JSON=1 run cmd_show stack/op
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r 'length' <<< "$output")" = 1 ]
  [ "$(yq -p json -o json -I0 '.[0] | keys | .[0:6]' <<< "$output")" = \
    '["package","status","version","description","categories","by"]' ]
  # the same values ppm list --json gives
  local row
  row=$(ANFS_JSON=1 list --all | yq -p json -o json -I0 '.[] | select(.package == "stack/op") | [.package, .status, .version, .description, .categories, .by]')
  [ "$(yq -p json -o json -I0 '.[0] | [.package, .status, .version, .description, .categories, .by]' <<< "$output")" = "$row" ]
  [ "$(yq -p json -r '.[0].source_version' <<< "$output")" = 0.6.0 ]
  [ "$(yq -p json -o json -I0 '.[0].brew' <<< "$output")" = \
    '[{"name":"gum","by_ppm":true,"declared":true},{"name":"jq","by_ppm":false,"declared":true},{"name":"fzf","by_ppm":true,"declared":false}]' ]
  [ "$(yq -p json -o json -I0 '.[0].dependencies' <<< "$output")" = '["ssh"]' ]
  rm "$PPM_INSTALLED_DIR/stack/op.yml"
  ANFS_JSON=1 run cmd_show stack/op
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = null ]
  [ "$(yq -p json -r '.[0].version' <<< "$output")" = 0.6.0 ]
  [ "$(yq -p json -o json -I0 '.[0].by' <<< "$output")" = '[]' ]
}

@test "show: not installed, nothing is marked and no one requested it" {
  mkdir -p "$ANFS_SOURCES_HOME/stack/anfs/packages/op"
  printf '%s\n' 'version: 0.6.0' 'brew: [gum]' > "$ANFS_SOURCES_HOME/stack/anfs/packages/op/package.yml"
  run cmd_show stack/op
  [ "$status" -eq 0 ]
  [ "$output" = $'Name: stack/op\nVersion: 0.6.0\nStatus: not installed\n\nBrew:\n  - gum' ]
}

@test "show: list's status word (outdated), and no file tree unless --files (06's L8, 06-ux-review 11)" {
  fixture
  mkdir -p "$ANFS_SOURCES_HOME/stack/anfs/packages/zsh/home/.config/zsh"
  echo x > "$ANFS_SOURCES_HOME/stack/anfs/packages/zsh/home/.config/zsh/rc"
  run cmd_show stack/zsh
  [ "$status" -eq 0 ]
  [[ "$output" == *"Status: outdated (v0.9.0)"* ]]
  not grep -q '^Files:' <<< "$output"
  CLI_OPT[files]=true
  run cmd_show stack/zsh
  CLI_OPT=()
  grep -qx '  - home/.config/zsh/rc' <<< "$output"
  run cmd_show stack/git
  [[ "$output" == *"Status: installed (v0.2.0)"* ]]
  run cmd_show nosuch
  [ "$status" -eq 1 ]
  [ "$output" = $'ppm: package \'nosuch\' not found\nnext: ppm list --all \'nosuch*\'' ]
}

@test "show <dir>: a checkout's package, not installed: scripts, kinds with their defaults, questions in --json only" {
  local d="$T/co/packages/widget"
  mkdir -p "$d"
  printf '%s\n' 'version: 0.3.0' 'title: Widget' 'description: "Widgets"' \
    'meta:' '  scripts: [widget-helper]' \
    '  kinds:' '    - {name: gadgets}' '    - {name: notes, class: entries, tool: wsm}' '    - stray' \
    'onboard:' '  steps:' '    - questions:' '        - {name: colour, prompt: "Which colour?", help: "For the widgets.", choices: [red, {label: Blue, value: blue}]}' \
    > "$d/package.yml"
  run cmd_show "$d"
  [ "$status" -eq 0 ]
  local want
  want=$(printf '%s\n' "Name: $d" 'Title: Widget' 'Description: Widgets' 'Version: 0.3.0' 'Status: not installed' '' \
    'Scripts:' '  - widget-helper' '' 'Kinds:' '  - gadgets  (resource, gadget.yml)' '  - notes  (entries)')
  [ "$output" = "$want" ] || { echo "$output"; false; }
  ANFS_JSON=1 run cmd_show "$d"
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0] | [.package, .title, (.status | tostring)] | join(" ")' <<< "$output")" = "$d Widget null" ]
  [ "$(jq -c '.[0].scripts' <<< "$output")" = '["widget-helper"]' ]
  [ "$(jq -c '.[0].kinds' <<< "$output")" = \
    '[{"name":"gadgets","class":"resource","noun":"gadget","tool":"widget","manifest":"gadget.yml"},{"name":"notes","class":"entries","noun":"note","tool":"wsm","manifest":"-"}]' ]
  [ "$(jq -c '.[0].questions' <<< "$output")" = \
    '[{"name":"colour","prompt":"Which colour?","help":"For the widgets.","choices":["red",{"label":"Blue","value":"blue"}]}]' ]
  # a relative path is a directory too; none of it: null and empty lists
  cd "$T/co/packages"
  printf 'version: 0.1.0\n' > "$d/package.yml"
  ANFS_JSON=1 run cmd_show ./widget
  [ "$(jq -c '.[0] | [.package, .scripts, .kinds, .questions]' <<< "$output")" = "[\"$d\",[],[],null]" ]
}

@test "show: several packages, each in turn; a source's directory is its <org>/<name>, installed as by name" {
  mkdir -p "$ANFS_SOURCES_HOME/stack/anfs/packages/op" "$T/co/packages/widget"
  printf 'version: 0.6.0\n' > "$ANFS_SOURCES_HOME/stack/anfs/packages/op/package.yml"
  printf 'version: 0.3.0\n' > "$T/co/packages/widget/package.yml"
  mkdir -p "$PPM_INSTALLED_DIR/stack"
  printf '%s\n' 'version: "0.6.0"' 'by: [manual]' > "$PPM_INSTALLED_DIR/stack/op.yml"
  ANFS_JSON=1 run cmd_show stack/op "$T/co/packages/widget" "$ANFS_SOURCES_HOME/stack/anfs/packages/op"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | "\(.package) \(.status)"' <<< "$output")" = \
    "$(printf '%s\n' 'stack/op installed' "$T/co/packages/widget null" 'stack/op installed')" ]
}
