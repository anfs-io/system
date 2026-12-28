#!/usr/bin/env bats
# wsm's step of anfs migrate (wsm __migrate; lib/anfs/migrate.sh; anfs-384f5): the spaces from the
# one old root, $ANFS_DATA_HOME/spaces/<org>/..., each organisation's moved whole to its own
# organizations/<org>/spaces/, its clones and files with it; -n moves nothing and says each move;
# the map gets every move; a second run does nothing; --check is 0 (wsm runs nothing).
# Run: bats packages/wsm/tests/migrate-step.bats </dev/null

load helper

setup() {
  wsm_setup
  OLD="$ANFS_DATA_HOME/spaces"
  mkdir -p "$OLD/acme/tech/repos/app" "$OLD/other"
  echo mine > "$OLD/acme/tech/mine.txt"
  echo root > "$OLD/acme/space.yml"
  echo x > "$OLD/other/space.yml"
  export _ANFS_MIGRATE_MAP="$BATS_TEST_TMPDIR/map.tsv"
  : > "$_ANFS_MIGRATE_MAP"
}

@test "--check: 0, nothing moved" {
  run wsm __migrate --check
  [ "$status" -eq 0 ]
  [ -d "$OLD/acme/tech" ] && [ ! -e "$ORGS" ]
}

@test "-n: each organisation's move said, the map appended, nothing moved" {
  run wsm __migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"~/.local/share/anfs/spaces/acme"*"-> ~/.local/share/anfs/organizations/acme/spaces"* ]] || { echo "$output"; false; }
  [[ "$output" == *"~/.local/share/anfs/spaces/other"*"-> ~/.local/share/anfs/organizations/other/spaces"* ]]
  [ -f "$OLD/acme/tech/mine.txt" ] && [ ! -e "$ORGS" ]
  grep -qxF "$OLD/acme"$'\t'"$ORGS/acme/spaces" "$_ANFS_MIGRATE_MAP"
}

@test "the run: each organisation's spaces in its own spaces/, the old root gone; a second run does nothing" {
  run wsm __migrate
  [ "$status" -eq 0 ]
  [ "$(cat "$ORGS/acme/spaces/tech/mine.txt")" = mine ]
  [ -d "$ORGS/acme/spaces/tech/repos/app" ] && [ -f "$ORGS/acme/spaces/space.yml" ]
  [ -f "$ORGS/other/spaces/space.yml" ]
  [ ! -e "$OLD" ]
  grep -qxF "$OLD/other"$'\t'"$ORGS/other/spaces" "$_ANFS_MIGRATE_MAP"
  : > "$_ANFS_MIGRATE_MAP"
  run wsm __migrate
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ ! -s "$_ANFS_MIGRATE_MAP" ]
}

@test "the old root holding only Finder's .DS_Store: it goes with it (anfs-384f5); a person's file there stays" {
  : > "$OLD/.DS_Store"
  run wsm __migrate
  [ "$status" -eq 0 ]
  [ ! -e "$OLD" ] || { ls -A "$OLD"; false; }
  mkdir -p "$OLD/again" && : > "$OLD/.DS_Store" && echo n > "$OLD/notes.txt"
  run wsm __migrate
  [ -f "$OLD/notes.txt" ] && [ -f "$OLD/.DS_Store" ]
  [[ "$output" == *"still holds something"* ]] || { echo "$output"; false; }
}

@test "an organisation's spaces/ there already, not empty: refused, nothing of it moved" {
  mkdir -p "$ORGS/acme/spaces/x"
  run wsm __migrate
  [ "$status" -eq 1 ]
  [[ "$output" == *refused* ]]
  [ -f "$OLD/acme/tech/mine.txt" ] && [ -f "$ORGS/other/spaces/space.yml" ]
}

@test "wsm install after the move: a space goes in its organisation's spaces/" {
  rm -rf "$OLD"
  mksource acme >/dev/null
  space_def acme tech <<<'repositories: []'
  run wsm install acme/tech
  [ "$status" -eq 0 ]
  [ -L "$ORGS/acme/spaces/tech/space.yml" ]
  run wsm ls acme/tech --json
  [ "$(yq -p json -r '.[0].dir' <<< "$output")" = "$ORGS/acme/spaces/tech" ]
}
