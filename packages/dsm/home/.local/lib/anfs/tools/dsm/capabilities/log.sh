#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's log capability (beret, 1z8u88k7lm): a record's ## Log (FORMAT.md 2.5: ### <date> entries,
# newest first), a line added by a command (dsm item log create, and the workflow's moves), one
# commit with Dsm-Item: <id>.

# IFL with a line added to its ## Log (FORMAT.md 2.5: ### <date> entries, newest first): under
# today's entry when it is the newest, else a new entry; a ## Log section at the end when it has
# none
_itm_log_add() {
  local text="$1" today j k n=${#IFL[@]} fence=false log=-1
  _itm_now; printf -v today '%(%Y-%m-%d)T' "$REPLY"
  for (( j = IFL_END + 1; j < n; j++ )); do
    if [[ "${IFL[$j]}" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then if $fence; then fence=false; else fence=true; fi; continue; fi
    $fence || [[ ! "${IFL[$j]}" =~ ^##[[:space:]]+Log[[:space:]]*$ ]] || { log=$j; break; }
  done
  local -a out=()
  if (( log < 0 )); then
    out=("${IFL[@]}")
    while [[ ${#out[@]} -gt 0 && -z "${out[-1]//[[:space:]]/}" ]]; do unset 'out[-1]'; done
    out+=("" "## Log" "" "### $today" "" "$text")
  else
    k=$(( log + 1 ))
    while (( k < n )) && [[ -z "${IFL[$k]//[[:space:]]/}" ]]; do k=$(( k + 1 )); done
    if (( k < n )) && [[ "${IFL[$k]}" =~ ^###[[:space:]]+$today([[:space:]]|$) ]]; then
      k=$(( k + 1 ))
      while (( k < n )) && [[ -z "${IFL[$k]//[[:space:]]/}" ]]; do k=$(( k + 1 )); done
      out=("${IFL[@]:0:$k}" "$text" "${IFL[@]:$k}")
    else
      out=("${IFL[@]:0:$(( log + 1 ))}" "" "### $today" "" "$text" "")
      out+=("${IFL[@]:$k}")
      (( k < n )) || unset 'out[-1]'
    fi
  fi
  IFL=("${out[@]}")
  W_BODY=true
}

# wim log create <id> <text...> [--more FILE|-]: a line in the item's ## Log, under today's entry
# (made when it is not the newest), --more's text indented under it; nothing changed when the log
# has the line already (a retry). One commit, as update's
_itm_cmd_log() {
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
  _itm_write_open "$ref"
  for (( j = IFL_END + 1; j < ${#IFL[@]}; j++ )); do
    if [[ "${IFL[$j]}" == "$line" ]]; then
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
  _itm_log_add "$line"
  _itm_write_close "$W_ID: log: $text"
  _itm_write_said "logged" log "" "$text"
}
