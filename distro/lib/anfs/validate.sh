#!/usr/bin/env bash
# anfs: the validate family every tool has (anfs-g2buy; its order anfs-gptfs Q23 b's): is this
# thing right? What is written (a kind's definitions and records, the tool's settings) and what the
# tool put on this machine. cli.sh declares the commands (_cli_validate_declare in cli_standard, the
# subjects on first use) and sources this on their first run:
#
#   <tool> [<kind>] validate [NAME|PATH...] [--staged|--at REV]   a kind the tool keeps (the kinds
#                                                        register: its noun), the first's implicit
#   <tool> config validate                               its settings (core's rules, no tool code)
#   <tool> installation validate [NAME...]               what it put here, against its records
#   anfs validate                                        the machine: every installed tool's config
#                                                        and installation
#
# Every subject takes -a/--all (every row on a terminal, the ok ones too) and --strict (a warn
# fails too). It only reads: no write, and a kind's validate is static: no network, no secrets, no
# running service (what needs those is `status`, or `test`).
#
# THE TOOL'S RULES are functions it defines (each optional), as the git group takes its hooks:
#   cli_validate_<noun>    a kind's (dashes as _: cli_validate_package), with the names or paths
#                          given ("$@"; none: every one), or the staged records' paths (--staged)
#   cli_validate_installed what it put on this machine, with the names given
#   cli_validate_config    its own settings' rules, after core's (a value's shape)
# Each says what it found with anfs_finding, one row a rule and a thing. A subject the tool has no
# function for is one skip row; a function that found nothing to look at, one skip row too.
#
#   anfs_finding <thing> <rule> <status> <detail> [file=PATH] [line=N] [field=NAME] [fix=COMMAND] [tool=NAME]
#
# thing: the record (<org>/<name>, a path for a file outside a source, a setting's name); rule: a
# stable id (layer, package.yml, config.declared); status: ok, warn, fail or skip; detail: what was
# found, one line, never a secret's value; file, line, field: where; fix: the command that puts it
# right; tool: whose rule (default the running tool: a row relayed from another tool's --json).
#
# THE OUTPUT: one list, THING RULE STATUS DETAIL (--json also file, line, field, fix, tool). On a
# terminal the rows that are not ok (-a: every row), then the counts (anfs_summary) and the first
# fix as next:; piped and --json, every row and nothing else. The list flags apply (--status=fail).
# Exit 0 with no fail, 1 with one (--strict: a warn too); through the toolkit API (ANFS_RPC) 0, the
# rows say it. Never cached for completion (_ANFS_TABLE_NOCACHE): a validate writes nothing.
#
# --STAGED (a kind's): what git's index holds, not the work tree. The records of the kind that the
# index changes (added, changed, renamed; a resource whose folder keeps files while a file of it
# goes, its manifest alone too: a removed one has nothing to validate), each whole as staged, are
# put in a temp tree (lib/anfs/git.sh's anfs_git_tree), and the tool's function gets their paths
# there; a row's thing and file in the tree are said as the repository's. The hook runner's
# (anfs-0iq1y): `<tool> git check pre-commit` runs each kind's, in-process (anfs_validate_hook).
# --AT REV (a kind's): the same, of the records as a commit holds them (every one, or those
# named): the release gate's (`<tool> <kind> validate --at <tag>`, vrm gate).
#
# AT A GIT HOOK (`<tool> git check <hook>`, lib/anfs/git.sh): pre-commit is core's, no tool code:
# each kind the tool keeps, --staged; another hook is the tool's cli_git_check_<hook>, which says
# what it found with anfs_finding too. The rows not ok go to stderr, aligned (with the counts and
# next:), and nothing when all are; exit 1 on a fail (a warn lets git go on).
#
# Functions only, the bash floor (lib/anfs/bash.sh). Needs cli.sh, log.sh and table.sh; config.sh
# and git.sh are sourced when first needed.
[[ -z "${_ANFS_VALIDATE_SH:-}" ]] || return 0
_ANFS_VALIDATE_SH=1

# The rows found (status US thing US rule US status US detail US file US line US field US fix US
# tool) and the counts by status
_ANFS_V_ROWS=()
declare -gA _ANFS_V_N=()
# A staged tree's directory and the repository it stands for (anfs_finding says its paths as the
# repository's)
_ANFS_VALIDATE_TREE="" ANFS_VALIDATE_REAL=""

# Usage: anfs_finding <thing> <rule> <status> <detail> [file=PATH] [line=N] [field=NAME] [fix=COMMAND] [tool=NAME]
anfs_finding() {
  local thing="${1:-}" rule="${2:-}" status="${3:-}" detail="${4:-}" a file="" line="" field="" fix="" tool="${CLI_TOOL:-}"
  [[ -n "$thing" && -n "$rule" ]] || { echo "anfs_finding: a thing and a rule, then ok|warn|fail|skip and a detail" >&2; return 70; }
  case "$status" in ok|warn|fail|skip) ;;
    *) echo "anfs_finding: $thing $rule: status '$status' is not ok, warn, fail or skip" >&2; return 70 ;;
  esac
  (( $# < 4 )) || shift 4
  for a in "$@"; do
    case "$a" in
      file=*) file="${a#file=}" ;;
      line=*) line="${a#line=}" ;;
      field=*) field="${a#field=}" ;;
      fix=*) fix="${a#fix=}" ;;
      tool=*) tool="${a#tool=}" ;;
      *) echo "anfs_finding: $thing $rule: '$a' is not file=, line=, field=, fix= or tool=" >&2; return 70 ;;
    esac
  done
  [[ -z "$line" || "$line" =~ ^[0-9]+$ ]] || { echo "anfs_finding: $thing $rule: line '$line' is not a number" >&2; return 70; }
  if [[ -n "$_ANFS_VALIDATE_TREE" ]]; then
    [[ "$thing" != "$_ANFS_VALIDATE_TREE"* ]] || thing="$ANFS_VALIDATE_REAL${thing#"$_ANFS_VALIDATE_TREE"}"
    [[ "$file" != "$_ANFS_VALIDATE_TREE"* ]] || file="$ANFS_VALIDATE_REAL${file#"$_ANFS_VALIDATE_TREE"}"
    [[ "$detail" != *"$_ANFS_VALIDATE_TREE"* ]] || detail="${detail//"$_ANFS_VALIDATE_TREE"/$ANFS_VALIDATE_REAL}"
  fi
  # one line each: a detail never breaks the row
  detail="${detail//$'\n'/ }" detail="${detail//$'\t'/ }"
  _ANFS_V_ROWS+=("$status$ANFS_US$thing$ANFS_US$rule$ANFS_US$status$ANFS_US$detail$ANFS_US$file$ANFS_US$line$ANFS_US$field$ANFS_US$fix$ANFS_US$tool")
  _ANFS_V_N[$status]=$(( ${_ANFS_V_N[$status]:-0} + 1 ))
}

# The counts so far, "3 ok, 1 warn" (the statuses found, in this order), into REPLY
anfs_validate_counts() {
  local s
  REPLY=""
  for s in ok warn fail skip; do
    [[ -z "${_ANFS_V_N[$s]:-}" ]] || REPLY+="${REPLY:+, }${_ANFS_V_N[$s]} $s"
  done
}

# Run a subject and say what it found. <subject>: kind:<noun>, config or installed; the command's
# arguments after it. Usage: anfs_validate_run <subject> [arg...]
anfs_validate_run() {
  _ANFS_V_ROWS=() _ANFS_V_N=()
  _anfs_validate_subject "$@"
  anfs_validate_end "${CLI_TOOL:-}${CLI_COMMAND:+ $CLI_COMMAND}"
}

# A subject's rows, added to those found so far; its word for the summary into REPLY
_anfs_validate_subject() {
  local subject="$1" fn what n0="${#_ANFS_V_ROWS[@]}"
  shift
  case "$subject" in
    kind:*)
      what="${subject#kind:}"
      fn="cli_validate_${what//-/_}"
      if ${CLI_OPT[staged]:-false} || [[ -n "${CLI_OPT[at]:-}" ]]; then
        ! ${CLI_OPT[staged]:-false} || [[ -z "${CLI_OPT[at]:-}" ]] ||
          cli_usage_err "$what validate: --staged or --at: the index, or a commit"
        ! ${CLI_OPT[staged]:-false} || (( $# == 0 )) || cli_usage_err "$what validate: --staged validates what the index holds: no names too"
        _anfs_validate_tree "$what" "$fn" "${CLI_OPT[at]:-}" "$@"
      elif declare -F "$fn" >/dev/null; then
        "$fn" "$@"
      else
        anfs_finding "${CLI_TOOL:-tool}" "$what" skip "no rules for a $what yet ($fn)"
      fi
      ;;
    config)
      what=config
      _anfs_validate_config
      ! declare -F cli_validate_config >/dev/null || cli_validate_config
      ;;
    installed)
      what=installed
      if declare -F cli_validate_installed >/dev/null; then cli_validate_installed "$@"
      else anfs_finding "${CLI_TOOL:-tool}" installed skip "no rules for what it put here yet (cli_validate_installed)"
      fi
      ;;
    *) echo "anfs_validate_run: '$subject' is not kind:<noun>, config or installed" >&2; return 70 ;;
  esac
  (( ${#_ANFS_V_ROWS[@]} > n0 )) || anfs_finding "${CLI_TOOL:-tool}" "$what" skip "nothing to validate"
  REPLY="$what"
}

# At a git hook (lib/anfs/git.sh's git check): pre-commit, each kind the running tool keeps, as the
# index holds it (the kinds the index changes no record of: no row); another hook, the tool's
# cli_git_check_<hook> with the hook's arguments. The rows not ok, aligned, to stderr; none when
# every one is ok. Exit 1 on a fail; a check of the tool's that refuses without a row, its status.
# Usage: anfs_validate_hook <hook> [arg...]
anfs_validate_hook() {
  local hook="$1" fn n rc=0
  shift
  _ANFS_V_ROWS=() _ANFS_V_N=()
  fn="cli_git_check_${hook//-/_}"
  if declare -F "$fn" >/dev/null; then
    "$fn" "$@" || rc=$?
  elif [[ "$hook" == pre-commit ]]; then
    declare -F anfs_kinds_load >/dev/null || source "${BASH_SOURCE[0]%/*}/kinds.sh"
    anfs_kinds_load
    for n in "${ANFS_KINDS[@]}"; do
      [[ "${ANFS_KIND_TOOL[$n]}" == "${CLI_TOOL:-}" && "${ANFS_KIND_CLASS[$n]}" != state ]] || continue
      # the rows say it: a rule function's own status is not the check's
      _anfs_validate_tree "${ANFS_KIND_NOUN[$n]}" "cli_validate_${ANFS_KIND_NOUN[$n]//-/_}" "" --quiet || true
    done
  fi
  if (( ${_ANFS_V_N[fail]:-0} + ${_ANFS_V_N[warn]:-0} )); then
    CLI_OPT[all]=false CLI_OPT[strict]=false
    # the group's list, for git check's rows (it declares messages, not a table)
    CLI_COMMAND="${CLI_COMMAND:-git check}"
    [[ -n "${CLI_TABLE[$CLI_COMMAND]:-}" ]] || _cli_table_declare "$CLI_COMMAND" "$_CLI_VALIDATE_TABLE"
    _ANFS_TABLE=aligned anfs_validate_end "${CLI_TOOL:-} git check $hook" >&2 || rc=1
  fi
  return "$rc"
}

# Print the rows found, the counts and next: on a terminal; the exit status (0, 1 with a fail, or a
# warn under --strict; 0 through the toolkit API). [after]: said after the counts, in brackets.
# Usage: anfs_validate_end <what, for the summary> [after]
anfs_validate_end() {
  local what="$1" after="${2:-}" row term=false terse=false next="" nextw="" fix st bad=0
  local -a shown=()
  if ! anfs_json_on && [[ "${_ANFS_TABLE:-}" != json && "${_ANFS_TABLE:-}" != tsv ]] &&
    [[ -t 1 || "${_ANFS_TABLE:-}" == aligned ]]; then
    term=true
    ! ${CLI_OPT[all]:-false} && ! anfs_list_filtering 2>/dev/null && terse=true
  fi
  for row in "${_ANFS_V_ROWS[@]}"; do
    st="${row%%"$ANFS_US"*}"
    fix="${row##*"$ANFS_US"}"            # the tool
    fix="${row%"$ANFS_US$fix"}" fix="${fix##*"$ANFS_US"}"
    case "$st" in
      fail) [[ -n "$next" || -z "$fix" ]] || next="$fix" ;;
      warn) [[ -n "$nextw" || -z "$fix" ]] || nextw="$fix" ;;
    esac
    ! $terse || [[ "$st" != ok ]] || continue
    shown+=("${row#*"$ANFS_US"}")
  done
  if ! $terse || (( ${#shown[@]} )); then
    for row in "${shown[@]}"; do printf '%s\n' "$row"; done | _ANFS_TABLE_NOCACHE=1 anfs_table
  fi
  if $term; then
    anfs_validate_counts
    anfs_summary "$what: $REPLY${after:+ ($after)}"
    anfs_next "${next:-$nextw}"
  fi
  (( ${_ANFS_V_N[fail]:-0} == 0 )) || bad=1
  ! ${CLI_OPT[strict]:-false} || (( ${_ANFS_V_N[warn]:-0} == 0 )) || bad=1
  [[ -z "${ANFS_RPC:-}" ]] || return 0
  return "$bad"
}

# --- --staged and --at -------------------------------------------------------------------------

# A kind's records as the index (no <rev>) or a commit holds them: their paths in a temp tree to
# <fn> (with the names given: those alone), then the tree gone. --quiet: no row when there is none
# (the hook's). Usage: _anfs_validate_tree <noun> <fn> <rev> [--quiet] [name...]
_anfs_validate_tree() {
  local what="$1" fn="$2" rev="$3" rc=0 quiet=false where
  shift 3
  [[ "${1:-}" != --quiet ]] || { quiet=true; shift; }
  where="the index changes"
  [[ -z "$rev" ]] || where="$rev holds"
  declare -F anfs_git_tree >/dev/null || source "${BASH_SOURCE[0]%/*}/git.sh"
  anfs_git_tree "$what" "$rev" "$@" || return
  if (( ${#ANFS_GIT_RECORDS[@]} == 0 )); then
    $quiet || anfs_finding "${CLI_TOOL:-tool}" "$what" skip "$where no $what${1:+ named $*}"
  elif ! declare -F "$fn" >/dev/null; then
    $quiet || anfs_finding "${CLI_TOOL:-tool}" "$what" skip "no rules for a $what yet ($fn)"
  else
    _ANFS_VALIDATE_TREE="$ANFS_GIT_TREE" ANFS_VALIDATE_REAL="$ANFS_GIT_DIR"
    "$fn" "${ANFS_GIT_RECORDS[@]}" || rc=$?
    _ANFS_VALIDATE_TREE="" ANFS_VALIDATE_REAL=""
  fi
  [[ -z "$ANFS_GIT_TREE" ]] || rm -rf -- "$ANFS_GIT_TREE"
  return "$rc"
}

# --- config: core's rules ------------------------------------------------------------------------

# 0 when tool <t>'s files (its local file, else its shipped one's active line: anfs_conf_value)
# give <name> the value the environment has: the files' own value, exported, is no override
_anfs_validate_files_say() {
  local want="${!2}"
  local "$2"   # hidden here, so anfs_conf_value reads the files
  anfs_conf_value "$1" "$2" && [[ "$REPLY" == "$want" ]]
}

# The tool's settings (config.sh's: the shipped <tool>.env, the cascade, <tool>.local.env, the
# environment): a name the local file or the environment sets that the tool does not declare
# (config.declared, warn: a typo, or a setting gone), a setting the environment overrides
# (config.env, warn), and, anfs's, an old name the environment sets (config.renamed, warn:
# lib/anfs/renames.tsv). Never a value. A tool that ships no <tool>.env: a skip row.
_anfs_validate_config() {
  local t="${CLI_TOOL:-}" dir shipped local_file i name up n=0 bad=0 skip
  local -A seen=() lineof=()
  [[ -n "$t" && "$t" != *" "* ]] || { anfs_finding "${t:-tool}" config skip "no settings of its own"; return 0; }
  declare -F _anfs_config_collect >/dev/null || source "${BASH_SOURCE[0]%/*}/config.sh"
  _anfs_conf_dir "$t"; dir="$REPLY"
  _anfs_conf_shipped "$dir" "$t"; shipped="$REPLY" local_file="$dir/$t.local.env"
  if [[ ! -f "$shipped" ]]; then
    anfs_finding "$t" config skip "ships no settings ($(anfs_display "$shipped"))"
    return 0
  fi
  _anfs_config_collect "$t"
  # the local file's line of each name (bash, no fork)
  if [[ -f "$local_file" ]]; then
    local l k=0
    while IFS= read -r l || [[ -n "$l" ]]; do
      k=$((k + 1))
      l="${l#"${l%%[![:space:]]*}"}" l="${l#export }"
      [[ "$l" =~ ^([A-Za-z_][A-Za-z0-9_]*)= && -z "${lineof[${BASH_REMATCH[1]}]:-}" ]] && lineof[${BASH_REMATCH[1]}]=$k
    done < "$local_file"
  fi
  for i in "${!_CF_NAMES[@]}"; do
    name="${_CF_NAMES[$i]}"
    seen[$name]=1
    [[ "$name" != ANFS_JOB ]] || continue
    n=$((n + 1))
    if [[ -z "${_CF_DECLARED[$i]}" ]]; then
      bad=$((bad + 1))
      anfs_finding "$name" config.declared warn "in $t.local.env, and no setting of $t (a typo, or a setting gone)" \
        file="$local_file" ${lineof[$name]:+line=${lineof[$name]}} field="$name" fix="$t config remove $name"
    elif [[ "${_CF_FROM[$i]}" == env ]]; then
      # the files' own value, exported (anfs shell init's ANFS_LIB, from anfs.local.env): no override
      ! _anfs_validate_files_say "$t" "$name" || continue
      bad=$((bad + 1))
      anfs_finding "$name" config.env warn "set by the environment, over $t's files" field="$name" fix="unset $name"
    fi
  done
  # the environment's names under the tool's prefix that it does not declare: none of its settings,
  # its Context or Internal names (every layer's file's: a person's copy may lack core's blocks),
  # an environment-only name (anfs_conf_env_only), nor a path the register derives (anfs-5q0ek).
  # anfs's prefix is every tool's too: a name of another tool's (ANFS_<TOOL>_, a tool with a
  # directory here) is its.
  declare -F anfs_tool_section_names >/dev/null || source "${BASH_SOURCE[0]%/*}/tool.sh"
  anfs_tool_prefix "$t"; up="${REPLY}_"
  skip=" $(for w in "${_CF_LF[@]:-$shipped}"; do anfs_tool_internal_settings "$w"; anfs_tool_context_settings "$w"; done | tr '\n' ' ') "
  local w others=" "
  if [[ "$t" == anfs ]]; then
    declare -F _anfs_migrate_renames_load >/dev/null || source "${BASH_SOURCE[0]%/*}/migrate.sh"
    _anfs_migrate_renames_load
    for w in "$ANFS_CONFIG_HOME"/tools/*/; do
      [[ -d "$w" ]] || continue
      w="${w%/}" w="${w##*/}"; anfs_tool_prefix "$w"; w="${REPLY#ANFS_}"; others+="${w%%_*} "
    done
  fi
  while IFS= read -r name; do
    [[ "$name" == "$up"* && -z "${seen[$name]:-}" && "$skip" != *" $name "* ]] || continue
    ! anfs_conf_env_only "$name" || continue
    ! anfs_tool_derived_name "$t" "$name" || continue
    [[ " $_ANFS_CONF_LOADED " != *" $name "* ]] || continue
    if [[ "$t" == anfs ]]; then
      [[ -z "${_ANFS_RN_NEW[$name]+x}" ]] || continue   # an old name: config.renamed's, below
      w="${name#ANFS_}" w="${w%%_*}"
      [[ "$others" != *" $w "* ]] || continue
      [[ ! "$name" =~ ^ANFS_(CONFIG|DATA|STATE|CACHE|LIB)_[A-Z0-9]+_HOME$ ]] || continue   # a register root
    fi
    bad=$((bad + 1))
    anfs_finding "$name" config.declared warn "set by the environment, and no setting of $t (a typo, or a setting gone)" \
      field="$name" fix="unset $name"
  done < <(compgen -e)
  # an old name in the environment (lib/anfs/renames.tsv, anfs-5q0ek): anfs's rows, every tool's names
  if [[ "$t" == anfs ]]; then
    while IFS= read -r name; do
      [[ -n "${_ANFS_RN_NEW[$name]+x}" ]] || continue
      _anfs_migrate_rn_says "$name"
      bad=$((bad + 1))
      anfs_finding "$name" config.renamed warn "set by the environment, an old name ($REPLY): unset it, or set the new one where it is exported" \
        field="$name" fix="unset $name"
    done < <(compgen -e)
  fi
  (( bad )) || anfs_finding "$t" config ok "$n setting$( (( n == 1 )) || echo s), each declared; none the environment overrides"
}

# --- anfs validate: the machine ------------------------------------------------------------------

# Every tool's `config validate --json` and `installation validate --json` (through their
# commands, never their files), its rows relayed with the tool's name, the tools run side by side.
# <tool> TAB <bin> lines on stdin (fed, not piped: the rows are the calling shell's). A tool that
# has no config validate (not on core's cli.sh) is a skip row; one whose run gives no JSON, a fail.
# Usage: anfs_validate_tools < <(...)
anfs_validate_tools() {
  local tool bin dir sub out err rc th ru st de fi li fe fx to
  local -a tools=() bins=()
  dir=$(mktemp -d "${TMPDIR:-/tmp}/anfs-validate.XXXXXX")
  while IFS=$'\t' read -r tool bin; do
    [[ -n "$tool" && -x "$bin" ]] || continue
    tools+=("$tool") bins+=("$bin")
    (
      sums=$(ANFS_LOG=off "$bin" __summaries </dev/null 2>/dev/null | tr '\0' '\n') || sums=""
      for sub in config installation; do
        grep -q "^$sub validate"$'\t' <<< "$sums" || continue
        rc=0
        ANFS_LOG=off _ANFS_TABLE=json "$bin" "$sub" validate --json </dev/null >"$dir/$tool.$sub.json" 2>"$dir/$tool.$sub.err" || rc=$?
        echo "$rc" > "$dir/$tool.$sub.rc"
      done
      grep -q "^config validate"$'\t' <<< "$sums" || : > "$dir/$tool.none"
    ) &
  done
  wait
  local i
  for i in "${!tools[@]}"; do
    tool="${tools[$i]}"
    if [[ -f "$dir/$tool.none" ]]; then
      anfs_finding "$tool" validate skip "no config validate (not on core's validate family)" tool="$tool"
      continue
    fi
    for sub in config installation; do
      [[ -f "$dir/$tool.$sub.rc" ]] || continue
      out="$dir/$tool.$sub.json"
      if ! jq -e 'type == "array"' "$out" >/dev/null 2>&1; then
        IFS= read -r err < "$dir/$tool.$sub.err" || true
        anfs_finding "$tool" "$sub" fail "$tool $sub validate --json gave no rows (exit $(cat "$dir/$tool.$sub.rc"))${err:+: $err}" \
          fix="$tool $sub validate" tool="$tool"
        continue
      fi
      while IFS=$'\x1f' read -r -d $'\x1e' th ru st de fi li fe fx to; do
        anfs_finding "$th" "$ru" "$st" "$de" ${fi:+file="$fi"} ${li:+line="$li"} ${fe:+field="$fe"} ${fx:+fix="$fx"} tool="${to:-$tool}"
      done < <(jq -j '.[] | [.thing, .rule, .status, .detail, .file, (.line // "" | tostring), .field, .fix, .tool]
        | map(. // "" | tostring) | join("\u001f") + "\u001e"' "$out")
    done
  done
  rm -rf -- "$dir"
}

# The bash floor's rules (anfs-s6ld2), over the files of each <dir> or <file>, as rows for <thing>:
#   bash.shebang    a /bin/bash shebang in a file that runs on the host (on a Mac that bash is 3.2),
#                   a test's fake written with one too: a script names `#!/usr/bin/env bash`,
#                   which the floor makes 5.2 (lib/anfs/bash.sh puts Homebrew's bash first on
#                   PATH). A machine image's files (images/) run in its guest: never looked at
#   bash.bootstrap  a file that says it keeps to the older bash (the bootstrap set's header, safe
#                   or compatible with 3.2, a test that runs it under macOS's /bin/bash:
#                   ANFS_BASH_CLAIM) and is not in the bootstrap set, the one list of what runs
#                   before the floor (lib/anfs/bootstrap.list, paths in anfs/kernel)
# Markdown is prose (the docs say what 3.2 is): never looked at. One grep for them all.
# Usage: anfs_validate_bash <thing> <dir|file>...
ANFS_BASH_CLAIM='BOOTSTRAP[ ]SET|3\.2[- ](safe|compatible)|[Bb]ash 3\.2 and 5|(under|with) whatever bash|keeps? to (bash )?3\.2|under (macOS.s )?(/bin/)?bash 3\.2|in bash 3\.2|macOS.s bash 3\.2|bash 3\.2"|use_bash[ ]3'
anfs_validate_bash() {
  local thing="$1" list="${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/bootstrap.list" e hit f rest n text rule
  shift
  (( $# )) || return 0
  local -a set=()
  local -A said=()
  if [[ -f "$list" ]]; then
    while IFS= read -r e; do [[ -z "$e" || "$e" == "#"* ]] || set+=("$e"); done < "$list"
  fi
  while IFS= read -r hit; do
    f="${hit%%:*}" rest="${hit#*:}"
    n="${rest%%:*}" text="${rest#*:}"
    for e in "${set[@]}"; do [[ "$f" != "$e" && "$f" != */"$e" ]] || continue 2; done
    if [[ "$text" =~ \#!/bin/bas[h]([^a-zA-Z0-9_-]|$) ]]; then
      [[ "$f" != */images/* ]] || continue
      rule=bash.shebang
    else
      rule=bash.bootstrap
    fi
    [[ -z "${said[$rule$f]:-}" ]] || continue
    said[$rule$f]=1
    if [[ "$rule" == bash.shebang ]]; then
      anfs_finding "$thing" "$rule" fail "${f##*/}:$n: a /bin/bash shebang is 3.2 on a Mac: #!/usr/bin/env bash (the floor, lib/anfs/bash.sh)" file="$f" line="$n"
    else
      anfs_finding "$thing" "$rule" fail "${f##*/}:$n: written for the older bash (3.2), and not in the bootstrap set (lib/anfs/bootstrap.list): write it for the floor, 5.2" file="$f" line="$n"
    fi
    said[$rule]=1
  done < <(grep -rIHn -E "#!/bin/bas[h]([^a-zA-Z0-9_-]|\$)|$ANFS_BASH_CLAIM" --exclude='*.md' --exclude-dir=.git \
             --exclude-dir=node_modules --exclude-dir=vendor -- "$@" 2>/dev/null)
  [[ -n "${said[bash.shebang]:-}" ]] || anfs_finding "$thing" bash.shebang ok "no /bin/bash shebang: the floor's bash"
  [[ -n "${said[bash.bootstrap]:-}" ]] || anfs_finding "$thing" bash.bootstrap ok "nothing written for the older bash outside the bootstrap set"
}
