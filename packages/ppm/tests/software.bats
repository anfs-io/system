#!/usr/bin/env bats
# ppm software list (lib/ppm/software.sh): the software the installed packages bring in, one row
# each, by kind (brew, cask, mise, hook, system), with its status, versions, the packages that
# declare it and whether ppm installed it. ppm's libs and anfs's are sourced from this clone, with
# $HOME, every XDG dir, the sources and the state in the temp dir. brew, mise, apt and dpkg-query
# are stubs that log ($LOG) and answer from files ($STATE); the list asks only read-only questions.
# Run: timeout 300 bats packages/ppm/tests/software.bats </dev/null

load ../../anfs/tests/not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
unset ANFS_VERBOSE ANFS_QUIET ANFS_RUN_LOG HOMEBREW_NO_AUTO_UPDATE ANFS_JSON ANFS_TABLE

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  local anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  PPM_BIN="$BATS_TEST_DIRNAME/../../../distro/bin/ppm"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_SOURCES_HOME="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/organizations.yml"
  GITSRC_DEFAULT_LIST="$BATS_TEST_TMPDIR/default.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  PPM_STATE_HOME="$XDG_STATE_HOME/ppm"
  PPM_INSTALLED_DIR="$PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$PPM_INSTALLED_DIR"
  export ANFS_LOG=off ANFS_EVENTS=off
  CLI_TOOL=ppm

  STATE="$BATS_TEST_TMPDIR/state" LOG="$BATS_TEST_TMPDIR/calls.log" STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STATE" "$STUBS"
  : > "$LOG"
  export STATE LOG
  # brew: list from $STATE/brew.list ("<kind> <name> <version>"; $STATE/brew.alias "<asked> <name>"),
  # outdated from $STATE/brew.json. Every call logged, with HOMEBREW_NO_AUTO_UPDATE
  cat > "$STUBS/brew" <<'STUB'
#!/bin/sh
echo "brew $* (no auto-update: ${HOMEBREW_NO_AUTO_UPDATE:-unset})" >> "$LOG"
case "$1" in
  outdated) [ "${BREW_FAIL:-0}" = 1 ] && exit 1; cat "$STATE/brew.json" 2>/dev/null || echo '{"formulae":[],"casks":[]}' ;;
  list)
    k=brew; [ "$3" = --cask ] && k=cask
    n="$4"
    [ -n "$n" ] && [ -f "$STATE/brew.alias" ] && n=$(awk -v a="$4" '$1 == a { print $2; f = 1 } END { if (!f) print a }' "$STATE/brew.alias")
    awk -v k="$k" -v n="$n" '$1 == k && (n == "" || $2 == n) { print $2, $3; f = 1 } END { exit (n != "" && !f) }' "$STATE/brew.list" 2>/dev/null ;;
esac
exit 0
STUB
  cat > "$STUBS/mise" <<'STUB'
#!/bin/sh
echo "mise $*" >> "$LOG"
case "$1" in
  outdated) cat "$STATE/mise.json" 2>/dev/null || echo '{}' ;;
  ls) cat "$STATE/mise.ls" 2>/dev/null || echo '{}' ;;
esac
exit 0
STUB
  cat > "$STUBS/apt" <<'STUB'
#!/bin/sh
echo "apt $*" >> "$LOG"
echo "Listing..."
cat "$STATE/apt.list" 2>/dev/null
STUB
  cat > "$STUBS/dpkg-query" <<'STUB'
#!/bin/sh
echo "dpkg-query $*" >> "$LOG"
cat "$STATE/dpkg.list" 2>/dev/null
STUB
  chmod +x "$STUBS"/*
  export PATH="$STUBS:$PATH"

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/callbacks.sh"
  source "$anfs/link.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$anfs/record.sh"
  source "$anfs/table.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/by.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"
  source "$lib/software.sh"

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"})
    REPO_URLS=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  update_ppm_if_needed() { :; }
  update_brew_if_needed() { :; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false
  PPM_CLAIM=manual
  declare -gA CLI_OPT=()
  # the list as bin/ppm declares it, run as typed (cli_call)
  cli_group software "Software"
  cli_cmd "software list" "Software" --alias ls --opt "--greedy: Greedy" \
    --table "SOFTWARE:software STATUS:status KIND:kind VERSION:version LATEST:latest PACKAGES:packages[] :by_ppm"

  # core/base: brew podman, a mise toml (node, rust); core/app: depends on base, brew bat and
  # podman too, a cask, a formula nobody has (gone-missing); core/spare: not installed
  pkg core base 0.1.0 "brew: [podman]
system:
  debian: [uidmap]"
  file core base .config/mise/conf.d/node.toml '[tools]
node = "22"
rust = "1"'
  pkg core app 0.1.0 "depends: [base]
brew: [bat, podman, nothere]
cask:
  macos: [ghostty]
  linux: [ghostty]"
  pkg core spare 0.1.0 "brew: [wget]"
  run cmd_install core/app
  [ "$status" -eq 0 ]
  # ppm installed bat for core/app (its tracker's installed_deps); podman was there before
  yq -i '.installed_deps.brew = ["bat"]' "$PPM_INSTALLED_DIR/core/app.yml"
  printf 'brew podman 5.6.1\nbrew bat 0.26\nbrew wget 1.0\ncask ghostty 1.0\n' > "$STATE/brew.list"
  echo '{"node":[{"version":"20.0.0","installed":true,"active":false},{"version":"22.1.0","installed":true,"active":true}],"rust":[{"version":"1.80.0","installed":false,"active":true}]}' > "$STATE/mise.ls"
  : > "$LOG"
}

# pkg <repo> <name> <version> [package.yml lines]
pkg() {
  mkdir -p "$ANFS_SOURCES_HOME/$1/anfs/packages/$2"
  printf 'version: %s\n%s\n' "$3" "${4:-}" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/package.yml"
}
file() { mkdir -p "$(dirname "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3")"; printf '%s\n' "$4" > "$ANFS_SOURCES_HOME/$1/anfs/packages/$2/home/$3"; }
sw() { cli_call "software list" "$@"; }

# brew outdated's answer: "kind name from to [pinned]"...
brew_outdated() {
  local f="" c="" kind name from to pinned
  while read -r kind name from to pinned; do
    [[ -n "$kind" ]] || continue
    if [[ "$kind" == brew ]]; then
      f+="${f:+,}{\"name\":\"$name\",\"installed_versions\":[\"$from\"],\"current_version\":\"$to\",\"pinned\":${pinned:-false},\"pinned_version\":null}"
    else
      c+="${c:+,}{\"name\":\"$name\",\"installed_versions\":[\"$from\"],\"current_version\":\"$to\"}"
    fi
  done
  printf '{"formulae":[%s],"casks":[%s]}\n' "$f" "$c"
}

# A hook package core/<pkg> whose upgrade_check prints <check output> (or with none, $2 = -)
hook_pkg() {
  pkg core "$1" 0.1.0
  if [[ "$2" == - ]]; then
    printf 'upgrade() { :; }\n' > "$ANFS_SOURCES_HOME/core/anfs/packages/$1/install.sh"
  else
    printf 'upgrade() { :; }\nupgrade_check() { echo "check $1" >> "$LOG"; printf "%%s" "%s"; }\n' "$2" > "$ANFS_SOURCES_HOME/core/anfs/packages/$1/install.sh"
  fi
  run cmd_install "core/$1"
  [ "$status" -eq 0 ]
  : > "$LOG"
}

@test "a row per declared thing, by kind then name: brew, cask, mise; the headers" {
  brew_outdated > "$STATE/brew.json" <<'E'
brew podman 5.6.1 5.7.0
brew wget 1.0 1.1
cask ghostty 1.0 1.1
E
  echo '{"node":{"current":"22.1.0","latest":"22.2.0"}}' > "$STATE/mise.json"
  ANFS_TABLE=aligned run sw
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^SOFTWARE\ +STATUS\ +KIND\ +VERSION\ +LATEST\ +PACKAGES$ ]]
  [[ "${lines[1]}" =~ ^bat\ +current\ +brew\ +0\.26\ +0\.26\ +core/app$ ]]
  [[ "${lines[2]}" =~ ^nothere\ +missing\ +brew\ +-\ +-\ +core/app$ ]]
  # declared by two installed layers: one row, both packages
  [[ "${lines[3]}" =~ ^podman\ +outdated\ +brew\ +5\.6\.1\ +5\.7\.0\ +core/app\ core/base$ ]]
  [[ "${lines[4]}" =~ ^ghostty\ +outdated\ +cask\ +1\.0\ +1\.1\ +core/app$ ]]
  [[ "${lines[5]}" =~ ^node\ +outdated\ +mise\ +22\.1\.0\ +22\.2\.0\ +core/base$ ]]
  # a tool the toml asks for that mise has not installed
  [[ "${lines[6]}" =~ ^rust\ +missing\ +mise\ +-\ +-\ +core/base$ ]]
  [ "${#lines[@]}" -eq 7 ]
  # brew software no installed package declares is not listed (wget: core/spare, not installed)
  [[ "$output" != *wget* ]]
}

@test "--json: the keys, by_ppm from the trackers, packages a list, versions strings" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  ANFS_JSON=1 run sw
  [ "$status" -eq 0 ]
  [ "$(yq -p json -oy -r '.[0] | keys | join(" ")' <<< "$output")" = "software status kind version latest packages by_ppm" ]
  [ "$(yq -p json -oy -r '.[] | select(.software == "podman") | .packages | join(",")' <<< "$output")" = "core/app,core/base" ]
  # bat: ppm installed it (installed_deps); podman was there before ppm; mise's are ppm's toml's
  [ "$(yq -p json -o json -I0 '.[] | select(.software == "bat") | .by_ppm' <<< "$output")" = '"true"' ]
  [ "$(yq -p json -o json -I0 '.[] | select(.software == "podman") | .by_ppm' <<< "$output")" = null ]
  [ "$(yq -p json -o json -I0 '.[] | select(.software == "node") | .by_ppm' <<< "$output")" = '"true"' ]
  # missing: no version, no latest
  [ "$(yq -p json -o json -I0 '.[] | select(.software == "nothere") | [.version, .latest]' <<< "$output")" = '[null,null]' ]
}

@test "the standard filters: --status, --kind, --packages, a pattern" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0"
  run sw --status=outdated
  [ "$output" = $'podman\toutdated\tbrew\t5.6.1\t5.7.0\tcore/app core/base' ]
  run sw --kind=cask
  [ "$output" = $'ghostty\tcurrent\tcask\t1.0\t1.0\tcore/app' ]
  run sw --packages=core/base
  [ "$(cut -f1 <<< "$output" | tr '\n' ' ')" = "podman node rust " ]
  run sw 'b*'
  [ "$(cut -f1 <<< "$output")" = bat ]
}

@test "read-only: brew list and outdated (no auto-update), mise ls and outdated; nothing else" {
  run sw
  [ "$status" -eq 0 ]
  [ "$(sort -u "$LOG")" = "$(printf '%s\n' \
    'brew list --versions --cask (no auto-update: 1)' \
    'brew list --versions --formula (no auto-update: 1)' \
    'brew list --versions --formula nothere (no auto-update: 1)' \
    'brew outdated --json=v2 (no auto-update: 1)' \
    'mise ls --json' \
    'mise outdated --json node rust')" ]
}

@test "pinned: a newer formula waits and brew pin holds it" {
  brew_outdated > "$STATE/brew.json" <<< "brew podman 5.6.1 5.7.0 true"
  run sw podman
  [ "$output" = $'podman\tpinned\tbrew\t5.6.1\t5.7.0\tcore/app core/base' ]
}

@test "--greedy is brew's, for brew outdated" {
  CLI_OPT=()
  run sw --greedy
  grep -q "^brew outdated --json=v2 --greedy" "$LOG"
}

@test "a name brew knows by another (an alias): its version, and brew outdated's answer for it" {
  pkg core ssl 0.1.0 "brew: [openssl]"
  run cmd_install core/ssl
  echo "brew openssl@3 3.5.0" >> "$STATE/brew.list"
  echo "openssl openssl@3" > "$STATE/brew.alias"
  brew_outdated > "$STATE/brew.json" <<< "brew openssl@3 3.5.0 3.6.0"
  run sw openssl
  [ "$output" = $'openssl\toutdated\tbrew\t3.5.0\t3.6.0\tcore/ssl' ]
}

@test "brew outdated fails: what is installed is unknown, said once; missing stays missing" {
  BREW_FAIL=1 run sw --kind=brew
  [ "$status" -eq 0 ]
  [[ "$output" == *"brew outdated failed"* ]]
  [[ "$output" == *$'bat\tunknown\tbrew\t0.26\t-\tcore/app'* ]]
  [[ "$output" == *$'nothere\tmissing'* ]]
  [ "$(grep -c "brew outdated failed" <<< "$output")" -eq 1 ]
}

@test "no brew: its formulas and casks are missing" {
  local p
  p=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v "^$STUBS$" | while read -r d; do [ -x "$d/brew" ] || printf '%s:' "$d"; done)
  mkdir -p "$BATS_TEST_TMPDIR/nobrew"
  cp "$STUBS/mise" "$BATS_TEST_TMPDIR/nobrew/"
  ln -s "$(command -v yq)" "$BATS_TEST_TMPDIR/nobrew/yq"
  PATH="$BATS_TEST_TMPDIR/nobrew:${p%:}" run sw --kind=brew,cask
  [ "$(cut -f2 <<< "$output" | sort -u)" = missing ]
}

@test "hooks: upgrade_check's things (outdated, or current at the same version); none listed is the package current; no check, or a failed one, unknown" {
  hook_pkg vend "vendor 1.0 1.1
other 2.0 2.0"
  hook_pkg quiet ""
  hook_pkg plain -
  printf 'upgrade() { :; }\nupgrade_check() { return 3; }\n' > "$ANFS_SOURCES_HOME/core/anfs/packages/broken/install.sh" 2>/dev/null ||
    { pkg core broken 0.1.0; printf 'upgrade() { :; }\nupgrade_check() { return 3; }\n' > "$ANFS_SOURCES_HOME/core/anfs/packages/broken/install.sh"; }
  run cmd_install core/broken
  run sw --kind=hook
  [ "$status" -eq 0 ]
  [[ "$output" == *$'vendor\toutdated\thook\t1.0\t1.1\tcore/vend'* ]]
  [[ "$output" == *$'other\tcurrent\thook\t2.0\t2.0\tcore/vend'* ]]
  [[ "$output" == *$'core/quiet\tcurrent\thook\t-\t-\tcore/quiet'* ]]
  [[ "$output" == *$'core/plain\tunknown\thook\t-\t-\tcore/plain'* ]]
  [[ "$output" == *$'core/broken\tunknown\thook\t-\t-\tcore/broken'* ]]
}

@test "system packages on Debian: dpkg-query's version, apt list --upgradable's latest; none on macOS" {
  platform() { echo debian; }
  printf 'uidmap\t1:4.13\tii \n' > "$STATE/dpkg.list"
  printf 'uidmap/stable 1:4.14 amd64 [upgradable from: 1:4.13]\n' > "$STATE/apt.list"
  run sw --kind=system
  [ "$output" = $'uidmap\toutdated\tsystem\t1:4.13\t1:4.14\tcore/base' ]
  : > "$STATE/dpkg.list"
  run sw --kind=system
  [ "$output" = $'uidmap\tmissing\tsystem\t-\t-\tcore/base' ]
  platform() { echo macos; }
  : > "$LOG"
  run sw --kind=system
  [ -z "$output" ]
  not grep -q "^apt\|^dpkg" "$LOG"
}

@test "completion: no brew outdated, mise outdated or upgrade_check; what is installed is unknown" {
  hook_pkg vend "vendor 1.0 1.1"
  ANFS_LIST_COMPLETING=1 run sw
  [ "$status" -eq 0 ]
  not grep -q "outdated\|^check" "$LOG"
  [[ "$output" == *$'bat\tunknown'* ]]
  [[ "$output" == *$'nothere\tmissing'* ]]
  [[ "$output" == *$'core/vend\tunknown\thook'* ]]
}

@test "the command: ppm software -h and ppm software list -h fit 80 columns; bin/ppm declares the same table" {
  mkdir -p "$HOME/.local/lib"
  export ANFS_LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  ln -s "$BATS_TEST_DIRNAME/../../../distro/lib/ppm" "$HOME/.local/lib/ppm"
  local w
  run env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u ANFS_SOURCES_HOME \
    COLUMNS=80 "$PPM_BIN" software -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"list"* ]]
  w=$(awk '{ if (length > m) m = length } END { print m }' <<< "$output")
  (( w <= 80 ))
  run env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u ANFS_SOURCES_HOME \
    COLUMNS=80 "$PPM_BIN" software list -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: ppm software list"* ]]
  [[ "$output" == *"--greedy"* ]]
  w=$(awk '{ if (length > m) m = length } END { print m }' <<< "$output")
  (( w <= 80 ))
  grep -qF -- '--table "SOFTWARE:software STATUS:status KIND:kind VERSION:version LATEST:latest PACKAGES:packages[] :by_ppm"' "$PPM_BIN"
  run env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u ANFS_SOURCES_HOME \
    COLUMNS=80 "$PPM_BIN" upgrade -h
  [[ "$output" == *"software list"* ]]
}
