#!/usr/bin/env bash
# anfs: `anfs notify`, a notification to the person: the toolkit's one notifier (anfs-hgiui
# decision 4), on two channels, the OS's at this machine and Web Push to the browsers that asked
# for it (anfs-k8nhl: the ui's "Notify me here"). Whoever wants the person told runs it: a tool, a
# script, and anfsd's notify sink, which reads the bus and runs it for what a space's `rules:`
# turns on (`- {on: <event type>, notify: person}`); core turns nothing on (decision 8).
#
#   anfs notify [send] [--group G] [--from WHO] [--link PATH] [--badge N] [-n] <title> <message>
#   anfs notify show                          the channels: the notifier, Web Push, its key
#   anfs notify subscription list|create|remove
#                                             the browsers this host pushes to
#
# THE OS CHANNEL, the first that is there: ANFS_NOTIFY_CMD (sh -c, the text in ANFS_NOTIFY_TITLE
# and ANFS_NOTIFY_MESSAGE, never on its command line: ntfy, a phone, a log); on macOS
# terminal-notifier when it is on PATH (osascript exits 0 even when macOS hides its notification),
# else osascript (the text as the script's arguments, never its source); on Linux notify-send,
# with the user's session bus. --group is terminal-notifier's (a newer one replaces the older);
# the others ignore it.
#
# THE WEB-PUSH CHANNEL (webpush.sh): each subscription of this host, one push each, carrying only
# the title and --link (a path of the ui, default /: the browser opens it at the origin it
# subscribed from; the message stays here), and --badge when it is given (app_badge: what waits on
# the person, the count the installed app's icon shows while it is closed; anfs-mhofg; the ui's
# service worker sets it), encrypted for that browser, through its push
# service (Apple's, Google's, Mozilla's: their hosts ANFS_NOTIFY_PUSH_HOSTS), the group as the
# push's Topic. A subscription the push service says is gone (404, 410) is removed, and logged.
# The VAPID key pair is read by name, ANFS_NOTIFY_VAPID_PUBLIC_KEY and ANFS_NOTIFY_VAPID_PRIVATE_KEY
# (base64url, raw), from the environment (a secrets manager's exec put it there), else from
# `$ANFS_SECRETS_CMD get <name>`; never from a file of ours, never printed or logged. The private
# one is read only when there is a subscription to push to.
#
# THE SUBSCRIPTIONS are anfs's state, this host's: $ANFS_STATE_HOME/notify/subscriptions/<id>.json
# ({id, endpoint, p256dh, auth, label, created}, 0600), written by subscription create and
# remove (and send, removing one gone). The id is the first 12 hex digits of the endpoint's
# SHA-256, so a caller holding the endpoint (the ui) knows it. Lists show the push service's
# host, never the endpoint's path or the keys.
#
# WHAT SEND SAYS, one line (anfs_item; --json {"item":<title>,"status":..,"detail":..}), the
# detail naming the channels ("terminal-notifier; web-push 2 of 2"):
#   sent     <channels>                    exit 0 (either channel delivered)
#   dropped  ANFS_NOTIFY=off               exit 0 (the host's switch, both channels; not an error)
#   failed   no notifier (...)             exit 69 (no OS notifier and no subscription to push to)
#   failed   <channels: their errors>      exit 1
# -n says which it would be (`would send` <channels>), sending nothing. Every notification sent and
# every one dropped or failed is a line of anfs's log, with the reason (`anfs logs anfs`), and so is
# each push that failed:
#   2026-12-20T10:00:00+0800 anfs[4242] notify: sent via terminal-notifier; web-push 1 of 1 (from anfsd): <title>: <message>
#   2026-12-20T10:00:00+0800 anfs[4242] notify: dropped (ANFS_NOTIFY=off; from anfsd): <title>
#   2026-12-20T10:00:00+0800 anfs[4242] notify: web-push to 3f2a9c01b2d4 (web.push.apple.com) failed (500: ...)
#
# Functions only, the bash floor. Needs paths.sh (the settings), log.sh and cli.sh, which anfs
# sources; webpush.sh, beside it, for the push.

_ANFS_NF_MAX=1024
# A push's title is shorter: the body is at most 4 KB, and a lock screen shows a line
_ANFS_NF_PUSH_MAX=200
_ANFS_NF_LINK_MAX=512
# A subscription as _anfs_nf_sub_read read it
declare -gA NF_S=()
_ANFS_NF_PUSH_HOSTS="*.push.apple.com fcm.googleapis.com *.googleapis.com *.push.services.mozilla.com *.notify.windows.com"

# shellcheck source=/dev/null
[[ -n "${ANFS_LIB_DIR:-}" && -f "$ANFS_LIB_DIR/webpush.sh" ]] && source "$ANFS_LIB_DIR/webpush.sh"

anfs_notify_cli() {
  cli_group notify "Notify the person: an OS notification and Web Push" --default send --default-args
  cli_cmd "notify send" "Notify the person: at this machine, and the browsers that asked

Notify the person: an OS notification at this machine, through
ANFS_NOTIFY_CMD when it is set, else terminal-notifier or osascript
(macOS) or notify-send (Linux); and a push to each browser that asked
for one (anfs notify subscription list: the ui's Notify me here),
carrying only the title, --link and --badge. ANFS_NOTIFY=off drops both. One
line says what happened (sent, dropped, failed) and the log keeps it
with the reason. send is the group's default: anfs notify <title>
<message>. Which of the bus's events reach you is each space's
rules: (on: <type>, notify: person); anfs bus test tries that
path through the running anfsd" \
    --opt "--group GROUP: A group a newer notification replaces (terminal-notifier's; the push's topic)" \
    --opt "--from WHO: Who asks, for the log (anfsd, a tool's name)" \
    --opt "--link PATH: The ui's page a push opens (default /)" \
    --opt "--badge N: What waits on the person, the count a push puts on the installed app's icon (0 clears it)" \
    --opt "-n --dry-run: Say how it would be sent, and send nothing" \
    --arg "title" --arg "message" \
    --example "anfs notify 'Build done' 'core: 412 tests passed'" \
    --example "anfs notify --link /anfs/items 'anfs: 2 waiting' 'agm message ls --to person'" \
    --example "anfs notify -n test test  # which channels this machine has"
  cli_cmd "notify show" "The channels: the OS notifier, Web Push and its public key

The channels a notification goes on: the OS notifier this machine has
(or why none), whether Web Push can send (its VAPID key pair named in
the secrets manager, openssl and curl; the private key is read only
when sending), the VAPID public key a browser subscribes with, and how
many browsers are subscribed" \
    --detail "notifier web_push:Web_push public_key subscriptions#"
  cli_group "notify subscription" "The browsers this host pushes notifications to"
  cli_cmd "notify subscription list" "The browsers this host pushes notifications to" \
    --table "SUBSCRIPTION:id SERVICE:service DESCRIPTION:label SINCE:created"
  cli_cmd "notify subscription create" "Push this host's notifications to a browser

Push this host's notifications to a browser: its push subscription (the
endpoint, and the keys it encrypts with), as the browser's PushManager
gave it. The endpoint is https and at a push service
(ANFS_NOTIFY_PUSH_HOSTS); the id is its SHA-256's first 12 hex digits.
The same endpoint again replaces its keys. Removed by subscription
remove (and by send, once the push service says it is gone)" \
    --changes \
    --opt "--endpoint URL: The subscription's endpoint (https, at a push service)" \
    --opt "--p256dh KEY: Its public key (base64url, the P-256 point)" \
    --opt "--auth KEY: Its auth secret (base64url, 16 bytes)" \
    --opt "--label TEXT: What it is, for the list (Safari on the iPhone)" \
    --opt "-n --dry-run: Say what would be kept, and keep nothing" \
    --example "anfs notify subscription create --endpoint https://web.push.apple.com/Q... --p256dh BCVx... --auth BTBZ... --label iPhone"
  cli_cmd "notify subscription remove" "Stop pushing to a browser" --changes \
    --opt "-n --dry-run: Say what would be removed, and remove nothing" \
    --arg "id: The subscription's id (subscription list)" \
    --example "anfs notify subscription rm 3f2a9c01b2d4"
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


# --- Web Push ---------------------------------------------------------------------------------

_anfs_nf_subs_dir() { REPLY="$ANFS_STATE_HOME/notify/subscriptions"; }

# A secret by name, into REPLY: the environment's, else `$ANFS_SECRETS_CMD get <name>`; 1 with
# NF_WHY when there is none. The command's own output on stderr is never relayed (it may say more
# than it should); its exit is
_anfs_nf_secret() {
  local name="$1" rc=0
  local -a cmd=()
  REPLY="${!name:-}"
  [[ -z "$REPLY" ]] || return 0
  read -ra cmd <<< "${ANFS_SECRETS_CMD:-}"
  if (( ${#cmd[@]} == 0 )); then
    NF_WHY="no $name (set ANFS_SECRETS_CMD, the secrets manager's command, or run under it)"
    return 1
  fi
  if ! command -v "${cmd[0]}" >/dev/null 2>&1; then
    NF_WHY="ANFS_SECRETS_CMD ${cmd[0]} is not installed"
    return 1
  fi
  REPLY=$("${cmd[@]}" get "$name" </dev/null 2>/dev/null) || rc=$?
  REPLY="${REPLY%$'\n'}"
  if (( rc != 0 )) || [[ -z "$REPLY" ]]; then
    REPLY=""
    NF_WHY="the secrets manager has no $name (${cmd[0]} get $name: exit $rc)"
    return 1
  fi
}

# What Web Push needs but the private key: openssl, curl and the public key, into NF_PUB; 1 with
# NF_WHY when it cannot send
_anfs_nf_push_ready() {
  NF_PUB="" NF_WHY=""
  command -v openssl >/dev/null 2>&1 || { NF_WHY="no openssl"; return 1; }
  command -v curl >/dev/null 2>&1 || { NF_WHY="no curl"; return 1; }
  _anfs_nf_secret ANFS_NOTIFY_VAPID_PUBLIC_KEY || return 1
  [[ "$REPLY" =~ ^B[A-Za-z0-9_-]{86}$ ]] || { NF_WHY="ANFS_NOTIFY_VAPID_PUBLIC_KEY is not a P-256 public key (base64url, 65 bytes)"; return 1; }
  NF_PUB="$REPLY"
}

# This host's subscriptions' files, sorted, into NF_SUBS
_anfs_nf_subs() {
  local dir
  _anfs_nf_subs_dir; dir="$REPLY"
  NF_SUBS=()
  [[ -d "$dir" ]] || return 0
  local f
  for f in "$dir"/*.json; do [[ -f "$f" ]] && NF_SUBS+=("$f"); done
  return 0
}

# One subscription's fields, from the file anfs wrote (its values hold no quote or backslash:
# create checks them), into NF_S (an associative array)
_anfs_nf_sub_read() {
  local body k
  NF_S=([id]="" [endpoint]="" [p256dh]="" [auth]="" [label]="" [created]="")
  body=$(<"$1") || return 1
  for k in id endpoint p256dh auth label created; do
    if [[ "$body" =~ \"$k\":\"([^\"]*)\" ]]; then NF_S[$k]="${BASH_REMATCH[1]}"; else NF_S[$k]=""; fi
  done
  [[ -n "${NF_S[endpoint]}" && -n "${NF_S[p256dh]}" && -n "${NF_S[auth]}" ]]
}

# The host of an https URL, lower case, into REPLY
_anfs_nf_host() {
  [[ "$1" =~ ^https://([A-Za-z0-9.-]+)(:[0-9]+)?(/|$) ]] || return 1
  REPLY="${BASH_REMATCH[1],,}"
}

# The id of an endpoint: its SHA-256's first 12 hex digits, into REPLY
_anfs_nf_id() {
  REPLY=$(printf '%s' "$1" | openssl dgst -sha256 -binary 2>/dev/null | od -An -v -tx1) || return 1
  REPLY="${REPLY//[$' \n\t']/}"
  [[ ${#REPLY} -eq 64 ]] || return 1
  REPLY="${REPLY:0:12}"
}

# A key as base64url without padding (a browser's toJSON already is), into REPLY
_anfs_nf_b64u() {
  local s="${1//+/-}"
  s="${s//\//_}"
  REPLY="${s%%=*}"
}

# Push <title> <link> <group> [<badge>] to every subscription: NF_PUSH_OK and NF_PUSH_N (how many
# sent, of how many), NF_PUSH_WHY the first failure. Each failure and each one gone is a log line
_anfs_nf_push_all() {
  local title="$1" link="$2" group="$3" by="$4" badge="${5:-}" f priv sub payload t l
  NF_PUSH_OK=0 NF_PUSH_N=${#NF_SUBS[@]} NF_PUSH_WHY=""
  (( NF_PUSH_N > 0 )) || return 0
  if ! _anfs_nf_secret ANFS_NOTIFY_VAPID_PRIVATE_KEY; then
    NF_PUSH_WHY="$NF_WHY"
    _anfs_log notify "web-push failed ($NF_WHY$by): $title"
    return 0
  fi
  priv="$REPLY"
  sub="${ANFS_NOTIFY_VAPID_SUBJECT:-https://anfs.io}"
  t="$title"
  (( ${#t} <= _ANFS_NF_PUSH_MAX )) || t="${t:0:_ANFS_NF_PUSH_MAX-1}…"
  _anfs_jstr "$t"; payload="{\"title\":$REPLY"
  _anfs_jstr "$link"; payload+=",\"link\":$REPLY"
  [[ -z "$badge" ]] || payload+=",\"app_badge\":$badge"
  payload+="}"
  for f in "${NF_SUBS[@]}"; do
    _anfs_nf_sub_read "$f" || { _anfs_log notify "web-push: ${f##*/} unreadable, skipped"; continue; }
    _anfs_nf_host "${NF_S[endpoint]}" && l="$REPLY" || l="?"
    local rc=0
    anfs_webpush_send "${NF_S[endpoint]}" "${NF_S[p256dh]}" "${NF_S[auth]}" "$payload" "$group" "$sub" "$priv" "$NF_PUB" || rc=$?
    case $rc in
      0) NF_PUSH_OK=$(( NF_PUSH_OK + 1 )) ;;
      2) rm -f "$f"
         _anfs_log notify "web-push subscription ${NF_S[id]} ($l) removed: $WP_WHY" ;;
      *) [[ -n "$NF_PUSH_WHY" ]] || NF_PUSH_WHY="$WP_WHY"
         _anfs_log notify "web-push to ${NF_S[id]} ($l) failed ($WP_WHY$by): $title" ;;
    esac
  done
  priv=""
}

# --- send --------------------------------------------------------------------------------------

cmd_notify_send() {
  local title="${1:-}" msg="${2:-}" group="${CLI_OPT[group]:-}" from="${CLI_OPT[from]:-}" link="${CLI_OPT[link]:-/}" dry=${CLI_OPT[dry-run]:-false}
  local badge="${CLI_OPT[badge]:-}"
  [[ $# -eq 2 ]] || cli_usage_err "notify takes a title and a message"
  _anfs_nf_text "$title"; title="$REPLY"
  _anfs_nf_text "$msg"; msg="$REPLY"
  [[ -n "${title// /}" ]] || cli_usage_err "the title is empty"
  [[ -z "$group" || "$group" =~ ^[A-Za-z0-9._-]{1,100}$ ]] || cli_usage_err "--group is a-z, 0-9, ., _ and -: $group"
  [[ "$link" == /* && "$link" != //* && ${#link} -le $_ANFS_NF_LINK_MAX && ! "$link" =~ [[:space:][:cntrl:]\"\\] ]] ||
    cli_usage_err "--link is a path of the ui (/..., not //, at most $_ANFS_NF_LINK_MAX characters, no space or quote): $link"
  [[ -z "$badge" || "$badge" =~ ^(0|[1-9][0-9]{0,5})$ ]] || cli_usage_err "--badge is a whole number (0 clears it): $badge"
  local by="${from:+; from $from}"
  case "${ANFS_NOTIFY:-on}" in
    on) ;;
    off)
      $dry || _anfs_log notify "dropped (ANFS_NOTIFY=off$by): $title"
      anfs_item "$title" dropped "ANFS_NOTIFY=off"
      return 0 ;;
    *) cli_usage_err "ANFS_NOTIFY is on or off: $ANFS_NOTIFY" ;;
  esac
  local os=true os_why="" push=false push_why="" n
  _anfs_nf_via || { os=false os_why="$NF_WHY"; }
  _anfs_nf_subs
  n=${#NF_SUBS[@]}
  if (( n > 0 )); then
    if _anfs_nf_push_ready; then push=true; else push_why="$NF_WHY"; fi
  fi
  # nothing to send it on: no notifier, and no browser to push to (or none it can push to)
  if ! $os && ! $push; then
    local why="$os_why"
    (( n == 0 )) || why+="; web-push: $push_why"
    $dry || _anfs_log notify "failed ($why$by): $title"
    anfs_item "$title" failed "$why"
    return 69
  fi
  local plan=()
  $os && plan+=("$NF_VIA")
  if $push; then plan+=("web-push $n"); elif (( n > 0 )); then plan+=("web-push: $push_why"); fi
  if $dry; then anfs_item "$title" "would send" "$(_anfs_nf_join "${plan[@]}")"; return 0; fi
  local said=() sent=false
  if $os; then
    if _anfs_nf_send "$title" "$msg" "$group"; then said+=("$NF_VIA") sent=true
    else said+=("$NF_WHY"); _anfs_log notify "failed ($NF_WHY$by): $title"
    fi
  fi
  if $push; then
    _anfs_nf_push_all "$title" "$link" "$group" "$by" "$badge"
    (( NF_PUSH_OK == 0 )) || sent=true
    if [[ -n "$NF_PUSH_WHY" ]]; then said+=("web-push $NF_PUSH_OK of $NF_PUSH_N: $NF_PUSH_WHY")
    else said+=("web-push $NF_PUSH_OK of $NF_PUSH_N")
    fi
  elif (( n > 0 )); then
    said+=("web-push: $push_why")
    _anfs_log notify "web-push failed ($push_why$by): $title"
  fi
  local detail
  detail=$(_anfs_nf_join "${said[@]}")
  if ! $sent; then
    _anfs_log notify "failed ($detail$by): $title"
    anfs_item "$title" failed "$detail"
    return 1
  fi
  _anfs_log notify "sent via $detail${from:+ (from $from)}: $title: $msg"
  anfs_item "$title" sent "$detail"
}

# The words joined by "; "
_anfs_nf_join() {
  local out="" w
  for w in "$@"; do out+="${out:+; }$w"; done
  printf '%s' "$out"
}

# --- show --------------------------------------------------------------------------------------

cmd_notify_show() {
  local push
  if _anfs_nf_via; then anfs_field notifier "$NF_VIA"; else anfs_field notifier "none: $NF_WHY"; fi
  if _anfs_nf_push_ready; then push=ready; else push="$NF_WHY"; fi
  anfs_field web_push "$push"
  anfs_field public_key "$NF_PUB"
  _anfs_nf_subs
  anfs_field subscriptions "${#NF_SUBS[@]}"
  anfs_detail
}

# --- subscriptions -----------------------------------------------------------------------------

cmd_notify_subscription_list() {
  local f l
  _anfs_nf_subs
  for f in ${NF_SUBS[@]+"${NF_SUBS[@]}"}; do
    _anfs_nf_sub_read "$f" || continue
    _anfs_nf_host "${NF_S[endpoint]}" && l="$REPLY" || l=""
    anfs_row "${NF_S[id]}" "$l" "${NF_S[label]}" "${NF_S[created]}"
  done | anfs_table
}

cmd_notify_subscription_create() {
  local endpoint="${CLI_OPT[endpoint]:-}" p256dh auth label="${CLI_OPT[label]:-}" dry=${CLI_OPT[dry-run]:-false}
  local host id dir f created verb=created pat g ok=false
  [[ $# -eq 0 ]] || cli_usage_err "subscription create takes no arguments: --endpoint, --p256dh, --auth"
  [[ -n "$endpoint" && -n "${CLI_OPT[p256dh]:-}" && -n "${CLI_OPT[auth]:-}" ]] ||
    cli_usage_err "subscription create needs --endpoint, --p256dh and --auth"
  if [[ ${#endpoint} -gt 2048 || "$endpoint" =~ [[:space:][:cntrl:]\"\\] ]] || ! _anfs_nf_host "$endpoint"; then
    cli_usage_err "--endpoint is an https URL (at most 2048 characters, no space or quote): $endpoint"
  fi
  host="$REPLY"
  read -ra pat <<< "${ANFS_NOTIFY_PUSH_HOSTS:-$_ANFS_NF_PUSH_HOSTS}"
  for g in ${pat[@]+"${pat[@]}"}; do
    # shellcheck disable=SC2053 # a glob, as written
    [[ "$host" != $g ]] || { ok=true; break; }
  done
  $ok || cli_usage_err "--endpoint's host $host is no push service ANFS_NOTIFY_PUSH_HOSTS names (${pat[*]:-none})"
  _anfs_nf_b64u "${CLI_OPT[p256dh]}"; p256dh="$REPLY"
  [[ "$p256dh" =~ ^B[A-Za-z0-9_-]{86}$ ]] || cli_usage_err "--p256dh is a P-256 public key (base64url, 65 bytes)"
  _anfs_nf_b64u "${CLI_OPT[auth]}"; auth="$REPLY"
  [[ "$auth" =~ ^[A-Za-z0-9_-]{22}$ ]] || cli_usage_err "--auth is 16 bytes, base64url"
  label="${label//[[:cntrl:]]/ }" label="${label//[\"\\]/}"
  (( ${#label} <= 100 )) || label="${label:0:100}"
  command -v openssl >/dev/null 2>&1 || anfs_fail 69 "no openssl (the id is the endpoint's SHA-256)"
  _anfs_nf_id "$endpoint" || anfs_fail 1 "openssl: no SHA-256 of the endpoint"
  id="$REPLY"
  _anfs_nf_subs_dir; dir="$REPLY"
  f="$dir/$id.json"
  created=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [[ -f "$f" ]] && _anfs_nf_sub_read "$f"; then
    verb=replaced
    [[ -z "${NF_S[created]}" ]] || created="${NF_S[created]}"
  fi
  if $dry; then anfs_item "$id" "would be $verb" "$host${label:+, $label}"; return 0; fi
  local j
  _anfs_jstr "$id"; j="{\"id\":$REPLY"
  _anfs_jstr "$endpoint"; j+=",\"endpoint\":$REPLY"
  _anfs_jstr "$p256dh"; j+=",\"p256dh\":$REPLY"
  _anfs_jstr "$auth"; j+=",\"auth\":$REPLY"
  _anfs_jstr "$label"; j+=",\"label\":$REPLY"
  _anfs_jstr "$created"; j+=",\"created\":$REPLY}"
  ( umask 077
    mkdir -p "$dir" && printf '%s\n' "$j" > "$f.tmp.$$" && mv -f "$f.tmp.$$" "$f" ) ||
    { rm -f "$f.tmp.$$"; anfs_fail 1 "could not write $(anfs_display "$f")"; }
  _anfs_log notify "web-push subscription $id ($host) $verb${label:+: $label}"
  anfs_item "$id" "$verb" "$host${label:+, $label}"
  anfs_result id "$id"
}

cmd_notify_subscription_remove() {
  local id="$1" dry=${CLI_OPT[dry-run]:-false} dir f l=""
  [[ "$id" =~ ^[0-9a-f]{12}$ ]] || cli_usage_err "a subscription's id is 12 hex digits (subscription list): $id"
  _anfs_nf_subs_dir; dir="$REPLY"
  f="$dir/$id.json"
  if [[ ! -f "$f" ]]; then anfs_item "$id" missing "no such subscription"; return 69; fi
  ! _anfs_nf_sub_read "$f" || { _anfs_nf_host "${NF_S[endpoint]}" && l="$REPLY"; }
  if $dry; then anfs_item "$id" "would be removed" "$l"; return 0; fi
  rm -f "$f" || anfs_fail 1 "could not remove $(anfs_display "$f")"
  _anfs_log notify "web-push subscription $id ($l) removed"
  anfs_item "$id" removed "$l"
}
