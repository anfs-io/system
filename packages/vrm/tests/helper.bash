# Shared setup for vrm's tests.
#
# rsm's helper first (which loads dsm's): a temp HOME with every XDG directory in it, this
# checkout's anfs, dsm and rsm, the stubs of anfs and wsm (they print what the test registered),
# the sources mine (the test's) and core (this checkout: its reports/ definitions). Then vrm,
# linked as ppm links it, and a release of three parts, each a repo with a bare remote in the
# test's temp directory: nothing here reaches a real remote.
#
#   acme space, store prefix acme: events (~/spaces/acme/events), runtime (~/spaces/acme/runtime,
#   publishes acmed), core (~/mine, a source: releases/acme/release.yml, packages/app, the pin
#   packages/acmed/pins.yml); each tagged v0.1.0 before the window and pushed; in the window
#   (15 Dec 2026 00:00 to 06:00 +08) a commit in each, an item done that they name.

load "${BATS_TEST_DIRNAME}/../../rsm/tests/helper.bash"

vrm_setup() {
  rsm_setup
  VPKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
  # rsm's helper links rsm from the package the test is in: rsm's own, instead
  local rpkg
  rpkg=$(cd -P "$VPKG/../rsm" && pwd -P)
  ln -sfn "$rpkg/home/.local/bin/rsm" "$HOME/.local/bin/rsm"
  ln -sfn "$rpkg/home/.local/lib/rsm" "$HOME/.local/lib/rsm"
  ln -sfn "$rpkg/home/.config/rsm/rsm.env" "$HOME/.config/rsm/rsm.env"
  ANFS_PKG=$(cd -P "$VPKG/../anfs" && pwd -P)
  ln -s "$VPKG/home/.local/bin/vrm" "$HOME/.local/bin/vrm"
  ln -s "$VPKG/home/.local/lib/vrm" "$HOME/.local/lib/vrm"
  mkdir -p "$HOME/.config/vrm" "$HOME/.local/lib/anfs.d"
  ln -s "$VPKG/home/.config/vrm/vrm.env" "$HOME/.config/vrm/vrm.env"
  # the hook pieces, as the packages link them
  ln -s "$VPKG/home/.local/lib/anfs.d/vrm" "$HOME/.local/lib/anfs.d/vrm"
  ln -s "$ANFS_PKG/home/.local/lib/anfs.d/anfs" "$HOME/.local/lib/anfs.d/anfs"
  unset "${!VRM_@}"
  export VRM_NOW="$RSM_NOW"
  export PATH="$BATS_TEST_TMPDIR/bin:$HOME/.local/bin:$PATH"
  VRM="$HOME/.local/bin/vrm"
  REMOTES="$BATS_TEST_TMPDIR/remotes"
  RUNNER="$ANFS_PKG/home/.local/lib/anfs/git-hooks"
}

vrm() { "$VRM" "$@"; }

# A bare remote acme/<name> for the repo at ~/<path>, pushed (main)
remote() {
  local path="$1" name="$2"
  git init -q --bare -b main "$REMOTES/acme/$name.git"
  git -C "$HOME/$path" remote add origin "$REMOTES/acme/$name.git"
  git -C "$HOME/$path" push -q origin main
}

# The remote's version of <file> in acme/<name> at <ref>
in_remote() { git --git-dir="$REMOTES/acme/$1.git" show "$2:$3"; }

SUM_A=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
SUM_B=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb

# The release, its parts and their remotes, the store and the window's work (see the top)
acme_release() {
  space acme acme 'id: acmespace1\n'
  code_repo acme events
  code_repo acme runtime
  # core: the source mine, a part (acme/core) holding the release definition
  git init -q -b main "$HOME/mine"
  commit_at mine -7200 "start" \
    releases/acme/release.yml "# acme's release\nversion: 0.2.0-dev.1\nparts:\n  - {name: events, repo: acme/events}\n  - {name: runtime, repo: acme/runtime, publishes: acmed}\n  - {name: core, repo: acme/core, pins: [packages/acmed/pins.yml]}\nnotes: {report: release-notes, publish: docs/releases/}\n${1:-}" \
    packages/app/package.yml 'version: 0.2.0-dev.1\ndescription: "the app"\n' \
    packages/acmed/package.yml 'version: 0.2.0-dev.1\ndescription: "acmed, pinned"\n' \
    packages/acmed/pins.yml "acmed:\n  repo: acme/runtime\n  version: v0.1.0\n  asset: acmed-{version}-{os}-{arch}.tar.gz\n  bin: acmed\n  sha256:\n    darwin-arm64: $SUM_A\n    linux-amd64: $SUM_B\n" \
    README.md 'core\n'
  wsm_repo acme/core mine code acme
  local r
  for r in spaces/acme/events spaces/acme/runtime mine; do
    GIT_COMMITTER_DATE="@$(( T0 - 7000 )) +0800" git -C "$HOME/$r" tag -a v0.1.0 -m "acme 0.1.0"
  done
  remote spaces/acme/events events
  remote spaces/acme/runtime runtime
  remote mine core
  git -C "$HOME/spaces/acme/events" push -q origin v0.1.0
  git -C "$HOME/spaces/acme/runtime" push -q origin v0.1.0
  git -C "$HOME/mine" push -q origin v0.1.0
  # the window's work: an item done, a commit in each part naming it
  local s=spaces/acme/docs
  commit_at "$s" -3600 "items" \
    units/core.md '---\ntype: unit\nid: core\nobjective: the core\nstate: active\n---\n\n# core\n' \
    items/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan ready 'unit: core\n')"
  commit_at spaces/acme/events 1800 "$(printf 'spec: the api event\n\nDsm-Item: acme-d0n1')" SPEC.md 'the api\n'
  commit_at spaces/acme/runtime 3600 "$(printf 'runtime: the api\n\nDsm-Item: acme-d0n1')" main.go 'package main\n' docs/api.md '# API\n'
  commit_at mine 5400 "$(printf 'app: the api\n\nDsm-Item: acme-d0n1')" packages/app/api.sh 'api\n' packages/app/README.md '# app\n'
  commit_at "$s" 7200 "$(printf 'acme-d0n1: done\n\nDsm-Item: acme-d0n1')" \
    items/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan done 'unit: core\n')"
  rm -f "$HOME/.cache/dsm/stores.tsv"
  cd "$HOME/spaces/acme/docs" || return 1
}

# The artifacts command (VRM_ARTIFACTS): fails while ~/../artifacts-fail exists; else the sums of
# acmed's assets for the tag, as a release's SHA256SUMS has them. Its environment is kept.
artifacts_stub() {
  cat > "$BATS_TEST_TMPDIR/bin/artifacts" <<'STUB'
#!/usr/bin/env bash
env | grep '^VRM_' | sort > "$BATS_TEST_TMPDIR/artifacts-env"
if [[ -e "$BATS_TEST_TMPDIR/artifacts-fail" ]]; then echo "the build of $VRM_TAG is not done" >&2; exit 3; fi
for p in darwin-arm64 darwin-amd64 linux-amd64 linux-arm64; do
  printf '%s  acmed-%s-%s.tar.gz\n' "$(printf '%s' "$p" | shasum -a 256 | cut -c1-64)" "$VRM_TAG" "$p"
done
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/artifacts"
  export BATS_TEST_TMPDIR VRM_ARTIFACTS="$BATS_TEST_TMPDIR/bin/artifacts"
}

# The sha256 the stub prints for platform <p>
stub_sum() { printf '%s' "$1" | shasum -a 256 | cut -c1-64; }
