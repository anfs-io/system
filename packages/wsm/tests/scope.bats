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

@test "ls: inside an organisation's folder, its spaces at and below it and one line on stderr; outside, every one" {
  wsm install acme acme/tech >/dev/null
  cd "$SPACES/acme/tech"
  run --separate-stderr wsm ls
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme/tech" ]
  [ "$stderr" = "acme/tech and below (from the current directory); --all for every organisation" ]
  cd "$SPACES/acme"
  run --separate-stderr wsm ls
  [ "$(cut -f1 <<< "$output" | xargs)" = "acme acme/tech" ]
  [ "$stderr" = "acme and below (from the current directory); --all for every organisation" ]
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
  [[ "$stderr" == "gamma and below (from the current directory)"* ]]
}

@test "ls: ANFS_SCOPE=all (the default), anfs.local.env's value, and a run by another tool" {
  wsm install acme >/dev/null
  cd "$SPACES/acme"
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

@test "new: a bare name is a child of the space you are in, said with -v or -n; with a / as written" {
  wsm install acme acme/tech >/dev/null
  cd "$SPACES/acme"
  run --separate-stderr wsm create marketing
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing/space.yml" ]
  run --separate-stderr wsm create sales -v
  [ "$status" -eq 0 ]
  [ "$stderr" = "wsm: new acme/sales (from the current directory)" ]
  [ -f "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing/space.yml" ]
  cd "$SPACES/acme/tech"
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
  cd "$SPACES/acme"
  run --separate-stderr wsm install tech -v
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech (from the current directory)"* ]]
  cd "$SPACES/acme/tech"
  run --separate-stderr wsm install web
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"(from the current directory)"* ]]
  [ -e "$SPACES/acme/tech/web/space.yml" ]
  run --separate-stderr wsm show web --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.space' <<< "$output")" = "acme/tech/web" ]
  run --separate-stderr wsm path web
  [ "$status" -eq 0 ]
  [ "$output" = "$SPACES/acme/tech/web" ]
  [ -z "$stderr" ]
  run --separate-stderr wsm path web -v
  [[ "$stderr" == "wsm: acme/tech/web (from the current directory)" ]]
  # the organisation's own name: the top of the walk up, said
  run --separate-stderr wsm path acme -v
  [ "$output" = "$SPACES/acme" ]
  [ "$stderr" = "wsm: acme (from the current directory)" ]
  # -n: a preview says it too
  run --separate-stderr wsm install -n web
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"wsm: acme/tech/web (from the current directory)"* ]]
  run --separate-stderr wsm remove -y web
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"(from the current directory)"* ]]
  [ ! -e "$SPACES/acme/tech/web/space.yml" ]
}

# The words a tab press offers for `wsm <words...> ""`, sorted on one line
offers() { wsm __complete "$@" "" </dev/null | cut -f1 | LC_ALL=C sort | xargs; }

@test "completion: every command that takes one SPACE offers the bare names of the children here too" {
  space_def acme marketing <<<'{}'   # as wsm create marketing makes it in acme's folder: not installed
  space_def acme tech/web <<<'{}'
  wsm install acme acme/tech >/dev/null
  cd "$SPACES/acme"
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
  cd "$SPACES/acme/tech"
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
  cd "$SPACES/acme/marketing"
  # the space itself (never the space around it, acme)
  run --separate-stderr wsm show marketing --json -v
  [ "$status" -eq 0 ] && [ "$(yq -p json -r .space <<< "$output")" = acme/marketing ]
  [[ "$stderr" == *"wsm: acme/marketing (from the current directory)"* ]]
  # a child, then a sibling
  run --separate-stderr wsm path web -v
  [ "$output" = "$SPACES/acme/marketing/web" ] && [ "$stderr" = "wsm: acme/marketing/web (from the current directory)" ]
  cd "$SPACES/acme/marketing/web"
  run --separate-stderr wsm path tech -v
  [ "$output" = "$SPACES/acme/tech" ] && [ "$stderr" = "wsm: acme/tech (from the current directory)" ]
  run --separate-stderr wsm show marketing --json
  [ "$(yq -p json -r .space <<< "$output")" = acme/marketing ]
  # installed only for path: acme/tech/api is defined, not installed
  cd "$SPACES/acme/tech"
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
  cd "$SPACES/acme/marketing/web"
  [ "$(offers path)" = "acme acme/marketing acme/marketing/web acme/tech marketing tech web" ]
}

@test "an organisation's name with no root space is its folder from anywhere, as outside every one (anfs-tylra)" {
  space_def beta tech <<<'{}'
  wsm install acme/tech beta/web beta/tech >/dev/null
  # beta has no root space: its folder, from its own spaces, its source's clone, another organisation
  for d in "$SPACES/beta" "$SPACES/beta/web" "$BATS_TEST_TMPDIR/srcs/beta/spaces/web" \
           "$HOME/.local/share/anfs/sources/beta/anfs" "$SPACES/acme/tech" "$HOME"; do
    cd "$d"
    run --separate-stderr wsm path beta
    [ "$status" -eq 0 ]
    [ "$output" = "$SPACES/beta" ]
  done
  # relative names still walk up first: tech in beta/web is beta's sibling, in acme its own
  cd "$HOME/.local/share/anfs/sources/beta/anfs"
  run --separate-stderr wsm path tech -v
  [ "$output" = "$SPACES/beta/tech" ]
  [ "$stderr" = "wsm: beta/tech (from the current directory)" ]
  run --separate-stderr wsm path beta/web
  [ "$output" = "$SPACES/beta/web" ]
  cd "$SPACES/acme/tech"
  run --separate-stderr wsm path tech
  [ "$output" = "$SPACES/acme/tech" ]
  # a name that is neither still fails, naming what was tried
  run --separate-stderr wsm path gamma
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no space gamma from the current directory (tried acme/tech/gamma, acme/gamma, gamma)"* ]]
}
