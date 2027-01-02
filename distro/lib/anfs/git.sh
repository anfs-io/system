#!/usr/bin/env bash
# anfs: the git group every tool has (anfs-0iq1y): a tool's records in git. cli.sh declares the
# commands (_cli_git_declare, in cli_standard) and sources this on their first use:
#
#   <tool> git history list [NAME] [--rev REV] [--trailer KEY[=VALUE]]... [--since T] [--until T]
#   <tool> git history show <commit>
#   <tool> git diff [BASE..HEAD]
#   <tool> git status
#   <tool> git check <hook> [arg...]
#
# THE SCOPE: the files the tool's kinds declare (the kinds register, lib/anfs/kinds.sh: a kind
# whose tool is the running one), as the ownership check reads them (anfs-860hm): a kind's files:
# globs (dsm's items/*.md), else a resource kind's folder (packages/<name>/...; a nested kind's
# directories, an entries kind's one file). A tool that keeps no kind has no scope: every command
# prints nothing (--json: []) and exits 0. Git is read once a call (one git log, show, diff or
# status), never once a record; the records are mapped from the paths it lists (awk).
#
# VALIDATE --STAGED AND --AT (the validate group's, lib/anfs/validate.sh; anfs-g2buy): anfs_git_tree
# <noun> [rev] maps the paths git's index changes (or every path of a commit) to the kind's
# records, as above, and checks each record out into a temp tree (ANFS_GIT_TREE; its paths
# ANFS_GIT_RECORDS), so a kind's rules see what is about to be committed, or what a commit held,
# not the work tree. `git check pre-commit` is those rules at the hook (anfs_validate_hook), and
# anfs_git_validators the tools whose kinds the index changes (the hook runner's).
#
# A RECORD is what a path is of: a resource's name (packages/pcm/... is pcm; a nested kind's
# directory, spaces/lgat/tech/... is lgat/tech; an entries kind's, the kind), a record kind's file
# name without its extensions (units/cli.md is cli), or the part of it CLI_GIT_RECORD_MATCH[kind]
# matches (an ERE: dsm's item id, the anfs-0iq1y of items/anfs-0iq1y-the-gates.md).
#
# THE REPOSITORY: --repo's directory, else the current directory's; cli_git_repo, when the tool
# defines it, resolves --repo instead (ppm: a source's name too) and sets ANFS_GIT_DIR (the
# repository's top) and may set _ANFS_GIT_PREFIX (where the kinds' folders are in it, "" or
# "<dir>/"), ANFS_GIT_LABEL (its name in messages), ANFS_GIT_ORG and _ANFS_GIT_SOURCE (a source's).
#
# THE TOOL'S HOOKS (functions it may define; each optional):
#   cli_git_repo                 above; the command (history_list, history_show, diff, status)
#                                and its arguments are its own ($1, then the rest)
#   cli_git_history_list         history list whole, the tool's own (dsm: the commits of a
#                                store's repos that name its items), its table CLI_GIT_HISTORY_TABLE
#                                and its help CLI_GIT_HISTORY_HELP (cli.sh); called with the
#                                command's arguments, no scope and no repository resolved
#   cli_git_history_cells        history list's own columns (CLI_GIT_COLUMNS, cli.sh): the base
#                                rows on stdin (commit, date, author, subject, records, sha, time,
#                                trailers, files; ANFS_US between), a line of its cells for each
#                                on stdout, in order (ppm: the version at each commit)
#   cli_git_show_records         history show's records besides its files' (dsm: the items the
#                                commit's trailers name): <sha>, the whole message on stdin;
#                                lines of <record> US <status> US <summary> on stdout, shown
#                                first (a record of the files' with the same name is not again)
#   cli_git_show_summary         history show's record-level summary: <record> <status> <sha>,
#                                its summary in REPLY (default: how many files); and its own keys
#                                (_CLI_GIT_SHOW_DETAIL) added with detail.sh's field functions
#   cli_git_diff_needs           what each changed record needs: rows of record, status (added,
#                                changed, removed), files on stdin; the rows of its diff table
#                                (CLI_GIT_DIFF_TABLE) on stdout (ppm: install, by hand, gone).
#                                ANFS_GIT_BASE and ANFS_GIT_HEAD are the range
#   cli_git_diff_end             after the diff's table, its rows in ANFS_GIT_ROWS (ppm's next:)
#   cli_git_check_<hook>         its check at a hook other than pre-commit (dashes as _:
#                                cli_git_check_commit_msg), the hook's arguments; what it finds
#                                is anfs_finding rows (validate.sh), a fail refusing; a refusal
#                                with no row, its exit status. Run in the repository the hook runs
#                                in; a tool lists the hooks it checks in its package.yml (meta:
#                                {git: {checks: [commit-msg]}}), which the hook runner reads
#                                (anfs_git_checkers). Pre-commit is core's: each kind's validate
#                                --staged (cli_validate_<noun>), no hook of the tool's
#
# For the hooks: anfs_git_blob_versions (a manifest's version at many commits) and
# anfs_git_version_cells (history's VERSION and was, from them).
#
# Functions only, the bash floor (lib/anfs/bash.sh); git and awk. Needs cli.sh, table.sh,
# detail.sh and kinds.sh (paths.sh's) loaded.
[[ -z "${_ANFS_GIT_SH:-}" ]] || return 0
_ANFS_GIT_SH=1
declare -F anfs_kinds_load >/dev/null || source "${BASH_SOURCE[0]%/*}/kinds.sh"

ANFS_GIT_DIR="" _ANFS_GIT_PREFIX="" ANFS_GIT_LABEL="" ANFS_GIT_ORG="" _ANFS_GIT_SOURCE=""
ANFS_GIT_BASE="" ANFS_GIT_HEAD="" ANFS_GIT_ROWS=""
# kind -> an ERE whose first match in a file's name is its record (CLI_GIT_RECORD_MATCH)
declare -p CLI_GIT_RECORD_MATCH &>/dev/null || declare -gA CLI_GIT_RECORD_MATCH=()
# The scope: its rules (mode TAB strip TAB ERE TAB kind TAB match TAB marker, a line each; - for
# none) and pathspecs
_ANFS_GIT_RULES="" _ANFS_GIT_SPECS=()

# Usage: anfs_git_run <history_list|history_show|diff|status|check> <args...>
anfs_git_run() {
  local sub="$1"
  shift
  case "$sub" in
    check) _anfs_git_check "$@"; return ;;
  esac
  if [[ "$sub" == history_list ]] && declare -F cli_git_history_list >/dev/null; then
    cli_git_history_list "$@"
    return
  fi
  if ! anfs_git_scope; then
    # no kind of its has files: nothing to say
    case "$sub" in history_show) ;; *) ! anfs_json_on || echo "[]" ;; esac
    return 0
  fi
  _anfs_git_repo "$sub" "$@" || return
  "_anfs_git_$sub" "$@"
}

# The running tool's scope (anfs_git_scope [tool], default CLI_TOOL) into _ANFS_GIT_RULES and
# _ANFS_GIT_SPECS; 1 when its kinds have no files. [name]: one record's, where its files can be
# told from its name (a resource's folder)
anfs_git_scope() {
  local tool="${1:-${CLI_TOOL:-}}" name="${2:-}" n g mode strip p="${_ANFS_GIT_PREFIX:-}"
  _ANFS_GIT_RULES="" _ANFS_GIT_SPECS=()
  [[ -n "$tool" ]] || return 1
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    # a state kind is the machine's, never in a repo (anfs-gptfs Q8)
    [[ "${ANFS_KIND_TOOL[$n]}" == "$tool" && "${ANFS_KIND_CLASS[$n]}" != state ]] || continue
    local -a globs=()
    if [[ "${ANFS_KIND_CLASS[$n]}" == record ]]; then
      [[ -n "${ANFS_KIND_FILES[$n]:-}" ]] || continue
      read -ra globs <<< "${ANFS_KIND_FILES[$n]}"
      mode=base
    elif [[ " ${ANFS_KIND_FLAGS[$n]} " == *" entries "* ]]; then
      globs=("$n/${ANFS_KIND_MARKER[$n]:-${ANFS_KIND_MANIFEST[$n]}}") mode=kind
    elif [[ " ${ANFS_KIND_FLAGS[$n]} " == *" nested "* ]]; then
      globs=("$n/**") mode=dir
      [[ -z "$name" ]] || globs=("$n/$name/**")
    else
      globs=("$n/*/**") mode=seg
      [[ -z "$name" || "$name" == */* ]] || globs=("$n/$name/**")
    fi
    for g in "${globs[@]}"; do
      strip="$n/"
      [[ "$mode" != base ]] || strip=""
      _ANFS_GIT_RULES+="$mode"$'\t'"$p$strip"$'\t'"$(_anfs_git_ere "$p$g")"$'\t'"$n"$'\t'"${CLI_GIT_RECORD_MATCH[$n]:--}"$'\t'"${ANFS_KIND_MARKER[$n]:-${ANFS_KIND_MANIFEST[$n]:--}}"$'\n'
      _ANFS_GIT_SPECS+=(":(top,glob)$p$g")
    done
  done
  [[ ${#_ANFS_GIT_SPECS[@]} -gt 0 ]]
}

# A glob as an anchored ERE: ** any path, * any run but /, the rest literal (bracketed, so no
# backslash reaches awk)
_anfs_git_ere() {
  local g="$1" out="" c i
  for (( i = 0; i < ${#g}; i++ )); do
    c="${g:i:1}"
    case "$c" in
      '*') if [[ "${g:i+1:1}" == '*' ]]; then out+='.*'; i=$(( i + 1 )); else out+='[^/]*'; fi ;;
      '?') out+='[^/]' ;;
      [.+\(\)\{\}\|\$\^\[\]]) out+="[$c]" ;;
      *) out+="$c" ;;
    esac
  done
  printf '^%s$' "$out"
}

# The repository: the tool's cli_git_repo, else --repo's directory or the current one's
_anfs_git_repo() {
  ANFS_GIT_DIR="" ANFS_GIT_LABEL=""
  if declare -F cli_git_repo >/dev/null; then
    cli_git_repo "$@" || return
  else
    local d="${CLI_OPT[repo]:-.}"
    [[ -d "$d" ]] || anfs_die_next "${CLI_TOOL} git -h" "git: $d is no directory"
    ANFS_GIT_DIR=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) ||
      anfs_die "git: $(anfs_display "$(cd "$d" && pwd)") is in no git repository"
  fi
  [[ -n "$ANFS_GIT_LABEL" ]] || ANFS_GIT_LABEL=$(anfs_display "$ANFS_GIT_DIR")
  # the rules again, with the tool's prefix
  [[ -z "$_ANFS_GIT_PREFIX" ]] || anfs_git_scope
}

# The records of the paths on stdin, by the scope's rules: <record> TAB <path> a line (a path no
# rule takes is left out). The awk is shared by every command
# shellcheck disable=SC2016
_ANFS_GIT_AWK_RECORD='
function loadrules(   n, i, a, f) {
  n = split(ENVIRON["ANFS_GIT_RULES_"], a, "\n")
  for (i = 1; i <= n; i++) {
    if (a[i] == "") continue
    split(a[i], f, "\t")
    R++; rmode[R] = f[1]; rstrip[R] = f[2]; rere[R] = f[3]; rkind[R] = f[4]
    rmatch[R] = (f[5] == "-" ? "" : f[5]); rman[R] = (f[6] == "-" ? "" : f[6])
  }
}
# the record of a path ("" for none); res: 1 for a resource (a folder), man: 1 when the path is
# its marker (a resource is added or removed with it: compose.yml for a container)
function record(path,   i, rest, b, k, r) {
  res = 0; man = 0
  for (i = 1; i <= R; i++) {
    if (path !~ rere[i]) continue
    RI = i
    rest = substr(path, length(rstrip[i]) + 1)
    if (rmode[i] == "seg" || rmode[i] == "dir") {
      res = 1
      if (rmode[i] == "seg") { k = index(rest, "/"); r = k ? substr(rest, 1, k - 1) : "" }
      else { if (rest !~ /\//) return ""; r = rest; sub(/\/[^\/]*$/, "", r) }
      man = (r != "" && rest == r "/" rman[i])
      return r
    }
    if (rmode[i] == "kind") return rkind[i]
    b = path; sub(/^.*\//, "", b)
    if (rmatch[i] != "" && match(b, rmatch[i])) return substr(b, RSTART, RLENGTH)
    sub(/[.].*$/, "", b); return b
  }
  return ""
}
function jstr(s) {
  gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s); gsub(/\r/, "", s)
  return "\"" s "\""
}
'

# The history's awk: git log's records (\036 header \037 fields, then the files) as the base rows
# shellcheck disable=SC2016
_ANFS_GIT_AWK_HISTORY='
BEGIN {
  loadrules(); US = "\037"; name = ENVIRON["ANFS_GIT_NAME_"]
  NT = split(ENVIRON["ANFS_GIT_TRAILERS_"], tf, "\n")
}
function want(   i, j, k, v, ok, key) {
  for (i = 1; i <= NT; i++) {
    if (tf[i] == "") continue
    k = tf[i]; v = ""; j = index(k, "=")
    if (j) { v = substr(k, j + 1); k = substr(k, 1, j - 1) }
    ok = 0
    for (j = 1; j <= nk; j++) {
      if (tolower(tk[j]) != tolower(k)) continue
      if (j in tv && (v == "" || tv[j] == v)) { ok = 1; break }
    }
    if (!ok) return 0
  }
  return 1
}
function flush(   tj, i, seenk, keys, nkeys, j, vals) {
  if (sha == "") return
  if (nrec > 0 && want()) {
    # the trailers as an object: each key once, its values in order
    tj = "{"; nkeys = 0
    for (i = 1; i <= nk; i++) {
      if (tk[i] in seenk) continue
      seenk[tk[i]] = 1; vals = ""
      for (j = i; j <= nk; j++) if (tk[j] == tk[i]) vals = vals (vals == "" ? "" : ",") jstr(tv[j])
      tj = tj (nkeys++ ? "," : "") jstr(tk[i]) ":[" vals "]"
    }
    tj = tj "}"
    print short US date US author US subject US recs US sha US time US tj US files
  }
  sha = ""
}
substr($0, 1, 1) == "\036" {
  flush()
  split(substr($0, 2), f, "\037")
  sha = f[1]; short = f[2]; time = f[3]; date = f[4]; author = f[5]; subject = f[6]
  gsub(/\t/, " ", subject)
  nk = 0; delete tk; delete tv; nrec = 0; recs = ""; files = ""; delete seen
  n = split(f[7], t, "\035")
  for (i = 1; i <= n; i++) {
    j = index(t[i], ":")
    if (j < 2) continue
    nk++; tk[nk] = substr(t[i], 1, j - 1); tv[nk] = substr(t[i], j + 1); sub(/^[ \t]+/, "", tv[nk]); sub(/[ \t]+$/, "", tv[nk])
  }
  next
}
$0 == "" || sha == "" { next }
{
  r = record($0)
  if (r == "" || (name != "" && r != name)) next
  files = files (files == "" ? "" : " ") $0
  if (!(r in seen)) { seen[r] = 1; nrec++; recs = recs (recs == "" ? "" : " ") r }
}
END { flush() }
'

# git history list [name]
_anfs_git_history_list() {
  _anfs_git_history_rows "$@" | _anfs_git_table "commits${1:+ of $1}"
}

# The history's rows, the tool's cells in them
_anfs_git_history_rows() {
  local name="${1:-}" rev="${CLI_OPT[rev]:-HEAD}" rows cells t
  local -a args=()
  [[ -z "$name" ]] || anfs_git_scope "" "$name"
  [[ -z "${CLI_OPT[since]:-}" ]] || args+=("--since=${CLI_OPT[since]}")
  [[ -z "${CLI_OPT[until]:-}" ]] || args+=("--until=${CLI_OPT[until]}")
  # the trailer's key alone narrows the log already (git's own grep); the awk holds it exactly
  while IFS= read -r t; do
    [[ -z "$t" ]] || args+=("--grep=^${t%%=*}:" --regexp-ignore-case)
  done <<< "${CLI_OPT[trailer]:-}"
  [[ "${CLI_OPT[trailer]:-}" != *$'\n'* ]] || args+=(--all-match)
  _anfs_git_rev "$rev"
  rows=$(git -C "$ANFS_GIT_DIR" -c core.quotePath=false log --no-merges --no-color --no-renames \
    --format='%x1e%H%x1f%h%x1f%ct%x1f%cs%x1f%an%x1f%s%x1f%(trailers:only,unfold,separator=%x1d)' \
    --name-only "${args[@]}" "$rev" -- "${_ANFS_GIT_SPECS[@]}" 2>/dev/null |
    ANFS_GIT_RULES_="$_ANFS_GIT_RULES" ANFS_GIT_NAME_="$name" ANFS_GIT_TRAILERS_="${CLI_OPT[trailer]:-}" \
      LC_ALL=C awk "$_ANFS_GIT_AWK_RECORD$_ANFS_GIT_AWK_HISTORY")
  if [[ -n "$rows" ]] && declare -F cli_git_history_cells >/dev/null; then
    cells=$(cli_git_history_cells <<< "$rows") || return
    rows=$(_anfs_git_paste "$rows" "$cells")
  fi
  [[ -z "$rows" ]] || printf '%s\n' "$rows"
}

# The base rows with the tool's cells after RECORDS: <rows> <cells>, a line each
_anfs_git_paste() {
  LC_ALL=C awk -v FS="$ANFS_US" -v OFS="$ANFS_US" 'NR == FNR { c[FNR] = $0; next }
    { print $1, $2, $3, $4, $5, c[FNR], $6, $7, $8, $9 }' <(printf '%s\n' "$2") <(printf '%s\n' "$1")
}

# A list's table, said in no words on a terminal when it is empty: <what> for the line
_anfs_git_table() {
  _ANFS_TABLE_EMPTY="${_ANFS_TABLE_EMPTY:-no $1 in $ANFS_GIT_LABEL}" anfs_table
}

# A revision the repository has: <rev> (a range's ends too), else 1 with what is wrong
_anfs_git_rev() {
  local r
  for r in ${1/.../ }; do
    for r in ${r/../ }; do
      [[ -z "$r" ]] || git -C "$ANFS_GIT_DIR" rev-parse -q --verify "$r^{commit}" >/dev/null 2>&1 ||
        anfs_die "git: $ANFS_GIT_LABEL has no commit '$r'"
    done
  done
}

# git history show <commit>
_anfs_git_history_show() {
  local commit="$1" out head body rest line st path r status summary n
  local sha short time date author subject trailers
  _anfs_git_rev "$commit"
  out=$(git -C "$ANFS_GIT_DIR" -c core.quotePath=false show --no-color --no-renames \
    --format='%H%x1f%h%x1f%ct%x1f%cs%x1f%an%x1f%s%x1f%(trailers:only,unfold,separator=%x1d)%x1f%x1e%b%x1e' \
    --name-status "$commit" 2>/dev/null) ||
    anfs_die "git: $ANFS_GIT_LABEL: cannot show '$commit'"
  head="${out%%$'\x1e'*}" rest="${out#*$'\x1e'}"
  body="${rest%%$'\x1e'*}" rest="${rest#*$'\x1e'}"
  IFS="$ANFS_US" read -r sha short time date author subject trailers _ <<< "$head"
  local msg="$subject"$'\n\n'"$body"
  body=$(_anfs_git_body "$body")
  anfs_field commit "$short"
  anfs_field sha "$sha"
  anfs_field date "$date"
  anfs_field author "$author"
  anfs_field subject "$subject"
  anfs_block body "$body"
  local -a tl=()
  IFS=$'\x1d' read -ra tl <<< "$trailers"
  for line in "${tl[@]}"; do
    [[ "$line" == ?*:* ]] || continue
    r="${line%%:*}" st="${line#*:}" st="${st# }"
    anfs_items "trailers.$r" "$st"
  done
  # the files, as git names their change, and each record's: added (all its files added),
  # removed (all removed), changed
  local -A rst=() rn=() own=()
  local -a order=() files=() fl=()
  local recs
  # the tool's own records first
  if declare -F cli_git_show_records >/dev/null; then
    recs=$(cli_git_show_records "$sha" <<< "$msg") || return
    while IFS="$ANFS_US" read -r r status summary; do
      [[ -n "$r" ]] || continue
      own[$r]=1
      anfs_entry records "$r" "$status: $summary" status="$status" summary="$summary"
    done <<< "$recs"
  fi
  recs=$(while IFS=$'\t' read -r st path; do [[ -z "$path" ]] || printf '%s\t%s\n' "${st:0:1}" "$path"; done <<< "$rest" |
    _anfs_git_by_record files)
  files=()
  while IFS="$ANFS_US" read -r r st path; do
    [[ -n "$r" ]] || continue
    order+=("$r") rst[$r]="$st"
    read -ra fl <<< "$path"
    rn[$r]=${#fl[@]} files+=("${fl[@]}")
  done <<< "$recs"
  for r in "${order[@]}"; do
    [[ -z "${own[$r]:-}" ]] || continue
    status="${rst[$r]}" REPLY=""
    if declare -F cli_git_show_summary >/dev/null; then cli_git_show_summary "$r" "$status" "$sha" || return; fi
    n="${rn[$r]}"
    summary="${REPLY:-$n file}"
    [[ -n "$REPLY" || "$n" -eq 1 ]] || summary+=s
    anfs_entry records "$r" "$status: $summary" status="$status" summary="$summary"
  done
  anfs_items files "${files[@]}"
  anfs_detail
}

# A commit's body without its trailer block (the last paragraph, when every line of it is one)
_anfs_git_body() {
  local b="$1" last
  b="${b%$'\n'}" b="${b%$'\n'}"
  last="${b##*$'\n\n'}"
  [[ "$last" != "$b" || "$b" =~ ^[A-Za-z0-9-]+:\  ]] || { printf '%s' "$b"; return; }
  if [[ -n "$last" ]] && ! grep -qvE '^[A-Za-z0-9-]+: ' <<< "$last"; then
    if [[ "$last" == "$b" ]]; then b=""; else b="${b%$'\n\n'"$last"}"; fi
  fi
  printf '%s' "$b"
}

# The default branch's name in the repository: origin's HEAD, else main or master
_anfs_git_default() {
  local r
  r=$(git -C "$ANFS_GIT_DIR" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && { REPLY="${r#origin/}"; return; }
  for r in main master; do
    git -C "$ANFS_GIT_DIR" show-ref -q --verify "refs/heads/$r" && { REPLY="$r"; return; }
  done
  REPLY=main
}

# git diff [range]
_anfs_git_diff() {
  local range="${1:-}" rows
  if [[ -z "$range" ]]; then _anfs_git_default; range="$REPLY...HEAD"; fi
  case "$range" in
    *...*) ANFS_GIT_BASE="${range%%...*}" ANFS_GIT_HEAD="${range#*...}" ;;
    *..*) ANFS_GIT_BASE="${range%%..*}" ANFS_GIT_HEAD="${range#*..}" ;;
    *) ANFS_GIT_BASE="" ANFS_GIT_HEAD="" ;;
  esac
  [[ -n "$ANFS_GIT_BASE" && -n "$ANFS_GIT_HEAD" && "$ANFS_GIT_HEAD" != .* ]] ||
    cli_usage_err "git diff: the range is <base>..<head> (main..HEAD), not '$range'"
  _anfs_git_rev "$ANFS_GIT_BASE"
  _anfs_git_rev "$ANFS_GIT_HEAD"
  git -C "$ANFS_GIT_DIR" merge-base "$ANFS_GIT_BASE" "$ANFS_GIT_HEAD" >/dev/null 2>&1 ||
    anfs_die "git: $ANFS_GIT_LABEL: '$ANFS_GIT_BASE' and '$ANFS_GIT_HEAD' have no common history"
  rows=$(git -C "$ANFS_GIT_DIR" -c core.quotePath=false diff --no-color --no-renames --name-status \
    "$ANFS_GIT_BASE...$ANFS_GIT_HEAD" -- "${_ANFS_GIT_SPECS[@]}" 2>/dev/null | _anfs_git_by_record)
  if declare -F cli_git_diff_needs >/dev/null; then
    rows=$( [[ -z "$rows" ]] || cli_git_diff_needs <<< "$rows") || return
  else
    rows=$( [[ -z "$rows" ]] || LC_ALL=C awk -v FS="$ANFS_US" -v OFS="$ANFS_US" '{ print $1, $2, "", $3 }' <<< "$rows")
  fi
  ANFS_GIT_ROWS="$rows"
  { [[ -z "$rows" ]] || printf '%s\n' "$rows"; } |
    _ANFS_TABLE_EMPTY="$ANFS_GIT_LABEL $ANFS_GIT_BASE..$ANFS_GIT_HEAD changes no ${_ANFS_GIT_NONE:-record}" anfs_table
  ! declare -F cli_git_diff_end >/dev/null || cli_git_diff_end
}

# git's <status> TAB <path> lines (diff's --name-status, status's porcelain made so) as the rows
# record, status (added, changed, removed; a resource is added or removed with its manifest; with
# status, new for added), files (how many; with files or status, the paths), in the order first
# met. Usage: ... | _anfs_git_by_record [files|status]
_anfs_git_by_record() {
  ANFS_GIT_RULES_="$_ANFS_GIT_RULES" ANFS_GIT_LIST_="${1:-}" LC_ALL=C awk -F '\t' "$_ANFS_GIT_AWK_RECORD"'
    BEGIN { loadrules(); US = "\037"; list = ENVIRON["ANFS_GIT_LIST_"] }
    {
      r = record($2); if (r == "") next
      s = substr($1, 1, 1)
      if (res) {
        # a resource: added or removed with its manifest, else changed
        if (!(r in n)) { o[++N] = r; st[r] = "changed" }
        if (man && s == "A") st[r] = "added"; else if (man && s == "D") st[r] = "removed"
      } else if (!(r in n)) { o[++N] = r; st[r] = (s == "A" ? "added" : s == "D" ? "removed" : "changed") }
      else if (!((s == "A" && st[r] == "added") || (s == "D" && st[r] == "removed"))) st[r] = "changed"
      n[r]++; fl[r] = fl[r] (fl[r] == "" ? "" : " ") $2
    }
    END { for (i = 1; i <= N; i++) { r = o[i]; print r US (list == "status" && st[r] == "added" ? "new" : st[r]) US (list != "" ? fl[r] : n[r]) } }'
}

# git status
_anfs_git_status() {
  git -C "$ANFS_GIT_DIR" -c core.quotePath=false status --porcelain=v1 --untracked-files=all --no-renames \
    -- "${_ANFS_GIT_SPECS[@]}" 2>/dev/null |
    while IFS= read -r line; do
      case "${line:0:2}" in
        "??"|A?) printf 'A\t%s\n' "${line:3}" ;;
        ?D|D?) printf 'D\t%s\n' "${line:3}" ;;
        *) printf 'M\t%s\n' "${line:3}" ;;
      esac
    done | _anfs_git_by_record status | _anfs_git_table "uncommitted changes"
}

# git check <hook> [arg...]: a verdict on the commit, in the validate group's rows (validate.sh's
# anfs_validate_hook): pre-commit, each kind's validate --staged (core's: no tool code); another
# hook, the tool's cli_git_check_<hook>, else nothing
_anfs_git_check() {
  local hook="$1"
  shift
  [[ "$hook" =~ ^[a-z][a-z-]*$ ]] || cli_usage_err "git check: '$hook' is no git hook (pre-commit, commit-msg, pre-push)"
  [[ "$hook" == pre-commit ]] || declare -F "cli_git_check_${hook//-/_}" >/dev/null || return 0
  declare -F anfs_validate_hook >/dev/null || source "${BASH_SOURCE[0]%/*}/validate.sh"
  anfs_validate_hook "$hook" "$@"
}

# --- validate --staged and --at (lib/anfs/validate.sh) -------------------------------------------

# The records of kind <noun> (the running tool's) as git's index holds them (no <rev>: those the
# index changes) or as commit <rev> does (every one), each whole, in a temp tree: ANFS_GIT_TREE (the
# tree; the caller removes it), ANFS_GIT_RECORDS (each record's path in it: a resource's folder, a
# record's file), ANFS_GIT_DIR (the repository: the current directory's, --repo's when the command
# has it). The index's: added, changed and renamed records, and a resource whose folder keeps files
# when one of its own goes (its manifest deleted alone); one removed whole has nothing to
# validate. [name...]: those records alone (a name, or <org>/<name>: its name). A noun no kind of
# the tool's has: none.
# Usage: anfs_git_tree <noun> [<rev>] [name...]
anfs_git_tree() {
  local noun="$1" rev="${2:-}" n kind="" rules="" line d="${CLI_OPT[repo]:-.}"
  shift; (( $# == 0 )) || shift
  local -a names=("$@")
  ANFS_GIT_RECORDS=() ANFS_GIT_TREE=""
  ANFS_GIT_DIR=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) ||
    anfs_die "validate: $(anfs_display "$(cd "$d" 2>/dev/null && pwd || echo "$d")") is in no git repository"
  [[ -z "$rev" ]] || git -C "$ANFS_GIT_DIR" rev-parse -q --verify "$rev^{commit}" >/dev/null ||
    anfs_die_next "${CLI_TOOL:-anfs} git history list" "validate --at $rev: no such commit in $(anfs_display "$ANFS_GIT_DIR")"
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    [[ "${ANFS_KIND_NOUN[$n]}" == "$noun" && "${ANFS_KIND_TOOL[$n]}" == "${CLI_TOOL:-}" && "${ANFS_KIND_CLASS[$n]}" != state ]] && kind="$n"
  done
  [[ -n "$kind" ]] || return 0
  _ANFS_GIT_PREFIX=""
  anfs_git_scope || return 0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    # the fourth field, the kind (not read: a tab is IFS white space, so a record kind's empty
    # strip, the second, would move it)
    n="${line#*$'\t'*$'\t'*$'\t'}" n="${n%%$'\t'*}"
    [[ "$n" != "$kind" ]] || rules+="$line"$'\n'
  done <<< "$_ANFS_GIT_RULES"
  [[ -n "$rules" ]] || return 0
  local -a roots=() res=()
  local root r t keep w
  # each path's record, and its root: a resource's folder, else the file (S TAB path on stdin: A
  # a path there, D one gone, which counts for a resource only)
  while IFS=$'\t' read -r t root r; do
    [[ -n "$root" ]] || continue
    if (( ${#names[@]} )); then
      keep=false
      for w in "${names[@]}"; do [[ "$r" != "$w" && "$r" != "${w#*/}" ]] || keep=true; done
      $keep || continue
    fi
    roots+=("$root") res+=("$t")
  done < <(_anfs_git_tree_paths "$rev" |
    ANFS_GIT_RULES_="$rules" awk -F '\t' "$_ANFS_GIT_AWK_RECORD"'
      BEGIN { loadrules() }
      { r = record($2); if (r == "" || ($1 == "D" && !res)) next
        root = res ? substr($2, 1, length(rstrip[RI]) + length(r)) : $2
        if (!(root in seen)) { seen[root] = 1; print (res ? "d" : "f") "\t" root "\t" r } }')
  (( ${#roots[@]} )) || return 0
  ANFS_GIT_TREE=$(mktemp -d "${TMPDIR:-/tmp}/anfs-staged.XXXXXX")
  ANFS_GIT_TREE=$(cd -P "$ANFS_GIT_TREE" && pwd -P)
  local i ok=true
  if [[ -n "$rev" ]]; then
    git -C "$ANFS_GIT_DIR" archive --format=tar "$rev" -- "${roots[@]}" 2>/dev/null | tar -x -C "$ANFS_GIT_TREE" 2>/dev/null || ok=false
  else
    for i in "${!roots[@]}"; do
      if [[ "${res[$i]}" == d ]]; then
        git -C "$ANFS_GIT_DIR" ls-files -z -- "${roots[$i]}/"
      else
        printf '%s\0' "${roots[$i]}"
      fi
    done | git -C "$ANFS_GIT_DIR" checkout-index --prefix="$ANFS_GIT_TREE/" -z --stdin 2>/dev/null || ok=false
  fi
  $ok || { rm -rf -- "$ANFS_GIT_TREE"; ANFS_GIT_TREE=""; anfs_die "validate: git could not read ${rev:-the index}"; }
  # a resource removed whole has no folder in the tree: nothing to validate; a record of a kind
  # Quire types (its quire:), only the files whose front matter says it (a store's records share
  # one directory: FORMAT.md 1)
  local q="${ANFS_KIND_QUIRE[$kind]:-}"
  for root in "${roots[@]}"; do
    [[ -e "$ANFS_GIT_TREE/$root" ]] || continue
    [[ -z "$q" || -d "$ANFS_GIT_TREE/$root" ]] || anfs_git_is_quire "$ANFS_GIT_TREE/$root" "$q" || continue
    ANFS_GIT_RECORDS+=("$ANFS_GIT_TREE/$root")
  done
}

# 0 when file <file>'s front matter says Quire's <type>[/<kind>] (its type: and kind: keys; a
# type that is the kind, Quire 2's type: unit, too). Usage: anfs_git_is_quire <file> <type[/kind]>
anfs_git_is_quire() {
  LC_ALL=C awk -v Q="$2" '
    NR == 1 { if ($0 !~ /^---[ \t\r]*$/) exit 1; next }
    /^(---|\.\.\.)[ \t\r]*$/ { exit }
    /^(type|kind)[ \t]*:/ { k = $0; sub(/[ \t]*:.*/, "", k); v = $0; sub(/^[^:]*:[ \t]*/, "", v)
      sub(/[ \t\r]*(#.*)?$/, "", v); gsub(/^["\047]|["\047]$/, "", v); F[k] = v }
    END { t = Q; k = ""; if (index(Q, "/")) { t = substr(Q, 1, index(Q, "/") - 1); k = substr(Q, index(Q, "/") + 1) }
      if (F["type"] == t && (k == "" || F["kind"] == k)) exit 0
      if (k != "" && F["type"] == k) exit 0
      exit 1 }' "$1"
}

# The paths anfs_git_tree maps: S TAB path a line (A: there, D: gone); the index's changes, or every
# path of <rev>
_anfs_git_tree_paths() {
  if [[ -n "$1" ]]; then
    git -C "$ANFS_GIT_DIR" ls-tree -r --name-only -z "$1" 2>/dev/null | tr '\0' '\n' | sed 's/^/A\t/'
  else
    git -C "$ANFS_GIT_DIR" diff --cached --name-only --diff-filter=ACMR -z 2>/dev/null | tr '\0' '\n' | sed 's/^/A\t/'
    git -C "$ANFS_GIT_DIR" diff --cached --name-only --diff-filter=D -z 2>/dev/null | tr '\0' '\n' | sed 's/^/D\t/'
  fi
}

# The installed tools whose kinds' files the index changes, one a line, by name (the pre-commit
# hook's: lib/anfs/git-hooks/run calls each one's git check pre-commit, so a commit of no tool's
# records runs none). The kinds register's tools, every one's rules in one awk over the index's
# paths. Usage: anfs_git_validators
anfs_git_validators() {
  local n t rules="" top
  local -A tools=() kt=()
  top=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  anfs_kinds_load 2>/dev/null || return 0
  for n in "${ANFS_KINDS[@]}"; do
    t="${ANFS_KIND_TOOL[$n]}"
    [[ -n "$t" && -z "${tools[$t]:-}" ]] || continue
    tools[$t]=1
    _ANFS_GIT_PREFIX=""
    anfs_git_scope "$t" || continue
    rules+="$_ANFS_GIT_RULES"
  done
  for n in "${ANFS_KINDS[@]}"; do kt[$n]="${ANFS_KIND_TOOL[$n]}"; done
  [[ -n "$rules" ]] || return 0
  while IFS= read -r n; do
    [[ -n "$n" && -n "${kt[$n]:-}" ]] && printf '%s\n' "${kt[$n]}"
  done < <(git -C "$top" diff --cached --name-only --diff-filter=ACMRD -z 2>/dev/null | tr '\0' '\n' |
    ANFS_GIT_RULES_="$rules" awk "$_ANFS_GIT_AWK_RECORD"'
      BEGIN { loadrules() }
      { if (record($0) != "" && !(rkind[RI] in hit)) { hit[rkind[RI]] = 1; print rkind[RI] } }') | sort -u
}

# The kinds whose records commit <rev> of the repository at <dir> holds, one a line: <noun> TAB
# <tool>, in the register's order (the release gate's: vrm gate runs each one's `<tool> validate
# <noun> --at <rev> --repo <dir>`). The same rules as anfs_git_validators, over the commit's tree.
# Usage: anfs_git_kinds_at <dir> <rev>
anfs_git_kinds_at() {
  local dir="$1" rev="$2" n t rules=""
  local -A tools=() hit=()
  anfs_kinds_load 2>/dev/null || return 0
  for n in "${ANFS_KINDS[@]}"; do
    t="${ANFS_KIND_TOOL[$n]}"
    [[ -n "$t" && -z "${tools[$t]:-}" ]] || continue
    tools[$t]=1
    _ANFS_GIT_PREFIX=""
    anfs_git_scope "$t" || continue
    rules+="$_ANFS_GIT_RULES"
  done
  [[ -n "$rules" ]] || return 0
  while IFS= read -r n; do
    [[ -z "$n" ]] || hit[$n]=1
  done < <(git -C "$dir" ls-tree -r --name-only -z "$rev" 2>/dev/null | tr '\0' '\n' |
    ANFS_GIT_RULES_="$rules" awk "$_ANFS_GIT_AWK_RECORD"'
      BEGIN { loadrules() }
      { if (record($0) != "" && !(rkind[RI] in hit)) { hit[rkind[RI]] = 1; print rkind[RI] } }')
  for n in "${ANFS_KINDS[@]}"; do
    [[ -z "${hit[$n]:-}" ]] || printf '%s\t%s\n' "${ANFS_KIND_NOUN[$n]}" "${ANFS_KIND_TOOL[$n]}"
  done
}

# --- For the tools' hooks ------------------------------------------------------------------------

# The version (a manifest's top-level version:) of each <rev>:<path> on stdin, a line each, in
# order; empty for a file not there or with none. Two git cat-files for all of them: the blobs'
# names, then each blob once (a manifest's blob is the same at most commits).
# Usage: ... | anfs_git_blob_versions <repo dir>
# shellcheck disable=SC2016
anfs_git_blob_versions() {
  local dir="$1" oids
  oids=$(git -C "$dir" cat-file --batch-check='%(objectname) %(objecttype)' 2>/dev/null)
  LC_ALL=C awk 'NR == FNR { if (!($1 in ver)) ver[$1] = $2; next }
    { print ($2 == "blob" ? ver[$1] : "") }' \
    <(LC_ALL=C awk '$2 == "blob" && !seen[$1]++ { print $1 }' <<< "$oids" | git -C "$dir" cat-file --batch 2>/dev/null |
      LC_ALL=C awk '
      function val(s) { sub(/^version:[ \t]*/, "", s); sub(/[ \t]+#.*$/, "", s); gsub(/["\047]/, "", s); sub(/[ \t\r]+$/, "", s); return s }
      state == 0 { oid = $1; size = $3 + 0; got = 0; ver = ""; if (size == 0) { print oid " "; state = 2 } else state = 1; next }
      state == 1 {
        if (ver == "" && $0 ~ /^version:/) ver = val($0)
        got += length($0) + 1
        if (got >= size) { print oid " " ver; state = (got > size ? 0 : 2) }
        next
      }
      state == 2 { state = 0 }') <(printf '%s\n' "$oids")
}

# History list's cells for a resource kind's version: VERSION (each record's manifest at the
# commit) and was (at its parent), - for none, aligned with RECORDS. <template>: the manifest's
# path, %s the record (packages/%s/package.yml). Base rows on stdin (cli_git_history_cells').
# Usage: anfs_git_version_cells <template>
anfs_git_version_cells() {
  local rows
  rows=$(cat)
  [[ -n "$rows" ]] || return 0
  # shellcheck disable=SC2016
  LC_ALL=C awk -F "$ANFS_US" -v OFS="$ANFS_US" 'NR == FNR { v[FNR] = $0; next }
    { n = split($5, r, " "); a = ""; b = ""
      for (i = 1; i <= n; i++) { k++; x = v[2 * k - 1]; y = v[2 * k]
        a = a (i > 1 ? " " : "") (x == "" ? "-" : x); b = b (i > 1 ? " " : "") (y == "" ? "-" : y) }
      print a, b }' \
    <(LC_ALL=C awk -F "$ANFS_US" -v t="$1" '{ n = split($5, r, " ")
        for (i = 1; i <= n; i++) { p = sprintf(t, r[i]); print $6 ":" p; print $6 "^:" p } }' <<< "$rows" |
      anfs_git_blob_versions "$ANFS_GIT_DIR") - <<< "$rows"
}

# History show's summary for a resource kind's version: "version <was> → <now>" when the commit
# changed it, else nothing (REPLY empty: how many files). Usage: anfs_git_version_summary
# <template> <record> <sha>
anfs_git_version_summary() {
  local p v w
  # shellcheck disable=SC2059 # the template is the caller's path, %s the record
  p=$(printf "$1" "$2")
  { read -r v; read -r w; } < <(printf '%s:%s\n%s^:%s\n' "$3" "$p" "$3" "$p" | anfs_git_blob_versions "$ANFS_GIT_DIR")
  REPLY=""
  [[ "$v" == "$w" ]] || REPLY="version ${w:-none} → ${v:-none}"
}

# The installed tools that check at <hook> (their package.yml's meta: {git: {checks: [...]}}),
# one a line, by name: from ppm list --meta git.checks, cached in $ANFS_STATE_HOME/git/checks and
# read again as the kinds register's cache is (kinds.sh: an install, an upgrade, a removal, a
# package.yml changed). _ANFS_GIT_CHECKERS (tests): "<tool>:<hook>,<hook> ..." in its place.
# Usage: anfs_git_checkers <hook>
anfs_git_checkers() {
  local hook="$1" cache t hooks line
  if [[ -n "${_ANFS_GIT_CHECKERS+x}" ]]; then
    for t in $_ANFS_GIT_CHECKERS; do
      [[ ",${t#*:}," != *",$hook,"* ]] || printf '%s\n' "${t%%:*}"
    done
    return 0
  fi
  cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/git/checks"
  _anfs_kinds_fresh "$cache" && [[ -f "$cache" ]] || _anfs_git_checkers_build "$cache" || return 0
  while IFS=' ' read -r t hooks; do
    [[ -n "$t" && "$t" != \#* ]] || continue
    [[ " $hooks " != *" $hook "* ]] || printf '%s\n' "$t"
  done < "$cache"
}

# The cache: a #watch line for each installed package's package.yml, then <tool> <hook>... a line
_anfs_git_checkers_build() {
  local cache="$1" json f
  mkdir -p "${cache%/*}" 2>/dev/null || return 1
  _anfs_kinds_ppm || return 1
  [[ -x "${_ANFS_DISTRO_BIN:-}/ppm" ]] || return 1
  json=$(ANFS_LOG=off ANFS_JSON= "$_ANFS_DISTRO_BIN/ppm" list --meta git.checks --json </dev/null 2>/dev/null) || return 1
  {
    while IFS= read -r f; do
      [[ -z "$f" ]] || printf '#watch %s\n' "$f"
    done < <(ppm_installed_manifests)
    [[ "$json" == *[![:space:]]* && "$json" != "[]" ]] ||
      { printf '# none\n'; exit 0; }
    printf '%s' "$json" | yq -p json -r '.[] | select(.status == "installed" or .status == "outdated")
      | (.package | sub("^.*/"; "")) + " " + ((.value | from_json) as $v | [$v] | flatten | join(" "))' 2>/dev/null
  } > "$cache.$$" 2>/dev/null || { rm -f "$cache.$$"; return 1; }
  mv "$cache.$$" "$cache"
}
