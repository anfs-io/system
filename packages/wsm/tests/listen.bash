# What listen.bats and listen-idle.bats share: a space acme with a lease, holders (`sleep`
# processes), listeners in the background with their output, exit status and pid in files, events
# emitted into acme, the fake clock (lease.sh's ANFS_LEASE_NOW) and waits on a condition. PATH is
# the system's directories and the ones bash and yq are in.

load helper

listen_setup() {
  wsm_setup
  PATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v yq)"):/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH USER=tester TMPDIR="$BATS_TEST_TMPDIR"
  mksource acme >/dev/null
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  export ANFS_EVENTS=on
  SP="$WSM_SPACES_HOME/acme"
  L="$XDG_STATE_HOME/anfs/leases/acmeroot22"
  EVF="$XDG_STATE_HOME/anfs/events/acmeroot22"
  T="$BATS_TEST_TMPDIR"
  CLOCK="$T/clock"
  PIDS=()
  cd "$SP"
}

listen_teardown() {
  local p f
  for f in "$T"/l*.pid; do [[ -f "$f" ]] && PIDS+=("$(cat "$f")"); done
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null || true; done
  chmod -R u+w "$XDG_STATE_HOME" 2>/dev/null || true
}

holder() { sleep 1000 3>&- & HP=$!; PIDS+=("$HP"); }
# clock <epoch>: the fake clock, written whole (a reader never sees it empty)
clock() {
  printf '%s\n' "$1" > "$CLOCK.new" && mv -f "$CLOCK.new" "$CLOCK"
  export ANFS_TEST=1 ANFS_LEASE_NOW="@$CLOCK"
}
now() { cat "$CLOCK"; }
# claim [args]: a holder and its claim (C)
claim() { holder; C=$(wsm lease claim --pid "$HP" --session s1 "$@" coordinator); }
# listen <n> [args...]: wsm listen in the background; l<n>.out .err .rc .pid
listen() {
  local n="$1"
  shift
  ( "$WSM" listen "$@" > "$T/l$n.out" 2> "$T/l$n.err" 3>&- &
    echo $! > "$T/l$n.pid"
    rc=0; wait $! || rc=$?
    echo "$rc" > "$T/l$n.rc" ) 3>&- &
}
# until_ <seconds> <command...>: true once the command is, checked every 0.05 s
until_() {
  local n=$(( $1 * 20 )) i
  shift
  for (( i = 0; i < n; i++ )); do "$@" && return 0; sleep 0.05; done
  return 1
}
ended() { [[ -s "$T/l$1.rc" ]]; }
# not <command...>: fails the test when the command succeeds (a bare `! command` does so only as a
# test's last line: bash's errexit ignores a negated command)
not() { ! "$@"; }
listening() { grep -q "\"listener\":{\"pid\":$(cat "$T/l$1.pid" 2>/dev/null)," "$L/coordinator.json" 2>/dev/null; }
rc() { cat "$T/l$1.rc"; }
# The listener's rounds (events.sh's ANFS_EVENTS_TICKS: the count its tick writes; one listener at
# a time). a_round [n]: until a round that started after now is done (its lines read, its tick
# run), or listener n (1) has ended
ticks() { local n; n=$(cat "$T/ticks" 2>/dev/null) || true; echo "${n:-0}"; }
_round_done() { (( $(ticks) >= $1 )) || ended "$2"; }
a_round() { local n; n=$(ticks); until_ 5 _round_done $(( n + 2 )) "${1:-1}"; }
# emit [VAR=value...] <type> <subject> [k=v...]: an event in acme, by claude:91be03aa unless said
emit() {
  local -a vars=(ANFS_ACTOR=claude:91be03aa)
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  env "${vars[@]}" bash -c 'source "$HOME/.local/lib/anfs/paths.sh"; source "$ANFS_LIB_DIR/log.sh"
    source "$ANFS_LIB_DIR/events.sh"; anfs_emit --at "$1" "${@:2}"' _ "$SP" "$@"
}
month() { TZ=UTC printf '%(%Y-%m)T' -1; }
