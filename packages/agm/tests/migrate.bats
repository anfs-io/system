#!/usr/bin/env bats
# agm __migrate (lib/anfs/tools/agm/migrate.sh; anfs-384f5, planet): anfs migrate's step for the jobs, from the
# old jobs home (~/.local/share/anfs/jobs/<job>, its scratch ~/.cache/anfs/jobs/<job>) to their
# organisations (organizations/<org>/jobs/<job>, vms/ as machines/). The step alone, with a map
# file as anfs migrate gives it (core's passes, the worktrees' .git files among them, are core's
# migrate.bats). In a temp HOME, sources cloned from local bare repos; no network.
# Run: timeout 300 bats packages/agm/tests/migrate.bats </dev/null

load ../../core/tests/not
load ../../core/tests/orgs

unset ANFS_JOB _ANFS_JOB_SAID ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
unset _ANFS_MIGRATE_MAP _ANFS_MIGRATE_DRY

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@t
  [[ "$HOME" == "$T"/* ]] || return 1
  D="$XDG_DATA_HOME/anfs" C="$XDG_CACHE_HOME/anfs" ORGS="$XDG_DATA_HOME/anfs/organizations"
  SOURCES="$D/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$SOURCES" "$T/bare"
  export ANFS_LIB="$(cd "$CORE/distro/lib/anfs" && pwd)"
  AGM="$CORE/packages/agm/home/.local/bin/agm"
  mkdir -p "$T/sys"; ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"
  export PATH="$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  org anfs origin=anfs-io
  src anfs/kernel
  org acme
  # a source clone, and a clone a space of acme made (the old spaces/<org>/...)
  KERNEL="$SOURCES/anfs/kernel" DOCS="$D/spaces/acme/tech/docs"
  for r in "$KERNEL" "$DOCS"; do
    git init -q -b main "$r" && echo x > "$r/README" && git -C "$r" add -A && git -C "$r" commit -qm init
  done
  # the old layout: a job with .job.yml, its vms/ and scratch; an older job's worktree alone; an
  # empty directory; a scratch no job has
  git -C "$KERNEL" worktree add -q -b one "$D/jobs/one/kernel"
  git -C "$DOCS" worktree add -q -b one "$D/jobs/one/docs"
  printf 'branch: one\nnumber: 1\ncreated: "2026-12-01T00:00:00Z"\nrepos:\n  - {name: kernel, origin: %s, base: abc, main: main}\n  - {name: docs, origin: %s, base: abc, main: main}\n' \
    "$KERNEL" "$DOCS" > "$D/jobs/one/.job.yml"
  mkdir -p "$D/jobs/one/vms/deb" && printf 'machines: {deb: {}}\n' > "$D/jobs/one/vms/deb/pmm.yml"
  mkdir -p "$C/jobs/one/scratch" && echo s > "$C/jobs/one/scratch/log"
  git -C "$DOCS" worktree add -q -b leg "$D/jobs/leg/docs"
  mkdir -p "$D/jobs/empty" "$C/jobs/gone/scratch"
  export _ANFS_MIGRATE_MAP="$T/map.tsv"
  : > "$_ANFS_MIGRATE_MAP"
}

agm() { "$AGM" "$@"; }

# wsm's step before agm's (order 10): acme's spaces to organizations/acme/spaces, in the map
wsm_moved() {
  mkdir -p "$ORGS/acme"
  mv "$D/spaces/acme" "$ORGS/acme/spaces"
  printf '%s\t%s\n' "$D/spaces/acme" "$ORGS/acme/spaces" >> "$_ANFS_MIGRATE_MAP"
}

@test "-n: every move said, nothing moved; the map has the moves for the later steps" {
  run agm __migrate -n
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"~/.local/share/anfs/jobs/one"*"move"*"organizations/anfs/jobs/one"* ]] || { echo "$output"; false; }
  [[ "$output" == *"organizations/anfs/jobs/one/vms"*"rename"*"machines/"* ]]
  [[ "$output" == *"~/.cache/anfs/jobs/one"*"move"*"~/.cache/anfs/organizations/anfs/jobs/one"* ]]
  [[ "$output" == *"~/.local/share/anfs/jobs/leg"*"move"*"organizations/acme/jobs/leg"* ]]
  [[ "$output" == *"~/.local/share/anfs/jobs/empty"*"remove"* ]]
  [[ "$output" == *"~/.cache/anfs/jobs/gone"*"kept"*"no job has it"* ]]
  [ -d "$D/jobs/one/vms" ] && [ -d "$D/jobs/empty" ] && [ ! -e "$ORGS" ]
  grep -qF "$D/jobs/one	$ORGS/anfs/jobs/one" "$_ANFS_MIGRATE_MAP"
}

@test "the run: each job to its organisation, vms/ as machines/, its scratch, org: in .job.yml and its origins rewritten; a second run does nothing" {
  wsm_moved
  run agm __migrate
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  local one="$ORGS/anfs/jobs/one"
  [ -f "$one/.job.yml" ] && [ ! -e "$D/jobs" ]
  [ -f "$one/machines/deb/pmm.yml" ] && [ ! -e "$one/vms" ]
  [ "$(yq -r .org "$one/.job.yml")" = anfs ]
  # the docs origin named acme's old spaces/: now its new place (wsm's move, from the map)
  [ "$(yq -r '.repos[1].origin' "$one/.job.yml")" = "$ORGS/acme/spaces/tech/docs" ]
  [ "$(yq -r '.repos[0].origin' "$one/.job.yml")" = "$KERNEL" ]
  [ "$(cat "$C/organizations/anfs/jobs/one/scratch/log")" = s ]
  # the older job, by its worktree's clone (acme's), its .git as it was (core's repos pass)
  [ -e "$ORGS/acme/jobs/leg/docs/.git" ]
  [ ! -e "$D/jobs/empty" ]
  # the scratch no job has stays, and the old cache place with it
  [ -d "$C/jobs/gone/scratch" ]
  grep -qF "$D/jobs/one	$one" "$_ANFS_MIGRATE_MAP"
  grep -qF "$one/vms	$one/machines" "$_ANFS_MIGRATE_MAP"
  # agm finds it where it is now
  [ "$(agm job path one)" = "$one" ]
  [ "$(agm job path one vms)" = "$one/machines" ]
  [ "$(agm job path one scratch)" = "$C/organizations/anfs/jobs/one/scratch" ]
  : > "$_ANFS_MIGRATE_MAP"
  run agm __migrate
  [ "$status" -eq 0 ]
  [[ "$output" != *moved* && "$output" != *removed* && "$output" != *renamed* ]] || { echo "$output"; false; }
  [ ! -s "$_ANFS_MIGRATE_MAP" ]
}

@test "a directory whose organisation is not found is refused and left; the others move" {
  mkdir -p "$D/jobs/unk" && echo x > "$D/jobs/unk/notes"
  run agm __migrate
  [ "$status" -eq 1 ]
  [[ "$output" == *"jobs/unk"*"refused"*"its organisation is not found"* ]] || { echo "$output"; false; }
  [ -f "$D/jobs/unk/notes" ] && [ -f "$ORGS/anfs/jobs/one/.job.yml" ]
}

@test "--check: 75 with each agent working in a job named; 0 when none" {
  run agm __migrate --check
  [ "$status" -eq 0 ]
  mkdir -p "$XDG_STATE_HOME/anfs/tools/agm/presence/one"
  printf 'acme:abcd1234\t%s\t%s\n' "$(date +%s)" "$D/jobs/one/kernel/README" > "$XDG_STATE_HOME/anfs/tools/agm/presence/one/acme_abcd1234"
  run agm __migrate --check
  [ "$status" -eq 75 ]
  [[ "$output" == *"stop: acme:abcd1234, working in the job one"* ]] || { echo "$output"; false; }
  [ -d "$D/jobs/one" ]
}

@test "a job made after the move goes into its space's organisation, else its first repo's; its number host-wide" {
  wsm_moved
  agm __migrate >/dev/null
  # what core's repos pass does after every step: each worktree and its clone find each other
  git -C "$ORGS/acme/spaces/tech/docs" worktree repair "$ORGS/anfs/jobs/one/docs" "$ORGS/acme/jobs/leg/docs"
  git -C "$ORGS/anfs/jobs/one/kernel" worktree repair
  # in acme's space: acme's
  mkdir -p "$ORGS/acme/spaces/tech/sub"
  run bash -c 'cd "$1" && "$2" job create two anfs/kernel' _ "$ORGS/acme/spaces/tech/sub" "$AGM"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(yq -r .org "$ORGS/acme/jobs/two/.job.yml")" = acme ]
  [ "$(yq -r .number "$ORGS/acme/jobs/two/.job.yml")" = 2 ]
  # elsewhere: the first repo's (a source of anfs)
  run bash -c 'cd "$1" && "$2" job create three anfs/kernel' _ "$T" "$AGM"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(yq -r .org "$ORGS/anfs/jobs/three/.job.yml")" = anfs ]
  [ "$(yq -r .number "$ORGS/anfs/jobs/three/.job.yml")" = 3 ]
  # a name is host-wide
  run bash -c 'cd "$1" && "$2" job create two anfs/kernel' _ "$T" "$AGM"
  [ "$status" -eq 73 ]
  run agm job list
  [[ "$output" == one*three*two* ]] || { echo "$output"; false; }
}
