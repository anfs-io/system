#!/usr/bin/env bash
# anfs: `anfs notify`, an OS notification to the person at this machine: the toolkit's one notifier
# (anfs-hgiui decision 4). Whoever wants the person told runs it: a tool, a script, and anfsd's
# notify sink, which reads the bus and runs it for what a space's `rules:` turns on
# (`- {on: <event type>, notify: person}`); core turns nothing on (decision 8).
#
#   anfs notify [--group G] [--from WHO] [-n] <title> <message>
#
# HOW, the first that is there: ANFS_NOTIFY_CMD (sh -c, the text in ANFS_NOTIFY_TITLE and
# ANFS_NOTIFY_MESSAGE, never on its command line: ntfy, a phone, a log); on macOS
# terminal-notifier when it is on PATH (osascript exits 0 even when macOS hides its notification),
# else osascript (the text as the script's arguments, never its source); on Linux notify-send,
# with the user's session bus. --group is terminal-notifier's (a newer one replaces the older);
# the others ignore it.
#
# WHAT IT SAYS, one line (anfs_item; --json {"item":<title>,"status":..,"detail":..}):
#   sent     <via>                         exit 0
#   dropped  ANFS_NOTIFY=off               exit 0 (the host's switch, not an error)
#   failed   no notifier (...)             exit 69
#   failed   <via>: <its error>            exit 1
# -n says which it would be (`would send` <via>), sending nothing. Every notification sent and
# every one dropped or failed is a line of anfs's log, with the reason (`anfs log anfs`):
#   2026-12-20T10:00:00+0800 anfs[4242] notify: sent via terminal-notifier (from anfsd): <title>: <message>
#   2026-12-20T10:00:00+0800 anfs[4242] notify: dropped (ANFS_NOTIFY=off; from anfsd): <title>
#
# Functions only, the bash floor. Needs paths.sh (the settings), log.sh and cli.sh, which anfs
# sources.

_ANFS_NF_MAX=1024

anfs_notify_cli() {
  cli_cmd notify "Notify the person at this machine: one OS notification

Notify the person at this machine: an OS notification, through
ANFS_NOTIFY_CMD when it is set, else terminal-notifier or osascript
(macOS) or notify-send (Linux). ANFS_NOTIFY=off drops it. One line
says what happened (sent, dropped, failed) and the log keeps it with
the reason. Which of the bus's events reach you is each space's
rules: (on: <type>, notify: person); anfs bus test-notify tries that
path through the running anfsd" \
    --opt "--group GROUP: A group a newer notification replaces (terminal-notifier's)" \
    --opt "--from WHO: Who asks, for the log (anfsd, a tool's name)" \
    --opt "-n --dry-run: Say how it would be sent, and send nothing" \
    --arg "title" --arg "message" \
    --example "anfs notify 'Build done' 'core: 412 tests passed'" \
    --example "anfs notify -n test test  # which notifier this machine has"
}

# Text for a notification: control characters as spaces, at most _ANFS_NF_MAX characters,
# into REPLY
_anfs_nf_text() {
  local s="${1//[[:cntrl:]]/ }"
  (( ${#s} <= _ANFS_NF_MAX )) || s="${s:0:_ANFS_NF_MAX-1}…"
  REPLY="$s"
}

# The notifier this machine has, into NF_VIA (ANFS_NOTIFY_CMD, terminal-notifier, osascript,
# notify-send) and NF_BIN; 1 with the reason in NF_WHY when there is none
_anfs_nf_via() {
  NF_VIA="" NF_BIN="" NF_WHY=""
  if [[ -n "${ANFS_NOTIFY_CMD:-}" ]]; then NF_VIA=ANFS_NOTIFY_CMD; return 0; fi
  case "${ANFS_NOTIFY_OS:-$OSTYPE}" in
    darwin*|macos)
      if NF_BIN=$(command -v terminal-notifier 2>/dev/null); then NF_VIA=terminal-notifier; return 0; fi
      if NF_BIN=$(command -v osascript 2>/dev/null); then NF_VIA=osascript; return 0; fi
      NF_WHY="no notifier (no terminal-notifier or osascript; or set ANFS_NOTIFY_CMD)" ;;
    linux*)
      if ! NF_BIN=$(command -v notify-send 2>/dev/null); then
        NF_WHY="no notifier (no notify-send: libnotify; or set ANFS_NOTIFY_CMD)"
      elif [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" && ! -S "${XDG_RUNTIME_DIR:-/nonexistent}/bus" && ! -e "${XDG_RUNTIME_DIR:-/nonexistent}/bus" ]]; then
        NF_WHY="no notifier (notify-send has no session bus: DBUS_SESSION_BUS_ADDRESS; or set ANFS_NOTIFY_CMD)"
      else
        NF_VIA=notify-send; return 0
      fi ;;
    *) NF_WHY="no notifier on ${ANFS_NOTIFY_OS:-$OSTYPE} (set ANFS_NOTIFY_CMD)" ;;
  esac
  NF_BIN=""
  return 1
}

# Send <title> <message> [group] through NF_VIA; 0 sent, else 1 with the reason in NF_WHY
_anfs_nf_send() {
  local title="$1" msg="$2" group="${3:-}" err rc=0
  local -a g=()
  case "$NF_VIA" in
    ANFS_NOTIFY_CMD)
      err=$(ANFS_NOTIFY_TITLE="$title" ANFS_NOTIFY_MESSAGE="$msg" sh -c "$ANFS_NOTIFY_CMD" </dev/null 2>&1 >/dev/null) || rc=$? ;;
    terminal-notifier)
      [[ -z "$group" ]] || g=(-group "$group")
      # -message - would read stdin: the text never starts the argument with a dash alone
      err=$("$NF_BIN" -title "$title" -message "${msg:- }" ${g[@]+"${g[@]}"} </dev/null 2>&1 >/dev/null) || rc=$? ;;
    osascript)
      err=$("$NF_BIN" -e 'on run argv' -e 'display notification (item 2 of argv) with title (item 1 of argv)' -e 'end run' \
        "$title" "$msg" </dev/null 2>&1 >/dev/null) || rc=$? ;;
    notify-send)
      err=$("$NF_BIN" --app-name=anfs -- "$title" "$msg" </dev/null 2>&1 >/dev/null) || rc=$? ;;
  esac
  (( rc != 0 )) || return 0
  err="${err//$'\n'/ }"
  NF_WHY="$NF_VIA: ${err:0:300}"
  [[ -n "$err" ]] || NF_WHY="$NF_VIA: exit $rc"
  return 1
}

cmd_notify() {
  local title="${1:-}" msg="${2:-}" group="${CLI_OPT[group]:-}" from="${CLI_OPT[from]:-}" dry=${CLI_OPT[dry-run]:-false}
  [[ $# -eq 2 ]] || cli_usage_err "notify takes a title and a message"
  _anfs_nf_text "$title"; title="$REPLY"
  _anfs_nf_text "$msg"; msg="$REPLY"
  [[ -n "${title// /}" ]] || cli_usage_err "the title is empty"
  [[ -z "$group" || "$group" =~ ^[A-Za-z0-9._-]{1,100}$ ]] || cli_usage_err "--group is a-z, 0-9, ., _ and -: $group"
  local by="${from:+; from $from}"
  case "${ANFS_NOTIFY:-on}" in
    on) ;;
    off)
      $dry || _anfs_log notify "dropped (ANFS_NOTIFY=off$by): $title"
      anfs_item "$title" dropped "ANFS_NOTIFY=off"
      return 0 ;;
    *) cli_usage_err "ANFS_NOTIFY is on or off: $ANFS_NOTIFY" ;;
  esac
  if ! _anfs_nf_via; then
    $dry || _anfs_log notify "failed ($NF_WHY$by): $title"
    anfs_item "$title" failed "$NF_WHY"
    return 69
  fi
  if $dry; then anfs_item "$title" "would send" "$NF_VIA"; return 0; fi
  if ! _anfs_nf_send "$title" "$msg" "$group"; then
    _anfs_log notify "failed ($NF_WHY$by): $title"
    anfs_item "$title" failed "$NF_WHY"
    return 1
  fi
  _anfs_log notify "sent via $NF_VIA${from:+ (from $from)}: $title: $msg"
  anfs_item "$title" sent "$NF_VIA"
}
