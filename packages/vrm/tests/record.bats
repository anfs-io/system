#!/usr/bin/env bats
# vrm: a release's record is the release schema's (beret, 1z8u88k7lm, Decided 31; yardstick, garden
# anfs-ithec): a document of the kind vrm writes (the one whose generated capability names vrm), its
# fields as dsm gives the schema (dsm schema show anfs/release), never read through a library; one
# written at the schema's 1.0.0 (frozen:, its parts' name:) stops the cut and fails validate, and
# vrm migrate moves the store's once; vrm definition validate checks each record against the schema.
# Run: bats packages/vrm/tests/record.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() { vrm_setup; acme_release; }

# A record of acme <version> as vrm wrote it at the release schema's 1.0.0, its window ending at
# the v0.1.0 tags, committed in the store
old_record() {
  local ev rt co
  ev=$(git -C "$HOME/spaces/acme/events" rev-parse 'v0.1.0^{commit}')
  rt=$(git -C "$HOME/spaces/acme/runtime" rev-parse 'v0.1.0^{commit}')
  co=$(git -C "$HOME/mine" rev-parse 'v0.1.0^{commit}')
  commit_at spaces/acme/docs -6000 "release: acme 0.1.0" records/rel0000001-acme-0-1-0.md \
    "---\ntype: document\nkind: release\nid: rel0000001\ntitle: acme 0.1.0\ndescription: 'acme 0.1.0: 3 parts tagged v0.1.0'\ncreated_at: \"2026-12-14T22:00:00+08:00\"\ngenerated:\n  by: vrm\n  at: \"2026-12-14T22:00:00+08:00\"\nitem_ids: []\nrelease: acme\nversion: 0.1.0\ntag: v0.1.0\nresource: releases/acme/release.yml\nwindow:\n  from: {}\n  to:\n    at: \"2026-12-14T22:00:00+08:00\"\n    commits: {events: $ev, runtime: $rt, core: $co}\nparts:\n  - {name: events, repo: acme/events, branch: main, tag: v0.1.0, commit: $ev}\ngate: {waits: blocking, outcome: passed, blocking: 0, minor: 0}\nartifacts: {}\nsteps: []\nfrozen: \"2026-12-14T22:00:00+08:00\"\n---\n\n# acme 0.1.0\n\nFrozen.\n"
}

@test "a record at the schema's 1.0.0: cut stops naming vrm migrate, validate fails it; migrate moves it once, one commit; then the cut starts from it" {
  old_record
  run vrm cut acme -n
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme-0-1-0.md written at anfs/release 1.0.0"*"vrm migrate"* ]] || { echo "$output"; false; }
  run vrm definition validate acme --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '.[] | select(.thing == "records/rel0000001-acme-0-1-0.md") | "\(.rule) \(.status) \(.fix)"' <<< "$output")" = "schema fail vrm migrate" ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.thing == "acme") | "\(.rule) \(.status)"' <<< "$output")" = "release ok" ]
  # -n: the plan, nothing written
  local before; before=$(git rev-parse HEAD)
  run vrm migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" != *"$HOME/spaces"* ]] || { echo "$output"; false; }
  [[ "$output" == *"records/rel0000001-acme-0-1-0.md"*"plan"*"anfs/release 1.0.0 → 1.1.0"* ]] || { echo "$output"; false; }
  [ "$(git rev-parse HEAD)" = "$before" ]
  grep -q '^frozen: ' records/rel0000001-acme-0-1-0.md
  # the move: frozen_at, the part's part, the gate's passed, recorded_at; its body as it was; one
  # commit with --item's trailer
  local body; body=$(awk 'f > 1 { print } /^---$/ { f++ }' records/rel0000001-acme-0-1-0.md)
  run vrm migrate --item acme-d0n1 -y
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"1 of 1 release record(s) moved to anfs/release 1.1.0"* ]] || { echo "$output"; false; }
  f=records/rel0000001-acme-0-1-0.md
  [ "$(yq --front-matter=extract -o=json -I=0 '[.type, .kind, .frozen_at, .frozen, .recorded_at]' "$f")" = '["document","release","2026-12-14T22:00:00+08:00",null,"2026-12-14T22:00:00+08:00"]' ]
  [ "$(yq --front-matter=extract -o=json -I=0 '[.parts[0].part, .parts[0].name, .parts[0].repo, .gate.passed, .gate.blocking]' "$f")" = '["events",null,"acme/events",true,0]' ]
  [ "$(awk 'f > 1 { print } /^---$/ { f++ }' "$f")" = "$body" ]
  [ "$(git rev-list --count "$before"..HEAD)" = 1 ]
  [[ "$(git log -1 --format=%s)" == "releases: anfs/release 1.1.0 "* ]]
  git log -1 --format=%B | grep -qx 'Dsm-Item: acme-d0n1'
  [ -z "$(git status --porcelain -- records)" ]
  run vrm migrate
  [ "$status" -eq 0 ] && [[ "$output" == *"nothing to move"* ]]
  run vrm definition validate acme --json
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.thing == "records/rel0000001-acme-0-1-0.md") | "\(.rule) \(.status)"' <<< "$output")" = "schema ok" ]
  run vrm cut acme -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"acme 0.2.0: 0.1.0..now"*"from the record rel0000001-acme-0-1-0.md"* ]] || { echo "$output"; false; }
}

@test "validate: a record not as the schema has it is a fail naming what (a field it requires, one it has not); no store: a skip row" {
  old_record
  vrm migrate -y >/dev/null
  sed -i.bak '/^version: /d; s/^tag: v0.1.0$/tag: v0.1.0\nobjective: no release has one/' records/rel0000001-acme-0-1-0.md && rm -f records/*.bak
  run vrm definition validate acme --json
  [ "$status" -eq 1 ]
  [[ "$(jq -r '.[] | select(.thing == "records/rel0000001-acme-0-1-0.md") | .detail' <<< "$output")" == *"version: required"*"objective: no field of the schema"* ]] || { echo "$output"; false; }
  # no store found (dsm finding none): the records are not checked, said; the definition still is
  local real; real=$(readlink "$HOME/.local/bin/dsm")
  printf '#!/usr/bin/env bash\nif [[ "$1 $2" == "store list" ]]; then echo "dsm: no stores" >&2; exit 1; fi\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  [ "$(type -P dsm)" = "$BATS_TEST_TMPDIR/bin/dsm" ]
  run vrm definition validate acme --json
  [ "$(jq -r '.[] | select(.thing == "acme") | .status' <<< "$output")" = ok ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.rule == "record") | .status' <<< "$output")" = skip ] || { echo "$output"; false; }
}

@test "the kind vrm writes is the one the release schema's generated capability names vrm for: none, and the record's reads stop, saying so" {
  # dsm's answer for the schema, its release kind generated by another tool
  local real; real=$(readlink "$HOME/.local/bin/dsm")
  printf '#!/usr/bin/env bash\nif [[ "$1 $2 $3" == "schema show anfs/release" ]]; then %q "$@" | jq -c ".capabilities.generated.by.release = \\"other\\""; exit; fi\nexec %q "$@"\n' "$real" "$real" > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  run vrm cut acme -n
  [ "$status" -eq 1 ]
  [[ "$output" == *"anfs/release has no kind vrm writes"* ]] || { echo "$output"; false; }
}
