# A real NATS for a test's temp HOME (anfs-1e99h): bus.sh renders server.conf there (the users,
# a bucket's owners among them) on a free port, and the nats-server and nats CLI anfs/nats pins,
# found under the real HOME (never installed by a test), serve it; skipped when they are absent.
# Never this machine's NATS: the port, the store and the passwords are the temp HOME's.
#
#   load "$REPO/packages/nats/tests/real.bash"   (before HOME moves: it finds the binaries)
#   nats_real_up       after HOME is the temp one: NATS up; NS, TEST_NATS_PORT; _ANFS_NATS_KV set
#   nats_real_down     NATS stopped (teardown; a test may stop it to see the bus away)
#   nats_real_as <user> <nats args...>   the CLI as a user of this server, by hand

_TEST_NATS_HOME="${_TEST_NATS_HOME:-$HOME}"
TEST_NATS_SERVER=$(ls -d "$_TEST_NATS_HOME"/.local/share/anfs/tools/nats/v2*/nats-server 2>/dev/null | tail -n 1)
TEST_NATS_CLI=$(ls -d "$_TEST_NATS_HOME"/.local/share/anfs/tools/nats/v0*/nats 2>/dev/null | tail -n 1)

# a port on 127.0.0.1 nothing answers on now
_nats_real_port() {
  local p
  while :; do
    p=$(( 20000 + RANDOM % 40000 ))
    (exec 3<>"/dev/tcp/127.0.0.1/$p") 2>/dev/null || { echo "$p"; return; }
  done
}

nats_real_up() {
  [[ -x "$TEST_NATS_SERVER" && -x "$TEST_NATS_CLI" ]] || skip "no pinned nats-server and nats CLI on this machine (~/.local/share/anfs/tools/nats)"
  local repo lib i out
  repo="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  [[ -f "$repo/packages/nats/home/.local/lib/anfs.d/nats/bus.sh" ]] || repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
  lib="$repo/packages/nats/home/.local/lib/anfs.d/nats"
  TEST_NATS_PORT=$(_nats_real_port)
  mkdir -p "$HOME/.config/anfs/tools/nats"
  [[ -e "$HOME/.config/anfs/tools/nats/nats.env" ]] || ln -s "$repo/packages/nats/home/.config/anfs/tools/nats/nats.env" "$HOME/.config/anfs/tools/nats/nats.env"
  printf 'ANFS_NATS_PORT=%s\nANFS_NATS_HTTP_PORT=%s\n' "$TEST_NATS_PORT" "$(_nats_real_port)" > "$HOME/.config/anfs/tools/nats/nats.local.env"
  out=$(env -u ANFS_NATS_STATE_HOME -u ANFS_NATS_CONFIG_HOME bash -c "source '$repo/distro/lib/anfs/paths.sh'; source '$lib/bus.sh'; anfs_bus_paths; anfs_bus_nats_users && anfs_bus_nats_conf" 2>&1) ||
    { echo "$out"; return 1; }
  NS="${XDG_STATE_HOME:-$HOME/.local/state}/anfs/tools/nats"
  "$TEST_NATS_SERVER" -c "$NS/server.conf" 2>"$BATS_TEST_TMPDIR/nats-real.log" &
  TEST_NATS_PID=$!
  for i in $(seq 100); do
    (exec 3<>"/dev/tcp/127.0.0.1/$TEST_NATS_PORT") 2>/dev/null && break
    sleep 0.05
  done
  export _ANFS_NATS_KV="$TEST_NATS_CLI"
}

nats_real_down() {
  [[ -z "${TEST_NATS_PID:-}" ]] || { kill "$TEST_NATS_PID" 2>/dev/null; wait "$TEST_NATS_PID" 2>/dev/null; } || true
  TEST_NATS_PID=""
}

nats_real_as() {
  local u="$1"; shift
  NATS_URL="nats://127.0.0.1:$TEST_NATS_PORT" NATS_USER="$u" NATS_PASSWORD="$(cat "$NS/users/$u")" \
    "$TEST_NATS_CLI" --no-context --timeout=2s "$@" </dev/null
}
