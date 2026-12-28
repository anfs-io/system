#!/usr/bin/env bats
# kv.sh, the tools' current state on the bus (anfs-1e99h): bus.sh renders server.conf in a temp
# HOME (every XDG directory inside it) with a user per bucket owner, and the real nats-server and
# nats CLI anfs/nats pins serve it on a free port (real.bash: never this machine's NATS).

load real

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  unset "${!ANFS_NATS_@}" "${!ANFS_NATS_@}" ANFS_NATS_ORGANIZATIONS ANFS_STATE_HOME _ANFS_BIN_DIR
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  nats_real_up
  PORT="$TEST_NATS_PORT"
  [ "$(cat "$NS/port")" = "$PORT" ]
  LIBS="source '$REPO/distro/lib/anfs/paths.sh'; source '$REPO/packages/nats/home/.local/lib/anfs.d/nats/kv.sh'"
}

teardown() { nats_real_down; }

kv() { run bash -c "$LIBS; $1"; }

# the CLI as a user, by hand (what kv.sh does not offer: another owner's bucket written)
as() { nats_real_as "$@"; }

@test "server.conf: a user per bucket owner (agm, ppm), its own bucket written, every one read; reader reads them too" {
  for u in agm ppm; do
    [[ "$(cat "$NS/users/$u")" =~ ^[0-9a-f]{64}$ ]]
    block=$(sed -n "/user: \"$u\"/,/^    }/p" "$NS/server.conf")
    [[ "$block" == *"\"\$JS.API.STREAM.CREATE.KV_$u\""* && "$block" == *"\"\$KV.$u.>\""* ]]
    [[ "$block" == *'"$JS.API.DIRECT.GET.*.>"'* && "$block" == *'subscribe: {allow: ["_INBOX.>"]}'* ]]
    # never anfs.>, nor another's bucket
    [[ "$block" != *'"anfs.'* && "$block" != *'$KV.*'* && "$block" != *'$KV.>'* ]]
  done
  [[ "$(sed -n '/user: "agm"/,/^    }/p' "$NS/server.conf")" != *KV_ppm* ]]
  [[ "$(sed -n '/user: "reader"/,/^    }/p' "$NS/server.conf")" == *'"$JS.API.STREAM.NAMES"'* ]]
}

@test "put makes the owner's bucket and writes it; get reads it back; a missing key or bucket is 1" {
  kv 'anfs_kv_get agm agm dispatch.pause; echo "rc=$?"'
  [ "$output" = "rc=1" ]
  kv 'anfs_kv_put agm dispatch.pause "{\"paused\":true,\"since\":\"2026-12-24T01:00:00Z\",\"by\":\"shell:t\"}" && anfs_kv_get agm agm dispatch.pause && echo "$REPLY"'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = '{"paused":true,"since":"2026-12-24T01:00:00Z","by":"shell:t"}' ]
  run as agm stream info KV_agm --json
  [[ "$output" == *'"max_msgs_per_subject": 1,'* && "$output" == *'"max_bytes": 8388608,'* ]] || { echo "$output"; false; }
  kv 'anfs_kv_get agm agm nope; echo "rc=$?"'
  [ "$output" = "rc=1" ]
  # a second write replaces it; a key list; a delete
  kv 'anfs_kv_put agm dispatch.pause x2 && anfs_kv_put agm agent.anfs y && anfs_kv_keys agm agm && printf "%s\n" "${ANFS_KV_KEYS[@]}" | sort'
  [ "$output" = "$(printf 'agent.anfs\ndispatch.pause')" ]
  kv 'anfs_kv_del agm agent.anfs && anfs_kv_del agm agent.anfs && anfs_kv_get agm agm agent.anfs; echo "rc=$?"'
  [ "$output" = "rc=1" ]
}

@test "an owner reads another's bucket and never writes it; reader reads both" {
  kv 'anfs_kv_put ppm handler.anfs.cxm "{}" && anfs_kv_put agm dispatch.pause p'
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  kv 'anfs_kv_get agm ppm handler.anfs.cxm && echo "$REPLY"'
  [ "$output" = "{}" ]
  run as agm kv put ppm handler.anfs.cxm forged
  [ "$status" -ne 0 ]
  [[ "$output" == *"Permissions Violation"* ]]
  kv 'anfs_kv_get ppm ppm handler.anfs.cxm && echo "$REPLY"'
  [ "$output" = "{}" ]
  run as reader kv get agm dispatch.pause --raw
  [ "$status" -eq 0 ] && [ "$output" = p ]
  run as reader kv put agm dispatch.pause q
  [ "$status" -ne 0 ]
}

@test "NATS away, or no user: 2 and why; nothing is printed to stdout" {
  nats_real_down
  kv 'anfs_kv_get agm agm dispatch.pause; echo "rc=$? $ANFS_KV_ERR"'
  [[ "$output" == "rc=2 "*"no servers available"* ]]
  kv 'anfs_kv_put agm dispatch.pause x; echo "rc=$? $ANFS_KV_ERR"'
  [[ "$output" == "rc=2 "* ]]
  kv 'anfs_kv_get nobody agm dispatch.pause; echo "rc=$? $ANFS_KV_ERR"'
  [ "$output" = "rc=2 NATS has no user nobody (ppm install anfs/nats renders it)" ]
  rm "$NS/port"
  kv 'anfs_kv_get agm agm dispatch.pause; echo "rc=$? $ANFS_KV_ERR"'
  [ "$output" = "rc=2 NATS is not set up here (no $NS/port: ppm install anfs/nats)" ]
}
