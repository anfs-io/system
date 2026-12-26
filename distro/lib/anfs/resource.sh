#!/usr/bin/env bash
# anfs: resources — the type-free parts of the resource standard (core AGENTS.md,
# "Resources: the standard"), shared by every tool whose resources are folders in a source's
# typed folder (psm's skills/ first; rsm's reports/ and hrm's people/ next). What a resource
# *does* when installed stays the tool's; this is where it comes from and who asked for it.
#
# A type is a top-level folder of a source (<kind>: skills), the file each resource's folder
# holds (<marker>: SKILL.md) and the tool that owns it. Names are one path segment (flat types;
# wsm's subspaces are resolve.sh's own). Every caller has sourced sources.sh and resolve.sh;
# link.sh and record.sh are sourced here when they are not yet.
#
#   anfs_res_type <kind> <marker> <tool> [word]
#       declare a type once per process (skills SKILL.md psm). <word>, one of them in messages:
#       resolve.sh's anfs_kind, else <kind> less a trailing s
#
# Addresses. One address names one resource:
#   <org>/<name>          that organisation's (any of its sources: resolve.sh)
#   <name>                the highest-priority organisation's; the lower ones that have it are shadowed
#   <repo>[:<name>]       outside any source (owner/repo, a URL, git@host:owner/repo): one
#                         resource, or the whole repo (<name> *). Fetching it is the tool's
#                         (psm: npx skills). Intercepted: a <repo> that is a source's (its URL in
#                         the source lists) is that source's, and a :<name> a source has is the
#                         source's (the source wins)
#
#   anfs_res_parse <kind> <address>
#       into ANFS_RES_HOW (link: a source's | address: outside), _NAME, _ADDR (canonical:
#       <source>/<name> for a link), _SRC and _DIR (link), _REPO (address), _SHADOWED (the lower
#       sources with that name, space-separated); 1 with ANFS_RES_ERR when it names nothing
#   anfs_res_list <kind> [org...]
#       every source's resource, "<org>|<name>|<dir>" in priority order (a name a higher
#       source has too is listed again: shadowed)
#
#   Both keep the caller's anfs_sources (ANFS_SRC_*): a tool with its own kind loaded may ask.
#
# Live links. A source's resource is linked as its whole directory, one relative link (absolute
# with ANFS_LINK_ABSOLUTE, link.sh), at <place>/<name> in each place the tool says; never copied. Editing it in the source changes every
# install at once.
#
#   anfs_res_link <name> <dir> <place>...
#       link <dir> at each <place>/<name>; a dangling link there is replaced, and with
#       ANFS_LINK_ABSOLUTE a relative one to <dir> (rewritten absolute). ANFS_RES_MADE (the
#       links made), ANFS_RES_BLOCKED ("<link>\t<state>"); 1 when something is in the way
#   anfs_res_link_state <name> <dir> <place>...
#       ok, partial (a later place lacks it), missing, replaced (something else at the first
#       place), missing src (anfs_res_link_state_reply: into REPLY, no subshell)
#   anfs_res_unlink <kind> <name> <dir> <place>...
#       remove the links at each <place>/<name> into <dir> (live or dangling); with <dir> empty,
#       any link into some source's <kind>/<name>. Anything else stays. ANFS_RES_GONE: removed
#
# The install record. One YAML file per tool, a list under <key> (psm: skills.yml, skills), an
# entry per canonical address:
#   {address, asked: [the addresses it was asked for by], name, how, scope (when given),
#    dir (link) | repo (otherwise), by: [who asked], installed_at, ref (link) | version}
# by: holds claims (record.sh): manual, or a caller's --by label, stored and matched as they are;
# the legacy hand reads as manual. Written whole and atomically; the caller holds its run lock.
#
#   anfs_res_claim
#       the caller's --by (cli.sh's CLI_OPT[by]) into ANFS_RES_CLAIM, manual when not given; 2
#       with ANFS_RES_ERR, a usage message, when it is not one claim word
#   anfs_res_rec_rows <file> <key> [full]
#       "<address>|<name>|<how>|<dir or repo>|<by csv>", with full also "|<asked csv>|<ref>"
#   anfs_res_rec_get <file> <key> <address>      its row; 1 when there is none
#   anfs_res_rec_find <file> <key> <arg> [fn]    the row <arg> names: its address, an address it
#       was asked for by, the address `fn <arg>` prints (the tool's canonical form), or its name
#   anfs_res_rec_put <file> <key> <address> <name> <how> <where> <by> [asked] [ref] [scope]
#       record it, <by> joining who asks and <asked> its addresses; the entry is written whole
#       from the call (a key not given is dropped) but installed_at, which stays the first
#   anfs_res_rec_unclaim <file> <key> <address> <by>   drop the claim; prints who is left (csv)
#   anfs_res_rec_del <file> <key> <address>
#   anfs_res_rec_move <file> <key> <old> <new> <dir> [ref]
#       a linked resource moved: its entry is <new> at <dir>, <old> kept in asked:
#   anfs_res_ref <dir>      the commit of the source checkout <dir> is in, short; nothing when none
#
# Functions only, the bash floor. Messages go through log.sh (the caller's name).

# The declared types (sourced twice, the table stays)
declare -p _ANFS_RES_MARKER &>/dev/null || declare -gA _ANFS_RES_MARKER=() _ANFS_RES_TOOL=() _ANFS_RES_WORD=()

anfs_res_type() {
  local kind="$1" word="${4:-}"
  [[ -n "$kind" && "$kind" != */* && -n "${2:-}" && -n "${3:-}" ]] || {
    anfs_warn "anfs_res_type: usage: <kind> <marker> <tool> [word]"
    return 64
  }
  if [[ -z "$word" ]]; then
    word=$(anfs_kind "$kind")
    [[ "$word" != "$kind" ]] || word="${kind%s}"
  fi
  _ANFS_RES_MARKER[$kind]="$2" _ANFS_RES_TOOL[$kind]="$3" _ANFS_RES_WORD[$kind]="$word"
}

# The type's marker into _ANFS_RES_M (1 with a warning when it was never declared)
_anfs_res_known() {
  _ANFS_RES_M="${_ANFS_RES_MARKER[$1]:-}"
  [[ -n "$_ANFS_RES_M" ]] && return 0
  anfs_warn "not a declared resource type: '$1' (anfs_res_type)"
  return 1
}

_anfs_res_link_lib() {
  declare -F anfs_link_one >/dev/null || . "$ANFS_LIB_DIR/link.sh"
}
_anfs_res_record_lib() {
  declare -F anfs_record_write >/dev/null || . "$ANFS_LIB_DIR/record.sh"
}

# The caller's ANFS_SRC_* (its own kind loaded) survive a call that loads <kind>'s
_anfs_res_keep_sources() {
  local f="$1" rc=0 kind="$ANFS_SRC_KIND"
  shift
  local -a names=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"}) dirs=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  local -a kdirs=(${ANFS_SRC_KDIRS[@]+"${ANFS_SRC_KDIRS[@]}"}) resolve=(${ANFS_SRC_RESOLVE[@]+"${ANFS_SRC_RESOLVE[@]}"})
  local -a srcs=(${ANFS_SRC_SOURCES[@]+"${ANFS_SRC_SOURCES[@]}"}) mounts=(${ANFS_SRC_MOUNTS[@]+"${ANFS_SRC_MOUNTS[@]}"})
  "$f" "$@" || rc=$?
  ANFS_SRC_SOURCES=(${srcs[@]+"${srcs[@]}"}) ANFS_SRC_MOUNTS=(${mounts[@]+"${mounts[@]}"})
  ANFS_SRC_NAMES=(${names[@]+"${names[@]}"}) ANFS_SRC_DIRS=(${dirs[@]+"${dirs[@]}"})
  ANFS_SRC_KDIRS=(${kdirs[@]+"${kdirs[@]}"}) ANFS_SRC_RESOLVE=(${resolve[@]+"${resolve[@]}"})
  ANFS_SRC_KIND="$kind"
  return $rc
}

# --- Addresses ------------------------------------------------------------------------------------

# A resource's matches (resolve.sh's anfs_find, the type's marker, one-segment names):
# "index<TAB>source<TAB>dir" per source that has <spec>, highest first
_anfs_res_find() {
  ANFS_RESOLVE_MARKER="${_ANFS_RES_MARKER[$1]}" ANFS_NAME_NEST=false anfs_find "$1" "$2"
}

# The same into ANFS_FOUND (anfs_find_into: no subshell)
_anfs_res_find_into() {
  ANFS_RESOLVE_MARKER="${_ANFS_RES_MARKER[$1]}" ANFS_NAME_NEST=false anfs_find_into "$1" "$2"
}

# Existing directory <dir>'s physical path into REPLY, in this shell and back (no subshell); 1
# when it cannot be entered
_anfs_res_physical() {
  local here="$PWD"
  if [[ -n "$here" && -d "$here" ]] && builtin cd -P -- "$1" 2>/dev/null; then
    REPLY="$PWD"
    builtin cd -- "$here" 2>/dev/null || builtin cd -P -- "$here" 2>/dev/null || true
  else
    REPLY=$(cd -P -- "$1" && pwd -P)
  fi
}

# <name> of organisation <org>, into ANFS_RES_DIR (canonical); 1 when it has none
_anfs_res_in_source() {
  local ANFS_FOUND
  _anfs_res_find_into "$1" "$2/$3" || return 1
  _anfs_res_physical "${ANFS_FOUND[0]##*$'\t'}" || return 1
  ANFS_RES_DIR="$REPLY"
}

# The highest-priority source with <name>, into ANFS_RES_SRC and _DIR; the lower ones into
# ANFS_RES_SHADOWED
_anfs_res_by_name() {
  local i src d line ANFS_FOUND
  ANFS_RES_SRC="" ANFS_RES_DIR="" ANFS_RES_SHADOWED=""
  _anfs_res_find_into "$1" "$2" || true
  for line in ${ANFS_FOUND[@]+"${ANFS_FOUND[@]}"}; do
    IFS=$'\t' read -r i src d <<< "$line"
    if [[ -z "$ANFS_RES_SRC" ]]; then
      ANFS_RES_SRC="$src"
      _anfs_res_physical "$d" || return 1
      ANFS_RES_DIR="$REPLY"
    else
      ANFS_RES_SHADOWED+="${ANFS_RES_SHADOWED:+ }$src"
    fi
  done
  [[ -n "$ANFS_RES_SRC" ]]
}

# owner/repo for a GitHub URL (https, git@, ssh://, with or without .git), else the URL itself, into
# REPLY
_anfs_res_repo_key() {
  local u="${1%/}"
  u="${u%.git}"
  case "$u" in
    git@github.com:*)           u="${u#git@github.com:}" ;;
    ssh://git@github.com/*)     u="${u#ssh://git@github.com/}" ;;
    https://github.com/*|http://github.com/*) u="${u#*://github.com/}" ;;
    github.com/*)               u="${u#github.com/}" ;;
  esac
  REPLY="$u"
}

# The source whose URL (the source lists) is <repo>, into ANFS_RES_SRC; 1 when none, or when that
# source has no folder of the kind loaded
_anfs_res_repo_source() {
  local key i
  _anfs_res_repo_key "$1"; key="$REPLY"
  # anfs_sources (the parse ran it) collected the source lists
  for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
    _anfs_res_repo_key "${GITSRC_URLS[$i]}"
    [[ "$REPLY" == "$key" ]] || continue
    anfs_is_source "${GITSRC_ORGS[$i]}" || return 1
    ANFS_RES_SRC="${GITSRC_ORGS[$i]}"
    return 0
  done
  return 1
}

anfs_res_parse() { _anfs_res_keep_sources _anfs_res_parse "$@"; }
anfs_res_list() { _anfs_res_keep_sources _anfs_res_list "$@"; }

_anfs_res_parse() {
  local kind="$1" a="$2" first rest name="" word tool _ANFS_RES_M
  ANFS_RES_HOW="" ANFS_RES_NAME="" ANFS_RES_ADDR="" ANFS_RES_SRC="" ANFS_RES_DIR=""
  ANFS_RES_REPO="" ANFS_RES_SHADOWED="" ANFS_RES_ERR=""
  _anfs_res_known "$kind" || { ANFS_RES_ERR="not a declared resource type: '$kind'"; return 1; }
  word="${_ANFS_RES_WORD[$kind]}" tool="${_ANFS_RES_TOOL[$kind]}"
  if [[ -z "$a" || "$a" == *[[:space:]]* ]]; then
    ANFS_RES_ERR="not a $word address: '$a'"
    return 1
  fi
  anfs_sources "$kind"
  # A bare name: the highest-priority source's
  if [[ "$a" != */* && "$a" != *:* ]]; then
    if [[ "$a" == . || "$a" == .. ]] || ! _anfs_res_by_name "$kind" "$a"; then
      ANFS_RES_ERR="no source has a $word '$a' (anfs source list)"
      return 1
    fi
    ANFS_RES_HOW=link ANFS_RES_NAME="$a" ANFS_RES_ADDR="$ANFS_RES_SRC/$a"
    return 0
  fi
  # <source>/<name>: the first segment is a source with the kind's folder
  first="${a%%/*}" rest="${a#*/}"
  if [[ "$a" != *:* && "$rest" != */* && -n "$rest" ]] && anfs_is_source "$first"; then
    if ! _anfs_res_in_source "$kind" "$first" "$rest"; then
      ANFS_RES_ERR="no $word '$rest' in $first"
      return 1
    fi
    ANFS_RES_HOW=link ANFS_RES_NAME="$rest" ANFS_RES_SRC="$first" ANFS_RES_ADDR="$a"
    local d="$ANFS_RES_DIR"
    _anfs_res_by_name "$kind" "$rest" || true
    ANFS_RES_SRC="$first" ANFS_RES_DIR="$d"
    # the others, in bash (no fork: wsm ls parses every space's skills)
    local -a _sh=()
    local _s
    read -ra _sh <<< "$ANFS_RES_SHADOWED"
    ANFS_RES_SHADOWED=""
    for _s in ${_sh[@]+"${_sh[@]}"}; do [[ "$_s" == "$first" ]] || ANFS_RES_SHADOWED+="${ANFS_RES_SHADOWED:+ }$_s"; done
    return 0
  fi
  # Outside any source: <repo>[:<name>], the name after the last : when it holds no /
  ANFS_RES_REPO="$a"
  if [[ "$a" == *:* && "${a##*:}" != */* && -n "${a##*:}" ]]; then
    name="${a##*:}" ANFS_RES_REPO="${a%:*}"
  fi
  if [[ -z "$ANFS_RES_REPO" || "$ANFS_RES_REPO" == */ ]]; then
    ANFS_RES_ERR="not a $word address: '$a'"
    return 1
  fi
  # The interception: the repo is a source's, or the name is one a source has
  if _anfs_res_repo_source "$ANFS_RES_REPO"; then
    local src="$ANFS_RES_SRC"
    if [[ -z "$name" ]]; then
      ANFS_RES_ERR="$a is the source $src: name its $kind ($src/<name>, or $tool install $src/)"
      return 1
    fi
    if ! _anfs_res_in_source "$kind" "$src" "$name"; then
      ANFS_RES_ERR="no $word '$name' in $src (the source $a names)"
      return 1
    fi
    ANFS_RES_HOW=link ANFS_RES_NAME="$name" ANFS_RES_SRC="$src" ANFS_RES_ADDR="$src/$name" ANFS_RES_REPO=""
    return 0
  fi
  if [[ -n "$name" ]] && _anfs_res_by_name "$kind" "$name"; then
    ANFS_RES_HOW=link ANFS_RES_NAME="$name" ANFS_RES_ADDR="$ANFS_RES_SRC/$name" ANFS_RES_REPO=""
    return 0
  fi
  ANFS_RES_SRC="" ANFS_RES_DIR="" ANFS_RES_SHADOWED=""
  ANFS_RES_HOW=address ANFS_RES_NAME="${name:-*}" ANFS_RES_ADDR="$a"
}

_anfs_res_list() {
  local kind="$1" i want n f _ANFS_RES_M
  local -A at=()
  shift
  _anfs_res_known "$kind" || return 1
  want=" $* "
  anfs_sources "$kind"
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    [[ $# -eq 0 || "$want" == *" ${ANFS_SRC_NAMES[$i]} "* ]] || continue
    # Not -type f: a marker may be a link (ppm and wsm link SKILL.md)
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      n="${f%/*}" n="${n##*/}"
      # one organisation's two sources with one name: refused (resolve.sh)
      if [[ -n "${at[${ANFS_SRC_NAMES[$i]}/$n]+x}" ]]; then
        _anfs_dup "${ANFS_SRC_NAMES[$i]}/$n" "${at[${ANFS_SRC_NAMES[$i]}/$n]}" "$i"
        continue
      fi
      at[${ANFS_SRC_NAMES[$i]}/$n]="$i"
      printf '%s|%s|%s\n' "${ANFS_SRC_NAMES[$i]}" "$n" "$(cd -P -- "${ANFS_SRC_DIRS[$i]}/$kind/$n" && pwd -P)"
    done < <(find "${ANFS_SRC_DIRS[$i]}/$kind" -mindepth 2 -maxdepth 2 -name "$_ANFS_RES_M" 2>/dev/null | sort)
  done
}

# --- Live links -----------------------------------------------------------------------------------

_anfs_res_name_ok() { [[ -n "$1" && "$1" != */* && "$1" != . && "$1" != .. ]]; }

ANFS_RES_MADE=() ANFS_RES_BLOCKED=()
anfs_res_link() {
  local name="$1" dir="$2" p l st
  shift 2
  ANFS_RES_MADE=() ANFS_RES_BLOCKED=()
  _anfs_res_name_ok "$name" && [[ -d "$dir" ]] || return 1
  _anfs_res_link_lib
  for p in "$@"; do
    l="$p/$name"
    st=$(anfs_link_src_state "$l" "$dir")
    # A dangling link (the resource moved or gone) is replaced
    if [[ "$st" == wrong && ! -e "$l" ]]; then rm -f -- "$l"; st=missing; fi
    # The right one, relative, where links are absolute: written again
    if [[ "$st" == ok && "${ANFS_LINK_ABSOLUTE:-}" == true && "$(readlink -- "$l")" != /* ]]; then
      rm -f -- "$l"; st=missing
    fi
    case "$st" in
      ok) ;;
      missing)
        if anfs_link_one "$dir" "$l" 2>/dev/null; then ANFS_RES_MADE+=("$l")
        else ANFS_RES_BLOCKED+=("$l"$'\t'"cannot link"); fi ;;
      *) ANFS_RES_BLOCKED+=("$l"$'\t'"$st") ;;
    esac
  done
  [[ ${#ANFS_RES_BLOCKED[@]} -eq 0 ]]
}

anfs_res_link_state() {
  local REPLY
  anfs_res_link_state_reply "$@"
  echo "$REPLY"
}

# The same into REPLY, with no subshell
anfs_res_link_state_reply() {
  local name="$1" dir="$2" p first="" have=0 n=0
  shift 2
  [[ -d "$dir" ]] || { REPLY="missing src"; return 0; }
  _anfs_res_link_lib
  for p in "$@"; do
    anfs_link_src_state_reply "$p/$name" "$dir"
    [[ -n "$first" ]] || first="$REPLY"
    n=$((n + 1))
    [[ "$REPLY" != ok ]] || have=$((have + 1))
  done
  if [[ "$first" == wrong || "$first" == "in the way" ]]; then REPLY=replaced
  elif [[ $have -eq $n ]]; then REPLY=ok
  elif [[ $have -eq 0 ]]; then REPLY=missing
  else REPLY=partial
  fi
}

ANFS_RES_GONE=()
anfs_res_unlink() {
  local kind="$1" name="$2" dir="${3:-}" p l own
  shift 3
  ANFS_RES_GONE=()
  _anfs_res_name_ok "$name" && [[ -n "$kind" ]] || return 1
  _anfs_res_link_lib
  for p in "$@"; do
    l="$p/$name"
    [[ -L "$l" ]] || continue
    if [[ -n "$dir" ]]; then
      own=$(anfs_link_src_state "$l" "$dir")
      [[ "$own" == ok || "$own" == "missing src" ]] || continue
    else
      own=$(anfs_link_owner "$l") || continue
      [[ "$own" == */"$kind"/"$name" ]] || continue
    fi
    # ANFS_RES_DRY=true: the links it would take, none taken (a remove's -n)
    if [[ "${ANFS_RES_DRY:-false}" == true ]]; then ANFS_RES_GONE+=("$l")
    else rm -f -- "$l" && ANFS_RES_GONE+=("$l"); fi
  done
  return 0
}

# --- The install record ---------------------------------------------------------------------------

# A by: list as today's vocabulary: the legacy hand is manual (once)
ANFS_RES_BY_CANON='map(sub("^hand$"; "manual")) | unique'

ANFS_RES_CLAIM=manual
anfs_res_claim() {
  ANFS_RES_CLAIM=manual ANFS_RES_ERR=""
  [[ -n "${CLI_OPT[by]+x}" ]] || return 0
  if [[ -z "${CLI_OPT[by]}" ]]; then
    ANFS_RES_ERR="--by takes a claim, a non-empty label"
    return 2
  fi
  _anfs_res_record_lib
  if ! _anfs_record_word "${CLI_OPT[by]}" 2>/dev/null; then
    ANFS_RES_ERR="--by takes one word (letters, digits, : / . _ @ + -), not '${CLI_OPT[by]}'"
    return 2
  fi
  ANFS_RES_CLAIM="${CLI_OPT[by]}"
}

# The list key is spliced into yq expressions: a plain word only
_anfs_res_key_ok() {
  [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && return 0
  anfs_warn "not a record key: '$1'"
  return 1
}

anfs_res_rec_rows() {
  local f="$1" k="$2"
  _anfs_res_key_ok "$k" || return 1
  [[ -f "$f" ]] || return 0
  if [[ "${3:-}" == full ]]; then
    yq -r ".$k"'[]? | [.address, .name, .how, (.dir // .repo // ""), ((.by // []) | '"$ANFS_RES_BY_CANON"' | join(",")),
      ((.asked // []) | join(",")), (.ref // .version // "")] | join("|")' "$f"
  else
    yq -r ".$k"'[]? | [.address, .name, .how, (.dir // .repo // ""), ((.by // []) | '"$ANFS_RES_BY_CANON"' | join(","))] | join("|")' "$f"
  fi
}

anfs_res_rec_get() {
  local row
  row=$(anfs_res_rec_rows "$1" "$2" | awk -F'|' -v a="$3" '$1 == a { print; exit }')
  [[ -n "$row" ]] || return 1
  printf '%s\n' "$row"
}

anfs_res_rec_find() {
  local f="$1" k="$2" arg="$3" fn="${4:-}" row a=""
  if row=$(anfs_res_rec_get "$f" "$k" "$arg"); then printf '%s\n' "$row"; return 0; fi
  _anfs_res_key_ok "$k" || return 1
  # An address it was asked for by (one the tool intercepted, the place it moved from)
  if [[ -f "$f" ]]; then
    a=$(ANFS_RES_Q="$arg" yq -r ".$k"'[] | select((.asked // []) | any_c(. == strenv(ANFS_RES_Q))) | .address' "$f" | head -n1) || a=""
  fi
  if [[ -n "$a" ]] && row=$(anfs_res_rec_get "$f" "$k" "$a"); then printf '%s\n' "$row"; return 0; fi
  if [[ -n "$fn" ]] && a=$("$fn" "$arg" 2>/dev/null) && [[ -n "$a" ]] && row=$(anfs_res_rec_get "$f" "$k" "$a"); then
    printf '%s\n' "$row"; return 0
  fi
  row=$(anfs_res_rec_rows "$f" "$k" | awk -F'|' -v n="$arg" '$2 == n { print; exit }')
  [[ -n "$row" ]] || return 1
  printf '%s\n' "$row"
}

# The record with <yq expression> applied, written atomically (ANFS_RES_* in the environment)
_anfs_res_rec_edit() {
  local f="$1" k="$2" out
  _anfs_res_record_lib
  [[ -f "$f" ]] || anfs_record_write "$f" "$k: []"$'\n' || return 1
  out=$(yq "$3" "$f") || return 1
  anfs_record_write "$f" "$out"$'\n'
}

anfs_res_rec_put() {
  local f="$1" k="$2" addr="$3" name="$4" how="$5" where="$6" by="$7" asked="${8:-$3}" ref="${9:-}" scope="${10:-}"
  local wk=dir rk=ref
  _anfs_res_key_ok "$k" || return 1
  [[ "$how" == link ]] || wk=repo rk=version
  # The entry goes last, built whole: <by> joins those who ask, installed_at stays the first
  ANFS_RES_A="$addr" ANFS_RES_N="$name" ANFS_RES_H="$how" ANFS_RES_K="$wk" ANFS_RES_V="$where" \
  ANFS_RES_B="$by" ANFS_RES_Q="$asked" ANFS_RES_RK="$rk" ANFS_RES_R="$ref" ANFS_RES_S="$scope" \
  ANFS_RES_T="$(date -u +%Y-%m-%dT%H:%M:%SZ)" _anfs_res_rec_edit "$f" "$k" '
    ((.'"$k"' // []) | map(select(.address == strenv(ANFS_RES_A))) | .[0]) as $e |
    ((($e | .by) // []) | '"$ANFS_RES_BY_CANON"') as $by |
    .'"$k"' = ((.'"$k"' // []) | map(select(.address != strenv(ANFS_RES_A)))) +
      [{"address": strenv(ANFS_RES_A),
        "asked": ((($e | .asked) // [strenv(ANFS_RES_A)]) + [strenv(ANFS_RES_Q)] | unique),
        "name": strenv(ANFS_RES_N), "how": strenv(ANFS_RES_H)} +
       ((strenv(ANFS_RES_S) | select(. != "") | {"scope": .}) // {}) +
       {strenv(ANFS_RES_K): strenv(ANFS_RES_V), "by": ($by + [strenv(ANFS_RES_B)] | unique),
        "installed_at": (($e | .installed_at) // strenv(ANFS_RES_T))} +
       ((strenv(ANFS_RES_R) | select(. != "") | {strenv(ANFS_RES_RK): .}) // {})]'
}

anfs_res_rec_unclaim() {
  local f="$1" k="$2" b="$4"
  _anfs_res_key_ok "$k" || return 1
  [[ -f "$f" ]] || return 0
  [[ "$b" != hand ]] || b=manual
  ANFS_RES_A="$3" ANFS_RES_B="$b" _anfs_res_rec_edit "$f" "$k" '(.'"$k"'[] | select(.address == strenv(ANFS_RES_A))).by |=
    (((. // []) | '"$ANFS_RES_BY_CANON"') - [strenv(ANFS_RES_B)])'
  ANFS_RES_A="$3" yq -r ".$k"'[] | select(.address == strenv(ANFS_RES_A)) | (.by // []) | join(",")' "$f"
}

anfs_res_rec_del() {
  _anfs_res_key_ok "$2" || return 1
  [[ -f "$1" ]] || return 0
  ANFS_RES_A="$3" _anfs_res_rec_edit "$1" "$2" '.'"$2"' |= map(select(.address != strenv(ANFS_RES_A)))'
}

anfs_res_rec_move() {
  _anfs_res_key_ok "$2" || return 1
  ANFS_RES_A="$3" ANFS_RES_N="$4" ANFS_RES_D="$5" ANFS_RES_R="${6:-}" _anfs_res_rec_edit "$1" "$2" '
    (.'"$2"'[] | select(.address == strenv(ANFS_RES_A))) |= (
      .asked = ((.asked // [strenv(ANFS_RES_A)]) + [strenv(ANFS_RES_A)] | unique) |
      .address = strenv(ANFS_RES_N) | .dir = strenv(ANFS_RES_D) |
      (select(strenv(ANFS_RES_R) != "") | .ref = strenv(ANFS_RES_R)) // .)'
}

anfs_res_ref() {
  [[ -d "$1" ]] || return 0
  git -C "$1" rev-parse --short HEAD 2>/dev/null || true
}
