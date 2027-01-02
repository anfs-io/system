#!/usr/bin/env bats
# agm job (lib/anfs/tools/agm/job.sh; anfs work, anfs/anfs's anfs-work, until anfs-x11ls): jobs made of git worktrees, against sources that are
# clones of local bare repos, and a space's repository cloned by the real wsm (this checkout's). No
# network. In a temp HOME with the XDG variables inside it; ~/.local/lib/anfs is this checkout's.
# Run: timeout 300 bats packages/agm/tests/job.bats </dev/null

load ../../core/tests/not
load ../../core/tests/orgs

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)
unset ANFS_JOB_NAME ANFS_JOB_NUMBER ROUNDTRIP_SRC_ROOT _PMM_SOCK_DIR ANFS_PMM_SSH_PORT_BASE

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON ANFS_CACHE_ISOS_HOME
  unset ANFS_WSM_CONFIG_HOME ANFS_WSM_DATA_HOME ANFS_WSM_STATE_HOME ANFS_WSM_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@t
  export ANFS_JOB_TMP_DIR="$T/tmp"
  # the organisations' root, XDG's (anfs-384f5): a job at $ORGS/<org>/jobs/<job> (jd <job>), a
  # space <org>/<rest> at $ORGS/<org>/spaces/<rest> (spd <id>)
  ORGS="$XDG_DATA_HOME/anfs/organizations"
  [[ "$HOME" == "$T"/* ]] || return 1
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$SOURCES" "$T/bare" "$T/seed"
  export ANFS_LIB="$(cd "$CORE/distro/lib/anfs" && pwd)"
  export ANFS_GITHUB="file://$T/bare"
  AGM="$CORE/packages/agm/home/.local/bin/agm"
  # nothing of this machine's: bash and yq linked in, then the system's directories
  mkdir -p "$T/sys"; ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"
  export PATH="$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  # anfs-io's organisation as the tool's own list has it, on this machine's list
  org anfs origin=anfs-io
  CORE_SRC=$(mksource anfs/kernel system)
  STACK_SRC=$(mksource anfs/extensions stack)
}

job() { "$AGM" job "$@"; }
# A job's directory: the organisation's that has it, else anfs's (where these tests' jobs go)
jd() { local d; for d in "$ORGS"/*/jobs/"$1"; do [[ -e "$d" ]] && { printf '%s\n' "$d"; return 0; }; done; printf '%s\n' "$ORGS/anfs/jobs/$1"; }
# A space's directory, <org>[/<rest>]
spd() { local o="${1%%/*}" r=""; [[ "$1" != */* ]] || r="/${1#*/}"; printf '%s\n' "$ORGS/$o/spaces$r"; }
worktree() { "$AGM" worktree "$@"; }

# A bare repo <owner>/<repo> with one commit on main, where ANFS_GITHUB reaches it (no .git, as
# an origin names it). Prints its URL.
mkbare() {
  local name="$1" seed="$T/seed/$1"
  git init -q -b main "$seed"
  echo "$name" > "$seed/README"
  git -C "$seed" add -A
  git -C "$seed" commit -q -m "init $name"
  mkdir -p "$T/bare/${name%/*}"
  git clone -q --bare "$seed" "$T/bare/$name"
  printf 'file://%s\n' "$T/bare/$name"
}

# mksource <org>/<label> [<repo>] (<org> alone: <org>/anfs): a source cloned at sources/<org>/<label> as `anfs source
# update` leaves one, from <owner>/<repo> (owner: the organisation's origin, else its name; repo:
# .anfs for the default source anfs, else the label). An organisation not on the list yet is put
# there. Prints the clone's path.
mksource() {
  local id="$1" repo="${2:-}" owner o l
  [[ "$id" == */* ]] || id="$id/anfs"
  o="${id%%/*}" l="${id#*/}"
  [[ -n "$(O="$o" yq -r '.organizations[strenv(O)] // ""' "$HOME/.config/anfs/machine.yml" 2>/dev/null)" ]] || org "$o"
  owner=$(O="$o" yq -r '.organizations[strenv(O)].origin // strenv(O)' "$HOME/.config/anfs/machine.yml")
  if [[ "$l" == anfs ]]; then [[ -n "$repo" ]] || repo=.anfs
  else src "$id" ${repo:+origin=$repo}; [[ -n "$repo" ]] || repo="$l"
  fi
  mkbare "$owner/$repo" >/dev/null
  mkdir -p "$SOURCES/$o"
  git clone -q "file://$T/bare/$owner/$repo" "$SOURCES/$id"
  printf '%s\n' "$SOURCES/$id"
}

# mklocal <org>: an organisation whose default source is a local path: linked, not cloned
mklocal() {
  local dir="$T/local/$1"
  mkdir -p "$dir"
  git init -q -b main "$dir"
  mkdir -p "$SOURCES/$1"
  ln -s "$dir" "$SOURCES/$1/anfs"
  org "$1"
  src "$1/anfs" origin="$dir"
}

# commit <dir> [file]: one more commit in a worktree or clone
commit() {
  local f="${2:-change}"
  echo "$RANDOM" >> "$1/$f"
  git -C "$1" add -A
  git -C "$1" commit -q -m "change $f"
}
# The job's yml, one key
job_key() { yq -r ".$2" "$(jd "$1")/.job.yml"; }

# A source anfs-dev whose root space.yml clones a repository docs, installed with wsm into the
# spaces' home (the one root wsm has)
docs_space() {
  local dev url
  dev=$(mksource anfs-dev)
  url=$(mkbare spaces/docs)
  mkdir -p "$dev/spaces"
  printf 'repositories:\n  - url: %s\n' "$url" > "$dev/spaces/space.yml"
  git -C "$dev" add -A && git -C "$dev" commit -q -m spaces
  ln -s "$CORE/packages/wsm/home/.local/bin/wsm" "$HOME/.local/bin/wsm"
  "$HOME/.local/bin/wsm" install -y anfs-dev >/dev/null
  [ -d "$(spd anfs-dev)/docs/.git" ]
}

@test "new with two repos: two worktrees on branch <job>, .job.yml, number 1; the next gets 2" {
  run job new one kernel extensions
  [ "$status" -eq 0 ]
  [[ "$output" == *"Job one (number 1)"* ]]
  for r in kernel extensions; do
    [ "$(git -C "$(jd one)/$r" symbolic-ref --short HEAD)" = one ]
    [ "$(git -C "$(jd one)/$r" rev-parse --git-common-dir)" = "$SOURCES/anfs/$r/.git" ]
  done
  [ "$(job_key one number)" = 1 ]
  [ "$(job_key one branch)" = one ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$(jd one)/.job.yml")" = "kernel extensions" ]
  # the live clones stay on main
  [ "$(git -C "$CORE_SRC" symbolic-ref --short HEAD)" = main ]
  run job new two
  [ "$status" -eq 0 ]
  [ "$(job_key two number)" = 2 ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$(jd two)/.job.yml")" = kernel ]
}

@test "after removing the first job, a third gets its number" {
  job new one kernel >/dev/null
  job new two kernel >/dev/null
  job remove one >/dev/null
  job new three kernel >/dev/null
  [ "$(job_key three number)" = 1 ]
}

@test "new: --from cuts the branch from REF; a job that exists is 73" {
  commit "$CORE_SRC"
  run job new old kernel --from main~1
  [ "$status" -eq 0 ]
  [ "$(git -C "$(jd old)/kernel" rev-parse HEAD)" = "$(git -C "$CORE_SRC" rev-parse main~1)" ]
  run job new old kernel
  [ "$status" -eq 73 ]
}

@test "a repository of a space is found through space.yml and gets a worktree" {
  docs_space
  run job new d kernel docs
  [ "$status" -eq 0 ]
  [ "$(git -C "$(jd d)/docs" symbolic-ref --short HEAD)" = d ]
  [ "$(git -C "$(jd d)/docs" rev-parse --git-common-dir)" = "$(spd anfs-dev)/docs/.git" ]
}

@test "a repository of a nested space is found through wsm repo list's dir" {
  local dev url
  dev=$(mksource lgat)
  url=$(mkbare spaces/web)
  mkdir -p "$dev/spaces/tech/site"
  printf 'repositories:\n  - url: %s\n    path: repos/web\n' "$url" > "$dev/spaces/tech/site/space.yml"
  git -C "$dev" add -A && git -C "$dev" commit -q -m spaces
  ln -s "$CORE/packages/wsm/home/.local/bin/wsm" "$HOME/.local/bin/wsm"
  run job new w kernel web
  [ "$status" -eq 1 ]
  "$HOME/.local/bin/wsm" install lgat/tech/site >/dev/null
  run job new w kernel web
  [ "$status" -eq 0 ]
  [ "$(git -C "$(jd w)/web" rev-parse --git-common-dir)" = "$(spd lgat/tech/site)/repos/web/.git" ]
}

@test "a name two spaces clone: refused with their ids; the wsm id names one; in a space, its own (anfs-77qy2)" {
  local dev url ids
  ln -s "$CORE/packages/wsm/home/.local/bin/wsm" "$HOME/.local/bin/wsm"
  for o in lgat cnfs; do
    dev=$(mksource "$o")
    url=$(mkbare "spaces-$o/web")
    mkdir -p "$dev/spaces/tech"
    printf 'repositories:\n  - url: %s\n' "$url" > "$dev/spaces/tech/space.yml"
    git -C "$dev" add -A && git -C "$dev" commit -q -m spaces
    "$HOME/.local/bin/wsm" install "$o/tech" >/dev/null
  done
  ids=$(_ANFS_TABLE=json "$HOME/.local/bin/wsm" repo list --json | yq -p json -r '[.[] | select(.path == "web") | .repository] | join(" ")')
  [[ "$ids" == *lgat/tech/* && "$ids" == *cnfs/tech/* ]] || { echo "ids: $ids"; false; }
  run job new a kernel web
  [ "$status" -eq 2 ]
  [[ "$output" == *"name one by its id"*lgat/tech/*cnfs/tech/* || "$output" == *"name one by its id"*cnfs/tech/*lgat/tech/* ]] || { echo "$output"; false; }
  local id
  id=$(_ANFS_TABLE=json "$HOME/.local/bin/wsm" repo list --json | yq -p json -r '.[] | select(.space == "cnfs/tech" and .path == "web") | .repository')
  run job new b kernel "$id"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(git -C "$(jd b)/web" rev-parse --git-common-dir)" = "$(spd cnfs/tech)/web/.git" ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$(jd b)/.job.yml")" = "kernel web" ]
  # from inside lgat/tech, the bare name is its own
  run bash -c 'cd "$1" && "$2" job new c kernel web' _ "$(spd lgat/tech)" "$AGM"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(git -C "$(jd c)/web" rev-parse --git-common-dir)" = "$(spd lgat/tech)/web/.git" ]
}

@test "create is the verb, new its short form; job add is gone (worktree create)" {
  run job create c kernel
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(git -C "$(jd c)/kernel" symbolic-ref --short HEAD)" = c ]
  run job add c extensions
  [ "$status" -ne 0 ]
}

@test "worktree create: another repo joins a job on its branch (--job, or the job here); one already in it is left alone" {
  job new one kernel >/dev/null
  run worktree create extensions --job one
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(git -C "$(jd one)/extensions" symbolic-ref --short HEAD)" = one ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$(jd one)/.job.yml")" = "kernel extensions" ]
  # the job the current directory is in
  run bash -c 'cd "$1/kernel" && "$2" worktree create kernel' _ "$(jd one)" "$AGM"
  [ "$status" -eq 0 ]
  [[ "$output" == *"kernel is in job one already"* ]]
  run worktree create kernel --job nope
  [ "$status" -eq 1 ]
  # outside a job, with no --job: a usage error
  run bash -c 'cd "$1" && "$2" worktree create kernel' _ "$T" "$AGM"
  [ "$status" -eq 64 ]
}

@test "worktree list: a row a repo of the job (the job here by default); --json" {
  job new one kernel extensions >/dev/null
  run bash -c 'cd "$1" && "$2" worktree ls' _ "$(jd one)" "$AGM"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *kernel*one*clean* && "$output" == *extensions*one*clean* ]]
  run env -u _ANFS_TABLE "$AGM" --json worktree ls --job one
  [ "$status" -eq 0 ]
  [ "$(jq -r '[.[] | .repo] | join(" ")' <<< "$output")" = "kernel extensions" ]
  [ "$(jq -r '.[0].branch' <<< "$output")" = one ]
}

@test "worktree remove: a repo leaves the job, its merged branch deleted; work refused without -f; -n removes nothing" {
  job new one kernel extensions >/dev/null
  before=$(tree)
  run worktree remove -n extensions --job one
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *extensions*remove*plan* ]]
  [ "$(tree)" = "$before" ]
  ext=$(yq -r '.repos[] | select(.name == "extensions") | .origin' "$(jd one)/.job.yml")
  git -C "$ext" show-ref --verify -q refs/heads/one
  run worktree remove extensions --job one
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ ! -e "$(jd one)/extensions" ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$(jd one)/.job.yml")" = kernel ]
  ! git -C "$ext" show-ref --verify -q refs/heads/one
  # a commit not in main: refused, kept; -f -y takes it
  echo x > "$(jd one)/kernel/x" && git -C "$(jd one)/kernel" add x && git -C "$(jd one)/kernel" commit -qm x
  run worktree remove kernel --job one
  [ "$status" -eq 1 ]
  [[ "$output" == *"1 commits not in main"* ]]
  [ -e "$(jd one)/kernel" ]
  run worktree remove kernel --job one -f -y
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ ! -e "$(jd one)/kernel" ]
  run worktree remove kernel --job one
  [ "$status" -eq 1 ]
  [[ "$output" == *"not a repo of job one"* ]]
}

@test "refused: a local-path source, an unknown repo, a job name that is not a branch name (64)" {
  mklocal mine
  run job new l mine
  [ "$status" -eq 1 ]
  [[ "$output" == *"local path"* ]]
  [ ! -e "$(jd l)" ]
  run job new u nosuch
  [ "$status" -eq 1 ]
  [ ! -e "$(jd u)" ]
  run job new "a/b" kernel
  [ "$status" -eq 64 ]
  run job new "bad..name" kernel
  [ "$status" -eq 64 ]
  run job new "-x" kernel
  [ "$status" -eq 64 ]
}

@test "a failure part way leaves nothing behind" {
  # anfs/extensions's clone has the branch checked out already: its worktree cannot be made
  git -C "$STACK_SRC" checkout -q -b half
  run job new half kernel extensions
  [ "$status" -eq 1 ]
  [ ! -e "$(jd half)" ]
  run git -C "$CORE_SRC" worktree list
  [ "${#lines[@]}" -eq 1 ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/half
}

@test "env: the isolation variables; two jobs' values differ" {
  job new one kernel >/dev/null
  job new two kernel >/dev/null
  run job env one
  [ "$status" -eq 0 ]
  # the switch first: a job's tests never run through it
  [ "${lines[0]}" = "unset ANFS_JOB _ANFS_JOB_SAID ANFS_EVENT_SPOOL_DIR" ]
  local uid; uid=$(id -u)
  [[ "$output" == *"export ANFS_JOB_NAME=one"* ]]
  [[ "$output" == *"export ROUNDTRIP_SRC_ROOT=$(jd one)"* ]]
  [[ "$output" == *"export _PMM_SOCK_DIR=$ANFS_JOB_TMP_DIR/pmm-job-$uid-1"* ]]
  [[ "$output" == *"export ANFS_PMM_SSH_PORT_BASE=2322"* ]]
  [[ "$output" == *"export TMPDIR=$ANFS_JOB_TMP_DIR/anfs-job-$uid-1"* ]]
  local one="$output"
  run job env two
  [[ "$output" == *"export ANFS_PMM_SSH_PORT_BASE=2422"* ]]
  [[ "$output" == *"pmm-job-$uid-2"* && "$output" == *"anfs-job-$uid-2"* ]]
  [ "$output" != "$one" ]
  # what it prints is for eval
  eval "$(job env two)"
  [ "$ANFS_JOB_NAME" = two ] && [ "$ANFS_PMM_SSH_PORT_BASE" = 2422 ]
}

@test "run: the command runs in the job's directory with the variables; its status is run's" {
  job new one kernel >/dev/null
  run job run one -- bash -c 'echo "$PWD $ANFS_JOB_NAME $ANFS_PMM_SSH_PORT_BASE $TMPDIR"; [ -d "$TMPDIR" ]; exit 7'
  [ "$status" -eq 7 ]
  [ "$output" = "$(jd one) one 2322 $ANFS_JOB_TMP_DIR/anfs-job-$(id -u)-1" ]
  run job run one
  [ "$status" -eq 64 ]
  # with a repo: in its worktree
  run job run one kernel -- pwd
  [ "$status" -eq 0 ]
  [ "$output" = "$(jd one)/kernel" ]
  run job run one docs -- pwd
  [ "$status" -eq 1 ]
}

@test "run: ANFS_JOB exported in the shell does not reach the command" {
  job new one kernel >/dev/null
  ANFS_JOB=one _ANFS_JOB_SAID=one run job run one -- bash -c 'echo "${ANFS_JOB-unset} ${_ANFS_JOB_SAID-unset} $ANFS_JOB_NAME"'
  [ "$status" -eq 0 ]
  [ "$output" = "unset unset one" ]
  # and env's lines, eval'd, take it away
  ANFS_JOB=one run bash -c 'eval "$("$1" job env one)"; echo "${ANFS_JOB-unset}"' _ "$AGM"
  [ "$output" = unset ]
}

@test "run and env: a dispatched run's ANFS_EVENT_SPOOL_DIR does not reach the command" {
  job new one kernel >/dev/null
  ANFS_EVENT_SPOOL_DIR="$BATS_TEST_TMPDIR/spool" run job run one -- bash -c 'echo "${ANFS_EVENT_SPOOL_DIR-unset}"'
  [ "$status" -eq 0 ]
  [ "$output" = unset ]
  ANFS_EVENT_SPOOL_DIR="$BATS_TEST_TMPDIR/spool" run bash -c 'eval "$("$1" job env one)"; echo "${ANFS_EVENT_SPOOL_DIR-unset}"' _ "$AGM"
  [ "$output" = unset ]
}

@test "path and show" {
  job new one kernel extensions >/dev/null
  run job path one
  [ "$output" = "$(jd one)" ]
  run job path one extensions
  [ "$output" = "$(jd one)/extensions" ]
  run job path one docs
  [ "$status" -eq 1 ]
  commit "$(jd one)/kernel"
  run job show one
  [ "$status" -eq 0 ]
  [[ "$output" == *"Name: one"*"Number: 1"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"kernel"*"branch one, 1 ahead of main"* ]]
  [[ "$output" == *"ANFS_PMM_SSH_PORT_BASE=2322"* ]]
  [ "${lines[-1]}" = "run its tools on live data: ANFS_JOB=one <tool> ..." ]
  run job show one --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.job, .number, (.repos[] | select(.name == "kernel") | .branch + " " + .ahead)] | join("|")' <<< "$output")" = "one|1|one 1" ] || { echo "$output"; return 1; }
  [ "$(yq -p json -r '.env[] | select(. == "ANFS_PMM_SSH_PORT_BASE=*")' <<< "$output")" = ANFS_PMM_SSH_PORT_BASE=2322 ]
  run job cd one
  [ "$status" -eq 69 ]
  [[ "$output" == *'needs the shell function'*'cd "$(agm job path one)"'* ]] || { echo "$output"; return 1; }
}

@test "list: clean, dirty, ahead, merged, and its --json keys" {
  job new c kernel >/dev/null
  job new d kernel >/dev/null
  job new a kernel extensions >/dev/null
  job new m kernel >/dev/null
  echo x > "$(jd d)/kernel/new-file"
  commit "$(jd a)/kernel"
  commit "$(jd a)/extensions"
  commit "$(jd m)/kernel"
  git -C "$CORE_SRC" merge -q --no-edit m
  run job list
  [ "$status" -eq 0 ]
  [[ "$output" == *"c"$'\t'"c"$'\t'"kernel"$'\t'"clean"$'\t'"1"* ]]
  [[ "$output" == *"d"$'\t'"d"$'\t'"kernel"$'\t'"dirty"$'\t'"2"* ]]
  [[ "$output" == *"a"$'\t'"a"$'\t'"kernel extensions"$'\t'"ahead 2"$'\t'"3"* ]]
  [[ "$output" == *"m"$'\t'"m"$'\t'"kernel"$'\t'"merged"$'\t'"4"* ]]
  run env -u _ANFS_TABLE "$AGM" --json job list
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[] | select(.job == "a") | .repos | join(",")')" = "kernel,extensions" ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0] | keys | sort | join(" ")')" = "branch item job number repos status" ]
  # the list flags: a pattern over JOB, a status, a repo (a list key: any of its items), --sort
  run job list '[am]'
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "a m" ]
  run job list --status=dirty,ahead*
  [ "$(cut -f1 <<< "$output" | sort | paste -sd' ' -)" = "a d" ]
  run job list --repos=extensions
  [ "$(cut -f1 <<< "$output")" = "a" ]
  run job list --sort=-number --columns=job
  [ "$(paste -sd' ' - <<< "$output")" = "m a d c" ]
}

@test "overlap: a file two jobs change, committed or not, with their items; a merged job's and one job's are no row" {
  job new a kernel extensions >/dev/null
  job new b kernel >/dev/null
  job new c kernel extensions >/dev/null
  job new m kernel >/dev/null
  yq -i '.item = "anfs-aaaaa"' "$(jd a)/.job.yml"
  commit "$(jd a)/kernel" shared
  commit "$(jd a)/kernel" only-a
  echo x >> "$(jd b)/kernel/shared"                 # uncommitted, beside a's commit
  echo x > "$(jd c)/kernel/new-file"                 # a new file: untracked
  echo y > "$(jd b)/kernel/new-file"
  commit "$(jd a)/extensions" ext
  commit "$(jd c)/extensions" ext
  commit "$(jd m)/kernel" shared
  git -C "$CORE_SRC" merge -q --no-edit m             # m is merged: it changes nothing now
  run job overlap
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[0]}" = "extensions"$'\t'"ext"$'\t'"a c"$'\t'"anfs-aaaaa" ]
  [ "${lines[1]}" = "kernel"$'\t'"new-file"$'\t'"b c"$'\t'"-" ]      # no item: the table's -
  [ "${lines[2]}" = "kernel"$'\t'"shared"$'\t'"a b"$'\t'"anfs-aaaaa" ]
  run env -u _ANFS_TABLE "$AGM" --json job overlap
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[] | select(.path == "shared") | .jobs | join(",")')" = "a,b" ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0] | keys | sort | join(" ")')" = "items jobs path repo" ]
  run job overlap --repo=kernel
  [ "$(cut -f2 <<< "$output" | paste -sd' ' -)" = "new-file shared" ]
}

@test "remove: refuses dirty and unmerged; removes a merged job's worktrees, branches and directory" {
  job new d kernel >/dev/null
  echo x > "$(jd d)/kernel/new-file"
  run job remove d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: uncommitted changes"* ]]
  [ -d "$(jd d)/kernel" ]

  job new u kernel extensions >/dev/null
  commit "$(jd u)/extensions"
  run job remove u
  [ "$status" -eq 1 ]
  [[ "$output" == *"extensions: 1 commits not in main"* ]]

  job new m kernel extensions >/dev/null
  commit "$(jd m)/kernel"
  git -C "$CORE_SRC" merge -q --no-edit m
  run job remove m
  [ "$status" -eq 0 ]
  [ ! -e "$(jd m)" ]
  for r in "$CORE_SRC" "$STACK_SRC"; do
    not git -C "$r" show-ref --verify -q refs/heads/m
    not grep -q "/m/" < <(git -C "$r" worktree list)
  done
}

# The machine scope's events this month, one type<TAB>subject<TAB>from<TAB>to a line
machine_events() {
  local f="$XDG_STATE_HOME/anfs/events/machine/$(date -u +%Y-%m).jsonl"
  [[ -f "$f" ]] || return 0
  yq -p json -o tsv '[.type, .subject, .data.from, .data.to]' "$f"
}

@test "merge: fast-forwards each repo with commits, leaves the others; source.pulled for each source that moved (anfs-591ku)" {
  export ANFS_EVENT_LOG=on
  job new f kernel extensions >/dev/null
  commit "$(jd f)/kernel"
  commit "$(jd f)/kernel" other
  local before tip
  before=$(git -C "$CORE_SRC" rev-parse main)
  tip=$(git -C "$(jd f)/kernel" rev-parse HEAD)
  run job merge f
  [ "$status" -eq 0 ]
  [[ "$output" == *"kernel"$'\t'"merged"$'\t'"2"$'\t'"${before:0:7}"$'\t'"${tip:0:7}"$'\t'"anfs/kernel"* ]]
  [[ "$output" == *"extensions"$'\t'"nothing to merge"* ]]
  [[ "$output" == *"not pushed"* ]]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$tip" ]
  [ "$(git -C "$CORE_SRC" symbolic-ref --short HEAD)" = main ]
  # a fast-forward: no merge commit
  [ "$(git -C "$CORE_SRC" rev-list --merges --count "$before..main")" = 0 ]
  [ "$(machine_events)" = "io.anfs.source.pulled"$'\t'"anfs/kernel"$'\t'"$before"$'\t'"$tip" ]
  # again: nothing to merge, no event
  run job merge f
  [ "$status" -eq 0 ]
  [[ "$output" == *"kernel"$'\t'"nothing to merge"* ]]
  [[ "$output" != *"not pushed"* ]]
  [ "$(machine_events | wc -l | tr -d ' ')" = 1 ]
  # merged: remove takes it, the branches with it
  run job remove f
  [ "$status" -eq 0 ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/f
}

# Every path under HOME (but the cache a read fills) and each clone's refs, sorted: what a -n must leave as it was
tree() { (cd "$HOME" && find . -not -path ./.cache -not -path './.cache/*' | LC_ALL=C sort); git -C "$CORE_SRC" for-each-ref; git -C "$STACK_SRC" for-each-ref; }

@test "create -n, worktree create -n: the directory, each worktree and branch; nothing made" {
  local before; before=$(tree)
  run job new -n p kernel extensions
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm job create p kernel extensions; nothing is changed (-n):"* ]]
  [[ "$output" == *"make     ~/.local/share/anfs/organizations/anfs/jobs/p and its .job.yml (branch p, number 1, organisation anfs)"* ]]
  [[ "$output" == *"worktree kernel: ~/.local/share/anfs/organizations/anfs/jobs/p/kernel of ~/.local/share/anfs/sources/anfs/kernel, on a new branch p cut from main"* ]]
  [[ "$output" == *"worktree extensions: "* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ "$(tree)" = "$before" ]
  # a REF that is no commit: the run would refuse, so does the plan
  run job new -n p --from nope kernel
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused  kernel: no commit 'nope'"* ]]
  [ "$(tree)" = "$before" ]
  job new p kernel >/dev/null
  before=$(tree)
  run worktree create -n extensions kernel --job p
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm worktree create extensions kernel --job p; nothing is changed (-n):"* ]]
  [[ "$output" == *"worktree extensions: ~/.local/share/anfs/organizations/anfs/jobs/p/extensions"*"on a new branch p cut from main"* ]]
  [[ "$output" == *"stays    kernel: in job p already"* ]]
  [ "$(tree)" = "$before" ]
}

@test "merge -n: every repo checked, the rows (would merge), main unmoved; remove -n: what goes, nothing removed" {
  export ANFS_EVENT_LOG=on
  job new f kernel extensions >/dev/null
  commit "$(jd f)/kernel"
  local before main tip
  main=$(git -C "$CORE_SRC" rev-parse main) tip=$(git -C "$(jd f)/kernel" rev-parse HEAD)
  before=$(tree)
  run job merge -n f
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm job merge f; nothing is changed (-n):"* ]]
  [[ "$output" == *"kernel"$'\t'"would merge"$'\t'"1"$'\t'"${main:0:7}"$'\t'"${tip:0:7}"$'\t'"anfs/kernel"* ]]
  [[ "$output" == *"extensions"$'\t'"nothing to merge"* ]]
  [[ "$output" == *"event    source.pulled anfs/kernel"* ]]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$main" ]
  [ -z "$(machine_events)" ]
  [ "$(tree)" = "$before" ]
  # --json: the rows alone
  _ANFS_TABLE= run "$AGM" --json job merge -n f
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = "would merge" ]
  # a repo that may not merge: the same refusal as the run
  echo x > "$(jd f)/kernel/dirt"
  run job merge -n f
  [ "$status" -eq 1 ]
  [[ "$output" == *"not merging job f, nothing merged: kernel: uncommitted changes"* ]]
  rm "$(jd f)/kernel/dirt"
  # remove: refused without -f (its commits not in main); -f -n names what is lost and what goes
  run job remove -n f
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: 1 commits not in main"* ]]
  run job remove -n -f f
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm job remove -f f; nothing is changed (-n):"*"Removing job f loses:"* ]]
  [[ "$output" == *"worktree remove ~/.local/share/anfs/organizations/anfs/jobs/f/kernel"*"(--force)"* ]]
  [[ "$output" == *"branch   delete f in ~/.local/share/anfs/sources/anfs/kernel (-f: its commits not in main are lost)"* ]]
  [[ "$output" == *"branch   delete f in ~/.local/share/anfs/sources/anfs/extensions (merged into main)"* ]]
  [[ "$output" == *"delete   ~/.local/share/anfs/organizations/anfs/jobs/f (the job's directory)"* ]]
  [ "$(tree)" = "$before" ]
  # -f without -y, no terminal: the plan, then the question (77)
  run job remove -f f </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"agm job remove -f f will:"*"delete   ~/.local/share/anfs/organizations/anfs/jobs/f"* ]]
  [ "$(tree)" = "$before" ]
}

@test "merge --json: one row a repo, the full commits" {
  job new j kernel >/dev/null
  commit "$(jd j)/kernel"
  local before tip
  before=$(git -C "$CORE_SRC" rev-parse main)
  tip=$(git -C "$(jd j)/kernel" rev-parse HEAD)
  run env -u _ANFS_TABLE "$AGM" --json job merge j
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0] | [.repo, .status, .ahead, .source, .main, .base, .head, .from, .to] | join(" ")')" = "kernel merged 1 anfs/kernel main $before $tip ${before:0:7} ${tip:0:7}" ]
}

@test "merge: a space's repository merges with no event; it is no source" {
  export ANFS_EVENT_LOG=on
  docs_space
  job new s docs >/dev/null
  commit "$(jd s)/docs"
  run job merge s
  [ "$status" -eq 0 ]
  [[ "$output" == *"docs"$'\t'"merged"$'\t'"1"$'\t'*$'\t'"-"* ]]
  [ "$(git -C "$(spd anfs-dev)/docs" rev-parse main)" = "$(git -C "$(jd s)/docs" rev-parse HEAD)" ]
  [ -z "$(machine_events | grep source.pulled || true)" ]
}

@test "merge: a merge that fails after the checks names what was merged before it" {
  job new p extensions kernel >/dev/null
  commit "$(jd p)/extensions"
  commit "$(jd p)/kernel" clash
  # an untracked file the fast-forward would overwrite: git refuses, after the checks
  echo mine > "$CORE_SRC/clash"
  run job merge p
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: git merge --ff-only failed"*"(merged: extensions="*"; nothing rolled back)"* ]]
  [ "$(git -C "$STACK_SRC" rev-parse main)" = "$(git -C "$(jd p)/extensions" rev-parse HEAD)" ]
  [ "$(cat "$CORE_SRC/clash")" = mine ]
}

@test "merge: every repo checked first; one that may not merge merges none (anfs-591ku)" {
  local main0
  main0=$(git -C "$CORE_SRC" rev-parse main)
  # a dirty worktree
  job new d kernel extensions >/dev/null
  commit "$(jd d)/kernel"
  echo x > "$(jd d)/extensions/new-file"
  run job merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing merged"*"extensions: uncommitted changes"* ]]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$main0" ]
  rm "$(jd d)/extensions/new-file"

  # the clone not on main
  git -C "$CORE_SRC" checkout -q -b elsewhere
  run job merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: "*"is not on main (on elsewhere)"* ]]
  git -C "$CORE_SRC" checkout -q main

  # the clone's tracked tree changed
  echo y >> "$CORE_SRC/README"
  run job merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: "*"has uncommitted changes"* ]]
  git -C "$CORE_SRC" checkout -q -- README

  # the worktree on another commit than the branch's tip
  git -C "$(jd d)/kernel" checkout -q --detach HEAD~1
  run job merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: its worktree is not at the branch d's tip"* ]]
  git -C "$(jd d)/kernel" checkout -q d

  # main moved on: no fast-forward, rebase it
  commit "$CORE_SRC" moved
  run job merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: main moved on"*"agm job run d kernel -- git rebase main"* ]]
  [ "$(git -C "$CORE_SRC" rev-list --count "$main0..main")" = 1 ]
  agm_rebase() { "$AGM" job run d kernel -- git rebase -q main; }
  agm_rebase
  run job merge d
  [ "$status" -eq 0 ]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$(git -C "$(jd d)/kernel" rev-parse HEAD)" ]

  # the branch gone
  job new g kernel >/dev/null
  git -C "$CORE_SRC" worktree remove "$(jd g)/kernel"
  git -C "$CORE_SRC" branch -q -D g
  run job merge g
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: no branch g in"* ]]
  run job merge nosuch
  [ "$status" -eq 1 ]
  [[ "$output" == *"no job 'nosuch'"* ]]
}

@test "remove -f: asks, says what would be lost, then removes" {
  job new u kernel >/dev/null
  commit "$(jd u)/kernel" lost-file
  # no terminal and no -y: it asks for -y, nothing done
  run job remove -f u </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"change lost-file"* ]]
  [[ "$output" == *"pass -y"* ]]
  [ -d "$(jd u)/kernel" ]
  run job remove -f -y u
  [ "$status" -eq 0 ]
  [ ! -e "$(jd u)" ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/u
  run git -C "$CORE_SRC" worktree list
  [ "${#lines[@]}" -eq 1 ]
}

@test "remove: the job's branch counts when its worktree is gone or on another branch" {
  # the worktree deleted by hand, a commit left on the branch
  job new a kernel >/dev/null
  commit "$(jd a)/kernel" wip-a
  rm -rf "$(jd a)/kernel"
  run job list
  [[ "$output" == *"a"$'\t'"a"$'\t'"kernel"$'\t'"missing"* ]]
  run job remove a
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: 1 commits not in main"* ]]
  run job remove -f a </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"change wip-a"* && "$output" == *"pass -y"* ]]
  git -C "$CORE_SRC" show-ref --verify -q refs/heads/a
  run job remove -f -y a
  [ "$status" -eq 0 ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/a

  # the worktree switched to another branch: the job's branch still holds the commit
  job new b kernel >/dev/null
  commit "$(jd b)/kernel" wip-b
  git -C "$(jd b)/kernel" switch -q -c other main
  run job remove b
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: 1 commits not in main"* ]]
  [ -d "$(jd b)/kernel" ]
}

@test "remove: refuses files in the job's directory that are in no worktree; -f lists them" {
  job new c kernel >/dev/null
  echo notes > "$(jd c)/NOTES.md"
  run job remove c
  [ "$status" -eq 1 ]
  [[ "$output" == *"in no worktree"* ]]
  [ -f "$(jd c)/NOTES.md" ]
  run job remove -f -y c
  [ "$status" -eq 0 ]
  [[ "$output" == *"NOTES.md"* ]]
  [ ! -e "$(jd c)" ]
}

@test "remove: empty directories and Claude Code's .claude/.cc-writes are no files in no worktree (anfs-u4nx)" {
  job new d kernel >/dev/null
  mkdir -p "$(jd d)/.claude/.cc-writes/x" "$(jd d)/empty/deeper"
  touch "$(jd d)/.claude/.cc-writes/x/scratch"
  run job remove d
  [ "$status" -eq 0 ]
  [ ! -e "$(jd d)" ]
  # a file beside the scratch still counts
  job new e kernel >/dev/null
  mkdir -p "$(jd e)/.claude/.cc-writes" "$(jd e)/empty"
  echo '{}' > "$(jd e)/.claude/settings.local.json"
  run job remove e
  [ "$status" -eq 1 ]
  [[ "$output" == *"in no worktree"* ]]
  run job remove -f -y e
  [[ "$output" == *"  .claude"* && "$output" != *"  empty"* ]]
}

@test "remove takes the job's TMPDIR and _PMM_SOCK_DIR with it" {
  job new one kernel >/dev/null
  job run one -- bash -c 'mkdir -p "$_PMM_SOCK_DIR/bats"'
  [ -d "$ANFS_JOB_TMP_DIR/anfs-job-$(id -u)-1" ] && [ -d "$ANFS_JOB_TMP_DIR/pmm-job-$(id -u)-1/bats" ]
  job remove one >/dev/null
  [ ! -e "$ANFS_JOB_TMP_DIR/anfs-job-$(id -u)-1" ] && [ ! -e "$ANFS_JOB_TMP_DIR/pmm-job-$(id -u)-1" ]
}

@test "a job may not be named main or master (64)" {
  run job new main kernel
  [ "$status" -eq 64 ]
  run job new master kernel
  [ "$status" -eq 64 ]
  [ "$(git -C "$CORE_SRC" worktree list | wc -l | tr -d ' ')" = 1 ]
}

@test "new: jobs made at the same moment get different numbers" {
  local j pids=()
  for j in p1 p2 p3 p4; do job new "$j" kernel >/dev/null & pids+=($!); done
  # those four, not a bare wait: that would wait for bats's own per-test timer too (BATS_TEST_TIMEOUT)
  wait "${pids[@]}"
  run bash -c 'for f in "$1"/*/jobs/*/.job.yml; do yq -r .number "$f"; done | sort -n | tr "\n" " "' _ "$ORGS"
  [ "$output" = "1 2 3 4 " ]
  [ ! -e "$ORGS/.numbers.lock" ]
}

@test "new: a dead holder's lock is broken once, under core's guard: waiters at the same moment still get different numbers; a live holder is 75 (anfs-x5mg)" {
  local j pid pids=()
  sh -c 'exit 0' & pid=$!
  wait "$pid"
  mkdir -p "$ORGS/.numbers.lock"
  echo "$pid" > "$ORGS/.numbers.lock/pid"
  for j in d1 d2 d3 d4; do job new "$j" kernel >/dev/null & pids+=($!); done
  wait "${pids[@]}"
  run bash -c 'for f in "$1"/*/jobs/*/.job.yml; do yq -r .number "$f"; done | sort -n | tr "\n" " "' _ "$ORGS"
  [ "$output" = "1 2 3 4 " ]
  [ ! -e "$ORGS/.numbers.lock" ]
  [ ! -e "$ORGS/.numbers.lock.break" ]

  mkdir "$ORGS/.numbers.lock"
  echo $$ > "$ORGS/.numbers.lock/pid"
  run job new d5 kernel
  [ "$status" -eq 75 ]
  [[ "$output" == *"another agm job create holds"*"held by pid $$"* ]]
  [ ! -e "$(jd d5)" ]
}

@test "a job wires no hooks" {
  job new h kernel >/dev/null
  run git -C "$(jd h)/kernel" config --get core.hooksPath
  [ "$status" -ne 0 ]
}

@test "a source on core's runner where core no longer is (core moved) is moved to this library's runner, and said" {
  git -C "$CORE_SRC" config core.hooksPath "$T/sources/core/distro/lib/anfs/git-hooks"
  run job new h kernel
  [ "$status" -eq 0 ]
  [[ "$output" == *"core.hooksPath moved to"*"(from $T/sources/core/distro/lib/anfs/git-hooks)"* ]] || { echo "$output"; false; }
  [ "$(git -C "$(jd h)/kernel" config --get core.hooksPath)" = "$ANFS_LIB/git-hooks" ]
  # a missing path of the repo's own: said, left alone
  git -C "$CORE_SRC" config core.hooksPath "$T/gone"
  run job new h2 kernel
  [[ "$output" == *"core.hooksPath"*"does not exist: no git hook runs there"* ]] || { echo "$output"; false; }
  [ "$(git -C "$CORE_SRC" config --get core.hooksPath)" = "$T/gone" ]
}

@test "with the runner's fixed place there (anfs/core's link), a job moves a source off a checkout's runner to it" {
  mkdir -p "$HOME/.local/lib"; ln -s "$ANFS_LIB/git-hooks" "$HOME/.local/lib/anfs-git-hooks"
  git -C "$CORE_SRC" config core.hooksPath "$ANFS_LIB/git-hooks"
  run job new h kernel
  [ "$status" -eq 0 ]
  [ "$(git -C "$CORE_SRC" config --get core.hooksPath)" = "$HOME/.local/lib/anfs-git-hooks" ]
}

@test "completion: jobs from the file names" {
  job new one kernel >/dev/null
  run "$AGM" __complete job show ""
  [ "$output" = one ]
  run "$AGM" __complete job new j ""
  [[ "$output" == *kernel* && "$output" == *extensions* ]]
}

@test "agm job and its cd, through agm's shell function; anfs work and agm work are gone" {
  ln -s "$CORE/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$AGM" "$HOME/.local/bin/agm"
  run "$HOME/.local/bin/agm" job new one kernel
  [ "$status" -eq 0 ]
  run "$HOME/.local/bin/agm" job path one kernel
  [ "$output" = "$(jd one)/kernel" ]
  run "$HOME/.local/bin/agm" job bogus
  [ "$status" -eq 64 ]
  [[ "$output" == *"agm: unknown command 'job bogus'"* ]]
  # the binary's cd says the function is missing, and the cd that works (cli.sh: 69)
  run "$HOME/.local/bin/agm" job cd one kernel
  [ "$status" -eq 69 ] && [[ "$output" == *'agm job cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(agm job path one kernel)"'* ]]
  # agm job cd, through core's shell init (anfs_complete reads agm's cd from its __schema) and
  # _anfs_cd (sh/10-lib/anfs.sh), from agm's own function (sh/20-tools/agm.sh); its REPO completes
  # to the job's repos, scratch and vms
  run bash -c 'PATH="$HOME/.local/bin:$PATH" ANFS_CLI_SHELL=bash _ANFS_SHELL_LIB="$3"; . "$1"; . "$2"; . "$4"
    agm job cd one kernel && pwd' _ \
    "$CORE/packages/core/home/.config/sh/10-lib/anfs-shell.sh" "$CORE/packages/core/home/.config/sh/10-lib/anfs.sh" \
    "$CORE/distro/lib/anfs" "$CORE/packages/agm/home/.config/sh/20-tools/agm.sh"
  [ "$status" -eq 0 ]
  [ "$output" = "$(jd one)/kernel" ]
  run "$HOME/.local/bin/agm" __complete job cd one ""
  [ "$output" = "kernel
scratch
vms" ]
  run "$HOME/.local/bin/anfs" work list
  [ "$status" -eq 64 ]
  run "$HOME/.local/bin/agm" work list
  [ "$status" -eq 64 ]
}

@test "a job is in XDG data (anfs/organizations/<org>/jobs), and nothing else appears in home outside XDG (anfs-46eb9, anfs-384f5); ANFS_JOBS_HOME is not read" {
  export ANFS_JOBS_HOME="$T/elsewhere"
  run job new one kernel
  [ "$status" -eq 0 ]
  [ -f "$XDG_DATA_HOME/anfs/organizations/anfs/jobs/one/.job.yml" ]
  [ "$(job_key one org)" = anfs ]
  [ "$("$AGM" job path one)" = "$XDG_DATA_HOME/anfs/organizations/anfs/jobs/one" ]
  [ ! -e "$T/elsewhere" ]
  [ -z "$(ls -A "$HOME" | grep -vxE '\.config|\.local|\.cache')" ]
}

@test "path: a job's scratch (the cache) and vms are the paths register's; -p makes them; show lists its VMs (anfs-61j5z)" {
  job new one kernel >/dev/null
  run job path one scratch
  [ "$status" -eq 0 ]
  [ "$output" = "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch" ]
  [ ! -e "$output" ]
  run job path one vms -p
  [ "$output" = "$(jd one)/machines" ]
  [ -d "$(jd one)/machines" ]
  [ "$("$AGM" __grant job path one vms -p </dev/null | tr '\0' '\n' | head -1)" = write ]
  [ "$("$AGM" __grant job path one vms </dev/null | tr '\0' '\n' | head -1)" = read ]
  mkdir -p "$(jd one)/machines/deb"
  printf 'machines:\n  deb:\n    image: anfs/debian-13\n    gui: vnc\n' > "$(jd one)/machines/deb/pmm.yml"
  run job show one
  [ "$status" -eq 0 ]
  [[ "$output" == *"Scratch: ~/.cache/anfs/organizations/anfs/jobs/one/scratch"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"deb"*"~/.local/share/anfs/organizations/anfs/jobs/one/machines/deb  machines deb"* ]]
  run job show one --json
  [ "$(yq -p json -r '.vms[0] | [.name, .path, .machines] | join("|")' <<< "$output")" = "deb|$(jd one)/machines/deb|deb" ]
  [ "$(yq -p json -r '.scratch' <<< "$output")" = "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch" ]
  # its status is the job's (it was created's time)
  [ "$(yq -p json -r '.status' <<< "$output")" = clean ]
}

@test "remove: takes the job's scratch with it; a test VM's project is refused, and named (anfs-61j5z)" {
  job new one kernel >/dev/null
  mkdir -p "$("$AGM" job path one scratch)" && : > "$("$AGM" job path one scratch)/log"
  run job remove -n one
  [[ "$output" == *"delete   ~/.cache/anfs/organizations/anfs/jobs/one (the job's scratch)"* ]] || { echo "$output"; return 1; }
  job remove one >/dev/null
  [ ! -e "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one" ] && [ ! -e "$(jd one)" ]
  job new two kernel >/dev/null
  mkdir -p "$(jd two)/machines/deb" && printf 'machines: {deb: {}}\n' > "$(jd two)/machines/deb/pmm.yml"
  run job remove two
  [ "$status" -eq 1 ]
  [[ "$output" == *"test VMs in ~/.local/share/anfs/organizations/anfs/jobs/two/machines (pmm remove their machines first)"* ]] || { echo "$output"; return 1; }
  [ -f "$(jd two)/machines/deb/pmm.yml" ]
}

@test "machine.yml's paths: puts the organisations' root elsewhere: agm makes, finds and lists jobs there (anfs-61j5z, anfs-384f5)" {
  printf 'paths:\n  data.organizations: %s/fast/orgs\n' "$T" >> "$HOME/.config/anfs/machine.yml"
  run job new one kernel
  [ "$status" -eq 0 ]
  [ -f "$T/fast/orgs/anfs/jobs/one/.job.yml" ] && [ ! -e "$(jd one)" ]
  [ "$("$AGM" job path one)" = "$T/fast/orgs/anfs/jobs/one" ]
  [ "$("$AGM" job path one vms)" = "$T/fast/orgs/anfs/jobs/one/machines" ]
  run job list
  [[ "$output" == one* ]]
}

# --- jobs named for their item (anfs-6koq4, chipmunk) ------------------------------------------------

# A dsm on PATH (anfs_tool_bin's ~/.local/bin) that knows two items: anfs-pfjaa (name venture,
# also found by its name) and anfs-n0als (no name); a unit agm; any other is no item. Its store
# show of anfs-pfjaa, when $HOME/.fake-store is there: the store's space anfs/tech
fake_items() {
  cat > "$HOME/.local/bin/dsm" <<'DSM'
#!/bin/sh
if [ "$1 $2" = "store show" ]; then
  [ -f "$HOME/.fake-store" ] && [ "$3" = anfs-pfjaa ] && { echo '{"store":"tech","space":"anfs/tech"}'; exit 0; }
  exit 1
fi
[ "$1 $2" = "item show" ] || exit 64
case "$3" in
  anfs-pfjaa|venture) echo '{"id":"anfs-pfjaa","kind":"plan","name":"venture"}' ;;
  anfs-n0als) echo '{"id":"anfs-n0als","kind":"bug","name":null}' ;;
  agm) echo '{"id":"agm","kind":"unit","name":null}' ;;
  *) echo "dsm: no item or unit $3" >&2; echo "next: dsm item list" >&2; exit 1 ;;
esac
DSM
  chmod +x "$HOME/.local/bin/dsm"
}

@test "new --item: <alias>-<word>, the item in .job.yml; no word: the alias, -2 when taken; list and show say it" {
  fake_items
  run job new --item anfs-pfjaa --name workflow kernel extensions
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"Job venture-workflow (number 1, item anfs-pfjaa)"* ]] || { echo "$output"; false; }
  [ "$(job_key venture-workflow item)" = anfs-pfjaa ]
  [ "$(job_key venture-workflow branch)" = venture-workflow ]
  [ "$(git -C "$(jd venture-workflow)/extensions" symbolic-ref --short HEAD)" = venture-workflow ]
  # by its alias too; no word: the alias alone, then -2, -3 (a branch of the name counts as taken)
  job new --item venture kernel >/dev/null
  [ "$(job_key venture item)" = anfs-pfjaa ]
  job new --item anfs-pfjaa kernel >/dev/null
  [ -f "$(jd venture-2)/.job.yml" ]
  git -C "$CORE_SRC" branch venture-3
  job new --item anfs-pfjaa kernel >/dev/null
  [ -f "$(jd venture-4)/.job.yml" ] && [ ! -e "$(jd venture-3)" ]
  # a word that clashes is refused (named, not suffixed)
  run job new --item anfs-pfjaa --name workflow kernel
  [ "$status" -eq 73 ]
  # an item with no alias: its id; -n says the item and makes nothing
  run job new -n --item anfs-n0als --name fix kernel
  [ "$status" -eq 0 ]
  [[ "$output" == *"anfs-n0als-fix"*"item anfs-n0als"* ]] || { echo "$output"; false; }
  [ ! -e "$(jd anfs-n0als-fix)" ]
  # no item, a unit, --name without --item, nothing at all
  run job new --item anfs-zzzzz kernel
  [ "$status" -ne 0 ] && [[ "$output" == *"no item anfs-zzzzz here: no item or unit anfs-zzzzz"* ]] || { echo "$output"; false; }
  run job new --item agm kernel
  [ "$status" -ne 0 ] && [[ "$output" == *"agm is no item"* ]]
  run job new one --name x kernel
  [ "$status" -eq 64 ]
  run job new
  [ "$status" -eq 64 ] && [[ "$output" == *"a job's name, or --item <id>"* ]]
  # a job without one has none
  job new plain kernel >/dev/null
  [ "$(job_key plain item)" = null ]
  run job list
  [[ "$output" == *"venture-workflow"$'\t'"venture-workflow"$'\t'"kernel extensions"$'\t'"clean"$'\t'"1"$'\t'"anfs-pfjaa"* ]] || { echo "$output"; false; }
  run job show venture-workflow
  [[ "$output" == *"Item: anfs-pfjaa"* ]] || { echo "$output"; false; }
  run env -u _ANFS_TABLE "$AGM" --json job show plain
  [ "$(yq -p json -r '.item' <<< "$output")" = null ]
}

@test "a commit in a job for an item gets its Dsm-Item: (agm git check commit-msg, through the hook runner); one that names an item keeps its own" {
  fake_items
  job new --item anfs-pfjaa --name workflow kernel >/dev/null
  job new plain kernel >/dev/null
  local wt="$(jd venture-workflow)/kernel"
  # the hook runner, as a source's core.hooksPath has it, with agm its only checker
  ln -s "$AGM" "$T/sys/agm"
  export _ANFS_GIT_CHECKERS="agm:commit-msg" _ANFS_HOOKS_PIECES="$T/no-pieces"
  local hooks="$CORE/distro/lib/anfs/git-hooks"
  echo a > "$wt/a"; git -C "$wt" add a
  git -C "$wt" -c core.hooksPath="$hooks" commit -q -m "One change" -m "Its body."
  run git -C "$wt" log -1 --format=%B
  [[ "$output" == *$'Its body.\n\nDsm-Item: anfs-pfjaa'* ]] || { echo "$output"; false; }
  # an existing trailer block: the item joins it, once
  echo b > "$wt/b"; git -C "$wt" add b
  git -C "$wt" -c core.hooksPath="$hooks" commit -q -m "Two" -m "Co-Authored-By: X <x@x>"
  [ "$(git -C "$wt" log -1 --format=%B | grep -c .)" -eq 3 ]
  git -C "$wt" log -1 --format=%B | grep -qx 'Dsm-Item: anfs-pfjaa'
  [ "$(git -C "$wt" log -1 --format='%(trailers:key=Co-Authored-By,valueonly)' | head -1)" = "X <x@x>" ]
  # its own item stays, none added
  echo c > "$wt/c"; git -C "$wt" add c
  git -C "$wt" -c core.hooksPath="$hooks" commit -q -m "Three" -m "Dsm-Item: anfs-other1"
  [ "$(git -C "$wt" log -1 --format='%(trailers:key=Dsm-Item,valueonly)' | sed '/^$/d')" = anfs-other1 ]
  # a job with no item, and the source's own clone: nothing added
  echo d > "$(jd plain)/kernel/d"; git -C "$(jd plain)/kernel" add d
  git -C "$(jd plain)/kernel" -c core.hooksPath="$hooks" commit -q -m "Four"
  [ "$(git -C "$(jd plain)/kernel" log -1 --format=%B | sed '/^$/d')" = Four ]
  echo e > "$CORE_SRC/e"; git -C "$CORE_SRC" add e
  git -C "$CORE_SRC" -c core.hooksPath="$hooks" commit -q -m "Five"
  [ "$(git -C "$CORE_SRC" log -1 --format=%B | sed '/^$/d')" = Five ]
}

@test "update name=: each repo's branch and worktree, the directory and its scratch move; item= sets the item; -n changes nothing" {
  fake_items
  job new spike kernel extensions >/dev/null
  commit "$(jd spike)/kernel"
  local tip; tip=$(git -C "$(jd spike)/kernel" rev-parse HEAD)
  echo wip > "$(jd spike)/extensions/untracked"
  mkdir -p "$("$AGM" job path spike scratch)"
  echo demo > "$("$AGM" job path spike scratch)/README.md"
  mkdir -p "$(jd spike)/notes" && echo n > "$(jd spike)/notes/n.md"
  run job update -n spike name=venture-workflow item=anfs-pfjaa
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"item anfs-pfjaa (was none)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"branch spike -> venture-workflow in ~/.local/share/anfs/sources/anfs/kernel; worktree -> ~/.local/share/anfs/organizations/anfs/jobs/venture-workflow/kernel"* ]] || { echo "$output"; false; }
  [[ "$output" == *"~/.cache/anfs/organizations/anfs/jobs/spike -> ~/.cache/anfs/organizations/anfs/jobs/venture-workflow (its scratch and sandbox)"* ]] || { echo "$output"; false; }
  [ -d "$(jd spike)/kernel" ] && [ "$(job_key spike item)" = null ]
  run job update spike name=venture-workflow item=venture
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ ! -e "$(jd spike)" ] && [ ! -e "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/spike" ]
  local d="$(jd venture-workflow)"
  [ "$(job_key venture-workflow branch)" = venture-workflow ]
  [ "$(job_key venture-workflow item)" = anfs-pfjaa ]
  for r in kernel extensions; do
    [ "$(git -C "$d/$r" symbolic-ref --short HEAD)" = venture-workflow ]
    ! git -C "$SOURCES/anfs/$r" show-ref --verify -q refs/heads/spike
    git -C "$SOURCES/anfs/$r" worktree list --porcelain | grep -qx "worktree $d/$r"
  done
  [ "$(git -C "$d/kernel" rev-parse HEAD)" = "$tip" ]
  [ "$(cat "$d/extensions/untracked")" = wip ] && [ -f "$d/notes/n.md" ]
  [ "$(cat "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/venture-workflow/scratch/README.md")" = demo ]
  [ "$("$AGM" job path venture-workflow scratch)" = "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/venture-workflow/scratch" ]
  run job show venture-workflow
  [[ "$output" == *"kernel"*"branch venture-workflow, 1 ahead of main"* ]] || { echo "$output"; false; }
  # item= takes it off; a name taken (a job, a branch) is 73; a bad field is 64
  job update venture-workflow item= >/dev/null
  [ "$(job_key venture-workflow item)" = null ]
  job new other kernel >/dev/null
  run job update venture-workflow name=other
  [ "$status" -eq 73 ]
  git -C "$CORE_SRC" branch taken
  run job update venture-workflow name=taken
  [ "$status" -eq 73 ] && [[ "$output" == *"a branch taken is in"* ]]
  run job update venture-workflow colour=red
  [ "$status" -eq 64 ]
  # and it merges and goes as any job
  git -C "$CORE_SRC" branch -D taken -q
  rm "$d/extensions/untracked"
  job merge venture-workflow >/dev/null
  job remove venture-workflow >/dev/null 2>&1 || job remove -f -y venture-workflow >/dev/null
  [ ! -e "$d" ]
}

@test "update name=: refused while an agent works in the job, or a shell is in it; nothing moves" {
  job new spike kernel >/dev/null
  ANFS_ACTOR=acme:abcd1234 "$AGM" hook run before-edit -- "$(jd spike)/kernel/README" >/dev/null
  run job update spike name=renamed
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused"*"not renamed: acme:abcd1234 is working in it (an edit "*" ago)"* ]] || { echo "$output"; false; }
  [ -d "$(jd spike)/kernel" ] && [ ! -e "$(jd renamed)" ]
  git -C "$CORE_SRC" show-ref --verify -q refs/heads/spike
  # its session's end frees it
  ANFS_ACTOR=acme:abcd1234 "$AGM" hook run stop --dir "$T" >/dev/null
  # a shell in its scratch (the person's, sandboxed there): refused, named
  mkdir -p "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/spike/scratch"
  (cd "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/spike/scratch" && exec sleep 60) </dev/null >/dev/null 2>&1 &
  local pid=$!
  sleep 0.3
  run job update spike name=renamed
  kill "$pid" 2>/dev/null || true
  [ "$status" -eq 1 ]
  [[ "$output" == *"sleep (pid $pid) is in it (~/.cache/anfs/organizations/anfs/jobs/spike/scratch)"* ]] || { echo "$output"; false; }
  [ -d "$(jd spike)/kernel" ]
  # this shell's sandbox on in the job, and this shell in it
  ANFS_AGM_SANDBOX=spike run job update spike name=renamed
  [ "$status" -eq 1 ] && [[ "$output" == *"its sandbox is on in this shell"* ]]
  wait "$pid" 2>/dev/null || true
  run job update spike name=renamed
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(git -C "$(jd renamed)/kernel" symbolic-ref --short HEAD)" = renamed ]
}

@test "a job pins its space (anfs-0zvi6): --space, the item's store's, ANFS_SPACE, the directory, a job's worktree; env exports it" {
  mkdir -p "$(spd anfs/tech)/notes"
  printf 'id: techtech01\n' > "$(spd anfs/tech)/space.yml"
  cd "$(spd anfs/tech)/notes"
  job new here kernel >/dev/null
  [ "$(job_key here space)" = anfs/tech ] && [ "$(job_key here org)" = anfs ]
  run job env here
  [[ "$output" == *"export ANFS_SPACE=anfs/tech"* ]] || { echo "$output"; false; }
  # in a job's worktree: the job's space
  cd "$(jd here)/kernel"
  job new nested kernel >/dev/null
  [ "$(job_key nested space)" = anfs/tech ]
  cd "$HOME"
  ANFS_SPACE=techtech01 job new byenv kernel >/dev/null
  [ "$(job_key byenv space)" = anfs/tech ]
  job new byflag --space anfs/tech kernel >/dev/null
  [ "$(job_key byflag space)" = anfs/tech ]
  run job new bad --space anfs/nope kernel
  [ "$status" -ne 0 ] && [ ! -e "$(jd bad)" ]
  # none: no space: key, ANFS_SPACE its organisation
  job new none kernel >/dev/null
  [ "$(job_key none space)" = null ]
  run job env none
  [[ "$output" == *"export ANFS_SPACE=anfs"$'\n'* || "$output" == *"export ANFS_SPACE=anfs" ]] || { echo "$output"; false; }
  # an item's job: its store's space, from anywhere (dsm store show <id>)
  fake_items
  touch "$HOME/.fake-store"
  job new --item anfs-pfjaa --name pinned kernel >/dev/null
  [ "$(job_key venture-pinned space)" = anfs/tech ]
}
