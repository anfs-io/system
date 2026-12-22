#!/usr/bin/env bats
# `anfs src show <source>` and `anfs src list`'s sync columns (branch, ahead, behind, fetched) and
# --fetch: the real anfs in a temp HOME (every XDG directory in it); every source is cloned from a
# temporary bare repo under the test's directory (file://), so nothing reaches the network.
# Run: bats packages/anfs/tests/src-show.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

load not

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash git yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" ANFS_SOURCES_HOME="$SOURCES"
  export WSM_CONFIG_HOME="$XDG_CONFIG_HOME/wsm" WSM_DATA_HOME="$XDG_DATA_HOME/wsm" WSM_CACHE_HOME="$XDG_CACHE_HOME/wsm"
  export WSM_STATE_HOME="$XDG_STATE_HOME/wsm" WSM_SPACES_HOME="$HOME/spaces" ANFSD_STATE_HOME="$XDG_STATE_HOME/anfsd"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  printf 'sources:\n' > "$HOME/.config/anfs/sources.yml"
  printf 'sources:\n' > "$T/default.yml"
  export ANFS_SOURCES_DEFAULT="$T/default.yml"
}

# Source <alias> in [list] (machine, or default: the tool's own list): a bare remote with one commit on main (a package and a space in
# it), cloned into the sources
source_of() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare -b main "$bare"
  git init -q -b main "$work"
  mkdir -p "$work/packages/p1" "$work/packages/p2" "$work/spaces/a/b"
  echo "version: 0.1.0" > "$work/packages/p1/package.yml"
  echo "version: 0.1.0" > "$work/packages/p2/package.yml"
  echo "id: a" > "$work/spaces/a/space.yml"
  echo "id: a/b" > "$work/spaces/a/b/space.yml"
  git -C "$work" add -A
  git -C "$work" commit -qm "init $1"
  git -C "$work" push -q "$bare" main
  if [ "${2:-machine}" = default ]; then printf '  %s: {url: "file://%s"}\n' "$1" "$bare" >> "$T/default.yml"
  else printf '  %s: {url: "file://%s"}\n' "$1" "$bare" >> "$HOME/.config/anfs/sources.yml"; fi
  git clone -q "file://$bare" "$SOURCES/$1"
}

# <n> commits pushed to source <alias>'s remote by someone else (its clone does not have them)
upstream_commits() {
  local i
  for (( i = 0; i < $2; i++ )); do git -C "$T/work/$1" commit -q --allow-empty -m "up$i"; done
  git -C "$T/work/$1" push -q "$T/remotes/$1.git" main
}

# anfs ... --json (the form --json asks for: not the tests' tsv)
json() { ANFS_TABLE= "$ANFS" "$@" --json; }

# One key of `src list --json`'s row for <alias>
lkey() { yq -p json -r ".[] | select(.source == \"$1\") | .$2" <<< "$output"; }

@test "src list: behind as of the last fetch; --fetch makes it current and pulls nothing" {
  source_of a
  upstream_commits a 2
  git -C "$SOURCES/a" commit -q --allow-empty -m mine
  local head
  head=$(git -C "$SOURCES/a" rev-parse HEAD)

  run "$ANFS" src list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "a"$'\t'"unpushed"$'\t'"main"$'\t'"1"$'\t'"0"$'\t'"-"$'\t'"auto"$'\t'"-" ]

  run "$ANFS" src list --fetch
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "a"$'\t'"unpushed"$'\t'"main"$'\t'"1"$'\t'"2"$'\t'*"s ago"$'\t'"auto"$'\t'"-" ]]
  # fetched, not pulled: the branch and the tree are where they were
  [ "$(git -C "$SOURCES/a" rev-parse HEAD)" = "$head" ]
  [ -z "$(git -C "$SOURCES/a" status --porcelain)" ]
}

@test "src list --json: the old keys kept, and branch, behind, upstream, fetched, path, ref" {
  source_of a
  mkdir -p "$SOURCES/a/skills"
  upstream_commits a 1
  run json src list --fetch
  [ "$status" -eq 0 ]
  run yq -p json -r '.[0] | to_entries | map(.key) | join(" ")' <<< "$output"
  [ "$output" = "source status branch ahead behind fetched_ago resolve priority url layer org ui provides upstream fetched path ref" ]
  run json src list
  [ "$(lkey a status)" = clean ]
  [ "$(lkey a ahead)" = 0 ]
  [ "$(lkey a behind)" = 1 ]
  # numbers, as src show's: only the types changed, not the shape
  [ "$(yq -p json -r '.[] | select(.source == "a") | (.ahead | tag) + " " + (.behind | tag)' <<< "$output")" = "!!int !!int" ]
  [ "$(lkey a upstream)" = origin/main ]
  [ "$(lkey a url)" = "file://$T/remotes/a.git" ]
  [ "$(lkey a layer)" = machine ]
  [ "$(lkey a resolve)" = auto ]
  [ "$(lkey a priority)" = null ]
  [ "$(lkey a ui)" = null ]
  [ "$(lkey a path)" = "$SOURCES/a" ]
  [ "$(lkey a 'provides | join(",")')" = "packages,skills,spaces" ]
  [[ "$(lkey a fetched)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]]
}

@test "src list: a fresh clone's fetched is its clone (src update's record); none known is -" {
  source_of a
  run json src list
  [ "$(lkey a fetched)" = null ]
  mkdir -p "$ANFS_CACHE_HOME/updated"
  echo $(( $(date +%s) - 7200 )) > "$ANFS_CACHE_HOME/updated/a"
  run json src list
  [ "$(lkey a fetched_ago)" = "2h ago" ]
}

@test "src list: on a terminal it fits 88 columns, uncut, with no URL; next: src show" {
  source_of anfs-admin
  source_of core default
  git -C "$SOURCES/core" checkout -q -b a-feature-branch
  echo x > "$SOURCES/core/x"
  ANFS_TABLE=aligned ANFS_TABLE_WIDTH=0 run --separate-stderr "$ANFS" src list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "SOURCE      STATUS              BRANCH            AHEAD  BEHIND  FETCHED  RESOLVE  PRIO" ]
  local l
  # RESOLVE and PRIO (anfs-25m4x) widen the old 80 columns: 88 with an explicit source and a priority
  for l in "${lines[@]}"; do [ "${#l}" -le 88 ]; done
  [[ "$output" != *"…"* && "$output" != *"file://"* ]]
  [[ "${lines[2]}" == "core "*"dirty, no upstream"*"a-feature-branch"*" -"* ]]
  [ "$stderr" = "next: anfs src show <source>" ]
  # piped: rows only
  run --separate-stderr "$ANFS" src list
  [ -z "$stderr" ]
}

@test "src list --fetch: a remote that is gone is a warning and exit 1; the list is still shown" {
  source_of a
  source_of b
  upstream_commits b 1
  rm -rf "$T/remotes/a.git"
  run --separate-stderr "$ANFS" src list --fetch
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"a: fetch failed: "* ]]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[1]}" == "b"$'\t'"clean"$'\t'"main"$'\t'"0"$'\t'"1"$'\t'* ]]
}

@test "src list --fetch <pattern>: only the sources the pattern names are fetched" {
  source_of a
  source_of b
  upstream_commits a 1
  upstream_commits b 1
  run "$ANFS" src list --fetch 'a*'
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == "a"$'\t'*$'\t'"1"$'\t'* ]]
  run json src list
  [ "$(lkey b behind)" = 0 ]
}

@test "src show: the detail view, every section" {
  source_of a
  upstream_commits a 1
  git -C "$SOURCES/a" fetch -q
  git -C "$SOURCES/a" commit -q --allow-empty -m "my change"
  echo x >> "$SOURCES/a/packages/p1/package.yml"
  echo new > "$SOURCES/a/new"
  run "$ANFS" src show a
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: a" ]
  [ "${lines[1]}" = "Status: dirty, unpushed (1 changed, 1 untracked)" ]
  [ "${lines[2]}" = "Layer: machine (this machine's list (~/.config/anfs/sources.yml))" ]
  [ "${lines[3]}" = "Resolve: auto" ]
  [ "${lines[4]}" = "Priority: none (after every numbered source, in layer and list order)" ]
  [ "${lines[5]}" = "URL: file://$T/remotes/a.git" ]
  [ "${lines[6]}" = "Path: ~/.local/share/anfs/sources/a" ]
  [ "${lines[7]}" = "Branch: main" ]
  [ "${lines[8]}" = "Upstream: origin/main" ]
  [ "${lines[9]}" = "Ahead: 1" ]
  [ "${lines[10]}" = "Behind: 1" ]
  [[ "${lines[11]}" =~ ^Fetched:\ [0-9-]{10}T[0-9:]{8}Z\ \([0-9]+s\ ago\)$ ]]
  [[ "$output" == *$'\n\nLast commit:\n  SHA: '*$'\n  Subject: my change\n  Date: '* ]]
  [[ "$output" == *$'\n\nProvides:\n  - packages\n  - spaces\n'* ]]
  [[ "$output" == *$'\n\nResources:\n  Packages: 2\n  Spaces: 2' ]]
  # nothing padded, no label twice
  not grep -qE '^[A-Za-z][A-Za-z ]*: {2,}' <<< "$output"
}

@test "src show --json: typed (numbers, booleans, objects), the list's keys among its own" {
  source_of a
  upstream_commits a 3
  run "$ANFS" src show a --fetch --json
  [ "$status" -eq 0 ]
  run yq -p json -o json -I0 '[.ahead, .behind, .changed, .untracked, .linked, .counts.packages, .counts.spaces, .counts.machines]' <<< "$output"
  [ "$output" = '[0,3,0,0,false,2,2,null]' ]
  run "$ANFS" src show a --json
  run yq -p json -r '(.commit | keys | join(" ")) + "|" + .commit.subject + "|" + .status + "|" + .branch + "|" + (.provides | join(","))' <<< "$output"
  [ "$output" = "sha subject date|init a|clean|main|packages,spaces" ]
  local lk sk
  run json src list
  lk=$(yq -p json -r '.[0] | keys | .[]' <<< "$output" | sort)
  run "$ANFS" src show a --json
  sk=$(yq -p json -r 'keys | .[]' <<< "$output" | sort)
  [ -z "$(comm -23 <(echo "$lk") <(echo "$sk"))" ]
}

@test "src show: every registered kind (GITSRC_DIRS) is declared and counted, reports/ and releases/ too" {
  local kinds k m n=0
  # the kinds as anfs registers them, read from the library: a new one is in this test at once
  kinds=$(bash -c 'source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB/sources.sh"
    anfs_gitsrc_env; echo "$GITSRC_DIRS"')
  [[ "$kinds" == *reports* && "$kinds" == *releases* ]]
  source_of a
  for k in $kinds; do
    mkdir -p "$SOURCES/a/$k/x"
    for m in package.yml compose.yml machine.yml image.yml SKILL.md space.yml stack.yml report.md \
      release.yml device.yml; do : > "$SOURCES/a/$k/x/$m"; done
    n=$(( n + 1 ))
  done
  printf -- '- id: one\n' > "$SOURCES/a/isos/isos.yml"
  run --separate-stderr "$ANFS" src show a
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [[ "$output" == *$'\n\nResources:\n  Packages: 3\n'*"  Reports: 1"*"  Releases: 1"* ]]
  run --separate-stderr "$ANFS" src show a --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.counts | keys | join(" ")' <<< "$output")" = "$kinds" ]
  [ "$(yq -p json -r '[.counts | del(.packages, .spaces) | .[] | select(. == 1)] | length' <<< "$output")" = $(( n - 2 )) ]
  [ "$(yq -p json -r '.counts.packages' <<< "$output")" = 3 ]
  [ "$(yq -p json -r '.counts.spaces' <<< "$output")" = 3 ]
}

@test "src show: a linked source (install.sh --sources) says where it links to; its URL is that path" {
  git init -q -b main "$T/checkout"
  git -C "$T/checkout" commit -q --allow-empty -m first
  printf '  s: {url: git@example.invalid:me/s.git}\n' >> "$T/default.yml"
  ln -s "$T/checkout" "$SOURCES/s"
  run "$ANFS" src show s
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nStatus: no upstream\nLayer: default (the tool\'s own list)\nResolve: auto\nPriority: none (after every numbered source, in layer and list order)\nURL: '"$T/checkout"$'\n'*"Links to: $T/checkout"$'\nBranch: main\nUpstream: none\nFetched: never\n'* ]]
  run "$ANFS" src show s --json
  [ "$(yq -p json -r '.linked' <<< "$output")" = true ]
  [ "$(yq -p json -r '.ahead' <<< "$output")" = null ]
}

@test "src show: a source not cloned yet is missing, with what its list says; an unknown one is 69" {
  printf '  c: {url: file:///nowhere/c.git}\n' >> "$HOME/.config/anfs/sources.yml"
  run "$ANFS" src show c
  [ "$status" -eq 0 ]
  [ "$output" = $'Name: c\nStatus: missing\nLayer: machine (this machine\'s list (~/.config/anfs/sources.yml))\nResolve: auto\nPriority: none (after every numbered source, in layer and list order)\nURL: file:///nowhere/c.git\nPath: ~/.local/share/anfs/sources/c' ]
  run --separate-stderr "$ANFS" src show nope
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no source 'nope' (anfs src list)"* ]]
}

@test "src list, show: the layers merged; an explicit source, a priority, a ui: map say so" {
  printf 'sources:\n  me: {url: file:///nowhere/me.git}\n  org: {url: file:///nowhere/org.git, resolve: explicit, priority: 2, ui: {home: true}}\n  core: {ref: v1}\n' > "$HOME/.config/anfs/sources.yml"
  printf 'sources:\n  core: {url: file:///nowhere/core.git}\n' > "$T/default.yml"
  run "$ANFS" src list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[0]}" = "org"$'\t'"missing"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"explicit"$'\t'"2" ]
  [ "${lines[2]}" = "core"$'\t'"missing"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"auto"$'\t'"-" ]
  run "$ANFS" src show org
  [[ "$output" == *$'\nResolve: explicit (only a full name (org/<name>) reaches its resources; none is installed by a bare one)\nPriority: 2\nUi: {"home":true}\n'* ]]
  run "$ANFS" src show core
  [[ "$output" == *$'\nLayer: default (the tool\'s own list; this machine\'s list overrides it)\n'* ]]
  run "$ANFS" src add --explicit file:///nowhere/two.git
  [ "$output" = "Added source: file:///nowhere/two.git (two, resolve: explicit)" ]
  run json src list
  [ "$(lkey two resolve)" = explicit ]
  [ "$(lkey me resolve)" = auto ]
  [ "$(lkey org priority)" = 2 ]
  [ "$(lkey org 'ui.home')" = true ]
  [ "$(lkey core ref)" = v1 ]
  [ "$(lkey core layer)" = default ]
}

@test "src show: a source's name completes" {
  source_of alpha
  source_of beta default
  run "$ANFS" __complete src show ""
  [ "$status" -eq 0 ]
  [[ "$output" == *alpha* && "$output" == *beta* ]]
}
