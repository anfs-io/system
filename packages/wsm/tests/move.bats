#!/usr/bin/env bats
# wsm move: a space and the spaces under it go to another source with their history
# (lib/anfs/move.sh); when installed, the directory under the root moves in one rename (clones
# and the user's files untouched, a source: entry's link too) and the links are made again from
# the new source.
# The sources are git repositories made here.
# Run: bats packages/wsm/tests/move.bats

load helper
setup() {
  wsm_setup
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  ROOT="$SPACES"
  OUT=$(cd -P "$(mksource out)" && pwd -P)
  APP=$(mkbare app)
  mksource a >/dev/null
  mksource b >/dev/null
  space_def a <<<'{}'
  space_def a tech/web <<EOF
repositories: [{url: "file://$APP", path: repos/app}, {source: out}]
EOF
  space_file a tech/web/notes.md
  space_def a tech/web/api <<<'{}'
  space_file a tech/web/api/api.md
  space_def a ops <<<'{}'
  commit_all a
  commit_all b
}

# Everything in source <a> committed
commit_all() {
  local d="$BATS_TEST_TMPDIR/srcs/$1"
  [[ -d "$d/.git" ]] || git -C "$d" init -q -b main
  git -C "$d" add -A
  git -C "$d" commit -q --allow-empty -m "${2:-spaces}"
}
heads() { local a; for a in a b; do git -C "$BATS_TEST_TMPDIR/srcs/$a" rev-parse HEAD; git -C "$BATS_TEST_TMPDIR/srcs/$a" status --porcelain; done; }
spaces_tree() {
  (cd "$ROOT" 2>/dev/null && find . -path '*/.git' -prune -o -print | LC_ALL=C sort | while IFS= read -r p; do
    if [[ -L "$p" ]]; then echo "$p -> $(readlink "$p")"; else echo "$p"; fi
  done)
}
inode() { ls -id "$1" | awk '{print $1}'; }

@test "an installed space with one under it: the directory moves whole, the links are made again from b" {
  wsm install -y a/tech/web/ >/dev/null
  echo mine > "$ROOT/a/spaces/tech/web/mine.txt"
  echo scratch > "$ROOT/a/spaces/tech/web/repos/app/untracked"
  local head st ino
  head=$(git -C "$ROOT/a/spaces/tech/web/repos/app" rev-parse HEAD)
  st=$(git -C "$ROOT/a/spaces/tech/web/repos/app" status --porcelain)
  ino=$(inode "$ROOT/a/spaces/tech/web/repos/app")

  run wsm move a/tech/web b
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved spaces/tech/web: a/anfs -> b/anfs, 1 commit replayed"* ]]
  [ ! -e "$ROOT/a/spaces/tech" ]
  # a's root, installed with it (anfs-imyze R13), stays
  [ -L "$ROOT/a/spaces/space.yml" ]
  [ "$(git -C "$ROOT/b/spaces/tech/web/repos/app" rev-parse HEAD)" = "$head" ]
  [ "$(git -C "$ROOT/b/spaces/tech/web/repos/app" status --porcelain)" = "$st" ]
  [ "$(inode "$ROOT/b/spaces/tech/web/repos/app")" = "$ino" ]
  [ "$(cat "$ROOT/b/spaces/tech/web/mine.txt")" = mine ]
  [[ "$(readlink "$ROOT/b/spaces/tech/web/notes.md")" == *"/srcs/b/spaces/tech/web/notes.md" || "$(readlink "$ROOT/b/spaces/tech/web/notes.md")" == *"/sources/b/spaces/tech/web/notes.md" ]]
  [[ "$(readlink "$ROOT/b/spaces/tech/web/space.yml")" == /* ]]
  [ "$(cat "$ROOT/b/spaces/tech/web/api/api.md")" = tech/web/api/api.md ]
  [ "$(cd "$ROOT/b/spaces/tech/web/out" && pwd -P)" = "$OUT" ]
  [ "$(ls_field b/tech/web status)" = ok ]
  [ "$(ls_field b/tech/web/api status)" = ok ]
  [ -z "$(wsm ls --json | yq -p json -r '.[] | select(.space | test("^a/tech")) | .space')" ]
}

@test "a space's id travels with it: the same ids after the move" {
  local web api
  web=$(space_id a/tech/web) api=$(space_id a/tech/web/api)
  [[ "$web" =~ ^[a-z2-7]{10}$ ]]
  run wsm move a/tech/web b
  [ "$status" -eq 0 ]
  [ "$(space_id b/tech/web)" = "$web" ]
  [ "$(space_id b/tech/web/api)" = "$api" ]
}

@test "a clone's linked worktree elsewhere still works after the move" {
  wsm install -y a/tech/web/ >/dev/null
  git -C "$ROOT/a/spaces/tech/web/repos/app" worktree add -q "$T/wt" -b side
  run wsm move a/tech/web b
  [ "$status" -eq 0 ]
  [[ "$output" == *"worktrees repaired: repos/app"* ]]
  git -C "$T/wt" status >/dev/null
  [ "$(git -C "$T/wt" rev-parse --git-common-dir)" = "$ROOT/b/spaces/tech/web/repos/app/.git" ]
}

@test "events: remove with the old ids, install with the new" {
  wsm install -y a/tech/web/ >/dev/null
  local calls="$T/calls" reg="$XDG_STATE_HOME/anfs/callbacks/wsm.yml"
  mkdir -p "$T/bin" "${reg%/*}"
  printf '#!/bin/sh\necho "$*" >> "%s"\n' "$calls" > "$T/bin/listener"
  chmod +x "$T/bin/listener"
  PATH="$T/bin:$PATH"
  printf 'test/listener: listener heard\n' > "$reg"
  run wsm move a/tech/web b
  [ "$status" -eq 0 ]
  [ "$(cat "$calls")" = "heard space.removed a/tech/web a/tech/web/api"$'\n'"heard space.installed b/tech/web b/tech/web/api" ]
}

@test "refusals: the root space, a bare path, the place taken under the root, a wrong link" {
  run wsm move a b
  [ "$status" -eq 64 ] && [[ "$output" == *"a is a source's root space"* ]]
  run wsm move tech/web b
  [ "$status" -eq 64 ] && [[ "$output" == *"'tech/web' names no organisation"* ]]

  wsm install -y a/tech/web/ >/dev/null
  mkdir -p "$ROOT/b/spaces/tech/web"
  local before
  before=$(heads)
  run wsm move a/tech/web b
  [ "$status" -eq 1 ] && [[ "$output" == *"/b/spaces/tech/web is there already"* ]]
  [ "$(heads)" = "$before" ]
  rm -r "$ROOT/b/spaces"

  ln -sfn /nowhere "$ROOT/a/spaces/tech/web/notes.md"
  run wsm move a/tech/web b
  [ "$status" -eq 1 ] && [[ "$output" == *"a/tech/web: 1 wrong (wsm install -f a/tech/web first"* ]]
  [ "$(heads)" = "$before" ]
}

@test "not installed: only the source moves; nothing appears under the root" {
  run wsm move a/tech/web b
  [ "$status" -eq 0 ]
  [[ "$output" == *"not installed: wsm install b/tech/web links it"* ]]
  [ -f "$BATS_TEST_TMPDIR/srcs/b/spaces/tech/web/api/space.yml" ]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/a/spaces/tech" ]
  [ ! -e "$ROOT" ]
}

@test "-n: the checks, the commits and wsm's steps; nothing changes" {
  wsm install -y a/tech/web/ >/dev/null
  local before tree
  before=$(heads) tree=$(spaces_tree)
  run wsm move -n a/tech/web b
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"$'\t'"space"$'\t'"a/anfs/spaces/tech/web"* ]]
  [[ "$output" == *"replay"$'\t'"ok"* ]]
  [[ "$output" == *"move     ~/.local/share/anfs/organizations/a/spaces/tech/web -> ~/.local/share/anfs/organizations/b/spaces/tech/web (1 clone inside, untouched)"* ]]
  [[ "$output" == *"relink   a/tech/web: "*" links; a/tech/web/api: 2 links"* ]]
  [[ "$output" == *"events   wsm remove a/tech/web a/tech/web/api; install b/tech/web b/tech/web/api"* ]]
  [ "$(heads)" = "$before" ]
  [ "$(spaces_tree)" = "$tree" ]
}

@test "into another source and out again: the id follows its mount (a/mk/...), the directory too" {
  # a's other source a/mk, its checkout beside a's files (not a's: excluded from a's git)
  echo /mk/ >> "$BATS_TEST_TMPDIR/srcs/a/.git/info/exclude"
  mksource a/mk >/dev/null
  commit_all a/mk
  wsm install -y a/tech/web/ >/dev/null
  echo mine > "$ROOT/a/spaces/tech/web/mine.txt"
  run wsm move a/tech/web a/mk
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved spaces/tech/web: a/anfs -> a/mk"* ]]
  [ -f "$BATS_TEST_TMPDIR/srcs/a/mk/spaces/tech/web/space.yml" ]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/a/spaces/tech/web" ]
  [ ! -e "$ROOT/a/spaces/tech" ]
  [ "$(cat "$ROOT/a/spaces/mk/tech/web/mine.txt")" = mine ]
  [ "$(ls_field a/mk/tech/web status)" = ok ]
  [ "$(ls_field a/mk/tech/web/api status)" = ok ]
  # out of it, to another organisation: the other source's label leaves the id
  run wsm move a/mk/tech/web b
  [ "$status" -eq 0 ]
  [[ "$output" == *"moved spaces/tech/web: a/mk -> b/anfs"* ]]
  [ ! -e "$ROOT/a/spaces/mk/tech" ]
  [ "$(cat "$ROOT/b/spaces/tech/web/mine.txt")" = mine ]
  [ "$(ls_field b/tech/web status)" = ok ]
  [ -z "$(wsm ls --json | yq -p json -r '.[] | select(.space | test("^a/(mk/)?tech")) | .space')" ]
}

@test "a depth-changing move: the space's source-skill links resolve again after it (a -> a/mk -> b)" {
  echo /mk/ >> "$BATS_TEST_TMPDIR/srcs/a/.git/info/exclude"
  mksource a/mk >/dev/null
  commit_all a/mk
  # an agent ppm installed (ai/tool, meta.agent: tool) and a source's skill lib/hello; skills a stub
  mksource ai >/dev/null
  mkdir -p "$T/srcs/ai/packages/tool" "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai" "$T/bin"
  printf 'meta:\n  agent: tool\n' > "$T/srcs/ai/packages/tool/package.yml"
  echo 'version: 0.1.0' > "$XDG_STATE_HOME/anfs/tools/ppm/installed/ai/tool.yml"
  printf '#!/usr/bin/env bash\n[[ "$1" == list ]] && echo "[]"\nexit 0\n' > "$T/bin/skills"
  chmod +x "$T/bin/skills"
  export PATH="$T/bin:$PATH"
  mksource lib >/dev/null
  mkdir -p "$T/srcs/lib/skills/hello"
  printf -- '---\nname: hello\ndescription: t\n---\n' > "$T/srcs/lib/skills/hello/SKILL.md"
  yq -i '.psm.skills = ["lib/hello"]' "$T/srcs/a/spaces/tech/web/space.yml"
  commit_all a skills
  local want
  want=$(cd -P "$T/srcs/lib/skills/hello" && pwd)
  wsm install -y a/tech/web/ >/dev/null
  [ "$(cd -P "$ROOT/a/spaces/tech/web/.agents/skills/hello" && pwd)" = "$want" ]
  run wsm move a/tech/web a/mk
  [ "$status" -eq 0 ]
  [ "$(cd -P "$ROOT/a/spaces/mk/tech/web/.agents/skills/hello" && pwd)" = "$want" ]
  [ "$(wsm skill ls a/mk/tech/web --json | yq -p json -r '.[] | select(.skill == "a/mk/tech/web/hello") | .status')" = ok ]
  run wsm move a/mk/tech/web b
  [ "$status" -eq 0 ]
  [ "$(cd -P "$ROOT/b/spaces/tech/web/.agents/skills/hello" && pwd)" = "$want" ]
  [ "$(wsm skill ls b/tech/web --json | yq -p json -r '.[] | select(.skill == "b/tech/web/hello") | .status')" = ok ]
}
