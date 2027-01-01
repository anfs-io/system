#!/usr/bin/env bash
# dsm's library: what dsm's commands share, dsm's own (no other tool loads it: a tool above reads
# the stores through dsm's commands, anfs-860hm Q5). Sourced once, after lib/anfs's paths.sh,
# log.sh, cli.sh, table.sh and files.sh:
#
#   . "$(anfs_lib_dir dsm)/dsm.sh"     (set _DSM_HOT=true first on a hot path: no warnings)
#
# It sets DSM_{CONFIG,DATA,STATE,CACHE}_HOME and ANFS_DSM_LIB_HOME, and defines:
#
#   _stores_load            every store here, into P_* (the store finder's cache, stores.tsv,
#                           found again when what it was found from changed: stores.sh)
#   _store_chain <i>        the stores a reader in store <i> sees, nearest first, into CHAIN
#   _locate <path>          where a path is: L_PATH, L_DIR, L_COMMON, L_TOP, L_BRANCH, L_DEFAULT
#   _project_of_repo        the store whose repos hold L_COMMON; _project_of_dir <dir>; _project_here
#   _project_index <label>  a store by its label; _store_named <word> by any of its names or a space;
#                           _project_of_source <dir> by its clone
#   _wsm_source             the store --store (any of its names) or --space names
#   _cache_fresh, _cache_open   a cache of found things
#   _format_lib, _index_lib, _write_lib, _qa_lib, _notice_lib   the format's libraries, once
#   _frontmatter, _read_docs, _val   front matter, read by awk
#   _common_of, _expand, _now, _iso
#
# The bash floor.

# dsm's directories (its settings, ~/.config/anfs/tools/dsm/dsm.env, loaded) and its library's: beside this
# file, as anfs_lib_dir gives it (a job's copy under ANFS_JOB)
anfs_tool_paths dsm
ANFS_DSM_LIB_HOME="${ANFS_DSM_LIB_HOME:-$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)}"
# The id grammar (FORMAT.md 2.4), its one definition, the store engine's (anfs-akuyt; thistle,
# anfs-mdzl4): an id is a key and says nothing. A new record's is DSM_ID_LEN random characters of
# lowercase base36, the grammar of a store's id. One given before it, <prefix>-<hash> (a lowercase
# letter and up to 11 letters or digits, never 9 of them, then 4 to 8 of base36), stays valid as
# it is, an opaque string: nothing reads its parts (the store holding an id is found through the
# stores' indexes, never from the id). A prefix of 10 would make <prefix>-<hash> at a file name's
# start read as a new id (<id>-<slug>), so no store has one. dsm store show --json gives it out
# (id_pattern: the whole, one group); dsm's readers take it from here (an awk its parts:
# DSM_ID_LEN, DSM_ID_PREFIX_MAX, DSM_ID_HASH_MIN, DSM_ID_HASH_MAX)
DSM_ID_LEN=10 DSM_ID_PREFIX_MAX=12 DSM_ID_HASH_MIN=4 DSM_ID_HASH_MAX=8
DSM_PREFIX_PAT="([a-z][a-z0-9]{0,$(( DSM_ID_LEN - 2 ))}|[a-z][a-z0-9]{$DSM_ID_LEN,$(( DSM_ID_PREFIX_MAX - 1 ))})"
DSM_ID_PAT="($DSM_PREFIX_PAT-[0-9a-z]{$DSM_ID_HASH_MIN,$DSM_ID_HASH_MAX}|[0-9a-z]{$DSM_ID_LEN})"
# its shapes for an awk with no intervals ({m,n}: mawk's): the lengths checked apart (the parts above)
DSM_ID_SHAPE="[a-z][a-z0-9]*-[0-9a-z]+|[0-9a-z]+"
# An item's name (FORMAT.md 2.4, the word alias: gives it): a word of a-z, or two or three joined
# by -; given out beside the id grammar (the store's rules: records.sh's _rec_rules)
DSM_NAME_PAT="[a-z]+(-[a-z]+){0,2}"
_DSM_HOT="${_DSM_HOT:-false}"
# The exits of its own (core's log.sh, AGENTS.md "Exit codes"): no such record, question, notice
# or view; no such store (none here, none of that name, its clone not here)
EX_NOTFOUND="$ANFS_EX_NOTFOUND" EX_NOSTORE="$ANFS_EX_NOSTORE"

# The store's own files (FORMAT.md 1, 2.6; spigot, 43zj1tmiuo): store.yml at its root, its id and
# every setting (what makes a directory a store: a child store is any directory below with one),
# and beside it the map of its items' commits from before dsm (a line per commit and item, <sha>
# TAB <ref>)
DSM_STORE_FILE=store.yml
DSM_MAP_FILE=commits-map.tsv
# The trailer that names a commit's item (FORMAT.md 7), and the reader of a message's trailers
# (every trailer paragraph, not only git's last: trailers.awk)
DSM_TRAILER=Dsm-Item
DSM_TRAILERS_AWK="${BASH_SOURCE[0]%/*}/trailers.awk"
# The files of a store before format 4 (spigot): its settings and its id in .anfs/, read only to
# migrate it (dsm migrate --to 4, and the moves before it) and to say it is not migrated; the map
# of its commits beside them. And the tool its README's format line was named for before dsm (the
# 2.1 documents' freeze reads its history). The one place they are named
DSM_OLD_FILE=.anfs/store.yml
DSM_OLD_ID_FILE=.anfs/id
DSM_OLD_MAP_FILE=.anfs/commits-map.tsv
DSM_OLD_TOOL=chorus

fail() { anfs_fail "$@"; }

US="$ANFS_US"
# Between the items of a list value, and in place of a newline inside a value
RS=$'\x1e' GS=$'\x1d'

# The trailers of commit messages (trailers.awk, -v mode=...: its header), its separators set
_dsm_trailers() { awk -v US="$US" -v LS="$RS" -v GS="$GS" -v key="$DSM_TRAILER" -f "$DSM_TRAILERS_AWK" "$@"; }

# --- Reading frontmatter ------------------------------------------------------------------

# The frontmatter of each file named, as records, one per line:
#   <file> US US doc            the file is a document (its frontmatter opened and closed)
#   <file> US US open           it opened and never closed
#   <file> US <key> US s US <value>   a string (newlines in it as GS)
#   <file> US <key> US n US         null (empty, ~, null)
#   <file> US <key> US l US <item> RS <item>...   a list
# A file whose first line is not --- gives no record.
# shellcheck disable=SC2016
_FM_AWK='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function unquote(v,   q) {
  q = substr(v, 1, 1)
  if (length(v) >= 2 && (q == "\"" || q == Q) && substr(v, length(v)) == q) {
    v = substr(v, 2, length(v) - 2)
    if (q == "\"") { gsub(/\\"/, "\"", v); gsub(/\\\\/, "\\", v); gsub(/\\n/, GS, v); gsub(/\\t/, "\t", v) }
    else gsub(Q Q, Q, v)
    return v
  }
  # a plain value: a comment after it is not part of it
  sub(/[ \t]+#.*$/, "", v)
  return v
}
# the items of a flow list, split at the commas outside braces (a map item: {store: x, id: y})
function flowsplit(v, items,   n, i, c, d, cur) {
  if (index(v, "{") == 0) return split(v, items, ",")
  n = 0; d = 0; cur = ""
  for (i = 1; i <= length(v); i++) {
    c = substr(v, i, 1)
    if (c == "{") d++
    else if (c == "}" && d > 0) d--
    if (c == "," && d == 0) { items[++n] = cur; cur = "" } else cur = cur c
  }
  items[++n] = cur
  return n
}
# a block map item of a list (- store: x / id: y) closed: {store: x, id: y}
function closemap() { if (lmap) { lst = lst "}"; lmap = 0 } }
function emit(kind, val) { out = out FILENAME US key US kind US val "\n" }
function flush(   v, n, i, items, list) {
  if (key == "") return
  closemap()
  if (mode == "list") emit("l", lst)
  else if (mode == "block") { sub(GS "+$", "", raw); emit("s", raw) }
  else {
    v = trim(raw)
    if (v ~ /^\[.*\]$/) {
      v = substr(v, 2, length(v) - 2); list = ""
      n = flowsplit(v, items)
      for (i = 1; i <= n; i++) {
        items[i] = unquote(trim(items[i]))
        if (items[i] != "") list = list (list == "" ? "" : LS) items[i]
      }
      emit("l", list)
    } else {
      v = unquote(v)
      if (v == "" || v == "~" || v == "null" || v == "Null" || v == "NULL") emit("n", "")
      else emit("s", v)
    }
  }
  key = ""
}
FNR == 1 {
  if (infm) print FILENAME_prev US US "open"
  infm = 0; done = 0; key = ""; out = ""; lmap = 0; FILENAME_prev = FILENAME
  sub(/\r$/, "")
  if ($0 ~ /^---[ \t]*$/) infm = 1
  else { done = 1; nextfile }
  next
}
# the body is never read: nextfile (POSIX awk, BWK awk, gawk, mawk)
done { nextfile }
{
  sub(/\r$/, "")
  if ($0 ~ /^(---|\.\.\.)[ \t]*$/) {
    flush(); printf "%s", out; print FILENAME US US "doc"
    infm = 0; done = 1; nextfile
  }
  if ($0 ~ /^#/) next
  if ($0 ~ /^[A-Za-z0-9_][A-Za-z0-9_.-]*[ \t]*:([ \t]|$)/) {
    flush()
    key = $0; sub(/[ \t]*:.*$/, "", key)
    raw = $0; sub(/^[^:]*:[ \t]*/, "", raw); raw = trim(raw)
    lst = ""
    if (raw ~ /^[|>][-+0-9]*([ \t]+#.*)?$/) { mode = "block"; join = (substr(raw, 1, 1) == "|") ? GS : " "; raw = "" }
    else if (raw == "") mode = "empty"
    else mode = "plain"
    next
  }
  if (key == "") next
  if ((mode == "empty" || mode == "list") && $0 ~ /^[ \t]*- /) {
    closemap()
    v = $0; sub(/^[ \t]*- /, "", v)
    v = trim(v)
    if (v ~ /^[A-Za-z0-9_]+:[ \t]/) { lmap = 1; v = "{" v }
    else v = unquote(v)
    lst = lst (mode == "list" ? LS : "") v; mode = "list"; next
  }
  if (mode == "list" && lmap && $0 ~ /^[ \t]+[A-Za-z0-9_]+:[ \t]/) { lst = lst ", " trim($0); next }
  if (mode == "list") next
  if (mode == "block") { v = $0; sub(/^[ \t]+/, "", v); if (v == "" && join == " ") next; raw = raw (raw == "" ? "" : join) v; next }
  if ($0 ~ /^[ \t]+[^ \t]/) { v = trim($0); raw = (raw == "" ? v : raw " " v); if (mode == "empty") mode = "plain" }
}
END { if (infm) print FILENAME_prev US US "open" }
'

_frontmatter() {
  [[ $# -gt 0 ]] || return 0
  printf '%s\0' "$@" | xargs -0 awk -v Q="'" -v US="$US" -v LS="$RS" -v GS="$GS" "$_FM_AWK" 2>/dev/null || true
}

# --- Documents ----------------------------------------------------------------------------

# Every document read, in order: DOC_FILES; per index i, DOC_KEYS[i] (the keys, US-joined, in the
# file's order; a key given twice is kept once, its last value), and DOC_VAL["i<US>key"],
# DOC_KIND["i<US>key"] (s, n, l)
declare -a DOC_FILES=() DOC_KEYS=() OPEN_FILES=()
declare -A DOC_VAL=() DOC_KIND=()

# Read the frontmatter of <file>... into DOC_*. _frontmatter's records made into bash's
# assignments by one awk (_READ_AWK) and evaluated: a loop of reads in bash is seconds over
# thousands of files
_read_docs() {
  local i=-1 code
  # _READ_APPEND=1: after what was read before (the documents after the units and items)
  [[ -z "${_READ_APPEND:-}" ]] || i="${_READ_LAST:--1}"
  code=$(_frontmatter "$@" | awk -v US="$US" -v I="$i" "$_READ_AWK")
  eval "$code"
}

# _frontmatter's records (<file> US <key> US <kind> US <value>; a key "": the end of a file's
# front matter, kind doc, or one not closed, open) into the assignments _read_docs makes: the
# documents from index I+1 on, a key given twice kept once in DOC_KEYS (its first place), its last
# value; _READ_LAST the last index
# shellcheck disable=SC2016
_READ_AWK='
function q(s) { gsub(/\047/, "\047\\\047\047", s); return "\047" s "\047" }
function flush() { if (buf != "") { print "DOC_VAL+=(" buf ")"; print "DOC_KIND+=(" kbuf ")"; buf = ""; kbuf = "" } }
BEGIN { i = I + 0; cur = ""; curset = 0 }
{
  n = index($0, US); file = substr($0, 1, n - 1); r = substr($0, n + 1)
  n = index(r, US); key = substr(r, 1, n - 1); r = substr(r, n + 1)
  n = index(r, US)
  if (n) { kind = substr(r, 1, n - 1); val = substr(r, n + 1) } else { kind = r; val = "" }
  # read -r strips one trailing separator from the last field
  if (substr(val, length(val)) == US && substr(val, length(val) - 1, 1) != US) val = substr(val, 1, length(val) - 1)
  if (key == "") {
    if (kind == "doc") {
      if (!(curset && cur == file)) { flush(); i++; keys = "" }
      flush()
      print "DOC_FILES[" i "]=" q(file); print "DOC_KEYS[" i "]=" q(keys)
      cur = ""; curset = 0
    } else if (kind == "open") { flush(); print "OPEN_FILES+=(" q(file) ")" }
    next
  }
  if (!(curset && cur == file)) { flush(); i++; cur = file; curset = 1; keys = ""; delete seen }
  if (!(key in seen)) { seen[key] = 1; keys = keys (keys == "" ? "" : US) key }
  sub_ = q(i US key)
  buf = buf "[" sub_ "]=" q(val) " "; kbuf = kbuf "[" sub_ "]=" q(kind) " "
  if (length(buf) > 65536) flush()
}
END { flush(); print "_READ_LAST=" i }
'

# A document's value of <key> (a list's items separated by ", "; newlines restored) into REPLY
_val() {
  local v="${DOC_VAL["$1$US$2"]:-}"
  v="${v//$RS/, }"
  REPLY="${v//$GS/$'\n'}"
}

# A document's type as dsm reads it (document <i>), into REPLY: its type:, or a record of Quire 3's
# document type (type: document) its kind: (cxm's context: type: document, kind: context)
_val_doc_type() {
  _val "$1" type
  [[ "$REPLY" != document ]] || _val "$1" kind
}

# --- The libraries (~/.local/lib/anfs/tools/dsm/format/, index/), each once ------------------------------

# The format library, once
_format_lib() {
  [[ -z "${_FMT_LOADED:-}" ]] || return 0
  anfs_require git
  # shellcheck source=/dev/null
  source "$ANFS_DSM_LIB_HOME/format/format.sh"
  _FMT_LOADED=1
}

# The source's index (anfs-adru2), once: the only reader of a store's records (sqlite3 a
# dependency: a failure naming it when it is not here)
_index_lib() {
  [[ -z "${_IDX_LOADED:-}" ]] || return 0
  anfs_require sqlite3 "ppm install anfs/dsm: its system packages"
  # shellcheck source=/dev/null
  source "$ANFS_DSM_LIB_HOME/index/index.sh"
  _IDX_LOADED=1
}

_write_lib() {
  _format_lib
  # shellcheck source=/dev/null
  source "$ANFS_DSM_LIB_HOME/format/write.sh"
}
_qa_lib() {
  _format_lib
  # shellcheck source=/dev/null
  declare -F _qa_cmd_ask >/dev/null || source "$ANFS_DSM_LIB_HOME/format/qa.sh"
}
_notice_lib() {
  _qa_lib
  # shellcheck source=/dev/null
  declare -F _nt_cmd_list >/dev/null || source "$ANFS_DSM_LIB_HOME/format/notice.sh"
}

# --- A source named by --store or --space ----------------------------------------------------

# The docs store --store (any of its names: its store id, .anfs/id, j5ftceiysh; its wsm
# repository id, anfs-dev/docs as `wsm repo list` prints it; its label, dsm store list's STORE) or
# --space (a wsm space id: the store it reads, its own or the nearest up the tree; else, when
# exactly one of its repositories is a store in the format (FORMAT.md), that one) names, into REPLY (its
# directory, as wsm says it). 1 when neither is given; a failure when it names none (1), or a space
# holds several (2, naming them). A store the finder found is answered from its cache, no wsm
# (anfs-4gg9e: wsm repo list is 0.6 s of every ui read); else wsm's lists (_pj_lists: wsm repo
# list, wsm ls --json's sources), never by guessing paths
_wsm_source() {
  local store="${CLI_OPT[store]:-}" space="${CLI_OPT[space]:-}" out d id i k
  local -a cands=()
  [[ -n "$store$space" ]] || return 1
  [[ -z "$store" || -z "$space" ]] || cli_usage_err "give --store or --space, not both"
  # a space as every tool takes one (scope.sh's anfs_active_space): a path, a space id, a bare name
  # from the directory; one it cannot resolve is taken as written (wsm's lists say)
  if [[ -n "$space" ]]; then
    _dsm_scope
    if anfs_active_space --space "$space" --quiet; then space="$_ANFS_ACTIVE_SPACE"; fi
  fi
  _stores_load
  if [[ -n "$store" ]]; then
    # its ids first (the store's, its repository's: refs.sh's REF_BYID), then its label
    for i in "${!P_NAME[@]}"; do
      [[ "${P_STATUS[$i]}" == ok && -d "${P_SPATH[$i]}" ]] || continue
      if [[ "${P_STORE[$i]}" == "$store" || "${P_SID[$i]}" == "$store" ]]; then REPLY="${P_SPATH[$i]}"; return 0; fi
    done
    for i in "${!P_NAME[@]}"; do
      [[ "${P_STATUS[$i]}" == ok && -d "${P_SPATH[$i]}" ]] || continue
      if [[ "${P_NAME[$i]}" == "$store" ]]; then REPLY="${P_SPATH[$i]}"; return 0; fi
    done
  fi
  if [[ -n "$space" ]]; then
    for k in "${!P_SPNAME[@]}"; do
      [[ "${P_SPNAME[$k]}" == "$space" ]] || continue
      for i in "${!P_NAME[@]}"; do
        [[ "${P_STATUS[$i]}" == ok && "${P_SID[$i]}" == "${P_SPSID[$k]}" && -d "${P_SPATH[$i]}" ]] || continue
        REPLY="${P_SPATH[$i]}"; return 0
      done
    done
  fi
  anfs_require wsm "ppm install anfs/wsm"
  anfs_require jq "ppm install anfs/core"
  # wsm's repositories and the sources the spaces work on (stores.sh's lists: wsm repo list and
  # wsm ls --json's sources, anfs-pdmzq): a store by its repository id the finder has not found
  _project_lib
  _pj_lists
  if [[ -n "$store" ]]; then
    [[ -n "${PJ_KNOWN[$store]:-}" || -z "${PJ_BYNAME[$store]:-}" ]] || store="${PJ_BYNAME[$store]}"
    [[ "${PJ_KNOWN[$store]:-}" == wsm ]] ||
      anfs_fail_next 1 "dsm store list" "$store: no such store (--store takes its id, its wsm repository id or its label)"
    d="${PJ_DIR[$store]:-}"
    [[ -n "$d" && -d "$d" ]] || anfs_fail_next 1 "wsm repo install" "$store: not cloned here"
    REPLY="$d"
    return 0
  fi
  # the one repository of the space that is a store
  for id in "${PJ_WSM[@]}"; do
    [[ "${PJ_SPACE[$id]:-}" == "$space" ]] || continue
    d="${PJ_DIR[$id]:-}"
    [[ -n "$d" && -d "$d" ]] || continue
    if [[ -f "$d/$DSM_STORE_FILE" ]]; then cands+=("$id"$'\t'"$d"); fi
  done
  case ${#cands[@]} in
    0) anfs_fail_next 1 "wsm repo list $space" "space $space: none of its repositories here is a document store (dsm store list)" ;;
    1) REPLY="${cands[0]#*$'\t'}" ;;
    *) local names=""
       for d in "${cands[@]}"; do names+="${names:+, }${d%%$'\t'*}"; done
       anfs_fail 2 "space $space has ${#cands[@]} document stores ($names): name one with --store" ;;
  esac
}

# scope.sh (the active space: anfs_active_space, anfs_space_at), once
_dsm_scope() {
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
}

# The store a space reads (its own, else the nearest up the tree: the cache's #d lines), into REPLY
# (its index); 1 when it reads none
_store_of_space() {
  local k i
  for k in "${!P_SPNAME[@]}"; do
    [[ "${P_SPNAME[$k]}" == "$1" && -n "${P_SPSID[$k]}" ]] || continue
    for i in "${!P_NAME[@]}"; do
      [[ "${P_STATUS[$i]}" == ok && "${P_SID[$i]}" == "${P_SPSID[$k]}" ]] || continue
      REPLY="$i"; return 0
    done
  done
  REPLY=""
  return 1
}

# The store that holds record id <ref> (anfs-0zvi6 Q9: an id finds its store from anywhere), into
# REPLY (its index): the first of dsm store list's whose index (or items' files) has it, found
# through the stores, never from the id (thistle, anfs-mdzl4: an id says nothing of its store); 1
# when <ref> is no id or no store here has it
_store_of_id() {
  local ref="$1" c src0="${FMT_SRC:-}" pi0="${FMT_PI:-}"
  REPLY=""
  [[ "$ref" =~ ^$DSM_ID_PAT$ ]] || return 1
  _format_lib
  _ref_stores
  for c in "${REF_ORDER[@]}"; do
    FMT_SRC="${P_SCANON[$c]}" FMT_PI="$c"
    if _ref_exists "$c" "$ref"; then FMT_SRC="$src0" FMT_PI="$pi0" REPLY="$c"; return 0; fi
  done
  FMT_SRC="$src0" FMT_PI="$pi0" REPLY=""
  return 1
}

# The project whose source is <dir> (or a worktree of it), into REPLY (its index); 1 when none
_project_of_source() {
  local i dir
  anfs_canon_reply "$1"; dir="$REPLY"
  _stores_load
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    if [[ "$dir" == "${P_SCANON[$i]}" ]]; then REPLY="$i"; return 0; fi
    if _common_of "$dir" && [[ -n "${P_SCOMMON[$i]}" && "$REPLY" == "${P_SCOMMON[$i]}" ]]; then REPLY="$i"; return 0; fi
  done
  REPLY=""
  return 1
}

# --- Stores -------------------------------------------------------------------------------

EX_EXISTS=73
# The store finder's cache (stores.sh), $ANFS_DSM_CACHE_HOME/stores.tsv
STORES_CACHE="$ANFS_DSM_CACHE_HOME/stores.tsv"
# The caches' first lines: a cache written by another version of this is rebuilt
STORES_HEAD="#dsm stores v2"

# A project's name: a file name, no dot first
_name_ok() { [[ "$1" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]]; }

# The canonical git common directory of the repo at <dir> into REPLY (one git); 1 when none
_common_of() {
  local out
  REPLY=""
  [[ -d "$1" ]] || return 1
  out=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [[ -n "$out" ]] || return 1
  anfs_canon_reply "$out"
}

# The store finder (~/.local/lib/anfs/tools/dsm/stores.sh), once
_project_lib() {
  [[ -z "${_PJ_LOADED:-}" ]] || return 0
  # shellcheck source=/dev/null
  source "$ANFS_DSM_LIB_HOME/stores.sh"
  _PJ_LOADED=1
}

_cache_fresh() {
  local file="$1" head="$2" line
  local -a cl=()
  [[ -f "$file" ]] || return 1
  mapfile -t cl < "$file" 2>/dev/null || return 1
  [[ "${cl[0]:-}" == "$head" ]] || return 1
  for line in "${cl[@]:1}"; do
    case "$line" in
      "#w "*) [[ -e "${line#\#w }" && ! "${line#\#w }" -nt "$file" ]] || return 1 ;;
      "#a "*) [[ ! -e "${line#\#a }" ]] || return 1 ;;
      "#"*) ;;
      *) break ;;
    esac
  done
  return 0
}

# Cache <file> (first line <head>) read into fd STORE_FD, made again by <discover> first when it is
# stale (written where it can be: else read from what was found). The cache's time is when <discover>
# began, not when it was written (a stamp's, touch -r): what changed while it ran is newer than the
# cache, so the next run finds it again (8bc08eea)
_cache_open() {
  local file="$1" head="$2" discover="$3" lines stamp
  CACHE_LINES="" CACHE_SRC="$file"
  if ! _cache_fresh "$file" "$head"; then
    stamp="${file%/*}/.${file##*/}.$$.stamp"
    mkdir -p -- "${file%/*}" 2>/dev/null && : > "$stamp" 2>/dev/null || stamp=""
    lines=$("$discover")
    if [[ -n "$stamp" ]] && anfs_write_atomic "$file" "$lines"$'\n' 600 2>/dev/null &&
       touch -r "$stamp" -- "$file" 2>/dev/null; then :
    else
      anfs_debug "cannot write $file"
      rm -f -- "$file" 2>/dev/null
      CACHE_SRC="" CACHE_LINES="$lines"
    fi
    [[ -z "$stamp" ]] || rm -f -- "$stamp"
  fi
}

# The store finder's (stores.sh): every store dsm finds, into P_NAME (its label),
# P_FILE (its space.yml), P_CFILE (its settings file: .anfs/store.yml,
# or the old one), P_STATUS, P_STYPE (its kind: docs, or register: a register only, anfs-4ysxi),
# P_SPATH, P_SCANON, P_SCOMMON, P_REPOS, P_RCANON, P_RCOMMON (the last three RS-joined: the
# store's repos that resolved: its tree and those beyond it, whose commits count), P_PREFIX, P_SID
# (its source's id), P_IDS (the store's repos' ids as written, RS), P_INAMES (each one's
# <space>/<name>), P_UNRES (RS: "<severity> <id> <why>" for each that did not resolve), P_STORE
# (its id), P_SPACE, P_DEP (the old keys it was read from; unmigrated: its old settings file), P_UP (the store above it: its parent space's docs, a wsm repository id; ""
# at the top: anfs-hw0r8), P_AWAY (RS: the tree's repositories not cloned here, <space>/<name>).
# From its cache, found again first when it is stale (wsm repo list,
# wsm ls, anfs source ls, a yq per file). format/ and index/ read only these
declare -a P_NAME=() P_FILE=() P_CFILE=() P_STATUS=() P_STYPE=() P_SPATH=()
declare -a P_SCANON=() P_SCOMMON=() P_REPOS=() P_RCANON=() P_RCOMMON=() P_PREFIX=() P_SID=() P_IDS=() P_INAMES=() P_AWAY=()
declare -a P_UNRES=() P_STORE=() P_SPACE=() P_DEP=() P_UP=()
# each installed space's directory (canonical), the store its docs resolve to (a wsm repository
# id), its name and its register (a wsm repository id): the cache's #d lines (anfs-kkeka)
declare -a P_SPDIR=() P_SPSID=() P_SPNAME=() P_SPREG=()
# every space known: its id, parent ("" at the top), docs and register (wsm repository ids), where
# its register comes from (own, a space above, default) and its directory ("" not installed): the
# cache's #t lines (the register's tree, notice.sh's _nt_tree)
declare -a P_TSPACE=() P_TPARENT=() P_TDOCS=() P_TREG=() P_TFROM=() P_TDIR=()
_STORES_LOADED=false
_stores_reset() {
  P_NAME=() P_FILE=() P_CFILE=() P_STATUS=() P_STYPE=() P_SPATH=() P_SCANON=() P_SCOMMON=() P_REPOS=() P_RCANON=()
  P_RCOMMON=() P_PREFIX=() P_SID=() P_IDS=() P_INAMES=() P_AWAY=() P_UNRES=() P_STORE=() P_SPACE=() P_DEP=() P_UP=()
  P_SPDIR=() P_SPSID=() P_SPNAME=() P_SPREG=()
  P_TSPACE=() P_TPARENT=() P_TDOCS=() P_TREG=() P_TFROM=() P_TDIR=()
}
_stores_discover() { _project_lib; _pj_discover; }
_stores_load() {
  local name file status stype spath scanon scommon repos rcanon rcommon prefix sid ids inames unres
  local store space dep up cfile i=0 c u fd
  $_STORES_LOADED && return 0
  _STORES_LOADED=true
  _cache_open "$STORES_CACHE" "$STORES_HEAD" _stores_discover
  if [[ -n "$CACHE_SRC" ]]; then exec {fd}< "$CACHE_SRC"; else exec {fd}<<< "$CACHE_LINES"; fi
  _stores_reset
  while IFS="$US" read -r -u "$fd" name file status stype spath scanon scommon repos rcanon rcommon prefix sid ids inames unres store space dep up cfile away; do
    if [[ "$name" == "#d "* ]]; then P_SPDIR+=("${name#\#d }") P_SPSID+=("$file") P_SPNAME+=("$status") P_SPREG+=("$stype"); continue; fi
    if [[ "$name" == "#t "* ]]; then
      P_TSPACE+=("${name#\#t }") P_TPARENT+=("$file") P_TDOCS+=("$status") P_TREG+=("$stype") P_TFROM+=("$spath") P_TDIR+=("$scanon")
      continue
    fi
    [[ -n "$name" && "$name" != "#"* ]] || continue
    P_NAME[i]="$name" P_FILE[i]="$file" P_CFILE[i]="$cfile" P_STATUS[i]="$status" P_STYPE[i]="$stype"
    P_SPATH[i]="$spath" P_SCANON[i]="$scanon" P_SCOMMON[i]="$scommon"
    P_REPOS[i]="$repos" P_RCANON[i]="$rcanon" P_RCOMMON[i]="$rcommon"
    P_PREFIX[i]="$prefix" P_SID[i]="$sid" P_IDS[i]="$ids" P_INAMES[i]="$inames" P_UNRES[i]="$unres"
    P_STORE[i]="$store" P_SPACE[i]="$space" P_DEP[i]="$dep" P_UP[i]="$up" P_AWAY[i]="$away"
    i=$(( i + 1 ))
  done
  exec {fd}<&-
  # a repo that was no git repo when the cache was made and is one now: found again
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok && -n "${P_REPOS[$i]}" ]] || continue
    local -a ws cs
    IFS="$RS" read -ra ws <<< "${P_RCANON[$i]}"
    IFS="$RS" read -ra cs <<< "${P_RCOMMON[$i]}"
    for c in "${!ws[@]}"; do
      if [[ -z "${cs[$c]:-}" && -e "${ws[$c]}/.git" ]]; then
        rm -f -- "$STORES_CACHE"
        _STORES_LOADED=false
        _stores_reset
        _stores_load
        return 0
      fi
    done
  done
  # check and brief say nothing of it (brief names the ids that did not resolve); the others warn
  $_DSM_HOT && return 0
  local -a us
  for i in "${!P_NAME[@]}"; do
    if [[ "${P_STATUS[$i]}" != ok ]]; then
      anfs_warn "$(anfs_display "${P_FILE[$i]}"): ${P_STATUS[$i]}; the store is skipped"
      continue
    fi
    [[ -n "${P_UNRES[$i]}" ]] || continue
    IFS="$RS" read -ra us <<< "${P_UNRES[$i]}"
    for u in "${us[@]}"; do
      # a repo this machine has not cloned is this machine's, not the store's: store show and validate say it
      [[ "$u" == error* ]] || continue
      u="${u#error }"
      anfs_warn "store ${P_NAME[$i]}: ${u%% *}: ${u#* } (dsm validate)"
    done
  done
  return 0
}

# The index of project <name> into REPLY; 1 when there is none (or its file is not right)
_project_index() {
  local i
  REPLY=""
  _stores_load
  for i in "${!P_NAME[@]}"; do
    if [[ "${P_NAME[$i]}" == "$1" && "${P_STATUS[$i]}" == ok ]]; then REPLY="$i"; return 0; fi
  done
  return 1
}

# A store by any of its names (its store id, its wsm repository id, its label: dsm store list's
# STORE) or by a space (the store it reads: its own, else the nearest up the tree), into REPLY
# (its index); 1 when neither
_store_named() {
  local i
  _stores_load
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    if [[ "${P_STORE[$i]}" == "$1" || "${P_SID[$i]}" == "$1" ]]; then REPLY="$i"; return 0; fi
  done
  _project_index "$1" && return 0
  _store_of_space "$1" && return 0
  # a space as every tool names one (a space id, a bare name from the directory), then a record id
  _dsm_scope
  if anfs_active_space --space "$1" --quiet && _store_of_space "$_ANFS_ACTIVE_SPACE"; then return 0; fi
  _store_of_id "$1" && return 0
  REPLY=""
  return 1
}

# The stores a reader in store <i> sees, nearest first (anfs-hw0r8, "Information flows
# vertically"): <i>, then the store above it (P_UP: its parent space's docs), up to the top; into
# CHAIN (indices). A store above that is not here (not cloned, its settings wrong) ends the walk
# there, and so does one seen already
declare -a CHAIN=()
_store_chain() {
  local i="$1" j up
  local -A seen=()
  CHAIN=()
  [[ -n "$i" ]] || return 0
  _stores_load
  while [[ -n "$i" && -z "${seen[$i]:-}" ]]; do
    seen[$i]=1
    CHAIN+=("$i")
    up="${P_UP[$i]:-}" i=""
    [[ -n "$up" ]] || break
    for j in "${!P_NAME[@]}"; do
      if [[ "${P_SID[$j]}" == "$up" && "${P_STATUS[$j]}" == ok ]]; then i="$j"; break; fi
    done
  done
}

# --- Where a path is ----------------------------------------------------------------------

# Locate <path>: L_PATH (absolute), L_DIR (the nearest existing directory at or above it), and,
# when that is in a git work tree, L_COMMON (canonical), L_TOP (the work tree), L_BRANCH (empty:
# detached) and L_DEFAULT (the repo's default branch). 1 when it is in no work tree.
_locate() {
  local p="$1" out head
  L_PATH="" L_DIR="" L_COMMON="" L_TOP="" L_BRANCH="" L_DEFAULT="" L_GITDIR=""
  [[ "$p" == /* ]] || p="$PWD/$p"
  # no trailing slash, no /./ (a person's typing); .. is left to the directory walk
  while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
  p="${p//\/.\//\/}"
  L_PATH="$p"
  L_DIR="$p"
  while [[ ! -d "$L_DIR" ]]; do
    L_DIR="${L_DIR%/*}"
    [[ -n "$L_DIR" ]] || L_DIR=/
  done
  out=$(git -C "$L_DIR" rev-parse --path-format=absolute --git-common-dir --git-dir --show-toplevel 2>/dev/null) || return 1
  { IFS= read -r L_COMMON; IFS= read -r L_GITDIR; IFS= read -r L_TOP; } <<< "$out"
  [[ -n "$L_TOP" ]] || return 1
  anfs_canon_reply "$L_COMMON"; L_COMMON="$REPLY"
  # HEAD, read: ref: refs/heads/<branch>, or a commit (detached); a reftable repo's says .invalid
  { IFS= read -r head < "$L_GITDIR/HEAD"; } 2>/dev/null || head=""
  if [[ -z "$head" || "$head" == "ref: refs/heads/.invalid" ]]; then
    head=$(git -C "$L_DIR" symbolic-ref -q HEAD 2>/dev/null) && head="ref: $head" || head=""
  fi
  case "$head" in
    "ref: refs/heads/"*) L_BRANCH="${head#ref: refs/heads/}" ;;
    *) L_BRANCH="" ;;
  esac
  _default_branch
}

# The default branch of the repo at L_COMMON into L_DEFAULT: origin/HEAD, else main, else master
# (else main). Files read, no git, but in a reftable repo
_default_branch() {
  local line packed=""
  L_DEFAULT=""
  if [[ -d "$L_COMMON/reftable" ]]; then
    line=$(git -C "$L_DIR" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null) && L_DEFAULT="${line#refs/remotes/origin/}"
    if [[ -z "$L_DEFAULT" ]]; then
      if git -C "$L_DIR" show-ref -q --verify refs/heads/main 2>/dev/null; then L_DEFAULT=main
      elif git -C "$L_DIR" show-ref -q --verify refs/heads/master 2>/dev/null; then L_DEFAULT=master
      fi
    fi
  else
    { IFS= read -r line < "$L_COMMON/refs/remotes/origin/HEAD"; } 2>/dev/null || line=""
    [[ "$line" != "ref: refs/remotes/origin/"* ]] || L_DEFAULT="${line#ref: refs/remotes/origin/}"
    if [[ -z "$L_DEFAULT" ]]; then
      [[ ! -f "$L_COMMON/packed-refs" ]] || packed=$'\n'$(< "$L_COMMON/packed-refs")$'\n'
      if [[ -f "$L_COMMON/refs/heads/main" || "$packed" == *" refs/heads/main"$'\n'* ]]; then L_DEFAULT=main
      elif [[ -f "$L_COMMON/refs/heads/master" || "$packed" == *" refs/heads/master"$'\n'* ]]; then L_DEFAULT=master
      fi
    fi
  fi
  [[ -n "$L_DEFAULT" ]] || L_DEFAULT=main
}

# The store whose repos (its tree, and beyond it) hold L_COMMON into REPLY (its index); 1 when none
_project_of_repo() {
  local i c
  local -a cs
  REPLY=""
  [[ -n "$L_COMMON" ]] || return 1
  _stores_load
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    IFS="$RS" read -ra cs <<< "${P_RCOMMON[$i]}"
    for c in "${cs[@]}"; do
      if [[ -n "$c" && "$c" == "$L_COMMON" ]]; then REPLY="$i"; return 0; fi
    done
  done
  return 1
}

# The project whose source holds <dir> (canonical), or whose source's repo is L_COMMON (a
# worktree of the docs), into REPLY; WHERE says how: source. Or whose source or a governed repo is
# directly in <dir> (a space's directory that holds the docs): WHERE=above. Or the store the space
# <dir> is in reads (scope.sh's anfs_space_at, of <logical dir> when given: a space with no docs
# or repos of its own reads its parent's, anfs-kkeka): WHERE=space, WHERE_SPACE the space. 1 when
# none. Usage: _project_of_dir <dir> [<logical dir>]
_project_of_dir() {
  local dir="$1" i r
  local -a rs
  REPLY="" WHERE="" WHERE_SPACE=""
  _stores_load
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    if [[ "$dir" == "${P_SCANON[$i]}" || "$dir" == "${P_SCANON[$i]}"/* ]] ||
       [[ -n "$L_COMMON" && "$L_COMMON" == "${P_SCOMMON[$i]}" ]]; then
      REPLY="$i" WHERE=source
      return 0
    fi
  done
  # never the home directory or /: every project would be "here"
  [[ "$dir" != / && "$dir" != "$HOME" && "$dir" != "$_ANFS_HOME_REAL" ]] || return 1
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    IFS="$RS" read -ra rs <<< "${P_RCANON[$i]}"
    for r in "${P_SCANON[$i]}" "${rs[@]}"; do
      if [[ -n "$r" && "${r%/*}" == "$dir" ]]; then REPLY="$i" WHERE=above; return 0; fi
    done
  done
  # the space the directory is in (scope.sh's anfs_space_at: a job's worktree its job's space,
  # the nearest space.yml, the logical path first) and the store it reads
  _dsm_scope
  anfs_space_at "${2:-$dir}" || return 1
  _store_of_space "$_ANFS_ACTIVE_SPACE" || return 1
  WHERE=space WHERE_SPACE="$_ANFS_ACTIVE_SPACE"
  return 0
}

# The project the command acts in, into REPLY (its index); 1 when none. The active space's
# (anfs-0zvi6): ANFS_SPACE's store, else the directory's (its repository's store: a governed repo
# or a worktree of one, a store's own tree; else the store the space it is in reads). A command's
# --space is _wsm_source's, asked before this. L_* are the current directory's (_locate) either way:
# a caller reads them (a worktree of the store reads its own files)
_project_here() {
  local here rc=0
  anfs_canon_reply "$PWD"; here="$REPLY"
  if [[ -n "${ANFS_SPACE:-}" ]]; then
    _dsm_scope
    _ANFS_SPACE_OPT="" anfs_active_space || rc=$?
    (( rc != 2 )) || anfs_fail_next "$EX_NOSTORE" "wsm ls" "$_ANFS_ACTIVE_WHY"
    if (( rc == 0 )); then
      _store_of_space "$_ANFS_ACTIVE_SPACE" || anfs_fail_next "$EX_NOSTORE" "dsm store list" "$_ANFS_ACTIVE_SPACE (from ANFS_SPACE) reads no document store"
      local i="$REPLY"
      _locate "$here" || true
      REPLY="$i" WHERE=space WHERE_SPACE="$_ANFS_ACTIVE_SPACE"
      return 0
    fi
  fi
  if _locate "$here" && _project_of_repo; then return 0; fi
  _project_of_dir "$here" "$PWD"
}

# --- Skips --------------------------------------------------------------------------------

# Now, as epoch seconds (_DSM_NOW: tests) into REPLY
_now() { REPLY="${_DSM_NOW:-$EPOCHSECONDS}"; }
# <epoch> as ISO 8601, UTC, into REPLY
_iso() { TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"; }

# wsm ls --json, once a process, into REPLY ("[]" when wsm is missing or fails): each space's
# parent, id, dir, file, sections (stores, notices, as written: wsm's, anfs-860hm) and sources, so
# dsm reads no space.yml itself; only those columns, so wsm reads none of the disk's state (each
# space's skills' links: most of its time, jersey anfs-6deiy)
_dsm_ls() {
  if [[ -z "${_DSM_LS+x}" ]]; then
    _DSM_LS='[]'
    if command -v wsm >/dev/null 2>&1; then
      _DSM_LS=$(wsm ls --json --columns space,id,dir,file,parent,sections,sources </dev/null 2>/dev/null) || _DSM_LS='[]'
    fi
    [[ -n "$_DSM_LS" ]] || _DSM_LS='[]'
  fi
  REPLY="$_DSM_LS"
}

# A temporary file of dsm's own, made by mktemp in its cache's tmp/ (mode 700), into REPLY: never
# a name another user of a shared /tmp can guess and make first (search's SQL is run by sqlite3's
# shell, .shell included). <name> starts its name
_dsm_tmp() {
  local d="$ANFS_DSM_CACHE_HOME/tmp"
  [[ -d "$d" ]] || mkdir -p -m 700 -- "$d" || anfs_fail 1 "cannot make $(anfs_display "$d")"
  REPLY=$(mktemp "$d/$1.XXXXXX") || anfs_fail 1 "no temporary file in $(anfs_display "$d")"
}

# A temporary directory of dsm's own (as _dsm_tmp), into REPLY
_dsm_tmpdir() {
  local d="$ANFS_DSM_CACHE_HOME/tmp"
  [[ -d "$d" ]] || mkdir -p -m 700 -- "$d" || anfs_fail 1 "cannot make $(anfs_display "$d")"
  REPLY=$(mktemp -d "$d/$1.XXXXXX") || anfs_fail 1 "no temporary directory in $(anfs_display "$d")"
}

# An actor's name is a YAML plain scalar: human:<id>, or a harness's name
_DSM_ACTOR_RE='^[A-Za-z0-9_][A-Za-z0-9_.:@/+-]*$'

# Who writes: the agent (ANFS_ACTOR's kind: core's anfs_actor_agent), else the person
# (human:<user>), into REPLY. An ANFS_ACTOR that is no actor (a comma, a space, a #: it would break
# the front matter it goes into) is refused
_dsm_actor() {
  if anfs_actor_agent; then
    [[ "$ANFS_ACTOR" =~ $_DSM_ACTOR_RE ]] ||
      anfs_fail 64 "ANFS_ACTOR=$ANFS_ACTOR: not an actor (<kind>[:<name>]: letters, digits and _.:@/+-)"
  else
    REPLY="human:${USER:-$(id -un)}"
  fi
}

# [--unlock <fn>] <message> <trailers> <path>...: commit the paths of the source (relative to it,
# or absolute in it) with <message> and <trailers> (lines: Dsm-Item: <id>; --trailer's after
# them; -m's message for <message>): git add, then git commit --only, the hooks run. Unless
# --no-commit. Not a git repository: said, nothing committed.
# Refused, the files left written, when the source cannot take a commit now (core's
# anfs_commit_blocked: a merge, rebase, cherry-pick or revert under way, no branch checked out, a
# path staged already). --unlock: what to run before failing (a lock to give back). REPLY: the
# commit's short hash, "" when none
_dsm_commit() {
  local unlock=: msg tr t
  if [[ "$1" == --unlock ]]; then unlock="$2"; shift 2; fi
  msg="$1" tr="$2"
  shift 2
  REPLY=""
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  if ! git -C "$FMT_SRC" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    anfs_warn "$(anfs_display "$FMT_SRC") is not a git repository: nothing committed"
    return 0
  fi
  if [[ -n "${CLI_OPT[trailer]:-}" ]]; then
    while IFS= read -r t; do [[ -z "$t" ]] || tr+="${tr:+$'\n'}$t"; done <<< "${CLI_OPT[trailer]}"
  fi
  [[ -z "${CLI_OPT[message]:-}" ]] || msg="${CLI_OPT[message]}"
  if anfs_commit_blocked "$FMT_SRC" "$@"; then
    $unlock
    anfs_fail 1 "$(anfs_display "$FMT_SRC") cannot take a commit now: $REPLY (the files are written, not committed)"
  fi
  git -C "$FMT_SRC" add -- "$@" || { $unlock; anfs_fail 1 "git add failed in $(anfs_display "$FMT_SRC")"; }
  git -C "$FMT_SRC" commit -q --only -m "$msg" ${tr:+-m "$tr"} -- "$@" >/dev/null ||
    { $unlock; anfs_fail 1 "git commit failed in $(anfs_display "$FMT_SRC"): the files are written, not committed"; }
  REPLY=$(git -C "$FMT_SRC" rev-parse --short HEAD)
}

# An event into the source's space (core's anfs_event_log --at): <type> <subject> [key=value...],
# never failing; none with --no-commit
_dsm_event() {
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  if ! declare -F anfs_event_log >/dev/null; then
    [[ -f "$_ANFS_LIB_DIR/events.sh" ]] || return 0
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/events.sh"
  fi
  anfs_event_log --at "$FMT_SRC" "$@"
}

# The front matter's generated: line for a record an agent writes, into REPLY ("" for the person's)
_dsm_generated() {
  REPLY=""
  anfs_actor_agent || return 0
  _dsm_actor
  local by="$REPLY"
  _now; _rp_iso_now "$REPLY"
  REPLY="generated: {by: $by, at: \"$REPLY\"}"
}

