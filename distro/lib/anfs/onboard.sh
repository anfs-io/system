#!/usr/bin/env bash
# anfs setup: from a fresh install to a machine that is yours
#
# install.sh leaves the tools and the shipped sources, and nothing about the person. onboard walks
# through what makes the machine theirs, one step at a time. anfs itself knows two steps:
#
#   packages   what the sources offer and is not installed (a package's `onboard.offer`)
#   repo       your own repo, a source under its name: started on this machine, or one you have
#
# Every other step belongs to an installed package, which declares it in package.yml (`onboard:`)
# and implements it in its install.sh: anfs/git brings your git identity and GitHub, anfs/ssh
# your key. The contract is in lib/ppm/onboard.sh. anfs knows none of them by
# name: it reads the declarations, orders the steps by their `after:` and `before:`, and runs
# each through `ppm __onboard`.
#
# Every step is detect, propose, apply. Nothing is recorded: a step looks at the machine each
# time, so a rerun does only what is still missing, and `anfs setup --check` is the detects
# alone. What steps learn (your name, your public key, the vault) they hand on through a facts
# file that lasts for the run.
#
# A step declares its questions in package.yml (`questions:` under the step: a name, a type,
# choices, a default, a check); every question is an option of `anfs setup` too (--<name>), so
# the walk runs without a terminal. Before a step that is not done runs, the walk asks what its
# questions still lack: a person at a terminal is asked (anfs_prompt), -y takes the defaults, and
# a question nobody answered is the step's usage error. anfs's own steps are declared the same
# way, in anfs/core's package.yml.
#
# Sourced by the anfs command, which provides tool() (the other tools, from ~/.local/bin) and
# the gitsrc_* functions already set up for anfs's lists.

# The organisation a repo onboard starts is named --repo-name, by default this machine's user name
# (_ob_repo_name). One you already have is its owner's organisation (gitsrc_add_own); which
# organisation is yours is gitsrc_own_repo's answer.
_OB_SEP="|"

# The steps of this run, in order: name, the package it is from (empty: anfs's own), summary, and
# the topic --collect groups it under (a heading a newcomer reads: "About you")
OB_NAMES=() OB_PKGS=() OB_SUMMARIES=() OB_TOPICS=()
OB_FACTS=""
# True when the step just run installed a package (an installs: true answer)
OB_INSTALLED=false
# What the steps said to run next (onboard_next: a step skipped for want of a browser)
OB_NEXTS=()
# package.yml files whose steps are in play though their packages are not installed (yet): what
# --collect was told will be installed (an installs: true answer)
OB_EXTRA_YMLS=()

# --- facts -------------------------------------------------------------------------------------

_ob_get() {
  awk -v k="$1" 'index($0, k "\t") == 1 { v = substr($0, length(k) + 2) } END { if (v != "") print v }' "$OB_FACTS"
}
_ob_set()    { printf '%s\t%s\n' "$1" "${2//$'\n'/ }" >> "$OB_FACTS"; }
_ob_detail() { _ob_set _detail "$*"; }
_ob_state()  { _ob_set _state "$1"; }

_ob_facts_start() {
  local key
  OB_FACTS=$(mktemp "${TMPDIR:-/tmp}/anfs-onboard.XXXXXX")
  anfs_on_exit 'rm -f "$OB_FACTS"'
  for key in "${!CLI_OPT[@]}"; do
    _ob_set "opt.$key" "${CLI_OPT[$key]}"
  done
}

# Go ahead with a step? True at once with -y. Unlike anfs_confirm a no is not the end of the
# run: the step is skipped and the next one is offered.
_ob_propose() {
  local answer
  ! ${CLI_OPT[yes]:-false} || return 0
  [[ -t 0 ]] || anfs_die "$1: pass -y to go ahead without a terminal"
  read -r -p "$1? [Y/n] " answer
  [[ "$answer" != [nN]* ]]
}

# --- what the sources declare ------------------------------------------------------------------

# Every package.yml of every source a bare name reaches (resolve: auto), the higher-priority source first
_ob_all_ymls() {
  local name file
  gitsrc_collect
  for name in "${GITSRC_NAMES[@]}"; do
    gitsrc_auto "$name" || continue
    gitsrc_dir_reply "$name"
    for file in "$REPLY"/packages/*/package.yml; do
      [[ -f "$file" ]] && printf '%s\n' "$file"
    done
  done
  return 0
}

# The package.yml of package <org>/<pkg>, into REPLY: in whichever of the organisation's sources
# holds it; empty when none does, or two do (refused, as every lookup refuses it)
_ob_org_yml() {
  local i f
  REPLY=""
  [[ "$1" == */* && "${1#*/}" != */* ]] || return 1
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    [[ "${GITSRC_ORGS[$i]:-${GITSRC_NAMES[$i]%%/*}}" == "${1%%/*}" ]] || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    [[ -f "$REPLY/packages/${1#*/}/package.yml" ]] || continue
    [[ -z "${f:-}" ]] || { REPLY=""; return 1; }
    f="$REPLY/packages/${1#*/}/package.yml"
  done
  REPLY="${f:-}"
  [[ -n "$REPLY" ]]
}

# What is installed, ppm's to say (lib/ppm/installed.sh: its records are its own)
declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"

# The package.yml of every installed package (ppm_installed_names: <org>/<pkg> each)
_ob_installed_ymls() {
  local q
  ppm_installed_names
  for q in $REPLY; do
    ! _ob_org_yml "$q" || printf '%s\n' "$REPLY"
  done
  return 0
}

# <org>/<pkg> of a package.yml path (sources/<org>/<source dir>/packages/<pkg>/package.yml)
_ob_qualified() {
  local rel="${1#"$_ANFS_SOURCES_DIR"/}" pkg
  rel="${rel%/package.yml}"
  if [[ "$rel" != "$1" && "$rel" == */*/packages/* ]]; then
    pkg="${rel##*/}"
    printf '%s\n' "${rel%%/*}/$pkg"
  else
    printf '%s\n' "${rel/\/packages\//\/}"
  fi
}

_ob_pkg_installed() {
  ppm_installed_names "${1##*/}"
  [[ -n "$REPLY" ]]
}

# anfs/core's package.yml, where anfs's own steps (packages, repo) are declared: in core's
# directory (_ANFS_CORE_DIR, paths.sh), never a path relative to this library
_ob_own_yml() {
  local f="$_ANFS_CORE_DIR/packages/core/package.yml"
  [[ ! -f "$f" ]] || printf '%s\n' "$f"
}

# --- questions ----------------------------------------------------------------------------------
#
# A step's questions, in its package.yml:
#
#   questions:
#     - name: email                     the option too: --email; the answer's key
#       type: input                     input (default) | confirm | select | multi
#       prompt: What email should go on your work?
#                                       the label: the question as a person would ask it, written
#                                       for a newcomer (no tool names, no ids); the option's help
#       help: Saved with your changes.  why it is asked, one line, shown under the question
#       kind: EMAIL                     the option's value word (default: the name, upper case)
#       choices:                        select, multi: a list of {value, label, help} (the label
#         - {value: a, label: A thing, help: why pick it}    shown, the value the answer), or of
#                                       "value: description"; or {run: [cmd, arg...]} printing
#                                       one per line "value<TAB>label<TAB>help" (label and help
#                                       may be left off: ppm list --columns=package,title)
#       none: Neither (or not now)      multi: one more choice, `none`, that picks nothing
#       flag: The profile (a stack)    the option's help, for whoever types it (default: prompt)
#       power: true                     not asked of a newcomer: the default is taken (or the
#                                       option given); `--<name> ask` asks it (the profile, the
#                                       extra packages)
#       default: {run: [git, config, --global, user.email]}   a value (multi: a list), or a command
#                                       whose first line is the value (multi: every line); {user}
#                                       in a value is this machine's user name. {answer: email}:
#                                       another question's answer, when it has one (else run:)
#       check: '^[^@ ]+@[^@ ]+$'        an extended regex every answer must match (select: an
#                                       answer that is no choice must match it, or it is refused)
#       when: {repo: url}               asked only when another answer is that value
#       collect: false                  never asked before the step runs: an option only, the
#                                       step asks for it itself (ssh's authorize)
#       secret: true                    input: asked masked; never written by --collect (the
#                                       answers file says it was left out), never in the facts:
#                                       given at apply time (-i asks it, or its option)
#       installs: true                  the answer is a package (select) or packages (multi):
#                                       installed (ppm install --by manual) before the step
#                                       runs, so its steps join the walk. Its choices are
#                                       typically what the sources offer for something:
#                                       {run: [ppm, list, --all, --meta, acme.backend,
#                                       "--columns=package,value"]}, installed or not
#
# A command (run:) is an argument list, never a shell; its first word is the toolkit's tool when
# ~/.local/bin has it, else it is found on PATH. It must only read: it runs while answers are
# collected. A command that fails or is missing gives no choices, or no default.

# The questions read, one entry per question, in declaration order: the step's name, the file,
# and where it is in the file (step and question index); then its fields
OQ_STEP=() OQ_FILE=() OQ_SI=() OQ_QI=() OQ_NAME=() OQ_TYPE=() OQ_PROMPT=() OQ_KIND=() OQ_CHECK=()
OQ_WHEN=() OQ_COLLECT=() OQ_INSTALLS=() OQ_SECRET=() OQ_HELP=() OQ_POWER=() OQ_NONE=() OQ_FLAG=()

# Read the questions of the steps declared in these package.yml files
_ob_questions_load() {
  local file step si qi name type prompt kind check when collect installs secret help power none flag
  OQ_STEP=() OQ_FILE=() OQ_SI=() OQ_QI=() OQ_NAME=() OQ_TYPE=() OQ_PROMPT=() OQ_KIND=() OQ_CHECK=()
  OQ_WHEN=() OQ_COLLECT=() OQ_INSTALLS=() OQ_SECRET=() OQ_HELP=() OQ_POWER=() OQ_NONE=() OQ_FLAG=()
  [[ $# -gt 0 ]] || return 0
  # Each field starts with "=", so an empty one is not folded away by read's tab splitting
  while IFS=$'\t' read -r file step si qi name type prompt kind check when collect installs secret help power none flag; do
    [[ -n "$file" && "$name" != "=" ]] || continue
    OQ_FILE+=("${file#=}") OQ_STEP+=("${step#=}") OQ_SI+=("${si#=}") OQ_QI+=("${qi#=}")
    OQ_NAME+=("${name#=}") OQ_TYPE+=("${type#=}") OQ_PROMPT+=("${prompt#=}") OQ_KIND+=("${kind#=}")
    OQ_CHECK+=("${check#=}") OQ_WHEN+=("${when#=}") OQ_COLLECT+=("${collect#=}") OQ_INSTALLS+=("${installs#=}") OQ_SECRET+=("${secret#=}")
    OQ_HELP+=("${help#=}") OQ_POWER+=("${power#=}") OQ_NONE+=("${none#=}") OQ_FLAG+=("${flag#=}")
  done < <(yq -N -r '.onboard.steps as $steps | ($steps // [] | to_entries[]) as $s | ($s.value.questions // [] | to_entries[]) as $q |
      ["=" + filename, "=" + $s.value.name, "=" + ($s.key | tostring), "=" + ($q.key | tostring),
       "=" + ($q.value.name // ""), "=" + ($q.value.type // "input"),
       "=" + (($q.value.prompt // "") | sub("[\t\n]+", " ")), "=" + ($q.value.kind // ""),
       "=" + ($q.value.check // ""),
       "=" + (($q.value.when // {}) | to_entries | map(.key + "=" + (.value | tostring)) | join(",")),
       "=" + ($q.value.collect | tostring), "=" + ($q.value.installs | tostring), "=" + ($q.value.secret | tostring),
       "=" + (($q.value.help // "") | sub("[\t\n]+", " ")), "=" + ($q.value.power | tostring),
       "=" + (($q.value.none // "") | sub("[\t\n]+", " ")), "=" + (($q.value.flag // "") | sub("[\t\n]+", " "))] | join("\t")' "$@" 2>/dev/null)
}

# Run a declared command (an argument list from package.yml) for its output; nothing on failure
_ob_run() {
  local bin="$1"
  shift
  [[ -n "$bin" ]] || return 0
  # anfs is this very command, wherever it runs from
  if [[ "$bin" == anfs && -x "$0" ]]; then bin="$0"
  elif anfs_tool_bin "$bin" && [[ -x "$REPLY" ]]; then bin="$REPLY"
  else command -v "$bin" >/dev/null 2>&1 || return 0
  fi
  "$bin" "$@" 2>/dev/null </dev/null || true
}

# Question i's choices, one per line, as anfs_prompt takes them: "value<TAB>label<TAB>help" (a
# named choice: a map, or a command's line), or "value: description"; then `none`, when declared
_ob_q_choices() {
  local i="$1" path
  local -a argv=()
  path=".onboard.steps[${OQ_SI[$i]}].questions[${OQ_QI[$i]}].choices"
  if [[ "$(yq -N -r "$path | kind" "${OQ_FILE[$i]}" 2>/dev/null)" == map ]]; then
    mapfile -t argv < <(yq -N -r "$path.run[]" "${OQ_FILE[$i]}" 2>/dev/null)
    _ob_run "${argv[@]}" |
      awk -F'\t' 'NF && $1 != "" { if (NF == 1) print $1 "\t" $1 "\t"; else if (NF == 2) print $1 "\t" $2 "\t"; else print $1 "\t" $2 "\t" $3 }'
  else
    # yq has no if: maps and strings are two streams, each line led by its index, put back in order
    yq -N -r "$path | select(kind == \"seq\") | to_entries[] |
      ((select(.value | kind == \"map\") | [(.key | tostring), (.value.value // \"\" | tostring),
        (.value.label // .value.value // \"\" | tostring), (.value.help // \"\" | tostring)] | join(\"\t\")),
       (select(.value | kind == \"scalar\") | (.key | tostring) + \"\t\" + (.value | tostring)))" "${OQ_FILE[$i]}" 2>/dev/null |
      sort -n -t$'\t' -k1,1 | cut -f2- | awk 'NF'
  fi
  [[ -z "${OQ_NONE[$i]}" ]] || printf 'none\t%s\t\n' "${OQ_NONE[$i]}"
}

# The listed choices' values of question i (a list's: a map's value, a string's before ": ")
_ob_q_values() {
  yq -N -r ".onboard.steps[${OQ_SI[$1]}].questions[${OQ_QI[$1]}].choices | select(kind == \"seq\") | to_entries[] |
    ((select(.value | kind == \"map\") | (.key | tostring) + \"\t\" + (.value.value | tostring)),
     (select(.value | kind == \"scalar\") | (.key | tostring) + \"\t\" + (.value | sub(\": .*\", \"\"))))" "${OQ_FILE[$1]}" 2>/dev/null |
    sort -n -t$'\t' -k1,1 | cut -f2- | awk 'NF'
}

# How <value> of question i is shown to a person: its choice's label (a named one), else itself
_ob_q_shown() {
  local i="$1" value="$2" line rest
  if [[ "${OQ_TYPE[$i]}" == select || "${OQ_TYPE[$i]}" == multi ]]; then
    while IFS= read -r line; do
      [[ "$line" == *$'\t'*$'\t'* && "${line%%$'\t'*}" == "$value" ]] || continue
      rest="${line#*$'\t'}"
      rest="${rest%%$'\t'*}"
      [[ -z "$rest" || "$rest" == - ]] || { printf '%s\n' "$rest"; return 0; }
    done < <(_ob_q_choices "$i")
  fi
  [[ "${OQ_TYPE[$i]}" != confirm ]] || { [[ "$value" == yes ]] && value=Yes || value=No; }
  printf '%s\n' "$value"
}

# Question i's default: a value, or a command's first line (multi: a list, or every line), as
# words one per line
_ob_q_default() {
  local i="$1" path kind name
  local -a argv=()
  path=".onboard.steps[${OQ_SI[$i]}].questions[${OQ_QI[$i]}].default"
  kind=$(yq -N -r "$path | kind" "${OQ_FILE[$i]}" 2>/dev/null)
  case "$kind" in
    map)
      # {answer: <question>}: what was answered to that one (a password manager's email: the email given),
      # else the run: command's
      name=$(yq -N -r "$path.answer // \"\"" "${OQ_FILE[$i]}" 2>/dev/null)
      if [[ -n "$name" && -n "${CLI_OPT[$name]:-}" ]]; then
        printf '%s\n' "${CLI_OPT[$name]}"
        return 0
      fi
      mapfile -t argv < <(yq -N -r "$path.run[]?" "${OQ_FILE[$i]}" 2>/dev/null)
      if [[ "${OQ_TYPE[$i]}" == multi ]]; then _ob_run "${argv[@]}" | awk 'NF { print $1 }'
      else _ob_run "${argv[@]}" | head -n 1
      fi
      ;;
    seq) yq -N -r "$path[]" "${OQ_FILE[$i]}" 2>/dev/null ;;
    scalar)
      # YAML's booleans are a confirm's yes and no
      yq -N -r "$path | select(tag != \"!!null\") | tostring" "${OQ_FILE[$i]}" 2>/dev/null |
        sed "s/^true\$/yes/; s/^false\$/no/; s/{user}/$(id -un)/g"
      ;;
  esac
}

# The option spec (cli_cmd --opt) of question i
_ob_q_spec() {
  local i="$1" kind="${OQ_KIND[$i]}" help="${OQ_FLAG[$i]:-${OQ_PROMPT[$i]}}" list
  [[ -n "$kind" ]] || { kind="${OQ_NAME[$i]^^}"; kind="${kind//-/_}"; }
  [[ "${OQ_TYPE[$i]}" != confirm ]] || kind="yes|no"
  if [[ "${OQ_TYPE[$i]}" == select || "${OQ_TYPE[$i]}" == multi ]]; then
    list=$( { _ob_q_values "$i"; [[ -z "${OQ_NONE[$i]}" ]] || echo none; } | paste -sd, - | sed 's/,/, /g')
    [[ -z "$list" ]] || help+=" ($list)"
  fi
  # a multi question's option repeats (KIND...: cli.sh refuses a one-value option given twice)
  [[ "${OQ_TYPE[$i]}" != multi ]] || kind+="..."
  printf -- '--%s %s: %s\n' "${OQ_NAME[$i]}" "$kind" "${help:-${OQ_NAME[$i]}}"
}

# The options the questions make, each once. From every package of every source, installed or
# not, and anfs's own: `anfs setup --install ssh --key local` must know --key before ssh is there.
onboard_options() {
  local -a files=()
  local i
  local -A seen=()
  command -v yq >/dev/null 2>&1 || return 0
  mapfile -t files < <(_ob_own_yml; _ob_all_ymls)
  [[ ${#files[@]} -gt 0 ]] || return 0
  _ob_questions_load "${files[@]}"
  for i in "${!OQ_NAME[@]}"; do
    [[ -z "${seen[${OQ_NAME[$i]}]:-}" ]] || continue
    seen[${OQ_NAME[$i]}]=1
    _ob_q_spec "$i"
  done
}

# True when question i is to be asked now: its `when:` holds (every key=value of it)
_ob_q_when() {
  local cond
  [[ -n "${OQ_WHEN[$1]}" ]] || return 0
  for cond in ${OQ_WHEN[$1]//,/ }; do
    [[ "${CLI_OPT[${cond%%=*}]:-}" == "${cond#*=}" ]] || return 1
  done
}

# Is <answer> one question i takes? A check refuses what it does not match; a select or multi with
# a list of choices refuses what is none of them, unless the check matches it.
_ob_q_valid() {
  local i="$1" answer="$2" choice choices
  [[ -z "${OQ_NONE[$i]}" || "$answer" != none ]] || return 0
  if [[ "${OQ_TYPE[$i]}" == select || "${OQ_TYPE[$i]}" == multi ]]; then
    choices=$(_ob_q_values "$i")
    if [[ -n "$choices" ]]; then
      while IFS= read -r choice; do
        [[ "$choice" != "$answer" ]] || return 0
      done <<< "$choices"
      [[ -n "${OQ_CHECK[$i]}" ]] || return 1
    fi
  fi
  [[ "${OQ_TYPE[$i]}" != confirm ]] || [[ "$answer" == yes || "$answer" == no ]] || return 1
  [[ -z "${OQ_CHECK[$i]}" ]] || [[ "$answer" =~ ${OQ_CHECK[$i]} ]]
}

# Why an answer to question i was refused, in a newcomer's words (-v: the pattern too)
_ob_q_hint() {
  local i="$1" out
  case "${OQ_TYPE[$i]}" in
    select|multi) out="pick from the list (its number)" ;;
    confirm) out="answer y or n" ;;
    *) out="that does not look right; please check it and try again" ;;
  esac
  ! anfs_verbose || [[ -z "${OQ_CHECK[$i]}" ]] || out+=" (it must match ${OQ_CHECK[$i]})"
  printf '%s\n' "$out"
}

# A power question (power: true) is not asked of a newcomer: its default is taken, or the option
# given. `--<name> ask` asks it, when someone is there to ask (else the default). True when
# question i is to be asked; else its answer is in CLI_OPT.
_ob_q_power() {
  local i="$1" name="${OQ_NAME[$1]}" default
  [[ "${OQ_POWER[$i]}" == true ]] || return 0
  if [[ "${CLI_OPT[$name]:-}" == ask ]]; then
    unset 'CLI_OPT[$name]'
    ! ${CLI_OPT[yes]:-false} && _cli_terminal && return 0
  fi
  [[ -z "${CLI_OPT[$name]:-}" ]] || return 1
  default="${OB_PREV[$name]:-}"
  [[ -n "$default" ]] || default=$(_ob_q_default "$i")
  [[ -z "$default" ]] || CLI_OPT[$name]="$default"
  return 1
}

# Ask question i of a person; the answer (multi: one per line) into REPLY, asked again until it is
# one the question takes. <default> is what Enter takes.
_ob_q_ask() {
  local i="$1" default="$2" w bad
  local -a choices=()
  if [[ "${OQ_TYPE[$i]}" == select || "${OQ_TYPE[$i]}" == multi ]]; then
    mapfile -t choices < <(_ob_q_choices "$i")
  fi
  local type="${OQ_TYPE[$i]}"
  [[ "${OQ_SECRET[$i]}" != true ]] || type=secret
  while :; do
    anfs_prompt "$type" "${OQ_PROMPT[$i]:-${OQ_NAME[$i]}}${OQ_HELP[$i]:+$'\n'${OQ_HELP[$i]}}" "${default//$'\n'/ }" "${choices[@]}"
    bad=""
    while IFS= read -r w; do
      [[ -z "$w" ]] || _ob_q_valid "$i" "$w" || bad="$w"
      # a command's choices are not checked when given (they may differ when applying), but
      # what a person picks here is one of those shown, or what the check takes
      [[ -z "$w" || ${#choices[@]} -eq 0 || -n "$bad" ]] || _ob_q_shown_has "$w" ||
        { [[ -n "${OQ_CHECK[$i]}" && "$w" =~ ${OQ_CHECK[$i]} ]]; } || bad="$w"
    done <<< "$REPLY"
    [[ -z "$REPLY" && "${OQ_TYPE[$i]}" != multi ]] && [[ -z "$default" ]] && { echo "  an answer is needed" >&2; continue; }
    # none (a multi's "neither") with other picks is no pick of its own
    if [[ -n "${OQ_NONE[$i]}" && "$REPLY" == *$'\n'* ]]; then
      REPLY=$(grep -vx none <<< "$REPLY" || true)
    fi
    [[ -n "$bad" ]] || return 0
    echo "  '$bad' is not an answer this takes: $(_ob_q_hint "$i")" >&2
  done
}

# True when <value> is one of the caller's choices (anfs_prompt's lines: its value is the first word)
_ob_q_shown_has() {
  local c
  for c in "${choices[@]}"; do
    c="${c%%$'\t'*}"
    [[ "${c%%: *}" != "$1" ]] || return 0
  done
  return 1
}

# The answer to question i: given (an option, an answers file), else asked of a person, else (-y)
# the default. Into CLI_OPT and the facts, where the steps read it (onboard_opt). An answer given
# that the question does not take is a usage error. Nothing when there is nobody to ask: the step
# then asks itself, and without a terminal that is its usage error naming the option.
_ob_q_answer() {
  local i="$1" name="${OQ_NAME[$1]}" w default
  _ob_q_power "$i" || true
  if [[ -n "${CLI_OPT[$name]+set}" && -n "${CLI_OPT[$name]}" ]]; then
    while IFS= read -r w; do
      [[ -z "$w" ]] || _ob_q_valid "$i" "$w" ||
        cli_usage_err "--$name is not '$w'$(_ob_q_spec "$i" | sed -n 's/.*(\(.*\)).*/ (one of: \1)/p' | head -n 1)"
    done <<< "${CLI_OPT[$name]}"
    [[ "${OQ_SECRET[$i]}" == true ]] || _ob_set "opt.$name" "${CLI_OPT[$name]}"
    return 0
  fi
  default=$(_ob_q_default "$i")
  if ${CLI_OPT[yes]:-false}; then
    [[ -z "$default" ]] || CLI_OPT[$name]="$default"
  elif _cli_terminal; then
    _ob_q_ask "$i" "$default"
    [[ -z "$REPLY" ]] || CLI_OPT[$name]="$REPLY"
  fi
  [[ -z "${CLI_OPT[$name]:-}" || "${OQ_SECRET[$i]}" == true ]] || _ob_set "opt.$name" "${CLI_OPT[$name]}"
  return 0
}

# What the step's questions lack, answered before it runs (_ob_q_answer); `collect: false` ones
# are the step's own to ask
_ob_ask_step() {
  local step="$1" i
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$step" && "${OQ_COLLECT[$i]}" != false ]] || continue
    _ob_q_when "$i" || continue
    _ob_q_answer "$i"
  done
}

# Lines "repo/pkg|title|offer" for what is offered and not installed (title: package.yml's, a
# person's name for it; may be empty); a package name counts once
_ob_offers() {
  local -a files=()
  local file title offer qualified seen=" "
  mapfile -t files < <(_ob_all_ymls)
  [[ ${#files[@]} -gt 0 ]] || return 0
  while IFS="$_OB_SEP" read -r file title offer; do
    [[ -n "$file" && -n "$offer" ]] || continue
    qualified=$(_ob_qualified "$file")
    [[ "$seen" != *" ${qualified##*/} "* ]] || continue
    seen="$seen${qualified##*/} "
    _ob_pkg_installed "$qualified" || printf '%s%s%s%s%s\n' "$qualified" "$_OB_SEP" "$title" "$_OB_SEP" "$offer"
  done < <(yq -N -r 'select(.onboard.offer != null) | [filename, ((.title // "") | sub("[|]", "/")), .onboard.offer] | join("|")' "${files[@]}" 2>/dev/null)
}

# What a package dir depends on, one name per line (anfs_resolve's deps function: ppm's)
_ob_deps() { ppm_depends "$1"; }

# The packages these specs name and everything they depend on, dependencies first (anfs_resolve,
# as ppm orders an install), one "<org>/<pkg><TAB>package.yml" per line. Nothing when a name cannot
# be resolved (an unknown one, a cycle): the caller keeps its own order then.
_ob_resolve() {
  [[ $# -gt 0 ]] || return 0
  (
    local i q file
    # packages layer, as ppm resolves them (resolve.sh)
    _ANFS_RESOLVE_LAYERS=true _ANFS_RESOLVE_MARKER=package.yml _ANFS_NAME_NEST=false
    anfs_sources packages
    anfs_resolve packages _ob_deps "$@" >/dev/null 2>&1
    for i in "${!ANFS_ORDER[@]}"; do
      q="${ANFS_ORDER[$i]}"
      file="${ANFS_ORDER_DIRS[$i]}/package.yml"
      printf '%s\t%s\n' "$q" "$file"
    done
  ) 2>/dev/null || true
}

# The package.yml files whose steps are in play: anfs's own first, then every installed package's
# (anfs/core's installed copy is anfs's own, not read twice) and those of OB_EXTRA_YMLS (a profile's
# packages, an installs: pick) with what they depend on, which installing them brings: anfs/git's
# ssh. Only files that declare steps; dependencies first (a package's steps before those of the
# packages depending on it), each once. `after:` and `before:` still order the steps themselves.
_ob_step_files() {
  local own file q
  local -a cands=() roots=() stepped=()
  local -A seen=() inset=()
  own=$(_ob_own_yml)
  [[ -z "$own" ]] || printf '%s\n' "$own"
  mapfile -t cands < <(_ob_installed_ymls)
  for file in "${OB_EXTRA_YMLS[@]}"; do roots+=("$(_ob_qualified "$file")"); done
  if [[ ${#roots[@]} -gt 0 ]]; then
    while IFS=$'\t' read -r q file; do [[ -z "$file" ]] || cands+=("$file"); done < <(_ob_resolve "${roots[@]}")
    cands+=("${OB_EXTRA_YMLS[@]}")
  fi
  [[ ${#cands[@]} -gt 0 ]] || return 0
  # the ones with steps (one yq call), each once, never anfs's own
  while IFS= read -r file; do
    [[ -n "$file" && "$file" != "$own" && -z "${seen[$file]:-}" ]] || continue
    [[ "$(_ob_qualified "$file")" != anfs/core ]] || continue
    seen[$file]=1 inset[$file]=1
    stepped+=("$file")
  done < <(yq -N -r 'select(.onboard.steps != null) | filename' "${cands[@]}" 2>/dev/null)
  [[ ${#stepped[@]} -gt 0 ]] || return 0
  roots=()
  for file in "${stepped[@]}"; do roots+=("$(_ob_qualified "$file")"); done
  # dependencies first; what the resolver does not give (it failed) keeps the order found
  while IFS=$'\t' read -r q file; do
    [[ -n "${inset[$file]:-}" ]] || continue
    unset 'inset[$file]'
    printf '%s\n' "$file"
  done < <(_ob_resolve "${roots[@]}")
  for file in "${stepped[@]}"; do
    [[ -z "${inset[$file]:-}" ]] || printf '%s\n' "$file"
  done
}

# The package.yml of a package spec (<org>/<pkg>, or a bare name: the first organisation, of those
# a bare name reaches, that has it)
_ob_pkg_yml() {
  local name
  if [[ "$1" == */* ]]; then
    ! _ob_org_yml "$1" || printf '%s\n' "$REPLY"
    return 0
  fi
  gitsrc_collect
  for name in "${GITSRC_NAMES[@]}"; do
    gitsrc_auto "$name" || continue
    _ob_org_yml "${GITSRC_ORGS[$(gitsrc_index "$name")]:-${name%%/*}}/$1" || continue
    printf '%s\n' "$REPLY"
    return 0
  done
}

# Fill OB_NAMES, OB_PKGS and OB_SUMMARIES: the steps in play (_ob_step_files; anfs's own are run
# here, the package empty) but packages, which runs first, ordered so that each comes after what
# it names in `after:` and before what it names in `before:`. Otherwise the order is the one they
# were found in. A cycle is cut where it is met. Their questions are read too (_ob_questions_load).
_ob_discover() {
  local -a files=() names=() pkgs=() sums=() afters=() befores=() placed=() topics=()
  local file name after before summary topic i j n ready pick dep last="" own pkg

  own=$(_ob_own_yml)
  mapfile -t files < <(_ob_step_files)
  if [[ ${#files[@]} -gt 0 ]]; then
    while IFS="$_OB_SEP" read -r file name after before topic summary; do
      [[ -n "$file" && -n "$name" ]] || continue
      pkg=$(_ob_qualified "$file")
      [[ "$file" != "$own" ]] || { pkg=""; [[ "$name" != packages && "$name" != profile ]] || continue; }
      names+=("$name") pkgs+=("$pkg") sums+=("$summary") topics+=("$topic")
      afters+=("$after") befores+=("$before")
    done < <(yq -N -r '.onboard.steps[]? | [filename, .name, ((.after // []) | join(" ")), ((.before // []) | join(" ")), ((.topic // "") | sub("[|]", "/")), (.summary // "")] | join("|")' "${files[@]}" 2>/dev/null)
  fi
  _ob_questions_load "${files[@]}"

  # before: [x] on a step is after: [it] on x
  n=${#names[@]}
  for ((i = 0; i < n; i++)); do
    for dep in ${befores[$i]}; do
      for ((j = 0; j < n; j++)); do
        [[ "${names[$j]}" != "$dep" ]] || afters[$j]="${afters[$j]} ${names[$i]}"
      done
    done
  done

  OB_NAMES=() OB_PKGS=() OB_SUMMARIES=() OB_TOPICS=()
  for ((i = 0; i < n; i++)); do placed[$i]=false; done
  while [[ ${#OB_NAMES[@]} -lt $n ]]; do
    # Of the steps that wait on nothing: the next one of the package just placed, so a
    # package's steps stay together where they can; else the first as it was found
    pick=-1
    for ((i = 0; i < n; i++)); do
      ! ${placed[$i]} || continue
      ready=true
      for dep in ${afters[$i]}; do
        for ((j = 0; j < n; j++)); do
          if [[ "${names[$j]}" == "$dep" && $j -ne $i ]] && ! ${placed[$j]}; then ready=false; fi
        done
      done
      $ready || continue
      [[ $pick -ge 0 ]] || pick=$i
      if [[ -n "$last" && "${pkgs[$i]}" == "$last" ]]; then pick=$i; break; fi
    done
    # Nothing is ready: the steps left wait on each other. Take the first as it was found.
    if [[ $pick -lt 0 ]]; then
      for ((i = 0; i < n; i++)); do
        if ! ${placed[$i]}; then pick=$i; break; fi
      done
    fi
    placed[$pick]=true
    last="${pkgs[$pick]}"
    OB_NAMES+=("${names[$pick]}") OB_PKGS+=("${pkgs[$pick]}") OB_SUMMARIES+=("${sums[$pick]}") OB_TOPICS+=("${topics[$pick]}")
  done
}

# --- profile: which packages, and so which steps, are in play -----------------------------------
#
# A profile is a stack named onboard-* in a source (core's onboard-minimal, onboard-full). Its
# packages' steps are in play though nothing is installed yet (--collect asks them); applying it
# is `stm install -y <profile>` (the packages claimed by the stack, as any stack's: `stm remove
# <profile>` is its undoing). Only a stack's own packages: not those of the stacks it names. When
# no source has a profile, there is no question; `none` (-y's default) keeps today's walk, the
# steps of what is installed.

# The stack id (<org>/<name>) of a stack.yml in the sources (sources/<org>/<source dir>/stacks/
# <name>/stack.yml), into REPLY
_ob_stack_id() {
  local rel="${1#"$_ANFS_SOURCES_DIR"/}" name="${1%/stack.yml}"
  REPLY="${rel%%/*}/${name##*/}"
}

# Every profile's stack.yml of the sources a bare name reaches (resolve: auto), the
# higher-priority organisation first, a name once (the first organisation's)
_ob_profile_ymls() {
  local i dir
  local -A seen=()
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_auto "${GITSRC_NAMES[$i]}" || continue
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    for dir in "$REPLY"/stacks/onboard-*/; do
      [[ -f "$dir/stack.yml" ]] || continue
      dir="${dir%/}"
      [[ -z "${seen[${dir##*/}]:-}" ]] || continue
      seen[${dir##*/}]=1
      printf '%s\n' "$dir/stack.yml"
    done
  done
  return 0
}

# "<org>/onboard-x<TAB>description" for every profile (_ob_profile_ymls); none last
_ob_profiles() {
  local yml desc
  while IFS= read -r yml; do
    [[ -n "$yml" ]] || continue
    _ob_stack_id "$yml"
    desc=$(yq -r '.description // ""' "$yml" 2>/dev/null)
    printf '%s\t%s\n' "$REPLY" "$desc"
  done < <(_ob_profile_ymls)
  return 0
}

# The profile taken when none is named: onboard-full, the higher-priority source's, else none
ONBOARD_DEFAULT_PROFILE=onboard-full

# Plumbing, the profile question's choices ("<org>/onboard-x<TAB>its description<TAB>"; none);
# --default: the default, alone
cmd___profiles() {
  local list line
  list=$(_ob_profiles)
  if [[ "${1:-}" == --default ]]; then
    while IFS= read -r line; do
      line="${line%%$'\t'*}"
      [[ "${line#*/}" != "$ONBOARD_DEFAULT_PROFILE" ]] || { printf '%s\n' "$line"; return 0; }
    done <<< "$list"
    echo none
    return 0
  fi
  [[ -n "$list" ]] || return 0
  while IFS= read -r line; do
    printf '%s\t%s\t\n' "${line%%$'\t'*}" "${line#*$'\t'}"
  done <<< "$list"
  printf 'none\tOnly what is installed already\t\n'
}

# The profile in play, as a person reads it: its description (-v: its id too)
_ob_profile_said() {
  local yml desc rel
  yml=$(_ob_profile_yml)
  if [[ -z "$yml" ]]; then
    printf 'Only what is installed on this computer already.\n'
    return 0
  fi
  desc=$(yq -r '.description // ""' "$yml" 2>/dev/null)
  _ob_stack_id "$yml"; rel="$REPLY"
  [[ -n "$desc" ]] || desc="$rel"
  printf '%s.' "${desc%.}"
  ! anfs_verbose || printf ' (%s; --profile picks another)' "$rel"
  printf '\n'
}

# The stack.yml of the profile answered (<org>/onboard-x, or a bare name: the first organisation's)
_ob_profile_yml() {
  local p="${CLI_OPT[profile]:-}" yml
  [[ -n "$p" && "$p" != none ]] || return 0
  while IFS= read -r yml; do
    [[ -n "$yml" ]] || continue
    _ob_stack_id "$yml"
    if [[ "$REPLY" == "$p" || "${REPLY#*/}" == "$p" ]]; then
      printf '%s\n' "$yml"
      return 0
    fi
  done < <(_ob_profile_ymls)
  cli_usage_err "--profile is none or one of: $(_ob_profiles | cut -f1 | paste -sd' ' -)"
}

# The profile's packages' package.yml files into OB_EXTRA_YMLS, so their steps are in play
_ob_profile_extra() {
  local yml spec file
  _ob_profile_yml >/dev/null                 # one no source has: the usage error, here
  yml=$(_ob_profile_yml)
  [[ -n "$yml" ]] || return 0
  while IFS= read -r spec; do
    [[ -n "$spec" ]] || continue
    file=$(_ob_pkg_yml "$spec")
    [[ -z "$file" || " ${OB_EXTRA_YMLS[*]-} " == *" $file "* ]] || OB_EXTRA_YMLS+=("$file")
  done < <(yq -r '.packages[]? | ((select(kind == "scalar")) // (keys | .[0]))' "$yml" 2>/dev/null)
}

_onboard_profile_detect() {
  local p="${CLI_OPT[profile]:-}" yml rel
  if [[ "$p" == none ]]; then
    _ob_state skip
    _ob_detail "none: the steps of what is installed"
    return 0
  fi
  if [[ -z "$p" ]]; then
    _ob_state optional
    _ob_detail "none picked (--profile: $(_ob_profiles | cut -f1 | paste -sd' ' -))"
    return 1
  fi
  yml=$(_ob_profile_yml)
  _ob_stack_id "$yml"; rel="$REPLY"
  if [[ -f "$ANFS_STATE_HOME/stacks/$rel.yml" ]]; then
    _ob_detail "$rel"
    return 0
  fi
  _ob_detail "$rel, not installed"
  return 1
}

# The profile, installed as the stack it is (stm install -y: the plan is the walk's)
_onboard_profile() {
  local yml rel bin="$_ANFS_DISTRO_BIN/stm"
  ! _onboard_profile_detect || return 0
  [[ -n "${CLI_OPT[profile]:-}" ]] || return 1
  yml=$(_ob_profile_yml)
  _ob_stack_id "$yml"; rel="$REPLY"
  # the stm beside the anfs that runs (a checkout's, a job's)
  [[ ! -x "${0%/*}/stm" ]] || bin="${0%/*}/stm"
  "$bin" install -y "$rel" || anfs_die "stm install $rel failed"
  hash -r
  _onboard_profile_detect
}

# --- packages: what is on offer ----------------------------------------------------------------

_onboard_packages_detect() {
  local offers list=""
  offers=$(_ob_offers)
  if [[ -z "$offers" ]]; then
    _ob_detail "nothing more on offer"
    return 0
  fi
  list=$(cut -d"$_OB_SEP" -f1 <<< "$offers" | tr '\n' ' ')
  _ob_detail "on offer: ${list% } (--install)"
  _ob_state optional
  return 1
}

# Never on -y alone: what gets installed is picked (the install question), or named with --install
_onboard_packages() {
  local wanted="${CLI_OPT[install]:-}" offers line qualified
  local -a all=() pick=()
  offers=$(_ob_offers)
  [[ -n "$offers" ]] || { _ob_detail "nothing more on offer"; return 0; }
  mapfile -t all <<< "$offers"

  if [[ -n "$wanted" ]]; then
    for line in "${all[@]}"; do
      qualified="${line%%"$_OB_SEP"*}"
      if grep -qxF -e all -e "$qualified" -e "${qualified##*/}" <<< "${wanted// /$'\n'}"; then
        pick+=("$qualified")
      fi
    done
  fi

  if [[ ${#pick[@]} -gt 0 ]]; then
    tool ppm install --by manual "${pick[@]}" || anfs_die "ppm install ${pick[*]} failed"
    hash -r
  fi
  _onboard_packages_detect
}

# Plumbing, the install question's choices: what is on offer, "repo/pkg<TAB>title<TAB>offer" per
# line (the title: the package's name for a person, else its own)
cmd___offers() {
  local q title offer
  command -v yq >/dev/null 2>&1 || return 0
  while IFS="$_OB_SEP" read -r q title offer; do
    [[ -z "$q" ]] || printf '%s\t%s\t%s\n' "$q" "${title:-${q##*/}}" "$offer"
  done < <(_ob_offers)
}

# --- repo: your own -----------------------------------------------------------------------------

# What the user source is listed as (a git URL or a path), or nothing
_ob_user_entry() {
  local i
  gitsrc_collect
  gitsrc_own_repo || return 0
  i=$(gitsrc_index "$REPLY")
  [[ "$i" == 9999 ]] || printf '%s\n' "${GITSRC_URLS[$i]}"
}

_onboard_repo_detect() {
  local entry
  entry=$(_ob_user_entry)
  if [[ -z "$entry" && "${CLI_OPT[repo]:-}" == skip ]]; then
    _ob_state skip
    _ob_detail "skipped (--repo skip)"
    return 0
  fi
  if [[ -z "$entry" ]]; then
    _ob_detail "no repo of your own"
    return 1
  fi
  gitsrc_is_git_url "$entry" || entry="$(anfs_display "$entry") (on this machine only)"
  _ob_detail "$entry"
}

_ob_commit() {
  local dir="$1" msg="$2" user name email
  user=$(id -un)
  name=$(_ob_get name) email=$(_ob_get email)
  git -C "$dir" add -A
  ! git -C "$dir" diff --cached --quiet || return 0
  git -C "$dir" -c user.name="${name:-$user}" -c user.email="${email:-$user@$(hostname -s)}" \
    commit -q -m "$msg"
}

# The name of the repo onboard starts, into REPLY: --repo-name, else this machine's user name;
# 64 when it cannot be an organisation's name (letters, digits, . _ -; not user or local)
_ob_repo_name() {
  local n="${CLI_OPT[repo-name]:-}"
  [[ -n "$n" ]] || n=$(id -un)
  _gitsrc_label_ok "$n" ||
    anfs_fail 64 "your organisation's name '$n' cannot be one (letters, digits, . _ -; not user or local): give it one with --repo-name NAME"
  REPLY="$n"
}

# Start your own repo: your organisation's default source, a git repo at sources/<its name>/anfs,
# first in the machine's list (priority 1, resolve: auto; its origin the directory itself, never
# pulled until it has a remote), with its organization.yml naming the organisation.
# Usage: _onboard_repo_init <dir> <name>
_onboard_repo_init() {
  local dir="$1" org="$2"

  if [[ -e "$dir" ]]; then
    anfs_warn "$dir exists but is not a listed source; list it (anfs organization create $org --resolve auto --priority 1; anfs source update $org/anfs origin=$dir) or move it away"
    return 1
  fi

  mkdir -p "$dir"
  git -C "$dir" init -q
  printf '%s\n' "# The organisation $org: its name (the namespace of its addresses, $org/<name>) and its" \
    "# sources, this repo (anfs) first; anfs source pull links this file on every machine" \
    "name: $org" 'sources:' '  anfs: {origin: .anfs}' > "$dir/organization.yml"
  gitsrc_add_own "$dir" "$org" >/dev/null 2>&1 || { anfs_warn "could not list $dir as your organisation's repo"; return 1; }
  _ob_commit "$dir" "anfs setup: $org, your own organisation"
}

# A repo you already have: your own organisation, first in the machine's list under the name it
# gives itself (name: in its organization.yml, else its owner's or the repo's name), cloned, and
# its layer of core's package installed when it has one (what anfs setup --repo does)
_onboard_repo_use() {
  local org url="$1" dir
  org=$(gitsrc_add_own "$url") || anfs_die "could not clone $url"
  gitsrc_dir_reply "$org/anfs"; dir="$REPLY"
  if anfs_own_layer "$dir"; then
    tool ppm install --by manual -f "$org/$REPLY" || anfs_die "ppm install -f $org/$REPLY failed"
  fi
}

# --repo local starts one here; --repo new does the same and tells whichever package can publish
# it (anfs/git, on GitHub) to do so; --repo url is one you have, at --repo-url (a git URL or a
# path, given as --repo itself too); --repo skip leaves it for later.
_onboard_repo() {
  local mode="${CLI_OPT[repo]:-}" dir
  ! _onboard_repo_detect || return 0

  if [[ -z "$mode" ]]; then
    anfs_choose --repo "Your own repo: your packages, containers and skills, and the sources of your organisation" \
      "local: start one on this machine" "url: one you have"
    mode="$REPLY"
  fi
  if [[ "$mode" == url ]]; then
    mode="${CLI_OPT[repo-url]:-}"
    [[ -n "$mode" ]] || { anfs_ask --repo-url "Its git URL"; mode="$REPLY"; }
  fi

  case "$mode" in
    new|local)
      _ob_repo_name
      local label="$REPLY"
      gitsrc_dir_reply "$label"; dir="$REPLY"
      _ob_propose "Start your repo at $(anfs_display "$dir")" || return 1
      _onboard_repo_init "$dir" "$label" || return 1
      ;;
    *)
      gitsrc_is_git_url "$mode" || [[ -d "$mode" ]] || cli_usage_err "--repo is local, new, url, skip or a git URL, not '$mode'"
      _onboard_repo_use "$mode"
      ;;
  esac
  _onboard_repo_detect
}

# --- the walk ----------------------------------------------------------------------------------

# Not a step: a new shell has Homebrew, ~/.local/bin and the snippets only through anfs's line
# (eval "$(anfs shell init <shell>)"): a shell package's rc carries it where the packages are
# linked into the home; under a package root, the home's rc is the person's own, which install.sh
# puts the line in (a block marked # >>> anfs >>>, anfs-ly8tf), or this says to add it
# (anfs-u2r9o). Reported so --check says why brew is "not found".
_onboard_shell_detect() {
  local shell
  # setup's (lib/anfs/setup.sh), which `anfs setup --steps` and --check do not load
  declare -F _setup_login_shell >/dev/null || source "${BASH_SOURCE[0]%/*}/setup.sh"
  _setup_login_shell
  shell="$REPLY"
  if [[ -z "$shell" ]]; then
    _ob_detail "login shell unknown"
    _ob_state n/a
    return 0
  fi
  local line="eval \"\$(anfs shell init $shell)\"" rc f
  # the shell's package carries the line only where its rc files are the home's (the old layout);
  # under a package root (a new machine's) the home's rc is the person's own, and needs the line
  if _ob_pkg_installed "$shell" && [[ "$ANFS_PACKAGE_ROOT" == "$HOME" ]]; then
    _ob_detail "$shell"
    return 0
  fi
  case "$shell" in
    zsh) rc=("${ZDOTDIR:-$HOME}/.zshrc" "$HOME/.zshrc" "$HOME/.zshenv" "$HOME/.zprofile") ;;
    bash) rc=("$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile") ;;
    *) rc=() ;;
  esac
  for f in "${rc[@]}"; do
    [[ -f "$f" ]] && grep -qE '^[^#]*anfs shell init|^# >>> anfs >>>$' "$f" || continue
    _ob_detail "$shell ($(anfs_display "$f") has anfs's line)"
    return 0
  done
  if [[ "$ANFS_PACKAGE_ROOT" != "$HOME" ]]; then
    _ob_detail "$shell: no rc has anfs's line: add $line to $(anfs_display "${rc[0]:-your rc}")"
  else
    _ob_detail "no package installed for $shell (ppm install $shell, or $line in your rc)"
  fi
  return 1
}

# Run one step's detect, or the step itself (apply). A package's runs in ppm; anfs's own here.
# True when the step is done. A status past 1 is the step refusing to go on (64: a question
# no option answered), and ends the walk with it.
_ob_step() {
  local name="$1" pkg="$2" mode="$3" fn rc=0
  _ob_set _detail ""
  _ob_set _state ""
  if [[ -z "$pkg" ]]; then
    fn="_onboard_$name"
    [[ "$mode" != detect ]] || fn="${fn}_detect"
    "$fn" || rc=$?
  else
    fn="onboard_${name//-/_}"
    [[ "$mode" != detect ]] || fn="${fn}_detect"
    _ANFS_ONBOARD_FACTS="$OB_FACTS" _ANFS_ONBOARD_YES="${CLI_OPT[yes]:-false}" \
      tool ppm __onboard "$pkg" "$fn" || rc=$?
  fi
  [[ $rc -le 1 ]] || exit "$rc"
  return $rc
}

# A step, applied: looked at first; when it is not done, what its questions lack is answered
# (_ob_ask_step), the packages an `installs: true` answer names are installed, then it runs
_ob_apply() {
  local rc=0 next
  ! _ob_step "$1" "$2" detect || return 0
  _ob_ask_step "$1"
  _ob_install_picks "$1"
  _ob_step "$1" "$2" apply || rc=$?
  # what the step said the person runs to finish it (onboard_next): said once the walk is over
  next=$(_ob_get _next)
  if [[ -n "$next" ]]; then
    OB_NEXTS+=("$next")
    _ob_set _next ""
  fi
  return $rc
}

# The packages the step's `installs: true` questions were answered with, installed when they are
# not: on the person's behalf, so with their claim
_ob_install_picks() {
  local step="$1" i p
  local -a pick=()
  # the packages step installs its own picks (all, bare names)
  [[ "$step" != packages ]] || return 0
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$step" && "${OQ_INSTALLS[$i]}" == true ]] || continue
    _ob_q_when "$i" || continue
    while IFS= read -r p; do
      [[ -n "$p" && "$p" != none ]] || continue
      _ob_pkg_installed "$p" || pick+=("$p")
    done <<< "${CLI_OPT[${OQ_NAME[$i]}]:-}"
  done
  [[ ${#pick[@]} -gt 0 ]] || return 0
  anfs_info "   installing ${pick[*]}"
  tool ppm install --by manual "${pick[@]}" || anfs_die "ppm install ${pick[*]} failed"
  hash -r
  OB_INSTALLED=true
}

# --- collect, then apply ----------------------------------------------------------------------
#
# `anfs setup --collect [-o FILE]` asks every question of the steps in play and acts on
# nothing: it looks at the machine (each step's detect, which has no side effects; --fresh not
# even that), runs the questions' read-only commands, and writes the answers. `anfs setup
# --answers FILE` is then the walk with those answers given, as if typed (an option on the line
# wins): -y for the rest's defaults, unattended; -i (or a terminal) to be asked what the file
# lacks. A preseed for a person: the same file each time, on a VM.
#
#   # anfs setup answers (anfs setup --collect, <date>)
#   answers:
#     repo: local
#     name: Ada Lovelace
#     install: [anfs/acme]         a multi's answer is a list
#   done: [identity]                the steps already done here, so not asked (a comment's worth)
#   left_out: [acme-client-secret]   secrets answered, never written: asked when applying

# Where --collect writes, and what it reads with no -o: CONFIG, the person's declaration
ONBOARD_ANSWERS_FILE="$ANFS_CONFIG_HOME/answers.yml"

# The answers of FILE, as "name<TAB>value" lines (a list's items one line each)
_ob_answers_read() {
  yq -N -r '(.answers // {}) | to_entries[] | .key as $k | .value |
      ((select(kind == "seq") | .[] | $k + "\t" + tostring), (select(kind == "scalar") | $k + "\t" + tostring))' "$1" 2>/dev/null ||
    anfs_fail 65 "$(anfs_display "$1") is not an answers file: no YAML map under answers:"
}

# --answers FILE: each answer an option, unless the line gave it; a name no question has is said
# and left out. Into CLI_OPT (or, for --collect, OB_PREV: what is offered as the default).
_ob_answers_load() {
  local file="$1" into="${2:-CLI_OPT}" key value
  local -A given=()
  [[ -f "$file" ]] || anfs_fail 66 "no answers file at $(anfs_display "$file") (anfs setup --collect writes one)"
  yq -e '.answers | kind == "map"' "$file" >/dev/null 2>&1 ||
    anfs_fail 65 "$(anfs_display "$file") is not an answers file: no map under answers:"
  for key in "${!CLI_OPT[@]}"; do given[$key]=1; done
  while IFS=$'\t' read -r key value; do
    [[ -n "$key" ]] || continue
    if [[ "${CLI_OPTSPEC[setup]:-}" != *"$_CLI_US--$key$_CLI_US"* ]]; then
      anfs_warn "$(anfs_display "$file"): '$key' is no question here; left out"
      continue
    fi
    [[ "$value" != true ]] || value=yes
    [[ "$value" != false ]] || value=no
    if [[ "$into" == OB_PREV ]]; then
      OB_PREV[$key]="${OB_PREV[$key]:+${OB_PREV[$key]}$'\n'}$value"
    elif [[ -z "${given[$key]:-}" ]]; then
      CLI_OPT[$key]="${CLI_OPT[$key]:+${CLI_OPT[$key]}$'\n'}$value"
    fi
  done < <(_ob_answers_read "$file")
  # secrets answered at collect and not written: -n says they are asked at apply
  while IFS= read -r key; do
    [[ -z "$key" ]] || OB_LEFT_OUT[$key]=1
  done < <(yq -r '.left_out[]? // ""' "$file" 2>/dev/null)
}

# The packages an installs: true question of <step> was answered with, their steps put in play
# for --collect (nothing is installed: OB_EXTRA_YMLS). True when one was added.
_ob_collect_picks() {
  local step="$1" i p yml added=1 line
  local -a names=()
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$step" && "${OQ_INSTALLS[$i]}" == true ]] || continue
    _ob_q_when "$i" || continue
    names=()
    while IFS= read -r p; do
      [[ -n "$p" && "$p" != none ]] || continue
      if [[ "$p" == all ]]; then
        while IFS= read -r line; do names+=("${line%%"$_OB_SEP"*}"); done < <(_ob_offers)
      else
        names+=("$p")
      fi
    done <<< "${CLI_OPT[${OQ_NAME[$i]}]:-}"
    for p in "${names[@]}"; do
      _ob_pkg_installed "$p" && continue
      yml=$(_ob_pkg_yml "$p")
      [[ -n "$yml" && " ${OB_EXTRA_YMLS[*]-} " != *" $yml "* ]] || continue
      OB_EXTRA_YMLS+=("$yml")
      added=0
    done
  done
  return $added
}

# Ask a step's questions for --collect: the answer given (the line), else asked (the default: the
# answers file's, else the question's), else -y's default. A power question takes its default
# unless it is `ask` (_ob_q_power). Who was asked, in OB_PERSON (the summary says those).
_ob_collect_step() {
  local step="$1" i name default
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$step" && "${OQ_COLLECT[$i]}" != false ]] || continue
    _ob_q_when "$i" || continue
    name="${OQ_NAME[$i]}"
    if ! _ob_q_power "$i" || [[ -n "${CLI_OPT[$name]:-}" ]]; then
      _ob_q_answer "$i"                      # given (or a power question's default): checked
    else
      default="${OB_PREV[$name]:-}"
      [[ -n "$default" ]] || default=$(_ob_q_default "$i")
      if ${CLI_OPT[yes]:-false}; then
        [[ -z "$default" ]] || CLI_OPT[$name]="$default"
      else
        [[ -z "${OB_PENDING_TOPIC:-}" ]] || _ob_topic_heading "$OB_PENDING_TOPIC"
        _ob_say_err ""
        _ob_q_ask "$i" "$default"
        [[ -z "$REPLY" ]] || CLI_OPT[$name]="$REPLY"
      fi
      OB_PERSON[$name]=1
    fi
    OB_SAID+=("$name")
    if [[ "${OQ_SECRET[$i]}" == true ]]; then
      [[ -z "${CLI_OPT[$name]:-}" ]] || OB_SECRETS+=("$name")
      continue
    fi
    [[ -z "${CLI_OPT[$name]:-}" ]] || _ob_set "opt.$name" "${CLI_OPT[$name]}"
    OB_ASKED+=("$name")
  done
}

_ob_say_err() { printf '%s\n' "$*" >&2; }

# Write the answers asked (OB_ASKED, in order) to <file>, replacing it (asked first at a terminal)
_ob_answers_write() {
  local file="$1" name tmp w
  local -A done_names=()
  if [[ -e "$file" ]] && ! ${CLI_OPT[yes]:-false}; then
    anfs_prompt confirm "Replace the answers saved in $(anfs_display "$file")?"$'\n'"You saved answers there before; no keeps them, and these are not saved." no
    [[ "$REPLY" == yes ]] || { echo "$CLI_TOOL: nothing written; your earlier answers are kept" >&2; exit 1; }
  fi
  mkdir -p "$(dirname "$file")"
  tmp=$(mktemp "$file.XXXXXX")
  chmod 600 "$tmp"
  {
    printf '# anfs setup answers (anfs setup --collect, %s, %s)\n' "$(date +%Y-%m-%d)" "$(hostname -s 2>/dev/null || echo host)"
    printf '# Apply them: anfs setup --answers %s (-y: unattended; -i: asked what is missing)\n' "$(anfs_display "$file")"
    printf 'answers: {}\n'
  } > "$tmp"
  for name in "${OB_ASKED[@]}"; do
    [[ -n "${CLI_OPT[$name]:-}" && -z "${done_names[$name]:-}" ]] || continue
    done_names[$name]=1
    if [[ "$(_ob_q_type "$name")" == multi ]]; then
      K="$name" yq -i '.answers[strenv(K)] = []' "$tmp"
      while IFS= read -r w; do
        [[ -z "$w" ]] || K="$name" V="$w" yq -i '.answers[strenv(K)] += [strenv(V)]' "$tmp"
      done <<< "${CLI_OPT[$name]}"
    else
      K="$name" V="${CLI_OPT[$name]}" yq -i '.answers[strenv(K)] = strenv(V)' "$tmp"
    fi
  done
  [[ ${#OB_DONE[@]} -eq 0 ]] || D="${OB_DONE[*]}" yq -i '.done = (strenv(D) | split(" "))' "$tmp"
  # A secret is never written: only that it was given, so applying asks for it again
  [[ ${#OB_SECRETS[@]} -eq 0 ]] || D="${OB_SECRETS[*]}" yq -i '.left_out = (strenv(D) | split(" ")) |
    .left_out head_comment = "Secrets answered but not written: given when applying (-i asks, or the option)"' "$tmp"
  mv -f "$tmp" "$file"
}

# True when step <name> has a question --collect asks
_ob_q_has() {
  local i
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" != "$1" || "${OQ_COLLECT[$i]}" == false ]] || return 0
  done
  return 1
}

# The type of the question named <name> (the first that has it)
_ob_q_type() {
  local i
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_NAME[$i]}" != "$1" ]] || { printf '%s\n' "${OQ_TYPE[$i]}"; return 0; }
  done
}

# Is step <name> done? Its detect, when its package is installed (anfs's own always); a step of a
# package that is not installed yet is not, nor one skipped (skip is an answer, to be written),
# nor one that does not apply yet (n/a: it waits on an earlier step, git's publish on your repo)
_ob_collect_done() {
  local name="$1" pkg="$2" state
  ! ${CLI_OPT[fresh]:-false} || return 1
  [[ -z "$pkg" ]] || _ob_pkg_installed "$pkg" || return 1
  _ob_step "$name" "$pkg" detect || return 1
  state=$(_ob_get _state)
  [[ "$state" != skip && "$state" != n/a ]]
}

# --collect: every step in play, its questions asked unless it is done. Written for a newcomer:
# what is about to happen first (nothing changes yet), the steps grouped by their topic under a
# heading with where they are ("About you (1 of 4)"), and the answers said back at the end. Ids,
# step names and packages only with -v. The profile and the extra packages are power questions:
# their defaults (anfs/onboard-full; none) unless --profile or --install name one, or `ask`.
_ob_collect() {
  local file="${CLI_OPT[output]:-$ONBOARD_ANSWERS_FILE}" seen=" " again=true i name pkg n topic shown=""
  local -a want=("$@") order=()
  local -A OB_PERSON=() OB_DONE_AT=() OB_LOOKED=()
  local OB_PENDING_TOPIC="" OB_TOPIC_LIST=""
  OB_ASKED=() OB_DONE=() OB_SECRETS=() OB_DONE_SAID=() OB_SAID=()
  _ob_cwanted() { [[ ${#want[@]} -eq 0 || " ${want[*]} " == *" $1 "* ]]; }

  # the profile first (when a source has one): its packages' steps are in play
  _ob_questions_load "$(_ob_own_yml)"
  if [[ -n "$(_ob_profiles)" ]] && _ob_cwanted profile; then
    _ob_collect_step profile
    _ob_set _state ""
  fi
  _ob_profile_extra
  # extra packages: only when --install names some (or ask); what is picked brings its steps
  if _ob_cwanted packages && [[ -n "${CLI_OPT[install]:-}" ]] && ! _ob_collect_done packages ""; then
    _ob_collect_step packages
    _ob_collect_picks packages || true
  fi
  _ob_discover
  _ob_collect_look
  _ob_collect_intro

  while $again; do
    again=false
    mapfile -t order < <(_ob_topic_order)
    for i in "${order[@]}"; do
      name="${OB_NAMES[$i]}" pkg="${OB_PKGS[$i]}"
      [[ "$seen" != *" $name "* ]] || continue
      seen+="$name "
      _ob_cwanted "$name" || continue
      topic="${OB_TOPICS[$i]:-$ONBOARD_TOPIC_OTHER}"
      if [[ -n "${OB_DONE_AT[$name]+set}" ]]; then
        _ob_topic_heading "$topic"
        n="${OB_DONE_AT[$name]}"
        _ob_line "  Already set up: ${OB_SUMMARIES[$i]:-$name}${n:+ ($n)}"
        OB_DONE+=("$name") OB_DONE_SAID+=("${OB_SUMMARIES[$i]:-$name}")
        continue
      fi
      if ! _ob_q_has "$name"; then
        ! anfs_verbose || _ob_line "  ($name${pkg:+, $pkg}: nothing to ask)"
        continue
      fi
      OB_PENDING_TOPIC="$topic"
      if anfs_verbose; then anfs_paint 1 dim "  ($name${pkg:+, $pkg})"; _ob_line "$REPLY"; fi
      _ob_collect_step "$name"
      OB_PENDING_TOPIC=""
      if _ob_collect_picks "$name"; then
        _ob_discover
        _ob_collect_look
        # a pick may bring a part of its own: counted from here on
        OB_TOPIC_LIST=$( { printf '%s\n' "$OB_TOPIC_LIST"; _ob_topics_seen; } | awk 'NF && !seen[$0]++')
        again=true
        break
      fi
    done
  done

  _ob_answers_write "$file"
  _ob_collect_summary "$file"
}

# Which steps in play are done already (each looked at once: its detect), into OB_DONE_AT: the
# step's name, its detail as the value. Before the intro, so the parts it counts are the ones seen.
_ob_collect_look() {
  local i name
  for i in "${!OB_NAMES[@]}"; do
    name="${OB_NAMES[$i]}"
    [[ -z "${OB_LOOKED[$name]:-}" ]] || continue
    OB_LOOKED[$name]=1
    _ob_q_has "$name" || continue
    ! _ob_collect_done "$name" "${OB_PKGS[$i]}" || OB_DONE_AT[$name]="$(_ob_get _detail)"
  done
}

# A topic's heading when none is given: a step that names no topic
ONBOARD_TOPIC_OTHER="Anything else"

# One line of what --collect says (stdout; -q leaves it out)
_ob_line() { anfs_info "$*"; }

# The steps' indices in the order --collect asks them: grouped by topic, the topics in the order
# their first step comes in (a package's steps first: anfs's own, your repo, do not lead), the
# steps of a topic in the walk's order
_ob_topic_order() {
  local i t own
  local -a topics=()
  for own in false true; do
    for i in "${!OB_NAMES[@]}"; do
      [[ -z "${OB_PKGS[$i]}" ]] && [[ $own == false ]] && continue
      [[ -n "${OB_PKGS[$i]}" ]] && [[ $own == true ]] && continue
      t="${OB_TOPICS[$i]:-$ONBOARD_TOPIC_OTHER}"
      [[ " ${topics[*]-} " == *" ${t// /_} "* ]] || topics+=("${t// /_}")
    done
  done
  for t in "${topics[@]}"; do
    for i in "${!OB_NAMES[@]}"; do
      [[ "${OB_TOPICS[$i]:-$ONBOARD_TOPIC_OTHER}" != "${t//_/ }" ]] || printf '%s\n' "$i"
    done
  done
}

# True when step <name> has a question --collect would put to a person: one not answered already
# (an option, the line's or the answers file's) and no power question (those take a default)
_ob_q_open() {
  local i
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$1" && "${OQ_COLLECT[$i]}" != false && "${OQ_POWER[$i]}" != true ]] || continue
    _ob_q_when "$i" || continue
    [[ -n "${CLI_OPT[${OQ_NAME[$i]}]:-}" ]] || return 0
  done
  return 1
}

# The topics a person will see, in order, one per line: those of the steps in play that have a
# question still to ask (a step with nothing to ask is no part of it), or are done already
_ob_topics_seen() {
  local i t list=""
  while IFS= read -r i; do
    [[ -n "$i" ]] || continue
    [[ "${OB_NAMES[$i]}" != profile && "${OB_NAMES[$i]}" != packages ]] || continue
    _ob_q_has "${OB_NAMES[$i]}" || continue
    _ob_q_open "${OB_NAMES[$i]}" || [[ -n "${OB_DONE_AT[${OB_NAMES[$i]}]+set}" ]] || continue
    t="${OB_TOPICS[$i]:-$ONBOARD_TOPIC_OTHER}"
    [[ "$list" == *$'\n'"$t"$'\n'* ]] || list+=$'\n'"$t"$'\n'
  done < <(_ob_topic_order)
  printf '%s' "$list" | awk 'NF'
}

# A topic's heading, once: "About you (1 of 4)", bold on a terminal (the caller's `shown`)
_ob_topic_heading() {
  local topic="$1" k=0 total=0 t
  # -y asks nothing: the answers are said once, at the end
  ! ${CLI_OPT[yes]:-false} || return 0
  [[ "$shown" != "$topic" ]] || return 0
  shown="$topic"
  while IFS= read -r t; do
    total=$((total + 1))
    [[ "$t" != "$topic" ]] || k=$total
  done <<< "$OB_TOPIC_LIST"
  anfs_paint 1 head "$topic"
  _ob_line ""
  if (( k > 0 )); then _ob_line "$REPLY ($k of $total)"; else _ob_line "$REPLY"; fi
}

# What is about to happen, before the first question
_ob_collect_intro() {
  local -a topics=()
  local t list=""
  OB_TOPIC_LIST=$(_ob_topics_seen)
  [[ -z "$OB_TOPIC_LIST" ]] || mapfile -t topics <<< "$OB_TOPIC_LIST"
  for t in "${topics[@]}"; do list+="${list:+, }$t"; done
  anfs_paint 1 head "Let's set up this computer for you."
  _ob_line "$REPLY"
  _ob_line "$(_ob_profile_said)"
  _ob_line ""
  if [[ ${#topics[@]} -gt 0 ]]; then
    _ob_line "There are a few questions, in ${#topics[@]} part$( (( ${#topics[@]} == 1 )) || echo s): $list."
  fi
  _ob_line "Nothing on this computer changes now: your answers are saved to a file,"
  _ob_line "and you choose when to use them."
  ${CLI_OPT[yes]:-false} || _ob_line "Press Enter to take the suggested answer; Ctrl-C stops at any time."
}

# The answers said back, as a person gave them (a choice's label, not its value), where they
# were saved, and what comes next
_ob_collect_summary() {
  local file="$1" name i n=0 shown_any=false v out w
  local -A said=()
  for name in "${OB_ASKED[@]}"; do [[ -z "${CLI_OPT[$name]:-}" ]] || n=$((n + 1)); done
  _ob_line ""
  anfs_paint 1 head "Your answers"
  _ob_line "$REPLY"
  for name in "${OB_SAID[@]}"; do
    [[ -z "${said[$name]:-}" ]] || continue
    said[$name]=1
    for i in "${!OQ_NAME[@]}"; do
      [[ "${OQ_NAME[$i]}" == "$name" ]] && break
    done
    [[ "${OQ_NAME[$i]:-}" == "$name" ]] || continue
    # a power question that took its default was not asked: the intro said the profile
    [[ "${OQ_POWER[$i]}" != true || -n "${OB_PERSON[$name]:-}" ]] || continue
    if [[ "${OQ_SECRET[$i]}" == true ]]; then
      [[ -n "${CLI_OPT[$name]:-}" ]] || continue
      out="(hidden, and not saved: you are asked for it again when you set things up)"
    else
      v="${CLI_OPT[$name]:-}"
      out="(no answer yet: you are asked when you set things up)"
      [[ -z "$v" ]] || out=""
      while IFS= read -r w; do
        [[ -z "$w" ]] || out+="${out:+, }$(_ob_q_shown "$i" "$w")"
      done <<< "$v"
    fi
    _ob_line "  ${OQ_PROMPT[$i]:-$name} $out"
    shown_any=true
  done
  $shown_any || _ob_line "  (nothing was asked)"
  if [[ ${#OB_DONE_SAID[@]} -gt 0 ]]; then
    v=""
    for w in "${OB_DONE_SAID[@]}"; do v+="${v:+; }$w"; done
    _ob_line "  Already set up, so not asked: $v"
  fi
  _ob_line ""
  _ob_line "Saved $n answer$( (( n == 1 )) || echo s) to $(anfs_display "$file") (only you can read it)."
  _ob_line "Nothing on this computer was changed."
  _ob_line "When you are ready to set things up with these answers:"
  anfs_next "anfs setup --answers $(anfs_display "$file")"
}

# --- a dry run: what applying would do ----------------------------------------------------------
#
# `anfs setup --answers FILE -n` (or the answers as options) says what the walk would do with
# them, step by step and package by package, and acts on nothing: no step runs but its detect
# (side-effect free by contract, and only for what is installed), nothing is installed (not even
# through ppm's own -n: `ppm install -n <package>` is that preview), nothing is asked. A step's
# answers are shown (a secret only as given); one the file left out (left_out:), or that nothing
# answers, is "asked at apply" (-y: its default). Each install is shown with the claims it would
# make (by:, lib/ppm/by.sh): `stack:<profile>` for a profile's packages, `manual` for a pick
# (--by manual), `dep:<layer>` for what those depend on; what an earlier step would have
# installed by then is said so.

# A line of the plan: text as written; under --json an {"info":...} line (log.sh's JSON Lines,
# units/cli/09: anfs_info), a blank line left out. Text not through anfs_info: the plan is -n's
# output, so -q keeps it.
_ob_say() {
  if anfs_json_lines; then [[ -z "$*" ]] || anfs_info "$*"; return 0; fi
  printf '%s\n' "$*"
}

# A step's outcome under --json: {"item":<step>,"status":<would run|done|skipped>,"detail":...}, so
# the summary counts them; the text says it in the plan's own lines
_ob_dry_item() {
  anfs_json_lines || return 0
  anfs_item "$@"
}

# A multi's answer (one per line) as one line
_ob_join() { local v="${1//$'\n'/, }"; printf '%s\n' "${v%, }"; }

# The layers installing <spec>... would install or claim, dependencies first, each with who would
# ask for it: <claim> for what was named, dep:<layer> for what a layer depends on
_ob_dry_claims() {
  local claim="$1" q file d by root name i
  shift
  local -a order=() files=()
  local -A deps_of=()
  while IFS=$'\t' read -r q file; do
    [[ -z "$q" ]] || { order+=("$q"); files+=("$file"); }
  done < <(_ob_resolve "$@")
  if [[ ${#order[@]} -eq 0 ]]; then
    _ob_say "     $* : not found in your sources (the install would fail)"
    return 0
  fi
  for i in "${!order[@]}"; do
    deps_of[${order[$i]}]=" $(_ob_deps "${files[$i]%/package.yml}" | tr '\n' ' ')"
  done
  for q in "${order[@]}"; do
    name="${q#*/}" by=""
    for root in "$@"; do
      if [[ "$root" == "$q" || "$root" == "$name" ]]; then by="$claim"; break; fi
    done
    for d in "${order[@]}"; do
      [[ "$d" != "$q" ]] || continue
      [[ "${deps_of[$d]}" == *" $q "* || "${deps_of[$d]}" == *" $name "* ]] || continue
      by+="${by:+, }dep:$d"
    done
    if ppm_installed "$q"; then
      _ob_say "     $q  by: $by (installed already: the claim is added)"
    elif [[ -n "${OB_DRY_WILL[$q]:-}" ]]; then
      _ob_say "     $q  by: $by (installed by then: the claim is added)"
    else
      OB_DRY_WILL[$q]=1
      _ob_say "     $q  by: $by"
    fi
  done
}

# Step <name>'s answers, said. One not given takes -y's default (into CLI_OPT, so `when:` and the
# picks follow as when applying); a given one is checked as applying checks it (64).
_ob_dry_answers() {
  local step="$1" i name default
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$step" ]] || continue
    name="${OQ_NAME[$i]}"
    if [[ "${OQ_COLLECT[$i]}" == false ]]; then
      if [[ -n "${CLI_OPT[$name]:-}" ]]; then _ob_say "   $name: $(_ob_join "${CLI_OPT[$name]}")"
      else _ob_say "   $name: the step asks for it itself, when it needs it"
      fi
      continue
    fi
    _ob_q_when "$i" || continue
    # a power question is never asked when applying: its default, or nothing
    if [[ "${OQ_POWER[$i]}" == true ]]; then
      _ob_q_power "$i" || true
      if [[ -z "${CLI_OPT[$name]:-}" ]]; then
        _ob_say "   $name: none (not asked: --$name names some)"
        continue
      fi
    fi
    if [[ -n "${CLI_OPT[$name]:-}" ]]; then
      _ob_q_answer "$i"
      if [[ "${OQ_SECRET[$i]}" == true ]]; then _ob_say "   $name: given (a secret: not shown)"
      else _ob_say "   $name: $(_ob_join "${CLI_OPT[$name]}")"
      fi
    elif [[ -n "${OB_LEFT_OUT[$name]:-}" ]]; then
      _ob_say "   $name: asked at apply (left out of the answers file)"
    else
      default=$(_ob_q_default "$i")
      if ${CLI_OPT[yes]:-false} && [[ -n "$default" ]]; then
        CLI_OPT[$name]="$default"
        _ob_say "   $name: $(_ob_join "$default") (-y: the default)"
      else
        _ob_say "   $name: asked at apply${default:+ (default: $(_ob_join "$default"))}"
      fi
    fi
  done
}

# The packages step <name>'s installs: true questions name that are not installed, one per line
_ob_dry_picks() {
  local step="$1" i p line
  for i in "${!OQ_NAME[@]}"; do
    [[ "${OQ_STEP[$i]}" == "$step" && "${OQ_INSTALLS[$i]}" == true ]] || continue
    _ob_q_when "$i" || continue
    while IFS= read -r p; do
      [[ -n "$p" && "$p" != none ]] || continue
      if [[ "$step" == packages ]]; then
        # the packages step takes only what is on offer: all, a repo/pkg or a bare name
        while IFS= read -r line; do
          line="${line%%"$_OB_SEP"*}"
          [[ "$p" == all || "$p" == "$line" || "$p" == "${line##*/}" ]] && printf '%s\n' "$line"
        done < <(_ob_offers)
      else
        _ob_pkg_installed "$p" || printf '%s\n' "$p"
      fi
    done <<< "${CLI_OPT[${OQ_NAME[$i]}]:-}"
  done | awk '!seen[$0]++'
}

# One step, said: looked at (when its package is installed), its answers, then what applying does
_ob_dry_step() {
  local name="$1" pkg="$2" summary="$3" rc=0 state detail mode url rel
  local -a picks=()
  if [[ "$pkg" != "${OB_DRY_PKG-none}" ]]; then
    OB_DRY_PKG="$pkg"
    _ob_say ""
    if [[ -z "$pkg" ]]; then _ob_say "anfs's own steps"
    elif ppm_installed "$pkg"; then _ob_say "$pkg (installed)"
    else _ob_say "$pkg (not installed: installed first, then its steps run)"
    fi
  fi
  _ob_say "== $name${summary:+: $summary}"
  OB_DRY_STEPS=$((OB_DRY_STEPS + 1))
  if [[ -z "$pkg" ]] || ppm_installed "$pkg"; then
    _ob_step "$name" "$pkg" detect || rc=$?
    state=$(_ob_get _state) detail=$(_ob_get _detail)
    if [[ "$state" == skip ]]; then
      _ob_say "   skipped${detail:+: $detail}"
      _ob_dry_item "$name" skipped ${detail:+"$detail"}
      return 0
    fi
    if [[ $rc -eq 0 ]]; then
      _ob_say "   done${detail:+: $detail}; nothing to do"
      _ob_dry_item "$name" done ${detail:+"$detail"}
      OB_DRY_DONE=$((OB_DRY_DONE + 1))
      return 0
    fi
    [[ -z "$detail" ]] || _ob_say "   now: $detail"
  fi
  _ob_dry_answers "$name"
  _ob_dry_item "$name" "would run" ${pkg:+"$pkg"}

  case "$name:$pkg" in
    profile:)
      mode="${CLI_OPT[profile]:-}"
      if [[ -z "$mode" || "$mode" == none ]]; then
        _ob_say "   would install no profile: the steps of what is installed"
        return 0
      fi
      _ob_stack_id "$(_ob_profile_yml)"; rel="$REPLY"
      mapfile -t picks < <(yq -r '.packages[]? | ((select(kind == "scalar")) // (keys | .[0]))' "$(_ob_profile_yml)" 2>/dev/null)
      _ob_say "   would install the stack $rel (stm install -y $rel), claiming:"
      [[ ${#picks[@]} -eq 0 ]] || _ob_dry_claims "stack:$rel" "${picks[@]}"
      ;;
    packages:)
      mapfile -t picks < <(_ob_dry_picks packages)
      if [[ ${#picks[@]} -eq 0 ]]; then
        _ob_say "   would install nothing (none picked)"
      else
        _ob_say "   would install: ppm install --by manual ${picks[*]}, claiming:"
        _ob_dry_claims manual "${picks[@]}"
      fi
      ;;
    repo:)
      mode="${CLI_OPT[repo]:-}"
      case "$mode" in
        "") _ob_say "   would ask which (local, new, url, skip)" ;;
        skip) _ob_say "   would leave it: none for now" ;;
        local|new)
          _ob_repo_name
          local label="$REPLY"
          gitsrc_dir_reply "$label"
          _ob_say "   would start your repo at $(anfs_display "$REPLY") (git init, with an organization.yml; the organisation $label, priority 1 in this machine's list)"
          [[ "$mode" != new ]] || _ob_say "   and leave putting it on GitHub to the step that publishes it (anfs/git's publish)"
          ;;
        *)
          url="$mode"
          [[ "$mode" != url ]] || url="${CLI_OPT[repo-url]:-}"
          if [[ -z "$url" ]]; then
            _ob_say "   would clone your repo: its URL asked at apply"
          else
            _ob_say "   would clone $url, list it first (priority 1) as its organisation (its GitHub owner), and install its layer of core's package if it has one: ppm install --by manual -f <org>/core"
          fi
          ;;
      esac
      ;;
    *)
      mapfile -t picks < <(_ob_dry_picks "$name")
      if [[ ${#picks[@]} -gt 0 ]]; then
        _ob_say "   would install: ppm install --by manual ${picks[*]}, claiming:"
        _ob_dry_claims manual "${picks[@]}"
      fi
      _ob_say "   would run the step (ppm __onboard $pkg onboard_${name//-/_})"
      ;;
  esac
}

# The dry run: the walk's order (profile, packages, then the steps in play), each step said
_ob_dry() {
  local -a want=("$@")
  local seen=" " again=true i name src
  OB_DRY_STEPS=0 OB_DRY_DONE=0
  unset OB_DRY_PKG
  # what an earlier step of this dry run would have installed
  declare -gA OB_DRY_WILL=()
  _ob_dwanted() { [[ ${#want[@]} -eq 0 || " ${want[*]} " == *" $1 "* ]]; }

  src="the answers given"
  [[ -z "${CLI_OPT[answers]:-}" ]] || src=$(anfs_display "${CLI_OPT[answers]}")
  _ob_say "anfs setup -n: what applying $src would do. Nothing is done: no step runs, nothing is installed or asked (a preview of one install: ppm install -n <package>)."

  _ob_questions_load "$(_ob_own_yml)"
  [[ -z "${CLI_OPT[profile]:-}" ]] || _ob_profile_yml >/dev/null
  if [[ -n "$(_ob_profiles)" ]] && _ob_dwanted profile; then
    _ob_dry_step profile "" "which packages, and so which steps, are in play"
  fi
  _ob_profile_extra
  if _ob_dwanted packages || [[ -n "${CLI_OPT[install]:-}" ]]; then
    _ob_dry_step packages "" "what your sources offer to install"
    _ob_collect_picks packages || true
  fi
  _ob_discover
  for name in "$@"; do
    [[ " profile packages ${OB_NAMES[*]} " == *" $name "* ]] ||
      cli_usage_err "'$name' is not a step (packages ${OB_NAMES[*]})"
  done
  while $again; do
    again=false
    for i in "${!OB_NAMES[@]}"; do
      name="${OB_NAMES[$i]}"
      [[ "$seen" != *" $name "* ]] || continue
      seen+="$name "
      _ob_dwanted "$name" || continue
      _ob_dry_step "$name" "${OB_PKGS[$i]}" "${OB_SUMMARIES[$i]}"
      # a pick's steps join, as applying installs it and looks again
      if _ob_collect_picks "$name"; then
        _ob_discover
        again=true
        break
      fi
    done
  done
  _ob_say ""
  anfs_summary "dry run: $OB_DRY_STEPS steps, $OB_DRY_DONE done already; nothing done"
  if [[ -n "${CLI_OPT[answers]:-}" ]]; then
    if ${CLI_OPT[yes]:-false}; then anfs_next "anfs setup --answers $(anfs_display "${CLI_OPT[answers]}") -y"
    else anfs_next "anfs setup --answers $(anfs_display "${CLI_OPT[answers]}")"
    fi
  fi
}

complete_step() {
  _ob_discover 2>/dev/null || true
  printf '%s\n' packages "${OB_NAMES[@]}"
}

anfs_onboard() {
  local check=${CLI_OPT[check]:-false} name pkg state said rows="" rc=0 i
  local -a want=("$@")

  command -v yq >/dev/null 2>&1 || anfs_die "setup's steps need yq, which install.sh installs (is Homebrew on your PATH?)"
  local -A OB_PREV=() OB_LEFT_OUT=()
  local collect=${CLI_OPT[collect]:-false} dry=${CLI_OPT[dry-run]:-false}
  if $dry; then
    ! $collect || cli_usage_err "-n is applying's dry run; --collect acts on nothing already"
    ! $check || cli_usage_err "-n and --check: --check only looks; -n says what applying would do"
  fi
  if $collect; then
    ! $check || cli_usage_err "--collect and --check: one asks, the other only looks"
    ${CLI_OPT[yes]:-false} || _cli_terminal || {
      echo "$CLI_TOOL: --collect asks every question: it needs a terminal (or -y, for the defaults)" >&2
      exit "$CLI_EX_TERMINAL"
    }
    [[ -z "${CLI_OPT[answers]:-}" ]] || _ob_answers_load "${CLI_OPT[answers]}" OB_PREV
  else
    [[ -z "${CLI_OPT[output]:-}" ]] || cli_usage_err "-o is where --collect writes"
    ! ${CLI_OPT[fresh]:-false} || cli_usage_err "--fresh is --collect's"
    [[ -z "${CLI_OPT[answers]:-}" ]] || _ob_answers_load "${CLI_OPT[answers]}"
  fi
  _ob_facts_start
  if $collect; then
    _ob_collect "$@"
    return
  fi
  if $dry; then
    # an action, not the list the command declares (that is the state, without -n)
    anfs_json_action
    _ob_dry "$@"
    return
  fi
  _ob_wanted() { [[ ${#want[@]} -eq 0 || " ${want[*]} " == *" $1 "* ]]; }

  # First, and whenever --install names something: what is installed here may bring steps of
  # its own, which this same walk then takes (and which may be the very steps that were named)
  _ob_questions_load "$(_ob_own_yml)"
  local profiles=false
  [[ -z "$(_ob_profiles)" ]] || profiles=true
  [[ -z "${CLI_OPT[profile]:-}" ]] || _ob_profile_yml >/dev/null
  if ! $check && $profiles && _ob_wanted profile; then
    anfs_info "== profile"
    _ob_apply profile "" || true
    anfs_info "   $(_ob_get _detail)"
  fi
  _ob_profile_extra
  if ! $check && { _ob_wanted packages || [[ -n "${CLI_OPT[install]:-}" ]]; }; then
    anfs_info "== packages"
    _ob_apply packages "" || true
    anfs_info "   $(_ob_get _detail)"
  fi
  _ob_discover
  for name in "$@"; do
    [[ " packages ${OB_NAMES[*]} " == *" $name "* ]] || { $profiles && [[ "$name" == profile ]]; } ||
      cli_usage_err "'$name' is not a step (packages ${OB_NAMES[*]})"
  done

  if ! $check; then
    # Every step is looked at, in order, because a later one needs what an earlier one found
    # (GitHub your key, the repo your name); only the named ones may change anything. A step
    # whose answer installed a package (installs: true) brings that package's steps: the walk
    # looks again and goes on with those it has not seen.
    local seen=" " again=true
    while $again; do
      again=false
      for i in "${!OB_NAMES[@]}"; do
        name="${OB_NAMES[$i]}"
        [[ "$seen" != *" $name "* ]] || continue
        seen+="$name "
        OB_INSTALLED=false
        if _ob_wanted "$name"; then
          anfs_info "== $name${OB_SUMMARIES[$i]:+: ${OB_SUMMARIES[$i]}}"
          _ob_apply "$name" "${OB_PKGS[$i]}" || true
          anfs_info "   $(_ob_get _detail)"
        else
          _ob_step "$name" "${OB_PKGS[$i]}" detect || true
        fi
        if $OB_INSTALLED; then
          _ob_discover
          again=true
          break
        fi
      done
    done
    anfs_info ""
  fi

  for i in -3 -2 -1 "${!OB_NAMES[@]}"; do
    case "$i" in
      -3) $profiles || continue; name=profile pkg="" ;;
      -2) name=shell pkg="" ;;
      -1) name=packages pkg="" ;;
      *) name="${OB_NAMES[$i]}" pkg="${OB_PKGS[$i]}" ;;
    esac
    if _ob_step "$name" "$pkg" detect; then state=ok; else state=todo; fi
    said=$(_ob_get _state)
    [[ -z "$said" ]] || state="$said"
    [[ "$state" != todo ]] || rc=1
    rows+="$(anfs_row "$name" "$pkg" "$state" "$(_ob_get _detail)")"$'\n'
  done
  printf '%s' "$rows" | anfs_table

  if ! $check && ! anfs_json_on; then
    anfs_info ""
    anfs_info "Open a new shell for what was installed to be on your PATH."
    for i in "${!OB_NEXTS[@]}"; do anfs_next "${OB_NEXTS[$i]}"; done
  fi
  return $rc
}
