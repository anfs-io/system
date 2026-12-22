#!/usr/bin/env bats
# Lists and names that follow the directory (anfs-xt1ee, lib/anfs/scope.sh): with
# ANFS_SCOPE=directory, wsm ls, repo ls and skill ls with no SPEC inside an organisation's folder
# are that organisation's, said on stderr; --all or a SPEC wins; outside one, everything. A bare
# SPACE given to new, show, path, install or remove is a child of the space you are in.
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

@test "ls: inside an organisation's folder, its spaces and one line on stderr; outside, every one" {
  wsm install acme acme/tech >/dev/null
  cd "$HOME/spaces/acme/tech"
  run --separate-stderr wsm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme acme/tech" ]
  [ "$stderr" = "acme (from the current directory); --all for every organisation" ]
  run --separate-stderr wsm ls --all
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
  [[ "$stderr" == "gamma (from the current directory)"* ]]
}

@test "ls: ANFS_SCOPE=all (the default), anfs.local.env's value, and a run by another tool" {
  wsm install acme >/dev/null
  cd "$HOME/spaces/acme"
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
  [[ "$stderr" == "acme (from the current directory)"* ]]
  run --separate-stderr wsm repo ls -a
  [ "$(cut -f1 <<< "$output" | sort | xargs)" = "acme/tech/a beta/web/b" ]
  run --separate-stderr wsm skill ls
  [ "$status" -eq 0 ]
  [[ "$stderr" == "acme (from the current directory)"* ]]
}

@test "new: a bare name is a child of the space you are in, said first; with a / as written" {
  wsm install acme acme/tech >/dev/null
  cd "$HOME/spaces/acme"
  run --separate-stderr wsm new marketing
  [ "$status" -eq 0 ]
  [ "$stderr" = "wsm: new acme/marketing (from the current directory)" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing/space.yml" ]
  cd "$HOME/spaces/acme/tech"
  run --separate-stderr wsm new frontend
  [ "$status" -eq 0 ]
  [[ "$stderr" == "wsm: new acme/tech/frontend (from the current directory)" ]]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech/frontend/space.yml" ]
  run --separate-stderr wsm new beta/api
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/beta/spaces/api/space.yml" ]
}

@test "new: outside every organisation a bare name is refused, naming the form; an organisation's own name is its root space" {
  cd "$HOME"
  run --separate-stderr wsm new marketing
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"wsm new <org>/marketing"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing" ]
  run wsm new beta
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/srcs/beta/spaces/space.yml" ]
  # ANFS_SCOPE=all: as before (a path below where you are)
  cd "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech"
  run --separate-stderr env ANFS_SCOPE=all "$WSM" new deep
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/tech/deep/space.yml" ]
}

@test "show, path, install and remove: a bare name against the directory, else as always" {
  space_def acme tech/web <<<'{}'
  wsm install acme >/dev/null
  cd "$HOME/spaces/acme"
  run --separate-stderr wsm install tech
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech (from the current directory)"* ]]
  cd "$HOME/spaces/acme/tech"
  run --separate-stderr wsm install web
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech/web (from the current directory)"* ]]
  run --separate-stderr wsm show web --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.space' <<< "$output")" = "acme/tech/web" ]
  run --separate-stderr wsm path web
  [ "$status" -eq 0 ]
  [ "$output" = "$HOME/spaces/acme/tech/web" ]
  [[ "$stderr" == "wsm: acme/tech/web (from the current directory)" ]]
  # a name that is no child here is looked up as always: no line
  run --separate-stderr wsm path acme
  [ "$output" = "$HOME/spaces/acme" ]
  [ -z "$stderr" ]
  run --separate-stderr wsm remove -y web
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech/web (from the current directory)"* ]]
  [ ! -e "$HOME/spaces/acme/tech/web/space.yml" ]
}
