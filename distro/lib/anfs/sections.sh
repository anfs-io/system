#!/usr/bin/env bash
# anfs: space sections, the contract by which a new space's space.yml is made (anfs-01amm)
#
# A tool that owns a top-level key of space.yml (a section: dsm's stores:, psm's skills:, wsm's
# mcp:, agm's agents:, cxm's context:) is its contributor. `wsm new` calls every declared
# contributor for its section, merges what they return, validates it against the schema and writes
# the file once; wsm never names them (the layering rule). The same calls are the ui's wizard's
# (anfs-5993) over RPC: a read that returns the questions and defaults, a write that takes answers.
#
# Declared, as the kinds are (anfs-x11ls), in the package.yml of the package that ships the tool:
#
#   meta:
#     sections: {skills: psm}        # <key>: <tool>; the tool is a .local/bin/<tool> the package links
#
# The installed packages' declarations are `ppm list --meta sections`'s, cached in
# $ANFS_STATE_HOME/sections/declared (key<TAB>tool<TAB>package) and made again when ppm's tracker
# or a source's package.yml has changed since (a pull changes a linked package's declaration). One tool owns a section: two packages
# declaring one key is a conflict, refused (no section is merged from two tools).
#
# The contributor's side. The tool sources this library, declares the command and defines three
# functions per key (a key's - is _ in their names):
#
#   anfs_section_declare <key>...    cli_cmd section, with the contract's options (before cli_standard)
#   section_<key>_default            print its built-in default, JSON (null: the key is left out)
#   section_<key>_questions          print its questions, a JSON array; ANFS_SECTION_DEFAULT is the
#                                    default in force (the cascade's, else the built-in one) and
#                                    ANFS_SECTION_SPACE the new space's id
#   section_<key>_value <answers>    print the section's value from the answers (a JSON object, a
#                                    question's id to its answer), JSON; null leaves the key out
#
# A question: {"id", "prompt", "type": input|confirm|select|multi, "default", "help"?,
# "choices"?: [{"value", "label"?}], "when"?: {<id>: <answer>}} (asked only when an earlier answer
# is that). Answers are strings; multi's a list of strings; confirm's yes or no. The functions
# never read stdin (the person's answers to every tool come down one terminal) and write nothing.
#
#   <tool> section <key> [--space ID] [--defaults JSON] [--answers JSON] [--questions] [-i]
#     --questions: {"key", "tool", "questions", "default"}: what would be asked, and the section the
#     defaults make (a read). Otherwise {"key", "value"}: from --answers (a question left out takes
#     its default), or, with -i, asked at the terminal (on stderr), the defaults offered. It writes
#     nothing, so it is a read either way: the write is `wsm new --answers`.
#
# The caller's side (wsm new; nothing in it names a tool):
#
#   anfs_sections_load              the declarations: ANFS_SECTION_KEYS (sorted), ANFS_SECTION_TOOL
#                                   and ANFS_SECTION_PKG by key; 1 and ANFS_SECTIONS_ERR on a conflict
#   anfs_sections_cascade <org> [<space.yml>...]
#                                   the defaults for a new space: the sections: map of the machine
#                                   (machine.yml), the organisation (organization.yml), then each
#                                   ancestor's space.yml, root first (layers.sh, anfs-5pzvj)
#   anfs_sections_default <key>     the cascade's value into REPLY (null when none states it) and
#                                   its layer into ANFS_LAYERS_FROM
#   anfs_section_call <key> <arg>...  run the key's tool: <tool> section <key> <arg>...; its JSON
#                                   into REPLY, its "value" (or, with --questions, the whole answer)
#                                   checked to be the key's. 1 and ANFS_SECTIONS_ERR when it failed
#
# Functions only, safe under `set -euo pipefail`, the bash floor; needs yq, paths.sh, and cli.sh
# on the contributor's side. Tests: packages/core/tests/sections.bats.

ANFS_SECTIONS_ERR=""
declare -ga ANFS_SECTION_KEYS=()
declare -gA ANFS_SECTION_TOOL=() ANFS_SECTION_PKG=()

# --- the caller's side -------------------------------------------------------------------------

# Write the cache from ppm: one line per key an installed package declares whose tool is a link it
# made (.local/bin/<tool>: ppm_installed_bins)
_anfs_sections_build() {
  local cache="$1" json pkg val key tool
  local -A owner=()
  [[ -x "$ANFS_DISTRO_BIN/ppm" ]] || return 1
  json=$(ANFS_LOG=off "$ANFS_DISTRO_BIN/ppm" list --meta sections --json </dev/null 2>/dev/null) || return 1
  # who ships each command (ppm_installed_bins: the package that linked .local/bin/<tool>)
  while IFS=$'\t' read -r tool pkg; do
    [[ -z "$tool" ]] || owner[$tool]=$pkg
  done < <(ppm_installed_bins)
  mkdir -p "${cache%/*}"
  {
    while IFS=$'\t' read -r pkg val; do
      [[ "$pkg" == */* ]] || continue
      while IFS=$'\t' read -r key tool; do
        [[ "$key" =~ ^[a-z][a-z0-9_-]*$ && "$tool" =~ ^[a-z][a-z0-9-]*$ ]] || continue
        [[ "${owner[$tool]:-}" == "$pkg" ]] || continue
        printf '%s\t%s\t%s\n' "$key" "$tool" "$pkg"
      done < <(yq -p json -r 'to_entries | .[] | .key + "\t" + (.value | tostring)' <<< "$val" 2>/dev/null)
    done < <(printf '%s' "$json" | yq -p json -r '.[] | select(.status == "installed" or .status == "outdated")
      | .package + "\t" + .value' 2>/dev/null)
  } > "$cache.$$" || { rm -f "$cache.$$"; return 1; }
  mv "$cache.$$" "$cache"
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
  local key tool pkg
  ANFS_SECTION_KEYS=() ANFS_SECTION_TOOL=() ANFS_SECTION_PKG=() ANFS_SECTIONS_ERR=""
  # what is installed is ppm's to say (lib/ppm/installed.sh)
  declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"
  if [[ ! -f "$cache" ]] || ppm_installed_newer "$cache" || _anfs_sections_meta_newer "$cache"; then
    _anfs_sections_build "$cache" || return 0
  fi
  while IFS=$'\t' read -r key tool pkg; do
    [[ -n "$key" ]] || continue
    if [[ -n "${ANFS_SECTION_TOOL[$key]:-}" ]]; then
      ANFS_SECTIONS_ERR="the section $key: is declared by ${ANFS_SECTION_PKG[$key]} (${ANFS_SECTION_TOOL[$key]}) and by $pkg ($tool): one tool owns a section (meta: sections: in their package.yml)"
      return 1
    fi
    ANFS_SECTION_TOOL[$key]="$tool" ANFS_SECTION_PKG[$key]="$pkg"
  done < "$cache"
  mapfile -t ANFS_SECTION_KEYS < <(printf '%s\n' "${!ANFS_SECTION_TOOL[@]}" | sort | grep . || true)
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
  tool="${ANFS_SECTION_TOOL[$key]:-}"
  [[ -n "$tool" ]] || { ANFS_SECTIONS_ERR="no tool declares the section $key:"; return 1; }
  anfs_tool_bin "$tool"; bin="$REPLY"
  [[ -x "$bin" ]] || { ANFS_SECTIONS_ERR="$key: is $tool's section, and $tool is not installed ($(anfs_display "$bin" 2>/dev/null || echo "$bin"))"; return 1; }
  # stdin and stderr are the caller's: under -i the tool asks the person at the terminal
  out=$(ANFS_JSON='' "$bin" section "$key" "$@") || rc=$?
  if (( rc != 0 )); then
    ANFS_SECTIONS_ERR="$tool section $key failed (exit $rc)"
    return 1
  fi
  got=$(yq -p json -r '.key // ""' <<< "$out" 2>/dev/null) || got=""
  if [[ "$got" != "$key" ]]; then
    ANFS_SECTIONS_ERR="$tool section $key answered ${got:+the section $got: }not $key: (a contributor returns its own section only)"
    return 1
  fi
  REPLY="$out"
}

# --- the contributor's side ----------------------------------------------------------------------

ANFS_SECTION_DECLARED=""
anfs_section_declare() {
  ANFS_SECTION_DECLARED="$*"
  cli_cmd section "This tool's section of a new space's space.yml ($*)

The space-sections contract (lib/anfs/sections.sh): wsm new calls it
for its section; the ui's wizard calls it over RPC. --questions prints
what it asks and the section its defaults make; otherwise it prints the
section from --answers, or asked at the terminal with -i. It writes
nothing." --grant read --result records --asks --arg "key" \
    --opt "--space ID: The new space's id" \
    --opt "--defaults JSON: The default in force, the cascade's (null: the tool's own)" \
    --opt "--answers JSON: The answers, by question id (a JSON object)" \
    --opt "--questions: Print the questions and the defaults' section"
}

complete_key() { printf '%s\n' $ANFS_SECTION_DECLARED; }

# One answer as JSON, into REPLY: a multi's lines a list, the rest a string
_anfs_section_answer_json() {
  if [[ "$1" == multi ]]; then
    REPLY=$(V="$2" yq -n -o=json -I=0 'strenv(V) | split("\n") | map(select(. != ""))')
  else
    REPLY=$(V="$2" yq -n -o=json -I=0 'strenv(V)')
  fi
}

cmd_section() {
  local key="$1" fn defaults questions answers given n i id type prompt help def when ok q
  local -a choices=()
  [[ " $ANFS_SECTION_DECLARED " == *" $key "* ]] ||
    cli_usage_err "$CLI_TOOL owns no section '$key' (it owns: ${ANFS_SECTION_DECLARED:-none})"
  fn="${key//-/_}"
  defaults="${CLI_OPT[defaults]:-null}"
  yq -p json -o json -e 'true' <<< "$defaults" >/dev/null 2>&1 || cli_usage_err "--defaults is not JSON: $defaults"
  [[ "$(yq -p json -r 'tag' <<< "$defaults")" != '!!null' ]] || defaults=$("section_${fn}_default")
  given="${CLI_OPT[answers]:-}"
  [[ -n "$given" ]] || given='{}'
  [[ "$(yq -p json -r 'tag' <<< "$given" 2>/dev/null)" == '!!map' ]] || cli_usage_err "--answers is not a JSON object: $given"
  questions=$(ANFS_SECTION_DEFAULT="$defaults" ANFS_SECTION_SPACE="${CLI_OPT[space]:-}" "section_${fn}_questions" </dev/null)
  [[ -n "$questions" ]] || questions='[]'
  # an answer to a question it does not ask is a caller's mistake
  while IFS= read -r id; do
    [[ -z "$id" ]] || [[ "$(I="$id" yq -p json -r '[.[] | select(.id == strenv(I))] | length' <<< "$questions")" != 0 ]] ||
      cli_usage_err "--answers: $key has no question '$id'"
  done < <(yq -p json -r 'keys | .[]' <<< "$given")
  n=$(yq -p json -r 'length' <<< "$questions")
  # each question's default, then what was given, then (-i) what the person says
  answers=$(yq -p json -o json -I=0 'map({(.id): .default}) | .[] as $i ireduce ({}; . * $i)' <<< "$questions")
  [[ "$answers" != null ]] || answers='{}'
  answers=$(G="$given" yq -p json -o json -I=0 '. * (strenv(G) | from_json)' <<< "$answers")
  if ${CLI_OPT[questions]:-false}; then
    q=$(ANFS_SECTION_DEFAULT="$defaults" ANFS_SECTION_SPACE="${CLI_OPT[space]:-}" "section_${fn}_value" "$answers" </dev/null)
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
  q=$(ANFS_SECTION_DEFAULT="$defaults" ANFS_SECTION_SPACE="${CLI_OPT[space]:-}" "section_${fn}_value" "$answers" </dev/null)
  K="$key" V="${q:-null}" yq -n -o json -I=0 '{"key": strenv(K), "value": (strenv(V) | from_json)}'
}
