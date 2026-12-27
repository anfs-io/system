# What coordinator.bats, listen.bats and listen-idle.bats share: agm and wsm from this checkout, a
# space acme (wsm's, installed from a test source: wsm's helper.bash) with a lease, holders (`sleep`
# processes), listeners (agm __listen) in the background with their output, exit status and pid in
# files, events emitted into acme, the fake clock (lease.sh's ANFS_LEASE_NOW) and waits on a
# condition. PATH is a bin of links (bash, yq, and wsm: agm calls wsm ls --json) first, then the
# system's directories, nothing else: no ppm, no session host, no harness.

load ../../wsm/tests/helper

# agm and wsm from this checkout (wsm_setup's WSM is the calling package's: set again), the bin
agm_setup() {
  wsm_setup
  unset "${!AGM_@}"
  WSM="$(cd "$BATS_TEST_DIRNAME/../../wsm/home/.local/bin" && pwd)/wsm"
  AGM="$(cd "$BATS_TEST_DIRNAME/../home/.local/bin" && pwd)/agm"
  local b="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$b"
  ln -s "$(command -v bash)" "$b/bash"
  ln -s "$(command -v yq)" "$b/yq"
  ln -s "$WSM" "$b/wsm"
  PATH="$b:/usr/bin:/bin:/usr/sbin:/sbin"
  export PATH USER=tester TMPDIR="$BATS_TEST_TMPDIR"
}

agm() { "$AGM" "$@"; }

listen_setup() {
  agm_setup
  mksource acme >/dev/null
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  export ANFS_EVENT_LOG=on
  SP="$SPACES/acme"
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
claim() { holder; C=$(agm coordinator claim --pid "$HP" --session s1 "$@"); }
# listen <n> [args...]: agm __listen in the background; l<n>.out .err .rc .pid
listen() {
  local n="$1"
  shift
  ( "$AGM" __listen "$@" > "$T/l$n.out" 2> "$T/l$n.err" 3>&- &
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
listening() { grep -q "\"listener\":{\"pid\":$(cat "$T/l$1.pid" 2>/dev/null)," "$L/coordinator.json" 2>/dev/null; }
rc() { cat "$T/l$1.rc"; }
# The listener's rounds (events.sh's ANFS_EVENT_TICKS: the count its tick writes; one listener at
# a time). a_round [n]: until a round that started after now is done (its lines read, its tick
# run), or listener n (1) has ended
ticks() { local n; n=$(cat "$T/ticks" 2>/dev/null) || true; echo "${n:-0}"; }
_round_done() { (( $(ticks) >= $1 )) || ended "$2"; }
a_round() { local n; n=$(ticks); until_ 5 _round_done $(( n + 2 )) "${1:-1}"; }
# emit [VAR=value...] <type> <subject> [k=v...]: an event in acme, by acme-agent:91be03aa unless said
emit() {
  local -a vars=(ANFS_ACTOR=acme-agent:91be03aa)
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  env "${vars[@]}" bash -c 'source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB_DIR/log.sh"
    source "$ANFS_LIB_DIR/events.sh"; anfs_event_log --at "$1" "${@:2}"' _ "$SP" "$@"
}
month() { TZ=UTC printf '%(%Y-%m)T' -1; }
