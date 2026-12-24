#!/usr/bin/env bash
# gitsrc — the organisations and their sources: three layers of lists merged into one view, one
# directory per source, and the `organization` and `source` commands' work. anfs owns them
# (`anfs organization`, `anfs source`, configured by anfs_gitsrc_env at the bottom); every anfs
# tool reads its own top-level directory of each source.
#
# Like everything in lib/anfs/ (what every tool sources), it only defines functions, depends on no
# tool, and is safe under `set -euo pipefail`. It is written for the bash floor (5.2, see bash.sh).
# It is configured with variables:
#
#   GITSRC_TOOL           name used in messages and usage (anfs)
#   GITSRC_LIST           the machine's list (~/.config/anfs/machine.yml): the highest layer,
#                         and the only file the commands write
#   GITSRC_ORGS_DIR       the organisations' declarations (~/.config/anfs/organizations/<org>.yml),
#                         each a link to the $GITSRC_DECL at the top of that organisation's default
#                         source (gitsrc_org_link)
#   GITSRC_DEFAULT_LIST   the tool's own list (inside the installed tool, read-only); the lowest
#                         layer. Empty: none
#   GITSRC_DECL           an organisation's own declaration, at the top of its default source
#                         (organization.yml)
#   GITSRC_REPOS_DIR      where sources are checked out: <org>/<label>
#   GITSRC_CACHE_DIR      holds updated/<org>/<label>: epoch of each repo's last clone or pull
#   GITSRC_VIEW_FILE      a file gitsrc_collect keeps its merged view and the lists' rows in,
#                         keyed by the exact text of each list: read back when they are
#                         unchanged, so a process that only reads the view (a tab press) runs no
#                         yq. Unset: not kept. A warning is not said again from it
#                         (resolve.sh's completion sets it)
#   GITSRC_UPDATE_TTL     seconds before a repo is stale for gitsrc_update_stale (default 86400)
#   GITSRC_QUIET_SKIPPED  true: report repos skipped for local changes only via debug
#   GITSRC_LINK_LOCAL     true: a local-path source is used where it is; false: it is linked at
#                         $GITSRC_REPOS_DIR/<org>/<label> by `source update` (anfs)
#   GITSRC_GITHUB         where an owner's repositories are (default https://github.com; anfs:
#                         ANFS_GITHUB)
#   GITSRC_SSH            true: a URL made from an origin on github.com is the ssh one, else https
#                         (anfs: ANFS_GITHUB_SSH)
#   GITSRC_DIRS           top-level directories `source list` reports a source as providing
#   GITSRC_STATE_DIR      where the last merged view is recorded (sources.view): with anfs_event_log
#                         loaded, every difference since is an event (gitsrc_view_sync)
#   GITSRC_HOOKS_WIRE     true: `source update` wires each source to core's git hook runner: one
#                         with no core.hooksPath is pointed at it (repo.sh's anfs_repo_hooks_wire),
#                         one naming core's runner elsewhere is moved to its fixed place
#                         (anfs_repo_hooks_repair)
#   GITSRC_DRY            true while a command only plans (-n: gitsrc_dry_run): each write says
#                         what it would do (gitsrc_plan) and does nothing
#
# The machine's list and the tool's own are organisations, keyed by label:
#
#   organizations:
#     rjayroach: {resolve: auto, priority: 1}
#     lgat: {origin: lgat-io, priority: 2}
#     anfs:
#       origin: anfs-io
#       resolve: auto
#       sources:
#         kernel: {origin: system}
#         extensions: {origin: stack}
#
# An organisation's own organization.yml has its sources only, complete:
#
#   sources:
#     anfs: {origin: .anfs}
#     kernel: {origin: system}
#
# Keys of an organisation: origin (its GitHub owner; default its name), resolve (auto: a bare
# name, and a dependency, may resolve to its sources; explicit, the default: only a full name
# <org>/<name> reaches them), priority (a plain number, lower wins; none: after every numbered
# one, the tool's own organisation last), ui (true: the ui shows it; default false), sources.
# Keys of a source: origin (a repository's name at the organisation's owner, default its label;
# with a : or a /, a URL or a local path), ref (a tag or a branch `source update` checks out),
# clone (false: declared, not cloned here). Every organisation has its default source anfs
# (origin .anfs), checked out at sources/<org>/anfs; any other at sources/<org>/<label>.
#
# The merge, lowest layer first: the tool's own list, each organisation's organization.yml, the
# machine's list; a higher layer's value of a key wins. A value's layer is the layer that states
# it; a source's layer the lowest that declares it.
# One clone at one path (repo.sh), from the directory this file really lives in: its link resolved,
# so a pull that brings repo.sh works before anfs/core is installed again
_gitsrc_self="${BASH_SOURCE[0]}"
[[ "$_gitsrc_self" == */* ]] || _gitsrc_self="./$_gitsrc_self"
while [[ -L "$_gitsrc_self" ]]; do
  _gitsrc_link=$(readlink "$_gitsrc_self")
  [[ "$_gitsrc_link" == /* ]] || _gitsrc_link="${_gitsrc_self%/*}/$_gitsrc_link"
  _gitsrc_self="$_gitsrc_link"
done
# shellcheck source=/dev/null
source "${_gitsrc_self%/*}/repo.sh"
# the kinds register (kinds.sh), when the caller did not source paths.sh
# shellcheck source=/dev/null
declare -F anfs_kinds_load >/dev/null || source "${_gitsrc_self%/*}/kinds.sh"
# The words the ui keeps (reserved-names, below): the data file beside this library
GITSRC_RESERVED_FILE="${GITSRC_RESERVED_FILE:-${_gitsrc_self%/*}/reserved-names}"
unset _gitsrc_self _gitsrc_link

: "${GITSRC_DECL:=organization.yml}"

# anfs_debug (log.sh) when the tool loaded it; else the tool's own debug, if it has one
gitsrc_debug() {
  if declare -F anfs_debug >/dev/null; then anfs_debug "$@"
  elif declare -F debug >/dev/null; then debug "$@"
  fi
  return 0
}

# True when a list of any layer is there to read (the machine's, an organisation's, the default)
gitsrc_any_list() {
  local f
  [[ -n "${GITSRC_LIST:-}" && -f "$GITSRC_LIST" ]] && return 0
  [[ -n "${GITSRC_DEFAULT_LIST:-}" && -f "$GITSRC_DEFAULT_LIST" ]] && return 0
  [[ -n "${GITSRC_ORGS_DIR:-}" ]] || return 1
  for f in "$GITSRC_ORGS_DIR"/*.yml; do [[ ! -f "$f" ]] || return 0; done
  return 1
}

# True for a git URL, false for a local path
gitsrc_is_git_url() {
  [[ "$1" == git@* || "$1" == *://* ]]
}

# The rows of list <file> into GITSRC_E_*, in its order: an organisations file (the machine's,
# the tool's default: `organizations:`) gives organisations (GITSRC_E_O_*) and their sources; an
# organisation's own organization.yml (`sources:`) gives sources only, of organisation <org>. Each
# source: GITSRC_E_S_ORGS, _NAMES (its label), _ORIGINS (empty: not stated), _REFS, _CLONES
# (true, false, empty: not stated); each organisation: GITSRC_E_O_NAMES, _ORIGINS, _RESOLVE,
# _PRIOS, _UIS (true: ui: true; else empty). None when there is no such file. YAML through yq; what
# a file held is kept with what it read to, so a process that reads the lists again and again
# (every lookup collects) runs yq once per list until one changes.
declare -gA _GITSRC_MEMO_TEXT=() _GITSRC_MEMO_ROWS=()

# Whether a list of <top> (organizations, sources) with <text> is read by yq (an organization.yml
# may declare its name: alone: its default source is its only one)
_gitsrc_list_parsed() {
  [[ "$2" == *"$1:"* || ( "$1" == sources && "$2" == *"name:"* ) ]]
}

# The yq expression that reads a list of <top> to its rows, into REPLY. The url last of each row's
# fields, the others behind "=": an empty field between tabs would be lost (a tab is IFS whitespace)
_gitsrc_list_expr() {
  local src='(.value // {}) as $s | ["S", "=" + $o, .key, "=" + ($s.ref // "" | tostring), "=" + (if $s.clone == null then "" else ($s.clone | tostring) end), "=" + ($s.origin // "" | tostring)] | join("	")'
  if [[ "$1" == sources ]]; then
    REPLY='(["N", "=" + (.name // "" | tostring)] | join("	")), ("" as $o | (.sources // {}) | to_entries | .[] | '"$src"')'
  else
    REPLY='(.organizations // {}) | to_entries | .[] | .key as $o | (.value // {}) as $v
        | ((["O", $o, "=" + ($v.resolve // "" | tostring), "=" + ($v.priority // "" | tostring),
            "=" + ($v.ui // "" | tostring), "=" + ($v.origin // "" | tostring)] | join("	")),
          (($v.sources // {}) | to_entries | .[] | '"$src"'))'
  fi
}

# gitsrc_read_list's memo for every list of <top> among <file>... it has not read as it is now,
# in one yq for them all (a process's first collect reads the machine's lists and each
# organisation's declaration: one yq each, otherwise). Each row behind its file's index; when the
# run fails (a list that does not parse) or a row is not one line, nothing is kept, and each list
# is read on its own, its warning said there.
_gitsrc_lists_prime() {
  local top="$1" f text out line i
  shift
  local -a want=() texts=() rows=()
  for f in "$@"; do
    [[ -n "$f" && -f "$f" ]] || continue
    IFS= read -r -d '' text < "$f" || true
    [[ -z "${_GITSRC_MEMO_TEXT[$f]+x}" || "${_GITSRC_MEMO_TEXT[$f]}" != "$text" ]] || continue
    _gitsrc_list_parsed "$top" "$text" || continue
    want+=("$f") texts+=("$text") rows+=("")
  done
  (( ${#want[@]} > 1 )) || return 0
  _gitsrc_list_expr "$top"
  out=$(yq -p yaml -o yaml -r 'fileIndex as $fi | ('"$REPLY"') | ($fi | tostring) + "'$'\x1f''" + .' "${want[@]}" 2>/dev/null) || return 0
  while IFS= read -r line; do
    [[ "$line" != --- ]] || continue
    i="${line%%$'\x1f'*}"
    [[ "$line" == *$'\x1f'* && "$i" =~ ^[0-9]+$ && -n "${want[$i]:-}" ]] || return 0
    rows[i]+="${line#*$'\x1f'}"$'\n'
  done <<< "$out"
  for i in "${!want[@]}"; do
    _GITSRC_MEMO_TEXT[${want[$i]}]="${texts[$i]}" _GITSRC_MEMO_ROWS[${want[$i]}]="${rows[$i]}"
  done
}
gitsrc_read_list() {
  local file="$1" org="${2:-}" text="" rows="" kind a b c d e f top="organizations"
  GITSRC_E_O_NAMES=() GITSRC_E_O_ORIGINS=() GITSRC_E_O_RESOLVE=() GITSRC_E_O_PRIOS=() GITSRC_E_O_UIS=()
  GITSRC_E_S_ORGS=() GITSRC_E_S_NAMES=() GITSRC_E_S_ORIGINS=() GITSRC_E_S_REFS=() GITSRC_E_S_CLONES=()
  GITSRC_E_NAME=""
  [[ -n "$file" && -f "$file" ]] || return 0
  [[ -z "$org" ]] || top=sources
  IFS= read -r -d '' text < "$file" || true
  if [[ -n "${_GITSRC_MEMO_TEXT[$file]+x}" && "${_GITSRC_MEMO_TEXT[$file]}" == "$text" ]]; then
    rows="${_GITSRC_MEMO_ROWS[$file]}"
  elif _gitsrc_list_parsed "$top" "$text"; then
    _gitsrc_list_expr "$top"
    if ! rows=$(yq -p yaml -o yaml -r "$REPLY" "$file" 2>/dev/null); then
      _gitsrc_warn "$file is not a list of $top ($top: {<label>: {...}}); ignoring it"
      rows=""
    fi
    [[ -z "$rows" ]] || rows+=$'\n'
  elif [[ "$text" =~ [^[:space:]] ]] && grep -qvE '^[[:space:]]*(#|$)' <<< "$text"; then
    _gitsrc_warn "$file is not a list of $top ($top: {<label>: {...}}); ignoring it"
  fi
  _GITSRC_MEMO_TEXT[$file]="$text" _GITSRC_MEMO_ROWS[$file]="$rows"
  while IFS=$'\t' read -r kind a b c d e f; do
    case "$kind" in
      N) GITSRC_E_NAME="${a#=}" ;;
      O)
        b="${b#=}" c="${c#=}" d="${d#=}" e="${e#=}"
        case "$b" in auto|explicit|"") ;; *)
          _gitsrc_warn "$file: organisation '$a' has resolve: '$b' (auto or explicit); ignoring it"; b="" ;;
        esac
        if [[ -n "$c" && ! "$c" =~ ^[0-9]+$ ]]; then
          _gitsrc_warn "$file: organisation '$a' has priority '$c', not a number (1 wins over 2); ignoring it"; c=""
        fi
        case "$d" in true|"") ;; false) d="" ;; *)
          _gitsrc_warn "$file: organisation '$a' has ui: '$d' (true or false); ignoring it"; d="" ;;
        esac
        GITSRC_E_O_NAMES+=("$a") GITSRC_E_O_RESOLVE+=("$b") GITSRC_E_O_PRIOS+=("$c") GITSRC_E_O_UIS+=("$d")
        GITSRC_E_O_ORIGINS+=("$e") ;;
      S)
        a="${a#=}"
        [[ -z "$org" ]] || a="$org"
        c="${c#=}" d="${d#=}" e="${e#=}"
        case "$d" in true|false|"") ;; *)
          _gitsrc_warn "$file: source '$a/$b' has clone: '$d' (true or false); ignoring it"; d="" ;;
        esac
        GITSRC_E_S_ORGS+=("$a") GITSRC_E_S_NAMES+=("$b") GITSRC_E_S_REFS+=("$c") GITSRC_E_S_CLONES+=("$d")
        GITSRC_E_S_ORIGINS+=("$e") ;;
    esac
  done <<< "$rows"
}

# <url> as identity compares it, into REPLY: a git URL normalised (gitsrc_url_norm), a path with
# ~ expanded and no trailing slash
_gitsrc_url_key() {
  if gitsrc_is_git_url "$1"; then gitsrc_url_norm "$1"; return; fi
  local p="$1"
  [[ "$p" != "~"* ]] || p="$HOME${p:1}"
  [[ "$p" == / ]] || p="${p%/}"
  REPLY="$p"
}

# The default source's label (and, in an organisation, its directory: sources/<org>/anfs) and
# repository: one constant each
GITSRC_DEFAULT_DIR=anfs
GITSRC_DEFAULT_ORIGIN=.anfs

# Source <id>'s directory under GITSRC_REPOS_DIR, into REPLY: <org>/<label> (an organisation's
# label alone stands for its default source, <org>/anfs, here and in every lookup by id)
gitsrc_subdir() {
  if [[ "$1" == */* ]]; then REPLY="$1"; else REPLY="$1/$GITSRC_DEFAULT_DIR"; fi
}

# True when <name> may be an organisation's or a source's label: letters, digits, . _ - (no /),
# not starting with . or -
gitsrc_name_ok() {
  [[ "$1" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]]
}

# True when <id> is a source id, <org>/<label>
gitsrc_id_ok() {
  [[ "$1" == */* && "$1" != */*/* ]] && gitsrc_name_ok "${1%%/*}" && gitsrc_name_ok "${1#*/}"
}

gitsrc_source_url() {
  local oorigin="$1" origin="$2" base="${GITSRC_GITHUB:-https://github.com}"
  if [[ "$origin" == *[:/]* || "$origin" == "~"* ]]; then REPLY="$origin"; return 0; fi
  if [[ "${GITSRC_SSH:-false}" == true && "$base" == https://github.com ]]; then REPLY="git@github.com:$oorigin/$origin"
  else REPLY="${base%/}/$oorigin/$origin"
  fi
}

# The merged view (the header's rule). Organisations into GITSRC_O_NAMES (their labels, in
# bare-name order), _ORIGINS (the GitHub owner: the label when not stated), _RESOLVE (auto or
# explicit; explicit when not stated), _PRIOS (a number; empty: none), _UIS (true or empty), _LAYERS
# (machine, default: the highest that has it) and _MINE (1: the machine's list has it). Sources,
# every organisation's together in its order (its default source anfs first, then its
# declaration's, the tool's default's and the machine's), into GITSRC_NAMES (<org>/<label>),
# GITSRC_URLS, GITSRC_ORIGINS (as stated, else the label; the default source .anfs), GITSRC_REFS,
# GITSRC_CLONES (true, false), GITSRC_LAYERS (default, org, machine: the lowest that declares it),
# GITSRC_ORGS, GITSRC_MINE (add: only the machine's list declares it; ovr: the machine's list has
# an entry for a declared one; empty: none), and the organisation's GITSRC_RESOLVE, GITSRC_PRIOS
# and GITSRC_UIS. Computed once per content of the files read.
declare -g _GITSRC_VIEW_SIG="" _GITSRC_VIEW=""
gitsrc_collect() {
  local -a files=() layers=()
  local f t sig="" j o
  _gitsrc_view_load
  # the machine's list and the tool's default first: they say which organisations there are, so
  # which declarations are read
  _gitsrc_lists_prime organizations "${GITSRC_DEFAULT_LIST:-}" "${GITSRC_LIST:-}"
  gitsrc_read_list "${GITSRC_DEFAULT_LIST:-}"
  local -a d_orgs=(${GITSRC_E_O_NAMES[@]+"${GITSRC_E_O_NAMES[@]}"})
  gitsrc_read_list "${GITSRC_LIST:-}"
  local -a m_orgs=(${GITSRC_E_O_NAMES[@]+"${GITSRC_E_O_NAMES[@]}"})
  local -a all_orgs=() decl_orgs=()
  local -A seen=()
  for o in ${m_orgs[@]+"${m_orgs[@]}"} ${d_orgs[@]+"${d_orgs[@]}"}; do
    [[ -z "${seen[$o]:-}" ]] || continue
    seen[$o]=1 all_orgs+=("$o")
  done
  [[ -z "${GITSRC_DEFAULT_LIST:-}" ]] || { files+=("$GITSRC_DEFAULT_LIST") layers+=(default) decl_orgs+=(""); }
  if [[ -n "${GITSRC_ORGS_DIR:-}" && -d "$GITSRC_ORGS_DIR" ]]; then
    for o in ${all_orgs[@]+"${all_orgs[@]}"}; do
      f="$GITSRC_ORGS_DIR/$o.yml"
      [[ -f "$f" ]] || continue
      files+=("$f") layers+=(org) decl_orgs+=("$o")
    done
  fi
  files+=("${GITSRC_LIST:-}") layers+=(machine) decl_orgs+=("")
  local li; local -a decls=()
  for li in "${!files[@]}"; do [[ -z "${decl_orgs[$li]}" ]] || decls+=("${files[$li]}"); done
  _gitsrc_lists_prime sources ${decls[@]+"${decls[@]}"}
  for f in "${files[@]}"; do
    t=""
    [[ -z "$f" || ! -f "$f" ]] || { IFS= read -r -d '' t < "$f" || true; }
    sig+="$f"$'\x1e'"$t"$'\x1d'
  done
  sig+="${GITSRC_SSH:-}|${GITSRC_GITHUB:-}"
  sig+="|${GITSRC_DEFAULT_DIR:-}|${GITSRC_DEFAULT_ORIGIN:-}"
  if [[ "$sig" == "$_GITSRC_VIEW_SIG" ]]; then
    eval "$_GITSRC_VIEW"
    return 0
  fi

  local -A o_origin=() o_res=() o_prio=() o_ui=() o_lay=() o_mine=() o_pos=() klay=()
  local -A s_at=() 
  local -a ids=() s_org=() s_lab=() s_origin=() s_ref=() s_clone=() s_lay=() s_mine=() s_rank=()
  local li i k id lay rank
  # every organisation's default source, first in it
  for o in ${all_orgs[@]+"${all_orgs[@]}"}; do
    gitsrc_name_ok "$o" || { _gitsrc_warn "'$o' is not an organisation's label (letters, digits, . _ -); ignoring it"; continue; }
    i=${#ids[@]} id="$o/$GITSRC_DEFAULT_DIR"
    s_at[$id]=$i
    ids+=("$id") s_org+=("$o") s_lab+=("$GITSRC_DEFAULT_DIR") s_origin+=("") s_ref+=("") s_clone+=("")
    s_lay+=("") s_mine+=("") s_rank+=(0)
  done
  for li in "${!files[@]}"; do
    lay="${layers[$li]}"
    gitsrc_read_list "${files[$li]}" "${decl_orgs[$li]}"
    for j in "${!GITSRC_E_O_NAMES[@]}"; do
      o="${GITSRC_E_O_NAMES[$j]}"
      [[ -n "${s_at[$o/$GITSRC_DEFAULT_DIR]+x}" ]] || continue
      [[ -z "${GITSRC_E_O_ORIGINS[$j]}" ]] || { o_origin[$o]="${GITSRC_E_O_ORIGINS[$j]}"; klay[o:$o.origin]="$lay"; }
      [[ -z "${GITSRC_E_O_RESOLVE[$j]}" ]] || { o_res[$o]="${GITSRC_E_O_RESOLVE[$j]}"; klay[o:$o.resolve]="$lay"; }
      [[ -z "${GITSRC_E_O_PRIOS[$j]}" ]] || { o_prio[$o]="${GITSRC_E_O_PRIOS[$j]}"; klay[o:$o.priority]="$lay"; }
      [[ -z "${GITSRC_E_O_UIS[$j]}" ]] || { o_ui[$o]="${GITSRC_E_O_UIS[$j]}"; klay[o:$o.ui]="$lay"; }
      [[ -n "${o_lay[$o]:-}" ]] || o_lay[$o]="$lay"
      [[ "$lay" != machine ]] || o_mine[$o]=1
    done
    # the order a layer gives its sources within the organisation: the declaration's first, the
    # tool's default's after it, the machine's additions last
    case "$lay" in org) rank=1000 ;; default) rank=2000 ;; *) rank=3000 ;; esac
    for j in "${!GITSRC_E_S_NAMES[@]}"; do
      o="${GITSRC_E_S_ORGS[$j]}" k="${GITSRC_E_S_NAMES[$j]}"
      [[ -n "${s_at[$o/$GITSRC_DEFAULT_DIR]+x}" ]] || continue
      if ! gitsrc_name_ok "$k"; then
        _gitsrc_warn "${files[$li]}: '$k' is not a source's label (letters, digits, . _ -); ignoring it"
        continue
      fi
      id="$o/$k"
      if [[ -z "${s_at[$id]+x}" ]]; then
        i=${#ids[@]}
        s_at[$id]=$i
        ids+=("$id") s_org+=("$o") s_lab+=("$k") s_origin+=("") s_ref+=("") s_clone+=("")
        s_lay+=("$lay") s_mine+=("") s_rank+=("$((rank + j))")
        [[ "$lay" != machine ]] || s_mine[i]=add
      else
        i="${s_at[$id]}"
        # the default source is there with its organisation: its layer is the organisation's
        [[ -n "${s_lay[$i]}" || "$k" == "$GITSRC_DEFAULT_DIR" ]] || s_lay[i]="$lay"
        [[ "$lay" != machine || -n "${s_mine[$i]}" ]] || s_mine[i]=ovr
      fi
      [[ -z "${GITSRC_E_S_ORIGINS[$j]}" ]] || { s_origin[i]="${GITSRC_E_S_ORIGINS[$j]}"; klay[s:$id.origin]="$lay"; }
      [[ -z "${GITSRC_E_S_REFS[$j]}" ]] || { s_ref[i]="${GITSRC_E_S_REFS[$j]}"; klay[s:$id.ref]="$lay"; }
      [[ -z "${GITSRC_E_S_CLONES[$j]}" ]] || { s_clone[i]="${GITSRC_E_S_CLONES[$j]}"; klay[s:$id.clone]="$lay"; }
    done
  done
  # a default source's layer is its organisation's
  for i in "${!ids[@]}"; do
    [[ -n "${s_lay[$i]}" ]] || s_lay[i]="${o_lay[${s_org[$i]}]:-machine}"
  done

  # the organisations' order: a priority first (lowest first), then the machine's in its order,
  # the tool's own (its default list's) last
  local n=0
  local -A in_def=()
  for o in ${d_orgs[@]+"${d_orgs[@]}"}; do in_def[$o]=1; done
  for o in ${all_orgs[@]+"${all_orgs[@]}"}; do
    o_pos[$o]=$n; n=$((n + 1))
    [[ -z "${in_def[$o]:-}" ]] || o_pos[$o]=$((100000 + n))
  done
  # (each sorted in the shell, an insertion sort: a few organisations and sources, no fork at
  # every collect; a priority as printf's %d reads it)
  local -a oorder=() order=() k1=() k2=() k3=()
  local f1 f2 f3 j q
  for o in ${all_orgs[@]+"${all_orgs[@]}"}; do
    [[ -n "${s_at[$o/$GITSRC_DEFAULT_DIR]+x}" ]] || continue
    if [[ -n "${o_prio[$o]:-}" ]]; then f1=0; printf -v f2 '%d' "${o_prio[$o]}"; else f1=1 f2=0; fi
    f3="${o_pos[$o]}" j=${#oorder[@]}
    while (( j > 0 && (k1[j - 1] > f1 || (k1[j - 1] == f1 && (k2[j - 1] > f2 || (k2[j - 1] == f2 && k3[j - 1] > f3)))) )); do
      oorder[j]="${oorder[j - 1]}" k1[j]="${k1[j - 1]}" k2[j]="${k2[j - 1]}" k3[j]="${k3[j - 1]}"
      j=$((j - 1))
    done
    oorder[j]="$o" k1[j]="$f1" k2[j]="$f2" k3[j]="$f3"
  done
  local -A o_rank=()
  n=0
  for o in ${oorder[@]+"${oorder[@]}"}; do o_rank[$o]=$n; n=$((n + 1)); done
  # by organisation, then rank (a tie by the index, as text)
  k1=() k2=()
  for i in "${!ids[@]}"; do
    f1="${o_rank[${s_org[$i]}]:-0}" f2="${s_rank[$i]:-0}" j=${#order[@]}
    while (( j > 0 )); do
      q="${order[j - 1]}"
      (( k1[j - 1] > f1 || (k1[j - 1] == f1 && k2[j - 1] > f2) )) ||
        { (( k1[j - 1] == f1 && k2[j - 1] == f2 )) && [[ "$q" > "$i" ]]; } || break
      order[j]="$q" k1[j]="${k1[j - 1]}" k2[j]="${k2[j - 1]}"
      j=$((j - 1))
    done
    order[j]="$i" k1[j]="$f1" k2[j]="$f2"
  done

  GITSRC_O_NAMES=() GITSRC_O_ORIGINS=() GITSRC_O_RESOLVE=() GITSRC_O_PRIOS=() GITSRC_O_UIS=()
  GITSRC_O_LAYERS=() GITSRC_O_MINE=()
  declare -gA GITSRC_KLAY=()
  for k in "${!klay[@]}"; do GITSRC_KLAY[$k]="${klay[$k]}"; done
  for o in ${oorder[@]+"${oorder[@]}"}; do
    GITSRC_O_NAMES+=("$o") GITSRC_O_ORIGINS+=("${o_origin[$o]:-$o}") GITSRC_O_RESOLVE+=("${o_res[$o]:-explicit}")
    GITSRC_O_PRIOS+=("${o_prio[$o]:-}") GITSRC_O_UIS+=("${o_ui[$o]:-}") GITSRC_O_LAYERS+=("${o_lay[$o]:-machine}")
    GITSRC_O_MINE+=("${o_mine[$o]:-}")
  done
  GITSRC_NAMES=() GITSRC_URLS=() GITSRC_ORIGINS=() GITSRC_RESOLVE=() GITSRC_REFS=() GITSRC_PRIOS=()
  GITSRC_UIS=() GITSRC_LAYERS=() GITSRC_ORGS=() GITSRC_MINE=() GITSRC_CLONES=()
  local origin
  for i in ${order[@]+"${order[@]}"}; do
    o="${s_org[$i]}"
    origin="${s_origin[$i]}"
    [[ -n "$origin" ]] || { if [[ "${s_lab[$i]}" == "$GITSRC_DEFAULT_DIR" ]]; then origin="$GITSRC_DEFAULT_ORIGIN"; else origin="${s_lab[$i]}"; fi; }
    gitsrc_source_url "${o_origin[$o]:-$o}" "$origin" "${s_lab[$i]}"
    GITSRC_NAMES+=("${ids[$i]}") GITSRC_URLS+=("$REPLY") GITSRC_ORIGINS+=("$origin") GITSRC_REFS+=("${s_ref[$i]}")
    GITSRC_CLONES+=("${s_clone[$i]:-true}") GITSRC_LAYERS+=("${s_lay[$i]}") GITSRC_ORGS+=("$o")
    GITSRC_MINE+=("${s_mine[$i]}") GITSRC_RESOLVE+=("${o_res[$o]:-explicit}") GITSRC_PRIOS+=("${o_prio[$o]:-}")
    GITSRC_UIS+=("${o_ui[$o]:-}")
    gitsrc_debug "Source: $REPLY -> ${ids[$i]} (${s_lay[$i]}, resolve: ${o_res[$o]:-explicit}${o_prio[$o]:+, priority: ${o_prio[$o]}}${s_ref[$i]:+, ref: ${s_ref[$i]}}${s_clone[$i]:+, clone: ${s_clone[$i]}})"
  done
  _GITSRC_VIEW_SIG="$sig"
  # each one's declaration made global (a line each: declare -p escapes a newline in a value)
  _GITSRC_VIEW=$'\n'$(declare -p GITSRC_NAMES GITSRC_URLS GITSRC_ORIGINS GITSRC_RESOLVE GITSRC_REFS GITSRC_PRIOS GITSRC_UIS \
    GITSRC_LAYERS GITSRC_ORGS GITSRC_MINE GITSRC_CLONES GITSRC_O_NAMES GITSRC_O_ORIGINS GITSRC_O_RESOLVE \
    GITSRC_O_PRIOS GITSRC_O_UIS GITSRC_O_LAYERS GITSRC_O_MINE GITSRC_KLAY)
  _GITSRC_VIEW="${_GITSRC_VIEW//$'\n'declare -a /$'\n'declare -ga }"
  _GITSRC_VIEW="${_GITSRC_VIEW//$'\n'declare -A /$'\n'declare -gA }"
  _GITSRC_VIEW="${_GITSRC_VIEW#$'\n'}"
  [[ -z "${GITSRC_VIEW_FILE:-}" ]] || _gitsrc_view_keep "$GITSRC_VIEW_FILE"
}

# GITSRC_VIEW_FILE: the view, its key and the lists' rows (gitsrc_read_list's memo, keyed by each
# file's text), read once per process before the first collect; written after a collect that read
# a list anew, atomically. A file that is not one is ignored; failing to write it is no failure
_GITSRC_VIEW_LOADED=false
_gitsrc_view_load() {
  [[ -n "${GITSRC_VIEW_FILE:-}" ]] && ! $_GITSRC_VIEW_LOADED || return 0
  _GITSRC_VIEW_LOADED=true
  [[ -r "$GITSRC_VIEW_FILE" ]] || return 0
  local csig="" cview="" cmemo=""
  { IFS= read -r -d '' csig; IFS= read -r -d '' cview; IFS= read -r -d '' cmemo; } < "$GITSRC_VIEW_FILE" || true
  [[ -n "$cview" && "$cmemo" == "declare -gA _GITSRC_MEMO_TEXT="* ]] || return 0
  eval "$cmemo" 2>/dev/null || return 0
  _GITSRC_VIEW_SIG="$csig" _GITSRC_VIEW="$cview"
}
_gitsrc_view_keep() {
  local f="$1" t memo
  mkdir -p -- "${f%/*}" 2>/dev/null || return 0
  memo=$(declare -p _GITSRC_MEMO_TEXT _GITSRC_MEMO_ROWS | sed 's/^declare -A /declare -gA /')
  t="$f.$$"
  { printf '%s\0%s\0%s\0' "$_GITSRC_VIEW_SIG" "$_GITSRC_VIEW" "$memo" > "$t" && mv -f -- "$t" "$f"; } 2>/dev/null || rm -f -- "$t"
  return 0
}

# The position of collected organisation <label>, into REPLY; false when there is none
_gitsrc_org_at() {
  local i
  REPLY=""
  for i in "${!GITSRC_O_NAMES[@]}"; do
    [[ "${GITSRC_O_NAMES[$i]}" == "$1" ]] || continue
    REPLY="$i"
    return 0
  done
  return 1
}

# <path> as a person reads it (~ for HOME)
_gitsrc_disp() {
  case "$1" in "$HOME"/*) printf '~/%s\n' "${1#"$HOME"/}" ;; *) printf '%s\n' "$1" ;; esac
}

# The position of collected source <id>, into REPLY; false when there is none
_gitsrc_at() {
  local i id="$1"
  REPLY=""
  [[ "$id" == */* ]] || id="$id/$GITSRC_DEFAULT_DIR"
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$id" ]] || continue
    REPLY="$i"
    return 0
  done
  return 1
}

# The ref collected source <id> follows, into REPLY (empty: none, or no such source)
gitsrc_ref() {
  _gitsrc_at "$1" || return 0
  REPLY="${GITSRC_REFS[$REPLY]:-}"
}

# True when a bare name may resolve to collected source <id> (resolve: auto; or it is no
# source: only a listed explicit one is not). Call gitsrc_collect first.
gitsrc_auto() {
  _gitsrc_at "$1" || return 0
  [[ "${GITSRC_RESOLVE[$REPLY]:-auto}" == auto ]]
}

# Position of a source id in the collected sources (lower is higher priority); 9999 if absent
gitsrc_index() {
  if _gitsrc_at "$1"; then echo "$REPLY"; else echo 9999; fi
}

# Directory holding source $1: the clone under GITSRC_REPOS_DIR, or with GITSRC_LINK_LOCAL the
# local path itself. Uses the collected sources; an unknown id maps to GITSRC_REPOS_DIR.
gitsrc_dir() {
  gitsrc_dir_reply "$1"
  echo "$REPLY"
}

# gitsrc_dir into REPLY, in this shell (a loop over every source forks nothing)
gitsrc_dir_reply() {
  local i url id
  gitsrc_subdir "$1"
  id="$REPLY" REPLY="$GITSRC_REPOS_DIR/$REPLY"
  [[ "${GITSRC_LINK_LOCAL:-false}" == true ]] || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == "$id" ]] || continue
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

# --- source list -------------------------------------------------------------------------------

# The GITSRC_DIRS a source has, space-separated
gitsrc_provides() {
  local dir tld out=""
  dir=$(gitsrc_dir "$1")
  for tld in ${GITSRC_DIRS:-}; do
    [[ -d "$dir/$tld" ]] && out="$out $tld"
  done
  echo "${out# }"
}

# When source <id> (at <dir>) last fetched, as an epoch in REPLY (empty: never known): git's
# FETCH_HEAD (a fetch or a pull, anfs's or by hand), or the last clone or pull `source update`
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
# (URL: the clone's origin when cloned, since `source ssh` switches it and the list's URL is only used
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
  GITSRC_S_HOOKS="" GITSRC_S_HOOKS_STATE=none
  if anfs_repo_state "$GITSRC_S_PATH"; then
    anfs_repo_hooks "$GITSRC_S_PATH"; GITSRC_S_HOOKS="$REPLY" GITSRC_S_HOOKS_STATE="$ANFS_REPO_HOOKS"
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

# One row per collected source, in priority order (the columns of GITSRC_LIST_TABLE)
gitsrc_list_rows() {
  local i now name
  printf -v now '%(%s)T' -1
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    gitsrc_facts "$name" "${GITSRC_URLS[$i]}" "$now"
    _gitsrc_iso "$GITSRC_S_FETCHED"
    anfs_row "$name" "$GITSRC_S_STATE" "$ANFS_REPO_BRANCH" "$ANFS_REPO_AHEAD" "$ANFS_REPO_BEHIND" \
      "$GITSRC_S_FETCHED_AGO" "${GITSRC_RESOLVE[$i]}" "${GITSRC_PRIOS[$i]}" "$GITSRC_S_URL" "${GITSRC_LAYERS[$i]}" \
      "${GITSRC_ORGS[$i]}" "${GITSRC_ORIGINS[$i]}" "${GITSRC_CLONES[$i]}" "${GITSRC_UIS[$i]:-false}" "$(gitsrc_provides "$name")" \
      "$ANFS_REPO_UPSTREAM" "$REPLY" "$GITSRC_S_PATH" "$GITSRC_S_REF" "$GITSRC_S_HOOKS_STATE"
    [[ "$GITSRC_S_HOOKS_STATE" != missing ]] || GITSRC_HOOKS_MISSING+=("$name"$'\t'"$GITSRC_S_HOOKS"$'\t'"$GITSRC_S_PATH")
  done
}

# What `source list` and `source show` say of a source whose core.hooksPath is a directory that is
# not there (anfs_repo_hooks's missing: git runs no hook, silently): a warning, and what fixes it
# (source update moves core's runner; another path is the repo's own, set again by hand)
_gitsrc_hooks_warn() {
  local name="$1" path="$2" dir="$3"
  if anfs_repo_hooks_core "$path"; then
    _gitsrc_warn "$name: core.hooksPath $(_gitsrc_disp "$path") does not exist: no git hook runs there ($GITSRC_TOOL source update $name repairs it)"
  else
    _gitsrc_warn "$name: core.hooksPath $(_gitsrc_disp "$path") does not exist: no git hook runs there (point it at its hooks: git -C $(_gitsrc_disp "$dir") config core.hooksPath <dir>)"
  fi
}

# `source list`: the sources in priority order (lib/anfs/table.sh; --json has provides as a list, ui
# a boolean), in these columns: the command that runs it declares them (cli_cmd --table). The
# terminal's columns are where each stands (they fit 80 columns); the long ones (url, provides,
# path) are --json, --columns and `source show`'s. RESOLVE is explicit for a source whose resources
# only its full name reaches (resolve: explicit), else auto; PRIO the machine's priority (empty:
# none). layer is the lowest list that declares it (default, org, machine), org the organisation
# whose declaration that is. BRANCH is the tag a detached source is at (its ref: v0.50.0); ref is
# the ref its list gives it (--json, --columns; null: none). hooks is its own core.hooksPath's
# state (anfs_repo_hooks: none, ok, missing); a missing one is also a warning after the table.
# shellcheck disable=SC2034 # the command's declaration
GITSRC_LIST_TABLE="SOURCE:source STATUS:status BRANCH:branch AHEAD:ahead# BEHIND:behind# FETCHED:fetched_ago \
RESOLVE:resolve PRIO:priority# :url :layer :organization :origin :clone? :ui? :provides[] :upstream :fetched :path :ref :hooks"
gitsrc_list() {
  local rows h
  local -a GITSRC_HOOKS_MISSING part
  gitsrc_collect
  if [[ ${#GITSRC_NAMES[@]} -eq 0 ]] && ! gitsrc_any_list; then
    if anfs_json_on; then echo '[]'; else echo "No sources configured"; fi
    return 0
  fi
  gitsrc_view_sync
  # the rows first, in this shell, so the ones whose hooks are missing are known to warn of
  GITSRC_HOOKS_MISSING=()
  rows=$(mktemp "${TMPDIR:-/tmp}/gitsrc-list.XXXXXX")
  gitsrc_list_rows > "$rows"
  anfs_table < "$rows"
  rm -f -- "$rows"
  for h in ${GITSRC_HOOKS_MISSING[@]+"${GITSRC_HOOKS_MISSING[@]}"}; do
    IFS=$'\t' read -r -a part <<< "$h"
    _gitsrc_hooks_warn "${part[@]}"
  done
}
# `source list --fetch`, `source show --fetch`: fetch every clone (linked ones too: a fetch moves only
# the remote-tracking refs, never the branch or the working tree), or the named sources, or those
# matching the globs given with --match, all at once; a local directory and a missing source are
# skipped. Each failure is a warning (`<id>: fetch failed: <git's line>`); false when one
# failed. Nothing is pulled: that is `source update`.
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

# --- -n: the plan ------------------------------------------------------------------------------

GITSRC_DRY="${GITSRC_DRY:-false}"

# A line of the plan: what would change and why. Usage: gitsrc_plan <verb> <what (why)>
gitsrc_plan() { printf '  %-8s %s\n' "$1" "$2"; }

# The machine's list as a person knows it (the real one, under -n too), into REPLY
_gitsrc_list_disp() { REPLY=$(_gitsrc_disp "${GITSRC_PLAN_LIST:-$GITSRC_LIST}"); }

# <fn> [arg...] run as a plan (-n), nothing changed: the machine's list a temp copy the edits go
# to (so what each step decides sees the ones before it), nothing recorded (no view, no events,
# no cache), every clone, pull, link and git config said instead (GITSRC_DRY); then the list's
# lines that would change (none when it is refused). Its status is <fn>'s: a refusal is the
# real run's.
gitsrc_dry_run() {
  local real="${GITSRC_LIST:-}" tmpd rc=0 tmp
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/gitsrc-plan.XXXXXX") || return 1
  tmp="$tmpd/${real##*/}"
  [[ -n "$real" ]] || tmp="$tmpd/list.yml"
  [[ -z "$real" || ! -f "$real" ]] || cat -- "$real" > "$tmp"
  # git status writes no index refresh (GIT_OPTIONAL_LOCKS=0): a checkout is as it was
  ( export GIT_OPTIONAL_LOCKS=0
    GITSRC_PLAN_LIST="$real" GITSRC_PLAN_STATE="${GITSRC_STATE_DIR:-}" GITSRC_LIST="$tmp" GITSRC_DRY=true \
      GITSRC_STATE_DIR="" GITSRC_VIEW_FILE="" "$@" ) || rc=$?
  if (( rc == 0 )) && [[ -f "$tmp" ]] && ! cmp -s -- "${real:-/dev/null}" "$tmp" 2>/dev/null; then
    gitsrc_plan write "$(_gitsrc_disp "${real:-$tmp}") (this machine's list), its lines:"
    diff -U0 -- "$([[ -n "$real" && -f "$real" ]] && echo "$real" || echo /dev/null)" "$tmp" 2>/dev/null |
      grep -E '^[-+]' | grep -vE '^(---|\+\+\+) ' | sed 's/^/             /' || true
  fi
  rm -rf -- "$tmpd"
  return "$rc"
}

# --- source show -------------------------------------------------------------------------------

# show's keys (--detail): the fixed ones, then counts.<kind> for each kind in GITSRC_DIRS (the
# kinds register's resource kinds: paths.sh, anfs_gitsrc_env), so a kind added there is
# declared and counted by the same list. `cli_cmd ... --detail "$(gitsrc_show_detail)"`
# shellcheck disable=SC2034 # the command's declaration
GITSRC_SHOW_DETAIL="source:Name status branch ahead# behind# fetched_ago:- url:URL origin ref clone? layer organization resolve priority# ui? provides[] upstream \
fetched path linked?:- link:Links_to hooks:Git_hooks changed#:- untracked#:- \
commit{}:Last_commit commit.sha:SHA commit.subject commit.date counts{}:Resources"
gitsrc_show_detail() {
  local k out="$GITSRC_SHOW_DETAIL"
  for k in ${GITSRC_DIRS:-}; do out+=" counts.$k#"; done
  printf '%s\n' "$out"
}

# How many resources of kind <kind> source dir <dir> holds, into REPLY; false when it holds no
# <kind>/. By the file each holds, its manifest in the kinds register (what its tool reads): at
# any depth for a nested kind (spaces), the entries of its one file for an entries kind (isos)
_gitsrc_count_kind() {
  local d="$1" k="$2" m
  case "$k" in
    images) # images/; machines/images/ before anfs/pmm 0.15.0, still read for one release
      if [[ -d "$d/images" ]]; then _gitsrc_count "$d/images" image.yml; return 0; fi
      [[ -d "$d/machines/images" ]] || return 1
      _gitsrc_count "$d/machines/images" image.yml; return 0 ;;
  esac
  [[ -d "$d/$k" ]] || return 1
  anfs_kind_marker "$k" || REPLY=.
  m="${REPLY:-.}"
  if anfs_kind_has "$k" entries; then
    REPLY=0; [[ ! -f "$d/$k/$m" ]] || REPLY=$(yq 'length' "$d/$k/$m" 2>/dev/null) || REPLY=0
    [[ "$REPLY" =~ ^[0-9]+$ ]] || REPLY=0
  elif anfs_kind_has "$k" nested; then
    REPLY=$(find "$d/$k" -name "$m" -type f 2>/dev/null | wc -l); REPLY="${REPLY//[[:space:]]/}"
  else
    _gitsrc_count "$d/$k" "$m"
  fi
}

# The resources under <dir> whose directory holds <marker>, one level down; into REPLY
_gitsrc_count() {
  local -a m=()
  shopt -s nullglob
  m=("$1"/*/"$2")
  shopt -u nullglob
  REPLY=${#m[@]}
}

# `source show <id>`: one source, everything about it (detail.sh; GITSRC_SHOW_DETAIL). 69 when
# no list has it.
gitsrc_show() {
  local name="$1" i url="" now note="" k
  gitsrc_collect
  i=$(gitsrc_index "$name")
  if [[ "$i" == 9999 ]]; then
    if declare -F anfs_fail >/dev/null; then anfs_fail 69 "no source '$name' (anfs source list)"; fi
    echo "${GITSRC_TOOL:-anfs}: no source '$name'" >&2
    return 69
  fi
  name="${GITSRC_NAMES[$i]}"   # its id: a bare <org> is <org>/anfs
  url="${GITSRC_URLS[$i]}"
  printf -v now '%(%s)T' -1
  gitsrc_facts "$name" "$url" "$now"

  anfs_field source "$name"
  if [[ "$GITSRC_S_STATE" == dirty* ]]; then
    note="$ANFS_REPO_CHANGED changed, $ANFS_REPO_UNTRACKED untracked"
  fi
  anfs_field status "$GITSRC_S_STATE" "$note"
  note=""
  case "${GITSRC_LAYERS[$i]}" in
    default) note="the tool's own list" ;;
    org) note="${GITSRC_ORGS[$i]}'s $GITSRC_DECL ($(_gitsrc_disp "$GITSRC_ORGS_DIR/${GITSRC_ORGS[$i]}.yml"))" ;;
    machine) note="this machine's list ($(_gitsrc_disp "$GITSRC_LIST"))" ;;
  esac
  [[ "${GITSRC_LAYERS[$i]}" == machine || -z "${GITSRC_MINE[$i]}" ]] || note+="; this machine's list overrides it"
  anfs_field layer "${GITSRC_LAYERS[$i]}" "$note"
  anfs_field organization "${GITSRC_ORGS[$i]}"
  anfs_field origin "${GITSRC_ORIGINS[$i]}"
  if [[ "${GITSRC_CLONES[$i]}" == false ]]; then anfs_field --text false clone false "declared, not cloned here (anfs source add $name)"
  else anfs_field clone true
  fi
  if [[ "${GITSRC_RESOLVE[$i]}" == auto ]]; then anfs_field resolve auto
  else anfs_field resolve explicit "only a full name (${GITSRC_ORGS[$i]}/<name>) reaches its resources; none is installed by a bare one"
  fi
  if [[ -n "${GITSRC_PRIOS[$i]}" ]]; then anfs_field priority "${GITSRC_PRIOS[$i]}"
  else anfs_field --text none priority "" "after every numbered organisation, the tool's own last"
  fi
  anfs_field ui "${GITSRC_UIS[$i]:-false}"
  anfs_field url "$GITSRC_S_URL"
  if [[ -n "$GITSRC_S_REF" ]]; then
    if [[ -n "$GITSRC_S_TAG" && "$GITSRC_S_TAG" == "$GITSRC_S_REF" ]]; then note="a tag: detached at it"
    elif [[ -n "$ANFS_REPO_BRANCH" && "$ANFS_REPO_BRANCH" == "$GITSRC_S_REF" ]]; then note="a branch: checked out"
    else note="not checked out yet: anfs source update $name"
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
  case "$GITSRC_S_HOOKS_STATE" in
    ok) anfs_field --text "$(_gitsrc_disp "$GITSRC_S_HOOKS")" hooks "$GITSRC_S_HOOKS" ;;
    missing)
      anfs_field --text "$(_gitsrc_disp "$GITSRC_S_HOOKS")" hooks "$GITSRC_S_HOOKS" "does not exist: no git hook runs"
      _gitsrc_hooks_warn "$name" "$GITSRC_S_HOOKS" "$GITSRC_S_PATH" ;;
    *) anfs_field hooks "" ;;
  esac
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

# --- the machine's list: anfs organization, anfs source ----------------------------------------

# A new list's first lines (gitsrc_list_writable)
GITSRC_LIST_HEAD="# This machine's organisations and their sources, written by anfs organization and anfs
# source only. It is laid over the tool's own list and each organisation's organization.yml
# (anfs organization show: the merged view, each value's layer).
organizations:"

# True when list <file> may be written: it is there, or is made (with GITSRC_LIST_HEAD)
gitsrc_list_writable() {
  local f="$1"
  [[ -n "$f" ]] || { _gitsrc_err "no organisations list to write (GITSRC_LIST)"; return 1; }
  [[ -f "$f" ]] || { mkdir -p "${f%/*}"; printf '%s\n' "$GITSRC_LIST_HEAD" > "$f"; }
}

# yq: the list's shape as the commands write it: an organisation with no sources: an inline map,
# one with sources a block whose sources are inline maps
_GITSRC_STYLE='(.organizations[] | select(tag == "!!map" and (has("sources") | not))) style="flow"
  | (.organizations[] | select(tag == "!!map" and has("sources"))) style=""
  | (.organizations[] | select(tag == "!!map" and has("sources")) | .sources) style=""
  | (.organizations[] | select(tag == "!!map" and has("sources")) | .sources[]) style="flow"'

# Change list <file> by yq <expr> (its variables in the environment: strenv), in the commands'
# shape, and write it back in place: through a link (yq -i would put a plain file there), and only
# when the result is still a list of organisations. Comments are kept.
_gitsrc_list_edit() {
  local f="$1" expr="$2" out
  out=$(yq -p yaml -o yaml "($expr) | ($_GITSRC_STYLE)" "$f") || { _gitsrc_err "could not edit $(_gitsrc_disp "$f")"; return 1; }
  [[ "$out" == *"organizations:"* ]] || out="organizations: {}"$'\n'"$out"
  printf '%s\n' "$out" > "$f.$$" && mv -f -- "$f.$$" "$f.tmp.$$" && cat -- "$f.tmp.$$" > "$f" && rm -f -- "$f.tmp.$$" ||
    { rm -f -- "$f.$$" "$f.tmp.$$"; _gitsrc_err "could not write $(_gitsrc_disp "$f")"; return 1; }
}

# True when the machine's list has an entry for organisation <label> (with <label2>: for its source)
_gitsrc_mine_has() {
  [[ -f "$GITSRC_LIST" ]] || return 1
  if [[ $# -ge 2 ]]; then
    [[ "$(O="$1" S="$2" yq -r '.organizations[strenv(O)].sources | has(strenv(S))' "$GITSRC_LIST" 2>/dev/null)" == true ]]
  else
    [[ "$(O="$1" yq -r '.organizations // {} | has(strenv(O))' "$GITSRC_LIST" 2>/dev/null)" == true ]]
  fi
}

# The machine's entries made no bigger than they need to be: a source's entry with nothing in it
# goes when a lower layer declares the source, then an empty sources: map, then an organisation's
# entry with nothing in it when a lower layer has the organisation (<org> <lower-org> [<label>
# <lower-source>]: true or false)
_gitsrc_prune() {
  local o="$1" olow="$2" s="${3:-}" slow="${4:-false}"
  if [[ -n "$s" && "$slow" == true ]]; then
    O="$o" S="$s" _gitsrc_list_edit "$GITSRC_LIST" \
      'if (.organizations[strenv(O)].sources[strenv(S)] | length) == 0 then del(.organizations[strenv(O)].sources[strenv(S)]) else . end' || return 1
  fi
  O="$o" _gitsrc_list_edit "$GITSRC_LIST" \
    'if (.organizations[strenv(O)].sources | length) == 0 then del(.organizations[strenv(O)].sources) else . end' || return 1
  [[ "$olow" == true ]] || return 0
  O="$o" _gitsrc_list_edit "$GITSRC_LIST" \
    'if (.organizations[strenv(O)] | length) == 0 then del(.organizations[strenv(O)]) else . end'
}

# A GitHub owner: letters, digits and -, not starting with -
_gitsrc_owner_ok() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]]; }

# An organisation's origin, checked: a GitHub owner; fails 64
_gitsrc_org_origin_arg() {
  REPLY="$1"
  _gitsrc_owner_ok "$1" || _gitsrc_fail 64 "'$1' is not a GitHub owner (letters, digits, -)"
}

# A priority: a plain number, 1 or more (lower wins)
_gitsrc_prio_ok() { [[ "$1" =~ ^[1-9][0-9]*$ ]]; }

# The words the ui keeps at the top of its URLs (/admin, /help, /new: anfs-ky0g6), where an
# organisation's pages start (/<org>/...): no organisation may be called one. The one list is the
# data file reserved-names beside this library (GITSRC_RESERVED_FILE), which the ui reads too: its
# lines `<word> top`. Its `<word> resource <whose>` lines are a space's resources (anfs-r569a:
# /<org>/<space path>/<resource>): no space may be called one (gitsrc_reserved_resource, wsm's)

# The words, space-separated, into GITSRC_RESERVED_WORDS (none when the file is not there): the
# top's (a line with no second word is one too, as the file was before anfs-r569a)
GITSRC_RESERVED_WORDS=""
_gitsrc_reserved_words() {
  local word where _
  GITSRC_RESERVED_WORDS=""
  [[ -f "$GITSRC_RESERVED_FILE" ]] || return 0
  while read -r word where _; do
    [[ -z "$word" || "$word" == \#* ]] && continue
    [[ -z "$where" || "$where" == top ]] || continue
    GITSRC_RESERVED_WORDS+="${GITSRC_RESERVED_WORDS:+ }$word"
  done < "$GITSRC_RESERVED_FILE"
}

# Whether NAME is a space's resource in the ui's URLs (a kind of the kinds register, paths.sh, or
# one of reserved-names' `resource` lines): 0, and whose page it is in REPLY (core: the ui's; else
# the tool's or plugin's, dsm), when it is; 1 when not
gitsrc_reserved_resource() {
  local word where whose
  REPLY=""
  anfs_kinds_load
  if [[ -n "${ANFS_KIND_CLASS[$1]:-}" ]]; then
    REPLY=core
    [[ "${ANFS_KIND_PACKAGE[$1]}" == core ]] || REPLY="${ANFS_KIND_TOOL[$1]}"
    return 0
  fi
  [[ -f "$GITSRC_RESERVED_FILE" ]] || return 1
  while read -r word where whose; do
    [[ "$where" == resource && "$word" == "$1" ]] || continue
    REPLY="${whose:-core}"
    return 0
  done < "$GITSRC_RESERVED_FILE"
  return 1
}

# A word the ui keeps
_gitsrc_reserved() { _gitsrc_reserved_words; [[ " $GITSRC_RESERVED_WORDS " == *" $1 "* ]]; }

# An organisation's label a command may write: a name (gitsrc_name_ok), neither `local` (every
# tool's own config directory) nor `user`, nor a word the ui keeps (reserved-names)
_gitsrc_label_ok() { gitsrc_name_ok "$1" && [[ "$1" != local && "$1" != user ]] && ! _gitsrc_reserved "$1"; }

# A source's origin as a list holds it, into REPLY: a repository's name as it is; a git URL as it
# is; a local path checked (a directory, not a bare repository) and whole (~ as written)
_gitsrc_origin_arg() {
  local o="$1" path
  REPLY="$o"
  if [[ "$o" != *[:/]* && "$o" != "~"* ]]; then
    [[ "$o" =~ ^[A-Za-z0-9._-]+$ && "$o" != . && "$o" != .. ]] ||
      _gitsrc_fail 64 "'$o' is not a repository's name (letters, digits, . _ -), a git URL or a directory"
    return 0
  fi
  gitsrc_is_git_url "$o" && return 0
  path="$o"
  [[ "$path" != "~"* ]] || path="$HOME${path:1}"
  [[ -d "$path" ]] || _gitsrc_fail 1 "$o is neither a git URL nor a directory"
  _gitsrc_not_bare "$path"
  [[ "$o" == /* || "$o" == "~"* ]] || o=$(cd -- "$o" && pwd)
  o="${o%/}"
  REPLY="${o:-/}"
}

# A local path is used in place, so it must have files: a bare repository has none. Refused, with
# the file:// URL that clones it.
_gitsrc_not_bare() {
  local p
  [[ "$(git -C "$1" rev-parse --is-bare-repository 2>/dev/null)" == true ]] || return 0
  p=$(cd -- "$1" && pwd)
  _gitsrc_fail 1 "$1 is a bare git repository, with no files to use in place: give it as file://$p to clone it"
}

# The collected source that is cloned from <url> (in any form: _gitsrc_url_key), other than <id>,
# into REPLY; false when there is none
_gitsrc_url_taken() {
  local url="$1" not="${2:-}" i want
  _gitsrc_url_key "$url"; want="$REPLY"
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" != "$not" ]] || continue
    _gitsrc_url_key "${GITSRC_URLS[$i]}"
    [[ "$REPLY" == "$want" ]] || continue
    REPLY="${GITSRC_NAMES[$i]}"
    return 0
  done
  REPLY=""
  return 1
}

# Who declares organisation <label> below the machine (the tool's default, nothing): its layer
# into REPLY; false when only the machine's list has it
_gitsrc_org_low() {
  REPLY=""
  [[ -n "${GITSRC_DEFAULT_LIST:-}" && -f "$GITSRC_DEFAULT_LIST" ]] || return 1
  [[ "$(O="$1" yq -r '.organizations // {} | has(strenv(O))' "$GITSRC_DEFAULT_LIST" 2>/dev/null)" == true ]] || return 1
  REPLY=default
}

# --- anfs organization ------------------------------------------------------------------------

# `organization add <name> [<origin>] [--resolve auto|explicit] [--priority N]`: an organisation
# on the machine's list (origin: its GitHub owner, when not its name), its default source anfs
# (<origin>/.anfs) cloned at sources/<name>/anfs, its organization.yml linked and the sources that
# declares cloned (gitsrc_update). Refused, taken off again, when it calls itself otherwise.
gitsrc_org_add() {
  local label="" origin="" res="" prio="" a
  local -a pos=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --resolve) [[ $# -ge 2 && ( "$2" == auto || "$2" == explicit ) ]] || _gitsrc_fail 64 "--resolve is auto or explicit"; res="$2"; shift ;;
      --priority) [[ $# -ge 2 ]] && _gitsrc_prio_ok "$2" || _gitsrc_fail 64 "--priority needs a number (1 or more; lower wins)"; prio="$2"; shift ;;
      *) pos+=("$1") ;;
    esac
    shift
  done
  [[ ${#pos[@]} -ge 1 && ${#pos[@]} -le 2 ]] ||
    _gitsrc_fail 64 "organization add needs a label (usage: $GITSRC_TOOL organization add <label> [<origin>] [--resolve auto] [--priority n])"
  label="${pos[0]}" origin="${pos[1]:-}"
  _gitsrc_reserved_words
  _gitsrc_label_ok "$label" || _gitsrc_fail 64 "'$label' cannot be an organisation's label (letters, digits, . _ -; not local, user or a word the ui keeps: ${GITSRC_RESERVED_WORDS// /, })"
  if [[ -n "$origin" ]]; then _gitsrc_org_origin_arg "$origin"; origin="$REPLY"; fi
  [[ "$origin" != "$label" ]] || origin=""
  gitsrc_collect
  if _gitsrc_org_at "$label"; then
    if _gitsrc_mine_has "$label"; then _gitsrc_err "organisation $label is on this machine's list already ($GITSRC_TOOL organization show $label)"
    else _gitsrc_err "organisation $label is the tool's own: change it with $GITSRC_TOOL organization set $label <key> <value>"
    fi
    return 1
  fi
  gitsrc_source_url "${origin:-$label}" "$GITSRC_DEFAULT_ORIGIN" "$GITSRC_DEFAULT_DIR"
  if _gitsrc_url_taken "$REPLY"; then
    _gitsrc_err "$REPLY is cloned from that repository already: one repository is one source"
    return 1
  fi
  gitsrc_list_writable "$GITSRC_LIST" || return 1
  O="$label" OR="$origin" R="$res" P="$prio" _gitsrc_list_edit "$GITSRC_LIST" '.organizations[strenv(O)] = ({}
    + (strenv(OR) as $x | if $x == "" then {} else {"origin": $x} end)
    + (strenv(R) as $x | if $x == "" then {} else {"resolve": $x} end)
    + (strenv(P) as $x | if $x == "" then {} else {"priority": ($x | tonumber)} end))' || return 1
  if $GITSRC_DRY; then gitsrc_plan add "organisation $label (origin ${origin:-$label}${res:+, resolve: $res}${prio:+, priority: $prio}) on this machine's list"
  else echo "Added organisation $label (origin ${origin:-$label}${res:+, resolve: $res}${prio:+, priority: $prio})"
  fi
  # its .anfs cloned, its organization.yml linked and the sources it declares cloned; an
  # organisation that calls itself otherwise is taken off again (no local relabelling)
  local rc=0 dir i
  gitsrc_collect
  gitsrc_dir_reply "$label/$GITSRC_DEFAULT_DIR"; dir="$REPLY"
  if [[ -e "$dir/.git" ]]; then
    # a checkout already there (a host's mounted into a VM, one made by hand): used as it is,
    # never pulled or replaced here; one of another repo is said and left
    if gitsrc_org_name "$label"; then
      gitsrc_org_link "$label" || rc=1
      gitsrc_collect
      # its origin, as its organization.yml (linked now) names the repo
      i=""; _gitsrc_at "$label/$GITSRC_DEFAULT_DIR" && i="$REPLY"
      if [[ -n "$i" ]] && _gitsrc_clone_of "$dir" "${GITSRC_URLS[$i]}"; then
        if $GITSRC_DRY; then gitsrc_plan use "$(_gitsrc_disp "$dir") (there already: nothing cloned or pulled)"
        else echo "Using: $(_gitsrc_disp "$dir") (there already: nothing cloned)"
        fi
      else
        _gitsrc_warn "$(_gitsrc_disp "$dir") is a clone of $(git -C "$dir" remote get-url origin 2>/dev/null || echo "another repo"), not ${i:+${GITSRC_URLS[$i]}}: used as it is, nothing changed"
      fi
      local -a rest=()
      for i in "${!GITSRC_NAMES[@]}"; do
        [[ "${GITSRC_ORGS[$i]}" == "$label" && "${GITSRC_NAMES[$i]}" != "$label/$GITSRC_DEFAULT_DIR" ]] || continue
        gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
        [[ -e "$REPLY" ]] || rest+=("${GITSRC_NAMES[$i]}")
      done
      [[ ${#rest[@]} -eq 0 ]] || gitsrc_update "${rest[@]}" || rc=$?
    fi
  else
    gitsrc_update "$label/$GITSRC_DEFAULT_DIR" || rc=$?
  fi
  gitsrc_collect
  gitsrc_dir_reply "$label/$GITSRC_DEFAULT_DIR"
  if [[ -d "$REPLY" ]] && ! gitsrc_org_name "$label"; then
    O="$label" _gitsrc_list_edit "$GITSRC_LIST" 'del(.organizations[strenv(O)])' || return 1
    _gitsrc_err "not added: $(_gitsrc_disp "$GITSRC_REPOS_DIR/$label/$GITSRC_DEFAULT_DIR") calls itself '$REPLY', so it is the organisation $REPLY ($GITSRC_TOOL organization add $REPLY ${origin:-$label}); its checkout is left"
    return 1
  fi
  return "$rc"
}

# `organization remove <label>`: its entry off the machine's list (the tool's own organisation:
# only this machine's override of it), and its declaration's link. Its checkouts are left.
gitsrc_org_remove() {
  [[ $# -eq 1 ]] || _gitsrc_fail 64 "organization remove needs a label (usage: $GITSRC_TOOL organization remove <label>)"
  local label="$1"
  gitsrc_collect
  if ! _gitsrc_mine_has "$label"; then
    if _gitsrc_org_at "$label"; then _gitsrc_err "organisation $label is the tool's own, not this machine's list's: it stays (reach it by full names only: $GITSRC_TOOL organization set $label resolve explicit)"
    else _gitsrc_err "no organisation '$label' ($GITSRC_TOOL organization list)"
    fi
    return 1
  fi
  O="$label" _gitsrc_list_edit "$GITSRC_LIST" 'del(.organizations[strenv(O)])' || return 1
  if _gitsrc_org_low "$label"; then
    if $GITSRC_DRY; then gitsrc_plan remove "this machine's override of organisation $label (it is then as the tool's own list declares it)"
    else echo "Removed this machine's override of organisation $label: it is as the tool's own list declares it"
    fi
    return 0
  fi
  if $GITSRC_DRY; then
    gitsrc_plan remove "organisation $label from this machine's list"
    gitsrc_plan keep "$(_gitsrc_disp "$GITSRC_REPOS_DIR/$label") (its checkouts are left as they are)"
  else echo "Removed organisation $label (its checkouts under $(_gitsrc_disp "$GITSRC_REPOS_DIR/$label") are left as they are)"
  fi
  gitsrc_org_unlink "$label"
}

# `organization list`: the organisations in priority order (lib/anfs/table.sh)
# shellcheck disable=SC2034 # the command's declaration
GITSRC_ORG_TABLE="ORGANIZATION:organization ORIGIN:origin RESOLVE:resolve PRIO:priority# LAYER:layer UI:ui? :sources[]"
gitsrc_org_list() {
  local i o j s
  gitsrc_collect
  if [[ ${#GITSRC_O_NAMES[@]} -eq 0 ]]; then
    if anfs_json_on; then echo '[]'; else echo "No organisations"; fi
    return 0
  fi
  gitsrc_view_sync
  for i in "${!GITSRC_O_NAMES[@]}"; do
    o="${GITSRC_O_NAMES[$i]}" s=""
    for j in "${!GITSRC_NAMES[@]}"; do
      [[ "${GITSRC_ORGS[$j]}" != "$o" ]] || s+=" ${GITSRC_NAMES[$j]#*/}"
    done
    anfs_row "$o" "${GITSRC_O_ORIGINS[$i]}" "${GITSRC_O_RESOLVE[$i]}" "${GITSRC_O_PRIOS[$i]}" "${GITSRC_O_LAYERS[$i]}" \
      "${GITSRC_O_UIS[$i]:-false}" "${s# }"
  done | anfs_table
}

# `organization show [<label>]`: the merged view, as YAML in the files' shape, each value with a
# comment naming the layer it comes from (default: the tool's own list; org: the organisation's
# organization.yml; machine: this machine's list; implied: no layer states it); --json the same
# values with no comments. With no label, every organisation. gitsrc_collect merges (its order:
# priority, then each layer's sources); lib/anfs/layers.sh holds each value with its layer and
# prints the view, as every cascade's is printed.
gitsrc_org_show() {
  local want="${1:-}" i o j id k v lay p nm
  declare -F anfs_layers_reset >/dev/null || source "${BASH_SOURCE[0]%/*}/layers.sh"
  gitsrc_collect
  if [[ -n "$want" ]] && ! _gitsrc_org_at "$want"; then
    _gitsrc_fail 69 "no organisation '$want' ($GITSRC_TOOL organization list)"
  fi
  anfs_layers_reset
  for i in "${!GITSRC_O_NAMES[@]}"; do
    o="${GITSRC_O_NAMES[$i]}"
    [[ -z "$want" || "$o" == "$want" ]] || continue
    anfs_layers_key "$o"; p=".organizations$REPLY"
    nm=""
    gitsrc_org_name "$o" || nm="$REPLY"
    _gitsrc_org_at "$o"
    # refused: said on its key; its name and the refusal are facts for programs (--json)
    if [[ -n "$nm" ]]; then
      anfs_layers_note "$p" "refused: it calls itself $nm"
      anfs_layers_set "$p.name" "$(_gitsrc_json_str "$nm")" -
      anfs_layers_set "$p.refused" true -
    fi
    for k in origin resolve priority ui; do
      case "$k" in
        origin) v="${GITSRC_O_ORIGINS[$i]}" ;;
        resolve) v="${GITSRC_O_RESOLVE[$i]}" ;;
        priority) v="${GITSRC_O_PRIOS[$i]}" ;;
        ui) v="${GITSRC_O_UIS[$i]:-false}" ;;
      esac
      [[ -n "$v" ]] || continue
      lay="${GITSRC_KLAY[o:$o.$k]:-implied}"
      case "$k" in priority|ui) ;; *) v=$(_gitsrc_json_str "$v") ;; esac
      anfs_layers_set "$p.$k" "$v" "$lay"
    done
    for j in "${!GITSRC_NAMES[@]}"; do
      [[ "${GITSRC_ORGS[$j]}" == "$o" ]] || continue
      id="${GITSRC_NAMES[$j]}"
      anfs_layers_key "${id#*/}"
      local sp="$p.sources$REPLY"
      for k in origin ref clone; do
        case "$k" in
          origin) v="${GITSRC_ORIGINS[$j]}" ;;
          ref) v="${GITSRC_REFS[$j]}" ;;
          clone) v="${GITSRC_CLONES[$j]}" ;;
        esac
        [[ -n "$v" ]] || continue
        lay="${GITSRC_KLAY[s:$id.$k]:-implied}"
        [[ "$k" == clone ]] || v=$(_gitsrc_json_str "$v")
        anfs_layers_set "$sp.$k" "$v" "$lay"
      done
    done
  done
  if anfs_json_on; then
    if (( ${#GITSRC_O_NAMES[@]} == 0 )); then echo '{"organizations":{}}'; else anfs_layers_values; fi
  elif (( ${#GITSRC_O_NAMES[@]} == 0 )); then echo "organizations:"
  else anfs_layers_yaml
  fi
}

# <s> as a JSON string
_gitsrc_json_str() {
  local s="$1"
  s="${s//\\/\\\\}" s="${s//\"/\\\"}" s="${s//$'\t'/\\t}" s="${s//$'\n'/\\n}"
  printf '"%s"' "$s"
}

# `organization set <label> <key> <value>`: origin (a GitHub owner), resolve (auto, explicit),
# priority (a number; empty: none), ui (true, false) in the machine's list; an organisation of a
# lower layer gets an override entry. An empty value, and a value that is the key's default
# (origin: the label, ui: false), takes the key off.
gitsrc_org_set() {
  [[ $# -eq 3 ]] || _gitsrc_fail 64 "organization set needs a label, a key and a value (usage: $GITSRC_TOOL organization set <label> origin|resolve|priority|ui <value>)"
  local label="$1" key="$2" val="$3" expr low=false
  case "$key" in
    origin) if [[ -n "$val" ]]; then _gitsrc_org_origin_arg "$val"; val="$REPLY"; fi
            [[ "$val" != "$label" ]] || val="" ;;
    resolve) [[ -z "$val" || "$val" == auto || "$val" == explicit ]] || _gitsrc_fail 64 "resolve is auto or explicit, not '$val'" ;;
    priority) [[ -z "$val" || "$val" == none ]] && val="" || _gitsrc_prio_ok "$val" || _gitsrc_fail 64 "priority is a number (1 or more; lower wins), not '$val'" ;;
    ui) case "$val" in true) ;; false|"") val="" ;; *) _gitsrc_fail 64 "ui is true or false, not '$val'" ;; esac ;;
    *) _gitsrc_fail 64 "an organisation's keys are origin, resolve, priority and ui, not '$key'" ;;
  esac
  gitsrc_collect
  _gitsrc_org_at "$label" || _gitsrc_fail 69 "no organisation '$label' ($GITSRC_TOOL organization list)"
  ! _gitsrc_org_low "$label" || low=true
  gitsrc_list_writable "$GITSRC_LIST" || return 1
  if [[ -z "$val" ]]; then expr='del(.organizations[strenv(O)][strenv(K)])'
  elif [[ "$key" == priority ]]; then expr='.organizations[strenv(O)][strenv(K)] = (strenv(V) | tonumber)'
  elif [[ "$key" == ui ]]; then expr='.organizations[strenv(O)][strenv(K)] = true'
  else expr='.organizations[strenv(O)][strenv(K)] = strenv(V)'
  fi
  if [[ -z "$val" ]] && ! _gitsrc_mine_has "$label"; then
    if $GITSRC_DRY; then gitsrc_plan nothing "organisation $label: this machine's list has no $key for it"
    else echo "Organisation $label: this machine's list has no $key for it"
    fi
    return 0
  fi
  O="$label" K="$key" V="$val" _gitsrc_list_edit "$GITSRC_LIST" "$expr" || return 1
  _gitsrc_prune "$label" "$low" || return 1
  if $GITSRC_DRY; then
    if [[ -n "$val" ]]; then gitsrc_plan set "organisation $label: $key: $val (in this machine's list$($low && echo ", an override of the tool's own"))"
    else gitsrc_plan unset "organisation $label: $key off this machine's list (back to the layers below)"
    fi
  elif [[ -n "$val" ]]; then echo "Organisation $label: $key: $val"
  else echo "Organisation $label: $key taken off this machine's list"
  fi
}

# --- anfs source -------------------------------------------------------------------------------

# <id> checked as a source's (<org>/<label>, its organisation collected), into GITSRC_ID_ORG and
# GITSRC_ID_LABEL; fails 64 or 69 saying why
_gitsrc_id_arg() {
  local id="$1" what="$2"
  gitsrc_id_ok "$id" || _gitsrc_fail 64 "$what: '$id' is not a source (<org>/<label>: letters, digits, . _ -)"
  GITSRC_ID_ORG="${id%%/*}" GITSRC_ID_LABEL="${id#*/}"
  _gitsrc_org_at "$GITSRC_ID_ORG" || _gitsrc_fail 69 "no organisation '$GITSRC_ID_ORG' ($GITSRC_TOOL organization add $GITSRC_ID_ORG)"
}

# `source add <org>/<label> [<origin>]`: a source of organisation <org> on the machine's list
# (origin: its repository at the organisation's owner, when not the label; a git URL; a local
# directory, linked at sources/<org>/<label>). A declared source this machine does not clone
# (clone: false) is cloned again. Cloned by the next `source update`.
gitsrc_src_add() {
  [[ $# -ge 1 && $# -le 2 ]] || _gitsrc_fail 64 "source add needs a source (usage: $GITSRC_TOOL source add <org>/<label> [<origin>])"
  local id="$1" origin="${2:-}" i
  gitsrc_collect
  _gitsrc_id_arg "$id" "source add"
  local o="$GITSRC_ID_ORG" l="$GITSRC_ID_LABEL"
  [[ "$l" != "$GITSRC_DEFAULT_DIR" ]] ||
    _gitsrc_fail 1 "$id is the organisation's default source, there with the organisation (change its origin: $GITSRC_TOOL source set $id origin <origin>)"
  if _gitsrc_at "$id"; then
    i="$REPLY"
    if [[ "${GITSRC_CLONES[$i]}" == false && -z "$origin" ]]; then
      O="$o" S="$l" _gitsrc_list_edit "$GITSRC_LIST" 'del(.organizations[strenv(O)].sources[strenv(S)].clone)' || return 1
      local low=false
      ! _gitsrc_org_low "$o" || low=true
      _gitsrc_prune "$o" "$low" "$l" true || return 1
      if $GITSRC_DRY; then gitsrc_plan unset "source $id: clone: false off this machine's list (cloned here again by the next $GITSRC_TOOL source update $id)"
      else echo "Source $id: cloned here again (clone: false taken off): $GITSRC_TOOL source update $id"
      fi
      return 0
    fi
    _gitsrc_err "source $id is there already ($GITSRC_TOOL source show $id; $GITSRC_TOOL source set $id origin <origin>)"
    return 1
  fi
  if [[ -n "$origin" ]]; then _gitsrc_origin_arg "$origin"; origin="$REPLY"; fi
  [[ "$origin" != "$l" ]] || origin=""
  _gitsrc_org_at "$o"
  gitsrc_source_url "${GITSRC_O_ORIGINS[$REPLY]}" "${origin:-$l}" "$l"
  if _gitsrc_url_taken "$REPLY"; then
    _gitsrc_err "$REPLY is cloned from that repository already: two sources may not serve one repository"
    return 1
  fi
  gitsrc_list_writable "$GITSRC_LIST" || return 1
  O="$o" S="$l" OR="$origin" _gitsrc_list_edit "$GITSRC_LIST" \
    '.organizations[strenv(O)].sources[strenv(S)] = (strenv(OR) as $x | if $x == "" then {} else {"origin": $x} end)' || return 1
  local does="clones it"
  [[ "$origin" != /* && "$origin" != "~"* ]] || does="links it at $(_gitsrc_disp "$GITSRC_REPOS_DIR/$id")"
  if $GITSRC_DRY; then
    gitsrc_plan add "source $id${origin:+ ($origin)} on this machine's list (only this machine has it)"
    gitsrc_plan later "$GITSRC_TOOL source update $id $does: nothing is cloned by add"
  else echo "Added source $id${origin:+ ($origin)}: $GITSRC_TOOL source update $id $does"
  fi
}

# `source remove <org>/<label>`: a source only this machine's list has goes off it; a declared one
# (the tool's list, the organisation's organization.yml) is not cloned here any more (clone:
# false). The default source goes with its organisation. The checkout is left.
gitsrc_src_remove() {
  [[ $# -eq 1 ]] || _gitsrc_fail 64 "source remove needs a source (usage: $GITSRC_TOOL source remove <org>/<label>)"
  local id="$1" i low=false
  gitsrc_collect
  _gitsrc_id_arg "$id" "source remove"
  local o="$GITSRC_ID_ORG" l="$GITSRC_ID_LABEL"
  [[ "$l" != "$GITSRC_DEFAULT_DIR" ]] ||
    _gitsrc_fail 1 "$id is the organisation's default source: it goes with the organisation ($GITSRC_TOOL organization remove $o)"
  _gitsrc_at "$id" || _gitsrc_fail 69 "no source '$id' ($GITSRC_TOOL source list)"
  i="$REPLY"
  ! _gitsrc_org_low "$o" || low=true
  if [[ "${GITSRC_MINE[$i]}" == add ]]; then
    O="$o" S="$l" _gitsrc_list_edit "$GITSRC_LIST" 'del(.organizations[strenv(O)].sources[strenv(S)])' || return 1
    _gitsrc_prune "$o" "$low" || return 1
    if $GITSRC_DRY; then
      gitsrc_plan remove "source $id from this machine's list (only this machine had it)"
      gitsrc_plan keep "$(_gitsrc_disp "$GITSRC_REPOS_DIR/$id") (its checkout is left as it is)"
    else echo "Removed source $id (its checkout at $(_gitsrc_disp "$GITSRC_REPOS_DIR/$id") is left as it is)"
    fi
    return 0
  fi
  if [[ "${GITSRC_CLONES[$i]}" == false ]]; then
    if $GITSRC_DRY; then gitsrc_plan nothing "source $id is not cloned here already (clone: false)"
    else echo "Source $id is not cloned here already (clone: false)"
    fi
    return 0
  fi
  gitsrc_list_writable "$GITSRC_LIST" || return 1
  O="$o" S="$l" _gitsrc_list_edit "$GITSRC_LIST" '.organizations[strenv(O)].sources[strenv(S)].clone = false' || return 1
  if $GITSRC_DRY; then
    gitsrc_plan set "source $id: clone: false in this machine's list ($(_gitsrc_from_layer "${GITSRC_LAYERS[$i]}" "$o") declares it: it is no longer cloned here)"
    gitsrc_plan keep "$(_gitsrc_disp "$GITSRC_REPOS_DIR/$id") (its checkout is left as it is)"
  else echo "Source $id: not cloned here (clone: false; $(_gitsrc_from_layer "${GITSRC_LAYERS[$i]}" "$o") declares it); its checkout at $(_gitsrc_disp "$GITSRC_REPOS_DIR/$id") is left as it is"
  fi
}

# A layer said for a person: the tool's own list, <org>'s organization.yml, this machine's list
_gitsrc_from_layer() {
  case "$1" in
    default) echo "the tool's own list" ;;
    org) echo "$2's organization.yml" ;;
    *) echo "this machine's list" ;;
  esac
}

# `source set <org>/<label> <key> <value>`: origin (a repository's name, a git URL, a directory),
# ref (a tag or a branch), clone (true, false) in the machine's list; a declared source gets an
# override entry. An empty value, and a value that is the key's default (origin: the label, .anfs
# for the default source; clone: true), takes the key off. A new origin is the clone's origin too.
gitsrc_src_set() {
  [[ $# -eq 3 ]] || _gitsrc_fail 64 "source set needs a source, a key and a value (usage: $GITSRC_TOOL source set <org>/<label> origin|ref|clone <value>)"
  local id="$1" key="$2" val="$3" i expr low=false slow=false def
  gitsrc_collect
  _gitsrc_id_arg "$id" "source set"
  local o="$GITSRC_ID_ORG" l="$GITSRC_ID_LABEL"
  _gitsrc_at "$id" || _gitsrc_fail 69 "no source '$id' ($GITSRC_TOOL source list; $GITSRC_TOOL source add $id)"
  i="$REPLY"
  def="$l"
  [[ "$l" != "$GITSRC_DEFAULT_DIR" ]] || def="$GITSRC_DEFAULT_ORIGIN"
  case "$key" in
    origin) if [[ -n "$val" ]]; then _gitsrc_origin_arg "$val"; val="$REPLY"; fi
            [[ "$val" != "$def" ]] || val="" ;;
    ref) [[ -z "$val" ]] || git check-ref-format --allow-onelevel "$val" 2>/dev/null ||
           _gitsrc_fail 64 "'$val' is not a tag or a branch name" ;;
    clone) case "$val" in false) ;; true|"") val="" ;; *) _gitsrc_fail 64 "clone is true or false, not '$val'" ;; esac
           [[ "$l" != "$GITSRC_DEFAULT_DIR" || -z "$val" ]] ||
             _gitsrc_fail 1 "$id is the organisation's default source: it is always cloned" ;;
    *) _gitsrc_fail 64 "a source's keys are origin, ref and clone, not '$key'" ;;
  esac
  if [[ "$key" == origin && -n "$val" ]]; then
    gitsrc_source_url "${GITSRC_O_ORIGINS[$(_gitsrc_org_at "$o"; echo "$REPLY")]}" "$val" "$l"
    if _gitsrc_url_taken "$REPLY" "$id"; then
      _gitsrc_err "$REPLY is cloned from that repository already: two sources may not serve one repository"
      return 1
    fi
  fi
  ! _gitsrc_org_low "$o" || low=true
  [[ "${GITSRC_MINE[$i]}" == add || "$l" == "$GITSRC_DEFAULT_DIR" ]] || slow=true
  [[ "$l" != "$GITSRC_DEFAULT_DIR" ]] || slow=true
  if [[ -z "$val" ]] && ! _gitsrc_mine_has "$o" "$l"; then
    if $GITSRC_DRY; then gitsrc_plan nothing "source $id: this machine's list has no $key for it"
    else echo "Source $id: this machine's list has no $key for it"
    fi
    return 0
  fi
  gitsrc_list_writable "$GITSRC_LIST" || return 1
  if [[ -z "$val" ]]; then expr='del(.organizations[strenv(O)].sources[strenv(S)][strenv(K)])'
  elif [[ "$key" == clone ]]; then expr='.organizations[strenv(O)].sources[strenv(S)][strenv(K)] = false'
  else expr='.organizations[strenv(O)].sources[strenv(S)][strenv(K)] = strenv(V)'
  fi
  O="$o" S="$l" K="$key" V="$val" _gitsrc_list_edit "$GITSRC_LIST" "$expr" || return 1
  _gitsrc_prune "$o" "$low" "$l" "$slow" || return 1
  if $GITSRC_DRY; then
    if [[ -n "$val" ]]; then gitsrc_plan set "source $id: $key: $val (in this machine's list$($slow && echo ", an override of the declared one"))"
    else gitsrc_plan unset "source $id: $key off this machine's list (back to the layers below)"
    fi
    [[ "$key" != ref ]] || gitsrc_plan later "$GITSRC_TOOL source update $id brings the checkout to ${val:-its default branch}"
  elif [[ -n "$val" ]]; then echo "Source $id: $key: $val"
  else echo "Source $id: $key taken off this machine's list"
  fi
  if [[ "$key" == origin ]]; then
    local dir url
    gitsrc_collect
    _gitsrc_at "$id" && url="${GITSRC_URLS[$REPLY]}"
    gitsrc_dir_reply "$id"; dir="$REPLY"
    if [[ ! -L "$dir" && -e "$dir/.git" ]] && gitsrc_is_git_url "$url"; then
      if $GITSRC_DRY; then gitsrc_plan git "$(_gitsrc_disp "$dir"): remote set-url origin $url (the clone's origin follows)"
      else git -C "$dir" remote set-url origin "$url" && echo "Source $id: the clone's origin is $url"
      fi
    elif [[ -L "$dir" || ( -e "$dir" && ! -e "$dir/.git" ) ]]; then
      if $GITSRC_DRY; then gitsrc_plan keep "$(_gitsrc_disp "$dir") (not a clone anfs made: move it away and $GITSRC_TOOL source update $id)"
      else echo "Source $id: $(_gitsrc_disp "$dir") is not a clone anfs made: move it away and $GITSRC_TOOL source update $id"
      fi
    fi
  fi
}

# --- migrate: user.yml and system.yml to machine.yml (anfs-25m4x) -------------------------

# `organization migrate`: a machine from before the organisations onto them. user.yml's entries
# become organisations of the machine's list (machine.yml), in their order as priorities
# 1..n: an entry for the tool's own organisation's .anfs is that organisation (anfs), one for
# one of its sources (core: kernel, stack: extensions, by URL or by name) an override of that
# source (its ref), any other an organisation of the entry's name, its origin the GitHub owner of
# its URL (a repository other than .anfs, another host or a local path: its default source's
# origin). An entry that was active (no active: false) has resolve: auto (explicit is the
# default). user.yml and system.yml go (a link is taken away, a plain file kept under
# <state>/migrated/). Then every checkout moves to its organisation's place (rename.sh) and each
# organisation's organization.yml is linked. Run again, it moves what is left.
gitsrc_migrate() {
  # the old lists are beside the machine's (the real one's, under -n: GITSRC_PLAN_LIST)
  local real="${GITSRC_PLAN_LIST:-$GITSRC_LIST}"
  local from="${1:-${real%/*}}" list="$GITSRC_LIST" user sys rows f n=0 name act ref url t
  user="$from/user.yml" sys="$from/system.yml"
  local map=""
  if [[ ! -e "$user" && ! -L "$user" && ! -e "$sys" && ! -L "$sys" ]]; then
    echo "No user.yml or system.yml in $(_gitsrc_disp "$from"): the lists are migrated"
    _gitsrc_migrate_rest ""
    return
  fi
  if [[ -f "$list" ]] && [[ "$(yq -r '.organizations // {} | length' "$list" 2>/dev/null)" != 0 ]]; then
    _gitsrc_err "$(_gitsrc_disp "$list") lists organisations already: migrate $(_gitsrc_disp "$user") by hand (or take it away first)"
    return 1
  fi
  # the tool's own organisation and its sources, by URL and by their old names
  local dorg="" dorigin="" k
  local -A d_url=() d_old=([core]=kernel [stack]=extensions)
  gitsrc_read_list "${GITSRC_DEFAULT_LIST:-}"
  dorg="${GITSRC_E_O_NAMES[0]:-}" dorigin="${GITSRC_E_O_ORIGINS[0]:-}"
  [[ -n "$dorigin" ]] || dorigin="$dorg"
  if [[ -n "$dorg" ]]; then
    gitsrc_source_url "$dorigin" "$GITSRC_DEFAULT_ORIGIN"; _gitsrc_url_key "$REPLY"; d_url[$REPLY]="$GITSRC_DEFAULT_DIR"
    for k in "${!GITSRC_E_S_NAMES[@]}"; do
      gitsrc_source_url "$dorigin" "${GITSRC_E_S_ORIGINS[$k]:-${GITSRC_E_S_NAMES[$k]}}"
      _gitsrc_url_key "$REPLY"; d_url[$REPLY]="${GITSRC_E_S_NAMES[$k]}"
    done
  fi
  local tmp="$list.$$"
  mkdir -p "${list%/*}"
  printf '%s\n' "$GITSRC_LIST_HEAD" > "$tmp"
  if [[ -f "$user" ]]; then
    rows=$(yq -p yaml -o yaml -r '(.sources // {}) | to_entries | .[] | (.value // {}) as $v
        | [.key, ($v.active == false | tostring), "=" + ($v.ref // "" | tostring), ($v.url // "" | tostring)] | join("	")' "$user") ||
      { rm -f "$tmp"; _gitsrc_err "$(_gitsrc_disp "$user") is not a source list: nothing migrated"; return 1; }
    local label owner repo du sl u
    while IFS=$'\t' read -r name act ref url; do
      [[ -n "$name" ]] || continue
      ref="${ref#=}" du="" sl=""
      [[ -z "$url" ]] || { _gitsrc_url_key "$url"; du="$REPLY"; }
      if [[ -n "$dorg" && -n "$du" && -n "${d_url[$du]+x}" ]]; then sl="${d_url[$du]}"
      elif [[ -n "$dorg" && -z "$url" && -n "${d_old[$name]+x}" ]]; then sl="${d_old[$name]}"
      elif [[ -n "$dorg" && -z "$url" && "$name" == "$dorg" ]]; then sl="$GITSRC_DEFAULT_DIR"
      fi
      if [[ -n "$sl" ]]; then
        # the tool's own organisation: resolve: auto in its own list, its priority last
        _gitsrc_mig_say rename Renamed "$name -> $dorg/$sl (a source of the tool's own organisation $dorg)"
        map+="$name"$'\t'"$dorg/$sl"$'\n'
        [[ -z "$ref" ]] || O="$dorg" S="$sl" R="$ref" _gitsrc_list_edit "$tmp" '.organizations[strenv(O)].sources[strenv(S)].ref = strenv(R)' ||
          { rm -f "$tmp"; return 1; }
        continue
      fi
      [[ -n "$url" ]] || { _gitsrc_warn "$(_gitsrc_disp "$user"): '$name' has no url and is no source of $dorg: dropped"; continue; }
      # its checkout's origin, when it has one: the repo it really is (a renamed repo's new name)
      if gitsrc_is_git_url "$url" && [[ -e "$GITSRC_REPOS_DIR/$name/.git" ]]; then
        t=$(git -C "$GITSRC_REPOS_DIR/$name" remote get-url origin 2>/dev/null) || t=""
        [[ -z "$t" || "$t" == "$url" ]] || { _gitsrc_mig_say origin Origin "$name is a clone of $t (user.yml says $url)"; url="$t"; }
      fi
      label="${name,,}"
      _gitsrc_label_ok "$label" || { rm -f "$tmp"; _gitsrc_err "'$name' cannot be an organisation's label: rename it in $(_gitsrc_disp "$user") first"; return 1; }
      owner="" repo="$url"
      if gitsrc_is_git_url "$url"; then
        gitsrc_url_norm "$url"; u="$REPLY"
        if [[ "$u" =~ ^github\.com/[a-z0-9][a-z0-9-]*/[a-z0-9._-]+$ ]]; then
          t="${url%/}"; t="${t%.git}"; repo="${t##*/}"; t="${t%/*}"; owner="${t##*[/:]}"
        fi
      fi
      n=$((n + 1))
      O="$label" OW="$owner" RP="$repo" R="$ref" A="$act" P="$n" D="$GITSRC_DEFAULT_ORIGIN" L="$label" _gitsrc_list_edit "$tmp" \
        '.organizations[strenv(O)] = ({}
          + (strenv(OW) as $x | if $x == "" or $x == strenv(L) then {} else {"origin": $x} end)
          + (if strenv(A) == "true" then {} else {"resolve": "auto"} end)
          + {"priority": (strenv(P) | tonumber)}
          + ((if strenv(RP) == strenv(D) then {} else {"origin": strenv(RP)} end)
             + (strenv(R) as $x | if $x == "" then {} else {"ref": $x} end)
             | if length == 0 then {} else {"sources": {"anfs": .}} end))' || { rm -f "$tmp"; return 1; }
      _gitsrc_mig_say migrate Migrated "$name -> organisation $label${owner:+ (github.com/$owner/$repo)}$([[ -n "$owner" ]] || echo " ($url)")$([[ "$act" == true ]] && echo ", resolve: explicit" || echo ", resolve: auto"), priority $n"
      map+="$name"$'\t'"$label/$GITSRC_DEFAULT_DIR"$'\n'
    done <<< "$rows"
  fi
  yq -p yaml -o json -I0 . "$tmp" >/dev/null && mv -f "$tmp" "$list" ||
    { rm -f "$tmp"; _gitsrc_err "could not write $(_gitsrc_disp "$list")"; return 1; }
  _gitsrc_list_disp
  _gitsrc_mig_say migrate Migrated "$(_gitsrc_disp "$user") -> $REPLY ($n organisations, priorities 1..$n in their order)"
  for f in "$user" "$sys"; do
    if $GITSRC_DRY; then
      if [[ -L "$f" ]]; then gitsrc_plan remove "$(_gitsrc_disp "$f") (a link to $(readlink "$f" 2>/dev/null): the old list, taken away)"
      elif [[ -e "$f" ]]; then gitsrc_plan move "$(_gitsrc_disp "$f") -> $(_gitsrc_disp "${GITSRC_PLAN_STATE:-$from}/migrated/${f##*/}") (the old list, kept)"
      fi
      continue
    fi
    if [[ -L "$f" ]]; then
      t=$(readlink "$f" 2>/dev/null) || t=""
      rm -f -- "$f" && echo "Removed: $(_gitsrc_disp "$f")${t:+ (a link to $t)}"
    elif [[ -e "$f" ]]; then
      mkdir -p "${GITSRC_STATE_DIR:-$from}/migrated"
      mv -f -- "$f" "${GITSRC_STATE_DIR:-$from}/migrated/${f##*/}" &&
        echo "Moved: $(_gitsrc_disp "$f") -> $(_gitsrc_disp "${GITSRC_STATE_DIR:-$from}/migrated/${f##*/}")"
    fi
  done
  _gitsrc_migrate_rest "$map"
}

# A line of a migration: <past>: <text>, or under -n the plan's <verb> <text>
_gitsrc_mig_say() {
  if $GITSRC_DRY; then gitsrc_plan "$1" "$3"; else echo "$2: $3"; fi
}

# The rest of a migration: the checkouts still at sources/<label> moved to their organisation's
# (rename.sh's anfs_src_relocate_all: the tool's own sources' old labels, core and stack, and
# <map>'s renames, "old<TAB>new id" lines), then the organisations' organization.yml linked
_gitsrc_migrate_rest() {
  local map="$1" i dorg
  gitsrc_read_list "${GITSRC_DEFAULT_LIST:-}"
  dorg="${GITSRC_E_O_NAMES[0]:-}"
  if [[ -n "$dorg" ]]; then
    map+="core"$'\t'"$dorg/kernel"$'\n'"stack"$'\t'"$dorg/extensions"$'\n'
    # the intermediate layout of this change's own proofs, never on a machine: none
  fi
  if declare -F anfs_src_relocate_all >/dev/null; then
    RN_DRY_SET="$GITSRC_DRY" anfs_src_relocate_all "$map" || return 1
  fi
  gitsrc_collect
  for i in "${!GITSRC_O_NAMES[@]}"; do gitsrc_org_link "${GITSRC_O_NAMES[$i]}" || true; done
}

# --- organisations' declarations ---------------------------------------------------------------

# Organisation <label>'s organization.yml linked as its declaration ($GITSRC_ORGS_DIR/<label>.yml ->
# sources/<label>/anfs/organization.yml), when its default source holds one; a link of its with
# no file behind it is taken away. Nothing without GITSRC_ORGS_DIR. False when the link could not
# be made.
gitsrc_org_link() {
  local label="$1" dir link
  [[ -n "${GITSRC_ORGS_DIR:-}" ]] || return 0
  gitsrc_dir_reply "$label/$GITSRC_DEFAULT_DIR"; dir="$REPLY"
  link="$GITSRC_ORGS_DIR/$label.yml"
  if [[ -f "$dir/$GITSRC_DECL" ]] && ! gitsrc_org_name "$label"; then
    _gitsrc_name_refused "$label" "$REPLY"
    return 1
  fi
  if [[ ! -f "$dir/$GITSRC_DECL" ]]; then
    if [[ -L "$link" && "$(readlink "$link")" == "$dir/$GITSRC_DECL" ]]; then
      if $GITSRC_DRY; then gitsrc_plan unlink "$(_gitsrc_disp "$link") ($label has no $GITSRC_DECL)"
      else rm -f -- "$link" && echo "Unlinked: $(_gitsrc_disp "$link") ($label has no $GITSRC_DECL)"
      fi
    fi
    return 0
  fi
  [[ ! -L "$link" || "$(readlink "$link")" != "$dir/$GITSRC_DECL" ]] || return 0
  if [[ -e "$link" && ! -L "$link" ]]; then
    _gitsrc_warn "$(_gitsrc_disp "$link") is a file, not a link: $label's $GITSRC_DECL is not linked over it"
    return 1
  fi
  if $GITSRC_DRY; then gitsrc_plan link "$(_gitsrc_disp "$link") -> $label's $GITSRC_DECL (its declaration: the sources it declares)"; return 0; fi
  mkdir -p "$GITSRC_ORGS_DIR" && ln -sfn -- "$dir/$GITSRC_DECL" "$link" || return 1
  echo "Linked: $(_gitsrc_disp "$link") -> $label's $GITSRC_DECL"
}

# The link of organisation <label>'s declaration taken away (it is off the machine's list)
gitsrc_org_unlink() {
  [[ -n "${GITSRC_ORGS_DIR:-}" ]] || return 0
  local f="$GITSRC_ORGS_DIR/$1.yml"
  [[ -L "$f" ]] || return 0
  if $GITSRC_DRY; then gitsrc_plan unlink "$(_gitsrc_disp "$f") ($1's declaration: it is off the list)"; return 0; fi
  rm -f -- "$f" && echo "Unlinked: $(_gitsrc_disp "$f") ($1's declaration)"
}

# The name organisation <label> declares for itself, into REPLY: the name: at the top of the
# organization.yml in its default source's checkout, else its origin (its GitHub owner, lower
# case). Its label on this machine must be that name (a name is global: shared files write it).
# False when they differ (REPLY the declared name). Call gitsrc_collect first.
gitsrc_org_name() {
  local label="$1" f origin="$1"
  gitsrc_dir_reply "$label/$GITSRC_DEFAULT_DIR"
  f="$REPLY/$GITSRC_DECL"
  if _gitsrc_org_at "$label"; then origin="${GITSRC_O_ORIGINS[$REPLY]}"; fi
  GITSRC_E_NAME=""
  [[ ! -f "$f" ]] || gitsrc_read_list "$f" "$label"
  REPLY="${GITSRC_E_NAME:-${origin,,}}"
  [[ "$REPLY" == "$label" ]]
}

# The refusal of an organisation whose label is not the name it declares (gitsrc_org_name)
_gitsrc_name_refused() {
  _gitsrc_err "organisation $1 calls itself '$2' ($(grep -qE '^name:[[:space:]]*[^[:space:]#]' "$GITSRC_REPOS_DIR/$1/$GITSRC_DEFAULT_DIR/$GITSRC_DECL" 2>/dev/null && echo "name: in its $GITSRC_DECL" || echo "its GitHub owner: it declares no name:")): an organisation is known by its own name everywhere; refused. Label it $2 ($GITSRC_TOOL organization remove $1; $GITSRC_TOOL organization add $2 ...), or the organisation declares name: $1"
}

# --- your own organisation ----------------------------------------------------------------------
#
# Your customization repo is your organisation's default source: the highest-priority
# organisation of the machine's list that a bare name reaches (gitsrc_own_repo).

# True when <dir> is a clone of git URL <url> (its origin, in any form: gitsrc_url_norm)
_gitsrc_clone_of() {
  local o
  o=$(git -C "$1" remote get-url origin 2>/dev/null) || return 1
  gitsrc_url_norm "$o"; o="$REPLY"
  gitsrc_url_norm "$2"
  [[ "$o" == "$REPLY" ]]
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
  local h="${u%%/*}"
  h="${h,,}"
  if [[ "$h" == github.com ]]; then REPLY="${u,,}"; else REPLY="$h${u#"${u%%/*}"}"; fi
}

# Add your own organisation from its repo (<url>: a git URL or a local path) to the machine's list,
# resolve: auto, priority 1, and clone or link its default source. Its label: [as] when given;
# else the label the machine's list has for an organisation cloned from <url> already (a rerun);
# else the GitHub owner's name, lower case (github.com/rjayroach/.anfs: rjayroach); else (another
# host, a local path) the repo's name. A GitHub repo other than .anfs, another host and a local
# path are its default source's origin. Messages on stderr; the label on stdout. What anfs setup
# --repo and anfs setup run.
gitsrc_add_own() {
  local url="$1" as="${2:-}" label="" owner="" repo="" u i src_origin=""
  [[ "$url" != "~"* ]] || url="$HOME${url:1}"
  if [[ -n "$as" ]] && ! _gitsrc_label_ok "$as"; then
    _gitsrc_err "--as: '$as' cannot label your organisation (letters, digits, . _ -; not user or local)"
    return 64
  fi
  if gitsrc_is_git_url "$url"; then
    gitsrc_url_norm "$url"; u="$REPLY"
    local gh="${GITSRC_GITHUB:-https://github.com}"
    gh="${gh%/}"
    # a GitHub repository (or one at GITSRC_GITHUB, the URL an origin makes): its owner and name
    if [[ "$u" =~ ^github\.com/[a-z0-9][a-z0-9-]*/[a-z0-9._-]+$ || ( "$url" == "$gh"/*/* && "${url#"$gh"/}" != */*/* ) ]]; then
      u="${url%/}"; u="${u%.git}"; repo="${u##*/}"; u="${u%/*}"; owner="${u##*[/:]}"
      [[ "$repo" == "$GITSRC_DEFAULT_ORIGIN" ]] || src_origin="$repo"
    else
      src_origin="$url"
    fi
  else
    [[ -d "$url" ]] || { _gitsrc_err "$url is neither a git URL nor a directory"; return 1; }
    _gitsrc_not_bare "$url"
    url=$(cd -P -- "$url" && pwd -P)
    src_origin="$url"
  fi
  gitsrc_collect
  # a rerun: the organisation cloned from it already
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" == */"$GITSRC_DEFAULT_DIR" ]] || continue
    if gitsrc_is_git_url "$url"; then
      gitsrc_is_git_url "${GITSRC_URLS[$i]}" || continue
      gitsrc_url_norm "${GITSRC_URLS[$i]}"; u="$REPLY"; gitsrc_url_norm "$url"
      [[ "$u" == "$REPLY" ]] || continue
    else
      [[ "${GITSRC_URLS[$i]%/}" == "$url" ]] || continue
    fi
    label="${GITSRC_ORGS[$i]}"
    break
  done
  if [[ -n "$label" && -n "$as" && "$label" != "$as" ]]; then
    _gitsrc_err "$url is organisation $label's already: remove it first to label it $as"
    return 1
  fi
  if [[ -z "$label" ]]; then
    label="$as"
    if [[ -z "$label" && -n "$owner" ]]; then label="${owner,,}"
    elif [[ -z "$label" ]]; then anfs_repo_name_reply "$url"; label="${REPLY,,}"; label="${label#.}"
    fi
    _gitsrc_label_ok "$label" || { _gitsrc_err "$url: '$label' cannot label an organisation: give it one with --as <label>"; return 64; }
    if _gitsrc_org_at "$label"; then
      _gitsrc_err "organisation $label is there already, cloned from another repo: give yours another label with --as <label>"
      return 1
    fi
    gitsrc_list_writable "$GITSRC_LIST" || return 1
    [[ "$owner" != "$label" ]] || owner=""
    O="$label" OW="$owner" SO="$src_origin" _gitsrc_list_edit "$GITSRC_LIST" '.organizations[strenv(O)] = ({}
      + (strenv(OW) as $x | if $x == "" then {} else {"origin": $x} end)
      + {"resolve": "auto", "priority": 1}
      + (strenv(SO) as $x | if $x == "" then {} else {"sources": {"anfs": {"origin": $x}}} end))' || return 1
    echo "Added organisation $label (resolve: auto, priority 1): your own" >&2
  fi
  gitsrc_update "$label/$GITSRC_DEFAULT_DIR" >&2 || return 1
  echo "$label"
}

# Your own organisation's default source, into REPLY (<org>/anfs): the highest-priority
# organisation the machine's list has that a bare name reaches (gitsrc_add_own lists yours there,
# priority 1); its label in GITSRC_OWN_ORG; false when there is none. Call gitsrc_collect first.
gitsrc_own_repo() {
  local i
  REPLY="" GITSRC_OWN_ORG=""
  for i in "${!GITSRC_O_NAMES[@]}"; do
    [[ -n "${GITSRC_O_MINE[$i]}" && "${GITSRC_O_RESOLVE[$i]}" == auto && "${GITSRC_O_LAYERS[$i]}" == machine ]] || continue
    GITSRC_OWN_ORG="${GITSRC_O_NAMES[$i]}"
    REPLY="$GITSRC_OWN_ORG/$GITSRC_DEFAULT_DIR"
    return 0
  done
  return 1
}

# --- source ssh ---------------------------------------------------------------------------------

# Switch the origin remotes of cloned sources (all, or <id>) from GitHub HTTPS to SSH. No list is
# edited: an origin there is a repository's name (the URL is made from it, by ssh with GITSRC_SSH)
# or a URL its layer gave.
gitsrc_ssh() {
  local filter="${1:-}" i name dir remote found=false
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"
    [[ -z "$filter" || "$name" == "$filter" ]] || continue
    found=true
    gitsrc_dir_reply "$name"; dir="$REPLY"
    if [[ -L "$dir" ]]; then echo "$name: a link to $(readlink "$dir"), not a clone: its origin is left alone"; continue; fi
    [[ -e "$dir/.git" ]] || continue
    if remote=$(anfs_repo_ssh "$dir"); then echo "$name: origin -> $remote"
    else echo "$name: already SSH"
    fi
  done
  $found || { echo "Source not found: $filter"; return 1; }
}

# --- source update -----------------------------------------------------------------------------
# $GITSRC_CACHE_DIR/updated/<org>/<label> holds the epoch of a repo's last clone or pull. Tracking each
# repo separately means one repo skipped for local changes stays stale on its own.

# updated/<org>/anfs, updated/<org>/<name>: the sources' own layout (gitsrc_subdir)
gitsrc_updated_file() {
  gitsrc_subdir "$1"
  echo "$GITSRC_CACHE_DIR/updated/$REPLY"
}

gitsrc_mark_updated() {
  local f
  f=$(gitsrc_updated_file "$1")
  mkdir -p "${f%/*}"
  date +%s > "$(gitsrc_updated_file "$1")"
  rm -f "$(gitsrc_updated_file "$1").failed"
}

# A failed clone or pull is recorded too, so an unreachable source is retried once per
# GITSRC_UPDATE_TTL by the automatic updates instead of by every command. `source update` always tries.
gitsrc_mark_failed() {
  local f
  f=$(gitsrc_updated_file "$1")
  mkdir -p "${f%/*}"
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

# `source update [--auto] [id...]`: clone missing and pull existing git sources, all of them or the
# named ones (a bare <org>: its default source). Local paths are never cloned or pulled, and neither is a source whose directory
# is a link, whatever its line says (`anfs setup --sources`, or a local --repo whose own organization.yml
# names it by URL): it is a checkout elsewhere, someone's working copy (gitsrc_linked). Sources with uncommitted changes are
# skipped and stay stale. False if any was skipped or failed. Each source whose HEAD moved (a
# clone, a pull that brought commits) is a source.updated event in the machine scope (subject the
# id; from, to: the commits), when the tool has events.sh (anfs does).
# --auto: skipped sources are reported in one line (via debug with GITSRC_QUIET_SKIPPED=true).
gitsrc_update() {
  local auto=false
  [[ "${1:-}" == "--auto" ]] && { auto=true; shift; }
  local -a ids=()
  local w
  for w in "$@"; do gitsrc_subdir "$w"; ids+=("$REPLY"); done
  set -- ${ids[@]+"${ids[@]}"}
  local wanted=" $* " all_updated=true i repo_url repo_name dir ref line skipped=() failed=() kept=()

  if $GITSRC_DRY; then _gitsrc_update_plan "$auto" "$@"; return; fi
  gitsrc_collect
  gitsrc_view_sync
  # git's error output, a source at a time: said in one line naming the source when it fails
  local gerr
  gerr=$(mktemp "${TMPDIR:-/tmp}/gitsrc-update.XXXXXX") || return 1

  for i in "${!GITSRC_URLS[@]}"; do
    repo_url="${GITSRC_URLS[$i]}"
    repo_name="${GITSRC_NAMES[$i]}"
    gitsrc_subdir "$repo_name"; dir="$GITSRC_REPOS_DIR/$REPLY"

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
    if [[ "${GITSRC_CLONES[$i]}" == false ]]; then
      [[ $# -eq 0 ]] || echo "Not cloning $repo_name: clone: false on this machine ($GITSRC_TOOL source add $repo_name clones it)"
      continue
    fi
    # an organisation's checkout from before the organisations (sources/<org> itself a clone of its
    # .anfs): moved into its place, sources/<org>/anfs, not cloned again
    local flat="$GITSRC_REPOS_DIR/${repo_name%%/*}"
    if [[ ! -d "$dir" && "${repo_name#*/}" == "$GITSRC_DEFAULT_DIR" && -e "$flat/.git" ]]; then
      if _gitsrc_clone_of "$flat" "$repo_url" && declare -F anfs_src_relocate >/dev/null; then
        echo "Moving: $(_gitsrc_disp "$flat") -> $(_gitsrc_disp "$dir") (the organisation's default source)"
        ( RN_DRY_SET=false anfs_src_relocate "${repo_name%%/*}" "$repo_name" ) || { failed+=("$repo_name"); all_updated=false; continue; }
      else
        echo "Skipping $repo_name: $(_gitsrc_disp "$flat") is a checkout of another repo, in the way of $(_gitsrc_disp "$dir"): move it away"
        failed+=("$repo_name"); all_updated=false
        continue
      fi
    fi
    if [[ ! -d "$dir" ]]; then
      echo "Cloning: $repo_url${ref:+ ($ref)}"
      if anfs_repo_clone "$repo_url" "$dir" 2>"$gerr"; then
        [[ ! -s "$gerr" ]] || cat -- "$gerr" >&2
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
        _gitsrc_git_line "$gerr"
        _gitsrc_err "$repo_name: clone failed: $REPLY"
      fi
      continue
    fi

    if [[ -e "$dir/.git" ]] && ! _gitsrc_clone_of "$dir" "$repo_url"; then
      $auto || _gitsrc_warn "Not updating $repo_name: $(_gitsrc_disp "$dir") is a clone of $(git -C "$dir" remote get-url origin 2>/dev/null || echo "no origin"), not $repo_url (nothing changed; $GITSRC_TOOL source set $repo_name origin <origin>, or move it away)"
      failed+=("$repo_name"); all_updated=false
      continue
    fi

    # a checkout this user cannot write (a host's, mounted read-only into a VM): the host
    # keeps it current; used as it is
    if [[ -e "$dir/.git" && ! -w "$dir/.git" ]]; then
      $auto || echo "Using: $repo_name (read-only at $(_gitsrc_disp "$dir"): not pulled here)"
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
      _gitsrc_ref_update "$dir" "$ref" "$auto" 2>"$gerr" || rc=$?
    else
      _gitsrc_attach_default "$dir" 2>"$gerr" || rc=$?
      if (( rc == 0 )); then
        if $auto; then anfs_repo_update --ff-only "$dir" 2>"$gerr" || rc=$?
        else anfs_repo_update "$dir" 2>"$gerr" || rc=$?
        fi
      fi
    fi
    # what git said on the way, when it did not fail (a failure says it in one line, below)
    [[ " 0 3 4 5 " != *" $rc "* || ! -s "$gerr" ]] || cat -- "$gerr" >&2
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
        _gitsrc_git_line "$gerr"
        _gitsrc_err "$repo_name: update failed: $REPLY"
        ;;
    esac
  done
  rm -f -- "$gerr"

  # each organisation's .anfs among them links its declaration; the sources a new or changed
  # declaration brings are cloned in the same run (once: _GITSRC_UPDATE_DEPTH)
  local before_names=" ${GITSRC_NAMES[*]} " n newer=()
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ $# -eq 0 || "$wanted" == *" ${GITSRC_NAMES[$i]} "* ]] || continue
    [[ "${GITSRC_NAMES[$i]}" == */"$GITSRC_DEFAULT_DIR" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    if [[ -d "$REPLY" ]] && ! gitsrc_org_name "${GITSRC_ORGS[$i]}"; then
      _gitsrc_name_refused "${GITSRC_ORGS[$i]}" "$REPLY"
      gitsrc_org_unlink "${GITSRC_ORGS[$i]}" >/dev/null
      all_updated=false
      continue
    fi
    if $auto; then gitsrc_org_link "${GITSRC_ORGS[$i]}" >/dev/null || true
    else gitsrc_org_link "${GITSRC_ORGS[$i]}" || true
    fi
  done
  gitsrc_collect
  for n in "${GITSRC_NAMES[@]}"; do [[ "$before_names" == *" $n "* ]] || newer+=("$n"); done
  if [[ ${#newer[@]} -gt 0 && "${_GITSRC_UPDATE_DEPTH:-0}" == 0 ]]; then
    gitsrc_view_sync
    local -a again=()
    ! $auto || again+=(--auto)
    _GITSRC_UPDATE_DEPTH=1 gitsrc_update ${again[@]+"${again[@]}"} "${newer[@]}" || all_updated=false
  fi

  if $auto && [[ ${#kept[@]} -gt 0 ]]; then
    local klist
    printf -v klist '%s, ' "${kept[@]}"
    echo "Not updated (commits of yours, and the upstream moved): ${klist%, } — $GITSRC_TOOL source update rebases them, or says why it cannot"
  fi

  if $auto && [[ ${#failed[@]} -gt 0 ]]; then
    local flist
    printf -v flist '%s, ' "${failed[@]}"
    echo "Not updated (unreachable): ${flist%, } — retried automatically after ${GITSRC_UPDATE_TTL:-86400}s, or now with: $GITSRC_TOOL source update"
  fi

  if ! $auto && [[ ${#failed[@]} -gt 0 ]]; then
    local flist
    printf -v flist '%s, ' "${failed[@]}"
    echo "Not updated (failed, ${#failed[@]} source$( (( ${#failed[@]} == 1 )) || echo s)): ${flist%, }"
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

  $auto || _gitsrc_hooks_wire "$@"
  $auto || _gitsrc_unpushed "$@"
  $all_updated
}

# `source update -n` (gitsrc_update under GITSRC_DRY): what it would do to each source, in its
# order and by its rules, nothing fetched, cloned, pulled or linked: clone (its URL, its ref),
# link (a local path), move (a flat checkout of the organisation's .anfs, rename.sh's own -n),
# pull (behind and ahead as of the last fetch: -n fetches nothing), skip and why; each
# organisation's declaration linked; core's git hooks wired. The sources a declaration not
# cloned yet brings are named once it is (said). Usage: _gitsrc_update_plan <auto> [id...]
_gitsrc_update_plan() {
  local auto="$1"
  shift
  local wanted=" $* " i url name dir ref flat st
  gitsrc_collect
  for i in "${!GITSRC_URLS[@]}"; do
    url="${GITSRC_URLS[$i]}" name="${GITSRC_NAMES[$i]}" ref="${GITSRC_REFS[$i]:-}"
    gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
    [[ $# -eq 0 || "$wanted" == *" $name "* ]] || continue
    if ! gitsrc_is_git_url "$url"; then
      local path="$url"
      [[ "$path" != "~"* ]] || path="$HOME${path:1}"
      if [[ "${GITSRC_LINK_LOCAL:-false}" == true || "$path" == "$dir" ]] ||
        [[ -L "$dir" && "$(readlink "$dir")" == "$path" ]] ||
        [[ -d "$dir" && ! -L "$dir" && -d "$path" && "$(cd -P -- "$dir" && pwd -P)" == "$(cd -P -- "$path" && pwd -P)" ]]; then
        gitsrc_plan nothing "$name: linked to $path already (a local source: never pulled)"
      elif [[ -e "$dir" && ! -L "$dir" ]]; then gitsrc_plan skip "$name: $(_gitsrc_disp "$dir") is in the way of the link to $path"
      elif [[ ! -d "$path" ]]; then gitsrc_plan skip "$name: $path does not exist"
      elif [[ -L "$dir" ]]; then gitsrc_plan link "$(_gitsrc_disp "$dir") -> $path ($name: a local source; the link to $(readlink "$dir") there is replaced)"
      else gitsrc_plan link "$(_gitsrc_disp "$dir") -> $path ($name: a local source, linked, never pulled)"
      fi
      continue
    fi
    if gitsrc_linked "$name"; then
      gitsrc_plan skip "$name: a link to $(readlink "$dir") (a local checkout: never pulled)"
      continue
    fi
    if [[ "${GITSRC_CLONES[$i]}" == false ]]; then
      [[ $# -eq 0 ]] || gitsrc_plan skip "$name: clone: false on this machine ($GITSRC_TOOL source add $name clones it)"
      continue
    fi
    flat="$GITSRC_REPOS_DIR/${name%%/*}"
    if [[ ! -d "$dir" && "${name#*/}" == "$GITSRC_DEFAULT_DIR" && -e "$flat/.git" ]]; then
      if _gitsrc_clone_of "$flat" "$url" && declare -F anfs_src_relocate >/dev/null; then
        gitsrc_plan move "$(_gitsrc_disp "$flat") -> $(_gitsrc_disp "$dir") (the organisation's default source, from before the organisations), then pull it:"
        ( RN_DRY_SET=true anfs_src_relocate "${name%%/*}" "$name" ) | sed 's/^/    /' || true
      else
        gitsrc_plan skip "$name: $(_gitsrc_disp "$flat") is a checkout of another repo, in the way of $(_gitsrc_disp "$dir")"
      fi
      continue
    fi
    if [[ ! -d "$dir" ]]; then
      gitsrc_plan clone "$url at $(_gitsrc_disp "$dir")${ref:+, then check out $ref} ($name is not cloned here)"
      continue
    fi
    if [[ -e "$dir/.git" ]] && ! _gitsrc_clone_of "$dir" "$url"; then
      gitsrc_plan skip "$name: $(_gitsrc_disp "$dir") is a clone of $(git -C "$dir" remote get-url origin 2>/dev/null || echo "no origin"), not $url"
      continue
    fi
    if [[ -e "$dir/.git" && ! -w "$dir/.git" ]]; then
      gitsrc_plan nothing "$name: read-only at $(_gitsrc_disp "$dir") (not pulled here)"
      continue
    fi
    if anfs_repo_dirty "$dir"; then
      gitsrc_plan skip "$name: uncommitted changes (commit or stash them first)"
      continue
    fi
    if [[ -n "$ref" ]]; then
      gitsrc_plan fetch "$name: its tags (--prune-tags), then check out $ref (a tag detached at it, a branch tracking origin's and brought up to it)"
      continue
    fi
    st="" ANFS_REPO_BRANCH="" ANFS_REPO_UPSTREAM="" ANFS_REPO_AHEAD="" ANFS_REPO_BEHIND=""
    if anfs_repo_state "$dir"; then
      if [[ -z "$ANFS_REPO_BRANCH" ]]; then st="its detached HEAD back to its default branch, then "
      elif [[ -z "$ANFS_REPO_UPSTREAM" ]]; then gitsrc_plan fail "$name: branch $ANFS_REPO_BRANCH tracks no upstream (nothing to pull)"; continue
      fi
    fi
    if [[ -n "$ANFS_REPO_UPSTREAM" && -n "$ANFS_REPO_BEHIND" ]]; then
      if (( ${ANFS_REPO_AHEAD:-0} > 0 )); then
        st+="fetch $ANFS_REPO_UPSTREAM; its ${ANFS_REPO_AHEAD} commit$( ((ANFS_REPO_AHEAD == 1)) || echo s) of its own rebased onto it only if that applies cleanly$($auto && echo " (--auto: a fast-forward only)")"
      else
        st+="fetch $ANFS_REPO_UPSTREAM and fast-forward"
      fi
      st+=" (as of the last fetch: $ANFS_REPO_BEHIND behind, ${ANFS_REPO_AHEAD:-0} ahead; -n fetches nothing)"
    else
      st+="fetch its upstream and fast-forward"
    fi
    gitsrc_plan pull "$name: $st"
  done
  # each organisation's .anfs among them: its declaration linked (once cloned), what it declares
  # cloned in the same run
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ $# -eq 0 || "$wanted" == *" ${GITSRC_NAMES[$i]} "* ]] || continue
    [[ "${GITSRC_NAMES[$i]}" == */"$GITSRC_DEFAULT_DIR" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    if [[ ! -d "$REPLY" ]]; then
      gitsrc_plan later "${GITSRC_ORGS[$i]}: once cloned, its $GITSRC_DECL linked and the sources it declares cloned in the same run (known when it is: -n clones nothing)"
    elif ! gitsrc_org_name "${GITSRC_ORGS[$i]}"; then
      gitsrc_plan refuse "${GITSRC_ORGS[$i]}: its checkout calls itself '$REPLY': its declaration is not linked"
    else
      gitsrc_org_link "${GITSRC_ORGS[$i]}" || true
    fi
  done
  $auto || _gitsrc_hooks_plan "$@"
  return 0
}

# What _gitsrc_hooks_wire would set, nothing written: a source with no core.hooksPath pointed at
# core's runner, one naming core's runner elsewhere moved to it
_gitsrc_hooks_plan() {
  local wanted=" $* " i name dir runner old
  [[ "${GITSRC_HOOKS_WIRE:-false}" == true ]] || return 0
  anfs_repo_hooks_runner; runner="${REPLY%/}"
  [[ -n "$runner" && -x "$runner/run" ]] || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"; gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
    [[ $# -eq 0 || "$wanted" == *" $name "* ]] || continue
    [[ -d "$dir/.git" || -f "$dir/.git" ]] || continue
    anfs_repo_hooks "$dir"; old="$REPLY"
    if [[ "$ANFS_REPO_HOOKS" == none ]]; then
      gitsrc_plan git "$name: core.hooksPath set to $(_gitsrc_disp "$runner") (core's git hook runner)"
    elif [[ -n "$old" && "${old%/}" != "$runner" ]] && anfs_repo_hooks_core "$old" &&
      [[ "$ANFS_REPO_HOOKS" == missing || ( -n "${ANFS_GIT_HOOKS:-}" && "$runner" == "${ANFS_GIT_HOOKS%/}" ) ]]; then
      gitsrc_plan git "$name: core.hooksPath moved to $(_gitsrc_disp "$runner") (from $(_gitsrc_disp "$old"))"
    fi
  done
}

# Each source (of those named; every one when none is) wired to core's git hook runner, the one
# anfs_repo_hooks_runner gives, a line each (anfs-fzo46: a source runs the hooks from its clone
# or link on): one with no core.hooksPath is pointed at it (anfs_repo_hooks_wire); one whose
# core.hooksPath names core's runner elsewhere than its fixed place is moved (anfs_repo_hooks_repair:
# one no longer there, core having moved, anfs-mku3m; or a checkout's own, before it goes stale);
# one whose missing hooks path is no runner of core's is warned of, left alone, as is a hooks path
# of the repo's own. Linked checkouts too: their config is theirs. Not on --auto: a change to a
# repo's config is said.
_gitsrc_hooks_wire() {
  local wanted=" $* " i name dir runner
  [[ "${GITSRC_HOOKS_WIRE:-false}" == true ]] || return 0
  anfs_repo_hooks_runner; runner="$REPLY"
  [[ -n "$runner" ]] || return 0
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"; gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
    [[ $# -eq 0 || "$wanted" == *" $name "* ]] || continue
    [[ -d "$dir/.git" || -f "$dir/.git" ]] || continue
    if anfs_repo_hooks_wire "$dir" "$runner"; then
      echo "$name: core.hooksPath set to $(_gitsrc_disp "$runner") (core's git hook runner)"
    elif anfs_repo_hooks_repair "$dir" "$runner"; then
      if [[ "$ANFS_REPO_HOOKS" == missing ]]; then
        echo "$name: core.hooksPath moved to $(_gitsrc_disp "$runner") ($(_gitsrc_disp "$REPLY") does not exist)"
      else
        echo "$name: core.hooksPath moved to $(_gitsrc_disp "$runner") (from $(_gitsrc_disp "$REPLY"), core's checkout)"
      fi
    elif [[ "$ANFS_REPO_HOOKS" == missing ]]; then
      _gitsrc_hooks_warn "$name" "$REPLY" "$dir"
    fi
  done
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
  GIT_TERMINAL_PROMPT=0 git -C "$dir" fetch -q --tags --prune --prune-tags origin || return 1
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
  REPLY="origin has no tag or branch '$ref' (anfs source set <source> ref <ref> to change it)"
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

# git's line that says why it failed, from the file of its error output <file>, into REPLY: the
# first that is not a hint or a warning (ssh's own line comes before git's "Could not read from
# remote repository"); else the first; "git failed" when it said nothing
_gitsrc_git_line() {
  local line first=""
  REPLY=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "${line// }" ]] || continue
    [[ -n "$first" ]] || first="$line"
    case "$line" in hint:*|warning:*) continue ;; esac
    REPLY="$line"; break
  done < "$1"
  REPLY="${REPLY:-${first:-git failed}}"
}

# "1 commit", "3 commits"
_gitsrc_commits() {
  if (( $1 == 1 )); then echo "1 commit"; else echo "$1 commits"; fi
}

# What source update says when a source's commits and its upstream diverged and the commits do not
# rebase cleanly (anfs_repo_update's 3): the commits, that nothing changed, and how to keep them.
# Nothing in anfs resets a source: they stay where they are until the person decides.
_gitsrc_kept() {
  local name="$1" dir="$2" n tip line
  n=$(grep -c . <<< "$ANFS_REPO_UNPUSHED")
  tip="${ANFS_REPO_UNPUSHED%%$'\n'*}" tip="${tip%% *}"
  echo "Not updating $name: $(_gitsrc_commits "$n") here are not on $ANFS_REPO_UPSTREAM, which moved too, and they do not rebase cleanly onto it:"
  while IFS= read -r line; do echo "  $line"; done <<< "$ANFS_REPO_UNPUSHED"
  echo "Nothing was changed. Keep them before anything moves this branch:"
  echo "  rebase them by hand, then push: git -C $dir rebase $ANFS_REPO_UPSTREAM; $GITSRC_TOOL source push $name"
  echo "  or keep them on a branch: git -C $dir branch unpushed-$tip $tip"
}

# The last lines of source update: one per source (of those named; every one when none is) whose
# checkout has commits its upstream lacks ("core: 3 unpushed", as of the fetch the update just
# did), or whose branch tracks none; then how to push them. Linked checkouts too: nothing pulls
# them, but work in them is as easily lost.
_gitsrc_unpushed() {
  local wanted=" $* " i name dir names=()
  for i in "${!GITSRC_NAMES[@]}"; do
    name="${GITSRC_NAMES[$i]}"; gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
    [[ $# -eq 0 || "$wanted" == *" $name "* ]] || continue
    anfs_repo_state "$dir" || continue
    if [[ -z "$ANFS_REPO_BRANCH" ]]; then continue
    elif [[ -z "$ANFS_REPO_UPSTREAM" ]]; then echo "$name: branch $ANFS_REPO_BRANCH tracks no upstream (unpushed)"
    elif [[ -n "$ANFS_REPO_AHEAD" ]] && (( ANFS_REPO_AHEAD > 0 )); then
      echo "$name: $ANFS_REPO_AHEAD unpushed"
      names+=("$name")
    fi
  done
  [[ ${#names[@]} -eq 0 ]] || echo "Push them: $GITSRC_TOOL source push ${names[*]}"
}

# --- organization.* and source.* events (anfs-29jki) -------------------------------------------
# The merged view (what gitsrc_collect read) is recorded in $GITSRC_STATE_DIR/sources.view, one
# tab-separated row an organisation (O) and a source (S), in priority order, each field behind a
# mark so an empty one is not lost, its rank (its place in the order) last. gitsrc_view_sync
# compares the current view with it and logs, in the machine scope, one event for each
# difference, then records the current view: so an edit made by hand or by any tool, or a layer's
# file changing (an organization.yml pulled, the tool's own list in a new release), is told at the
# next `source list`, `organization list` or `source update` (and at a command that edits).
#   organization.added    subject the label; origin, resolve, priority, ui, layer, rank
#   organization.removed  subject the label; what it had (no rank)
#   organization.changed  subject the label; changed (the keys, comma-separated), each changed key
#                         as its new value and <key>_was as its old one
#   source.added          subject <org>/<label>; origin, url, ref, clone, layer, rank
#   source.removed        subject <org>/<label>; what it had (no rank)
#   source.changed        as organization.changed
# priority is the organisation's number (empty: none); rank the place among those both views
# have. No record yet (or one in an older shape): it is made, and nothing is logged. Never
# fails the caller. Call gitsrc_collect first.
gitsrc_view_sync() {
  [[ -n "${GITSRC_STATE_DIR:-}" ]] && declare -F anfs_event_log >/dev/null || return 0
  local file="$GITSRC_STATE_DIR/sources.view" cur="" old="" i
  for i in "${!GITSRC_O_NAMES[@]}"; do
    cur+="O"$'\t'"${GITSRC_O_NAMES[$i]}"$'\t'"=${GITSRC_O_ORIGINS[$i]}"$'\t'"=${GITSRC_O_RESOLVE[$i]}"$'\t'"=${GITSRC_O_PRIOS[$i]}"
    cur+=$'\t'"=${GITSRC_O_UIS[$i]:-false}"$'\t'"=${GITSRC_O_LAYERS[$i]}"$'\t'"$((i + 1))"$'\n'
  done
  for i in "${!GITSRC_NAMES[@]}"; do
    cur+="S"$'\t'"${GITSRC_NAMES[$i]}"$'\t'"=${GITSRC_ORIGINS[$i]}"$'\t'"=${GITSRC_URLS[$i]}"$'\t'"=${GITSRC_REFS[$i]}"
    cur+=$'\t'"=${GITSRC_CLONES[$i]}"$'\t'"=${GITSRC_LAYERS[$i]}"$'\t'"$((i + 1))"$'\n'
  done
  if [[ -f "$file" ]]; then
    IFS= read -r -d '' old < "$file" || true
    [[ "$old" != "$cur" ]] || return 0
    if [[ "$old" == O$'\t'* || "$old" == S$'\t'* ]]; then
      _gitsrc_view_events O organization "origin resolve priority ui layer" "$old" "$cur" || true
      _gitsrc_view_events S source "origin url ref clone layer" "$old" "$cur" || true
    fi
  fi
  mkdir -p "$GITSRC_STATE_DIR" 2>/dev/null || return 0
  printf '%s' "$cur" > "$file.$$" 2>/dev/null && mv -f "$file.$$" "$file" 2>/dev/null || rm -f "$file.$$"
  return 0
}

# The <noun>.added/removed/changed events for the rows of kind <K> (fields <keys>) between two
# recorded views (gitsrc_view_sync)
_gitsrc_view_events() {
  local kind="$1" noun="$2" keys="$3"
  local -A o=() n=() orank=() nrank=()
  local -a oo=() no=() kv=() f=() kl=()
  local line a p j k changed
  read -ra kl <<< "$keys"
  while IFS= read -r line; do
    [[ "$line" == "$kind"$'\t'* ]] || continue
    IFS=$'\t' read -ra f <<< "$line"
    a="${f[1]}"
    for j in "${!kl[@]}"; do o[$a.${kl[$j]}]="${f[$((j + 2))]#=}"; done
    o[$a]=1 oo+=("$a")
  done <<< "$4"
  while IFS= read -r line; do
    [[ "$line" == "$kind"$'\t'* ]] || continue
    IFS=$'\t' read -ra f <<< "$line"
    a="${f[1]}"
    for j in "${!kl[@]}"; do n[$a.${kl[$j]}]="${f[$((j + 2))]#=}"; done
    n[$a]=1 no+=("$a")
  done <<< "$5"
  p=0
  for a in ${oo[@]+"${oo[@]}"}; do [[ -z "${n[$a]:-}" ]] || orank[$a]=$((++p)); done
  p=0
  for a in ${no[@]+"${no[@]}"}; do [[ -z "${o[$a]:-}" ]] || nrank[$a]=$((++p)); done
  for a in ${oo[@]+"${oo[@]}"}; do
    [[ -z "${n[$a]:-}" ]] || continue
    kv=()
    for k in "${kl[@]}"; do kv+=("$k=${o[$a.$k]}"); done
    anfs_event_log --machine "$noun.removed" "$a" "${kv[@]}"
  done
  p=0
  for a in ${no[@]+"${no[@]}"}; do
    p=$((p + 1))
    if [[ -z "${o[$a]:-}" ]]; then
      kv=()
      for k in "${kl[@]}"; do kv+=("$k=${n[$a.$k]}"); done
      anfs_event_log --machine "$noun.added" "$a" "${kv[@]}" "rank=$p"
      continue
    fi
    changed="" kv=()
    for k in "${kl[@]}"; do
      [[ "${o[$a.$k]}" != "${n[$a.$k]}" ]] || continue
      changed+=",$k"; kv+=("$k=${n[$a.$k]}" "${k}_was=${o[$a.$k]}")
    done
    if [[ "${orank[$a]}" != "${nrank[$a]}" ]]; then changed+=,rank; kv+=("rank=$p" "rank_was=${orank[$a]}"); fi
    [[ -z "$changed" ]] || anfs_event_log --machine "$noun.changed" "$a" "changed=${changed#,}" "${kv[@]}"
  done
}

# source.updated for <id> when its HEAD is not <before> any more (events.sh's anfs_event_log, when
# the tool sourced it; never fails the update)
_gitsrc_moved() {
  declare -F anfs_event_log >/dev/null || return 0
  local after
  after=$(git -C "$3" rev-parse -q --verify HEAD 2>/dev/null) || return 0
  [[ "$after" != "$2" ]] || return 0
  anfs_event_log --machine source.updated "$1" "from=$2" "to=$after"
}

# A local-path source lives where it is; without GITSRC_LINK_LOCAL it is linked into the repos
# dir so every reader finds every source at $GITSRC_REPOS_DIR/<org>/<label>. Never pulled.
gitsrc_link_local() {
  local path="$1" name="$2" dir
  [[ "${GITSRC_LINK_LOCAL:-false}" == true ]] && return 0
  [[ "$path" == "~"* ]] && path="$HOME${path:1}"
  gitsrc_subdir "$name"; dir="$GITSRC_REPOS_DIR/$REPLY"
  # The source may be the directory itself (a repo created in place, e.g. by anfs setup)
  [[ "$path" == "$dir" ]] && return 0
  if [[ -d "$dir" && ! -L "$dir" && -d "$path" ]] && [[ "$(cd -P -- "$dir" && pwd -P)" == "$(cd -P -- "$path" && pwd -P)" ]]; then return 0; fi
  if [[ -L "$dir" ]]; then
    [[ "$(readlink "$dir")" == "$path" ]] && return 0
    rm -f "$dir"
  elif [[ -e "$dir" ]]; then
    echo "Skipping $name: $dir is in the way of the link to $path"
    return 1
  fi
  [[ -d "$path" ]] || { echo "Skipping $name: $path does not exist"; return 1; }
  mkdir -p "${dir%/*}"
  ln -s "$path" "$dir"
  echo "Linked: $path ($name)"
}

# True when source <id>'s directory under GITSRC_REPOS_DIR is a link: a checkout that lives
# elsewhere, never cloned or pulled (gitsrc_update)
gitsrc_linked() {
  gitsrc_subdir "$1"
  [[ -L "$GITSRC_REPOS_DIR/$REPLY" ]]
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
  GITSRC_LIST="$ANFS_MACHINE_FILE"
  GITSRC_ORGS_DIR="$ANFS_ORGS_DIR"
  GITSRC_DEFAULT_LIST="$ANFS_MACHINE_DEFAULT"
  GITSRC_DECL=organization.yml
  GITSRC_GITHUB="${ANFS_GITHUB:-https://github.com}"
  GITSRC_SSH="${ANFS_GITHUB_SSH:-false}"
  GITSRC_REPOS_DIR="$ANFS_SOURCES_HOME"
  GITSRC_CACHE_DIR="$ANFS_CACHE_HOME"
  GITSRC_STATE_DIR="$ANFS_STATE_HOME"
  GITSRC_LINK_LOCAL=false
  # source update wires each source to core's runner, or moves it to the runner's fixed place
  # (_gitsrc_hooks_wire)
  GITSRC_HOOKS_WIRE=true
  # every resource kind of the kinds register (paths.sh), core's and the installed packages'
  local k
  GITSRC_DIRS=""
  anfs_kinds_load
  for k in "${ANFS_KINDS[@]}"; do
    [[ "${ANFS_KIND_CLASS[$k]}" != resource ]] || GITSRC_DIRS+="${GITSRC_DIRS:+ }$k"
  done
  # the lists before the organisations (anfs-25m4x) are not read: said, until migrated
  local old
  for old in user.yml system.yml; do
    [[ -e "$ANFS_CONFIG_HOME/$old" || -L "$ANFS_CONFIG_HOME/$old" ]] || continue
    _gitsrc_warn "$(_gitsrc_disp "$ANFS_CONFIG_HOME/$old") is not read any more (the organisations are $(_gitsrc_disp "$ANFS_MACHINE_FILE")): anfs organization migrate"
    break
  done
}

# The name of a repo's layer of core's package, into REPLY: core (packages/core), or anfs, its
# name before anfs-mku3m (packages/anfs: said, with the rename); false when it has none.
# Usage: anfs_own_layer <repo dir>
anfs_own_layer() {
  REPLY=""
  if [[ -d "$1/packages/core" ]]; then REPLY=core
  elif [[ -d "$1/packages/anfs" ]]; then
    REPLY=anfs
    anfs_note "$(anfs_display "$1")'s packages/anfs is core's layer by its name before: rename it (git -C $(anfs_display "$1") mv packages/anfs packages/core, commit)"
  else return 1
  fi
}
