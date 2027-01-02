#!/usr/bin/env bash
# shellcheck disable=SC2034 # the globals are index.sh's and records.sh's
# The records' tables of dsm's index, generated from the schemas (spigot, 43zj1tmiuo Q13): no
# front matter is kept as JSON. Sourced by index.sh.
#
#   records                  every record (index.sh): its path, type, kind, id, name, title,
#                            created_at, updated_at, blob and commit sha
#   items, documents         a table per schema type the store's records are of: its id, then every
#                            field the type declares as a column, as written (text); a list field
#                            its <field>_count (0 for [], NULL when the record has none)
#   <kind>s                  a table per kind for the fields the schema gives that kind alone
#                            (x-anfs-kinds of one kind: reports, units, features, ...)
#   <owner>_<field>          a list field's entries (<owner>_id, <value>, position: item_blocked_by's
#                            blocked_by_id; document_items' item_id; item_tags' value), a map's
#                            (<owner>_id, key, value: item_generated), a list of maps'
#                            (<owner>_id, position, key, value: item_verified, item_refs; an entry
#                            that is no map its value alone, key NULL)
#   x_keys                   the keys the type does not declare: OKF's extension keys (x-...), kept
#                            as OKF asks of a producer, and any other (a fail of validate, which
#                            reads the fields from here): record_id, key, position (NULL: a value,
#                            not a list), value
#   record_fields            a view: each record's fields as one JSON object, built from the
#                            tables above (dsm show's and list's fields, --where's rows)
#
# A new kind or field is a table or a column, never code: the tables are the store's schemas'
# (its store.yml's schemas: and the core, composed, its additions merged: schema/catalog.sh,
# reflect.sh), and the index keeps each schema's address, path and content hash (_idx_types_key,
# its internal_metadata types), its tables' key the hash of the types they are made from
# (_idx_schema_key), so a change of a schema builds it again, and a change of one the store does
# not read does not. The spec (the tables, their columns, the SQL) is kept in dsm's cache under
# that hash: a read composes nothing.

# The schema types the store's records are of (the kinds register's quire:, records.sh, and the
# store's schemas' types: SCH_TYPE_HASH, _sch_load's), into REPLY
# (space-separated, sorted)
_idx_schema_types() {
  local t q
  local -A seen=()
  _rec_types
  for t in "${REC_TYPES[@]}"; do
    q="${REC_QUIRE[$t]:-}" q="${q%%/*}"
    [[ -z "$q" ]] || seen[$q]=1
  done
  # and every type of the store's schemas (their records are loaded whatever keeps them:
  # _rec_declared, 1o6wghg85q)
  for t in "${!SCH_TYPE_HASH[@]}"; do seen[$t]=1; done
  REPLY=$(printf '%s\n' "${!seen[@]}" | sort | tr '\n' ' ')
  REPLY="${REPLY% }"
}

# The hash of what the records' tables are generated from, into REPLY: the index's schema, the
# types, the content hashes of the schemas each is made of and what the store adds to them; ""
# when the schemas cannot be read
_IDX_SKEY_FOR="" _IDX_SKEY=""
_idx_schema_key() {
  local t types
  if [[ -n "$_IDX_SKEY_FOR" && "$_IDX_SKEY_FOR" == "$FMT_SRC" ]]; then REPLY="$_IDX_SKEY"; return 0; fi
  REPLY=""
  _sch_load "$FMT_SRC" 2>/dev/null || return 0
  _idx_schema_types; types="$REPLY"
  REPLY=$({ printf '%s\n%s\n%s\n' "$IDX_SCHEMA" "$types" "$SCH_ENTRIES"
    for t in $types; do printf '%s %s\n' "$t" "${SCH_TYPE_HASH[$t]:-}"; done; } | git hash-object --stdin 2>/dev/null)
  REPLY="${REPLY:0:16}"
  _IDX_SKEY_FOR="$FMT_SRC" _IDX_SKEY="$REPLY"
}

# The spec of the records' tables into IDX_SPEC (JSON): from dsm's cache under the hash
# (_idx_schema_key), else made from the schemas (dsm_schema_load: the store's additions merged) and
# kept there. 1 (the reason on stderr) when the schemas cannot be read
# shellcheck disable=SC2016
_IDX_SPEC_JQ='
def res($defs): if type == "object" and .["$ref"] != null
  then ($defs[.["$ref"] | sub("^#/\\$defs/"; "")] // {}) + del(.["$ref"]) else . end;
def alts($defs): [(.oneOf // .anyOf // [])[] | res($defs)];
def isobj($defs): (.type == "object") or ([alts($defs)[] | .type == "object"] | any);
# a field: s a value, l a list of values, o a list of maps, m a map
def class($defs): res($defs) as $p
  | if $p.type == "array" then (if ($p.items // {} | res($defs) | isobj($defs)) then "o" else "l" end)
    elif $p.type == "object" then "m"
    elif ([$p | alts($defs)[] | .type == "array"] | any) then
      ([$p | alts($defs)[] | select(.type == "array") | .items // {} | res($defs) | isobj($defs)] | if any then "o" else "l" end)
    elif ([$p | alts($defs)[] | .type == "object"] | any) then "m"
    else "s" end;
def plural: if test("s$") then . elif test("[^aeiou]y$") then sub("y$"; "ies") elif test("(ch|sh|x)$") then . + "es" else . + "s" end;
def reserved: ["records", "record_links", "record_changes", "record_fields", "docs", "attachments", "questions",
  "notices", "notice_responses", "repos", "commits", "commit_items", "commit_trailers", "branches", "branch_records",
  "events", "links", "bad_refs", "internal_metadata", "x_keys", "items", "documents"];
# a list field entries table and its value column: <owner>_<field> (a list of ids: <field less _ids>,
# plural, its column <that>_id: item_blocked_by.blocked_by_id, document_items.item_id)
def child($owner; $f; $c):
  if $c == "l" and ($f | test("_ids$")) then ($f | sub("_ids$"; "")) as $b
    | {t: ($owner + "_" + (if ($b | test("(_by|ed)$")) then $b else ($b | plural) end)), v: ($b + "_id")}
  else {t: ($owner + "_" + $f), v: "value"} end;
def table($name; $sing; $fields; $defs; $props):
  {name: $name, sing: $sing,
   cols: [$fields[] | select(. != "id") | . as $f | ($props[$f] | class($defs)) as $c
     | if $c == "s" then {f: $f, c: $f, k: "s"} else {f: $f, c: ($f + "_count"), k: "n", cl: $c} end],
   children: [$fields[] | select(. != "id") | . as $f | ($props[$f] | class($defs)) as $c | select($c != "s")
     | child($sing; $f; $c) + {f: $f, k: $c}]};
. as $in
| [$in.types[] | . as $ty | $in.schemas[$ty] as $s | ($s["$defs"] // {}) as $defs | ($s.properties // {}) as $props
   | ($in.kinds[$ty] // []) as $kinds
   | ($props | keys_unsorted) as $all
   # a field of one kind alone is that kind table s; the others (every kind s, or several) the type s
   | [$all[] | select((($props[.]["x-anfs-kinds"] // []) | length) != 1)] as $tf
   | {type: $ty, declared: $all, table: (table($ty | plural; $ty; $tf; $defs; $props) + {main: true}),
      kinds: [$kinds[] | . as $k | [$all[] | select(($props[.]["x-anfs-kinds"] // []) == [$k])] as $kf
        | select(($kf | length) > 0)
        | ($k | plural) as $n | (if ([$n] | inside(reserved)) then $ty + "_" + $n else $n end) as $n
        | {kind: $k, table: table($n; $k; $kf; $defs; $props)}]}]
| {types: .}
# every table, its key column and its columns in order (the import files), and its DDL
| .tables = [.types[] | (.table, .kinds[].table) | . as $t
    | {name: .name, key: "id", cols: (["id"] + [.cols[].c])},
      (.children[] | {name: .t, key: ($t.sing + "_id"),
        cols: (if .k == "l" then [$t.sing + "_id", .v, "position"] elif .k == "m" then [$t.sing + "_id", "key", "value"]
               else [$t.sing + "_id", "position", "key", "value"] end)})]
  + [{name: "x_keys", key: "record_id", cols: ["record_id", "key", "position", "value"]}]
'

_idx_schema_spec() {
  local key f types t rc=0 schemas='{}' kinds='{}'
  [[ -z "${IDX_SPEC:-}" || "${_IDX_SPEC_KEY:-}" != "$FMT_SRC" ]] || return 0
  _idx_schema_key; key="$REPLY"
  f="$ANFS_DSM_CACHE_HOME/schema-$key.json" _IDX_SPEC_FILE=""
  [[ -z "$key" ]] || _IDX_SPEC_FILE="$f"
  if [[ -n "$key" && -s "$f" ]]; then
    IDX_SPEC=$(<"$f") _IDX_SPEC_KEY="$FMT_SRC"
    return 0
  fi
  _idx_schema_types; types="$REPLY"
  for t in $types; do
    DSM_SCHEMA_STORE="$FMT_SRC"
    dsm_schema_load "$t" "$FMT_SRC" || rc=$?
    (( rc == 0 )) || { anfs_warn "dsm index: ${DSM_SCHEMA_WHY:-the schemas could not be read}: the records' tables are the schemas'"; return 1; }
    # the schemas by stdin, never as arguments (ARG_MAX)
    schemas=$(printf '%s\n%s\n' "$schemas" "${DS_SCHEMA[$t]}" | jq -c -s --arg t "$t" '.[0] + {($t): .[1]}')
    dsm_schema_kinds "$t"
    kinds=$(jq -c --arg t "$t" --arg k "$REPLY" '. + {($t): ($k | split(" ") | map(select(. != "")))}' <<< "$kinds")
  done
  IDX_SPEC=$(printf '%s\n%s\n' "$schemas" "$kinds" | jq -c -s --arg t "$types" \
    '{types: ($t | split(" ") | map(select(. != ""))), schemas: .[0], kinds: .[1]}' | jq -c "$_IDX_SPEC_JQ") || {
    anfs_warn "dsm index: the records' tables could not be made from the schemas"; return 1; }
  _IDX_SPEC_KEY="$FMT_SRC"
  if [[ -n "$key" ]] && mkdir -p -- "$ANFS_DSM_CACHE_HOME" 2>/dev/null; then
    printf '%s\n' "$IDX_SPEC" > "$f.$$" 2>/dev/null && mv -f -- "$f.$$" "$f" 2>/dev/null
    rm -f -- "$f.$$"
  fi
  return 0
}

# The records' tables' DDL (their indexes: the keys, and the columns filtered on: kind, state,
# unit_id, name) and the record_fields view, from IDX_SPEC
# shellcheck disable=SC2016
_IDX_DDL_JQ='
def q: "\"" + gsub("\""; "\"\"") + "\"";
def sq: "\u0027" + gsub("\u0027"; "\u0027\u0027") + "\u0027";
# one record s fields as a JSON object, from its table <a> (alias) and the children
def pairs_of($t; $a):
  [($t.cols[] | select(.k == "s") | "\(.f | sq), \($a).\(.c | q)",
     # the record s id (its key), after its type, as the front matter has it first
     (select(.f == "type" and ($t.main // false)) | "\u0027id\u0027, \($a).\"id\"")),
   ($t.children[] | . as $c
     | if .k == "l" then
         "\(.f | sq), CASE WHEN \($a).\((.f + "_count") | q) IS NULL THEN NULL ELSE json((SELECT json_group_array(x.\(.v | q)) FROM (SELECT * FROM \(.t | q) WHERE \(($t.sing + "_id") | q) = \($a).\"id\" ORDER BY position) x)) END"
       elif .k == "m" then
         "\(.f | sq), CASE WHEN \($a).\((.f + "_count") | q) IS NULL THEN NULL ELSE json((SELECT json_group_object(x.key, x.value) FROM \(.t | q) x WHERE x.\(($t.sing + "_id") | q) = \($a).\"id\")) END"
       else
         "\(.f | sq), CASE WHEN \($a).\((.f + "_count") | q) IS NULL THEN NULL ELSE json((SELECT json_group_array(json(o)) FROM (SELECT CASE WHEN count(x.key) = 0 THEN json_quote(max(x.value)) ELSE json_group_object(x.key, x.value) END AS o FROM \(.t | q) x WHERE x.\(($t.sing + "_id") | q) = \($a).\"id\" GROUP BY x.position ORDER BY x.position))) END"
       end)];
# a JSON object of pairs, patched onto <base>: json_object takes at most 127 arguments, so 50
# pairs at a time
def patch($base; $ps): reduce ([range(0; $ps | length; 50)] | .[]) as $i ($base;
  "json_patch(" + . + ", json_object(\n    " + ($ps[$i:$i + 50] | join(",\n    ")) + "))");
.types as $types
| [(.tables[] | . as $t
    | "CREATE TABLE \(.name | q)(" + ([.cols[] | q + (if . == $t.key and $t.key == "id" then " TEXT PRIMARY KEY" elif . == "position" then " INTEGER" else " TEXT" end)] | join(", ")) + ");",
      "CREATE INDEX \(("index_" + .name + "_on_" + .key) | q) ON \(.name | q)(\(.key | q));",
      (.cols[] | select(. == "kind" or . == "state" or . == "unit_id" or . == "name" or (. | test("^(blocked_by|item|unit)_id$")))
        | select(. != $t.key) | "CREATE INDEX \(("index_" + $t.name + "_on_" + .) | q) ON \($t.name | q)(\(. | q));")),
   "CREATE INDEX \"index_x_keys_on_key\" ON \"x_keys\"(\"key\");",
   ("CREATE VIEW \"record_fields\"(path, fields) AS\n" + ([$types[] | . as $ty
     | "SELECT r.path, json_patch(" + (reduce ([$ty.kinds[] | pairs_of(.table; "k_" + .kind)] | .[]) as $ps
           (patch("\u0027{}\u0027"; pairs_of($ty.table; "t")); patch(.; $ps)))
       + ", coalesce((SELECT json_group_object(key, CASE WHEN n = 1 AND p IS NULL THEN v ELSE json(a) END) FROM (SELECT key, count(*) AS n, max(position) AS p, max(value) AS v, json_group_array(value) AS a FROM (SELECT * FROM x_keys WHERE record_id = r.id ORDER BY position) GROUP BY key)), \u0027{}\u0027))\n"
       + "FROM records r JOIN \(($ty.table.name) | q) t ON t.\"id\" = r.id"
       + ([$ty.kinds[] | " LEFT JOIN \(.table.name | q) \("k_" + .kind | q) ON \("k_" + .kind | q).\"id\" = r.id"] | join(""))]
     | join("\nUNION ALL\n") | if . == "" then "SELECT NULL, NULL WHERE 0" else . end) + ";")]
| join("\n")
'
_idx_schema_ddl() {
  jq -r "$_IDX_DDL_JQ" <<< "$IDX_SPEC"
}

# The SQL deleting the records' table rows of the records at the paths of temp table chg (before
# records' own rows go), or of every record (<all>)
_idx_schema_deletes() {
  local all="${1:-}"
  jq -r --arg all "$all" '.tables[] | "DELETE FROM \"\(.name)\"" + (if $all == "" then " WHERE \"\(.key)\" IN (SELECT id FROM records WHERE path IN (SELECT path FROM chg))" else "" end) + ";"' <<< "$IDX_SPEC"
}

# The jq function emitting a record's rows of the tables (rows($id; $kind; $fm; $qtype): each
# "<table>US<column values>..."), for records.sh's _idx_records_script, into REPLY
_idx_schema_rows_jq() {
  REPLY='
def unq: if type == "string" and (test("^\".*\"$") or test("^\u0027.*\u0027$")) then .[1:-1] else . end;
def words: if . == null then [] elif type == "array" then map(tostring) else [tostring | gsub("^\\s+|\\s+$"; "")] | map(select(. != "")) end;
def scal: if . == null then "" elif type == "array" then map(tostring) | join(", ") else tostring end;
# a map s pairs from how the front matter reader gives it: "{k: v, k2: v2}" (flow, or a list s map
# entry, its brace not closed), else "k: v k2: v2" (a block map s lines joined)
def pairs: tostring | gsub("^\\s+|\\s+$"; "") as $s
  | if ($s | startswith("{")) then ($s | sub("^\\{"; "") | sub("\\}$"; "") | [splits(",\\s*")]
      | map(select(test("^[A-Za-z0-9_-]+:")) | capture("^(?<key>[A-Za-z0-9_-]+):\\s*(?<value>.*)$") | .value |= unq))
    elif ($s | test("^[A-Za-z0-9_-]+: ")) then [$s | scan("([A-Za-z0-9_-]+): (.*?)(?= [A-Za-z0-9_-]+: |$)") | {key: .[0], value: (.[1] | unq)}]
    else [] end;
def ismap: tostring | test("^\\{|^[A-Za-z0-9_-]+: ");
def trows($t; $id; $fm; $us):
  ([$t.name, $id] + [$t.cols[] | if .k == "s" then ($fm[.f] | scal) elif .cl == "m" then ($fm[.f] | if . == null then "" else (if type == "array" then .[0] else . end | pairs | length | tostring) end)
     else ($fm[.f] | if . == null then "" else words | length | tostring end) end] | join($us)),
  ($t.children[] | . as $c | ($fm[$c.f]) as $v | select($v != null)
    | if $c.k == "l" then ($v | words | to_entries[] | [$c.t, $id, .value, (.key | tostring)] | join($us))
      elif $c.k == "m" then ($v | if type == "array" then .[0] else . end | pairs[] | [$c.t, $id, .key, (.value | tostring)] | join($us))
      else ($v | words | to_entries[] | (.key | tostring) as $p | .value as $e
        | if ($e | ismap) and ($e | pairs | length) > 0 then ($e | pairs[] | [$c.t, $id, $p, .key, (.value | tostring)] | join($us))
          else [$c.t, $id, $p, "", $e] | join($us) end) end);
def rows($spec; $id; $kind; $fm; $qtype; $us):
  ($spec.types[] | select(.type == $qtype)) as $ty
  | trows($ty.table; $id; $fm; $us),
    ($ty.kinds[] | select(.kind == $kind) | trows(.table; $id; $fm; $us)),
    # every key the type does not declare: OKF extension keys (x-), and any other (a fail of
    # validate, which reads it from here)
    ($fm | to_entries[] | select(.key as $k | $ty.declared | index($k) | not) | .key as $k
      | if (.value | type) == "array" then (.value | to_entries[] | ["x_keys", $id, $k, (.key | tostring), (.value | tostring)] | join($us))
        else ["x_keys", $id, $k, "", (.value | scal)] | join($us) end);
'
}

# The SQL importing the rows file <file> (_idx_records_script's rows: a table's name first, each
# row ended by RS, a value's newlines GS) into the records' tables, split by table in <dir>: empty
# values NULL
_idx_schema_import() {
  local file="$1" dir="$2" t
  while IFS= read -r t; do : > "$dir/q_$t"; done < <(jq -r '.tables[].name' <<< "$IDX_SPEC")
  awk -v RS=$'\x1e' -v US=$'\x1f' -v D="$dir" '
    { n = index($0, US); if (n == 0) next; t = substr($0, 1, n - 1); printf "%s%s", substr($0, n + 1), "\036" > (D "/q_" t) }' "$file"
  jq -r --arg dir "$dir" '.tables[] | .name as $n
    | "CREATE TEMP TABLE \"qi_\($n)\"(\([.cols[] | "\"\(.)\""] | join(", ")));",
      ".import --ascii \u0027\($dir)/q_\($n)\u0027 \"qi_\($n)\"",
      "INSERT OR REPLACE INTO \"\($n)\" SELECT \([.cols[] | if . == "position" then "CAST(NULLIF(\"\(.)\", \u0027\u0027) AS INTEGER)" else "replace(NULLIF(\"\(.)\", \u0027\u0027), char(29), char(10))" end] | join(", ")) FROM \"qi_\($n)\";",
      "DROP TABLE \"qi_\($n)\";"' <<< "$IDX_SPEC" | _idx_ascii_rs "$RS"
}

# Where a field of schema type <qtype> is kept (IDX_SPEC), into QL_TABLE (its table: the type's or
# its kind's), QL_CLASS (s a value, l a list, m a map, o a list of maps), QL_CHILD, QL_KEY (the
# child's column naming its record) and QL_VALUE (a list's value column): 1 when the type has no
# such field
declare -gA _IDX_SLOC=()
_idx_field_loc() {
  local q="$1" f="$2" line f2 rest
  QL_TABLE="" QL_CLASS="" QL_CHILD="" QL_KEY="" QL_VALUE=""
  _idx_schema_spec || return 1
  if [[ ${#_IDX_SLOC[@]} -eq 0 || "${_IDX_SLOC[.for]:-}" != "$_IDX_SPEC_KEY" ]]; then
    _IDX_SLOC=([.for]="$_IDX_SPEC_KEY")
    # the fields' places, kept beside the spec (<spec>.loc): a read runs no jq for them
    local locs=""
    [[ -z "${_IDX_SPEC_FILE:-}" || ! -s "$_IDX_SPEC_FILE.loc" ]] || locs=$(<"$_IDX_SPEC_FILE.loc")
    if [[ -z "$locs" ]]; then
      locs=$(jq -r '.types[] | .type as $q
        | (.table, .kinds[].table) as $t
        | ($t.cols[] | select(.k == "s") | [$q, .f, "\($t.name)\ts\t\t\t"] | join("\t")),
          ($t.children[] | [$q, .f, "\($t.name)\t\(.k)\t\(.t)\t\($t.sing)_id\t\(.v // "")"] | join("\t"))' <<< "$IDX_SPEC") || return 1
      if [[ -n "${_IDX_SPEC_FILE:-}" && -n "$locs" ]]; then
        printf '%s\n' "$locs" > "$_IDX_SPEC_FILE.loc.$$" 2>/dev/null && mv -f -- "$_IDX_SPEC_FILE.loc.$$" "$_IDX_SPEC_FILE.loc" 2>/dev/null
        rm -f -- "$_IDX_SPEC_FILE.loc.$$"
      fi
    fi
    while IFS=$'\t' read -r line f2 rest; do _IDX_SLOC[$line:$f2]="$rest"; done <<< "$locs"
  fi
  line="${_IDX_SLOC[$q:$f]:-}"
  [[ -n "$line" ]] || return 1
  IFS=$'\t' read -r QL_TABLE QL_CLASS QL_CHILD QL_KEY QL_VALUE <<< "$line"
}

# SQL of record <alias>'s (the records table) value of field <field>, its schema type <qtype>: a
# value's column, a list's or a map's JSON; NULL when the type has no such field. [schema]: the
# tables of that attached database's (search's). Into REPLY
_idx_field_sql() {
  local a="$1" q="$2" f="$3" s="${4:+$4.}"
  REPLY=NULL
  _idx_field_loc "$q" "$f" || return 0
  case "$QL_CLASS" in
    s) REPLY="(SELECT \"$f\" FROM $s\"$QL_TABLE\" WHERE id = $a.id)" ;;
    *) REPLY="json_extract((SELECT fields FROM ${s}record_fields WHERE path = $a.path), '\$.\"$f\"')" ;;
  esac
}

# SQL of whether record <alias> (the records table) has field <field> holding one of the SQL
# values <in> (a list: one of its entries; "": none, the field missing, empty or []), whatever its
# type; into REPLY
_idx_where_sql() {
  local a="$1" f="$2" in="$3" q out=""
  if [[ "$f" == id ]]; then
    if [[ -n "$in" ]]; then REPLY="($a.id IN ($in))"; else REPLY="(COALESCE($a.id, '') = '')"; fi
    return 0
  fi
  _idx_schema_spec || { REPLY=0; return 0; }
  for q in $(jq -r '.types[].type' <<< "$IDX_SPEC"); do
    _idx_field_loc "$q" "$f" || continue
    case "$QL_CLASS" in
      s) if [[ -n "$in" ]]; then out+="${out:+ OR }$a.id IN (SELECT id FROM \"$QL_TABLE\" WHERE \"$f\" IN ($in))"
         else out+="${out:+ OR }$a.id IN (SELECT id FROM \"$QL_TABLE\" WHERE COALESCE(\"$f\", '') <> '')"; fi ;;
      l) if [[ -n "$in" ]]; then out+="${out:+ OR }$a.id IN (SELECT \"$QL_KEY\" FROM \"$QL_CHILD\" WHERE \"$QL_VALUE\" IN ($in))"
         else out+="${out:+ OR }$a.id IN (SELECT id FROM \"$QL_TABLE\" WHERE \"${f}_count\" > 0)"; fi ;;
      *) if [[ -n "$in" ]]; then out+="${out:+ OR }$a.id IN (SELECT \"$QL_KEY\" FROM \"$QL_CHILD\" WHERE value IN ($in))"
         else out+="${out:+ OR }$a.id IN (SELECT id FROM \"$QL_TABLE\" WHERE \"${f}_count\" > 0)"; fi ;;
    esac
  done
  # a field no type declares: an extension key (x-), else none holds it
  if [[ -z "$out" && "$f" == x-* ]]; then
    if [[ -n "$in" ]]; then out="$a.id IN (SELECT record_id FROM x_keys WHERE key = '$f' AND value IN ($in))"
    else out="$a.id IN (SELECT record_id FROM x_keys WHERE key = '$f' AND COALESCE(value, '') <> '')"; fi
  fi
  if [[ -z "$in" ]]; then REPLY="NOT (${out:-0})"; else REPLY="(${out:-0})"; fi
}
