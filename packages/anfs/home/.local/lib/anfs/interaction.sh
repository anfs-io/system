#!/usr/bin/env bash
# anfs: `anfs interaction`, candidates for a structured exchange between agents or layers, noted as
# they are met, so that a contract (agents/07) is shaped later from real cases
#
#   anfs interaction note --kind K --layers A,B --what TEXT [--why TEXT] [--cost TEXT]
#                         [--rot high|medium|low] [--link REF]...      one line appended
#   anfs interaction list [--since WHEN] [--kind K] [--layer L]        AT SPACE KIND LAYERS ROT WHAT
#
# THE FILE: ${XDG_STATE_HOME:-~/.local/state}/anfs/interactions/<YYYY-MM>.jsonl (UTC month), one JSON
# object per line, never rewritten, appended in one write(2) with O_APPEND (cat), at most 4096
# bytes (more is refused), as events.sh writes the event log. No event type yet: the file is the
# record. A line:
#
#   {"at":"<UTC, ms>Z","id":"<UUIDv7>","space":"<space id>","spacepath":"<wsm path>",
#    "role":"<role>","actor":"<who>","session":"<CLAUDE_CODE_SESSION_ID>","kind":"<kind>",
#    "layers":["<layer>",...],"what":"...","why":"...","cost":"...","rot":"<rot>","links":[...]}
#
# Optional members are left out when they have no value. WHERE it is noted from is resolved as an
# event's is (anfs_emit, events.sh): ANFS_SPACE (a space path), else the nearest space.yml at or
# above the current directory, else the host scope (no space members). The role is ANFS_AS's
# (<space path>/<role>), the actor events.sh's (_anfs_ev_actor). Text is one line, valid UTF-8,
# no control character (events.sh's _anfs_ev_text_ok).
#
# IN A DISPATCHED RUN (ANFS_RUN set) STATE is outside the run's sandbox and there is no spool type
# for it yet: `note` prints the line it would append, warns, and exits 0.
#
# Functions only, the bash floor. Needs paths.sh, log.sh, cli.sh, table.sh and events.sh, which
# anfs sources.

ANFS_INTERACTIONS_HOME="$ANFS_STATE_HOME/interactions"
ANFS_INTERACTION_KINDS="ask dialogue relay workaround other"
ANFS_INTERACTION_ROTS="high medium low"

anfs_interaction_cli() {
  cli_group interaction "Candidates for a structured exchange between agents or layers

Candidates for a structured exchange between agents or layers: noted
as they are met, read back to shape the contract"
  cli_cmd "interaction note" "Note one candidate

Note one candidate: a line appended to
~/.local/state/anfs/interactions/<YYYY-MM>.jsonl, with the space and role it
is run from and the session. Changes nothing else and asks nobody. In a
dispatched run it prints the line instead (a warning, exit 0)" \
    --opt "--kind INTERACTION-KIND: ask, dialogue, relay, workaround or other (required)" \
    --opt "--layers LAYERS: The layers it is between, comma-separated: anfs,cnfs (required)" \
    --opt "--what TEXT: What happened, one line (required)" \
    --opt "--why TEXT: Why a structured exchange would pay" \
    --opt "--cost TEXT: What it cost as it happened: person relays, days waiting, tokens, rework" \
    --opt "--rot ROT: Return on tokens of a structured exchange: high, medium or low" \
    --opt "--link REF: A path, URL or id it is about; may be repeated"
  cli_cmd "interaction list" "The candidates noted, newest last

The candidates noted, newest last: AT SPACE KIND LAYERS ROT WHAT, then
N candidates on a terminal. --json: the records as written" --alias ls \
    --opt "--since WHEN: Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)" \
    --opt "--kind INTERACTION-KIND: Only this kind" \
    --opt "--layer LAYER: Only those between this layer and another"
}

complete_interaction_kind() { printf '%s\n' $ANFS_INTERACTION_KINDS; }
complete_rot() { printf '%s\n' $ANFS_INTERACTION_ROTS; }

# One line of text for --<name>, checked; usage error when it is not
_anfs_ix_text() {
  [[ "$2" != *$'\n'* ]] || cli_usage_err "--$1 is one line"
  _anfs_ev_text_ok "$2" "--$1" || cli_usage_err "$_ANFS_EV_WHY"
}

# A JSON member ,"<key>":<string> for a non-empty <value>, appended to _IX_LINE
_anfs_ix_member() {
  [[ -n "$2" ]] || return 0
  _anfs_ev_str "$2"
  _IX_LINE+=",\"$1\":$REPLY"
}

cmd_interaction_note() {
  local kind="${CLI_OPT[kind]:-}" layers="${CLI_OPT[layers]:-}" what="${CLI_OPT[what]:-}"
  local why="${CLI_OPT[why]:-}" cost="${CLI_OPT[cost]:-}" rot="${CLI_OPT[rot]:-}" links="${CLI_OPT[link]:-}"
  local l arr="" sid="" spath="" role="" actor us ms t id file n
  local -a ls=()
  [[ -n "$kind" ]] || cli_usage_err "--kind is required ($ANFS_INTERACTION_KINDS)"
  [[ " $ANFS_INTERACTION_KINDS " == *" $kind "* ]] || cli_usage_err "--kind is one of: $ANFS_INTERACTION_KINDS"
  [[ -n "$layers" ]] || cli_usage_err "--layers is required: the layers it is between, comma-separated"
  [[ -n "$what" ]] || cli_usage_err "--what is required: what happened, one line"
  [[ -z "$rot" || " $ANFS_INTERACTION_ROTS " == *" $rot "* ]] || cli_usage_err "--rot is one of: $ANFS_INTERACTION_ROTS"
  _anfs_ix_text what "$what"
  _anfs_ix_text why "$why"
  _anfs_ix_text cost "$cost"
  IFS=, read -ra ls <<< "$layers"
  for l in ${ls[@]+"${ls[@]}"}; do
    l="${l#"${l%%[![:space:]]*}"}" l="${l%"${l##*[![:space:]]}"}"
    [[ -n "$l" ]] || continue
    [[ "$l" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || cli_usage_err "--layers: '$l' is not a layer name (a-z0-9._-)"
    arr+="${arr:+,}\"$l\""
  done
  [[ -n "$arr" ]] || cli_usage_err "--layers names no layer"
  while IFS= read -r l; do [[ -z "$l" ]] || _anfs_ix_text link "$l"; done <<< "$links"

  # Where from: as an event's (events.sh)
  if [[ -n "${ANFS_SPACE:-}" ]]; then
    if anfs_events_space_named "$ANFS_SPACE"; then sid="$ANFS_EV_SID" spath="$ANFS_EV_SPATH"
    else anfs_warn "ANFS_SPACE=$ANFS_SPACE names no space: noted in the host scope"
    fi
  elif anfs_events_space_at "$PWD"; then sid="$ANFS_EV_SID" spath="$ANFS_EV_SPATH"
  fi
  if [[ -n "$spath" ]]; then _anfs_ev_text_ok "$spath" spacepath || spath=""; fi
  if [[ -n "${ANFS_AS:-}" ]]; then
    role="${ANFS_AS##*/}"
    [[ "$ANFS_AS" == */* && "$role" =~ ^[a-z0-9][a-z0-9._-]*$ ]] ||
      { anfs_warn "ANFS_AS=$ANFS_AS is not <space path>/<role>: noted without a role"; role=""; }
  fi
  _anfs_ev_actor; actor="$REPLY"

  if [[ -n "${ANFS_EVENTS_TEST_MS:-}" ]]; then ms="$ANFS_EVENTS_TEST_MS"
  else us="${EPOCHREALTIME//[!0-9]/}"; ms=$(( 10#$us / 1000 ))
  fi
  anfs_uuid7 "$ms"; id="$REPLY"
  TZ=UTC printf -v t '%(%Y-%m-%dT%H:%M:%S)T' $(( ms / 1000 ))
  printf -v t '%s.%03dZ' "$t" $(( ms % 1000 ))

  _IX_LINE="{\"at\":\"$t\",\"id\":\"$id\""
  _anfs_ix_member space "$sid"
  _anfs_ix_member spacepath "$spath"
  _anfs_ix_member role "$role"
  _anfs_ix_member actor "$actor"
  _anfs_ix_member session "${CLAUDE_CODE_SESSION_ID:-}"
  _anfs_ix_member kind "$kind"
  _IX_LINE+=",\"layers\":[$arr]"
  _anfs_ix_member what "$what"
  _anfs_ix_member why "$why"
  _anfs_ix_member cost "$cost"
  _anfs_ix_member rot "$rot"
  if [[ -n "$links" ]]; then
    arr=""
    while IFS= read -r l; do [[ -z "$l" ]] || { _anfs_ev_str "$l"; arr+="${arr:+,}$REPLY"; }; done <<< "$links"
    _IX_LINE+=",\"links\":[$arr]"
  fi
  _IX_LINE+="}"
  n=$(LC_ALL=C; printf '%s' "${#_IX_LINE}")
  (( n + 1 <= ANFS_EVENT_MAX )) || anfs_die "the note is $(( n + 1 )) bytes, over $ANFS_EVENT_MAX: keep it short"

  if [[ -n "${ANFS_RUN:-}" ]]; then
    printf '%s\n' "$_IX_LINE"
    anfs_warn "in a dispatched run (ANFS_RUN): not noted, STATE is outside the run's sandbox; the line above is what would be"
    return 0
  fi
  file="$ANFS_INTERACTIONS_HOME/${t:0:7}.jsonl"
  mkdir -p -- "$ANFS_INTERACTIONS_HOME" 2>/dev/null || anfs_die "cannot make $(anfs_display "$ANFS_INTERACTIONS_HOME")"
  # One write(2), O_APPEND
  cat >> "$file" <<< "$_IX_LINE" 2>/dev/null || anfs_die "cannot append to $(anfs_display "$file")"
  if anfs_json_on; then printf '%s\n' "$_IX_LINE"
  else anfs_info "noted $id in $(anfs_display "$file")"
  fi
}

# A record's string array <key> as its items joined by commas, into REPLY
_anfs_ix_list() {
  local re='[{,]"'"$1"'":\[([^]]*)\]' s
  REPLY=""
  [[ "$2" =~ $re ]] || return 0
  s="${BASH_REMATCH[1]}"
  s="${s//\"/}"
  REPLY="$s"
}

cmd_interaction_list() {
  local since="" kind="${CLI_OPT[kind]:-}" layer="${CLI_OPT[layer]:-}" f line at sp sid role lay k rot
  local -a lines=() rows=() recs=()
  if [[ -n "${CLI_OPT[since]:-}" ]]; then
    anfs_events_since "${CLI_OPT[since]}" || cli_usage_err "--since takes 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]]"
    since="$REPLY"
  fi
  [[ -z "$kind" || " $ANFS_INTERACTION_KINDS " == *" $kind "* ]] || cli_usage_err "--kind is one of: $ANFS_INTERACTION_KINDS"
  # Month files sort by name: oldest first, and each is in append order
  for f in "$ANFS_INTERACTIONS_HOME"/[0-9][0-9][0-9][0-9]-[0-9][0-9].jsonl; do
    [[ -f "$f" ]] || continue
    [[ -z "$since" || ! "${f##*/}" < "${since:0:7}" ]] || continue
    mapfile -t lines < "$f"
    for line in ${lines[@]+"${lines[@]}"}; do
      [[ "$line" == "{"*"}" ]] || continue
      _anfs_ev_attr at "$line"; at="$REPLY"
      [[ -n "$at" ]] || continue
      [[ -z "$since" || ! "$at" < "$since" ]] || continue
      _anfs_ev_attr kind "$line"
      [[ -z "$kind" || "$REPLY" == "$kind" ]] || continue
      k="$REPLY"
      _anfs_ix_list layers "$line"; lay="$REPLY"
      [[ -z "$layer" || ",$lay," == *",$layer,"* ]] || continue
      _anfs_ev_attr spacepath "$line"; sp="$REPLY"
      _anfs_ev_attr space "$line"; sid="$REPLY"
      _anfs_ev_attr role "$line"; role="$REPLY"
      sp="${sp:-${sid:-host}}${role:+ as $role}"
      _anfs_ev_attr rot "$line"; rot="$REPLY"
      _anfs_ev_attr what "$line"
      recs+=("$line")
      rows+=("$(anfs_row "${at:0:19}Z" "$sp" "$k" "$lay" "$rot" "$REPLY")")
    done
  done
  if anfs_json_on; then
    local IFS=,
    printf '[%s]\n' "${recs[*]}"
    return 0
  fi
  if (( ${#rows[@]} )); then printf '%s\n' "${rows[@]}"; fi | anfs_table "AT SPACE KIND LAYERS ROT WHAT" "at space kind layers rot what"
  [[ "${ANFS_TABLE:-}" == aligned || ( -z "${ANFS_TABLE:-}" && -t 1 ) ]] || return 0
  if (( ${#rows[@]} == 1 )); then echo "1 candidate"; else printf '%d candidates\n' "${#rows[@]}"; fi
}
