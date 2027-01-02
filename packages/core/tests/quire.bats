#!/usr/bin/env bats
# lib/anfs/quire.sh: Quire by reflection, the one library the tools read their records' data
# through (yardstick, anfs-6blnc Q1, Q2). A made-up type (fixtures/quire: gadget, its kinds
# sprocket, flange and doohickey, known to no tool) proves a kind needs no code: its fields,
# values, required ones, references, lifecycle and capabilities come from the schema alone. Then
# Quire's own two types (the quire package's data, through its command), and a store's model.
# Run: _ANFS_TEST_UNSET=<a harness's variable prefix> timeout 120 bats packages/core/tests/quire.bats </dev/null

load not

bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd -P)"
  QUIRE_PKG="$(cd "$BATS_TEST_DIRNAME/../../quire" && pwd -P)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$HOME"
  export ANFS_LOG=off ANFS_LIB="$LIB"
  FAKE="$BATS_TEST_DIRNAME/fixtures/quire"
  STORE="$BATS_TEST_TMPDIR/store"
  mkdir -p "$STORE"
  source "$LIB/bash.sh"
  source "$LIB/log.sh"
  source "$LIB/quire.sh"
}

fake() { PATH="$FAKE:$(dirname "$(command -v jq)"):$(dirname "$(command -v yq)"):/usr/bin:/bin"; }
real() { PATH="$QUIRE_PKG/home/.local/bin:$(dirname "$(command -v jq)"):$(dirname "$(command -v yq)"):/usr/bin:/bin"; }

@test "a made-up type: its kinds, fields by kind, required by kind, references, from the schema alone" {
  fake
  anfs_quire_load gadget
  anfs_quire_kinds gadget; [ "$REPLY" = "sprocket flange doohickey" ]
  anfs_quire_fields gadget; [ "$REPLY" = "type id kind state title teeth flange_id phase colour parts_ids made_at inspected" ]
  anfs_quire_fields gadget sprocket; [ "$REPLY" = "type id kind state title teeth flange_id colour parts_ids made_at inspected" ]
  anfs_quire_fields gadget doohickey; [ "$REPLY" = "type id kind state title phase colour parts_ids made_at inspected" ]
  anfs_quire_has gadget sprocket teeth
  not anfs_quire_has gadget flange teeth
  not anfs_quire_has gadget flange nosuch
  anfs_quire_required gadget; [ "$REPLY" = "type id kind state" ]
  anfs_quire_required gadget sprocket; [ "$REPLY" = "type id kind state teeth" ]
  anfs_quire_required gadget flange; [ "$REPLY" = "type id kind state" ]
  anfs_quire_refs gadget; [ "$REPLY" = "flange_id parts_ids" ]
  anfs_quire_refs gadget flange; [ "$REPLY" = "parts_ids" ]
  anfs_quire_attr gadget flange_id class; [ "$REPLY" = gadget ]
  anfs_quire_attr gadget flange_id target; [ "$REPLY" = flange ]
  anfs_quire_attr gadget parts_ids many; [ "$REPLY" = true ]
  anfs_quire_attr gadget id type; [ "$REPLY" = string ]   # its $ref resolved
  anfs_quire_attr gadget title description; [ "$REPLY" = "Its title." ]
  anfs_quire_attr gadget inspected writer; [ "$REPLY" = person ]
}

@test "a made-up type: its workflow, a kind's lifecycle, its capabilities by kind, the tool of a generated kind" {
  fake
  anfs_quire_load gadget
  [ "${QQ_STATES[gadget]}" = "new queued spinning shipped scrapped" ]
  [ "${QQ_CLOSED[gadget]}" = "shipped scrapped" ]
  [ "${QQ_QUEUE[gadget]}" = queued ]
  [ "${QQ_DONE[gadget]}" = shipped ]
  [ "${QQ_STATE_DEFAULT[gadget]}" = new ]
  [ "${QQ_KIND_DEFAULT[gadget]}" = sprocket ]
  anfs_quire_lifecycle gadget doohickey; [ "$REPLY" = phase ]; [ "$QL_VALUES" = "sketch built retired" ]
  not anfs_quire_lifecycle gadget sprocket
  anfs_quire_values gadget doohickey phase; [ "$REPLY" = "sketch built retired" ]
  anfs_quire_values gadget sprocket state; [ "$REPLY" = "new queued spinning shipped scrapped" ]
  anfs_quire_values gadget sprocket kind; [ "$REPLY" = "sprocket flange doohickey" ]
  anfs_quire_values gadget sprocket colour; [ "$REPLY" = "red blue" ]
  anfs_quire_capable gadget rollup flange
  not anfs_quire_capable gadget rollup sprocket
  not anfs_quire_capable gadget nosuch flange
  anfs_quire_capability gadget rollup under; [ "$REPLY" = flange_id ]
  anfs_quire_generated_by gadget doohickey; [ "$REPLY" = gizmotool ]
  not anfs_quire_generated_by gadget sprocket
}

@test "a made-up type: a list's columns from its x-quire-summary (trinket): each kind's or the default, headed and typed, the rest JSON only" {
  fake
  anfs_quire_load gadget
  anfs_quire_summary gadget; [ "$REPLY" = "id kind state wear title" ]
  anfs_quire_summary gadget sprocket; [ "$REPLY" = "id:COG teeth flange_id spin" ]
  # a kind with none: the type's default
  anfs_quire_summary gadget flange; [ "$REPLY" = "id kind state wear title" ]
  # a field headed by its name (id by the type's, a reference's without _id) and typed as a list
  # types it; a name no field (wear) is the tool's to derive: @
  anfs_quire_columns gadget
  [ "$QC_SUMMARY" = "GADGET:id KIND:kind STATE:state @wear TITLE:title" ]
  [ "$QC_REST" = ":type :teeth# :flange_id :phase :colour :parts_ids[] :made_at :inspected{}" ]
  # a kind's: its own header (id:COG), its fields only (no phase)
  anfs_quire_columns gadget sprocket
  [ "$QC_SUMMARY" = "COG:id TEETH:teeth# FLANGE:flange_id @spin" ]
  [ "$QC_REST" = ":type :kind :state :title :colour :parts_ids[] :made_at :inspected{}" ]
  # a field of another kind in a kind's summary is derived there (doohickey has no teeth)
  anfs_quire_columns gadget doohickey
  [ "$QC_SUMMARY" = "DOOHICKEY:id KIND:kind STATE:state @wear TITLE:title" ]
  # the marks: a number #, a list of maps {}, a string none
  anfs_quire_attr gadget teeth mark; [ "$REPLY" = "#" ]
  anfs_quire_attr gadget inspected mark; [ "$REPLY" = "{}" ]
  anfs_quire_attr gadget title mark; [ "$REPLY" = "" ]
  # Quire's own: the item's default (wim list's), a report's (a ratio: #), a unit's counts derived
  real
  anfs_quire_load item
  anfs_quire_columns item
  [ "$QC_SUMMARY" = "ITEM:id NAME:name KIND:kind STATE:state @progress UNIT:unit_id TITLE:title" ]
  [[ " $QC_REST " == *" :blocked_by_ids[] "* && " $QC_REST " == *" :priority# "* && " $QC_REST " == *" :verified{} "* ]]
  anfs_quire_load document
  anfs_quire_columns document report
  [ "$QC_SUMMARY" = "REPORT:id @name ENTRY:entry @findings_count COVERAGE:coverage#" ]
  anfs_quire_columns document unit
  [ "$QC_SUMMARY" = "UNIT:id STATE:state @items @open @done OBJECTIVE:objective" ]
}

@test "a made-up type: a value checked by its field's schema and the kind's values, given as the store engine takes it" {
  fake
  anfs_quire_load gadget
  anfs_quire_check gadget sprocket teeth 12; [ "$REPLY" = 12 ]
  not anfs_quire_check gadget sprocket teeth 2; [ "$ANFS_QUIRE_WHY" = "teeth: 3 to 60" ]
  not anfs_quire_check gadget sprocket teeth x
  not anfs_quire_check gadget flange teeth 12; [[ "$ANFS_QUIRE_WHY" == "kind flange has no teeth (the kinds that have it: sprocket)" ]]
  anfs_quire_check gadget doohickey phase built; [ "$REPLY" = '"built"' ]
  not anfs_quire_check gadget doohickey phase shipped; [ "$ANFS_QUIRE_WHY" = "phase: one of sketch, built, retired" ]
  anfs_quire_check gadget flange state spinning; [ "$REPLY" = '"spinning"' ]
  not anfs_quire_check gadget flange state done
  not anfs_quire_check gadget flange kind widget
  anfs_quire_check gadget flange colour red
  not anfs_quire_check gadget flange colour green
  not anfs_quire_check gadget flange title "a title of more than twenty"
  anfs_quire_check gadget flange parts_ids "g-1,g-2 g-3"; [ "$REPLY" = '["g-1","g-2","g-3"]' ]
  anfs_quire_check gadget flange made_at 2026-12-31T10:00:00+08:00
  not anfs_quire_check gadget flange made_at yesterday
  not anfs_quire_check gadget flange inspected someone   # a list of maps: its tool's
  not anfs_quire_check gadget flange nosuch 1
  # empty, or -: taken out
  anfs_quire_check gadget sprocket teeth -; [ -z "$REPLY" ]
}

@test "assignments: each checked, once; a field only the person writes refused to an agent (77)" {
  fake
  anfs_quire_load gadget
  anfs_quire_assign gadget sprocket teeth=20 colour=blue parts_ids=a,b
  [ "${QA_FIELDS[*]}" = "teeth colour parts_ids" ]
  [ "${QA_JSON[*]}" = '20 "blue" ["a","b"]' ]
  not anfs_quire_assign gadget sprocket teeth=20 teeth=21; [ "$ANFS_QUIRE_WHY" = "teeth: given twice" ]
  not anfs_quire_assign gadget sprocket colour; [ "$ANFS_QUIRE_FIELD" = "" ]
  not anfs_quire_assign gadget sprocket colour=pink; [ "$ANFS_QUIRE_FIELD" = colour ]
  local rc=0
  ANFS_ACTOR=agent:test anfs_quire_assign gadget sprocket inspected=me || rc=$?
  [ "$rc" -eq 77 ]
  [[ "$ANFS_QUIRE_WHY" == "inspected is the person's to write"* ]]
}

@test "a record's own rules by its (type, kind): type and kind, required by kind, values, a key of another kind or none" {
  fake
  local out
  out=$(anfs_quire_record_rules gadget '{"type":"gadget","id":"g-1","kind":"sprocket","state":"new","colour":"green","phase":"built","x":1}' | tr '\037' '|')
  [ "$out" = $'colour|enum|error|colour: one of red, blue\nphase|field|warning|phase: kind sprocket has none (the kinds that have it: doohickey)\nx|field|warning|unknown field: x (kept, never read)\nteeth|required|error|no teeth' ]
  out=$(anfs_quire_record_rules gadget '{"type":"widget","id":"w"}' | tr '\037' '|')
  [ "$out" = "type|type|error|type: widget is no type of Quire's here (one of gadget): a record's sort is its kind:" ]
  out=$(anfs_quire_record_rules gadget '{"type":"gadget","id":"g","state":"new"}' | tr '\037' '|')
  [ "$out" = "kind|kind|error|no kind: one of sprocket, flange, doohickey" ]
  out=$(anfs_quire_record_rules gadget '{"type":"gadget","id":"g","kind":"flange","state":"new"}')
  [ -z "$out" ]
}

@test "a kind's type: the first type that has it, loaded as needed; none" {
  real
  local out
  anfs_quire_kind_type unit item document; [ "$REPLY" = document ]
  # a map as the store's index keeps a flow map (its text) is its tool's, never checked
  out=$(anfs_quire_record_rules "item document" '{"type":"document","id":"ux","kind":"unit","state":"active","objective":"o","generated":"{by: someone, at: \"2026-12-16T09:33:00+08:00\"}"}')
  [[ "$out" != *generated* ]] || { echo "$out"; false; }
  anfs_quire_kind_type epic item document; [ "$REPLY" = item ]
  not anfs_quire_kind_type nosuch item document
  [[ "$ANFS_QUIRE_WHY" == "no kind nosuch: one of plan, bug, idea, task, epic, unit, "* ]]
  anfs_quire_record_type document unit item document; [ "$REPLY $KIND" = "document unit" ]
  not anfs_quire_record_type unit "" item document; [ "$ANFS_QUIRE_FIELD" = type ]
}

@test "Quire's own: the item's workflow and its kinds' rules; a unit and a report are kinds of the document" {
  real
  anfs_quire_load item
  [ "${QQ_STATES[item]}" = "draft ready done dropped" ]
  anfs_quire_refs item; [ "$REPLY" = "unit_id epic_id parent_id blocked_by_ids" ]
  anfs_quire_attr item parent_id target; [ "$REPLY" = @same ]
  anfs_quire_attr item epic_id inherit; [ "$REPLY" = parent_id ]
  not anfs_quire_check item epic epic_id anfs-1
  anfs_quire_check item task needs person; [ "$REPLY" = '"person"' ]
  anfs_quire_capable item sections plan
  anfs_quire_load document
  anfs_quire_required document unit; [ "$REPLY" = "type kind state objective" ]
  anfs_quire_check document unit state paused
  not anfs_quire_check document unit state ready
  anfs_quire_generated_by document context; [ "$REPLY" = dsm ]
  anfs_quire_capable document part feature
  anfs_quire_capability document index by; [ "$REPLY" = unit_id ]
  [ -z "${QQ_STATES[document]}" ]
}

@test "a store's model: its states and validates over Quire's, its problems by key, per type" {
  real
  cat > "$STORE/quire.yml" <<'YML'
item:
  states:
    - {name: idea, category: open}
    - {name: doing, category: active}
    - {name: shipped, category: done}
    - {name: dropped, category: dropped}
  validates:
    epic_id: {presence: true, if: open}
document:
  validates:
    objective: {length: {maximum: 40}}
    nosuch: {presence: true}
  states: [{name: x, category: open}]
YML
  ANFS_QUIRE_STORE="$STORE"
  anfs_quire_load item
  [ "${QQ_STATES[item]}" = "idea doing shipped dropped" ]
  [ "${QQ_QUEUE[item]}" = idea ]
  [ -z "${QQ_PROB[item]}" ]
  anfs_quire_load document
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.validates.nosuch: no field of Quire's document schema nor of the store's document.fields"* ]]
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.states: not one of tags, validates, fields"* ]]
  # a key wrong: not applied; the whole validates then none
  [ "${QQ_VALIDATES[document]}" = "{}" ]
  printf '%s' '[{"id":"anfs-1","file":"items/anfs-1.md","fields":{"kind":"task","state":"idea"}},{"id":"anfs-2","file":"items/anfs-2.md","fields":{"kind":"epic","state":"idea"}}]' > "$STORE/r.json"
  [ "$(anfs_quire_validates item "$STORE/r.json" | tr '\037' '|')" = "anfs-1|items/anfs-1.md|epic_id|can't be blank|presence, if open" ]
  # what it inherits is present
  [ -z "$(anfs_quire_validates item "$STORE/r.json" '{"anfs-1":{"epic_id":"anfs-9"}}')" ]
}

@test "Quire's types are closed: an undeclared key an error, an x- key kept unchecked, a store's own fields declared (spigot Q13)" {
  real
  local out
  anfs_quire_load item
  [ "${QQ_OPEN[item]}" = closed ]
  out=$(anfs_quire_record_rules "item document" '{"type":"item","id":"k3j5x9q2ab","title":"T","kind":"task","state":"ready","colour":"red","x-okf-source":"somewhere"}' | tr '\037' '|')
  [ "$out" = "colour|field|error|unknown field: colour (undeclared: Quire's item has none, nor the store's quire.yml item.fields; an extension is x-colour)" ]
  anfs_quire_load document
  [ "${QQ_OPEN[document]}" = closed ]
  # the store's own: declared in its quire.yml, in the type's schema and fields, checked as Quire's are
  cat > "$STORE/quire.yml" <<'YML'
item:
  fields:
    colour: {type: string, enum: [red, blue], description: Its colour.}
    effort: {type: integer, minimum: 1, x-quire-kinds: [task]}
    labels: {type: array, items: {type: string}}
  validates:
    colour: {presence: true}
document:
  fields:
    title: {type: string}
    Bad-name: {type: string}
    ref_id: {type: string, x-quire-association: {class_name: item}}
    shape: {type: object}
    size: {type: integer, x-quire-kinds: [nosuch]}
YML
  ANFS_QUIRE_STORE="$STORE"
  anfs_quire_load item
  [ -z "${QQ_PROB[item]}" ]
  anfs_quire_fields item; [[ " $REPLY " == *" colour effort labels "* ]]
  [ "$(jq -c '.store_fields' <<< "${QQ_JSON[item]}")" = '["colour","effort","labels"]' ]
  [ "$(jq -c '.properties.effort' <<< "${QQ_SCHEMA[item]}")" = '{"type":"integer","minimum":1,"x-quire-kinds":["task"]}' ]
  anfs_quire_has item task effort
  not anfs_quire_has item plan effort
  [ "${QQ_VALIDATES[item]}" = '{"colour":{"presence":true}}' ]
  out=$(anfs_quire_record_rules "item document" '{"type":"item","id":"k3j5x9q2ab","title":"T","kind":"task","state":"ready","colour":"green","effort":2}' | tr '\037' '|')
  [ "$out" = "colour|enum|error|colour: one of red, blue" ]
  out=$(anfs_quire_record_rules "item document" '{"type":"item","id":"k3j5x9q2ab","title":"T","kind":"plan","state":"ready","effort":2}' | tr '\037' '|')
  [ "$out" = "effort|field|warning|effort: kind plan has none (the kinds that have it: task)" ]
  anfs_quire_load document
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.fields.title: Quire's own field: a store declares only fields Quire has not"* ]]
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.fields.Bad-name: a field's name is snake_case"* ]]
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.fields.ref_id: x-quire-association: not one of type, description, enum"*"never a reference"* ]]
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.fields.shape: type: one of string, integer, number, boolean, array"* ]]
  [[ "${QQ_PROB[document]}" == *"quire.yml: document.fields.size: x-quire-kinds: a list of document's kinds"* ]]
  # a wrong fields: is not applied: none of them
  [ "$(jq -c '.store_fields' <<< "${QQ_JSON[document]}")" = '[]' ]
}

@test "quire missing: 69, saying how to install it" {
  PATH="$(dirname "$(command -v jq)"):/usr/bin:/bin"
  local rc=0
  anfs_quire_load item || rc=$?
  [ "$rc" -eq 69 ]
  [ "$ANFS_QUIRE_WHY" = "quire is not installed: ppm install anfs/quire" ]
  fake
  rc=0
  anfs_quire_load nosuch || rc=$?
  [ "$rc" -eq 1 ]
}
