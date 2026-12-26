#!/usr/bin/env bash
# anfs: space sections, the contract by which a new space's space.yml is made (anfs-01amm)
#
# A package that reads a part of space.yml owns a block of it, keyed by the package's name (psm:,
# dsm:, agm:, anfsd:, telemetry:...; anfs-98gdy): the block is its section, the package its
# contributor. `wsm create` calls every declared contributor for its block, merges what they return,
# validates it against the composed schema and writes the file once; wsm never names them (the
# layering rule). The same calls are the ui's wizard's (anfs-5993) over RPC: a read that returns
# the questions and defaults, a write that takes answers. The space's own keys (id, repositories,
# sections) and wsm: are wsm's.
#
# Declared, as the kinds are (anfs-x11ls), in the package.yml of the package:
#
#   meta:
#     section:
#       schema: section.schema.yml   # its block's schema, relative to the package's directory
#       command: true                # its command gives the block's default and questions
#
# The schema is JSON Schema (draft 2020-12) in YAML, the part wsm's space.yml schema reads; its
# top-level title is the block's one-line comment, written above it (`# psm: <title>`), and its
# properties are in the order the block's keys are written. wsm composes it into space.yml's schema
# at properties.<package> (`wsm validate` checks the block against it; a block whose package is
# not installed is a warning, kept). A package that says command: true, and links its command
# (.local/bin/<package>), has a `section` command (anfs_section_declare, below): it also gives the
# block's default and questions to wsm create. One without (anfsd, cxm, hrm, pcm, pmm, rsm,
# telemetry) declares the schema alone, whatever command it has: nothing is asked of it, and wsm
# create leaves its block out.
#
# The installed packages' declarations are `ppm list --meta section --json`'s, cached in
# $ANFS_STATE_HOME/sections/declared (block<TAB>tool<TAB>package<TAB>schema; tool - for none) and
# made again when ppm's tracker or a source's package.yml has changed since (a pull changes a
# linked package's declaration). One package owns a block: two installed packages of one name
# declaring one are a conflict, refused.
#
# The contributor's side. The tool sources this library, declares the command and defines three
# functions:
#
#   anfs_section_declare             cli_cmd "section show", with the contract's options (before
#                                    cli_standard)
#   section_default                  print its built-in default, JSON (null: the block is left out)
#   section_questions                print its questions, a JSON array; ANFS_SECTION_DEFAULT is the
#                                    default in force (the cascade's, else the built-in one: the
#                                    block, a map, or null) and ANFS_SECTION_SPACE the new space's id
#   section_value <answers>          print the block from the answers (a JSON object, a question's
#                                    id to its answer), JSON: a map; null leaves it out
#
# A question: {"id", "prompt", "type": input|confirm|select|multi, "default", "help"?,
# "choices"?: [{"value", "label"?}], "when"?: {<id>: <answer>}} (asked only when an earlier answer
# is that). Answers are strings; multi's a list of strings; confirm's yes or no. The functions
# never read stdin (the person's answers to every tool come down one terminal) and write nothing.
#
#   <tool> section [--space ID] [--defaults JSON] [--answers JSON] [--questions] [-i]
#     --questions: {"key", "tool", "questions", "default"}: what would be asked, and the block the
#     defaults make (a read). Otherwise {"key", "value"}: from --answers (a question left out takes
#     its default), or, with -i, asked at the terminal (on stderr), the defaults offered. key is the
#     block (the package's name). It writes nothing, so it is a read either way: the write is
#     `wsm create --answers`.
#
# The caller's side (wsm create, wsm validate, wsm migrate; nothing in it names a package):
#
#   anfs_sections_load              the installed declarations: ANFS_SECTION_KEYS (the blocks,
#                                   sorted), ANFS_SECTION_TOOL ("" when the package has no command),
#                                   ANFS_SECTION_PKG and ANFS_SECTION_SCHEMA (absolute) by block; 1
#                                   and ANFS_SECTIONS_ERR on a conflict
#   anfs_sections_known             every package of the sources that declares a block, installed
#                                   or not (`ppm list --meta section --all`, not cached):
#                                   ANFS_SECTION_KNOWN (block -> schema), for its comment
#   anfs_section_comment <block>    the block's one-line comment (its schema's title) into REPLY:
#                                   the installed package's, else a known one's; "" none
#   anfs_sections_cascade <org> [<space.yml>...]
#                                   the defaults for a new space: the sections: map (by block) of
#                                   the machine (machine.yml), the organisation (organization.yml),
#                                   then each ancestor's space.yml, root first (layers.sh, anfs-5pzvj)
#   anfs_sections_default <block>   the cascade's value into REPLY (null when none states it) and
#                                   its layer into ANFS_LAYERS_FROM
#   anfs_section_call <block> <arg>...  run the block's tool: <tool> section <arg>...; its JSON
#                                   into REPLY, its "key" checked to be the block. 1 and
#                                   ANFS_SECTIONS_ERR when it failed
#
# Functions only, safe under `set -euo pipefail`, the bash floor; needs yq, paths.sh, and cli.sh
# on the contributor's side. Tests: packages/core/tests/sections.bats.

ANFS_SECTIONS_ERR=""
declare -ga ANFS_SECTION_KEYS=()
declare -gA ANFS_SECTION_TOOL=() ANFS_SECTION_PKG=() ANFS_SECTION_SCHEMA=() ANFS_SECTION_KNOWN=()

# --- the caller's side -------------------------------------------------------------------------

# A package's meta.section as ppm gives it (value: the map, as JSON) into $s, kept when it names
# a schema (a map with schema:, a path with no blank or quote)
_ANFS_SECTIONS_DECL='(.value // "" | from_json) as $s | select($s | tag == "!!map")
  | select(($s.schema // "") | test("^[^\"\t\n ]+$"))'

# Write the cache from ppm: one line per block an installed package declares, its tool the
# package's own command when it says that command gives the block (command: true) and the package
# links it (.local/bin/<name>: ppm_installed_bins), else -
_anfs_sections_build() {
  local cache="$1" json bins lines want pkg val dir cmd name tool schema tmp
  local -A owner=()
  [[ -x "$ANFS_DISTRO_BIN/ppm" ]] || return 1
  json=$(ANFS_LOG=off "$ANFS_DISTRO_BIN/ppm" list --meta section --json </dev/null 2>/dev/null) || return 1
  # who ships each command (ppm_installed_bins: the package that linked .local/bin/<tool>)
  bins=$(ppm_installed_bins) || return 1
  while IFS=$'\t' read -r tool pkg; do
    [[ -z "$tool" ]] || owner[$tool]=$pkg
  done <<< "$bins"
  # replaced only by a whole build (anfs-vrahl): yq failing, or no block of an installed package
  # that declares one, leaves the register as it was
  lines="" want=0
  if [[ "$json" == *[![:space:]]* && "$json" != "[]" ]]; then
    local sel='.[] | select(.status == "installed" or .status == "outdated") | '"$_ANFS_SECTIONS_DECL"
    want=$(printf '%s' "$json" | yq -p json -r "[$sel] | length" 2>/dev/null) || return 1
    lines=$(printf '%s' "$json" | yq -p json -r "$sel"' | .package + "\t" + $s.schema + "\t" + (.dir // "") + "\t" + (($s.command // false) | tostring)' 2>/dev/null) ||
      return 1
    [[ "$want" =~ ^[0-9]+$ ]] || return 1
    (( want == 0 )) || [[ "$lines" == *[![:space:]]* ]] || return 1
  fi
  mkdir -p "${cache%/*}" 2>/dev/null || return 1
  tmp="$cache.$$"
  {
    while IFS=$'\t' read -r pkg val dir cmd; do
      [[ "$pkg" == */* && -n "$val" && -n "$dir" ]] || continue
      name=${pkg#*/}
      [[ "$name" =~ ^[a-z][a-z0-9-]*$ && "$val" != /* && "$val" != *..* ]] || continue
      schema="$dir/$val"
      # its tool: only a package that says its command gives the block (command: true) and ships it
      tool=-
      [[ "$cmd" != true || "${owner[$name]:-}" != "$pkg" ]] || tool=$name
      printf '%s\t%s\t%s\t%s\n' "$name" "$tool" "$pkg" "$schema"
    done <<< "$lines"
  } > "$tmp" 2>/dev/null && mv -f "$tmp" "$cache" 2>/dev/null || { rm -f "$tmp"; return 1; }
}

# Whether a package.yml of the sources is newer than <cache>: a source's packages are linked live, so
# a declaration changes with a pull and no install (ppm's tracker unchanged)
_anfs_sections_meta_newer() {
  local d
  for d in "$ANFS_SOURCES_HOME"/*/*/packages; do
    [[ -d "$d" ]] || continue
    [[ -z "$(find -L "$d" -mindepth 2 -maxdepth 2 -name package.yml -newer "$1" -print -quit 2>/dev/null)" ]] || return 0
  done
  return 1
}

anfs_sections_load() {
  local cache="$ANFS_STATE_HOME/sections/declared"
  local key tool pkg schema
  ANFS_SECTION_KEYS=() ANFS_SECTION_TOOL=() ANFS_SECTION_PKG=() ANFS_SECTION_SCHEMA=() ANFS_SECTIONS_ERR=""
  # what is installed is ppm's to say (lib/ppm/installed.sh)
  declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"
  if [[ ! -f "$cache" ]] || ppm_installed_newer "$cache" || _anfs_sections_meta_newer "$cache"; then
    # a build that fails keeps the register it had (none: no blocks)
    _anfs_sections_build "$cache" || [[ -f "$cache" ]] || return 0
  fi
  while IFS=$'\t' read -r key tool pkg schema; do
    [[ -n "$key" && -n "$schema" ]] || continue
    if [[ -n "${ANFS_SECTION_PKG[$key]:-}" ]]; then
      ANFS_SECTIONS_ERR="the block $key: is declared by ${ANFS_SECTION_PKG[$key]} and by $pkg: one package owns a block (meta: section: in their package.yml)"
      return 1
    fi
    [[ "$tool" != - ]] || tool=""
    ANFS_SECTION_TOOL[$key]="$tool" ANFS_SECTION_PKG[$key]="$pkg" ANFS_SECTION_SCHEMA[$key]="$schema"
  done < "$cache"
  mapfile -t ANFS_SECTION_KEYS < <(printf '%s\n' "${!ANFS_SECTION_PKG[@]}" | sort | grep . || true)
}

anfs_sections_known() {
  local pkg val dir
  ANFS_SECTION_KNOWN=()
  [[ -x "$ANFS_DISTRO_BIN/ppm" ]] || return 0
  while IFS=$'\t' read -r pkg val dir; do
    [[ "$pkg" == */* && -n "$val" && -n "$dir" && "$val" != /* && "$val" != *..* ]] || continue
    # the first is the highest-priority source's (ppm list's order)
    [[ -n "${ANFS_SECTION_KNOWN[${pkg#*/}]:-}" ]] || ANFS_SECTION_KNOWN[${pkg#*/}]="$dir/$val"
  done < <(ANFS_LOG=off "$ANFS_DISTRO_BIN/ppm" list --meta section --all --json </dev/null 2>/dev/null |
    yq -p json -r '.[] | '"$_ANFS_SECTIONS_DECL"' | .package + "\t" + $s.schema + "\t" + (.dir // "")' 2>/dev/null)
  return 0
}

anfs_section_comment() {
  local f="${ANFS_SECTION_SCHEMA[$1]:-${ANFS_SECTION_KNOWN[$1]:-}}"
  REPLY=""
  [[ -n "$f" && -f "$f" ]] || return 0
  REPLY=$(yq -r '.title // "" | split("\n") | .[0]' "$f" 2>/dev/null </dev/null) || REPLY=""
}

anfs_sections_cascade() {
  local org="$1" f n=0
  shift
  declare -F anfs_layers_reset >/dev/null || source "$ANFS_LIB_DIR/layers.sh"
  anfs_layers_reset
  _anfs_sections_layer machine machine.yml "$ANFS_CONFIG_HOME/machine.yml"
  _anfs_sections_layer organization "organisation $org" "$ANFS_CONFIG_HOME/organizations/$org.yml"
  for f in "$@"; do
    n=$((n + 1))
    _anfs_sections_layer "ancestor$n" "$(anfs_display "$f" 2>/dev/null || echo "$f")" "$f"
  done
  anfs_layers_merge || true
}

# A file's sections: map as a layer (a map, else nothing)
_anfs_sections_layer() {
  local j
  [[ -f "$3" ]] || return 0
  j=$(yq -o=json -I=0 '.sections | select(tag == "!!map") // {}' "$3" 2>/dev/null </dev/null) || j='{}'
  [[ -n "$j" ]] || j='{}'
  anfs_layers_add "$1" --label "$2" --json "$j"
}

anfs_sections_default() {
  local k
  anfs_layers_key "$1"; k="$REPLY"
  if anfs_layers_get "$k"; then return 0; fi
  REPLY=null ANFS_LAYERS_FROM=""
}

anfs_section_call() {
  local key="$1" tool bin out rc=0 got
  shift
  ANFS_SECTIONS_ERR="" REPLY=""
  [[ -n "${ANFS_SECTION_PKG[$key]:-}" ]] || { ANFS_SECTIONS_ERR="no package declares the block $key:"; return 1; }
  tool="${ANFS_SECTION_TOOL[$key]:-}"
  [[ -n "$tool" ]] || { ANFS_SECTIONS_ERR="$key: is ${ANFS_SECTION_PKG[$key]}'s block, and it has no command to give it"; return 1; }
  anfs_tool_bin "$tool"; bin="$REPLY"
  [[ -x "$bin" ]] || { ANFS_SECTIONS_ERR="$key: is ${ANFS_SECTION_PKG[$key]}'s block, and $tool is not installed ($(anfs_display "$bin" 2>/dev/null || echo "$bin"))"; return 1; }
  # stdin and stderr are the caller's: under -i the tool asks the person at the terminal
  out=$(ANFS_JSON='' "$bin" section show "$@") || rc=$?
  if (( rc != 0 )); then
    ANFS_SECTIONS_ERR="$tool section show failed (exit $rc)"
    return 1
  fi
  got=$(yq -p json -r '.key // ""' <<< "$out" 2>/dev/null) || got=""
  if [[ "$got" != "$key" ]]; then
    ANFS_SECTIONS_ERR="$tool section show answered ${got:+the block $got: }not $key: (a contributor returns its own block only)"
    return 1
  fi
  REPLY="$out"
}

# --- the contributor's side ----------------------------------------------------------------------

anfs_section_declare() {
  cli_group section "This tool's block of a new space's space.yml" --default show
  cli_cmd "section show" "This tool's block of a new space's space.yml

The space-sections contract (lib/anfs/sections.sh): wsm create calls it
for its block, keyed by its package's name; the ui's wizard calls it
over RPC. --questions prints what it asks and the block its defaults
make; otherwise it prints the block from --answers, or asked at the
terminal with -i. It writes nothing." --result records --asks --detail text \
    --opt "--space ID: The new space's id" \
    --opt "--defaults JSON: The default in force, the cascade's (null: the tool's own)" \
    --opt "--answers JSON: The answers, by question id (a JSON object)" \
    --opt "--questions: Print the questions and the defaults' block"
}

# The block's key: the package's name, which is the tool's (a package's command is its name)
_anfs_section_key() {
  REPLY="$CLI_TOOL"
}

# One answer as JSON, into REPLY: a multi's lines a list, the rest a string
_anfs_section_answer_json() {
  if [[ "$1" == multi ]]; then
    REPLY=$(V="$2" yq -n -o=json -I=0 'strenv(V) | split("\n") | map(select(. != ""))')
  else
    REPLY=$(V="$2" yq -n -o=json -I=0 'strenv(V)')
  fi
}

cmd_section_show() {
  local key defaults questions answers given n i id type prompt help def when ok q
  local -a choices=()
  _anfs_section_key; key="$REPLY"
  defaults="${CLI_OPT[defaults]:-null}"
  yq -p json -o json -e 'true' <<< "$defaults" >/dev/null 2>&1 || cli_usage_err "--defaults is not JSON: $defaults"
  [[ "$(yq -p json -r 'tag' <<< "$defaults")" != '!!null' ]] || defaults=$(section_default)
  given="${CLI_OPT[answers]:-}"
  [[ -n "$given" ]] || given='{}'
  [[ "$(yq -p json -r 'tag' <<< "$given" 2>/dev/null)" == '!!map' ]] || cli_usage_err "--answers is not a JSON object: $given"
  questions=$(ANFS_SECTION_DEFAULT="$defaults" ANFS_SECTION_SPACE="${CLI_OPT[space]:-}" section_questions </dev/null)
  [[ -n "$questions" ]] || questions='[]'
  # an answer to a question it does not ask is a caller's mistake
  while IFS= read -r id; do
    [[ -z "$id" ]] || [[ "$(I="$id" yq -p json -r '[.[] | select(.id == strenv(I))] | length' <<< "$questions")" != 0 ]] ||
      cli_usage_err "--answers: $CLI_TOOL section show has no question '$id'"
  done < <(yq -p json -r 'keys | .[]' <<< "$given")
  n=$(yq -p json -r 'length' <<< "$questions")
  # each question's default, then what was given, then (-i) what the person says
  answers=$(yq -p json -o json -I=0 'map({(.id): .default}) | .[] as $i ireduce ({}; . * $i)' <<< "$questions")
  [[ "$answers" != null ]] || answers='{}'
  answers=$(G="$given" yq -p json -o json -I=0 '. * (strenv(G) | from_json)' <<< "$answers")
  if ${CLI_OPT[questions]:-false}; then
    q=$(ANFS_SECTION_DEFAULT="$defaults" ANFS_SECTION_SPACE="${CLI_OPT[space]:-}" section_value "$answers" </dev/null)
    K="$key" T="$CLI_TOOL" Q="$questions" V="${q:-null}" yq -n -o json -I=0 \
      '{"key": strenv(K), "tool": strenv(T), "questions": (strenv(Q) | from_json), "default": (strenv(V) | from_json)}'
    return 0
  fi
  if ${CLI_OPT[interactive]:-false}; then
    for ((i = 0; i < n; i++)); do
      IFS=$'\x1f' read -r id type prompt help def when < <(I=$i US=$'\x1f' yq -p json -r '.[env(I)] |
        [.id, (.type // "input"), (.prompt // .id), (.help // "" | sub("\n"; " ")),
         (.default | select(kind == "seq") | join(" ")) // (.default // "" | tostring),
         ((.when // {}) | to_json(0))] | join(strenv(US))' <<< "$questions")
      if [[ "$when" != "{}" ]]; then
        ok=$(A="$answers" W="$when" yq -n -r '(strenv(W) | from_json) as $w | (strenv(A) | from_json) as $a |
          [$w | to_entries | .[] | ($a[.key] == .value)] | all')
        [[ "$ok" == true ]] || continue
      fi
      choices=()
      mapfile -t choices < <(I=$i yq -p json -r '.[env(I)].choices // [] | .[] |
        if (.label // "") == "" then .value else .value + "\t" + .label end' <<< "$questions")
      anfs_prompt "$type" "$prompt${help:+$'\n'$help}" "$def" ${choices[@]+"${choices[@]}"}
      _anfs_section_answer_json "$type" "$REPLY"
      answers=$(I="$id" V="$REPLY" yq -p json -o json -I=0 '.[strenv(I)] = (strenv(V) | from_json)' <<< "$answers")
    done
  fi
  q=$(ANFS_SECTION_DEFAULT="$defaults" ANFS_SECTION_SPACE="${CLI_OPT[space]:-}" section_value "$answers" </dev/null)
  K="$key" V="${q:-null}" yq -n -o json -I=0 '{"key": strenv(K), "value": (strenv(V) | from_json)}'
}
