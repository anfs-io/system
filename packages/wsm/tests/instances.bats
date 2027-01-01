#!/usr/bin/env bats
# Instances (anfs-imyze): a repository entry with instances: true holds instances, each package's
# in its directory at the top (the directory there is the declaration); the directories are the
# installed packages' (package.yml meta.instances, lib/anfs/declared.sh's cache). wsm repo list
# --instances says what each flagged repository holds; wsm repo find is the one helper every tool
# calls, a read's union and a write's one place; wsm validate keeps the organisation's files in
# its .anfs and warns at two flagged repositories of one space holding one directory.
# Run: bats packages/wsm/tests/instances.bats

load helper
setup() {
  wsm_setup
  # the installed packages' declarations, as anfs_declared caches them (no ppm tracker in a test's
  # home: the cache is read as it is)
  mkdir -p "$ANFS_STATE_HOME/declared"
  printf '%s\t%s\t%s\n' \
    anfs/fleet /pkg/fleet '[{"directory":"fleet"}]' \
    acme/deployer /pkg/deployer '[{"directory":"deployments"}]' \
    anfs/hrm /pkg/hrm '[{"directory":"people","holder":".anfs"}]' > "$ANFS_STATE_HOME/declared/instances"
  mksource acme >/dev/null
  OPS=$(mkbare ops) CODE=$(mkbare code) EU=$(mkbare eu-ops) EU2=$(mkbare eu-two)
  space_def acme <<YML
repositories:
  - url: $OPS
    instances: true
  - url: $CODE
YML
  space_def acme eu <<YML
repositories:
  - url: $EU
    instances: true
YML
  space_def acme eu/paris <<'YML'
repositories: []
YML
  space_def acme hr <<'YML'
repositories: []
YML
  src_git acme
  for s in acme acme/eu acme/eu/paris acme/hr; do wsm install "$s" >/dev/null 2>&1; done
  R="$ORGS/acme/spaces"
}

# repo find's rows as "<repository> <by>", one line each
found() { wsm repo find "$@" --json | yq -p json -r '.[] | .repository + " " + .by'; }

@test "schema: instances is a boolean on a repository entry; anything else is an error" {
  run wsm validate acme
  [ "$status" -eq 0 ]
  space_def acme hr <<YML
repositories:
  - url: $CODE
    instances: yes please
YML
  run wsm validate acme/hr
  [ "$status" -eq 1 ]
  [[ "$output" == *instances* ]]
}

@test "repo list --instances: the flagged repositories alone, each with the directories at its top" {
  mkdir -p "$R/ops/fleet/nodes" "$R/ops/deployments" "$R/code/deployments" "$R/eu/eu-ops/fleet"
  run wsm repo list --instances --space all
  [ "$status" -eq 0 ]
  [ "$(sort <<< "$output" | paste -sd'|' -)" = "acme/eu/eu-ops"$'\t'"clean"$'\t'"fleet|acme/ops"$'\t'"clean"$'\t'"deployments fleet" ]
  run wsm repo list --instances --space all --json
  [ "$(jq -r '.[] | .repository + "=" + (.directories | join(","))' <<< "$output" | sort | paste -sd' ' -)" = \
    "acme/eu/eu-ops=fleet acme/ops=deployments,fleet" ]
  # a code repository's own deployments/ is never read as the organisation's
  run found deployments --space acme
  [ "$output" = "acme/ops flagged" ]
  # without --instances every repository, no directories
  run wsm repo list --space all --json
  [ "$(jq -r '[.[] | .repository] | sort | join(",")' <<< "$output")" = "acme/code,acme/eu/eu-ops,acme/ops" ]
}

@test "repo find (a read): the union of the organisation's flagged repositories; --space its subtree" {
  mkdir -p "$R/ops/fleet" "$R/eu/eu-ops/fleet"
  run found fleet --space acme
  [ "$(sort <<< "$output" | paste -sd, -)" = "acme/eu/eu-ops flagged,acme/ops flagged" ]
  run found fleet --space acme/eu
  [ "$output" = "acme/eu/eu-ops flagged" ]
  run wsm repo find fleet --space acme --json
  [ "$(jq -r '.[0] | .by + " " + (.dir | tostring)' <<< "$output")" = "flagged $R/ops" ]
  # none holds it: an empty list
  run found deployments --space acme
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "repo find --write: the nearest up the space tree, else the organisation's only one, else none" {
  mkdir -p "$R/ops/fleet" "$R/eu/eu-ops/fleet"
  run found fleet --write --space acme/eu/paris
  [ "$output" = "acme/eu/eu-ops nearest" ]
  run found fleet --write --space acme/hr
  [ "$output" = "acme/ops nearest" ]
  # the organisation's only one: none up the tree from hr has it
  rm -rf "$R/ops/fleet"
  run found fleet --write --space acme/hr
  [ "$output" = "acme/eu/eu-ops only" ]
  # none: an empty list, and the tool's --repository named
  rm -rf "$R/eu/eu-ops/fleet"
  run wsm repo find fleet --write --space acme/hr
  [ "$status" -eq 0 ]
  [[ "$output" == *"holds fleet/: the tool's --repository names one"* ]]
  run found fleet --write --space acme/hr
  [ -z "$output" ]
}

@test "repo find: a package's default holder (.anfs) when no flagged repository has it" {
  run found people --write --space acme/hr
  [ "$output" = "acme/anfs default" ]
  # a read takes .anfs once it has the directory
  run found people --space acme
  [ -z "$output" ]
  mkdir -p "$BATS_TEST_TMPDIR/srcs/acme/people/ann"
  run found people --space acme
  [ "$output" = "acme/anfs default" ]
  # a flagged repository that has it wins a write; a read takes both
  mkdir -p "$R/ops/people"
  run found people --write --space acme/hr
  [ "$output" = "acme/ops nearest" ]
  run found people --space acme
  [ "$(sort <<< "$output" | paste -sd, -)" = "acme/anfs default,acme/ops flagged" ]
}

@test "repo find: a directory no installed package declares, refused; one needs a space for a write" {
  run wsm repo find widgets --space acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"no installed package keeps instances in widgets/"* ]]
  run wsm repo find Fleet
  [ "$status" -eq 64 ]
  cd "$BATS_TEST_TMPDIR"
  run env ANFS_SCOPE=off "$WSM" repo find fleet --write
  [ "$status" -eq 64 ]
}

@test "validate: two flagged repositories of one space holding one directory, a warning; a write refused" {
  space_def acme eu <<YML
repositories:
  - url: $EU
    instances: true
  - url: $EU2
    instances: true
YML
  wsm repo install acme/eu >/dev/null 2>&1
  mkdir -p "$R/eu/eu-ops/fleet" "$R/eu/eu-two/fleet"
  run wsm validate acme/eu
  [ "$status" -eq 0 ]
  [[ "$output" == *warning*"each holds fleet/"* ]]
  run wsm repo find fleet --write --space acme/eu/paris
  [ "$status" -eq 1 ]
  [[ "$output" == *"2 flagged repositories holding fleet/"* ]]
  # a read takes both
  run found fleet --space acme/eu
  [ "$(sort <<< "$output" | paste -sd, -)" = "acme/eu/eu-ops flagged,acme/eu/eu-two flagged" ]
}

@test "validate: organization.yml or spaces/ in any repository but the organisation's .anfs, an error" {
  echo 'name: acme' > "$R/code/organization.yml"
  run wsm validate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/code has organization.yml"* ]]
  rm "$R/code/organization.yml"
  mkdir -p "$R/eu/eu-ops/spaces"
  run wsm validate acme/eu
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/eu/eu-ops has spaces/"* ]]
  rmdir "$R/eu/eu-ops/spaces"
  # the organisation's .anfs linked into a space (a source: entry) is its own: no error
  echo 'name: acme' > "$BATS_TEST_TMPDIR/srcs/acme/organization.yml"
  space_def acme hr <<'YML'
repositories:
  - {source: acme, path: anfs}
YML
  wsm install acme/hr >/dev/null 2>&1
  run wsm validate acme/hr
  [ "$status" -eq 0 ]
}

@test "repo create: a new repository's entry (--instances flagged), its clone made here, never pushed" {
  local url="git@github.com:acme/acme-fleet.git" srcf="$BATS_TEST_TMPDIR/srcs/acme/spaces/hr/space.yml"
  export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@t
  # -n: the plan, nothing written
  run wsm repo create acme/hr acme-fleet --url "$url" --instances -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"declare acme/hr/acme-fleet"*"instances: true"* ]]
  [ "$(yq -r '.repositories | length' "$srcf")" = 0 ]
  [ ! -e "$R/hr/acme-fleet" ]
  run wsm repo create acme/hr acme-fleet --url "$url" --instances --commit
  [ "$status" -eq 0 ]
  # the entry: its url, no path (the url's name), flagged
  [ "$(yq -r '.repositories[0].url' "$srcf")" = "$url" ]
  [ "$(yq -r '.repositories[0].path // "none"' "$srcf")" = none ]
  [ "$(yq -r '.repositories[0].instances' "$srcf")" = true ]
  # committed in the source
  [ -z "$(git -C "$BATS_TEST_TMPDIR/srcs/acme" status --porcelain -- spaces/hr/space.yml)" ]
  # the clone: main, origin the url, empty (its identity is its entry: no .anfs/id, no commit,
  # 43zj1tmiuo Q3), nothing pushed (no upstream)
  [ "$(git -C "$R/hr/acme-fleet" remote get-url origin)" = "$url" ]
  [ "$(git -C "$R/hr/acme-fleet" branch --show-current)" = main ]
  [ ! -e "$R/hr/acme-fleet/.anfs" ]
  ! git -C "$R/hr/acme-fleet" rev-parse -q --verify HEAD >/dev/null
  ! git -C "$R/hr/acme-fleet" rev-parse -q --verify '@{upstream}' >/dev/null 2>&1
  # wsm lists it as flagged, and a write of fleet/ finds it once it has fleet/
  run wsm repo list --instances --space acme/hr --json
  [ "$(jq -r '.[].repository' <<< "$output")" = acme/hr/acme-fleet ]
  mkdir -p "$R/hr/acme-fleet/fleet"
  run found fleet --write --space acme/hr
  [ "$output" = "acme/hr/acme-fleet nearest" ]
  # again: refused (73), the entry and the place taken
  run wsm repo create acme/hr acme-fleet --url "$url"
  [ "$status" -eq 73 ]
  run wsm repo create acme/hr other --url "$url"
  [ "$status" -eq 73 ]
  # no --url, no such space: usage, not found
  run wsm repo create acme/hr x
  [ "$status" -eq 64 ]
  run wsm repo create acme/nope x --url "$url"
  [ "$status" -eq 1 ]
}
