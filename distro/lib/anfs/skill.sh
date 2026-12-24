#!/usr/bin/env bash
# anfs: agent skills through the third-party skills CLI (`skills`, Homebrew's formula), for psm and wsm.
#
# The engine psm was built on, with a scope: -g (the global one: ~/.agents/skills and each agent's
# home) or a directory (a project: <dir>/.agents/skills, <dir>/<agent dir>/skills, and
# <dir>/skills-lock.json). psm uses -g, wsm a space's directory. What the CLI does in each scope is
# in packages/psm/AGENTS.md ("What the skills CLI actually does").
#
#   anfs_skill_cli        <scope> <args...>     the skills CLI, stdin closed; -g put before the
#                                               first option, or run in <dir>
#   anfs_skill_require                          the skills CLI on PATH (resolved once, into
#                                               ANFS_SKILL_BIN), or 1 with the install command
#   anfs_skill_agents                           the agent ids of the installed ppm packages
#                                               (meta.agent's keys), csv (_reply: into REPLY)
#   anfs_skill_package_agents <repo/pkg>        one package's ids, one per line
#   anfs_skill_display    <id>                  the CLI's display name for an id (meta.agent's
#                                               value), or 1 (_reply: into REPLY, no subshell)
#   anfs_skill_id         <display name>        the id for a display name, or 1 (_reply)
#   anfs_skill_universal  <id>                  its package's meta.skills.project is the shared
#                                               .agents/skills: it reads the CLI's copy itself
#   anfs_skill_dir_skills <dir>                 the <name>/SKILL.md directly under <dir>, names
#   anfs_skill_load       <scope>               what is installed there: ANFS_SKILL_INSTALLED rows
#                                               <name>|<agent display names csv>|<source>|<path>
#   anfs_skill_has        <name> <agents csv>   installed for every one of them (after load)
#   anfs_skill_status     <name> <agents csv>   ok, partial, missing (after load; _reply: into
#                                               REPLY, no subshell)
#   anfs_skill_sync_rows  <scope> <force_local> <detected>   install the rows on stdin,
#                                               <label>|<repo>|<skills csv>|<agents csv>; the counts
#                                               in ANFS_SKILL_SYNCED/_CURRENT/_FAILED/_WAITING
#   anfs_skill_remove     <scope> <name>...     remove for every agent it is installed on, never
#                                               unscoped; then the shared .agents/skills/<name>
#                                               copy and its lock entry (ANFS_SKILL_REMOVED: names)
#   anfs_skill_unlink     <scope> <agent> <name>...   remove for one agent
#   anfs_skill_remove_for <scope> <agents csv> <name>...  remove for those agents only. In a project
#                                               scope a remove without -a sweeps every agent's
#                                               directory, skills/<name> and data/skills/<name>
#                                               among them, and globally ~/agent/skills/<name>
#                                               (packages/psm/AGENTS.md)
#
#
# Addresses and live links (plan resources/03-skills), shared by psm (the user scope) and wsm (a
# space's directory), over resource.sh (the resource standard's type-free parts: addresses,
# links from sources, the install record), sourced here. Every caller has sourced sources.sh and
# resolve.sh; link.sh is sourced here when it is not yet.
#
#   anfs_skill_parse      <address>             what an address names, into ANFS_SKILL_HOW (link |
#                                               npx), _NAME (a name, or * for a whole npx repo),
#                                               _ADDR (the canonical address), _SRC and _DIR (link:
#                                               the source and its skill's directory), _REPO (npx),
#                                               _SHADOWED (lower sources with that skill); 1 with
#                                               ANFS_SKILL_ERR when it names nothing
#   anfs_skill_source_skills [org...]           every source's skill, "<org>|<name>|<dir>" in
#                                               priority order (a name a higher source has too is
#                                               listed again: shadowed)
#   anfs_skill_folders    <user|project>        the skills folders the installed harnesses declare
#                                               (package.yml meta.skills.<scope>), one per line
#   anfs_skill_agent_folders <id> <scope>       the folders the package(s) declaring agent <id> name,
#                                               installed or not (for a harness being removed)
#   anfs_skill_prefetch   <dir>...              the CLI's list of each project, side by side, for
#                                               the next anfs_skill_load of each (once)
#   anfs_skill_prefetch_start <dir>...          the same, not waited for: the next load waits
#   anfs_skill_places     <base> <scope>        ANFS_SKILL_PLACES: <base>/.agents/skills, then each
#                                               harness folder that is another directory
#   anfs_skill_link       <base> <scope> <name> <dir>   a link to <dir> at <place>/<name> in every
#                                               place, relative; a dangling link there is replaced.
#                                               ANFS_SKILL_MADE (links made), ANFS_SKILL_BLOCKED
#                                               ("<link>\t<state>"); 1 when something is in the way
#   anfs_skill_link_state <base> <scope> <name> <dir>   ok, partial (a harness folder lacks it),
#                                               missing, replaced (something else at the shared
#                                               place), missing src (_reply: into REPLY)
#   anfs_skill_unlink_dir <base> <scope> <name> [dir]   remove the links at <place>/<name> into a
#                                               source's skills/ (into <dir>, when given), live or
#                                               dangling; anything else stays (also in
#                                               ANFS_SKILL_EXTRA_PLACES). ANFS_SKILL_GONE: removed
#
# Functions only, the bash floor. Messages go through log.sh (the caller's name). The CLI is the
# `skills` program psm's and wsm's package.yml declare (brew: [skills], Homebrew's formula, which
# brings node): its version is the formula's, moved only by an upgrade (ppm upgrade), never asked
# of the npm registry per call. Never npx (anfs-etut4).

# The CLI. </dev/null: it reads stdin, which would otherwise swallow the rows of a loop feeding it.
# With -g the flag goes before the first option: skill names come before -a, which is variadic.
anfs_skill_cli() {
  local scope="$1" i
  shift
  local -a args=("$@")
  anfs_skill_require || return 1
  if [[ "$scope" == -g ]]; then
    for (( i = 0; i < ${#args[@]}; i++ )); do [[ "${args[i]}" != -* ]] || break; done
    args=("${args[@]:0:i}" -g ${args[@]+"${args[@]:i}"})
    "$ANFS_SKILL_BIN" "${args[@]}" </dev/null
  else
    # A project scope is an existing absolute directory: `cd ""` would leave the CLI in the cwd
    if [[ "$scope" != /?* || ! -d "$scope" ]]; then
      anfs_warn "not a directory to install skills in: '$scope'"
      return 1
    fi
    ( cd -- "$scope" && exec "$ANFS_SKILL_BIN" ${args[@]+"${args[@]}"} </dev/null )
  fi
}

# The command line anfs_skill_cli would run, into REPLY (`skills add o/r -g -y ...`), for a plan
anfs_skill_cli_line() {
  local scope="$1" i
  shift
  local -a args=("$@")
  if [[ "$scope" == -g ]]; then
    for (( i = 0; i < ${#args[@]}; i++ )); do [[ "${args[i]}" != -* ]] || break; done
    args=("${args[@]:0:i}" -g ${args[@]+"${args[@]:i}"})
  fi
  REPLY="skills ${args[*]}"
}

# The skills CLI's path, into ANFS_SKILL_BIN, once per process (not exported: a child resolves its
# own). Homebrew's bin is on every PATH anfs runs with (a service's too: paths.sh,
# anfs_service_path). Missing: 1, with the command that installs it (the calling tool's package
# declares it).
ANFS_SKILL_BIN=""
anfs_skill_require() {
  [[ -z "$ANFS_SKILL_BIN" ]] || return 0
  ANFS_SKILL_BIN=$(type -P skills) && [[ -n "$ANFS_SKILL_BIN" ]] && return 0
  ANFS_SKILL_BIN=""
  local pkg=psm
  [[ "${CLI_TOOL:-}" != wsm ]] || pkg=wsm
  anfs_warn "the skills CLI is not installed: ppm install $pkg (Homebrew's skills)"
  return 1
}

# The package.yml of ppm package <org>/<pkg>, into REPLY: in whichever of the organisation's
# sources holds it (resolve.sh, in a subshell: the caller's anfs_sources stays); empty for none
_anfs_skill_package_meta() {
  # (the caller's kind settings, wsm's space.yml and nesting, are not packages')
  REPLY=$(ANFS_RESOLVE_MARKER="" ANFS_NAME_NEST=false; anfs_sources packages && anfs_dir "$1" 2>/dev/null) || REPLY=""
  [[ -z "$REPLY" ]] || REPLY="$REPLY/package.yml"
}

# A harness's package names its agents for the skills CLI under meta.agent: a map, each id (what
# `add -a` takes) to its display name (what `list --json` says): `agent: {<id>: <display name>}`.
# One id or a list of them is ids with no display name: their skills are always re-added
# (anfs_skill_display). The ids of meta.agent, as one array (yq):
_ANFS_SKILL_IDS='[[.meta.agent] | flatten | .[] | select(. != null) | ((select(tag == "!!map") | keys | .[]), select(tag != "!!map"))]'
# and the agents table's rows from $a (a meta.agent) and $p (its meta.skills.project):
# <true when $p is the shared .agents/skills> TAB <id> TAB <display name or empty> (the empty
# field last: read collapses a tab next to an empty one)
_ANFS_SKILL_ROWS='([$p] | flatten | map(select(. != null) | sub("^\./"; "") | sub("/+$"; "")) | any_c(. == ".agents/skills")) as $u | [$a] | flatten | .[] | select(. != null) | ((select(tag == "!!map") | to_entries | .[] | [$u, .key, (.value // "")]), (select(tag != "!!map") | [$u, ., ""])) | @tsv'

# Skills-CLI agent ids a ppm package declares under meta.agent, one per line; nothing when the
# package or its package.yml is gone
anfs_skill_package_agents() {
  local meta
  _anfs_skill_package_meta "$1"; meta="$REPLY"
  [[ -n "$meta" && -f "$meta" ]] || return 0
  yq -r "$_ANFS_SKILL_IDS | .[]" "$meta" 2>/dev/null || true
}

# What is installed, ppm's to say (lib/ppm/installed.sh: its records are its own)
_anfs_skill_ppm() { declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh"; }

# meta.<key> of every installed ppm package that declares it (ppm_installed_meta: the package its
# organisation's highest-priority source has, those that are gone left out), as one JSON array in
# the records' order
_anfs_skill_meta_values() {
  local q v out=""
  _anfs_skill_ppm
  while IFS=$'\t' read -r q v; do
    [[ -z "$v" ]] || out+="${out:+,}$v"
  done < <(ppm_installed_meta "$1" 2>/dev/null)
  printf '[%s]' "$out"
}

# yq <expr> over <files> in one run; when one of them does not parse (the whole run fails), each
# file on its own, so a broken one gives nothing, as before, and the rest still count
# Usage: _anfs_skill_yq_each <expr> <file>...
_anfs_skill_yq_each() {
  local expr="$1" f out
  shift
  (( $# )) || return 0
  if out=$(yq -r "$expr" "$@" 2>/dev/null); then
    [[ -z "$out" ]] || printf '%s\n' "$out"
    return 0
  fi
  for f in "$@"; do yq -r "$expr" "$f" 2>/dev/null || true; done
}

# The agents table, from the installed packages' meta.agent and meta.skills.project
# (ppm_installed_meta: each its organisation's highest-priority source's): the ids, sorted, in
# _ANFS_SKILL_AGENT_IDS (csv); each id's display name in _ANFS_SKILL_DISPLAY and back in
# _ANFS_SKILL_ID_OF (the first package's, in the records' order); the agents that read the shared
# copy in _ANFS_SKILL_SHARED. Built once per process for each set of installed packages (their
# trackers' names, no fork to compare): a status for each skill of a list then reads arrays only.
# anfs_skill_load builds it, so a caller that forks for each skill after a load has it.
declare -gA _ANFS_SKILL_DISPLAY=() _ANFS_SKILL_ID_OF=() _ANFS_SKILL_SHARED=()
_ANFS_SKILL_TABLE_KEY="-" _ANFS_SKILL_AGENT_IDS="" _ANFS_SKILL_SCANNED=false
_anfs_skill_table() {
  local REPLY key q v json="" id d u ids="" fd
  local -a agents=()
  local -A proj=()
  _anfs_skill_ppm
  ppm_installed_names; key="$REPLY"
  [[ "$key" != "$_ANFS_SKILL_TABLE_KEY" ]] || return 0
  _ANFS_SKILL_DISPLAY=() _ANFS_SKILL_ID_OF=() _ANFS_SKILL_SHARED=()
  _ANFS_SKILL_TABLE_KEY="$key" _ANFS_SKILL_AGENT_IDS="" _ANFS_SKILL_SCANNED=false
  [[ -n "$key" ]] || return 0
  # the two reads side by side (each looks every installed package up in its sources)
  exec {fd}< <(ppm_installed_meta skills.project 2>/dev/null)
  mapfile -t agents < <(ppm_installed_meta agent 2>/dev/null)
  while IFS=$'\t' read -r -u "$fd" q v; do
    [[ -z "$q" || -z "$v" ]] || proj[$q]="$v"
  done
  exec {fd}<&-
  for q in ${agents[@]+"${agents[@]}"}; do
    v="${q#*$'\t'}" q="${q%%$'\t'*}"
    [[ -n "$q" && -n "$v" ]] || continue
    json+="${json:+,}{\"a\":$v,\"p\":${proj[$q]:-null}}"
  done
  [[ -n "$json" ]] || return 0
  while IFS=$'\t' read -r u id d; do
    [[ -n "$id" ]] || continue
    _anfs_skill_table_add "$id" "$d" "$u"
    ids+="$id"$'\n'
  done < <(yq -p json -o yaml -r ".[] | .a as \$a | .p as \$p | $_ANFS_SKILL_ROWS" <<< "[$json]" 2>/dev/null)
  _ANFS_SKILL_AGENT_IDS=$(sort -u <<< "$ids" | sed '/^$/d' | paste -sd, -)
}

# A row into the table: a name already there stays the first package's; shared when any says so
_anfs_skill_table_add() {
  [[ -z "$2" || -n "${_ANFS_SKILL_DISPLAY[$1]:-}" ]] || _ANFS_SKILL_DISPLAY[$1]="$2"
  [[ -z "$2" || -n "${_ANFS_SKILL_ID_OF[$2]:-}" ]] || _ANFS_SKILL_ID_OF[$2]="$1"
  [[ "$3" != true ]] || _ANFS_SKILL_SHARED[$1]=1
}

# A name the installed packages do not give: every source's packages, installed or not, once per
# process (a harness being removed: ppm has dropped its tracker before psm and wsm unlink its
# skills). Only for a display name or an id asked for, never for a status.
_anfs_skill_table_scan() {
  local id d u
  $_ANFS_SKILL_SCANNED && return 0
  _ANFS_SKILL_SCANNED=true
  _anfs_skill_source_packages
  while IFS=$'\t' read -r u id d; do
    [[ -z "$id" ]] || _anfs_skill_table_add "$id" "$d" "$u"
  done < <(_anfs_skill_yq_each "select(.meta.agent != null) | .meta.agent as \$a | .meta.skills.project as \$p | $_ANFS_SKILL_ROWS" ${_ANFS_SKILL_FILES[@]+"${_ANFS_SKILL_FILES[@]}"})
}

# Every source's packages/*/package.yml, into _ANFS_SKILL_FILES (none without sources.sh)
_ANFS_SKILL_FILES=()
_anfs_skill_source_packages() {
  local f i
  _ANFS_SKILL_FILES=()
  declare -F gitsrc_collect >/dev/null || return 0
  gitsrc_collect
  for i in "${!GITSRC_NAMES[@]}"; do
    gitsrc_dir_reply "${GITSRC_NAMES[$i]}"
    for f in "$REPLY"/packages/*/package.yml; do
      [[ -f "$f" ]] && _ANFS_SKILL_FILES+=("$f")
    done
  done
  return 0
}

# The agent ids of every installed ppm package that declares meta.agent, csv: each the installed
# layer's (its organisation's), so a package a higher-priority source overrides is the installed one.
anfs_skill_agents() {
  _anfs_skill_table
  [[ -z "$_ANFS_SKILL_AGENT_IDS" ]] || printf '%s\n' "$_ANFS_SKILL_AGENT_IDS"
}

anfs_skill_agents_reply() {
  _anfs_skill_table
  REPLY="$_ANFS_SKILL_AGENT_IDS"
}

# `skills list --json` names agents by display name, the command line by id: the harness package's
# meta.agent says both. An unknown id, or one declared with no display name, is 1, so its skills are
# re-added rather than wrongly taken as there.
anfs_skill_display() {
  local REPLY
  anfs_skill_display_reply "$1" || return 1
  echo "$REPLY"
}

anfs_skill_display_reply() {
  [[ -n "$1" ]] || return 1
  _anfs_skill_table
  [[ -n "${_ANFS_SKILL_DISPLAY[$1]:-}" ]] || _anfs_skill_table_scan
  [[ -n "${_ANFS_SKILL_DISPLAY[$1]:-}" ]] || return 1
  REPLY="${_ANFS_SKILL_DISPLAY[$1]}"
}

anfs_skill_id() {
  local REPLY
  anfs_skill_id_reply "$1" || return 1
  echo "$REPLY"
}

anfs_skill_id_reply() {
  [[ -n "$1" ]] || return 1
  _anfs_skill_table
  [[ -n "${_ANFS_SKILL_ID_OF[$1]:-}" ]] || _anfs_skill_table_scan
  [[ -n "${_ANFS_SKILL_ID_OF[$1]:-}" ]] || return 1
  REPLY="${_ANFS_SKILL_ID_OF[$1]}"
}

# Universal agents read the shared copy in .agents/skills themselves: the package declares it as
# its project folder (meta.skills.project). The CLI's project-scope list can leave such an agent
# out of a skill's agents (checked 2026-10-21, skills 1.7.4: packages/psm/AGENTS.md), so one counts
# as installed when the copy is there.
anfs_skill_universal() {
  [[ -n "$1" ]] || return 1
  _anfs_skill_table
  [[ -n "${_ANFS_SKILL_SHARED[$1]:-}" ]]
}

# Skill names in a directory, one per line: every <name>/SKILL.md directly under it. Not -type f:
# ppm and wsm link SKILL.md.
anfs_skill_dir_skills() {
  local file
  find "$1" -mindepth 2 -maxdepth 2 -name SKILL.md 2>/dev/null | sort \
    | while IFS= read -r file; do file="${file%/*}"; printf '%s\n' "${file##*/}"; done
}

# A path for the CLI: ~ expanded
anfs_skill_expand() {
  case "$1" in
    "~")   printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s\n' "$HOME/${1#\~/}" ;;
    *)     printf '%s\n' "$1" ;;
  esac
}

# Whether a repo is a local path (copied by the CLI) rather than owner/repo or a URL
anfs_skill_is_local() {
  [[ "$1" == /* || "$1" == ./* || "$1" == ../* ]]
}

# What is installed in <scope>, one CLI run: ANFS_SKILL_INSTALLED, <name>|<agents>|<source> rows.
# A failed lookup gives nothing, so nothing is skipped.
ANFS_SKILL_INSTALLED=""
anfs_skill_load() {
  local json
  # the agents table first: a prefetched list is still running meanwhile
  _anfs_skill_table
  _anfs_skill_prefetch_take "$1"
  if [[ -n "${_ANFS_SKILL_PREFETCHED[$1]+x}" ]]; then
    json="${_ANFS_SKILL_PREFETCHED[$1]}"
    unset '_ANFS_SKILL_PREFETCHED[$1]'
  else
    json=$(anfs_skill_cli "$1" list --json 2>/dev/null) || true
  fi
  ANFS_SKILL_INSTALLED=$(yq -p json -o yaml -r '.[] | [.name, ((.agents // []) | join(",")), (.source // ""), (.path // "")] | join("|")' <<< "$json" 2>/dev/null) || true
}

# The CLI's list of each <dir>, all at once, side by side, for the next anfs_skill_load of each
# (taken once: a load after that asks the CLI again, so a list never outlives a change). For a
# read-only list over many projects, where `skills list` is most of the time (anfs-jk1v0).
# Usage: anfs_skill_prefetch <dir>...
declare -gA _ANFS_SKILL_PREFETCHED=()
anfs_skill_prefetch() {
  local d
  anfs_skill_prefetch_start "$@"
  for d in "$@"; do _anfs_skill_prefetch_take "$d"; done
}

# The same started and not waited for: each CLI runs behind the caller, read by the next
# anfs_skill_load of its <dir> (or anfs_skill_prefetch), which waits for it then. For a read that
# has other work before it needs the list (wsm show: the CLI is most of its time). A pipe each, no
# file: one never read ends with the process. Taken only in the process that started it (a
# subshell asks the CLI itself).
# Usage: anfs_skill_prefetch_start <dir>...
declare -gA _ANFS_SKILL_PENDING=()
anfs_skill_prefetch_start() {
  local d fd
  for d in "$@"; do
    [[ "$d" == /?* && -d "$d" ]] || continue
    [[ -z "${_ANFS_SKILL_PENDING[$d]+x}" && -z "${_ANFS_SKILL_PREFETCHED[$d]+x}" ]] || continue
    exec {fd}< <(exec 2>/dev/null; anfs_skill_cli "$d" list --json)
    _ANFS_SKILL_PENDING[$d]="$BASHPID $fd"
  done
}

# A started list of <dir>, read (waiting for the CLI) into _ANFS_SKILL_PREFETCHED; nothing when
# none was started here
_anfs_skill_prefetch_take() {
  local p="${_ANFS_SKILL_PENDING[$1]:-}" IFS=$'\n'
  local -a lines=()
  [[ -n "$p" ]] || return 0
  unset '_ANFS_SKILL_PENDING[$1]'
  [[ "${p%% *}" == "$BASHPID" ]] || return 0
  local fd="${p#* }"
  mapfile -t -u "$fd" lines || true
  exec {fd}<&-
  _ANFS_SKILL_PREFETCHED[$1]="${lines[*]-}"
}

# The agent display names <name> is installed for (after load); 1 when it is not installed
anfs_skill_installed_agents() {
  _anfs_skill_row "$1" || return 1
  printf '%s\n' "${_ANFS_SKILL_ROW[1]-}"
}

# The first row of <name> (after load), its fields into the array _ANFS_SKILL_ROW; 1 when it is
# not installed. In bash: a status for each skill of a list forks nothing
_ANFS_SKILL_ROW=()
_anfs_skill_row() {
  local line
  _ANFS_SKILL_ROW=()
  while IFS= read -r line; do
    [[ "${line%%|*}" == "$1" ]] || continue
    IFS='|' read -r -a _ANFS_SKILL_ROW <<< "$line"
    return 0
  done <<< "$ANFS_SKILL_INSTALLED"
  return 1
}

# The path the CLI lists for <name> (after load)
anfs_skill_path() {
  _anfs_skill_row "$1" || return 0
  printf '%s\n' "${_ANFS_SKILL_ROW[3]-}"
}

# The installed packages' table only (no scan): their agents are the ones a status asks about
anfs_skill_has() {
  local have agent path d
  _anfs_skill_row "$1" || return 1
  have="${_ANFS_SKILL_ROW[1]-}" path="${_ANFS_SKILL_ROW[3]-}"
  _anfs_skill_table
  for agent in ${2//,/ }; do
    d="${_ANFS_SKILL_DISPLAY[$agent]:-}"
    [[ -n "$d" ]] || return 1
    [[ ",$have," != *",$d,"* ]] || continue
    [[ -n "${_ANFS_SKILL_SHARED[$agent]:-}" ]] || return 1
    [[ "$path" == */.agents/skills/"$1" ]] || return 1
  done
}

anfs_skill_status() {
  local REPLY
  anfs_skill_status_reply "$@"
  echo "$REPLY"
}

# The same into REPLY, with no subshell
anfs_skill_status_reply() {
  if anfs_skill_has "$1" "$2"; then REPLY=ok
  elif _anfs_skill_row "$1"; then REPLY=partial
  else REPLY=missing
  fi
}

# Install the rows read from stdin into <scope>, each for its agents or the detected ones. A skill
# is added when it is missing for an agent; "*" always (it cannot be enumerated ahead), and a local
# path's every time with <force_local> (a copy goes stale on edit). No agent yet is waiting, not a
# failure: installing an agent package syncs again. Returns 1 when an add failed.
ANFS_SKILL_SYNCED=0 ANFS_SKILL_CURRENT=0 ANFS_SKILL_FAILED=0 ANFS_SKILL_WAITING=0
anfs_skill_sync_rows() {
  local scope="$1" force_local="$2" detected="$3" label repo skills agents item n
  local -a list args
  ANFS_SKILL_SYNCED=0 ANFS_SKILL_CURRENT=0 ANFS_SKILL_FAILED=0 ANFS_SKILL_WAITING=0
  while IFS='|' read -r label repo skills agents; do
    [[ -n "$repo" ]] || continue
    repo=$(anfs_skill_expand "$repo")
    [[ -n "$agents" ]] || agents=$detected
    if [[ -z "$agents" ]]; then
      ANFS_SKILL_WAITING=$((ANFS_SKILL_WAITING + 1))
      continue
    fi
    args=(add "$repo" -y)
    n=${#args[@]}
    IFS=',' read -r -a list <<< "$skills"
    for item in ${list[@]+"${list[@]}"}; do
      if [[ "$item" == '*' ]] || { $force_local && anfs_skill_is_local "$repo"; } || ! anfs_skill_has "$item" "$agents"; then
        args+=(-s "$item")
      fi
    done
    if [[ ${#args[@]} -eq $n ]]; then
      echo "ok     $repo"
      ANFS_SKILL_CURRENT=$((ANFS_SKILL_CURRENT + 1))
      continue
    fi
    for item in ${agents//,/ }; do args+=(-a "$item"); done
    # ANFS_SKILL_DRY=true: the call it would make, none made (a -n's plan)
    if [[ "${ANFS_SKILL_DRY:-false}" == true ]]; then
      anfs_skill_cli_line "$scope" "${args[@]}"
      echo "npx    $REPLY"
      ANFS_SKILL_SYNCED=$((ANFS_SKILL_SYNCED + 1))
      continue
    fi
    echo "sync   $repo"
    if anfs_skill_cli "$scope" "${args[@]}"; then
      ANFS_SKILL_SYNCED=$((ANFS_SKILL_SYNCED + 1))
    else
      anfs_warn "skills add $repo failed"
      ANFS_SKILL_FAILED=$((ANFS_SKILL_FAILED + 1))
    fi
  done
  [[ $ANFS_SKILL_FAILED -eq 0 ]]
}

# A remove is never unscoped: without -a the CLI sweeps every agent's directory, which in a project
# includes skills/<name> and data/skills/<name>, and globally ~/agent/skills/<name>: the user's own
# files. So each name is removed for the agents `list` says it is on (the ids known), in one call,
# and what that keeps for universal agents goes after: the copy in <base>/.agents/skills/<name> (a
# real directory) and its lock entry (<dir>/skills-lock.json; globally ~/.agents/.skill-lock.json). A name not installed is skipped; one on
# agents with no known id is said. Returns 1 when the CLI failed.
ANFS_SKILL_REMOVED=()
anfs_skill_remove() {
  local scope="$1" base n have d ids="," lock="" REPLY
  shift
  ANFS_SKILL_REMOVED=()
  [[ $# -gt 0 ]] || return 0
  if [[ "$scope" == -g ]]; then base="$HOME" lock="$HOME/.agents/.skill-lock.json"
  else
    [[ "$scope" == /?* && -d "$scope" ]] || { anfs_warn "not a directory to remove skills from: '$scope'"; return 1; }
    base="$scope" lock="$scope/skills-lock.json"
  fi
  [[ -n "$base" && "$base" == /?* ]] || return 1
  anfs_skill_load "$scope"
  for n in "$@"; do
    [[ -n "$n" && "$n" != */* && "$n" != . && "$n" != .. ]] || continue
    have=$(anfs_skill_installed_agents "$n") || continue
    local known=false
    while IFS= read -r d; do
      [[ -n "$d" ]] || continue
      if anfs_skill_id_reply "$d"; then
        known=true
        [[ "$ids" == *",$REPLY,"* ]] || ids+="$REPLY,"
      else
        anfs_warn "$n stays for $d: no known agent id for it"
      fi
    done < <(tr ',' '\n' <<< "$have")
    # Only on agents with no known id: left as it is, copy included
    ! $known || ANFS_SKILL_REMOVED+=("$n")
  done
  [[ ${#ANFS_SKILL_REMOVED[@]} -gt 0 ]] || return 0
  ids="${ids#,}" ids="${ids%,}"
  if [[ -n "$ids" ]]; then
    anfs_skill_remove_for "$scope" "$ids" "${ANFS_SKILL_REMOVED[@]}" || return 1
  fi
  for n in "${ANFS_SKILL_REMOVED[@]}"; do
    d="$base/.agents/skills/$n"
    if [[ -d "$d" && ! -L "$d" ]]; then rm -rf -- "$d"; fi
    if [[ -n "$lock" && -f "$lock" ]]; then
      ANFS_SKILL_N="$n" yq -i -p json -o json 'del(.skills[strenv(ANFS_SKILL_N)])' "$lock" 2>/dev/null ||
        anfs_warn "cannot update $lock"
    fi
  done
}

# Names before -a: the CLI's -a takes every argument after it as an agent
anfs_skill_unlink() {
  local scope="$1" agent="$2"
  shift 2
  [[ $# -gt 0 ]] || return 0
  anfs_skill_cli "$scope" remove "$@" -y -a "$agent"
}

anfs_skill_remove_for() {
  local scope="$1" agents="$2" a
  shift 2
  [[ $# -gt 0 && -n "$agents" ]] || return 0
  local -a args=(remove "$@" -y -a)
  for a in ${agents//,/ }; do args+=("$a"); done
  anfs_skill_cli "$scope" "${args[@]}"
}

# --- Addresses and live links ---------------------------------------------------------------------
#
# A source's skill (<source>/skills/<name>/SKILL.md) is live: linked as its whole directory, never
# copied and never through npx, at <base>/.agents/skills/<name> and in each installed harness's
# declared folder. Every other address is npx's. The addresses, the interception and the links are
# the resource standard's, type-free (resource.sh, the type skills); what is a skill's alone
# here is where the links go (the harnesses' folders) and that an outside address is npx's.

declare -F anfs_res_parse >/dev/null || . "${BASH_SOURCE[0]%/*}/resource.sh"
anfs_res_type skills SKILL.md psm skill

_anfs_skill_link_lib() {
  declare -F anfs_link_one >/dev/null || . "$ANFS_LIB_DIR/link.sh"
}

# resource.sh's parse, as ANFS_SKILL_*: an outside address is npx's
anfs_skill_parse() {
  local rc=0
  anfs_res_parse skills "$1" || rc=$?
  ANFS_SKILL_HOW="$ANFS_RES_HOW" ANFS_SKILL_NAME="$ANFS_RES_NAME" ANFS_SKILL_ADDR="$ANFS_RES_ADDR"
  ANFS_SKILL_SRC="$ANFS_RES_SRC" ANFS_SKILL_DIR="$ANFS_RES_DIR" ANFS_SKILL_REPO="$ANFS_RES_REPO"
  ANFS_SKILL_SHADOWED="$ANFS_RES_SHADOWED" ANFS_SKILL_ERR="$ANFS_RES_ERR"
  [[ "$ANFS_SKILL_HOW" != address ]] || ANFS_SKILL_HOW=npx
  return $rc
}

anfs_skill_source_skills() { anfs_res_list skills "$@"; }

# A package's meta.skills.<scope> (one path or a list), one per line
_anfs_skill_package_folders() {
  local meta
  _anfs_skill_package_meta "$1"; meta="$REPLY"
  [[ -n "$meta" && -f "$meta" ]] || return 0
  ANFS_SKILL_SCOPE="$2" yq -r '[.meta.skills[strenv(ANFS_SKILL_SCOPE)]] | flatten | .[] | select(. != null)' "$meta" 2>/dev/null || true
}

anfs_skill_folders() {
  _anfs_skill_folders "$1"
  [[ -z "$REPLY" ]] || printf '%s\n' "$REPLY"
}

# anfs_skill_folders' lines into REPLY, computed once per process for each scope and set of
# installed packages (their trackers' names): a list that looks at every skill's links (psm ls,
# wsm skill ls) reads the packages once, not once per skill (anfs-jk1v0). A caller that forks for
# each skill calls it first, so the forks inherit it.
declare -gA _ANFS_SKILL_FOLDERS=()
_anfs_skill_folders() {
  local key="$1|" out
  _anfs_skill_ppm
  ppm_installed_names; key+="$REPLY"
  if [[ -n "${_ANFS_SKILL_FOLDERS[$key]+x}" ]]; then REPLY="${_ANFS_SKILL_FOLDERS[$key]}"; return 0; fi
  gitsrc_collect
  out=$(_anfs_skill_meta_values skills | ANFS_SKILL_SCOPE="$1" yq -p json -r \
      '.[] | select(tag == "!!map") | [.[strenv(ANFS_SKILL_SCOPE)]] | flatten | .[] | select(. != null)' 2>/dev/null \
    | awk 'NF && !seen[$0]++')
  _ANFS_SKILL_FOLDERS[$key]="$out"
  REPLY="$out"
}

anfs_skill_agent_folders() {
  _anfs_skill_source_packages
  ANFS_SKILL_ID="$1" ANFS_SKILL_SCOPE="$2" _anfs_skill_yq_each "select($_ANFS_SKILL_IDS | any_c(. == strenv(ANFS_SKILL_ID))) | [.meta.skills[strenv(ANFS_SKILL_SCOPE)]] | flatten | .[] | select(. != null)" ${_ANFS_SKILL_FILES[@]+"${_ANFS_SKILL_FILES[@]}"} \
    | awk 'NF && !seen[$0]++'
}

# A folder as a path, into REPLY: user scope ~ expanded and a relative one from HOME; project scope
# below <base>
_anfs_skill_place_reply() {
  local base="$1" scope="$2" f="$3"
  if [[ "$scope" == user ]]; then
    case "$f" in
      "~")   f="$HOME" ;;
      "~/"*) f="$HOME/${f#\~/}" ;;
    esac
    [[ "$f" == /* ]] || f="$HOME/$f"
  else
    f="${f#./}"
    [[ "$f" != /* && "$f" != "~"* && "$f" != ..* && "$f" != */../* ]] || return 1
    f="$base/$f"
  fi
  REPLY="${f%/}"
}

ANFS_SKILL_PLACES=()
anfs_skill_places() {
  local base="$1" scope="$2" f p c
  local -a seen=()
  _anfs_skill_link_lib
  ANFS_SKILL_PLACES=()
  _anfs_skill_folders "$scope"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    _anfs_skill_place_reply "$base" "$scope" "$f" || continue
    p="$REPLY"
    _anfs_link_canon "$p"; c="$_ANFS_P"
    [[ " ${seen[*]-} " != *" $c "* ]] || continue
    seen+=("$c")
    ANFS_SKILL_PLACES+=("$p")
  done <<< ".agents/skills"$'\n'"$REPLY"
}

ANFS_SKILL_MADE=() ANFS_SKILL_BLOCKED=()
anfs_skill_link() {
  local base="$1" scope="$2" name="$3" dir="$4" rc=0
  ANFS_SKILL_MADE=() ANFS_SKILL_BLOCKED=()
  [[ -n "$name" && "$name" != */* && "$name" != . && "$name" != .. && -d "$dir" ]] || return 1
  anfs_skill_places "$base" "$scope"
  anfs_res_link "$name" "$dir" "${ANFS_SKILL_PLACES[@]}" || rc=$?
  ANFS_SKILL_MADE=(${ANFS_RES_MADE[@]+"${ANFS_RES_MADE[@]}"}) ANFS_SKILL_BLOCKED=(${ANFS_RES_BLOCKED[@]+"${ANFS_RES_BLOCKED[@]}"})
  return $rc
}

anfs_skill_link_state() {
  local REPLY
  anfs_skill_link_state_reply "$@"
  echo "$REPLY"
}

# The same into REPLY, with no subshell (ANFS_SKILL_PLACES set, as anfs_skill_places does)
anfs_skill_link_state_reply() {
  local base="$1" scope="$2" name="$3" dir="$4"
  [[ -d "$dir" ]] || { REPLY="missing src"; return 0; }
  anfs_skill_places "$base" "$scope"
  anfs_res_link_state_reply "$name" "$dir" "${ANFS_SKILL_PLACES[@]}"
}

ANFS_SKILL_GONE=()
anfs_skill_unlink_dir() {
  local base="$1" scope="$2" name="$3" dir="${4:-}"
  ANFS_SKILL_GONE=()
  [[ -n "$name" && "$name" != */* && "$name" != . && "$name" != .. ]] || return 1
  anfs_skill_places "$base" "$scope"
  anfs_res_unlink skills "$name" "$dir" "${ANFS_SKILL_PLACES[@]}" ${ANFS_SKILL_EXTRA_PLACES[@]+"${ANFS_SKILL_EXTRA_PLACES[@]}"}
  ANFS_SKILL_GONE=(${ANFS_RES_GONE[@]+"${ANFS_RES_GONE[@]}"})
  return 0
}
