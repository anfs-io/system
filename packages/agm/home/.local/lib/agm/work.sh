#!/usr/bin/env bash
# agm's jobs (agm work): one piece of work on the toolkit, in its own git worktrees. They were
# `anfs work` (anfs/anfs's anfs-work) until agm took them (anfs-x11ls: jobs are agents' work);
# anfsd's dispatch (a rule's job:) runs agm work new, path and env, and anfs/anfsd depends on agm,
# so every host that runs anfsd has them. A job is a directory under the work home
# ($XDG_DATA_HOME/anfs/work, a standard: core's anfs_work_home) holding a worktree of every repo the
# work touches, all on one branch named for the job:
#
#   <work home>/<job>/
#     kernel/  extensions/  anfs/   worktrees of the clones under ~/.local/share/anfs/sources/
#     docs/                      a worktree of a repository an installed space clones
#     .job.yml                   the job: its branch, its number, its repos and where each came from
#
# The checkouts under sources/ are the live install (the tools on PATH are linked from them) and
# stay on main. A job's number keeps two jobs' tests apart on one host: `agm work env` and `run`
# derive a socket directory, an ssh port range and a TMPDIR from it (_aw_job_env). ANFS_WORK=<job>
# <tool> (a job's copy of a tool, on live data) is core's: lib/anfs/work.sh, which finds the same
# work home.
#
# Never pushes, never commits; `merge` fast-forwards each repo's main to the job's branch, after
# checking every repo (anfsd's land/perform.go's checks, moved here: anfs-591ku). `remove` refuses to lose work: a dirty worktree or a branch with
# commits that are not in main, unless -f (which asks first).
#
# Sourced by agm after its libraries (log, cli, table, sources: anfs_gitsrc_env).

# The work home (core's anfs_work_home: $XDG_DATA_HOME/anfs/work), for this run
anfs_work_home
AW_HOME="$REPLY"
# Where a job's per-number directories go (the sockets, TMPDIR). /tmp, not $TMPDIR: macOS's is
# too long for a socket's path. Tests point it elsewhere.
: "${ANFS_WORK_TMP:=/tmp}"

cli_group work "Jobs: one piece of work in its own git worktrees, on one branch

Jobs: one piece of work in its own git worktrees, all on one branch named for
the job (agm help jobs)"
cli_cmd "work new" "Make a job: a worktree of each repo on a new branch <job>

The branches are cut from REF (default: each repo's main). A repo is a source,
by its id (anfs/kernel, rjayroach/anfs) or by its label alone when one source
has it (kernel), or a repository an installed space clones (docs). A source's
worktree is named for it: its label (kernel), its organisation's name for an
organisation's default source (rjayroach). With no repo: anfs/kernel. -n
prints the plan (the directory, each worktree and branch) and makes nothing" \
  --opt "-n --dry-run: Print the plan: the job's directory and number, each worktree and branch; make nothing" \
  --opt "--from REF: Cut the branches from REF" --arg "job" --arg "[repo...]" --changes
cli_cmd "work add" "Another repo joins a job: a worktree on the job's branch

Another repo joins a job: a worktree on the job's branch. -n prints the
plan and makes nothing" \
  --opt "-n --dry-run: Print the plan: each worktree and branch; make nothing" --arg "job" --arg "repo..." --changes
cli_cmd "work list" "Every job: its branch, repos, status and number

A job's status is the worst of its repos': missing, dirty, ahead N, clean, merged" --alias ls \
  --table "JOB:job BRANCH:branch REPOS:repos[] STATUS:status NUMBER:number" --grant read
cli_cmd "work show" "One job: its repos' worktrees and branches, its number and variables

Each repo: its worktree, branch, commits ahead of main and whether it is dirty." --arg "job" \
  --detail "job:Name number# dir created status repos[name,path,branch,ahead,main,state,origin] env[]" --grant read
cli_cmd "work path" "The job's directory, or one repo's worktree in it" --arg "job" --arg "[repo]" --grant read --result text
cli_cmd "work cd" "Go to the job's directory, or a repo's worktree

It needs agm's shell function (~/.config/sh/20-tools/agm.sh)." --arg "job" --arg "[repo]"
cli_cmd "work env" "The job's isolation variables as export lines

After unset ANFS_WORK ANFS_WORK_SAID ANFS_EVENT_SPOOL:
eval \"\$(agm work env <job>)\"" --arg "job"
cli_cmd "work run" "Run a command with the job's variables set

In the job's directory, or in one repo's worktree; the command's exit status is
run's: agm work run <job> [repo] -- <cmd...>" --passthrough --arg "job" --arg "cmd..."
cli_cmd "work merge" "Fast-forward the job's branch into each repo's main, checked first

Every repo is checked before any is merged: its worktree committed and at the
branch's tip, the clone it came from on main with a clean tracked tree, and the
branch a fast-forward of main (else: rebase it on main). Then git merge
--ff-only of each repo with commits; a source that moved is a source.updated
event (the machine scope, from and to). A repo with nothing to merge is left
alone. Never pushes: that stays the person's (anfs source push). -n checks
the same, prints the rows (STATUS would merge) and merges nothing" \
  --opt "-n --dry-run: Check every repo and print the rows (would merge, nothing to merge); merge nothing" \
  --table "REPO:repo STATUS:status AHEAD:ahead# FROM:from TO:to SOURCE:source :main :base :head" --arg "job" --changes
cli_cmd "work remove" "Remove the worktrees, the branches merged into main, and the directory

Refuses a dirty worktree, a branch with commits not in main, or files in the job's
directory that are in no worktree (empty directories and Claude Code's .claude/.cc-writes
are none). -n prints the plan (each worktree, branch and directory that
goes; under -f what would be lost) and removes nothing; with -f and work
to lose, the plan comes before the question" --alias rm \
  --opt "-n --dry-run: Print the plan: each worktree, branch and directory that goes; remove nothing" \
  --opt "-f --force: Remove anyway, after saying what would be lost" \
  --opt "-y --yes: With -f, do not ask before losing the work" --arg "job" --changes
cli_topic jobs "Jobs: worktrees on one branch, their numbers, and ANFS_WORK"
topic_jobs() {
  cat <<'EOF'
A job is <work home>/<job>/: a git worktree per repo, all on the branch <job>, and .job.yml.
The work home is ~/.local/share/anfs/work ($XDG_DATA_HOME/anfs/work), a standard: wanted
elsewhere, link it. agm work cd <job> goes there, wsm home show says where it is.
The checkouts under ~/.local/share/anfs/sources/ stay on main. Each job has a number,
and its variables (agm work env) keep its tests apart from other jobs' and from the live
install: PMM_SOCK_DIR, PMM_SSH_PORT_BASE, TMPDIR, ROUNDTRIP_SRC_ROOT.

agm work merge <job> lands it: every repo checked first (its worktree committed and at the
branch's tip; the clone on main, its tracked tree clean; the branch a fast-forward of main), then
git merge --ff-only in each, and source.updated for each source that moved. Push stays the
person's (anfs source push); agm work remove <job> then takes the job away.

ANFS_WORK=<job> <tool> ... runs the job's copy of an installed tool, with the job's libraries,
on live data (lib/anfs/work.sh); env and run unset it, so a job's tests never see it. They
unset ANFS_EVENT_SPOOL too: in a run anfsd dispatched, the tests' own events go to the log (or
nowhere: the test helpers set ANFS_EVENT_LOG=off), never into the run's spool as the run's.
EOF
}

# What completion asks for: file names only
complete_job() {
  local f
  for f in "$AW_HOME"/*/.job.yml; do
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

_aw_require_yq() { anfs_require yq "brew install yq"; }

# --- a job on disk ------------------------------------------------------------------------------

_aw_job_dir() { printf '%s\n' "$AW_HOME/$1"; }
_aw_job_file() { printf '%s\n' "$AW_HOME/$1/.job.yml"; }

# A job's name is its branch's: a valid branch name, and one directory (no /). Not main or master:
# such a job would take over the branch its work merges into, and remove would delete it.
_aw_valid_job() {
  [[ -n "$1" && "$1" != */* && "$1" != -* ]] && git check-ref-format --branch "$1" >/dev/null 2>&1 ||
    cli_usage_err "'$1' is not a job name: a branch name with no /"
  case "$1" in
    main|master|HEAD) cli_usage_err "'$1' is not a job name: it is the branch a job's work merges into" ;;
  esac
}

_aw_job_exists() {
  _aw_valid_job "$1"
  [[ -f "$(_aw_job_file "$1")" ]] || anfs_die "no job '$1' in $(anfs_display "$AW_HOME") (agm work list)"
}

_aw_job_number() { yq -r '.number' "$(_aw_job_file "$1")"; }

# The job's repos, one per line: name<TAB>origin<TAB>base<TAB>main
_aw_job_repos() {
  yq -r '.repos[] | [.name, .origin, .base, .main] | @tsv' "$(_aw_job_file "$1")"
}

# The lowest number no job has, from 1
_aw_free_number() {
  local f n=1 taken=" "
  for f in "$AW_HOME"/*/.job.yml; do
    [[ -f "$f" ]] || continue
    taken+="$(yq -r '.number' "$f") "
  done
  while [[ "$taken" == *" $n "* ]]; do n=$((n + 1)); done
  echo "$n"
}

# Between choosing a number and writing it to .job.yml: a directory (mkdir is atomic) holding the
# pid of the `new` that took it. One whose pid is gone is taken over; one held for 10 s is 75.
_AW_NUMBERS_LOCK=""
_aw_lock_numbers() {
  local lock="$AW_HOME/.numbers.lock" i pid
  mkdir -p "$AW_HOME"
  for (( i = 0; i < 100; i++ )); do
    if mkdir "$lock" 2>/dev/null; then
      echo $$ > "$lock/pid"
      _AW_NUMBERS_LOCK="$lock"
      trap _aw_unlock_numbers EXIT
      return 0
    fi
    pid=$(cat "$lock/pid" 2>/dev/null || true)
    if [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null; then
      rm -rf "$lock"
      continue
    fi
    sleep 0.1
  done
  anfs_fail 75 "another agm work new holds $(anfs_display "$lock")${pid:+ (pid $pid)}"
}
_aw_unlock_numbers() {
  [[ -z "$_AW_NUMBERS_LOCK" ]] || rm -rf "$_AW_NUMBERS_LOCK"
  _AW_NUMBERS_LOCK=""
}

# --- the repos a job can hold -------------------------------------------------------------------

# Source <name> by its id (<org> alone: <org>/anfs), or by its label alone (kernel for
# anfs/kernel) when exactly one source has it, into REPLY (the id); 1 for none, 2 (said) for several
_aw_source_id() {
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
_aw_repo_origin() {
  local name="$1" i url dir
  REPO_WT="$name"
  gitsrc_collect
  if _aw_source_id "$name"; then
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
  _aw_space_repo "$name" && return 0
  anfs_die "'$name' is neither a source (anfs source list) nor a repository an installed space clones (wsm repo ls)"
}

# A repository some installed space's space.yml clones, by the name of its directory, into REPLY.
# Read from `wsm repo list --json` (never by column): each row has the clone's path, `dir`, null
# while its space is not installed. ANFS_TABLE=json: a reader gets JSON whatever this process was
# told.
_aw_space_repo() {
  local name="$1" wsm path dir
  local -a found=()
  anfs_tool_bin wsm; wsm="$REPLY"
  [[ -x "$wsm" ]] || return 1
  _aw_require_yq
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
_aw_main_of() {
  local b
  for b in main master; do
    git -C "$1" show-ref --verify -q "refs/heads/$b" && { echo "$b"; return 0; }
  done
  git -C "$1" symbolic-ref --short HEAD 2>/dev/null || echo main
}

# A worktree of <origin> at <path> on <branch>: the branch as it is when the repo has it, else
# cut from <from>
_aw_worktree_add() {
  local origin="$1" path="$2" branch="$3" from="$4"
  if git -C "$origin" show-ref --verify -q "refs/heads/$branch"; then
    git -C "$origin" worktree add -q "$path" "$branch"
  else
    git -C "$origin" worktree add -q -b "$branch" "$path" "$from"
  fi
}

# A worktree shares its repository's config, so a job's worktree has its repo's hooks as they are:
# a source is wired by `anfs source update`, never by making a job. One wired to core's runner
# elsewhere than its fixed place (core moved, or a checkout's own: lib/anfs/repo.sh's
# anfs_repo_hooks_repair) is moved to core's runner, as `anfs source update` would.
_aw_wire_hooks() {
  local wt="$1" runner
  anfs_repo_hooks_runner; runner="$REPLY"
  if anfs_repo_hooks_repair "$wt" "$runner"; then
    anfs_info "$(basename "$wt"): core.hooksPath moved to $(anfs_display "$runner") (from $(anfs_display "$REPLY"))"
  elif [[ "$ANFS_REPO_HOOKS" == missing ]]; then
    anfs_warn "$(basename "$wt"): core.hooksPath $(anfs_display "$REPLY") does not exist: no git hook runs there"
  fi
}

# A source's worktree name, rather than a space's repository (only sources get the hooks)
_aw_is_source() {
  _aw_source_id "$1" >/dev/null 2>&1
}

# Add <name> (from <origin>) to a job: the worktree, then its entry in .job.yml. Returns 1, having
# said why, when the worktree could not be made.
_aw_join() {
  local job="$1" name="$2" origin="$3" from="$4" dir wt main base
  dir=$(_aw_job_dir "$job")
  wt="$dir/$name"
  main=$(_aw_main_of "$origin")
  [[ "$job" != "$main" ]] || { anfs_warn "$name: '$job' is the branch its work merges into, not a job"; return 1; }
  [[ -n "$from" ]] || from="$main"
  git -C "$origin" rev-parse --verify -q "$from^{commit}" >/dev/null ||
    { anfs_warn "$name: no commit '$from' to cut the branch from"; return 1; }
  _aw_worktree_add "$origin" "$wt" "$job" "$from" || { anfs_warn "$name: git worktree add failed"; return 1; }
  base=$(git -C "$wt" rev-parse HEAD)
  N="$name" O="$origin" B="$base" M="$main" \
    yq -i '.repos += [{"name": strenv(N), "origin": strenv(O), "base": strenv(B), "main": strenv(M)}]' "$dir/.job.yml"
  ! _aw_is_source "$name" || _aw_wire_hooks "$wt"
}

# --- -n's plans (core AGENTS.md, "Every change to the machine is shown and reversible") -----------

# What _aw_join would do for <name> (from <origin>), nothing made: the worktree and its branch, a
# source's hooks moved (_aw_wire_hooks's case). 1, said, when the run would refuse it.
_aw_join_plan() {
  local job="$1" name="$2" origin="$3" from="$4" wt main at runner
  wt="$(_aw_job_dir "$job")/$name"
  main=$(_aw_main_of "$origin")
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
  _agm_say "  record   $name in $(anfs_display "$(_aw_job_file "$job")") (its origin, base and main)"
  if _aw_is_source "$name"; then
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
_aw_remove_plan() {
  local job="$1" force="$2" dir name origin base main k v
  dir=$(_aw_job_dir "$job")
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
  done < <(_aw_job_repos "$job")
  while IFS=$'\t' read -r k v; do
    case "$k" in TMPDIR|PMM_SOCK_DIR) [[ -z "$v" || ! -e "$v" ]] || _agm_say "  delete   $(anfs_display "$v") (the job's $k)" ;; esac
  done < <(_aw_job_env "$job")
  _agm_say "  delete   $(anfs_display "$dir") (the job's directory)"
}

# --- state --------------------------------------------------------------------------------------

# One repo's state, into REPLY: missing, dirty, ahead N, clean (nothing done yet) or merged (its
# commits are in main). AHEAD is the count of commits not in main on the job's branch, read in the
# origin so that a worktree that is gone, or on another branch, still counts it, and at the
# worktree's HEAD. AHEAD_REVS is what was counted, for `git log`.
_aw_repo_state() {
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
_aw_job_state() {
  local job="$1" dir name origin base main rank=0 r ahead=0
  dir=$(_aw_job_dir "$job")
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aw_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    ahead=$((ahead + AHEAD))
    case "$REPLY" in
      missing) r=5 ;; dirty) r=4 ;; ahead*) r=3 ;; clean) r=2 ;; *) r=1 ;;
    esac
    (( r <= rank )) || rank=$r
  done < <(_aw_job_repos "$job")
  case $rank in
    5) REPLY=missing ;; 4) REPLY=dirty ;; 3) REPLY="ahead $ahead" ;; 2) REPLY=clean ;; 1) REPLY=merged ;;
    *) REPLY=clean ;;
  esac
}

# The job's isolation variables, one NAME<TAB>value per line (anfs/core README.md, "Jobs: agm work"; AGENTS.md, "Jobs testing at once")
_aw_job_env() {
  local job="$1" n uid
  n=$(_aw_job_number "$job")
  uid=$(id -u)
  printf '%s\t%s\n' \
    ANFS_WORK_JOB "$job" \
    ANFS_WORK_NUMBER "$n" \
    ROUNDTRIP_SRC_ROOT "$(_aw_job_dir "$job")" \
    PMM_SOCK_DIR "$ANFS_WORK_TMP/pmm-work-$uid-$n" \
    PMM_SSH_PORT_BASE "$((2222 + 100 * n))" \
    TMPDIR "$ANFS_WORK_TMP/anfs-work-$uid-$n"
}

# --- the commands -------------------------------------------------------------------------------

cmd_work_new() {
  local job="$1" from="${CLI_OPT[from]:-}" dir name i
  shift
  _aw_valid_job "$job"
  _aw_require_yq
  dir=$(_aw_job_dir "$job")
  [[ ! -e "$dir" ]] || anfs_fail 73 "job '$job' exists ($(anfs_display "$dir"))"
  local -a names=() origins=()
  [[ $# -gt 0 ]] || set -- anfs/kernel
  for name in "$@"; do
    [[ " ${names[*]} " != *" $name "* ]] || continue
    _aw_repo_origin "$name"
    [[ " ${names[*]} " != *" $REPO_WT "* ]] || continue
    names+=("$REPO_WT") origins+=("$REPLY")
  done
  if _agm_dry; then
    local ok=true
    _agm_plan_head "work new $job ${names[*]}"
    _agm_say "  make     $(anfs_display "$dir") and its .job.yml (branch $job, number $(_aw_free_number))"
    for i in "${!names[@]}"; do _aw_join_plan "$job" "${names[$i]}" "${origins[$i]}" "$from" || ok=false; done
    if ! $ok; then _agm_say "  the run would stop there and take back what it made: nothing is made"; _agm_plan_end; return 1; fi
    _agm_plan_end
    return 0
  fi

  # The number is taken under a lock: two `new` at once must not both get the lowest free one
  _aw_lock_numbers
  [[ ! -e "$dir" ]] || { _aw_unlock_numbers; anfs_fail 73 "job '$job' exists ($(anfs_display "$dir"))"; }
  mkdir -p "$dir"
  J="$job" NUM="$(_aw_free_number)" C="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    yq -n '.branch = strenv(J) | .number = (strenv(NUM) | tonumber) | .created = strenv(C) | .repos = []' > "$dir/.job.yml"
  _aw_unlock_numbers
  for i in "${!names[@]}"; do
    if ! _aw_join "$job" "${names[$i]}" "${origins[$i]}" "$from"; then
      # Nothing half made: take back the worktrees already added, then the directory
      _aw_undo_new "$job" "$i" names origins
      exit 1
    fi
  done
  _aw_new_report "$job" "${names[@]}"
}

# Undo the first <count> worktrees of a new job that failed part way, and its directory
_aw_undo_new() {
  local job="$1" count="$2" i
  local -n _n="$3" _o="$4"
  for (( i = 0; i < count; i++ )); do
    git -C "${_o[$i]}" worktree remove --force "$(_aw_job_dir "$job")/${_n[$i]}" 2>/dev/null || true
    # -d: only a branch nothing was committed on yet
    git -C "${_o[$i]}" branch -q -d "$job" >/dev/null 2>&1 || true
  done
  rm -rf "$(_aw_job_dir "$job")"
}

_aw_new_report() {
  local job="$1" dir
  shift
  dir=$(_aw_job_dir "$job")
  if anfs_json_on; then
    anfs_result job "$job" dir "$dir" branch "$job" number "$(_aw_job_number "$job")"
    return 0
  fi
  anfs_info "Job $job (number $(_aw_job_number "$job")) in $(anfs_display "$dir"), branch $job:"
  local name
  for name in "$@"; do anfs_info "  $name"; done
}

cmd_work_add() {
  local job="$1" name dir
  shift
  _aw_job_exists "$job"
  _aw_require_yq
  dir=$(_aw_job_dir "$job")
  local -a added=()
  ! _agm_dry || _agm_plan_head "work add $job $*"
  for name in "$@"; do
    _aw_repo_origin "$name"
    if [[ -n "$(N="$REPO_WT" yq -r '.repos[] | select(.name == strenv(N)) | .name' "$dir/.job.yml")" ]]; then
      if _agm_dry; then _agm_say "  stays    $REPO_WT: in job $job already"; else anfs_info "$REPO_WT is in job $job already"; fi
      continue
    fi
    if _agm_dry; then _aw_join_plan "$job" "$REPO_WT" "$REPLY" "" || { _agm_plan_end; return 1; }; continue; fi
    _aw_join "$job" "$REPO_WT" "$REPLY" "" || exit 1
    added+=("$REPO_WT")
  done
  if _agm_dry; then _agm_plan_end; return 0; fi
  [[ ${#added[@]} -eq 0 ]] || _aw_new_report "$job" "${added[@]}"
}

cmd_work_list() {
  local f job repos
  _aw_require_yq
  {
    for f in "$AW_HOME"/*/.job.yml; do
      [[ -f "$f" ]] || continue
      job=$(basename "$(dirname "$f")")
      repos=$(yq -r '[.repos[].name] | join(" ")' "$f")
      _aw_job_state "$job"
      anfs_row "$job" "$(yq -r '.branch' "$f")" "$repos" "$REPLY" "$(yq -r '.number' "$f")"
    done
  } | anfs_table
}

cmd_work_show() {
  local job="$1" dir name origin base main k v branch
  _aw_job_exists "$job"
  _aw_require_yq
  dir=$(_aw_job_dir "$job")
  _aw_job_state "$job"
  anfs_field job "$job"
  anfs_field number "$(_aw_job_number "$job")"
  anfs_field dir "$dir"
  anfs_field created "$(yq -r '.created' "$dir/.job.yml")"
  anfs_field status "$REPLY"
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aw_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    branch=$(git -C "$dir/$name" symbolic-ref --short HEAD 2>/dev/null || echo -)
    anfs_entry --text "$(printf '%-10s %s  branch %s, %s ahead of %s, %s  (from %s)' "$name" "$(anfs_display "$dir/$name")" \
      "$branch" "$AHEAD" "$main" "$REPLY" "$(anfs_display "$origin")")" \
      repos "$name" "" path="$dir/$name" branch="$branch" ahead="$AHEAD" main="$main" state="$REPLY" origin="$origin"
  done < <(_aw_job_repos "$job")
  while IFS=$'\t' read -r k v; do anfs_entry env "$k=$v"; done < <(_aw_job_env "$job")
  anfs_detail
  anfs_json_on || echo "run its tools on live data: ANFS_WORK=$job <tool> ..."
}

cmd_work_path() {
  local job="$1" repo="${2:-}" dir
  _aw_job_exists "$job"
  dir=$(_aw_job_dir "$job")
  if [[ -n "$repo" ]]; then
    [[ -n "$(N="$repo" yq -r '.repos[] | select(.name == strenv(N)) | .name' "$dir/.job.yml")" ]] ||
      anfs_die "job $job has no repo '$repo' (agm work add $job $repo)"
    dir="$dir/$repo"
  fi
  printf '%s\n' "$dir"
}

cmd_work_cd() {
  anfs_die "agm work cd needs agm's shell function (source ~/.config/sh/20-tools/agm.sh, or open a new shell); or: cd \"\$(agm work path $*)\""
}

cmd_work_env() {
  local k v
  _aw_job_exists "$1"
  # A job's tests run its code by path, never through the switch (lib/anfs/work.sh), and never
  # log into a dispatched run's spool (anfsd reads only the export lines)
  echo "unset ANFS_WORK ANFS_WORK_SAID ANFS_EVENT_SPOOL"
  while IFS=$'\t' read -r k v; do
    printf 'export %s=%q\n' "$k" "$v"
  done < <(_aw_job_env "$1")
}

cmd_work_run() {
  local job="$1" k v dir
  shift
  _aw_job_exists "$job"
  dir=$(_aw_job_dir "$job")
  # run <job> <repo> -- <cmd...>: in that repo's worktree
  if [[ $# -ge 2 && "$1" != -- && "$2" == -- ]]; then
    dir=$(cmd_work_path "$job" "$1")
    shift
  fi
  [[ "${1:-}" != -- ]] || shift
  [[ $# -gt 0 ]] || cli_usage_err "run needs a command: agm work run $job [repo] -- <cmd...>"
  while IFS=$'\t' read -r k v; do export "$k=$v"; done < <(_aw_job_env "$job")
  # A job's tests run its code by path, never through the switch (lib/anfs/work.sh), and never
  # log into a dispatched run's spool (lib/anfs/events.sh)
  unset ANFS_WORK ANFS_WORK_SAID ANFS_EVENT_SPOOL
  mkdir -p "$TMPDIR"
  chmod 700 "$TMPDIR"
  cd "$dir"
  exec "$@"
}

# --- merge ---------------------------------------------------------------------------------------

# The source whose clone is <origin>, into REPLY (its id), "" when it is none (a space's repository)
_aw_origin_source() {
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
_aw_merge_check() {
  local job="$1" name="$2" origin="$3" main="$4" wt head
  wt="$(_aw_job_dir "$job")/$name"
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
    { REPLY="$name: $main moved on ($(git -C "$origin" rev-parse --short "$MAIN_AT")) and $job is no fast-forward of it: rebase it (agm work run $job $name -- git rebase $main)"; return 0; }
  TODO=true
}

cmd_work_merge() {
  local job="$1" name origin base main n=0 i
  local -a names=() origins=() mains=() tips=() froms=() todo=() problems=() rows=() landed=()
  _aw_job_exists "$job"
  _aw_require_yq
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aw_merge_check "$job" "$name" "$origin" "$main"
    if [[ -n "$REPLY" ]]; then problems+=("$REPLY"); continue; fi
    names+=("$name") origins+=("$origin") mains+=("$main") tips+=("$TIP") froms+=("$MAIN_AT") todo+=("$TODO")
  done < <(_aw_job_repos "$job")
  if [[ ${#problems[@]} -gt 0 ]]; then
    local msg
    msg=$(printf '%s; ' "${problems[@]}")
    anfs_die "not merging job $job, nothing merged: ${msg%; }"
  fi
  if _agm_dry; then _aw_merge_plan "$job"; return 0; fi

  for i in "${!names[@]}"; do
    name="${names[$i]}" origin="${origins[$i]}" main="${mains[$i]}"
    _aw_origin_source "$origin"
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
  anfs_json_on || (( n == 0 )) || anfs_info "Merged job $job into main: not pushed (anfs source push), agm work remove $job when done"
}

# What merge would do, every repo checked (cmd_work_merge's arrays), nothing merged: its rows,
# STATUS would merge or nothing to merge; as text between the plan's head and end, with the
# source.updated each source that moves would get
_aw_merge_plan() {
  local job="$1" i name origin main src from to commits
  local -a rows=() events=()
  for i in "${!names[@]}"; do
    name="${names[$i]}" origin="${origins[$i]}" main="${mains[$i]}"
    _aw_origin_source "$origin"; src="$REPLY"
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
  anfs_json_on || _agm_plan_head "work merge $job"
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
_aw_job_extras() {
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

cmd_work_remove() {
  local job="$1" force=${CLI_OPT[force]:-false} dir name origin base main extras
  local -a problems=() lost=()
  _aw_job_exists "$job"
  _aw_require_yq
  dir=$(_aw_job_dir "$job")
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aw_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    case "$REPLY" in
      dirty) problems+=("$name: uncommitted changes"); lost+=("$(git -C "$dir/$name" status --short | sed "s|^|  $name: |")") ;;
    esac
    if (( AHEAD > 0 )); then
      problems+=("$name: $AHEAD commits not in $main")
      lost+=("$(git -C "$origin" log --oneline "${AHEAD_REVS[@]}" --not "$main" -- | sed "s|^|  $name: |")")
    fi
  done < <(_aw_job_repos "$job")
  extras=$(_aw_job_extras "$dir")
  if [[ -n "$extras" ]]; then
    problems+=("files in $(anfs_display "$dir") that are in no worktree")
    lost+=("$(sed 's|^|  |' <<< "$extras")")
  fi

  if [[ ${#problems[@]} -gt 0 ]]; then
    local msg
    msg=$(printf '%s; ' "${problems[@]}")
    $force || anfs_die "not removing job $job: ${msg%; }; -f removes it anyway"
    ! _agm_dry || _agm_plan_head "work remove -f $job"
    echo "Removing job $job loses:"
    printf '%s\n' "${lost[@]}"
    if _agm_dry; then _aw_remove_plan "$job" "$force"; _agm_plan_end; return 0; fi
    if ! ${CLI_OPT[yes]:-false}; then _agm_plan_head "work remove -f $job"; _aw_remove_plan "$job" "$force"; fi
    anfs_confirm "removing job $job loses the work above" "Remove job $job?"
  fi
  if _agm_dry; then _agm_plan_head "work remove $job"; _aw_remove_plan "$job" "$force"; _agm_plan_end; return 0; fi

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
  done < <(_aw_job_repos "$job")
  # The job's per-number directories go with it, so the next job of that number starts empty
  local k v
  while IFS=$'\t' read -r k v; do
    case "$k" in TMPDIR|PMM_SOCK_DIR) [[ -z "$v" ]] || rm -rf "${v:?}" ;; esac
  done < <(_aw_job_env "$job")
  rm -rf "${dir:?}"
  if anfs_json_on; then anfs_result job "$job" removed true; else anfs_info "Removed job $job"; fi
}

