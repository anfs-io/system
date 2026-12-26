#!/usr/bin/env bash
# agm's jobs (agm job): one piece of work on the toolkit, in its own git worktrees. They were
# `anfs work` (anfs/anfs's anfs-work) until agm took them (anfs-x11ls: jobs are agents' work);
# anfsd's dispatch (a rule's job:) runs agm job new, path and env, and anfs/anfsd depends on agm,
# so every host that runs anfsd has them. A job is a directory under the jobs home
# ($XDG_DATA_HOME/anfs/jobs, a standard: core's anfs_jobs_home) holding a worktree of every repo the
# work touches, all on one branch named for the job:
#
#   <jobs home>/<job>/
#     kernel/  extensions/  anfs/   worktrees of the clones under ~/.local/share/anfs/sources/
#     docs/                      a worktree of a repository an installed space clones
#     vms/<name>/                a test VM's pmm project (pmm.yml): the paths register's vm
#     .job.yml                   the job: its branch, its number, its repos and where each came from
#   ~/.cache/anfs/jobs/<job>/scratch/   what the job throws away (the register's scratch)
#
# Where each goes is the paths register's (core's lib/anfs/paths, anfs-61j5z): `agm job path <job>
# scratch|vms` says it, `agm job show` lists the VMs, `agm job remove` takes the scratch with the
# job (a VM's project is work: refused, as any file in no worktree, until its machine is gone).
#
# The checkouts under sources/ are the live install (the tools on PATH are linked from them) and
# stay on main. A job's number keeps two jobs' tests apart on one host: `agm job env` and `run`
# derive a socket directory, an ssh port range and a TMPDIR from it (_aj_job_env). ANFS_JOB=<job>
# <tool> (a job's copy of a tool, on live data) is core's: lib/anfs/job.sh, which finds the same
# jobs home.
#
# Never pushes, never commits; `merge` fast-forwards each repo's main to the job's branch, after
# checking every repo (anfsd's land/perform.go's checks, moved here: anfs-591ku). `remove` refuses to lose work: a dirty worktree or a branch with
# commits that are not in main, unless -f (which asks first).
#
# Sourced by agm after its libraries (log, cli, table, sources: anfs_gitsrc_env).

# shellcheck source=/dev/null
source "$ANFS_LIB_DIR/files.sh"   # anfs_lock: the job numbers' lock

# The jobs home (core's anfs_jobs_home: the paths register's data.jobs root), for this run
anfs_jobs_home
AJ_HOME="$REPLY"
# Where a job's per-number directories go (the sockets, TMPDIR). /tmp, not $TMPDIR: macOS's is
# too long for a socket's path. Tests point it elsewhere.
: "${ANFS_JOB_TMP:=/tmp}"

cli_group job "Jobs: one piece of work in its own git worktrees, on one branch

Jobs: one piece of work in its own git worktrees, all on one branch named for
the job (agm help jobs)"
cli_cmd "job new" "Make a job: a worktree of each repo on a new branch <job>

The branches are cut from REF (default: each repo's main). A repo is a source,
by its id (anfs/kernel, rjayroach/anfs) or by its label alone when one source
has it (kernel), or a repository an installed space clones (docs). A source's
worktree is named for it: its label (kernel), its organisation's name for an
organisation's default source (rjayroach). With no repo: anfs/kernel. -n
prints the plan (the directory, each worktree and branch) and makes nothing" \
  --opt "-n --dry-run: Print the plan: the job's directory and number, each worktree and branch; make nothing" \
  --opt "--from REF: Cut the branches from REF" --arg "job" --arg "[repo...]" --changes
cli_cmd "job add" "Another repo joins a job: a worktree on the job's branch

Another repo joins a job: a worktree on the job's branch. -n prints the
plan and makes nothing" \
  --opt "-n --dry-run: Print the plan: each worktree and branch; make nothing" --arg "job" --arg "repo..." --changes
cli_cmd "job list" "Every job: its branch, repos, status and number

A job's status is the worst of its repos': missing, dirty, ahead N, clean, merged" --alias ls \
  --table "JOB:job BRANCH:branch REPOS:repos[] STATUS:status NUMBER:number" --grant read
cli_cmd "job show" "One job: its repos' worktrees and branches, its number and variables

Each repo: its worktree, branch, commits ahead of main and whether it is dirty." --arg "job" \
  --detail "job:Name number# dir created status scratch repos[name,path,branch,ahead,main,state,origin] vms[name,path,machines] env[]" --grant read
cli_cmd "job path" "The job's directory, one repo's worktree in it, its scratch or its VMs'

The job's directory; with a repo, that repo's worktree in it; with scratch,
what the job throws away (in the cache, removed with the job); with vms, where
its test VMs' pmm projects go (vms/<name>/pmm.yml). Where each is comes from
the paths register (anfs path list). -p makes it" --arg "job" \
  --arg "[repo]: a repo of the job, or scratch, or vms" \
  --opt "-p --parents: Make the directory (scratch, vms), and its parents" --grant-write-if parents \
  --example "agm job path navy kernel" --example "cd \"\$(agm job path navy scratch -p)\"" --result text
cli_cmd "job cd" "Go to the job's directory, or a repo's worktree

It needs agm's shell function (~/.config/sh/20-tools/agm.sh)." --arg "job" --arg "[repo]"
cli_cmd "job env" "The job's isolation variables as export lines

After unset ANFS_JOB ANFS_JOB_SAID ANFS_EVENT_SPOOL:
eval \"\$(agm job env <job>)\"" --arg "job"
cli_cmd "job run" "Run a command with the job's variables set

In the job's directory, or in one repo's worktree; the command's exit status is
run's: agm job run <job> [repo] -- <cmd...>" --passthrough --arg "job" --arg "cmd..."
cli_cmd "job merge" "Fast-forward the job's branch into each repo's main, checked first

Every repo is checked before any is merged: its worktree committed and at the
branch's tip, the clone it came from on main with a clean tracked tree, and the
branch a fast-forward of main (else: rebase it on main). Then git merge
--ff-only of each repo with commits; a source that moved is a source.updated
event (the machine scope, from and to). A repo with nothing to merge is left
alone. Never pushes: that stays the person's (anfs source push). -n checks
the same, prints the rows (STATUS would merge) and merges nothing" \
  --opt "-n --dry-run: Check every repo and print the rows (would merge, nothing to merge); merge nothing" \
  --table "REPO:repo STATUS:status AHEAD:ahead# FROM:from TO:to SOURCE:source :main :base :head" --arg "job" --changes
cli_cmd "job remove" "Remove the worktrees, the branches merged into main, and the directory

Refuses a dirty worktree, a branch with commits not in main, or files in the job's
directory that are in no worktree (empty directories and Claude Code's .claude/.cc-writes
are none). -n prints the plan (each worktree, branch and directory that
goes; under -f what would be lost) and removes nothing; with -f and work
to lose, the plan comes before the question" --alias rm \
  --opt "-n --dry-run: Print the plan: each worktree, branch and directory that goes; remove nothing" \
  --opt "-f --force: Remove anyway, after saying what would be lost" \
  --opt "-y --yes: With -f, do not ask before losing the work" --arg "job" --changes
cli_topic jobs "Jobs: worktrees on one branch, their numbers, and ANFS_JOB"
topic_jobs() {
  cat <<'EOF'
A job is <jobs home>/<job>/: a git worktree per repo, all on the branch <job>, and .job.yml.
The jobs home is the paths register's data.jobs root, ~/.local/share/anfs/jobs (anfs path list;
anfs path update data.jobs=<dir> moves it). agm job cd <job> goes there. Beside each job's
worktrees: vms/<name>/ (its test VMs' pmm projects: agm job path <job> vms) and, in the cache,
its scratch (agm job path <job> scratch), which agm job remove takes with it.
The checkouts under ~/.local/share/anfs/sources/ stay on main. Each job has a number,
and its variables (agm job env) keep its tests apart from other jobs' and from the live
install: PMM_SOCK_DIR, PMM_SSH_PORT_BASE, TMPDIR, ROUNDTRIP_SRC_ROOT.

agm job merge <job> lands it: every repo checked first (its worktree committed and at the
branch's tip; the clone on main, its tracked tree clean; the branch a fast-forward of main), then
git merge --ff-only in each, and source.updated for each source that moved. Push stays the
person's (anfs source push); agm job remove <job> then takes the job away.

ANFS_JOB=<job> <tool> ... runs the job's copy of an installed tool, with the job's libraries,
on live data (lib/anfs/job.sh); env and run unset it, so a job's tests never see it. They
unset ANFS_EVENT_SPOOL too: in a run anfsd dispatched, the tests' own events go to the log (or
nowhere: the test helpers set ANFS_EVENT_LOG=off), never into the run's spool as the run's.
EOF
}

# What completion asks for: file names only
complete_job() {
  local f
  for f in "$AJ_HOME"/*/.job.yml; do
    [[ -f "$f" ]] || continue
    f="${f%/.job.yml}"
    printf '%s\n' "${f##*/}"
  done
  return 0
}
complete_repo() {
  gitsrc_collect 2>/dev/null || return 0
  printf '%s\n' ${GITSRC_NAMES[@]+"${GITSRC_NAMES[@]}"}
  return 0
}

_aj_require_yq() { anfs_require yq "brew install yq"; }

# --- a job on disk ------------------------------------------------------------------------------

_aj_job_dir() { printf '%s\n' "$AJ_HOME/$1"; }
_aj_job_file() { printf '%s\n' "$AJ_HOME/$1/.job.yml"; }

# A job's name is its branch's: a valid branch name, and one directory (no /). Not main or master:
# such a job would take over the branch its work merges into, and remove would delete it.
_aj_valid_job() {
  [[ -n "$1" && "$1" != */* && "$1" != -* ]] && git check-ref-format --branch "$1" >/dev/null 2>&1 ||
    cli_usage_err "'$1' is not a job name: a branch name with no /"
  case "$1" in
    main|master|HEAD) cli_usage_err "'$1' is not a job name: it is the branch a job's work merges into" ;;
  esac
}

_aj_job_exists() {
  _aj_valid_job "$1"
  [[ -f "$(_aj_job_file "$1")" ]] || anfs_die "no job '$1' in $(anfs_display "$AJ_HOME") (agm job list)"
}

_aj_job_number() { yq -r '.number' "$(_aj_job_file "$1")"; }

# The job's repos, one per line: name<TAB>origin<TAB>base<TAB>main
_aj_job_repos() {
  yq -r '.repos[] | [.name, .origin, .base, .main] | @tsv' "$(_aj_job_file "$1")"
}

# The lowest number no job has, from 1
_aj_free_number() {
  local f n=1 taken=" "
  for f in "$AJ_HOME"/*/.job.yml; do
    [[ -f "$f" ]] || continue
    taken+="$(yq -r '.number' "$f") "
  done
  while [[ "$taken" == *" $n "* ]]; do n=$((n + 1)); done
  echo "$n"
}

# Between choosing a number and writing it to .job.yml: core's anfs_lock (files.sh), a directory
# holding the pid of the `new` that took it. One whose pid is gone is broken under its guard (only
# one waiter takes it over); one held for 10 s is 75.
_AW_NUMBERS_LOCK=""
_aj_lock_numbers() {
  local lock="$AJ_HOME/.numbers.lock"
  mkdir -p "$AJ_HOME"
  anfs_lock "$lock" 100 ||
    anfs_fail 75 "another agm job new holds $(anfs_display "$lock") ($ANFS_LOCK_WHY)"
  _AW_NUMBERS_LOCK="$lock"
  trap _aj_unlock_numbers EXIT
}
_aj_unlock_numbers() {
  [[ -z "$_AW_NUMBERS_LOCK" ]] || anfs_unlock "$_AW_NUMBERS_LOCK"
  _AW_NUMBERS_LOCK=""
}

# --- the repos a job can hold -------------------------------------------------------------------

# Source <name> by its id (<org> alone: <org>/anfs), or by its label alone (kernel for
# anfs/kernel) when exactly one source has it, into REPLY (the id); 1 for none, 2 (said) for several
_aj_source_id() {
  local i n="" c=0
  gitsrc_collect
  if [[ "$(gitsrc_index "$1")" != 9999 ]]; then gitsrc_subdir "$1"; return 0; fi
  REPLY=""
  [[ "$1" != */* ]] || return 1
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == */"$1" ]] || continue
    n+="${n:+ }${GITSRC_NAMES[$i]}" c=$((c + 1))
  done
  (( c > 0 )) || return 1
  (( c == 1 )) || anfs_fail 2 "'$1' is the name of several sources ($n): name one by its id"
  REPLY="$n"
}

# The repository <name> is a worktree of, into REPLY, and the worktree's name into REPO_WT: a
# source's clone (REPO_WT its label: kernel for anfs/kernel; the organisation's name for its
# default source), or a clone an installed space made (REPO_WT <name>). Refuses a source that is a local
# path (a link, not a clone) or has no git.
_aj_repo_origin() {
  local name="$1" i url dir
  REPO_WT="$name"
  gitsrc_collect
  if _aj_source_id "$name"; then
    name="$REPLY" REPO_WT="${REPLY##*/}"
    [[ "$REPO_WT" != anfs ]] || REPO_WT="${name%%/*}"
    i=$(gitsrc_index "$name")
    url="${GITSRC_URLS[$i]}"
    gitsrc_dir_reply "$name"; dir="$REPLY"
    gitsrc_is_git_url "$url" && [[ ! -L "$dir" ]] ||
      anfs_die "source '$name' is a local path ($url), not a clone: a job needs a git repository"
    [[ -e "$dir/.git" ]] || anfs_die "source '$name' has no git repository ($(anfs_display "$dir"))"
    REPLY="$dir"
    return 0
  fi
  _aj_space_repo "$name" && return 0
  anfs_die "'$name' is neither a source (anfs source list) nor a repository an installed space clones (wsm repo ls)"
}

# A repository some installed space's space.yml clones, by the name of its directory, into REPLY.
# Read from `wsm repo list --json` (never by column): each row has the clone's path, `dir`, null
# while its space is not installed. ANFS_TABLE=json: a reader gets JSON whatever this process was
# told.
_aj_space_repo() {
  local name="$1" wsm path dir
  local -a found=()
  anfs_tool_bin wsm; wsm="$REPLY"
  [[ -x "$wsm" ]] || return 1
  _aj_require_yq
  while IFS=$'\t' read -r path dir; do
    [[ -n "$path" && "${path##*/}" == "$name" && -n "$dir" && -e "$dir/.git" ]] && found+=("$dir")
  done < <(ANFS_TABLE=json "$wsm" repo list --json 2>/dev/null |
    yq -p json -r '.[] | select(.dir != null) | [.path, .dir] | @tsv' 2>/dev/null || true)
  case ${#found[@]} in
    0) return 1 ;;
    1) REPLY="${found[0]}" ;;
    *) anfs_fail 2 "'$name' is the name of several repositories spaces clone: ${found[*]}" ;;
  esac
}

# The branch a repository's work merges into: main, else master, else what it has checked out
_aj_main_of() {
  local b
  for b in main master; do
    git -C "$1" show-ref --verify -q "refs/heads/$b" && { echo "$b"; return 0; }
  done
  git -C "$1" symbolic-ref --short HEAD 2>/dev/null || echo main
}

# A worktree of <origin> at <path> on <branch>: the branch as it is when the repo has it, else
# cut from <from>
_aj_worktree_add() {
  local origin="$1" path="$2" branch="$3" from="$4"
  if git -C "$origin" show-ref --verify -q "refs/heads/$branch"; then
    git -C "$origin" worktree add -q "$path" "$branch"
  else
    git -C "$origin" worktree add -q -b "$branch" "$path" "$from"
  fi
}

# A worktree shares its repository's config, so a job's worktree has its repo's hooks as they are:
# a source is wired by `anfs source pull`, never by making a job. One wired to core's runner
# elsewhere than its fixed place (core moved, or a checkout's own: lib/anfs/repo.sh's
# anfs_repo_hooks_repair) is moved to core's runner, as `anfs source pull` would.
_aj_wire_hooks() {
  local wt="$1" runner
  anfs_repo_hooks_runner; runner="$REPLY"
  if anfs_repo_hooks_repair "$wt" "$runner"; then
    anfs_info "$(basename "$wt"): core.hooksPath moved to $(anfs_display "$runner") (from $(anfs_display "$REPLY"))"
  elif [[ "$ANFS_REPO_HOOKS" == missing ]]; then
    anfs_warn "$(basename "$wt"): core.hooksPath $(anfs_display "$REPLY") does not exist: no git hook runs there"
  fi
}

# A source's worktree name, rather than a space's repository (only sources get the hooks)
_aj_is_source() {
  _aj_source_id "$1" >/dev/null 2>&1
}

# Add <name> (from <origin>) to a job: the worktree, then its entry in .job.yml. Returns 1, having
# said why, when the worktree could not be made.
_aj_join() {
  local job="$1" name="$2" origin="$3" from="$4" dir wt main base
  dir=$(_aj_job_dir "$job")
  wt="$dir/$name"
  main=$(_aj_main_of "$origin")
  [[ "$job" != "$main" ]] || { anfs_warn "$name: '$job' is the branch its work merges into, not a job"; return 1; }
  [[ -n "$from" ]] || from="$main"
  git -C "$origin" rev-parse --verify -q "$from^{commit}" >/dev/null ||
    { anfs_warn "$name: no commit '$from' to cut the branch from"; return 1; }
  _aj_worktree_add "$origin" "$wt" "$job" "$from" || { anfs_warn "$name: git worktree add failed"; return 1; }
  base=$(git -C "$wt" rev-parse HEAD)
  N="$name" O="$origin" B="$base" M="$main" \
    yq -i '.repos += [{"name": strenv(N), "origin": strenv(O), "base": strenv(B), "main": strenv(M)}]' "$dir/.job.yml"
  ! _aj_is_source "$name" || _aj_wire_hooks "$wt"
}

# --- -n's plans (core AGENTS.md, "Every change to the machine is shown and reversible") -----------

# What _aj_join would do for <name> (from <origin>), nothing made: the worktree and its branch, a
# source's hooks moved (_aj_wire_hooks's case). 1, said, when the run would refuse it.
_aj_join_plan() {
  local job="$1" name="$2" origin="$3" from="$4" wt main at runner
  wt="$(_aj_job_dir "$job")/$name"
  main=$(_aj_main_of "$origin")
  [[ "$job" != "$main" ]] || { _agm_say "  refused  $name: '$job' is the branch its work merges into, not a job"; return 1; }
  [[ -n "$from" ]] || from="$main"
  if git -C "$origin" show-ref --verify -q "refs/heads/$job"; then
    at=$(git -C "$origin" rev-parse --short "refs/heads/$job")
    _agm_say "  worktree $name: $(anfs_display "$wt") of $(anfs_display "$origin"), on its branch $job as it is ($at)"
  else
    at=$(git -C "$origin" rev-parse -q --short --verify "$from^{commit}" 2>/dev/null) ||
      { _agm_say "  refused  $name: no commit '$from' to cut the branch from"; return 1; }
    _agm_say "  worktree $name: $(anfs_display "$wt") of $(anfs_display "$origin"), on a new branch $job cut from $from ($at)"
  fi
  _agm_say "  record   $name in $(anfs_display "$(_aj_job_file "$job")") (its origin, base and main)"
  if _aj_is_source "$name"; then
    anfs_repo_hooks_runner; runner="${REPLY%/}"
    anfs_repo_hooks "$origin"
    if [[ -n "$REPLY" && "${REPLY%/}" != "$runner" && -x "$runner/run" ]] && anfs_repo_hooks_core "$REPLY" &&
      [[ "$ANFS_REPO_HOOKS" == missing || ( -n "${ANFS_GIT_HOOKS:-}" && "$runner" == "${ANFS_GIT_HOOKS%/}" ) ]]; then
      _agm_say "  hooks    $name: core.hooksPath moved to $(anfs_display "$runner") (from $(anfs_display "$REPLY"))"
    fi
  fi
  return 0
}

# What remove would do to <job>, nothing removed: each worktree (or its prune), each branch deleted
# or kept, the per-number directories, the job's directory
_aj_remove_plan() {
  local job="$1" force="$2" dir name origin base main k v
  dir=$(_aj_job_dir "$job")
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    if [[ -e "$dir/$name" ]]; then _agm_say "  worktree remove $(anfs_display "$dir/$name") from $(anfs_display "$origin")$($force && echo " (--force)")"
    else _agm_say "  worktree prune $(anfs_display "$origin") (the worktree $name is gone)"; fi
    if git -C "$origin" show-ref --verify -q "refs/heads/$job"; then
      if git -C "$origin" merge-base --is-ancestor "refs/heads/$job" "$main"; then
        _agm_say "  branch   delete $job in $(anfs_display "$origin") (merged into $main)"
      elif $force; then
        _agm_say "  branch   delete $job in $(anfs_display "$origin") (-f: its commits not in $main are lost)"
      else
        _agm_say "  branch   keep $job in $(anfs_display "$origin") (not merged into $main)"
      fi
    fi
  done < <(_aj_job_repos "$job")
  while IFS=$'\t' read -r k v; do
    case "$k" in TMPDIR|PMM_SOCK_DIR) [[ -z "$v" || ! -e "$v" ]] || _agm_say "  delete   $(anfs_display "$v") (the job's $k)" ;; esac
  done < <(_aj_job_env "$job")
  _aj_job_cache "$job"
  [[ -z "$REPLY" || ! -e "$REPLY" ]] || _agm_say "  delete   $(anfs_display "$REPLY") (the job's scratch)"
  _agm_say "  delete   $(anfs_display "$dir") (the job's directory)"
}

# The job's directory in the cache (its scratch's parent: <cache.jobs root>/<job>), into REPLY;
# empty when the register puts the scratch elsewhere
_aj_job_cache() {
  _aj_job_place "$1" scratch
  case "$REPLY" in */"$1"/scratch) REPLY="${REPLY%/scratch}" ;; *) REPLY="" ;; esac
}

# --- state --------------------------------------------------------------------------------------

# One repo's state, into REPLY: missing, dirty, ahead N, clean (nothing done yet) or merged (its
# commits are in main). AHEAD is the count of commits not in main on the job's branch, read in the
# origin so that a worktree that is gone, or on another branch, still counts it, and at the
# worktree's HEAD. AHEAD_REVS is what was counted, for `git log`.
_aj_repo_state() {
  local wt="$1" origin="$2" base="$3" main="$4" job="$5" tip=""
  AHEAD=0 AHEAD_REVS=()
  if git -C "$origin" show-ref --verify -q "refs/heads/$job"; then
    AHEAD_REVS+=("refs/heads/$job")
    tip=$(git -C "$origin" rev-parse "refs/heads/$job")
  fi
  [[ ! -e "$wt/.git" ]] || AHEAD_REVS+=("$(git -C "$wt" rev-parse HEAD)")
  [[ ${#AHEAD_REVS[@]} -eq 0 ]] ||
    AHEAD=$(git -C "$origin" rev-list --count "${AHEAD_REVS[@]}" --not "$main" -- 2>/dev/null || echo 0)
  if [[ ! -e "$wt/.git" ]]; then REPLY=missing; return 0; fi
  if [[ -n "$(git -C "$wt" status --porcelain 2>/dev/null)" ]]; then REPLY=dirty; return 0; fi
  if (( AHEAD > 0 )); then REPLY="ahead $AHEAD"; return 0; fi
  [[ -n "$tip" ]] || tip=$(git -C "$wt" rev-parse HEAD)
  if [[ "$tip" == "$base" ]]; then REPLY=clean; else REPLY=merged; fi
}

# A job's state, the worst of its repos': missing, dirty, ahead (the sum), clean, merged
_aj_job_state() {
  local job="$1" dir name origin base main rank=0 r ahead=0
  dir=$(_aj_job_dir "$job")
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aj_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    ahead=$((ahead + AHEAD))
    case "$REPLY" in
      missing) r=5 ;; dirty) r=4 ;; ahead*) r=3 ;; clean) r=2 ;; *) r=1 ;;
    esac
    (( r <= rank )) || rank=$r
  done < <(_aj_job_repos "$job")
  case $rank in
    5) REPLY=missing ;; 4) REPLY=dirty ;; 3) REPLY="ahead $ahead" ;; 2) REPLY=clean ;; 1) REPLY=merged ;;
    *) REPLY=clean ;;
  esac
}

# The job's isolation variables, one NAME<TAB>value per line (anfs/core README.md, "Jobs: agm job"; AGENTS.md, "Jobs testing at once")
_aj_job_env() {
  local job="$1" n uid
  n=$(_aj_job_number "$job")
  uid=$(id -u)
  printf '%s\t%s\n' \
    ANFS_JOB_NAME "$job" \
    ANFS_JOB_NUMBER "$n" \
    ROUNDTRIP_SRC_ROOT "$(_aj_job_dir "$job")" \
    PMM_SOCK_DIR "$ANFS_JOB_TMP/pmm-job-$uid-$n" \
    PMM_SSH_PORT_BASE "$((2222 + 100 * n))" \
    TMPDIR "$ANFS_JOB_TMP/anfs-job-$uid-$n"
}

# --- the commands -------------------------------------------------------------------------------

cmd_job_new() {
  local job="$1" from="${CLI_OPT[from]:-}" dir name i
  shift
  _aj_valid_job "$job"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  [[ ! -e "$dir" ]] || anfs_fail 73 "job '$job' exists ($(anfs_display "$dir"))"
  local -a names=() origins=()
  [[ $# -gt 0 ]] || set -- anfs/kernel
  for name in "$@"; do
    [[ " ${names[*]} " != *" $name "* ]] || continue
    _aj_repo_origin "$name"
    [[ " ${names[*]} " != *" $REPO_WT "* ]] || continue
    names+=("$REPO_WT") origins+=("$REPLY")
  done
  if _agm_dry; then
    local ok=true
    _agm_plan_head "job new $job ${names[*]}"
    _agm_say "  make     $(anfs_display "$dir") and its .job.yml (branch $job, number $(_aj_free_number))"
    for i in "${!names[@]}"; do _aj_join_plan "$job" "${names[$i]}" "${origins[$i]}" "$from" || ok=false; done
    if ! $ok; then _agm_say "  the run would stop there and take back what it made: nothing is made"; _agm_plan_end; return 1; fi
    _agm_plan_end
    return 0
  fi

  # The number is taken under a lock: two `new` at once must not both get the lowest free one
  _aj_lock_numbers
  [[ ! -e "$dir" ]] || { _aj_unlock_numbers; anfs_fail 73 "job '$job' exists ($(anfs_display "$dir"))"; }
  mkdir -p "$dir"
  J="$job" NUM="$(_aj_free_number)" C="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    yq -n '.branch = strenv(J) | .number = (strenv(NUM) | tonumber) | .created = strenv(C) | .repos = []' > "$dir/.job.yml"
  _aj_unlock_numbers
  for i in "${!names[@]}"; do
    if ! _aj_join "$job" "${names[$i]}" "${origins[$i]}" "$from"; then
      # Nothing half made: take back the worktrees already added, then the directory
      _aj_undo_new "$job" "$i" names origins
      exit 1
    fi
  done
  _aj_new_report "$job" "${names[@]}"
}

# Undo the first <count> worktrees of a new job that failed part way, and its directory
_aj_undo_new() {
  local job="$1" count="$2" i
  local -n _n="$3" _o="$4"
  for (( i = 0; i < count; i++ )); do
    git -C "${_o[$i]}" worktree remove --force "$(_aj_job_dir "$job")/${_n[$i]}" 2>/dev/null || true
    # -d: only a branch nothing was committed on yet
    git -C "${_o[$i]}" branch -q -d "$job" >/dev/null 2>&1 || true
  done
  rm -rf "$(_aj_job_dir "$job")"
}

_aj_new_report() {
  local job="$1" dir
  shift
  dir=$(_aj_job_dir "$job")
  if anfs_json_on; then
    anfs_result job "$job" dir "$dir" branch "$job" number "$(_aj_job_number "$job")"
    return 0
  fi
  anfs_info "Job $job (number $(_aj_job_number "$job")) in $(anfs_display "$dir"), branch $job:"
  local name
  for name in "$@"; do anfs_info "  $name"; done
}

cmd_job_add() {
  local job="$1" name dir
  shift
  _aj_job_exists "$job"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  local -a added=()
  ! _agm_dry || _agm_plan_head "job add $job $*"
  for name in "$@"; do
    _aj_repo_origin "$name"
    if [[ -n "$(N="$REPO_WT" yq -r '.repos[] | select(.name == strenv(N)) | .name' "$dir/.job.yml")" ]]; then
      if _agm_dry; then _agm_say "  stays    $REPO_WT: in job $job already"; else anfs_info "$REPO_WT is in job $job already"; fi
      continue
    fi
    if _agm_dry; then _aj_join_plan "$job" "$REPO_WT" "$REPLY" "" || { _agm_plan_end; return 1; }; continue; fi
    _aj_join "$job" "$REPO_WT" "$REPLY" "" || exit 1
    added+=("$REPO_WT")
  done
  if _agm_dry; then _agm_plan_end; return 0; fi
  [[ ${#added[@]} -eq 0 ]] || _aj_new_report "$job" "${added[@]}"
}

cmd_job_list() {
  local f job repos
  _aj_require_yq
  {
    for f in "$AJ_HOME"/*/.job.yml; do
      [[ -f "$f" ]] || continue
      job=$(basename "$(dirname "$f")")
      repos=$(yq -r '[.repos[].name] | join(" ")' "$f")
      _aj_job_state "$job"
      anfs_row "$job" "$(yq -r '.branch' "$f")" "$repos" "$REPLY" "$(yq -r '.number' "$f")"
    done
  } | anfs_table
}

cmd_job_show() {
  local job="$1" dir name origin base main k v branch
  _aj_job_exists "$job"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  # its state before the fields: anfs_field takes REPLY for its own (status was created's value)
  _aj_job_state "$job"
  local state="$REPLY"
  anfs_field job "$job"
  anfs_field number "$(_aj_job_number "$job")"
  anfs_field dir "$dir"
  anfs_field created "$(yq -r '.created' "$dir/.job.yml")"
  anfs_field status "$state"
  _aj_job_place "$job" scratch
  anfs_field scratch "$REPLY"
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aj_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    branch=$(git -C "$dir/$name" symbolic-ref --short HEAD 2>/dev/null || echo -)
    anfs_entry --text "$(printf '%-10s %s  branch %s, %s ahead of %s, %s  (from %s)' "$name" "$(anfs_display "$dir/$name")" \
      "$branch" "$AHEAD" "$main" "$REPLY" "$(anfs_display "$origin")")" \
      repos "$name" "" path="$dir/$name" branch="$branch" ahead="$AHEAD" main="$main" state="$REPLY" origin="$origin"
  done < <(_aj_job_repos "$job")
  local vm path machines
  while IFS=$'\t' read -r vm path machines; do
    [[ -n "$vm" ]] || continue
    anfs_entry --text "$(printf '%-10s %s  machines %s' "$vm" "$(anfs_display "$path")" "${machines:-none}")" \
      vms "$vm" "" path="$path" machines="$machines"
  done < <(_aj_job_vms "$job")
  while IFS=$'\t' read -r k v; do anfs_entry env "$k=$v"; done < <(_aj_job_env "$job")
  anfs_detail
  anfs_json_on || echo "run its tools on live data: ANFS_JOB=$job <tool> ..."
}

# A job's own place beside its worktrees (the paths register, anfs-61j5z Q2): its scratch (in the
# cache) or its VMs' directory, into REPLY. Usage: _aj_job_place <job> scratch|vms
_aj_job_place() {
  case "$2" in
    scratch) anfs_path_reply scratch "" "job=$1" ;;
    vms)     anfs_path_reply vm "" "job=$1" ;;
  esac || anfs_die "the paths register: $ANFS_PATH_ERROR (anfs path list)"
}

# The job's test VMs: each vms/<name>/ with a pmm.yml, "<name>\t<path>\t<machines>" a line (the
# machines its pmm.yml names, space-separated)
_aj_job_vms() {
  local d m
  _aj_job_place "$1" vms
  for d in "$REPLY"/*/; do
    d="${d%/}"
    [[ -f "$d/pmm.yml" ]] || continue
    m=$(yq -r '(.machines // {}) | keys | join(" ")' "$d/pmm.yml" 2>/dev/null) || m=""
    printf '%s\t%s\t%s\n' "${d##*/}" "$d" "$m"
  done
}

cmd_job_path() {
  local job="$1" repo="${2:-}" dir
  _aj_job_exists "$job"
  dir=$(_aj_job_dir "$job")
  if [[ "$repo" == scratch || "$repo" == vms ]]; then
    _aj_job_place "$job" "$repo"
    dir="$REPLY"
    if ${CLI_OPT[parents]:-false}; then mkdir -p -- "$dir" || anfs_die "could not make $(anfs_display "$dir")"; fi
  elif [[ -n "$repo" ]]; then
    [[ -n "$(N="$repo" yq -r '.repos[] | select(.name == strenv(N)) | .name' "$dir/.job.yml")" ]] ||
      anfs_die "job $job has no repo '$repo' (agm job add $job $repo)"
    dir="$dir/$repo"
  fi
  printf '%s\n' "$dir"
}

cmd_job_cd() {
  anfs_die "agm job cd needs agm's shell function (source ~/.config/sh/20-tools/agm.sh, or open a new shell); or: cd \"\$(agm job path $*)\""
}

cmd_job_env() {
  local k v
  _aj_job_exists "$1"
  # A job's tests run its code by path, never through the switch (lib/anfs/job.sh), and never
  # log into a dispatched run's spool (anfsd reads only the export lines)
  echo "unset ANFS_JOB ANFS_JOB_SAID ANFS_EVENT_SPOOL"
  while IFS=$'\t' read -r k v; do
    printf 'export %s=%q\n' "$k" "$v"
  done < <(_aj_job_env "$1")
}

cmd_job_run() {
  local job="$1" k v dir
  shift
  _aj_job_exists "$job"
  dir=$(_aj_job_dir "$job")
  # run <job> <repo> -- <cmd...>: in that repo's worktree
  if [[ $# -ge 2 && "$1" != -- && "$2" == -- ]]; then
    dir=$(cmd_job_path "$job" "$1")
    shift
  fi
  [[ "${1:-}" != -- ]] || shift
  [[ $# -gt 0 ]] || cli_usage_err "run needs a command: agm job run $job [repo] -- <cmd...>"
  while IFS=$'\t' read -r k v; do export "$k=$v"; done < <(_aj_job_env "$job")
  # A job's tests run its code by path, never through the switch (lib/anfs/job.sh), and never
  # log into a dispatched run's spool (lib/anfs/events.sh)
  unset ANFS_JOB ANFS_JOB_SAID ANFS_EVENT_SPOOL
  mkdir -p "$TMPDIR"
  chmod 700 "$TMPDIR"
  cd "$dir"
  exec "$@"
}

# --- merge ---------------------------------------------------------------------------------------

# The source whose clone is <origin>, into REPLY (its id), "" when it is none (a space's repository)
_aj_origin_source() {
  local want i
  REPLY=""
  want=$(cd "$1" 2>/dev/null && pwd -P) || return 0
  gitsrc_collect 2>/dev/null || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    [[ "$(cd "$REPLY" 2>/dev/null && pwd -P)" == "$want" ]] || continue
    REPLY="${GITSRC_NAMES[$i]}"
    return 0
  done
  REPLY=""
}

# One repo's check before a merge (land/perform.go's): "" into REPLY when it may be merged, else why
# not; TIP the branch's commit, MAIN_AT main's, TODO true when the branch has commits main lacks
_aj_merge_check() {
  local job="$1" name="$2" origin="$3" main="$4" wt head
  wt="$(_aj_job_dir "$job")/$name"
  REPLY="" TODO=false
  TIP=$(git -C "$origin" rev-parse -q --verify "refs/heads/$job^{commit}" 2>/dev/null) ||
    { REPLY="$name: no branch $job in $(anfs_display "$origin")"; return 0; }
  if [[ -e "$wt/.git" ]]; then
    [[ -z "$(git -C "$wt" status --porcelain 2>/dev/null)" ]] ||
      { REPLY="$name: uncommitted changes in $(anfs_display "$wt"): commit them or drop them"; return 0; }
    [[ "$(git -C "$wt" rev-parse HEAD)" == "$TIP" ]] ||
      { REPLY="$name: its worktree is not at the branch $job's tip ($(git -C "$wt" rev-parse --short HEAD), not $(git -C "$origin" rev-parse --short "$TIP"))"; return 0; }
  fi
  head=$(git -C "$origin" symbolic-ref -q HEAD 2>/dev/null || echo "a detached HEAD")
  [[ "$head" == "refs/heads/$main" ]] ||
    { REPLY="$name: $(anfs_display "$origin") is not on $main (on ${head#refs/heads/})"; return 0; }
  [[ -z "$(git -C "$origin" status --porcelain --untracked-files=no 2>/dev/null)" ]] ||
    { REPLY="$name: $(anfs_display "$origin") has uncommitted changes"; return 0; }
  MAIN_AT=$(git -C "$origin" rev-parse "refs/heads/$main")
  # Merged already (or nothing done): main has the branch's commits
  git -C "$origin" merge-base --is-ancestor "$TIP" "$MAIN_AT" && return 0
  git -C "$origin" merge-base --is-ancestor "$MAIN_AT" "$TIP" ||
    { REPLY="$name: $main moved on ($(git -C "$origin" rev-parse --short "$MAIN_AT")) and $job is no fast-forward of it: rebase it (agm job run $job $name -- git rebase $main)"; return 0; }
  TODO=true
}

cmd_job_merge() {
  local job="$1" name origin base main n=0 i
  local -a names=() origins=() mains=() tips=() froms=() todo=() problems=() rows=() landed=()
  _aj_job_exists "$job"
  _aj_require_yq
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aj_merge_check "$job" "$name" "$origin" "$main"
    if [[ -n "$REPLY" ]]; then problems+=("$REPLY"); continue; fi
    names+=("$name") origins+=("$origin") mains+=("$main") tips+=("$TIP") froms+=("$MAIN_AT") todo+=("$TODO")
  done < <(_aj_job_repos "$job")
  if [[ ${#problems[@]} -gt 0 ]]; then
    local msg
    msg=$(printf '%s; ' "${problems[@]}")
    anfs_die "not merging job $job, nothing merged: ${msg%; }"
  fi
  if _agm_dry; then _aj_merge_plan "$job"; return 0; fi

  for i in "${!names[@]}"; do
    name="${names[$i]}" origin="${origins[$i]}" main="${mains[$i]}"
    _aj_origin_source "$origin"
    local src="$REPLY" range commits
    if [[ "${todo[$i]}" != true ]]; then
      range=$(git -C "$origin" rev-parse --short "${froms[$i]}")
      rows+=("$(anfs_row "$name" "nothing to merge" 0 "$range" "$range" "${src:--}" "$main" "${froms[$i]}" "${froms[$i]}")")
      continue
    fi
    commits=$(git -C "$origin" rev-list --count "${froms[$i]}..${tips[$i]}")
    # The commit checked, not the branch's name: a commit since the check is not merged unseen
    if ! git -C "$origin" merge --ff-only -q "${tips[$i]}" >/dev/null; then
      anfs_die "$name: git merge --ff-only failed in $(anfs_display "$origin") (${landed[*]:+merged: ${landed[*]}; }nothing rolled back)"
    fi
    range="$(git -C "$origin" rev-parse --short "${froms[$i]}")..$(git -C "$origin" rev-parse --short "${tips[$i]}")"
    landed+=("$name=$range")
    n=$((n + 1))
    [[ -z "$src" ]] || anfs_event_log --machine source.updated "$src" "from=${froms[$i]}" "to=${tips[$i]}"
    rows+=("$(anfs_row "$name" merged "$commits" "${range%%..*}" "${range##*..}" "${src:--}" "$main" "${froms[$i]}" "${tips[$i]}")")
  done
  local r
  for r in ${rows[@]+"${rows[@]}"}; do printf '%s\n' "$r"; done | anfs_table
  anfs_json_on || (( n == 0 )) || anfs_info "Merged job $job into main: not pushed (anfs source push), agm job remove $job when done"
}

# What merge would do, every repo checked (cmd_job_merge's arrays), nothing merged: its rows,
# STATUS would merge or nothing to merge; as text between the plan's head and end, with the
# source.updated each source that moves would get
_aj_merge_plan() {
  local job="$1" i name origin main src from to commits
  local -a rows=() events=()
  for i in "${!names[@]}"; do
    name="${names[$i]}" origin="${origins[$i]}" main="${mains[$i]}"
    _aj_origin_source "$origin"; src="$REPLY"
    from=$(git -C "$origin" rev-parse --short "${froms[$i]}")
    if [[ "${todo[$i]}" != true ]]; then
      rows+=("$(anfs_row "$name" "nothing to merge" 0 "$from" "$from" "${src:--}" "$main" "${froms[$i]}" "${froms[$i]}")")
      continue
    fi
    commits=$(git -C "$origin" rev-list --count "${froms[$i]}..${tips[$i]}")
    to=$(git -C "$origin" rev-parse --short "${tips[$i]}")
    rows+=("$(anfs_row "$name" "would merge" "$commits" "$from" "$to" "${src:--}" "$main" "${froms[$i]}" "${tips[$i]}")")
    [[ -z "$src" ]] || events+=("  event    source.updated $src $from..$to (after git merge --ff-only in $(anfs_display "$origin"))")
  done
  anfs_json_on || _agm_plan_head "job merge $job"
  local r
  for r in ${rows[@]+"${rows[@]}"}; do printf '%s\n' "$r"; done | anfs_table
  anfs_json_on && return 0
  for r in ${events[@]+"${events[@]}"}; do printf '%s\n' "$r"; done
  _agm_plan_end
}

# What a harness leaves in a job's directory that is no one's work, relative to it: Claude Code's
# .claude/.cc-writes (anfs-u4nx)
AW_JOB_SCRATCH=(.claude/.cc-writes)

# What is in a job's directory besides .job.yml and its repos' worktrees, one per line. A directory
# that holds no file (only directories, or only harness scratch: AW_JOB_SCRATCH) is nothing.
_aj_job_extras() {
  local dir="$1" f n s
  local -A repo=()
  local -a prune=()
  for s in "${AW_JOB_SCRATCH[@]}"; do prune+=(-path "$dir/$s" -prune -o); done
  while IFS= read -r n; do [[ -z "$n" ]] || repo[$n]=1; done < <(yq -r '.repos[].name' "$dir/.job.yml")
  for f in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
    [[ -e "$f" || -L "$f" ]] || continue
    n="${f##*/}"
    [[ "$n" != .job.yml && -z "${repo[$n]:-}" ]] || continue
    if [[ -d "$f" && ! -L "$f" ]]; then
      [[ -n "$(find "$f" "${prune[@]}" ! -type d -print 2>/dev/null | head -n 1)" ]] || continue
    fi
    printf '%s\n' "$n"
  done
}

cmd_job_remove() {
  local job="$1" force=${CLI_OPT[force]:-false} dir name origin base main extras
  local -a problems=() lost=()
  _aj_job_exists "$job"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aj_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    case "$REPLY" in
      dirty) problems+=("$name: uncommitted changes"); lost+=("$(git -C "$dir/$name" status --short | sed "s|^|  $name: |")") ;;
    esac
    if (( AHEAD > 0 )); then
      problems+=("$name: $AHEAD commits not in $main")
      lost+=("$(git -C "$origin" log --oneline "${AHEAD_REVS[@]}" --not "$main" -- | sed "s|^|  $name: |")")
    fi
  done < <(_aj_job_repos "$job")
  extras=$(_aj_job_extras "$dir")
  if [[ -n "$extras" ]]; then
    # a test VM's project: its machine (pmm's disk) is not the job's to remove
    if grep -qx vms <<< "$extras"; then
      problems+=("test VMs in $(anfs_display "$dir/vms") (pmm remove their machines first)")
    fi
    problems+=("files in $(anfs_display "$dir") that are in no worktree")
    lost+=("$(sed 's|^|  |' <<< "$extras")")
  fi

  if [[ ${#problems[@]} -gt 0 ]]; then
    local msg
    msg=$(printf '%s; ' "${problems[@]}")
    $force || anfs_die "not removing job $job: ${msg%; }; -f removes it anyway"
    ! _agm_dry || _agm_plan_head "job remove -f $job"
    echo "Removing job $job loses:"
    printf '%s\n' "${lost[@]}"
    if _agm_dry; then _aj_remove_plan "$job" "$force"; _agm_plan_end; return 0; fi
    if ! ${CLI_OPT[yes]:-false}; then _agm_plan_head "job remove -f $job"; _aj_remove_plan "$job" "$force"; fi
    anfs_confirm "removing job $job loses the work above" "Remove job $job?"
  fi
  if _agm_dry; then _agm_plan_head "job remove $job"; _aj_remove_plan "$job" "$force"; _agm_plan_end; return 0; fi

  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    if [[ -e "$dir/$name" ]]; then
      if $force; then git -C "$origin" worktree remove --force "$dir/$name"
      else git -C "$origin" worktree remove "$dir/$name"
      fi || anfs_die "$name: git worktree remove failed; job $job is left as it is"
    else
      git -C "$origin" worktree prune
    fi
    # -D in both cases: merged was checked against main, and -d would ask the origin's HEAD instead
    if git -C "$origin" show-ref --verify -q "refs/heads/$job"; then
      if $force || git -C "$origin" merge-base --is-ancestor "refs/heads/$job" "$main"; then
        git -C "$origin" branch -q -D "$job" || anfs_warn "$name: could not delete the branch $job"
      fi
    fi
  done < <(_aj_job_repos "$job")
  # The job's per-number directories go with it, so the next job of that number starts empty
  local k v
  while IFS=$'\t' read -r k v; do
    case "$k" in TMPDIR|PMM_SOCK_DIR) [[ -z "$v" ]] || rm -rf "${v:?}" ;; esac
  done < <(_aj_job_env "$job")
  # and its directory in the cache (its scratch): what it threw away
  _aj_job_cache "$job"
  [[ -z "$REPLY" ]] || rm -rf "${REPLY:?}"
  rm -rf "${dir:?}"
  if anfs_json_on; then anfs_result job "$job" removed true; else anfs_info "Removed job $job"; fi
}

