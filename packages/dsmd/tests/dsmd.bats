#!/usr/bin/env bats
# anfs/dsmd's hooks (install.sh, anfs-klmu0) and its row of anfs bus status: install_check says the
# program, the service's file, how it is loaded and the scope; post_install writes the service for
# ANFS_DSMD_BIN, `<dsmd> serve --socket <the register's socket>`, and loads it; with no program it writes
# none and succeeds, saying so; post_remove unloads and deletes it, its state, cache and socket; a
# reinstall only writes it again; machine.yml's dsmd.scope. A temp HOME with its XDG homes inside;
# launchctl and systemctl are stubs, found first on PATH (never this machine's services).
#   bats packages/dsmd/tests/dsmd.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_AGM_SANDBOX $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

load ../../core/tests/not

bats_require_minimum_version 1.5.0

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  # macOS has no runtime directory (the Linux tests give one)
  unset XDG_RUNTIME_DIR
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_RUNTIME_HOME ANFS_DSMD_BIN \
    ANFS_DSMD_STATE_HOME ANFS_DSMD_CACHE_HOME ANFS_DSMD_CONFIG_HOME ANFS_DSMD_DATA_HOME ANFS_LINGER
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_SERVICE_OS=macos STUB="$T/stub" _ANFS_LIB_DIR="$KERNEL/distro/lib/anfs"
  export ANFS_LIB="$_ANFS_LIB_DIR"
  mkdir -p "$HOME/.config/anfs/tools/dsmd" "$HOME/.local/bin" "$STUB/launchd" "$T/bin" "$T/run"
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  ln -s "$PKG/home/.config/anfs/tools/dsmd/dsmd.env" "$HOME/.config/anfs/tools/dsmd/dsmd.env"
  # launchctl: print answers $STUB/launchd/<label> (missing: not loaded, 113); every call logged
  cat > "$T/bin/launchctl" <<'STUB'
#!/usr/bin/env bash
echo "launchctl $*" >> "$STUB/svc.log"
if [[ "$1" == print ]]; then f="$STUB/launchd/${2##*/}"; [[ -f "$f" ]] || exit 113; cat "$f"; fi
exit 0
STUB
  # systemctl --user: show answers $STUB/systemd/<unit>, else inactive
  cat > "$T/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >> "$STUB/svc.log"
if [[ "$2" == show ]]; then f="$STUB/systemd/${@: -1}"; [[ -f "$f" ]] && cat "$f" || printf 'ActiveState=inactive\nMainPID=0\n'; fi
exit 0
STUB
  printf '#!/bin/sh\necho "loginctl $*" >> "$STUB/svc.log"\necho yes\n' > "$T/bin/loginctl"
  # a dsmd built from source: prints its argv
  printf '#!/bin/sh\necho "dsmd $*"\n' > "$T/dsmd"
  chmod +x "$T/bin/"* "$T/dsmd"
  export PATH="$T/bin:$PATH"
  # the fakes are the ones found
  [ "$(type -P launchctl)" = "$T/bin/launchctl" ] && [ "$(type -P systemctl)" = "$T/bin/systemctl" ] &&
    [ "$(type -P loginctl)" = "$T/bin/loginctl" ]
  PLIST="$HOME/Library/LaunchAgents/io.anfs.dsmd.plist"
  UNIT="$XDG_CONFIG_HOME/systemd/user/dsmd.service"
  STATE="$XDG_STATE_HOME/anfs/tools/dsmd"
}

# A hook of install.sh as ppm runs it: a subshell with it sourced, ppm's user_message, user_notice
# and ppm_fail given; the rest of the line is set first (keep_tracker=true: a reinstall)
hook() {
  local h="$1"; shift
  bash -c 'for v in "${@:3}"; do declare "$v"; done
           user_message() { printf "message: %s\n" "$*"; }
           user_notice() { printf "notice: %s\n" "$*"; }
           ppm_fail() { printf "fail: %s\n" "$*"; return 1; }
           source "$1/install.sh"; "$2"' _ "$PKG" "$h" "$@"
}

called() { [ -f "$STUB/svc.log" ] && grep -q -- "$1" "$STUB/svc.log"; }

@test "install -n (install_check): the program, the service's file and socket, how it is loaded, the scope; nothing done" {
  ANFS_DSMD_BIN="$T/dsmd" run hook install_check </dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "dsmd: $T/dsmd (source)" ]
  [ "${lines[1]}" = "its service ~/Library/LaunchAgents/io.anfs.dsmd.plist: serve --socket ~/.local/state/anfs/sockets/dsmd.sock" ]
  [ "${lines[2]}" = "loaded: launchctl bootstrap gui/$(id -u) (io.anfs.dsmd, KeepAlive)" ]
  [ "${lines[3]}" = "reads see the stores of: organisation (machine.yml's dsmd.scope)" ]
  [ "${#lines[@]}" -eq 4 ]
  [ ! -e "$PLIST" ] && not called launchctl
  # Linux: the unit, systemctl, the runtime directory's socket
  XDG_RUNTIME_DIR="$T/run" _ANFS_SERVICE_OS=linux ANFS_DSMD_BIN="$T/dsmd" run hook install_check </dev/null
  [ "${lines[1]}" = "its service ~/.config/systemd/user/dsmd.service: serve --socket $T/run/anfs/sockets/dsmd.sock" ]
  [ "${lines[2]}" = "loaded: systemctl --user enable dsmd.service and restart it (Restart=on-failure)" ]
  # no program: no service
  run hook install_check </dev/null
  [ "$output" = "dsmd: no release pinned and no ANFS_DSMD_BIN: no service written (the reads run the tools)" ]
  ANFS_DSMD_BIN="$T/nope" run hook install_check </dev/null
  [ "$output" = "dsmd: ANFS_DSMD_BIN=$T/nope is not an executable file: the install fails" ]
}

@test "install (macOS): the agent for ANFS_DSMD_BIN, --socket the register's path, KeepAlive, loaded; remove: unloaded, its files gone" {
  printf 'ANFS_DSMD_BIN=%s\n' "$T/dsmd" > "$HOME/.config/anfs/tools/dsmd/dsmd.local.env"
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"message: dsmd answers the store engine's reads on ~/.local/state/anfs/sockets/dsmd.sock (source); reads see the stores of: organisation"* ]] || { echo "$output"; false; }
  [ -f "$PLIST" ]
  [ "$(grep -A5 ProgramArguments "$PLIST" | grep -o '<string>[^<]*</string>' | tr '\n' ' ')" = \
    "<string>$T/dsmd</string> <string>serve</string> <string>--socket</string> <string>$HOME/.local/state/anfs/sockets/dsmd.sock</string> " ]
  grep -q '<key>KeepAlive</key><true/>' "$PLIST"
  grep -q '<key>ThrottleInterval</key><integer>10</integer>' "$PLIST"
  grep -q "<string>$STATE/dsmd.log</string>" "$PLIST"
  [ "$(stat -f %Lp "$STATE" 2>/dev/null || stat -c %a "$STATE")" = 700 ]
  called "launchctl bootstrap gui/$(id -u) $PLIST"
  # the socket's file is the one dsm's package.yml names (meta.served_by)
  [ "$(yq -r '.meta.served_by.dsmd.socket' "$KERNEL/packages/dsm/package.yml")" = dsmd.sock ]
  # a reinstall: remove changes nothing, install writes it again
  : > "$STUB/svc.log"
  run hook post_remove keep_tracker=true </dev/null
  [ "$status" -eq 0 ] && [ -f "$PLIST" ] && [ -d "$STATE" ]
  not called bootout
  # remove: unloaded, the agent, its state, cache and socket gone
  mkdir -p "$HOME/.local/state/anfs/sockets" "$XDG_CACHE_HOME/anfs/tools/dsmd"
  : > "$HOME/.local/state/anfs/sockets/dsmd.sock"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  called "launchctl bootout gui/$(id -u)/io.anfs.dsmd"
  [ ! -e "$PLIST" ] && [ ! -e "$STATE" ] && [ ! -e "$XDG_CACHE_HOME/anfs/tools/dsmd" ]
  [ ! -e "$HOME/.local/state/anfs/sockets/dsmd.sock" ]
}

@test "install (Linux): the user unit, Restart=on-failure, RestartSec=5, enabled and restarted; remove disables it" {
  export _ANFS_SERVICE_OS=linux ANFS_DSMD_BIN="$T/dsmd" XDG_RUNTIME_DIR="$T/run"
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [ -f "$UNIT" ]
  grep -qx "ExecStart=$T/dsmd serve --socket $T/run/anfs/sockets/dsmd.sock" "$UNIT"
  grep -qx 'Restart=on-failure' "$UNIT" && grep -qx 'RestartSec=5' "$UNIT"
  called "systemctl --user enable dsmd.service" || called "systemctl enable dsmd.service"
  called "restart dsmd.service"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  called "disable --now dsmd.service"
  [ ! -e "$UNIT" ]
}

@test "no program: no service written, success, said; a ANFS_DSMD_BIN that is no program fails the install" {
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == "message: dsmd not started: no dsmd release is pinned yet and ANFS_DSMD_BIN is not set"*"until it runs, the reads run the tools" ]] || { echo "$output"; false; }
  [ ! -e "$PLIST" ]
  not called launchctl
  ANFS_DSMD_BIN="$T/nope" run hook post_install </dev/null
  [ "$status" -ne 0 ]
  [ "$output" = "fail: ANFS_DSMD_BIN=$T/nope is not an executable file" ]
  [ ! -e "$PLIST" ]
  # remove with nothing installed changes nothing
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  not called launchctl
}

@test "the scope: machine.yml's dsmd.scope, organisation when unset; another value warned, read as organisation" {
  for s in host organisation space; do
    printf 'organizations: {}\ndsmd: {scope: %s}\n' "$s" > "$HOME/.config/anfs/machine.yml"
    ANFS_DSMD_BIN="$T/dsmd" run hook install_check </dev/null
    [ "${lines[3]}" = "reads see the stores of: $s (machine.yml's dsmd.scope)" ]
  done
  printf 'organizations: {}\ndsmd: {scope: world}\n' > "$HOME/.config/anfs/machine.yml"
  ANFS_DSMD_BIN="$T/dsmd" run hook install_check </dev/null
  [ "${lines[3]}" = "machine.yml's dsmd.scope is 'world', not host, organisation or space: dsmd reads it as organisation" ]
  ANFS_DSMD_BIN="$T/dsmd" run --separate-stderr hook post_install </dev/null
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"dsmd.scope is 'world'"* ]] || { echo "$stderr"; false; }
}

@test "dsm's served_by: the methods dsmd answers are dsm's own reads, each in its schema; the stores' reads say x-anfs-cache" {
  local dsm="$KERNEL/packages/dsm"
  [ "$(yq -r '.meta.served_by | keys | join(" ")' "$dsm/package.yml")" = dsmd ]
  want=$(yq -o json -I0 '.meta.served_by.dsmd.methods | sort' "$dsm/package.yml")
  [ "$want" = '["dsm.question.list","dsm.record.list","dsm.record.resolve","dsm.record.show","dsm.store.list","dsm.store.show"]' ]
  schema=$("$dsm/home/.local/bin/dsm" __schema </dev/null)
  # each a method of dsm's, a read (anfsd forwards only what its grant lets a read run)
  [ "$(jq -c --argjson w "$want" '[.methods[] | select(.name as $n | $w | index($n)) | [.name, .["x-anfs-grant"]]] | sort' <<< "$schema")" = \
    '[["dsm.question.list","read"],["dsm.record.list","read"],["dsm.record.resolve","read"],["dsm.record.show","read"],["dsm.store.list","read"],["dsm.store.show","read"]]' ]
  # the reads of a store's records kept by its version (cli_cmd --cache store)
  [ "$(jq -c '[.methods[] | select(.["x-anfs-cache"] == "store") | .name] | sort' <<< "$schema")" = \
    '["dsm.count","dsm.question.list","dsm.record.list","dsm.record.resolve","dsm.record.show"]' ]
}

# anfs bus status, its dsmd row (anfs/anfsd's anfs-bus, which names the service install.sh writes):
# only the dsmd group read
bus() {
  mkdir -p "$HOME/.local/lib/anfs.d" "$HOME/.config/anfs/tools/nats" "$HOME/.config/anfs/tools/anfsd"
  ln -sfn "$KERNEL/packages/nats/home/.local/lib/anfs.d/nats" "$HOME/.local/lib/anfs.d/nats"
  ln -sfn "$KERNEL/packages/nats/home/.config/anfs/tools/nats/nats.env" "$HOME/.config/anfs/tools/nats/nats.env"
  ln -sfn "$KERNEL/packages/anfsd/home/.config/anfs/tools/anfsd/anfsd.env" "$HOME/.config/anfs/tools/anfsd/anfsd.env"
  _ANFS_TABLE=tsv "$KERNEL/packages/anfsd/home/.local/bin/anfs-bus" status dsmd </dev/null
}

@test "anfs bus status dsmd: no row without anfs/dsmd; off, stopped, ok with its socket, fail without; nothing started" {
  run bus
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  # anfs/dsmd installed (ppm's record), no service
  mkdir -p "$XDG_STATE_HOME/anfs/tools/ppm/installed/anfs"
  printf 'version: 0.52.0\nfiles: []\n' > "$XDG_STATE_HOME/anfs/tools/ppm/installed/anfs/dsmd.yml"
  run bus
  [ "$status" -eq 0 ]
  [ "$output" = "dsmd	off	no service: the install had no program (anfs/dsmd's README); the reads run the tools" ]
  ANFS_DSMD_BIN="$T/dsmd" hook post_install </dev/null >/dev/null
  : > "$STUB/svc.log"
  run bus
  [ "$status" -eq 0 ]
  [ "$output" = "dsmd	stopped	the reads run the tools (ppm install -r anfs/dsmd)" ]
  # running, its socket there (a real one: -S)
  printf 'state = running\n\tpid = 4242\n' > "$STUB/launchd/io.anfs.dsmd"
  run bus
  [ "$status" -eq 1 ]
  [ "$output" = "dsmd	fail	pid 4242, no socket at ~/.local/state/anfs/sockets/dsmd.sock (its log: anfs/dsmd's README)" ]
  mkdir -p "$HOME/.local/state/anfs/sockets"
  # the register's root moved into the test's directory: a path short enough for a socket (104 bytes)
  local s="$T/s"; mkdir -p "$s"
  perl -MIO::Socket::UNIX -e 'IO::Socket::UNIX->new(Type => SOCK_STREAM(), Local => $ARGV[0], Listen => 1) or die "$!"' "$s/dsmd.sock"
  ANFS_RUNTIME_SOCKETS_HOME="$s" run bus
  [ "$status" -eq 0 ]
  [ "$output" = "dsmd	ok	pid 4242, socket $s/dsmd.sock" ]
  # it only asked: no bootstrap, no kickstart, no bootout
  not grep -qE 'bootstrap|kickstart|bootout|enable|restart' "$STUB/svc.log"
}

# dsm's bench/dsmd (bench/run's dsmd set, dsm's and wim's): a fake dsmd whose serve listens on the
# socket it is given (its pid written) and whose call logs its method and params; one store of a
# bench/scale's shape (<n>/env.sh, <n>/home/syn/docs, <n>/home/syn/code)
bench_store() {
  local d="$T/fx/$1"
  mkdir -p "$d/home/syn/docs/.anfs" "$d/home/.local/state"
  printf 'syn0store1\n' > "$d/home/syn/docs/.anfs/id"
  git init -q -b main "$d/home/syn/code"
  git -C "$d/home/syn/code" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
  git -C "$d/home/syn/code" branch syn-ab12-wip
  printf 'export HOME=%q XDG_STATE_HOME=%q PATH=%q\n' "$d/home" "$d/home/.local/state" "$PATH" > "$d/env.sh"
}

@test "bench/dsmd: skipped without ANFS_DSMD_BIN; each read one dsmd call, a row each; its dsmd stopped (its pid) after each size" {
  local b="$KERNEL/packages/dsm/bench/dsmd"
  bench_store 5
  run --separate-stderr "$b" -d "$T/fx" </dev/null
  [ "$status" -eq 0 ] && [ "$output" = "" ]
  [[ "$stderr" == "dsmd: skipped: no ANFS_DSMD_BIN"* ]]
  run "$b" -d "$T/fx" --reads nope </dev/null
  [ "$status" -eq 64 ]
  cat > "$T/fake-dsmd" <<SH
#!/usr/bin/env bash
case "\$1" in
  serve) echo \$\$ >> "$T/pids"
    exec perl -MIO::Socket::UNIX -e 'IO::Socket::UNIX->new(Type => SOCK_STREAM(), Local => \$ARGV[0], Listen => 1) or die "\$!"; sleep 1 while 1' "\$3" ;;
  call) shift 3; echo "\$*" >> "$T/calls"; echo '[]' ;;
esac
SH
  chmod +x "$T/fake-dsmd"
  mkdir -p "$T/t"
  TMPDIR="$T/t" ANFS_DSMD_BIN="$T/fake-dsmd" run --separate-stderr "$b" -d "$T/fx" -r 2 \
    --reads load,list,view.wim.id </dev/null
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(cut -f1,2 <<< "$output" | paste -sd' ' -)" = "dsmd load	5 dsmd list	5 dsmd view.wim.id	5" ]
  [ "$(cut -f3 <<< "$output" | grep -c '^[0-9][0-9]*$')" -eq 3 ]
  # load: a dsmd for each run; the others: one untimed call, then the runs
  [ "$(wc -l < "$T/pids")" -eq 2 ]
  [ "$(grep -c '^dsm.record.list {"store":"syn0store1"}$' "$T/calls")" -eq 5 ]
  grep -qx 'dsm.record.list {"store":"syn0store1","view":"wim","where":\["id=syn-ab12"\]}' "$T/calls"
  # wim's view declared in the store's state, as ppm declares it
  [[ "$(cat "$T/fx/5/home/.local/state/anfs/declared/dsm.view")" == "anfs/wim	$KERNEL/packages/wim	"* ]]
  # every dsmd stopped, its socket's directory gone
  while read -r p; do not kill -0 "$p" 2>/dev/null; done < "$T/pids"
  [ -z "$(ls -A "$T/t")" ]
}
