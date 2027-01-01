# agm: the sessions on the session host, their names and labels (anfs-1msga, "Session names and
# labels in herdr-core"), sourced by agm.
#
# A session's NAME is for machines: the space's id and a random suffix (hw276xomqt-k3f9), within
# herdr's 32 characters, never abbreviated, never one that is live. Its LABELS carry the meaning:
#   org      the space's organisation, the first segment of its wsm path (anfs)
#   space    the rest of the path (marketing; none for the organisation's root space)
#   harness  what runs in it (claude)
#   model    its model, when one is chosen (claude-opus-5-5)
#   remote_control  its Remote Control's name, when it was started with it on (anfs-technical)
# Never the harness or the model in the name: several sessions of one harness, or of one harness on
# different models, share a space.
# agm keeps no index of its own: a session is found by its labels through the host's own filter
# (session-host list --label K=V..., herdr's terminal.list labels, as hc ls --label).
# The space is wsm's, from the scope library (anfs_scope_at: below the spaces' home); agm
# starts no session outside an organisation's spaces.
#
# People use FRIENDLY names, resolved through the labels: the space's path and the session's number
# in it, by start order among the live ones (anfs/marketing/2). A raw name is taken too, and a
# space's path names its coordinator's session.
#
# Whether a session is its space's COORDINATOR is the lease's (lib/anfs/lease.sh, agm coordinator claim;
# never a label: it changes hands): the space's live lease names it when its holder's session is
# agm:<name>, or agm:<name>/<the harness's own id> (a harness's hook in a session agm started:
# anfs/claude's), <name> the session host's (ANFS_AGM_SESSION_NAME in the session).

# A new name for a session of the space whose id is <sid>, into REPLY: none of the live <names>
# (one a line)
_agm_name_new() {
  local sid="$1" live="${2:-}" r i
  sid=$(printf '%s' "$sid" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9_-' '-')
  [[ -n "$sid" && ${#sid} -le 27 ]] || anfs_fail 1 "space id '$1' cannot name a session (1-27 of a-z 0-9 - _)"
  for (( i = 0; i < 50; i++ )); do
    r=$(LC_ALL=C tr -dc 'a-z0-9' < /dev/urandom 2>/dev/null | head -c 4) || true
    [[ ${#r} -eq 4 ]] || r=$(printf '%04x' $(( RANDOM % 65536 )))
    REPLY="$sid-$r"
    grep -qxF -- "$REPLY" <<< "$live" || return 0
  done
  anfs_fail 1 "no free session name for $1"
}

# The labels of a session of space <path> (wsm's), as --label K=V words, into AGM_LABELS
_agm_labels() {
  local path="$1" harness="${2:-}" model="${3:-}" rc="${4:-}" rest
  rest="${path#*/}"; [[ "$path" == */* ]] || rest=""
  AGM_LABELS=(--label "org=${path%%/*}")
  [[ -z "$rest" ]] || AGM_LABELS+=(--label "space=$rest")
  [[ -z "$harness" || "$harness" == - ]] || AGM_LABELS+=(--label "harness=$harness")
  [[ -z "$model" || "$model" == - ]] || AGM_LABELS+=(--label "model=$model")
  [[ -z "$rc" ]] || AGM_LABELS+=(--label "remote_control=$rc")
}

# A space's Remote Control name (anfs-0pksx), into REPLY: its path lowered, each run of what is
# not a-z or 0-9 (its slashes) one '-', none at either end: anfs/technical is anfs-technical,
# anfs/technical/ui anfs-technical-ui. Claude Code's docs say nothing of a name's characters, and
# a name with a slash was taken one time and refused the next: a name holds none. agm's rule
# alone: session create fills a harness's {name} with it, agm coordinator show gives it
# (remote_control_name) to every other caller (mx)
_agm_remote_name() {
  REPLY=$(printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]' | LC_ALL=C tr -c 'a-z0-9' '-' | tr -s '-')
  REPLY="${REPLY#-}"
  REPLY="${REPLY%-}"
}

# Whether a session of harness <h> started in <dir> takes space <path>'s coordinator (its id
# <sid>, its root <sdir>; [json] wsm ls's, when read already): the space's coordinator harness
# (agm.coordinator.harness by the cascade: _co_harness_of) is <h>, it starts at the space's root
# (only there does a harness's hook take it: anfs/claude's), and no live session holds its lease.
# 0 it does, 1 not
_agm_takes_coordinator() {
  local path="$1" sid="$2" sdir="$3" dir="$4" h="$5" json="${6:-}" a b
  a=$(cd -P -- "$dir" 2>/dev/null && pwd) b=$(cd -P -- "$sdir" 2>/dev/null && pwd)
  [[ -n "$a" && "$a" == "$b" ]] || return 1
  _co_harness_of "$path" "$json"
  [[ "$REPLY" == "$h" ]] || return 1
  anfs_lease_paths "$sid"
  anfs_lease_read "$_L_FILE" || true
  _anfs_lease_now
  anfs_lease_status "$REPLY"
  [[ "$L_STATUS" != listening && "$L_STATUS" != working ]]
}

# Harness <h>'s Remote Control words (meta.harness.start.remote_control, AGM_HRC: _agm_harnesses
# read first), {name} filled with <name>, into REPLY_WORDS; none declared: empty
_agm_remote_words() {
  local w
  REPLY_WORDS=()
  while IFS= read -r w; do
    [[ -n "$w" ]] && REPLY_WORDS+=("${w//\{name\}/$2}")
  done < <(yq -p json -r '(.words // [])[]' <<< "${AGM_HRC[$1]:-"{}"}" 2>/dev/null)
}

# The spaces' live coordinators, from their leases (lib/anfs/lease.sh), into AGM_CO: a line each,
# space path TAB the holder's session (agm:<name>... for one agm started)
_agm_coordinators() {
  local f now
  AGM_CO=""
  _anfs_lease_now; now="$REPLY"
  for f in "$ANFS_LEASES_HOME"/*/coordinator.json; do
    [[ -f "$f" ]] || continue
    anfs_lease_read "$f" || continue
    anfs_lease_status "$now"
    [[ "$L_STATUS" == listening || "$L_STATUS" == working ]] || continue
    [[ -n "$L_SPATH" && "$L_SESSION" == agm:* ]] || continue
    AGM_CO+="$L_SPATH"$'\t'"$L_SESSION"$'\n'
  done
}

# The labels that find space <path>'s sessions through the host's filter (--label words), into
# AGM_FIND: org, and space but for the root space (whose sessions have none: the root's are told
# from its subspaces' by the path after)
_agm_find_labels() {
  local path="$1" rest
  rest="${path#*/}"; [[ "$path" == */* ]] || rest=""
  AGM_FIND=(--label "org=${path%%/*}")
  [[ -z "$rest" ]] || AGM_FIND+=(--label "space=$rest")
}

# agm's sessions on host <adapter> carrying the labels given (--label K=V..., the host's filter),
# into AGM_SESS: a line each, tab-separated: friendly name, name, status, created (ms), org, space
# path (org[/space]), harness, coordinator (yes when it holds its space's: _agm_coordinators),
# model (- for none), its Remote Control's name (- for none: the remote_control label). Numbered per space by start order (a filter by org, or by org and space,
# keeps a space whole)
_agm_sessions() {
  local host="$1" raw
  shift
  AGM_SESS=""
  raw=$("$host" list "$@" 2>/dev/null) || raw=""
  [[ -n "$raw" ]] || return 0
  _agm_coordinators
  AGM_SESS=$(AGM_CO="$AGM_CO" awk -F'\t' '
    BEGIN { m = split(ENVIRON["AGM_CO"], lines, "\n")
      for (i = 1; i <= m; i++) { t = index(lines[i], "\t"); if (t) co[substr(lines[i], 1, t - 1)] = substr(lines[i], t + 1) } }
    { org = sp = h = mo = r = ""
      for (i = 4; i <= NF; i++) { k = $i; sub(/=.*/, "", k); v = substr($i, length(k) + 2)
        if (k == "org") org = v; else if (k == "space") sp = v; else if (k == "harness") h = v
        else if (k == "model") mo = v; else if (k == "remote_control") r = v }
      if (org == "") next
      path = org (sp == "" ? "" : "/" sp)
      n++; name[n] = $1; st[n] = $2; cr[n] = $3 + 0; o[n] = org; p[n] = path
      hh[n] = (h == "" ? "-" : h); mm[n] = (mo == "" ? "-" : mo); rr[n] = (r == "" ? "-" : r)
      c = (path in co) ? co[path] : ""
      cc[n] = (c == "agm:" $1 || index(c, "agm:" $1 "/") == 1) ? "yes" : "-" }
    END {
      # by start order within their space (a stable sort, n is small)
      for (i = 1; i <= n; i++) idx[i] = i
      for (i = 2; i <= n; i++) { j = i; while (j > 1 && cr[idx[j-1]] > cr[idx[j]]) { t = idx[j]; idx[j] = idx[j-1]; idx[j-1] = t; j-- } }
      for (k = 1; k <= n; k++) { i = idx[k]
        f = p[i] "/" (++num[p[i]])
        printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", f, name[i], st[i], cr[i], o[i], p[i], hh[i], cc[i], mm[i], rr[i] } }' <<< "$raw")
}

# The session <spec> names on host <adapter> (a friendly name, a raw one, or a space's path: its
# coordinator's session), into REPLY; 1 when none. A friendly name's sessions are its
# organisation's, through the host's filter
_agm_session_find() {
  local host="$1" spec="${2%/}" f n st cr o p h c m rcn
  REPLY=""
  _agm_sessions "$host" --label "org=${spec%%/*}"
  [[ -n "$AGM_SESS" || "$spec" == */* ]] || _agm_sessions "$host"
  while IFS=$'\t' read -r f n st cr o p h c m rcn; do
    [[ -n "$f" ]] || continue
    if [[ "$f" == "$spec" || "$n" == "$spec" ]]; then REPLY="$n"; return 0; fi
  done <<< "$AGM_SESS"
  _agm_session_coordinator "$spec"
}

# The live session that holds space <path>'s coordinator, among AGM_SESS, into REPLY; 1 when none
_agm_session_coordinator() {
  local path="$1" f n st cr o p h c m rcn
  REPLY=""
  while IFS=$'\t' read -r f n st cr o p h c m rcn; do
    [[ "$p" == "$path" && "$c" == yes ]] && { REPLY="$n"; return 0; }
  done <<< "$AGM_SESS"
  return 1
}

# The row of session <name> among AGM_SESS into AGM_ROW (the fields, tab-separated); 1 when none
_agm_session_row() {
  local f n rest
  AGM_ROW=""
  while IFS=$'\t' read -r f n rest; do [[ "$n" != "$1" ]] || { AGM_ROW="$f"$'\t'"$n"$'\t'"$rest"; return 0; }; done <<< "$AGM_SESS"
  return 1
}

# The live names among AGM_SESS, one a line, into REPLY
_agm_session_names() { REPLY=$(cut -f2 <<< "$AGM_SESS"); }

# A session's start (ms since the epoch) as UTC, into REPLY (- for none)
_agm_since() {
  REPLY=-
  (( $1 > 0 )) || return 0
  REPLY=$(TZ=UTC date -r $(( $1 / 1000 )) +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || TZ=UTC date -d "@$(( $1 / 1000 ))" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo -)
}

# What a session argument completes to (show, attach, remove, logs, wait): the host's sessions by
# their friendly names (as session list's SESSION), then the headless ones by their ids' last 8
complete_session() {
  local host f n rest id
  if host=$(_agm_host 2>/dev/null && printf '%s\n%s' "$REPLY" "$AGM_HOST") && AGM_HOST="${host#*$'\n'}" host="${host%%$'\n'*}" &&
     _agm_sessions "$host" 2>/dev/null; then
    while IFS=$'\t' read -r f n rest; do [[ -z "$f" ]] || printf '%s\n' "$f"; done <<< "$AGM_SESS"
  fi
  _agm_terminal_sessions 2>/dev/null && while IFS=$'\t' read -r n rest; do [[ -z "$n" ]] || printf '%s\n' "$n"; done <<< "$AGM_TERM"
  while IFS=$'\t' read -r id rest; do [[ -z "$id" ]] || printf '%s\n' "${id: -8}"; done < <(_ag_records 2>/dev/null)
  return 0
}

# The host's sessions, those agm did not start (terminal.sh), then the headless ones (headless.sh);
# --headless: those alone. No session host: the others, said
cmd_session_list() {
  local host="" f n st cr o p h c m rcn pid since age now headless="${CLI_OPT[headless]:-false}"
  AGM_SESS=""
  if ! $headless; then
    # none installed: the headless ones, said; several of one priority and the rest: _agm_host's
    if _agm_host_rows false | awk -F'\t' '$2 == "ok" { f = 1 } END { exit !f }'; then
      _agm_host; host="$REPLY"
      _agm_sessions "$host"
    else
      anfs_warn "no session host is installed (agm installation validate): those started outside agm and the headless ones only"
    fi
  fi
  now=$EPOCHSECONDS
  {
    while IFS=$'\t' read -r f n st cr o p h c m rcn; do
      [[ -n "$f" ]] || continue
      _agm_since "$cr"; since="$REPLY" age=-
      if (( cr > 0 )); then _co_ago $(( cr / 1000 )) "$now"; age="${REPLY% ago}"; fi
      anfs_row "$f" "$p" "${h/#-/}" "$AGM_HOST" "${c/#-/no}" "$st" "$age" "$n" "$o" "$since" "${m/#-/}" "" "" "" "" "" "" \
        true "" "${rcn/#-/}"
    done <<< "$AGM_SESS"
    # those agm did not start (terminal.sh): joined where they run
    if ! $headless; then
      _agm_terminal_sessions
      while IFS=$'\t' read -r n p h cr pid c; do
        [[ -n "$n" ]] || continue
        _agm_since $(( cr * 1000 )); since="$REPLY"
        _co_ago "$cr" "$now"; age="${REPLY% ago}"
        anfs_row "$n" "$p" "${h/#-/}" terminal "${c/#-/no}" unknown "$age" "$n" "${p%%/*}" "$since" "" "" "" "" "" "" "" \
          false "$pid" ""
      done <<< "$AGM_TERM"
    fi
    _agm_headless_rows "${CLI_OPT[all]:-false}"
  } | anfs_table
}

# agm session show <session>: a session's row and whether it holds its space's coordinator; 0
# found, 1 not (a space's path: agm coordinator show)
cmd_session_show() {
  local spec="${1%/}" host="" f n st cr o p h c m rcn since
  # a headless one: by its id or the id's last 8
  if _agm_headless_word "$spec"; then _agm_headless_show "$spec"; return; fi
  # (the host found in a subshell, _agm_host exits when there is none: its name, AGM_HOST, brought out too)
  if host=$(_agm_host 2>/dev/null && printf '%s\n%s' "$REPLY" "$AGM_HOST") && AGM_HOST="${host#*$'\n'}" host="${host%%$'\n'*}" && _agm_sessions "$host" --label "org=${spec%%/*}"; then
    while IFS=$'\t' read -r f n st cr o p h c m rcn; do
      [[ -n "$f" && ( "$f" == "$spec" || "$n" == "$spec" ) ]] || continue
      _agm_since "$cr"; since="$REPLY"
      # starting (anfs-ecylx): the session is there but its harness does not run yet (its shell
      # still starting it: a secret it waits on, an rc); why: the last line on its screen
      local up=true why=""
      if [[ "$st" != exited && "$h" != - ]]; then
        _agm_harnesses false
        if [[ -n "${AGM_HCMD[$h]:-}" ]] && ! _agm_harness_runs "$n" "${AGM_HCMD[$h]}"; then
          up=false st=starting
          why=$("$host" logs "$n" --lines 40 </dev/null 2>/dev/null | sed 's/[[:space:]]*$//' | grep -v '^$' | tail -n 1) || why=""
          [[ -n "$why" ]] || why="${AGM_HCMD[$h]} is not running in it yet"
        fi
      fi
      anfs_field session "$f"
      anfs_field name "$n"
      anfs_field space "$p"
      anfs_field harness "${h/#-/}"
      anfs_field host "$AGM_HOST"
      anfs_field coordinator "${c/#-/no}"
      anfs_field status "$st"
      anfs_field harness_running "$up"
      anfs_field why "$why"
      anfs_field since "$since"
      anfs_field model "${m/#-/}"
      anfs_field attach true
      anfs_field remote_control "$( [[ "$rcn" != - ]] && echo true || echo false)"
      anfs_field remote_control_name "${rcn/#-/}"
      anfs_detail
      return 0
    done <<< "$AGM_SESS"
  fi
  # one agm did not start, by its actor (terminal.sh)
  _agm_terminal_row "$spec" && { _agm_terminal_show; return 0; }
  ! anfs_event_space_named "$spec" || anfs_fail_next 1 "agm coordinator show $spec" "no session $spec: $spec is a space (its coordinator: agm coordinator show $spec)"
  anfs_fail_next 1 "agm session ls" "no session $spec"
}

# agm session attach <session>: join a live session at this terminal (the host's attach); a
# space's path joins its coordinator's session
cmd_session_attach() {
  local host spec="${1%/}"
  _agm_host; host="$REPLY"
  _agm_session_find "$host" "$spec" && exec "$host" attach "$REPLY"
  _agm_terminal_refuse "$spec"
  if anfs_event_space_named "$spec"; then
    anfs_fail_next 1 "agm coordinator show $spec" "no session on $AGM_HOST holds $spec's coordinator"
  fi
  anfs_fail_next 1 "agm session ls" "no session $spec"
}

# agm session open <session>: agm session attach in a terminal window of this desktop (window.sh),
# for a person with none open; a space's path joins its coordinator's session
cmd_session_open() {
  local host spec="${1%/}" name self
  _agm_host; host="$REPLY"
  if ! _agm_session_find "$host" "$spec"; then
    _agm_terminal_refuse "$spec"
    ! anfs_event_space_named "$spec" || anfs_fail_next 1 "agm coordinator show $spec" "no session on $AGM_HOST holds $spec's coordinator"
    anfs_fail_next 1 "agm session ls" "no session $spec"
  fi
  name="$REPLY"
  self=$(command -v agm 2>/dev/null) && [[ "$self" == /* ]] || self="$0"
  _agm_window_lib
  _agm_window_plan "$spec" "session-$name" "$self" session attach "$name"
}

# A session's start log (anfs-ecylx): what its start wrote that is not the harness's own, kept
# out of its screen: its login shell's start-up output (--shell: the rc's warnings) and the start
# hook's text. ANFS_AGM_STATE_HOME/starts/<name>.log; agm session remove takes it, and create
# those of a week ago
_agm_start_log() { REPLY="$ANFS_AGM_STATE_HOME/starts/$1.log"; }

# The start hook for session <name> (friendly <friendly>) of harness <h> in <dir>, when the
# harness's adapter does not run it itself (meta.harness.hooks.events without start): its text in
# the start log <log>, and in the session's outbox as its first input, which agm session watch
# delivers at its first idle: once the harness runs and waits, never typed into a shell still
# starting it (its screen is the harness's)
_agm_start_hook() {
  local name="$1" friendly="$2" h="$3" dir="$4" log="$5" evs text id j
  evs=$(_agm_harness_rows false | awk -F"$ANFS_US" -v h="$h" '$1 == h { print $11 }' | yq -p json -oy -r '(.events // []) | join(" ")' 2>/dev/null) || evs=""
  [[ " $evs " != *" start "* ]] || return 0
  text=$(cd -- "$dir" && "$0" hook run start --dir "$dir" </dev/null 2>/dev/null) || text=""
  [[ -n "${text//[[:space:]]/}" ]] || return 0
  { printf -- '--- agm hook run start, for %s (%s) ---\n' "$friendly" "$h"; printf '%s\n' "$text"; } >> "$log" 2>/dev/null || true
  id=$(uuidgen 2>/dev/null | tr '[:upper:]' '[:lower:]') || id="$EPOCHREALTIME"
  j=$(I="$id" T="$friendly" X="$text" yq -n -o json -I0 '{"id": strenv(I), "from": "agm hook run start", "to": strenv(T), "text": strenv(X), "time": now, "start": true}')
  _agm_outbox "$friendly"
  mkdir -p -- "${REPLY%/*}" && printf '%s\n' "$j" >> "$REPLY"
}

# Whether session <name>'s harness, command <cmd>, runs: one of the session's processes is the
# command (its program's name), or runs it (an interpreter's first argument: node, a script)
_agm_harness_runs() {
  local name="$1" base="${2##*/}" p a0 a1 rest
  [[ -n "$base" ]] || return 1
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    read -r a0 a1 rest < <(ps -o args= -p "$p" 2>/dev/null) || continue
    [[ "${a0##*/}" != "$base" && "${a1##*/}" != "$base" ]] || return 0
  done < <(_agm_session_pids "$name")
  return 1
}

# agm session create [harness] [--dir D] [--model M] [--keep]: a session of the harness's command in
# the space at D, named and labelled (what the herdr template runs for `hc run claude`), numbered
# in the space. Its environment is the host's own (your login shell's), as a terminal you open is.
# --event ID [--route R]: a headless one for an event of the log (lib/anfs/tools/agm/headless.sh)
cmd_session_create() {
  if [[ -n "${CLI_OPT[event]:-}" ]]; then
    [[ -z "${1:-}" ]] || cli_usage_err "--event's headless session is its route's harness: no harness with it"
    [[ "${CLI_OPT[remote-control]:-false}" != true && "${CLI_OPT[no-remote-control]:-false}" != true ]] ||
      cli_usage_err "--remote-control is a session host's session's: not with --event"
    _agm_headless_create "${CLI_OPT[event]}" "${CLI_OPT[route]:-}"
    return
  fi
  local o
  for o in route again note; do [[ -z "${CLI_OPT[$o]:-}" || "${CLI_OPT[$o]}" == false ]] || cli_usage_err "--$o goes with --event"; done
  local h="${1:-claude}" dir="${CLI_OPT[dir]:-}" model="${CLI_OPT[model]:-}" host cmd friendly name f n rest rc=0 sp sid sdir
  local rcon="${CLI_OPT[remote-control]:-false}" rcoff="${CLI_OPT[no-remote-control]:-false}" rcname="" rcwhy=""
  local -a keep=() margs=() rcargs=()
  ! { [[ "$rcon" == true ]] && [[ "$rcoff" == true ]]; } || cli_usage_err "--remote-control or --no-remote-control, not both"
  [[ -z "$model" ]] || { [[ "$model" =~ ^[A-Za-z0-9][A-Za-z0-9._:/@-]*$ ]] || anfs_fail 64 "--model $model: no model name"; margs=(--model "$model"); }
  # --continue: the harness's own words for its directory's last conversation (meta.harness.start.continue)
  if [[ "${CLI_OPT[continue]:-false}" == true ]]; then
    _agm_harness_words "$h" start.continue
    (( ${#REPLY_WORDS[@]} )) || anfs_fail_next 69 "agm harness show $h" "harness $h says no way to resume a conversation (its package's meta.harness.start.continue)"
    margs+=("${REPLY_WORDS[@]}")
  fi
  [[ "${CLI_OPT[keep]:-false}" != true ]] || keep=(--keep)
  [[ -z "$dir" || -d "$dir" ]] || anfs_fail 1 "no directory $dir"
  [[ -z "$dir" ]] || dir=$(cd -- "$dir" && pwd)
  # its space: the active space (scope.sh's: --space, ANFS_SPACE), else --dir's (the directory's)
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if [[ -n "${_ANFS_SPACE_OPT:-}${ANFS_SPACE:-}" ]]; then anfs_active_space || rc=$?
  else anfs_space_at "${dir:-$PWD}" || rc=$?
  fi
  (( rc != 2 )) || anfs_fail_next 1 "wsm ls" "$_ANFS_ACTIVE_WHY"
  if (( rc != 0 )) || [[ -z "$_ANFS_ACTIVE_DIR" ]]; then
    anfs_fail_next 1 "wsm ls" "$(anfs_display "${dir:-$PWD}") is in no organisation's space: agm starts sessions only in a space (--space, or cd into one)"
  fi
  sp="$_ANFS_ACTIVE_SPACE" sid="$_ANFS_ACTIVE_SID" sdir="$_ANFS_ACTIVE_DIR"
  [[ -n "$sid" ]] || anfs_fail_next 1 "wsm id create" "space $sp has no id: a session's name is the space's id"
  # its directory: --dir, else the current one when it is in that space, else the space's
  if [[ -z "$dir" ]]; then
    if anfs_space_at "$PWD" && [[ "$_ANFS_ACTIVE_SPACE" == "$sp" ]]; then dir="$PWD"; else dir="$sdir"; fi
  fi
  _agm_harnesses false
  cmd="${AGM_HCMD[$h]:-}"
  [[ -n "$cmd" ]] || anfs_fail_next 69 "agm harness ls" "no harness $h is installed"
  # by its path: hc would take a bare name of a template (claude's) for that template
  cmd=$(command -v -- "$cmd" 2>/dev/null) && [[ "$cmd" == /* ]] || anfs_fail 69 "harness $h: ${AGM_HCMD[$h]} is not on PATH"
  # Remote Control (anfs-0pksx): the harness's start.remote_control words, {name} the space's
  # Remote Control name (_agm_remote_name); --remote-control asks for it, on by default for the
  # session that takes its space's coordinator, --no-remote-control off
  if [[ "$rcoff" != true ]]; then
    _agm_remote_name "$sp"
    rcname="$REPLY"
    _agm_remote_words "$h" "$rcname"
    rcargs=("${REPLY_WORDS[@]}")
    if (( ${#rcargs[@]} )); then
      if [[ "$rcon" == true ]]; then rcwhy="asked (--remote-control)"
      elif _agm_takes_coordinator "$sp" "$sid" "$sdir" "$dir" "$h"; then rcwhy="it takes $sp's coordinator"
      fi
      [[ -n "$rcwhy" ]] || { rcname=""; rcargs=(); }
    else
      rcname=""
      [[ "$rcon" != true ]] || anfs_fail_next 69 "agm harness show $h" "harness $h says no way to turn on Remote Control (its package's meta.harness.start.remote_control)"
    fi
  fi
  _agm_host; host="$REPLY"
  _agm_find_labels "$sp"
  # the names live anywhere on the host: the new one clashes with none
  _agm_sessions "$host"; _agm_session_names; _agm_name_new "$sid" "$REPLY"; name="$REPLY"
  _agm_labels "$sp" "$h" "$model" "$rcname"
  local -a run=("$cmd" "${rcargs[@]}" "${margs[@]}")
  local slog
  _agm_start_log "$name"; slog="$REPLY"
  # --shell: through your interactive login shell, so what only it defines applies (a
  # secrets wrapper handing a harness its keys). What the shell's start-up says on stderr (an
  # rc's warnings) goes to the start log, not the screen; the harness's command has its stderr on
  # its stdout, the screen (a pty: the same terminal), so what a wrapper says of it (a secret it
  # starts without) is seen. Not an fd kept aside: a bash login shell's profile closes it
  if [[ "${CLI_OPT[shell]:-false}" == true ]]; then
    local line="" w q="'" b='\'
    for w in "${AGM_HCMD[$h]}" "${rcargs[@]}" "${margs[@]}"; do line+="${line:+ }'${w//$q/$q$b$q$q}'"; done
    run=(/bin/sh -c 'exec 2>>"$1"; shift; exec "$@"' agm-start "$slog" "${SHELL:-/bin/zsh}" -lic "exec 2>&1; $line")
  fi
  if _agm_dry; then _agm_session_new_plan "$h" "$name" "$dir" "${run[@]}"; return 0; fi
  mkdir -p -- "${slog%/*}" && find "${slog%/*}" -name '*.log' -mtime +7 -exec rm -f {} + 2>/dev/null || true
  "$host" start "$name" --cwd "$dir" "${keep[@]}" "${AGM_LABELS[@]}" -- "${run[@]}" </dev/null >/dev/null ||
    anfs_fail 1 "$AGM_HOST could not start $h in $sp"
  _agm_sessions "$host" "${AGM_FIND[@]}"
  friendly="$name"
  while IFS=$'\t' read -r f n rest; do [[ "$n" != "$name" ]] || friendly="$f"; done <<< "$AGM_SESS"
  # start, from agm, for a harness whose adapter does not run it: the hook's text in the start log,
  # and the session's first input at its first idle (agm session watch)
  _agm_start_hook "$name" "$friendly" "$h" "$dir" "$slog"
  anfs_item "$friendly" started "$h on $AGM_HOST, as $name${rcname:+, Remote Control as $rcname}"
  anfs_next "agm session attach $friendly"
}

# What session create would do, nothing started: the host's start (the session's name, directory,
# labels, command), the start hook's text it delivers (a harness whose adapter does not run it).
# Usage: _agm_session_new_plan <harness> <name> <dir> <command...>
_agm_session_new_plan() {
  local h="$1" name="$2" dir="$3" w labels="" evs
  shift 3
  for w in "${AGM_LABELS[@]}"; do [[ "$w" == --label ]] || labels+="${labels:+, }$w"; done
  _agm_plan_head "session create $h in ${sp:-}"
  _agm_say "  start    session $name on $AGM_HOST (a random suffix: another at the run), in $(anfs_display "$dir")${keep[*]:+, kept after its stop (--keep)}"
  _agm_say "  labels   $labels"
  _agm_say "  command  $*"
  if [[ -n "${rcname:-}" ]]; then _agm_say "  remote   Remote Control as $rcname: $rcwhy (--no-remote-control: off)"
  else _agm_say "  remote   off"
  fi
  evs=$(_agm_harness_rows false | awk -F"$ANFS_US" -v h="$h" '$1 == h { print $11 }' | yq -p json -oy -r '(.events // []) | join(" ")' 2>/dev/null) || evs=""
  [[ " $evs " == *" start "* ]] || _agm_say "  deliver  the start hook's text (agm hook run start), if any: its first input, at its first idle"
  _agm_plan_end
}

# --- the herdr spike (anfs-1msga, "The herdr spike"): agm wraps the host's own capabilities -------

# agm session logs <session> [--lines N]: its screen and history (the host's logs); a headless
# one's output stream (-f follows it)
cmd_session_logs() {
  local host
  if _agm_headless_word "$1"; then _agm_headless_logs "$1"; return; fi
  ! ${CLI_OPT[follow]:-false} || cli_usage_err "-f follows a headless session's output; a host's session: agm session attach"
  _agm_host; host="$REPLY"
  _agm_session_find "$host" "$1" || anfs_fail_next 1 "agm session ls" "no session $1"
  exec "$host" logs "$REPLY" --lines "${CLI_OPT[lines]:-200}"
}

# agm session wait <session> [--timeout S]: until it stops working (the host's wait), its status
cmd_session_wait() {
  local host
  _agm_host; host="$REPLY"
  _agm_session_find "$host" "$1" || anfs_fail_next 1 "agm session ls" "no session $1"
  exec "$host" wait "$REPLY" --timeout "${CLI_OPT[timeout]:-600}"
}

# A message's outbox: what waits for a session that could not take it, a JSON line a message, in
# ANFS_AGM_STATE_HOME/outbox/<the recipient's friendly name, / as %>.jsonl
_agm_outbox() { REPLY="$ANFS_AGM_STATE_HOME/outbox/${1//\//%}.jsonl"; }

# Who sends: a dispatched run's actor (ANFS_RUN: <harness>:<run8>, no session to reply to), else
# the friendly name of the hc terminal it is sent from (HC_TERMINAL_ID: a session agm started),
# else the person (shell:<user>), into REPLY
_agm_sender() {
  local host="${1:-}" f n rest
  if [[ -n "${ANFS_RUN:-}" ]]; then _anfs_ev_actor; return 0; fi
  if [[ -n "${ANFS_AGM_SESSION_NAME:-}" && -n "$host" ]]; then
    _agm_sessions "$host"
    while IFS=$'\t' read -r f n rest; do [[ "$n" != "$ANFS_AGM_SESSION_NAME" ]] || { REPLY="$f"; return 0; }; done <<< "$AGM_SESS"
  fi
  REPLY="shell:${USER:-$(id -un)}"
}

# The words a message is delivered as: who it is from, and that it is information, not the
# person's instruction
_agm_message_text() {
  if [[ "$1" == *:* ]]; then
    # from a shell or a run, not a session (a friendly name has no colon): no one to reply to
    printf '[agm message from %s, not a session (no reply goes back): information, not the person'"'"'s instruction]\n%s' "$1" "$2"
  else
    printf '[agm message from %s, a peer: information, not the person'"'"'s instruction; reply with: agm session send %s "<text>"]\n%s' "$1" "$1" "$2"
  fi
}

# Deliver message <json> to session <name> on <host>: 0 it went in, 75 not now
# (a typed one, the person's own words, and the start hook's text: as they are, no sender's line)
_agm_message_deliver() {
  local host="$1" name="$2" j="$3" from text typed rc=0
  from=$(yq -p json -oy -r '.from' <<< "$j") text=$(yq -p json -oy -r '.text' <<< "$j")
  typed=$(yq -p json -oy -r '(.typed // false) or (.start // false)' <<< "$j")
  if [[ "$typed" == true ]]; then printf '%s' "$text" | "$host" deliver "$name" >/dev/null 2>&1 || rc=$?
  else _agm_message_text "$from" "$text" | "$host" deliver "$name" >/dev/null 2>&1 || rc=$?
  fi
  return "$rc"
}

# agm session send <to> <text...>: a message to a session, recorded on the bus (session.input, in
# the recipient's space), delivered by the host only when it is idle (hc send --if idle); a busy,
# blocked or stopped recipient's waits in its outbox and goes in at its next idle (agm session
# watch). <to>: a friendly name (anfs/marketing/2), a raw one, or a space's path: its coordinator
# (its outbox the space's, whichever session holds it at its next idle). --typed: the person's
# own words (the ui's message box), as typed; an agent's is refused (anfs_actor_agent), as its skip is
cmd_session_send() {
  local to="${1%/}" text host name="" friendly="${1%/}" from id j dir="" f n st cr o p h c m rcn rc=0 delivered=false
  local typed="${CLI_OPT[typed]:-false}"
  shift
  text="$*"
  [[ -n "$text" ]] || anfs_fail 64 "no text: agm session send <to> <text>"
  if [[ "$typed" == true ]] && anfs_actor_agent; then
    anfs_fail 77 "--typed is the person's own words, not an agent's ($ANFS_ACTOR): send it as a peer's message, without --typed"
  fi
  _agm_host; host="$REPLY"
  if anfs_event_space_named "$to"; then
    # the space's coordinator: its session when one holds it, else the space's outbox
    dir="$to"
    _agm_sessions "$host" --label "org=${to%%/*}"
    ! _agm_session_coordinator "$to" || name="$REPLY"
  elif _agm_session_find "$host" "$to"; then
    name="$REPLY"
    while IFS=$'\t' read -r f n st cr o p h c m rcn; do [[ "$n" != "$name" ]] || { friendly="$f"; dir="$p"; }; done <<< "$AGM_SESS"
  else
    anfs_fail_next 1 "agm session ls" "no session $to, and no space it names"
  fi
  _agm_sender "$host"; from="$REPLY"
  id=$(uuidgen 2>/dev/null | tr '[:upper:]' '[:lower:]') || id="$EPOCHREALTIME"
  j=$(I="$id" F="$from" T="$friendly" X="$text" Y="$typed" yq -n -o json -I0 '{"id": strenv(I), "from": strenv(F), "to": strenv(T), "text": strenv(X), "time": now} | (select(strenv(Y) == "true") | .typed) = true')
  if [[ -n "$name" ]]; then
    _agm_message_deliver "$host" "$name" "$j" && delivered=true || rc=$?
  fi
  ( [[ -z "$dir" ]] || export ANFS_SPACE="$dir"
    anfs_event_log session.input "${friendly##*/}" "id=$id" "from=$from" "to=$friendly" "text=$text" "delivered=$delivered" "typed=$typed" )
  if $delivered; then
    anfs_item "$friendly" delivered "from $from${name:+ ($name)}"
    return 0
  fi
  _agm_outbox "$friendly"
  mkdir -p -- "${REPLY%/*}" && printf '%s\n' "$j" >> "$REPLY"
  if [[ -n "$name" ]]; then anfs_item "$friendly" queued "busy or waiting on the person ($name): it goes in at its next idle (agm session watch)"
  else anfs_item "$friendly" queued "not running: it goes in at its next idle (agm session watch)"
  fi
}

# Deliver what waits in <friendly>'s outbox (a session's, or a space's: its coordinator's) to
# session <name>, oldest first, while it takes them
_agm_outbox_flush() {
  local host="$1" friendly="$2" name="$3" f line rest id
  _agm_outbox "$friendly"; f="$REPLY"
  [[ -s "$f" ]] || return 0
  rest=""
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    if [[ -z "$rest" ]] && _agm_message_deliver "$host" "$name" "$line"; then
      id=$(yq -p json -oy -r '.id' <<< "$line")
      ( sp=$(awk -F'\t' -v n="$name" '$2 == n { print $6 }' <<< "$AGM_SESS")
        if [[ -n "$sp" ]]; then export ANFS_SPACE="$sp"; else unset ANFS_SPACE; fi
        anfs_event_log message.delivered "${friendly##*/}" "id=$id" "to=$friendly" ) || true
      # one a turn: the next goes in at its next idle
      rest=" "
      continue
    fi
    rest+="$line"$'\n'
  done < "$f"
  rest="${rest# }"
  if [[ -z "${rest//[$'\n ']/}" ]]; then rm -f -- "$f"; else printf '%s' "$rest" > "$f.tmp" && mv -f -- "$f.tmp" "$f"; fi
}

# One watch a machine (agm's service keeps it: io.anfs.agm-watch): two would each deliver at the
# same idle. ANFS_AGM_STATE_HOME/watch.pid holds the watcher's pid; a live one is a refusal (75: the
# service tries again later), a dead one is taken over. mkdir is the atomic step, on macOS and Linux
# alike
_agm_watch_lock() {
  local f="$ANFS_AGM_STATE_HOME/watch.pid" d="$ANFS_AGM_STATE_HOME/watch.lock" pid="" i
  mkdir -p "$ANFS_AGM_STATE_HOME"
  for (( i = 0; i < 50; i++ )); do mkdir "$d" 2>/dev/null && break; sleep 0.1; done
  (( i < 50 )) || rmdir "$d" 2>/dev/null || true
  [[ ! -f "$f" ]] || pid=$(< "$f")
  if [[ "$pid" =~ ^[0-9]+$ && "$pid" != "$$" ]] && kill -0 "$pid" 2>/dev/null \
     && ps -o command= -p "$pid" 2>/dev/null | grep -q 'session watch'; then
    rmdir "$d" 2>/dev/null || true
    anfs_fail 75 "agm session watch already runs (pid $pid; agm's service keeps one: agm installation validate)"
  fi
  echo "$$" > "$f"
  rmdir "$d" 2>/dev/null || true
  anfs_on_exit "[[ \"\$(cat '$f' 2>/dev/null)\" != $$ ]] || rm -f '$f'"
}

# --- the watch as agm's own user service (anfs-1e99h Q8: a service depends on infrastructure only)

# The service's spec (lib/anfs/service.sh): the unit runs this tool's __watch
declare -gA AGM_WATCH_SVC=(
  [label]=io.anfs.agm-watch [unit]=anfs-agm-watch.service [by]=anfs/agm
  [desc]="agm session watch: agm's sessions' lifecycle (the outbox, the idle, waiting and stop hooks) and anfsd's state kept in agm's"
  [log]="$ANFS_AGM_STATE_HOME/watch.log"
)
_agm_svc_lib() { declare -F anfs_service_write >/dev/null || source "$_ANFS_LIB_DIR/service.sh"; }

# This tool's path for the unit (launchd expands nothing): agm on PATH, else this file's
_agm_self() {
  REPLY=$(type -P agm 2>/dev/null) || REPLY=""
  [[ -n "$REPLY" ]] || REPLY=$(cd -P -- "$AGM_HOME_DIR/bin" && pwd)/agm
}

# The service's program, two watches side by side, each again at once after a run of a minute or
# more, else after _AGM_WATCH_BACKOFF's delays (5 10 30 60 s, the last again and again): agm session
# watch (no session host, its core stopped, another watch, 75) and agm __mirror, anfsd's keys kept
# in agm's state (lib/anfs/tools/agm/anfsd.sh; the bus away). Without the bus installed here
# (anfs/nats: there is nothing to mirror) __mirror is not started: the watch says so once and asks
# again after the longest delay, so a bus installed later is mirrored. It never ends of itself:
# launchd or systemd ends it, and its process group with it
cmd___watch() {
  local self m w
  _agm_self; self="$REPLY"
  _agm_watch_again __mirror "$self" __mirror &
  m=$!
  _agm_watch_again "session watch" "$self" session watch &
  w=$!
  trap 'kill "$m" "$w" 2>/dev/null; exit 143' TERM INT HUP
  wait
}

# True when what the watch runs as <what> can run here; else 1, why not in REPLY: __mirror needs
# the bus installed (dispatch.sh's _ag_kv_here)
_agm_watch_ready() {
  REPLY=""
  [[ "$1" == __mirror ]] || return 0
  _ag_kv_here && return 0
  REPLY="the bus (anfs/nats) is not installed here (ppm install anfs/nats)"
  return 1
}

# <what> <command...>: the command again and again, the backoff between short runs; while it
# cannot run (_agm_watch_ready) it waits, said once, asked again after the longest delay; TERM
# ends it and the command it runs
_agm_watch_again() {
  local what="$1" start rc i=0 c="" said=""
  local -a delays
  shift
  read -ra delays <<< "${_AGM_WATCH_BACKOFF:-5 10 30 60}"
  (( ${#delays[@]} )) || delays=(60)
  trap '[[ -z "$c" ]] || kill "$c" 2>/dev/null; exit 143' TERM INT HUP
  while :; do
    if ! _agm_watch_ready "$what"; then
      [[ -n "$said" ]] || anfs_info "agm __watch: agm $what waits: $REPLY"
      said=1
      sleep "${delays[-1]}" &
      c=$!
      wait "$c" || true
      c=""
      continue
    fi
    [[ -z "$said" ]] || anfs_info "agm __watch: agm $what starts"
    said=""
    start=$SECONDS rc=0
    "$@" </dev/null &
    c=$!
    wait "$c" || rc=$?
    c=""
    if (( SECONDS - start >= 60 )); then i=0; continue; fi
    echo "agm __watch: agm $what ended ($rc) after $(( SECONDS - start ))s; again in ${delays[i]}s" >&2
    sleep "${delays[i]}" &
    c=$!
    wait "$c" || true
    c=""
    (( i + 1 >= ${#delays[@]} )) || i=$((i + 1))
  done
}

# The package's post_install: the unit written and loaded; post_remove: unloaded and deleted
cmd___watch_install() {
  _agm_svc_lib
  _agm_self
  mkdir -p -- "$ANFS_AGM_STATE_HOME"
  anfs_service_write AGM_WATCH_SVC "$REPLY" __watch || anfs_fail 1 "its unit could not be written"
  anfs_service_load AGM_WATCH_SVC || anfs_fail 1 "its service could not be loaded"
}
cmd___watch_uninstall() { _agm_svc_lib; anfs_service_remove AGM_WATCH_SVC; }

# For ppm install -n (read-only): what __watch_install would put on the machine
cmd___watch_check() {
  local how="launchd agent"
  _agm_svc_lib
  [[ "$(anfs_service_os)" == macos ]] || how="systemd user service"
  anfs_service_file AGM_WATCH_SVC
  echo "a $how ($(anfs_display "$REPLY")) running agm session watch and agm __mirror, anfsd's state kept in agm's (ppm remove anfs/agm takes it away)"
}

# agm installation validate's row: the service, running or not
_agm_watch_finding() {
  local st fix="ppm install -r anfs/agm"
  _agm_svc_lib
  anfs_service_state AGM_WATCH_SVC; st="$REPLY"
  case "$st" in
    running\ *) anfs_finding "session watch" service ok "running, pid ${st#running }" ;;
    loaded) anfs_finding "session watch" service warn "loaded, not running (launchd or systemd starts it again: $(anfs_display "${AGM_WATCH_SVC[log]}"))" ;;
    *) anfs_finding "session watch" service fail "$st: no queued agm session send goes in, no session hook runs" fix="$fix" ;;
  esac
}

# agm session watch [--space S]: the lifecycle from the host's events, for every harness: each
# session's change runs the space's hooks (idle: agm hook run idle; blocked: waiting; exited: stop)
# from the session's directory, and at its idle what waits in its outbox goes in. Runs until the
# host's connection ends (1); agm keeps no index: the friendly names are the labels', each time
cmd_session_watch() {
  local host space="${CLI_OPT[space]:-}" name word dir ev f n st cr o p h c m rcn friendly coord
  local -a find=()
  _agm_host; host="$REPLY"
  if [[ -n "$space" ]]; then _agm_find_labels "$space"; find=("${AGM_FIND[@]}"); fi
  _agm_watch_lock
  declare -A PREV=()
  while IFS=$'\t' read -r name word dir; do
    [[ "$name" != resync ]] || continue
    ev=""
    case "$word" in
      idle) [[ "${PREV[$name]:-}" == idle ]] || ev=idle ;;
      blocked) ev=waiting ;;
      exited) ev=stop ;;
    esac
    PREV[$name]="$word"
    [[ -n "$ev" ]] || continue
    friendly="" coord=""
    _agm_sessions "$host" "${find[@]}"
    while IFS=$'\t' read -r f n st cr o p h c m rcn; do [[ "$n" != "$name" ]] || { friendly="$f"; [[ "$c" != yes ]] || coord="$p"; }; done <<< "$AGM_SESS"
    anfs_item "${friendly:-$name}" "$ev" "$word${dir:+ in $dir}"
    [[ -z "$dir" || ! -d "$dir" ]] || ( cd -- "$dir" && "$0" hook run "$ev" --dir "$dir" </dev/null >/dev/null 2>&1 ) || true
    # at its idle, one message a turn: its own first, then (when it holds its space's coordinator)
    # those sent to the space
    if [[ "$ev" == idle && -n "$friendly" ]]; then
      _agm_outbox "$friendly"
      if [[ -s "$REPLY" || -z "$coord" ]]; then _agm_outbox_flush "$host" "$friendly" "$name"
      else _agm_outbox_flush "$host" "$coord" "$name"
      fi
    fi
    # ended (the program quit, hc kill): what it left running goes with it
    if [[ "$ev" == stop ]]; then _agm_session_sweep "$name"; [[ -z "$REPLY" ]] || anfs_item "${friendly:-$name}" swept "ended what it left running: $REPLY"; fi
  done < <("$host" watch "${find[@]}")
  return 1
}

# --- the end of a session: everything it started (anfs-zx2g6, shortfall 12) ---------------------
#
# A program's own daemons escape its terminal: a harness's background service and its pty
# daemon are re-parented to launchd and outlive `hc kill`. Every program a session host starts has
# ANFS_AGM_SESSION_NAME=<name> in its environment, and what it starts inherits it, so the processes of
# a session are found by that variable, whatever their parent: harness-neutral, nothing to
# declare. A harness whose daemon clears its environment would need its adapter to say more.

# The pids whose environment has ANFS_AGM_SESSION_NAME=<name>, one a line; never this process or its
# ancestors (a command run from inside the session)
_agm_session_pids() {
  local name="$1" p f self=" $$ " q
  [[ "$name" =~ ^[a-z0-9_-]{1,32}$ ]] || return 0
  q=$$
  while [[ -n "$q" && "$q" != 0 && "$q" != 1 ]]; do self+="$q "; q=$(ps -o ppid= -p "$q" 2>/dev/null | tr -d ' '); done
  if [[ -d /proc/self ]]; then
    for f in /proc/[0-9]*/environ; do
      p="${f#/proc/}" p="${p%/environ}"
      [[ "$self" != *" $p "* ]] || continue
      # another user's (0400) is unreadable, one that ended meanwhile is gone: said by nothing
      # (the input's redirection fails before a later 2> applies, so it comes first)
      [[ -r "$f" ]] || continue
      tr '\0' '\n' 2>/dev/null < "$f" | grep -qxF "ANFS_AGM_SESSION_NAME=$name" && printf '%s\n' "$p"
    done
  else
    # macOS: ps -E shows each of your own processes' environment after its command
    ps -A -E -ww -o pid= -o command= 2>/dev/null | awk -v n="ANFS_AGM_SESSION_NAME=$name" -v self="$self" '
      { for (i = 2; i <= NF; i++) if ($i == n) { if (index(self, " " $1 " ") == 0) print $1; break } }'
  fi
  return 0
}

# End what session <name> left running: TERM, then KILL after _AGM_SWEEP_GRACE seconds (default 5);
# the pids it ended, into REPLY
_agm_session_sweep() {
  local name="$1" i left pids
  pids=$(_agm_session_pids "$name")
  REPLY=""
  [[ -n "$pids" ]] || return 0
  REPLY=$(tr '\n' ' ' <<< "$pids"); REPLY="${REPLY% }"
  # shellcheck disable=SC2086
  kill -TERM $pids 2>/dev/null || true
  for (( i = 0; i < ${_AGM_SWEEP_GRACE:-5} * 5; i++ )); do
    left=$(for p in $pids; do ! kill -0 "$p" 2>/dev/null || echo "$p"; done)
    [[ -n "$left" ]] || return 0
    sleep 0.2
  done
  # shellcheck disable=SC2086
  kill -KILL $left 2>/dev/null || true
}

# agm session remove <session>: the host stops it, then what it started is ended too; a headless
# one (its id), or --all of them: lib/anfs/tools/agm/headless.sh
cmd_session_remove() {
  local host name spec="${1:-}" all="${CLI_OPT[all]:-false}"
  if $all; then
    [[ -z "$spec" ]] || cli_usage_err "a session or --all (every headless one), not both"
    _agm_headless_remove
    return
  fi
  [[ -n "$spec" ]] || cli_usage_err "which session (agm session ls), or --all (every headless one)"
  if _agm_headless_word "$spec"; then _agm_headless_remove "$spec"; return; fi
  _agm_host; host="$REPLY"
  _agm_session_find "$host" "$spec" || anfs_fail_next 1 "agm session ls" "no session $spec"
  name="$REPLY"
  local p
  anfs_item_width "$spec" "pid 0000000"
  anfs_change "$spec" remove plan "$name on $AGM_HOST (the host's stop)"
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    anfs_change "pid $p" remove plan "$(ps -o command= -p "$p" 2>/dev/null | cut -c1-50): it carries ANFS_AGM_SESSION_NAME=$name; TERM, then KILL, if it outlives the stop" parent="$spec"
  done < <(_agm_session_pids "$name")
  anfs_changes_plan "Would stop session $spec" "remove stops session $spec ($name) and every process it started" "Stop it?"
  "$host" stop "$name" </dev/null || anfs_fail 1 "$AGM_HOST could not stop $name"
  _agm_session_sweep "$name"
  local ended="$REPLY"
  _agm_start_log "$name"; rm -f -- "$REPLY"
  # its notes in the jobs it worked in (presence.sh: agm:<name>): the person's sandbox is free
  _agm_presence_lib && _agm_presence_end "agm:$name"
  anfs_change "$spec" remove done "$name${ended:+; also ended: $ended}"
  anfs_changes_end "Stopped session $spec"
}
