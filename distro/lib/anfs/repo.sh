#!/usr/bin/env bash
# anfs_repo_* — one git clone at one path: name it, clone it, read its state, pull it, switch its
# origin to ssh. `anfs source` (sources.sh) and `wsm repo` both use it; policy is theirs (sources pull
# on a TTL and skip a dirty clone; space repositories are never pulled). sources.sh loads it.
# Nothing here resets a branch: an update fast-forwards or rebases cleanly, or changes nothing.
#
# Like everything in lib/anfs/ it only defines functions, depends on no tool, and is safe under
# `set -euo pipefail`. Written for the bash floor (5.2, see bash.sh); not in the bootstrap set
# (install.sh clones core with its own git clone before any library exists). It prints nothing of
# its own: messages are the caller's, and only git speaks, on error. The one exception is the last
# section, anfs_repo_push_cli: the `push` command `anfs source push` and `wsm repo push` share, which
# prints a list and so needs what every tool has loaded (cli.sh, table.sh, log.sh).

# The directory git clone would make for <url>, into REPLY: its last part, without a trailing /
# or .git (git@host:org/app.git, https://host/org/app/, /srv/app.git, host:app: app). Empty when
# it has none. No fork, for loops over many entries.
anfs_repo_name_reply() {
  local n="${1%/}"
  n="${n%.git}" n="${n%/}"
  n="${n##*/}" n="${n##*:}"
  REPLY=""
  [[ -z "$n" || "$n" == . || "$n" == .. ]] || REPLY="$n"
}

# anfs_repo_name_reply, printed; nothing when the URL names no directory
anfs_repo_name() {
  anfs_repo_name_reply "$1"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
}

# Clone <url> into <dir> (quiet), then check out [ref]: a branch, tag or SHA (after the clone, not
# --branch, so a SHA works). 2 when <dir> exists, untouched; 1 when the clone or the checkout
# fails, and nothing is left at <dir>. git never prompts (GIT_TERMINAL_PROMPT=0): a source that
# needs a credential it has not got fails rather than waits.
anfs_repo_clone() {
  local url="$1" dir="$2" ref="${3:-}"
  [[ ! -e "$dir" && ! -L "$dir" ]] || return 2
  mkdir -p "$(dirname "$dir")" || return 1
  if ! GIT_TERMINAL_PROMPT=0 git clone -q -- "$url" "$dir" ||
     { [[ -n "$ref" ]] && ! git -C "$dir" checkout -q "$ref" --; }; then
    rm -rf -- "$dir"
    return 1
  fi
}

# Commits a clone has that its upstream lacks, as of the last fetch; nothing for no upstream
anfs_repo_ahead() {
  git -C "$1" rev-list --count '@{upstream}..HEAD' 2>/dev/null || true
}

# True when the clone has uncommitted (staged or not) or untracked changes
anfs_repo_dirty() {
  [[ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]]
}

# Where a clone stands, from one `git status --porcelain=v2 --branch` (read only: no fetch, and
# no index refresh written, --no-optional-locks). False when <dir> is not a clone. Sets:
#   ANFS_REPO_BRANCH     the branch checked out (empty: a detached HEAD)
#   ANFS_REPO_UPSTREAM   the branch it tracks (origin/main; empty: none)
#   ANFS_REPO_AHEAD      commits the upstream lacks, as of the last fetch (empty: no upstream,
#   ANFS_REPO_BEHIND     or its ref is gone); commits the upstream has that HEAD lacks
#   ANFS_REPO_CHANGED    tracked files changed, staged or not (unmerged ones too)
#   ANFS_REPO_UNTRACKED  untracked files (not ignored ones)
#   ANFS_REPO_STATE      anfs_repo_status's word
anfs_repo_state() {
  local dir="$1" out line push="" dirty=""
  ANFS_REPO_BRANCH="" ANFS_REPO_UPSTREAM="" ANFS_REPO_AHEAD="" ANFS_REPO_BEHIND=""
  ANFS_REPO_CHANGED=0 ANFS_REPO_UNTRACKED=0 ANFS_REPO_STATE=""
  [[ -d "$dir/.git" || -f "$dir/.git" ]] || return 1
  if [[ -n "${_ANFS_REPO_PENDING[$dir]:-}" ]]; then _anfs_repo_state_take "$dir"; out="$REPLY"
  else out=$(git --no-optional-locks -C "$dir" status --porcelain=v2 --branch 2>/dev/null) || out=""
  fi
  while IFS= read -r line; do
    case "$line" in
      "# branch.head (detached)") ;;
      "# branch.head "*) ANFS_REPO_BRANCH="${line#"# branch.head "}" ;;
      "# branch.upstream "*) ANFS_REPO_UPSTREAM="${line#"# branch.upstream "}" ;;
      "# branch.ab "*)
        line="${line#"# branch.ab +"}"
        ANFS_REPO_AHEAD="${line%% *}" ANFS_REPO_BEHIND="${line##*-}" ;;
      "? "*) ANFS_REPO_UNTRACKED=$(( ANFS_REPO_UNTRACKED + 1 )) ;;
      [12u]" "*) ANFS_REPO_CHANGED=$(( ANFS_REPO_CHANGED + 1 )) ;;
    esac
  done <<< "$out"
  (( ANFS_REPO_CHANGED + ANFS_REPO_UNTRACKED == 0 )) || dirty=dirty
  if [[ -z "$ANFS_REPO_AHEAD" ]]; then push="no upstream"
  elif (( ANFS_REPO_AHEAD > 0 )); then push=unpushed
  fi
  if [[ -n "$dirty" && -n "$push" ]]; then ANFS_REPO_STATE="$dirty, $push"
  elif [[ -n "$dirty$push" ]]; then ANFS_REPO_STATE="$dirty$push"
  else ANFS_REPO_STATE=clean
  fi
}

# The git status anfs_repo_state reads, of every clone <dir>..., started side by side and not
# waited for: the next anfs_repo_state of each reads it then (once: a later one asks git again).
# For a read of many clones that has other work meanwhile (wsm show). One fork for them all (a fork
# of a large shell is what costs), which starts each status and gives back, in order, each one's
# <dir> 0x1d <output> 0x1f <exit status> 0x1e; one pipe, no file. Taken only in the process that
# started it (a subshell asks git itself).
# Usage: anfs_repo_state_prefetch <dir>...
declare -gA _ANFS_REPO_PENDING=() _ANFS_REPO_GOT=() _ANFS_REPO_READ=()
_ANFS_REPO_BATCH=0
anfs_repo_state_prefetch() {
  local d fd
  local -a dirs=()
  for d in "$@"; do
    [[ -d "$d/.git" || -f "$d/.git" ]] || continue
    [[ -z "${_ANFS_REPO_PENDING[$d]:-}" ]] || continue
    dirs+=("$d")
  done
  (( ${#dirs[@]} )) || return 0
  exec {fd}< <(
    exec 2>/dev/null
    fds=()
    for d in "${dirs[@]}"; do
      exec {f}< <(git --no-optional-locks -C "$d" status --porcelain=v2 --branch; printf '\x1f%s' "$?")
      fds+=("$f")
    done
    for i in "${!dirs[@]}"; do
      out=""
      IFS= read -r -d '' -u "${fds[$i]}" out || true
      printf '%s\x1d%s\x1e' "${dirs[$i]}" "$out"
    done
  )
  _ANFS_REPO_BATCH=$(( _ANFS_REPO_BATCH + 1 ))
  for d in "${dirs[@]}"; do _ANFS_REPO_PENDING[$d]="$BASHPID $fd $_ANFS_REPO_BATCH"; done
}

# A started status of <dir>, into REPLY ("" when it failed); asked of git when it was started in
# another process, or its batch gave none for it. The first of a batch read takes them all.
_anfs_repo_state_take() {
  local p="${_ANFS_REPO_PENDING[$1]}" fd batch all rec out
  unset '_ANFS_REPO_PENDING[$1]'
  fd="${p#* }" batch="${fd#* }" fd="${fd%% *}"
  if [[ "${p%% *}" == "$BASHPID" && -z "${_ANFS_REPO_READ[$batch]:-}" ]]; then
    _ANFS_REPO_READ[$batch]=1
    all=""
    IFS= read -r -d '' -u "$fd" all || true
    exec {fd}<&-
    while [[ "$all" == *$'\x1e'* ]]; do
      rec="${all%%$'\x1e'*}" all="${all#*$'\x1e'}"
      _ANFS_REPO_GOT["${rec%%$'\x1d'*}"]="${rec#*$'\x1d'}"
    done
  fi
  if [[ "${p%% *}" != "$BASHPID" || -z "${_ANFS_REPO_GOT[$1]+x}" ]]; then
    REPLY=$(git --no-optional-locks -C "$1" status --porcelain=v2 --branch 2>/dev/null) || REPLY=""
    return 0
  fi
  out="${_ANFS_REPO_GOT[$1]}"
  unset '_ANFS_REPO_GOT[$1]'
  # its exit status last, behind a 0x1f: a failed status is no output, as anfs_repo_state's own
  if [[ "$out" == *$'\x1f'0 ]]; then
    REPLY="${out%$'\x1f'*}"
    while [[ "$REPLY" == *$'\n' ]]; do REPLY="${REPLY%$'\n'}"; done
  else
    REPLY=""
  fi
}

# State of a directory: clean, dirty (uncommitted or untracked changes), unpushed (commits its
# upstream does not have, as of the last fetch), no upstream (a branch that tracks none, or no
# branch), "dirty, unpushed", "dirty, no upstream", local (exists, not a git repo) or missing.
# Reads only the clone: no fetch.
anfs_repo_status() {
  if anfs_repo_state "$1"; then echo "$ANFS_REPO_STATE"
  elif [[ -d "$1" ]]; then echo local
  else echo missing
  fi
}

# When the clone last fetched (a fetch or a pull: git's FETCH_HEAD), as an epoch in REPLY; empty
# when it never has (a fresh clone writes none) or <dir> is not a clone
anfs_repo_fetched() {
  local f
  REPLY=""
  f=$(git -C "$1" rev-parse -q --git-path FETCH_HEAD 2>/dev/null) || return 0
  [[ "$f" == /* ]] || f="$1/$f"
  [[ -f "$f" ]] || return 0
  REPLY=$(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null) || REPLY=""
  [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=""
}

# Fetch the clone at <dir> from its remotes (quiet; never asks for a password): the remote-tracking
# refs move, the branch and the working tree do not. 1 when it fails, git's first error line in
# REPLY.
anfs_repo_fetch() {
  local err
  REPLY=""
  err=$(GIT_TERMINAL_PROMPT=0 git -C "$1" fetch -q 2>&1 >/dev/null) && return 0
  _anfs_repo_push_err "$err"
  [[ "$REPLY" != "git push failed" ]] || REPLY="git fetch failed"
  return 1
}

# The last commit of the clone at <dir>: ANFS_REPO_SHA (short), ANFS_REPO_SUBJECT, ANFS_REPO_DATE
# (the committer's, ISO 8601); all empty when there is none
anfs_repo_last_commit() {
  local out
  ANFS_REPO_SHA="" ANFS_REPO_SUBJECT="" ANFS_REPO_DATE=""
  out=$(git -C "$1" log -1 --format='%h%x1f%cI%x1f%s' 2>/dev/null) || return 0
  [[ -n "$out" ]] || return 0
  IFS=$'\x1f' read -r ANFS_REPO_SHA ANFS_REPO_DATE ANFS_REPO_SUBJECT <<< "$out"
}

# The clone's own git hooks (its local core.hooksPath, core AGENTS.md "Git hooks"): REPLY the path
# (~ expanded; a relative one is the work tree's), empty when none is set; ANFS_REPO_HOOKS none,
# ok, or missing: set to a directory that is not there, so git runs no hook at all, and says
# nothing (core's runner left behind when core moved: anfs-mku3m). Read only.
anfs_repo_hooks() {
  REPLY=$(git -C "$1" config --local --type=path --get core.hooksPath 2>/dev/null) || REPLY=""
  ANFS_REPO_HOOKS=none
  [[ -n "$REPLY" ]] || return 0
  [[ "$REPLY" == /* ]] || REPLY="$1/$REPLY"
  if [[ -d "$REPLY" ]]; then ANFS_REPO_HOOKS=ok; else ANFS_REPO_HOOKS=missing; fi
}

# True when <path> names core's git hook runner, wherever it is or was: its fixed place
# (ANFS_GIT_HOOKS, ~/.local/lib/anfs-git-hooks) or a library's git-hooks/ (a checkout's
# distro/lib/anfs, Homebrew's <prefix>/lib/anfs)
anfs_repo_hooks_core() {
  local p="${1%/}"
  [[ "$p" == */lib/anfs/git-hooks || ( -n "${ANFS_GIT_HOOKS:-}" && "$p" == "${ANFS_GIT_HOOKS%/}" ) ]]
}

# The runner a repo's core.hooksPath should name, into REPLY: its fixed place (ANFS_GIT_HOOKS,
# anfs/core's link) when that leads to a runner, else the installed library's own git-hooks/ (no
# anfs/core installed yet: a path that goes stale when core moves, repaired once the link is there)
anfs_repo_hooks_runner() {
  if [[ -n "${ANFS_GIT_HOOKS:-}" && -x "$ANFS_GIT_HOOKS/run" ]]; then REPLY="$ANFS_GIT_HOOKS"
  else REPLY="${ANFS_LIB_INSTALLED:+$ANFS_LIB_INSTALLED/git-hooks}"
  fi
}

# A clone whose core.hooksPath names core's runner (anfs_repo_hooks_core) somewhere other than
# <runner> (anfs_repo_hooks_runner's), pointed at <runner>, when the path it names is not there
# (core moved: anfs-mku3m) or <runner> is the fixed place (a checkout's path is moved off before
# it goes stale). True when it moved it (REPLY the old path); false when there was nothing to move
# (anfs_repo_hooks's ANFS_REPO_HOOKS says what it is: a path of the repo's own, missing or not, is
# left alone), <runner> is no runner, or git could not write the config. Worktrees share the
# config: one move covers them all.
anfs_repo_hooks_repair() {
  local dir="$1" runner="${2%/}" old
  anfs_repo_hooks "$dir"
  old="$REPLY"
  [[ -n "$old" && "${old%/}" != "$runner" && -x "$runner/run" ]] && anfs_repo_hooks_core "$old" || return 1
  [[ "$ANFS_REPO_HOOKS" == missing || ( -n "${ANFS_GIT_HOOKS:-}" && "$runner" == "${ANFS_GIT_HOOKS%/}" ) ]] || return 1
  git -C "$dir" config --local core.hooksPath "$runner" 2>/dev/null || return 1
  REPLY="$old"
}

# A clone with no core.hooksPath of its own pointed at <runner> (anfs_repo_hooks_runner's): what
# `anfs source update` does to a source not yet wired (anfs-fzo46; a repo that is no source wires
# itself: git config core.hooksPath ~/.local/lib/anfs-git-hooks). True when it set it; false when
# it has one already (anfs_repo_hooks's ANFS_REPO_HOOKS says what), <runner> is no runner, or git
# could not write the config
anfs_repo_hooks_wire() {
  local dir="$1" runner="${2%/}"
  anfs_repo_hooks "$dir"
  [[ "$ANFS_REPO_HOOKS" == none && -n "$runner" && -x "$runner/run" ]] || return 1
  git -C "$dir" config --local core.hooksPath "$runner" 2>/dev/null
}

# How long ago <epoch> was, from [now], into REPLY: 12s ago, 3m ago, 2h ago, 4d ago
anfs_ago() {
  local now="${2:-}" s
  [[ -n "$now" ]] || printf -v now '%(%s)T' -1
  s=$(( now - $1 ))
  (( s >= 0 )) || s=0
  if (( s < 120 )); then REPLY="${s}s ago"
  elif (( s < 7200 )); then REPLY="$(( s / 60 ))m ago"
  elif (( s < 172800 )); then REPLY="$(( s / 3600 ))h ago"
  else REPLY="$(( s / 86400 ))d ago"
  fi
}

# Bring the clone at <dir> up to its upstream (quiet) without ever dropping a commit (anfs-ox8c):
# fetch, then fast-forward. A branch with commits its upstream lacks is never reset: when the
# upstream moved too, its commits are rebased onto it only when that applies cleanly, else nothing
# changes. --ff-only: a fast-forward or nothing, never a rebase (the automatic updates: no commit
# is rewritten unasked). Only git speaks, on error; it never prompts (GIT_TERMINAL_PROMPT=0). Sets
# ANFS_REPO_UPSTREAM (origin/main), ANFS_REPO_REBASED (how many commits were rebased; 0: none)
# and, on 3, ANFS_REPO_UNPUSHED (the commits the upstream lacks, "<short sha> <subject>" a line,
# newest first).
# 0 up to date, fast-forwarded or rebased; 1 git failed (no upstream, a detached HEAD,
# unreachable); 2 dirty: nothing done; 3 its commits and the upstream's diverged and were not
# rebased (a conflict, or --ff-only): nothing changed.
anfs_repo_update() {
  local ff_only=false dir ahead behind
  [[ "${1:-}" != --ff-only ]] || { ff_only=true; shift; }
  dir="$1"
  ANFS_REPO_UPSTREAM="" ANFS_REPO_REBASED=0 ANFS_REPO_UNPUSHED=""
  ! anfs_repo_dirty "$dir" || return 2
  ANFS_REPO_UPSTREAM=$(git -C "$dir" rev-parse -q --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) || {
    ANFS_REPO_UPSTREAM=""
    if git -C "$dir" symbolic-ref -q HEAD >/dev/null; then echo "fatal: no upstream for the current branch" >&2
    else echo "fatal: a detached HEAD: no branch to update" >&2
    fi
    return 1
  }
  GIT_TERMINAL_PROMPT=0 git -C "$dir" fetch -q || return 1
  ahead=$(git -C "$dir" rev-list --count '@{upstream}..HEAD') || return 1
  behind=$(git -C "$dir" rev-list --count 'HEAD..@{upstream}') || return 1
  (( behind > 0 )) || return 0
  if (( ahead == 0 )); then
    git -C "$dir" merge -q --ff-only '@{upstream}'
    return
  fi
  if ! $ff_only; then
    if git -C "$dir" -c rebase.autoStash=false -c rebase.updateRefs=false \
         rebase -q --no-autosquash '@{upstream}' >/dev/null 2>&1; then
      ANFS_REPO_REBASED=$ahead
      return 0
    fi
    git -C "$dir" rebase --abort >/dev/null 2>&1 || true
  fi
  ANFS_REPO_UNPUSHED=$(git -C "$dir" log --format='%h %s' '@{upstream}..HEAD')
  return 3
}

# Push the current branch of the clone at <dir> to its upstream: plain `git push` (quiet), never
# forced, never --set-upstream, tags only as the repo's config says. With -n, only find out.
# ANFS_REPO_BRANCH, ANFS_REPO_UPSTREAM and ANFS_REPO_AHEAD hold what was found (empty when not).
# 0 pushed (with -n: would be); 1 git failed (non-fast-forward, auth, unreachable), with git's first
# error line in REPLY; 2 nothing ahead (as of the last fetch: nothing is fetched); 3 no upstream;
# 4 a detached HEAD; 5 not a clone. A push a pre-push hook refused is a failure like any other
# (versions are bumped at a release only, never on a push: anfs-0iq1y).
anfs_repo_push() {
  local dir="$1" dry=false err
  [[ "${2:-}" != -n ]] || dry=true
  ANFS_REPO_BRANCH="" ANFS_REPO_UPSTREAM="" ANFS_REPO_AHEAD="" REPLY=""
  [[ -n "$dir" && ( -d "$dir/.git" || -f "$dir/.git" ) ]] || return 5
  ANFS_REPO_BRANCH=$(git -C "$dir" symbolic-ref -q --short HEAD) || return 4
  ANFS_REPO_UPSTREAM=$(git -C "$dir" rev-parse -q --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) ||
    { ANFS_REPO_UPSTREAM=""; return 3; }
  ANFS_REPO_AHEAD=$(anfs_repo_ahead "$dir")
  (( ANFS_REPO_AHEAD > 0 )) || return 2
  ! $dry || return 0
  err=$(git -C "$dir" push -q 2>&1 >/dev/null) && return 0
  _anfs_repo_push_err "$err"
  return 1
}

# git push's stderr -> its first error line (one space between words) in REPLY: a rejection, an
# error:, fatal: or remote error line, else the first line, else "git push failed"
_anfs_repo_push_err() {
  local err="$1" line
  local -a w
  REPLY=""
  while IFS= read -r line; do
    case "$line" in
      " ! "*|error:*|fatal:*|ERROR:*|"remote: error"*) read -ra w <<< "$line"; REPLY="${w[*]}"; break ;;
    esac
  done <<< "$err"
  if [[ -z "$REPLY" ]]; then
    while IFS= read -r line; do [[ -z "$line" ]] || { REPLY="$line"; break; }; done <<< "$err"
  fi
  REPLY="${REPLY:-git push failed}"
}

# https://github.com/<x> -> git@github.com:<x>; any other URL unchanged
anfs_repo_ssh_url() {
  if [[ "$1" == https://github.com/* ]]; then
    printf 'git@github.com:%s\n' "${1#https://github.com/}"
  else
    printf '%s\n' "$1"
  fi
}

# Switch the origin of the clone at <dir> from GitHub https to ssh, and print the new URL. 1 when
# there was nothing to switch (no clone, no origin, or an origin that is not GitHub https).
anfs_repo_ssh() {
  local remote new
  remote=$(git -C "$1" remote get-url origin 2>/dev/null) || return 1
  [[ "$remote" == https://github.com/* ]] || return 1
  new=$(anfs_repo_ssh_url "$remote")
  git -C "$1" remote set-url origin "$new" || return 1
  printf '%s\n' "$new"
}

# --- A repository's id (anfs-49apq; where it lives is anfs-w3tnj's open question) -----------------
#
# Every tool gets a repository's id from anfs_repo_id and nowhere else, so where an id lives is
# decided here alone (anfs-w3tnj weighs the root commit against a file). Today it is a file,
# .anfs/id at the repository's root: one line, 10 of a-z0-9 (a space id's shape), read from the
# default branch (origin/HEAD, else main, else master), so every branch and worktree of a clone
# has the one id, and an id not yet committed is not one. A docs store carries one (its index is
# named by it); other repositories may.

ANFS_REPO_ID_FILE=.anfs/id

# The default branch of the clone at <dir> into REPLY: origin/HEAD's, else main, else master; 1
# when it has none of them
anfs_repo_default_branch() {
  local ref
  REPLY=""
  if ref=$(git -C "$1" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && [[ -n "$ref" ]]; then
    REPLY="${ref#origin/}"
    return 0
  fi
  for ref in main master; do
    if git -C "$1" show-ref -q --verify "refs/heads/$ref" 2>/dev/null ||
       git -C "$1" show-ref -q --verify "refs/remotes/origin/$ref" 2>/dev/null; then
      REPLY="$ref"
      return 0
    fi
  done
  return 1
}

# The id of the repository at <dir> into REPLY. 0 an id; 1 none (no id on its default branch, or
# not a clone); 2 a value that is not one (REPLY holds it). One git
anfs_repo_id() {
  local dir="$1" b out
  REPLY=""
  anfs_repo_default_branch "$dir" || return 1
  b="$REPLY" REPLY=""
  out=$(git -C "$dir" show "$b:$ANFS_REPO_ID_FILE" 2>/dev/null) ||
    out=$(git -C "$dir" show "origin/$b:$ANFS_REPO_ID_FILE" 2>/dev/null) || return 1
  out="${out%%$'\n'*}"
  out="${out//[[:space:]]/}"
  REPLY="$out"
  [[ -n "$REPLY" ]] || return 1
  [[ "$REPLY" =~ ^[a-z0-9]{10}$ ]] && return 0
  return 2
}

# The id in the working tree of the clone at <dir> (committed or not) into REPLY; 1 when there is
# no file
anfs_repo_id_file() {
  local line=""
  REPLY=""
  [[ -f "$1/$ANFS_REPO_ID_FILE" ]] || return 1
  { IFS= read -r line < "$1/$ANFS_REPO_ID_FILE"; } 2>/dev/null || true
  REPLY="${line//[[:space:]]/}"
}

# A new id, into REPLY (as a space's: 10 of a-z and 2-7)
anfs_repo_id_new() {
  local a=abcdefghijklmnopqrstuvwxyz234567 i
  REPLY=""
  for (( i = 0; i < 10; i++ )); do REPLY+="${a:$(( ${SRANDOM:-$RANDOM} % 32 )):1}"; done
}

# Write <id> as the id of the clone at <dir> (its working tree's .anfs/id, for the person to
# commit), atomically. 2 when the working tree has one already (REPLY holds it: never changed); 1
# on a failure or when <dir> is not a clone
anfs_repo_id_write() {
  local dir="$1" id="$2" f tmp
  [[ -e "$dir/.git" ]] || return 1
  [[ "$id" =~ ^[a-z0-9]{10}$ ]] || return 1
  if anfs_repo_id_file "$dir"; then return 2; fi
  f="$dir/$ANFS_REPO_ID_FILE"
  mkdir -p -- "${f%/*}" || return 1
  tmp=$(mktemp "${f%/*}/.id.XXXXXX") || return 1
  { printf '%s\n' "$id" > "$tmp" && mv -f -- "$tmp" "$f"; } || { rm -f -- "$tmp"; return 1; }
  REPLY="$id"
}

# --- push, the command: `anfs source push` and `wsm repo push` ----------------------------------------

# `<tool> ... push [name...] [--all] [-n]`. The caller fills ANFS_PUSH_IDS (every repo it has, in
# its list's order, named as its list names it) and ANFS_PUSH_DIRS (each one's clone; empty when
# it has none), and passes its kind (source, repository), its list command (for messages) and
# the names typed; --all and -n are CLI_OPT's. Names are resolved before anything is pushed. One
# row per repo, in the columns the command declares (cli_cmd --table "<KIND>:<kind> STATUS:status
# BRANCH:branch UPSTREAM:upstream :commits :error"); every one is tried, and it returns 1 when any
# was not pushed (no upstream, detached, rejected, not cloned).
ANFS_PUSH_IDS=() ANFS_PUSH_DIRS=()
anfs_repo_push_cli() {
  local kind="$1" listcmd="$2" all=${CLI_OPT[all]:-false} dry=${CLI_OPT[dry-run]:-false}
  shift 2
  local plural="${kind}s" i j name status rc err failed=false rows="" ahead="" n
  local -a pick=()
  [[ "$kind" != *y ]] || plural="${kind%y}ies"

  if [[ $# -gt 0 ]]; then
    ! $all || cli_usage_err "names or --all, not both"
    for name in "$@"; do
      j=""
      for i in "${!ANFS_PUSH_IDS[@]}"; do
        [[ "${ANFS_PUSH_IDS[$i]}" == "$name" ]] && { j=$i; break; }
      done
      [[ -n "$j" ]] || anfs_fail 1 "no $kind '$name' ($listcmd)"
      [[ " ${pick[*]-} " == *" $j "* ]] || pick+=("$j")
    done
  else
    for i in "${!ANFS_PUSH_IDS[@]}"; do
      [[ -n "${ANFS_PUSH_DIRS[$i]}" ]] || continue
      n=$(anfs_repo_ahead "${ANFS_PUSH_DIRS[$i]}")
      (( ${n:-0} > 0 )) || continue
      pick+=("$i")
      ahead+="${ahead:+, }${ANFS_PUSH_IDS[$i]}"
    done
    if ! $all; then
      if [[ -n "$ahead" ]]; then
        cli_usage_err "name the $plural to push, or --all for every one ahead of its upstream: $ahead"
      else
        cli_usage_err "name the $plural to push, or --all (none is ahead of its upstream)"
      fi
    fi
    if [[ ${#pick[@]} -eq 0 ]]; then
      if anfs_json_on; then echo '[]'; else echo "Nothing to push: no $kind is ahead of its upstream"; fi
      return 0
    fi
  fi

  for i in "${pick[@]}"; do
    rc=0
    if $dry; then anfs_repo_push "${ANFS_PUSH_DIRS[$i]}" -n || rc=$?
    else anfs_repo_push "${ANFS_PUSH_DIRS[$i]}" || rc=$?
    fi
    err="$REPLY"
    case $rc in
      0) if $dry; then status="would push $ANFS_REPO_AHEAD"; else status="pushed $ANFS_REPO_AHEAD"; fi
         ! anfs_repo_dirty "${ANFS_PUSH_DIRS[$i]}" || status+=" (uncommitted changes left)" ;;
      1) status=rejected
         anfs_warn "${ANFS_PUSH_IDS[$i]}: rejected: $err" ;;
      2) status="up to date" ;;
      3) status="no upstream" ;;
      4) status=detached ;;
      *) status="not cloned" ;;
    esac
    [[ $rc -eq 0 || $rc -eq 2 ]] || failed=true
    rows+=$(anfs_row "${ANFS_PUSH_IDS[$i]}" "$status" "$ANFS_REPO_BRANCH" "$ANFS_REPO_UPSTREAM" \
      "$ANFS_REPO_AHEAD" "$([[ $rc -ne 1 ]] || printf '%s' "$err")")$'\n'
  done
  printf '%s' "$rows" | anfs_table
  ! $failed
}
