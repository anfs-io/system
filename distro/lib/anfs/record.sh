#!/usr/bin/env bash
# anfs: install records — what the tools that install things share about writing down what they
# installed (plan resources/05-records). Not a schema: each tool keeps its own layout (ppm a
# tracker per package layer, psm one file of entries) and its own placement keys. What is shared:
#
#   - a run lock per tool (one install/remove/prune at a time), reentrant for the holder's children
#     (a hook, a callback that runs the same tool again);
#   - atomic writes (a reader sees the old record or the new, never part of one);
#   - `by:`, the list of who asked for a thing. A thing is removed only when its `by` is empty.
#
# A claim is an opaque label: the caller passes it (ppm and psm: --by <claim>), the tool stores it
# and matches it on remove, and never reads anything into it. Only the caller knows what its label
# means. The tools' own: `manual` (the default) and ppm's `dep:<pkg>`. Callers' labels, e.g.:
#   manual            the person, by hand (ppm install, psm install). `hand`, its name before
#                     2026-12-14, reads as manual (a claim, a <missing>, a record's by:) and is
#                     written back as manual
#   stack:<id>        stm install|remove of a stack (stack:anfs/system)
#   space:<id>        a space's (wsm; not built yet)
#   package:<pkg>     a package asks for it (psm: a package's skills; not built yet)
#   onboard           anfs setup (not built yet)
#   dep:<pkg>         ppm's own: an installed package depends on it (dep:anfs/app)
#
# ("claims" in ppm also names `ppm file claim`'s claims.yml, which is about who owns a file. The
# asker list is `by` everywhere, and the docs say "asked by".)
#
#   anfs_record_lock <lock dir> [tries]   take the tool's run lock (files.sh's anfs_lock: a mkdir
#                                          lock, a dead holder's broken). 0; 75 when another run
#                                          holds it all the tries (_ANFS_LOCK_WHY says who). A process
#                                          whose ancestor holds it (_ANFS_RECORD_HELD, exported)
#                                          gets 0 at once and holds nothing
#   anfs_record_unlock <lock dir>          release it, when this process took it
#   anfs_record_write <file> <text>        <text> as the file, atomically (its directory made)
#   anfs_record_by <file> [node] [missing] who asks, one per line. <node>: a yq path to the
#                                          entry (default `.`, the whole file); <missing>: what a
#                                          node with no by: key reads as (ppm: manual; default none)
#   anfs_record_claim <file> <claim> [node] [missing]     add <claim> (once)
#   anfs_record_unclaim <file> <claim> [node] [missing]   drop <claim>; prints who is left
#   anfs_record_set_by <file> <node> <claim>...           the whole list
#   anfs_record_unclaimed <file> [node] [missing]         true when nobody asks
#
# A node may use strenv(ANFS_RECORD_KEY): set it for the call
# (ANFS_RECORD_KEY=anfs/x anfs_record_claim "$f" manual '.skills[] | select(.address == strenv(ANFS_RECORD_KEY))').
# A claim is one word: letters, digits and : / . _ @ + - (64 otherwise). The claim functions are 1
# when the file is missing or yq cannot read it, the file untouched.
#
# Needs files.sh (anfs_lock, anfs_write_atomic), sourced here when it is not loaded yet (a tool may
# source this file alone, for the lock), and yq. Functions only, the bash floor (5.2).

declare -F anfs_lock >/dev/null || source "${BASH_SOURCE[0]%/*}/files.sh"

# Locks this process took, so unlock never removes an ancestor's
_ANFS_RECORD_MINE=" "

# Usage: anfs_record_lock <lock dir> [tries]
anfs_record_lock() {
  local lock="$1" tries="${2:-100}" entry pid
  # Held by an ancestor of this process: its children run under it
  for entry in ${_ANFS_RECORD_HELD:-}; do
    [[ "${entry%=*}" == "$lock" ]] || continue
    pid=$(cat "$lock/pid" 2>/dev/null) || pid=""
    if [[ -n "$pid" && "$pid" == "${entry##*=}" ]] && kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
  done
  mkdir -p -- "${lock%/*}" 2>/dev/null || true
  anfs_lock "$lock" "$tries" || return 75
  _ANFS_RECORD_MINE+="$lock "
  export _ANFS_RECORD_HELD="${_ANFS_RECORD_HELD:+$_ANFS_RECORD_HELD }$lock=${BASHPID:-$$}"
}

# Usage: anfs_record_unlock <lock dir>
anfs_record_unlock() {
  [[ "$_ANFS_RECORD_MINE" == *" $1 "* ]] || return 0
  anfs_unlock "$1"
  _ANFS_RECORD_MINE="${_ANFS_RECORD_MINE/ $1 / }"
}

# Usage: anfs_record_write <file> <text>
anfs_record_write() {
  [[ "$1" != */* ]] || mkdir -p -- "${1%/*}" || return 1
  anfs_write_atomic "$1" "$2"
}

# The yq filter that reads a by: list as today's vocabulary: the legacy `hand` is manual (once)
ANFS_RECORD_CANON='map(sub("^hand$"; "manual")) | unique'

# A claim is one word of the vocabulary's characters
_anfs_record_word() {
  [[ "$1" =~ ^[A-Za-z0-9:/._@+-]+$ ]] && return 0
  echo "anfs: record: not a claim: '$1'" >&2
  return 64
}

# A claim as today's vocabulary names it (the legacy hand: manual), into _ANFS_RECORD_C
_anfs_record_canon() {
  _anfs_record_word "$1" || return 64
  _ANFS_RECORD_C="$1"
  [[ "$_ANFS_RECORD_C" != hand ]] || _ANFS_RECORD_C=manual
}

# The yq literal a node with no by: reads as: [] or ["<missing>"]
_anfs_record_missing() {
  if [[ -z "${1:-}" ]]; then echo '[]'; else _anfs_record_canon "$1" 2>/dev/null || return 64; echo "[\"$_ANFS_RECORD_C\"]"; fi
}

# Usage: anfs_record_by <file> [node] [missing]
anfs_record_by() {
  local file="$1" node="${2:-.}" miss
  [[ -f "$file" ]] || return 1
  miss=$(_anfs_record_missing "${3:-}") || return 64
  yq -r "($node) | (.by // $miss) | $ANFS_RECORD_CANON | .[]" "$file" 2>/dev/null
}

# The file with <expr> applied to <node>'s by: list ($by in <expr>, the legacy hand read as
# manual), written atomically
_anfs_record_edit() {
  local file="$1" node="$2" miss="$3" expr="$4" out
  [[ -f "$file" ]] || return 1
  miss=$(_anfs_record_missing "$miss") || return 64
  out=$(yq "($node) |= (((.by // $miss) | $ANFS_RECORD_CANON) as \$by | .by = ($expr))" "$file" 2>/dev/null) || return 1
  anfs_record_write "$file" "$out"$'\n'
}

# Usage: anfs_record_claim <file> <claim> [node] [missing]
anfs_record_claim() {
  _anfs_record_canon "$2" || return 64
  ANFS_RECORD_CLAIM="$_ANFS_RECORD_C" _anfs_record_edit "$1" "${3:-.}" "${4:-}" '$by + [strenv(ANFS_RECORD_CLAIM)] | unique'
}

# Usage: anfs_record_unclaim <file> <claim> [node] [missing]
anfs_record_unclaim() {
  _anfs_record_canon "$2" || return 64
  ANFS_RECORD_CLAIM="$_ANFS_RECORD_C" _anfs_record_edit "$1" "${3:-.}" "${4:-}" '$by - [strenv(ANFS_RECORD_CLAIM)]' || return
  anfs_record_by "$1" "${3:-.}"
}

# Usage: anfs_record_set_by <file> <node> <claim>...
anfs_record_set_by() {
  local file="$1" node="$2" c list=""
  shift 2
  for c in "$@"; do
    _anfs_record_canon "$c" || return 64
    [[ ",$list," == *",\"$_ANFS_RECORD_C\","* ]] || list+="${list:+,}\"$_ANFS_RECORD_C\""
  done
  _anfs_record_edit "$file" "$node" "" "[$list]"
}

# Usage: anfs_record_unclaimed <file> [node] [missing]
anfs_record_unclaimed() {
  local by
  by=$(anfs_record_by "$@") || return 1
  [[ -z "$by" ]]
}
