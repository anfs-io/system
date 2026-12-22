#!/usr/bin/env bats
# vrm, end to end on a release of three parts with bare remotes in the test's temp directory: cut,
# gate, freeze (stopped mid-way at a part's sums, then resumed), record, the events, the next cut
# from the record. runtime's sums appear on a plain HTTP server on a loopback port.
# Run: bats packages/vrm/tests/freeze.bats </dev/null

load helper
setup() { vrm_setup; sums_server; acme_release; export ANFS_EVENT_LOG=on VRM_WAIT_TIMEOUT=2 VRM_WAIT_INTERVAL=1; }
teardown() { sums_server_stop; }

events_of() { cat "$XDG_STATE_HOME"/anfs/events/acmespace1/*.jsonl 2>/dev/null | jq -r 'select(.type | startswith("io.anfs.release.")) | "\(.type | sub("io.anfs."; "")) \(.subject) \(.data.version)"'; }

@test "cut, gate, freeze stopped at runtime's sums (not there in time), resumed as they appear, record: every part tagged and pushed in order" {
  vrm cut acme
  vrm gate acme
  [ -f reports/2026-12-15T0600-release-notes.md ]
  run vrm freeze acme
  [ "$status" -eq 1 ]
  url="${SUMS_URL/\{tag\}/v0.2.0}"
  [[ "$output" == *"runtime"*"failed"*"artifacts: $url did not appear in 2s (last: HTTP 404; VRM_WAIT_TIMEOUT)"* ]]
  [[ "$output" == *"stopped at runtime's artifacts (part 2 of 3); freeze again resumes there"* ]]
  # events and runtime are tagged and pushed; core is not touched
  [ "$(git --git-dir="$REMOTES/acme/events.git" rev-parse v0.2.0^{commit})" = "$(git -C $HOME/spaces/acme/events rev-parse main)" ]
  [ "$(git --git-dir="$REMOTES/acme/runtime.git" rev-parse v0.2.0^{commit})" = "$(git -C $HOME/spaces/acme/runtime rev-parse main)" ]
  run git --git-dir="$REMOTES/acme/core.git" rev-parse -q --verify v0.2.0
  [ "$status" -ne 0 ]
  [ "$(git -C $HOME/mine log -1 --format=%s)" = "app: the api" ]
  run vrm status acme --json
  [ "$(jq -r 'map(select(.outcome == "failed")) | .[] | "\(.part) \(.step)"' <<< "$output")" = "runtime artifacts" ]
  # resumed: what was done is not done again; the sums appear after a delay, while it waits
  publish_sums v0.2.0 2
  VRM_WAIT_TIMEOUT=30 run vrm freeze acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"events"*"done"*"push"* ]]
  [[ "$output" == *"runtime"*"artifacts"*"4 artifacts of v0.2.0"* ]]
  [[ "$output" == *"core"*"versions"*"3 resources set to 0.2.0"* ]]
  [[ "$output" == *"frozen, 3 parts tagged v0.2.0"* ]]
  # core: versions, the pin (its two platforms, the published sums), the notes, then the tag, pushed
  [ "$(in_remote core v0.2.0 packages/app/package.yml | sed -n 's/^version: //p')" = 0.2.0 ]
  [ "$(in_remote core v0.2.0 releases/acme/release.yml | sed -n 's/^version: //p')" = 0.2.0 ]
  [ "$(in_remote core v0.2.0 packages/acmed/pins.yml | yq -r '.acmed.version')" = v0.2.0 ]
  [ "$(in_remote core v0.2.0 packages/acmed/pins.yml | yq -r '.acmed.sha256."darwin-arm64"')" = "$(stub_sum darwin-arm64)" ]
  [ "$(in_remote core v0.2.0 packages/acmed/pins.yml | yq -r '.acmed.sha256 | keys | join(",")')" = darwin-arm64,linux-amd64 ]
  in_remote core v0.2.0 docs/releases/0-2.md | grep -qx '# acme 0.2.0'
  [ "$(git -C $HOME/mine log --format=%s v0.1.0..v0.2.0 | head -3 | tr '\n' '|')" = "release acme 0.2.0: notes|release acme 0.2.0: pins acmed v0.2.0|release acme 0.2.0: versions|" ]
  [ "$(events_of)" = "release.frozen acme/0.2.0 0.2.0" ]
  # the record: a document of the store, committed, with every step's outcome
  run vrm record acme
  [ "$status" -eq 0 ]
  f=releases/acme-0.2.0.md
  [ -f "$f" ]
  [ "$(git log -1 --format=%s)" = "release: acme 0.2.0" ]
  [ -z "$(git status --porcelain -- "$f" reports)" ]
  fm=$(yq --front-matter=extract -o=json -I=0 . "$f")
  [ "$(jq -r '"\(.type) \(.release) \(.version) \(.tag) \(.gate.outcome) \(.items | join(","))"' <<< "$fm")" = "release acme 0.2.0 v0.2.0 passed acme-d0n1" ]
  [ "$(jq -r '[.steps[] | select(.outcome == "failed")] | length' <<< "$fm")" = 0 ]
  [ "$(jq -r '.window.to.commits.core' <<< "$fm")" = "$(git -C $HOME/mine rev-parse v0.2.0^{commit})" ]
  grep -q '| runtime | artifacts | ok | 4 artifacts of v0.2.0 |' "$f"
  [ "$(events_of | tail -1)" = "release.recorded acme/0.2.0 0.2.0" ]
  [ -f "$XDG_STATE_HOME/vrm/acme/0.2.0.json" ]
  [ ! -e "$XDG_STATE_HOME/vrm/acme/current.json" ]
  run dsm lint
  [[ "$output" != *"$f"* ]]
  # the next release starts where this one ended: the record's window
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme 0.3.0: 0.2.0..now"*"from the record acme-0.2.0.md"* ]]
  [[ "$output" == *"core"*"window"*"0 commits"* ]]
}

@test "freeze: a branch moved since the cut stops it; a cut not frozen is replaced with -f, a frozen one never" {
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  commit_at spaces/acme/events 7200 "late" late.md 'late\n'
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"events"*"moved"* ]]
  run vrm cut acme
  [ "$status" -eq 73 ]
  vrm cut acme -f
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ]
  run vrm cut acme -f
  [ "$status" -eq 73 ]
  [[ "$output" == *"its freeze has begun"* ]]
}

@test "{web} with no web address (a path remote): the freeze stops at the part, saying so" {
  sed -i.bak 's|releases_to: {sums: "[^"]*"}|releases_to: {sums: "{web}/releases/download/{tag}/SHA256SUMS"}|' $HOME/mine/releases/acme/release.yml
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"runtime"*"failed"*"artifacts: {web}: origin's address ($REMOTES/acme/runtime.git) is not a host's (ssh or https)"* ]]
}

@test "a sums file with no sums in it stops the freeze at once" {
  mkdir -p "$BATS_TEST_TMPDIR/www/v0.2.0"
  printf 'not a sum\n' > "$BATS_TEST_TMPDIR/www/v0.2.0/SHA256SUMS"
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"runtime"*"failed"*"SHA256SUMS holds no sums"* ]]
}

@test "the plugin seam: a resource that names steps stops the stage (plugins come next)" {
  sed -i.bak 's/^notes:/steps: {freeze: [wrangler-build]}\nnotes:/' $HOME/mine/releases/acme/release.yml
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"steps.freeze names wrangler-build: vrm runs no plugins yet"* ]]
}
