#!/usr/bin/env bats
# lib/ppm/installed.sh: what is installed, asked in-process by core's libraries and the hooks
# (anfs-y7xwg): the records read only here. Trackers are made by hand in a temp state directory;
# no ppm runs.
# Run: bats packages/ppm/tests/installed.bats

load ../../core/tests/not

bats_require_minimum_version 1.5.0

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib" && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_STATE_HOME="$T/state"
  unset ANFS_PPM_STATE_HOME ANFS_PPM_CACHE_HOME ANFS_PACKAGE_ROOT
  mkdir -p "$HOME"
  INST="$XDG_STATE_HOME/anfs/tools/ppm/installed"
  source "$LIB/anfs/record.sh" 2>/dev/null || true
  source "$LIB/ppm/installed.sh"
}

# tracker <org/pkg> [version] [file...]: an installed package's record
tracker() {
  local q="$1" v="${2:-0.1.0}"
  shift 2 || shift $#
  mkdir -p "$INST/${q%/*}"
  { echo "version: $v"; echo 'by: ["manual"]'
    if (( $# )); then echo 'files:'; printf '  - "%s"\n' "$@"; fi; } > "$INST/$q.yml"
}

@test "installed, list, names: by organisation then name; a bare name across organisations" {
  run ppm_installed anfs/git
  [ "$status" -eq 1 ]
  ppm_installed_names; [ -z "$REPLY" ]
  tracker anfs/git; tracker me/git; tracker anfs/tmux
  echo 'x: y' > "$INST/claims.yml"
  ppm_installed anfs/git
  not ppm_installed anfs/acme-agent
  not ppm_installed anfs
  not ppm_installed ../ppm/installed/anfs/git
  run ppm_installed_list
  [ "$output" = $'anfs/git\nanfs/tmux\nme/git' ]
  run ppm_installed_list git
  [ "$output" = $'anfs/git\nme/git' ]
  ppm_installed_names; [ "$REPLY" = "anfs/git anfs/tmux me/git" ]
  ppm_installed_names '*'; [ -z "$REPLY" ]
}

@test "version: the record's, ? without one; false when not installed" {
  tracker anfs/git 1.2.3
  mkdir -p "$INST/anfs"; echo 'by: [manual]' > "$INST/anfs/bare.yml"
  ppm_installed_version anfs/git; [ "$REPLY" = 1.2.3 ]
  ppm_installed_version anfs/bare; [ "$REPLY" = "?" ]
  not ppm_installed_version anfs/none
  [ -z "$REPLY" ]
}

@test "newer: an install, an upgrade (a record replaced) and a remove since the file; nothing installed is never newer" {
  not ppm_installed_newer "$T/cache"
  tracker anfs/git
  ppm_installed_newer "$T/cache"
  touch -t 203001010000 "$T/cache"
  not ppm_installed_newer "$T/cache"
  touch -t 202001010000 "$T/cache"
  ppm_installed_newer "$T/cache"
  # a record replaced (ppm writes atomically: a new file in its folder)
  touch -t 202001010000 "$INST" "$INST/anfs" "$INST/anfs/git.yml" "$T/cache"
  touch -t 202101010000 "$T/cache"
  not ppm_installed_newer "$T/cache"
  printf 'version: 0.2.0\n' > "$INST/anfs/.git.yml.tmp" && mv "$INST/anfs/.git.yml.tmp" "$INST/anfs/git.yml"
  ppm_installed_newer "$T/cache"
  # a record changed in place, as ppm never writes one: its folder's time is not touched
  touch -t 202201010000 "$T/cache"; touch -t 202001010000 "$INST" "$INST/anfs" "$INST/anfs/git.yml"
  touch "$INST/anfs/git.yml"
  not ppm_installed_newer "$T/cache"
  ppm_installed_watch; [ "$REPLY" = "$INST" ]
}

@test "bins: each command a package linked into .local/bin, and only those" {
  tracker anfs/dsm 0.1.0 .local/bin/dsm .local/lib/anfs/tools/dsm .local/bin/dsm-x/nested
  tracker anfs/git 0.1.0 .config/git/config
  tracker me/tool 0.1.0 .local/bin/tool
  run ppm_installed_bins
  [ "$output" = $'dsm\tanfs/dsm\ntool\tme/tool' ] || [ "$output" = $'tool\tme/tool\ndsm\tanfs/dsm' ]
}

@test "manifests: each installed package's package.yml through its first link; none without a link" {
  mkdir -p "$T/src/packages/dsm/home/.local/bin" "$HOME/.local/bin"
  echo 'version: 0.1.0' > "$T/src/packages/dsm/package.yml"
  touch "$T/src/packages/dsm/home/.local/bin/dsm"
  ln -s "$T/src/packages/dsm/home/.local/bin/dsm" "$HOME/.local/bin/dsm"
  tracker anfs/dsm 0.1.0 .local/bin/dsm
  tracker anfs/meta 0.1.0
  run ppm_installed_manifests
  [ "$output" = "$(cd -P "$T/src/packages/dsm" && pwd)/package.yml" ]
  # under another root, the root's links
  export ANFS_PACKAGE_ROOT="$T/root"
  INST="$T/root/.local/state/anfs/tools/ppm/installed"
  mkdir -p "$T/root/.local/bin"
  ln -s "$T/src/packages/dsm/home/.local/bin/dsm" "$T/root/.local/bin/dsm"
  tracker anfs/dsm 0.1.0 .local/bin/dsm
  run ppm_installed_manifests
  [ "$output" = "$(cd -P "$T/src/packages/dsm" && pwd)/package.yml" ]
}

@test "meta: each installed package declaring meta.<key>, its value as JSON, its organisation's source's" {
  # the resolver, as the caller has it loaded: two organisations' sources
  anfs_sources() { _ANFS_SRC_KIND=packages; }
  anfs_find() {
    local d="$T/src/${2%%/*}/packages/${2#*/}"
    [[ -d "$d" ]] && printf '%s\t%s\t%s\n' "${2%%/*}" "${2#*/}" "$d"
    return 0
  }
  mkdir -p "$T/src/anfs/packages/acme-agent" "$T/src/me/packages/acme-agent" "$T/src/anfs/packages/git" "$T/src/anfs/packages/bad"
  echo 'meta: {skills: {user: [a, b]}, agent: acme-agent}' > "$T/src/anfs/packages/acme-agent/package.yml"
  echo 'meta: {agent: [acme-agent, acme-agent2]}' > "$T/src/me/packages/acme-agent/package.yml"
  echo 'version: 0.1.0' > "$T/src/anfs/packages/git/package.yml"
  printf 'meta: {agent: [\n' > "$T/src/anfs/packages/bad/package.yml"
  tracker anfs/acme-agent; tracker me/acme-agent; tracker anfs/git; tracker anfs/bad; tracker anfs/gone
  run --separate-stderr ppm_installed_meta agent
  [ "$status" -eq 0 ]
  [ "$output" = $'anfs/acme-agent\t"acme-agent"\nme/acme-agent\t["acme-agent","acme-agent2"]' ]
  [ "$stderr" = "ppm: anfs/bad: its package.yml does not read (yq): skipped" ]
  run --separate-stderr ppm_installed_meta skills.user
  [ "$output" = $'anfs/acme-agent\t["a","b"]' ]
  run ppm_installed_meta 'bad key'
  [ "$status" -eq 64 ]
  # no resolver loaded: nothing
  unset -f anfs_sources
  run ppm_installed_meta agent
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "claims_rename: every record's claim, the count; the others kept" {
  declare -F anfs_record_write >/dev/null || anfs_record_write() { printf '%s' "$2" > "$1"; }
  tracker anfs/git; tracker anfs/tmux
  printf 'version: 0.1.0\nby: ["stack:anfs/agents", "manual"]\n' > "$INST/anfs/git.yml"
  ppm_claims_rename stack:anfs/agents stack:anfs/bus
  [ "$REPLY" = 1 ]
  grep -q 'stack:anfs/bus' "$INST/anfs/git.yml"
  not grep -q 'stack:anfs/agents' "$INST/anfs/git.yml"
  grep -q manual "$INST/anfs/git.yml"
}

@test "homes: under another root the root's records; the home's otherwise, and a set one kept" {
  ppm_homes; [ -z "${ANFS_PPM_STATE_HOME:-}" ]
  ANFS_PACKAGE_ROOT="$T/root" ppm_homes
  [ "$ANFS_PPM_STATE_HOME" = "$T/root/.local/state/anfs/tools/ppm" ] && [ "$ANFS_PPM_CACHE_HOME" = "$T/root/.cache/anfs/tools/ppm" ]
  ANFS_PPM_STATE_HOME="$T/mine" ANFS_PACKAGE_ROOT="$T/root2"
  ppm_homes; [ "$ANFS_PPM_STATE_HOME" = "$T/mine" ]
  # the readers follow it with nothing set: the root's records
  unset ANFS_PPM_STATE_HOME
  INST="$T/root2/.local/state/anfs/tools/ppm/installed"
  tracker anfs/git
  ppm_installed anfs/git
}

@test "depends: a package's depends:, one a line; nothing without a package.yml" {
  mkdir -p "$T/p"
  printf 'version: 0.1.0\ndepends: [git, anfs/tmux]\n' > "$T/p/package.yml"
  run ppm_depends "$T/p"
  [ "$output" = $'git\nanfs/tmux' ]
  run ppm_depends "$T/none"
  [ "$status" -eq 0 ] && [ -z "$output" ]
}

@test "lock: ppm's run lock, held then let go" {
  source "$LIB/anfs/files.sh"
  source "$LIB/anfs/record.sh"
  ppm_lock
  [ -d "$XDG_STATE_HOME/anfs/tools/ppm/run.lock" ]
  ppm_unlock
  not test -d "$XDG_STATE_HOME/anfs/tools/ppm/run.lock"
}
