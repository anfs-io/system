#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2153 # the globals are the item commands' (commands/item.sh: IT_*, UT_*, R_*, PG_*, IM_*)
# dsm's rollup capability (beret, 1z8u88k7lm; caddy Q12): what a schema's declarations derive of
# a store's records, never written. A record of a kind whose schema names rollup (capabilities.
# rollup.kinds) is done when every record under it is done or dropped (a record is under the first
# record its under: fields name, an inherited value included: x-anfs-inherit), its progress n/m; a
# field an x-anfs-inherit names is inherited up the chain its through field names. No kind's name
# here: the kinds and fields are the schema's (_itm_schema: IM_ROLLUP_KINDS, IM_ROLLUP_UNDER,
# IM_INHERIT).

# Item <id>'s value of <field>, one of its single ids (IT_LINKS: epic_id=..., parent_id=...), into
# REPLY ("" none)
_itm_link_of() {
  local w
  REPLY=""
  for w in ${IT_LINKS[$1]:-}; do [[ "${w%%=*}" != "$2" ]] || { REPLY="${w#*=}"; return 0; }; done
}

# What the item type's declarations derive of the loaded store's items (crag Q2, Q5), never
# written, as views.sql derives it: IM_INH[<id>] the values an item inherits (field=value words:
# each x-quire-inherit field its kind has and it has none of, from the first record up the chain
# its through field names that has one); for each record of a rollup kind (capabilities.rollup),
# RU_TOTAL[<id>] the records under it of no rollup kind (a record is under the first record its
# under: fields name, an inherited value included, and so on up) and RU_DONE[<id>] those done or
# dropped. Once a load (IM_DERIVED, _itm_reset clears it)
_itm_derive() {
  [[ -z "${IM_DERIVED:-}" ]] || return 0
  _itm_schema
  declare -gA IM_INH=() RU_TOTAL=() RU_DONE=()
  local id f via n seen
  for id in "${IT_IDS[@]}"; do
    for f in "${!IM_INHERIT[@]}"; do
      via="${IM_INHERIT[$f]}"
      _itm_link_of "$id" "$f"; [[ -z "$REPLY" ]] || continue
      [[ -z "${IM_FIELD_KINDS[$f]:-}" ]] || _itm_in "${IT_KIND[$id]}" "${IM_FIELD_KINDS[$f]}" || continue
      _itm_link_of "$id" "$via"; n="$REPLY" seen=" $id "
      while [[ -n "$n" && -n "${IT_FILE[$n]:-}" && "$seen" != *" $n "* ]]; do
        seen+="$n "
        _itm_link_of "$n" "$f"
        if [[ -n "$REPLY" ]]; then IM_INH[$id]+="${IM_INH[$id]:+ }$f=$REPLY"; break; fi
        _itm_link_of "$n" "$via"; n="$REPLY"
      done
    done
  done
  if [[ -n "$IM_ROLLUP_KINDS" ]]; then
    for id in "${IT_IDS[@]}"; do
      if _itm_in "${IT_KIND[$id]}" "$IM_ROLLUP_KINDS"; then RU_TOTAL[$id]="${RU_TOTAL[$id]:-0}" RU_DONE[$id]="${RU_DONE[$id]:-0}"; continue; fi
      n="$id" seen=" $id "
      while _itm_up_of "$n" && n="$REPLY" && [[ -n "${IT_FILE[$n]:-}" && "$seen" != *" $n "* ]]; do
        seen+="$n "
        _itm_in "${IT_KIND[$n]}" "$IM_ROLLUP_KINDS" || continue
        RU_TOTAL[$n]=$(( ${RU_TOTAL[$n]:-0} + 1 ))
        RU_DONE[$n]="${RU_DONE[$n]:-0}"
        ! _itm_in "${IT_STATE[$id]}" "$IM_CLOSED" || RU_DONE[$n]=$(( ${RU_DONE[$n]} + 1 ))
      done
    done
  fi
  IM_DERIVED=1
}

# Item <id>'s value of <field>, its own or inherited (IM_INH: _itm_derive), into REPLY
_itm_value_of() {
  local w
  _itm_link_of "$1" "$2"
  [[ -z "$REPLY" ]] || return 0
  for w in ${IM_INH[$1]:-}; do [[ "${w%%=*}" != "$2" ]] || { REPLY="${w#*=}"; return 0; }; done
}

# The record item <id> is under (the first of the rollup capability's under: fields it has a
# value of, its own or inherited), into REPLY; 1 none
_itm_up_of() {
  local f
  for f in $IM_ROLLUP_UNDER; do
    _itm_value_of "$1" "$f"
    [[ -z "$REPLY" ]] || return 0
  done
  return 1
}

# Whether item <id> is of a rollup kind whose done is derived now: an open state, records under
# it, every one done or dropped (_itm_derive's)
_itm_rollup_done() {
  local id="$1"
  [[ -n "${RU_TOTAL[$id]+x}" ]] && (( RU_TOTAL[$id] > 0 && RU_DONE[$id] == RU_TOTAL[$id] )) &&
    ! _itm_in "${IT_STATE[$id]}" "$IM_CLOSED"
}

# What the loaded store's items inherit (_itm_derive's IM_INH) as JSON, {id: {field: value}}, into
# REPLY ({} when the store is not loaded)
_itm_inherited_json() {
  local id w out=""
  REPLY="{}"
  [[ -n "${IM_LOADED:-}" ]] || return 0
  _itm_derive
  for id in "${!IM_INH[@]}"; do
    for w in ${IM_INH[$id]}; do out+="$id"$'\t'"${w%%=*}"$'\t'"${w#*=}"$'\n'; done
  done
  [[ -n "$out" ]] || return 0
  REPLY=$(jq -Rsc 'split("\n") | map(select(. != "") | split("\t")) | reduce .[] as $e ({}; .[$e[0]][$e[1]] = $e[2])' <<< "$out")
}

# The loaded store's derived values (_itm_derive), and each rollup record whose done is derived
# shown in the done state (IT_STATE: what a read shows; never written)
_itm_derive_states() {
  local id
  _itm_derive
  for id in "${!RU_TOTAL[@]}"; do
    ! _itm_rollup_done "$id" || IT_STATE[$id]="$IM_DONE_STATE"
  done
}
