#!/usr/bin/env bats
# Lists, actions and names that follow the directory (anfs-xt1ee, anfs-pdmzq, lib/anfs/scope.sh):
# with ANFS_SCOPE=directory, the lists (ls, repo ls|show, skill ls, policy ls) and the actions on
# several spaces' things (repo push|install, skill install, mcp apply) with no SPEC follow the
# active space, the current directory's (it and its subspaces), a list saying so on stderr;
# --space or a SPEC wins; outside every organisation, everything. A bare SPACE given to new,
# show, path, install or remove is a child of the space you are in.
# Run: bats packages/wsm/tests/scope.bats

bats_require_minimum_version 1.5.0
load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  mksource beta >/dev/null
  NOID=1 space_def acme <<<'{}'
  space_def acme tech <<<'{}'
  space_def beta web <<<'{}'
  export ANFS_SCOPE=directory
}

spaces() { cut -f1 <<< "$output" | grep -v 'from the current directory' | sort | xargs; }

@test "ls: inside an organisation's folder, its spaces at and below it and one line on stderr; outside, every one" {
  wsm install acme acme/tech >/dev/null
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme/tech" ]
  [ "$stderr" = "acme/tech and below (from the current directory); --space all for every space" ]
  cd "$ORGS/acme/spaces"
  run --separate-stderr wsm ls
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme acme/tech" ]
  [ "$stderr" = "acme and below (from the current directory); --space all for every space" ]
  run --separate-stderr wsm ls --space all
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme acme/tech beta/web" ]
  [ -z "$stderr" ]
  # an organisation named wins over the directory
  run --separate-stderr wsm ls beta/
  [ "$(cut -f1 <<< "$output" | xargs)" = "beta/web" ]
  [ -z "$stderr" ]
  # --json: scoped, no line
  run --separate-stderr wsm ls --json
  [ "$(yq -p json -r '.[].space' <<< "$output" | xargs)" = "acme acme/tech" ]
  [ -z "$stderr" ]
  cd "$HOME"
  run --separate-stderr wsm ls
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme acme/tech beta/web" ]
  [ -z "$stderr" ]
}

@test "ls: a source checkout is its organisation's folder; an organisation with no spaces lists none" {
  cd "$BATS_TEST_TMPDIR/srcs/beta/spaces/web"
  run --separate-stderr wsm ls
  [ "$(cut -f1 <<< "$output" | xargs)" = "beta/web" ]
  mkdir -p "$HOME/.local/share/anfs/sources/gamma/anfs/packages"
  cd "$HOME/.local/share/anfs/sources/gamma/anfs/packages"
  run --separate-stderr wsm ls
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == "gamma and below (from the current directory)"* ]]
}

@test "ls: ANFS_SCOPE=all (the default), anfs.local.env's value, and a run by another tool" {
  wsm install acme >/dev/null
  cd "$ORGS/acme/spaces"
  run --separate-stderr env -u ANFS_SCOPE "$WSM" ls
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme acme/tech beta/web" ]
  mkdir -p "$HOME/.config/anfs"
  echo ANFS_SCOPE=directory >> "$HOME/.config/anfs/anfs.local.env"
  run --separate-stderr env -u ANFS_SCOPE "$WSM" ls
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme acme/tech" ]
  # another tool's run (its pid in ANFS_SCOPE_RUN): every organisation's
  run --separate-stderr env ANFS_SCOPE_RUN=1 "$WSM" ls --json
  [ "$(yq -p json -r '.[].space' <<< "$output" | sort | xargs)" = "acme acme/tech beta/web" ]
  [ -z "$stderr" ]
}

@test "repo ls and skill ls follow the directory too" {
  space_def beta web <<'EOF2'
repositories:
  - {url: "file:///nowhere/b", path: b}
EOF2
  space_def acme tech <<'EOF2'
repositories:
  - {url: "file:///nowhere/a", path: a}
EOF2
  cd "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech"
  run --separate-stderr wsm repo ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme/tech/a" ]
  [[ "$stderr" == "acme/tech and below (from the current directory)"* ]]
  run --separate-stderr wsm repo ls --space all
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme/tech/a beta/web/b" ]
  run --separate-stderr wsm skill ls
  [ "$status" -eq 0 ]
  [[ "$stderr" == "acme/tech and below (from the current directory)"* ]]
}

@test "new: a bare name is a child of the space you are in, said with -v or -n; with a / as written" {
  wsm install acme acme/tech >/dev/null
  cd "$ORGS/acme/spaces"
  run --separate-stderr wsm create marketing
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing/space.yml" ]
  run --separate-stderr wsm create sales -v
  [ "$status" -eq 0 ]
  [ "$stderr" = "wsm: new acme/sales (from the current directory)" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing/space.yml" ]
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm -v new frontend
  [ "$status" -eq 0 ]
  [[ "$stderr" == "wsm: new acme/tech/frontend (from the current directory)" ]]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech/frontend/space.yml" ]
  run --separate-stderr wsm create beta/api
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/beta/spaces/api/space.yml" ]
}

@test "new: outside every organisation a bare name is refused, naming the form; an organisation's own name is its root space" {
  cd "$HOME"
  run --separate-stderr wsm create marketing
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"wsm create <org>/marketing"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing" ]
  run wsm create beta
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/srcs/beta/spaces/space.yml" ]
  # ANFS_SCOPE=all: as before (a path below where you are)
  cd "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech"
  run --separate-stderr env ANFS_SCOPE=all "$WSM" create deep
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech/deep/space.yml" ]
}

@test "show, path, install and remove: a bare name against the directory, else as always; said with -v" {
  space_def acme tech/web <<<'{}'
  wsm install acme >/dev/null
  cd "$ORGS/acme/spaces"
  run --separate-stderr wsm install tech -v
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech (from the current directory)"* ]]
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm install web
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"(from the current directory)"* ]]
  [ -e "$ORGS/acme/spaces/tech/web/space.yml" ]
  run --separate-stderr wsm show web --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.space' <<< "$output")" = "acme/tech/web" ]
  run --separate-stderr wsm path web
  [ "$status" -eq 0 ]
  [ "$output" = "$ORGS/acme/spaces/tech/web" ]
  [ -z "$stderr" ]
  run --separate-stderr wsm path web -v
  [[ "$stderr" == "wsm: acme/tech/web (from the current directory)" ]]
  # the organisation's own name: the top of the walk up, said
  run --separate-stderr wsm path acme -v
  [ "$output" = "$ORGS/acme/spaces" ]
  [ "$stderr" = "wsm: acme (from the current directory)" ]
  # -n: a preview says it too
  run --separate-stderr wsm install -n web
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech/web (from the current directory)"* ]]
  run --separate-stderr wsm remove -y web
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"(from the current directory)"* ]]
  [ ! -e "$ORGS/acme/spaces/tech/web/space.yml" ]
}

# The words a tab press offers for `wsm <words...> ""`, sorted on one line
offers() { wsm __complete "$@" "" </dev/null | cut -f1 | LC_ALL=C sort | xargs; }

@test "completion: every command that takes one SPACE offers the bare names of the children here too" {
  space_def acme marketing <<<'{}'   # as wsm create marketing makes it in acme's folder: not installed
  space_def acme tech/web <<<'{}'
  wsm install acme acme/tech >/dev/null
  cd "$ORGS/acme/spaces"
  # not installed: what takes any space (install, show) offers it by its bare name
  [ "$(offers install)" = "acme acme/ acme/marketing acme/marketing/ acme/tech acme/tech/ acme/tech/web acme/tech/web/ beta/ beta/web beta/web/ marketing tech" ]
  [ "$(offers show)" = "acme acme/marketing acme/tech acme/tech/web beta/web marketing tech" ]
  # the installed only (remove, rm, new, cd, path): tech here, never marketing
  [ "$(offers remove)" = "acme acme/tech tech" ]
  [ "$(offers rm)" = "acme acme/tech tech" ]
  [ "$(offers cd)" = "acme acme/tech tech" ]
  [ "$(offers path)" = "acme acme/tech tech" ]
  wsm install acme/marketing >/dev/null
  [ "$(offers cd)" = "acme acme/marketing acme/tech marketing tech" ]
  [ "$(offers show)" = "acme acme/marketing acme/tech acme/tech/web beta/web marketing tech" ]
  # in a child: its children, itself and its siblings (the walk up)
  cd "$ORGS/acme/spaces/tech"
  [ "$(offers show)" = "acme acme/marketing acme/tech acme/tech/web beta/web marketing tech web" ]
  # ANFS_SCOPE=all, or outside every organisation: the ids alone, as before
  ANFS_SCOPE=all run offers show
  [ "$output" = "acme acme/marketing acme/tech acme/tech/web beta/web" ]
  cd "$HOME"
  [ "$(offers remove)" = "acme acme/marketing acme/tech" ]
}

@test "a bare name walks up: a child, the space itself, a sibling, ... the organisation's; none fails naming them" {
  space_def acme marketing <<<'{}'
  space_def acme marketing/web <<<'{}'
  space_def acme tech/api <<<'{}'
  wsm install acme acme/marketing acme/marketing/web acme/tech >/dev/null
  cd "$ORGS/acme/spaces/marketing"
  # the space itself (never the space around it, acme)
  run --separate-stderr wsm show marketing --json -v
  [ "$status" -eq 0 ] && [ "$(yq -p json -r .space <<< "$output")" = acme/marketing ]
  [[ "$stderr" == *"wsm: acme/marketing (from the current directory)"* ]]
  # a child, then a sibling
  run --separate-stderr wsm path web -v
  [ "$output" = "$ORGS/acme/spaces/marketing/web" ] && [ "$stderr" = "wsm: acme/marketing/web (from the current directory)" ]
  cd "$ORGS/acme/spaces/marketing/web"
  run --separate-stderr wsm path tech -v
  [ "$output" = "$ORGS/acme/spaces/tech" ] && [ "$stderr" = "wsm: acme/tech (from the current directory)" ]
  run --separate-stderr wsm show marketing --json
  [ "$(yq -p json -r .space <<< "$output")" = acme/marketing ]
  # installed only for path: acme/tech/api is defined, not installed
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm path api
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no space api from the current directory (tried acme/tech/api, acme/api, api)"* ]]
  run --separate-stderr wsm show api --json
  [ "$status" -eq 0 ] && [ "$(yq -p json -r .space <<< "$output")" = acme/tech/api ]
  run --separate-stderr wsm show nothing
  [ "$status" -eq 1 ] && [[ "$stderr" == *"(tried acme/tech/nothing, acme/nothing, nothing)"* ]]
  # an organisation's root space by its name, as written: beta's
  run --separate-stderr wsm show beta --json
  [ "$status" -eq 1 ]
  space_def beta <<<'{}'
  run --separate-stderr wsm show beta --json
  [ "$status" -eq 0 ] && [ "$(yq -p json -r .space <<< "$output")" = beta ]
  # completion offers what the walk reaches: from marketing/web, web itself, marketing, tech
  cd "$ORGS/acme/spaces/marketing/web"
  [ "$(offers path)" = "acme acme/marketing acme/marketing/web acme/tech marketing tech web" ]
}

@test "an organisation's name with no root space is its folder from anywhere, as outside every one (anfs-tylra)" {
  space_def beta tech <<<'{}'
  wsm install acme/tech beta/web beta/tech >/dev/null
  # beta has no root space: its folder, from its own spaces, its source's clone, another organisation
  for d in "$ORGS/beta/spaces" "$ORGS/beta/spaces/web" "$BATS_TEST_TMPDIR/srcs/beta/spaces/web" \
           "$HOME/.local/share/anfs/sources/beta/anfs" "$ORGS/acme/spaces/tech" "$HOME"; do
    cd "$d"
    run --separate-stderr wsm path beta
    [ "$status" -eq 0 ]
    [ "$output" = "$ORGS/beta/spaces" ]
  done
  # relative names still walk up first: tech in beta/web is beta's sibling, in acme its own
  cd "$HOME/.local/share/anfs/sources/beta/anfs"
  run --separate-stderr wsm path tech -v
  [ "$output" = "$ORGS/beta/spaces/tech" ]
  [ "$stderr" = "wsm: beta/tech (from the current directory)" ]
  run --separate-stderr wsm path beta/web
  [ "$output" = "$ORGS/beta/spaces/web" ]
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm path tech
  [ "$output" = "$ORGS/acme/spaces/tech" ]
  # a name that is neither still fails, naming what was tried
  run --separate-stderr wsm path gamma
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no space gamma from the current directory (tried acme/tech/gamma, acme/gamma, gamma)"* ]]
}

# A clone in each of acme/tech, acme/tech/web (its subspace), acme/other and beta/web, each one
# commit ahead of its bare remote (on PUSHES' branch); the source beta linked into acme/tech
_push_fixture() {
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  local a b c w
  a=$(mkbare alpha) b=$(mkbare beta) c=$(mkbare gamma) w=$(mkbare web)
  space_def acme tech <<YML
repositories:
  - url: $a
  - {source: beta, path: linked}
YML
  space_def acme tech/web <<YML
repositories:
  - url: $w
YML
  space_def acme other <<YML
repositories:
  - url: $c
YML
  space_def beta web <<YML
repositories:
  - url: $b
YML
  # the source beta, a clone with an upstream of its own
  git -C "$BATS_TEST_TMPDIR/srcs/beta" init -q -b main
  git -C "$BATS_TEST_TMPDIR/srcs/beta" add -A && git -C "$BATS_TEST_TMPDIR/srcs/beta" commit -q -m init
  git clone -q --bare "$BATS_TEST_TMPDIR/srcs/beta" "$BATS_TEST_TMPDIR/bare/beta-src.git"
  git -C "$BATS_TEST_TMPDIR/srcs/beta" remote add origin "$BATS_TEST_TMPDIR/bare/beta-src.git"
  git -C "$BATS_TEST_TMPDIR/srcs/beta" fetch -q origin && git -C "$BATS_TEST_TMPDIR/srcs/beta" branch -q -u origin/main
  wsm install acme/tech acme/tech/web acme/other beta/web >/dev/null
  git -C "$ORGS/acme/spaces/tech/alpha" commit -q --allow-empty -m a
  git -C "$ORGS/acme/spaces/tech/web/web" commit -q --allow-empty -m w
  git -C "$ORGS/acme/spaces/other/gamma" commit -q --allow-empty -m c
  git -C "$ORGS/beta/spaces/web/beta" commit -q --allow-empty -m b
  PUSH_BR=$(git -C "$ORGS/acme/spaces/tech/alpha" branch --show-current)
}

@test "repo push: inside a space, only the active space's and its subspaces'; -a and --all push those; --space all every one" {
  _push_fixture
  cd "$ORGS/acme/spaces/tech/alpha"
  # neither names nor --all: the usage error names the active space's alone
  run --separate-stderr wsm repo push
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"every one ahead of its upstream: acme/tech/alpha, acme/tech/web/web"* ]] || { echo "$stderr"; false; }
  # -v says which space (a command that changes things is silent otherwise)
  run --separate-stderr wsm repo push -v
  [[ "$stderr" == *"acme/tech and below (from the current directory); --space all for every space"* ]]
  run --separate-stderr wsm repo push -n -a
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/tech/alpha would push 1 acme/tech/web/web would push 1" ]
  [[ "$stderr" == *"acme/tech and below (from the current directory)"* ]]
  run --separate-stderr wsm repo push --all
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/tech/alpha pushed 1 acme/tech/web/web pushed 1" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/bare/gamma.git" rev-parse "$PUSH_BR")" != "$(git -C "$ORGS/acme/spaces/other/gamma" rev-parse HEAD)" ]
  # a name wins over the directory
  run --separate-stderr wsm repo push acme/other/gamma
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/other/gamma pushed 1" ]
  # --space all: every space's
  run --separate-stderr wsm repo push --all --space all
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "beta/web/beta pushed 1" ]
  [ -z "$stderr" ]
  # outside every organisation: every space's, as before
  git -C "$ORGS/acme/spaces/other/gamma" commit -q --allow-empty -m c2
  cd "$HOME"
  run --separate-stderr wsm repo push -n --all
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/other/gamma would push 1" ]
}

@test "repo ls|show, policy ls, repo install follow the active space (a subspace's folder: that space, not its organisation)" {
  _push_fixture
  cd "$ORGS/acme/spaces/tech/web"
  run --separate-stderr wsm repo ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme/tech/web/web" ]
  [ "$stderr" = "acme/tech/web and below (from the current directory); --space all for every space" ]
  run --separate-stderr wsm repo show
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme/tech/web/web" ]
  run --separate-stderr wsm policy ls --columns=space
  [ "$(sort -u <<< "$output" | xargs)" = "acme/tech/web" ]
  run --separate-stderr wsm repo ls --space all
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme/other/gamma acme/tech/alpha acme/tech/linked acme/tech/web/web beta/web/beta" ]
  # an action: what it took is said with -n
  rm -rf "$ORGS/acme/spaces/other/gamma"
  run --separate-stderr wsm repo install -n
  [ "$status" -eq 0 ]
  [[ "$output" != *gamma* ]]
  [[ "$stderr" == *"acme/tech/web and below (from the current directory)"* ]]
  cd "$ORGS/acme/spaces/other"
  run --separate-stderr wsm repo install
  [ "$status" -eq 0 ]
  [ -d "$ORGS/acme/spaces/other/gamma/.git" ]
  # another tool's run (the ui's RPC): every space's
  run --separate-stderr env ANFS_SCOPE_RUN=1 "$WSM" repo ls --json
  [ "$(yq -p json -r '.[].repository' <<< "$output" | wc -l | tr -d ' ')" = 5 ]
}

@test "repo push|show: a source: entry's id, as repo ls prints it, is the source's clone, pushed as anfs source push pushes it" {
  _push_fixture
  git -C "$BATS_TEST_TMPDIR/srcs/beta" commit -q --allow-empty -m s
  cd "$HOME"
  run --separate-stderr wsm repo ls acme/tech
  [[ "$output" == *$'acme/tech/linked	unpushed'* ]] || { echo "$output"; false; }
  run --separate-stderr wsm repo push -n acme/tech/linked
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/tech/linked would push 1" ]
  [[ "$stderr" == *"wsm: acme/tech/linked is the source beta/anfs: its clone"*"as anfs source push beta/anfs pushes it"* ]] || { echo "$stderr"; false; }
  run --separate-stderr wsm repo push acme/tech/linked
  [ "$status" -eq 0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/bare/beta-src.git" rev-parse main)" = "$(git -C "$BATS_TEST_TMPDIR/srcs/beta" rev-parse HEAD)" ]
  # a spec takes it too, and --json says nothing else
  git -C "$BATS_TEST_TMPDIR/srcs/beta" commit -q --allow-empty -m s2
  run --separate-stderr wsm repo push --json acme/tech
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | .repository + " " + .status' <<< "$output" | xargs)" = "acme/tech/alpha pushed 1 acme/tech/linked pushed 1" ]
  [ -z "$stderr" ]
  run --separate-stderr wsm repo show acme/tech/linked
  [ "$status" -eq 0 ]
  [[ "$output" == "acme/tech/linked"$'	'"no id"* ]] || { echo "$output"; false; }
  # --new never writes into a source's clone
  run --separate-stderr wsm repo show --new acme/tech/linked
  [ "$status" -eq 0 ]
  [[ "$output" == *"no id (a source's: not written)"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/beta/.anfs/id" ]
}

@test "repo push: a source linked into two spaces is one clone, pushed once; each row's count what its upstream gained" {
  _push_fixture
  # beta's source linked into a second space too
  space_def acme two <<YML
repositories:
  - {source: beta, path: anfs}
YML
  wsm install acme/two >/dev/null
  [ "$(readlink "$ORGS/acme/spaces/two/anfs")" = "$(readlink "$ORGS/acme/spaces/tech/linked")" ]
  local bare="$BATS_TEST_TMPDIR/bare/beta-src.git" src="$BATS_TEST_TMPDIR/srcs/beta" before
  git -C "$src" commit -q --allow-empty -m s
  cd "$HOME"
  # repo ls lists the link in each space
  run --separate-stderr wsm repo ls --space all
  [[ "$output" == *$'acme/tech/linked\tunpushed'* && "$output" == *$'acme/two/anfs\tunpushed'* ]] || { echo "$output"; false; }
  # --all, every space: the clone once, under its first id, beside the space's own ones
  run --separate-stderr wsm repo push -n --all --space all
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | sort | xargs)" = "acme/other/gamma would push 1 acme/tech/alpha would push 1 acme/tech/linked would push 1 acme/tech/web/web would push 1 beta/web/beta would push 1" ] || { echo "$output"; false; }
  # named by both ids: one row, one push
  before=$(git -C "$bare" rev-parse main)
  run --separate-stderr wsm repo push acme/tech/linked acme/two/anfs
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/tech/linked pushed 1" ] || { echo "$output"; false; }
  [ "$(git -C "$bare" rev-list --count "$before..main")" = 1 ]
  [ "$(git -C "$bare" rev-parse main)" = "$(git -C "$src" rev-parse HEAD)" ]
  # two commits, a spec over both spaces and --all: "pushed 2", once, and the upstream gained 2
  git -C "$src" commit -q --allow-empty -m s2
  git -C "$src" commit -q --allow-empty -m s3
  before=$(git -C "$bare" rev-parse main)
  run --separate-stderr wsm repo push --json acme/
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.repository | test("linked|anfs")) | .repository + " " + .status' <<< "$output" | xargs)" = "acme/tech/linked pushed 2" ] || { echo "$output"; false; }
  [ "$(git -C "$bare" rev-list --count "$before..main")" = 2 ]
  git -C "$src" commit -q --allow-empty -m s4
  run --separate-stderr wsm repo push --all --space acme/two,acme/tech
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | grep -c 'pushed')" = "$(wc -l <<< "$output" | tr -d ' ')" ]
  [ "$(grep -cE '^acme/(tech/linked|two/anfs)' <<< "$output")" = 1 ]
  [ "$(git -C "$bare" rev-parse main)" = "$(git -C "$src" rev-parse HEAD)" ]
  # nothing left for anfs source push, the same clone
  run --separate-stderr wsm repo push acme/two/anfs
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | xargs)" = "acme/two/anfs up to date" ]
}

@test "--space a,b: those spaces and their subspaces in place of the active space, a list's filter flag of its space key" {
  space_def acme tech/web <<<'{}'
  space_def acme other <<<'{}'
  wsm install acme acme/tech acme/other >/dev/null
  cd "$ORGS/acme/spaces/tech"
  # ids, from inside another space: no line on stderr (the spaces are named)
  run --separate-stderr wsm ls --space acme/other,beta/web
  [ "$status" -eq 0 ]
  [ "$(spaces)" = "acme/other beta/web" ] || { echo "$output"; false; }
  [ -z "$stderr" ]
  # an id is it and its subspaces; --space=VALUE too
  run --separate-stderr wsm ls --space=acme/tech --columns=space
  [ "$(xargs <<< "$output")" = "acme/tech acme/tech/web" ]
  # a name from the active space (other: acme/other, a sibling), an organisation's name (its spaces)
  run --separate-stderr wsm ls --space other,beta --columns=space
  [ "$status" -eq 0 ]
  [ "$(sort <<< "$output" | xargs)" = "acme/other beta/web" ] || { echo "$output"; false; }
  # a glob, as the filter takes one (no /: a space's name after its organisation)
  run --separate-stderr wsm ls --space 'w*' --columns=space
  [ "$(xargs <<< "$output")" = "beta/web" ]
  # the other lists take it the same way, and the actions declare it
  run --separate-stderr wsm policy ls --space other,beta/web --columns=space
  [ "$(sort -u <<< "$output" | xargs)" = "acme/other beta/web" ]
  run --separate-stderr wsm skill ls --space beta/web
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  run --separate-stderr wsm skill install -n --space acme/other
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"from the current directory"* ]]
  run wsm repo push -h
  [[ "$output" == *"--space <SPACES>"* ]]
}

@test "--space all: every space, from inside one; all is a keyword, never a space's name" {
  wsm install acme acme/tech >/dev/null
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm ls --space all
  [ "$status" -eq 0 ]
  [ "$(spaces)" = "acme acme/tech beta/web" ]
  [ -z "$stderr" ]
  run --separate-stderr wsm ls --space ALL --json
  [ "$(yq -p json -r '.[].space' <<< "$output" | sort | xargs)" = "acme acme/tech beta/web" ]
  # wsm create and wsm validate refuse a space named all, at any level, an organisation's too
  run wsm create acme/all </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'all' cannot be a space's name: wsm takes it as a keyword where a space is named (--space all)"* ]] || { echo "$output"; false; }
  [ ! -e "$BATS_TEST_TMPDIR/srcs/acme/spaces/all" ]
  run wsm create acme/tech/all </dev/null
  [ "$status" -eq 64 ]
  run wsm create acme/tech/allx </dev/null
  [ "$status" -eq 0 ]
  space_def acme all <<<'{}'
  run wsm validate acme/all </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == "acme/all"$'\t'"error"$'\t'"id"$'\t'"'all' cannot be a space's name"* ]] || { echo "$output"; false; }
}

@test "--space: a name that is no space exits 1 naming it; with a SPEC, twice, or empty, a usage error" {
  wsm install acme/tech >/dev/null
  cd "$ORGS/acme/spaces/tech"
  run --separate-stderr wsm ls --space beta/web,nope
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"nope"* ]] || { echo "$stderr"; false; }
  [ -z "$output" ]
  run --separate-stderr wsm repo ls --space gamma/
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"gamma"* ]]
  run --separate-stderr wsm repo push --all --space beta/nope
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"--space: no space 'beta/nope'"* ]] || { echo "$stderr"; false; }
  run --separate-stderr wsm ls --space 'zz*'
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no space matches 'zz*'"* ]]
  run --separate-stderr wsm ls acme/ --space beta
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"a SPEC or --space, not both"* ]]
  run --separate-stderr wsm ls --space acme --space beta
  [ "$status" -eq 64 ]
  run --separate-stderr wsm repo show --space acme --space beta
  [ "$status" -eq 64 ]
  run --separate-stderr wsm ls --space ,
  [ "$status" -eq 64 ]
  # --all-spaces is gone
  run --separate-stderr wsm ls --all-spaces
  [ "$status" -eq 64 ]
}

@test "repo push --all --space a,b: those spaces' ahead ones; names and --space, a usage error" {
  _push_fixture
  cd "$ORGS/acme/spaces/tech/alpha"
  run --separate-stderr wsm repo push -n --all --space acme/other,beta/web
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | sort | xargs)" = "acme/other/gamma would push 1 beta/web/beta would push 1" ] || { echo "$output"; false; }
  run --separate-stderr wsm repo push --all --space other,beta
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | sort | xargs)" = "acme/other/gamma pushed 1 beta/web/beta pushed 1" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/bare/gamma.git" rev-parse "$PUSH_BR")" = "$(git -C "$ORGS/acme/spaces/other/gamma" rev-parse HEAD)" ]
  # the active space's stay unpushed
  [ "$(git -C "$BATS_TEST_TMPDIR/bare/alpha.git" rev-parse "$PUSH_BR")" != "$(git -C "$ORGS/acme/spaces/tech/alpha" rev-parse HEAD)" ]
  run --separate-stderr wsm repo push acme/tech --space beta
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"names or --space, not both"* ]]
  # repo ls and repo show: the same spaces
  run --separate-stderr wsm repo ls --space acme/other,beta/web
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme/other/gamma beta/web/beta" ]
  run --separate-stderr wsm repo show --space tech/web
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme/tech/web/web" ]
  run --separate-stderr wsm repo install -n --space beta/web
  [ "$status" -eq 0 ]
  [[ "$output" == beta/web* ]]
}
