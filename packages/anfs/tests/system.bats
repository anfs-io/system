#!/usr/bin/env bats
# The toolkit as a stack (units/stacks/02-system): the core/system manifest, install.sh's last step
# and `anfs implode` as `anfs remove system`. The real anfs in a temp $HOME; ppm, psm, wsm and pcm
# are stubs that log their argv (pmm is not installed, as on a default install).
# Run: bats packages/anfs/tests/system.bats

load not
load distro

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  local tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$REPO/distro/bin/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  ST="$HOME/stub"
  SOURCES="$HOME/.local/share/anfs/sources"
  RECORDS="$HOME/.local/state/anfs/stacks"
  LOG="$ST/log"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$ST" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  # implode unloads the toolkit API's listener: never the real launchctl or systemctl
  for t in launchctl systemctl; do printf '#!/bin/sh\necho "%s $*" >> "%s/svc.calls"\n' "$t" "$BATS_TEST_TMPDIR" > "$tools/$t"; chmod +x "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON
  unset PPM_STATE_HOME PCM_STATE_HOME PMM_STATE_HOME PSM_STATE_HOME WSM_STATE_HOME ANFS_STATE_HOME
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 ST LOG
  : > "$LOG"

  printf '# Your anfs sources\nsources:\n' > "$HOME/.config/anfs/sources.yml"
  printf 'sources:\n  lgat: {url: "%s"}\n  core: {url: "%s"}\n' "$SOURCES/lgat" "$SOURCES/core" > "$BATS_TEST_TMPDIR/default.yml"
  export ANFS_SOURCES_DEFAULT="$BATS_TEST_TMPDIR/default.yml"
  mkdir -p "$SOURCES/lgat/packages" "$SOURCES/core/packages" "$SOURCES/core/stacks/system"
  # the real manifest
  cp "$REPO/stacks/system/stack.yml" "$SOURCES/core/stacks/system/stack.yml"
  stack lgat app <<<'packages: [stack/ruby]
containers: [core/db]'
  stack lgat web <<<'packages: [stack/nginx]'

  for t in ppm psm wsm pcm; do stub "$t"; done
  stub_distro
}

stack() {
  mkdir -p "$SOURCES/$1/stacks/$2"
  cat > "$SOURCES/$1/stacks/$2/stack.yml"
}

# A tool stub: logs "<tool> <argv>"; install and remove keep $ST/<tool>.have, list --json prints it
stub() {
  cat > "$HOME/.local/bin/$1" <<'SH'
#!/bin/bash
t="${0##*/}" have="$ST/${0##*/}.have"
touch "$have"
case "$*" in *--json*) ;; *) echo "$t $*" >> "$LOG" ;; esac
[ "${1:-}" != -q ] || shift  # anfs runs each tool quietly
cmd="$1"; shift
# --by <claim> is who asks (ppm, psm) and --if-missing how (ppm): not resources
args=(); while [ $# -gt 0 ]; do case "$1" in --by) shift 2 ;; --if-missing) shift ;; *) args+=("$1"); shift ;; esac; done
set -- "${args[@]}"
case "$cmd" in
  install)
    for a in "$@"; do
      case "$a" in -*) continue ;; esac
      grep -qx "$a" "$have" || echo "$a" >> "$have"
    done ;;
  remove)
    for a in "$@"; do
      case "$a" in -*) continue ;; esac
      grep -vx "$a" "$have" > "$have.n" || true; mv "$have.n" "$have"
    done ;;
  list)
    sep="" ; printf '['
    while read -r n; do
      case "$t" in
        ppm) printf '%s{"package":"%s","status":"installed","version":"0.1.0"}' "$sep" "$n" ;;
        pcm) printf '%s{"container":"%s","status":"running"}' "$sep" "$n" ;;
        *)   printf '%s{"skill":"%s","status":"ok"}' "$sep" "$n" ;;
      esac
      sep=,
    done < "$have"
    echo ']' ;;
esac
exit 0
SH
  chmod +x "$HOME/.local/bin/$1"
}

# The line number of the first log line matching <pattern>
at() { grep -n -m1 -- "$1" "$LOG" | cut -d: -f1; }

@test "the system manifest validates: the toolkit and nothing else, no background process" {
  run "$ANFS" show core/system
  [ "$status" -eq 0 ]
  for p in anfs ppm psm wsm dsm node; do [[ "$output" == *"core/$p"* ]]; done
  # nor the extensions: containers (pcm, with podman and varlock) and machines are anfs package's
  [[ "$output" != *pmm* && "$output" != *qemu* && "$output" != *core/pcm* && "$output" != *core/podman* ]]
  # the base (units/chorus.md decision 20): no container, no machine, not the bus nor the dashboard
  [[ "$output" != *core/ui* && "$output" != *core/nats* && "$output" != *core/anfsd* ]]
  [ "$(yq -r '(.containers // []) + (.machines // []) | length' "$REPO/stacks/system/stack.yml")" = 0 ]
}

@test "the chorus stack (stack's, beside this checkout): the bus, the dashboard running, chorus" {
  local chorus="$REPO/../stack/stacks/chorus/stack.yml"
  [ -f "$chorus" ] || skip "no stack checkout beside core"
  run yq -r '.packages | join(" ")' "$chorus"
  [ "$output" = "core/nats core/anfsd stack/chorus" ]
  [ "$(yq -r '.containers[0]["core/ui"].status' "$chorus")" = running ]
  [ "$(yq -r '.stacks | join(" ")' "$chorus")" = core/system ]
  [ -n "$(yq -r '.description // ""' "$chorus")" ]
}

@test "the dashboard depends on the bus: core/ui's container.yml depends: nats and anfsd; its reader mount is required" {
  [ "$(yq -r '.depends | join(" ")' "$REPO/containers/ui/container.yml")" = "nats anfsd" ]
  # a plain volume (allowed), not pcm 0.13's optional x-pcm.mounts source:, which is gone
  yq -r '.services.ui.volumes[]' "$REPO/containers/ui/compose.yml" | grep -qx '${HOME}/.local/state/nats/users/reader:/run/secrets/anfs-bus-reader:ro'
  [ "$(yq -r '.["x-pcm"].mounts // [] | length' "$REPO/containers/ui/compose.yml")" = 0 ]
  not grep -rq "anfs install chorus" "$REPO/containers/ui/lib" "$REPO/containers/ui/views"
}

@test "core's code names no stack of another source: no 'anfs install chorus' (events validate names core/anfsd)" {
  [ -d "$REPO/packages/anfs/home" ]
  not grep -rIq "anfs install chorus" "$REPO"/packages/*/home
}

@test "the base has no bus commands: anfs --help names none, anfs bus is unknown, core/anfs ships no bus.sh" {
  run "$ANFS" --help
  [ "$status" -eq 0 ]
  not grep -qE '^  (bus|inbox|agents)( |$)' <<< "$output"
  [[ "$output" != *NATS* && "$output" != *nats* ]]
  run "$ANFS" bus status
  [ "$status" -eq 64 ]
  [ ! -e "$REPO/distro/lib/anfs/bus.sh" ]
  # they are core/anfsd's, found once it is installed (the chorus stack)
  ln -s "$REPO/packages/anfsd/home/.local/bin/anfs-bus" "$HOME/.local/bin/anfs-bus"
  run "$ANFS" --help
  grep -qE '^  bus ' <<< "$output"
}

@test "core/anfs depends on ppm and nothing else" {
  run yq -r '.depends | join(" ")' "$REPO/packages/anfs/package.yml"
  [ "$output" = ppm ]
}

@test "anfs setup: the last step is anfs install system, then the extra packages" {
  local stub="$BATS_TEST_TMPDIR/distro-bin"
  mkdir -p "$stub"
  for t in anfs ppm; do printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$t" "$LOG" > "$stub/$t"; chmod +x "$stub/$t"; done
  run bash -c 'source "$1/distro/lib/anfs/paths.sh"; source "$ANFS_LIB_DIR/log.sh"; source "$ANFS_LIB_DIR/setup.sh"
    ANFS_DISTRO_BIN="$2"; _setup_toolkit stack/ruby stack/git' _ "$REPO" "$stub"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run cat "$LOG"
  [ "${lines[0]}" = "anfs install system -y" ]
  [ "${lines[1]}" = "ppm __tidy" ]
  [ "${lines[2]}" = "ppm install -y stack/ruby" ]
  [ "${lines[3]}" = "ppm install -y stack/git" ]
  [ "${#lines[@]}" -eq 4 ]
  # and anfs_setup ends with it: nothing installs after the toolkit
  run bash -c "sed -n '/^anfs_setup() {/,/^}/p' '$REPO/distro/lib/anfs/setup.sh' | grep -n '_setup_toolkit\|install'"
  [[ "${lines[-1]}" == *_setup_toolkit* ]]
}

@test "implode: the other stacks first (last installed first), then the tools, system, ppm" {
  run "$ANFS" install -y system </dev/null
  [ "$status" -eq 0 ]
  not grep -q '^pcm' "$LOG"   # the base starts nothing
  "$ANFS" install -y lgat/app </dev/null
  "$ANFS" install -y lgat/web </dev/null
  yq -i '.installed_at = "2026-01-01T00:00:00Z"' "$RECORDS/core/system.yml"
  yq -i '.installed_at = "2026-01-02T00:00:00Z"' "$RECORDS/lgat/app.yml"
  yq -i '.installed_at = "2026-01-03T00:00:00Z"' "$RECORDS/lgat/web.yml"
  : > "$LOG"
  run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs remove lgat/web lgat/app (the other installed stacks"* ]]
  [[ "$output" == *"anfs remove core/system (the toolkit's packages), then ppm implode"* ]]
  local web app wsm pcm sys ppm
  web=$(at "ppm remove -y --by stack:lgat/web stack/nginx")
  app=$(at "ppm remove -y --by stack:lgat/app stack/ruby")
  wsm=$(at "wsm implode -y")
  pcm=$(at "pcm implode -y")
  sys=$(at "ppm remove -y --by stack:core/system core/")
  ppm=$(at "ppm implode -y")
  [ -n "$web" ] && [ -n "$app" ] && [ -n "$sys" ] && [ -n "$ppm" ]
  (( web < app && app < wsm && wsm < pcm && pcm < sys && sys < ppm ))
  grep -q "pcm remove -y core/db" "$LOG"
  # remove system keeps ppm and anfs for ppm implode
  run grep "ppm remove -y --by stack:core/system core/" "$LOG"
  [[ "$output" == *core/psm* && "$output" == *core/node* ]]
  [[ "$output" != *core/ppm* && "$output" != *core/anfs* ]]
  # pmm is not installed: never called
  not grep -q '^pmm' "$LOG"
  [ ! -d "$HOME/.local/state/anfs" ] && [ ! -d "$SOURCES" ]
}

@test "implode: the confirm text lists the stacks; no answer, nothing removed" {
  "$ANFS" install -y system </dev/null
  "$ANFS" install -y lgat/app </dev/null
  : > "$LOG"
  run "$ANFS" implode </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"anfs remove lgat/app"* && "$output" == *"anfs remove core/system"* ]]
  [ ! -s "$LOG" ]
  [ -f "$RECORDS/core/system.yml" ]
}

@test "implode with no records falls back to every installed tool's implode" {
  stub pmm
  run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"no system stack recorded"* ]]
  run cat "$LOG"
  [ "${lines[0]}" = "wsm implode -y" ]
  [ "${lines[1]}" = "psm implode -y" ]
  [ "${lines[2]}" = "pmm implode -y" ]
  [ "${lines[3]}" = "pcm implode -y" ]
  [ "${lines[4]}" = "ppm implode -y" ]
  [ "${#lines[@]}" -eq 5 ]
}

@test "anfs src install works without a system record" {
  run "$ANFS" src install -y lgat </dev/null
  [ "$status" -eq 0 ]
  grep -qx "ppm -q install -y lgat/" "$LOG"
  [ ! -d "$RECORDS" ]
}

@test "src install skips a tool that is not installed (pmm), saying how to get it" {
  mkdir -p "$SOURCES/lgat/machines" "$SOURCES/lgat/skills"
  run "$ANFS" src install -y lgat </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"pmm is not installed: skipping lgat/ machines (ppm install core/pmm)"* ]]
  grep -qx "psm -q install -y lgat/" "$LOG"
  not grep -q '^pmm' "$LOG"
}
