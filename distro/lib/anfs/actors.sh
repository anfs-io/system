#!/usr/bin/env bash
# anfs: the harnesses' actor declarations (anfs-6g8un, item 5), read: who acts when ANFS_ACTOR does
# not say (events.sh's detection). Core names no harness: each harness's package declares, beside
# its meta.agent, the variable set in what it runs and the one that carries its session id:
#
#   meta:
#     agent: {acme-agent: Acme Agent}
#     actor: {env: ACME_AGENT, session: ACME_AGENT_SESSION_ID}
#
#   env          the variable the harness sets (non-empty) in the processes it runs: the detection
#   session      the variable with its session id (optional): the actor is <kind>:<8 of it>, else
#                <kind>
#   session_end  true: the id's last 8, not its first (an id that starts with its time, a UUIDv7's,
#                a ULID's: its first 8 are alike for every session of a minute)
#   kind         the actor's kind (default: the package's name)
#
# Read through ppm (`ppm list --all --meta actor --json`: every source's packages, installed or not,
# so a harness run before its package is installed is known too), cached in
# $ANFS_STATE_HOME/actors/declared and read again when ppm installs, upgrades or removes a package
# (ppm_installed_newer), a watched path changes (a pull: a changed declaration, a new package), or
# this library is newer than the cache. No hook: any process that logs an event has it, the runs
# anfsd starts too. Sourced by events.sh on its first detection; nothing but functions and
# variables. Needs ANFS_STATE_HOME, _ANFS_SOURCES_DIR and _ANFS_DISTRO_BIN (paths.sh), else XDG's
# defaults and no declarations.
#
#   anfs_actors_load       once a process: ANFS_ACTOR_KINDS (ppm's order: by organisation, then
#                          name; a kind declared twice is the first's), ANFS_ACTOR_ENV[<kind>],
#                          ANFS_ACTOR_SESSION[<kind>] (empty: none), ANFS_ACTOR_END[<kind>] (1: the
#                          last 8)
#   anfs_actor_of <kind>   its actor into REPLY when its variable is set; 1 when it is not
#
# The cache: `#watch <path>` lines (each source checkout's packages/, else the checkout; each
# declaring package's package.yml and its packages/ folder), then one line a declaration,
# `<kind> <env> <session or -> <first|last> <org>/<package>`.
[[ -z "${_ANFS_ACTORS_SH:-}" ]] || return 0
_ANFS_ACTORS_SH=1

ANFS_ACTOR_KINDS=()
declare -gA ANFS_ACTOR_ENV=() ANFS_ACTOR_SESSION=() ANFS_ACTOR_END=()
_ANFS_ACTORS_LOADED=""

anfs_actors_load() {
  [[ -z "$_ANFS_ACTORS_LOADED" ]] || return 0
  _ANFS_ACTORS_LOADED=1
  local cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/actors/declared"
  # ppm, asked for the declarations, reads the cache as it is
  [[ -n "${_ANFS_ACTORS_BUILDING:-}" ]] || _anfs_actors_fresh "$cache" || _anfs_actors_build "$cache" || true
  [[ ! -f "$cache" ]] || _anfs_actors_read < "$cache"
}

anfs_actor_of() {
  local v="${ANFS_ACTOR_ENV[$1]:-}" s="${ANFS_ACTOR_SESSION[$1]:-}" id
  [[ -n "$v" && -n "${!v:-}" ]] || return 1
  REPLY="$1"
  [[ -n "$s" && -n "${!s:-}" ]] || return 0
  id="${!s}"
  if [[ -n "${ANFS_ACTOR_END[$1]:-}" ]] && (( ${#id} > 8 )); then REPLY+=":${id:${#id}-8}"
  else REPLY+=":${id:0:8}"
  fi
}

# The cache's declarations into the arrays: a line that is not one is skipped, a kind already
# known kept as it was
_anfs_actors_read() {
  local kind env sess part rest
  while read -r kind env sess part rest; do
    [[ -n "$kind" && "$kind" != \#* ]] || continue
    [[ "$kind" =~ ^[a-z][a-z0-9-]*$ && "$env" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    [[ "$sess" == - || "$sess" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    [[ -z "${ANFS_ACTOR_ENV[$kind]:-}" ]] || continue
    [[ "$sess" != - ]] || sess=""
    ANFS_ACTOR_KINDS+=("$kind")
    ANFS_ACTOR_ENV[$kind]="$env" ANFS_ACTOR_SESSION[$kind]="$sess"
    if [[ "$part" == last ]]; then ANFS_ACTOR_END[$kind]=1; else ANFS_ACTOR_END[$kind]=""; fi
  done
}

# ppm's library, for what is installed (its records are its own); false without it
_anfs_actors_ppm() {
  declare -F ppm_installed_newer >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh" 2>/dev/null
}

# Whether the cache is there and still says what ppm would: nothing installed, upgraded or removed
# since, this library no newer, no watched package.yml changed. No process (every event may ask)
_anfs_actors_fresh() {
  local w f
  [[ -f "$1" ]] || return 1
  [[ ! "${BASH_SOURCE[0]}" -nt "$1" ]] || return 1
  if _anfs_actors_ppm && ppm_installed_newer "$1"; then return 1; fi
  while read -r w f; do
    [[ "$w" == "#watch" ]] || break
    [[ ! "$f" -nt "$1" ]] || return 1
  done < "$1"
}

# Write the cache from `ppm list --all --meta actor --json` (its events off, and no detection of
# its own); a declaration whose kind or variables are not names is left out. A list that fails, or
# does not read, writes a cache of watch lines only: no declarations until ppm, a watched path or
# this library changes, never a ppm run on every event
_ANFS_ACTORS_EXPR='([.[] | select((.dir // "") != "") | .dir | (. + "/package.yml", sub("/[^/]*$"; ""))]
    | unique | .[] | "#watch " + .),
  (.[] | .package as $p | ((.value // "null") | from_json) as $v | select(($v | tag) == "!!map")
    | [($v.kind // ($p | sub("^.*/"; ""))), ($v.env // ""), ($v.session // "-"),
       (if $v.session_end == true then "last" else "first" end), $p] | map(tostring)
    | select((.[0] | test("^[a-z][a-z0-9-]*$")) and (.[1] | test("^[A-Za-z_][A-Za-z0-9_]*$"))
        and (.[2] | test("^(-|[A-Za-z_][A-Za-z0-9_]*)$"))) | join(" "))'
_anfs_actors_build() {
  local cache="$1" json="[]" d home="${_ANFS_SOURCES_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/anfs/sources}"
  local -a watch=()
  [[ -x "${_ANFS_DISTRO_BIN:-}/ppm" ]] || return 1
  # every checkout's packages/, the checkout when it has none (a package a pull adds: a harness
  # new to that source). No checkout: no package to list (ppm's run is never needed), the sources'
  # folder watched; no folder either: no cache, asked again on the next event (no process)
  for d in "$home"/*/*/; do
    d="${d%/}"
    [[ ! -d "$d/packages" ]] || d+=/packages
    [[ ! -d "$d" ]] || watch+=("$d")
  done
  if (( ${#watch[@]} == 0 )); then
    [[ -d "$home" ]] || return 1
    watch=("$home")
  else
    json=$(_ANFS_ACTORS_BUILDING=1 ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_JSON= ANFS_SCOPE=all \
      "$_ANFS_DISTRO_BIN/ppm" list --all --meta actor --json </dev/null 2>/dev/null) || json=""
    [[ "$json" == *[![:space:]]* ]] || json="[]"
  fi
  mkdir -p "${cache%/*}" 2>/dev/null || return 1
  {
    printf '#watch %s\n' "${watch[@]}"
    printf '%s' "$json" | yq -p json -r "$_ANFS_ACTORS_EXPR" 2>/dev/null || true
  } > "$cache.$$" 2>/dev/null
  mv -f "$cache.$$" "$cache" 2>/dev/null || { rm -f "$cache.$$"; return 1; }
}
