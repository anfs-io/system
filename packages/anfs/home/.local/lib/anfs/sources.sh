#!/usr/bin/env bash
# gitsrc — git source repositories: two source lists, one directory per source, and the
# `src add|remove|list|ssh|update` command. anfs owns the sources (`anfs src`, configured by
# anfs_gitsrc_env at the bottom); every anfs tool reads its own top-level directory of each.
#
# Like everything in lib/anfs/ (what every tool sources), it only defines functions, depends on no
# tool, and is safe under `set -euo pipefail`. It is written for the bash floor (5.2, see bash.sh).
# It is configured with variables:
#
#   GITSRC_TOOL           name used in messages and usage (ppm, pcm)
#   GITSRC_USER_LIST      your list, edited by `src add/remove/ssh`; highest priority
#   GITSRC_SYSTEM_LIST    the shipped list (linked by a package); never edited
#   GITSRC_REPOS_DIR      where git sources are cloned, one directory per alias
#   GITSRC_CACHE_DIR      holds updated/<alias>: epoch of each repo's last clone or pull
#   GITSRC_UPDATE_TTL     seconds before a repo is stale for gitsrc_update_stale (default 86400)
#   GITSRC_QUIET_SKIPPED  true: report repos skipped for local changes only via debug
#   GITSRC_LINK_LOCAL     true: a local-path source is used where it is (gitsrc_dir returns the
#                         path); false: it lives at $GITSRC_REPOS_DIR/<alias> like a clone, and
#                         `src update` links it there when nothing is in the way (anfs)
#   GITSRC_DIRS           top-level directories `src list` reports a source as providing
#
# Optional hooks a tool may define:
#   gitsrc_hook_user_list_file  echo the user list to write (ppm migrates a legacy name here)
#   gitsrc_hook_user_list_read  echo the user list to read, or nothing
#
# Source list format, one per line: <git-url-or-path> [alias]  (alias defaults to the directory git
# clone would make: anfs_repo_name)

# One clone at one path (repo.sh), from the directory this file really lives in: its link resolved,
# so a pull that brings repo.sh works before core/anfs is installed again
_gitsrc_self="${BASH_SOURCE[0]}"
[[ "$_gitsrc_self" == */* ]] || _gitsrc_self="./$_gitsrc_self"
while [[ -L "$_gitsrc_self" ]]; do
  _gitsrc_link=$(readlink "$_gitsrc_self")
  [[ "$_gitsrc_link" == /* ]] || _gitsrc_link="${_gitsrc_self%/*}/$_gitsrc_link"
  _gitsrc_self="$_gitsrc_link"
done
# shellcheck source=/dev/null
source "${_gitsrc_self%/*}/repo.sh"
unset _gitsrc_self _gitsrc_link

# anfs_debug (log.sh) when the tool loaded it; else the tool's own debug, if it has one
gitsrc_debug() {
  if declare -F anfs_debug >/dev/null; then anfs_debug "$@"
  elif declare -F debug >/dev/null; then debug "$@"
  fi
  return 0
}

# The user list `src` writes to
gitsrc_user_list_file() {
  if declare -F gitsrc_hook_user_list_file >/dev/null; then
    gitsrc_hook_user_list_file
  else
    echo "$GITSRC_USER_LIST"
  fi
}

# The user list to read from, or nothing when there is none
gitsrc_user_list_read() {
  if declare -F gitsrc_hook_user_list_read >/dev/null; then
    gitsrc_hook_user_list_read
  elif [[ -f "$GITSRC_USER_LIST" ]]; then
    echo "$GITSRC_USER_LIST"
  fi
}

# True for a git URL, false for a local path
gitsrc_is_git_url() {
  [[ "$1" == git@* || "$1" == *://* ]]
}

# Parse one list line into GITSRC_LINE_URL and GITSRC_LINE_NAME; false for blanks and comments
gitsrc_parse_line() {
  GITSRC_LINE_URL="" GITSRC_LINE_NAME=""
  [[ -z "$1" || "$1" =~ ^[[:space:]]*# ]] && return 1
  read -r GITSRC_LINE_URL GITSRC_LINE_NAME _ <<< "$1"
  [[ -n "$GITSRC_LINE_URL" ]] || return 1
  if [[ -z "$GITSRC_LINE_NAME" ]]; then
    anfs_repo_name_reply "$GITSRC_LINE_URL"
    GITSRC_LINE_NAME="$REPLY"
  fi
  # A URL that names no directory (and no alias given) is no source
  [[ -n "$GITSRC_LINE_NAME" ]]
}

# Read both lists into GITSRC_URLS and GITSRC_NAMES (array order is priority order). User entries
# come first; an alias declared in both lists is taken from the user list.
gitsrc_collect() {
  GITSRC_URLS=()
  GITSRC_NAMES=()

  local seen=" " file line
  for file in "$(gitsrc_user_list_read)" "$GITSRC_SYSTEM_LIST"; do
    [[ -n "$file" && -f "$file" ]] || continue
    while IFS= read -r line || [ -n "$line" ]; do
      gitsrc_parse_line "$line" || continue

      # Dedup by alias; the first occurrence (user list) wins
      [[ "$seen" == *" $GITSRC_LINE_NAME "* ]] && continue
      seen="$seen$GITSRC_LINE_NAME "

      GITSRC_URLS+=("$GITSRC_LINE_URL")
      GITSRC_NAMES+=("$GITSRC_LINE_NAME")
      gitsrc_debug "Source: $GITSRC_LINE_URL -> $GITSRC_LINE_NAME"
    done < "$file"
  done
}

# Position of an alias in the collected sources (lower is higher priority); 9999 if absent
gitsrc_index() {
  local i
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$1" ]] && { echo "$i"; return; }
  done
  echo 9999
}

# Directory holding source $1: the clone under GITSRC_REPOS_DIR, or with GITSRC_LINK_LOCAL the
# local path itself. Uses the collected sources; an unknown alias maps to GITSRC_REPOS_DIR.
gitsrc_dir() {
  gitsrc_dir_reply "$1"
  echo "$REPLY"
}

# gitsrc_dir into REPLY, in this shell (a loop over every source forks nothing)
gitsrc_dir_reply() {
  local i url
  REPLY="$GITSRC_REPOS_DIR/$1"
  [[ "${GITSRC_LINK_LOCAL:-false}" == true ]] || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$1" ]] || continue
    url="${GITSRC_URLS[$i]}"
    gitsrc_is_git_url "$url" && return 0
    [[ "$url" != "~"* ]] || url="$HOME${url:1}"
    REPLY="$url"
    return 0
  done
  return 0
}

# State of source $1 (collected)
gitsrc_status() {
  gitsrc_dir_reply "$1"
  anfs_repo_status "$REPLY"
}

# --- src list ----------------------------------------------------------------------------------

# The GITSRC_DIRS a source has, space-separated
gitsrc_provides() {
  local dir tld out=""
  dir=$(gitsrc_dir "$1")
  for tld in ${GITSRC_DIRS:-}; do
    [[ -d "$dir/$tld" ]] && out="$out $tld"
  done
  echo "${out# }"
}

# When source <alias> (at <dir>) last fetched, as an epoch in REPLY (empty: never known): git's
# FETCH_HEAD (a fetch or a pull, anfs's or by hand), or the last clone or pull `src update`
# recorded, whichever is later (a fresh clone writes no FETCH_HEAD)
gitsrc_fetched_reply() {
  local mark="" f
  f=$(gitsrc_updated_file "$1")
  [[ ! -f "$f" ]] || read -r mark < "$f" || true
  [[ "$mark" =~ ^[0-9]+$ ]] || mark=""
  anfs_repo_fetched "$2"
  [[ -z "$mark" ]] || [[ -n "$REPLY" && "$REPLY" -ge "$mark" ]] || REPLY="$mark"
}

# An epoch as ISO 8601 UTC, into REPLY (empty stays empty)
_gitsrc_iso() {
  if [[ -n "$1" ]]; then TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"; else REPLY=""; fi
}

# One source's facts for list and show, into GITSRC_S_*: its directory (PATH), what it pulls from
# (URL: the clone's origin when cloned, since `src ssh` switches it and the list's URL is only used
# for the first clone; the link's target when linked, as it is never pulled; else the list's),
# LINK (the link's target; empty: not a link), STATE (anfs_repo_status's word) and repo.sh's
# ANFS_REPO_* for a clone (anfs_repo_state), FETCHED (epoch) and FETCHED_AGO (from <now>)
gitsrc_facts() {
  local name="$1" listurl="$2" now="$3"
  gitsrc_dir_reply "$name"
  GITSRC_S_PATH="$REPLY" GITSRC_S_URL="$listurl" GITSRC_S_LINK="" GITSRC_S_FETCHED="" GITSRC_S_FETCHED_AGO=""
  [[ ! -L "$GITSRC_S_PATH" ]] || GITSRC_S_LINK=$(readlink "$GITSRC_S_PATH")
  if anfs_repo_state "$GITSRC_S_PATH"; then
    GITSRC_S_STATE="$ANFS_REPO_STATE"
    if [[ -n "$GITSRC_S_LINK" ]]; then
      GITSRC_S_URL="$GITSRC_S_LINK"   # a linked source is where it is: nothing pulls it (gitsrc_update)
    else
      GITSRC_S_URL=$(git -C "$GITSRC_S_PATH" remote get-url origin 2>/dev/null) || GITSRC_S_URL="$listurl"
    fi
    gitsrc_fetched_reply "$name" "$GITSRC_S_PATH"
    GITSRC_S_FETCHED="$REPLY"
    [[ -z "$REPLY" ]] || { anfs_ago "$REPLY" "$now"; GITSRC_S_FETCHED_AGO="$REPLY"; }
  else
    [[ -z "$GITSRC_S_LINK" ]] || GITSRC_S_URL="$GITSRC_S_LINK"
    if [[ -d "$GITSRC_S_PATH" ]]; then GITSRC_S_STATE=local; else GITSRC_S_STATE=missing; fi
  fi
}

# One row per entry of a list file (the columns of GITSRC_LIST_TABLE)
gitsrc_list_file() {
  local file="$1" list="$2" line now
  [[ -n "$file" && -f "$file" ]] || return 0
  printf -v now '%(%s)T' -1
  while IFS= read -r line || [[ -n "$line" ]]; do
    gitsrc_parse_line "$line" || continue
    gitsrc_facts "$GITSRC_LINE_NAME" "$GITSRC_LINE_URL" "$now"
    _gitsrc_iso "$GITSRC_S_FETCHED"
    anfs_row "$GITSRC_LINE_NAME" "$GITSRC_S_STATE" "$ANFS_REPO_BRANCH" "$ANFS_REPO_AHEAD" "$ANFS_REPO_BEHIND" \
      "$GITSRC_S_FETCHED_AGO" "$GITSRC_S_URL" "$list" "$(gitsrc_provides "$GITSRC_LINE_NAME")" \
      "$ANFS_REPO_UPSTREAM" "$REPLY" "$GITSRC_S_PATH"
  done < "$file"
}

# `src list`: the sources in priority order, yours first (lib/anfs/table.sh; --json has provides
# as a list), in these columns: the command that runs it declares them (cli_cmd --table). The
# terminal's columns are where each stands (they fit 80 columns); the long ones (url, provides,
# path) are --json, --columns and `src show`'s.
# shellcheck disable=SC2034 # the command's declaration
GITSRC_LIST_TABLE="SOURCE:source STATUS:status BRANCH:branch AHEAD:ahead# BEHIND:behind# FETCHED:fetched_ago \
:url :list :provides[] :upstream :fetched :path"
gitsrc_list() {
  local user_file
  user_file=$(gitsrc_user_list_read)
  if [[ -z "$user_file" && ! -f "$GITSRC_SYSTEM_LIST" ]]; then
    if anfs_json_on; then echo '[]'; else echo "No sources configured"; fi
    return 0
  fi
  gitsrc_collect
  {
    gitsrc_list_file "$user_file" user
    gitsrc_list_file "$GITSRC_SYSTEM_LIST" system
  } | anfs_table
}

# `src list --fetch`, `src show --fetch`: fetch every clone (linked ones too: a fetch moves only
# the remote-tracking refs, never the branch or the working tree), or the named aliases, or those
# matching the globs given with --match, all at once; a local directory and a missing source are
# skipped. Each failure is a warning (`<alias>: fetch failed: <git's line>`); false when one
# failed. Nothing is pulled: that is `src update`.
gitsrc_fetch() {
  local match=false i name dir n=0 failed=false g ok tmp
  [[ "${1:-}" != --match ]] || { match=true; shift; }
  local -a names=() pids=() errs=()
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    if [[ $# -gt 0 ]]; then
      ok=false
      for g in "$@"; do
        if $match; then
          # shellcheck disable=SC2053 # a glob
          [[ "${name,,}" != ${g,,} ]] || { ok=true; break; }
        else
          [[ "$name" != "$g" ]] || { ok=true; break; }
        fi
      done
      $ok || continue
    fi
    gitsrc_dir_reply "$name"
    dir="$REPLY"
    [[ -d "$dir/.git" || -f "$dir/.git" ]] || continue
    [[ -n "${tmp:-}" ]] || tmp=$(mktemp -d)
    names+=("$name") errs+=("$tmp/$n")
    ( if anfs_repo_fetch "$dir"; then : > "${errs[$n]}"; else printf '%s\n' "$REPLY" > "${errs[$n]}"; fi ) &
    pids+=("$!")
    n=$(( n + 1 ))
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || true
    if [[ -s "${errs[$i]}" ]]; then
      failed=true
      _gitsrc_warn "${names[$i]}: fetch failed: $(< "${errs[$i]}")"
    fi
  done
  [[ -z "${tmp:-}" ]] || rm -rf -- "$tmp"
  ! $failed
}

# A warning: anfs_warn when the tool loaded log.sh, else on stderr
_gitsrc_warn() {
  if declare -F anfs_warn >/dev/null; then anfs_warn "$*"; else echo "${GITSRC_TOOL:-anfs}: warning: $*" >&2; fi
}

# An error, the command going on (the caller returns): `<tool>: <msg>` on stderr, logged with log.sh
_gitsrc_err() {
  if declare -F _anfs_say >/dev/null; then _anfs_say error "$*"; _anfs_log error "$*"
  else echo "${GITSRC_TOOL:-anfs}: $*" >&2; fi
}

# An error, then exit <code>: anfs_fail when the tool loaded log.sh, else `<tool>: <msg>` on stderr
_gitsrc_fail() {
  local code="$1"
  shift
  if declare -F anfs_fail >/dev/null; then anfs_fail "$code" "$*"; fi
  echo "${GITSRC_TOOL:-anfs}: $*" >&2
  exit "$code"
}

# --- src show ----------------------------------------------------------------------------------

# How many definitions of each kind a source holds, by the file each holds (what its tool reads;
# spaces at any depth). Counted only for the kinds it provides.
# shellcheck disable=SC2034 # the command's declaration
GITSRC_SHOW_DETAIL="source:Name status branch ahead# behind# fetched_ago:- url:URL list provides[] upstream \
fetched path linked?:- link:Links_to changed#:- untracked#:- \
commit{}:Last_commit commit.sha:SHA commit.subject commit.date \
counts{}:Resources counts.packages# counts.containers# counts.machines# counts.images# counts.skills# \
counts.spaces# counts.stacks#"

# The definitions under <dir> whose directory holds <marker>, one level down; into REPLY
_gitsrc_count() {
  local -a m=()
  shopt -s nullglob
  m=("$1"/*/"$2")
  shopt -u nullglob
  REPLY=${#m[@]}
}

# True when list <file> names source <alias>
_gitsrc_in_list() {
  local line
  [[ -n "$1" && -f "$1" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    gitsrc_parse_line "$line" || continue
    [[ "$GITSRC_LINE_NAME" != "$2" ]] || return 0
  done < "$1"
  return 1
}

# `src show <alias>`: one source, everything about it (detail.sh; GITSRC_SHOW_DETAIL). 69 when
# it is in neither list.
gitsrc_show() {
  local name="$1" i url="" list="" now note="" k
  gitsrc_collect
  i=$(gitsrc_index "$name")
  if [[ "$i" == 9999 ]]; then
    if declare -F anfs_fail >/dev/null; then anfs_fail 69 "no source '$name' (anfs src list)"; fi
    echo "${GITSRC_TOOL:-anfs}: no source '$name'" >&2
    return 69
  fi
  url="${GITSRC_URLS[$i]}"
  list=system
  ! _gitsrc_in_list "$(gitsrc_user_list_read)" "$name" || list=user
  printf -v now '%(%s)T' -1
  gitsrc_facts "$name" "$url" "$now"

  anfs_field source "$name"
  if [[ "$GITSRC_S_STATE" == dirty* ]]; then
    note="$ANFS_REPO_CHANGED changed, $ANFS_REPO_UNTRACKED untracked"
  fi
  anfs_field status "$GITSRC_S_STATE" "$note"
  anfs_field list "$list"
  anfs_field url "$GITSRC_S_URL"
  anfs_field path "$GITSRC_S_PATH"
  if [[ -n "$GITSRC_S_LINK" ]]; then
    anfs_field linked true
    anfs_field link "$GITSRC_S_LINK"
  else
    anfs_field linked false
  fi
  if [[ "$GITSRC_S_STATE" != local && "$GITSRC_S_STATE" != missing ]]; then
    local shown="(detached)"
    [[ -z "$ANFS_REPO_BRANCH" ]] || shown="$ANFS_REPO_BRANCH"
    anfs_field --text "$shown" branch "$ANFS_REPO_BRANCH"
    shown=none
    [[ -z "$ANFS_REPO_UPSTREAM" ]] || shown="$ANFS_REPO_UPSTREAM"
    anfs_field --text "$shown" upstream "$ANFS_REPO_UPSTREAM"
    anfs_field ahead "$ANFS_REPO_AHEAD"
    anfs_field behind "$ANFS_REPO_BEHIND"
    _gitsrc_iso "$GITSRC_S_FETCHED"
    anfs_field --text "${REPLY:-never}" fetched "$REPLY" "$GITSRC_S_FETCHED_AGO"
    anfs_field fetched_ago "$GITSRC_S_FETCHED_AGO"
    anfs_field changed "$ANFS_REPO_CHANGED"
    anfs_field untracked "$ANFS_REPO_UNTRACKED"
    anfs_repo_last_commit "$GITSRC_S_PATH"
    if [[ -n "$ANFS_REPO_SHA" ]]; then
      anfs_group commit
      anfs_field sha "$ANFS_REPO_SHA"
      anfs_field subject "$ANFS_REPO_SUBJECT"
      anfs_field date "$ANFS_REPO_DATE"
      anfs_group_end
    fi
  fi
  # shellcheck disable=SC2046 # words
  anfs_items provides $(gitsrc_provides "$name")
  if [[ -d "$GITSRC_S_PATH" ]]; then
    local d="$GITSRC_S_PATH" any=false n
    for k in packages containers machines images skills spaces stacks; do
      case "$k" in
        packages) [[ -d "$d/packages" ]] || continue; _gitsrc_count "$d/packages" package.yml ;;
        containers) [[ -d "$d/containers" ]] || continue; _gitsrc_count "$d/containers" compose.yml ;;
        machines) [[ -d "$d/machines" ]] || continue; _gitsrc_count "$d/machines" machine.yml ;;
        images) [[ -d "$d/machines/images" ]] || continue; _gitsrc_count "$d/machines/images" image.yml ;;
        skills) [[ -d "$d/skills" ]] || continue; _gitsrc_count "$d/skills" SKILL.md ;;
        spaces) [[ -d "$d/spaces" ]] || continue; REPLY=$(find "$d/spaces" -name space.yml -type f 2>/dev/null | wc -l); REPLY="${REPLY//[[:space:]]/}" ;;
        stacks) [[ -d "$d/stacks" ]] || continue; _gitsrc_count "$d/stacks" stack.yml ;;
      esac
      n="$REPLY"
      $any || { anfs_group counts; any=true; }
      anfs_field "$k" "$n"
    done
    ! $any || anfs_group_end
  fi
  anfs_detail
}

# --- src add / remove --------------------------------------------------------------------------

gitsrc_add() {
  local top=false
  [[ "${1:-}" == "--top" ]] && { top=true; shift; }

  [[ $# -gt 0 ]] || _gitsrc_fail 64 "src add needs a git URL or a directory (usage: $GITSRC_TOOL src add [--top] <url> [alias])"

  local url="$1" user_file path
  # A local path: it must be a directory, and is listed whole (a relative one means nothing to the
  # next command, run from elsewhere); `~` stays as written
  if ! gitsrc_is_git_url "$url"; then
    path="$url"
    [[ "$path" != "~"* ]] || path="$HOME${path:1}"
    [[ -d "$path" ]] || _gitsrc_fail 1 "$url is neither a git URL nor a directory"
    [[ "$url" == /* || "$url" == "~"* ]] || url=$(cd -- "$url" && pwd)
    url="${url%/}"
    [[ -n "$url" ]] || url=/
  fi
  user_file=$(gitsrc_user_list_file)
  mkdir -p "$(dirname "$user_file")"
  touch "$user_file"

  local alias="${2:-$(anfs_repo_name "$url")}"
  [[ -n "$alias" ]] || _gitsrc_fail 64 "$url names no directory: give the source an alias"
  local entry="$url  $alias"
  # local is every tool's own config directory, the implicit source (pcm, pmm, psm)
  [[ "$alias" != local ]] || _gitsrc_fail 64 "'local' is reserved (each tool's own config directory): give the source another alias"

  # Already listed (match the first column)
  if awk '{print $1}' "$user_file" 2>/dev/null | grep -qxF "$url"; then
    echo "Source already exists: $url"
    _gitsrc_add_link "$url"
    return
  fi

  if $top; then
    local tmp
    tmp=$(mktemp)
    echo "$entry" > "$tmp"
    cat "$user_file" >> "$tmp"
    mv "$tmp" "$user_file"
  else
    echo "$entry" >> "$user_file"
  fi
  echo "Added source: $url ($alias)"
  _gitsrc_add_link "$url" "$alias"
}

# A local path is linked as soon as it is added (gitsrc_link_local), not at the next `src update`:
# every reader finds it at once. <alias> defaults to the one the user list gives <url>. False
# when the link could not be made (something in the way); the source stays listed.
_gitsrc_add_link() {
  local url="$1" alias="${2:-}" line
  gitsrc_is_git_url "$url" && return 0
  if [[ -z "$alias" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      gitsrc_parse_line "$line" || continue
      [[ "$GITSRC_LINE_URL" == "$url" ]] || continue
      alias="${GITSRC_LINE_NAME:-$(anfs_repo_name "$url")}"
      break
    done < "$(gitsrc_user_list_file)"
  fi
  [[ -n "$alias" ]] || return 0
  gitsrc_link_local "$url" "$alias"
}

# Remove an entry from the user list by URL (first column) or alias (last column)
gitsrc_remove() {
  [[ $# -gt 0 ]] || _gitsrc_fail 64 "src remove needs a URL or an alias (usage: $GITSRC_TOOL src remove <url-or-alias>)"

  local target="$1" user_file tmp
  user_file=$(gitsrc_user_list_file)

  # awk rather than sed: URLs contain the usual sed delimiters
  if [[ -f "$user_file" ]] &&
     awk -v t="$target" '$1 == t || $NF == t { found=1 } END { exit !found }' "$user_file" 2>/dev/null; then
    tmp=$(awk -v t="$target" '$1 != t && $NF != t' "$user_file")
    if [[ -n "$tmp" ]]; then
      printf '%s\n' "$tmp" > "$user_file"
    else
      : > "$user_file"
    fi
    echo "Removed source: $target"
  else
    echo "Source not found in user list: $target ($(basename "$GITSRC_SYSTEM_LIST") is $GITSRC_TOOL-managed)"
    return 1
  fi
}

# --- your own repo ------------------------------------------------------------------------------
#
# Your customization repo is a source whose anfs package ships user.list: once that package is
# installed, ~/.config/anfs/user.list is a link into it, and the repo is listed there under the
# alias its own list gives it (`git@github.com:you/anfs  you`). Before it lists itself, or when it
# does not, it is `user` (GITSRC_OWN_FALLBACK).

GITSRC_OWN_FALLBACK=user
GITSRC_OWN_LIST=packages/anfs/home/.config/anfs/user.list

# A git URL in one form for comparing: host/path, without a scheme, user, port, .git or a trailing
# slash, the host in lower case and a GitHub path too (git@github.com:O/r.git, ssh://git@github.com/o/r and https://github.com/o/r
# are all github.com/o/r). Into REPLY.
gitsrc_url_norm() {
  local u="${1%/}"
  u="${u%.git}"
  case "$u" in
    *://*) u="${u#*://}"; u="${u#*@}"
           if [[ "$u" =~ ^([^/:]+):[0-9]+(/.*)$ ]]; then u="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"; fi ;;
    *@*:*) u="${u#*@}"; u="${u%%:*}/${u#*:}" ;;
  esac
  # the host is case-blind; so is a GitHub path
  local h="${u%%/*}"
  h="${h,,}"
  if [[ "$h" == github.com ]]; then REPLY="${u,,}"; else REPLY="$h${u#"${u%%/*}"}"; fi
}

# The alias <dir>'s own user.list gives the repo: the entry whose URL is <url> or the clone's
# origin (gitsrc_url_norm), or whose path is <dir>. Into REPLY; false when it names none (or the
# repo ships no user.list).
gitsrc_own_alias() {
  local dir="$1" url="${2:-}" list want=" " origin cdir u line p
  list="$dir/$GITSRC_OWN_LIST"
  REPLY=""
  [[ -f "$list" ]] || return 1
  cdir=$(cd -P -- "$dir" 2>/dev/null && pwd -P) || return 1
  if [[ -n "$url" ]] && gitsrc_is_git_url "$url"; then gitsrc_url_norm "$url"; want+="$REPLY "; fi
  origin=$(git -C "$dir" remote get-url origin 2>/dev/null) || origin=""
  if [[ -n "$origin" ]]; then gitsrc_url_norm "$origin"; want+="$REPLY "; fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    gitsrc_parse_line "$line" || continue
    u="$GITSRC_LINE_URL"
    if gitsrc_is_git_url "$u"; then
      gitsrc_url_norm "$u"
      [[ "$want" == *" $REPLY "* ]] || continue
    else
      [[ "$u" != "~"* ]] || u="$HOME${u:1}"
      p=$(cd -P -- "$u" 2>/dev/null && pwd -P) || continue
      [[ "$p" == "$cdir" ]] || continue
    fi
    REPLY="$GITSRC_LINE_NAME"
    return 0
  done < "$list"
  REPLY=""
  return 1
}

# Add your own repo (<url>: a git URL or a local path) at the top of your list, under the alias its
# own user.list gives it, and clone or link it there. A git URL is cloned as `user` first (its list
# is in the clone), then moved to its own alias. No such alias: `user`, with a warning. Messages on
# stderr; the alias on stdout. What install.sh --repo and anfs onboard run.
gitsrc_add_own() {
  local url="$1" fb="$GITSRC_OWN_FALLBACK" alias dir to
  if [[ "$url" == "~"* ]]; then url="$HOME${url:1}"; fi
  if ! gitsrc_is_git_url "$url"; then
    [[ -d "$url" ]] || { _gitsrc_err "$url is neither a git URL nor a directory"; return 1; }
    alias="$fb"
    if gitsrc_own_alias "$url" "$url"; then alias="$REPLY"; else _gitsrc_own_warn "$url" "$fb"; fi
    gitsrc_add --top "$url" "$alias" >&2
    gitsrc_update "$alias" >&2 || return 1
    echo "$alias"
    return 0
  fi
  gitsrc_add --top "$url" "$fb" >&2
  gitsrc_update "$fb" >&2 || return 1
  dir="$GITSRC_REPOS_DIR/$fb"
  if ! gitsrc_own_alias "$dir" "$url"; then
    _gitsrc_own_warn "$url" "$fb"
    echo "$fb"
    return 0
  fi
  alias="$REPLY"
  [[ "$alias" != "$fb" ]] || { echo "$fb"; return 0; }
  to="$GITSRC_REPOS_DIR/$alias"
  if [[ -e "$to" || -L "$to" ]]; then
    local o=""
    o=$(git -C "$to" remote get-url origin 2>/dev/null) || o=""
    gitsrc_url_norm "$o"; o="$REPLY"
    gitsrc_url_norm "$url"
    if [[ -z "$o" || "$o" != "$REPLY" ]]; then
      _gitsrc_warn "$(anfs_display "$to" 2>/dev/null || echo "$to") is not a clone of $url; keeping the source as '$fb'" >&2
      echo "$fb"
      return 0
    fi
    rm -rf -- "$dir"   # the clone just made; the one at its own alias is the same repo
  else
    mv -- "$dir" "$to"
    [[ ! -f "$GITSRC_CACHE_DIR/updated/$fb" ]] || mv -f -- "$GITSRC_CACHE_DIR/updated/$fb" "$GITSRC_CACHE_DIR/updated/$alias"
  fi
  gitsrc_remove "$fb" >/dev/null
  gitsrc_add --top "$url" "$alias" >&2
  echo "$alias"
}

_gitsrc_own_warn() {
  _gitsrc_warn "$1's anfs package lists no source for the repo itself ($GITSRC_OWN_LIST); it is the '$2' source, and once that list is linked nothing lists it: add a line '<its url>  <alias>' to it" >&2
}

# The alias of your own repo (the source whose user.list ~/.config/anfs/user.list links to; else
# `user` when that is listed), into REPLY; false when there is none. Call gitsrc_collect first.
gitsrc_own_repo() {
  local f t i d
  REPLY=""
  f=$(gitsrc_user_list_file 2>/dev/null) || f=""
  if [[ -n "$f" && -L "$f" ]]; then
    t=$(cd -P -- "$(dirname "$f")" 2>/dev/null && cd -P -- "$(dirname "$(readlink "$f")")" 2>/dev/null && pwd -P) || t=""
    for i in "${!GITSRC_NAMES[@]}"; do
      gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
      d=$(cd -P -- "$REPLY" 2>/dev/null && pwd -P) || continue
      if [[ -n "$t" && "$t" == "$d/${GITSRC_OWN_LIST%/*}" ]]; then REPLY="${GITSRC_NAMES[$i]}"; return 0; fi
    done
  fi
  REPLY=""
  [[ "$(gitsrc_index "$GITSRC_OWN_FALLBACK")" != 9999 ]] || return 1
  REPLY="$GITSRC_OWN_FALLBACK"
}

# --- src ssh -----------------------------------------------------------------------------------

# Rewrite a GitHub HTTPS entry to SSH in one list file; false if the file doesn't list the URL
gitsrc_ssh_rewrite_in_file() {
  local file="$1" url="$2" tmp
  [[ -f "$file" ]] || return 1
  awk -v u="$url" '$1 == u { f=1 } END { exit !f }' "$file" || return 1
  tmp=$(awk -v old="$url" -v new="$(anfs_repo_ssh_url "$url")" \
    '$1 == old { sub(/^[^[:space:]]+/, new) } { print }' "$file")
  printf '%s\n' "$tmp" > "$file"
}

# Switch GitHub HTTPS entries of the user list and the origin remotes of cloned sources to SSH.
# The system list is never edited: its URL is only used for a source's first clone, and a clone's
# origin is what it pulls from (src list shows it).
gitsrc_ssh() {
  local filter="${1:-}" user_file
  user_file=$(gitsrc_user_list_file)

  local writable=("$user_file")

  gitsrc_collect

  local i name url repo_dir remote changed noted found=false f sys
  local sys_name
  sys_name=$(basename "$GITSRC_SYSTEM_LIST")
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    [[ -z "$filter" || "$name" == "$filter" ]] || continue
    found=true
    changed=false
    noted=false
    sys=false
    url="${GITSRC_URLS[$i]}"
    repo_dir=$(gitsrc_dir "$name")

    if [[ "$url" == https://github.com/* ]]; then
      # Rewrite the entry in the first writable list that has it
      for f in "${writable[@]}"; do
        if gitsrc_ssh_rewrite_in_file "$f" "$url"; then
          echo "$name: $(basename "$f") -> $(anfs_repo_ssh_url "$url")"
          changed=true
          break
        fi
      done
      # An https entry that only lives in the system list, which is not edited
      if ! $changed && [[ -f "$GITSRC_SYSTEM_LIST" ]] &&
         awk -v u="$url" '$1 == u { f=1 } END { exit !f }' "$GITSRC_SYSTEM_LIST"; then
        sys=true
      fi
    fi

    # A linked source is someone's checkout elsewhere (a local path, install.sh --sources): its
    # origin is theirs
    if [[ -L "$repo_dir" ]]; then
      $changed || echo "$name: a link to $(readlink "$repo_dir"), not a clone: its origin is left alone"
      continue
    fi

    if remote=$(anfs_repo_ssh "$repo_dir"); then
      echo "$name: origin -> $remote$($sys && echo "; $sys_name's https URL is only used for the first clone")"
      changed=true
    elif $sys; then
      echo "$name: https in $sys_name, only used for the first clone"
      noted=true
    fi

    { $changed || $noted; } || echo "$name: already SSH"
  done

  $found || { echo "Source not found: $filter"; return 1; }
}

# --- src update --------------------------------------------------------------------------------
# $GITSRC_CACHE_DIR/updated/<alias> holds the epoch of a repo's last clone or pull. Tracking each
# repo separately means one repo skipped for local changes stays stale on its own.

gitsrc_updated_file() {
  echo "$GITSRC_CACHE_DIR/updated/$1"
}

gitsrc_mark_updated() {
  mkdir -p "$GITSRC_CACHE_DIR/updated"
  date +%s > "$(gitsrc_updated_file "$1")"
  rm -f "$(gitsrc_updated_file "$1").failed"
}

# A failed clone or pull is recorded too, so an unreachable source is retried once per
# GITSRC_UPDATE_TTL by the automatic updates instead of by every command. `src update` always tries.
gitsrc_mark_failed() {
  mkdir -p "$GITSRC_CACHE_DIR/updated"
  date +%s > "$(gitsrc_updated_file "$1").failed"
}

# True when <file> holds a timestamp older than GITSRC_UPDATE_TTL seconds, or is missing
_gitsrc_older_than_ttl() {
  local last
  [[ -f "$1" ]] || return 0
  last=$(cat "$1" 2>/dev/null)
  [[ "$last" =~ ^[0-9]+$ ]] || return 0
  (( $(date +%s) - last > ${GITSRC_UPDATE_TTL:-86400} ))
}

# True when a repo was neither updated nor attempted-and-failed within GITSRC_UPDATE_TTL seconds
gitsrc_stale() {
  local file
  file=$(gitsrc_updated_file "$1")
  _gitsrc_older_than_ttl "$file" && _gitsrc_older_than_ttl "$file.failed"
}

# `src update [--auto] [alias...]`: clone missing and pull existing git sources, all of them or the
# named aliases. Local paths are never cloned or pulled, and neither is a source whose directory
# is a link, whatever its line says (`install.sh --sources`, or a local --repo whose own user.list
# names it by URL): it is a checkout elsewhere, someone's working copy (gitsrc_linked). Sources with uncommitted changes are
# skipped and stay stale. False if any was skipped or failed. Each source whose HEAD moved (a
# clone, a pull that brought commits) is a source.updated event in the host scope (subject the
# alias; from, to: the commits), when the tool has events.sh (anfs does): anfs report wait reads a
# fix's state again on it.
# --auto: skipped sources are reported in one line (via debug with GITSRC_QUIET_SKIPPED=true).
gitsrc_update() {
  local auto=false
  [[ "${1:-}" == "--auto" ]] && { auto=true; shift; }
  local wanted=" $* " all_updated=true i repo_url repo_name dir skipped=() failed=() kept=()

  gitsrc_collect

  for i in "${!GITSRC_URLS[@]}"; do
    repo_url="${GITSRC_URLS[$i]}"
    repo_name="${GITSRC_NAMES[$i]}"
    dir="$GITSRC_REPOS_DIR/$repo_name"

    [[ $# -eq 0 || "$wanted" == *" $repo_name "* ]] || continue
    if ! gitsrc_is_git_url "$repo_url"; then
      gitsrc_link_local "$repo_url" "$repo_name" || all_updated=false
      continue
    fi

    if gitsrc_linked "$repo_name"; then
      $auto || echo "Not pulling $repo_name: a link to $(readlink "$dir") (a local checkout)"
      continue
    fi

    if [[ ! -d "$dir" ]]; then
      echo "Cloning: $repo_url"
      if anfs_repo_clone "$repo_url" "$dir"; then
        gitsrc_mark_updated "$repo_name"
        _gitsrc_moved "$repo_name" "" "$dir"
      else
        gitsrc_mark_failed "$repo_name"
        failed+=("$repo_name")
        all_updated=false
      fi
      continue
    fi

    if anfs_repo_dirty "$dir"; then
      if $auto; then
        skipped+=("$repo_name")
      else
        echo "Skipping $repo_name: has uncommitted changes. Please commit or stash them first."
      fi
      all_updated=false
      continue
    fi

    echo "Updating: $repo_name"
    local before rc=0
    before=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || before=""
    if $auto; then anfs_repo_update --ff-only "$dir" || rc=$?
    else anfs_repo_update "$dir" || rc=$?
    fi
    case $rc in
      0)
        gitsrc_mark_updated "$repo_name"
        _gitsrc_moved "$repo_name" "$before" "$dir"
        (( ANFS_REPO_REBASED == 0 )) ||
          echo "Rebased $repo_name: $(_gitsrc_commits "$ANFS_REPO_REBASED") of yours onto $ANFS_REPO_UPSTREAM (not pushed yet)"
        ;;
      3)
        gitsrc_mark_failed "$repo_name"
        kept+=("$repo_name")
        all_updated=false
        $auto || _gitsrc_kept "$repo_name" "$dir"
        ;;
      *)
        gitsrc_mark_failed "$repo_name"
        failed+=("$repo_name")
        all_updated=false
        ;;
    esac
  done

  if $auto && [[ ${#kept[@]} -gt 0 ]]; then
    local klist
    printf -v klist '%s, ' "${kept[@]}"
    echo "Not updated (commits of yours, and the upstream moved): ${klist%, } — $GITSRC_TOOL src update rebases them, or says why it cannot"
  fi

  if $auto && [[ ${#failed[@]} -gt 0 ]]; then
    local flist
    printf -v flist '%s, ' "${failed[@]}"
    echo "Not updated (unreachable): ${flist%, } — retried automatically after ${GITSRC_UPDATE_TTL:-86400}s, or now with: $GITSRC_TOOL src update"
  fi

  if [[ ${#skipped[@]} -gt 0 ]]; then
    local list
    printf -v list '%s, ' "${skipped[@]}"
    if [[ "${GITSRC_QUIET_SKIPPED:-false}" == true ]]; then
      gitsrc_debug "Not updated (uncommitted changes): ${list%, }"
    else
      echo "Not updated (uncommitted changes): ${list%, }"
    fi
  fi

  $auto || _gitsrc_unpushed "$@"
  $all_updated
}

# "1 commit", "3 commits"
_gitsrc_commits() {
  if (( $1 == 1 )); then echo "1 commit"; else echo "$1 commits"; fi
}

# What src update says when a source's commits and its upstream diverged and the commits do not
# rebase cleanly (anfs_repo_update's 3): the commits, that nothing changed, and how to keep them.
# Nothing in anfs resets a source: they stay where they are until the person decides.
_gitsrc_kept() {
  local name="$1" dir="$2" n tip line
  n=$(grep -c . <<< "$ANFS_REPO_UNPUSHED")
  tip="${ANFS_REPO_UNPUSHED%%$'\n'*}" tip="${tip%% *}"
  echo "Not updating $name: $(_gitsrc_commits "$n") here are not on $ANFS_REPO_UPSTREAM, which moved too, and they do not rebase cleanly onto it:"
  while IFS= read -r line; do echo "  $line"; done <<< "$ANFS_REPO_UNPUSHED"
  echo "Nothing was changed. Keep them before anything moves this branch:"
  echo "  rebase them by hand, then push: git -C $dir rebase $ANFS_REPO_UPSTREAM; $GITSRC_TOOL src push $name"
  echo "  or keep them on a branch: git -C $dir branch unpushed-$tip $tip"
}

# The last lines of src update: one per source (of those named; every one when none is) whose
# checkout has commits its upstream lacks ("core: 3 unpushed", as of the fetch the update just
# did), or whose branch tracks none; then how to push them. Linked checkouts too: nothing pulls
# them, but work in them is as easily lost.
_gitsrc_unpushed() {
  local wanted=" $* " i name dir names=()
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}" dir="$GITSRC_REPOS_DIR/${GITSRC_NAMES[$i]}"
    [[ $# -eq 0 || "$wanted" == *" $name "* ]] || continue
    anfs_repo_state "$dir" || continue
    if [[ -z "$ANFS_REPO_BRANCH" ]]; then continue
    elif [[ -z "$ANFS_REPO_UPSTREAM" ]]; then echo "$name: branch $ANFS_REPO_BRANCH tracks no upstream (unpushed)"
    elif [[ -n "$ANFS_REPO_AHEAD" ]] && (( ANFS_REPO_AHEAD > 0 )); then
      echo "$name: $ANFS_REPO_AHEAD unpushed"
      names+=("$name")
    fi
  done
  [[ ${#names[@]} -eq 0 ]] || echo "Push them: $GITSRC_TOOL src push ${names[*]}"
}

# source.updated for <alias> when its HEAD is not <before> any more (events.sh's anfs_publish, when
# the tool sourced it; never fails the update)
_gitsrc_moved() {
  declare -F anfs_publish >/dev/null || return 0
  local after
  after=$(git -C "$3" rev-parse -q --verify HEAD 2>/dev/null) || return 0
  [[ "$after" != "$2" ]] || return 0
  anfs_publish --host source.updated "$1" "from=$2" "to=$after"
}

# A local-path source lives where it is; without GITSRC_LINK_LOCAL it is linked into the repos
# dir so every reader finds every source at $GITSRC_REPOS_DIR/<alias>. Never pulled.
gitsrc_link_local() {
  local path="$1" name="$2" dir
  [[ "${GITSRC_LINK_LOCAL:-false}" == true ]] && return 0
  [[ "$path" == "~"* ]] && path="$HOME${path:1}"
  dir="$GITSRC_REPOS_DIR/$name"
  # The source may be the directory itself (a repo created in place, e.g. by anfs onboard)
  [[ "$path" == "$dir" ]] && return 0
  if [[ -L "$dir" ]]; then
    [[ "$(readlink "$dir")" == "$path" ]] && return 0
    rm -f "$dir"
  elif [[ -e "$dir" ]]; then
    echo "Skipping $name: $dir is in the way of the link to $path"
    return 1
  fi
  [[ -d "$path" ]] || { echo "Skipping $name: $path does not exist"; return 1; }
  mkdir -p "$GITSRC_REPOS_DIR"
  ln -s "$path" "$dir"
  echo "Linked: $path ($name)"
}

# True when source <alias>'s directory under GITSRC_REPOS_DIR is a link: a checkout that lives
# elsewhere, never cloned or pulled (gitsrc_update)
gitsrc_linked() {
  [[ -L "$GITSRC_REPOS_DIR/$1" ]]
}

# Update only the git sources that are stale; fresh ones aren't touched, nor linked ones
gitsrc_update_stale() {
  local stale=() i
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_is_git_url "${GITSRC_URLS[$i]}" || continue
    ! gitsrc_linked "${GITSRC_NAMES[$i]}" || continue
    if gitsrc_stale "${GITSRC_NAMES[$i]}"; then
      stale+=("${GITSRC_NAMES[$i]}")
    fi
  done

  [[ ${#stale[@]} -gt 0 ]] || return 0
  gitsrc_debug "Stale repos: ${stale[*]}"
  gitsrc_update --auto "${stale[@]}" || gitsrc_debug "Some repos were not updated; they stay stale"
}

# --- the src command ---------------------------------------------------------------------------

# --- anfs --------------------------------------------------------------------------------------

# Configure gitsrc for anfs's sources (paths.sh sets the ANFS_* paths and loads anfs.env)
anfs_gitsrc_env() {
  GITSRC_TOOL=anfs
  GITSRC_UPDATE_TTL="${ANFS_UPDATE_CACHE_DURATION:-86400}"
  GITSRC_QUIET_SKIPPED="${ANFS_QUIET_SKIPPED_REPOS:-false}"
  GITSRC_USER_LIST="$ANFS_USER_LIST"
  GITSRC_SYSTEM_LIST="$ANFS_SYSTEM_LIST"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_CACHE_DIR="$ANFS_CACHE_HOME"
  GITSRC_LINK_LOCAL=false
  local t
  GITSRC_DIRS=""
  for t in $ANFS_TOOLS; do GITSRC_DIRS="$GITSRC_DIRS $(anfs_tool_dir "$t")"; done
  # stacks/ and isos/ are anfs's own (lib/anfs/stacks.sh, lib/anfs/iso.sh), no tool's
  GITSRC_DIRS="${GITSRC_DIRS# } stacks isos"
}
