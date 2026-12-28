#!/usr/bin/env bats
# ppm's records (plan resources/05-records): remove from the tracker (a gone package, a bare name's
# installed layers only), atomic tracker writes and the run lock, who asked (by:), the dependents
# guard, prune, and -c recorded. ppm's libs and anfs's are sourced from this clone, with $HOME,
# every XDG dir, the sources and the state in the temp dir.
# Run: bats packages/ppm/tests/records.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

teardown() { rm -f "${_PPM_MSG_FILE:-}" "${_PPM_SKIP_FILE:-}"; }

setup() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm"
  ANFS_LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  local anfs="$ANFS_LIB"

  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export _ANFS_SOURCES_DIR="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$BATS_TEST_TMPDIR/machine.yml"
  GITSRC_DEFAULT_LIST="$BATS_TEST_TMPDIR/default.yml"
  GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR"
  GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$GITSRC_LIST"
  ANFS_PPM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs"
  mkdir -p "$_PPM_INSTALLED_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  CLI_TOOL=ppm

  # shellcheck source=/dev/null
  source "$anfs/sources.sh"
  source "$anfs/resolve.sh"
  source "$anfs/cli.sh"
  source "$anfs/log.sh"
  source "$anfs/table.sh"
  source "$anfs/callbacks.sh"
  source "$anfs/link.sh"
  source "$anfs/manifest.sh"
  source "$anfs/files.sh"
  source "$anfs/record.sh"
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  source "$lib/platform.sh"
  source "$lib/packages.sh"
  source "$lib/file.sh"
  source "$lib/installer.sh"
  source "$lib/by.sh"

  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  update_ppm_if_needed() { :; }
  update_brew_if_needed() { :; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }

  config=false force=false reinstall=false skip_deps=false yes=true dry_run=false
  _PPM_CLAIM=manual
  CLI_OPT[yes]=true
  MARK="$BATS_TEST_TMPDIR/hooks"
  cli_cmd list "Packages" --alias ls \
    --table "PACKAGE:package STATUS:status VERSION:version LATEST:latest :description :categories[] :by[]"

  # core/base, with a user layer over one of its files; core/app depends on base by bare name;
  # core/tool depends on nothing. Each install.sh leaves its name in $MARK for each hook.
  pkg core base; file core base .config/base/rc core; hooks core base
  pkg user base; file user base .config/base/user user; hooks user base
  pkg core app; echo "depends: [base]" >> "$(meta core app)"; file core app .config/app/rc app; hooks core app
  pkg core tool; file core tool .config/tool/rc tool; hooks core tool
}

meta() { echo "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/package.yml"; }
pkg() { mkdir -p "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2"; echo "version: 0.1.0" > "$(meta "$1" "$2")"; }
file() { mkdir -p "$(dirname "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3")"; echo "$4" > "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/home/$3"; }
hooks() {
  printf 'post_install() { echo "install %s/%s" >> "%s"; }\npost_remove() { echo "remove %s/%s" >> "%s"; }\n' \
    "$1" "$2" "$MARK" "$1" "$2" "$MARK" > "$_ANFS_SOURCES_DIR/$1/anfs/packages/$2/install.sh"
}
tracker() { echo "$_PPM_INSTALLED_DIR/$1.yml"; }
by() { yq -r '(.by // ["(none)"]) | join(" ")' "$(tracker "$1")"; }

# --- Step 2: remove from the record ---------------------------------------------------------------

@test "remove: a package no source has any more is undone from its tracker, and list says gone" {
  cmd_install core/tool >/dev/null
  [ -L "$HOME/.config/tool/rc" ]
  rm -rf "$_ANFS_SOURCES_DIR/core/anfs/packages/tool"
  _ANFS_TABLE=tsv run cli_run list
  [[ "$output" == *"core/tool	gone	0.1.0"* ]]
  run cmd_remove core/tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"Remove core/tool (no source has it any more"* ]]
  [ ! -L "$HOME/.config/tool/rc" ]
  [ ! -e "$(tracker core/tool)" ]
}

@test "remove: a gone package's link the person repointed elsewhere stays" {
  cmd_install core/tool >/dev/null
  rm -rf "$_ANFS_SOURCES_DIR/core/anfs/packages/tool"
  rm "$HOME/.config/tool/rc"; echo mine > "$BATS_TEST_TMPDIR/mine"; ln -s "$BATS_TEST_TMPDIR/mine" "$HOME/.config/tool/rc"
  run cmd_remove tool
  [ "$status" -eq 0 ]
  [ -L "$HOME/.config/tool/rc" ]
  [ ! -e "$(tracker core/tool)" ]
}

@test "remove: a package whose source ships no home/ any more still unlinks what its tracker records, then runs its hook" {
  # a version emptied to its install.sh (anfs-ov2uo): the older version's links dangle
  cmd_install core/tool >/dev/null
  [ -L "$HOME/.config/tool/rc" ]
  rm -rf "$_ANFS_SOURCES_DIR/core/anfs/packages/tool/home"
  rm -f "$MARK"
  run cmd_remove core/tool
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.config/tool/rc" ]
  [ ! -e "$HOME/.config/tool" ]
  [ "$(cat "$MARK")" = "remove core/tool" ]
  [ ! -e "$(tracker core/tool)" ]
}

@test "remove: a bare name takes only the layers installed, and runs only their hooks" {
  cmd_install core/base >/dev/null
  rm -f "$MARK"
  run cmd_remove base
  [ "$status" -eq 0 ]
  [[ "$output" == *"Remove core/base"* ]]
  [[ "$output" != *"user/base"* ]]
  [ "$(cat "$MARK")" = "remove core/base" ]
  [ "${PPM_REMOVED[*]:-}" = "" ] || true
  remover base >/dev/null
  [ "${PPM_REMOVED[*]:-}" = "" ]
}

@test "remove: a bare name nothing installed says so and runs no hook" {
  run cmd_remove tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"Not installed: tool"* ]]
  [ ! -e "$MARK" ]
}

# --- Step 3: safe writes, the run lock -------------------------------------------------------------

@test "trackers are written whole, with no temp file left beside them" {
  cmd_install core/app >/dev/null
  [ "$(yq -r '.version' "$(tracker core/app)")" = 0.1.0 ]
  [ -z "$(find "$_PPM_INSTALLED_DIR" -name '.*tmp*')" ]
}

@test "a seed an older ppm left (a tracker with no version) is no install of its own: the install's claims are its by" {
  mkdir -p "$_PPM_INSTALLED_DIR/core"
  printf 'resources:\n  things: [/x/y]\n' > "$(tracker core/base)"
  cmd_install core/app >/dev/null
  [ "$(by core/base)" = "dep:core/app" ]
  [ "$(yq -r '.version' "$(tracker core/base)")" != null ]
}

@test "the run lock: another run's is 75, the holder's children pass, a dead holder's is broken" {
  local lock="$ANFS_PPM_STATE_HOME/run.lock"
  sleep 30 & local holder=$!
  mkdir -p "$lock"; echo "$holder" > "$lock/pid"
  run anfs_record_lock "$lock" 3
  [ "$status" -eq 75 ]
  # a child of the holder (_ANFS_RECORD_HELD names it): passes, and its unlock leaves the lock
  _ANFS_RECORD_HELD="$lock=$holder" run bash -c "source '$ANFS_LIB/files.sh'; source '$ANFS_LIB/record.sh'; anfs_record_lock '$lock' 3 && anfs_record_unlock '$lock'"
  [ "$status" -eq 0 ]
  [ -d "$lock" ]
  kill "$holder"; wait "$holder" 2>/dev/null || true
  run anfs_record_lock "$lock" 3
  [ "$status" -eq 0 ]
}

# --- Step 4: by ---------------------------------------------------------------------------------------

@test "by: a package asked for is manual, its dependencies dep:<layer>, every layer" {
  cmd_install core/app >/dev/null
  [ "$(by core/app)" = manual ]
  [ "$(by core/base)" = "dep:core/app" ]
  [ "$(by user/base)" = "dep:core/app" ]
}

@test "by: --by's label is recorded; --if-missing leaves an installed one it names as is and claims it" {
  cmd_install core/tool >/dev/null
  rm -f "$MARK"
  if_missing=true _PPM_CLAIM=stack:core/system run cmd_install core/tool core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"now asked for by stack:core/system too: tool"* ]]
  [ "$(grep -c 'install core/tool' "$MARK")" -eq 0 ]
  [ "$(by core/tool)" = "manual stack:core/system" ]
  [ "$(by core/app)" = "stack:core/system" ]
}

@test "by: a claim is opaque: an arbitrary label (space:x/y) is stored and let go of as a stack's is" {
  cmd_install core/tool >/dev/null
  rm -f "$MARK"
  if_missing=true _PPM_CLAIM=space:x/y run cmd_install core/tool core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"now asked for by space:x/y too: tool"* ]]
  [ "$(grep -c 'install core/tool' "$MARK")" -eq 0 ]
  [ "$(by core/tool)" = "manual space:x/y" ]
  [ "$(by core/app)" = "space:x/y" ]
  _PPM_CLAIM=space:x/y run cmd_remove core/tool core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   core/tool: still asked for by manual"* ]]
  [ "$(by core/tool)" = manual ]
  [ ! -e "$(tracker core/app)" ]
}

@test "--if-missing is the flag's, not the claim's: a stack: label without it installs again" {
  cmd_install core/tool >/dev/null
  rm -f "$MARK"
  _PPM_CLAIM=stack:core/system run cmd_install core/tool
  [ "$status" -eq 0 ]
  [ "$(grep -c 'install core/tool' "$MARK")" -eq 1 ]
  [ "$(by core/tool)" = "manual stack:core/system" ]
}

@test "--if-missing with the manual claim: what is installed is left as is, what is missing installed" {
  _PPM_CLAIM=onboard cmd_install core/tool >/dev/null
  rm -f "$MARK"
  if_missing=true run cmd_install core/tool core/app
  [ "$status" -eq 0 ]
  [[ "$output" == *"now asked for by manual too: tool"* ]]
  [ "$(grep -c 'install core/tool' "$MARK")" -eq 0 ]
  [ "$(grep -c 'install core/app' "$MARK")" -eq 1 ]
  [ "$(by core/tool)" = "onboard manual" ]
  [ "$(by core/app)" = manual ]
}

@test "by: an installed and current dependency left as is still gets its dep: claim" {
  cmd_install base >/dev/null
  [ "$(by core/base)" = manual ]
  run cmd_install core/app
  [[ "$output" == *"left as is"* ]]
  [ "$(by core/base)" = "manual dep:core/app" ]
}

@test "by: a tracker with none (written before by:) is manual, and keeps manual when written again" {
  cmd_install core/tool >/dev/null
  yq -i 'del(.by)' "$(tracker core/tool)"
  [ "$(_ppm_by core tool)" = manual ]
  _PPM_CLAIM=stack:core/system cmd_install core/tool >/dev/null
  [ "$(by core/tool)" = "manual stack:core/system" ]
  # nothing old is ever pruned unasked
  yq -i 'del(.by)' "$(tracker core/tool)"
  dry_run=true run cmd_prune
  [[ "$output" == *"Nothing to prune"* ]]
}

@test "by: a legacy hand (manual's name before 2026-12-14) reads as manual and is written back as manual" {
  cmd_install core/tool >/dev/null
  yq -i '.by = ["hand"]' "$(tracker core/tool)"
  [ "$(_ppm_by core tool)" = manual ]
  _ANFS_TABLE=json run cli_run list
  [ "$(yq -p json -r '.[] | select(.package == "core/tool") | .by | join(" ")' <<< "$output")" = manual ]
  _PPM_CLAIM=stack:core/system cmd_install core/tool >/dev/null
  [ "$(by core/tool)" = "manual stack:core/system" ]
  # a person's remove lets go of the legacy claim
  yq -i '.by = ["hand", "stack:core/system"]' "$(tracker core/tool)"
  run cmd_remove core/tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   core/tool: still asked for by stack:core/system"* ]]
  [ "$(by core/tool)" = stack:core/system ]
}

@test "remove: a --by label lets go; what the person also asked for stays, saying who asks" {
  cmd_install core/tool >/dev/null
  _PPM_CLAIM=stack:core/system cmd_install core/tool >/dev/null
  _PPM_CLAIM=stack:core/system run cmd_remove core/tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   core/tool: still asked for by manual"* ]]
  [ "$(by core/tool)" = manual ]
  [ -L "$HOME/.config/tool/rc" ]
  run cmd_remove core/tool
  [ "$status" -eq 0 ]
  [ ! -e "$(tracker core/tool)" ]
}

@test "remove: by hand, what another claim also asks for stays" {
  _PPM_CLAIM=stack:core/system cmd_install core/tool >/dev/null
  cmd_install core/tool >/dev/null
  run cmd_remove tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   core/tool: still asked for by stack:core/system"* ]]
  [ "$(by core/tool)" = stack:core/system ]
}

@test "remove: what an installed package depends on is refused, naming it; nothing changes" {
  cmd_install core/app >/dev/null
  cmd_install core/base >/dev/null
  rm -f "$MARK"
  run cmd_remove core/base
  [ "$status" -eq 1 ]
  [[ "$output" == *"Not removed: core/base is needed by core/app"* ]]
  [ "$(by core/base)" = "dep:core/app manual" ]
  [ ! -e "$MARK" ]
}

@test "remove: a dependent installed before by: (its package.yml) refuses too" {
  cmd_install core/app >/dev/null
  yq -i 'del(.by)' "$(tracker core/base)"
  run cmd_remove core/base
  [ "$status" -eq 1 ]
  [[ "$output" == *"needed by core/app"* ]]
}

@test "remove -f: removed anyway, saying what it breaks" {
  cmd_install core/app >/dev/null
  force=true run cmd_remove core/base
  [ "$status" -eq 0 ]
  [[ "$output" == *"although it is asked for by dep:core/app"* ]]
  [[ "$output" == *"it breaks what depends on it: core/app"* ]]
  [ ! -e "$(tracker core/base)" ]
}

@test "remove: a package and what it depends on together, in either order" {
  cmd_install core/app base >/dev/null
  run cmd_remove base core/app
  [ "$status" -eq 0 ]
  [ ! -e "$(tracker core/app)" ]
  [ ! -e "$(tracker core/base)" ]
  [ ! -e "$(tracker user/base)" ]
}

@test "remove: a dependent gone drops its dep: claims; prune takes what nobody asks for" {
  cmd_install core/app >/dev/null
  run cmd_remove core/app
  [ "$status" -eq 0 ]
  [ "$(by core/base)" = "" ]
  [ -e "$(tracker core/base)" ]
  dry_run=true run cmd_prune
  [ "$status" -eq 0 ]
  [[ "$output" == *"core/base"*"user/base"* || "$output" == *"user/base"*"core/base"* ]]
  [ -e "$(tracker core/base)" ]
  run cmd_prune
  [ "$status" -eq 0 ]
  [ ! -e "$(tracker core/base)" ]
  [ ! -e "$(tracker user/base)" ]
  run cmd_prune
  [[ "$output" == *"Nothing to prune"* ]]
}

@test "prune: dependents first, and a stale dep: claim does not count" {
  cmd_install core/app >/dev/null
  # core/app asked for by nobody: it goes, then what it held
  anfs_record_set_by "$(tracker core/app)" .
  yq -i '.by += ["dep:core/gone"]' "$(tracker core/base)"
  _ppm_prune_plan
  [ "${PPM_PRUNE[0]}" = core/app ]
  [ "${#PPM_PRUNE[@]}" -eq 3 ]
}

@test "ppm move: the dependents' dep: claims follow the moved package" {
  cmd_install core/app >/dev/null
  _ppm_by_rename_dep core/app user/app
  [ "$(by core/base)" = "dep:user/app" ]
}

@test "list --json: by, and gone" {
  cmd_install core/app >/dev/null
  _ANFS_TABLE=json run cli_run list
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.package == "core/base") | .by | join(" ")' <<< "$output")" = "dep:core/app" ]
  [ "$(yq -p json -r '.[] | select(.package == "core/app") | .by | join(" ")' <<< "$output")" = manual ]
}

@test "-c: recorded as config_only, and cleared by a full install" {
  config=true cmd_install core/tool >/dev/null
  [ "$(yq -r '.config_only' "$(tracker core/tool)")" = true ]
  run cmd_show core/tool
  [[ "$output" == *"config only (-c)"* ]]
  [[ "$output" == *$'\nRequested by:\n  - manual'* ]]
  cmd_install core/tool >/dev/null
  [ "$(yq -r '.config_only // "none"' "$(tracker core/tool)")" = none ]
  # a -c install over a full one does not make it config only
  config=true cmd_install core/tool >/dev/null
  [ "$(yq -r '.config_only // "none"' "$(tracker core/tool)")" = none ]
}

@test "reinstall (-r) keeps the tracker's by" {
  _PPM_CLAIM=stack:core/system cmd_install core/tool >/dev/null
  reinstall=true run cmd_install core/tool
  [ "$status" -eq 0 ]
  [ "$(by core/tool)" = "stack:core/system manual" ]
}

@test "_PPM_MISSING_BY=none (anfs's migration): a tracker with no by: gets the run's claim alone" {
  cmd_install core/tool >/dev/null
  yq -i 'del(.by)' "$(tracker core/tool)"
  _PPM_MISSING_BY=none _PPM_CLAIM=stack:core/system cmd_install core/tool >/dev/null
  [ "$(by core/tool)" = "stack:core/system" ]
}

@test "bin/ppm (set -euo pipefail): install, a refused remove, --by and --if-missing, a keep, prune, list --json" {
  local W="$BATS_TEST_DIRNAME/../.."
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.cache/anfs/updated"
  export ANFS_LIB="$(cd "$(cd "$W/../distro/lib/anfs" && pwd)" && pwd)"
  ln -s "$(cd "$W/../distro/lib/ppm" && pwd)" "$HOME/.local/lib/ppm"
  printf 'organizations:\n  user: {resolve: auto, sources: {anfs: {origin: "file:///x/user.git"}}}\n  core: {resolve: auto, sources: {anfs: {origin: "file:///x/core.git"}}}\n' > "$HOME/.config/anfs/machine.yml"
  touch "$HOME/.cache/anfs/updated/user" "$HOME/.cache/anfs/updated/core"
  rm -f "$_ANFS_SOURCES_DIR"/*/*/packages/*/install.sh
  P() { env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$PATH" ANFS_LOG=off ANFS_EVENT_LOG=off bash "$W/../distro/bin/ppm" "$@"; }
  run P install core/app
  [ "$status" -eq 0 ]
  run P remove -y base
  [ "$status" -eq 1 ]
  [[ "$output" == *"Not removed: "*"is needed by core/app"* ]]
  run P install -y --stack core/system core/tool
  [ "$status" -eq 64 ]
  run P install -y --by "" core/tool
  [ "$status" -eq 64 ]
  run P install -y --by "two words" core/tool
  [ "$status" -eq 64 ]
  run P install -y --by stack:core/system --if-missing core/tool
  [ "$status" -eq 0 ]
  run P remove -y tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   core/tool: still asked for by stack:core/system"* ]]
  run P remove -y core/app
  [ "$status" -eq 0 ]
  run P prune -y
  [ "$status" -eq 0 ]
  [ ! -e "$(tracker core/base)" ] && [ ! -e "$(tracker user/base)" ]
  run P list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.package == "core/tool") | .by | join(" ")' <<< "$output")" = stack:core/system ]
  [ ! -e "$ANFS_PPM_STATE_HOME/run.lock" ]
}
