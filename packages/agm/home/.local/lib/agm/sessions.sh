# agm: the sessions on the session host, their names and labels (anfs-1msga, "Session names and
# labels in herdr-core"), sourced by agm.
#
# A session's NAME is for machines: the space's wsm id and a random suffix (hw276xomqt-k3f9), within
# herdr's 32 characters, never abbreviated, never one that is live. Its LABELS carry the meaning:
#   org      the space's organisation, the first segment of its wsm path (anfs)
#   space    the rest of the path (marketing; none for the organisation's root space)
#   harness  what runs in it (claude)
#   agent    its definition, when one (anfs/coordinator)
#   role     its role, when one (coordinator, writer)
#   model    its model, when one is chosen (claude-opus-5-5)
# Never the harness or the model in the name: several sessions of one harness, or of one harness on
# different models, share a space.
# agm keeps no index of its own: a session is found by its labels through the host's own filter
# (session-host list --label K=V..., herdr's terminal.list labels, as hc ls --label).
# The space is wsm's, from the scope library (anfs_scope_at: wherever WSM_SPACES_HOME is); agm
# starts no session outside an organisation's spaces.
#
# People use FRIENDLY names, resolved through the labels: the space's path for its coordinator
# (anfs/marketing), the path and the role for another role (anfs/marketing/writer), and for a session
# with no role its number in the space, by start order among the live ones (anfs/marketing/2).
# A raw name is taken too.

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
  local path="$1" harness="${2:-}" agent="${3:-}" role="${4:-}" model="${5:-}" rest
  rest="${path#*/}"; [[ "$path" == */* ]] || rest=""
  AGM_LABELS=(--label "org=${path%%/*}")
  [[ -z "$rest" ]] || AGM_LABELS+=(--label "space=$rest")
  [[ -z "$harness" || "$harness" == - ]] || AGM_LABELS+=(--label "harness=$harness")
  [[ -z "$agent" || "$agent" == - ]] || AGM_LABELS+=(--label "agent=$agent")
  [[ -z "$role" || "$role" == - ]] || AGM_LABELS+=(--label "role=$role")
  [[ -z "$model" || "$model" == - ]] || AGM_LABELS+=(--label "model=$model")
}

# The labels that find space <path>'s sessions through the host's filter (--label words), into
# AGM_FIND: org, and space but for the root space (whose sessions have none: the root's are told
# from its sub-spaces' by the path after)
_agm_find_labels() {
  local path="$1" rest
  rest="${path#*/}"; [[ "$path" == */* ]] || rest=""
  AGM_FIND=(--label "org=${path%%/*}")
  [[ -z "$rest" ]] || AGM_FIND+=(--label "space=$rest")
}

# agm's sessions on host <adapter> carrying the labels given (--label K=V..., the host's filter),
# into AGM_SESS: a line each, tab-separated: friendly name, name, status, created (ms), org, space
# path (org[/space]), harness, agent, role, model (- for none). The ad-hoc ones (no role) numbered
# per space by start order (a filter by org, or by org and space, keeps a space whole)
_agm_sessions() {
  local host="$1" raw
  shift
  AGM_SESS=""
  raw=$("$host" list "$@" 2>/dev/null) || raw=""
  [[ -n "$raw" ]] || return 0
  AGM_SESS=$(awk -F'\t' '
    { org = sp = h = ag = ro = mo = ""
      for (i = 4; i <= NF; i++) { k = $i; sub(/=.*/, "", k); v = substr($i, length(k) + 2)
        if (k == "org") org = v; else if (k == "space") sp = v; else if (k == "harness") h = v
        else if (k == "agent") ag = v; else if (k == "role") ro = v; else if (k == "model") mo = v }
      if (org == "") next
      path = org (sp == "" ? "" : "/" sp)
      n++; name[n] = $1; st[n] = $2; cr[n] = $3 + 0; o[n] = org; p[n] = path
      hh[n] = (h == "" ? "-" : h); aa[n] = (ag == "" ? "-" : ag); rr[n] = (ro == "" ? "-" : ro); mm[n] = (mo == "" ? "-" : mo) }
    END {
      # ad-hoc ones: by start order within their space (a stable sort, n is small)
      for (i = 1; i <= n; i++) idx[i] = i
      for (i = 2; i <= n; i++) { j = i; while (j > 1 && cr[idx[j-1]] > cr[idx[j]]) { t = idx[j]; idx[j] = idx[j-1]; idx[j-1] = t; j-- } }
      for (k = 1; k <= n; k++) { i = idx[k]
        if (rr[i] == "coordinator") f = p[i]
        else if (rr[i] != "-") f = p[i] "/" rr[i]
        else f = p[i] "/" (++num[p[i]])
        printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", f, name[i], st[i], cr[i], o[i], p[i], hh[i], aa[i], rr[i], mm[i] } }' <<< "$raw")
}

# The session <spec> names on host <adapter> (a friendly name, or a raw one), into REPLY; 1 when
# none. A friendly name's sessions are its organisation's, through the host's filter
_agm_session_find() {
  local host="$1" spec="${2%/}" f n rest
  REPLY=""
  if [[ "$spec" == */* ]]; then _agm_sessions "$host" --label "org=${spec%%/*}"; else _agm_sessions "$host"; fi
  while IFS=$'\t' read -r f n rest; do
    [[ -n "$f" ]] || continue
    if [[ "$f" == "$spec" || "$n" == "$spec" ]]; then REPLY="$n"; return 0; fi
  done <<< "$AGM_SESS"
  # <space>/coordinator: the coordinator by its role, as agm's older ids wrote it
  if [[ "$spec" == */coordinator ]]; then
    while IFS=$'\t' read -r f n rest; do
      [[ "$f" == "${spec%/coordinator}" && "$rest" == *$'\t'coordinator$'\t'* ]] && { REPLY="$n"; return 0; }
    done <<< "$AGM_SESS"
  fi
  return 1
}

# The live session of space <path>'s role <role>, by its labels, into REPLY; 1 when none
_agm_session_of_role() {
  local path="$1" role="$2" f n st cr o p h a r m
  REPLY=""
  while IFS=$'\t' read -r f n st cr o p h a r m; do
    [[ "$p" == "$path" && "$r" == "$role" ]] && { REPLY="$n"; return 0; }
  done <<< "$AGM_SESS"
  return 1
}

# The live names among AGM_SESS, one a line, into REPLY
_agm_session_names() { REPLY=$(cut -f2 <<< "$AGM_SESS"); }

cmd_session_list() {
  local host f n st cr o p h a r m since
  _agm_host; host="$REPLY"
  _agm_sessions "$host"
  while IFS=$'\t' read -r f n st cr o p h a r m; do
    [[ -n "$f" ]] || continue
    since=-
    (( cr > 0 )) && since=$(TZ=UTC date -r $(( cr / 1000 )) +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || TZ=UTC date -d "@$(( cr / 1000 ))" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo -)
    anfs_row "$f" "$n" "$st" "${h/#-/}" "${r/#-/}" "$since" "$o" "$p" "${a/#-/}" "${m/#-/}" "$AGM_HOST"
  done <<< "$AGM_SESS" | anfs_table
}

# agm session new [harness] [--dir D] [--role R] [--model M] [--keep]: a session of the harness's command in
# the space at D, named and labelled (what the herdr template runs for `hc run claude`). Without
# --role it is ad-hoc: numbered in the space. Its environment is the host's own (your login
# shell's), as a terminal you open is
cmd_session_new() {
  local h="${1:-claude}" dir="${CLI_OPT[dir]:-$PWD}" role="${CLI_OPT[role]:-}" model="${CLI_OPT[model]:-}" host cmd friendly name f n rest
  local -a keep=() margs=()
  [[ -z "$model" ]] || { [[ "$model" =~ ^[A-Za-z0-9][A-Za-z0-9._:/@-]*$ ]] || anfs_fail 64 "--model $model: no model name"; margs=(--model "$model"); }
  [[ "${CLI_OPT[keep]:-false}" != true ]] || keep=(--keep)
  [[ -d "$dir" ]] || anfs_fail 1 "no directory $dir"
  dir=$(cd -- "$dir" && pwd)
  [[ -z "$role" || "$role" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || anfs_fail 64 "--role $role: a-z 0-9 - _"
  if ! anfs_scope_at "$dir" || [[ -z "$ANFS_SCOPE_SPACE" ]]; then
    anfs_fail_next 1 "wsm ls" "$dir is in no organisation's space: agm starts sessions only in a space (cd into one)"
  fi
  [[ -n "$ANFS_SCOPE_SID" ]] || anfs_fail_next 1 "wsm id --new" "space $ANFS_SCOPE_SPACE has no id: a session's name is the space's id"
  _agm_harnesses false
  cmd="${AGM_HCMD[$h]:-}"
  [[ -n "$cmd" ]] || anfs_fail_next 69 "agm harness ls" "no harness $h is installed"
  # by its path: hc would take a bare name of a template (claude's) for that template
  cmd=$(command -v -- "$cmd" 2>/dev/null) && [[ "$cmd" == /* ]] || anfs_fail 69 "harness $h: ${AGM_HCMD[$h]} is not on PATH"
  _agm_host; host="$REPLY"
  _agm_find_labels "$ANFS_SCOPE_SPACE"
  _agm_sessions "$host" "${AGM_FIND[@]}"
  if [[ -n "$role" ]] && _agm_session_of_role "$ANFS_SCOPE_SPACE" "$role"; then
    anfs_fail_next 75 "agm attach $ANFS_SCOPE_SPACE${role:+/$role}" "$ANFS_SCOPE_SPACE's $role runs already ($REPLY)"
  fi
  # the names live anywhere on the host: the new one clashes with none
  _agm_sessions "$host"; _agm_session_names; _agm_name_new "$ANFS_SCOPE_SID" "$REPLY"; name="$REPLY"
  _agm_labels "$ANFS_SCOPE_SPACE" "$h" "" "$role" "$model"
  "$host" start "$name" --cwd "$dir" ${keep[@]+"${keep[@]}"} "${AGM_LABELS[@]}" -- "$cmd" ${margs[@]+"${margs[@]}"} </dev/null >/dev/null ||
    anfs_fail 1 "$AGM_HOST could not start $h in $ANFS_SCOPE_SPACE"
  _agm_sessions "$host" "${AGM_FIND[@]}"
  friendly="$name"
  while IFS=$'\t' read -r f n rest; do [[ "$n" != "$name" ]] || friendly="$f"; done <<< "$AGM_SESS"
  anfs_item "$friendly" started "$h on $AGM_HOST, as $name"
  anfs_next "agm attach $friendly"
}
