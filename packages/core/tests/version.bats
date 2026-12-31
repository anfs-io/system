#!/usr/bin/env bats
# lib/anfs/version.sh: semver order, a pre-release below its release (0.51.0-dev.3 < 0.51.0), which
# sort -V gets wrong. ppm list's outdated reads it (ppm/tests/list.bats).
# Run: bats packages/core/tests/version.bats

load not

setup() {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/version.sh"
}

# cmp <a> <b> <want>
cmp() {
  local got
  got=$(anfs_version_cmp "$1" "$2")
  [ "$got" = "$3" ] || { echo "anfs_version_cmp $1 $2: $got, want $3" >&2; return 1; }
  # and the other way round
  got=$(anfs_version_cmp "$2" "$1")
  [ "$got" = "$(( -$3 ))" ] || { echo "anfs_version_cmp $2 $1: $got, want $(( -$3 ))" >&2; return 1; }
}

@test "a pre-release is below its release and above the release before" {
  cmp 0.51.0-dev.3 0.51.0 -1
  cmp 0.50.0 0.51.0-dev.1 -1
  cmp 0.50.0 0.50.0-dev.9 1
}

@test "pre-release numbers compare as numbers: dev.2 < dev.10" {
  cmp 0.51.0-dev.2 0.51.0-dev.10 -1
  cmp 0.51.0-dev.10 0.51.0-dev.10 0
}

@test "the release part compares number by number: 0.9.0 < 0.10.0 < 0.49.0 < 0.50.0" {
  cmp 0.9.0 0.10.0 -1
  cmp 0.49.0 0.50.0 -1
  cmp 1.0.0 0.99.99 1
  cmp 1.2 1.2.0 0
}

@test "semver.org's example order: alpha < alpha.1 < alpha.beta < beta < beta.2 < beta.11 < rc.1 < release" {
  local order=(1.0.0-alpha 1.0.0-alpha.1 1.0.0-alpha.beta 1.0.0-beta 1.0.0-beta.2 1.0.0-beta.11 1.0.0-rc.1 1.0.0)
  local i
  for (( i = 0; i + 1 < ${#order[@]}; i++ )); do cmp "${order[i]}" "${order[i+1]}" -1; done
}

@test "a leading v and build metadata are ignored" {
  cmp v0.50.0 0.50.0 0
  cmp 0.50.0+abc 0.50.0 0
  cmp v0.6.1 v0.50.0 -1
}

@test "anfs_version_newer: true only when the first is above" {
  anfs_version_newer 0.51.0 0.51.0-dev.3
  not anfs_version_newer 0.51.0-dev.3 0.51.0
  not anfs_version_newer 0.50.0 0.50.0
}

@test "anfs's version is core's distro/lib/anfs/VERSION, in step with its release resource; a checkout's anfs --version reads it" {
  local repo v
  repo=$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)
  IFS= read -r v < "$repo/distro/lib/anfs/VERSION"
  [ "$v" = "$(yq -r .version "$repo/releases/anfs/release.yml")" ]
  [ "$(yq -r '.parts[] | select(.name == "core") | .version_file' "$repo/releases/anfs/release.yml")" = distro/lib/anfs/VERSION ]
  run env -u ANFS_LIB "$repo/distro/bin/anfs" --version
  [ "$status" -eq 0 ]
  # a checkout's: its commit too (anfs setup --dev, install.sh --dev; anfs-qu6ti)
  [[ "$output" == "anfs $v (dev, "*" at $(git -C "$repo" rev-parse --short HEAD))" ]] || { echo "$output"; false; }
}

@test "anfs_dev_describe: a checkout says its branch and commit, a detached one its commit; a keg's prefix is no checkout" {
  local d="$BATS_TEST_TMPDIR/co"
  git init -q -b main "$d"
  git -C "$d" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
  anfs_dev_describe "$d"
  [ "$REPLY" = "dev, on main at $(git -C "$d" rev-parse --short HEAD)" ]
  git -C "$d" checkout -q --detach
  anfs_dev_describe "$d"
  [ "$REPLY" = "dev, at $(git -C "$d" rev-parse --short HEAD)" ]
  mkdir -p "$BATS_TEST_TMPDIR/keg/lib/anfs"
  not anfs_dev_describe "$BATS_TEST_TMPDIR/keg"
  [ -z "$REPLY" ]
}

@test "anfs_installed_version: <prefix>/lib/anfs/VERSION, the same in a checkout's distro/ as in a keg; a release resource alone is no version" {
  local p="$BATS_TEST_TMPDIR/distro"
  mkdir -p "$p/lib/anfs" "$BATS_TEST_TMPDIR/releases/anfs"
  echo 'version: 0.51.0-dev.4' > "$BATS_TEST_TMPDIR/releases/anfs/release.yml"
  anfs_installed_version "$p"
  [ -z "$REPLY" ]
  echo 0.51.0-dev.5 > "$p/lib/anfs/VERSION"
  anfs_installed_version "$p"
  [ "$REPLY" = 0.51.0-dev.5 ]
}
