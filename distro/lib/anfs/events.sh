#!/usr/bin/env bash
# anfs: events — space ids, anfs_event_log (one JSON line per event, appended to the space's log in
# STATE), and `event ls`, the one list command `wsm event ls` and `anfs event ls` share (as
# repo.sh's push is `anfs source push` and `wsm repo push`).
#
#   anfs_event_log [--strict] [--at DIR|--machine] [--severity LEVEL] <type> <subject> [key=value...]
#
# THE LOG: ${XDG_STATE_HOME:-~/.local/state}/anfs/events/<space id>/<YYYY-MM>.jsonl (UTC month),
# events/machine/ for the machine scope (the directory, source /anfs/machine, the bus subject
# anfs.machine.*; a line written before spec 0.51.0 has source /anfs/host, read as the machine
# scope). One CloudEvent per line (1.0, structured JSON), never rewritten:
# the spool a shipper (anfsd: NATS JetStream) sends as is, and a mirror grep reads. Beside each
# month file, <YYYY-MM>.bus.jsonl is anfsd's recorder's: the events published to NATS directly
# (another layer's producers), never written here and never shipped. The spec (anfsv 1, every
# layer's events, language-neutral): https://github.com/anfs-io/events (SPEC.md). What this writes:
#
#   {"specversion":"1.0","id":"<UUIDv7>","source":"/<ns>/spaces/<space id>"|"/<ns>/machine",
#    "type":"io.<ns>.<noun>.<verb>","subject":"...","time":"<UTC, ms>Z",
#    "datacontenttype":"application/json","actor":"<who>","spacepath":"<wsm path>",
#    "host":"<host>","severity":"<level>","anfsv":1,"data":{<string>:<string>...}}
#
# THE NAMESPACE (<ns>; the spec's "Types and namespaces", anfs-lhj86 Q2): the calling package's
# organisation's. The caller is the file that called anfs_event_log: core's own libraries (this
# directory) are anfs's; any other file the organisation of the source checkout it is in (through
# its links: ~/.local/bin/<tool>, ~/.local/lib/anfs/tools/<tool>), else of the job whose worktree it
# is in, else (a test's checkout, bash -c) anfs. A tool of cnfs's package writes io.cnfs.<type> and
# /cnfs/spaces/<id>, never another's. The namespaces are the organisations (anfs_event_namespaces:
# the organisations list, `anfs organization list`), never a list of core's: an organisation that
# is none is refused, and so is a type whose first segment is one (io.anfs.cnfs.* would read as
# cnfs's short type).
# subject, spacepath and host are left out when they have no value. The
# space id is the identity, spacepath only says what wsm called the space when it was written.
# THE HOST (spec 0.50.0, the host extension): the host the event was written on, ANFS_HOST (the
# environment, or anfs.local.env) else this machine's short name ($HOSTNAME before its first dot),
# lower-cased, any character but a-z, 0-9 and - made -, at most 63 (anfs_event_host; anfsd's
# config.Host is the same). THE SEVERITY (spec 0.50.0, the severity extension): debug, info, warn or
# error (OpenTelemetry's names), --severity's, else the type's verb says: failed, refused, denied
# give error, any other info (anfs_event_severity); always written. A reader derives the same for
# an event with none (_anfs_ev_parse's EV_SEVERITY), so events written before the severity extension have one too.
# When the bus joins hosts (anfs/nats: a hub and its leaves), it is how
# their events are told apart; a reader takes an event with none as its own host's. anfs_event_log takes the short type (package.installed). Attribute
# strings (subject, actor, spacepath) hold no control character; data values may (escaped); no
# string holds DEL, a C1 control or bytes that are not UTF-8: such an event is refused, a warning.
# The reader takes any layer's events (io.cnfs.*, /cnfs/spaces/<id>/...; data any JSON object).
#
# THE SPACE: --machine; --at DIR (the nearest space.yml at or above DIR); else the active space
# (scope.sh's anfs_active_space: ANFS_SPACE, a space path or id, then the directory: a job's
# worktree its job's space, the nearest space.yml, an organisation's folder its root space); else
# the machine scope. A space with no id goes to the machine scope, with a warning.
# THE ACTOR: ANFS_ACTOR (when it is <kind>[:<name>]: else a warning, and the detection); else
# the first harness whose package's meta.actor variable is set (actors.sh: <kind>[:<8 of its
# session id>], the kind its package's name); else AI_AGENT's first part; else shell:$USER; the
# first of them that is a valid actor, else shell. There is no role (spec 0.52.0 retired
# actorrole): who acted is the session, and actorspace, the space it acted for, is anfsd's stamp.
#
# ATOMIC, NO LOCKS: a line is at most 4096 bytes (larger is refused) and goes out in one write(2)
# with O_APPEND (cat): bash's printf writes through a 1 KB stdio buffer on macOS and would split it.
# Logging an event never fails the caller: an error is a warning. ANFS_EVENT_LOG=off writes nothing.
# --strict, for an event that is the act itself (agm message answer's message.answered: the bus is
# its transport, anfs-1e99h): no warning; 1 when it is not written (ANFS_EVENT_LOG=off too), the
# why in ANFS_EVENT_WHY.
#
# A RUN'S SPOOL: inside a run anfsd started (agents/02d), ANFS_EVENT_SPOOL_DIR is the run's own
# directory (~/.local/state/anfs/tools/anfsd/runs/<run id>/events): events go to
# $ANFS_EVENT_SPOOL_DIR/<space id>|machine/<YYYY-MM>.jsonl instead of the log, and anfsd moves them into
# the log under the run's identity (it stamps actor, actorspace, actorrun, and keeps a
# differing claim in actorclaimed). The line may then be at most 4096 - 512 bytes, the room the
# stamp needs. Reading (event ls, report wait) still reads the log: a run sees its own events
# there once anfsd has ingested them, a second or so later.
#
# A CURSOR (agents/06a): where a reader is in the log, as a byte offset per month file (the
# shipper's cursors.json shape), never an id: ids are creation order, and a line can be appended
# late with an older id (a run's own events, ingested a second or more later; the recorder's
# .bus.jsonl). The month files are append-only, so an offset is exact. One line of JSON:
#
#   {"v":1,"files":{"<scope>/2026-10.jsonl":418233,"<scope>/2026-10.bus.jsonl":2071},
#    "last":"<the last delivered event's id, for display>","at":"<UTC>"}
#
# (a pending cursor, lease.sh's, also has "claim"). A key is <scope>/<file> (the space id or machine):
# one shape for a reader of one scope or many. The offset is just past the last complete line
# consumed. A file not in the map is read from its start when its month is the newest the map has
# for its scope (or, with none, the month of "at") or newer, and is done when older. An offset past
# a file's end is warned about once and that file is read from 0: a duplicate, never a gap.
# anfs_event_backlog (what a shipper's offsets leave unread, per scope),
# anfs_event_cursor_init (the ends of the current files), anfs_event_from <cursor> <fn> (the
# backlog from the positions, file by file, in log order), anfs_event_follow_from <cursor> <fn>
# (then following), anfs_event_cursor_save <file> [claim] (the positions reached, through
# files.sh's anfs_write_atomic), anfs_event_cursor_current <file> (whether anything is past it:
# one stat, a reader's freshness check, dsm's index); `event ls --cursor FILE` is them.
#
# Functions only, the bash floor (5.2: EPOCHREALTIME, SRANDOM), no tool's code. Needs paths.sh,
# log.sh, and for event ls cli.sh and table.sh; for cursors files.sh. actors.sh, beside it, is
# sourced on the first detection (the harnesses' declarations, through ppm).

ANFS_EVENT_HOME="$ANFS_STATE_HOME/events"
ANFS_EVENT_MAX=4096
# What a line written into a run's spool (ANFS_EVENT_SPOOL_DIR) leaves for anfsd's stamp
ANFS_EVENT_STAMP_RESERVE=512
# The severity extension's levels (spec 0.50.0), lowest first; the verbs an event with none is an
# error by
_ANFS_EVENT_SEVERITIES="debug info warn error"
ANFS_EVENT_ERROR_VERBS="failed refused denied"

# The severity of an event of <type> (any form: its last segment is the verb) with severity
# attribute <given> ("" for none), into REPLY: given when it is a level, else from the verb
anfs_event_severity() {
  if [[ -n "${2:-}" && " $_ANFS_EVENT_SEVERITIES " == *" $2 "* ]]; then REPLY="$2"; return 0; fi
  if [[ " $ANFS_EVENT_ERROR_VERBS " == *" ${1##*.} "* ]]; then REPLY=error; else REPLY=info; fi
}

# The levels at or above <level> as a comma list into REPLY (warn: warn,error); 1 when it is none
anfs_event_at_or_above() {
  local l on=false out=""
  for l in $_ANFS_EVENT_SEVERITIES; do
    [[ "$l" != "$1" ]] || on=true
    ! $on || out+="${out:+,}$l"
  done
  $on || return 1
  REPLY="$out"
}

# --- space ids ------------------------------------------------------------------------------

# A new space id into REPLY: 10 characters of a-z2-7 (base32's lowercase alphabet), from SRANDOM
anfs_space_id_new() {
  local a=abcdefghijklmnopqrstuvwxyz234567 i
  REPLY=""
  for (( i = 0; i < 10; i++ )); do REPLY+="${a:SRANDOM % 32:1}"; done
}

# The id: line of a space.yml into REPLY. 0 a valid id (10 of a-z0-9); 1 none (or no file); 2 a
# value that is not one (REPLY holds it). Top-level `id:` only, read without yq.
anfs_space_id_read() {
  local line re='^id:[[:space:]]*["'"'"']?([^"'"'"'#[:space:]]*)["'"'"']?[[:space:]]*(#.*)?$'
  REPLY=""
  [[ -f "$1" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" == id:* && "$line" =~ $re ]] || continue
    REPLY="${BASH_REMATCH[1]}"
    [[ "$REPLY" =~ ^[a-z0-9]{10}$ ]] && return 0
    return 2
  done < "$1"
  return 1
}

# Write `id: <id>` into a space.yml (a real file, not a link) that has no id: before its first line
# that is neither a comment nor blank, nor the document's opening `---` (the id goes after it, so
# the file stays one YAML document: anfs-a14pw); a {} file becomes the id alone; another flow
# mapping is rewritten by yq. Atomic (a temp file beside it, then mv). 1 on any failure.
anfs_space_id_write() {
  local f="$1" id="$2" tmp line done=false body="" opened=false
  [[ -f "$f" && ! -L "$f" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]] && continue
    if ! $opened && [[ "$line" =~ ^---[[:space:]]*(#.*)?$ ]]; then opened=true; continue; fi
    body="$line"; break
  done < "$f"
  if [[ "$body" == "{"* && ! "$body" =~ ^\{[[:space:]]*\}[[:space:]]*$ ]]; then
    ID="$id" yq -i -P '.id = strenv(ID)' "$f"
    return
  fi
  tmp=$(mktemp "${f%/*}/.space.yml.XXXXXX") || return 1
  opened=false
  {
    while IFS= read -r line || [[ -n "$line" ]]; do
      if ! $done && [[ ! "$line" =~ ^[[:space:]]*(#.*)?$ ]]; then
        if ! $opened && [[ "$line" =~ ^---[[:space:]]*(#.*)?$ ]]; then
          opened=true
          printf '%s\n' "$line"
          continue
        fi
        done=true
        printf 'id: %s\n' "$id"
        [[ "$line" =~ ^\{[[:space:]]*\}[[:space:]]*$ ]] && continue
      fi
      printf '%s\n' "$line"
    done < "$f"
    $done || printf 'id: %s\n' "$id"
  } > "$tmp" && mv -f -- "$tmp" "$f" || { rm -f -- "$tmp"; return 1; }
}

# --- where a space is -------------------------------------------------------------------------

# The space path of source checkout <org>/<dir>'s spaces/: <org> for an organisation's default
# source (sources/<org>/anfs), <org>/<label> for another source of it (it mounts at its label)
_anfs_ev_mount() {
  local org="${1%%/*}" dir="${1#*/}"
  if [[ "$dir" == "${GITSRC_DEFAULT_DIR:-anfs}" ]]; then REPLY="$org"; else REPLY="$org/$dir"; fi
}

# The wsm path of a directory holding a space.yml, into REPLY ("" when it is in neither the tree
# nor a source's spaces/): an installed space's (paths.sh's anfs_space_path: organizations/<org>/
# spaces/<rest>), or <sources>/<org>/<dir>/spaces/<rest> (<org>/<rest> from the default source,
# <org>/<dir>/<rest> from another source)
_anfs_ev_path_try() {
  local d="$1" r
  REPLY=""
  anfs_space_path "$d" && return 0
  if [[ "$d" == "$_ANFS_SOURCES_DIR"/*/*/spaces || "$d" == "$_ANFS_SOURCES_DIR"/*/*/spaces/* ]]; then
    r="${d#"$_ANFS_SOURCES_DIR"/}"
    _anfs_ev_mount "${r%%/spaces*}"
    r="${r#*/spaces}"
    REPLY+="${r}"
    return 0
  fi
  return 1
}
# The canonical path of directory <dir> (absolute) into REPLY, in this shell and back: no subshell,
# a scope is resolved at a tool's start. 1, REPLY empty, when it cannot be entered
_anfs_ev_canon() {
  local here="$PWD"
  REPLY=""
  if [[ -n "$here" && -d "$here" ]]; then
    builtin cd -P -- "$1" 2>/dev/null || return 1
    REPLY="$PWD"
    builtin cd -- "$here" 2>/dev/null || builtin cd -P -- "$here" 2>/dev/null || true
  else
    REPLY=$(cd -P -- "$1" 2>/dev/null && pwd -P) || { REPLY=""; return 1; }
  fi
}

_anfs_ev_path_of() {
  local d="$1" c
  _anfs_ev_path_try "$d" && return 0
  # Through links: canonical (an installed space's compares both sides canonical itself)
  _anfs_ev_canon "$d" || return 0
  c="$REPLY"
  _anfs_ev_path_try "$c" && return 0
  # A local source: <sources>/<org>/<dir> is a link to it
  local s sc
  for s in "$_ANFS_SOURCES_DIR"/*/*; do
    [[ -L "$s" && -d "$s/spaces" ]] || continue
    _anfs_ev_canon "$s/spaces" || continue
    sc="$REPLY"
    if [[ "$c" == "$sc" || "$c" == "$sc"/* ]]; then
      _anfs_ev_mount "${s#"$_ANFS_SOURCES_DIR"/}"
      REPLY+="${c#"$sc"}"
      return 0
    fi
  done
  REPLY=""
  return 0
}

# The space at or above <dir>: _ANFS_EV_SPATH, _ANFS_EV_SID ("" when none or invalid; ANFS_EV_SIDRC is
# anfs_space_id_read's status), ANFS_EV_SFILE. 1 when no space.yml is at or above it.
anfs_event_space_at() {
  local d="$1"
  _ANFS_EV_SPATH="" _ANFS_EV_SID="" ANFS_EV_SFILE="" ANFS_EV_SIDRC=1
  [[ "$d" == /* ]] || d="$PWD/$d"
  while :; do
    if [[ -f "$d/space.yml" ]]; then
      ANFS_EV_SFILE="$d/space.yml"
      _anfs_ev_path_of "${d:-/}"; _ANFS_EV_SPATH="$REPLY"
      anfs_space_id_read "$ANFS_EV_SFILE" && _ANFS_EV_SID="$REPLY" ANFS_EV_SIDRC=0 || ANFS_EV_SIDRC=$?
      return 0
    fi
    [[ -n "$d" && "$d" != / ]] || return 1
    d="${d%/*}"
  done
}

# The space a wsm path names (<org>/<path>; installed, else in its source: another source of the organisation
# mounted at the path's first segment, else the organisation's default source): the same
# variables; 1 when none
anfs_event_space_named() {
  local p="${1%/}" f org rest m src
  _ANFS_EV_SPATH="" _ANFS_EV_SID="" ANFS_EV_SFILE="" ANFS_EV_SIDRC=1
  [[ -n "$p" && "$p" != /* && "$p" != *..* ]] || return 1
  anfs_space_dir "$p"; local inst="$REPLY"
  org="${p%%/*}" rest="${p#"$org"}" rest="${rest#/}" m="${rest%%/*}"
  if [[ -n "$m" && "$m" != "${GITSRC_DEFAULT_DIR:-anfs}" && -d "$_ANFS_SOURCES_DIR/$org/$m/spaces" ]]; then
    rest="${rest#"$m"}" src="$_ANFS_SOURCES_DIR/$org/$m/spaces${rest}/space.yml"
  else
    src="$_ANFS_SOURCES_DIR/$org/${GITSRC_DEFAULT_DIR:-anfs}/spaces${rest:+/$rest}/space.yml"
  fi
  for f in "$inst/space.yml" "$src"; do
    [[ -f "$f" ]] || continue
    ANFS_EV_SFILE="$f" _ANFS_EV_SPATH="$p"
    anfs_space_id_read "$f" && _ANFS_EV_SID="$REPLY" ANFS_EV_SIDRC=0 || ANFS_EV_SIDRC=$?
    return 0
  done
  return 1
}

# --- log ----------------------------------------------------------------------------------------

# A JSON string for <text>, quotes included, into REPLY: every control character escaped
_anfs_ev_str() {
  local LC_ALL=C s="$1" out="" c i
  s="${s//\\/\\\\}" s="${s//\"/\\\"}" s="${s//$'\n'/\\n}" s="${s//$'\t'/\\t}" s="${s//$'\r'/\\r}"
  if [[ "$s" == *[$'\x01'-$'\x1f']* ]]; then
    for (( i = 0; i < ${#s}; i++ )); do
      c="${s:i:1}"
      if [[ "$c" == [$'\x01'-$'\x1f'] ]]; then printf -v c '\\u%04x' "'$c"; fi
      out+="$c"
    done
    s="$out"
  fi
  REPLY="\"$s\""
}

# Whether <text> may be in an event; the reason into _ANFS_EV_WHY when not. Valid UTF-8, no DEL
# and no C1 control (U+007F-U+009F) anywhere; with <attr> (an attribute's name) no C0 control
# either (the spec's attr.control: data's strings may hold them, escaped). Bytes, no fork: under
# LC_ALL=C, each well-formed UTF-8 sequence is replaced by one ASCII byte, and a byte >= 0x80 left
# is one that is not UTF-8 (bash's own patterns: macOS's regcomp refuses high-byte ranges).
_anfs_ev_text_ok() {
  local LC_ALL=C s="$1" attr="${2:-}" c=$'[\x80-\xbf]'
  if [[ -n "$attr" && "$s" == *[$'\x01'-$'\x1f']* ]]; then _ANFS_EV_WHY="$attr has a control character"; return 1; fi
  if [[ "$s" == *$'\x7f'* || "$s" == *$'\xc2'[$'\x80'-$'\x9f']* ]]; then
    _ANFS_EV_WHY="${attr:-a data value} has a DEL or C1 control character"; return 1
  fi
  [[ "$s" == *[$'\x80'-$'\xff']* ]] || return 0
  s="${s//$'\xf0'[$'\x90'-$'\xbf']$c$c/u}" s="${s//[$'\xf1'-$'\xf3']$c$c$c/u}" s="${s//$'\xf4'[$'\x80'-$'\x8f']$c$c/u}"
  s="${s//$'\xe0'[$'\xa0'-$'\xbf']$c/u}" s="${s//[$'\xe1'-$'\xec'$'\xee'$'\xef']$c$c/u}" s="${s//$'\xed'[$'\x80'-$'\x9f']$c/u}"
  s="${s//[$'\xc2'-$'\xdf']$c/u}"
  [[ "$s" != *[$'\x80'-$'\xff']* ]] && return 0
  _ANFS_EV_WHY="${attr:-a data value} is not UTF-8"
  return 1
}

# Whether <actor> is the spec's: <kind>[:<name>], the kind [a-z][a-z0-9-]*, the name no space or
# control character, at most 128 bytes
_anfs_ev_actor_ok() {
  local LC_ALL=C a="$1"
  (( ${#a} <= 128 )) && [[ "$a" =~ ^[a-z][a-z0-9-]*(:.+)?$ && "$a" != *[$'\x01'-$'\x20']* ]] &&
    _anfs_ev_text_ok "$a" actor
}

# Who acts, into REPLY (see the header): the first valid of ANFS_ACTOR (else a warning), the
# harnesses' declarations (actors.sh), AI_AGENT, shell:$USER; shell when none is
_anfs_ev_actor() {
  local k
  if [[ -n "${ANFS_ACTOR:-}" ]]; then
    REPLY="$ANFS_ACTOR"
    _anfs_ev_actor_ok "$REPLY" && return 0
    _anfs_ev_warn "ANFS_ACTOR=$(LC_ALL=C; printf '%q' "$ANFS_ACTOR") is not <kind>[:<name>]: the actor is detected instead"
  fi
  if declare -F anfs_actors_load >/dev/null || source "${BASH_SOURCE[0]%/*}/actors.sh" 2>/dev/null; then
    anfs_actors_load
    for k in "${ANFS_ACTOR_KINDS[@]}"; do
      anfs_actor_of "$k" && _anfs_ev_actor_ok "$REPLY" && return 0
    done
  fi
  if [[ -n "${AI_AGENT:-}" ]]; then
    REPLY="${AI_AGENT%%_*}"
    _anfs_ev_actor_ok "$REPLY" && return 0
  fi
  REPLY="shell:${USER:-${LOGNAME:-unknown}}"
  _anfs_ev_actor_ok "$REPLY" && return 0
  REPLY=shell
}

# A UUIDv7 (RFC 9562) for <ms> into REPLY: 48 bits of time, version 7, 12 random bits, variant
# 10, 62 random bits. SRANDOM is the kernel's CSPRNG (getrandom/arc4random), with no fork.
anfs_uuid7() {
  local ts
  printf -v ts '%012x' "$1"
  printf -v REPLY '%s-%s-7%03x-%04x-%04x%08x' "${ts:0:8}" "${ts:8:4}" \
    $(( SRANDOM & 0xfff )) $(( 0x8000 | (SRANDOM & 0x3fff) )) $(( SRANDOM & 0xffff )) "$SRANDOM"
}

# This machine's name as the host extension writes it, into REPLY ("" when none can be made): see the
# header. Worked out once per process.
_ANFS_EV_HOST="" _ANFS_EV_HOST_DONE=false
anfs_event_host() {
  if ! $_ANFS_EV_HOST_DONE; then
    local raw set="${ANFS_HOST:-}"
    _ANFS_EV_HOST_DONE=true
    # anfs's setting where anfs's settings are not loaded (anfs/nats's hooks, anfs bus, agm's hooks)
    if [[ -z "$set" ]] && declare -F anfs_conf_value >/dev/null && anfs_conf_value anfs ANFS_HOST; then set="$REPLY"; fi
    for raw in "$set" "${HOSTNAME:-}"; do
      _anfs_ev_hostname "$raw"
      [[ -z "$REPLY" ]] || { _ANFS_EV_HOST="$REPLY"; break; }
    done
  fi
  REPLY="$_ANFS_EV_HOST"
}

# A raw host name as the host extension's value, into REPLY ("" when nothing is left): before the
# first dot, lower-cased, other characters -, the -s at the ends dropped, at most 63
_anfs_ev_hostname() {
  local LC_ALL=C h="${1#"${1%%[![:space:]]*}"}"
  h="${h%%.*}" h="${h,,}" h="${h//[!a-z0-9-]/-}"
  while [[ "$h" == -* ]]; do h="${h#-}"; done
  while [[ "$h" == *- ]]; do h="${h%-}"; done
  h="${h:0:63}"
  while [[ "$h" == *- ]]; do h="${h%-}"; done
  REPLY="$h"
}

# THE ENVELOPE, built here and only here, into REPLY: a CloudEvents 1.0 event in the structured JSON
# format, our profile version 1 (anfsv). Readers go through _anfs_ev_parse. Arguments: <id> <time>
# <space id> <space path> <short type> <subject> <actor> <data: the members, already JSON> [<host>
# [<severity> [<namespace>, default anfs]]]. Empty is absent: an optional attribute with no value
# is left out. data is last, which the bash reader relies on.
_anfs_ev_envelope() {
  local id="$1" t="$2" sid="$3" spath="$4" type="$5" subject="$6" actor="$7" data="$8" host="${9:-}" sev="${10:-}" ns="${11:-anfs}" l
  l="{\"specversion\":\"1.0\",\"id\":\"$id\",\"source\":\""
  if [[ -n "$sid" ]]; then l+="/$ns/spaces/$sid\""; else l+="/$ns/machine\""; fi
  l+=",\"type\":\"io.$ns.$type\""
  if [[ -n "$subject" ]]; then _anfs_ev_str "$subject"; l+=",\"subject\":$REPLY"; fi
  l+=",\"time\":\"$t\",\"datacontenttype\":\"application/json\""
  _anfs_ev_str "$actor"; l+=",\"actor\":$REPLY"
  if [[ -n "$spath" ]]; then _anfs_ev_str "$spath"; l+=",\"spacepath\":$REPLY"; fi
  [[ -z "$host" ]] || l+=",\"host\":\"$host\""
  [[ -z "$sev" ]] || l+=",\"severity\":\"$sev\""
  REPLY="$l,\"anfsv\":1,\"data\":{$data}}"
}

# Warn without needing log.sh's state
_anfs_ev_warn() {
  if declare -F anfs_warn >/dev/null; then anfs_warn "$*"; else echo "${CLI_TOOL:-anfs}: $*" >&2; fi
}

# The namespaces (the spec's REGISTRY.md: io.<ns>.* is its owner's), into REPLY: " anfs <org>... ",
# each organisation's name, once a process. From the organisations list: this process's merged view
# when it read one (sources.sh's gitsrc_collect), else the view the last `anfs organization list`,
# `source list` or `source pull` recorded ($ANFS_STATE_HOME/sources.view), else `anfs organization
# list --json` (with the event log off: it records the view, and logs nothing here). anfs is always one.
_ANFS_EV_NAMESPACES=""
anfs_event_namespaces() {
  if [[ -z "$_ANFS_EV_NAMESPACES" ]]; then
    local names=" anfs " n k f="${GITSRC_STATE_DIR:-${ANFS_STATE_HOME:-}}/sources.view" out re='"organization":"([a-z0-9][a-z0-9._-]*)"'
    if [[ -n "${GITSRC_O_NAMES[*]:-}" ]]; then
      for n in "${GITSRC_O_NAMES[@]}"; do [[ "$names" == *" $n "* ]] || names+="$n "; done
    elif [[ -f "$f" ]]; then
      while IFS=$'\t' read -r k n _; do
        [[ "$k" != O || "$names" == *" $n "* ]] || names+="$n "
      done < "$f"
    elif out=$(ANFS_EVENT_LOG=off anfs organization list --json </dev/null 2>/dev/null); then
      while [[ "$out" =~ $re ]]; do
        n="${BASH_REMATCH[1]}" out="${out#*"${BASH_REMATCH[0]}"}"
        [[ "$names" == *" $n "* ]] || names+="$n "
      done
    fi
    _ANFS_EV_NAMESPACES="$names"
  fi
  REPLY="$_ANFS_EV_NAMESPACES"
}

# The namespace of the file <file> that logs (a BASH_SOURCE entry), into REPLY: its package's
# organisation (the header's THE NAMESPACE); anfs for core's libraries and a file in no source
# checkout or job. Once a file.
declare -gA _ANFS_EV_NS_OF=()
_anfs_ev_ns_of() {
  local f="$1" d c n=0 t root
  REPLY=anfs
  [[ -n "$f" && "$f" != main && "${f%/*}" != "${BASH_SOURCE[0]%/*}" ]] || return 0
  [[ "$f" == /* ]] || f="$PWD/$f"
  [[ -z "${_ANFS_EV_NS_OF[$f]:-}" ]] || { REPLY="${_ANFS_EV_NS_OF[$f]}"; return 0; }
  local key="$f"
  # a tool's command is a link to the file in its package (~/.local/bin/<tool>)
  while [[ -L "$f" ]] && (( n++ < 8 )); do
    t=$(readlink -- "$f") || break
    [[ "$t" == /* ]] || t="${f%/*}/$t"
    f="$t"
  done
  d="${f%/*}"
  if _anfs_ev_canon "$d"; then c="$REPLY"; else c=""; fi
  declare -F _anfs_scope_source_org >/dev/null || source "${BASH_SOURCE[0]%/*}/scope.sh"
  if _anfs_scope_source_org "$d" "$c"; then :
  elif [[ -n "$c" ]] && anfs_root data.organizations 2>/dev/null && root="$REPLY" &&
    { _anfs_ev_canon "$root" && root="$REPLY"; true; } && [[ "$c" == "$root"/*/jobs/*/* ]]; then
    REPLY="${c#"$root"/}" REPLY="${REPLY%%/*}"
  else
    REPLY=anfs
  fi
  _ANFS_EV_NS_OF[$key]="$REPLY"
}

anfs_event_log() {
  if [[ "${1:-}" == --strict ]]; then
    shift
    ANFS_EVENT_WHY=""
    [[ "${ANFS_EVENT_LOG:-on}" != off ]] || { ANFS_EVENT_WHY="the event log is off (ANFS_EVENT_LOG=off)"; return 1; }
    _anfs_event_log "$@" || { ANFS_EVENT_WHY="${_ANFS_EV_WHY:-not written}"; return 1; }
    return 0
  fi
  [[ "${ANFS_EVENT_LOG:-on}" != off ]] || return 0
  _anfs_event_log "$@" || _anfs_ev_warn "event ${_ANFS_EV_TYPE:-${1:-?}} not recorded${_ANFS_EV_WHY:+: $_ANFS_EV_WHY}"
  return 0
}

_anfs_event_log() {
  local at="" machine=false type subject sid="" spath="" actor data="" kv k v line dir us ms t file n sev=""
  _ANFS_EV_WHY="" _ANFS_EV_TYPE=""
  while [[ "${1:-}" == --* ]]; do
    case "$1" in
      --machine) machine=true; shift ;;
      --at) at="${2:-}"; shift 2 || return 1 ;;
      --severity)
        sev="${2:-}"; shift 2 || return 1
        [[ " $_ANFS_EVENT_SEVERITIES " == *" $sev "* ]] || { _ANFS_EV_WHY="severity '$sev' is not one of $_ANFS_EVENT_SEVERITIES"; return 1; }
        ;;
      *) _ANFS_EV_WHY="unknown option $1"; return 1 ;;
    esac
  done
  [[ $# -ge 2 ]] || { _ANFS_EV_WHY="usage: anfs_event_log [--at DIR|--machine] [--severity LEVEL] <type> <subject> [key=value...]"; return 1; }
  type="$1" subject="$2" _ANFS_EV_TYPE="$1"
  shift 2
  [[ "$type" =~ ^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*)+$ ]] || { _ANFS_EV_WHY="'$type' is not <noun>.<verb>"; return 1; }
  # The namespace: the calling file's organisation's (the frame above anfs_event_log's)
  local ns i=1
  while [[ "${BASH_SOURCE[$i]:-}" == "${BASH_SOURCE[0]}" ]] && (( i < ${#BASH_SOURCE[@]} )); do i=$(( i + 1 )); done
  _anfs_ev_ns_of "${BASH_SOURCE[$i]:-}"; ns="$REPLY"
  anfs_event_namespaces
  [[ "$ns" =~ ^[a-z][a-z0-9-]*$ && "$REPLY" == *" $ns "* ]] ||
    { _ANFS_EV_WHY="the organisation $ns is no namespace (anfs organization list)"; return 1; }
  # io.anfs.cnfs.* would read as cnfs's short type (the spec, "Types and namespaces")
  [[ "$REPLY" != *" ${type%%.*} "* ]] ||
    { _ANFS_EV_WHY="'$type' starts with ${type%%.*}, an organisation's namespace"; return 1; }
  if [[ -n "$subject" ]]; then _anfs_ev_text_ok "$subject" subject || return 1; fi

  # The space
  if ! $machine; then
    local found=false
    if [[ -n "$at" ]]; then
      anfs_event_space_at "$at" && found=true
      spath="$_ANFS_EV_SPATH" sid="$_ANFS_EV_SID"
    else
      # the active space (scope.sh's anfs_active_space): ANFS_SPACE, else the directory; never a
      # command's --space (a list's may name many), never a line on stderr
      local arc=0
      declare -F anfs_active_space >/dev/null || source "${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/scope.sh"
      _ANFS_SPACE_OPT="" anfs_active_space --quiet || arc=$?
      case "$arc" in
        0) found=true spath="$_ANFS_ACTIVE_SPACE" sid="$_ANFS_ACTIVE_SID"
           [[ -n "$_ANFS_ACTIVE_DIR" ]] || ANFS_EV_SFILE="" ;;
        2) _anfs_ev_warn "ANFS_SPACE=$ANFS_SPACE names no space: the event goes to the machine scope" ;;
        # a space.yml in no space's tree still says its id
        *) if anfs_event_space_at "$PWD"; then found=true spath="$_ANFS_EV_SPATH" sid="$_ANFS_EV_SID"; fi ;;
      esac
    fi
    if $found; then
      if [[ -n "$spath" ]]; then _anfs_ev_text_ok "$spath" spacepath || return 1; fi
      [[ -n "$sid" ]] || _anfs_ev_warn "the space ${spath:-at $(anfs_display "${ANFS_EV_SFILE%/*}")} has no id (wsm id create ${spath:-<space>}): the event goes to the machine scope"
    fi
  fi

  # Who
  _anfs_ev_actor; actor="$REPLY"

  # What changed
  for kv in "$@"; do
    k="${kv%%=*}" v="${kv#*=}"
    [[ "$kv" == *=* && "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { _ANFS_EV_WHY="'$kv' is not key=value"; return 1; }
    _anfs_ev_text_ok "$v" || { _ANFS_EV_WHY="data.$k: ${_ANFS_EV_WHY#a data value }"; return 1; }
    _anfs_ev_str "$v"
    data+="${data:+,}\"$k\":$REPLY"
  done

  # When: milliseconds (a test may fix them)
  if [[ -n "${_ANFS_EVENT_TEST_MS:-}" ]]; then ms="$_ANFS_EVENT_TEST_MS"
  else us="${EPOCHREALTIME//[!0-9]/}"; ms=$(( 10#$us / 1000 ))
  fi
  anfs_uuid7 "$ms"; local id="$REPLY"
  TZ=UTC printf -v t '%(%Y-%m-%dT%H:%M:%S)T' $(( ms / 1000 ))
  printf -v t '%s.%03dZ' "$t" $(( ms % 1000 ))

  anfs_event_severity "$type" "$sev"; sev="$REPLY"
  anfs_event_host
  _anfs_ev_envelope "$id" "$t" "$sid" "$spath" "$type" "$subject" "$actor" "$data" "$REPLY" "$sev" "$ns"
  line="$REPLY"

  local max=$ANFS_EVENT_MAX root="$ANFS_EVENT_HOME"
  if [[ -n "${ANFS_EVENT_SPOOL_DIR:-}" ]]; then
    root="${ANFS_EVENT_SPOOL_DIR%/}" max=$(( ANFS_EVENT_MAX - ANFS_EVENT_STAMP_RESERVE ))
  fi
  n=$(LC_ALL=C; printf '%s' "${#line}")
  if (( n + 1 > max )); then
    _ANFS_EV_WHY="$(( n + 1 )) bytes, over $max: keep data small"
    return 1
  fi
  dir="$root/${sid:-machine}"
  file="$dir/${t:0:7}.jsonl"
  if [[ ! -d "$dir" ]]; then
    mkdir -p -- "$dir" 2>/dev/null || { _ANFS_EV_WHY="cannot make $(anfs_display "$dir")"; return 1; }
  fi
  # One write(2), O_APPEND
  cat >> "$file" <<< "$line" 2>/dev/null || { _ANFS_EV_WHY="cannot append to $(anfs_display "$file")"; return 1; }
}

# --- event ls -----------------------------------------------------------------------------------

# Declare `<tool> event list` (typed ls: the verb's) and `event show` with the shared options; extra cli_cmd words (anfs's
# --all) go on the end
anfs_event_cli() {
  local what="$1"
  shift
  cli_group event "The event log: what happened, in which space, by whom"
  cli_cmd "event list" "The event log's events, oldest first

The events of $what, oldest first: EVENT (time, type), SUBJECT,
SPACE, BY, and HOST (where it was written) when the events shown come
from more than one host (a bus joining hosts). -f keeps printing new ones; -f --once ends at the
first match (how an agent waits: wsm event ls -f --once
--type run.completed --subject <run id>). The list flags filter
them: --type (short, package.*, or full, io.anfs.package.*), --domain
(the type without its verb: package, source), --severity (debug,
info, warn, error; warn+ is warn and above), --subject, --space,
--source, --by (who acted), --actor, --host; --json is
the lines as stored. An event with no severity has its verb's:
failed, refused and denied are error, the rest info. A page is by
id (--limit N, then --after a page's next_cursor or --offset N;
--json: {rows, total, offset, next_cursor}): ids, not log positions, so a line that arrives late
with an older id is not on a later page; to resume without a gap,
use --cursor FILE" \
    --opt "--since WHEN: Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)" \
    --opt "--cursor FILE: Read from the log positions FILE holds (from the ends of the current files when it does not exist yet), in log order, and save the positions reached into it: resumes exactly, whatever the ids" \
    --opt "-f --follow: Keep printing new events as they are appended" \
    --opt "--once: With -f, print the first match and exit 0" \
    "$@" --arg "[spec...]" \
    --table "EVENT:event SUBJECT:subject SPACE:space BY:by :host :type[] :actor :domain :severity :source"
  cli_cmd "event show" "One event, by its id: the line as it is stored

One event of $what, by its id (event ls --json's id): the line as
the log stores it (a CloudEvent), --json or not; 69 when no event has
it" --arg "event: its id" --detail text
}
# What event show's EVENT completes to (complete_event, cli.sh's kind): the newest ids (they sort
# by time: UUIDv7), the last lines of each scope's newest month file, never the whole log
complete_event() {
  local d f ANFS_EVENT_EVERY=true
  _anfs_ev_scopes 2>/dev/null || return 0
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    [[ -n "$_EV_MONTH" ]] || continue
    for f in "$d/$_EV_MONTH.jsonl" "$d/$_EV_MONTH.bus.jsonl"; do
      [[ ! -f "$f" ]] || tail -n 40 "$f"
    done
  done | sed -n 's/^{[^{]*"id":"\([^"]*\)".*/\1/p' | sort -r | head -n 40
  return 0
}

# THE ACCESSOR: an event line's attributes into EV_* (ID TIME SID SPATH TYPE (short: without
# io.anfs. for anfs's types, without io. for another layer's) FULLTYPE DOMAIN (the short type
# without its verb) SOURCE SUBJECT ACTOR HOST SEVERITY (the event's, else its verb's)); 1 when
# it is not one of ours (specversion 1.0, anfsv 1). Everything that reads the log goes through
# this. Any layer's event: SID is the space id of any /<layer>/spaces/<id>[/...] source. The
# attributes are looked for before "data", which the spec's canonical form puts last (whatever
# data holds: another layer's is any JSON object); a quote inside a string is always escaped, so
# `,"name":"` can only be an attribute.
_anfs_ev_unq() {
  local s="$1"
  s="${s//\\\"/\"}" s="${s//\\n/ }" s="${s//\\t/ }" s="${s//\\\\/\\}"
  REPLY="$s"
}
_anfs_ev_attr() {
  local re='[{,]"'"$1"'":"(([^"\\]|\\.)*)"'
  REPLY=""
  [[ "$2" =~ $re ]] || return 0
  _anfs_ev_unq "${BASH_REMATCH[1]}"
}
_anfs_ev_parse() {
  local head="${1%%,\"data\":*}"
  [[ "$1" == "{"*"}" && "$head" == *'"specversion":"1.0"'* && "$head" == *'"anfsv":1'* ]] || return 1
  _anfs_ev_attr id "$head"; EV_ID="$REPLY"
  [[ -n "$EV_ID" ]] || return 1
  _anfs_ev_attr time "$head"; EV_TIME="$REPLY"
  _anfs_ev_attr type "$head"; EV_FULLTYPE="$REPLY" EV_TYPE="$REPLY"
  case "$REPLY" in io.anfs.*) EV_TYPE="${REPLY#io.anfs.}" ;; io.*) EV_TYPE="${REPLY#io.}" ;; esac
  EV_DOMAIN="${EV_TYPE%.*}"
  _anfs_ev_attr source "$head"; EV_SOURCE="$REPLY" EV_SID=""
  [[ ! "$REPLY" =~ ^/[a-z][a-z0-9-]*/spaces/([a-z0-9]{10})(/|$) ]] || EV_SID="${BASH_REMATCH[1]}"
  _anfs_ev_attr subject "$head"; EV_SUBJECT="$REPLY"
  _anfs_ev_attr actor "$head"; EV_ACTOR="$REPLY"
  _anfs_ev_attr spacepath "$head"; EV_SPATH="$REPLY"
  _anfs_ev_attr host "$head"; EV_HOST="$REPLY"
  _anfs_ev_attr severity "$head"
  anfs_event_severity "$EV_TYPE" "$REPLY"; EV_SEVERITY="$REPLY"
  return 0
}

# Whether a line passes --since, --after's event id and the list flags (anfs_list_match, on its row: so
# --json, -f and --once are filtered as the table is)
_anfs_ev_match() {
  _anfs_ev_parse "$1" || return 1
  [[ -z "$_EVF_SINCE" || ! "$EV_TIME" < "$_EVF_SINCE" ]] || return 1
  [[ -z "$_EVF_AFTER" || "$EV_ID" > "$_EVF_AFTER" ]] || return 1
  anfs_list_filtering || return 0
  _anfs_ev_row
  anfs_list_match "$REPLY"
}

# The parsed line's row, into REPLY: EVENT (time and short type), SUBJECT, SPACE, BY (the actor;
# an older line's actorrole, retired, is not shown); then, for the filters and --columns, host (the event's, else this machine's: spec
# 0.50.0), type (the short type and the full), actor, domain, severity (spec 0.50.0) and source
_anfs_ev_row() {
  local space="${EV_SPATH:-$EV_SID}" types="$EV_TYPE" host="$EV_HOST"
  [[ -n "$EV_SID$EV_SPATH" ]] || space=machine
  [[ "$EV_FULLTYPE" == "$EV_TYPE" ]] || types+=" $EV_FULLTYPE"
  [[ -n "$host" ]] || { anfs_event_host; host="$REPLY"; }
  # shellcheck disable=SC2153 # table.sh's
  local IFS="$ANFS_US"
  local -a f=("${EV_TIME:0:19}Z $EV_TYPE" "$EV_SUBJECT" "$space" "$EV_ACTOR" "$host" "$types" "$EV_ACTOR"
    "$EV_DOMAIN" "$EV_SEVERITY" "$EV_SOURCE")
  REPLY="${f[*]}"
}

# The HOST column (spec 0.50.0): shown, after SPACE, when the events listed come from more than one
# host and no --columns was given; _EV_HOSTS holds the hosts seen ("" for an event with none,
# which is this machine's)
declare -gA _EV_HOSTS=()
_anfs_ev_host_column() {
  local h here n=0
  anfs_event_host; here="$REPLY"
  declare -A seen=()
  for h in "${!_EV_HOSTS[@]}"; do
    [[ "$h" != . ]] || h="$here"
    [[ -n "${seen[$h]:-}" ]] || { seen[$h]=1; n=$(( n + 1 )); }
  done
  (( n > 1 )) && [[ -z "${CLI_COLUMNS:-}" ]] || return 0
  CLI_COLUMNS="event,subject,space,host,by"
}

# One matching line as it is printed
_anfs_ev_out() {
  if $_EVF_JSON; then printf '%s\n' "$1"; return; fi
  _anfs_ev_row
  printf '%s\n' "$REPLY"
}

# Print rows (the non-follow form goes through anfs_table, aligned on a terminal; a follow's few
# rows at a time are no list to complete from: not cached)
_anfs_ev_print() {
  if $_EVF_JSON; then printf '%s' "$1"; return; fi
  printf '%s' "$1" | _ANFS_TABLE="${_EVF_FORM:-${_ANFS_TABLE:-}}" _ANFS_TABLE_NOCACHE="$_EVF_NOCACHE" anfs_table
}

# A scope directory's month files, oldest month first, into _EV_FILES (<YYYY-MM>.jsonl and the
# recorder's <YYYY-MM>.bus.jsonl), and its newest month into _EV_MONTH ("" when none)
_anfs_ev_files() {
  local f n
  _EV_FILES=() _EV_MONTH=""
  for f in "$1"/*.jsonl; do
    n="${f##*/}"
    [[ -f "$f" && "$n" =~ ^[0-9]{4}-[0-9]{2}(\.bus)?\.jsonl$ ]] || continue
    _EV_FILES+=("$f")
    [[ "${n:0:7}" < "$_EV_MONTH" ]] || _EV_MONTH="${n:0:7}"
  done
  return 0
}

# One event by its id, the line as stored, on stdout (the scopes': _anfs_ev_scopes); 1 when none
# has it: one grep over the month files
anfs_event_show() {
  local id="$1" d line
  local -a files=()
  [[ "$id" =~ ^[A-Za-z0-9._:-]+$ ]] || return 1
  _anfs_ev_scopes
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    files+=("${_EV_FILES[@]}")
  done
  (( ${#files[@]} )) || return 1
  line=$(grep -h -m1 -F "\"id\":\"$id\"" "${files[@]}" 2>/dev/null | head -n 1) || true
  [[ -n "$line" ]] && _anfs_ev_parse "$line" || return 1
  printf '%s\n' "$line"
}

# The scope directories: ANFS_EVENT_DIRS, or with ANFS_EVENT_EVERY every one under the log
ANFS_EVENT_DIRS=() ANFS_EVENT_EVERY=false
_anfs_ev_scopes() {
  local d
  _EV_SCOPES=()
  if $ANFS_EVENT_EVERY; then
    for d in "$ANFS_EVENT_HOME"/*/; do [[ -d "$d" ]] && _EV_SCOPES+=("${d%/}"); done
  else
    _EV_SCOPES=("${ANFS_EVENT_DIRS[@]}")
  fi
  return 0
}

# A sleep of a second with no process: read -t on a FIFO only we hold. A read that returns early
# (no FIFO) falls back to sleep 1, so the loop can never spin. For tests (_ANFS_TEST=1):
# _ANFS_EVENT_TICK is the tick's length (0.01 to 0.99 s), and _ANFS_EVENT_TICKS a file each tick
# writes its count to before it sleeps (N there: the follow's first N-1 rounds are done), so a test
# waits for a round instead of sleeping.
_EV_SLEEP_FD="" _EV_TICKS=0
_anfs_ev_tick() {
  local t0="${EPOCHREALTIME//[!0-9]/}" t1 d s=1 us=900000 cs
  if [[ "${_ANFS_TEST:-}" == 1 ]]; then
    if [[ "${_ANFS_EVENT_TICK:-}" =~ ^0?\.([0-9]{1,2})$ ]] && cs="${BASH_REMATCH[1]}0" && (( 10#${cs:0:2} > 0 )); then
      s="$_ANFS_EVENT_TICK" us=$(( 10#${cs:0:2} * 9000 ))
    fi
    _EV_TICKS=$(( _EV_TICKS + 1 ))
    [[ -z "${_ANFS_EVENT_TICKS:-}" ]] || printf '%d\n' "$_EV_TICKS" > "$_ANFS_EVENT_TICKS" 2>/dev/null || true
  fi
  if [[ -z "$_EV_SLEEP_FD" ]]; then
    if d=$(mktemp -d "${TMPDIR:-/tmp}/anfs-events.XXXXXX") && mkfifo "$d/tick" && exec {_EV_SLEEP_FD}<>"$d/tick"; then :
    else _EV_SLEEP_FD=none
    fi
    [[ -z "${d:-}" ]] || rm -rf -- "$d"
  fi
  [[ "$_EV_SLEEP_FD" == none ]] || read -r -t "$s" -u "$_EV_SLEEP_FD" _ 2>/dev/null || true
  t1="${EPOCHREALTIME//[!0-9]/}"
  (( 10#$t1 - 10#$t0 >= us )) || sleep "$s"
}

# --since's WHEN (30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]][Z], UTC) as the UTC time a record's
# time is compared with as a string, into REPLY; 1 when it is neither (agm interaction ls too)
anfs_event_since() {
  REPLY=""
  if [[ "$1" =~ ^([0-9]+)([smhd])$ ]]; then
    local n="${BASH_REMATCH[1]}" u="${BASH_REMATCH[2]}" m=1
    case "$u" in m) m=60 ;; h) m=3600 ;; d) m=86400 ;; esac
    TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T' $(( EPOCHSECONDS - 10#$n * m ))
  elif [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}(T[0-9]{2}:[0-9]{2}(:[0-9]{2})?)?Z?$ ]]; then
    REPLY="${1%Z}"
  else
    return 1
  fi
}

# --severity LEVEL+ (at or above) as the list flag's comma list of levels: warn+ is warn,error
# (each time the flag is given)
_anfs_ev_severity_filter() {
  local v out="" line
  [[ -n "${CLI_FILTER[severity]:-}" ]] || return 0
  while IFS= read -r line; do
    v="$line"
    if [[ "$v" == *+ ]]; then
      anfs_event_at_or_above "${v%+}" ||
        cli_usage_err "--severity takes debug, info, warn or error, or one with + (warn+: warn and above)"
      v="$REPLY"
    fi
    out+="${out:+$'\n'}$v"
  done <<< "${CLI_FILTER[severity]}"
  CLI_FILTER[severity]="$out"
}

# The cursor of `<tool> event ls` (its next_cursor) for a page that ends at event line <line>:
# --after it lists the events after it, by id; into REPLY. 1 when the line is no event of ours
anfs_event_ls_cursor() {
  _anfs_ev_parse "$1" || return 1
  local CLI_COMMAND="event list" CLI_SORT="" _ANFS_LIST_ORDER=id
  anfs_list_cursor "$EV_ID" "${EV_TIME:0:19}Z $EV_TYPE"
}

# `events ls`, over the scopes the caller set (ANFS_EVENT_DIRS, or ANFS_EVENT_EVERY=true)
anfs_event_ls() {
  local follow=${CLI_OPT[follow]:-false} once=${CLI_OPT[once]:-false} since="${CLI_OPT[since]:-}"
  local d f files name line out="" nfiles=0 now
  local -a lines=() matched=()
  _EV_HOSTS=()
  local page=false next="" after="" total=0 skip=0
  _EVF_AFTER="" _EVF_SINCE="" _EVF_JSON=false _EVF_FORM="" _EVF_NOCACHE=""
  anfs_json_on && _EVF_JSON=true
  $follow && _EVF_FORM=tsv
  ! $follow && [[ -z "${CLI_OPT[cursor]:-}" ]] || _EVF_NOCACHE=1
  ! $once || $follow || cli_usage_err "--once goes with -f"
  # A page is by id (the standard cursor, table.sh's PAGES: its order id, its values the last
  # row's id and EVENT): event ls pages itself, the lines merged by id; with --sort (and no
  # --json, the lines as stored) anfs_table does. -f takes --after (from there, then follows) but
  # no --limit; --cursor FILE resumes from its own positions, and takes neither
  _ANFS_LIST_ORDER=id
  if anfs_list_paging; then
    [[ -z "${CLI_OPT[cursor]:-}" ]] || cli_usage_err "--cursor FILE takes no --limit, --after or --offset: it resumes from the positions it holds"
    ! $follow || [[ -z "${CLI_LIMIT:-}${CLI_OFFSET:-}" ]] || cli_usage_err "-f takes no --limit or --offset: a follow is no page (--after resumes it from a page's next_cursor)"
    [[ -n "${CLI_SORT:-}" ]] && ! $_EVF_JSON || page=true
  fi
  if $page && [[ -n "${CLI_AFTER:-}" ]]; then
    anfs_list_cursor_read
    [[ ${#ANFS_CURSOR[@]} -eq 2 && "${ANFS_CURSOR[0]}" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] ||
      cli_usage_err "--after: not a cursor of this list in this order (a page's next_cursor, given with the same --sort)"
    # a page counts every event the filters match (its total): the cursor is applied after them;
    # a follow reads from it
    if $follow; then _EVF_AFTER="${ANFS_CURSOR[0]}"; else after="${ANFS_CURSOR[0]}"; fi
  fi
  if [[ -n "$since" ]]; then
    anfs_event_since "$since" || cli_usage_err "--since takes 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]]"
    _EVF_SINCE="$REPLY"
  fi
  _anfs_ev_severity_filter
  [[ -z "${CLI_OPT[cursor]:-}" ]] || { _anfs_ev_ls_cursor "${CLI_OPT[cursor]}"; return; }

  # The backlog: every month file (from --since's month), both of a month (the spool's and the
  # recorder's .bus.jsonl), oldest first. With -f, each scope's newest month's files are read
  # through descriptors kept open, so following carries on where this ends.
  declare -gA _EV_CUR=() _EV_FD=() _EV_PEND=()
  _anfs_ev_scopes
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    (( ${#_EV_FILES[@]} )) || continue
    ! $follow || _EV_CUR[$d]="$_EV_MONTH"
    for f in "${_EV_FILES[@]}"; do
      name="${f##*/}"
      [[ -z "$_EVF_SINCE" || ! "${name:0:7}" < "${_EVF_SINCE:0:7}" ]] || continue
      if $follow && [[ "${name:0:7}" == "$_EV_MONTH" ]]; then
        exec {_EV_FD[$f]}<"$f"
        _EV_PEND[$f]=""
        mapfile -t -u "${_EV_FD[$f]}" lines
      else
        mapfile -t lines < "$f"
      fi
      nfiles=$(( nfiles + 1 ))
      for line in "${lines[@]}"; do
        _anfs_ev_match "$line" || continue
        matched+=("$EV_ID$ANFS_US$line")
        _EV_HOSTS[${EV_HOST:-.}]=1
      done
    done
  done
  # By id (a UUIDv7: by time), through the parser, not the line's layout; a page always (its
  # cursor is an id)
  if { (( nfiles > 1 )) || $page; } && (( ${#matched[@]} > 1 )); then
    mapfile -t matched < <(printf '%s\n' "${matched[@]}" | LC_ALL=C sort -t"$ANFS_US" -k1,1)
  fi
  if $page; then
    total=${#matched[@]}
    skip="${CLI_OFFSET:-0}"
    if [[ -n "$after" ]]; then
      skip=$(printf '%s\n' "${matched[@]}" | LC_ALL=C awk -v FS="$ANFS_US" -v A="$after" '$1 > A { print NR - 1; f = 1; exit } END { if (!f) print NR }')
    fi
    matched=("${matched[@]:skip}")
  fi
  matched=("${matched[@]#*"$ANFS_US"}")
  if $page; then
    if [[ -n "${CLI_LIMIT:-}" ]] && (( ${#matched[@]} > CLI_LIMIT )); then
      matched=("${matched[@]:0:CLI_LIMIT}")
      _anfs_ev_parse "${matched[-1]}"
      anfs_list_cursor "$EV_ID" "${EV_TIME:0:19}Z $EV_TYPE"
      next="$REPLY"
    fi
    anfs_list_paged "$next" "$total"
  fi
  _anfs_ev_host_column
  if $once && (( ${#matched[@]} )); then
    _anfs_ev_parse "${matched[0]}"
    _anfs_ev_print "$(_anfs_ev_out "${matched[0]}")"$'\n'
    return 0
  fi
  for line in "${matched[@]}"; do
    _anfs_ev_parse "$line"
    out+="$(_anfs_ev_out "$line")"$'\n'
  done
  if $page && $_EVF_JSON && ! $follow; then
    # the page's object: the lines as stored, its rows
    local IFS=,
    anfs_list_page_json "[${matched[*]}]"
    return 0
  fi
  [[ -z "$out" ]] || _anfs_ev_print "$out"
  $follow || return 0

  anfs_event_follow _anfs_ev_ls_line
}

# `event ls --cursor FILE`: from FILE's positions, in log order (file by file, not merged by
# id), the filters as usual; the positions reached saved into FILE after the backlog, and with -f
# after each printed line (--once: just past the line it printed). Printing comes first, so a
# reader killed in between prints a line again rather than missing one. 1 when FILE cannot be
# written (a warning)
_anfs_ev_ls_cursor() {
  local cur="$1" rc=0
  [[ "$cur" != */ && ! -d "$cur" ]] || cli_usage_err "--cursor takes a file"
  if ! declare -F anfs_write_atomic >/dev/null; then
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/files.sh"
  fi
  _EVF_CUR_FILE="$cur" _EVF_OUT="" _EVF_SAVE=false
  anfs_event_from "$cur" _anfs_ev_cur_line && rc=10
  [[ -z "$_EVF_OUT" ]] || _anfs_ev_print "$_EVF_OUT"
  _EVF_OUT=""
  _anfs_ev_cur_save || return 1
  (( rc != 10 )) || return 0
  ${CLI_OPT[follow]:-false} || return 0
  _EVF_SAVE=true
  anfs_event_follow _anfs_ev_cur_line || true
  _anfs_ev_cur_save
}

_anfs_ev_cur_save() {
  anfs_event_cursor_save "$_EVF_CUR_FILE" && return 0
  _anfs_ev_warn "cannot save the cursor $(anfs_display "$_EVF_CUR_FILE"): the next read repeats these"
  return 1
}

# A line read from a cursor: printed when it matches (kept for the table without -f); while
# following, the cursor saved after it. 0 (stop) with --once
_anfs_ev_cur_line() {
  _anfs_ev_match "$1" || return 1
  _EV_LAST="$EV_ID"
  if ${CLI_OPT[follow]:-false}; then
    _anfs_ev_print "$(_anfs_ev_out "$1")"$'\n'
  else
    _EVF_OUT+="$(_anfs_ev_out "$1")"$'\n'
  fi
  ! $_EVF_SAVE || _anfs_ev_cur_save || true
  ${CLI_OPT[once]:-false}
}

# --- event validate ----------------------------------------------------------------------------

# `anfs event validate` (the validate group's events, lib/anfs/validate.sh's rows): the month files
# of the scopes the caller set (ANFS_EVENT_DIRS, or ANFS_EVENT_EVERY), and the FILEs given (- is
# stdin), through `anfsd validate` (the one validator, anfs-io's runtime: bash has none of its own).
# Its FILE:LINE RULE message lines become rows: the file, anfsd's rule, fail (noncanonical: warn,
# valid but not the spool's form), the message, file= and line=; a file with none, an ok row; no
# file at all, a skip. No anfsd: a fail row naming the package that ships it. Needs validate.sh.
anfs_event_validate() {
  local d bin f out rc=0 l
  local -a files=()
  local -A said=()
  _anfs_ev_scopes
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    files+=("${_EV_FILES[@]}")
  done
  files+=("$@")
  if (( ${#files[@]} == 0 )); then
    anfs_finding events events skip "no event files"
    return 0
  fi
  # anfsd is anfs/anfsd's (after anfs/nats, whose bus.sh says where it is): an optional path, the
  # base has neither. The fix names the package that ships the validator, not a stack: core names
  # nothing of another source (the person, 2026-12-15)
  local buslib; buslib="$(anfs_lib_dir anfs.d/nats)/bus.sh"
  if ! declare -F anfs_bus_anfsd_bin >/dev/null && [[ -f "$buslib" ]]; then
    # shellcheck source=/dev/null
    source "$buslib"
  fi
  bin=""
  if declare -F anfs_bus_anfsd_bin >/dev/null; then
    declare -p ANFS_BUS_SVC_ANFSD >/dev/null 2>&1 || anfs_bus_paths
    ! anfs_bus_anfsd_bin || bin="$REPLY"
  fi
  if [[ -z "$bin" ]]; then
    anfs_finding events events.validator fail "no anfsd${ANFS_ANFSD_BIN:+ at ANFS_ANFSD_BIN=$ANFS_ANFSD_BIN}: anfsd validate is the validator, anfs/anfsd ships it" \
      fix="ppm install anfs/anfsd"
    return 0
  fi
  out=$("$bin" validate "${files[@]}" 2>&1) || rc=$?
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    if [[ "$l" =~ ^(.+):([0-9]+)\ ([a-z][a-z0-9._-]*)\ (.*)$ ]]; then
      f="${BASH_REMATCH[1]}" said[$f]=1
      _anfs_ev_finding "$f" "${BASH_REMATCH[3]}" "$([[ "${BASH_REMATCH[3]}" == noncanonical ]] && echo warn || echo fail)" \
        "${BASH_REMATCH[4]}" line="${BASH_REMATCH[2]}"
    elif [[ "$l" =~ ^(.+):\ cannot\ read:\ (.*)$ ]]; then
      f="${BASH_REMATCH[1]}" said[$f]=1
      _anfs_ev_finding "$f" events.read fail "cannot read: ${BASH_REMATCH[2]}"
    elif [[ "$l" =~ ^[0-9]+\ events, ]]; then
      continue
    elif (( rc != 0 && rc != 1 )); then
      anfs_finding events events.validator fail "anfsd validate (exit $rc): $l"
    fi
  done <<< "$out"
  (( rc == 0 || rc == 1 )) || [[ -n "$out" ]] || anfs_finding events events.validator fail "anfsd validate failed (exit $rc), saying nothing"
  (( rc == 0 || rc == 1 )) || return 0
  for f in "${files[@]}"; do
    [[ -n "${said[$f]:-}" ]] || _anfs_ev_finding "$f" events ok "every line valid against the event spec"
  done
}

# A row of a file anfsd validated: its thing the file as said (stdin for -), file= the path
_anfs_ev_finding() {
  local f="$1"
  shift
  if [[ "$f" == - ]]; then anfs_finding stdin "$@"
  else anfs_finding "$(anfs_display "$f")" "$1" "$2" "$3" file="$f" "${@:4}"
  fi
}

# A followed line, for event ls: printed when it matches; 0 (stop) with --once
_anfs_ev_ls_line() {
  _anfs_ev_match "$1" || return 1
  _anfs_ev_print "$(_anfs_ev_out "$1")"$'\n'
  ${CLI_OPT[once]:-false}
}

# Position on each scope's newest month's files at their ends, so anfs_event_follow reads only what is
# appended from now (a caller that reads its state after this misses nothing between)
anfs_event_follow_init() {
  local d f
  local -a files got
  declare -gA _EV_CUR=() _EV_FD=() _EV_PEND=()
  _anfs_ev_scopes
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    [[ -n "$_EV_MONTH" ]] || continue
    _EV_CUR[$d]="$_EV_MONTH"
    for f in "$d/$_EV_MONTH.jsonl" "$d/$_EV_MONTH.bus.jsonl"; do
      [[ -f "$f" ]] || continue
      exec {_EV_FD[$f]}<"$f"
      _EV_PEND[$f]=""
      mapfile -u "${_EV_FD[$f]}" got
      (( ${#got[@]} )) && [[ "${got[-1]}" != *$'\n' ]] && _EV_PEND[$f]="${got[-1]}"
    done
  done
  return 0
}

# Follow the scopes (ANFS_EVENT_DIRS, or every one with ANFS_EVENT_EVERY=true) from where
# anfs_event_ls's backlog, anfs_event_follow_init or anfs_event_from left each: a tick a second,
# the lines each scope's newest month's files (its .jsonl and .bus.jsonl) gained handed to <fn>
# one by one; a new month's file, a new scope or a file that did not exist is read from its start.
# 0 when <fn> returns 0 for a line (stop), 1 when the deadline (epoch seconds) passes, 2 when
# <tick fn> (run after each tick's reading) returns non-zero. The tick sleeps (_anfs_ev_tick): no
# loop spins.
# Usage: anfs_event_follow <fn> [deadline] [tick fn]
anfs_event_follow() {
  local fn="$1" deadline="${2:-}" tickfn="${3:-}" d f
  while :; do
    [[ -z "$deadline" ]] || (( EPOCHSECONDS < deadline )) || return 1
    _anfs_ev_tick
    _anfs_ev_scopes
    for d in "${_EV_SCOPES[@]}"; do
      _anfs_ev_files "$d"
      [[ -n "$_EV_MONTH" ]] || continue
      if [[ "${_EV_CUR[$d]:-}" != "$_EV_MONTH" ]]; then
        # a newer month: what the old month's files gained first, then they are closed
        if [[ -n "${_EV_CUR[$d]:-}" ]]; then
          for f in "$d/${_EV_CUR[$d]}.jsonl" "$d/${_EV_CUR[$d]}.bus.jsonl"; do
            [[ -n "${_EV_FD[$f]:-}" ]] || continue
            _anfs_ev_drain "$f" "$fn" && return 0
            exec {_EV_FD[$f]}<&-
            unset '_EV_FD[$f]' '_EV_PEND[$f]' '_EV_POS[$f]'
          done
        fi
        _EV_CUR[$d]="$_EV_MONTH"
      fi
      for f in "$d/$_EV_MONTH.jsonl" "$d/$_EV_MONTH.bus.jsonl"; do
        [[ -f "$f" ]] || continue
        if [[ -z "${_EV_FD[$f]:-}" ]]; then
          exec {_EV_FD[$f]}<"$f"
          _EV_PEND[$f]=""
          ! $_EV_TRACK || _EV_POS[$f]=0
        fi
        _anfs_ev_drain "$f" "$fn" && return 0
      done
    done
    [[ -z "$tickfn" ]] || "$tickfn" || return 2
  done
}

# Hand what a followed file gained to <fn>, line by line; 0 when <fn> said stop. With _EV_TRACK,
# _EV_POS[file] is the offset past each line before <fn> gets it (a partial last line waits in
# _EV_PEND and is not counted until it is complete)
_EV_TRACK=false
declare -gA _EV_POS=()
_anfs_ev_drain() {
  local f="$1" fn="$2" el line
  local -a got=()
  mapfile -u "${_EV_FD[$f]}" got
  for el in "${got[@]}"; do
    if [[ "$el" != *$'\n' ]]; then _EV_PEND[$f]+="$el"; continue; fi
    line="${_EV_PEND[$f]:-}${el%$'\n'}"
    _EV_PEND[$f]=""
    if $_EV_TRACK; then _anfs_ev_blen "$line"; _EV_POS[$f]=$(( ${_EV_POS[$f]:-0} + REPLY + 1 )); fi
    "$fn" "$line" && return 0
  done
  return 1
}

# The length of <text> in bytes, into REPLY
_anfs_ev_blen() { local LC_ALL=C; REPLY=${#1}; }

# --- cursors (see the header) -------------------------------------------------------------------

# What byte offsets leave unread in the log's month files (never a recorder's .bus.jsonl: it is
# not shipped), per scope: <scope> TAB <lines> TAB <bytes>, a line per scope with any, sorted. The
# offsets on stdin, <scope>/<file> TAB <offset> a line (a shipper's cursor map: anfsd's
# cursors.json, anfs bus status's shipper row); a file with none is unread from its start.
# Usage: anfs_event_backlog < offsets
anfs_event_backlog() {
  local key off f scope size n
  local -A cursor=() lines=() bytes=()
  while IFS=$'\t' read -r key off; do
    [[ -n "$key" && "$off" =~ ^[0-9]+$ ]] && cursor[$key]="$off"
  done
  for f in "$ANFS_EVENT_HOME"/*/*.jsonl; do
    [[ -f "$f" && "$f" != *.bus.jsonl ]] || continue
    key="${f#"$ANFS_EVENT_HOME"/}" scope="${key%%/*}"
    size=$(wc -c < "$f") size="${size//[!0-9]/}"
    off="${cursor[$key]:-0}"
    (( size > off )) || continue
    n=$(tail -c +"$(( off + 1 ))" "$f" | wc -l) n="${n//[!0-9]/}"
    lines[$scope]=$(( ${lines[$scope]:-0} + n ))
    bytes[$scope]=$(( ${bytes[$scope]:-0} + size - off ))
  done
  for scope in "${!lines[@]}"; do printf '%s\t%s\t%s\n' "$scope" "${lines[$scope]}" "${bytes[$scope]}"; done | LC_ALL=C sort
}

# Read a cursor file: _EV_CMAP[<scope>/<file>]=offset, _EV_CAT (its "at"), _EV_CLAST, _EV_CCLAIM.
# 0 read; 1 no file; 2 a file that does not parse (warned about)
anfs_event_cursor_read() {
  local f="$1" line rest re='"([a-z0-9]{10}|machine)/([0-9]{4}-[0-9]{2}(\.bus)?\.jsonl)":([0-9]+)'
  declare -gA _EV_CMAP=()
  _EV_CAT="" _EV_CLAST="" _EV_CCLAIM=""
  [[ -e "$f" ]] || return 1
  { IFS= read -r line < "$f"; } 2>/dev/null || [[ -n "${line:-}" ]] || line=""
  if [[ "$line" != '{"v":1,'*'}' || "$line" != *'"files":{'* ]]; then
    _anfs_ev_warn "$(anfs_display "$f") is not a cursor"
    return 2
  fi
  rest="${line#*\"files\":\{}"
  rest="${rest%%\}*}"
  while [[ "$rest" =~ $re ]]; do
    _EV_CMAP["${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"]=$(( 10#${BASH_REMATCH[4]} ))
    rest="${rest#*"${BASH_REMATCH[0]}"}"
  done
  [[ ! "$line" =~ \"at\":\"([0-9T:Z-]+)\" ]] || _EV_CAT="${BASH_REMATCH[1]}"
  [[ ! "$line" =~ \"last\":\"([0-9a-f-]+)\" ]] || _EV_CLAST="${BASH_REMATCH[1]}"
  [[ ! "$line" =~ \"claim\":\"([0-9a-f-]+)\" ]] || _EV_CCLAIM="${BASH_REMATCH[1]}"
  return 0
}

# The offset past the last complete line of <file>, into REPLY (reads it once, no fork)
_anfs_ev_end() {
  local fd s
  local -a got=()
  REPLY=0
  exec {fd}<"$1" || return 1
  mapfile -u "$fd" got
  exec {fd}<&-
  (( ${#got[@]} )) || return 0
  [[ "${got[-1]}" == *$'\n' ]] || unset 'got[-1]'
  local IFS=
  s="${got[*]}"
  _anfs_ev_blen "$s"
}

# A cursor at the ends of each scope's newest month's files (ANFS_EVENT_DIRS, or every scope),
# written to <file>; nothing read. 1 when it cannot be written
anfs_event_cursor_init() {
  local d f
  declare -gA _EV_POS=()
  _EV_LAST=""
  _anfs_ev_scopes
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    [[ -n "$_EV_MONTH" ]] || continue
    for f in "$d/$_EV_MONTH.jsonl" "$d/$_EV_MONTH.bus.jsonl"; do
      [[ -f "$f" ]] || continue
      _anfs_ev_end "$f" && _EV_POS[$f]="$REPLY"
    done
  done
  declare -gA _EV_CKEEP=()
  anfs_event_cursor_save "$1"
}

# Save the positions reached (_EV_POS, and _EV_CKEEP: the entries of scopes this reader does not
# read), _EV_LAST and now into the cursor <file>, atomically (0600); with <claim>, as a pending
# cursor of that claim. 1 when it cannot be written
anfs_event_cursor_save() {
  local f="$1" claim="${2:-}" k files="" t
  for k in "${!_EV_POS[@]}"; do files+="${files:+,}\"${k#"$ANFS_EVENT_HOME"/}\":${_EV_POS[$k]}"; done
  for k in "${!_EV_CKEEP[@]}"; do files+="${files:+,}\"$k\":${_EV_CKEEP[$k]}"; done
  TZ=UTC printf -v t '%(%Y-%m-%dT%H:%M:%SZ)T' -1
  anfs_write_atomic "$f" "{\"v\":1${claim:+,\"claim\":\"$claim\"},\"files\":{$files},\"last\":\"${_EV_LAST:-}\",\"at\":\"$t\"}"$'\n' 600
}

# Read the scopes (ANFS_EVENT_DIRS, or every one) from the positions in the cursor <file> (from
# the ends of the current files when there is none; from the starts of the newest month's when it
# does not parse: a duplicate, never a gap), handing each complete line to <fn> in log order, file
# by file, oldest month first, and leave each scope's newest month's files open for
# anfs_event_follow. _EV_POS holds the positions reached. 0 when <fn> said stop, else 1.
# Usage: anfs_event_from <cursor file> <fn>
anfs_event_from() {
  local cur="$1" fn="$2" d f name key off month base scope fd skip rc=0 k
  declare -gA _EV_CUR=() _EV_FD=() _EV_PEND=() _EV_POS=() _EV_CKEEP=()
  _EV_TRACK=true _EV_LAST=""
  anfs_event_cursor_read "$cur" || rc=$?
  _EV_LAST="$_EV_CLAST"
  _anfs_ev_scopes
  if (( rc == 1 )); then
    anfs_event_cursor_init "$cur" || _anfs_ev_warn "cannot write $(anfs_display "$cur")"
    for d in "${_EV_SCOPES[@]}"; do
      _anfs_ev_files "$d"
      [[ -n "$_EV_MONTH" ]] || continue
      _EV_CUR[$d]="$_EV_MONTH"
      for f in "$d/$_EV_MONTH.jsonl" "$d/$_EV_MONTH.bus.jsonl"; do
        [[ -n "${_EV_POS[$f]:-}" ]] || continue
        _anfs_ev_open_at "$f" "${_EV_POS[$f]}"
      done
    done
    return 1
  fi
  # the entries of scopes not read here are kept as they are
  local -A ours=()
  for d in "${_EV_SCOPES[@]}"; do ours[${d##*/}]=1; done
  for k in "${!_EV_CMAP[@]}"; do [[ -n "${ours[${k%%/*}]:-}" ]] || _EV_CKEEP[$k]="${_EV_CMAP[$k]}"; done
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    [[ -n "$_EV_MONTH" ]] || continue
    scope="${d##*/}" base=""
    if (( rc == 0 )); then
      for k in "${!_EV_CMAP[@]}"; do
        [[ "$k" == "$scope/"* ]] || continue
        k="${k#*/}"
        [[ "${k:0:7}" < "$base" ]] || base="${k:0:7}"
      done
      [[ -n "$base" ]] || base="${_EV_CAT:0:7}"
    else
      base="$_EV_MONTH"
    fi
    _EV_CUR[$d]="$_EV_MONTH"
    for f in "${_EV_FILES[@]}"; do
      name="${f##*/}" key="$scope/${f##*/}" month="${name:0:7}"
      if [[ -n "${_EV_CMAP[$key]:-}" ]]; then off="${_EV_CMAP[$key]}"
      elif [[ "$month" < "$base" ]]; then continue
      else off=0
      fi
      _anfs_ev_open_at "$f" "$off"
      _anfs_ev_drain "$f" "$fn" && return 0
      if [[ "$month" != "$_EV_MONTH" ]]; then
        # an older month's file, read to its end: done
        exec {_EV_FD[$f]}<&-
        unset '_EV_FD[$f]' '_EV_PEND[$f]' '_EV_POS[$f]'
      fi
    done
  done
  return 1
}

# Open <file> on _EV_FD[file] at byte <offset> (bash has no seek: read -N up to 64 KiB, past that
# dd on the same descriptor, whose offset it moves, a block of 1 MiB at most a read, so a month's
# megabytes are skipped in a fork, not read into the shell); _EV_POS[file] the offset. An offset
# past its end: warned about once, and the file is read from 0
_ANFS_EV_SKIP_READ=65536
_anfs_ev_open_at() {
  local f="$1" off="$2" skip
  exec {_EV_FD[$f]}<"$f"
  _EV_PEND[$f]="" _EV_POS[$f]=0
  (( off > 0 )) || return 0
  if (( off <= _ANFS_EV_SKIP_READ )); then
    LC_ALL=C IFS= read -r -N "$off" -u "${_EV_FD[$f]}" skip || true
    _anfs_ev_blen "$skip"
  else
    _anfs_ev_skip "${_EV_FD[$f]}" "$off"
  fi
  if (( REPLY < off )); then
    _anfs_ev_warn "$(anfs_display "$f") is shorter ($REPLY bytes) than its cursor ($off): read again from its start"
    exec {_EV_FD[$f]}<&-
    exec {_EV_FD[$f]}<"$f"
    return 0
  fi
  _EV_POS[$f]="$off"
}

# Skip <bytes> of descriptor <fd> with dd (it moves the offset the shell's descriptor shares): the
# bytes skipped into REPLY, fewer at the file's end. dd says them last on stderr, first word (BSD's
# "N bytes transferred", GNU's "N bytes (...) copied")
_anfs_ev_skip() {
  local fd="$1" left="$2" n bs out
  REPLY=0
  while (( left > 0 )); do
    bs=$(( left > 1048576 ? 1048576 : left ))
    n=$(( left / bs ))
    out=$(LC_ALL=C dd bs="$bs" count="$n" of=/dev/null <&"$fd" 2>&1) || return 0
    out="${out##*$'\n'}" out="${out%% *}"
    [[ "$out" =~ ^[0-9]+$ ]] || return 0
    REPLY=$(( REPLY + out )) left=$(( left - out ))
    (( out == n * bs )) || return 0
  done
}

# 0 when the scopes (ANFS_EVENT_DIRS, or every one) hold nothing past the cursor <file> (a path, or
# /dev/stdin with the cursor's line on it) that anfs_event_from would read: every month file it
# names at its offset, and no file it would read from its start (a newer month, a new scope's) with
# anything in it. One stat, nothing read: a reader's check that its copy is current. 1 when there
# is more, or the cursor is missing or does not parse. A partial last line (a writer mid-line)
# counts as more
anfs_event_cursor_current() {
  local cur="$1" d f k scope base name out size
  local -a files=()
  local -A off=()
  anfs_event_cursor_read "$cur" || return 1
  _anfs_ev_scopes
  for d in "${_EV_SCOPES[@]}"; do
    _anfs_ev_files "$d"
    [[ -n "$_EV_MONTH" ]] || continue
    scope="${d##*/}" base=""
    for k in "${!_EV_CMAP[@]}"; do
      [[ "$k" == "$scope/"* ]] || continue
      k="${k#*/}"
      [[ "${k:0:7}" < "$base" ]] || base="${k:0:7}"
    done
    [[ -n "$base" ]] || base="${_EV_CAT:0:7}"
    for f in "${_EV_FILES[@]}"; do
      name="${f##*/}" k="$scope/$name"
      if [[ -n "${_EV_CMAP[$k]:-}" ]]; then off[$f]="${_EV_CMAP[$k]}"
      elif [[ "${name:0:7}" < "$base" ]]; then continue
      else off[$f]=0
      fi
      files+=("$f")
    done
  done
  (( ${#files[@]} )) || return 0
  if [[ -z "${_ANFS_EV_STAT:-}" ]]; then
    if stat -c %s / >/dev/null 2>&1; then _ANFS_EV_STAT=gnu; else _ANFS_EV_STAT=bsd; fi
  fi
  if [[ "$_ANFS_EV_STAT" == gnu ]]; then out=$(stat -c '%s %n' -- "${files[@]}" 2>/dev/null) || return 1
  else out=$(stat -f '%z %N' -- "${files[@]}" 2>/dev/null) || return 1
  fi
  while IFS=' ' read -r size f; do
    [[ -n "$f" ]] || continue
    (( size == ${off[$f]:-0} )) || return 1
  done <<< "$out"
  return 0
}

# anfs_event_from, then following (anfs_event_follow): the same returns, and 2 from <tick fn>
# Usage: anfs_event_follow_from <cursor file> <fn> [deadline] [tick fn]
anfs_event_follow_from() {
  anfs_event_from "$1" "$2" && return 0
  anfs_event_follow "$2" "${3:-}" "${4:-}"
}
