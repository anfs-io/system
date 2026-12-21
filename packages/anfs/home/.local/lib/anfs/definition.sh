#!/usr/bin/env bash
# anfs: definitions — the type-free parts of the definition standard (core AGENTS.md,
# "Definitions: the standard"), shared by every tool whose definitions are folders in a source's
# typed folder (psm's skills/ first; rsm's reports/ and hrm's people/ next). What a definition
# *does* when installed stays the tool's; this is where it comes from and who asked for it.
#
# A type is a top-level folder of a source (<kind>: skills), the file each definition's folder
# holds (<marker>: SKILL.md) and the tool that owns it. Names are one path segment (flat types;
# wsm's nested spaces are resolve.sh's own). Every caller has sourced sources.sh and resolve.sh;
# link.sh and record.sh are sourced here when they are not yet.
#
#   anfs_def_type <kind> <marker> <tool> [word]
#       declare a type once per process (skills SKILL.md psm). <word>, one of them in messages:
#       resolve.sh's anfs_kind, else <kind> less a trailing s
#
# Addresses. One address names one definition:
#   <source>/<name>       that source's
#   <name>                the highest-priority source's; the lower ones that have it are shadowed
#   <repo>[:<name>]       outside any source (owner/repo, a URL, git@host:owner/repo): one
#                         definition, or the whole repo (<name> *). Fetching it is the tool's
#                         (psm: npx skills). Intercepted: a <repo> that is a source's (its URL in
#                         the source lists) is that source's, and a :<name> a source has is the
#                         source's (the source wins)
#
#   anfs_def_parse <kind> <address>
#       into ANFS_DEF_HOW (link: a source's | address: outside), _NAME, _ADDR (canonical:
#       <source>/<name> for a link), _SRC and _DIR (link), _REPO (address), _SHADOWED (the lower
#       sources with that name, space-separated); 1 with ANFS_DEF_ERR when it names nothing
#   anfs_def_list <kind> [alias...]
#       every source's definition, "<alias>|<name>|<dir>" in priority order (a name a higher
#       source has too is listed again: shadowed)
#
#   Both keep the caller's anfs_sources (ANFS_SRC_*): a tool with its own kind loaded may ask.
#
# Live links. A source's definition is linked as its whole directory, one relative link, at
# <place>/<name> in each place the tool says; never copied. Editing it in the source changes every
# install at once.
#
#   anfs_def_link <name> <dir> <place>...
#       link <dir> at each <place>/<name>; a dangling link there is replaced. ANFS_DEF_MADE (the
#       links made), ANFS_DEF_BLOCKED ("<link>\t<state>"); 1 when something is in the way
#   anfs_def_link_state <name> <dir> <place>...
#       ok, partial (a later place lacks it), missing, replaced (something else at the first
#       place), missing src
#   anfs_def_unlink <kind> <name> <dir> <place>...
#       remove the links at each <place>/<name> into <dir> (live or dangling); with <dir> empty,
#       any link into some source's <kind>/<name>. Anything else stays. ANFS_DEF_GONE: removed
#
# The install record. One YAML file per tool, a list under <key> (psm: skills.yml, skills), an
# entry per canonical address:
#   {address, asked: [the addresses it was asked for by], name, how, scope (when given),
#    dir (link) | repo (otherwise), by: [who asked], installed_at, ref (link) | version}
# by: holds claims (record.sh): manual, or a caller's --by label, stored and matched as they are;
# the legacy hand reads as manual. Written whole and atomically; the caller holds its run lock.
#
#   anfs_def_claim
#       the caller's --by (cli.sh's CLI_OPT[by]) into ANFS_DEF_CLAIM, manual when not given; 2
#       with ANFS_DEF_ERR, a usage message, when it is not one claim word
#   anfs_def_rec_rows <file> <key> [full]
#       "<address>|<name>|<how>|<dir or repo>|<by csv>", with full also "|<asked csv>|<ref>"
#   anfs_def_rec_get <file> <key> <address>      its row; 1 when there is none
#   anfs_def_rec_find <file> <key> <arg> [fn]    the row <arg> names: its address, an address it
#       was asked for by, the address `fn <arg>` prints (the tool's canonical form), or its name
#   anfs_def_rec_put <file> <key> <address> <name> <how> <where> <by> [asked] [ref] [scope]
#       record it, <by> joining who asks and <asked> its addresses; the entry is written whole
#       from the call (a key not given is dropped) but installed_at, which stays the first
#   anfs_def_rec_unclaim <file> <key> <address> <by>   drop the claim; prints who is left (csv)
#   anfs_def_rec_del <file> <key> <address>
#   anfs_def_rec_move <file> <key> <old> <new> <dir> [ref]
#       a linked definition moved: its entry is <new> at <dir>, <old> kept in asked:
#   anfs_def_ref <dir>      the commit of the source checkout <dir> is in, short; nothing when none
#
# Functions only, the bash floor. Messages go through log.sh (the caller's name).

# The declared types (sourced twice, the table stays)
declare -p _ANFS_DEF_MARKER &>/dev/null || declare -gA _ANFS_DEF_MARKER=() _ANFS_DEF_TOOL=() _ANFS_DEF_WORD=()

anfs_def_type() {
  local kind="$1" word="${4:-}"
  [[ -n "$kind" && "$kind" != */* && -n "${2:-}" && -n "${3:-}" ]] || {
    anfs_warn "anfs_def_type: usage: <kind> <marker> <tool> [word]"
    return 64
  }
  if [[ -z "$word" ]]; then
    word=$(anfs_kind "$kind")
    [[ "$word" != "$kind" ]] || word="${kind%s}"
  fi
  _ANFS_DEF_MARKER[$kind]="$2" _ANFS_DEF_TOOL[$kind]="$3" _ANFS_DEF_WORD[$kind]="$word"
}

# The type's marker into _ANFS_DEF_M (1 with a warning when it was never declared)
_anfs_def_known() {
  _ANFS_DEF_M="${_ANFS_DEF_MARKER[$1]:-}"
  [[ -n "$_ANFS_DEF_M" ]] && return 0
  anfs_warn "not a declared definition type: '$1' (anfs_def_type)"
  return 1
}

_anfs_def_link_lib() {
  declare -F anfs_link_one >/dev/null || . "${ANFS_LIB_DIR:-${ANFS_LIB:-$HOME/.local/lib/anfs}}/link.sh"
}
_anfs_def_record_lib() {
  declare -F anfs_record_write >/dev/null || . "${ANFS_LIB_DIR:-${ANFS_LIB:-$HOME/.local/lib/anfs}}/record.sh"
}

# The caller's ANFS_SRC_* (its own kind loaded) survive a call that loads <kind>'s
_anfs_def_keep_sources() {
  local f="$1" rc=0 kind="$ANFS_SRC_KIND"
  shift
  local -a names=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"}) dirs=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  local -a kdirs=(${ANFS_SRC_KDIRS[@]+"${ANFS_SRC_KDIRS[@]}"}) active=(${ANFS_SRC_ACTIVE[@]+"${ANFS_SRC_ACTIVE[@]}"})
  "$f" "$@" || rc=$?
  ANFS_SRC_NAMES=(${names[@]+"${names[@]}"}) ANFS_SRC_DIRS=(${dirs[@]+"${dirs[@]}"})
  ANFS_SRC_KDIRS=(${kdirs[@]+"${kdirs[@]}"}) ANFS_SRC_ACTIVE=(${active[@]+"${active[@]}"})
  ANFS_SRC_KIND="$kind"
  return $rc
}

# --- Addresses ------------------------------------------------------------------------------------

# A definition's matches (resolve.sh's anfs_find, the type's marker, one-segment names):
# "index<TAB>source<TAB>dir" per source that has <spec>, highest first
_anfs_def_find() {
  ANFS_RESOLVE_MARKER="${_ANFS_DEF_MARKER[$1]}" ANFS_NAME_NEST=false anfs_find "$1" "$2"
}

# <name> of source <alias>, into ANFS_DEF_DIR (canonical); 1 when it has none
_anfs_def_in_source() {
  local m
  m=$(_anfs_def_find "$1" "$2/$3") || return 1
  m="${m%%$'\n'*}"
  ANFS_DEF_DIR=$(cd -P -- "${m##*$'\t'}" && pwd -P) || return 1
}

# The highest-priority source with <name>, into ANFS_DEF_SRC and _DIR; the lower ones into
# ANFS_DEF_SHADOWED
_anfs_def_by_name() {
  local i src d
  ANFS_DEF_SRC="" ANFS_DEF_DIR="" ANFS_DEF_SHADOWED=""
  while IFS=$'\t' read -r i src d; do
    if [[ -z "$ANFS_DEF_SRC" ]]; then
      ANFS_DEF_SRC="$src"
      ANFS_DEF_DIR=$(cd -P -- "$d" && pwd -P) || return 1
    else
      ANFS_DEF_SHADOWED+="${ANFS_DEF_SHADOWED:+ }$src"
    fi
  done < <(_anfs_def_find "$1" "$2" || true)
  [[ -n "$ANFS_DEF_SRC" ]]
}

# owner/repo for a GitHub URL (https, git@, ssh://, with or without .git), else the URL itself
_anfs_def_repo_key() {
  local u="${1%/}"
  u="${u%.git}"
  case "$u" in
    git@github.com:*)           u="${u#git@github.com:}" ;;
    ssh://git@github.com/*)     u="${u#ssh://git@github.com/}" ;;
    https://github.com/*|http://github.com/*) u="${u#*://github.com/}" ;;
    github.com/*)               u="${u#github.com/}" ;;
  esac
  printf '%s\n' "$u"
}

# The source whose URL (the source lists) is <repo>, into ANFS_DEF_SRC; 1 when none, or when that
# source has no folder of the kind loaded
_anfs_def_repo_source() {
  local key i u
  key=$(_anfs_def_repo_key "$1")
  # anfs_sources (the parse ran it) collected the source lists
  for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
    u=$(_anfs_def_repo_key "${GITSRC_URLS[$i]}")
    [[ "$u" == "$key" ]] || continue
    anfs_is_source "${GITSRC_NAMES[$i]}" || return 1
    ANFS_DEF_SRC="${GITSRC_NAMES[$i]}"
    return 0
  done
  return 1
}

anfs_def_parse() { _anfs_def_keep_sources _anfs_def_parse "$@"; }
anfs_def_list() { _anfs_def_keep_sources _anfs_def_list "$@"; }

_anfs_def_parse() {
  local kind="$1" a="$2" first rest name="" word tool _ANFS_DEF_M
  ANFS_DEF_HOW="" ANFS_DEF_NAME="" ANFS_DEF_ADDR="" ANFS_DEF_SRC="" ANFS_DEF_DIR=""
  ANFS_DEF_REPO="" ANFS_DEF_SHADOWED="" ANFS_DEF_ERR=""
  _anfs_def_known "$kind" || { ANFS_DEF_ERR="not a declared definition type: '$kind'"; return 1; }
  word="${_ANFS_DEF_WORD[$kind]}" tool="${_ANFS_DEF_TOOL[$kind]}"
  if [[ -z "$a" || "$a" == *[[:space:]]* ]]; then
    ANFS_DEF_ERR="not a $word address: '$a'"
    return 1
  fi
  anfs_sources "$kind"
  # A bare name: the highest-priority source's
  if [[ "$a" != */* && "$a" != *:* ]]; then
    if [[ "$a" == . || "$a" == .. ]] || ! _anfs_def_by_name "$kind" "$a"; then
      ANFS_DEF_ERR="no source has a $word '$a' (anfs src list)"
      return 1
    fi
    ANFS_DEF_HOW=link ANFS_DEF_NAME="$a" ANFS_DEF_ADDR="$ANFS_DEF_SRC/$a"
    return 0
  fi
  # <source>/<name>: the first segment is a source with the kind's folder
  first="${a%%/*}" rest="${a#*/}"
  if [[ "$a" != *:* && "$rest" != */* && -n "$rest" ]] && anfs_is_source "$first"; then
    if ! _anfs_def_in_source "$kind" "$first" "$rest"; then
      ANFS_DEF_ERR="no $word '$rest' in $first"
      return 1
    fi
    ANFS_DEF_HOW=link ANFS_DEF_NAME="$rest" ANFS_DEF_SRC="$first" ANFS_DEF_ADDR="$a"
    local d="$ANFS_DEF_DIR"
    _anfs_def_by_name "$kind" "$rest" || true
    ANFS_DEF_SRC="$first" ANFS_DEF_DIR="$d"
    ANFS_DEF_SHADOWED=$(tr ' ' '\n' <<< "$ANFS_DEF_SHADOWED" | grep -vxF -- "$first" | paste -sd' ' -) || true
    return 0
  fi
  # Outside any source: <repo>[:<name>], the name after the last : when it holds no /
  ANFS_DEF_REPO="$a"
  if [[ "$a" == *:* && "${a##*:}" != */* && -n "${a##*:}" ]]; then
    name="${a##*:}" ANFS_DEF_REPO="${a%:*}"
  fi
  if [[ -z "$ANFS_DEF_REPO" || "$ANFS_DEF_REPO" == */ ]]; then
    ANFS_DEF_ERR="not a $word address: '$a'"
    return 1
  fi
  # The interception: the repo is a source's, or the name is one a source has
  if _anfs_def_repo_source "$ANFS_DEF_REPO"; then
    local src="$ANFS_DEF_SRC"
    if [[ -z "$name" ]]; then
      ANFS_DEF_ERR="$a is the source $src: name its $kind ($src/<name>, or $tool install $src/)"
      return 1
    fi
    if ! _anfs_def_in_source "$kind" "$src" "$name"; then
      ANFS_DEF_ERR="no $word '$name' in $src (the source $a names)"
      return 1
    fi
    ANFS_DEF_HOW=link ANFS_DEF_NAME="$name" ANFS_DEF_SRC="$src" ANFS_DEF_ADDR="$src/$name" ANFS_DEF_REPO=""
    return 0
  fi
  if [[ -n "$name" ]] && _anfs_def_by_name "$kind" "$name"; then
    ANFS_DEF_HOW=link ANFS_DEF_NAME="$name" ANFS_DEF_ADDR="$ANFS_DEF_SRC/$name" ANFS_DEF_REPO=""
    return 0
  fi
  ANFS_DEF_SRC="" ANFS_DEF_DIR="" ANFS_DEF_SHADOWED=""
  ANFS_DEF_HOW=address ANFS_DEF_NAME="${name:-*}" ANFS_DEF_ADDR="$a"
}

_anfs_def_list() {
  local kind="$1" i want n f _ANFS_DEF_M
  shift
  _anfs_def_known "$kind" || return 1
  want=" $* "
  anfs_sources "$kind"
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    [[ $# -eq 0 || "$want" == *" ${ANFS_SRC_NAMES[$i]} "* ]] || continue
    # Not -type f: a marker may be a link (ppm and wsm link SKILL.md)
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      n="${f%/*}" n="${n##*/}"
      printf '%s|%s|%s\n' "${ANFS_SRC_NAMES[$i]}" "$n" "$(cd -P -- "${ANFS_SRC_DIRS[$i]}/$kind/$n" && pwd -P)"
    done < <(find "${ANFS_SRC_DIRS[$i]}/$kind" -mindepth 2 -maxdepth 2 -name "$_ANFS_DEF_M" 2>/dev/null | sort)
  done
}

# --- Live links -----------------------------------------------------------------------------------

_anfs_def_name_ok() { [[ -n "$1" && "$1" != */* && "$1" != . && "$1" != .. ]]; }

ANFS_DEF_MADE=() ANFS_DEF_BLOCKED=()
anfs_def_link() {
  local name="$1" dir="$2" p l st
  shift 2
  ANFS_DEF_MADE=() ANFS_DEF_BLOCKED=()
  _anfs_def_name_ok "$name" && [[ -d "$dir" ]] || return 1
  _anfs_def_link_lib
  for p in "$@"; do
    l="$p/$name"
    st=$(anfs_link_src_state "$l" "$dir")
    # A dangling link (the definition moved or gone) is replaced
    if [[ "$st" == wrong && ! -e "$l" ]]; then rm -f -- "$l"; st=missing; fi
    case "$st" in
      ok) ;;
      missing)
        if anfs_link_one "$dir" "$l" 2>/dev/null; then ANFS_DEF_MADE+=("$l")
        else ANFS_DEF_BLOCKED+=("$l"$'\t'"cannot link"); fi ;;
      *) ANFS_DEF_BLOCKED+=("$l"$'\t'"$st") ;;
    esac
  done
  [[ ${#ANFS_DEF_BLOCKED[@]} -eq 0 ]]
}

anfs_def_link_state() {
  local name="$1" dir="$2" p st first="" have=0 n=0
  shift 2
  [[ -d "$dir" ]] || { echo "missing src"; return 0; }
  _anfs_def_link_lib
  for p in "$@"; do
    st=$(anfs_link_src_state "$p/$name" "$dir")
    [[ -n "$first" ]] || first="$st"
    n=$((n + 1))
    [[ "$st" != ok ]] || have=$((have + 1))
  done
  if [[ "$first" == wrong || "$first" == "in the way" ]]; then echo replaced
  elif [[ $have -eq $n ]]; then echo ok
  elif [[ $have -eq 0 ]]; then echo missing
  else echo partial
  fi
}

ANFS_DEF_GONE=()
anfs_def_unlink() {
  local kind="$1" name="$2" dir="${3:-}" p l own
  shift 3
  ANFS_DEF_GONE=()
  _anfs_def_name_ok "$name" && [[ -n "$kind" ]] || return 1
  _anfs_def_link_lib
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
    rm -f -- "$l" && ANFS_DEF_GONE+=("$l")
  done
  return 0
}

# --- The install record ---------------------------------------------------------------------------

# A by: list as today's vocabulary: the legacy hand is manual (once)
ANFS_DEF_BY_CANON='map(sub("^hand$"; "manual")) | unique'

ANFS_DEF_CLAIM=manual
anfs_def_claim() {
  ANFS_DEF_CLAIM=manual ANFS_DEF_ERR=""
  [[ -n "${CLI_OPT[by]+x}" ]] || return 0
  if [[ -z "${CLI_OPT[by]}" ]]; then
    ANFS_DEF_ERR="--by takes a claim, a non-empty label"
    return 2
  fi
  _anfs_def_record_lib
  if ! _anfs_record_word "${CLI_OPT[by]}" 2>/dev/null; then
    ANFS_DEF_ERR="--by takes one word (letters, digits, : / . _ @ + -), not '${CLI_OPT[by]}'"
    return 2
  fi
  ANFS_DEF_CLAIM="${CLI_OPT[by]}"
}

# The list key is spliced into yq expressions: a plain word only
_anfs_def_key_ok() {
  [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && return 0
  anfs_warn "not a record key: '$1'"
  return 1
}

anfs_def_rec_rows() {
  local f="$1" k="$2"
  _anfs_def_key_ok "$k" || return 1
  [[ -f "$f" ]] || return 0
  if [[ "${3:-}" == full ]]; then
    yq -r ".$k"'[]? | [.address, .name, .how, (.dir // .repo // ""), ((.by // []) | '"$ANFS_DEF_BY_CANON"' | join(",")),
      ((.asked // []) | join(",")), (.ref // .version // "")] | join("|")' "$f"
  else
    yq -r ".$k"'[]? | [.address, .name, .how, (.dir // .repo // ""), ((.by // []) | '"$ANFS_DEF_BY_CANON"' | join(","))] | join("|")' "$f"
  fi
}

anfs_def_rec_get() {
  local row
  row=$(anfs_def_rec_rows "$1" "$2" | awk -F'|' -v a="$3" '$1 == a { print; exit }')
  [[ -n "$row" ]] || return 1
  printf '%s\n' "$row"
}

anfs_def_rec_find() {
  local f="$1" k="$2" arg="$3" fn="${4:-}" row a=""
  if row=$(anfs_def_rec_get "$f" "$k" "$arg"); then printf '%s\n' "$row"; return 0; fi
  _anfs_def_key_ok "$k" || return 1
  # An address it was asked for by (one the tool intercepted, the place it moved from)
  if [[ -f "$f" ]]; then
    a=$(ANFS_DEF_Q="$arg" yq -r ".$k"'[] | select((.asked // []) | any_c(. == strenv(ANFS_DEF_Q))) | .address' "$f" | head -n1) || a=""
  fi
  if [[ -n "$a" ]] && row=$(anfs_def_rec_get "$f" "$k" "$a"); then printf '%s\n' "$row"; return 0; fi
  if [[ -n "$fn" ]] && a=$("$fn" "$arg" 2>/dev/null) && [[ -n "$a" ]] && row=$(anfs_def_rec_get "$f" "$k" "$a"); then
    printf '%s\n' "$row"; return 0
  fi
  row=$(anfs_def_rec_rows "$f" "$k" | awk -F'|' -v n="$arg" '$2 == n { print; exit }')
  [[ -n "$row" ]] || return 1
  printf '%s\n' "$row"
}

# The record with <yq expression> applied, written atomically (ANFS_DEF_* in the environment)
_anfs_def_rec_edit() {
  local f="$1" k="$2" out
  _anfs_def_record_lib
  [[ -f "$f" ]] || anfs_record_write "$f" "$k: []"$'\n' || return 1
  out=$(yq "$3" "$f") || return 1
  anfs_record_write "$f" "$out"$'\n'
}

anfs_def_rec_put() {
  local f="$1" k="$2" addr="$3" name="$4" how="$5" where="$6" by="$7" asked="${8:-$3}" ref="${9:-}" scope="${10:-}"
  local wk=dir rk=ref
  _anfs_def_key_ok "$k" || return 1
  [[ "$how" == link ]] || wk=repo rk=version
  # The entry goes last, built whole: <by> joins those who ask, installed_at stays the first
  ANFS_DEF_A="$addr" ANFS_DEF_N="$name" ANFS_DEF_H="$how" ANFS_DEF_K="$wk" ANFS_DEF_V="$where" \
  ANFS_DEF_B="$by" ANFS_DEF_Q="$asked" ANFS_DEF_RK="$rk" ANFS_DEF_R="$ref" ANFS_DEF_S="$scope" \
  ANFS_DEF_T="$(date -u +%Y-%m-%dT%H:%M:%SZ)" _anfs_def_rec_edit "$f" "$k" '
    ((.'"$k"' // []) | map(select(.address == strenv(ANFS_DEF_A))) | .[0]) as $e |
    ((($e | .by) // []) | '"$ANFS_DEF_BY_CANON"') as $by |
    .'"$k"' = ((.'"$k"' // []) | map(select(.address != strenv(ANFS_DEF_A)))) +
      [{"address": strenv(ANFS_DEF_A),
        "asked": ((($e | .asked) // [strenv(ANFS_DEF_A)]) + [strenv(ANFS_DEF_Q)] | unique),
        "name": strenv(ANFS_DEF_N), "how": strenv(ANFS_DEF_H)} +
       ((strenv(ANFS_DEF_S) | select(. != "") | {"scope": .}) // {}) +
       {strenv(ANFS_DEF_K): strenv(ANFS_DEF_V), "by": ($by + [strenv(ANFS_DEF_B)] | unique),
        "installed_at": (($e | .installed_at) // strenv(ANFS_DEF_T))} +
       ((strenv(ANFS_DEF_R) | select(. != "") | {strenv(ANFS_DEF_RK): .}) // {})]'
}

anfs_def_rec_unclaim() {
  local f="$1" k="$2" b="$4"
  _anfs_def_key_ok "$k" || return 1
  [[ -f "$f" ]] || return 0
  [[ "$b" != hand ]] || b=manual
  ANFS_DEF_A="$3" ANFS_DEF_B="$b" _anfs_def_rec_edit "$f" "$k" '(.'"$k"'[] | select(.address == strenv(ANFS_DEF_A))).by |=
    (((. // []) | '"$ANFS_DEF_BY_CANON"') - [strenv(ANFS_DEF_B)])'
  ANFS_DEF_A="$3" yq -r ".$k"'[] | select(.address == strenv(ANFS_DEF_A)) | (.by // []) | join(",")' "$f"
}

anfs_def_rec_del() {
  _anfs_def_key_ok "$2" || return 1
  [[ -f "$1" ]] || return 0
  ANFS_DEF_A="$3" _anfs_def_rec_edit "$1" "$2" '.'"$2"' |= map(select(.address != strenv(ANFS_DEF_A)))'
}

anfs_def_rec_move() {
  _anfs_def_key_ok "$2" || return 1
  ANFS_DEF_A="$3" ANFS_DEF_N="$4" ANFS_DEF_D="$5" ANFS_DEF_R="${6:-}" _anfs_def_rec_edit "$1" "$2" '
    (.'"$2"'[] | select(.address == strenv(ANFS_DEF_A))) |= (
      .asked = ((.asked // [strenv(ANFS_DEF_A)]) + [strenv(ANFS_DEF_A)] | unique) |
      .address = strenv(ANFS_DEF_N) | .dir = strenv(ANFS_DEF_D) |
      (select(strenv(ANFS_DEF_R) != "") | .ref = strenv(ANFS_DEF_R)) // .)'
}

anfs_def_ref() {
  [[ -d "$1" ]] || return 0
  git -C "$1" rev-parse --short HEAD 2>/dev/null || true
}
