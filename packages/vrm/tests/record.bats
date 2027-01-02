#!/usr/bin/env bats
# vrm: a release's record is Quire's (yardstick, garden anfs-ithec): a document of the kind vrm
# writes (the one whose generated capability names vrm), read through core's library; one written
# before Quire 3 (type: release) stops the cut and fails validate, and vrm migrate moves the
# store's once; vrm validate checks each record by Quire's rules. Run: bats
# packages/vrm/tests/record.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() { vrm_setup; acme_release; }

# A record of acme <version> as vrm wrote it before Quire 3 (type: release), its window ending at
# the v0.1.0 tags, committed in the store
old_record() {
  local ev rt co
  ev=$(git -C "$HOME/spaces/acme/events" rev-parse 'v0.1.0^{commit}')
  rt=$(git -C "$HOME/spaces/acme/runtime" rev-parse 'v0.1.0^{commit}')
  co=$(git -C "$HOME/mine" rev-parse 'v0.1.0^{commit}')
  commit_at spaces/acme/docs -6000 "release: acme 0.1.0" records/rel0000001-acme-0-1-0.md \
    "---\ntype: release\nid: rel0000001\ntitle: acme 0.1.0\ndescription: 'acme 0.1.0: 3 parts tagged v0.1.0'\ncreated_at: \"2026-12-14T22:00:00+08:00\"\ngenerated:\n  by: vrm\n  at: \"2026-12-14T22:00:00+08:00\"\nitem_ids: []\nrelease: acme\nversion: 0.1.0\ntag: v0.1.0\nresource: releases/acme/release.yml\nwindow:\n  from: {}\n  to:\n    at: \"2026-12-14T22:00:00+08:00\"\n    commits: {events: $ev, runtime: $rt, core: $co}\nparts: []\ngate: {outcome: passed, blocking: 0, minor: 0}\nartifacts: {}\nsteps: []\nfrozen: \"2026-12-14T22:00:00+08:00\"\n---\n\n# acme 0.1.0\n\nFrozen.\n"
}

@test "a record written before Quire 3: cut stops naming vrm migrate, validate fails it; migrate moves it once, one commit; then the cut starts from it" {
  old_record
  run vrm cut acme -n
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme-0-1-0.md written before Quire 3 (type: release)"*"vrm migrate"* ]] || { echo "$output"; false; }
  run vrm validate acme --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '.[] | select(.thing == "records/rel0000001-acme-0-1-0.md") | "\(.rule) \(.status) \(.field) \(.fix)"' <<< "$output")" = "quire fail type vrm migrate" ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.thing == "acme") | "\(.rule) \(.status)"' <<< "$output")" = "release ok" ]
  # -n: the plan, nothing written
  local before; before=$(git rev-parse HEAD)
  run vrm migrate -n
  [ "$status" -eq 0 ]
  [[ "$output" != *"$HOME/spaces"* ]] || { echo "$output"; false; }
  [[ "$output" == *"records/rel0000001-acme-0-1-0.md"*"plan"*"type: release → document, kind: release"* ]] || { echo "$output"; false; }
  [ "$(git rev-parse HEAD)" = "$before" ]
  grep -qx 'type: release' records/rel0000001-acme-0-1-0.md
  # the move: its type: line alone, one commit with --item's trailer
  local was; was=$(sed '/^type: release$/d' records/rel0000001-acme-0-1-0.md)
  run vrm migrate --item acme-d0n1 -y
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"1 of 1 release record(s) moved to Quire 3"* ]] || { echo "$output"; false; }
  [ "$(yq --front-matter=extract -r '"\(.type) \(.kind)"' records/rel0000001-acme-0-1-0.md)" = "document release" ]
  [ "$(sed '/^type: document$/d; /^kind: release$/d' records/rel0000001-acme-0-1-0.md)" = "$was" ]
  [ "$(git rev-list --count "$before"..HEAD)" = 1 ]
  [ "$(git log -1 --format=%s)" = "releases: Quire 3 (type: document, kind: release)" ]
  git log -1 --format=%B | grep -qx 'Dsm-Item: acme-d0n1'
  [ -z "$(git status --porcelain -- records)" ]
  run vrm migrate
  [ "$status" -eq 0 ] && [[ "$output" == *"nothing to move"* ]]
  run vrm validate acme --json
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.thing == "records/rel0000001-acme-0-1-0.md") | "\(.rule) \(.status)"' <<< "$output")" = "quire ok" ]
  run dsm validate
  [[ "$output" != *"acme-0.1.0.md"* ]] || { echo "$output"; false; }
  run vrm cut acme -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"acme 0.2.0: 0.1.0..now"*"from the record rel0000001-acme-0-1-0.md"* ]] || { echo "$output"; false; }
}

@test "validate: a record breaking Quire's rules is a row per rule (no version, a field of no kind's), naming the field; no store: a skip row" {
  old_record
  vrm migrate -y >/dev/null
  sed -i.bak '/^version: /d; s/^tag: v0.1.0$/tag: v0.1.0\nobjective: no release has one/' records/rel0000001-acme-0-1-0.md && rm -f records/*.bak
  run vrm validate acme --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '[.[] | select(.thing == "records/rel0000001-acme-0-1-0.md") | "\(.field) \(.status)"] | sort | join(",")' <<< "$output")" = "objective warn,version fail" ] || { echo "$output"; false; }
  # no store found (dsm finding none): the records are not checked, said; the resource still is
  local real; real=$(readlink "$HOME/.local/bin/dsm")
  printf '#!/usr/bin/env bash\nif [[ "$1 $2" == "store list" ]]; then echo "dsm: no stores" >&2; exit 1; fi\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  [ "$(type -P dsm)" = "$BATS_TEST_TMPDIR/bin/dsm" ]
  run vrm validate acme --json
  [ "$(jq -r '.[] | select(.thing == "acme") | .status' <<< "$output")" = ok ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.rule == "record") | .status' <<< "$output")" = skip ] || { echo "$output"; false; }
}

@test "the kind vrm writes is the one Quire's generated capability names vrm for: none, and the record's reads stop, saying so" {
  # a copy of Quire's data, the release kind generated by another tool
  local q="$HOME/.local/share/anfs/tools/quire" copy="$BATS_TEST_TMPDIR/quire-data"
  cp -RL "$q" "$copy"
  yq -i '.capabilities.generated.by.release = "other"' "$copy/document.yml"
  rm "$q" && ln -s "$copy" "$q"
  run vrm cut acme -n
  [ "$status" -eq 1 ]
  [[ "$output" == *"Quire's document type has no kind vrm writes"* ]] || { echo "$output"; false; }
}
