#!/usr/bin/env bash
# agm's jobs (agm job): one piece of work on the toolkit, in its own git worktrees. They were
# `anfs work` (anfs/anfs's anfs-work) until agm took them (anfs-x11ls: jobs are agents' work);
# anfsd's dispatch (a rule's job:) runs agm job new, path and env, and anfs/anfsd depends on agm,
# so every host that runs anfsd has them. A job is a directory in its organisation's jobs/
# (~/.local/share/anfs/organizations/<org>/jobs/<job>, the paths register's job: core's
# anfs_job_dir; anfs-384f5) holding a worktree of every repo the work touches, all on one branch
# named for the job. Its organisation is its space's (the one `create` runs in), else its first
# repo's; its name and its number are host-wide (no two organisations have a job of one name):
#
#   organizations/<org>/jobs/<job>/
#     kernel/  extensions/  anfs/   worktrees of the clones under ~/.local/share/anfs/sources/
#     docs/                      a worktree of a repository an installed space clones
#     machines/<name>/           a test VM's pmm project (pmm.yml): the paths register's vm
#     .job.yml                   the job: its branch, its number, its organisation, its item, its
#                                repos and where each came from
#   ~/.cache/anfs/organizations/<org>/jobs/<job>/scratch/   what the job throws away (the
#                                register's scratch)
#
# Where each goes is the paths register's (core's lib/anfs/paths, anfs-61j5z): `agm job path <job>
# scratch|vms` says it, `agm job show` lists the VMs, `agm job remove` takes the scratch with the
# job (a VM's project is work: refused, as any file in no worktree, until its machine is gone).
#
# The checkouts under sources/ are the live install (the tools on PATH are linked from them) and
# stay on main. A job's number keeps two jobs' tests apart on one host: `agm job env` and `run`
# derive a socket directory, an ssh port range and a TMPDIR from it (_aj_job_env). ANFS_JOB=<job>
# <tool> (a job's copy of a tool, on live data) is core's: lib/anfs/job.sh, which finds the job the
# same way.
#
# A job's worktrees are a noun of their own (anfs-gptfs Q24): `agm worktree create|list|remove
# <repo...> [--job <job>]`, the job the current directory's by default (was `agm job add`).
#
# A job is for an item (anfs-6koq4, chipmunk): `create --item <id>` names it <alias>-<word> (the
# item's first alias, wim show's), records the item, and agm's commit-msg check (agm git check
# commit-msg, cli_git_check_commit_msg) puts its Dsm-Item: on every commit made in the job's
# worktrees that names none. `update <job> name=<new>` renames it: each repo's branch and
# worktree, the job's directory and its scratch; refused while an agent works in it or a shell is
# in it (the person's sandbox among them).
#
# Never pushes, never commits; `merge` fast-forwards each repo's main to the job's branch, after
# checking every repo (anfsd's land/perform.go's checks, moved here: anfs-591ku). `remove` refuses to lose work: a dirty worktree or a branch with
# commits that are not in main, unless -f (which asks first).
#
# Sourced by agm after its libraries (log, cli, table, sources: anfs_gitsrc_env).

# shellcheck source=/dev/null
source "$_ANFS_LIB_DIR/files.sh"   # anfs_lock: the job numbers' lock

# The organisations' root (the paths register's data.organizations): every organisation's jobs/ is
# in it, a job at <root>/<org>/jobs/<job> (core's anfs_job_dir finds it)
anfs_root data.organizations
AJ_ROOT="$REPLY"
# The organisation a job being made goes into (create's, rename's: the job's own), set before its
# directory is asked for
AJ_NEW_ORG="" AJ_NEW_SPACE="" AJ_ITEM_SPACE=""
# Where a job's per-number directories go (the sockets, TMPDIR). /tmp, not $TMPDIR: macOS's is
# too long for a socket's path. Tests point it elsewhere.
: "${ANFS_JOB_TMP_DIR:=/tmp}"

cli_group job "Jobs: one piece of work in its own git worktrees, on one branch

Jobs: one piece of work in its own git worktrees, all on one branch named for
the job (agm help jobs)"
cli_cmd "job create" "Make a job: a worktree of each repo on a new branch <job>

The branches are cut from REF (default: each repo's main). A repo is a source,
by its id (anfs/kernel, rjayroach/anfs) or by its label alone when one source
has it (kernel), or a repository an installed space clones (docs). A source's
worktree is named for it: its label (kernel), its organisation's name for an
organisation's default source (rjayroach). With no repo: anfs/kernel.

--item names the job for its item (wim show: an id or an alias): every
argument is then a repo, and the job is <alias>-<word>, the item's first
alias and --name's word (-i asks for it); without a word the alias alone,
<alias>-2 and on when that is taken. The item is recorded (.job.yml, list,
show), and each commit in the job's worktrees that names no item gets its
Dsm-Item: (agm's commit-msg check). -n prints the plan (the directory, each
worktree and branch) and makes nothing" \
  --opt "-n --dry-run: Print the plan: the job's directory and number, each worktree and branch; make nothing" \
  --opt "--from REF: Cut the branches from REF" \
  --opt "--item id: The item the job is for (wim show): it names the job, and its commits' Dsm-Item:" \
  --opt "--name word: With --item: the word after the item's alias (venture-workflow)" \
  --space "space: The space it pins (default: the item's store's, else ANFS_SPACE, else the current directory's)" \
  --arg "[job]: the job's name (none with --item: every argument is a repo)" --arg "[repo...]" --asks \
  --example "agm job create navy kernel extensions" \
  --example "agm job create --item anfs-pfjaa --name workflow kernel docs" --changes
cli_cmd "job update" "Rename a job, or set its item

Each <field>=<value>: name, a new name for the job: each repo's branch
(git branch -m), its worktree (git worktree move), the job's directory and
its scratch move to it, and .job.yml says it; refused while an agent works
in the job (agm sandbox show), a headless session of its is not ended,
a shell or any process is in its directory or scratch (the person's
sandbox among them), or it has test VMs. item, the item the job is for
(wim show: an id or an alias; item= takes it off). -n prints the plan and
changes nothing" \
  --opt "-n --dry-run: Print the plan: each branch, worktree and directory that moves; change nothing" \
  --arg "job" --arg "field...: name=<new> or item=<id>" \
  --example "agm job update workflow-spike name=venture-workflow item=anfs-pfjaa" \
  --example "agm job update navy name=chipmunk-cli -n" --changes
cli_cmd "job list" "Every job: its branch, repos, status and number

A job's status is the worst of its repos': missing, dirty, ahead N, clean, merged" \
  --table "JOB:job BRANCH:branch REPOS:repos[] STATUS:status NUMBER:number ITEM:item"
cli_cmd "job overlap" "The files two or more jobs change: the work that may conflict when they merge

Each job's changes in each repo: its branch's commits since it left main and
its worktree's uncommitted ones. A row a file that two or more jobs change, the
jobs and their items; a merged job changes nothing. Read before starting work
beside a job, or before merging one: a file in a row merges after the other." \
  --table "REPO:repo PATH:path JOBS:jobs[] ITEMS:items[]" \
  --example "agm job overlap" --example "agm job overlap --repo=kernel"
cli_cmd "job show" "One job: its repos' worktrees and branches, its number and variables

Each repo: its worktree, branch, commits ahead of main and whether it is dirty." --arg "job" \
  --detail "job:Name number# item dir created status scratch repos[name,path,branch,ahead,main,state,origin] vms[name,path,machines] env[]"
cli_cmd "job path" "The job's directory, one repo's worktree in it, its scratch or its VMs'

The job's directory; with a repo, that repo's worktree in it; with scratch,
what the job throws away (in the cache, removed with the job); with vms, where
its test VMs' pmm projects go (machines/<name>/pmm.yml). Where each is comes from
the paths register (anfs path list). -p makes it" --arg "job" \
  --arg "[repo]: a repo of the job, or scratch, or vms" \
  --opt "-p --parents: Make the directory (scratch, vms), and its parents" --grant-write-if parents \
  --example "agm job path navy kernel" --example "cd \"\$(agm job path navy scratch -p)\"" --result text
cli_cmd "job cd" "Go to the job's directory, a repo's worktree, its scratch or its VMs'

Where agm job path says (its repo: a repo of the job, scratch or vms), through
the shell function core's shell init gives agm; going into the job turns its
sandbox on (agm help sandboxes)." --arg "job" --arg "[repo]: a repo of the job, or scratch, or vms" \
  --example "agm job cd navy kernel"
cli_cmd "job env" "The job's isolation variables as export lines

After unset ANFS_JOB _ANFS_JOB_SAID ANFS_EVENT_SPOOL_DIR:
eval \"\$(agm job env <job>)\"" --arg "job"
cli_cmd "job run" "Run a command with the job's variables set

In the job's directory, or in one repo's worktree; the command's exit status is
run's: agm job run <job> [repo] -- <cmd...>" --passthrough --arg "job" --arg "cmd..."
cli_cmd "job merge" "Fast-forward the job's branch into each repo's main, checked first

Every repo is checked before any is merged: its worktree committed and at the
branch's tip, the clone it came from on main with a clean tracked tree, and the
branch a fast-forward of main (else: rebase it on main). Then git merge
--ff-only of each repo with commits; a source that moved is a source.pulled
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
to lose, the plan comes before the question" \
  --opt "-n --dry-run: Print the plan: each worktree, branch and directory that goes; remove nothing" \
  --opt "-f --force: Remove anyway, after saying what would be lost" \
  --opt "-y --yes: With -f, do not ask before losing the work" --arg "job" --changes
cli_group worktree "A job's worktrees: a repo each, on the job's branch (agm help jobs)"
cli_cmd "worktree create" "A repo joins a job: a worktree on the job's branch

A repo joins a job: a worktree on the job's branch, named for the repo as
agm job create names one. --job names the job (default: the one the current
directory is in). A repo in the job already stays. -n prints the plan and
makes nothing" \
  --opt "--job job: The job (default: the one the current directory is in)" \
  --opt "-n --dry-run: Print the plan: each worktree and branch; make nothing" --arg "repo..." \
  --example "agm worktree create sdk" --example "agm worktree create docs --job navy -n" --changes
cli_cmd "worktree list" "A job's worktrees: REPO PATH BRANCH AHEAD STATUS

Each repo of the job (--job, default: the one the current directory is in):
its worktree, the branch it is on, its commits not in main, its status
(missing, dirty, ahead N, clean, merged) and the clone it came from" \
  --opt "--job job: The job (default: the one the current directory is in)" \
  --example "agm worktree ls" --example "agm worktree ls --job navy --json" \
  --table "REPO:repo PATH:path BRANCH:branch AHEAD:ahead# STATUS:status :origin :main :base"
cli_cmd "worktree remove" "A repo leaves a job: its worktree, and the job's branch there when merged

A repo leaves a job (--job, default: the one the current directory is in):
its worktree is removed, the job's branch in its clone deleted when merged
into main, and .job.yml no longer lists it. Refuses a dirty worktree or
commits not in main; -f removes it anyway (asking first, -y not). -n prints
the plan and removes nothing" \
  --opt "--job job: The job (default: the one the current directory is in)" \
  --opt "-n --dry-run: Print the plan: each worktree and branch that goes; remove nothing" \
  --opt "-f --force: Remove anyway: its uncommitted changes and commits not in main are lost" \
  --opt "-y --yes: With -f, do not ask before losing the work" --arg "repo..." \
  --example "agm worktree rm sdk -n" --changes
cli_group sandbox "The person's sandbox in a job: its own homes, the job's tools first

An interactive shell (zsh, bash) that goes into a job's directory or its
scratch turns the job's sandbox on: its XDG and ANFS homes in the sandbox (in
the job's scratch, made on the first entry), the job's worktrees' tools first
on PATH, the job's variables (agm job env) set, ANFS_AGM_SANDBOX=<job>; HOME
stays. Leaving the job restores every variable as it was; another job
switches. An agent working in the job (an edit in it, until its session's
stop, or ANFS_AGM_JOB_AGENT_IDLE seconds for one that died; or a headless session
of the job's) keeps it off, said in one line. Nothing is written in the job's directory, and no other
shell, nor any agent's, sees it (agm help sandboxes)"
cli_cmd "sandbox show" "Whether a job's sandbox is on in this shell, and what it changed

The job (--job, default: the one the current directory is in, or the one on
in this shell): its sandbox's directory, whether it is on in this shell, the
agents working in the job, and, when on, every variable the shell's hook
changed: NAME BEFORE AFTER ((unset) when it was not set; PATH: the entries
added first)" --opt "--job job: The job (default: the one here, or on in this shell)" \
  --example "agm sandbox show" --example "agm sandbox show --job dowel --json" \
  --detail "job:Name status dir:Sandbox made?:- agents[name,kind,idle,path] changes[name,before,after]"
cli_cmd "sandbox remove" "Delete a job's sandbox: what was made in its homes

The job's sandbox (--job, default: the job the current directory is in),
with everything made in it; the next entry makes a new one. Refused while it
is on in this shell (leave the job first). agm job remove takes it with the
job's scratch" --opt "--job job: The job (default: the one here)" --changes \
  --opt "-n --dry-run: Print the plan: the sandbox's directory that goes; remove nothing" \
  --example "agm sandbox remove --job dowel"
cli_topic sandboxes "The person's job sandbox: what the shell's hook sets, and why"
cli_topic jobs "Jobs: worktrees on one branch, their numbers, and ANFS_JOB"
topic_jobs() {
  cat <<'EOF'
A job is organizations/<org>/jobs/<job>/: a git worktree per repo, all on the branch <job>,
and .job.yml. Its space (space:) is its item's store's, else the active space it was made
in (--space, ANFS_SPACE, the directory), and its organisation that space's (else its first
repo's); its name and number are host-wide. agm job env and agm job run export ANFS_SPACE,
its space (else its organisation), so every command in it acts there (the sandbox, whose
data home holds no spaces, unsets it). The organisations' root is the paths register's
data.organizations, ~/.local/share/anfs/organizations (anfs path list). agm job cd <job>
goes there. Beside each job's worktrees: machines/<name>/ (its test VMs' pmm projects: agm job path <job> vms) and, in
the cache, its scratch (agm job path <job> scratch), which agm job remove takes with it.
The checkouts under ~/.local/share/anfs/sources/ stay on main. Each job has a number,
and its variables (agm job env) keep its tests apart from other jobs' and from the live
install: _PMM_SOCK_DIR, ANFS_PMM_SSH_PORT_BASE, TMPDIR, ROUNDTRIP_SRC_ROOT, ANFS_SPACE.

agm job create --item <id> [--name <word>] <repo...> names the job for its item: <alias>-<word>
(venture-workflow), the item in .job.yml, and its Dsm-Item: on each commit in the job's
worktrees that names none (agm's commit-msg check). agm job update <job> name=<new> renames one
(its branches, worktrees, directory and scratch); item=<id> sets its item.
agm worktree create|list|remove <repo...> [--job <job>] adds, lists and takes out a job's repos
(the job the current directory is in by default).

agm job merge <job> lands it: every repo checked first (its worktree committed and at the
branch's tip; the clone on main, its tracked tree clean; the branch a fast-forward of main), then
git merge --ff-only in each, and source.pulled for each source that moved. Push stays the
person's (anfs source push); agm job remove <job> then takes the job away.

ANFS_JOB=<job> <tool> ... runs the job's copy of an installed tool, with the job's libraries,
on live data (lib/anfs/job.sh); env and run unset it, so a job's tests never see it. They
unset ANFS_EVENT_SPOOL_DIR too: in a run anfsd dispatched, the tests' own events go to the log (or
nowhere: the test helpers set ANFS_EVENT_LOG=off), never into the run's spool as the run's.
EOF
}

# What completion asks for: file names only
complete_job() {
  local f
  for f in "$AJ_ROOT"/*/jobs/*/.job.yml; do
    [[ -f "$f" ]] || continue
    f="${f%/.job.yml}"
    printf '%s\n' "${f##*/}"
  done
  return 0
}
# A repo: for job path and job cd, the job's own (its worktrees, by name) and scratch and vms;
# else the sources a job is made from (job create, worktree create)
complete_repo() {
  local d
  case "${_CLI_NAME:-}" in
    "job path"|"job cd")
      [[ ${#CLI_COMPLETE_ARGS[@]} -gt 0 ]] || return 0
      d=$(_aj_job_dir "${CLI_COMPLETE_ARGS[0]}" 2>/dev/null) || return 0
      for d in "$d"/*/.git; do
        [[ -e "$d" ]] || continue
        d="${d%/.git}"
        printf '%s\n' "${d##*/}"
      done
      printf '%s\n' scratch vms
      return 0
      ;;
  esac
  gitsrc_collect 2>/dev/null || return 0
  printf '%s\n' "${GITSRC_NAMES[@]}"
  return 0
}

_aj_require_yq() { anfs_require yq "brew install yq"; }

# --- a job on disk ------------------------------------------------------------------------------

# A job's directory: the organisation's that has it, else (a job being made) AJ_NEW_ORG's
_aj_job_dir() {
  if anfs_job_dir "$1"; then printf '%s\n' "$REPLY"
  else printf '%s\n' "$AJ_ROOT/${AJ_NEW_ORG:-.none}/jobs/$1"
  fi
}
_aj_job_file() { printf '%s\n' "$(_aj_job_dir "$1")/.job.yml"; }

# Every job's .job.yml, one a line, in every organisation, by the job's name (host-wide)
_aj_job_files() {
  local f j
  for f in "$AJ_ROOT"/*/jobs/*/.job.yml; do
    [[ -f "$f" ]] || continue
    j="${f%/.job.yml}"
    printf '%s\t%s\n' "${j##*/}" "$f"
  done | LC_ALL=C sort -t $'\t' -k1,1 | cut -f2-
  return 0
}

# The space a job made here pins (anfs-0zvi6 Q11), into AJ_NEW_SPACE: --space's, else its item's
# store's space (with --item), else the active space (scope.sh's: --space, ANFS_SPACE, the directory: a job's
# worktree its job's space); "" when none. The organisation it goes into, into AJ_NEW_ORG: that
# space's, else the first repo's (<origin>...: a source's clone, sources/<org>/..., or a space's
# clone, organizations/<org>/spaces/...), else your own organisation (anfs organization). Dies
# when none is found, or the space named names none.
_aj_choose_org() {
  local o rc=0
  AJ_NEW_ORG="" AJ_NEW_SPACE="${AJ_ITEM_SPACE:-}"
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  # --space wins over the item's store's
  [[ -z "${_ANFS_SPACE_OPT:-}" ]] || AJ_NEW_SPACE=""
  if [[ -z "$AJ_NEW_SPACE" ]]; then
    anfs_active_space || rc=$?
    (( rc != 2 )) || anfs_die_next "wsm ls" "$_ANFS_ACTIVE_WHY"
    (( rc != 0 )) || AJ_NEW_SPACE="$_ANFS_ACTIVE_SPACE"
  fi
  if [[ -n "$AJ_NEW_SPACE" ]]; then AJ_NEW_ORG="${AJ_NEW_SPACE%%/*}"; return 0; fi
  for o in "$@"; do
    case "$o/" in
      "$_ANFS_SOURCES_DIR"/*/*) o="${o#"$_ANFS_SOURCES_DIR"/}"; AJ_NEW_ORG="${o%%/*}"; return 0 ;;
    esac
    if anfs_space_path "$o"; then AJ_NEW_ORG="${REPLY%%/*}"; return 0; fi
  done
  gitsrc_collect 2>/dev/null || true
  if gitsrc_own_repo 2>/dev/null; then AJ_NEW_ORG="$GITSRC_OWN_ORG"; return 0; fi
  anfs_die "no organisation for the job: make it in a space (wsm list), or from a source's repo"
}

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
  [[ -f "$(_aj_job_file "$1")" ]] || anfs_die "no job '$1' in any organisation ($(anfs_display "$AJ_ROOT")/*/jobs; agm job list)"
}

_aj_job_number() { yq -r '.number' "$(_aj_job_file "$1")"; }
# The item the job is for ("" when none)
_aj_job_item() { yq -r '.item // ""' "$(_aj_job_file "$1")"; }

# The job's repos, one per line: name<TAB>origin<TAB>base<TAB>main
_aj_job_repos() {
  yq -r '.repos[] | [.name, .origin, .base, .main] | @tsv' "$(_aj_job_file "$1")"
}

# The lowest number no job has, from 1: host-wide, every organisation's jobs
_aj_free_number() {
  local f n=1 taken=" "
  while IFS= read -r f; do
    taken+="$(yq -r '.number' "$f") "
  done < <(_aj_job_files)
  while [[ "$taken" == *" $n "* ]]; do n=$((n + 1)); done
  echo "$n"
}

# Between choosing a number and writing it to .job.yml: core's anfs_lock (files.sh), a directory
# holding the pid of the `new` that took it. One whose pid is gone is broken under its guard (only
# one waiter takes it over); one held for 10 s is 75.
_AW_NUMBERS_LOCK=""
_aj_lock_numbers() {
  local lock="$AJ_ROOT/.numbers.lock"
  mkdir -p "$AJ_ROOT"
  anfs_lock "$lock" 100 ||
    anfs_fail 75 "another agm job create holds $(anfs_display "$lock") ($_ANFS_LOCK_WHY)"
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

# A repository some installed space's space.yml clones, into REPLY (REPO_WT its directory's name):
# by its wsm id (wsm repo ls's REPOSITORY, anfs/technical/infra), or by the name of its directory;
# a name several spaces clone, the one of the space the command is in (--space, ANFS_SPACE, the
# current directory's), else refused with the ids to choose from (anfs-77qy2). Read from `wsm repo
# list --json` (never by column): each row has the clone's path, `dir`, null while its space is not
# installed. _ANFS_TABLE=json: a reader gets JSON whatever this process was told.
_aj_space_repo() {
  local name="$1" wsm id space path dir i
  local -a found=() spaces=() ids=()
  anfs_tool_bin wsm; wsm="$REPLY"
  [[ -x "$wsm" ]] || return 1
  _aj_require_yq
  while IFS=$'\t' read -r id space path dir; do
    [[ -n "$path" && -n "$dir" && -e "$dir/.git" ]] || continue
    if [[ "$id" == "$name" ]]; then REPLY="$dir" REPO_WT="${path##*/}"; return 0; fi
    [[ "${path##*/}" == "$name" ]] || continue
    found+=("$dir") spaces+=("$space") ids+=("$id")
  done < <(_ANFS_TABLE=json "$wsm" repo list --json 2>/dev/null |
    yq -p json -r '.[] | select(.dir != null) | [.repository // "", .space // "", .path, .dir] | @tsv' 2>/dev/null || true)
  case ${#found[@]} in
    0) return 1 ;;
    1) REPLY="${found[0]}"; return 0 ;;
  esac
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if anfs_active_space --quiet 2>/dev/null; then
    for i in "${!spaces[@]}"; do
      [[ "${spaces[$i]}" == "$_ANFS_ACTIVE_SPACE" ]] || continue
      REPLY="${found[$i]}"
      return 0
    done
  fi
  anfs_fail 2 "'$name' is the name of several repositories spaces clone: name one by its id (${ids[*]})"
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
      [[ "$ANFS_REPO_HOOKS" == missing || ( -n "${_ANFS_GIT_HOOKS:-}" && "$runner" == "${_ANFS_GIT_HOOKS%/}" ) ]]; then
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
    case "$k" in TMPDIR|_PMM_SOCK_DIR) [[ -z "$v" || ! -e "$v" ]] || _agm_say "  delete   $(anfs_display "$v") (the job's $k)" ;; esac
  done < <(_aj_job_env "$job")
  _aj_job_cache "$job"
  [[ -z "$REPLY" || ! -e "$REPLY" ]] || _agm_say "  delete   $(anfs_display "$REPLY") (the job's scratch)"
  _agm_say "  delete   $(anfs_display "$dir") (the job's directory)"
}

# The job's directory in the cache (its scratch's parent: the cache's organizations/<org>/jobs/<job>), into REPLY;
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

# The space a job pins (its .job.yml's space:, anfs-0zvi6 Q11; else its organisation), on stdout
_aj_job_space() {
  local f
  f=$(_aj_job_file "$1")
  yq -r '.space // .org // ""' "$f" 2>/dev/null || true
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
    ANFS_SPACE "$(_aj_job_space "$job")" \
    _PMM_SOCK_DIR "$ANFS_JOB_TMP_DIR/pmm-job-$uid-$n" \
    ANFS_PMM_SSH_PORT_BASE "$((2222 + 100 * n))" \
    TMPDIR "$ANFS_JOB_TMP_DIR/anfs-job-$uid-$n"
}

# --- the commands -------------------------------------------------------------------------------

# The item <ref> names (wim show: an id or an alias), its id into AJ_ITEM and its first alias into
# _AJ_ALIAS (empty when it has none); dies when wim cannot say or <ref> is no item
_aj_item() {
  local wim json err
  AJ_ITEM="" _AJ_ALIAS="" AJ_ITEM_SPACE=""
  anfs_tool_bin wim; wim="$REPLY"
  [[ -x "$wim" ]] || wim=$(command -v wim 2>/dev/null) || anfs_fail 69 "an item needs wim (anfs/wim) to read it"
  _aj_require_yq
  err=$(mktemp "${TMPDIR:-/tmp}/agm-item.XXXXXX")
  if ! json=$(_ANFS_TABLE=json ANFS_LOG=off "$wim" show "$1" --json </dev/null 2>"$err"); then
    REPLY=$(grep -v '^next:' "$err" | head -n 1); rm -f -- "$err"
    anfs_die_next "wim show $1" "no item $1 here: ${REPLY#wim: }"
  fi
  rm -f -- "$err"
  IFS=$'\x1f' read -r AJ_ITEM _AJ_ALIAS REPLY < <(US=$'\x1f' yq -p json -r '[.id // "", .name // "", .kind // ""] | join(strenv(US))' <<< "$json" 2>/dev/null) || true
  [[ -n "$AJ_ITEM" && "$REPLY" != unit ]] || anfs_die_next "wim show $1" "$1 is no item (wim show $1)"
  # the space of the item's store (the job pins it: anfs-0zvi6 Q11)
  local dsm
  anfs_tool_bin dsm; dsm="$REPLY"
  [[ -x "$dsm" ]] || dsm=$(command -v dsm 2>/dev/null) || dsm=""
  [[ -z "$dsm" ]] || AJ_ITEM_SPACE=$(ANFS_LOG=off "$dsm" store show "$AJ_ITEM" --json </dev/null 2>/dev/null | yq -p json -r '.space // ""' 2>/dev/null) || AJ_ITEM_SPACE=""
}

# Whether <name> is taken for a job of the repos <origin>...: its directory, or the branch in one
_aj_name_taken() {
  local name="$1" o
  shift
  [[ ! -e "$(_aj_job_dir "$name")" ]] || return 0
  for o in "$@"; do git -C "$o" show-ref --verify -q "refs/heads/$name" && return 0; done
  return 1
}

# The name of a job for the item (AJ_ITEM, _AJ_ALIAS) with <word> (may be empty), of the repos
# <origin>..., into REPLY: <alias>-<word>; with no word the alias, then <alias>-2 and on, the first
# not taken. The id stands in for an item with no alias.
_aj_item_job() {
  local word="$1" base n=2
  shift
  base="${_AJ_ALIAS:-$AJ_ITEM}"
  if [[ -n "$word" ]]; then REPLY="$base-$word"; return 0; fi
  REPLY="$base"
  while _aj_name_taken "$REPLY" "$@"; do REPLY="$base-$n" n=$((n + 1)); done
}

cmd_job_create() {
  local job="" from="${CLI_OPT[from]:-}" item="${CLI_OPT[item]:-}" word="${CLI_OPT[name]:-}" dir name i
  [[ -z "$word" || -n "$item" ]] || cli_usage_err "--name is the word after an item's alias: with --item (else name the job)"
  if [[ -z "$item" ]]; then
    if [[ $# -eq 0 ]] && ${CLI_OPT[interactive]:-false}; then anfs_ask "a job's name" "The job's name (a branch name)"; set -- "$REPLY"; fi
    [[ $# -gt 0 && -n "$1" ]] || cli_usage_err "a job's name, or --item <id> to name it for its item"
    job="$1"
    shift
    _aj_valid_job "$job"
  fi
  _aj_require_yq
  local -a names=() origins=()
  [[ $# -gt 0 ]] || set -- anfs/kernel
  for name in "$@"; do
    [[ " ${names[*]} " != *" $name "* ]] || continue
    _aj_repo_origin "$name"
    [[ " ${names[*]} " != *" $REPO_WT "* ]] || continue
    names+=("$REPO_WT") origins+=("$REPLY")
  done
  if [[ -n "$item" ]]; then
    _aj_item "$item"
    if [[ -z "$word" ]] && ${CLI_OPT[interactive]:-false}; then
      anfs_ask "--name" "A word for the job after ${_AJ_ALIAS:-$AJ_ITEM}- (empty: ${_AJ_ALIAS:-$AJ_ITEM} alone)" ""
      word="$REPLY"
    fi
    [[ -z "$word" ]] || [[ "$word" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || cli_usage_err "--name '$word': one word (a-z, 0-9, . _ -)"
    _aj_item_job "$word" "${origins[@]}"
    job="$REPLY"
    _aj_valid_job "$job"
  fi
  # a job's name is host-wide: one of any organisation is taken
  if anfs_job_dir "$job"; then anfs_fail 73 "job '$job' exists ($(anfs_display "$REPLY"))"; fi
  _aj_choose_org "${origins[@]}"
  dir=$(_aj_job_dir "$job")
  [[ ! -e "$dir" ]] || anfs_fail 73 "job '$job' exists ($(anfs_display "$dir"))"
  if _agm_dry; then
    local ok=true
    _agm_plan_head "job create $job ${names[*]}"
    _agm_say "  make     $(anfs_display "$dir") and its .job.yml (branch $job, number $(_aj_free_number), organisation $AJ_NEW_ORG${AJ_NEW_SPACE:+, space $AJ_NEW_SPACE}${AJ_ITEM:+, item $AJ_ITEM})"
    for i in "${!names[@]}"; do _aj_join_plan "$job" "${names[$i]}" "${origins[$i]}" "$from" || ok=false; done
    if ! $ok; then _agm_say "  the run would stop there and take back what it made: nothing is made"; _agm_plan_end; return 1; fi
    _agm_plan_end
    return 0
  fi

  # The number is taken under a lock: two `create` at once must not both get the lowest free one
  _aj_lock_numbers
  [[ ! -e "$dir" ]] || { _aj_unlock_numbers; anfs_fail 73 "job '$job' exists ($(anfs_display "$dir"))"; }
  mkdir -p "$dir"
  J="$job" NUM="$(_aj_free_number)" C="$(date -u +%Y-%m-%dT%H:%M:%SZ)" I="${AJ_ITEM:-}" O="$AJ_NEW_ORG" SP="${AJ_NEW_SPACE:-}" \
    yq -n '.branch = strenv(J) | .number = (strenv(NUM) | tonumber) | .org = strenv(O) | .space = strenv(SP) | .created = strenv(C) | .item = strenv(I) |
      .repos = [] | del(.item | select(. == "")) | del(.space | select(. == ""))' > "$dir/.job.yml"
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

# Undo the first <count> worktrees of a job being made that failed part way, and its directory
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
  local item
  item=$(_aj_job_item "$job")
  if anfs_json_on; then
    anfs_result job "$job" dir "$dir" branch "$job" number "$(_aj_job_number "$job")" item "$item"
    return 0
  fi
  anfs_info "Job $job (number $(_aj_job_number "$job")${item:+, item $item}) in $(anfs_display "$dir"), branch $job:"
  local name
  for name in "$@"; do anfs_info "  $name"; done
}

# The job a worktree command means (--job, else the one the current directory is in, else the
# one whose sandbox is on in this shell), into REPLY
_aj_job_opt() {
  if [[ -n "${CLI_OPT[job]:-}" ]]; then _aj_job_exists "${CLI_OPT[job]}"; REPLY="${CLI_OPT[job]}"; return 0; fi
  _aj_job_at "$PWD" && return 0
  if [[ -n "${ANFS_AGM_SANDBOX:-}" && -f "$(_aj_job_file "$ANFS_AGM_SANDBOX")" ]]; then REPLY="$ANFS_AGM_SANDBOX"; return 0; fi
  cli_usage_err "not in a job: --job <job> (agm job list)"
}

# `agm worktree create <repo...> [--job <job>]`: each repo a worktree on the job's branch
cmd_worktree_create() {
  local job name dir
  _aj_job_opt; job="$REPLY"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  local -a added=()
  ! _agm_dry || _agm_plan_head "worktree create $* --job $job"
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

# `agm worktree list [--job <job>]`: a row a repo of the job
cmd_worktree_list() {
  local job dir name origin base main branch
  _aj_job_opt; job="$REPLY"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    _aj_repo_state "$dir/$name" "$origin" "$base" "$main" "$job"
    branch=$(git -C "$dir/$name" symbolic-ref --short HEAD 2>/dev/null || echo -)
    anfs_row "$name" "$dir/$name" "$branch" "$AHEAD" "$REPLY" "$origin" "$main" "$base"
  done < <(_aj_job_repos "$job") | anfs_table
}

# `agm worktree remove <repo...> [--job <job>] [-f] [-y]`: each repo out of the job, in the plan
# shape: refused (1) when dirty or ahead of main, unless -f (asked first)
cmd_worktree_remove() {
  local job dir name origin base main force=${CLI_OPT[force]:-false} lose=false refused=false wt
  local -A want=() seen=()
  _aj_job_opt; job="$REPLY"
  _aj_require_yq
  dir=$(_aj_job_dir "$job")
  for name in "$@"; do _aj_repo_origin "$name"; want[$REPO_WT]=1; done
  local -a gone=()
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" && -n "${want[$name]:-}" ]] || continue
    seen[$name]=1
    wt="$dir/$name"
    _aj_repo_state "$wt" "$origin" "$base" "$main" "$job"
    if [[ "$REPLY" == dirty ]] || (( AHEAD > 0 )); then
      local what=""
      [[ "$REPLY" != dirty ]] || what="uncommitted changes"
      (( AHEAD == 0 )) || what+="${what:+, }$AHEAD commits not in $main"
      if ! $force; then anfs_change "$name" remove refused "$what: -f removes it anyway"; refused=true; continue; fi
      lose=true
      anfs_change "$name" remove plan "$(anfs_display "$wt") and the branch $job in $(anfs_display "$origin") (-f: $what lost)"
    elif [[ -e "$wt" ]]; then
      anfs_change "$name" remove plan "$(anfs_display "$wt"); the branch $job in $(anfs_display "$origin") when merged into $main"
    else
      anfs_change "$name" remove plan "its worktree is gone: pruned in $(anfs_display "$origin"), the branch $job when merged"
    fi
    gone+=("$name")
  done < <(_aj_job_repos "$job")
  for name in "${!want[@]}"; do
    [[ -n "${seen[$name]:-}" ]] || { anfs_change "$name" remove refused "not a repo of job $job (agm worktree ls --job $job)"; refused=true; }
  done
  if $lose; then
    anfs_changes_plan "Would take ${#gone[@]} repos out of job $job" "removing them loses the work above" "Remove them?"
  else
    anfs_changes_plan "Would take ${#gone[@]} repos out of job $job"
  fi
  if $refused; then anfs_changes_end "Took no repo out of job $job"; return; fi
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" && " ${gone[*]} " == *" $name "* ]] || continue
    wt="$dir/$name"
    if [[ -e "$wt" ]]; then
      if $force; then git -C "$origin" worktree remove --force "$wt"; else git -C "$origin" worktree remove "$wt"; fi ||
        { anfs_change "$name" remove failed "git worktree remove failed: left as it is"; continue; }
    else
      git -C "$origin" worktree prune
    fi
    if git -C "$origin" show-ref --verify -q "refs/heads/$job"; then
      if $force || git -C "$origin" merge-base --is-ancestor "refs/heads/$job" "$main"; then
        git -C "$origin" branch -q -D "$job" || anfs_warn "$name: could not delete the branch $job"
      fi
    fi
    N="$name" yq -i 'del(.repos[] | select(.name == strenv(N)))' "$dir/.job.yml"
    anfs_change "$name" remove "done" "out of job $job"
  done < <(_aj_job_repos "$job")
  anfs_changes_end "Took ${#gone[@]} repos out of job $job" "agm worktree create ${gone[*]} --job $job"
}

cmd_job_list() {
  local f job repos
  _aj_require_yq
  {
    while IFS= read -r f; do
      job=$(basename "$(dirname "$f")")
      repos=$(yq -r '[.repos[].name] | join(" ")' "$f")
      _aj_job_state "$job"
      anfs_row "$job" "$(yq -r '.branch' "$f")" "$repos" "$REPLY" "$(yq -r '.number' "$f")" "$(yq -r '.item // ""' "$f")"
    done < <(_aj_job_files)
  } | anfs_table
}

cmd_job_overlap() {
  local f job item name origin base main
  _aj_require_yq
  {
    while IFS= read -r f; do
      job=$(basename "$(dirname "$f")")
      item=$(yq -r '.item // ""' "$f")
      while IFS=$'\t' read -r name origin base main; do
        [[ -n "$name" ]] || continue
        _aj_job_changes "$(dirname "$f")/$name" "$origin" "$main" "$job" |
          while IFS= read -r path; do printf '%s\t%s\t%s\t%s\n' "$name" "$path" "$job" "$item"; done
      done < <(_aj_job_repos "$job")
    done < <(_aj_job_files)
  } | LC_ALL=C sort -u | awk -F'\t' -v OFS='\t' '
    { key = $1 FS $2
      if (!(key in jobs)) { order[++n] = key; jobs[key] = $3; items[key] = $4; count[key] = 1 }
      else { jobs[key] = jobs[key] " " $3; count[key]++
             if ($4 != "" && (" " items[key] " ") !~ (" " $4 " ")) items[key] = (items[key] == "" ? $4 : items[key] " " $4) } }
    END { for (i = 1; i <= n; i++) { k = order[i]; if (count[k] > 1) { split(k, rp, FS); print rp[1], rp[2], jobs[k], items[k] } } }' |
    while IFS=$'\t' read -r name path jobs item; do
      anfs_row "$name" "$path" "$jobs" "$item"
    done | anfs_table
}

# The files a job changes in one repo, a line each: its branch's commits since it left main (the
# branch, or its worktree's HEAD when it is on another), and its worktree's uncommitted changes
# and new files. Usage: _aj_job_changes <worktree> <origin> <main> <job>
_aj_job_changes() {
  local wt="$1" origin="$2" main="$3" job="$4" tip=""
  if git -C "$origin" show-ref --verify -q "refs/heads/$job"; then tip="refs/heads/$job"
  elif [[ -e "$wt/.git" ]]; then tip=$(git -C "$wt" rev-parse HEAD 2>/dev/null)
  fi
  [[ -z "$tip" ]] || git -C "$origin" diff --name-only "$main...$tip" -- 2>/dev/null
  [[ -e "$wt/.git" ]] || return 0
  git -C "$wt" diff --name-only HEAD -- 2>/dev/null
  git -C "$wt" ls-files --others --exclude-standard 2>/dev/null
  return 0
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
  anfs_field item "$(_aj_job_item "$job")"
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
  local -a org=()
  # a job not made yet (create's, rename's new name): the organisation it goes into
  anfs_job_org "$1" || [[ -z "$AJ_NEW_ORG" ]] || org=("org=$AJ_NEW_ORG")
  case "$2" in
    scratch) anfs_path_reply scratch "" "job=$1" "${org[@]}" ;;
    vms)     anfs_path_reply vm "" "job=$1" "${org[@]}" ;;
  esac || anfs_die "the paths register: $ANFS_PATH_ERROR (anfs path list)"
}

# The job's test VMs: each machines/<name>/ with a pmm.yml, "<name>\t<path>\t<machines>" a line (the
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
      anfs_die "job $job has no repo '$repo' (agm worktree create $repo --job $job)"
    dir="$dir/$repo"
  fi
  printf '%s\n' "$dir"
}

cmd_job_env() {
  local k v
  _aj_job_exists "$1"
  # A job's tests run its code by path, never through the switch (lib/anfs/job.sh), and never
  # log into a dispatched run's spool (anfsd reads only the export lines)
  echo "unset ANFS_JOB _ANFS_JOB_SAID ANFS_EVENT_SPOOL_DIR"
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
  unset ANFS_JOB _ANFS_JOB_SAID ANFS_EVENT_SPOOL_DIR
  mkdir -p "$TMPDIR"
  chmod 700 "$TMPDIR"
  cd "$dir"
  exec "$@"
}

# --- update: a job renamed, its item set (anfs-6koq4) ---------------------------------------------

# The processes whose working directory is <dir> or below it, for each <dir> given, a line each:
# pid TAB command TAB the directory. /proc's on Linux, lsof's on macOS; nothing when neither can say
_aj_cwds_in() {
  local p c d
  local -a dirs=()
  for d in "$@"; do [[ -z "$d" || ! -d "$d" ]] || dirs+=("$(cd "$d" && pwd -P)"); done
  (( ${#dirs[@]} )) || return 0
  {
    if [[ -d /proc/self/cwd || -L /proc/self/cwd ]]; then
      for p in /proc/[0-9]*; do
        c=$(readlink "$p/cwd" 2>/dev/null) || continue
        printf '%s\t%s\n' "${p#/proc/}" "$c"
      done
    elif command -v lsof >/dev/null 2>&1; then
      lsof -nP -a -d cwd -Fpn 2>/dev/null | awk '/^p/ { p = substr($0, 2) } /^n/ && p != "" { print p "\t" substr($0, 2) }'
    fi
  } | while IFS=$'\t' read -r p c; do
    [[ "$p" != "$$" && "$p" != "$BASHPID" ]] || continue
    for d in "${dirs[@]}"; do
      [[ "$c" == "$d" || "$c" == "$d"/* ]] || continue
      printf '%s\t%s\t%s\n' "$p" "$(ps -o comm= -p "$p" 2>/dev/null | sed 's|.*/||')" "$c"
      break
    done
  done
}

# Why <job> cannot be renamed now, a line each (nothing: it can): an agent working in it, a
# headless session of its, its sandbox on in this shell, a process in its directory or scratch,
# its test VMs
_aj_rename_blocks() {
  local job="$1" dir name kind idle where pid cmd at here
  dir=$(_aj_job_dir "$job")
  while IFS=$'\t' read -r name kind idle where; do
    [[ -n "$name" ]] || continue
    _aj_age "$idle"
    if [[ "$kind" == headless ]]; then echo "the headless session $name works in it ($where): agm session rm $name, or wait for it"
    else echo "$name is working in it (an edit $REPLY ago): wait for its session to end (agm sandbox show --job $job)"
    fi
  done < <(_aj_sandbox_agents "$job")
  if [[ "${ANFS_AGM_SANDBOX:-}" == "$job" || "${ANFS_SANDBOX_IS_ANFS_AGM_SANDBOX:-}" == "s$job" ]]; then
    echo "its sandbox is on in this shell: leave the job first (cd)"
  fi
  here=$(pwd -P 2>/dev/null) || here=""
  _aj_job_cache "$job"
  local cache="$REPLY"
  for at in "$dir" "$cache"; do
    [[ -n "$at" && -d "$at" && -n "$here" ]] || continue
    at=$(cd "$at" && pwd -P)
    if [[ "$here" == "$at" || "$here" == "$at"/* ]]; then echo "this shell is in it ($(anfs_display "$here")): leave the job first (cd)"; break; fi
  done
  while IFS=$'\t' read -r pid cmd at; do
    [[ -n "$pid" ]] || continue
    echo "${cmd:-a process} (pid $pid) is in it ($(anfs_display "$at")): a shell of the person's (its sandbox) or an agent's; leave it first"
  done < <(_aj_cwds_in "$dir" "$cache")
  [[ -z "$(_aj_job_vms "$job")" ]] || echo "it has test VMs ($(anfs_display "$dir/machines")): their machines' pmm projects stay where they are (pmm remove them first)"
}

cmd_job_update() {
  local job="$1" f k v new="" item="" set_item=false dir cur newdir name origin base main
  shift
  _aj_job_exists "$job"
  _aj_require_yq
  [[ $# -gt 0 ]] || cli_usage_err "update needs a field: name=<new> or item=<id>"
  for f in "$@"; do
    [[ "$f" == *=* ]] || cli_usage_err "'$f': a field is <field>=<value> (name=<new>, item=<id>)"
    k="${f%%=*}" v="${f#*=}"
    case "$k" in
      name) [[ -n "$v" ]] || cli_usage_err "name= needs the job's new name"; new="$v" ;;
      item) item="$v" set_item=true ;;
      *) cli_usage_err "'$k' is no field of a job: name or item" ;;
    esac
  done
  [[ "$new" != "$job" ]] || new=""
  if $set_item && [[ -n "$item" ]]; then _aj_item "$item"; item="$AJ_ITEM"; fi
  dir=$(_aj_job_dir "$job")
  cur=$(_aj_job_item "$job")
  local -a names=() origins=() mains=() blocks=()
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    names+=("$name") origins+=("$origin") mains+=("$main")
  done < <(_aj_job_repos "$job")
  local oldcache="" newcache=""
  if [[ -n "$new" ]]; then
    _aj_valid_job "$new"
    # renamed in its own organisation; a name is host-wide
    anfs_job_org "$job" && AJ_NEW_ORG="$REPLY"
    if anfs_job_dir "$new"; then anfs_fail 73 "job '$new' exists ($(anfs_display "$REPLY"))"; fi
    newdir=$(_aj_job_dir "$new")
    [[ ! -e "$newdir" ]] || anfs_fail 73 "job '$new' exists ($(anfs_display "$newdir"))"
    for f in "${!names[@]}"; do
      ! git -C "${origins[$f]}" show-ref --verify -q "refs/heads/$new" ||
        anfs_fail 73 "${names[$f]}: a branch $new is in $(anfs_display "${origins[$f]}") already"
    done
    _aj_job_cache "$job"; oldcache="$REPLY"
    _aj_job_cache "$new"; newcache="$REPLY"
    [[ -z "$newcache" || ! -e "$newcache" ]] || anfs_fail 73 "$(anfs_display "$newcache") is there already (job $new's scratch)"
    while IFS= read -r f; do [[ -z "$f" ]] || blocks+=("$f"); done < <(_aj_rename_blocks "$job")
  fi

  # the plan
  anfs_item_width "$job" "${names[@]}" scratch .job.yml
  if $set_item; then
    if [[ "$item" == "$cur" ]]; then anfs_change "$job" keep plan "item ${cur:-none} (as it is)"
    else anfs_change "$job" update plan "item ${item:-none} (was ${cur:-none})"
    fi
  fi
  if [[ -n "$new" ]]; then
    if (( ${#blocks[@]} )); then
      for f in "${blocks[@]}"; do anfs_change "$job" update refused "not renamed: $f"; done
      anfs_changes_end "Job $job is not renamed"
      return 1
    fi
    for f in "${!names[@]}"; do
      name="${names[$f]}" origin="${origins[$f]}"
      v=""
      ! git -C "$origin" show-ref --verify -q "refs/heads/$job" || v="branch $job -> $new in $(anfs_display "$origin")"
      if [[ -e "$dir/$name" ]]; then v+="${v:+; }worktree -> $(anfs_display "$newdir/$name")"
      else v+="${v:+; }its worktree is gone: pruned"
      fi
      anfs_change "$name" update plan "$v"
    done
    anfs_change "$job" update plan "$(anfs_display "$dir") -> $(anfs_display "$newdir") (the job's directory)"
    [[ -z "$oldcache" || ! -e "$oldcache" ]] || anfs_change scratch update plan "$(anfs_display "$oldcache") -> $(anfs_display "$newcache") (its scratch and sandbox)"
    anfs_change .job.yml update plan "branch $new"
  fi
  anfs_changes_plan "Would update job $job${new:+ (renamed $new)}"

  if $set_item && [[ "$item" != "$cur" ]]; then
    I="$item" yq -i '.item = strenv(I) | del(.item | select(. == ""))' "$dir/.job.yml"
    anfs_change "$job" update done "item ${item:-none} (was ${cur:-none})"
  fi
  if [[ -n "$new" ]]; then _aj_rename "$job" "$new"; fi
  anfs_changes_end "Updated job ${new:-$job}" "agm job show ${new:-$job}"
}

# Rename <job> to <new> (checked: cmd_job_update): each repo's branch and worktree, then the
# directory's other files, .job.yml, the scratch and agm's notes. A repo that fails takes back the
# repos done before it, and the job stays as it was.
_aj_rename() {
  local job="$1" new="$2" dir newdir i name origin f oldcache newcache
  dir=$(_aj_job_dir "$job") newdir=$(_aj_job_dir "$new")
  mkdir -p "$newdir"
  local -a done_repos=()
  for i in "${!names[@]}"; do
    name="${names[$i]}" origin="${origins[$i]}"
    if git -C "$origin" show-ref --verify -q "refs/heads/$job" && ! git -C "$origin" branch -m "$job" "$new" 2>/dev/null; then
      _aj_rename_undo "$job" "$new"
      anfs_die "$name: git branch -m $job $new failed in $(anfs_display "$origin"); job $job is left as it was"
    fi
    if [[ -e "$dir/$name" ]]; then
      if ! git -C "$origin" worktree move "$dir/$name" "$newdir/$name" 2>/dev/null; then
        git -C "$origin" branch -m "$new" "$job" 2>/dev/null || true
        _aj_rename_undo "$job" "$new"
        anfs_die "$name: git worktree move failed ($(anfs_display "$dir/$name")); job $job is left as it was"
      fi
    else
      git -C "$origin" worktree prune 2>/dev/null || true
    fi
    done_repos+=("$i")
    anfs_change "$name" update done "branch $new; worktree $(anfs_display "$newdir/$name")"
  done
  # the rest of the job's directory: .job.yml, and what is in no worktree
  for f in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
    [[ -e "$f" || -L "$f" ]] || continue
    mv -- "$f" "$newdir/" || anfs_die "could not move $(anfs_display "$f") to $(anfs_display "$newdir"): finish by hand (mv), then agm job show $new"
  done
  rmdir -- "$dir" 2>/dev/null || anfs_warn "$(anfs_display "$dir") is not empty: left there"
  J="$new" yq -i '.branch = strenv(J)' "$newdir/.job.yml"
  anfs_change "$job" update done "$(anfs_display "$newdir")"
  _aj_job_cache "$job"; oldcache="$REPLY"
  _aj_job_cache "$new"; newcache="$REPLY"
  if [[ -n "$oldcache" && -e "$oldcache" && -n "$newcache" ]]; then
    mkdir -p "${newcache%/*}" && mv -- "$oldcache" "$newcache" ||
      anfs_die "could not move the scratch $(anfs_display "$oldcache") to $(anfs_display "$newcache")"
    anfs_change scratch update done "$(anfs_display "$newcache")"
  fi
  anfs_change .job.yml update done "branch $new"
  # agm's notes of the agents that worked in it: none live (checked), the old ones go
  # shellcheck source=/dev/null
  declare -F _agm_presence_remove >/dev/null || source "$ANFS_AGM_LIB_HOME/presence.sh"
  _agm_presence_remove "$job"
}

# Take back the repos renamed so far (_aj_rename's done_repos), and the new directory
_aj_rename_undo() {
  local job="$1" new="$2" i dir newdir
  dir=$(_aj_job_dir "$job") newdir=$(_aj_job_dir "$new")
  for i in "${done_repos[@]}"; do
    [[ ! -e "$newdir/${names[$i]}" ]] || git -C "${origins[$i]}" worktree move "$newdir/${names[$i]}" "$dir/${names[$i]}" 2>/dev/null || true
    ! git -C "${origins[$i]}" show-ref --verify -q "refs/heads/$new" || git -C "${origins[$i]}" branch -m "$new" "$job" 2>/dev/null || true
  done
  rmdir -- "$newdir" 2>/dev/null || true
}

# --- agm git check commit-msg (the hook runner's: package.yml meta.git.checks) --------------------

# A commit in a job's worktree whose message names no item gets the job's: `Dsm-Item: <id>` in its
# trailer block (git interpret-trailers), so the job's work is the item's by default. Nothing when
# the repository is in no job, the job has no item, or the message names one (any Dsm-Item:).
# Never refuses: a commit is never stopped for this.
cli_git_check_commit_msg() {
  local msg="${1:-}" top item
  [[ -n "$msg" && -f "$msg" ]] || return 0
  top=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  _aj_job_at "$top" || return 0
  top="$REPLY"
  item=$(yq -r '.item // ""' "$(_aj_job_file "$top")" 2>/dev/null) || return 0
  [[ -n "$item" ]] || return 0
  # written, never read (the trailer is dsm's to parse): git adds it unless one of the key is there
  local key=Dsm-Item
  git interpret-trailers --in-place --if-exists doNothing --trailer "$key: $item" "$msg" 2>/dev/null || true
  return 0
}

# --- the person's sandbox (anfs-1v8a2, dowel) ---------------------------------------------------
#
# agm's shell snippet (~/.config/sh/20-tools/agm.sh) turns it on in an interactive shell that goes
# into a job (its directory or its scratch): it asks `agm sandbox __env <job>` (plumbing) for
# the variables, sets them and keeps what it changed in the shell's own environment, the record:
#   ANFS_AGM_SANDBOX=<job>                  the marker (a prompt may show it)
#   ANFS_AGM_SANDBOX_CHANGED="<NAME> ..."   every variable it changed, ANFS_AGM_SANDBOX among them
#   ANFS_SANDBOX_WAS_<NAME>             each one's value before: s<value>, or u (it was unset)
#   ANFS_AGM_SANDBOX_DIR                   the entries it put first on PATH (PATH's record)
# Leaving the job puts each back from the record (PATH: those entries taken out again), and
# drops the record. Nothing is on disk but the sandbox itself, <the job's scratch>/sandbox/
# (config data state cache: the homes). `show` reads the record from its environment, and runs
# again in the real one (_aj_sandbox_reexec), told each value in the sandbox by
# ANFS_SANDBOX_IS_<NAME> (as WAS), so the jobs and agm's notes it reads are the real ones.

# Where the job's sandbox is, into REPLY: <its scratch>/sandbox
_aj_sandbox_dir() {
  _aj_job_place "$1" scratch
  REPLY="$REPLY/sandbox"
}

# The roots the shell's hook matches the current directory against, a line each: the
# organisations' (a job is <root>/<org>/jobs/<job>/...), and the cache's, the scratches'
# (<root>/<org>/jobs/<job>/scratch/...; empty when the register puts a job's scratch elsewhere)
_aj_sandbox_roots() {
  printf '%s\n' "${AJ_ROOT%/}"
  if anfs_path_reply scratch "" org=x job=x; then
    case "$REPLY" in */x/jobs/x/scratch) printf '%s\n' "${REPLY%/x/jobs/x/scratch}" ;; *) echo ;; esac
  else echo
  fi
}

# The job <dir> is in (an organisation's jobs/<job>/..., or a job's scratch), into REPLY; 1 when none
_aj_job_at() {
  local d="$1" root rest
  REPLY=""
  case "$d/" in "$AJ_ROOT"/*/jobs/*/*)
    rest="${d#"$AJ_ROOT"/}" rest="${rest#*/jobs/}" rest="${rest%%/*}"
    [[ -n "$rest" && "$rest" != .* && -f "$(_aj_job_file "$rest")" ]] && { REPLY="$rest"; return 0; } ;;
  esac
  root=$(_aj_sandbox_roots | sed -n 2p)
  [[ -n "$root" ]] || return 1
  case "$d/" in "$root"/*/jobs/*/scratch/*)
    rest="${d#"$root"/}" rest="${rest#*/jobs/}" rest="${rest%%/*}"
    [[ -n "$rest" && "$rest" != .* && -f "$(_aj_job_file "$rest")" ]] && { REPLY="$rest"; return 0; } ;;
  esac
  return 1
}

# The job a sandbox command means, into REPLY: the one named, else the current directory's, else
# the one on in this shell
_aj_sandbox_job() {
  if [[ -n "${1:-}" ]]; then _aj_job_exists "$1"; REPLY="$1"; return 0; fi
  _aj_job_at "$PWD" && return 0
  if [[ -n "${ANFS_AGM_SANDBOX:-}" && -f "$(_aj_job_file "$ANFS_AGM_SANDBOX")" ]]; then REPLY="$ANFS_AGM_SANDBOX"; return 0; fi
  cli_usage_err "not in a job: --job <job> (agm job list)"
}

# The agents working in <job>, a line each: name TAB kind (edit, headless) TAB idle seconds TAB
# where (the path of its last edit; a headless session's state)
_aj_sandbox_agents() {
  local job="$1" actor age path id state j sub now
  # shellcheck source=/dev/null
  declare -F _agm_presence_rows >/dev/null || source "$ANFS_AGM_LIB_HOME/presence.sh"
  while IFS=$'\t' read -r actor age path; do
    [[ -z "$actor" ]] || printf '%s\tedit\t%s\t%s\n' "$actor" "$age" "$path"
  done < <(_agm_presence_rows "$job")
  # anfsd's headless sessions of the job, not ended (its records, the bus's: headless.sh)
  declare -F _ag_records >/dev/null || return 0
  now=$EPOCHSECONDS
  while IFS=$'\t' read -r id state _ _ _ _ j sub _; do
    [[ -n "$id" && "$j" == "$job" ]] || continue
    ! _ag_ended "$state" || continue
    _ag_epoch "$sub"
    printf 'headless:%s\theadless\t%s\t%s\n' "${id: -8}" "$(( now - REPLY ))" "$state"
  done < <(_ag_records 2>/dev/null)
}

# <seconds> as a person reads an age (45s, 3m, 2h), into REPLY
_aj_age() {
  local s="$1"
  if (( s < 60 )); then REPLY="${s}s"; elif (( s < 3600 )); then REPLY="$(( s / 60 ))m"; else REPLY="$(( s / 3600 ))h"; fi
}

# The variables the sandbox of <job> sets, given this process's environment (the real one), a
# line each: NAME TAB value (set), -NAME (unset), +PATH TAB <dirs> (put first on PATH)
_aj_sandbox_vars() {
  local job="$1" sb dir name origin base main k v rel base_dir wt d lib="" add=""
  _aj_sandbox_dir "$job"; sb="$REPLY"
  dir=$(_aj_job_dir "$job")
  # the homes: XDG's, anfs's, and every exported ANFS_<TOOL>_<CLASS>_HOME under XDG's real one
  printf '%s\t%s\n' XDG_CONFIG_HOME "$sb/config" XDG_DATA_HOME "$sb/data" XDG_STATE_HOME "$sb/state" XDG_CACHE_HOME "$sb/cache"
  printf '%s\t%s\n' ANFS_CONFIG_HOME "$sb/config/anfs" ANFS_DATA_HOME "$sb/data/anfs" ANFS_STATE_HOME "$sb/state/anfs" ANFS_CACHE_HOME "$sb/cache/anfs"
  while IFS= read -r k; do
    [[ "$k" =~ ^[A-Z][A-Z0-9_]*_(CONFIG|DATA|STATE|CACHE)_HOME$ ]] || continue
    case "$k" in XDG_*_HOME|ANFS_CONFIG_HOME|ANFS_DATA_HOME|ANFS_STATE_HOME|ANFS_CACHE_HOME) continue ;; esac
    case "${BASH_REMATCH[1]}" in
      CONFIG) base_dir="$XDG_CONFIG_HOME" rel=config ;;
      DATA) base_dir="$XDG_DATA_HOME" rel=data ;;
      STATE) base_dir="$XDG_STATE_HOME" rel=state ;;
      *) base_dir="$XDG_CACHE_HOME" rel=cache ;;
    esac
    v="${!k}"
    case "$v" in "$base_dir"/*) printf '%s\t%s\n' "$k" "$sb/$rel/${v#"$base_dir"/}" ;; esac
  done < <(compgen -e)
  # mise keeps the real homes: the tools it installed and the configs it trusts stay as they are
  [[ -n "${MISE_CONFIG_DIR:-}" ]] || printf '%s\t%s\n' MISE_CONFIG_DIR "$XDG_CONFIG_HOME/mise"
  [[ -n "${MISE_DATA_DIR:-}" ]] || printf '%s\t%s\n' MISE_DATA_DIR "$XDG_DATA_HOME/mise"
  [[ -n "${MISE_STATE_DIR:-}" ]] || printf '%s\t%s\n' MISE_STATE_DIR "$XDG_STATE_HOME/mise"
  [[ -n "${MISE_CACHE_DIR:-}" ]] || printf '%s\t%s\n' MISE_CACHE_DIR "$XDG_CACHE_HOME/mise"
  # the worktrees' tools first, in the job's order: a checkout's distro/bin (anfs's own) and each
  # package's bin that holds a tool; anfs's library the job's, when a worktree has it
  while IFS=$'\t' read -r name origin base main; do
    [[ -n "$name" ]] || continue
    wt="$dir/$name"
    [[ ! -d "$wt/distro/bin" ]] || add+="${add:+:}$wt/distro/bin"
    [[ -n "$lib" || ! -f "$wt/distro/lib/anfs/schema.sh" ]] || lib="$wt/distro/lib/anfs"
    for d in "$wt"/packages/*/home/.local/bin; do
      if [[ -d "$d" ]] && compgen -G "$d/*" >/dev/null; then add+="${add:+:}$d"; fi
    done
  done < <(_aj_job_repos "$job")
  [[ -z "$lib" ]] || printf '%s\t%s\n' ANFS_LIB "$lib"
  [[ -z "$add" ]] || printf '+PATH\t%s\n' "$add"
  # the job's own (agm job env), and never a job's switch or a run's spool; nor an active space
  # (ANFS_SPACE): the sandbox's data home holds no spaces, so the job's tests name theirs
  printf -- '-%s\n' ANFS_JOB _ANFS_JOB_SAID ANFS_EVENT_SPOOL_DIR ANFS_SPACE
  _aj_job_env "$job" | grep -v '^ANFS_SPACE'$'\t' || true
  printf '%s\t%s\n' ANFS_AGM_SANDBOX "$job"
}

# `agm sandbox __env <job>` (plumbing, agm.sh's hook): the sandbox made (its homes, the job's
# TMPDIR), then its variables (_aj_sandbox_vars' lines). 75, said in one line, when an agent works
# in the job; 3, silent, when <job> is no job (a directory under an organisation's jobs/ that is none)
cmd_sandbox___env() {
  local job="${1:-}" sb name="" kind idle where k v
  [[ -n "$job" && "$job" != */* && "$job" != .* && -f "$(_aj_job_file "$job")" ]] || exit 3
  _aj_require_yq
  IFS=$'\t' read -r name kind idle where < <(_aj_sandbox_agents "$job") || true
  if [[ -n "$name" ]]; then
    _aj_age "$idle"
    if [[ "$kind" == headless ]]; then
      echo "agm: job $job: the headless session $name works in it ($where): no sandbox in this shell" >&2
    else
      echo "agm: job $job: $name is working in it (an edit $REPLY ago): no sandbox in this shell" >&2
    fi
    exit 75
  fi
  _aj_sandbox_dir "$job"; sb="$REPLY"
  mkdir -p -- "$sb/config" "$sb/data" "$sb/state" "$sb/cache" || anfs_die "could not make $(anfs_display "$sb")"
  while IFS=$'\t' read -r k v; do
    [[ "$k" != TMPDIR ]] || { mkdir -p -- "$v" && chmod 700 "$v"; } || anfs_die "could not make $(anfs_display "$v")"
  done < <(_aj_job_env "$job")
  _aj_sandbox_vars "$job"
}

# `agm sandbox __roots` (plumbing, agm.sh's hook): the organisations' root, then the cache's (the scratches')
cmd_sandbox___roots() { _aj_sandbox_roots; }

# The record's <WAS|IS> value of <NAME> into REPLY; 1 when it was unset (or is not recorded)
_aj_sandbox_rec() {
  local var="ANFS_SANDBOX_$1_$2"
  REPLY="${!var-}"
  [[ "$REPLY" == s* ]] || { REPLY=""; return 1; }
  REPLY="${REPLY#s}"
}

# Run show again in the environment the shell had before the sandbox (the record's WAS values,
# the PATH entries it added taken out), told the sandbox's (IS); nothing when not in one
_aj_sandbox_reexec() {
  local n rest p="" e add
  local -a argv=(sandbox show)
  [[ -n "${ANFS_AGM_SANDBOX_CHANGED:-}" && -z "${_AGM_SANDBOX_REAL:-}" ]] || return 0
  for n in $ANFS_AGM_SANDBOX_CHANGED; do
    [[ "$n" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$n" != PATH ]] || continue
    if [[ -n "${!n+x}" ]]; then export "ANFS_SANDBOX_IS_$n=s${!n}"; else export "ANFS_SANDBOX_IS_$n=u"; fi
    if _aj_sandbox_rec WAS "$n"; then export "$n=$REPLY"; else unset "$n"; fi
  done
  add=":${ANFS_AGM_SANDBOX_DIR:-}:" rest="$PATH:"
  while [[ -n "$rest" ]]; do
    e="${rest%%:*}" rest="${rest#*:}"
    [[ "$add" == *":$e:"* ]] || p+="${p:+:}$e"
  done
  export PATH="$p" _AGM_SANDBOX_REAL=1
  [[ -z "${1:-}" ]] || argv+=(--job "$1")
  ! anfs_json_on || argv+=(--json)
  exec "$AGM_HOME_DIR/bin/agm" "${argv[@]}"
}

cmd_sandbox_show() {
  local job sb on=false n before after bt at is rest name kind idle where
  _aj_sandbox_reexec "${CLI_OPT[job]:-}"
  _aj_require_yq
  _aj_sandbox_job "${CLI_OPT[job]:-}"; job="$REPLY"
  _aj_sandbox_dir "$job"; sb="$REPLY"
  [[ -n "${ANFS_AGM_SANDBOX_CHANGED:-}" && "${ANFS_SANDBOX_IS_ANFS_AGM_SANDBOX:-s${ANFS_AGM_SANDBOX:-}}" == "s$job" ]] && on=true
  anfs_field job "$job"
  if $on; then anfs_field status on "in this shell"; else anfs_field status off "in this shell"; fi
  if [[ -d "$sb" ]]; then anfs_field dir "$sb"; anfs_field made true
  else anfs_field dir "$sb" "not made yet: the first entry makes it"; anfs_field made false
  fi
  while IFS=$'\t' read -r name kind idle where; do
    [[ -n "$name" ]] || continue
    _aj_age "$idle"
    anfs_entry agents "$name" "$kind, $REPLY ago: $(anfs_display "$where")" kind="$kind" idle="$idle" path="$where"
  done < <(_aj_sandbox_agents "$job")
  $on || { anfs_detail; return 0; }
  for n in $ANFS_AGM_SANDBOX_CHANGED; do
    [[ "$n" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    if [[ "$n" == PATH ]]; then
      after="${ANFS_AGM_SANDBOX_DIR:-}" at="" rest="$after:"
      while [[ -n "$rest" ]]; do at+="${at:+:}$(anfs_display "${rest%%:*}")" rest="${rest#*:}"; done
      anfs_entry --text "PATH  (added first)  $at" changes PATH "" before="" after="$after"
      continue
    fi
    is="ANFS_SANDBOX_IS_$n"
    if _aj_sandbox_rec WAS "$n"; then before="$REPLY" bt=$(anfs_display "$REPLY"); else before="" bt="(unset)"; fi
    if [[ -n "${!is+x}" ]]; then
      if _aj_sandbox_rec IS "$n"; then after="$REPLY" at=$(anfs_display "$REPLY"); else after="" at="(unset)"; fi
    elif [[ -n "${!n+x}" ]]; then after="${!n}" at=$(anfs_display "${!n}")
    else after="" at="(unset)"
    fi
    anfs_entry --text "$n  $bt  $at" changes "$n" "" before="$before" after="$after"
  done
  anfs_detail
}

cmd_sandbox_remove() {
  local job sb
  _aj_sandbox_job "${CLI_OPT[job]:-}"; job="$REPLY"
  _aj_sandbox_dir "$job"; sb="$REPLY"
  # on in the shell that runs this: its own environment (agm.sh's wrapper: the record's IS), or a
  # sandbox's environment at all, whose homes are not the real ones
  [[ "${ANFS_AGM_SANDBOX:-}" != "$job" && "${ANFS_SANDBOX_IS_ANFS_AGM_SANDBOX:-}" != "s$job" ]] &&
    [[ -z "${ANFS_AGM_SANDBOX_CHANGED:-}" || -n "${_AGM_SANDBOX_REAL:-}" ]] ||
    anfs_die_next "cd && agm sandbox remove --job $job" "the sandbox of job $job is on in this shell, its homes in it: leave the job first"
  if [[ ! -e "$sb" ]]; then
    anfs_change "$job" keep plan "no sandbox: $(anfs_display "$sb") is not there"
    anfs_changes_end "Nothing to remove"
    return 0
  fi
  anfs_change "$job" remove plan "$(anfs_display "$sb"): the sandbox's homes and everything made in them"
  anfs_changes_plan "Would delete job $job's sandbox" "deleting job $job's sandbox loses what was made in it" "Delete it?"
  rm -rf -- "${sb:?}"
  anfs_change "$job" remove "done" "$(anfs_display "$sb") deleted"
  anfs_changes_end "Deleted job $job's sandbox"
}

topic_sandboxes() {
  cat <<'EOF'
The person tries a job's commands in a shell that goes into the job: cd into
organizations/<org>/jobs/<job> (or below), or into its scratch (agm job path <job> scratch),
and agm's shell snippet (~/.config/sh/20-tools/agm.sh: zsh's chpwd hook, or
bash's PROMPT_COMMAND) turns the job's sandbox on, in that interactive shell
alone:

  XDG_CONFIG_HOME, XDG_DATA_HOME, XDG_STATE_HOME, XDG_CACHE_HOME
                       <the job's scratch>/sandbox/{config,data,state,cache},
                       made on the first entry
  ANFS_*_HOME          in them (anfs/config ...), and every exported
                       ANFS_<TOOL>_<CLASS>_HOME that was under the real XDG home
  MISE_*_DIR           the real ones: mise's tools and trusts stay
  PATH                 the job's worktrees' distro/bin and packages' bins first
  ANFS_LIB             the job's library, when a worktree has one
  agm job env          the job's variables; ANFS_JOB unset
  ANFS_AGM_SANDBOX=<job>   the marker (a prompt may show it)

HOME stays. Leaving the job puts every variable back as it was (one that was
unset, unset); going into another job switches. An agent working in the job
(an edit there, noted by agm's lifecycle hooks until its session's stop, or
for ANFS_AGM_JOB_AGENT_IDLE seconds when it died without one; or a headless
session of the job's) keeps it off, said in one line.
Agents' shells and scripts never run it (non-interactive), and nothing is
written in the job's directory: the record of what changed is the shell's own
environment (ANFS_AGM_SANDBOX_CHANGED, ANFS_SANDBOX_WAS_<NAME>).

What stays the host's is refused there, in one line: the commands a tool
declares --host (HOME outside the moved homes, launchd, systemd, podman,
tart, the keychain, an outside service: agm apply, psm's skill changes, ppm,
pcm) or --bus (what the host's anfsd must see: agm message send, dispatch
pause); their -n still prints the plan. The sandbox isolates anfs's tools,
not the commands a person types: brew, launchctl, git push, podman and the
session host reach the host from it as from anywhere.

  agm sandbox show [--job J]    on in this shell?, where, the agents, and
                                each variable changed: NAME BEFORE AFTER
  agm sandbox remove [--job J]  delete its homes (the next entry starts clean)

agm job remove takes the sandbox with the job's scratch.
EOF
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
    [[ -z "$src" ]] || anfs_event_log --machine source.pulled "$src" "from=${froms[$i]}" "to=${tips[$i]}"
    rows+=("$(anfs_row "$name" merged "$commits" "${range%%..*}" "${range##*..}" "${src:--}" "$main" "${froms[$i]}" "${tips[$i]}")")
  done
  # a source that moved may change a space's routes: agm's projection published again (agm route
  # apply, quietly; anfs-1e99h Q5)
  (( n == 0 )) || cmd___routes
  local r
  for r in "${rows[@]}"; do printf '%s\n' "$r"; done | anfs_table
  anfs_json_on || (( n == 0 )) || anfs_info "Merged job $job into main: not pushed (anfs source push), agm job remove $job when done"
}

# What merge would do, every repo checked (cmd_job_merge's arrays), nothing merged: its rows,
# STATUS would merge or nothing to merge; as text between the plan's head and end, with the
# source.pulled each source that moves would get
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
    [[ -z "$src" ]] || events+=("  event    source.pulled $src $from..$to (after git merge --ff-only in $(anfs_display "$origin"))")
  done
  anfs_json_on || _agm_plan_head "job merge $job"
  local r
  for r in "${rows[@]}"; do printf '%s\n' "$r"; done | anfs_table
  anfs_json_on && return 0
  for r in "${events[@]}"; do printf '%s\n' "$r"; done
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
    if grep -qx machines <<< "$extras"; then
      problems+=("test VMs in $(anfs_display "$dir/machines") (pmm remove their machines first)")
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
    case "$k" in TMPDIR|_PMM_SOCK_DIR) [[ -z "$v" ]] || rm -rf "${v:?}" ;; esac
  done < <(_aj_job_env "$job")
  # and its directory in the cache (its scratch): what it threw away
  _aj_job_cache "$job"
  [[ -z "$REPLY" ]] || rm -rf "${REPLY:?}"
  rm -rf "${dir:?}"
  # agm's notes of the agents that worked in it (lib/anfs/tools/agm/presence.sh)
  # shellcheck source=/dev/null
  declare -F _agm_presence_remove >/dev/null || source "$ANFS_AGM_LIB_HOME/presence.sh"
  _agm_presence_remove "$job"
  if anfs_json_on; then anfs_result job "$job" removed true; else anfs_info "Removed job $job"; fi
}

