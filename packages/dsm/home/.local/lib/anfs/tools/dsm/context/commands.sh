#!/usr/bin/env bash
# dsm's context commands (beret, 1z8u88k7lm: cxm's gather, render and summary moved): dsm context
# gather, show, update and render. Sourced by dsm (_context_lib) after context/context.sh. What
# the routine routines/context runs: gather (the facts, a record when they changed), the context
# keeper's skill (the summary: show, then update), render (CONTEXT.md). The bash floor.

# The settings a gather reads (its options) into CX_DEF: {since, repos, events}
_cx_settings() {
  local since="${CLI_OPT[since]:-14d}" repos="${CLI_OPT[repos]:-}" events="${CLI_OPT[events]:-}"
  [[ "$since" =~ ^[0-9]+[mhdw]$ ]] || cli_usage_err "--since $since: a duration (14d, 2w, 48h)"
  CX_DEF=$(jq -cn --arg s "$since" --arg r "$repos" --arg e "$events" '
    {since:$s, repos:(if $r == "" then "all" else ($r | split(",") | map(select(length > 0))) end),
     events:($e | split(",") | map(select(length > 0)))}')
}

# dsm context gather: the window's facts; a record (committed in the store) when their digest
# differs from the latest record's. --json: {space, store, record, changed, digest, window} (and
# the facts with -n): what the routine's skill step is given. Every run is an event:
# context.gathered (changed true or false)
_cx_cmd_gather() {
  local dry=${CLI_OPT[dry-run]:-false} now start wf facts digest last_digest="" changed=false rel fm doc lock="" para summary
  _cx_settings
  _cx_space "${CLI_OPT[space]:-}"
  _cx_schema
  _cx_now; now=$(( REPLY - REPLY % 60 ))
  _cx_secs "$(jq -r .since <<< "$CX_DEF")"; start=$(( now - REPLY ))
  if ! $dry; then
    mkdir -p -- "$ANFS_DSM_STATE_HOME/locks"
    lock="$ANFS_DSM_STATE_HOME/locks/context-$CX_SLUG"
    anfs_lock "$lock" 50 || anfs_fail 1 "$CX_SPACE: another dsm context gather holds it (${_ANFS_LOCK_WHY:-$lock})"
  fi
  wf=$(_cx_facts "$start" "$now") || { [[ -z "$lock" ]] || anfs_unlock "$lock"; return 1; }
  facts=$(jq -c .facts <<< "$wf")
  _cx_digest "$facts"; digest="$REPLY"
  if _cx_last; then last_digest=$(jq -r '.digest // ""' <<< "$CX_LAST_FM"); fi
  [[ "$digest" == "$last_digest" ]] || changed=true
  _cx_fmt_minute "$now"; rel="${REPLY,,}-$CX_SLUG.md"
  if $dry; then
    if anfs_json_on; then
      jq -c --arg sp "$CX_SPACE" --arg st "$CX_STORE_ID" --arg d "$digest" --argjson c "$changed" --arg r "$rel" \
        '{space:$sp, store:$st, record:$r, changed:$c, digest:$d, dry_run:true} + .' <<< "$wf"
    elif $changed; then anfs_item "$CX_SPACE" "would write" "$rel"
    else anfs_item "$CX_SPACE" unchanged "${CX_LAST:-}"
    fi
    return 0
  fi
  CX_WROTE=""
  if $changed; then
    para=$(_cx_agents_para)
    summary=$(jq -cn --arg t "$para" '{by:"dsm", text:$t}')
    fm=$(_cx_record_fm "$wf" "$digest" "$summary" "$now")
    _cx_record_check "$fm" || { anfs_unlock "$lock"; anfs_fail 70 "$REPLY"; }
    doc=$(_cx_record_doc "$fm")
    _cx_store_write "$rel" "$doc" "context: $CX_SPACE, $(jq -r .generated.at <<< "$fm")" ||
      { anfs_unlock "$lock"; anfs_fail 1 "$CX_SPACE: its record not written"; }
    CX_WROTE="$REPLY"
  fi
  anfs_unlock "$lock"
  _cx_event context.gathered "$CX_SPACE" changed="$changed" record="${CX_WROTE:-$CX_LAST}" digest="$digest"
  if anfs_json_on; then
    jq -cn --arg sp "$CX_SPACE" --arg st "$CX_STORE_ID" --arg r "${CX_WROTE:-$CX_LAST}" --argjson c "$changed" \
      --arg d "$digest" --arg dir "$CX_STORE_DIR" --argjson w "$(jq -c .window <<< "$wf")" \
      '{"space":$sp, store:$st, record:(if $r == "" then null else $r end), path:(if $r == "" then null else "\($dir)/\($r)" end),
        changed:$c, digest:$d, window:$w}'
  elif $changed; then anfs_item "$CX_SPACE" written "$CX_WROTE"
  else anfs_item "$CX_SPACE" unchanged "$CX_LAST"
  fi
}

# An event at the space (core's anfs_event_log --at): <type> <subject> [key=value...]
_cx_event() {
  declare -F anfs_event_log >/dev/null || { [[ -f "$_ANFS_LIB_DIR/events.sh" ]] && source "$_ANFS_LIB_DIR/events.sh"; } || return 0
  anfs_event_log --at "$CX_DIR" "$@"
}

# dsm context show: the latest record (its facts, digest, window, summary) and CONTEXT.md's path
_cx_cmd_show() {
  _cx_space "${CLI_OPT[space]:-}"
  _cx_last || anfs_fail_next 1 "dsm context gather --space $CX_SPACE" "$CX_SPACE: no context record yet"
  if anfs_json_on; then
    jq -c --arg sp "$CX_SPACE" --arg st "$CX_STORE_ID" --arg rec "$CX_LAST" --arg dir "$CX_STORE_DIR" --arg ctx "$CX_SRCDIR/CONTEXT.md" '
      {space:$sp, store:$st, record:$rec, path:"\($dir)/\($rec)", id:(.id // null), digest:(.digest // null),
       window:(.window // null), definition:(.definition // null), summary:(.summary // null), facts:(.facts // null),
       context:$ctx}' <<< "$CX_LAST_FM"
    return 0
  fi
  anfs_field space "$CX_SPACE"
  anfs_field store "$CX_STORE_ID"
  anfs_field record "$CX_LAST"
  anfs_field digest "$(jq -r '.digest // "-"' <<< "$CX_LAST_FM")"
  anfs_field window "$(jq -r '"\(.window.from.at // "-") → \(.window.to.at // "-")"' <<< "$CX_LAST_FM")"
  anfs_field summary_by "$(jq -r '.summary.by // "-"' <<< "$CX_LAST_FM")"
  anfs_field summary "$(jq -r '.summary.text // ""' <<< "$CX_LAST_FM")"
  anfs_field context "$(anfs_display "$CX_SRCDIR/CONTEXT.md")"
  anfs_detail
}

# dsm context update --summary <file|->: the latest record's summary, {by, at, text}, the record
# rewritten and committed in the store (dsm context render writes CONTEXT.md from it)
_cx_cmd_update() {
  local src="${CLI_OPT[summary]:-}" text by now iso fm doc
  [[ -n "$src" ]] || cli_usage_err "--summary <file|->: what to change"
  _cx_space "${CLI_OPT[space]:-}"
  if [[ "$src" == - ]]; then text=$(cat)
  else [[ -f "$src" ]] || anfs_fail 1 "$src: no such file"; text=$(cat -- "$src"); fi
  text=$(printf '%s' "$text" | sed -e '/./,$!d')
  [[ -n "$text" ]] || cli_usage_err "the summary is empty"
  (( ${#text} <= 4000 )) || cli_usage_err "the summary is ${#text} characters: at most 4000 (CONTEXT.md is short)"
  _cx_last || anfs_fail_next 1 "dsm context gather --space $CX_SPACE" "$CX_SPACE: no context record yet (gather first)"
  # whose: an agent's session (events.sh's actor), else the person's
  declare -F _anfs_ev_actor >/dev/null || source "$_ANFS_LIB_DIR/events.sh"
  _anfs_ev_actor
  if [[ "$REPLY" == shell || "$REPLY" == shell:* ]]; then by="human:${USER:-person}"; else by="agent:$REPLY"; fi
  _cx_now; now="$REPLY"; _cx_iso "$now"; iso="$REPLY"
  fm=$(jq -c --arg t "$text" --arg by "$by" --arg at "$iso" '.summary = {by:$by, at:$at, text:$t}' <<< "$CX_LAST_FM")
  _cx_record_check "$fm" || anfs_fail 70 "$REPLY"
  doc=$(_cx_record_doc "$fm")
  local name="${CX_LAST##*/}"
  [[ ! "$name" =~ ^[0-9a-z]{10}-(.+)$ ]] || name="${BASH_REMATCH[1]}"
  _cx_store_write "$name" "$doc" "context: $CX_SPACE, the summary ($by)" ||
    anfs_fail 1 "$CX_SPACE: the summary not written"
  anfs_item "$CX_SPACE" updated "summary of $CX_LAST ($by)"
  anfs_next "dsm context render --space $CX_SPACE"
}

# dsm context render: CONTEXT.md beside the space's space.yml (in its source), from the latest
# record, cut to --max-lines (default 60), written only when it differs; -n prints it
_cx_cmd_render() {
  local dry=${CLI_OPT[dry-run]:-false} max="${CLI_OPT[max-lines]:-60}" text f
  [[ "$max" =~ ^[0-9]+$ ]] && (( max >= 10 && max <= 400 )) || cli_usage_err "--max-lines $max: a number from 10 to 400"
  _cx_space "${CLI_OPT[space]:-}"
  f="$CX_SRCDIR/CONTEXT.md"
  _cx_last || anfs_fail_next 1 "dsm context gather --space $CX_SPACE" "$CX_SPACE: no context record to render"
  text=$(_cx_context_md "$CX_LAST_FM" "$CX_LAST" "$max")$'\n'
  if $dry; then printf '%s' "$text"; return 0; fi
  if [[ -f "$f" && "$(cat "$f")"$'\n' == "$text" ]]; then
    anfs_item "$(anfs_display "$f")" unchanged ""
    return 0
  fi
  anfs_write_atomic "$f" "$text" || anfs_fail 1 "cannot write $(anfs_display "$f")"
  anfs_wrote "$f"
  anfs_commit_message "dsm: CONTEXT.md of $CX_SPACE"
  anfs_item "$(anfs_display "$f")" written "from $CX_LAST"
  _cx_event context.rendered "$CX_SPACE" record="$CX_LAST" file=CONTEXT.md
}
