#!/usr/bin/env bash
# anfs: feeds (rhino, nz6w7f3k91) - public lists fetched into one machine database, a table each.
#
# A feed is a resource of the kind feeds, anfs's own (lib/anfs/kinds): feeds/<name>/ in a source,
# addressed <org>/<name>, read in place (a definition, never installed), of two files:
#
#   feed.yml   its manifest: name (its directory's), version, description, and schema: the address
#              of the schema its rows follow (a resource of the kind schemas: schemas/<name>/
#              schema.yml and schema.json, the JSON Schema document stores' records use; a feed's
#              depends on no record schema: a row is not a record)
#   fetch      an executable that knows the feed's URL and format and prints one JSON object per
#              row (lib/anfs/feed-fetch.sh: what it is given, the helpers it sources)
#
# anfs feed refresh runs each fetch, checks every row against its schema (lib/anfs/schema.sh, the
# kernel's one validator, over the rows as one list), and loads the feed's table in ONE database on
# the machine, a cache: the paths register's feeds (anfs path show feeds: ~/.cache/anfs/
# feeds.sqlite3, the cache's root being the machine's scope). The table is made from the schema's
# fields, in one transaction with the feed's entry in _feeds, so the old rows stand until the new
# load commits: a fetch that fails, a row that is not its schema's or no rows at all leave them as
# they were (offline, the last load stands). The ETag of the load that committed is kept in _feeds
# and handed to the next fetch (If-None-Match).
#
# The table: the feed's name with - and . as _ (models-dev: models_dev); a column per field of the
# schema and what it depends on, in their order: string TEXT, integer INTEGER, number REAL,
# boolean INTEGER (0, 1), array and object TEXT (JSON); a required field NOT NULL; the primary key
# the schema's x-anfs-key (fields it requires). _feeds(name, table_name, schema, schema_version,
# source, etag, rows, loaded_at, checked_at, status, error, seconds): one row per feed checked here;
# status loaded, unchanged (the last check was a 304) or failed (error says why; its rows, if any,
# the last load's).
#
#   anfs_feed_catalog                  the sources' feeds/ loaded (resolve.sh: one kind a process)
#   anfs_feed_ids                      the feeds refresh loads: each name's first (shadowing)
#   anfs_feed_find <spec>              FEED_ID, FEED_DIR, FEED_SOURCE, FEED_NAME; 1 none (FEED_WHY)
#   anfs_feed_read <dir>               its feed.yml: FEED_DESC, FEED_VERSION, FEED_SCHEMA; 1 unreadable
#   anfs_feed_schema <address> <file>  the schema and what it depends on, composed into one JSON
#                                      Schema at <file>: FEED_COLS ("field TAB type"), FEED_KEY,
#                                      FEED_REQ, FEED_SCHEMA_VERSION; 1 with FEED_WHY
#   anfs_feed_db                       the database's path into REPLY (its directory made)
#   anfs_feed_table <name>             the table's name into REPLY
#   anfs_feed_meta                     _feeds' rows, US-separated (below)
#   anfs_feed_refresh_one <spec>       fetch, check, load: one anfs_change row; 1 when it failed
#   anfs_feed_upsert <table> <address> <rows>
#                                      a tool's own table (no feed's) in the database, its rows
#                                      put in by their key: what a search brings (psm search)
#   anfs_feed_fetch_template           the fetch a new feed starts with (anfs feed create)
#
# The commands (anfs feed list|show|refresh|create|remove) are distro/bin/anfs's, over these.
# Needs sqlite3 (3.38 or later: JSON, and its shell's readfile), curl (the fetches'), jq and yq.
# Functions only, the bash floor (5.2).

FEED_KIND=feeds FEED_MANIFEST=feed.yml FEED_FETCH=fetch
FEED_SCHEMA_KIND=schemas FEED_SCHEMA_MANIFEST=schema.yml FEED_SCHEMA_CONTENT=schema.json
FEED_ID="" FEED_DIR="" FEED_SOURCE="" FEED_NAME="" FEED_WHY="" FEED_DESC="" FEED_VERSION="" FEED_SCHEMA=""
FEED_COLS=() FEED_KEY=() FEED_REQ=() FEED_SCHEMA_VERSION=""
_FEED_LIB_DIR="${BASH_SOURCE[0]%/*}"

# shellcheck source=/dev/null
declare -F anfs_schema_check >/dev/null || source "$_FEED_LIB_DIR/schema.sh"

_feed_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
# a value as an SQL string literal into REPLY; _feed_qn: NULL for an empty one
_feed_q() { REPLY="'${1//\'/\'\'}'"; }
_feed_qn() { if [[ -n "$1" ]]; then _feed_q "$1"; else REPLY=NULL; fi; }

anfs_feed_catalog() {
  [[ -n "${GITSRC_LIST:-}" ]] || anfs_gitsrc_env
  _ANFS_RESOLVE_MARKER="$FEED_MANIFEST" anfs_sources "$FEED_KIND"
}

# The feeds refresh loads, an id a line: of each name, the highest-priority source's (the others
# shadowed: one table a name), an explicit organisation's too (refresh names no feed by a bare name)
anfs_feed_ids() {
  local id
  local -A seen=()
  anfs_feed_catalog
  while IFS= read -r id; do
    [[ -z "${seen[${id#*/}]:-}" ]] || continue
    seen[${id#*/}]=1
    printf '%s\n' "$id"
  done < <(anfs_list "$FEED_KIND")
}

anfs_feed_find() {
  local spec="$1" ANFS_FOUND i org
  FEED_ID="" FEED_DIR="" FEED_SOURCE="" FEED_NAME="" FEED_WHY=""
  [[ "$spec" =~ ^([a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$ ]] ||
    { FEED_WHY="$spec: a feed is <org>/<name> or <name>"; return 1; }
  anfs_feed_catalog
  if ! _ANFS_RESOLVE_MARKER="$FEED_MANIFEST" anfs_find_into "$FEED_KIND" "$spec" 0 2>/dev/null; then
    FEED_WHY="no feed '$spec' in the sources"
    return 1
  fi
  IFS=$'\t' read -r i org FEED_DIR <<< "${ANFS_FOUND[0]}"
  FEED_SOURCE="${ANFS_SRC_SOURCES[$i]}" FEED_NAME="${FEED_DIR##*/}" FEED_ID="$org/${FEED_DIR##*/}"
}

anfs_feed_read() {
  local out
  FEED_DESC="" FEED_VERSION="" FEED_SCHEMA=""
  out=$(FEED_US=$'\x1f' yq -r '[(.description // ""), (.version // ""), (.schema // "")] | join(strenv(FEED_US))' "$1/$FEED_MANIFEST" 2>/dev/null) || return 1
  IFS=$'\x1f' read -r FEED_DESC FEED_VERSION FEED_SCHEMA <<< "$out"
  return 0
}

# A schema's directory by its address into REPLY (the schemas kind loaded); 1 with FEED_WHY
_feed_schema_dir() {
  local ANFS_FOUND i o d
  REPLY=""
  [[ "$1" =~ ^[a-z0-9][a-z0-9._-]*/[a-z0-9][a-z0-9._-]*$ ]] ||
    { FEED_WHY="$1: a schema's address is <org>/<name>"; return 1; }
  if ! _ANFS_RESOLVE_MARKER="$FEED_SCHEMA_MANIFEST" anfs_find_into "$FEED_SCHEMA_KIND" "$1" 0 2>/dev/null; then
    FEED_WHY="no schema '$1' in the sources"
    return 1
  fi
  IFS=$'\t' read -r i o d <<< "${ANFS_FOUND[0]}"
  [[ -f "$d/$FEED_SCHEMA_CONTENT" ]] || { FEED_WHY="$1: its $FEED_SCHEMA_CONTENT is missing"; return 1; }
  REPLY="$d"
}

# anfs_feed_schema's walk: <address>'s depends: first, each once; a loop refused
_feed_schema_walk() {
  local a="$1" dep deps dir
  [[ "${_FS_STATE[$a]:-}" != done ]] || return 0
  [[ "${_FS_STATE[$a]:-}" != open ]] || { FEED_WHY="$_FS_ADDR: its depends: loop through $a"; return 1; }
  (( ${#_FS_STATE[@]} < 32 )) || { FEED_WHY="$_FS_ADDR: more than 32 schemas deep"; return 1; }
  _FS_STATE[$a]=open
  _feed_schema_dir "$a" || return 1
  dir="$REPLY"
  deps=$(yq -r '(.depends // [])[]' "$dir/$FEED_SCHEMA_MANIFEST" 2>/dev/null) ||
    { FEED_WHY="$a: its $FEED_SCHEMA_MANIFEST cannot be read"; return 1; }
  for dep in $deps; do _feed_schema_walk "$dep" || return 1; done
  _FS_STATE[$a]=done
  _FS_ORDER+=("$a") _FS_FILES+=("$dir/$FEED_SCHEMA_CONTENT")
}

anfs_feed_schema() {
  local addr="$1" out="$2" d a name type
  _FS_ADDR="$addr" _FS_ORDER=() _FS_FILES=()
  declare -gA _FS_STATE=()
  FEED_COLS=() FEED_KEY=() FEED_REQ=() FEED_SCHEMA_VERSION="" FEED_WHY=""
  [[ -n "${GITSRC_LIST:-}" ]] || anfs_gitsrc_env
  anfs_sources "$FEED_SCHEMA_KIND"
  _feed_schema_walk "$addr" || return 1
  FEED_SCHEMA_VERSION=$(yq -r '.version // ""' "${_FS_FILES[-1]%/*}/$FEED_SCHEMA_MANIFEST" 2>/dev/null) || FEED_SCHEMA_VERSION=""
  # one flat schema: the properties of each in order (a field redefined refused), required joined,
  # x-anfs-key the nearest's; allOf and $ref dropped (what depends: names is composed here)
  d=$(jq -s '
    . as $s | $ARGS.positional as $names |
    reduce range(0; $s | length) as $i ({properties: {}, required: [], key: null, err: null};
      if .err then . else
        . as $acc |
        ([($s[$i].properties // {}) | keys_unsorted[] | select($acc.properties[.] != null)] | first) as $dup |
        if $dup then .err = "\($names[$i]): its field \($dup) is a field of what it depends on: a schema adds fields, never changes one"
        else .properties += ($s[$i].properties // {}) | .required += ($s[$i].required // []) |
          .key = ($s[$i]["x-anfs-key"] // .key) end end) |
    if .err then {err} else
      {err: null, schema: {"$schema": "https://json-schema.org/draft/2020-12/schema", "$id": $names[-1],
        type: "object", required: (.required | unique), properties: .properties, "x-anfs-key": .key}}
    end' "${_FS_FILES[@]}" --args "${_FS_ORDER[@]}" 2>&1) ||
    { FEED_WHY="$addr: a schema.json it is made of is not JSON (${d%%$'\n'*})"; return 1; }
  a=$(jq -r '.err // empty' <<< "$d")
  [[ -z "$a" ]] || { FEED_WHY="$a"; return 1; }
  jq '.schema' <<< "$d" > "$out" || { FEED_WHY="cannot write $out"; return 1; }
  while IFS=$'\t' read -r name type; do
    [[ -n "$name" ]] || continue
    [[ "$name" =~ ^[a-z][a-z0-9_]*$ ]] ||
      { FEED_WHY="$addr: field '$name': a feed's field is a-z, 0-9 and _, a letter first (it is a column)"; return 1; }
    case "$type" in
      string|integer|number|boolean|array|object|"") ;;
      *) FEED_WHY="$addr: field $name: its type '$type' is not one of string, integer, number, boolean, array, object"; return 1 ;;
    esac
    FEED_COLS+=("$name"$'\t'"$type")
  done < <(jq -r '.properties | to_entries[] | [.key, (.value.type // "" | if type == "string" then . else "" end)] | @tsv' "$out")
  (( ${#FEED_COLS[@]} )) || { FEED_WHY="$addr: it has no fields"; return 1; }
  mapfile -t FEED_REQ < <(jq -r '.required[]' "$out")
  mapfile -t FEED_KEY < <(jq -r '(."x-anfs-key" // [])[]' "$out")
  for a in "${FEED_KEY[@]}"; do
    [[ " ${FEED_REQ[*]} " == *" $a "* ]] ||
      { FEED_WHY="$addr: x-anfs-key names $a, which it does not require (a key is always there)"; return 1; }
  done
  return 0
}

anfs_feed_db() {
  anfs_path_reply feeds cache || return 70
  mkdir -p -- "${REPLY%/*}" || return 1
}

anfs_feed_table() { REPLY="${1//[-.]/_}"; }

# sqlite3 on the database, the SQL on stdin; a statement that fails stops it (what it began is
# rolled back)
_feed_sql() {
  local db="$1"
  shift
  sqlite3 -bail -batch -cmd '.timeout 15000' "$@" "$db"
}

_FEED_META_DDL="CREATE TABLE IF NOT EXISTS _feeds(name TEXT PRIMARY KEY, table_name TEXT UNIQUE, schema TEXT,
  schema_version TEXT, source TEXT, etag TEXT, rows INTEGER, loaded_at TEXT, checked_at TEXT, status TEXT,
  error TEXT, seconds REAL);"

# _feeds' rows, a line each, US-separated: name table_name schema rows loaded_at checked_at status
# error etag source seconds (nothing when there is no database yet)
anfs_feed_meta() {
  local db
  anfs_feed_db || return 1
  db="$REPLY"
  [[ -f "$db" ]] || return 0
  _feed_sql "$db" -separator $'\x1f' -newline $'\n' <<< "$_FEED_META_DDL
SELECT name, table_name, coalesce(schema, ''), coalesce(rows, ''), coalesce(loaded_at, ''),
  coalesce(checked_at, ''), coalesce(status, ''), replace(coalesce(error, ''), char(10), ' '),
  coalesce(etag, ''), coalesce(source, ''), coalesce(seconds, '') FROM _feeds ORDER BY name;"
}

# The first findings of a row check, a line each: the row (its key's values) and what is wrong
_feed_findings() {
  local rows="$1" i p m k=0 at n
  for i in "${!ANFS_SCHEMA_F_PATH[@]}"; do
    [[ "${ANFS_SCHEMA_F_LEVEL[$i]}" == error ]] || continue
    p="${ANFS_SCHEMA_F_PATH[$i]}" m="${ANFS_SCHEMA_F_MSG[$i]}"
    if [[ "$p" =~ ^rows\[([0-9]+)\](.*)$ ]]; then
      n="${BASH_REMATCH[1]}" p="${BASH_REMATCH[2]#.}"
      at=$(jq -r --argjson n "$n" '.[$n] as $r | ($ARGS.positional | map($r[.] // "" | tostring) | join("/")) as $k |
        if ($k | gsub("/"; "")) == "" then "row \($n + 1)" else $k end' "$rows" --args "${FEED_KEY[@]}" 2>/dev/null) ||
        at="row $(( n + 1 ))"
      p="$at${p:+ $p}"
    fi
    printf '%s %s\n' "$p" "$m"
    k=$(( k + 1 ))
    (( k < 3 )) || break
  done
}

# A check that loaded nothing (unchanged or failed): _feeds' entry only, the rows as they were
_feed_mark() {
  local db="$1" id="$2" table="$3" status="$4" error="${5:-}" qi qt qs qe qn qsrc qsch
  _feed_q "$id"; qi="$REPLY"; _feed_q "$table"; qt="$REPLY"; _feed_q "$status"; qs="$REPLY"
  _feed_qn "$error"; qe="$REPLY"; _feed_q "$(_feed_now)"; qn="$REPLY"; _feed_qn "$FEED_SOURCE"; qsrc="$REPLY"
  _feed_qn "$FEED_SCHEMA"; qsch="$REPLY"
  _feed_sql "$db" >/dev/null <<< "$_FEED_META_DDL
INSERT INTO _feeds(name, table_name, schema, source, checked_at, status, error) VALUES($qi, $qt, $qsch, $qsrc, $qn, $qs, $qe)
  ON CONFLICT(name) DO UPDATE SET checked_at = excluded.checked_at, status = excluded.status, error = excluded.error;"
}

# A refresh that loaded nothing: _feeds says why, the work goes, the row is failed
_feed_refused() {
  _feed_mark "$_FR_DB" "$_FR_ID" "$_FR_TABLE" failed "$1" 2>/dev/null || true
  [[ -z "$_FR_WORK" ]] || rm -rf -- "$_FR_WORK"
  anfs_change "$_FR_ID" update failed "$1"
  return 1
}

anfs_feed_refresh_one() {
  local spec="$1" rc=0 err etag="" n t0 secs why="" owner bad
  _FR_DB="" _FR_ID="" _FR_TABLE="" _FR_WORK=""
  if ! anfs_feed_find "$spec"; then
    anfs_change "$spec" update failed "$FEED_WHY"
    return 1
  fi
  local id="$FEED_ID" dir="$FEED_DIR" table
  anfs_feed_table "$FEED_NAME"; table="$REPLY"
  if ! anfs_feed_read "$dir" || [[ -z "$FEED_SCHEMA" ]]; then
    anfs_change "$id" update failed "its $FEED_MANIFEST cannot be read, or names no schema:"
    return 1
  fi
  if [[ ! -x "$dir/$FEED_FETCH" ]]; then
    anfs_change "$id" update failed "it has no executable $FEED_FETCH"
    return 1
  fi
  if anfs_dry_run; then
    anfs_change "$id" update plan "run its $FEED_FETCH, check its rows against $FEED_SCHEMA, load the table $table"
    return 0
  fi
  command -v sqlite3 >/dev/null 2>&1 || { anfs_change "$id" update failed "sqlite3 is not installed"; return 1; }
  anfs_feed_db || { anfs_change "$id" update failed "no place for the feeds database"; return 1; }
  _FR_DB="$REPLY" _FR_ID="$id" _FR_TABLE="$table"
  _FR_WORK=$(mktemp -d "${TMPDIR:-/tmp}/anfs-feed.XXXXXX") || { _FR_WORK=""; anfs_change "$id" update failed "no temporary directory"; return 1; }
  local work="$_FR_WORK"
  owner=""
  if [[ -f "$_FR_DB" ]]; then
    _feed_q "$table"
    owner=$(_feed_sql "$_FR_DB" <<< "$_FEED_META_DDL SELECT name FROM _feeds WHERE table_name = $REPLY;") || owner=""
    _feed_q "$id"
    etag=$(_feed_sql "$_FR_DB" <<< "$_FEED_META_DDL SELECT coalesce(etag, '') FROM _feeds WHERE name = $REPLY;") || etag=""
  fi
  # a table another feed's (two names that differ only in - and _): refused, theirs untouched
  if [[ -n "$owner" && "$owner" != "$id" ]]; then
    rm -rf -- "$work"
    anfs_change "$id" update failed "its table $table is $owner's"
    return 1
  fi
  anfs_feed_schema "$FEED_SCHEMA" "$work/schema.json" || { _feed_refused "$FEED_WHY"; return 1; }
  t0=$EPOCHREALTIME
  mkdir -p -- "$work/run"
  ( cd -- "$work/run" &&
    ANFS_FEED="$id" ANFS_FEED_DIR="$dir" ANFS_FEED_LIB="$_FEED_LIB_DIR/feed-fetch.sh" ANFS_FEED_ETAG="$etag" \
      ANFS_FEED_WORK="$work/run" exec "$dir/$FEED_FETCH" ) < /dev/null > "$work/rows.jsonl" 2> "$work/stderr" || rc=$?
  err=$(grep -v '^[[:space:]]*$' "$work/stderr" 2>/dev/null | tail -n 1) || err=""
  anfs_debug "feed $id: its fetch exited $rc${err:+: $err}"
  if (( rc == 3 )); then
    _feed_mark "$_FR_DB" "$id" "$table" unchanged 2>/dev/null || true
    rm -rf -- "$work"
    anfs_change "$id" keep done "not changed since its last load"
    return 0
  fi
  (( rc == 0 )) || { _feed_refused "its $FEED_FETCH failed (exit $rc)${err:+: $err}; the last load stands"; return 1; }
  # the rows as one list, each line a JSON object
  if ! jq -e -s 'all(type == "object")' "$work/rows.jsonl" > /dev/null 2>&1 ||
    ! jq -s -c . "$work/rows.jsonl" > "$work/rows.json" 2>/dev/null; then
    _feed_refused "its $FEED_FETCH printed a line that is not a JSON object; the last load stands"
    return 1
  fi
  n=$(jq 'length' "$work/rows.json")
  (( n > 0 )) || { _feed_refused "its $FEED_FETCH printed no rows; the last load stands"; return 1; }
  jq '{type: "array", items: .}' "$work/schema.json" > "$work/rows.schema.json"
  anfs_schema_check "$work/rows.schema.json" "$work/rows.json" . rows ||
    { _feed_refused "its rows cannot be checked: ${ANFS_SCHEMA_F_MSG[0]:-}; the last load stands"; return 1; }
  bad=$(_feed_findings "$work/rows.json")
  if [[ -n "$bad" ]]; then
    local count=0 i
    for i in "${!ANFS_SCHEMA_F_LEVEL[@]}"; do [[ "${ANFS_SCHEMA_F_LEVEL[$i]}" != error ]] || count=$(( count + 1 )); done
    _feed_refused "$count of its values are not $FEED_SCHEMA's, the first: ${bad//$'\n'/; }; the last load stands"
    return 1
  fi
  if (( ${#FEED_KEY[@]} )); then
    why=$(jq -r '. as $rows | $ARGS.positional as $k | [$rows[] | [.[$k[]]] | tojson] | group_by(.) |
      map(select(length > 1)) | (first // empty) | first | fromjson | map(tostring) | join("/")' \
      "$work/rows.json" --args "${FEED_KEY[@]}" 2>/dev/null) || why=""
    [[ -z "$why" ]] || { _feed_refused "two of its rows are $why (its key: ${FEED_KEY[*]}); the last load stands"; return 1; }
  fi
  etag=""
  [[ ! -f "$work/run/etag" ]] || etag=$(head -n 1 "$work/run/etag")
  # the load: the table made again from the schema, its rows, _feeds' entry; one transaction
  local cols sel
  _feed_columns; cols="$_FC_COLS" sel="$_FC_SEL"
  secs=$(awk -v a="$t0" -v b="$EPOCHREALTIME" 'BEGIN { printf "%.1f", b - a }')
  local qi qrf qt qs qsv qsrc qe qn
  _feed_q "$id"; qi="$REPLY"; _feed_q "$work/rows.json"; qrf="$REPLY"; _feed_q "$table"; qt="$REPLY"
  _feed_q "$FEED_SCHEMA"; qs="$REPLY"; _feed_qn "$FEED_SCHEMA_VERSION"; qsv="$REPLY"; _feed_qn "$FEED_SOURCE"; qsrc="$REPLY"
  _feed_qn "$etag"; qe="$REPLY"; _feed_q "$(_feed_now)"; qn="$REPLY"
  if ! err=$(_feed_sql "$_FR_DB" 2>&1 >/dev/null <<EOF
$_FEED_META_DDL
BEGIN IMMEDIATE;
DROP TABLE IF EXISTS "$table";
CREATE TABLE "$table"($cols);
INSERT INTO "$table" SELECT $sel FROM json_each(readfile($qrf));
INSERT INTO _feeds(name, table_name, schema, schema_version, source, etag, rows, loaded_at, checked_at, status, error, seconds)
  VALUES($qi, $qt, $qs, $qsv, $qsrc, $qe, $n, $qn, $qn, 'loaded', NULL, $secs)
  ON CONFLICT(name) DO UPDATE SET table_name = excluded.table_name, schema = excluded.schema,
    schema_version = excluded.schema_version, source = excluded.source, etag = excluded.etag, rows = excluded.rows,
    loaded_at = excluded.loaded_at, checked_at = excluded.checked_at, status = 'loaded', error = NULL,
    seconds = excluded.seconds;
COMMIT;
EOF
  ); then
    _feed_refused "its rows could not be loaded: ${err%%$'\n'*}; the last load stands"
    return 1
  fi
  rm -rf -- "$work"
  secs=$(awk -v a="$t0" -v b="$EPOCHREALTIME" 'BEGIN { printf "%.1f", b - a }')
  anfs_change "$id" update done "$n rows into $table ($FEED_SCHEMA), ${secs}s"
}

# The table's columns from FEED_COLS, FEED_REQ and FEED_KEY (anfs_feed_schema's): _FC_COLS the
# CREATE TABLE's list (the primary key last), _FC_SEL the select list of a row from json_each's
# value, _FC_NAMES the columns' names (quoted), _FC_SET an upsert's SET (each column but the key's:
# its new value, or the one it had when a row leaves it out)
_feed_columns() {
  local c name type sqlt key=""
  _FC_COLS="" _FC_SEL="" _FC_NAMES="" _FC_SET=""
  for c in "${FEED_COLS[@]}"; do
    name="${c%%$'\t'*}" type="${c#*$'\t'}"
    case "$type" in
      integer|boolean) sqlt=INTEGER ;; number) sqlt=REAL ;; *) sqlt=TEXT ;;
    esac
    [[ " ${FEED_REQ[*]} " != *" $name "* ]] || sqlt+=" NOT NULL"
    _FC_COLS+="${_FC_COLS:+, }\"$name\" $sqlt"
    _FC_SEL+="${_FC_SEL:+, }json_extract(value, '\$.\"$name\"')"
    _FC_NAMES+="${_FC_NAMES:+, }\"$name\""
    [[ " ${FEED_KEY[*]} " == *" $name "* ]] ||
      _FC_SET+="${_FC_SET:+, }\"$name\" = coalesce(excluded.\"$name\", \"$name\")"
  done
  for c in "${FEED_KEY[@]}"; do key+="${key:+, }\"$c\""; done
  [[ -z "$key" ]] || _FC_COLS+=", PRIMARY KEY($key)"
}

# Rows a tool's own searches bring, into a table of its own in the feeds database, by the schema
# <address> (no feed's fetch: a listing that cannot be fetched whole, psm search's skills_sh):
# every row checked against it (none put in when one is not its), the table made from its fields
# when it is missing or its columns are not the schema's any more (a cache: its rows go with it),
# then each row put in by its key (x-anfs-key: required here), a field a row leaves out keeping
# the value it had; one transaction. The table is the caller's alone: one a feed loads (_feeds
# names it) is refused, and anfs feed refresh never touches it. <rows>: a file of one JSON array
# of objects. 1 with FEED_WHY. Usage: anfs_feed_upsert <table> <address> <rows>
anfs_feed_upsert() {
  local table="$1" addr="$2" rows="$3" db work n bad owner ddl have qt qrf err make="" key="" c act
  FEED_WHY=""
  [[ "$table" =~ ^[a-z][a-z0-9_]*$ ]] ||
    { FEED_WHY="$table: a table's name is a-z, 0-9 and _, a letter first"; return 1; }
  command -v sqlite3 >/dev/null 2>&1 || { FEED_WHY="sqlite3 is not installed"; return 1; }
  if ! n=$(jq -e 'if type == "array" and all(type == "object") then length else error("no list") end' "$rows" 2>/dev/null); then
    FEED_WHY="the rows are not one JSON list of objects"
    return 1
  fi
  (( n > 0 )) || return 0
  anfs_feed_db || { FEED_WHY="no place for the feeds database"; return 1; }
  db="$REPLY"
  work=$(mktemp -d "${TMPDIR:-/tmp}/anfs-feed.XXXXXX") || { FEED_WHY="no temporary directory"; return 1; }
  if ! anfs_feed_schema "$addr" "$work/schema.json"; then rm -rf -- "$work"; return 1; fi
  if (( ${#FEED_KEY[@]} == 0 )); then
    rm -rf -- "$work"
    FEED_WHY="$addr: it names no key (x-anfs-key), so a row cannot be put in by it"
    return 1
  fi
  jq '{type: "array", items: .}' "$work/schema.json" > "$work/rows.schema.json"
  if ! anfs_schema_check "$work/rows.schema.json" "$rows" . rows; then
    rm -rf -- "$work"
    FEED_WHY="the rows cannot be checked: ${ANFS_SCHEMA_F_MSG[0]:-}"
    return 1
  fi
  bad=$(_feed_findings "$rows")
  rm -rf -- "$work"
  [[ -z "$bad" ]] || { FEED_WHY="a row is not $addr's: ${bad//$'\n'/; }"; return 1; }
  _feed_q "$table"; qt="$REPLY"
  owner=$(_feed_sql "$db" <<< "$_FEED_META_DDL SELECT name FROM _feeds WHERE table_name = $qt;") || owner=""
  [[ -z "$owner" ]] || { FEED_WHY="the table $table is the feed $owner's"; return 1; }
  _feed_columns
  ddl="CREATE TABLE \"$table\"($_FC_COLS)"
  have=$(_feed_sql "$db" <<< "SELECT coalesce(sql, '') FROM sqlite_master WHERE type = 'table' AND name = $qt;") || have=""
  [[ "$have" == "$ddl" ]] || make="DROP TABLE IF EXISTS \"$table\";"$'\n'"$ddl;"
  for c in "${FEED_KEY[@]}"; do key+="${key:+, }\"$c\""; done
  act=NOTHING
  [[ -z "$_FC_SET" ]] || act="UPDATE SET $_FC_SET"
  _feed_q "$rows"; qrf="$REPLY"
  if ! err=$(_feed_sql "$db" 2>&1 >/dev/null <<EOF
BEGIN IMMEDIATE;
$make
INSERT INTO "$table"($_FC_NAMES) SELECT $_FC_SEL FROM json_each(readfile($qrf)) WHERE true
  ON CONFLICT($key) DO $act;
COMMIT;
EOF
  ); then
    FEED_WHY="the rows could not be put in $table: ${err%%$'\n'*}"
    return 1
  fi
}

# Drop a feed's table and its _feeds entry (anfs feed remove); 0 when there was none
anfs_feed_drop() {
  local id="$1" table="$2" db qi
  anfs_feed_db || return 1
  db="$REPLY"
  [[ -f "$db" ]] || return 0
  _feed_q "$id"; qi="$REPLY"
  _feed_sql "$db" >/dev/null <<< "$_FEED_META_DDL
BEGIN IMMEDIATE;
DROP TABLE IF EXISTS \"$table\";
DELETE FROM _feeds WHERE name = $qi;
COMMIT;"
}

# The fetch a new feed starts with (anfs feed create): a GET of one JSON document, its rows by a
# jq program, to fill in
anfs_feed_fetch_template() {
  cat <<'EOF'
#!/usr/bin/env bash
# This feed's fetch (anfs feed refresh runs it; anfs's lib/anfs/feed-fetch.sh says what it is
# given): one JSON object per row on stdout, each its schema's fields (one it does not know left
# out, never null); exit 3 when nothing changed since the last load.
set -euo pipefail
# shellcheck source=/dev/null
source "$ANFS_FEED_LIB"

# To fill in: the list's URL (one document; pages a Link header follows: anfs_feed_pages), and the
# jq program that makes a row of each thing in it
anfs_feed_get "https://example.com/api/list.json" || exit
jq -c '.[] | {id: .id, name: .name} | with_entries(select(.value != null))' "$REPLY"
EOF
}
