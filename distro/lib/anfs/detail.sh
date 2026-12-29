#!/usr/bin/env bash
# anfs: detail views — one thing (show, info, a one-object status) and its --json form
#
# As table.sh is for lists: a command declares its keys once (cli_cmd --detail), adds fields and
# lists, and this decides how they are printed. No tool prints a detail view any other way.
#
#   cli_cmd show "A package" --arg package \
#     --detail "package:Name status version description categories[] by[]:Requested_by"
#   cmd_show() {
#     anfs_field package "$repo/$name"            Name: anfs/pcm         "package": "anfs/pcm"
#     anfs_field description "$desc"              (left out when empty)  "description": null
#     anfs_field status "$word" "v$installed"     Status: outdated (v0.4.3)
#     anfs_items --header categories a b          Categories: / - a       (in the header)
#     anfs_items by manual                        (blank line) Requested by: / - manual
#     anfs_detail                                 print it: the text, or the JSON object
#   }
#
# DECLARING (cli_cmd --detail "<token> ...", or anfs_detail_declare <command> "<tokens>" from a
# library whose tests run the command's function directly). A token is <key><shape>[:<Label>]:
#   key        a-z, 0-9, _; the JSON key. A dotted key (counts.pcm) is a member of an object
#   shape      none: one value (a string)      ?: a boolean (true, false)
#              #: a number (an integer or a decimal; the text shows it as given)
#              []: a list of strings           [name,by_ppm?,...]: a list of objects, each the
#                                              item's value under the first key, then its facts
#              {}: an object; its members declared after it as <key>.<member>, or none: a map,
#                  whose members are whatever the command adds (counts.<kind>)
#   Label      the text's label, _ for a space (Requested_by); default the key, sentence case
#              (requested_by: Requested by). -: the key is in --json only
#   text       (the whole declaration) exempt: a document as written, a prompt, a pass-through,
#              a check. The command prints what it prints; anfs tool validate skips it
# cli_cmd --detail-json array     the command can show several things (a glob, several sources):
#                                 --json is always an array, even of one or none
# cli_cmd --detail-json records   the text goes through here; --json is the records as written,
#                                 the command's own (agm session show): anfs_detail prints nothing
#                                 under --json
#
# THE FIELD FUNCTIONS (for the thing being built; anfs_detail prints it and starts the next)
#   anfs_field [--text T] [--label L] <key> <value> [<note>]
#       one value. Text: `Label: value (note)`; T is shown in place of the value (the value
#       stays the JSON's: `--text "not installed" status ""` is "status": null). The note is
#       text only: a fact a program needs is its own key
#   anfs_items [--header] [--label L] [--none REASON] <key> <item>...
#       a list. Text: `Label:` alone, then `  - <item>` each; none: nothing (`--none`: `Label:
#       REASON`). --header: in the header (no blank line before) when no section has started
#   anfs_entry [--header] [--label L] [--text T] <key> <value> [<note> [<fact>=<v>]...]
#       one item of a list, with its note (`  - value  (note)`; "" for none) and, in a list of
#       objects, its facts (a boolean fact: true, false). The note is made from the facts: the
#       JSON has the facts, not the note. T is shown in place of the value. Entries of one key
#       in a row are one list
#   anfs_group <key> [--label L] ... anfs_group_end
#       a section of fields and lists (their keys the group's members): `Label:`, then each
#       member indented two
#   anfs_block [--label L] [--text T] <key> <text> [--yaml|--json]
#       a raw section (a record, commands to run by hand): `Label:`, then its lines indented two.
#       JSON: a string; with --yaml or --json, the value parsed. T is shown in place of the text
#       (a merged view's YAML, its --json lib/anfs/layers.sh's object). With --yaml or --json
#       the key may be a map declared with no members ({}): the document parsed is its whole value
#       (quire type show's schema)
#   anfs_detail        print the thing: text (several: a blank line between), or the JSON
#   anfs_detail_end    after the last (a --detail-json array command): the array's `]`
#
# THE TEXT (units/cli/08-detail-views, from ppm show)
#   1. The header: single values, `Label: value`, one per line, no padding, no blank line. The
#      first is the thing (`Name: anfs/pcm`)
#   2. Whatever can hold several values is a list, however many it holds
#   3. After the header each list, group, block, or a field added after one, is a section: a
#      blank line, then it. An empty one is not printed
#   4. An exception is marked on its item: `  - libyaml  (not installed by ppm: kept on remove)`
#   5. A value at or under $HOME is shown with ~; an empty field is left out; Status's value is
#      coloured as a list's STATUS cell (table.sh's _anfs_tone), on a terminal only
#   6. A raw block is the exception, for content the tool does not own the shape of
#   7. Several things: one after the other, a blank line between
# THE JSON
#   One object per thing, every declared key in it, in the declared order: a value a string,
#   null when not added; a list an array ([]); an object an object. Paths whole. Nothing else
#   on stdout (06's A5); -q changes nothing (data still prints).
#
# A key added that is not declared, a fact not declared, or a command that declares no
# --detail: the tool's bug, exit 70 with what is wrong.
#
# Like everything in lib/anfs/ but bash.sh: functions only, the bash floor (5.2). cli.sh sources
# this; it needs table.sh's JSON and colour helpers, sourced here when they are not.

declare -F _anfs_json_q >/dev/null || source "${BASH_SOURCE[0]%/*}/table.sh"

# command -> its --detail declaration as written; its --detail-json (array, records, or empty)
declare -p CLI_DETAIL &>/dev/null || declare -gA CLI_DETAIL=()
declare -p CLI_DETAIL_JSON &>/dev/null || declare -gA CLI_DETAIL_JSON=()

# The thing being built: its text so far, whether a section has started, the list the last line
# was in, the open group; the JSON of each key (a list's: its items, joined); a map's members in
# the order added, and their kinds; how many things were printed
_AD_TEXT="" _AD_SECTIONED=false _AD_LAST="" _AD_GROUP="" _AD_PRINTED=0
declare -gA _AD_V=() _AD_MAPKEYS=() _AD_MKIND=()
# The declaration in use, parsed: for which command; key -> kind (field bool list objs obj map),
# label, facts (objs); the top-level keys in order; an object's members in order
_AD_FOR=""
declare -gA _AD_KIND=() _AD_LBL=() _AD_FACTS=() _AD_MEMBERS=()
_AD_TOP=()

# --- Declaring ---------------------------------------------------------------------------------

# Usage: anfs_detail_declare <command> "<tokens>" [array|records]
anfs_detail_declare() {
  local name="$1" spec="$2" json="${3:-}" tok key
  case "$json" in ""|array|records) ;; *) _anfs_detail_decl_err "$name" "--detail-json: '$json' is not array or records" || return ;; esac
  if [[ "$spec" != text ]]; then
    local -A seen=()
    for tok in $spec; do
      [[ "$tok" =~ ^([a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?)(\?|#|\[\]|\[[a-z][a-z0-9_]*\??(,[a-z][a-z0-9_]*\??)*\]|\{\})?(:(.+))?$ ]] ||
        { _anfs_detail_decl_err "$name" "--detail: '$tok' is not <key>[shape][:Label]"; return; }
      key="${BASH_REMATCH[1]}"
      [[ -z "${seen[$key]:-}" ]] || { _anfs_detail_decl_err "$name" "--detail: '$key' twice"; return; }
      if [[ "$key" == *.* ]]; then
        [[ "${seen[${key%%.*}]:-}" == obj ]] ||
          { _anfs_detail_decl_err "$name" "--detail: '$key' before its object '${key%%.*}{}'"; return; }
        [[ "${BASH_REMATCH[3]}" != "{}" ]] || { _anfs_detail_decl_err "$name" "--detail: '$key' an object in an object"; return; }
      fi
      seen[$key]=x
      [[ "${BASH_REMATCH[3]}" != "{}" ]] || seen[$key]=obj
    done
  fi
  CLI_DETAIL[$name]="$spec" CLI_DETAIL_JSON[$name]="$json"
  [[ "$_AD_FOR" != "$name" ]] || _AD_FOR=""
}

_anfs_detail_decl_err() {
  if declare -F _cli_decl_err >/dev/null; then _cli_decl_err "$1" "$2"; fi
  echo "${CLI_TOOL:-anfs}: cli_cmd $1: $2" >&2
  return 64
}

# The running command's declaration: CLI_COMMAND's, else the command whose function is on the
# stack (a test runs cmd_show directly), into REPLY; 70 when none
_anfs_detail_cmd() {
  local f k n
  if [[ -n "${CLI_COMMAND:-}" && -n "${CLI_DETAIL[$CLI_COMMAND]+x}" ]]; then REPLY="$CLI_COMMAND"; return 0; fi
  for f in "${FUNCNAME[@]}"; do
    [[ "$f" == cmd_* ]] || continue
    for k in "${!CLI_DETAIL[@]}"; do
      n="${k// /_}"
      [[ "cmd_${n//-/_}" != "$f" ]] || { REPLY="$k"; return 0; }
    done
  done
  _anfs_detail_err "${CLI_COMMAND:-this command} declares no --detail (cli_cmd)"
}

_anfs_detail_err() {
  echo "${CLI_TOOL:-anfs}: detail view: $1" >&2
  return 70
}

# Parse the running command's declaration into _AD_* (once per command)
_anfs_detail_use() {
  _anfs_detail_cmd || return
  local cmd="$REPLY" tok key shape label
  [[ "$_AD_FOR" != "$cmd" ]] || return 0
  [[ "${CLI_DETAIL[$cmd]}" != text ]] || { _anfs_detail_err "$cmd is declared --detail text: it prints its own"; return; }
  _AD_KIND=() _AD_LBL=() _AD_FACTS=() _AD_MEMBERS=() _AD_TOP=()
  for tok in ${CLI_DETAIL[$cmd]}; do
    label=""
    [[ "$tok" != *:* ]] || { label="${tok#*:}"; tok="${tok%%:*}"; }
    key="${tok%%[\[\{?#]*}" shape="${tok#"$key"}"
    case "$shape" in
      "") _AD_KIND[$key]=field ;;
      "?") _AD_KIND[$key]=bool ;;
      "#") _AD_KIND[$key]=num ;;
      "[]") _AD_KIND[$key]=list ;;
      "{}") _AD_KIND[$key]=map ;;
      *) _AD_KIND[$key]=objs; shape="${shape#\[}"; _AD_FACTS[$key]="${shape%\]}" ;;
    esac
    if [[ -z "$label" ]]; then
      label="${key##*.}"
      label="${label//_/ }"
      label="${label^}"
    fi
    _AD_LBL[$key]="${label//_/ }"
    if [[ "$key" == *.* ]]; then
      _AD_MEMBERS[${key%%.*}]+="${_AD_MEMBERS[${key%%.*}]:+ }$key"
      _AD_KIND[${key%%.*}]=obj
    else
      _AD_TOP+=("$key")
    fi
  done
  _AD_FOR="$cmd"
}

# The kind of an added key (a group's member when a group is open), into REPLY (the key) and
# _AD_K (the kind); a map's member is the kind the field function says (<want>)
_anfs_detail_key() {
  local key="$1" want="$2"
  [[ -z "$_AD_GROUP" || "$key" == *.* ]] || key="$_AD_GROUP.$key"
  REPLY="$key" _AD_K="${_AD_KIND[$key]:-}"
  if [[ -z "$_AD_K" && "$key" == *.* && "${_AD_KIND[${key%%.*}]:-}" == map ]]; then
    _AD_K="$want"
    [[ -n "${_AD_MKIND[$key]:-}" ]] || _AD_MAPKEYS[${key%%.*}]+="${_AD_MAPKEYS[${key%%.*}]:+ }$key"
    _AD_MKIND[$key]="$want"
    if [[ -z "${_AD_LBL[$key]:-}" ]]; then
      _AD_LBL[$key]="${key#*.}"
      _AD_LBL[$key]="${_AD_LBL[$key]//_/ }"
      _AD_LBL[$key]="${_AD_LBL[$key]^}"
    fi
  fi
  [[ -n "$_AD_K" ]] || _anfs_detail_err "'$key' is not declared (cli_cmd --detail)"
}

# A value as the text shows it: ~ for $HOME
_anfs_detail_shown() {
  case "$1" in
    "$HOME") REPLY="~" ;;
    "$HOME"/*) REPLY="~/${1#"$HOME"/}" ;;
    *) REPLY="$1" ;;
  esac
}

# One line of the text
_anfs_detail_line() {
  _AD_TEXT+="$1"$'\n'
}

# A label's place: a group's member, a section (a blank line first), or the header
_anfs_detail_open() {
  local label="$1" header="$2" rest="$3"
  if [[ -n "$_AD_GROUP" ]]; then
    _anfs_detail_line "  $label:$rest"
  elif $header && ! $_AD_SECTIONED; then
    _anfs_detail_line "$label:$rest"
  else
    _AD_SECTIONED=true
    _AD_TEXT+=$'\n'
    _anfs_detail_line "$label:$rest"
  fi
}

# --- The field functions -------------------------------------------------------------------------

anfs_field() {
  local text="" label="" has_text=false key value note k
  while [[ "${1:-}" == --* ]]; do
    case "$1" in
      --text) text="$2" has_text=true; shift 2 ;;
      --label) label="$2"; shift 2 ;;
      *) break ;;
    esac
  done
  key="$1" value="${2:-}" note="${3:-}"
  _anfs_detail_use || return
  _anfs_detail_key "$key" field || return
  key="$REPLY" k="$_AD_K"
  case "$k" in
    field) [[ -z "$value" ]] || { _anfs_json_q "$value"; _AD_V[$key]="$REPLY"; } ;;
    bool)
      case "$value" in
        true|false) _AD_V[$key]="$value" ;;
        "") ;;
        *) _anfs_detail_err "'$key' is a boolean: '$value' is not true or false"; return ;;
      esac
      ;;
    num)
      [[ -z "$value" ]] || [[ "$value" =~ ^-?(0|[1-9][0-9]*)(\.[0-9]+)?$ ]] ||
        { _anfs_detail_err "'$key' is a number: '$value' is not one"; return; }
      [[ -z "$value" ]] || _AD_V[$key]="$value"
      ;;
    *) _anfs_detail_err "'$key' is a $k, not one value"; return ;;
  esac
  _AD_LAST=""
  label="${label:-${_AD_LBL[$key]:-}}"
  [[ -n "$label" && "$label" != - ]] || return 0
  if ! $has_text; then
    [[ -n "$value" ]] || return 0
    _anfs_detail_shown "$value"
    text="$REPLY"
  fi
  [[ -n "$text" ]] || return 0
  [[ "${key##*.}" != status ]] || _anfs_detail_tone "$text"
  _anfs_detail_open "$label" true " $text${note:+ ($note)}"
}

# Status's value coloured as a list's STATUS cell, on a terminal: into text (dynamic scope)
_anfs_detail_tone() {
  local on=false
  if declare -F anfs_color_on >/dev/null; then anfs_color_on 1 && on=true
  elif [[ -z "${NO_COLOR+x}" && -t 1 ]]; then on=true
  fi
  $on || return 0
  _anfs_tone "$1"
  [[ -z "$REPLY" ]] || text=$'\033['"${REPLY}m$1"$'\033[0m'
}

anfs_items() {
  local header=false label="" none="" key item
  local -a pass=()
  while [[ "${1:-}" == --* ]]; do
    case "$1" in
      --header) header=true; pass+=(--header); shift ;;
      --label) label="$2"; pass+=(--label "$2"); shift 2 ;;
      --none) none="$2"; shift 2 ;;
      *) break ;;
    esac
  done
  key="$1"
  shift
  if [[ $# -eq 0 ]]; then
    _anfs_detail_use || return
    _anfs_detail_key "$key" list || return
    key="$REPLY"
    [[ "$_AD_K" == list || "$_AD_K" == objs ]] || { _anfs_detail_err "'$key' is a $_AD_K, not a list"; return; }
    _AD_LAST=""
    label="${label:-${_AD_LBL[$key]:-}}"
    [[ -z "$none" || "$label" == - ]] || _anfs_detail_open "$label" "$header" " $none"
    return 0
  fi
  for item in "$@"; do
    [[ -n "$item" ]] || continue
    anfs_entry "${pass[@]}" "$key" "$item" || return
  done
}

anfs_entry() {
  local header=false label="" text="" key value note="" fact f v k shown json
  while [[ "${1:-}" == --* ]]; do
    case "$1" in
      --header) header=true; shift ;;
      --label) label="$2"; shift 2 ;;
      --text) text="$2"; shift 2 ;;
      *) break ;;
    esac
  done
  key="$1" value="${2:-}"
  shift 2 || shift $#
  [[ $# -eq 0 ]] || { note="$1"; shift; }
  _anfs_detail_use || return
  _anfs_detail_key "$key" list || return
  key="$REPLY" k="$_AD_K"
  case "$k" in
    list)
      [[ $# -eq 0 ]] || { _anfs_detail_err "'$key' is a list of strings: no facts ($1)"; return; }
      _anfs_json_q "$value"; json="$REPLY"
      ;;
    objs)
      local -a facts=()
      local -A given=()
      IFS=, read -ra facts <<< "${_AD_FACTS[$key]}"
      for fact in "$@"; do
        f="${fact%%=*}"
        [[ ",${_AD_FACTS[$key]}," == *",$f,"* || ",${_AD_FACTS[$key]}," == *",$f?,"* ]] ||
          { _anfs_detail_err "'$key' has no fact '$f' (cli_cmd --detail: $key[${_AD_FACTS[$key]}])"; return; }
        given[$f]="${fact#*=}"
      done
      _anfs_json_q "${facts[0]%\?}"; json="{$REPLY:"
      _anfs_json_q "$value"; json+="$REPLY"
      for f in "${facts[@]:1}"; do
        v="${given[${f%\?}]:-}"
        _anfs_json_q "${f%\?}"; json+=",$REPLY:"
        if [[ "$f" == *\? ]]; then
          case "$v" in true|false) json+="$v" ;; "") json+=null ;;
            *) _anfs_detail_err "'$key' fact '${f%\?}' is a boolean: '$v'"; return ;; esac
        elif [[ -n "$v" ]]; then _anfs_json_q "$v"; json+="$REPLY"
        else json+=null
        fi
      done
      json+="}"
      ;;
    *) _anfs_detail_err "'$key' is a $k, not a list"; return ;;
  esac
  _AD_V[$key]+="${_AD_V[$key]:+,}$json"
  label="${label:-${_AD_LBL[$key]:-}}"
  [[ "$label" != - ]] || { _AD_LAST="$key"; return 0; }
  if [[ -z "$text" ]]; then _anfs_detail_shown "$value"; shown="$REPLY"; else shown="$text"; fi
  if [[ "$_AD_LAST" != "$key" ]]; then
    _anfs_detail_open "$label" "$header" ""
    _AD_LAST="$key"
  fi
  _anfs_detail_line "${_AD_GROUP:+  }  - $shown${note:+  ($note)}"
}

anfs_group() {
  local key="$1" label=""
  [[ "${2:-}" != --label ]] || label="${3:-}"
  _anfs_detail_use || return
  [[ "${_AD_KIND[$key]:-}" == obj || "${_AD_KIND[$key]:-}" == map ]] ||
    { _anfs_detail_err "'$key' is not declared an object ($key{})"; return; }
  label="${label:-${_AD_LBL[$key]}}"
  _AD_GROUP="" _AD_LAST=""
  [[ "$label" == - ]] || _anfs_detail_open "$label" false ""
  _AD_GROUP="$key"
}

anfs_group_end() {
  _AD_GROUP="" _AD_LAST=""
}

anfs_block() {
  local label="" key text parse="" line shown="" has_shown=false
  while [[ "${1:-}" == --label || "${1:-}" == --text ]]; do
    if [[ "$1" == --label ]]; then label="$2"; else shown="$2" has_shown=true; fi
    shift 2
  done
  key="$1" text="${2:-}" parse="${3:-}"
  _anfs_detail_use || return
  _anfs_detail_key "$key" field || return
  key="$REPLY"
  [[ "$_AD_K" == field || ( "$_AD_K" == map && ( "$parse" == --yaml || "$parse" == --json ) ) ]] ||
    { _anfs_detail_err "'$key' is a $_AD_K: a block is one value"; return; }
  [[ -n "$text" ]] || return 0
  # the value parsed is --json's only: the text is shown as given
  [[ "$parse" != --yaml && "$parse" != --json ]] || anfs_json_on || parse=-
  case "$parse" in
    "") _anfs_json_q "$text"; _AD_V[$key]="$REPLY" ;;
    -) ;;
    --yaml) _AD_V[$key]=$(yq -o json -I0 '.' <<< "$text" 2>/dev/null) || _AD_V[$key]=$(_anfs_json_str "$text") ;;
    --json) _AD_V[$key]=$(yq -p json -o json -I0 '.' <<< "$text" 2>/dev/null) || _AD_V[$key]=$(_anfs_json_str "$text") ;;
    *) _anfs_detail_err "anfs_block: '$parse' is not --yaml or --json"; return ;;
  esac
  label="${label:-${_AD_LBL[$key]:-}}"
  _AD_LAST=""
  [[ "$label" != - ]] || return 0
  ! $has_shown || text="$shown"
  _anfs_detail_open "$label" false ""
  while IFS= read -r line; do
    _anfs_detail_line "${line:+${_AD_GROUP:+  }  $line}"
  done <<< "$text"
}

# --- Printing ----------------------------------------------------------------------------------

# The JSON of one key, into REPLY
_anfs_detail_json_key() {
  local key="$1" m out="" v
  case "${_AD_KIND[$key]:-${_AD_MKIND[$key]:-}}" in
    field|bool|num) REPLY="${_AD_V[$key]:-null}" ;;
    list|objs) REPLY="[${_AD_V[$key]:-}]" ;;
    obj|map)
      # a map given whole (anfs_block --json on a {} key)
      if [[ -n "${_AD_V[$key]:-}" ]]; then REPLY="${_AD_V[$key]}"; return 0; fi
      for m in ${_AD_MEMBERS[$key]:-} ${_AD_MAPKEYS[$key]:-}; do
        _anfs_detail_json_key "$m"
        v="$REPLY"; _anfs_json_q "${m#*.}"
        out+="${out:+,}$REPLY:$v"
      done
      REPLY="{$out}"
      ;;
  esac
}

anfs_detail() {
  _anfs_detail_use || return
  local mode="${CLI_DETAIL_JSON[$_AD_FOR]:-}" key out="" v
  if anfs_json_on; then
    if [[ "$mode" != records ]]; then
      for key in "${_AD_TOP[@]}"; do
        _anfs_detail_json_key "$key"
        v="$REPLY"; _anfs_json_q "$key"
        out+="${out:+,}$REPLY:$v"
      done
      if [[ "$mode" == array ]]; then
        if (( _AD_PRINTED == 0 )); then printf '[{%s}' "$out"; else printf ',{%s}' "$out"; fi
      else
        printf '{%s}\n' "$out"
      fi
    fi
  else
    (( _AD_PRINTED == 0 )) || printf '\n'
    printf '%s' "$_AD_TEXT"
  fi
  _AD_PRINTED=$(( _AD_PRINTED + 1 ))
  _AD_TEXT="" _AD_SECTIONED=false _AD_LAST="" _AD_GROUP=""
  _AD_V=() _AD_MAPKEYS=() _AD_MKIND=()
}

anfs_detail_end() {
  _anfs_detail_use || return
  if anfs_json_on && [[ "${CLI_DETAIL_JSON[$_AD_FOR]:-}" == array ]]; then
    if (( _AD_PRINTED == 0 )); then printf '[]\n'; else printf ']\n'; fi
  fi
  _AD_PRINTED=0
}
