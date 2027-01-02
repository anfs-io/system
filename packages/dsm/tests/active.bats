#!/usr/bin/env bats
# The store a command acts in (anfs-0zvi6, pigeon): the active space's (lib/anfs/scope.sh):
# --space (a path or a space id), then ANFS_SPACE, then the directory (a space's subdirectory, a
# job's worktree); and a record id's prefix finds its store from anywhere (Q9). The spaces live in
# the spaces home as wsm puts them: organizations/<org>/spaces/<rest>, its space.yml a link to its
# source's, its docs store a clone there.
# Run: bats packages/dsm/tests/active.bats </dev/null

load helper

setup() {
  dsm_setup
  SH="$XDG_DATA_HOME/anfs/organizations"
  mkdir -p "$XDG_DATA_HOME/anfs/sources/org" "$SH/org/spaces/tech/notes" "$SH/org/jobs/j/kernel" "$BATS_TEST_TMPDIR/out"
  file src/org/spaces/tech/space.yml 'id: techtech01\nrepositories: []\ndsm: {stores: {docs: docs}}\n'
  ln -s "$HOME/src/org/spaces/tech/space.yml" "$SH/org/spaces/tech/space.yml"
  repo .local/share/anfs/organizations/org/spaces/tech/docs
  D="$SH/org/spaces/tech/docs"
  file .local/share/anfs/organizations/org/spaces/tech/docs/store.yml 'prefix: tech\n'
  file .local/share/anfs/organizations/org/spaces/tech/docs/records/tech-k3q7-one.md \
    '---\ntype: item\nid: tech-k3q7\ntitle: The one\nkind: plan\nstate: ready\ncreated_at: 2026-12-01\n---\n\n# One\n'
  git -C "$D" add -A && git -C "$D" commit -qm items
  jq -n --arg d "$SH/org/spaces/tech" --arg f "$HOME/src/org/spaces/tech/space.yml" \
    '[{space: "org/tech", status: "ok", dir: $d, file: $f, id: "techtech01"}]' > "$STUB/spaces.json"
  jq -n --arg d "$D" '[{repository: "org/tech/docs", status: "clean", space: "org/tech",
    path: "docs", dir: $d, role: "code", name: "docs", source: null}]' > "$STUB/wsm.json"
  printf 'branch: j\norg: org\nspace: org/tech\n' > "$SH/org/jobs/j/.job.yml"
}

@test "a record id's prefix finds its store from anywhere: show, store path and store show by the id" {
  cd "$BATS_TEST_TMPDIR/out"
  run dsm store path
  [ "$status" -ne 0 ]
  run dsm show tech-k3q7 --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" .title)" = "The one" ]
  run dsm store path tech-k3q7
  [ "$status" -eq 0 ] && [ "$output" = "$D" ]
  run dsm show nope-k3q7
  [ "$status" -ne 0 ]
}

@test "the active space's store: --space (a path, a space id), ANFS_SPACE, the directory, a job's worktree" {
  cd "$BATS_TEST_TMPDIR/out"
  run dsm store path org/tech
  [ "$output" = "$D" ]
  run dsm store show --space techtech01 --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .store)" = tech ]
  ANFS_SPACE=org/tech run dsm store path
  [ "$status" -eq 0 ] && [ "$output" = "$D" ]
  ANFS_SPACE=techtech01 run dsm store show --json
  [ "$status" -eq 0 ] && [ "$(jf "$output" .store)" = tech ]
  ANFS_SPACE=org/nope run dsm store path
  [ "$status" -ne 0 ] && [[ "$output" == *"names no space"* ]]
  cd "$SH/org/spaces/tech/notes"
  run dsm store path
  [ "$status" -eq 0 ] && [ "$output" = "$D" ]
  cd "$SH/org/jobs/j/kernel"
  run dsm store path
  [ "$status" -eq 0 ] && [ "$output" = "$D" ]
}

@test "ANFS_SPACE set: the commands that read the store's records (doc list, list, show) read the active space's, in a job's worktree too (be1edb93)" {
  file .local/share/anfs/organizations/org/spaces/tech/docs/releases/tech-r1a5-one.md \
    '---\ntype: document\nkind: release\nid: tech-r1a5\ntitle: The first release\ncreated_at: "2026-12-01T00:00:00+00:00"\n---\n\n# The first release\n'
  git -C "$D" add -A && git -C "$D" commit -qm release
  local d
  for d in "$BATS_TEST_TMPDIR/out" "$SH/org/jobs/j/kernel"; do
    cd "$d"
    ANFS_SPACE=org/tech run dsm document list --kind release --json
    [ "$status" -eq 0 ] || { echo "$d: $output"; false; }
    [[ "$output" != *"unbound variable"* ]] || { echo "$output"; false; }
    [ "$(jf "$output" 'map(.title) | join(",")')" = "The first release" ] || { echo "$output"; false; }
    ANFS_SPACE=org/tech run dsm show tech-k3q7 --json
    [ "$status" -eq 0 ] && [ "$(jf "$output" .title)" = "The one" ] || { echo "$output"; false; }
  done
}
