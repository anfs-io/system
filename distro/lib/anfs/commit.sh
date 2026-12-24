#!/usr/bin/env bash
# anfs: --commit, what a command wrote into a source committed there (anfs-cgaui)
#
# A command that writes into a source (a new resource, a record, a space) declares it
# (`cli_cmd ... --writes-source`): cli.sh then gives it --commit and --no-commit, and once the
# command's function has returned 0, cli_dispatch calls anfs_commit_end. The command says what it
# wrote, as it writes it:
#
#   anfs_wrote <path>...            a file or directory the command wrote, changed or removed
#   anfs_commit_message <text>      the commit's message (default: the command as typed, its
#                                   positional arguments: `hrm create jdoe`)
#   anfs_commit_end                 cli_dispatch's: commit each repository's paths, or say where
#                                   to commit them
#   anfs_commit_blocked <top> <rel>...  why <top> cannot take a commit of <rel>... now (REPLY),
#                                   false when it can: for a tool that commits its own way (dsm)
#
# Whether it commits: --commit, else --no-commit, else ANFS_COMMIT (auto: commit; off, the
# default: not). Either way the paths are grouped by repository (a command may write into several
# sources), and each is committed on its own:
#
#   - only the paths the command wrote (git add -A then git commit --only: whatever else is staged
#     there stays staged, uncommitted); a message, the trailers of ANFS_COMMIT_TRAILERS (none by
#     default; `;` between them); on the repository's current branch, its hooks run; never pushed
#   - refused, the paths left as written, when the repository is mid-merge, -rebase, -cherry-pick
#     or -revert, has no branch checked out (a detached HEAD), or already has one of the paths
#     staged (someone else's change, which the commit would take)
#   - "committed <sha> in <repository>" (anfs_info), or, not asked to, "next: commit it in
#     <repository> (--commit does it)". A path in no git repository is said once and left
#
# Exit: a refusal, or git's failure, is a warning when ANFS_COMMIT=auto asked for it (the writes
# are done: the command still succeeds), and exit 1 when --commit did. Functions only, the bash
# floor; needs log.sh (anfs_info, anfs_warn, anfs_next); paths.sh's anfs_display when loaded.

_anfs_commit_canon() { (cd -P -- "$1" 2>/dev/null && pwd -P); }
_anfs_commit_show() {
  if declare -F anfs_display >/dev/null; then anfs_display "$1"; else printf '%s\n' "$1"; fi
}

# The paths written (canonical, absolute) and the message, this run's
_ANFS_WROTE=()
_ANFS_COMMIT_MSG=""

# Record what the command wrote. A file reached through a link (a space's space.yml, linked
# from its source) is recorded where the link leads; a path that is gone (a file removed) by its
# parent's canonical path. Usage: anfs_wrote <path>...
anfs_wrote() {
  local p d b t n
  for p in "$@"; do
    [[ -n "$p" ]] || continue
    [[ "$p" == /* ]] || p="$PWD/$p"
    p="${p%/}"
    if [[ -d "$p" ]]; then
      d=$(_anfs_commit_canon "$p") || continue
      _ANFS_WROTE+=("$d")
      continue
    fi
    for (( n = 0; n < 40; n++ )); do
      d="${p%/*}" b="${p##*/}"
      d=$(_anfs_commit_canon "${d:-/}") || continue 2
      p="${d%/}/$b"
      [[ -L "$p" ]] || break
      t=$(readlink -- "$p") || break
      [[ "$t" == /* ]] || t="${d%/}/$t"
      p="$t"
    done
    _ANFS_WROTE+=("$p")
  done
}

# The commit's message, in place of the command as typed. Usage: anfs_commit_message <text>
anfs_commit_message() { _ANFS_COMMIT_MSG="$*"; }

# True when this run commits: --commit, --no-commit, then ANFS_COMMIT. Usage: anfs_commit_wanted
anfs_commit_wanted() {
  ! ${CLI_OPT[commit]:-false} || return 0
  ! ${CLI_OPT[no-commit]:-false} || return 1
  [[ "${ANFS_COMMIT:-off}" == auto ]]
}

# The message: anfs_commit_message's, else "<tool> <command> <positional arguments>"
_anfs_commit_msg() {
  if [[ -n "$_ANFS_COMMIT_MSG" ]]; then REPLY="$_ANFS_COMMIT_MSG"; return; fi
  REPLY="${CLI_TOOL:-${0##*/}}${CLI_COMMAND:+ $CLI_COMMAND}${CLI_POS[*]:+ ${CLI_POS[*]}}"
}

# Why <top> cannot take a commit now, into REPLY; false when it can. Usage: _anfs_commit_blocked <top> <rel>...
_anfs_commit_blocked() {
  local top="$1" f st
  shift
  for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply; do
    st=$(git -C "$top" rev-parse --git-path "$f" 2>/dev/null) || continue
    [[ "$st" == /* ]] || st="$top/$st"
    [[ ! -e "$st" ]] || {
      case "$f" in
        MERGE_HEAD) REPLY="a merge is under way" ;;
        CHERRY_PICK_HEAD) REPLY="a cherry-pick is under way" ;;
        REVERT_HEAD) REPLY="a revert is under way" ;;
        *) REPLY="a rebase is under way" ;;
      esac
      return 0
    }
  done
  git -C "$top" symbolic-ref -q HEAD >/dev/null 2>&1 || { REPLY="no branch is checked out (a detached HEAD)"; return 0; }
  st=$(git -C "$top" diff --cached --name-only -- "$@" 2>/dev/null) || st=""
  if [[ -n "$st" ]]; then
    REPLY="$(printf '%s' "$st" | head -n 1) is staged already"
    return 0
  fi
  return 1
}

anfs_commit_blocked() { _anfs_commit_blocked "$@"; }

# Commit <rel>... in <top>; prints what it did. Returns 1 when refused or git failed (said).
# Usage: _anfs_commit_repo <top> <message> <rel>...
_anfs_commit_repo() {
  local top="$1" msg="$2" shown sha t
  local -a trailers=() rels=() exist=()
  shift 2
  rels=("$@")
  shown=$(_anfs_commit_show "$top")
  if _anfs_commit_blocked "$top" "${rels[@]}"; then
    _anfs_commit_refused "not committed in $shown: $REPLY"
    return 1
  fi
  # what is there is added; a path that is gone only when git knows it (its removal is the change)
  for t in "${rels[@]}"; do
    if [[ -e "$top/$t" || -L "$top/$t" ]] || git -C "$top" ls-files --error-unmatch -- "$t" >/dev/null 2>&1; then
      exist+=("$t")
    fi
  done
  [[ ${#exist[@]} -gt 0 ]] || return 0
  if [[ -z "$(git -C "$top" status --porcelain --untracked-files=all -- "${exist[@]}" 2>/dev/null)" ]]; then
    anfs_info "nothing to commit in $shown: what it wrote is committed already"
    return 0
  fi
  if [[ -n "${ANFS_COMMIT_TRAILERS:-}" ]]; then
    local tr
    local -a parts=()
    IFS=';' read -ra parts <<< "$ANFS_COMMIT_TRAILERS"
    for tr in ${parts[@]+"${parts[@]}"}; do
      tr="${tr#"${tr%%[![:space:]]*}"}" tr="${tr%"${tr##*[![:space:]]}"}"
      [[ -z "$tr" ]] || trailers+=(--trailer "$tr")
    done
  fi
  if ! git -C "$top" add -A -- "${exist[@]}" </dev/null >/dev/null 2>&1; then
    _anfs_commit_refused "not committed in $shown: git add failed"
    return 1
  fi
  if ! git -C "$top" commit -q --only -m "$msg" ${trailers[@]+"${trailers[@]}"} -- "${exist[@]}" </dev/null >/dev/null 2>&1; then
    # what add staged is taken back, so the repository is as the command left it
    git -C "$top" reset -q -- "${exist[@]}" </dev/null >/dev/null 2>&1 || true
    _anfs_commit_refused "not committed in $shown: git commit failed (its hooks?)"
    return 1
  fi
  sha=$(git -C "$top" rev-parse --short HEAD 2>/dev/null) || sha=""
  anfs_info "committed ${sha:-it} in $shown"
}

_anfs_commit_refused() {
  anfs_warn "$1"
  anfs_next "commit it there yourself, once it can take it"
}

# The end of a command that declared --writes-source: commit what it wrote, per repository, or say
# where to. Returns 1 when --commit was given and a repository's commit was refused or failed.
# Usage: anfs_commit_end
anfs_commit_end() {
  [[ ${#_ANFS_WROTE[@]} -gt 0 ]] || return 0
  local p d top want=false rc=0 i msg
  local -a tops=() lists=() outside=()
  local -A seen=() at=()
  ! anfs_commit_wanted || want=true
  for p in "${_ANFS_WROTE[@]}"; do
    [[ -z "${seen[$p]:-}" ]] || continue
    seen[$p]=1
    d="$p"
    [[ -d "$d" ]] || d="${p%/*}"
    while [[ -n "$d" && ! -d "$d" ]]; do d="${d%/*}"; done
    top=$(git -C "${d:-/}" rev-parse --show-toplevel 2>/dev/null) || top=""
    if [[ -z "$top" ]]; then outside+=("$p"); continue; fi
    top=$(_anfs_commit_canon "$top") || continue
    if [[ "$p" == "$top" ]]; then p=.; else p="${p#"$top"/}"; fi
    if [[ -z "${at[$top]:-}" ]]; then
      at[$top]=${#tops[@]}
      tops+=("$top") lists+=("")
    fi
    i=${at[$top]}
    lists[i]+="$p"$'\n'
  done
  if $want && [[ ${#outside[@]} -gt 0 ]]; then
    anfs_info "not committed: $(_anfs_commit_show "${outside[0]}") is in no git repository"
  fi
  _anfs_commit_msg
  msg="$REPLY"
  for i in "${!tops[@]}"; do
    local -a rels=()
    mapfile -t rels < <(printf '%s' "${lists[i]}")
    if ! $want; then
      anfs_next "commit it in $(_anfs_commit_show "${tops[i]}") (--commit does it)"
      continue
    fi
    _anfs_commit_repo "${tops[i]}" "$msg" "${rels[@]}" || rc=1
  done
  _ANFS_WROTE=()
  # ANFS_COMMIT=auto asked, not the person: a refusal is its warning, the command's work stands
  if (( rc )) && ! ${CLI_OPT[commit]:-false}; then rc=0; fi
  return "$rc"
}
