#!/usr/bin/env bash
# anfs: layered settings and policies, merged, each value with the layer it comes from
#
# Where documents, settings or policies cascade (a tool's default, an organisation's file, this
# machine's, a space's space.yml), the merged view is made and shown one way: this library. A
# caller names its layers, lowest first, and any rule a key needs; the library merges them and
# keeps, for every value, the layer that stated it. Shown as YAML in the files' shape, each value
# with a comment naming its layer (`priority: 3  # machine`), or as JSON: the values, and the
# provenance beside them.
#
#   anfs_layers_reset
#   anfs_layers_add <name> [--file F | --json J | --pairs ARRAY] [--label L] [--at PATH]
#                   [--default | --override]
#       a layer, above those added before. --file: a YAML (or JSON) file, one document; a missing
#       one states nothing. --json: the layer as JSON text (a value the caller read itself); with
#       --file too, the JSON is the layer and the file is where it was read (in --json's layers).
#       --pairs: a flat map the caller holds, read with no yq: ARRAY names an indexed array of
#       key, JSON scalar, key, JSON scalar... (a key has no \x1f; a value is no map or list).
#       --label: what the YAML comment says (default the name: `# org`, `# space.yml`). --at:
#       the layer's document sits at PATH in the merged one (an organisation's organization.yml at
#       .organizations.acme). --default: its values are defaults (a tool's, the machine's), which
#       bind no layer above: one may loosen a policy they state. --override: the person's escape
#       (the machine's overrides): it may loosen a policy
#   anfs_layers_rule <pattern> <rule> [<value>...]
#       how the value at a path merges: merge (a map's keys, each by its own rule: the default for
#       a map), override (the highest layer's value: the default for a scalar and a list),
#       replace (a map, taken whole from the highest layer that has it), union (a list: every
#       layer's items, each once, in the order first stated), refuse (a layer may not change a
#       value a lower one stated; a refused map refuses every value under it) or tighten (a
#       policy's scalar, its values given loosest first, anfs-r43pk: a layer may state the same
#       value or a stricter one, never a looser one than a lower layer's, unless that layer is a
#       --default one or this one an --override one; a looser one is not applied, the stricter
#       stands, and the try is kept in ANFS_LAYERS_LOOSE; a value not among them is not compared).
#       A pattern is a path whose segments may be *: one key or index (.organizations.*.sources)
#   anfs_layers_policies [<prefix>]
#       a tighten rule for each policy in lib/anfs/policies (the one place a space.yml's policies
#       are written) whose path is under <prefix> (a cascade mounted there: .agents.hooks), the
#       prefix taken off; none: every one. anfs_policies_read: the file's lines, into
#       ANFS_POLICIES (<path> US <values> US <by>)
#   anfs_layers_merge
#       merges the layers added, reading them with one yq for every --json layer and one for every
#       --file layer (none for --pairs), whatever their number. 0; 1 when a layer could not be
#       read or a refuse rule was broken (ANFS_LAYERS_ERR says what; the values merged so far are
#       kept). A policy's loosening is no failure: ANFS_LAYERS_LOOSE, an entry each, <path> US
#       <the layer> US <its value> US <the value that stands> US <that value's layer> (values as
#       JSON, layers by name). A caller makes a policy's every shape its one path (agm: a
#       before-edit: off is {guard: {level: off}}), so no value above it clears it
#   anfs_layers_set <path> <json> [<layer>]
#       a value and its layer, for a caller that merged the value itself (anfs organization show:
#       sources.sh's view); layer -: in the values only (--json), not in the YAML (a fact for
#       programs: an organisation's refusal)
#   anfs_layers_imply <path> <json> [<label>]
#       a value no layer states, when none does (at or under the path): its comment is the label,
#       default implied. A tool's built-in default is better a layer of its own (default, or
#       "wsm's default"): the lowest, so every layer above can change it
#   anfs_layers_note <path> <text>
#       a comment on a key, not a layer (an organisation refused: `acme:  # refused: ...`)
#   anfs_layers_get <path>
#       the merged value at the path, as JSON, into REPLY, and its layer's name into
#       ANFS_LAYERS_FROM (a map's: its values' layer when they share one, else ""); 1 when none
#   anfs_layers_key <key>
#       the path segment of one key, into REPLY: .name, or ["a key.with dots"]
#   anfs_layers_values    print the merged values, compact JSON
#   anfs_layers_yaml      print them as YAML, a `  # <label>` comment after each value
#   anfs_layers_json      print {"values": ..., "provenance": {<path>: <layer name>},
#                         "layers": [{"name", "label", "file"}]}: --json of a merged view
#
# Paths are yq's: .organizations.acme.priority, .coordinator.wake[0], .a["b.c"]; "" is the
# whole document. A provenance entry is kept for each value the merge sets: a scalar, a list
# (each item, under union), an empty map, a map under replace. A null states nothing (key: alone,
# ~): it neither sets nor clears a value. A value of another type than the one below it (a
# scalar over a map) replaces it whole. The merged map keeps the order its keys were first
# stated in, lowest layer first.
#
# Like everything in lib/anfs/: functions only, safe under `set -euo pipefail`, the bash floor
# (5.2), no tool's code. Needs yq. Tests: packages/core/tests/layers.bats.

_ALY_US=$'\x1f'

# The layers: name, label, file (or ""), JSON (or ""), mount path
declare -ga _ALY_L_NAME=() _ALY_L_LABEL=() _ALY_L_FILE=() _ALY_L_JSON=() _ALY_L_AT=() _ALY_L_PAIRS=()
# The rows of the --pairs layers, made when added; _ALY_L_PAIRS[i]: "<first> <count>" ("" none)
declare -ga _ALY_PROWS=()
# The rules: pattern, rule
declare -ga _ALY_R_PAT=() _ALY_R_RULE=() _ALY_R_ORDER=()
# The layers whose values are defaults (--default), and those that may loosen a policy (--override)
declare -gA _ALY_DEFAULT=() _ALY_OVERRIDE=()
# A policy's loosenings, not applied (anfs_layers_merge)
declare -ga ANFS_LAYERS_LOOSE=()
# The values set, in the order set: path, path as a JSON array, JSON value, layer name; a slot
# taken away is emptied (its path "-")
declare -ga _ALY_V_PATH=() _ALY_V_ARR=() _ALY_V_JSON=() _ALY_V_LAYER=()
declare -gA _ALY_AT=() _ALY_LABEL=() _ALY_NOTE=()
# How many values are set under each path (the whole document's not kept): _aly_clear and _aly_has
# look only when there is something to find
declare -gA _ALY_UNDER=()
ANFS_LAYERS_ERR="" ANFS_LAYERS_FROM="" _ALY_ORDER=""

anfs_layers_reset() {
  _ALY_L_NAME=() _ALY_L_LABEL=() _ALY_L_FILE=() _ALY_L_JSON=() _ALY_L_AT=() _ALY_L_PAIRS=() _ALY_PROWS=()
  _ALY_R_PAT=() _ALY_R_RULE=() _ALY_R_ORDER=() _ALY_DEFAULT=() _ALY_OVERRIDE=() ANFS_LAYERS_LOOSE=()
  _ALY_V_PATH=() _ALY_V_ARR=() _ALY_V_JSON=() _ALY_V_LAYER=()
  _ALY_AT=() _ALY_LABEL=() _ALY_NOTE=() _ALY_UNDER=()
  ANFS_LAYERS_ERR="" ANFS_LAYERS_FROM=""
}

anfs_layers_add() {
  local name="$1" file="" json="" label="" at="" _alyps0=0 _alyph=""
  shift
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file) file="$2" ;;
      --json) json="$2" ;;
      --pairs)
        # its rows made here, once: _ALY_PROWS from _alyps0, _alyph of them
        local -n _alyp="$2"
        local _k _v _i _q _seg _kind
        _alyps0=${#_ALY_PROWS[@]}
        for (( _i = 0; _i + 1 < ${#_alyp[@]}; _i += 2 )); do
          _k="${_alyp[_i]}" _v="${_alyp[_i + 1]}"
          [[ "$_k" != *"$_ALY_US"* && "$_v" != [\{\[]* && -n "$_v" ]] ||
            { ANFS_LAYERS_ERR="anfs_layers_add $name: --pairs: '$_k' is no key with a JSON scalar"; return 1; }
          if [[ -n "$_k" && "$_k" != *[!A-Za-z0-9_-]* ]]; then
            _seg=".$_k" _q="$_k"
          else
            _q="${_k//\\/\\\\}" _q="${_q//\"/\\\"}" _q="${_q//$'\t'/\\t}" _q="${_q//$'\n'/\\n}" _q="${_q//$'\r'/\\r}"
            _seg="[\"$_q\"]"
          fi
          _kind='!!str'
          [[ "$_v" != null ]] || _kind='!!null'
          _ALY_PROWS+=("$_kind$_ALY_US$_seg$_ALY_US[\"$_q\"]$_ALY_US$_v")
        done
        _alyph=$(( ${#_ALY_PROWS[@]} - _alyps0 )) ;;
      --label) label="$2" ;;
      --at) at="$2" ;;
      --default) _ALY_DEFAULT[$name]=1; shift; continue ;;
      --override) _ALY_OVERRIDE[$name]=1; shift; continue ;;
      *) ANFS_LAYERS_ERR="anfs_layers_add: '$1' is not --file, --json, --pairs, --label, --at, --default or --override"; return 1 ;;
    esac
    shift 2
  done
  _ALY_L_NAME+=("$name") _ALY_L_LABEL+=("${label:-$name}") _ALY_L_FILE+=("$file") _ALY_L_JSON+=("$json")
  _ALY_L_PAIRS+=("${_alyph:+$_alyps0 $_alyph}")
  _ALY_L_AT+=("$at")
  _ALY_LABEL[$name]="${label:-$name}"
}

anfs_layers_rule() {
  case "$2" in
    merge|override|replace|union|refuse) ;;
    tighten) [[ $# -ge 4 ]] || { ANFS_LAYERS_ERR="anfs_layers_rule $1 tighten: its values, loosest first (two at least)"; return 1; } ;;
    *) ANFS_LAYERS_ERR="anfs_layers_rule: '$2' is not merge, override, replace, union, refuse or tighten"; return 1 ;;
  esac
  _ALY_R_PAT+=("$1") _ALY_R_RULE+=("$2") _ALY_R_ORDER+=("${*:3}")
}

# lib/anfs/policies (beside this file), read once: ANFS_POLICIES, "<path> US <values> US <by>"
declare -ga ANFS_POLICIES=()
_ALY_POL_READ=false
anfs_policies_read() {
  local f="${BASH_SOURCE[0]%/*}/policies" line
  local -a w=()
  $_ALY_POL_READ && return 0
  _ALY_POL_READ=true ANFS_POLICIES=()
  [[ -f "$f" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    read -ra w <<< "$line"
    # <path> <values...> <by>: the path, two values at least, and who applies it
    (( ${#w[@]} >= 4 )) || continue
    ANFS_POLICIES+=("${w[0]}$_ALY_US${w[*]:1:${#w[@]}-2}$_ALY_US${w[-1]}")
  done < "$f"
}

anfs_layers_policies() {
  local pre="${1:-}" e p v
  anfs_policies_read
  for e in ${ANFS_POLICIES[@]+"${ANFS_POLICIES[@]}"}; do
    p="${e%%"$_ALY_US"*}" v="${e#*"$_ALY_US"}" v="${v%%"$_ALY_US"*}"
    if [[ -n "$pre" ]]; then
      [[ "$p" == "$pre."* || "$p" == "$pre["* ]] || continue
      p="${p:${#pre}}"
    fi
    # shellcheck disable=SC2086 # the values, a word each
    anfs_layers_rule "$p" tighten $v || return 1
  done
}

# The rank of scalar <json> among <values> (loosest first, space-separated) into REPLY; 1 when it
# is none of them
_aly_rank() {
  local v="$1" w i=0
  [[ "$v" != \"*\" ]] || v="${v:1:${#v}-2}"
  for w in $2; do
    [[ "$w" == "$v" ]] && { REPLY=$i; return 0; }
    i=$((i + 1))
  done
  return 1
}

anfs_layers_key() {
  if [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]]; then REPLY=".$1"; return 0; fi
  local k="$1"
  k="${k//\\/\\\\}" k="${k//\"/\\\"}" k="${k//$'\t'/\\t}" k="${k//$'\n'/\\n}"
  REPLY="[\"$k\"]"
}

anfs_layers_note() { _ALY_NOTE[$1]="$2"; }

# <path> as a JSON array of its segments, into REPLY; 1 when it is not a path
_aly_arr() {
  local p="$1" out="" seg
  while [[ -n "$p" ]]; do
    if [[ "$p" =~ ^\.([A-Za-z0-9_-]+) ]]; then
      seg="\"${BASH_REMATCH[1]}\""
    elif [[ "$p" =~ ^\[([0-9]+)\] ]]; then
      seg="${BASH_REMATCH[1]}"
    elif [[ "$p" =~ ^\[(\"([^\"\\]|\\.)*\")\] ]]; then
      seg="${BASH_REMATCH[1]}"
    else
      return 1
    fi
    p="${p:${#BASH_REMATCH[0]}}"
    out+="${out:+,}$seg"
  done
  REPLY="[$out]"
}

# The rule for the value at <path>, into REPLY: a rule whose pattern matches it, the last
# declared winning; else refuse when a refused map holds it; else "" (the default for its kind)
_aly_rule() {
  local p="$1" i a rule=""
  _ALY_ORDER=""
  for i in "${!_ALY_R_PAT[@]}"; do
    _aly_match "${_ALY_R_PAT[$i]}" "$p" || continue
    rule="${_ALY_R_RULE[$i]}" _ALY_ORDER="${_ALY_R_ORDER[$i]}"
  done
  REPLY="$rule"
  [[ -z "$rule" ]] || return 0
  for i in "${!_ALY_R_PAT[@]}"; do
    [[ "${_ALY_R_RULE[$i]}" == refuse ]] || continue
    a="$p"
    while _aly_parent "$a"; do
      a="$REPLY"
      if _aly_match "${_ALY_R_PAT[$i]}" "$a"; then REPLY=refuse; return 0; fi
    done
  done
  REPLY=""
}

# Pattern <pat> (segments of which may be * or [*]) matches path <p>
_aly_match() {
  local pat="$1" p="$2" seg
  while [[ -n "$pat" && -n "$p" ]]; do
    _aly_head "$p" || return 1
    seg="$REPLY" p="${p:${#seg}}"
    if [[ "$pat" == .\** || "$pat" == '[*]'* ]]; then
      if [[ "$pat" == .\** ]]; then pat="${pat:2}"; else pat="${pat:3}"; fi
      continue
    fi
    [[ "$pat" == "$seg"* ]] || return 1
    pat="${pat:${#seg}}"
  done
  [[ -z "$pat" && -z "$p" ]]
}

# The first segment of path <p>, as written, into REPLY
_aly_head() {
  if [[ "$1" =~ ^(\.[A-Za-z0-9_-]+|\[[0-9]+\]|\[\"([^\"\\]|\\.)*\"\]) ]]; then REPLY="${BASH_REMATCH[1]}"; return 0; fi
  return 1
}

# The parent of path <p>, into REPLY; 1 for the whole document
_aly_parent() {
  local p="$1" last=""
  [[ -n "$p" ]] || return 1
  # keys only, none quoted: the last .key off (no regex walk)
  if [[ "$p" != *[\[\]\"]* ]]; then REPLY="${p%.*}"; return 0; fi
  local rest="$p"
  while _aly_head "$rest"; do last="$REPLY" rest="${rest:${#REPLY}}"; done
  REPLY="${p:0:${#p}-${#last}}"
}

# <a> is <b>, or under it
_aly_under() { [[ "$1" == "$2" || "$1" == "$2."* || "$1" == "$2["* || -z "$2" ]]; }

# Take away every value at or under <path>, and any at a path above it (a scalar where a map is, into REPLY the first slot emptied ("" none): the value put there keeps the key's place
_aly_clear() {
  local p="$1" i q first="" a hit=false
  REPLY=""
  if [[ -z "$p" ]]; then
    [[ ${#_ALY_AT[@]} -eq 0 ]] || hit=true
  elif [[ -n "${_ALY_AT[$p]+x}" ]] || (( ${_ALY_UNDER[$p]:-0} > 0 )); then
    hit=true
  elif [[ "$p" != *[\[\]\"]* ]]; then
    # keys only: the paths above by expansion
    a="${p%.*}"
    while [[ -n "$a" ]]; do
      [[ -z "${_ALY_AT[$a]+x}" ]] || { hit=true; break; }
      a="${a%.*}"
    done
  else
    a="$p"
    while _aly_parent "$a" && [[ -n "$REPLY" ]]; do
      a="$REPLY"
      [[ -z "${_ALY_AT[$a]+x}" ]] || { hit=true; break; }
    done
  fi
  $hit || { REPLY=""; return 0; }
  for i in "${!_ALY_V_PATH[@]}"; do
    q="${_ALY_V_PATH[$i]}"
    [[ "$q" != - ]] || continue
    if _aly_under "$q" "$p" || { [[ "$q" != "$p" ]] && _aly_under "$p" "$q"; }; then
      unset "_ALY_AT[$q]"
      _aly_count "$q" -1
      _ALY_V_PATH[i]=- _ALY_V_ARR[i]="" _ALY_V_JSON[i]="" _ALY_V_LAYER[i]=""
      first="${first:-$i}"
    fi
  done
  REPLY="$first"
}

# Set the value at <path> (<arr> its segments) to <json>, from layer <name>
_aly_put() {
  local p="$1" arr="$2" json="$3" layer="$4" i
  if [[ -n "${_ALY_AT[$p]+x}" ]]; then
    i="${_ALY_AT[$p]}"
    _ALY_V_JSON[i]="$json" _ALY_V_LAYER[i]="$layer"
    return 0
  fi
  _aly_clear "$p"
  if [[ -n "$REPLY" ]]; then
    i="$REPLY"
    _ALY_V_PATH[i]="$p" _ALY_V_ARR[i]="$arr" _ALY_V_JSON[i]="$json" _ALY_V_LAYER[i]="$layer"
  else
    i=${#_ALY_V_PATH[@]}
    _ALY_V_PATH+=("$p") _ALY_V_ARR+=("$arr") _ALY_V_JSON+=("$json") _ALY_V_LAYER+=("$layer")
  fi
  _ALY_AT[$p]=$i
  _aly_count "$p" 1
}

# Add <delta> to the count under each path above <path> (the whole document's not kept)
_aly_count() {
  local a="$1"
  if [[ "$a" != *[\[\]\"]* ]]; then
    a="${a%.*}"
    while [[ -n "$a" ]]; do _ALY_UNDER[$a]=$(( ${_ALY_UNDER[$a]:-0} + $2 )) a="${a%.*}"; done
    return 0
  fi
  while _aly_parent "$a" && [[ -n "$REPLY" ]]; do
    a="$REPLY"
    _ALY_UNDER[$a]=$(( ${_ALY_UNDER[$a]:-0} + $2 ))
  done
}

# A value is set at <path> or under it
_aly_has() {
  local p="$1"
  if [[ -z "$p" ]]; then [[ ${#_ALY_AT[@]} -gt 0 ]]; return; fi
  [[ -z "${_ALY_AT[$p]+x}" ]] || return 0
  (( ${_ALY_UNDER[$p]:-0} > 0 ))
}

anfs_layers_set() {
  _aly_arr "$1" || { ANFS_LAYERS_ERR="anfs_layers_set: '$1' is not a path"; return 1; }
  _aly_put "$1" "$REPLY" "$2" "${3:--}"
}

anfs_layers_imply() {
  _aly_has "$1" && return 0
  _aly_arr "$1" || { ANFS_LAYERS_ERR="anfs_layers_imply: '$1' is not a path"; return 1; }
  local label="${3:-implied}"
  [[ -n "${_ALY_LABEL[$label]+x}" ]] || _ALY_LABEL[$label]="$label"
  _aly_put "$1" "$REPLY" "$2" "$label"
}

# Every node of layer <i>'s document, in document order: kind, path, path as JSON, value as JSON,
# one row each (unit-separated), into the array _ALY_ROWS; 1 when it cannot be read
_aly_rows() {
  local i="$1" f="${_ALY_L_FILE[$1]}" j="${_ALY_L_JSON[$1]}" out
  local expr='.. | [tag, (path | map(select(tag == "!!int") |= "[" + tostring + "]" | select(tag == "!!str" and test("^\[") | not) |= (select(test("^[A-Za-z0-9_-]+$")) | "." + .) // ("[" + (. | @json) + "]")) | join("")), (path | @json), (. | @json)] | join(strenv(ALY_US))'
  _ALY_ROWS=()
  if [[ -n "$j" ]]; then
    out=$(ALY_US="$_ALY_US" yq -p json -o json -I0 -r "$expr" <<< "$j" 2>/dev/null) || { ANFS_LAYERS_ERR="${_ALY_L_NAME[$i]}: its JSON cannot be read"; return 1; }
  elif [[ -n "$f" ]]; then
    [[ -f "$f" ]] || return 0
    out=$(ALY_US="$_ALY_US" yq -o json -I0 -r "$expr" "$f" 2>/dev/null) || { ANFS_LAYERS_ERR="${_ALY_L_NAME[$i]}: $f cannot be read as YAML"; return 1; }
  else
    return 0
  fi
  [[ -z "$out" ]] || mapfile -t _ALY_ROWS <<< "$out"
}

# Every layer's rows at once, into _ALY_LROWS[<layer index>] (its rows, one a line; none: unset):
# one yq for the layers given as JSON (one stream, a document each: documentIndex), one for those
# read from files (fileIndex). 1 when either call fails: _aly_rows, a layer at a time, then says
# which layer cannot be read
_aly_rows_all() {
  local i j f out idx row stream="" expr
  local -a jl=() fl=() files=()
  _ALY_LROWS=()
  for i in "${!_ALY_L_NAME[@]}"; do
    j="${_ALY_L_JSON[$i]}" f="${_ALY_L_FILE[$i]}"
    [[ -z "${_ALY_L_PAIRS[$i]}" ]] || continue
    if [[ -n "$j" ]]; then jl+=("$i") stream+="$j"$'\n'
    elif [[ -n "$f" && -f "$f" ]]; then fl+=("$i") files+=("$f")
    fi
  done
  expr='.. | [INDEX, tag, (path | map(select(tag == "!!int") |= "[" + tostring + "]" | select(tag == "!!str" and test("^\[") | not) |= (select(test("^[A-Za-z0-9_-]+$")) | "." + .) // ("[" + (. | @json) + "]")) | join("")), (path | @json), (. | @json)] | join(strenv(ALY_US))'
  if (( ${#jl[@]} )); then
    out=$(ALY_US="$_ALY_US" yq -p json -o json -I0 -r "${expr/INDEX/(documentIndex | tostring)}" <<< "$stream" 2>/dev/null) || return 1
    _aly_rows_split jl "$out" || return 1
  fi
  if (( ${#fl[@]} )); then
    out=$(ALY_US="$_ALY_US" yq -o json -I0 -r "${expr/INDEX/(fileIndex | tostring)}" "${files[@]}" 2>/dev/null) || return 1
    _aly_rows_split fl "$out" || return 1
  fi
}

# The rows of one yq call (each led by its document's or file's index in <map>, the name of an
# array of layer indexes) into _ALY_LROWS
_aly_rows_split() {
  local -n _m="$1"
  local row idx i
  [[ -n "$2" ]] || return 0
  while IFS= read -r row; do
    idx="${row%%"$_ALY_US"*}"
    [[ "$idx" =~ ^[0-9]+$ && -n "${_m[$idx]:-}" ]] || return 1
    i="${_m[$idx]}"
    _ALY_LROWS[$i]+="${row#*"$_ALY_US"}"$'\n'
  done <<< "$2"
}

anfs_layers_merge() {
  local i r kind p arr json at atarr skip name rule bad=false n q k batched=true
  local -a _ALY_ROWS=()
  local -A _ALY_LROWS=()
  ANFS_LAYERS_ERR=""
  _aly_rows_all || batched=false
  for i in "${!_ALY_L_NAME[@]}"; do
    name="${_ALY_L_NAME[$i]}" at="${_ALY_L_AT[$i]}"
    if [[ -n "${_ALY_L_PAIRS[$i]}" ]]; then
      _ALY_ROWS=("${_ALY_PROWS[@]:${_ALY_L_PAIRS[$i]% *}:${_ALY_L_PAIRS[$i]#* }}")
    elif $batched; then
      _ALY_ROWS=()
      [[ -z "${_ALY_LROWS[$i]:-}" ]] || mapfile -t _ALY_ROWS <<< "${_ALY_LROWS[$i]%$'\n'}"
    else
      _aly_rows "$i" || { bad=true; continue; }
    fi
    atarr="[]"
    if [[ -n "$at" ]]; then _aly_arr "$at" || { ANFS_LAYERS_ERR="$name: --at '$at' is not a path"; bad=true; continue; }; atarr="$REPLY"; fi
    skip=""
    for r in ${_ALY_ROWS[@]+"${!_ALY_ROWS[@]}"}; do
      # split by expansion, not read <<<: no here-document a row
      json="${_ALY_ROWS[$r]}"
      kind="${json%%"$_ALY_US"*}" json="${json#*"$_ALY_US"}"
      p="${json%%"$_ALY_US"*}" json="${json#*"$_ALY_US"}"
      arr="${json%%"$_ALY_US"*}" json="${json#*"$_ALY_US"}"
      [[ -z "$skip" ]] || ! _aly_under "$p" "$skip" || continue
      skip=""
      # mounted: the path inside the merged document
      p="$at$p"
      if [[ "$atarr" != "[]" ]]; then
        if [[ "$arr" == "[]" ]]; then arr="$atarr"; else arr="${atarr%]},${arr#[}"; fi
      fi
      [[ -n "$p" || "$kind" == '!!map' ]] || { ANFS_LAYERS_ERR="$name: not a map"; bad=true; break; }
      [[ "$kind" != '!!null' ]] || continue
      rule=""
      if (( ${#_ALY_R_PAT[@]} )); then _aly_rule "$p"; rule="$REPLY"; fi
      if [[ "$rule" == refuse ]] && [[ "$kind" != '!!map' || "$json" == "{}" ]] && _aly_has "$p"; then
        q="${_ALY_AT[$p]:-}"
        if [[ -z "$q" || "${_ALY_V_JSON[$q]}" != "$json" ]]; then
          k="a lower layer"
          [[ -z "$q" ]] || k="${_ALY_V_LAYER[$q]}"
          [[ "$k" == "a lower layer" ]] || k="${_ALY_LABEL[$k]:-$k}"
          ANFS_LAYERS_ERR="${_ALY_L_LABEL[$i]} may not change $p: $k states it"
          bad=true
        fi
        [[ "$kind" == '!!map' || "$kind" == '!!seq' ]] && skip="$p"
        continue
      fi
      case "$kind" in
        '!!map')
          if [[ "$rule" == replace ]]; then
            # in the place of what it replaces (_aly_put clears what was under it)
            [[ -z "$p" ]] || _aly_put "$p" "$arr" "$json" "$name"
            skip="$p"
          elif [[ "$json" == "{}" ]]; then
            [[ -z "$p" ]] || _aly_has "$p" || _aly_put "$p" "$arr" "$json" "$name"
          fi
          # a map over a value of another type: its first value put takes the value's place
          ;;
        '!!seq')
          skip="$p"
          if [[ "$rule" == union && "$json" != "[]" ]]; then
            [[ -z "${_ALY_AT[$p]+x}" ]] || _aly_clear "$p"
            _aly_union "$p" "$arr" "$json" "$name"
          else
            _aly_put "$p" "$arr" "$json" "$name"
          fi
          ;;
        *)
          # a policy: a value looser than a binding layer's is not applied (anfs-r43pk)
          if [[ "$rule" == tighten && -z "${_ALY_OVERRIDE[$name]:-}" && -n "${_ALY_AT[$p]+x}" ]]; then
            q="${_ALY_AT[$p]}"
            if [[ -z "${_ALY_DEFAULT[${_ALY_V_LAYER[$q]}]:-}" ]] && _aly_rank "$json" "$_ALY_ORDER"; then
              n="$REPLY"
              if _aly_rank "${_ALY_V_JSON[$q]}" "$_ALY_ORDER" && (( n < REPLY )); then
                ANFS_LAYERS_LOOSE+=("$p$_ALY_US$name$_ALY_US$json$_ALY_US${_ALY_V_JSON[$q]}$_ALY_US${_ALY_V_LAYER[$q]}")
                continue
              fi
            fi
          fi
          _aly_put "$p" "$arr" "$json" "$name" ;;
      esac
    done
  done
  ! $bad
}

# Under union: list <json> at <path> (<arr>) adds each item no lower layer stated, at the end
_aly_union() {
  local p="$1" arr="$2" json="$3" name="$4" q n=0 out it
  local -A have=()
  for q in "${!_ALY_V_PATH[@]}"; do
    [[ "${_ALY_V_PATH[$q]}" == "$p["* ]] || continue
    [[ "${_ALY_V_PATH[$q]:${#p}}" =~ ^\[[0-9]+\]$ ]] || continue
    have[${_ALY_V_JSON[$q]}]=1 n=$((n + 1))
  done
  out=$(yq -p json -o json -I0 '.[] | @json' -r <<< "$json" 2>/dev/null) || return 0
  while IFS= read -r it; do
    [[ -n "$it" && -z "${have[$it]:-}" ]] || continue
    have[$it]=1
    _aly_put "$p[$n]" "${arr%]},$n]" "$it" "$name"
    n=$((n + 1))
  done <<< "$out"
}

# The values set, as the JSON yq's reduce takes: [{"p": [...], "v": ...}, ...]
_aly_pairs() {
  local i out=""
  for i in "${!_ALY_V_PATH[@]}"; do
    [[ "${_ALY_V_PATH[$i]}" != - ]] || continue
    out+="${out:+,}{\"p\":${_ALY_V_ARR[$i]},\"v\":${_ALY_V_JSON[$i]}}"
  done
  REPLY="[$out]"
}

anfs_layers_values() {
  _aly_pairs
  if [[ "$REPLY" == "[]" ]]; then echo '{}'; return 0; fi
  if [[ "$REPLY" == "$_ALY_VALUES_IN" ]]; then printf '%s\n' "$_ALY_VALUES_OUT"; return 0; fi
  local in="$REPLY" out
  out=$(yq -p json -o json -I0 "$_ALY_REDUCE" <<< "$in") || return
  # the values of these very pairs, kept: a yaml and a json of one merge reduce once (in a
  # subshell each, as $(anfs_layers_yaml) runs, when the caller has read them first)
  _ALY_VALUES_IN="$in" _ALY_VALUES_OUT="$out"
  printf '%s\n' "$out"
}
_ALY_REDUCE='.[] as $l ireduce ({}; setpath($l.p; $l.v))'
_ALY_VALUES_IN="" _ALY_VALUES_OUT=""

anfs_layers_get() {
  local p="$1" i lay="" one=true
  ANFS_LAYERS_FROM=""
  if [[ -n "${_ALY_AT[$p]+x}" ]]; then
    i="${_ALY_AT[$p]}"
    REPLY="${_ALY_V_JSON[$i]}" ANFS_LAYERS_FROM="${_ALY_V_LAYER[$i]}"
    return 0
  fi
  _aly_has "$p" || return 1
  for i in "${!_ALY_V_PATH[@]}"; do
    [[ "${_ALY_V_PATH[$i]}" != - ]] && _aly_under "${_ALY_V_PATH[$i]}" "$p" || continue
    if [[ -z "$lay" ]]; then lay="${_ALY_V_LAYER[$i]}"; elif [[ "$lay" != "${_ALY_V_LAYER[$i]}" ]]; then one=false; fi
  done
  ! $one || ANFS_LAYERS_FROM="$lay"
  # a path _aly_arr reads is a yq expression of paths only
  _aly_arr "$p" || return 1
  REPLY=$(anfs_layers_values | yq -p json -o json -I0 "$p")
}

anfs_layers_json() {
  local i prov="" ls="" v
  for i in "${!_ALY_V_PATH[@]}"; do
    [[ "${_ALY_V_PATH[$i]}" != - && "${_ALY_V_LAYER[$i]}" != - ]] || continue
    _aly_json_q "${_ALY_V_PATH[$i]}"; prov+="${prov:+,}$REPLY:"
    _aly_json_q "${_ALY_V_LAYER[$i]}"; prov+="$REPLY"
  done
  for i in "${!_ALY_L_NAME[@]}"; do
    _aly_json_q "${_ALY_L_NAME[$i]}"; ls+="${ls:+,}{\"name\":$REPLY"
    _aly_json_q "${_ALY_L_LABEL[$i]}"; ls+=",\"label\":$REPLY,\"file\":"
    if [[ -n "${_ALY_L_FILE[$i]}" ]]; then _aly_json_q "${_ALY_L_FILE[$i]}"; ls+="$REPLY}"; else ls+="null}"; fi
  done
  v=$(anfs_layers_values)
  printf '{"values":%s,"provenance":{%s},"layers":[%s]}\n' "$v" "$prov" "$ls"
}

# A JSON string for <text>, quotes included, into REPLY (no subshell)
_aly_json_q() {
  local s="$1"
  s="${s//\\/\\\\}" s="${s//\"/\\\"}" s="${s//$'\t'/\\t}" s="${s//$'\n'/\\n}" s="${s//$'\r'/\\r}"
  REPLY="\"$s\""
}

# A YAML scalar from its JSON <json>, into REPLY: a string plain when it reads back as that string,
# else double-quoted (JSON's escapes are YAML's)
_aly_scalar() {
  local j="$1" s
  REPLY="$j"
  [[ "$j" == \"* ]] || return 0
  s="${j:1:${#j}-2}"
  [[ "$s" != *\\* ]] || return 0
  if [[ "$s" =~ ^[A-Za-z0-9~/._@+][A-Za-z0-9~/._@:+=%-]*$ && "$s" != *: ]] &&
    ! [[ "${s,,}" =~ ^(true|false|null|yes|no|on|off|~)$ || "$s" =~ ^[-+]?[0-9._]+([eE][-+]?[0-9]+)?$ || "$s" =~ ^0[xo] ]]; then
    REPLY="$s"
  fi
}

anfs_layers_yaml() {
  local v out row kind p json key parent ind c lab note hide=""
  local -A IND=() KIND=() DASH=()
  local expr='.. | [tag, (path | map(select(tag == "!!int") |= "[" + tostring + "]" | select(tag == "!!str" and test("^\[") | not) |= (select(test("^[A-Za-z0-9_-]+$")) | "." + .) // ("[" + (. | @json) + "]")) | join("")), ((path | select(length > 0) | .[-1] | @json) // ""), ((. | select((tag != "!!map" and tag != "!!seq") or length == 0) | @json) // "")] | join(strenv(ALY_US))'
  v=$(anfs_layers_values)
  out=$(ALY_US="$_ALY_US" yq -p json -o json -I0 -r "$expr" <<< "$v") || return 1
  IND[@]="" KIND[@]=map
  while IFS="$_ALY_US" read -r kind p key json; do
    [[ -n "$p" ]] || continue
    # a value of layer -: the values' only (JSON), with whatever is under it
    if [[ -n "$hide" ]] && _aly_under "$p" "$hide"; then continue; fi
    hide=""
    if [[ -n "${_ALY_AT[$p]+x}" && "${_ALY_V_LAYER[${_ALY_AT[$p]}]}" == - ]]; then hide="$p"; continue; fi
    _aly_parent "$p"; parent="$REPLY"
    ind="${IND[@$parent]}"
    case "$kind" in '!!map') KIND[@$p]=map ;; '!!seq') KIND[@$p]=seq ;; *) KIND[@$p]=scalar ;; esac
    # the line's start: a map's key, or a list's item (its first key on the dash's line)
    if [[ "${KIND[@$parent]}" == seq ]]; then
      c="$ind- "
      IND[@$p]="$ind  " DASH[@$p]=1
    else
      _aly_scalar "$key"; key="$REPLY"
      if [[ -n "${DASH[@$parent]:-}" ]]; then c="${ind:0:${#ind}-2}- $key:"; unset "DASH[@$parent]"; else c="$ind$key:"; fi
      IND[@$p]="$ind  "
      [[ "${KIND[@$p]}" != scalar && -z "$json" ]] || c+=" "
    fi
    if [[ -n "$json" ]]; then
      _aly_scalar "$json"; c+="$REPLY"
    fi
    # a map item's keys go on its dash's line: nothing to print for the item itself
    if [[ "${KIND[@$parent]}" == seq && "${KIND[@$p]}" != scalar && -z "$json" ]]; then
      [[ "${KIND[@$p]}" == map ]] && continue
    fi
    lab="" note="${_ALY_NOTE[$p]:-}"
    if [[ -n "${_ALY_AT[$p]+x}" ]]; then
      lab="${_ALY_V_LAYER[${_ALY_AT[$p]}]}"
      lab="${_ALY_LABEL[$lab]:-$lab}"
    fi
    [[ -z "$lab" ]] || c+="  # $lab"
    [[ -z "$note" ]] || c+="  # $note"
    printf '%s\n' "$c"
  done <<< "$out"
}
