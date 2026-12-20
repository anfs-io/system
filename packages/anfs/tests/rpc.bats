#!/usr/bin/env bats
# anfs rpc (units/toolkit-api/01-rpc): the toolkit's API as a filter, JSON lines in and out. The
# real anfs in a temp $HOME; ppm is a stub built like a real tool (log.sh, cli.sh), in
# $ANFS_BIN_DIR. Requests are piped in; nothing here touches a real tool.
# Run: bats packages/anfs/tests/rpc.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL "${!CLAUDE@}"  # nor a run's (anfsd) or Claude Code's

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/packages/anfs/home/.local/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  ANFS="$BIN/anfs"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools"
  ln -s "$LIB" "$HOME/.local/lib/anfs"
  ln -s "$REPO/packages/anfs/home/.local/bin/anfs" "$ANFS"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON ANFS_STATE_HOME
  unset ANFS_RPC ANFS_RPC_TIMEOUT SUDO_ASKPASS
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1
  printf '# Your anfs sources\n' > "$HOME/.config/anfs/user.list"
  : > "$HOME/.config/anfs/system.list"
  ARGS="$BATS_TEST_TMPDIR/args"

  # ppm, as the real tools are built: every command the tests need
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=ppm CLI_VERSION=0.2.5
cli_cmd list "Packages" --alias ls
cli_cmd path "A path" --arg "package"
cli_cmd show "Its arguments, one per line" --arg "what..."
cli_cmd install "Records its argv" --opt "-y --yes: Do not ask" --arg "what..."
cli_cmd remove "Asks first" --opt "-y --yes: Do not ask" --arg "what"
cli_cmd fail "Fails"
cli_cmd hang "Hangs"
cli_cmd noisy "Out and err"
cli_cmd act "An action on the helpers" --opt "-y --yes: Do not ask" --arg "what..."
cli_cmd quiet "Prints nothing"
cli_cmd validate "A read that says what it did"
cmd_list() {
  # RPC_TEST_BIG: a large answer (chorus's list), after a blank line, past any pipe's buffer
  if [[ -n "\${RPC_TEST_BIG:-}" ]] && anfs_json_on; then
    printf '\n  ['; local i; for ((i = 0; i < 3000; i++)); do printf '{"name":"core/p%05d","pad":"%0100d"},' "\$i" 0; done
    printf '{"name":"last"}]\n'; return
  fi
  if anfs_json_on; then echo '[{"name":"core/a b","v":1}]'; else echo "core/a b 1"; fi; }
cmd_path() { echo "/x/\$1"; }
cmd_show() { printf '<%s>\n' "\$@"; }
cmd_install() { printf '%s\n' "\$@" > "$ARGS"; echo installed; }
cmd_remove() { anfs_confirm "remove deletes \$1" "Remove?"; echo "removed \$1"; }
cmd_fail() { echo "first" >&2; echo "the last line" >&2; exit 3; }
# A grandchild, as a tool's \$(yq ...) on a hung mount: the timeout must reach past the tool's children
cmd_hang() { local x; x=\$(bash -c 'echo \$\$ > "\$1"; exec sleep 30' - "$BATS_TEST_TMPDIR/hang.pid"; true); }
cmd_noisy() { echo one; echo two >&2; echo three; }
cmd_act() { anfs_note "starting"; for w; do anfs_item "\$w" installed; done; anfs_summary "Installed \$# things"; anfs_next "ppm show \$1"; echo "text on stderr" >&2; }
cmd_quiet() { :; }
cmd_validate() { anfs_info "No services to validate"; anfs_next "anfs src list"; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/ppm"
}

teardown() {
  [[ ! -f "$BATS_TEST_TMPDIR/hang.pid" ]] || kill "$(cat "$BATS_TEST_TMPDIR/hang.pid")" 2>/dev/null || true
}

rpc() { "$ANFS" rpc "$@"; }

@test "a read: data is the tool's --json output, parsed" {
  run rpc <<<'{"run":["ppm","list"]}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"exit":0,"data":[{"name":"core/a b","v":1}]}' ]
}

@test "a large read is answered (no SIGPIPE on the first character's read)" {
  RPC_TEST_BIG=1 run rpc <<<'{"run":["ppm","list"]}'
  [ "$status" -eq 0 ] || { echo "$output" | head -c 300; return 1; }
  [[ "$output" == '{"exit":0,"data":[{"name":"core/p00000",'* ]]
  [[ "$output" == *'{"name":"last"}]}' ]]
}

@test "a non-JSON answer is out" {
  run rpc <<<'{"run":["ppm","path","core/x"]}'
  [ "$output" = '{"exit":0,"out":"/x/core/x"}' ]
}

@test "through anfs: anfs package list is ppm list, a read" {
  run rpc <<<'{"run":["anfs","package","list"]}'
  [ "$output" = '{"exit":0,"data":[{"name":"core/a b","v":1}]}' ]
}

@test "version: anfs's, the release's (core's releases/anfs/release.yml; null without one) and each installed tool's" {
  run rpc <<<'{"version":true}'
  [[ "$output" =~ ^\{\"anfs\":\"[0-9a-z.-]+\",\"release\":null,\"tools\":\{\"ppm\":\"0.2.5\"\}\}$ ]]
  mkdir -p "$HOME/.local/share/anfs/sources/core/releases/anfs"
  printf '# the release\nversion: 0.51.0-dev.3\n' > "$HOME/.local/share/anfs/sources/core/releases/anfs/release.yml"
  printf '#!/bin/sh\necho v0.50.0\n' > "$BIN/anfsd"; chmod +x "$BIN/anfsd"
  run rpc <<<'{"version":true}'
  [[ "$output" =~ ^\{\"anfs\":\"[0-9a-z.-]+\",\"release\":\"0.51.0-dev.3\",\"tools\":\{\"ppm\":\"0.2.5\",\"anfsd\":\"v0.50.0\"\}\}$ ]]
}

@test "refused: not a toolkit tool, a path, implode, rpc; each answer is an error and the next line works" {
  run rpc <<'EOF'
{"run":["bash","-c","echo hi"]}
{"run":["../x"]}
{"run":["/usr/bin/env","ppm"]}
{"run":["pvm","list"]}
{"run":["anfs","implode","-y"]}
{"run":["ppm","implode"]}
{"run":["anfs","rpc"]}
{"run":["ppm","path","ok"]}
EOF
  [ "${#lines[@]}" -eq 8 ]
  for i in 0 1 2 3; do [[ "${lines[i]}" == '{"error":"not a toolkit tool: '* ]]; done
  [ "${lines[4]}" = '{"error":"refused: implode"}' ]
  [ "${lines[5]}" = '{"error":"refused: implode"}' ]
  [ "${lines[6]}" = '{"error":"refused: anfs rpc"}' ]
  [ "${lines[7]}" = '{"exit":0,"out":"/x/ok"}' ]
}

@test "a write under --grant read (the default) is refused; under write it runs" {
  run rpc <<<'{"run":["ppm","install","a"]}'
  [ "$output" = '{"error":"refused: a write request (install) under --grant read"}' ]
  [ ! -f "$ARGS" ]
  run rpc --grant write <<<'{"run":["ppm","install","a"]}'
  [ "$output" = '{"exit":0,"out":"installed"}' ]
  run "$ANFS" rpc --grant root </dev/null
  [ "$status" -eq 64 ]
}

@test "malformed requests answer error and the connection stays open" {
  run rpc <<'EOF'
not json
[1,2]
{"run":"ppm list"}
{"run":[]}
{"run":["ppm",1]}
{"nothing":true}

{"run":["ppm","path","still"]}
EOF
  [ "${#lines[@]}" -eq 7 ]
  [ "${lines[0]}" = '{"error":"not a JSON request"}' ]
  for i in 1 2 3 4 5; do [[ "${lines[i]}" == '{"error":'* ]]; done
  [ "${lines[6]}" = '{"exit":0,"out":"/x/still"}' ]
}

@test "no shell: \$(...), ; and spaces reach the tool unchanged" {
  run rpc <<<'{"run":["ppm","show","$(touch /tmp/rpc-pwned)","a; b","two  spaces","\"q\""]}'
  [ "$output" = '{"exit":0,"out":"<$(touch /tmp/rpc-pwned)>\n<a; b>\n<two  spaces>\n<\"q\">"}' ]
  [ ! -e /tmp/rpc-pwned ]
}

@test "yes adds -y, before a --" {
  run rpc --grant write <<<'{"run":["ppm","install","a","--","b"],"yes":true}'
  [ "$output" = '{"exit":0,"out":"installed"}' ]
  # -y before the --, so it is an option and not an argument
  [ "$(cat "$ARGS")" = $'a\nb' ]
  run rpc --grant write <<<'{"run":["ppm","remove","x"],"yes":true}'
  [ "$output" = '{"exit":0,"out":"removed x"}' ]
}

@test "a confirm without yes exits 77: needs terminal, with the command" {
  run rpc --grant write <<<'{"run":["ppm","remove","x"]}'
  [ "$output" = '{"exit":77,"needs":"terminal","command":["ppm","remove","x"],"error":"ppm: remove deletes x; pass -y to confirm without a terminal"}' ]
}

@test "a failed run: its exit and the last stderr line" {
  run rpc --grant write <<<'{"run":["ppm","fail"]}'
  [ "$output" = '{"exit":3,"error":"the last line"}' ]
}

@test "stream: a line per line of stdout and stderr, then the exit" {
  run rpc --grant write <<<'{"run":["ppm","noisy"],"stream":true}'
  [ "${#lines[@]}" -eq 4 ]
  [ "${lines[3]}" = '{"exit":0}' ]
  [[ " ${lines[*]:0:3} " == *'{"out":"one"}'* && " ${lines[*]:0:3} " == *'{"out":"two"}'* ]]
  [[ "${lines[*]}" == *'{"out":"one"}'*'{"out":"three"}'* ]]
}

# <pid> is gone within 5 s, or a zombie not reaped yet (kill -0 succeeds on one): a bounded poll,
# not a fixed sleep, so a loaded machine is not a failure
gone() {
  local i st
  for i in $(seq 50); do
    st=$(ps -o stat= -p "$1" 2>/dev/null) || return 0
    [[ -n "$st" && "$st" != Z* ]] || return 0
    sleep 0.1
  done
  return 1
}

@test "the timeout kills a run that hangs, and everything under it" {
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<'{"run":["ppm","hang"]}'
  [ "$output" = '{"exit":124,"error":"timed out after 1s","command":["ppm","hang"]}' ]
  gone "$(cat "$BATS_TEST_TMPDIR/hang.pid")"
}

@test "watch is gone (agents/03: the ui reads the bus): an unknown request, and the next is answered" {
  run rpc <<<'{"watch":true}
{"version":true}'
  [ "${lines[0]}" = '{"error":"unknown request (run, detach, detached or version)"}' ]
  [[ "${lines[1]}" == '{"anfs":'* ]]
}

@test "a read is not an event: reads run with ANFS_LOG=off" {
  unset ANFS_LOG
  rpc <<<'{"run":["ppm","list"]}' >/dev/null
  not grep -q 'ppm\[' "$HOME/.local/state/anfs/anfs.log"
  rpc --grant write <<<'{"run":["ppm","install","a"]}' >/dev/null
  grep -q 'ppm\[[0-9]*\] end: [0-9]*-[0-9]* 0$' "$HOME/.local/state/anfs/anfs.log"
}

@test "sudo that cannot run unattended exits 77 (ppm's _system_sudo)" {
  local stub="$BATS_TEST_TMPDIR/tools/sudo"
  printf '#!/bin/sh\necho called >> "%s"\nexit 1\n' "$BATS_TEST_TMPDIR/sudo.log" > "$stub"
  chmod +x "$stub"
  # under rpc there is no terminal, whatever the parent has
  ANFS_RPC=1 run bash -c 'ppm_fail() { echo "ERROR: $*" >&2; }; source "$1"; _system_sudo "pkg"; echo after' _ \
    "$REPO/packages/ppm/home/.local/lib/ppm/platform.sh" </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"needs sudo: run it in a terminal, or set SUDO_ASKPASS"* ]]
  [[ "$output" != *after* ]]
  # only sudo -n was tried: no prompt
  [ "$(grep -c called "$BATS_TEST_TMPDIR/sudo.log")" -eq 1 ]
}

# --- the token (plan 02): the listener's TCP mode, driven directly, no listener -------------------

tokens() {
  local d="$HOME/.local/state/anfs/rpc"
  mkdir -p "$d"
  echo rtok > "$d/token.read"
  echo wtok > "$d/token.write"
}

@test "--token: no token line, a wrong one or a malformed one: unauthorized, closed, nothing run" {
  tokens
  run -1 rpc --token <<<'{"run":["ppm","install","a"]}'
  [ "$output" = '{"error":"unauthorized: the first line is {\"token\":\"...\"}"}' ]
  run -1 rpc --token <<<'{"token":"nope"}
{"run":["ppm","path","x"]}'
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == '{"error":"unauthorized'* ]]
  run -1 rpc --token <<<'{"token":"rtok","run":["ppm","path","x"]}'
  [[ "$output" == '{"error":"unauthorized'* ]]
  run -1 rpc --token <<<'{"token":""}'
  [[ "$output" == '{"error":"unauthorized'* ]]
  [ ! -f "$ARGS" ]
}

@test "--token: no tokens on disk: nothing opens" {
  run -1 rpc --token <<<'{"token":""}
{"version":true}'
  [[ "$output" == '{"error":"unauthorized'* ]]
}

@test "--token: the read token is the read grant, the write token the write grant (whatever --grant says)" {
  tokens
  run rpc --token --grant write <<<'{"token":"rtok"}
{"run":["ppm","path","x"]}
{"run":["ppm","install","a"]}'
  [ "${lines[0]}" = '{"exit":0,"out":"/x/x"}' ]
  [ "${lines[1]}" = '{"error":"refused: a write request (install) under --grant read"}' ]
  run rpc --token <<<'{"token":"wtok"}
{"run":["ppm","install","a"]}'
  [ "$output" = '{"exit":0,"out":"installed"}' ]
}

@test "without --token (a unix socket) a first token line is read and ignored" {
  run rpc <<<'{"token":"anything"}
{"run":["ppm","path","x"]}'
  [ "$output" = '{"exit":0,"out":"/x/x"}' ]
  # only the first line: a later one is a request, and not one rpc knows
  run rpc <<<'{"run":["ppm","path","x"]}
{"token":"anything"}'
  [ "${lines[1]}" = '{"error":"unknown request (run, detach, detached or version)"}' ]
}

@test "a group's list is a read: wsm skill list (skill is a group), not a write" {
  cat > "$BIN/wsm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=wsm CLI_VERSION=0.7.0
cli_group skill "Skills"
cli_cmd "skill list" "Skills" --alias ls
cli_cmd "skill install" "Install"
cmd_skill_list() { echo '[{"skill":"acme/tech/x","status":"ok"}]'; }
cmd_skill_install() { echo installed; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/wsm"
  run rpc <<<'{"run":["wsm","skill","list"]}'
  [ "$output" = '{"exit":0,"data":[{"skill":"acme/tech/x","status":"ok"}]}' ]
  run rpc <<<'{"run":["anfs","space","skill","ls"]}'
  [ "$output" = '{"exit":0,"data":[{"skill":"acme/tech/x","status":"ok"}]}' ]
  run rpc <<<'{"run":["wsm","skill","install"]}'
  [[ "$output" == *'refused: a write request (install) under --grant read'* ]]
}

@test "wsm lease list is a read (lease is a group: the ui's coordinators); claim is a write" {
  cat > "$BIN/wsm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=wsm CLI_VERSION=0.13.0
cli_group lease "Leases"
cli_cmd "lease list" "Leases" --alias ls
cli_cmd "lease claim" "Claim" --arg "role"
cmd_lease_list() { echo '[{"space":"anfs-dev","id":"abcde23456","role":"coordinator","holder":"claude:5a52b1c0","status":"listening"}]'; }
cmd_lease_claim() { echo claimed; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/wsm"
  run rpc <<<'{"run":["wsm","lease","ls"]}'
  [ "$output" = '{"exit":0,"data":[{"space":"anfs-dev","id":"abcde23456","role":"coordinator","holder":"claude:5a52b1c0","status":"listening"}]}' ]
  run rpc <<<'{"run":["wsm","lease","claim","coordinator"]}'
  [[ "$output" == *'refused: a write request (claim) under --grant read'* ]]
}

@test "anfs bus: status and logs without -f are reads; logs -f, start and nats are writes" {
  cat > "$BIN/anfs-bus" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL="anfs bus"
cli_cmd status "Status"
cli_cmd logs "Logs" --opt "-f --follow: Follow"
cli_cmd start "Start"
cli_cmd nats "nats" --passthrough --arg "args..."
cmd_status() { echo '[{"service":"nats","status":"ok","detail":"x"}]'; }
cmd_logs() { echo "a log line"; }
cmd_start() { echo started; }
cmd_nats() { echo nats; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/anfs-bus"
  run rpc <<<'{"run":["anfs","bus","status"]}'
  [ "$output" = '{"exit":0,"data":[{"service":"nats","status":"ok","detail":"x"}]}' ]
  run rpc <<<'{"run":["anfs","bus","logs"]}'
  [ "$output" = '{"exit":0,"out":"a log line"}' ]
  for w in '"logs","-f"' '"logs","--follow"' '"start"' '"nats","--","stream","ls"'; do
    run rpc <<<"{\"run\":[\"anfs\",\"bus\",$w]}"
    [[ "$output" == *'refused: a write request ('*') under --grant read'* ]] || { echo "$w: $output"; false; }
  done
}

# --- units/cli/09: actions answer with their JSON Lines --------------------------------------

@test "an action gets --json: data is the array of its JSON lines; text is still out; nothing printed is []" {
  run rpc --grant write <<<'{"run":["ppm","act","a","b"]}'
  [ "$output" = '{"exit":0,"data":[{"note":"starting"},{"item":"a","status":"installed","detail":null},{"item":"b","status":"installed","detail":null},{"summary":"Installed 2 things","counts":{"installed":2},"exit":0},{"next":"ppm show a"}]}' ]
  run rpc --grant write <<<'{"run":["ppm","install","a"]}'
  [ "$output" = '{"exit":0,"out":"installed"}' ]
  [ "$(cat "$ARGS")" = a ]
  run rpc --grant write <<<'{"run":["ppm","quiet"]}'
  [ "$output" = '{"exit":0,"data":[]}' ]
}

@test "stream: an action's JSON lines are {\"data\":...}, its text {\"out\":...}; a read's stream stays text" {
  run rpc --grant write <<<'{"run":["ppm","act","a"],"stream":true}'
  [ "${lines[0]}" = '{"data":{"note":"starting"}}' ]
  [ "${lines[1]}" = '{"data":{"item":"a","status":"installed","detail":null}}' ]
  [[ " ${lines[*]} " == *' {"out":"text on stderr"} '* ]]
  [[ " ${lines[*]} " == *' {"data":{"summary":"Installed 1 things","counts":{"installed":1},"exit":0}} {"data":{"next":"ppm show a"}} '* ]]
  [ "${lines[${#lines[@]}-1]}" = '{"exit":0}' ]
  run rpc <<<'{"run":["ppm","list"],"stream":true}'
  [ "$output" = $'{"out":"core/a b 1"}\n{"exit":0}' ]
}

@test "a read whose --json is JSON Lines (it says what it did): data is the array of them" {
  run rpc <<<'{"run":["ppm","validate"]}'
  [ "$output" = '{"exit":0,"data":[{"info":"No services to validate"},{"next":"anfs src list"}]}' ]
}

@test "a 77 names the request's command, without the --json the API added" {
  run rpc --grant write <<<'{"run":["ppm","remove","x"],"stream":true}'
  [ "${lines[${#lines[@]}-1]}" = '{"exit":77,"needs":"terminal","command":["ppm","remove","x"]}' ]
}

# anfs-zpilh: the ui's Restart (pcm down ui, then pcm up ui) stops the container that asked
detached_wait() {
  local i
  for (( i = 0; i < 100; i++ )); do
    run rpc <<<"{\"detached\":\"$1\"}"
    [[ "$output" == *'"status":"running"'* ]] || return 0
    sleep 0.1
  done
  return 1
}

@test "detach: answered at once; the runs go on in order, with -y, outside the request; detached says how it went" {
  unset INVOCATION_ID
  run rpc --grant write <<<'{"detach":[["ppm","install","a"],["ppm","show","b"]],"name":"t1","yes":true}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"exit":0,"detached":"t1"}' ]
  detached_wait t1
  [[ "$output" == '{"detached":"t1","status":"ok","exit":0,"ended":'*'}' ]]
  [ "$(cat "$ARGS")" = a ]
  dir="$HOME/.local/state/anfs/rpc/detached/t1"
  grep -qx '$ ppm install a -y' "$dir/log"
  grep -qx '<b>' "$dir/log"
}

@test "detach: a failure stops the rest, and says which command and its last stderr line" {
  unset INVOCATION_ID
  run rpc --grant write <<<'{"detach":[["ppm","fail"],["ppm","install","never"]],"name":"t2"}'
  [ "$output" = '{"exit":0,"detached":"t2"}' ]
  detached_wait t2
  [[ "$output" == '{"detached":"t2","status":"failed","exit":3,"ended":'*',"command":["ppm","fail"],"error":"the last line"}' ]]
  [ ! -f "$ARGS" ]
}

@test "detach: the runner outlives its request (own process group) and one of a name runs at a time" {
  unset INVOCATION_ID
  cat > "$BIN/pcm" <<SH
#!/usr/bin/env bash
echo "\$\$" > "$BATS_TEST_TMPDIR/pcm.pid"
sleep 2
echo done
SH
  chmod +x "$BIN/pcm"
  run rpc --grant write <<<'{"detach":[["pcm","down","ui"]],"name":"t3"}'
  [ "$output" = '{"exit":0,"detached":"t3"}' ]
  run rpc --grant write <<<'{"detach":[["pcm","down","ui"]],"name":"t3"}'
  [ "$output" = '{"error":"t3 is running already"}' ]
  for (( i = 0; i < 50; i++ )); do [[ -s "$BATS_TEST_TMPDIR/pcm.pid" ]] && break; sleep 0.1; done
  runner=$(cat "$HOME/.local/state/anfs/rpc/detached/t3/pid")
  [ "$(ps -o pgid= -p "$runner" | tr -d ' ')" = "$runner" ]
  detached_wait t3
  [[ "$output" == *'"status":"ok"'* ]]
}

@test "detach: a write under either grant, every command checked before any starts, the runner never through rpc" {
  run rpc <<<'{"detach":[["ppm","list"]],"name":"r"}'
  [ "$output" = '{"error":"refused: a write request (detach) under --grant read"}' ]
  run rpc --grant write <<<'{"detach":[["ppm","install","a"],["ppm","implode"]],"name":"r"}'
  [ "$output" = '{"error":"refused: implode"}' ]
  [ ! -e "$HOME/.local/state/anfs/rpc/detached/r" ]
  run rpc --grant write <<<'{"detach":[["sh","-c","x"]]}'
  [[ "$output" == '{"error":"not a toolkit tool: sh '* ]]
  run rpc --grant write <<<'{"run":["anfs","__detached","/tmp"]}'
  [ "$output" = '{"error":"refused: anfs __detached"}' ]
  run rpc --grant write <<<'{"detach":[]}'
  [ "$output" = '{"error":"detach is a non-empty array of runs, each a non-empty array of strings"}' ]
  run rpc --grant write <<<'{"detach":[["ppm",1]]}'
  [ "$output" = '{"error":"detach is a non-empty array of runs, each a non-empty array of strings"}' ]
  run rpc --grant write <<<'{"detach":[["ppm","list"]],"name":"../x"}'
  [ "$output" = '{"error":"name is lowercase letters, digits and -"}' ]
  run rpc <<<'{"detached":"nothing"}'
  [ "$output" = '{"error":"no detached run nothing"}' ]
  run rpc <<<'{"detached":["x"]}'
  [ "$output" = '{"error":"detached is a run'"'"'s name"}' ]
}
