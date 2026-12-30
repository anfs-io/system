#!/usr/bin/env bash
# anfs: the `config` command group — a tool's settings, listed, read and set by the tool itself
#
# Every tool that ships ~/.config/anfs/tools/<tool>/<tool>.env declares the group with one call, among its
# declarations and before cli_standard; the commands are the library's and act on $CLI_TOOL's
# settings (_CLI_SETTINGS when a door's sub-tool names them: anfs ui's are anfs-ui's):
#
#   anfs_config_declare
#
#   <tool> config list [--export]    SETTING VALUE FROM (--json: name, value, from, file); ls
#   <tool> config show NAME          the effective value; 1, nothing printed, when it has none
#   <tool> config update NAME=VALUE...  into <tool>.local.env; typed set (the verbs' short form)
#   <tool> config remove NAME...     out of <tool>.local.env; typed rm
#   anfs config list --all           every installed tool's, with a leading TOOL (key tool)
#
# The files are paths.sh's (anfs_conf_files): <tool>.env, shipped and linked by the package, and
# <tool>.local.env beside it, this machine's. A tool's settings are the names its shipped file
# has a line for, active (NAME=value) or commented (#NAME=value, no space after the #: a prose
# comment is not a setting), and those every other installed layer's copy of the file has, core's
# included, read from the sources (_anfs_config_layers, anfs-qw88: a layer's file replaces core's
# whole and may lack lines core's has); `show` and `update` refuse any other name (64). `list` says,
# one line on stderr, when the linked copy lacks names a lower layer declares. A name only in the
# local file is listed too, FROM local, so a stray line is seen (`unset` takes it away).
#
# FROM, the first that applies:
#   env      exported by the environment the tool started in: set, and not by anfs_load_conf
#            (paths.sh records what it exported in _ANFS_CONF_LOADED). A tool run by another
#            inherits the parent's settings as environment, and then env is what they are.
#   local    a line in <tool>.local.env
#   shipped  an active line in <tool>.env
#   default  the commented line's value: the tool's documented built-in default
#   layer    a lower layer's active line the linked copy lacks: nothing loads it (the loader reads
#            the linked file), so `get` has no value (1) and --export leaves it out
# VALUE is the effective value: a file's with its leading ~ expanded (anfs_conf_expand), as the
# tool gets it. FILE is the file it came from (the shipped one, or the lower layer's, for default
# and layer; none for env).
# anfs's list has ANFS_JOB when it is set (FROM env: never in a file).
#
# `list --all` is anfs's only: anfs, then each directory of $ANFS_CONFIG_HOME/tools holding
# <dir>/<dir>.env (a linked shipped file: an installed tool), and a tool whose
# ANFS_<TOOL>_CONFIG_HOME the environment sets. It reads their files in this one process, for display:
# nothing of the other tool runs.
#
# `set` writes the line in place (or appends it; a missing file is created with a header line),
# single-quoting a value that is not plain; it refuses a single quote in a value (the reader strips
# one pair of quotes and has no escapes), a malformed name, ANFS_JOB and every *_HOME the reader
# ignores (anfs_conf_env_only).
#
# A list's settings (cli.sh's A LIST'S SETTINGS, anfs-0dy7o: <PREFIX>_<COMMAND>_SORT and _COLUMNS,
# one per --table command of the tool's) are settings with no line in the shipped file: `set`
# takes one, its keys checked against the list's (64 for one that is none, naming them), `show`
# reads it, and `list` shows one when it is set (local, or the environment). The file is replaced whole (a temp file beside it, then mv), so a
# reader never sees half of it. Nothing writes the shipped file: it is the package's.
#
# After `set` or `unset` has written the file, a tool that defines anfs_config_changed is called
# with the names given (the tool's own reaction: a harness package's settings rewriting the
# harness's own settings file for one of its variables); its status is the command's.
#
# The cascade is lib/anfs/layers.sh's (anfs-of5oc), each tool's at .<tool>, every tool listed
# merged in one call (one yq): each file is two layers, its commented lines
# below its active ones; the lower layers' files lowest (core's lowest of all), then the linked
# file's, then <tool>.local.env (local), then the environment (env), each name taken from the
# highest that states it. FROM is that layer's kind. The names, their order and the stderr line
# are read without it (completion forks nothing).
#
# Like everything in lib/anfs/ but bash.sh: functions only, no tool's code, the bash floor (5.2).
# Needs paths.sh, log.sh, cli.sh and table.sh; layers.sh, sourced when first needed.

anfs_config_declare() {
  local t="${_CLI_SETTINGS:-$CLI_TOOL}" all=() dir
  dir="~/.config/anfs/tools/$t"
  [[ "$t" != anfs ]] || { all=(--opt "--all: Every public variable of every installed tool's, with CLASS (setting, path, context)"); dir="~/.config/anfs"; }
  cli_group config "Settings in $dir

Settings in $dir: $t.local.env over $t.env (shipped), the environment over both"
  cli_cmd "config list" "Every setting: its value and where it is from

Every setting: its value and where it is from (env, local, shipped,
default)" \
    --opt "--export: As export lines for eval (what is from the environment left out)" \
    "${all[@]}" \
    --table "SETTING:name VALUE:value FROM:from TOOL:tool :file :class :default"
  cli_cmd "config show" "Print a setting's value; exit 1 when it has none" --arg "setting" --result text
  cli_cmd "config update" "Set settings in $t.local.env (NAME=VALUE)" --arg "assignment..." --changes \
    --opt "-n --dry-run: Say what would be set, and where; change nothing"
  cli_cmd "config remove" "Take settings out of $t.local.env" --arg "setting..." --changes \
    --opt "-n --dry-run: Say what would be taken out; change nothing"
}

# --- Reading ----------------------------------------------------------------------------------

# A shipped file's settings, in file order: _CF_S_NAMES, and per name _CF_S_VALUE (as written,
# unquoted), _CF_S_KIND (shipped: an active line; default: a commented one) and _CF_S_FILE. An
# active line wins over a commented one of the same name; otherwise the first line of a name counts.
# With <layer> (<org>/<package>), the file is a lower layer's (_anfs_config_layers): it adds only the
# names no file before it declared, each with _CF_S_LAYER, an active line as kind layer (nothing
# loads it: the loader reads the linked file only). Usage: _anfs_config_shipped <file> [layer]
# Each file read is kept as two layers for _anfs_config_collect: _CF_LF[k] the file, and per class
# (act: its active lines, def: its commented ones) each name's first value, _CF_LV[k.class.name],
# and the class as key and JSON value, \x1f-separated, _CF_LJ[k.class] (the layer's --pairs).
_anfs_config_shipped() {
  local line kind value name file="$1" layer="${2:-}" k cls
  if [[ -z "$layer" ]]; then
    _CF_S_NAMES=() _CF_LF=()
    declare -gA _CF_S_VALUE=() _CF_S_KIND=() _CF_S_FILE=() _CF_S_LAYER=() _CF_LV=() _CF_LJ=()
  fi
  [[ -f "$file" ]] || return 0
  k=${#_CF_LF[@]}
  _CF_LF+=("$file")
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    kind=shipped
    [[ -z "$layer" ]] || kind=layer
    if [[ "$line" == \#* ]]; then
      line="${line#\#}"
      kind=default
    else
      [[ "$line" =~ ^export[[:space:]]+(.*)$ ]] && line="${BASH_REMATCH[1]}"
    fi
    [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    name="${BASH_REMATCH[1]}" value="${BASH_REMATCH[2]}"
    case "$value" in
      \"*\") value="${value#\"}"; value="${value%\"}" ;;
      \'*\') value="${value#\'}"; value="${value%\'}" ;;
    esac
    cls=act
    [[ "$kind" != default ]] || cls=def
    # a lower layer's line for a name a file above it states can never win: no layer value
    if [[ -z "${_CF_LV[$k.$cls.$name]+x}" ]] &&
      [[ -z "$layer" || -z "${_CF_S_KIND[$name]:-}" || "${_CF_S_FILE[$name]}" == "$file" ]]; then
      _CF_LV[$k.$cls.$name]="$value"
      _anfs_config_json "$value"
      _CF_LJ[$k.$cls]+="$name"$'\x1f'"$REPLY"$'\x1f'
    fi
    if [[ -z "${_CF_S_KIND[$name]:-}" ]]; then
      _CF_S_NAMES+=("$name")
      [[ -z "$layer" ]] || _CF_S_LAYER[$name]="$layer"
    elif [[ "${_CF_S_FILE[$name]}" != "$file" || "${_CF_S_KIND[$name]}" != default || "$kind" == default ]]; then
      continue
    fi
    _CF_S_VALUE[$name]="$value" _CF_S_KIND[$name]="$kind" _CF_S_FILE[$name]="$file"
  done < "$file"
}

# A JSON string for <value>, into REPLY (no fork)
_anfs_config_json() {
  local s="$1" out="" c i
  # nothing to escape (most values): as it is
  if [[ "$s" != *[\\\"$'\x01'-$'\x1f']* ]]; then REPLY="\"$s\""; return 0; fi
  s="${s//\\/\\\\}" s="${s//\"/\\\"}" s="${s//$'\t'/\\t}" s="${s//$'\r'/\\r}" s="${s//$'\n'/\\n}"
  if [[ "$s" == *[$'\x01'-$'\x1f']* ]]; then
    for (( i = 0; i < ${#s}; i++ )); do
      c="${s:i:1}"
      if [[ "$c" == [$'\x01'-$'\x1f'] ]]; then printf -v c '\\u%04x' "'$c"; fi
      out+="$c"
    done
    s="$out"
  fi
  REPLY="\"$s\""
}

# A path with . and .. taken out, as written (no link resolved), into REPLY (no fork)
_anfs_config_norm() {
  local part
  local -a parts out=()
  IFS=/ read -ra parts <<< "$1"
  for part in "${parts[@]}"; do
    case "$part" in
      "" | .) ;;
      ..) (( ${#out[@]} == 0 )) || unset 'out[-1]' ;;
      *) out+=("$part") ;;
    esac
  done
  local IFS=/
  REPLY="/${out[*]}"
}

# A tool's settings, every installed layer's (anfs-qw88): the linked <tool>.env first, then the same
# file of each other installed layer of its package, read from the sources: ppm's record
# installed/<org>/<package>.yml says the layer is installed, and the layer's file is in whichever
# of the organisation's checkouts (sources/<org>/<dir>/packages/<package>) has it (one two have is
# no layer: refused, as every lookup refuses it). The tool's own organisation's (core's) last, the
# others by organisation. A
# layer's file replaces core's whole when linked and may lack lines core's has; the names it lacks
# are still settings (set, get, list), so what a tool declares does not depend on how current the
# person's copy is. Precedence is the loader's (anfs_load_conf), unchanged. A shipped file that is
# no link into the sources (protected, or a test's) is its own only.
# Into _CF_S_* (_anfs_config_shipped). Usage: _anfs_config_layers <shipped file>
_anfs_config_layers() {
  local shipped="$1" target rel linked pkg rec org core="" f own
  local -a lower=() fs=()
  local -A file_of=()
  _CF_S_LINKED=""
  _anfs_config_shipped "$shipped"
  [[ -L "$shipped" ]] || return 0
  _anfs_config_target "$shipped"; _anfs_config_norm "$REPLY"; target="$REPLY"
  _anfs_config_norm "$_ANFS_SOURCES_DIR"
  # sources/<org>/<source dir>/packages/<pkg>/home/...: the layer <org>/<pkg>
  [[ "$target" == "$REPLY"/*/*/packages/*/home/* ]] || return 0
  rel="${target#"$REPLY"/}"
  linked="${rel%%/*}" rel="${rel#*/packages/}"
  pkg="${rel%%/*}" rel="${rel#*/}"
  # the tool's own organisation: the kernel's (sources/<org>/kernel)
  own="${_ANFS_CORE_DIR%/*}" own="${own##*/}"
  # the organisations that have it installed (ppm's to say: lib/ppm/installed.sh)
  declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"
  ppm_installed_names "$pkg"
  for rec in $REPLY; do
    org="${rec%%/*}"
    [[ "$org" != "$linked" ]] || continue
    fs=()
    for f in "$_ANFS_SOURCES_DIR/$org"/*/packages/"$pkg/$rel"; do [[ ! -f "$f" ]] || fs+=("$f"); done
    [[ ${#fs[@]} -eq 1 ]] || continue
    file_of[$org]="${fs[0]}"
    if [[ "$org" == "$own" ]]; then core="$org"; else lower+=("$org"); fi
  done
  [[ -z "$core" ]] || lower+=("$core")
  for org in "${lower[@]}"; do
    _anfs_config_shipped "${file_of[$org]}" "$org/$pkg"
  done
  _CF_S_LINKED="$linked/$pkg"
}

# One line on stderr when the linked file lacks names a lower layer declares (after
# _anfs_config_layers): which layer's, and which names. Not an error: they are listed from there.
_anfs_config_lacking() {
  local name shipped="$1" layer
  local -A by=()
  local -a order=()
  for name in "${_CF_S_NAMES[@]}"; do
    layer="${_CF_S_LAYER[$name]:-}"
    [[ -n "$layer" ]] && ! anfs_conf_env_only "$name" || continue
    [[ -n "${by[$layer]+x}" ]] || order+=("$layer")
    by[$layer]+="${by[$layer]:+ }$name"
  done
  (( ${#order[@]} )) || return 0
  local msg=""
  for layer in "${order[@]}"; do msg+="${msg:+; }$layer declares: ${by[$layer]}"; done
  anfs_note "$(anfs_display "$shipped") ($_CF_S_LINKED) lacks settings $msg (listed from there)"
}

# True when <name> came from the environment the tool started in: exported, and not by the loader
_anfs_config_from_env() {
  [[ -v $1 ]] || return 1
  local attrs="${!1@a}"
  [[ "$attrs" == *x* ]] || return 1
  [[ " $_ANFS_CONF_LOADED " != *" $1 "* ]]
}

# One tool's rows into _CF_NAMES, _CF_VALUES, _CF_FROM, _CF_FILES, _CF_DECLARED (1: in the
# shipped file, or anfs's ANFS_JOB). Each tool's layers sit at .<tool> (layer <tool>:<name>), so
# several tools merge in one call (one yq for them all: list --all): <mode> add only adds the
# tool's layers; read only reads a merge that has them; none does both.
# Usage: _anfs_config_collect <tool> [add|read]
_anfs_config_collect() {
  local tool="$1" mode="${2:-}" dir shipped local_file name i k lname j je from cls at
  local -a names=()
  local -A lv=()
  _CF_NAMES=() _CF_VALUES=() _CF_FROM=() _CF_FILES=() _CF_DECLARED=()
  _anfs_conf_dir "$tool"; dir="$REPLY"
  _anfs_conf_shipped "$dir" "$tool"; shipped="$REPLY" local_file="$dir/$tool.local.env"
  if [[ "$mode" == read && -n "${_CF_SAVED[$tool]:-}" ]]; then
    # what the add pass read (the files are read once a run)
    eval "${_CF_SAVED[$tool]}"
  else
    _anfs_config_layers "$shipped"
    names=("${_CF_S_NAMES[@]}")
    _anfs_conf_parse "$local_file"
    for i in "${!_ANFS_CONF_NAMES[@]}"; do
      name="${_ANFS_CONF_NAMES[$i]}"
      [[ -z "${lv[$name]+x}" ]] || continue
      lv[$name]="${_ANFS_CONF_VALUES[$i]}"
      [[ -n "${_CF_S_KIND[$name]:-}" ]] || names+=("$name")
    done
    # this tool's lists' settings the environment sets (a local line is in names already)
    if [[ "$tool" == "${_CLI_SETTINGS:-$CLI_TOOL}" ]]; then
      local c w
      for c in "${!CLI_TABLE[@]}"; do
        for w in SORT COLUMNS; do
          cli_list_setting_name "$c" "$w"
          if [[ -z "${lv[$REPLY]+x}" && -z "${_CF_S_KIND[$REPLY]:-}" ]] && _anfs_config_from_env "$REPLY"; then
            names+=("$REPLY")
          fi
        done
      done
    fi
    if [[ "$mode" == add ]]; then
      local g
      g="${_CF_S_NAMES[@]@A};${_CF_S_VALUE[@]@A};${_CF_S_KIND[@]@A};${_CF_S_FILE[@]@A};${_CF_S_LAYER[@]@A};${_CF_LF[@]@A};${_CF_LV[@]@A};${_CF_LJ[@]@A}"
      _CF_SAVED[$tool]="${g//declare -/declare -g};${_CF_S_LINKED@A};${names[@]@A};${lv[@]@A}"
    fi
  fi
  # the layers, lowest first: each file's commented lines (default), then its active ones (layer
  # for a lower layer's file, shipped for the linked one), core's file lowest; local; env
  declare -F anfs_layers_reset >/dev/null || source "${BASH_SOURCE[0]%/*}/layers.sh"
  anfs_layers_key "$tool"; at="$REPLY"
  if [[ "$mode" != read ]]; then
    [[ "$mode" == add ]] || anfs_layers_reset
    local -a pl=() pe=()
    for (( k = ${#_CF_LF[@]} - 1; k >= 0; k-- )); do
      if [[ -n "${_CF_LJ[$k.def]:-}" ]]; then
        IFS=$'\x1f' read -ra pl <<< "${_CF_LJ[$k.def]%$'\x1f'}"
        anfs_layers_add "$tool:default.$k" --pairs pl --file "${_CF_LF[$k]}" --at "$at"
      fi
      lname="layer.$k"
      (( k )) || lname=shipped.0
      if [[ -n "${_CF_LJ[$k.act]:-}" ]]; then
        IFS=$'\x1f' read -ra pl <<< "${_CF_LJ[$k.act]%$'\x1f'}"
        anfs_layers_add "$tool:$lname" --pairs pl --file "${_CF_LF[$k]}" --at "$at"
      fi
    done
    pl=()
    for name in "${names[@]}"; do
      anfs_conf_env_only "$name" && continue   # the loader ignores such a line
      if [[ -n "${lv[$name]+x}" ]]; then _anfs_config_json "${lv[$name]}"; pl+=("$name" "$REPLY"); fi
      if _anfs_config_from_env "$name"; then _anfs_config_json "${!name}"; pe+=("$name" "$REPLY"); fi
    done
    (( ${#pl[@]} == 0 )) || anfs_layers_add "$tool:local" --pairs pl --file "$local_file" --at "$at"
    (( ${#pe[@]} == 0 )) || anfs_layers_add "$tool:env" --pairs pe --at "$at"
    [[ "$mode" != add ]] || return 0
    anfs_layers_merge || anfs_die "$tool's settings: $ANFS_LAYERS_ERR"
  fi
  for name in "${names[@]}"; do
    anfs_conf_env_only "$name" && continue
    _CF_NAMES+=("$name")
    if [[ -n "${_CF_S_KIND[$name]:-}" ]]; then _CF_DECLARED+=(1)
    elif [[ "$tool" == "${_CLI_SETTINGS:-$CLI_TOOL}" ]] && cli_list_setting "$name"; then _CF_DECLARED+=(1)
    else _CF_DECLARED+=(""); fi
    anfs_layers_get "$at.$name" || anfs_die "$tool's settings: no layer states $name"
    from="${_ANFS_LAYERS_FROM#"$tool:"}"
    k="${from##*.}" from="${from%.*}"
    case "$from" in
      env) _CF_VALUES+=("${!name}") _CF_FROM+=(env) _CF_FILES+=("") ;;
      local)
        anfs_conf_expand "${lv[$name]}"
        _CF_VALUES+=("$REPLY") _CF_FROM+=(local) _CF_FILES+=("$local_file") ;;
      *)
        [[ "$from" == default ]] && cls=def || cls=act
        anfs_conf_expand "${_CF_LV[$k.$cls.$name]}"
        _CF_VALUES+=("$REPLY") _CF_FROM+=("$from") _CF_FILES+=("${_CF_LF[$k]}") ;;
    esac
  done
  # The job switch: shown, never read from a file (units/config.md, decision 3)
  if [[ "$tool" == anfs ]] && [[ -v ANFS_JOB ]]; then
    _CF_NAMES+=(ANFS_JOB) _CF_VALUES+=("$ANFS_JOB") _CF_FROM+=(env) _CF_FILES+=("") _CF_DECLARED+=(1)
  fi
}

# One row per setting a tool has: name, value, from, file. Usage: anfs_config_rows <tool>
anfs_config_rows() {
  local i
  _anfs_config_collect "$1"
  for i in "${!_CF_NAMES[@]}"; do
    anfs_row "${_CF_NAMES[$i]}" "${_CF_VALUES[$i]}" "${_CF_FROM[$i]}" "${_CF_FILES[$i]}"
  done
}

# The tools `list --all` shows, one per line: anfs, then each installed tool by name
_anfs_config_tools() {
  local d t v dir
  local -A seen=([anfs]=1)
  local -a more=()
  echo anfs
  local -a dirs=("$ANFS_CONFIG_HOME/tools"/*/)
  # (and the package root's .config: a tool installed there ships its file there, paths.sh)
  [[ "${ANFS_PACKAGE_ROOT:-$HOME}" == "$HOME" ]] || dirs+=("$ANFS_PACKAGE_ROOT/.config/anfs/tools"/*/)
  for d in "${dirs[@]}"; do
    t="${d%/}" t="${t##*/}"
    [[ -f "$d$t.env" && -z "${seen[$t]:-}" ]] || continue
    seen[$t]=1 more+=("$t")
  done
  # a tool whose files the environment moved elsewhere
  while IFS= read -r v; do
    [[ "$v" == ANFS_?*_CONFIG_HOME ]] || continue
    t="${v#ANFS_}" t="${t%_CONFIG_HOME}" t="${t,,}"
    dir="${!v}"
    [[ -f "$dir/$t.env" ]] || { t="${t//_/-}"; [[ -f "$dir/$t.env" ]] || { t="anfs-$t"; [[ -f "$dir/$t.env" ]] || continue; }; }
    [[ -z "${seen[$t]:-}" ]] || continue
    seen[$t]=1 more+=("$t")
  done < <(compgen -e)
  for t in "${more[@]}"; do
    _anfs_conf_dir "$t"
    _anfs_conf_shipped "$REPLY" "$t"
    [[ -f "$REPLY" ]] && echo "$t"
  done | LC_ALL=C sort
}

# A value as one shell word: 'value', a ' as '\''
_anfs_config_sq() {
  REPLY="'${1//\'/\'\\\'\'}'"
}

# --- The commands -------------------------------------------------------------------------------

# What each link of <file>... reads, one readlink for them all, into _CF_LINK (what
# _anfs_config_target reads instead of a readlink a file); nothing when the answer does not line up
declare -gA _CF_LINK=()
_anfs_config_links() {
  local f
  local -a ls=() out=()
  for f in "$@"; do [[ ! -L "$f" || -n "${_CF_LINK[$f]+x}" ]] || ls+=("$f"); done
  (( ${#ls[@]} )) || return 0
  mapfile -t out < <(readlink -- "${ls[@]}" 2>/dev/null)
  (( ${#out[@]} == ${#ls[@]} )) || return 0
  for f in "${!ls[@]}"; do _CF_LINK[${ls[$f]}]="${out[$f]}"; done
}

# Every tool's layers merged in one call (each at .<tool>), for _anfs_config_collect <tool> read
declare -gA _CF_SAVED=()
_anfs_config_merge_all() {
  local t
  local -a shipped=()
  declare -F anfs_layers_reset >/dev/null || source "${BASH_SOURCE[0]%/*}/layers.sh"
  anfs_layers_reset
  _CF_SAVED=()
  for t in "$@"; do _anfs_conf_dir "$t"; _anfs_conf_shipped "$REPLY" "$t"; shipped+=("$REPLY"); done
  _anfs_config_links "${shipped[@]}"
  for t in "$@"; do _anfs_config_collect "$t" add; done
  anfs_layers_merge || anfs_die "settings: $ANFS_LAYERS_ERR"
}

cmd_config_list() {
  local export="${CLI_OPT[export]:-false}" all="${CLI_OPT[all]:-false}" t i
  local -a tools=("${_CLI_SETTINGS:-$CLI_TOOL}")
  if $all; then mapfile -t tools < <(_anfs_config_tools); fi
  _anfs_config_merge_all "${tools[@]}"
  if $export; then
    for t in "${tools[@]}"; do
      _anfs_config_collect "$t" read
      for i in "${!_CF_NAMES[@]}"; do
        [[ "${_CF_FROM[$i]}" != env && "${_CF_FROM[$i]}" != layer ]] || continue
        # an empty default sets nothing: the tool's own default is the same, and unset stays unset
        [[ "${_CF_FROM[$i]}" != default || -n "${_CF_VALUES[$i]}" ]] || continue
        _anfs_config_sq "${_CF_VALUES[$i]}"
        printf 'export %s=%s\n' "${_CF_NAMES[$i]}" "$REPLY"
      done
    done
    return 0
  fi
  # on a terminal, a long value is what is cut to the width (the last column, TOOL, is short)
  local _ANFS_TABLE_FLEX="${_ANFS_TABLE_FLEX:-VALUE}" shipped n b v from
  # --all: every public variable (anfs-5q0ek Q15), its class a column of the text (--json has
  # every key as it is)
  ! $all || [[ -n "${CLI_COLUMNS:-}" ]] || anfs_json_on || local CLI_COLUMNS=name,class,value,from,tool
  for t in "${tools[@]}"; do
    _anfs_config_collect "$t" read
    _anfs_conf_dir "$t"; _anfs_conf_shipped "$REPLY" "$t"; shipped="$REPLY"; _anfs_config_lacking "$shipped"
    for i in "${!_CF_NAMES[@]}"; do
      anfs_row "${_CF_NAMES[$i]}" "${_CF_VALUES[$i]}" "${_CF_FROM[$i]}" "$t" "${_CF_FILES[$i]}" setting "${_CF_S_VALUE[${_CF_NAMES[$i]}]:-}"
    done
    $all || continue
    # its directories, the paths register's (anfs_tool_paths): the environment's, else the register's
    anfs_tool_prefix "$t"
    if [[ "$t" == anfs ]]; then
      for b in config data state cache lib; do
        n="ANFS_${b^^}_HOME"
        if [[ -n "${!n:-}" ]]; then from=env v="${!n}"; else from=register; anfs_base_dir "$b"; v="$REPLY"; fi
        anfs_row "$n" "$v" "$from" "$t" "" path ""
      done
    else
      for b in config data state cache lib; do
        n="${REPLY}_${b^^}_HOME"
        if [[ -n "${!n:-}" ]]; then from=env v="${!n}"
        else from=register; anfs_path_reply tool "$b" "tool=$t" 2>/dev/null || continue; v="$REPLY"; anfs_tool_prefix "$t"
        fi
        anfs_row "$n" "$v" "$from" "$t" "" path ""
      done
    fi
    # its context values: set for one run, by whoever runs it (the environment's, or none)
    declare -F anfs_tool_context_settings >/dev/null || source "${BASH_SOURCE[0]%/*}/tool.sh"
    while IFS= read -r n; do
      [[ -n "$n" ]] || continue
      if [[ -n "${!n+x}" ]]; then anfs_row "$n" "${!n}" env "$t" "" context ""
      else anfs_row "$n" "" unset "$t" "" context ""
      fi
    done < <(anfs_tool_context_settings "$shipped")
  done | anfs_table
}

# A usage error of the config group, as `<tool> config: <message>`, exit 64
_anfs_config_refuse() {
  local CLI_TOOL="$CLI_TOOL config"
  anfs_fail 64 "$@"
}

# The index of a declared setting in _CF_NAMES (after _anfs_config_collect), into REPLY; refused
# (64) when the tool does not declare it
_anfs_config_declared() {
  local i
  for i in "${!_CF_NAMES[@]}"; do
    [[ "${_CF_NAMES[$i]}" == "$1" && -n "${_CF_DECLARED[$i]}" ]] || continue
    REPLY="$i"
    return 0
  done
  _anfs_config_refuse "$1 is not a $CLI_TOOL setting ($CLI_TOOL config list)"
}

# Whether <name> is a list's setting of the running tool's (cli.sh's cli_list_setting), its command
# in REPLY
_anfs_config_list_setting() {
  [[ "${_CLI_SETTINGS:-$CLI_TOOL}" == "$CLI_TOOL" ]] || return 1
  cli_list_setting "$1"
}

# Whether <name> is among the collected settings (_anfs_config_collect)
_anfs_config_has() {
  local n
  for n in "${_CF_NAMES[@]}"; do [[ "$n" != "$1" ]] || return 0; done
  return 1
}

# A list's setting's <value>, its keys the list's (--sort's or --columns'): refused (64) naming
# the key that is none and the list's keys. Empty is no setting's order: allowed
_anfs_config_list_value() {
  local cmd
  _anfs_config_list_setting "$1"; cmd="$REPLY"
  [[ -n "$2" ]] || return 0
  _cli_table_keylist "$cmd" "${_CLI_LS_WHAT,,}" "$2" "$1" ||
    _anfs_config_refuse "$1: no key '$REPLY' ($CLI_TOOL $cmd's: ${CLI_TABLE_KEYS[$cmd]//\[\]/})"
}

cmd_config_show() {
  _anfs_config_collect "${_CLI_SETTINGS:-$CLI_TOOL}"
  if [[ "$1" == ANFS_JOB && "$CLI_TOOL" == anfs ]] && ! [[ -v ANFS_JOB ]]; then return 1; fi
  # a list's setting not set: no value
  if _anfs_config_list_setting "$1" && ! _anfs_config_has "$1"; then return 1; fi
  _anfs_config_declared "$1"
  # a documented default that is empty is no value; a lower layer's active line is none either
  [[ "${_CF_FROM[$REPLY]}" != layer ]] || return 1
  [[ "${_CF_FROM[$REPLY]}" != default || -n "${_CF_VALUES[$REPLY]}" ]] || return 1
  printf '%s\n' "${_CF_VALUES[$REPLY]}"
}

# Refuse what no settings file may hold
_anfs_config_settable() {
  [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || _anfs_config_refuse "'$1' is not a setting's name"
  [[ "$1" != ANFS_JOB ]] ||
    _anfs_config_refuse "ANFS_JOB is read from the environment only: ANFS_JOB=<job> <tool> ... runs a job's tools"
  ! anfs_conf_env_only "$1" ||
    _anfs_config_refuse "$1 is read from the environment only: it says where the files are"
}

# The local file a write goes to, through a link to it, into REPLY
_anfs_config_target() {
  local file="$1" dir link
  while [[ -L "$file" ]]; do
    dir="${file%/*}"
    if [[ -n "${_CF_LINK[$file]+x}" ]]; then link="${_CF_LINK[$file]}"; else link=$(readlink -- "$file"); fi
    [[ "$link" == /* ]] || link="$dir/$link"
    file="$link"
  done
  REPLY="$file"
}

# Rewrite <file>: each name in _CF_SET (name -> its line, or "" to drop it) replaces its first
# active line, later ones dropped; a name with a line and none in the file is appended, in
# _CF_ORDER. Names found go into _CF_FOUND. Atomic: a temp file beside it, then mv.
# Usage: _anfs_config_write <file> <header for a new file>
_anfs_config_write() {
  local file="$1" header="$2" dir line trimmed name tmp
  local -a out=()
  _CF_FOUND=()
  _anfs_config_target "$file"; file="$REPLY"
  dir="${file%/*}"
  mkdir -p "$dir"
  if [[ -f "$file" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      trimmed="${line#"${line%%[![:space:]]*}"}"
      [[ "$trimmed" =~ ^export[[:space:]]+(.*)$ ]] && trimmed="${BASH_REMATCH[1]}"
      if [[ "$trimmed" =~ ^([A-Za-z_][A-Za-z0-9_]*)= && -n "${_CF_SET[${BASH_REMATCH[1]}]+x}" ]]; then
        name="${BASH_REMATCH[1]}"
        if [[ -z "${_CF_FOUND[$name]:-}" ]]; then
          _CF_FOUND[$name]=1
          [[ -z "${_CF_SET[$name]}" ]] || out+=("${_CF_SET[$name]}")
        fi
        continue
      fi
      out+=("$line")
    done < "$file"
  else
    out+=("$header")
  fi
  for name in "${_CF_ORDER[@]}"; do
    [[ -n "${_CF_FOUND[$name]:-}" || -z "${_CF_SET[$name]}" ]] || out+=("${_CF_SET[$name]}")
  done
  tmp=$(mktemp "$dir/.${file##*/}.XXXXXX") || anfs_die "cannot write in $(anfs_display "$dir")"
  if [[ -f "$file" ]]; then
    cp -p -- "$file" "$tmp"
  else
    chmod "$(printf '%o' $(( 0666 & ~0$(umask) )))" "$tmp"
  fi
  if ! { printf '%s\n' "${out[@]}" > "$tmp" && mv -f -- "$tmp" "$file"; }; then
    rm -f -- "$tmp"
    anfs_die "could not write $(anfs_display "$file")"
  fi
}

cmd_config_update() {
  local arg name value file shown i
  local -a names=() values=()
  declare -gA _CF_SET=() _CF_FOUND=()
  _CF_ORDER=()
  _anfs_config_collect "${_CLI_SETTINGS:-$CLI_TOOL}"
  for arg in "$@"; do
    [[ "$arg" == *=* ]] || _anfs_config_refuse "'$arg' is not NAME=VALUE"
    name="${arg%%=*}" value="${arg#*=}"
    _anfs_config_settable "$name"
    if _anfs_config_list_setting "$name"; then _anfs_config_list_value "$name" "$value"
    else _anfs_config_declared "$name"
    fi
    [[ "$value" != *\'* ]] ||
      _anfs_config_refuse "$name: a value cannot hold a single quote (the file has no escapes)"
    [[ "$value" != *$'\n'* ]] || _anfs_config_refuse "$name: a value is one line"
    if [[ -z "$value" || "$value" =~ ^[A-Za-z0-9_./:@%+,=~-]+$ ]]; then
      _CF_SET[$name]="$name=$value"
    else
      _CF_SET[$name]="$name='$value'"
    fi
    [[ -n "${_CF_FOUND[$name]:-}" ]] || _CF_ORDER+=("$name")
    _CF_FOUND[$name]=1
    names+=("$name") values+=("$value")
  done
  _anfs_conf_dir "${_CLI_SETTINGS:-$CLI_TOOL}"; file="$REPLY/${_CLI_SETTINGS:-$CLI_TOOL}.local.env"
  if ${CLI_OPT[dry-run]:-false}; then
    shown=$(anfs_display "$file")
    for i in "${!names[@]}"; do anfs_item "${names[$i]}" "would set" "${values[$i]} ($shown)"; done
    return 0
  fi
  _anfs_config_write "$file" "# ${_CLI_SETTINGS:-$CLI_TOOL} settings for this machine ($CLI_TOOL config update and remove write here; the defaults are in ${_CLI_SETTINGS:-$CLI_TOOL}.env)"
  shown=$(anfs_display "$file")
  for i in "${!names[@]}"; do
    name="${names[$i]}"
    if _anfs_config_from_env "$name"; then
      anfs_warn "$name is set in the environment (${!name}), which wins over ${file##*/}"
    fi
    if anfs_json_on; then anfs_result name "$name" value "${values[$i]}" file "$file"
    else anfs_info "$name=${values[$i]} ($shown)"
    fi
  done
  ! declare -F anfs_config_changed >/dev/null || anfs_config_changed "${names[@]}"
}

cmd_config_remove() {
  local name file shown i known
  declare -gA _CF_SET=() _CF_FOUND=()
  _CF_ORDER=()
  _anfs_config_collect "${_CLI_SETTINGS:-$CLI_TOOL}"
  _anfs_conf_dir "${_CLI_SETTINGS:-$CLI_TOOL}"; file="$REPLY/${_CLI_SETTINGS:-$CLI_TOOL}.local.env"
  _anfs_conf_parse "$file"
  for name in "$@"; do
    [[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || _anfs_config_refuse "'$name' is not a setting's name"
    # a declared name, or any line of the local file (a stray one, or one the loader ignores)
    known=""
    for i in "${!_ANFS_CONF_NAMES[@]}"; do
      [[ "${_ANFS_CONF_NAMES[$i]}" != "$name" ]] || known=1
    done
    [[ -n "$known" ]] || _anfs_config_declared "$name"
    _CF_SET[$name]=""
  done
  shown=$(anfs_display "$file")
  if ${CLI_OPT[dry-run]:-false}; then
    for name in "$@"; do
      known=""
      for i in "${!_ANFS_CONF_NAMES[@]}"; do [[ "${_ANFS_CONF_NAMES[$i]}" != "$name" ]] || known=1; done
      if [[ -n "$known" ]]; then anfs_item "$name" "would remove" "($shown)"
      else anfs_item "$name" "would skip" "not in $shown"; fi
    done
    return 0
  fi
  if [[ -f "$file" ]]; then
    _anfs_config_write "$file" ""
  fi
  for name in "$@"; do
    if [[ -n "${_CF_FOUND[$name]:-}" ]]; then
      if anfs_json_on; then anfs_result name "$name" removed? true file "$file"
      else anfs_info "$name removed ($shown)"
      fi
    else
      if anfs_json_on; then anfs_result name "$name" removed? false file "$file"
      else anfs_info "$name is not in $shown: nothing to remove"
      fi
    fi
  done
  ! declare -F anfs_config_changed >/dev/null || anfs_config_changed "$@"
}

# --- Completion: the shipped files read, no fork -------------------------------------------------

# The settings the tool declares, each followed by <suffix>
_anfs_config_complete() {
  local name
  _anfs_conf_dir "${_CLI_SETTINGS:-$CLI_TOOL}"
  _anfs_conf_shipped "$REPLY" "${_CLI_SETTINGS:-$CLI_TOOL}"
  _anfs_config_layers "$REPLY"
  for name in "${_CF_S_NAMES[@]}"; do
    anfs_conf_env_only "$name" || printf '%s%s\n' "$name" "$1"
  done
}
complete_setting() { _anfs_config_complete ""; }
complete_assignment() { _anfs_config_complete "="; }
