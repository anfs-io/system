#!/usr/bin/env bash
# agm's lifecycle hooks (anfs-1msga, "Lifecycle hooks, declared in space.yml"): what runs at each
# point of an agent's session, declared, not coded. Sourced by bin/agm (agm hook list|show|run,
# agm installation validate) and by guard.sh's discovery (the guard is the before-edit hook's guard
# action).
#
# space.yml:
#
#   agm:
#     hooks:
#       start: {read: [CONTEXT.md, {run: wim list --state ready}], limit: 8k}
#       idle: {deliver: wake}
#       waiting: {notify: person}
#       before-edit: {guard: block}       or {guard: {level: block, except: [events]}}
#       stop: {run: [dsm context show]}
#
# The events (one vocabulary: agm's session-host contract, anfs-zx2g6, and the
# in-turn events the harnesses' adapters translate):
#   start         the session started (or restarted); its text goes into the session
#   idle          a turn ended
#   waiting       blocked on the person
#   before-edit   inside a turn, before a file is changed: the harnesses' adapters only
#   stop          the session finished
# The actions:
#   read     files (relative to the space's directory; ~ the home) and {run: <command>}: the
#            text they give, added to the session, within the event's limit
#   run      commands, a word list each (no shell): an anfs tool's command whose grant is read
#            (`<tool> __grant`); any other is refused
#   deliver  what the session is woken with (wake: the space's events): the harness adapter's
#   notify   who is told (person): the session host's or anfsd's
#   guard    block | warn | off, or {level, except}: agm guard (agm help guard); before-edit only
# limit: the most text an event adds (a size: 8000, 8k, 1m; default ANFS_AGM_HOOK_LIMIT, 8k). Each run
# has the rest of the event's time (ANFS_AGM_HOOK_TIMEOUT seconds, default 10). An event is turned off
# with `<event>: off`.
#
# The cascade (five layers, lowest first, merged by lib/anfs/layers.sh, each value with the layer
# that said it): the machine's defaults ($ANFS_AGM_CONFIG_HOME/hooks.yml, agm's package's: start reads
# the space's context, dsm context show's; then hooks.local.yml, this machine's own; the events' map), the
# organisation (its root space's space.yml), each ancestor, the space, the machine's overrides
# ($ANFS_AGM_CONFIG_HOME/hooks.override.yml; then ANFS_AGM_HOOKS=off: every event off; ANFS_AGM_HOOKS_OFF="<event>
# ...": those off; ANFS_AGM_GUARD_LEVEL: the guard's level, the hot path's, guard.sh). A list overrides
# the one below it, but the guard's except, a union. A subspace inherits everything it does not
# state; a policy (lib/anfs/policies: the guard's level) it may tighten and never loosen
# (anfs-r43pk): a looser level than a space above states is not applied (ANFS_LAYERS_LOOSE says the
# try), the machine's defaults bind no space, its overrides are the person's escape over them all.
# A space names only its own repositories in except (a bare name): an id of another space's is left
# out and said (AH_DELEGATED), for that space governs its own (delegate).
#
# The runner (agm hook run <event>, the one interface every caller uses: the harnesses' adapters,
# the session host's, a space's own): it resolves the space (--space, else --dir's or the current
# directory's), merges its hooks, runs the event's actions in the order above, checks each run's
# grant and the event's time and size, and answers one object:
#   {event, space, dir, decision, reason, text, actions: [{action, from, status, detail}]}
# decision: deny (before-edit's guard blocks), note (text for the agent: a warning, a skip) or
# none; status: ok, refused (a grant), failed, truncated (past the limit), unsupported (deliver,
# notify: not the runner's), off.

AH_EVENTS="start idle waiting before-edit stop"
AH_ACTIONS="read run deliver notify guard"
AH_LIMIT_DEFAULT=8192

# The jq that makes one layer's hooks (the agm.hooks map as JSON, $sp the stating space) the
# shape that is merged: each event a map of its actions (or "off"; before-edit's off is its guard's
# level off, so the policy has one path), guard {level, except} with except's names made repository
# ids (the stating space's own only); what is wrong dropped (said by AH_JQ_ERR)
# shellcheck disable=SC2016 # jq's own $variables
AH_JQ_NORM='def words: if type == "string" then [.] elif type == "array" then [.[] | select(type == "string" or (type == "object" and (.run | type) == "string"))] else [] end;
  def runs: words | map(if type == "object" then .run else . end);
  def lvl: if type == "string" and IN("block", "warn", "off") then . else null end;
  def own: startswith($sp + "/") and (.[($sp | length) + 1:] | test("/") | not);
  if type != "object" then {} else
  with_entries(select(.key | IN("start", "idle", "waiting", "before-edit", "stop")) |
    .key as $e |
    .value |= (if (. == "off" or . == false) and $e == "before-edit" then {guard: {level: "off"}}
      elif . == "off" or . == false then "off"
      elif type != "object" then empty
      else with_entries(select(.key | IN("read", "run", "deliver", "notify", "guard", "limit")))
        | (if has("read") then .read |= (words | map(if type == "object" then {run} else . end)) else . end)
        | (if has("run") then .run |= runs else . end)
        | (if has("deliver") then .deliver |= words else . end)
        | (if has("notify") then .notify |= words else . end)
        | (if has("guard") and $e == "before-edit" then
            .guard |= (if type == "object" then
                ({} + (if (.level | lvl) then {level} else {} end)
                    + (if (.except | type) == "array" then {except: [.except[] | select(type == "string") | if test("/") | not then $sp + "/" + . elif $sp == "" or own then . else empty end]} else {} end))
              elif lvl then {level: .} else {} end)
          else del(.guard) end)
        | (if $e == "before-edit" then with_entries(select(.key | IN("guard", "limit"))) else . end)
        | (if has("limit") and ((.limit | tostring) | test("^[0-9]+[kKmM]?$") | not) then del(.limit) else . end)
      end)) end'

# What is wrong with one layer's hooks ($sp the stating space), a line each. An except that names
# another space's repository is left out, the rest of the guard kept: its line starts
# "agm.hooks.before-edit.guard.except: " and ends "<space>'s space.yml" (guard.sh tells it so
# from a wrong guard, which is skipped)
# shellcheck disable=SC2016
AH_JQ_ERR='def where: "agm.hooks.\(.)";
  def own: startswith($sp + "/") and (.[($sp | length) + 1:] | test("/") | not);
  def whose: sub("/[^/]*$"; "");
  if . == null then empty
  elif type != "object" then "agm.hooks: a map of events (start, idle, waiting, before-edit, stop), not \(type)"
  else to_entries[] | .key as $e | .value as $v |
    if ($e | IN("start", "idle", "waiting", "before-edit", "stop") | not) then "\($e | where): not an event (start, idle, waiting, before-edit, stop)"
    elif $v == "off" or $v == false or $v == null then empty
    elif ($v | type) != "object" then "\($e | where): a map of actions, or off"
    else ($v | to_entries[] | .key as $a | .value as $x |
      if ($a | IN("read", "run", "deliver", "notify", "guard", "limit") | not) then "\($e | where).\($a): not an action (read, run, deliver, notify, guard)"
      elif $a == "guard" and $e != "before-edit" then "\($e | where).guard: the guard is before-edit'"'"'s"
      elif $e == "before-edit" and ($a | IN("guard", "limit") | not) then "\($e | where).\($a): before-edit runs inside a turn: guard only"
      elif $a == "guard" then
        (if ($x | type) == "string" then (if ($x | IN("block", "warn", "off")) then empty else "\($e | where).guard: \($x) is not block, warn or off" end)
         elif ($x | type) == "object" then
           ((if $x.level == null or ($x.level | IN("block", "warn", "off")) then empty else "\($e | where).guard.level: \($x.level | tostring) is not block, warn or off" end),
            (if $x.except == null or ($x.except | type) == "array" then empty else "\($e | where).guard.except: not a list of names" end),
            (if ($x.except | type) == "array" and $sp != "" then ($x.except[] | select(type == "string" and test("/") and (own | not)) |
              "\($e | where).guard.except: \(.) is the \(if startswith($sp + "/") then "child space" else "space" end) \(whose)\u0027s repository, not \($sp)\u0027s: a space names only its own repositories (a bare name) and \(whose) governs its own; it goes in \(whose)\u0027s space.yml") else empty end))
         else "\($e | where).guard: block, warn, off or {level, except}" end)
      elif $a == "limit" then (if ($x | tostring | test("^[0-9]+[kKmM]?$")) then empty else "\($e | where).limit: \($x | tostring) is not a size (8000, 8k, 1m)" end)
      elif $a == "run" then
        (if ($x | type) == "string" then empty elif ($x | type) == "array" then ($x[] | select((type == "string" or (type == "object" and (.run | type) == "string")) | not) | "\($e | where).run: an item is not a command") else "\($e | where).run: a command or a list of them" end)
      elif $a == "read" then
        (if ($x | type) == "string" then empty elif ($x | type) == "array" then ($x[] | select((type == "string" or (type == "object" and (.run | type) == "string")) | not) | "\($e | where).read: an item is not a file or {run: <command>}") else "\($e | where).read: a file, {run: <command>} or a list of them" end)
      else (if ($x | type) == "string" or (($x | type) == "array" and all($x[]; type == "string")) then empty else "\($e | where).\($a): a name or a list of names" end) end)
    end end'

# The installed spaces from wsm, once: AH_FILE[<space>] (its space.yml), AH_DIR[<space>] and
# AH_RAW[<space>] (its agm.hooks as JSON, null: none), from wsm ls --json's sections: agm reads
# no space.yml itself (anfs-860hm)
declare -gA AH_FILE=() AH_DIR=() AH_RAW=()
AH_SPACES_READ=false
_ah_spaces() {
  local s d f h
  $AH_SPACES_READ && return 0
  AH_SPACES_READ=true
  while IFS=$'\x1f' read -r s d f h; do
    [[ -n "$s" ]] || continue
    [[ -z "$f" ]] || AH_FILE[$s]="$f"
    [[ -z "$d" ]] || AH_DIR[$s]="$d"
    AH_RAW[$s]="${h:-null}"
  done < <(_agm_wsm_spaces_json; jq -r '.[]? | [.space // "", .dir // "", .file // "",
      ((.sections // {}).agm | if type == "object" then .hooks else null end | tojson)] | join("\u001f")' <<< "$REPLY" 2>/dev/null)
}

# `wsm ls --space all --json`, once a process (guard.sh's, when it is not sourced: the same, its
# columns and its failure said in _AGM_WSM_LS_ERR)
declare -F _agm_wsm_spaces_json >/dev/null || _agm_wsm_spaces_json() {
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

# A file of the machine's (hooks.yml, hooks.override.yml: the events' map itself) as JSON, into
# REPLY, and its path into AH_MFILE: agm's config directory's, else the package root's (core's
# anfs_conf_file: agm's package ships hooks.yml, which a machine set up with a root has there)
_ah_machine_file() {
  anfs_conf_file agm "$1"; AH_MFILE="$REPLY"
  REPLY=null
  [[ -f "$AH_MFILE" ]] || return 0
  REPLY=$(yq -o=json -I=0 '. // null' "$AH_MFILE" 2>/dev/null) || REPLY=null
}

# The space's hooks merged (anfs_layers_*: anfs_layers_get .start.read, anfs_layers_yaml):
# <space> [<raw json of a space>]: the raw JSON per space comes from <lookup>, a function given
# a space that sets REPLY (default: its space.yml's, through wsm); AH_ERRS: the space's own
# errors, a line each
_ah_merge() {
  local s="$1" lookup="${2:-_ah_lookup}" n acc part j e AH_MFILE=""
  local -a parts=() chain=()
  declare -F anfs_layers_reset >/dev/null || source "$_ANFS_LIB_DIR/layers.sh"
  anfs_layers_reset
  anfs_layers_rule .before-edit.guard.except union
  # the policies (lib/anfs/policies: the guard's level), tightened only down the spaces
  anfs_layers_policies .agm.hooks
  AH_ERRS=""
  _ah_machine_file hooks.yml
  if [[ "$REPLY" != null ]]; then
    j=$(jq -c --arg sp "" "$AH_JQ_NORM" <<< "$REPLY" 2>/dev/null) || j='{}'
    anfs_layers_add machine-default --json "$j" --file "$AH_MFILE" --label "machine default (hooks.yml)" --default
  fi
  _ah_machine_file hooks.local.yml
  if [[ "$REPLY" != null ]]; then
    j=$(jq -c --arg sp "" "$AH_JQ_NORM" <<< "$REPLY" 2>/dev/null) || j='{}'
    anfs_layers_add machine-local --json "$j" --file "$AH_MFILE" --label "machine default (hooks.local.yml)" --default
  fi
  IFS=/ read -ra parts <<< "$s"
  for part in "${parts[@]}"; do acc="${acc:+$acc/}$part"; chain+=("$acc"); done
  for n in "${chain[@]}"; do
    "$lookup" "$n" || continue
    [[ "$REPLY" != null && -n "$REPLY" ]] || continue
    if [[ "$n" == "$s" ]]; then
      e=$(jq -r --arg sp "$n" "$AH_JQ_ERR" <<< "$REPLY" 2>/dev/null) || e=""
      AH_ERRS="$e"
    fi
    j=$(jq -c --arg sp "$n" "$AH_JQ_NORM" <<< "$REPLY" 2>/dev/null) || j='{}'
    anfs_layers_add "$n" --json "$j"
  done
  _ah_machine_file hooks.override.yml
  if [[ "$REPLY" != null ]]; then
    j=$(jq -c --arg sp "" "$AH_JQ_NORM" <<< "$REPLY" 2>/dev/null) || j='{}'
    anfs_layers_add machine-override --json "$j" --file "$AH_MFILE" --label "machine override (hooks.override.yml)" --override
  fi
  # the environment's overrides: every event off, some off
  local off="" ev
  if [[ "${ANFS_AGM_HOOKS:-on}" == off ]]; then off="$AH_EVENTS"; else off="${ANFS_AGM_HOOKS_OFF:-}"; fi
  if [[ -n "${off//[[:space:],]/}" ]]; then
    j="{"
    for ev in ${off//,/ }; do [[ " $AH_EVENTS " != *" $ev "* ]] || j+="\"$ev\":\"off\","; done
    j="${j%,}}"
    [[ "$j" == "{}" ]] || anfs_layers_add env --json "$j" --label "$( [[ "${ANFS_AGM_HOOKS:-on}" == off ]] && echo ANFS_AGM_HOOKS=off || echo ANFS_AGM_HOOKS_OFF)" --override
  fi
  anfs_layers_merge || true
}

# The raw hooks of <space>: its space.yml's, through wsm (ls --json's sections)
_ah_lookup() {
  _ah_spaces
  [[ -n "${AH_FILE[$1]:-}" ]] || return 1
  REPLY="${AH_RAW[$1]:-null}"
}

# <size> (8000, 8k, 1m) as bytes, into REPLY
_ah_size() {
  local v="${1//\"/}"
  case "$v" in
    *[kK]) REPLY=$(( ${v%?} * 1024 )) ;;
    *[mM]) REPLY=$(( ${v%?} * 1048576 )) ;;
    ''|*[!0-9]*) REPLY="$AH_LIMIT_DEFAULT" ;;
    *) REPLY="$v" ;;
  esac
}

# One command of run (or read's {run:}): its words, run with no shell in <dir>, only when its tool's
# grant for them is read. Its output into AH_OUT; AH_ST ok|refused|failed, _AH_WHY
_ah_run() {
  local cmd="$1" dir="$2" secs="$3" g bin
  local -a w=()
  AH_OUT="" AH_ST=ok _AH_WHY=""
  read -ra w <<< "$cmd"
  [[ ${#w[@]} -gt 0 ]] || { AH_ST=failed _AH_WHY="an empty command"; return 0; }
  if ! bin=$(command -v -- "${w[0]}" 2>/dev/null) || [[ "$bin" != /* ]]; then
    AH_ST=refused _AH_WHY="${w[0]}: not a tool on PATH"; return 0
  fi
  # the tool says what its words need (cli.sh's __grant): only read is run
  g=$(cd "$dir" 2>/dev/null && "$bin" __grant "${w[@]:1}" </dev/null 2>/dev/null | tr '\0' '\n' | head -1) || g=""
  if [[ "$g" != read ]]; then
    AH_ST=refused _AH_WHY="$cmd: $( [[ -n "$g" ]] && echo "needs the $g grant" || echo "not an anfs tool's command")"' (a hook runs read commands only)'
    return 0
  fi
  (( secs > 0 )) || { AH_ST=failed _AH_WHY="$cmd: the event's time is spent"; return 0; }
  local rc=0
  if command -v timeout >/dev/null 2>&1; then
    AH_OUT=$(cd "$dir" && ANFS_AGM_HOOK=1 timeout "$secs" "$bin" "${w[@]:1}" </dev/null 2>/dev/null) || rc=$?
  else
    AH_OUT=$(cd "$dir" && ANFS_AGM_HOOK=1 "$bin" "${w[@]:1}" </dev/null 2>/dev/null) || rc=$?
  fi
  if (( rc == 124 )); then AH_ST=failed _AH_WHY="$cmd: past the event's time (${secs}s)"
  elif (( rc != 0 )); then AH_ST=failed _AH_WHY="$cmd: exit $rc"
  fi
}

# A file of read's, relative to <dir> (~ the home), into AH_OUT; AH_ST ok|failed
_ah_read_file() {
  local f="$1" dir="$2"
  AH_ST=ok _AH_WHY="" AH_OUT=""
  case "$f" in "~") f="$HOME" ;; "~/"*) f="$HOME/${f#\~/}" ;; /*) ;; *) f="$dir/$f" ;; esac
  if [[ -f "$f" && -r "$f" ]]; then AH_OUT=$(cat -- "$f")
  else AH_ST=failed _AH_WHY="$1: no such file"
  fi
}

# JSON string of <text>, into REPLY
_ah_json() {
  local t="$1"
  t="${t//\\/\\\\}" t="${t//\"/\\\"}" t="${t//$'\t'/\\t}" t="${t//$'\r'/\\r}" t="${t//$'\n'/\\n}"
  t="${t//$'\x1b'/}"
  REPLY="\"$t\""
}

# The runner: <event> of <space> (its directory <dir>), its hooks merged (_ah_merge first): each
# action in order, within the event's time and size. Prints the object (json true) or the text;
# AH_DECISION. before-edit is guard.sh's (_ag_before_edit: the hot path), never here
_ah_event() {
  local ev="$1" s="$2" dir="$3" json="$4" v from limit budget item text="" acts="" st why out i n
  local -a items=()
  local start=$SECONDS
  budget="${ANFS_AGM_HOOK_TIMEOUT:-10}"
  [[ "$budget" =~ ^[0-9]+$ ]] || budget=10
  _ah_size "${ANFS_AGM_HOOK_LIMIT:-8k}"; limit="$REPLY"
  if anfs_layers_get ".$ev.limit"; then _ah_size "$REPLY"; limit="$REPLY"; fi
  # one action's record, into acts
  _ah_act() {
    local f d
    _ah_json "$2"; f="$REPLY"; _ah_json "$4"; d="$REPLY"
    acts+="${acts:+,}{\"action\":\"$1\",\"from\":$f,\"status\":\"$3\",\"detail\":$d}"
  }
  # text added, within the limit (the rest dropped, said once)
  local full=false
  _ah_add() {
    [[ -n "$1" ]] || return 0
    $full && return 1
    local t="${text:+$text$'\n\n'}$1"
    if (( ${#t} > limit )); then text="${t:0:limit}"$'\n'"[agm hook: the rest is past $ev's limit, $limit bytes]"; full=true; return 1; fi
    text="$t"
  }
  if anfs_layers_get ".$ev" && [[ "$REPLY" == '"off"' ]]; then
    _ah_act "$ev" "$_ANFS_LAYERS_FROM" off "$ev is off"
  else
    for a in $AH_ACTIONS; do
      anfs_layers_get ".$ev.$a" || continue
      v="$REPLY" from="$_ANFS_LAYERS_FROM"
      case "$a" in
        read)
          n=$(jq 'length' <<< "$v" 2>/dev/null) || n=0
          for (( i = 0; i < n; i++ )); do
            item=$(jq -c ".[$i]" <<< "$v")
            if [[ "$item" == '{'* ]]; then
              _ah_run "$(jq -r .run <<< "$item")" "$dir" $(( budget - (SECONDS - start) ))
              why="${_AH_WHY:-$(jq -r .run <<< "$item")}"
            else
              item=$(jq -r . <<< "$item")
              _ah_read_file "$item" "$dir"
              why="${_AH_WHY:-$item}"
            fi
            st="$AH_ST"
            if [[ "$st" == ok ]] && ! _ah_add "$AH_OUT"; then st=truncated; fi
            _ah_act read "$from" "$st" "$why"
          done ;;
        run)
          while IFS= read -r item; do
            [[ -n "$item" ]] || continue
            _ah_run "$item" "$dir" $(( budget - (SECONDS - start) ))
            _ah_act run "$from" "$AH_ST" "${_AH_WHY:-$item}"
          done < <(jq -r '.[]?' <<< "$v" 2>/dev/null) ;;
        deliver) _ah_act deliver "$from" unsupported "$(jq -r 'join(", ")' <<< "$v"): the harness adapter's (the coordinator's wake), not the runner's" ;;
        notify) _ah_act notify "$from" unsupported "$(jq -r 'join(", ")' <<< "$v"): the session host's, not the runner's yet" ;;
      esac
    done
  fi
  AH_DECISION=none
  [[ -z "$text" ]] || AH_DECISION=note
  if [[ "$json" == true ]]; then
    local j="{\"event\":\"$ev\""
    _ah_json "$s"; j+=",\"space\":$REPLY"
    _ah_json "$dir"; j+=",\"dir\":$REPLY"
    j+=",\"decision\":\"$AH_DECISION\",\"reason\":null"
    _ah_json "$text"; j+=",\"text\":$REPLY,\"actions\":[$acts]}"
    printf '%s\n' "$j"
  elif [[ -n "$text" ]]; then
    printf '%s\n' "$text"
  fi
}
