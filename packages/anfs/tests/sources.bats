#!/usr/bin/env bats
# lib/anfs/sources.sh (gitsrc_*): source lists, status, add/remove, update, ssh.
# Remotes are local bare repos reached through file:// URLs, so nothing touches the network.
# Run: bats packages/anfs/tests/

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh"
  # src list is a table, declared as anfs declares it, and running
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/table.sh"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/cli.sh"
  cli_cmd "src list" "The sources" --table "$GITSRC_LIST_TABLE"
  CLI_COMMAND="src list"
  unset ANFS_JSON ANFS_TABLE
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg-cache"

  T="$BATS_TEST_TMPDIR"
  GITSRC_TOOL=tool
  GITSRC_LIST="$T/config/sources.yml"
  GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_ORGS_DIR="$T/config/sources"
  GITSRC_REPOS_DIR="$T/repos"
  GITSRC_CACHE_DIR="$T/cache"
  GITSRC_LINK_LOCAL=false
  mkdir -p "$T/config"

  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export GIT_CONFIG_GLOBAL=/dev/null
}

# A bare remote with one commit; prints its file:// URL
remote() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare "$bare"
  git init -q "$work"
  echo "$1" > "$work/README"
  git -C "$work" add README
  git -C "$work" commit -qm init
  git -C "$work" push -q "$bare" HEAD:refs/heads/main
  git -C "$bare" symbolic-ref HEAD refs/heads/main
  echo "file://$bare"
}

# A YAML source list <file> from "<url> <alias> [explicit] [priority]" arguments, in that order
yml() {
  local f="$1" e extra
  shift
  echo 'sources:' > "$f"
  for e in "$@"; do
    set -- $e
    extra=""
    [[ "${3:-}" != explicit ]] || extra+=", resolve: explicit"
    [[ -z "${4:-}" ]] || extra+=", priority: $4"
    printf '  %s: {url: "%s"%s}\n' "$2" "$1" "$extra" >> "$f"
  done
}

# The entries of list <file> as "<alias> <url> <resolve>" lines (resolve auto when not stated)
entries() {
  yq -r '.sources | to_entries | .[] | [.key, .value.url, (.value.resolve // "auto")] | join(" ")' "$1"
}

@test "collect: the machine's entries first, an alias in both is one source (the machine's url)" {
  yml "$GITSRC_LIST" "file:///u/a.git a" "file:///u/bee.git bee"
  yml "$GITSRC_DEFAULT_LIST" "file:///s/a.git a" "file:///s/c.git c"
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "a bee c" ]
  [ "${GITSRC_URLS[0]}" = "file:///u/a.git" ]
  [ "${GITSRC_LAYERS[*]}" = "default machine default" ]
  [ "${GITSRC_MINE[*]}" = "url url " ]
  [ "$(gitsrc_index c)" = 2 ]
  [ "$(gitsrc_index nope)" = 9999 ]
}

@test "add: an alias is the directory git clone would make (a trailing / too); none, refused" {
  run gitsrc_add file:///u/app/
  [ "$output" = "Added source: file:///u/app/ (app)" ]
  gitsrc_add https://h/o/web.git/ >/dev/null
  gitsrc_add git@h:o/api.git >/dev/null
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "app web api" ]
  run gitsrc_add file:///
  [ "$status" -eq 64 ]
  [[ "$output" == *"names no directory"* ]]
}

@test "collect: YAML, its order the priority; resolve: explicit is collected, explicit" {
  yml "$GITSRC_LIST" "git@github.com:me/anfs me" "git@github.com:o/anfs org explicit"
  yml "$GITSRC_DEFAULT_LIST" "https://x/stack stack" "https://x/o org"
  printf '  # a comment\n  core: {url: https://x/system}\n' >> "$GITSRC_DEFAULT_LIST"
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "me org stack core" ]
  [ "${GITSRC_URLS[0]}" = "git@github.com:me/anfs" ]
  [ "${GITSRC_URLS[1]}" = "git@github.com:o/anfs" ]
  [ "${GITSRC_RESOLVE[*]}" = "auto explicit auto auto" ]
  gitsrc_auto me
  not gitsrc_auto org
  gitsrc_auto nope
  # flow or block style, an entry with no url and no lower source warned about and left out
  printf 'sources:\n  a:\n    url: /p/a\n    resolve: explicit\n  b: {}\n' > "$GITSRC_LIST"
  run gitsrc_collect
  [[ "$output" == *"source 'b' has no url, and no other list has it"* ]]
  gitsrc_collect 2>/dev/null
  [ "${GITSRC_NAMES[*]}" = "a stack org core" ]
  [ "${GITSRC_RESOLVE[0]}" = explicit ]
  # a resolve: that is neither auto nor explicit, a priority that is no number: warned, ignored
  printf 'sources:\n  a: {url: /p/a, resolve: maybe, priority: high}\n' > "$GITSRC_LIST"
  run gitsrc_collect
  [[ "$output" == *"resolve: 'maybe' (auto or explicit)"* ]]
  [[ "$output" == *"priority 'high', not a number"* ]]
}

@test "collect: a list in no known shape is warned about and read as none" {
  printf 'file:///u/a.git  a\n' > "$GITSRC_LIST"
  run gitsrc_collect
  [[ "$output" == *"is not a source list"* ]]
  gitsrc_collect 2>/dev/null
  [ "${#GITSRC_NAMES[@]}" -eq 0 ]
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

@test "collect: no lists at all is empty, not an error" {
  gitsrc_collect
  [ "${#GITSRC_NAMES[@]}" -eq 0 ]
  not gitsrc_any_list
  yml "$GITSRC_DEFAULT_LIST" "file:///s/c.git c"
  gitsrc_any_list
}

@test "add: appends, --top prepends, duplicate URL is a no-op" {
  run gitsrc_add file:///x/one.git
  [ "$output" = "Added source: file:///x/one.git (one)" ]
  gitsrc_add --top file:///x/two.git second
  run gitsrc_add file:///x/one.git
  [ "$output" = "Source already exists: file:///x/one.git" ]
  [ "$(entries "$GITSRC_LIST")" = "$(printf 'second file:///x/two.git auto\none file:///x/one.git auto')" ]
  # --explicit: resolve: explicit; --priority: priority: N; an alias taken by another url is refused
  run gitsrc_add --explicit --priority 3 file:///x/org.git
  [ "$output" = "Added source: file:///x/org.git (org, resolve: explicit, priority: 3)" ]
  entries "$GITSRC_LIST" | grep -qxF 'org file:///x/org.git explicit'
  [ "$(yq -r '.sources.org.priority' "$GITSRC_LIST")" = 3 ]
  grep -q '^  org: {' "$GITSRC_LIST"   # one line an entry, as a person writes them
  run gitsrc_add file:///y/org.git
  [ "$status" -eq 1 ]
  [[ "$output" == *"has a source 'org' already"* ]]
  run gitsrc_add --priority 0 file:///y/z.git
  [ "$status" -eq 64 ]
  # a new list starts with what it is
  head -1 "$GITSRC_LIST" | grep -q '^# The anfs sources of this machine'
}

@test "add, remove: written through a link" {
  mkdir -p "$T/repo"
  yml "$T/repo/sources.yml" "file:///x/a.git a"
  ln -s "$T/repo/sources.yml" "$GITSRC_LIST"
  gitsrc_add file:///x/b.git >/dev/null
  gitsrc_remove a >/dev/null
  [ -L "$GITSRC_LIST" ]
  [ "$(entries "$T/repo/sources.yml")" = "b file:///x/b.git auto" ]
}

@test "add: local is reserved, named or taken from the URL (64)" {
  run gitsrc_add file:///x/one.git local
  [ "$status" -eq 64 ]
  [[ "$output" == *"'local' is reserved"* ]]
  run gitsrc_add file:///x/local.git
  [ "$status" -eq 64 ]
  [ ! -e "$GITSRC_LIST" ]
}

@test "remove: by alias or URL; a lower layer's source stays, its list never edited" {
  yml "$GITSRC_LIST" "file:///x/one.git one" "file:///x/two.git two"
  yml "$GITSRC_DEFAULT_LIST" "file:///s/sys.git sys"
  gitsrc_remove one
  gitsrc_remove file:///x/two.git
  [ -z "$(entries "$GITSRC_LIST")" ]
  run gitsrc_remove sys
  [ "$status" -eq 1 ]
  [ "$output" = "Source sys is the tool's own list's, not this machine's list's: it stays (reach it by its full name only: tool src set-resolve sys explicit)" ]
  grep -q sys "$GITSRC_DEFAULT_LIST"
  run gitsrc_remove nope
  [ "$status" -eq 1 ]
  [ "$output" = "Source not found: nope (tool src list)" ]
}

@test "set-url: one write, the entry's place and resolve: kept; through the link" {
  mkdir -p "$T/repo"
  yml "$T/repo/sources.yml" "file:///x/a.git a" "file:///x/b.git b explicit" "file:///x/c.git c"
  ln -s "$T/repo/sources.yml" "$GITSRC_LIST"
  run gitsrc_set_url b git@github.com:me/b.git
  [ "$status" -eq 0 ]
  [ "$output" = "Source b: file:///x/b.git -> git@github.com:me/b.git" ]
  [ -L "$GITSRC_LIST" ]
  [ "$(entries "$T/repo/sources.yml")" = "$(printf 'a file:///x/a.git auto\nb git@github.com:me/b.git explicit\nc file:///x/c.git auto')" ]
  run gitsrc_set_url b git@github.com:me/b.git
  [ "$output" = "Source b is git@github.com:me/b.git already" ]
}

@test "set-url: a clone's origin follows; a linked source keeps its own; a directory is linked" {
  yml "$GITSRC_LIST" "file:///x/a.git a" "$T/work/l l"
  mkdir -p "$T/repos/a" "$T/work/l" "$T/work/m"
  git -C "$T/repos/a" init -q
  git -C "$T/repos/a" remote add origin file:///x/a.git
  run gitsrc_set_url a git@github.com:me/a.git
  [ "${lines[1]}" = "a: origin -> git@github.com:me/a.git" ]
  [ "$(git -C "$T/repos/a" remote get-url origin)" = git@github.com:me/a.git ]
  # an origin that is not the old URL is its own: left, said; one that is the new URL already, silent
  git -C "$T/repos/a" remote set-url origin file:///elsewhere/a.git
  run gitsrc_set_url a https://github.com/me/a2
  [ "${lines[1]}" = "a: origin is file:///elsewhere/a.git, not git@github.com:me/a.git: left alone" ]
  [ "$(git -C "$T/repos/a" remote get-url origin)" = file:///elsewhere/a.git ]
  run gitsrc_set_url a file:///elsewhere/a.git
  [ "$output" = "Source a: https://github.com/me/a2 -> file:///elsewhere/a.git" ]
  # a repo made in place (the source's directory itself, onboard's), its origin pushed to: as it is
  yml "$GITSRC_LIST" "file:///x/a.git a" "$T/repos/p p"
  mkdir -p "$T/repos/p"; git -C "$T/repos/p" init -q
  git -C "$T/repos/p" remote add origin git@github.com:me/p.git
  run gitsrc_set_url p git@github.com:me/p.git
  [ "$output" = "Source p: $T/repos/p -> git@github.com:me/p.git" ]
  # a local source (linked), published: its link stays
  yml "$GITSRC_LIST" "file:///x/a.git a" "$T/work/l l"
  ln -s "$T/work/l" "$T/repos/l"
  run gitsrc_set_url l git@github.com:me/l.git
  [ "${lines[1]}" = "l: a link to $T/work/l, not a clone: its origin is left alone" ]
  [ "$(readlink "$T/repos/l")" = "$T/work/l" ]
  # a directory: listed whole and linked
  run gitsrc_set_url l "$T/work/m"
  [ "$status" -eq 0 ]
  [ "$(readlink "$T/repos/l")" = "$T/work/m" ]
  entries "$GITSRC_LIST" | grep -qxF "l $T/work/m auto"
}

@test "set-url: a lower layer's source gets an entry in the machine's list; refused: a url another has, no such alias" {
  yml "$GITSRC_LIST" "file:///x/a.git a" "file:///x/b.git b"
  yml "$GITSRC_DEFAULT_LIST" "file:///s/sys.git sys"
  run gitsrc_set_url b file:///x/a.git
  [ "$status" -eq 1 ]
  [[ "$output" == *"your source 'a' has file:///x/a.git already"* ]]
  run gitsrc_set_url sys file:///s/new.git
  [ "$status" -eq 0 ]
  [ "$output" = "Source sys: file:///s/sys.git -> file:///s/new.git (in this machine's list, over the tool's own list)" ]
  grep -q 'file:///s/sys.git' "$GITSRC_DEFAULT_LIST"
  entries "$GITSRC_LIST" | grep -qxF 'sys file:///s/new.git auto'
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "a b sys" ]
  [ "${GITSRC_LAYERS[2]}" = default ]
  run gitsrc_set_url nope file:///x/n.git
  [ "$status" -eq 1 ]
  [[ "$output" == *"no source 'nope'"* ]]
  run gitsrc_set_url a "$T/missing"
  [ "$status" -eq 1 ]
  run gitsrc_set_url a
  [ "$status" -eq 64 ]
}

@test "update clones, list shows clean/dirty/missing, dirty repos are skipped" {
  local a b
  a=$(remote a); b=$(remote b)
  yml "$GITSRC_LIST" "$a a" "$b b"
  yml "$GITSRC_DEFAULT_LIST" "file:///nowhere/c.git c"

  gitsrc_update a b
  [ -d "$T/repos/a/.git" ] && [ -d "$T/repos/b/.git" ]
  [ -f "$T/cache/updated/a" ]

  echo change >> "$T/repos/b/README"
  CLI_COLUMNS=source,status,url,layer,provides run gitsrc_list
  [ "${lines[0]}" = "a"$'\t'"clean"$'\t'"$a"$'\t'"machine"$'\t'"-" ]
  [ "${lines[1]}" = "b"$'\t'"dirty"$'\t'"$b"$'\t'"machine"$'\t'"-" ]
  [ "${lines[2]}" = "c"$'\t'"missing"$'\t'"file:///nowhere/c.git"$'\t'"default"$'\t'"-" ]
  # the default columns: where each stands (branch, ahead, behind, fetched: the clone src update made)
  run gitsrc_list
  [[ "${lines[0]}" == "a"$'\t'"clean"$'\t'"main"$'\t'"0"$'\t'"0"$'\t'*"s ago"$'\t'"auto"$'\t'"-" ]]
  [ "${lines[2]}" = "c"$'\t'"missing"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"auto"$'\t'"-" ]

  run gitsrc_update b
  [ "$status" -eq 1 ]
  [[ "$output" == *"Skipping b: has uncommitted changes"* ]]

  run gitsrc_update --auto a b
  [[ "$output" == *"Not updated (uncommitted changes): b"* ]]
}

@test "status: unpushed for commits the upstream lacks, no upstream for a branch tracking none" {
  local a
  a=$(remote a)
  yml "$GITSRC_LIST" "$a a"
  gitsrc_update a
  local d="$T/repos/a"
  git -C "$d" -c user.email=t@t -c user.name=t commit -qm more --allow-empty
  [ "$(gitsrc_status a)" = unpushed ]
  echo change >> "$d/README"
  [ "$(gitsrc_status a)" = "dirty, unpushed" ]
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

@test "update pulls new commits" {
  local a
  a=$(remote a)
  yml "$GITSRC_LIST" "$a a"
  gitsrc_update
  echo more >> "$T/work/a/README"
  git -C "$T/work/a" commit -qam more
  git -C "$T/work/a" push -q "$T/remotes/a.git" HEAD:refs/heads/main
  gitsrc_update a
  grep -q more "$T/repos/a/README"
}

@test "update emits source.updated (host scope) for each source whose HEAD moved, and only those" {
  local a b ev
  a=$(remote a) b=$(remote b)
  yml "$GITSRC_LIST" "$a a" "$b b"
  # anfs_publish as anfs has it (events.sh), into a temp STATE
  ANFS_STATE_HOME="$T/state" HOME="$T/home"
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/events.sh"
  ANFS_EVENTS_HOME="$T/state/events" ANFS_ACTOR=shell:t
  gitsrc_update >/dev/null
  ev() { cat "$T/state/events/host/"*.jsonl 2>/dev/null | yq -p json -oy -r '[.type, .subject, .data.from, .data.to] | join(" ")'; }
  # the two clones
  [ "$(ev | wc -l | tr -d ' ')" = 2 ]
  [ "$(ev | sed -n 1p)" = "io.anfs.source.updated a  $(git -C "$T/repos/a" rev-parse HEAD)" ]
  local old
  old=$(git -C "$T/repos/a" rev-parse HEAD)
  echo more >> "$T/work/a/README"
  git -C "$T/work/a" commit -qam more
  git -C "$T/work/a" push -q "$T/remotes/a.git" HEAD:refs/heads/main
  gitsrc_update >/dev/null
  # a moved, b did not
  [ "$(ev | wc -l | tr -d ' ')" = 3 ]
  [ "$(ev | tail -1)" = "io.anfs.source.updated a $old $(git -C "$T/repos/a" rev-parse HEAD)" ]
  ANFS_EVENTS=off
  gitsrc_update >/dev/null
  [ "$(ev | wc -l | tr -d ' ')" = 3 ]
}

@test "update_stale: only repos older than the TTL" {
  local a b
  a=$(remote a); b=$(remote b)
  yml "$GITSRC_LIST" "$a a" "$b b"
  gitsrc_update a
  GITSRC_UPDATE_TTL=3600
  gitsrc_stale b
  not gitsrc_stale a
  run gitsrc_update_stale
  [[ "$output" == *"Cloning: $b"* ]]
  [[ "$output" != *"Updating: a"* ]]
}

@test "update_stale: an unreachable source is retried once per TTL, not by every run" {
  local a
  a=$(remote a)
  yml "$GITSRC_LIST" "$a a" "file://$T/missing.git gone"
  GITSRC_UPDATE_TTL=3600
  run gitsrc_update_stale
  [[ "$output" == *"Not updated (unreachable): gone"* ]]
  [ -f "$T/cache/updated/gone.failed" ]
  not gitsrc_stale gone
  run gitsrc_update_stale
  [[ "$output" != *"gone"* ]]
  # an explicit update still tries, and the failure stays recorded
  run gitsrc_update gone
  [ "$status" -ne 0 ]
  # once the attempt is older than the TTL it is due again
  echo 1 > "$T/cache/updated/gone.failed"
  gitsrc_stale gone
}

@test "local paths: linked into the repos dir, never cloned; LINK_LOCAL resolves them in place" {
  mkdir -p "$T/mine"
  yml "$GITSRC_LIST" "$T/mine mine"
  run gitsrc_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"Linked: $T/mine (mine)"* ]]
  [ "$(readlink "$T/repos/mine")" = "$T/mine" ]
  # A second update leaves the link alone
  run gitsrc_update
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  gitsrc_collect
  [ "$(gitsrc_dir mine)" = "$T/repos/mine" ]
  GITSRC_LINK_LOCAL=true
  [ "$(gitsrc_dir mine)" = "$T/mine" ]
  [ "$(gitsrc_status mine)" = local ]
}

@test "local paths: something real in the way is reported, not replaced" {
  mkdir -p "$T/mine" "$T/repos/mine"
  yml "$GITSRC_LIST" "$T/mine mine"
  run gitsrc_update
  [ "$status" -ne 0 ]
  [[ "$output" == *"in the way"* ]]
  [ ! -L "$T/repos/mine" ]
}

@test "add: a local path is linked at once (no src update), listed whole; a missing one is refused" {
  mkdir -p "$T/mine" "$T/sub/rel"
  run gitsrc_add "$T/mine"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Added source: $T/mine (mine)"*"Linked: $T/mine (mine)"* ]]
  [ "$(readlink "$T/repos/mine")" = "$T/mine" ]
  # a relative path is listed absolute; the alias as given
  run bash -c 'cd "$1/sub" && source "$2" && GITSRC_LIST=$1/config/sources.yml GITSRC_REPOS_DIR=$1/repos gitsrc_add rel/ there' _ "$T" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh"
  [ "$status" -eq 0 ]
  entries "$GITSRC_LIST" | grep -qxF "there $T/sub/rel auto"
  [ "$(readlink "$T/repos/there")" = "$T/sub/rel" ]
  # added again: linked again when the link went away
  rm "$T/repos/mine"
  run gitsrc_add "$T/mine"
  [[ "$output" == *"Source already exists"*"Linked: $T/mine (mine)"* ]]
  [ -L "$T/repos/mine" ]
  # in the way: listed, the link not made, false
  mkdir -p "$T/other" "$T/repos/other"
  run gitsrc_add "$T/other"
  [ "$status" -ne 0 ]
  [[ "$output" == *"in the way"* ]]
  entries "$GITSRC_LIST" | grep -qxF "other $T/other auto"
  # not a directory: refused, not listed
  run gitsrc_add "$T/nope"
  [ "$status" -eq 1 ]
  [ "$output" = "tool: $T/nope is neither a git URL nor a directory" ]
  not grep -q nope "$GITSRC_LIST"
}

@test "add: a bare GitHub owner is its <owner>/.anfs (https, as the shipped sources), aliased the owner" {
  # no network: add only lists it (the next src update clones it)
  run gitsrc_add acme-io
  [ "$status" -eq 0 ]
  [ "$output" = "Added source: https://github.com/acme-io/.anfs (acme-io)" ]
  entries "$GITSRC_LIST" | grep -qxF 'acme-io https://github.com/acme-io/.anfs auto'
  # an alias overrides the owner
  run gitsrc_add --explicit other org
  [ "$output" = "Added source: https://github.com/other/.anfs (org, resolve: explicit)" ]
  entries "$GITSRC_LIST" | grep -qxF 'org https://github.com/other/.anfs explicit'
  # a directory named like an owner is a directory, as before
  mkdir -p "$T/here/acme"
  run bash -c 'cd "$1/here" && source "$2" && GITSRC_LIST=$1/config/sources.yml GITSRC_REPOS_DIR=$1/repos GITSRC_LINK_LOCAL=false gitsrc_add acme' _ "$T" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh"
  [ "$status" -eq 0 ]
  entries "$GITSRC_LIST" | grep -qxF "acme $T/here/acme auto"
  # a URL is unchanged, its alias optional as before
  run gitsrc_add git@github.com:acme-io/tools.git
  [ "$output" = "Added source: git@github.com:acme-io/tools.git (tools)" ]
  run gitsrc_add https://github.com/acme-io/.anfs
  [ "$output" = "Source already exists: https://github.com/acme-io/.anfs" ]
  # not an owner (a character GitHub refuses) and no directory: refused, as before
  run gitsrc_add 'no_such.dir'
  [ "$status" -eq 1 ]
  [ "$output" = "tool: no_such.dir is neither a git URL nor a directory" ]
}

@test "add, add_own: a bare repository is refused, with the file:// URL that clones it (no working tree to use in place)" {
  url=$(remote bare)
  bare="${url#file://}"
  run gitsrc_add "$bare" lc
  [ "$status" -eq 1 ]
  [ "$output" = "tool: $bare is a bare git repository, with no files to use in place: give it as $url to clone it" ]
  [ ! -e "$T/repos/lc" ]
  not grep -q lc "$GITSRC_LIST"
  run gitsrc_add_own "$bare"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is a bare git repository"*"give it as $url to clone it"* ]]
  [ ! -e "$T/repos/user" ]
  # its file:// URL is cloned
  run gitsrc_add "$url" lc
  [ "$status" -eq 0 ]
}

@test "add, remove: no Error: lines; a usage error is 64 (anfs_fail when log.sh is loaded)" {
  run gitsrc_add
  [ "$status" -eq 64 ]
  [[ "$output" == "tool: src add needs a git URL"* ]]
  run gitsrc_remove
  [ "$status" -eq 64 ]
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/log.sh"
  ANFS_LOG=off CLI_TOOL=anfs
  run gitsrc_add file:///x/one.git local
  [ "$status" -eq 64 ]
  [[ "$output" == "anfs: 'local' is reserved"* ]]
  not grep -nE "(echo|printf)[^#]*[\"']Error[: ]" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/sources.sh" "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/resolve.sh"
}

@test "provides: the GITSRC_DIRS a source has, shown by list" {
  mkdir -p "$T/repos/a/packages" "$T/repos/a/spaces" "$T/repos/b"
  yml "$GITSRC_LIST" "file:///x/a.git a" "file:///x/b.git b"
  GITSRC_DIRS="packages containers machines skills spaces"
  gitsrc_collect
  [ "$(gitsrc_provides a)" = "packages spaces" ]
  [ -z "$(gitsrc_provides b)" ]
  CLI_COLUMNS=source,status,provides run gitsrc_list
  [[ "${lines[0]}" == "a"$'\t'*$'\t'"packages spaces" ]]
  [[ "${lines[1]}" == "b"$'\t'*$'\t'"-" ]]
  # A list in JSON is a list
  ANFS_JSON=true run gitsrc_list
  run yq -p json -r '.[] | .source + ":" + (.provides | join("+")) + ":" + (.provides | length | tostring)' <<< "$output"
  [ "${lines[0]}" = "a:packages+spaces:2" ]
  [ "${lines[1]}" = "b::0" ]
  # pmm's kinds are machines/ and images/ (networks are below machines/, and are nothing there)
  GITSRC_DIRS="packages containers machines images skills spaces"
  mkdir -p "$T/repos/b/images/x"
  [ "$(gitsrc_provides b)" = "images" ]
  mkdir -p "$T/repos/b/machines/networks"
  [ "$(gitsrc_provides b)" = "machines images" ]
}

@test "ssh: rewrites the machine's https entries; a lower layer's list is never edited, its URL only used to clone" {
  yml "$GITSRC_LIST" "https://github.com/me/u.git u"
  yml "$GITSRC_DEFAULT_LIST" "https://github.com/me/s.git s"
  run gitsrc_ssh
  [ "${lines[0]}" = "u: sources.yml -> git@github.com:me/u.git" ]
  [ "${lines[1]}" = "s: https in the tool's own list, only used for the first clone" ]
  [ "$(entries "$GITSRC_LIST")" = "u git@github.com:me/u.git auto" ]
  grep -q 'https://github.com/me/s.git' "$GITSRC_DEFAULT_LIST"
}

@test "ssh: a default source's clone has its origin switched; the list keeps https" {
  yml "$GITSRC_DEFAULT_LIST" "https://github.com/me/s.git s"
  mkdir -p "$T/repos/s"
  git -C "$T/repos/s" init -q
  git -C "$T/repos/s" remote add origin https://github.com/me/s.git
  run gitsrc_ssh s
  [ "$output" = "s: origin -> git@github.com:me/s.git; the https URL of the tool's own list is only used for the first clone" ]
  grep -q 'https://github.com/me/s.git' "$GITSRC_DEFAULT_LIST"
  # and src list shows the clone's origin, what it pulls from
  gitsrc_collect
  run gitsrc_list_rows
  [[ "$output" == *"git@github.com:me/s.git"* ]]
  [[ "$output" != *"https://github.com/me/s.git"* ]]
}

@test "provides: core's containers/ is ui only (the test boxes are anfs-dev's), images/ and no machines" {
  local core
  core=$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)
  yml "$GITSRC_LIST" "$core core"
  GITSRC_DIRS="packages containers machines images skills spaces"
  GITSRC_LINK_LOCAL=true
  gitsrc_collect
  [[ " $(gitsrc_provides core) " == *" containers "* ]]
  [[ " $(gitsrc_provides core) " == *" images "* ]]
  [ "$(ls "$core/containers")" = ui ]
  [ -z "$(git -C "$core" ls-files machines)" ]
}

# --- your own repo (gitsrc_add_own, gitsrc_own_alias, gitsrc_own_repo) ----------------------------

# A bare remote whose declaration (sources.yml at its top) is stdin; prints its file:// URL
own_remote() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare "$bare"
  git init -q "$work"
  cat > "$work/sources.yml"
  git -C "$work" add -A
  git -C "$work" commit -qm init
  git -C "$work" push -q "$bare" HEAD:refs/heads/main
  git -C "$bare" symbolic-ref HEAD refs/heads/main
  echo "file://$bare"
}

@test "own: a URL's ssh and https forms are one (GitHub's path case-blind); a port and .git dropped" {
  for u in git@github.com:Rjay/anfs.git ssh://git@github.com/rjay/anfs https://github.com/rjay/anfs/; do
    gitsrc_url_norm "$u"; [ "$REPLY" = github.com/rjay/anfs ]
  done
  gitsrc_url_norm ssh://git@Host:2222/O/r.git; [ "$REPLY" = host/O/r ]
  gitsrc_url_norm file:///x/y.git; [ "$REPLY" = /x/y ]
}

@test "own: a git URL is cloned, then kept under the alias its own declaration gives it, priority 1" {
  local url
  url=$(own_remote me <<<"# mine
sources:
  me: {url: file://$T/remotes/me.git}
  other: {url: file:///x/other.git}")
  yml "$GITSRC_LIST" "file:///x/stack.git stack"
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = me ]
  [ -f "$T/repos/me/sources.yml" ]
  [ ! -e "$T/repos/user" ]
  [ "$(entries "$GITSRC_LIST")" = "$(printf 'me %s auto\nstack file:///x/stack.git auto' "$url")" ]
  [ "$(yq -r '.sources.me.priority' "$GITSRC_LIST")" = 1 ]
}

@test "own: the declaration may name the repo by its origin in another form (ssh for https)" {
  local url dir="$T/clone"
  url=$(own_remote me <<<"sources: {you: {url: 'git@github.com:You/Anfs.git'}}")
  git clone -q "$url" "$dir"
  git -C "$dir" remote set-url origin https://github.com/you/anfs
  gitsrc_own_alias "$dir" "$url"
  [ "$REPLY" = you ]
}

@test "own: a local path is listed where it is, under the alias its declaration gives that path" {
  local dir="$T/mine"
  mkdir -p "$dir"
  yml "$dir/sources.yml" "$dir mine"
  run gitsrc_add_own "$dir"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = mine ]
  [ "$(entries "$GITSRC_LIST" | head -1)" = "mine $dir auto" ]
  [ "$(readlink "$T/repos/mine")" = "$dir" ]
}

@test "own: a local path whose declaration names it only by its origin URL gets that alias" {
  local url dir="$T/clone"
  url=$(own_remote me <<<"sources: {you: {url: 'git@github.com:you/anfs'}}")
  git clone -q "$url" "$dir"
  git -C "$dir" remote set-url origin https://github.com/you/anfs.git
  run gitsrc_add_own "$dir"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = you ]
  [ "$(entries "$GITSRC_LIST" | head -1)" = "you $dir auto" ]
}

@test "own: a declaration that names no source for the repo: its repo's name (never user), with a warning" {
  local url
  url=$(own_remote me <<<"sources: {other: {url: 'file:///x/other.git'}}")
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = me ]
  [[ "$output" == *"lists no source for the repo itself"* ]]
  [ -f "$T/repos/me/sources.yml" ] && [ ! -e "$T/repos/user" ]
  [ "$(entries "$GITSRC_LIST" | head -1)" = "me $url auto" ]
}

@test "own: no declaration: its repo's name" {
  local url
  url=$(remote plain)
  run gitsrc_add_own "$url"
  [ "${lines[${#lines[@]}-1]}" = plain ]
  [ -f "$T/repos/plain/README" ]
}

@test "own: a declaration that names it user: its repo's name, that entry renamed (said, to commit); --as names it" {
  local url
  url=$(own_remote me <<<"sources: {user: {url: 'file://$T/remotes/me.git'}}")
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = me ]
  [ "$(yq -r '.sources | keys | join(" ")' "$T/repos/me/sources.yml")" = me ]
  [[ "$output" == *"its own list named it 'user', now 'me': commit"* ]]
  [ ! -e "$T/repos/user" ]
  run gitsrc_add_own "$(remote other)" mine
  [ "${lines[${#lines[@]}-1]}" = mine ]
  [ -d "$T/repos/mine" ] && [ ! -e "$T/repos/other" ]
  run gitsrc_add_own "$url" user
  [ "$status" -eq 64 ]
}

@test "own: its alias already cloned from the same repo: that clone is used, the new one dropped" {
  local url
  url=$(own_remote me <<<"sources: {me: {url: 'file://$T/remotes/me.git'}}")
  git clone -q "$url" "$T/repos/me"
  run gitsrc_add_own "$url"
  [ "${lines[${#lines[@]}-1]}" = me ]
  [ ! -e "$T/repos/user" ]
  [ -d "$T/repos/me/.git" ]
}

@test "own: its name taken by another repo: stops, saying what to do; nothing added" {
  local url
  url=$(own_remote me <<<"sources: {me: {url: 'file://$T/remotes/me.git'}}")
  git clone -q "$(remote other)" "$T/repos/me"
  run gitsrc_add_own "$url"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is not a clone of"*"--as <alias>"* ]]
  [ ! -e "$T/repos/user" ]
  not grep -qF "$url" "$GITSRC_LIST" 2>/dev/null
  # its declaration's name taken, the repo's name free: the clone made is taken back
  rm -rf "$T/remotes/me.git" "$T/work/me" "$T/repos/me"
  url=$(own_remote me <<<"sources: {you: {url: 'file://$T/remotes/me.git'}}")
  git clone -q "$(remote other2)" "$T/repos/you"
  run gitsrc_add_own "$url"
  [ "$status" -eq 1 ]
  [[ "$output" == *"names it 'you'"*"--as <alias>"* ]]
  [ ! -e "$T/repos/me" ]
  not grep -qF "$url" "$GITSRC_LIST" 2>/dev/null
}

@test "own: a rerun, the repo listed and cloned under its own alias already: that alias, no warning" {
  local url
  url=$(own_remote me <<<"sources: {me: {url: 'file://$T/remotes/me.git'}}")
  gitsrc_add_own "$url" >/dev/null 2>&1
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = me ]
  [[ "$output" != *"lists no source for the repo itself"* ]]
  [ ! -e "$T/repos/user" ]
  [ "$(entries "$GITSRC_LIST")" = "me file://$T/remotes/me.git auto" ]
  # the URL in another form (.git dropped, a trailing slash) is the same repo
  run gitsrc_add_own "${url%.git}/"
  [ "${lines[${#lines[@]}-1]}" = me ]
  [[ "$output" != *"lists no source"* ]]
  [ ! -e "$T/repos/user" ]
  [ "$(entries "$GITSRC_LIST")" = "me file://$T/remotes/me.git auto" ]
}

@test "own_repo: the machine's highest-priority source a bare name reaches; never a lower layer's; else none" {
  rm -f "$GITSRC_LIST"
  yml "$GITSRC_DEFAULT_LIST" "file:///s/core.git core"
  gitsrc_collect
  run gitsrc_own_repo
  [ "$status" -eq 1 ]
  yml "$GITSRC_LIST" "file:///x/a.git a" "file:///x/me.git me"
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = a ]
  yml "$GITSRC_LIST" "file:///x/a.git a" "file:///x/me.git me - 1"
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = me ]
  yml "$GITSRC_LIST" "file:///x/a.git a" "file:///x/me.git me explicit 1"
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = a ]
}

@test "linked: a git-URL source whose directory is a link is never pulled, by update or the automatic one" {
  local a
  a=$(remote a)
  # a checkout elsewhere (install.sh --sources, a local --repo whose declaration names it by URL)
  git clone -q "${a#file://}" "$T/checkout"
  yml "$GITSRC_LIST" "$a a"
  mkdir -p "$T/repos"
  ln -s "$T/checkout" "$T/repos/a"
  # a commit upstream the checkout must not get
  git -C "$T/work/a" commit -q --allow-empty -m later
  git -C "$T/work/a" push -q "${a#file://}" HEAD:refs/heads/main
  local head
  head=$(git -C "$T/checkout" rev-parse HEAD)

  run gitsrc_update
  [ "$status" -eq 0 ]
  [ "$output" = "Not pulling a: a link to $T/checkout (a local checkout)" ]
  [ "$(git -C "$T/checkout" rev-parse HEAD)" = "$head" ]
  [ -L "$T/repos/a" ]

  run gitsrc_update --auto a
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  gitsrc_linked a
  run gitsrc_update_stale
  [ -z "$output" ]
  [ "$(git -C "$T/checkout" rev-parse HEAD)" = "$head" ]
}

@test "linked: src list shows the link's path, src ssh leaves its origin alone" {
  mkdir -p "$T/checkout" "$T/repos"
  git -C "$T/checkout" init -q
  git -C "$T/checkout" remote add origin https://github.com/me/s.git
  yml "$GITSRC_DEFAULT_LIST" "https://github.com/me/s.git s"
  ln -s "$T/checkout" "$T/repos/s"
  gitsrc_collect
  run gitsrc_list_rows
  [[ "$output" == "s"$'\x1f'*$'\x1f'"$T/checkout"$'\x1f'"default"* ]]

  run gitsrc_ssh s
  [ "$output" = "s: a link to $T/checkout, not a clone: its origin is left alone" ]
  [ "$(git -C "$T/checkout" remote get-url origin)" = https://github.com/me/s.git ]
}
