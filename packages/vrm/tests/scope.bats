#!/usr/bin/env bats
# vrm for one repo of a store (anfs-5a2ey, rws's three reports): the release's items are its
# parts' (their commits, their repo_names), never the whole store's; published notes hold only
# items tagged public unless notes.items: all; a part's check: runs at the gate, its exit failing
# it; the freeze sets version: in a release.yml that lives outside its parts' repos.
# Run: bats packages/vrm/tests/scope.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() {
  vrm_setup; sums_server; acme_release
  export ANFS_EVENT_LOG=off ANFS_VRM_WAIT_TIMEOUT=5 ANFS_VRM_WAIT_INTERVAL=1
}
teardown() { sums_server_stop; }

REL=releases/acme/release.yml

@test "gate: the release's items are its parts' (their commits, their repo_names); another repo's item neither blocks the reconcile nor is among the release's items (0baf7c20)" {
  # infra: a repo of the store, no part of the release; an item done there, one done with no commit
  code_repo acme infra
  commit_at spaces/acme/infra 3000 "$(printf 'the vault\n\nDsm-Item: acme-1nfr')" vault.tf 'v\n'
  commit_at spaces/acme/docs 7300 "$(printf 'more done\n\nDsm-Item: acme-1nfr')" \
    records/acme-1nfr-the-private-vault.md "$(item acme-1nfr 'The private vault' plan done 'unit_id: core\n')" \
    records/acme-n0ev-the-cli.md "$(item acme-n0ev 'The secret CLI' plan done 'unit_id: core\n')"
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  vrm cut acme
  run --separate-stderr vrm gate acme -n --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -r '[.[] | select(.rule == "reconcile.claim")] | length' <<< "$output")" = 0 ]
  run vrm gate acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # the release's items (the record's item_ids): its parts' only
  [ "$(jq -r '.gate.item_ids | join(",")' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = acme-d0n1 ]
  # the notes written for the window hold them alone too (dsm fact list --repos, as the gate's)
  notes_write
  f=$(notes_at 06:00)
  [ -n "$f" ]
  grep -q 'acme-d0n1' "$f"
  not grep -q 'acme-1nfr\|acme-n0ev\|private vault\|secret CLI' "$f"
}

@test "gate: published notes hold only items tagged public (notes.items: public, the default); all lets every one; unpublished notes check none (0baf7c20)" {
  sed -i.bak 's|, items: all}|}|' "$HOME/mine/$REL"
  vrm cut acme
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme-d0n1"*"notes.items"*"fail"*"not tagged public: the notes would publish its title in core's docs/releases/"* ]] || { echo "$output"; false; }
  [[ "$output" == *"of the gate's rows failed"* ]]
  [ -z "$(notes_at 06:00)" ]
  # tagged public (before the window's end): the gate goes on
  commit_at spaces/acme/docs 7400 "$(printf 'public\n\nDsm-Item: acme-d0n1')" \
    records/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan done 'unit_id: core\ntags: [public]\n')"
  run --separate-stderr vrm gate acme -n --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -r '.[] | select(.rule == "notes.items") | "\(.status) \(.detail)"' <<< "$output")" = "ok public: every item the notes hold is tagged public" ]
  # notes kept in the store (no publish): nothing to check
  sed -i.bak 's|, publish: docs/releases/||' "$HOME/mine/$REL"
  run --separate-stderr vrm gate acme -n --json
  [ "$(jq -r '[.[] | select(.rule == "notes.items")] | length' <<< "$output")" = 0 ]
  sed -i.bak 's|notes: {report: release-notes|notes: {report: release-notes, items: some|' "$HOME/mine/$REL"
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"notes.items: is public"* ]]
}

@test "gate: a part's check: runs in its checkout at the cut, its exit failing the gate; -n says it, a checkout off the cut fails it (03d3544e)" {
  check() { sed -i.bak "s|{name: events, repo: acme/events[^}]*}|{name: events, repo: acme/events, check: \"$1\"}|" "$HOME/mine/$REL"; }
  check 'test -f SPEC.md \&\& echo checked'
  vrm cut acme
  run --separate-stderr vrm gate acme -n --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -r '.[] | select(.rule == "check") | "\(.thing) \(.status)"' <<< "$output")" = "events skip" ]
  run --separate-stderr vrm gate acme --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -r '.[] | select(.rule == "check") | "\(.thing) \(.status) \(.tool)"' <<< "$output")" = "events ok vrm" ]
  grep -qx checked "$XDG_STATE_HOME/anfs/tools/vrm/acme/check-events.log"
  # a check that fails stops the release
  check 'echo boom; exit 3'
  vrm cut acme -f
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"events"*"check"*"fail"*"exited 3 at"*"(last: boom)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"of the gate's rows failed"* ]]
  # the checkout at another commit: its check would test that, not the cut's
  check true
  git -C "$HOME/spaces/acme/events" switch -q -c elsewhere
  git -C "$HOME/spaces/acme/events" commit -q --allow-empty -m elsewhere
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"events"*"check"*"fail"*"(the cut's): its check would test another commit"* ]] || { echo "$output"; false; }
  check ''
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"check: is the command the gate runs"* ]]
}

@test "freeze: a release.yml outside its parts' repos has its version: set and committed where it lives, after the parts (aa9345e9)" {
  # the resource in a source of its own (c/extra, ~/rel), no part's: core holds it no more
  git init -q -b main "$HOME/rel"
  mkdir -p "$HOME/rel/releases"
  cp -R "$HOME/mine/releases/acme" "$HOME/rel/releases/acme"
  git -C "$HOME/rel" add -A && git -C "$HOME/rel" commit -q -m "acme's release"
  git -C "$HOME/mine" rm -q -r releases && commit_at mine 5500 "the release lives elsewhere"
  git -C "$HOME/mine" push -q origin main
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/c" && ln -s "$HOME/rel" "$HOME/.local/share/anfs/sources/c/extra"
  run vrm cut acme -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"acme"*"would set"*"resource: ~/rel/releases/acme/release.yml to 0.2.0, committed in its own repo"* ]] || { echo "$output"; false; }
  [[ "$output" == *"core"*"would set"*"versions: 2 resources to 0.2.0"* ]]
  vrm cut acme
  vrm gate acme
  publish_sums v0.2.0
  run vrm freeze acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"resource"*"~/rel/releases/acme/release.yml set to 0.2.0, committed in ~/rel (not pushed"* ]] || { echo "$output"; false; }
  [ "$(sed -n 's/^version: //p' "$HOME/rel/$REL")" = 0.2.0 ]
  [ "$(git -C "$HOME/rel" log -1 --format=%s)" = "release acme 0.2.0: version" ]
  [ -z "$(git -C "$HOME/rel" status --porcelain)" ]
  [ "$(jq -r '.steps[] | select(.part == "-" and .step == "resource") | .outcome' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = ok ]
  # again: done, not done twice
  run vrm freeze acme -n
  [[ "$output" == *"acme"*"done"*"resource"* ]]
}
