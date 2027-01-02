#!/usr/bin/env bash
# anfs: a tool's commands as the toolkit API's methods (anfs-73dj6): their schema, and the argv a
# method's params stand for. Both are read from the cli_cmd declarations, so a method can never
# say something its command does not.
#
#   <tool> __schema                   one JSON object: {"tool","version","summary","description",
#                                     "methods":[...]}, the summary and description the tool's
#                                     (CLI_DESCRIPTION, else its package.yml's description:), each
#                                     method an OpenRPC method object (anfs rpc's rpc.discover
#                                     gathers them, with each tool's package and source)
#   <tool> __argv <command words...>  the params (a JSON object, on stdin) as the command's argv
#                                     (NUL after each word): "ok", the grant, its time limit (cli_cmd
#                                     --timeout's seconds; empty: none declared), then the argv; or
#                                     "invalid" or "unknown", then the message. Always exit 0, so
#                                     a caller tells a tool that has no __argv (anything else)
#                                     from one whose method was refused
#   <tool> __grant <argv...>          the grant a run of that argv needs: read, write, terminal,
#                                     unknown (no such command) or plumbing (an undeclared cmd_),
#                                     then the command's name (NUL after each)
#
# THE GRANT is the declaration's: cli_cmd --grant read is a read, anything else a write; --grant-write-if
# <option> makes a read a write when that option is given (logs --follow). cli_cmd --grant terminal is
# terminal: it needs a person at a terminal, and the toolkit API never runs it (77). The toolkit
# API's read grant runs only reads (anfs rpc). A tool's help (no command) is a read.
#
# THE STABILITY is the declaration's too: cli_cmd --stable is "x-anfs-stability": "stable", any
# other method "experimental" (the compatibility policy: core AGENTS.md, "The toolkit API").
#
# THE TIME LIMIT is the declaration's: cli_cmd --timeout N is "x-anfs-timeout": N, the most seconds
# a call may ask for (the request's rpc_timeout, anfs rpc's and anfsd's: the lower of the two; without
# asking, the API's default, ANFS_RPC_TIMEOUT); none, no key: the default is its most.
#
# A SECRET is the declaration's: cli_cmd --sensitive auth gives the param of --auth
# "x-anfs-sensitive": true, so a client (a UI's form, an SDK's log) masks it and keeps it out of
# what it logs; the API itself never logs a param's value.
#
# THE CACHE is the declaration's: cli_cmd --cache store is "x-anfs-cache": "store", a read whose
# result depends only on the stores it names, which a resident server (anfsd) may keep while each
# is at the version it was read at (anfs-klmu0); none, no key. A client ignores it.
#
# THE MAPPING. A method is the tool's name, then the command's words, joined by dots (CLI_TOOL's
# spaces too; a word's - is _): pmm image list is pmm.image.list, agm job's run is
# agm.job.run, anfs bus test anfs.bus.test_notify. Its params, by name:
#   an --opt           its long name without the dashes, - as _ (--dry-run: dry_run); the short
#                      one's letter when it has none. A flag is a boolean (true adds it); a
#                      value option a string or a number; one declared repeatable (its kind
#                      with ..., --opt "--link REF...") an array of them too (given once each),
#                      "x-anfs-repeat": true. An array for a one-value option is "invalid"
#   an --arg           its word without [ ], < > or ... (service..., [snapshot]: service,
#                      snapshot): a string, required unless [..]; one with ... an array (or a
#                      string), at least one. Given in the order declared, after a -- when a
#                      value starts with -
#   a --table's keys   each key (without []) a filter, --key=GLOBS, a string or an array; sort
#                      and columns, a string or an array (joined with commas); limit, after and
#                      offset, the page (table.sh's PAGES: a key of any of their names is no
#                      filter; a command's own --opt of one is its own), a string: paged, the
#                      result is {rows, total, offset, next_cursor}
#   yes                every command takes -y (cli.sh), so every method takes yes
#   passthrough        a --passthrough command's other words, an array of strings, at the end
#                      as given
# The command words come first, then the options, then the arguments. An unknown param, a value
# of the wrong type or a missing argument is "invalid". completion and help are no methods.
# __schema says the mapping on each param, so a server can map without asking (anfsd's resident
# toolkit API, anfs-rgori): "x-anfs-param" its kind (flag, value, filter, list, arg, yes,
# passthrough) and, for an option, "x-anfs-option" its word (--dry-run, -n; --<key> for a filter,
# --sort, --columns, --limit, --after and --offset). An argument's "x-anfs-arg" is its spec (... repeats, [..] optional).
# An argument's "x-anfs-kind" is its completion kind (cli.sh's cli_arg_kind: its word, when the
# tool lists candidates for it, complete_<word>; dir and file complete paths), so a client (the
# ui, a generated cd) offers the objects it names; none when nothing completes it.
# A method declared --host or --bus says so, "x-anfs-host": "host" or "bus": a job's sandbox
# refuses it (cli.sh's cli_guard).
#
# Every name (a param's, a method's words) is an identifier, a-z, 0-9 and _ (registry.bats holds
# every tool to it): an --arg's word is the param's name, so `[spec-or-file...]`, never `[spec|file...]`.
#
# The result is what the toolkit API responds with for what --json prints (anfs rpc): a --table's
# array of rows (string, number, boolean or null by the key's mark; an array for []), or paged
# ({"$ref":"#/components/schemas/Page"}) the page's object, its rows those; a --detail's object (an array of them with --detail-json array; records: an object, the
# command's own; --detail text: a string, the document, or an object, a check's result); with
# --result, text a string, records an object or an array of them, messages the Messages schema
# ({"$ref":"#/components/schemas/Messages"}: an action's JSON Lines as an array, [] when it
# printed nothing, or a string when it printed text), which is also every other action's. A read
# that declares none of them has {} (anything): registry.bats holds core's tools to declaring one.
#
# Like everything in lib/anfs/ but bash.sh: functions only, the bash floor (5.2). cli.sh sources
# this on its first __schema or __argv.

# A JSON string, into REPLY (no subshell: a schema writes hundreds)
_am_str() {
  local LC_ALL=C s="$1" out="" c i
  s=${s//\\/\\\\} s=${s//\"/\\\"}
  s=${s//$'\n'/\\n} s=${s//$'\r'/\\r} s=${s//$'\t'/\\t}
  if [[ "$s" == *[$'\x01'-$'\x1f']* ]]; then
    for (( i = 0; i < ${#s}; i++ )); do
      c=${s:i:1}
      [[ "$c" != [$'\x01'-$'\x1f'] ]] || printf -v c '\\u%04x' "'$c"
      out+=$c
    done
    s=$out
  fi
  REPLY="\"$s\""
}

# The commands that are methods, in the order declared
_am_commands() {
  local n
  _AM_CMDS=()
  for n in "${CLI_NAMES[@]}"; do
    [[ "${CLI_KIND[$n]:-}" == cmd && "$n" != completion && "$n" != help ]] || continue
    _AM_CMDS+=("$n")
  done
}

# A param's name from an option's long (or short) name, or an argument's spec
_am_opt_param() {
  local n="${1#--}"
  [[ -n "$1" ]] || n="${2#-}"
  REPLY="${n//-/_}"
}
_am_arg_param() {
  local n="$1"
  n="${n#[}" n="${n%]}" n="${n%...}" n="${n#<}" n="${n%>}"
  n="${n,,}"
  REPLY="${n//-/_}"
}

# The params of <command>, into _AM_P (name, in order) and _AM_PK (name -> kind<US>detail):
#   flag<US>-s|--long   value<US>-s|--long<US>one|many   arg<US>one|many<US>required|optional
#   filter<US>key       list<US>sort|columns  yes   passthrough
_am_params() {
  local name="$1" short long kind help spec k
  _AM_P=()
  declare -gA _AM_PK=() _AM_PH=() _AM_PKIND=()
  while IFS="$_CLI_US" read -r short long kind help; do
    [[ -n "$short$long" ]] || continue
    _am_opt_param "$long" "$short"
    [[ -z "${_AM_PK[$REPLY]:-}" ]] || continue
    _AM_P+=("$REPLY") _AM_PH[$REPLY]="$help" _AM_PKIND[$REPLY]="$kind"
    if [[ -z "$kind" ]]; then _AM_PK[$REPLY]="flag$_CLI_US${long:-$short}"
    else _AM_PK[$REPLY]="value$_CLI_US${long:-$short}$_CLI_US$([[ -n "${CLI_OPT_MANY[$name$_CLI_US${long:-$short}]:-}" ]] && echo many || echo one)"
    fi
  done <<< "${CLI_OPTSPEC[$name]:-}"
  if [[ -z "${_AM_PK[yes]:-}" ]]; then
    _AM_P+=(yes) _AM_PK[yes]=yes _AM_PH[yes]="Do not ask (-y): every command takes it"
  fi
  if [[ -n "${CLI_TABLE[$name]:-}" ]]; then
    for k in ${CLI_TABLE_KEYS[$name]}; do
      k="${k%\[\]}"
      # a key named limit, after or offset has no filter flag (cli.sh: the page's)
      [[ -z "${_AM_PK[$k]:-}" && "$k" != limit && "$k" != after && "$k" != offset ]] || continue
      _AM_P+=("$k") _AM_PK[$k]="filter$_CLI_US$k" _AM_PH[$k]="Only the rows whose $k matches: globs (--$k=GLOBS)"
    done
    for k in sort columns limit after offset; do
      # the command's own --opt of the name is its own
      [[ -z "${_AM_PK[$k]:-}" ]] || continue
      _AM_P+=("$k") _AM_PK[$k]="list$_CLI_US$k"
    done
    _AM_PH[sort]="By these keys, -key descending (--sort=KEYS)"
    _AM_PH[columns]="Only these keys (--columns=KEYS)"
    [[ "${_AM_PK[limit]:-}" != "list$_CLI_US"* ]] || _AM_PH[limit]="At most this many rows, a page (--limit=N; none: all): the result is then {rows, total, offset, next_cursor}"
    [[ "${_AM_PK[after]:-}" != "list$_CLI_US"* ]] || _AM_PH[after]="The rows after a page's last: its next_cursor (--after=CURSOR)"
    [[ "${_AM_PK[offset]:-}" != "list$_CLI_US"* ]] || _AM_PH[offset]="The rows after the first N, a page by its number (--offset=N; not with after)"
  fi
  while IFS="$_CLI_US" read -r spec help; do
    [[ -n "$spec" ]] || continue
    _am_arg_param "$spec"
    k=$REPLY
    # an argument named as an option is the argument's, the option's name (a filter, say) first
    [[ -z "${_AM_PK[$k]:-}" ]] || k="${k}_arg"
    _AM_P+=("$k") _AM_PH[$k]="$help" _AM_PKIND[$k]="$spec"
    _AM_PK[$k]="arg$_CLI_US$([[ "$spec" == *...* ]] && echo many || echo one)$_CLI_US$([[ "$spec" == "["* ]] && echo optional || echo required)"
  done <<< "${CLI_ARGHELP[$name]:-}${CLI_TABLE_PATTERNS[$name]:+[pattern...]${_CLI_US}Shell globs against the first column}"
  if [[ -n "${CLI_PASS[$name]:-}" ]]; then
    _AM_P+=(passthrough) _AM_PK[passthrough]=passthrough
    _AM_PH[passthrough]="Words the command passes on, appended as given"
  fi
}

# The JSON Schema of a --table's rows, into REPLY
_am_table_schema() {
  local name="$1" k t props="" qt="${CLI_TABLE_QUIRE[$1]:-}"
  qt="${qt%%:*}"
  for k in ${CLI_TABLE_KEYS[$name]}; do
    t='{"type":["string","null"]}'
    if [[ "$k" == *'[]' ]]; then t='{"type":"array","items":{"type":"string"}}' k="${k%\[\]}"
    elif [[ " ${CLI_TABLE_TYPES[$name]:-} " == *" $k# "* ]]; then t='{"type":["number","null"]}'
    elif [[ " ${CLI_TABLE_TYPES[$name]:-} " == *" $k? "* ]]; then t='{"type":["boolean","null"]}'
    elif [[ " ${CLI_TABLE_TYPES[$name]:-} " == *" $k{} "* ]]; then
      t='{"type":["object","null"]}'
      # a field of Quire's that is a list of maps (cli_cmd --quire): its JSON a list
      if [[ -n "$qt" ]] && declare -F anfs_quire_attr >/dev/null && anfs_quire_attr "$qt" "$k" type && [[ "$REPLY" == array ]]; then
        t='{"type":["array","null"]}'
      fi
    fi
    props+="${props:+,}\"$k\":$t"
  done
  # a list of several kinds' rows (cli_cmd --table-kind): x-anfs-kinds, each kind's keys
  local kinds="" line kind tok key ks
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    kind="${line%%"$_CLI_US"*}" ks=""
    for tok in ${line#*"$_CLI_US"}; do
      key="${tok#*:}" key="${key%\[\]}" key="${key%[#?]}" key="${key%\{\}}"
      ks+="${ks:+,}\"$key\""
    done
    kinds+="${kinds:+,}\"$kind\":[$ks]"
  done <<< "${CLI_TABLE_KINDS[$name]:-}"
  [[ -z "$kinds" ]] || kinds=",\"x-anfs-kinds\":{$kinds}"
  # the rows, or a page of them (limit, after or offset given: the Page, its rows these)
  # a list of Quire's records with Quire unread (cli.sh's CLI_TABLE_OPEN): any other key too
  [[ -z "${CLI_TABLE_OPEN[$name]:-}" ]] || kinds+=',"additionalProperties":true'
  REPLY="{\"anyOf\":[{\"type\":\"array\",\"items\":{\"type\":\"object\",\"properties\":{$props}$kinds}},{\"\$ref\":\"#/components/schemas/Page\"}]}"
}

# The JSON Schema of a --detail's object (an array of them with --detail-json array), into REPLY
_am_detail_schema() {
  local name="$1" spec="${CLI_DETAIL[$1]}" json="${CLI_DETAIL_JSON[$1]:-}" tok key shape t f fs o
  local -a top=() facts=()
  local -A types=() members=()
  if [[ "$spec" == text || "$json" == records ]]; then REPLY='{}'; return 0; fi
  for tok in $spec; do
    tok="${tok%%:*}"
    [[ "$tok" =~ ^([a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?)(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}" shape="${BASH_REMATCH[3]}"
    case "$shape" in
      "") t='{"type":["string","null"]}' ;;
      "?") t='{"type":["boolean","null"]}' ;;
      "#") t='{"type":["number","null"]}' ;;
      "[]") t='{"type":"array","items":{"type":"string"}}' ;;
      "{}") t="" ;;
      *)
        # [name,by_ppm?,...]: objects, the first key the item, then its facts
        fs=""
        IFS=, read -ra facts <<< "${shape:1:${#shape}-2}"
        for f in "${facts[@]}"; do
          if [[ "$f" == *'?' ]]; then fs+="${fs:+,}\"${f%\?}\":{\"type\":[\"boolean\",\"null\"]}"
          else fs+="${fs:+,}\"$f\":{\"type\":[\"string\",\"null\"]}"
          fi
        done
        t="{\"type\":\"array\",\"items\":{\"type\":\"object\",\"properties\":{$fs}}}"
        ;;
    esac
    if [[ "$key" == *.* ]]; then
      members[${key%%.*}]+="${members[${key%%.*}]:+,}\"${key#*.}\":$t"
    else
      top+=("$key") types[$key]="$t"
    fi
  done
  o=""
  for key in "${top[@]}"; do
    t="${types[$key]}"
    if [[ -z "$t" ]]; then
      if [[ -n "${members[$key]:-}" ]]; then t="{\"type\":\"object\",\"properties\":{${members[$key]}}}"
      else
        t='{"type":"object","additionalProperties":true}'
        _am_detail_given "$name" "$key" && t="$REPLY"
      fi
    fi
    o+="${o:+,}\"$key\":$t"
  done
  REPLY="{\"type\":\"object\",\"properties\":{$o}}"
  [[ "$json" != array ]] || REPLY="{\"type\":\"array\",\"items\":$REPLY}"
}

# A {} key's JSON Schema from the tool's function (cli_cmd --detail-schema <key>=<function>), into
# REPLY; 1 when none is declared, or the function failed or printed no object (a warning on stderr:
# the key stays the open object, __schema one object still). Called for __schema only
_am_detail_given() {
  local name="$1" key="$2" d fn out
  for d in ${CLI_DETAIL_SCHEMA[$name]:-}; do
    [[ "${d%%=*}" == "$key" ]] || continue
    fn="${d#*=}"
    if declare -F "$fn" >/dev/null && out=$("$fn" </dev/null 2>/dev/null) &&
       [[ "$out" =~ ^[[:space:]]*\{.*\}[[:space:]]*$ ]]; then
      REPLY="$out"
      return 0
    fi
    echo "${CLI_TOOL:-anfs}: __schema: ${CLI_FULL[$name]:-$name}'s $key: its schema ($fn) failed: an open object" >&2
    return 1
  done
  return 1
}

# An action's result (anfs rpc): its JSON Lines as an array, or the text it printed; the schema
# rpc.discover puts in components.schemas, Messages and Message (core AGENTS.md, "Messages")
# shellcheck disable=SC2034 # anfs rpc's
AM_MESSAGES_SCHEMA='{"description":"An action'"'"'s JSON Lines (--json), in order: [] when it printed nothing; a string when it printed text","anyOf":[{"type":"array","items":{"$ref":"#/components/schemas/Message"}},{"type":"string"}]}'
# A list's page (table.sh's PAGES: limit, after or offset given), in components.schemas as Page: its
# rows (the list's, as its array declares them), the total the filters match, the rows before it
# (not after a cursor), the next page's cursor (only when there are more)
# shellcheck disable=SC2034 # anfs rpc's
AM_PAGE_SCHEMA='{"description":"A page of a list (limit, after or offset given): its rows, total (the rows the filters match, every page'"'"'s), offset (the rows before it; not after a cursor), next_cursor (the next page'"'"'s after, only when there are more)","type":"object","properties":{"rows":{"type":"array","items":{"type":"object"}},"total":{"type":"integer"},"offset":{"type":"integer"},"next_cursor":{"type":"string"}},"required":["rows"]}'
# shellcheck disable=SC2034 # anfs rpc's
AM_MESSAGE_SCHEMA='{"description":"One line of an action'"'"'s JSON Lines: one of note, info, item (with status, detail), warning, result, summary (with counts, exit), next","type":"object","properties":{"note":{"type":"string"},"info":{"type":"string"},"item":{"type":"string"},"status":{"type":"string"},"detail":{"type":["string","null"]},"warning":{"type":"string"},"result":{"type":"object"},"summary":{"type":"string"},"counts":{"type":"object","additionalProperties":{"type":"integer"}},"exit":{"type":"integer"},"next":{"type":"string"}}}'

# The JSON Schema of <command>'s result, from its declaration (see the top), into REPLY
_am_result_schema() {
  local name="$1"
  if [[ -n "${CLI_TABLE[$name]:-}" ]]; then _am_table_schema "$name"; return 0; fi
  if [[ -n "${CLI_DETAIL[$name]:-}" ]]; then
    if [[ "${CLI_DETAIL[$name]}" == text ]]; then
      REPLY='{"anyOf":[{"type":"string"},{"type":"object"}],"description":"The document as written, or a check'"'"'s result"}'
    elif [[ "${CLI_DETAIL_JSON[$name]:-}" == records ]]; then
      REPLY='{"type":"object","description":"Its own record, as written"}'
    else
      _am_detail_schema "$name"
    fi
    return 0
  fi
  case "${CLI_RESULT[$name]:-}" in
    text) REPLY='{"type":"string"}' ;;
    records) REPLY='{"anyOf":[{"type":"object"},{"type":"array","items":{"type":"object"}}],"description":"Its own JSON, as written"}' ;;
    messages) REPLY='{"$ref":"#/components/schemas/Messages"}' ;;
    *) if [[ "${CLI_GRANT[$name]:-write}" == read ]]; then REPLY='{}'; else REPLY='{"$ref":"#/components/schemas/Messages"}'; fi ;;
  esac
}

# One method object (OpenRPC), into REPLY
_am_method() {
  local name="$1" summary="$2" mname s desc="" p kind d1 d2 schema req params="" result aliases="" a how
  # a method's words are identifiers: a command's - is _ (bus test: anfs.bus.test_notify);
  # the implicit noun in full (wim list: wim.item.list)
  mname="${CLI_FULL[$name]:-$name}"
  mname="${mname//-/_}"
  mname="${CLI_TOOL// /.}.${mname// /.}"
  s="${summary%%$'\n'*}"
  if [[ "$summary" == *$'\n'* ]]; then
    desc="${summary#*$'\n'}"
    while [[ "$desc" == $'\n'* ]]; do desc="${desc#$'\n'}"; done
  fi
  _am_params "$name"
  for p in "${_AM_P[@]}"; do
    IFS="$_CLI_US" read -r kind d1 d2 <<< "${_AM_PK[$p]}"
    req=false
    case "$kind" in
      flag|yes) schema='{"type":"boolean"}' ;;
      value)
        _am_str "${_AM_PKIND[$p]}"
        if [[ "$d2" == many ]]; then
          schema="{\"anyOf\":[{\"type\":[\"string\",\"number\"]},{\"type\":\"array\",\"items\":{\"type\":[\"string\",\"number\"]}}],\"x-anfs-kind\":$REPLY,\"x-anfs-repeat\":true}"
        else
          schema="{\"type\":[\"string\",\"number\"],\"x-anfs-kind\":$REPLY,\"x-anfs-repeat\":false}"
        fi
        ;;
      filter|list) schema='{"anyOf":[{"type":"string"},{"type":"array","items":{"type":"string"}}]}' ;;
      passthrough) schema='{"type":"array","items":{"type":"string"}}' ;;
      arg)
        _am_str "${_AM_PKIND[$p]}"
        if [[ "$d1" == many ]]; then
          schema="{\"anyOf\":[{\"type\":[\"string\",\"number\"]},{\"type\":\"array\",\"items\":{\"type\":[\"string\",\"number\"]},\"minItems\":1}],\"x-anfs-arg\":$REPLY"
        else
          schema="{\"type\":[\"string\",\"number\"],\"x-anfs-arg\":$REPLY"
        fi
        # its completion kind: the word, when the tool completes it (complete_<word>, dir, file)
        cli_arg_kind "${_AM_PKIND[$p]}" && schema+=",\"x-anfs-kind\":\"$REPLY\""
        schema+="}"
        [[ "$d2" != required ]] || req=true
        ;;
    esac
    # how the param maps to the argv, for a server that maps it itself (anfsd's): its kind and an
    # option's word (--dry-run, -n; a filter's or a list's --key; yes is -y)
    how="\"x-anfs-param\":\"$kind\""
    case "$kind" in
      flag|value) how+=",\"x-anfs-option\":\"$d1\"" ;;
      filter|list) how+=",\"x-anfs-option\":\"--$d1\"" ;;
    esac
    # a secret (cli_cmd --sensitive): a client masks it and never logs it
    [[ "$kind" != value || " ${CLI_SENSITIVE[$name]:-} " != *" ${d1#--} "* ]] || how+=",\"x-anfs-sensitive\":true"
    _am_str "${_AM_PH[$p]:-}"
    params+="${params:+,}{\"name\":\"$p\",\"description\":$REPLY,\"required\":$req,\"schema\":$schema,$how}"
  done
  _am_result_schema "$name"; result=$REPLY
  for a in ${CLI_ALIAS_LIST[$name]:-}; do _am_str "$a"; aliases+="${aliases:+,}$REPLY"; done
  _am_str "$mname"; mname=$REPLY
  _am_str "$s"; s=$REPLY
  _am_str "$desc"; desc=$REPLY
  local grant="${CLI_GRANT[$name]:-write}" wif="" stability=experimental
  [[ -z "${CLI_STABLE[$name]:-}" ]] || stability=stable
  [[ -z "${CLI_WRITE_IF[$name]:-}" ]] || { _am_opt_param "--${CLI_WRITE_IF[$name]}"; wif=",\"x-anfs-write-if\":\"$REPLY\""; }
  # refused in a job's sandbox (cli_cmd --host, --bus; anfs-dvzsb)
  [[ -z "${CLI_HOST[$name]:-}" ]] || wif+=",\"x-anfs-host\":\"${CLI_HOST[$name]}\""
  # kept by the stores' versions (cli_cmd --cache store)
  [[ -z "${CLI_CACHE[$name]:-}" ]] || wif+=",\"x-anfs-cache\":\"${CLI_CACHE[$name]}\""
  # the most seconds a call may ask for (cli_cmd --timeout)
  [[ -z "${CLI_TIMEOUT[$name]:-}" ]] || wif+=",\"x-anfs-timeout\":${CLI_TIMEOUT[$name]}"
  _am_str "$name"
  REPLY="{\"name\":$mname,\"summary\":$s,\"description\":$desc,\"paramStructure\":\"by-name\",\"params\":[$params],\"result\":{\"name\":\"result\",\"schema\":$result},\"x-anfs-command\":$REPLY,\"x-anfs-aliases\":[$aliases],\"x-anfs-grant\":\"$grant\"$wif,\"x-anfs-stability\":\"$stability\"}"
}

# <tool> __schema: the tool's methods, one JSON object on one line
cli_methods() {
  local i out="" n
  local -A summary=()
  [[ -n "$CLI_VERSION" ]] || cli_package_version 2>/dev/null || true
  for i in "${!CLI_NAMES[@]}"; do summary[${CLI_NAMES[$i]}]="${CLI_SUMMARIES[$i]}"; done
  _am_commands
  for n in "${_AM_CMDS[@]}"; do
    _am_method "$n" "${summary[$n]:-}"
    out+="${out:+,}$REPLY"
  done
  local tool version tsum tdesc
  _am_str "$CLI_TOOL"; tool=$REPLY
  _am_str "${CLI_VERSION:-unknown}"; version=$REPLY
  _cli_description
  tdesc="$REPLY"
  _am_str "${tdesc%%$'\n'*}"; tsum=$REPLY
  if [[ "$tdesc" == *$'\n'* ]]; then
    tdesc="${tdesc#*$'\n'}"
    while [[ "$tdesc" == $'\n'* ]]; do tdesc="${tdesc#$'\n'}"; done
  else
    tdesc=""
  fi
  _am_str "$tdesc"; tdesc=$REPLY
  printf '{"tool":%s,"version":%s,"summary":%s,"description":%s,"methods":[%s]}\n' "$tool" "$version" "$tsum" "$tdesc" "$out"
}

# What __argv prints: ok and the argv, or invalid|unknown and the message
_am_argv_fail() { printf '%s\0%s\0' "$1" "$2"; }

# The declarations __argv reads (cli_method_argv and the _am_ functions it calls), and nothing
# else: rpc.bats's __mapping test holds the list to those functions' bodies. _CLI_LIB says which
# library made them (a caller maps only with the same one).
_AM_ARGV_VARS="CLI_TOOL CLI_NAMES CLI_KIND CLI_FULL CLI_OPTSPEC CLI_OPT_MANY CLI_TABLE CLI_TABLE_KEYS
  CLI_ARGHELP CLI_TABLE_PATTERNS CLI_PASS CLI_GRANT CLI_WRITE_IF CLI_TIMEOUT _CLI_US _CLI_LIB"

# <tool> __mapping: those declarations as bash (declare -p), so a caller that keeps them (anfs rpc,
# by the stamps of what they are made from) answers __argv itself, without starting the tool:
# cli_method_argv run on them, in a subshell of its own, prints what the tool's __argv would
# (anfs-77f675df)
cli_method_mapping() {
  # shellcheck disable=SC2086 # the names
  declare -p $_AM_ARGV_VARS
}

# The value of one param as words for the argv, into _AM_V (an array); fails with the message in
# REPLY. Usage: _am_values <param> <tag> <count> <scalars ok: true|false> <seq ok: true|false>
_am_values() {
  local p="$1" tag="$2" n="$3" scalar="$4" seq="$5" i t
  _AM_V=()
  case "$tag" in
    '!!str'|'!!int'|'!!float')
      $scalar || { REPLY="param '$p' is an array"; return 1; }
      _AM_V=("${_AM_RAW[_AM_I]}")
      _AM_I=$(( _AM_I + 1 ))
      ;;
    '!!seq')
      $seq || { REPLY="param '$p' takes one value, not an array"; return 1; }
      for (( i = 0; i < n; i++ )); do
        t="${_AM_RAW[_AM_I + i]}"
        [[ "$t" == '!!str' || "$t" == '!!int' || "$t" == '!!float' ]] ||
          { REPLY="param '$p' is an array of strings"; return 1; }
      done
      for (( i = 0; i < n; i++ )); do _AM_V+=("${_AM_RAW[_AM_I + n + i]}"); done
      _AM_I=$(( _AM_I + 2 * n ))
      ;;
    *) REPLY="param '$p' is a string$($seq && echo " or an array of them"), not ${tag#!!}"; return 1 ;;
  esac
}

# <tool> __argv <command words...>: the params on stdin as the command's argv (see the top)
cli_method_argv() {
  local name="$*" json f p tag n kind d1 d2 v i first_dash=false found=false start dash_at=""
  local -a opts=() pos=() pass=() vals=()
  local -A given=() at=()
  _am_commands
  for p in "${_AM_CMDS[@]}"; do
    f="${CLI_FULL[$p]:-}"
    [[ "${p//-/_}" == "${name//-/_}" || ( -n "$f" && "${f//-/_}" == "${name//-/_}" ) ]] || continue
    found=true name=$p
    break
  done
  if ! $found; then
    _am_argv_fail unknown "${CLI_TOOL} has no command '${name}'"
    return 0
  fi
  json=$(cat)
  [[ -n "${json//[[:space:]]/}" ]] || json='{}'
  f=$(printf '%s' "$json" | yq -p json -o yaml 'tag' 2>/dev/null) || { _am_argv_fail invalid "params is not JSON"; return 0; }
  case "$f" in
    '!!null') json='{}' ;;
    '!!map') ;;
    *) _am_argv_fail invalid "params is an object, by name (not by position)"; return 0 ;;
  esac
  # key, tag, count (an array's), then an array's tags and its values, or a scalar's value
  mapfile -d '' -t _AM_RAW < <(printf '%s' "$json" | yq -p json -o yaml -0 '. as $p | keys | .[] | . as $k | ($p[$k]) as $v | ($v | tag) as $t | (if $t == "!!seq" then ([$k, $t, ($v | length | tostring)] + [$v[] | tag] + [$v[] | tostring]) else [$k, $t, "0", ($v | tostring)] end) | .[]' 2>/dev/null)
  _am_params "$name"
  _AM_I=0
  while (( _AM_I < ${#_AM_RAW[@]} )); do
    p="${_AM_RAW[_AM_I]}" tag="${_AM_RAW[_AM_I + 1]}" n="${_AM_RAW[_AM_I + 2]}"
    _AM_I=$(( _AM_I + 3 ))
    if [[ -z "${_AM_PK[$p]:-}" ]]; then
      _am_argv_fail invalid "unknown param '$p' (${CLI_TOOL// /.}.${CLI_FULL[$name]:-$name}: ${_AM_P[*]})"
      return 0
    fi
    if [[ "$tag" == '!!null' ]]; then _AM_I=$(( _AM_I + 1 )); continue; fi
    IFS="$_CLI_US" read -r kind d1 d2 <<< "${_AM_PK[$p]}"
    given[$p]=1
    case "$kind" in
      flag|yes)
        [[ "$tag" == '!!bool' ]] || { _am_argv_fail invalid "param '$p' is a boolean"; return 0; }
        v="${_AM_RAW[_AM_I]}"; _AM_I=$(( _AM_I + 1 ))
        [[ "$v" == true ]] || continue
        if [[ "$kind" == yes ]]; then opts+=(-y); else opts+=("$d1"); fi
        ;;
      value)
        _am_values "$p" "$tag" "$n" true "$([[ "$d2" == many ]] && echo true || echo false)" ||
          { _am_argv_fail invalid "$REPLY"; return 0; }
        for v in "${_AM_V[@]}"; do
          if [[ "$d1" == --* ]]; then opts+=("$d1=$v"); else opts+=("$d1" "$v"); fi
        done
        ;;
      filter)
        _am_values "$p" "$tag" "$n" true true || { _am_argv_fail invalid "$REPLY"; return 0; }
        for v in "${_AM_V[@]}"; do opts+=("--$d1=$v"); done
        ;;
      list)
        _am_values "$p" "$tag" "$n" true true || { _am_argv_fail invalid "$REPLY"; return 0; }
        v=$(IFS=,; printf '%s' "${_AM_V[*]}")
        opts+=("--$d1=$v")
        ;;
      passthrough)
        _am_values "$p" "$tag" "$n" false true || { _am_argv_fail invalid "$REPLY"; return 0; }
        pass=("${_AM_V[@]}")
        ;;
      arg)
        _am_values "$p" "$tag" "$n" true "$([[ "$d1" == many ]] && echo true || echo false)" ||
          { _am_argv_fail invalid "$REPLY"; return 0; }
        (( ${#_AM_V[@]} > 0 )) || { _am_argv_fail invalid "param '$p' needs at least one value"; return 0; }
        at[$p]="${#vals[@]} ${#_AM_V[@]}"
        vals+=("${_AM_V[@]}")
        ;;
    esac
  done
  # The arguments in the order declared; none after one left out
  local gap=""
  for p in "${_AM_P[@]}"; do
    IFS="$_CLI_US" read -r kind d1 d2 <<< "${_AM_PK[$p]}"
    [[ "$kind" == arg ]] || continue
    if [[ -z "${given[$p]:-}" ]]; then
      [[ "$d2" != required ]] || { _am_argv_fail invalid "missing param '$p'"; return 0; }
      gap=$p
      continue
    fi
    [[ -z "$gap" ]] || { _am_argv_fail invalid "param '$p' needs '$gap' (the arguments go in order)"; return 0; }
    read -r i n <<< "${at[$p]}"
    start=${#pos[@]}
    for v in "${vals[@]:i:n}"; do
      if [[ "$v" == -* ]] && ! $first_dash; then
        first_dash=true
        # a passthrough command's -- goes before this argument's values (after the first
        # argument's), so what follows is the passed command's: pcm exec s -- wget -qO- url
        [[ -z "${CLI_PASS[$name]:-}" ]] || (( start == 0 )) || dash_at=$start
      fi
      pos+=("$v")
    done
  done
  local grant="${CLI_GRANT[$name]:-write}"
  if [[ "$grant" == read && -n "${CLI_WRITE_IF[$name]:-}" ]]; then
    _am_opt_param "--${CLI_WRITE_IF[$name]}"
    [[ -z "${given[$REPLY]:-}" || " ${opts[*]} " != *" --${CLI_WRITE_IF[$name]} "* ]] || grant=write
  fi
  printf 'ok\0%s\0%s\0' "$grant" "${CLI_TIMEOUT[$name]:-}"
  # shellcheck disable=SC2086 # the command's words
  printf '%s\0' $name
  [[ ${#opts[@]} -eq 0 ]] || printf '%s\0' "${opts[@]}"
  if $first_dash && [[ -z "${CLI_PASS[$name]:-}" ]]; then printf -- '--\0'; fi
  if [[ -n "$dash_at" ]]; then
    printf '%s\0' "${pos[@]:0:dash_at}" -- "${pos[@]:dash_at}"
  elif [[ ${#pos[@]} -gt 0 ]]; then
    printf '%s\0' "${pos[@]}"
  fi
  [[ ${#pass[@]} -eq 0 ]] || printf '%s\0' "${pass[@]}"
}

# <tool> __grant <argv...>: the grant a run of this argv needs (see the top)
cli_grant() {
  local -a words=()
  local a w1 w2 name opt short="" long="" kind help rc=0
  for a in "$@"; do
    [[ "$a" != -- ]] || break
    [[ "$a" == -* ]] || words+=("$a")
  done
  w1="${words[0]:-}" w2="${words[1]:-}"
  if [[ -z "$w1" || "$w1" == help ]]; then printf 'read\0\0'; return 0; fi
  _cli_find "${words[@]}" || rc=$?
  name=$_CLI_NAME
  # the word after a group's (a group in a group: git history)
  w2="${words[_CLI_SHIFT]:-}"
  case "$rc" in
    1) printf 'unknown\0%s\0' "$w1"; return 0 ;;
    2) if [[ -z "$w2" ]]; then printf 'read\0%s\0' "$name"; else printf 'unknown\0%s\0' "$name $w2"; fi; return 0 ;;
  esac
  [[ "${CLI_KIND[$name]:-}" == cmd ]] || { printf 'plumbing\0%s\0' "$name"; return 0; }
  [[ "${CLI_GRANT[$name]:-}" != terminal ]] || { printf 'terminal\0%s\0' "$name"; return 0; }
  if [[ "${CLI_GRANT[$name]:-}" != read ]]; then printf 'write\0%s\0' "$name"; return 0; fi
  opt="${CLI_WRITE_IF[$name]:-}"
  if [[ -n "$opt" ]]; then
    while IFS="$_CLI_US" read -r short long kind help; do
      [[ "$long" == "--$opt" ]] && break
      short="" long=""
    done <<< "${CLI_OPTSPEC[$name]:-}"
    for a in "$@"; do
      [[ "$a" != -- ]] || break
      if [[ "$a" == "--$opt" || "$a" == "--$opt="* ]] ||
        { [[ -n "$short" && "$a" == -[!-]* && "$a" == *"${short#-}"* ]]; }; then
        printf 'write\0%s\0' "$name"; return 0
      fi
    done
  fi
  printf 'read\0%s\0' "$name"
}
