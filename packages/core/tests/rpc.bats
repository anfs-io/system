#!/usr/bin/env bats
# anfs rpc (units/toolkit-api/01-rpc; JSON-RPC 2.0 since anfs-73dj6): the toolkit's API as a
# filter, JSON lines in and out. The real anfs in a temp $HOME; ppm is a stub built like a real
# tool (log.sh, cli.sh), in $_ANFS_BIN_DIR. Requests are piped in; nothing here touches a real tool.
# Run: bats packages/core/tests/rpc.bats

load not
load distro
load kinds

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  ANFS="$BIN/anfs"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$REPO/distro/bin/anfs" "$ANFS"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON ANFS_STATE_HOME
  unset ANFS_RPC ANFS_RPC_TIMEOUT SUDO_ASKPASS
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  ARGS="$BATS_TEST_TMPDIR/args"

  # ppm, as the real tools are built: every command the tests need
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=ppm CLI_VERSION=0.2.5
cli_cmd list "Packages" --alias ls --grant read
cli_cmd path "A path" --arg "package" --grant read
cli_cmd show "Its arguments, one per line" --arg "what..." --grant read
cli_cmd install "Records its argv" --opt "-y --yes: Do not ask" --arg "what..."
cli_cmd remove "Asks first" --opt "-y --yes: Do not ask" --arg "what"
cli_cmd fail "Fails"
cli_cmd refuse "Refuses a param, as cli_field_err does" --arg "what"
cli_cmd missing "Dies with a next:, as anfs_die_next does" --arg "what"
cli_cmd hang "Hangs"
cli_cmd slow "Hangs, and may be asked for 2 s" --timeout 2
cli_cmd noisy "Out and err"
cli_cmd act "An action on the helpers" --opt "-y --yes: Do not ask" --arg "what..."
cli_cmd quiet "Prints nothing"
cli_cmd own "A param of its own named timeout" --opt "--timeout N: Its own" --grant read
cli_cmd validate "A read that says what it did" --grant read
cli_cmd implode "Removes everything" --opt "-y --yes: Do not ask"
cmd_list() {
  # RPC_TEST_BIG: a large result (a records tool's list), after a blank line, past any pipe's buffer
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
cmd_refuse() { echo "checking \$1" >&2; cli_field_err --exit 75 what unknown "no tenant '\$1'"; }
cmd_missing() { anfs_die_next "ppm list" "no package '\$1'"; }
# A grandchild, as a tool's \$(yq ...) on a hung mount: the timeout must reach past the tool's children
cmd_hang() { local x; x=\$(bash -c 'echo \$\$ > "\$1"; exec sleep 30' - "$BATS_TEST_TMPDIR/hang.pid"; true); }
cmd_slow() { cmd_hang; }
cmd_noisy() { echo one; echo two >&2; echo three; }
cmd_act() { anfs_note "starting"; for w; do anfs_item "\$w" installed; done; anfs_summary "Installed \$# things"; anfs_next "ppm show \$1"; echo "text on stderr" >&2; }
cmd_quiet() { :; }
cmd_own() { echo "own \${CLI_OPT[timeout]:-none}"; }
cmd_implode() { echo imploded > "$ARGS"; }
cmd_validate() { anfs_info "No services to validate"; anfs_next "anfs source list"; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/ppm"
  stub_distro
  # the toolkit's tools are ppm, stm and those whose packages declare a kind (anfs-k61py)
  seed_kinds
}

teardown() {
  [[ ! -f "$BATS_TEST_TMPDIR/hang.pid" ]] || kill "$(cat "$BATS_TEST_TMPDIR/hang.pid")" 2>/dev/null || true
}

rpc() { "$ANFS" rpc "$@"; }

# A request: req <method> [<params JSON>] [<id JSON>]
req() { printf '{"jsonrpc":"2.0","id":%s,"method":"%s"%s}\n' "${3:-1}" "$1" "${2:+,\"params\":$2}"; }
# A response: ok <result JSON> [<id>]; fail <code> <message JSON> [<data JSON>] [<id>]
ok() { printf '{"jsonrpc":"2.0","id":%s,"result":%s}' "${2:-1}" "$1"; }
fail() { printf '{"jsonrpc":"2.0","id":%s,"error":{"code":%s,"message":%s%s}}' "${4:-1}" "$1" "$2" "${3:+,\"data\":$3}"; }

@test "a read: the result is the tool's --json output, parsed" {
  run rpc <<<"$(req ppm.list)"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ok '[{"name":"core/a b","v":1}]')" ]
}

@test "a large read is responded to (no SIGPIPE on the first character's read)" {
  RPC_TEST_BIG=1 run rpc <<<"$(req ppm.list)"
  [ "$status" -eq 0 ] || { echo "$output" | head -c 300; return 1; }
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":[{"name":"core/p00000",'* ]]
  [[ "$output" == *'{"name":"last"}]}' ]]
}

@test "a non-JSON result is the text, a string; the id is the request's, a string or a number" {
  run rpc <<<"$(req ppm.path '{"package":"core/x"}' '"a-1"')"
  [ "$output" = "$(ok '"/x/core/x"' '"a-1"')" ]
  run rpc <<<"$(req ppm.path '{"package":"core/x"}' 7)"
  [ "$output" = "$(ok '"/x/core/x"' 7)" ]
}

@test "anfs.run is gone (anfs-73dj6): no such method, by request or as a detached call; the next line works" {
  run rpc --grant write <<EOF
$(req anfs.run '{"argv":["ppm","list"]}')
$(req anfs.call.create '{"calls":[["ppm","list"]]}' 2)
$(req ppm.path '{"package":"core/x"}' 3)
EOF
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[0]}" = "$(fail -32601 '"no method anfs.run (rpc.discover lists them)"')" ]
  [ "${lines[1]}" = "$(fail -32602 '"calls is a non-empty array of calls, each a {method, params}"' "" 2)" ]
  [ "${lines[2]}" = "$(ok '"/x/core/x"' 3)" ]
}

@test "anfs.version.show: the API's (the release's, else anfs's), anfs's, the release's (core's distro/lib/anfs/VERSION; null without one) and each installed tool's" {
  run rpc <<<"$(req anfs.version.show)"
  [[ "$output" =~ ^\{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":\{\"version\":\"([0-9a-z.-]+)\",\"anfs\":\"([0-9a-z.-]+)\",\"release\":null,\"tools\":\{\"ppm\":\"0.2.5\"\}\}\}$ ]]
  [ "${BASH_REMATCH[1]}" = "${BASH_REMATCH[2]}" ]
  mkdir -p "$HOME/.local/share/anfs/sources/anfs/kernel/distro/lib/anfs"
  echo 0.51.0-dev.3 > "$HOME/.local/share/anfs/sources/anfs/kernel/distro/lib/anfs/VERSION"
  printf '#!/bin/sh\necho v0.50.0\n' > "$BIN/anfsd"; chmod +x "$BIN/anfsd"
  run rpc <<<"$(req anfs.version.show)"
  [[ "$output" =~ \"release\":\"0.51.0-dev.3\",\"tools\":\{\"ppm\":\"0.2.5\",\"anfsd\":\"v0.50.0\"\}\}\}$ ]]
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":{"version":"0.51.0-dev.3",'* ]]
  # rpc.discover's info.version is the same
  run rpc <<<"$(req rpc.discover)"
  [ "$(printf '%s' "$output" | yq -p json -r '.result.info.version')" = 0.51.0-dev.3 ]
}

@test "refused: not a toolkit tool, a path, implode, rpc; each response is an error and the next line works" {
  run rpc <<EOF
$(req bash.c "" 1)
$(req ../x.list "" 2)
$(req /usr/bin/env.ppm "" 3)
$(req pvm.list "" 4)
$(req anfs.implode '{"yes":true}' 5)
$(req ppm.implode "" 6)
$(req anfs.rpc "" 7)
$(req ppm.path '{"package":"ok"}' 8)
EOF
  [ "${#lines[@]}" -eq 8 ]
  [[ "${lines[0]}" == '{"jsonrpc":"2.0","id":1,"error":{"code":-32601,"message":"no method bash.c: not a toolkit tool: bash '* ]]
  for i in 1 2; do [[ "${lines[i]}" == "{\"jsonrpc\":\"2.0\",\"id\":$((i + 1)),\"error\":{\"code\":-32601,\"message\":\"no method "* ]]; done
  [[ "${lines[3]}" == '{"jsonrpc":"2.0","id":4,"error":{"code":-32601,"message":"no method pvm.list: not a toolkit tool: pvm '* ]]
  [ "${lines[4]}" = "$(fail -32002 '"refused: implode"' "" 5)" ]
  [ "${lines[5]}" = "$(fail -32002 '"refused: implode"' "" 6)" ]
  [ "${lines[6]}" = "$(fail -32002 '"refused: anfs rpc"' "" 7)" ]
  [ "${lines[7]}" = "$(ok '"/x/ok"' 8)" ]
}

@test "a write under --grant read (the default) is refused; under write it runs" {
  run rpc <<<"$(req ppm.install '{"what":"a"}')"
  [ "$output" = "$(fail -32002 '"refused: a write method (install) under the read grant"')" ]
  [ ! -f "$ARGS" ]
  run rpc --grant write <<<"$(req ppm.install '{"what":"a"}')"
  [ "$output" = "$(ok '"installed"')" ]
  run "$ANFS" rpc --grant root </dev/null
  [ "$status" -eq 64 ]
}

@test "malformed requests get an error (id null when it cannot be read) and the connection stays open" {
  run rpc <<'EOF'
not json
[1,2]
"a string"
{"id":1,"method":"ppm.list"}
{"jsonrpc":"1.0","id":1,"method":"ppm.list"}
{"jsonrpc":"2.0","id":1,"method":3}
{"jsonrpc":"2.0","id":{"x":1},"method":"ppm.list"}
{"jsonrpc":"2.0","id":2,"method":"ppm.list","params":[1]}
{"jsonrpc":"2.0","id":3,"method":"ppm.list","params":"x"}

{"jsonrpc":"2.0","id":4,"method":"ppm.path","params":{"package":"still"}}
EOF
  [ "${#lines[@]}" -eq 10 ]
  [ "${lines[0]}" = "$(fail -32700 '"not JSON"' "" null)" ]
  [ "${lines[1]}" = "$(fail -32600 '"a batch is not served: one request per line"' "" null)" ]
  [ "${lines[2]}" = "$(fail -32600 '"a request is a JSON object"' "" null)" ]
  [[ "${lines[3]}" == '{"jsonrpc":"2.0","id":1,"error":{"code":-32600,"message":"not JSON-RPC 2.0: '* ]]
  [[ "${lines[4]}" == '{"jsonrpc":"2.0","id":1,"error":{"code":-32600,"message":"not JSON-RPC 2.0: '* ]]
  [ "${lines[5]}" = "$(fail -32600 '"method is a string"')" ]
  [ "${lines[6]}" = "$(fail -32600 '"id is a string or a number"' "" null)" ]
  [ "${lines[7]}" = "$(fail -32602 '"params are by name: an object"' "" 2)" ]
  [ "${lines[8]}" = "$(fail -32600 '"params is an object"' "" 3)" ]
  [ "${lines[9]}" = "$(ok '"/x/still"' 4)" ]
}

@test "the old {\"run\":[...]} form is gone: an error naming the new one" {
  run rpc <<'EOF'
{"run":["ppm","list"]}
{"version":true}
EOF
  [ "${#lines[@]}" -eq 2 ]
  for i in 0 1; do
    [[ "${lines[i]}" == '{"jsonrpc":"2.0","id":null,"error":{"code":-32600,"message":"the {\"run\":[...]} form is gone: send JSON-RPC 2.0, {\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"<the tool'"'"'s method>\",\"params\":{...}} (rpc.discover lists them)"}}' ]]
  done
}

@test "a JSON-RPC notification (no id) is neither run nor responded to" {
  run rpc --grant write <<EOF
{"jsonrpc":"2.0","method":"ppm.install","params":{"what":"a"}}
$(req ppm.path '{"package":"x"}' 2)
EOF
  [ "$output" = "$(ok '"/x/x"' 2)" ]
  [ ! -f "$ARGS" ]
}

@test "no shell: \$(...), ; and spaces reach the tool unchanged" {
  run rpc <<<"$(req ppm.show '{"what":["$(touch /tmp/rpc-pwned)","a; b","two  spaces","\"q\""]}')"
  [ "$output" = "$(ok '"<$(touch /tmp/rpc-pwned)>\n<a; b>\n<two  spaces>\n<\"q\">"')" ]
  [ ! -e /tmp/rpc-pwned ]
}

@test "yes: a method's yes is its -y, before the -- that a value starting with - gets" {
  run rpc --grant write <<<"$(req ppm.install '{"what":["a","-b"],"yes":true}')"
  [ "$output" = "$(ok '"installed"')" ]
  # -y before the --, so it is an option and not an argument
  [ "$(cat "$ARGS")" = $'a\n-b' ]
  run rpc --grant write <<<"$(req ppm.remove '{"what":"x","yes":true}')"
  [ "$output" = "$(ok '"removed x"')" ]
}

@test "a confirm without yes exits 77: the error code 77, data needs terminal and the command" {
  run rpc --grant write <<<"$(req ppm.remove '{"what":"x"}')"
  [ "$output" = "$(fail 77 '"ppm: remove deletes x; pass -y to confirm without a terminal"' '{"exit":77,"needs":"terminal","command":["ppm","remove","x"],"stderr":"ppm: remove deletes x; pass -y to confirm without a terminal"}')" ]
}

@test "a failed run: the error code is its exit, the message its last stderr line, data its stderr whole" {
  run rpc --grant write <<<"$(req ppm.fail)"
  [ "$output" = "$(fail 3 '"the last line"' '{"exit":3,"command":["ppm","fail"],"stderr":"first\nthe last line"}')" ]
}

@test "a refused call is the tool's own field error: its error the message, its field and code in data; a next: its own member" {
  run rpc --grant write <<<"$(req ppm.refuse '{"what":"x"}')"
  [ "$output" = "$(fail 75 '"no tenant '"'"'x'"'"'"' '{"exit":75,"command":["ppm","refuse","x"],"stderr":"checking x\n{\"error\":\"no tenant '"'"'x'"'"'\",\"field\":\"what\",\"code\":\"unknown\"}","field":"what","code":"unknown"}')" ]
  run rpc --grant write <<<"$(req ppm.missing '{"what":"x"}')"
  [ "$output" = "$(fail 1 '"ppm: no package '"'"'x'"'"'"' '{"exit":1,"command":["ppm","missing","x"],"stderr":"ppm: no package '"'"'x'"'"'\nnext: ppm list","next":"ppm list"}')" ]
  # streaming: the same error after the lines
  run rpc --grant write <<<"$(req ppm.refuse '{"what":"x","streaming":true}')"
  [ "${lines[0]}" = '{"jsonrpc":"2.0","method":"call.output","params":{"id":1,"stream":"stderr","out":"checking x"}}' ]
  [[ "${lines[${#lines[@]}-1]}" == '{"jsonrpc":"2.0","id":1,"error":{"code":75,"message":"no tenant '"'"'x'"'"'","data":{"exit":75,"command":["ppm","refuse","x"],"stderr":"checking x\n'*'","field":"what","code":"unknown"}}}' ]]
}

# A tool whose option --token is declared --sensitive (cli_cmd --sensitive token), its login
# failing with the value in its stderr; the value is made up
sensitive_tool() {
  cat > "$BIN/pcm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=pcm
cli_cmd login "Fails" --opt "--token KEY: A secret" --opt "--label TEXT: Its name" --sensitive token
cli_cmd hang "Hangs" --opt "--token KEY: A secret" --sensitive token
cmd_login() { echo "checking \${CLI_OPT[label]:-}" >&2; echo "bad token \${CLI_OPT[token]}" >&2; echo "next: pcm login --token \${CLI_OPT[token]}" >&2; exit 3; }
cmd_hang() { exec sleep 30; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/pcm"
  TOKEN=test-token-made-up
}

@test "a failed call's command, stderr, message and next mask the value of an option its method declares sensitive (report 5fb2155f)" {
  sensitive_tool
  run rpc --grant write <<<"$(req pcm.login "{\"token\":\"$TOKEN\",\"label\":\"mine\"}")"
  [[ "$output" != *"$TOKEN"* ]] || { echo "${output//$TOKEN/<the test value>}"; false; }
  [ "$output" = "$(fail 3 '"bad token <sensitive>"' '{"exit":3,"command":["pcm","login","--token=<sensitive>","--label=mine"],"stderr":"checking mine\nbad token <sensitive>\nnext: pcm login --token <sensitive>","next":"pcm login --token <sensitive>"}')" ]
  # streaming: the stderr lines as they come, and the error after them
  run rpc --grant write <<<"$(req pcm.login "{\"token\":\"$TOKEN\",\"label\":\"mine\",\"streaming\":true}")"
  [[ "$output" != *"$TOKEN"* ]] || { echo "${output//$TOKEN/<the test value>}"; false; }
  [ "${lines[1]}" = '{"jsonrpc":"2.0","method":"call.output","params":{"id":1,"stream":"stderr","out":"bad token <sensitive>"}}' ]
  [[ "${lines[${#lines[@]}-1]}" == *'"command":["pcm","login","--token=<sensitive>","--label=mine"]'* ]]
  # timed out: the command it names
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<"$(req pcm.hang "{\"token\":\"$TOKEN\"}")"
  [ "$output" = "$(fail 124 '"timed out after 1s"' '{"exit":124,"command":["pcm","hang","--token=<sensitive>"]}')" ]
}

@test "a detached call's failure, its log and its result mask a sensitive option's value; its commands' files go when it ends (report 5fb2155f)" {
  unset INVOCATION_ID
  sensitive_tool
  run rpc --grant write <<<"$(req anfs.call.create "{\"calls\":[{\"method\":\"pcm.login\",\"params\":{\"token\":\"$TOKEN\"}}],\"name\":\"t9\"}")"
  [ "$output" = "$(ok '{"name":"t9"}')" ]
  detached_wait t9
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":{"name":"t9","status":"failed","exit":3,"ended":'*',"command":["pcm","login","--token=<sensitive>"],"error":"next: pcm login --token <sensitive>"}}' ]]
  dir="$HOME/.local/state/anfs/rpc/detached/t9"
  grep -qx '$ pcm login --token=<sensitive>' "$dir/log"
  not grep -rqF "$TOKEN" "$dir"
}

@test "streaming: a call.output JSON-RPC notification per line of stdout and stderr, with the request's id, then the response" {
  run rpc --grant write <<<"$(req ppm.noisy '{"streaming":true}' 9)"
  [ "${#lines[@]}" -eq 4 ]
  [ "${lines[3]}" = "$(ok '{"exit":0}' 9)" ]
  # each line with its stream; each stream's in order
  local one='{"jsonrpc":"2.0","method":"call.output","params":{"id":9,"stream":"stdout","out":"one"}}'
  local two='{"jsonrpc":"2.0","method":"call.output","params":{"id":9,"stream":"stderr","out":"two"}}'
  local three='{"jsonrpc":"2.0","method":"call.output","params":{"id":9,"stream":"stdout","out":"three"}}'
  [[ " ${lines[*]:0:3} " == *" $one "* && " ${lines[*]:0:3} " == *" $two "* ]]
  [[ "${lines[*]}" == *"$one"*"$three"* ]]
  run rpc --grant write <<<"$(req ppm.noisy '{"streaming":"yes"}')"
  [ "$output" = "$(fail -32602 '"streaming is a boolean"')" ]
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

@test "the timeout kills a run that hangs, and everything under it: code 124" {
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<"$(req ppm.hang)"
  [ "$output" = "$(fail 124 '"timed out after 1s"' '{"exit":124,"command":["ppm","hang"]}')" ]
  gone "$(cat "$BATS_TEST_TMPDIR/hang.pid")"
}

@test "the time limit: the default unless the call asks, up to its method's declared most; the error names it" {
  # asked for less than the default: that
  ANFS_RPC_TIMEOUT=3 run rpc --grant write <<<"$(req ppm.slow '{"rpc_timeout":1}')"
  [ "$output" = "$(fail 124 '"timed out after 1s"' '{"exit":124,"command":["ppm","slow"]}')" ]
  gone "$(cat "$BATS_TEST_TMPDIR/hang.pid")"
  # not asked: the default, though the method may run longer
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<"$(req ppm.slow)"
  [ "$output" = "$(fail 124 '"timed out after 1s"' '{"exit":124,"command":["ppm","slow"]}')" ]
  # asked for more than it declares: its most
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<"$(req ppm.slow '{"rpc_timeout":30}')"
  [ "$output" = "$(fail 124 '"timed out after 2s"' '{"exit":124,"command":["ppm","slow"]}')" ]
  # a method that declares none: the default is its most
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<"$(req ppm.hang '{"rpc_timeout":30}')"
  [ "$output" = "$(fail 124 '"timed out after 1s"' '{"exit":124,"command":["ppm","hang"]}')" ]
  # within it, the call's result, the param the API's (never the command's)
  run rpc <<<"$(req ppm.list '{"rpc_timeout":5}')"
  [ "$output" = "$(ok '[{"name":"core/a b","v":1}]')" ]
  # a command's own param named timeout is its own: the API's is rpc_timeout (agm.session.wait)
  run rpc <<<"$(req ppm.own '{"timeout":"7","rpc_timeout":5}')"
  [ "$output" = "$(ok '"own 7"')" ]
  # and no command may name a param streaming or rpc_timeout
  for spec in '--opt "--rpc-timeout N: x"' '--opt "--streaming: x"' '--arg "rpc_timeout"' '--arg "[streaming]"'; do
    run bash -c "source '$LIB/log.sh'; source '$LIB/table.sh'; source '$LIB/cli.sh'; CLI_TOOL=t; cli_cmd x 'X' $spec"
    [ "$status" -ne 0 ] && [[ "$output" == *"the toolkit API's"* ]] || { echo "$spec: $status $output"; false; }
  done
  # seconds, a whole number above 0
  for t in 0 '"5"' 1.5 true -3; do
    run rpc --grant write <<<"$(req ppm.slow "{\"rpc_timeout\":$t}")"
    [ "$output" = "$(fail -32602 '"rpc_timeout is seconds, a whole number above 0"')" ] || { echo "$t: $output"; false; }
  done
}

@test "a call's files (its output: secrets too) are gone once answered, its directory when anfs rpc ends: EOF, a failure, a timeout, a TERM" {
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"
  mkdir -p "$TMPDIR"
  run rpc <<<"$(req ppm.list)"
  [ "$status" -eq 0 ] && [ -z "$(ls -A "$TMPDIR")" ]
  run rpc --grant write <<<"$(req ppm.fail)"
  [[ "$output" == *'"code":3'* ]] && [ -z "$(ls -A "$TMPDIR")" ]
  ANFS_RPC_TIMEOUT=1 run rpc --grant write <<<"$(req ppm.hang)"
  [[ "$output" == *'"code":124'* ]] && [ -z "$(ls -A "$TMPDIR")" ]
  run rpc <<<"$(req ppm.list '{"rpc_timeout":0}')"
  [ -z "$(ls -A "$TMPDIR")" ]
  # a connection that stays: its directory (0700, named for its pid) holds nothing between requests
  mkfifo "$BATS_TEST_TMPDIR/in"
  "$ANFS" rpc --grant write < "$BATS_TEST_TMPDIR/in" > "$BATS_TEST_TMPDIR/out" 2>/dev/null &
  local pid=$! i d
  exec 5>"$BATS_TEST_TMPDIR/in"
  req ppm.noisy >&5
  for i in $(seq 100); do [[ -s "$BATS_TEST_TMPDIR/out" ]] && break; sleep 0.1; done
  d=$(ls -d "$TMPDIR"/anfs-rpc.$pid.*)
  [ -d "$d" ] && [ -z "$(ls -A "$d")" ]
  [ "$(stat -f %Lp "$d" 2>/dev/null || stat -c %a "$d")" = 700 ]
  kill -TERM "$pid"
  wait "$pid" || true
  exec 5>&-
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "an unknown method, an rpc.* one, a bad name: method not found, and the next is responded to" {
  run rpc <<EOF
$(req watch)
$(req rpc.nothing "" 2)
$(req ppm..list "" 3)
$(req ppm.nothing "" 4)
$(req anfs.version.show "" 5)
EOF
  [ "${lines[0]}" = "$(fail -32601 '"no method watch (rpc.discover lists them)"')" ]
  [ "${lines[1]}" = "$(fail -32601 '"no method rpc.nothing (rpc.discover lists them)"' "" 2)" ]
  [ "${lines[2]}" = "$(fail -32601 '"no method ppm..list (rpc.discover lists them)"' "" 3)" ]
  [ "${lines[3]}" = "$(fail -32601 "\"no method ppm.nothing: ppm has no command 'nothing'\"" "" 4)" ]
  [[ "${lines[4]}" == '{"jsonrpc":"2.0","id":5,"result":{"version":'* ]]
}

@test "a read is not an event: reads run with ANFS_LOG=off" {
  unset ANFS_LOG
  rpc <<<"$(req ppm.list)" >/dev/null
  not grep -q 'ppm\[' "$HOME/.local/state/anfs/anfs.log"
  rpc --grant write <<<"$(req ppm.install '{"what":"a"}')" >/dev/null
  grep -q 'ppm\[[0-9]*\] end: [0-9]*-[0-9]* 0$' "$HOME/.local/state/anfs/anfs.log"
}

@test "sudo that cannot run unattended exits 77 (ppm's _system_sudo)" {
  local stub="$BATS_TEST_TMPDIR/tools/sudo"
  printf '#!/bin/sh\necho called >> "%s"\nexit 1\n' "$BATS_TEST_TMPDIR/sudo.log" > "$stub"
  chmod +x "$stub"
  # under rpc there is no terminal, whatever the parent has
  ANFS_RPC=1 run bash -c 'ppm_fail() { echo "ERROR: $*" >&2; }; source "$1"; _system_sudo "pkg"; echo after' _ \
    "$REPO/distro/lib/ppm/platform.sh" </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"needs sudo: run it in a terminal, or set SUDO_ASKPASS"* ]]
  [[ "$output" != *after* ]]
  # only sudo -n was tried: no prompt
  [ "$(grep -c called "$BATS_TEST_TMPDIR/sudo.log")" -eq 1 ]
}

# --- the token (plan 02): the socket's TCP mode, driven directly, no socket ---------------------

tokens() {
  local d="$HOME/.local/state/anfs/rpc"
  mkdir -p "$d"
  echo rtok > "$d/token.read"
  echo wtok > "$d/token.write"
}

UNAUTH='{"jsonrpc":"2.0","id":null,"error":{"code":-32001,"message":"unauthorized: the first line is {\"token\":\"...\"}"}}'

@test "--token: no token line, a wrong one or a malformed one: unauthorized, closed, nothing run" {
  tokens
  run -1 rpc --token <<<"$(req ppm.install '{"what":"a"}')"
  [ "$output" = "$UNAUTH" ]
  run -1 rpc --token <<<"{\"token\":\"nope\"}
$(req ppm.path '{"package":"x"}')"
  [ "${#lines[@]}" -eq 1 ] && [ "${lines[0]}" = "$UNAUTH" ]
  run -1 rpc --token <<<'{"token":"rtok","jsonrpc":"2.0","id":1,"method":"ppm.list"}'
  [ "$output" = "$UNAUTH" ]
  run -1 rpc --token <<<'{"token":""}'
  [ "$output" = "$UNAUTH" ]
  [ ! -f "$ARGS" ]
}

@test "--token: no tokens on disk: nothing opens" {
  run -1 rpc --token <<<"{\"token\":\"\"}
$(req anfs.version.show)"
  [ "$output" = "$UNAUTH" ]
}

@test "--token: the read token is the read grant, the write token the write grant (whatever --grant says)" {
  tokens
  run rpc --token --grant write <<<"{\"token\":\"rtok\"}
$(req ppm.path '{"package":"x"}')
$(req ppm.install '{"what":"a"}' 2)"
  [ "${lines[0]}" = "$(ok '"/x/x"')" ]
  [ "${lines[1]}" = "$(fail -32002 '"refused: a write method (install) under the read grant"' "" 2)" ]
  run rpc --token <<<"{\"token\":\"wtok\"}
$(req ppm.install '{"what":"a"}')"
  [ "$output" = "$(ok '"installed"')" ]
}

@test "without --token (a unix socket) a first token line is read and ignored" {
  run rpc <<<"{\"token\":\"anything\"}
$(req ppm.path '{"package":"x"}')"
  [ "$output" = "$(ok '"/x/x"')" ]
  # only the first line: a later one is a request, and not a JSON-RPC one
  run rpc <<<"$(req ppm.path '{"package":"x"}')
{\"token\":\"anything\"}"
  [[ "${lines[1]}" == '{"jsonrpc":"2.0","id":null,"error":{"code":-32600,"message":"not JSON-RPC 2.0: '* ]]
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
cli_cmd "skill list" "Skills" --alias ls --grant read
cli_cmd "skill install" "Install"
cmd_skill_list() { echo '[{"skill":"acme/tech/x","status":"ok"}]'; }
cmd_skill_install() { echo installed; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/wsm"
  run rpc <<<"$(req wsm.skill.list)"
  [ "$output" = "$(ok '[{"skill":"acme/tech/x","status":"ok"}]')" ]
  run rpc <<<"$(req wsm.skill.install)"
  [[ "$output" == *'refused: a write method (install) under the read grant'* ]]
  # an alias is no method: the command's own name is
  run rpc <<<"$(req wsm.skill.ls)"
  [[ "$output" == *'"code":-32601,'* ]]
}

@test "agm coordinator show is a read (coordinator is a group: the ui's coordinators); claim and release are writes" {
  # agm's own declarations, as agm declares them (packages/agm's cli_cmd "coordinator ..." grants)
  cat > "$BIN/agm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=agm CLI_VERSION=0.52.0
cli_group coordinator "Coordinators"
cli_cmd "coordinator show" "A space's coordinator" --arg "[space]"
cli_cmd "coordinator claim" "Claim the coordinator" --opt "--session words: The holder's session"
cli_cmd "coordinator release" "Give it up" --opt "--claim id: The claim"
cmd_coordinator_show() { echo '{"space":"anfs-dev","id":"abcde23456","holder":"acme-agent:5a52b1c0","status":"listening"}'; }
cmd_coordinator_claim() { echo claimed; }
cmd_coordinator_release() { echo released; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/agm"
  # agm is no toolkit tool (it declares no kind): its package opens it (meta: {rpc: true}), as the
  # declared tools' cache records it
  mkdir -p "$HOME/.local/state/anfs/rpc"
  printf 'agm\tanfs/agm\n' > "$HOME/.local/state/anfs/rpc/declared"
  run rpc <<<"$(req agm.coordinator.show '{"space":"anfs-dev"}')"
  [ "$output" = "$(ok '{"space":"anfs-dev","id":"abcde23456","holder":"acme-agent:5a52b1c0","status":"listening"}')" ] || { echo "$output"; false; }
  run rpc <<<"$(req agm.coordinator.claim)"
  [[ "$output" == *'refused: a write method (claim) under the read grant'* ]] || { echo "$output"; false; }
  run rpc <<<"$(req agm.coordinator.release)"
  [[ "$output" == *'refused: a write method (release) under the read grant'* ]] || { echo "$output"; false; }
}

@test "anfs bus (a command from a package): status and logs without follow are reads; logs follow, start and nats are writes" {
  cat > "$BIN/anfs-bus" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL="anfs bus"
cli_cmd status "Status" --grant read
cli_cmd logs "Logs" --opt "-f --follow: Follow" --grant read --grant-write-if follow
cli_cmd start "Start"
cli_cmd nats "nats" --passthrough --arg "args..."
cmd_status() { echo '[{"service":"nats","status":"ok","detail":"x"}]'; }
cmd_logs() { echo "a log line"; }
cmd_start() { echo started; }
cmd_nats() { echo nats; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/anfs-bus"
  run rpc <<<"$(req anfs.bus.status)"
  [ "$output" = "$(ok '[{"service":"nats","status":"ok","detail":"x"}]')" ]
  run rpc <<<"$(req anfs.bus.logs)"
  [ "$output" = "$(ok '"a log line"')" ]
  for p in 'anfs.bus.logs {"follow":true}' 'anfs.bus.start {}' 'anfs.bus.nats {"args":"x","passthrough":["--","stream","ls"]}'; do
    run rpc <<<"$(req ${p%% *} "${p#* }")"
    [[ "$output" == *'refused: a write method ('*') under the read grant'* ]] || { echo "$p: $output"; false; }
  done
}

# --- units/cli/09: actions respond with their JSON Lines-------------------------------------

@test "an action gets --json: the result is the array of its JSON lines; text is still a string; nothing printed is []" {
  run rpc --grant write <<<"$(req ppm.act '{"what":["a","b"]}')"
  [ "$output" = "$(ok '[{"note":"starting"},{"item":"a","status":"installed","detail":null},{"item":"b","status":"installed","detail":null},{"summary":"Installed 2 things","counts":{"installed":2},"exit":0},{"next":"ppm show a"}]')" ]
  run rpc --grant write <<<"$(req ppm.install '{"what":"a"}')"
  [ "$output" = "$(ok '"installed"')" ]
  [ "$(cat "$ARGS")" = a ]
  run rpc --grant write <<<"$(req ppm.quiet)"
  [ "$output" = "$(ok '[]')" ]
}

@test "streaming: an action's JSON lines are call.output's data, its text out; a read's streaming call stays text" {
  local n='{"jsonrpc":"2.0","method":"call.output","params":{"id":1,'
  run rpc --grant write <<<"$(req ppm.act '{"what":"a","streaming":true}')"
  local o="$n"'"stream":"stdout",'
  [ "${lines[0]}" = "$o"'"data":{"note":"starting"}}}' ]
  [ "${lines[1]}" = "$o"'"data":{"item":"a","status":"installed","detail":null}}}' ]
  [[ " ${lines[*]} " == *" $n"'"stream":"stderr","out":"text on stderr"}} '* ]]
  [[ " ${lines[*]} " == *" $o"'"data":{"summary":"Installed 1 things","counts":{"installed":1},"exit":0}}} '"$o"'"data":{"next":"ppm show a"}}} '* ]]
  [ "${lines[${#lines[@]}-1]}" = "$(ok '{"exit":0}')" ]
  run rpc <<<"$(req ppm.list '{"streaming":true}')"
  [ "$output" = "$n"'"stream":"stdout","out":"core/a b 1"}}'$'\n'"$(ok '{"exit":0}')" ]
}

@test "a read whose --json is JSON Lines (it says what it did): the result is the array of them" {
  run rpc <<<"$(req ppm.validate)"
  [ "$output" = "$(ok '[{"info":"No services to validate"},{"next":"anfs source list"}]')" ]
}

@test "a 77 names the request's command, without the --json the API added" {
  run rpc --grant write <<<"$(req ppm.remove '{"what":"x","streaming":true}')"
  [ "${lines[${#lines[@]}-1]}" = "$(fail 77 '"ppm: remove deletes x; pass -y to confirm without a terminal"' '{"exit":77,"needs":"terminal","command":["ppm","remove","x"],"stderr":"ppm: remove deletes x; pass -y to confirm without a terminal"}')" ]
}

# anfs-zpilh: the ui's Restart (pcm down ui, then pcm up ui) stops the container that asked
detached_wait() {
  local i
  for (( i = 0; i < 100; i++ )); do
    run rpc <<<"$(req anfs.call.show "{\"name\":\"$1\"}")"
    [[ "$output" == *'"status":"running"'* ]] || return 0
    sleep 0.1
  done
  return 1
}

@test "anfs.call.create: responded to at once; the calls (methods) go on in order, with -y, outside the request; anfs.call.show says how it went" {
  unset INVOCATION_ID
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"ppm.install","params":{"what":"a"}},{"method":"ppm.show","params":{"what":"b"}}],"name":"t1","yes":true}')"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ok '{"name":"t1"}')" ]
  detached_wait t1
  [[ "$output" == "$(printf '{"jsonrpc":"2.0","id":1,"result":{"name":"t1","status":"ok","exit":0,"ended":')"*'}}' ]]
  [ "$(cat "$ARGS")" = a ]
  dir="$HOME/.local/state/anfs/rpc/detached/t1"
  grep -qx '$ ppm install a -y' "$dir/log"
  grep -qx '$ ppm show b -y' "$dir/log"
  grep -qx '<b>' "$dir/log"
}

@test "anfs.call.create: a failure stops the rest, and says which command and its last stderr line" {
  unset INVOCATION_ID
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"ppm.fail"},{"method":"ppm.install","params":{"what":"never"}}],"name":"t2"}')"
  [ "$output" = "$(ok '{"name":"t2"}')" ]
  detached_wait t2
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":{"name":"t2","status":"failed","exit":3,"ended":'*',"command":["ppm","fail"],"error":"the last line"}}' ]]
  [ ! -f "$ARGS" ]
}

@test "anfs.call.create: the runner outlives its request (own process group) and one of a name runs at a time" {
  unset INVOCATION_ID
  cat > "$BIN/pcm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=pcm
cli_cmd down "Stop" --arg "service"
cmd_down() { echo "\$\$" > "$BATS_TEST_TMPDIR/pcm.pid"; sleep 2; echo done; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/pcm"
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"pcm.down","params":{"service":"ui"}}],"name":"t3"}')"
  [ "$output" = "$(ok '{"name":"t3"}')" ]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"pcm.down","params":{"service":"ui"}}],"name":"t3"}')"
  [ "$output" = "$(fail -32003 '"t3 is running already"')" ]
  for (( i = 0; i < 50; i++ )); do [[ -s "$BATS_TEST_TMPDIR/pcm.pid" ]] && break; sleep 0.1; done
  runner=$(cat "$HOME/.local/state/anfs/rpc/detached/t3/pid")
  [ "$(ps -o pgid= -p "$runner" | tr -d ' ')" = "$runner" ]
  detached_wait t3
  [[ "$output" == *'"status":"ok"'* ]]
}

@test "anfs.call.create: a write under either grant, every command checked before any starts, the runner never through rpc" {
  local shape='"calls is a non-empty array of calls, each a {method, params}"'
  local list='{"method":"ppm.list"}'
  run rpc <<<"$(req anfs.call.create "{\"calls\":[$list],\"name\":\"r\"}")"
  [ "$output" = "$(fail -32002 '"refused: a write method (anfs.call.create) under the read grant"')" ]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"ppm.install","params":{"what":"a"}},{"method":"ppm.implode"}],"name":"r"}')"
  [ "$output" = "$(fail -32002 '"refused: implode"')" ]
  [ ! -e "$HOME/.local/state/anfs/rpc/detached/r" ]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"sh.c"}]}')"
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"error":{"code":-32601,"message":"no method sh.c: not a toolkit tool: sh '* ]]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"anfs.call.create","params":{"calls":[]}}]}')"
  [ "$output" = "$(fail -32602 '"a detached call is a tool'"'"'s method, not anfs.call.create"')" ]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"ppm.show","params":{"nope":1}}]}')"
  [[ "$output" == *'"code":-32602,"message":"unknown param '"'"'nope'"'"' '* ]]
  run rpc --grant write <<<"$(req anfs.__detached '{"dir":"/tmp"}')"
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"error":{"code":-32601,'* ]]
  for p in '{"calls":[]}' '{"calls":[["ppm","list"]]}' '{"calls":[{"params":{}}]}' '{"calls":["ppm list"]}'; do
    run rpc --grant write <<<"$(req anfs.call.create "$p")"
    [ "$output" = "$(fail -32602 "$shape")" ] || { echo "$p: $output"; false; }
  done
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"ppm.list"}],"name":"../x"}')"
  [ "$output" = "$(fail -32602 '"name is lowercase letters, digits and -"')" ]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"ppm.list"}],"when":"now"}')"
  [ "$output" = "$(fail -32602 "\"unknown param 'when' (calls, name, yes)\"")" ]
  run rpc <<<"$(req anfs.call.show '{"name":"nothing"}')"
  [ "$output" = "$(fail -32004 '"no detached call nothing"')" ]
  run rpc <<<"$(req anfs.call.show '{"name":["x"]}')"
  [ "$output" = "$(fail -32602 '"params is {\"name\": a detached call'"'"'s name}"')" ]
}

# --- methods: a command's params as its argv (methods.sh), the schema, rpc.discover --------------

# pcm, declared as the real tools are: flags, value options, arguments, a list, a view, a passthrough
mapped_tool() {
  cat > "$BIN/pcm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/detail.sh"
source "$LIB/cli.sh"
CLI_TOOL=pcm CLI_VERSION=0.3.0 CLI_DESCRIPTION="containers: the services

What more there is."
cli_cmd list "Services

The details." --alias ls --grant read --opt "-a --all: Every one" --table "SERVICE:service PORTS:ports[] UP:up? :count#"
cli_cmd show "A service" --grant read --arg "service: Which" --opt "--dry-run: Say what" --detail "service status ports[] up? mounts[name,ro?] env{} env.home"
cli_cmd up "Start" --opt "-f --force: Replace" --opt "--to SPEC: Where" --arg "service..." --arg "[extra]" --timeout 300
cli_cmd exec "Run in it" --passthrough --arg "service" --opt "-u USER: As"
cli_cmd down "Stop" --arg "service" --opt "--label TEXT...: A label (again for more)"
cli_cmd path "Its directory" --arg "service" --grant read --result text --stable
cli_cmd run "As pcm exec: its command an argument" --passthrough --arg "service" --arg "cmd..." --opt "-u USER: As"
cmd_list() { printf '%s\n' "\$*" > "$ARGS"; anfs_row a "80 443" true 2 | anfs_table; }
cmd_show() { echo '{}'; }
cmd_up() { { printf '%s\n' "\$@"; printf 'force=%s to=%s\n' "\${CLI_OPT[force]:-}" "\${CLI_OPT[to]:-}"; } > "$ARGS"; echo up; }
cmd_exec() { printf '%s\n' "\$@" > "$ARGS"; printf 'u=%s\n' "\${CLI_OPT[u]:-}" >> "$ARGS"; echo ran; }
cmd_run() { cmd_exec "\$@"; }
cmd_down() { { printf '%s\n' "\$@"; printf 'label=%s\n' "\${CLI_OPT[label]:-}"; } > "$ARGS"; echo down; }
cmd_path() { echo "/x/\$1"; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$BIN/pcm"
}

@test "__argv: options from the params, then the arguments in order; a value starting with - after a --" {
  mapped_tool
  run bash -c "printf '%s' '{\"service\":[\"a\",\"b\"],\"force\":true,\"to\":\"x y\",\"yes\":false,\"extra\":2}' | '$BIN/pcm' __argv up | tr '\0' '|'"
  [ "$output" = 'ok|write|300|up|--force|--to=x y|a|b|2|' ]
  run bash -c "printf '%s' '{\"service\":\"-x\"}' | '$BIN/pcm' __argv down | tr '\0' '|'"
  [ "$output" = 'ok|write||down|--|-x|' ]
  run bash -c "printf '%s' '{\"service\":\"s\",\"u\":\"root\",\"passthrough\":[\"--\",\"ls\",\"-l\"]}' | '$BIN/pcm' __argv exec | tr '\0' '|'"
  [ "$output" = 'ok|write||exec|-u|root|s|--|ls|-l|' ]
  # a passthrough command's --: before the argument with a value that starts with -, so the
  # command it runs keeps its options (pcm exec s -- wget -qO- url, cnfs b178c230)
  run bash -c "printf '%s' '{\"service\":\"s\",\"cmd\":[\"wget\",\"-qO-\",\"http://x\"]}' | '$BIN/pcm' __argv run | tr '\0' '|'"
  [ "$output" = 'ok|write||run|s|--|wget|-qO-|http://x|' ]
  run bash -c "printf '%s' '{\"service\":\"s\",\"cmd\":[\"echo\",\"hi\"]}' | '$BIN/pcm' __argv run | tr '\0' '|'"
  [ "$output" = 'ok|write||run|s|echo|hi|' ]
  # and the run gets them as given
  run rpc --grant write <<<"$(req pcm.run '{"service":"s","cmd":["wget","-qO-","http://x"]}')"
  [ "$(cat "$ARGS")" = $'s\n--\nwget\n-qO-\nhttp://x\nu=' ]
  run bash -c "printf '%s' '{\"state\":\"x\",\"sort\":[\"-up\",\"service\"],\"ports\":\"80\",\"pattern\":\"a*\",\"all\":true}' | '$BIN/pcm' __argv list | tr '\0' '|'"
  [ "$output" = "invalid|unknown param 'state' (pcm.list: all yes service ports up count sort columns limit after offset pattern)|" ]
  run bash -c "printf '%s' '{\"sort\":[\"-up\",\"service\"],\"ports\":\"80\",\"pattern\":\"a*\",\"all\":true}' | '$BIN/pcm' __argv list | tr '\0' '|'"
  [ "$output" = 'ok|read||list|--sort=-up,service|--ports=80|--all|a*|' ]
  run bash -c "printf '' | '$BIN/pcm' __argv up | tr '\0' '|'"
  [ "$output" = "invalid|missing param 'service'|" ]
  run bash -c "printf '%s' '{\"service\":\"a\",\"force\":\"yes\"}' | '$BIN/pcm' __argv up | tr '\0' '|'"
  [ "$output" = "invalid|param 'force' is a boolean|" ]
  run bash -c "printf '%s' '{\"service\":[\"a\",\"b\"]}' | '$BIN/pcm' __argv down | tr '\0' '|'"
  [ "$output" = "invalid|param 'service' takes one value, not an array|" ]
  # a one-value option takes no array; a repeatable one (--opt "--label TEXT...") one each
  run bash -c "printf '%s' '{\"service\":\"a\",\"to\":[\"x\",\"y\"]}' | '$BIN/pcm' __argv up | tr '\0' '|'"
  [ "$output" = "invalid|param 'to' takes one value, not an array|" ]
  run bash -c "printf '%s' '{\"service\":\"a\",\"label\":[\"x\",\"y z\"]}' | '$BIN/pcm' __argv down | tr '\0' '|'"
  [ "$output" = 'ok|write||down|--label=x|--label=y z|a|' ]
  run bash -c "printf '%s' '{\"service\":\"a\",\"label\":\"x\"}' | '$BIN/pcm' __argv down | tr '\0' '|'"
  [ "$output" = 'ok|write||down|--label=x|a|' ]
  run bash -c "printf '%s' '[1]' | '$BIN/pcm' __argv down | tr '\0' '|'"
  [ "$output" = "invalid|params is an object, by name (not by position)|" ]
  run bash -c "printf '{}' | '$BIN/pcm' __argv help | tr '\0' '|'"
  [ "$output" = "unknown|pcm has no command 'help'|" ]
}

@test "at the terminal: a repeating option takes several values, a one-value option given twice is 64" {
  mapped_tool
  run "$BIN/pcm" down a --label x --label 'y z'
  [ "$status" -eq 0 ] && [ "$output" = down ] || { echo "$status $output"; return 1; }
  [ "$(cat "$ARGS")" = $'a\nlabel=x\ny z' ]
  # the same refusal as an array in its params (above), in each way an option is written
  for line in "up a --to x --to y" "up a --to=x --to y" "exec s -u me -u you"; do
    # shellcheck disable=SC2086
    run "$BIN/pcm" $line
    [ "$status" -eq 64 ] || { echo "$line: $status $output"; return 1; }
    [[ "${lines[0]}" == "pcm: "*" takes one value, and was given more than once" ]] || { echo "$output"; return 1; }
  done
  run "$BIN/pcm" up a --to x --to y
  [ "${lines[0]}" = "pcm: --to takes one value, and was given more than once" ]
  run "$BIN/pcm" exec s -u me -u you
  [ "${lines[0]}" = "pcm: -u takes one value, and was given more than once" ]
  # a flag given twice is still the flag
  run "$BIN/pcm" up a -f --force
  [ "$status" -eq 0 ] && [ "$(tail -n 1 "$ARGS")" = 'force=true to=' ]
}

@test "a method runs its command: the argv its params stand for, checked, then run" {
  mapped_tool
  run rpc --grant write <<<"$(req pcm.up '{"service":["a","-b"],"to":"x y","force":true}')"
  [ "$output" = "$(ok '"up"')" ]
  [ "$(cat "$ARGS")" = $'a\n-b\nforce=true to=x y' ]
  run rpc <<<"$(req pcm.list '{"ports":"443"}')"
  [ "$output" = "$(ok '[{"service":"a","ports":["80","443"],"up":true,"count":2}]')" ]
  run rpc <<<"$(req pcm.list '{"ports":"22"}')"
  [ "$output" = "$(ok '[]')" ]
  run rpc --grant write <<<"$(req pcm.exec '{"service":"s","u":"me","passthrough":["--","id"]}')"
  [ "$output" = "$(ok '"ran"')" ]
  [ "$(cat "$ARGS")" = $'s\n--\nid\nu=me' ]
  run rpc --grant write <<<"$(req pcm.up '{"to":1}')"
  [ "$output" = "$(fail -32602 "\"missing param 'service'\"")" ]
}

@test "a tool that serves no schema is not reached: its grant is unknown" {
  printf '#!/bin/sh\necho "[\\"$1\\"]"\n' > "$BIN/psm"; chmod +x "$BIN/psm"
  run rpc <<<"$(req psm.skill.list)"
  [ "$output" = "$(fail -32601 '"no method psm.skill.list: psm serves no schema: it cannot be run through the API"')" ]
}

@test "__schema: each command an OpenRPC method, its params and its result from the declaration" {
  mapped_tool
  run "$BIN/pcm" __schema
  [ "$status" -eq 0 ]
  # its own methods (the git group's and the validate family's, every tool's, are git-api.bats' and validate.bats')
  json=$(jq -c '.methods |= map(select(.name | test("[.]git[.]|[.]validate$") | not))' <<< "$output")
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '[.tool, .version, .summary, .description]')" = '["pcm","0.3.0","containers: the services","What more there is."]' ]
  [ "$(q '[.methods[].name]')" = '["pcm.list","pcm.show","pcm.up","pcm.exec","pcm.down","pcm.path","pcm.run"]' ]
  [ "$(q '.methods[0] | [.summary, .description, .paramStructure, .["x-anfs-command"], .["x-anfs-aliases"]]')" = '["Services","The details.","by-name","list",["ls"]]' ]
  [ "$(q '[.methods[0].params[].name]')" = '["all","yes","service","ports","up","count","sort","columns","limit","after","offset","pattern"]' ]
  [ "$(q '.methods[0].result.schema')" = '{"anyOf":[{"type":"array","items":{"type":"object","properties":{"service":{"type":["string","null"]},"ports":{"type":"array","items":{"type":"string"}},"up":{"type":["boolean","null"]},"count":{"type":["number","null"]}}}},{"$ref":"#/components/schemas/Page"}]}' ]
  [ "$(q '.methods[1].params[] | select(.name == "service") | [.required, .description, .schema]')" = '[true,"Which",{"type":["string","number"],"x-anfs-arg":"service"}]' ]
  [ "$(q '.methods[1].params[] | select(.name == "dry_run") | .schema')" = '{"type":"boolean"}' ]
  [ "$(q '.methods[1].result.schema')" = '{"type":"object","properties":{"service":{"type":["string","null"]},"status":{"type":["string","null"]},"ports":{"type":"array","items":{"type":"string"}},"up":{"type":["boolean","null"]},"mounts":{"type":"array","items":{"type":"object","properties":{"name":{"type":["string","null"]},"ro":{"type":["boolean","null"]}}}},"env":{"type":"object","properties":{"home":{"type":["string","null"]}}}}}' ]
  [ "$(q '[.methods[2].params[] | [.name, .required]]')" = '[["force",false],["to",false],["yes",false],["service",true],["extra",false]]' ]
  [ "$(q '.methods[2].params[] | select(.name == "to") | .schema')" = '{"type":["string","number"],"x-anfs-kind":"SPEC","x-anfs-repeat":false}' ]
  [ "$(q '.methods[4].params[] | select(.name == "label") | .schema')" = '{"anyOf":[{"type":["string","number"]},{"type":"array","items":{"type":["string","number"]}}],"x-anfs-kind":"TEXT","x-anfs-repeat":true}' ]
  [ "$(q '.methods[2].params[] | select(.name == "service") | .schema.anyOf[1].minItems')" = 1 ]
  [ "$(q '[.methods[3].params[].name]')" = '["u","yes","service","passthrough"]' ]
  # an action's result is the Messages schema; --result text a string
  [ "$(q '.methods[4].result.schema')" = '{"$ref":"#/components/schemas/Messages"}' ]
  [ "$(q '.methods[5].result.schema')" = '{"type":"string"}' ]
  [ "$(q '[.methods[]["x-anfs-grant"]]')" = '["read","read","write","write","write","read","write"]' ]
  # cli_cmd --stable is stable; every other method experimental
  [ "$(q '[.methods[]["x-anfs-stability"]]')" = '["experimental","experimental","experimental","experimental","experimental","stable","experimental"]' ]
}

@test "__schema: cli_cmd --cache store is x-anfs-cache on its method (and in the table); none, no key; another value refused" {
  mapped_tool
  sed -i.bak 's/^cli_cmd path "Its directory" --arg "service" --grant read --result text --stable$/& --cache store/' "$BIN/pcm"
  grep -q -- '--stable --cache store$' "$BIN/pcm"
  json=$("$BIN/pcm" __schema)
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '[.methods[] | select(.["x-anfs-cache"]) | [.name, .["x-anfs-cache"]]]')" = '[["pcm.path","store"]]' ]
  [ "$(q '[.methods[] | select(has("x-anfs-cache"))] | length')" = 1 ]
  # anfsd's table carries it as rpc.discover's methods do
  json=$("$ANFS" __rpctable)
  [ "$(q '[.discover.methods[] | select(.["x-anfs-cache"] == "store") | .name]')" = '["pcm.path"]' ]
  sed -i.bak 's/--cache store$/--cache forever/' "$BIN/pcm"
  run "$BIN/pcm" __schema
  [ "$status" -ne 0 ]
  [[ "$output" == *"pcm: cli_cmd path: --cache is store, not 'forever'"* ]] || { echo "$output"; false; }
}

@test "__schema: each param says how it maps (x-anfs-param, an option's x-anfs-option), for a server that maps it itself" {
  mapped_tool
  json=$("$BIN/pcm" __schema)
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '[.methods[0].params[] | [.name, .["x-anfs-param"], .["x-anfs-option"]]]')" = '[["all","flag","--all"],["yes","yes",null],["service","filter","--service"],["ports","filter","--ports"],["up","filter","--up"],["count","filter","--count"],["sort","list","--sort"],["columns","list","--columns"],["limit","list","--limit"],["after","list","--after"],["offset","list","--offset"],["pattern","arg",null]]' ]
  [ "$(q '[.methods[2].params[] | [.name, .["x-anfs-param"], .["x-anfs-option"]]]')" = '[["force","flag","--force"],["to","value","--to"],["yes","yes",null],["service","arg",null],["extra","arg",null]]' ]
  # a short option alone is its letter; passthrough its own kind
  [ "$(q '[.methods[3].params[] | [.name, .["x-anfs-param"], .["x-anfs-option"]]]')" = '[["u","value","-u"],["yes","yes",null],["service","arg",null],["passthrough","passthrough",null]]' ]
}

@test "__rpctable: rpc.discover's document, each tool's executable, the files whose change makes it stale; plumbing, never a method" {
  mapped_tool
  run "$ANFS" __rpctable
  [ "$status" -eq 0 ]
  json=$output
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '.discover.openrpc')" = '"1.3.2"' ]
  [ "$(q '[.discover.methods[] | select(.name == "pcm.up") | .params[] | select(.name == "to") | .["x-anfs-option"]]')" = '["--to"]' ]
  [ "$(q '.bins.pcm')" = "\"$BIN/pcm\"" ]
  # anfs's own commands from its distro (stub_distro's), the others from _ANFS_BIN_DIR
  [ "$(q '.bins.ppm')" = "\"$BATS_TEST_TMPDIR/distro/bin/ppm\"" ]
  [ "$(q '.bins.anfs')" = "\"$BATS_TEST_TMPDIR/distro/bin/anfs\"" ]
  [ "$(q '.bins | has("pmm")')" = false ]
  # anfs's forwarders: anfs package is ppm (anfsd denies a write in both forms)
  [ "$(q '.aliases.package')" = '"ppm"' ]
  [ "$(q '.aliases.iso')" = '"iso"' ]
  [ "$(q '[.watch[] | select(. == "'"$BIN/pcm"'" or . == "'"$ANFS_LIB/methods.sh"'" or . == "'"$HOME/.local/state/anfs/tools/ppm/installed"'")] | length')" = 3 ]
  run rpc <<<"$(req anfs.__rpctable)"
  [ "$output" = "$(fail -32601 '"no method anfs.__rpctable (rpc.discover lists them)"')" ]
  [[ "$(q '[.discover.methods[].name] | join(" ")')" != *rpctable* ]]
}

@test "rpc.discover: each tool's __schema kept by its stamps (the register's cache): asked again, none runs; a changed tool's runs again; the document the same" {
  mapped_tool
  # pcm counts its __schema calls
  sed -i.bak '2a\
[[ "${1:-}" != __schema ]] || echo x >> "'"$BATS_TEST_TMPDIR"'/schemas"' "$BIN/pcm"
  calls() { [[ -f "$BATS_TEST_TMPDIR/schemas" ]] && wc -l < "$BATS_TEST_TMPDIR/schemas" | tr -d ' ' || echo 0; }
  first=$("$ANFS" __rpctable)
  [ "$(calls)" = 1 ]
  [ -f "$HOME/.cache/anfs/tools/anfs/schemas/pcm" ]
  [ -f "$HOME/.cache/anfs/tools/anfs/schemas/pcm.entry" ]
  second=$("$ANFS" __rpctable)
  [ "$(calls)" = 1 ]
  [ "$second" = "$first" ]
  run rpc <<<"$(req rpc.discover)"
  [ "$(calls)" = 1 ]
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":{"openrpc":'*'"name":"pcm.list"'* ]]
  # a changed tool: its schema made again
  sed -i.bak 's/^cli_standard$/cli_cmd restart "Stop, then start" --arg "service"\n&/' "$BIN/pcm"
  third=$("$ANFS" __rpctable)
  [ "$(calls)" = 2 ]
  [[ "$third" == *'"name":"pcm.restart"'* ]]
  [ "$("$ANFS" __rpctable)" = "$third" ]
  [ "$(calls)" = 2 ]
  # a changed library (core's, the test's distro: stub_distro): every tool's made again
  echo '# more' > "$BATS_TEST_TMPDIR/distro/lib/more.sh"
  [ "$("$ANFS" __rpctable)" = "$third" ]
  [ "$(calls)" = 3 ]
  # nothing kept: the same document made from every tool
  rm -rf "$HOME/.cache/anfs/tools/anfs/schemas"
  [ "$("$ANFS" __rpctable)" = "$third" ]
  [ "$(calls)" = 4 ]
}

# anfs-77f675df: a call started the tool twice, once for __argv, once for the command
@test "a tool's method: its mapping kept (<name>.mapping), so a call starts the tool once, for the command; a changed tool or library made again" {
  mapped_tool
  # pcm writes the first word of each start
  sed -i.bak '2a\
echo "${1:-}" >> "'"$BATS_TEST_TMPDIR"'/starts"' "$BIN/pcm"
  starts() { [[ ! -f "$BATS_TEST_TMPDIR/starts" ]] || tr '\n' ' ' < "$BATS_TEST_TMPDIR/starts"; rm -f "$BATS_TEST_TMPDIR/starts"; }
  local up; up=$(req pcm.up '{"service":["a","b"],"force":true,"to":"x y","extra":2}')
  run rpc --grant write <<<"$up"
  [ "$output" = "$(ok '"up"')" ]
  [ "$(starts)" = "__mapping --json " ]
  [ -f "$HOME/.cache/anfs/tools/anfs/schemas/pcm.mapping" ]
  [ "$(cat "$ARGS")" = "$(printf 'a\nb\n2\nforce=true to=x y')" ]
  # kept: the next connections, and the next calls of one, start it for the command alone
  rm "$ARGS"
  run rpc --grant write <<<"$up"
  [ "$output" = "$(ok '"up"')" ]
  [ "$(starts)" = "--json " ]
  [ "$(cat "$ARGS")" = "$(printf 'a\nb\n2\nforce=true to=x y')" ]
  run rpc <<<"$(req pcm.path '{"service":"s"}' 1; req pcm.path '{"service":"t"}' 2)"
  [ "$output" = "$(ok '"/x/s"' 1)"$'\n'"$(ok '"/x/t"' 2)" ]
  [ "$(starts)" = "--json --json " ]
  # params the declarations refuse: the tool's own message, and no start at all
  run rpc <<<"$(req pcm.path '{"nope":1}')"
  [[ "$output" == *'"code":-32602'*"unknown param 'nope'"* ]]
  run rpc <<<"$(req pcm.nothere)"
  [[ "$output" == *'"code":-32601'*"pcm has no command 'nothere'"* ]]
  [ "$(starts)" = "" ]
  # a changed tool: its mapping made again, the new command mapped
  sed -i.bak 's/^cli_standard$/cli_cmd restart "Stop, then start" --arg "service" --grant read\ncmd_restart() { echo "restart $1"; }\n&/' "$BIN/pcm"
  run rpc <<<"$(req pcm.restart '{"service":"s"}')"
  [ "$output" = "$(ok '"restart s"')" ]
  [ "$(starts)" = "__mapping --json " ]
  # a file more in core's library (the test's distro: stub_distro): made again
  echo '# more' > "$BATS_TEST_TMPDIR/distro/lib/more.sh"
  run rpc <<<"$(req pcm.restart '{"service":"s"}')"
  [ "$(starts)" = "__mapping --json " ]
  run rpc <<<"$(req pcm.restart '{"service":"s"}')"
  [ "$(starts)" = "--json " ]
  # a tool that answers no __mapping: its __argv each call, as before
  sed -i.bak 's/^cli_dispatch /[[ "${1:-}" != __mapping ]] || exit 0\n&/' "$BIN/pcm"
  run rpc <<<"$(req pcm.restart '{"service":"s"}')"
  [ "$output" = "$(ok '"restart s"')" ]
  [ "$(starts)" = "__mapping __argv --json " ]
  run rpc <<<"$(req pcm.restart '{"service":"s"}')"
  [ "$(starts)" = "__mapping __argv --json " ]
}

@test "a kept mapping answers as the tool's __argv: each kind of param, the refusals" {
  mapped_tool
  local c w p want got state
  state=$("$BIN/pcm" __mapping)
  [[ "$state" == "declare -"* ]]
  for c in 'up|{"service":["a","b"],"force":true,"to":"x y","yes":false,"extra":2}' 'up|{"service":"a","yes":true}' \
      'down|{"service":"-x"}' 'down|{"service":"s","label":["a","b c"]}' 'down|{"service":"s","label":"one"}' \
      'exec|{"service":"s","u":"root","passthrough":["--","ls","-l"]}' 'run|{"service":"s","cmd":["ls","-l"]}' \
      'list|{"service":["a*","b"],"sort":["-up","service"],"columns":"service","limit":"2","all":true}' \
      'show|{"service":"s","dry_run":true}' 'path|{"service":"s"}' 'path|null' 'up|{}' 'up|{"nope":1}' \
      'up|{"service":"a","force":"yes"}' 'up|{"service":"a","to":["x","y"]}' 'up|{"extra":1}' 'path|[]' 'path|"x"' 'nothere|{}'; do
    w=${c%%|*} p=${c#*|}
    want=$(printf '%s' "$p" | "$BIN/pcm" __argv $w | tr '\0' '|')
    got=$(bash -c 'eval "$1"; source "$2/methods.sh"; printf "%s" "$3" | cli_method_argv $4 | tr "\0" "|"' - "$state" "$LIB" "$p" "$w")
    [ "$got" = "$want" ] || { echo "$w $p: $got, not $want"; return 1; }
  done
}

@test "__mapping holds every declaration __argv reads: the variables of cli_method_argv and of what it calls" {
  run bash -c '
    source "$1/log.sh"; source "$1/table.sh"; source "$1/cli.sh"; source "$1/methods.sh"
    seen=" " todo=(cli_method_argv) vars=""
    while (( ${#todo[@]} )); do
      f=${todo[0]} todo=("${todo[@]:1}")
      [[ "$seen" != *" $f "* ]] || continue
      seen+="$f " body=$(declare -f "$f")
      vars+=" $(grep -oE "\b_?CLI_[A-Z_]+\b" <<< "$body" | sort -u | tr "\n" " ")"
      for g in $(grep -oE "\b(_?_am_[a-z_]+|_?_?cli_[a-z_]+)\b" <<< "$body" | sort -u); do
        [[ "$g" == "$f" ]] || ! declare -F "$g" >/dev/null || todo+=("$g")
      done
    done
    for v in $vars; do [[ " ${_AM_ARGV_VARS//$'"'"'\n'"'"'/ } " == *" $v "* ]] || echo "missing: $v"; done
    echo "read: $seen"' - "$LIB"
  [ "$status" -eq 0 ]
  [[ "$output" == "read: "*" cli_method_argv "*" _am_params "* ]]
  [[ "$output" != *missing* ]]
}

@test "anfs rpc's start declares its own command alone: a tool's method none of anfs's, anfs's own methods all of them, once" {
  mapped_tool
  # how often anfs's commands were declared in a run (its trace: its first one's), and what it answered
  declared() { PS4='+ ' bash -x "$ANFS" rpc "${@:2}" <<<"$1" 2>&1 >"$BATS_TEST_TMPDIR/out" | grep -cE "^\++ cli_cmd 'organization list' " || true; }
  [ "$(declared "$(req pcm.path '{"service":"s"}')")" = 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/out")" = "$(ok '"/x/s"')" ]
  [ "$(declared "$(req pcm.path '{"service":"s"}')" --grant write)" = 0 ]
  [ "$(declared "$(req anfs.version.show)")" = 1 ]
  [[ "$(cat "$BATS_TEST_TMPDIR/out")" == '{"jsonrpc":"2.0","id":1,"result":{"version":'* ]]
  # a tool's, then anfs's, then rpc.discover, in one connection: declared once, when first needed
  [ "$(declared "$(req pcm.path '{"service":"s"}' 1; req anfs.kind.list '{}' 2; req rpc.discover '{"method":"anfs.kind.*"}' 3)")" = 1 ]
  run cat "$BATS_TEST_TMPDIR/out"
  [ "${lines[0]}" = "$(ok '"/x/s"' 1)" ]
  [[ "${lines[1]}" == '{"jsonrpc":"2.0","id":2,"result":[{"kind":'* ]]
  [[ "${lines[2]}" == '{"jsonrpc":"2.0","id":3,"result":{"openrpc":'*'"name":"anfs.kind.list"'* ]]
  # what anfs forwards is known to a call of it: anfs package is ppm's
  run rpc <<<"$(req anfs.package.list)"
  [[ "$output" == *'"code":-32601'*"anfs package is ppm's (ppm.<command>)"* ]]
  # any other line declares everything first, as every command does: rpc's help
  run "$ANFS" rpc --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"The toolkit's API"* ]]
}

@test "rpc.discover: the tools' __schema run side by side, not one after another" {
  (( $(getconf _NPROCESSORS_ONLN) > 1 )) || skip "one CPU: one at a time"
  mapped_tool
  sed 's/CLI_TOOL=pcm /CLI_TOOL=pmm /' "$BIN/pcm" > "$BIN/pmm"; chmod +x "$BIN/pmm"
  # each, asked for its schema, waits up to 5 s for the other to have been asked
  local t o
  for t in pcm pmm; do
    o=pmm; [[ "$t" == pcm ]] || o=pcm
    sed -i.bak '2a\
if [[ "${1:-}" == __schema ]]; then touch "'"$BATS_TEST_TMPDIR/$t"'.asked"; for _i in $(seq 50); do [[ -f "'"$BATS_TEST_TMPDIR/$o"'.asked" ]] \&\& break; sleep 0.1; done; [[ -f "'"$BATS_TEST_TMPDIR/$o"'.asked" ]] \&\& echo saw > "'"$BATS_TEST_TMPDIR/$t"'.saw"; fi' "$BIN/$t"
  done
  json=$("$ANFS" __rpctable)
  [[ "$json" == *'"name":"pcm.list"'* && "$json" == *'"name":"pmm.list"'* ]]
  [ -f "$BATS_TEST_TMPDIR/pcm.saw" ]
  [ -f "$BATS_TEST_TMPDIR/pmm.saw" ]
}

@test "rpc.discover: each method's tool, package and source (ppm's tracker), each tool's summary, an action's Messages" {
  mapped_tool
  # the organisation anfs, its source anfs/kernel holding both packages
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources/anfs/kernel/packages/pcm" "$HOME/.local/share/anfs/sources/anfs/kernel/packages/core"
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    sources:\n      kernel: {origin: system}\n' > "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/state/anfs/tools/ppm/installed/anfs"
  printf 'version: 0.3.0\nfiles:\n  - ".config/anfs/tools/pcm/pcm.env"\n  - ".local/bin/pcm"\n' > "$HOME/.local/state/anfs/tools/ppm/installed/anfs/pcm.yml"
  printf 'version: 0.2.0\nfiles:\n  - ".local/bin/anfs"\n  - ".local/lib/anfs/"\n' > "$HOME/.local/state/anfs/tools/ppm/installed/anfs/core.yml"
  run rpc <<<"$(req rpc.discover)"
  [ "$status" -eq 0 ]
  json=$output
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  m() { q ".result.methods[] | select(.name == \"$1\") | [.[\"x-anfs-tool\"], .[\"x-anfs-package\"], .[\"x-anfs-source\"]]"; }
  [ "$(m pcm.down)" = '["pcm","anfs/pcm","anfs/kernel"]' ]
  [ "$(m rpc.discover)" = '["anfs","anfs/core","anfs/kernel"]' ]
  [ "$(m anfs.source.list)" = '["anfs","anfs/core","anfs/kernel"]' ]
  # a tool no package installed: no package, no source
  [ "$(m ppm.list)" = '["ppm",null,null]' ]
  [ "$(q '.result["x-anfs-tools"].pcm')" = '{"summary":"containers: the services","description":"What more there is.","version":"0.3.0","package":"anfs/pcm","source":"anfs/kernel"}' ]
  [ "$(q '.result["x-anfs-tools"].anfs | [.package, (.summary | tag)]')" = '["anfs/core","!!str"]' ]
  [ "$(q '.result.components.schemas.Messages.anyOf[0].items')" = '{"$ref":"#/components/schemas/Message"}' ]
  [ "$(q '.result.components.schemas.Message.properties | keys | length')" = 11 ]
  [ "$(q '.result.components.schemas.Page.properties | keys')" = '["rows","total","offset","next_cursor"]' ]
  # every result has a schema, but the stub ppm's undeclared reads
  [ "$(q '[.result.methods[] | select((.result.schema | length) == 0) | .name]')" = '["ppm.list","ppm.path","ppm.show","ppm.own","ppm.validate"]' ]
}

@test "__grant: the declaration's, cli_cmd --grant read or a write; --grant-write-if's option makes a read a write" {
  mapped_tool
  g() { "$BIN/pcm" __grant "$@" | tr '\0' '|'; }
  [ "$(g list -a)" = 'read|list|' ]
  [ "$(g ls)" = 'read|list|' ]
  [ "$(g -d up x --force)" = 'write|up|' ]
  [ "$(g nope)" = 'unknown|nope|' ]
  [ "$(g)" = 'read||' ]
  [ "$(g help up)" = 'read||' ]
  cat >> "$BIN/pcm" <<'SH'
SH
  sed -i.bak 's/^cli_standard$/cli_cmd logs "Logs" --grant read --grant-write-if follow --opt "-f --follow: Keep printing"\ncli_standard/' "$BIN/pcm"
  [ "$(g logs)" = 'read|logs|' ]
  [ "$(g logs -f)" = 'write|logs|' ]
  [ "$(g logs --follow)" = 'write|logs|' ]
  [ "$(g logs -- -f)" = 'read|logs|' ]
}

@test "rpc.discover: the OpenRPC document, the API's methods and each tool's, each with its grant and streaming" {
  mapped_tool
  run rpc <<<"$(req rpc.discover)"
  [ "$status" -eq 0 ]
  json=$output
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '[.jsonrpc, .id, .result.openrpc, (.result.info.version | tag)]')" = '["2.0",1,"1.3.2","!!str"]' ]
  [ "$(q '[.result.methods[0:4][].name]')" = '["rpc.discover","anfs.version.show","anfs.call.create","anfs.call.show"]' ]
  [ "$(q '[.result.methods[] | select(.name == "anfs.run")] | length')" = 0 ]
  # every method is stable or experimental: the API's own and anfs's experimental, pcm path stable
  [ "$(q '[.result.methods[] | select(.["x-anfs-stability"] != "experimental" and .["x-anfs-stability"] != "stable")] | length')" = 0 ]
  [ "$(q '[.result.methods[] | select(.["x-anfs-stability"] == "stable") | .name]')" = '["pcm.path"]' ]
  [ "$(q '[.result.methods[] | select(.name | test("^pcm\\.")) | select(.name | test("[.]git[.]|[.]validate$") | not) | [.name, .["x-anfs-grant"]]]')" = '[["pcm.list","read"],["pcm.show","read"],["pcm.up","write"],["pcm.exec","write"],["pcm.down","write"],["pcm.path","read"],["pcm.run","write"]]' ]
  [ "$(q '[.result.methods[] | select(.name == "ppm.install" or .name == "ppm.list") | .["x-anfs-grant"]]')" = '["read","write"]' ]
  # anfs's own validate family (declared on first use) is listed too
  [ "$(q '[.result.methods[] | select(.name | test("^anfs\\.[a-z.]*validate$")) | .name] | sort')" = '["anfs.config.validate","anfs.event.validate","anfs.feed.validate","anfs.installation.validate","anfs.source.validate","anfs.validate"]' ]
  # and called: its methods run in anfs's own process
  run rpc <<<"$(req anfs.config.validate)"
  [ "$status" -eq 0 ] && [[ "$output" == *'"result":'* && "$output" != *'"error":'* ]] || { echo "$output"; false; }
  [ "$(q '[.result.methods[] | select(.name == "pcm.up") | .params[-2:][].name]')" = '["streaming","rpc_timeout"]' ]
  [ "$(q '.result.methods[] | select(.name == "pcm.up") | .params[-1].schema')" = '{"type":"integer","minimum":1}' ]
  # the default limit, the API's (ANFS_RPC_TIMEOUT, else 60); a method declares its most
  [ "$(q '.result.info["x-anfs-timeout"]')" = 60 ]
  [ "$(q '.result.methods[] | select(.name == "pcm.up") | .["x-anfs-timeout"]')" = 300 ]
  [ "$(q '.result.methods[] | select(.name == "pcm.down") | has("x-anfs-timeout")')" = false ]
  # what is refused is left out: anfs rpc, implode, anfs's names for the tools
  [ "$(q '[.result.methods[] | select(.name == "anfs.rpc" or .name == "anfs.implode" or .name == "anfs.package" or .name == "anfs.space")] | length')" = 0 ]
  [ "$(q '.result.components.errors.NeedsTerminal.code')" = 77 ]
  # not found and no store, codes of their own (log.sh's ANFS_EX_NOTFOUND, ANFS_EX_NOSTORE)
  [ "$(q '[.result.components.errors.NotFound.code, .result.components.errors.NoStore.code]')" = "[66,68]" ]
  [ "$(q '[.result.methods[] | select(.name == "anfs.source.list")] | length')" = 1 ]
  # a secret's param says so (cli_cmd --sensitive): the push subscription's auth, not its label
  [ "$(q '[.result.methods[] | select(.name == "anfs.subscription.create") | .params[] | select(.["x-anfs-sensitive"]) | .name]')" = '["auth"]' ]
}

@test "rpc.discover's method: only the methods a name or a glob matches, and their tools; a bad one is invalid params" {
  mapped_tool
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  run rpc <<<"$(req rpc.discover '{"method":"pcm.*"}')"
  [ "$status" -eq 0 ]
  json=$output
  [ "$(q '[.result.methods[].name] | map(select(test("^pcm\\.") | not)) | length')" = 0 ]
  [ "$(q '[.result.methods[] | select(.name == "pcm.up")] | length')" = 1 ]
  [ "$(q '.result["x-anfs-tools"] | keys')" = '["pcm"]' ]
  [ "$(q '.result.info["x-anfs-timeout"]')" = 60 ]
  run rpc <<<"$(req rpc.discover '{"method":["ppm.list","rpc.discover","*.nope"]}')"
  json=$output
  [ "$(q '[.result.methods[].name]')" = '["rpc.discover","ppm.list"]' ]
  [ "$(q '.result["x-anfs-tools"] | keys')" = '["anfs","ppm"]' ]
  # rpc.discover's own param
  [ "$(q '.result.methods[0].params[0].name')" = '"method"' ]
  for p in '{"method":3}' '{"method":[]}' '{"method":["ok",1]}' '{"method":"a b"}' '{"nope":1}'; do
    run rpc <<<"$(req rpc.discover "$p")"
    [ "$(printf '%s' "$output" | yq -p json '.error.code')" = -32602 ] || { echo "$p: $output"; false; }
  done
  run rpc <<<"$(req rpc.discover '{}')"
  json=$output
  [ "$(q '[.result.methods[] | select(.name == "ppm.list" or .name == "pcm.up")] | length')" = 2 ]
}
