#!/usr/bin/env bats
# vrm: a part with versions: own (anfs-lje1i, anfs's extensions from 0.52.0): tagged with the
# release in its order, even when unchanged, and pushed; its resources keep their own versions
# (no versions step). acme's release with a fourth part, plugins, before core.
# Run: bats packages/vrm/tests/own.bats </dev/null

load helper
setup() { vrm_setup; sums_server; acme_release; export ANFS_VRM_WAIT_TIMEOUT=5 ANFS_VRM_WAIT_INTERVAL=1; }
teardown() { sums_server_stop; }

# plugins: a repo of the space with a package at its own version, a bare remote, tagged v0.1.0
# before the window; the part named in core's resource before core, with <fields>
acme_plugins() {
  local d=spaces/acme/plugins
  git init -q -b main "$HOME/$d"
  commit_at "$d" -7200 "start" packages/hook/package.yml 'version: 1.4.0\ndescription: "a plugin"\n'
  wsm_repo acme/plugins "$d" acme
  GIT_COMMITTER_DATE="@$(( T0 - 7000 )) +0800" git -C "$HOME/$d" tag -a v0.1.0 -m "acme 0.1.0"
  remote "$d" plugins
  git -C "$HOME/$d" push -q origin v0.1.0
  git -C "$HOME/$d" config core.hooksPath "$HOOKS_STUB"
  sed -i.bak "s|^  - {name: core,|  - {name: plugins, repo: acme/plugins${1:+, $1}}\n  - {name: core,|" "$HOME/mine/releases/acme/release.yml"
  rm -f "$HOME"/mine/releases/acme/*.bak
  git -C "$HOME/mine" commit -q -am "acme: plugins" && git -C "$HOME/mine" push -q origin main
  rm -f "$HOME/.cache/anfs/tools/dsm/stores.tsv"
}

@test "versions: own: cut -n shows its window, ci, tag and push, no versions; freeze tags it unchanged, its package's version kept" {
  acme_plugins "versions: own"
  run vrm release definition show acme
  [[ "$output" == *"plugins acme/plugins versions own"* ]] || { echo "$output"; false; }
  run vrm cut acme -n --version 0.2.0
  [ "$status" -eq 0 ]
  [[ "$output" == *"plugins"*"window"*"0 commits"* ]] || { echo "$output"; false; }
  [[ "$output" == *"plugins"*"would check"*"ci:"* ]]
  [[ "$output" == *"plugins"*"would tag"*"v0.2.0 on main"* ]]
  [[ "$output" == *"plugins"*"would push"*"main and the tag to origin"* ]]
  [[ "$(grep plugins <<< "$output")" != *"would set"* ]]
  [[ "$output" == *"core"*"would set"*"versions:"* ]]
  publish_sums v0.2.0
  vrm cut acme
  vrm gate acme
  run vrm freeze acme
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"frozen, 4 parts tagged v0.2.0"* ]]
  [ "$(git --git-dir="$REMOTES/acme/plugins.git" rev-parse v0.2.0^{commit})" = "$(git -C $HOME/spaces/acme/plugins rev-parse v0.1.0^{commit})" ]
  [ "$(in_remote plugins v0.2.0 packages/hook/package.yml | sed -n 's/^version: //p')" = 1.4.0 ]
  [ "$(git -C $HOME/spaces/acme/plugins log -1 --format=%s)" = start ]
  run vrm status acme --json
  [ "$(jq -r 'map(select(.part == "plugins") | .step) | join(" ")' <<< "$output")" = "ci tag push" ]
  # its tag comes before core's: the tap's formula and the notes (core's) come last
  [ "$(jq -r 'map(select(.step == "tag") | .part) | join(" ")' <<< "$output")" = "events runtime plugins core" ]
}

@test "versions: is release or own; own with a version_file is refused" {
  acme_plugins "versions: frozen"
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"a part's versions: is release"*"or own"* ]]
  sed -i.bak 's|versions: frozen|versions: own, version_file: VERSION|' $HOME/mine/releases/acme/release.yml
  run vrm release definition show acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"a part with versions: own has no version_file:"* ]]
}
