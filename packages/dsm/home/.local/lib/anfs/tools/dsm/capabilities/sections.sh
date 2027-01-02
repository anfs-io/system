#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's sections capability (beret, 1z8u88k7lm): a record's ## sections read by heading (show's
# sections), and, when its kind changes to one whose schema gives sections (capabilities.sections.
# <kind>: a heading and a placeholder each), those it lacks added before its ## Log.

# The ## sections of an item's body, into ISECT_KEYS (in order) and SECT[key] (the text under the
# heading, trimmed): the key the heading in lowercase, words joined by _ (Test spec: test_spec);
# a heading given twice is one section, its texts joined. Fenced code is the section's text
_itm_sections() {
  local body="$1" line key="" fence=false h
  ISECT_KEYS=()
  declare -gA SECT=()
  while IFS= read -r line; do
    if [[ "$line" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then if $fence; then fence=false; else fence=true; fi; fi
    if ! $fence && [[ "$line" =~ ^##[[:space:]]+(.+)$ ]]; then
      h="${BASH_REMATCH[1],,}"
      h="${h//[^a-z0-9]/_}"
      while [[ "$h" == *__* ]]; do h="${h//__/_}"; done
      h="${h#_}" h="${h%_}"
      [[ "$h" =~ ^[a-z] ]] || h="s_$h"
      key="$h"
      if [[ -z "${SECT[$key]+x}" ]]; then ISECT_KEYS+=("$key"); SECT[$key]=""; else SECT[$key]+=$'\n\n'; fi
      continue
    fi
    [[ -n "$key" ]] || continue
    SECT[$key]+="$line"$'\n'
  done <<< "$body"
  for key in "${ISECT_KEYS[@]}"; do
    h="${SECT[$key]}"
    h="${h#"${h%%[![:space:]]*}"}" h="${h%"${h##*[![:space:]]}"}"
    SECT[$key]="$h"
  done
}

# The sections a kind's records have (Quire's sections capability: a plan's Spec, Plan, Tasks),
# those the open item (IFL) lacks, below its body and before its ## Log (a log stays last), each its
# heading and the text to write; nothing removed. W_ADDED: their headings, comma-separated
_itm_sections_add() {
  local kind="$1" j h t logat=-1
  local -a add=()
  local -A has=()
  W_ADDED=""
  _itm_schema
  dsm_schema_capable item sections "$kind" || return 0
  dsm_schema_capability_json item sections "$kind"
  for (( j = IFL_END + 1; j < ${#IFL[@]}; j++ )); do
    [[ ! "${IFL[$j]}" =~ ^##[[:space:]]+(.+[^[:space:]])[[:space:]]*$ ]] || has[${BASH_REMATCH[1]}]=1
  done
  while IFS="$US" read -r h t; do
    [[ -n "$h" && -z "${has[$h]:-}" ]] || continue
    add+=("## $h" "" "$t" "")
    W_ADDED+="${W_ADDED:+, }$h"
  done < <(jq -r --arg us "$US" '(. // [])[] | [.heading, (.text // "")] | join($us)' <<< "$REPLY")
  [[ ${#add[@]} -gt 0 ]] || return 0
  W_BODY=true
  while [[ ${#IFL[@]} -gt 0 && -z "${IFL[-1]//[[:space:]]/}" ]]; do unset 'IFL[-1]'; done
  for (( j = IFL_END + 1; j < ${#IFL[@]}; j++ )); do
    [[ ! "${IFL[$j]}" =~ ^##[[:space:]]+Log[[:space:]]*$ ]] || { logat=$j; break; }
  done
  if (( logat >= 0 )); then
    IFL=("${IFL[@]:0:$logat}" "${add[@]}" "${IFL[@]:$logat}")
  else
    IFL+=("" "${add[@]}")
    unset 'IFL[-1]'
  fi
}
