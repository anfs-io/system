#!/usr/bin/env bats
# vrm, end to end on a release of three parts with bare remotes in the test's temp directory: cut,
# gate, freeze (stopped mid-way at a part's sums, then resumed), record, the events, the next cut
# from the record. runtime's sums appear on a plain HTTP server on a loopback port.
# Run: bats packages/vrm/tests/freeze.bats </dev/null

load helper
setup() { vrm_setup; sums_server; acme_release; export ANFS_EVENT_LOG=on ANFS_VRM_WAIT_TIMEOUT=2 ANFS_VRM_WAIT_INTERVAL=1; }
teardown() { sums_server_stop; }

events_of() { cat "$XDG_STATE_HOME"/anfs/events/acmespace1/*.jsonl 2>/dev/null | jq -r 'select(.type | startswith("io.anfs.release.")) | "\(.type | sub("io.anfs."; "")) \(.subject) \(.data.version)"'; }

@test "cut, gate, freeze stopped at runtime's sums (not there in time), resumed as they appear, record: every part tagged and pushed in order" {
  vrm cut acme
  # the notes, written before the gate (the person's, the release-notes skill): the gate names them
  notes_write
  vrm gate acme
  [ -n "$(notes_at 06:00)" ]
  [ "$HOME/spaces/acme/docs/$(jq -r .gate.notes "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "$(notes_at 06:00)" ]
  run vrm freeze acme
  [ "$status" -eq 1 ]
  url="${SUMS_URL/\{tag\}/v0.2.0}"
  [[ "$output" == *"runtime"*"failed"*"artifacts: $url did not appear in 2s (last: HTTP 404; ANFS_VRM_WAIT_TIMEOUT)"* ]]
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
  ANFS_VRM_WAIT_TIMEOUT=30 run vrm freeze acme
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
  f=$(relrec acme-0-2-0.md)
  [ -f "$f" ]
  [ "$(git log -1 --format=%s)" = "release: acme 0.2.0" ]
  [ -z "$(git status --porcelain -- "$f" reports)" ]
  fm=$(yq --front-matter=extract -o=json -I=0 . "$f")
  [ "$(jq -r '"\(.type) \(.kind) \(.release) \(.version) \(.tag) \(.gate.outcome) \(.item_ids | join(","))"' <<< "$fm")" = "document release acme 0.2.0 v0.2.0 passed acme-d0n1" ]
  # the release schema's kind: its fields in the schema's order, type and kind first
  [ "$(jq -r 'keys_unsorted[0:4] | join(",")' <<< "$fm")" = "type,kind,id,title" ]
  [ "$(jq -r '[.steps[] | select(.outcome == "failed")] | length' <<< "$fm")" = 0 ]
  [ "$(jq -r '.window.to.commits.core' <<< "$fm")" = "$(git -C $HOME/mine rev-parse v0.2.0^{commit})" ]
  grep -q '| runtime | artifacts | ok | 4 artifacts of v0.2.0 |' "$f"
  [ "$(events_of | tail -1)" = "release.recorded acme/0.2.0 0.2.0" ]
  [ -f "$XDG_STATE_HOME/anfs/tools/vrm/acme/0.2.0.json" ]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json" ]
  run dsm validate
  [[ "$output" != *"$f"* ]]
  # the next release starts where this one ended: the record's window
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme 0.3.0: 0.2.0..now"*"from the record "*"-acme-0-2-0.md"* ]]
  [[ "$output" == *"core"*"window"*"0 commits"* ]]
}

@test "freeze's versions: the part's version_file, and a manifest with no version yet, set to the release's version with the resources, in the one commit" {
  sed -i.bak 's|{name: core, repo: acme/core,|{name: core, repo: acme/core, version_file: lib/acme/VERSION,|' $HOME/mine/releases/acme/release.yml && rm -f $HOME/mine/releases/acme/*.bak
  mkdir -p $HOME/mine/lib/acme $HOME/mine/packages/fresh && echo 0.2.0-dev.1 > $HOME/mine/lib/acme/VERSION
  # a new package: nothing gave it a version at its commit (anfs-0iq1y); the freeze does
  printf 'description: "new since the last release"\n' > $HOME/mine/packages/fresh/package.yml
  git -C $HOME/mine add lib/acme/VERSION packages/fresh && git -C $HOME/mine commit -q -am "acme: its version_file" && git -C $HOME/mine push -q origin main
  publish_sums v0.2.0
  run vrm cut acme -n
  [[ "$output" == *"core"*"would set"*"versions: 5 resources to 0.2.0"* ]] || { echo "$output"; false; }
  run vrm release definition show acme
  [[ "$output" == *"core acme/core pins packages/acmed/pins.yml version_file lib/acme/VERSION"* ]]
  vrm cut acme
  notes_write
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"core"*"versions"*"5 resources set to 0.2.0"* ]]
  [ "$(in_remote core v0.2.0 lib/acme/VERSION)" = 0.2.0 ]
  [ "$(in_remote core v0.2.0 packages/fresh/package.yml | sed -n 's/^version: //p')" = 0.2.0 ]
  [ "$(git -C $HOME/mine show --format= --name-only v0.2.0~2 | sort | tr '\n' ' ')" = "lib/acme/VERSION packages/acmed/package.yml packages/app/package.yml packages/fresh/package.yml releases/acme/release.yml " ]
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

@test "gate -y goes on past blocking findings: overridden, the notes named; the record names the override and its findings (anfs-ov2uo)" {
  publish_sums v0.2.0
  commit_at spaces/acme/docs 9000 "done too" records/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan done 'unit_id: core\nrepo_names: [events]\n')"
  export _DSM_NOW=$(( T0 + 7 * 3600 )) _VRM_NOW=$(( T0 + 7 * 3600 ))
  vrm cut acme
  notes_write
  run vrm gate acme -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"the gate overridden (-y), past 1 findings"* ]]
  st="$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json"
  [ "$(jq -r '"\(.gate.outcome) \(.gate.override.by) \(.gate.override.findings | map(.subject) | join(","))"' "$st")" = "overridden -y acme-n0ev" ]
  [ -n "$(notes_at 07:00)" ]
  run vrm freeze acme
  [ "$status" -eq 0 ]
  run vrm record acme
  [ "$status" -eq 0 ]
  f=$(relrec acme-0-2-0.md)
  fm=$(yq --front-matter=extract -o=json -I=0 . "$f")
  [ "$(jq -r '"\(.gate.outcome) \(.gate.override.by) \(.gate.override.findings[0].check) \(.gate.override.findings[0].subject)"' <<< "$fm")" = "overridden -y claim acme-n0ev" ]
  grep -q '^## The gate overridden$' "$f"
  grep -q '^- blocking claim acme-n0ev: ' "$f"
}

@test "freeze -y on a gate that stopped: gated again and gone on past, then frozen" {
  publish_sums v0.2.0
  commit_at spaces/acme/docs 9000 "done too" records/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan done 'unit_id: core\nrepo_names: [events]\n')"
  export _DSM_NOW=$(( T0 + 7 * 3600 )) _VRM_NOW=$(( T0 + 7 * 3600 ))
  vrm cut acme
  run vrm gate acme
  [ "$status" -eq 1 ]
  run vrm freeze acme -y
  [ "$status" -eq 0 ]
  [[ "$output" == *"the gate overridden (-y)"*"frozen, 3 parts tagged v0.2.0"* ]]
  [ "$(jq -r .gate.outcome "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = overridden ]
}

@test "head: a part's new head recorded once its freeze has begun (a fix after its tag); refused before, and for a commit without the one recorded (anfs-ov2uo)" {
  rt="$HOME/spaces/acme/runtime"
  vrm cut acme
  vrm gate acme
  run vrm part update acme runtime head=main
  [ "$status" -eq 1 ]
  [[ "$output" == *"its freeze has not begun: cut it again"* ]]
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"stopped at runtime's artifacts"* ]]
  old=$(git -C "$rt" rev-parse main)
  # the fix, on main after the tag: freeze stops on the branch that moved, naming the way on
  commit_at spaces/acme/runtime 7300 "$(printf 'runtime: the fix\n\nDsm-Item: acme-d0n1')" fix.go 'package main\n'
  new=$(git -C "$rt" rev-parse main)
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"record its new head (vrm part update acme runtime head=main)"* ]]
  run vrm part update acme runtime
  [ "$status" -eq 64 ]
  run vrm part update acme runtime tag=v1
  [ "$status" -eq 64 ]
  run vrm part update acme nope head=main
  [ "$status" -eq 1 ]
  [[ "$output" == *"no part nope"* ]]
  run vrm part update acme runtime head="$old~1"
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not hold ${old:0:12}"* ]]
  run vrm part update acme runtime head=main
  [ "$status" -eq 0 ]
  [[ "$output" == *"runtime"*"head"*"${old:0:12} → ${new:0:12} (1 commits)"* ]]
  [[ "$output" == *"v0.2.0 is on ${old:0:12}, not ${new:0:12}: the tag is not moved here"* ]]
  [ "$(jq -r '.parts[] | select(.name == "runtime") | .head' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "$new" ]
  run vrm part update acme runtime head=main
  [[ "$output" == *"nothing changed"* ]]
  # the person moves the tag; the freeze goes on from the new head
  git -C "$rt" tag -f -a v0.2.0 -m "acme 0.2.0" "$new" >/dev/null
  git -C "$rt" push -q -f origin main refs/tags/v0.2.0
  publish_sums v0.2.0
  run vrm freeze acme
  [ "$status" -eq 0 ]
  run vrm record acme -n
  [ "$status" -eq 0 ] && [[ "$output" == *"would record"* ]]
  ! relrec acme-0-2-0.md
  # the release schema holds the record: one it breaks (a field it requires that vrm does not
  # write, as dsm gives the schema) refuses it, naming the field; nothing written
  local real; real=$(readlink "$HOME/.local/bin/dsm")
  printf '#!/usr/bin/env bash\nif [[ "$1 $2 $3" == "schema show anfs/release" ]]; then %q "$@" | jq -c ".required += [\\"objective\\"] | .fields += [\\"objective\\"]"; exit; fi\nexec %q "$@"\n' "$real" "$real" > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  run vrm record acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"the record of acme 0.2.0: not as anfs/release's release"*"objective: required"* ]] || { echo "$output"; false; }
  ! relrec acme-0-2-0.md
  rm "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  vrm record acme
  grep -q "| cut | runtime | head | ok | ${old:0:12}..${new:0:12}: 1 commits, recorded by vrm part update |" "$(relrec acme-0-2-0.md)"
  [ "$(yq --front-matter=extract -r '.window.to.commits.runtime' "$(relrec acme-0-2-0.md)")" = "$new" ]
}
