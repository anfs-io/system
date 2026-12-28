#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are wim.sh's and items.sh's (I_*, U_*, R_*, WM_*)
# An item changed by a command, not by hand (anfs-zr85): wim create, update, log create, promote
# and verify. Sourced by wim for those commands only, after wim.sh, items.sh and graph.sh.
#
# Each one reads the store (_wim_load: dsm record list), changes the one item's text (its front
# matter and, for a state and promote, its ## Log) and hands it to dsm whole (dsm record update
# --from -, --if the blob it was read at: 75 when it changed since); rewrites the generated list of
# the units whose list changed (unit render's, those units only); commits the files in one commit
# (dsm record commit: git commit --only, Dsm-Item: <id> and --trailer's), unless --no-commit; then
# prints what it did, or with --json the result object (anfs_result). Exit 64 used wrongly, 1
# otherwise (no such item, a refusal), dsm's code when dsm fails.

# The order keys are written in, for one that is added: after the last of those before it here
# that the item has, else before the front matter's end
WM_KEY_ORDER="type id title kind state unit priority assignee after needs repos tags alias created closed"
# An item of a list set (after, tags): no space, quote, bracket, brace or #
WM_WORD_RE='^[^][:space:]"'"'"'[{}#,]+$'
WM_UPDATE_FIELDS="state priority assignee unit after needs tags alias"
WM_NEW_FIELDS="priority assignee repos tags report issue objective created"
WM_WORD_RE_NEW='^[^][:space:]"'"'"'[{}#,]+$'

# <value> as a YAML scalar on stdout: plain when it is a plain word, else double-quoted
_wim_yaml_scalar() {
  local v="$1"
  if [[ "$v" =~ ^[A-Za-z0-9_][A-Za-z0-9_./@+-]*$ && ! "${v,,}" =~ ^(true|false|null|yes|no|on|off)$ ]]; then
    printf '%s' "$v"
  else
    v="${v//\\/\\\\}"; v="${v//\"/\\\"}"
    printf '"%s"' "$v"
  fi
}

# The lines of <file> into FL (no newlines), and its front matter's closing line's index into
# FL_END; 1 when it has none
_wim_lines() {
  local j
  mapfile -t FL < "$1"
  FL_END=-1
  [[ "${FL[0]:-}" =~ ^---[[:space:]]*$ ]] || return 1
  for (( j = 1; j < ${#FL[@]}; j++ )); do
    if [[ "${FL[$j]}" =~ ^(---|\.\.\.)[[:space:]]*$ ]]; then FL_END=$j; return 0; fi
  done
  return 1
}

# FL with front matter key <key> set to <line> (the whole line: "priority: 1"), or taken out when
# <line> is empty; its lines that go on (a block list, a block scalar, an indented value) go too
_wim_fm_set() {
  local key="$1" new="$2" j k cur="" at=-1 p
  local -A start=() stop=()
  for (( j = 1; j < FL_END; j++ )); do
    if [[ "${FL[$j]}" =~ ^([A-Za-z0-9_][A-Za-z0-9_.-]*)[[:space:]]*: ]]; then
      [[ -z "$cur" ]] || stop[$cur]=$j
      cur="${BASH_REMATCH[1]}"; start[$cur]=$j
    elif [[ "${FL[$j]}" == "#"* ]]; then
      [[ -z "$cur" ]] || stop[$cur]=$j
      cur=""
    fi
  done
  [[ -z "$cur" ]] || stop[$cur]=$FL_END
  local -a out=()
  if [[ -n "${start[$key]:-}" ]]; then
    out=("${FL[@]:0:${start[$key]}}")
    [[ -z "$new" ]] || out+=("$new")
    out+=("${FL[@]:${stop[$key]}}")
  else
    [[ -n "$new" ]] || return 0
    # after the last key before it in WM_KEY_ORDER that the item has
    if _wim_in "$key" "$WM_KEY_ORDER"; then
      for k in $WM_KEY_ORDER; do
        [[ "$k" != "$key" ]] || break
        [[ -z "${stop[$k]:-}" ]] || at="${stop[$k]}"
      done
    fi
    (( at >= 0 )) || at=$FL_END
    out=("${FL[@]:0:$at}" "$new" "${FL[@]:$at}")
  fi
  FL=("${out[@]}")
  for (( p = 1; p < ${#FL[@]}; p++ )); do
    if [[ "${FL[$p]}" =~ ^(---|\.\.\.)[[:space:]]*$ ]]; then FL_END=$p; break; fi
  done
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
}

# A change made (W_CHANGED, W_FROM, W_TO: aligned)
_wim_changed() { W_CHANGED+=("$1") W_FROM+=("$2") W_TO+=("$3"); }

# <field>=<value> of update, but state's, as written (into REPLY): priority, assignee, unit, after,
# tags, alias checked; an empty value (or -) takes the field out. Usage (64) when it is no such value
_wim_set_value() {
  local field="$1" value="${2-}" a
  local -a list=()
  [[ "$value" != - ]] || value=""
  case "$field" in
    priority) [[ -z "$value" || "$value" =~ ^[0-4]$ ]] || cli_field_err priority invalid "priority: 0 (highest) to 4" ;;
    assignee) [[ "$value" != *$'\n'* ]] || cli_field_err assignee invalid "assignee: one line" ;;
    unit) [[ -z "$value" || "$value" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || cli_field_err unit invalid "unit: a unit's id" ;;
    # FORMAT.md 2.6: needs is person, or nothing (the step taken)
    needs) [[ -z "$value" || "$value" == person ]] || cli_field_err needs invalid "needs: person, or empty to take it off" ;;
    after|tags|alias)
      IFS=',' read -ra list <<< "$value" || true
      value=""
      for a in "${list[@]}"; do
        a="${a#"${a%%[![:space:]]*}"}" a="${a%"${a##*[![:space:]]}"}"
        [[ -n "$a" ]] || continue
        if [[ "$field" == alias ]]; then
          [[ "$a" =~ $WM_ALIAS_RE ]] || cli_field_err alias invalid "alias: '$a': no spaces, quotes, brackets or braces"
        else
          [[ "$a" =~ $WM_WORD_RE ]] || cli_field_err "$field" invalid "$field: '$a': no spaces, quotes, brackets or #"
        fi
        _wim_in "$a" "$value" || value+="${value:+ }$a"
      done ;;
  esac
  REPLY="$value"
}

# FL_END for FL as built (its front matter's closing line)
_wim_lines_end() {
  local j
  for (( j = 1; j < ${#FL[@]}; j++ )); do [[ "${FL[$j]}" != --- ]] || { FL_END=$j; return 0; }; done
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
    anfs_fail_next "$EX_NOTFOUND" "wim list" "$1: no item of $(anfs_display "$WM_SRC") has that id or alias"
  W_ID="$REPLY" W_REL="${I_FILE[$REPLY]}" W_FILE="${I_PATH[$REPLY]}" _W_BLOB="${I_BLOB[$REPLY]}"
  W_UNITS=() W_EXTRA=() W_COMMIT=""
  text=$(_wim_dsm record show "$W_ID" "${WM_SARGS[@]}" --text)
  _wim_lines_of "$text" || anfs_fail 1 "$(anfs_display "$W_FILE"): its front matter does not close"
}

# FL handed to dsm as the item's text (--if _W_BLOB): W_ALIAS the word dsm says it by after
_wim_write_item() {
  local json
  json=$(printf '%s\n' "${FL[@]}" | _wim_dsm record update "$W_ID" "${WM_SARGS[@]}" --from - ${_W_BLOB:+--if "$_W_BLOB"} --json)
  IFS="$US" read -r _W_BLOB W_ALIAS < <(jq -r --arg us "$US" '.result // . | [(.blob // ""), (.alias // "")] | join($us)' <<< "$json")
}

# Write FL as the item's text, rewrite the lists of units <unit>... whose list changed (W_UNITS:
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
    _wim_unit_rewrite "$file" "$lines" | _wim_dsm record update "$u" "${WM_SARGS[@]}" --from - ${U_BLOB[$u]:+--if "${U_BLOB[$u]}"} >/dev/null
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
_wim_cmd_update() {
  local ref="$1" note="${CLI_OPT[note]:-}" a f v n msg="" first=""
  shift
  [[ $# -gt 0 ]] || cli_usage_err "what to change: <field>=<value>... (fields: $WM_UPDATE_FIELDS)"
  [[ "$note" != *$'\n'* ]] || cli_field_err note invalid "--note: one line"
  local -a fields=() values=()
  local -A seen=()
  for a in "$@"; do
    [[ "$a" == ?*=* ]] || cli_usage_err "$a: a change is <field>=<value> (state=done, priority=1)"
    f="${a%%=*}" v="${a#*=}"
    _wim_in "$f" "$WM_UPDATE_FIELDS" || cli_field_err "$f" unknown "$f: a field changed is one of: $WM_UPDATE_FIELDS"
    [[ -z "${seen[$f]:-}" ]] || cli_field_err "$f" invalid "$f: given twice"
    seen[$f]=1
    if [[ "$f" == state ]]; then
      _wim_in "$v" "$WM_STATES" || cli_field_err state invalid "a state is one of: $WM_STATES"
    else
      _wim_set_value "$f" "$v"; v="$REPLY"
    fi
    fields+=("$f") values+=("$v")
  done
  _wim_write_open "$ref"
  # --if <version>: only if the item is at the version its reader had (core AGENTS.md, "The
  # toolkit API": a stale edit is 75, nothing written)
  [[ -z "${CLI_OPT[if]:-}" || "${CLI_OPT[if]}" == "$_W_BLOB" ]] ||
    anfs_fail_next 75 "wim show $W_ID" "$W_ID changed since it was read (--if ${CLI_OPT[if]}; it is at ${_W_BLOB:-none}): read it again"
  W_CHANGED=() W_FROM=() W_TO=() W_REOPEN=""
  local -a units=()
  for n in "${!fields[@]}"; do
    f="${fields[$n]}" v="${values[$n]}"
    if [[ "$f" == state ]]; then _wim_state_apply "$v" "$note"; units+=("${I_UNIT[$W_ID]}")
    else _wim_set_apply "$f" "$v"; units+=(${REPLY:+$REPLY})
    fi
  done
  if [[ ${#W_CHANGED[@]} -eq 0 ]]; then
    a=""
    for n in "${!fields[@]}"; do a+="${a:+, }${fields[$n]} ${values[$n]:-unset}"; done
    anfs_info "$W_ID: $a already: nothing changed"
    if anfs_json_on; then anfs_result id "$W_ID" path "$W_FILE" field "${fields[0]}" from "${values[0]}" to "${values[0]}" commit "" "units[]" "" "fields[]" ""; fi
    return 0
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
  # the unit's list: the item's unit (and both, when unit changed)
  [[ " ${W_CHANGED[*]} " == *" state "* || " ${W_CHANGED[*]} " == *" unit "* ]] || units=()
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

# state=<to>: state:, closed: (done, dropped; taken out otherwise) and a line in its ## Log; done
# refused while its commits are on a branch not merged, warned of when no commit names it
_wim_state_apply() {
  local to="$1" note="$2" from today
  from="${I_STATE[$W_ID]}"
  [[ "$from" != "$to" ]] || return 0
  if [[ "$to" == done ]]; then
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
  _wim_now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  _wim_fm_set state "state: $to"
  case "$to" in
    done|dropped) _wim_fm_set closed "closed: $today" ;;
    *) _wim_fm_set closed "" ;;
  esac
  _wim_actor
  _wim_log_add "- state: ${from:-none} → $to ($REPLY)${note:+: $note}"
  _wim_changed state "$from" "$to"
  # made active again: an alias an active item has now is its no more, a new word when it had one
  if [[ "$from" == done || "$from" == dropped ]] && _wim_in "$to" "draft ready"; then _wim_alias_reopen; fi
}

# The open item (W_ID) made active again (FORMAT.md 2.4): its aliases another active item has
# taken since are dropped, and a new word given when that leaves it none (dsm's: W_REOPEN); alias:
# rewritten, the change and a log line. Nothing when no other active item has one of them and it
# has its word
_wim_alias_reopen() {
  local a kept="" lost="" from="${I_ALIAS[$W_ID]}"
  for a in $from; do
    if [[ -n "${ALIAS[$a]:-}" && "${ALIAS[$a]}" != "$W_ID" ]] && _wim_active "${ALIAS[$a]}"; then lost+="${lost:+, }$a (${ALIAS[$a]}'s)"
    else kept+="${kept:+ }$a"
    fi
  done
  # shellcheck disable=SC2086 # a list of words
  if [[ -z "$lost" ]] && _wim_alias_word $from; then return 0; fi
  # shellcheck disable=SC2086 # a list of words
  if _wim_alias_word $kept; then
    _wim_alias_flow $kept
    _wim_fm_set alias "alias: $REPLY"
    _wim_log_add "- alias: ${from:-none} → $kept${lost:+ ($lost: an active item has it)}"
    _wim_changed alias "$from" "$kept"
    return 0
  fi
  # none left that is a word: dsm gives one (_wim_alias_reopen_word)
  if [[ -n "$kept" ]]; then _wim_alias_flow $kept; _wim_fm_set alias "alias: $REPLY"
  else _wim_fm_set alias "alias: []"
  fi
  W_REOPEN="$from$US$kept$US$lost"
}

# The reopened item written once (not committed) so dsm gives it its new word, then the log line
# and the change that say it
_wim_alias_reopen_word() {
  local from kept lost
  IFS="$US" read -r from kept lost <<< "$W_REOPEN"
  _wim_write_item
  local text
  text=$(_wim_dsm record show "$W_ID" "${WM_SARGS[@]}" --text)
  _wim_lines_of "$text" || true
  kept="$W_ALIAS${kept:+ $kept}"
  _wim_log_add "- alias: ${from:-none} → $kept${lost:+ ($lost: an active item has it)}"
  _wim_changed alias "$from" "$kept"
}

# <field>=<value> on the open item (W_ID, FL): a change when it differs; the units whose list it
# changes into REPLY (unit: the old and the new)
_wim_set_apply() {
  local field="$1" value="$2" from line a v units=""
  case "$field" in
    priority) from="${I_PRIORITY[$W_ID]}" ;;
    assignee) from="${I_ASSIGNEE[$W_ID]}" ;;
    unit) from="${I_UNIT[$W_ID]}"
      [[ -z "$value" || -n "${U_FILE[$value]:-}" ]] || cli_field_err --exit 1 --next "wim unit list" unit unknown "unit $value: no such unit"
      units="$from $value" ;;
    after) from="${I_AFTER[$W_ID]}"
      # each an item of the store (an alias resolved to its id) or of another store on this
      # machine (anfs-rbv2c: <store id>:<id>, or an id whose prefix is another store's)
      v=""
      for a in $value; do
        _gr_after_entry "$a"
        [[ "$REPLY" != "$W_ID" ]] || cli_field_err --exit 1 after invalid "after: $a is the item itself"
        _wim_in "$REPLY" "$v" || v+="${v:+ }$REPLY"
      done
      value="$v"
      # [lint: cycle], refused at write
      ! _gr_would_cycle "$W_ID" "$value" ||
        cli_field_err --exit 1 after invalid "after: a cycle: $W_ID after $REPLY: no order could finish them" ;;
    tags) from="${I_TAGS[$W_ID]}" ;;
    needs) from="${I_NEEDS[$W_ID]}" ;;
    alias) from="${I_ALIAS[$W_ID]}"
      # FORMAT.md 2.4: an active item's are no other active item's, nor an id or a unit's
      for a in $value; do
        if [[ -n "${I_FILE[$a]:-}${U_FILE[$a]:-}" ]]; then cli_field_err --exit "$EX_EXISTS" alias taken "alias $a: an item's or a unit's id"; fi
        _wim_active "$W_ID" || continue
        [[ -z "${ALIAS[$a]:-}" || "${ALIAS[$a]}" == "$W_ID" ]] || ! _wim_active "${ALIAS[$a]}" ||
          cli_field_err --exit "$EX_EXISTS" --next "wim show $a" alias taken "alias $a: ${ALIAS[$a]} has it already"
      done ;;
  esac
  REPLY=""
  [[ "$from" != "$value" ]] || return 0
  line=""
  if [[ -n "$value" ]]; then
    case "$field" in
      priority|unit|needs) line="$field: $value" ;;
      assignee) line="assignee: $(_wim_yaml_scalar "$value")" ;;
      after|tags) line="$field: [${value// /, }]" ;;
      # shellcheck disable=SC2086 # a list of words
      alias) _wim_alias_flow $value; line="alias: $REPLY" ;;
    esac
  fi
  _wim_fm_set "$field" "$line"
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

# wim promote <id>: kind plan, and the plan's sections it lacks, below its body. A catalog's row
# (<unit>#<slug>) with no item: _wim_promote_row
_wim_cmd_promote() {
  local ref="$1" from j
  if [[ "$ref" == *#* && "$ref" != */* ]]; then _wim_promote_row "$ref"; return; fi
  _wim_write_open "$ref"
  from="${I_KIND[$W_ID]}"
  local -A has=()
  for (( j = FL_END + 1; j < ${#FL[@]}; j++ )); do
    [[ ! "${FL[$j]}" =~ ^##[[:space:]]+(Spec|Plan|Tasks|Log)[[:space:]]*$ ]] || has[${BASH_REMATCH[1]}]=1
  done
  if [[ "$from" == plan && -n "${has[Spec]:-}" && -n "${has[Plan]:-}" && -n "${has[Tasks]:-}" ]]; then
    anfs_info "$W_ID is a plan already, with its sections: nothing changed"
    if anfs_json_on; then anfs_result id "$W_ID" path "$W_FILE" field kind from "$from" to plan commit "" "units[]" ""; fi
    return 0
  fi
  _wim_fm_set kind "kind: plan"
  local -a add=()
  while [[ ${#FL[@]} -gt 0 && -z "${FL[-1]//[[:space:]]/}" ]]; do unset 'FL[-1]'; done
  # the sections go before an ## Log it has (a log stays last), else at the end
  local logat=-1
  for (( j = FL_END + 1; j < ${#FL[@]}; j++ )); do
    [[ ! "${FL[$j]}" =~ ^##[[:space:]]+Log[[:space:]]*$ ]] || { logat=$j; break; }
  done
  [[ -n "${has[Spec]:-}" ]] || add+=("## Spec" "" "Acceptance (to write): When ..., the tool shall ..." "")
  [[ -n "${has[Plan]:-}" ]] || add+=("## Plan" "" "(to write: the approach, the files to read first, the test spec)" "")
  [[ -n "${has[Tasks]:-}" ]] || add+=("## Tasks" "" "- [ ] T001 (to write)" "")
  if (( logat >= 0 )); then
    FL=("${FL[@]:0:$logat}" "${add[@]}" "${FL[@]:$logat}")
  else
    FL+=("" "${add[@]}")
    unset 'FL[-1]'
  fi
  _wim_actor
  _wim_log_add "- promoted: kind ${from:-none} → plan ($REPLY)"
  _wim_write_close "$W_ID: promoted to a plan" "${I_UNIT[$W_ID]}"
  _wim_write_said "promoted: kind $from → plan" kind "$from" plan
}

# wim promote <unit>#<slug>: the row becomes an item (FORMAT.md 2.7), a plan: its title the
# feature, its Spec the row's What, its unit, priority, area tag (one the unit declares), deferred,
# state done for a ✓ row, and its aliases: a fresh word (an active one: dsm's) and the slug (so a
# Dsm-Item: <unit>#<slug> trailer stays its); the row's Item cell then names it. One commit: the
# item, the catalog, the unit's list
_wim_promote_row() {
  local ref="$1" r u title today state tags="" line cat q json id rel
  _wim_source "${CLI_OPT[source]:-}"
  _wim_load
  _wim_rows_load
  r="${ROW_OF[$ref]:-}"
  [[ -n "$r" ]] || anfs_fail_next "$EX_NOTFOUND" "wim feature list ${ref%%#*}" "$ref: no row of a feature catalog has that slug"
  if [[ -n "${R_ITEM[$r]}" ]]; then
    anfs_fail_next 1 "wim promote ${R_ITEM[$r]}" "$ref is ${R_ITEM[$r]} already (its Item cell)"
  fi
  if [[ -n "${ALIAS[$ref]:-}" ]]; then
    anfs_fail_next 1 "wim show ${ALIAS[$ref]}" "$ref is ${ALIAS[$ref]}'s old name already: name it in the row's Item cell"
  fi
  (( ${R_ITEMCOL[$r]:-0} > 0 )) ||
    anfs_fail 1 "${R_FILE[$r]}:${R_LINE[$r]}: its table has no Item column, where the item is named: add one (| Item |)"
  u="${R_UNIT[$r]}" title="${R_FEATURE[$r]}"
  [[ ${#title} -le 100 ]] || title="${title:0:97}..."
  _wim_now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  state=draft
  [[ -z "${R_DONE[$r]}" ]] || state=done
  [[ -z "${R_AREATAG[$r]}" ]] || ! _wim_in "${R_AREATAG[$r]}" "${U_TAGS[$u]:-}" || tags="${R_AREATAG[$r]}"
  [[ -z "${R_DEFER[$r]}" ]] || tags+="${tags:+ }deferred"
  q="${title//\\/\\\\}"; q="${q//\"/\\\"}"
  FL=("---" "type: item" "title: \"$q\"" "kind: plan" "state: $state" "unit: $u")
  [[ -z "${R_PRIO[$r]}" ]] || FL+=("priority: ${R_PRIO[$r]}")
  [[ -z "$tags" ]] || FL+=("tags: [${tags// /, }]")
  FL+=("alias: [\"$ref\"]" "created: $today")
  [[ "$state" != done ]] || FL+=("closed: $today")
  FL+=("---" "" "# $title" "" "## Spec" "" "${R_WHAT[$r]:-(to write)}" "")
  [[ -z "${R_REF[$r]}" ]] || FL+=("Surveyed from: ${R_REF[$r]}." "")
  FL+=("Row ${R_N[$r]} of [$u's feature catalog](../${R_FILE[$r]}) (\`$ref\`)." ""
       "Acceptance (to write): When ..., the tool shall ..." "" "## Plan" "" "(to write: the approach, the files to read first, the test spec)" ""
       "## Tasks" "" "- [ ] T001 (to write)")
  _wim_lines_end
  _wim_actor
  _wim_log_add "- promoted from the catalog's row $ref ($REPLY)"
  # the item, its id and word dsm's
  json=$(printf '%s\n' "${FL[@]}" | _wim_dsm record create "${WM_SARGS[@]}" --type items --from - --json)
  IFS="$US" read -r id rel < <(jq -r --arg us "$US" '.result // . | [.id, .path] | join($us)' <<< "$json")
  # the row's Item cell
  cat="$WM_TREE/${R_FILE[$r]}"
  line=$(_wim_row_with_item "$cat" "${R_LINE[$r]}" "${R_ITEMCOL[$r]}" "[$id](../$WM_IDIR/${rel##*/})") ||
    anfs_fail 1 "${R_FILE[$r]}:${R_LINE[$r]}: the row could not be read again"
  printf '%s\n' "$line" | _wim_dsm record update "${R_FILE[$r]}" "${WM_SARGS[@]}" --from - >/dev/null
  W_ID="$id" W_FILE="$rel" W_REL="$WM_IDIR/${rel##*/}" W_UNITS=() W_EXTRA=("${R_FILE[$r]}") W_COMMIT=""
  _wim_units_render "$u"
  _wim_commit "$id: promoted from $ref" "$id" "$W_REL" "${W_UNITS[@]}" "${W_EXTRA[@]}"
  _wim_write_said "promoted from $ref" kind "" plan
}

# wim verify <id> [--note text]: the person's review of an item (FORMAT.md 2.1's verified): a
# {by, at} entry added to its verified: list (a block list; one is begun when it has none). The
# person's, never an agent's: refused to an agent (ANFS_ACTOR, 77), as a guard's skip is. One commit
_wim_cmd_verify() {
  local ref="$1" by at j start=-1 stop=-1 entry
  if anfs_actor_agent; then
    anfs_fail 77 "verify is the person's review of what an agent wrote: an agent ($ANFS_ACTOR) does not verify; ask the person to run it"
  fi
  _wim_write_open "$ref"
  by="${CLI_OPT[by]:-human:${USER:-$(id -un)}}"
  [[ "$by" =~ ^[A-Za-z0-9_][A-Za-z0-9_.:@/+-]*$ ]] || cli_usage_err "--by: an actor (human:<id>, <harness>/<version>)"
  _wim_now; _wim_iso "$REPLY"; at="$REPLY"
  entry="  - {by: $by, at: \"$at\"}"
  for (( j = 1; j < FL_END; j++ )); do
    if (( start < 0 )); then
      [[ "${FL[$j]}" =~ ^verified[[:space:]]*: ]] && start=$j
      continue
    fi
    [[ "${FL[$j]}" =~ ^[[:space:]] ]] || { stop=$j; break; }
  done
  (( start < 0 || stop >= 0 )) || stop=$FL_END
  if (( start < 0 )); then
    FL=("${FL[@]:0:$FL_END}" "verified:" "$entry" "${FL[@]:$FL_END}")
  elif [[ "${FL[$start]}" =~ ^verified[[:space:]]*:[[:space:]]*$ ]]; then
    FL=("${FL[@]:0:$stop}" "$entry" "${FL[@]:$stop}")
  else
    anfs_fail 1 "$W_ID: its verified: is not a block list (verified:, then - {by, at} lines): change it by hand"
  fi
  _wim_lines_end
  _wim_write_close "$W_ID: verified by $by${CLI_OPT[note]:+: ${CLI_OPT[note]}}"
  _wim_write_said "verified by $by" verified "" "$at"
}

# --- wim create ------------------------------------------------------------------------------------

# wim create <title...>: a new item (dsm record create: its id, its word, generated:)
_wim_cmd_create() {
  local title="$*" kind="${CLI_OPT[kind]:-idea}" state="${CLI_OPT[state]:-draft}" unit="${CLI_OPT[unit]:-}"
  local after="${CLI_OPT[after]:-}" needs="${CLI_OPT[needs]:-}" body today a text="" aliases="" commit=false json id file url
  local -a fkeys=() fvals=()
  [[ -n "${title//[[:space:]]/}" ]] || cli_field_err title required "an item needs a title"
  [[ "$title" != *$'\n'* ]] || cli_field_err title invalid "a title is one line of at most 100 characters"
  (( ${#title} <= 100 )) || cli_field_err title too_long "a title is one line of at most 100 characters"
  _wim_in "$kind" "$WM_KINDS" || cli_field_err kind invalid "--kind: one of $WM_KINDS"
  _wim_in "$state" "$WM_STATES" || cli_field_err state invalid "--state: one of $WM_STATES"
  [[ -z "$needs" || "$needs" == person ]] || cli_field_err needs invalid "--needs: person"
  [[ "${CLI_OPT[commit]:-false}" != true ]] || commit=true
  $commit || [[ -z "${CLI_OPT[message]:-}${CLI_OPT[trailer]:-}" ]] || cli_usage_err "-m and --trailer are --commit's"
  _wim_new_item_input
  _wim_source "${CLI_OPT[source]:-}"
  _wim_load
  [[ -z "$unit" || -n "${U_FILE[$unit]:-}" ]] || cli_field_err --exit 1 --next "wim unit list" unit unknown "$unit: no such unit"
  # an alias names one active item: one that another active item has (or an id, a unit's) is
  # refused, naming it (a retry finds it); a closed item's is reused. A new item that is active
  # gets a word of its own when it is given none (FORMAT.md 2.4: dsm's)
  for a in $aliases; do
    REPLY=""
    if [[ -n "${I_FILE[$a]:-}${U_FILE[$a]:-}" ]]; then REPLY="$a"
    elif [[ "$state" != done && "$state" != dropped && -n "${ALIAS[$a]:-}" ]] && _wim_active "${ALIAS[$a]}"; then REPLY="${ALIAS[$a]}"
    fi
    [[ -z "$REPLY" ]] || cli_field_err --exit "$EX_EXISTS" --next "wim show $a" alias taken "--alias $a: $REPLY has it already"
  done
  after="${after//,/ }"
  local aa=""
  for a in $after; do _gr_after_entry "$a"; _wim_in "$REPLY" "$aa" || aa+="${aa:+ }$REPLY"; done
  after="$aa"
  _wim_now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  local q="${title//\\/\\\\}"; q="${q//\"/\\\"}"
  body="---"$'\n'"type: item"$'\n'"title: \"$q\""$'\n'"kind: $kind"$'\n'"state: $state"$'\n'
  [[ -z "$unit" ]] || body+="unit: $unit"$'\n'
  _wim_new_item_fields "priority assignee"
  [[ -z "$after" ]] || body+="after: [${after// /, }]"$'\n'
  [[ -z "$needs" ]] || body+="needs: person"$'\n'
  _wim_new_item_fields "repos tags report issue objective"
  # its aliases here (dsm puts the word it gives first)
  if [[ -n "$aliases" ]]; then
    # shellcheck disable=SC2086 # a list of words
    _wim_alias_flow $aliases; body+="alias: $REPLY"$'\n'
  elif [[ "$state" != done && "$state" != dropped ]]; then body+="alias: []"$'\n'
  fi
  _wim_new_item_fields created
  _wim_in created "${fkeys[*]:-}" || body+="created: $today"$'\n'
  body+="---"$'\n\n'"# $title"$'\n'
  [[ -z "$needs" || "$text" == *"**Needs the person:**"* ]] || body+=$'\n'"**Needs the person:** "$'\n'
  [[ -z "$text" ]] || body+=$'\n'"$text"$'\n'
  json=$(printf '%s' "$body" | _wim_dsm record create "${WM_SARGS[@]}" --type items --from - --json)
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
  while IFS= read -r line; do
    IFS=', ' read -ra ws <<< "$line"
    for w in "${ws[@]}"; do
      [[ "$w" =~ $WM_ALIAS_RE ]] || cli_field_err alias invalid "--alias $w: a name with no spaces, quotes, brackets or braces"
      _wim_in "$w" "$aliases" || aliases+="${aliases:+ }$w"
    done
  done <<< "${CLI_OPT[alias]:-}"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *=* ]] || cli_usage_err "--field $line: key=value"
    k="${line%%=*}" v="${line#*=}"
    _wim_in "$k" "$WM_NEW_FIELDS" || cli_field_err "$k" unknown "--field $k: one of $WM_NEW_FIELDS (the others have their own options)"
    ! _wim_in "$k" "${fkeys[*]:-}" || cli_field_err "$k" invalid "--field $k: given twice"
    [[ "$v" != *$'\n'* && -n "$v" ]] || cli_field_err "$k" invalid "--field $k: a value, one line"
    case "$k" in
      priority) [[ "$v" =~ ^[0-4]$ ]] || cli_field_err priority invalid "--field priority: 0 (highest) to 4" ;;
      created) [[ "$v" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || cli_field_err created invalid "--field created: a date, YYYY-MM-DD" ;;
      report) [[ "$v" =~ ^r-[0-9]{8}-[0-9]+$ ]] || cli_field_err report invalid "--field report: an anfs bug id (r-20261022-1)" ;;
    esac
    if [[ "$k" == tags || "$k" == repos ]]; then
      local out=""
      IFS=', ' read -ra ws <<< "$v"
      for w in "${ws[@]}"; do
        [[ -n "$w" ]] || continue
        [[ "$w" =~ $WM_WORD_RE_NEW ]] || cli_field_err "$k" invalid "--field $k: '$w': no spaces, quotes, brackets or #"
        out+="${out:+, }$w"
      done
      v="[$out]"
    elif [[ ! "$v" =~ ^[A-Za-z0-9_][A-Za-z0-9_./@:+#-]*$ || "${v,,}" =~ ^(true|false|null|yes|no|on|off)$ ]] || [[ "$k" == objective ]]; then
      v="${v//\\/\\\\}"; v="${v//\"/\\\"}"; v="\"$v\""
    fi
    fkeys+=("$k") fvals+=("$v")
  done <<< "${CLI_OPT[field]:-}"
}

# The --field lines of <keys> (in that order) onto body
_wim_new_item_fields() {
  local k j
  for k in $1; do
    for j in "${!fkeys[@]}"; do [[ "${fkeys[$j]}" != "$k" ]] || body+="$k: ${fvals[$j]}"$'\n'; done
  done
}
