#!/usr/bin/env bash
# anfs: Quire by reflection (yardstick, anfs-6blnc Q1, Q2; crag, anfs-e1zqi, Q10, Q14, Q15): the one
# library every tool that keeps records in a document store reads them through, for their data:
# what a (type, kind) has (its fields, their values, the required ones, its references, its
# lifecycle, its capabilities) read at run time from Quire's schema, never a copy in a tool; a
# store's model over it (its quire.yml); the checks of a value, an assignment and a record. A tool
# keeps only its behaviour (what a capability does: wim's workflow and rollup, rsm's reports); a
# kind added to Quire needs no code here or in it. Its SDK twin is Anfs::Model (the sdk's model/).
#
# Quire is read through its command (`quire show <type> --json`, the quire package: the tool that
# sources this depends on it), never its files; a store's model is its `quire.yml` at the store's
# root (the key of each type it configures: item:, document:; words:). Nothing is cached across
# processes: each type is read once a process, on first use.
#
# LOADING
#   ANFS_QUIRE_STORE      the store's directory (its root: where its quire.yml is), the default of
#                         every load; set by the tool once it knows its store
#   anfs_quire_load <type> [store dir]
#                         Quire's type and the store's model over it, once a process (another
#                         store dir: read again). 69 when quire is missing, 1 no such type
#                         (ANFS_QUIRE_WHY). Fills the arrays below for <type>
#   anfs_quire_kind_type <kind> <type>...
#                         the type of those (in order, loaded as needed) that has the kind, into
#                         REPLY; 1 none (ANFS_QUIRE_WHY names the kinds there are)
#   anfs_quire_record_type <type value> <kind value> <type>...
#                         a record's (type, kind) as written, checked: REPLY its type, KIND its
#                         kind (an item's from its type's default when none: never; a record
#                         names both); 1 with ANFS_QUIRE_WHY (and ANFS_QUIRE_FIELD type or kind)
#
# REFLECTION (after anfs_quire_load <type>)
#   anfs_quire_kinds <type>                REPLY its kinds, space-separated
#   anfs_quire_fields <type> [kind]        REPLY its fields (those the kind has), in order
#   anfs_quire_has <type> <kind> <field>   whether the kind has the field (x-quire-kinds)
#   anfs_quire_required <type> [kind]      REPLY the required fields: the schema's (those the kind
#                         has), and those x-quire-required names the kind in
#   anfs_quire_attr <type> <field> <attr>  REPLY a field's attribute, "" none: type (string,
#                         integer, number, boolean, array, object, oneOf), items (an array's
#                         items' type), enum (space-separated), pattern, minimum, maximum,
#                         min_length, max_length, format (date-time, date), class (its association's
#                         class_name), target (the target's kind; @same: the record's own), many
#                         (true: a list of ids), external, polymorphic (true), inherit (the field
#                         it inherits through), kinds (x-quire-kinds), writer (x-quire-writer),
#                         required (x-quire-required: the kinds it is required on), description
#                         (its first sentence)
#   anfs_quire_refs <type> [kind]          REPLY the fields that reference a record of the store
#                         (an association, not external or polymorphic), space-separated
#   anfs_quire_capable <type> <capability> <kind>
#                         whether the kind has the capability (its kinds:)
#   anfs_quire_capability <type> <capability> <key>
#                         REPLY the capability's value at <key> (a dotted path: by.report; a list
#                         space-separated, a map JSON, none ""); 1 when the type has no such
#                         capability
#   anfs_quire_capability_json <type> <capability> [key]
#                         REPLY the capability's declaration (or its value at <key>) as JSON; 1
#                         when the type has no such capability (a list of objects: sections')
#   anfs_quire_generated_by <type> <kind>  REPLY the tool that writes the kind (generated's by:);
#                         1 when it is not generated
#   anfs_quire_lifecycle <type> <kind>     REPLY the field that holds the kind's lifecycle, QL_VALUES
#                         its values in order (space-separated); 1 none
#   anfs_quire_values <type> <kind> <field>
#                         REPLY the values the field may take, as the store applies them
#                         (space-separated): the kind's lifecycle's, the workflow's states (state:
#                         of a type with a workflow), the type's kinds (kind:), the schema's enum;
#                         "" any
#
# A LIST'S COLUMNS (x-quire-summary: cove Q8 a, trinket anfs-y3nnh; cli.sh's --quire)
#   anfs_quire_summary <type> [kind]       REPLY the kind's default list columns in order (its own
#                         x-quire-summary entry, else the type's default), space-separated, each
#                         <name>[:<HEADER>]: a field of the schema, or a value its tool derives
#   anfs_quire_columns <type> [kind]       a list's columns from Quire, as cli.sh's --table writes
#                         them: QC_SUMMARY the summary's, in order, each HEADER:<field><mark> for a
#                         field the kind has, @<name>[:HEADER] for a value the tool derives;
#                         QC_REST the kind's other fields (the type's every field with no kind),
#                         :<field><mark> each.
#                         The mark is the field's type as a list types it: # a number (a ratio
#                         too), ? a boolean, [] a list of words, {} JSON as written (a map, a list
#                         of maps); none a string. A field's header is its name's, upper case, its
#                         _id or _ids off; id's the kind's (the type's with no kind)
#
# THE WORKFLOW (a type with states: the item's, its store's over Quire's)
#   QQ_STATES[type] (in order), QQ_CATEGORY[type<US>state], QQ_CLOSED[type] (done and dropped),
#   QQ_QUEUE[type] (the last open state: what can start), QQ_DONE[type] (the first done one),
#   QQ_STATE_DEFAULT[type], QQ_KIND_DEFAULT[type], QQ_MOVES[type<US>state], QQ_MOVES_ANY[type]
#   (true: no moves declared), QQ_TAGS[type] (the store's tags, a line each; "" open),
#   QQ_WORDS (the store's words file, "" core's), QQ_VALIDATES[type] (its validates, JSON),
#   QQ_PROB[type] (what is wrong with the store's model, a line each: validate's rows),
#   QQ_JSON[type] (Quire's type with the store's lists in it: what `<tool> type show --json` gives),
#   QQ_SCHEMA[type] (its JSON Schema, JSON: the store's own fields, quire.yml's <type>.fields, in
#   its properties), QQ_QFILE (the store's quire.yml, "" none), QQ_OPEN[type] (closed: every key
#   declared, additionalProperties: false, but x- keys; open else)
#
# VALUES AND RECORDS
#   anfs_quire_check <type> <kind> <field> <value>
#                         a value of the field for a record of the kind (as typed: a list
#                         comma- or space-separated), checked by the schema (type, enum, pattern,
#                         range, length, date and time) and the store's values: REPLY it as the
#                         store engine takes it (JSON: a string quoted, a list an array, a number,
#                         a boolean); "" or "-" removes it (REPLY ""). 1 with ANFS_QUIRE_WHY
#                         (a reference's target is the tool's to check: anfs_quire_refs)
#   anfs_quire_assign <type> <kind> <field>=<value>...
#                         assignments, each checked as above, a field given once, one the kind has
#                         and one a writer may set (x-quire-writer person: refused to an agent, 77):
#                         QA_FIELDS, QA_VALUES (as given), QA_JSON (anfs_quire_check's). 1 (77 for
#                         the writer) with ANFS_QUIRE_WHY and ANFS_QUIRE_FIELD; the caller says it
#   anfs_quire_record_rules <type> <front matter JSON>
#                         a record's own rules by its (type, kind): rows on stdout, field US rule US
#                         level (error, warning) US message: its type and kind, the required fields
#                         its kind has, each value's check, a key of another kind (a warning) and
#                         a key neither Quire nor the store's quire.yml declares (an error when the
#                         type is closed, additionalProperties: false, QQ_OPEN closed; a warning
#                         else); an x- key (OKF's extension) is kept and never checked
#   anfs_quire_validates <type> <records JSON file> [inherited JSON]
#                         the store's model (its validates) over records [{id, file, fields}]:
#                         a line for each rule one breaks, id US file US field US message US rule
#
# Exit and error words are the caller's: nothing here prints, but anfs_quire_load's 69.
[[ -z "${_ANFS_QUIRE_SH:-}" ]] || return 0
_ANFS_QUIRE_SH=1

declare -gA QQ_LOADED=() QQ_OPEN=() QQ_JSON=() QQ_SCHEMA=() QQ_KINDS=() QQ_FIELDS=() QQ_REQUIRED=() QQ_ATTR=() QQ_FKINDS=()
declare -gA QQ_SUMMARY=() QQ_CAPK=() QQ_CAPJ=() QQ_LIFE=() QQ_STATES=() QQ_CATEGORY=() QQ_CLOSED=() QQ_QUEUE=() QQ_DONE=()
declare -gA QQ_STATE_DEFAULT=() QQ_KIND_DEFAULT=() QQ_MOVES=() QQ_MOVES_ANY=() QQ_TAGS=() QQ_VALIDATES=() QQ_PROB=()
QQ_WORDS="" QQ_QFILE="" ANFS_QUIRE_WHY="" ANFS_QUIRE_FIELD=""
_QQ_US=$'\x1f'
# a time Quire's date-time takes (ISO 8601 with its offset), and a date
_QQ_TIME_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2}(\.[0-9]+)?)?(Z|[+-][0-9]{2}:?[0-9]{2})$'
_QQ_DATE_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'

# jq: the store's model ($q: its quire.yml, null none) over Quire's type (.), for the type named
# $type (its key in quire.yml): P lines (its problems), then W (its words file), T (its tags, US-
# joined; "" open), A (true: any move), M (the merged type, JSON). A type with a workflow (states)
# takes states, default_state, moves, tags, validates and fields; one without, tags, validates and
# fields. fields: the store's own (spigot Q13, 43zj1tmiuo), each a value's JSON Schema (type,
# description, enum, items, pattern, range, length, format, x-quire-kinds; never a reference),
# merged into the schema's properties (store_fields names them), so a closed type declares them
# shellcheck disable=SC2016
_QQ_JQ_MODEL='
. as $t | ($t.categories // ["open", "active", "done", "dropped"]) as $cats
| (($t.states // []) | length > 0) as $flow
| (if $flow then ["states", "default_state", "moves", "tags", "validates", "fields"] else ["tags", "validates", "fields"] end) as $keys
| def p($m): {p: $m};
  def stateok: type == "object" and ((.name // null) | type == "string" and test("^[a-z][a-z0-9_-]*$"))
    and ((.category // null) as $c | $cats | index([$c]) != null);
  ($q // {}) as $q
| (if ($q | type) != "object" then [p("quire.yml: not a mapping (item:, document:, words:)")] else
    [($q | keys[] | select(IN("item", "document", "words") | not) | p("quire.yml: \(.): not a key of it (item, document, words)")),
     (($q[$type] // {}) | if type != "object" then p("quire.yml: \($type): not a mapping (\($keys | join(", ")))")
       else keys[] | select(. as $k | $keys | index([$k]) | not)
         | p("quire.yml: \($type).\(.): not one of \($keys | join(", "))") end)]
  end) as $p0
| (if ($q | type) == "object" and ($q[$type] | type) == "object" then $q[$type] else {} end) as $i
| ($i.states // null) as $s
| (if $s == null or ($flow | not) then [] elif ($s | type) != "array" or ($s | length) == 0 then [p("quire.yml: \($type).states: a list of {name, category}, at least one")]
   else [($s[] | select(stateok | not) | p("quire.yml: \($type).states: \(tojson): a name (a-z, 0-9, _ or -) and a category of \($cats | join(", "))")),
         ($s | map(.name? // empty) | group_by(.) | map(select(length > 1))[] | p("quire.yml: \($type).states: \(.[0]) twice"))] end) as $ps
| (if $flow and $s != null and ($ps | length) == 0 then $s | map({name, category}) else ($t.states // []) end) as $states
| ($states | map(.name)) as $names
| ($i.default_state // null) as $d
| (if $d == null or ($flow | not) then [] elif ($names | index([$d])) == null then [p("quire.yml: \($type).default_state: \($d) is no state of \($type).states (\($names | join(", ")))")] else [] end) as $pd
| (if $d != null and $flow and ($pd | length) == 0 then $d elif ($names | index([$t.default_state])) != null then $t.default_state else ($names[0] // null) end) as $dstate
| ($i.moves // null) as $m
| (if $m == null or ($flow | not) then [] elif ($m | type) != "object" then [p("quire.yml: \($type).moves: a mapping, each state the states it may move to")]
   else [($m | to_entries[] | .key as $k
     | (if ($names | index([$k])) == null then p("quire.yml: \($type).moves: \($k) is no state") else empty end),
       (if (.value | type) != "array" then p("quire.yml: \($type).moves.\($k): a list of states")
        else .value[] | . as $v | select(($v | type) != "string" or ($names | index([$v])) == null) | p("quire.yml: \($type).moves.\($k): \($v | tostring) is no state") end))] end) as $pm
| (if $m != null and $flow and ($pm | length) == 0 then $m else {} end) as $moves
| ($i.tags // null) as $g
| (if $g == null then [] elif ($g | type) != "array" then [p("quire.yml: \($type).tags: a list of {tag, on, means}")]
   else [$g[] | select(type != "object" or ((.tag // null) | type) != "string") | p("quire.yml: \($type).tags: \(tojson): {tag, on, means}, tag a word or <namespace>/<x>")] end) as $pg
| (if $g != null and ($pg | length) == 0 then $g | map({tag, on: (.on // ""), means: (.means // "")}) else ($t.tags // []) end) as $tags
| ($t.schema.properties // {}) as $qprops
| ($i.fields // null) as $fd
| ["type", "description", "enum", "items", "pattern", "minimum", "maximum", "minLength", "maxLength", "format", "x-quire-kinds"] as $fkeys
| ["string", "integer", "number", "boolean", "array"] as $ftypes
| def fp($f; $m): p("quire.yml: \($type).fields.\($f): \($m)");
  (if $fd == null then [] elif ($fd | type) != "object" then [p("quire.yml: \($type).fields: a mapping, each field of the store'"'"'s own its JSON Schema")]
   else [$fd | to_entries[] | .key as $f | .value as $d
     | if ($f | test("^[a-z][a-z0-9_]*$") | not) then fp($f; "a field'"'"'s name is snake_case (a-z, 0-9, _), a letter first (an x- key needs no declaring)")
       elif $qprops[$f] != null then fp($f; "Quire'"'"'s own field: a store declares only fields Quire has not")
       elif ($d | type) != "object" then fp($f; "its JSON Schema, a mapping (type, description, enum, items, ...)")
       else ($d | keys[] | select(. as $k | $fkeys | index([$k]) | not) | fp($f; "\(.): not one of \($fkeys | join(", ")) (a field of the store'"'"'s own holds a value, never a reference)")),
         (if (($d.type // null) as $ty | $ftypes | index([$ty])) == null then fp($f; "type: one of \($ftypes | join(", "))") else empty end),
         (if $d.type == "array" and ((($d.items // {}) | type) != "object" or (((($d.items.type // "string")) as $it | ["string", "integer", "number", "boolean"] | index([$it])) == null)) then fp($f; "items: {type: string|integer|number|boolean}") else empty end),
         (if $d["x-quire-kinds"] != null and (($d["x-quire-kinds"] | type) != "array" or ([$d["x-quire-kinds"][] | . as $k | ($t.kinds // []) | index([$k]) == null] | any))
            then fp($f; "x-quire-kinds: a list of \($type)'"'"'s kinds (\(($t.kinds // []) | join(", ")))") else empty end) end] end) as $pf
| (if $fd != null and ($pf | length) == 0 then $fd else {} end) as $fields
| ($qprops + $fields) as $props
| ($i.validates // null) as $v
| def vp($f; $m): p("quire.yml: \($type).validates.\($f): \($m)");
  (if $v == null then [] elif ($v | type) != "object" then [p("quire.yml: \($type).validates: a mapping, each field its rules")]
   else [$v | to_entries[] | .key as $f | .value as $r
     | if $props[$f] == null then vp($f; "no field of Quire'"'"'s \($type) schema nor of the store'"'"'s \($type).fields")
       elif ($r | type) != "object" then vp($f; "a mapping of rules (presence, inclusion, format, length; if, unless)")
       else ($r | keys[] | select(IN("presence", "inclusion", "format", "length", "if", "unless") | not) | vp($f; "\(.): not a rule (presence, inclusion, format, length; if, unless)")),
         (if ($r | has("presence") or has("inclusion") or has("format") or has("length")) | not then vp($f; "no rule (presence, inclusion, format, length)") else empty end),
         (if $r.presence != null and ($r.presence | type) != "boolean" then vp($f; "presence: true or false") else empty end),
         (if $r.inclusion != null and (($r.inclusion | type) != "array" or ($r.inclusion | length) == 0) then vp($f; "inclusion: a list of the values allowed") else empty end),
         (if $r.format != null and (($r.format | type) != "string" or ((try ("" | test($r.format)) catch "bad") == "bad")) then vp($f; "format: a regular expression") else empty end),
         (if $r.length != null and (($r.length | type) != "object" or ($r.length | length) == 0 or (($r.length | keys) - ["maximum", "minimum"] | length) > 0
             or ([$r.length[] | type == "number" and . >= 0 and floor == .] | all | not)) then vp($f; "length: {maximum: <n>, minimum: <n>}") else empty end),
         (("if", "unless") as $c | select($r[$c] != null) | select(($flow | not) or ($r[$c] | type) != "string" or ($cats | index([$r[$c]])) == null)
           | vp($f; if $flow then "\($c): a category, one of \($cats | join(", "))" else "\($c): a category of a workflow (\($type) has none)" end)),
         (if $r.if != null and $r.unless != null then vp($f; "if or unless, not both") else empty end) end] end) as $pv
| (if $v != null and ($pv | length) == 0 then $v else {} end) as $validates
| (if ($q | type) == "object" then $q.words else null end) as $w
| (if $w == null then [] elif ($w | type) != "string" or ($w | test("^/|(^|/)\\.\\.(/|$)")) then [p("quire.yml: words: a file of the store'"'"'s, its path from the store'"'"'s root")] else [] end) as $pw
| (($p0 + $ps + $pd + $pm + $pg + $pf + $pv + $pw)[] | "P\t\(.p)"),
  ("W\t" + (if $w != null and ($pw | length) == 0 then $w else "" end)),
  ("T\t" + (if $g != null and ($pg | length) == 0 then ($tags | map(.tag) | join("\u001f")) else "" end)),
  ("A\t" + (if $m != null and ($pm | length) == 0 then "false" else "true" end)),
  ("M\t" + ($t + {states: $states, default_state: $dstate, tags: $tags, moves: $moves, validates: $validates, store_fields: ($fields | keys)}
    | .schema.properties = $props | tojson))'

# jq: the merged type's reflection, a line each: K kinds, F fields, Q required, D default kind, S
# default state, C state=category, V state=moves, A field US attr US value, N field US kinds
# (x-quire-kinds), P capability US kinds US its JSON, L kind US field US values (its lifecycle)
# shellcheck disable=SC2016
_QQ_JQ_REFLECT='
def first_sentence: tostring | gsub("[\t\n]"; " ") | (capture("^(?<s>.*?[.;:])(\\s|$)").s // .);
(.schema."$defs" // {}) as $defs
| def res: if type == "object" and has("$ref") and (."$ref" | startswith("#/$defs/"))
            then ($defs[."$ref" | ltrimstr("#/$defs/")] // {}) + del(."$ref") else . end;
"K\t" + ((.kinds // []) | join(" ")),
"X\t" + (if .schema.additionalProperties == false then "closed" else "open" end),
"F\t" + ((.schema.properties // {}) | keys_unsorted | join(" ")),
"Q\t" + ((.schema.required // []) | join(" ")),
"D\t" + (.default_kind // ""),
"S\t" + (.default_state // ""),
((.states // [])[] | "C\t\(.name)=\(.category)"),
((.moves // {}) | to_entries[] | "V\t\(.key)=\(.value | join(" "))"),
((.capabilities // {}) | to_entries[] | "P\t\(.key)\u001f\((.value.kinds // []) | join(" "))\u001f\(.value | tojson)"),
((.lifecycles // {}) | to_entries[] | "L\t\(.key)\u001f\(.value.field // "")\u001f\((.value.values // []) | join(" "))"),
((.schema["x-quire-summary"] // {}) | to_entries[] | "Y\t\(.key)\u001f\(.value | map(tostring) | join(" "))"),
((.schema.properties // {}) | to_entries[] | .key as $f | (.value | res) as $p | ($p["x-quire-association"] // null) as $a
  | (($p.items // null) | if . == null then null else res end) as $it
  | (if ($p.oneOf // null) != null then "oneOf" else ($p.type // "") end) as $ty
  | (if $ty == "integer" or $ty == "number" then "#" elif $ty == "boolean" then "?" elif $ty == "object" then "{}"
     elif $ty == "array" then (if ($it.type // "") == "object" or ([($it.anyOf // $it.oneOf // [])[] | res | .type // ""] | index("object")) != null then "{}" else "[]" end)
     elif $ty == "oneOf" then (if [$p.oneOf[] | res | .type // ""] | all(. == "number" or . == "integer" or . == "null") then "#" else "" end)
     else "" end) as $mark
  | ([["type", $ty], ["items", ($it.type // "")],
      ["enum", (($p.enum // ($it.enum // [])) | map(tostring) | join(" "))],
      ["pattern", ($p.pattern // ($it.pattern // ""))], ["format", ($p.format // ($it.format // ""))],
      ["minimum", ($p.minimum // "" | tostring)], ["maximum", ($p.maximum // "" | tostring)],
      ["min_length", ($p.minLength // ($it.minLength // "") | tostring)], ["max_length", ($p.maxLength // ($it.maxLength // "") | tostring)],
      ["class", ($a.class_name // "")], ["target", (if ($a.same_kind // false) then "@same" else ($a.kind // "") end)],
      ["many", (if $a != null and $ty == "array" then "true" else "" end)],
      ["external", (if ($a.external // false) then "true" else "" end)], ["polymorphic", (if ($a.polymorphic // false) then "true" else "" end)],
      ["inherit", ($p["x-quire-inherit"] // "")], ["kinds", (($p["x-quire-kinds"] // []) | join(" "))],
      ["writer", ($p["x-quire-writer"] // "")], ["mark", $mark], ["required", (($p["x-quire-required"] // []) | join(" "))], ["description", ($p.description // "" | first_sentence)]][]
     | select(.[1] != "") | "A\t\($f)\u001f\(.[0])\u001f\(.[1])"))'

anfs_quire_load() {
  # words split as words, whatever the caller's IFS
  local IFS=$' \t\n'
  local type="$1" dir="${2-${ANFS_QUIRE_STORE:-}}" json q=null t v tags="" key
  [[ -z "${QQ_LOADED[$type]:-}" || "${QQ_LOADED[$type]}" != "$dir$_QQ_US" ]] || return 0
  ANFS_QUIRE_WHY=""
  if ! command -v quire >/dev/null 2>&1; then
    ANFS_QUIRE_WHY="quire is not installed: ppm install anfs/quire"
    return 69
  fi
  json=$(quire show "$type" --json </dev/null 2>/dev/null) || {
    local rc=$?
    if (( rc == 1 )); then ANFS_QUIRE_WHY="Quire has no document type $type"; return 1; fi
    ANFS_QUIRE_WHY="quire show $type failed ($rc): ppm install anfs/quire"; return 69
  }
  [[ -n "$json" ]] || { ANFS_QUIRE_WHY="quire show $type gave nothing: ppm install anfs/quire"; return 69; }
  QQ_QFILE="" QQ_PROB[$type]="" QQ_TAGS[$type]="" QQ_MOVES_ANY[$type]=true
  if [[ -n "$dir" && -f "$dir/quire.yml" ]]; then
    QQ_QFILE="$dir/quire.yml"
    q=$(yq -o=json -I0 '.' "$QQ_QFILE" 2>/dev/null) || { QQ_PROB[$type]+="quire.yml: its YAML does not parse"$'\n'; q=null; }
    [[ -n "$q" ]] || q=null
  fi
  local merged="$json"
  while IFS=$'\t' read -r t v; do
    case "$t" in
      P) QQ_PROB[$type]+="$v"$'\n' ;;
      W) QQ_WORDS="${v:+$dir/$v}" ;;
      T) tags="$v" ;;
      A) QQ_MOVES_ANY[$type]="$v" ;;
      M) merged="$v" ;;
    esac
  done < <(jq -r --argjson q "$q" --arg type "$type" "$_QQ_JQ_MODEL" <<< "$json" 2>/dev/null)
  QQ_TAGS[$type]="${tags//$_QQ_US/$'\n'}"
  if [[ -n "$QQ_WORDS" && ! -f "$QQ_WORDS" ]]; then
    QQ_PROB[$type]+="quire.yml: words: ${QQ_WORDS#"$dir/"}: no such file in the store"$'\n'; QQ_WORDS=""
  fi
  QQ_PROB[$type]="${QQ_PROB[$type]%$'\n'}"
  # the arrays, from the merged type: what was another store's of this type cleared first
  for key in "${!QQ_ATTR[@]}"; do [[ "$key" != "$type$_QQ_US"* ]] || unset 'QQ_ATTR[$key]'; done
  for key in "${!QQ_FKINDS[@]}" "${!QQ_CATEGORY[@]}" "${!QQ_MOVES[@]}" "${!QQ_CAPK[@]}" "${!QQ_LIFE[@]}" "${!QQ_SUMMARY[@]}"; do
    [[ "$key" != "$type$_QQ_US"* ]] || unset "QQ_FKINDS[$key]" "QQ_CATEGORY[$key]" "QQ_MOVES[$key]" "QQ_CAPK[$key]" "QQ_CAPJ[$key]" "QQ_LIFE[$key]" "QQ_SUMMARY[$key]"
  done
  QQ_JSON[$type]="$merged" QQ_SCHEMA[$type]=$(jq -c '.schema // {}' <<< "$merged")
  QQ_VALIDATES[$type]=$(jq -c '.validates // {}' <<< "$merged")
  QQ_STATES[$type]="" QQ_CLOSED[$type]="" QQ_QUEUE[$type]="" QQ_DONE[$type]=""
  local f a x c k
  while IFS=$'\t' read -r t v; do
    case "$t" in
      K) QQ_KINDS[$type]="$v" ;;
      X) QQ_OPEN[$type]="$v" ;;
      F) QQ_FIELDS[$type]="$v" ;;
      Q) QQ_REQUIRED[$type]="$v" ;;
      D) QQ_KIND_DEFAULT[$type]="$v" ;;
      S) QQ_STATE_DEFAULT[$type]="$v" ;;
      C) QQ_STATES[$type]+="${QQ_STATES[$type]:+ }${v%%=*}" QQ_CATEGORY[$type$_QQ_US${v%%=*}]="${v#*=}" ;;
      V) QQ_MOVES[$type$_QQ_US${v%%=*}]="${v#*=}" ;;
      P) IFS="$_QQ_US" read -r f k x <<< "$v"; QQ_CAPK[$type$_QQ_US$f]="$k" QQ_CAPJ[$type$_QQ_US$f]="$x" ;;
      L) IFS="$_QQ_US" read -r k f x <<< "$v"; QQ_LIFE[$type$_QQ_US$k]="$f $x" ;;
      Y) QQ_SUMMARY[$type$_QQ_US${v%%"$_QQ_US"*}]="${v#*"$_QQ_US"}" ;;
      A) IFS="$_QQ_US" read -r f a x <<< "$v"
         QQ_ATTR[$type$_QQ_US$f$_QQ_US$a]="$x"
         [[ "$a" != kinds ]] || QQ_FKINDS[$type$_QQ_US$f]="$x" ;;
    esac
  done < <(jq -r "$_QQ_JQ_REFLECT" <<< "$merged" 2>/dev/null)
  for t in ${QQ_STATES[$type]}; do
    c="${QQ_CATEGORY[$type$_QQ_US$t]}"
    [[ -n "${QQ_DONE[$type]}" || "$c" != done ]] || QQ_DONE[$type]="$t"
    case "$c" in
      done|dropped) QQ_CLOSED[$type]+="${QQ_CLOSED[$type]:+ }$t" ;;
      open) QQ_QUEUE[$type]="$t" ;;
    esac
  done
  [[ -n "${QQ_FIELDS[$type]:-}" ]] || { ANFS_QUIRE_WHY="Quire's $type type has no fields: ppm install anfs/quire"; return 69; }
  QQ_LOADED[$type]="$dir$_QQ_US"
}

_qq_in() { [[ " $2 " == *" $1 "* ]]; }

anfs_quire_kind_type() {
  local kind="$1" t all=""
  shift
  for t in "$@"; do
    anfs_quire_load "$t" || return
    if _qq_in "$kind" "${QQ_KINDS[$t]}"; then REPLY="$t"; return 0; fi
    all+="${all:+ }${QQ_KINDS[$t]}"
  done
  REPLY="" ANFS_QUIRE_WHY="no kind $kind: one of ${all// /, }"
  return 1
}

anfs_quire_record_type() {
  local type="$1" kind="$2" t
  shift 2
  REPLY="" KIND="" ANFS_QUIRE_FIELD=type
  [[ -n "$type" ]] || { ANFS_QUIRE_WHY="no type: a record has type: (one of $*) and kind:"; return 1; }
  _qq_in "$type" "$*" || { ANFS_QUIRE_WHY="type: $type is no type of Quire's here (one of ${*// /, }): a record's sort is its kind:"; return 1; }
  anfs_quire_load "$type" || return
  ANFS_QUIRE_FIELD=kind
  [[ -n "$kind" ]] || { ANFS_QUIRE_WHY="no kind: one of ${QQ_KINDS[$type]// /, }"; return 1; }
  _qq_in "$kind" "${QQ_KINDS[$type]}" || { ANFS_QUIRE_WHY="kind: $kind is not one of ${QQ_KINDS[$type]// /, }"; return 1; }
  REPLY="$type" KIND="$kind" ANFS_QUIRE_FIELD=""
}

anfs_quire_kinds() { REPLY="${QQ_KINDS[$1]:-}"; }

anfs_quire_has() {
  local k="${QQ_FKINDS[$1$_QQ_US$3]:-}"
  _qq_in "$3" "${QQ_FIELDS[$1]:-}" || return 1
  [[ -z "$k" || -z "$2" ]] || _qq_in "$2" "$k"
}

anfs_quire_fields() {
  local f out=""
  if [[ -z "${2:-}" ]]; then REPLY="${QQ_FIELDS[$1]:-}"; return 0; fi
  for f in ${QQ_FIELDS[$1]:-}; do ! anfs_quire_has "$1" "$2" "$f" || out+="${out:+ }$f"; done
  REPLY="$out"
}

anfs_quire_required() {
  local f out=""
  for f in ${QQ_REQUIRED[$1]:-}; do
    if [[ -z "${2:-}" ]] || anfs_quire_has "$1" "$2" "$f"; then out+="${out:+ }$f"; fi
  done
  # x-quire-required: the kinds a field is required on, beside the schema's required
  if [[ -n "${2:-}" ]]; then
    for f in ${QQ_FIELDS[$1]:-}; do
      if _qq_in "$2" "${QQ_ATTR[$1$_QQ_US$f${_QQ_US}required]:-}" && ! _qq_in "$f" "$out"; then out+="${out:+ }$f"; fi
    done
  fi
  REPLY="$out"
}

anfs_quire_attr() { REPLY="${QQ_ATTR[$1$_QQ_US$2$_QQ_US$3]:-}"; }

anfs_quire_refs() {
  local f out=""
  for f in ${QQ_FIELDS[$1]:-}; do
    [[ -n "${QQ_ATTR[$1$_QQ_US$f${_QQ_US}class]:-}" && -z "${QQ_ATTR[$1$_QQ_US$f${_QQ_US}external]:-}" ]] || continue
    [[ -z "${QQ_ATTR[$1$_QQ_US$f${_QQ_US}polymorphic]:-}" ]] || continue
    [[ -z "${2:-}" ]] || anfs_quire_has "$1" "$2" "$f" || continue
    out+="${out:+ }$f"
  done
  REPLY="$out"
}

anfs_quire_capable() { [[ -n "${QQ_CAPJ[$1$_QQ_US$2]+x}" ]] && _qq_in "$3" "${QQ_CAPK[$1$_QQ_US$2]}"; }

anfs_quire_capability() {
  REPLY=""
  [[ -n "${QQ_CAPJ[$1$_QQ_US$2]+x}" ]] || return 1
  REPLY=$(jq -r --arg p "$3" 'getpath($p | split(".")) // "" | if type == "array" then map(tostring) | join(" ") elif type == "object" then tojson else tostring end' \
    <<< "${QQ_CAPJ[$1$_QQ_US$2]}" 2>/dev/null) || REPLY=""
}

anfs_quire_capability_json() {
  REPLY=""
  [[ -n "${QQ_CAPJ[$1$_QQ_US$2]+x}" ]] || return 1
  REPLY=$(jq -c --arg p "${3:-}" 'if $p == "" then . else getpath($p | split(".")) end' <<< "${QQ_CAPJ[$1$_QQ_US$2]}" 2>/dev/null) || REPLY=null
}

anfs_quire_generated_by() {
  anfs_quire_capable "$1" generated "$2" || { REPLY=""; return 1; }
  anfs_quire_capability "$1" generated "by.$2"
}

anfs_quire_lifecycle() {
  local l="${QQ_LIFE[$1$_QQ_US$2]:-}"
  REPLY="" QL_VALUES=""
  [[ -n "$l" ]] || return 1
  REPLY="${l%% *}" QL_VALUES="${l#* }"
  [[ "$QL_VALUES" != "$l" ]] || QL_VALUES=""
}

anfs_quire_values() {
  local type="$1" kind="$2" field="$3"
  if anfs_quire_lifecycle "$type" "$kind" && [[ "$REPLY" == "$field" ]]; then REPLY="$QL_VALUES"; return 0; fi
  if [[ "$field" == state && -n "${QQ_STATES[$type]:-}" ]]; then REPLY="${QQ_STATES[$type]}"; return 0; fi
  if [[ "$field" == kind ]]; then REPLY="${QQ_KINDS[$type]:-}"; return 0; fi
  REPLY="${QQ_ATTR[$type$_QQ_US$field${_QQ_US}enum]:-}"
}

# The directory of Quire's command, into REPLY: the quire package's in <packages dir> when it has
# one (a checkout's, beside a tool validated there: anfs tool validate's quire row), else the
# one on PATH, its links resolved (its data is beside it). 1 when there is none
anfs_quire_bin_dir() {
  local f="" l
  REPLY=""
  if [[ -n "${1:-}" && -x "$1/quire/home/.local/bin/quire" ]]; then f="$1/quire/home/.local/bin/quire"
  elif f=$(command -v quire 2>/dev/null); then
    while [[ -L "$f" ]]; do l=$(readlink "$f"); [[ "$l" == /* ]] || l="${f%/*}/$l"; f="$l"; done
  fi
  [[ -n "$f" ]] || return 1
  REPLY=$(cd -P "${f%/*}" && pwd -P)
}

anfs_quire_summary() {
  REPLY="${QQ_SUMMARY[$1$_QQ_US${2:-default}]-${QQ_SUMMARY[$1${_QQ_US}default]:-}}"
}

anfs_quire_columns() {
  local type="$1" kind="${2:-}" e name head f out="" rest=""
  local -A in=()
  QC_SUMMARY="" QC_REST=""
  anfs_quire_summary "$type" "$kind"
  for e in $REPLY; do
    name="${e%%:*}" head=""
    [[ "$e" != *:* ]] || head="${e#*:}"
    in[$name]=1
    if anfs_quire_has "$type" "$kind" "$name"; then
      if [[ -z "$head" ]]; then
        case "$name" in
          id) head="${kind:-$type}" ;;
          *_ids) head="${name%_ids}" ;;
          *_id) head="${name%_id}" ;;
          *) head="$name" ;;
        esac
        head="${head^^}"
      fi
      out+="${out:+ }$head:$name${QQ_ATTR[$type$_QQ_US$name${_QQ_US}mark]:-}"
    else
      out+="${out:+ }@$e"
    fi
  done
  anfs_quire_fields "$type" "$kind"
  for f in $REPLY; do
    [[ -z "${in[$f]:-}" ]] || continue
    rest+="${rest:+ }:$f${QQ_ATTR[$type$_QQ_US$f${_QQ_US}mark]:-}"
  done
  QC_SUMMARY="$out" QC_REST="$rest"
}

# A JSON string of <text>, into REPLY
_qq_json_str() {
  local s="$1"
  s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\t'/\\t}"; s="${s//$'\n'/\\n}"; s="${s//$'\r'/\\r}"
  REPLY="\"$s\""
}

# One scalar <v> of the field's (or its list's items') schema: its type <ty>, enum, pattern,
# length, range, format; 1 with ANFS_QUIRE_WHY. REPLY its JSON
_qq_scalar() {
  local type="$1" field="$2" ty="$3" v="$4" item="${5:-}" a enum pat fmt mn mx lmin lmax
  a="$type$_QQ_US$field$_QQ_US"
  enum="${QQ_ATTR[${a}enum]:-}" pat="${QQ_ATTR[${a}pattern]:-}" fmt="${QQ_ATTR[${a}format]:-}"
  lmin="${QQ_ATTR[${a}min_length]:-}" lmax="${QQ_ATTR[${a}max_length]:-}"
  mn="${QQ_ATTR[${a}minimum]:-}" mx="${QQ_ATTR[${a}maximum]:-}"
  local what="$field${item:+ $item}"
  case "$ty" in
    integer|number)
      if [[ "$ty" == integer ]]; then [[ "$v" =~ ^-?[0-9]+$ ]] || { ANFS_QUIRE_WHY="$what: a whole number${mn:+ from $mn}${mx:+ to $mx}"; return 1; }
      else [[ "$v" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || { ANFS_QUIRE_WHY="$what: a number"; return 1; }
      fi
      if [[ -n "$mn" ]] && jq -en --argjson v "$v" --argjson m "$mn" '$v < $m' >/dev/null; then ANFS_QUIRE_WHY="$what: $mn to ${mx:-any}"; return 1; fi
      if [[ -n "$mx" ]] && jq -en --argjson v "$v" --argjson m "$mx" '$v > $m' >/dev/null; then ANFS_QUIRE_WHY="$what: ${mn:-any} to $mx"; return 1; fi
      REPLY="$v" ;;
    boolean)
      case "$v" in true|yes) REPLY=true ;; false|no) REPLY=false ;; *) ANFS_QUIRE_WHY="$what: true or false"; return 1 ;; esac ;;
    object|array|oneOf)
      ANFS_QUIRE_WHY="$what: a map, not set by an assignment (its tool's command writes it)"; return 1 ;;
    *)
      [[ "$v" != *$'\n'* ]] || { ANFS_QUIRE_WHY="$what: one line"; return 1; }
      [[ -z "$enum" ]] || _qq_in "$v" "$enum" || { ANFS_QUIRE_WHY="$what: one of ${enum// /, }"; return 1; }
      [[ -z "$lmin" ]] || (( ${#v} >= lmin )) || { ANFS_QUIRE_WHY="$what: at least $lmin characters"; return 1; }
      [[ -z "$lmax" ]] || (( ${#v} <= lmax )) || { ANFS_QUIRE_WHY="$what: at most $lmax characters (it is ${#v})"; return 1; }
      case "$fmt" in
        date-time) [[ "$v" =~ $_QQ_TIME_RE ]] || { ANFS_QUIRE_WHY="$what: a time, ISO 8601 with its offset (2026-12-29T14:00:00+08:00)"; return 1; } ;;
        date) [[ "$v" =~ $_QQ_DATE_RE ]] || { ANFS_QUIRE_WHY="$what: a date (2026-12-29)"; return 1; } ;;
      esac
      if [[ -n "$pat" ]] && ! jq -en --arg v "$v" --arg p "$pat" '$v | test($p)' >/dev/null 2>&1; then
        ANFS_QUIRE_WHY="$what: $v does not match $pat"; return 1
      fi
      _qq_json_str "$v" ;;
  esac
}

anfs_quire_check() {
  local type="$1" kind="$2" field="$3" v="$4" ty values w out=""
  ANFS_QUIRE_WHY="" REPLY=""
  _qq_in "$field" "${QQ_FIELDS[$type]:-}" || { ANFS_QUIRE_WHY="$field: no field of Quire's $type"; return 1; }
  [[ -z "$kind" ]] || anfs_quire_has "$type" "$kind" "$field" ||
    { ANFS_QUIRE_WHY="kind $kind has no $field (the kinds that have it: ${QQ_FKINDS[$type$_QQ_US$field]// /, })"; return 1; }
  [[ -n "$v" && "$v" != - ]] || return 0
  ty="${QQ_ATTR[$type$_QQ_US$field${_QQ_US}type]:-string}"
  anfs_quire_values "$type" "$kind" "$field"; values="$REPLY"
  if [[ "$ty" == oneOf ]]; then
    # a value or a list of the same (needs: person): its enum the one
    ty=string
    [[ -z "${QQ_ATTR[$type$_QQ_US$field${_QQ_US}enum]:-}" ]] || values="${QQ_ATTR[$type$_QQ_US$field${_QQ_US}enum]}"
  fi
  if [[ "$ty" == array ]]; then
    local ity="${QQ_ATTR[$type$_QQ_US$field${_QQ_US}items]:-string}"
    local -a ws=()
    IFS=', ' read -ra ws <<< "$v"
    for w in "${ws[@]}"; do
      [[ -n "$w" ]] || continue
      [[ -z "$values" ]] || _qq_in "$w" "$values" || { ANFS_QUIRE_WHY="$field: $w is not one of ${values// /, }"; return 1; }
      _qq_scalar "$type" "$field" "$ity" "$w" "$w" || return 1
      out+="${out:+,}$REPLY"
    done
    REPLY="[$out]"
    return 0
  fi
  [[ -z "$values" ]] || _qq_in "$v" "$values" || { ANFS_QUIRE_WHY="$field: one of ${values// /, }"; return 1; }
  _qq_scalar "$type" "$field" "$ty" "$v"
}

anfs_quire_assign() {
  local type="$1" kind="$2" a f v
  shift 2
  QA_FIELDS=() QA_VALUES=() QA_JSON=()
  ANFS_QUIRE_WHY="" ANFS_QUIRE_FIELD=""
  for a in "$@"; do
    [[ "$a" == ?*=* ]] || { ANFS_QUIRE_WHY="$a: a change is <field>=<value>"; return 1; }
    f="${a%%=*}" v="${a#*=}" ANFS_QUIRE_FIELD="$f"
    ! _qq_in "$f" "${QA_FIELDS[*]:-}" || { ANFS_QUIRE_WHY="$f: given twice"; return 1; }
    if [[ "${QQ_ATTR[$type$_QQ_US$f${_QQ_US}writer]:-}" == person ]] && declare -F anfs_actor_agent >/dev/null && anfs_actor_agent; then
      ANFS_QUIRE_WHY="$f is the person's to write, never an agent's (${ANFS_ACTOR:-an agent}): ask the person"
      return 77
    fi
    anfs_quire_check "$type" "$kind" "$f" "$v" || return 1
    QA_FIELDS+=("$f") QA_VALUES+=("$v") QA_JSON+=("$REPLY")
  done
  ANFS_QUIRE_FIELD=""
}

# jq: a record's fields (but type and kind), a line each: field US its value as typed (a list
# comma-joined), "{map}" for a map or a list of maps (its tool's to write, never checked here)
# shellcheck disable=SC2016
_QQ_JQ_RECORD='
. as $r | keys_unsorted[] as $k | select($k != "type" and $k != "kind") | [$k, ($r[$k] | if type == "array" and any(.[]; type == "object" or type == "array") then "{map}" elif type == "array" then map(tostring) | join(",") elif type == "object" then "{map}" elif . == null then "" else tostring end)] | join("\u001f")'

anfs_quire_record_rules() {
  local types="$1" fm="$2" type kind k v f row
  local -A has=()
  type=$(jq -r '.type // "" | tostring' <<< "$fm" 2>/dev/null) kind=$(jq -r '.kind // "" | tostring' <<< "$fm" 2>/dev/null)
  if ! anfs_quire_record_type "$type" "$kind" $types; then
    printf '%s\n' "${ANFS_QUIRE_FIELD:-type}${_QQ_US}${ANFS_QUIRE_FIELD:-type}${_QQ_US}error$_QQ_US$ANFS_QUIRE_WHY"
    return 0
  fi
  type="$REPLY"
  while IFS="$_QQ_US" read -r k v; do
    [[ -n "$k" ]] || continue
    has[$k]=1
    # an x- key is OKF's extension: kept by every writer, never checked (patternProperties ^x-)
    [[ "$k" != x-* ]] || continue
    if ! _qq_in "$k" "${QQ_FIELDS[$type]}"; then
      if [[ "${QQ_OPEN[$type]:-open}" == closed ]]; then
        printf '%s\n' "$k${_QQ_US}field${_QQ_US}error${_QQ_US}unknown field: $k (undeclared: Quire's $type has none, nor the store's quire.yml $type.fields; an extension is x-$k)"
      else
        printf '%s\n' "$k${_QQ_US}field${_QQ_US}warning${_QQ_US}unknown field: $k (kept, never read)"
      fi
      continue
    fi
    if ! anfs_quire_has "$type" "$kind" "$k"; then
      printf '%s\n' "$k${_QQ_US}field${_QQ_US}warning${_QQ_US}$k: kind $kind has none (the kinds that have it: ${QQ_FKINDS[$type$_QQ_US$k]// /, })"; continue
    fi
    # a map is its tool's to write, never checked here: as JSON ({map}), or as the store's index
    # keeps a flow map, its text ({by: <actor>, at: <time>})
    [[ "$v" != "{map}" && "$v" != \{*\} ]] || continue
    [[ -n "$v" ]] || continue
    anfs_quire_check "$type" "$kind" "$k" "$v" ||
      printf '%s\n' "$k${_QQ_US}enum${_QQ_US}error$_QQ_US$ANFS_QUIRE_WHY"
  done < <(jq -r "$_QQ_JQ_RECORD" <<< "$fm" 2>/dev/null)
  anfs_quire_required "$type" "$kind"
  for f in $REPLY; do
    [[ "$f" == type || "$f" == kind || -n "${has[$f]:-}" ]] || printf '%s\n' "$f${_QQ_US}required${_QQ_US}error${_QQ_US}no $f"
  done
  return 0
}

# jq: the store's validates ($v) over records [{id, file, fields}], each state's category $cat, the
# kinds that have each field $fk and the values each record inherits $inh ({id: {field: value}}):
# a line for each rule a record breaks (Rails' messages, as the SDK's models give them). A field
# is validated on the kinds that have it, a rule only while if: or unless: holds
# shellcheck disable=SC2016
_QQ_JQ_VALIDATES='
def blank: . == null or . == "" or (type == "array" and length == 0);
def each: if type == "array" then .[] else . end;
def len: if type == "string" then length else tostring | length end;
.[] | . as $r | ($r.fields // {}) as $f | ($cat[($f.state // "") | tostring] // "") as $c
| $v | to_entries[] | .key as $k | .value as $rule
| select(($fk[$k] // null) == null or ($fk[$k] | index([$f.kind | tostring])) != null)
| select(($rule.if == null or $rule.if == $c) and ($rule.unless == null or $rule.unless != $c))
| ($f[$k] // (($inh[$r.id // "" | tostring] // {})[$k])) as $x
| ([(if $rule.if then "if \($rule.if)" else empty end), (if $rule.unless then "unless \($rule.unless)" else empty end)] | join(" ")) as $when
| ((if ($rule.presence // false) and ($x | blank) then ["presence", "can'"'"'t be blank"] else empty end),
   (if ($x | blank) then empty else
     (if $rule.inclusion != null and ([$x | each | tostring] - ($rule.inclusion | map(tostring)) | length) > 0
        then ["inclusion", "is not included in the list"] else empty end),
     (if $rule.format != null and ([$x | each | tostring | test($rule.format) | not] | any) then ["format", "is invalid"] else empty end),
     (if ($rule.length.maximum // null) != null and ([$x | each | len > $rule.length.maximum] | any)
        then ["length", "is too long (maximum is \($rule.length.maximum) characters)"] else empty end),
     (if ($rule.length.minimum // null) != null and ([$x | each | len < $rule.length.minimum] | any)
        then ["length", "is too short (minimum is \($rule.length.minimum) characters)"] else empty end) end))
| [$r.id, ($r.file // ""), $k, .[1], (.[0] + (if $when != "" then ", " + $when else "" end))] | join("\u001f")'

anfs_quire_validates() {
  local type="$1" file="$2" inh="${3:-}"
  [[ -n "$inh" ]] || inh="{}"
  [[ "${QQ_VALIDATES[$type]:-"{}"}" != "{}" ]] || return 0
  local st cat="{}" fk="{}" k
  for st in ${QQ_STATES[$type]:-}; do cat=$(jq -c --arg s "$st" --arg c "${QQ_CATEGORY[$type$_QQ_US$st]}" '.[$s] = $c' <<< "$cat"); done
  for k in "${!QQ_FKINDS[@]}"; do
    [[ "$k" == "$type$_QQ_US"* ]] || continue
    fk=$(jq -c --arg k "${k#"$type$_QQ_US"}" --arg v "${QQ_FKINDS[$k]}" '.[$k] = ($v | split(" "))' <<< "$fk")
  done
  jq -r --argjson v "${QQ_VALIDATES[$type]}" --argjson cat "$cat" --argjson fk "$fk" --argjson inh "$inh" "$_QQ_JQ_VALIDATES" "$file"
}
