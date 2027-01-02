#!/usr/bin/env bash
# format 3: questions beside an item (anfs-nvjor; FORMAT.md 2.10): dsm ask, answer,
# wait and questions, and lint's check of the sidecar. Sourced by dsm for those commands only,
# after format.sh (and by _fmt_lint for its check).
#
# THE SIDECAR: records/<id>.qa.yml, beside the record's file, its own lifecycle (the item is not
# changed by a question or an answer). Written only by dsm (ask, answer; the ui's answer panel
# is dsm answer through anfs rpc), read with yq, never edited by hand:
#
#   type: qa
#   record_id: <id>
#   rounds:                              one per dsm ask, oldest first
#     - round: 1
#       asked_by: <actor>                ANFS_ACTOR (else human:<user>)
#       session_id: <id>                 ANFS_ACTOR's name (none: no session)
#       asked_at: "2026-12-19T14:00:00+08:00"
#       questions:
#         - id: Q1                       Q<n>, unique in the file, numbered on across rounds
#           prompt: Ship it?
#           kind: bool                   bool | select | multi | text
#           options: [a, b]              select and multi only: at least two, no commas
#           state: open                  open | answered | discuss | withdrawn
#           value: true                  bool: true/false; select: an option; multi: a list of
#                                        options; text: a string. Absent while open
#           note: "..."                  free text, any state
#           answered_by: human:rj        who answered (or sent to discuss, or withdrew)
#           answered_at: "..."
#
# A key with no value is left out. Each ask and each answer is one commit of the sidecar alone,
# with Dsm-Item: <id>; after the commit, an event (lib/anfs/events.sh, into the source's space):
# question.asked (data: round, questions) and question.answered (data: question, state, round),
# subject the item's id. Git is the truth; the event only wakes a waiter (dsm wait), which also
# looks at the file when it changes (a pull).

QA_STATES="open answered discuss withdrawn"
# What wakes dsm wait: these types, for the item (subject), and any source.pulled
QA_WAIT_TYPES="question.answered question.asked"
QA_HEAD="# The questions of %s and their answers (FORMAT.md 2.10). Written by dsm ask and
# dsm answer (the ui's answer panel is dsm answer): not by hand."

# The checks of a question, one jq definition the ask and lint share: qerrs($where) gives each
# problem of the question (.) as a string. With $answers false, only its definition (an ask's
# input: prompt, kind, options)
# shellcheck disable=SC2016
QA_JQ_DEFS='
def strs: type == "array" and all(.[]; type == "string" and length > 0);
def qerrs($where; $answers):
  . as $q
  | if type != "object" then "\($where): a question is a mapping (id, prompt, kind, ...)" else
    ( (if ($q.prompt | type) != "string" or ($q.prompt | length) == 0 then "\($where): no prompt" else empty end),
      (if ($q.kind | IN("bool", "select", "multi", "text")) | not then "\($where): kind \($q.kind // "none" | tostring): one of bool, select, multi, text" else empty end),
      (if ($q.kind | IN("select", "multi")) then
         (if ($q.options | strs) and ($q.options | length) >= 2 then
            (if ($q.options | unique | length) != ($q.options | length) then "\($where): its options repeat" else empty end),
            (if any($q.options[]; contains(",")) then "\($where): an option holds a comma (a multi answer is a comma list)" else empty end)
          else "\($where): a \($q.kind) question needs options: a list of at least two" end)
       elif $q.options != null then "\($where): options are for select and multi only" else empty end),
      (if $answers then
        ( (if ($q.id | type) != "string" or ($q.id | test("^Q[1-9][0-9]*$") | not) then "\($where): id \($q.id // "none" | tostring): Q<n>" else empty end),
          (if ($q.state | IN("open", "answered", "discuss", "withdrawn")) | not then "\($where): state \($q.state // "none" | tostring): one of open, answered, discuss, withdrawn" else empty end),
          (if $q.state == "open" and $q.value != null then "\($where): open, with a value: an answered question is state answered" else empty end),
          (if $q.state == "answered" and $q.value == null then "\($where): answered, with no value" else empty end),
          (if $q.state != "open" and $q.state != null and ($q.answered_by == null or $q.answered_at == null) then "\($where): \($q.state), with no answered_by or answered_at" else empty end),
          (if $q.value == null then empty
           elif $q.kind == "bool" and ($q.value | type) != "boolean" then "\($where): a bool answer is true or false"
           elif $q.kind == "select" and (($q.value | type) != "string" or ([$q.value] | inside($q.options // []) | not)) then "\($where): the answer is none of its options"
           elif $q.kind == "multi" and (($q.value | type) != "array" or ($q.value | inside($q.options // []) | not)) then "\($where): a multi answer is a list of its options"
           elif $q.kind == "text" and ($q.value | type) != "string" then "\($where): a text answer is a string"
           else empty end) )
       else empty end) )
    end;
'

_qa_need() {
  anfs_require jq "ppm install anfs/core"
  anfs_require yq "ppm install anfs/core"
}

# The record <ref> names (any type dsm keeps: records.sh's _rec_find), into QA_ID, QA_TYPE, QA_FILE
# (absolute) and QA_REL (<its directory>/<id>.qa.yml); a failure when it is none
_qa_open() {
  _qa_need
  _fmt_source "" "$1"
  _fmt_require_v2
  _qa_record "$1"
  QA_ID="$RF_ID" QA_TYPE="$RF_TYPE" QA_REL="${RF_PATH%/*}/$RF_ID.qa.yml"
  QA_FILE="$FMT_SRC/$QA_REL"
}

# The record <ref> names, from the index (RF_*); a failure when it is none
_qa_record() {
  _rec_find "$1" ||
    anfs_fail_next "$EX_NOTFOUND" "dsm list" "$1: no record of $(anfs_display "$FMT_SRC") has that id, name or path"
  REPLY="$RF_ID"
}

# The sidecar <file> of item <id> as one line of JSON into QA_JSON (none yet: no rounds); 1 when
# it is not YAML (QA_WHY says)
_qa_read() {
  local file="$1" id="$2"
  QA_WHY=""
  if [[ ! -f "$file" ]]; then
    QA_JSON="{\"type\":\"qa\",\"record_id\":\"$id\",\"rounds\":[]}"
    return 0
  fi
  QA_JSON=$(yq -o=json -I=0 '.' "$file" 2>/dev/null) || { QA_WHY="not YAML"; return 1; }
  [[ "$QA_JSON" == "{"* ]] || { QA_WHY="not a mapping (type, record_id, rounds)"; return 1; }
}

# Write QA_JSON to QA_FILE as YAML, its keys with no value left out, under its header
_qa_write() {
  local yaml head
  yaml=$(jq 'walk(if type == "object" then with_entries(select(.value != null)) else . end)' <<< "$QA_JSON" |
    yq -p json -o yaml -P '.') || anfs_fail 1 "cannot write $(anfs_display "$QA_FILE"): the YAML did not form"
  # shellcheck disable=SC2059
  printf -v head "$QA_HEAD" "$QA_ID"
  anfs_write_atomic "$QA_FILE" "$head"$'\n'"$yaml"$'\n' || anfs_fail 1 "cannot write $(anfs_display "$QA_FILE")"
}

# The sidecar's lock (an ask and an answer, the ui's and an agent's, one at a time)
_qa_lock() {
  QA_LOCK="$ANFS_DSM_STATE_HOME/locks/qa-$QA_ID"
  mkdir -p -- "${QA_LOCK%/*}"
  anfs_lock "$QA_LOCK" 100 || anfs_fail 1 "$QA_ID's questions are being written (${_ANFS_LOCK_WHY:-locked}): try again"
}
_qa_unlock() { [[ -z "${QA_LOCK:-}" ]] || anfs_unlock "$QA_LOCK"; QA_LOCK=""; }

# Commit the sidecar alone with <message> and Dsm-Item (dsm.sh's _dsm_commit); QA_COMMIT: its
# short hash
_qa_commit() {
  _dsm_commit --unlock _qa_unlock "$1" "Dsm-Item: $QA_ID" "$QA_FILE"
  QA_COMMIT="$REPLY"
}

# Who: the agent (ANFS_ACTOR), else the person; --by's when given
_qa_by() {
  if [[ -z "${CLI_OPT[by]:-}" ]]; then _dsm_actor; return 0; fi
  REPLY="${CLI_OPT[by]}"
  [[ "$REPLY" =~ $_DSM_ACTOR_RE ]] || cli_usage_err "--by: an actor (human:<id>, <harness>)"
}

_qa_now() { _now; _rp_iso_now "$REPLY"; }

# --- dsm ask ------------------------------------------------------------------------------

# The questions asked, as a JSON array of {prompt, kind, options}, into REPLY: --from FILE (- is
# stdin: a list of questions, or {questions: [...]}; a question's kind: kind:), else --question,
# --type (its kind), --options
_qa_input() {
  local from="${CLI_OPT[from]:-}" q="${CLI_OPT[question]:-}" json
  if [[ -n "$from" ]]; then
    [[ -z "$q" ]] || cli_usage_err "give --from or --question, not both"
    if [[ "$from" == - ]]; then json=$(yq -o=json -I=0 '.' - 2>/dev/null) || cli_usage_err "--from -: stdin is not YAML"
    else
      [[ -f "$from" ]] || cli_usage_err "--from $from: no such file"
      json=$(yq -o=json -I=0 '.' "$from" 2>/dev/null) || cli_usage_err "--from $from: not YAML"
    fi
    REPLY=$(jq -c 'if type == "object" and has("questions") then .questions else . end
      | if type == "array" then map(if type == "object" then (if has("type") then error("type") else . end) | {prompt: (.prompt // .q), kind: (.kind // "text"), options} else . end)
        else error("not a list") end' <<< "$json" 2>/dev/null) ||
      cli_usage_err "--from: a list of questions (prompt, kind, options: a question's kind is kind:, FORMAT.md 2.10), or {questions: [...]}"
  else
    [[ -n "${q//[[:space:]]/}" ]] || cli_usage_err "ask what: --question TEXT (and --type, --options), or --from FILE"
    REPLY=$(jq -nc --arg p "$q" --arg t "${CLI_OPT[type]:-text}" --arg o "${CLI_OPT[options]:-}" \
      '[{prompt: $p, kind: $t, options: (if $o == "" then null else ($o | split(",") | map(gsub("^\\s+|\\s+$"; ""))) end)}]')
  fi
  [[ "$REPLY" != "[]" ]] || cli_usage_err "no questions to ask"
}

# dsm ask <ref>: a round of questions in the record's sidecar (<its directory>/<id>.qa.yml); prints
# the ids and the record's link
_qa_cmd_ask() {
  local ref="$1" input errs by session at round ids out
  _qa_input; input="$REPLY"
  errs=$(jq -r "$QA_JQ_DEFS"' to_entries[] | .key as $k | .value | qerrs("question \($k + 1)"; false)' <<< "$input") ||
    cli_usage_err "the questions could not be read"
  [[ -z "$errs" ]] || cli_usage_err "${errs//$'\n'/; }"
  _qa_open "$ref"
  _qa_by; by="$REPLY"
  anfs_actor_agent || true; session="$_ANFS_ACTOR_NAME"
  _qa_now; at="$REPLY"
  _qa_lock
  _qa_read "$QA_FILE" "$QA_ID" || { _qa_unlock; anfs_fail 1 "$QA_REL: $QA_WHY: fix it (dsm validate) before asking more"; }
  out=$(jq -c --argjson new "$input" --arg by "$by" --arg session "$session" --arg at "$at" '
    ([.rounds[]?.questions[]?.id | strings | ltrimstr("Q") | tonumber? ] | max // 0) as $n
    | (.rounds | length) as $r
    | .rounds += [{round: ($r + 1), asked_by: $by, session_id: (if $session == "" then null else $session end),
                   asked_at: $at,
                   questions: ($new | to_entries | map(.value + {id: "Q\($n + 1 + .key)", state: "open"}
                     | {id, prompt, kind, options, state}))}]' <<< "$QA_JSON") ||
    { _qa_unlock; anfs_fail 1 "$QA_REL: its rounds could not be read"; }
  QA_JSON="$out"
  round=$(jq -r '.rounds | length' <<< "$QA_JSON")
  ids=$(jq -r '.rounds[-1].questions | map(.id) | join(" ")' <<< "$QA_JSON")
  _qa_write
  _qa_commit "$QA_ID: asked ${ids// /, } (round $round)"
  _qa_unlock
  _dsm_event question.asked "$QA_ID" round="$round" questions="${ids// /,}"
  _rec_url "$QA_TYPE" "$QA_ID"
  if anfs_json_on; then
    anfs_result id "$QA_ID" path "$QA_FILE" "round#" "$round" "questions[]" "${ids// /$'\n'}" commit "$QA_COMMIT" url "$REPLY"
    return 0
  fi
  anfs_info "$QA_ID: asked ${ids// /, } (round $round)"
  [[ -z "$QA_COMMIT" ]] || anfs_info "committed $QA_COMMIT (Dsm-Item: $QA_ID)"
  if [[ -n "$REPLY" ]]; then printf '%s\n' "$REPLY"; else printf '%s\n' "$(anfs_display "$QA_FILE")"; fi
  anfs_next "dsm wait $QA_ID (in the background: exit 0 once answered)"
}

# --- dsm answer ---------------------------------------------------------------------------

# Question <q>'s definition in QA_JSON, into QQ (one line of JSON); 1 when there is none
_qa_question() {
  QQ=$(jq -c --arg q "$1" '[.rounds[]?.questions[]? | select(.id == $q)] | first // empty' <<< "$QA_JSON")
  [[ -n "$QQ" ]]
}

# <value> for question QQ, checked, as JSON into REPLY (64 when it is not one of its answers)
_qa_value() {
  local v="$1" kind opts
  kind=$(jq -r '.kind' <<< "$QQ")
  case "$kind" in
    bool)
      case "${v,,}" in
        true|yes|y|on|1) REPLY=true ;;
        false|no|n|off|0) REPLY=false ;;
        *) cli_usage_err "${QQ_ID}: a bool answer is true or false (yes, no)" ;;
      esac ;;
    select)
      REPLY=$(jq -c --arg v "$v" 'if (.options // []) | index($v) then $v else empty end' <<< "$QQ")
      [[ -n "$REPLY" ]] || { opts=$(jq -r '.options // [] | join(", ")' <<< "$QQ"); cli_usage_err "${QQ_ID}: one of: $opts"; } ;;
    multi)
      [[ "$v" != - ]] || v=""
      REPLY=$(jq -c --arg v "$v" '($v | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0)) | unique) as $a
        | if ($a - (.options // [])) == [] then [(.options // [])[] | select(. as $o | $a | index($o))] else empty end' <<< "$QQ")
      [[ -n "$REPLY" ]] || { opts=$(jq -r '.options // [] | join(", ")' <<< "$QQ"); cli_usage_err "${QQ_ID}: a comma list of: $opts (- for none)"; } ;;
    text)
      [[ -n "${v//[[:space:]]/}" ]] || cli_usage_err "${QQ_ID}: an empty answer (--note alone, or --discuss)"
      REPLY=$(jq -nc --arg v "$v" '$v') ;;
    *) anfs_fail 1 "$QA_REL: ${QQ_ID} has kind ${kind}: dsm validate" ;;
  esac
}

# dsm answer <id> <q> [value] [--note] [--discuss|--withdraw]
_qa_cmd_answer() {
  local ref="$1" q="$2" has_value=false value="" vjson=null state="" note="${CLI_OPT[note]-}" set_note=false by at what out cur
  [[ $# -lt 3 ]] || { has_value=true value="$3"; }
  [[ -z "${CLI_OPT[note]+x}" ]] || set_note=true
  [[ "$q" =~ ^[qQ][1-9][0-9]*$ ]] || cli_usage_err "a question is Q<n> (Q1), as dsm question lists them"
  q="Q${q:1}"
  if [[ "${CLI_OPT[withdraw]:-false}" == true ]]; then
    [[ "${CLI_OPT[discuss]:-false}" != true ]] || cli_usage_err "--withdraw or --discuss, not both"
    ! $has_value || cli_usage_err "--withdraw takes no value"
    state=withdrawn
  elif [[ "${CLI_OPT[discuss]:-false}" == true ]]; then state=discuss
  elif $has_value; then state=answered
  elif $set_note; then state=""
  else cli_usage_err "answer what: a value, --note, --discuss or --withdraw"
  fi
  _qa_open "$ref"
  _qa_by; by="$REPLY"
  _qa_now; at="$REPLY"
  _qa_lock
  _qa_read "$QA_FILE" "$QA_ID" || { _qa_unlock; anfs_fail 1 "$QA_REL: $QA_WHY"; }
  QQ_ID="$q"
  _qa_question "$q" || { _qa_unlock; anfs_fail_next "$EX_NOTFOUND" "dsm question list $QA_ID" "$QA_ID has no question $q"; }
  if $has_value; then
    # a value that is none of its answers: 64, the lock let go first
    ( _qa_value "$value" >/dev/null 2>&1 ) || { _qa_unlock; _qa_value "$value"; }
    _qa_value "$value"; vjson="$REPLY"
  fi
  cur=$(jq -r '.state // ""' <<< "$QQ")
  out=$(jq -c --arg q "$q" --arg st "$state" --argjson hv "$has_value" --argjson v "$vjson" \
          --argjson sn "$set_note" --arg note "$note" --arg by "$by" --arg at "$at" '
    (.rounds[].questions[] | select(.id == $q)) |= (
      (if $st != "" then . + {state: $st, answered_by: $by, answered_at: $at} else . end)
      | (if $hv then . + {value: $v} else . end)
      | (if $sn then . + {note: (if $note == "" or $note == "-" then null else $note end)} else . end))' <<< "$QA_JSON") ||
    { _qa_unlock; anfs_fail 1 "$QA_REL: could not be changed"; }
  if [[ "$out" == "$QA_JSON" ]]; then
    _qa_unlock
    anfs_info "$QA_ID $q: nothing changed"
    if anfs_json_on; then anfs_result id "$QA_ID" question "$q" path "$QA_FILE" state "$cur" commit ""; fi
    return 0
  fi
  QA_JSON="$out"
  state="${state:-$cur}"
  case "$state" in
    answered) what="answered: $(jq -r 'if type == "array" then (if length == 0 then "none" else join(", ") end) else tostring end | .[0:60] | gsub("\n"; " ")' <<< "$vjson")" ;;
    discuss) what="to discuss" ;;
    withdrawn) what="withdrawn" ;;
    *) what="noted" ;;
  esac
  _qa_write
  _qa_commit "$QA_ID: $q $what"
  _qa_unlock
  _dsm_event question.answered "$QA_ID" question="$q" state="$state" \
    round="$(jq -r --arg q "$q" '.rounds[] | select(any(.questions[]; .id == $q)) | .round' <<< "$QA_JSON")"
  if anfs_json_on; then anfs_result id "$QA_ID" question "$q" path "$QA_FILE" state "$state" commit "$QA_COMMIT"; return 0; fi
  anfs_info "$QA_ID $q: $what"
  [[ -z "$QA_COMMIT" ]] || anfs_info "committed $QA_COMMIT (Dsm-Item: $QA_ID)"
}

# --- dsm question list, show --------------------------------------------------------------------

# The questions of the source's index (brought current), as a JSON array of rows (one per
# question: its item's id, title and link, the round's asker), oldest asked first, into REPLY: of
# item <id> when given, of <states> (space-separated) when given. A sidecar whose item the index
# has not is left out, and one that is not YAML (dsm validate names it)
_qa_rows() {
  local id="$1" states="$2" s where="" base="NULL"
  if [[ -n "$id" ]]; then _idx_q "$id"; where+=" AND q.record_id = $REPLY"; fi
  if [[ -n "$states" ]]; then
    local in=""
    for s in $states; do _idx_q "$s"; in+="${in:+, }$REPLY"; done
    where+=" AND q.state IN ($in)"
  fi
  if [[ -n "${ANFS_DSM_UI_URL:-}" ]]; then _fmt_ui_base "${FMT_PI:-}"; _idx_q "$REPLY/"; base="$REPLY"; fi
  # the record's state and unit: the fields its kind's roles: name (records.sh)
  local rs ru
  _rec_role_sql i state; rs="$REPLY"
  _rec_role_sql i unit; ru="$REPLY"
  REPLY=$(_idx_sql -noheader -list <<SQL
SELECT COALESCE(json_group_array(json(r)), '[]') FROM (
  SELECT json_object('record_id', q.record_id, 'record_type', i.type, 'title', NULLIF(i.title, ''),
    'item_state', NULLIF(CAST($rs AS TEXT), ''), 'unit_id', NULLIF(CAST($ru AS TEXT), ''),
    'url', $base || i.type || '/' || q.record_id, 'file', q.path, 'round', q.round, 'id', q.label,
    'prompt', q.prompt, 'kind', q.kind, 'options', json(q.options), 'state', q.state, 'value', json(q.value),
    'note', q.note, 'asked_by', q.asked_by, 'session_id', q.session_id, 'asked_at', q.asked_at,
    'answered_by', q.answered_by, 'answered_at', q.answered_at, 'fields', json((SELECT rf.fields FROM record_fields rf WHERE rf.path = i.path))) AS r
  FROM questions q JOIN records i ON i.path = (SELECT min(path) FROM records WHERE id = q.record_id)
  WHERE 1$where
  ORDER BY COALESCE(q.asked_at, ''), q.record_id, CAST(substr(q.label, 2) AS INTEGER), q.path, q.position);
SQL
  ) || anfs_fail_next 1 "dsm index --rebuild $(anfs_display "$FMT_SRC")" "the index of $(anfs_display "$FMT_SRC") could not be read"
}

# dsm question list [id] [--state s,...]: every question of the source (or of one record), from its
# index
_qa_cmd_question() {
  local ref="${1:-}" states="${CLI_OPT[state]:-}" s rows id="" rc=0
  _qa_need
  _fmt_source "" "$ref"
  _fmt_require_v2
  for s in ${states//,/ }; do _fmt_in "$s" "$QA_STATES" || cli_usage_err "--state: of $QA_STATES (comma-separated)"; done
  _index_lib
  if [[ -n "$ref" ]]; then
    _qa_record "$ref"
    id="$REPLY"
  else
    _idx_ready
  fi
  _qa_rows "$id" "${states//,/ }"
  rows="$REPLY"
  if anfs_json_on; then printf '%s\n' "$rows"; return 0; fi
  if [[ "$rows" == "[]" ]]; then anfs_info "no questions${states:+ $states}${ref:+ of $ref}"; return 0; fi
  jq -r --arg us "$US" '.[] | [.id, .record_id, .state, .kind,
      (.value | if . == null then "" elif type == "array" then join(", ") else tostring end | gsub("\n"; " ") | .[0:40]),
      (.prompt | gsub("\n"; " "))] | join($us)' <<< "$rows" |
    anfs_table "QUESTION RECORD STATE KIND ANSWER PROMPT" "id record_id state kind answer prompt"
}

# dsm question show <id> <question>: one question of an item, its row as question list's, through
# detail.sh (Q2 or q2)
_qa_cmd_question_show() {
  local ref="$1" q="${2^^}" row k v rc=0
  _qa_need
  _fmt_source "" "$ref"
  _fmt_require_v2
  _index_lib
  _qa_record "$ref"
  local id="$REPLY"
  _qa_rows "$id" ""
  [[ "$REPLY" != "[]" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm ask $id" "$id: no questions asked of it"
  row=$(jq -c --arg q "$q" 'map(select((.id | ascii_upcase) == $q)) | .[0] // empty' <<< "$REPLY")
  [[ -n "$row" ]] || anfs_fail_next "$EX_NOTFOUND" "dsm question list $id" "$id: no question $2"
  local -a opts=()
  while IFS="$GS" read -r k v; do
    case "$k" in
      options) IFS="$US" read -ra opts <<< "$v" || true; anfs_items options "${opts[@]}" ;;
      *) anfs_field "$k" "$v" ;;
    esac
  done < <(jq -r --arg us "$US" --arg gs "$GS" 'def s: if . == null then "" elif type == "array" then join(", ") else tostring end | gsub("\n"; " ");
      ["id", "record_id", "title", "item_state", "state", "kind", "prompt", "options", "value", "note", "round", "asked_by",
       "asked_at", "answered_by", "answered_at", "session_id", "unit_id", "url"][] as $k
      | $k + $gs + (if $k == "options" then ((.options // []) | map(tostring) | join($us)) else (.[$k] | s) end)' <<< "$row")
  anfs_detail
}

# --- dsm wait -----------------------------------------------------------------------------

# Follow the events of the source's space and the machine scope until <check fn> returns 0 (0), the
# deadline (epoch seconds) passes (1). <check fn> runs on an event whose type is one of <types>
# (space-separated short types) and whose subject is <subject>, on every source.pulled, and when
# <file> changes (its mtime: a pull, an edit; one stat a tick, no process). The one way dsm
# waits on its records: wait's, and what follows the bus for an item (anfs-sezza).
# Usage: _qa_follow <subject> <types> <file> <check fn> <deadline>
_qa_follow() {
  _QF_SUBJECT="$1" _QF_TYPES=" $2 " _QF_FILE="$3" _QF_CHECK="$4"
  local deadline="$5" rc=0
  if ! declare -F anfs_event_follow >/dev/null; then
    [[ -f "$_ANFS_LIB_DIR/events.sh" ]] || anfs_fail 69 "$_ANFS_LIB_DIR/events.sh is missing: install anfs/core again"
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/events.sh"
  fi
  # shellcheck disable=SC2034  # events.sh's
  ANFS_EVENT_DIRS=("$ANFS_EVENT_HOME/machine") ANFS_EVENT_EVERY=false
  if anfs_event_space_at "$FMT_SRC" 2>/dev/null && [[ -n "${_ANFS_EV_SID:-}" ]]; then
    ANFS_EVENT_DIRS+=("$ANFS_EVENT_HOME/$_ANFS_EV_SID")
  fi
  _QF_MARK=$(mktemp "${TMPDIR:-/tmp}/dsm-wait.XXXXXX") || anfs_fail 1 "no temporary file for the wait"
  anfs_event_follow_init
  # what changed between the first check and following
  if "$_QF_CHECK"; then rm -f -- "$_QF_MARK"; return 0; fi
  anfs_event_follow _qa_follow_event "$deadline" _qa_follow_tick || rc=$?
  rm -f -- "$_QF_MARK"
  case "$rc" in 0|2) return 0 ;; esac
  return 1
}

_qa_follow_event() {
  _anfs_ev_parse "$1" || return 1
  if [[ "$EV_TYPE" == source.pulled ]] || { [[ "$_QF_TYPES" == *" $EV_TYPE "* ]] && [[ "$EV_SUBJECT" == "$_QF_SUBJECT" ]]; }; then
    touch -- "$_QF_MARK"
    "$_QF_CHECK" && return 0
  fi
  return 1
}

# A tick: the file newer than the last look (2: done)
_qa_follow_tick() {
  [[ -n "$_QF_FILE" && "$_QF_FILE" -nt "$_QF_MARK" ]] || return 0
  touch -- "$_QF_MARK"
  if "$_QF_CHECK"; then return 1; fi
  return 0
}

# Wait's check: the sidecar read again; 0 when the questions waited for (QW_IDS) are answered as
# asked (all, or any): not open any more
_qa_wait_check() {
  local left
  _qa_read "$QA_FILE" "$QA_ID" || return 1
  left=$(jq -r --arg ids "$QW_IDS" '($ids | split(" ")) as $w
    | [.rounds[]?.questions[]? | select(.id as $i | $w | index($i)) | select(.state == "open")] | length' <<< "$QA_JSON") || return 1
  if [[ "$QW_MODE" == all ]]; then (( left == 0 ))
  else (( left < QW_N ))
  fi
}

# dsm wait <id> [--answered all|any] [--timeout S]
_qa_cmd_wait() {
  local ref="$1" timeout="${CLI_OPT[timeout]:-3600}" rc=0
  QW_MODE="${CLI_OPT[answered]:-all}"
  [[ "$QW_MODE" == all || "$QW_MODE" == any ]] || cli_usage_err "--answered: all or any"
  [[ "$timeout" =~ ^[0-9]+$ ]] || cli_usage_err "--timeout is seconds"
  _qa_open "$ref"
  [[ -f "$QA_FILE" ]] || anfs_fail_next 1 "dsm ask $QA_ID --question ..." "$QA_ID: nothing asked ($QA_REL)"
  _qa_read "$QA_FILE" "$QA_ID" || anfs_fail 1 "$QA_REL: $QA_WHY"
  # what is waited for: the questions open now
  QW_IDS=$(jq -r '[.rounds[]?.questions[]? | select(.state == "open") | .id] | join(" ")' <<< "$QA_JSON")
  QW_N=$(wc -w <<< "$QW_IDS"); QW_N="${QW_N//[[:space:]]/}"
  if [[ -n "$QW_IDS" ]]; then
    _qa_follow "$QA_ID" "$QA_WAIT_TYPES" "$QA_FILE" _qa_wait_check $(( EPOCHSECONDS + timeout )) || rc=1
  fi
  # what it is now: the questions waited for (all of them when none was open), from the index
  _index_lib
  _idx_ready
  _qa_rows "$QA_ID" ""
  local rows
  rows=$(jq -c --arg ids "$QW_IDS" 'if $ids == "" then . else ($ids | split(" ")) as $w | map(select(.id as $i | $w | index($i))) end' <<< "$REPLY")
  if anfs_json_on; then printf '%s\n' "$rows"
  else
    (( rc == 0 )) || anfs_warn "timed out after ${timeout}s"
    jq -r --arg us "$US" '.[] | [.id, .state,
        (.value | if . == null then "" elif type == "array" then join(", ") else tostring end | gsub("\n"; " ") | .[0:60]),
        (.note // "" | gsub("\n"; " ") | .[0:60])] | join($us)' <<< "$rows" |
      anfs_table "QUESTION STATE ANSWER NOTE" "id state answer note"
  fi
  return "$rc"
}

# --- lint ------------------------------------------------------------------------------------

# Every records/<id>.qa.yml of a record checked (FORMAT.md 2.10; a notice's responses, beside its
# records/<id>.yml, are the register's), as LINT rows [qa]: YAML, type qa, its record_id,
# rounds of questions, each question's definition and answer, ids unique
_fmt_lint_qa() {
  local f rel id json errs line
  shopt -s nullglob
  _rec_types
  _rec_scan
  local -a files=("$FMT_SRC/$DSM_RECORDS_DIR"/*.qa.yml)
  shopt -u nullglob
  (( ${#files[@]} )) || return 0
  command -v yq >/dev/null && command -v jq >/dev/null || return 0
  for f in "${files[@]}"; do
    rel="${f#"$FMT_SRC"/}" id="${f##*/}" id="${id%.qa.yml}"
    [[ ! -f "$FMT_SRC/$DSM_RECORDS_DIR/$id.yml" ]] || continue
    if [[ -z "${I_FILE[$id]:-}" && -z "${_REC_BYID[$id]:-}" ]]; then
      _lint "$rel" 0 qa error "a Q&A sidecar is $DSM_RECORDS_DIR/<id>.qa.yml, of a record: $id is none"
      continue
    fi
    if ! json=$(yq -o=json -I=0 '.' "$f" 2>/dev/null) || [[ "$json" != "{"* ]]; then
      _lint "$rel" 0 qa error "not YAML, or not a mapping (type: qa, record_id, rounds)"
      continue
    fi
    errs=$(jq -r --arg id "$id" "$QA_JQ_DEFS"'
      (if .type != "qa" then "type: \(.type // "none" | tostring): a Q&A sidecar has type: qa" else empty end),
      (if .record_id != $id then "record_id: \(.record_id // "none" | tostring): the file is \($id)'"'"'s" else empty end),
      (if (.rounds | type) != "array" then "rounds: a list of rounds" else
        (.rounds | to_entries[] | .key as $k | .value as $r
          | (if ($r | type) != "object" then "round \($k + 1): a mapping (round, asked_by, asked_at, questions)"
             else
               (if $r.round != ($k + 1) then "round \($k + 1): its round: is \($r.round // "none" | tostring)" else empty end),
               (if ($r.asked_at | type) != "string" then "round \($k + 1): no asked_at" else empty end),
               (if ($r.asked_by | type) != "string" then "round \($k + 1): no asked_by" else empty end),
               (if ($r.questions | type) != "array" or ($r.questions | length) == 0 then "round \($k + 1): no questions"
                else ($r.questions[] | qerrs("round \($k + 1) \(.id // "?")"; true)) end)
             end)),
        ([.rounds[]?.questions[]?.id | strings] | group_by(.) | map(select(length > 1) | .[0]) | .[] | "\(.): two questions have this id")
      end)' <<< "$json" 2>/dev/null) || errs="its questions could not be read"
    while IFS= read -r line; do
      [[ -z "$line" ]] || _lint "$rel" 0 qa error "$line"
    done <<< "$errs"
  done
}
