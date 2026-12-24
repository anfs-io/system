#!/usr/bin/env bats
# What comes after install: ls (the state, read off the links), path (what `wsm cd` is built on),
# remove, new, add, repo, implode. Nothing is recorded: every test reads what the tree says.
# Run: bats packages/wsm/tests/manage.bats

load ../../core/tests/not  # not <command>: core/tests/not.bash

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  space_def acme main/tech <<<'repositories: []'
  space_def acme main/finance <<<'repositories: []'
  space_def acme spikes/tech <<<'repositories: []'
}

# --- ls: the state -------------------------------------------------------------------------

@test "ls lists every space, not installed when not installed, ok when every link is right" {
  run wsm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output")" = $'acme/main/finance\tnot installed\nacme/main/tech\tnot installed\nacme/spikes/tech\tnot installed' ]
  ANFS_TABLE=aligned run wsm ls
  [[ "${lines[0]}" == "SPACE"*"STATE"*"HARNESS"*"LEASE"*"NEXT" && "${lines[0]}" != *DIR* ]]
  wsm install acme/main/tech >/dev/null
  run wsm ls
  [[ "$output" == *$'acme/main/tech\tok\t-\t-\t-'* ]]
  # nothing is recorded
  [ ! -e "$XDG_STATE_HOME/wsm" ]
}

@test "ls --json: space, status, dir, the counts; a space by id adds its files" {
  wsm install acme/main/tech >/dev/null
  run wsm ls --json
  [ "$status" -eq 0 ]
  local json="$output"
  run yq -p json -r '.[0] | keys | join(" ")' <<< "$json"
  [ "$output" = "space state harness lease_summary next_summary status coordinator_kind note dir missing wrong in_the_way leftover id coordinator coordinator_holder file lease next reason parent stamp sections" ]
  run yq -p json -r '.[] | select(.space == "acme/main/tech") | .dir + " " + .status + " " + .missing' <<< "$json"
  [ "$output" = "$SPACES/acme/main/tech ok 0" ]
  run yq -p json -r '.[] | select(.space == "acme/spikes/tech") | (.dir | tag) + " " + .status' <<< "$json"
  [ "$output" = "!!null not installed" ]
  space_file acme main/tech/new.md
  run wsm ls acme/main/tech --json
  [ "$status" -eq 0 ]
  run yq -p json -r '.[0].files[] | .file + "=" + .status' <<< "$output"
  [ "$output" = $'new.md=missing\nspace.yml=ok' ]
  # a prefix has no files
  run wsm --json ls acme/main/
  [ "$(yq -p json -r 'length' <<< "$output")" = 2 ]
  [ "$(yq -p json -r '.[0].files | tag' <<< "$output")" = '!!null' ]
  # the list flags: a space by id filtered away is an empty list, no files
  run wsm ls acme/main/tech --json --status=ok
  [ "$output" = '[]' ]
  run wsm ls --status=partial --columns=space,missing
  [ "$output" = $'acme/main/tech\t1' ]
}

@test "partial: a file gone from the source is a leftover, a new one missing; a re-install is ok" {
  local src="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  space_file acme main/tech/gone.md
  wsm install acme/main/tech >/dev/null
  rm "$src/main/tech/gone.md"
  [ "$(ls_field acme/main/tech status) $(ls_field acme/main/tech note)" = "partial 1 leftover" ]
  space_file acme main/tech/new.md
  [ "$(ls_field acme/main/tech status) $(ls_field acme/main/tech note)" = "partial 1 missing, 1 leftover" ]
  run wsm ls acme/main/tech
  [ "$output" = $'acme/main/tech\tincomplete\t-\t-\twsm install acme/main/tech (1 missing, 1 leftover)' ]
  run wsm ls acme/main/tech --json
  [ "$(yq -p json -r '.[0].files[] | select(.status == "leftover") | .file' <<< "$output")" = gone.md ]
  wsm install acme/main/tech >/dev/null
  run wsm ls acme/main/tech
  [[ "$output" == *$'\tok\t'* ]]
}

@test "partial: a user file where a link goes is in the way, a link elsewhere wrong" {
  space_file acme main/tech/a.md
  space_file acme main/tech/b.md
  wsm install acme/main/tech >/dev/null
  rm "$SPACES/acme/main/tech/a.md" "$SPACES/acme/main/tech/b.md"
  echo mine > "$SPACES/acme/main/tech/a.md"
  ln -s /etc/hosts "$SPACES/acme/main/tech/b.md"
  [ "$(ls_field acme/main/tech status) $(ls_field acme/main/tech note)" = "partial 1 wrong, 1 in the way" ]
  run wsm ls acme/main/tech
  [ "$output" = $'acme/main/tech\tincomplete\t-\t-\twsm install -f acme/main/tech (1 wrong, 1 in the way)' ]
}

@test "a space whose space.yml left the source is not in the source, one level below a mirror; remove takes it" {
  local src="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  space_file acme main/old/notes.md
  space_def acme main/old <<<'repositories: []'
  wsm install acme/main/old acme/main/tech >/dev/null
  mkdir -p "$SPACES/acme/main/old/clone/.git"
  rm -r "$src/main/old"
  run wsm ls
  [[ "$output" == *$'acme/main/old\tnot in the source\t-\t-\twsm remove acme/main/old'* ]]
  run wsm ls acme/main/old --json
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = "not in the source" ]
  run wsm remove -y acme/main/old
  [ "$status" -eq 0 ]
  [[ "$output" == *"removed acme/main/old"* ]]
  [ ! -L "$SPACES/acme/main/old/notes.md" ] && [ ! -L "$SPACES/acme/main/old/space.yml" ]
  [ -d "$SPACES/acme/main/old/clone/.git" ]
  run wsm ls
  [[ "$output" != *"not in the source"* ]]
}

@test "a space that vanished two levels below the nearest mirror is not seen (the documented limit)" {
  local src="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  space_def acme x/y/z <<<'repositories: []'
  wsm install acme/x/y/z >/dev/null
  rm -r "$src/x"
  run wsm ls
  [[ "$output" != *"acme/x/y/z"* ]]
}

@test "the user's files and links, and a vault's link, are never listed, changed or removed" {
  local a
  a=$(mkbare alpha)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  wsm install acme/main/tech >/dev/null
  local d="$SPACES/acme/main/tech"
  echo mine > "$d/TODO"
  ln -s TODO "$d/todo-link"
  mkdir -p "$HOME/vault/notes"
  ln -s "$HOME/vault/notes" "$d/notes"
  run wsm ls --json
  [[ "$output" != *TODO* && "$output" != *notes* ]]
  [ "$(ls_field acme/main/tech status)" = ok ]
  wsm install acme/main/tech >/dev/null
  wsm remove -y acme/main/tech >/dev/null
  [ -f "$d/TODO" ] && [ -L "$d/todo-link" ] && [ "$(readlink "$d/notes")" = "$HOME/vault/notes" ]
  [ -d "$d/repos/alpha/.git" ]
  wsm install acme/main/tech >/dev/null
  wsm implode -y >/dev/null 2>&1
  [ -f "$d/TODO" ] && [ -L "$d/todo-link" ] && [ -L "$d/notes" ]
}

@test "ls SPEC narrows: an id is that space, a prefix the spaces under it; nothing is 1" {
  run wsm ls acme/main/
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/main/tech"* && "$output" != *"spikes"* ]]
  run wsm ls acme/spikes/tech
  [ "$(echo "$output" | wc -l | tr -d ' ')" -eq 1 ]
  run wsm ls acme/
  [[ "$output" == *"spikes"* && "$output" == *"main"* ]]
  run wsm ls acme/nope
  [ "$status" -eq 1 ]
  run wsm ls -r
  [ "$status" -eq 64 ]
}

@test "an old tracker directory changes nothing, and status is no command" {
  mkdir -p "$XDG_STATE_HOME/wsm/installed/acme/main"
  printf 'source: acme\nworkspace: main\nspace: tech\ntarget: /x\ndir: /x/acme/main/tech\n' > "$XDG_STATE_HOME/wsm/installed/acme/main/tech.yml"
  run wsm ls
  [[ "$output" == *$'acme/main/tech\tnot installed\t-'* ]]
  run wsm status
  [ "$status" -eq 64 ]
  wsm install acme/main/tech >/dev/null
  [ -f "$XDG_STATE_HOME/wsm/installed/acme/main/tech.yml" ]
}

# --- repo ----------------------------------------------------------------------------------

@test "repo ls lists the repositories space.yml files declare, with their state" {
  local a b
  a=$(mkbare alpha) b=$(mkbare beta)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  space_def acme spikes/tech <<YML
repositories:
  - url: $b
    path: beta
YML
  wsm install acme/main/tech >/dev/null
  run wsm repo ls
  [ "$status" -eq 0 ]
  # the URL is --json's (and --columns'): a person's list fits 80
  [[ "$output" == *$'acme/main/tech/repos/alpha\tclean'* && "$output" != *"$a"* ]]
  [[ "$output" == *$'acme/spikes/tech/beta\tnot installed'* ]]
  run wsm repo ls --columns=repository,url
  [[ "$output" == *$'acme/main/tech/repos/alpha\t'"$a"* && "$output" == *$'acme/spikes/tech/beta\t'"$b"* ]]
  ANFS_TABLE=aligned run wsm repo ls
  [[ "${lines[0]}" == "REPOSITORY"*"STATUS"* && "${lines[0]}" != *URL* ]]
  run wsm repo ls --json
  local json="$output"
  run yq -p json -r '.[0] | keys | join(" ")' <<< "$json"
  [ "$output" = "repository status url ahead space path dir name source source_dir" ]
  run yq -p json -r '.[] | select(.space == "acme/main/tech") | .path + " " + .dir' <<< "$json"
  [ "$output" = "repos/alpha $SPACES/acme/main/tech/repos/alpha" ]
  run yq -p json -r '.[] | select(.space == "acme/spikes/tech") | .dir | tag' <<< "$json"
  [ "$output" = '!!null' ]
  # the list flags
  run wsm repo ls --status='not *' --columns=repository
  [ "$output" = acme/spikes/tech/beta ]
  run wsm repo ls --sort=-repository --columns=space
  [ "$output" = $'acme/spikes/tech\nacme/main/tech' ]
  echo x > "$SPACES/acme/main/tech/repos/alpha/new"
  run wsm repo ls acme/main/
  [[ "$output" == *"dirty"* && "$output" != *"beta"* ]]
  rm "$SPACES/acme/main/tech/repos/alpha/new"
  git -C "$SPACES/acme/main/tech/repos/alpha" -c user.email=t@t -c user.name=t commit -qm x --allow-empty
  run wsm repo ls acme/main/tech
  [[ "$output" == *$'acme/main/tech/repos/alpha\tunpushed'* ]]
  rm -rf "$SPACES/acme/main/tech/repos/alpha"
  run wsm repo ls acme/main/tech
  [[ "$output" == *"missing"* ]]
}

@test "show: one space, ls's keys, its files, skills and repositories, its space.yml as written" {
  local a
  a=$(mkbare alpha)
  space_def acme main/tech <<YML
# a comment kept
repositories:
  - url: $a
    path: alpha
pcm: {containers: [web]}
YML
  run wsm show acme/main/tech --json
  [ "$status" -eq 0 ]
  local json="$output"
  [ "$(yq -p json -r 'keys | join(" ")' <<< "$json")" = "space state status dir note id coordinator next reason parent stamp sections files links skills repos merged settings recorded space_yml" ]
  [ "$(yq -p json -r '[.space, .status, .sections.pcm.containers[0], (.repos | map(.repository + "=" + .status) | join(","))] | join(" ")' <<< "$json")" = "acme/main/tech not installed web acme/main/tech/alpha=not installed" ]
  [[ "$(yq -p json -r '.space_yml' <<< "$json")" == "id: "*$'\n# a comment kept\n'* ]]
  wsm install acme/main/tech >/dev/null
  run wsm show acme/main/tech --json
  [ "$(yq -p json -r '[.status, .dir, (.files | map(.file + "=" + .status) | join(",")), .repos[0].status, .repos[0].dir] | join(" ")' <<< "$output")" = "ok $SPACES/acme/main/tech space.yml=ok clean $SPACES/acme/main/tech/alpha" ]
  run wsm show acme/main/tech
  [ "$status" -eq 0 ]
  [[ "$output" == "Name: acme/main/tech"* && "$output" == *"Repositories:"* && "$output" == *"space.yml:"* ]]
  # a space.yml of two documents (an id: written above a ---) is one space still
  printf 'id: abcdefghij\n---\npcm: {containers: [db]}\n' > "$BATS_TEST_TMPDIR/srcs/acme/spaces/main/tech/space.yml"
  run wsm show acme/main/tech --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.id + " " + .sections.pcm.containers[0]' <<< "$output")" = "abcdefghij db" ]
  run wsm ls acme/main/tech --json
  [ "$(yq -p json -r '.[0].sections.pcm.containers[0]' <<< "$output")" = db ]
  # one space, never a prefix; one not defined is 1
  run wsm show acme/main/
  [ "$status" -eq 64 ]
  run wsm show acme/nope
  [ "$status" -eq 1 ]
}

@test "repo install clones what an installed space declares and is missing; links nothing" {
  local a b
  a=$(mkbare alpha) b=$(mkbare beta)
  wsm install acme/main/tech >/dev/null
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  space_def acme spikes/tech <<YML
repositories:
  - url: $b
    path: beta
YML
  echo new > "$BATS_TEST_TMPDIR/srcs/acme/spaces/main/tech/NEWFILE"
  run wsm repo install -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would clone repos/alpha"* ]]
  [ ! -e "$SPACES/acme/main/tech/repos/alpha" ]
  run wsm repo install
  [ "$status" -eq 0 ]
  [ -d "$SPACES/acme/main/tech/repos/alpha/.git" ]
  [ ! -e "$SPACES/acme/spikes" ]
  [ ! -e "$SPACES/acme/main/tech/NEWFILE" ]
  run wsm repo install acme/main/tech
  [[ "$output" == *"present repos/alpha"* ]]
  run wsm repo install acme/
  [ "$status" -eq 0 ]
}

@test "repo install REPOSITORY splits at the longest space and clones that one; its space must be installed" {
  local a b c
  a=$(mkbare alpha) b=$(mkbare beta) c=$(mkbare gamma)
  space_def acme a <<<'repositories: []'
  space_def acme a/b/c <<YML
repositories:
  - url: $a
    path: web
  - url: $c
YML
  space_def acme spikes/tech <<YML
repositories:
  - url: $b
    path: beta
YML
  wsm install acme/a acme/a/b/c >/dev/null
  rm -rf "$SPACES/acme/a/b/c/web" "$SPACES/acme/a/b/c/gamma"
  run wsm repo install -n acme/a/b/c/web
  [ "$status" -eq 0 ]
  [[ "$output" == *"would clone web"* && "$output" != *gamma* ]]
  run wsm repo install acme/a/b/c/web
  [ "$status" -eq 0 ]
  [ -d "$SPACES/acme/a/b/c/web/.git" ]
  [ ! -e "$SPACES/acme/a/b/c/gamma" ]
  run wsm repo install acme/spikes/tech/beta
  [ "$status" -ne 0 ]
  [[ "$output" == *"acme/spikes/tech is not installed"* ]]
  [ ! -e "$SPACES/acme/spikes" ]
  run wsm repo install acme/a/b/c/nope
  [ "$status" -eq 1 ]
}

@test "repo ssh switches a clone's GitHub https origin, notes an https space.yml, edits nothing else" {
  local a b yml before
  a=$(mkbare alpha) b=$(mkbare beta)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
  - url: $b
    path: repos/beta
YML
  space_def acme spikes/tech <<'YML'
repositories:
  - url: https://github.com/o/declared.git
    path: declared
YML
  wsm install acme/main/tech >/dev/null
  git -C "$SPACES/acme/main/tech/repos/alpha" remote set-url origin https://github.com/o/alpha.git
  yml="$BATS_TEST_TMPDIR/srcs/acme/spaces/main/tech/space.yml"
  before=$(cat "$yml" "$BATS_TEST_TMPDIR/srcs/acme/spaces/spikes/tech/space.yml")
  run wsm repo ssh
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/main/tech/repos/alpha: origin -> git@github.com:o/alpha.git"* ]]
  [[ "$output" == *"acme/main/tech/repos/beta: already SSH"* ]]
  [[ "$output" == *"acme/spikes/tech/declared: https in space.yml"* ]]
  [ "$(git -C "$SPACES/acme/main/tech/repos/alpha" remote get-url origin)" = git@github.com:o/alpha.git ]
  [ "$(git -C "$SPACES/acme/main/tech/repos/beta" remote get-url origin)" = "$b" ]
  [ "$(cat "$yml" "$BATS_TEST_TMPDIR/srcs/acme/spaces/spikes/tech/space.yml")" = "$before" ]
  [ ! -e "$SPACES/acme/spikes" ]
  run wsm repo ssh acme/main/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"alpha: already SSH"* && "$output" != *declared* ]]
  run wsm repo ssh acme/nope
  [ "$status" -ne 0 ]
}

@test "repo push: names as repo ls does, --all the ones ahead, a space not installed is not cloned" {
  local a b c d before br
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  a=$(mkbare alpha) b=$(mkbare beta) c=$(mkbare gamma)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
  - url: $b
YML
  space_def acme spikes/tech <<YML
repositories:
  - url: $c
YML
  wsm install acme/main/tech >/dev/null
  d="$SPACES/acme/main/tech"
  br=$(git -C "$d/repos/alpha" branch --show-current)
  # neither names nor --all: a usage error naming what is ahead
  run wsm repo push
  [ "$status" -eq 64 ]
  [[ "$output" == *"name the repositories to push, or --all (none is ahead of its upstream)"* ]]
  git -C "$d/repos/alpha" commit -q --allow-empty -m a
  git -C "$d/beta" commit -q --allow-empty -m b
  run wsm repo push
  [ "$status" -eq 64 ]
  [[ "$output" == *"every one ahead of its upstream: acme/main/tech/repos/alpha, acme/main/tech/beta"* ]]
  # -n pushes nothing
  before=$(git -C "$a" rev-parse "$br")
  run wsm repo push -n acme/main/tech/repos/alpha
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/tech/repos/alpha"$'\t'"would push 1"$'\t'"$br"$'\t'"origin/$br" ]
  [ "$(git -C "$a" rev-parse "$br")" = "$before" ]
  # a name: that one only
  run wsm repo push acme/main/tech/repos/alpha
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/tech/repos/alpha"$'\t'"pushed 1"$'\t'"$br"$'\t'"origin/$br" ]
  [ "$(git -C "$a" rev-parse "$br")" = "$(git -C "$d/repos/alpha" rev-parse HEAD)" ]
  # --all: what is still ahead
  run wsm repo push --all
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/tech/beta"$'\t'"pushed 1"$'\t'"$br"$'\t'"origin/$br" ]
  run wsm repo push --all
  [ "$output" = "Nothing to push: no repository is ahead of its upstream" ]
  # a space not installed: not cloned, a failure; an unknown id is 1
  run wsm repo push acme/spikes/tech/gamma acme/main/tech/beta
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/spikes/tech/gamma\tnot cloned'* && "$output" == *$'acme/main/tech/beta\tup to date'* ]]
  run wsm repo push acme/main/tech/nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repository 'acme/main/tech/nope' (wsm repo ls)"* ]]
  run wsm repo push --json acme/main/tech/beta
  [ "$output" = '[{"repository":"acme/main/tech/beta","status":"up to date","branch":"'"$br"'","upstream":"origin/'"$br"'","commits":"0","error":null}]' ]
}

@test "repo push -y REPOSITORY (the ui's Push): the commits go, changes stay; no upstream says so; never forced" {
  local a b d e br
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  a=$(mkbare alpha) b=$(mkbare beta)
  space_def acme main/tech <<YML
repositories:
  - url: $a
  - url: $b
YML
  wsm install acme/main/tech >/dev/null
  d="$SPACES/acme/main/tech/alpha" e="$SPACES/acme/main/tech/beta"
  br=$(git -C "$d" branch --show-current)
  git -C "$d" commit -q --allow-empty -m a
  echo wip > "$d/wip.txt"
  run wsm repo ls acme/main/tech --columns=repository,status
  [[ "$output" == *$'acme/main/tech/alpha\tdirty, unpushed'* ]] || { echo "$output"; false; }
  run wsm repo push -y acme/main/tech/alpha
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/tech/alpha"$'\t'"pushed 1 (uncommitted changes left)"$'\t'"$br"$'\t'"origin/$br" ] || { echo "$output"; false; }
  [ "$(git -C "$a" rev-parse "$br")" = "$(git -C "$d" rev-parse HEAD)" ]
  [ -f "$d/wip.txt" ]
  # a branch with no upstream: nothing pushed, no upstream set, a failure that says so
  git -C "$e" checkout -q -b topic
  git -C "$e" commit -q --allow-empty -m t
  run wsm repo push -y acme/main/tech/beta
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/main/tech/beta\tno upstream\ttopic'* ]] || { echo "$output"; false; }
  not git -C "$b" rev-parse -q --verify refs/heads/topic
  not git -C "$e" rev-parse -q --verify '@{upstream}'
  # an upstream that moved on: rejected, never forced
  git -C "$e" checkout -q "$br"
  git -C "$e" commit -q --allow-empty -m mine
  (cd "$BATS_TEST_TMPDIR" && git clone -q "$b" other && git -C other commit -q --allow-empty -m theirs && git -C other push -q)
  local theirs; theirs=$(git -C "$b" rev-parse "$br")
  run wsm repo push -y acme/main/tech/beta
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/main/tech/beta\trejected'* ]] || { echo "$output"; false; }
  [ "$(git -C "$b" rev-parse "$br")" = "$theirs" ]
}

@test "repo push completes the clones of installed spaces, not a tree linked out of one" {
  local a
  a=$(mkbare alpha)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
  - source: out
YML
  space_def acme spikes/tech <<YML
repositories:
  - url: $a
YML
  mkdir -p "$(mksource out)/other"
  git init -q "$BATS_TEST_TMPDIR/srcs/out/other"
  wsm install acme/main/tech >/dev/null
  [ -L "$SPACES/acme/main/tech/out" ]
  run wsm __complete repo push ""
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/main/tech/repos/alpha\nacme/main/tech\nacme/main/\nacme/' ]
}

@test "repo push SPEC: a prefix, a bare id, a name, deduplicated in order; the hint; -n; empty" {
  local a b c d br
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  a=$(mkbare alpha) b=$(mkbare beta) c=$(mkbare gamma)
  space_def acme main <<<'repositories: []'
  space_def acme main/tech <<YML
repositories:
  - url: $a
  - url: $b
YML
  space_def acme main/finance <<YML
repositories:
  - url: $c
YML
  space_def acme lab/tech <<YML
repositories:
  - url: $c
    path: repos/gamma
YML
  wsm install -y acme/ >/dev/null
  d="$SPACES/acme/main"
  br=$(git -C "$d/tech/alpha" branch --show-current)
  git -C "$d/tech/alpha" commit -q --allow-empty -m a
  git -C "$d/finance/gamma" commit -q --allow-empty -m c
  # -n over the subtree: each in list order, the one not ahead up to date; nothing pushed
  run wsm repo push -n acme/main/
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/finance/gamma"$'\t'"would push 1"$'\t'"$br"$'\t'"origin/$br"$'\n'"acme/main/tech/alpha"$'\t'"would push 1"$'\t'"$br"$'\t'"origin/$br"$'\n'"acme/main/tech/beta"$'\t'"up to date"$'\t'"$br"$'\t'"origin/$br" ]
  [ "$(git -C "$a" rev-parse "$br")" != "$(git -C "$d/tech/alpha" rev-parse HEAD)" ]
  # a bare id with none of its own, children with some: the hint
  run wsm repo push acme/main
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repositories in space 'acme/main'; did you mean acme/main/?"* ]]
  # not a space (no space.yml at acme/lab), a prefix of spaces with some: the hint
  run wsm repo push -n acme/lab
  [ "$status" -eq 1 ]
  [[ "$output" == *"no space or repository 'acme/lab'; did you mean acme/lab/?"* ]]
  # a spec with no repositories at all
  run wsm repo push acme/spikes/
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repositories in the spaces under 'acme/spikes/'"* ]]
  run wsm repo push acme/spikes/tech
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repositories in space 'acme/spikes/tech'"* && "$output" != *"did you mean"* ]]
  # neither a repository nor a space; a spec with --all
  run wsm repo push acme/nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"no repository 'acme/nope' (wsm repo ls)"* ]]
  run wsm repo push --all acme/main/
  [ "$status" -eq 64 ]
  # a name, then a bare id that holds it, then the prefix: each once, in the arguments' order
  run wsm repo push acme/main/tech/beta acme/main/tech acme/main/
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/tech/beta"$'\t'"up to date"$'\t'"$br"$'\t'"origin/$br"$'\n'"acme/main/tech/alpha"$'\t'"pushed 1"$'\t'"$br"$'\t'"origin/$br"$'\n'"acme/main/finance/gamma"$'\t'"pushed 1"$'\t'"$br"$'\t'"origin/$br" ]
  [ "$(git -C "$a" rev-parse "$br")" = "$(git -C "$d/tech/alpha" rev-parse HEAD)" ]
  [ "$(git -C "$c" rev-parse "$br")" = "$(git -C "$d/finance/gamma" rev-parse HEAD)" ]
  # a bare id: that space's own; nothing ahead is not an error
  run wsm repo push acme/main/finance
  [ "$status" -eq 0 ]
  [ "$output" = "acme/main/finance/gamma"$'\t'"up to date"$'\t'"$br"$'\t'"origin/$br" ]
  # a spec whose repositories are not cloned: nothing to push
  rm -rf "$d/finance/gamma"
  run wsm repo push acme/main/finance
  [ "$status" -eq 0 ]
  [ "$output" = "Nothing to push: no repository under acme/main/finance is cloned with an upstream" ]
}

# --- path ----------------------------------------------------------------------------------

@test "path resolves an id, then the end of one: one segment or two" {
  wsm install -y acme/ >/dev/null
  run wsm path acme/main/tech
  [ "$output" = "$SPACES/acme/main/tech" ]
  run wsm path finance
  [ "$status" -eq 0 ]
  [ "$output" = "$SPACES/acme/main/finance" ]
  run wsm path spikes/tech
  [ "$output" = "$SPACES/acme/spikes/tech" ]
}

@test "an ambiguous query lists the candidates and exits 2; none or not installed exits 1" {
  wsm install -y acme/main/ >/dev/null
  wsm install acme/spikes/tech >/dev/null
  run wsm path tech
  [ "$status" -eq 2 ]
  [[ "$output" == *"acme/main/tech"* && "$output" == *"acme/spikes/tech"* ]]
  run wsm path nope
  [ "$status" -eq 1 ]
  wsm remove -y acme/spikes/tech >/dev/null
  run wsm path spikes/tech
  [ "$status" -eq 1 ]
}

@test "a space whose directory is gone is not installed: 1, never 3" {
  wsm install acme/main/tech >/dev/null
  rm -r "$SPACES/acme/main/tech"
  run wsm path acme/main/tech
  [ "$status" -eq 1 ]
}

@test "path with no query is the deepest installed space containing ." {
  space_def acme main/tech/web <<<'repositories: []'
  wsm install -y acme/main/ >/dev/null
  mkdir -p "$SPACES/acme/main/tech/web/deep/er"
  cd "$SPACES/acme/main/tech/web/deep/er"
  run wsm path
  [ "$status" -eq 0 ]
  [ "$output" = "$SPACES/acme/main/tech/web" ]
  cd "$SPACES/acme/main/tech"
  run wsm path
  [ "$output" = "$SPACES/acme/main/tech" ]
  cd "$HOME"
  run wsm path
  [ "$status" -eq 1 ]
}

@test "path takes a source for its directory" {
  wsm install acme/main/tech >/dev/null
  run wsm path acme/
  [ "$output" = "$SPACES/acme" ]
  run wsm path acme
  [ "$output" = "$SPACES/acme" ]
}

@test "path -s gives the directory in the source; a qualified name needs nothing installed" {
  local src="$HOME/.local/share/anfs/sources/acme/anfs/spaces"
  run wsm path -s acme/spikes/tech
  [ "$status" -eq 0 ]
  [ "$output" = "$src/spikes/tech" ]
  run wsm path --source acme/main
  [ "$output" = "$src/main" ]
  run wsm path -s acme
  [ "$output" = "$src" ]
  run wsm path -s acme/nope
  [ "$status" -eq 1 ]
  wsm install acme/main/finance >/dev/null
  run wsm path -s finance
  [ "$output" = "$src/main/finance" ]
  cd "$SPACES/acme/main/finance"
  run wsm path -s
  [ "$output" = "$src/main/finance" ]
}

# --- remove --------------------------------------------------------------------------------

@test "remove unlinks, keeping clones and the user's files; it asks" {
  local a
  a=$(mkbare alpha)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  space_file acme main/tech/docs/notes.md
  wsm install -y acme/main/ >/dev/null
  echo mine > "$SPACES/acme/main/tech/TODO"
  run wsm remove acme/main/tech </dev/null
  [ "$status" -eq 77 ]
  [ -L "$SPACES/acme/main/tech/space.yml" ]
  run wsm remove -y acme/main/tech
  [ "$status" -eq 0 ]
  [[ "$output" == *"removed acme/main/tech"* ]]
  [ ! -e "$SPACES/acme/main/tech/space.yml" ]
  [ ! -e "$SPACES/acme/main/tech/docs" ]
  [ -f "$SPACES/acme/main/tech/repos/alpha/README" ]
  [ -f "$SPACES/acme/main/tech/TODO" ]
  [ "$(installed)" = acme/main/finance ]
}

@test "remove -n: the plan (each link, the space.yml, what stays), nothing changed; without -y the plan before the question" {
  local a before d
  a=$(mkbare alpha)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  space_file acme main/tech/docs/notes.md
  wsm install -y acme/main/ >/dev/null
  d="~${SPACES#"$HOME"}/acme/main/tech"
  echo mine > "$SPACES/acme/main/tech/TODO"
  before=$(cd "$HOME" && find . -path "./${SPACES#"$HOME"/}/acme/main/tech/repos" -prune -o -print | LC_ALL=C sort; find "$XDG_STATE_HOME" -type f -exec cksum {} + | LC_ALL=C sort)
  run wsm remove -n acme/main/tech
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for wsm remove acme/main/tech; nothing is changed (-n):"* ]]
  [[ "$output" == *"Remove acme/main/tech ($d)"* ]]
  [[ "$output" == *"unlink   $d/docs/notes.md"* ]]
  [[ "$output" == *"unlink   $d/space.yml"* ]]
  [[ "$output" == *"keep     its clones and your files in $d"* ]]
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  [[ "$output" != *"removed acme/main/tech"* ]]
  [ "$(cd "$HOME" && find . -path "./${SPACES#"$HOME"/}/acme/main/tech/repos" -prune -o -print | LC_ALL=C sort; find "$XDG_STATE_HOME" -type f -exec cksum {} + | LC_ALL=C sort)" = "$before" ]
  [ "$(installed | paste -sd' ' -)" = "acme/main/finance acme/main/tech" ]
  run wsm rm --dry-run acme/main/
  [ "$status" -eq 0 ]
  [[ "$output" == *"Remove acme/main/finance"*"Remove acme/main/tech"* ]]
  run wsm remove acme/main/tech </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"wsm remove acme/main/tech will:"*"Remove acme/main/tech"* ]]
  [ -L "$SPACES/acme/main/tech/space.yml" ]
}

@test "remove of a prefix takes every installed space under it and leaves no empty directory" {
  wsm install -y acme/ >/dev/null
  run wsm remove -y acme/main/
  [ "$status" -eq 0 ]
  [ ! -e "$SPACES/acme/main" ]
  [ "$(installed)" = acme/spikes/tech ]
  run wsm remove -y acme/main/
  [ "$status" -eq 1 ]
  wsm remove -y acme/ >/dev/null
  [ ! -e "$SPACES/acme" ] && [ -d "$SPACES" ]
}

@test "removing a child space leaves its parent's links; removing the parent leaves the child's" {
  space_def acme main <<<'repositories: []'
  space_file acme main/org.md
  space_file acme main/tech/t.md
  wsm install acme/main acme/main/tech >/dev/null
  wsm remove -y acme/main/tech >/dev/null
  [ -L "$SPACES/acme/main/org.md" ] && [ -L "$SPACES/acme/main/space.yml" ]
  [ ! -e "$SPACES/acme/main/tech" ]
  wsm install acme/main/tech >/dev/null
  wsm remove -y acme/main >/dev/null
  [ ! -e "$SPACES/acme/main/org.md" ]
  [ -L "$SPACES/acme/main/tech/t.md" ]
}

@test "remove takes space.yml last: an interrupted remove leaves the space partial" {
  space_file acme main/tech/docs/n.md
  wsm install acme/main/tech >/dev/null
  chmod 555 "$SPACES/acme/main/tech/docs"
  run wsm remove -y acme/main/tech
  chmod 755 "$SPACES/acme/main/tech/docs"
  [ "$status" -ne 0 ]
  [ -L "$SPACES/acme/main/tech/space.yml" ]
  [ "$(ls_field acme/main/tech status)" = ok ]
  rm "$SPACES/acme/main/tech/docs/n.md"
  [ "$(ls_field acme/main/tech status)" = partial ]
}

@test "remove leaves a link the user replaced" {
  wsm install acme/main/tech >/dev/null
  rm "$SPACES/acme/main/tech/space.yml"
  echo mine > "$SPACES/acme/main/tech/space.yml"
  run wsm remove -y acme/main/tech
  [ "$status" -eq 1 ]
  [ "$(cat "$SPACES/acme/main/tech/space.yml")" = mine ]
}

# --- new and add ---------------------------------------------------------------------------

@test "new ORG/PATH works anywhere, at any depth, and refuses one that exists" {
  run wsm create acme/main/marketing/eu
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/main/marketing/eu/space.yml" ]
  [[ "$output" == *"next: wsm install acme/main/marketing/eu"* ]]
  [ -z "$(installed)" ]
  run wsm create acme/main/marketing/eu
  [ "$status" -eq 73 ]
  run wsm create nope/x
  [ "$status" -eq 1 ]
  run wsm create ./x
  [ "$status" -eq 64 ]
  run wsm create acme/x/
  [ "$status" -eq 64 ]
}

@test "new PATH is below where you are: a source checkout's spaces/, or the tree" {
  local src="$BATS_TEST_TMPDIR/srcs/acme"
  mkdir -p "$src/docs"
  cd "$src/docs"
  run wsm create ops/db
  [ "$status" -eq 0 ]
  [ -f "$src/spaces/ops/db/space.yml" ]
  cd "$src/spaces/main/tech"
  run wsm create web
  [ "$status" -eq 0 ]
  [ -f "$src/spaces/main/tech/web/space.yml" ]
  # spaces/ is created in a source that has none yet
  local fresh
  fresh=$(mksource fresh)
  rmdir "$fresh/spaces"
  cd "$fresh"
  run wsm create first
  [ "$status" -eq 0 ]
  [ -f "$fresh/spaces/first/space.yml" ]
  cd "$HOME"
  run wsm create loose
  [ "$status" -eq 1 ]
  [[ "$output" == *"wsm create ORG/PATH"* ]]
}

@test "new --commit: the space.yml committed in its source, and only it (anfs-cgaui)" {
  src_git acme
  echo y > "$BATS_TEST_TMPDIR/srcs/acme/other"
  run wsm create acme/main/ops --commit
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local s="$BATS_TEST_TMPDIR/srcs/acme"
  [[ "$output" == *"committed $(git -C "$s" rev-parse --short HEAD) in "*"srcs/acme"* ]]
  [ "$(git -C "$s" log -1 --format=%s)" = "wsm create acme/main/ops" ]
  [ "$(git -C "$s" show --name-only --format= HEAD)" = spaces/main/ops/space.yml ]
  [ "$(git -C "$s" status --porcelain)" = "?? other" ]
}

@test "new inside an installed space creates it in the source and installs it" {
  space_file acme main/tech/web/index.md
  src_git acme
  wsm install acme/main/tech >/dev/null
  cd "$SPACES/acme/main/tech"
  run wsm create web
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/main/tech/web/space.yml" ]
  [ -L "$SPACES/acme/main/tech/web/space.yml" ]
  [[ "$output" == *"next: commit it in "*"srcs/acme (--commit does it)"* ]]
  # it took the file below it, whose link was already right
  [ "$(ls_field acme/main/tech/web status)" = ok ]
  [ "$(ls_field acme/main/tech status)" = ok ]
  # where no space around it is installed, it is only created
  cd "$SPACES/acme"
  run wsm create ops
  [ "$status" -eq 0 ]
  [ ! -e "$SPACES/acme/ops" ]
}

@test "add moves a file into the source, into its nearest space, and links it back" {
  local src="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  space_def acme main <<<'repositories: []'
  wsm install acme/main acme/main/tech >/dev/null
  cd "$SPACES/acme/main"
  echo vault > widget.yml
  mkdir -p tech/docs && echo n > tech/docs/n.md
  run wsm file adopt widget.yml tech/docs
  [ "$status" -eq 0 ]
  [[ "$output" == *"added acme/main/widget.yml"*"added acme/main/tech/docs/n.md"* ]]
  [ "$(cat "$src/main/widget.yml")" = vault ]
  [ -f "$src/main/tech/docs/n.md" ]
  [ -L widget.yml ] && [ -L tech/docs/n.md ]
  [ "$(ls_field acme/main status)" = ok ]
  [ "$(ls_field acme/main/tech status)" = ok ]
  # add links as install does, so the next install finds them linked
  run wsm install acme/main/tech
  [[ "$output" == *"linked 0 of 2 file(s)"* ]]
  cd "$HOME"
  wsm remove -y acme/main acme/main/tech >/dev/null
  [ ! -e "$SPACES/acme" ]
}

@test "add refuses what is not a space's own: clones, repositories, ignored files, no space, the source" {
  local a src="$BATS_TEST_TMPDIR/srcs/acme"
  a=$(mkbare alpha)
  space_def acme main/tech <<YML
repositories:
  - url: $a
    path: repos/alpha
YML
  git -C "$src" init -q
  printf '.env\n' > "$src/.gitignore"
  wsm install acme/main/tech >/dev/null
  cd "$SPACES/acme/main/tech"
  echo x > repos/alpha/x
  echo s > .env
  run wsm file adopt repos/alpha/x
  [ "$status" -ne 0 ] && [[ "$output" == *"inside a git repo"* ]]
  run wsm file adopt repos/alpha
  [ "$status" -ne 0 ]
  run wsm file adopt .env
  [ "$status" -ne 0 ] && [[ "$output" == *"ignored by acme's .gitignore"* ]]
  [ -f .env ] && [ ! -L .env ]
  run wsm file adopt .
  [ "$status" -eq 0 ]
  [ ! -e "$src/spaces/main/tech/.env" ]
  echo y > "$SPACES/acme/main/loose.md"
  run wsm file adopt "$SPACES/acme/main/loose.md"
  [ "$status" -ne 0 ] && [[ "$output" == *"not in any space of acme"* ]]
  run wsm file adopt "$src/spaces/main/tech/space.yml"
  [ "$status" -ne 0 ] && [[ "$output" == *"already in the source acme"* ]]
  echo y > "$HOME/elsewhere.txt"
  run wsm file adopt "$HOME/elsewhere.txt"
  [ "$status" -ne 0 ] && [[ "$output" == *"not in the spaces tree"* ]]
}

@test "add puts a copy where the source has the file back in the source, only when named" {
  local src="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  space_file acme main/tech/README.md readme
  wsm install acme/main/tech >/dev/null
  cd "$SPACES/acme/main/tech"
  rm README.md && echo edited > README.md
  run wsm ls acme/main/tech
  [[ "$output" == *"1 in the way"* ]]
  run wsm file adopt .
  [ "$(cat "$src/main/tech/README.md")" = readme ]
  [[ "$output" == *"wsm file adopt"*"README.md puts it in the source"* ]]
  run wsm file adopt README.md
  [ "$status" -eq 0 ]
  [[ "$output" == *"updated acme/main/tech/README.md"* ]]
  [ "$(cat "$src/main/tech/README.md")" = edited ]
  [ -L README.md ]
  run wsm ls acme/main/tech
  [[ "$output" == *$'\tok\t'* ]]
}

# --- implode -------------------------------------------------------------------------------

@test "implode unlinks every space and deletes the state, backups included, keeping clones" {
  local a
  a=$(mkbare alpha)
  space_def acme spikes/tech <<YML
repositories:
  - url: $a
    path: alpha
YML
  mkdir -p "$SPACES/acme/main/tech" && echo mine > "$SPACES/acme/main/tech/space.yml"
  wsm install -y -f acme/ >/dev/null
  [ -f "$XDG_STATE_HOME/wsm/backup/acme/main/tech/space.yml" ]
  run wsm implode </dev/null
  [ "$status" -ne 0 ]
  run wsm implode -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"the backups install -f made included"* ]]
  [ ! -e "$XDG_STATE_HOME/wsm" ]
  [ ! -e "$SPACES/acme/main" ]
  [ -f "$SPACES/acme/spikes/tech/alpha/README" ]
  [ -z "$(find "$SPACES" -type l)" ]
}

# --- completion ----------------------------------------------------------------------------

@test "completion: ids and prefixes from the sources' file names; remove and cd the installed ones" {
  space_def acme <<<'repositories: []'
  wsm install acme/main/tech >/dev/null
  run wsm __complete install ""
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | LC_ALL=C sort | tr '\n' ' ')" = "$(printf '%s\n' acme acme/ acme/main/ acme/main/finance acme/main/finance/ acme/main/tech acme/main/tech/ acme/spikes/ acme/spikes/tech acme/spikes/tech/ | LC_ALL=C sort | tr '\n' ' ')" ]
  run wsm __complete remove ""
  [ "$(cut -f1 <<< "$output" | tr '\n' ' ')" = "acme/main/tech " ]
  run wsm __complete path ""
  [ "$(cut -f1 <<< "$output" | tr '\n' ' ')" = "acme/main/tech tech " ]
}
