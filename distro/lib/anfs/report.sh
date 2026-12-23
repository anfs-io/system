#!/usr/bin/env bash
# anfs: `anfs bug`, a bug in an anfs tool as an issue in markdown, created where the machine says
#
#   anfs bug [new] --title T [--package PKG] [--expected TEXT] [--actual TEXT] [--steps TEXT]
#                     [--body-file F|-] [-n] [-y]      build it, create it, print its id
#   anfs bug diag                                    the diagnostics block only
#   anfs bug check                                   can this machine create one: CHECK STATUS DETAIL
#   anfs bug status <id>                             open, fixed or available (exit 0, 1, 1; 2 unknown)
#   anfs bug list [id...] [--status=S] [--package=PKG]   BUG STATUS PACKAGE TITLE AGE of where they are created
#   anfs bug show <id> [--host H]                    the report (the record; GitHub: the issue;
#                                                       created on another host: from its event)
#   anfs bug close <id> --commit SHA [--source S] [--reason T]  the fix: recorded, closed
#   anfs bug close <id> --reason TEXT                closed with no fix (not a bug; anfsd's)
#   anfs bug reopen <id> [--reason TEXT]             open again
#   anfs bug note <id> --body-file F|-               a note added (anfsd's post-merge: failed again)
#   anfs bug wait <id> [--timeout S]                 until available (0) or the timeout (1), on events
#   anfs bug __sink [--commit]                       plumbing: render one report.* event (stdin), commit it
#
# WHERE IT GOES is ANFS_REPORT_TO (anfs.env; a machine's in anfs.local.env), never the caller's
# choice: `github` (the default) or a file (a leading ~/ is $HOME; it must then be absolute).
#   github  the owner source's origin names the repo: the source that holds the package --package
#           names (<org>/<name>: whichever of the organisation's sources has it), else core's;
#           duplicates are searched (gh issue list) and shown, then gh issue create after a yes
#           (-y). The id is <owner>/<repo>#<number>. A non-GitHub origin is an error that says to
#           set ANFS_REPORT_TO to a file. The issue is the record.
#   a file  THE RECORD is $ANFS_STATE_HOME/reports/<space id>/<id>.md (the space around the file,
#           `machine` when none): `## <id> <title>`, `Status: open`, the body, made exclusively
#           (set -C) as the next free r-<YYYYMMDD>-<n> of that space (its records and the file's
#           headings both counted), so two sinks or two writers in one space never share an id.
#           THE FILE is a view of the records: anfsd's consumer anfsd-sink-report runs
#           `anfs bug __sink` with each report.* event, which appends a record whose
#           `## <id> ` heading is not there yet (report.created) or rewrites that section's Status
#           line from the record (report.closed), or the whole section from it (report.noted),
#           under a mkdir lock beside the file. When anfsd is
#           not running (no live pid in anfsd.pid) or events are off, `new` and `close` render
#           themselves; the render is idempotent, so a daemon that comes up later changes nothing.
#           A section written before the records (no record) becomes its record at its first
#           status, close, reopen or note; a record under another scope's directory (the
#           space's id changed) is moved into this scope's then too.
#   a file in a docs store (dsm's format 2: its .anfs/store.yml, or items/ and units/ around
#           the file; BACKLOG.md there is a stub): the record as above, but the view is an item
#           of the store (items/<id>-<slug>.md, kind bug), never the file, and only the hub of a
#           bus (or a host alone) writes it: a leaf's reports reach the hub as events. `list`
#           reads the store's items (dsm list). See "a docs store as the target" below.
#
# EVENTS (lib/anfs/events.sh): `new` logs report.created (data: package, <org>/<name>, and source,
# the id of the source that holds it, e.g. anfs/kernel: an organisation's sources share its
# namespace, so a dispatch rule tells their packages apart by source; title, to, and repo for
# GitHub; for a file's report also summary, its text without the diagnostics, cut to at most
# 2048 bytes as JSON, and summary_cut=true when it was cut: spec 0.50.0's REGISTRY; item, the dsm id,
# when it is a docs store's item: new makes it first, anfs-6o1zb), `close` report.closed (data: commit, source, reason), `reopen` report.reopened
# (data: reason) and `note` report.noted, into the file's space, or the machine
# scope for GitHub; -n logs nothing. `wait` waits on events: it reads the state once, then
# follows the report's scope and the machine scope and reads it again only on this report's
# report.closed or a source.updated (anfs source update logs one per source whose HEAD moved): one
# git merge-base per event, none per tick. The bare form of waiting for the close:
#   wsm event ls -f --once --type report.closed --subject <id>
#
# THE FIX. `close` records the commit: the record's Status line becomes `Status: fixed in
# <source> <sha> (<date>)`, with a reason `Status: fixed in <source> <sha>: <reason> (<date>)`
# (then the file's, by the render); on GitHub a comment `Fixed in <source> <sha>` and gh issue
# close. `close --reason` without a commit closes it with no fix (anfsd does for a run's verdict
# not-a-bug, or already-fixed naming no commit): `Status: closed: <reason> (<date>)`; on GitHub a
# comment `Closed: <reason>` and gh issue close --reason "not planned". `reopen` puts `Status:
# open` back (report.reopened; on GitHub a comment `Reopened: <reason>` and gh issue reopen).
# `note` adds text to a report in any state (anfsd's post-merge run: the same tests failed again on
# a later commit): the record gets `### Note (<date>)` and the text at its end; on GitHub an issue
# comment.
# `status` reads the record, and is
#   open       not closed
#   closed     closed with no fix (close --reason, no commit)
#   fixed      closed, and the commit is not (yet) in this machine's checkout of the source
#   available  the commit is an ancestor of HEAD in the source's live checkout
#              (sources.sh's gitsrc_dir_reply), or with ANFS_WORK in the job's worktree of it
#
# ANOTHER HOST'S REPORT (remote-agents/03). A file's record is on the host that created it, and an
# id is unique per host and space. When the bus joins hosts, a hub's log holds every host's events
# (each event names its host), and a leaf's holds the hub's: `show <id> --host H`, or `show <id>`
# with no record here, reads the report.created of that id (and host) from this host's log and prints
# it from its data (title, package, the summary; its status from the report.closed and
# report.reopened that followed), naming where the whole record is. No ssh and no bus call: the
# event is in the files. Two hosts' reports with one id and no --host: an error naming the hosts.
#
# THE LIST. `list` (ls) reads where ANFS_REPORT_TO keeps them, read-only. A file: its `## r-<date>-<n>`
# entries in file order, each one's state judged as `status` does (from its record; an entry
# created before the records, from the file's own Status line), PACKAGE from its `Package:` line,
# AGE in days from the id's date. github: one gh issue list on the repo of the source the
# --package filter names (a package: its source; <org>/<glob>: that organisation's default
# source; core's by default),
# the newest 100, oldest first, each issue's state and `Fixed in` comment judged the same way, AGE
# from its creation; --status=open asks gh for the open ones only. The filters, patterns and
# --sort are the standard list flags (cli_cmd --table, lib/anfs/cli.sh).
#
# Another tool's state is read as files: ppm's trackers ($PPM_STATE_HOME/installed/<src>/<pkg>.yml),
# as onboard.sh does; running ppm would fail when ppm is what is broken.
#
# Functions only, the bash floor. Needs paths.sh, log.sh, cli.sh, table.sh, sources.sh and
# config.sh (check's FROM), which anfs sources; platform.sh (diag), skill.sh (check's skill row)
# and events.sh (the space around the file, wait) are sourced here when a command needs them, so a
# tab press does not pay for them.

ANFS_REPORT_SKILL=anfs-bug-report

# Source a sibling library for the one command that needs it
_anfs_report_need() {
  declare -F "$1" >/dev/null && return 0
  # shellcheck source=/dev/null
  source "$ANFS_LIB_DIR/$2"
}

anfs_report_cli() {
  cli_group bug "Report a bug in an anfs tool, and follow it until it is fixed

Report a bug in an anfs tool, where ANFS_REPORT_TO says (github or a file),
and follow it until the fix is here" --default new
  cli_cmd "bug new" "Create a report and print its id

Build the report (title, expected, actual, steps, and the diagnostics),
create it, and print its id. No sub-command: these options go here" \
    --opt "--package PACKAGE: The package it is about (<org>/<name>, or an installed name); the source holding it owns it (default anfs/kernel). report.created's data has package and source (anfs/kernel)" \
    --opt "--title TEXT: One line" \
    --opt "--expected TEXT: What was expected" \
    --opt "--actual TEXT: What happened" \
    --opt "--steps TEXT: The steps to reproduce" \
    --opt "--body-file FILE: More text, placed first (- reads stdin)" \
    --opt "-n --dry-run: Print the report and where it would go; file nothing (no gh call)" \
    --opt "-y --yes: Do not ask before creating it on GitHub"
  cli_cmd "bug diag" "Print the diagnostics block only

Print the diagnostics block only: versions, sources, packages, the log's failures" --grant read --result text
  cli_cmd "bug check" "Can this machine create a report

Can this machine create a report: one ok or fail row per item; exit 1
when one fails" --table "CHECK:check STATUS:status DETAIL:detail" --grant read
  cli_cmd "bug status" "A report's status: open, fixed or available

open, fixed (not yet in this host's checkout) or available; exit 0
when available, 1 otherwise, 2 for an unknown id" --arg "id" --detail text --grant read
  cli_cmd "bug list" "The reports: BUG STATUS PACKAGE TITLE AGE

The reports where ANFS_REPORT_TO keeps them: BUG STATUS PACKAGE TITLE AGE,
STATUS as report status says. A file: its entries in order (AGE in days, from the
id). github: the issues of the package's source repo (gh issue list, read-only,
the newest 100), oldest first. --package=PKG (<org>/<name>, or a name): on the
repo of the source holding it (default anfs/kernel's); --status=open: only the open ones" --alias ls \
    --table "BUG:id STATUS:status PACKAGE:package TITLE:title AGE:age" --grant read
  # a document as written (detail.sh's exempt): the record, or gh's issue view
  cli_cmd "bug show" "Print a report: its record (a file's), or the GitHub issue

Print a report: its record (a file's), or the GitHub issue. A report created on
another host (a bus joining hosts): from its report.created event in this host's
log (the title, package and summary; the diagnostics stay on that host)" \
    --opt "--host HOST: The host it was created on (default: this one, else the one whose event names it)" \
    --arg "id" --detail text --grant read
  cli_cmd "bug close" "Record the commit that fixes a report and close it

Record the commit that fixes a report and close it; with --reason and no
commit, close it with no fix (not a bug)" \
    --opt "--commit SHA: The fix" \
    --opt "--source SOURCE: The source the commit is in, its id (default: the report's repo's, or anfs/kernel)" \
    --opt "--reason TEXT: Why, one line (required without --commit)" \
    --arg "id"
  cli_cmd "bug reopen" "Open a closed report again (a close that was wrong)" \
    --opt "--reason TEXT: Why, one line" --arg "id"
  cli_cmd "bug note" "Add a note to a report

Add a note to a report: a file's record gets it at its end, under a
dated heading; github: an issue comment" \
    --opt "--body-file FILE: The note (- reads stdin)" --arg "id"
  cli_cmd "bug wait" "Wait until a report's fix is available here

Wait until the fix is available here (exit 0), or the timeout (1); 2 for
an unknown id. Waits on events: the state is read again on the report's
report.closed and on each source.updated (anfs source update), never on a
timer. A GitHub issue closed by hand is seen at the next source.updated.
The bare form: wsm event ls -f --once --type report.closed --subject <id>" \
    --opt "--timeout SECS: Give up after this long (default 3600)" \
    --arg "id"
}

# The installed packages' names, for --package (file names only)
complete_package() {
  local t
  for t in "${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}"/installed/*/*.yml; do
    [[ -f "$t" ]] || continue
    t="${t%.yml}"
    printf '%s\n' "${t#*/installed/}"
  done
}

# --- Where it goes --------------------------------------------------------------------------

# ANFS_REPORT_TO into _R_TO (github, file) and _R_FILE; 1 with _R_WHY when the value is neither
_anfs_report_dest_try() {
  local v="${ANFS_REPORT_TO:-github}"
  _R_TO="" _R_FILE="" _R_WHY=""
  if [[ "$v" == github ]]; then _R_TO=github; return 0; fi
  anfs_conf_expand "$v"
  if [[ "$REPLY" != /* ]]; then
    _R_WHY="ANFS_REPORT_TO is '$v': github or an absolute path (anfs config set ANFS_REPORT_TO=~/bugs.md)"
    return 1
  fi
  _R_TO=file _R_FILE="$REPLY"
}

_anfs_report_dest() { _anfs_report_dest_try || anfs_die "$_R_WHY"; }

# owner/repo of a GitHub URL into REPLY; 1 for any other
anfs_report_gh_repo() {
  local r
  case "$1" in
    git@github.com:*)                  r="${1#git@github.com:}" ;;
    ssh://git@github.com/*)            r="${1#ssh://git@github.com/}" ;;
    https://github.com/*|http://github.com/*) r="${1#*://github.com/}" ;;
    *) return 1 ;;
  esac
  r="${r%/}" r="${r%.git}"
  [[ "$r" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || return 1
  REPLY="$r"
}

# Source <id>'s GitHub repo into REPLY; 1 with _R_WHY when it has none (after gitsrc_collect)
_anfs_report_source_repo() {
  local id="$1" url dir
  _R_WHY=""
  gitsrc_dir_reply "$id"; dir="$REPLY"
  url=$(git -C "$dir" remote get-url origin 2>/dev/null) || url=""
  if [[ -z "$url" ]]; then
    _R_WHY="$id has no origin ($(anfs_display "$dir") is not a clone): set ANFS_REPORT_TO to a file (anfs config set ANFS_REPORT_TO=~/bugs.md)"
    return 1
  fi
  anfs_report_gh_repo "$url" && return 0
  _R_WHY="$id's origin ($url) is not on GitHub: set ANFS_REPORT_TO to a file (anfs config set ANFS_REPORT_TO=~/bugs.md)"
  return 1
}

# True when <id> is a source's id (<org>/<label>)
_anfs_report_is_source() {
  local n
  for n in ${GITSRC_NAMES[@]+"${GITSRC_NAMES[@]}"}; do [[ "$n" != "$1" ]] || return 0; done
  return 1
}

# True when <org> is an organisation with a source
_anfs_report_is_org() {
  local i
  for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
    [[ "${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}" != "$1" ]] || return 0
  done
  return 1
}

# core's source id (anfs/kernel): ANFS_CORE_DIR's path in the sources' directory (paths.sh)
_anfs_report_core() {
  REPLY="${ANFS_CORE_DIR#"$ANFS_SOURCES_HOME"/}"
}

# The source of organisation <org> holding packages/<name>, into REPLY; 1 for none, and a die
# when two of its sources hold it (refused, as every lookup refuses it)
_anfs_report_pkg_source() {
  local i hit=""
  REPLY=""
  for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
    [[ "${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}" == "$1" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    [[ -d "$REPLY/packages/$2" ]] || continue
    [[ -z "$hit" ]] || anfs_die "--package $1/$2: defined by two of $1's sources, $hit and ${GITSRC_NAMES[$i]}: refused until one of them drops it"
    hit="${GITSRC_NAMES[$i]}"
  done
  REPLY="$hit"
  [[ -n "$hit" ]]
}

# --package into _R_SOURCE (the owner: the id of the source holding it, anfs/kernel) and _R_PKG
# (<org>/<name>; empty for none). A bare name: the first organisation, in priority order, that has
# it installed (ppm's tracker installed/<org>/<name>.yml), else that has it
_anfs_report_owner() {
  local p="$1" i o dir="${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}/installed"
  local -a orgs=()
  local -A seen=()
  _anfs_report_core; _R_SOURCE="$REPLY" _R_PKG=""
  [[ -n "$p" ]] || return 0
  if [[ "$p" == */* ]]; then
    o="${p%%/*}"
    [[ "$p" != */*/* ]] || anfs_die "--package $p: a package is <org>/<name>"
    _anfs_report_is_org "$o" || anfs_die "--package $p: no organisation $o (anfs source list)"
    _anfs_report_pkg_source "$o" "${p#*/}" || anfs_die "--package $p: none of $o's sources has it (ppm list)"
    _R_SOURCE="$REPLY" _R_PKG="$p"
    return 0
  fi
  for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
    o="${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}"
    [[ -z "${seen[$o]:-}" ]] || continue
    seen[$o]=1 orgs+=("$o")
  done
  for o in ${orgs[@]+"${orgs[@]}"}; do
    [[ -f "$dir/$o/$p.yml" ]] || continue
    _anfs_report_pkg_source "$o" "$p" || continue
    _R_SOURCE="$REPLY" _R_PKG="$o/$p"
    return 0
  done
  for o in ${orgs[@]+"${orgs[@]}"}; do
    _anfs_report_pkg_source "$o" "$p" || continue
    _R_SOURCE="$REPLY" _R_PKG="$o/$p"
    return 0
  done
  anfs_die "--package $p: not installed and in no source (ppm list)"
}

# --- The diagnostics ------------------------------------------------------------------------

_anfs_report_os_version() {
  if [[ "$OSTYPE" == darwin* ]]; then
    command -v sw_vers >/dev/null && printf 'macOS %s' "$(sw_vers -productVersion 2>/dev/null)"
  else
    local f="${PPM_OS_RELEASE:-/etc/os-release}"
    [[ -r "$f" ]] && (. "$f" && printf '%s' "${PRETTY_NAME:-}")
  fi
  return 0
}

# The log's recent failures: the last 10 of an error line, or a failed run's start and end lines
_anfs_report_log_failures() {
  anfs_log_file || return 0
  [[ -f "$ANFS_LOG_FILE" ]] || return 0
  awk '
    $3 == "start:" { start[$4] = $0; next }
    $3 == "error:" { e[n++] = $0; next }
    $3 == "end:" && $5 != "0" { e[n++] = (($4 in start) ? start[$4] "\n" : "") $0 }
    END { for (i = (n > 10 ? n - 10 : 0); i < n; i++) print e[i] }
  ' "$ANFS_LOG_FILE" 2>/dev/null || true
}

anfs_report_diag() {
  local v s dir commit t name failures
  _anfs_report_need platform platform.sh
  [[ -n "${CLI_VERSION:-}" ]] || cli_package_version
  echo "### Diagnostics"
  echo
  echo "- anfs: ${CLI_VERSION:-unknown}"
  [[ -z "${ANFS_WORK:-}" ]] || echo "- ANFS_WORK: $ANFS_WORK (a job's code)"
  v=$(_anfs_report_os_version)
  echo "- platform: $(platform) ($(uname -sr), $(uname -m)${v:+; $v})"
  echo "- bash: $BASH_VERSION"
  ! command -v git >/dev/null || { v=$(git --version 2>/dev/null) && echo "- git: ${v#git version }"; } || true
  ! command -v podman >/dev/null || { v=$(podman --version 2>/dev/null) && echo "- podman: ${v#podman version }"; } || true
  gitsrc_collect
  if (( ${#GITSRC_NAMES[@]} )); then
    printf '\nSources:\n\n| Source | Commit | Status |\n| --- | --- | --- |\n'
    for s in "${GITSRC_NAMES[@]}"; do
      gitsrc_dir_reply "$s"; dir="$REPLY"
      commit=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null) || commit="-"
      printf '| %s | %s | %s |\n' "$s" "$commit" "$(anfs_repo_status "$dir")"
    done
  fi
  local -a rows=()
  for t in "${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}"/installed/*/*.yml; do
    [[ -f "$t" ]] || continue
    name="${t%.yml}" name="${name#*/installed/}" v="-"
    while IFS= read -r s; do
      [[ "$s" == version:* ]] || continue
      v="${s#version:}" v="${v//[ \"\']/}"
      break
    done < "$t"
    rows+=("| $name | $v |")
  done
  if (( ${#rows[@]} )); then
    printf '\nInstalled packages:\n\n| Package | Version |\n| --- | --- |\n'
    printf '%s\n' "${rows[@]}"
  fi
  failures=$(_anfs_report_log_failures)
  if [[ -n "$failures" ]]; then
    printf '\nRecent failures in the log (%s):\n\n```\n%s\n```\n' "$(anfs_display "$ANFS_LOG_FILE")" "$failures"
  fi
}

cmd_bug_diag() {
  local out
  out=$(anfs_report_diag)
  if anfs_json_on; then anfs_result diagnostics "$out"; else printf '%s\n' "$out"; fi
}

# --- new ------------------------------------------------------------------------------------

# The body: the package, the body file's text, the sections given, the diagnostics
_anfs_report_body() {
  local text="$1" o h
  [[ -z "$_R_PKG" ]] || printf 'Package: `%s`\n\n' "$_R_PKG"
  [[ -z "$text" ]] || printf '%s\n\n' "$text"
  for o in expected actual steps; do
    [[ -n "${CLI_OPT[$o]:-}" ]] || continue
    case "$o" in
      expected) h="What was expected" ;;
      actual)   h="What happened" ;;
      steps)    h="Steps to reproduce" ;;
    esac
    printf '### %s\n\n%s\n\n' "$h" "${CLI_OPT[$o]}"
  done
  anfs_report_diag
}

# The highest <n> of today's r-<day>-<n> headings in a file, into REPLY (0: none)
_anfs_report_file_max() {
  local day="$1" line n=0
  if [[ -f "$2" ]]; then
    while IFS= read -r line; do
      [[ "$line" =~ ^##\ r-$day-([0-9]+)( |$) ]] || continue
      (( 10#${BASH_REMATCH[1]} <= n )) || n=$(( 10#${BASH_REMATCH[1]} ))
    done < "$2"
  fi
  REPLY="$n"
}

# The records of the reports created into <dir>'s space: REPLY the directory
# ($ANFS_STATE_HOME/reports/<space id>, or reports/machine when no space with an id is around it),
# _R_SCOPE the space id or machine
_anfs_report_records() {
  _anfs_report_need anfs_event_space_at events.sh
  _R_SCOPE=machine
  if anfs_event_space_at "$1" && [[ -n "$ANFS_EV_SID" ]]; then _R_SCOPE="$ANFS_EV_SID"; fi
  REPLY="$ANFS_STATE_HOME/reports/$_R_SCOPE"
}

# The record of <id>, a report of <file>, into REPLY (its path in the file's scope, _R_RDIR that
# scope's directory); 1 when there is none. A record in another scope's directory under reports/
# (the space's id changed, or the file moved to the machine scope: ids are unique by date and number)
# is moved into this one, once, saying so; a section of <file> written before the records (text
# only) becomes its record, once, saying so, with `Status: open` when it had no Status line;
# with a third argument, --records, not (show: a section may be another host's, from its event).
_anfs_report_record_of() {
  local id="$1" file="$2" only="${3:-}" rdir rec f
  _anfs_report_records "${file%/*}"; rdir="$REPLY" _R_RDIR="$REPLY"
  rec="$rdir/$id.md"
  if [[ -f "$rec" ]]; then REPLY="$rec"; return 0; fi
  for f in "$ANFS_STATE_HOME"/reports/*/"$id.md"; do
    [[ -f "$f" ]] || continue
    mkdir -p -- "$rdir" && mv -n -- "$f" "$rec" && [[ -f "$rec" && ! -e "$f" ]] ||
      anfs_die "could not move $(anfs_display "$f") to $(anfs_display "$rdir")"
    anfs_note "$id: its record moved from $(anfs_display "${f%/*}") to $(anfs_display "$rdir")"
    REPLY="$rec"
    return 0
  done
  [[ "$only" != --records ]] || return 1
  _anfs_report_file_status "$file" "$id" || return 1
  mkdir -p -- "$rdir" || anfs_die "cannot make $(anfs_display "$rdir")"
  if ! ( set -C; awk -v id="$id" '
      $0 == "## " id || index($0, "## " id " ") == 1 { in_s = 1; print; next }
      in_s && /^## / { exit }
      in_s { s = s $0 "\n"; if ($0 ~ /^Status: /) st = 1 }
      END {
        sub(/\n+$/, "\n", s)
        if (!st) { printf "\nStatus: open\n"; sub(/^\n+/, "\n", s) }
        printf "%s", s
      }
    ' "$file" > "$rec" ) 2>/dev/null; then
    [[ -f "$rec" ]] || anfs_die "could not write $(anfs_display "$rec")"
  fi
  anfs_note "$id: its record made from its section in $(anfs_display "$file") (created before the records)"
  REPLY="$rec"
}

# The next id for today in <record dir> (and above the headings of <file>), into REPLY; not made
_anfs_report_next_id() {
  local rdir="$1" file="$2" day f n max=0
  printf -v day '%(%Y%m%d)T' -1
  for f in "$rdir"/r-"$day"-*.md; do
    [[ -e "$f" ]] || continue
    n="${f##*-}" n="${n%.md}"
    [[ "$n" =~ ^[0-9]+$ ]] && (( 10#$n > max )) && max=$(( 10#$n ))
  done
  _anfs_report_file_max "$day" "$file"
  (( REPLY <= max )) || max="$REPLY"
  REPLY="r-$day-$(( max + 1 ))"
}

# Make the record: the next free id, created exclusively (set -C), so two writers at once never
# share one; <title> and <body> as the section. The id into REPLY, the file into _R_RECORD
_anfs_report_new_record() {
  local rdir="$1" file="$2" title="$3" body="$4" id i
  mkdir -p -- "$rdir" || return 1
  for (( i = 0; i < 1000; i++ )); do
    _anfs_report_next_id "$rdir" "$file"; id="$REPLY"
    if ( set -C; printf '## %s %s\n\nStatus: open\n\n%s\n' "$id" "$title" "$body" > "$rdir/$id.md" ) 2>/dev/null; then
      REPLY="$id" _R_RECORD="$rdir/$id.md"
      return 0
    fi
    # taken by another writer since: the next one (the files are the counter)
    [[ -e "$rdir/$id.md" ]] || return 1
  done
  return 1
}

# A JSON string, or null for an empty one
_anfs_report_q() { if [[ -n "$1" ]]; then _anfs_json_str "$1"; else printf null; fi; }

# --json's answer of new: one object (duplicates: tab-separated number, state, title, url rows)
_anfs_report_json() {
  local id="$1" repo="$2" file="$3" url="$4" created="$5" dups="$6" report="$7" title="$8" first=true n st ti u
  printf '{"id":'; _anfs_report_q "$id"
  printf ',"to":'; _anfs_report_q "$_R_TO"
  printf ',"repo":'; _anfs_report_q "$repo"
  printf ',"file":'; _anfs_report_q "$file"
  printf ',"url":'; _anfs_report_q "$url"
  printf ',"title":'; _anfs_report_q "$title"
  printf ',"created":%s,"duplicates":[' "$created"
  while IFS=$'\t' read -r n st ti u; do
    [[ -n "$n" ]] || continue
    $first || printf ','
    first=false
    printf '{"number":'; _anfs_json_str "$n"
    printf ',"state":'; _anfs_json_str "$st"
    printf ',"title":'; _anfs_json_str "$ti"
    printf ',"url":'; _anfs_json_str "$u"
    printf '}'
  done <<< "$dups"
  printf '],"report":'; _anfs_json_str "$report"
  printf '}\n'
}

cmd_bug_new() {
  local title="${CLI_OPT[title]:-}" bodyfile="${CLI_OPT[body-file]:-}" dry="${CLI_OPT[dry-run]:-false}"
  local text="" report id repo dups="" tmp url rdir
  [[ -n "$title" ]] || cli_usage_err "--title is required"
  [[ "$title" != *$'\n'* ]] || cli_usage_err "--title is one line"
  [[ -n "${CLI_OPT[expected]:-}${CLI_OPT[actual]:-}${CLI_OPT[steps]:-}$bodyfile" ]] ||
    cli_usage_err "say what happened: --actual, --expected, --steps or --body-file"
  if [[ "$bodyfile" == - ]]; then
    text=$(cat)
  elif [[ -n "$bodyfile" ]]; then
    [[ -f "$bodyfile" ]] || anfs_die "--body-file: no file $bodyfile"
    text=$(< "$bodyfile")
  fi
  gitsrc_collect
  _anfs_report_owner "${CLI_OPT[package]:-}"
  _anfs_report_dest
  report=$(_anfs_report_body "$text")

  if [[ "$_R_TO" == file ]]; then
    _anfs_report_records "${_R_FILE%/*}"; rdir="$REPLY"
    if $dry; then
      _anfs_report_next_id "$rdir" "$_R_FILE"; id="$REPLY"
      if anfs_json_on; then _anfs_report_json "$id" "" "$_R_FILE" "" false "" "$report" "$title"; return 0; fi
      printf '%s\n\n' "$report"
      if _anfs_report_store_at "$_R_FILE"; then
        anfs_info "would be $id, recorded in $(anfs_display "$rdir") and an item of $(anfs_display "$_R_STORE")"
      else
        anfs_info "would be $id, recorded in $(anfs_display "$rdir") and shown in $(anfs_display "$_R_FILE")"
      fi
      return 0
    fi
    mkdir -p "${_R_FILE%/*}" || anfs_die "cannot make $(anfs_display "${_R_FILE%/*}")"
    _anfs_report_new_record "$rdir" "$_R_FILE" "$title" "$report" || anfs_die "could not write the record in $(anfs_display "$rdir")"
    id="$REPLY"
    # a docs store's report is its item, made here before the event (the host that writes the
    # store: not a leaf), so report.created names it (item) for the coordinator it wakes
    local item=""
    if _anfs_report_store_at "$_R_FILE"; then
      _anfs_report_new_item "$id" "$_R_RECORD" "$rdir" && item="$REPLY"
    fi
    _anfs_report_summary "$text" "$title"
    _anfs_report_event_log --at "${_R_FILE%/*}" report.created "$id" ${_R_PKG:+"package=$_R_PKG" "source=$_R_SOURCE"} "title=$title" to=file \
      ${REPLY:+"summary=$REPLY"} ${_R_CUT:+summary_cut=true} ${item:+"item=$item"}
    _anfs_report_store_at "$_R_FILE" || _anfs_report_render_unless_anfsd created "$id" "$_R_RECORD" "$_R_FILE"
    if anfs_json_on; then _anfs_report_json "$id" "" "$_R_FILE" "" true "" "$report" "$title"
    elif _anfs_report_store_at "$_R_FILE"; then anfs_info "$id: created, as an item of $(anfs_display "$_R_STORE")"
    else anfs_info "$id: created in $(anfs_display "$_R_FILE")"
    fi
    return 0
  fi

  _anfs_report_source_repo "$_R_SOURCE" || anfs_die "$_R_WHY"
  repo="$REPLY"
  if $dry; then
    if anfs_json_on; then _anfs_report_json "" "$repo" "" "" false "" "$report" "$title"; return 0; fi
    printf '%s\n\n' "$report"
    anfs_info "would go to: github $repo (an issue; duplicates are searched when it is created)"
    return 0
  fi
  anfs_require gh "brew install gh"
  dups=$(gh issue list --repo "$repo" --state all --search "$title in:title" --limit 10 \
    --json number,state,title,url --jq '.[] | [(.number|tostring), .state, .title, .url] | @tsv') ||
    anfs_die "gh issue list on $repo failed (anfs bug check)"
  if [[ -n "$dups" ]]; then
    {
      echo "possible duplicates on $repo:"
      while IFS=$'\t' read -r n st ti u; do printf '  #%s %s %s %s\n' "$n" "$st" "$ti" "$u"; done <<< "$dups"
    } >&"$(anfs_json_on && echo 2 || echo 1)"
  fi
  anfs_confirm "report creates an issue on $repo: $title" "Create it on $repo?"
  tmp=$(mktemp "${TMPDIR:-/tmp}/anfs-report.XXXXXX")
  printf '%s\n' "$report" > "$tmp"
  if ! url=$(gh issue create --repo "$repo" --title "$title" --body-file "$tmp"); then
    rm -f "$tmp"
    anfs_die "gh issue create on $repo failed"
  fi
  rm -f "$tmp"
  url=$(printf '%s\n' "$url" | grep -E '^https?://' | tail -n 1) || true
  [[ "$url" =~ /issues/([0-9]+)$ ]] || anfs_die "gh issue create gave no issue URL: $url"
  id="$repo#${BASH_REMATCH[1]}"
  _anfs_report_event_log --machine report.created "$id" ${_R_PKG:+"package=$_R_PKG" "source=$_R_SOURCE"} "title=$title" to=github "repo=$repo"
  if anfs_json_on; then _anfs_report_json "$id" "$repo" "" "$url" true "$dups" "$report" "$title"
  else anfs_info "$id: $url"
  fi
}

# --- events (lib/anfs/events.sh) ---------------------------------------------------------------

# The summary report.created carries (spec 0.50.0's REGISTRY), into REPLY: the body file's text and
# the sections given, without the diagnostics; _R_CUT=1 when it was cut so that, as JSON, it takes
# at most 2048 bytes and the whole event stays well under the limit with the stamp's room (3000
# for the title and the summary together). Cut on a character: a UTF-8 sequence is never split.
_anfs_report_summary() {
  local text="$1" title="$2" o h s="" budget n
  _R_CUT=""
  _anfs_report_need _anfs_ev_str events.sh
  [[ -z "$text" ]] || s+="$text"$'\n\n'
  for o in expected actual steps; do
    [[ -n "${CLI_OPT[$o]:-}" ]] || continue
    case "$o" in expected) h="What was expected" ;; actual) h="What happened" ;; steps) h="Steps to reproduce" ;; esac
    s+="### $h"$'\n\n'"${CLI_OPT[$o]}"$'\n\n'
  done
  s="${s%$'\n\n'}"
  # what an event cannot carry (a DEL, a C1 control, bytes that are not UTF-8): no summary, rather
  # than no event
  _anfs_ev_text_ok "$s" || { REPLY=""; _R_CUT=1; return 0; }
  _anfs_ev_str "$title"; n=$(LC_ALL=C; printf '%s' "${#REPLY}")
  budget=$(( 3000 - n ))
  (( budget <= 2048 )) || budget=2048
  (( budget > 0 )) || { REPLY=""; _R_CUT=1; return 0; }
  while :; do
    _anfs_ev_str "$s"; n=$(LC_ALL=C; printf '%s' "${#REPLY}")
    (( n > budget )) || break
    _R_CUT=1
    # cut by the excess in bytes (at least one), then back to a whole character
    s=$(LC_ALL=C; k=$(( ${#s} - (n - budget) - 1 )); (( k > 0 )) || k=0; printf '%s' "${s:0:k}")
    while [[ -n "$s" ]] && ! _anfs_ev_text_ok "$s"; do s=$(LC_ALL=C; printf '%s' "${s:0:${#s}-1}"); done
  done
  REPLY="$s"
}

# report.created and report.closed, into the scope the report is created in: a file's space (the
# nearest space.yml above it), or the machine scope for GitHub. Never fails the command.
_anfs_report_event_log() {
  declare -F anfs_event_log >/dev/null || return 0
  anfs_event_log "$@"
}

# --- the file as a view of the records ---------------------------------------------------------

# anfsd and this host's part on the bus as anfs bus status says them (anfs/anfsd's command; no
# bus here: neither), read once: _R_BUS_PID (anfsd's while it runs, else -) and _R_BUS_ROLE (hub,
# leaf or alone)
_anfs_report_bus() {
  local out
  [[ -z "${_R_BUS_READ:-}" ]] || return 0
  _R_BUS_READ=1 _R_BUS_PID=- _R_BUS_ROLE=alone
  out=$(anfs bus status anfsd nats --json </dev/null 2>/dev/null) || [[ -n "$out" ]] || return 0
  IFS=$'\t' read -r _R_BUS_PID _R_BUS_ROLE < <(yq -p json -o tsv '[([.[] | select(.service == "anfsd") | .pid][0] // "-"),
    ([.[] | select(.service == "nats") | .role][0] // "alone")]' <<< "$out" 2>/dev/null) || true
  [[ "$_R_BUS_PID" =~ ^[0-9]+$ ]] || _R_BUS_PID=-
  case "$_R_BUS_ROLE" in hub|leaf|alone) ;; *) _R_BUS_ROLE=alone ;; esac
}

# True when anfsd is running here (anfs bus status: its pid) and events are on: its sink renders
_anfs_report_anfsd_up() {
  [[ "${ANFS_EVENT_LOG:-}" != off ]] || return 1
  _anfs_report_bus
  [[ "$_R_BUS_PID" != - ]]
}

# The render, by new and close themselves when anfsd will not (it is down, or events are off)
_anfs_report_render_unless_anfsd() {
  _anfs_report_anfsd_up && return 0
  if _anfs_report_store_at "$4"; then
    # a docs store: its item, on the host that writes it (a leaf's: the hub's sink, from the event)
    _anfs_report_writes_project || return 0
    _anfs_report_need anfs_event_host events.sh
    anfs_event_host
    _anfs_report_item_render "$1" "$2" "$_R_STORE" "${REPLY:-host}" "$3" "" "${3%/*}" ||
      anfs_warn "$(anfs_display "$_R_STORE") not updated: $_R_WHY (the record is $(anfs_display "$3"))"
    return 0
  fi
  _anfs_report_render "$@" || anfs_warn "$(anfs_display "$4") not updated: $_R_WHY (the record is $(anfs_display "$3"))"
}

# The item of a new report in the docs store around ANFS_REPORT_TO's file (_R_STORE), written by
# new itself whether anfsd is up or not, on the host that writes the store (not a leaf: the hub's
# sink makes it from the event). Its id into REPLY; 1 (a warning, the report stands) when it was
# not made. The sink, given the report.created, finds it and commits it (__sink --commit)
_anfs_report_new_item() {
  local id="$1" rec="$2" rdir="$3" iid
  REPLY=""
  _anfs_report_writes_project || return 1
  _anfs_report_need anfs_event_host events.sh
  anfs_event_host
  if ! _anfs_report_item_render created "$id" "$_R_STORE" "${REPLY:-host}" "$rec" "" "$rdir"; then
    anfs_warn "$(anfs_display "$_R_STORE") not updated: $_R_WHY (the record is $(anfs_display "$rec"))"
    return 1
  fi
  iid="${_R_ITEM_FILE##*/}"
  [[ "$iid" =~ ^([a-z][a-z0-9]{0,11}-[0-9a-z]{4,8})- ]] || return 1
  REPLY="${BASH_REMATCH[1]}"
}

# A mkdir lock beside <file> (.<name>.lock), its holder's pid inside; one held by a dead pid is
# taken over (files.sh's anfs_lock). Waits up to 10 s (sleeping), then 1 with _R_WHY
_anfs_report_lock() {
  local f="$1" lock
  _anfs_report_need anfs_lock files.sh
  lock="${f%/*}/.${f##*/}.lock"
  if anfs_lock "$lock"; then _R_LOCK="$lock"; return 0; fi
  _R_WHY="$(anfs_display "$lock") is $ANFS_LOCK_WHY"
  return 1
}
_anfs_report_unlock() { [[ -z "${_R_LOCK:-}" ]] || anfs_unlock "$_R_LOCK"; _R_LOCK=""; }

# Render one record into the file: created appends it unless a `## <id> ` heading is there; closed
# (and reopened) rewrites that section's Status line from the record, noted the whole section
# (appending the record when the file lacks it). Idempotent: _R_CHANGED is 1 when the file was
# written, else empty. 1 with _R_WHY
_anfs_report_render() {
  local kind="$1" id="$2" rec="$3" file="$4" status tmp rc=0
  _R_WHY="" _R_CHANGED=""
  [[ -f "$rec" ]] || { _R_WHY="no record $(anfs_display "$rec")"; return 1; }
  mkdir -p -- "${file%/*}" 2>/dev/null || { _R_WHY="cannot make $(anfs_display "${file%/*}")"; return 1; }
  _anfs_report_lock "$file" || return 1
  if ! _anfs_report_file_status "$file" "$id"; then
    {
      if [[ -s "$file" ]]; then
        [[ -z "$(tail -c 1 "$file")" ]] || echo
        echo
      fi
      cat -- "$rec"
    } >> "$file" && _R_CHANGED=1 || { _R_WHY="could not append to $(anfs_display "$file")"; rc=1; }
  elif [[ "$kind" == closed || "$kind" == reopened ]]; then
    status=$(awk '/^Status: / { print; exit }' "$rec")
    if [[ -n "$status" && "Status: $REPLY" != "$status" ]]; then
      # that section's Status line only; everything else byte for byte (a temp file beside it, mv)
      if tmp=$(mktemp "${file%/*}/.${file##*/}.XXXXXX") && cp -p -- "$file" "$tmp" &&
         awk -v id="$id" -v st="$status" '
           !done && ($0 == "## " id || index($0, "## " id " ") == 1) { in_s = 1; print; next }
           in_s && /^## / { in_s = 0 }
           in_s && /^Status: / { print st; in_s = 0; done = 1; next }
           { print }
         ' "$file" > "$tmp" && mv -f -- "$tmp" "$file"; then _R_CHANGED=1
      else
        rm -f -- "${tmp:-}"
        _R_WHY="could not write $(anfs_display "$file")"
        rc=1
      fi
    fi
  elif [[ "$kind" == noted ]]; then
    # that section from its heading to the next one, replaced by the record; the rest byte for byte
    if tmp=$(mktemp "${file%/*}/.${file##*/}.XXXXXX") && cp -p -- "$file" "$tmp" &&
       awk -v id="$id" -v rec="$rec" '
         function dump(  l) { while ((getline l < rec) > 0) print l; close(rec) }
         !done && ($0 == "## " id || index($0, "## " id " ") == 1) { in_s = 1; next }
         in_s && /^## / { dump(); print ""; in_s = 0; done = 1 }
         in_s { next }
         { print }
         END { if (in_s) dump() }
       ' "$file" > "$tmp"; then
      if cmp -s -- "$tmp" "$file"; then rm -f -- "$tmp"
      elif mv -f -- "$tmp" "$file"; then _R_CHANGED=1
      else rm -f -- "$tmp"; _R_WHY="could not write $(anfs_display "$file")"; rc=1
      fi
    else
      rm -f -- "${tmp:-}"
      _R_WHY="could not write $(anfs_display "$file")"
      rc=1
    fi
  fi
  _anfs_report_unlock
  return "$rc"
}

# --- a docs store as the target (anfs/dsm's FORMAT.md, format 2) --------------------------------
#
# When ANFS_REPORT_TO's file is in a docs store (the nearest directory at or above the file's, up
# to its work tree's top, that has the store's settings, .anfs/store.yml (FORMAT.md 2.6), or
# items/ and units/: format 2 has no backlog file, BACKLOG.md is a stub), a report is an item, never
# a section of the file: items/<prefix>-<hash>-<slug>.md, kind bug, state ready, `report:` and
# `aka:` its id, its Spec the record (another host's: its report.created's summary); a close is
# `state: done` and `closed:`, a reopen `state: ready`, each with a line in its `## Log`, a note a
# line too. The id is dsm's: `dsm new item` allocates it (anfs/dsm, when it is installed), else
# _anfs_report_item_new makes one by the same rule (FORMAT.md 2.4). The item of a report is found
# by its `report:` or `aka:` (and the host its Spec names), else MIGRATION.md's row of it: a
# migrated report is updated, never created twice.
#
# WHO WRITES IT (the one bus, remote-agents/03): one host per bus writes into the project, the hub
# (or a host alone, with no link.env): a leaf writes nothing there, its reports reach the hub as
# report.created events and the hub's sink writes them from their data, as `show --host` reads them.
# The role is anfs/nats's link.env (ANFS_NATS_ROLE). A plain file (not in a docs store) is as
# before: this host's records only. `list` there reads the store's items (dsm list --json; with no
# dsm, its items/ files) whose report: or aka: is a report id, beside this host's records.

# The docs store around <file>, into _R_STORE; 1 when none
_anfs_report_store_at() {
  local d="${1%/*}"
  _R_STORE=""
  while [[ -n "$d" && -d "$d" ]]; do
    if [[ -f "$d/.anfs/store.yml" ]] || [[ -d "$d/items" && -d "$d/units" ]]; then
      _R_STORE="$d"
      return 0
    fi
    [[ ! -e "$d/.git" ]] || return 1
    d="${d%/*}"
  done
  return 1
}

# This host's part on the bus, into REPLY: hub, leaf or alone (anfs bus status's role; no bus: alone)
_anfs_report_bus_role() { _anfs_report_bus; REPLY="$_R_BUS_ROLE"; }

# True when this machine writes into a docs store: not a leaf
_anfs_report_writes_project() { _anfs_report_bus_role; [[ "$REPLY" != leaf ]]; }

# The item files of <src> (items/<id>-<slug>.md: no log, no attachment), into _R_ITEMS
_anfs_report_items() {
  local f n
  _R_ITEMS=()
  for f in "$1"/items/*.md; do
    n="${f##*/}"
    [[ "$n" =~ ^[a-z][a-z0-9]{0,11}-[0-9a-z]{4,8}-[a-z0-9-]+\.md$ ]] || continue
    _R_ITEMS+=("$f")
  done
}

# The line an item's Spec opens with, which names the host and the report: how its item is found.
# Its words are a key the items already hold (anfs bug was anfs report until anfs-x11ls): unchanged
_anfs_report_item_mark() { REPLY="Filed with \`anfs report\` on $1 as $2."; }

# The item of report <rid> created on <host> in <src>, into REPLY (its path); 1 when none. An item
# whose front matter's report: or aka: names <rid>: one the sink wrote names its host in its Spec,
# one migrated does not; else MIGRATION.md's row of <rid>
_anfs_report_item_find() {
  local src="$1" rid="$2" host="$3" f id mark
  REPLY=""
  _anfs_report_items "$src"
  _anfs_report_item_mark "$host" "$rid"; mark="$REPLY"
  if (( ${#_R_ITEMS[@]} )); then
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      if grep -q '^Filed with `anfs report` on ' "$f"; then grep -qxF -- "$mark" "$f" || continue; fi
      REPLY="$f"
      return 0
    done < <(_RI_RID="$rid" awk '
      BEGIN { rid = ENVIRON["_RI_RID"] }
      FNR == 1 { fm = ($0 == "---"); next }
      !fm { nextfile }
      $0 == "---" { fm = 0; nextfile }
      { l = $0; sub(/\r$/, "", l) }
      l ~ /^report:/ { v = l; sub(/^report:[ \t]*/, "", v); gsub(/["\047 \t]/, "", v); if (v == rid) { print FILENAME; nextfile } }
      l ~ /^aka:/ { v = l; sub(/^aka:[ \t]*/, "", v); gsub(/[][ \t"\047]/, "", v); n = split(v, a, ","); for (i = 1; i <= n; i++) if (a[i] == rid) { print FILENAME; nextfile } }
    ' "${_R_ITEMS[@]}")
  fi
  [[ -f "$src/MIGRATION.md" ]] || return 1
  id=$(grep -E "(^|[^0-9a-z-])$rid([^0-9]|\$)" "$src/MIGRATION.md" |
    grep -oE 'items/[a-z][a-z0-9]{0,11}-[0-9a-z]{4,8}-' | head -n 1) || return 1
  id="${id#items/}" id="${id%-}"
  for f in "$src/items/$id"-*.md; do
    [[ -f "$f" && "$f" != *.log.md ]] || continue
    [[ "${f##*/}" =~ ^[a-z0-9-]+\.md$ ]] || continue
    REPLY="$f"
    return 0
  done
  return 1
}

# <title> as dsm makes a slug (lowercase words of a-z and 0-9 joined by -, at most 40), into REPLY
_anfs_report_slug() {
  local s="${1,,}"
  s=$(LC_ALL=C sed -E 's/`[^`]*`//g; s/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' <<< "$s")
  if (( ${#s} > 40 )); then s="${s:0:41}"; s="${s%-*}"; fi
  [[ -n "$s" ]] || s="${1,,}" s="${s//[^a-z0-9]/-}" s="${s:0:40}"
  s="${s%-}" s="${s#-}"
  REPLY="${s:-item}"
}

# The id prefix of <src> as dsm finds it (FORMAT.md 2.4), into REPLY: the prefix: of its
# .anfs/store.yml (2.6), else the one prefix every item has, else the directory's name; lowercase
# letters and digits, a letter first, at most 12
_anfs_report_prefix() {
  local src="$1" f l p="" canon
  local -A seen=()
  canon=$(cd -P "$src" 2>/dev/null && pwd -P) || canon="$src"
  if [[ -f "$src/.anfs/store.yml" ]]; then
    l=$(grep -E '^prefix:' "$src/.anfs/store.yml" | head -n 1) || l=""
    [[ ! "$l" =~ ^prefix:[[:space:]]*[\"\']?([a-z][a-z0-9]{0,11})[\"\']?[[:space:]]*(#.*)?$ ]] || p="${BASH_REMATCH[1]}"
  fi
  if [[ -z "$p" ]]; then
    _anfs_report_items "$src"
    for f in ${_R_ITEMS[@]+"${_R_ITEMS[@]}"}; do f="${f##*/}"; f="${f%%-*}"; seen[$f]=1; done
    [[ ${#seen[@]} -ne 1 ]] || p="${!seen[*]}"
  fi
  if [[ -z "$p" ]]; then
    p="${canon##*/}"
    p="${p,,}" p="${p//[^a-z0-9]/}"
    while [[ -n "$p" && ! "$p" =~ ^[a-z] ]]; do p="${p:1}"; done
    p="${p:0:12}"
    [[ -n "$p" ]] || p=ds
  fi
  REPLY="$p"
}

# A new item's id and path for <title> in <src>: dsm new item when dsm is installed (it
# allocates the id and writes the file, which the caller then writes whole), else the same rule
# here (the prefix, then 4 characters of 0-9a-z, 5 past 500 items, 6 past 1500, none an item's or
# MIGRATION.md's). The path into REPLY, the id into _R_ITEM; 1 with _R_WHY
_anfs_report_item_new() {
  local src="$1" title="$2" out id f a=0123456789abcdefghijklmnopqrstuvwxyz len=4 n i tries
  _R_ITEM=""
  if command -v dsm >/dev/null 2>&1 &&
     out=$(cd "$src" && DSM_AGENT="" dsm new item --source "$src" --kind bug --state ready --json -- "$title" 2>/dev/null) &&
     [[ "$out" =~ \"id\":\"([a-z][a-z0-9]{0,11}-[0-9a-z]{4,8})\" ]]; then
    id="${BASH_REMATCH[1]}"
    for f in "$src/items/$id"-*.md; do
      [[ -f "$f" && "$f" != *.log.md ]] || continue
      _R_ITEM="$id" REPLY="$f"
      return 0
    done
  fi
  _anfs_report_prefix "$src"; local p="$REPLY"
  _anfs_report_items "$src"; n=${#_R_ITEMS[@]}
  (( n + 1 <= 500 )) || len=5
  (( n + 1 <= 1500 )) || len=6
  for (( tries = 0; tries < 100; tries++ )); do
    id="$p-"
    for (( i = 0; i < len; i++ )); do id+="${a:SRANDOM % 36:1}"; done
    compgen -G "$src/items/$id[-.]*" >/dev/null && continue
    [[ -f "$src/MIGRATION.md" ]] && grep -q -- "$id" "$src/MIGRATION.md" && continue
    _anfs_report_slug "$title"
    mkdir -p -- "$src/items" || break
    _R_ITEM="$id" REPLY="$src/items/$id-$REPLY.md"
    return 0
  done
  _R_WHY="no free item id in $(anfs_display "$src/items")"
  return 1
}

# An ISO 8601 time with the local offset, now, into REPLY
_anfs_report_iso_now() {
  local z
  printf -v REPLY '%(%Y-%m-%dT%H:%M:%S%z)T' -1
  z="${REPLY: -5}"
  REPLY="${REPLY%?????}${z:0:3}:${z:3:2}"
}

# A Status value (open, fixed in ..., closed: ...) as an item's state, into REPLY
_anfs_report_item_state() { if [[ "$1" == open ]]; then REPLY=ready; else REPLY=done; fi; }

# Write a new item for report <rid> into <src>: the fields of _anfs_report_item_render; its path
# into REPLY. 1 with _R_WHY
_anfs_report_item_create() {
  local src="$1" rid="$2" host="$3" title="$4" body="$5" path id q t created now text mark
  t="$title"
  (( ${#t} <= 100 )) || t="${t:0:99}…"
  _anfs_report_item_new "$src" "$t" || return 1
  path="$REPLY" id="$_R_ITEM"
  q="${t//\\/\\\\}" q="${q//\"/\\\"}"
  created="${rid#r-}" created="${created%-*}" created="${created:0:4}-${created:4:2}-${created:6:2}"
  _anfs_report_iso_now; now="$REPLY"
  _anfs_report_item_mark "$host" "$rid"; mark="$REPLY"
  text="---"$'\n'"type: item"$'\n'"id: $id"$'\n'"title: \"$q\""$'\n'"kind: bug"$'\n'"state: ready"$'\n'
  text+="report: $rid"$'\n'"aka: [$rid]"$'\n'"created: $created"$'\n'
  text+="generated: {by: \"process:anfs-report\", at: \"$now\"}"$'\n'"---"$'\n\n'
  text+="# $t"$'\n\n'"## Spec"$'\n\n'"$mark"$'\n\n'"$body"$'\n\n'"## Log"$'\n'
  _anfs_report_need anfs_write_atomic files.sh
  anfs_write_atomic "$path" "$text" || { _R_WHY="cannot write $(anfs_display "$path")"; return 1; }
  REPLY="$path"
}

# An item's state, closed: and a line in its ## Log under today's entry (made when missing, newest
# first): <file> <state, or "" to keep it> <closed date or ""> <line> [<more text, indented under
# it>]. The line is not added again when the item has it. _R_CHANGED 1 when the file changed; 1 with _R_WHY
_anfs_report_item_update() {
  local file="$1" st="$2" closed="$3" line="$4" more="${5:-}" today tmp
  printf -v today '%(%Y-%m-%d)T' -1
  tmp=$(mktemp "${file%/*}/.${file##*/}.XXXXXX") || { _R_WHY="cannot write beside $(anfs_display "$file")"; return 1; }
  # the values through the environment: awk -v takes no newline (BSD awk) and reads escapes
  if ! _RI_ST="$st" _RI_CL="$closed" _RI_LINE="$line" _RI_MORE="$more" _RI_TODAY="$today" awk '
    BEGIN { st = ENVIRON["_RI_ST"]; cl = ENVIRON["_RI_CL"]; line = ENVIRON["_RI_LINE"]; more = ENVIRON["_RI_MORE"]; today = ENVIRON["_RI_TODAY"] }
    { L[++n] = $0 }
    END {
      fe = 0
      if (L[1] == "---") for (i = 2; i <= n; i++) if (L[i] == "---") { fe = i; break }
      has = 0
      for (i = fe + 1; i <= n; i++) if (L[i] == line) { has = 1; break }
      # the front matter: state and closed (st "": both kept)
      o = 0; sline = 0; hadc = 0
      if (fe) {
        O[++o] = L[1]
        for (i = 2; i < fe; i++) {
          if (st != "" && L[i] ~ /^state:/) { O[++o] = "state: " st; sline = o; continue }
          if (st != "" && L[i] ~ /^closed:/) { hadc = 1; if (cl != "") O[++o] = "closed: " cl; continue }
          O[++o] = L[i]
        }
        if (st != "" && cl != "" && !hadc) {
          if (sline) { for (k = o; k > sline; k--) O[k + 1] = O[k]; O[sline + 1] = "closed: " cl; o++ }
          else O[++o] = "closed: " cl
        }
        O[++o] = L[fe]
      }
      start = fe + 1
      if (has) { for (i = start; i <= n; i++) O[++o] = L[i] }
      else {
        lg = 0
        for (i = start; i <= n; i++) if (L[i] == "## Log") { lg = i; break }
        add = line
        if (more != "") { m = split(more, M, "\n"); for (k = 1; k <= m; k++) add = add "\n" (M[k] == "" ? "" : "  " M[k]) }
        if (!lg) {
          last = n; while (last >= start && L[last] == "") last--
          for (i = start; i <= last; i++) O[++o] = L[i]
          O[++o] = ""; O[++o] = "## Log"; O[++o] = ""; O[++o] = "### " today; O[++o] = ""; O[++o] = add
        } else {
          # the first entry after ## Log, before another ## heading
          ent = 0
          for (i = lg + 1; i <= n; i++) { if (L[i] ~ /^## /) break; if (L[i] ~ /^### /) { ent = i; break } }
          if (ent && L[ent] == "### " today) {
            end = n + 1
            for (i = ent + 1; i <= n; i++) if (L[i] ~ /^##+ /) { end = i; break }
            last = end - 1; while (last > ent && L[last] == "") last--
            for (i = start; i <= last; i++) O[++o] = L[i]
            if (last == ent) O[++o] = ""
            O[++o] = add
            if (end <= n) O[++o] = ""
            for (i = end; i <= n; i++) O[++o] = L[i]
          } else {
            for (i = start; i <= lg; i++) O[++o] = L[i]
            O[++o] = ""; O[++o] = "### " today; O[++o] = ""; O[++o] = add
            nxt = lg + 1; while (nxt <= n && L[nxt] == "") nxt++
            if (nxt <= n) O[++o] = ""
            for (i = nxt; i <= n; i++) O[++o] = L[i]
          }
        }
      }
      for (i = 1; i <= o; i++) print O[i]
    }' "$file" > "$tmp"; then
    rm -f -- "$tmp"
    _R_WHY="could not read $(anfs_display "$file")"
    return 1
  fi
  if cmp -s -- "$tmp" "$file"; then rm -f -- "$tmp"; return 0; fi
  mv -f -- "$tmp" "$file" || { rm -f -- "$tmp"; _R_WHY="could not write $(anfs_display "$file")"; return 1; }
  _R_CHANGED=1
}

# The report.created of <rid> from <host> in this host's log, into REPLY (the line); 1 none
_anfs_report_created_event() {
  local rid="$1" host="$2" here f line
  _anfs_report_need anfs_event_host events.sh
  anfs_event_host; here="$REPLY"
  REPLY=""
  for f in "$ANFS_EVENT_HOME"/*/*.jsonl; do
    [[ -f "$f" ]] || continue
    while IFS= read -r line; do
      _anfs_ev_parse "$line" || continue
      [[ "$EV_SUBJECT" == "$rid" && "$EV_TYPE" == report.created && "${EV_HOST:-$here}" == "$host" ]] || continue
      REPLY="$line"
      return 0
    done < <(grep -F "\"subject\":\"$rid\"" "$f" 2>/dev/null)
  done
  return 1
}

# Render a report as its item in docs store <src>: <kind> (created closed reopened noted) of
# <rid>, created on <host>; from its record <rec> (this host's), else from <event> (another host's
# report.*: its data). The item is made when it is missing (from the record, or the report.created
# of it in this host's log); a created report's item that exists is left as it is. Under a lock per
# space beside the records (<lockdir>). _R_CHANGED 1 when the item was written, _R_ITEM_FILE the
# item, _R_ITEM_WHAT the change in words (the title, the Status value, open, noted); 1 with _R_WHY
_anfs_report_item_render() {
  local rc=0
  _R_CHANGED="" _R_WHY="" _R_ITEM_FILE="" _R_ITEM_WHAT=""
  mkdir -p -- "$7" 2>/dev/null || { _R_WHY="cannot make $(anfs_display "$7")"; return 1; }
  _anfs_report_lock "$7/items" || return 1
  _anfs_report_item_render_locked "$@" || rc=1
  _anfs_report_unlock
  return "$rc"
}

# One event's data: title package summary_cut commit source reason into _R_DT _R_DP _R_DC
# _R_DCOMMIT _R_DSRC _R_DREASON, its summary into _R_DSUM
_anfs_report_event_data() {
  _R_DT="" _R_DP="" _R_DC="" _R_DCOMMIT="" _R_DSRC="" _R_DREASON="" _R_DSUM=""
  # each field after an x: a tab is whitespace to read, so an empty field would be lost
  IFS=$'\t' read -r _R_DT _R_DP _R_DC _R_DCOMMIT _R_DSRC _R_DREASON < <(yq -p json -oy -r \
    '[.data.title, .data.package, .data.summary_cut, .data.commit, .data.source, .data.reason] | map("x" + ((. // "") | tostring)) | @tsv' <<< "$1" 2>/dev/null) || true
  _R_DT="${_R_DT#x}" _R_DP="${_R_DP#x}" _R_DC="${_R_DC#x}" _R_DCOMMIT="${_R_DCOMMIT#x}" _R_DSRC="${_R_DSRC#x}" _R_DREASON="${_R_DREASON#x}"
  _R_DSUM=$(yq -p json -oy -r '.data.summary // ""' <<< "$1" 2>/dev/null) || _R_DSUM=""
}

_anfs_report_item_render_locked() {
  local kind="$1" rid="$2" src="$3" host="$4" rec="$5" event="${6:-}"
  local file title body status st closed="" line more="" day fev notes
  printf -v day '%(%Y-%m-%d)T' -1
  # the report's status now: its record's, else what this event says
  if [[ -n "$rec" ]]; then
    status=$(awk '/^Status: / { sub(/^Status: /, ""); print; exit }' "$rec")
    status="${status:-open}"
  else
    _anfs_report_event_data "$event"
    status=open
    if [[ "$kind" == closed ]]; then
      day="${EV_TIME:0:10}"
      if [[ -n "$_R_DCOMMIT" ]]; then status="fixed in ${_R_DSRC:-anfs/kernel} $_R_DCOMMIT${_R_DREASON:+: $_R_DREASON} ($day)"
      else status="closed: ${_R_DREASON:-no reason given} ($day)"
      fi
    fi
  fi
  _R_ITEM_WHAT="$status"
  [[ "$kind" != noted ]] || _R_ITEM_WHAT=noted
  if _anfs_report_item_find "$src" "$rid" "$host"; then
    file="$REPLY"
    if [[ "$kind" == created ]]; then
      _R_ITEM_FILE="$file"
      _R_ITEM_WHAT=$(awk '/^title:/ { sub(/^title:[ \t]*"?/, ""); sub(/"[ \t]*$/, ""); gsub(/\\"/, "\""); print; exit }' "$file")
      return 0
    fi
  else
    # a new item: its Spec from the record, else from the report.created
    if [[ -n "$rec" ]]; then
      IFS= read -r title < "$rec" || title=""
      title="${title#"## $rid"}" title="${title# }"
      body=$(awk 'found { print; next } /^Status: / { found = 1; if ((getline l) > 0 && l != "") print l }' "$rec")
    else
      fev=""
      if [[ "$kind" == created ]]; then fev="$event"
      elif _anfs_report_created_event "$rid" "$host"; then fev="$REPLY"
      fi
      local save_status="$status"
      _anfs_report_event_data "$fev"
      status="$save_status"
      title="$_R_DT" body=""
      [[ -z "$_R_DP" ]] || body+="Package: \`$_R_DP\`"$'\n\n'
      if [[ -n "$_R_DSUM" ]]; then body+="$_R_DSUM"$'\n\n'
      else body+="(no summary in its event)"$'\n\n'
      fi
      body+="The whole report, with its diagnostics$([[ "$_R_DC" != true ]] || echo " and the rest of its text"), is on $host: \`anfs bug show $rid\` there."
    fi
    [[ -n "$title" ]] || title="$rid (created on $host)"
    [[ "$kind" != created ]] || _R_ITEM_WHAT="$title"
    body="${body%$'\n'}"
    _anfs_report_item_create "$src" "$rid" "$host" "$title" "$body" || return 1
    file="$REPLY"
    _anfs_report_item_update "$file" "" "" "- $rid created on $host." || return 1
    _R_CHANGED=1
  fi
  _R_ITEM_FILE="$file"
  _anfs_report_item_state "$status"; st="$REPLY"
  [[ "$st" != done ]] || closed="$day"
  case "$kind" in
    created)
      # a new item of a report already closed (its report.created seen late)
      [[ "$status" != open ]] || return 0
      line="- $rid: $status" ;;
    closed|reopened)
      if [[ "$status" == open ]]; then line="- $rid: open again ($day)"; else line="- $rid: $status"; fi ;;
    noted)
      st="" closed=""
      if [[ -n "$rec" ]]; then
        notes=$(grep -c '^### Note (' "$rec") || notes=0
        (( notes > 0 )) || notes=1
        line="- $rid: note $notes ($(awk '/^### Note \(/ { d = $0 } END { sub(/^### Note \(/, "", d); sub(/\).*$/, "", d); print d }' "$rec"))"
        more=$(awk '/^### Note \(/ { t = ""; on = 1; next } on { t = t $0 "\n" } END { printf "%s", t }' "$rec")
        while [[ "$more" == $'\n'* ]]; do more="${more#$'\n'}"; done
        while [[ "$more" == *$'\n' ]]; do more="${more%$'\n'}"; done
      else
        line="- $rid: noted on $host ($EV_TIME); \`anfs bug show $rid\` there"
      fi ;;
    *) return 0 ;;
  esac
  _anfs_report_item_update "$file" "$st" "$closed" "$line" "$more"
}

# anfs bug __sink [--commit] (plumbing, anfsd's consumer anfsd-sink-report): one event line on
# stdin. report.created, report.closed, report.reopened and report.noted of a record are rendered
# into ANFS_REPORT_TO's file when the record is in that file's space; anything else is nothing to
# do (exit 0). 1 when the render fails (anfsd delivers it again). When the render wrote the file,
# one line on stdout: rendered<TAB><file><TAB><id><TAB>created|closed|reopened|noted<TAB><title,
# the Status value, or noted>. A docs store's file (above): its item, written on the host that
# writes the project (not a leaf), for this host's records and, on a hub, for another host's
# events of that space; the line is then item<TAB><item file><TAB><id><TAB><kind><TAB><title,
# Status value, or noted><TAB><item id>, also when nothing changed but the item is not committed
# yet (written by new, or while anfsd was down). Another host's event is nothing to do for a plain
# file (its record is on that host).
#
# THE COMMIT (anfs-zf3vi): what it wrote is committed by core's commit.sh, as cxm and rsm commit,
# so anfsd only delivers: with --commit (anfsd's), or ANFS_COMMIT=auto, that one path in the git
# work tree around it (git commit --only; its hooks run; never pushed), the message `<item id or
# file name>: <id> created: <title> (anfsd)` and the trailers Dsm-Item: <item id> (an item's) and
# Generated-By: anfsd report sink. A new item is added; a plain file git does not track is not
# (said, and left), nor one in no repository (said). A refused commit (the repository mid-rebase
# or -merge, a detached HEAD, the path staged already, git's failure) is exit 1 with --commit, so
# anfsd delivers the event again: the render changes nothing then, and the path, still not
# committed, is committed by that try. Without either, it says where to commit it. All it says of
# the commit is on stderr.
cmd_bug___sink() {
  local a
  for a in "$@"; do
    case "$a" in
      --commit) CLI_OPT[commit]=true ;;
      *) anfs_fail 64 "anfs bug __sink [--commit] (an event on stdin): no $a" ;;
    esac
  done
  _R_SINK_PATH="" _R_SINK_MSG=""
  _anfs_report_sink || return
  [[ -n "$_R_SINK_PATH" ]] || return 0
  anfs_wrote "$_R_SINK_PATH"
  anfs_commit_message "$_R_SINK_MSG"
  # what the commit says on stderr: stdout is the line
  anfs_commit_end >&2
}

# The commit's message for one change (anfsd's words, unchanged from its own commit): <name>:
# <id> created: <title, cut at 60> | <id> <Status value, its date left out> | <id> noted, then
# (anfsd), the trailers after a blank line. Usage: _anfs_report_sink_message <name> <id> <kind>
# <text> [<item id>]
_anfs_report_sink_message() {
  local name="$1" id="$2" kind="$3" text="$4" item="${5:-}" short
  if [[ "$kind" == created ]]; then
    (( ${#text} <= 60 )) || text="${text:0:59}…"
    short="$id created${text:+: $text}"
  elif [[ -n "$text" ]]; then
    [[ ! "$text" =~ \ \([0-9]{4}-[0-9]{2}-[0-9]{2}\)$ ]] || text="${text% (*}"
    short="$id $text"
  else
    short="$id $kind"
  fi
  REPLY="$name: $short (anfsd)"$'\n\n'"${item:+Dsm-Item: $item$'\n'}Generated-By: anfsd report sink"
}

# __sink's render: what it wrote, for its commit, into _R_SINK_PATH and _R_SINK_MSG (empty when
# there is nothing to commit); the line on stdout. 1 when the render failed (said)
_anfs_report_sink() {
  local line rec kind what here foreign=false host rdir iid top name
  IFS= read -r line || [[ -n "$line" ]] || return 0
  _anfs_report_need _anfs_ev_parse events.sh
  _anfs_ev_parse "$line" || anfs_die "not an event: ${line:0:80}"
  case "$EV_TYPE" in report.created|report.closed|report.reopened|report.noted) ;; *) return 0 ;; esac
  [[ "$EV_SUBJECT" =~ ^r-[0-9]{8}-[0-9]+$ ]] || return 0
  _anfs_report_dest_try && [[ "$_R_TO" == file ]] || return 0
  _anfs_report_records "${_R_FILE%/*}"; rdir="$REPLY"
  [[ "$_R_SCOPE" == "${EV_SID:-machine}" ]] || return 0
  anfs_event_host; here="${REPLY:-host}"
  host="${EV_HOST:-$here}"
  [[ "$host" == "$here" ]] || foreign=true
  kind="${EV_TYPE#report.}"
  if _anfs_report_store_at "$_R_FILE"; then
    _anfs_report_writes_project || return 0
    rec=""
    if ! $foreign; then
      rec="$rdir/$EV_SUBJECT.md"
      [[ -f "$rec" ]] || return 0
    fi
    _anfs_report_item_render "$kind" "$EV_SUBJECT" "$_R_STORE" "$host" "$rec" "$line" "$rdir" || anfs_die "$_R_WHY"
    [[ -n "$_R_ITEM_FILE" ]] || return 0
    if [[ -z "$_R_CHANGED" ]] &&
       [[ -z "$(git -C "$_R_STORE" status --porcelain -- "$_R_ITEM_FILE" 2>/dev/null)" ]]; then
      return 0
    fi
    iid="${_R_ITEM_FILE##*/}"
    [[ "$iid" =~ ^([a-z][a-z0-9]{0,11}-[0-9a-z]{4,8})- ]] && iid="${BASH_REMATCH[1]}"
    printf 'item\t%s\t%s\t%s\t%s\t%s\n' "$_R_ITEM_FILE" "$EV_SUBJECT" "$kind" "${_R_ITEM_WHAT//$'\t'/ }" "$iid"
    _anfs_report_sink_message "$iid" "$EV_SUBJECT" "$kind" "$_R_ITEM_WHAT" "$iid"
    _R_SINK_PATH="$_R_ITEM_FILE" _R_SINK_MSG="$REPLY"
    return 0
  fi
  $foreign && return 0
  rec="$rdir/$EV_SUBJECT.md"
  [[ -f "$rec" ]] || return 0
  _anfs_report_render "$kind" "$EV_SUBJECT" "$rec" "$_R_FILE" || anfs_die "$_R_WHY"
  if [[ "$kind" == created ]]; then
    IFS= read -r what < "$rec" || true
    what="${what#"## $EV_SUBJECT"}"; what="${what# }"
  elif [[ "$kind" == noted ]]; then
    what=noted
  else
    what=$(awk '/^Status: / { sub(/^Status: /, ""); print; exit }' "$rec")
  fi
  [[ -z "$_R_CHANGED" ]] || printf 'rendered\t%s\t%s\t%s\t%s\n' "$_R_FILE" "$EV_SUBJECT" "$kind" "${what//$'\t'/ }"
  # the file's commit: a file git tracks, changed now or still not committed (an earlier try's
  # commit refused); one git does not track is the person's own, left as it is
  top=$(git -C "${_R_FILE%/*}" rev-parse --show-toplevel 2>/dev/null) || top=""
  if [[ -n "$top" ]]; then
    git -C "${_R_FILE%/*}" ls-files --error-unmatch -- "${_R_FILE##*/}" >/dev/null 2>&1 || {
      [[ -z "$_R_CHANGED" ]] || ! anfs_commit_wanted ||
        anfs_info "not committed: $(anfs_display "$_R_FILE") is not tracked in $(anfs_display "$top")" >&2
      return 0
    }
    [[ -n "$_R_CHANGED" || -n "$(git -C "${_R_FILE%/*}" status --porcelain -- "${_R_FILE##*/}" 2>/dev/null)" ]] || return 0
  else
    [[ -n "$_R_CHANGED" ]] || return 0
  fi
  name="${_R_FILE##*/}" name="${name%.*}"
  _anfs_report_sink_message "$name" "$EV_SUBJECT" "$kind" "$what"
  _R_SINK_PATH="$_R_FILE" _R_SINK_MSG="$REPLY"
}

# --- status, close, wait --------------------------------------------------------------------

# An id's kind into _R_KIND (file, github); for github also _R_REPO and _R_NUM. 1 when it is none
_anfs_report_parse_id() {
  _R_KIND="" _R_REPO="" _R_NUM=""
  if [[ "$1" =~ ^r-[0-9]{8}-[0-9]+$ ]]; then _R_KIND=file; return 0; fi
  if [[ "$1" =~ ^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#([0-9]+)$ ]]; then
    _R_KIND=github _R_REPO="${BASH_REMATCH[1]}" _R_NUM="${BASH_REMATCH[2]}"
    return 0
  fi
  return 1
}

# A file report's Status value into REPLY; 1 when the file has no such report
_anfs_report_file_status() {
  local file="$1" id="$2" out
  [[ -f "$file" ]] || return 1
  out=$(awk -v id="$id" '
    $0 == "## " id || index($0, "## " id " ") == 1 { in_s = 1; found = 1; next }
    in_s && /^## / { exit }
    in_s && /^Status: / { sub(/^Status: /, ""); print; exit }
    END { if (!found) exit 3 }
  ' "$file") || return 1
  REPLY="${out:-open}"
}

# The checkouts a commit counts in for source <id>: the live one, and with ANFS_WORK the job's
# (agm work names its worktree by the source's label, <job>/kernel for anfs/kernel; by the
# organisation's name for its default source, <job>/lgat for lgat/anfs)
_anfs_report_checkouts() {
  local sub="${1##*/}"
  [[ "$1" != */anfs ]] || sub="${1%%/*}"
  gitsrc_dir_reply "$1"
  printf '%s\n' "$REPLY"
  [[ -n "${ANFS_WORK:-}" ]] || return 0
  if ! declare -F anfs_work_job >/dev/null && [[ -f "$ANFS_LIB_DIR/work.sh" ]]; then
    # shellcheck source=/dev/null
    _ANFS_WORK_LOAD_ONLY=1 source "$ANFS_LIB_DIR/work.sh"
  fi
  declare -F anfs_work_job >/dev/null || return 0
  anfs_work_job || return 0
  [[ ! -d "$REPLY/$sub" ]] || printf '%s\n' "$REPLY/$sub"
}

# True when <sha> is an ancestor of HEAD in a checkout of source <id>
_anfs_report_in_checkout() {
  local d
  while IFS= read -r d; do
    git -C "$d" merge-base --is-ancestor "$2" HEAD 2>/dev/null && return 0
  done < <(_anfs_report_checkouts "$1")
  return 1
}

# An id's state: _R_STATUS (open, fixed, available), _R_FIX_SOURCE, _R_FIX_COMMIT, _R_DETAIL.
# Returns 0 available, 1 open or fixed, 2 unknown id, 3 gh could not be asked (_R_DETAIL says)
_anfs_report_state() {
  local id="$1" out line
  _R_STATUS="" _R_STATE="" _R_FIX_SOURCE="" _R_FIX_COMMIT="" _R_DETAIL="" _R_NOFIX=""
  if ! _anfs_report_parse_id "$id"; then
    _R_DETAIL="'$id' is no report id (r-<date>-<n>, or owner/repo#<n>)"
    return 2
  fi
  gitsrc_collect
  if [[ "$_R_KIND" == file ]]; then
    _anfs_report_dest_try || { _R_DETAIL="$_R_WHY"; return 2; }
    if [[ "$_R_TO" != file ]]; then
      _R_DETAIL="$id is a file's report, and ANFS_REPORT_TO is github"
      return 2
    fi
    if ! _anfs_report_record_of "$id" "$_R_FILE" || ! _anfs_report_file_status "$REPLY" "$id"; then
      _R_DETAIL="no report $id in $(anfs_display "$_R_RDIR"), another scope's records or $(anfs_display "$_R_FILE")"
      return 2
    fi
    _anfs_report_status_of "$REPLY"
  else
    if ! command -v gh >/dev/null; then _R_DETAIL="gh is not on PATH (brew install gh)"; return 3; fi
    if ! out=$(gh issue view "$_R_NUM" --repo "$_R_REPO" --json state,comments \
        --jq '.state, (.comments[] | .body | split("\n")[0])' 2>&1); then
      _R_DETAIL="gh issue view $_R_NUM --repo $_R_REPO: ${out%%$'\n'*}"
      return 3
    fi
    _R_STATE="${out%%$'\n'*}" _R_STATE="${_R_STATE,,}"
    while IFS= read -r line; do
      _anfs_report_fix_of "$line"
    done <<< "$out"
  fi
  _anfs_report_judge
}

# A file report's Status value into _R_STATE (open, closed), _R_FIX_SOURCE and _R_FIX_COMMIT
_anfs_report_status_of() {
  _R_FIX_SOURCE="" _R_FIX_COMMIT="" _R_NOFIX=""
  if [[ "$1" =~ ^fixed\ in\ ([^ ]+)\ ([0-9a-fA-F]+) ]]; then
    _R_STATE=closed _R_FIX_SOURCE="${BASH_REMATCH[1]}" _R_FIX_COMMIT="${BASH_REMATCH[2]}"
  elif [[ "$1" == open ]]; then
    _R_STATE=open
  elif [[ "$1" == closed:* ]]; then
    _R_STATE=closed _R_NOFIX="${1#closed: }"
  else
    _R_STATE=closed
  fi
}

# A GitHub comment's first line naming the fix (`Fixed in <source> <sha>`): _R_FIX_SOURCE,
# _R_FIX_COMMIT; or a close with none (`Closed: <reason>`): _R_NOFIX. The last one counts
_anfs_report_fix_of() {
  if [[ "$1" =~ ^Fixed\ in\ ([A-Za-z0-9_./-]+)\ ([0-9a-fA-F]{7,40}) ]]; then
    _R_FIX_SOURCE="${BASH_REMATCH[1]}" _R_FIX_COMMIT="${BASH_REMATCH[2]}" _R_NOFIX=""
  elif [[ "$1" == "Closed: "* ]]; then
    _R_FIX_SOURCE="" _R_FIX_COMMIT="" _R_NOFIX="${1#Closed: }"
  fi
}

# _R_STATE (open, closed) and the fix judged into _R_STATUS (open, closed, fixed, available) and
# _R_DETAIL: 0 available, 1 open, closed or fixed
_anfs_report_judge() {
  if [[ "$_R_STATE" == open ]]; then
    _R_STATUS=open _R_DETAIL="not fixed yet"
    return 1
  fi
  if [[ -n "${_R_NOFIX:-}" ]]; then
    local why="${_R_NOFIX% (anfs bug close, *)}"
    _R_STATUS=closed _R_DETAIL="closed with no fix: ${why% (????-??-??)}"
    return 1
  fi
  _R_STATUS=fixed
  if [[ -z "$_R_FIX_COMMIT" ]]; then
    _R_DETAIL="closed with no commit named"
    return 1
  fi
  if _anfs_report_in_checkout "$_R_FIX_SOURCE" "$_R_FIX_COMMIT"; then
    _R_STATUS=available _R_DETAIL="$_R_FIX_SOURCE $_R_FIX_COMMIT is in this machine's checkout"
    return 0
  fi
  _R_DETAIL="$_R_FIX_SOURCE $_R_FIX_COMMIT is not in this machine's checkout yet (anfs source update $_R_FIX_SOURCE)"
  return 1
}

_anfs_report_say_state() {
  if anfs_json_on; then
    anfs_result id "$1" status "$_R_STATUS" source "$_R_FIX_SOURCE" commit "$_R_FIX_COMMIT" detail "$_R_DETAIL"
  else
    anfs_info "$1: $_R_STATUS ($_R_DETAIL)"
  fi
}

cmd_bug_status() {
  local rc=0
  _anfs_report_state "$1" || rc=$?
  case "$rc" in
    2|3) anfs_fail 2 "$_R_DETAIL" ;;
  esac
  _anfs_report_say_state "$1"
  return "$rc"
}

# --- list -----------------------------------------------------------------------------------

# Days from 1970-01-01 to the civil date <year> <month> <day>, into REPLY (Hinnant's days_from_civil)
_anfs_report_days() {
  local y="$1" m=$(( 10#$2 )) d=$(( 10#$3 )) era yoe doy
  (( m > 2 )) || y=$(( y - 1 ))
  era=$(( y / 400 )) yoe=$(( y % 400 ))
  doy=$(( (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1 ))
  REPLY=$(( era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468 ))
}

# Seconds as an age (45s, 12m, 3h, 2d), into REPLY
_anfs_report_age() {
  local s="$1"
  (( s >= 0 )) || s=0
  if (( s < 60 )); then REPLY="${s}s"
  elif (( s < 3600 )); then REPLY="$(( s / 60 ))m"
  elif (( s < 86400 )); then REPLY="$(( s / 3600 ))h"
  else REPLY="$(( s / 86400 ))d"
  fi
}

# One row of list, after _R_STATE and the fix are set: judged (anfs_table filters)
_anfs_report_list_row() {
  local id="$1" pkg="$2" title="$3" age="$4"
  _anfs_report_judge || true
  anfs_row "$id" "$_R_STATUS" "$pkg" "$title" "$age"
}

# The source whose repo list reads (github), from the --package filter: one plain value is a
# package (_anfs_report_owner: the source holding it), <org>/<glob> that organisation's default
# source; anything else, core
_anfs_report_list_owner() {
  local p="${CLI_FILTER[package]:-}"
  _anfs_report_core; _R_SOURCE="$REPLY" _R_PKG=""
  [[ -n "$p" && "$p" != *[$'\n',^]* ]] || return 0
  if [[ "$p" != *[\*\?\[]* ]]; then
    _anfs_report_owner "$p"
  elif [[ "$p" == */* && "${p%%/*}" != *[\*\?\[]* ]]; then
    _anfs_report_is_org "${p%%/*}" || anfs_die "--package $p: no organisation ${p%%/*} (anfs source list)"
    _R_SOURCE="${p%%/*}"
  fi
}

# A file's entries: id, title, its Status value (open when it has none) and package, separated by
# $ANFS_US (a tab would fold an empty field away)
_anfs_report_file_entries() {
  [[ -f "$1" ]] || return 0
  awk '
    function out() { if (id != "") printf "%s\037%s\037%s\037%s\n", id, title, (st == "" ? "open" : st), pkg }
    /^## r-[0-9]+-[0-9]+( |$)/ { out(); id = $2; title = substr($0, length("## " id) + 2); st = ""; pkg = ""; next }
    /^## / { out(); id = ""; next }
    id != "" && st == "" && /^Status: / { st = substr($0, 9); next }
    id != "" && pkg == "" && /^Package: `/ { p = $0; sub(/^Package: `/, "", p); sub(/`.*/, "", p); pkg = p; next }
    END { out() }
  ' "$1"
}

# A docs store's reports (anfs-2erw): one entry per item whose report: or aka: is a report id (the
# store's items as dsm list reads them; with no dsm, its items/ files), each with its status from
# this host's record when the item is this host's report (its Spec's mark names this host, or none),
# else from the item (open unless done or dropped; closed, its Log's last fix or close line); then
# each of this host's records no item shows (a leaf's, or not rendered yet). Entries as
# _anfs_report_file_entries': id, title, Status value, package
_anfs_report_store_entries() {
  local src="$1" rdir="$2" here="$3" path title rid host st pkg f
  local -a paths=()
  local -A shown=() titles=()
  if command -v dsm >/dev/null 2>&1; then
    while IFS=$'\t' read -r path title; do
      [[ -n "$path" && -f "$path" ]] || continue
      paths+=("$path") titles[$path]="$title"
    done < <(DSM_AGENT="" dsm list --json -- "$src" 2>/dev/null |
      yq -p json -oy -r '.[] | [.path // "", .title // ""] | @tsv' 2>/dev/null)
  else
    _anfs_report_items "$src"
    paths=(${_R_ITEMS[@]+"${_R_ITEMS[@]}"})
  fi
  if (( ${#paths[@]} )); then
    # per item: path US rid US host US state US title US last fix line US package (awk over the files dsm listed)
    while IFS="$ANFS_US" read -r path rid host st ftitle fix pkg; do
      [[ -n "$rid" ]] || continue
      title="${titles[$path]:-$ftitle}"
      if [[ ( -z "$host" || "$host" == "$here" ) && -z "${shown[$rid]:-}" ]] &&
         _anfs_report_file_status "$rdir/$rid.md" "$rid"; then
        shown[$rid]=1
        f="$REPLY"
        printf '%s\037%s\037%s\037%s\n' "$rid" "$title" "$f" "$pkg"
        continue
      fi
      case "$st" in
        done|dropped) f="${fix:-closed}" ;;
        *) f=open ;;
      esac
      printf '%s\037%s\037%s\037%s\n' "$rid" "$title" "$f" "$pkg"
    done < <(awk '
      function out() {
        if (rid != "") printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\n", FILENAME0, rid, host, st, title, fix, pkg
      }
      FNR == 1 { if (NR > 1) out(); FILENAME0 = FILENAME; fm = ($0 == "---"); rid = ""; aka = ""; host = ""; st = ""; title = ""; fix = ""; pkg = ""; next }
      { l = $0; sub(/\r$/, "", l) }
      fm && l == "---" { fm = 0; if (rid == "" && aka != "") rid = aka; next }
      fm && l ~ /^report:/ { v = l; sub(/^report:[ \t]*/, "", v); gsub(/["\047 \t]/, "", v); if (v ~ /^r-[0-9]+-[0-9]+$/) rid = v; next }
      fm && l ~ /^aka:/ { v = l; sub(/^aka:[ \t]*/, "", v); gsub(/[][ \t"\047]/, "", v); n = split(v, a, ","); for (k = 1; k <= n; k++) if (a[k] ~ /^r-[0-9]+-[0-9]+$/) { aka = a[k]; break } next }
      fm && l ~ /^state:/ { st = l; sub(/^state:[ \t]*/, "", st); next }
      fm && l ~ /^title:/ { title = l; sub(/^title:[ \t]*/, "", title); gsub(/^"|"$/, "", title); next }
      fm { next }
      rid != "" && host == "" && index(l, "Filed with `anfs report` on ") == 1 { h = substr(l, 29); sub(/ as .*/, "", h); host = h; next }
      rid != "" && pkg == "" && l ~ /^Package: `/ { p = l; sub(/^Package: `/, "", p); sub(/`.*/, "", p); pkg = p; next }
      rid != "" && index(l, "- " rid ": ") == 1 {
        v = substr(l, length(rid) + 5)
        if (v ~ /^fixed in / || v ~ /^closed: /) { sub(/ \([0-9-]+\)$/, "", v); fix = v }
        else if (v ~ /^open again/) fix = ""
      }
      END { if (NR > 0) out() }
    ' "${paths[@]}")
  fi
  # this host's records that no item showed
  for f in "$rdir"/r-*.md; do
    [[ -f "$f" ]] || continue
    rid="${f##*/}" rid="${rid%.md}"
    [[ -z "${shown[$rid]:-}" ]] || continue
    _anfs_report_file_entries "$f"
  done
}

cmd_bug_list() {
  local id title st pkg rdir today num created fix repo state age hms out store here
  gitsrc_collect
  _anfs_report_dest
  if [[ "$_R_TO" == file ]]; then
    _anfs_report_records "${_R_FILE%/*}"; rdir="$REPLY"
    printf -v today '%(%Y %m %d)T' -1
    _anfs_report_days $today; today="$REPLY"
    store=false here=host
    if _anfs_report_store_at "$_R_FILE"; then
      store=true
      _anfs_report_need anfs_event_host events.sh
      anfs_event_host; here="${REPLY:-host}"
    fi
    {
      while IFS="$ANFS_US" read -r id title st pkg; do
        [[ -n "$id" ]] || continue
        # the record is the report; an entry from before the records has only the file's line (a
        # docs store's entries are judged already: another host's item has no record here)
        $store || ! _anfs_report_file_status "$rdir/$id.md" "$id" || st="$REPLY"
        _anfs_report_status_of "$st"
        age=""
        if [[ "$id" =~ ^r-([0-9]{4})([0-9]{2})([0-9]{2})- ]]; then
          _anfs_report_days "${BASH_REMATCH[@]:1:3}"
          age="$(( today - REPLY ))d"
        fi
        _anfs_report_list_row "$id" "$pkg" "$title" "$age"
      done < <(if $store; then
                 _anfs_report_store_entries "$_R_STORE" "$rdir" "$here"
               else
                 _anfs_report_file_entries "$_R_FILE"
               fi)
    } | anfs_table
    return 0
  fi
  _anfs_report_list_owner
  _anfs_report_source_repo "$_R_SOURCE" || anfs_die "$_R_WHY"
  repo="$REPLY"
  anfs_require gh "brew install gh"
  state=all
  [[ "${CLI_FILTER[status]:-}" != [Oo][Pp][Ee][Nn] ]] || state=open
  out=$(gh issue list --repo "$repo" --state "$state" --limit 100 --json number,state,title,createdAt,body,comments \
    --jq 'sort_by(.number) | .[] | [(.number|tostring), .state, .createdAt,
      (((.body // "") | capture("Package: `(?<p>[^`]+)`") | .p) // ""), .title,
      ([(.comments // [])[] | .body | split("\n")[0] | select(startswith("Fixed in "))] | last // "")] | join("\u001f")') ||
    anfs_die "gh issue list on $repo failed (anfs bug check)"
  {
    while IFS="$ANFS_US" read -r num st created pkg title fix; do
      [[ -n "$num" ]] || continue
      _R_STATE="${st,,}" _R_FIX_SOURCE="" _R_FIX_COMMIT=""
      _anfs_report_fix_of "$fix"
      REPLY=""
      if [[ "$created" =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2}) ]]; then
        hms=$(( 10#${BASH_REMATCH[4]} * 3600 + 10#${BASH_REMATCH[5]} * 60 + 10#${BASH_REMATCH[6]} ))
        _anfs_report_days "${BASH_REMATCH[@]:1:3}"
        _anfs_report_age $(( EPOCHSECONDS - REPLY * 86400 - hms ))
      fi
      _anfs_report_list_row "$repo#$num" "$pkg" "$title" "$REPLY"
    done <<< "$out"
  } | anfs_table
}

cmd_bug_show() {
  local id="$1" rec host="${CLI_OPT[host]:-}" here
  _anfs_report_parse_id "$id" || anfs_fail 2 "'$id' is no report id (r-<date>-<n>, or owner/repo#<n>)"
  if [[ "$_R_KIND" == file ]]; then
    _anfs_report_need anfs_event_host events.sh
    anfs_event_host; here="$REPLY"
    if [[ -n "$host" ]]; then _anfs_ev_hostname "$host"; host="$REPLY"; fi
    # not this host's, or no record of it here: from its event
    if [[ -n "$host" && "$host" != "$here" ]] || ! _anfs_report_dest_try || [[ "$_R_TO" != file ]] ||
       ! _anfs_report_record_of "$id" "$_R_FILE" --records; then
      _anfs_report_show_event "$id" "$host" "$here"
      return
    fi
  fi
  if [[ "$_R_KIND" == github ]]; then
    anfs_require gh "brew install gh"
    if anfs_json_on; then
      exec gh issue view "$_R_NUM" --repo "$_R_REPO" --json number,state,title,body,url,comments
    fi
    exec gh issue view "$_R_NUM" --repo "$_R_REPO" --comments
  fi
  _anfs_report_dest
  [[ "$_R_TO" == file ]] || anfs_fail 2 "$id is a file's report, and ANFS_REPORT_TO is github"
  _anfs_report_record_of "$id" "$_R_FILE" ||
    anfs_fail 2 "no report $id in $(anfs_display "$_R_RDIR"), another scope's records or $(anfs_display "$_R_FILE")"
  rec="$REPLY"
  if anfs_json_on; then
    _anfs_report_file_status "$rec" "$id"
    anfs_result id "$id" status "$REPLY" record "$rec" file "$_R_FILE" report "$(< "$rec")"
    return 0
  fi
  cat -- "$rec"
}

# A report created on another host, from its events in this host's log (see the header): the
# report.created of <id> (on <host> when given), its status from the report.closed and
# report.reopened of the same id and host after it. 2 when none is here
_anfs_report_show_event() {
  local id="$1" want="$2" here="$3" f line h status="open" at="" title pkg summary cut spath actor
  local -A created=()
  _R_EV_LATER=()
  for f in "$ANFS_EVENT_HOME"/*/*.jsonl; do
    [[ -f "$f" ]] || continue
    while IFS= read -r line; do
      _anfs_ev_parse "$line" || continue
      [[ "$EV_SUBJECT" == "$id" ]] || continue
      h="${EV_HOST:-$here}"
      [[ -z "$want" || "$h" == "$want" ]] || continue
      case "$EV_TYPE" in
        report.created) created[$h]="$line" ;;
        report.closed|report.reopened) _R_EV_LATER+=("$EV_ID $h $line") ;;
      esac
    done < <(grep -F "\"subject\":\"$id\"" "$f" 2>/dev/null)
  done
  if (( ${#created[@]} == 0 )); then
    if [[ -n "$want" && "$want" != "$here" ]]; then
      anfs_fail 2 "no report $id from $want in this host's log (a hub holds every host's events, a leaf the hub's: anfs bus status)"
    fi
    _anfs_report_dest_try || true
    anfs_fail 2 "no report $id here: no record${_R_FILE:+ in $(anfs_display "$ANFS_STATE_HOME/reports")}, and no report.created of it in this host's log"
  fi
  if (( ${#created[@]} > 1 )); then
    anfs_fail 2 "$id was created on more than one host ($(printf '%s\n' "${!created[@]}" | LC_ALL=C sort | paste -sd, - | sed 's/,/, /g')): anfs bug show $id --host <host>"
  fi
  h="${!created[*]}" line="${created[$h]}"
  _anfs_ev_parse "$line"
  spath="${EV_SPATH:-${EV_SID:-machine}}" actor="$EV_ACTOR" at="$EV_TIME"
  IFS=$'\t' read -r title pkg cut < <(yq -p json -oy -r '[.data.title // "", .data.package // "", .data.summary_cut // ""] | @tsv' <<< "$line")
  summary=$(yq -p json -oy -r '.data.summary // ""' <<< "$line")
  # its status: the last close or reopen of this id on that host, in id (time) order
  local later
  later=$(printf '%s\n' ${_R_EV_LATER[@]+"${_R_EV_LATER[@]}"} | LC_ALL=C sort | awk -v h="$h" '$2 == h' | tail -n 1)
  if [[ -n "$later" ]]; then
    line="${later#* * }"
    _anfs_ev_parse "$line"
    if [[ "$EV_TYPE" == report.closed ]]; then
      local commit src reason
      IFS=$'\t' read -r commit src reason < <(yq -p json -oy -r '[.data.commit // "-", .data.source // "?", .data.reason // "-"] | @tsv' <<< "$line")
      status=closed
      [[ "$commit" == - ]] || status+=": fixed in $src $commit"
      [[ "$reason" == - ]] || status+=": $reason"
    fi
  fi
  if anfs_json_on; then
    anfs_result id "$id" host "$h" status "$status" title "$title" package "$pkg" space "$spath" by "$actor" \
      created "$at" summary "$summary" "cut?" "${cut:-false}" from event
    return 0
  fi
  printf '## %s %s\n\nStatus: %s\nCreated on %s, in %s, %s, by %s\n' "$id" "$title" "$status" "$h" "$spath" "$at" "$actor"
  [[ -z "$pkg" ]] || printf 'Package: `%s`\n' "$pkg"
  printf '\n'
  if [[ -n "$summary" ]]; then printf '%s\n' "$summary"; else printf '(no summary: created by an anfs before remote-agents/03)\n'; fi
  printf '\n'
  if [[ "$cut" == true ]]; then
    anfs_info "cut: the whole report, with its diagnostics, is on $h (anfs bug show $id there)"
  else
    anfs_info "from its event; the diagnostics are on $h (anfs bug show $id there)"
  fi
}
_R_EV_LATER=()

# The scopes a report's events go to, and source.updated's (the machine scope), into ANFS_EVENT_DIRS
_anfs_report_scopes() {
  local sid=""
  if [[ "$_R_KIND" == file ]] && _anfs_report_dest_try && [[ "$_R_TO" == file ]] &&
     anfs_event_space_at "${_R_FILE%/*}"; then
    sid="$ANFS_EV_SID"
  fi
  ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/machine") ANFS_EVENT_EVERY=false
  [[ -z "$sid" ]] || ANFS_EVENT_DIRS+=("$ANFS_EVENT_HOME/$sid")
}

# A followed event, for wait: the state read again on a report.closed of this id or a
# source.updated, and nothing else; 0 (stop) once it is available, or the id is unknown
_anfs_report_wait_event() {
  _anfs_ev_parse "$1" || return 1
  [[ "$EV_TYPE" == source.updated || ( "$EV_TYPE" == report.closed && "$EV_SUBJECT" == "$_R_WAIT_ID" ) ]] || return 1
  _R_WAIT_RC=0
  _anfs_report_state "$_R_WAIT_ID" || _R_WAIT_RC=$?
  case "$_R_WAIT_RC" in
    0|2) return 0 ;;
    3) anfs_warn "$_R_DETAIL; waiting for the next event" ;;
  esac
  # closed with no fix: none will come
  [[ "$_R_STATUS" != closed ]] || return 0
  return 1
}

# The state once; then the report's scope and the machine scope followed (events.sh), the state read
# again only on a report.closed of this id or a source.updated: one git merge-base per event, none
# per tick. A GitHub issue closed by hand logs nothing: wait sees it at the next source.updated.
cmd_bug_wait() {
  local id="$1" timeout="${CLI_OPT[timeout]:-3600}"
  [[ "$timeout" =~ ^[0-9]+$ ]] || cli_usage_err "--timeout is seconds"
  _anfs_report_need anfs_event_follow events.sh
  _anfs_report_parse_id "$id" || anfs_fail 2 "'$id' is no report id (r-<date>-<n>, or owner/repo#<n>)"
  _anfs_report_scopes
  anfs_event_follow_init
  _R_WAIT_ID="$id" _R_WAIT_RC=0
  _anfs_report_state "$id" || _R_WAIT_RC=$?
  case "$_R_WAIT_RC" in
    0) _anfs_report_say_state "$id"; return 0 ;;
    2) anfs_fail 2 "$_R_DETAIL" ;;
    3) anfs_warn "$_R_DETAIL; waiting for an event" ;;
  esac
  # closed with no fix: nothing to wait for (1)
  if [[ "$_R_STATUS" == closed ]]; then _anfs_report_say_state "$id"; return 1; fi
  if anfs_event_follow _anfs_report_wait_event $(( EPOCHSECONDS + timeout )); then
    [[ "$_R_WAIT_RC" != 2 ]] || anfs_fail 2 "$_R_DETAIL"
    _anfs_report_say_state "$id"
    [[ "$_R_STATUS" != closed ]] || return 1
    return 0
  fi
  [[ "$_R_WAIT_RC" != 3 ]] || _R_STATUS=unknown
  anfs_json_on || anfs_warn "timed out after ${timeout}s"
  _anfs_report_say_state "$id"
  return 1
}

cmd_bug_close() {
  local id="$1" commit="${CLI_OPT[commit]:-}" src="${CLI_OPT[source]:-}" reason="${CLI_OPT[reason]:-}" day st s
  reason="${reason//[$'\n\r\t']/ }"
  [[ -n "$commit" || -n "$reason" ]] || cli_usage_err "--commit is required (or --reason, to close with no fix)"
  [[ -z "$commit" || "$commit" =~ ^[0-9a-fA-F]{7,40}$ ]] || cli_usage_err "--commit is a commit's sha (7 to 40 hex digits)"
  [[ -n "$commit" || -z "$src" ]] || cli_usage_err "--source goes with --commit"
  _anfs_report_parse_id "$id" || anfs_fail 2 "'$id' is no report id (r-<date>-<n>, or owner/repo#<n>)"
  gitsrc_collect
  [[ -z "$src" ]] || _anfs_report_is_source "$src" || anfs_die "--source $src: no such source (anfs source list)"
  printf -v day '%(%Y-%m-%d)T' -1
  local -a data=()
  if [[ "$_R_KIND" == file ]]; then
    if [[ -n "$commit" ]]; then
      [[ -n "$src" ]] || { _anfs_report_core; src="$REPLY"; }
      st="fixed in $src $commit${reason:+: $reason} ($day)"
      data=("commit=$commit" "source=$src")
    else
      st="closed: $reason ($day)"
    fi
    [[ -z "$reason" ]] || data+=("reason=$reason")
    _anfs_report_set_status "$id" "$st" report.closed ${data[@]+"${data[@]}"}
    if anfs_json_on; then anfs_result id "$id" status "$([[ -n "$commit" ]] && echo fixed || echo closed)" source "$src" commit "$commit" reason "$reason" file "$_R_FILE" record "$_R_REC"
    else anfs_info "$id: ${st% ($day)} ($(anfs_display "$_R_FILE"))"
    fi
    return 0
  fi
  if [[ -n "$commit" && -z "$src" ]]; then
    for s in ${GITSRC_NAMES[@]+"${GITSRC_NAMES[@]}"}; do
      _anfs_report_source_repo "$s" && [[ "$REPLY" == "$_R_REPO" ]] && { src="$s"; break; }
    done
    [[ -n "$src" ]] || anfs_die "no source has $_R_REPO as its origin: name it with --source"
  fi
  anfs_require gh "brew install gh"
  if [[ -n "$commit" ]]; then
    gh issue comment "$_R_NUM" --repo "$_R_REPO" --body "Fixed in $src $commit (anfs bug close, $day)${reason:+$'\n\n'$reason}" >/dev/null ||
      anfs_die "gh issue comment on $id failed"
    gh issue close "$_R_NUM" --repo "$_R_REPO" >/dev/null || anfs_die "gh issue close on $id failed"
    data=("commit=$commit" "source=$src")
  else
    gh issue comment "$_R_NUM" --repo "$_R_REPO" --body "Closed: $reason (anfs bug close, $day)" >/dev/null ||
      anfs_die "gh issue comment on $id failed"
    gh issue close "$_R_NUM" --repo "$_R_REPO" --reason "not planned" >/dev/null || anfs_die "gh issue close on $id failed"
  fi
  [[ -z "$reason" ]] || data+=("reason=$reason")
  _anfs_report_event_log --machine report.closed "$id" ${data[@]+"${data[@]}"}
  if anfs_json_on; then anfs_result id "$id" status "$([[ -n "$commit" ]] && echo fixed || echo closed)" source "$src" commit "$commit" reason "$reason"
  elif [[ -n "$commit" ]]; then anfs_info "$id: fixed in $src $commit, closed"
  else anfs_info "$id: closed: $reason"
  fi
}

cmd_bug_reopen() {
  local id="$1" reason="${CLI_OPT[reason]:-}"
  reason="${reason//[$'\n\r\t']/ }"
  _anfs_report_parse_id "$id" || anfs_fail 2 "'$id' is no report id (r-<date>-<n>, or owner/repo#<n>)"
  local -a data=()
  [[ -z "$reason" ]] || data=("reason=$reason")
  if [[ "$_R_KIND" == file ]]; then
    _anfs_report_set_status "$id" open report.reopened ${data[@]+"${data[@]}"}
    if anfs_json_on; then anfs_result id "$id" status open reason "$reason" file "$_R_FILE" record "$_R_REC"
    else anfs_info "$id: open again ($(anfs_display "$_R_FILE"))"
    fi
    return 0
  fi
  anfs_require gh "brew install gh"
  gh issue reopen "$_R_NUM" --repo "$_R_REPO" >/dev/null || anfs_die "gh issue reopen on $id failed"
  gh issue comment "$_R_NUM" --repo "$_R_REPO" --body "Reopened${reason:+: $reason} (anfs bug reopen)" >/dev/null ||
    anfs_die "gh issue comment on $id failed"
  _anfs_report_event_log --machine report.reopened "$id" ${data[@]+"${data[@]}"}
  if anfs_json_on; then anfs_result id "$id" status open reason "$reason"
  else anfs_info "$id: open again"
  fi
}

cmd_bug_note() {
  local id="$1" bodyfile="${CLI_OPT[body-file]:-}" text day rec tmp
  [[ -n "$bodyfile" ]] || cli_usage_err "--body-file is required (- reads stdin)"
  if [[ "$bodyfile" == - ]]; then
    text=$(cat)
  else
    [[ -f "$bodyfile" ]] || anfs_die "--body-file: no file $bodyfile"
    text=$(< "$bodyfile")
  fi
  [[ -n "${text//[[:space:]]/}" ]] || cli_usage_err "the note is empty"
  _anfs_report_parse_id "$id" || anfs_fail 2 "'$id' is no report id (r-<date>-<n>, or owner/repo#<n>)"
  printf -v day '%(%Y-%m-%d)T' -1
  if [[ "$_R_KIND" == file ]]; then
    _anfs_report_dest
    [[ "$_R_TO" == file ]] || anfs_fail 2 "$id is a file's report, and ANFS_REPORT_TO is github"
    _anfs_report_record_of "$id" "$_R_FILE" ||
      anfs_fail 2 "no report $id in $(anfs_display "$_R_RDIR"), another scope's records or $(anfs_display "$_R_FILE")"
    rec="$REPLY"
    printf '\n### Note (%s)\n\n%s\n' "$day" "$text" >> "$rec" || anfs_die "could not write $(anfs_display "$rec")"
    _anfs_report_event_log --at "${_R_FILE%/*}" report.noted "$id"
    _anfs_report_render_unless_anfsd noted "$id" "$rec" "$_R_FILE"
    if anfs_json_on; then anfs_result id "$id" noted? true file "$_R_FILE" record "$rec"
    else anfs_info "$id: noted ($(anfs_display "$_R_FILE"))"
    fi
    return 0
  fi
  anfs_require gh "brew install gh"
  tmp=$(mktemp "${TMPDIR:-/tmp}/anfs-report.XXXXXX")
  printf '%s\n\n(anfs bug note, %s)\n' "$text" "$day" > "$tmp"
  if ! gh issue comment "$_R_NUM" --repo "$_R_REPO" --body-file "$tmp" >/dev/null; then
    rm -f "$tmp"
    anfs_die "gh issue comment on $id failed"
  fi
  rm -f "$tmp"
  _anfs_report_event_log --machine report.noted "$id"
  if anfs_json_on; then anfs_result id "$id" noted? true
  else anfs_info "$id: noted"
  fi
}

# A file report's record gets the Status value; the event (closed, reopened) logged with its
# data, then the file rendered unless anfsd's sink will. _R_FILE and _R_REC set
_anfs_report_set_status() {
  local id="$1" st="$2" type="$3" rec tmp
  shift 3
  _anfs_report_dest
  [[ "$_R_TO" == file ]] || anfs_fail 2 "$id is a file's report, and ANFS_REPORT_TO is github"
  _anfs_report_record_of "$id" "$_R_FILE" ||
    anfs_fail 2 "no report $id in $(anfs_display "$_R_RDIR"), another scope's records or $(anfs_display "$_R_FILE")"
  rec="$REPLY"
  # the record's Status line only (a temp file beside it, mv)
  tmp=$(mktemp "${rec%/*}/.${rec##*/}.XXXXXX") || anfs_die "cannot write beside $(anfs_display "$rec")"
  if ! awk -v st="Status: $st" '
      !done && /^Status: / { print st; done = 1; next }
      { print }
    ' "$rec" > "$tmp" || ! mv -f -- "$tmp" "$rec"; then
    rm -f -- "$tmp"
    anfs_die "could not write $(anfs_display "$rec")"
  fi
  _R_REC="$rec"
  _anfs_report_event_log --at "${_R_FILE%/*}" "$type" "$id" "$@"
  _anfs_report_render_unless_anfsd "${type#report.}" "$id" "$rec" "$_R_FILE"
}

# --- check ----------------------------------------------------------------------------------

# One check row into the rows; a fail marks the run
_anfs_report_row() {
  _R_ROWS+=("$1$ANFS_US$2$ANFS_US$3")
  [[ "$2" == ok ]] || _R_FAILED=1
}

# Where ANFS_REPORT_TO's value is from, into REPLY: config.sh's FROM and its file
_anfs_report_to_from() {
  local i
  REPLY="built in"
  if declare -F _anfs_config_collect >/dev/null; then
    _anfs_config_collect anfs
    for i in "${!_CF_NAMES[@]}"; do
      [[ "${_CF_NAMES[$i]}" == ANFS_REPORT_TO ]] || continue
      REPLY="${_CF_FROM[$i]}${_CF_FILES[$i]:+, $(anfs_display "${_CF_FILES[$i]}")}"
      return 0
    done
  fi
  [[ -z "${ANFS_REPORT_TO:-}" ]] || REPLY=env
}

_anfs_report_check_file() {
  local f="$1" d
  # in a docs store: the reports are its items (dsm new item), the file a stub
  if _anfs_report_store_at "$f"; then
    if [[ -d "$_R_STORE/items" && -w "$_R_STORE/items" ]]; then
      _anfs_report_row file ok "$(anfs_display "$f"): in docs store $(anfs_display "$_R_STORE"), reports are its items"
    else _anfs_report_row file fail "$(anfs_display "$_R_STORE/items"): not a writable directory"
    fi
    return 0
  fi
  if [[ -e "$f" ]]; then
    if [[ -f "$f" && -w "$f" ]]; then _anfs_report_row file ok "$(anfs_display "$f"): writable"
    else _anfs_report_row file fail "$(anfs_display "$f"): not a writable file"
    fi
    return 0
  fi
  d="${f%/*}"
  while [[ -n "$d" && ! -e "$d" ]]; do d="${d%/*}"; done
  [[ -n "$d" ]] || d=/
  if [[ -d "$d" && -w "$d" ]]; then _anfs_report_row file ok "$(anfs_display "$f"): will be created"
  else _anfs_report_row file fail "$(anfs_display "$f"): cannot be created ($(anfs_display "$d") is not writable)"
  fi
}

_anfs_report_check_skill() {
  local agents have status dir l="$HOME/.agents/skills/$ANFS_REPORT_SKILL"
  _anfs_report_need anfs_skill_load skill.sh
  # A source's skill is linked (psm, plan resources/03-skills): the links say, no npx needed
  if [[ -L "$l" ]]; then
    if ! dir=$(cd -P -- "$l" 2>/dev/null && pwd -P); then
      _anfs_report_row skill fail "$ANFS_REPORT_SKILL: a dangling link (psm prune, then psm install anfs/$ANFS_REPORT_SKILL)"
      return 0
    fi
    case "$(anfs_skill_link_state "$HOME" user "$ANFS_REPORT_SKILL" "$dir")" in
      ok) _anfs_report_row skill ok "$ANFS_REPORT_SKILL: linked for every harness" ;;
      *)  _anfs_report_row skill fail "$ANFS_REPORT_SKILL: linked, not in every harness's folder (psm sync)" ;;
    esac
    return 0
  fi
  if ! anfs_skill_require 2>/dev/null; then
    _anfs_report_row skill fail "npx not found, so the skills CLI cannot say (ppm install node)"
    return 0
  fi
  anfs_skill_load -g
  agents=$(anfs_skill_agents 2>/dev/null) || agents=""
  have=$(anfs_skill_installed_agents "$ANFS_REPORT_SKILL") || have=""
  status=$(anfs_skill_status "$ANFS_REPORT_SKILL" "$agents")
  case "$status" in
    ok)      _anfs_report_row skill ok "$ANFS_REPORT_SKILL: installed for ${have:-every agent}" ;;
    partial) _anfs_report_row skill fail "$ANFS_REPORT_SKILL: installed for ${have:-none}, not every agent (psm sync)" ;;
    *)       _anfs_report_row skill fail "$ANFS_REPORT_SKILL: not installed (psm install anfs/$ANFS_REPORT_SKILL)" ;;
  esac
}

cmd_bug_check() {
  local out s from
  _R_ROWS=() _R_FAILED=""
  gitsrc_collect
  _anfs_report_to_from; from="$REPLY"
  if _anfs_report_dest_try; then
    _anfs_report_row report-to ok "${ANFS_REPORT_TO:-github} ($from)"
  else
    _anfs_report_row report-to fail "$_R_WHY ($from)"
  fi
  if [[ "$_R_TO" == file ]]; then
    _anfs_report_check_file "$_R_FILE"
  elif [[ "$_R_TO" == github ]]; then
    if command -v gh >/dev/null; then
      _anfs_report_row gh ok "$(anfs_display "$(command -v gh)")"
      if out=$(gh auth status 2>&1); then
        _anfs_report_row gh-auth ok "logged in"
      else
        _anfs_report_row gh-auth fail "gh auth status: ${out%%$'\n'*} (gh auth login)"
      fi
    else
      _anfs_report_row gh fail "not on PATH (brew install gh)"
      _anfs_report_row gh-auth fail "gh is not on PATH"
    fi
    # the sources of the tool's own organisation that hold packages (core's, and its siblings'):
    # where a report about the toolkit goes
    local core_id core_org i
    _anfs_report_core; core_id="$REPLY" core_org="${REPLY%%/*}"
    local -a own=()
    for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
      [[ "${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}" == "$core_org" ]] || continue
      gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
      [[ "${GITSRC_NAMES[$i]}" == "$core_id" || -d "$REPLY/packages" ]] && own+=("${GITSRC_NAMES[$i]}")
    done
    [[ ${#own[@]} -gt 0 ]] || own=("$core_id")
    for s in "${own[@]}"; do
      if ! _anfs_report_is_source "$s"; then
        _anfs_report_row "origin $s" fail "$s is not a source (anfs source list)"
      elif _anfs_report_source_repo "$s"; then
        _anfs_report_row "origin $s" ok "$REPLY"
      else
        _anfs_report_row "origin $s" fail "$_R_WHY"
      fi
    done
  fi
  _anfs_report_check_skill
  printf '%s\n' "${_R_ROWS[@]}" | anfs_table
  [[ -z "$_R_FAILED" ]]
}
