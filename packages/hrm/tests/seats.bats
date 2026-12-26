#!/usr/bin/env bats
# hrm's seats: space.yml's hrm.people (a role and a person, one owner), read through wsm's list of
# spaces; seats, seat and unseat, on the made-up organisation in fixtures/acme.
#   timeout 300 bats packages/hrm/tests/seats.bats </dev/null

load helper
setup() { hrm_setup; }

@test "seats: a row per seat, the record each person resolves to in --json" {
  run hrm seat list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'acme\tCEO\tjdoe\ttrue' ]
  [ "${lines[1]}" = $'acme/ops\tCOO\tjdoe\ttrue' ]
  [ "${lines[2]}" = $'acme/ops\tEA\tasmith\tfalse' ]
  [ "${#lines[@]}" -eq 3 ]
  run hrm seat list 'acme/*' --json
  [ "$(jq_ 'length')" = 2 ]
  [ "$(jq_ '.[1].record')" = acme/asmith ]
  [ "$(jq_ '.[1].owner')" = false ]
  [ "$(jq_ '.[1].file')" = "$HOME/.local/share/anfs/sources/acme/anfs/spaces/ops/space.yml" ]
  run hrm seat list --owner=true --json
  [ "$(jq_ '[.[].space] | join(",")')" = "acme,acme/ops" ]
}

@test "seat: adds the seat to the space.yml in the source: its hrm: block added at the end, or rewritten alone, the rest kept" {
  # the schema's title is the comment hrm writes above the block
  [ "$(yq -r '.meta.section.schema' "$BATS_TEST_DIRNAME/../package.yml")" = section.schema.yml ]
  [ "$(yq -r '.title' "$BATS_TEST_DIRNAME/../section.schema.yml")" = "the space's seats: who holds each role" ]
  [ "$(yq -r '.properties | keys | join(",")' "$BATS_TEST_DIRNAME/../section.schema.yml")" = people ]
  local f="$ACME/spaces/web/space.yml"
  printf 'id: acmeweb001\nrepositories: []\n\n# dsm: the docs\ndsm:\n  stores: {docs: docs}   # its own\n' > "$f"
  run hrm seat create acme/web Lead kwells
  [ "$status" -eq 0 ]
  [ "$(cat "$f")" = $'id: acmeweb001\nrepositories: []\n\n# dsm: the docs\ndsm:\n  stores: {docs: docs}   # its own\n\n# hrm: the space\'s seats: who holds each role\nhrm:\n  people:\n    - role: Lead\n      person: kwells' ]
  [ "$(yq -r '.hrm.people[0].owner // "none"' "$f")" = none ]
  # a block after it is kept as it was
  printf '\n# rsm: the reports\nrsm:\n  reports: []   # none yet\n' >> "$f"
  run hrm seat create acme/web EA asmith
  [ "$status" -eq 0 ]
  [ "$(cat "$f")" = $'id: acmeweb001\nrepositories: []\n\n# dsm: the docs\ndsm:\n  stores: {docs: docs}   # its own\n\n# hrm: the space\'s seats: who holds each role\nhrm:\n  people:\n    - role: Lead\n      person: kwells\n    - role: EA\n      person: asmith\n\n# rsm: the reports\nrsm:\n  reports: []   # none yet' ]
  run hrm seat create acme EA asmith
  [ "$status" -eq 0 ]
  grep -q "^# the organisation's root space" "$ACME/spaces/space.yml"
  run hrm seat list acme
  [ "${lines[1]}" = $'acme\tEA\tasmith\tfalse' ]
  # the same seat again changes nothing
  run hrm seat create acme EA asmith
  [ "$status" -eq 0 ]
  [[ "$output" == *unchanged* ]]
  [ "$(yq -r '.hrm.people | length' "$ACME/spaces/space.yml")" = 2 ]
}

@test "seat --owner: one owner per space; another is refused unless -f moves it" {
  run hrm seat create acme/web Lead kwells --owner
  [ "$status" -eq 0 ]
  [ "$(yq -r '.hrm.people[0].owner' "$ACME/spaces/web/space.yml")" = true ]
  run hrm seat create acme/ops CEO asmith --owner
  [ "$status" -eq 1 ]
  [[ "$output" == *"has an owner seat already"* ]]
  [ "$(yq -r '.hrm.people | length' "$ACME/spaces/ops/space.yml")" = 2 ]
  run hrm seat create -f acme/ops CEO asmith --owner
  [ "$status" -eq 0 ]
  [[ "$output" == *"the owner seat moved to CEO (asmith)"* ]]
  run hrm seat list acme/ops --owner=true
  [ "$output" = $'acme/ops\tCEO\tasmith\ttrue' ]
  # an existing seat made the owner
  run hrm seat create -f acme/ops COO jdoe --owner
  [ "$status" -eq 0 ]
  run hrm seat list acme/ops --owner=true
  [ "$output" = $'acme/ops\tCOO\tjdoe\ttrue' ]
  [ "$(yq -r '.hrm.people | length' "$ACME/spaces/ops/space.yml")" = 3 ]
}

@test "seat: refuses a person with no record, an unknown space, a space.yml of two documents" {
  run hrm seat create acme/ops CTO nobody
  [ "$status" -eq 1 ]
  [[ "$output" == *"'nobody' has no record"* ]]
  [[ "$output" == *"next: hrm create nobody"* ]]
  run hrm seat create acme/nowhere CTO jdoe
  [ "$status" -eq 1 ]
  [[ "$output" == *"space 'acme/nowhere' not found"* ]]
  space "$ACME" two <<< $'id: acmetwo001\n---\nrepositories: []'
  run hrm seat create acme/two CTO jdoe
  [ "$status" -eq 1 ]
  [[ "$output" == *"two YAML documents"* ]]
}

@test "a bare handle in a seat is the space's own source's record first, source/handle that one" {
  local hi="$T/srcs/partner"
  mkdir -p "$hi"
  mkdir -p "$HOME/.local/share/anfs/sources/partner" && ln -sfn "$hi" "$HOME/.local/share/anfs/sources/partner/anfs"
  printf 'organizations:\n  partner: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n%s\n' "$hi" "$(sed 1d "$HOME/.config/anfs/machine.yml")" > "$HOME/.config/anfs/machine.yml"
  person "$hi" jdoe <<< 'name: Jane Doe (partner)'
  space "$hi" "" <<< $'id: partner001\nhrm:\n  people:\n    - {role: Advisor, person: jdoe}\n    - {role: Liaison, person: acme/asmith}'
  run hrm seat list --json
  [ "$(jq_ '.[] | select(.space == "acme") | .record')" = acme/jdoe ]
  [ "$(jq_ '.[] | select(.role == "Advisor") | .record')" = partner/jdoe ]
  [ "$(jq_ '.[] | select(.role == "Liaison") | .record')" = acme/asmith ]
}

@test "seat and unseat --commit: the space.yml committed in the source, reached through its link" {
  git config --global user.name Test && git config --global user.email t@example.com
  git -C "$ACME" init -q -b main && git -C "$ACME" add -A && git -C "$ACME" commit -q -m seed
  run hrm seat create acme/ops EA kwells --commit
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git -C "$ACME" log -1 --format=%s)" = "hrm seat create acme/ops EA kwells" ]
  [ "$(git -C "$ACME" show --name-only --format= HEAD)" = spaces/ops/space.yml ]
  run hrm seat remove acme/ops EA kwells --commit
  [ "$status" -eq 0 ]
  [ "$(git -C "$ACME" log -1 --format=%s)" = "hrm seat remove acme/ops EA kwells" ]
  [ -z "$(git -C "$ACME" status --porcelain)" ]
}

@test "unseat: removes the seat; a role several people fill needs the person" {
  run hrm seat create acme/ops EA kwells
  [ "$status" -eq 0 ]
  run hrm seat remove acme/ops EA
  [ "$status" -eq 1 ]
  [[ "$output" == *"2 people (asmith, kwells)"* ]]
  run hrm seat remove acme/ops EA kwells
  [ "$status" -eq 0 ]
  run hrm seat list acme/ops
  [ "${#lines[@]}" -eq 2 ]
  run hrm seat remove acme/ops CTO
  [ "$status" -eq 1 ]
  # the last seat gone: no hrm: block left, nor its comment; the rest as it was
  run hrm seat remove acme CEO
  [ "$status" -eq 0 ]
  [ "$(cat "$ACME/spaces/space.yml")" = $'id: acmeroot01\n# the organisation\'s root space' ]
}
