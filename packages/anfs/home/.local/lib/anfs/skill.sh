#!/usr/bin/env bash
# anfs: agent skills through the third-party skills CLI (npx skills), for psm and wsm.
#
# The engine psm was built on, with a scope: -g (the global one: ~/.agents/skills and each agent's
# home) or a directory (a project: <dir>/.agents/skills, <dir>/<agent dir>/skills, and
# <dir>/skills-lock.json). psm uses -g, wsm a space's directory. What the CLI does in each scope is
# in packages/psm/AGENTS.md ("What the skills CLI actually does").
#
#   anfs_skill_cli        <scope> <args...>     npx skills@$ANFS_SKILLS_CLI_VERSION, stdin closed;
#                                               -g put before the first option, or run in <dir>
#   anfs_skill_require                          npx on PATH (node through mise), or 1 with a message
#   anfs_skill_agents                           the agent ids of the installed ppm packages
#                                               (meta.agent), csv
#   anfs_skill_package_agents <repo/pkg>        one package's ids, one per line
#   anfs_skill_display    <id>                  the CLI's display name for an id, or 1
#   anfs_skill_id         <display name>        the id for a display name, or 1
#   anfs_skill_dir_skills <dir>                 the <name>/SKILL.md directly under <dir>, names
#   anfs_skill_load       <scope>               what is installed there: ANFS_SKILL_INSTALLED rows
#                                               <name>|<agent display names csv>|<source>|<path>
#   anfs_skill_has        <name> <agents csv>   installed for every one of them (after load)
#   anfs_skill_status     <name> <agents csv>   ok, partial, missing (after load)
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
# space's directory). Every caller has sourced sources.sh and resolve.sh; link.sh is sourced here
# when it is not yet.
#
#   anfs_skill_parse      <address>             what an address names, into ANFS_SKILL_HOW (link |
#                                               npx), _NAME (a name, or * for a whole npx repo),
#                                               _ADDR (the canonical address), _SRC and _DIR (link:
#                                               the source and its skill's directory), _REPO (npx),
#                                               _SHADOWED (lower sources with that skill); 1 with
#                                               ANFS_SKILL_ERR when it names nothing
#   anfs_skill_source_skills [alias...]         every source's skill, "<alias>|<name>|<dir>" in
#                                               priority order (a name a higher source has too is
#                                               listed again: shadowed)
#   anfs_skill_folders    <user|project>        the skills folders the installed harnesses declare
#                                               (package.yml meta.skills.<scope>), one per line
#   anfs_skill_agent_folders <id> <scope>       the folders the package(s) declaring agent <id> name,
#                                               installed or not (for a harness being removed)
#   anfs_skill_places     <base> <scope>        ANFS_SKILL_PLACES: <base>/.agents/skills, then each
#                                               harness folder that is another directory
#   anfs_skill_link       <base> <scope> <name> <dir>   a link to <dir> at <place>/<name> in every
#                                               place, relative; a dangling link there is replaced.
#                                               ANFS_SKILL_MADE (links made), ANFS_SKILL_BLOCKED
#                                               ("<link>\t<state>"); 1 when something is in the way
#   anfs_skill_link_state <base> <scope> <name> <dir>   ok, partial (a harness folder lacks it),
#                                               missing, replaced (something else at the shared
#                                               place), missing src
#   anfs_skill_unlink_dir <base> <scope> <name> [dir]   remove the links at <place>/<name> into a
#                                               source's skills/ (into <dir>, when given), live or
#                                               dangling; anything else stays (also in
#                                               ANFS_SKILL_EXTRA_PLACES). ANFS_SKILL_GONE: removed
#
# Functions only, the bash floor. Messages go through log.sh (the caller's name). The version is
# ANFS_SKILLS_CLI_VERSION (anfs.env; default latest).

# The CLI. </dev/null: it reads stdin, which would otherwise swallow the rows of a loop feeding it.
# With -g the flag goes before the first option: skill names come before -a, which is variadic.
anfs_skill_cli() {
  local scope="$1" i
  shift
  local -a args=("$@")
  if [[ "$scope" == -g ]]; then
    for (( i = 0; i < ${#args[@]}; i++ )); do [[ "${args[i]}" != -* ]] || break; done
    args=("${args[@]:0:i}" -g ${args[@]+"${args[@]:i}"})
    npx --yes "skills@${ANFS_SKILLS_CLI_VERSION:-latest}" "${args[@]}" </dev/null
  else
    # A project scope is an existing absolute directory: `cd ""` would leave the CLI in the cwd
    if [[ "$scope" != /?* || ! -d "$scope" ]]; then
      anfs_warn "not a directory to install skills in: '$scope'"
      return 1
    fi
    ( cd -- "$scope" && exec npx --yes "skills@${ANFS_SKILLS_CLI_VERSION:-latest}" ${args[@]+"${args[@]}"} </dev/null )
  fi
}

# node comes from mise via the `node` dependency
anfs_skill_require() {
  command -v npx &>/dev/null && return 0
  if command -v mise &>/dev/null; then eval "$(mise env -s bash 2>/dev/null)" || true; fi
  command -v npx &>/dev/null && return 0
  anfs_warn "npx not found — install node first: ppm install node"
  return 1
}

# Skills-CLI agent ids a ppm package declares under meta.agent (one or a list), one per line;
# nothing when the package or its package.yml is gone
anfs_skill_package_agents() {
  local meta="$ANFS_SOURCES_HOME/${1%%/*}/packages/${1#*/}/package.yml"
  [[ -f "$meta" ]] || return 0
  yq -r '[.meta.agent] | flatten | .[] | select(. != null)' "$meta" 2>/dev/null || true
}

# The agent ids of every installed ppm package that declares meta.agent, csv. The package is read
# from the tracker's path, so a package a higher-priority source overrides is the installed one.
anfs_skill_agents() {
  local dir="${PPM_STATE_HOME:-$XDG_STATE_HOME/ppm}/installed" tracker repo pkg
  for tracker in "$dir"/*/*.yml; do
    [[ -f "$tracker" ]] || continue
    repo="${tracker%/*}" repo="${repo##*/}" pkg="${tracker##*/}" pkg="${pkg%.yml}"
    anfs_skill_package_agents "$repo/$pkg"
  done | sort -u | paste -sd, -
}

# `skills list --json` names agents by display name, the command line by id. An unknown id is 1,
# so its skills are re-added rather than wrongly taken as there.
anfs_skill_display() {
  case "$1" in
    claude-code)     echo "Claude Code" ;;
    opencode)        echo "OpenCode" ;;
    pi)              echo "Pi" ;;
    hermes-agent)    echo "Hermes Agent" ;;
    antigravity)     echo "Antigravity" ;;
    antigravity-cli) echo "Antigravity CLI" ;;
    *)               return 1 ;;
  esac
}

anfs_skill_id() {
  case "$1" in
    "Claude Code")     echo claude-code ;;
    OpenCode)          echo opencode ;;
    Pi)                echo pi ;;
    "Hermes Agent")    echo hermes-agent ;;
    Antigravity)       echo antigravity ;;
    "Antigravity CLI") echo antigravity-cli ;;
    *)                 return 1 ;;
  esac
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
  ANFS_SKILL_INSTALLED=$(anfs_skill_cli "$1" list --json 2>/dev/null \
    | yq -p json -o yaml -r '.[] | [.name, ((.agents // []) | join(",")), (.source // ""), (.path // "")] | join("|")' 2>/dev/null) || true
}

# The agent display names <name> is installed for (after load); 1 when it is not installed
anfs_skill_installed_agents() {
  awk -F'|' -v n="$1" '$1 == n { print $2; found = 1; exit } END { exit !found }' <<< "$ANFS_SKILL_INSTALLED"
}

# Universal agents read the shared copy in .agents/skills themselves; the CLI's project-scope list
# leaves Pi out of a skill's agents (checked 2026-10-21, skills 1.7.4), so one counts as installed
# when the copy is there
anfs_skill_universal() { [[ "$1" == opencode || "$1" == pi ]]; }

# The path the CLI lists for <name> (after load)
anfs_skill_path() {
  awk -F'|' -v n="$1" '$1 == n { print $4; exit }' <<< "$ANFS_SKILL_INSTALLED"
}

anfs_skill_has() {
  local have agent display path=""
  have=$(anfs_skill_installed_agents "$1") || return 1
  for agent in ${2//,/ }; do
    display=$(anfs_skill_display "$agent") || return 1
    [[ ",$have," != *",$display,"* ]] || continue
    anfs_skill_universal "$agent" || return 1
    [[ -n "$path" ]] || path=$(anfs_skill_path "$1")
    [[ "$path" == */.agents/skills/"$1" ]] || return 1
  done
}

anfs_skill_status() {
  if anfs_skill_has "$1" "$2"; then echo ok
  elif anfs_skill_installed_agents "$1" >/dev/null; then echo partial
  else echo missing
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
  local scope="$1" base n have d a ids="," lock=""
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
      if a=$(anfs_skill_id "$d"); then
        known=true
        [[ "$ids" == *",$a,"* ]] || ids+="$a,"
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
# declared folder. Every other address is npx's. An address:
#   <source>/<name>       that source's skill
#   <name>                the highest-priority source's skill of that name
#   <repo>[:<skill>]      npx's (owner/repo, a URL, git@host:owner/repo), one skill or all (*)
# psm intercepts: a <repo> that is a source's (its URL in the source lists) is that source's skill,
# and a :<skill> some source has is that source's skill (the source wins).

_anfs_skill_link_lib() {
  declare -F anfs_link_one >/dev/null || . "${ANFS_LIB_DIR:-$HOME/.local/lib/anfs}/link.sh"
}

# A skill's matches through the lookup library (resolve.sh's anfs_find over anfs_sources skills):
# "index<TAB>source<TAB>dir" per source that has <spec> (name or source/name), highest first. The
# marker and the one-segment rule are set per call: wsm, which runs this too, sets its own
# (space.yml, nested names) for the whole process.
_anfs_skill_find() {
  ANFS_RESOLVE_MARKER=SKILL.md ANFS_NAME_NEST=false anfs_find skills "$1"
}

# The skill <name> of source <alias>, into ANFS_SKILL_DIR (canonical); 1 when it has none
_anfs_skill_in_source() {
  local m
  m=$(_anfs_skill_find "$1/$2") || return 1
  m="${m%%$'\n'*}"
  ANFS_SKILL_DIR=$(cd -P -- "${m##*$'\t'}" && pwd -P) || return 1
}

# The highest-priority source with skill <name>, into ANFS_SKILL_SRC and _DIR; the lower ones that
# have it too into ANFS_SKILL_SHADOWED
_anfs_skill_by_name() {
  local i src d
  ANFS_SKILL_SRC="" ANFS_SKILL_DIR="" ANFS_SKILL_SHADOWED=""
  while IFS=$'\t' read -r i src d; do
    if [[ -z "$ANFS_SKILL_SRC" ]]; then
      ANFS_SKILL_SRC="$src"
      ANFS_SKILL_DIR=$(cd -P -- "$d" && pwd -P) || return 1
    else
      ANFS_SKILL_SHADOWED+="${ANFS_SKILL_SHADOWED:+ }$src"
    fi
  done < <(_anfs_skill_find "$1" || true)
  [[ -n "$ANFS_SKILL_SRC" ]]
}

# owner/repo for a GitHub URL (https, git@, ssh://, with or without .git), else the URL itself
_anfs_skill_repo_key() {
  local u="${1%/}"
  u="${u%.git}"
  case "$u" in
    git@github.com:*)           u="${u#git@github.com:}" ;;
    ssh://git@github.com/*)     u="${u#ssh://git@github.com/}" ;;
    https://github.com/*|http://github.com/*) u="${u#*://github.com/}" ;;
    github.com/*)               u="${u#github.com/}" ;;
  esac
  printf '%s\n' "$u"
}

# The source whose URL (the source lists) is <repo>, into ANFS_SKILL_SRC; 1 when none
_anfs_skill_repo_source() {
  local key i u
  key=$(_anfs_skill_repo_key "$1")
  # anfs_sources (anfs_skill_parse ran it) collected the source lists
  for i in ${GITSRC_NAMES[@]+"${!GITSRC_NAMES[@]}"}; do
    u=$(_anfs_skill_repo_key "${GITSRC_URLS[$i]}")
    [[ "$u" == "$key" ]] || continue
    anfs_is_source "${GITSRC_NAMES[$i]}" || return 1
    ANFS_SKILL_SRC="${GITSRC_NAMES[$i]}"
    return 0
  done
  return 1
}

# The caller's ANFS_SRC_NAMES/_DIRS/_KDIRS (wsm's are its spaces' sources) are kept: these read
# skills/'s
_anfs_skill_keep_sources() {
  local f="$1" rc=0 kind="$ANFS_SRC_KIND"
  shift
  local -a names=(${ANFS_SRC_NAMES[@]+"${ANFS_SRC_NAMES[@]}"}) dirs=(${ANFS_SRC_DIRS[@]+"${ANFS_SRC_DIRS[@]}"})
  local -a kdirs=(${ANFS_SRC_KDIRS[@]+"${ANFS_SRC_KDIRS[@]}"})
  "$f" "$@" || rc=$?
  ANFS_SRC_NAMES=(${names[@]+"${names[@]}"}) ANFS_SRC_DIRS=(${dirs[@]+"${dirs[@]}"})
  ANFS_SRC_KDIRS=(${kdirs[@]+"${kdirs[@]}"}) ANFS_SRC_KIND="$kind"
  return $rc
}

anfs_skill_parse() { _anfs_skill_keep_sources _anfs_skill_parse "$@"; }
anfs_skill_source_skills() { _anfs_skill_keep_sources _anfs_skill_source_skills "$@"; }

_anfs_skill_parse() {
  local a="$1" first rest skill=""
  ANFS_SKILL_HOW="" ANFS_SKILL_NAME="" ANFS_SKILL_ADDR="" ANFS_SKILL_SRC="" ANFS_SKILL_DIR=""
  ANFS_SKILL_REPO="" ANFS_SKILL_SHADOWED="" ANFS_SKILL_ERR=""
  if [[ -z "$a" || "$a" == *[[:space:]]* ]]; then
    ANFS_SKILL_ERR="not a skill address: '$a'"
    return 1
  fi
  anfs_sources skills
  # A bare name: the highest-priority source's
  if [[ "$a" != */* && "$a" != *:* ]]; then
    if [[ "$a" == . || "$a" == .. ]] || ! _anfs_skill_by_name "$a"; then
      ANFS_SKILL_ERR="no source has a skill '$a' (anfs src list)"
      return 1
    fi
    ANFS_SKILL_HOW=link ANFS_SKILL_NAME="$a" ANFS_SKILL_ADDR="$ANFS_SKILL_SRC/$a"
    return 0
  fi
  # <source>/<name>: the first segment is a source with skills/
  first="${a%%/*}" rest="${a#*/}"
  if [[ "$a" != *:* && "$rest" != */* && -n "$rest" ]] && anfs_is_source "$first"; then
    if ! _anfs_skill_in_source "$first" "$rest"; then
      ANFS_SKILL_ERR="no skill '$rest' in $first"
      return 1
    fi
    ANFS_SKILL_HOW=link ANFS_SKILL_NAME="$rest" ANFS_SKILL_SRC="$first" ANFS_SKILL_ADDR="$a"
    local d="$ANFS_SKILL_DIR"
    _anfs_skill_by_name "$rest" || true
    ANFS_SKILL_SRC="$first" ANFS_SKILL_DIR="$d"
    ANFS_SKILL_SHADOWED=$(tr ' ' '\n' <<< "$ANFS_SKILL_SHADOWED" | grep -vxF -- "$first" | paste -sd' ' -) || true
    return 0
  fi
  # npx's: <repo>[:<skill>], the skill after the last : when it holds no /
  ANFS_SKILL_REPO="$a"
  if [[ "$a" == *:* && "${a##*:}" != */* && -n "${a##*:}" ]]; then
    skill="${a##*:}" ANFS_SKILL_REPO="${a%:*}"
  fi
  if [[ -z "$ANFS_SKILL_REPO" || "$ANFS_SKILL_REPO" == */ ]]; then
    ANFS_SKILL_ERR="not a skill address: '$a'"
    return 1
  fi
  # The interception: the repo is a source's, or the skill is one a source has
  if _anfs_skill_repo_source "$ANFS_SKILL_REPO"; then
    local src="$ANFS_SKILL_SRC"
    if [[ -z "$skill" ]]; then
      ANFS_SKILL_ERR="$a is the source $src: name its skills ($src/<name>, or psm install $src/)"
      return 1
    fi
    if ! _anfs_skill_in_source "$src" "$skill"; then
      ANFS_SKILL_ERR="no skill '$skill' in $src (the source $a names)"
      return 1
    fi
    ANFS_SKILL_HOW=link ANFS_SKILL_NAME="$skill" ANFS_SKILL_SRC="$src" ANFS_SKILL_ADDR="$src/$skill" ANFS_SKILL_REPO=""
    return 0
  fi
  if [[ -n "$skill" ]] && _anfs_skill_by_name "$skill"; then
    ANFS_SKILL_HOW=link ANFS_SKILL_NAME="$skill" ANFS_SKILL_ADDR="$ANFS_SKILL_SRC/$skill" ANFS_SKILL_REPO=""
    return 0
  fi
  ANFS_SKILL_SRC="" ANFS_SKILL_DIR="" ANFS_SKILL_SHADOWED=""
  ANFS_SKILL_HOW=npx ANFS_SKILL_NAME="${skill:-*}" ANFS_SKILL_ADDR="$a"
}

_anfs_skill_source_skills() {
  local i want=" $* " n
  anfs_sources skills
  for i in ${ANFS_SRC_NAMES[@]+"${!ANFS_SRC_NAMES[@]}"}; do
    [[ $# -eq 0 || "$want" == *" ${ANFS_SRC_NAMES[$i]} "* ]] || continue
    while IFS= read -r n; do
      [[ -n "$n" ]] || continue
      printf '%s|%s|%s\n' "${ANFS_SRC_NAMES[$i]}" "$n" "$(cd -P -- "${ANFS_SRC_DIRS[$i]}/skills/$n" && pwd -P)"
    done < <(anfs_skill_dir_skills "${ANFS_SRC_DIRS[$i]}/skills")
  done
}

# A package's meta.skills.<scope> (one path or a list), one per line
_anfs_skill_package_folders() {
  local meta="$ANFS_SOURCES_HOME/${1%%/*}/packages/${1#*/}/package.yml"
  [[ -f "$meta" ]] || return 0
  ANFS_SKILL_SCOPE="$2" yq -r '[.meta.skills[strenv(ANFS_SKILL_SCOPE)]] | flatten | .[] | select(. != null)' "$meta" 2>/dev/null || true
}

anfs_skill_folders() {
  local dir="${PPM_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/ppm}/installed" tracker repo pkg
  for tracker in "$dir"/*/*.yml; do
    [[ -f "$tracker" ]] || continue
    repo="${tracker%/*}" repo="${repo##*/}" pkg="${tracker##*/}" pkg="${pkg%.yml}"
    _anfs_skill_package_folders "$repo/$pkg" "$1"
  done | awk 'NF && !seen[$0]++'
}

anfs_skill_agent_folders() {
  local f
  for f in "$ANFS_SOURCES_HOME"/*/packages/*/package.yml; do
    [[ -f "$f" ]] || continue
    ANFS_SKILL_ID="$1" ANFS_SKILL_SCOPE="$2" yq -r 'select([.meta.agent] | flatten | any_c(. == strenv(ANFS_SKILL_ID))) | [.meta.skills[strenv(ANFS_SKILL_SCOPE)]] | flatten | .[] | select(. != null)' "$f" 2>/dev/null || true
  done | awk 'NF && !seen[$0]++'
}

# A folder as a path: user scope ~ expanded and a relative one from HOME; project scope below <base>
_anfs_skill_place() {
  local base="$1" scope="$2" f="$3"
  if [[ "$scope" == user ]]; then
    f=$(anfs_skill_expand "$f")
    [[ "$f" == /* ]] || f="$HOME/$f"
  else
    f="${f#./}"
    [[ "$f" != /* && "$f" != "~"* && "$f" != ..* && "$f" != */../* ]] || return 1
    f="$base/$f"
  fi
  printf '%s\n' "${f%/}"
}

ANFS_SKILL_PLACES=()
anfs_skill_places() {
  local base="$1" scope="$2" f p c
  local -a seen=()
  _anfs_skill_link_lib
  ANFS_SKILL_PLACES=()
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    p=$(_anfs_skill_place "$base" "$scope" "$f") || continue
    _anfs_link_canon "$p"; c="$_ANFS_P"
    [[ " ${seen[*]-} " != *" $c "* ]] || continue
    seen+=("$c")
    ANFS_SKILL_PLACES+=("$p")
  done < <(printf '%s\n' .agents/skills; anfs_skill_folders "$scope")
}

ANFS_SKILL_MADE=() ANFS_SKILL_BLOCKED=()
anfs_skill_link() {
  local base="$1" scope="$2" name="$3" dir="$4" p l st
  ANFS_SKILL_MADE=() ANFS_SKILL_BLOCKED=()
  [[ -n "$name" && "$name" != */* && "$name" != . && "$name" != .. && -d "$dir" ]] || return 1
  anfs_skill_places "$base" "$scope"
  for p in "${ANFS_SKILL_PLACES[@]}"; do
    l="$p/$name"
    st=$(anfs_link_src_state "$l" "$dir")
    # A dangling link (a skill moved or gone) is replaced
    if [[ "$st" == wrong && ! -e "$l" ]]; then rm -f -- "$l"; st=missing; fi
    case "$st" in
      ok) ;;
      missing)
        if anfs_link_one "$dir" "$l" 2>/dev/null; then ANFS_SKILL_MADE+=("$l")
        else ANFS_SKILL_BLOCKED+=("$l"$'\t'"cannot link"); fi ;;
      *) ANFS_SKILL_BLOCKED+=("$l"$'\t'"$st") ;;
    esac
  done
  [[ ${#ANFS_SKILL_BLOCKED[@]} -eq 0 ]]
}

anfs_skill_link_state() {
  local base="$1" scope="$2" name="$3" dir="$4" p st first="" have=0 n=0
  [[ -d "$dir" ]] || { echo "missing src"; return 0; }
  anfs_skill_places "$base" "$scope"
  for p in "${ANFS_SKILL_PLACES[@]}"; do
    st=$(anfs_link_src_state "$p/$name" "$dir")
    [[ -n "$first" ]] || first="$st"
    n=$((n + 1))
    [[ "$st" != ok ]] || have=$((have + 1))
  done
  if [[ "$first" == wrong || "$first" == "in the way" ]]; then echo replaced
  elif [[ $have -eq $n ]]; then echo ok
  elif [[ $have -eq 0 ]]; then echo missing
  else echo partial
  fi
}

ANFS_SKILL_GONE=()
anfs_skill_unlink_dir() {
  local base="$1" scope="$2" name="$3" dir="${4:-}" p l own
  ANFS_SKILL_GONE=()
  [[ -n "$name" && "$name" != */* && "$name" != . && "$name" != .. ]] || return 1
  anfs_skill_places "$base" "$scope"
  for p in "${ANFS_SKILL_PLACES[@]}" ${ANFS_SKILL_EXTRA_PLACES[@]+"${ANFS_SKILL_EXTRA_PLACES[@]}"}; do
    l="$p/$name"
    [[ -L "$l" ]] || continue
    if [[ -n "$dir" ]]; then
      own=$(anfs_link_src_state "$l" "$dir")
      [[ "$own" == ok || "$own" == "missing src" ]] || continue
    else
      own=$(anfs_link_owner "$l") || continue
      [[ "$own" == */skills/"$name" ]] || continue
    fi
    rm -f -- "$l" && ANFS_SKILL_GONE+=("$l")
  done
  return 0
}
