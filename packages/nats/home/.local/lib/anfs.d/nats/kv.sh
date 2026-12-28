#!/usr/bin/env bash
# anfs: the bus's current state, for the tools (anfs-1e99h). Events are on the stream ANFS, which
# keeps 90 days and 1 GiB and discards the oldest; what holds until it changes (dispatch's pause,
# an agent's declaration, a package's handlers) is a key in its owner's KV bucket, one bucket per
# owner, named after it (bus.sh's ANFS_BUS_KV_OWNERS: agm, ppm, wsm; anfsd keeps its own). An owner
# writes its own bucket only and reads every one; anfsd watches them all. anfs/nats's,
# ~/.local/lib/anfs.d/nats/ (one link): a tool that keeps state there depends on anfs/nats.
#
#   . "$(anfs_lib_dir anfs.d/nats)/kv.sh"
#
#   anfs_kv_get <owner> <bucket> <key>   the value into REPLY: 0; 1 when the bucket or the key is
#                                        not there; 2 when NATS could not be asked (ANFS_KV_ERR)
#   anfs_kv_put <owner> <key> <value>    into <owner>'s bucket, made when it is not there: 0; 2
#                                        when it was not written (ANFS_KV_ERR)
#   anfs_kv_del <owner> <key>            from <owner>'s bucket: 0 (also when it was not there); 2
#   anfs_kv_keys <owner> <bucket>        its keys, one a line, into ANFS_KV_KEYS: 0; 1 when the
#                                        bucket is not there; 2
#   anfs_kv_watch <owner> <bucket> <fn>  the bucket's current keys, then each change as it comes,
#                                        each a call of <fn> PUT <key> <value> or <fn> DEL <key>
#                                        "" (a value is one line: the owners' are compact JSON);
#                                        until the CLI ends (2, ANFS_KV_ERR; NATS away, it
#                                        reconnects and goes on); it is stopped when the shell
#                                        exits (anfs_on_exit)
#
# The connection: NATS's port and <owner>'s password from ~/.local/state/anfs/tools/nats (port, users/<owner>,
# anfs/nats's), the nats CLI anfs/nats links (_ANFS_NATS_KV names another: tests), never a context
# of the person's (--no-context), the password in the environment only, a timeout of
# ANFS_NATS_KV_TIMEOUT (3s). Functions and variables only, the bash floor; needs paths.sh.

[[ -z "${_ANFS_KV_SH:-}" ]] || return 0
_ANFS_KV_SH=1

# A bucket's settings (anfsd's internal/kv makes its own alike): the last value of each key, on
# file, 8 MiB at most, a value 64 KiB at most
ANFS_KV_BUCKET_ARGS=(--history=1 --storage=file --max-bucket-size=8MiB --max-value-size=64KiB)

# _anfs_kv_conn <owner>: the connection's environment into ANFS_KV_ENV (NATS_URL ...) and the CLI
# into ANFS_KV_BIN; 2 when there is none (ANFS_KV_ERR)
_anfs_kv_conn() {
  local owner="$1" port pw
  ANFS_KV_ERR="" ANFS_KV_ENV=() ANFS_KV_BIN=""
  [[ -n "${ANFS_NATS_STATE_HOME:-}" ]] || anfs_tool_paths nats
  port=""
  [[ ! -r "$ANFS_NATS_STATE_HOME/port" ]] || port=$(tr -dc '0-9' < "$ANFS_NATS_STATE_HOME/port")
  if [[ -z "$port" ]]; then
    ANFS_KV_ERR="NATS is not set up here (no $ANFS_NATS_STATE_HOME/port: ppm install anfs/nats)"; return 2
  fi
  [[ -r "$ANFS_NATS_STATE_HOME/users/$owner" ]] && pw=$(< "$ANFS_NATS_STATE_HOME/users/$owner") || pw=""
  if [[ -z "$pw" ]]; then
    ANFS_KV_ERR="NATS has no user $owner (ppm install anfs/nats renders it)"; return 2
  fi
  ANFS_KV_BIN="${_ANFS_NATS_KV:-${_ANFS_BIN_DIR:-$HOME/.local/bin}/nats}"
  [[ -x "$ANFS_KV_BIN" ]] || ANFS_KV_BIN=$(command -v nats 2>/dev/null) || { ANFS_KV_ERR="no nats CLI (ppm install anfs/nats)"; return 2; }
  ANFS_KV_ENV=("NATS_URL=nats://127.0.0.1:$port" "NATS_USER=$owner" "NATS_PASSWORD=$pw" "NATS_CONTEXT=")
}

# _anfs_kv <owner> <nats kv args...>: the CLI's stdout into REPLY; 0, 1 (not found: a bucket or a
# key) or 2 (any other failure, its words in ANFS_KV_ERR)
_anfs_kv() {
  local owner="$1" out err rc
  shift
  REPLY=""
  _anfs_kv_conn "$owner" || return 2
  err=$(mktemp "${TMPDIR:-/tmp}/anfs-kv.XXXXXX") || { ANFS_KV_ERR="no temporary file"; return 2; }
  rc=0
  out=$(export "${ANFS_KV_ENV[@]}"; "$ANFS_KV_BIN" --no-context --timeout="${ANFS_NATS_KV_TIMEOUT:-3s}" kv "$@" </dev/null 2>"$err") || rc=$?
  if (( rc == 0 )); then
    REPLY="$out"
    rm -f -- "$err"
    return 0
  fi
  ANFS_KV_ERR=$(grep -v '^$' "$err" | tail -n 1)
  rm -f -- "$err"
  ANFS_KV_ERR="${ANFS_KV_ERR#nats: error: }"
  ANFS_KV_ERR="${ANFS_KV_ERR#nats: }"
  case "$ANFS_KV_ERR" in
    # nats kv ls says "unable to load bucket: nats: bucket not found"
    "key not found"|*"bucket not found"|*"stream not found"*) return 1 ;;
  esac
  [[ -n "$ANFS_KV_ERR" ]] || ANFS_KV_ERR="nats kv $1 failed ($rc)"
  return 2
}

anfs_kv_watch() {
  local owner="$1" bucket="$2" fn="$3" line rest op key err fd pid rc=0
  _anfs_kv_conn "$owner" || return 2
  err=$(mktemp "${TMPDIR:-/tmp}/anfs-kv.XXXXXX") || { ANFS_KV_ERR="no temporary file"; return 2; }
  # the CLI's own process (exec), stopped when the caller's shell exits; the password in its
  # environment only, never an argument (ps shows those)
  exec {fd}< <(export "${ANFS_KV_ENV[@]}"; exec "$ANFS_KV_BIN" --no-context --timeout="${ANFS_NATS_KV_TIMEOUT:-3s}" kv watch "$bucket" </dev/null 2>"$err")
  pid=$!
  ! declare -F anfs_on_exit >/dev/null || anfs_on_exit "kill $pid 2>/dev/null || true; rm -f -- '$err'"
  # [<date> <time>] PUT <bucket> > <key>: <value>, [<date> <time>] DELETE <bucket> > <key>
  while IFS= read -r -u "$fd" line; do
    [[ "$line" == "["*"] "* ]] || continue
    rest="${line#*\] }"; op="${rest%% *}"; rest="${rest#* }"; rest="${rest#"$bucket > "}"
    case "$op" in
      PUT) key="${rest%%: *}"; "$fn" PUT "$key" "${rest#"$key: "}" ;;
      DEL|DELETE|PURGE) "$fn" DEL "$rest" "" ;;
    esac
  done
  exec {fd}<&-
  wait "$pid" 2>/dev/null || rc=$?
  ANFS_KV_ERR=$(grep -v '^$' "$err" | tail -n 1) || true
  rm -f -- "$err"
  ANFS_KV_ERR="${ANFS_KV_ERR#nats: error: }"
  [[ -n "$ANFS_KV_ERR" ]] || ANFS_KV_ERR="the watch of $bucket ended ($rc)"
  return 2
}

anfs_kv_get() {
  local rc=0
  _anfs_kv "$1" get "$2" "$3" --raw || rc=$?
  return "$rc"
}

anfs_kv_put() {
  local owner="$1" key="$2" value="$3" rc=0
  _anfs_kv "$owner" put "$owner" "$key" "$value" || rc=$?
  if (( rc == 1 )); then
    # the owner's first key: its bucket made (a second maker's same settings are no error)
    rc=0
    _anfs_kv "$owner" add "$owner" "${ANFS_KV_BUCKET_ARGS[@]}" --description="$owner's current state (anfs-1e99h)" || rc=$?
    (( rc == 0 )) || { (( rc == 2 )) || ANFS_KV_ERR="bucket $owner not made"; return 2; }
    _anfs_kv "$owner" put "$owner" "$key" "$value" || rc=$?
  fi
  REPLY=""
  (( rc == 0 )) || { [[ -n "$ANFS_KV_ERR" ]] || ANFS_KV_ERR="not written"; return 2; }
}

anfs_kv_del() {
  local rc=0
  _anfs_kv "$1" del "$1" "$2" --force || rc=$?
  REPLY=""
  (( rc != 2 )) || return 2
  return 0
}

anfs_kv_keys() {
  local rc=0
  ANFS_KV_KEYS=()
  _anfs_kv "$1" ls "$2" || rc=$?
  (( rc == 0 )) || return "$rc"
  [[ -z "$REPLY" ]] || mapfile -t ANFS_KV_KEYS <<< "$REPLY"
  REPLY=""
}
