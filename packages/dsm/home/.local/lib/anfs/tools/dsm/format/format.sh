#!/usr/bin/env bash
# Format 2: a docs store read as units and items (FORMAT.md beside the package's README, the one
# source of the rules). Sourced by dsm for list, show, units, new and validate, and by a tool above
# that reads the records in process (a report); never on a hot path (a guard's check).
#
#   _fmt_source [dir]     the source to read: FMT_SRC (canonical), FMT_PI (its project's index,
#                         "" when no project has it as its source)
#   _fmt_address <ref>    an address (<org>/<space>[/<child>...]/<type>/<name>): ADDR_*
#   _fmt_load             its units and items, into U_* and I_* (below)
#   _fmt_find <ref>       an item by id, an alias (falcon, machines/09), or a path; or a unit by its id
#   _fmt_progress         what git says of each item (FORMAT.md 7), into PG_*
#   _fmt_new_id           a fresh id
#   _fmt_unit_block <u>   the generated list of a unit's items
#   _fmt_lint             the findings, as LINT rows
#
# Needs dsm.sh's functions (_read_docs, _val, _stores_load, _locate, ...). The bash floor.

FMT_VERSION=5
# Ids (FORMAT.md 2.4): random characters of lowercase base36, DSM_ID_LEN of them, no prefix
FMT_ALPHABET=0123456789abcdefghijklmnopqrstuvwxyz
# (the grammar dsm.sh's: DSM_ID_PAT)
FMT_ID_RE="^$DSM_ID_PAT\$"
FMT_ID_PAT="$DSM_ID_PAT"

# --- The source -------------------------------------------------------------------------------

# The source to read into FMT_SRC: the store --store or --space names (_wsm_source: the
# ui, through anfs rpc, runs in $HOME); <dir> when given; else the current directory's project's
# source (the work tree of the docs the current directory is in, when that is a worktree of the
# source); else, given <ref>, the store its id's prefix names (anfs-0zvi6 Q9: an id finds its
# store from anywhere); else the current directory. FMT_PI: the project whose source it is ("" none)
# Usage: _fmt_source [dir] [ref]
# (a <ref> that is an address names its store whatever the current directory: _fmt_address)
_fmt_source() {
  local dir="${1:-}" ref="${2:-}" i
  FMT_PI="" FMT_SRC=""
  _stores_load
  if _wsm_source; then
    [[ -z "$dir" ]] || cli_usage_err "give a directory, or --store or --space, not both"
    FMT_SRC=$(cd -P "$REPLY" && pwd -P)
  elif [[ -z "$dir" && -n "$ref" ]] && _fmt_address "$ref"; then
    FMT_SRC="${P_SCANON[$ADDR_PI]}"
  elif [[ -n "$dir" ]]; then
    [[ -d "$dir" ]] || fail "$EX_NOSTORE" "$dir: no such directory"
    FMT_SRC=$(cd -P "$dir" && pwd -P)
  elif _project_here; then
    i="$REPLY"
    FMT_SRC="${P_SCANON[$i]}"
    # a worktree of the docs: its own files, not the main checkout's
    if [[ -n "$L_COMMON" && "$L_COMMON" == "${P_SCOMMON[$i]}" && -n "$L_TOP" ]]; then FMT_SRC="$L_TOP"; fi
    # a governed code repo: the project's source
  elif [[ -n "$ref" ]] && _store_of_id "$ref"; then
    FMT_SRC="${P_SCANON[$REPLY]}"
  else
    FMT_SRC=$(pwd -P)
  fi
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok ]] || continue
    if [[ "$FMT_SRC" == "${P_SCANON[$i]}" ]]; then FMT_PI="$i"; break; fi
    if _common_of "$FMT_SRC" && [[ "$REPLY" == "${P_SCOMMON[$i]}" ]]; then FMT_PI="$i"; break; fi
  done
}

# An address (FORMAT.md 2.4; thistle, anfs-mdzl4), what a person and the ui's URLs name a record
# by: <org>/<space>[/<child>...]/<type>/<name>, the space's id, then Quire's type (item or
# document, never the kind), then the record's name (unique in its store across types; its id is
# taken there too). Nothing stores one: it is resolved when used. Into ADDR_SPACE, ADDR_TYPE,
# ADDR_NAME and ADDR_PI (the index of the store the space reads: its own docs, else the nearest
# up the tree); 1 when <ref> is not of its shape or names no space here
_fmt_address() {
  local ref="$1" sp ty nm
  ADDR_SPACE="" ADDR_TYPE="" ADDR_NAME="" ADDR_PI=""
  [[ "$ref" == */*/* && "$ref" != /* && "$ref" != */ && "$ref" != *//* && "$ref" != *.md && "$ref" != *#* ]] || return 1
  nm="${ref##*/}" sp="${ref%/*}" ty="${sp##*/}" sp="${sp%/*}"
  [[ "$ty" == item || "$ty" == document ]] || return 1
  [[ "$nm" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || return 1
  _stores_load
  _store_of_space "$sp" || return 1
  ADDR_SPACE="$sp" ADDR_TYPE="$ty" ADDR_NAME="$nm" ADDR_PI="$REPLY"
}

# 0 when <dir>'s records/ holds a notice (records/<id>.yml; a record's questions, <id>.qa.yml,
# are not one)
_fmt_has_notices() {
  local f
  for f in "$1/$DSM_RECORDS_DIR"/*.yml; do [[ ! -f "$f" || "$f" == *.qa.yml ]] || return 0; done
  return 1
}

# 0 when the source is a register only (anfs-4ysxi): the store finder found it as one, or it has
# store.yml and notices (records/<id>.yml) and no record file (records/*.md)
_fmt_register_only() {
  if [[ -n "${FMT_PI:-}" ]]; then [[ "${P_STYPE[$FMT_PI]:-}" == register ]]; return; fi
  [[ -f "$FMT_SRC/$DSM_STORE_FILE" ]] && _fmt_has_notices "$FMT_SRC" &&
    ! compgen -G "$FMT_SRC/$DSM_RECORDS_DIR/*.md" >/dev/null
}

# 0 when the source is a docs store (its store.yml, the store's marker; else its records/) of the
# format dsm reads; else a failure
# naming the way on: a store that declares an earlier format is refused, its migration named (dsm
# migrate --to 3.1 alone reads it: _DSM_MIGRATING)
_fmt_require_v2() {
  if [[ ! -f "$FMT_SRC/$DSM_STORE_FILE" && ! -d "$FMT_SRC/$DSM_RECORDS_DIR" ]]; then
    # a store before format 4 (its settings in .anfs/): read only to migrate it
    [[ -f "$FMT_SRC/$DSM_OLD_FILE" ]] ||
      anfs_fail_next 1 "dsm store list" "$(anfs_display "$FMT_SRC") is not a document store (no $DSM_STORE_FILE, no $DSM_RECORDS_DIR/)"
  fi
  [[ -n "${_DSM_MIGRATING:-}" ]] || _fmt_require_3
}

# 0 when format <a> (major.minor, a minor none: 0) is <b> or later
_fmt_at_least() {
  local a="$1" b="$2" am an bm bn
  am="${a%%.*}" bm="${b%%.*}"
  if [[ "$a" == *.* ]]; then an="${a#*.}"; else an=0; fi
  if [[ "$b" == *.* ]]; then bn="${b#*.}"; else bn=0; fi
  an="${an%%.*}" bn="${bn%%.*}"
  [[ "$am$an$bm$bn" =~ ^[0-9]+$ ]] || return 1
  (( 10#$am > 10#$bm || (10#$am == 10#$bm && 10#$an >= 10#$bn) ))
}

# A store that declares a format before the one dsm reads refused (FORMAT.md 11): dsm reads only
# format 4, never an older one beside it; its next migration named (_fmt_next_migration); below 3,
# no dsm reads it (the move to 3 is gone, anfs-89xei: every store made it)
_fmt_require_3() {
  _doc_declared
  [[ -n "$FMT_DECLARED" ]] || return 0
  _fmt_at_least "$FMT_DECLARED" "$FMT_VERSION" && return 0
  _fmt_at_least "$FMT_DECLARED" 3 ||
    anfs_fail 1 "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: dsm reads format $FMT_VERSION, and no dsm since anfs-89xei moves a store below 3 (FORMAT.md 11)"
  _fmt_next_migration "$FMT_DECLARED"
  anfs_fail_next 1 "dsm migrate --to $REPLY $(anfs_display "$FMT_SRC")" \
    "$(anfs_display "$FMT_SRC") is format $FMT_DECLARED: dsm reads format $FMT_VERSION (FORMAT.md 11): migrate it first"
}

# The migration that moves a store of format <version> on, into REPLY: 3 to 3.1, 3.1 to 3.2,
# 3.2 to 4, 4 to 5 (FORMAT.md 11)
_fmt_next_migration() {
  case "$1" in
    3|3.0) REPLY=3.1 ;;
    3.1) REPLY=3.2 ;;
    4|4.*) REPLY=5 ;;
    *) REPLY=4 ;;
  esac
}

# --- Units and items --------------------------------------------------------------------------

# Every unit and item of the source (records/, each by its front matter: records.sh's _rec_files), from their
# front matter, the fields their kinds' roles: and alias: name (dsm names none of them):
#   UNITS (ids, by name), U_FILE[id] U_DOC[id] (the document's index) U_OBJ[id]
#   U_TAGS[id] (space-separated: its areas are its area/ tags) U_NAME[id] (its name:; a unit named
#   before units had ids has none, its id its name) U_BYNAME[name]=id
#   ITEMS (ids, by file), I_FILE[id] (relative to the source) I_DOC[id] I_TITLE I_KIND I_STATE
#   (role state) I_UNIT (role unit) I_NAME (its alias: one word) I_CREATED
#   I_PRIORITY I_TAGS I_REPOS (space-separated)
#   ALIAS[name]=id (the item a name finds: the one item that has it, never reused); I_DUP: "<file> <id>" of files whose id another file has
#   FMT_MAIN_ITEMS FMT_MAIN_UNITS: the main files read (relative), FMT_NODOC: those with no front
#   matter, FMT_OPEN: those whose front matter never closes
# A file's id is its front matter's, else its name's.
_fmt_load() {
  local f base stem
  local -a files=()
  _fmt_load_reset
  _rec_types
  _rec_files "$REC_UTYPE"
  for f in "${REC_LIST[@]}"; do files+=("$FMT_SRC/$f") FMT_MAIN_UNITS+=("$f") _FMT_ISUNIT[$f]=1; done
  _rec_files "$REC_ITYPE"
  for f in "${REC_LIST[@]}"; do files+=("$FMT_SRC/$f") FMT_MAIN_ITEMS+=("$f"); done
  [[ ${#files[@]} -gt 0 ]] || return 0
  _fmt_load_read "${files[@]}"
}

# _fmt_load's globals, empty
_fmt_load_reset() {
  UNITS=() ITEMS=() I_DUP=() FMT_MAIN_ITEMS=() FMT_MAIN_UNITS=() FMT_NODOC=() FMT_OPEN=()
  declare -gA _FMT_ISUNIT=()
  FMT_UBLOCKS_DONE=""
  declare -gA U_FILE=() U_DOC=() U_OBJ=() U_TAGS=() U_NAME=() U_BYNAME=()
  declare -gA I_FILE=() I_DOC=() I_TITLE=() I_KIND=() I_STATE=() I_UNIT=() I_NAME=() I_CREATED=() ALIAS=()
  declare -gA I_PRIORITY=() I_TAGS=() I_REPOS=()
  DOC_FILES=() DOC_KEYS=() OPEN_FILES=() DOC_VAL=() DOC_KIND=()
}

# The front matter of <file>... (absolute: units' then items') into U_* and I_* (_fmt_load's)
# (_val written out: a call of it for each field of thousands of items is seconds)
_fmt_load_read() {
  local f base stem i rel id v fst fun fal
  _rec_role state; fst="$REPLY"
  _rec_role unit; fun="$REPLY"
  _rec_alias_field; fal="$REPLY"
  # the units' names' field (their kind's alias:'s first)
  local ual="${REC_AFIELDS[${REC_UTYPE:-}]:-}"; ual="${ual%% *}"
  _read_docs "$@"
  local -A isdoc=()
  for f in "${OPEN_FILES[@]}"; do FMT_OPEN+=("${f#"$FMT_SRC"/}"); isdoc["${f#"$FMT_SRC"/}"]=open; done
  for i in "${!DOC_FILES[@]}"; do
    rel="${DOC_FILES[$i]#"$FMT_SRC"/}"
    isdoc[$rel]=doc
    base="${rel##*/}" stem="${base%.md}"
    REPLY="${DOC_VAL["$i${US}id"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; id="$REPLY"
    if [[ -n "${_FMT_ISUNIT[$rel]:-}" ]]; then
      [[ -n "$id" ]] || id="$stem"
      [[ -z "${U_FILE[$id]:-}" ]] || continue
      UNITS+=("$id") U_FILE[$id]="$rel" U_DOC[$id]="$i"
      REPLY="${DOC_VAL["$i${US}objective"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; U_OBJ[$id]="${REPLY//$'\n'/ }"
      v="${DOC_VAL["$i$US"tags]:-}"; U_TAGS[$id]="${v//$RS/ }"
      v=""; [[ -z "$ual" ]] || v="${DOC_VAL["$i$US$ual"]:-}"; U_NAME[$id]="${v//$RS/ }"
      [[ -z "${U_NAME[$id]}" || -n "${U_BYNAME[${U_NAME[$id]}]:-}" ]] || U_BYNAME[${U_NAME[$id]}]="$id"
    else
      if [[ -z "$id" ]]; then [[ "$stem" =~ ^($FMT_ID_PAT)(-|$) ]] && id="${BASH_REMATCH[1]}" || id="$stem"; fi
      if [[ -n "${I_FILE[$id]:-}" ]]; then I_DUP+=("$rel $id"); continue; fi
      ITEMS+=("$id") I_FILE[$id]="$rel" I_DOC[$id]="$i"
      REPLY="${DOC_VAL["$i${US}title"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; I_TITLE[$id]="${REPLY//$'\n'/ }"
      REPLY="${DOC_VAL["$i${US}kind"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; I_KIND[$id]="$REPLY"
      REPLY=""; [[ -z "$fst" ]] || REPLY="${DOC_VAL["$i$US$fst"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; I_STATE[$id]="$REPLY"
      REPLY=""; [[ -z "$fun" ]] || REPLY="${DOC_VAL["$i$US$fun"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; I_UNIT[$id]="$REPLY"
      REPLY="${DOC_VAL["$i${US}created_at"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; I_CREATED[$id]="$REPLY"
      REPLY="${DOC_VAL["$i${US}priority"]:-}"; REPLY="${REPLY//$RS/, }"; REPLY="${REPLY//$GS/$'\n'}"; I_PRIORITY[$id]="$REPLY"
      v="${DOC_VAL["$i$US"tags]:-}"; I_TAGS[$id]="${v//$RS/ }"
      v="${DOC_VAL["$i$US"repo_names]:-}"; I_REPOS[$id]="${v//$RS/ }"
      v=""; [[ -z "$fal" ]] || v="${DOC_VAL["$i$US$fal"]:-}"; I_NAME[$id]="${v//$RS/ }"
      [[ -z "${I_NAME[$id]}" ]] || _fmt_alias_claim "${I_NAME[$id]}" "$id"
    fi
  done
  for rel in "${FMT_MAIN_UNITS[@]}" "${FMT_MAIN_ITEMS[@]}"; do
    [[ -n "${isdoc[$rel]:-}" ]] || FMT_NODOC+=("$rel")
  done
}

# Alias <name> of item <id> into ALIAS (FORMAT.md 2.4: a name is one item's, open or closed, never
# reused): the first file read that has it (two that do are [lint: name]'s error)
_fmt_alias_claim() {
  [[ -n "${ALIAS[$1]:-}" ]] || ALIAS[$1]="$2"
}

# The meaning of the store's items, its kind's tool's (anfs-akuyt): the store engine keeps their
# bytes and reads no Quire, so it asks the tool of its record type of id: prefix (the kinds
# register's ANFS_KIND_TOOL) the command its declaration names (type:, wim's `item-type show
# --json`: padlock Q1 b, the route core's git hook runner takes), once per store version (cached
# beside the index). FMT_CAT[<state>]: its category (open, active, done, dropped); FMT_CAT_JSON the
# same as a JSON object; FMT_TYPED: true when a tool answered, else the store has no meaning here
# and the rules that need one are not run. _DSM_ITEM_TYPE (tests): a file of the answer instead
# (empty: none)
_fmt_meaning() {
  [[ -z "${_FMT_MEANING_DONE:-}" ]] || return 0
  _FMT_MEANING_DONE=1
  declare -gA FMT_CAT=()
  FMT_TYPED=false FMT_CAT_JSON='{}'
  local json="" st cat
  if [[ -n "${_DSM_ITEM_TYPE+x}" ]]; then
    [[ -z "$_DSM_ITEM_TYPE" || ! -f "$_DSM_ITEM_TYPE" ]] || json=$(< "$_DSM_ITEM_TYPE")
  else
    _fmt_ask ANFS_KIND_TYPE type; json="$REPLY"
    # no kind's tool says it: the item schema, as the store applies it (dsm's own: its engine)
    if [[ -z "$json" ]] && declare -F dsm_schema_load >/dev/null && dsm_schema_load item "$FMT_SRC" 2>/dev/null; then
      local -a _fm_st=()
      for st in ${DS_STATES[item]:-}; do _fm_st+=("$st" "${DS_CATEGORY[item$_DS_US$st]:-}"); done
      (( ${#_fm_st[@]} )) && json=$(printf '%s\t%s\n' "${_fm_st[@]}" | jq -R -s -c '{states: [split("\n")[] | select(. != "") | split("\t") | {name: .[0], category: .[1]}]}')
    fi
  fi
  [[ -n "$json" ]] || return 0
  while IFS=$'\t' read -r st cat; do
    [[ -n "$st" ]] || continue
    FMT_CAT[$st]="$cat" FMT_TYPED=true
  done < <(jq -r '(.result // .) | .states[]? | [.name, .category] | @tsv' <<< "$json" 2>/dev/null)
  $FMT_TYPED || return 0
  FMT_CAT_JSON=$(jq -c '(.result // .) | [.states[] | {(.name): .category}] | add // {}' <<< "$json")
}

# What a kind's tool answers to the command its declaration names, into REPLY ("" none: no type
# of the store declares one, its tool is not here, or it failed): <decl> the register's array of
# them (ANFS_KIND_TYPE, ANFS_KIND_ROWS, ANFS_KIND_DECISIONS, ANFS_KIND_LIST), the first of the store's types (_rec_types) with one; run
# in the source, once per store version, cached beside the index as <name>.json under the store's
# version and the command (it moves with the store: its quire.yml, its catalogs)
_fmt_ask() {
  local -n _fa_decl="$1"
  local name="$2" t tool="" cmd="" cache="" key="" st json=""
  REPLY=""
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    [[ -n "${_fa_decl[$t]:-}" ]] || continue
    tool="${ANFS_KIND_TOOL[$t]:-}" cmd="${_fa_decl[$t]}"
    break
  done
  [[ -n "$tool" && "$tool" != - ]] || return 0
  # dsm's own kinds (its engine's: the items, the units): this dsm, as it runs
  local -a run=("$tool")
  if [[ "$tool" == dsm && -n "${_DSM_SELF:-}" ]]; then run=("$_DSM_SELF")
  else command -v "$tool" >/dev/null 2>&1 || return 0
  fi
  declare -F _idx_usable >/dev/null || _index_lib
  if _idx_usable 2>/dev/null && _idx_refresh 2>/dev/null && _idx_version 2>/dev/null; then
    cache="${IDX_DB%.sqlite3}.$name.json" key="$REPLY $tool $cmd"
    if [[ -f "$cache" ]] && { IFS= read -r st; [[ "$st" == "$key" ]]; } < "$cache"; then
      REPLY=$(tail -n +2 "$cache")
      return 0
    fi
  fi
  # shellcheck disable=SC2086 # the declared command's words
  json=$(cd "$FMT_SRC" && ANFS_JSON= "${run[@]}" $cmd </dev/null 2>/dev/null) || json=""
  if [[ -n "$json" && -n "$cache" ]]; then
    { printf '%s\n%s\n' "$key" "$json" > "$cache.$$" && mv -f "$cache.$$" "$cache"; } 2>/dev/null || rm -f "$cache.$$"
  fi
  REPLY="$json"
}

# The states of the done and dropped categories (the closed ones), space-separated, into REPLY
_fmt_closed_states() {
  local st
  REPLY=""
  _fmt_meaning
  for st in "${!FMT_CAT[@]}"; do [[ "${FMT_CAT[$st]}" != done && "${FMT_CAT[$st]}" != dropped ]] || REPLY+="${REPLY:+ }$st"; done
}

# Whether item <id> is active: its state's category open or active (1 when the store has no
# meaning here: _fmt_meaning)
_fmt_active() {
  _fmt_meaning
  [[ "${FMT_CAT[${I_STATE[$1]:-}]:-}" == open || "${FMT_CAT[${I_STATE[$1]:-}]:-}" == active ]]
}

# The item or unit <ref> names, into REPLY (the id) and FOUND (item or unit); 1 when none. A ref
# is an id, an alias (falcon: the one item that has it), a unit's id, a catalog's row
# (<unit>#<slug>: its item, or FOUND row and REPLY the row's slug), or a path to an item's file
# (or to an attachment of it)
_fmt_find() {
  local ref="$1" base id
  FOUND="" REPLY=""
  if [[ -n "${I_FILE[$ref]:-}" ]]; then REPLY="$ref" FOUND=item; return 0; fi
  if [[ -n "${ALIAS[$ref]:-}" ]]; then REPLY="${ALIAS[$ref]}" FOUND=item; return 0; fi
  if [[ -n "${U_FILE[$ref]:-}" ]]; then REPLY="$ref" FOUND=unit; return 0; fi
  if [[ -n "${U_BYNAME[$ref]:-}" ]]; then REPLY="${U_BYNAME[$ref]}" FOUND=unit; return 0; fi
  # a catalog's row, <unit>#<slug> (as its tool gives the rows: _fmt_rows): its item when it
  # names one, else the row (FOUND row, REPLY its slug)
  if [[ "$ref" == *#* && "$ref" != */* ]]; then
    _fmt_rows
    [[ -n "${ROW_ITEM[$ref]+x}" ]] || return 1
    local it="${ROW_ITEM[$ref]}"
    if [[ -n "$it" && -n "${I_FILE[$it]:-}" ]]; then REPLY="$it" FOUND=item; return 0; fi
    REPLY="$ref" FOUND=row
    return 0
  fi
  base="${ref##*/}"
  if [[ "$base" =~ ^($FMT_ID_PAT)([-.]|$) ]]; then
    id="${BASH_REMATCH[1]}"
    if [[ -n "${I_FILE[$id]:-}" ]]; then REPLY="$id" FOUND=item; return 0; fi
  fi
  base="${base%.md}"
  # a unit's file: records/<id>-<slug>.md, or records/<name>.md (one named before units had ids)
  if [[ "$ref" == */"$DSM_RECORDS_DIR"/* || "$ref" == "$DSM_RECORDS_DIR"/* ]]; then
    if [[ "$base" =~ ^($FMT_ID_PAT)(-|$) && -n "${U_FILE[${BASH_REMATCH[1]}]:-}" ]]; then REPLY="${BASH_REMATCH[1]}" FOUND=unit; return 0; fi
    if [[ -n "${U_FILE[$base]:-}" ]]; then REPLY="$base" FOUND=unit; return 0; fi
  fi
  return 1
}

# --- Progress, from git (FORMAT.md 7) ---------------------------------------------------------

# dsm git history list [ITEM[,ITEM...]] [--since T] [--until T] [--trailer KEY[=VALUE]]...: the
# commits of the store's repos (its space's tree, its sources: the repos whose commits count for
# its items) and of the store itself, on each one's default branch, no merges, made in [since,
# until): REPOSITORY COMMIT DATE ITEMS SUBJECT, newest first (core's git group, lib/anfs/git.sh:
# dsm's own, cli_git_history_list). ITEMS: the items its Dsm-Item: trailers name, as progress
# reads them (an id; a catalog's row as its item; the store's map of its commits from before
# dsm); none: no trailer. A time is git's (2026-12-01, "2 weeks ago", @<epoch>). ITEM: one or
# more, comma-separated, git reading only the trailered commits then (and the store's mapped
# ones). --trailer KEY[=VALUE]: only the commits with such a trailer (the key in any case), each
# one given, the index saying which (commit_trailers; without it, the messages read here). The
# window (and --trailer) is kept by trailers.awk before the loop reads a record (a repo's whole
# history is thousands); a trailer is read in any trailer paragraph, not only git's last
# (trailers.awk)
_fmt_git_history() {
  local since="${CLI_OPT[since]:-}" until="${CLI_OPT[until]:-}" want="${1:-}" lo=0 hi=99999999999 r label def
  local tw="${CLI_OPT[trailer]:-}" tk tv tsql="" useidx=false t tws=""
  local sha short ct an subj ids files rec id items isstore w hit
  local -a repos=() idl=() only=() tsel=()
  [[ -z "${CLI_OPT[rev]:-}" ]] || cli_usage_err "--rev: dsm reads each repo's default branch (--since and --until narrow it)"
  _fmt_source "${CLI_OPT[source]:-}"
  _fmt_require_v2
  [[ -n "$FMT_PI" ]] || anfs_fail_next "$EX_NOSTORE" "dsm store list" "$(anfs_display "$FMT_SRC"): no store dsm finds: it has no repos"
  [[ -z "$since" ]] || { _fmt_git_time "$since" since; lo="$REPLY"; }
  [[ -z "$until" ]] || { _fmt_git_time "$until" until; hi="$REPLY"; }
  _fmt_load
  if [[ -n "$want" ]]; then
    local ws=""
    for w in ${want//,/ }; do
      _fmt_find "$w" && [[ "$FOUND" == item ]] || anfs_fail_next 1 "dsm list" "$w: no such item"
      ws+="${ws:+ }$REPLY"
    done
    want="$ws"
  fi
  if [[ -n "$tw" ]]; then
    while IFS= read -r t; do
      [[ -n "$t" ]] || continue
      tk="${t%%=*}"
      [[ "$tk" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]] || cli_usage_err "--trailer $t: KEY or KEY=VALUE, the key letters, digits and -"
      tws+="${tws:+$GS}$t"
    done <<< "$tw"
    if _index_lib && _idx_usable && _idx_refresh 2>/dev/null; then useidx=true; fi
  fi
  IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
  local seen=""
  {
    for r in "$FMT_SRC" "${repos[@]}"; do
      [[ -n "$r" && -d "$r" ]] || continue
      _locate "$r" || continue
      [[ " $seen " != *" $L_COMMON "* ]] || continue
      seen+=" $L_COMMON"
      isstore=false label="${r##*/}"
      [[ "$r" != "$FMT_SRC" ]] || { isstore=true; label="${P_SID[$FMT_PI]##*/}"; }
      def="$L_DEFAULT"
      git -C "$r" show-ref -q --verify "refs/heads/$def" 2>/dev/null || def=HEAD
      [[ "$isstore" != true ]] || _fmt_map_load
      # --item: only what has a trailer (a mapped commit of the store may have none)
      only=()
      [[ -z "$want" ]] || [[ "$isstore" == true && ${FMT_MAP_N:-0} -gt 0 ]] || only=(--regexp-ignore-case "--grep=^$DSM_TRAILER:")
      # --trailer: the index's commits of this repo with each, or the messages read for them
      tsel=() tsql=""
      if [[ -n "$tws" ]] && $useidx; then
        while IFS= read -r t; do
          [[ -n "$t" ]] || continue
          tk="${t%%=*}" tv=""
          [[ "$t" != *=* ]] || tv="${t#*=}"
          [[ -z "$tsql" ]] || tsql+=" INTERSECT "
          _idx_q "$r"; tsql+="SELECT commit_sha FROM commit_trailers WHERE repo_path = $REPLY"
          _idx_q "$tk"; tsql+=" AND key = $REPLY COLLATE NOCASE"
          [[ "$t" != *=* ]] || { _idx_q "$tv"; tsql+=" AND value = $REPLY"; }
        done <<< "$tw"
      elif [[ -n "$tws" ]]; then
        tsel=(-v want="$tws")
      fi
      # each commit: a record (RS) of its fields (US), its files after them
      while IFS= read -r -d "$RS" rec; do
        rec="${rec#$'\n'}"
        [[ -n "$rec" ]] || continue
        IFS="$US" read -r sha short ct an subj ids files <<< "${rec//$'\n'/$GS}" || true
        [[ "$ct" =~ ^[0-9]+$ ]] && (( ct >= lo && ct < hi )) || continue
        items=""
        ids="${ids//$GS/ }"
        if [[ "$isstore" == true && -n "${FMT_MAP[$sha]:-}" ]]; then ids+=" ${FMT_MAP[$sha]//$RS/ }"; fi
        for id in ${ids//,/ }; do
          _fmt_trailer_key "$id" || continue
          _fmt_in "$REPLY" "$items" || items+="${items:+ }$REPLY"
        done
        if [[ -n "$want" ]]; then
          hit=false
          for w in $want; do ! _fmt_in "$w" "$items" || { hit=true; break; }; done
          $hit || continue
        fi
        while [[ "$files" == "$GS"* ]]; do files="${files#"$GS"}"; done
        while [[ "$files" == *"$GS" ]]; do files="${files%"$GS"}"; done
        printf -v REPLY '%(%Y-%m-%dT%H:%M)T' "$ct"
        anfs_row "$label" "$short" "$REPLY" "$items" "$subj" "$sha" "$ct" "$an" "$isstore" "${files//$GS/ }"
      done < <(git -C "$r" log "$def" --no-merges --no-color "${only[@]}" \
        --format="%x1e%H%x1f%h%x1f%ct%x1f%an%x1f%s%x1f%B%x1f" --name-only 2>/dev/null |
        _fmt_commits_keep -v mode=commits -v lo="$lo" -v hi="$hi" "${tsel[@]}"; printf '%s' "$RS")
    done
  } | anfs_table
}

# dsm git history list's records kept (trailers.awk's mode commits, <args>), and with tsql (the
# index's query of the shas with --trailer's trailers) only those it names
_fmt_commits_keep() {
  if [[ -n "$tsql" ]]; then _dsm_trailers "$@" -v shas=<(_idx_sql "$tsql;" 2>/dev/null)
  else _dsm_trailers "$@"
  fi
}

# dsm's part of core's git group (lib/anfs/git.sh) beside its history list (_fmt_git_history).
# The repository (cli_git_repo): the store's, as dsm list finds it (DIR is --source, --store's
# or --space's, else the current directory's); history show's commit: the store's, else the
# first of its repos that has it (its items' commits are in its space's code too)
_fmt_git_repo() {
  local sub="${1:-}" commit="${2:-}" top r c
  local -a repos=()
  _fmt_source "${CLI_OPT[source]:-}"
  [[ -n "$FMT_PI" ]] || anfs_fail_next "$EX_NOSTORE" "dsm store list" "$(anfs_display "$FMT_SRC"): no store dsm finds"
  top=$(git -C "$FMT_SRC" rev-parse --show-toplevel 2>/dev/null) ||
    anfs_fail_next 1 "dsm store show" "$(anfs_display "$FMT_SRC"): the store is in no git repository"
  top=$(cd -P "$top" && pwd -P)
  ANFS_GIT_DIR="$top" ANFS_GIT_LABEL="${P_SID[$FMT_PI]}" _ANFS_GIT_PREFIX=""
  [[ "$FMT_SRC" == "$top" ]] || _ANFS_GIT_PREFIX="${FMT_SRC#"$top"/}/"
  [[ "$sub" == history_show && -n "$commit" ]] || return 0
  git -C "$top" rev-parse -q --verify "$commit^{commit}" >/dev/null 2>&1 && return 0
  IFS="$RS" read -ra repos <<< "${P_RCANON[$FMT_PI]}"
  for r in "${repos[@]}"; do
    [[ -n "$r" && -d "$r" ]] || continue
    git -C "$r" rev-parse -q --verify "$commit^{commit}" >/dev/null 2>&1 || continue
    c=$(git -C "$r" rev-parse --show-toplevel 2>/dev/null) || continue
    ANFS_GIT_DIR="$c" ANFS_GIT_LABEL="${r##*/}" _ANFS_GIT_PREFIX=".dsm-no-store/"  # not the store: no file of its is an item
    return 0
  done
  return 0
}

# history show's records besides its files': the items its Dsm-Item: trailers name, as dsm reads
# them (trailers.awk: any trailer paragraph), each <id> US named US <title> (the message on stdin)
_fmt_git_show_records() {
  local msg vals v id
  msg=$(cat)
  vals=$(printf 'x%sx%sx%s%s' "$US" "$US" "$US" "$msg" | _dsm_trailers -v mode=items) || return 0
  [[ -n "$vals" ]] || return 0
  vals="${vals#x"$US"x"$US"x"$US"}"
  _fmt_load
  local seen=""
  while IFS= read -r -d "$RS" v; do
    [[ -n "$v" ]] || continue
    _fmt_trailer_key "$v" || continue
    id="$REPLY"
    _fmt_in "$id" "$seen" && continue
    seen+="${seen:+ }$id"
    printf '%s%snamed%s%s\n' "$id" "$US" "$US" "${I_TITLE[$id]:-no such item in ${P_SID[$FMT_PI]}}"
  done <<< "$vals$RS"
}

# dsm git check commit-msg <file>: in a repo a docs store counts (its source, or one of its repos:
# dsm store list), a message with a Dsm-Item: trailer in a paragraph before its last is refused
# (dsm reads it, trailers.awk; git and what reads git's trailer block do not): the trailers go in
# one block at the end, git commit --trailer. One with no Dsm-Item: at all is warned, the commit
# made. Each is a row of the validate group's (anfs_finding: trailer.block fail, trailer.none
# warn), which core's git check prints. A merge's, a fixup!/squash!/amend! commit's, an empty message, a repo no store counts and
# anything it cannot read: nothing, 0 (the hook runner calls it, anfs-0iq1y; anfs-860hm)
_fmt_git_check_commit_msg() {
  local msg="${1:-}" text final="" other=0 w n here i c store=""
  local -a cs=()
  [[ -n "$msg" && -r "$msg" ]] || return 0
  text=$(git stripspace --strip-comments < "$msg" 2>/dev/null) || return 0
  [[ -n "$text" ]] || return 0
  case "$text" in "Merge "* | "fixup! "* | "squash! "* | "amend! "*) return 0 ;; esac
  while read -r w n; do
    case "$w" in final) final="$n" ;; other) other="$n" ;; esac
  done < <(printf '%s\n' "$text" | _dsm_trailers -v mode=check 2>/dev/null)
  [[ -n "$final" ]] || return 0
  # trailers where git reads them, none elsewhere: nothing to say, wherever this is
  (( other > 0 || final == 0 )) || return 0
  _common_of . || return 0
  here="$REPLY"
  _stores_load
  for i in "${!P_NAME[@]}"; do
    [[ "${P_STATUS[$i]}" == ok && "${P_STYPE[$i]:-docs}" != register ]] || continue
    if [[ "${P_SCOMMON[$i]}" == "$here" ]]; then store="${P_NAME[$i]}"; break; fi
    IFS="$RS" read -ra cs <<< "${P_RCOMMON[$i]}"
    for c in "${cs[@]}"; do
      [[ "$c" != "$here" ]] || { store="${P_NAME[$i]}"; break 2; }
    done
  done
  [[ -n "$store" ]] || return 0
  if (( other > 0 )); then
    anfs_finding "commit message" trailer.block fail "a Dsm-Item: trailer above its last paragraph, which git does not read (a repo the store $store counts): put the trailers in one block at the end, git commit --trailer; the message is kept in $msg" \
      fix="git commit -e -F $msg"
    return 1
  fi
  anfs_finding "commit message" trailer.none warn "names no item: no Dsm-Item: trailer (a repo the store $store counts); add one line per item it serves, the release gate looks for them" \
    fix="git commit --amend --no-edit --trailer 'Dsm-Item: <id>'"
  return 0
}

# <time> as git reads it (git rev-parse --since), as epoch seconds into REPLY; <what> names it in
# the error
_fmt_git_time() {
  local out
  if [[ "$1" =~ ^@?([0-9]+)$ ]]; then REPLY="${BASH_REMATCH[1]}"; return 0; fi
  out=$(git rev-parse --since="$1" 2>/dev/null) || out=""
  [[ "$out" =~ ^--max-age=([0-9]+)$ ]] || cli_usage_err "--$2 $1: no time git reads (2026-12-01, \"2 weeks ago\", @<epoch>)"
  REPLY="${BASH_REMATCH[1]}"
}

# The store's map of the commits from before dsm (DSM_MAP_FILE, written by dsm migrate: <sha> TAB
# <ref> a line), into FMT_MAP[<sha>] (its refs, RS-joined), once; FMT_MAP_N how many commits
_fmt_map_load() {
  local sha ref
  [[ -z "${FMT_MAP_DONE:-}" ]] || return 0
  FMT_MAP_DONE=1
  declare -gA FMT_MAP=()
  FMT_MAP_N=0
  [[ -f "$FMT_SRC/$DSM_MAP_FILE" ]] || return 0
  while IFS=$'\t' read -r sha ref; do
    [[ -n "$sha" && "$sha" != "#"* && -n "$ref" ]] || continue
    [[ -n "${FMT_MAP[$sha]:-}" ]] || FMT_MAP_N=$(( FMT_MAP_N + 1 ))
    FMT_MAP[$sha]+="${FMT_MAP[$sha]:+$RS}$ref"
  done < "$FMT_SRC/$DSM_MAP_FILE"
}

# --- New ids ----------------------------------------------------------------------------------

# The source's id prefix into FMT_PREFIX: its .anfs/store.yml's prefix:, else the prefix every item
# has (when they agree), else the project's name, else the source directory's, made a prefix
# (lowercase letters and digits, a letter first, at most 12)
_fmt_prefix() {
  local p="" id
  local -A seen=()
  [[ -z "${FMT_PREFIX:-}" ]] || return 0
  # the store's settings' (checked when it was found: a bad one skips the store)
  [[ -z "$FMT_PI" ]] || p="${P_PREFIX[$FMT_PI]}"
  if [[ -z "$p" ]]; then
    for id in "${ITEMS[@]}"; do seen[${id%-*}]=1; done
    [[ ${#seen[@]} -ne 1 ]] || p="${!seen[*]}"
  fi
  if [[ -z "$p" ]]; then
    if [[ -n "$FMT_PI" ]]; then p="${P_NAME[$FMT_PI]}"; else p="${FMT_SRC##*/}"; fi
    p="${p,,}" p="${p//[^a-z0-9]/}"
    while [[ -n "$p" && ! "$p" =~ ^[a-z] ]]; do p="${p:1}"; done
    p="${p:0:12}"
    [[ -n "$p" ]] || p=ch
  fi
  FMT_PREFIX="$p"
}

# <names...> as a YAML flow list into REPLY ([falcon, machines/09]; a name with a # quoted)
_fmt_alias_flow() {
  local a out=""
  for a in "$@"; do
    if [[ "$a" =~ ^[A-Za-z0-9_][A-Za-z0-9_./@+-]*$ ]]; then out+="${out:+, }$a"; else out+="${out:+, }\"$a\""; fi
  done
  REPLY="[$out]"
}

# A name of an item's alias: list: no space, quote, bracket, brace or comma (# is a catalog row's)
FMT_ALIAS_RE='^[^][:space:]"'"'"'{},]+$'

# The alias of <names...> said for an item (its first plain word, a-z only: falcon) into REPLY;
# 1 and "" when none is
_fmt_alias_word() {
  local n
  REPLY=""
  for n in "$@"; do [[ ! "$n" =~ ^[a-z]+$ ]] || { REPLY="$n"; return 0; }; done
  return 1
}

# DSM_ID_LEN random characters of FMT_ALPHABET into REPLY, drawn again until they hold a digit
# and a letter (thistle Q1, anfs-mdzl4): an id written bare in prose is then never a word, and
# dsm's prose recognition finds every one
_fmt_draw_id() {
  local n c
  while :; do
    REPLY=""
    for (( n = 0; n < DSM_ID_LEN; n++ )); do c=$(( SRANDOM % 36 )); REPLY+="${FMT_ALPHABET:$c:1}"; done
    [[ "$REPLY" != *[0-9]* || "$REPLY" != *[a-z]* ]] || return 0
  done
}

# A fresh id into REPLY (FORMAT.md 2.4; thistle, anfs-mdzl4): DSM_ID_LEN random characters of
# FMT_ALPHABET, no prefix (it names nothing: not the store, the kind or an order), none an item's
# (loaded, or a file in its directory starting with it), a notice's (notices/<id>.*: a store can
# be a docs store and the register both) nor an old name in MIGRATION.md. _DSM_ID_TRY (tests):
# the ids to try first, space-separated
_fmt_new_id() {
  local id tries=0
  local -a tried=()
  _rec_types
  read -ra tried <<< "${_DSM_ID_TRY:-}"
  while :; do
    if (( tries < ${#tried[@]} )); then id="${tried[$tries]}"
    else
      _fmt_draw_id; id="$REPLY"
    fi
    if ! { declare -p I_FILE &>/dev/null && [[ -n "${I_FILE[$id]:-}" ]]; } && ! compgen -G "$FMT_SRC/$DSM_RECORDS_DIR/$id[-.]*" >/dev/null &&
       ! { [[ -f "$FMT_SRC/MIGRATION.md" ]] && grep -q -- "$id" "$FMT_SRC/MIGRATION.md"; }; then
      REPLY="$id"; return 0
    fi
    tries=$(( tries + 1 ))
    (( tries < 100 + ${#tried[@]} )) || anfs_fail 1 "no free id after 100 tries"
  done
}

# <title> as a slug into REPLY: lowercase words of a-z and 0-9 joined by -, at most 40 characters
_fmt_slug() {
  local s="${1,,}"
  s=$(LC_ALL=C sed -E 's/`[^`]*`//g; s/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' <<< "$s")
  if (( ${#s} > 40 )); then s="${s:0:41}"; s="${s%-*}"; fi
  [[ -n "$s" ]] || s="${1,,}" s="${s//[^a-z0-9]/-}" s="${s:0:40}"
  s="${s%-}"; s="${s#-}"
  REPLY="${s:-item}"
}

# --- A unit's generated list ------------------------------------------------------------------

# --- Feature catalogs' rows (FORMAT.md 2.7) ------------------------------------------------------

# The store's catalog rows, asked of the kind that declares rows: (wim's units: wim feature list
# --json; anfs-1vgw0): the store engine parses no catalog. Once, and only when a ref is a row's:
# ROW_ITEM[<unit>#<slug>] the item its Item cell names ("" none). FMT_ROWS true when a tool
# answered (none: a row's ref counts under itself, no row known). _DSM_ROWS (tests): a file of the
# answer instead (empty: none)
_fmt_rows() {
  [[ -z "${_FMT_ROWS_DONE:-}" ]] || return 0
  _FMT_ROWS_DONE=1
  declare -gA ROW_ITEM=()
  FMT_ROWS=false
  local json="" s i
  if [[ -n "${_DSM_ROWS+x}" ]]; then
    [[ -z "$_DSM_ROWS" || ! -f "$_DSM_ROWS" ]] || json=$(< "$_DSM_ROWS")
  else
    _fmt_ask ANFS_KIND_ROWS rows; json="$REPLY"
  fi
  _fmt_json_list "$json"; json="$REPLY"
  [[ -n "$json" ]] || return 0
  FMT_ROWS=true
  while IFS=$'\t' read -r s i; do
    [[ -n "$s" ]] || continue
    [[ "$i" != - ]] || i=""
    ROW_ITEM[$s]="$i"
  done < <(jq -r '.[] | [.slug // "", .item_id // ""] | @tsv' <<< "$json" 2>/dev/null)
}

# The store's items as the items' tool lists them (list:, wim's list --json: anfs-l2a6f), once:
# LISTED (their ids, in its order), LIST_STATE[<id>] (its state as written). FMT_LISTED true when a
# tool answered; none: the store chooses no item by its state. _DSM_ITEMS (tests): a file of the
# answer instead (empty: none)
_fmt_listed() {
  [[ -z "${_FMT_LISTED_DONE:-}" ]] || return 0
  _FMT_LISTED_DONE=1
  declare -gA LIST_STATE=()
  LISTED=() FMT_LISTED=false
  local json="" id st
  if [[ -n "${_DSM_ITEMS+x}" ]]; then
    [[ -z "$_DSM_ITEMS" || ! -f "$_DSM_ITEMS" ]] || json=$(< "$_DSM_ITEMS")
  else
    _fmt_ask ANFS_KIND_LIST list; json="$REPLY"
  fi
  _fmt_json_list "$json"; json="$REPLY"
  [[ -n "$json" ]] || return 0
  FMT_LISTED=true
  while IFS=$'\t' read -r id st; do
    [[ -n "$id" ]] || continue
    LISTED+=("$id") LIST_STATE[$id]="$st"
  done < <(jq -r '.[] | [.id // "", .state // ""] | @tsv' <<< "$json" 2>/dev/null)
}

# A tool's answer as a JSON list, into REPLY: its result when it is an object, when that is a list
# ("" else)
_fmt_json_list() {
  REPLY=""
  [[ -n "$1" ]] || return 0
  REPLY=$(jq -c 'if type == "object" then .result else . end | select(type == "array")' <<< "$1" 2>/dev/null) || REPLY=""
}

# A trailer's value as the key progress is counted under, into REPLY; 1 when it is none: an item's
# id; a row's slug (<unit>#<slug>: its item when its row or an item's alias names one, else the
# slug; a slug no row has is none, when the rows are known: _fmt_rows)
_fmt_trailer_key() {
  local v="$1"
  REPLY=""
  if [[ "$v" =~ $FMT_ID_RE ]]; then REPLY="$v"; return 0; fi
  [[ "$v" == *#* ]] || return 1
  if [[ -n "${ALIAS[$v]:-}" ]]; then REPLY="${ALIAS[$v]}"; return 0; fi
  _fmt_rows
  if ! $FMT_ROWS; then REPLY="$v"; return 0; fi
  [[ -n "${ROW_ITEM[$v]+x}" ]] || return 1
  REPLY="${ROW_ITEM[$v]:-$v}"
}

# The store's settings beyond its prefix (FORMAT.md 2.6), from its settings file (_fmt_store_file):
# CFG_PLANNED (the repos to come, space-separated), CFG_PRIO[0-4] (what each priority means),
# _CFG_ADR_DIR _CFG_ADR_PATTERN (the decision records' directory and file-name glob; "" the
# default: docs.adr, else its alias adr), _CFG_STD_DIR (docs.standard.dir), _CFG_TYPES (docs.types:
# the project's own document types), CFG_STATUS[type] (docs.status: its words for a type),
# CFG_HOME[type] (docs.<type>.dir: a home for a project's own type), _CFG_ERR (what is wrong in them: RS-joined lines "<key> <why>")
_fmt_config() {
  local kind a b json
  CFG_PLANNED="" _CFG_ADR_DIR="" _CFG_ADR_PATTERN="" _CFG_STD_DIR="" _CFG_TYPES="" _CFG_ERR=""
  CFG_GLOSS_VOCAB="" _CFG_GLOSS_CONSUMERS=""
  declare -gA CFG_PRIO=() CFG_STATUS=() CFG_HOME=()
  _fmt_store_file || return 0
  json=$(yq -o=json -I=0 '.' "$FMT_SRC/$REPLY" 2>/dev/null) || return 0
  # shellcheck disable=SC2016
  while IFS=$'\t' read -r kind a b; do
    case "$kind" in
      Q) CFG_PLANNED+="${CFG_PLANNED:+ }$a" ;;
      P) CFG_PRIO[$a]="$b" ;;
      D) _CFG_ADR_DIR="$a" ;;
      G) _CFG_ADR_PATTERN="$a" ;;
      S) _CFG_STD_DIR="$a" ;;
      T) _CFG_TYPES+="${_CFG_TYPES:+ }$a" ;;
      W) CFG_STATUS[$a]="$b" ;;
      H) CFG_HOME[$a]="$b" ;;
      V) CFG_GLOSS_VOCAB="$a" ;;
      C) _CFG_GLOSS_CONSUMERS="$a" ;;
      E) _CFG_ERR+="${_CFG_ERR:+$RS}$a $b" ;;
    esac
  done < <(jq -r '
    if type != "object" then empty else
    (if .planned == null then empty elif (.planned|type) != "array" then "E\tplanned\tnot a list of repo names"
     else .planned[] | if type == "string" and test("^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$") then "Q\t" + .
       else "E\tplanned\t\(tostring): not a repo name" end end),
    (if .priorities == null then empty elif (.priorities|type) != "object" then "E\tpriorities\tnot a map of 0-4 to what each means"
     else .priorities | to_entries[] | if (.key|test("^[0-4]$")) and (.value|type) == "string" then "P\t\(.key)\t\(.value|gsub("[\t\n]"; " "))"
       else "E\tpriorities\t\(.key): a priority is 0-4, its meaning a string" end end),
    def dir($k; $v): if $v == null then empty elif ($v|type) == "string" and ($v|test("^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*/?$")) and ($v|test("(^|/)\\.\\.(/|$)")|not)
      then "\($k)\t\($v|sub("/$"; ""))" else "E\t\(if $k == "D" then "adr" else "docs" end)\tdir: a directory of the source, relative" end;
    # docs.adr (2.1), else adr (2.0, its alias)
    ((.docs // {}) | if type == "object" then .adr else null end) as $dadr |
    (if $dadr != null then $dadr else .adr end) as $adr |
    (if $adr == null then empty elif ($adr|type) != "object" then "E\tadr\tnot a map ({dir: adrs, pattern: \"[0-9][0-9][0-9][0-9]-*.md\"})"
     else
       dir("D"; $adr.dir),
       (if $adr.pattern == null then empty elif ($adr.pattern|type) == "string" and ($adr.pattern|test("/")|not)
          then "G\t\($adr.pattern)" else "E\tadr\tpattern: a file-name glob, no /" end)
     end),
    (if .docs == null then empty elif (.docs|type) != "object" then "E\tdocs\tnot a map ({adr: {dir: adrs}, standard: {dir: standards}, types: [canon]})"
     else
       (if .docs.standard == null then empty elif (.docs.standard|type) != "object" then "E\tdocs\tstandard: a map ({dir: standards})"
        else dir("S"; .docs.standard.dir) end),
       (if .docs.types == null then empty elif (.docs.types|type) != "array" then "E\tdocs\ttypes: a list of type names"
        else .docs.types[] | if type == "string" and test("^[a-z][a-z0-9-]*$") then "T\t" + . else "E\tdocs\ttypes: \(tostring) is not a type name" end end),
       (if .docs.status == null then empty elif (.docs.status|type) != "object" then "E\tdocs\tstatus: a map of type to its words"
        else .docs.status | to_entries[] | if (.value|type) == "array" and (.value|all(type == "string")) then "W\t\(.key)\t\(.value|join(" "))"
          else "E\tdocs\tstatus: \(.key): a list of words" end end),
       ((.docs | keys[]) as $k | select(["adr","standard","types","status"] | index($k) | not)
        | if (.docs[$k]|type) == "object" then dir("X"; .docs[$k].dir) | sub("^X\t"; "H\t\($k)\t") else empty end)
     end),
    # glossary (2.13): the severity of [lint: vocabulary], where the tree keeps the consumers glossary
    (if .glossary == null then empty elif (.glossary|type) != "object" then "E\tglossary\tnot a map ({vocabulary: warning, consumers: docs/concepts/glossary.md})"
     else
       (if .glossary.vocabulary == null then empty elif (.glossary.vocabulary|type) == "string" and (.glossary.vocabulary|test("^(warning|info|off)$"))
          then "V\t\(.glossary.vocabulary)" else "E\tglossary\tvocabulary: warning, info or off" end),
       (if .glossary.consumers == null then empty elif (.glossary.consumers|type) == "string" and (.glossary.consumers|test("^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*\\.md$")) and (.glossary.consumers|test("(^|/)\\.\\.(/|$)")|not)
          then "C\t\(.glossary.consumers)" else "E\tglossary\tconsumers: a .md file of a repository, relative" end)
     end)
    end' <<< "$json" 2>/dev/null)
}

# The store's settings file, relative to FMT_SRC, into REPLY: store.yml, else (a store not migrated
# yet, before format 4) the old one in .anfs/; 1 and "" when it has neither
_fmt_store_file() {
  REPLY="$DSM_STORE_FILE"
  [[ -f "$FMT_SRC/$REPLY" ]] && return 0
  REPLY="$DSM_OLD_FILE"
  [[ -f "$FMT_SRC/$REPLY" ]] && return 0
  REPLY=""
  return 1
}

# --- Lint -------------------------------------------------------------------------------------

# A finding: <file> <line> <rule> <severity> <message>, into LINT (US-joined rows)
_lint() { LINT+=("$1$US$2$US$3$US$4$US$5"); }

# " <word> " in " <list> "
_fmt_in() { [[ " $2 " == *" $1 "* ]]; }

# --- The ui's links ---------------------------------------------------------------------------

# A record's page in the anfs ui into REPLY: item <id>, notice <id> (FORMAT.md 2.12), unit <unit>, or doc <path> (relative to
# the source; an item's own file is its item's page, a unit's file its unit's). Empty when
# ANFS_DSM_UI_URL is. The routes are the ui plugin's (ui/plugin.rb's path declarations), the mapping
# FORMAT.md 2.9.7's: change them together. The page is at the store's space's path (_fmt_ui_base):
# the path names the store, no link names it (no query)
_fmt_url() {
  local kind="$1" ref="$2" base q=""
  REPLY=""
  [[ -n "${ANFS_DSM_UI_URL:-}" ]] || return 0
  _fmt_ui_base "${FMT_PI:-}"; base="$REPLY"
  REPLY=""
  # the record pages' routes are their kinds' names (the items' type, the units': wim's plugin's)
  _rec_types
  if [[ "$kind" == doc ]] && _rec_type_of "$ref"; then
    local rt="$REPLY"
    _rec_stem_id "$rt" "$ref"
    if [[ "$rt" == "$REC_ITYPE" ]]; then kind=item ref="$REPLY"
    elif [[ "$rt" == "$REC_UTYPE" ]]; then kind=unit ref="$REPLY"
    fi
  fi
  case "$kind" in
    item) REPLY="$base/$REC_ITYPE/$ref$q" ;;
    notice) REPLY="$base/register/$ref$q" ;;
    unit) REPLY="$base/$REC_UTYPE/$ref$q" ;;
    doc) REPLY="$base/docs/$ref$q" ;;
  esac
}

# Where a project's pages are in the anfs ui, into REPLY: ANFS_DSM_UI_URL, then its space's path
# (anfs-r569a: /<org>/<space path>, the space whose docs store it is, P_SPACE; the ui knows the
# store from the path, so no link names one), else its organisation's (/<org>: the first segment of
# its wsm repository id <space>/<path>), else Admin's (/admin: anfs-ky0g6). One store a space: a
# space that ever declares several would need its store in the path, which is not built.
# Usage: _fmt_ui_base <the project's index, or empty>
_fmt_ui_base() {
  local i="$1" sid="" space=""
  REPLY="${ANFS_DSM_UI_URL%/}"
  if [[ -n "$i" ]]; then sid="${P_SID[$i]:-}" space="${P_SPACE[$i]:-}"; fi
  [[ "$space" != "-" ]] || space=""
  if [[ "$sid" == */* && -n "$space" ]]; then
    REPLY+="/$space"
  elif [[ "$sid" == */* ]]; then
    REPLY+="/${sid%%/*}"
  else
    REPLY+="/admin"
  fi
}

# dsm show --url: the link alone, or why there is none
_fmt_url_only() {
  [[ -n "${ANFS_DSM_UI_URL:-}" ]] ||
    anfs_fail_next 69 "dsm config set ANFS_DSM_UI_URL=<the ui's address>" "no ui address here: ANFS_DSM_UI_URL is empty"
  printf '%s\n' "$1"
}

# The store's definition (FORMAT.md 2.6), [lint: project]: its settings unreadable or wrong (the
# store is skipped); each id of its repos that resolves to no repo here, an error naming it (a
# source's id anfs does not know, a wsm repository wsm does not, a path); one not cloned here, a
# warning. A store not migrated yet (no store.yml: its settings and id still in .anfs/, before
# format 4), [lint: migrate]: an error naming dsm migrate. A store with no id (store.yml's id:),
# and the old keys its settings still have: warnings saying what to do. Settings in a repo anfs
# does not list: a warning
_fmt_lint_project() {
  local i pidx="" u sev id why ln d f
  _fmt_store_file || true
  f="${REPLY:-$DSM_STORE_FILE}"
  local -a us
  for i in "${!P_NAME[@]}"; do
    if [[ "${P_SCANON[$i]}" == "$FMT_SRC" ]] ||
       { _common_of "$FMT_SRC" && [[ -n "${P_SCOMMON[$i]}" && "$REPLY" == "${P_SCOMMON[$i]}" ]]; }; then
      pidx="$i"; break
    fi
  done
  if [[ -z "$pidx" ]]; then
    [[ -f "$FMT_SRC/$f" ]] || return 0
    _lint "$f" 0 project warning "this repo is not one anfs knows here (anfs source ls, wsm repo list): no document store is found from it"
    return 0
  fi
  # where an old key is, its line
  _fmt_lint_key_line() { ln=$(grep -n -m1 -E "^$1:" "$FMT_SRC/$f" 2>/dev/null) && ln="${ln%%:*}" || ln=0; }
  # (one that declares a format before 4 is said by its format's row, naming its migration)
  _doc_declared
  if [[ ! -f "$FMT_SRC/$DSM_STORE_FILE" ]] && [[ " ${P_DEP[$pidx]} " == *" unmigrated "* ]] &&
     { [[ -z "$FMT_DECLARED" ]] || _fmt_at_least "$FMT_DECLARED" "$FMT_VERSION"; }; then
    _lint "$f" 0 migrate error "the store is not migrated: its settings are $f, not $DSM_STORE_FILE at its root (format 4, FORMAT.md 2.6): dsm migrate --to 4"
  fi
  # the old keys its settings still have (dsm migrate takes them out)
  for d in ${P_DEP[$pidx]}; do
    case "$d" in
      name)  _fmt_lint_key_line name
             _lint "$f" "$ln" project warning "name: is deprecated: a store is named by its prefix: (and its space); remove it" ;;
      repos-ignored) _fmt_lint_key_line repos
             _lint "$f" "$ln" project warning "repos: is not read: the space's repositories: are (a source as {source: <org>/<label>}); remove it" ;;
    esac
  done
  [[ -n "${P_STORE[$pidx]}" ]] ||
    _lint "$f" 0 project warning "the store has no id: its $DSM_STORE_FILE's id:, 10 of a-z and 0-9 (its index and its references across stores are named by it)"
  [[ "${P_STATUS[$pidx]}" == ok ]] || _lint "$f" 0 project error "${P_STATUS[$pidx]}: the store is skipped"
  [[ -n "${P_UNRES[$pidx]}" ]] || return 0
  local sf="$f"
  f="${P_FILE[$pidx]}"
  IFS="$RS" read -ra us <<< "${P_UNRES[$pidx]}"
  for u in "${us[@]}"; do
    sev="${u%% *}" u="${u#* }" id="${u%% *}" why="${u#* }"
    ln=0
    if [[ "$id" != - ]]; then
      ln=$(grep -n -m1 -F -- "$id" "$f" 2>/dev/null) && ln="${ln%%:*}" || ln=0
      [[ "$ln" != 0 || ! -f "$FMT_SRC/$sf" ]] || { ln=$(grep -n -m1 -F -- "$id" "$FMT_SRC/$sf" 2>/dev/null) && { ln="${ln%%:*}"; f="$sf"; } || ln=0; }
      _lint "$f" "$ln" project "$sev" "$id: $why"
    else
      _lint "$f" 0 project "$sev" "$why"
    fi
  done
}

# The store's schemas (beret, 1z8u88k7lm; FORMAT.md 2.6): a quire.yml left is its migration's
# (dsm migrate --to 5 moves it into store.yml's schemas:); each schema its store.yml names found in
# the catalog with what it needs, none of two declaring a kind (a store.yml naming none reads the
# core and SCH_UNNAMED: no row)
_fmt_lint_schemas() {
  local p a
  [[ -f "$FMT_SRC/$DSM_STORE_FILE" ]] || return 0
  [[ ! -e "$FMT_SRC/quire.yml" ]] ||
    _lint quire.yml 0 migrate error "quire.yml: what a store adds to its schemas is its $DSM_STORE_FILE's schemas: (anfs/item:, anfs/document:): dsm migrate --to 5"
  _sch_load "$FMT_SRC" || { _lint "$DSM_STORE_FILE" 0 schemas error "${SCH_WHY:-its schemas could not be read}"; return 0; }
  for a in "${SCH_MISSING[@]}"; do _lint "$DSM_STORE_FILE" 0 schemas error "${SCH_MISSING_WHY[$a]}"; done
  while IFS= read -r p; do [[ -z "$p" ]] || _lint "$DSM_STORE_FILE" 0 schemas error "$p"; done <<< "$SCH_PROBLEMS"
  # what it adds to them (its declarations over anfs/item and anfs/document: never fields)
  local t
  for t in item document; do
    DSM_SCHEMA_STORE="$FMT_SRC"
    dsm_schema_load "$t" 2>/dev/null || continue
    while IFS= read -r p; do [[ -z "$p" ]] || _lint "$DSM_STORE_FILE" 0 schemas error "$p"; done <<< "${DS_PROB[$t]:-}"
  done
}

# Each record's id, by the rule its type declares (the kinds register's id:, records.sh's
# REC_IDRULE), into LINT: engine, an id of the store engine's grammar (FORMAT.md 2.4: it says
# nothing, its parts never read) that its file's name starts with; name, its file's name. One awk
# reads every record's front matter id:
_fmt_lint_ids() {
  local t f rel stem id rule noun
  local -a files=()
  local -A fid=() nofm=()
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    _rec_files "$t"
    for f in "${REC_LIST[@]}"; do files+=("$t$US$FMT_SRC/$f"); done
  done
  [[ ${#files[@]} -gt 0 ]] || return 0
  # a file with no front matter is said once, by the files' rule (FMT_NODOC): no id row
  while IFS="$US" read -r f id; do
    if [[ "$id" == "$GS" ]]; then nofm[$f]=1; else fid[$f]="$id"; fi
  done < <(
    printf '%s\0' "${files[@]#*"$US"}" | xargs -0 awk -v US="$US" -v GS="$GS" '
      FNR == 1 { if ($0 != "---") { print FILENAME US GS; nextfile }; inf = 1; next }
      $0 == "---" { nextfile }
      /^id:/ { v = $0; sub(/^id:[ \t]*/, "", v); sub(/[ \t]+#.*$/, "", v); gsub(/^["\047]|["\047]$/, "", v)
               print FILENAME US v; nextfile }')
  for f in "${files[@]}"; do
    t="${f%%"$US"*}" f="${f#*"$US"}"
    rel="${f#"$FMT_SRC"/}" stem="${f##*/}" stem="${stem%.md}"
    [[ -z "${nofm[$f]:-}" ]] || continue
    id="${fid[$f]:-}" rule="${REC_IDRULE[$t]}" noun="${REC_NOUN[$t]}"
    if [[ "$rule" == engine && "$t" == "$REC_UTYPE" && ( -z "$id" || "$id" == "$stem" ) ]]; then
      # a unit named before units had ids (its name its id, units/<name>.md): read as it is below
      # 4, said (info: an ok row, -a lists it); an error at 4 (thistle, anfs-mdzl4; spigot)
      local sev=info
      ! _fmt_at_least "${FMT_DECLARED:-0}" 4 || sev=error
      _lint "$rel" 1 id "$sev" "${id:-$stem}: a unit named before units had ids (its name its id): dsm migrate --to 4 gives it the store's"
      continue
    fi
    if [[ "$rule" == engine ]]; then
      if [[ -z "$id" ]]; then _lint "$rel" 1 required error "no id: the id its file starts with"; continue; fi
      [[ "$id" =~ $FMT_ID_RE ]] || _lint "$rel" 1 id error "id $id is not the store's id: 10 of 0-9a-z (or <prefix>-<hash>, one given before)"
      [[ "$stem" == "$id" || "$stem" == "$id"-* ]] || _lint "$rel" 1 id error "id $id: the file does not start with it"
    elif [[ -z "$id" ]]; then _lint "$rel" 1 required error "no id: a $noun's id is its file's name ($stem)"
    elif [[ "$id" != "$stem" ]]; then _lint "$rel" 1 id error "id $id is not the file's name ($stem)"
    fi
  done
}

# Every rule of FORMAT.md 10 over the source, into LINT (rows: file line rule severity message)
_fmt_lint() {
  local f rel base stem id u key keys v i n st
  LINT=()
  _fmt_load
  FMT_PREFIX=""
  _fmt_prefix
  _fmt_lint_project
  # a store below the format dsm reads (FORMAT.md 11): every reader refuses it; validate says so
  _doc_declared
  if [[ -n "$FMT_DECLARED" ]] && ! _fmt_at_least "$FMT_DECLARED" "$FMT_VERSION"; then
    local to
    _fmt_next_migration "$FMT_DECLARED"; to="$REPLY"
    [[ "$to" == 4 || "$to" == 5 ]] || to+=" --commit"
    _fmt_store_file || REPLY="$DSM_STORE_FILE"
    _lint "$REPLY" 0 migrate error "format $FMT_DECLARED: dsm reads format $FMT_VERSION (FORMAT.md 11): dsm migrate --to $to"
  fi
  _fmt_lint_schemas
  # what the caller adds (a tool above dsm: its own findings of the store)
  local hook
  for hook in "${FMT_LINT_HOOKS[@]}"; do "$hook"; done

  # a register only (anfs-4ysxi): what a register holds, its notices, and nothing else
  if _fmt_register_only; then
    # shellcheck source=/dev/null
    declare -F _fmt_lint_qa >/dev/null || source "$ANFS_DSM_LIB_HOME/format/qa.sh"
    # shellcheck source=/dev/null
    declare -F _fmt_lint_notices >/dev/null || source "$ANFS_DSM_LIB_HOME/format/notice.sh"
    _fmt_lint_notices
    return 0
  fi

  # what is in records/ (FORMAT.md 1): a record (<id>-<slug>.md, Quire's type in its front matter),
  # a notice (<id>.yml) and its responses or a record's questions (<id>.qa.yml), and the
  # attachments of a record (named for its file: <id>-<slug>.<part>, a directory too)
  _rec_types
  _rec_scan
  local rd="$DSM_RECORDS_DIR" rs rk
  local -A rstem=() rid=()
  for rel in "${_REC_ALL[@]}"; do
    rs="${rel##*/}"; rs="${rs%.md}"
    rstem[$rs]=1
    if [[ "$rs" =~ ^($FMT_ID_PAT)(-|$) ]]; then rid[${BASH_REMATCH[1]}]=1; else rid[$rs]=1; fi
  done
  local -a here=()
  shopt -s nullglob dotglob
  [[ ! -d "$FMT_SRC/$rd" ]] || here+=("$FMT_SRC/$rd"/*)
  for f in "${here[@]}"; do
    rel="${f#"$FMT_SRC"/}" base="${f##*/}" stem="${base%.md}"
    [[ "$base" != .* ]] || continue
    if [[ ! -d "$f" && "$base" == *.md && "$stem" != *.* ]]; then
      # a record: Quire's item or document; its file <id>-<slug>.md
      _rec_tk "$rel"; rk="$REPLY"
      case "${rk%%/*}" in
        item|document) ;;
        "") _lint "$rel" 1 type error "no type: a file of $rd/ is a record, Quire's item or document (type: in its front matter)"; continue ;;
        # a type that is a kind a tool keeps (Quire 2's type: unit): that tool's to warn of
        *) [[ -n "${_REC_KIND[$rel]:-}" ]] || { _lint "$rel" 1 type error "type: ${rk%%/*}: a record of $rd/ is Quire's item or document"; continue; } ;;
      esac
      [[ -n "${_REC_KIND[$rel]:-}" || "$stem" =~ ^$FMT_ID_PAT(-[a-z0-9-]+)?$ ]] ||
        _lint "$rel" 0 id error "a record's file is <id>-<slug>.md: its id (10 of 0-9a-z), then lowercase words"
      continue
    fi
    if [[ ! -d "$f" && "$base" =~ ^[^./]+(\.qa)?\.yml$ ]]; then
      # a notice (<id>.yml) or the questions of a record or a notice (<id>.qa.yml): their own rules
      continue
    fi
    rs="${base%%.*}"
    [[ -z "${rstem[$rs]:-}" ]] || continue
    if [[ "$base" =~ ^($FMT_ID_PAT)[-.] ]] && [[ -n "${rid[${BASH_REMATCH[1]}]:-}" ]]; then continue; fi
    _lint "$rel$([[ -d "$f" ]] && echo /)" 0 attachment error "starts with no record's id: an attachment is <id>-<slug>.<part>, beside its record"
  done
  shopt -u nullglob dotglob

  for rel in "${FMT_NODOC[@]}"; do
    _lint "$rel" 1 frontmatter error "no front matter: the file opens with --- and its fields"
  done
  for rel in "${FMT_OPEN[@]}"; do
    _lint "$rel" 1 frontmatter error "the front matter never closes (no second ---)"
  done
  for v in "${I_DUP[@]}"; do
    _lint "${v% *}" 1 id error "id ${v#* } is ${I_FILE[${v#* }]}'s too: ids are unique"
  done
  # each record's id, as its type declares it (the store layer's: id: engine, the store engine's id
  # its file starts with; name, its file's name)
  _fmt_lint_ids

  # the records' own rules (their fields, units, items, catalogs, the graph): their tool's
  # validate (wim validate's); the project's other settings
  _fmt_lint_config

  # the records' questions (FORMAT.md 2.10: <id>.qa.yml beside the record; format/qa.sh)
  if compgen -G "$FMT_SRC/$DSM_RECORDS_DIR/*.qa.yml" >/dev/null; then
    # shellcheck source=/dev/null
    declare -F _fmt_lint_qa >/dev/null || source "$ANFS_DSM_LIB_HOME/format/qa.sh"
    _fmt_lint_qa
  fi

  # the register's notices and their responses (FORMAT.md 2.12: records/<id>.yml; format/notice.sh)
  if _fmt_has_notices "$FMT_SRC"; then
    # shellcheck source=/dev/null
    declare -F _fmt_lint_qa >/dev/null || source "$ANFS_DSM_LIB_HOME/format/qa.sh"
    # shellcheck source=/dev/null
    declare -F _fmt_lint_notices >/dev/null || source "$ANFS_DSM_LIB_HOME/format/notice.sh"
    _fmt_lint_notices
  fi

  # the bodies: markers, decisions, links (one awk over the documents)
  _fmt_lint_bodies

  # references across stores (FORMAT.md 2.11; refs.sh)
  _ref_lint

  # the glossaries (FORMAT.md 2.13; glossary.sh): their shape, and the words they avoid
  # shellcheck source=/dev/null
  declare -F _gl_lint >/dev/null || source "$ANFS_DSM_LIB_HOME/format/glossary.sh"

  # git: ids never change, and done is merged
  _fmt_lint_git

  # documents (FORMAT.md 2.9): a store that declares format 2.1
  _doc_declared
  if $FMT_V21; then
    _doc_ready lint
    _doc_lint
  fi
  _fmt_lint_aliases
  _fmt_lint_reserved
  _gl_lint
}

# OKF's reserved names (FORMAT.md 1), [lint: reserved]: no file of the store is index.md or
# log.md but the root's index.md (git's files: what a clone has)
_fmt_lint_reserved() {
  local f
  while IFS= read -r f; do
    [[ -n "$f" && "$f" != index.md ]] || continue
    _lint "$f" 0 reserved error "${f##*/} is OKF's reserved name: only the store's root index.md is so called (a log is <id>-<slug>.log.md: FORMAT.md 2.5)"
  done < <(git -C "$FMT_SRC" ls-files -- 'index.md' '*/index.md' 'log.md' '*/log.md' 2>/dev/null)
}

# The items' names (FORMAT.md 2.4), [lint: name]: each a word of letters a-z, or two or three joined
# by a dash; one item's, open or closed (never reused), and no item's id or unit's (they are found
# first); every active item has one (a warning)
_fmt_lint_aliases() {
  local id rel a
  local -A seen=()
  for id in "${ITEMS[@]}"; do
    rel="${I_FILE[$id]}" a="${I_NAME[$id]}"
    if [[ -n "$a" ]]; then
      [[ "$a" =~ ^$DSM_NAME_PAT$ ]] || _lint "$rel" 1 name error "name $a: a word of the letters a-z, or two or three joined by -"
      if [[ -n "${I_FILE[$a]:-}" ]]; then _lint "$rel" 1 name error "name $a is an item's id: the item is found by it"
      elif [[ -n "${U_FILE[$a]:-}" ]]; then _lint "$rel" 1 name error "name $a is a unit's id: give the item another (dsm item update $id name=...)"
      elif [[ -n "${seen[$a]:-}" ]]; then _lint "$rel" 1 name error "name $a is ${seen[$a]}'s too: a name is one item's, never reused (dsm item update $id name=...)"
      else seen[$a]="$id"
      fi
    elif _fmt_active "$id"; then
      _lint "$rel" 1 name warning "no name: an active item has a word it is said by (dsm item update $id name=<word>)"
    fi
  done
}

# The project's other settings (FORMAT.md 2.6: planned, priorities, adr), [lint: project] and
# [lint: adr]: what is wrong in them; a planned repo that exists now (move it to repos); with adr:,
# a decision record whose name does not match the pattern
_fmt_lint_config() {
  local e n f base cf
  _fmt_store_file || return 0
  cf="$REPLY"
  _fmt_config
  if [[ -n "$_CFG_ERR" ]]; then
    local -a es
    IFS="$RS" read -ra es <<< "$_CFG_ERR"
    for e in "${es[@]}"; do
      n=$(grep -n -m1 -E "^${e%% *}:" "$FMT_SRC/$cf" 2>/dev/null) && n="${n%%:*}" || n=0
      _lint "$cf" "$n" project error "${e%% *}: ${e#* }"
    done
  fi
  if [[ -n "$CFG_PLANNED" ]]; then
    _project_lib
    _pj_lists
    for e in $CFG_PLANNED; do
      [[ -z "${PJ_KNOWN[$e]:-}" ]] && continue
      n=$(grep -n -m1 -F -- "$e" "$FMT_SRC/$cf" 2>/dev/null) && n="${n%%:*}" || n=0
      _lint "$cf" "$n" project warning "planned: $e is a repo anfs knows now: move it to its space (a source as {source: <org>/<label>})"
    done
  fi
  [[ -n "$_CFG_ADR_DIR" ]] || return 0
  if [[ ! -d "$FMT_SRC/$_CFG_ADR_DIR" ]]; then
    _lint "$cf" 0 adr error "adr.dir: $_CFG_ADR_DIR is no directory of the source"
    return 0
  fi
  [[ -n "$_CFG_ADR_PATTERN" ]] || return 0
  shopt -s nullglob
  for f in "$FMT_SRC/$_CFG_ADR_DIR"/*.md; do
    base="${f##*/}"
    # shellcheck disable=SC2053 # the pattern is a glob
    [[ "$base" == $_CFG_ADR_PATTERN || "${base,,}" == readme.md || "${base,,}" == index.md ]] ||
      _lint "$_CFG_ADR_DIR/$base" 0 adr warning "not named as adr.pattern says ($_CFG_ADR_PATTERN)"
  done
  shopt -u nullglob
}

# The bodies of the records and every other document of the source (not reports/, MIGRATION.md):
# the markers and the links (a record's own: Waiting on, the decisions, needs, its tool's)
_fmt_lint_bodies() {
  local f rel t ln rest file target path anchor dir
  local -a docs=()
  local -A seen=()
  _rec_types
  _fmt_prune_args
  local rdirs="$DSM_RECORDS_DIR"
  _rec_scan
  while IFS= read -r -d '' f; do
    # a record of a kind dsm keeps, but the items and the units, is no document (a report's)
    rel="${f#"$FMT_SRC"/}"
    t="${_REC_KIND[$rel]:-}"
    [[ -z "$t" || "$t" == "$REC_ITYPE" || "$t" == "$REC_UTYPE" ]] || continue
    docs+=("$f")
  done < <(find "$FMT_SRC" \( -name '.*' -o -name node_modules "${FMT_PRUNE[@]}" \) -prune -o \
             -type f -name '*.md' ! -path "$FMT_SRC/MIGRATION.md" -print0 2>/dev/null)
  [[ ${#docs[@]} -gt 0 ]] || return 0
  # records: K file line text. K: N (the needs marker), B (waiting on: its text), M (a marker that
  # is not one of the three), R (a retired marker), D (a decision heading: n, then supersedes m),
  # L (a link's target)
  while IFS=$'\t' read -r t file ln rest; do
    rel="${file#"$FMT_SRC"/}"
    case "$t" in
      # (the three markers are the items' and the units': a document of records/ says what it likes)
      M) _fmt_in_record_dir "$rel" || continue
         [[ "$rel" == *.md ]] || continue
         [[ "${rel##*/}" != *.*.md ]] || continue
         [[ "${_REC_KIND[$rel]:-}" == "$REC_ITYPE" || "${_REC_KIND[$rel]:-}" == "$REC_UTYPE" ]] || continue
         _lint "$rel" "$ln" marker warning "**$rest:** reads as a marker, and is not one of the three (Needs the person, Waiting on, Decided)" ;;
      L) target="$rest" anchor=""
         path="${target%%#*}"
         [[ -n "$path" ]] || continue
         if _fmt_in_record_dir "$path" && [[ "$ln" == *b ]]; then
           dir="$FMT_SRC"
         else
           dir="${file%/*}"
         fi
         ln="${ln%b}"
         # each target looked up once (a store's links name the same files again and again)
         if [[ -z "${seen["$dir/$path"]:-}" ]]; then
           if [[ -e "$dir/$path" ]]; then seen["$dir/$path"]=y; else seen["$dir/$path"]=n; fi
         fi
         [[ "${seen["$dir/$path"]}" == y ]] || _lint "$rel" "$ln" link error "$target: no such file"
         ;;
    esac
  done < <(awk -v IDIR="$DSM_RECORDS_DIR" -v UDIR="$DSM_RECORDS_DIR" -v RDIRS="$rdirs" "$_FMT_AWK_BODIES" "${docs[@]}")
}

# Whether <rel> (relative to the source) is in records/
_fmt_in_record_dir() {
  [[ "$1" == "$DSM_RECORDS_DIR"/* ]]
}

# find's prune of the store's child stores (a directory below with its own store.yml: its records
# are its own, FORMAT.md 1), into FMT_PRUNE (-o -path <dir> each)
_fmt_prune_args() {
  local d
  FMT_PRUNE=()
  _fmt_children
  for d in "${FMT_CHILDREN[@]}"; do FMT_PRUNE+=(-o -path "$FMT_SRC/$d"); done
}

# The child stores below the source (a directory with its own store.yml; FORMAT.md 1), relative,
# into FMT_CHILDREN, once a source: the nearest only (a child's own children are its)
_fmt_children() {
  [[ "${_FMT_CHILDREN_OF:-}" != "$FMT_SRC" ]] || return 0
  local f d
  FMT_CHILDREN=()
  while IFS= read -r -d '' f; do
    d="${f%/*}" d="${d#"$FMT_SRC"/}"
    [[ "$d" != "$FMT_SRC" ]] || continue
    FMT_CHILDREN+=("$d")
  done < <(find "$FMT_SRC" -mindepth 2 \( -name '.*' -o -name node_modules -o -name "$DSM_RECORDS_DIR" \) -prune -o \
             -type f -name "$DSM_STORE_FILE" -print0 2>/dev/null | LC_ALL=C sort -z)
  # the nearest: one below another is the other's
  local -a near=()
  for d in "${FMT_CHILDREN[@]}"; do
    [[ ${#near[@]} -eq 0 || "$d" != "${near[-1]}"/* ]] || continue
    near+=("$d")
  done
  FMT_CHILDREN=("${near[@]}")
  _FMT_CHILDREN_OF="$FMT_SRC"
}

declare -gA _FMT_DSEEN=() _FMT_DLAST=()

# The bodies' records (tab-separated): see _fmt_lint_bodies. Front matter and fenced code are
# not read. A link: a Markdown link's relative target, or a backticked path starting the items' or
# the units' directory (IDIR, UDIR, RDIRS the two as an alternation: its line number suffixed b,
# from the source's root)
# shellcheck disable=SC2016
_FMT_AWK_BODIES='
function out(k, t) { gsub(/\t/, " ", t); printf "%s\t%s\t%s\t%s\n", k, FILENAME, FNR, t }
function outl(t, b) { gsub(/\t/, " ", t); printf "L\t%s\t%s%s\t%s\n", FILENAME, FNR, b, t }
FNR == 1 { fm = ($0 ~ /^---[ \t]*$/); fence = 0; dnum = ""; if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
# each test below behind a cheaper one it needs (index(): a line holds the text): the same
# records, a fraction of the regular expressions
(index($0, "```") || index($0, "~~~")) && /^[ \t]*(```|~~~)/ { fence = !fence; inneeds = 0; next }
fence { next }
{
  line = $0
  # (the id line under a decision heading, <!-- id: X -->, is not its text)
  if (dnum != "" && line !~ /^[ \t]*$/ && substr(line, 1, 9) != "<!-- id: ") {
    sup = "-"
    if (match(line, /supersedes D[0-9]+/)) sup = substr(line, RSTART + 12, RLENGTH - 12)
    printf "D\t%s\t%s\t%s %s\n", FILENAME, dline, dnum, sup
    dnum = ""
  }
  if (substr(line, 1, 5) == "### D" && match(line, /^### D[0-9]+\. /)) { dnum = substr(line, 6, RLENGTH - 7); dline = FNR }
  # the markers, at a line start or a list item start
  if (index(line, "**") || index(line, "Needs the person:")) {
    s = line; sub(/^[ \t]*([-*+] |[0-9]+\. )?[ \t]*/, "", s)
    if (s ~ /^\*\*Needs the person:\*\*/ || s ~ /^Needs the person:/) out("N", "")
    else if (s ~ /^\*\*Waiting on:\*\*/) out("B", s)
    else if (s ~ /^\*\*Decided:\*\*/) { }
    else if (match(s, /^\*\*[^*]+:\*\*/)) {
      label = substr(s, 3, RLENGTH - 5); l = tolower(label)
      if (l !~ /^done when/ && l ~ /^(done|status|state|wait|waits|waiting|blocked|blocker|needs|needed|todo|to do|fixme|left|pending|open|wip|decided|decision|agreed|closed|merged)([ :]|$)/) out("M", label)
    }
  }
  if (index(line, "**Done") && line ~ /\*\*Done(\*\*|:)/) out("R", "**Done**")
  else if (index(line, "~~") && line ~ /~~[^~]+~~/) out("R", "struck-through text")
  # links: [text](target), relative
  if (index(line, "](")) {
    t = line
    while (match(t, /\]\([^) \t]+\)/)) {
      target = substr(t, RSTART + 2, RLENGTH - 3); t = substr(t, RSTART + RLENGTH)
      if (target ~ /^[a-zA-Z][a-zA-Z0-9+.-]*:/ || target ~ /^#/ || target ~ /^\//) continue
      sub(/^<|>$/, "", target)
      outl(target, "")
    }
  }
  if ((IDIR != "" && index(line, "`" IDIR "/")) || (UDIR != "" && index(line, "`" UDIR "/"))) {
    t = line
    while (match(t, "`(" RDIRS ")/[A-Za-z0-9_./#-]+`")) {
      target = substr(t, RSTART + 1, RLENGTH - 2); t = substr(t, RSTART + RLENGTH)
      if (target ~ /[*<>]/) continue
      outl(target, "b")
    }
  }
}
END { if (dnum != "") printf "D\t%s\t%s\t%s -\n", FILENAME, dline, dnum }
'

# Git: ids never change (a rename in records/ that changes the id), from the index's cache
# (_fmt_lint_renames). (Done and not merged is the record's tool's: wim validate's.)
_fmt_lint_git() {
  local st old new oid nid
  if git -C "$FMT_SRC" rev-parse --git-dir >/dev/null 2>&1; then
    while IFS=$'\t' read -r st old new; do
      [[ "$st" == R* ]] || continue
      oid="${old#"$DSM_RECORDS_DIR"/}" nid="${new#"$DSM_RECORDS_DIR"/}"
      [[ "$oid" =~ ^($FMT_ID_PAT)([-.]|$) ]] || continue
      oid="${BASH_REMATCH[1]}"
      [[ "$nid" =~ ^($FMT_ID_PAT)([-.]|$) ]] && nid="${BASH_REMATCH[1]}" || nid="?"
      [[ "$oid" != "$nid" ]] || continue
      [[ -e "$FMT_SRC/$new" ]] || continue
      _lint "$new" 1 renamed error "renamed from $old: an id never changes (it was $oid)"
    done < <(_fmt_lint_renames)
  fi
}

# The renames in records/ in the source's history, as git log -M --name-status says them (a line
# "R<score> TAB old TAB new" each), on stdout. Kept in dsm's cache beside the index
# (<index>.renames: the commit they were read to, then the lines), so a lint reads only the commits
# since; all of them again when that commit is no longer in HEAD's history (a rewrite). Not the
# top of a work tree (no index, so no cache): git log every time
_fmt_lint_renames() {
  local head cache old="" tmp
  head=$(git -C "$FMT_SRC" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || head=""
  _index_lib
  if [[ -z "$head" ]] || ! _idx_usable; then
    git -C "$FMT_SRC" log --format= --name-status -M --diff-filter=R -- "$DSM_RECORDS_DIR/" 2>/dev/null
    return 0
  fi
  cache="${IDX_DB%.sqlite3}.renames"
  [[ ! -f "$cache" ]] || IFS= read -r old < "$cache" || old=""
  if [[ -n "$old" && "$old" == "$head" ]]; then
    tail -n +2 "$cache"
    return 0
  fi
  tmp=$(mktemp "${cache}.XXXXXX") || { git -C "$FMT_SRC" log --format= --name-status -M --diff-filter=R -- "$DSM_RECORDS_DIR/" 2>/dev/null; return 0; }
  {
    printf '%s\n' "$head"
    if [[ -n "$old" ]] && git -C "$FMT_SRC" merge-base --is-ancestor "$old" "$head" 2>/dev/null; then
      tail -n +2 "$cache"
      git -C "$FMT_SRC" log --format= --name-status -M --diff-filter=R "$old..$head" -- "$DSM_RECORDS_DIR/" 2>/dev/null
    else
      git -C "$FMT_SRC" log --format= --name-status -M --diff-filter=R "$head" -- "$DSM_RECORDS_DIR/" 2>/dev/null
    fi
  } > "$tmp" && mv -f "$tmp" "$cache" || rm -f "$tmp"
  tail -n +2 "$cache"
}

# --- Commands ---------------------------------------------------------------------------------

# shellcheck disable=SC2016
_FMT_AWK_ITEMBODY='
function flush() { if (f != "") printf "%s%s%s%s%s%s%s%s%s\n", f, US, needs, US, (tasks ? done : ""), US, (tasks ? total : ""), US, at }
FNR == 1 { flush(); f = FILENAME; needs = ""; at = ""; inneeds = 0; tasks = 0; done = 0; total = 0; sec = ""; fence = 0
           fm = ($0 ~ /^---[ \t]*$/); if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
{ sub(/\r$/, "") }
/^[ \t]*(```|~~~)/ { fence = !fence; inneeds = 0; next }
fence { next }
/^## / { sec = $0; sub(/^##[ \t]+/, "", sec); sub(/[ \t]+$/, "", sec); if (sec == "Tasks") tasks = 1; inneeds = 0; next }
# the needs paragraph goes on to a blank line, a heading or the next list item (lines joined by a space)
inneeds && ($0 ~ /^[ \t]*$/ || $0 ~ /^#/ || $0 ~ /^[ \t]*([-*+] |[0-9]+\. )/) { inneeds = 0 }
inneeds { s = $0; sub(/^[ \t]+/, "", s); gsub(/[\t\037]/, " ", s); needs = needs " " s; next }
{
  s = $0; sub(/^[ \t]*([-*+] |[0-9]+\. )?[ \t]*/, "", s)
  if (needs == "" && s ~ /^\*\*Needs the person:\*\*/) { needs = s; gsub(/[\t\037]/, " ", needs); inneeds = 1; at = FNR }
  if (sec == "Tasks" && $0 ~ /^[ \t]*[-*+] \[[ xX]\]/) { total++; if ($0 ~ /^[ \t]*[-*+] \[[xX]\]/) done++ }
}
END { flush() }
'

# An item's body (below its front matter) into REPLY
_fmt_body_of() {
  REPLY=$(awk 'NR == 1 && /^---[ \t]*$/ { fm = 1; next } fm && /^(---|\.\.\.)[ \t]*$/ { fm = 0; next } !fm { sub(/\r$/, ""); print }' "$1")
  REPLY="${REPLY#"${REPLY%%[![:space:]]*}"}"
}

# The ## sections of an item's body, into SECT_KEYS (in order) and SECT[key] (the text under the
# heading, trimmed): the key the heading in lowercase, words joined by _ (Test spec: test_spec);
# a heading given twice is one section, its texts joined. Fenced code is the section's text
_fmt_sections() {
  local body="$1" line key="" fence=false h
  SECT_KEYS=()
  declare -gA SECT=()
  while IFS= read -r line; do
    if [[ "$line" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then if $fence; then fence=false; else fence=true; fi; fi
    if ! $fence && [[ "$line" =~ ^##[[:space:]]+(.+)$ ]]; then
      h="${BASH_REMATCH[1],,}"
      h="${h//[^a-z0-9]/_}"
      while [[ "$h" == *__* ]]; do h="${h//__/_}"; done
      h="${h#_}" h="${h%_}"
      [[ "$h" =~ ^[a-z] ]] || h="s_$h"
      key="$h"
      if [[ -z "${SECT[$key]+x}" ]]; then SECT_KEYS+=("$key"); SECT[$key]=""; else SECT[$key]+=$'\n\n'; fi
      continue
    fi
    [[ -n "$key" ]] || continue
    SECT[$key]+="$line"$'\n'
  done <<< "$body"
  for key in "${SECT_KEYS[@]}"; do
    h="${SECT[$key]}"
    h="${h#"${h%%[![:space:]]*}"}" h="${h%"${h##*[![:space:]]}"}"
    SECT[$key]="$h"
  done
}

# dsm show's refs (what <id>, its file <file>, names: FORMAT.md 2.11) and backlinks (what names
# it, in any store on the machine), from refs.sh's _ref_show (in a subshell: it reads other stores)
_fmt_show_refs() {
  local k rid rtype rstore rskey rrepo rpath rtitle rstate rvia rok ramb rurl note
  while IFS="$US" read -r k rid rtype rstore rskey rrepo rpath rtitle rstate rvia rok ramb rurl; do
    note="${rstore:-${rskey:-?}}, $rvia"
    [[ "$rok" != false ]] || note+=", not found"
    [[ "$ramb" != true ]] || note+=", in several stores"
    [[ -z "$rtitle" ]] || note+=": $rtitle"
    case "$k" in
      O) anfs_entry refs "$rid" "$note" "type=$rtype" "store=$rstore" "store_id=$rskey" "repo=$rrepo" "path=$rpath" \
           "title=$rtitle" "state=$rstate" "via=$rvia" "resolved=$rok" "ambiguous=$ramb" "url=$rurl" ;;
      I) anfs_entry backlinks "$rid" "$note" "type=$rtype" "store=$rstore" "store_id=$rskey" "repo=$rrepo" "path=$rpath" \
           "title=$rtitle" "state=$rstate" "via=$rvia" "url=$rurl" ;;
    esac
  done < <(_ref_show "$1" "$2" 2>/dev/null)
}

# <epoch> as ISO 8601 with the local offset into REPLY
_rp_iso_now() {
  local z
  printf -v REPLY '%(%Y-%m-%dT%H:%M:%S%z)T' "$1"
  z="${REPLY: -5}"
  REPLY="${REPLY%?????}${z:0:3}:${z:3:2}"
}

# LINT's rows (_fmt_lint's: file line rule severity message) as the validate group's
# (lib/anfs/validate.sh's anfs_finding), sorted by file and line: THING and file= the file (the
# store's path), line= its line (none for 0), STATUS fail for an error, warn for a warning, ok for
# an info (a rule a store set to it, glossary.vocabulary: shown with -a, never an exit); fix= the
# command that puts it right, where one does. 1 when a row is not ok
_fmt_findings() {
  local file ln rule sev msg st fix bad=0
  local -a at
  (( ${#LINT[@]} )) || return 0
  while IFS="$US" read -r file ln rule sev msg; do
    at=(file="$file") fix=""
    [[ "$ln" == 0 || -z "$ln" ]] || at+=(line="$ln")
    case "$sev" in
      error) st=fail bad=1 ;;
      warning) st=warn bad=1 ;;
      *) st=ok ;;
    esac
    case "$rule" in
      items-list) fix="dsm unit render" ;;
      migrate) fix="dsm migrate $(anfs_display "$FMT_SRC")" ;;
    esac
    anfs_finding "$file" "$rule" "$st" "$msg" "${at[@]}" ${fix:+fix="$fix"}
  done < <(printf '%s\n' "${LINT[@]}" | LC_ALL=C sort -t"$US" -k1,1 -k2,2n)
  return "$bad"
}

# dsm validate [dir] (the validate group's default): the store's rules of FORMAT.md over it
# (_fmt_lint: its records' files, ids and references, documents, the register, the glossaries; a
# record's own rules are its tool's validate), a row per finding; a clean one, an ok row of its
# format and counts (its records: the index's, the documents apart)
_fmt_validate_store() {
  local n
  (( $# <= 1 )) || cli_usage_err "validate: one store (a directory), or --store or --space"
  _fmt_source "${1:-}"
  _fmt_lint
  _fmt_findings || return 0
  n=0
  if _index_lib && _idx_usable && _idx_ready 2>/dev/null; then n=$(_idx_sql "SELECT count(*) FROM records WHERE type <> 'docs';" 2>/dev/null) || n=0; fi
  anfs_finding "$(anfs_display "$FMT_SRC")" store ok \
    "format ${FMT_DECLARED:-$FMT_VERSION}, clean (${n:-0} records$($FMT_V21 && _doc_count && printf ', %s documents' "$REPLY"))"
  return 0
}

# The documents (FORMAT.md 2.9): docs, decisions, show <path>, new doc, new item --attach, lint 2.1
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/docs.sh"
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/refs.sh"
# The store layer of the record types dsm keeps (anfs-rp3dk): their declarations, the index's records
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/records.sh"
