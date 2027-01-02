#!/usr/bin/env bats
# vrm: the resources (list, show), cut (the window, the version, -n's plan) and the gate (the
# validate family's rows of each part at the cut, then the reconcile of its facts (dsm fact list); a fail or a blocking
# finding stops it). Run: bats packages/vrm/tests/vrm.bats </dev/null

load helper
bats_require_minimum_version 1.5.0
setup() { vrm_setup; acme_release; }

@test "list and show: the release resources in the sources" {
  run vrm release definition list --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[] | select(.release == "mine/acme") | "\(.release) \(.version) \(.parts | join(","))"' <<< "$output")" = "mine/acme 0.2.0-dev.1 events,runtime,core" ]
  run vrm release definition show acme --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '"\(.tag) \(.waits) \(.notes.report) \(.notes.part) \(.parts | length)"' <<< "$output")" = "v{version} blocking release-notes core 3" ]
}

@test "cut -n: the window from the last release's tags, the version, what freeze would do; nothing written" {
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme 0.2.0: 0.1.0..now"* ]]
  [[ "$output" == *"events"*"window"*"1 commits"* ]]
  [[ "$output" == *"core"*"would set"*"versions: 3 resources to 0.2.0"* ]]
  [[ "$output" == *"core"*"would pin"*"packages/acmed/pins.yml: acmed at v0.2.0"* ]]
  [[ "$output" == *"core"*"would publish"*"notes: docs/releases/0-2.md"* ]]
  [[ "$output" == *"events"*"would set"*"versions: nothing to set"* ]]
  [[ "$output" == *"from the tags v0.1.0"* ]]
  # runtime's remote is a path: no web address for {web}
  [[ "$output" == *"runtime"*"would stop"*"artifacts: {web}: origin's address"*"is not a host's"* ]]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json" ]
}

@test "releases_to.sums: {web} from the remote's ssh and https forms, {tag} and {version} filled in" {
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
  sed -i.bak 's|releases_to: {sums: "[^"]*"}|releases_to: {sums: "{web}/-/releases/{tag}/downloads/acmed-{version}.sums"}|' $HOME/mine/releases/acme/release.yml
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"for https://forge.example/acme/runtime/-/releases/v0.2.0/downloads/acmed-0.2.0.sums"* ]]
}

@test "version_file: a path in the part's repo; an absolute one, or one with .., is refused" {
  sed -i.bak 's|{name: core, repo: acme/core,|{name: core, repo: acme/core, version_file: ../VERSION,|' $HOME/mine/releases/acme/release.yml
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"version_file: is a path in its repo (relative, no .., no spaces)"* ]]
  sed -i.bak 's|version_file: ../VERSION,|version_file: /VERSION,|' $HOME/mine/releases/acme/release.yml
  run vrm release definition show acme
  [[ "$output" == *"version_file: is a path in its repo"* ]]
}

@test "releases_to: a name is refused" {
  sed -i.bak 's|releases_to: {sums: "[^"]*"}|releases_to: acmed|' $HOME/mine/releases/acme/release.yml
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"releases_to: is {sums: "* ]]
}

@test "cut: the release under way; again is 73 until -f; a branch behind its remote stops it" {
  vrm cut acme
  [ "$(jq -r '"\(.version) \(.cut.from.version) \(.parts | map(.name) | join(","))"' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "0.2.0 0.1.0 events,runtime,core" ]
  run vrm cut acme
  [ "$status" -eq 73 ]
  run vrm cut acme -f --version 1.0.0
  [ "$status" -eq 0 ]
  [ "$(jq -r .version "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = 1.0.0 ]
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
  # an item of the release (it names a part's repo) done with no commit naming it: the reconcile's claim
  # finding, blocking
  commit_at spaces/acme/docs 9000 "done too" records/acme-n0ev-the-cli.md "$(item acme-n0ev 'The CLI' plan done 'unit_id: core\nrepo_names: [events]\n')"
  export _DSM_NOW=$(( T0 + 7 * 3600 )) _VRM_NOW=$(( T0 + 7 * 3600 ))
  vrm cut acme
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"reconcile"*"fail"*"stopped: 1 blocking"* ]] || { echo "$output"; false; }
  [[ "$output" == *"acme-n0ev"$'\t'"reconcile.claim"$'\t'"fail"$'\t'"blocking: "* ]] || { echo "$output"; false; }
  [ "$(jq -r .gate.outcome "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = stopped ]
  # freeze gates again, which asks to go on: no terminal and no -y, it stops
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"the gate stopped the release"*"or -y"* ]]
  [ -z "$(notes_at 07:00)" ]
  # the resource's setting: findings do not hold it
  printf 'gate: {waits: none}\n' >> $HOME/mine/releases/acme/release.yml
  run vrm gate acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme-n0ev"$'\t'"reconcile.claim"$'\t'"warn"* ]] || { echo "$output"; false; }
  [[ "$output" == *"passed"*"gate.waits: none"* ]]
  [ -z "$(notes_at 07:00)" ]
  # the gate writes no notes: its notes row says who does
  run vrm gate acme
  [ "$status" -eq 0 ]
  [ -z "$(notes_at 07:00)" ]
  [[ "$output" == *"notes"$'\t'"skip"$'\t'"none in the store for the window: the person writes them (the release-notes skill, dsm fact list --entry release-notes"*"agm routine run release-notes --input release='acme 0.2.0'"* ]] || { echo "$output"; false; }
  [ "$(jq -r '"\(.gate.notes) \(.gate.item_ids | join(","))"' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "null acme-d0n1,acme-n0ev" ]
  # written for the window (as the person does), the gate names them, and freeze publishes them
  notes_write
  f=$(notes_at 07:00)
  [ -n "$f" ]
  f="${f#"$HOME/spaces/acme/docs/"}"
  run vrm gate acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"$'\t'"ok"$'\t'"$f"* ]] || { echo "$output"; false; }
  [ "$(jq -r .gate.notes "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = "$f" ]
}

@test "gate: dsm fact list giving no facts, facts that are no JSON or a reconcile with no counts fails the reconcile row: a gate that could not look never passes (7502a24b)" {
  export _DSM_NOW=$(( T0 + 7 * 3600 )) _VRM_NOW=$(( T0 + 7 * 3600 ))
  vrm cut acme
  # dsm's fact list as the test says (_VRM_TEST_FACTS: its stdout, exit 0); else dsm itself
  local real; real=$(readlink "$HOME/.local/bin/dsm")
  printf '#!/usr/bin/env bash\nif [[ "$1 $2" == "fact list" && -n "${_VRM_TEST_FACTS+set}" ]]; then printf "%%s" "$_VRM_TEST_FACTS"; exit 0; fi\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  [ "$(type -P dsm)" = "$BATS_TEST_TMPDIR/bin/dsm" ]
  local f
  for f in '' '{"reconcile":' '{"reconcile":{"findings":[]}}' '{"reconcile":{"findings":[],"counts":{"claims":0,"backed":0,"commits":0}}}' '{}'; do
    _VRM_TEST_FACTS="$f" run vrm gate acme
    [ "$status" -eq 1 ] || { echo "facts: $f"; echo "$output"; false; }
    [[ "$output" == *"reconcile"$'\t'"fail"$'\t'*"the gate could not look"* ]] || { echo "facts: $f"; echo "$output"; false; }
    [[ "$output" != *"passed"* ]] || { echo "$output"; false; }
    _VRM_TEST_FACTS="$f" run vrm gate acme -n
    [ "$status" -eq 1 ] || { echo "facts: $f (-n)"; echo "$output"; false; }
  done
  [ "$(jq -r '.gate // "none"' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = none ]
  [ -z "$(notes_at 07:00)" ]
  # dsm's own facts: the gate looks, and passes
  run vrm gate acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"passed: 0 blocking"* ]] || { echo "$output"; false; }
}

@test "cut with ANFS_SPACE set (every agm job's) reads the store's release records; a call that fails stops vrm naming the step, the command and its stderr (be1edb93)" {
  export _DSM_NOW=$(( T0 + 7 * 3600 )) _VRM_NOW=$(( T0 + 7 * 3600 ))
  # the space acme in the spaces home (an organisation's root space), as ANFS_SPACE names one
  mkdir -p "$XDG_DATA_HOME/anfs/organizations/acme/spaces"
  ln -s "$HOME/spaces/acme/space.yml" "$XDG_DATA_HOME/anfs/organizations/acme/spaces/space.yml"
  ANFS_SPACE=acme run vrm cut acme -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"acme 0.2.0: 0.1.0..now"* ]] || { echo "$output"; false; }
  # dsm's document list failing: vrm says which step, which call, and what it said
  local real; real=$(readlink "$HOME/.local/bin/dsm")
  printf '#!/usr/bin/env bash\nif [[ "$1 $2" == "document list" ]]; then echo "dsm: format.sh: line 47: L_COMMON: unbound variable" >&2; exit 1; fi\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/dsm"
  chmod +x "$BATS_TEST_TMPDIR/bin/dsm"; hash -r
  [ "$(type -P dsm)" = "$BATS_TEST_TMPDIR/bin/dsm" ]
  for a in -n ""; do
    ANFS_SPACE=acme run vrm cut acme $a
    [ "$status" -eq 1 ] || { echo "$output"; false; }
    [[ "$output" == *"the last release's record: dsm document list --kind release --front-matter --json failed (exit 1): dsm: format.sh: line 47: L_COMMON: unbound variable"* ]] || { echo "$output"; false; }
  done
  [ ! -e "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json" ]
}

@test "gate: one table, the family's rows of each part at the cut, then the reconcile's; a part whose repo runs no git hooks (no hooksPath, one not there) fails it, naming the fix" {
  export _DSM_NOW=$(( T0 + 7 * 3600 )) _VRM_NOW=$(( T0 + 7 * 3600 ))
  vrm cut acme
  run --separate-stderr vrm gate acme -n --json
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  # anfs source validate on each part's tree at the cut (none declares a rule), ppm validate
  # package --at the cut's commit for core's packages, the hooks path of each, the reconcile's
  [ "$(jq -r '[.[] | select(.rule == "source") | "\(.thing) \(.status) \(.tool)"] | join(",")' <<< "$output")" = "events skip anfs,runtime skip anfs,core skip anfs" ]
  [ "$(jq -r '[.[] | select(.tool == "ppm") | .thing] | unique | join(",")' <<< "$output")" = "$HOME/mine/packages/acmed,$HOME/mine/packages/app" ]
  [ "$(jq -r '[.[] | select(.rule == "hooks") | "\(.thing) \(.status)"] | join(",")' <<< "$output")" = "events ok,runtime ok,core ok" ]
  [ "$(jq -r '.[-1] | "\(.thing) \(.rule) \(.status) \(.tool)"' <<< "$output")" = "acme 0.2.0 reconcile ok vrm" ]
  # the tree at the cut is gone, and no worktree is left
  [ "$(git -C "$HOME/mine" worktree list | wc -l | tr -d ' ')" = 1 ]
  # a commit since the cut is not the gate's: its tree is the cut's (a layering rule declared after it is not read)
  git -C "$HOME/spaces/acme/events" config --unset core.hooksPath
  git -C "$HOME/mine" config core.hooksPath "$HOME/.local/share/anfs/sources/core/distro/lib/anfs/git-hooks"
  mkdir -p "$BATS_TEST_TMPDIR/empty"; git -C "$HOME/spaces/acme/runtime" config core.hooksPath "$BATS_TEST_TMPDIR/empty"
  run --separate-stderr vrm gate acme -n --json
  [ "$status" -eq 1 ]
  [ "$(jq -r '[.[] | select(.rule == "hooks") | "\(.thing) \(.status)"] | join(",")' <<< "$output")" = "events fail,runtime warn,core fail" ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | select(.rule == "hooks" and .thing == "events") | .detail' <<< "$output")" = "no core.hooksPath: no git hook runs there" ]
  [[ "$(jq -r '.[] | select(.rule == "hooks" and .thing == "runtime") | .detail' <<< "$output")" == *"has no hook runner (run)"* ]]
  [[ "$(jq -r '.[] | select(.rule == "hooks" and .thing == "core") | .detail' <<< "$output")" == *"core.hooksPath ~/.local/share/anfs/sources/core/distro/lib/anfs/git-hooks does not exist"* ]]
  [[ "$(jq -r '.[] | select(.rule == "hooks" and .thing == "events") | .fix' <<< "$output")" == "git -C ~/spaces/acme/events config core.hooksPath "* ]]
  # without -n: the rows, and the release stopped before the reconcile's notes, nothing recorded
  run vrm gate acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"2 of the gate's rows failed (the family's on the parts at the cut"* ]] || { echo "$output"; false; }
  [ "$(jq -r '.gate // "none"' "$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json")" = none ]
  # wired again: the gate goes on
  for r in spaces/acme/events spaces/acme/runtime mine; do git -C "$HOME/$r" config core.hooksPath "$HOOKS_STUB"; done
  run vrm gate acme -n
  [ "$status" -eq 0 ]
}

@test "completion: <org>/<name> from sources/<org>/<source>/releases, and the name; never the source's label" {
  [[ -s "$HOME/.config/anfs/machine.yml" ]] || { mkdir -p "$HOME/.config/anfs"; echo organizations: > "$HOME/.config/anfs/machine.yml"; }
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/c/extra/releases/cdrel"
  printf 'description: test\n' > "$HOME/.local/share/anfs/sources/c/extra/releases/cdrel/release.yml"
  run vrm __complete definition show ''
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'cdrel$'\n'c/cdrel$'\n'* ]]
  [[ "$output" != *extra* ]]
}
