#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1010 # the DS_* globals are the callers' (records.sh, docs.sh, the index)
# dsm: the schemas by reflection (beret, 1z8u88k7lm: core's lib/anfs/quire.sh moved into dsm's
# library, which reads the schemas itself; yardstick, anfs-6blnc Q1, Q2; crag, anfs-e1zqi, Q10,
# Q14, Q15): what a (type, kind) of a store has (its fields, their values, the required ones, its
# references, its lifecycle, its capabilities), read at run time from the store's schemas, never a
# copy in a tool; the store's additions over them (its store.yml's schemas: entries of anfs/item
# and anfs/document); the checks of a value, an assignment and a record. A kind added by a schema
# needs no code here. Its SDK twin is Anfs::Model (the sdk's model/).
#
# The types are the store's resolved schemas composed (schema/catalog.sh: _sch_types, the catalog's
# schemas/ resources by address, their depends followed), never a file of a tool's; nothing is
# cached here across processes: each type is read once a process, on first use.
#
# LOADING
#   DSM_SCHEMA_STORE      the store's directory (its root: where its store.yml is), the default of
#                         every load; set by the tool once it knows its store
#   dsm_schema_load <type> [store dir]
#                         the type as the store's schemas compose it and its additions over it,
#                         once a process (another store dir: read again). 69 when its schemas are
#                         not in the catalog, 1 no such type (DSM_SCHEMA_WHY). Fills the arrays
#                         below for <type>
#   dsm_schema_kind_type <kind> <type>...
#                         the type of those (in order, loaded as needed) that has the kind, into
#                         REPLY; 1 none (DSM_SCHEMA_WHY names the kinds there are)
#   dsm_schema_record_type <type value> <kind value> <type>...
#                         a record's (type, kind) as written, checked: REPLY its type, KIND its
#                         kind (an item's from its type's default when none: never; a record
#                         names both); 1 with DSM_SCHEMA_WHY (and DSM_SCHEMA_FIELD type or kind)
#
# REFLECTION (after dsm_schema_load <type>)
#   dsm_schema_kinds <type>                REPLY its kinds, space-separated
#   dsm_schema_fields <type> [kind]        REPLY its fields (those the kind has), in order
#   dsm_schema_has <type> <kind> <field>   whether the kind has the field (x-anfs-kinds)
#   dsm_schema_required <type> [kind]      REPLY the required fields: the schema's (those the kind
#                         has), and those x-anfs-required names the kind in
#   dsm_schema_attr <type> <field> <attr>  REPLY a field's attribute, "" none: type (string,
#                         integer, number, boolean, array, object, oneOf), items (an array's
#                         items' type), enum (space-separated), pattern, minimum, maximum,
#                         min_length, max_length, format (date-time, date), class (its association's
#                         class_name), target (the target's kind; @same: the record's own), many
#                         (true: a list of ids), external, polymorphic (true), inherit (the field
#                         it inherits through), kinds (x-anfs-kinds), writer (x-anfs-writer),
#                         required (x-anfs-required: the kinds it is required on), description
#                         (its first sentence)
#   dsm_schema_refs <type> [kind]          REPLY the fields that reference a record of the store
#                         (an association, not external or polymorphic), space-separated
#   dsm_schema_capable <type> <capability> <kind>
#                         whether the kind has the capability (its kinds:)
#   dsm_schema_capability <type> <capability> <key>
#                         REPLY the capability's value at <key> (a dotted path: by.report; a list
#                         space-separated, a map JSON, none ""); 1 when the type has no such
#                         capability
#   dsm_schema_capability_json <type> <capability> [key]
#                         REPLY the capability's declaration (or its value at <key>) as JSON; 1
#                         when the type has no such capability (a list of objects: sections')
#   dsm_schema_generated_by <type> <kind>  REPLY the tool that writes the kind (generated's by:);
#                         1 when it is not generated
#   dsm_schema_workflow <type> <kind>      REPLY the field that holds the kind's workflow state,
#                         QL_VALUES its states in order (space-separated), QL_CATS each
#                         <state>=<category>: its own (capabilities.workflow.<kind>: a document's),
#                         else its type's states (an item's, the store's declarations over them:
#                         field state); QL_INITIAL the state a new one is written in ("" none:
#                         unsaid; an item's is its default_state); 1 none
#   dsm_schema_workflow_category <type> <kind> <state>
#                         REPLY the state's category (open, active, done, dropped); 1 no such state
#   dsm_schema_values <type> <kind> <field>
#                         REPLY the values the field may take, as the store applies them
#                         (space-separated): the kind's own workflow's, the type's states (state:
#                         of a type with a workflow), the type's kinds (kind:), the schema's enum;
#                         "" any
#
# A LIST'S COLUMNS (x-anfs-summary: cove Q8 a, trinket anfs-y3nnh)
#   dsm_schema_summary <type> [kind]       REPLY the kind's default list columns in order (its own
#                         x-anfs-summary entry, else the type's default), space-separated, each
#                         <name>[:<HEADER>]: a field of the schema, or a value its tool derives
#   dsm_schema_columns <type> [kind]       a list's columns from the schemas, as cli.sh's --table writes
#                         them: QC_SUMMARY the summary's, in order, each HEADER:<field><mark> for a
#                         field the kind has, @<name>[:HEADER] for a value the tool derives;
#                         QC_REST the kind's other fields (the type's every field with no kind),
#                         :<field><mark> each.
#                         The mark is the field's type as a list types it: # a number (a ratio
#                         too), ? a boolean, [] a list of words, {} JSON as written (a map, a list
#                         of maps); none a string. A field's header is its name's, upper case, its
#                         _id or _ids off; id's the kind's (the type's with no kind)
#
# THE WORKFLOW (a type with states: the item's, its store's over the schema's)
#   DS_STATES[type] (in order), DS_CATEGORY[type<US>state], DS_CLOSED[type] (done and dropped),
#   DS_QUEUE[type] (the last open state: what can start), DS_DONE[type] (the first done one),
#   DS_STATE_DEFAULT[type], DS_KIND_DEFAULT[type], DS_MOVES[type<US>state], DS_MOVES_ANY[type]
#   (true: no moves declared), DS_TAGS[type] (the store's tags, a line each; "" open),
#   DS_VALIDATES[type] (its validates, JSON),
#   DS_PROB[type] (what is wrong with the store's model, a line each: validate's rows),
#   DS_JSON[type] (the type with the store's lists in it: what dsm schema show --store --json gives),
#   DS_SCHEMA[type] (its JSON Schema, JSON: the store's own fields, its store.yml's
#   schemas.anfs/<type>.fields, in its properties), DS_OPEN[type] (closed: every key
#   declared, additionalProperties: false, but x- keys; open else)
#
# VALUES AND RECORDS
#   dsm_schema_check <type> <kind> <field> <value>
#                         a value of the field for a record of the kind (as typed: a list
#                         comma- or space-separated), checked by the schema (type, enum, pattern,
#                         range, length, date and time) and the store's values: REPLY it as the
#                         store engine takes it (JSON: a string quoted, a list an array, a number,
#                         a boolean); "" or "-" removes it (REPLY ""). 1 with DSM_SCHEMA_WHY
#                         (a reference's target is the tool's to check: dsm_schema_refs)
#   dsm_schema_assign <type> <kind> <field>=<value>...
#                         assignments, each checked as above, a field given once, one the kind has
#                         and one a writer may set (x-anfs-writer person: refused to an agent, 77):
#                         QA_FIELDS, QA_VALUES (as given), QA_JSON (dsm_schema_check's). 1 (77 for
#                         the writer) with DSM_SCHEMA_WHY and DSM_SCHEMA_FIELD; the caller says it
#   dsm_schema_record_rules <type> <front matter JSON>
#                         a record's own rules by its (type, kind): rows on stdout, field US rule US
#                         level (error, warning) US message: its type and kind, the required fields
#                         its kind has, each value's check, a key of another kind (a warning) and
#                         a key neither the schemas nor the store's additions declare (an error when the
#                         type is closed, additionalProperties: false, DS_OPEN closed; a warning
#                         else); an x- key (OKF's extension) is kept and never checked
#   dsm_schema_validates <type> <records JSON file> [inherited JSON]
#                         the store's model (its validates) over records [{id, file, fields}]:
#                         a line for each rule one breaks, id US file US field US message US rule
#
# Exit and error words are the caller's: nothing here prints, but dsm_schema_load's 69.
[[ -z "${_DSM_SCHEMA_REFLECT_SH:-}" ]] || return 0
_DSM_SCHEMA_REFLECT_SH=1

declare -gA DS_LOADED=() DS_OPEN=() DS_JSON=() DS_SCHEMA=() DS_KINDS=() DS_FIELDS=() DS_REQUIRED=() DS_ATTR=() DS_FKINDS=()
declare -gA DS_SUMMARY=() DS_CAPK=() DS_CAPJ=() DS_LIFE=() DS_STATES=() DS_CATEGORY=() DS_CLOSED=() DS_QUEUE=() DS_DONE=()
declare -gA DS_STATE_DEFAULT=() DS_KIND_DEFAULT=() DS_MOVES=() DS_MOVES_ANY=() DS_TAGS=() DS_VALIDATES=() DS_PROB=()
DSM_SCHEMA_WHY="" DSM_SCHEMA_FIELD=""
_DS_US=$'\x1f'
# a time a schema's date-time takes (ISO 8601 with its offset), and a date
_DS_TIME_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}(:[0-9]{2}(\.[0-9]+)?)?(Z|[+-][0-9]{2}:?[0-9]{2})$'
_DS_DATE_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'

# jq: the store's additions ($q: its store.yml's schemas: entries of the types, {item, document},
# null none) over the type (.), for the type named $type: P lines (its problems), then T (its tags, US-
# joined; "" open), A (true: any move), M (the merged type, JSON). A type with a workflow (states)
# takes states, default_state, moves, tags, validates and fields; one without, tags, validates and
# fields. fields: the store's own (spigot Q13, 43zj1tmiuo), each a value's JSON Schema (type,
# description, enum, items, pattern, range, length, format, x-anfs-kinds; never a reference),
# merged into the schema's properties (store_fields names them), so a closed type declares them
# shellcheck disable=SC2016
_DS_JQ_MODEL='
. as $t | ($t.categories // ["open", "active", "done", "dropped"]) as $cats
| (($t.states // []) | length > 0) as $flow
| (if $flow then ["states", "default_state", "moves", "tags", "validates", "fields"] else ["tags", "validates", "fields"] end) as $keys
| def p($m): {p: $m};
  def stateok: type == "object" and ((.name // null) | type == "string" and test("^[a-z][a-z0-9_-]*$"))
    and ((.category // null) as $c | $cats | index([$c]) != null);
  ($q // {}) as $q
| (if ($q | type) != "object" then [p("store.yml: schemas: not a mapping, each schema what the store adds to it")] else
    [($q | keys[] | select(IN("item", "document") | not) | p("store.yml: schemas: anfs/\(.): not a type (item, document)")),
     (($q[$type] // {}) | if type != "object" then p("store.yml: schemas: anfs/\($type): not a mapping (\($keys | join(", ")))")
       else keys[] | select(. as $k | $keys | index([$k]) | not)
         | p("store.yml: schemas: anfs/\($type).\(.): not one of \($keys | join(", "))") end)]
  end) as $p0
| (if ($q | type) == "object" and ($q[$type] | type) == "object" then $q[$type] else {} end) as $i
| ($i.states // null) as $s
| (if $s == null or ($flow | not) then [] elif ($s | type) != "array" or ($s | length) == 0 then [p("store.yml: schemas: anfs/\($type).states: a list of {name, category}, at least one")]
   else [($s[] | select(stateok | not) | p("store.yml: schemas: anfs/\($type).states: \(tojson): a name (a-z, 0-9, _ or -) and a category of \($cats | join(", "))")),
         ($s | map(.name? // empty) | group_by(.) | map(select(length > 1))[] | p("store.yml: schemas: anfs/\($type).states: \(.[0]) twice"))] end) as $ps
| (if $flow and $s != null and ($ps | length) == 0 then $s | map({name, category}) else ($t.states // []) end) as $states
| ($states | map(.name)) as $names
| ($i.default_state // null) as $d
| (if $d == null or ($flow | not) then [] elif ($names | index([$d])) == null then [p("store.yml: schemas: anfs/\($type).default_state: \($d) is no state of \($type).states (\($names | join(", ")))")] else [] end) as $pd
| (if $d != null and $flow and ($pd | length) == 0 then $d elif ($names | index([$t.default_state])) != null then $t.default_state else ($names[0] // null) end) as $dstate
| ($i.moves // null) as $m
| (if $m == null or ($flow | not) then [] elif ($m | type) != "object" then [p("store.yml: schemas: anfs/\($type).moves: a mapping, each state the states it may move to")]
   else [($m | to_entries[] | .key as $k
     | (if ($names | index([$k])) == null then p("store.yml: schemas: anfs/\($type).moves: \($k) is no state") else empty end),
       (if (.value | type) != "array" then p("store.yml: schemas: anfs/\($type).moves.\($k): a list of states")
        else .value[] | . as $v | select(($v | type) != "string" or ($names | index([$v])) == null) | p("store.yml: schemas: anfs/\($type).moves.\($k): \($v | tostring) is no state") end))] end) as $pm
| (if $m != null and $flow and ($pm | length) == 0 then $m else {} end) as $moves
| ($i.tags // null) as $g
| (if $g == null then [] elif ($g | type) != "array" then [p("store.yml: schemas: anfs/\($type).tags: a list of {tag, on, means}")]
   else [$g[] | select(type != "object" or ((.tag // null) | type) != "string") | p("store.yml: schemas: anfs/\($type).tags: \(tojson): {tag, on, means}, tag a word or <namespace>/<x>")] end) as $pg
| (if $g != null and ($pg | length) == 0 then $g | map({tag, on: (.on // ""), means: (.means // "")}) else ($t.tags // []) end) as $tags
| ($t.schema.properties // {}) as $qprops
| ($i.fields // null) as $fd
| ["type", "description", "enum", "items", "pattern", "minimum", "maximum", "minLength", "maxLength", "format", "x-anfs-kinds"] as $fkeys
| ["string", "integer", "number", "boolean", "array"] as $ftypes
| def fp($f; $m): p("store.yml: schemas: anfs/\($type).fields.\($f): \($m)");
  (if $fd == null then [] elif ($fd | type) != "object" then [p("store.yml: schemas: anfs/\($type).fields: a mapping, each field of the store'"'"'s own its JSON Schema")]
   else [$fd | to_entries[] | .key as $f | .value as $d
     | if ($f | test("^[a-z][a-z0-9_]*$") | not) then fp($f; "a field'"'"'s name is snake_case (a-z, 0-9, _), a letter first (an x- key needs no declaring)")
       elif $qprops[$f] != null then fp($f; "the schemas'"'"' own field: a store declares only fields they have not")
       elif ($d | type) != "object" then fp($f; "its JSON Schema, a mapping (type, description, enum, items, ...)")
       else ($d | keys[] | select(. as $k | $fkeys | index([$k]) | not) | fp($f; "\(.): not one of \($fkeys | join(", ")) (a field of the store'"'"'s own holds a value, never a reference)")),
         (if (($d.type // null) as $ty | $ftypes | index([$ty])) == null then fp($f; "type: one of \($ftypes | join(", "))") else empty end),
         (if $d.type == "array" and ((($d.items // {}) | type) != "object" or (((($d.items.type // "string")) as $it | ["string", "integer", "number", "boolean"] | index([$it])) == null)) then fp($f; "items: {type: string|integer|number|boolean}") else empty end),
         (if $d["x-anfs-kinds"] != null and (($d["x-anfs-kinds"] | type) != "array" or ([$d["x-anfs-kinds"][] | . as $k | ($t.kinds // []) | index([$k]) == null] | any))
            then fp($f; "x-anfs-kinds: a list of \($type)'"'"'s kinds (\(($t.kinds // []) | join(", ")))") else empty end) end] end) as $pf
| (if $fd != null and ($pf | length) == 0 then $fd else {} end) as $fields
| ($qprops + $fields) as $props
| ($i.validates // null) as $v
| def vp($f; $m): p("store.yml: schemas: anfs/\($type).validates.\($f): \($m)");
  (if $v == null then [] elif ($v | type) != "object" then [p("store.yml: schemas: anfs/\($type).validates: a mapping, each field its rules")]
   else [$v | to_entries[] | .key as $f | .value as $r
     | if $props[$f] == null then vp($f; "no field of the \($type) schemas nor of the store'"'"'s own (its fields)")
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
| (($p0 + $ps + $pd + $pm + $pg + $pf + $pv)[] | "P\t\(.p)"),
  ("T\t" + (if $g != null and ($pg | length) == 0 then ($tags | map(.tag) | join("\u001f")) else "" end)),
  ("A\t" + (if $m != null and ($pm | length) == 0 then "false" else "true" end)),
  ("M\t" + ($t + {states: $states, default_state: $dstate, tags: $tags, moves: $moves, validates: $validates, store_fields: ($fields | keys)}
    | .schema.properties = $props | tojson))'

# jq: the merged type's reflection, a line each: K kinds, F fields, Q required, D default kind, S
# default state, C state=category, V state=moves, A field US attr US value, N field US kinds
# (x-anfs-kinds), P capability US kinds US its JSON, L kind US field US state=category... (its own
# workflow: capabilities.workflow.<kind>)
# shellcheck disable=SC2016
_DS_JQ_REFLECT='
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
((.capabilities.workflow // {}) as $w | ($w.kinds // [])[] as $k | ($w[$k] // null) | select(type == "object" and (.field // "") != "")
  | "L\t\($k)\u001f\(.field)\u001f\(.initial // "")\u001f\((.states // []) | map("\(.name)=\(.category // "")") | join(" "))"),
((.schema["x-anfs-summary"] // {}) | to_entries[] | "Y\t\(.key)\u001f\(.value | map(tostring) | join(" "))"),
((.schema.properties // {}) | to_entries[] | .key as $f | (.value | res) as $p | ($p["x-anfs-association"] // null) as $a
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
      ["inherit", ($p["x-anfs-inherit"] // "")], ["kinds", (($p["x-anfs-kinds"] // []) | join(" "))],
      ["writer", ($p["x-anfs-writer"] // "")], ["mark", $mark], ["required", (($p["x-anfs-required"] // []) | join(" "))], ["description", ($p.description // "" | first_sentence)]][]
     | select(.[1] != "") | "A\t\($f)\u001f\(.[0])\u001f\(.[1])"))'

dsm_schema_load() {
  # words split as words, whatever the caller's IFS
  local IFS=$' \t\n'
  local type="$1" dir="${2-${DSM_SCHEMA_STORE:-}}" json q=null t v tags="" key
  [[ -z "${DS_LOADED[$type]:-}" || "${DS_LOADED[$type]}" != "$dir$_DS_US" ]] || return 0
  DSM_SCHEMA_WHY=""
  # the type as the store's schemas compose it, and what its store.yml adds (schema/catalog.sh)
  _sch_type_json "$type" "$dir" || return
  json="$REPLY" q="${SCH_ADDS:-null}"
  DS_PROB[$type]="${SCH_ADDS_PROB:-}" DS_TAGS[$type]="" DS_MOVES_ANY[$type]=true
  [[ -z "${DS_PROB[$type]}" ]] || DS_PROB[$type]+=$'\n'
  local merged="$json"
  while IFS=$'\t' read -r t v; do
    case "$t" in
      P) DS_PROB[$type]+="$v"$'\n' ;;
      T) tags="$v" ;;
      A) DS_MOVES_ANY[$type]="$v" ;;
      M) merged="$v" ;;
    esac
  done < <(jq -r --argjson q "$q" --arg type "$type" "$_DS_JQ_MODEL" <<< "$json" 2>/dev/null)
  DS_TAGS[$type]="${tags//$_DS_US/$'\n'}"
  DS_PROB[$type]="${DS_PROB[$type]%$'\n'}"
  # the arrays, from the merged type: what was another store's of this type cleared first
  for key in "${!DS_ATTR[@]}"; do [[ "$key" != "$type$_DS_US"* ]] || unset 'DS_ATTR[$key]'; done
  for key in "${!DS_FKINDS[@]}" "${!DS_CATEGORY[@]}" "${!DS_MOVES[@]}" "${!DS_CAPK[@]}" "${!DS_LIFE[@]}" "${!DS_SUMMARY[@]}"; do
    [[ "$key" != "$type$_DS_US"* ]] || unset "DS_FKINDS[$key]" "DS_CATEGORY[$key]" "DS_MOVES[$key]" "DS_CAPK[$key]" "DS_CAPJ[$key]" "DS_LIFE[$key]" "DS_SUMMARY[$key]"
  done
  DS_JSON[$type]="$merged" DS_SCHEMA[$type]=$(jq -c '.schema // {}' <<< "$merged")
  DS_VALIDATES[$type]=$(jq -c '.validates // {}' <<< "$merged")
  DS_STATES[$type]="" DS_CLOSED[$type]="" DS_QUEUE[$type]="" DS_DONE[$type]=""
  local f a x c k
  while IFS=$'\t' read -r t v; do
    case "$t" in
      K) DS_KINDS[$type]="$v" ;;
      X) DS_OPEN[$type]="$v" ;;
      F) DS_FIELDS[$type]="$v" ;;
      Q) DS_REQUIRED[$type]="$v" ;;
      D) DS_KIND_DEFAULT[$type]="$v" ;;
      S) DS_STATE_DEFAULT[$type]="$v" ;;
      C) DS_STATES[$type]+="${DS_STATES[$type]:+ }${v%%=*}" DS_CATEGORY[$type$_DS_US${v%%=*}]="${v#*=}" ;;
      V) DS_MOVES[$type$_DS_US${v%%=*}]="${v#*=}" ;;
      P) IFS="$_DS_US" read -r f k x <<< "$v"; DS_CAPK[$type$_DS_US$f]="$k" DS_CAPJ[$type$_DS_US$f]="$x" ;;
      L) IFS="$_DS_US" read -r k f a x <<< "$v"; DS_LIFE[$type$_DS_US$k]="$f ${a:--} $x" ;;
      Y) DS_SUMMARY[$type$_DS_US${v%%"$_DS_US"*}]="${v#*"$_DS_US"}" ;;
      A) IFS="$_DS_US" read -r f a x <<< "$v"
         DS_ATTR[$type$_DS_US$f$_DS_US$a]="$x"
         [[ "$a" != kinds ]] || DS_FKINDS[$type$_DS_US$f]="$x" ;;
    esac
  done < <(jq -r "$_DS_JQ_REFLECT" <<< "$merged" 2>/dev/null)
  for t in ${DS_STATES[$type]}; do
    c="${DS_CATEGORY[$type$_DS_US$t]}"
    [[ -n "${DS_DONE[$type]}" || "$c" != done ]] || DS_DONE[$type]="$t"
    case "$c" in
      done|dropped) DS_CLOSED[$type]+="${DS_CLOSED[$type]:+ }$t" ;;
      open) DS_QUEUE[$type]="$t" ;;
    esac
  done
  [[ -n "${DS_FIELDS[$type]:-}" ]] || { DSM_SCHEMA_WHY="the $type schemas have no fields: dsm schema show anfs/$type"; return 69; }
  DS_LOADED[$type]="$dir$_DS_US"
}

_ds_in() { [[ " $2 " == *" $1 "* ]]; }

dsm_schema_kind_type() {
  local kind="$1" t all=""
  shift
  for t in "$@"; do
    dsm_schema_load "$t" || return
    if _ds_in "$kind" "${DS_KINDS[$t]}"; then REPLY="$t"; return 0; fi
    all+="${all:+ }${DS_KINDS[$t]}"
  done
  REPLY="" DSM_SCHEMA_WHY="no kind $kind: one of ${all// /, }"
  return 1
}

dsm_schema_record_type() {
  local type="$1" kind="$2" t
  shift 2
  REPLY="" KIND="" DSM_SCHEMA_FIELD=type
  [[ -n "$type" ]] || { DSM_SCHEMA_WHY="no type: a record has type: (one of $*) and kind:"; return 1; }
  _ds_in "$type" "$*" || { DSM_SCHEMA_WHY="type: $type is no type of the store's schemas (one of ${*// /, }): a record's sort is its kind:"; return 1; }
  dsm_schema_load "$type" || return
  DSM_SCHEMA_FIELD=kind
  [[ -n "$kind" ]] || { DSM_SCHEMA_WHY="no kind: one of ${DS_KINDS[$type]// /, }"; return 1; }
  _ds_in "$kind" "${DS_KINDS[$type]}" || { DSM_SCHEMA_WHY="kind: $kind is not one of ${DS_KINDS[$type]// /, }"; return 1; }
  REPLY="$type" KIND="$kind" DSM_SCHEMA_FIELD=""
}

dsm_schema_kinds() { REPLY="${DS_KINDS[$1]:-}"; }

dsm_schema_has() {
  local k="${DS_FKINDS[$1$_DS_US$3]:-}"
  _ds_in "$3" "${DS_FIELDS[$1]:-}" || return 1
  [[ -z "$k" || -z "$2" ]] || _ds_in "$2" "$k"
}

dsm_schema_fields() {
  local f out=""
  if [[ -z "${2:-}" ]]; then REPLY="${DS_FIELDS[$1]:-}"; return 0; fi
  for f in ${DS_FIELDS[$1]:-}; do ! dsm_schema_has "$1" "$2" "$f" || out+="${out:+ }$f"; done
  REPLY="$out"
}

dsm_schema_required() {
  local f out=""
  for f in ${DS_REQUIRED[$1]:-}; do
    if [[ -z "${2:-}" ]] || dsm_schema_has "$1" "$2" "$f"; then out+="${out:+ }$f"; fi
  done
  # x-anfs-required: the kinds a field is required on, beside the schema's required
  if [[ -n "${2:-}" ]]; then
    for f in ${DS_FIELDS[$1]:-}; do
      if _ds_in "$2" "${DS_ATTR[$1$_DS_US$f${_DS_US}required]:-}" && ! _ds_in "$f" "$out"; then out+="${out:+ }$f"; fi
    done
  fi
  REPLY="$out"
}

dsm_schema_attr() { REPLY="${DS_ATTR[$1$_DS_US$2$_DS_US$3]:-}"; }

dsm_schema_refs() {
  local f out=""
  for f in ${DS_FIELDS[$1]:-}; do
    [[ -n "${DS_ATTR[$1$_DS_US$f${_DS_US}class]:-}" && -z "${DS_ATTR[$1$_DS_US$f${_DS_US}external]:-}" ]] || continue
    [[ -z "${DS_ATTR[$1$_DS_US$f${_DS_US}polymorphic]:-}" ]] || continue
    [[ -z "${2:-}" ]] || dsm_schema_has "$1" "$2" "$f" || continue
    out+="${out:+ }$f"
  done
  REPLY="$out"
}

dsm_schema_capable() { [[ -n "${DS_CAPJ[$1$_DS_US$2]+x}" ]] && _ds_in "$3" "${DS_CAPK[$1$_DS_US$2]}"; }

dsm_schema_capability() {
  REPLY=""
  [[ -n "${DS_CAPJ[$1$_DS_US$2]+x}" ]] || return 1
  REPLY=$(jq -r --arg p "$3" 'getpath($p | split(".")) // "" | if type == "array" then map(tostring) | join(" ") elif type == "object" then tojson else tostring end' \
    <<< "${DS_CAPJ[$1$_DS_US$2]}" 2>/dev/null) || REPLY=""
}

dsm_schema_capability_json() {
  REPLY=""
  [[ -n "${DS_CAPJ[$1$_DS_US$2]+x}" ]] || return 1
  REPLY=$(jq -c --arg p "${3:-}" 'if $p == "" then . else getpath($p | split(".")) end' <<< "${DS_CAPJ[$1$_DS_US$2]}" 2>/dev/null) || REPLY=null
}

dsm_schema_generated_by() {
  dsm_schema_capable "$1" generated "$2" || { REPLY=""; return 1; }
  dsm_schema_capability "$1" generated "by.$2"
}

dsm_schema_workflow() {
  local l="${DS_LIFE[$1$_DS_US$2]:-}" w
  REPLY="" QL_VALUES="" QL_CATS="" QL_INITIAL=""
  if [[ -z "$l" ]]; then
    # a kind of a type with states (an item's): the type's, its field the store's state role
    dsm_schema_capable "$1" workflow "$2" && [[ -n "${DS_STATES[$1]:-}" ]] || return 1
    REPLY=state QL_VALUES="${DS_STATES[$1]}"
    for w in ${DS_STATES[$1]}; do QL_CATS+="${QL_CATS:+ }$w=${DS_CATEGORY[$1$_DS_US$w]:-}"; done
    return 0
  fi
  read -r REPLY QL_INITIAL QL_CATS <<< "$l"
  [[ "$QL_INITIAL" != - ]] || QL_INITIAL=""
  for w in $QL_CATS; do QL_VALUES+="${QL_VALUES:+ }${w%%=*}"; done
}

dsm_schema_workflow_category() {
  local w
  REPLY=""
  dsm_schema_workflow "$1" "$2" || return 1
  for w in $QL_CATS; do [[ "${w%%=*}" != "$3" ]] || { REPLY="${w#*=}"; return 0; }; done
  return 1
}

dsm_schema_values() {
  local type="$1" kind="$2" field="$3"
  if [[ -n "${DS_LIFE[$type$_DS_US$kind]:-}" ]] && dsm_schema_workflow "$type" "$kind" && [[ "$REPLY" == "$field" ]]; then REPLY="$QL_VALUES"; return 0; fi
  if [[ "$field" == state && -n "${DS_STATES[$type]:-}" ]]; then REPLY="${DS_STATES[$type]}"; return 0; fi
  if [[ "$field" == kind ]]; then REPLY="${DS_KINDS[$type]:-}"; return 0; fi
  REPLY="${DS_ATTR[$type$_DS_US$field${_DS_US}enum]:-}"
}

dsm_schema_summary() {
  REPLY="${DS_SUMMARY[$1$_DS_US${2:-default}]-${DS_SUMMARY[$1${_DS_US}default]:-}}"
}

dsm_schema_columns() {
  local type="$1" kind="${2:-}" e name head f out="" rest=""
  local -A in=()
  QC_SUMMARY="" QC_REST=""
  dsm_schema_summary "$type" "$kind"
  for e in $REPLY; do
    name="${e%%:*}" head=""
    [[ "$e" != *:* ]] || head="${e#*:}"
    in[$name]=1
    if dsm_schema_has "$type" "$kind" "$name"; then
      if [[ -z "$head" ]]; then
        case "$name" in
          id) head="${kind:-$type}" ;;
          *_ids) head="${name%_ids}" ;;
          *_id) head="${name%_id}" ;;
          *) head="$name" ;;
        esac
        head="${head^^}"
      fi
      out+="${out:+ }$head:$name${DS_ATTR[$type$_DS_US$name${_DS_US}mark]:-}"
    else
      out+="${out:+ }@$e"
    fi
  done
  dsm_schema_fields "$type" "$kind"
  for f in $REPLY; do
    [[ -z "${in[$f]:-}" ]] || continue
    rest+="${rest:+ }:$f${DS_ATTR[$type$_DS_US$f${_DS_US}mark]:-}"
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
# length, range, format; 1 with DSM_SCHEMA_WHY. REPLY its JSON
_qq_scalar() {
  local type="$1" field="$2" ty="$3" v="$4" item="${5:-}" a enum pat fmt mn mx lmin lmax
  a="$type$_DS_US$field$_DS_US"
  enum="${DS_ATTR[${a}enum]:-}" pat="${DS_ATTR[${a}pattern]:-}" fmt="${DS_ATTR[${a}format]:-}"
  lmin="${DS_ATTR[${a}min_length]:-}" lmax="${DS_ATTR[${a}max_length]:-}"
  mn="${DS_ATTR[${a}minimum]:-}" mx="${DS_ATTR[${a}maximum]:-}"
  local what="$field${item:+ $item}"
  case "$ty" in
    integer|number)
      if [[ "$ty" == integer ]]; then [[ "$v" =~ ^-?[0-9]+$ ]] || { DSM_SCHEMA_WHY="$what: a whole number${mn:+ from $mn}${mx:+ to $mx}"; return 1; }
      else [[ "$v" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || { DSM_SCHEMA_WHY="$what: a number"; return 1; }
      fi
      if [[ -n "$mn" ]] && jq -en --argjson v "$v" --argjson m "$mn" '$v < $m' >/dev/null; then DSM_SCHEMA_WHY="$what: $mn to ${mx:-any}"; return 1; fi
      if [[ -n "$mx" ]] && jq -en --argjson v "$v" --argjson m "$mx" '$v > $m' >/dev/null; then DSM_SCHEMA_WHY="$what: ${mn:-any} to $mx"; return 1; fi
      REPLY="$v" ;;
    boolean)
      case "$v" in true|yes) REPLY=true ;; false|no) REPLY=false ;; *) DSM_SCHEMA_WHY="$what: true or false"; return 1 ;; esac ;;
    object|array|oneOf)
      DSM_SCHEMA_WHY="$what: a map, not set by an assignment (its tool's command writes it)"; return 1 ;;
    *)
      [[ "$v" != *$'\n'* ]] || { DSM_SCHEMA_WHY="$what: one line"; return 1; }
      [[ -z "$enum" ]] || _ds_in "$v" "$enum" || { DSM_SCHEMA_WHY="$what: one of ${enum// /, }"; return 1; }
      [[ -z "$lmin" ]] || (( ${#v} >= lmin )) || { DSM_SCHEMA_WHY="$what: at least $lmin characters"; return 1; }
      [[ -z "$lmax" ]] || (( ${#v} <= lmax )) || { DSM_SCHEMA_WHY="$what: at most $lmax characters (it is ${#v})"; return 1; }
      case "$fmt" in
        date-time) [[ "$v" =~ $_DS_TIME_RE ]] || { DSM_SCHEMA_WHY="$what: a time, ISO 8601 with its offset (2026-12-29T14:00:00+08:00)"; return 1; } ;;
        date) [[ "$v" =~ $_DS_DATE_RE ]] || { DSM_SCHEMA_WHY="$what: a date (2026-12-29)"; return 1; } ;;
      esac
      if [[ -n "$pat" ]] && ! jq -en --arg v "$v" --arg p "$pat" '$v | test($p)' >/dev/null 2>&1; then
        DSM_SCHEMA_WHY="$what: $v does not match $pat"; return 1
      fi
      _qq_json_str "$v" ;;
  esac
}

dsm_schema_check() {
  local type="$1" kind="$2" field="$3" v="$4" ty values w out=""
  DSM_SCHEMA_WHY="" REPLY=""
  _ds_in "$field" "${DS_FIELDS[$type]:-}" || { DSM_SCHEMA_WHY="$field: no field of the $type schemas"; return 1; }
  [[ -z "$kind" ]] || dsm_schema_has "$type" "$kind" "$field" ||
    { DSM_SCHEMA_WHY="kind $kind has no $field (the kinds that have it: ${DS_FKINDS[$type$_DS_US$field]// /, })"; return 1; }
  [[ -n "$v" && "$v" != - ]] || return 0
  ty="${DS_ATTR[$type$_DS_US$field${_DS_US}type]:-string}"
  dsm_schema_values "$type" "$kind" "$field"; values="$REPLY"
  if [[ "$ty" == oneOf ]]; then
    # a value or a list of the same (needs: person): its enum the one
    ty=string
    [[ -z "${DS_ATTR[$type$_DS_US$field${_DS_US}enum]:-}" ]] || values="${DS_ATTR[$type$_DS_US$field${_DS_US}enum]}"
  fi
  if [[ "$ty" == array ]]; then
    local ity="${DS_ATTR[$type$_DS_US$field${_DS_US}items]:-string}"
    local -a ws=()
    IFS=', ' read -ra ws <<< "$v"
    for w in "${ws[@]}"; do
      [[ -n "$w" ]] || continue
      [[ -z "$values" ]] || _ds_in "$w" "$values" || { DSM_SCHEMA_WHY="$field: $w is not one of ${values// /, }"; return 1; }
      _qq_scalar "$type" "$field" "$ity" "$w" "$w" || return 1
      out+="${out:+,}$REPLY"
    done
    REPLY="[$out]"
    return 0
  fi
  [[ -z "$values" ]] || _ds_in "$v" "$values" || { DSM_SCHEMA_WHY="$field: one of ${values// /, }"; return 1; }
  _qq_scalar "$type" "$field" "$ty" "$v"
}

dsm_schema_assign() {
  local type="$1" kind="$2" a f v
  shift 2
  QA_FIELDS=() QA_VALUES=() QA_JSON=()
  DSM_SCHEMA_WHY="" DSM_SCHEMA_FIELD=""
  for a in "$@"; do
    [[ "$a" == ?*=* ]] || { DSM_SCHEMA_WHY="$a: a change is <field>=<value>"; return 1; }
    f="${a%%=*}" v="${a#*=}" DSM_SCHEMA_FIELD="$f"
    ! _ds_in "$f" "${QA_FIELDS[*]:-}" || { DSM_SCHEMA_WHY="$f: given twice"; return 1; }
    if [[ "${DS_ATTR[$type$_DS_US$f${_DS_US}writer]:-}" == person ]] && declare -F anfs_actor_agent >/dev/null && anfs_actor_agent; then
      DSM_SCHEMA_WHY="$f is the person's to write, never an agent's (${ANFS_ACTOR:-an agent}): ask the person"
      return 77
    fi
    dsm_schema_check "$type" "$kind" "$f" "$v" || return 1
    QA_FIELDS+=("$f") QA_VALUES+=("$v") QA_JSON+=("$REPLY")
  done
  DSM_SCHEMA_FIELD=""
}

# jq: a record's fields (but type and kind), a line each: field US its value as typed (a list
# comma-joined), "{map}" for a map or a list of maps (its tool's to write, never checked here)
# shellcheck disable=SC2016
_DS_JQ_RECORD='
. as $r | keys_unsorted[] as $k | select($k != "type" and $k != "kind") | [$k, ($r[$k] | if type == "array" and any(.[]; type == "object" or type == "array") then "{map}" elif type == "array" then map(tostring) | join(",") elif type == "object" then "{map}" elif . == null then "" else tostring end)] | join("\u001f")'

dsm_schema_record_rules() {
  local types="$1" fm="$2" type kind k v f row
  local -A has=()
  type=$(jq -r '.type // "" | tostring' <<< "$fm" 2>/dev/null) kind=$(jq -r '.kind // "" | tostring' <<< "$fm" 2>/dev/null)
  if ! dsm_schema_record_type "$type" "$kind" $types; then
    printf '%s\n' "${DSM_SCHEMA_FIELD:-type}${_DS_US}${DSM_SCHEMA_FIELD:-type}${_DS_US}error$_DS_US$DSM_SCHEMA_WHY"
    return 0
  fi
  type="$REPLY"
  while IFS="$_DS_US" read -r k v; do
    [[ -n "$k" ]] || continue
    has[$k]=1
    # an x- key is OKF's extension: kept by every writer, never checked (patternProperties ^x-)
    [[ "$k" != x-* ]] || continue
    if ! _ds_in "$k" "${DS_FIELDS[$type]}"; then
      if [[ "${DS_OPEN[$type]:-open}" == closed ]]; then
        printf '%s\n' "$k${_DS_US}field${_DS_US}error${_DS_US}unknown field: $k (undeclared: the store's $type schemas have none, nor its store.yml's schemas: anfs/$type fields; an extension is x-$k)"
      else
        printf '%s\n' "$k${_DS_US}field${_DS_US}warning${_DS_US}unknown field: $k (kept, never read)"
      fi
      continue
    fi
    if ! dsm_schema_has "$type" "$kind" "$k"; then
      printf '%s\n' "$k${_DS_US}field${_DS_US}warning${_DS_US}$k: kind $kind has none (the kinds that have it: ${DS_FKINDS[$type$_DS_US$k]// /, })"; continue
    fi
    # a map is its tool's to write, never checked here: as JSON ({map}), or as the store's index
    # keeps a flow map, its text ({by: <actor>, at: <time>})
    [[ "$v" != "{map}" && "$v" != \{*\} ]] || continue
    [[ -n "$v" ]] || continue
    dsm_schema_check "$type" "$kind" "$k" "$v" ||
      printf '%s\n' "$k${_DS_US}enum${_DS_US}error$_DS_US$DSM_SCHEMA_WHY"
  done < <(jq -r "$_DS_JQ_RECORD" <<< "$fm" 2>/dev/null)
  dsm_schema_required "$type" "$kind"
  for f in $REPLY; do
    [[ "$f" == type || "$f" == kind || -n "${has[$f]:-}" ]] || printf '%s\n' "$f${_DS_US}required${_DS_US}error${_DS_US}no $f"
  done
  return 0
}

# jq: the store's validates ($v) over records [{id, file, fields}], each state's category $cat, the
# kinds that have each field $fk and the values each record inherits $inh ({id: {field: value}}):
# a line for each rule a record breaks (Rails' messages, as the SDK's models give them). A field
# is validated on the kinds that have it, a rule only while if: or unless: holds
# shellcheck disable=SC2016
_DS_JQ_VALIDATES='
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

dsm_schema_validates() {
  local type="$1" file="$2" inh="${3:-}"
  [[ -n "$inh" ]] || inh="{}"
  [[ "${DS_VALIDATES[$type]:-"{}"}" != "{}" ]] || return 0
  local st cat="{}" fk="{}" k
  for st in ${DS_STATES[$type]:-}; do cat=$(jq -c --arg s "$st" --arg c "${DS_CATEGORY[$type$_DS_US$st]}" '.[$s] = $c' <<< "$cat"); done
  for k in "${!DS_FKINDS[@]}"; do
    [[ "$k" == "$type$_DS_US"* ]] || continue
    fk=$(jq -c --arg k "${k#"$type$_DS_US"}" --arg v "${DS_FKINDS[$k]}" '.[$k] = ($v | split(" "))' <<< "$fk")
  done
  jq -r --argjson v "${DS_VALIDATES[$type]}" --argjson cat "$cat" --argjson fk "$fk" --argjson inh "$inh" "$_DS_JQ_VALIDATES" "$file"
}
