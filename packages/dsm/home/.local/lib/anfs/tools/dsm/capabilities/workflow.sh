#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's workflow capability (beret, 1z8u88k7lm; caddy Q12): a record's states, each in a category
# (open, active, done, dropped: a tool binds to a category, never a state's name), the moves its
# schema gives and the store's declarations over it (store.yml schemas:), closed_at (the kind's
# closed role) set on entering a done or dropped category and taken off on leaving them, a line in
# its log (the log capability). What wim's write.sh did, moved into the store engine: no kind's
# name here.

# Whether <state> is of the done or dropped category (closed); 1 open, active or unknown
_itm_closed() { _itm_schema; _itm_in "$1" "$IM_CLOSED"; }

# The store's categories as SQL rows for the views (temp.itm_cat: views.sql), into REPLY: an
# INSERT of each state's, for the store at <source> (dsm_params' source)
_itm_cat_sql() {
  local st src="$1" q out="" a n=0
  _itm_schema
  _itm_sqlq "$src"; q="$REPLY"
  for st in $IM_STATES; do
    n=$(( n + 1 ))
    _itm_sqlq "$st"; a="$REPLY"
    _itm_sqlq "${IM_CATEGORY[$st]}"; out+="INSERT OR REPLACE INTO itm_cat VALUES ($q, $a, $REPLY, $n);"$'\n'
  done
  # the kinds with the rollup capability (a row says the store's: none read as Quire's default)
  out+="INSERT OR REPLACE INTO itm_rollup VALUES ($q, '');"$'\n'
  for st in $IM_ROLLUP_KINDS; do
    _itm_sqlq "$st"; out+="INSERT OR REPLACE INTO itm_rollup VALUES ($q, $REPLY);"$'\n'
  done
  REPLY="$out"
}

# state=<to>: state:, closed_at: (a state of the done or dropped category: now; taken out
# otherwise) and, for a kind with the log capability, a line in its ## Log; a move the store's
# declarations (store.yml schemas: anfs/item moves) do not list refused (64: egret Q2); done
# derived for a kind with the rollup capability (an epic: crag Q5), never set; a state of the
# done category refused while its commits are on a branch not merged, warned of when no commit
# names it
_itm_state_apply() {
  local to="$1" note="$2" from now
  from="${IT_STATE[$W_ID]}"
  [[ "$from" != "$to" ]] || return 0
  _itm_schema
  if [[ "$IM_MOVES_ANY" != true && -n "$from" ]] && ! _itm_in "$to" "${IM_MOVES[$from]:-}"; then
    cli_field_err state invalid "$W_ID: $from → $to is no move of the store's workflow (store.yml schemas: anfs/item moves: from $from, ${IM_MOVES[$from]:-none})"
  fi
  if [[ "${IM_CATEGORY[$to]:-}" == "done" ]] && _itm_in "${IT_KIND[$W_ID]}" "$IM_ROLLUP_KINDS"; then
    # crag Q5: a rollup record's (an epic's) done is derived, never written
    _itm_derive
    cli_field_err --exit 1 --next "dsm item list --epic_id $W_ID" state invalid \
      "$W_ID: $to is derived for kind ${IT_KIND[$W_ID]}, never set: it is $to when every item under it is done or dropped (${RU_DONE[$W_ID]:-0} of ${RU_TOTAL[$W_ID]:-0} now); set its intent (an open state, or dropped)"
  fi
  if [[ "${IM_CATEGORY[$to]:-}" == done ]]; then
    if (( ${PG_OPEN[$W_ID]:-0} > 0 )); then
      _itm_unmerged_branches "$W_ID"
      anfs_fail 1 "$W_ID: not done: ${PG_OPEN[$W_ID]} of its commits are on a branch not merged (${REPLY:-unknown}); merge it first (dsm validate's unmerged rule)"
    fi
    # No commit backs it (anfs-ov2uo): said now, not on release day, when the gate's claim check
    # stops on it. A warning: work done elsewhere (another organisation's repo) is still done
    _itm_store
    if $IM_HASPI && (( ${PG_MERGED[$W_ID]:-0} == 0 )); then
      anfs_warn "$W_ID: no commit in the space's repos names it yet (Dsm-Item: $W_ID): the release's gate will find it unbacked; add the trailer to the commit that did the work, one line per item it serves"
    fi
  fi
  _itm_now; _itm_iso "$REPLY"; now="$REPLY"
  _itm_set state "$to"
  if _itm_closed "$to"; then _itm_set closed_at "$now"; else _itm_set closed_at ""; fi
  if dsm_schema_capable item log "${IT_KIND[$W_ID]}"; then
    _itm_actor
    _itm_log_add "- state: ${from:-none} → $to ($REPLY)${note:+: $note}"
  fi
  _itm_changed state "$from" "$to"
  # made open again: it keeps its name; one with none is given a word
  if _itm_closed "$from" && ! _itm_closed "$to"; then _itm_alias_reopen; fi
}

# dsm document update <ref> <field>=<value>... [--note] [--items]: a document's fields in one
# write and one commit, each checked by its kind's schema (dsm_schema_assign); its workflow's
# field (the workflow capability's <kind>: {field, states}) only to one of its states, a move of
# the store's moves where the kind is the type's (none declared: any); a part (a catalog row) is
# its unit's file's, never written here
_itm_cmd_document_update() {
  local ref="$1" note="${CLI_OPT[note]:-}" js type kind id path a f v from msg="" st
  shift
  [[ $# -gt 0 ]] || cli_usage_err "what to change: <field>=<value>... (dsm schema show anfs/document --store .)"
  [[ "$note" != *$'\n'* ]] || cli_field_err note invalid "--note: one line"
  _itm_source "${CLI_OPT[source]:-}" "$ref"
  # a path: the store's relative one (dsm document create prints it whole)
  if [[ "$ref" == /* ]]; then _itm_store; [[ "$ref" != "$IM_SRC/"* ]] || ref="${ref#"$IM_SRC/"}"; fi
  js=$(_itm_dsm record show "$ref" "${IM_SARGS[@]}" --json </dev/null) ||
    anfs_fail_next 66 "dsm document list" "$ref: no such document"
  # a record type's (a unit: the store's records) or a plain document's (an ADR, a note)
  local rtype
  rtype=$(jq -r '.type // ""' <<< "$js")
  type=$(jq -r '.fields.type // .type // ""' <<< "$js") kind=$(jq -r '.kind // .fields.kind // ""' <<< "$js")
  id=$(jq -r '.id // ""' <<< "$js") path=$(jq -r '.path // ""' <<< "$js")
  [[ "$type" == document ]] || cli_usage_err "$ref: a record of type $type, not a document (dsm item update for an item)"
  _itm_store
  path="${path#"$IM_SRC/"}"
  dsm_schema_load document "$IM_SRC" || anfs_fail 1 "$DSM_SCHEMA_WHY"
  dsm_schema_capable document part "$kind" &&
    cli_usage_err "$ref: a part of another document ($kind): change it in its record's file"
  local rc=0
  dsm_schema_assign document "$kind" "$@" || rc=$?
  (( rc != 77 )) || anfs_fail 77 "$DSM_SCHEMA_WHY"
  (( rc == 0 )) || cli_field_err "${DSM_SCHEMA_FIELD:-field}" invalid "$DSM_SCHEMA_WHY"
  if dsm_schema_workflow document "$kind"; then
    local wf="$REPLY" states="$QL_VALUES"
    for a in "$@"; do
      f="${a%%=*}" v="${a#*=}"
      [[ "$f" == "$wf" && -n "$v" && "$v" != - ]] || continue
      _itm_in "$v" "$states" || cli_field_err "$f" invalid "$f: a state of $kind's workflow, one of: $states"
      from=$(jq -r --arg f "$f" '.fields[$f] // .[$f] // "" | tostring' <<< "$js")
      # the type's moves bind its own kinds (an item's); a kind's own workflow moves freely
      if [[ -z "${DS_LIFE[document$_DS_US$kind]:-}" && -n "$from" && "$from" != "$v" ]] &&
         [[ "${DS_MOVES_ANY[document]:-true}" != true ]] && ! _itm_in "$v" "${DS_MOVES[document$_DS_US$from]:-}"; then
        cli_field_err "$f" invalid "$from → $v is no move of the store's workflow (from $from: ${DS_MOVES[document$_DS_US$from]:-none})"
      fi
      st="$v"
    done
  fi
  for a in "$@"; do msg+="${msg:+, }${a%%=*} ${a#*=}"; done
  [[ -z "${st:-}" ]] || msg="$st"
  local -a cargs=(--commit -m "${CLI_OPT[message]:-$id: $msg${note:+: $note}}")
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || cargs=()
  [[ -z "${CLI_OPT[items]:-}" || ${#cargs[@]} -eq 0 ]] || cargs+=(--items "${CLI_OPT[items]}")
  if (( ${#cargs[@]} )) && [[ -z "${CLI_OPT[items]:-}" ]]; then
    # its commit names the items it is for (item_ids), else itself
    a=$(jq -r '(.fields.item_ids // .item_ids // []) | if type == "array" then join(",") else tostring end' <<< "$js")
    [[ -z "$a" ]] || cargs+=(--items "$a")
  fi
  local t
  while IFS= read -r t; do [[ -z "$t" ]] || cargs+=(--trailer "$t"); done <<< "${CLI_OPT[trailer]:-}"
  [[ -z "${CLI_OPT[if]:-}" ]] || cargs+=(--if "${CLI_OPT[if]}")
  if [[ "$rtype" != document ]]; then
    # a record type's: the store engine's writer
    if anfs_json_on; then
      _itm_dsm record update "$ref" "$@" "${IM_SARGS[@]}" "${cargs[@]}" --json </dev/null
      return
    fi
    _itm_dsm record update "$ref" "$@" "${IM_SARGS[@]}" "${cargs[@]}" </dev/null >/dev/null || return
  else
    _itm_document_write "$path" "$id" "$msg${note:+: $note}" "$@" || return
  fi
  anfs_json_on && { anfs_result id "$id" path "$IM_SRC/$path" commit "${W_COMMIT:-}"; return 0; }
  anfs_info "$id: $msg"
  [[ -z "${W_COMMIT:-}" ]] || anfs_info "committed $W_COMMIT"
}

# A plain document's front matter keys set (<field>=<value>, the value as YAML; empty or -: taken
# out) in <rel> of the store, its body kept, then one commit of it (dsm record commit: its
# Dsm-Item: trailers --items', else its item_ids'); --if <blob> refused (75) when it is no longer
# that blob; W_COMMIT the commit
_itm_document_write() {
  local rel="$1" id="$2" subject="$3" a f v tmp blob
  shift 3
  W_COMMIT=""
  [[ -f "$IM_SRC/$rel" ]] || anfs_fail 66 "$rel: no such document in $(anfs_display "$IM_SRC")"
  if [[ -n "${CLI_OPT[if]:-}" ]]; then
    blob=$(git -C "$IM_SRC" hash-object -- "$rel" 2>/dev/null) || blob=""
    [[ "$blob" == "${CLI_OPT[if]}" ]] ||
      anfs_fail_next 75 "dsm document show $rel" "$id changed since it was read (--if ${CLI_OPT[if]}; it is at ${blob:-none}): read it again"
  fi
  tmp=$(mktemp "${TMPDIR:-/tmp}/dsm-document.XXXXXX") || anfs_fail 1 "no temporary file"
  cp -- "$IM_SRC/$rel" "$tmp"
  for a in "$@"; do
    f="${a%%=*}" v="${a#*=}"
    if [[ -z "$v" || "$v" == - ]]; then
      F="$f" yq -i --front-matter=process 'del(.[strenv(F)])' "$tmp" || { rm -f -- "$tmp"; anfs_fail 1 "$rel: its front matter could not be written"; }
    else
      F="$f" V="$v" yq -i --front-matter=process '.[strenv(F)] = (strenv(V) | from_yaml)' "$tmp" || { rm -f -- "$tmp"; anfs_fail 1 "$rel: its front matter could not be written"; }
    fi
  done
  mv -f -- "$tmp" "$IM_SRC/$rel"
  [[ "${CLI_OPT[no-commit]:-false}" != true ]] || return 0
  local -a ca=(-m "${CLI_OPT[message]:-$id: $subject}")
  local items="${CLI_OPT[items]:-}" t out
  [[ -n "$items" ]] || items=$(yq --front-matter=extract '(.item_ids // []) | join(",")' "$IM_SRC/$rel" 2>/dev/null) || items=""
  [[ -z "$items" ]] || ca+=(--items "$items")
  while IFS= read -r t; do [[ -z "$t" ]] || ca+=(--trailer "$t"); done <<< "${CLI_OPT[trailer]:-}"
  out=$(_itm_dsm record commit "$rel" --source "$IM_SRC" "${ca[@]}" --json </dev/null) || return
  W_COMMIT=$(jq -r '.commit // .result.commit // empty' <<< "$out" 2>/dev/null | tail -1)
}
