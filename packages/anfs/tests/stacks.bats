#!/usr/bin/env bats
# anfs's stacks (lib/anfs/stacks.sh): the manifest, list, show, install, remove, path, and
# `anfs src install`. The real anfs in a temp $HOME; ppm, psm, wsm, pcm and pmm are stubs that log
# their argv and keep what they "installed" in a file, which their `list --json` answers from.
# Run: bats packages/anfs/tests/stacks.bats

load not
load distro

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  ST="$HOME/stub"
  SOURCES="$HOME/.local/share/anfs/sources"
  RECORDS="$HOME/.local/state/anfs/stacks"
  LOG="$ST/log"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$ST" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON
  unset PPM_STATE_HOME PCM_STATE_HOME PMM_STATE_HOME PSM_STATE_HOME WSM_STATE_HOME ANFS_STATE_HOME
  export ANFS_LOG=off ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 ST LOG
  : > "$LOG"

  printf '# Your anfs sources\nsources:\n' > "$HOME/.config/anfs/sources.yml"
  # lgat before core: lgat is the higher priority, so it may depend on core and not the reverse
  printf 'sources:\n  lgat: {url: "%s"}\n  core: {url: "%s"}\n' "$SOURCES/lgat" "$SOURCES/core" > "$BATS_TEST_TMPDIR/default.yml"
  export ANFS_SOURCES_DEFAULT="$BATS_TEST_TMPDIR/default.yml"
  mkdir -p "$SOURCES/lgat/packages" "$SOURCES/core/packages"

  for t in ppm psm wsm pcm pmm; do stub "$t"; done
  stub_distro
  printf 'lgat/main/tech\nlgat/main/org\n' > "$ST/wsm.spaces"

  stack core base <<'YML'
version: 0.1.0
description: the base
packages: [stack/git]
skills: [core/s1]
YML
  stack lgat app <<'YML'
version: 0.2.0
description: the app
stacks: [core/base]
packages: [stack/ruby]
skills: [core/s1]
containers:
  - core/ui: { status: running }
  - core/db
machines:
  - core/vm: { status: stopped }
YML
}

# stacks/<name>/stack.yml in source <src>, from stdin
stack() {
  mkdir -p "$SOURCES/$1/stacks/$2"
  cat > "$SOURCES/$1/stacks/$2/stack.yml"
}

# A tool stub: logs "<tool> <argv>"; install and remove keep $ST/<tool>.have ("name status" lines),
# list --json prints it with the tool's keys. wsm's spaces are $ST/wsm.spaces (ids); a prefix
# (lgat/) installs or removes every one under it, and list prints each, null when not installed.
stub() {
  cat > "$HOME/.local/bin/$1" <<'SH'
#!/bin/bash
t="${0##*/}" have="$ST/${0##*/}.have"
touch "$have"
case "$*" in *--json*|"machine supported") ;; *) echo "${PPM_MISSING_BY:+PPM_MISSING_BY=$PPM_MISSING_BY }$t $*" >> "$LOG" ;; esac
# -q: anfs runs each tool quietly (a global flag, before the command)
[ "${1:-}" != -q ] || shift
cmd="$1"; shift
# --by <claim> is who asks (ppm, psm) and --if-missing how (ppm): not resources
by=""; args=(); while [ $# -gt 0 ]; do case "$1" in --by) by="$2"; shift 2 ;; --if-missing) shift ;; *) args+=("$1"); shift ;; esac; done
set -- "${args[@]}"
# the migration drops psm 0.2's bare stack claim after the named one is added: the skill stays
[ "$t:$cmd:$by" != psm:remove:stack ] || exit 0
# pcm: $ST/pcm.nomachine is a Mac VM (69); $ST/pcm.fail names containers whose install fails
if [ "$t:$cmd ${1:-}" = "pcm:machine supported" ]; then
  [ -e "$ST/pcm.nomachine" ] || exit 0
  echo "pcm: this Mac has no hardware virtualization (a VM?)" >&2; exit 69
fi
if [ "$t:$cmd" = pcm:install ] && [ -e "$ST/pcm.fail" ]; then
  for a in "$@"; do grep -qx -- "$a" "$ST/pcm.fail" && exit 1; done
fi
# wsm: a prefix stands for the spaces under it
expand() {
  local a
  for a in "$@"; do
    case "$t:$a" in
      -*) ;;
      wsm:*/) grep -E "^${a%/}(/|\$)" "$ST/wsm.spaces" || true ;;
      *) echo "$a" ;;
    esac
  done
}
case "$t:$cmd" in
  wsm:list)
    printf '['; sep=""
    while read -r n; do
      if grep -qx "$n .*" "$have"; then s='"ok"'; d="\"/w/$n\""; else s=null; d=null; fi
      printf '%s{"space":"%s","status":%s,"dir":%s}' "$sep" "$n" "$s" "$d"; sep=,
    done < "$ST/wsm.spaces"
    echo ']' ;;
  wsm:install)
    for a in $(expand "$@"); do grep -qx "$a .*" "$have" || echo "$a ok" >> "$have"; done ;;
  wsm:remove)
    for a in $(expand "$@"); do grep -vx "$a .*" "$have" > "$have.n" || true; mv "$have.n" "$have"; done ;;
  *:install)
    # ppm: an installed package no source has any more (gone) is not found
    if [ "$t" = ppm ]; then
      for a in "$@"; do grep -qx -- "$a gone" "$have" && { echo "ppm: package '$a' not found" >&2; exit 1; }; done
    fi
    for a in "$@"; do
      case "$a" in -*) continue ;; esac
      grep -qx "$a .*" "$have" || echo "$a $([ "$t" = pcm ] || [ "$t" = pmm ] && echo running || echo ok)" >> "$have"
    done ;;
  *:remove)
    for a in "$@"; do
      case "$a" in -*) continue ;; esac
      grep -vx "$a .*" "$have" > "$have.n" || true; mv "$have.n" "$have"
    done ;;
  *:list)
    sep="" ; printf '['
    while read -r n s; do
      case "$t" in
        ppm) printf '%s{"package":"%s","status":"%s","version":"0.1.0"}' "$sep" "$n" "$([ "$s" = gone ] && echo gone || echo installed)" ;;
        psm) printf '%s{"skill":"%s","status":"%s"}' "$sep" "$n" "$s" ;;
        pcm) printf '%s{"container":"%s","status":"%s"}' "$sep" "$n" "$s" ;;
        pmm) printf '%s{"machine":"%s","status":"%s","image":null,"address":null}' "$sep" "$n" "$s" ;;
      esac
      sep=,
    done < "$have"
    echo ']' ;;
esac
exit 0
SH
  chmod +x "$HOME/.local/bin/$1"
}

# Pre-install <name> with <tool>
have() { echo "$2 ${3:-ok}" >> "$ST/$1.have"; }

# --- the manifest --------------------------------------------------------------------------------

@test "an unknown key is 64, naming it" {
  stack lgat bad <<<'packages: [a/b]
bogus: 1'
  run "$ANFS" show lgat/bad
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown key 'bogus'"* ]]
  run "$ANFS" install -y lgat/bad </dev/null
  [ "$status" -eq 64 ]
  [ ! -s "$LOG" ]
}

@test "vaults are not a kind: a stack.yml with vaults: is 64" {
  stack lgat notes <<<'packages: [a/b]
vaults: [x/y]'
  run "$ANFS" show lgat/notes
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown key 'vaults'"* ]]
  [[ "$output" != *"vaults, "* ]]
}

@test "a status that is not the kind's is 64; a kind without status takes none" {
  stack lgat bad <<<'containers:
  - a/b: { status: installed }'
  run "$ANFS" show lgat/bad
  [ "$status" -eq 64 ]
  [[ "$output" == *"status 'installed' (running or stopped)"* ]]
  stack lgat bad2 <<<'packages:
  - a/b: { status: running }'
  run "$ANFS" show lgat/bad2
  [ "$status" -eq 64 ]
  stack lgat bad3 <<<'containers:
  - a/b: { status: running, port: 1 }'
  run "$ANFS" show lgat/bad3
  [ "$status" -eq 64 ]
  [[ "$output" == *"only status:"* ]]
}

@test "a cycle is 1, naming the chain" {
  stack lgat c1 <<<'stacks: [c2]'
  stack lgat c2 <<<'stacks: [c3]'
  stack lgat c3 <<<'stacks: [lgat/c1]'
  run "$ANFS" show lgat/c1
  [ "$status" -eq 1 ]
  [[ "$output" == *"circular stack dependency: lgat/c1 -> lgat/c2 -> lgat/c3 -> lgat/c1"* ]]
}

@test "a stack depends only on its own source or a lower-priority one" {
  stack core up <<<'stacks: [lgat/app]'
  run "$ANFS" show core/up
  [ "$status" -eq 1 ]
  [[ "$output" == *"lower-priority"* ]]
}

@test "dependency order: depth-first, each stack once, dependencies first" {
  stack core a <<<'packages: [p/a]'
  stack core b <<<'stacks: [a]
packages: [p/b]'
  stack lgat c <<<'stacks: [core/b, a]
packages: [p/c]'
  run "$ANFS" show lgat/c
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "lgat/c" ]
  [ "${lines[1]}" = $'core/a\tstacks\t-\t-\tcore/b' ]
  [ "${lines[2]}" = $'core/b\tstacks\t-\t-\tlgat/c' ]
  [ "${lines[3]}" = $'p/a\tpackages\t-\t-\tcore/a' ]
  [ "${lines[4]}" = $'p/b\tpackages\t-\t-\tcore/b' ]
  [ "${lines[5]}" = $'p/c\tpackages\t-\t-\tlgat/c' ]
}

# --- install -------------------------------------------------------------------------------------

@test "install: the tools in kind order, a kind's resources at once, then the statuses" {
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs install lgat/app (with core/base):"* ]]
  # a line per resource, as it is now that its tool ran quietly (-q), then a summary
  [[ "$output" =~ $'\n'"  stack/git "\ +installed\ +package ]]
  [[ "$output" =~ $'\n'"  core/ui "\ +installed\ +container ]]
  [[ "$output" == *"Installed lgat/app: "*" resources"* ]]
  [[ "$output" != *"== "* ]]
  run cat "$LOG"
  # packages and skills: each stack's claim (--by stack:<id>; ppm --if-missing), its closure's resources
  [ "${lines[0]}" = "ppm -q install -y --by stack:core/base --if-missing stack/git" ]
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/app --if-missing stack/git stack/ruby" ]
  [ "${lines[2]}" = "psm -q install -y --by stack:core/base core/s1" ]
  [ "${lines[3]}" = "psm -q install -y --by stack:lgat/app core/s1" ]
  [ "${lines[4]}" = "pcm -q install -y core/ui core/db" ]
  [ "${lines[5]}" = "pmm -q install -y core/vm" ]
  [ "${lines[6]}" = "pcm -q up core/ui" ]
  [ "${lines[7]}" = "pmm -q stop core/vm" ]
  [ "${#lines[@]}" -eq 8 ]
  # a record for the stack and one for what it depends on
  [ -f "$RECORDS/lgat/app.yml" ]
  [ -f "$RECORDS/core/base.yml" ]
  [ "$(yq -r '.stack + " " + .version + " " + (.build | tostring)' "$RECORDS/lgat/app.yml")" = "lgat/app 0.2.0 false" ]
  [ "$(yq -r '.resources[] | select(.resource == "stack/git") | .from' "$RECORDS/lgat/app.yml")" = core/base ]
  # claims: packages and skills have no before: (their tools record who asked)
  [ "$(yq -r '.claims' "$RECORDS/lgat/app.yml")" = true ]
  [ "$(yq -r '[.resources[] | select(.kind == "packages" or .kind == "skills") | has("before")] | unique | join(" ")' "$RECORDS/lgat/app.yml")" = false ]
}

@test "install: before is true for what was there, and never flips to false on a re-run (the claimless kinds)" {
  have pcm core/ui running
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"already installed: core/ui"* ]]
  grep -qx "pcm -q install -y core/db" "$LOG"
  b() { yq -r ".resources[] | select(.resource == \"$2\") | .before" "$RECORDS/$1.yml"; }
  [ "$(b lgat/app core/ui)" = true ]
  [ "$(b lgat/app core/db)" = false ]
  : > "$LOG"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  # nothing missing: no install but the claims (ppm and psm leave what is there), the statuses again
  not grep -q "^\(wsm\|pcm\|pmm\) install" "$LOG"
  grep -qx "ppm -q install -y --by stack:lgat/app --if-missing stack/git stack/ruby" "$LOG"
  [ "$(b lgat/app core/ui)" = true ]
  [ "$(b lgat/app core/db)" = false ]
  [ "$(yq -r '.resources | length' "$RECORDS/lgat/app.yml")" = 6 ]
}

@test "install: what another stack's record holds is not 'before'" {
  stack core one <<<'containers: [core/db]'
  run "$ANFS" install -y core/one </dev/null
  [ "$status" -eq 0 ]
  stack lgat other <<<'containers: [core/db]'
  run "$ANFS" install -y lgat/other </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '.resources[0].before' "$RECORDS/lgat/other.yml")" = false ]
}

@test "install: a tool that is not installed is 69, before anything runs" {
  rm "$HOME/.local/bin/pmm"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"ppm install core/pmm"* ]]
  [ ! -s "$LOG" ]
  [ ! -d "$RECORDS" ]
}

# pcm is not installed; ppm's install of core/pcm puts the stub in place (unless $1 is "none")
pcm_from_ppm() {
  mv "$HOME/.local/bin/pcm" "$ST/pcm.bin"
  [ "${1:-}" = none ] && return 0
  sed -i.bak '2a\
case " $* " in *" install "*" core/pcm "*) cp "$ST/pcm.bin" "$HOME/.local/bin/pcm" ;; esac
' "$HOME/.local/bin/ppm"
}

@test "install: a tool the stack's own packages install is checked after them, not before (system)" {
  pcm_from_ppm
  stack core sys <<'YML'
packages: [core/pcm, stack/git]
containers:
  - core/ui: { status: running }
YML
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y --by stack:core/sys --if-missing core/pcm stack/git" ]
  [ "${lines[1]}" = "pcm -q install -y core/ui" ]
  [ "${lines[2]}" = "pcm -q up core/ui" ]
  [ "${#lines[@]}" -eq 3 ]
  [ "$(yq -r '.resources[] | select(.resource == "core/ui") | .before' "$RECORDS/core/sys.yml")" = false ]
}

@test "install: a tool a dependent stack's packages install counts too; what it has then is 'before'" {
  pcm_from_ppm
  echo "core/ui running" > "$ST/pcm.have"
  stack core tools <<<'packages: [core/pcm]'
  stack lgat top <<'YML'
stacks: [core/tools]
containers: [core/ui, core/db]
YML
  run "$ANFS" install -y lgat/top </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y --by stack:core/tools --if-missing core/pcm" ]
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/top --if-missing core/pcm" ]
  # core/ui was there once pcm could be asked: only core/db is installed
  [ "${lines[2]}" = "pcm -q install -y core/db" ]
  [ "${#lines[@]}" -eq 3 ]
  b() { yq -r ".resources[] | select(.resource == \"$1\") | .before" "$RECORDS/lgat/top.yml"; }
  [ "$(b core/ui)" = true ]
  [ "$(b core/db)" = false ]
}

@test "install: a provided tool still missing after the packages is 69, before its kind runs" {
  pcm_from_ppm none
  stack core sys <<'YML'
packages: [core/pcm]
containers: [core/ui]
YML
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"pcm is still not installed after the packages"* ]]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y --by stack:core/sys --if-missing core/pcm" ]
  [ "${#lines[@]}" -eq 1 ]
  [ "$(yq -r '[.resources[].kind] | join(" ")' "$RECORDS/core/sys.yml")" = packages ]
}

@test "install: a provided tool whose package failed says the packages failed, not 'still not installed' (anfs-khyn run 8)" {
  # ppm's run failed as a whole (its batched apt-get on a fresh Debian host: the dpkg lock held)
  pcm_from_ppm none
  sed -i.bak '2a\
case " $* " in *" install "*) echo "ERROR: Failed to install system packages: podman" >\&2; exit 1 ;; esac
' "$HOME/.local/bin/ppm"
  stack core sys <<'YML'
packages: [core/pcm, stack/git]
containers: [core/ui]
YML
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 1 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"Failed to install system packages: podman"* ]]
  [[ "$output" == *"core/pcm"*"failed"* ]]
  [[ "$output" == *"anfs: pcm is not installed: core/pcm failed (said above), and core/sys has containers; once that is fixed, run anfs install core/sys again"* ]] ||
    { echo "$output"; return 1; }
  [[ "$output" != *"still not installed"* ]]
}

@test "install: packages that need sudo with nobody to give it (ppm 77) is 77, the ask said, nothing after (anfs-d29d)" {
  pcm_from_ppm none
  sed -i.bak '2a\
case " $* " in *" install "*) echo "ppm: Installing system packages needs sudo; ask an admin to install: podman uidmap (it needs sudo: run it in a terminal, or set SUDO_ASKPASS)" >\&2; exit 77 ;; esac
' "$HOME/.local/bin/ppm"
  stack core sys <<'YML'
packages: [core/pcm, stack/git]
skills: [core/s1]
containers: [core/ui]
YML
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 77 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"needs sudo; ask an admin to install: podman uidmap"* ]]
  [[ "$output" == *"anfs: installing core/sys needs sudo"* ]]
  [[ "$output" != *"still not installed"* ]]
  [ ! -s "$LOG" ] || { cat "$LOG"; return 1; }   # no psm, no pcm (the ppm stub exits before its log line)
}

@test "install: a provided tool does not excuse one that is not provided: 69 before anything" {
  pcm_from_ppm
  rm "$HOME/.local/bin/pmm"
  stack core sys <<'YML'
packages: [core/pcm]
containers: [core/ui]
machines: [core/vm]
YML
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"pmm is not installed"* ]]
  [ ! -s "$LOG" ]
  [ ! -d "$RECORDS" ]
}

@test "install: containers on a machine that can't run them are a warning, not a failure; partial" {
  touch "$ST/pcm.nomachine"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"pcm: this Mac has no hardware virtualization"* ]]
  [[ "$output" == *"anfs: containers need virtualization: on a host that has it, pcm up core/ui core/db"* ]]
  run cat "$LOG"
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/app --if-missing stack/git stack/ruby" ]
  [ "${lines[4]}" = "pmm -q install -y core/vm" ]
  # no pcm install, no pcm up; the other statuses still run
  not grep -q "^pcm " "$LOG"
  grep -qx "pmm -q stop core/vm" "$LOG"
  # recorded, not there: the stack is partial
  [ "$(yq -r '[.resources[] | select(.kind == "containers") | .resource] | join(" ")' "$RECORDS/lgat/app.yml")" = "core/ui core/db" ]
  run "$ANFS" list </dev/null
  [[ "$output" == *"lgat/app"$'\t'"partial"* ]]
}

@test "install: a container that fails to install is still fatal, and gets no pcm up" {
  echo core/ui > "$ST/pcm.fail"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  grep -qx "pcm -q install -y core/ui core/db" "$LOG"
  not grep -q "^pcm up" "$LOG"
  grep -qx "pmm -q stop core/vm" "$LOG"
}

@test "install: a pcm that doesn't know machine supported (not 69) installs as before" {
  # its list: nothing until its install ran, then both running (a resource not there fails)
  cat > "$HOME/.local/bin/pcm" <<'SH'
#!/bin/bash
if [ "$1" = list ]; then
  if [ -e "$ST/pcm.done" ]; then echo '[{"container":"core/ui","status":"running"},{"container":"core/db","status":"running"}]'; else echo '[]'; fi
  exit 0
fi
[ "$1" = machine ] && exit 64
[ "$2" != install ] || touch "$ST/pcm.done"
echo "pcm $*" >> "$LOG"
SH
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  grep -qx "pcm -q install -y core/ui core/db" "$LOG"
  grep -qx "pcm -q up core/ui" "$LOG"
}

@test "install --build: only ppm and psm, no status; recorded" {
  rm "$HOME/.local/bin/pmm" "$HOME/.local/bin/pcm"
  run "$ANFS" install -y --build lgat/app </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/app --if-missing stack/git stack/ruby" ]
  [ "${lines[3]}" = "psm -q install -y --by stack:lgat/app core/s1" ]
  [ "${#lines[@]}" -eq 4 ]
  [ "$(yq -r '.build' "$RECORDS/lgat/app.yml")" = true ]
  [ "$(yq -r '[.resources[].kind] | unique | join(" ")' "$RECORDS/lgat/app.yml")" = "packages skills" ]
}

@test "install: a source is 64, with the hint; -t takes only host" {
  run "$ANFS" install -y lgat </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"did you mean anfs src install lgat"* ]]
  run "$ANFS" install -y -t container:web lgat/app </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"plan 04"* ]]
  run "$ANFS" install -y -t host core/base </dev/null
  [ "$status" -eq 0 ]
}

@test "install: a failed tool leaves the record of what ran" {
  printf '#!/bin/bash\n[ "$1" = list ] && { echo "[]"; exit 0; }\necho "pcm $*" >> "$LOG"; exit 1\n' > "$HOME/.local/bin/pcm"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  [ "$(yq -r '.resources[] | select(.kind == "packages") | .resource' "$RECORDS/lgat/app.yml" | wc -l | tr -d ' ')" = 2 ]
}

@test "install: a resource its tool says installed but is not there fails the install (exit 1, N of M)" {
  # pcm install exits 0 and pcm up too, but nothing runs (anfs-p81v): the resource failed
  printf '#!/bin/bash\n[ "$1" = -q ] && shift\ncase "$1" in list) echo "[]" ;; *) echo "pcm $*" >> "$LOG" ;; esac\nexit 0\n' > "$HOME/.local/bin/pcm"
  chmod +x "$HOME/.local/bin/pcm"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"core/db"*"failed"* ]]
  [[ "$output" == *"Installed "*" of "*" resources of lgat/app"* ]]
}

@test "install: yq not on PATH says so (69), not that stack.yml is not a map (anfs-5if9)" {
  rm "$BATS_TEST_TMPDIR/tools/yq"
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"yq is required (not on PATH"* ]]
  [[ "$output" != *"not a map"* ]]
}

@test "spaces: is not a stack's (machines/08): a stack naming spaces is refused, saying wsm installs them" {
  stack lgat sp <<'YML'
spaces: [lgat/]
YML
  run "$ANFS" show lgat/sp </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"stack lgat/sp: spaces: is no longer a stack's (a space is installed with wsm install)"* ]]
}

@test "install: a container a stack no longer declares is let go of: left running, out of its record" {
  stack core sys <<'YML'
packages: [stack/git]
containers:
  - core/ui: { status: running }
YML
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '[.resources[] | select(.kind == "containers") | .resource] | join(" ")' "$RECORDS/core/sys.yml")" = core/ui ]
  # core/system 0.2.0's change: the dashboard leaves the base
  stack core sys <<<'packages: [stack/git]'
  : > "$LOG"
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs: core/sys no longer has containers core/ui: left as it is, no longer core/sys's to remove"* ]]
  not grep -q '^pcm' "$LOG"
  [ "$(yq -r '[.resources[] | select(.kind == "containers")] | length' "$RECORDS/core/sys.yml")" = 0 ]
  grep -qx 'core/ui running' "$ST/pcm.have"
  : > "$LOG"
  run "$ANFS" remove -y core/sys </dev/null
  [ "$status" -eq 0 ]
  not grep -q '^pcm' "$LOG"
}

@test "install: a package a stack no longer declares and is installed no more leaves its record; the stack is installed, not partial (anfs-khyn run 8)" {
  # lc-base's upgrade: its old record holds stack/op, which its manifest renamed stack/1password
  # and ppm upgrade's tidy cleared (no source has it)
  stack core sys <<<'packages: [stack/git, stack/op]'
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 0 ]
  stack core sys <<<'packages: [stack/git, stack/1password]'
  sed -i.bak '/^stack\/op /d' "$ST/ppm.have"
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(yq -r '[.resources[] | select(.kind == "packages") | .resource] | join(" ")' "$RECORDS/core/sys.yml")" = "stack/git stack/1password" ] ||
    { cat "$RECORDS/core/sys.yml"; return 1; }
  run "$ANFS" list </dev/null
  [[ "$output" == *"core/sys"$'\t'"installed"* ]] || { echo "$output"; return 1; }
  # one still installed keeps its claim, and its place in the record (BACKLOG)
  stack core sys <<<'packages: [stack/1password]'
  run "$ANFS" install -y core/sys </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '[.resources[] | select(.kind == "packages") | .resource] | join(" ")' "$RECORDS/core/sys.yml")" = "stack/git stack/1password" ]
}

@test "install: a stack that takes over what another record still holds records it as not there before" {
  # an old core/sys record holds core/ui; the new manifest dropped it, and lgat/bus declares it
  stack core sys <<'YML'
packages: [stack/git]
containers:
  - core/ui: { status: running }
YML
  "$ANFS" install -y core/sys </dev/null
  stack core sys <<<'packages: [stack/git]'
  stack lgat bus <<'YML'
stacks: [core/sys]
packages: [stack/nats]
containers:
  - core/ui: { status: running }
YML
  : > "$LOG"
  run "$ANFS" install -y lgat/bus </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"core/sys no longer has containers core/ui"* ]]
  [ "$(yq -r '.resources[] | select(.resource == "core/ui") | .before' "$RECORDS/lgat/bus.yml")" = false ]
  [ "$(yq -r '[.resources[] | select(.kind == "containers")] | length' "$RECORDS/core/sys.yml")" = 0 ]
  # so removing the bus's stack removes the dashboard it now holds
  : > "$LOG"
  run "$ANFS" remove -y lgat/bus </dev/null
  [ "$status" -eq 0 ]
  grep -qx "pcm remove -y core/ui" "$LOG"
}

# --- remove --------------------------------------------------------------------------------------

@test "remove: the claimless kinds this stack installed and no other record holds; ppm and psm let go; reverse order" {
  have pcm core/ui running
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  : > "$LOG"
  run "$ANFS" remove -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   containers core/ui: there before lgat/app"* ]]
  [[ "$output" == *"let go packages    ppm stack/ruby stack/git (stack:lgat/app: each removed once nobody else asks)"* ]]
  run cat "$LOG"
  [ "${lines[0]}" = "pmm remove -y core/vm" ]
  [ "${lines[1]}" = "pcm remove -y core/db" ]
  [ "${lines[2]}" = "psm remove -y --by stack:lgat/app core/s1" ]
  [ "${lines[3]}" = "ppm remove -y --by stack:lgat/app stack/ruby stack/git" ]
  [ "${#lines[@]}" -eq 4 ]
  [ ! -f "$RECORDS/lgat/app.yml" ]
  [ -f "$RECORDS/core/base.yml" ]
}

@test "remove: a resource removed by hand is skipped" {
  run "$ANFS" install -y core/base </dev/null
  "$HOME/.local/bin/psm" remove core/s1
  : > "$LOG"
  run "$ANFS" remove -y base </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   skills core/s1: already gone"* ]]
  run cat "$LOG"
  [ "$output" = "ppm remove -y --by stack:core/base stack/git" ]
  [ ! -f "$RECORDS/core/base.yml" ]
}

@test "remove: psm and ppm let go of the stack's claim only (--by stack:<id>)" {
  run "$ANFS" install -y core/base </dev/null
  : > "$LOG"
  run "$ANFS" remove -y base </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "psm remove -y --by stack:core/base core/s1" ]
  [ "${lines[1]}" = "ppm remove -y --by stack:core/base stack/git" ]
}

@test "remove: STACK_REMOVE_KEEP (implode's) keeps a package from ppm's let go" {
  run "$ANFS" install -y core/base </dev/null
  : > "$LOG"
  STACK_REMOVE_KEEP="packages|stack/git" run "$ANFS" remove -y base </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   packages stack/git: removed last"* ]]
  not grep -q "^ppm remove" "$LOG"
}

@test "a record from before claims is migrated once: before: false is the stack's alone, true keeps the person's" {
  have ppm stack/git
  have ppm stack/ruby
  have psm core/s1
  mkdir -p "$RECORDS/lgat"
  cat > "$RECORDS/lgat/old.yml" <<'YML'
stack: lgat/old
version: "0.1.0"
installed_at: 2026-10-24T04:51:27Z
build: false
resources:
  - { kind: packages, resource: "stack/git", from: "lgat/old", before: true }
  - { kind: packages, resource: "stack/ruby", from: "lgat/old", before: false }
  - { kind: packages, resource: "stack/gone", from: "lgat/old", before: false }
  - { kind: skills, resource: "core/s1", from: "lgat/old", before: true }
  - { kind: containers, resource: "core/db", from: "lgat/old", before: true }
YML
  stack lgat old <<<'packages: [stack/git]'
  run "$ANFS" remove -y lgat/old </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "PPM_MISSING_BY=none ppm install -y --by stack:lgat/old --if-missing stack/ruby" ]
  [ "${lines[1]}" = "ppm install -y --by stack:lgat/old --if-missing stack/git" ]
  [ "${lines[2]}" = "psm install -y core/s1" ]
  [ "${lines[3]}" = "psm install -y --by stack:lgat/old core/s1" ]
  # psm 0.2's bare stack claim: dropped by anfs (psm reads nothing into a label)
  [ "${lines[4]}" = "psm remove -y --by stack core/s1" ]
  # then the remove, from the migrated record: a let go for each, the container kept (before)
  grep -qx "ppm remove -y --by stack:lgat/old stack/ruby stack/git" "$LOG"
  not grep -q "pcm remove" "$LOG"
}

@test "migration: a claimed package no source has any more (gone) is skipped with a warning; the migration completes (anfs-9q1t)" {
  have ppm stack/git
  have ppm stack/op gone
  mkdir -p "$RECORDS/rws"
  printf 'stack: rws/backplane
version: "0.1.0"
build: false
resources:
  - { kind: packages, resource: "stack/git", from: "rws/backplane", before: true }
  - { kind: packages, resource: "stack/op", from: "rws/backplane", before: false }
' > "$RECORDS/rws/backplane.yml"
  run "$ANFS" install -y core/base </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"rws/backplane claims stack/op, which no source has any more: skipped"* ]]
  [[ "$output" != *"not migrated yet"* ]]
  grep -qx "ppm install -y --by stack:rws/backplane --if-missing stack/git" "$LOG"
  not grep -q "install.*stack/op" "$LOG"
  [ "$(yq -r '.claims' "$RECORDS/rws/backplane.yml")" = true ]
  # once: the next run does not migrate it again
  : > "$LOG"
  run "$ANFS" install -y core/base </dev/null
  [[ "$output" != *"stack/op"* ]]
}

@test "migration: the record is rewritten with claims: true and no before: for packages and skills" {
  have ppm stack/git
  mkdir -p "$RECORDS/core"
  printf 'stack: core/base
version: "0.1.0"
build: false
resources:
  - { kind: packages, resource: "stack/git", from: "core/base", before: true }
  - { kind: containers, resource: "core/db", from: "core/base", before: true }
' > "$RECORDS/core/base.yml"
  run "$ANFS" install -y core/base </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '.claims' "$RECORDS/core/base.yml")" = true ]
  [ "$(yq -r '.resources[] | select(.resource == "stack/git") | has("before")' "$RECORDS/core/base.yml")" = false ]
  : > "$LOG"
  run "$ANFS" install -y core/base </dev/null
  not grep -q "migrated\|PPM_MISSING_BY" "$LOG"
}

@test "remove: a stack that is not installed is 1" {
  run "$ANFS" remove -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"not installed"* ]]
}

# --- list, show, path ----------------------------------------------------------------------------

@test "list: every stack, installed, partial or -" {
  run "$ANFS" list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'lgat/app\t-\t0.2.0' ]
  [ "${lines[1]}" = $'core/base\t-\t0.1.0' ]
  "$ANFS" install -y core/base </dev/null >/dev/null
  run "$ANFS" ls
  [ "${lines[1]}" = $'core/base\tinstalled\t0.1.0' ]
  "$HOME/.local/bin/ppm" remove stack/git
  ANFS_TABLE= run "$ANFS" list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.stack == "core/base") | .status' <<< "$output")" = partial ]
  [ "$(yq -p json -r '.[] | select(.stack == "lgat/app") | .status' <<< "$output")" = null ]
  [ "$(yq -p json -r '.[0] | keys | join(" ")' <<< "$output")" = "stack status version" ]
}

@test "list on a terminal: the header" {
  ANFS_TABLE=aligned run "$ANFS" list
  [[ "${lines[0]}" == "STACK"*"STATUS"*"VERSION" ]]
}

@test "show: declared and actual, who brought it in; --json keys" {
  have pcm core/ui stopped
  run "$ANFS" show app
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "lgat/app 0.2.0: the app" ]
  [[ "$output" == *$'core/ui\tcontainers\trunning\tstopped\tlgat/app'* ]]
  [[ "$output" == *$'core/s1\tskills\t-\t-\tcore/base'* ]]
  ANFS_TABLE= run "$ANFS" show --json lgat/app
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[0] | keys | join(" ")' <<< "$output")" = "resource kind declared actual from" ]
  [ "$(yq -p json -r '.[] | select(.resource == "core/ui") | .actual' <<< "$output")" = stopped ]
}

@test "path: the stack's directory" {
  run "$ANFS" path base
  [ "$status" -eq 0 ]
  [ "$output" = "$SOURCES/core/stacks/base" ]
}

@test "src list shows stacks in PROVIDES" {
  ANFS_TABLE= run "$ANFS" src list --json
  [ "$status" -eq 0 ]
  [[ "$(yq -p json -r '.[] | select(.source == "core") | .provides | join(" ")' <<< "$output")" == *stacks* ]]
}

@test "src list shows isos in PROVIDES: a source's isos/ is anfs's, no tool's" {
  mkdir -p "$SOURCES/core/isos"
  : > "$SOURCES/core/isos/isos.yml"
  ANFS_TABLE= run "$ANFS" src list --json
  [ "$status" -eq 0 ]
  [[ " $(yq -p json -r '.[] | select(.source == "core") | .provides | join(" ")' <<< "$output") " == *" isos "* ]]
  [[ " $(yq -p json -r '.[] | select(.source == "lgat") | .provides | join(" ")' <<< "$output") " != *" isos "* ]]
}

@test "install and remove both ask: a stack is a group" {
  run "$ANFS" install lgat/app </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y"* ]]
  [ ! -s "$LOG" ]
  run "$ANFS" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  grep -qx "ppm -q install -y --by stack:lgat/app --if-missing stack/git stack/ruby" "$LOG"
  run "$ANFS" install --help
  [[ "$output" == *"--yes"* ]]
  : > "$LOG"
  run "$ANFS" remove lgat/app </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y"* ]]
  [ ! -s "$LOG" ]
}

@test "src remove asks before taking a source off the list" {
  printf 'sources:\n  mine: {url: file:///x/mine.git}\n' > "$HOME/.config/anfs/sources.yml"
  run "$ANFS" src remove mine </dev/null
  [ "$status" -eq 77 ]
  grep -q '^  mine:' "$HOME/.config/anfs/sources.yml"
  run "$ANFS" src rm -y mine </dev/null
  [ "$status" -eq 0 ]
  not grep -q 'mine' "$HOME/.config/anfs/sources.yml"
}

# --- anfs src install ----------------------------------------------------------------------------

@test "src install: several sources' spaces go to one wsm install" {
  mkdir -p "$SOURCES/core/spaces" "$SOURCES/lgat/spaces"
  run "$ANFS" src install -y lgat core </dev/null
  [ "$status" -eq 0 ]
  run grep '^wsm' "$LOG"
  [ "$output" = "wsm -q install -y lgat/ core/" ]
}

@test "src install: every resource of a source, tool by tool" {
  mkdir -p "$SOURCES/core/skills"
  run "$ANFS" src install -y core </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y core/" ]
  [ "${lines[1]}" = "psm -q install -y core/" ]
  : > "$LOG"
  # a whole source: asked about
  run "$ANFS" src install core </dev/null
  [ "$status" -eq 77 ]
  [ ! -s "$LOG" ]
  run "$ANFS" src install -y core/x </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"src install takes whole sources"* ]]
}

