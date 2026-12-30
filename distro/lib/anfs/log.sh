#!/usr/bin/env bash
# anfs: what a tool says, and the log every tool writes
#
#   anfs_info  <msg>...          stdout: the tool's normal output
#   anfs_warn  <msg>...          stderr, "<tool>: warning: <msg>" (warning: yellow)
#   anfs_note  <msg>...          stderr, "<tool>: <msg>": what is happening, not a warning (the
#                                podman machine starting); -q leaves it out
#   anfs_die   <msg>...          stderr, then exit 1
#   anfs_fail  <code> <msg>...   stderr, then exit <code>
#   anfs_debug <msg>...          stderr, only when debugging is on
#   anfs_die_next <cmd> <msg>... stderr, "<tool>: <msg>" then "next: <cmd>", exit 1
#   anfs_fail_next <code> <cmd> <msg>...   the same, exit <code>
#
# What an action prints (units/cli/06-ux-review, A): one line per thing acted on, a summary, the
# next command. The plan shape (below, anfs_change) is its form for every plan and run; anfs_item
# is the older one-line form. Children's output goes to the run's log, not the terminal:
#
#   anfs_item_width <thing>...   the things' column, before the first anfs_item
#   anfs_item <thing> <verb> [fact]      "  anfs/pcm       updated    0.4.3 → 0.5.0"
#   anfs_run <label> -- <cmd>... the command's output into the run's log (-v: also shown,
#                                indented); on failure its last 10 lines and the log's path.
#                                A secret in <cmd>: anfs_run <label> -- anfs_run_masked VAR... --
#                                <cmd>... (mask.sh), its output and its command line masked
#   anfs_summary <line>          the closing line ("Installed 2 packages in 41s")
#   anfs_time_on                 true with --time (ANFS_TIME): the timings below are printed
#   anfs_next [--err] <cmd>      "next: <cmd>", the command coloured
#   anfs_verbose                 true with -v/--verbose (ANFS_VERBOSE)
#   anfs_quiet                   true with -q/--quiet (ANFS_QUIET): anfs_info, anfs_item (but a
#                                failed one), anfs_summary and anfs_next print nothing; errors,
#                                warnings and data (a list, show, --json) still do
#
# An action's --json (units/cli/09) is JSON Lines from the same calls, one object per line on
# stdout, so every tool has it with no code of its own (anfs_json_lines: --json, and the running
# command is no list or detail view, which print their own):
#
#   anfs_item     {"item":"anfs/git","status":"installed","detail":"0.3.0"}   (detail null: none)
#   anfs_info     {"info":"..."}
#   anfs_note     {"note":"..."}         (not on stderr)
#   anfs_warn     {"warning":"..."}      (not on stderr)
#   anfs_summary  {"summary":"Installed 2 packages","counts":{"installed":1,"kept":1},"exit":0}
#   anfs_next     {"next":"ppm show anfs/git"}
#
# The summary waits for the end of the run (the EXIT trap), so its exit is the run's; a next given
# after it follows it. counts are the anfs_item statuses so far. -q changes none of it (it is data).
# stderr stays text: errors (anfs_die, anfs_fail, an error's next:), a failed child's lines, and
# -v's children's output. table.sh's anfs_result is one more line, {"result":{...}}.
#
# Colour (one map, every tool; anfs_color_on, anfs_paint), as other tools decide it: on a
# terminal only; NO_COLOR (any value) or CLICOLOR=0 turns it off; CLICOLOR_FORCE or FORCE_COLOR
# (non-empty, not 0) turns it on through a pipe; the global --color=auto|always|never beats them
# all (cli.sh sets the variables for it, so a tool this one runs follows). Only the 16 basic ANSI
# colours, so the terminal's theme decides the shades. red: errors and failing states; yellow:
# warnings and states that need attention; cyan: a command to run; dim: secondary text. The word
# is always there: colour never carries meaning on its own.
#
# The tool's name is $CLI_TOOL (what cli.sh already needs), else the script's name.
#
# Debugging is on when ANFS_DEBUG is set (every tool) or ANFS_<TOOL>_DEBUG is (that tool); empty, 0,
# false, no and off count as unset. cli.sh turns ANFS_DEBUG on for -d/--debug and exports it, so a
# tool run by another (a callback) debugs too. ANFS_TRACE (--trace) is `set -x` with a PS4 that
# says where each command is.
#
# Timing is on with --time (cli.sh exports ANFS_TIME, so a tool run by this one times itself too)
# or ANFS_TIME=1 (anfs.local.env keeps it on). It adds two things, on stderr only (--json's stdout
# stays the action's objects), and nothing without it; the clock is EPOCHREALTIME from when this
# library was sourced:
#
#   each anfs_item line      its step's time: since the item before it, or since the start
#                            ("  acme          hooks      ...  412 ms"; on the same line when
#                            stdout and stderr are both a terminal, else "<tool>: time: <thing>
#                            <verb> 412 ms" on a line of its own)
#   the end of the run       "<tool>: time: <command> 14012 ms", the whole command (EXIT trap)
#
# anfs_summary's "in Ns" is the same as without it (whole seconds, a second or more).
#
# The log: $ANFS_STATE_HOME/anfs.log, one file for every tool, so `tail -f` (or `anfs logs -f`)
# follows a run across tools. Everything but anfs_info is appended whether or not debugging is on:
# the flag only decides what reaches the terminal. One line each:
#
#   2026-10-11T08:00:00-0400 wsm[4242] warn: not installed: lgat/x
#
# anfs_log_start (cli.sh calls it) caps the file: past ANFS_LOG_MAX bytes (1 MB) it becomes
# anfs.log.1, replacing the last one. ANFS_LOG=off writes no file; test helpers set it.
#
# Each invocation is a pair, matched by an id (<pid>-<epoch seconds>), so `anfs rpc`'s watch can
# tell when a run ended and how:
#
#   2026-10-11T08:00:00-0400 ppm[4242] start: 4242-1791720000 install anfs/node
#   2026-10-11T08:00:09-0400 ppm[4242] end: 4242-1791720000 0
#
# The end line comes from an EXIT trap anfs_log_start sets, run before the one the tool had set
# by then (ppm's and wsm's are set when their files are sourced). A tool that sets its own EXIT
# trap later, inside a command, uses anfs_on_exit instead, so the end line is kept.
#
# Like everything in lib/anfs/ but bash.sh: functions only, no tool's code, the bash floor (5.2).

_anfs_truthy() {
  case "${1:-}" in ""|0|false|no|off) return 1 ;; *) return 0 ;; esac
}

# --- Timing (--time) -------------------------------------------------------------------------

# The run's clock: when the library was first sourced (not exported: each process its own), and
# the last step's end
[[ -n "${_ANFS_T0:-}" ]] || _ANFS_T0="$EPOCHREALTIME" _ANFS_TSTEP="$EPOCHREALTIME"

# True with --time or ANFS_TIME=1
anfs_time_on() { _anfs_truthy "${ANFS_TIME:-}"; }

# Microseconds since the epoch, into REPLY, from an EPOCHREALTIME value (the decimal point is
# the locale's). Usage: _anfs_usec <EPOCHREALTIME value>
_anfs_usec() {
  local t="$1" s u
  s="${t%%[.,]*}" u="${t#*[.,]}"
  [[ "$u" != "$t" ]] || u=0
  u="${u}000000" u="${u:0:6}"
  REPLY=$(( s * 1000000 + 10#$u ))
}

# Milliseconds from <start> (an EPOCHREALTIME value) to now, into REPLY. Usage: anfs_ms_since <start>
anfs_ms_since() {
  local now="$EPOCHREALTIME" a
  _anfs_usec "$1"; a=$REPLY
  _anfs_usec "$now"
  REPLY=$(( (REPLY - a) / 1000 ))
}

# A step's time after an anfs_item line (--time): since the last step. open: the item's line was
# left without its newline (both are a terminal), this ends it; line: a line of its own.
# Usage: _anfs_time_step open|line <label>
_anfs_time_step() {
  anfs_ms_since "$_ANFS_TSTEP"
  local ms="$REPLY"
  _ANFS_TSTEP="$EPOCHREALTIME"
  if [[ "$1" == open ]]; then
    anfs_paint 2 dim "$ms ms"
    printf '  %s\n' "$REPLY" >&2
  else
    anfs_log_tool
    printf '%s: time: %s %s ms\n' "$ANFS_LOG_TOOL" "$2" "$ms" >&2
  fi
}

# The whole command's time, at the end of the run (_anfs_log_end, the tool's own process)
_anfs_time_total() {
  anfs_time_on || return 0
  anfs_ms_since "$_ANFS_T0"
  local ms="$REPLY" cmd="${CLI_COMMAND:-}"
  anfs_log_tool
  # never fails: stderr may be gone
  printf '%s: time: %s%s ms\n' "$ANFS_LOG_TOOL" "${cmd:+$cmd }" "$ms" >&2 2>/dev/null || true
}

# Who acts, from ANFS_ACTOR (<kind>[:<name>], the developers' glossary's actor: set once by a
# harness's adapter in what it runs, by anfsd for its runs; anfs-5q0ek Q9): 0 when it is an agent
# (any kind but shell and human), its kind in REPLY and its name (the session; "" for none) in
# _ANFS_ACTOR_NAME; 1, both "", when it is unset or the person's
anfs_actor_agent() {
  REPLY="" _ANFS_ACTOR_NAME=""
  [[ -n "${ANFS_ACTOR:-}" ]] || return 1
  case "${ANFS_ACTOR%%:*}" in shell|human) return 1 ;; esac
  REPLY="${ANFS_ACTOR%%:*}"
  [[ "$ANFS_ACTOR" != *:* ]] || _ANFS_ACTOR_NAME="${ANFS_ACTOR#*:}"
  return 0
}

anfs_log_tool() {
  ANFS_LOG_TOOL="${CLI_TOOL:-${0##*/}}"
}

anfs_debug_on() {
  _anfs_truthy "${ANFS_DEBUG:-}" && return 0
  local var
  anfs_log_tool
  var="${ANFS_LOG_TOOL^^}" var="${var//[^A-Z0-9_]/_}"
  var="ANFS_${var#ANFS_}_DEBUG"
  _anfs_truthy "${!var:-}"
}

# The log file, in ANFS_LOG_FILE; returns 1 when logging is off
anfs_log_file() {
  [[ "${ANFS_LOG:-}" != off ]] || return 1
  ANFS_LOG_FILE="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/anfs.log"
}

# Usage: _anfs_log <level> <msg>...   Never fails: a log that cannot be written is not an error
_anfs_log() {
  local level="$1"
  shift
  anfs_log_file || return 0
  anfs_log_tool
  {
    [[ -d "${ANFS_LOG_FILE%/*}" ]] || mkdir -p "${ANFS_LOG_FILE%/*}"
    printf '%(%Y-%m-%dT%H:%M:%S%z)T %s[%d] %s: %s\n' -1 "$ANFS_LOG_TOOL" "$$" "$level" "$*" >> "$ANFS_LOG_FILE"
  } 2>/dev/null || true
}

# Once per process: cap the log, record the invocation, turn tracing on. Usage: anfs_log_start "$@"
anfs_log_start() {
  [[ -z "${_ANFS_LOG_STARTED:-}" ]] || return 0
  _ANFS_LOG_STARTED=1
  if anfs_log_file && [[ -f "$ANFS_LOG_FILE" ]]; then
    local size
    size=$(wc -c < "$ANFS_LOG_FILE" 2>/dev/null) || size=0
    if (( size > ${ANFS_LOG_MAX:-1048576} )); then
      mv -f "$ANFS_LOG_FILE" "$ANFS_LOG_FILE.1" 2>/dev/null || true
    fi
  fi
  _ANFS_LOG_ID="$$-$EPOCHSECONDS"
  _anfs_log start "$_ANFS_LOG_ID $*"
  # The end line, chained with whatever EXIT trap the tool already had (trap -p prints it quoted:
  # read back through _anfs_trap_grab rather than parsed)
  local prev
  _ANFS_EXIT_PREV="" prev=$(trap -p EXIT)
  [[ -z "$prev" ]] || eval "_anfs_trap_grab ${prev#trap }"
  trap '_anfs_log_end' EXIT
  if _anfs_truthy "${ANFS_TRACE:-}"; then
    PS4='+ ${BASH_SOURCE[0]##*/}:${LINENO}:${FUNCNAME[0]:-main}: '
    set -x
  fi
}

_anfs_trap_grab() { _ANFS_EXIT_PREV="${2:-}"; }

# A tool's own cleanup on exit, run after the end line: use it instead of `trap ... EXIT`, which
# would replace the end line (and with it watch's end event). '' clears it. Before anfs_log_start
# (a library sourced on its own, as the bats suites do) it is a plain EXIT trap.
# Usage: anfs_on_exit 'rm -f "$tmp"'
anfs_on_exit() {
  _ANFS_EXIT_PREV="$1"
  [[ -z "${_ANFS_LOG_STARTED:-}" ]] || return 0
  if [[ -n "$1" ]]; then trap "$1" EXIT; else trap - EXIT; fi
}

# The EXIT trap: `end: <id> <exit>`, then the tool's own trap. Not from a subshell (BASHPID),
# which would log a second end. The exit status stays the tool's.
_anfs_log_end() {
  local rc=$?
  [[ "$BASHPID" != "$$" ]] || _anfs_jl_flush "$rc"
  [[ "$BASHPID" != "$$" ]] || _anfs_log end "$_ANFS_LOG_ID $rc"
  [[ "$BASHPID" != "$$" ]] || _anfs_time_total
  if [[ -n "$_ANFS_EXIT_PREV" ]]; then eval "$_ANFS_EXIT_PREV"; fi
  return "$rc"
}

anfs_info() {
  if anfs_json_lines; then _anfs_jl info "$*"; return 0; fi
  anfs_quiet || printf '%s\n' "$*"
}

# True with -q/--quiet: what an action says of itself is not printed (06's A; units/cli.md)
anfs_quiet() { _anfs_truthy "${ANFS_QUIET:-}"; }

# --- Colour -------------------------------------------------------------------------------

# True when output to <fd> (default 1) is coloured: never with NO_COLOR (any value) or
# CLICOLOR=0; always with CLICOLOR_FORCE or FORCE_COLOR (non-empty, not 0); else on a terminal.
# --color=always|never (cli.sh) sets these, so it beats what the environment says.
anfs_color_on() {
  [[ -z "${NO_COLOR+x}" && "${CLICOLOR:-}" != 0 ]] || return 1
  [[ -z "${CLICOLOR_FORCE:-}" || "$CLICOLOR_FORCE" == 0 ]] || return 0
  [[ -z "${FORCE_COLOR:-}" || "$FORCE_COLOR" == 0 ]] || return 0
  [[ -t "${1:-1}" ]]
}

# The SGR of a tone, in REPLY: error, warn, cmd, head, dim (empty for anything else)
anfs_tone_sgr() {
  case "$1" in
    error) REPLY=31 ;;
    warn)  REPLY=33 ;;
    cmd)   REPLY=36 ;;
    head)  REPLY='1;33' ;;
    dim)   REPLY=2 ;;
    *)     REPLY="" ;;
  esac
}

# <text> in <tone>, into REPLY, when output to <fd> is coloured; else as it is
# Usage: anfs_paint <fd> <tone> <text>
anfs_paint() {
  local text="$3"
  if anfs_color_on "$1"; then
    anfs_tone_sgr "$2"
    [[ -z "$REPLY" ]] || { REPLY=$'\033['"${REPLY}m$text"$'\033[0m'; return 0; }
  fi
  REPLY="$text"
}

# "<tool>: <msg>" on stderr, the tool's name in <tone> on a terminal
_anfs_say() {
  local tone="$1"
  shift
  anfs_log_tool
  anfs_paint 2 "$tone" "$ANFS_LOG_TOOL:"
  printf '%s %s\n' "$REPLY" "$*" >&2
}

anfs_warn() {
  if anfs_json_lines; then _anfs_jl warning "$*"; _anfs_log warn "$*"; return 0; fi
  anfs_log_tool
  anfs_paint 2 warn "warning:"
  printf '%s: %s %s\n' "$ANFS_LOG_TOOL" "$REPLY" "$*" >&2
  _anfs_log warn "$*"
}

# What the tool is doing, on stderr (stdout is the command's data): no warning, logged as info.
# -q leaves it out.
anfs_note() {
  if anfs_json_lines; then _anfs_jl note "$*"; _anfs_log info "$*"; return 0; fi
  ! anfs_quiet || return 0
  anfs_log_tool
  printf '%s: %s\n' "$ANFS_LOG_TOOL" "$*" >&2
  _anfs_log info "$*"
}

# The exits two failures keep of their own (AGENTS.md "Exit codes", sysexits' numbers), so a
# caller, and a page through the toolkit API (the error's code), tells them from any other: what
# was asked for is not there (a record, an item, a unit, a file named: EX_NOINPUT's 66); the store
# it is looked for in is not there (no document store here, none of that name: EX_NOHOST's 68).
# anfs_fail "$ANFS_EX_NOTFOUND" ..., anfs_fail_next "$ANFS_EX_NOSTORE" <cmd> ...
ANFS_EX_NOTFOUND=66
ANFS_EX_NOSTORE=68

anfs_die() {
  _anfs_say error "$*"
  _anfs_log error "$*"
  exit 1
}

anfs_fail() {
  local code="$1"
  shift
  _anfs_say error "$*"
  _anfs_log error "$* (exit $code)"
  exit "$code"
}

# An error, then the command that helps (E2). Usage: anfs_die_next <cmd> <msg>...
anfs_die_next() {
  local next="$1"
  shift
  _anfs_say error "$*"
  _anfs_log error "$*"
  anfs_next --err "$next"
  exit 1
}

# Usage: anfs_fail_next <code> <cmd> <msg>...
anfs_fail_next() {
  local code="$1" next="$2"
  shift 2
  _anfs_say error "$*"
  _anfs_log error "$* (exit $code)"
  anfs_next --err "$next"
  exit "$code"
}

# --- An action's output (06-ux-review, A) -----------------------------------------------------

# "next: <cmd>": the one command that follows (an action's use, an error's fix), on its own line.
# stdout, or stderr with --err (after an error). The command is cyan on a terminal.
anfs_next() {
  local fd=1
  [[ "${1:-}" != --err ]] || { fd=2; shift; }
  [[ -n "${1:-}" ]] || return 0
  if (( fd == 1 )) && anfs_json_lines; then
    _anfs_jstr "$*"
    # after a summary that waits for the end of the run, this waits too (it follows it)
    if [[ -n "${_ANFS_JL_SUMMARY:-}" ]]; then _ANFS_JL_AFTER+=("{\"next\":$REPLY}")
    else printf '{"next":%s}\n' "$REPLY"
    fi
    return 0
  fi
  ! anfs_quiet || return 0
  anfs_paint "$fd" cmd "$*"
  if (( fd == 2 )); then printf 'next: %s\n' "$REPLY" >&2
  else printf 'next: %s\n' "$REPLY"
  fi
}

# True with -v/--verbose: children's output is shown (indented), not only logged
anfs_verbose() { _anfs_truthy "${ANFS_VERBOSE:-}"; }

# The width of the things' column for anfs_item: the longest of <thing>... (at least 12). Sets
# ANFS_ITEM_WIDTH, and ANFS_ITEM_INDENT: where an item's detail lines start (under the verb)
ANFS_ITEM_WIDTH=12
ANFS_ITEM_INDENT=16
anfs_item_width() {
  local t w=12
  for t in "$@"; do (( ${#t} <= w )) || w=${#t}; done
  ANFS_ITEM_WIDTH=$w ANFS_ITEM_INDENT=$((2 + w + 2))
}

# One line for one thing acted on: the thing, a past-tense verb, the fact that matters. A verb
# that failed (failed, refused, missing) is red, one that needs attention (skipped, outdated,
# kept) yellow, on a terminal. Usage: anfs_item <thing> <verb> [fact...]
anfs_item() {
  local thing="$1" verb="$2" tone="" pad
  shift 2
  case "$verb" in
    failed|refused|missing|invalid|rejected) tone=error ;;
    skipped|outdated|kept|partial|stale|pending|blocked) tone=warn ;;
  esac
  if anfs_json_lines; then
    local j
    _anfs_jstr "$thing"; j="{\"item\":$REPLY"
    _anfs_jstr "$verb"; j+=",\"status\":$REPLY"
    if [[ $# -gt 0 ]]; then _anfs_jstr "$*"; j+=",\"detail\":$REPLY}"; else j+=',"detail":null}'; fi
    [[ -n "${_ANFS_JL_N[$verb]+x}" ]] || _ANFS_JL_ORDER+=("$verb")
    _ANFS_JL_N[$verb]=$(( ${_ANFS_JL_N[$verb]:-0} + 1 ))
    [[ "$tone" != error ]] || _ANFS_JL_FAILED=1
    printf '%s\n' "$j"
    ! anfs_time_on || _anfs_time_step line "$thing $verb"
    anfs_run_report
    return 0
  fi
  # -q: only what failed (06's A; the run's tail and log still follow it)
  if anfs_quiet && [[ "$tone" != error ]]; then
    _ANFS_RUN_TAIL=""
    ! anfs_time_on || _anfs_time_step line "$thing $verb"
    return 0
  fi
  printf -v pad '%-*s' 10 "$verb"
  [[ -z "$tone" ]] || { anfs_paint 1 "$tone" "$verb"; pad="$REPLY${pad#"$verb"}"; }
  # --time on a terminal: the step's time ends the same line (from stderr), so the line is left open
  local nl=$'\n' open=line
  if anfs_time_on && [[ -t 1 && -t 2 ]]; then nl="" open=open; fi
  if [[ $# -gt 0 ]]; then
    printf '  %-*s  %s %s%s' "$ANFS_ITEM_WIDTH" "$thing" "$pad" "$*" "$nl"
  else
    printf '  %-*s  %s%s' "$ANFS_ITEM_WIDTH" "$thing" "${pad%"${pad##*[! ]}"}" "$nl"
  fi
  ! anfs_time_on || _anfs_time_step "$open" "$thing $verb"
  anfs_run_report
}

# A failed anfs_run's last lines and log path, indented under its thing's line, once
anfs_run_report() {
  [[ -n "${_ANFS_RUN_TAIL:-}" ]] || return 0
  local ind
  printf -v ind '%*s' "$ANFS_ITEM_INDENT" ""
  printf '%s\n' "$_ANFS_RUN_TAIL" | sed "s|^|$ind|" >&2
  _ANFS_RUN_TAIL=""
}

# The closing line of an action: what it did, with the time since the tool started when it is
# a second or more ("Installed 2 packages in 41s"). Usage: anfs_summary <line>
anfs_summary() {
  if anfs_json_lines; then _anfs_jl_summary "$*"; return 0; fi
  ! anfs_quiet || return 0
  local t=$SECONDS
  if (( t >= 1 )); then printf '%s in %ss\n' "$*" "$t"; else printf '%s\n' "$*"; fi
}

# The run's log: children's output, one file per invocation of the tool that has any
# ($ANFS_STATE_HOME/runs/<tool>-<id>.log), the newest ANFS_RUNS_KEEP (20) kept. Path in
# _ANFS_RUN_LOG; created on first use.
anfs_run_log() {
  [[ -z "${_ANFS_RUN_LOG:-}" ]] || return 0
  local dir="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/runs" f
  local -a old=()
  anfs_log_tool
  mkdir -p "$dir" 2>/dev/null || true
  _ANFS_RUN_LOG="$dir/${ANFS_LOG_TOOL// /-}-${_ANFS_LOG_ID:-$$-$EPOCHSECONDS}.log"
  : >> "$_ANFS_RUN_LOG" 2>/dev/null || _ANFS_RUN_LOG=/dev/null
  # prune: the oldest beyond the newest ANFS_RUNS_KEEP
  mapfile -t old < <(ls -1t "$dir" 2>/dev/null | tail -n +"$(( ${ANFS_RUNS_KEEP:-20} + 1 ))")
  for f in "${old[@]}"; do rm -f "$dir/$f"; done
  export _ANFS_RUN_LOG
}

# Run a child with its output in the run's log (A2): nothing on the terminal at default
# verbosity; with -v (ANFS_VERBOSE) shown too, indented ANFS_ITEM_INDENT. On failure, its last
# 10 lines and the log's path, on stderr, indented the same; the child's exit status is returned.
# stdin stays the tool's. With _ANFS_RUN_DEFER=true the failure's lines wait for the next
# anfs_item (or anfs_run_report), so they print under the thing's line.
# Usage: anfs_run <label> -- <cmd>...
anfs_run() {
  local label="$1" rc=0 ind line
  shift
  [[ "${1:-}" != -- ]] || shift
  anfs_run_log
  printf -v ind '%*s' "$ANFS_ITEM_INDENT" ""
  # the command line as recorded; an anfs_run_masked one with its secrets masked (mask.sh)
  line="$*"
  if [[ "${1:-}" == anfs_run_masked ]] && declare -F _anfs_mask_cmdline >/dev/null; then
    _anfs_mask_cmdline "$@"
    line="$REPLY"
  fi
  printf '== %s: %s\n' "$label" "$line" >> "$_ANFS_RUN_LOG" 2>/dev/null || true
  if anfs_verbose && anfs_json_lines; then
    # --json's stdout is the action's objects: the children's lines go to stderr
    "$@" > >(tee -a "$_ANFS_RUN_LOG" | sed "s/^/$ind/" >&2) 2>&1 || rc=$?
    wait $! 2>/dev/null || true
  elif anfs_verbose; then
    "$@" > >(tee -a "$_ANFS_RUN_LOG" | sed "s/^/$ind/") 2>&1 || rc=$?
    # the indenting process substitution has finished writing before the next line prints
    wait $! 2>/dev/null || true
  else
    "$@" >> "$_ANFS_RUN_LOG" 2>&1 || rc=$?
  fi
  printf '== %s: exit %s\n' "$label" "$rc" >> "$_ANFS_RUN_LOG" 2>/dev/null || true
  if (( rc != 0 )); then
    _anfs_log error "$label: $line exited $rc (log: $_ANFS_RUN_LOG)"
    _ANFS_RUN_TAIL=""
    if ! anfs_verbose && [[ "$_ANFS_RUN_LOG" != /dev/null ]]; then
      # the child's last lines: between this run's header and its exit line
      _ANFS_RUN_TAIL=$(awk -v h="== $label: $line" '$0 == h { n = 0; next } /^== / { next }
        { l[n++ % 10] = $0; c = n } END { s = c > 10 ? c - 10 : 0; for (i = s; i < c; i++) print l[i % 10] }' \
        "$_ANFS_RUN_LOG")
    fi
    local shown="$_ANFS_RUN_LOG"
    [[ "$shown" != "$HOME"/* ]] || shown="~/${shown#"$HOME"/}"
    _ANFS_RUN_TAIL+="${_ANFS_RUN_TAIL:+$'\n'}log: $shown"
    ${_ANFS_RUN_DEFER:-false} || anfs_run_report
  fi
  return "$rc"
}

# --- An action's --json: JSON Lines (units/cli/09) -------------------------------------------

# The statuses anfs_item gave, in the order first seen, and how many of each; whether one failed;
# a summary waiting for the end of the run, and what follows it
declare -gA _ANFS_JL_N=()
_ANFS_JL_ORDER=() _ANFS_JL_FAILED=0 _ANFS_JL_SUMMARY="" _ANFS_JL_AFTER=()

# True when what an action says is JSON Lines: --json was given (ANFS_JSON, cli.sh) and the
# running command (CLI_COMMAND) is not a list (--table) or a detail view (--detail), whose --json
# is their own (a list's note stays on stderr, so its array is all of stdout). A command declared
# a list that only acts in this run (anfs setup -n: its list is the state, without -n) calls
# anfs_json_action first: its lines are JSON Lines.
anfs_json_lines() {
  case "${ANFS_JSON:-}" in ""|0|false|no|off) return 1 ;; esac
  local c="${CLI_COMMAND:-}"
  [[ -n "$c" && -z "${_ANFS_JL_ACTION:-}" ]] || return 0
  if declare -p CLI_TABLE &>/dev/null && [[ -n "${CLI_TABLE[$c]:-}" ]]; then return 1; fi
  if declare -p CLI_DETAIL &>/dev/null && [[ -n "${CLI_DETAIL[$c]:-}" ]]; then return 1; fi
  return 0
}

# This run of the running command is an action, though it is declared a list or a detail view
anfs_json_action() { _ANFS_JL_ACTION=1; }

# A JSON string for <text>, quotes included, into REPLY (control characters as \u00XX)
_anfs_jstr() {
  local LC_ALL=C s="$1" out="" c i
  s=${s//\\/\\\\} s=${s//\"/\\\"}
  s=${s//$'\n'/\\n} s=${s//$'\r'/\\r} s=${s//$'\t'/\\t}
  if [[ "$s" == *[$'\x01'-$'\x1f']* ]]; then
    for (( i = 0; i < ${#s}; i++ )); do
      c=${s:i:1}
      [[ "$c" != [$'\x01'-$'\x1f'] ]] || printf -v c '\\u%04x' "'$c"
      out+=$c
    done
    s=$out
  fi
  REPLY="\"$s\""
}

# One object {"<key>": "<text>"} on stdout. Usage: _anfs_jl <key> <text>
_anfs_jl() {
  _anfs_jstr "$2"
  printf '{"%s":%s}\n' "$1" "$REPLY"
}

# The summary: held for the end of the run (so its exit is the run's) when this is the tool's own
# process with its EXIT trap (anfs_log_start); else at once, its exit 1 when an item failed
_anfs_jl_summary() {
  local s k counts=""
  for k in "${_ANFS_JL_ORDER[@]}"; do
    _anfs_jstr "$k"
    counts+=",$REPLY:${_ANFS_JL_N[$k]}"
  done
  _anfs_jstr "$1"
  s="{\"summary\":$REPLY,\"counts\":{${counts#,}}"
  if [[ -n "${_ANFS_LOG_STARTED:-}" && "$BASHPID" == "$$" ]]; then
    _ANFS_JL_SUMMARY="$s" _ANFS_JL_AFTER=()
  else
    printf '%s,"exit":%d}\n' "$s" "$_ANFS_JL_FAILED"
  fi
}

# At the end of the run (_anfs_log_end): the summary held, with the run's exit, then what followed
# it. Never fails: stdout may be gone. Usage: _anfs_jl_flush <exit>
_anfs_jl_flush() {
  [[ -n "${_ANFS_JL_SUMMARY:-}" ]] || return 0
  {
    printf '%s,"exit":%d}\n' "$_ANFS_JL_SUMMARY" "$1"
    [[ ${#_ANFS_JL_AFTER[@]} -eq 0 ]] || printf '%s\n' "${_ANFS_JL_AFTER[@]}"
  } 2>/dev/null || true
  _ANFS_JL_SUMMARY="" _ANFS_JL_AFTER=()
}

# --- The plan shape: an action's rows (anfs-gptfs Q11-Q17; table.sh's anfs_row is a list's) -------------------------------------
#
# Every action's plan and run is rows of THING CHANGE STATUS DETAIL, one per thing, the same rows
# in both (a plan is the run's rows with STATUS plan, so `diff <(x -n --json) <(x --json)` shows
# only the statuses), then the summary and one next:
#
#   THING            CHANGE  STATUS   DETAIL
#   anfs/jq          remove  plan     nothing else asks for it
#   anfs/git         keep    plan     asked for by stack:dev
#   Would remove 1, keep 1; nothing is changed (-n)
#   next: ppm remove jq
#
#   anfs_change <thing> <change> <status> [detail] [tool=] [kind=] [parent=] [undo=]
#       CHANGE create, update, remove, keep, skip or run (a step); STATUS plan, done, failed or
#       refused (in a plan too: in the way); - is plan under -n, done otherwise. Text: a line
#       under one header, the thing's column anfs_item_width's; a row with a parent indented
#       under it; failed and refused red, keep and skip dim; -q leaves out all but failed and
#       refused. --json: {"item","change","status","detail","tool","kind","parent","undo"} (null
#       for none; tool is $CLI_TOOL's), counted by status in the summary; a plan row in a run's
#       --json is left out (the run's rows are its JSON). Failed or refused: the run's exit is 1.
#   anfs_changes_plan <summary> [<what> <question>]
#       after the plan's rows: under -n the end (anfs_changes_end) and exit, never asking (1 when a
#       row would be refused, so a script stops before the run); else anfs_confirm <what>
#       <question> when given (-y: at once, the plan printed all the same), and back to run: a
#       refused row is the plan's (under its header) until then, the run's after
#   anfs_changes_end <summary> [next]
#       the summary (under -n with "; nothing is changed (-n)"; none: "Nothing to do"), then one
#       next: <next> given (a run's undo), else under -n the command line without -n; 1 when a
#       row failed or was refused
#   anfs_changes_from <tool> <parent> -- <cmd>...
#       a composed action: <cmd> run with --json (and -n under -n, -y in a run), each of its rows
#       re-emitted under <parent> with tool <tool> (nested on a terminal, tool and parent in
#       --json), its notes and warnings passed on, its summary and next dropped; its exit

ANFS_ROW_CHANGES=" create update remove keep skip run "
ANFS_ROW_STATUSES=" plan done failed refused "
_ANFS_ROWS_HEAD="" _ANFS_ROWS_N=0 _ANFS_ROWS_BAD=0 _ANFS_ROWS_RUN=""

anfs_dry_run() { [[ "${_ANFS_DRY_RUN:-false}" == true ]]; }

anfs_change() {
  local thing="${1:-}" change="${2:-}" status="${3:-}" detail="${4:-}" a tool="${CLI_TOOL:-}" kind="" parent="" undo=""
  [[ -n "$thing" && -n "$change" ]] || { echo "anfs_change: <thing> <change> <status> [detail] [key=value...]" >&2; return 70; }
  if [[ -z "$status" || "$status" == - ]]; then
    if anfs_dry_run; then status=plan; else status=done; fi
  fi
  [[ "$ANFS_ROW_CHANGES" == *" $change "* ]] ||
    { echo "anfs_change: $thing: change '$change' is not one of${ANFS_ROW_CHANGES% }" >&2; return 70; }
  [[ "$ANFS_ROW_STATUSES" == *" $status "* ]] ||
    { echo "anfs_change: $thing: status '$status' is not one of${ANFS_ROW_STATUSES% }" >&2; return 70; }
  if (( $# >= 4 )); then shift 4; else shift $#; fi
  for a in "$@"; do
    case "$a" in
      tool=*) tool="${a#tool=}" ;;
      kind=*) kind="${a#kind=}" ;;
      parent=*) parent="${a#parent=}" ;;
      undo=*) undo="${a#undo=}" ;;
      *) echo "anfs_change: $thing: '$a' is not tool=, kind=, parent= or undo=" >&2; return 70 ;;
    esac
  done
  local bad=false
  [[ "$status" != failed && "$status" != refused ]] || bad=true
  if anfs_json_lines; then
    ! { [[ "$status" == plan ]] && ! anfs_dry_run; } || return 0
    local j k v
    _anfs_jstr "$thing"; j="{\"item\":$REPLY"
    _anfs_jstr "$change"; j+=",\"change\":$REPLY"
    _anfs_jstr "$status"; j+=",\"status\":$REPLY"
    for k in detail tool kind parent undo; do
      v="${!k}"
      if [[ -n "$v" ]]; then _anfs_jstr "$v"; j+=",\"$k\":$REPLY"; else j+=",\"$k\":null"; fi
    done
    [[ -n "${_ANFS_JL_N[$status]+x}" ]] || _ANFS_JL_ORDER+=("$status")
    _ANFS_JL_N[$status]=$(( ${_ANFS_JL_N[$status]:-0} + 1 ))
    ! $bad || { _ANFS_JL_FAILED=1; _ANFS_ROWS_BAD=$(( _ANFS_ROWS_BAD + 1 )); }
    _ANFS_ROWS_N=$(( _ANFS_ROWS_N + 1 ))
    printf '%s}\n' "$j"
    anfs_run_report
    return 0
  fi
  _ANFS_ROWS_N=$(( _ANFS_ROWS_N + 1 ))
  ! $bad || _ANFS_ROWS_BAD=$(( _ANFS_ROWS_BAD + 1 ))
  if anfs_quiet && ! $bad; then _ANFS_RUN_TAIL=""; return 0; fi
  local shown="$thing" pc ps
  [[ -z "$parent" ]] || shown="  $thing"
  # one header a table: the plan's, then the run's (a blank line between). A refused row is the
  # plan's under -n, and in a run until anfs_changes_plan goes on to it (in the way, in the plan)
  local phase=run
  if [[ "$status" == plan ]] || anfs_dry_run ||
    [[ "$status" == refused && "$_ANFS_ROWS_HEAD" == plan && -z "$_ANFS_ROWS_RUN" ]]; then
    phase=plan
  fi
  if [[ "$_ANFS_ROWS_HEAD" != "$phase" ]] && ! anfs_quiet; then
    [[ -z "$_ANFS_ROWS_HEAD" ]] || printf '\n'
    printf '%-*s  %-7s %-8s %s\n' "$ANFS_ITEM_WIDTH" THING CHANGE STATUS DETAIL
    _ANFS_ROWS_HEAD="$phase"
  fi
  printf -v pc '%-7s' "$change"
  printf -v ps '%-8s' "$status"
  if $bad; then anfs_paint 1 error "$status"; ps="$REPLY${ps#"$status"}"
  elif [[ "$change" == keep || "$change" == skip ]]; then anfs_paint 1 dim "$change"; pc="$REPLY${pc#"$change"}"
  fi
  if [[ -n "$detail" ]]; then printf '%-*s  %s %s %s\n' "$ANFS_ITEM_WIDTH" "$shown" "$pc" "$ps" "$detail"
  else printf '%-*s  %s %s\n' "$ANFS_ITEM_WIDTH" "$shown" "$pc" "${ps%"${ps##*[! ]}"}"
  fi
  anfs_run_report
}

anfs_changes_end() {
  local summary="${1:-}" next="${2:-}" a
  local -a line=()
  [[ -n "$summary" ]] || summary="Nothing to do"
  ! anfs_dry_run || summary+="; nothing is changed (-n)"
  anfs_summary "$summary"
  if [[ -z "$next" ]] && anfs_dry_run && [[ -n "${CLI_COMMAND:-}" ]]; then
    for a in "${CLI_LINE[@]}"; do
      [[ "$a" == -n || "$a" == --dry-run || "$a" == --json ]] || line+=("$a")
    done
    next="${CLI_TOOL:-} ${line[*]}"
    next="${next% }"
  fi
  anfs_next "$next"
  (( _ANFS_ROWS_BAD == 0 ))
}

anfs_changes_plan() {
  local summary="${1:-}" rc=0
  if anfs_dry_run; then
    anfs_changes_end "$summary" || rc=$?
    exit "$rc"
  fi
  [[ $# -lt 3 ]] || anfs_confirm "$2" "$3"
  _ANFS_ROWS_RUN=1
  return 0
}

anfs_changes_from() {
  local tool="${1:-}" parent="${2:-}" rc=0 kind thing change status detail undo k p t
  [[ -n "$tool" && "${3:-}" == -- && $# -ge 4 ]] || { echo "anfs_changes_from: <tool> <parent> -- <cmd>..." >&2; return 70; }
  shift 3
  local -a cmd=("$@" --json)
  if anfs_dry_run; then cmd+=(-n); else cmd+=(-y); fi
  local out
  out=$("${cmd[@]}") || rc=$?
  while IFS=$'\x1f' read -r -d '' kind thing change status detail undo k p t; do
    case "$kind" in
      item)
        [[ -n "$change" ]] || change=run
        [[ "$ANFS_ROW_STATUSES" == *" $status "* ]] || case "$status" in
          failed|refused|missing|invalid|rejected) status=failed ;;
          *) if anfs_dry_run; then status=plan; else status=done; fi ;;
        esac
        anfs_change "$thing" "$change" "$status" "$detail" tool="${t:-$tool}" ${k:+kind="$k"} \
          parent="${p:-$parent}" ${undo:+undo="$undo"} || return
        ;;
      note) anfs_note "$thing" ;;
      warning) anfs_warn "$thing" ;;
    esac
  done < <(US=$'\x1f' yq -p json -o yaml -0 '[(if has("item") then "item" elif has("note") then "note" elif has("warning") then "warning" else "other" end), (.item // .note // .warning // ""), (.change // ""), (.status // ""), (.detail // ""), (.undo // ""), (.kind // ""), (.parent // ""), (.tool // "")] | join(strenv(US))' <<< "$out" 2>/dev/null)
  return "$rc"
}

anfs_debug() {
  _anfs_log debug "$*"
  anfs_debug_on || return 0
  anfs_log_tool
  if anfs_color_on 2; then
    printf '\033[2m%s: debug: %s\033[0m\n' "$ANFS_LOG_TOOL" "$*" >&2
  else
    printf '%s: debug: %s\n' "$ANFS_LOG_TOOL" "$*" >&2
  fi
}

# Stop, with exit 69 (EX_UNAVAILABLE), unless <command> is on PATH.
# Usage: anfs_require <command> [how to get it]
anfs_require() {
  command -v "$1" >/dev/null 2>&1 || anfs_fail 69 "$1 is required${2:+ ($2)}"
}
