#!/usr/bin/env bash
# anfs: `anfs tool`, a new tool written to the standard, and a tool validated against it
#
#   anfs tool new <name> [--source S] [--description TEXT]   a package that installs and passes its
#                                                            tests at once
#   anfs tool validate <package>...                          the mechanical MUSTs, the validate
#                                                            group's rows (lib/anfs/validate.sh:
#                                                            THING RULE STATUS DETAIL), its tool
#                                                            (anfs tool validate) the default
#
# THE STANDARD is core's AGENTS.md ("The Command Line", "Lists and --json", "Messages, Debugging and
# the Log", "Configuration") and units/cli/06-ux-review's rules; the anfs-tool skill (the kernel's skills/)
# says what needs judgement. ppm is the reference for what a person sees; this generator's template
# (lib/anfs/tool/template) is the reference for the code, small enough to read whole. anfs/core's
# tests (tool.bats) generate a tool, install it, run its tests and this validate on it, so the template
# cannot fall behind cli.sh.
#
# NEW copies the template into <source>/packages/<name>/ (the person's own organisation's default
# source unless --source names a source id or a directory), the placeholders replaced: {{tool}}
# (in names too), {{TOOL}} (the settings' prefix, ANFS_<TOOL>), {{OWNER}}
# (the internals', _<OWNER>_<NAME>), {{description}}, {{author}}; a #{{if records}}
# block is kept with --records (install and remove on record.sh, with --by), its #{{else}}
# without. It refuses a package that is there (73).
#
# VALIDATE runs each package's tools (every executable in home/.local/bin but the scripts package.yml's
# meta.scripts names) in a temp HOME, every XDG directory inside it, the package's home/ linked in
# as ppm would, and a clean environment: nothing of the caller's HOME, settings or colour reaches them. One row per check and
# subject (the package's id, or one of its tools): ok, fail, warn (a SHOULD, or a budget a loaded
# machine can miss), skip (nothing to measure here). Exit 1 when one fails (--strict: a warn too). The rules marked
# [check] in 06's review: H1 the help's sizes per level, H2 every help line in 80 columns, H3 the
# bare help's time, H8 an unknown command, L1 a list in 80 columns, E1 no "Error:", C1 no colour
# piped; and the package's: package.yml parses, its description one string under 80 (quoted: a
# SHOULD), the libraries and cli_cmd, every setting in <tool>.env (settings.bats's rule; its
# Internal heading lists what is not a setting), tests, completion. Claims (units/cli/07 4b): a
# tool on record.sh takes --by on install and remove; no tool matches a caller's claim prefix
# (stack:, space:); a call to another tool's install or remove passes --by (tool/calls.awk).
# Detail views (units/cli/08): every show, info and non-table status declares --detail; the
# first row of a list shown with --json (the declared keys, the list's among them) and as text.
# Actions (units/cli/09): every command that previews (-n), run `-n --json` with no arguments on a
# PATH with nothing that changes the machine, prints only JSON on stdout (the json row, with the
# lists'). Onboarding: a question names no tool and shows no id in its prompt. Columns: every
# list's headers are words of columns.yml (the columns rule, below). anfs.min: a package's
# meta.anfs.min above the anfs it is developed against warns (ppm install would refuse it there).
# Keeps (core AGENTS.md, "One tool keeps each kind"): no code of the package reads or writes what
# another package keeps (lib/anfs/ownership.sh), but for its checkout's .ownership-allow. Store
# side (core AGENTS.md, "The document layers"): the store tool names no place or field of another
# package's kind, and no package copies the id grammar, but for its checkout's .store-side-allow.
# Validate (anfs-g2buy): the tool has the validate group, and a validate <noun> for each kind it
# keeps (the validate row, with kinds').
# package.yml is ppm's, so this reads none (anfs-y7xwg): its own rows (package.yml, description,
# anfs.min) are `ppm validate <dir> --json`'s (tool ppm in --json), and its scripts, kinds, onboard questions and the
# sibling packages' titles `ppm show <dir> --json`'s, the package a checkout's, not installed.
#
# Like everything in lib/anfs/ but bash.sh: functions only, the bash floor (5.2). Needs log.sh,
# cli.sh, table.sh, sources.sh (the anfs command has them).

_ANFS_TOOL_TEMPLATE="${BASH_SOURCE[0]%/*}/tool/template"

# --- the settings rule --------------------------------------------------------------------------

# paths.sh's, for a caller that sourced this file alone (a test of the rules)
declare -F anfs_tool_prefix >/dev/null || anfs_tool_prefix() {
  if [[ "$1" == anfs ]]; then REPLY=ANFS; return 0; fi
  REPLY="${1^^}"; REPLY="${REPLY//-/_}"; REPLY="ANFS_${REPLY#ANFS_}"
}

# A setting is a variable of the tool's prefix (anfs_tool_prefix: ANFS_<TOOL>_) that its code reads
# with a default; it has a line in the tool's <tool>.env (`#NAME=default`, or `NAME=value`), which
# anfs config list shows (anfs-5q0ek). Not settings, and declared in the same file below its
# settings, one `# NAME: why` line each:
#   # --- Context ---    the context values: a per-process value a command, an adapter or the tool
#                        sets for one run (ANFS_PCM_VOLUMES_DIR for a container's compose file)
#   # --- Internal ---   internal switches and test hooks (_PCM_TOOLKIT_OS): never ANFS_
# The paths are the register's, derived and never declared: the tool's directories
# ANFS_<TOOL>_<BASE>_HOME and its library ANFS_<TOOL>_LIB_HOME; ANFS_<TOOL>_DEBUG is log.sh's.
# packages/core/tests/settings.bats holds core's tools to the same rule.

# The names <env> lists under its <heading> (Internal or Context; none without one, or without the
# file). Usage: anfs_tool_section_names <env> <heading>
anfs_tool_section_names() {
  [[ -f "$1" ]] || return 0
  awk -v want="$2" '
    /^#[[:space:]#-]*(Internal|Context)([[:space:]:-]|$)/ { in_ = (index($0, want) > 0); next }
    in_ && /^#[[:space:]]+_?[A-Z][A-Z0-9_]*:/ { n = $2; sub(/:.*/, "", n); print n }' "$1" | sort -u
}

# The names <env> lists under its Internal heading. Usage: anfs_tool_internal_settings <env>
anfs_tool_internal_settings() { anfs_tool_section_names "$1" Internal; }

# The context values <env> declares. Usage: anfs_tool_context_settings <env>
anfs_tool_context_settings() { anfs_tool_section_names "$1" Context; }

# 0 for a name of tool <t>'s the paths register or log.sh derive (never declared): its directories
# and debug switch; anfs's, a root's override too (ANFS_CACHE_ISOS_HOME: lib/anfs/paths)
anfs_tool_derived_name() {
  anfs_tool_prefix "$1"
  [[ "$2" =~ ^${REPLY}_((CONFIG|DATA|STATE|CACHE|LIB)_HOME|DEBUG)$ ]] && return 0
  [[ "$1" == anfs && "$2" =~ ^ANFS_(CONFIG|DATA|STATE|CACHE|LIB)_[A-Z0-9_]+_HOME$ ]]
}

# The settings the code <files...> of tool <t> reads, less the derived names and <env>'s Context and
# Internal ones (- for no file). Usage: anfs_tool_read_settings <tool> <env|-> <file>...
anfs_tool_read_settings() {
  local t="$1" env="$2" up skip n
  shift 2
  [[ $# -gt 0 ]] || return 0
  anfs_tool_prefix "$t"; up="$REPLY"
  skip=" $( { anfs_tool_internal_settings "$env"; anfs_tool_context_settings "$env"; } | tr -s ' \n' '  ') "
  grep -hoE "\\\$\\{${up}_[A-Z0-9_]+:?[-=]" "$@" 2>/dev/null | sed -E 's/^\$\{//; s/:?[-=]$//' |
    sort -u | while read -r n; do
      anfs_tool_derived_name "$t" "$n" && continue
      [[ "$skip" == *" $n "* ]] || echo "$n"
    done
}

# The settings <env> has a line for (active or commented), above its Context and Internal headings
# Usage: anfs_tool_file_settings <env>
anfs_tool_file_settings() {
  awk '/^#[[:space:]#-]*(Internal|Context)([[:space:]:-]|$)/ { exit }
       { if (match($0, /^#?[A-Za-z_][A-Za-z0-9_]*=/)) { n = substr($0, RSTART, RLENGTH - 1); sub(/^#/, "", n); print n } }' "$1" | sort -u
}

# --- the columns rule ---------------------------------------------------------------------------

# Every list's headers are words of one vocabulary (core's AGENTS.md, "Lists and --json"): the
# file columns.yml, shipped by anfs/core in ~/.config/anfs/, lists them; adding a word is a change
# to it. Its kinds: are the resources' (the first column of their lists, holding <org>/<name>),
# its rows: what another list's row is, its columns: every other header. packages/core/tests/
# registry.bats holds core's tools to it, and anfs tool validate any package's (its columns row).

# The vocabulary's file, in REPLY: ~/.config/anfs/columns.yml when there is one (anfs/core links
# it there), else the one anfs/core ships, in core's directory (_ANFS_CORE_DIR, paths.sh): never a
# path relative to this library
anfs_tool_columns_file() {
  REPLY="${XDG_CONFIG_HOME:-$HOME/.config}/anfs/columns.yml"
  [[ -f "$REPLY" ]] || REPLY="$_ANFS_CORE_DIR/packages/core/home/.config/anfs/columns.yml"
}

# A line for each list under <dir>s' home/ whose headers break the rule, nothing when none does:
# a list declared once (cli_cmd --table "HEADER:key ...", a library's <NAME>_TABLE="...", a
# continued line joined) or printed with anfs_table "<HEADERS>" "<keys>". The first header is a
# kind or a row (a list of Quire's records, --quire: Quire's); every other a word of the file; a
# kind's list has no SOURCE column (its source is in the first, <org>/<name>); no header twice. Exit 2 when the file cannot be read.
# Usage: anfs_tool_columns <file> <dir>...
anfs_tool_columns() {
  local file="$1" kinds rows words
  shift
  [[ -r "$file" ]] || return 2
  kinds=" $(yq -r '.kinds[]' "$file" 2>/dev/null | tr '\n' ' ')"
  rows=" $(yq -r '.rows[]' "$file" 2>/dev/null | tr '\n' ' ')"
  words="$kinds$(yq -r '.rows[], .columns[]' "$file" 2>/dev/null | tr '\n' ' ') "
  [[ "$kinds" != " " && "$rows" != " " ]] || return 2
  # (the patterns are spelled so that this file's own lines match none of them)
  local d where line head tok first why seen quire q='"'
  for d in "$@"; do
    [[ -d "$d/home" ]] || continue
    while IFS=$'\t' read -r where line; do
      head="" quire=""
      # a list of Quire's records (--quire): its first column, the record's, is Quire's
      [[ "$line" != *" --quire "* ]] || quire=1
      if [[ "$line" == *"anfs_table $q"* ]]; then
        head="${line#*"anfs_table $q"}" head="${head%%"$q"*}"
        # a declared list's headers, by reference: checked where it is declared
        [[ "$head" != '${CLI_TABLE_HEADS['* ]] || continue
      else
        [[ "$line" != *"--table $q\$"* ]] || continue
        if [[ "$line" == *"--table $q"* ]]; then line="${line#*"--table $q"}"; else line="${line#*"_TABLE=$q"}"; fi
        line="${line%%"$q"*}"
        for tok in $line; do [[ "$tok" == :* || "$tok" == '\' ]] || head+="${head:+ }${tok%%:*}"; done
      fi
      [[ -n "$head" ]] || continue
      first="${head%% *}" why="" seen=" "
      [[ -n "$quire" || "$kinds$rows" == *" $first "* ]] || why+="${why:+; }$first names no kind or row"
      for tok in $head; do
        [[ "$words" == *" $tok "* ]] || why+="${why:+; }$tok is no word of columns.yml"
        [[ "$seen" != *" $tok "* ]] || why+="${why:+; }$tok twice"
        seen+="$tok "
      done
      [[ "$kinds" != *" $first "* || "$first" == SOURCE || " $head " != *" SOURCE "* ]] ||
        why+="${why:+; }a SOURCE column (the first is <org>/<name>)"
      [[ -z "$why" ]] || printf '%s: %s: %s\n' "${where#"${d%/*}"/}" "$head" "$why"
    done < <(find "$d/home" -type f -print0 | xargs -0 grep -IlE -- 'anfs_table ["]|--table ["]|^[A-Z_]+_TABLE=["]' 2>/dev/null |
      xargs -I{} awk '{ l = l $0 } /\\$/ { sub(/\\$/, "", l); next }
        l !~ /^[[:space:]]*#/ && (l ~ /anfs_table ["]/ || l ~ /--table ["]/ || l ~ /^[A-Z_]+_TABLE=["]/) { print FILENAME ":" FNR "\t" l }
        { l = "" }' {})
  done
}

# --- new ----------------------------------------------------------------------------------------

# The words a tool may not be named (anfs-5q0ek Q4): a tool's variables are ANFS_<TOOL>_*, so its
# name is never a base (CONFIG DATA STATE CACHE LIB: ANFS_<BASE>_HOME) nor the first word of one of
# core's own (anfs.env's settings and context values: ANFS_JOB_*, ANFS_EVENT_*), one per line
_anfs_tool_reserved_words() {
  local env="$_ANFS_CORE_DIR/packages/core/home/.config/anfs/anfs.env"
  {
    printf '%s\n' CONFIG DATA STATE CACHE LIB
    [[ ! -f "$env" ]] || sed -nE 's/^#?[[:space:]]*ANFS_([A-Z0-9]+)(_[A-Z0-9_]*)?[=:].*/\1/p' "$env"
  } | LC_ALL=C sort -u
}

# 0 when <name> is free; 1 with its upper-case word in REPLY when it is reserved
_anfs_tool_reserved() {
  REPLY="${1^^}"; REPLY="${REPLY//-/_}"
  [[ "$REPLY" == *_* ]] && return 0
  ! _anfs_tool_reserved_words | grep -qx -- "$REPLY"
}

# The directory of source <S> (a source id, <org>/<label>, or a directory) into REPLY, and its id
# into _TOOL_SRC_ID (empty for a directory no source has)
_anfs_tool_source() {
  local s="$1" i d
  _TOOL_SRC_ID=""
  gitsrc_collect
  if [[ -z "$s" ]]; then
    gitsrc_own_repo ||
      anfs_die_next "anfs setup repo" "no source of your own to write into (or name one: --source S)"
    s="$REPLY"
  fi
  # a source id (rjayroach, anfs/kernel), else a directory
  i=$(gitsrc_index "$s")
  if [[ "$i" == 9999 && ( "$s" == */*/* || "$s" == /* || "$s" == .* || "$s" == "~"* || -d "$s" ) ]]; then
    i=dir
  fi
  if [[ "$i" != dir ]]; then
    [[ "$i" != 9999 ]] || anfs_die_next "anfs source list" "source '$s' not found"
    _TOOL_SRC_ID="$s"
    gitsrc_dir_reply "$s"
    d="$REPLY"
  else
    d="$s"
  fi
  d=$(anfs_canon "$d") || anfs_die "source directory $(anfs_display "$1") not found"
  # a directory that is a listed source's is that source
  if [[ -z "$_TOOL_SRC_ID" ]]; then
    for i in "${!GITSRC_NAMES[@]}"; do
      gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
      [[ "$(anfs_canon "$REPLY" 2>/dev/null)" != "$d" ]] || { _TOOL_SRC_ID="${GITSRC_NAMES[$i]}"; break; }
    done
  fi
  REPLY="$d"
}

# <text> with its #{{if records}} ... [#{{else}} ...] #{{end}} blocks (each marker a line of its
# own) kept or dropped by _TOOL_RECORDS, the markers gone; into REPLY
_anfs_tool_blocks() {
  local line out="" keep=true
  [[ "$1" == *'#{{if '* ]] || { REPLY="$1"; return 0; }
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "${line#"${line%%[![:space:]]*}"}" in
      '#{{if records}}') keep=$_TOOL_RECORDS; continue ;;
      '#{{else}}') $keep && keep=false || keep=true; continue ;;
      '#{{end}}') keep=true; continue ;;
    esac
    ! $keep || out+="$line"$'\n'
  done <<< "$1"
  [[ "$1" == *$'\n' ]] || out="${out%$'\n'}"
  REPLY="$out"
}

# <text> with the placeholders replaced, into REPLY
_anfs_tool_fill() {
  local s="$1"
  s="${s//\{\{OWNER\}\}/${_TOOL_UP#ANFS_}}"
  s="${s//\{\{TOOL\}\}/$_TOOL_UP}"
  s="${s//\{\{tool\}\}/$_TOOL_NAME}"
  s="${s//\{\{description\}\}/$_TOOL_DESC}"
  s="${s//\{\{author\}\}/$_TOOL_AUTHOR}"
  REPLY="$s"
}

# anfs tool new <name> [--source S] [--description TEXT]
anfs_tool_new() {
  local name="$1" src dir tmp f rel content i
  [[ "$name" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ && ${#name} -le 24 ]] ||
    cli_usage_err "a tool's name is lower case letters, digits and -, 2 to 24 long, a letter first"
  [[ "$name" != anfs-* ]] ||
    cli_usage_err "anfs-<name> is a command of anfs's (anfs <name>); the generator does not write one yet"
  _TOOL_NAME="$name"
  # its variables are ANFS_<TOOL>_* (anfs-5q0ek): never a base's or core's own first word
  _anfs_tool_reserved "$name" || cli_usage_err "$name is reserved: ANFS_${REPLY}_* is core's ($(_anfs_tool_reserved_words | tr '\n' ' ' | sed 's/ $//'))"
  anfs_tool_prefix "$name"; _TOOL_UP="$REPLY"
  _TOOL_DESC="${CLI_OPT[description]:-$name, an anfs tool}"
  [[ "$_TOOL_DESC" != *$'\n'* && ${#_TOOL_DESC} -lt 80 ]] ||
    cli_usage_err "the description is one line, under 80 characters"
  [[ "$_TOOL_DESC" != *[\"\\\$\`]* ]] ||
    cli_usage_err "the description has no \", \\, \$ or backquote"
  _TOOL_AUTHOR="${USER:-$(id -un 2>/dev/null || echo anfs)}"
  _TOOL_RECORDS="${CLI_OPT[records]:-false}"
  [[ -d "$_ANFS_TOOL_TEMPLATE" ]] || anfs_fail 69 "$_ANFS_LIB_DIR is out of date (no tool/template); install anfs/core again"

  _anfs_tool_source "${CLI_OPT[source]:-}"
  src="$REPLY"
  dir="$src/packages/$name"
  [[ ! -e "$dir" ]] || anfs_fail 73 "$(anfs_display "$dir") is there already"
  # another source's package of the name: one of the same organisation's is refused (a name two
  # of an organisation's sources define is: resolve.sh); another organisation's would shadow it,
  # or be shadowed
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_NAMES[$i]}" != "$_TOOL_SRC_ID" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    [[ -f "$REPLY/packages/$name/package.yml" ]] || continue
    if [[ -n "$_TOOL_SRC_ID" && "${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}" == "${_TOOL_SRC_ID%%/*}" ]]; then
      anfs_fail 73 "${GITSRC_NAMES[$i]} has a package $name: ${_TOOL_SRC_ID%%/*}/$name would be defined by two of ${_TOOL_SRC_ID%%/*}'s sources"
    fi
    anfs_warn "${GITSRC_NAMES[$i]} has a package $name too"
  done

  # written beside, then moved into place: a failure leaves nothing half-made
  mkdir -p "$src/packages"
  tmp=$(mktemp -d "$src/packages/.$name.XXXXXX")
  (
    cd "$_ANFS_TOOL_TEMPLATE"
    find . -type f | LC_ALL=C sort
  ) | while IFS= read -r rel; do
    rel="${rel#./}"
    _anfs_tool_fill "$rel"; f="$tmp/$REPLY"
    mkdir -p "${f%/*}"
    content=$(cat "$_ANFS_TOOL_TEMPLATE/$rel"; echo x)
    _anfs_tool_blocks "${content%x}"
    _anfs_tool_fill "$REPLY"
    printf '%s' "$REPLY" > "$f"
    [[ ! -x "$_ANFS_TOOL_TEMPLATE/$rel" ]] || chmod +x "$f"
  done
  if grep -rqF '{{' "$tmp"; then
    rm -rf "$tmp"
    anfs_die "the template left a placeholder unfilled (lib/anfs/tool/template)"
  fi
  mv "$tmp" "$dir" || { rm -rf "$tmp"; anfs_die "could not write $(anfs_display "$dir")"; }
  anfs_wrote "$dir"

  anfs_item_width "$name"
  anfs_item "$name" created "$(anfs_display "$dir")"
  anfs_result package "${_TOOL_SRC_ID:+${_TOOL_SRC_ID%%/*}/}$name" path "$dir"
  if [[ -n "$_TOOL_SRC_ID" ]]; then anfs_next "ppm install ${_TOOL_SRC_ID%%/*}/$name"
  else anfs_next "anfs tool validate $(anfs_display "$dir")"
  fi
}

# --- check --------------------------------------------------------------------------------------

# The package directory <spec> names, into REPLY: a directory with a package.yml, <org>/<name>
# (whichever of the organisation's sources holds it), or a bare name (the highest-priority
# organisation's; an explicit one's only by its full name). The lookup is resolve.sh's.
_anfs_tool_package() {
  local spec="$1" m
  if [[ -f "$spec/package.yml" ]]; then REPLY=$(anfs_canon "$spec"); return 0; fi
  gitsrc_collect
  m=$(_ANFS_NAME_NEST=false _ANFS_RESOLVE_MARKER=package.yml; anfs_sources packages && anfs_find packages "$spec") || return 1
  m="${m%%$'\n'*}"
  REPLY="${m##*$'\t'}"
  [[ -f "$REPLY/package.yml" ]]
}

# A row: <thing> <rule> <status> <detail> (the thing the package's id, or one of its tools), the
# validate group's (lib/anfs/validate.sh: THING RULE STATUS DETAIL)
_tc_row() { anfs_finding "$1" "$2" "$3" "$4"; }

# Lines and widest line of a file (escape codes left out of the width), into _TC_N and _TC_W
_tc_size() {
  local l n=0 w=0
  while IFS= read -r l || [[ -n "$l" ]]; do
    n=$((n + 1))
    (( ${#l} <= w )) || w=${#l}
  done < <(sed $'s/\x1b\\[[0-9;]*m//g' "$1")
  _TC_N=$n _TC_W=$w
}

# Run <bin> <args...> in the temp HOME, clean: stdout to $_TC_T/out, stderr to $_TC_T/err, the exit
# status in _TC_RC. Extra environment: _TC_ENV (NAME=value words).
_tc_run() {
  local -a to=()
  [[ -z "$_TC_TIMEOUT" ]] || to=("$_TC_TIMEOUT" 20)
  _TC_RC=0
  env -i HOME="$_TC_H" PATH="$_TC_PATH" USER="${USER:-}" LOGNAME="${LOGNAME:-}" \
    TMPDIR="$_TC_T/tmp" LANG="${LANG:-en_US.UTF-8}" ${LC_ALL:+LC_ALL="$LC_ALL"} TERM=dumb COLUMNS=80 \
    XDG_CONFIG_HOME="$_TC_H/.config" XDG_DATA_HOME="$_TC_H/.local/share" \
    XDG_STATE_HOME="$_TC_H/.local/state" XDG_CACHE_HOME="$_TC_H/.cache" XDG_RUNTIME_DIR="$_TC_T/run" \
    ANFS_LIB="$_TC_LIB" _ANFS_MACHINE_DEFAULT= ANFS_LOG=off ANFS_EVENT_LOG=off "${_TC_ENV[@]}" \
    "${to[@]}" "$@" </dev/null >"$_TC_T/out" 2>"$_TC_T/err" || _TC_RC=$?
}

# What ppm says of package <dir>, a checkout's (`ppm show <dir> --json`'s object: its title,
# scripts, kinds and onboard questions) into _TC_SHOW, once per package: package.yml is ppm's
# (core AGENTS.md, "One tool keeps each kind"; anfs-y7xwg). {} when ppm cannot say.
_tc_show() {
  [[ "${_TC_SHOW_FOR:-}" != "$1" || -z "${_TC_SHOW:-}" ]] || return 0
  _TC_SHOW_FOR="$1"
  anfs_tool_bin ppm
  _TC_SHOW=$(ANFS_LIB="$_ANFS_LIB_DIR" "$REPLY" show "$1" --json 2>/dev/null </dev/null | jq -c '.[0] // {}' 2>/dev/null) || _TC_SHOW=""
  [[ -n "$_TC_SHOW" ]] || _TC_SHOW='{}'
}

# The scripts of package <dir> (package.yml's meta.scripts, from ppm: executables that are not
# tools), as " a b " into REPLY: check skips them, and the benchmark set (lib/anfs/bench.sh)
_tc_scripts() {
  _tc_show "$1"
  REPLY=" $(jq -r '(.scripts // [])[]' <<< "$_TC_SHOW" | tr '\n' ' ') "
}

# The best wall-clock time of <runs> runs of <bin> <args...> (_tc_run's), ms, into REPLY: H3's
# measure, and the benchmark set's of each tool's -h (lib/anfs/bench.sh)
_tc_best() {
  local runs="$1" t0 t1 ms best=999999 k
  shift
  for (( k = 0; k < runs; k++ )); do
    t0=${EPOCHREALTIME/[.,]/}
    _tc_run "$@"
    t1=${EPOCHREALTIME/[.,]/}
    ms=$(( (t1 - t0) / 1000 ))
    (( ms >= best )) || best=$ms
  done
  REPLY=$best
}

# True when the last run's help (a command's -h) lists -n, --dry-run: a command that previews
_tc_previews() {
  grep -qE -- '(^|[[:space:]])-n, --dry-run([[:space:]]|$)' "$_TC_T/out" 2>/dev/null
}

# The PATH an action runs on (_tc_run_safe): the temp HOME's bin, bash and yq, /usr/bin, /bin
_tc_safe_path() {
  local c p
  mkdir -p "$_TC_T/safe"
  for c in bash yq; do
    p=$(command -v "$c" 2>/dev/null) || continue
    [[ -e "$_TC_T/safe/$c" ]] || ln -s "$p" "$_TC_T/safe/$c"
  done
  _TC_SAFE_PATH="$_TC_H/.local/bin:$_TC_T/safe:/usr/bin:/bin"
}

# _tc_run on the safe PATH
_tc_run_safe() {
  local keep="$_TC_PATH"
  _TC_PATH="$_TC_SAFE_PATH"
  _tc_run "$@"
  _TC_PATH="$keep"
}

# The package <dir> linked into a fresh temp HOME, file by file, as ppm links it; anfs's libraries
# linked whole (unless the package is the one that has them)
_tc_home() {
  local pkg="$1" rel
  _TC_T=$(mktemp -d "${TMPDIR:-/tmp}/anfs-tool-validate.XXXXXX")
  _TC_T=$(anfs_canon "$_TC_T")
  _TC_H="$_TC_T/home"
  mkdir -p "$_TC_H/.local/lib" "$_TC_H/.local/bin" "$_TC_T/tmp" "$_TC_T/run"
  chmod 700 "$_TC_T/run"
  if [[ -d "$pkg/home" ]]; then
    while IFS= read -r rel; do
      rel="${rel#./}"
      mkdir -p "$_TC_H/${rel%/*}"
      ln -s "$pkg/home/$rel" "$_TC_H/$rel"
    done < <(cd "$pkg/home" && find . \( -type f -o -type l \) ! -name .DS_Store)
  fi
  # the library is this run's (ANFS_LIB in the tool's environment: core AGENTS.md, "Where the library is")
  _TC_LIB=$(anfs_canon "$_ANFS_LIB_DIR")
  # no sources: a tool finds none to read, and none to pull (the tool's own list too: the
  # environment's _ANFS_MACHINE_DEFAULT, empty, in _tc_run)
  mkdir -p "$_TC_H/.config/anfs"
  rm -f "$_TC_H/.config/anfs/machine.yml"
  # the caller's own bin is not on the path: what runs is what the temp HOME has, and the system's
  local p out=""
  local IFS=:
  for p in $PATH; do
    [[ "$p" != "$HOME/.local/bin" && "$p" != "$_ANFS_HOME_REAL/.local/bin" ]] || continue
    out+="${out:+:}$p"
  done
  _TC_PATH="$_TC_H/.local/bin:$out"
}

# The package-level checks of <dir>. package.yml's own (it parses with a version, the
# description, meta.anfs.min) are ppm's: `ppm validate <dir> --json`'s rows
# (lib/ppm/validate.sh), relayed as they are (tool ppm), anfs.min's after the onboard row
_tc_package() {
  local pkg="$1" id="$2" name="${1##*/}" json err why th rule status detail file field fix tool
  local -a later=()
  anfs_tool_bin ppm
  err=$(mktemp "${TMPDIR:-/tmp}/anfs-tool-validate.XXXXXX")
  json=$(ANFS_LIB="$_ANFS_LIB_DIR" _ANFS_TABLE=json "$REPLY" package validate "$pkg" --json 2>"$err" </dev/null) || true
  IFS= read -r why < "$err" || true
  rm -f "$err"
  if ! jq -e 'type == "array"' <<< "$json" >/dev/null 2>&1; then
    _tc_row "$id" package.yml fail "ppm validate cannot check it: ${why:-no rows}"
    json='[]'
  fi
  while IFS=$'\x1f' read -r -d $'\x1e' th rule status detail file field fix tool; do
    [[ -n "$rule" ]] || continue
    if [[ "$rule" == anfs.min ]]; then later+=("$rule"$'\x1f'"$status"$'\x1f'"$detail"$'\x1f'"$file"$'\x1f'"$field"$'\x1f'"$fix"$'\x1f'"$tool"); continue; fi
    anfs_finding "$id" "$rule" "$status" "$detail" ${file:+file="$file"} ${field:+field="$field"} ${fix:+fix="$fix"} tool="${tool:-ppm}"
  done < <(jq -j '.[] | [.thing, .rule, .status, .detail, .file, .field, .fix, .tool] | map(. // "" | tostring)
    | join("\u001f") + "\u001e"' <<< "$json")
  _tc_onboard "$pkg" "$id"
  for json in "${later[@]}"; do
    IFS=$'\x1f' read -r rule status detail file field fix tool <<< "$json"
    anfs_finding "$id" "$rule" "$status" "$detail" ${file:+file="$file"} ${field:+field="$field"} ${fix:+fix="$fix"} tool="${tool:-ppm}"
  done
  _tc_columns "$pkg" "$id"
  _tc_keeps "$pkg" "$id"
  _tc_store_side "$pkg" "$id"
  local -a bats=()
  [[ ! -d "$pkg/tests" ]] || mapfile -t bats < <(find "$pkg/tests" -maxdepth 1 -name '*.bats' | sort)
  if [[ ${#bats[@]} -gt 0 ]]; then
    _tc_row "$id" tests ok "${#bats[@]} bats file$( (( ${#bats[@]} == 1 )) || echo s) in tests/"
  else
    _tc_row "$id" tests fail "no tests/*.bats"
  fi
}

# The skill that teaches agents the tool (anfs-fk39q Q11): package.yml's meta.skill names it (a
# psm address that a source has: skills/<name>/SKILL.md), or meta.no_skill says why it needs none
# (its --help is enough: the row shows the why). A package names it for this check alone: it never
# installs it (a space's psm.skills does, wsm's). Neither, a skill no source has, or an empty why:
# a fail.
# Usage: _tc_skill <package dir> <id>
_tc_skill() {
  local f="$1/package.yml" sk why
  sk=$(yq -r '.meta.skill // ""' "$f" 2>/dev/null) || sk=""
  why=$(yq -r '.meta.no_skill // "" | tostring' "$f" 2>/dev/null) || why=""
  if [[ -n "$sk" && -n "$why" ]]; then
    anfs_finding "$2" skill fail "meta.skill and meta.no_skill both: name its skill or say why it needs none" file="$f" field=meta.skill
  elif [[ -n "$sk" ]]; then
    declare -F anfs_skill_parse >/dev/null || . "$_ANFS_LIB_DIR/skill.sh"
    if anfs_skill_parse "$sk" 2>/dev/null && [[ "$ANFS_SKILL_HOW" == link ]]; then
      anfs_finding "$2" skill ok "$ANFS_SKILL_ADDR" file="$f" field=meta.skill
    else
      local err="${ANFS_SKILL_ERR:-}"
      [[ -n "$err" ]] || err="no source has it as skills/$sk/SKILL.md"
      anfs_finding "$2" skill fail "meta.skill: $sk: $err" file="$f" field=meta.skill fix="psm ls --all"
    fi
  elif yq -e '.meta | has("no_skill")' "$f" >/dev/null 2>&1; then
    if [[ -n "${why// /}" && "$why" != null ]]; then
      anfs_finding "$2" skill ok "none: $why" file="$f" field=meta.no_skill
    else
      anfs_finding "$2" skill fail "meta.no_skill is empty: say why it needs no skill (its --help is enough...)" file="$f" field=meta.no_skill
    fi
  else
    anfs_finding "$2" skill fail "no skill named: meta.skill: <its skill> (the psm-skills skill), or meta.no_skill: \"<why none>\"" file="$f" field=meta.skill
  fi
}

# The columns row: every list's headers are words of columns.yml (anfs_tool_columns)
_tc_columns() {
  local pkg="$1" id="$2" name="${1##*/}" vocab out
  local -a bad=()
  anfs_tool_columns_file; vocab="$REPLY"
  if ! out=$(anfs_tool_columns "$vocab" "$pkg"); then
    _tc_row "$id" columns fail "cannot read the vocabulary, $vocab"
    return 0
  fi
  [[ -z "$out" ]] || mapfile -t bad <<< "$out"
  if [[ ${#bad[@]} -gt 0 ]]; then
    _tc_row "$id" columns fail "$(_tc_some "${bad[@]#*/home/}")"
  else
    _tc_row "$id" columns ok "every list's headers are words of columns.yml"
  fi
}

# The keeps row (core AGENTS.md, "One tool keeps each kind"; lib/anfs/ownership.sh, anfs-860hm):
# the package's code against what every package declares it keeps (its checkout's, the library's
# checkout's, every source's), and the paths it hands out in --json (a key file, manifest or
# <x>_file of a package that keeps a kind, never a record's path: Q10); a hit its checkout's
# .ownership-allow does not list fails, as tests/ownership.sh does
_tc_keeps() {
  local pkg="$1" id="$2" repo rel tmp d f t w l key
  local -a decl=() new=()
  local -A allowed=() known=()
  if ! repo=$(git -C "$pkg" rev-parse --show-toplevel 2>/dev/null); then
    _tc_row "$id" keeps skip "not in a git checkout (the ratchet is a checkout's .ownership-allow)"
    return 0
  fi
  repo=$(anfs_canon "$repo") rel=$(anfs_canon "$pkg")
  rel="${rel#"$repo"/}"
  # shellcheck source=ownership.sh
  source "$_ANFS_LIB_DIR/ownership.sh"
  d=$(anfs_canon "$_ANFS_LIB_DIR")
  decl=("$repo" "${d%/distro/lib/anfs}")
  for d in "$_ANFS_SOURCES_DIR"/*/*/; do [[ ! -d "${d}packages" ]] || decl+=("${d%/}"); done
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/anfs-keeps.XXXXXX")
  anfs_ownership_rules "${decl[@]}" > "$tmp/rules"
  anfs_ownership_scan "$repo" "$tmp/rules" "$rel" > "$tmp/hits"
  anfs_ownership_handouts "$repo" "$rel" >> "$tmp/hits"
  if [[ -f "$repo/.ownership-allow" ]]; then
    while read -r key _; do [[ -z "$key" || "$key" == \#* ]] || allowed[$key]=1; done < "$repo/.ownership-allow"
  fi
  while IFS=$'\t' read -r f t w l; do
    key="$f:$t:$w"
    if [[ -n "${allowed[$key]:-}" ]]; then known[$key]=1
    elif [[ "$w" == handout ]]; then new+=("${f#"$rel"/}:${l%% *} hands out a path (${l#* })")
    else new+=("${f#"$rel"/}:$l $t's $w")
    fi
  done < "$tmp/hits"
  rm -rf "$tmp"
  if (( ${#new[@]} )); then
    _tc_row "$id" keeps fail "touches what another tool keeps, or hands out a path in --json: $(_tc_some "${new[@]}") (its commands, the data not the path, or .ownership-allow with an item)"
  else
    _tc_row "$id" keeps ok "no other tool's files$( (( ${#known[@]} == 0 )) || echo "; ${#known[@]} known debt$( (( ${#known[@]} == 1 )) || echo s) in .ownership-allow")"
  fi
}

# The store-side row (core AGENTS.md, "The document layers"; lib/anfs/ownership.sh, anfs-tzel4):
# the package's code against the kinds every package declares with store: (the store tool naming
# another kind's place or field) and the id grammar's shape (a copy); a hit its checkout's
# .store-side-allow does not list fails, as tests/store-side.sh does
_tc_store_side() {
  local pkg="$1" id="$2" repo rel tmp d f k w l key
  local -a decl=() new=()
  local -A allowed=() known=()
  if ! repo=$(git -C "$pkg" rev-parse --show-toplevel 2>/dev/null); then
    _tc_row "$id" store-side skip "not in a git checkout (the ratchet is a checkout's .store-side-allow)"
    return 0
  fi
  repo=$(anfs_canon "$repo") rel=$(anfs_canon "$pkg")
  rel="${rel#"$repo"/}"
  # shellcheck source=ownership.sh
  source "$_ANFS_LIB_DIR/ownership.sh"
  d=$(anfs_canon "$_ANFS_LIB_DIR")
  decl=("$repo" "${d%/distro/lib/anfs}")
  for d in "$_ANFS_SOURCES_DIR"/*/*/; do [[ ! -d "${d}packages" ]] || decl+=("${d%/}"); done
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/anfs-store-side.XXXXXX")
  anfs_ownership_store_rules "${decl[@]}" > "$tmp/rules"
  anfs_ownership_store_scan "$repo" "$tmp/rules" "$rel" > "$tmp/hits"
  if [[ -f "$repo/.store-side-allow" ]]; then
    while read -r key _; do [[ -z "$key" || "$key" == \#* ]] || allowed[$key]=1; done < "$repo/.store-side-allow"
  fi
  while IFS=$'\t' read -r f k w l; do
    key="$f:$k:$w"
    if [[ -n "${allowed[$key]:-}" ]]; then known[$key]=1
    elif [[ "$w" == id ]]; then new+=("${f#"$rel"/}:$l copies the id grammar")
    else new+=("${f#"$rel"/}:$l names the $k' $w")
    fi
  done < "$tmp/hits"
  rm -rf "$tmp"
  if (( ${#new[@]} )); then
    _tc_row "$id" store-side fail "the store engine keeps bytes, not meaning: $(_tc_some "${new[@]}") (the kind's tool, its declared place, dsm store show's grammar, or .store-side-allow with an item)"
  else
    _tc_row "$id" store-side ok "no other kind's place or field, no copy of the id grammar$( (( ${#known[@]} == 0 )) || echo "; ${#known[@]} known debt$( (( ${#known[@]} == 1 )) || echo s) in .store-side-allow")"
  fi
}

# Onboarding's text is a newcomer's (skills/anfs-tool, "Onboarding text"): every declared question
# of the package's onboard steps has a prompt and a help (why it is asked), names no tool (core's,
# or a command the package ships) in either, has no <org>/<name> id in its prompt, and no listed
# choice shows a <org>/<name> id as its label. A row only when the package declares questions.
_tc_onboard() {
  local pkg="$1" id="$2" name="${1##*/}" n bad q
  # the questions as ppm hands them out (ppm show <dir> --json: questions, as written)
  _tc_show "$pkg"
  q=$(jq -c '.questions // []' <<< "$_TC_SHOW" 2>/dev/null) || q='[]'
  n=$(jq -r 'length' <<< "$q" 2>/dev/null || echo 0)
  [[ "$n" =~ ^[0-9]+$ && "$n" -gt 0 ]] || return 0
  bad=$(jq -r '.[] | select((.prompt // "") == "" or (.help // "") == "") | .name' <<< "$q" 2>/dev/null | paste -sd' ' -)
  if [[ -n "$bad" ]]; then
    _tc_row "$id" onboard fail "a question without a prompt or a help (why it is asked): $bad"
    return 0
  fi
  # no tool's name (core's tools, the package's own commands) in a prompt or its help, no
  # <org>/<name> id in a prompt: a newcomer has never heard of them. A tool's name counts as written
  # (case-sensitive: "Acme", the product, is not the command acme) or in backticks (any
  # case); a word that is a package's title (title: in its source's packages) is a product's name.
  local tools="anfs ppm pcm pmm psm wsm stm" titles="" f
  local -a sibs=()
  for f in "$pkg"/home/.local/bin/*; do [[ ! -f "$f" ]] || tools+=" ${f##*/}"; done
  # the sibling packages' titles, from ppm (one ppm show for them all)
  for f in "${pkg%/*}"/*/; do [[ ! -f "${f}package.yml" ]] || sibs+=("${f%/}"); done
  if (( ${#sibs[@]} )); then
    anfs_tool_bin ppm
    titles=$(ANFS_LIB="$_ANFS_LIB_DIR" "$REPLY" show "${sibs[@]}" --json 2>/dev/null </dev/null |
      jq -j '.[] | (.title // "") + "\u001f"' 2>/dev/null) || titles=""
  fi
  bad=$(jq -r '.[] | [.name, (.prompt // ""), (.help // "")] | @tsv' <<< "$q" 2>/dev/null |
    awk -F'\t' -v tools="$tools" -v titles="$titles" '
      BEGIN { n = split(tools, t, " "); m = split(titles, tl, "\037"); for (i = 1; i <= m; i++) title[tl[i]] = 1 }
      function named(w,  i) { for (i = 1; i <= n; i++) if (w == t[i]) return t[i]; return "" }
      { text = " " $2 " " $3 " "; hit = ""
        while (!hit && match(text, /`[^`]*`/)) {
          code = tolower(substr(text, RSTART + 1, RLENGTH - 2))
          text = substr(text, 1, RSTART - 1) " " substr(text, RSTART + RLENGTH)
          gsub(/[^a-z0-9\/_-]+/, " ", code); k = split(code, cw, " ")
          for (j = 1; j <= k && !hit; j++) hit = named(cw[j])
        }
        gsub(/[^A-Za-z0-9\/-]+/, " ", text); k = split(text, w, " ")
        for (j = 1; j <= k && !hit; j++) if (!(w[j] in title)) hit = named(w[j])
        if (hit != "") { print $1 ": names " hit; next }
        if (match(" " $2 " ", /[ (][a-z][a-z0-9-]*\/[a-z0-9][a-z0-9-]*[ ),.?:]/)) { print $1 ": an id in its prompt"; next } }' |
    paste -sd' ' -)
  if [[ -n "$bad" ]]; then
    _tc_row "$id" onboard fail "a question a newcomer cannot read (a tool's name or an id): $bad"
    return 0
  fi
  bad=$(jq -r '.[] | .name as $q | .choices | select(type == "array") | .[] |
      ((select(type == "object") | (.label // .value // "" | tostring)),
       (select(type != "object" and type != "array" and . != null) | tostring | sub(": .*"; ""))) |
      select(test("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")) | "\($q): \(.)"' <<< "$q" 2>/dev/null | paste -sd' ' -)
  if [[ -n "$bad" ]]; then
    _tc_row "$id" onboard fail "a choice labelled with an id, not a name a person knows: $bad"
    return 0
  fi
  _tc_row "$id" onboard ok "$n question$( (( n == 1 )) || echo s), each with a prompt and a help; no tool names or ids; choices named"
}

# The code of tool <t> in package <dir>: its command, its libraries (lib/anfs/tools/<t>/) and the core
# libraries it sources by name, one per line;
# with <all>, every library the package ships (a tool declared in a shared one: iso's lib/anfs/iso.sh)
_tc_code() {
  printf '%s\n' "$1/home/.local/bin/$2"
  if [[ -n "${3:-}" ]]; then
    [[ ! -d "$1/home/.local/lib" ]] || find "$1/home/.local/lib" -type f -name '*.sh' ! -path '*/template/*'
  else
    # every file, as settings.bats reads it (pcm's edges/cloudflare-tunnel has no .sh)
    [[ ! -d "$1/home/.local/lib/anfs/tools/$2" ]] || find "$1/home/.local/lib/anfs/tools/$2" -type f ! -path '*/template/*'
  fi
  # a core library the command sources by name for its own work (anfs/tool's anfs-tool: tool.sh),
  # beyond the bootstrap's loop: its code too
  local l
  [[ ! -f "$1/home/.local/bin/$2" ]] ||
    while IFS= read -r l; do
      [[ ! -f "$_ANFS_LIB_DIR/$l" ]] || printf '%s\n' "$_ANFS_LIB_DIR/$l"
    done < <(sed -n 's|^[[:space:]]*source "\$_ANFS_LIB_DIR/\([a-z0-9_-]*\.sh\)".*|\1|p' "$1/home/.local/bin/$2" | sort -u)
}

# The static checks of tool <t>; true when it is a cli.sh tool (the run checks follow)
_tc_static() {
  local pkg="$1" t="$2" id="$3" lib missing="" f env up n undoc="" extra="" unpref=""
  local -a code all
  mapfile -t code < <(_tc_code "$pkg" "$t")
  mapfile -t all < <(_tc_code "$pkg" "$t" all)
  # sourced by name, or by a loop's word (for _lib in log cli table; do source ".../$_lib.sh")
  local srcs
  srcs=$(grep -hE '(^|[[:space:];])(source|\.)[[:space:]]|for[[:space:]]+[A-Za-z_]+[[:space:]]+in[[:space:]]' "${all[@]}" 2>/dev/null || true)
  for lib in bash paths log cli; do
    grep -qwE -- "$lib(\.sh)?" <<< "$srcs" || missing+=" $lib.sh"
  done
  grep -q 'cli_cmd ' "${all[@]}" 2>/dev/null || missing+=" cli_cmd"
  grep -q 'cli_dispatch' "${all[@]}" 2>/dev/null || missing+=" cli_dispatch"
  local cli=true
  if [[ -n "$missing" ]]; then
    _tc_row "$t" libraries fail "no${missing}"
    cli=false
  else
    _tc_row "$t" libraries ok "bash paths log cli; cli_cmd, cli_dispatch"
  fi

  # settings: every one read is documented, every one documented is read, each named for the tool;
  # the file if and only if the config group
  env="$pkg/home/.config/anfs/tools/$t/$t.env"
  anfs_tool_prefix "$t"; up="$REPLY"
  local declares=false
  # a call, not a mention (a comment, a message: this file's own)
  grep -Eq '^[^#]*(^|[;|&! ]|\|\|)[[:space:]]*anfs_config_declare([[:space:]]*$|[[:space:];])' "${code[@]}" 2>/dev/null && declares=true
  if [[ -f "$env" ]]; then
    for n in $(anfs_tool_read_settings "$t" "$env" "${code[@]}"); do
      anfs_tool_file_settings "$env" | grep -qx "$n" || undoc+=" $n"
    done
    for n in $(anfs_tool_file_settings "$env") $(anfs_tool_context_settings "$env"); do
      [[ "$n" == HOMEBREW_* && "$t" == anfs ]] && continue
      [[ "$n" == "${up}_"* ]] || unpref+=" $n"
    done
    for n in $(anfs_tool_file_settings "$env") $(anfs_tool_internal_settings "$env"); do
      [[ "$n" == HOMEBREW_* && "$t" == anfs ]] && continue
      grep -qw -- "$n" "${code[@]}" 2>/dev/null || extra+=" $n"
    done
    if [[ -n "$undoc$extra$unpref" ]]; then
      _tc_row "$t" settings fail "$(_tc_join "${undoc:+undocumented:$undoc}" "${extra:+not read:$extra}" "${unpref:+not ${up}_:$unpref}")"
    elif ! $declares; then
      _tc_row "$t" settings fail "ships $t.env without the config group (anfs_config_declare)"
    else
      _tc_row "$t" settings ok "$(anfs_tool_file_settings "$env" | wc -l | tr -d ' ') in $t.env"
    fi
  else
    n=$(anfs_tool_read_settings "$t" - "${code[@]}" | tr '\n' ' ')
    undoc=" $n"
    if [[ -n "$n" ]]; then _tc_row "$t" settings fail "reads ${n% } and ships no $t.env"
    elif $declares; then _tc_row "$t" settings fail "the config group, and no $t.env"
    else _tc_row "$t" settings ok "none"
    fi
  fi

  # variables (anfs-5q0ek Q16): every ANFS_<TOOL>_ name the code reads is declared (a setting, a
  # context value, an internal) or derived (its directories, its debug switch); every internal it
  # declares is _-named; an internal read with a default (from the environment) is a declared one
  local vbad="" vint="" vread="" decl
  decl=" $( { anfs_tool_file_settings "$env" 2>/dev/null; anfs_tool_context_settings "$env"; anfs_tool_internal_settings "$env"; } | tr '\n' ' ') "
  for n in $(grep -hoE "\\\$\\{?${up}_[A-Z0-9_]*[A-Z0-9]" "${code[@]}" 2>/dev/null | sed -E 's/^\$\{?//' | sort -u); do
    anfs_tool_derived_name "$t" "$n" && continue
    [[ " $undoc " == *" $n "* ]] && continue   # the settings row's already
    [[ "$decl" == *" $n "* ]] || vbad+=" $n"
  done
  for n in $(anfs_tool_internal_settings "$env"); do [[ "$n" == _* ]] || vint+=" $n"; done
  local own="_${up#ANFS_}_"; [[ "$t" != anfs ]] || own="_ANFS_"
  # only a default that is a value marks a hook: ${_T_X:-} is set -u's guard on a per-run variable
  for n in $(grep -hoE "\\\$\\{${own}[A-Z0-9_]+:?[-=][^}]" "${code[@]}" 2>/dev/null | sed -E 's/^\$\{//; s/:?[-=].$//' | sort -u); do
    [[ "$decl" == *" $n "* ]] || vread+=" $n"
  done
  if [[ -n "$vbad$vint$vread" ]]; then
    _tc_row "$t" variables fail "$(_tc_join "${vbad:+undeclared:$vbad}" "${vint:+internal not _:$vint}" "${vread:+internal read from the environment, not declared:$vread}")"
  else
    _tc_row "$t" variables ok "every ${up}_ name declared or derived; internals _-named"
  fi

  # completion: anfs_complete <tool> in the package's shell files (anfs-<name>: through anfs)
  if [[ "$t" == anfs-* ]]; then
    _tc_row "$t" completion ok "through anfs (anfs __complete ${t#anfs-})"
  elif grep -rqsE "^[[:space:]]*anfs_complete[[:space:]]+$t([[:space:]]|$)" "$pkg/home/.config/sh" "$pkg/home/.config/zsh" 2>/dev/null; then
    _tc_row "$t" completion ok "anfs_complete $t"
  else
    _tc_row "$t" completion fail "no anfs_complete $t in home/.config/sh/20-tools/"
  fi

  # E1: no Error: lines of its own
  f=$(grep -nE "(echo|printf)[^#]*[\"']Error[: ]" "${code[@]}" 2>/dev/null | head -3 |
    sed -E "s|^$pkg/home/||; s|^([^:]*:[0-9]+):.*|\1|" | tr '\n' ' ')
  if [[ -n "$f" ]]; then _tc_row "$t" errors fail "an Error: line (anfs_die): ${f% }"
  else _tc_row "$t" errors ok "no Error: lines"
  fi

# cd (anfs-glxb9 Q6): a place a tool names by its name it goes to by it. Every `<noun> cd` has its
# resolver (its noun's path, else its show: anfs path cd's path show), every `<noun> path` that
# prints a directory (not declared --file) its cd, no file of the package's sh/20-tools/ runs
# `builtin cd` itself (core's shell init generates the function: _anfs_cd), and a cd's or path's
# argument completes (its x-anfs-kind). arg-kind (Q8): an argument named for one of the tool's
# own kinds' nouns, or id or ref, completes too. fail for each one that does not.
# Usage: _tc_cd <tool> <bin> [noun...]
_tc_cd() {
  local t="$1" bin="$2" name f
  shift 2
  local -a cds=() nocd=() noresolver=() bare=() selfcd=() objs=() noobj=()
  local -A files=()
  _tc_run "$bin" __files
  while IFS= read -r -d '' name; do files[$name]=1; done < "$_TC_T/out"
  _tc_run "$bin" __schema
  if (( _TC_RC != 0 )) || ! jq -e .methods "$_TC_T/out" >/dev/null 2>&1; then
    _tc_row "$t" cd skip "no __schema (exit $_TC_RC)"
    _tc_row "$t" arg-kind skip "no __schema (exit $_TC_RC)"
    return 0
  fi
  local nouns=" $* id ref " kind cmd arg
  # each method: its command's full words, the argument's word and its kind (- for none); a
  # method with no argument: one row, the word empty
  while IFS=$'\t' read -r cmd arg kind; do
    if [[ "$cmd" == cd || "$cmd" == *" cd" ]]; then
      [[ " ${cds[*]} " == *" $cmd "* ]] || cds+=("$cmd")
    fi
    [[ -n "$arg" ]] || continue
    if [[ "$cmd" == cd || "$cmd" == *" cd" || "$cmd" == path || "$cmd" == *" path" ]]; then
      [[ "$kind" != - ]] || bare+=("$cmd ${arg^^}")
    elif [[ "$nouns" == *" $arg "* ]]; then
      objs+=("$cmd ${arg^^}")
      [[ "$kind" != - ]] || noobj+=("$cmd ${arg^^}")
    fi
  done < <(jq -r '(.tool // "" | gsub(" "; ".")) as $p | .methods[] |
      (.name | ltrimstr($p + ".") | gsub("[.]"; " ")) as $c |
      ([.params[]? | select(."x-anfs-param" == "arg")] ) as $a |
      if ($a | length) == 0 then [$c, "", "-"] | join("\t")
      else $a[] | [$c, (.schema."x-anfs-arg" | gsub("[\\[\\]]|[.][.][.]"; "")), (.schema."x-anfs-kind" // "-")] | join("\t") end' \
      "$_TC_T/out" 2>/dev/null)
  # each command by its full words; __files names them as typed (the implicit noun left out)
  local -A have=() full=() fls=()
  local typed
  while IFS=$'\t' read -r cmd typed; do have[$cmd]=1; full[$typed]="$cmd"; done < <(jq -r '(.tool // "" | gsub(" "; ".")) as $p |
    .methods[] | [(.name | ltrimstr($p + ".") | gsub("[.]"; " ")), (."x-anfs-command" // "")] | join("\t")' "$_TC_T/out" 2>/dev/null)
  for typed in "${!files[@]}"; do fls[${full[$typed]:-$typed}]=1; done
  local n
  for cmd in "${cds[@]}"; do
    n="${cmd%cd}"
    [[ -n "${have[${n}path]:-}" || -n "${have[${n}show]:-}" ]] || noresolver+=("$cmd")
  done
  for cmd in "${!have[@]}"; do
    [[ "$cmd" == path || "$cmd" == *" path" ]] || continue
    [[ -z "${fls[$cmd]:-}" ]] || continue
    [[ -n "${have[${cmd%path}cd]:-}" ]] || nocd+=("$cmd")
  done
  if [[ -n "${_TC_PKG:-}" && -d "$_TC_PKG/home/.config/sh/20-tools" ]]; then
    for f in "$_TC_PKG"/home/.config/sh/20-tools/*; do
      [[ -f "$f" ]] || continue
      grep -qE '(^|[^A-Za-z0-9_#])builtin[[:space:]]+cd([[:space:]]|$)' "$f" && selfcd+=("${f##*/}")
    done
  fi
  local -a why=()
  [[ ${#noresolver[@]} -eq 0 ]] || why+=("a cd with no path or show: $(_tc_some "${noresolver[@]}")")
  [[ ${#nocd[@]} -eq 0 ]] || why+=("a path with no cd (a file's: --file): $(_tc_some "${nocd[@]}")")
  [[ ${#selfcd[@]} -eq 0 ]] || why+=("builtin cd in sh/20-tools (core's _anfs_cd does it): $(_tc_some "${selfcd[@]}")")
  [[ ${#bare[@]} -eq 0 ]] || why+=("an argument that does not complete: $(_tc_some "${bare[@]}")")
  if [[ ${#why[@]} -gt 0 ]]; then
    local w d=""
    for w in "${why[@]}"; do d+="${d:+; }$w"; done
    _tc_row "$t" cd fail "$d"
  elif [[ ${#cds[@]} -gt 0 ]]; then
    _tc_row "$t" cd ok "${#cds[@]} cd, each with its path: $(_tc_some "${cds[@]}")"
  else
    _tc_row "$t" cd skip "names no place (no path, no cd)"
  fi
  if [[ ${#noobj[@]} -gt 0 ]]; then
    _tc_row "$t" arg-kind fail "an object's argument that does not complete (complete_<word>): $(_tc_some "${noobj[@]}")"
  elif [[ ${#objs[@]} -gt 0 ]]; then
    _tc_row "$t" arg-kind ok "${#objs[@]} object arguments, each completes"
  else
    _tc_row "$t" arg-kind skip "no argument names one of its kinds, an id or a ref"
  fi
}

  # stack-blind (units/cli/07 4b): a claim is the caller's label, stored and matched as given; no
  # tool matches another's prefix. stack: is anfs's (lib/anfs/stacks.sh), space: wsm's
  local -a blind=()
  # its own code (a shared library is its owner's: lib/anfs/ is anfs's, so iso's rows do not
  # repeat anfs's)
  for f in "${code[@]}"; do
    case "$f" in */lib/anfs/stacks.sh|*/lib/anfs/tool.sh) ;; *) blind+=("$f") ;; esac
  done
  f=$(_tc_claim_matches "$t" "${blind[@]}" | head -3 | sed -E "s|^$pkg/home/||" | tr '\n' ' ')
  if [[ -n "$f" ]]; then _tc_row "$t" stack-blind fail "matches a caller's claim: ${f% }"
  else _tc_row "$t" stack-blind ok "matches no caller's claim (stack:, space:)"
  fi
  # a call to another tool's install or remove passes --by: its own label (MUST; a forgotten one
  # fails safe, recorded manual, so this is the guard)
  f=$(awk -v self="$t" -f "${_ANFS_TOOL_TEMPLATE%/*}/calls.awk" "${blind[@]}" 2>/dev/null |
    head -3 | sed -E "s|^$pkg/home/||" | tr '\n' ' ')
  if [[ -n "$f" ]]; then _tc_row "$t" calls fail "installs or removes through another tool without --by: ${f% }"
  else _tc_row "$t" calls ok "every call to another tool's install or remove passes --by"
  fi
  # a detail view goes through lib/anfs/detail.sh: no anfs_result in a cmd_*show* (the old way);
  # the dynamic half (_tc_detail) reports it
  _TC_SHOW_RESULT=$(awk '
    /^[[:space:]]*(function[[:space:]]+)?cmd_[A-Za-z0-9_]*show[A-Za-z0-9_]*[[:space:]]*\(\)/ {
      inside = 1; fn = $0; sub(/^[[:space:]]*(function[[:space:]]+)?/, "", fn); sub(/[[:space:]]*\(.*/, "", fn) }
    inside && /anfs_result/ && !/^[[:space:]]*#/ { print fn "=" FILENAME ":" FNR; n++ }
    inside && /^}/ { inside = 0 }
    n >= 9 { exit }' "${blind[@]}" 2>/dev/null | sed -E "s|=$pkg/home/|=|" | tr '\n' ' ')
  # host (anfs-dvzsb): the commands a job's sandbox refuses, as the tool declares them (cli.sh's
# --host: it changes the host, not the homes the sandbox moves; --bus: an act the host's anfsd
# must see), every one listed, so a review sees what the tool takes off the host. A list, never
# a fail: whether a command is the host's is the declaration's judgement.
# Usage: _tc_host <tool> <bin>
_tc_host() {
  local t="$1" bin="$2" name label
  local -a host=() bus=()
  _tc_run "$bin" __hosts
  while IFS=$'\t' read -r -d '' name label; do
    case "$label" in host) host+=("$name") ;; bus) bus+=("$name") ;; esac
  done < "$_TC_T/out"
  if (( ${#host[@]} + ${#bus[@]} == 0 )); then
    _tc_row "$t" host skip "changes nothing of the host's (no --host or --bus)"
    return 0
  fi
  local d="" h="" b=""
  for name in "${host[@]}"; do h+="${h:+, }$name"; done
  for name in "${bus[@]}"; do b+="${b:+, }$name"; done
  [[ -z "$h" ]] || d="--host: $h"
  [[ -z "$b" ]] || d+="${d:+; }--bus: $b"
  _tc_row "$t" host ok "refused in a job's sandbox: $d"
}

# space (anfs-0zvi6 Q13 b): the cmd_ functions that resolve a space or an organisation
  # themselves (scope.sh's anfs_active_space, anfs_active_org); the dynamic half checks that each
  # one's command declares the shared --space or --organization (cli.sh)
  _TC_SPACE_FNS=$(awk '
    /^[[:space:]]*(function[[:space:]]+)?cmd_[A-Za-z0-9_]*[[:space:]]*\(\)/ {
      inside = 1; fn = $0; sub(/^[[:space:]]*(function[[:space:]]+)?/, "", fn); sub(/[[:space:]]*\(.*/, "", fn) }
    inside && /(^|[^A-Za-z0-9_])anfs_active_(space|org)([^A-Za-z0-9_]|$)/ && !/^[[:space:]]*#/ { print fn }
    inside && /^}/ { inside = 0 }' "${blind[@]}" 2>/dev/null | sort -u | tr '\n' ' ')
  # a tool that records who asked takes --by: the dynamic half checks the commands. Recording is
  # using claims (record.sh's by: functions, its claim word check, resource.sh's install record,
  # or a --by of its own), not sourcing record.sh: a tool may take only its run lock or atomic
  # writes (a per-site lock)
  _TC_RECORDS=false
  local -a own=()
  for f in "${blind[@]}"; do
    case "$f" in */lib/anfs/record.sh|*/lib/anfs/resource.sh) ;; *) own+=("$f") ;; esac
  done
  [[ ${#own[@]} -eq 0 ]] || ! grep -hvE '^[[:space:]]*#' "${own[@]}" 2>/dev/null |
    grep -qE -- '(^|[^A-Za-z0-9_])(_?anfs_(record_(by|claim|unclaim|set_by|unclaimed|word)|def_(claim|rec_put|rec_unclaim))([^A-Za-z0-9_(]|$)|CLI_OPT\[by\]|--by[[:space:]]+[A-Z]+:)' ||
    _TC_RECORDS=true
  # --commit (anfs-cgaui): a tool that writes into a source records the paths (anfs_wrote) and
  # declares the commands (cli_cmd --writes-source); the dynamic half checks they offer --commit.
  # One that says "commit it in" and records nothing writes into a source undeclared (a warn)
  _TC_WROTE=false _TC_COMMIT_HINT=""
  if [[ ${#own[@]} -gt 0 ]]; then
    local -a mine=()
    for f in "${own[@]}"; do [[ "$f" == */lib/anfs/commit.sh ]] || mine+=("$f"); done
    if [[ ${#mine[@]} -gt 0 ]]; then
      # one process, read to the end (grep -q early in a pipe is SIGPIPE under pipefail)
      ! awk '!/^[[:space:]]*#/ && /(^|[^A-Za-z0-9_])anfs_wrote([^A-Za-z0-9_]|$)/ { f = 1; exit } END { exit !f }' \
        "${mine[@]}" 2>/dev/null || _TC_WROTE=true
      _TC_COMMIT_HINT=$(grep -HniE '(commit (it|them|the changes) in|commit it: git)' "${mine[@]}" 2>/dev/null |
        grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' | head -3 | cut -d: -f1,2 | sed -E "s|^$pkg/home/||" | tr '\n' ' ')
    fi
  fi
  $cli
}

# The lines of <files...> (file:line) that match a caller's claim prefix: stack: or space: (not
# [:space:]) on a line that compares (==, !=, =~, a case pattern, test(, startswith, select(,
# grep). wsm's own space: is its label, so it is not looked for in wsm. Comments left out.
# Usage: _tc_claim_matches <tool> <file>...
_tc_claim_matches() {
  local t="$1" pre='stack|space'
  shift
  [[ "$t" != wsm ]] || pre='stack'
  [[ $# -gt 0 ]] || return 0
  grep -HnE "(^|[^[:alnum:]_:[])($pre):" "$@" 2>/dev/null |
    grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' |
    grep -E "==|!=|=~|test\(|startswith|select\(|grep|($pre):[^[:space:]\"']*\*\)" |
    cut -d: -f1,2 || true
}

# Help output of the last run, measured into the running tallies
_tc_measure() {
  local what="$1" maxn="$2"
  cat "$_TC_T/out" "$_TC_T/err" > "$_TC_T/both"
  _tc_size "$_TC_T/both"
  (( _TC_W <= 80 )) || _TC_WIDE+=("$what $_TC_W")
  (( maxn == 0 || _TC_N <= maxn )) || _TC_LONG+=("$what $_TC_N/$maxn")
  ! grep -q $'\e\\[' "$_TC_T/both" || _TC_COLOR+=("$what")
  _TC_OUTS=$((_TC_OUTS + 1))
}

# The run checks of tool <t> (its executable in the temp HOME)
_tc_dynamic() {
  local t="$1" id="$2" bin="$_TC_H/.local/bin/$1" bare short long w name sub kind best c
  local -a cmds=() lists=() previews=()
  _TC_WIDE=() _TC_LONG=() _TC_COLOR=() _TC_OUTS=0 _TC_ENV=()
  local cli_name="$t"
  [[ "$t" != anfs-* ]] || cli_name="anfs ${t#anfs-}"

  # H1: the three levels, their sizes, and that they differ
  _tc_run "$bin"; _tc_measure "$cli_name" 15; bare=$(cat "$_TC_T/both"); local nb=$_TC_N rb=$_TC_RC
  _tc_run "$bin" -h; _tc_measure "-h" 40; short=$(cat "$_TC_T/both"); local ns=$_TC_N
  _tc_run "$bin" --help; _tc_measure "--help" 80; long=$(cat "$_TC_T/both"); local nl=$_TC_N
  if (( rb != 0 )); then
    _tc_row "$t" help-levels fail "$cli_name alone exits $rb: $(head -1 "$_TC_T/err")"
  elif (( nb > 15 || ns > 40 || nl > 80 )); then
    _tc_row "$t" help-levels fail "lines: bare $nb/15, -h $ns/40, --help $nl/80"
  elif [[ "$bare" == "$short" || "$short" == "$long" ]]; then
    _tc_row "$t" help-levels fail "bare, -h and --help are not all different"
  else
    _tc_row "$t" help-levels ok "lines: bare $nb, -h $ns, --help $nl"
  fi

  # H3: the bare help's time, the best of three (a SHOULD-sized budget on a loaded machine: warn)
  _tc_best 3 "$bin"; best=$REPLY
  if (( best < 200 )); then _tc_row "$t" help-time ok "${best} ms"
  else _tc_row "$t" help-time warn "${best} ms (200)"
  fi

  # every command's -h and --help, a group's alone and -h; the lists among them
  _tc_run "$bin" __complete ""
  mapfile -t cmds < <(cut -f1 "$_TC_T/out" | grep -vxE 'help|completion|-.*' || true)
  local skipped=0 n=0
  for name in "${cmds[@]}"; do
    _tc_run "$bin" "$name" -h
    if (( _TC_RC == 69 )); then skipped=$((skipped + 1)); continue; fi
    kind=cmd
    grep -q "<COMMAND>" "$_TC_T/out" "$_TC_T/err" 2>/dev/null && kind=group
    if [[ "$kind" == group ]]; then
      _tc_measure "$name -h" 25
      # alone, a group with a default runs it (validate: its first kind's), which is no help
      grep -q 'with no command go to' "$_TC_T/out" "$_TC_T/err" 2>/dev/null ||
        { _tc_run "$bin" "$name"; _tc_measure "$name" 25; }
      _tc_run "$bin" __complete "$name" ""
      while IFS= read -r sub; do
        [[ -n "$sub" && "$sub" != -* ]] || continue
        _tc_run "$bin" "$name" "$sub" -h; _tc_measure "$name $sub -h" 25
        ! _tc_previews || previews+=("$name $sub")
        _tc_run "$bin" "$name" "$sub" --help; _tc_measure "$name $sub --help" 60
        n=$((n + 1))
        [[ "$sub" != list ]] || lists+=("$name list")
      done < <(cut -f1 "$_TC_T/out")
    else
      _tc_measure "$name -h" 25
      ! _tc_previews || previews+=("$name")
      _tc_run "$bin" "$name" --help; _tc_measure "$name --help" 60
      n=$((n + 1))
      [[ "$name" != list ]] || lists+=(list)
    fi
  done
  local more=""
  (( skipped == 0 )) || more="; $skipped skipped (exit 69: what they run is not here)"
  if [[ ${#_TC_LONG[@]} -gt 0 ]]; then
    _tc_row "$t" command-help fail "$(_tc_some "${_TC_LONG[@]}") (lines/limit)$more"
  else
    _tc_row "$t" command-help ok "$n commands: -h ≤ 25, --help ≤ 60 lines$more"
  fi
  if [[ ${#_TC_WIDE[@]} -gt 0 ]]; then
    _tc_row "$t" help-width fail "wider than 80: $(_tc_some "${_TC_WIDE[@]}")"
  else
    _tc_row "$t" help-width ok "$_TC_OUTS help outputs, every line ≤ 80"
  fi

  # H8: an unknown command
  _tc_run "$bin" zz-no-such-command
  cat "$_TC_T/out" "$_TC_T/err" > "$_TC_T/both"
  _tc_size "$_TC_T/both"
  local last
  last=$(tail -1 "$_TC_T/both")
  if (( _TC_RC != 64 )); then
    _tc_row "$t" unknown-command fail "exit $_TC_RC (64)"
  elif (( _TC_N > 3 )); then
    _tc_row "$t" unknown-command fail "$_TC_N lines (3)"
  elif [[ "$last" != "next: "*" -h" ]]; then
    _tc_row "$t" unknown-command fail "the last line is not next: $cli_name -h"
  else
    _tc_row "$t" unknown-command ok "$_TC_N lines, exit 64, $last"
  fi

  # --json (valid, every list), L1 (in 80 columns on a terminal), C1 (no colour piped)
  local -a bad=() ran=() empty=() wide=() failed=()
  local l words
  for l in "${lists[@]}"; do
    read -ra words <<< "$l"
    _tc_run "$bin" "${words[@]}" --json
    if (( _TC_RC != 0 )); then failed+=("$l: exit $_TC_RC"); continue; fi
    yq -p json -o yaml '.' "$_TC_T/out" >/dev/null 2>&1 || { bad+=("$l"); continue; }
    ran+=("$l")
    _tc_run "$bin" "${words[@]}"; _tc_measure "$l" 0
    _TC_ENV=(_ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=80)
    _tc_run "$bin" "${words[@]}"
    _TC_ENV=()
    _tc_size "$_TC_T/out"
    if (( _TC_N == 0 )); then empty+=("$l")
    elif (( _TC_W > 80 )); then wide+=("$l $_TC_W")
    fi
  done
  # an action's --json is JSON only (units/cli/09): every command that previews (-n), run as
  # `-n --json` with no arguments, prints nothing but JSON on stdout. Nothing it needs that could
  # change the machine is in reach: the temp HOME's tools, bash and yq, /usr/bin and /bin (no
  # brew, podman, op, gh, nor /usr/sbin). One that needs an argument (64) is not counted
  local -a pran=() pneed=()
  _tc_safe_path
  for l in "${previews[@]}"; do
    read -ra words <<< "$l"
    _tc_run_safe "$bin" "${words[@]}" -n --json
    if (( _TC_RC == 64 )); then pneed+=("$l"); continue; fi
    if [[ -s "$_TC_T/out" ]] && ! yq -p json -o yaml '.' "$_TC_T/out" >/dev/null 2>&1; then bad+=("$l -n"); continue; fi
    pran+=("$l -n")
  done
  if [[ ${#lists[@]} -eq 0 && ${#previews[@]} -eq 0 ]]; then
    _tc_row "$t" json skip "no list, no -n"
  elif [[ ${#bad[@]} -gt 0 ]]; then
    _tc_row "$t" json fail "not JSON: $(_tc_some "${bad[@]}")"
  elif [[ ${#ran[@]} -eq 0 && ${#pran[@]} -eq 0 ]]; then
    _tc_row "$t" json skip "$(_tc_join "${failed[*]:+$(_tc_some "${failed[@]}") (in an empty HOME)}" "${pneed[*]:+-n needs arguments: $(_tc_some "${pneed[@]}")}")"
  else
    _tc_row "$t" json ok "$(_tc_join "${ran[*]:+valid: $(_tc_some "${ran[@]}")}" "${pran[*]:+JSON only: $(_tc_some "${pran[@]}")}" \
      "${failed[*]:+$(_tc_some "${failed[@]}")}")"
  fi
  if [[ ${#lists[@]} -eq 0 ]]; then
    _tc_row "$t" list-width skip "no list"
  else
    if [[ ${#wide[@]} -gt 0 ]]; then
      _tc_row "$t" list-width fail "wider than 80: $(_tc_some "${wide[@]}")"
    elif [[ ${#ran[@]} -gt ${#empty[@]} ]]; then
      _tc_row "$t" list-width ok "$(( ${#ran[@]} - ${#empty[@]} )) with rows fit 80${empty[*]:+; ${#empty[@]} empty here}"
    else
      _tc_row "$t" list-width skip "no rows in an empty HOME"
    fi
  fi
  # --by on install and remove, for a tool that records who asked (units/cli/07 4b)
  if $_TC_RECORDS; then
    local -a noby=() has=()
    for c in install remove; do
      _tc_run "$bin" "$c" --help
      (( _TC_RC == 0 )) || continue
      has+=("$c")
      # a flag row of its help (not the details' words)
      grep -qE -- '^[[:space:]]+(-[A-Za-z], )?--by([[:space:]]|$)' "$_TC_T/out" || noby+=("$c")
    done
    if [[ ${#noby[@]} -gt 0 ]]; then
      _tc_row "$t" claims fail "records who asked (by:, record.sh); no --by on: ${noby[*]}"
    elif [[ ${#has[@]} -eq 0 ]]; then
      _tc_row "$t" claims fail "records who asked (by:, record.sh), and has no install or remove"
    else
      _tc_row "$t" claims ok "--by on ${has[*]}"
    fi
  else
    _tc_row "$t" claims skip "records nobody's claim (no by:, no --by)"
  fi
  _tc_commit "$t" "$id" "$bin"
  _tc_dry_run "$t" "$id" "$bin"
  _tc_host "$t" "$bin"
  _tc_space "$t" "$id" "$bin"
  _tc_detail "$t" "$id" "$bin"
  _tc_quire "$t" "$bin"
  _tc_kinds "$t" "$id" "$bin"
  if [[ ${#_TC_COLOR[@]} -gt 0 ]]; then
    _tc_row "$t" color fail "escape codes piped: $(_tc_some "${_TC_COLOR[@]}")"
  else
    _tc_row "$t" color ok "none in $_TC_OUTS piped outputs"
  fi
}

# grammar (anfs-gptfs; core AGENTS.md, "The verbs"): every command is [<noun> [<sub-noun>]] <verb>,
# its verb one of lib/anfs/verbs (cli.sh's CLI_VERB_*). fail: a last word that is no verb (a noun
# alone: a list or a show), a verb before its noun (new item), a noun its package's kinds name
# nowhere (every word but the verb: the kinds register's and package.yml's nouns, CLI_NOUN), an
# --alias or a --grant read in a declaration (the verb gives both; --grant terminal is a
# command's own), an action the verbs file says takes -n not declared --changes, a CLI_NOUN that
# is not its first kind's noun, or none where the package's first kind is a resource or a record
# (the noun is declared: cli.sh takes it off the command line; a first kind of state, none). A
# command named by a short form (session new) names the verb instead (session create, typed new).
# Outside the grammar: help, completion, the git, config, installation and section groups (core's),
# plumbing (__*), the API (rpc), dsm's index, env (what a shell evals), shell init, and a
# --passthrough command (a door's tool, a CLI it wraps: named for what it hands its words to,
# whatever its last word).
# Also fail: a command two nouns deep (Q28: one noun, `<tool> <noun> <verb>`; an umbrella tool
# under anfs counts as the tool, CLI_TOOL "anfs bus"; the git family is outside, above), and an
# event type its package emits (anfs_event_log <type>, a literal `<noun>.<verb>` in its code)
# whose verb is no verb's past tense in lib/anfs/verbs (`<noun>.<past>`). Any verb's, not only its
# command's: a command's side effect is named for itself (agm job merge pulls a source).
# Usage: _tc_grammar <tool> <bin> <noun>...
_tc_grammar() {
  local t="$1" bin="$2" name full aliases grant changes pass noun w last first rest
  shift 2
  local -a nonverb=() short=() before=() undeclared=() alias=() granted=() nodry=() wrapped=() deep=()
  local -A known=()
  for w in "$@"; do known[$w]=1; done
  _tc_run "$bin" __grammar
  if (( _TC_RC != 0 )) || [[ ! -s "$_TC_T/out" ]]; then
    _tc_row "$t" grammar skip "its commands could not be read (__grammar: exit $_TC_RC)"
    return 0
  fi
  local said=""
  while IFS=$'\x1f' read -r -d '' name full aliases grant changes pass noun; do
    [[ -n "$name" ]] || continue
    if [[ -z "$said" ]]; then
      said=1
      if [[ -n "$noun" ]]; then
        known[$noun]=1
        [[ $# -eq 0 || "$noun" == "$1" ]] || _TC_GRAMMAR_NOUN="CLI_NOUN $noun is not its first kind's noun ($1)"
      elif [[ $# -gt 0 && -z "${_TC_GRAMMAR_STATE:-}" ]]; then
        _TC_GRAMMAR_NOUN="no CLI_NOUN (its first kind's noun: $1)"
      fi
    fi
    case "$name" in help|completion|git|git\ *|config\ *|installation\ *|section\ *|__*|*\ __*|rpc|index|env|*\ env|shell\ init) continue ;; esac
    last="${full##* }" first="${full%% *}"
    # a --passthrough command is named for what it hands its words to (a door's tool, a wrapped
    # CLI): outside the grammar, whatever its last word
    if [[ -n "$pass" ]]; then wrapped+=("$name"); continue; fi
    [[ -z "$aliases" ]] || alias+=("$name ($aliases)")
    [[ "$grant" != read && "$grant" != write ]] || granted+=("$name")
    if [[ -z "${CLI_VERB_KIND[$last]:-}" ]]; then
      if [[ -n "${CLI_SHORT_VERB[$last]:-}" ]]; then short+=("$name (${CLI_SHORT_VERB[$last]})")
      else nonverb+=("$name")
      fi
      continue
    fi
    [[ -z "${CLI_VERB_DRY[$last]:-}" || -n "$changes" ]] || nodry+=("$name")
    [[ "$full" == *" "* ]] || continue
    rest="${full% *}"
    [[ "$rest" != *" "* ]] || deep+=("$name")
    if [[ -z "${known[$first]:-}" && -n "${CLI_VERB_KIND[$first]:-}" ]]; then before+=("$name"); continue; fi
    for w in $rest; do
      [[ -n "${known[$w]:-}" ]] || { undeclared+=("$name ($w)"); break; }
    done
  done < "$_TC_T/out"
  local -a fails=()
  [[ ${#nonverb[@]} -eq 0 ]] || fails+=("no verb last: $(_tc_some "${nonverb[@]}")")
  [[ ${#short[@]} -eq 0 ]] || fails+=("named by a short form (declare the verb): $(_tc_some "${short[@]}")")
  [[ ${#before[@]} -eq 0 ]] || fails+=("a verb before its noun: $(_tc_some "${before[@]}")")
  [[ ${#undeclared[@]} -eq 0 ]] || fails+=("a noun no kind of its package names: $(_tc_some "${undeclared[@]}")")
  [[ ${#alias[@]} -eq 0 ]] || fails+=("--alias (the verb's short form, or none): $(_tc_some "${alias[@]}")")
  [[ ${#granted[@]} -eq 0 ]] || fails+=("--grant (the verb's): $(_tc_some "${granted[@]}")")
  [[ ${#nodry[@]} -eq 0 ]] || fails+=("its verb takes -n, not --changes: $(_tc_some "${nodry[@]}")")
  [[ ${#deep[@]} -eq 0 ]] || fails+=("two nouns deep (one noun, its parent an argument or a flag): $(_tc_some "${deep[@]}")")
  _tc_events
  [[ ${#_TC_EVENTS_BAD[@]} -eq 0 ]] || fails+=("an event whose verb is no verb's past tense (lib/anfs/verbs): $(_tc_some "${_TC_EVENTS_BAD[@]}")")
  [[ -z "${_TC_GRAMMAR_NOUN:-}" ]] || fails+=("$_TC_GRAMMAR_NOUN")
  _TC_GRAMMAR_NOUN=""
  if [[ ${#fails[@]} -gt 0 ]]; then
    _tc_row "$t" grammar fail "$(IFS=';'; printf '%s' "${fails[*]}" | sed 's/;/; /g')"
  else
    _tc_row "$t" grammar ok "[noun] verb, from lib/anfs/verbs${wrapped[*]:+ (wrapping: $(_tc_some "${wrapped[@]}"))}"
  fi
}

# The event types the package emits (its home/ files' anfs_event_log calls with a literal
# <noun>.<verb> type) against the verbs file's past tenses. Into _TC_EVENTS_BAD ("<type> (<file>)").
# Usage: _tc_events
_tc_events() {
  _TC_EVENTS_BAD=()
  [[ -n "${_TC_PKG:-}" && -d "$_TC_PKG/home" ]] || return 0
  local v ty file
  local -A past=()
  for v in "${!CLI_VERB_PAST[@]}"; do [[ -z "${CLI_VERB_PAST[$v]}" ]] || past[${CLI_VERB_PAST[$v]}]=$v; done
  while IFS=$'\t' read -r file ty; do
    [[ -n "$ty" && -z "${past[${ty#*.}]:-}" ]] || continue
    [[ " ${_TC_EVENTS_BAD[*]} " == *" $ty (${file##*/}) "* ]] || _TC_EVENTS_BAD+=("$ty (${file##*/})")
  done < <(grep -rlI --exclude-dir=.git 'anfs_event_log' "$_TC_PKG/home" 2>/dev/null | while IFS= read -r file; do
    awk -v f="$file" '
      /^[[:space:]]*#/ { next }
      {
        line = $0
        while ((i = index(line, "anfs_event_log ")) > 0) {
          line = substr(line, i + 15)
          n = split(line, w, /[[:space:]]+/)
          for (k = 1; k <= n; k++) {
            x = w[k]; gsub(/^"|"$/, "", x)
            if (x == "") continue
            if (x == "--strict" || x == "--machine") continue
            if (x == "--at" || x == "--severity") { k++; continue }
            if (x ~ /^\$/) continue
            if (x ~ /^[a-z][a-z0-9_-]*\.[a-z_]+$/) print f "\t" x
            break
          }
        }
      }' "$file"
  done)
}

# --commit (anfs-cgaui; lib/anfs/commit.sh): every command declared --writes-source has --commit
# and --no-commit among its --help's flags; a tool that records what it writes (anfs_wrote)
# declares at least one, and one that declares records. warn: it says "commit it in" and records
# nothing (a source written undeclared). skip: it writes into no source.
# Usage: _tc_commit <tool> <id> <bin>
_tc_commit() {
  local t="$1" id="$2" bin="$3" name
  local -a decl=() nocommit=()
  _tc_run "$bin" __commits
  while IFS= read -r -d '' name; do [[ -z "$name" ]] || decl+=("$name"); done < "$_TC_T/out"
  for name in "${decl[@]}"; do
    # shellcheck disable=SC2086
    _tc_run "$bin" $name --help
    grep -qE -- '^[[:space:]]+--commit([[:space:]]|$)' "$_TC_T/out" &&
      grep -qE -- '^[[:space:]]+--no-commit([[:space:]]|$)' "$_TC_T/out" || nocommit+=("$name")
  done
  if [[ ${#nocommit[@]} -gt 0 ]]; then
    _tc_row "$t" commit fail "writes into a source, no --commit and --no-commit on: $(_tc_some "${nocommit[@]}")"
  elif $_TC_WROTE && [[ ${#decl[@]} -eq 0 ]]; then
    _tc_row "$t" commit fail "records what it writes (anfs_wrote), and no command declares --writes-source"
  elif [[ ${#decl[@]} -gt 0 ]] && ! $_TC_WROTE; then
    _tc_row "$t" commit fail "declares --writes-source and records nothing it writes (anfs_wrote)"
  elif [[ ${#decl[@]} -gt 0 ]]; then
    _tc_row "$t" commit ok "--commit on $(_tc_some "${decl[@]}")"
  elif [[ -n "$_TC_COMMIT_HINT" ]]; then
    _tc_row "$t" commit warn "says to commit what it wrote (${_TC_COMMIT_HINT% }); declare --writes-source and anfs_wrote"
  else
    _tc_row "$t" commit skip "writes into no source (no --writes-source, no anfs_wrote)"
  fi
}

# dry-run (anfs-d955c; core AGENTS.md, "Every change to the machine is shown and reversible"):
# every command declared --changes (cli.sh: it changes the machine) has -n, --dry-run among its
# -h's flags. fail: one has none. warn: a command named as a change (install, remove, upgrade,
# up, down, apply, prune, implode...) is neither declared --changes nor --grant read. skip: it
# declares none and none is named so. Self-contained (the tool's __changes, __grant and -h), so
# the rule moves with the check (anfs tool validate, anfs-g2buy).
# Usage: _tc_dry_run <tool> <id> <bin>
_TC_CHANGE_WORDS=" install uninstall remove upgrade up down apply prune implode link unlink clean destroy reset "
_tc_dry_run() {
  local t="$1" id="$2" bin="$3" name g
  local -a decl=() non=() undecl=()
  local -A declared=()
  _tc_run "$bin" __changes
  while IFS= read -r -d '' name; do [[ -z "$name" ]] || { decl+=("$name"); declared[$name]=1; }; done < "$_TC_T/out"
  for name in "${decl[@]}"; do
    # shellcheck disable=SC2086
    _tc_run "$bin" $name -h
    _tc_previews || non+=("$name")
  done
  # what is named as a change and declared neither way
  _tc_run "$bin" __summaries
  cp "$_TC_T/out" "$_TC_T/summaries"
  while IFS= read -r -d '' name; do
    name="${name%%$'\t'*}"
    [[ -n "$name" && -z "${declared[$name]:-}" && "$_TC_CHANGE_WORDS" == *" ${name##* } "* ]] || continue
    # shellcheck disable=SC2086
    _tc_run "$bin" __grant $name
    g=$(tr '\0' '\n' < "$_TC_T/out" | head -1)
    [[ "$g" == read ]] || undecl+=("$name")
  done < "$_TC_T/summaries"
  if [[ ${#non[@]} -gt 0 ]]; then
    _tc_row "$t" dry-run fail "changes the machine (--changes), no -n, --dry-run on: $(_tc_some "${non[@]}")"
  elif [[ ${#undecl[@]} -gt 0 ]]; then
    _tc_row "$t" dry-run warn "named as a change, not declared --changes (nor --grant read): $(_tc_some "${undecl[@]}")"
  elif [[ ${#decl[@]} -gt 0 ]]; then
    _tc_row "$t" dry-run ok "-n on $(_tc_some "${decl[@]}")"
  else
    _tc_row "$t" dry-run skip "changes nothing on the machine (no --changes)"
  fi
}

# space (anfs-0zvi6 Q13 b): a command that resolves a space (its cmd_ function calls scope.sh's
# anfs_active_space or anfs_active_org) declares the shared --space or --organization (cli_cmd
# --space, --organization; a list's space key is its filter flag): the static half's
# _TC_SPACE_FNS against the tool's __spaces. fail: one that does not; ok: the ones that do; skip:
# none resolves a space itself.
# Usage: _tc_space <tool> <id> <bin>
_tc_space() {
  local t="$1" id="$2" bin="$3" name fn decl
  local -a ok=() bad=()
  local -A of=() dec=()
  [[ -n "${_TC_SPACE_FNS// /}" ]] || { _tc_row "$t" space skip "resolves no space itself (no anfs_active_space)"; return 0; }
  _tc_run "$bin" __spaces
  while IFS=$'\t' read -r -d '' name fn decl; do
    [[ -n "$name" ]] || continue
    of[$fn]="$name" dec[$fn]="$decl"
  done < "$_TC_T/out"
  for fn in $_TC_SPACE_FNS; do
    [[ -n "${of[$fn]:-}" ]] || continue
    if [[ -n "${dec[$fn]:-}" ]]; then ok+=("${of[$fn]}"); else bad+=("${of[$fn]}"); fi
  done
  if (( ${#bad[@]} )); then
    _tc_row "$t" space fail "resolves a space, declares no --space, --organization or SPACE argument: $(_tc_some "${bad[@]}")"
  elif (( ${#ok[@]} )); then
    _tc_row "$t" space ok "--space or --organization on $(_tc_some "${ok[@]}")"
  else
    _tc_row "$t" space skip "resolves a space only outside its commands"
  fi
}

# Detail views (lib/anfs/detail.sh; units/cli/08): detail, every show, info and status that is
# not a --table declares --detail (or --detail text), and no cmd_*show* answers with
# anfs_result; detail-json, the first row of the group's list shown with --json: valid, an
# object (an array when declared so), its keys those declared and the list's among them;
# detail-text, the same shown as text: no label padded into a column, no label twice in a block,
# no colour piped, the same under -q. skip: nothing to show (no list rows in an empty HOME)
# The kinds the tool owns (the kinds register, lib/anfs/kinds.sh): core's (lib/anfs/kinds) and its
# package's declared (package.yml meta: kinds, the tool the package's name unless given), each
# held to the contract: a resource kind has a manifest, YAML (<noun>.yml, or a standard format
# with an x- extension: a Markdown one is a warn), and every kind but a state kind a list with a
# table and a show:
# `<noun> list` (or <name>, or <name> less its s: pmm image list; the group itself when it is the
# list; or the list the kind declares, list: [list, --kind, unit, --json]: wim's units), the tool's first kind's also `list`, an entries kind its
# catalog's (iso catalog list); a show likewise, or the tool's one `show` (wim show)
# The validate row (the validate family, anfs-g2buy, in anfs-gptfs Q23 b's order): the tool has
# config validate (cli_standard's), and a <noun> validate for each kind it keeps but a state kind
# (its first kind's typed validate: the noun implicit). <cmds>: the name of an array of its
# commands (__summaries'), then the nouns of its kinds, the first kind's first
# Usage: _tc_validate <tool> <id> <cmds> [noun...]
_tc_validate() {
  local t="$1" id="$2" noun first="${4:-}"
  local -n _tcv_cmds="$3"
  shift 3
  local -a miss=()
  if [[ -z "${_tcv_cmds[config validate]:-}" ]]; then
    _tc_row "$t" validate fail "no config validate (cli_standard's validate family)"
    return 0
  fi
  for noun in "$@"; do
    [[ -n "${_tcv_cmds[$noun validate]:-}" ]] || { [[ "$noun" == "$first" && -n "${_tcv_cmds[validate]:-}" ]]; } ||
      miss+=("$noun validate")
  done
  if (( ${#miss[@]} )); then _tc_row "$t" validate fail "no $(_tc_some "${miss[@]}") for a kind it keeps"
  else
    local list="config validate"
    for noun in "$@"; do list+=", $noun validate"; done
    _tc_row "$t" validate ok "$list"
  fi
}

# The quire rule (trinket, anfs-y3nnh): a list of Quire's records (cli_cmd --quire) has its stored
# columns from Quire, one definition. A column the tool declares as its own that Quire has fails
# (Quire's is the one), and so does a name its kind's x-quire-summary leaves to the tool that the
# tool computes none of. Quire is the checkout's (the quire package beside the tool's), else the
# caller's: the __quire plumbing's lines (cli.sh)
# Usage: _tc_quire <tool> <bin>
_tc_quire() {
  local t="$1" bin="$2" name rest q comp dup miss qb="" keep="$_TC_PATH"
  local -a bad=() ok=() unread=()
  declare -F anfs_quire_bin_dir >/dev/null || source "$_ANFS_LIB_DIR/quire.sh"
  ! anfs_quire_bin_dir "${_TC_PKG:+$_TC_PKG/..}" || qb="$REPLY"
  _TC_PATH="${qb:+$qb:}$_TC_PATH"
  _tc_run "$bin" __quire
  _TC_PATH="$keep"
  if (( _TC_RC != 0 )); then _tc_row "$t" quire skip "no __quire (exit $_TC_RC)"; return 0; fi
  while IFS=$'\t' read -r -d '' name rest; do
    if [[ -z "$rest" ]]; then unread+=("$name"); continue; fi
    while IFS=$'\037' read -r q comp dup miss; do
      [[ -n "$q" ]] || continue
      [[ -z "$dup" ]] || bad+=("$name ($q): Quire has ${dup// /, }: drop it from the --table")
      [[ -z "$miss" ]] || bad+=("$name ($q): its summary's ${miss// /, }: the tool computes none")
      [[ -n "$dup$miss" ]] || ok+=("$name ($q)")
    done <<< "$rest"
  done < "$_TC_T/out"
  if (( ${#bad[@]} )); then _tc_row "$t" quire fail "$(_tc_some "${bad[@]}")"
  elif (( ${#unread[@]} )); then _tc_row "$t" quire skip "Quire unread here: $(_tc_some "${unread[@]}")"
  elif (( ${#ok[@]} )); then _tc_row "$t" quire ok "Quire's columns: $(_tc_some "${ok[@]}")"
  else _tc_row "$t" quire skip "lists no Quire records (no cli_cmd --quire)"
  fi
}

# Usage: _tc_kinds <tool> <id> <bin>
_tc_kinds() {
  local t="$1" id="$2" bin="$3" name class noun tool manifest flags first="" k
  local -a kinds=() bad=() warn=() ok=()
  local -A cmds=() tables=() km=() kc=() kn=() kl=()
  while read -r name class noun tool manifest flags; do
    [[ -n "$name" && "$name" != \#* && "$tool" == "$t" ]] || continue
    kinds+=("$name") km[$name]="$manifest" kc[$name]="$class" kn[$name]="$noun"
  done < "$_ANFS_KINDS_FILE"
  if [[ -n "${_TC_PKG:-}" ]]; then
    # its package's declared, as ppm hands them out (ppm show <dir> --json: kinds, the defaults in;
    # a kind's class is its type there)
    _tc_show "$_TC_PKG"
    while IFS=$'\x1f' read -r name class noun tool manifest li; do
      [[ -n "$name" && "$tool" == "$t" && -z "${kc[$name]:-}" ]] || continue
      kinds+=("$name") km[$name]="$manifest" kc[$name]="$class" kn[$name]="$noun" kl[$name]="$li"
    done < <(jq -r '(.kinds // [])[] | [.name, .type, .noun, .tool, .manifest,
        ((.list // []) | if type == "array" then map(tostring) | ((map(startswith("-")) | index(true)) // length) as $f
          | .[:$f] | join(" ") else "" end)]
        | map(. // "") | join("\u001f")' \
      <<< "$_TC_SHOW" 2>/dev/null)
  fi
  _tc_run "$bin" __summaries
  while IFS=$'\t' read -r -d '' name _; do cmds[$name]=1; done < "$_TC_T/out"
  # the validate family's kinds are those with rules of their own: definitions and records; a
  # state kind (a machine's working data: sources, sessions) is named by the grammar only
  local -a nouns=() ruled=()
  for k in "${kinds[@]}"; do
    nouns+=("${kn[$k]}")
    [[ "${kc[$k]}" == state ]] || ruled+=("${kn[$k]}")
  done
  # a tool whose first kind is state (anfs: organisations, sources) has no implicit noun: its
  # commands name theirs (anfs source list), CLI_NOUN unset
  _TC_GRAMMAR_STATE=""
  [[ ${#kinds[@]} -eq 0 || "${kc[${kinds[0]}]}" != state ]] || _TC_GRAMMAR_STATE=1
  _tc_grammar "$t" "$bin" "${nouns[@]}"
  _TC_GRAMMAR_STATE=""
  # cd and arg-kind need the kinds' nouns too
  _tc_cd "$t" "$bin" "${nouns[@]}"
  # what it runs is not here (exit 69, as command-help skips it): its commands cannot be read
  if (( _TC_RC == 69 )); then _tc_row "$t" validate skip "its commands: exit 69 (what it runs is not here)"
  else _tc_validate "$t" "$id" cmds "${ruled[@]}"
  fi
  if (( ${#kinds[@]} == 0 )); then
    _tc_row "$t" kinds skip "owns no kind (the kinds register; package.yml meta: kinds)"
    return 0
  fi
  _tc_run "$bin" __tables
  while IFS=$'\t' read -r -d '' name _; do tables[$name]=1; done < "$_TC_T/out"
  for k in "${kinds[@]}"; do
    if [[ "${kc[$k]}" == resource ]]; then
      case "${km[$k]}" in
        ""|-) bad+=("$k: no manifest"); continue ;;
        *.yml|*.yaml) ;;
        *) warn+=("$k: ${km[$k]} is not YAML") ;;
      esac
    fi
    local l="" sh="" g c
    local -a groups=("${kn[$k]}" "$k" "${k%s}" catalog) miss=()
    [[ -n "$first" ]] || groups=("" "${groups[@]}")
    first=1
    for g in "${groups[@]}"; do
      c="${g:+$g }list"; [[ -n "$l" || -z "${tables[$c]:-}" ]] || l="$c"
      [[ -n "$l" || -z "$g" || -z "${tables[$g]:-}" ]] || l="$g"
      c="${g:+$g }show"; [[ -n "$sh" || -z "${cmds[$c]:-}" ]] || sh="$c"
    done
    # one show for every kind of the tool (wim show: an item or a unit); a list the kind declares
    # (list: [list, --kind, unit, --json]: its words before the first flag), a table of the tool's
    [[ -n "$sh" || -z "${cmds[show]:-}" ]] || sh=show
    if [[ -z "$l" && -n "${kl[$k]:-}" ]]; then
      if [[ -n "${tables[${kl[$k]}]:-}" ]]; then l="${kl[$k]}"
      elif [[ -n "${tables[${kn[${kinds[0]}]} ${kl[$k]}]:-}" ]]; then l="${kl[$k]}"
      fi
    fi
    [[ -n "$l" ]] || miss+=("list (${kn[$k]} list)")
    [[ -n "$sh" ]] || miss+=("show (${kn[$k]} show)")
    # a state kind that is a part of another kind's records (wim's log: created, never
    # listed) has what its commands give: a list and a show are not required of it
    if (( ${#miss[@]} )) && [[ "${kc[$k]}" == state ]]; then ok+=("$k (state${l:+, $l}${sh:+, $sh})")
    elif (( ${#miss[@]} )); then bad+=("$k: no $(_tc_join "${miss[@]}")")
    else ok+=("$k ($l, $sh)")
    fi
  done
  if (( ${#bad[@]} )); then _tc_row "$t" kinds fail "$(_tc_some "${bad[@]}")"
  elif (( ${#warn[@]} )); then _tc_row "$t" kinds warn "$(_tc_some "${warn[@]}") (the manifest SHOULD be <noun>.yml)"
  else _tc_row "$t" kinds ok "$(_tc_some "${ok[@]}")"
  fi
}

# Usage: _tc_detail <tool> <id> <bin>
_tc_detail() {
  local t="$1" id="$2" bin="$3" name decl mode key list first
  local -A tables=() details=() modes=()
  local -a views=() missing=() jbad=() jok=() tbad=() tok=() none=()
  _tc_run "$bin" __tables
  while IFS=$'\t' read -r -d '' name _; do tables[$name]=1; done < "$_TC_T/out"
  _tc_run "$bin" __details
  while IFS=$'\t' read -r -d '' name decl mode; do details[$name]="$decl" modes[$name]="$mode"; done < "$_TC_T/out"
  _tc_run "$bin" __summaries
  while IFS=$'\t' read -r -d '' name _; do
    [[ "$name" =~ (^|\ )(show|info|status)$ && -z "${tables[$name]:-}" ]] || continue
    # the git and config groups' are core's, in every tool (git-api.bats and config.bats check
    # them; config show prints one setting's value)
    [[ "$name" != "git "* && "$name" != "config "* ]] || continue
    views+=("$name")
    [[ -n "${details[$name]:-}" ]] || missing+=("$name")
  done < "$_TC_T/out"
  if [[ ${#views[@]} -eq 0 ]]; then
    _tc_row "$t" detail skip "no show, info or one-object status"
    _tc_row "$t" detail-json skip "no detail view"
    _tc_row "$t" detail-text skip "no detail view"
    return 0
  fi
  # anfs_result in a cmd_*show*, but a command declared --detail text (its JSON is its own)
  local r fn shows=""
  for r in ${_TC_SHOW_RESULT:-}; do
    fn="${r%%=*}"
    for name in "${!details[@]}"; do
      key="${name// /_}"
      [[ "cmd_${key//-/_}" != "$fn" ]] || { [[ "${details[$name]}" == text ]] && continue 2; break; }
    done
    shows+="${r#*=} "
  done
  _TC_SHOW_RESULT="$shows"
  if [[ ${#missing[@]} -gt 0 || -n "${_TC_SHOW_RESULT:-}" ]]; then
    _tc_row "$t" detail fail "$(_tc_join "${missing[*]:+no --detail: $(_tc_some "${missing[@]}")}" \
      "${_TC_SHOW_RESULT:+anfs_result in a cmd_*show*: ${_TC_SHOW_RESULT% }}")"
  else
    _tc_row "$t" detail ok "declared: $(_tc_some "${views[@]}")"
  fi
  # the views that show an item of a list: <group> show|info and <group> list
  for name in "${views[@]}"; do
    decl="${details[$name]:-}"
    [[ -n "$decl" && "$decl" != text ]] || continue
    list="list"
    [[ "$name" != *" "* ]] || list="${name% *} list"
    [[ -n "${tables[$list]:-}" ]] || continue
    local -a lw=() sw=()
    read -ra lw <<< "$list"
    read -ra sw <<< "$name"
    _tc_run "$bin" "${lw[@]}" --json
    first=""
    (( _TC_RC != 0 )) || first=$(yq -p json -o yaml -r '.[0] // {} | to_entries | .[0].value // ""' "$_TC_T/out" 2>/dev/null) || first=""
    if [[ -z "$first" || "$first" == null ]]; then none+=("$name"); continue; fi
    local lkeys
    lkeys=$(yq -p json -o yaml -r '.[0] | keys | .[]' "$_TC_T/out" 2>/dev/null | sort)
    # --json
    _tc_run "$bin" "${sw[@]}" "$first" --json
    if (( _TC_RC != 0 )) || ! yq -p json -o yaml '.' "$_TC_T/out" >/dev/null 2>&1; then
      jbad+=("$name $first: exit $_TC_RC or not JSON")
    elif [[ "${modes[$name]:-}" != records ]]; then
      local want got path='.' miss
      [[ "${modes[$name]:-}" != array ]] || path='.[0]'
      if [[ "$(yq -p json -o yaml -r "$path | type" "$_TC_T/out" 2>/dev/null)" != "!!map" ]]; then
        jbad+=("$name: not $([[ "$path" == . ]] && echo an object || echo 'an array of objects')")
      else
        want=$(for key in $decl; do key="${key%%:*}"; key="${key%%[\[\{?#]*}"; [[ "$key" == *.* ]] || echo "$key"; done | sort)
        got=$(yq -p json -o yaml -r "$path | keys | .[]" "$_TC_T/out" | sort)
        miss=$(comm -23 <(echo "$lkeys") <(echo "$got") | tr '\n' ' ')
        if [[ "$want" != "$got" ]]; then jbad+=("$name: keys are not those declared")
        elif [[ -n "$miss" ]]; then jbad+=("$name: lacks the list's ${miss% }")
        else jok+=("$name")
        fi
      fi
    else
      jok+=("$name")
    fi
    # the text
    _tc_run "$bin" "${sw[@]}" "$first"
    cp "$_TC_T/out" "$_TC_T/text"
    _tc_size "$_TC_T/text"; _TC_OUTS=$((_TC_OUTS + 1))
    ! grep -q $'\e\\[' "$_TC_T/text" || _TC_COLOR+=("$name")
    _tc_run "$bin" "${sw[@]}" "$first" -q
    if grep -qE '^[A-Za-z][A-Za-z ()/.-]*: {2,}' "$_TC_T/text"; then tbad+=("$name: a label padded into a column")
    elif [[ -n "$(awk '/^$/ { delete seen; next } /^[A-Z][^:]*:/ { l = $0; sub(/:.*/, "", l); if (seen[l]++) print l }' "$_TC_T/text")" ]]; then
      tbad+=("$name: a label twice in a block")
    elif ! cmp -s "$_TC_T/out" "$_TC_T/text"; then tbad+=("$name: -q changes the data")
    else tok+=("$name")
    fi
  done
  local skip="no view of a list's item"
  [[ ${#none[@]} -eq 0 ]] || skip="$(_tc_some "${none[@]}"): no list rows in an empty HOME"
  if [[ ${#jbad[@]} -gt 0 ]]; then _tc_row "$t" detail-json fail "$(_tc_some "${jbad[@]}")"
  elif [[ ${#jok[@]} -gt 0 ]]; then _tc_row "$t" detail-json ok "$(_tc_some "${jok[@]}"): the declared keys, the list's among them"
  else _tc_row "$t" detail-json skip "$skip"
  fi
  if [[ ${#tbad[@]} -gt 0 ]]; then _tc_row "$t" detail-text fail "$(_tc_some "${tbad[@]}")"
  elif [[ ${#tok[@]} -gt 0 ]]; then _tc_row "$t" detail-text ok "$(_tc_some "${tok[@]}"): labels, lists, -q"
  else _tc_row "$t" detail-text skip "$skip"
  fi
}

# The non-empty <parts...>, joined with "; "
_tc_join() {
  local out="" x
  for x in "$@"; do [[ -z "$x" ]] || out+="${out:+; }$x"; done
  printf '%s' "$out"
}

# The first three of <items...>, and how many more
_tc_some() {
  local out="" i=0 x
  for x in "$@"; do
    (( i < 3 )) && out+="${out:+, }$x"
    i=$((i + 1))
  done
  (( i <= 3 )) || out+=" and $((i - 3)) more"
  printf '%s' "$out"
}

# anfs tool validate <package>... (cli_validate_tool, its rows anfs_finding's: the validate family's)
anfs_tool_validate() {
  local spec pkg id t f scripts
  local -a pkgs=() ids=()
  (( $# )) || cli_usage_err "validate: name a package (a name, <org>/<name>, or its directory)"
  anfs_require yq
  for spec in "$@"; do
    _anfs_tool_package "$spec" || anfs_die_next "ppm list --all '$spec'" "package '$spec' not found"
    pkgs+=("$REPLY")
    case "$REPLY" in
      # sources/<org>/<source dir>/packages/<name>: the package <org>/<name>
      "$_ANFS_SOURCES_DIR"/*/*/packages/*) id="${REPLY#"$_ANFS_SOURCES_DIR"/}"; id="${id%%/*}/${REPLY##*/}" ;;
      *) id="$REPLY" ;;
    esac
    ids+=("$id")
  done
  _TC_TIMEOUT=$(command -v timeout || command -v gtimeout || true)
  local i
  for i in "${!pkgs[@]}"; do
    pkg="${pkgs[$i]}" id="${ids[$i]}" _TC_PKG="${pkgs[$i]}"
    _tc_package "$pkg" "$id"
    _tc_home "$pkg"
    _tc_scripts "$pkg"; scripts="$REPLY"
    local tools=0
    for f in "$pkg"/home/.local/bin/*; do
      [[ -f "$f" && -x "$f" ]] || continue
      t="${f##*/}"
      if [[ "$scripts" == *" $t "* ]]; then
        _tc_row "$t" tool skip "a script, not a tool (package.yml meta.scripts)"
        continue
      fi
      tools=$((tools + 1))
      if _tc_static "$pkg" "$t" "$id"; then
        _tc_dynamic "$t" "$id"
      fi
    done
    # a package with a tool names its skill (a script's or a config's package has none to name)
    (( tools == 0 )) || _tc_skill "$pkg" "$id"
    rm -rf "$_TC_T"
  done
}
