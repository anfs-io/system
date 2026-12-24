#!/usr/bin/env bats
# agm work (lib/agm/work.sh; anfs work, anfs/anfs's anfs-work, until anfs-x11ls): jobs made of git worktrees, against sources that are
# clones of local bare repos, and a space's repository cloned by the real wsm (this checkout's). No
# network. In a temp HOME with the XDG variables inside it; ~/.local/lib/anfs is this checkout's.
# Run: timeout 300 bats packages/agm/tests/work.bats </dev/null

load ../../core/tests/not
load ../../core/tests/orgs

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)
unset ANFS_WORK_JOB ANFS_WORK_NUMBER ROUNDTRIP_SRC_ROOT PMM_SOCK_DIR PMM_SSH_PORT_BASE

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON ANFS_ISO_HOME
  unset WSM_CONFIG_HOME WSM_DATA_HOME WSM_STATE_HOME WSM_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  export GIT_AUTHOR_NAME=tester GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=tester GIT_COMMITTER_EMAIL=t@t
  export ANFS_WORK_TMP="$T/tmp"
  # the work home and the spaces' home: XDG's (work.sh's anfs_work_home, paths.sh's anfs_spaces_home)
  WORK_HOME="$XDG_DATA_HOME/anfs/work" SPACES="$XDG_DATA_HOME/anfs/spaces"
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

work() { "$AGM" work "$@"; }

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
job_key() { yq -r ".$2" "$WORK_HOME/$1/.job.yml"; }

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
  [ -d "$SPACES/anfs-dev/docs/.git" ]
}

@test "new with two repos: two worktrees on branch <job>, .job.yml, number 1; the next gets 2" {
  run work new one kernel extensions
  [ "$status" -eq 0 ]
  [[ "$output" == *"Job one (number 1)"* ]]
  for r in kernel extensions; do
    [ "$(git -C "$WORK_HOME/one/$r" symbolic-ref --short HEAD)" = one ]
    [ "$(git -C "$WORK_HOME/one/$r" rev-parse --git-common-dir)" = "$SOURCES/anfs/$r/.git" ]
  done
  [ "$(job_key one number)" = 1 ]
  [ "$(job_key one branch)" = one ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$WORK_HOME/one/.job.yml")" = "kernel extensions" ]
  # the live clones stay on main
  [ "$(git -C "$CORE_SRC" symbolic-ref --short HEAD)" = main ]
  run work new two
  [ "$status" -eq 0 ]
  [ "$(job_key two number)" = 2 ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$WORK_HOME/two/.job.yml")" = kernel ]
}

@test "after removing the first job, a third gets its number" {
  work new one kernel >/dev/null
  work new two kernel >/dev/null
  work remove one >/dev/null
  work new three kernel >/dev/null
  [ "$(job_key three number)" = 1 ]
}

@test "new: --from cuts the branch from REF; a job that exists is 73" {
  commit "$CORE_SRC"
  run work new old kernel --from main~1
  [ "$status" -eq 0 ]
  [ "$(git -C "$WORK_HOME/old/kernel" rev-parse HEAD)" = "$(git -C "$CORE_SRC" rev-parse main~1)" ]
  run work new old kernel
  [ "$status" -eq 73 ]
}

@test "a repository of a space is found through space.yml and gets a worktree" {
  docs_space
  run work new d kernel docs
  [ "$status" -eq 0 ]
  [ "$(git -C "$WORK_HOME/d/docs" symbolic-ref --short HEAD)" = d ]
  [ "$(git -C "$WORK_HOME/d/docs" rev-parse --git-common-dir)" = "$SPACES/anfs-dev/docs/.git" ]
}

@test "a repository of a nested space is found through wsm repo list's dir" {
  local dev url
  dev=$(mksource lgat)
  url=$(mkbare spaces/web)
  mkdir -p "$dev/spaces/tech/site"
  printf 'repositories:\n  - url: %s\n    path: repos/web\n' "$url" > "$dev/spaces/tech/site/space.yml"
  git -C "$dev" add -A && git -C "$dev" commit -q -m spaces
  ln -s "$CORE/packages/wsm/home/.local/bin/wsm" "$HOME/.local/bin/wsm"
  run work new w kernel web
  [ "$status" -eq 1 ]
  "$HOME/.local/bin/wsm" install lgat/tech/site >/dev/null
  run work new w kernel web
  [ "$status" -eq 0 ]
  [ "$(git -C "$WORK_HOME/w/web" rev-parse --git-common-dir)" = "$SPACES/lgat/tech/site/repos/web/.git" ]
}

@test "add: another repo joins a job on its branch; one already in it is left alone" {
  work new one kernel >/dev/null
  run work add one extensions
  [ "$status" -eq 0 ]
  [ "$(git -C "$WORK_HOME/one/extensions" symbolic-ref --short HEAD)" = one ]
  [ "$(yq -r '[.repos[].name] | join(" ")' "$WORK_HOME/one/.job.yml")" = "kernel extensions" ]
  run work add one kernel
  [ "$status" -eq 0 ]
  [[ "$output" == *"kernel is in job one already"* ]]
  run work add nope kernel
  [ "$status" -eq 1 ]
}

@test "refused: a local-path source, an unknown repo, a job name that is not a branch name (64)" {
  mklocal mine
  run work new l mine
  [ "$status" -eq 1 ]
  [[ "$output" == *"local path"* ]]
  [ ! -e "$WORK_HOME/l" ]
  run work new u nosuch
  [ "$status" -eq 1 ]
  [ ! -e "$WORK_HOME/u" ]
  run work new "a/b" kernel
  [ "$status" -eq 64 ]
  run work new "bad..name" kernel
  [ "$status" -eq 64 ]
  run work new "-x" kernel
  [ "$status" -eq 64 ]
}

@test "a failure part way leaves nothing behind" {
  # anfs/extensions's clone has the branch checked out already: its worktree cannot be made
  git -C "$STACK_SRC" checkout -q -b half
  run work new half kernel extensions
  [ "$status" -eq 1 ]
  [ ! -e "$WORK_HOME/half" ]
  run git -C "$CORE_SRC" worktree list
  [ "${#lines[@]}" -eq 1 ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/half
}

@test "env: the isolation variables; two jobs' values differ" {
  work new one kernel >/dev/null
  work new two kernel >/dev/null
  run work env one
  [ "$status" -eq 0 ]
  # the switch first: a job's tests never run through it
  [ "${lines[0]}" = "unset ANFS_WORK ANFS_WORK_SAID ANFS_EVENT_SPOOL" ]
  local uid; uid=$(id -u)
  [[ "$output" == *"export ANFS_WORK_JOB=one"* ]]
  [[ "$output" == *"export ROUNDTRIP_SRC_ROOT=$WORK_HOME/one"* ]]
  [[ "$output" == *"export PMM_SOCK_DIR=$ANFS_WORK_TMP/pmm-work-$uid-1"* ]]
  [[ "$output" == *"export PMM_SSH_PORT_BASE=2322"* ]]
  [[ "$output" == *"export TMPDIR=$ANFS_WORK_TMP/anfs-work-$uid-1"* ]]
  local one="$output"
  run work env two
  [[ "$output" == *"export PMM_SSH_PORT_BASE=2422"* ]]
  [[ "$output" == *"pmm-work-$uid-2"* && "$output" == *"anfs-work-$uid-2"* ]]
  [ "$output" != "$one" ]
  # what it prints is for eval
  eval "$(work env two)"
  [ "$ANFS_WORK_JOB" = two ] && [ "$PMM_SSH_PORT_BASE" = 2422 ]
}

@test "run: the command runs in the job's directory with the variables; its status is run's" {
  work new one kernel >/dev/null
  run work run one -- bash -c 'echo "$PWD $ANFS_WORK_JOB $PMM_SSH_PORT_BASE $TMPDIR"; [ -d "$TMPDIR" ]; exit 7'
  [ "$status" -eq 7 ]
  [ "$output" = "$WORK_HOME/one one 2322 $ANFS_WORK_TMP/anfs-work-$(id -u)-1" ]
  run work run one
  [ "$status" -eq 64 ]
  # with a repo: in its worktree
  run work run one kernel -- pwd
  [ "$status" -eq 0 ]
  [ "$output" = "$WORK_HOME/one/kernel" ]
  run work run one docs -- pwd
  [ "$status" -eq 1 ]
}

@test "run: ANFS_WORK exported in the shell does not reach the command" {
  work new one kernel >/dev/null
  ANFS_WORK=one ANFS_WORK_SAID=one run work run one -- bash -c 'echo "${ANFS_WORK-unset} ${ANFS_WORK_SAID-unset} $ANFS_WORK_JOB"'
  [ "$status" -eq 0 ]
  [ "$output" = "unset unset one" ]
  # and env's lines, eval'd, take it away
  ANFS_WORK=one run bash -c 'eval "$("$1" work env one)"; echo "${ANFS_WORK-unset}"' _ "$AGM"
  [ "$output" = unset ]
}

@test "run and env: a dispatched run's ANFS_EVENT_SPOOL does not reach the command" {
  work new one kernel >/dev/null
  ANFS_EVENT_SPOOL="$BATS_TEST_TMPDIR/spool" run work run one -- bash -c 'echo "${ANFS_EVENT_SPOOL-unset}"'
  [ "$status" -eq 0 ]
  [ "$output" = unset ]
  ANFS_EVENT_SPOOL="$BATS_TEST_TMPDIR/spool" run bash -c 'eval "$("$1" work env one)"; echo "${ANFS_EVENT_SPOOL-unset}"' _ "$AGM"
  [ "$output" = unset ]
}

@test "path and show" {
  work new one kernel extensions >/dev/null
  run work path one
  [ "$output" = "$WORK_HOME/one" ]
  run work path one extensions
  [ "$output" = "$WORK_HOME/one/extensions" ]
  run work path one docs
  [ "$status" -eq 1 ]
  commit "$WORK_HOME/one/kernel"
  run work show one
  [ "$status" -eq 0 ]
  [[ "$output" == *"Name: one"*"Number: 1"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"kernel"*"branch one, 1 ahead of main"* ]]
  [[ "$output" == *"PMM_SSH_PORT_BASE=2322"* ]]
  [ "${lines[-1]}" = "run its tools on live data: ANFS_WORK=one <tool> ..." ]
  run work show one --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.job, .number, (.repos[] | select(.name == "kernel") | .branch + " " + .ahead)] | join("|")' <<< "$output")" = "one|1|one 1" ] || { echo "$output"; return 1; }
  [ "$(yq -p json -r '.env[] | select(. == "PMM_SSH_PORT_BASE=*")' <<< "$output")" = PMM_SSH_PORT_BASE=2322 ]
  run work cd one
  [ "$status" -eq 1 ]
  [[ "$output" == *"shell function"* ]]
}

@test "list: clean, dirty, ahead, merged, and its --json keys" {
  work new c kernel >/dev/null
  work new d kernel >/dev/null
  work new a kernel extensions >/dev/null
  work new m kernel >/dev/null
  echo x > "$WORK_HOME/d/kernel/new-file"
  commit "$WORK_HOME/a/kernel"
  commit "$WORK_HOME/a/extensions"
  commit "$WORK_HOME/m/kernel"
  git -C "$CORE_SRC" merge -q --no-edit m
  run work list
  [ "$status" -eq 0 ]
  [[ "$output" == *"c"$'\t'"c"$'\t'"kernel"$'\t'"clean"$'\t'"1"* ]]
  [[ "$output" == *"d"$'\t'"d"$'\t'"kernel"$'\t'"dirty"$'\t'"2"* ]]
  [[ "$output" == *"a"$'\t'"a"$'\t'"kernel extensions"$'\t'"ahead 2"$'\t'"3"* ]]
  [[ "$output" == *"m"$'\t'"m"$'\t'"kernel"$'\t'"merged"$'\t'"4"* ]]
  run env -u ANFS_TABLE "$AGM" --json work list
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[] | select(.job == "a") | .repos | join(",")')" = "kernel,extensions" ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0] | keys | sort | join(" ")')" = "branch job number repos status" ]
  # the list flags: a pattern over JOB, a status, a repo (a list key: any of its items), --sort
  run work list '[am]'
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "a m" ]
  run work list --status=dirty,ahead*
  [ "$(cut -f1 <<< "$output" | sort | paste -sd' ' -)" = "a d" ]
  run work list --repos=extensions
  [ "$(cut -f1 <<< "$output")" = "a" ]
  run work list --sort=-number --columns=job
  [ "$(paste -sd' ' - <<< "$output")" = "m a d c" ]
}

@test "remove: refuses dirty and unmerged; removes a merged job's worktrees, branches and directory" {
  work new d kernel >/dev/null
  echo x > "$WORK_HOME/d/kernel/new-file"
  run work remove d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: uncommitted changes"* ]]
  [ -d "$WORK_HOME/d/kernel" ]

  work new u kernel extensions >/dev/null
  commit "$WORK_HOME/u/extensions"
  run work remove u
  [ "$status" -eq 1 ]
  [[ "$output" == *"extensions: 1 commits not in main"* ]]

  work new m kernel extensions >/dev/null
  commit "$WORK_HOME/m/kernel"
  git -C "$CORE_SRC" merge -q --no-edit m
  run work remove m
  [ "$status" -eq 0 ]
  [ ! -e "$WORK_HOME/m" ]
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

@test "merge: fast-forwards each repo with commits, leaves the others; source.updated for each source that moved (anfs-591ku)" {
  export ANFS_EVENT_LOG=on
  work new f kernel extensions >/dev/null
  commit "$WORK_HOME/f/kernel"
  commit "$WORK_HOME/f/kernel" other
  local before tip
  before=$(git -C "$CORE_SRC" rev-parse main)
  tip=$(git -C "$WORK_HOME/f/kernel" rev-parse HEAD)
  run work merge f
  [ "$status" -eq 0 ]
  [[ "$output" == *"kernel"$'\t'"merged"$'\t'"2"$'\t'"${before:0:7}"$'\t'"${tip:0:7}"$'\t'"anfs/kernel"* ]]
  [[ "$output" == *"extensions"$'\t'"nothing to merge"* ]]
  [[ "$output" == *"not pushed"* ]]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$tip" ]
  [ "$(git -C "$CORE_SRC" symbolic-ref --short HEAD)" = main ]
  # a fast-forward: no merge commit
  [ "$(git -C "$CORE_SRC" rev-list --merges --count "$before..main")" = 0 ]
  [ "$(machine_events)" = "io.anfs.source.updated"$'\t'"anfs/kernel"$'\t'"$before"$'\t'"$tip" ]
  # again: nothing to merge, no event
  run work merge f
  [ "$status" -eq 0 ]
  [[ "$output" == *"kernel"$'\t'"nothing to merge"* ]]
  [[ "$output" != *"not pushed"* ]]
  [ "$(machine_events | wc -l | tr -d ' ')" = 1 ]
  # merged: remove takes it, the branches with it
  run work remove f
  [ "$status" -eq 0 ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/f
}

# Every path under HOME (but the cache a read fills) and each clone's refs, sorted: what a -n must leave as it was
tree() { (cd "$HOME" && find . -not -path ./.cache -not -path './.cache/*' | LC_ALL=C sort); git -C "$CORE_SRC" for-each-ref; git -C "$STACK_SRC" for-each-ref; }

@test "new -n, add -n: the directory, each worktree and branch; nothing made" {
  local before; before=$(tree)
  run work new -n p kernel extensions
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm work new p kernel extensions; nothing is changed (-n):"* ]]
  [[ "$output" == *"make     ~/.local/share/anfs/work/p and its .job.yml (branch p, number 1)"* ]]
  [[ "$output" == *"worktree kernel: ~/.local/share/anfs/work/p/kernel of ~/.local/share/anfs/sources/anfs/kernel, on a new branch p cut from main"* ]]
  [[ "$output" == *"worktree extensions: "* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ "$(tree)" = "$before" ]
  # a REF that is no commit: the run would refuse, so does the plan
  run work new -n p --from nope kernel
  [ "$status" -eq 1 ]
  [[ "$output" == *"refused  kernel: no commit 'nope'"* ]]
  [ "$(tree)" = "$before" ]
  work new p kernel >/dev/null
  before=$(tree)
  run work add -n p extensions kernel
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm work add p extensions kernel; nothing is changed (-n):"* ]]
  [[ "$output" == *"worktree extensions: ~/.local/share/anfs/work/p/extensions"*"on a new branch p cut from main"* ]]
  [[ "$output" == *"stays    kernel: in job p already"* ]]
  [ "$(tree)" = "$before" ]
}

@test "merge -n: every repo checked, the rows (would merge), main unmoved; remove -n: what goes, nothing removed" {
  export ANFS_EVENT_LOG=on
  work new f kernel extensions >/dev/null
  commit "$WORK_HOME/f/kernel"
  local before main tip
  main=$(git -C "$CORE_SRC" rev-parse main) tip=$(git -C "$WORK_HOME/f/kernel" rev-parse HEAD)
  before=$(tree)
  run work merge -n f
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm work merge f; nothing is changed (-n):"* ]]
  [[ "$output" == *"kernel"$'\t'"would merge"$'\t'"1"$'\t'"${main:0:7}"$'\t'"${tip:0:7}"$'\t'"anfs/kernel"* ]]
  [[ "$output" == *"extensions"$'\t'"nothing to merge"* ]]
  [[ "$output" == *"event    source.updated anfs/kernel"* ]]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$main" ]
  [ -z "$(machine_events)" ]
  [ "$(tree)" = "$before" ]
  # --json: the rows alone
  ANFS_TABLE= run "$AGM" --json work merge -n f
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = "would merge" ]
  # a repo that may not merge: the same refusal as the run
  echo x > "$WORK_HOME/f/kernel/dirt"
  run work merge -n f
  [ "$status" -eq 1 ]
  [[ "$output" == *"not merging job f, nothing merged: kernel: uncommitted changes"* ]]
  rm "$WORK_HOME/f/kernel/dirt"
  # remove: refused without -f (its commits not in main); -f -n names what is lost and what goes
  run work remove -n f
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: 1 commits not in main"* ]]
  run work remove -n -f f
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == "Plan for agm work remove -f f; nothing is changed (-n):"*"Removing job f loses:"* ]]
  [[ "$output" == *"worktree remove ~/.local/share/anfs/work/f/kernel"*"(--force)"* ]]
  [[ "$output" == *"branch   delete f in ~/.local/share/anfs/sources/anfs/kernel (-f: its commits not in main are lost)"* ]]
  [[ "$output" == *"branch   delete f in ~/.local/share/anfs/sources/anfs/extensions (merged into main)"* ]]
  [[ "$output" == *"delete   ~/.local/share/anfs/work/f (the job's directory)"* ]]
  [ "$(tree)" = "$before" ]
  # -f without -y, no terminal: the plan, then the question (77)
  run work remove -f f </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"agm work remove -f f will:"*"delete   ~/.local/share/anfs/work/f"* ]]
  [ "$(tree)" = "$before" ]
}

@test "merge --json: one row a repo, the full commits" {
  work new j kernel >/dev/null
  commit "$WORK_HOME/j/kernel"
  local before tip
  before=$(git -C "$CORE_SRC" rev-parse main)
  tip=$(git -C "$WORK_HOME/j/kernel" rev-parse HEAD)
  run env -u ANFS_TABLE "$AGM" --json work merge j
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -r '.[0] | [.repo, .status, .ahead, .source, .main, .base, .head, .from, .to] | join(" ")')" = "kernel merged 1 anfs/kernel main $before $tip ${before:0:7} ${tip:0:7}" ]
}

@test "merge: a space's repository merges with no event; it is no source" {
  export ANFS_EVENT_LOG=on
  docs_space
  work new s docs >/dev/null
  commit "$WORK_HOME/s/docs"
  run work merge s
  [ "$status" -eq 0 ]
  [[ "$output" == *"docs"$'\t'"merged"$'\t'"1"$'\t'*$'\t'"-"* ]]
  [ "$(git -C "$SPACES/anfs-dev/docs" rev-parse main)" = "$(git -C "$WORK_HOME/s/docs" rev-parse HEAD)" ]
  [ -z "$(machine_events | grep source.updated || true)" ]
}

@test "merge: a merge that fails after the checks names what was merged before it" {
  work new p extensions kernel >/dev/null
  commit "$WORK_HOME/p/extensions"
  commit "$WORK_HOME/p/kernel" clash
  # an untracked file the fast-forward would overwrite: git refuses, after the checks
  echo mine > "$CORE_SRC/clash"
  run work merge p
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: git merge --ff-only failed"*"(merged: extensions="*"; nothing rolled back)"* ]]
  [ "$(git -C "$STACK_SRC" rev-parse main)" = "$(git -C "$WORK_HOME/p/extensions" rev-parse HEAD)" ]
  [ "$(cat "$CORE_SRC/clash")" = mine ]
}

@test "merge: every repo checked first; one that may not merge merges none (anfs-591ku)" {
  local main0
  main0=$(git -C "$CORE_SRC" rev-parse main)
  # a dirty worktree
  work new d kernel extensions >/dev/null
  commit "$WORK_HOME/d/kernel"
  echo x > "$WORK_HOME/d/extensions/new-file"
  run work merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing merged"*"extensions: uncommitted changes"* ]]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$main0" ]
  rm "$WORK_HOME/d/extensions/new-file"

  # the clone not on main
  git -C "$CORE_SRC" checkout -q -b elsewhere
  run work merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: "*"is not on main (on elsewhere)"* ]]
  git -C "$CORE_SRC" checkout -q main

  # the clone's tracked tree changed
  echo y >> "$CORE_SRC/README"
  run work merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: "*"has uncommitted changes"* ]]
  git -C "$CORE_SRC" checkout -q -- README

  # the worktree on another commit than the branch's tip
  git -C "$WORK_HOME/d/kernel" checkout -q --detach HEAD~1
  run work merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: its worktree is not at the branch d's tip"* ]]
  git -C "$WORK_HOME/d/kernel" checkout -q d

  # main moved on: no fast-forward, rebase it
  commit "$CORE_SRC" moved
  run work merge d
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: main moved on"*"agm work run d kernel -- git rebase main"* ]]
  [ "$(git -C "$CORE_SRC" rev-list --count "$main0..main")" = 1 ]
  agm_rebase() { "$AGM" work run d kernel -- git rebase -q main; }
  agm_rebase
  run work merge d
  [ "$status" -eq 0 ]
  [ "$(git -C "$CORE_SRC" rev-parse main)" = "$(git -C "$WORK_HOME/d/kernel" rev-parse HEAD)" ]

  # the branch gone
  work new g kernel >/dev/null
  git -C "$CORE_SRC" worktree remove "$WORK_HOME/g/kernel"
  git -C "$CORE_SRC" branch -q -D g
  run work merge g
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: no branch g in"* ]]
  run work merge nosuch
  [ "$status" -eq 1 ]
  [[ "$output" == *"no job 'nosuch'"* ]]
}

@test "remove -f: asks, says what would be lost, then removes" {
  work new u kernel >/dev/null
  commit "$WORK_HOME/u/kernel" lost-file
  # no terminal and no -y: it asks for -y, nothing done
  run work remove -f u </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"change lost-file"* ]]
  [[ "$output" == *"pass -y"* ]]
  [ -d "$WORK_HOME/u/kernel" ]
  run work remove -f -y u
  [ "$status" -eq 0 ]
  [ ! -e "$WORK_HOME/u" ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/u
  run git -C "$CORE_SRC" worktree list
  [ "${#lines[@]}" -eq 1 ]
}

@test "remove: the job's branch counts when its worktree is gone or on another branch" {
  # the worktree deleted by hand, a commit left on the branch
  work new a kernel >/dev/null
  commit "$WORK_HOME/a/kernel" wip-a
  rm -rf "$WORK_HOME/a/kernel"
  run work list
  [[ "$output" == *"a"$'\t'"a"$'\t'"kernel"$'\t'"missing"* ]]
  run work remove a
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: 1 commits not in main"* ]]
  run work remove -f a </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"change wip-a"* && "$output" == *"pass -y"* ]]
  git -C "$CORE_SRC" show-ref --verify -q refs/heads/a
  run work remove -f -y a
  [ "$status" -eq 0 ]
  not git -C "$CORE_SRC" show-ref --verify -q refs/heads/a

  # the worktree switched to another branch: the job's branch still holds the commit
  work new b kernel >/dev/null
  commit "$WORK_HOME/b/kernel" wip-b
  git -C "$WORK_HOME/b/kernel" switch -q -c other main
  run work remove b
  [ "$status" -eq 1 ]
  [[ "$output" == *"kernel: 1 commits not in main"* ]]
  [ -d "$WORK_HOME/b/kernel" ]
}

@test "remove: refuses files in the job's directory that are in no worktree; -f lists them" {
  work new c kernel >/dev/null
  echo notes > "$WORK_HOME/c/NOTES.md"
  run work remove c
  [ "$status" -eq 1 ]
  [[ "$output" == *"in no worktree"* ]]
  [ -f "$WORK_HOME/c/NOTES.md" ]
  run work remove -f -y c
  [ "$status" -eq 0 ]
  [[ "$output" == *"NOTES.md"* ]]
  [ ! -e "$WORK_HOME/c" ]
}

@test "remove: empty directories and Claude Code's .claude/.cc-writes are no files in no worktree (anfs-u4nx)" {
  work new d kernel >/dev/null
  mkdir -p "$WORK_HOME/d/.claude/.cc-writes/x" "$WORK_HOME/d/empty/deeper"
  touch "$WORK_HOME/d/.claude/.cc-writes/x/scratch"
  run work remove d
  [ "$status" -eq 0 ]
  [ ! -e "$WORK_HOME/d" ]
  # a file beside the scratch still counts
  work new e kernel >/dev/null
  mkdir -p "$WORK_HOME/e/.claude/.cc-writes" "$WORK_HOME/e/empty"
  echo '{}' > "$WORK_HOME/e/.claude/settings.local.json"
  run work remove e
  [ "$status" -eq 1 ]
  [[ "$output" == *"in no worktree"* ]]
  run work remove -f -y e
  [[ "$output" == *"  .claude"* && "$output" != *"  empty"* ]]
}

@test "remove takes the job's TMPDIR and PMM_SOCK_DIR with it" {
  work new one kernel >/dev/null
  work run one -- bash -c 'mkdir -p "$PMM_SOCK_DIR/bats"'
  [ -d "$ANFS_WORK_TMP/anfs-work-$(id -u)-1" ] && [ -d "$ANFS_WORK_TMP/pmm-work-$(id -u)-1/bats" ]
  work remove one >/dev/null
  [ ! -e "$ANFS_WORK_TMP/anfs-work-$(id -u)-1" ] && [ ! -e "$ANFS_WORK_TMP/pmm-work-$(id -u)-1" ]
}

@test "a job may not be named main or master (64)" {
  run work new main kernel
  [ "$status" -eq 64 ]
  run work new master kernel
  [ "$status" -eq 64 ]
  [ "$(git -C "$CORE_SRC" worktree list | wc -l | tr -d ' ')" = 1 ]
}

@test "new: jobs made at the same moment get different numbers" {
  local j pids=()
  for j in p1 p2 p3 p4; do work new "$j" kernel >/dev/null & pids+=($!); done
  # those four, not a bare wait: that would wait for bats's own per-test timer too (BATS_TEST_TIMEOUT)
  wait "${pids[@]}"
  run bash -c 'for f in "$1"/*/.job.yml; do yq -r .number "$f"; done | sort -n | tr "\n" " "' _ "$WORK_HOME"
  [ "$output" = "1 2 3 4 " ]
  [ ! -e "$WORK_HOME/.numbers.lock" ]
}

@test "new: a dead holder's lock is broken once, under core's guard: waiters at the same moment still get different numbers; a live holder is 75 (anfs-x5mg)" {
  local j pid pids=()
  sh -c 'exit 0' & pid=$!
  wait "$pid"
  mkdir -p "$WORK_HOME/.numbers.lock"
  echo "$pid" > "$WORK_HOME/.numbers.lock/pid"
  for j in d1 d2 d3 d4; do work new "$j" kernel >/dev/null & pids+=($!); done
  wait "${pids[@]}"
  run bash -c 'for f in "$1"/*/.job.yml; do yq -r .number "$f"; done | sort -n | tr "\n" " "' _ "$WORK_HOME"
  [ "$output" = "1 2 3 4 " ]
  [ ! -e "$WORK_HOME/.numbers.lock" ]
  [ ! -e "$WORK_HOME/.numbers.lock.break" ]

  mkdir "$WORK_HOME/.numbers.lock"
  echo $$ > "$WORK_HOME/.numbers.lock/pid"
  run work new d5 kernel
  [ "$status" -eq 75 ]
  [[ "$output" == *"another agm work new holds"*"held by pid $$"* ]]
  [ ! -e "$WORK_HOME/d5" ]
}

@test "a job wires no hooks" {
  work new h kernel >/dev/null
  run git -C "$WORK_HOME/h/kernel" config --get core.hooksPath
  [ "$status" -ne 0 ]
}

@test "a source on core's runner where core no longer is (core moved) is moved to this library's runner, and said" {
  git -C "$CORE_SRC" config core.hooksPath "$T/sources/core/distro/lib/anfs/git-hooks"
  run work new h kernel
  [ "$status" -eq 0 ]
  [[ "$output" == *"core.hooksPath moved to"*"(from $T/sources/core/distro/lib/anfs/git-hooks)"* ]] || { echo "$output"; false; }
  [ "$(git -C "$WORK_HOME/h/kernel" config --get core.hooksPath)" = "$ANFS_LIB/git-hooks" ]
  # a missing path of the repo's own: said, left alone
  git -C "$CORE_SRC" config core.hooksPath "$T/gone"
  run work new h2 kernel
  [[ "$output" == *"core.hooksPath"*"does not exist: no git hook runs there"* ]] || { echo "$output"; false; }
  [ "$(git -C "$CORE_SRC" config --get core.hooksPath)" = "$T/gone" ]
}

@test "with the runner's fixed place there (anfs/core's link), a job moves a source off a checkout's runner to it" {
  mkdir -p "$HOME/.local/lib"; ln -s "$ANFS_LIB/git-hooks" "$HOME/.local/lib/anfs-git-hooks"
  git -C "$CORE_SRC" config core.hooksPath "$ANFS_LIB/git-hooks"
  run work new h kernel
  [ "$status" -eq 0 ]
  [ "$(git -C "$CORE_SRC" config --get core.hooksPath)" = "$HOME/.local/lib/anfs-git-hooks" ]
}

@test "completion: jobs from the file names" {
  work new one kernel >/dev/null
  run "$AGM" __complete work show ""
  [ "$output" = one ]
  run "$AGM" __complete work new j ""
  [[ "$output" == *kernel* && "$output" == *extensions* ]]
}

@test "agm work and its cd, through agm's shell function; anfs work is gone" {
  ln -s "$CORE/distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$AGM" "$HOME/.local/bin/agm"
  run "$HOME/.local/bin/agm" work new one kernel
  [ "$status" -eq 0 ]
  run "$HOME/.local/bin/agm" work path one kernel
  [ "$output" = "$WORK_HOME/one/kernel" ]
  run "$HOME/.local/bin/agm" work bogus
  [ "$status" -eq 64 ]
  [[ "$output" == *"agm: unknown command 'work bogus'"* ]]
  # the binary's cd says the function is missing
  run "$HOME/.local/bin/agm" work cd one kernel
  [ "$status" -ne 0 ] && [[ "$output" == *"agm work cd needs agm's shell function"* ]]
  # agm work cd, through _anfs_cd (anfs/core's sh/10-lib/anfs.sh) and agm's sh/20-tools/agm.sh
  run bash -c 'PATH="$HOME/.local/bin:$PATH"; anfs_complete() { :; }; . "$1"; . "$2"; agm work cd one kernel && pwd' _ \
    "$CORE/packages/core/home/.config/sh/10-lib/anfs.sh" "$CORE/packages/agm/home/.config/sh/20-tools/agm.sh"
  [ "$status" -eq 0 ]
  [ "$output" = "$WORK_HOME/one/kernel" ]
  run "$HOME/.local/bin/anfs" work list
  [ "$status" -eq 64 ]
}

@test "a job is in XDG data (anfs/work), and nothing else appears in home outside XDG (anfs-46eb9); ANFS_WORK_HOME is not read" {
  export ANFS_WORK_HOME="$T/elsewhere"
  run work new one kernel
  [ "$status" -eq 0 ]
  [ -f "$XDG_DATA_HOME/anfs/work/one/.job.yml" ]
  [ "$("$AGM" work path one)" = "$XDG_DATA_HOME/anfs/work/one" ]
  [ ! -e "$T/elsewhere" ]
  [ -z "$(ls -A "$HOME" | grep -vxE '\.config|\.local|\.cache')" ]
}
