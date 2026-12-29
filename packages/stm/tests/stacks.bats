#!/usr/bin/env bats
# stm's stacks (lib/anfs/stacks.sh): the manifest, list, show, install, remove, path, and
# `anfs source install`. The real anfs in a temp $HOME; ppm, psm, wsm, pcm and pmm are stubs that log
# their argv and keep what they "installed" in a file, which their `list --json` answers from.
# Run: bats packages/stm/tests/stacks.bats

load ../../core/tests/not
load ../../core/tests/distro
load ../../core/tests/kinds

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  STM="$packages/../distro/bin/stm"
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
  unset ANFS_PPM_STATE_HOME ANFS_PCM_STATE_HOME ANFS_PMM_STATE_HOME ANFS_PSM_STATE_HOME ANFS_WSM_STATE_HOME ANFS_STATE_HOME
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 ST LOG
  : > "$LOG"

  # the organisations lgat and acme, their default sources checked out at sources/<org>/anfs; lgat
  # before acme: lgat is the higher priority, so it may depend on acme and not the reverse
  printf 'organizations:\n  lgat: {resolve: auto}\n  acme: {resolve: auto}\n' > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$SOURCES/lgat/anfs/packages" "$SOURCES/acme/anfs/packages"

  for t in ppm psm wsm pcm pmm; do stub "$t"; done
  stub_distro
  seed_kinds
  printf 'lgat/main/tech\nlgat/main/org\n' > "$ST/wsm.spaces"

  stack acme base <<'YML'
version: 0.1.0
description: the base
packages: [anfs/git]
skills: [acme/s1]
YML
  stack lgat app <<'YML'
version: 0.2.0
description: the app
stacks: [acme/base]
packages: [anfs/ruby]
skills: [acme/s1]
containers:
  - acme/ui: { status: running }
  - acme/db
machines:
  - acme/vm: { status: stopped }
YML
}

# stacks/<name>/stack.yml in organisation <org>'s default source, from stdin
stack() {
  mkdir -p "$SOURCES/$1/anfs/stacks/$2"
  cat > "$SOURCES/$1/anfs/stacks/$2/stack.yml"
}

# A tool stub: logs "<tool> <argv>"; install and remove keep $ST/<tool>.have ("name status" lines),
# list --json prints it with the tool's keys. wsm's spaces are $ST/wsm.spaces (ids); a prefix
# (lgat/) installs or removes every one under it, and list prints each, null when not installed.
stub() {
  cat > "$HOME/.local/bin/$1" <<'SH'
#!/usr/bin/env bash
t="${0##*/}" have="$ST/${0##*/}.have"
touch "$have"
case "$*" in *--json*|"machine show") ;; *) echo "${_PPM_MISSING_BY:+_PPM_MISSING_BY=$_PPM_MISSING_BY }$t $*" >> "$LOG" ;; esac
# -q: anfs runs each tool quietly (a global flag, before the command)
[ "${1:-}" != -q ] || shift
cmd="$1"; shift
# --by <claim> is who asks (ppm, psm) and --if-missing how (ppm): not resources
by=""; args=(); while [ $# -gt 0 ]; do case "$1" in --by) by="$2"; shift 2 ;; --if-missing) shift ;; *) args+=("$1"); shift ;; esac; done
set -- "${args[@]}"
# help: the tools whose remove takes -n say so (ppm's and pcm's do); remove -n is a plan only
if [ "$cmd" = help ]; then case "$t" in ppm|pcm) echo "  -n, --dry-run" ;; esac; exit 0; fi
if [ "$cmd" = remove ] || [ "$cmd" = install ]; then for a in "$@"; do [ "$a" != -n ] || { echo "$t: its plan"; exit 0; }; done; fi
# the migration drops psm 0.2's bare stack claim after the named one is added: the skill stays
[ "$t:$cmd:$by" != psm:remove:stack ] || exit 0
# pcm: $ST/pcm.nomachine is a Mac VM (69); $ST/pcm.fail names containers whose install fails
if [ "$t:$cmd ${1:-}" = "pcm:machine show" ]; then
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
  run "$STM" show lgat/bad
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown key 'bogus'"* ]]
  run "$STM" install -y lgat/bad </dev/null
  [ "$status" -eq 64 ]
  [ ! -s "$LOG" ]
}

@test "a kind a stack's package declares, not installed yet, is known: its meta.kinds as ppm gives it" {
  mkdir -p "$SOURCES/acme/anfs/packages/widgety"
  echo 'version: 0.1.0' > "$SOURCES/acme/anfs/packages/widgety/package.yml"
  stack lgat w <<<'packages: [acme/widgety]
widgets: [acme/w1]'
  run "$STM" show lgat/w
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown key 'widgets'"* ]]
  # ppm list --all --meta kinds --json: the package's declaration, matched by its directory
  P="$(cd -P "$SOURCES/acme/anfs/packages/widgety" && pwd)" yq -n -o json -I=0 \
    '[{"package": "acme/widgety", "status": null, "dir": strenv(P), "value": "[{\"name\":\"widgets\",\"tool\":\"widgety\",\"stack\":{\"have\":\"list\"}}]"}]' > "$ST/ppm.kinds"
  sed -i.bak '2a\
case "$*" in "list --all --meta kinds --json") cat "$ST/ppm.kinds"; exit 0 ;; esac
' "$HOME/.local/bin/ppm"
  run "$STM" show lgat/w
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/w1"* ]]
}

@test "vaults are not a kind: a stack.yml with vaults: is 64" {
  stack lgat notes <<<'packages: [a/b]
vaults: [x/y]'
  run "$STM" show lgat/notes
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown key 'vaults'"* ]]
  [[ "$output" != *"vaults, "* ]]
}

@test "a status that is not the kind's is 64; a kind without status takes none" {
  stack lgat bad <<<'containers:
  - a/b: { status: installed }'
  run "$STM" show lgat/bad
  [ "$status" -eq 64 ]
  [[ "$output" == *"status 'installed' (running or stopped)"* ]]
  stack lgat bad2 <<<'packages:
  - a/b: { status: running }'
  run "$STM" show lgat/bad2
  [ "$status" -eq 64 ]
  stack lgat bad3 <<<'containers:
  - a/b: { status: running, port: 1 }'
  run "$STM" show lgat/bad3
  [ "$status" -eq 64 ]
  [[ "$output" == *"only status:"* ]]
}

@test "a cycle is 1, naming the chain" {
  stack lgat c1 <<<'stacks: [c2]'
  stack lgat c2 <<<'stacks: [c3]'
  stack lgat c3 <<<'stacks: [lgat/c1]'
  run "$STM" show lgat/c1
  [ "$status" -eq 1 ]
  [[ "$output" == *"circular stack dependency: lgat/c1 -> lgat/c2 -> lgat/c3 -> lgat/c1"* ]]
}

@test "a stack depends only on its own source or a lower-priority one" {
  stack acme up <<<'stacks: [lgat/app]'
  run "$STM" show acme/up
  [ "$status" -eq 1 ]
  [[ "$output" == *"lower-priority"* ]]
}

@test "a stack depends on any of its own organisation's sources, a higher one too (ppm's rule; 9e6ff27d)" {
  # acme's sources kernel, then extensions: kernel is the higher, as the base is anfs's
  printf 'organizations:\n  lgat: {resolve: auto}\n  acme:\n    resolve: auto\n    sources:\n      kernel: {}\n      extensions: {}\n' > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$SOURCES/acme/kernel/stacks/system" "$SOURCES/acme/extensions/stacks/lab"
  printf 'packages: [acme/core]\n' > "$SOURCES/acme/kernel/stacks/system/stack.yml"
  printf 'stacks: [acme/system, base]\npackages: [acme/tool]\n' > "$SOURCES/acme/extensions/stacks/lab/stack.yml"
  run "$STM" show acme/lab
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = $'acme/system\tstacks\t-\t-\tacme/lab' ]
  [ "${lines[2]}" = $'acme/base\tstacks\t-\t-\tacme/lab' ]
  # another organisation's higher source is still refused
  stack acme up <<<'stacks: [lgat/app]'
  run "$STM" show acme/up
  [ "$status" -eq 1 ]
  [[ "$output" == *"lower-priority"* ]]
}

@test "dependency order: depth-first, each stack once, dependencies first" {
  stack acme a <<<'packages: [p/a]'
  stack acme b <<<'stacks: [a]
packages: [p/b]'
  stack lgat c <<<'stacks: [acme/b, a]
packages: [p/c]'
  run "$STM" show lgat/c
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "lgat/c" ]
  [ "${lines[1]}" = $'acme/a\tstacks\t-\t-\tacme/b' ]
  [ "${lines[2]}" = $'acme/b\tstacks\t-\t-\tlgat/c' ]
  [ "${lines[3]}" = $'p/a\tpackages\t-\t-\tacme/a' ]
  [ "${lines[4]}" = $'p/b\tpackages\t-\t-\tacme/b' ]
  [ "${lines[5]}" = $'p/c\tpackages\t-\t-\tlgat/c' ]
}

# --- install -------------------------------------------------------------------------------------

@test "install: the tools in kind order, a kind's resources at once, then the statuses" {
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"stm install lgat/app (with acme/base):"* ]]
  # a line per resource, as it is now that its tool ran quietly (-q), then a summary
  [[ "$output" =~ $'\n'"  anfs/git "\ +installed\ +package ]]
  [[ "$output" =~ $'\n'"  acme/ui "\ +installed\ +container ]]
  [[ "$output" == *"Installed lgat/app: "*" resources"* ]]
  [[ "$output" != *"== "* ]]
  run cat "$LOG"
  # packages and skills: each stack's claim (--by stack:<id>; ppm --if-missing), its closure's resources
  [ "${lines[0]}" = "ppm -q install -y --by stack:acme/base --if-missing anfs/git" ]
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/app --if-missing anfs/git anfs/ruby" ]
  [ "${lines[2]}" = "psm -q install -y --by stack:acme/base acme/s1" ]
  [ "${lines[3]}" = "psm -q install -y --by stack:lgat/app acme/s1" ]
  [ "${lines[4]}" = "pcm -q install -y acme/ui acme/db" ]
  [ "${lines[5]}" = "pmm -q install -y acme/vm" ]
  [ "${lines[6]}" = "pcm -q up acme/ui" ]
  [ "${lines[7]}" = "pmm -q down acme/vm" ]
  [ "${#lines[@]}" -eq 8 ]
  # a record for the stack and one for what it depends on
  [ -f "$RECORDS/lgat/app.yml" ]
  [ -f "$RECORDS/acme/base.yml" ]
  [ "$(yq -r '.stack + " " + .version + " " + (.build | tostring)' "$RECORDS/lgat/app.yml")" = "lgat/app 0.2.0 false" ]
  [ "$(yq -r '.resources[] | select(.resource == "anfs/git") | .from' "$RECORDS/lgat/app.yml")" = acme/base ]
  # claims: packages and skills have no before: (their tools record who asked)
  [ "$(yq -r '.claims' "$RECORDS/lgat/app.yml")" = true ]
  [ "$(yq -r '[.resources[] | select(.kind == "packages" or .kind == "skills") | has("before")] | unique | join(" ")' "$RECORDS/lgat/app.yml")" = false ]
}

@test "install -n: the plan, then each tool's own install -n where it has one; no record, nothing installed" {
  run "$STM" install -n lgat/app </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"stm install lgat/app (with acme/base):"* ]]
  [[ "$output" == *"== ppm install -n anfs/git anfs/ruby"*"ppm: its plan"* ]]
  [[ "$output" == *"== pcm install -n acme/ui acme/db"*"pcm: its plan"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  run grep -v ' help install$' "$LOG"
  [ "${lines[0]}" = "ppm install -n anfs/git anfs/ruby" ]
  [ "${lines[1]}" = "pcm install -n acme/ui acme/db" ]
  [ "${#lines[@]}" -eq 2 ]
  [ ! -e "$RECORDS/lgat/app.yml" ] && [ ! -e "$RECORDS/acme/base.yml" ]
}

@test "install: before is true for what was there, and never flips to false on a re-run (the claimless kinds)" {
  have pcm acme/ui running
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"already installed: acme/ui"* ]]
  grep -qx "pcm -q install -y acme/db" "$LOG"
  b() { yq -r ".resources[] | select(.resource == \"$2\") | .before" "$RECORDS/$1.yml"; }
  [ "$(b lgat/app acme/ui)" = true ]
  [ "$(b lgat/app acme/db)" = false ]
  : > "$LOG"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  # nothing missing: no install but the claims (ppm and psm leave what is there), the statuses again
  not grep -q "^\(wsm\|pcm\|pmm\) install" "$LOG"
  grep -qx "ppm -q install -y --by stack:lgat/app --if-missing anfs/git anfs/ruby" "$LOG"
  [ "$(b lgat/app acme/ui)" = true ]
  [ "$(b lgat/app acme/db)" = false ]
  [ "$(yq -r '.resources | length' "$RECORDS/lgat/app.yml")" = 6 ]
}

@test "install: what another stack's record holds is not 'before'" {
  stack acme one <<<'containers: [acme/db]'
  run "$STM" install -y acme/one </dev/null
  [ "$status" -eq 0 ]
  stack lgat other <<<'containers: [acme/db]'
  run "$STM" install -y lgat/other </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '.resources[0].before' "$RECORDS/lgat/other.yml")" = false ]
}

@test "install: a tool that is not installed is 69, before anything runs" {
  rm "$HOME/.local/bin/pmm"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"ppm install anfs/pmm"* ]]
  [ ! -s "$LOG" ]
  [ ! -d "$RECORDS" ]
}

# pcm is not installed; ppm's install of acme/pcm puts the stub in place (unless $1 is "none")
pcm_from_ppm() {
  mv "$HOME/.local/bin/pcm" "$ST/pcm.bin"
  [ "${1:-}" = none ] && return 0
  sed -i.bak '2a\
case " $* " in *" install "*" acme/pcm "*) cp "$ST/pcm.bin" "$HOME/.local/bin/pcm" ;; esac
' "$HOME/.local/bin/ppm"
}

@test "install: a tool the stack's own packages install is checked after them, not before (system)" {
  pcm_from_ppm
  stack acme sys <<'YML'
packages: [acme/pcm, anfs/git]
containers:
  - acme/ui: { status: running }
YML
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y --by stack:acme/sys --if-missing acme/pcm anfs/git" ]
  [ "${lines[1]}" = "pcm -q install -y acme/ui" ]
  [ "${lines[2]}" = "pcm -q up acme/ui" ]
  [ "${#lines[@]}" -eq 3 ]
  [ "$(yq -r '.resources[] | select(.resource == "acme/ui") | .before' "$RECORDS/acme/sys.yml")" = false ]
}

@test "install: a tool a dependent stack's packages install counts too; what it has then is 'before'" {
  pcm_from_ppm
  echo "acme/ui running" > "$ST/pcm.have"
  stack acme tools <<<'packages: [acme/pcm]'
  stack lgat top <<'YML'
stacks: [acme/tools]
containers: [acme/ui, acme/db]
YML
  run "$STM" install -y lgat/top </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y --by stack:acme/tools --if-missing acme/pcm" ]
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/top --if-missing acme/pcm" ]
  # acme/ui was there once pcm could be asked: only acme/db is installed
  [ "${lines[2]}" = "pcm -q install -y acme/db" ]
  [ "${#lines[@]}" -eq 3 ]
  b() { yq -r ".resources[] | select(.resource == \"$1\") | .before" "$RECORDS/lgat/top.yml"; }
  [ "$(b acme/ui)" = true ]
  [ "$(b acme/db)" = false ]
}

@test "install: a provided tool still missing after the packages is 69, before its kind runs" {
  pcm_from_ppm none
  stack acme sys <<'YML'
packages: [acme/pcm]
containers: [acme/ui]
YML
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"pcm is still not installed after the packages"* ]]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y --by stack:acme/sys --if-missing acme/pcm" ]
  [ "${#lines[@]}" -eq 1 ]
  [ "$(yq -r '[.resources[].kind] | join(" ")' "$RECORDS/acme/sys.yml")" = packages ]
}

@test "install: a provided tool whose package failed says the packages failed, not 'still not installed' (anfs-khyn run 8)" {
  # ppm's run failed as a whole (its batched apt-get on a fresh Debian host: the dpkg lock held)
  pcm_from_ppm none
  sed -i.bak '2a\
case " $* " in *" install "*) echo "ERROR: Failed to install system packages: podman" >\&2; exit 1 ;; esac
' "$HOME/.local/bin/ppm"
  stack acme sys <<'YML'
packages: [acme/pcm, anfs/git]
containers: [acme/ui]
YML
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 1 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"Failed to install system packages: podman"* ]]
  [[ "$output" == *"acme/pcm"*"failed"* ]]
  [[ "$output" == *"stm: pcm is not installed: acme/pcm failed (said above), and acme/sys has containers; once that is fixed, run stm install acme/sys again"* ]] ||
    { echo "$output"; return 1; }
  [[ "$output" != *"still not installed"* ]]
}

@test "install: packages that need sudo with nobody to give it (ppm 77) is 77, the ask said, nothing after (anfs-d29d)" {
  pcm_from_ppm none
  sed -i.bak '2a\
case " $* " in *" install "*) echo "ppm: Installing system packages needs sudo; ask an admin to install: podman uidmap (it needs sudo: run it in a terminal, or set SUDO_ASKPASS)" >\&2; exit 77 ;; esac
' "$HOME/.local/bin/ppm"
  stack acme sys <<'YML'
packages: [acme/pcm, anfs/git]
skills: [acme/s1]
containers: [acme/ui]
YML
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 77 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"needs sudo; ask an admin to install: podman uidmap"* ]]
  [[ "$output" == *"stm: installing acme/sys needs sudo"* ]]
  [[ "$output" != *"still not installed"* ]]
  [ ! -s "$LOG" ] || { cat "$LOG"; return 1; }   # no psm, no pcm (the ppm stub exits before its log line)
}

@test "install: a provided tool does not excuse one that is not provided: 69 before anything" {
  pcm_from_ppm
  rm "$HOME/.local/bin/pmm"
  stack acme sys <<'YML'
packages: [acme/pcm]
containers: [acme/ui]
machines: [acme/vm]
YML
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"pmm is not installed"* ]]
  [ ! -s "$LOG" ]
  [ ! -d "$RECORDS" ]
}

@test "install: containers on a machine that can't run them are a warning, not a failure; partial" {
  touch "$ST/pcm.nomachine"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"pcm: this Mac has no hardware virtualization"* ]]
  [[ "$output" == *"stm: containers cannot run on this machine (pcm machine show said why): on a host that can, pcm up acme/ui acme/db"* ]]
  run cat "$LOG"
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/app --if-missing anfs/git anfs/ruby" ]
  [ "${lines[4]}" = "pmm -q install -y acme/vm" ]
  # no pcm install, no pcm up; the other statuses still run
  not grep -q "^pcm " "$LOG"
  grep -qx "pmm -q down acme/vm" "$LOG"
  # recorded, not there: the stack is partial
  [ "$(yq -r '[.resources[] | select(.kind == "containers") | .resource] | join(" ")' "$RECORDS/lgat/app.yml")" = "acme/ui acme/db" ]
  run "$STM" list </dev/null
  [[ "$output" == *"lgat/app"$'\t'"partial"* ]]
}

@test "install: a container that fails to install is still fatal, and gets no pcm up" {
  echo acme/ui > "$ST/pcm.fail"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  grep -qx "pcm -q install -y acme/ui acme/db" "$LOG"
  not grep -q "^pcm up" "$LOG"
  grep -qx "pmm -q down acme/vm" "$LOG"
}

@test "install: a pcm that doesn't know machine show (not 69) installs as before" {
  # its list: nothing until its install ran, then both running (a resource not there fails)
  cat > "$HOME/.local/bin/pcm" <<'SH'
#!/usr/bin/env bash
if [ "$1" = list ]; then
  if [ -e "$ST/pcm.done" ]; then echo '[{"container":"acme/ui","status":"running"},{"container":"acme/db","status":"running"}]'; else echo '[]'; fi
  exit 0
fi
[ "$1" = machine ] && exit 64
[ "$2" != install ] || touch "$ST/pcm.done"
echo "pcm $*" >> "$LOG"
SH
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  grep -qx "pcm -q install -y acme/ui acme/db" "$LOG"
  grep -qx "pcm -q up acme/ui" "$LOG"
}

@test "install --build: only ppm and psm, no status; recorded" {
  rm "$HOME/.local/bin/pmm" "$HOME/.local/bin/pcm"
  run "$STM" install -y --build lgat/app </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[1]}" = "ppm -q install -y --by stack:lgat/app --if-missing anfs/git anfs/ruby" ]
  [ "${lines[3]}" = "psm -q install -y --by stack:lgat/app acme/s1" ]
  [ "${#lines[@]}" -eq 4 ]
  [ "$(yq -r '.build' "$RECORDS/lgat/app.yml")" = true ]
  [ "$(yq -r '[.resources[].kind] | unique | join(" ")' "$RECORDS/lgat/app.yml")" = "packages skills" ]
}

@test "install: a source is 64, with the hint; -t takes only host" {
  run "$STM" install -y lgat </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"did you mean anfs source install lgat"* ]]
  run "$STM" install -y -t container:web lgat/app </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"plan 04"* ]]
  run "$STM" install -y -t host acme/base </dev/null
  [ "$status" -eq 0 ]
}

@test "install: a failed tool leaves the record of what ran" {
  printf '#!/usr/bin/env bash\n[ "$1" = list ] && { echo "[]"; exit 0; }\necho "pcm $*" >> "$LOG"; exit 1\n' > "$HOME/.local/bin/pcm"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  [ "$(yq -r '.resources[] | select(.kind == "packages") | .resource' "$RECORDS/lgat/app.yml" | wc -l | tr -d ' ')" = 2 ]
}

@test "install: a resource its tool says installed but is not there fails the install (exit 1, N of M)" {
  # pcm install exits 0 and pcm up too, but nothing runs (anfs-p81v): the resource failed
  printf '#!/usr/bin/env bash\n[ "$1" = -q ] && shift\ncase "$1" in list) echo "[]" ;; *) echo "pcm $*" >> "$LOG" ;; esac\nexit 0\n' > "$HOME/.local/bin/pcm"
  chmod +x "$HOME/.local/bin/pcm"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/db"*"failed"* ]]
  [[ "$output" == *"Installed "*" of "*" resources of lgat/app"* ]]
}

@test "install: yq not on PATH says so (69), not that stack.yml is not a map (anfs-5if9)" {
  rm "$BATS_TEST_TMPDIR/tools/yq"
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 69 ]
  [[ "$output" == *"yq is required (not on PATH"* ]]
  [[ "$output" != *"not a map"* ]]
}

@test "spaces: is not a stack's (machines/08): a stack naming spaces is refused, saying wsm installs them" {
  stack lgat sp <<'YML'
spaces: [lgat/]
YML
  run "$STM" show lgat/sp </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"stack lgat/sp: spaces: is no longer a stack's (a space is installed with wsm install)"* ]]
}

@test "install: a container a stack no longer declares is let go of: left running, out of its record" {
  stack acme sys <<'YML'
packages: [anfs/git]
containers:
  - acme/ui: { status: running }
YML
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '[.resources[] | select(.kind == "containers") | .resource] | join(" ")' "$RECORDS/acme/sys.yml")" = acme/ui ]
  # acme/system 0.2.0's change: the dashboard leaves the base
  stack acme sys <<<'packages: [anfs/git]'
  : > "$LOG"
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"stm: acme/sys no longer has containers acme/ui: left as it is, no longer acme/sys's to remove"* ]]
  not grep -q '^pcm' "$LOG"
  [ "$(yq -r '[.resources[] | select(.kind == "containers")] | length' "$RECORDS/acme/sys.yml")" = 0 ]
  grep -qx 'acme/ui running' "$ST/pcm.have"
  : > "$LOG"
  run "$STM" remove -y acme/sys </dev/null
  [ "$status" -eq 0 ]
  not grep -q '^pcm' "$LOG"
}

@test "install: a package a stack no longer declares and is installed no more leaves its record; the stack is installed, not partial (anfs-khyn run 8)" {
  # lc-base's upgrade: its old record holds anfs/widget-old, which its manifest renamed anfs/widget
  # and ppm upgrade's tidy cleared (no source has it)
  stack acme sys <<<'packages: [anfs/git, anfs/widget-old]'
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 0 ]
  stack acme sys <<<'packages: [anfs/git, anfs/widget]'
  sed -i.bak '/^anfs\/widget-old /d' "$ST/ppm.have"
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(yq -r '[.resources[] | select(.kind == "packages") | .resource] | join(" ")' "$RECORDS/acme/sys.yml")" = "anfs/git anfs/widget" ] ||
    { cat "$RECORDS/acme/sys.yml"; return 1; }
  run "$STM" list </dev/null
  [[ "$output" == *"acme/sys"$'\t'"installed"* ]] || { echo "$output"; return 1; }
  # one still installed keeps its claim, and its place in the record (BACKLOG)
  stack acme sys <<<'packages: [anfs/widget]'
  run "$STM" install -y acme/sys </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '[.resources[] | select(.kind == "packages") | .resource] | join(" ")' "$RECORDS/acme/sys.yml")" = "anfs/git anfs/widget" ]
}

@test "install: a stack that takes over what another record still holds records it as not there before" {
  # an old acme/sys record holds acme/ui; the new manifest dropped it, and lgat/bus declares it
  stack acme sys <<'YML'
packages: [anfs/git]
containers:
  - acme/ui: { status: running }
YML
  "$STM" install -y acme/sys </dev/null
  stack acme sys <<<'packages: [anfs/git]'
  stack lgat bus <<'YML'
stacks: [acme/sys]
packages: [anfs/nats]
containers:
  - acme/ui: { status: running }
YML
  : > "$LOG"
  run "$STM" install -y lgat/bus </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/sys no longer has containers acme/ui"* ]]
  [ "$(yq -r '.resources[] | select(.resource == "acme/ui") | .before' "$RECORDS/lgat/bus.yml")" = false ]
  [ "$(yq -r '[.resources[] | select(.kind == "containers")] | length' "$RECORDS/acme/sys.yml")" = 0 ]
  # so removing the bus's stack removes the dashboard it now holds
  : > "$LOG"
  run "$STM" remove -y lgat/bus </dev/null
  [ "$status" -eq 0 ]
  grep -qx "pcm remove -y acme/ui" "$LOG"
}

# --- remove --------------------------------------------------------------------------------------

@test "remove: the claimless kinds this stack installed and no other record holds; ppm and psm let go; reverse order" {
  have pcm acme/ui running
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  : > "$LOG"
  run "$STM" remove -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   containers acme/ui: there before lgat/app"* ]]
  [[ "$output" == *"let go packages    ppm anfs/ruby anfs/git (stack:lgat/app: each removed once nobody else asks)"* ]]
  run cat "$LOG"
  [ "${lines[0]}" = "pmm remove -y acme/vm" ]
  [ "${lines[1]}" = "pcm remove -y acme/db" ]
  [ "${lines[2]}" = "psm remove -y --by stack:lgat/app acme/s1" ]
  [ "${lines[3]}" = "ppm remove -y --by stack:lgat/app anfs/ruby anfs/git" ]
  [ "${#lines[@]}" -eq 4 ]
  [ ! -f "$RECORDS/lgat/app.yml" ]
  [ -f "$RECORDS/acme/base.yml" ]
}

@test "remove -n: the plan, then each tool's own plan where its remove takes -n; nothing changed" {
  have pcm acme/ui running
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  : > "$LOG"
  before=$(cat "$ST"/*.have "$RECORDS"/*/*.yml)
  run "$STM" remove -n lgat/app </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"let go packages    ppm anfs/ruby anfs/git"* ]]
  [[ "$output" == *"== ppm remove -n --by stack:lgat/app anfs/ruby anfs/git"*"ppm: its plan"* ]]
  [[ "$output" == *"== pcm remove -n acme/db"*"pcm: its plan"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  run grep -v ' help remove$' "$LOG"
  [ "${lines[0]}" = "pcm remove -n acme/db" ]
  [ "${lines[1]}" = "ppm remove -n --by stack:lgat/app anfs/ruby anfs/git" ]
  [ "${#lines[@]}" -eq 2 ]
  [ "$(cat "$ST"/*.have "$RECORDS"/*/*.yml)" = "$before" ]
}

@test "remove: a resource removed by hand is skipped" {
  run "$STM" install -y acme/base </dev/null
  "$HOME/.local/bin/psm" remove acme/s1
  : > "$LOG"
  run "$STM" remove -y base </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   skills acme/s1: already gone"* ]]
  run cat "$LOG"
  [ "$output" = "ppm remove -y --by stack:acme/base anfs/git" ]
  [ ! -f "$RECORDS/acme/base.yml" ]
}

@test "remove: psm and ppm let go of the stack's claim only (--by stack:<id>)" {
  run "$STM" install -y acme/base </dev/null
  : > "$LOG"
  run "$STM" remove -y base </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "psm remove -y --by stack:acme/base acme/s1" ]
  [ "${lines[1]}" = "ppm remove -y --by stack:acme/base anfs/git" ]
}

@test "remove: STACK_REMOVE_KEEP (implode's) keeps a package from ppm's let go" {
  run "$STM" install -y acme/base </dev/null
  : > "$LOG"
  STACK_REMOVE_KEEP="packages|anfs/git" run "$STM" remove -y base </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep   packages anfs/git: removed last"* ]]
  not grep -q "^ppm remove" "$LOG"
}

@test "a record from before claims is migrated once: before: false is the stack's alone, true keeps the person's" {
  have ppm anfs/git
  have ppm anfs/ruby
  have psm acme/s1
  mkdir -p "$RECORDS/lgat"
  cat > "$RECORDS/lgat/old.yml" <<'YML'
stack: lgat/old
version: "0.1.0"
installed_at: 2026-10-24T04:51:27Z
build: false
resources:
  - { kind: packages, resource: "anfs/git", from: "lgat/old", before: true }
  - { kind: packages, resource: "anfs/ruby", from: "lgat/old", before: false }
  - { kind: packages, resource: "anfs/gone", from: "lgat/old", before: false }
  - { kind: skills, resource: "acme/s1", from: "lgat/old", before: true }
  - { kind: containers, resource: "acme/db", from: "lgat/old", before: true }
YML
  stack lgat old <<<'packages: [anfs/git]'
  run "$STM" remove -y lgat/old </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "_PPM_MISSING_BY=none ppm install -y --by stack:lgat/old --if-missing anfs/ruby" ]
  [ "${lines[1]}" = "ppm install -y --by stack:lgat/old --if-missing anfs/git" ]
  [ "${lines[2]}" = "psm install -y acme/s1" ]
  [ "${lines[3]}" = "psm install -y --by stack:lgat/old acme/s1" ]
  # psm 0.2's bare stack claim: dropped by anfs (psm reads nothing into a label)
  [ "${lines[4]}" = "psm remove -y --by stack acme/s1" ]
  # then the remove, from the migrated record: a let go for each, the container kept (before)
  grep -qx "ppm remove -y --by stack:lgat/old anfs/ruby anfs/git" "$LOG"
  not grep -q "pcm remove" "$LOG"
}

@test "migration: a claimed package no source has any more (gone) is skipped with a warning; the migration completes (anfs-9q1t)" {
  have ppm anfs/git
  have ppm anfs/widget-old gone
  mkdir -p "$RECORDS/rws"
  printf 'stack: rws/backplane
version: "0.1.0"
build: false
resources:
  - { kind: packages, resource: "anfs/git", from: "rws/backplane", before: true }
  - { kind: packages, resource: "anfs/widget-old", from: "rws/backplane", before: false }
' > "$RECORDS/rws/backplane.yml"
  run "$STM" install -y acme/base </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"rws/backplane claims anfs/widget-old, which no source has any more: skipped"* ]]
  [[ "$output" != *"not migrated yet"* ]]
  grep -qx "ppm install -y --by stack:rws/backplane --if-missing anfs/git" "$LOG"
  not grep -q "install.*anfs/widget-old" "$LOG"
  [ "$(yq -r '.claims' "$RECORDS/rws/backplane.yml")" = true ]
  # once: the next run does not migrate it again
  : > "$LOG"
  run "$STM" install -y acme/base </dev/null
  [[ "$output" != *"anfs/widget-old"* ]]
}

@test "migration: the record is rewritten with claims: true and no before: for packages and skills" {
  have ppm anfs/git
  mkdir -p "$RECORDS/acme"
  printf 'stack: acme/base
version: "0.1.0"
build: false
resources:
  - { kind: packages, resource: "anfs/git", from: "acme/base", before: true }
  - { kind: containers, resource: "acme/db", from: "acme/base", before: true }
' > "$RECORDS/acme/base.yml"
  run "$STM" install -y acme/base </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '.claims' "$RECORDS/acme/base.yml")" = true ]
  [ "$(yq -r '.resources[] | select(.resource == "anfs/git") | has("before")' "$RECORDS/acme/base.yml")" = false ]
  : > "$LOG"
  run "$STM" install -y acme/base </dev/null
  not grep -q "migrated\|_PPM_MISSING_BY" "$LOG"
}

@test "remove: a stack that is not installed is 1" {
  run "$STM" remove -y lgat/app </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"not installed"* ]]
}

# --- list, show, path ----------------------------------------------------------------------------

@test "list: every stack, installed, partial or -" {
  run "$STM" list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'lgat/app\t-\t0.2.0' ]
  [ "${lines[1]}" = $'acme/base\t-\t0.1.0' ]
  "$STM" install -y acme/base </dev/null >/dev/null
  run "$STM" ls
  [ "${lines[1]}" = $'acme/base\tinstalled\t0.1.0' ]
  "$HOME/.local/bin/ppm" remove anfs/git
  _ANFS_TABLE= run "$STM" list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[] | select(.stack == "acme/base") | .status' <<< "$output")" = partial ]
  [ "$(yq -p json -r '.[] | select(.stack == "lgat/app") | .status' <<< "$output")" = null ]
  [ "$(yq -p json -r '.[0] | keys | join(" ")' <<< "$output")" = "stack status version" ]
}

@test "list on a terminal: the header" {
  _ANFS_TABLE=aligned run "$STM" list
  [[ "${lines[0]}" == "STACK"*"STATUS"*"VERSION" ]]
}

@test "show: declared and actual, who brought it in; --json keys" {
  have pcm acme/ui stopped
  run "$STM" show app
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "lgat/app 0.2.0: the app" ]
  [[ "$output" == *$'acme/ui\tcontainers\trunning\tstopped\tlgat/app'* ]]
  [[ "$output" == *$'acme/s1\tskills\t-\t-\tacme/base'* ]]
  _ANFS_TABLE= run "$STM" show --json lgat/app
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[0] | keys | join(" ")' <<< "$output")" = "resource kind declared actual from" ]
  [ "$(yq -p json -r '.[] | select(.resource == "acme/ui") | .actual' <<< "$output")" = stopped ]
}

@test "path: the stack's directory; cd, the shell function's, says how without it" {
  run "$STM" path base
  [ "$status" -eq 0 ]
  [ "$output" = "$SOURCES/acme/anfs/stacks/base" ]
  run "$STM" cd base
  [ "$status" -eq 69 ]
  [[ "$output" == *'stm cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(stm path base)"'* ]]
}

@test "source list shows stacks in PROVIDES" {
  _ANFS_TABLE= run "$ANFS" source list --json
  [ "$status" -eq 0 ]
  [[ "$(yq -p json -r '.[] | select(.source == "acme/anfs") | .provides | join(" ")' <<< "$output")" == *stacks* ]]
}

@test "source list shows isos in PROVIDES: a source's isos/ is anfs's, no tool's" {
  mkdir -p "$SOURCES/acme/anfs/isos"
  : > "$SOURCES/acme/anfs/isos/isos.yml"
  _ANFS_TABLE= run "$ANFS" source list --json
  [ "$status" -eq 0 ]
  [[ " $(yq -p json -r '.[] | select(.source == "acme/anfs") | .provides | join(" ")' <<< "$output") " == *" isos "* ]]
  [[ " $(yq -p json -r '.[] | select(.source == "lgat/anfs") | .provides | join(" ")' <<< "$output") " != *" isos "* ]]
}

@test "install and remove both ask: a stack is a group" {
  run "$STM" install lgat/app </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y"* ]]
  [ ! -s "$LOG" ]
  run "$STM" install -y lgat/app </dev/null
  [ "$status" -eq 0 ]
  grep -qx "ppm -q install -y --by stack:lgat/app --if-missing anfs/git anfs/ruby" "$LOG"
  run "$STM" install --help
  [[ "$output" == *"--yes"* ]]
  : > "$LOG"
  run "$STM" remove lgat/app </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y"* ]]
  [ ! -s "$LOG" ]
}

@test "source remove and organization remove ask before taking anything off the list" {
  printf 'organizations:\n  mine:\n    sources:\n      tools: {}\n' > "$HOME/.config/anfs/machine.yml"
  run "$ANFS" source remove mine/tools </dev/null
  [ "$status" -eq 77 ]
  grep -q '^      tools:' "$HOME/.config/anfs/machine.yml"
  run "$ANFS" source rm -y mine/tools </dev/null
  [ "$status" -eq 0 ]
  not grep -q 'tools' "$HOME/.config/anfs/machine.yml"
  run "$ANFS" organization remove mine </dev/null
  [ "$status" -eq 77 ]
  grep -q '^  mine' "$HOME/.config/anfs/machine.yml"
  run "$ANFS" organization remove -y mine </dev/null
  [ "$status" -eq 0 ]
  not grep -q 'mine' "$HOME/.config/anfs/machine.yml"
}

# --- anfs source install ----------------------------------------------------------------------------

@test "source install: several sources' spaces go to one wsm install" {
  mkdir -p "$SOURCES/acme/anfs/spaces" "$SOURCES/lgat/anfs/spaces"
  run "$ANFS" source install -y lgat acme </dev/null
  [ "$status" -eq 0 ]
  run grep '^wsm' "$LOG"
  [ "$output" = "wsm -q install -y lgat/ acme/" ]
}

@test "source install: every resource of a source, tool by tool" {
  mkdir -p "$SOURCES/acme/anfs/skills"
  run "$ANFS" source install -y acme </dev/null
  [ "$status" -eq 0 ]
  run cat "$LOG"
  [ "${lines[0]}" = "ppm -q install -y acme/" ]
  [ "${lines[1]}" = "psm -q install -y acme/" ]
  : > "$LOG"
  # a whole source: asked about
  run "$ANFS" source install acme </dev/null
  [ "$status" -eq 77 ]
  [ ! -s "$LOG" ]
  # acme/x is a source id (no such source); acme/x/y no source at all
  run "$ANFS" source install -y acme/x </dev/null
  [ "$status" -ne 0 ]
  run "$ANFS" source install -y acme/x/y </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"source install takes whole sources"* ]]
}


@test "completion: <org>/<name> from sources/<org>/<source>/stacks, and the name; never the source's label" {
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$SOURCES/c/extra/stacks/cdstack"
  printf 'version: 0.1.0\n' > "$SOURCES/c/extra/stacks/cdstack/stack.yml"
  run "$STM" __complete path ''
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'cdstack$'\n'c/cdstack$'\n'* ]]
  [[ $'\n'"$output"$'\n' == *$'\n'app$'\n'lgat/app$'\n'* ]]
  [[ "$output" != *extra* ]]
}
