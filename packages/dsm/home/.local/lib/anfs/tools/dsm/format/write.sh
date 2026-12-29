#!/usr/bin/env bash
# A record's front matter written in place: a scalar's YAML, a key set or taken out in its order
# (dsm record create and update: records.sh). Sourced by dsm for those commands only, after
# format.sh.

# The order keys are written in, for one that is added: after the last of those before it here
# that the item has, else before the front matter's end
FMT_KEY_ORDER="type id name title kind state unit_id priority blocked_by_ids needs repo_names tags created_at closed_at"

# <value> as a YAML scalar on stdout: plain when it is a plain word, else double-quoted
_fmt_yaml_scalar() {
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
_fmt_lines() {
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
_fmt_fm_set() {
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
    # after the last key before it in FMT_KEY_ORDER that the item has
    if _fmt_in "$key" "$FMT_KEY_ORDER"; then
      for k in $FMT_KEY_ORDER; do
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

