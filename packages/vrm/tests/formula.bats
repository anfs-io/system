#!/usr/bin/env bats
# vrm's formula step: after core's tag is pushed, its tag tarball (formula.url) is fetched until
# two fetches agree, and the tap's formula (acme/homebrew-tap's Formula/acme.rb, a bare remote in
# the test's temp directory) gets its url, sha256 and version, one commit, the tap's main pushed.
# The tarball is served by a plain HTTP server on a loopback port (or file://).
# Run: bats packages/vrm/tests/formula.bats </dev/null

load helper
setup() {
  vrm_setup
  sums_server
  export TAP_URL="$SUMS_BASE/{tag}.tar.gz"
  [[ "$BATS_TEST_DESCRIPTION" != *"file://"* ]] || TAP_URL="file://$BATS_TEST_TMPDIR/www/{tag}.tar.gz"
  acme_release
  export ANFS_VRM_WAIT_TIMEOUT=2 ANFS_VRM_WAIT_INTERVAL=1
  TAP="$HOME/spaces/acme/homebrew-tap"
  TAP_HEAD=$(git -C "$TAP" rev-parse HEAD)
}
teardown() { sums_server_stop; }

tap_remote() { git --git-dir="$REMOTES/acme/homebrew-tap.git" "$@"; }

@test "freeze: core's tarball not there yet stops at core's formula, after its tag; again once it is: url, sha256, version set, committed, pushed" {
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"core"*"failed"*"formula: $SUMS_BASE/v0.2.0.tar.gz: "*"(for 2s; ANFS_VRM_WAIT_TIMEOUT): freeze again to try again"* ]]
  [[ "$output" == *"stopped at core's formula (part 3 of 3); freeze again resumes there"* ]]
  # core is tagged and pushed; the tap is untouched
  [ "$(git --git-dir="$REMOTES/acme/core.git" rev-parse v0.2.0^{commit})" = "$(git -C $HOME/mine rev-parse main)" ]
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  [ -z "$(git -C "$TAP" status --porcelain)" ]
  publish_tarball v0.2.0
  sha="$REPLY"
  run vrm freeze acme
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"core"*"done"*"push"* ]]
  [[ "$output" == *"core"*"formula"*"acme/homebrew-tap Formula/acme.rb: $SUMS_BASE/v0.2.0.tar.gz, sha256 ${sha:0:12}, pushed to origin main"* ]]
  f=$(tap_remote show main:Formula/acme.rb)
  grep -qx "  url \"$SUMS_BASE/v0.2.0.tar.gz\"" <<< "$f"
  grep -qx "  sha256 \"$sha\"" <<< "$f"
  grep -qx '  version "0.2.0"' <<< "$f"
  # the bottle's sums are not the formula's
  grep -qx "    sha256 cellar: :any, arm64_sequoia: \"$SUM_A\"" <<< "$f"
  [ "$(git -C "$TAP" log -1 --format=%s)" = "release acme 0.2.0: Formula/acme.rb" ]
  [ "$(git -C "$TAP" rev-parse main)" = "$(tap_remote rev-parse main)" ]
  [ "$(git -C "$TAP" diff --name-only "$TAP_HEAD" main)" = Formula/acme.rb ]
  # the tap is not tagged
  [ -z "$(tap_remote tag -l)" ]
  # the record has the step
  vrm record acme --no-commit
  grep -q '| core | formula | ok | acme/homebrew-tap Formula/acme.rb' "$(relrec acme-0-2-0.md)"
}

@test "-n writes nothing: cut -n and freeze -n print the formula as it would be and the commands" {
  publish_sums v0.2.0
  run vrm cut acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"core"*"formula"*"acme/homebrew-tap Formula/acme.rb on main"* ]]
  [[ "$output" == *"core"*"would set"*"formula: acme/homebrew-tap Formula/acme.rb"*"to $SUMS_BASE/v0.2.0.tar.gz"* ]]
  vrm cut acme
  vrm gate acme
  run vrm freeze acme -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"core"*"pending"*"formula"* ]]
  [[ "$output" == *"  url \"$SUMS_BASE/v0.2.0.tar.gz\""* ]]
  [[ "$output" == *"  sha256 \"<the sha256 of $SUMS_BASE/v0.2.0.tar.gz, once the tag is pushed>\""* ]]
  [[ "$output" == *'  version "0.2.0"'* ]]
  [[ "$output" == *"git -C ~/spaces/acme/homebrew-tap push origin main"* ]]
  # once the tarball is there, -n gives its sum
  git -C "$HOME/mine" tag v0.2.0
  publish_tarball v0.2.0
  sha="$REPLY"
  git -C "$HOME/mine" tag -d v0.2.0 >/dev/null
  run vrm freeze acme -n
  [[ "$output" == *"  sha256 \"$sha\""* ]]
  # nothing written, committed or pushed anywhere
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  [ "$(tap_remote rev-parse main)" = "$TAP_HEAD" ]
  [ -z "$(git -C "$TAP" status --porcelain)" ]
  run git --git-dir="$REMOTES/acme/core.git" rev-parse -q --verify v0.2.0
  [ "$status" -ne 0 ]
  [ "$(vrm status acme --json | jq '[.[] | select(.stage == "freeze")] | length')" = 0 ]
}

@test "a pre-release is never set: the formula step refuses a -dev version (file:// url)" {
  publish_sums v0.2.0-dev.3
  vrm cut acme
  vrm gate acme
  # a state whose version is a pre-release (cut takes X.Y.Z only)
  st="$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json"
  jq '.version = "0.2.0-dev.3"' "$st" > "$st.new" && mv "$st.new" "$st"
  run vrm freeze acme -n
  [[ "$output" == *"core"*"would stop"*"formula: 0.2.0-dev.3 is a pre-release: a formula is set to releases only"* ]]
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"core"*"failed"*"formula: 0.2.0-dev.3 is a pre-release: a formula is set to releases only"* ]]
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  [ "$(tap_remote rev-parse main)" = "$TAP_HEAD" ]
}

@test "file:// url; a file that is no tarball stops the step, saying so; the tap is untouched" {
  publish_sums v0.2.0
  mkdir -p "$BATS_TEST_TMPDIR/www"
  echo "not a tarball" > "$BATS_TEST_TMPDIR/www/v0.2.0.tar.gz"
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"core"*"failed"*"formula: file://$BATS_TEST_TMPDIR/www/v0.2.0.tar.gz: not a gzipped tar"* ]]
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  publish_tarball v0.2.0
  sha="$REPLY"
  run vrm freeze acme
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  tap_remote show main:Formula/acme.rb | grep -qx "  url \"file://$BATS_TEST_TMPDIR/www/v0.2.0.tar.gz\""
  tap_remote show main:Formula/acme.rb | grep -qx "  sha256 \"$sha\""
}

@test "a formula: that is not {repo, file, url} is refused by show; a tap with no checkout stops the cut" {
  sed -i.bak 's|formula: {repo: acme/homebrew-tap, |formula: {repo: acme/nowhere, |' "$HOME/mine/releases/acme/release.yml"
  run vrm cut acme -n
  [[ "$output" == *"no checkout of core's formula (acme/nowhere)"* ]]
  sed -i.bak 's|formula: {repo: acme/nowhere, file: Formula/acme.rb, |formula: {repo: acme/nowhere, |' "$HOME/mine/releases/acme/release.yml"
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"a part's formula: is {repo: <the tap, owner/name>, file: <the formula in it, or a list of them>, url: "* ]]
}

@test "file: a list: one release sets each formula to the same tarball, one commit, one push; -n prints each" {
  # a second formula in the tap (as anfs's anfs-core and anfs, from one tag)
  sed 's/class Acme /class AcmeCore /' "$TAP/Formula/acme.rb" > "$TAP/Formula/acme-core.rb"
  git -C "$TAP" add Formula/acme-core.rb && git -C "$TAP" commit -qm acme-core && git -C "$TAP" push -q origin main
  TAP_HEAD=$(git -C "$TAP" rev-parse HEAD)
  sed -i.bak 's|file: Formula/acme.rb,|file: [Formula/acme-core.rb, Formula/acme.rb],|' "$HOME/mine/releases/acme/release.yml"
  git -C "$HOME/mine" commit -qam "two formulas"
  git -C "$HOME/mine" push -q origin main
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  run vrm freeze acme -n
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"--- Formula/acme-core.rb, as it would be:"*"--- Formula/acme.rb, as it would be:"* ]]
  [[ "$output" == *"--only -- Formula/acme-core.rb Formula/acme.rb"* ]]
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  # the tag first (the tarball is not there yet: stopped at the formula, the tap untouched), then
  # the tarball, then the freeze again
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  publish_tarball v0.2.0
  sha="$REPLY"
  run vrm freeze acme
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"core"*"formula"*"acme/homebrew-tap Formula/acme-core.rb, Formula/acme.rb: $SUMS_BASE/v0.2.0.tar.gz, sha256 ${sha:0:12}, pushed to origin main"* ]]
  local f
  for f in Formula/acme-core.rb Formula/acme.rb; do
    tap_remote show "main:$f" | grep -qx "  url \"$SUMS_BASE/v0.2.0.tar.gz\""
    tap_remote show "main:$f" | grep -qx "  sha256 \"$sha\""
    tap_remote show "main:$f" | grep -qx '  version "0.2.0"'
  done
  [ "$(git -C "$TAP" rev-list --count "$TAP_HEAD"..main)" = 1 ]
  [ "$(git -C "$TAP" log -1 --format=%s)" = "release acme 0.2.0: Formula/acme-core.rb, Formula/acme.rb" ]
  [ "$(git -C "$TAP" diff --name-only "$TAP_HEAD" main | sort | tr '\n' ' ')" = "Formula/acme-core.rb Formula/acme.rb " ]
}

@test "file: a list with a formula the tap does not have stops the step before any is written" {
  sed -i.bak 's|file: Formula/acme.rb,|file: [Formula/acme.rb, Formula/nope.rb],|' "$HOME/mine/releases/acme/release.yml"
  git -C "$HOME/mine" commit -qam "a missing formula"
  git -C "$HOME/mine" push -q origin main
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"core"*"failed"*"formula: Formula/nope.rb: no such file in acme/homebrew-tap"* ]]
  [ "$(git -C "$TAP" rev-parse HEAD)" = "$TAP_HEAD" ]
  [ -z "$(git -C "$TAP" status --porcelain)" ]
}
