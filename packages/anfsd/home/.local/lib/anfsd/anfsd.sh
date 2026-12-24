#!/usr/bin/env bash
# anfsd's library: the operations on anfsd's state that a tool above it does with anfsd up or down
# (agm's run, pause, long-running agent and message commands), so only anfsd's code reads and
# writes its files (core AGENTS.md, "One tool keeps each kind"; anfs-72pd1). The functions do an
# operation or give its data; they never hand out a path to read (those that name a directory say
# it for a person, or give an agent's program its own). Sourced once, after lib/anfs's paths.sh and
# events.sh:
#
#   . "$(anfs_lib_dir anfsd)/anfsd.sh"
#
# It sets ANFSD_{CONFIG,DATA,STATE,CACHE}_HOME and loads anfsd's settings (anfs_tool_paths anfsd:
# ANFSD_BIN among them), and defines:
#
#   anfsd_pid                    anfsd's pid into REPLY while it runs; 1 when it does not
#   anfsd_reload                 SIGHUP (it reads its wishes, rules and requests again): its pid
#                                into REPLY; 1 when it does not run (it acts at its start)
#   anfsd_wake                   SIGUSR1 (the lander reads the inbox's answers): as anfsd_reload
#
#   anfsd_paused                 0 and the flag's first line into REPLY when dispatch is paused
#                                (since <time> by <actor>: <reason>; the breaker's says its own);
#                                1 when it is not
#   anfsd_pause <by> <reason>    the flag written (no run starts, no long-running agent runs); 1
#                                and its line into REPLY when it is paused already
#   anfsd_resume                 the flag removed and SIGHUP (what waits starts); 1 when it was not
#                                paused
#
#   anfsd_agent_wish <space id> <role> up|down <by>
#                                a long-running agent's wish, read at the next SIGHUP or start
#                                (anfsd_reload after the last one): up starts it afresh (after a
#                                crash loop too), down stops it and keeps it stopped
#   anfsd_agent_state <space id> <role>
#                                anfsd's record of it, one tab-separated line: state pid restarts
#                                reason spent_usd updated since session waiting wish (- for none;
#                                wish: down or up while one waits, else -); 1 (the line all -, its
#                                wish kept) when anfsd has none; state unreadable when it cannot be
#                                read
#   anfsd_agent_log <space id> <role> [--follow]
#                                a headless agent's output (anfsd writes it); 1 when it has none
#   anfsd_agent_home <space id> <role>
#                                into REPLY: the directory anfsd gives the agent's program as
#                                AGM_AGENT_DIR (agm __exec's own files: agent.json, session.json),
#                                for that program and to name to a person
#
#   anfsd_runs                   every run record as tab-separated fields, oldest first (ids sort
#                                by time): id state reason rule role space harness job submitted
#                                ended held event subject space_id step cost (cost_usd, ~ before it
#                                when estimated); an empty one is -
#   anfsd_run_find <id or its last 8 characters>
#                                the run's id into REPLY; 1 when none, 2 (the count into REPLY)
#                                when several
#   anfsd_run_read <id> record|event|prompt|log [--follow]
#                                one of its records as anfsd wrote it (run.json, the trigger
#                                event, the prompt, its harness's output stream); 1 when it has none
#   anfsd_run_has <id> record|event|prompt|log
#                                0 when it has that record (its output: once it started)
#   anfsd_run_pending <id>       into REPLY: the bytes of its spool past its cursors (what anfsd
#                                has not moved into the log, yet or ever)
#   anfsd_run_where <id>         into REPLY: its directory, to name to a person (agm run show)
#   anfsd_run_cancel <id> <by>   the cancel marker: anfsd cancels it before it starts, says
#                                run.canceled, and an approval it waits on expires (anfsd_wake)
#
#   anfsd_redispatch_request <event line> <rule> <by> <again: true|false> [<note>]
#                                a request for a run of the event after all, read at the next
#                                SIGHUP or start (anfsd_reload after): what it is named by (a
#                                path, to name to a person) into REPLY
#
#   The approvals and the unhandled work (agm message's: anfs-iwpr3), read as anfsd leaves them:
#
#   anfsd_approvals              every approval as tab-separated fields, oldest first: id step
#                                state space space_id run requested terminal what (merge: <repo>
#                                +<commits>, ...; install: the packages; push: <repo>: <remote>;
#                                policy: anfsd.approvals: <the file's>); an empty one is -
#   anfsd_approval_find <id or its last 8 characters>
#                                the approval's id into REPLY; 1 when none, 2 (the count into
#                                REPLY) when several
#   anfsd_approval_read <id> record|commits|diffstat|verify
#                                one of its records as anfsd wrote it (approval.json, commits.txt,
#                                diffstat.txt, verify.log); 1 when it has none
#   anfsd_approval_where <id>    into REPLY: its directory, to name to a person
#   anfsd_policy_where <space id>
#                                into REPLY: the accepted policy's file, to name to a person
#   anfsd_unhandled              the unhandled work, a line per rule and event (its newest
#                                record: rejected for stale, loop, queue or rate, still held, or
#                                ended with outcome inbox; anfsd's Record.Unhandled), fields
#                                split by ANFS_US: id state reason rule space space_id event_type
#                                subject held time dismissed (0|1) outcome_detail. A record from
#                                before the event's newest is not work (another run took it)
#   anfsd_inbox_summary          into REPLY: anfsd's summary of what waits, one line
#                                ({"v":1,"total":N,"spaces":{...}}), the empty one when it wrote none
#
#   (anfsd_run_read and anfsd_run_has take verify and dismissed too: a run's verify.log, its
#   dismissed.json.) The answers go through anfsd's binary (anfsd inbox answer|ask), never a file.
#
# Later the same as anfsd's own commands (Go: anfsd run ls|show --json, anfsd pause|resume, anfsd
# agent up|down: anfs-72pd1), one parser; this is the shell's until then.
[[ -z "${_ANFSD_SH:-}" ]] || return 0
_ANFSD_SH=1

anfs_tool_paths anfsd

_anfsd_runs() { REPLY="$ANFSD_STATE_HOME/runs"; }
_anfsd_agent() { REPLY="$ANFSD_STATE_HOME/agents/$1/$2"; }
_anfsd_now() { TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' -1; }

anfsd_pid() {
  local p
  REPLY=""
  [[ -f "$ANFSD_STATE_HOME/anfsd.pid" ]] || return 1
  p=$(tr -dc '0-9' < "$ANFSD_STATE_HOME/anfsd.pid")
  [[ -n "$p" ]] && kill -0 "$p" 2>/dev/null || return 1
  REPLY="$p"
}

anfsd_reload() {
  anfsd_pid || return 1
  kill -HUP "$REPLY" 2>/dev/null || true
}

anfsd_wake() {
  anfsd_pid || return 1
  kill -USR1 "$REPLY" 2>/dev/null || true
}

# --- the pause flag (guard.go reads its first line; the breaker writes it too) -----------------

anfsd_paused() {
  REPLY=""
  [[ -f "$ANFSD_STATE_HOME/paused" ]] || return 1
  REPLY="$(head -n 1 "$ANFSD_STATE_HOME/paused")"
}

anfsd_pause() {
  local by="$1" reason="$2" f="$ANFSD_STATE_HOME/paused"
  ! anfsd_paused || return 1
  mkdir -p -- "$ANFSD_STATE_HOME"
  _anfsd_now
  printf 'since %s by %s: %s\n' "$REPLY" "$by" "$reason" > "$f.tmp" && mv -f -- "$f.tmp" "$f"
}

anfsd_resume() {
  [[ -f "$ANFSD_STATE_HOME/paused" ]] || return 1
  rm -f -- "$ANFSD_STATE_HOME/paused"
  # its reload wakes the scheduler (what waits starts, the breaker's count reset)
  anfsd_reload || true
}

# --- long-running agents: agents/<space id>/<role> -----------------------------------------------

anfsd_agent_wish() {
  local sid="$1" role="$2" wish="$3" by="$4" d
  case "$wish" in up|down) ;; *) return 64 ;; esac
  _anfsd_agent "$sid" "$role"; d="$REPLY"
  mkdir -p -- "$d" && chmod 700 "$ANFSD_STATE_HOME/agents" "$ANFSD_STATE_HOME/agents/$sid" "$d" 2>/dev/null || true
  if [[ "$wish" == up ]]; then rm -f -- "$d/down"; else rm -f -- "$d/up"; fi
  _anfsd_now
  printf '%s %s by %s\n' "$wish" "$REPLY" "$by" > "$d/$wish.tmp" && mv -f -- "$d/$wish.tmp" "$d/$wish"
}

anfsd_agent_state() {
  local d wish=- line
  _anfsd_agent "$1" "$2"; d="$REPLY"
  if [[ -f "$d/down" ]]; then wish=down; elif [[ -f "$d/up" ]]; then wish=up; fi
  if [[ ! -f "$d/state.json" ]]; then
    printf -- '-\t-\t-\t-\t-\t-\t-\t-\t-\t%s\n' "$wish"
    return 1
  fi
  line=$(yq -p json -o tsv '[(.state // "-"), (.pid // "-" | tostring),
    (.restarts // 0 | tostring), (.reason // "-"), (.spent_usd // "-" | tostring), (.updated // "-"),
    (.since // .started // "-"), (.session // "-"), (.waiting // "-")]' "$d/state.json" 2>/dev/null) ||
    line=$'unreadable\t-\t-\t-\t-\t-\t-\t-\t-'
  printf '%s\t%s\n' "$line" "$wish"
}

anfsd_agent_log() {
  local d
  _anfsd_agent "$1" "$2"; d="$REPLY"
  [[ -f "$d/out.log" ]] || return 1
  if [[ "${3:-}" == --follow ]]; then tail -n +1 -F "$d/out.log"; else cat -- "$d/out.log"; fi
}

anfsd_agent_home() { _anfsd_agent "$1" "$2"; }

# --- runs: runs/<run id>/ -------------------------------------------------------------------------

anfsd_runs() {
  local -a files
  _anfsd_runs; files=("$REPLY"/*/run.json)
  [[ -f "${files[0]}" ]] || return 0
  yq -p json -o tsv '[.id, .state, (.reason // "" | sub("^$"; "-")), .rule, .role, .space, .harness,
    (.job // "" | sub("^$"; "-")), .submitted, (.ended // "" | sub("^$"; "-")), (.held // "" | sub("^$"; "-")),
    (.event // "" | sub("^$"; "-")), (.subject // "" | sub("^$"; "-")), (.space_id // "" | sub("^$"; "-")),
    (.step // "" | sub("^$"; "-")),
    ((select(.cost_usd > 0) | (.cost_estimated // false | tostring | sub("true"; "~") | sub("false"; "")) + (.cost_usd | tostring)) // "-")]' "${files[@]}" | LC_ALL=C sort
}

anfsd_run_find() {
  local q="$1" d
  local -a found=()
  _anfsd_runs
  for d in "$REPLY"/*"$q"; do [[ -f "$d/run.json" ]] && found+=("${d##*/}"); done
  case "${#found[@]}" in
    1) REPLY="${found[0]}" ;;
    0) REPLY=""; return 1 ;;
    *) REPLY="${#found[@]}"; return 2 ;;
  esac
}

# A run's record file, into REPLY; 1 when it has none
_anfsd_run_file() {
  local f
  case "$2" in
    record) f=run.json ;;
    event) f=event.json ;;
    prompt) f=prompt.md ;;
    log) f=out.log ;;
    verify) f=verify.log ;;
    dismissed) f=dismissed.json ;;
    *) return 64 ;;
  esac
  _anfsd_runs; REPLY="$REPLY/$1/$f"
  [[ "$1" != */* && -n "$1" && -f "$REPLY" ]]
}

anfsd_run_read() {
  local rc=0
  _anfsd_run_file "$1" "$2" || { rc=$?; return "$rc"; }
  if [[ "$2" == log && "${3:-}" == --follow ]]; then tail -n +1 -F "$REPLY"; else cat -- "$REPLY"; fi
}

anfsd_run_has() { _anfsd_run_file "$1" "$2"; }

anfsd_run_pending() {
  local d f key size cur
  _anfsd_runs; d="$REPLY/$1"
  REPLY=0
  for f in "$d"/events/*/*.jsonl; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    key="${f#"$d/events/"}"
    size=$(wc -c < "$f" | tr -d ' ')
    cur=0
    [[ ! -f "$d/cursors.json" ]] || cur=$(K="$key" yq -p json -oy -r '.[strenv(K)] // 0' "$d/cursors.json")
    (( size <= cur )) || REPLY=$(( REPLY + size - cur ))
  done
}

anfsd_run_where() { _anfsd_runs; REPLY="$REPLY/$1"; }

anfsd_run_cancel() {
  _anfsd_runs
  [[ "$1" != */* && -n "$1" && -d "$REPLY/$1" ]] || return 1
  printf '%s\n' "$2" > "$REPLY/$1/cancel"
}

# --- redispatch: redispatch/<uuid7>.json ----------------------------------------------------------

anfsd_redispatch_request() {
  local line="$1" rule="$2" by="$3" again="$4" note="${5:-}" dir="$ANFSD_STATE_HOME/redispatch" us ms req tmp
  mkdir -p -- "$dir" && chmod 700 "$dir"
  us="${EPOCHREALTIME//[!0-9]/}"; ms=$(( 10#$us / 1000 ))
  anfs_uuid7 "$ms"; req="$dir/$REPLY.json"
  tmp="$dir/.$REPLY.json"
  L="$line" R="$rule" B="$by" A="$again" N="$note" yq -n -o json -I0 \
    '.event = strenv(L) | .rule = strenv(R) | .by = strenv(B) | .again = (strenv(A) == "true") |
     .note = strenv(N) | del(select(.note == "").note)' > "$tmp"
  mv -f -- "$tmp" "$req"
  REPLY="$req"
}

# --- the approvals: approvals/<id>/ (the lander's) -----------------------------------------------

_anfsd_approvals() { REPLY="$ANFSD_STATE_HOME/approvals"; }

anfsd_approvals() {
  local -a files
  local id step state space sid run req term merged pkgs pushed now what
  _anfsd_approvals; files=("$REPLY"/*/approval.json)
  [[ -f "${files[0]}" ]] || return 0
  while IFS=$'\t' read -r id step state space sid run req term merged pkgs pushed now; do
    case "$step" in
      merge)   what="$merged" ;;
      install) what="$pkgs" ;;
      push)    what="$pushed" ;;
      policy)  what="anfsd.approvals: $now" ;;
      *)       what=- ;;
    esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$step" "$state" "$space" "$sid" "$run" "$req" "$term" "$what"
  done < <(yq -p json -o tsv '[.id, .step, .state, .space, (.space_id // ""), (.run // ""), .requested, (.terminal // false | tostring),
    ([(.repos // [])[] | .name + " +" + (.commits | tostring)] | join(", ")), ((.packages // []) | join(", ")),
    ([(.repos // [])[] | .name + ": " + (.remote // "")] | join(", ")), (.now // "")] | map(. // "" | tostring | sub("^$"; "-"))' "${files[@]}" | LC_ALL=C sort)
}

anfsd_approval_find() {
  local q="$1" d
  local -a found=()
  _anfsd_approvals
  for d in "$REPLY"/*"$q"; do [[ -f "$d/approval.json" ]] && found+=("${d##*/}"); done
  case "${#found[@]}" in
    1) REPLY="${found[0]}" ;;
    0) REPLY=""; return 1 ;;
    *) REPLY="${#found[@]}"; return 2 ;;
  esac
}

anfsd_approval_read() {
  local f
  case "$2" in
    record) f=approval.json ;;
    commits) f=commits.txt ;;
    diffstat) f=diffstat.txt ;;
    verify) f=verify.log ;;
    *) return 64 ;;
  esac
  _anfsd_approvals; f="$REPLY/$1/$f"
  [[ "$1" != */* && -n "$1" && -f "$f" ]] || return 1
  cat -- "$f"
}

anfsd_approval_where() { _anfsd_approvals; REPLY="$REPLY/$1"; }

anfsd_policy_where() { REPLY="$ANFSD_STATE_HOME/policy/$1.json"; }

# --- unhandled work: runs/<id>/ (Record.Unhandled) -----------------------------------------------

anfsd_unhandled() {
  local id state reason rule space sid ev etype subj held sub ended out odet k d
  local -A last=() row=()
  local -a keys=() files
  _anfsd_runs; d="$REPLY"; files=("$d"/*/run.json)
  [[ -f "${files[0]}" ]] || return 0
  while IFS=$'\t' read -r id state reason rule space sid ev etype subj held sub ended out odet; do
    [[ -n "$id" && "$ev" != - ]] || continue
    k="$sid/$rule|$ev"
    [[ -n "${last[$k]:-}" ]] || keys+=("$k")
    last[$k]="$id"
    row[$k]="$id$ANFS_US$state$ANFS_US$reason$ANFS_US$rule$ANFS_US$space$ANFS_US$sid$ANFS_US$etype$ANFS_US$subj$ANFS_US$held$ANFS_US${ended/#-/$sub}$ANFS_US$out$ANFS_US$odet"
  done < <(yq -p json -o tsv '[.id, .state, (.reason // ""), .rule, .space, (.space_id // ""), (.event // ""), (.event_type // ""),
    (.subject // ""), (.held // ""), .submitted, (.ended // ""), (.outcome // ""), (.outcome_detail // "")] |
    map(. // "" | tostring | sub("[\t\n]"; " ") | sub("^$"; "-"))' "${files[@]}" | LC_ALL=C sort)
  for k in ${keys[@]+"${keys[@]}"}; do
    IFS="$ANFS_US" read -r id state reason rule space sid etype subj held sub out odet <<< "${row[$k]}"
    case "$state/$reason" in
      rejected/stale|rejected/loop|rejected/queue|rejected/rate) ;;
      submitted/*) [[ "$held" != - ]] || continue ;;
      canceled/*) [[ -f "$d/$id/dismissed.json" ]] || continue ;;  # a held run, dismissed
      completed/*|failed/*|canceled/*) [[ "$out" == inbox ]] || continue ;;
      *) continue ;;
    esac
    local dis=0
    [[ ! -f "$d/$id/dismissed.json" && ! -f "$d/$id/dismiss.json" ]] || dis=1
    printf '%s\n' "$id$ANFS_US$state$ANFS_US$reason$ANFS_US$rule$ANFS_US$space$ANFS_US$sid$ANFS_US$etype$ANFS_US$subj$ANFS_US$held$ANFS_US$sub$ANFS_US$dis$ANFS_US$odet"
  done
}

# --- the summary: inbox/summary.json (runtime's internal/land: one compact line, by rename) -------

anfsd_inbox_summary() {
  REPLY=""
  { IFS= read -r REPLY < "$ANFSD_STATE_HOME/inbox/summary.json"; } 2>/dev/null || REPLY=""
  [[ "$REPLY" == '{"v":1,'* ]] || REPLY='{"v":1,"total":0,"spaces":{}}'
}
