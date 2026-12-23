#!/usr/bin/env bash
# anfs: a YAML file checked against a JSON Schema written in YAML, with yq and bash alone
#
#   anfs_schema_check <schema> <file> <root> <shown>
#     <root>   the yq path of the value the schema describes (.policy), "." for the whole file
#     <shown>  how a finding names that value (policy): policy.agents.deny[1]
#   Returns 0 when it could read both files (findings or not), 1 when it could not (the reason is a
#   finding, an error): the schema is missing, empty or shapeless; the file is not YAML, or not one
#   plain YAML value (below). A caller that acts on the file treats 1 as a refusal, never as "no
#   findings". The findings, in document order, are three arrays:
#     ANFS_SCHEMA_F_PATH   the value's path as shown (policy.agents.deny[1])
#     ANFS_SCHEMA_F_LEVEL  error (the file is wrong) or warning (a key the schema does not know,
#                          under a map that is not closed: kept, not read)
#     ANFS_SCHEMA_F_MSG    what is wrong, in a person's words, with the key's description's first
#                          sentence (is a map: it takes a list (What agents may not run))
#
# The part of JSON Schema it reads (the schema may hold more, for forms and editors only): type
# (one), enum, pattern (written so ERE reads it as ECMA-262 does), minLength, minItems,
# properties, required, items (one schema), additionalProperties (false, or one schema for every
# other key), propertyNames (its pattern), deprecated: true (an error, its description saying
# what to do instead). <root> itself null (the key absent, or `key:` alone) is nothing to check;
# a null below it is an error (a key whose value went missing, often its children's lost
# indentation), as is a value with a tag (!!binary, !foo) and a key holding ., *, [, ] or a space
# (they would read as a path).
#
# Fail closed (anfs-m1y4f, the audits' D): the file is refused, before any schema check, when it is
# more than one YAML document (a reader of one sees only the first), holds a key twice in a map
# (YAML keeps the last, unseen), holds an anchor, an alias or a merge key (&x, *x, <<: what is
# checked is what is written), or a key or a value with a control character other than a tab or
# a newline. wsm's space.yml check (wsm validate) reads the same part with its own code; they are
# to be one (wsm calling this).
#
# Like everything in lib/anfs/: functions only, safe under `set -euo pipefail`, the bash floor
# (5.2), no tool's code. Needs yq. Tests: packages/core/tests/schema.bats.

# yq's rows are fields joined by the unit separator (table.sh's ANFS_US, without needing table.sh)
_SCH_US=$'\x1f'

# The schema's nodes by pattern: a value's path with each item as [] and each key that
# additionalProperties covers as * (agents.deny[], groups.*[]); the root is @
declare -gA _SCH_KNOWN=() _SCH_TYPE=() _SCH_ENUM=() _SCH_PAT=() _SCH_MINLEN=() _SCH_MINITEMS=()
declare -gA _SCH_REQ=() _SCH_PROPS=() _SCH_ADDL=() _SCH_PNPAT=() _SCH_GONE=() _SCH_DESC=()
_SCH_LOADED=""

# Load <schema> into _SCH_* (once per process and file)
_anfs_schema_load() {
  local f="$1" p t en pat minl mini req props addl pn depr desc
  [[ "$_SCH_LOADED" != "$f" ]] || return 0
  _SCH_KNOWN=() _SCH_TYPE=() _SCH_ENUM=() _SCH_PAT=() _SCH_MINLEN=() _SCH_MINITEMS=()
  _SCH_REQ=() _SCH_PROPS=() _SCH_ADDL=() _SCH_PNPAT=() _SCH_GONE=() _SCH_DESC=()
  [[ -f "$f" ]] || return 1
  # Each map whose path is a schema position: (properties.<key> | items | additionalProperties)*
  while IFS="$_SCH_US" read -r p t en pat minl mini req props addl pn depr desc; do
    # yq prints an empty line for each map the select drops (as wsm's reader filters them)
    [[ -n "$p$t$en$pat$minl$mini$req$props$addl$pn$depr$desc" ]] || continue
    p="${p:-@}"
    _SCH_KNOWN[$p]=1 _SCH_TYPE[$p]="$t" _SCH_ENUM[$p]="$en" _SCH_PAT[$p]="$pat"
    _SCH_MINLEN[$p]="$minl" _SCH_MINITEMS[$p]="$mini" _SCH_REQ[$p]="$req" _SCH_PROPS[$p]="$props"
    _SCH_ADDL[$p]="$addl" _SCH_PNPAT[$p]="$pn" _SCH_DESC[$p]="$desc"
    [[ "$depr" != true ]] || _SCH_GONE[$p]=1
  done < <(SCH_SEP="$_SCH_US" yq -r '
    .. | select(tag == "!!map") |
    (path | .[] as $s ireduce ({"p": "", "m": "kw", "ok": true};
      if .m == "kw" then
        (if $s == "properties" then .m = "name"
         elif $s == "items" then .p = .p + "[]"
         elif $s == "additionalProperties" then .p = .p + (if .p == "" then "*" else ".*" end)
         else .ok = false end)
      else (.p = .p + (if .p == "" then "" else "." end) + ($s | tostring) | .m = "kw") end)) as $w |
    select($w.ok and $w.m == "kw") |
    [$w.p, (.type // ""), ((.enum // []) | join(" ")), (.pattern // ""),
     ((.minLength // "") | tostring), ((.minItems // "") | tostring), ((.required // []) | join(" ")),
     ((.properties // {}) | keys | join(" ")),
     (if (.additionalProperties | tag) == "!!map" then "schema" elif has("additionalProperties") then (.additionalProperties | tostring) else "" end),
     (.propertyNames.pattern // ""), (.deprecated == true | tostring),
     (.description // "" | sub("\n"; " "))] | join(strenv(SCH_SEP))' "$f") || return 1
  # an empty or broken schema checks nothing: not readable
  [[ -n "${_SCH_KNOWN[@]+x}" && -n "${_SCH_TYPE[@]:-}" ]] || return 1
  _SCH_LOADED="$f"
}

# A type as a person says it
_anfs_schema_word() {
  case "$1" in
    string) REPLY="a string" ;; integer|number) REPLY="a number" ;; boolean) REPLY="true or false" ;;
    array) REPLY="a list" ;; object) REPLY="a map" ;; null) REPLY="empty" ;; *) REPLY="$1" ;;
  esac
}

# Pattern <p>'s description's first sentence as " (...)", into REPLY; "" when it has none
_anfs_schema_brief() {
  local d="${_SCH_DESC[$1]:-}"
  d="${d%%. *}" d="${d%.}"
  REPLY="${d:+ ($d)}"
}

_anfs_schema_add() {
  ANFS_SCHEMA_F_PATH+=("$1") ANFS_SCHEMA_F_LEVEL+=("$2") ANFS_SCHEMA_F_MSG+=("$3")
}

# Whether <file> is one plain YAML value (the header's "fail closed"): each problem an error finding
# at <shown>; 1 when there is one. A file yq cannot read is left to the walk, which says why.
_anfs_schema_shape() {
  local file="$1" shown="$2" out bad=0
  local -a f=()
  out=$(SCH_SEP="$_SCH_US" yq -r '[(document_index | tostring),
      ([.. | select(tag == "!!map") | (keys | length) != (keys | unique | length)] | any | tostring),
      ([.. | select(tag == "" or (anchor | length) > 0)] | length | tostring),
      ([.. | select(tag == "!!map") | keys[] | select(tostring | test("[[:cntrl:]]"))] | length | tostring),
      ([.. | select(tag != "!!map" and tag != "!!seq" and tag != "") | tostring |
        select(test("[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]"))] | length | tostring)] | join(strenv(SCH_SEP))' \
    "$file" 2>/dev/null) || return 0
  if [[ "$out" == *$'\n'* ]]; then
    _anfs_schema_add "$shown" error "the file holds more than one YAML document (---): a reader of one sees only the first; make it one"
    return 1
  fi
  IFS="$_SCH_US" read -r -a f <<< "$out"
  if [[ "${f[1]:-}" == true ]]; then
    _anfs_schema_add "$shown" error "a key is given twice in one map: YAML keeps the last one, unseen"; bad=1
  fi
  if [[ "${f[2]:-0}" != 0 ]]; then
    _anfs_schema_add "$shown" error "holds YAML anchors or aliases (&, *, <<): write each value out where it is read"; bad=1
  fi
  if [[ "${f[3]:-0}" != 0 || "${f[4]:-0}" != 0 ]]; then
    _anfs_schema_add "$shown" error "a key or a value holds a control character (other than a tab or a newline)"; bad=1
  fi
  return "$bad"
}

anfs_schema_check() {
  local schema="$1" file="$2" root="$3" shown="$4" out err rc=0
  local disp parent seg isidx tag v keys p pp cand jt want k miss w
  local -A pat=()
  ANFS_SCHEMA_F_PATH=() ANFS_SCHEMA_F_LEVEL=() ANFS_SCHEMA_F_MSG=()
  if ! _anfs_schema_load "$schema"; then
    _anfs_schema_add "$shown" error "its schema is missing or not readable: $schema"
    return 1
  fi
  _anfs_schema_shape "$file" "$shown" || return 1
  if ! err=$(mktemp "${TMPDIR:-/tmp}/anfs-schema.XXXXXX" 2>/dev/null); then
    _anfs_schema_add "$shown" error "could not be checked: no temporary file (TMPDIR ${TMPDIR:-/tmp})"
    return 1
  fi
  # Each node under <root>, in document order: its path shown (from <root>), its parent's, its last
  # segment, whether that is an index, its tag, its value (a scalar's), its keys (a map's), its
  # length (a list's)
  out=$(SCH_SEP="$_SCH_US" SCH_SEP2=$'\x1e' yq -r "$root"' | path as $b | ($b | length) as $n | .. |
    (path | .[$n:]) as $rel | (if ($rel | length) == 0 then "" else ($rel | .[($rel | length) - 1]) end) as $last |
    ($rel | map(if tag == "!!int" then "[" + tostring + "]" else "." + . end)) as $segs |
    [ ($segs | join("") | sub("^[.]"; "")), (if ($segs | length) == 0 then "" else ($segs | .[0:($segs | length) - 1] | join("") | sub("^[.]"; "")) end),
      ($last | tostring), ($last | tag == "!!int" | tostring), tag,
      (if tag == "!!map" or tag == "!!seq" then "" else (tostring | sub("\n"; " ")) end),
      (if tag == "!!map" then (keys | join(strenv(SCH_SEP2))) else "" end),
      (if tag == "!!seq" then length else "" end | tostring)] | join(strenv(SCH_SEP))' "$file" 2>"$err") || rc=$?
  if [[ $rc -ne 0 ]]; then
    local why
    why=$(head -n 1 "$err" 2>/dev/null) || why=""
    rm -f -- "$err"
    _anfs_schema_add "$shown" error "is not valid YAML${why:+: ${why#Error: }}"
    return 1
  fi
  rm -f -- "$err"
  while IFS="$_SCH_US" read -r disp parent seg isidx tag v keys len; do
    [[ -n "$tag" ]] || continue
    # the root, or the value <root> names when it is null (absent): nothing to check
    if [[ -z "$disp" ]]; then
      [[ "$tag" != '!!null' ]] || return 0
      p=@
    else
      pp="${pat[${parent:-@}]-}"
      [[ -n "$pp" ]] || { pat[$disp]=""; continue; }   # below a value already said
      if [[ "$isidx" == true ]]; then
        cand="${pp}[]" ; [[ "$pp" != @ ]] || cand="[]"
      else
        cand="$pp.$seg" ; [[ "$pp" != @ ]] || cand="$seg"
        if [[ -z "${_SCH_KNOWN[$cand]:-}" && "${_SCH_ADDL[$pp]:-}" == schema ]]; then
          cand="$pp.*" ; [[ "$pp" != @ ]] || cand="*"
        fi
      fi
      if [[ -z "${_SCH_KNOWN[$cand]:-}" ]]; then pat[$disp]=""; continue; fi   # its parent says it
      p="$cand"
    fi
    pat[${disp:-@}]="$p"
    local at="$disp"
    if [[ -n "$shown" ]]; then
      if [[ -z "$disp" ]]; then at="$shown"; elif [[ "$disp" == "["* ]]; then at="$shown$disp"; else at="$shown.$disp"; fi
    fi
    if [[ -n "${_SCH_GONE[$p]:-}" ]]; then
      _anfs_schema_add "$at" error "is gone: ${_SCH_DESC[$p]:-not read}"
      pat[${disp:-@}]=""
      continue
    fi
    case "$tag" in
      '!!null')
        _anfs_schema_brief "$p"
        _anfs_schema_add "$at" error "is empty (null): give it a value or leave the key out (did the keys under it lose their indentation?)$REPLY"
        pat[${disp:-@}]=""; continue ;;
      '!!str') jt=string ;; '!!int') jt=integer ;; '!!float') jt=number ;; '!!bool') jt=boolean ;;
      '!!seq') jt=array ;; '!!map') jt=object ;;
      *)
        _anfs_schema_add "$at" error "has the tag $tag: a value here is plain YAML (a string, a number, a list, a map)"
        pat[${disp:-@}]=""; continue ;;
    esac
    want="${_SCH_TYPE[$p]:-}"
    if [[ -n "$want" && "$want" != "$jt" && ! ( "$want" == number && "$jt" == integer ) ]]; then
      _anfs_schema_word "$jt"; w="$REPLY"
      _anfs_schema_word "$want"
      local said="is $w: it takes $REPLY"
      _anfs_schema_brief "$p"
      _anfs_schema_add "$at" error "$said$REPLY"
      pat[${disp:-@}]=""
      continue
    fi
    _anfs_schema_brief "$p"
    case "$jt" in
      string|integer|number|boolean)
        if [[ -n "${_SCH_ENUM[$p]:-}" && " ${_SCH_ENUM[$p]} " != *" $v "* ]]; then
          _anfs_schema_add "$at" error "$v is not one of ${_SCH_ENUM[$p]// /, }$REPLY"
        elif [[ -n "${_SCH_MINLEN[$p]:-}" ]] && (( ${#v} < ${_SCH_MINLEN[$p]} )); then
          _anfs_schema_add "$at" error "is empty$REPLY"
        elif [[ -n "${_SCH_PAT[$p]:-}" ]] && ! [[ "$v" =~ ${_SCH_PAT[$p]} ]]; then
          _anfs_schema_add "$at" error "'$v' is not valid$REPLY"
        fi
        ;;
      array)
        if [[ -n "${_SCH_MINITEMS[$p]:-}" ]] && (( ${len:-0} < ${_SCH_MINITEMS[$p]} )); then
          _anfs_schema_add "$at" error "is empty: it takes at least ${_SCH_MINITEMS[$p]}$REPLY"
        fi
        ;;
      object)
        local pre="$p." ; [[ "$p" != @ ]] || pre=""
        local -a ks=()
        [[ -z "$keys" ]] || IFS=$'\x1e' read -r -a ks <<< "$keys"
        for k in ${_SCH_REQ[$p]:-}; do
          [[ $'\x1e'"$keys"$'\x1e' == *$'\x1e'"$k"$'\x1e'* ]] || { _anfs_schema_brief "$pre$k"; _anfs_schema_add "$at.$k" error "is required$REPLY"; }
        done
        for k in ${ks[@]+"${ks[@]}"}; do
          if [[ "$k" == *[.*\[\][:space:]]* || -z "$k" ]]; then
            _anfs_schema_add "$at.$k" error "'$k' is not a key here: a key holds no ., *, [, ] or space"
            continue
          fi
          if [[ -n "${_SCH_PNPAT[$p]:-}" ]] && ! [[ "$k" =~ ${_SCH_PNPAT[$p]} ]]; then
            _anfs_schema_brief "$p"
            _anfs_schema_add "$at.$k" error "'$k' is not a valid name$REPLY"
            continue
          fi
          [[ -z "${_SCH_KNOWN[$pre$k]:-}" ]] || continue
          [[ "${_SCH_ADDL[$p]:-}" != schema ]] || continue
          if [[ "${_SCH_ADDL[$p]:-}" == false ]]; then
            miss=""
            for w in ${_SCH_PROPS[$p]}; do [[ -n "${_SCH_GONE[$pre$w]:-}" ]] || miss+="${miss:+, }$w"; done
            _anfs_schema_add "${at:-$shown}" error "has no key $k (it takes $miss)"
          else
            _anfs_schema_add "$at.$k" warning "is not a key the schema knows: kept, not read"
          fi
        done
        ;;
    esac
  done <<< "$out"
  return 0
}
