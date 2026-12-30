#!/usr/bin/env bats
# anfsd's toolkit API (anfs-rgori) answers as anfs rpc does: the same requests piped to both,
# `anfs rpc --grant G` and `anfsd rpc serve --stdio --grant G`, the same lines back (sorted: anfsd
# answers concurrently, in the order runs finish). The anfsd is ANFSD_RPC_BIN, one built from
# anfs-io/runtime (go build -o ... ./cmd/anfsd); without it the tests skip. A temp $HOME; ppm is
# a stub built like a real tool, in $_ANFS_BIN_DIR. Nothing here touches a real tool or socket.
# Run: ANFSD_RPC_BIN=<anfsd> bats packages/anfsd/tests/rpcd.bats </dev/null

load ../../core/tests/distro

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  [[ -n "${ANFSD_RPC_BIN:-}" && -x "${ANFSD_RPC_BIN:-}" ]] || skip "ANFSD_RPC_BIN: an anfsd built from anfs-io/runtime"
  "$ANFSD_RPC_BIN" rpc check >/dev/null 2>&1 || skip "ANFSD_RPC_BIN serves no toolkit API"
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools"
  ln -s "$REPO/distro/bin/anfs" "$BIN/anfs"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$BIN:$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_RUNTIME_DIR ANFS_JSON ANFS_STATE_HOME
  unset ANFS_RPC ANFS_RPC_TIMEOUT SUDO_ASKPASS ANFS_ANFSD_RPC ANFS_ANFSD_RPC_MAX ANFS_ANFSD_RPC_PORT
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1 ANFS_RPC_TIMEOUT=3
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=ppm CLI_VERSION=0.2.5
cli_cmd list "Packages" --alias ls --grant read --opt "-a --all: Every one" --table "NAME:name V:v#"
cli_cmd show "Its arguments" --arg "what..." --grant read --opt "--to SPEC: Where" --opt "--label TEXT...: Labels"
cli_cmd install "An action" --opt "-y --yes: Do not ask" --arg "what..."
cli_cmd remove "Asks first" --arg "what"
cli_cmd fail "Fails" --grant read
cli_cmd quiet "Prints nothing"
cli_cmd text "Text" --grant read --result text
cli_cmd lines "JSON Lines" --grant read
cli_cmd logs "A log" --grant read --grant-write-if follow --opt "-f --follow: Keep printing"
cli_cmd hang "Hangs" --grant read
cli_cmd wait "Hangs; a call may ask for 2 s" --grant read --timeout 2
cli_cmd login "Signs in" --grant terminal
cli_cmd implode "Removes everything" --opt "-y --yes: Do not ask"
cli_cmd refuse "Refuses a param" --grant read --arg "what"
cli_cmd missing "Dies with a next:" --grant read --arg "what"
cli_cmd exec "As pcm exec" --passthrough --grant read --arg "service" --arg "cmd..." --opt "-u USER: As"
# two JSON values (a table each): text, as anfs rpc makes it
cmd_list() { anfs_row "core/a b" 1 | anfs_table; anfs_row "x\"y é" 2.50 | anfs_table; }
cmd_show() { printf '{"args":['; local s="" a; for a; do printf '%s"%s"' "\$s" "\$a"; s=,; done; printf '],"to":"%s","label":"%s"}\n' "\${CLI_OPT[to]:-}" "\${CLI_OPT[label]:-}"; }
cmd_install() { anfs_note "starting"; for w; do anfs_item "\$w" installed; done; anfs_summary "Installed \$#"; echo "text on stderr" >&2; }
cmd_remove() { anfs_confirm "remove deletes \$1" "Remove?"; echo "removed \$1"; }
cmd_fail() { echo first >&2; echo "the last line" >&2; exit 3; }
cmd_quiet() { :; }
cmd_text() { printf 'one\\ttwo\\n"three"\\n'; }
cmd_lines() { anfs_info "No services"; anfs_next "anfs source list"; }
cmd_logs() { echo "a log line"; }
cmd_hang() { sleep 20; }
cmd_wait() { sleep 20; }
cmd_login() { echo signed; }
cmd_implode() { echo imploded; }
cmd_refuse() { echo "checking \$1" >&2; cli_field_err --exit 75 what unknown "no tenant '\$1'"; }
cmd_missing() { anfs_die_next "ppm list" "no package '\$1'"; }
cmd_exec() { printf '%s\n' "\$@"; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/ppm"
  stub_distro
  REQS="$BATS_TEST_TMPDIR/reqs"
}

req() { printf '{"jsonrpc":"2.0","id":%s,"method":"%s"%s}\n' "$1" "$2" "${3:+,\"params\":$3}"; }

# both answers to $REQS under grant $1, sorted; the same, or the difference. $2: how many anfsd
# ran itself, then how many it handed to anfs rpc
same() {
  local g="$1"
  "$BIN/anfs" rpc --grant "$g" < "$REQS" | sort > "$BATS_TEST_TMPDIR/cli"
  "$ANFSD_RPC_BIN" rpc serve --stdio --grant "$g" < "$REQS" 2>"$BATS_TEST_TMPDIR/anfsd.log" | sort > "$BATS_TEST_TMPDIR/anfsd"
  diff "$BATS_TEST_TMPDIR/cli" "$BATS_TEST_TMPDIR/anfsd" || { cat "$BATS_TEST_TMPDIR/anfsd.log"; return 1; }
  [ -s "$BATS_TEST_TMPDIR/cli" ]
  grep -q "rpc: stopped ($2 by anfs rpc)" "$BATS_TEST_TMPDIR/anfsd.log" || { cat "$BATS_TEST_TMPDIR/anfsd.log"; return 1; }
}

@test "reads, text, JSON Lines, failures, a 77 and the params' mapping: what anfs rpc answers" {
  {
    req 1 ppm.list
    req 2 ppm.list '{"all":true,"name":["core/*","x*"],"sort":["-v","name"],"columns":"name"}'
    req 3 ppm.show '{"what":["a b","$(x); y"],"to":"there","label":["l1","l2"]}'
    req '"s"' ppm.show '{"what":"-dash"}'
    req 5 ppm.text
    req 6 ppm.lines
    req 7 ppm.fail
    req 8 ppm.logs
    req 9 ppm.show '{"what":"x","to":1.50}'
    req 10 ppm.show '{"what":"x","yes":true}'
  } > "$REQS"
  # 1.50 is the CLI's (yq writes it 1.5)
  same read "9 requests run here, 1"
}

@test "what anfsd hands to anfs rpc: a write under the read grant, terminal, implode, a write-if, bad params, the built-ins, malformed lines" {
  {
    req 1 ppm.install '{"what":"a"}'
    req 2 ppm.login
    req 3 ppm.implode
    req 4 ppm.logs '{"follow":true}'
    req 5 ppm.show '{}'
    req 6 ppm.show '{"what":"a","nope":1}'
    req 7 ppm.show '{"what":"a","to":["x","y"]}'
    req 8 ppm.list '{"streaming":"yes"}'
    req 9 nope.list
    req 10 anfs.version.show
    req 11 anfs.call.show '{"name":"none"}'
    req 12 rpc.nothing
    echo 'not json'
    echo '[1]'
    echo '{"jsonrpc":"1.0","id":13,"method":"ppm.list"}'
    echo '{"jsonrpc":"2.0","id":true,"method":"ppm.list"}'
    echo '{"jsonrpc":"2.0","id":14,"method":"ppm.list","params":[1]}'
    echo '{"jsonrpc":"2.0","method":"ppm.install","params":{"what":"a"}}'
    echo '{"run":["ppm","list"]}'
  } > "$REQS"
  # the notification is neither run nor answered, by either
  same read "0 requests run here, 18"
}

@test "actions under the write grant: their JSON Lines, nothing printed, a confirm without yes (77)" {
  {
    req 1 ppm.install '{"what":["a","b"],"yes":true}'
    req 2 ppm.quiet
    req 3 ppm.remove '{"what":"x"}'
    req 4 ppm.install '{"what":"c","streaming":true}'
    req 5 ppm.list '{"streaming":true}'
  } > "$REQS"
  same write "5 requests run here, 0"
}

@test "the timeout: 124, the same error" {
  req 1 ppm.hang > "$REQS"
  ANFS_RPC_TIMEOUT=1 same read "1 requests run here, 0"
}

@test "the time limit: the default unless a call asks, up to its method's most; the same answers" {
  {
    req 1 ppm.wait
    req 2 ppm.wait '{"rpc_timeout":30}'
    req 3 ppm.hang '{"rpc_timeout":30}'
    req 4 ppm.list '{"rpc_timeout":2}'
    req 5 ppm.wait '{"rpc_timeout":0}'
  } > "$REQS"
  # the bad timeout is the CLI's to refuse
  ANFS_RPC_TIMEOUT=1 same read "4 requests run here, 1"
  grep -qF '"id":2,"error":{"code":124,"message":"timed out after 2s"' "$BATS_TEST_TMPDIR/anfsd"
  grep -qF '"id":1,"error":{"code":124,"message":"timed out after 1s"' "$BATS_TEST_TMPDIR/anfsd"
}

@test "anfsd ran the reads itself: one process each, no anfs rpc" {
  { req 1 ppm.show '{"what":"a"}'; req 2 ppm.text; } > "$REQS"
  # anfs rpc is not run: a PATH whose anfs fails for anything but __rpctable
  local fake="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$fake"
  printf '#!/bin/sh\n[ "$1" = __rpctable ] && exec "%s" "$@"\necho "anfs $*: not expected" >&2; exit 9\n' "$BIN/anfs" > "$fake/anfs"
  chmod +x "$fake/anfs"
  PATH="$fake:$PATH" run "$ANFSD_RPC_BIN" rpc serve --stdio < "$REQS"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"id":1,"result":{"args":["a"],"to":"","label":""}'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'"id":2,"result":"one\ttwo\n\"three\""'* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"not expected"* ]]
}

@test "a streaming call's lines with their stream, a refusal the tool's own error, a next: its member, -- before a passed command: the same" {
  {
    req 1 ppm.install '{"what":["a","b"],"streaming":true}'
    req 2 ppm.refuse '{"what":"x"}'
    req 3 ppm.refuse '{"what":"x","streaming":true}'
    req 4 ppm.missing '{"what":"x"}'
    req 5 ppm.exec '{"service":"s","cmd":["wget","-qO-","http://x"]}'
    req 6 ppm.fail '{"streaming":true}'
  } > "$REQS"
  same write "6 requests run here, 0"
  grep -qF '"params":{"id":1,"stream":"stderr","out":"text on stderr"}' "$BATS_TEST_TMPDIR/cli"
  grep -qF '"id":2,"error":{"code":75,"message":"no tenant '"'"'x'"'"'","data":{"exit":75,"command":["ppm","refuse","x"],"stderr":' "$BATS_TEST_TMPDIR/cli"
  grep -qF '"field":"what","code":"unknown"}}}' "$BATS_TEST_TMPDIR/cli"
  grep -qF '"next":"ppm list"}}}' "$BATS_TEST_TMPDIR/cli"
  grep -qF '"id":5,"result":"s\n--\nwget\n-qO-\nhttp://x"' "$BATS_TEST_TMPDIR/cli"
}
