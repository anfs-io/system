#!/usr/bin/env bats
# wsm ls: SPACE STATE HARNESS LEASE NEXT (the person's, 2026-12-24). STATE is one of ok, not
# installed, incomplete (something space.yml declares missing or wrong on disk), stale (what
# install records elsewhere differs: the coordinator's policy, anfs:), invalid (space.yml does not
# validate), or not in the source; NEXT the command that fixes the row and why. --json keeps every
# old key (status, note, the counts) and adds state, harness, lease, next and reason. With no SPEC
# and ANFS_SCOPE=directory, the spaces at and below the current directory. HARNESS and LEASE are
# lease.bats'.
# Run: bats packages/wsm/tests/list.bats

load helper
bats_require_minimum_version 1.5.0

setup() {
  wsm_setup
  mksource acme >/dev/null
}

# <key> of space <id>'s row, as --json gives it (null: null)
field() { wsm ls "$1" --json 2>/dev/null | yq -p json -r ".[0].$2"; }

@test "the table is SPACE STATE HARNESS LEASE NEXT; --json keeps every old key and adds the new" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  ANFS_TABLE=aligned run wsm ls acme
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^SPACE\ +STATE\ +HARNESS\ +LEASE\ +NEXT$ ]] || { echo "$output"; false; }
  run wsm ls --json
  [ "$(yq -p json -r '.[0] | keys | join(" ")' <<< "$output")" = "space state harness lease_summary next_summary status coordinator_kind note dir missing wrong in_the_way leftover id coordinator coordinator_holder file lease next reason" ]
}

@test "ok: installed as space.yml says; NEXT -" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  run wsm ls acme
  [ "$status" -eq 0 ] && [ "$output" = $'acme\tok\t-\t-\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.state, .status, (.next | tag), (.reason | tag)] | join(" ")')" = 'ok ok !!null !!null' ]
}

@test "not installed: NEXT wsm install" {
  space_def acme <<<'id: acmeroot22'
  run wsm ls acme
  [ "$output" = $'acme\tnot installed\t-\t-\twsm install acme (to use it here)' ] || { echo "$output"; false; }
  [ "$(field acme next)" = "wsm install acme" ] && [ "$(field acme reason)" = "to use it here" ]
  [ "$(field acme status)" = "not installed" ]
}

@test "incomplete: a file missing, a leftover; NEXT wsm install, the counts its reason; STATUS and NOTE as before" {
  space_def acme <<<'id: acmeroot22'
  space_file acme gone.md
  wsm install acme >/dev/null
  rm "$BATS_TEST_TMPDIR/srcs/acme/spaces/gone.md"
  space_file acme new.md
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 missing, 1 leftover)' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.status, .note, .missing, .leftover, .next, .reason] | join("|")')" = 'partial|1 missing, 1 leftover|1|1|wsm install acme|1 missing, 1 leftover' ]
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "incomplete: a repository not cloned, a source's link not made; NEXT wsm install (N repos missing)" {
  local bare
  bare=$(mkbare app)
  mksource lib >/dev/null
  space_def acme <<EOF
id: acmeroot22
repositories:
  - {url: "file://$bare", path: app}
  - {source: lib, path: lib}
EOF
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ] || { wsm ls acme; false; }
  rm -rf "$WSM_SPACES_HOME/acme/app"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 repo missing)' ] || { echo "$output"; false; }
  rm "$WSM_SPACES_HOME/acme/lib"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (2 repos missing)' ] || { echo "$output"; false; }
  # the old NOTE counted the source's link as a missing link; it still does
  [ "$(field acme note)" = "1 missing" ]
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "incomplete: a path in the way; NEXT wsm install -f" {
  space_def acme <<<'id: acmeroot22'
  space_file acme a.md
  wsm install acme >/dev/null
  rm "$WSM_SPACES_HOME/acme/a.md"
  echo mine > "$WSM_SPACES_HOME/acme/a.md"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install -f acme (1 in the way)' ] || { echo "$output"; false; }
}

@test "incomplete: no id; NEXT wsm id --new, beside wsm install when both" {
  NOID=1 space_def acme <<<'{}'
  space_file acme a.md
  wsm install acme >/dev/null
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm id --new acme (no id)' ] || { echo "$output"; false; }
  rm "$WSM_SPACES_HOME/acme/a.md"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 missing); wsm id --new acme (no id)' ] || { echo "$output"; false; }
  [ "$(field acme next)" = "wsm install acme; wsm id --new acme" ] && [ "$(field acme reason)" = "1 missing; no id" ]
  wsm id --new acme >/dev/null
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "stale: the coordinator's policy recorded at install differs; NEXT wsm install (coordinator setup changed)" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  run wsm ls acme
  [ "$output" = $'acme\tstale\t-\t-\twsm install acme (coordinator setup changed)' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.status, .note, .coordinator] | join("|")')" = 'partial|coordinator outdated|outdated' ]
  space_def acme <<<$'id: acmeroot22\ncoordinator: none\nanfs: none'
  [ "$(field acme reason)" = "coordinator setup and anfs: changed" ]
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  [ "$(field acme state) $(field acme reason)" = "stale anfs: changed" ]
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "incomplete and stale: incomplete, NEXT naming both" {
  space_def acme <<<'id: acmeroot22'
  space_file acme a.md
  wsm install acme >/dev/null
  rm "$WSM_SPACES_HOME/acme/a.md"
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 missing, coordinator setup changed)' ] || { echo "$output"; false; }
}

@test "invalid: space.yml does not validate (the schema, a refused manifest, an invalid id), installed or not; NEXT wsm validate" {
  space_def acme <<<$'id: acmeroot22\nrepositories: {}'
  run wsm ls acme
  [[ "$output" == $'acme\tinvalid\t-\t-\twsm validate acme (repositories '* ]] || { echo "$output"; false; }
  [ "$(field acme next)" = "wsm validate acme" ]
  space_def acme <<<$'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\ndepends: [x]'
  run wsm ls acme
  [ "$(field acme state)" = invalid ] && [ "$(field acme status)" = invalid ] || { echo "$output"; false; }
  [[ "$(field acme reason)" == *depends* ]]
  space_def acme <<<$'id: NOTanID'
  run wsm ls acme
  [ "$output" = $'acme\tinvalid\t-\t-\twsm validate acme (invalid id)' ] || { echo "$output"; false; }
  # the old STATUS of an installed one: as its counts say, its note invalid id
  [ "$(field acme status) $(field acme note)" = "ok invalid id" ]
}

@test "not in the source: NEXT wsm remove" {
  space_def acme old <<<'{}'
  wsm install acme/old >/dev/null
  rm -r "$BATS_TEST_TMPDIR/srcs/acme/spaces/old"
  run wsm ls acme/old
  [ "$output" = $'acme/old\tnot in the source\t-\t-\twsm remove acme/old (its source no longer has it)' ] || { echo "$output"; false; }
  [ "$(field acme/old next)" = "wsm remove acme/old" ]
}

@test "wsm show: state, next and reason beside status and note" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\ncoordinator: none'
  run wsm show acme --json
  [ "$(yq -p json -r '[.state, .status, .note, .next, .reason] | join("|")' <<< "$output")" = 'stale|partial|coordinator outdated|wsm install acme|coordinator setup changed' ]
}

# --- no SPEC: the current directory and below (ANFS_SCOPE=directory) ----------------------------

# acme: its root space; spikes, with spikes/web below it; next; technical/ a directory between
# spaces, with technical/frontend and technical/backend; another organisation, other
scoped() {
  export ANFS_SCOPE=directory
  space_def acme <<<'{}'
  space_def acme spikes <<<'{}'
  space_def acme spikes/web <<<'{}'
  space_def acme next <<<'{}'
  space_def acme technical/frontend <<<'{}'
  space_def acme technical/backend <<<'{}'
  mksource other >/dev/null
  space_def other <<<'{}'
  wsm install -y acme/ >/dev/null
  wsm install other >/dev/null
}

@test "no SPEC in a space: it and its subspaces, said on stderr" {
  scoped
  cd "$WSM_SPACES_HOME/acme/spikes"
  run --separate-stderr wsm ls --columns=space
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/spikes\nacme/spikes/web' ] || { echo "$output"; false; }
  [ "$stderr" = "acme/spikes and below (from the current directory); --all for every organisation" ]
  # in a directory of its own with no space below it (a clone's): that space
  mkdir -p "$WSM_SPACES_HOME/acme/next/docs"
  cd "$WSM_SPACES_HOME/acme/next/docs"
  [ "$(wsm ls --columns=space 2>/dev/null)" = acme/next ]
  # SPEC and --all as before
  [ "$(wsm ls acme/next --columns=space 2>/dev/null)" = acme/next ]
  [ "$(wsm ls --all --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 7 ]
}

@test "no SPEC in a directory between spaces: the spaces under it" {
  scoped
  cd "$WSM_SPACES_HOME/acme/technical"
  run --separate-stderr wsm ls --columns=space
  [ "$output" = $'acme/technical/backend\nacme/technical/frontend' ] || [ "$output" = $'acme/technical/frontend\nacme/technical/backend' ] || { echo "$output"; false; }
  [ "$stderr" = "acme/technical and below (from the current directory); --all for every organisation" ]
}

@test "no SPEC in an organisation's root space: the organisation; outside every organisation: all" {
  scoped
  cd "$WSM_SPACES_HOME/acme"
  run --separate-stderr wsm ls --columns=space
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 6 ] && [[ "$output" != *other* ]] || { echo "$output"; false; }
  [ "$stderr" = "acme and below (from the current directory); --all for every organisation" ]
  # --json and -q: no line
  run --separate-stderr wsm ls --json
  [ -z "$stderr" ]
  cd "$WSM_SPACES_HOME"
  run --separate-stderr wsm ls --columns=space
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 7 ] && [ -z "$stderr" ] || { echo "$output"; false; }
  cd "$HOME"
  [ "$(wsm ls --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 7 ]
}

@test "a directory as SPEC (., .., ../x, an absolute path), resolved logically from \$PWD, whatever ANFS_SCOPE says" {
  scoped
  export ANFS_SCOPE=all
  cd "$WSM_SPACES_HOME/acme/spikes/web"
  run --separate-stderr wsm ls .. --columns=space
  [ "$status" -eq 0 ] && [ "$output" = $'acme/spikes\nacme/spikes/web' ] || { echo "$output"; false; }
  [ "$stderr" = "acme/spikes and below (from ..); --all for every organisation" ]
  [ "$(wsm ls . --columns=space 2>/dev/null)" = acme/spikes/web ]
  [ "$(wsm ls ../../next --columns=space 2>/dev/null)" = acme/next ]
  [ "$(wsm ls "$WSM_SPACES_HOME/acme/technical" --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 2 ]
  # logically: acme/technical/next is a link to acme/next; its .. is acme/technical, not acme
  ln -s "$WSM_SPACES_HOME/acme/next" "$WSM_SPACES_HOME/acme/technical/next"
  cd "$WSM_SPACES_HOME/acme/technical/next"
  run --separate-stderr wsm ls .. --columns=space
  [[ "$output" == *acme/technical/backend* && "$output" != *acme/next* ]] || { echo "$output"; false; }
  # outside every organisation: all; a directory that is not there: 1
  [ "$(wsm ls "$HOME" --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 7 ]
  run wsm ls ./nope
  [ "$status" -eq 1 ] && [[ "$output" == *"no directory ./nope"* ]]
}

@test "help: wsm ls --help says each STATE and column; wsm help spaces what causes each and its fix" {
  run wsm ls --help
  [ "$status" -eq 0 ]
  local w
  for w in HARNESS LEASE NEXT STATE ok "not installed" incomplete stale invalid "not in the source" "at and below"; do
    [[ "$output" == *"$w"* ]] || { echo "no $w"; false; }
  done
  run wsm help spaces
  for w in "not installed" incomplete stale invalid "not in the source" "wsm install -f" "wsm id --new" "wsm validate" "wsm remove" "live, 2m ago" "expired 3h ago" dead; do
    [[ "$output" == *"$w"* ]] || { echo "no $w"; false; }
  done
}
