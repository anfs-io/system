#!/usr/bin/env bats
# The toolkit as a stack (units/stacks/02-system): the anfs/system manifest, install.sh's last step
# and `anfs implode` as `stm remove system`. The real anfs in a temp $HOME; ppm, psm, wsm and pcm
# are stubs that log their argv (pmm is not installed, as on a default install).
# Run: bats packages/core/tests/system.bats

load not
load distro
load kinds

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  local tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$REPO/distro/bin/anfs" STM="$REPO/distro/bin/stm"
  export HOME="$BATS_TEST_TMPDIR/home"
  ST="$HOME/stub"
  SOURCES="$HOME/.local/share/anfs/sources"
  RECORDS="$HOME/.local/state/anfs/stacks"
  LOG="$ST/log"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$ST" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$REPO/distro/lib/anfs" && pwd)"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  # implode unloads the toolkit API's socket: never the real launchctl or systemctl
  for t in launchctl systemctl; do printf '#!/bin/sh\necho "%s $*" >> "%s/svc.calls"\n' "$t" "$BATS_TEST_TMPDIR" > "$tools/$t"; chmod +x "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON
  unset ANFS_PPM_STATE_HOME ANFS_PCM_STATE_HOME ANFS_PMM_STATE_HOME ANFS_PSM_STATE_HOME ANFS_WSM_STATE_HOME ANFS_STATE_HOME
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 ST LOG
  : > "$LOG"

  # the organisation lgat (sources/lgat/anfs) in this machine's list; the tool's own list's
  # organisation anfs, its source kernel (sources/anfs/kernel) holding the system stack. Each
  # source's origin is its own directory: used where it is, never cloned or pulled
  printf 'organizations:\n  lgat:\n    resolve: auto\n    sources:\n      anfs: {origin: "%s"}\n' "$SOURCES/lgat/anfs" > "$HOME/.config/anfs/machine.yml"
  printf 'organizations:\n  anfs:\n    resolve: auto\n    sources:\n      anfs: {origin: "%s"}\n      kernel: {origin: "%s"}\n' "$SOURCES/anfs/anfs" "$SOURCES/anfs/kernel" > "$BATS_TEST_TMPDIR/default.yml"
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/default.yml"
  mkdir -p "$SOURCES/lgat/anfs/packages" "$SOURCES/anfs/anfs" "$SOURCES/anfs/kernel/packages" "$SOURCES/anfs/kernel/stacks/system"
  # the real manifest
  cp "$REPO/stacks/system/stack.yml" "$SOURCES/anfs/kernel/stacks/system/stack.yml"
  stack lgat app <<<'packages: [anfs/ruby]
containers: [anfs/db]'
  stack lgat web <<<'packages: [anfs/nginx]'

  for t in ppm psm wsm pcm; do stub "$t"; done
  stub_distro
  # the kinds pcm, pmm, psm, wsm and iso declare, as if installed (anfs-k61py: core names none)
  seed_kinds pcm pmm psm wsm iso
}

stack() {
  mkdir -p "$SOURCES/$1/anfs/stacks/$2"
  cat > "$SOURCES/$1/anfs/stacks/$2/stack.yml"
}

# A tool stub: logs "<tool> <argv>"; install and remove keep $ST/<tool>.have, list --json prints it
stub() {
  cat > "$HOME/.local/bin/$1" <<'SH'
#!/usr/bin/env bash
t="${0##*/}" have="$ST/${0##*/}.have"
touch "$have"
case "$*" in *--json*) ;; *) echo "$t $*" >> "$LOG" ;; esac
[ "${1:-}" != -q ] || shift  # anfs runs each tool quietly
cmd="$1"; shift
# --by <claim> is who asks (ppm, psm) and --if-missing how (ppm): not resources
args=(); while [ $# -gt 0 ]; do case "$1" in --by) shift 2 ;; --if-missing) shift ;; *) args+=("$1"); shift ;; esac; done
set -- "${args[@]}"
case "$cmd" in
  help) echo "  -n, --dry-run  Print the plan; change nothing" ;;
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

@test "the system manifest validates: the toolkit, the updater, the updates timer and linger for them, nothing else" {
  run "$STM" show anfs/system
  [ "$status" -eq 0 ]
  for p in anfs ppm psm wsm dsm node updater updates linger; do [[ "$output" == *"anfs/$p"* ]]; done
  # nor the extensions: containers (pcm, with podman and varlock) and machines are anfs package's
  [[ "$output" != *pmm* && "$output" != *qemu* && "$output" != *anfs/pcm* && "$output" != *anfs/podman* ]]
  # the base (the person, 2026-12-15): no container, no machine, not the bus nor the dashboard
  [[ "$output" != *anfs/ui* && "$output" != *anfs/nats* && "$output" != *anfs/anfsd* ]]
  [ "$(yq -r '(.containers // []) + (.machines // []) | length' "$REPO/stacks/system/stack.yml")" = 0 ]
}

@test "the bus stack: the bus, anfsd, agm and their skills, on the base; the ui stack: the dashboard on it" {
  local agents="$REPO/stacks/bus/stack.yml" ui="$REPO/stacks/ui/stack.yml"
  [ "$(yq -r '.packages | join(" ")' "$agents")" = "anfs/nats anfs/anfsd anfs/dsmd anfs/agm" ]
  [ "$(yq -r '.skills | join(" ")' "$agents")" = "anfs/agm anfs/dsm anfs/wim anfs/orient" ]
  [ "$(yq -r '.stacks | join(" ")' "$agents")" = anfs/system ]
  [ "$(yq -r '(.containers // []) | length' "$agents")" = 0 ]
  [ "$(yq -r '.stacks | join(" ")' "$ui")" = anfs/bus ]
  [ "$(yq -r '.containers[0]["anfs/ui"].status' "$ui")" = running ]
  for f in "$agents" "$ui"; do [ -n "$(yq -r '.description // ""' "$f")" ]; done
  # both resolve from this source, on the base (a stack depends on its own source or a lower one)
  mkdir -p "$SOURCES/anfs/kernel/stacks/bus" "$SOURCES/anfs/kernel/stacks/ui"
  cp "$agents" "$SOURCES/anfs/kernel/stacks/bus/stack.yml"
  cp "$ui" "$SOURCES/anfs/kernel/stacks/ui/stack.yml"
  run "$STM" show anfs/ui
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"anfs/system"* && "$output" == *"anfs/bus"* && "$output" == *"anfs/agm"* && "$output" == *"anfs/ui"* ]]
}

@test "the dashboard depends on the bus: anfs/ui's container.yml depends: nats and anfsd; its reader mount is required" {
  [ "$(yq -r '.depends | join(" ")' "$REPO/containers/ui/container.yml")" = "nats anfsd" ]
  # a plain volume, allowed by container.yml's allow_mounts (pcm's keys are container.yml's:
  # compose.yml is plain Compose), not pcm 0.13's optional mounts source:, which is gone
  yq -r '.services.ui.volumes[]' "$REPO/containers/ui/compose.yml" | grep -qx '${HOME}/.local/state/anfs/tools/nats/users/reader:/run/secrets/anfs-bus-reader:ro'
  yq -r '.allow_mounts[]' "$REPO/containers/ui/container.yml" | grep -qx '${HOME}/.local/state/anfs/tools/nats/users/reader'
  [ "$(yq -r '.mounts // [] | length' "$REPO/containers/ui/container.yml")" = 0 ]
  [ "$(yq -r 'has("x-pcm")' "$REPO/containers/ui/compose.yml")" = false ]
}

@test "the base has no bus commands: anfs --help names none, anfs bus is unknown, anfs/core ships no bus.sh" {
  run "$ANFS" --help
  [ "$status" -eq 0 ]
  not grep -qE '^  (bus|inbox|agents)( |$)' <<< "$output"
  [[ "$output" != *NATS* && "$output" != *nats* ]]
  run "$ANFS" bus status
  [ "$status" -eq 64 ]
  [ ! -e "$REPO/distro/lib/anfs/bus.sh" ]
  # they are anfs/anfsd's, found once it is installed (the bus stack)
  ln -s "$REPO/packages/anfsd/home/.local/bin/anfs-bus" "$HOME/.local/bin/anfs-bus"
  run "$ANFS" --help
  grep -qE '^  bus ' <<< "$output"
}

@test "anfs/core depends on ppm and nothing else" {
  run yq -r '.depends | join(" ")' "$REPO/packages/core/package.yml"
  [ "$output" = ppm ]
}

@test "anfs setup: the last step is stm install system, then the extra packages" {
  local stub="$BATS_TEST_TMPDIR/distro-bin"
  mkdir -p "$stub"
  for t in anfs ppm stm; do printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$t" "$LOG" > "$stub/$t"; chmod +x "$stub/$t"; done
  run bash -c 'source "$1/distro/lib/anfs/paths.sh"; source "$_ANFS_LIB_DIR/log.sh"; source "$_ANFS_LIB_DIR/setup.sh"
    _ANFS_DISTRO_BIN="$2"; _setup_toolkit anfs/ruby anfs/git' _ "$REPO" "$stub"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run cat "$LOG"
  [ "${lines[0]}" = "stm install system -y" ]
  [ "${lines[1]}" = "ppm __tidy" ]
  [ "${lines[2]}" = "ppm install -y anfs/ruby" ]
  [ "${lines[3]}" = "ppm install -y anfs/git" ]
  [ "${#lines[@]}" -eq 4 ]
  # and anfs_setup ends with it: nothing installs after the toolkit
  run bash -c "sed -n '/^anfs_setup() {/,/^}/p' '$REPO/distro/lib/anfs/setup.sh' | grep -n '_setup_toolkit\|install'"
  [[ "${lines[-1]}" == *_setup_toolkit* ]]
}

@test "implode: the other stacks first (last installed first), then the tools, system, ppm" {
  run "$STM" install -y system </dev/null
  [ "$status" -eq 0 ]
  not grep -q '^pcm' "$LOG"   # the base starts nothing
  "$STM" install -y lgat/app </dev/null
  "$STM" install -y lgat/web </dev/null
  yq -i '.installed_at = "2026-01-01T00:00:00Z"' "$RECORDS/anfs/system.yml"
  yq -i '.installed_at = "2026-01-02T00:00:00Z"' "$RECORDS/lgat/app.yml"
  yq -i '.installed_at = "2026-01-03T00:00:00Z"' "$RECORDS/lgat/web.yml"
  : > "$LOG"
  run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"stm remove lgat/web lgat/app (the other installed stacks"* ]]
  [[ "$output" == *"stm remove anfs/system (the toolkit's packages), then ppm implode"* ]]
  local web app wsm pcm sys ppm
  web=$(at "ppm remove -y --by stack:lgat/web anfs/nginx")
  app=$(at "ppm remove -y --by stack:lgat/app anfs/ruby")
  wsm=$(at "wsm implode -y")
  pcm=$(at "pcm implode -y")
  sys=$(at "ppm remove -y --by stack:anfs/system anfs/")
  ppm=$(at "ppm implode -y")
  [ -n "$web" ] && [ -n "$app" ] && [ -n "$sys" ] && [ -n "$ppm" ]
  (( web < app && app < wsm && wsm < pcm && pcm < sys && sys < ppm ))
  grep -q "pcm remove -y anfs/db" "$LOG"
  # remove system keeps ppm and anfs for ppm implode
  run grep "ppm remove -y --by stack:anfs/system anfs/" "$LOG"
  [[ "$output" == *anfs/psm* && "$output" == *anfs/node* ]]
  [[ "$output" != *anfs/ppm* && "$output" != *anfs/core* ]]
  # pmm is not installed: never called
  not grep -q '^pmm' "$LOG"
  [ ! -d "$HOME/.local/state/anfs" ] && [ ! -d "$SOURCES" ]
}

@test "implode: the confirm text lists the stacks; no answer, nothing removed" {
  "$STM" install -y system </dev/null
  "$STM" install -y lgat/app </dev/null
  : > "$LOG"
  run "$ANFS" implode </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"stm remove lgat/app"* && "$output" == *"stm remove anfs/system"* ]]
  [ ! -s "$LOG" ]
  [ -f "$RECORDS/anfs/system.yml" ]
}

@test "implode -n: the order, then each step's own -n; nothing changed (anfs-d955c)" {
  "$STM" install -y system </dev/null
  "$STM" install -y lgat/app </dev/null
  : > "$LOG"
  local before
  before=$(cd "$HOME" && find . -path ./stub -prune -o -print | LC_ALL=C sort)
  run "$ANFS" implode -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for anfs implode; nothing is changed (-n). It runs, in order:"* ]]
  [[ "$output" == *"== stm remove -n lgat/app"*"== wsm implode -n"*"== stm remove -n anfs/system"*"== ppm implode -n"* ]]
  [[ "$output" == *"Nothing is changed (-n)"* ]]
  [[ "$output" != *"anfs imploded"* ]]
  # each tool was asked for its help and its plan, never a run
  run grep -vE -- ' -n( |$)| help ' "$LOG"
  [ -z "$output" ] || { echo "$output"; return 1; }
  grep -q '^ppm implode -n$' "$LOG"
  grep -q '^ppm remove -n --by stack:lgat/app anfs/ruby$' "$LOG"
  [ "$(cd "$HOME" && find . -path ./stub -prune -o -print | LC_ALL=C sort)" = "$before" ]
  [ -f "$RECORDS/anfs/system.yml" ] && [ -d "$SOURCES" ]
  run "$ANFS" help implode
  [[ "$output" == *"-n, --dry-run"* ]]
}

@test "implode with no records falls back to every installed tool's implode" {
  stub pmm
  run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"no system stack recorded"* ]]
  run cat "$LOG"
  # the register's tools in reverse (anfs-k61py: skills' psm installs before containers' pcm)
  [ "${lines[0]}" = "wsm implode -y" ]
  [ "${lines[1]}" = "pmm implode -y" ]
  [ "${lines[2]}" = "pcm implode -y" ]
  [ "${lines[3]}" = "psm implode -y" ]
  [ "${lines[4]}" = "ppm implode -y" ]
  [ "${#lines[@]}" -eq 5 ]
}

@test "implode keeps the organisations' directory in its data directory: it holds your work (anfs-46eb9, anfs-384f5)" {
  local d="$HOME/.local/share/anfs"
  mkdir -p "$d/organizations/lgat/spaces/web/.git" "$d/organizations/lgat/jobs/j1" "$d/empty-of-ours"
  echo mine > "$d/organizations/lgat/spaces/web/notes.md"
  echo 'branch: j1' > "$d/organizations/lgat/jobs/j1/.job.yml"
  run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"Kept: ~/.local/share/anfs/organizations"* ]]
  [ -f "$d/organizations/lgat/spaces/web/notes.md" ] && [ -f "$d/organizations/lgat/jobs/j1/.job.yml" ]
  [ ! -e "$SOURCES" ] && [ ! -e "$d/empty-of-ours" ]
  # an empty one is not kept
  rm -rf "$d/organizations"; mkdir -p "$d/organizations" "$SOURCES"
  run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$d" ]
}

# loginctl and sudo stubs in the tools dir (never this machine's): show-user answers $ST/linger;
# disable-linger works when $ST/polkit is allow; sudo always refuses
linger_stubs() {
  local tools="$BATS_TEST_TMPDIR/tools"
  cat > "$tools/loginctl" <<'SH'
#!/bin/sh
echo "loginctl $*" >> "$ST/linger.log"
case "$*" in
  *show-user*) cat "$ST/linger" ;;
  *disable-linger*) [ "$(cat "$ST/polkit" 2>/dev/null)" = allow ] || { echo "Access denied" >&2; exit 1; }; echo no > "$ST/linger" ;;
esac
SH
  printf '#!/bin/sh
echo "sudo $*" >> "$ST/linger.log"
echo "sudo: a password is required" >&2
exit 1
' > "$tools/sudo"
  chmod +x "$tools/loginctl" "$tools/sudo"
  mkdir -p "$HOME/.local/state/anfs"
}

@test "implode: linger anfs turned on and no package's remove turned off goes off, said in the plan (anfs-fdl9a)" {
  linger_stubs
  echo yes > "$ST/linger"; echo allow > "$ST/polkit"
  printf 'enabled\t1766000000\tloginctl\n' > "$HOME/.local/state/anfs/linger"
  _ANFS_SERVICE_OS=linux run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"systemd's linger: off, as anfs turned it on"* ]] || { echo "$output"; false; }
  [[ "$output" == *"linger disabled: anfs had turned it on"* ]] || { echo "$output"; false; }
  [ "$(cat "$ST/linger")" = no ]
  # after ppm implode, whose packages' removes go first
  (( $(grep -n -m1 'ppm implode -y' "$LOG" | cut -d: -f1) > 0 ))
}

@test "implode: linger on before anfs (no record, or not anfs's) is left on; macOS never asks" {
  linger_stubs
  echo yes > "$ST/linger"; echo allow > "$ST/polkit"
  _ANFS_SERVICE_OS=linux run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"linger"* ]] || { echo "$output"; false; }
  [ ! -e "$ST/linger.log" ]
  mkdir -p "$HOME/.local/state/anfs"
  printf 'enabled\t1766000000\tloginctl\n' > "$HOME/.local/state/anfs/linger"
  _ANFS_SERVICE_OS=macos run "$ANFS" implode -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"linger"* ]] || { echo "$output"; false; }
  [ ! -e "$ST/linger.log" ]
  [ "$(cat "$ST/linger")" = yes ]
}

@test "anfs source install works without a system record" {
  run "$ANFS" source install -y lgat </dev/null
  [ "$status" -eq 0 ]
  grep -qx "ppm -q install -y lgat/" "$LOG"
  [ ! -d "$RECORDS" ]
}

@test "source install skips a tool that is not installed (pmm), saying how to get it" {
  mkdir -p "$SOURCES/lgat/anfs/machines" "$SOURCES/lgat/anfs/skills"
  run "$ANFS" source install -y lgat </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"pmm is not installed: skipping lgat/ machines (ppm install anfs/pmm)"* ]]
  grep -qx "psm -q install -y lgat/" "$LOG"
  not grep -q '^pmm' "$LOG"
}
