#!/usr/bin/env bats
# lib/anfs/sources.sh (gitsrc_*): source lists, status, add/remove, update, ssh.
# Remotes are local bare repos reached through file:// URLs, so nothing touches the network.
# Run: bats packages/anfs/tests/

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL "${!CLAUDE@}"  # nor a run's (anfsd) or Claude Code's

setup() {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/sources.sh"
  # src list is a table, declared as anfs declares it, and running
  source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/table.sh"
  source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/cli.sh"
  cli_cmd "src list" "The sources" --table "$GITSRC_LIST_TABLE"
  CLI_COMMAND="src list"
  unset ANFS_JSON ANFS_TABLE
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg-cache"

  T="$BATS_TEST_TMPDIR"
  GITSRC_TOOL=tool
  GITSRC_USER_LIST="$T/config/user.list"
  GITSRC_SYSTEM_LIST="$T/config/system.list"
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

@test "collect: user entries first, alias dedup keeps the user one, alias defaults to basename" {
  printf 'file:///u/a.git  a\n# comment\n\nfile:///u/bee.git\n' > "$GITSRC_USER_LIST"
  printf 'file:///s/a.git  a\nfile:///s/c.git  c\n' > "$GITSRC_SYSTEM_LIST"
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "a bee c" ]
  [ "${GITSRC_URLS[0]}" = "file:///u/a.git" ]
  [ "$(gitsrc_index c)" = 2 ]
  [ "$(gitsrc_index nope)" = 9999 ]
}

@test "collect: an alias is the directory git clone would make (a trailing / too); none, no source" {
  printf 'file:///u/app/\nhttps://h/o/web.git/\ngit@h:o/api.git\nfile:///\n' > "$GITSRC_USER_LIST"
  gitsrc_collect
  [ "${GITSRC_NAMES[*]}" = "app web api" ]
  run gitsrc_add file:///x/one/
  [ "$output" = "Added source: file:///x/one/ (one)" ]
}

@test "sources.sh loads repo.sh from where it really lives, through a link" {
  local lib
  lib=$(cd "$BATS_TEST_DIRNAME/../home/.local/lib/anfs" && pwd)
  mkdir -p "$T/linked"
  ln -s "$lib/sources.sh" "$T/linked/sources.sh"
  run bash -c 'source "$1"; declare -F anfs_repo_clone' _ "$T/linked/sources.sh"
  [ "$status" -eq 0 ]
  [ "$output" = anfs_repo_clone ]
}

@test "collect: no lists at all is empty, not an error" {
  gitsrc_collect
  [ "${#GITSRC_NAMES[@]}" -eq 0 ]
}

@test "add: appends, --top prepends, duplicate URL is a no-op" {
  run gitsrc_add file:///x/one.git
  [ "$output" = "Added source: file:///x/one.git (one)" ]
  gitsrc_add --top file:///x/two.git second
  run gitsrc_add file:///x/one.git
  [ "$output" = "Source already exists: file:///x/one.git" ]
  [ "$(cat "$GITSRC_USER_LIST")" = "$(printf 'file:///x/two.git  second\nfile:///x/one.git  one')" ]
}

@test "add: local is reserved, named or taken from the URL (64)" {
  run gitsrc_add file:///x/one.git local
  [ "$status" -eq 64 ]
  [[ "$output" == *"'local' is reserved"* ]]
  run gitsrc_add file:///x/local.git
  [ "$status" -eq 64 ]
  [ ! -s "$GITSRC_USER_LIST" ]
}

@test "remove: by alias or URL; the system list is never edited" {
  printf 'file:///x/one.git  one\nfile:///x/two.git  two\n' > "$GITSRC_USER_LIST"
  printf 'file:///s/sys.git  sys\n' > "$GITSRC_SYSTEM_LIST"
  gitsrc_remove one
  gitsrc_remove file:///x/two.git
  [ ! -s "$GITSRC_USER_LIST" ]
  run gitsrc_remove sys
  [ "$status" -eq 1 ]
  [ "$output" = "Source not found in user list: sys (system.list is tool-managed)" ]
  grep -q sys "$GITSRC_SYSTEM_LIST"
}

@test "update clones, list shows clean/dirty/missing, dirty repos are skipped" {
  local a b
  a=$(remote a); b=$(remote b)
  printf '%s  a\n%s  b\n' "$a" "$b" > "$GITSRC_USER_LIST"
  printf 'file:///nowhere/c.git  c\n' > "$GITSRC_SYSTEM_LIST"

  gitsrc_update a b
  [ -d "$T/repos/a/.git" ] && [ -d "$T/repos/b/.git" ]
  [ -f "$T/cache/updated/a" ]

  echo change >> "$T/repos/b/README"
  CLI_COLUMNS=source,status,url,list,provides run gitsrc_list
  [ "${lines[0]}" = "a"$'\t'"clean"$'\t'"$a"$'\t'"user"$'\t'"-" ]
  [ "${lines[1]}" = "b"$'\t'"dirty"$'\t'"$b"$'\t'"user"$'\t'"-" ]
  [ "${lines[2]}" = "c"$'\t'"missing"$'\t'"file:///nowhere/c.git"$'\t'"system"$'\t'"-" ]
  # the default columns: where each stands (branch, ahead, behind, fetched: the clone src update made)
  run gitsrc_list
  [[ "${lines[0]}" == "a"$'\t'"clean"$'\t'"main"$'\t'"0"$'\t'"0"$'\t'*"s ago" ]]
  [ "${lines[2]}" = "c"$'\t'"missing"$'\t'"-"$'\t'"-"$'\t'"-"$'\t'"-" ]

  run gitsrc_update b
  [ "$status" -eq 1 ]
  [[ "$output" == *"Skipping b: has uncommitted changes"* ]]

  run gitsrc_update --auto a b
  [[ "$output" == *"Not updated (uncommitted changes): b"* ]]
}

@test "status: unpushed for commits the upstream lacks, no upstream for a branch tracking none" {
  local a
  a=$(remote a)
  printf '%s  a\n' "$a" > "$GITSRC_USER_LIST"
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
  echo "$a  a" > "$GITSRC_USER_LIST"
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
  printf '%s  a\n%s  b\n' "$a" "$b" > "$GITSRC_USER_LIST"
  # anfs_publish as anfs has it (events.sh), into a temp STATE
  ANFS_STATE_HOME="$T/state" HOME="$T/home"
  source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/events.sh"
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
  printf '%s  a\n%s  b\n' "$a" "$b" > "$GITSRC_USER_LIST"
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
  printf '%s  a\nfile://%s/missing.git  gone\n' "$a" "$T" > "$GITSRC_USER_LIST"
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
  echo "$T/mine  mine" > "$GITSRC_USER_LIST"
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
  echo "$T/mine  mine" > "$GITSRC_USER_LIST"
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
  run bash -c 'cd "$1/sub" && source "$2" && GITSRC_USER_LIST=$1/config/user.list GITSRC_REPOS_DIR=$1/repos gitsrc_add rel/ there' _ "$T" "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/sources.sh"
  [ "$status" -eq 0 ]
  grep -qxF "$T/sub/rel  there" "$GITSRC_USER_LIST"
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
  grep -q "^$T/other " "$GITSRC_USER_LIST"
  # not a directory: refused, not listed
  run gitsrc_add "$T/nope"
  [ "$status" -eq 1 ]
  [ "$output" = "tool: $T/nope is neither a git URL nor a directory" ]
  not grep -q nope "$GITSRC_USER_LIST"
}

@test "add, remove: no Error: lines; a usage error is 64 (anfs_fail when log.sh is loaded)" {
  run gitsrc_add
  [ "$status" -eq 64 ]
  [[ "$output" == "tool: src add needs a git URL"* ]]
  run gitsrc_remove
  [ "$status" -eq 64 ]
  source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/log.sh"
  ANFS_LOG=off CLI_TOOL=anfs
  run gitsrc_add file:///x/one.git local
  [ "$status" -eq 64 ]
  [[ "$output" == "anfs: 'local' is reserved"* ]]
  not grep -nE "(echo|printf)[^#]*[\"']Error[: ]" "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/sources.sh" "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/resolve.sh"
}

@test "provides: the GITSRC_DIRS a source has, shown by list" {
  mkdir -p "$T/repos/a/packages" "$T/repos/a/spaces" "$T/repos/b"
  printf 'file:///x/a.git  a\nfile:///x/b.git  b\n' > "$GITSRC_USER_LIST"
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
  # One directory per tool: images and networks are below machines/, so a source with either
  # provides machines, and a top-level images/ is nobody's
  mkdir -p "$T/repos/b/machines/images/x" "$T/repos/b/images"
  [ "$(gitsrc_provides b)" = "machines" ]
}

@test "ssh: rewrites user-list https entries; the system list is never edited, its URL only used to clone" {
  printf 'https://github.com/me/u.git  u\n' > "$GITSRC_USER_LIST"
  printf 'https://github.com/me/s.git  s\n' > "$GITSRC_SYSTEM_LIST"
  run gitsrc_ssh
  [ "${lines[0]}" = "u: user.list -> git@github.com:me/u.git" ]
  [ "${lines[1]}" = "s: https in system.list, only used for the first clone" ]
  grep -q '^git@github.com:me/u.git  u$' "$GITSRC_USER_LIST"
  grep -q '^https://github.com/me/s.git' "$GITSRC_SYSTEM_LIST"
}

@test "ssh: a system source's clone has its origin switched; the list keeps https" {
  printf 'https://github.com/me/s.git  s\n' > "$GITSRC_SYSTEM_LIST"
  mkdir -p "$T/repos/s"
  git -C "$T/repos/s" init -q
  git -C "$T/repos/s" remote add origin https://github.com/me/s.git
  run gitsrc_ssh s
  [ "$output" = "s: origin -> git@github.com:me/s.git; system.list's https URL is only used for the first clone" ]
  grep -q '^https://github.com/me/s.git' "$GITSRC_SYSTEM_LIST"
  # and src list shows the clone's origin, what it pulls from
  gitsrc_collect
  run gitsrc_list_file "$GITSRC_SYSTEM_LIST" system
  [[ "$output" == *"git@github.com:me/s.git"* ]]
  [[ "$output" != *"https://github.com/me/s.git"* ]]
}

@test "provides: core's containers/ is ui only (the test boxes are anfs-dev's), machines/ only images" {
  local core
  core=$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)
  echo "$core  core" > "$GITSRC_USER_LIST"
  GITSRC_DIRS="packages containers machines skills spaces"
  GITSRC_LINK_LOCAL=true
  gitsrc_collect
  [[ " $(gitsrc_provides core) " == *" containers "* ]]
  [[ " $(gitsrc_provides core) " == *" machines "* ]]
  [ "$(ls "$core/containers")" = ui ]
  [ -z "$(find "$core/machines" -mindepth 1 -maxdepth 1 ! -name images ! -name sizes.yml)" ]
}

# --- your own repo (gitsrc_add_own, gitsrc_own_alias, gitsrc_own_repo) ----------------------------

# A bare remote holding an anfs package whose user.list is stdin; prints its file:// URL
own_remote() {
  local bare="$T/remotes/$1.git" work="$T/work/$1"
  git init -q --bare "$bare"
  git init -q "$work"
  mkdir -p "$work/packages/anfs/home/.config/anfs"
  cat > "$work/packages/anfs/home/.config/anfs/user.list"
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

@test "own: a git URL is cloned, then kept under the alias its own list gives it" {
  local url
  url=$(own_remote me <<<"# mine
file://$T/remotes/me.git  me
file:///x/other.git  other")
  printf 'file:///x/stack.git  stack\n' > "$GITSRC_USER_LIST"
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = me ]
  [ -f "$T/repos/me/packages/anfs/home/.config/anfs/user.list" ]
  [ ! -e "$T/repos/user" ]
  [ "$(head -1 "$GITSRC_USER_LIST")" = "$url  me" ]
  not grep -q '  user$' "$GITSRC_USER_LIST"
  grep -qx 'file:///x/stack.git  stack' "$GITSRC_USER_LIST"
}

@test "own: the list may name the repo by its origin in another form (ssh for https)" {
  local url dir="$T/clone"
  url=$(own_remote me <<<"git@github.com:You/Anfs.git  you")
  git clone -q "$url" "$dir"
  git -C "$dir" remote set-url origin https://github.com/you/anfs
  gitsrc_own_alias "$dir" "$url"
  [ "$REPLY" = you ]
}

@test "own: a local path is listed where it is, under the alias its list gives that path" {
  local dir="$T/mine"
  mkdir -p "$dir/packages/anfs/home/.config/anfs"
  printf '%s  mine\n' "$dir" > "$dir/packages/anfs/home/.config/anfs/user.list"
  run gitsrc_add_own "$dir"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = mine ]
  [ "$(head -1 "$GITSRC_USER_LIST")" = "$dir  mine" ]
  [ "$(readlink "$T/repos/mine")" = "$dir" ]
}

@test "own: a local path whose list names it only by its origin URL gets that alias" {
  local url dir="$T/clone"
  url=$(own_remote me <<<"git@github.com:you/anfs  you")
  git clone -q "$url" "$dir"
  git -C "$dir" remote set-url origin https://github.com/you/anfs.git
  run gitsrc_add_own "$dir"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = you ]
  [ "$(head -1 "$GITSRC_USER_LIST")" = "$dir  you" ]
}

@test "own: a list that names no source for the repo: 'user', with a warning" {
  local url
  url=$(own_remote me <<<"file:///x/other.git  other")
  run gitsrc_add_own "$url"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = user ]
  [[ "$output" == *"lists no source for the repo itself"* ]]
  [ -d "$T/repos/user/packages/anfs" ]
  [ "$(head -1 "$GITSRC_USER_LIST")" = "$url  user" ]
}

@test "own: no anfs package (no user.list): 'user'" {
  local url
  url=$(remote plain)
  run gitsrc_add_own "$url"
  [ "${lines[${#lines[@]}-1]}" = user ]
  [ -f "$T/repos/user/README" ]
}

@test "own: its alias already cloned from the same repo: that clone is used, the new one dropped" {
  local url
  url=$(own_remote me <<<"file://$T/remotes/me.git  me")
  git clone -q "$url" "$T/repos/me"
  run gitsrc_add_own "$url"
  [ "${lines[${#lines[@]}-1]}" = me ]
  [ ! -e "$T/repos/user" ]
  [ -d "$T/repos/me/.git" ]
}

@test "own: its alias taken by another repo: kept as 'user', with a warning" {
  local url
  url=$(own_remote me <<<"file://$T/remotes/me.git  me")
  git clone -q "$(remote other)" "$T/repos/me"
  run gitsrc_add_own "$url"
  [ "${lines[${#lines[@]}-1]}" = user ]
  [[ "$output" == *"is not a clone of"* ]]
  [ -d "$T/repos/user/packages/anfs" ]
}

@test "own_repo: the source whose user.list is linked; else 'user' when listed; else none" {
  local url
  url=$(own_remote me <<<"file://$T/remotes/me.git  me")
  gitsrc_add_own "$url" >/dev/null 2>&1
  gitsrc_collect
  # a plain list: nothing is linked, and no 'user' source
  run gitsrc_own_repo
  [ "$status" -eq 1 ]
  cp "$T/repos/me/packages/anfs/home/.config/anfs/user.list" "$T/plain.list"
  ln -sf "$T/repos/me/packages/anfs/home/.config/anfs/user.list" "$GITSRC_USER_LIST"
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = me ]
  rm "$GITSRC_USER_LIST"
  printf 'file:///x/u.git  user\n' > "$GITSRC_USER_LIST"
  gitsrc_collect
  gitsrc_own_repo
  [ "$REPLY" = user ]
}

@test "linked: a git-URL source whose directory is a link is never pulled, by update or the automatic one" {
  local a
  a=$(remote a)
  # a checkout elsewhere (install.sh --sources, a local --repo whose list names it by URL)
  git clone -q "${a#file://}" "$T/checkout"
  printf '%s  a\n' "$a" > "$GITSRC_USER_LIST"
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
  printf 'https://github.com/me/s.git  s\n' > "$GITSRC_SYSTEM_LIST"
  ln -s "$T/checkout" "$T/repos/s"
  gitsrc_collect
  run gitsrc_list_file "$GITSRC_SYSTEM_LIST" system
  [[ "$output" == "s"$'\x1f'*$'\x1f'"$T/checkout"$'\x1f'"system"* ]]

  run gitsrc_ssh s
  [ "$output" = "s: a link to $T/checkout, not a clone: its origin is left alone" ]
  [ "$(git -C "$T/checkout" remote get-url origin)" = https://github.com/me/s.git ]
}
