#!/usr/bin/env bats
# lib/anfs/move.sh: a resource moves to another source with its history (format-patch, am), or in
# one commit when the replay would not reproduce it; the checks before (anfs_move_check) and the
# command's declaration. Sources are git repositories made here, with bare remotes over file://;
# no network, no real repository.
# Run: bats packages/core/tests/move.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ANFS_LOG=off
  _ANFS_SOURCES_DIR="$HOME/.local/share/anfs/sources"
  GITSRC_LIST="$T/machine.yml" GITSRC_DEFAULT_LIST="$T/default.yml"
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR" GITSRC_LINK_LOCAL=false
  printf 'organizations:\n' > "$GITSRC_LIST"
  CLI_TOOL=anfs
  # shellcheck source=/dev/null
  source "$lib/log.sh"
  source "$lib/sources.sh"
  source "$lib/resolve.sh"
  source "$lib/cli.sh"
  source "$lib/move.sh"
  S="$_ANFS_SOURCES_DIR"
  _ANFS_MOVE_MANIFEST=package.yml
}

# Organisations <org>..., in priority order (the first highest), resolve: auto: each's default
# source <org>/anfs a repository on main with one commit, pushed to a bare remote (its origin)
src() {
  local a
  for a in "$@"; do
    git init -q -b main "$S/$a/anfs"
    git -C "$S/$a/anfs" commit -q --allow-empty -m "init $a"
    git init -q --bare "$T/remotes/$a.git"
    git -C "$S/$a/anfs" remote add origin "file://$T/remotes/$a.git"
    git -C "$S/$a/anfs" push -q -u origin main 2>/dev/null
    printf '  %s: {resolve: auto, sources: {anfs: {origin: "file://%s"}}}\n' "$a" "$T/remotes/$a.git" >> "$GITSRC_LIST"
  done
}

# put <org> <path> [content]: a file in a source's working tree
put() { mkdir -p "$(dirname "$S/$1/anfs/$2")"; printf '%s\n' "${3:-$2}" > "$S/$1/anfs/$2"; }

# commit <org> <author> <date> <message>...: everything, as that author at that date (the
# committer date a day later, as an amend or a rebase leaves it)
commit() {
  local a="$1" who="$2" date="$3"
  shift 3
  git -C "$S/$a/anfs" add -A
  GIT_AUTHOR_NAME="$who" GIT_AUTHOR_EMAIL="$who@example.org" GIT_AUTHOR_DATE="$date" \
    GIT_COMMITTER_DATE="$(( ${date%% *} + 86400 )) ${date#* }" git -C "$S/$a/anfs" commit -q "${@/#/-m}"
}

# What a commit list must keep: author, author date, whole message
hist() { git -C "$S/$1/anfs" log --reverse --date=raw --format='%an <%ae>|%ad|%B' "${@:2}"; }
tree() { git -C "$S/$1/anfs" rev-parse "HEAD:$2"; }
clean() { [ -z "$(git -C "$S/$1/anfs" status --porcelain)" ]; }
state() { for a in "$@"; do git -C "$S/$a/anfs" rev-parse HEAD; git -C "$S/$a/anfs" status --porcelain; (cd "$S/$a/anfs" && find . -path ./.git -prune -o -print | LC_ALL=C sort); done; }
deps() { yq -r '.depends[]?' "$1/package.yml" 2>/dev/null || true; }

# A package with five commits: two authors a year apart, a commit that touches another package
# too, a rename inside, a binary file, a symlink, an executable, a CRLF file, a [wip] subject
five() {
  src a b
  put a packages/tool/package.yml "version: 0.1.0"
  put a packages/tool/home/rc one
  printf 'x\r\ny\r\n' > "$S/a/anfs/packages/tool/home/dos.txt"
  commit a alice "1700000000 +0100" "tool: first" "The body, two lines
of it."
  printf '\x00\x01\x02\xff' > "$S/a/anfs/packages/tool/home/blob.bin"
  ln -s rc "$S/a/anfs/packages/tool/home/link"
  printf '#!/bin/sh\necho hi\n' > "$S/a/anfs/packages/tool/home/run"
  chmod +x "$S/a/anfs/packages/tool/home/run"
  commit a alice "1700100000 +0100" "tool: binary, link, executable"
  put a packages/tool/home/rc two
  put a packages/other/package.yml "version: 0.1.0"
  commit a bob "1731700000 -0500" "[wip] tool and other"
  git -C "$S/a/anfs" mv packages/tool/home/rc packages/tool/home/rc2
  commit a bob "1731800000 -0500" "tool: rename"
  printf 'a\r\nb\r\n' > "$S/a/anfs/packages/tool/home/dos.txt"
  commit a alice "1731900000 +0100" "tool: crlf"
  git -C "$S/a/anfs" push -q origin main
  git -C "$S/b/anfs" push -q origin main
}

@test "a replay: every commit with its author, date and message; the tree; one commit out; clean; nothing pushed" {
  five
  local want t0 ra rb
  want=$(hist a HEAD -- packages/tool)
  t0=$(tree a packages/tool)
  ra=$(git -C "$T/remotes/a.git" rev-parse main) rb=$(git -C "$T/remotes/b.git" rev-parse main)

  anfs_move_tree packages a/tool b > "$T/out"
  [ "$ANFS_MOVE_METHOD" = replay ]
  [ "$ANFS_MOVE_COMMITS" = 5 ]
  [ "$(cat "$T/out")" = "moved packages/tool: a/anfs -> b/anfs, 5 commits replayed" ]
  [ "$(hist b HEAD~5..HEAD)" = "$want" ]
  [[ "$(hist b HEAD~5..HEAD)" == *"[wip] tool and other"* ]]
  [ "$(git -C "$S/b/anfs" log -5 --format='%at %ct' | awk '$1 != $2')" = "" ]
  [ "$(tree b packages/tool)" = "$t0" ]
  [ "$(git -C "$S/b/anfs" show HEAD:packages/tool/home/dos.txt | od -c | grep -c '\\r')" -ge 1 ]
  [ -x "$S/b/anfs/packages/tool/home/run" ] && [ -L "$S/b/anfs/packages/tool/home/link" ]
  [ -z "$(git -C "$S/b/anfs" log --format=%h -- packages/other)" ]
  [ ! -e "$S/a/anfs/packages/tool" ]
  [ "$(git -C "$S/a/anfs" log -1 --format=%s)" = "packages/tool: moved to b/anfs (replay, $(git -C "$S/b/anfs" rev-parse --short HEAD))" ]
  [ "$(git -C "$S/a/anfs" log -1 --format=%h --name-only | sed 1,2d | grep -vc '^packages/tool/')" = 0 ]
  clean a && clean b
  [ "$(git -C "$T/remotes/a.git" rev-parse main)" = "$ra" ]
  [ "$(git -C "$T/remotes/b.git" rev-parse main)" = "$rb" ]
}

@test "a history with two branches deleting the same file, merged, is copied in one commit naming its origin" {
  src a b
  put a packages/tool/package.yml "version: 0.1.0"
  put a packages/tool/home/x
  put a packages/tool/home/y
  commit a alice "1700000000 +0000" "tool"
  git -C "$S/a/anfs" checkout -q -b side
  git -C "$S/a/anfs" rm -q packages/tool/home/x
  put a packages/tool/home/z side
  commit a alice "1700000100 +0000" "drop x on a side"
  git -C "$S/a/anfs" checkout -q main
  git -C "$S/a/anfs" rm -q packages/tool/home/x
  put a packages/tool/home/y changed
  commit a bob "1700000200 +0000" "drop x on main"
  git -C "$S/a/anfs" merge -q --no-edit side
  local t0 sha n
  t0=$(tree a packages/tool) sha=$(git -C "$S/a/anfs" rev-parse HEAD) n=$(git -C "$S/b/anfs" rev-list --count HEAD)

  anfs_move_tree packages a/tool b > "$T/out"
  [ "$ANFS_MOVE_METHOD" = copy ]
  [[ "$ANFS_MOVE_WHY" == "git am failed: "* ]]
  [ "$(git -C "$S/b/anfs" rev-list --count HEAD)" = $((n + 1)) ]
  [ "$(tree b packages/tool)" = "$t0" ]
  run git -C "$S/b/anfs" log -1 --format=%B
  [[ "$output" == "packages/tool: moved from a/anfs"* ]]
  [[ "$output" == *"Copied from a/anfs (file://$T/remotes/a.git) at $sha"* ]]
  [[ "$output" == *"git log $sha -- packages/tool"* ]]
  [[ "$(cat "$T/out")" == *"copied in one commit (the replay failed: git am failed"*"its history stays in a/anfs" ]]
  [ ! -e "$S/a/anfs/.git/rebase-apply" ] && [ ! -e "$S/b/anfs/.git/rebase-apply" ]
  [ "$(git -C "$S/a/anfs" log -1 --format=%s)" = "packages/tool: moved to b/anfs (copy, $(git -C "$S/b/anfs" rev-parse --short HEAD))" ]
  clean a && clean b
}

@test "a message holding a diff line is copied; one holding a --- line is caught by the verification" {
  src a b c
  put a packages/tool/package.yml one
  commit a alice "1700000000 +0000" "tool" "see:
diff --git a/x b/x"
  put a packages/tool/package.yml two
  commit a alice "1700000100 +0000" "more"
  anfs_move_tree packages a/tool b > /dev/null
  [ "$ANFS_MOVE_METHOD" = copy ]
  [[ "$ANFS_MOVE_WHY" == "git am failed: "* ]]
  [ "$(git -C "$S/b/anfs" log --format=%s | head -1)" = "packages/tool: moved from a/anfs" ]

  put b packages/dash/package.yml one
  commit b alice "1700000000 +0000" "dash" "a body

---
cut here"
  run anfs_move_tree -n packages b/dash c
  [[ "$output" == *"replay"$'\t'"would copy: the replay changed the message: "*" dash"* ]]
  anfs_move_tree packages b/dash c > /dev/null
  [ "$ANFS_MOVE_METHOD" = copy ]
  [[ "$ANFS_MOVE_WHY" == "the replay changed the message: "*" dash" ]]
  [[ "$(git -C "$S/c/anfs" log -1 --format=%B)" == *"The history was not replayed: the replay changed the message"* ]]
  [ -z "$(git -C "$S/c/anfs" log --format=%s | grep -x dash || true)" ]
}

@test "the real am failing after a good trial: the destination back at its HEAD, no rebase-apply, then a copy" {
  five
  local head real
  head=$(git -C "$S/b/anfs" rev-parse HEAD) real=$(command -v git)
  mkdir -p "$T/bin"
  # the second am applies its first patch twice: one commit in, then a failure that leaves
  # rebase-apply behind
  cat > "$T/bin/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == am ]]; then
    n=\$(( \$(cat "$T/ams" 2>/dev/null || echo 0) + 1 )); echo \$n > "$T/ams"
    if [[ \$n == 2 ]]; then
      args=() first=""
      for x in "\$@"; do
        if [[ "\$x" == *.patch ]]; then [[ -n "\$first" ]] || first="\$x"; else args+=("\$x"); fi
      done
      exec "$real" "\${args[@]}" "\$first" "\$first"
    fi
  fi
done
exec "$real" "\$@"
EOF
  chmod +x "$T/bin/git"
  PATH="$T/bin:$PATH"
  hash -r
  anfs_move_tree packages a/tool b > /dev/null
  [ "$(cat "$T/ams")" -ge 2 ]  # the trial, the real one (then its --abort)
  [ "$ANFS_MOVE_METHOD" = copy ]
  [[ "$ANFS_MOVE_WHY" == "git am failed in b/anfs: "* ]]
  [ ! -e "$S/b/anfs/.git/rebase-apply" ]
  [ "$(git -C "$S/b/anfs" rev-parse HEAD~1)" = "$head" ]
  clean a && clean b
}

@test "a destination pre-applypatch hook that refuses does not stop a replay" {
  five
  printf '#!/bin/sh\nexit 1\n' > "$S/b/anfs/.git/hooks/pre-applypatch"
  chmod +x "$S/b/anfs/.git/hooks/pre-applypatch"
  anfs_move_tree packages a/tool b > /dev/null
  [ "$ANFS_MOVE_METHOD" = replay ]
}

@test "dirty elsewhere: refused naming both, -f goes past and commits only the path" {
  five
  put a stray
  put b packages/x/package.yml
  git -C "$S/b/anfs" add packages/x/package.yml && git -C "$S/b/anfs" commit -qm x
  put b packages/x/package.yml changed
  run anfs_move_check packages a/tool b deps
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"$'\t'"repository"$'\t'"uncommitted changes in a/anfs: ?? stray"* ]]
  [[ "$output" == *"refused"$'\t'"repository"$'\t'"uncommitted changes in b/anfs:  M packages/x/package.yml"* ]]
  run anfs_move_check -f packages a/tool b deps
  [ "$status" -eq 0 ]
  [[ "$output" == *"forced"$'\t'"repository"* ]]

  anfs_move_tree packages a/tool b > /dev/null
  [ "$ANFS_MOVE_METHOD" = replay ]
  [ "$(git -C "$S/a/anfs" status --porcelain)" = "?? stray" ]
  [ "$(git -C "$S/b/anfs" status --porcelain)" = " M packages/x/package.yml" ]
  [ -z "$(git -C "$S/b/anfs" log -5 --name-only --format= | grep -v '^packages/tool/' | grep . || true)" ]
}

@test "a staged change in the destination under -f: a copy, said; a change inside the path: never" {
  five
  put b staged
  git -C "$S/b/anfs" add staged
  anfs_move_tree packages a/tool b > /dev/null
  [ "$ANFS_MOVE_METHOD" = copy ]
  [ "$ANFS_MOVE_WHY" = "b/anfs has staged changes (git am needs a clean index)" ]
  [ "$(git -C "$S/b/anfs" status --porcelain)" = "A  staged" ]

  five_again() { put b packages/new/package.yml; commit b bob "1700000000 +0000" new; }
  five_again
  put b packages/new/extra
  run anfs_move_check packages b/new a
  [ "$status" -eq 2 ]
  [[ "$output" == *"refused"$'\t'"package"$'\t'"uncommitted changes in b/anfs/packages/new (?? packages/new/extra)"* ]]
  run anfs_move_check -f packages b/new a
  [ "$status" -eq 2 ]
}

@test "the path taken in the destination, by a directory, a tracked file or a file on the way: never, nothing changed" {
  five
  local before
  mkdir -p "$S/b/anfs/packages/tool"
  before=$(state a b)
  run anfs_move_check -f packages a/tool b
  [ "$status" -eq 2 ]
  [[ "$output" == *"refused"$'\t'"destination"$'\t'"b/anfs already has packages/tool"* ]]
  [ "$(state a b)" = "$before" ]
  rm -r "$S/b/anfs/packages"

  printf x > "$S/b/anfs/packages"
  run anfs_move_check -f packages a/tool b
  [ "$status" -eq 2 ]
  [[ "$output" == *"b/anfs has a file on the way: packages"* ]]
  rm "$S/b/anfs/packages"

  put b packages/tool x
  git -C "$S/b/anfs" add packages/tool && git -C "$S/b/anfs" commit -qm f && git -C "$S/b/anfs" rm -q --cached packages/tool
  git -C "$S/b/anfs" commit -qm "untrack" && git -C "$S/b/anfs" add -f packages/tool && rm "$S/b/anfs/packages/tool"
  run anfs_move_check -f packages a/tool b
  [ "$status" -eq 2 ]
  [[ "$output" == *"b/anfs tracks files at packages/tool"* ]]
}

@test "not a source, not git, the same source, missing, a bare name, a detached HEAD, a rebase: never" {
  five
  run anfs_move_check packages tool b
  [ "$status" -eq 2 ] && [[ "$output" == *"'tool' is not qualified"* ]]
  run anfs_move_check packages a/tool nosuch
  [ "$status" -eq 2 ] && [[ "$output" == *"nosuch/anfs is not a configured source (anfs source list)"* ]]
  run anfs_move_check packages a/tool a
  [ "$status" -eq 2 ] && [[ "$output" == *"a/tool is already in a/anfs"* ]]
  run anfs_move_check packages a/nope b
  [ "$status" -eq 2 ] && [[ "$output" == *"a/anfs has no packages/nope"* ]]
  mkdir -p "$S/plain/anfs"
  printf '  plain: {sources: {anfs: {origin: "/x/plain"}}}\n' >> "$GITSRC_LIST"
  run anfs_move_check packages a/tool plain
  [ "$status" -eq 2 ] && [[ "$output" == *"plain/anfs is a local directory, not a git repository: it has no history to carry"* ]]
  git -C "$S/b/anfs" checkout -q --detach
  run anfs_move_check packages a/tool b
  [ "$status" -eq 2 ] && [[ "$output" == *"b/anfs: it is on no branch (a detached HEAD"* ]]
  git -C "$S/b/anfs" checkout -q main
  mkdir -p "$S/b/anfs/.git/rebase-merge"
  run anfs_move_check -f packages a/tool b
  [ "$status" -eq 2 ] && [[ "$output" == *"b/anfs: a rebase is in progress"* ]]
}

@test "dependents and dependencies, by position: up hides it from those below; qualified never resolves" {
  src a b c
  put c packages/y/package.yml "version: 1"
  put b packages/x/package.yml "depends: [y]"
  commit c t "1700000000 +0000" y
  commit b t "1700000000 +0000" x
  # a has no packages/ yet: positions still right
  run anfs_move_check packages c/y a deps
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"$'\t'"dependents"$'\t'"b/x depends on y: after the move no source at or below b/anfs has it (~/.local/share/anfs/sources/b/anfs/packages/x/package.yml)"* ]]
  run anfs_move_check packages c/y b deps
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"$'\t'"dependents"* ]]

  put b packages/x/package.yml "depends: [c/y]"
  commit b t "1700000000 +0000" qualified
  run anfs_move_check packages c/y b deps
  [ "$status" -eq 1 ]
  [[ "$output" == *"b/x depends on c/y, which names c: it never resolves after the move"* ]]
  run anfs_move_check -f packages c/y b deps
  [ "$status" -eq 0 ]
  [[ "$output" == *"forced"$'\t'"dependents"* ]]

  # its own: z in a needs w, which only b has; moved down to c it loses it
  put b packages/w/package.yml "version: 1"
  put a packages/z/package.yml "depends: [w]"
  commit b t "1700000000 +0000" w
  commit a t "1700000000 +0000" z
  run anfs_move_check packages a/z c deps
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"$'\t'"dependencies"$'\t'"a/z depends on w, which does not resolve from c/anfs down"* ]]
  run anfs_move_check packages a/z b deps
  [ "$status" -eq 0 ]
}

@test "layers: the order before and after is a note" {
  src a b c
  put a packages/git/package.yml one
  put c packages/git/package.yml two
  commit a t "1700000000 +0000" a
  commit c t "1700000000 +0000" c
  _ANFS_RESOLVE_LAYERS=true
  run anfs_move_check packages c/git b deps
  [ "$status" -eq 0 ]
  [[ "$output" == *"note"$'\t'"layers"$'\t'"git: a/anfs, c/anfs -> a/anfs, b/anfs"* ]]
}

@test "nested: a space and the one under it move as one; a dependent on the inner one is found" {
  src a b
  _ANFS_NAME_NEST=true _ANFS_RESOLVE_MARKER=space.yml
  sdeps() { yq -r '.depends[]?' "$1/space.yml" 2>/dev/null || true; }
  put a spaces/space.yml "{}"
  put a spaces/tech/web/space.yml "{}"
  put a spaces/tech/web/api/space.yml "{}"
  put a spaces/tech/web/api/notes.md
  put a spaces/ops/space.yml "depends: [a/tech/web/api]"
  commit a t "1700000000 +0000" spaces
  run anfs_move_check spaces a/tech/web b sdeps
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/ops depends on a/tech/web/api, which names a: it never resolves after the move (~/.local/share/anfs/sources/a/anfs/spaces/ops/space.yml)"* ]]
  anfs_move_tree spaces a/tech/web b > /dev/null
  [ "$ANFS_MOVE_METHOD" = replay ]
  [ -f "$S/b/anfs/spaces/tech/web/api/notes.md" ] && [ -f "$S/b/anfs/spaces/tech/web/space.yml" ]
  [ ! -e "$S/a/anfs/spaces/tech" ]
  run anfs_move_check spaces a b sdeps
  [ "$status" -eq 2 ] && [[ "$output" == *"'a' is not qualified"* ]]
}

@test "a stack that names it, as a string or a map key: refused, the file named" {
  src a b
  put a packages/tool/package.yml one
  put b stacks/s/stack.yml "packages: [a/tool, x]"
  put a stacks/m/stack.yml "packages:
  - a/tool: {}"
  commit a t "1700000000 +0000" a
  commit b t "1700000000 +0000" b
  run anfs_move_check packages a/tool b
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"$'\t'"stacks"$'\t'"~/.local/share/anfs/sources/b/anfs/stacks/s/stack.yml names a/tool"* ]]
  [[ "$output" == *"sources/a/anfs/stacks/m/stack.yml names a/tool"* ]]
}

@test "ignored files go with it; nothing is left at the origin's path" {
  five
  echo .DS_Store > "$S/a/anfs/.gitignore" && echo .DS_Store > "$S/b/anfs/.gitignore"
  commit a t "1700000000 +0000" ignore
  commit b t "1700000000 +0000" ignore
  touch "$S/a/anfs/packages/tool/home/.DS_Store"
  anfs_move_tree packages a/tool b > /dev/null
  [ -f "$S/b/anfs/packages/tool/home/.DS_Store" ]
  [ ! -e "$S/a/anfs/packages/tool" ]
  clean a && clean b
}

@test "a hook that refuses the origin's commit: both back as they were, 1" {
  five
  local before
  before=$(state a b)
  printf '#!/bin/sh\nexit 1\n' > "$S/a/anfs/.git/hooks/pre-commit"
  chmod +x "$S/a/anfs/.git/hooks/pre-commit"
  run anfs_move_tree packages a/tool b
  [ "$status" -eq 1 ]
  [[ "$output" == *"the commit in a/anfs failed"* ]]
  [ "$(state a b)" = "$before" ]
}

@test "-n: the checks, the commits and whether the replay works; nothing changes" {
  five
  local before
  before=$(state a b)
  run anfs_move_check packages a/tool b deps
  [ "$status" -eq 0 ]
  [[ "$output" == "ok"$'\t'"package"$'\t'"a/anfs/packages/tool"* ]]
  [[ "$output" == *"note"$'\t'"commits"$'\t'"one or more in b/anfs (on main), one in a/anfs (on main); nothing is pushed" ]]
  run anfs_move_tree -n packages a/tool b
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "commits"$'\t'"5 to replay from a/anfs" ]
  [[ "${lines[1]}" == "  "*" 2023-11-14 alice tool: first" ]]
  [ "${lines[6]}" = "replay"$'\t'"ok" ]
  [ "$(state a b)" = "$before" ]
}

@test "anfs_move_cli declares move with -f and -n (--changes), the tool's kind and a source; the implied noun names it" {
  cli_cmd() { printf '%s\n' "$@"; }
  run anfs_move_cli package package
  [ "${lines[0]}" = move ]
  [[ "$output" == *"--opt"$'\n'"-f --force: "* ]]
  [[ "$output" == *"--opt"$'\n'"-n --dry-run: "* ]]
  [[ "$output" == *"--arg"$'\n'"package"$'\n'"--arg"$'\n'"source"$'\n'"--changes" ]]
  CLI_NOUN=package run anfs_move_cli package package
  [ "${lines[0]}" = "package move" ]
}
