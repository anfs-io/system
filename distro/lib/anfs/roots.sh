#!/usr/bin/env bash
# anfs: the paths register (anfs-61j5z), read. Where every activity's files go: lib/anfs/paths,
# the data file beside this one (its format there), and this machine's roots in
# ~/.config/anfs/machine.yml's paths: (anfs path update writes them).
#
# BOOTSTRAP SET: this file must parse and run under bash 3.2, the version macOS ships: job.sh
# sources it from a tool's preamble (the jobs root, before bash.sh), paths.sh after. Functions and
# variables only; no fork but where bash 3.2 has no other way. Sourced again by a job's paths.sh
# (its own register wins), so nothing here is guarded.
#
#   anfs_paths_load              read the register and machine.yml's roots, once a process
#   anfs_base_dir <base>         anfs's directory in an XDG base (config data state cache), into
#                                REPLY: ANFS_<BASE>_HOME, else $XDG_<BASE>_HOME/anfs; runtime:
#                                ANFS_RUNTIME_HOME, else $XDG_RUNTIME_DIR/anfs, else the state
#                                base's (macOS: no runtime directory)
#   anfs_root <root>             a root's directory into REPLY, and ANFS_ROOT_LAYER: environment
#                                (ANFS_<BASE>_<WORD>_HOME), machine (machine.yml's paths:) or
#                                register; 1 for no such root
#   anfs_root_env <root>         the root's environment variable's name, into REPLY
#   anfs_roots                   every root, one a line in the register's order: <root> TAB <base>
#                                TAB <word>
#   anfs_path_reply <activity> <base> [<key>=<value>...]
#                                an activity's directory into REPLY (<base> empty: its first),
#                                ANFS_PATH_ROOT, ANFS_PATH_LAYER and ANFS_PATH_TEMPLATE (the one
#                                used); a value not given cuts the path before it (the root, a
#                                job's vms/). 1: no such activity; 2: not in that base; 3: the
#                                values fit no template (ANFS_PATH_ERROR says why)
#                                A template's <org> not given, a <job> given: the job's own
#                                organisation (anfs_job_org); no such job: 3
#   anfs_job_org <job>           the organisation a job is in, into REPLY: the one whose
#                                organizations/<org>/jobs/<job>/ is there; 1 for none
#   anfs_orgs_dirs [base]        each organisation's directory there is, one a line: <org> TAB
#                                <dir> (the organization activity's, data by default)
#   ANFS_PATH_ACTIVITIES         the activities, in the register's order (after anfs_paths_load)
#   ANFS_PATH_BASES[i], ANFS_PATH_TEMPLATES[i], ANFS_PATH_SUMMARIES[i]
#                                the i-th activity's bases (comma-separated), templates
#                                (|-separated) and summary

_ANFS_PATHS_FILE="${BASH_SOURCE[0]%/*}/paths"
ANFS_PATH_ACTIVITIES=()
ANFS_PATH_BASES=()
ANFS_PATH_TEMPLATES=()
ANFS_PATH_SUMMARIES=()
_ANFS_PATH_MIDS=()
_ANFS_PATH_MDIRS=()
_ANFS_PATHS_LOADED=""

# A word upper-cased, - and . as _, into REPLY (bash 3.2 has no ${x^^}: a fork there only). A
# root that is a file (cache.feeds.sqlite3) has a dot in its word: ANFS_CACHE_FEEDS_SQLITE3_HOME
_anfs_roots_upper() {
  if [ "${BASH_VERSINFO[0]}" -ge 4 ]; then
    eval 'REPLY="${1^^}"'
    REPLY="${REPLY//-/_}"
    REPLY="${REPLY//./_}"
  else
    REPLY=$(printf '%s' "$1" | tr 'a-z.-' 'A-Z__')
  fi
}

anfs_base_dir() {
  local x
  case "$1" in
    config) REPLY="${ANFS_CONFIG_HOME:-}" x="${XDG_CONFIG_HOME:-}"; [ -n "$x" ] || x="$HOME/.config" ;;
    data)   REPLY="${ANFS_DATA_HOME:-}"   x="${XDG_DATA_HOME:-}";   [ -n "$x" ] || x="$HOME/.local/share" ;;
    state)  REPLY="${ANFS_STATE_HOME:-}"  x="${XDG_STATE_HOME:-}";  [ -n "$x" ] || x="$HOME/.local/state" ;;
    cache)  REPLY="${ANFS_CACHE_HOME:-}"  x="${XDG_CACHE_HOME:-}";  [ -n "$x" ] || x="$HOME/.cache" ;;
    lib)    REPLY="${ANFS_LIB_HOME:-}"    x="$HOME/.local/lib" ;;
    # what dies with the session (a resident server's socket): XDG_RUNTIME_DIR's (Linux), else,
    # where there is none (macOS), the state base's: a socket there is kept, not swept as /tmp's
    runtime)
      REPLY="${ANFS_RUNTIME_HOME:-}" x="${XDG_RUNTIME_DIR:-}"
      if [ -z "$REPLY" ] && [ -z "$x" ]; then anfs_base_dir state; return 0; fi ;;
    *) REPLY=""; return 1 ;;
  esac
  [ -n "$REPLY" ] || REPLY="$x/anfs"
  return 0
}

# machine.yml's paths:, read without yq (a bash read: this runs before any tool's libraries):
# its block of `  <base>.<word>: <dir>` lines, a value's quotes stripped and a leading ~ the home
_anfs_paths_machine() {
  local f line id v in="" re='^[[:space:]]+([a-z]+\.[a-z][a-z0-9.-]*):[[:space:]]*(.*)$'
  # paths.sh's machine.yml when it has said (a test's), else the config base's
  f=""
  [ -z "${_ANFS_MACHINE_FILE+x}" ] || f="$_ANFS_MACHINE_FILE"
  if [ -z "$f" ]; then anfs_base_dir config; f="$REPLY/machine.yml"; fi
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      paths:*) in=1; continue ;;
      ""|" "*|"	"*|"#"*) ;;
      *) in="" ;;
    esac
    [ -n "$in" ] || continue
    [[ "$line" =~ $re ]] || continue
    id="${BASH_REMATCH[1]}" v="${BASH_REMATCH[2]}"
    # a trailing comment, then the quotes
    case "$v" in \"*\"|\'*\') ;; *) v="${v%%[[:space:]]#*}" ;; esac
    v="${v%"${v##*[![:space:]]}"}"
    case "$v" in
      \"*\") v="${v#\"}"; v="${v%\"}" ;;
      \'*\') v="${v#\'}"; v="${v%\'}" ;;
    esac
    case "$v" in "~") v="$HOME" ;; "~/"*) v="$HOME/${v#\~/}" ;; esac
    [ -n "$v" ] || continue
    _ANFS_PATH_MIDS+=("$id") _ANFS_PATH_MDIRS+=("${v%/}")
  done < "$f"
}

anfs_paths_load() {
  [ -z "$_ANFS_PATHS_LOADED" ] || return 0
  _ANFS_PATHS_LOADED=1
  local a b t rest
  if [ -f "$_ANFS_PATHS_FILE" ]; then
    while read -r a b t rest; do
      case "$a" in ""|"#"*) continue ;; esac
      [ -n "$b" ] && [ -n "$t" ] || continue
      rest="${rest#--}" rest="${rest# }"
      ANFS_PATH_ACTIVITIES+=("$a") ANFS_PATH_BASES+=("$b") ANFS_PATH_TEMPLATES+=("$t") ANFS_PATH_SUMMARIES+=("$rest")
    done < "$_ANFS_PATHS_FILE"
  fi
  _anfs_paths_machine
}

# Usage: anfs_root_env <base>.<word>
anfs_root_env() {
  local b="${1%%.*}" w="${1#*.}" u
  _anfs_roots_upper "$b"; u="$REPLY"
  _anfs_roots_upper "$w"
  REPLY="ANFS_${u}_${REPLY}_HOME"
}

anfs_roots() {
  local i b t seen=" " id
  anfs_paths_load
  i=0
  while [ "$i" -lt "${#ANFS_PATH_ACTIVITIES[@]}" ]; do
    for b in ${ANFS_PATH_BASES[$i]//,/ }; do
      for t in ${ANFS_PATH_TEMPLATES[$i]//|/ }; do
        id="$b.${t%%/*}"
        case "$seen" in *" $id "*) continue ;; esac
        seen="$seen$id "
        printf '%s\t%s\t%s\n' "$id" "$b" "${t%%/*}"
      done
    done
    i=$((i + 1))
  done
}

# Usage: anfs_root <base>.<word>
anfs_root() {
  local id="$1" i v
  ANFS_ROOT_LAYER=""
  anfs_paths_load
  anfs_base_dir "${id%%.*}" || return 1
  case "$id" in *.*) ;; *) return 1 ;; esac
  anfs_root_env "$id"
  eval "v=\${$REPLY:-}"
  if [ -n "$v" ]; then REPLY="${v%/}" ANFS_ROOT_LAYER=environment; return 0; fi
  i=0
  while [ "$i" -lt "${#_ANFS_PATH_MIDS[@]}" ]; do
    if [ "${_ANFS_PATH_MIDS[$i]}" = "$id" ]; then REPLY="${_ANFS_PATH_MDIRS[$i]}" ANFS_ROOT_LAYER=machine; return 0; fi
    i=$((i + 1))
  done
  anfs_base_dir "${id%%.*}"
  REPLY="$REPLY/${id#*.}" ANFS_ROOT_LAYER=register
}

# The activity's index into REPLY; 1 when the register has none
_anfs_path_index() {
  local i=0
  anfs_paths_load
  while [ "$i" -lt "${#ANFS_PATH_ACTIVITIES[@]}" ]; do
    [ "${ANFS_PATH_ACTIVITIES[$i]}" != "$1" ] || { REPLY="$i"; return 0; }
    i=$((i + 1))
  done
  return 1
}

# Usage: anfs_job_org <job>
anfs_job_org() {
  local d
  case "$1" in ""|*/*|.*) REPLY=""; return 1 ;; esac
  anfs_root data.organizations || return 1
  for d in "$REPLY"/*/jobs/"$1"; do
    [ -d "$d" ] || continue
    d="${d%/jobs/*}"
    REPLY="${d##*/}"
    return 0
  done
  REPLY=""
  return 1
}

# Usage: anfs_orgs_dirs [base]
anfs_orgs_dirs() {
  local d
  anfs_root "${1:-data}.organizations" || return 0
  for d in "$REPLY"/*/; do
    [ -d "$d" ] || continue
    d="${d%/}"
    printf '%s\t%s\n' "${d##*/}" "$d"
  done
}

# Usage: anfs_path_reply <activity> <base> [<key>=<value>...]
anfs_path_reply() {
  local act="$1" base="$2" i kv k v t keys=" " use="" full="" rest out word ph job="" org=""
  shift 2
  ANFS_PATH_ROOT="" ANFS_PATH_LAYER="" ANFS_PATH_TEMPLATE="" ANFS_PATH_ERROR=""
  _anfs_path_index "$act" || { ANFS_PATH_ERROR="no activity '$act' in the paths register"; return 1; }
  i="$REPLY"
  # a job given and no organisation: the job's own (its directory's), when a template takes one
  for kv in "$@"; do
    case "$kv" in job=*) job="${kv#job=}" ;; org=*) org=1 ;; esac
  done
  case "|${ANFS_PATH_TEMPLATES[$i]}|" in
    *"<org>"*"<job>"*)
      if [ -n "$job" ] && [ -z "$org" ]; then
        if ! anfs_job_org "$job"; then
          ANFS_PATH_ERROR="no job '$job' in any organisation (agm job list)"
          return 3
        fi
        set -- "$@" "org=$REPLY"
      fi ;;
  esac
  if [ -z "$base" ]; then base="${ANFS_PATH_BASES[$i]%%,*}"
  else
    case ",${ANFS_PATH_BASES[$i]}," in
      *",$base,"*) ;;
      *) ANFS_PATH_ERROR="$act is in ${ANFS_PATH_BASES[$i]//,/, }, not $base"; return 2 ;;
    esac
  fi
  for kv in "$@"; do keys="$keys${kv%%=*} "; done
  # the first template that takes every value given and has them all, else the last that takes
  # them (cut at the first value not given: scratch with none is the scratch root, not a job's)
  for t in ${ANFS_PATH_TEMPLATES[$i]//|/ }; do
    ph=" " rest="$t"
    while [ "${rest#*<}" != "$rest" ]; do
      rest="${rest#*<}"; ph="$ph${rest%%>*} "; rest="${rest#*>}"
    done
    out=1
    for k in $keys; do case "$ph" in *" $k "*) ;; *) out="" ;; esac; done
    [ -n "$out" ] || continue
    use="$t"
    out=1
    for k in $ph; do case "$keys" in *" $k "*) ;; *) out="" ;; esac; done
    if [ -n "$out" ]; then full="$t"; break; fi
  done
  [ -z "$full" ] || use="$full"
  if [ -z "$use" ]; then
    ANFS_PATH_ERROR="no template of $act takes${keys% } (${ANFS_PATH_TEMPLATES[$i]})"
    ANFS_PATH_ERROR="${ANFS_PATH_ERROR//  / }"
    return 3
  fi
  ANFS_PATH_TEMPLATE="$use"
  ANFS_PATH_ROOT="$base.${use%%/*}"
  anfs_root "$ANFS_PATH_ROOT" || return 1
  ANFS_PATH_LAYER="$ANFS_ROOT_LAYER"
  out="$REPLY"
  rest="${use#*/}"
  [ "$rest" != "$use" ] || rest=""
  # each word of the template's rest: a literal, or a value given; one not given ends the path
  # (and a value given after it is the caller's mistake)
  local cut=""
  while [ -n "$rest" ]; do
    word="${rest%%/*}"
    if [ "$rest" = "$word" ]; then rest=""; else rest="${rest#*/}"; fi
    case "$word" in
      "<"*">")
        k="${word#<}" k="${k%>}" v=""
        for kv in "$@"; do [ "${kv%%=*}" != "$k" ] || v="${kv#*=}"; done
        if [ -z "$v" ] || [ -n "$cut" ]; then
          if [ -n "$v" ]; then
            ANFS_PATH_ERROR="$act's $k needs ${cut} first (${use})"
            return 3
          fi
          [ -n "$cut" ] || cut="$k"
          continue
        fi
        case "/$v/" in
          *//*|*/./*|*/../*) ANFS_PATH_ERROR="$act's $k '$v' is no name (empty, . or .. in it, or a leading /)"; return 3 ;;
        esac
        out="$out/$v" ;;
      *) [ -n "$cut" ] || out="$out/$word" ;;
    esac
  done
  REPLY="$out"
}
