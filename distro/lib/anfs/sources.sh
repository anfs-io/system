#!/usr/bin/env bash
# gitsrc — git source repositories: two source lists, one directory per source, and the
# `src add|remove|set-url|list|ssh|update` command. anfs owns the sources (`anfs src`, configured by
# anfs_gitsrc_env at the bottom); every anfs tool reads its own top-level directory of each.
#
# Like everything in lib/anfs/ (what every tool sources), it only defines functions, depends on no
# tool, and is safe under `set -euo pipefail`. It is written for the bash floor (5.2, see bash.sh).
# It is configured with variables:
#
#   GITSRC_TOOL           name used in messages and usage (ppm, pcm)
#   GITSRC_USER_LIST      your list (user.yml), edited by `src add/remove/set-url/ssh`; highest priority
#   GITSRC_SYSTEM_LIST    the shipped list (system.yml, linked by a package); never edited
#   GITSRC_SYSTEM_LIST_FALLBACK  read when no system list is there (anfs: core's own copy in its
#                         clone, so a host whose link is not made yet still finds core and stack)
#   GITSRC_REPOS_DIR      where git sources are cloned, one directory per alias
#   GITSRC_CACHE_DIR      holds updated/<alias>: epoch of each repo's last clone or pull
#   GITSRC_UPDATE_TTL     seconds before a repo is stale for gitsrc_update_stale (default 86400)
#   GITSRC_QUIET_SKIPPED  true: report repos skipped for local changes only via debug
#   GITSRC_LINK_LOCAL     true: a local-path source is used where it is (gitsrc_dir returns the
#                         path); false: it lives at $GITSRC_REPOS_DIR/<alias> like a clone, and
#                         `src update` links it there when nothing is in the way (anfs)
#   GITSRC_DIRS           top-level directories `src list` reports a source as providing
#   GITSRC_STATE_DIR      where the last merged view is recorded (sources.view): set, with
#                         anfs_publish loaded, a source added, removed or changed since is an event
#                         (gitsrc_view_sync); anfs sets it, a tool that publishes nothing does not
#
# Optional hooks a tool may define:
#   gitsrc_hook_user_list_file  echo the user list to write (ppm migrates a legacy name here)
#   gitsrc_hook_user_list_read  echo the user list to read, or nothing
#
# Source list format, YAML, the shape of a space.yml's repos; the order is priority:
#
#   sources:
#     rjayroach: {url: git@github.com:rjayroach/anfs}
#     lgat:      {url: git@github.com:lgat-io/anfs, active: false}
#     mine:      {url: ~/dev/mine}
#     core:      {url: https://github.com/anfs-io/system, ref: v0.50.0}
#
# The key is the source's alias, url a git URL or a local path. An inactive source (active: false)
# is cloned and updated like the rest, but its resources are reachable only by their full name
# (lgat/solana), never by a bare one through priority, so its package layers are never installed
# on the host either (resolve.sh). A <name>.yml that is not there yet is read from the old <name>.list
# beside it (one "<git-url-or-path> [alias]" per line, every source active), so a host keeps
# working until its lists are converted; it is never written (gitsrc_list_writable).
#
# ref: (optional) is a tag or a branch the source follows (anfs-lje1i: a host on anfs's stable
# release, `ref: v0.50.0`): `src update` fetches the tags (pruning the ones the remote deleted) and
# checks a tag out detached at it, a branch tracking origin's. None: the clone's branch, as always
# (a clone left detached by a ref taken off goes back to its default branch). An entry of your
# list with a ref and no url is a ref for the system list's source of that alias, which keeps its
# place (`anfs src set-ref core v0.50.0` on a source only system.yml lists writes one).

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
  else
    _gitsrc_list_path "$GITSRC_USER_LIST"
    echo "$REPLY"
  fi
}

# The system list to read from, or nothing when there is none
gitsrc_system_list_read() {
  _gitsrc_list_path "$GITSRC_SYSTEM_LIST" "${GITSRC_SYSTEM_LIST_FALLBACK:-}"
  echo "$REPLY"
}

# The file list <file> is read from, into REPLY (empty: none): <file>, else for a .yml the old
# .list beside it, else <fallback>
_gitsrc_list_path() {
  REPLY=""
  [[ -n "$1" ]] || return 0
  if [[ -f "$1" ]]; then REPLY="$1"
  elif [[ "$1" == *.yml && -f "${1%.yml}.list" ]]; then REPLY="${1%.yml}.list"
  elif [[ -n "${2:-}" && -f "$2" ]]; then REPLY="$2"
  fi
  return 0
}

# True for a git URL, false for a local path
gitsrc_is_git_url() {
  [[ "$1" == git@* || "$1" == *://* ]]
}

# True when list <file> is in the old format: not YAML (no top-level sources:) and some line names
# a source. An empty or comments-only file is neither, and reads as no sources.
gitsrc_list_old() {
  local line
  [[ -f "$1" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" != sources:* ]] || return 1
  done < "$1"
  grep -qvE '^[[:space:]]*(#|$)' "$1"
}

# Parse one old-format list line into GITSRC_LINE_URL and GITSRC_LINE_NAME; false for blanks and
# comments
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

# The entries of list <file>, in its order, into GITSRC_E_NAMES, GITSRC_E_URLS, GITSRC_E_ACTIVE
# (true or false) and GITSRC_E_REFS (the ref, empty: none); an entry with a ref and no url (a ref
# for another list's source) into GITSRC_E_OVR_NAMES and GITSRC_E_OVR_REFS; none when there is no
# such file. YAML through yq, the old
# format line by line. What a file held is kept with what it read to, so a process that reads
# the lists again and again (every lookup collects) runs yq once per list until one changes.
declare -gA _GITSRC_MEMO_TEXT=() _GITSRC_MEMO_ROWS=()
gitsrc_read_list() {
  local file="$1" text="" rows="" line name url inactive ref
  GITSRC_E_NAMES=() GITSRC_E_URLS=() GITSRC_E_ACTIVE=() GITSRC_E_REFS=() GITSRC_E_OVR_NAMES=() GITSRC_E_OVR_REFS=()
  [[ -n "$file" && -f "$file" ]] || return 0
  IFS= read -r -d '' text < "$file" || true
  if [[ -n "${_GITSRC_MEMO_TEXT[$file]+x}" && "${_GITSRC_MEMO_TEXT[$file]}" == "$text" ]]; then
    rows="${_GITSRC_MEMO_ROWS[$file]}"
  elif gitsrc_list_old "$file"; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      gitsrc_parse_line "$line" || continue
      rows+="$GITSRC_LINE_NAME"$'\t'false$'\t'=$'\t'"$GITSRC_LINE_URL"$'\n'
    done <<< "$text"
  elif [[ "$text" == *sources:* ]]; then
    if ! rows=$(yq -p yaml -o yaml -r '(.sources // {}) | to_entries | .[]
        | [.key, (.value.active == false), "=" + (.value.ref // "" | tostring), (.value.url // "" | tostring)] | @tsv' "$file" 2>/dev/null); then
      _gitsrc_warn "$file is not a source list (sources: {<alias>: {url: <git url or path>}}); ignoring it"
      rows=""
    fi
    [[ -z "$rows" ]] || rows+=$'\n'
  fi
  _GITSRC_MEMO_TEXT[$file]="$text" _GITSRC_MEMO_ROWS[$file]="$rows"
  # the url last and the ref behind "=": an empty field between tabs would be lost (a tab is IFS
  # whitespace)
  while IFS=$'\t' read -r name inactive ref url; do
    [[ -n "$name" ]] || continue
    ref="${ref#=}"
    if [[ -z "$url" && -n "$ref" ]]; then GITSRC_E_OVR_NAMES+=("$name") GITSRC_E_OVR_REFS+=("$ref"); continue; fi
    if [[ -z "$url" ]]; then _gitsrc_warn "$file: source '$name' has no url; ignoring it"; continue; fi
    GITSRC_E_NAMES+=("$name") GITSRC_E_URLS+=("$url") GITSRC_E_REFS+=("$ref")
    if [[ "$inactive" == true ]]; then GITSRC_E_ACTIVE+=(false); else GITSRC_E_ACTIVE+=(true); fi
  done <<< "$rows"
}

# Read both lists into GITSRC_URLS, GITSRC_NAMES, GITSRC_ACTIVE and GITSRC_REFS (array order is
# priority order). User entries come first; an alias declared in both lists is taken from the
# user list, its active: and ref: too. A ref-only entry of the user list (no url) gives the system
# list's source of its alias that ref, in its place; one for no such source is a warning.
gitsrc_collect() {
  GITSRC_URLS=()
  GITSRC_NAMES=()
  GITSRC_ACTIVE=()
  GITSRC_REFS=()

  local seen=" " file j k ref
  local -A ovr=()
  for file in "$(gitsrc_user_list_read)" "$(gitsrc_system_list_read)"; do
    gitsrc_read_list "$file"
    for k in ${GITSRC_E_OVR_NAMES[@]+"${!GITSRC_E_OVR_NAMES[@]}"}; do
      [[ -n "${ovr[${GITSRC_E_OVR_NAMES[$k]}]+x}" ]] || ovr[${GITSRC_E_OVR_NAMES[$k]}]="${GITSRC_E_OVR_REFS[$k]}"
    done
    for j in "${!GITSRC_E_NAMES[@]}"; do
      # Dedup by alias; the first occurrence (user list) wins
      [[ "$seen" == *" ${GITSRC_E_NAMES[$j]} "* ]] && continue
      seen="$seen${GITSRC_E_NAMES[$j]} "
      GITSRC_URLS+=("${GITSRC_E_URLS[$j]}")
      GITSRC_NAMES+=("${GITSRC_E_NAMES[$j]}")
      GITSRC_ACTIVE+=("${GITSRC_E_ACTIVE[$j]}")
      ref="${GITSRC_E_REFS[$j]}"
      if [[ -n "${ovr[${GITSRC_E_NAMES[$j]}]+x}" ]]; then
        ref="${ovr[${GITSRC_E_NAMES[$j]}]}"
        unset "ovr[${GITSRC_E_NAMES[$j]}]"
      fi
      GITSRC_REFS+=("$ref")
      gitsrc_debug "Source: ${GITSRC_E_URLS[$j]} -> ${GITSRC_E_NAMES[$j]} (active: ${GITSRC_E_ACTIVE[$j]}${ref:+, ref: $ref})"
    done
  done
  for k in "${!ovr[@]}"; do
    _gitsrc_warn "$(gitsrc_user_list_read): source '$k' has a ref and no url, and no other list has it; ignoring it"
  done
}

# The ref collected source <alias> follows, into REPLY (empty: none, or no such source)
gitsrc_ref() {
  local i
  REPLY=""
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$1" ]] || continue
    REPLY="${GITSRC_REFS[$i]:-}"
    return 0
  done
}

# True when collected source <alias> is active (or is no source: only a listed inactive one is
# not). Call gitsrc_collect first.
gitsrc_active() {
  local i
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$1" ]] || continue
    [[ "${GITSRC_ACTIVE[$i]:-true}" == true ]]
    return
  done
  return 0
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
# ANFS_REPO_* for a clone (anfs_repo_state), FETCHED (epoch) and FETCHED_AGO (from <now>), REF
# (the ref it follows: gitsrc_ref; empty none) and TAG (the tag a detached HEAD is at, empty: on
# a branch, or at no tag). A detached HEAD at a tag shows that tag as its branch, and when it is
# its ref it is no "no upstream": a tag has none, and the source is where its list says.
gitsrc_facts() {
  local name="$1" listurl="$2" now="$3"
  gitsrc_dir_reply "$name"
  GITSRC_S_PATH="$REPLY" GITSRC_S_URL="$listurl" GITSRC_S_LINK="" GITSRC_S_FETCHED="" GITSRC_S_FETCHED_AGO=""
  GITSRC_S_TAG=""
  gitsrc_ref "$name"; GITSRC_S_REF="$REPLY"
  [[ ! -L "$GITSRC_S_PATH" ]] || GITSRC_S_LINK=$(readlink "$GITSRC_S_PATH")
  if anfs_repo_state "$GITSRC_S_PATH"; then
    if [[ -z "$ANFS_REPO_BRANCH" ]]; then
      GITSRC_S_TAG=$(git -C "$GITSRC_S_PATH" describe --tags --exact-match HEAD 2>/dev/null) || GITSRC_S_TAG=""
      if [[ -n "$GITSRC_S_REF" ]] && git -C "$GITSRC_S_PATH" show-ref -q --verify "refs/tags/$GITSRC_S_REF" 2>/dev/null &&
         [[ "$(git -C "$GITSRC_S_PATH" rev-parse -q --verify "refs/tags/$GITSRC_S_REF^{commit}")" == "$(git -C "$GITSRC_S_PATH" rev-parse -q --verify HEAD)" ]]; then
        GITSRC_S_TAG="$GITSRC_S_REF"
        ANFS_REPO_STATE="${ANFS_REPO_STATE/, no upstream/}"
        [[ "$ANFS_REPO_STATE" != "no upstream" ]] || ANFS_REPO_STATE=clean
      fi
      ANFS_REPO_BRANCH="$GITSRC_S_TAG"
    fi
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
  local file="$1" list="$2" j now
  [[ -n "$file" && -f "$file" ]] || return 0
  printf -v now '%(%s)T' -1
  gitsrc_read_list "$file"
  local -a names=(${GITSRC_E_NAMES[@]+"${GITSRC_E_NAMES[@]}"}) urls=(${GITSRC_E_URLS[@]+"${GITSRC_E_URLS[@]}"})
  local -a active=(${GITSRC_E_ACTIVE[@]+"${GITSRC_E_ACTIVE[@]}"})
  for j in "${!names[@]}"; do
    gitsrc_facts "${names[$j]}" "${urls[$j]}" "$now"
    _gitsrc_iso "$GITSRC_S_FETCHED"
    anfs_row "${names[$j]}" "$GITSRC_S_STATE" "$ANFS_REPO_BRANCH" "$ANFS_REPO_AHEAD" "$ANFS_REPO_BEHIND" \
      "$GITSRC_S_FETCHED_AGO" "${active[$j]}" "$GITSRC_S_URL" "$list" "$(gitsrc_provides "${names[$j]}")" \
      "$ANFS_REPO_UPSTREAM" "$REPLY" "$GITSRC_S_PATH" "$GITSRC_S_REF"
  done
}

# `src list`: the sources in priority order, yours first (lib/anfs/table.sh; --json has provides
# as a list), in these columns: the command that runs it declares them (cli_cmd --table). The
# terminal's columns are where each stands (they fit 80 columns); the long ones (url, provides,
# path) are --json, --columns and `src show`'s. ACTIVE is false for a source whose resources
# only its full name reaches (active: false). BRANCH is the tag a detached source is at (its ref:
# v0.50.0); ref is the ref its list gives it (--json, --columns; null: none).
# shellcheck disable=SC2034 # the command's declaration
GITSRC_LIST_TABLE="SOURCE:source STATUS:status BRANCH:branch AHEAD:ahead# BEHIND:behind# FETCHED:fetched_ago \
ACTIVE:active? :url :list :provides[] :upstream :fetched :path :ref"
gitsrc_list() {
  local user_file system_file
  user_file=$(gitsrc_user_list_read)
  system_file=$(gitsrc_system_list_read)
  if [[ -z "$user_file" && -z "$system_file" ]]; then
    if anfs_json_on; then echo '[]'; else echo "No sources configured"; fi
    return 0
  fi
  gitsrc_collect
  gitsrc_view_sync
  {
    gitsrc_list_file "$user_file" user
    gitsrc_list_file "$system_file" system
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

# show's keys (--detail): the fixed ones, then counts.<kind> for each kind in GITSRC_DIRS (the
# registered kinds: paths.sh's anfs_tool_dir and anfs_gitsrc_env), so a kind added there is
# declared and counted by the same list. `cli_cmd ... --detail "$(gitsrc_show_detail)"`
# shellcheck disable=SC2034 # the command's declaration
GITSRC_SHOW_DETAIL="source:Name status branch ahead# behind# fetched_ago:- url:URL ref list active? provides[] upstream \
fetched path linked?:- link:Links_to changed#:- untracked#:- \
commit{}:Last_commit commit.sha:SHA commit.subject commit.date counts{}:Resources"
gitsrc_show_detail() {
  local k out="$GITSRC_SHOW_DETAIL"
  for k in ${GITSRC_DIRS:-}; do out+=" counts.$k#"; done
  printf '%s\n' "$out"
}

# How many resources of kind <kind> source dir <dir> holds, into REPLY; false when it holds no
# <kind>/. By the file each holds (what its tool reads): a known kind's marker; spaces at any
# depth; isos/ the entries of its catalog; any other kind, its folders (one per resource).
_gitsrc_count_kind() {
  local d="$1" k="$2"
  case "$k" in
    images) # images/; machines/images/ before core/pmm 0.15.0, still read for one release
      if [[ -d "$d/images" ]]; then _gitsrc_count "$d/images" image.yml; return 0; fi
      [[ -d "$d/machines/images" ]] || return 1
      _gitsrc_count "$d/machines/images" image.yml; return 0 ;;
  esac
  [[ -d "$d/$k" ]] || return 1
  case "$k" in
    packages) _gitsrc_count "$d/$k" package.yml ;;
    containers) _gitsrc_count "$d/$k" compose.yml ;;
    machines) _gitsrc_count "$d/$k" machine.yml ;;
    skills) _gitsrc_count "$d/$k" SKILL.md ;;
    spaces) REPLY=$(find "$d/$k" -name space.yml -type f 2>/dev/null | wc -l); REPLY="${REPLY//[[:space:]]/}" ;;
    stacks) _gitsrc_count "$d/$k" stack.yml ;;
    reports) _gitsrc_count "$d/$k" report.md ;;
    releases) _gitsrc_count "$d/$k" release.yml ;;
    devices) _gitsrc_count "$d/$k" device.yml ;;
    isos) REPLY=0; [[ ! -f "$d/$k/isos.yml" ]] || REPLY=$(yq 'length' "$d/$k/isos.yml" 2>/dev/null) || REPLY=0
      [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0 ;;
    *) _gitsrc_count "$d/$k" . ;;
  esac
}

# The resources under <dir> whose directory holds <marker>, one level down; into REPLY
_gitsrc_count() {
  local -a m=()
  shopt -s nullglob
  m=("$1"/*/"$2")
  shopt -u nullglob
  REPLY=${#m[@]}
}

# True when list <file> names source <alias>
_gitsrc_in_list() {
  local n
  gitsrc_read_list "$1"
  for n in ${GITSRC_E_NAMES[@]+"${GITSRC_E_NAMES[@]}"}; do
    [[ "$n" != "$2" ]] || return 0
  done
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
  if gitsrc_active "$name"; then anfs_field active true
  else anfs_field active false "only a full name ($name/<name>) reaches its resources; none is installed by a bare one"
  fi
  anfs_field url "$GITSRC_S_URL"
  if [[ -n "$GITSRC_S_REF" ]]; then
    if [[ -n "$GITSRC_S_TAG" && "$GITSRC_S_TAG" == "$GITSRC_S_REF" ]]; then note="a tag: detached at it"
    elif [[ -n "$ANFS_REPO_BRANCH" && "$ANFS_REPO_BRANCH" == "$GITSRC_S_REF" ]]; then note="a branch: checked out"
    else note="not checked out yet: anfs src update $name"
    fi
    anfs_field --text "$GITSRC_S_REF" ref "$GITSRC_S_REF" "$note"
  else
    anfs_field ref ""
  fi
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
    local any=false n
    for k in ${GITSRC_DIRS:-}; do
      _gitsrc_count_kind "$GITSRC_S_PATH" "$k" || continue
      n="$REPLY"
      $any || { anfs_group counts; any=true; }
      anfs_field "$k" "$n"
    done
    ! $any || anfs_group_end
  fi
  anfs_detail
}

# --- src add / remove --------------------------------------------------------------------------

# A new list's first lines (gitsrc_list_writable)
GITSRC_LIST_HEAD='# Your anfs sources, highest priority first (anfs src add and remove edit it). Each one is
# cloned and updated; one with active: false is reached only by its full name (<alias>/<name>).
sources:'

# True when list <file> may be written: it is YAML, or not there at all (then it is made, with
# GITSRC_LIST_HEAD); a warning and false when it is in the old format, or only the old .list beside
# it is there: that is converted by hand (core/anfs README, "Source lists"), never by a tool.
gitsrc_list_writable() {
  local f="$1" old=""
  if [[ -f "$f" ]]; then gitsrc_list_old "$f" && old="$f"
  elif [[ "$f" == *.yml && -f "${f%.yml}.list" ]]; then old="${f%.yml}.list"
  fi
  if [[ -n "$old" ]]; then
    _gitsrc_err "$old is a source list in the old format: write it as ${f##*/} (sources: {<alias>: {url: <url>}}) first"
    return 1
  fi
  [[ -f "$f" ]] || { mkdir -p "$(dirname "$f")"; printf '%s\n' "$GITSRC_LIST_HEAD" > "$f"; }
}

# Change list <file> by yq <expr> and write it back, through a link (your list is often one into
# your repo: yq -i would put a plain file in its place). Variables for the expression come in the
# environment (strenv). <op> [<arg>...] is the same change as a line edit, which leaves every other
# line byte for byte (comments, quoting, inline maps, order: anfs-lssr): add-end|add-top <alias>
# <url> [inactive], del <alias>, url <alias> <url>, rename <alias> <new>. The line edit is written
# only when yq reads it as <expr> would make the list; else (a list in a shape it does not know)
# yq's own output is.
_gitsrc_list_edit() {
  local f="$1" expr="$2" want got out
  shift 2
  want=$(yq -p yaml -o json -I0 "$expr" "$f") || { _gitsrc_err "could not edit $f"; return 1; }
  if [[ $# -gt 0 ]] && out=$(_gitsrc_list_lines "$f" "$@") &&
     got=$(printf '%s\n' "$out" | yq -p yaml -o json -I0 . 2>/dev/null) && [[ "$got" == "$want" ]]; then
    printf '%s\n' "$out" > "$f"
    return
  fi
  out=$(yq -p yaml -o yaml "$expr" "$f") || { _gitsrc_err "could not edit $f"; return 1; }
  printf '%s\n' "$out" > "$f"
}

# List <file> with <op> (_gitsrc_list_edit) done on its lines, on stdout; false when the list is
# not one the line edit knows: a block `sources:` map of one entry a key, each an inline
# {url: ...} map or a block map with a url: line.
_gitsrc_list_lines() {
  OP="$2" KEY="$3" VAL="${4:-}" INACTIVE="${5:-}" REF="${6:-}" awk '
    function ind(s) { match(s, /^ */); return RLENGTH }
    function bare(s) { sub(/^[ \t]+/, "", s); return s }
    function skip(s,  t) { t = bare(s); return t == "" || substr(t, 1, 1) == "#" }
    # the key of a "key: ..." line, its text after the colon in REST, its quote in KQ
    function keyof(s,  t, q, i) {
      t = bare(s); KQ = ""
      q = substr(t, 1, 1)
      if (q == "\"" || q == "\047") {
        i = index(substr(t, 2), q); if (!i || substr(t, i + 2, 1) != ":") return ""
        KQ = q; REST = substr(t, i + 3); return substr(t, 2, i - 1)
      }
      i = index(t, ":"); if (!i) return ""
      REST = substr(t, i + 1); t = substr(t, 1, i - 1); sub(/[ \t]+$/, "", t); return t
    }
    # <v> as a YAML scalar quoted with <q> (none: plain when it may be, else double-quoted)
    function scal(v, q,  o, i, c) {
      if (q == "" && v ~ /^[A-Za-z0-9~\/._@+][A-Za-z0-9~\/._@:+=%-]*$/ && v !~ /:$/) return v
      if (q == "\047") { o = ""; for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); o = o c; if (c == "\047") o = o c }; return q o q }
      o = ""; for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); if (c == "\\" || c == "\"") o = o "\\"; o = o c }
      return "\"" o "\""
    }
    # <s> with the scalar at <p> (in flow: <flow>) replaced by <v>, in its own quoting
    function repl(s, p, v, flow,  q, t, i, e) {
      q = substr(s, p, 1); t = substr(s, p + 1)
      if (q == "\047") { e = 0; for (i = 1; i <= length(t); i++) if (substr(t, i, 1) == q) { if (substr(t, i + 1, 1) == q) i++; else { e = i; break } } }
      else if (q == "\"") { e = 0; for (i = 1; i <= length(t); i++) { if (substr(t, i, 1) == "\\") i++; else if (substr(t, i, 1) == q) { e = i; break } } }
      else {
        q = ""; t = substr(s, p)
        if (flow) { match(t, /^[^,}]*/) } else { if (!match(t, / #/)) RSTART = length(t) + 1; RLENGTH = RSTART - 1 }
        e = RLENGTH; while (e > 0 && substr(t, e, 1) ~ /[ \t]/) e--
        return substr(s, 1, p - 1) scal(v, q) substr(t, e + 1)
      }
      if (!e) return ""
      return substr(s, 1, p - 1) scal(v, q) substr(t, e + 1)
    }
    { L[++n] = $0 }
    END {
      op = ENVIRON["OP"]; key = ENVIRON["KEY"]; val = ENVIRON["VAL"]
      for (i = 1; i <= n; i++) if (L[i] ~ /^sources:[ \t]*(#.*)?$/) { s = i; break }
      if (!s) exit 1
      e = n + 1
      for (i = s + 1; i <= n; i++) if (!skip(L[i]) && ind(L[i]) == 0) { e = i; break }
      ei = 0; m = 0; hit = 0
      for (i = s + 1; i < e; i++) {
        if (skip(L[i])) continue
        if (!ei) ei = ind(L[i])
        if (ind(L[i]) < ei) exit 1
        if (ind(L[i]) > ei) { if (!m) exit 1; last[m] = i; continue }
        k = keyof(L[i]); if (k == "") exit 1
        m++; first[m] = i; last[m] = i; name[m] = k
        if (k == key) { hit = m; hq = KQ; hrest = REST }
      }
      if (!ei) ei = 2
      pad = sprintf("%" ei "s", "")
      if (op == "add-end" || op == "add-top") {
        if (hit) exit 1
        parts = val != "" ? "url: " scal(val, "") : ""
        if (ENVIRON["INACTIVE"] != "") parts = parts (parts != "" ? ", " : "") "active: false"
        if (ENVIRON["REF"] != "") parts = parts (parts != "" ? ", " : "") "ref: " scal(ENVIRON["REF"], "")
        line = pad scal(key, "") ": {" parts "}"
        at = op == "add-top" ? (m ? first[1] - 1 : s) : (m ? last[m] : s)
        for (i = 1; i <= n; i++) { print L[i]; if (i == at) print line }
        exit 0
      }
      if (!hit) exit 1
      a = first[hit]; b = last[hit]
      if (op == "del") { for (i = 1; i <= n; i++) if (i < a || i > b) print L[i]; exit 0 }
      # ref <alias> <ref>: an inline {...} entry takes ref: <ref> (empty: loses it); a block one is
      # yq'"'"'s to write
      if (op == "ref") {
        if (a != b) exit 1
        t = L[a]
        if (!match(t, /\{.*\}/)) exit 1
        pre = substr(t, 1, RSTART); body = substr(t, RSTART + 1, RLENGTH - 2); post = substr(t, RSTART + RLENGTH - 1)
        if (body ~ /[{}"]/ || index(body, "\047")) exit 1
        nb = split(body, f, ","); out = ""
        for (i = 1; i <= nb; i++) {
          x = f[i]; y = x; sub(/^[ \t]+/, "", y)
          if (y ~ /^ref[ \t]*:/) continue
          out = out (out != "" ? "," : "") x
        }
        if (val != "") out = out (out != "" ? ", " : "") "ref: " scal(val, "")
        sub(/^[ \t]+/, "", out)
        L[a] = pre out post
        for (i = 1; i <= n; i++) print L[i]
        exit 0
      }
      if (op == "rename") {
        p = index(L[a], hq key hq ":")
        L[a] = substr(L[a], 1, p - 1) scal(val, hq) substr(L[a], p + length(hq key hq))
      } else if (op == "url") {
        t = hrest; sub(/^[ \t]+/, "", t)
        if (substr(t, 1, 1) == "{") {
          if (!match(L[a], /[{,][ \t]*url[ \t]*:[ \t]*/)) exit 1
          r = repl(L[a], RSTART + RLENGTH, val, 1)
          if (r == "") exit 1
          L[a] = r
        } else {
          if (t != "" && substr(t, 1, 1) != "#") exit 1
          for (i = a + 1; i <= b; i++) {
            if (skip(L[i]) || keyof(L[i]) != "url") continue
            match(L[i], /^ *url[ \t]*:[ \t]*/)
            r = repl(L[i], RLENGTH + 1, val, 0); if (r == "") exit 1
            L[i] = r; done = 1; break
          }
          if (!done) exit 1
        }
      } else exit 1
      for (i = 1; i <= n; i++) print L[i]
    }' "$1"
}

# The alias list <file> gives <url>, into REPLY; false when it lists no such url
_gitsrc_alias_of() {
  local j
  REPLY=""
  gitsrc_read_list "$1"
  for j in ${GITSRC_E_URLS[@]+"${!GITSRC_E_URLS[@]}"}; do
    [[ "${GITSRC_E_URLS[$j]}" == "$2" ]] || continue
    REPLY="${GITSRC_E_NAMES[$j]}"
    return 0
  done
  return 1
}

# `src add [--top] [--inactive] [--ref REF] <url|owner> [alias]`: an entry in your list, at its end
# (--top: its start); --inactive writes active: false, --ref ref: REF (a tag or branch the next
# src update checks out)
# A local path is used in place, so it must have files: a bare repository (a push target, say)
# has none, and linking it finds nothing in it. Refused, with the file:// URL that clones it.
_gitsrc_not_bare() {
  local p
  [[ "$(git -C "$1" rev-parse --is-bare-repository 2>/dev/null)" == true ]] || return 0
  p=$(cd -- "$1" && pwd)
  _gitsrc_fail 1 "$1 is a bare git repository, with no files to use in place: give it as file://$p to clone it"
}

gitsrc_add() {
  local top=false inactive=false ref=""
  while [[ "${1:-}" == --top || "${1:-}" == --inactive || "${1:-}" == --ref ]]; do
    case "$1" in
      --top) top=true ;;
      --inactive) inactive=true ;;
      --ref) [[ $# -ge 2 && -n "$2" ]] || _gitsrc_fail 64 "--ref needs a tag or a branch"; ref="$2"; shift ;;
    esac
    shift
  done

  [[ $# -gt 0 ]] || _gitsrc_fail 64 "src add needs a git URL, a directory or a GitHub owner (usage: $GITSRC_TOOL src add [--top] [--inactive] [--ref REF] <url|owner> [alias])"
  [[ -z "$ref" ]] || _gitsrc_ref_ok "$ref" || _gitsrc_fail 64 "'$ref' is not a tag or branch name"

  local url="$1" user_file path owner=""
  # A bare GitHub owner (no scheme, host, : or /, and no directory of that name here): the
  # organisation's anfs record, its repo <owner>/.anfs, by https as the shipped sources are
  # (src ssh rewrites it); the alias defaults to the owner
  if [[ "$url" != *[:/]* && ! -d "$url" && "$url" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]]; then
    owner="$url"
    url="https://github.com/$owner/.anfs"
  fi
  # A local path: it must be a directory, and is listed whole (a relative one means nothing to the
  # next command, run from elsewhere); `~` stays as written
  if ! gitsrc_is_git_url "$url"; then
    path="$url"
    [[ "$path" != "~"* ]] || path="$HOME${path:1}"
    [[ -d "$path" ]] || _gitsrc_fail 1 "$url is neither a git URL nor a directory"
    _gitsrc_not_bare "$path"
    [[ "$url" == /* || "$url" == "~"* ]] || url=$(cd -- "$url" && pwd)
    url="${url%/}"
    [[ -n "$url" ]] || url=/
  fi
  user_file=$(gitsrc_user_list_file)

  local alias="${2:-${owner:-$(anfs_repo_name "$url")}}"
  [[ -n "$alias" ]] || _gitsrc_fail 64 "$url names no directory: give the source an alias"
  # local is every tool's own config directory, the implicit source (pcm, pmm, psm)
  [[ "$alias" != local ]] || _gitsrc_fail 64 "'local' is reserved (each tool's own config directory): give the source another alias"
  [[ "$alias" =~ ^[A-Za-z0-9._-]+$ ]] || _gitsrc_fail 64 "'$alias' is not an alias (letters, digits, . _ -)"
  gitsrc_list_writable "$user_file" || exit 1

  # Already listed
  if _gitsrc_alias_of "$user_file" "$url"; then
    echo "Source already exists: $url"
    _gitsrc_add_link "$url"
    return
  fi
  if _gitsrc_in_list "$user_file" "$alias"; then
    _gitsrc_fail 1 "your list has a source '$alias' already, with another url: give this one another alias"
  fi

  local expr='{"url": strenv(U)}'
  ! $inactive || expr='{"url": strenv(U), "active": false}'
  [[ -z "$ref" ]] || expr="${expr%\}}, \"ref\": strenv(R)}"
  if $top; then
    A="$alias" U="$url" R="$ref" _gitsrc_list_edit "$user_file" \
      ".sources = ({strenv(A): $expr} + (.sources // {})) | .sources[strenv(A)] style=\"flow\"" \
      add-top "$alias" "$url" "$($inactive && echo inactive)" "$ref" || exit 1
  else
    A="$alias" U="$url" R="$ref" _gitsrc_list_edit "$user_file" \
      ".sources[strenv(A)] = $expr | .sources[strenv(A)] style=\"flow\"" \
      add-end "$alias" "$url" "$($inactive && echo inactive)" "$ref" || exit 1
  fi
  echo "Added source: $url ($alias$($inactive && echo ", inactive")${ref:+, ref: $ref})"
  _gitsrc_add_link "$url" "$alias"
}

# A local path is linked as soon as it is added (gitsrc_link_local), not at the next `src update`:
# every reader finds it at once. <alias> defaults to the one the user list gives <url>. False
# when the link could not be made (something in the way); the source stays listed.
_gitsrc_add_link() {
  local url="$1" alias="${2:-}"
  gitsrc_is_git_url "$url" && return 0
  if [[ -z "$alias" ]] && _gitsrc_alias_of "$(gitsrc_user_list_file)" "$url"; then
    alias="$REPLY"
  fi
  [[ -n "$alias" ]] || return 0
  gitsrc_link_local "$url" "$alias"
}

# Remove an entry from the user list by URL or alias
gitsrc_remove() {
  [[ $# -gt 0 ]] || _gitsrc_fail 64 "src remove needs a URL or an alias (usage: $GITSRC_TOOL src remove <url-or-alias>)"

  local target="$1" user_file alias=""
  user_file=$(gitsrc_user_list_file)

  if [[ -f "$user_file" || ( "$user_file" == *.yml && -f "${user_file%.yml}.list" ) ]]; then
    gitsrc_list_writable "$user_file" || return 1
  fi
  if _gitsrc_in_list "$user_file" "$target"; then alias="$target"
  elif _gitsrc_alias_of "$user_file" "$target"; then alias="$REPLY"
  fi
  if [[ -z "$alias" ]]; then
    echo "Source not found in user list: $target ($(basename "$GITSRC_SYSTEM_LIST") is $GITSRC_TOOL-managed)"
    return 1
  fi
  A="$alias" _gitsrc_list_edit "$user_file" 'del(.sources[strenv(A)])' del "$alias" || return 1
  echo "Removed source: $target"
}

# `src set-url <alias> <url>`: your list's entry for <alias> takes <url>, in one write; its place
# (priority) and active: stay. A local path is taken as src add takes it (a directory, listed
# whole). A clone of the old URL has its origin follow a git URL (another origin is left, said);
# a source whose directory is a link (a checkout elsewhere) keeps its own origin, and a local path
# is linked as add links one (a clone in the way stays, said). Refused: an old-format list (convert it first: gitsrc_list_writable), an alias
# your list does not have (system.yml is anfs's), a url another of your sources has.
gitsrc_set_url() {
  [[ $# -eq 2 ]] || _gitsrc_fail 64 "src set-url needs an alias and a URL (usage: $GITSRC_TOOL src set-url <alias> <url>)"
  local alias="$1" url="$2" user_file path old="" j dir origin o
  if ! gitsrc_is_git_url "$url"; then
    path="$url"
    [[ "$path" != "~"* ]] || path="$HOME${path:1}"
    [[ -d "$path" ]] || _gitsrc_fail 1 "$url is neither a git URL nor a directory"
    _gitsrc_not_bare "$path"
    [[ "$url" == /* || "$url" == "~"* ]] || url=$(cd -- "$url" && pwd)
    url="${url%/}"
    [[ -n "$url" ]] || url=/
  fi
  user_file=$(gitsrc_user_list_file)
  _gitsrc_list_path "$user_file"
  if [[ -n "$REPLY" ]]; then gitsrc_list_writable "$user_file" || exit 1; fi
  gitsrc_read_list "$REPLY"
  for j in ${GITSRC_E_NAMES[@]+"${!GITSRC_E_NAMES[@]}"}; do
    if [[ "${GITSRC_E_NAMES[$j]}" == "$alias" ]]; then old="${GITSRC_E_URLS[$j]}"
    elif [[ "${GITSRC_E_URLS[$j]}" == "$url" ]]; then
      _gitsrc_fail 1 "your source '${GITSRC_E_NAMES[$j]}' has $url already"
    fi
  done
  if [[ -z "$old" ]]; then
    if _gitsrc_in_list "$(gitsrc_system_list_read)" "$alias"; then
      _gitsrc_fail 1 "'$alias' is in $(basename "$GITSRC_SYSTEM_LIST"), which is not edited: $GITSRC_TOOL src add $url $alias lists it in yours, ahead of it"
    fi
    _gitsrc_fail 1 "no source '$alias' in your list ($GITSRC_TOOL src list)"
  fi
  if [[ "$old" == "$url" ]]; then
    echo "Source $alias is $url already"
  else
    A="$alias" U="$url" _gitsrc_list_edit "$user_file" '.sources[strenv(A)].url = strenv(U)' url "$alias" "$url" || exit 1
    echo "Source $alias: $old -> $url"
  fi
  dir="$GITSRC_REPOS_DIR/$alias"
  if ! gitsrc_is_git_url "$url"; then
    _gitsrc_add_link "$url" "$alias" || true
  elif [[ -L "$dir" ]]; then
    echo "$alias: a link to $(readlink "$dir"), not a clone: its origin is left alone"
  elif origin=$(git -C "$dir" remote get-url origin 2>/dev/null) && [[ "$origin" != "$url" ]]; then
    # only a clone of the old URL (any form of it) follows; an origin set otherwise is its own (a
    # repo made in place and pushed by hand, gh repo create's)
    gitsrc_url_norm "$origin"; o="$REPLY"
    gitsrc_url_norm "$old"
    if [[ "$o" == "$REPLY" ]]; then
      git -C "$dir" remote set-url origin "$url" || _gitsrc_fail 1 "could not set $dir's origin to $url"
      echo "$alias: origin -> $url"
    else
      gitsrc_url_norm "$url"
      [[ "$o" == "$REPLY" ]] || echo "$alias: origin is $origin, not $old: left alone"
    fi
  fi
}

# True when <ref> may be a tag or a branch name (git check-ref-format's rules, as a branch)
_gitsrc_ref_ok() {
  [[ "$1" != -* ]] && git check-ref-format --allow-onelevel "refs/tags/$1" 2>/dev/null
}

# `src set-ref <alias> <ref>` / `src set-ref --unset <alias>`: the ref source <alias> follows (a
# tag or a branch; --unset: none, its default branch), in your list, in one write; checked out by
# the next `src update <alias>`. Your list's entry takes ref:; a source only system.yml lists gets
# a ref-only entry in yours (<alias>: {ref: <ref>}), which keeps its place in priority (system.yml
# is anfs's, never edited); --unset takes that entry off. Refused: an old-format list, an alias
# no list has, a ref that is no ref name.
gitsrc_set_ref() {
  local unset=false
  [[ "${1:-}" != --unset ]] || { unset=true; shift; }
  if $unset; then
    [[ $# -eq 1 ]] || _gitsrc_fail 64 "src set-ref --unset needs an alias (usage: $GITSRC_TOOL src set-ref --unset <alias>)"
  else
    [[ $# -eq 2 ]] || _gitsrc_fail 64 "src set-ref needs an alias and a tag or branch (usage: $GITSRC_TOOL src set-ref <alias> <ref>, or --unset <alias>)"
    _gitsrc_ref_ok "$2" || _gitsrc_fail 64 "'$2' is not a tag or branch name"
  fi
  local alias="$1" ref="${2:-}" user_file j mine=false old="" ovr=false
  user_file=$(gitsrc_user_list_file)
  _gitsrc_list_path "$user_file"
  if [[ -n "$REPLY" ]]; then gitsrc_list_writable "$user_file" || exit 1; fi
  gitsrc_read_list "$REPLY"
  for j in ${GITSRC_E_NAMES[@]+"${!GITSRC_E_NAMES[@]}"}; do
    [[ "${GITSRC_E_NAMES[$j]}" == "$alias" ]] || continue
    mine=true old="${GITSRC_E_REFS[$j]}"
  done
  for j in ${GITSRC_E_OVR_NAMES[@]+"${!GITSRC_E_OVR_NAMES[@]}"}; do
    [[ "${GITSRC_E_OVR_NAMES[$j]}" == "$alias" ]] || continue
    ovr=true old="${GITSRC_E_OVR_REFS[$j]}"
  done
  if ! $mine && ! $ovr && ! _gitsrc_in_list "$(gitsrc_system_list_read)" "$alias"; then
    _gitsrc_fail 1 "no source '$alias' ($GITSRC_TOOL src list)"
  fi
  if [[ "$old" == "$ref" ]]; then
    if [[ -n "$ref" ]]; then echo "Source $alias follows $ref already"; else echo "Source $alias follows no ref already"; fi
    return 0
  fi
  if $mine; then
    if [[ -n "$ref" ]]; then
      A="$alias" R="$ref" _gitsrc_list_edit "$user_file" '.sources[strenv(A)].ref = strenv(R)' ref "$alias" "$ref" || exit 1
    else
      A="$alias" _gitsrc_list_edit "$user_file" 'del(.sources[strenv(A)].ref)' ref "$alias" "" || exit 1
    fi
  elif [[ -n "$ref" ]] && $ovr; then
    A="$alias" R="$ref" _gitsrc_list_edit "$user_file" '.sources[strenv(A)].ref = strenv(R)' ref "$alias" "$ref" || exit 1
  elif [[ -n "$ref" ]]; then
    [[ -f "$user_file" ]] || { mkdir -p "$(dirname "$user_file")"; printf '%s\n' "$GITSRC_LIST_HEAD" > "$user_file"; }
    A="$alias" R="$ref" _gitsrc_list_edit "$user_file" \
      '.sources[strenv(A)] = {"ref": strenv(R)} | .sources[strenv(A)] style="flow"' add-end "$alias" "" "" "$ref" || exit 1
  else
    A="$alias" _gitsrc_list_edit "$user_file" 'del(.sources[strenv(A)])' del "$alias" || exit 1
  fi
  if [[ -n "$ref" ]]; then
    echo "Source $alias: ref ${old:-none} -> $ref (anfs src update $alias checks it out)"
  else
    echo "Source $alias: ref $old -> none, its default branch (anfs src update $alias checks it out)"
  fi
}

# --- your own repo ------------------------------------------------------------------------------
#
# Your customization repo is a source whose anfs package ships user.yml: once that package is
# installed, ~/.config/anfs/user.yml is a link into it, and the repo is listed there under the
# alias its own list gives it (`you: {url: git@github.com:you/anfs}`). **There is no magic alias**
# (anfs-xyil, the person's decision on anfs-khyn): a repo whose list names no source for it is its
# repo's name (anfs_repo_name_reply: lcuser for file:///x/lcuser.git), or the alias --as gives, so a
# second source in user.yml stays unique. `user` is the layer (user.yml vs system.yml), never an
# alias: a list that names the repo `user` (old install.sh's shape) has that entry renamed to the
# repo's name, and a host with a `user` source is migrated (rename.sh's anfs_src_user_migrate). A
# repo whose package still ships the old user.list is read from that until it is converted.

GITSRC_OWN_LIST=packages/anfs/home/.config/anfs/user.yml

# True when <alias> may name your own repo: an alias (letters, digits, . _ -), neither `local`
# (every tool's own config directory) nor `user` (the layer)
gitsrc_own_alias_ok() {
  [[ "$1" =~ ^[A-Za-z0-9._-]+$ && "$1" != . && "$1" != .. && "$1" != local && "$1" != user ]]
}

# True when <dir> is a clone of git URL <url> (its origin, in any form: gitsrc_url_norm)
_gitsrc_clone_of() {
  local o
  o=$(git -C "$1" remote get-url origin 2>/dev/null) || return 1
  gitsrc_url_norm "$o"; o="$REPLY"
  gitsrc_url_norm "$2"
  [[ "$o" == "$REPLY" ]]
}

# In <dir>'s own list, the entry <from> renamed <to> (dropped when it lists <to> already): what
# --as, or the end of the `user` alias, makes of a list that names the repo otherwise. Nothing for
# an old-format list. Says so on stderr: the file is the repo's, to commit.
_gitsrc_own_rekey() {
  local dir="$1" from="$2" to="$3" f
  f="$dir/$GITSRC_OWN_LIST"
  [[ -f "$f" ]] && ! gitsrc_list_old "$f" && _gitsrc_in_list "$f" "$from" || return 0
  if _gitsrc_in_list "$f" "$to"; then
    A="$from" _gitsrc_list_edit "$f" 'del(.sources[strenv(A)])' del "$from" || return 1
  else
    RN_OLD="$from" RN_NEW="$to" _gitsrc_list_edit "$f" \
      '.sources |= with_entries(select(.key == strenv(RN_OLD)).key = strenv(RN_NEW))' rename "$from" "$to" || return 1
  fi
  echo "$to: its own list named it '$from', now '$to': commit $GITSRC_OWN_LIST in $to" >&2
}

# The alias the old `user` source takes (anfs-xyil): its own list's for it, unless that is `user`,
# else its repo's name (the URL your list gives it, else its clone's origin, else the directory a
# local path's link names). Into REPLY (empty: it gives none); false when there is no `user`
# source on this host (listed, or at sources/user). Call gitsrc_collect first.
gitsrc_user_target() {
  local dir="$GITSRC_REPOS_DIR/user" i url="" t
  REPLY=""
  i=$(gitsrc_index user)
  [[ "$i" != 9999 || -e "$dir" || -L "$dir" ]] || return 1
  [[ "$i" == 9999 ]] || url="${GITSRC_URLS[$i]}"
  [[ -n "$url" ]] || url=$(git -C "$dir" remote get-url origin 2>/dev/null) || url=""
  if [[ -d "$dir" ]] && gitsrc_own_alias "$dir" "$url" && [[ "$REPLY" != user ]]; then return 0; fi
  REPLY=""
  if [[ -L "$dir" ]] && ! gitsrc_is_git_url "$url"; then
    t=$(cd -P -- "$dir" 2>/dev/null && pwd -P) && anfs_repo_name_reply "$t"
  elif [[ -n "$url" ]]; then
    anfs_repo_name_reply "$url"
  fi
  return 0
}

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

# The alias <dir>'s own user.yml gives the repo: the entry whose URL is <url> or the clone's
# origin (gitsrc_url_norm), or whose path is <dir>. Into REPLY; false when it names none (or the
# repo ships no user.yml, nor the old user.list).
gitsrc_own_alias() {
  local dir="$1" url="${2:-}" list want=" " origin cdir u j p
  _gitsrc_list_path "$dir/$GITSRC_OWN_LIST"
  list="$REPLY"
  REPLY=""
  [[ -n "$list" ]] || return 1
  cdir=$(cd -P -- "$dir" 2>/dev/null && pwd -P) || return 1
  if [[ -n "$url" ]] && gitsrc_is_git_url "$url"; then gitsrc_url_norm "$url"; want+="$REPLY "; fi
  origin=$(git -C "$dir" remote get-url origin 2>/dev/null) || origin=""
  if [[ -n "$origin" ]]; then gitsrc_url_norm "$origin"; want+="$REPLY "; fi
  gitsrc_read_list "$list"
  for j in ${GITSRC_E_URLS[@]+"${!GITSRC_E_URLS[@]}"}; do
    u="${GITSRC_E_URLS[$j]}"
    if gitsrc_is_git_url "$u"; then
      gitsrc_url_norm "$u"
      [[ "$want" == *" $REPLY "* ]] || continue
    else
      [[ "$u" != "~"* ]] || u="$HOME${u:1}"
      p=$(cd -P -- "$u" 2>/dev/null && pwd -P) || continue
      [[ "$p" == "$cdir" ]] || continue
    fi
    REPLY="${GITSRC_E_NAMES[$j]}"
    return 0
  done
  REPLY=""
  return 1
}

# The alias list <file> gives the git repo <url>, in any of its forms (gitsrc_url_norm), into
# REPLY; false when it lists none
_gitsrc_alias_of_repo() {
  local j want
  REPLY=""
  gitsrc_url_norm "$2"; want="$REPLY"
  gitsrc_read_list "$1"
  for j in ${GITSRC_E_URLS[@]+"${!GITSRC_E_URLS[@]}"}; do
    gitsrc_is_git_url "${GITSRC_E_URLS[$j]}" || continue
    gitsrc_url_norm "${GITSRC_E_URLS[$j]}"
    [[ "$REPLY" == "$want" ]] || continue
    REPLY="${GITSRC_E_NAMES[$j]}"
    return 0
  done
  REPLY=""
  return 1
}

# Add your own repo (<url>: a git URL or a local path) at the top of your list, under its name,
# and clone or link it there. Its name: [as] (anfs setup --repo's --as) when given; else, for a
# repo your list has already (in any form: a rerun of anfs setup --repo, whose list is the repo's
# own by then), the alias it has there; else the alias its own user.yml gives it; else its repo's
# name (anfs_repo_name_reply). Never `user` (anfs-xyil): a host with a `user` source has it
# renamed first (anfs_src_user_migrate, when rename.sh is loaded), and an own list that names the
# repo `user`, or other than --as, has that entry renamed (_gitsrc_own_rekey). A git URL is cloned
# under --as or its repo's name first (its list is in the clone), then moved to the alias its list
# gives. A name taken by another source stops it (1), saying what to do; nothing is guessed.
# Messages on stderr; the alias on stdout. What anfs setup --repo and anfs onboard run.
gitsrc_add_own() {
  local url="$1" as="${2:-}" alias="" fb dir to own="" listed=false
  if [[ "$url" == "~"* ]]; then url="$HOME${url:1}"; fi
  if [[ -n "$as" ]] && ! gitsrc_own_alias_ok "$as"; then
    _gitsrc_err "--as: '$as' cannot name your repo (letters, digits, . _ -; not user or local)"
    return 64
  fi
  # an old-shape host: its `user` source takes its name before anything is added
  if declare -F anfs_src_user_migrate >/dev/null; then anfs_src_user_migrate || return 1; fi

  if ! gitsrc_is_git_url "$url"; then
    [[ -d "$url" ]] || { _gitsrc_err "$url is neither a git URL nor a directory"; return 1; }
    _gitsrc_not_bare "$url"
    if gitsrc_own_alias "$url" "$url"; then own="$REPLY"; fi
    alias="$as"
    [[ -n "$alias" || "$own" == user ]] || alias="$own"
    if [[ -z "$alias" ]]; then
      anfs_repo_name_reply "$(cd -P -- "$url" && pwd -P)"
      alias="$REPLY"
    fi
    if ! gitsrc_own_alias_ok "$alias"; then
      _gitsrc_err "$url: its name '$alias' cannot be an alias (not user or local; letters, digits, . _ -): give it one with --as <alias>"
      return 64
    fi
    [[ -n "$own" ]] || _gitsrc_own_warn "$url" "$alias"
    [[ -z "$own" || "$own" == "$alias" ]] || _gitsrc_own_rekey "$url" "$own" "$alias"
    gitsrc_add --top "$url" "$alias" >&2
    gitsrc_update "$alias" >&2 || return 1
    echo "$alias"
    return 0
  fi

  if _gitsrc_alias_of_repo "$(gitsrc_user_list_file)" "$url"; then
    fb="$REPLY" listed=true
  else
    fb="$as"
    if [[ -z "$fb" ]]; then anfs_repo_name_reply "$url"; fb="$REPLY"; fi
    if ! gitsrc_own_alias_ok "$fb"; then
      _gitsrc_err "$url: its repo's name '$fb' cannot be an alias (not user or local; letters, digits, . _ -): give it one with --as <alias>"
      return 64
    fi
    to="$GITSRC_REPOS_DIR/$fb"
    if [[ -e "$to" || -L "$to" ]] && ! _gitsrc_clone_of "$to" "$url"; then
      _gitsrc_err "$(anfs_display "$to" 2>/dev/null || echo "$to") is there already and is not a clone of $url: move it away, or give your repo another alias with --as <alias>"
      return 1
    fi
    gitsrc_add --top "$url" "$fb" >&2
  fi
  gitsrc_update "$fb" >&2 || return 1
  dir="$GITSRC_REPOS_DIR/$fb"
  if gitsrc_own_alias "$dir" "$url"; then own="$REPLY"; else _gitsrc_own_warn "$url" "$fb"; fi
  if [[ -n "$as" ]]; then alias="$as"
  elif $listed || [[ -z "$own" || "$own" == user ]]; then alias="$fb"   # listed: kept as it is
  else alias="$own"
  fi
  [[ -z "$own" || "$own" == "$alias" ]] || [[ "$own" != user && -z "$as" ]] ||
    _gitsrc_own_rekey "$dir" "$own" "$alias"
  [[ "$alias" != "$fb" ]] || { echo "$fb"; return 0; }

  # --as for a repo listed already: its records follow (anfs src rename)
  if $listed; then
    if ! declare -F anfs_src_rename_auto >/dev/null; then
      _gitsrc_err "$url is the source '$fb': rename it with anfs src rename $fb $alias"
      return 1
    fi
    anfs_src_rename_auto "$fb" "$alias" || return 1
    echo "$alias"
    return 0
  fi
  to="$GITSRC_REPOS_DIR/$alias"
  if [[ -e "$to" || -L "$to" ]]; then
    if ! _gitsrc_clone_of "$to" "$url"; then
      rm -rf -- "$dir"
      gitsrc_remove "$fb" >/dev/null
      _gitsrc_err "$url's own list names it '$alias', but $(anfs_display "$to" 2>/dev/null || echo "$to") is not a clone of it: move it away, or give your repo another alias with --as <alias>"
      return 1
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
  _gitsrc_warn "$1's anfs package lists no source for the repo itself ($GITSRC_OWN_LIST); it is the '$2' source, and once that list is linked nothing lists it: add '$2: {url: <its url>}' under its sources:" >&2
}

# The alias of your own repo, into REPLY: the source whose user.yml ~/.config/anfs/user.yml links
# to; else, while your list is a plain file, the first source it lists (gitsrc_add_own puts your
# repo there: one with no anfs package to link it); false when there is none. No `user` fallback
# (anfs-xyil). Call gitsrc_collect first.
gitsrc_own_repo() {
  local f t i d
  REPLY=""
  f=$(gitsrc_user_list_read 2>/dev/null) || f=""
  [[ -n "$f" ]] || return 1
  if [[ -L "$f" ]]; then
    t=$(cd -P -- "$(dirname "$f")" 2>/dev/null && cd -P -- "$(dirname "$(readlink "$f")")" 2>/dev/null && pwd -P) || t=""
    for i in "${!GITSRC_NAMES[@]}"; do
      gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
      d=$(cd -P -- "$REPLY" 2>/dev/null && pwd -P) || continue
      if [[ -n "$t" && "$t" == "$d/${GITSRC_OWN_LIST%/*}" ]]; then REPLY="${GITSRC_NAMES[$i]}"; return 0; fi
    done
    REPLY=""
    return 1
  fi
  gitsrc_read_list "$f"
  [[ ${#GITSRC_E_NAMES[@]} -gt 0 ]] || return 1
  REPLY="${GITSRC_E_NAMES[0]}"
}

# --- src ssh -----------------------------------------------------------------------------------

# Rewrite a GitHub HTTPS entry to SSH in one list file; false if the file doesn't list the URL
# (or cannot be written: the old format)
gitsrc_ssh_rewrite_in_file() {
  local file="$1" url="$2" ssh
  _gitsrc_alias_of "$file" "$url" || return 1
  gitsrc_list_writable "$file" || return 1
  ssh=$(anfs_repo_ssh_url "$url")
  A="$REPLY" U="$ssh" _gitsrc_list_edit "$file" '.sources[strenv(A)].url = strenv(U)' url "$REPLY" "$ssh"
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
      if ! $changed && _gitsrc_alias_of "$(gitsrc_system_list_read)" "$url"; then
        sys=true
      fi
    fi

    # A linked source is someone's checkout elsewhere (a local path, anfs setup --sources): its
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
# is a link, whatever its line says (`anfs setup --sources`, or a local --repo whose own user.yml
# names it by URL): it is a checkout elsewhere, someone's working copy (gitsrc_linked). Sources with uncommitted changes are
# skipped and stay stale. False if any was skipped or failed. Each source whose HEAD moved (a
# clone, a pull that brought commits) is a source.updated event in the host scope (subject the
# alias; from, to: the commits), when the tool has events.sh (anfs does): anfs report wait reads a
# fix's state again on it.
# --auto: skipped sources are reported in one line (via debug with GITSRC_QUIET_SKIPPED=true).
gitsrc_update() {
  local auto=false
  [[ "${1:-}" == "--auto" ]] && { auto=true; shift; }
  local wanted=" $* " all_updated=true i repo_url repo_name dir ref line skipped=() failed=() kept=()

  gitsrc_collect
  gitsrc_view_sync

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

    ref="${GITSRC_REFS[$i]:-}"
    if [[ ! -d "$dir" ]]; then
      echo "Cloning: $repo_url${ref:+ ($ref)}"
      if anfs_repo_clone "$repo_url" "$dir"; then
        if [[ -n "$ref" ]] && ! _gitsrc_to_ref "$repo_name" "$dir" "$ref" "$auto"; then
          gitsrc_mark_failed "$repo_name"
          failed+=("$repo_name")
          all_updated=false
          continue
        fi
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

    echo "Updating: $repo_name${ref:+ ($ref)}"
    local before rc=0
    before=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || before=""
    if [[ -n "$ref" ]]; then
      _gitsrc_ref_update "$dir" "$ref" "$auto" || rc=$?
    else
      _gitsrc_attach_default "$dir" || rc=$?
      if (( rc == 0 )); then
        if $auto; then anfs_repo_update --ff-only "$dir" || rc=$?
        else anfs_repo_update "$dir" || rc=$?
        fi
      fi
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
      4)
        gitsrc_mark_failed "$repo_name"
        failed+=("$repo_name")
        all_updated=false
        echo "Not updating $repo_name: $REPLY"
        ;;
      5)
        gitsrc_mark_failed "$repo_name"
        kept+=("$repo_name")
        all_updated=false
        if ! $auto; then
          echo "Not moving $repo_name: its detached HEAD has commits no branch or tag has:"
          while IFS= read -r line; do echo "  $line"; done <<< "$ANFS_REPO_UNPUSHED"
          echo "Nothing was changed. Keep them on a branch first: git -C $dir branch <name> HEAD"
        fi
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

# A source with a ref (gitsrc_collect's GITSRC_REFS), brought to it: the tags fetched with the
# ones origin deleted pruned (--tags --prune --prune-tags), then a tag checked out detached at it,
# or a branch checked out (made tracking origin's when there is none) and updated as any branch
# is (anfs_repo_update: --ff-only when <auto> is true). Returns anfs_repo_update's codes (0 done,
# 1 git failed, 3 the branch's commits do not rebase), 4 no such tag or branch on origin (REPLY
# says so) and 5 commits that would be left behind (a detached HEAD whose commits no branch or
# tag has: ANFS_REPO_UNPUSHED; nothing changed).
_gitsrc_ref_update() {
  local dir="$1" ref="$2" auto="${3:-false}" want head
  ANFS_REPO_UPSTREAM="" ANFS_REPO_REBASED=0 ANFS_REPO_UNPUSHED="" REPLY=""
  git -C "$dir" fetch -q --tags --prune --prune-tags origin || return 1
  if git -C "$dir" show-ref -q --verify "refs/tags/$ref"; then
    want=$(git -C "$dir" rev-parse -q --verify "refs/tags/$ref^{commit}") || return 1
    head=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || head=""
    if ! git -C "$dir" symbolic-ref -q HEAD >/dev/null; then
      [[ "$head" != "$want" ]] || return 0
      _gitsrc_orphans "$dir" || return 5
    fi
    git -C "$dir" -c advice.detachedHead=false checkout -q --detach "$want" || return 1
    return 0
  fi
  if git -C "$dir" show-ref -q --verify "refs/remotes/origin/$ref"; then
    if [[ "$(git -C "$dir" symbolic-ref -q --short HEAD 2>/dev/null)" != "$ref" ]]; then
      git -C "$dir" symbolic-ref -q HEAD >/dev/null || _gitsrc_orphans "$dir" || return 5
      if git -C "$dir" show-ref -q --verify "refs/heads/$ref"; then
        git -C "$dir" checkout -q "$ref" || return 1
      else
        git -C "$dir" checkout -q -b "$ref" --track "origin/$ref" || return 1
      fi
    fi
    git -C "$dir" rev-parse -q --verify '@{upstream}' >/dev/null 2>&1 ||
      git -C "$dir" branch -q --set-upstream-to "origin/$ref" "$ref" || return 1
    if [[ "$auto" == true ]]; then anfs_repo_update --ff-only "$dir"; else anfs_repo_update "$dir"; fi
    return
  fi
  REPLY="origin has no tag or branch '$ref' (anfs src set-ref to change it)"
  return 4
}

# A fresh clone of a source with a ref, taken to it (_gitsrc_ref_update); its failure said
_gitsrc_to_ref() {
  local name="$1" dir="$2" ref="$3" auto="${4:-false}" rc=0
  _gitsrc_ref_update "$dir" "$ref" "$auto" || rc=$?
  (( rc == 0 )) && return 0
  if (( rc == 4 )); then echo "Not checking out $ref in $name: $REPLY"
  else echo "Not checking out $ref in $name: git failed (it stays on its default branch)"
  fi
  return 1
}

# True when the detached HEAD of <dir> has no commit that no branch, remote branch or tag has:
# moving it loses nothing. Else false, those commits in ANFS_REPO_UNPUSHED
_gitsrc_orphans() {
  ANFS_REPO_UNPUSHED=$(git -C "$1" log --format='%h %s' HEAD --not --branches --remotes --tags 2>/dev/null) || return 0
  [[ -z "$ANFS_REPO_UNPUSHED" ]]
}

# A source with no ref whose HEAD is detached (a ref taken off its list, or a checkout by hand)
# goes back to its default branch (anfs_repo_default_branch), so it is updated as before; one on
# a branch is left on it. _gitsrc_ref_update's codes (5: commits only the detached HEAD has)
_gitsrc_attach_default() {
  local dir="$1"
  git -C "$dir" symbolic-ref -q HEAD >/dev/null && return 0
  anfs_repo_default_branch "$dir" || return 1
  _gitsrc_orphans "$dir" || return 5
  if git -C "$dir" show-ref -q --verify "refs/heads/$REPLY"; then
    git -C "$dir" checkout -q "$REPLY" || return 1
  else
    git -C "$dir" checkout -q -b "$REPLY" --track "origin/$REPLY" || return 1
  fi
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

# --- source.added, source.removed, source.changed ---------------------------------------------------
# The merged view (what gitsrc_collect read: alias, url, active, ref, and the priority, the place in
# the list) is recorded in $GITSRC_STATE_DIR/sources.view, one tab-separated row a source, in
# priority order: alias, url, active, "=" and the ref (behind a mark, so an empty field is not
# lost), priority. gitsrc_view_sync compares the current view with it and publishes, in the host
# scope, one event for each difference, then records the current view: so an edit made by hand, or
# by any tool, is told at the next `src list` or `src update` (and at a `src` command that edits).
#   source.added    subject alias; url, active, ref, priority
#   source.removed  subject alias; url, active, ref (what it had)
#   source.changed  subject alias; changed (the keys, comma-separated, of url active ref priority),
#                   each changed key as its new value, and <key>_was its old one
# No record yet: it is made, and nothing is published. A source that kept its relative place among
# the sources both views have has the same priority, whatever was added before it. Never fails the
# caller. Call gitsrc_collect first.
gitsrc_view_sync() {
  [[ -n "${GITSRC_STATE_DIR:-}" ]] && declare -F anfs_publish >/dev/null || return 0
  local file="$GITSRC_STATE_DIR/sources.view" cur="" old="" i
  for i in "${!GITSRC_NAMES[@]}"; do
    cur+="${GITSRC_NAMES[$i]}"$'\t'"${GITSRC_URLS[$i]}"$'\t'"${GITSRC_ACTIVE[$i]:-true}"$'\t'"=${GITSRC_REFS[$i]:-}"$'\t'"$((i + 1))"$'\n'
  done
  if [[ -f "$file" ]]; then
    IFS= read -r -d '' old < "$file" || true
    [[ "$old" != "$cur" ]] || return 0
    _gitsrc_view_events "$old" "$cur" || true
  fi
  mkdir -p "$GITSRC_STATE_DIR" 2>/dev/null || return 0
  printf '%s' "$cur" > "$file.$$" 2>/dev/null && mv -f "$file.$$" "$file" 2>/dev/null || rm -f "$file.$$"
  return 0
}

# The events for the difference between two recorded views (gitsrc_view_sync)
_gitsrc_view_events() {
  local -A ou=() oa=() or=() op=() nu=() na=() nr=() np=()
  local -a oo=() no=() kv
  local a u act ref p changed
  while IFS=$'\t' read -r a u act ref p; do
    [[ -n "$a" ]] || continue
    ou[$a]="$u" oa[$a]="$act" or[$a]="${ref#=}" oo+=("$a")
  done <<< "$1"
  while IFS=$'\t' read -r a u act ref p; do
    [[ -n "$a" ]] || continue
    nu[$a]="$u" na[$a]="$act" nr[$a]="${ref#=}" no+=("$a")
  done <<< "$2"
  # priority among the sources both have: the place in that order
  p=0
  for a in ${oo[@]+"${oo[@]}"}; do [[ -z "${nu[$a]+x}" ]] || op[$a]=$((++p)); done
  p=0
  for a in ${no[@]+"${no[@]}"}; do [[ -z "${ou[$a]+x}" ]] || np[$a]=$((++p)); done
  for a in ${oo[@]+"${oo[@]}"}; do
    [[ -z "${nu[$a]+x}" ]] || continue
    anfs_publish --host source.removed "$a" "url=${ou[$a]}" "active=${oa[$a]}" "ref=${or[$a]}"
  done
  p=0
  for a in ${no[@]+"${no[@]}"}; do
    p=$((p + 1))
    if [[ -z "${ou[$a]+x}" ]]; then
      anfs_publish --host source.added "$a" "url=${nu[$a]}" "active=${na[$a]}" "ref=${nr[$a]}" "priority=$p"
      continue
    fi
    changed="" kv=()
    if [[ "${ou[$a]}" != "${nu[$a]}" ]]; then changed+=,url; kv+=("url=${nu[$a]}" "url_was=${ou[$a]}"); fi
    if [[ "${oa[$a]}" != "${na[$a]}" ]]; then changed+=,active; kv+=("active=${na[$a]}" "active_was=${oa[$a]}"); fi
    if [[ "${or[$a]}" != "${nr[$a]}" ]]; then changed+=,ref; kv+=("ref=${nr[$a]}" "ref_was=${or[$a]}"); fi
    if [[ "${op[$a]}" != "${np[$a]}" ]]; then changed+=,priority; kv+=("priority=$p" "priority_was=${op[$a]}"); fi
    [[ -z "$changed" ]] || anfs_publish --host source.changed "$a" "changed=${changed#,}" "${kv[@]}"
  done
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
  GITSRC_SYSTEM_LIST_FALLBACK="$ANFS_SOURCES_HOME/core/packages/anfs/home/.config/anfs/system.yml"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_CACHE_DIR="$ANFS_CACHE_HOME"
  GITSRC_STATE_DIR="$ANFS_STATE_HOME"
  GITSRC_LINK_LOCAL=false
  local t
  GITSRC_DIRS=""
  for t in $ANFS_TOOLS; do GITSRC_DIRS="$GITSRC_DIRS $(anfs_tool_dir "$t")"; done
  # rsm's reports/, vrm's releases/ and dvm's devices/, read where they are (not an install's
  # tools); stacks/ and isos/ are anfs's own (lib/anfs/stacks.sh, lib/anfs/iso.sh), no tool's
  GITSRC_DIRS="${GITSRC_DIRS# } $(anfs_tool_dir rsm) $(anfs_tool_dir vrm) $(anfs_tool_dir dvm) stacks isos"
}
