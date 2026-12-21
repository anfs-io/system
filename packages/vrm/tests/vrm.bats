#!/usr/bin/env bats
# vrm: the definitions (list, show), cut (the window, the version, -n's plan) and the gate (rsm's
# reconcile; blocking findings stop it). Run: bats packages/vrm/tests/vrm.bats </dev/null

load helper
setup() { vrm_setup; acme_release; }

@test "list and show: the release definitions in the sources" {
  run vrm list --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[] | select(.release == "mine/acme") | "\(.release) \(.version) \(.parts | join(","))"' <<< "$output")" = "mine/acme 0.2.0-dev.1 events,runtime,core" ]
  run vrm show acme --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '"\(.tag) \(.waits) \(.notes.report) \(.notes.part) \(.parts | length)"' <<< "$output")" = "v{version} blocking release-notes core 3" ]
}

@test "cut -n: the window from the last release's tags, the version, what freeze would do; nothing written" {
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme 0.2.0: 0.1.0..now"* ]]
  [[ "$output" == *"events"*"window"*"1 commits"* ]]
  [[ "$output" == *"core"*"would set"*"versions: 3 definitions to 0.2.0"* ]]
  [[ "$output" == *"core"*"would pin"*"packages/acmed/pins.yml: acmed at v0.2.0"* ]]
  [[ "$output" == *"core"*"would publish"*"notes: docs/releases/0-2.md"* ]]
  [[ "$output" == *"events"*"would set"*"versions: nothing to set"* ]]
  [[ "$output" == *"from the tags v0.1.0"* ]]
  # runtime's remote is a path: no web address for {web}
  [[ "$output" == *"runtime"*"would stop"*"artifacts: {web}: origin's address"*"is not a host's"* ]]
  [ ! -e "$XDG_STATE_HOME/vrm/acme/current.json" ]
}

@test "publishes.sums: {web} from the remote's ssh and https forms, {tag} and {version} filled in" {
  local r=$HOME/spaces/acme/runtime
  git -C "$r" remote set-url origin git@forge.example:acme/runtime.git
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"would wait"*"for https://forge.example/acme/runtime/releases/download/v0.2.0/SHA256SUMS"* ]]
  git -C "$r" remote set-url origin ssh://git@forge.example:2222/acme/runtime.git
  run vrm cut acme -n
  [[ "$output" == *"for https://forge.example/acme/runtime/releases/download/v0.2.0/SHA256SUMS"* ]]
  git -C "$r" remote set-url origin https://forge.example/acme/runtime.git
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"for https://forge.example/acme/runtime/releases/download/v0.2.0/SHA256SUMS"* ]]
  # a GitLab-style template, and {version}
  sed -i.bak 's|publishes: {sums: "[^"]*"}|publishes: {sums: "{web}/-/releases/{tag}/downloads/acmed-{version}.sums"}|' $HOME/mine/releases/acme/release.yml
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"for https://forge.example/acme/runtime/-/releases/v0.2.0/downloads/acmed-0.2.0.sums"* ]]
}

@test "publishes: the old form (a name) is refused" {
  sed -i.bak 's|publishes: {sums: "[^"]*"}|publishes: acmed|' $HOME/mine/releases/acme/release.yml
  run vrm show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"publishes: is {sums: "* ]]
}

@test "cut: the release under way; again is 73 until -f; a branch behind its remote stops it" {
  vrm cut acme
  [ "$(jq -r '"\(.version) \(.cut.from.version) \(.parts | map(.name) | join(","))"' "$XDG_STATE_HOME/vrm/acme/current.json")" = "0.2.0 0.1.0 events,runtime,core" ]
  run vrm cut acme
  [ "$status" -eq 73 ]
  run vrm cut acme -f --version 1.0.0
  [ "$status" -eq 0 ]
  [ "$(jq -r .version "$XDG_STATE_HOME/vrm/acme/current.json")" = 1.0.0 ]
  run vrm cut acme -f --version 0.1.0
  [ "$status" -eq 64 ]
  [[ "$output" == *"not above the last release's, 0.1.0"* ]]
  # the remote has a commit the branch has not
  git clone -q "$REMOTES/acme/events.git" "$BATS_TEST_TMPDIR/other"
  git -C "$BATS_TEST_TMPDIR/other" commit -q --allow-empty -m elsewhere
  git -C "$BATS_TEST_TMPDIR/other" push -q origin main
  git -C $HOME/spaces/acme/events fetch -q origin
  run vrm cut acme -f
  [ "$status" -eq 1 ]
  [[ "$output" == *"events: behind the remote"* ]]
}

@test "gate: a blocking finding stops the release (gate.waits: blocking); none lets it through" {
  # an item done with no commit naming it: rsm's claim finding, blocking
  commit_at spaces/acme/docs 9000 "done too" items/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan done 'unit: core\n')"
  export RSM_NOW=$(( T0 + 7 * 3600 )) VRM_NOW=$(( T0 + 7 * 3600 ))
  vrm cut acme
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"stopped"*"1 blocking"* ]]
  [[ "$output" == *"blocking claim acme-n0ev"* ]]
  [ "$(jq -r .gate.outcome "$XDG_STATE_HOME/vrm/acme/current.json")" = stopped ]
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"the gate has not passed"* ]]
  [ ! -e reports/2026-12-15T0700-release-notes.md ]
  # the definition's setting: findings do not hold it
  printf 'gate: {waits: none}\n' >> $HOME/mine/releases/acme/release.yml
  run vrm gate acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"passed"*"gate.waits: none"* ]]
  [ ! -e reports/2026-12-15T0700-release-notes.md ]
  run vrm gate acme
  [ "$status" -eq 0 ]
  [ -f reports/2026-12-15T0700-release-notes.md ]
}
