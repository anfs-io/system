#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and items.sh's (I_*, U_*, R_*, WM_*)
# An item changed by a command, not by hand (anfs-zr85): wim create (from a catalog's row too),
# update (its kind's sections, the person's review: verified:) and log create. Sourced by wim for those commands only, after wim.sh, items.sh and graph.sh.
#
# Each one reads the store (_wim_load: dsm record list), hands dsm the values it changed (dsm
# record update KEY=VALUE..., a list as JSON: the store engine writes the front matter, zinc,
# anfs-o3ny7) and the body when it changed it (its ## Log, a kind's sections: --body-from), --if
# the blob it was read at (75 when it changed since); rewrites the generated list of
# the units whose list changed (render's, those units only); commits the files in one commit
# (dsm record commit: git commit --only, Dsm-Item: <id> and --trailer's), unless --no-commit; then
# prints what it did, or with --json the result object (anfs_result). Exit 64 used wrongly, 1
# otherwise (no such item, a refusal), dsm's code when dsm fails.

# An item of a list set (blocked_by_ids, tags): no space, quote, bracket, brace or #
WM_WORD_RE='^[^][:space:]"'"'"'[{}#,]+$'
# The fields update changes: Quire's item schema's (by reflection: _wim_update_fields), but those
# wim writes itself (type, id, when it was made and closed, who generated it); those with a rule
# of wim's own (below, _wim_set_value), the others checked by the schema (core's anfs_quire_check)
WM_UPDATE_OWN="type id created_at closed_at generated"
WM_UPDATE_RULED="state kind title priority unit_id blocked_by_ids needs tags name verified"
WM_NEW_FIELDS="priority repo_names tags objective created_at"
# A time as written (FORMAT.md 2.1: ISO 8601 with its offset)
WM_TIME_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(Z|[+-][0-9]{2}:[0-9]{2})$'
WM_WORD_RE_NEW='^[^][:space:]"'"'"'[{}#,]+$'

# A front matter value of the open item's (W_ID) changed: <key> <value> ("" takes it out), handed to
# dsm as KEY=VALUE when it is written (W_SETS; a list a JSON one: _wim_json_list, a text a JSON
# string: _wim_json_str); a later one for the key replaces it
_wim_set() {
  local k="$1" v="${2-}" j
  for j in "${!W_SETS[@]}"; do
    [[ "${W_SETS[$j]%%=*}" != "$k" ]] || { W_SETS[$j]="$k=$v"; return 0; }
  done
  W_SETS+=("$k=$v")
}

# <text> as a JSON string (a YAML double-quoted scalar: dsm reads it as that text) into REPLY
_wim_json_str() {
  local v="$1"
  v="${v//\\/\\\\}" v="${v//\"/\\\"}" v="${v//$'\t'/\\t}"
  REPLY="\"$v\""
}

# The words <word>... as a JSON list into REPLY ("" for none: the key taken out)
_wim_json_list() {
  local w out=""
  REPLY=""
  [[ $# -gt 0 ]] || return 0
  for w in "$@"; do _wim_json_str "$w"; out+="${out:+,}$REPLY"; done
  REPLY="[$out]"
}

# FL with a line added to its ## Log (FORMAT.md 2.5: ### <date> entries, newest first): under
# today's entry when it is the newest, else a new entry; a ## Log section at the end when it has
# none
_wim_log_add() {
  local text="$1" today j k n=${#FL[@]} fence=false log=-1
  _wim_now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  for (( j = FL_END + 1; j < n; j++ )); do
    if [[ "${FL[$j]}" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then if $fence; then fence=false; else fence=true; fi; continue; fi
    $fence || [[ ! "${FL[$j]}" =~ ^##[[:space:]]+Log[[:space:]]*$ ]] || { log=$j; break; }
  done
  local -a out=()
  if (( log < 0 )); then
    out=("${FL[@]}")
    while [[ ${#out[@]} -gt 0 && -z "${out[-1]//[[:space:]]/}" ]]; do unset 'out[-1]'; done
    out+=("" "## Log" "" "### $today" "" "$text")
  else
    k=$(( log + 1 ))
    while (( k < n )) && [[ -z "${FL[$k]//[[:space:]]/}" ]]; do k=$(( k + 1 )); done
    if (( k < n )) && [[ "${FL[$k]}" =~ ^###[[:space:]]+$today([[:space:]]|$) ]]; then
      k=$(( k + 1 ))
      while (( k < n )) && [[ -z "${FL[$k]//[[:space:]]/}" ]]; do k=$(( k + 1 )); done
      out=("${FL[@]:0:$k}" "$text" "${FL[@]:$k}")
    else
      out=("${FL[@]:0:$(( log + 1 ))}" "" "### $today" "" "$text" "")
      out+=("${FL[@]:$k}")
      (( k < n )) || unset 'out[-1]'
    fi
  fi
  FL=("${out[@]}")
  W_BODY=true
}

# The store's validations (its quire.yml's item.validates: WM_VALIDATES) over item <id> as it
# would be written: its front matter <fields> (JSON; {} a new item's) with <key>=<value>... over it
# (dsm's form: a list or a text as JSON, else as written; empty takes the key out). The first rule
# it breaks is refused (1), naming the field, the rule and how to give it
_wim_validates_refuse() {
  local id="$1" base="$2" kv json line f msg rule
  shift 2
  _wim_quire
  [[ "$WM_VALIDATES" != "{}" ]] || return 0
  _wim_tmpdir
  json=$(for kv in "$@"; do printf '%s\0' "$kv"; done | jq -Rsc --argjson b "$base" --arg id "$id" '
    split("\u0000") | map(select(. != "")) | [{id: $id, file: "", fields: (reduce .[] as $kv ($b;
      ($kv | index("=")) as $i | $kv[0:$i] as $k | $kv[$i + 1:] as $x
      | if $x == "" then del(.[$k]) elif ($x | test("^[\\[\"{]")) then .[$k] = (try ($x | fromjson) catch $x)
        else .[$k] = $x end))}]')
  printf '%s\n' "$json" > "$WM_TMP/validates.json"
  # what it would inherit (x-quire-inherit): with no value of its own, its parent's (theirs, up)
  local inh="{}" fl via p
  _wim_derive
  for fl in "${!WM_INHERIT[@]}"; do
    via="${WM_INHERIT[$fl]}"
    p=$(jq -r --arg f "$fl" --arg v "$via" '.[0].fields | if (.[$f] // "") == "" then (.[$v] // "") | tostring else "" end' <<< "$json")
    [[ -n "$p" ]] || continue
    _wim_value_of "$p" "$fl"
    [[ -z "$REPLY" ]] || inh=$(jq -c --arg id "$id" --arg f "$fl" --arg x "$REPLY" '.[$id][$f] = $x' <<< "$inh")
  done
  line=$(_wim_validates "$WM_TMP/validates.json" "$inh" | head -n 1)
  [[ -n "$line" ]] || return 0
  IFS="$US" read -r _ _ f msg rule <<< "$line"
  local nx="wim update $id $f=<value>"
  [[ -n "$id" ]] || nx="wim create --field $f=<value> <title>"
  cli_field_err --exit 1 --next "$nx" "$f" invalid \
    "${id:+$id: }$f $msg (the store's quire.yml: item.validates.$f, $rule)"
}

# A change made (W_CHANGED, W_FROM, W_TO: aligned)
_wim_changed() { W_CHANGED+=("$1") W_FROM+=("$2") W_TO+=("$3"); }

# <field>=<value> of update, but state's, as written (into REPLY): priority, unit_id, blocked_by_ids,
# tags, name checked; an empty value (or -) takes the field out. Usage (64) when it is no such value
_wim_set_value() {
  local field="$1" value="${2-}" a
  local -a list=()
  [[ "$value" != - ]] || value=""
  case "$field" in
    priority) [[ -z "$value" || "$value" =~ ^[0-4]$ ]] || cli_field_err priority invalid "priority: 0 (highest) to 4" ;;
    unit_id) [[ -z "$value" || "$value" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_field_err unit_id invalid "unit_id: a unit's id" ;;
    # FORMAT.md 2.4: a word of the letters a-z, or two or three joined by -
    name) [[ -z "$value" || "$value" =~ $WM_NAME_RE ]] || cli_field_err name invalid "name: '$value': a word of the letters a-z, or two or three joined by -" ;;
    # FORMAT.md 2.6: needs is person, or nothing (the step taken)
    needs) [[ -z "$value" || "$value" == person ]] || cli_field_err needs invalid "needs: person, or empty to take it off" ;;
    *_id) [[ -z "$value" || "$value" =~ $WM_WORD_RE ]] || cli_field_err "$field" invalid "$field: an item's id or name" ;;
    blocked_by_ids|tags)
      IFS=',' read -ra list <<< "$value" || true
      value=""
      for a in "${list[@]}"; do
        a="${a#"${a%%[![:space:]]*}"}" a="${a%"${a##*[![:space:]]}"}"
        [[ -n "$a" ]] || continue
        [[ "$a" =~ $WM_WORD_RE ]] || cli_field_err "$field" invalid "$field: '$a': no spaces, quotes, brackets or #"
        _wim_in "$a" "$value" || value+="${value:+ }$a"
      done ;;
  esac
  REPLY="$value"
}

# <file>'s text with line <n>'s cell <k> (a table row's, from 1) set to <text>, on stdout
_wim_row_with_item() {
  WM_T="$4" awk -v N="$2" -v K="$3" '
    BEGIN { T = ENVIRON["WM_T"] }
    FNR == N {
      line = $0; gsub(/\\\|/, "\001", line)
      lead = line; sub(/\|.*/, "", lead)
      rest = substr(line, length(lead) + 2)
      n = split(rest, c, "|")
      if (K > n) exit 1
      c[K] = " " T " "
      out = lead "|" c[1]
      for (i = 2; i <= n; i++) out = out "|" c[i]
      gsub(/\001/, "\\|", out)
      print out; next
    }
    { print }' "$1"
}

# The text <text> as FL (its lines) and FL_END (its front matter's closing line); 1 when it has
# none
_wim_lines_of() {
  local j
  mapfile -t FL <<< "$1"
  FL_END=-1
  [[ "${FL[0]:-}" =~ ^---[[:space:]]*$ ]] || return 1
  for (( j = 1; j < ${#FL[@]}; j++ )); do
    if [[ "${FL[$j]}" =~ ^(---|\.\.\.)[[:space:]]*$ ]]; then FL_END=$j; return 0; fi
  done
  return 1
}

# The item <ref> names, into W_ID, W_REL (its file, the store's), W_FILE (absolute) and _W_BLOB
# (the blob it was read at), its lines into FL (dsm record show --text); a failure when it is
# none, or a unit
_wim_write_open() {
  local text
  _wim_source "${CLI_OPT[source]:-}" "$1"
  _wim_load
  _wim_find "$1" && [[ "$FOUND" == item ]] ||
    anfs_fail_next "$EX_NOTFOUND" "wim list" "$1: no item of $(anfs_display "$WM_SRC") has that id or name"
  W_ID="$REPLY" W_REL="${I_FILE[$REPLY]}" W_FILE="${I_PATH[$REPLY]}" _W_BLOB="${I_BLOB[$REPLY]}"
  W_UNITS=() W_EXTRA=() W_COMMIT="" W_SETS=() W_BODY=false
  text=$(_wim_dsm record show "$W_ID" "${WM_SARGS[@]}" --text)
  _wim_lines_of "$text" || anfs_fail 1 "$(anfs_display "$W_FILE"): its front matter does not close"
}

# The item's changed values (W_SETS) and, when it changed (W_BODY), its body (FL below its front
# matter) handed to dsm (--if _W_BLOB), then cleared: W_ALIAS the name dsm says it by after
_wim_write_item() {
  local json
  # the store's words (its quire.yml's words:), for a name dsm gives
  local -a words=() body=()
  [[ -z "${WM_WORDS:-}" ]] || words=(--words "$WM_WORDS")
  if [[ "$W_BODY" == true ]]; then
    body=(--body-from -)
    json=$(_wim_body_lines | _wim_dsm record update "$W_ID" "${W_SETS[@]}" "${WM_SARGS[@]}" "${words[@]}" "${body[@]}" ${_W_BLOB:+--if "$_W_BLOB"} --json)
  else
    json=$(_wim_dsm record update "$W_ID" "${W_SETS[@]}" "${WM_SARGS[@]}" "${words[@]}" ${_W_BLOB:+--if "$_W_BLOB"} --json </dev/null)
  fi
  local path moved
  IFS="$US" read -r _W_BLOB W_ALIAS path moved < <(jq -r --arg us "$US" '.result // . | [(.blob // ""), (.name // ""), (.path // ""), (.moved_from // "")] | join($us)' <<< "$json")
  # renamed by the store's place: rule (a title changed): the new path, the old one's deletion
  # committed with it (when git has it)
  if [[ -n "$moved" && -n "$path" ]]; then
    W_FILE="$path"
    if [[ "$W_REL" == */* ]]; then W_REL="${W_REL%/*}/${path##*/}"; else W_REL="${path##*/}"; fi
    ! git -C "$WM_SRC" ls-files --error-unmatch -- "$moved" >/dev/null 2>&1 || W_EXTRA+=("$moved")
  fi
  W_SETS=() W_BODY=false
}

# FL's body (below its front matter, the blank lines it opens with left to dsm) on stdout
_wim_body_lines() {
  local j=$(( FL_END + 1 ))
  while (( j < ${#FL[@]} )) && [[ -z "${FL[$j]//[[:space:]]/}" ]]; do j=$(( j + 1 )); done
  (( j >= ${#FL[@]} )) || printf '%s\n' "${FL[@]:$j}"
}

# Write the item (_wim_write_item: its values, its body when changed), rewrite the lists of units <unit>... whose list changed (W_UNITS:
# their files, the store's), and commit them all with <message> (W_COMMIT: its short hash;
# nothing with --no-commit): the item, the units, W_EXTRA's files (the store's)
_wim_write_close() {
  local msg="$1"
  shift
  _wim_write_item
  _wim_units_render "$@"
  _wim_commit "$msg" "$W_ID" "$W_REL" "${W_UNITS[@]}" "${W_EXTRA[@]}"
}

# The lists of units <unit>... rewritten where they changed, read again from what was written
# (the store read again); their files into W_UNITS
_wim_units_render() {
  local u lines file
  local -A seen=()
  [[ $# -gt 0 ]] || return 0
  # read again: the version it was read at is gone (the write moved it)
  WM_LOADED="" WM_KNOWN_VER="" WM_KNOWN_SRC=""
  _wim_load
  for u in "$@"; do
    [[ -n "$u" && -z "${seen[$u]:-}" && -n "${U_FILE[$u]:-}" ]] || continue
    seen[$u]=1
    file="$WM_TREE/${U_FILE[$u]}"
    _wim_unit_block "$u"; lines="$REPLY"
    if _wim_unit_current "$file" && [[ "$REPLY" == "$lines" ]]; then continue; fi
    _wim_unit_rewrite "$file" "$lines" | _wim_body_of | _wim_dsm record update "$u" "${WM_SARGS[@]}" --body-from - ${U_BLOB[$u]:+--if "${U_BLOB[$u]}"} >/dev/null
    W_UNITS+=("${U_FILE[$u]}")
  done
}

# Commit <rel>... (the store's files) with <message> and Dsm-Item: <id> (and --trailer's, -m's
# subject): dsm record commit; W_COMMIT its short hash ("" with --no-commit)
_wim_commit() {
  local msg="$1" id="$2" t json
  shift 2
  W_COMMIT=""
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  local -a tr=() rels=()
  for t in "$@"; do _wim_in "$t" "${rels[*]:-}" || rels+=("$t"); done
  if [[ -n "${CLI_OPT[trailer]:-}" ]]; then
    while IFS= read -r t; do [[ -z "$t" ]] || tr+=(--trailer "$t"); done <<< "${CLI_OPT[trailer]}"
  fi
  json=$(_wim_dsm record commit "${rels[@]}" "${WM_SARGS[@]}" -m "${CLI_OPT[message]:-$msg}" --items "$id" "${tr[@]}" --json)
  W_COMMIT=$(jq -r '.result // . | .commit // ""' <<< "$json")
}

# What was done: the text (a line, the commit) or the result object
_wim_write_said() {
  local what="$1" field="$2" from="$3" to="$4" u units=""
  for u in "${W_UNITS[@]}"; do units+="$WM_SRC/$u"$'\n'; done
  if anfs_json_on; then
    anfs_result id "$W_ID" path "$W_FILE" field "$field" from "$from" to "$to" commit "$W_COMMIT" "units[]" "$units"
    return 0
  fi
  anfs_info "$W_ID: $what"
  [[ -z "$W_COMMIT" ]] || anfs_info "committed $W_COMMIT (Dsm-Item: $W_ID)"
}

# The branches holding item <id>'s commits not merged ("repo:branch", comma-separated) into REPLY
# (dsm git branch list <id>: its UNMERGED)
_wim_unmerged_branches() {
  REPLY=$(dsm git branch list "$1" "${WM_SARGS[@]}" --json 2>/dev/null |
    jq -r --arg id "$1" '[.[] | select((.unmerged // []) | index($id)) | "\(.repository):\(.branch)"] | join(", ")' 2>/dev/null) || REPLY=""
}

# wim update <id> <field>=<value>... [--note TEXT] (anfs-gptfs Q6): every change in one write and
# one commit. The changes are checked before the item is read (usage, 64), each field once
# The fields update changes (WM_UPDATE_OWN aside), into REPLY: Quire's item schema's
_wim_update_fields() {
  local f out=""
  _wim_quire
  for f in $WM_ITEM_FIELDS; do _wim_in "$f" "$WM_UPDATE_OWN" || out+="${out:+ }$f"; done
  REPLY="$out"
}

_wim_cmd_update() {
  local ref="$1" note="${CLI_OPT[note]:-}" a f v n msg="" first="" allowed
  shift
  _wim_update_fields; allowed="$REPLY"
  [[ $# -gt 0 ]] || cli_usage_err "what to change: <field>=<value>... (fields: $allowed)"
  [[ "$note" != *$'\n'* ]] || cli_field_err note invalid "--note: one line"
  local -a fields=() values=()
  local -A seen=()
  for a in "$@"; do
    [[ "$a" == ?*=* ]] || cli_usage_err "$a: a change is <field>=<value> (state=done, priority=1)"
    f="${a%%=*}" v="${a#*=}"
    _wim_in "$f" "$allowed" || cli_field_err "$f" unknown "$f: a field changed is one of: $allowed"
    [[ -z "${seen[$f]:-}" ]] || cli_field_err "$f" invalid "$f: given twice"
    seen[$f]=1
    # a field only the person writes (x-quire-writer: person): never an agent's (77), as a guard's
    # skip is
    anfs_quire_attr item "$f" writer
    if [[ "$REPLY" == person ]] && anfs_actor_agent; then
      anfs_fail 77 "$f is the person's to write (their review of what an agent wrote): an agent ($ANFS_ACTOR) does not; ask the person to run it"
    fi
    if [[ "$f" == state ]]; then
      _wim_in "$v" "$WM_STATES" || cli_field_err state invalid "a state is one of: $WM_STATES"
    elif [[ "$f" == kind ]]; then
      _wim_in "$v" "$WM_KINDS" || cli_field_err kind invalid "a kind is one of: $WM_KINDS"
    elif [[ "$f" == title ]]; then
      [[ -n "${v//[[:space:]]/}" && "$v" != *$'\n'* ]] || cli_field_err title invalid "title: one line of at most 100 characters"
      (( ${#v} <= 100 )) || cli_field_err title too_long "title: one line of at most 100 characters (it is ${#v})"
    elif [[ "$f" == verified ]]; then
      [[ "$v" == true || "$v" =~ ^[A-Za-z0-9_][A-Za-z0-9_.:@/+-]*$ ]] ||
        cli_field_err verified invalid "verified: true (by human:${USER:-$(id -un)}) or who reviewed it (human:<id>); an entry is added, never taken out"
    elif _wim_in "$f" "$WM_UPDATE_RULED" || [[ -n "${WM_REF[$f]+x}" ]]; then
      _wim_set_value "$f" "$v"; v="$REPLY"
    fi
    fields+=("$f") values+=("$v")
  done
  _wim_write_open "$ref"
  # --if <version>: only if the item is at the version its reader had (core AGENTS.md, "The
  # toolkit API": a stale edit is 75, nothing written)
  [[ -z "${CLI_OPT[if]:-}" || "${CLI_OPT[if]}" == "$_W_BLOB" ]] ||
    anfs_fail_next 75 "wim show $W_ID" "$W_ID changed since it was read (--if ${CLI_OPT[if]}; it is at ${_W_BLOB:-none}): read it again"
  W_CHANGED=() W_FROM=() W_TO=() W_REOPEN="" W_KIND_TO=""
  local -a units=()
  for n in "${!fields[@]}"; do
    f="${fields[$n]}" v="${values[$n]}"
    case "$f" in
      state) _wim_state_apply "$v" "$note"; units+=("${I_UNIT[$W_ID]}") ;;
      kind) _wim_kind_apply "$v" "$note"; units+=("${I_UNIT[$W_ID]}") ;;
      title) _wim_title_apply "$v"; units+=("${I_UNIT[$W_ID]}") ;;
      verified) _wim_verified_apply "$v" ;;
      *)
        if _wim_in "$f" "$WM_UPDATE_RULED" || [[ -n "${WM_REF[$f]+x}" ]]; then _wim_set_apply "$f" "$v"; units+=(${REPLY:+$REPLY})
        else _wim_field_apply "$f" "$v"
        fi ;;
    esac
  done
  # a kind changed: its fields and references by the new kind's rules (the values as written)
  [[ -z "${W_KIND_TO:-}" ]] || _wim_kind_check "$W_KIND_TO"
  if [[ ${#W_CHANGED[@]} -eq 0 ]]; then
    a=""
    for n in "${!fields[@]}"; do a+="${a:+, }${fields[$n]} ${values[$n]:-unset}"; done
    anfs_info "$W_ID: $a already: nothing changed"
    if anfs_json_on; then anfs_result id "$W_ID" path "$W_FILE" field "${fields[0]}" from "${values[0]}" to "${values[0]}" commit "" "units[]" "" "fields[]" ""; fi
    return 0
  fi
  # the store's model (its quire.yml's item.validates): the item as it would be written (a store
  # with no quire.yml has none: Quire not read for it)
  [[ ! -f "$WM_SRC/quire.yml" ]] || _wim_quire
  if [[ "${WM_VALIDATES:-"{}"}" != "{}" ]]; then
    a=$(_wim_dsm record show "$W_ID" "${WM_SARGS[@]}" --json </dev/null)
    _wim_validates_refuse "$W_ID" "$(jq -c '.fields // {}' <<< "$a")" "${W_SETS[@]}"
  fi
  # made active again with no word left: dsm gives it a new one; written once first, so the log
  # says which
  [[ -z "$W_REOPEN" ]] || _wim_alias_reopen_word
  # the subject: a state's new state (acme-k3q7: done), another field's name and value
  for n in "${!W_CHANGED[@]}"; do
    if [[ "${W_CHANGED[$n]}" == state ]]; then msg+="${msg:+, }${W_TO[$n]}"
    else msg+="${msg:+, }${W_CHANGED[$n]} ${W_TO[$n]:-unset}"
    fi
  done
  # the unit's list: the item's unit (and both, when unit_id changed); its kind and title are in it
  local listed=false
  for f in "${W_CHANGED[@]}"; do ! _wim_in "$f" "state unit_id kind title" || listed=true; done
  $listed || units=()
  _wim_write_close "$W_ID: $msg${note:+: $note}" "${units[@]}"
  a=""
  for n in "${!W_CHANGED[@]}"; do a+="${a:+, }${W_CHANGED[$n]} ${W_FROM[$n]:-unset} → ${W_TO[$n]:-unset}"; done
  first="${W_CHANGED[0]}"
  if anfs_json_on; then
    local u us="" fs=""
    for u in "${W_UNITS[@]}"; do us+="$WM_SRC/$u"$'\n'; done
    for f in "${W_CHANGED[@]}"; do fs+="$f"$'\n'; done
    anfs_result id "$W_ID" path "$W_FILE" field "$first" from "${W_FROM[0]}" to "${W_TO[0]}" commit "$W_COMMIT" "units[]" "$us" "fields[]" "$fs"
    return 0
  fi
  anfs_info "$W_ID: $a"
  [[ -z "$W_COMMIT" ]] || anfs_info "committed $W_COMMIT (Dsm-Item: $W_ID)"
}

# state=<to>: state:, closed_at: (a state of the done or dropped category: now; taken out
# otherwise) and a line in its ## Log; a move the store's quire.yml does not list refused (64:
# egret Q2); a state of the done category refused while its commits are on a branch not merged,
# warned of when no commit names it
_wim_state_apply() {
  local to="$1" note="$2" from now
  from="${I_STATE[$W_ID]}"
  [[ "$from" != "$to" ]] || return 0
  _wim_quire
  if [[ "$WM_MOVES_ANY" != true && -n "$from" ]] && ! _wim_in "$to" "${WM_MOVES[$from]:-}"; then
    cli_field_err state invalid "$W_ID: $from → $to is no move of the store's workflow (quire.yml's item.moves: from $from, ${WM_MOVES[$from]:-none})"
  fi
  if [[ "${WM_CATEGORY[$to]:-}" == "done" ]] && _wim_in "${I_KIND[$W_ID]}" "$WM_ROLLUP_KINDS"; then
    # crag Q5: a rollup record's (an epic's) done is derived, never written
    _wim_derive
    cli_field_err --exit 1 --next "wim list --epic_id $W_ID" state invalid \
      "$W_ID: $to is derived for kind ${I_KIND[$W_ID]}, never set: it is $to when every item under it is done or dropped (${RU_DONE[$W_ID]:-0} of ${RU_TOTAL[$W_ID]:-0} now); set its intent (an open state, or dropped)"
  fi
  if [[ "${WM_CATEGORY[$to]:-}" == done ]]; then
    if (( ${PG_OPEN[$W_ID]:-0} > 0 )); then
      _wim_unmerged_branches "$W_ID"
      anfs_fail 1 "$W_ID: not done: ${PG_OPEN[$W_ID]} of its commits are on a branch not merged (${REPLY:-unknown}); merge it first (wim validate's unmerged rule)"
    fi
    # No commit backs it (anfs-ov2uo): said now, not on release day, when the gate's claim check
    # stops on it. A warning: work done elsewhere (another organisation's repo) is still done
    _wim_store
    if $WM_HASPI && (( ${PG_MERGED[$W_ID]:-0} == 0 )); then
      anfs_warn "$W_ID: no commit in the space's repos names it yet (Dsm-Item: $W_ID): the release's gate will find it unbacked; add the trailer to the commit that did the work, one line per item it serves"
    fi
  fi
  _wim_now; _wim_iso "$REPLY"; now="$REPLY"
  _wim_set state "$to"
  if _wim_closed "$to"; then _wim_set closed_at "$now"; else _wim_set closed_at ""; fi
  _wim_actor
  _wim_log_add "- state: ${from:-none} → $to ($REPLY)${note:+: $note}"
  _wim_changed state "$from" "$to"
  # made open again: it keeps its name; one with none is given a word
  if _wim_closed "$from" && ! _wim_closed "$to"; then _wim_alias_reopen; fi
}

# kind=<to> (crag Q10: a field like any, through the one verb): kind:, a line in its ## Log; its
# fields and references are checked by the new kind's rules once every change is made
# (_wim_kind_check)
_wim_kind_apply() {
  local to="$1" note="$2" from
  from="${I_KIND[$W_ID]}"
  if [[ "$from" == "$to" ]]; then
    # its kind already: the sections it lacks, its kind's (a plan's), all the change
    _wim_sections_add "$to"
    [[ -n "$W_ADDED" ]] || return 0
    _wim_actor
    _wim_log_add "- sections added: $W_ADDED ($REPLY)${note:+: $note}"
    _wim_changed sections "" "$W_ADDED"
    return 0
  fi
  _wim_set kind "$to"
  _wim_actor
  _wim_log_add "- kind: ${from:-none} → $to ($REPLY)${note:+: $note}"
  _wim_changed kind "$from" "$to"
  W_KIND_TO="$to"
  _wim_sections_add "$to"
}

# The sections a kind's records have (Quire's sections capability: a plan's Spec, Plan, Tasks),
# those the open item (FL) lacks, below its body and before its ## Log (a log stays last), each its
# heading and the text to write; nothing removed. W_ADDED: their headings, comma-separated
_wim_sections_add() {
  local kind="$1" j h t logat=-1
  local -a add=()
  local -A has=()
  W_ADDED=""
  _wim_quire
  anfs_quire_capable item sections "$kind" || return 0
  anfs_quire_capability_json item sections "$kind"
  for (( j = FL_END + 1; j < ${#FL[@]}; j++ )); do
    [[ ! "${FL[$j]}" =~ ^##[[:space:]]+(.+[^[:space:]])[[:space:]]*$ ]] || has[${BASH_REMATCH[1]}]=1
  done
  while IFS="$US" read -r h t; do
    [[ -n "$h" && -z "${has[$h]:-}" ]] || continue
    add+=("## $h" "" "$t" "")
    W_ADDED+="${W_ADDED:+, }$h"
  done < <(jq -r --arg us "$US" '(. // [])[] | [.heading, (.text // "")] | join($us)' <<< "$REPLY")
  [[ ${#add[@]} -gt 0 ]] || return 0
  W_BODY=true
  while [[ ${#FL[@]} -gt 0 && -z "${FL[-1]//[[:space:]]/}" ]]; do unset 'FL[-1]'; done
  for (( j = FL_END + 1; j < ${#FL[@]}; j++ )); do
    [[ ! "${FL[$j]}" =~ ^##[[:space:]]+Log[[:space:]]*$ ]] || { logat=$j; break; }
  done
  if (( logat >= 0 )); then
    FL=("${FL[@]:0:$logat}" "${add[@]}" "${FL[@]:$logat}")
  else
    FL+=("" "${add[@]}")
    unset 'FL[-1]'
  fi
}

# verified=<true|actor>: the person's review of the open item (FORMAT.md 2.1's verified): a {by,
# at} entry added to its verified: list (one begun when it has none); true is the person running
# it, human:<user>
_wim_verified_apply() {
  local by="$1" at entry
  [[ "$by" != true ]] || by="human:${USER:-$(id -un)}"
  _wim_now; _wim_iso "$REPLY"; at="$REPLY"
  entry=$(printf '%s\n' "${FL[@]:1:$(( FL_END - 1 ))}" | yq -p=yaml -o=json -I0 '.verified // []' 2>/dev/null) &&
    entry=$(jq -c --arg by "$by" --arg at "$at" 'if type == "array" then . + [{by: $by, at: $at}] else error end' <<< "$entry" 2>/dev/null) ||
    anfs_fail 1 "$W_ID: its verified: is not a list of {by, at}: change it by hand"
  _wim_set verified "$entry"
  _wim_changed verified "" "$by"
}

# <field>=<value> on the open item, a field of Quire's schema with no rule of wim's own: checked
# by the schema for its kind (core's anfs_quire_check: its type, values, the kinds that have it),
# written as JSON; empty, or -, takes it out
_wim_field_apply() {
  local f="$1" v="$2" kind="${W_KIND_TO:-${I_KIND[$W_ID]}}" from
  anfs_quire_check item "$kind" "$f" "$v" || cli_field_err --exit 1 "$f" invalid "$W_ID: ${ANFS_QUIRE_WHY:-$f: not a value of it}"
  local val="$REPLY"
  from=$(printf '%s\n' "${FL[@]:1:$(( FL_END - 1 ))}" | F="$f" yq -p=yaml -o=json -I0 '.[env(F)] // ""' 2>/dev/null) || from=""
  [[ "$from" != '""' ]] || from=""
  [[ "$from" != "$val" ]] || return 0
  _wim_set "$f" "$val"
  _wim_changed "$f" "$from" "${v#-}"
}

# The open item (W_ID) as it would be written with kind <to> against the schema's per-kind rules,
# by reflection (refused, 1, naming the field): a field it has a value of that the kind has not
# (x-quire-kinds); its same-kind references (parent_id) to another kind; the items naming it
# whose references would no longer hold (its children of its old kind, by a same-kind field;
# those naming it by a field whose target is of a kind, as epic_id an epic); a done state the new
# kind derives (rollup: an epic's done is never written)
_wim_kind_check() {
  local to="$1" from="${I_KIND[$W_ID]}" f v w i bad=""
  _wim_quire
  local -A val=()
  for w in ${I_LINKS[$W_ID]:-}; do val[${w%%=*}]="${w#*=}"; done
  for f in ${I_KEYS[$W_ID]:-}; do [[ -n "${val[$f]+x}" ]] || val[$f]=1; done
  for w in "${W_SETS[@]}"; do
    f="${w%%=*}" v="${w#*=}"
    if [[ -z "$v" ]]; then unset 'val[$f]'; else val[$f]="$v"; fi
  done
  for f in "${!WM_FIELD_KINDS[@]}"; do
    [[ -n "${val[$f]:-}" ]] || continue
    _wim_in "$to" "${WM_FIELD_KINDS[$f]}" ||
      cli_field_err --exit 1 --next "wim update $W_ID kind=$to $f=-" "$f" invalid \
        "$W_ID: kind $to has no $f (the kinds that have it: ${WM_FIELD_KINDS[$f]// /, }): take it out with it, $f=-"
  done
  for f in "${!WM_REF[@]}"; do
    case "${WM_REF[$f]}" in
      @same)
        v="${val[$f]:-}"
        if [[ -n "$v" && -n "${I_FILE[$v]:-}" && "${I_KIND[$v]}" != "$to" ]]; then
          cli_field_err --exit 1 "$f" invalid "$W_ID: $f $v is of kind ${I_KIND[$v]}, not $to: $f names an item of its own kind"
        fi
        bad=""
        for i in "${ITEMS[@]}"; do
          _wim_link_of "$i" "$f"; [[ "$REPLY" == "$W_ID" ]] || continue
          [[ "${I_KIND[$i]}" == "$to" ]] || bad+="${bad:+, }$i"
        done
        [[ -z "$bad" ]] ||
          cli_field_err --exit 1 kind invalid "$W_ID: kind $to: named in $f by $bad, of kind $from: $f names an item of its own kind" ;;
      "") ;;
      *)
        [[ "${WM_REF[$f]}" != "$to" ]] || continue
        bad=""
        for i in "${ITEMS[@]}"; do
          _wim_link_of "$i" "$f"; [[ "$REPLY" != "$W_ID" ]] || bad+="${bad:+, }$i"
        done
        [[ -z "$bad" ]] ||
          cli_field_err --exit 1 kind invalid "$W_ID: kind $to: named in $f by $bad, which names an item of kind ${WM_REF[$f]}" ;;
    esac
  done
  if _wim_in "$to" "$WM_ROLLUP_KINDS"; then
    v="${I_STATE[$W_ID]}"
    for w in "${W_SETS[@]}"; do [[ "${w%%=*}" != state ]] || v="${w#*=}"; done
    [[ "${WM_CATEGORY[$v]:-}" != "done" ]] ||
      cli_field_err --exit 1 kind invalid "$W_ID: kind $to: its state $v is derived for kind $to, never written: an open state with it (state=<state>)"
  fi
  return 0
}

# title=<text>: title:, the body's heading that was the old title made the new one; its file
# renamed by the store's place: rule (dsm's, items/<id>-<slug>.md), in the same commit
_wim_title_apply() {
  local to="$1" from j
  from="${I_TITLE[$W_ID]}"
  [[ "$from" != "$to" ]] || return 0
  _wim_json_str "$to"; _wim_set title "$REPLY"
  for (( j = FL_END + 1; j < ${#FL[@]}; j++ )); do
    [[ -z "${FL[$j]//[[:space:]]/}" ]] && continue
    if [[ "${FL[$j]}" == "# $from" ]]; then FL[j]="# $to"; W_BODY=true; fi
    break
  done
  _wim_changed title "$from" "$to"
}

# The open item (W_ID) made active again (FORMAT.md 2.4): it keeps its name (a name is never
# reused, so no other item has it); one with none is given a word (dsm's: W_REOPEN)
_wim_alias_reopen() {
  [[ -z "${I_ALIAS[$W_ID]}" ]] || return 0
  _wim_set name '""'
  W_REOPEN="$US"
}

# The reopened item written once (not committed) so dsm gives it its new word, then the log line
# and the change that say it
_wim_alias_reopen_word() {
  local from
  IFS="$US" read -r from _ <<< "$W_REOPEN"
  _wim_write_item
  local text
  text=$(_wim_dsm record show "$W_ID" "${WM_SARGS[@]}" --text)
  _wim_lines_of "$text" || true
  _wim_log_add "- name: ${from:-none} → $W_ALIAS"
  _wim_changed name "$from" "$W_ALIAS"
}

# <field>=<value> on the open item (W_ID, FL): a change when it differs; the units whose list it
# changes into REPLY (unit_id: the old and the new)
_wim_set_apply() {
  local field="$1" value="$2" from line a v units=""
  case "$field" in
    priority) from="${I_PRIORITY[$W_ID]}" ;;
    unit_id) from="${I_UNIT[$W_ID]}"
      # a unit by its name too: its id written (a reference holds the id)
      _wim_unit_id "$value"; value="$REPLY"
      [[ -z "$value" || -n "${U_FILE[$value]:-}" ]] || cli_field_err --exit 1 --next "wim list --kind unit" unit_id unknown "unit_id $value: no such unit"
      units="$from $value" ;;
    blocked_by_ids) from="${I_BLOCKED_BY[$W_ID]}"
      # each an item of the store (a name resolved to its id) or of another store on this
      # machine (anfs-rbv2c: <store id>:<id>, or an id whose prefix is another store's)
      v=""
      for a in $value; do
        _gr_blocked_by_entry "$a"
        [[ "$REPLY" != "$W_ID" ]] || cli_field_err --exit 1 blocked_by_ids invalid "blocked_by_ids: $a is the item itself"
        _wim_in "$REPLY" "$v" || v+="${v:+ }$REPLY"
      done
      value="$v"
      # [lint: cycle], refused at write
      ! _gr_would_cycle "$W_ID" "$value" ||
        cli_field_err --exit 1 blocked_by_ids invalid "blocked_by_ids: a cycle: $W_ID blocked by $REPLY: no order could finish them" ;;
    tags) from="${I_TAGS[$W_ID]}" ;;
    needs) from="${I_NEEDS[$W_ID]}" ;;
    # a reference to an item the schema declares (epic_id, parent_id): checked by reflection
    *_id) _wim_link_of "$W_ID" "$field"; from="$REPLY"
      if [[ -n "$value" ]]; then
        _wim_ref_check "$W_ID" "${I_KIND[$W_ID]}" "$field" "$value" ||
          cli_field_err --exit 1 "$field" invalid "$W_ID: $field $value: $WM_REF_WHY"
        value="$REPLY"
      fi ;;
    name) from="${I_ALIAS[$W_ID]}" a="$value"
      # FORMAT.md 2.4: an item's is no other item's, open or closed (never reused), nor an id or
      # a unit's
      if [[ -n "$a" ]]; then
        if [[ -n "${I_FILE[$a]:-}${U_FILE[$a]:-}" ]]; then cli_field_err --exit "$EX_EXISTS" name taken "name $a: an item's or a unit's id"; fi
        [[ -z "${ALIAS[$a]:-}" || "${ALIAS[$a]}" == "$W_ID" ]] ||
          cli_field_err --exit "$EX_EXISTS" --next "wim show $a" name taken "name $a: ${ALIAS[$a]} has it already (a name is never reused)"
      fi ;;
  esac
  REPLY=""
  [[ "$from" != "$value" ]] || return 0
  line="$value"
  # shellcheck disable=SC2086 # the words
  case "$field" in blocked_by_ids|tags) _wim_json_list $value; line="$REPLY" ;; esac
  _wim_set "$field" "$line"
  _wim_changed "$field" "$from" "$value"
  REPLY="$units"
}

# wim log create <id> <text...> [--more FILE|-]: a line in the item's ## Log, under today's entry
# (made when it is not the newest), --more's text indented under it; nothing changed when the log
# has the line already (a retry). One commit, as update's
_wim_cmd_log() {
  local ref="$1" text line more="" j src="${CLI_OPT[more]:-}" m
  shift
  text="$*"
  [[ -n "${text//[[:space:]]/}" ]] || cli_field_err text required "a log line needs its text"
  [[ "$text" != *$'\n'* ]] || cli_field_err text invalid "the line is one line: the rest goes in --more"
  if [[ "$src" == - ]]; then more=$(cat)
  elif [[ -n "$src" ]]; then
    [[ -f "$src" ]] || cli_field_err more invalid "--more: no file $src"
    more=$(< "$src")
  fi
  while [[ "$more" == $'\n'* ]]; do more="${more#$'\n'}"; done
  while [[ "$more" == *$'\n' ]]; do more="${more%$'\n'}"; done
  line="$text"
  [[ "$line" == "- "* ]] || line="- $line"
  _wim_write_open "$ref"
  for (( j = FL_END + 1; j < ${#FL[@]}; j++ )); do
    if [[ "${FL[$j]}" == "$line" ]]; then
      anfs_info "$W_ID: its log has the line already: nothing changed"
      if anfs_json_on; then anfs_result id "$W_ID" path "$W_FILE" field log from "" to "$text" commit "" "units[]" ""; fi
      return 0
    fi
  done
  if [[ -n "$more" ]]; then
    while IFS= read -r m; do
      if [[ -z "${m//[[:space:]]/}" ]]; then line+=$'\n'; else line+=$'\n'"  $m"; fi
    done <<< "$more"
  fi
  _wim_log_add "$line"
  _wim_write_close "$W_ID: log: $text"
  _wim_write_said "logged" log "" "$text"
}

# wim create --from <unit>#<slug>: the row becomes an item (FORMAT.md 2.7), of --kind (a plan by
# default): its title the feature, its Spec the row's What (then its kind's sections, Quire's), its
# unit, priority, area tag (one the unit declares), deferred, state done for a ✓ row, and its
# name: a fresh word (an active one: dsm's); the row's Item cell then names it. One commit: the
# item, the catalog, the unit's list
_wim_create_from_row() {
  local ref="$1" kind="${CLI_OPT[kind]:-plan}" r u title now state st tags="" line cat q json id rel
  _wim_source "${CLI_OPT[source]:-}"
  _wim_load
  _wim_rows_load
  r="${ROW_OF[$ref]:-}"
  [[ -n "$r" ]] || anfs_fail_next "$EX_NOTFOUND" "wim list --kind feature --unit ${ref%%#*}" "$ref: no row of a feature catalog has that slug"
  if [[ -n "${R_ITEM[$r]}" ]]; then
    anfs_fail_next 1 "wim show ${R_ITEM[$r]}" "$ref is ${R_ITEM[$r]} already (its Item cell)"
  fi
  (( ${R_ITEMCOL[$r]:-0} > 0 )) ||
    anfs_fail 1 "${R_FILE[$r]}:${R_LINE[$r]}: its table has no Item column, where the item is named: add one (| Item |)"
  u="${R_UNIT[$r]}" title="${R_FEATURE[$r]}"
  [[ ${#title} -le 100 ]] || title="${title:0:97}..."
  _wim_now; _wim_iso "$REPLY"; now="$REPLY"
  # the store's new item's state; a done row's, its first state of the done category
  _wim_quire
  _wim_in "$kind" "$WM_KINDS" || cli_field_err kind invalid "--kind: one of $WM_KINDS"
  state="${CLI_OPT[state]:-$WM_STATE_DEFAULT}"
  _wim_in "$state" "$WM_STATES" || cli_field_err state invalid "--state: one of $WM_STATES"
  if [[ -n "${R_DONE[$r]}" ]]; then
    for st in $WM_STATES; do [[ "${WM_CATEGORY[$st]}" != done ]] || { state="$st"; break; }; done
  fi
  [[ -z "${R_AREATAG[$r]}" ]] || ! _wim_in "${R_AREATAG[$r]}" "${U_TAGS[$u]:-}" || tags="${R_AREATAG[$r]}"
  [[ -z "${R_DEFER[$r]}" ]] || tags+="${tags:+ }deferred"
  # its values, the store engine's to write (zinc), and its body
  local -a sets=()
  _wim_json_str "$title"; sets=("title=$REPLY" "kind=$kind" "state=$state" "unit_id=$u")
  [[ -z "${R_PRIO[$r]}" ]] || sets+=("priority=${R_PRIO[$r]}")
  # shellcheck disable=SC2086 # the words
  if [[ -n "$tags" ]]; then _wim_json_list $tags; sets+=("tags=$REPLY"); fi
  _wim_closed "$state" || sets+=('name=""')
  sets+=("created_at=$now")
  ! _wim_closed "$state" || sets+=("closed_at=$now")
  FL=("---" "---" "# $title" "" "## Spec" "" "${R_WHAT[$r]:-(to write)}" "") FL_END=1
  [[ -z "${R_REF[$r]}" ]] || FL+=("Surveyed from: ${R_REF[$r]}." "")
  FL+=("Row ${R_N[$r]} of [$u's feature catalog](../${R_FILE[$r]}) (\`$ref\`).")
  # the kind's sections it has not (a plan's Plan and Tasks; its Spec is the row's)
  _wim_sections_add "$kind"
  _wim_actor
  _wim_log_add "- made from the catalog's row $ref ($REPLY)"
  # the item, its id and word dsm's
  local -a words=()
  [[ -z "${WM_WORDS:-}" ]] || words=(--words "$WM_WORDS")
  json=$(_wim_body_lines | _wim_dsm record create "${sets[@]}" "${WM_SARGS[@]}" "${words[@]}" --type items --body-from - --json)
  IFS="$US" read -r id rel < <(jq -r --arg us "$US" '.result // . | [.id, .path] | join($us)' <<< "$json")
  # the row's Item cell
  cat="$WM_TREE/${R_FILE[$r]}"
  line=$(_wim_row_with_item "$cat" "${R_LINE[$r]}" "${R_ITEMCOL[$r]}" "[$id](../$WM_IDIR/${rel##*/})") ||
    anfs_fail 1 "${R_FILE[$r]}:${R_LINE[$r]}: the row could not be read again"
  printf '%s\n' "$line" | _wim_dsm record update "${R_FILE[$r]}" "${WM_SARGS[@]}" --from - >/dev/null
  W_ID="$id" W_FILE="$rel" W_REL="$WM_IDIR/${rel##*/}" W_UNITS=() W_EXTRA=("${R_FILE[$r]}") W_COMMIT=""
  _wim_units_render "$u"
  _wim_commit "$id: new $kind from $ref" "$id" "$W_REL" "${W_UNITS[@]}" "${W_EXTRA[@]}"
  _wim_write_said "new $kind from $ref" kind "" "$kind"
}

# wim migrate [dir]: the store's units written type: unit (before Quire 3) written type: document,
# kind: unit, through the store engine (dsm record update, --if the blob read), then one commit.
# A batch (flannel, anfs-c340b): each unit written with the index as it is (--no-refresh), a unit
# that fails said and the rest moved; the index brought current once after (again, then rebuilt:
# its failure said, never the move's); the commit takes the units an earlier run moved and left
# uncommitted too (found by what they are: written type: document, kind: unit, type: unit at HEAD)
_wim_cmd_migrate() {
  local u json n=0 items="${CLI_OPT[item]:-}" err commit=true
  local -a todo=() rels=() left=()
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || commit=false
  _wim_source "${1:-}"
  _wim_load
  for u in "${UNITS[@]}"; do
    if [[ "${U_FTYPE[$u]}" == unit ]]; then todo+=("$u")
    elif $commit && _wim_migrated_uncommitted "$u"; then left+=("$u")
    fi
  done
  if [[ ${#todo[@]} -eq 0 && ${#left[@]} -eq 0 ]]; then
    anfs_info "every unit is a document already (type: document, kind: unit): nothing to move"
    return 0
  fi
  for u in "${todo[@]}"; do anfs_change "${U_FILE[$u]}" update plan "type: unit → document, kind: unit"; done
  for u in "${left[@]}"; do anfs_change "${U_FILE[$u]}" update plan "moved by an earlier run, not committed: committed"; done
  anfs_changes_plan "${#todo[@]} unit(s) to move to Quire 3${left[0]:+, ${#left[@]} moved before to commit}"
  for u in "${todo[@]}"; do
    if err=$(dsm record update "$u" "${WM_SARGS[@]}" type=document kind=unit ${U_BLOB[$u]:+--if "${U_BLOB[$u]}"} --no-refresh 2>&1 >/dev/null </dev/null); then
      anfs_change "${U_FILE[$u]}" update done "type: document, kind: unit"
      rels+=("${U_FILE[$u]}") n=$(( n + 1 ))
    else
      err="${err#dsm: }"
      anfs_change "${U_FILE[$u]}" update failed "${err%%$'\n'*}"
    fi
  done
  for u in "${left[@]}"; do rels+=("${U_FILE[$u]}"); done
  if [[ ${#rels[@]} -gt 0 ]] && $commit; then
    local -a tr=()
    if [[ -n "${CLI_OPT[trailer]:-}" ]]; then
      while IFS= read -r u; do [[ -z "$u" ]] || tr+=(--trailer "$u"); done <<< "${CLI_OPT[trailer]}"
    fi
    json=$(_wim_dsm record commit "${rels[@]}" "${WM_SARGS[@]}" --no-refresh -m "${CLI_OPT[message]:-units: Quire 3 (type: document, kind: unit)}" \
      ${items:+--items "$items"} "${tr[@]}" --json)
    anfs_change "$(jq -r '.result // . | .commit // "commit"' <<< "$json")" create done "the move, one commit"
  fi
  # the index, once: what the writes and the commit changed (a failure is the index's, said; the
  # move stands)
  [[ ${#rels[@]} -eq 0 ]] || _wim_index_current
  anfs_changes_end "$n of ${#todo[@]} unit(s) moved to Quire 3${left[0]:+, ${#left[@]} moved before committed}"
}

# 0 when unit <u>'s file is a move to Quire 3 not yet committed: written type: document, kind:
# unit, its file at HEAD type: unit
_wim_migrated_uncommitted() {
  local u="$1" rel="${U_FILE[$1]}"
  [[ "${U_FTYPE[$u]}" == document && "${U_KIND[$u]:-}" == unit ]] || return 1
  ! git -C "$WM_SRC" diff --quiet HEAD -- "$rel" 2>/dev/null || return 1
  git -C "$WM_SRC" show "HEAD:$rel" 2>/dev/null | awk 'NR == 1 && $0 != "---" { exit 1 } NR > 1 && $0 == "---" { exit 1 } NR > 1 && $0 == "type: unit" { found = 1; exit 0 } END { exit !found }'
}

# The store's index brought current after a batch of writes (dsm index; again; then rebuilt): a
# failure is said (a warning: the index is a cache, read again from git), never the batch's
_wim_index_current() {
  local err="" try
  for try in 1 2; do
    err=$(dsm index "$WM_SRC" 2>&1 >/dev/null </dev/null) && return 0
  done
  err=$(dsm index "$WM_SRC" --rebuild 2>&1 >/dev/null </dev/null) && return 0
  err="${err#dsm: }"
  anfs_warn "the index of $(anfs_display "$WM_SRC") could not be brought current (${err%%$'\n'*}); the units are moved: dsm index --rebuild $(anfs_display "$WM_SRC")"
  return 0
}

# --- wim create ------------------------------------------------------------------------------------

# wim create <title...>: a new item (dsm record create: its id, its word, generated:)
_wim_cmd_create() {
  # a catalog's row made the item (FORMAT.md 2.7): its title the row's
  if [[ -n "${CLI_OPT[from]:-}" ]]; then
    [[ $# -eq 0 ]] || cli_usage_err "--from: the row's feature is its title (no title with it)"
    [[ "${CLI_OPT[from]}" == ?*#?* && "${CLI_OPT[from]}" != */* ]] || cli_usage_err "--from: a feature catalog's row, <unit>#<slug>"
    _wim_create_from_row "${CLI_OPT[from]}"
    return
  fi
  # the store first: its quire.yml's values (a new item's state, the states, the words)
  _wim_source "${CLI_OPT[source]:-}"
  _wim_quire
  local title="$*" kind="${CLI_OPT[kind]:-$WM_KIND_DEFAULT}" state="${CLI_OPT[state]:-$WM_STATE_DEFAULT}" unit="${CLI_OPT[unit]:-}"
  local by="${CLI_OPT[blocked-by]:-}" needs="${CLI_OPT[needs]:-}" body now a text="" aliases="" commit=false json id file url
  local -a fkeys=() fvals=()
  [[ -n "${title//[[:space:]]/}" ]] || cli_field_err title required "an item needs a title"
  [[ "$title" != *$'\n'* ]] || cli_field_err title invalid "a title is one line of at most 100 characters"
  (( ${#title} <= 100 )) || cli_field_err title too_long "a title is one line of at most 100 characters"
  _wim_in "$kind" "$WM_KINDS" || cli_field_err kind invalid "--kind: one of $WM_KINDS"
  _wim_in "$state" "$WM_STATES" || cli_field_err state invalid "--state: one of $WM_STATES"
  [[ "${WM_CATEGORY[$state]:-}" != "done" ]] || ! _wim_in "$kind" "$WM_ROLLUP_KINDS" ||
    cli_field_err --exit 1 state invalid "--state $state: $state is derived for kind $kind (from the items under it), never set"
  [[ -z "$needs" || "$needs" == person ]] || cli_field_err needs invalid "--needs: person"
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}" ]] || cli_usage_err "-m and --trailer are --commit's"
  _wim_new_item_input
  _wim_load
  _wim_unit_id "$unit"; unit="$REPLY"
  [[ -z "$unit" || -n "${U_FILE[$unit]:-}" ]] || cli_field_err --exit 1 --next "wim list --kind unit" unit unknown "$unit: no such unit"
  # a name is one item's, open or closed, never reused: one another item has (or an id, a
  # unit's) is refused, naming it (a retry finds it). A new item that is active gets a word of its
  # own when it is given none (FORMAT.md 2.4: dsm's)
  for a in $aliases; do
    REPLY=""
    if [[ -n "${I_FILE[$a]:-}${U_FILE[$a]:-}" ]]; then REPLY="$a"
    elif [[ -n "${ALIAS[$a]:-}" ]]; then REPLY="${ALIAS[$a]}"
    fi
    [[ -z "$REPLY" ]] || cli_field_err --exit "$EX_EXISTS" --next "wim show $a" name taken "--name $a: $REPLY has it already"
  done
  # each reference given (--field epic_id=...): the item it names, of the kind it must be
  local j
  for j in "${!fkeys[@]}"; do
    [[ -n "${WM_REF[${fkeys[$j]}]+x}" ]] || continue
    _wim_ref_check "" "$kind" "${fkeys[$j]}" "${fvals[$j]}" ||
      cli_field_err --exit 1 "${fkeys[$j]}" invalid "--field ${fkeys[$j]}=${fvals[$j]}: $WM_REF_WHY"
    fvals[j]="$REPLY"
  done
  by="${by//,/ }"
  local aa=""
  for a in $by; do _gr_blocked_by_entry "$a"; _wim_in "$REPLY" "$aa" || aa+="${aa:+ }$REPLY"; done
  by="$aa"
  _wim_now; _wim_iso "$REPLY"; now="$REPLY"
  # its values, in their order, the store engine's to write (zinc), and its body
  local -a sets=()
  _wim_json_str "$title"; sets=("title=$REPLY" "kind=$kind" "state=$state")
  [[ -z "$unit" ]] || sets+=("unit_id=$unit")
  _wim_new_item_fields "${!WM_REF[*]}"
  _wim_new_item_fields "priority"
  # shellcheck disable=SC2086 # the ids
  if [[ -n "$by" ]]; then _wim_json_list $by; sets+=("blocked_by_ids=$REPLY"); fi
  [[ -z "$needs" ]] || sets+=(needs=person)
  _wim_new_item_fields "repo_names tags objective"
  # its name here (an active item given none: dsm gives one, in its place)
  if [[ -n "$aliases" ]]; then sets+=("name=$aliases")
  elif ! _wim_closed "$state"; then sets+=('name=""')
  fi
  _wim_new_item_fields created_at
  _wim_in created_at "${fkeys[*]:-}" || sets+=("created_at=$now")
  ! _wim_closed "$state" || sets+=("closed_at=$now")
  # the store's model (its quire.yml's item.validates): the new item as it would be written
  _wim_validates_refuse "" "{}" "${sets[@]}"
  body="# $title"$'\n'
  [[ -z "$needs" || "$text" == *"**Needs the person:**"* ]] || body+=$'\n'"**Needs the person:** "$'\n'
  [[ -z "$text" ]] || body+=$'\n'"$text"$'\n'
  local -a words=()
  [[ -z "${WM_WORDS:-}" ]] || words=(--words "$WM_WORDS")
  json=$(printf '%s' "$body" | _wim_dsm record create "${sets[@]}" "${WM_SARGS[@]}" "${words[@]}" --type items --body-from - --json)
  IFS="$US" read -r id file url < <(jq -r --arg us "$US" '.result // . | [.id, .path, (.url // "")] | join($us)' <<< "$json")
  W_COMMIT=""
  if $commit; then
    W_ID="$id" W_FILE="$file" W_REL="$WM_IDIR/${file##*/}" W_UNITS=() W_EXTRA=()
    _wim_units_render "$unit"
    _wim_commit "$id: new $kind: $title" "$id" "$W_REL" "${W_UNITS[@]}"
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

_wim_new_item_input() {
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
  [[ -z "$aliases" || "$aliases" =~ $WM_NAME_RE ]] || cli_field_err name invalid "--name $aliases: a word of the letters a-z, or two or three joined by -"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *=* ]] || cli_usage_err "--field $line: key=value"
    k="${line%%=*}" v="${line#*=}"
    _wim_in "$k" "$WM_NEW_FIELDS${WM_REF[*]+ ${!WM_REF[*]}}" ||
      cli_field_err "$k" unknown "--field $k: one of $WM_NEW_FIELDS${WM_REF[*]+ ${!WM_REF[*]}} (the others have their own options)"
    ! _wim_in "$k" "${fkeys[*]:-}" || cli_field_err "$k" invalid "--field $k: given twice"
    [[ "$v" != *$'\n'* && -n "$v" ]] || cli_field_err "$k" invalid "--field $k: a value, one line"
    case "$k" in
      priority) [[ "$v" =~ ^[0-4]$ ]] || cli_field_err priority invalid "--field priority: 0 (highest) to 4" ;;
      created_at) [[ "$v" =~ $WM_TIME_RE ]] || cli_field_err created_at invalid "--field created_at: a time, ISO 8601 with its offset (2026-12-29T14:00:00+08:00)" ;;
    esac
    # a value for the store engine: a list a JSON one, a text a JSON string (zinc)
    if [[ "$k" == tags || "$k" == repo_names ]]; then
      local -a out=()
      IFS=', ' read -ra ws <<< "$v"
      for w in "${ws[@]}"; do
        [[ -n "$w" ]] || continue
        [[ "$w" =~ $WM_WORD_RE_NEW ]] || cli_field_err "$k" invalid "--field $k: '$w': no spaces, quotes, brackets or #"
        out+=("$w")
      done
      _wim_json_list "${out[@]}"; v="$REPLY"
    elif [[ -n "${WM_REF[$k]+x}" ]]; then
      # a reference (epic_id, parent_id): an id or a name, checked once the store is read
      [[ "$v" =~ $WM_WORD_RE_NEW ]] || cli_field_err "$k" invalid "--field $k: an item's id or name"
    elif [[ "$k" != priority ]]; then
      _wim_json_str "$v"; v="$REPLY"
    fi
    fkeys+=("$k") fvals+=("$v")
  done <<< "${CLI_OPT[field]:-}"
}

# The --field values of <keys> (in that order) onto sets
_wim_new_item_fields() {
  local k j
  for k in $1; do
    for j in "${!fkeys[@]}"; do [[ "${fkeys[$j]}" != "$k" ]] || sets+=("$k=${fvals[$j]}"); done
  done
}
