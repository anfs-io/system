#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and items.sh's (I_*, U_*, R_*, IM_*)
# An item changed by a command, not by hand (anfs-zr85): wim create (from a catalog's row too),
# update (its kind's sections, the person's review: verified:) and log create. Sourced by wim for those commands only, after wim.sh, items.sh and graph.sh.
#
# Each one reads the store (_itm_load: dsm record list), hands dsm the values it changed (dsm
# record update KEY=VALUE..., a list as JSON: the store engine writes the front matter, zinc,
# anfs-o3ny7) and the body when it changed it (its ## Log, a kind's sections: --body-from), --if
# the blob it was read at (75 when it changed since); rewrites the generated list of
# the units whose list changed (render's, those units only); commits the files in one commit
# (dsm record commit: git commit --only, Dsm-Item: <id> and --trailer's), unless --no-commit; then
# prints what it did, or with --json the result object (anfs_result). Exit 64 used wrongly, 1
# otherwise (no such item, a refusal), dsm's code when dsm fails.

# An item of a list set (blocked_by_ids, tags): no space, quote, bracket, brace or #
IM_WORD_RE='^[^][:space:]"'"'"'[{}#,]+$'
# The fields update changes: Quire's item schema's (by reflection: _itm_update_fields), but those
# wim writes itself (type, id, when it was made and closed, who generated it); those with a rule
# of wim's own (below, _itm_set_value), the others checked by the schema (core's dsm_schema_check)
IM_UPDATE_OWN="type id created_at closed_at generated"
IM_UPDATE_RULED="state kind title priority unit_id blocked_by_ids needs tags name verified"
IM_NEW_FIELDS="priority repo_names tags objective created_at"
# A time as written (FORMAT.md 2.1: ISO 8601 with its offset)
IM_TIME_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(Z|[+-][0-9]{2}:[0-9]{2})$'
IM_WORD_RE_NEW='^[^][:space:]"'"'"'[{}#,]+$'

# A front matter value of the open item's (W_ID) changed: <key> <value> ("" takes it out), handed to
# dsm as KEY=VALUE when it is written (W_SETS; a list a JSON one: _itm_json_list, a text a JSON
# string: _itm_json_str); a later one for the key replaces it
_itm_set() {
  local k="$1" v="${2-}" j
  for j in "${!W_SETS[@]}"; do
    [[ "${W_SETS[$j]%%=*}" != "$k" ]] || { W_SETS[$j]="$k=$v"; return 0; }
  done
  W_SETS+=("$k=$v")
}

# <text> as a JSON string (a YAML double-quoted scalar: dsm reads it as that text) into REPLY
_itm_json_str() {
  local v="$1"
  v="${v//\\/\\\\}" v="${v//\"/\\\"}" v="${v//$'\t'/\\t}"
  REPLY="\"$v\""
}

# The words <word>... as a JSON list into REPLY ("" for none: the key taken out)
_itm_json_list() {
  local w out=""
  REPLY=""
  [[ $# -gt 0 ]] || return 0
  for w in "$@"; do _itm_json_str "$w"; out+="${out:+,}$REPLY"; done
  REPLY="[$out]"
}

# The store's validations (its quire.yml's item.validates: IM_VALIDATES) over item <id> as it
# would be written: its front matter <fields> (JSON; {} a new item's) with <key>=<value>... over it
# (dsm's form: a list or a text as JSON, else as written; empty takes the key out). The first rule
# it breaks is refused (1), naming the field, the rule and how to give it
_itm_validates_refuse() {
  local id="$1" base="$2" kv json line f msg rule
  shift 2
  _itm_schema
  [[ "$IM_VALIDATES" != "{}" ]] || return 0
  _itm_tmpdir
  json=$(for kv in "$@"; do printf '%s\0' "$kv"; done | jq -Rsc --argjson b "$base" --arg id "$id" '
    split("\u0000") | map(select(. != "")) | [{id: $id, file: "", fields: (reduce .[] as $kv ($b;
      ($kv | index("=")) as $i | $kv[0:$i] as $k | $kv[$i + 1:] as $x
      | if $x == "" then del(.[$k]) elif ($x | test("^[\\[\"{]")) then .[$k] = (try ($x | fromjson) catch $x)
        else .[$k] = $x end))}]')
  printf '%s\n' "$json" > "$IM_TMP/validates.json"
  # what it would inherit (x-quire-inherit): with no value of its own, its parent's (theirs, up)
  local inh="{}" fl via p
  _itm_derive
  for fl in "${!IM_INHERIT[@]}"; do
    via="${IM_INHERIT[$fl]}"
    p=$(jq -r --arg f "$fl" --arg v "$via" '.[0].fields | if (.[$f] // "") == "" then (.[$v] // "") | tostring else "" end' <<< "$json")
    [[ -n "$p" ]] || continue
    _itm_value_of "$p" "$fl"
    [[ -z "$REPLY" ]] || inh=$(jq -c --arg id "$id" --arg f "$fl" --arg x "$REPLY" '.[$id][$f] = $x' <<< "$inh")
  done
  line=$(_itm_validates "$IM_TMP/validates.json" "$inh" | head -n 1)
  [[ -n "$line" ]] || return 0
  IFS="$US" read -r _ _ f msg rule <<< "$line"
  local nx="dsm item update $id $f=<value>"
  [[ -n "$id" ]] || nx="dsm item create --field $f=<value> <title>"
  cli_field_err --exit 1 --next "$nx" "$f" invalid \
    "${id:+$id: }$f $msg (store.yml schemas: anfs/item validates.$f, $rule)"
}

# A change made (W_CHANGED, W_FROM, W_TO: aligned)
_itm_changed() { W_CHANGED+=("$1") W_FROM+=("$2") W_TO+=("$3"); }

# <field>=<value> of update, but state's, as written (into REPLY): priority, unit_id, blocked_by_ids,
# tags, name checked; an empty value (or -) takes the field out. Usage (64) when it is no such value
_itm_set_value() {
  local field="$1" value="${2-}" a
  local -a list=()
  [[ "$value" != - ]] || value=""
  case "$field" in
    priority) [[ -z "$value" || "$value" =~ ^[0-4]$ ]] || cli_field_err priority invalid "priority: 0 (highest) to 4" ;;
    unit_id) [[ -z "$value" || "$value" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_field_err unit_id invalid "unit_id: a unit's id" ;;
    # FORMAT.md 2.4: a word of the letters a-z, or two or three joined by -
    name) [[ -z "$value" || "$value" =~ $IM_NAME_RE ]] || cli_field_err name invalid "name: '$value': a word of the letters a-z, or two or three joined by -" ;;
    # FORMAT.md 2.6: needs is person, or nothing (the step taken)
    needs) [[ -z "$value" || "$value" == person ]] || cli_field_err needs invalid "needs: person, or empty to take it off" ;;
    *_id) [[ -z "$value" || "$value" =~ $IM_WORD_RE ]] || cli_field_err "$field" invalid "$field: an item's id or name" ;;
    blocked_by_ids|tags)
      IFS=',' read -ra list <<< "$value" || true
      value=""
      for a in "${list[@]}"; do
        a="${a#"${a%%[![:space:]]*}"}" a="${a%"${a##*[![:space:]]}"}"
        [[ -n "$a" ]] || continue
        [[ "$a" =~ $IM_WORD_RE ]] || cli_field_err "$field" invalid "$field: '$a': no spaces, quotes, brackets or #"
        _itm_in "$a" "$value" || value+="${value:+ }$a"
      done ;;
  esac
  REPLY="$value"
}

# The text <text> as IFL (its lines) and IFL_END (its front matter's closing line); 1 when it has
# none
_itm_lines_of() {
  local j
  mapfile -t IFL <<< "$1"
  IFL_END=-1
  [[ "${IFL[0]:-}" =~ ^---[[:space:]]*$ ]] || return 1
  for (( j = 1; j < ${#IFL[@]}; j++ )); do
    if [[ "${IFL[$j]}" =~ ^(---|\.\.\.)[[:space:]]*$ ]]; then IFL_END=$j; return 0; fi
  done
  return 1
}

# The item <ref> names, into W_ID, W_REL (its file, the store's), W_FILE (absolute) and _W_BLOB
# (the blob it was read at), its lines into IFL (dsm record show --text); a failure when it is
# none, or a unit
_itm_write_open() {
  local text
  _itm_source "${CLI_OPT[source]:-}" "$1"
  _itm_load
  _itm_find "$1" && [[ "$FOUND" == item ]] ||
    anfs_fail_next "$EX_NOTFOUND" "dsm item list" "$1: no item of $(anfs_display "$IM_SRC") has that id or name"
  W_ID="$REPLY" W_REL="${IT_FILE[$REPLY]}" W_FILE="${IT_PATH[$REPLY]}" _W_BLOB="${IT_BLOB[$REPLY]}"
  W_UNITS=() W_EXTRA=() W_COMMIT="" W_SETS=() W_BODY=false
  text=$(_itm_dsm record show "$W_ID" "${IM_SARGS[@]}" --text)
  _itm_lines_of "$text" || anfs_fail 1 "$(anfs_display "$W_FILE"): its front matter does not close"
}

# The item's changed values (W_SETS) and, when it changed (W_BODY), its body (IFL below its front
# matter) handed to dsm (--if _W_BLOB), then cleared: W_ALIAS the name dsm says it by after
_itm_write_item() {
  local json
  local -a body=()
  if [[ "$W_BODY" == true ]]; then
    body=(--body-from -)
    json=$(_itm_body_lines | _itm_dsm record update "$W_ID" "${W_SETS[@]}" "${IM_SARGS[@]}" "${body[@]}" ${_W_BLOB:+--if "$_W_BLOB"} --json)
  else
    json=$(_itm_dsm record update "$W_ID" "${W_SETS[@]}" "${IM_SARGS[@]}" ${_W_BLOB:+--if "$_W_BLOB"} --json </dev/null)
  fi
  local path moved
  IFS="$US" read -r _W_BLOB W_ALIAS path moved < <(jq -r --arg us "$US" '.result // . | [(.blob // ""), (.name // ""), (.path // ""), (.moved_from // "")] | join($us)' <<< "$json")
  # renamed by the store's place: rule (a title changed): the new path, the old one's deletion
  # committed with it (when git has it)
  if [[ -n "$moved" && -n "$path" ]]; then
    W_FILE="$path"
    if [[ "$W_REL" == */* ]]; then W_REL="${W_REL%/*}/${path##*/}"; else W_REL="${path##*/}"; fi
    ! git -C "$IM_SRC" ls-files --error-unmatch -- "$moved" >/dev/null 2>&1 || W_EXTRA+=("$moved")
  fi
  W_SETS=() W_BODY=false
}

# IFL's body (below its front matter, the blank lines it opens with left to dsm) on stdout
_itm_body_lines() {
  local j=$(( IFL_END + 1 ))
  while (( j < ${#IFL[@]} )) && [[ -z "${IFL[$j]//[[:space:]]/}" ]]; do j=$(( j + 1 )); done
  (( j >= ${#IFL[@]} )) || printf '%s\n' "${IFL[@]:$j}"
}

# Write the item (_itm_write_item: its values, its body when changed), rewrite the lists of units <unit>... whose list changed (W_UNITS:
# their files, the store's), and commit them all with <message> (W_COMMIT: its short hash;
# nothing with --no-commit): the item, the units, W_EXTRA's files (the store's)
_itm_write_close() {
  local msg="$1"
  shift
  _itm_write_item
  _itm_units_render "$@"
  _itm_commit "$msg" "$W_ID" "$W_REL" "${W_UNITS[@]}" "${W_EXTRA[@]}"
}

# Commit <rel>... (the store's files) with <message> and Dsm-Item: <id> (and --trailer's, -m's
# subject): dsm record commit; W_COMMIT its short hash ("" with --no-commit)
_itm_commit() {
  local msg="$1" id="$2" t json
  shift 2
  W_COMMIT=""
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  local -a tr=() rels=()
  for t in "$@"; do _itm_in "$t" "${rels[*]:-}" || rels+=("$t"); done
  if [[ -n "${CLI_OPT[trailer]:-}" ]]; then
    while IFS= read -r t; do [[ -z "$t" ]] || tr+=(--trailer "$t"); done <<< "${CLI_OPT[trailer]}"
  fi
  json=$(_itm_dsm record commit "${rels[@]}" "${IM_SARGS[@]}" -m "${CLI_OPT[message]:-$msg}" --items "$id" "${tr[@]}" --json)
  W_COMMIT=$(jq -r '.result // . | .commit // ""' <<< "$json")
}

# What was done: the text (a line, the commit) or the result object
_itm_write_said() {
  local what="$1" field="$2" from="$3" to="$4" u units=""
  for u in "${W_UNITS[@]}"; do units+="$IM_SRC/$u"$'\n'; done
  if anfs_json_on; then
    anfs_result id "$W_ID" path "$W_FILE" field "$field" from "$from" to "$to" commit "$W_COMMIT" "units[]" "$units"
    return 0
  fi
  anfs_info "$W_ID: $what"
  [[ -z "$W_COMMIT" ]] || anfs_info "committed $W_COMMIT (Dsm-Item: $W_ID)"
}

# wim update <id> <field>=<value>... [--note TEXT] (anfs-gptfs Q6): every change in one write and
# one commit. The changes are checked before the item is read (usage, 64), each field once
# The fields update changes (IM_UPDATE_OWN aside), into REPLY: Quire's item schema's
_itm_update_fields() {
  local f out=""
  _itm_schema
  for f in $IM_ITEM_FIELDS; do _itm_in "$f" "$IM_UPDATE_OWN" || out+="${out:+ }$f"; done
  REPLY="$out"
}

_itm_cmd_update() {
  local ref="$1" note="${CLI_OPT[note]:-}" a f v n msg="" first="" allowed
  shift
  # the store first: its declarations over the schema are what the fields are checked by
  _itm_source "${CLI_OPT[source]:-}" "$ref"
  _itm_update_fields; allowed="$REPLY"
  [[ $# -gt 0 ]] || cli_usage_err "what to change: <field>=<value>... (fields: $allowed)"
  [[ "$note" != *$'\n'* ]] || cli_field_err note invalid "--note: one line"
  local -a fields=() values=()
  local -A seen=()
  for a in "$@"; do
    [[ "$a" == ?*=* ]] || cli_usage_err "$a: a change is <field>=<value> (state=done, priority=1)"
    f="${a%%=*}" v="${a#*=}"
    _itm_in "$f" "$allowed" || cli_field_err "$f" unknown "$f: a field changed is one of: $allowed"
    [[ -z "${seen[$f]:-}" ]] || cli_field_err "$f" invalid "$f: given twice"
    seen[$f]=1
    # a field only the person writes (x-quire-writer: person): never an agent's (77), as a guard's
    # skip is
    dsm_schema_attr item "$f" writer
    if [[ "$REPLY" == person ]] && anfs_actor_agent; then
      anfs_fail 77 "$f is the person's to write (their review of what an agent wrote): an agent ($ANFS_ACTOR) does not; ask the person to run it"
    fi
    if [[ "$f" == state ]]; then
      _itm_in "$v" "$IM_STATES" || cli_field_err state invalid "a state is one of: $IM_STATES"
    elif [[ "$f" == kind ]]; then
      _itm_in "$v" "$IM_KINDS" || cli_field_err kind invalid "a kind is one of: $IM_KINDS"
    elif [[ "$f" == title ]]; then
      [[ -n "${v//[[:space:]]/}" && "$v" != *$'\n'* ]] || cli_field_err title invalid "title: one line of at most 100 characters"
      (( ${#v} <= 100 )) || cli_field_err title too_long "title: one line of at most 100 characters (it is ${#v})"
    elif [[ "$f" == verified ]]; then
      [[ "$v" == true || "$v" =~ ^[A-Za-z0-9_][A-Za-z0-9_.:@/+-]*$ ]] ||
        cli_field_err verified invalid "verified: true (by human:${USER:-$(id -un)}) or who reviewed it (human:<id>); an entry is added, never taken out"
    elif _itm_in "$f" "$IM_UPDATE_RULED" || [[ -n "${IM_REF[$f]+x}" ]]; then
      _itm_set_value "$f" "$v"; v="$REPLY"
    fi
    fields+=("$f") values+=("$v")
  done
  _itm_write_open "$ref"
  # --if <version>: only if the item is at the version its reader had (core AGENTS.md, "The
  # toolkit API": a stale edit is 75, nothing written)
  [[ -z "${CLI_OPT[if]:-}" || "${CLI_OPT[if]}" == "$_W_BLOB" ]] ||
    anfs_fail_next 75 "dsm item show $W_ID" "$W_ID changed since it was read (--if ${CLI_OPT[if]}; it is at ${_W_BLOB:-none}): read it again"
  W_CHANGED=() W_FROM=() W_TO=() W_REOPEN="" W_KIND_TO=""
  local -a units=()
  for n in "${!fields[@]}"; do
    f="${fields[$n]}" v="${values[$n]}"
    case "$f" in
      state) _itm_state_apply "$v" "$note"; units+=("${IT_UNIT[$W_ID]}") ;;
      kind) _itm_kind_apply "$v" "$note"; units+=("${IT_UNIT[$W_ID]}") ;;
      title) _itm_title_apply "$v"; units+=("${IT_UNIT[$W_ID]}") ;;
      verified) _itm_verified_apply "$v" ;;
      *)
        if _itm_in "$f" "$IM_UPDATE_RULED" || [[ -n "${IM_REF[$f]+x}" ]]; then _itm_set_apply "$f" "$v"; units+=(${REPLY:+$REPLY})
        else _itm_field_apply "$f" "$v"
        fi ;;
    esac
  done
  # a kind changed: its fields and references by the new kind's rules (the values as written)
  [[ -z "${W_KIND_TO:-}" ]] || _itm_kind_check "$W_KIND_TO"
  if [[ ${#W_CHANGED[@]} -eq 0 ]]; then
    a=""
    for n in "${!fields[@]}"; do a+="${a:+, }${fields[$n]} ${values[$n]:-unset}"; done
    anfs_info "$W_ID: $a already: nothing changed"
    if anfs_json_on; then anfs_result id "$W_ID" path "$W_FILE" field "${fields[0]}" from "${values[0]}" to "${values[0]}" commit "" "units[]" "" "fields[]" ""; fi
    return 0
  fi
  # the store's model (its store.yml's schemas: anfs/item validates:): the item as it would be
  # written (a store.yml with no validates: has none: the schema not read for it)
  ! LC_ALL=C grep -q '^[[:space:]]*validates:' "$IM_SRC/$DSM_STORE_FILE" 2>/dev/null || _itm_schema
  if [[ "${IM_VALIDATES:-"{}"}" != "{}" ]]; then
    a=$(_itm_dsm record show "$W_ID" "${IM_SARGS[@]}" --json </dev/null)
    _itm_validates_refuse "$W_ID" "$(jq -c '.fields // {}' <<< "$a")" "${W_SETS[@]}"
  fi
  # made active again with no word left: dsm gives it a new one; written once first, so the log
  # says which
  [[ -z "$W_REOPEN" ]] || _itm_alias_reopen_word
  # the subject: a state's new state (acme-k3q7: done), another field's name and value
  for n in "${!W_CHANGED[@]}"; do
    if [[ "${W_CHANGED[$n]}" == state ]]; then msg+="${msg:+, }${W_TO[$n]}"
    else msg+="${msg:+, }${W_CHANGED[$n]} ${W_TO[$n]:-unset}"
    fi
  done
  # the unit's list: the item's unit (and both, when unit_id changed); its kind and title are in it
  local listed=false
  for f in "${W_CHANGED[@]}"; do ! _itm_in "$f" "state unit_id kind title" || listed=true; done
  $listed || units=()
  _itm_write_close "$W_ID: $msg${note:+: $note}" "${units[@]}"
  a=""
  for n in "${!W_CHANGED[@]}"; do a+="${a:+, }${W_CHANGED[$n]} ${W_FROM[$n]:-unset} → ${W_TO[$n]:-unset}"; done
  first="${W_CHANGED[0]}"
  if anfs_json_on; then
    local u us="" fs=""
    for u in "${W_UNITS[@]}"; do us+="$IM_SRC/$u"$'\n'; done
    for f in "${W_CHANGED[@]}"; do fs+="$f"$'\n'; done
    anfs_result id "$W_ID" path "$W_FILE" field "$first" from "${W_FROM[0]}" to "${W_TO[0]}" commit "$W_COMMIT" "units[]" "$us" "fields[]" "$fs"
    return 0
  fi
  anfs_info "$W_ID: $a"
  [[ -z "$W_COMMIT" ]] || anfs_info "committed $W_COMMIT (Dsm-Item: $W_ID)"
}

# kind=<to> (crag Q10: a field like any, through the one verb): kind:, a line in its ## Log; its
# fields and references are checked by the new kind's rules once every change is made
# (_itm_kind_check)
_itm_kind_apply() {
  local to="$1" note="$2" from
  from="${IT_KIND[$W_ID]}"
  if [[ "$from" == "$to" ]]; then
    # its kind already: the sections it lacks, its kind's (a plan's), all the change
    _itm_sections_add "$to"
    [[ -n "$W_ADDED" ]] || return 0
    _itm_actor
    _itm_log_add "- sections added: $W_ADDED ($REPLY)${note:+: $note}"
    _itm_changed sections "" "$W_ADDED"
    return 0
  fi
  _itm_set kind "$to"
  _itm_actor
  _itm_log_add "- kind: ${from:-none} → $to ($REPLY)${note:+: $note}"
  _itm_changed kind "$from" "$to"
  W_KIND_TO="$to"
  _itm_sections_add "$to"
}

# verified=<true|actor>: the person's review of the open item (FORMAT.md 2.1's verified): a {by,
# at} entry added to its verified: list (one begun when it has none); true is the person running
# it, human:<user>
_itm_verified_apply() {
  local by="$1" at entry
  [[ "$by" != true ]] || by="human:${USER:-$(id -un)}"
  _itm_now; _itm_iso "$REPLY"; at="$REPLY"
  entry=$(printf '%s\n' "${IFL[@]:1:$(( IFL_END - 1 ))}" | yq -p=yaml -o=json -I0 '.verified // []' 2>/dev/null) &&
    entry=$(jq -c --arg by "$by" --arg at "$at" 'if type == "array" then . + [{by: $by, at: $at}] else error end' <<< "$entry" 2>/dev/null) ||
    anfs_fail 1 "$W_ID: its verified: is not a list of {by, at}: change it by hand"
  _itm_set verified "$entry"
  _itm_changed verified "" "$by"
}

# <field>=<value> on the open item, a field of Quire's schema with no rule of wim's own: checked
# by the schema for its kind (core's dsm_schema_check: its type, values, the kinds that have it),
# written as JSON; empty, or -, takes it out
_itm_field_apply() {
  local f="$1" v="$2" kind="${W_KIND_TO:-${IT_KIND[$W_ID]}}" from
  dsm_schema_check item "$kind" "$f" "$v" || cli_field_err --exit 1 "$f" invalid "$W_ID: ${DSM_SCHEMA_WHY:-$f: not a value of it}"
  local val="$REPLY"
  from=$(printf '%s\n' "${IFL[@]:1:$(( IFL_END - 1 ))}" | F="$f" yq -p=yaml -o=json -I0 '.[env(F)] // ""' 2>/dev/null) || from=""
  [[ "$from" != '""' ]] || from=""
  [[ "$from" != "$val" ]] || return 0
  _itm_set "$f" "$val"
  _itm_changed "$f" "$from" "${v#-}"
}

# The open item (W_ID) as it would be written with kind <to> against the schema's per-kind rules,
# by reflection (refused, 1, naming the field): a field it has a value of that the kind has not
# (x-quire-kinds); its same-kind references (parent_id) to another kind; the items naming it
# whose references would no longer hold (its children of its old kind, by a same-kind field;
# those naming it by a field whose target is of a kind, as epic_id an epic); a done state the new
# kind derives (rollup: an epic's done is never written)
_itm_kind_check() {
  local to="$1" from="${IT_KIND[$W_ID]}" f v w i bad=""
  _itm_schema
  local -A val=()
  for w in ${IT_LINKS[$W_ID]:-}; do val[${w%%=*}]="${w#*=}"; done
  for f in ${IT_KEYS[$W_ID]:-}; do [[ -n "${val[$f]+x}" ]] || val[$f]=1; done
  for w in "${W_SETS[@]}"; do
    f="${w%%=*}" v="${w#*=}"
    if [[ -z "$v" ]]; then unset 'val[$f]'; else val[$f]="$v"; fi
  done
  for f in "${!IM_FIELD_KINDS[@]}"; do
    [[ -n "${val[$f]:-}" ]] || continue
    _itm_in "$to" "${IM_FIELD_KINDS[$f]}" ||
      cli_field_err --exit 1 --next "dsm item update $W_ID kind=$to $f=-" "$f" invalid \
        "$W_ID: kind $to has no $f (the kinds that have it: ${IM_FIELD_KINDS[$f]// /, }): take it out with it, $f=-"
  done
  for f in "${!IM_REF[@]}"; do
    case "${IM_REF[$f]}" in
      @same)
        v="${val[$f]:-}"
        if [[ -n "$v" && -n "${IT_FILE[$v]:-}" && "${IT_KIND[$v]}" != "$to" ]]; then
          cli_field_err --exit 1 "$f" invalid "$W_ID: $f $v is of kind ${IT_KIND[$v]}, not $to: $f names an item of its own kind"
        fi
        bad=""
        for i in "${IT_IDS[@]}"; do
          _itm_link_of "$i" "$f"; [[ "$REPLY" == "$W_ID" ]] || continue
          [[ "${IT_KIND[$i]}" == "$to" ]] || bad+="${bad:+, }$i"
        done
        [[ -z "$bad" ]] ||
          cli_field_err --exit 1 kind invalid "$W_ID: kind $to: named in $f by $bad, of kind $from: $f names an item of its own kind" ;;
      "") ;;
      *)
        [[ "${IM_REF[$f]}" != "$to" ]] || continue
        bad=""
        for i in "${IT_IDS[@]}"; do
          _itm_link_of "$i" "$f"; [[ "$REPLY" != "$W_ID" ]] || bad+="${bad:+, }$i"
        done
        [[ -z "$bad" ]] ||
          cli_field_err --exit 1 kind invalid "$W_ID: kind $to: named in $f by $bad, which names an item of kind ${IM_REF[$f]}" ;;
    esac
  done
  if _itm_in "$to" "$IM_ROLLUP_KINDS"; then
    v="${IT_STATE[$W_ID]}"
    for w in "${W_SETS[@]}"; do [[ "${w%%=*}" != state ]] || v="${w#*=}"; done
    [[ "${IM_CATEGORY[$v]:-}" != "done" ]] ||
      cli_field_err --exit 1 kind invalid "$W_ID: kind $to: its state $v is derived for kind $to, never written: an open state with it (state=<state>)"
  fi
  return 0
}

# title=<text>: title:, the body's heading that was the old title made the new one; its file
# renamed by the store's place: rule (dsm's, items/<id>-<slug>.md), in the same commit
_itm_title_apply() {
  local to="$1" from j
  from="${IT_TITLE[$W_ID]}"
  [[ "$from" != "$to" ]] || return 0
  _itm_json_str "$to"; _itm_set title "$REPLY"
  for (( j = IFL_END + 1; j < ${#IFL[@]}; j++ )); do
    [[ -z "${IFL[$j]//[[:space:]]/}" ]] && continue
    if [[ "${IFL[$j]}" == "# $from" ]]; then IFL[j]="# $to"; W_BODY=true; fi
    break
  done
  _itm_changed title "$from" "$to"
}

# The open item (W_ID) made active again (FORMAT.md 2.4): it keeps its name (a name is never
# reused, so no other item has it); one with none is given a word (dsm's: W_REOPEN)
_itm_alias_reopen() {
  [[ -z "${IT_ALIAS[$W_ID]}" ]] || return 0
  _itm_set name '""'
  W_REOPEN="$US"
}

# The reopened item written once (not committed) so dsm gives it its new word, then the log line
# and the change that say it
_itm_alias_reopen_word() {
  local from
  IFS="$US" read -r from _ <<< "$W_REOPEN"
  _itm_write_item
  local text
  text=$(_itm_dsm record show "$W_ID" "${IM_SARGS[@]}" --text)
  _itm_lines_of "$text" || true
  _itm_log_add "- name: ${from:-none} → $W_ALIAS"
  _itm_changed name "$from" "$W_ALIAS"
}

# <field>=<value> on the open item (W_ID, IFL): a change when it differs; the units whose list it
# changes into REPLY (unit_id: the old and the new)
_itm_set_apply() {
  local field="$1" value="$2" from line a v units=""
  case "$field" in
    priority) from="${IT_PRIORITY[$W_ID]}" ;;
    unit_id) from="${IT_UNIT[$W_ID]}"
      # a unit by its name too: its id written (a reference holds the id)
      _itm_unit_id "$value"; value="$REPLY"
      [[ -z "$value" || -n "${UT_FILE[$value]:-}" ]] || cli_field_err --exit 1 --next "dsm document list --kind unit" unit_id unknown "unit_id $value: no such unit"
      units="$from $value" ;;
    blocked_by_ids) from="${IT_BLOCKED_BY[$W_ID]}"
      # each an item of the store (a name resolved to its id) or of another store on this
      # machine (anfs-rbv2c: <store id>:<id>, or an id whose prefix is another store's)
      v=""
      for a in $value; do
        _gr_blocked_by_entry "$a"
        [[ "$REPLY" != "$W_ID" ]] || cli_field_err --exit 1 blocked_by_ids invalid "blocked_by_ids: $a is the item itself"
        _itm_in "$REPLY" "$v" || v+="${v:+ }$REPLY"
      done
      value="$v"
      # [lint: cycle], refused at write
      ! _gr_would_cycle "$W_ID" "$value" ||
        cli_field_err --exit 1 blocked_by_ids invalid "blocked_by_ids: a cycle: $W_ID blocked by $REPLY: no order could finish them" ;;
    tags) from="${IT_TAGS[$W_ID]}" ;;
    needs) from="${IT_NEEDS[$W_ID]}" ;;
    # a reference to an item the schema declares (epic_id, parent_id): checked by reflection
    *_id) _itm_link_of "$W_ID" "$field"; from="$REPLY"
      if [[ -n "$value" ]]; then
        _itm_ref_check "$W_ID" "${IT_KIND[$W_ID]}" "$field" "$value" ||
          cli_field_err --exit 1 "$field" invalid "$W_ID: $field $value: $IM_REF_WHY"
        value="$REPLY"
      fi ;;
    name) from="${IT_ALIAS[$W_ID]}" a="$value"
      # FORMAT.md 2.4: an item's is no other item's, open or closed (never reused), nor an id or
      # a unit's
      if [[ -n "$a" ]]; then
        if [[ -n "${IT_FILE[$a]:-}${UT_FILE[$a]:-}" ]]; then cli_field_err --exit "$EX_EXISTS" name taken "name $a: an item's or a unit's id"; fi
        [[ -z "${IT_NAMED[$a]:-}" || "${IT_NAMED[$a]}" == "$W_ID" ]] ||
          cli_field_err --exit "$EX_EXISTS" --next "dsm item show $a" name taken "name $a: ${IT_NAMED[$a]} has it already (a name is never reused)"
      fi ;;
  esac
  REPLY=""
  [[ "$from" != "$value" ]] || return 0
  line="$value"
  # shellcheck disable=SC2086 # the words
  case "$field" in blocked_by_ids|tags) _itm_json_list $value; line="$REPLY" ;; esac
  _itm_set "$field" "$line"
  _itm_changed "$field" "$from" "$value"
  REPLY="$units"
}

# --- wim create ------------------------------------------------------------------------------------

# wim create <title...>: a new item (dsm record create: its id, its word, generated:)
_itm_cmd_create() {
  # a catalog's row made the item (FORMAT.md 2.7): its title the row's
  if [[ -n "${CLI_OPT[from]:-}" ]]; then
    [[ $# -eq 0 ]] || cli_usage_err "--from: the row's feature is its title (no title with it)"
    [[ "${CLI_OPT[from]}" == ?*#?* && "${CLI_OPT[from]}" != */* ]] || cli_usage_err "--from: a feature catalog's row, <unit>#<slug>"
    _itm_create_from_row "${CLI_OPT[from]}"
    return
  fi
  # the store first: its quire.yml's values (a new item's state, the states, the words)
  _itm_source "${CLI_OPT[source]:-}"
  _itm_schema
  local title="$*" kind="${CLI_OPT[kind]:-$IM_KIND_DEFAULT}" state="${CLI_OPT[state]:-$IM_STATE_DEFAULT}" unit="${CLI_OPT[unit]:-}"
  local by="${CLI_OPT[blocked-by]:-}" needs="${CLI_OPT[needs]:-}" body now a text="" aliases="" commit=false json id file url
  local -a fkeys=() fvals=()
  [[ -n "${title//[[:space:]]/}" ]] || cli_field_err title required "an item needs a title"
  [[ "$title" != *$'\n'* ]] || cli_field_err title invalid "a title is one line of at most 100 characters"
  (( ${#title} <= 100 )) || cli_field_err title too_long "a title is one line of at most 100 characters"
  _itm_in "$kind" "$IM_KINDS" || cli_field_err kind invalid "--kind: one of $IM_KINDS"
  _itm_in "$state" "$IM_STATES" || cli_field_err state invalid "--state: one of $IM_STATES"
  [[ "${IM_CATEGORY[$state]:-}" != "done" ]] || ! _itm_in "$kind" "$IM_ROLLUP_KINDS" ||
    cli_field_err --exit 1 state invalid "--state $state: $state is derived for kind $kind (from the items under it), never set"
  [[ -z "$needs" || "$needs" == person ]] || cli_field_err needs invalid "--needs: person"
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}" ]] || cli_usage_err "-m and --trailer are --commit's"
  _itm_new_item_input
  _itm_load
  _itm_unit_id "$unit"; unit="$REPLY"
  [[ -z "$unit" || -n "${UT_FILE[$unit]:-}" ]] || cli_field_err --exit 1 --next "dsm document list --kind unit" unit unknown "$unit: no such unit"
  # a name is one item's, open or closed, never reused: one another item has (or an id, a
  # unit's) is refused, naming it (a retry finds it). A new item that is active gets a word of its
  # own when it is given none (FORMAT.md 2.4: dsm's)
  for a in $aliases; do
    REPLY=""
    if [[ -n "${IT_FILE[$a]:-}${UT_FILE[$a]:-}" ]]; then REPLY="$a"
    elif [[ -n "${IT_NAMED[$a]:-}" ]]; then REPLY="${IT_NAMED[$a]}"
    fi
    [[ -z "$REPLY" ]] || cli_field_err --exit "$EX_EXISTS" --next "dsm item show $a" name taken "--name $a: $REPLY has it already"
  done
  # each reference given (--field epic_id=...): the item it names, of the kind it must be
  local j
  for j in "${!fkeys[@]}"; do
    [[ -n "${IM_REF[${fkeys[$j]}]+x}" ]] || continue
    _itm_ref_check "" "$kind" "${fkeys[$j]}" "${fvals[$j]}" ||
      cli_field_err --exit 1 "${fkeys[$j]}" invalid "--field ${fkeys[$j]}=${fvals[$j]}: $IM_REF_WHY"
    fvals[j]="$REPLY"
  done
  by="${by//,/ }"
  local aa=""
  for a in $by; do _gr_blocked_by_entry "$a"; _itm_in "$REPLY" "$aa" || aa+="${aa:+ }$REPLY"; done
  by="$aa"
  _itm_now; _itm_iso "$REPLY"; now="$REPLY"
  # its values, in their order, the store engine's to write (zinc), and its body
  local -a sets=()
  _itm_json_str "$title"; sets=("title=$REPLY" "kind=$kind" "state=$state")
  [[ -z "$unit" ]] || sets+=("unit_id=$unit")
  _itm_new_item_fields "${!IM_REF[*]}"
  _itm_new_item_fields "priority"
  # shellcheck disable=SC2086 # the ids
  if [[ -n "$by" ]]; then _itm_json_list $by; sets+=("blocked_by_ids=$REPLY"); fi
  [[ -z "$needs" ]] || sets+=(needs=person)
  _itm_new_item_fields "repo_names tags objective"
  # its name here (an active item given none: dsm gives one, in its place)
  if [[ -n "$aliases" ]]; then sets+=("name=$aliases")
  elif ! _itm_closed "$state"; then sets+=('name=""')
  fi
  _itm_new_item_fields created_at
  _itm_in created_at "${fkeys[*]:-}" || sets+=("created_at=$now")
  ! _itm_closed "$state" || sets+=("closed_at=$now")
  # the store's model (its quire.yml's item.validates): the new item as it would be written
  _itm_validates_refuse "" "{}" "${sets[@]}"
  body="# $title"$'\n'
  [[ -z "$needs" || "$text" == *"**Needs the person:**"* ]] || body+=$'\n'"**Needs the person:** "$'\n'
  [[ -z "$text" ]] || body+=$'\n'"$text"$'\n'
  json=$(printf '%s' "$body" | _itm_dsm record create "${sets[@]}" "${IM_SARGS[@]}" --type items --body-from - --json)
  IFS="$US" read -r id file url < <(jq -r --arg us "$US" '.result // . | [.id, .path, (.url // "")] | join($us)' <<< "$json")
  W_COMMIT=""
  if $commit; then
    W_ID="$id" W_FILE="$file" W_REL="$IM_IDIR/${file##*/}" W_UNITS=() W_EXTRA=()
    _itm_units_render "$unit"
    _itm_commit "$id: new $kind: $title" "$id" "$W_REL" "${W_UNITS[@]}"
  fi
  if anfs_json_on; then
    if $commit; then anfs_result id "$id" path "$file" url "$url" commit "$W_COMMIT"; else anfs_result id "$id" path "$file" url "$url"; fi
    return 0
  fi
  printf '%s\n' "$(anfs_display "$file")"
  [[ -z "$url" ]] || printf '%s\n' "$url"
  if $commit; then anfs_info "committed $W_COMMIT (Dsm-Item: $id)"
  else anfs_next "git add -- $(anfs_display "$file") && git commit --only -m \"...\" -- <paths> (Dsm-Item: $id)"
  fi
}

_itm_new_item_input() {
  local src="${CLI_OPT[body]:-}" line k v w
  local -a ws=()
  if [[ "$src" == - ]]; then text=$(cat)
  elif [[ -n "$src" ]]; then
    [[ -f "$src" ]] || cli_field_err body invalid "--body: no file $src"
    text=$(< "$src")
  fi
  # the body is Markdown under the title: no front matter of its own
  [[ "$text" != "---"$'\n'* ]] || cli_field_err body invalid "--body: the text under the title, not a document with front matter"
  while [[ "$text" == $'\n'* ]]; do text="${text#$'\n'}"; done
  # --name: a word of the letters a-z, or two or three joined by - (FORMAT.md 2.4)
  aliases="${CLI_OPT[name]:-}"
  [[ -z "$aliases" || "$aliases" =~ $IM_NAME_RE ]] || cli_field_err name invalid "--name $aliases: a word of the letters a-z, or two or three joined by -"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *=* ]] || cli_usage_err "--field $line: key=value"
    k="${line%%=*}" v="${line#*=}"
    _itm_in "$k" "$IM_NEW_FIELDS${IM_REF[*]+ ${!IM_REF[*]}}" ||
      cli_field_err "$k" unknown "--field $k: one of $IM_NEW_FIELDS${IM_REF[*]+ ${!IM_REF[*]}} (the others have their own options)"
    ! _itm_in "$k" "${fkeys[*]:-}" || cli_field_err "$k" invalid "--field $k: given twice"
    [[ "$v" != *$'\n'* && -n "$v" ]] || cli_field_err "$k" invalid "--field $k: a value, one line"
    case "$k" in
      priority) [[ "$v" =~ ^[0-4]$ ]] || cli_field_err priority invalid "--field priority: 0 (highest) to 4" ;;
      created_at) [[ "$v" =~ $IM_TIME_RE ]] || cli_field_err created_at invalid "--field created_at: a time, ISO 8601 with its offset (2026-12-29T14:00:00+08:00)" ;;
    esac
    # a value for the store engine: a list a JSON one, a text a JSON string (zinc)
    if [[ "$k" == tags || "$k" == repo_names ]]; then
      local -a out=()
      IFS=', ' read -ra ws <<< "$v"
      for w in "${ws[@]}"; do
        [[ -n "$w" ]] || continue
        [[ "$w" =~ $IM_WORD_RE_NEW ]] || cli_field_err "$k" invalid "--field $k: '$w': no spaces, quotes, brackets or #"
        out+=("$w")
      done
      _itm_json_list "${out[@]}"; v="$REPLY"
    elif [[ -n "${IM_REF[$k]+x}" ]]; then
      # a reference (epic_id, parent_id): an id or a name, checked once the store is read
      [[ "$v" =~ $IM_WORD_RE_NEW ]] || cli_field_err "$k" invalid "--field $k: an item's id or name"
    elif [[ "$k" != priority ]]; then
      _itm_json_str "$v"; v="$REPLY"
    fi
    fkeys+=("$k") fvals+=("$v")
  done <<< "${CLI_OPT[field]:-}"
}

# The --field values of <keys> (in that order) onto sets
_itm_new_item_fields() {
  local k j
  for k in $1; do
    for j in "${!fkeys[@]}"; do [[ "${fkeys[$j]}" != "$k" ]] || sets+=("$k=${fvals[$j]}"); done
  done
}

# dsm item close <id> [--drop] [--note]: the item's state moved to the first state of its
# workflow's done category (--drop: the dropped category's), as update state=<it> (the workflow
# capability: the move checked, closed_at, the log line, done refused while unmerged)
_itm_cmd_close() {
  local ref="$1" cat=done st to=""
  [[ "${CLI_OPT[drop]:-false}" != true ]] || cat=dropped
  _itm_source "${CLI_OPT[source]:-}" "$ref"
  _itm_schema
  for st in $IM_STATES; do [[ "${IM_CATEGORY[$st]:-}" != "$cat" ]] || { to="$st"; break; }; done
  [[ -n "$to" ]] || anfs_fail_next 1 "dsm schema show anfs/item --store ${IM_SRC:-.}" "the store's workflow has no state of the $cat category"
  _itm_cmd_update "$ref" "state=$to"
}
