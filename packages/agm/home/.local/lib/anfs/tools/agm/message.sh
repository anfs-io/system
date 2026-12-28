#!/usr/bin/env bash
# agm message: the messages for a space's coordinator and for the person (anfs-iwpr3). One entry is
# a message: an approval to give (a step of landing a run's work, or a policy change: anfsd's
# lander asks it), work nobody handled (an event a route matched that no headless session took, or a
# run's outcome anfsd left to the person), a report or a note (one space's coordinator to
# another's, sent here). The space is its address; the coordinator or the person reads it; NATS
# only carries it.
#
#   message list [SPACE] [--to person] [--all]
#                              MESSAGE KIND SPACE FOR WHAT AGE STATUS: the messages of the space at .
#                              (or SPACE): its coordinator's notes and reports, and what of it
#                              waits on the person; --to person: the person's, every space's.
#                              --all: the last 30 days, answered too. On a terminal a count
#                              follows (3 waiting). The standard list flags (--kind=approval,
#                              --for=person, --space='lgat,lgat/*', --json)
#   message show <id> [--diff] [--log]
#                              one message: an approval's step and why it is the person's, its
#                              trigger, run, repos, commits, diffstat, verify:'s result and the
#                              exact commands approve runs; unhandled work's route, trigger, state;
#                              a note's sender and text. How to answer it last
#   message answer <id> <verb> an approval: approve [--through install|push] [--wait S] or refuse
#                              [--reason T] (anfsd performs it, as the record lists; a policy, a
#                              push under push: person and --through push are typed back at the
#                              terminal); unhandled work: redispatch [--note T] (agm session create --event)
#                              or dismiss [--reason T]; a note or a report: done [--reason T].
#                              Asks first but for done (-y does not). Refused inside a run but
#                              for done
#   message send --to SPACE [--kind note|report] <text...>|-
#                              a note to SPACE's coordinator (- reads the text from stdin): kept
#                              in agm's state, message.sent in SPACE's log (its coordinator wakes)
#   message send --to person --ask merge|install|push --job J [--repo R]...
#                              an approval asked for a job worked in by hand (no run, no verify:),
#                              in the space at .: anfsd records it and performs it once given
#   message count [--json]     what waits on the person, counted per space (anfsd's summary;
#                              --json: its line as written, the prompt hook's read)
#
# TRANSPORT: an approval and unhandled work are anfsd's records, read from the bus (anfsd's
# approval, run, unhandled and summary keys, as agm's watch keeps them: lib/anfs/tools/agm/anfsd.sh);
# an answer and an ask are events on the bus (anfs-1e99h): message.answered (kind approval or
# unhandled) and message.sent (kind approval), written into the event log (anfs_event_log
# --strict), which anfsd ships and acts on (only its host's lines that no run wrote). A note is
# agm's own: $ANFS_AGM_STATE_HOME/messages/<id>.json, its answer <id>.answer.json (made exclusively),
# and message.sent and message.answered in the recipient space's log.
#
# An id is a message's id or its last 8 characters. Sourced by agm after lib/anfs/tools/agm/anfsd.sh and
# headless.sh (_ag_anfsd, _agm_headless_create, _agm_headless_logs).

AGM_MESSAGES_HOME="$ANFS_AGM_STATE_HOME/messages"
# A note's text: at most this many bytes (its record is agm's; the event carries its first line)
AGM_MESSAGE_MAX=65536

cli_group message "Messages for a space's coordinator and the person" --default list
cli_cmd "message list" "The messages of a space, or the person's: MESSAGE KIND SPACE FOR WHAT AGE STATUS

The messages of the space at . (or SPACE): the notes and reports sent to its
coordinator, and what of the space waits on the person; --to person: the
person's, every space's. KIND is approval (a step of landing work: merge,
install, push, or a policy change), unhandled (an event a route matched that
no run took, or a run whose verify: failed again or that needs a decision),
report or note. FOR is who answers it: person or coordinator. --all: the last
30 days, answered and dismissed too. On a terminal a count follows (3
waiting)" \
  --opt "--to TO: person (the person's, every space's) or a SPACE" \
  --opt "-a --all: The last 30 days, answered too" --arg "[space]" \
  --example "agm message ls" --example "agm message ls --to person --kind=approval" \
  --table "MESSAGE:message KIND:kind SPACE:space FOR:for WHAT:what AGE:age STATUS:status :id :step :run :from :state"
cli_cmd "message show" "One message: what it is, why it is its reader's, how to answer it

One message: an approval's step and why it is the person's, the trigger,
the run and its summary, per repo the commits and the diffstat, verify:'s
result, the exact commands approve runs and what follows; unhandled work's
route, trigger and state; a note's sender and text. Then how to answer it" \
  --opt "--diff: An approval's full diff" --opt "--log: The headless session's log (agm session logs)" --arg "id" \
  --detail-json records --detail "id:Name kind step terminal route state space for from sent answered result asked_by \
trigger run redispatched_by verdict summary text policy{} policy.in_force policy.file policy.detail approve \
repos[name] commits diffstat space_yml verify verify_log approve_runs by_hand[] then[] dismissed answer diff files"
cli_cmd "message answer" "Answer a message: approve or refuse, redispatch or dismiss, done

Answer a message. An approval: approve (anfsd performs the step with the
commands show lists, then this says what happened per step, what is left by
hand and what follows; exit 1 when a step failed) or refuse (the run ends
canceled, its job stays). A policy change, a push under push: person and
--through push are typed back at the terminal (never with -y). Unhandled
work: redispatch (a headless session for the event after all: agm session
create --event) or dismiss (nobody will handle it). A note or a report: done" \
  --opt "--through STEP: approve: also give the run's later steps now (install, push)" \
  --opt "--reason TEXT: refuse, dismiss, done: why" \
  --opt "--note TEXT: redispatch: appended to the run's prompt (what you decided)" \
  --opt "--via VIA: Who answers through (cli; ui: the ui's grant)" \
  --opt "--wait SECONDS: approve, refuse: how long to wait for anfsd (default 60; 0: do not wait)" \
  --opt "-y --yes: Do not ask" --arg "id" --arg "verb" \
  --example "agm message answer 0a1b2c3d approve" --example "agm message answer 0a1b2c3d done --reason fixed"
cli_cmd "message send" "Send a note or a report to a space's coordinator, or ask for an approval

Send a note (or, --kind report, a report) to SPACE's coordinator: kept by
agm, and message.sent in SPACE's log, which wakes its coordinator. - reads
the text from stdin. --to person --ask merge|install|push --job J: ask the
person for a step of a job worked in by hand (no run, no verify:), in the
space at . (its coordinator hears the outcome)" \
  --opt "--to TO: A SPACE, or person (with --ask)" \
  --opt "--kind KIND: note (the default) or report" \
  --opt "--ask STEP: Ask the person for merge, install or push of --job" \
  --opt "--job JOB: The job (agm job ls)" --opt "--repo REPO...: One of its repos (again for more)" \
  --space "space: The space it is sent from (default: ANFS_SPACE, else the current directory's)" \
  --arg "[text...]" \
  --example "agm message send --to anfs 'agm apply drops a skill: see lgat-x1y2z'" \
  --example "agm message send --to anfs --kind report - < report.md"
cli_cmd "message count" "What waits on the person, counted per space

What waits on the person, counted per space: the total, and per space its
approvals, its unhandled work, the oldest and the first two items. --json is
anfsd's summary as it keeps it, one line: {\"v\":1,\"total\":N,\"spaces\":{\"<space id>\":
{\"space\",\"approvals\",\"unhandled\",\"oldest\",\"items\"}}}, its keys in that order (a
session's prompt hook reads it without a JSON parser)" --result records

# Completion: the ids of what waits, and the verbs
complete_id() {
  local id f
  while IFS=$'\t' read -r id _; do [[ -z "$id" ]] || printf '%s\n' "${id: -8}"; done < <(_agm_ad_approvals 2>/dev/null)
  while IFS="$ANFS_US" read -r id _; do [[ -z "$id" ]] || printf '%s\n' "${id: -8}"; done < <(_agm_ad_unhandled 2>/dev/null)
  for f in "$AGM_MESSAGES_HOME"/*.json; do
    [[ -f "$f" && "$f" != *.answer.json ]] || continue
    f="${f##*/}"; f="${f%.json}"; printf '%s\n' "${f: -8}"
  done
}
complete_verb() { printf '%s\n' approve refuse redispatch dismiss done; }

# --- the parts ------------------------------------------------------------------------------------

_am_v() { [[ "$1" == - ]] && REPLY="" || REPLY="$1"; }

# An ISO time (UTC) to epoch seconds, into REPLY
_am_epoch() {
  local t="${1%%.*}"
  t="${t%Z}"
  if [[ "$(uname)" == Darwin ]]; then REPLY=$(TZ=UTC date -j -f '%Y-%m-%dT%H:%M:%S' "$t" +%s 2>/dev/null) || REPLY=0
  else REPLY=$(date -u -d "$t" +%s 2>/dev/null) || REPLY=0
  fi
}

_am_age() {
  local s="$1"
  if (( s < 60 )); then REPLY="${s}s"
  elif (( s < 3600 )); then REPLY="$(( s / 60 ))m"
  elif (( s < 86400 )); then REPLY="$(( s / 3600 ))h"
  else REPLY="$(( s / 86400 ))d"
  fi
}

_am_now() {
  local us="${EPOCHREALTIME//[!0-9]/}" ms t
  ms=$(( 10#$us / 1000 ))
  TZ=UTC printf -v t '%(%Y-%m-%dT%H:%M:%S)T' $(( ms / 1000 ))
  printf -v REPLY '%s.%03dZ' "$t" $(( ms % 1000 ))
}

# An answer to an approval or unhandled work is the person's (or an answerer outside any run):
# a run asks through its summary
_am_not_in_run() {
  [[ -z "${ANFS_RUN:-}" ]] || anfs_fail 1 "refused: ANFS_RUN is set (run $ANFS_RUN): a run cannot $1"
}

# One JSON field of a JSON text, "" when absent
_am_f() { yq -p json -oy -r "$1 // \"\"" <<< "$2" 2>/dev/null || true; }

# The space a list is for: SPACE (a path, a space id, a bare name from the directory), else the
# active space (scope.sh's: ANFS_SPACE, the directory): its id into AM_SID, its path into AM_SPATH
_am_space() {
  local name="${1:-}" rc=0
  AM_SID="" AM_SPATH=""
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if [[ -n "$name" ]]; then
    anfs_active_space --space "$name" --quiet || anfs_fail_next 2 "wsm ls" "no space $name"
  else
    _ANFS_SPACE_OPT="" anfs_active_space || rc=$?
    (( rc != 2 )) || anfs_fail_next 2 "wsm ls" "$_ANFS_ACTIVE_WHY"
    (( rc == 0 )) || cli_usage_err "no space at . (give a SPACE, set ANFS_SPACE, or --to person for the person's)"
  fi
  [[ -n "$_ANFS_ACTIVE_SID" ]] || anfs_fail_next 1 "wsm id create ${_ANFS_ACTIVE_SPACE:-<space>}" "the space ${_ANFS_ACTIVE_SPACE:-${name:-at .}} has no id: it has no messages"
  AM_SID="$_ANFS_ACTIVE_SID" AM_SPATH="$_ANFS_ACTIVE_SPACE"
}

# Who answers or sends: the actor as the events record them (the session), into AM_ACTOR
_am_who() {
  _anfs_ev_actor; AM_ACTOR="$REPLY"
}

# The notes: every record, oldest first, as tab-separated fields: id kind to to_id from sent
# answered (- or its verb) and its first line (- when none)
_am_notes() {
  local -a files=()
  local f
  for f in "$AGM_MESSAGES_HOME"/*.json; do
    [[ -f "$f" && "$f" != *.answer.json ]] && files+=("$f")
  done
  (( ${#files[@]} )) || return 0
  local id kind to tid from sent line
  while IFS=$'\t' read -r id kind to tid from sent line; do
    [[ -n "$id" ]] || continue
    if [[ -f "$AGM_MESSAGES_HOME/$id.answer.json" ]]; then
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$kind" "$to" "$tid" "$from" "$sent" "$(yq -p json -oy -r '.verb // "done"' "$AGM_MESSAGES_HOME/$id.answer.json" 2>/dev/null || echo done)" "$line"
    else
      printf '%s\t%s\t%s\t%s\t%s\t%s\t-\t%s\n' "$id" "$kind" "$to" "$tid" "$from" "$sent" "$line"
    fi
  done < <(yq -p json -o tsv '[.id, .kind, .to, .to_id, .from, .sent, (.text // "" | split("\n") | .[0] // "")] |
    map(. // "" | tostring | sub("\t"; " ") | sub("^$"; "-"))' "${files[@]}" | LC_ALL=C sort)
}

# A message by its id or last 8 characters: AM_KIND (approval, unhandled, note) and AM_ID; dies
# when there is none, or several
_am_find() {
  local q="$1" id rc=0
  local -a found=() kinds=()
  [[ "$q" =~ ^[0-9a-f-]{8,36}$ ]] || anfs_fail 64 "'$q' is not a message id (its last 8 characters do)"
  _agm_ad_approval_find "$q" || rc=$?
  case "$rc" in
    0) found+=("$REPLY") kinds+=(approval) ;;
    2) anfs_fail 2 "$q names $REPLY approvals: give more of the id" ;;
  esac
  while IFS="$ANFS_US" read -r id _; do
    [[ "$id" == *"$q" ]] && found+=("$id") kinds+=(unhandled)
  done < <(_agm_ad_unhandled)
  while IFS=$'\t' read -r id _; do
    [[ "$id" == *"$q" ]] && found+=("$id") kinds+=(note)
  done < <(_am_notes)
  case "${#found[@]}" in
    1) AM_ID="${found[0]}" AM_KIND="${kinds[0]}" ;;
    0) anfs_fail_next 2 "agm message ls --all" "no message $q" ;;
    *) anfs_fail 2 "$q names ${#found[@]} messages: give more of the id" ;;
  esac
}

# The rows into the table; on a terminal (the table's aligned form) then a count of the rows it
# shows (the list flags applied), `N waiting` (--all: `N in the last 30 days`); piped and --json
# the rows alone
_am_table() {
  local out n=0
  if anfs_json_on || ! [[ "${_ANFS_TABLE:-}" == aligned || ( -z "${_ANFS_TABLE:-}" && -t 1 ) ]]; then
    anfs_table
    return
  fi
  out=$(_ANFS_TABLE=aligned anfs_table) || return
  if [[ -n "$out" ]]; then
    printf '%s\n' "$out"
    n=$(( $(wc -l <<< "$out") - 1 ))
  fi
  if $1; then printf '%d in the last 30 days\n' "$n"; else printf '%d waiting\n' "$n"; fi
}

# --- list -----------------------------------------------------------------------------------------

cmd_message_list() {
  local all="${CLI_OPT[all]:-false}" to="${CLI_OPT[to]:-}" sid="" person=false now
  local id step state space asid run req term what st t age
  local reason rule etype subj held dism odet kind tname tid from sent ans line
  [[ -z "$to" || -z "${1:-}" || "$to" == "$1" ]] || cli_usage_err "a SPACE or --to, not both"
  if [[ "$to" == person ]]; then person=true
  else _am_space "${1:-$to}"; sid="$AM_SID"
  fi
  now=$EPOCHSECONDS
  {
    while IFS=$'\t' read -r id step state space asid run req term what; do
      [[ -n "$id" ]] || continue
      $person || [[ "$asid" == "$sid" ]] || continue
      _am_epoch "$req"; t=$REPLY
      if $all; then (( now - t < 30 * 86400 )) || continue
      else [[ "$state" == requested ]] || continue
      fi
      _am_age $(( now - t )); age="$REPLY"
      st="$state"
      [[ "$state" != requested || "$term" != true ]] || st="requested (at a terminal)"
      _am_v "$run"; run="$REPLY"
      anfs_row "${id: -8}" approval "$space" person "$step $what" "$age" "$st" "$id" "$step" "$run" anfsd "$state"
    done < <(_agm_ad_approvals)
    while IFS="$ANFS_US" read -r id state reason rule space asid etype subj held t dism odet; do
      [[ -n "$id" ]] || continue
      $person || [[ "$asid" == "$sid" ]] || continue
      _am_epoch "$t"; t=$REPLY
      if $all; then (( now - t < 30 * 86400 )) || continue
      else [[ "$dism" == 0 ]] || continue
      fi
      _am_age $(( now - t )); age="$REPLY"
      _am_v "$subj"; subj="$REPLY"
      if [[ "$state" == submitted ]]; then what="$etype${subj:+ $subj} for $rule (held: $held)" st=held
      elif [[ "$state" == rejected ]]; then what="$etype${subj:+ $subj} for $rule ($reason)" st=rejected
      else
        # an outcome anfsd put here: a verify: that failed again, or a decision
        what="$etype${subj:+ $subj} for $rule ($odet)"
        if [[ "$state" == failed ]]; then st=failed; else st=decide; fi
      fi
      [[ "$dism" == 0 ]] || st=dismissed
      anfs_row "${id: -8}" unhandled "$space" person "$what" "$age" "$st" "$id" dispatch "$id" anfsd "$st"
    done < <(_agm_ad_unhandled)
    # notes and reports are a coordinator's, never the person's
    if ! $person; then
      while IFS=$'\t' read -r id kind tname tid from sent ans line; do
        [[ -n "$id" && "$tid" == "$sid" ]] || continue
        _am_epoch "$sent"; t=$REPLY
        if $all; then (( now - t < 30 * 86400 )) || continue
        else [[ "$ans" == - ]] || continue
        fi
        _am_age $(( now - t )); age="$REPLY"
        _am_v "$line"; line="$REPLY"
        (( ${#line} <= 72 )) || line="${line:0:69}..."
        if [[ "$ans" == - ]]; then st=new; else st="$ans"; fi
        anfs_row "${id: -8}" "$kind" "$tname" coordinator "$from: $line" "$age" "$st" "$id" "" "" "$from" "$st"
      done < <(_am_notes)
    fi
  } | _am_table "$all"
}

# --- show -----------------------------------------------------------------------------------------

cmd_message_show() {
  _am_find "$1"
  case "$AM_KIND" in
    approval) _am_show_approval "$AM_ID" ;;
    unhandled) _am_show_unhandled "$AM_ID" ;;
    note) _am_show_note "$AM_ID" ;;
  esac
}

_am_show_approval() {
  local id="$1" a run rec="" dir
  _agm_ad_approval "$id" || anfs_die "no record of approval ${id: -8}"; a="$REPLY"
  run=$(_am_f .run "$a") dir=$(_am_f .dir "$a")
  [[ -z "$run" ]] || ! _agm_ad_run "$run" || rec="$REPLY"
  if anfs_json_on; then
    # the record as anfsd keeps it (its files' parts are the bus value's own keys)
    printf '{"kind":"approval","approval":%s,"run":%s}\n' "$a" "${rec:-null}" |
      yq -p json -o json -I0 '.verify_tail = (.approval.verify_tail // []) | .approval |= del(.verify_tail, .commits, .diffstat, .dir)'
    return 0
  fi
  if ${CLI_OPT[log]:-false}; then
    [[ -n "$run" ]] || anfs_die "${id: -8} has no run (an approval asked for by hand)"
    _agm_headless_logs "$run"
    return
  fi
  local step state space policy term req ans r x
  IFS=$'\t' read -r step state space policy term req < <(yq -p json -o tsv '[.step, .state, .space, .policy,
    (.terminal // false | tostring), .requested] | map(. // "" | tostring | sub("^$"; "-"))' <<< "$a")
  anfs_field id "$id"
  anfs_field kind approval
  anfs_field step "$step" "$( case "$policy" in auto) echo "anfsd answers it (policy auto)" ;; *) echo "yours: $policy" ;; esac)"
  [[ "$term" != true ]] || anfs_field terminal "answered only at a terminal: agm message answer ${id: -8} approve, the id typed back"
  r=$(_am_f .reason "$a") x=$(_am_f .detail "$a")
  anfs_field state "$state" "since $req${r:+; $r${x:+: $x}}"
  anfs_field space "$space"
  anfs_field for person
  ans=$(yq -p json -oy -r 'select(.answer != null) | .answer.actor + " (" + .answer.via + ")" + (select(.answer.through != null and .answer.through != "") | ", through " + .answer.through // "")' <<< "$a" 2>/dev/null || true)
  [[ -z "$ans" ]] || anfs_field answered "by $ans" "at $(_am_f .answered "$a")"
  anfs_field result "$(_am_f .result "$a")"
  [[ -z "$(_am_f .requested_by "$a")" ]] || anfs_field asked_by "$(_am_f .requested_by "$a")" "agm message send --ask, job $(_am_f .job "$a")"
  local trig subj title
  trig=$(_am_f .trigger "$a") subj=""
  if [[ -n "$trig" ]]; then
    title=""
    [[ -z "$rec" ]] || subj=$(_am_f .subject "$rec")
    [[ -z "$rec" ]] || title=$(yq -p json -oy -r '.trigger.data.title // ""' <<< "$rec" 2>/dev/null || true)
    anfs_field trigger "$(_am_f .trigger_type "$a") ${subj:--}${title:+ \"$title\"}" "$trig"
  fi
  if [[ -n "$rec" ]]; then
    anfs_field run "$run" "route $(_am_f .route "$rec") in $(_am_f .space "$rec") ($(_am_f .harness "$rec")), $(_am_f .state "$rec")"
    anfs_block summary "$(_am_f .summary "$rec")"
  fi
  if [[ "$step" == policy ]]; then
    anfs_group policy --label "Policy of $space"
    anfs_field in_force "$(_am_f .was "$a")"
    anfs_field --label "The file" file "$(_am_f .now "$a")"
    anfs_field detail "$(_am_f .detail "$a")"
    anfs_group_end
    anfs_field approve "puts the file's values in force (anfsd's policy for $space); nothing else runs"
    anfs_field answer "agm message answer ${id: -8} approve|refuse"
    anfs_detail
    return 0
  fi
  local name origin base head commits files src note
  while IFS=$'\t' read -r name origin base head commits files src; do
    [[ -n "$name" ]] || continue
    note="$(anfs_display "$origin")$([[ "$src" == - ]] || printf ', source %s' "$src")"
    if [[ "$state" == requested && "$step" == merge ]]; then
      x=$(_am_would_expire "$origin" "$(_am_f .job "$a")" "$head" "$name")
      note+="${x:+; would expire: $x}"
    fi
    anfs_entry --text "$name ${base:0:7}..${head:0:7}  $commits commits, $files files" repos "$name" "$note"
  done < <(yq -p json -o tsv '(.repos // [])[] | [.name, .origin, (.base // "-"), .head, .commits, .files, (.source // "-")] | map(tostring)' <<< "$a")
  if [[ "$step" == merge ]]; then
    x=$(_am_f .commits "$a"); [[ -z "$x" ]] || anfs_block commits "${x%$'\n'}"
    x=$(_am_f .diffstat "$a"); [[ -z "$x" ]] || anfs_block diffstat "${x%$'\n'}"
  fi
  anfs_block --label "WARNING: this merge changes a space.yml (what agents may do, who answers)" space_yml \
    "$(yq -p json -oy -r '(.space_yml // [])[]' <<< "$a")"
  if [[ "$(_am_f '.verify.argv | length' "$a")" =~ ^[1-9] ]]; then
    anfs_field verify "$(yq -p json -oy -r '.verify.argv | join(" ")' <<< "$a"): exit 0"
    x=$(yq -p json -oy -r '(.verify_tail // [])[]' <<< "$a")
    [[ -z "$x" ]] || anfs_block --label "Verify log ($(anfs_display "$dir/verify.log"))" verify_log "$x"
  elif [[ "$step" == merge ]]; then
    anfs_field verify "no check run by anfsd (an approval asked for by hand)"
  fi
  x=$(yq -p json -oy -r '(.commands // [])[] | join(" ")' <<< "$a")
  anfs_block approve_runs "$x"
  local -a items=()
  mapfile -t items < <(yq -p json -oy -r '(.by_hand // [])[]' <<< "$a")
  anfs_items --label "By hand (anfsd does not)" by_hand "${items[@]}"
  mapfile -t items < <(yq -p json -oy -r '(.then // [])[]' <<< "$a")
  anfs_items --label "Then (each its own approval)" then "${items[@]}"
  if ${CLI_OPT[diff]:-false}; then
    x=$(yq -p json -o tsv '(.repos // [])[] | select(.base != null) | [.origin, .base, .head]' <<< "$a" |
      while IFS=$'\t' read -r origin base head; do
        [[ -n "$origin" ]] || continue
        git -C "$origin" --no-pager diff "$base...$head" || true
      done)
    anfs_block diff "$x"
  fi
  [[ "$state" != requested ]] || anfs_field answer "agm message answer ${id: -8} approve|refuse"
  anfs_field files "$dir"
  anfs_detail
}

# Why a waiting merge no longer holds (anfsd records it as expired when it next looks); nothing
# when it does
_am_would_expire() {
  local origin="$1" job="$2" head="$3" tip main
  tip=$(git -C "$origin" rev-parse -q --verify "refs/heads/$job" 2>/dev/null) || tip=""
  main=$(git -C "$origin" rev-parse -q --verify HEAD 2>/dev/null) || main=""
  if [[ -z "$tip" ]]; then printf 'gone (no branch %s)' "$job"
  elif [[ "$tip" != "$head" ]]; then printf 'moved (%s is at %s)' "$job" "${tip:0:7}"
  elif [[ -n "$main" ]] && ! git -C "$origin" merge-base --is-ancestor "$main" "$head" 2>/dev/null; then
    printf 'diverged (main moved to %s)' "${main:0:7}"
  fi
}

_am_show_unhandled() {
  local id="$1" r x
  _agm_ad_run "$id" || anfs_die "no record of headless session ${id: -8}"; r="$REPLY"
  if anfs_json_on; then
    printf '{"kind":"unhandled","item":{"id":"%s","kind":"dispatch"},"run":%s}\n' "$id" "$r" |
      yq -p json -o json -I0 '.event = (.run.trigger // null) | .run |= del(.trigger)'
    return 0
  fi
  if ${CLI_OPT[log]:-false}; then _agm_headless_logs "$id"; return; fi
  anfs_field id "$id" "unhandled dispatch work"
  anfs_field kind unhandled
  anfs_field route "$(_am_f .route "$r")" "in $(_am_f .space "$r")"
  anfs_field for person
  anfs_field trigger "$(_am_f .event_type "$r") $(_am_f .subject "$r") by $(_am_f .actor "$r")" "$(_am_f .event "$r")"
  local state out
  state=$(_am_f .state "$r") out=$(_am_f .outcome "$r")
  if [[ "$state" == submitted ]]; then
    anfs_field --text "held for its $(_am_f .held "$r") since $(_am_f .held_since "$r")" state "$state"
  elif [[ "$out" == inbox ]]; then
    x=$(_am_f .reason "$r")
    anfs_field state "$state" "${x:+$x; }yours: $(_am_f .outcome_detail "$r")"
    anfs_field run "$id" "$(_am_f .space "$r") ($(_am_f .harness "$r")), job $(_am_f .job "$r")"
    anfs_field redispatched_by "$(_am_f .redispatch_by "$r")"
    anfs_field verdict "$(_am_f .verdict "$r")" "$(_am_f .verdict_reason "$r")"
    anfs_block summary "$(_am_f .summary "$r")"
    x=$(yq -p json -oy -r '(.verify_tail // [])[]' <<< "$r")
    if [[ "$(_am_f .reason "$r")" == verify && -n "$x" ]]; then
      anfs_block --label "Verify log, the last 20 lines ($(anfs_display "$(_am_f .dir "$r")/verify.log"))" verify_log "$x"
    fi
  else
    anfs_field state "$state" "$(_am_f .reason "$r"): $(_am_f .detail "$r")"
  fi
  x=$(_am_f .dismissed.actor "$r"); [[ -z "$x" ]] || anfs_field dismissed "by $x"
  anfs_field answer "agm message answer ${id: -8} redispatch [--note TEXT]|dismiss [--reason TEXT]" "$( if [[ "$state" == submitted ]]; then echo 'redispatch: out of the rate'\''s hold now'
      elif [[ "$out" == inbox ]]; then echo 'redispatch: in the same job, the note its prompt'\''s last part'
      else echo 'redispatch: a run after all'; fi ); dismiss: nobody will"
  anfs_detail
}

_am_show_note() {
  local id="$1" f="$AGM_MESSAGES_HOME/$1.json" m ans=""
  m=$(< "$f")
  [[ ! -f "$AGM_MESSAGES_HOME/$id.answer.json" ]] || ans=$(< "$AGM_MESSAGES_HOME/$id.answer.json")
  if anfs_json_on; then
    printf '{"kind":"%s","message":%s,"answer":%s}\n' "$(_am_f .kind "$m")" "$m" "${ans:-null}" | yq -p json -o json -I0 .
    return 0
  fi
  local kind to from fs
  kind=$(_am_f .kind "$m") to=$(_am_f .to "$m") from=$(_am_f .from "$m") fs=$(_am_f .from_space "$m")
  anfs_field id "$id"
  anfs_field kind "$kind"
  anfs_field space "$to"
  anfs_field for coordinator "of $to"
  anfs_field from "$from" "${fs:+in $fs}"
  anfs_field sent "$(_am_f .sent "$m")"
  if [[ -n "$ans" ]]; then
    anfs_field state "$(_am_f .verb "$ans")"
    anfs_field answered "by $(_am_f .actor "$ans")" "at $(_am_f .at "$ans")$(x=$(_am_f .reason "$ans"); [[ -z "$x" ]] || printf ': %s' "$x")"
  else
    anfs_field state new
  fi
  anfs_block text "$(_am_f .text "$m")"
  [[ -n "$ans" ]] || anfs_field answer "agm message answer ${id: -8} done [--reason TEXT]"
  anfs_field files "$f"
  anfs_detail
}

# --- answer ---------------------------------------------------------------------------------------

# An answer on the bus (anfs-1e99h): message.answered in the item's space (an approval's, a run's),
# which anfsd acts on: only a line of its host's, that no run wrote; a terminal's answer says so
# (terminal=true). approve and refuse then wait for its outcome (--wait, 60 s: _am_wait).
# Usage: _am_answer <id> <kind: approval|unhandled> <verb> <its record> [terminal]
_am_answer() {
  local id="$1" kind="$2" verb="$3" rec="$4" term="${5:-}" sid spath
  local -a d=("kind=$kind" "verb=$verb" "via=${CLI_OPT[via]:-cli}")
  case "${CLI_OPT[via]:-cli}" in cli|ui) ;; *) cli_usage_err "--via is cli or ui" ;; esac
  [[ -z "${CLI_OPT[reason]:-}" ]] || d+=("reason=${CLI_OPT[reason]}")
  [[ -z "${CLI_OPT[through]:-}" ]] || d+=("through=${CLI_OPT[through]}")
  [[ -z "$term" ]] || d+=("terminal=true")
  sid=$(_am_f .space_id "$rec") spath=$(_am_f .space "$rec")
  # in the item's space (ANFS_SPACE, its path), else this machine's
  local -a at=()
  local ANFS_SPACE="$spath"
  [[ -n "$sid" && "$sid" != machine && -n "$spath" ]] || at=(--machine)
  anfs_event_log --strict "${at[@]}" message.answered "$id" "${d[@]}" ||
    anfs_fail 1 "${id: -8}: the answer not written ($ANFS_EVENT_WHY): nothing done"
  [[ "$verb" == dismiss ]] && { _am_said "$id" "$verb" sent; return; }
  _am_wait "$id" "$verb"
}

# The answer said, not waited for: sent (anfsd takes it from the bus), or waiting for anfsd's start
_am_said() {
  local id="$1" verb="$2" status="$3"
  if anfs_json_on; then anfs_result id "$id" answer "$verb" status "$status"; return 0; fi
  if [[ "$status" == waiting ]]; then
    anfs_info "${id: -8}: $verb, on the bus: anfsd is not running, it acts on it at its start"
  else
    anfs_info "${id: -8}: $verb, on the bus for anfsd (agm message show ${id: -8}; anfs bus logs anfsd)"
  fi
}

# --wait SECONDS (60; 0: not): until anfsd settled the approval, then what it led to as anfsd
# kept it (the record's outcome: a line per step, by hand, what follows, the run's end); exit 1
# when a step failed or expired. With anfsd down there is nothing to wait for.
_am_wait() {
  local id="$1" verb="$2" wait="${CLI_OPT[wait]:-60}" rec settled="" start=$SECONDS drawn=false l
  if (( wait == 0 )); then _am_said "$id" "$verb" sent; return 0; fi
  _agm_ad_running || { _am_said "$id" "$verb" waiting; return 0; }
  while :; do
    _agm_ad_approval "$id" && rec="$REPLY" || rec=""
    settled=$(_am_f .settled "$rec")
    [[ -z "$settled" ]] || break
    (( SECONDS - start < wait )) || break
    if [[ -t 2 ]] && ! anfs_json_on; then printf '\r\033[Kagm message: anfsd is on %s %s (%ds)' "$(_am_f .step "$rec")" "${id: -8}" $(( SECONDS - start )) >&2; drawn=true; fi
    sleep 0.2
  done
  ! $drawn || printf '\r\033[K' >&2
  local -a lines=()
  local failed=false status=settled
  if [[ -n "$settled" ]]; then
    while IFS= read -r l; do [[ -z "$l" ]] || lines+=("$l"); done < <(yq -p json -oy -r '(.outcome.lines // [])[]' <<< "$rec")
    [[ "$(yq -p json -oy -r '.outcome.failed // false' <<< "$rec")" != true ]] || failed=true
  else
    status=running
    lines=("still running after ${wait}s: $(_am_f .step "$rec") ${id: -8} (agm message show ${id: -8}; anfs bus logs anfsd; its log: $(_am_f .dir "$rec")/step.log)")
  fi
  if anfs_json_on; then
    L=$(printf '%s\n' "${lines[@]}") I="$id" V="$verb" S="$status" F="$failed" yq -n -o json -I0 \
      '{"id": strenv(I), "answer": strenv(V), "status": strenv(S), "failed": (strenv(F) == "true"),
        "lines": (strenv(L) | split("\n") | map(select(. != "")))}'
  else
    for l in "${lines[@]}"; do printf '%s\n' "$l"; done
  fi
  ! $failed || return 1
}

# Given only by a person at this terminal, the id's last 8 characters typed back (a policy, a push
# under push: person, --through push): never through the toolkit API, never with -y; 77 without one
_am_at_terminal() {
  local what="$1" last8="$2" line fd
  [[ -z "${ANFS_RPC:-}" ]] || anfs_fail 77 "$what is answered only at a terminal (agm message answer $last8 approve there)"
  ! ${CLI_OPT[yes]:-false} || anfs_fail 77 "-y does not answer $what: at a terminal, type the id back (agm message answer $last8 approve)"
  { exec {fd}<>/dev/tty; } 2>/dev/null || anfs_fail 77 "$what is answered only at a terminal, and there is none"
  printf '%s is yours to give at this terminal. Type %s to approve it: ' "$what" "$last8" >&"$fd"
  IFS= read -r line <&"$fd" || line=""
  exec {fd}>&-
  [[ "${line//[[:space:]]/}" == "$last8" ]] || anfs_fail 1 "not given (the id was not typed back): nothing done"
}

cmd_message_answer() {
  local q="$1" verb="$2"
  [[ "${CLI_OPT[wait]:-60}" =~ ^[0-9]+$ ]] || cli_usage_err "--wait takes seconds (0: do not wait)"
  case "$verb" in
    approve|refuse|redispatch|dismiss|done) ;;
    *) cli_usage_err "the verb is approve or refuse (an approval), redispatch or dismiss (unhandled work), done (a note or a report)" ;;
  esac
  [[ "$verb" == done ]] || _am_not_in_run "answer $verb"
  _agm_bus_ok "message answer"
  _am_find "$q"
  case "$AM_KIND/$verb" in
    approval/approve) _am_approve "$AM_ID" ;;
    approval/refuse) _am_refuse "$AM_ID" ;;
    unhandled/redispatch) _am_redispatch "$AM_ID" ;;
    unhandled/dismiss) _am_dismiss "$AM_ID" ;;
    note/done) _am_done "$AM_ID" ;;
    approval/*) anfs_fail 2 "${AM_ID: -8} is an approval: approve or refuse it" ;;
    unhandled/*) anfs_fail 2 "${AM_ID: -8} is unhandled work: redispatch or dismiss it" ;;
    note/*) anfs_fail 2 "${AM_ID: -8} is a note: done is its answer" ;;
  esac
}

_am_approve() {
  local id="$1" a step term space state what th="${CLI_OPT[through]:-}" run
  [[ -z "$th" || "$th" == install || "$th" == push ]] || cli_usage_err "--through is install or push"
  _agm_ad_approval "$id" || anfs_die "no record of approval ${id: -8}"; a="$REPLY"
  IFS=$'\t' read -r step term space state run < <(yq -p json -o tsv '[.step, (.terminal // false | tostring), .space, .state, (.run // "")]' <<< "$a")
  [[ "$state" == requested ]] || anfs_fail 1 "${id: -8} is $state, not waiting"
  [[ -z "$th" || ( "$step" == merge && -n "$run" ) ]] || cli_usage_err "--through install|push gives a run's later steps with its merge"
  if [[ "$term" == true || "$th" == push ]]; then
    what="$step ${id: -8}"
    if [[ "$step" == policy ]]; then what="the policy change of $space ($(_am_f .was "$a") -> $(_am_f .now "$a"))"
    elif [[ "$term" != true ]]; then what="merge ${id: -8} through push"
    fi
    _am_at_terminal "$what" "${id: -8}"
    _am_answer "$id" approval approve "$a" terminal
    return
  fi
  what=$(yq -p json -oy -r '(.commands // []) | map(join(" ")) | join("; ")' <<< "$a")
  anfs_confirm "approve ${id: -8} lets anfsd run: ${what:-nothing}" "Approve $step ${id: -8} in $space (agm message show ${id: -8})${th:+, through $th}?"
  _am_answer "$id" approval approve "$a"
}

_am_refuse() {
  local id="$1" a state
  _agm_ad_approval "$id" || anfs_die "no record of approval ${id: -8}"; a="$REPLY"
  state=$(_am_f .state "$a")
  [[ "$state" == requested ]] || anfs_fail 1 "${id: -8} is $state, not waiting"
  [[ -z "${CLI_OPT[through]:-}" ]] || cli_usage_err "--through goes with approve"
  anfs_confirm "refuse ${id: -8} ends its run canceled (the job stays)" "Refuse $(_am_f .step "$a") ${id: -8}?"
  _am_answer "$id" approval refuse "$a"
}

# A headless session for the event after all: agm session create --event's own (_agm_headless_create); stale and loop are handled
# for dispatch (final), and so is a run that ended (an outcome left to the person): --again
_am_redispatch() {
  local id="$1" ev rule state reason
  _agm_ad_run "$id" || anfs_die "no record of headless session ${id: -8}"
  IFS=$'\t' read -r ev rule state reason < <(yq -p json -o tsv '[.event, .route, .state, (.reason // "-")]' <<< "$REPLY")
  [[ "$state/$reason" != rejected/stale && "$state/$reason" != rejected/loop && "$state" != failed && "$state" != completed ]] ||
    CLI_OPT[again]=true
  _agm_headless_create "$ev" "$rule"
}

_am_dismiss() {
  local id="$1" r
  _agm_ad_run "$id" || anfs_die "no record of headless session ${id: -8}"; r="$REPLY"
  [[ -z "$(_am_f .dismissed "$r")" ]] || anfs_fail 1 "${id: -8} is dismissed already"
  anfs_confirm "dismiss ${id: -8}: nobody will handle $(_am_f .event_type "$r") $(_am_f .subject "$r") for $(_am_f .route "$r")" "Dismiss it?"
  _am_answer "$id" unhandled dismiss "$r"
}

# A note's answer: <id>.answer.json, made exclusively, and message.answered in its space's log
_am_done() {
  local id="$1" f="$AGM_MESSAGES_HOME/$1.answer.json" m reason="${CLI_OPT[reason]:-}" j to kind
  _am_who
  _am_now
  m=$(< "$AGM_MESSAGES_HOME/$id.json")
  to=$(_am_f .to "$m") kind=$(_am_f .kind "$m")
  j=$(V=done A="$AM_ACTOR" R="$reason" W="$REPLY" yq -n -o json -I0 \
    '.verb = strenv(V) | .actor = strenv(A) | .reason = strenv(R) | .at = strenv(W) |
     del(select(.reason == "").reason)')
  if ! ( set -C; printf '%s\n' "$j" > "$f" ) 2>/dev/null; then
    anfs_fail 1 "${id: -8} is answered already (agm message show ${id: -8})"
  fi
  ( export ANFS_SPACE="$to"
    anfs_event_log message.answered "$id" "kind=$kind" "verb=done" ${reason:+"reason=$reason"} )
  if anfs_json_on; then anfs_result id "$id" answer done status done
  else anfs_info "${id: -8}: done"
  fi
}

# --- send -----------------------------------------------------------------------------------------

cmd_message_send() {
  local to="${CLI_OPT[to]:-}" kind="${CLI_OPT[kind]:-}" ask="${CLI_OPT[ask]:-}" text
  [[ -n "$to" ]] || cli_usage_err "--to is required: a SPACE, or person (with --ask)"
  if [[ -n "$ask" || "$to" == person ]]; then
    [[ "$to" == person ]] || cli_usage_err "--ask goes to the person: --to person"
    [[ -n "$ask" ]] || cli_usage_err "a note goes to a space's coordinator (--to SPACE); the person is asked for a step (--ask)"
    [[ -z "$kind" && $# -eq 0 ]] || cli_usage_err "--ask takes no text and no --kind"
    _am_ask "$ask"
    return
  fi
  [[ -z "${CLI_OPT[job]:-}" && -z "${CLI_OPT[repo]:-}" ]] || cli_usage_err "--job and --repo go with --ask"
  kind="${kind:-note}"
  [[ "$kind" == note || "$kind" == report ]] || cli_usage_err "--kind is note or report"
  if [[ $# -eq 1 && "$1" == - ]]; then text=$(cat)
  else text="$*"
  fi
  [[ -n "${text//[[:space:]]/}" ]] || cli_usage_err "no text: agm message send --to SPACE <text...> (- reads stdin)"
  (( $(LC_ALL=C; printf '%s' "${#text}") <= AGM_MESSAGE_MAX )) || anfs_fail 64 "the text is over $AGM_MESSAGE_MAX bytes"
  anfs_event_space_named "$to" || anfs_fail_next 2 "wsm ls" "no space $to"
  [[ -n "$_ANFS_EV_SID" ]] || anfs_fail_next 1 "wsm id create $to" "the space $to has no id: it cannot be sent to"
  local tid="$_ANFS_EV_SID" tpath="$_ANFS_EV_SPATH" fs="" id us ms j first
  _am_who
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if anfs_active_space --quiet; then fs="$_ANFS_ACTIVE_SPACE"; fi
  us="${EPOCHREALTIME//[!0-9]/}"; ms=$(( 10#$us / 1000 ))
  anfs_uuid7 "$ms"; id="$REPLY"
  _am_now
  j=$(I="$id" K="$kind" T="$tpath" D="$tid" F="$AM_ACTOR" A="$AM_ACTOR" S="$fs" X="$text" W="$REPLY" yq -n -o json -I0 \
    '.id = strenv(I) | .kind = strenv(K) | .to = strenv(T) | .to_id = strenv(D) | .from = strenv(F) |
     .actor = strenv(A) | .from_space = strenv(S) | .sent = strenv(W) | .text = strenv(X) | del(select(.from_space == "").from_space)')
  mkdir -p -- "$AGM_MESSAGES_HOME" && chmod 700 "$AGM_MESSAGES_HOME" 2>/dev/null || true
  printf '%s\n' "$j" > "$AGM_MESSAGES_HOME/.$id.json" && mv -f -- "$AGM_MESSAGES_HOME/.$id.json" "$AGM_MESSAGES_HOME/$id.json"
  first="${text%%$'\n'*}"
  (( ${#first} <= 200 )) || first="${first:0:197}..."
  ( export ANFS_SPACE="$tpath"
    anfs_event_log message.sent "$id" "kind=$kind" "from=$AM_ACTOR" "summary=$first" )
  if anfs_json_on; then anfs_result id "$id" kind "$kind" to "$tpath" status sent
  else anfs_info "${id: -8}: $kind to $tpath's coordinator (agm message show ${id: -8})"
  fi
}

# An approval asked for a job worked in by hand: message.sent of kind approval on the bus
# (anfs-1e99h), in the space at . (or this machine's), its subject the approval's id (agm's);
# anfsd records it (approval.requested), or says why it cannot (approval.failed, invalid). It
# carries the job's directory (job_dir) and the repos asked, else every repo of the job (Q9:
# anfsd asks agm nothing)
_am_ask() {
  local step="$1" job="${CLI_OPT[job]:-}" r repos="" id us ms dir
  _am_not_in_run "ask for a step (its job lands by its rule's land:)"
  _agm_bus_ok "message send --ask"
  [[ "$step" == merge || "$step" == install || "$step" == push ]] || cli_usage_err "--ask is merge, install or push"
  [[ -n "$job" ]] || cli_usage_err "--job is required (agm job ls)"
  [[ "$job" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || cli_usage_err "--job takes a job's name (agm job ls), not '$job'"
  while IFS= read -r r; do
    [[ -z "$r" ]] && continue
    [[ "$r" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || cli_usage_err "--repo takes a repo's name, not '$r'"
    repos+="${repos:+ }$r"
  done <<< "${CLI_OPT[repo]:-}"
  _aj_job_exists "$job"
  dir=$(_aj_job_dir "$job")
  if [[ -z "$repos" ]]; then
    repos=$(yq -r '[.repos[]?.name] | join(" ")' "$dir/.job.yml" 2>/dev/null) || repos=""
  else
    for r in $repos; do
      [[ -n "$(N="$r" yq -r '.repos[]? | select(.name == strenv(N)) | .name' "$dir/.job.yml" 2>/dev/null)" ]] ||
        cli_usage_err "job $job has no repo '$r' (agm job show $job)"
    done
  fi
  us="${EPOCHREALTIME//[!0-9]/}"; ms=$(( 10#$us / 1000 ))
  anfs_uuid7 "$ms"; id="$REPLY"
  # in the active space (--space, ANFS_SPACE, the directory), else this machine's
  local -a at=(--machine)
  declare -F anfs_active_space >/dev/null || source "$_ANFS_LIB_DIR/scope.sh"
  if anfs_active_space --quiet && [[ -n "$_ANFS_ACTIVE_SID" ]]; then
    if [[ -n "$_ANFS_ACTIVE_DIR" ]]; then at=(--at "$_ANFS_ACTIVE_DIR"); else at=(); fi
  fi
  anfs_event_log --strict "${at[@]}" message.sent "$id" kind=approval "step=$step" "job=$job" "job_dir=$dir" ${repos:+"repos=$repos"} ||
    anfs_fail 1 "the ask not written ($ANFS_EVENT_WHY): nothing asked"
  if anfs_json_on; then anfs_result id "$id" step "$step" job "$job" status sent
  else anfs_info "${id: -8}: $step of $job asked of the person (agm message show ${id: -8}, once anfsd records it)"
  fi
}

# --- summary --------------------------------------------------------------------------------------

# anfsd's summary of what waits on the person: --json as it is (agm's hot path has it first), else
# a line per space
cmd_message_count() {
  local line sid space ap un old items
  _agm_ad_summary; line="$REPLY"
  if anfs_json_on; then printf '%s\n' "$line"; return 0; fi
  while IFS=$'\t' read -r sid space ap un old items; do
    [[ -n "$sid" ]] || continue
    anfs_item "$space" "$ap approval(s), $un unhandled" "since $old${items:+: $items}"
  done < <(yq -p json -o tsv '.spaces // {} | to_entries[] | [.key, .value.space, .value.approvals, .value.unhandled,
    .value.oldest, ((.value.items // []) | join(", "))]' <<< "$line" 2>/dev/null)
  anfs_info "$(yq -p json '.total // 0' <<< "$line" 2>/dev/null || echo 0) waiting"
}
