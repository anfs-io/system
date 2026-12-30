#!/usr/bin/env bash
# agm's guard (anfs-1cmao): an agent policy on the default branches of a space's repositories, and
# the person's skips past it. Sourced by bin/agm: whole for guard list|show, skip and check's rows;
# alone, with paths.sh, for `agm guard check` (the hot path every edit of every agent pays: one
# git rev-parse, the cache read, no yq).
#
# The policy is the before-edit hook's guard action (hooks.sh: space.yml's agm.hooks, in the
# hooks' cascade: the machine's defaults, the organisation, each ancestor, the space, the
# machine's overrides; ANFS_AGM_GUARD_LEVEL, agm.env, over them all), each value with its layer:
#
#   agm:
#     hooks:
#       before-edit:
#         guard: block          block | warn | off, or {level: block, except: [events]}: except,
#                               repositories left out: the stating space's own, by name, a union
#                               down the tree
#
# A space no layer states a level for is not governed; `before-edit: off` is level off there. The
# level is a policy (lib/anfs/policies, anfs-r43pk): a subspace inherits it and may tighten it
# (off < warn < block), never loosen it: a looser level is not applied, the stricter stands, and
# the space whose layer tried is said (#l; agm guard show). The machine's defaults bind no space;
# its overrides (hooks.override.yml, ANFS_AGM_HOOKS=off, ANFS_AGM_HOOKS_OFF, ANFS_AGM_GUARD_LEVEL) are the
# person's escape over every space. A space delegates its subspaces' repositories to them: an except
# naming another space's repository (an id, <space>/<name>) is wrong, left out (the rest of the
# guard stands) and said, naming the space whose space.yml states it (#d).
#
# What it covers: each installed space's repositories (wsm repo ls: its clones) and the sources
# linked into it (its source: entries, wsm ls --json's sources: the source's clone), matched by
# the git common directory, so every worktree of a clone, from its link and its own path alike,
# but its docs stores (dsm.stores) and except. The rule (agm guard check <path>): a
# governed repository's default branch (origin/HEAD, else main, else master) is not changed in
# place; on another branch, or a detached HEAD, a change is allowed; level warn says so and lets it
# through; a live skip (agm skip, the person's) lets changes through for a while.
#
# The cache ($ANFS_AGM_CACHE_HOME/guard.tsv) is found again when what it was found from changed (the
# space.yml files, the source lists, the spaces' and repos' directories: stats only):
#   #agm guard v1
#   #w <path> | #a <path>                        watched: there (not newer than the cache) | absent
#   #x <path>                                    watched: there, however new (a clone's .git
#                                                directory, which every git command touches)
#   #s <space> US <dir> US <level> US <from>     each installed space; from: the layer (a space's
#                                                name), or default (no layer states a level)
#   #e <space> US <message>                      its guard is wrong (the guard is skipped there)
#   #d <space> US <message>                      its except names another space's repository
#                                                (left out, the rest of its guard kept)
#   #l <space> US <layer> US <level> US <stands> US <its layer>
#                                                a layer of its cascade tried to loosen the level
#   #u <space> US <id>                           its except: names no repository
#   <common> US <repository> US <space> US <dir> a repository the guard covers
#
# A failed or empty discovery is never cached (anfs-h054w): wsm ls or repo ls failing, or ls
# listing no installed space, is not "no spaces" (planet moving every space while wsm ls saw
# nothing once left the guard covering nothing). The last good cache then stands, said stale
# (AG_DISC, agm guard ls), and the spaces are found again at the next call; with none, the guard
# fails closed: every repository's default branch is refused until wsm answers (_ag_judge). An
# empty ls is believed only when no organisation has a space on disk (nothing to guard), and is
# not cached either.
#
# Skips: $ANFS_AGM_STATE_HOME/skips.jsonl, a JSON line each ({at, space, until, reason, by}; an end:
# {at, space, end: true}). A skip of a space covers its repositories and those of the spaces
# below it whose level is inherited from it or above.

AG_HEAD="#agm guard v3"
AG_US=$'\x1f'
AG_CACHE="$ANFS_AGM_CACHE_HOME/guard.tsv"
AG_SKIPS="$ANFS_AGM_STATE_HOME/skips.jsonl"
AG_SKIP_DEFAULT=3600 AG_SKIP_MAX=86400

# --- where a path is ----------------------------------------------------------------------------

# <dir>'s canonical path into REPLY (itself when it is not a directory)
_ag_canon() {
  local here="$PWD"
  REPLY="$1"
  if cd -P -- "$1" 2>/dev/null; then REPLY="$PWD"; cd -- "$here" || true; fi
}

# Where <path> is, into L_PATH, L_DIR (its nearest directory that exists), L_TOP, L_COMMON (the
# canonical git common directory), L_GITDIR, L_BRANCH ("" detached) and L_DEFAULT; 1 when it is
# in no git repository. One git
_ag_locate() {
  local p="$1" out head line packed=""
  L_PATH="" L_DIR="" L_COMMON="" L_TOP="" L_BRANCH="" L_DEFAULT="" L_GITDIR=""
  [[ "$p" == /* ]] || p="$PWD/$p"
  while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
  p="${p//\/.\//\/}"
  L_PATH="$p" L_DIR="$p"
  while [[ ! -d "$L_DIR" ]]; do
    L_DIR="${L_DIR%/*}"
    [[ -n "$L_DIR" ]] || L_DIR=/
  done
  out=$(git -C "$L_DIR" rev-parse --path-format=absolute --git-common-dir --git-dir --show-toplevel 2>/dev/null) || return 1
  { IFS= read -r L_COMMON; IFS= read -r L_GITDIR; IFS= read -r L_TOP; } <<< "$out"
  [[ -n "$L_TOP" ]] || return 1
  _ag_canon "$L_COMMON"; L_COMMON="$REPLY"
  { IFS= read -r head < "$L_GITDIR/HEAD"; } 2>/dev/null || head=""
  if [[ -z "$head" || "$head" == "ref: refs/heads/.invalid" ]]; then
    head=$(git -C "$L_DIR" symbolic-ref -q HEAD 2>/dev/null) && head="ref: $head" || head=""
  fi
  case "$head" in "ref: refs/heads/"*) L_BRANCH="${head#ref: refs/heads/}" ;; esac
  # the default branch: origin/HEAD, else main, else master (files read; git for a reftable repo)
  if [[ -d "$L_COMMON/reftable" ]]; then
    line=$(git -C "$L_DIR" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null) && L_DEFAULT="${line#refs/remotes/origin/}"
    if [[ -z "$L_DEFAULT" ]]; then
      if git -C "$L_DIR" show-ref -q --verify refs/heads/main 2>/dev/null; then L_DEFAULT=main
      elif git -C "$L_DIR" show-ref -q --verify refs/heads/master 2>/dev/null; then L_DEFAULT=master
      fi
    fi
  else
    { IFS= read -r line < "$L_COMMON/refs/remotes/origin/HEAD"; } 2>/dev/null || line=""
    [[ "$line" != "ref: refs/remotes/origin/"* ]] || L_DEFAULT="${line#ref: refs/remotes/origin/}"
    if [[ -z "$L_DEFAULT" ]]; then
      [[ ! -f "$L_COMMON/packed-refs" ]] || packed=$'\n'$(< "$L_COMMON/packed-refs")$'\n'
      if [[ -f "$L_COMMON/refs/heads/main" || "$packed" == *" refs/heads/main"$'\n'* ]]; then L_DEFAULT=main
      elif [[ -f "$L_COMMON/refs/heads/master" || "$packed" == *" refs/heads/master"$'\n'* ]]; then L_DEFAULT=master
      fi
    fi
  fi
  [[ -n "$L_DEFAULT" ]] || L_DEFAULT=main
}

# --- the cache ----------------------------------------------------------------------------------

# 0 when the cache is there, of this version, and nothing it watches changed
_ag_fresh() {
  local line first=true
  [[ -f "$AG_CACHE" ]] || return 1
  while IFS= read -r line; do
    if $first; then [[ "$line" == "$AG_HEAD" ]] || return 1; first=false; continue; fi
    case "$line" in
      "#w "*) [[ -e "${line#\#w }" && ! "${line#\#w }" -nt "$AG_CACHE" ]] || return 1 ;;
      "#a "*) [[ ! -e "${line#\#a }" ]] || return 1 ;;
      "#x "*) [[ -e "${line#\#x }" ]] || return 1 ;;
      *) return 0 ;;
    esac
  done < "$AG_CACHE"
  ! $first
}

# A string as JSON, into REPLY
_ag_json() {
  local t="$1"
  t="${t//\\/\\\\}" t="${t//\"/\\\"}" t="${t//$'\t'/\\t}" t="${t//$'\r'/\\r}" t="${t//$'\n'/\\n}"
  REPLY="\"$t\""
}

# `wsm ls --space all --json`, once a process, into REPLY (hooks.sh's _ah_spaces reads it too: agm
# check reads both; anfs-jk1v0); [] when it failed or gave no JSON array, and _AGM_WSM_LS_ERR then
# says how (the guard does not take that for no spaces: anfs-h054w). Only the columns agm reads,
# so wsm reads none of the disk's state (each space's skills' links: 3 s of 3.5, jersey anfs-6deiy)
_agm_wsm_spaces_json() {
  local st=0
  if [[ -z "${_AGM_WSM_LS+x}" ]]; then
    _AGM_WSM_LS_ERR=""
    _AGM_WSM_LS=$(wsm ls --space all --json --columns space,id,dir,file,parent,sections,sources </dev/null 2>/dev/null) || st=$?
    if (( st )); then _AGM_WSM_LS_ERR="wsm ls --space all --json failed (exit $st)"
    elif ! jq -e 'type == "array"' <<< "$_AGM_WSM_LS" >/dev/null 2>&1; then _AGM_WSM_LS_ERR="wsm ls --space all --json gave no list"
    fi
    [[ -z "$_AGM_WSM_LS_ERR" ]] || _AGM_WSM_LS='[]'
  fi
  REPLY="$_AGM_WSM_LS"
}

# An organisation's space on disk (a space.yml in its spaces/ or a directory of it), its path
# into REPLY; 1 when none
_ag_spaces_on_disk() {
  local d f
  while IFS=$'\t' read -r _ d; do
    for f in "$d/space.yml" "$d"/*/space.yml; do
      [[ -e "$f" ]] && { REPLY="$f"; return 0; }
    done
  done < <(anfs_spaces_dirs)
  return 1
}

# The cache's content, found from wsm (ls, with each space's sections and sources, and repo ls:
# side by side): printed; 1 when repo ls failed (what is printed then is not to be cached)
_ag_discover() {
  local ls rl line s d f n w lvl from j err ex e id st sdir common tmp pid="" rl_ok=true
  local -A file=() dir=() gj=() stores=() repo_seen=()
  local -a spaces=() watch=() out=()
  if tmp=$(mktemp "${TMPDIR:-/tmp}/agm-rl.XXXXXX" 2>/dev/null); then
    wsm repo ls --space all --json </dev/null >"$tmp" 2>/dev/null &
    pid=$!
  fi
  _agm_wsm_spaces_json; ls="$REPLY"
  if [[ -n "$pid" ]]; then
    wait "$pid" 2>/dev/null || rl_ok=false
    rl=$(< "$tmp"); rm -f -- "$tmp"
  else
    rl=$(wsm repo ls --space all --json </dev/null 2>/dev/null) || rl_ok=false
  fi
  jq -e 'type == "array"' <<< "$rl" >/dev/null 2>&1 || { rl_ok=false rl='[]'; }
  # each space's agm.hooks and dsm.stores (dsm's block), as wsm ls --json gives them (its
  # sections: no space.yml read here, anfs-860hm), and its sources; its file only watched
  while IFS="$AG_US" read -r s d f j; do
    [[ -n "$s" ]] || continue
    [[ -z "$f" ]] || file[$s]="$f"
    gj[$s]="$j"
    if [[ -n "$d" && -d "$d" ]]; then _ag_canon "$d"; dir[$s]="$REPLY"; spaces+=("$s"); fi
  done < <(jq -r '.[]? | [.space // "", .dir // "", .file // "",
      ((.sources // {}) as $src | (.sections // {}) | {"hooks": (.agm | if type == "object" then .hooks else null end),
        "stores": (.dsm | if type == "object" then .stores else null end | if type == "object" then [.[] | select(type == "string")] else [] end)}
        + {"sources": $src} | tojson)] | join("\u001f")' <<< "$ls" 2>/dev/null)
  # every repository id wsm knows (cloned here or not), a source linked in by its path in the space:
  # except's names are checked against them
  while IFS= read -r id; do [[ -z "$id" ]] || repo_seen[$id]=1; done < <(jq -r '.[]? | .repository // empty' <<< "$rl" 2>/dev/null
    jq -r '.[]? | .space as $s | (.sources // {}) | keys[] | $s + "/" + .' <<< "$ls" 2>/dev/null)
  # what the cache is found from
  for w in "$XDG_CONFIG_HOME/anfs/machine.yml" "$XDG_CONFIG_HOME/anfs/organizations" "$XDG_DATA_HOME/anfs/sources" \
           "$(anfs_root data.organizations; printf '%s' "$REPLY")"; do
    watch+=("$w")
  done
  # each organisation's spaces/ (a space installed or taken away there)
  while IFS=$'\t' read -r _ w; do watch+=("$w"); done < <(anfs_spaces_dirs)
  for s in "${!file[@]}"; do watch+=("${file[$s]}"); done
  for s in "${spaces[@]}"; do watch+=("${dir[$s]}"); done
  watch+=("$ANFS_AGM_CONFIG_HOME/hooks.yml" "$ANFS_AGM_CONFIG_HOME/hooks.local.yml" "$ANFS_AGM_CONFIG_HOME/hooks.override.yml")
  # agm's shipped hooks.yml in the package root too (anfs_conf_dirs: the home's first)
  anfs_conf_dirs agm
  [[ ${#ANFS_CONF_DIRS[@]} -lt 2 ]] || watch+=("${ANFS_CONF_DIRS[1]}/hooks.yml")
  declare -F _ah_merge >/dev/null || source "$ANFS_AGM_LIB_HOME/hooks.sh"
  # the raw hooks of a space, from what was read above
  _ag_hooks_of() { [[ -n "${gj[$1]:-}" ]] || return 1; REPLY=$(jq -c '.hooks' <<< "${gj[$1]}" 2>/dev/null) || REPLY=null; }
  for s in "${spaces[@]}"; do
    local sj
    sj="${gj[$s]:-}"; [[ -n "$sj" ]] || sj='{}'
    # the before-edit hook's guard, in the hooks' cascade (hooks.sh)
    _ah_merge "$s" _ag_hooks_of
    # what is wrong with its guard (the rest of its hooks: agm hook show's)
    while IFS= read -r e; do
      case "$e" in
        "agm.hooks.before-edit.guard.except: "*"governs its own; it goes in "*"'s space.yml") out+=("#d $s$AG_US$e") ;;
        "agm.hooks: "*|"agm.hooks.before-edit"*) out+=("#e $s$AG_US$e") ;;
      esac
    done <<< "$AH_ERRS"
    # a layer that tried to loosen the level (a policy: not applied)
    for e in "${ANFS_LAYERS_LOOSE[@]}"; do
      [[ "${e%%"$AG_US"*}" == .before-edit.guard.level ]] || continue
      e="${e#*"$AG_US"}"
      out+=("#l $s$AG_US${e//\"/}")
    done
    lvl=off from=default
    if anfs_layers_get .before-edit && [[ "$REPLY" == '"off"' ]]; then lvl=off from="$_ANFS_LAYERS_FROM"
    elif anfs_layers_get .before-edit.guard.level; then lvl="${REPLY//\"/}" from="$_ANFS_LAYERS_FROM"
    fi
    out+=("#s $s$AG_US${dir[$s]}$AG_US$lvl$AG_US$from")
    local -A exc=()
    if anfs_layers_get .before-edit.guard.except; then
      while IFS= read -r e; do [[ -z "$e" ]] || exc[$e]=1; done < <(jq -r '.[]?' <<< "$REPLY" 2>/dev/null)
    fi
    # except's names this space states that name no repository
    while IFS= read -r e; do
      [[ -n "$e" ]] || continue
      [[ -n "${repo_seen[$e]:-}" ]] || out+=("#u $s$AG_US$e")
    done < <(jq -r --arg sp "$s" '.hooks."before-edit".guard? | if type == "object" then (.except // []) else [] end | if type == "array" then .[] | select(type == "string") | if test("/") | not then $sp + "/" + . elif startswith($sp + "/") and (.[($sp | length) + 1:] | test("/") | not) then . else empty end else empty end' <<< "$sj" 2>/dev/null)
    stores[$s]=$(jq -r '.stores[]?' <<< "$sj" 2>/dev/null | paste -sd' ' -)
    # its repositories (repo ls's, a source: entry left to ls's sources) and the sources it works on
    # (their clones, linked into the space or not yet): cloned here, not a store, not left out
    while IFS="$AG_US" read -r id n d; do
      [[ -n "$id" && -n "$d" ]] || continue
      [[ " ${stores[$s]} " != *" $n "* && -z "${exc[$id]:-}" ]] || continue
      # a clone that comes or goes: its .git (not the directory: it changes as work is done)
      watch+=("$d/.git")
      [[ -d "$d" ]] || continue
      common=$(git -C "$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || continue
      _ag_canon "$common"; common="$REPLY"
      _ag_canon "$d"
      out+=("$common$AG_US$id$AG_US$s$AG_US$REPLY")
    done < <(jq -r --arg sp "$s" '.[]? | select(.space == $sp and (.source // "") == "") | [.repository // "", .name // "", .dir // ""] | join("\u001f")' <<< "$rl" 2>/dev/null
      jq -r --arg sp "$s" '(.sources // {}) | to_entries[] | [$sp + "/" + .key, .value.name // "", .value.dir // ""] | join("\u001f")' <<< "$sj" 2>/dev/null)
    unset exc
  done
  printf '%s\n' "$AG_HEAD"
  for w in "${watch[@]}"; do
    [[ -n "$w" ]] || continue
    # a .git directory: only that it is there (git touches it on every command: the cache would
    # never be fresh in a repository being worked in; anfs-jk1v0); a worktree's .git file as any
    if [[ "$w" == */.git && -d "$w" ]]; then printf '#x %s\n' "$w"
    elif [[ -e "$w" ]]; then printf '#w %s\n' "$w"; else printf '#a %s\n' "$w"; fi
  done
  [[ ${#out[@]} -eq 0 ]] || printf '%s\n' "${out[@]}"
  $rl_ok
}

# The cache read (found again first when stale): AG_SP_NAME, AG_SP_DIR, AG_SP_LEVEL, AG_SP_FROM
# (AG_SP_AT[<space>]: its index), AG_ERR[<space>] and AG_DELEG[<space>] (RS-joined),
# AG_LOOSE[<space>] (RS-joined: layer US level US stands US its layer), AG_UNRES[<space>]
# (space-joined), AG_R_COMMON, AG_R_ID, AG_R_SPACE, AG_R_DIR; AG_DISC how the spaces were found
# (ok; stale: discovery failed, the last good cache read; failed: it failed and there is none),
# AG_DISC_WHY what failed
declare -ga AG_SP_NAME=() AG_SP_DIR=() AG_SP_LEVEL=() AG_SP_FROM=() AG_R_COMMON=() AG_R_ID=() AG_R_SPACE=() AG_R_DIR=()
declare -gA AG_SP_AT=() AG_ERR=() AG_DELEG=() AG_LOOSE=() AG_UNRES=()
_AG_LOADED=false AG_DISC=ok AG_DISC_WHY=""
_ag_load() {
  local lines="" src="" line a b c d fd why="" keep=true
  $_AG_LOADED && return 0
  _AG_LOADED=true
  if _ag_fresh; then
    src="$AG_CACHE"
  else
    # wsm's spaces read here, so the fork has them and hooks.sh's _ah_spaces reads them again
    _agm_wsm_spaces_json
    why="${_AGM_WSM_LS_ERR:-}"
    lines=$(_ag_discover) || [[ -n "$why" ]] || why="wsm repo ls --space all --json failed"
    # no installed space: believed (not cached) only when none is on disk and none was found before
    if [[ -z "$why" && "$lines" != *$'\n#s '* ]]; then
      keep=false
      if _ag_spaces_on_disk; then why="wsm ls lists no installed space, but $REPLY is there"
      elif [[ -f "$AG_CACHE" ]]; then why="wsm ls lists no installed space"
      fi
    fi
    if [[ -n "$why" ]]; then
      AG_DISC_WHY="$why" lines=""
      if { IFS= read -r line < "$AG_CACHE"; } 2>/dev/null && [[ "$line" == "$AG_HEAD" ]]; then AG_DISC=stale src="$AG_CACHE"
      else AG_DISC=failed
      fi
    elif $keep && mkdir -p -- "${AG_CACHE%/*}" 2>/dev/null && printf '%s\n' "$lines" > "$AG_CACHE.$$" 2>/dev/null &&
       mv -f -- "$AG_CACHE.$$" "$AG_CACHE" 2>/dev/null; then
      src="$AG_CACHE"
    else
      rm -f -- "$AG_CACHE.$$" 2>/dev/null || true
    fi
  fi
  if [[ -n "$src" ]]; then exec {fd}< "$src"; else exec {fd}<<< "$lines"; fi
  while IFS= read -r -u "$fd" line; do
    case "$line" in
      "#s "*) IFS="$AG_US" read -r a b c d <<< "${line#\#s }"
              AG_SP_AT[$a]=${#AG_SP_NAME[@]}
              AG_SP_NAME+=("$a") AG_SP_DIR+=("$b") AG_SP_LEVEL+=("$c") AG_SP_FROM+=("$d") ;;
      "#e "*) a="${line#\#e }"; b="${a#*"$AG_US"}"; a="${a%%"$AG_US"*}"; AG_ERR[$a]+="${AG_ERR[$a]:+$'\x1e'}$b" ;;
      "#d "*) a="${line#\#d }"; b="${a#*"$AG_US"}"; a="${a%%"$AG_US"*}"; AG_DELEG[$a]+="${AG_DELEG[$a]:+$'\x1e'}$b" ;;
      "#l "*) a="${line#\#l }"; b="${a#*"$AG_US"}"; a="${a%%"$AG_US"*}"; AG_LOOSE[$a]+="${AG_LOOSE[$a]:+$'\x1e'}$b" ;;
      "#u "*) a="${line#\#u }"; b="${a#*"$AG_US"}"; a="${a%%"$AG_US"*}"; AG_UNRES[$a]+="${AG_UNRES[$a]:+ }$b" ;;
      "#"*|"") ;;
      *) IFS="$AG_US" read -r a b c d <<< "$line"
         AG_R_COMMON+=("$a") AG_R_ID+=("$b") AG_R_SPACE+=("$c") AG_R_DIR+=("$d") ;;
    esac
  done
  exec {fd}<&-
}

# --- levels and skips ---------------------------------------------------------------------------

# Space <s>'s level in effect here into REPLY, and its layer into AG_FROM (a space, default, or
# ANFS_AGM_GUARD_LEVEL): this machine's ANFS_AGM_GUARD_LEVEL (<space>=<level> for one space, a bare level for
# every governed one, words separated by spaces or commas) over the cascade's; 1 when no space <s>
_ag_level() {
  local s="$1" i w all="" one=""
  [[ -n "${AG_SP_AT[$s]+x}" ]] || return 1
  i="${AG_SP_AT[$s]}"
  REPLY="${AG_SP_LEVEL[$i]}" AG_FROM="${AG_SP_FROM[$i]}"
  # the machine's hooks off (hooks.sh: ANFS_AGM_HOOKS=off, ANFS_AGM_HOOKS_OFF naming before-edit)
  if [[ "$AG_FROM" != default ]]; then
    if [[ "${ANFS_AGM_HOOKS:-on}" == off ]]; then REPLY=off AG_FROM=ANFS_AGM_HOOKS
    elif [[ " ${ANFS_AGM_HOOKS_OFF:-} " == *" before-edit "* || " ${ANFS_AGM_HOOKS_OFF:-} " == *",before-edit"* || " ${ANFS_AGM_HOOKS_OFF:-} " == *"before-edit,"* ]]; then REPLY=off AG_FROM=ANFS_AGM_HOOKS_OFF
    fi
  fi
  [[ -n "${ANFS_AGM_GUARD_LEVEL:-}" ]] || return 0
  for w in ${ANFS_AGM_GUARD_LEVEL//,/ }; do
    case "$w" in
      block|warn|off) all="$w" ;;
      "$s="block|"$s="warn|"$s="off) one="${w#*=}" ;;
    esac
  done
  if [[ -n "$one" ]]; then REPLY="$one" AG_FROM=ANFS_AGM_GUARD_LEVEL
  elif [[ -n "$all" && "$AG_FROM" != default ]]; then REPLY="$all" AG_FROM=ANFS_AGM_GUARD_LEVEL
  fi
}

# now (_AGM_NOW: tests only) into REPLY
_ag_now() { REPLY="${_AGM_NOW:-$EPOCHSECONDS}"; }
_ag_iso() { REPLY=$(TZ=UTC printf '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"); }

# A string field of one of our JSON lines into REPLY; 1 when none
_ag_jstr() {
  local re='"'"$1"'":"(([^"\\]|\\.)*)"' v
  REPLY=""
  [[ "$2" =~ $re ]] || return 1
  v="${BASH_REMATCH[1]}"
  v="${v//\\\\/$'\x01'}" v="${v//\\\"/\"}" v="${v//\\n/$'\n'}" v="${v//\\t/$'\t'}"
  REPLY="${v//$'\x01'/\\}"
}

# The skips' records, oldest first: S_AT S_SPACE S_UNTIL S_REASON S_BY S_END (true: an end)
declare -ga S_AT=() S_SPACE=() S_UNTIL=() S_REASON=() S_BY=() S_END=()
_ag_skips_load() {
  local line i=0
  S_AT=() S_SPACE=() S_UNTIL=() S_REASON=() S_BY=() S_END=()
  [[ -f "$AG_SKIPS" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    _ag_jstr space "$line" || continue
    S_SPACE[i]="$REPLY"
    _ag_jstr at "$line" || true; S_AT[i]="$REPLY"
    _ag_jstr until "$line" || true; S_UNTIL[i]="$REPLY"
    _ag_jstr reason "$line" || true; S_REASON[i]="$REPLY"
    _ag_jstr by "$line" || true; S_BY[i]="$REPLY"
    if [[ "$line" == *'"end":true'* ]]; then S_END[i]=true; else S_END[i]=false; fi
    i=$(( i + 1 ))
  done < "$AG_SKIPS"
}

# Skip record <i>'s state at <now ISO> into REPLY: live, ended or expired
_ag_skip_state() {
  local i="$1" now="$2" j
  for (( j = i + 1; j < ${#S_AT[@]}; j++ )); do
    if [[ "${S_END[$j]}" == true && "${S_SPACE[$j]}" == "${S_SPACE[$i]}" && ! "${S_AT[$j]}" > "${S_UNTIL[$i]}" ]]; then
      REPLY=ended; return 0
    fi
  done
  if [[ "${S_UNTIL[$i]}" > "$now" ]]; then REPLY=live; else REPLY=expired; fi
}

# The live skip that covers space <s> (its level from layer <from>), its record's index into
# REPLY; 1 when none. A skip of <s>, or of a space above it whose level <s> inherits (from is that
# space or above it)
_ag_skip_live() {
  local s="$1" from="${2:-}" i now t
  _ag_skips_load
  _ag_now; _ag_iso "$REPLY"; now="$REPLY"
  for (( i = ${#S_AT[@]} - 1; i >= 0; i-- )); do
    [[ "${S_END[$i]}" == false ]] || continue
    t="${S_SPACE[$i]}"
    if [[ "$t" != "$s" ]]; then
      [[ "$s" == "$t/"* ]] || continue
      [[ -n "$from" && ( "$from" == "$t" || "$t" == "$from/"* ) ]] || continue
    fi
    _ag_skip_state "$i" "$now"
    [[ "$REPLY" == live ]] && { REPLY="$i"; return 0; }
  done
  return 1
}

# --- the verdict --------------------------------------------------------------------------------

# Judge <path>: V_VERDICT (not governed, allowed, warn, block), V_REASON, V_SPACE, V_REPO, V_LEVEL,
# V_SKIP (a live skip's record index, or ""), and L_* (_ag_locate)
_ag_judge() {
  local i r=""
  V_VERDICT="not governed" V_REASON="" V_SPACE="" V_REPO="" V_LEVEL="" V_SKIP=""
  if ! _ag_locate "$1"; then V_REASON="not in a git repository"; return 0; fi
  _ag_load
  [[ "$AG_DISC" != failed ]] || { _ag_judge_blind; return 0; }
  for i in "${!AG_R_COMMON[@]}"; do
    [[ "${AG_R_COMMON[$i]}" == "$L_COMMON" ]] && { r="$i"; break; }
  done
  if [[ -z "$r" ]]; then V_REASON="not in a repository any space's guard covers"; return 0; fi
  V_SPACE="${AG_R_SPACE[$r]}" V_REPO="${AG_R_ID[$r]}"
  _ag_level "$V_SPACE" || { V_REASON="not in a repository any space's guard covers"; return 0; }
  V_LEVEL="$REPLY"
  local from="$AG_FROM"
  if [[ "$from" == default ]]; then
    V_REASON="no guard is stated for the space $V_SPACE or above it"; V_LEVEL=""; return 0
  fi
  if [[ -n "${AG_ERR[$V_SPACE]:-}" ]]; then
    V_VERDICT=allowed V_REASON="the space $V_SPACE's guard (agm.hooks.before-edit) is wrong, so it is skipped (agm guard show $V_SPACE)"; return 0
  fi
  if [[ -z "$L_BRANCH" ]]; then V_VERDICT=allowed V_REASON="a detached HEAD, not the default branch ($L_DEFAULT)"; return 0; fi
  if [[ "$L_BRANCH" != "$L_DEFAULT" ]]; then V_VERDICT=allowed V_REASON="on branch $L_BRANCH, not the default branch ($L_DEFAULT)"; return 0; fi
  if [[ "$V_LEVEL" == off ]]; then
    V_VERDICT=allowed V_REASON="on the default branch ($L_DEFAULT), but the space $V_SPACE's guard is off here (level off)"; return 0
  fi
  if _ag_skip_live "$V_SPACE" "$from"; then
    V_SKIP="$REPLY" V_VERDICT=allowed
    V_REASON="on the default branch ($L_DEFAULT), let through by the person's skip of ${S_SPACE[$V_SKIP]} until ${S_UNTIL[$V_SKIP]} (\"${S_REASON[$V_SKIP]}\", by ${S_BY[$V_SKIP]})"
    return 0
  fi
  V_VERDICT="$V_LEVEL"
  V_REASON="on the default branch ($L_DEFAULT) of $V_REPO, which the space $V_SPACE's guard covers: work on a branch"
}

# _ag_judge with no spaces known (AG_DISC failed): fail closed, every repository's default branch
# refused (the machine's overrides still the person's escape: ANFS_AGM_HOOKS, ANFS_AGM_HOOKS_OFF, a bare
# ANFS_AGM_GUARD_LEVEL); a branch or a detached HEAD allowed, as anywhere
_ag_judge_blind() {
  local w lvl=block from="no discovery" off="${ANFS_AGM_HOOKS_OFF:-}" all="${ANFS_AGM_GUARD_LEVEL:-}"
  if [[ -z "$L_BRANCH" ]]; then V_VERDICT=allowed V_REASON="a detached HEAD, not the default branch ($L_DEFAULT)"; return 0; fi
  if [[ "$L_BRANCH" != "$L_DEFAULT" ]]; then V_VERDICT=allowed V_REASON="on branch $L_BRANCH, not the default branch ($L_DEFAULT)"; return 0; fi
  if [[ "${ANFS_AGM_HOOKS:-on}" == off ]]; then lvl=off from=ANFS_AGM_HOOKS
  elif [[ " ${off//,/ } " == *" before-edit "* ]]; then lvl=off from=ANFS_AGM_HOOKS_OFF
  fi
  for w in ${all//,/ }; do
    case "$w" in block|warn|off) lvl="$w" from=ANFS_AGM_GUARD_LEVEL ;; esac
  done
  AG_FROM="$from" V_LEVEL="$lvl"
  if [[ "$lvl" == off ]]; then
    V_VERDICT=allowed V_REASON="on the default branch ($L_DEFAULT); the guard cannot tell which repositories it covers ($AG_DISC_WHY), and $from turns it off here"; return 0
  fi
  V_VERDICT="$lvl"
  V_REASON="on the default branch ($L_DEFAULT), and the guard cannot tell which repositories it covers: $AG_DISC_WHY, and no earlier discovery is cached (agm guard ls): work on a branch"
}

# agm guard check's output for <path>: a line, or --json's object (json true|false); 1 on block
_ag_check() {
  local path="$1" json="$2"
  _ag_judge "$path"
  if [[ "$json" == true ]]; then
    _ag_verdict_json; printf '%s\n' "$REPLY"
  else
    case "$V_VERDICT" in
      "not governed") ;;
      *) printf '%s: %s: %s\n' "$V_VERDICT" "$L_PATH" "$V_REASON" ;;
    esac
  fi
  [[ "$V_VERDICT" != block ]]
}

# The verdict _ag_judge reached, as agm guard check --json's object, into REPLY
_ag_verdict_json() {
  local j k v
  j="{"
  _ag_json "$L_PATH"; j+="\"path\":$REPLY"
  for k in space repo branch default level; do
    case "$k" in
      space) v="$V_SPACE" ;; repo) v="$V_REPO" ;; branch) v="$L_BRANCH" ;; default) v="$L_DEFAULT" ;; level) v="$V_LEVEL" ;;
    esac
    if [[ -n "$v" ]]; then _ag_json "$v"; j+=",\"$k\":$REPLY"; else j+=",\"$k\":null"; fi
  done
  _ag_json "$V_VERDICT"; j+=",\"verdict\":$REPLY"
  _ag_json "$V_REASON"; j+=",\"reason\":$REPLY"
  if [[ -n "$V_SKIP" ]]; then
    _ag_json "${S_UNTIL[$V_SKIP]}"; local u="$REPLY"
    _ag_json "${S_REASON[$V_SKIP]}"; local rs="$REPLY"
    _ag_json "${S_BY[$V_SKIP]}"; local b="$REPLY"
    _ag_json "${S_SPACE[$V_SKIP]}"
    j+=",\"skip\":{\"space\":$REPLY,\"until\":$u,\"reason\":$rs,\"by\":$b}"
  else
    j+=",\"skip\":null"
  fi
  REPLY="$j}"
}

# agm hook run before-edit -- <path> (the hot path: the guard is before-edit's only action): the
# runner's object, the guard's verdict in it; a line on block or warn without json. 1 on block
_ag_before_edit() {
  local path="$1" json="$2" g dec=none text="" st=ok from
  AG_FROM=""
  _ag_judge "$path"
  _ag_verdict_json; g="$REPLY"
  case "$V_VERDICT" in
    block) dec=deny text="agm guard: this change is blocked: $L_PATH is $V_REASON (or a job's worktree). Do not ask for a skip: tell the person, who decides." ;;
    warn) dec=note text="agm guard: warning: $L_PATH is $V_REASON. The space's level is warn: the change is not stopped, but it is against how the space works; say so to the person." ;;
    allowed) [[ -z "$V_SKIP" ]] || { dec=note text="agm guard: $L_PATH is $V_REASON. This is the person's exception, not the space's way of working."; } ;;
  esac
  from="${AG_FROM:-}"
  [[ "$V_VERDICT" != "not governed" ]] || { st=off from=""; }
  if [[ "$json" == true ]]; then
    local j="{\"event\":\"before-edit\""
    if [[ -n "$V_SPACE" ]]; then _ag_json "$V_SPACE"; j+=",\"space\":$REPLY"; else j+=",\"space\":null"; fi
    _ag_json "$dec"; j+=",\"decision\":$REPLY"
    _ag_json "$V_REASON"; j+=",\"reason\":$REPLY"
    _ag_json "$text"; j+=",\"text\":$REPLY"
    _ag_json "$from"; local f="$REPLY"
    _ag_json "$V_VERDICT"
    j+=",\"actions\":[{\"action\":\"guard\",\"from\":$f,\"status\":\"$st\",\"detail\":$REPLY}],\"guard\":$g}"
    printf '%s\n' "$j"
  elif [[ -n "$text" ]]; then
    printf '%s\n' "$text"
  fi
  [[ "$V_VERDICT" != block ]]
}
