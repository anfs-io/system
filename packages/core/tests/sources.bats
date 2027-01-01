#!/usr/bin/env bats
# lib/anfs/sources.sh (gitsrc_*), the library: the three layers merged into one view (the tool's
# own list, each organisation's organization.yml, machine.yml), each source's
# directory and state, update (clone, pull, link, the organisations' declarations), your own
# organisation (gitsrc_add_own, gitsrc_own_repo). The commands are organization.bats's and
# source.bats's. Remotes are bare repos under the test's directory, reached as
# GITSRC_GITHUB=file://<remotes>/<owner>/<repo>, so nothing touches the network.
# Run: bats packages/core/tests/

load not
load orgs

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh"
  # src list is a table, declared as anfs declares it, and running
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/table.sh"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/cli.sh"
  cli_cmd "source list" "The sources" --table "$GITSRC_LIST_TABLE"
  CLI_COMMAND="source list"
  unset ANFS_JSON _ANFS_TABLE
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg-cache"

  T="$BATS_TEST_TMPDIR"
  GITSRC_TOOL=tool
  GITSRC_LIST="$T/config/machine.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_ORGS_DIR="$T/config/organizations"
  GITSRC_GITHUB="file://$T/remotes"
  GITSRC_REPOS_DIR="$T/repos"
  GITSRC_CACHE_DIR="$T/cache"
  GITSRC_LINK_LOCAL=false
  mkdir -p "$T/config"

  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export GIT_CONFIG_GLOBAL=/dev/null
}


# The tool's own list, as lib/anfs/machine.yml ships it
tool_list() {
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n      extensions: {origin: anfs-extensions}\n' > "$GITSRC_DEFAULT_LIST"
}
# Organisation <org>'s declaration (its organization.yml, as gitsrc_org_link links it): stdin
decl() { mkdir -p "$GITSRC_ORGS_DIR"; cat > "$GITSRC_ORGS_DIR/$1.yml"; }
# A commit pushed to remote <owner>/<repo> by someone else (its clones do not have it)
upstream() {
  local w="$T/remote-work/$1/$2"
  echo "${3:-more}" >> "$w/README"
  _orgs_git -C "$w" commit -qam "${3:-more}"
  _orgs_git -C "$w" push -q "$T/remotes/$1/$2" HEAD:refs/heads/main
}
# The rows of the view: "<id> <url> <layer> <mine> <clone>"
view() {
  local i
  for i in "${!GITSRC_NAMES[@]}"; do
    echo "${GITSRC_NAMES[$i]} ${GITSRC_URLS[$i]} ${GITSRC_LAYERS[$i]} ${GITSRC_MINE[$i]:--} ${GITSRC_CLONES[$i]}"
  done
}

# --- the merged view --------------------------------------------------------------------------

@test "collect: the tool's own list, an organisation's organization.yml and the machine's list, merged" {
  tool_list
  org acme origin=acme-io resolve=auto
  src acme/tools ref=v1
  src anfs/kernel ref=v2
  decl acme <<< $'name: acme\nsources:\n  anfs: {origin: .anfs}\n  web: {}\n  tools: {origin: acme-tools}'
  gitsrc_collect
  [ "${GITSRC_O_NAMES[*]}" = "acme anfs" ]
  [ "${GITSRC_O_ORIGINS[*]}" = "acme-io anfs-io" ]
  [ "${GITSRC_O_LAYERS[*]}" = "machine default" ]
  [ "$(view)" = "$(printf '%s\n' \
    "acme/anfs file://$T/remotes/acme-io/.anfs machine - true" \
    "acme/web file://$T/remotes/acme-io/web org - true" \
    "acme/tools file://$T/remotes/acme-io/acme-tools org ovr true" \
    "anfs/anfs file://$T/remotes/anfs-io/.anfs default - true" \
    "anfs/kernel file://$T/remotes/anfs-io/system default ovr true" \
    "anfs/extensions file://$T/remotes/anfs-io/anfs-extensions default - true")" ]
  [ "${GITSRC_ORGS[*]}" = "acme acme acme anfs anfs anfs" ]
  [ "${GITSRC_ORIGINS[*]}" = ".anfs web acme-tools .anfs system anfs-extensions" ]
  [ "${GITSRC_REFS[2]} ${GITSRC_REFS[4]}" = "v1 v2" ]
  # each value's layer
  [ "${GITSRC_KLAY[o:acme.origin]}" = machine ]
  [ "${GITSRC_KLAY[o:anfs.resolve]}" = default ]
  [ "${GITSRC_KLAY[s:acme/tools.origin]}" = org ]
  [ "${GITSRC_KLAY[s:acme/tools.ref]}" = machine ]
  [ "${GITSRC_KLAY[s:anfs/kernel.ref]}" = machine ]
  [ "$(gitsrc_index anfs/kernel)" = 4 ]
  [ "$(gitsrc_index acme)" = 0 ]   # a bare organisation stands for its default source
  [ "$(gitsrc_index nope)" = 9999 ]
}

@test "collect: priority first (lower wins), then the machine's order, the tool's own last; resolve explicit unless said" {
  tool_list
  org b
  org a resolve=auto
  org c priority=2 ui=true
  org d priority=1
  gitsrc_collect
  [ "${GITSRC_O_NAMES[*]}" = "d c b a anfs" ]
  [ "${GITSRC_O_RESOLVE[*]}" = "explicit explicit explicit auto auto" ]
  [ "${GITSRC_O_PRIOS[*]}" = "1 2   " ]
  [ "${GITSRC_O_UIS[1]}" = true ]
  [ "${GITSRC_NAMES[*]}" = "d/anfs c/anfs b/anfs a/anfs anfs/anfs anfs/kernel anfs/extensions" ]
  gitsrc_auto a
  gitsrc_auto anfs/kernel
  not gitsrc_auto b
  gitsrc_auto nope   # no such source: nothing to pass over
  # the tool's own organisation numbered on this machine comes before the unnumbered
  org anfs priority=3
  gitsrc_collect
  [ "${GITSRC_O_NAMES[*]}" = "d c anfs b a" ]
  [ "${GITSRC_O_LAYERS[2]}" = default ]
  [ "${GITSRC_O_MINE[2]}" = 1 ]
}

@test "collect: bad values warned about and ignored; a list in no known shape read as none" {
  printf 'organizations:\n  a: {resolve: maybe, priority: high, ui: maybe}\n  "b/c": {}\n  e:\n    sources:\n      x: {clone: maybe}\n      "y/z": {}\n' > "$GITSRC_LIST"
  run gitsrc_collect
  [[ "$output" == *"organisation 'a' has resolve: 'maybe' (auto or explicit)"* ]]
  [[ "$output" == *"organisation 'a' has priority 'high', not a number"* ]]
  [[ "$output" == *"organisation 'a' has ui: 'maybe' (true or false)"* ]]
  [[ "$output" == *"source 'e/x' has clone: 'maybe' (true or false)"* ]]
  [[ "$output" == *"'b/c' is not an organisation's label"* ]]
  [[ "$output" == *"'y/z' is not a source's label"* ]]
  gitsrc_collect 2>/dev/null
  [ "${GITSRC_NAMES[*]}" = "a/anfs e/anfs e/x" ]
  [ "${GITSRC_O_RESOLVE[0]}" = explicit ]
  [ "${GITSRC_CLONES[2]}" = true ]
  printf 'file:///u/a.git  a\n' > "$GITSRC_LIST"
  run gitsrc_collect
  [[ "$output" == *"is not a list of organizations"* ]]
  gitsrc_collect 2>/dev/null
  [ "${#GITSRC_NAMES[@]}" -eq 0 ]
  # the old shape is no list of organisations either
  printf 'sources:\n  a: {url: file:///x/a.git}\n' > "$GITSRC_LIST"
  run gitsrc_collect
  [[ "$output" == *"is not a list of organizations"* ]]
}

@test "collect: no lists at all is empty, not an error" {
  gitsrc_collect
  [ "${#GITSRC_NAMES[@]}" -eq 0 ]
  [ "${#GITSRC_O_NAMES[@]}" -eq 0 ]
  not gitsrc_any_list
  tool_list
  gitsrc_any_list
}

@test "collect: an organization.yml's name: alone is a declaration (its default source its only one)" {
  org acme
  decl acme <<< 'name: acme'
  run gitsrc_collect
  [ -z "$output" ]
  gitsrc_read_list "$GITSRC_ORGS_DIR/acme.yml" acme
  [ "$GITSRC_E_NAME" = acme ]
  [ "${#GITSRC_E_S_NAMES[@]}" -eq 0 ]
}

@test "sources.sh loads repo.sh from where it really lives, through a link" {
  local lib
  lib=$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)
  mkdir -p "$T/linked"
  ln -s "$lib/sources.sh" "$T/linked/sources.sh"
  run bash -c 'source "$1"; declare -F anfs_repo_clone' _ "$T/linked/sources.sh"
  [ "$status" -eq 0 ]
  [ "$output" = anfs_repo_clone ]
}

@test "url: an origin with : or / is used as it is; else the repository at the owner on GitHub, https or ssh" {
  gitsrc_source_url acme .anfs; [ "$REPLY" = "file://$T/remotes/acme/.anfs" ]
  gitsrc_source_url acme /some/dir; [ "$REPLY" = /some/dir ]
  gitsrc_source_url acme git@h:o/r.git; [ "$REPLY" = git@h:o/r.git ]
  gitsrc_source_url acme "~/dev/x"; [ "$REPLY" = "~/dev/x" ]
  GITSRC_GITHUB=
  gitsrc_source_url acme tools; [ "$REPLY" = https://github.com/acme/tools ]
  GITSRC_SSH=true
  gitsrc_source_url acme tools; [ "$REPLY" = git@github.com:acme/tools ]
  # a mirror is never ssh
  GITSRC_GITHUB=https://git.example.com/
  gitsrc_source_url acme tools; [ "$REPLY" = https://git.example.com/acme/tools ]
}

@test "ids: <org>/<label>; a bare organisation is its default source's directory" {
  gitsrc_id_ok acme/tools
  not gitsrc_id_ok acme
  not gitsrc_id_ok acme/a/b
  not gitsrc_id_ok acme/.x
  gitsrc_subdir acme; [ "$REPLY" = acme/anfs ]
  gitsrc_subdir acme/tools; [ "$REPLY" = acme/tools ]
  gitsrc_dir_reply acme; [ "$REPLY" = "$T/repos/acme/anfs" ]
  [ "$(gitsrc_updated_file acme)" = "$T/cache/updated/acme/anfs" ]
}

@test "org_name: name: in its organization.yml, else its GitHub owner; the machine's key must be it" {
  org acme origin=Acme-IO
  gitsrc_collect
  not gitsrc_org_name acme
  [ "$REPLY" = acme-io ]
  checkout acme/anfs <<< $'organization.yml\tname: acme' >/dev/null
  gitsrc_org_name acme
  [ "$REPLY" = acme ]
}

# --- each source's directory and state, update ----------------------------------------------

@test "update clones, list shows clean/dirty/missing, dirty repos are skipped" {
  local a b
  a=$(remote a .anfs </dev/null); b=$(remote b .anfs </dev/null)
  org a; org b
  printf 'organizations:\n  c: {origin: nowhere}\n' > "$GITSRC_DEFAULT_LIST"
  gitsrc_update a b
  [ -d "$T/repos/a/anfs/.git" ] && [ -d "$T/repos/b/anfs/.git" ]
  [ -f "$T/cache/updated/a/anfs" ]

  echo change >> "$T/repos/b/anfs/README"
  CLI_COLUMNS=source,status,url,layer,provides run gitsrc_list
  [ "${lines[0]}" = "a/anfs"$'\t'"clean"$'\t'"$a"$'\t'"machine"$'\t'"-" ]
  [ "${lines[1]}" = "b/anfs"$'\t'"dirty"$'\t'"$b"$'\t'"machine"$'\t'"-" ]
  [ "${lines[2]}" = "c/anfs"$'\t'"missing"$'\t'"file://$T/remotes/nowhere/.anfs"$'\t'"default"$'\t'"-" ]
  # the default columns: where each stands (branch, ahead, behind, fetched: the clone update made)
  run gitsrc_list
  [[ "${lines[0]}" == "a/anfs"$'\t'"clean"$'\t'"main"$'\t'"0"$'\t'"0"$'\t'*"s ago"$'\t'"explicit"$'\t'"-" ]]
  [ "${lines[2]}" = "c/anfs"$'\t'"missing"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"explicit"$'\t'"-" ]

  run gitsrc_update b
  [ "$status" -eq 1 ]
  [[ "$output" == *"Skipping b/anfs: has uncommitted changes"* ]]

  run gitsrc_update --auto a b
  [[ "$output" == *"Not updated (uncommitted changes): b/anfs"* ]]
}

@test "status: unpushed for commits the upstream lacks, no upstream for a branch tracking none" {
  remote a .anfs </dev/null >/dev/null
  org a
  gitsrc_update a
  local d="$T/repos/a/anfs"
  git -C "$d" commit -qm more --allow-empty
  [ "$(gitsrc_status a)" = unpushed ]
  echo change >> "$d/README"
  [ "$(gitsrc_status a/anfs)" = "dirty, unpushed" ]
  git -C "$d" checkout -q README
  git -C "$d" push -q origin HEAD:main
  [ "$(gitsrc_status a)" = clean ]
  git -C "$d" checkout -q -b spike
  [ "$(gitsrc_status a)" = "no upstream" ]
  echo change >> "$d/README"
  [ "$(gitsrc_status a)" = "dirty, no upstream" ]
  git -C "$d" checkout -q --detach
  [ "$(gitsrc_status a)" = "dirty, no upstream" ]
}

@test "update pulls new commits; a source of another label at sources/<org>/<label>" {
  remote a .anfs </dev/null >/dev/null; remote a tools </dev/null >/dev/null
  org a; src a/tools
  gitsrc_update
  [ -d "$T/repos/a/tools/.git" ]
  upstream a tools
  gitsrc_update a/tools
  grep -q more "$T/repos/a/tools/README"
}

@test "update logs source.pulled (machine scope) for each source whose HEAD moved, and only those" {
  local ev
  remote a .anfs </dev/null >/dev/null; remote b .anfs </dev/null >/dev/null
  org a; org b
  # anfs_event_log as anfs has it (events.sh), into a temp STATE
  ANFS_STATE_HOME="$T/state" HOME="$T/home"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/events.sh"
  ANFS_EVENT_HOME="$T/state/events" ANFS_ACTOR=shell:t
  gitsrc_update >/dev/null
  ev() { cat "$T/state/events/machine/"*.jsonl 2>/dev/null | yq -p json -oy -r 'select(.type == "io.anfs.source.pulled") | [.type, .subject, .data.from, .data.to] | join(" ")'; }
  # the two clones
  [ "$(ev | wc -l | tr -d ' ')" = 2 ]
  [ "$(ev | sed -n 1p)" = "io.anfs.source.pulled a/anfs  $(git -C "$T/repos/a/anfs" rev-parse HEAD)" ]
  local old
  old=$(git -C "$T/repos/a/anfs" rev-parse HEAD)
  upstream a .anfs
  gitsrc_update >/dev/null
  # a moved, b did not
  [ "$(ev | wc -l | tr -d ' ')" = 3 ]
  [ "$(ev | tail -1)" = "io.anfs.source.pulled a/anfs $old $(git -C "$T/repos/a/anfs" rev-parse HEAD)" ]
  ANFS_EVENT_LOG=off
  upstream a .anfs again
  gitsrc_update >/dev/null
  [ "$(ev | wc -l | tr -d ' ')" = 3 ]
}

@test "update: clone: false is not cloned (said when named); the default source always is" {
  remote a .anfs </dev/null >/dev/null; remote a tools </dev/null >/dev/null
  org a; src a/tools clone=false
  run gitsrc_update
  [ "$status" -eq 0 ]
  [ -d "$T/repos/a/anfs/.git" ] && [ ! -e "$T/repos/a/tools" ]
  [[ "$output" != *"a/tools"* ]]
  run gitsrc_update a/tools
  [ "$status" -eq 0 ]
  [ "$output" = "Not cloning a/tools: clone: false on this machine (tool source create a/tools clones it)" ]
}

@test "update: a named source no list has is 69, said, before anything is cloned; a machine's list of the old shape says why (report 056be652)" {
  remote a .anfs </dev/null >/dev/null
  org a
  run gitsrc_update a/anfs a/nope b/x
  [ "$status" -eq 69 ]
  [[ "$output" == *"no source 'a/nope' (tool source list)"* && "$output" == *"no source 'b/x' (tool source list)"* ]]
  [ ! -e "$T/repos/a/anfs" ]
  run gitsrc_dry_run gitsrc_update a/nope
  [ "$status" -eq 69 ]
  [[ "$output" == *"no source 'a/nope' (tool source list)"* ]]
  # the list before the organisations (sources: with url:): not read, and the error says so
  printf 'sources:\n  a: {url: file:///x/a.git, priority: 1}\n  tools: {url: file:///x/tools.git}\n' > "$GITSRC_LIST"
  run gitsrc_update a/tools
  [ "$status" -eq 69 ]
  [[ "$output" == *"is not a list of organizations"*"ignoring it"* ]]
  [[ "$output" == *"no source 'a/tools': $GITSRC_LIST is not a list of organizations, so none of its organisations is read (its sources: is the shape before the organisations; tool organization create <org> [<origin>] writes one in the shape organizations: {<label>: {...}})"* ]]
  run gitsrc_dry_run gitsrc_update a/tools
  [ "$status" -eq 69 ]
  [[ "$output" == *"no source 'a/tools': $GITSRC_LIST is not a list of organizations"* ]]
  # no list at all: pulling everything is nothing to do, not an error
  rm -f "$GITSRC_LIST"
  run gitsrc_update
  [ "$status" -eq 0 ]
}

@test "update: an organisation's .anfs links its organization.yml, and the sources it declares are cloned in the same run" {
  remote acme-io .anfs <<< $'organization.yml\tname: acme\\nsources:\\n  anfs: {origin: .anfs}\\n  web: {}\\n  docs: {clone: false}' >/dev/null
  remote acme-io web </dev/null >/dev/null
  org acme origin=acme-io
  run gitsrc_update acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"Linked: $T/config/organizations/acme.yml -> acme's organization.yml"* ]]
  [ "$(readlink "$GITSRC_ORGS_DIR/acme.yml")" = "$T/repos/acme/anfs/organization.yml" ]
  [ -d "$T/repos/acme/web/.git" ] && [ ! -e "$T/repos/acme/docs" ]
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "acme/anfs acme/web acme/docs" ]
  [ "${GITSRC_LAYERS[*]}" = "machine org org" ]
  [ "${GITSRC_CLONES[2]}" = false ]
  # a second run links nothing again
  run gitsrc_update acme
  [[ "$output" != *"Linked:"* ]]
}

@test "update: an organisation that calls itself otherwise is refused, its declaration not linked" {
  remote maxcole .anfs <<< $'organization.yml\tname: roteoh\\nsources:\\n  extra: {}' >/dev/null
  org maxcole
  run gitsrc_update maxcole
  [ "$status" -eq 1 ]
  [[ "$output" == *"organisation maxcole calls itself 'roteoh' (name: in its organization.yml)"*"refused"* ]]
  [ ! -e "$GITSRC_ORGS_DIR/maxcole.yml" ]
  [ ! -e "$T/repos/maxcole/extra" ]
  # no name: is its GitHub owner's
  remote lgat-io .anfs </dev/null >/dev/null
  org lgat origin=lgat-io
  run gitsrc_update lgat
  [ "$status" -eq 1 ]
  [[ "$output" == *"organisation lgat calls itself 'lgat-io' (its GitHub owner: it declares no name:)"* ]]
}

@test "update_stale: only repos older than the TTL" {
  remote a .anfs </dev/null >/dev/null; remote b .anfs </dev/null >/dev/null
  org a; org b
  gitsrc_update a
  GITSRC_UPDATE_TTL=3600
  gitsrc_stale b
  not gitsrc_stale a
  run gitsrc_update_stale
  [[ "$output" == *"Cloning: file://$T/remotes/b/.anfs"* ]]
  [[ "$output" != *"Updating: a/anfs"* ]]
}

@test "update_stale: an unreachable source is retried once per TTL, not by every run" {
  remote a .anfs </dev/null >/dev/null
  org a; org gone
  GITSRC_UPDATE_TTL=3600
  run gitsrc_update_stale
  [[ "$output" == *"Not updated (unreachable): gone/anfs"* ]]
  [ -f "$T/cache/updated/gone/anfs.failed" ]
  not gitsrc_stale gone
  run gitsrc_update_stale
  [[ "$output" != *"gone"* ]]
  # an explicit update still tries, and the failure stays recorded
  run gitsrc_update gone
  [ "$status" -ne 0 ]
  # once the attempt is older than the TTL it is due again
  echo 1 > "$T/cache/updated/gone/anfs.failed"
  gitsrc_stale gone
}

@test "local paths: linked into the repos dir, never cloned; LINK_LOCAL resolves them in place" {
  mkdir -p "$T/mine" "$T/notes"
  org mine; src mine/anfs origin="$T/mine"; src mine/notes origin="$T/notes"
  run gitsrc_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"Linked: $T/mine (mine/anfs)"* ]]
  [ "$(readlink "$T/repos/mine/anfs")" = "$T/mine" ]
  [ "$(readlink "$T/repos/mine/notes")" = "$T/notes" ]
  # a second update leaves the links alone
  run gitsrc_update
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  gitsrc_collect
  [ "$(gitsrc_dir mine)" = "$T/repos/mine/anfs" ]
  GITSRC_LINK_LOCAL=true
  [ "$(gitsrc_dir mine)" = "$T/mine" ]
  [ "$(gitsrc_dir mine/notes)" = "$T/notes" ]
  [ "$(gitsrc_status mine)" = local ]
}

@test "local paths: something real in the way is reported, not replaced; a missing one skipped" {
  mkdir -p "$T/mine" "$T/repos/mine/anfs"
  org mine; src mine/anfs origin="$T/mine"; src mine/gone origin="$T/nope"
  run gitsrc_update
  [ "$status" -ne 0 ]
  [[ "$output" == *"Skipping mine/anfs: $T/repos/mine/anfs is in the way of the link to $T/mine"* ]]
  [[ "$output" == *"Skipping mine/gone: $T/nope does not exist"* ]]
  [ ! -L "$T/repos/mine/anfs" ]
}

@test "provides: the GITSRC_DIRS a source has, shown by list" {
  mkdir -p "$T/repos/a/anfs/packages" "$T/repos/a/anfs/spaces" "$T/repos/b/anfs"
  org a; org b
  GITSRC_DIRS="packages containers machines skills spaces"
  gitsrc_collect
  [ "$(gitsrc_provides a/anfs)" = "packages spaces" ]
  [ -z "$(gitsrc_provides b/anfs)" ]
  CLI_COLUMNS=source,status,provides run gitsrc_list
  [[ "${lines[0]}" == "a/anfs"$'\t'*$'\t'"packages spaces" ]]
  [[ "${lines[1]}" == "b/anfs"$'\t'*$'\t'"-" ]]
  # a list in JSON is a list
  ANFS_JSON=true run gitsrc_list
  run yq -p json -r '.[] | .source + ":" + (.provides | join("+")) + ":" + (.provides | length | tostring)' <<< "$output"
  [ "${lines[0]}" = "a/anfs:packages+spaces:2" ]
  [ "${lines[1]}" = "b/anfs::0" ]
  # pmm's kinds are machines/ and images/ (networks are below machines/, and are nothing there)
  GITSRC_DIRS="packages containers machines images skills spaces"
  mkdir -p "$T/repos/b/anfs/images/x"
  [ "$(gitsrc_provides b/anfs)" = "images" ]
  mkdir -p "$T/repos/b/anfs/machines/networks"
  [ "$(gitsrc_provides b/anfs)" = "machines images" ]
}

@test "provides: the kernel's containers/ is ui only (the test boxes are anfs-dev's), images/ and no machines" {
  local core
  core=$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)
  org anfs; src anfs/kernel origin="$core"
  GITSRC_DIRS="packages containers machines images skills spaces"
  GITSRC_LINK_LOCAL=true
  gitsrc_collect
  [[ " $(gitsrc_provides anfs/kernel) " == *" containers "* ]]
  [[ " $(gitsrc_provides anfs/kernel) " == *" images "* ]]
  [ "$(ls "$core/containers")" = ui ]
  [ -z "$(git -C "$core" ls-files machines)" ]
}

@test "linked: a git-URL source whose directory is a link is never pulled, by update or the automatic one" {
  local a
  a=$(remote a .anfs </dev/null)
  # a checkout elsewhere (install.sh --sources)
  git clone -q "$a" "$T/checkout"
  org a
  mkdir -p "$T/repos/a"; ln -s "$T/checkout" "$T/repos/a/anfs"
  upstream a .anfs later
  local head
  head=$(git -C "$T/checkout" rev-parse HEAD)

  run gitsrc_update
  [ "$status" -eq 0 ]
  [ "$output" = "Not pulling a/anfs: a link to $T/checkout (a local checkout)" ]
  [ "$(git -C "$T/checkout" rev-parse HEAD)" = "$head" ]
  [ -L "$T/repos/a/anfs" ]

  run gitsrc_update --auto a
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  gitsrc_linked a
  run gitsrc_update_stale
  [ -z "$output" ]
  [ "$(git -C "$T/checkout" rev-parse HEAD)" = "$head" ]
}

@test "linked: list shows the link's path" {
  mkdir -p "$T/checkout" "$T/repos/anfs"
  git -C "$T/checkout" init -q
  git -C "$T/checkout" remote add origin https://github.com/anfs-io/system.git
  tool_list
  ln -s "$T/checkout" "$T/repos/anfs/kernel"
  gitsrc_collect
  run gitsrc_list_rows
  [[ "${lines[1]}" == "anfs/kernel"$'\x1f'*$'\x1f'"$T/checkout"$'\x1f'"default"* ]]
}

@test "messages: no Error: lines; anfs_fail's codes when log.sh is loaded" {
  not grep -nE "(echo|printf)[^#]*[\"']Error[: ]" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/resolve.sh"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/log.sh"
  ANFS_LOG=off CLI_TOOL=anfs
  run gitsrc_show nope/x
  [ "$status" -eq 69 ]
  [[ "$output" == "anfs: no source 'nope/x'"* ]]
}

# --- your own organisation (gitsrc_add_own, gitsrc_own_repo) ----------------------------------

@test "own: a URL's ssh and https forms are one (GitHub's path case-blind); a port and .git dropped" {
  for u in git@github.com:Rjay/anfs.git ssh://git@github.com/rjay/anfs https://github.com/rjay/anfs/; do
    gitsrc_url_norm "$u"; [ "$REPLY" = github.com/rjay/anfs ]
  done
  gitsrc_url_norm ssh://git@Host:2222/O/r.git; [ "$REPLY" = host/O/r ]
  gitsrc_url_norm file:///x/y.git; [ "$REPLY" = /x/y ]
}

@test "own: a GitHub .anfs is its owner's organisation, resolve: auto, priority 1, cloned and its organization.yml linked" {
  local url
  url=$(remote rjayroach .anfs <<< $'organization.yml\tname: rjayroach\\nsources:\\n  tools: {}')
  remote rjayroach tools </dev/null >/dev/null
  tool_list
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = rjayroach ]
  [[ "$output" == *"Added organisation rjayroach (resolve: auto, priority 1): your own"* ]]
  [ "$(yq -o json -I0 '.organizations' "$GITSRC_LIST")" = '{"rjayroach":{"resolve":"auto","priority":1}}' ]
  [ -f "$T/repos/rjayroach/anfs/organization.yml" ] && [ -d "$T/repos/rjayroach/tools/.git" ]
  [ -L "$GITSRC_ORGS_DIR/rjayroach.yml" ]
  # a rerun, the URL in another form: that organisation, nothing added
  run gitsrc_add_own "${url}.git/"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = rjayroach ]
  [[ "$output" != *"Added organisation"* ]]
  [ "$(yq -r '.organizations | keys | join(" ")' "$GITSRC_LIST")" = rjayroach ]
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = rjayroach/anfs ] && [ "$GITSRC_OWN_ORG" = rjayroach ]
}

@test "own: a repository other than .anfs is its default source's origin; --as names the organisation" {
  local url
  url=$(remote maxcole anfs-home <<< $'organization.yml\tname: roteoh')
  run gitsrc_add_own "$url" roteoh
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = roteoh ]
  [ "$(yq -o json -I0 '.organizations.roteoh' "$GITSRC_LIST")" = '{"origin":"maxcole","resolve":"auto","priority":1,"sources":{"anfs":{"origin":"anfs-home"}}}' ]
  [ -d "$T/repos/roteoh/anfs/.git" ]
  # the URL is roteoh's already: not under another name
  run gitsrc_add_own "$url" other
  [ "$status" -eq 1 ]
  [[ "$output" == *"is organisation roteoh's already: remove it first to label it other"* ]]
}

@test "own: its declared name differs from the name it is given: refused" {
  local url
  url=$(remote maxcole .anfs <<< $'organization.yml\tname: roteoh')
  run gitsrc_add_own "$url"
  [ "$status" -ne 0 ]
  [[ "$output" == *"organisation maxcole calls itself 'roteoh'"* ]]
}

@test "own: a local path is used where it is (linked), named after its directory" {
  local dir="$T/dev/mine"
  mkdir -p "$dir"
  printf 'name: mine\n' > "$dir/organization.yml"
  run gitsrc_add_own "$dir"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = mine ]
  [ "$(yq -r '.organizations.mine.sources.anfs.origin' "$GITSRC_LIST")" = "$(cd -P "$dir" && pwd -P)" ]
  [ "$(readlink "$T/repos/mine/anfs")" = "$(cd -P "$dir" && pwd -P)" ]
  [ -L "$GITSRC_ORGS_DIR/mine.yml" ]
}

@test "own: refused: a name taken by another organisation, a name no organisation may have, a bare repository" {
  local url bare
  org rjayroach origin=someone-else
  url=$(remote rjayroach .anfs </dev/null)
  run gitsrc_add_own "$url"
  [ "$status" -eq 1 ]
  [[ "$output" == *"organisation rjayroach is there already, cloned from another repo: give yours another label with --as <label>"* ]]
  run gitsrc_add_own "$url" user
  [ "$status" -eq 64 ]
  run gitsrc_add_own "$url" local
  [ "$status" -eq 64 ]
  bare="${url#file://}"
  run gitsrc_add_own "$bare"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$bare is a bare git repository, with no files to use in place: give it as $url to clone it"* ]]
  run gitsrc_add_own "$T/nope"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$T/nope is neither a git URL nor a directory"* ]]
}

@test "own_repo: the machine's highest-priority organisation a bare name reaches; never the tool's own; else none" {
  tool_list
  gitsrc_collect
  run gitsrc_own_repo
  [ "$status" -eq 1 ]
  org a resolve=auto; org me resolve=auto
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = a/anfs ]
  org me priority=1
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = me/anfs ]
  org me resolve=explicit
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = a/anfs ]
  # the tool's own organisation, numbered and auto on this machine, is still not yours
  org a resolve=explicit; org anfs priority=1
  gitsrc_collect
  run gitsrc_own_repo
  [ "$status" -eq 1 ]
}
