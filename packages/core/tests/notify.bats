#!/usr/bin/env bats
# lib/anfs/notify.sh: anfs notification send, the one notifier. ANFS_NOTIFY_CMD (the text in the environment,
# never its command line), else terminal-notifier before osascript (macOS), notify-send with a
# session bus (Linux); ANFS_NOTIFY=off drops it; a log line per notification sent, dropped or
# failed, with the reason.
# Run: bats packages/core/tests/notify.bats

load not  # not <command>: core/tests/not.bash

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR "${!ANFS_NOTIFY@}" AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # every run is env -i besides

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$PKGS/../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  CFG="$HOME/.config"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.local/share/anfs/sources" "$CFG/anfs" "$T/bin" "$T/run"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  printf 'organizations: {}\n' > "$CFG/anfs/machine.yml"
  # only what the test puts in $T/bin is a notifier: a PATH of the tools anfs needs, no more
  SYS="$T/sys"
  mkdir -p "$SYS"
  for c in bash env sh cat date mkdir dirname basename readlink awk sed grep tr head tail wc sort cut uname yq jq ln rm mv; do
    p=$(command -v "$c" 2>/dev/null) && ln -sf "$p" "$SYS/$c"
  done
  STATE="$HOME/.local/state"
  LOG="$STATE/anfs/anfs.log"
  OUT="$T/out"
}

# a fake notifier: its argv and the environment's text into $OUT
fake() {
  cat > "$T/bin/$1" <<EOF
#!/bin/sh
for a in "\$@"; do printf '[%s]' "\$a"; done > "$OUT"
echo >> "$OUT"
${2:-exit 0}
EOF
  chmod +x "$T/bin/$1"
}

t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  cd "$HOME"
  run --separate-stderr env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYS" TMPDIR="$T" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$STATE" \
    XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" ANFS_EVENT_LOG=off USER=tester \
    "${vars[@]}" anfs "$@"
}

@test "macOS: terminal-notifier before osascript, the text as arguments, the group; a log line" {
  fake terminal-notifier
  fake osascript
  t _ANFS_NOTIFY_OS=darwin notification send --group anfs-x --from anfsd 'A "title"; $(rm -rf /)' 'the message'
  [ "$status" -eq 0 ]
  [[ "$output" == *"sent"*"terminal-notifier"* ]]
  [ "$(cat "$OUT")" = '[-title][A "title"; $(rm -rf /)][-message][the message][-group][anfs-x]' ]
  grep -q 'anfs\[[0-9]*\] notify: sent via terminal-notifier (from anfsd): A "title"; $(rm -rf /): the message' "$LOG"
  rm "$T/bin/terminal-notifier"
  t _ANFS_NOTIFY_OS=darwin notification send T M
  [ "$status" -eq 0 ]
  [[ "$output" == *"sent"*"osascript"* ]]
  [ "$(cat "$OUT")" = '[-e][on run argv][-e][display notification (item 2 of argv) with title (item 1 of argv)][-e][end run][T][M]' ]
}

@test "Linux: notify-send with a session bus; without one, or none, failed (69) and logged" {
  fake notify-send
  t _ANFS_NOTIFY_OS=linux DBUS_SESSION_BUS_ADDRESS=unix:path=/x notification send T M
  [ "$status" -eq 0 ]
  [ "$(cat "$OUT")" = '[--app-name=anfs][--][T][M]' ]
  t _ANFS_NOTIFY_OS=linux notification send T M
  [ "$status" -eq 69 ]
  [[ "$output" == *"failed"*"no session bus"* ]]
  : > "$T/run/bus"
  t _ANFS_NOTIFY_OS=linux notification send T M
  [ "$status" -eq 0 ]
  rm "$T/bin/notify-send"
  t _ANFS_NOTIFY_OS=linux notification send T M
  [ "$status" -eq 69 ]
  [[ "$output" == *"no notify-send"* ]]
  grep -q 'notify: failed (no notifier (no notify-send' "$LOG"
}

@test "ANFS_NOTIFY_CMD: sh, the text in ANFS_NOTIFY_TITLE and ANFS_NOTIFY_MESSAGE, never its command line" {
  fake terminal-notifier
  printf 'ANFS_NOTIFY_CMD=printf %%s "$ANFS_NOTIFY_TITLE|$ANFS_NOTIFY_MESSAGE" > %s\n' "$T/cmd" > "$CFG/anfs/anfs.local.env"
  t _ANFS_NOTIFY_OS=darwin notification send '$(touch '"$T"'/pwned)' "it's done"
  [ "$status" -eq 0 ]
  [[ "$output" == *"sent"*"ANFS_NOTIFY_CMD"* ]]
  [ "$(cat "$T/cmd")" = '$(touch '"$T"'/pwned)|it'"'"'s done' ]
  [ ! -e "$T/pwned" ]
  [ ! -e "$OUT" ]
  # a command that fails: failed (1), its error said and logged
  t ANFS_NOTIFY_CMD='echo nope >&2; exit 3' notification send T M
  [ "$status" -eq 1 ]
  [[ "$output" == *"failed"*"ANFS_NOTIFY_CMD: nope"* ]]
  grep -q 'notify: failed (ANFS_NOTIFY_CMD: nope): T' "$LOG"
}

@test "ANFS_NOTIFY=off: dropped, exit 0, logged with the reason; another value is a usage error" {
  fake terminal-notifier
  t _ANFS_NOTIFY_OS=darwin ANFS_NOTIFY=off notification send --from anfsd T M
  [ "$status" -eq 0 ]
  [[ "$output" == *"dropped"*"ANFS_NOTIFY=off"* ]]
  [ ! -e "$OUT" ]
  grep -q 'notify: dropped (ANFS_NOTIFY=off; from anfsd): T' "$LOG"
  t ANFS_NOTIFY=maybe notification send T M
  [ "$status" -eq 64 ]
}

@test "--json: one item line; -n says how, sends nothing, logs nothing; control characters are spaces" {
  fake terminal-notifier
  t _ANFS_NOTIFY_OS=darwin notification send --json -n T M
  [ "$status" -eq 0 ]
  [[ "$output" == *'{"item":"T","status":"would send","detail":"terminal-notifier"}'* ]]
  [ ! -e "$OUT" ]
  not grep -q 'notify:' "$LOG" 2>/dev/null
  t _ANFS_NOTIFY_OS=darwin notification send --json $'two\nlines' M
  [[ "$output" == *'{"item":"two lines","status":"sent","detail":"terminal-notifier"}'* ]]
  t notification send only-a-title
  [ "$status" -eq 64 ]
  t notification send ' ' M
  [ "$status" -eq 64 ]
  t notification send --group 'a b' T M
  [ "$status" -eq 64 ]
}
