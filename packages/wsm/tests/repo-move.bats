#!/usr/bin/env bats
# wsm repo move <repository> <space>: the entry leaves one space.yml for the other as text (its
# comments and keys with it, both files checked against yq's reading), the clone follows in one
# rename with its work inside (uncommitted changes, a stash, a branch not pushed, a worktree,
# repaired), a source: entry is anfs source's and never moved (anfs-pdmzq); the jobs that record the clone get
# its new path. As mv (anfs-u4xd4): silent when done, -v says each step as it is done, -n each
# step and changes nothing, -i asks first (without a terminal: 77). Nothing is committed but with
# --commit: the sources edited are said (commit.sh's next:).
# The fixture is the anfs space's shape: an organisation whose default source's root space
# declares its repositories (flow maps, comments, source: entries) and a new sub-space, marketing,
# as wsm create writes it (repositories: []).
# Run: bats packages/wsm/tests/repo-move.bats

bats_require_minimum_version 1.5.0
load helper
setup() {
  wsm_setup
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  WORK="$ANFS_DATA_HOME/jobs"  # the jobs home, XDG's (job.sh's anfs_jobs_home)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  SRCS="$HOME/.local/share/anfs/sources"
  ROOT="$SPACES"
  DOCS=$(mkbare docs) WEB=$(mkbare website)
  # anfs (its default source holds the spaces) and anfs/kernel, a git checkout
  mkdir -p "$T/srcs/anfs/spaces/marketing" "$T/srcs/kernel" "$HOME/.config/anfs" "$SRCS/anfs"
  git -C "$T/srcs/kernel" init -q -b main
  echo kernel > "$T/srcs/kernel/README"
  git -C "$T/srcs/kernel" add -A && git -C "$T/srcs/kernel" commit -q -m kernel
  printf 'organizations:\n  anfs:\n    resolve: auto\n    sources:\n      anfs: {origin: "%s"}\n      kernel: {origin: "%s"}\n' "$T/srcs/anfs" "$T/srcs/kernel" > "$HOME/.config/anfs/machine.yml"
  ln -s "$T/srcs/anfs" "$SRCS/anfs/anfs"
  ln -s "$T/srcs/kernel" "$SRCS/anfs/kernel"
  ROOTYML="$T/srcs/anfs/spaces/space.yml" MKYML="$T/srcs/anfs/spaces/marketing/space.yml"
  cat > "$ROOTYML" <<EOF
id: tkj76y3nfx
# docs is the space's docs store; the kernel is linked in
repositories:
  - url: file://$DOCS
  - url: file://$WEB
  - {source: anfs/kernel}

# dsm: the space's docs store
dsm:
  stores:
    docs: docs

# The guard
agm:
  hooks:
    before-edit:
      guard:
        level: block
        except: [events]
anfsd:
  routes:
    - {name: fix, on: {type: report.created},
       wake: coordinator, job: {repos: [kernel]}}
EOF
  cat > "$MKYML" <<'EOF'
# anfs/marketing: `wsm install anfs/marketing` links this directory's files into ~/.local/share/anfs/spaces/anfs/marketing
id: hw276xomqt                 # this space's id: never change it (wsm show says it; the event log is filed by it)
repositories: []
#  - url: git@github.com:you/thing
#    path: repos/thing     # optional: git's name for it
# Then one block per package that reads a part, keyed by the package (wsm help spaces): psm's
EOF
  git -C "$T/srcs/anfs" init -q -b main
  git -C "$T/srcs/anfs" add -A && git -C "$T/srcs/anfs" commit -q -m spaces
  wsm install -y anfs/ >/dev/null 2>&1
  W="$ROOT/anfs/website"
}

# The clone's work: an uncommitted change, an untracked file, a stash, a branch not pushed, and a
# worktree of it in a job (agm job's .job.yml recording the clone as its origin)
dirty_clone() {
  echo changed >> "$W/README"
  echo stashed > "$W/stash.txt"
  git -C "$W" add stash.txt && git -C "$W" stash -q
  git -C "$W" branch -q local-only
  git -C "$W" commit -q --allow-empty -m "not pushed"
  echo untracked > "$W/new.txt"
  mkdir -p "$WORK/j1"
  git -C "$W" worktree add -q -b j1 "$WORK/j1/website" HEAD
  printf 'branch: j1\nnumber: 1\nrepos:\n  - {name: website, origin: "%s", base: x, main: main}\n' "$W" > "$WORK/j1/.job.yml"
}
# What git says of a clone: HEAD, status, stashes, branches
gitstate() {
  git -C "$1" rev-parse HEAD
  git -C "$1" status --porcelain
  git -C "$1" stash list
  git -C "$1" for-each-ref --format='%(refname) %(objectname)' refs/heads
}
inode() { ls -id "$1" | awk '{print $1}'; }

@test "the person's case, -n: every step said, nothing changed" {
  dirty_clone
  local before_r before_m
  before_r=$(cat "$ROOTYML") before_m=$(cat "$MKYML")
  run --separate-stderr wsm repo move anfs/website anfs/marketing -n </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "repo     anfs/website -> anfs/marketing/website
edit     ~/.local/share/anfs/sources/anfs/anfs/spaces/space.yml: its entry out (1 line)
edit     ~/.local/share/anfs/sources/anfs/anfs/spaces/marketing/space.yml: the entry in
move     ~/.local/share/anfs/spaces/anfs/website -> ~/.local/share/anfs/spaces/anfs/marketing/website (one rename: its changes, stashes and branches with it)
repair   ~/.local/share/anfs/jobs/j1/website (a worktree of it: git worktree repair)
job      ~/.local/share/anfs/jobs/j1/.job.yml: origin -> ~/.local/share/anfs/spaces/anfs/marketing/website
commit   ~/.local/share/anfs/sources/anfs/anfs (not committed: --commit does it)" ]
  [ "$(cat "$ROOTYML")" = "$before_r" ]
  [ "$(cat "$MKYML")" = "$before_m" ]
  [ -d "$W/.git" ]
  [ ! -e "$ROOT/anfs/marketing/website" ]
}

@test "the clone moves in one rename with its work, unasked and silent; the entry moves as text; worktree and job follow" {
  dirty_clone
  local st ino wt
  st=$(gitstate "$W") ino=$(inode "$W")
  run --separate-stderr wsm repo move anfs/website anfs/marketing </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "next: commit it in $T/srcs/anfs (--commit does it)" ]
  [ -z "$stderr" ]
  local N="$ROOT/anfs/marketing/website"
  [ ! -e "$W" ]
  [ "$(inode "$N")" = "$ino" ]
  [ "$(gitstate "$N")" = "$st" ]
  [ "$(cat "$N/new.txt")" = untracked ]
  # the worktree is the clone's again, and its job names the new place
  [ "$(git -C "$WORK/j1/website" rev-parse --git-common-dir)" = "$N/.git" ]
  git -C "$WORK/j1/website" status --porcelain >/dev/null
  [ "$(yq -r '.repos[0].origin' "$WORK/j1/.job.yml")" = "$N" ]
  # the root space.yml lost exactly that line; marketing's gained it below repositories:
  [ "$(grep -c anfs-io "$ROOTYML" || true)" = 0 ]
  [ "$(git -C "$T/srcs/anfs" diff -U0 -- spaces/space.yml | grep '^[-+][^-+]')" = "-  - url: file://$WEB" ]
  [ "$(git -C "$T/srcs/anfs" diff -U0 -- spaces/marketing/space.yml | grep '^[-+][^-+]')" = "-repositories: []
+repositories:
+  - url: file://$WEB" ]
  # nothing committed
  [ -n "$(git -C "$T/srcs/anfs" status --porcelain)" ]
  # repo ls and show say it
  [ "$(wsm repo ls --json | yq -p json -r '.[] | select(.url == "file://'"$WEB"'") | .repository + " " + .status')" = "anfs/marketing/website dirty, unpushed" ]
  [ -z "$(wsm repo ls anfs --json | yq -p json -r '.[] | select(.space == "anfs" and .path == "website") | .repository')" ]
  run wsm show anfs/marketing --json
  [ "$(yq -p json -r '.repos[].repository' <<< "$output")" = anfs/marketing/website ]
  [ "$(ls_field anfs/marketing status)" = ok ]
  [ "$(ls_field anfs status)" = ok ]
}

@test "-v says each step as it is done, in the plan's layout" {
  dirty_clone
  run --separate-stderr wsm repo move anfs/website anfs/marketing -v </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "moved    anfs/website -> anfs/marketing/website
edited   ~/.local/share/anfs/sources/anfs/anfs/spaces/space.yml: its entry out (1 line)
edited   ~/.local/share/anfs/sources/anfs/anfs/spaces/marketing/space.yml: the entry in
moved    ~/.local/share/anfs/spaces/anfs/website -> ~/.local/share/anfs/spaces/anfs/marketing/website (one rename: its changes, stashes and branches with it)
repaired ~/.local/share/anfs/jobs/j1/website (a worktree of it)
edited   ~/.local/share/anfs/jobs/j1/.job.yml: origin -> ~/.local/share/anfs/spaces/anfs/marketing/website
next: commit it in $T/srcs/anfs (--commit does it)" ]
}

@test "-i asks first: without a terminal 77, nothing changed; with -y a usage error" {
  local before
  before=$(cat "$ROOTYML")
  run wsm repo move anfs/website anfs/marketing -i </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"-i needs a terminal"* ]]
  run wsm repo move anfs/website anfs/marketing -i -y </dev/null
  [ "$status" -eq 64 ]
  [ "$(cat "$ROOTYML")" = "$before" ]
  [ -d "$W/.git" ]
  run wsm repo move --help </dev/null
  [[ "$output" == *"-i, --interactive"*"Ask before moving (as mv -i)"* ]]
  [[ "$output" == *"-v, --verbose"*"Say each step as it is done"* ]]
}

@test "bare names from the directory, and completion of both through the shared code" {
  export ANFS_SCOPE=directory
  cd "$ROOT/anfs"
  run --separate-stderr wsm repo move website marketing -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"anfs/website (from the current directory)"* ]]
  [[ "$stderr" == *"anfs/marketing (from the current directory)"* ]]
  [[ "${lines[0]}" == "repo     anfs/website -> anfs/marketing/website" ]]
  # the notes are a preview's or -v's: the move itself says nothing of them
  run --separate-stderr wsm repo move website marketing </dev/null
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -d "$ROOT/anfs/marketing/website/.git" ]
  run --separate-stderr wsm repo move marketing/website anfs -v </dev/null
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"anfs (from the current directory)"* ]]
  [ -d "$W/.git" ]
  run wsm __complete repo move "" </dev/null
  [[ " $(cut -f1 <<< "$output" | xargs) " == *" anfs/website "* ]]
  [[ " $(cut -f1 <<< "$output" | xargs) " == *" website "* ]]
  [[ " $(cut -f1 <<< "$output" | xargs) " != *" kernel "* ]]
  run wsm __complete repo move website "" </dev/null
  [[ " $(cut -f1 <<< "$output" | xargs) " == *" marketing "* ]]
  [[ " $(cut -f1 <<< "$output" | xargs) " == *" anfs/marketing "* ]]
  # repo push still completes clones only
  run wsm __complete repo push "" </dev/null
  [[ " $(cut -f1 <<< "$output" | xargs) " != *" anfs/kernel "* ]]
}

@test "a source: entry is anfs source's: named by its id or its name, refused pointing to anfs source ls; nothing changed" {
  local root mk arg
  root=$(cat "$ROOTYML") mk=$(cat "$MKYML")
  cd "$ROOT/anfs"
  for arg in anfs/kernel kernel; do
    run --separate-stderr wsm repo move "$arg" anfs/marketing -y </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"wsm: anfs/kernel is the source anfs/kernel, linked in: anfs source ls anfs/kernel"* ]] || { echo "$stderr"; false; }
    [[ "$stderr" == *"next: anfs source ls anfs/kernel"* ]] || { echo "$stderr"; false; }
  done
  [ -L "$ROOT/anfs/kernel" ] && [ ! -e "$ROOT/anfs/marketing/kernel" ]
  [ "$(cat "$ROOTYML")" = "$root" ] && [ "$(cat "$MKYML")" = "$mk" ]
  # its path is still taken: a repository of the same name is refused there
  printf 'id: hw276xomqt\nrepositories:\n  - {url: "file://%s", path: kernel}\n' "$WEB" > "$MKYML"
  run --separate-stderr wsm repo move anfs/marketing/kernel anfs -y </dev/null
  [ "$status" -eq 73 ]
  [[ "$stderr" == *"anfs declares kernel already (anfs/kernel)"* ]] || { echo "$stderr"; false; }
}

@test "refused, nothing changed: something at the new place, the space it is already in, a target not installed" {
  local before
  before=$(cat "$ROOTYML")
  mkdir -p "$ROOT/anfs/marketing/website"
  run wsm repo move anfs/website anfs/marketing -y </dev/null
  [ "$status" -eq 73 ]
  [[ "$output" == *"/spaces/anfs/marketing/website is there already: nothing moved"* ]]
  rmdir "$ROOT/anfs/marketing/website"
  run wsm repo move anfs/website anfs -y </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"anfs/website is anfs's already"* ]]
  run wsm repo move anfs/nothing anfs/marketing -y </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repository 'anfs/nothing'"* ]]
  wsm remove -y anfs/marketing >/dev/null
  run wsm repo move anfs/website anfs/marketing -y </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs/marketing is not installed here"* ]]
  [ "$(cat "$ROOTYML")" = "$before" ]
  [ -d "$W/.git" ]
}

@test "across sources, into a block list at another indentation: its comments and keys go with it; the last entry leaves []" {
  mksource beta >/dev/null
  mkdir -p "$T/srcs/beta/spaces/web"
  cat > "$T/srcs/beta/spaces/web/space.yml" <<'EOF'
id: bbbbbbbbbb
repositories:
- url: file:///nowhere/one   # the first
  path: one
psm: {skills: []}
EOF
  cat > "$MKYML" <<EOF
id: hw276xomqt
repositories:
    # the site: built from here
    - url: file://$WEB
      name: site      # how the others name it
      path: sites/web
# what follows is the guard's
agm: {hooks: {before-edit: {guard: {level: block}}}}
EOF
  git -C "$T/srcs/anfs" add -A && git -C "$T/srcs/anfs" commit -q -m mk
  src_git beta
  run wsm repo move anfs/marketing/sites/web beta/web -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"edit     ~/.local/share/anfs/sources/anfs/anfs/spaces/marketing/space.yml: its entry out (4 lines)"* ]]
  [[ "$output" == *"move     not cloned here, and beta/web not installed: wsm install beta/web clones it"* ]]
  [[ "$output" == *"commit   ~/.local/share/anfs/sources/anfs/anfs (not committed: --commit does it)"*"commit   ~/.local/share/anfs/sources/beta/anfs (not committed: --commit does it)"* ]]
  git -C "$T/srcs/anfs" config user.name tester && git -C "$T/srcs/anfs" config user.email t@t
  echo y > "$T/srcs/anfs/other"
  run wsm repo move anfs/marketing/site beta/web -y --commit </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$MKYML")" = "id: hw276xomqt
repositories: []
# what follows is the guard's
agm: {hooks: {before-edit: {guard: {level: block}}}}" ]
  [ "$(cat "$T/srcs/beta/spaces/web/space.yml")" = "id: bbbbbbbbbb
repositories:
- url: file:///nowhere/one   # the first
  path: one
# the site: built from here
- url: file://$WEB
  name: site      # how the others name it
  path: sites/web
psm: {skills: []}" ]
  # --commit: a commit in each source, of its space.yml alone
  [[ "$output" == *"committed "*" in $T/srcs/anfs"* && "$output" == *"committed "*" in $T/srcs/beta"* ]]
  [ "$(git -C "$T/srcs/anfs" log -1 --format=%s)" = "wsm repo move anfs/marketing/site beta/web" ]
  [ "$(git -C "$T/srcs/anfs" show --name-only --format= HEAD)" = spaces/marketing/space.yml ]
  [ "$(git -C "$T/srcs/beta" show --name-only --format= HEAD)" = spaces/web/space.yml ]
  [ "$(git -C "$T/srcs/anfs" status --porcelain)" = "?? other" ]
}

@test "what else in the space.yml names it is said, never edited; a one-line list is refused" {
  sed -i.bak 's/except: \[events\]/except: [events, website]/' "$ROOTYML" && rm -f "$ROOTYML.bak"
  run wsm repo move anfs/website anfs/marketing -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"note     ~/.local/share/anfs/sources/anfs/anfs/spaces/space.yml names website at agm.hooks.before-edit.guard.except.1: not wsm's, left as it is"* ]]
  printf 'id: hw276xomqt\nrepositories: [{url: "file:///x/other"}]\n' > "$MKYML"
  run wsm repo move anfs/website anfs/marketing -y </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"is a list on one line"* ]]
  [ -d "$W/.git" ]
  [ "$(yq -r '.repositories | length' "$ROOTYML")" = 3 ]
}
