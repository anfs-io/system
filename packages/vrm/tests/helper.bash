# Shared setup for vrm's tests.
#
# dsm's facts helper first (which loads dsm's): a temp HOME with every XDG directory in it, this
# checkout's anfs, dsm, wim and quire, the stubs of anfs and wsm (they print what the test
# registered), the sources mine (the test's) and core (this checkout). Then vrm,
# linked as ppm links it, and a release of three parts, each a repo with a bare remote in the
# test's temp directory: nothing here reaches a real remote.
#
#   acme space, store prefix acme: events (~/spaces/acme/events), runtime (~/spaces/acme/runtime,
#   releases acmed (releases_to:): its sums at SUMS_URL, else the {web} template), core (~/mine, a source:
#   releases/acme/release.yml, packages/app, the pin packages/acmed/pins.yml); each tagged v0.1.0
#   before the window and pushed; in the window (15 Dec 2026 00:00 to 06:00 +08) a commit in
#   each, an item done that they name.
#   With TAP_URL set (acme_tap): core's part has a formula, Formula/acme.rb in acme/homebrew-tap
#   (~/spaces/acme/homebrew-tap, a repo of the space, with a bare remote), its url TAP_URL.
#   Each part's repo has core.hooksPath at HOOKS_STUB, a runner with no hooks in it (vrm gate).

load "${BATS_TEST_DIRNAME}/../../dsm/tests/facts-helper.bash"

# The release notes' report whose window ends at <HH:MM> of 15 Dec 2026 (+08), its path; none: ""
notes_at() {
  (cd "$HOME/spaces/acme/docs" && dsm document list --kind report --front-matter --json 2>/dev/null) |
    jq -r --arg e "2026-12-15T$1:00+08:00" 'map(select(.fields.window_to_at == $e)) | last | .file // empty'
}

# The release notes of the release under way, as the person writes them before the gate (the
# release-notes skill): dsm fact list of the cut's window and the parts' repos, the draft (its
# report front matter, heading, a body, the appendix), dsm document create --kind report, committed
notes_write() {
  local st="$XDG_STATE_HOME/anfs/tools/vrm/acme/current.json" d="$BATS_TEST_TMPDIR/notes"
  mkdir -p "$d"
  (cd "$HOME/spaces/acme/docs" &&
    dsm fact list --entry release-notes --definition anfs/release-notes --title "Release notes" \
      --since "$(jq -r .cut.from.at "$st")" --until "$(jq -r .cut.to.at "$st")" \
      --repos "$HOME/spaces/acme/events,$HOME/spaces/acme/runtime,$HOME/mine" --json > "$d/facts.json") || return 1
  { echo ---; jq '.report' "$d/facts.json" | yq -p json -o yaml -P; echo ---; echo
    jq -r '.heading' "$d/facts.json"; echo; printf '## New\n\n- The API (acme-d0n1).\n\n'; jq -r '.appendix' "$d/facts.json"; } > "$d/draft.md"
  (cd "$HOME/spaces/acme/docs" && dsm document create --kind report --from "$d/draft.md" --commit --json >/dev/null)
}

vrm_setup() {
  facts_setup
  VPKG=$(cd -P "$BATS_TEST_DIRNAME/.." && pwd -P)
  ln -s "$VPKG/home/.local/bin/vrm" "$HOME/.local/bin/vrm"
  ln -s "$VPKG/home/.local/lib/anfs/tools/vrm" "$HOME/.local/lib/anfs/tools/vrm"
  mkdir -p "$HOME/.config/anfs/tools/vrm"
  ln -s "$VPKG/home/.config/anfs/tools/vrm/vrm.env" "$HOME/.config/anfs/tools/vrm/vrm.env"
  unset "${!ANFS_VRM_@}"
  export _VRM_NOW="$_DSM_NOW"
  export PATH="$BATS_TEST_TMPDIR/bin:$HOME/.local/bin:$PATH"
  VRM="$HOME/.local/bin/vrm"
  REMOTES="$BATS_TEST_TMPDIR/remotes"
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
  local sums="${SUMS_URL:-}" formula=""
  [[ -n "$sums" ]] || sums='{web}/releases/download/{tag}/SHA256SUMS'
  [[ -z "${TAP_URL:-}" ]] || formula=", formula: {repo: acme/homebrew-tap, file: Formula/acme.rb, url: \"$TAP_URL\"}"
  space acme acme 'id: acmespace1\n'
  code_repo acme events
  code_repo acme runtime
  [[ -z "${TAP_URL:-}" ]] || acme_tap
  # core: the source mine, a part (acme/core) holding the release resource
  git init -q -b main "$HOME/mine"
  commit_at mine -7200 "start" \
    releases/acme/release.yml "# acme's release\nversion: 0.2.0-dev.1\nparts:\n  - {name: events, repo: acme/events}\n  - {name: runtime, repo: acme/runtime, releases_to: {sums: \"$sums\"}}\n  - {name: core, repo: acme/core, pins: [packages/acmed/pins.yml]$formula}\nnotes: {report: release-notes, publish: docs/releases/, items: all}\n${1:-}" \
    packages/app/package.yml 'version: 0.2.0-dev.1\ndescription: "the app"\n' \
    packages/acmed/package.yml 'version: 0.2.0-dev.1\ndescription: "acmed, pinned"\n' \
    packages/acmed/pins.yml "acmed:\n  repo: acme/runtime\n  version: v0.1.0\n  asset: acmed-{version}-{os}-{arch}.tar.gz\n  bin: acmed\n  sha256:\n    darwin-arm64: $SUM_A\n    linux-amd64: $SUM_B\n" \
    README.md 'core\n'
  # a test's own files in core's first commit (ACME_START: a function run in ~/mine, then the
  # commit amended at its own date, so they are before the window)
  if [[ -n "${ACME_START:-}" ]]; then
    (cd "$HOME/mine" && "$ACME_START") && git -C "$HOME/mine" add -A &&
      GIT_AUTHOR_DATE="@$(( T0 - 7200 )) +0800" GIT_COMMITTER_DATE="@$(( T0 - 7200 )) +0800" git -C "$HOME/mine" commit -q --amend --no-edit
  fi
  wsm_repo acme/core mine acme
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
    records/core.md '---\ntype: unit\nid: core\nobjective: the core\nstate: active\n---\n\n# core\n' \
    records/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan ready 'unit_id: core\n')"
  commit_at spaces/acme/events 1800 "$(printf 'spec: the api event\n\nDsm-Item: acme-d0n1')" SPEC.md 'the api\n'
  commit_at spaces/acme/runtime 3600 "$(printf 'runtime: the api\n\nDsm-Item: acme-d0n1')" main.go 'package main\n' docs/api.md '# API\n'
  commit_at mine 5400 "$(printf 'app: the api\n\nDsm-Item: acme-d0n1')" packages/app/api.sh 'api\n' packages/app/README.md '# app\n'
  commit_at "$s" 7200 "$(printf 'acme-d0n1: done\n\nDsm-Item: acme-d0n1')" \
    records/acme-d0n1-the-api.md "$(item acme-d0n1 'The API' plan done 'unit_id: core\n')"
  # each part's repo wired to a runner, as vrm gate wants (its run, and no hook in it: git runs none)
  HOOKS_STUB="$BATS_TEST_TMPDIR/git-hooks"
  mkdir -p "$HOOKS_STUB"; printf '#!/bin/sh\nexit 0\n' > "$HOOKS_STUB/run"; chmod +x "$HOOKS_STUB/run"
  for r in spaces/acme/events spaces/acme/runtime mine; do git -C "$HOME/$r" config core.hooksPath "$HOOKS_STUB"; done
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
  cd "$HOME/spaces/acme/docs" || return 1
}

# The tap: ~/spaces/acme/homebrew-tap, Formula/acme.rb (a version line, a bottle block whose
# sha256 lines are not the formula's), pushed to its bare remote acme/homebrew-tap
FORMULA_OLD_SHA=0000000000000000000000000000000000000000000000000000000000000000
acme_tap() {
  local d=spaces/acme/homebrew-tap
  git init -q -b main "$HOME/$d"
  commit_at "$d" -7200 "acme" Formula/acme.rb "class Acme < Formula\n  desc \"acme\"\n  url \"https://example.invalid/acme/archive/refs/tags/v0.1.0.tar.gz\"\n  version \"0.1.0\"\n  sha256 \"$FORMULA_OLD_SHA\"\n\n  bottle do\n    sha256 cellar: :any, arm64_sequoia: \"$SUM_A\"\n  end\n\n  def install\n    bin.install \"acme\"\n  end\nend\n"
  wsm_repo acme/homebrew-tap "$d" acme
  remote "$d" homebrew-tap
}

# core's tag tarball for <tag> on the server, as a forge serves it ($BATS_TEST_TMPDIR/www/<tag>.tar.gz:
# git archive of the tag, prefix acme-<version>/); its sha256 into REPLY
publish_tarball() {
  local tag="$1" out="$BATS_TEST_TMPDIR/www/$1.tar.gz"
  mkdir -p "$BATS_TEST_TMPDIR/www"
  git -C "$HOME/mine" archive --format=tar.gz --prefix="acme-${tag#v}/" -o "$out.part" "$tag" && mv "$out.part" "$out"
  REPLY=$(shasum -a 256 "$out" | cut -c1-64)
}

# A plain HTTP server on a loopback port, serving $BATS_TEST_TMPDIR/www: SUMS_URL is where
# runtime's sums appear ({tag} in it), SUMS_PID the server (teardown stops it)
sums_server() {
  local i port=""
  command -v python3 >/dev/null 2>&1 || skip "no python3: the sums server"
  mkdir -p "$BATS_TEST_TMPDIR/www"
  python3 -u -m http.server 0 --bind 127.0.0.1 --directory "$BATS_TEST_TMPDIR/www" \
    > "$BATS_TEST_TMPDIR/http.log" 2>&1 </dev/null 3>&- &
  SUMS_PID=$!
  for i in $(seq 1 50); do
    port=$(sed -n 's/^Serving HTTP on [^ ]* port \([0-9]*\).*/\1/p' "$BATS_TEST_TMPDIR/http.log")
    [[ -z "$port" ]] || break
    sleep 0.1
  done
  [[ -n "$port" ]] || { cat "$BATS_TEST_TMPDIR/http.log" >&2; return 1; }
  export SUMS_URL="http://127.0.0.1:$port/{tag}/SHA256SUMS" SUMS_BASE="http://127.0.0.1:$port"
}

sums_server_stop() { [[ -z "${SUMS_PID:-}" ]] || kill "$SUMS_PID" 2>/dev/null || true; }

# The sha256 a platform's acmed asset has here (made up: the platform's own sum)
stub_sum() { printf '%s' "$1" | shasum -a 256 | cut -c1-64; }

# Publish runtime's SHA256SUMS for <tag> on the server, as a release has them, after <delay>
# seconds (in the background; 0: now)
publish_sums() {
  local tag="$1" delay="${2:-0}" d="$BATS_TEST_TMPDIR/www/$1"
  (
    sleep "$delay"
    mkdir -p "$d"
    for p in darwin-arm64 darwin-amd64 linux-amd64 linux-arm64; do
      printf '%s  acmed-%s-%s.tar.gz\n' "$(stub_sum "$p")" "$tag" "$p"
    done > "$d/SHA256SUMS.part" && mv "$d/SHA256SUMS.part" "$d/SHA256SUMS"
  ) </dev/null >/dev/null 2>&1 3>&- &
}

# relrec <name>: a release's record in the current directory's store, records/<id>-<name> (FORMAT.md 1)
relrec() { local f; for f in records/*-"$1"; do [ -e "$f" ] && { printf '%s' "$f"; return 0; }; done; return 1; }
