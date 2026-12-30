#!/usr/bin/env bats
# lib/anfs/log.sh: what a tool says and the log every tool writes; and the options cli.sh gives
# every tool before its command (-d/--debug, --trace, --time).
# Run: bats packages/core/tests/

load not

bats_require_minimum_version 1.5.0

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/state"
  LOG="$ANFS_STATE_HOME/anfs.log"
  unset ANFS_DEBUG ANFS_TRACE ANFS_TIME ANFS_LOG DEMO_DEBUG NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_QUIET ANFS_VERBOSE
  # A tool the way the real ones are built: the library, cli.sh, one command
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo
cli_cmd say "Say something" --arg "level" --arg "msg"
cmd_say() {
  case "\$1" in
    info) anfs_info "\$2" ;;
    warn) anfs_warn "\$2" ;;
    debug) anfs_debug "\$2" ;;
    die) anfs_die "\$2" ;;
    fail) anfs_fail 73 "\$2" ;;
  esac
}
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

@test "info goes to stdout, unprefixed and unlogged" {
  run --separate-stderr "$TOOL" say info hello
  [ "$output" = "hello" ]
  [ -z "$stderr" ]
  # Only the start line (the invocation) mentions it
  run grep -c hello "$LOG"
  [ "$output" = "1" ]
}

@test "warn goes to stderr with the tool's name, and to the log" {
  run --separate-stderr "$TOOL" say warn careful
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$stderr" = "demo: warning: careful" ]
  grep -Eq '^[0-9T:+-]+ demo\[[0-9]+\] warn: careful$' "$LOG"
}

@test "die exits 1 and fail exits with its code, both logged as errors" {
  run "$TOOL" say die broken
  [ "$status" -eq 1 ]
  [ "$output" = "demo: broken" ]
  run "$TOOL" say fail exists
  [ "$status" -eq 73 ]
  [ "$output" = "demo: exists" ]
  grep -q 'demo\[[0-9]*\] error: broken$' "$LOG"
  grep -q 'demo\[[0-9]*\] error: exists (exit 73)$' "$LOG"
}

@test "not found and no store exit with codes of their own: 66 and 68 (sysexits' NOINPUT, NOHOST)" {
  run bash -c "source '$LIB/log.sh'; echo \$ANFS_EX_NOTFOUND \$ANFS_EX_NOSTORE"
  [ "$output" = "66 68" ]
  run bash -c "source '$LIB/log.sh'; ANFS_LOG_TOOL=demo; anfs_fail_next \"\$ANFS_EX_NOTFOUND\" 'demo list' 'x: no such thing'"
  [ "$status" -eq 66 ]
  [[ "$output" == *"x: no such thing"* ]]
  run bash -c "source '$LIB/log.sh'; anfs_fail \"\$ANFS_EX_NOSTORE\" 'no document store here'"
  [ "$status" -eq 68 ]
}

@test "debug is always logged, and shown only when debugging is on" {
  run "$TOOL" say debug quiet
  [ -z "$output" ]
  grep -q 'debug: quiet$' "$LOG"
  run "$TOOL" -d say debug loud
  [ "$output" = "demo: debug: loud" ]
  run "$TOOL" --debug say debug loud
  [ "$output" = "demo: debug: loud" ]
}

@test "ANFS_DEBUG is every tool's, ANFS_<TOOL>_DEBUG one tool's; false and 0 are off" {
  ANFS_DEBUG=1 run "$TOOL" say debug a
  [ "$output" = "demo: debug: a" ]
  ANFS_DEMO_DEBUG=true run "$TOOL" say debug b
  [ "$output" = "demo: debug: b" ]
  ANFS_OTHER_DEBUG=true run "$TOOL" say debug c
  [ -z "$output" ]
  ANFS_DEBUG=false DEMO_DEBUG=0 run "$TOOL" say debug d
  [ -z "$output" ]
}

@test "-d is exported, so a tool this one runs debugs too" {
  cat >> "$TOOL" <<'SH'
SH
  sed -i.bak 's|^cli_dispatch.*|cli_cmd env "Print ANFS_DEBUG as a child sees it"\ncmd_env() { bash -c "echo child=\\${ANFS_DEBUG:-unset}"; }\ncli_dispatch "$@"|' "$TOOL"
  run "$TOOL" -d env
  [ "$output" = "child=true" ]
  run "$TOOL" env
  [ "$output" = "child=unset" ]
}

@test "the options are listed in help, and only read before the command" {
  run "$TOOL" help
  [[ "$output" == *"-d, --debug"* ]]
  [[ "$output" == *"--trace"* ]]
  # After the command, -d is the command's to take or refuse
  run "$TOOL" say debug -d
  [ "$status" -eq 64 ]
}

@test "--trace traces with file, line and function" {
  run "$TOOL" --trace say info x
  [ "$status" -eq 0 ]
  [[ "$output" == *"+ demo:"*":cmd_say: anfs_info x"* ]]
}

@test "every invocation logs one start line with its arguments" {
  "$TOOL" say info "two words"
  run grep -c ' start: ' "$LOG"
  [ "$output" = "1" ]
  grep -q 'demo\[[0-9]*\] start: [0-9]*-[0-9]* say info two words$' "$LOG"
}

@test "the start line masks the value of an option declared --sensitive, in either form" {
  cat > "$BATS_TEST_TMPDIR/keep" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=keep
cli_cmd keep "Keep a secret" --opt "--auth KEY: The secret" --opt "--label TEXT: Its name" --sensitive auth
cmd_keep() { :; }
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/keep"
  "$BATS_TEST_TMPDIR/keep" keep --auth s3cr3t-value --label mine
  "$BATS_TEST_TMPDIR/keep" keep --auth=s3cr3t-value
  run grep -c s3cr3t "$LOG"
  [ "$output" = 0 ]
  grep -q 'start: [0-9]*-[0-9]* keep --auth <sensitive> --label mine$' "$LOG"
  grep -q 'start: [0-9]*-[0-9]* keep --auth=<sensitive>$' "$LOG"
  # one that is no option of the command is the tool's bug, at load
  sed -i.bak 's/--sensitive auth/--sensitive token/' "$BATS_TEST_TMPDIR/keep"
  run "$BATS_TEST_TMPDIR/keep" keep
  [ "$status" -eq 64 ]
  [[ "$output" == *"--sensitive token: it has no option --token"* ]]
}

@test "every invocation ends with an end line: the start line's id and the exit status" {
  "$TOOL" say info x
  run "$TOOL" say fail y
  local id
  id=$(awk '/ start: / { print $4; exit }' "$LOG")
  [[ "$id" =~ ^[0-9]+-[0-9]+$ ]]
  grep -q "demo\[${id%-*}\] end: $id 0\$" "$LOG"
  [ "$(grep -c ' end: [0-9]*-[0-9]* 73$' "$LOG")" = 1 ]
  [ "$(grep -c ' end: ' "$LOG")" = 2 ]
}

@test "the end line keeps the tool's own EXIT trap and its exit status" {
  sed -i.bak 's|^CLI_TOOL=demo$|CLI_TOOL=demo; trap "echo cleaned >\&2" EXIT|' "$TOOL"
  run "$TOOL" say fail z
  [ "$status" -eq 73 ]
  [[ "$output" == *cleaned* ]]
  grep -q ' end: [0-9]*-[0-9]* 73$' "$LOG"
}

@test "anfs_on_exit inside a command: its cleanup runs and the end line is kept" {
  sed -i.bak 's|^    fail) anfs_fail 73 "\$2" ;;$|    fail) anfs_fail 73 "\$2" ;;\n    tidy) anfs_on_exit "echo tidied >\&2"; anfs_fail 73 "\$2" ;;|' "$TOOL"
  grep -q 'tidy)' "$TOOL"
  run "$TOOL" say tidy z
  [ "$status" -eq 73 ]
  [[ "$output" == *tidied* ]]
  grep -q ' end: [0-9]*-[0-9]* 73$' "$LOG"
}

@test "anfs_on_exit before logging starts is a plain EXIT trap, and '' clears it" {
  run bash -c "source '$LIB/log.sh'; anfs_on_exit 'echo bye'; true"
  [ "$output" = bye ]
  run bash -c "source '$LIB/log.sh'; anfs_on_exit 'echo bye'; anfs_on_exit ''; true"
  [ -z "$output" ]
}

@test "anfs_confirm without a terminal and without -y exits 77, message unchanged" {
  cat >> "$TOOL.ask" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo
cli_cmd rm "Asks" --opt "-y --yes: Do not ask"
cmd_rm() { anfs_confirm "rm deletes it" "Remove?"; echo done; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL.ask"
  run "$TOOL.ask" rm </dev/null
  [ "$status" -eq 77 ]
  [ "$output" = "demo: rm deletes it; pass -y to confirm without a terminal" ]
  run "$TOOL.ask" rm -y </dev/null
  [ "$output" = done ]
}

@test "no colour codes in the log, or on a stderr that is not a terminal" {
  run "$TOOL" -d say debug plain
  [[ "$output" != *$'\033'* ]]
  not grep -q $'\033' "$LOG"
}

@test "past the cap the log becomes anfs.log.1, replacing the last one" {
  mkdir -p "$ANFS_STATE_HOME"
  echo old-generation > "$LOG.1"
  head -c 2000 /dev/zero | tr '\0' 'x' > "$LOG"
  ANFS_LOG_MAX=1000 "$TOOL" say warn after
  [ "$(wc -c < "$LOG.1" | tr -d ' ')" = "2000" ]
  grep -q 'warn: after$' "$LOG"
  not grep -q xxxx "$LOG"
}

@test "ANFS_LOG=off writes no file" {
  ANFS_LOG=off run "$TOOL" say warn x
  [ "$output" = "demo: warning: x" ]
  [ ! -e "$ANFS_STATE_HOME" ]
}

@test "a log that cannot be written is not an error" {
  mkdir -p "$ANFS_STATE_HOME"
  mkdir "$LOG"
  run "$TOOL" say warn still
  [ "$status" -eq 0 ]
  [ "$output" = "demo: warning: still" ]
}

# --- 06-ux-review: colour, next:, an action's lines, the run's log -----------------------------

@test "colour: anfs_die's tool name red, anfs_warn's warning: yellow, on a terminal only; the words the same" {
  ANFS_LOG=off run bash -c "source '$LIB/log.sh'; CLI_TOOL=demo; anfs_warn 'look out'; anfs_die 'it broke'"
  [ "$status" -eq 1 ]
  [ "$output" = $'demo: warning: look out\ndemo: it broke' ]
  CLICOLOR_FORCE=1 ANFS_LOG=off run bash -c "source '$LIB/log.sh'; CLI_TOOL=demo; anfs_warn 'look out'; anfs_die 'it broke'"
  [ "$output" = $'demo: \033[33mwarning:\033[0m look out\n\033[31mdemo:\033[0m it broke' ]
  NO_COLOR=1 CLICOLOR_FORCE=1 ANFS_LOG=off run bash -c "source '$LIB/log.sh'; CLI_TOOL=demo; anfs_die 'it broke'"
  [ "$output" = "demo: it broke" ]
}

@test "anfs_next: next: <command>, stdout or stderr (--err), the command cyan on a terminal" {
  run --separate-stderr bash -c "source '$LIB/log.sh'; anfs_next 'pcm list'; anfs_next --err 'pcm -h'; anfs_next ''"
  [ "$output" = "next: pcm list" ]
  [ "$stderr" = "next: pcm -h" ]
  CLICOLOR_FORCE=1 run bash -c "source '$LIB/log.sh'; anfs_next 'pcm list'"
  [ "$output" = $'next: \033[36mpcm list\033[0m' ]
}

@test "anfs_die_next, anfs_fail_next: the error, then next:, then the exit" {
  ANFS_LOG=off run bash -c "source '$LIB/log.sh'; CLI_TOOL=ppm; anfs_die_next 'ppm list' \"package 'x' not found\""
  [ "$status" -eq 1 ]
  [ "$output" = $'ppm: package \'x\' not found\nnext: ppm list' ]
  ANFS_LOG=off run bash -c "source '$LIB/log.sh'; CLI_TOOL=ppm; anfs_fail_next 69 'ppm install core/podman' 'podman is missing'"
  [ "$status" -eq 69 ]
  [ "${lines[1]}" = "next: ppm install core/podman" ]
}

@test "anfs_item, anfs_summary: aligned lines per thing, a failed verb red on a terminal" {
  run bash -c "source '$LIB/log.sh'; anfs_item_width core/podman core/pcm; anfs_item core/podman installed 0.3.1; anfs_item core/pcm updated '0.4.3 → 0.5.0'; anfs_item core/x skipped; anfs_summary 'Installed 2 packages'"
  [ "${lines[0]}" = "  core/podman   installed  0.3.1" ]
  [ "${lines[1]}" = "  core/pcm      updated    0.4.3 → 0.5.0" ]
  [ "${lines[2]}" = "  core/x        skipped" ]
  [ "${lines[3]}" = "Installed 2 packages" ]
  CLICOLOR_FORCE=1 run bash -c "source '$LIB/log.sh'; anfs_item core/podman failed 'exit 1'"
  [ "$output" = $'  core/podman   \033[31mfailed\033[0m     exit 1' ]
}

@test "anfs_run: the child's output in the run's log, not on the terminal; -v shows it indented" {
  run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=ppm; anfs_run 'say' -- echo hello; echo rc=\$?; echo \"\$_ANFS_RUN_LOG\""
  [ "${lines[0]}" = "rc=0" ]
  [ -z "$stderr" ]
  [[ "${lines[1]}" == "$ANFS_STATE_HOME/runs/ppm-"*.log ]]
  grep -qx hello "${lines[1]}"
  ANFS_VERBOSE=true run bash -c "source '$LIB/log.sh'; anfs_run 'say' -- echo hello"
  [ "$output" = "                hello" ]
}

@test "anfs_run: on failure, the last 10 lines and the log's path, under the thing's line; the exit status kept" {
  run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=ppm _ANFS_RUN_DEFER=true
    anfs_item_width core/podman
    anfs_run 'brew' -- bash -c 'for i in \$(seq 1 12); do echo line \$i; done; exit 3' || { echo rc=\$?; anfs_item core/podman failed 'brew exited 3'; }"
  [ "${lines[0]}" = "rc=3" ]
  [ "${lines[1]}" = "  core/podman   failed     brew exited 3" ]
  # (bats trims the first line's leading spaces)
  [ "$(printf '%s\n' "$stderr" | sed -n 2p)" = "                line 4" ]
  [ "$(printf '%s\n' "$stderr" | grep -c line)" -eq 10 ]
  [[ "$(printf '%s\n' "$stderr" | tail -1)" == "                log: "*"/state/runs/ppm-"*.log ]]
}

@test "anfs_run: the run logs are pruned to the newest ANFS_RUNS_KEEP" {
  mkdir -p "$ANFS_STATE_HOME/runs"
  for i in 1 2 3 4 5; do touch -t "20260101000$i" "$ANFS_STATE_HOME/runs/old-$i.log"; done
  ANFS_RUNS_KEEP=3 bash -c "source '$LIB/log.sh'; anfs_run x -- true"
  [ "$(ls "$ANFS_STATE_HOME/runs" | wc -l | tr -d ' ')" -eq 3 ]
  [ ! -e "$ANFS_STATE_HOME/runs/old-1.log" ]
}

# --- units/cli.md "Colour and quiet": the standard variables, -q ------------------------------

@test "colour: NO_COLOR (any value) and CLICOLOR=0 off; CLICOLOR_FORCE, FORCE_COLOR on (not 0); off piped" {
  c() { run bash -c "source '$LIB/log.sh'; anfs_color_on && echo on || echo off"; echo "$output"; }
  [ "$(c)" = off ]
  [ "$(CLICOLOR_FORCE=1 c)" = on ]
  [ "$(CLICOLOR_FORCE=0 c)" = off ]
  [ "$(FORCE_COLOR=1 c)" = on ]
  [ "$(FORCE_COLOR=true c)" = on ]
  [ "$(FORCE_COLOR=0 c)" = off ]
  [ "$(NO_COLOR=1 CLICOLOR_FORCE=1 c)" = off ]
  [ "$(NO_COLOR= CLICOLOR_FORCE=1 c)" = off ]
  [ "$(CLICOLOR=0 FORCE_COLOR=1 c)" = off ]
  # only the 16 basic colours: every tone's SGR is 30-37 (bold, dim) or nothing
  run bash -c "source '$LIB/log.sh'; for t in error warn cmd head dim other; do anfs_tone_sgr \$t; echo \"\$REPLY\"; done"
  not grep -qE '(^|;)(38|48|9[0-7]|10[0-7])(;|$)' <<< "$output"
}

@test "-q: anfs_info, anfs_item (but failed), anfs_summary and anfs_next say nothing; errors and warnings do" {
  run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=demo ANFS_LOG=off ANFS_QUIET=true
    anfs_info hello; anfs_item a installed 1; anfs_item b failed 'exit 1'; anfs_summary 'Installed 1 of 2'
    anfs_next 'demo up -v b'; anfs_warn careful; printf 'data\n'; anfs_die_next 'demo -h' broke"
  [ "$status" -eq 1 ]
  [ "$output" = $'  b             failed     exit 1\ndata' ]
  [ "$stderr" = $'demo: warning: careful\ndemo: broke' ]
}

@test "anfs_note: <tool>: <msg> on stderr, no warning:, logged as info; -q leaves it out" {
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/state"
  run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=demo; anfs_note 'starting the machine'"
  [ -z "$output" ]
  [ "$stderr" = "demo: starting the machine" ]
  grep -q "info.*starting the machine" "$ANFS_STATE_HOME/anfs.log"
  ANFS_QUIET=true run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=demo; anfs_note 'starting'"
  [ -z "$stderr" ]
}

# --- units/cli/09: an action's --json is JSON Lines, from the same calls ----------------------

# A tool with an action, a list and a detail view, as the real ones are built
_jl_tool() {
  cat > "$TOOL.jl" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
source "$LIB/detail.sh"
CLI_TOOL=demo
cli_cmd install "Acts" --arg "what..."
cli_cmd list "A list" --table "THING:thing STATUS:status"
cli_cmd show "One" --arg "what" --detail "thing:Name status"
cli_cmd rm "Asks" --opt "-y --yes: Do not ask" --arg "what"
cmd_install() {
  anfs_info "Installing \$# things"
  anfs_note "starting the machine"
  for t; do
    case "\$t" in
      bad) anfs_item "\$t" failed "exit 1" ;;
      old) anfs_item "\$t" kept "still asked for by \"manual\"" ;;
      *) anfs_item "\$t" installed ;;
    esac
  done
  anfs_warn "careful"
  anfs_summary "Installed \$# things"
  anfs_next "demo show \$1"
  [[ " \$* " != *" bad "* ]] || exit 1
}
cmd_list() { anfs_note "a list's note"; anfs_row a ok | anfs_table; }
cmd_show() { anfs_note "a show's note"; anfs_field thing "\$1"; anfs_field status ok; anfs_detail; }
cmd_rm() { anfs_confirm "rm deletes \$1" "Remove?"; anfs_item "\$1" removed; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL.jl"
}

@test "--json: an action's helpers are JSON Lines on stdout; the summary last, with the run's exit and counts" {
  _jl_tool
  run --separate-stderr "$TOOL.jl" install a old --json
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "${lines[0]}" = '{"info":"Installing 2 things"}' ]
  [ "${lines[1]}" = '{"note":"starting the machine"}' ]
  [ "${lines[2]}" = '{"item":"a","status":"installed","detail":null}' ]
  [ "${lines[3]}" = '{"item":"old","status":"kept","detail":"still asked for by \"manual\""}' ]
  [ "${lines[4]}" = '{"warning":"careful"}' ]
  [ "${lines[5]}" = '{"summary":"Installed 2 things","counts":{"installed":1,"kept":1},"exit":0}' ]
  [ "${lines[6]}" = '{"next":"demo show a"}' ]
  [ "${#lines[@]}" -eq 7 ]
  # every line is JSON
  printf '%s\n' "$output" | yq -p json '.' >/dev/null
  # the warning and the note are logged still
  grep -q 'warn: careful' "$LOG"
}

@test "--json: a failed run's summary carries its exit; -q changes nothing; errors stay text on stderr" {
  _jl_tool
  run --separate-stderr "$TOOL.jl" install a bad --json -q
  [ "$status" -eq 1 ]
  [ "${lines[3]}" = '{"item":"bad","status":"failed","detail":"exit 1"}' ]
  [ "${lines[5]}" = '{"summary":"Installed 2 things","counts":{"installed":1,"failed":1},"exit":1}' ]
  [ "${lines[6]}" = '{"next":"demo show a"}' ]
  # without --json: the text as before
  run --separate-stderr "$TOOL.jl" install a
  [ "${lines[0]}" = "Installing 1 things" ]
  [[ "$stderr" == *"demo: starting the machine"* && "$stderr" == *"demo: warning: careful"* ]]
}

@test "--json: a list's and a detail view's notes stay on stderr, so their JSON is all of stdout" {
  _jl_tool
  run --separate-stderr "$TOOL.jl" list --json
  [ "$stderr" = "demo: a list's note" ]
  [ "$(printf '%s' "$output" | yq -p json -o json -I0 '.')" = '[{"thing":"a","status":"ok"}]' ]
  run --separate-stderr "$TOOL.jl" show x --json
  [ "$stderr" = "demo: a show's note" ]
  [ "$(printf '%s' "$output" | yq -p json -r '.thing')" = x ]
}

@test "--json: a command that would ask exits 77 without -y, even at a terminal; with -y it runs" {
  _jl_tool
  # a terminal, as gum.bats makes one: a gum stub that would answer yes
  mkdir -p "$BATS_TEST_TMPDIR/gum"
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/gum/gum"
  chmod +x "$BATS_TEST_TMPDIR/gum/gum"
  PATH="$BATS_TEST_TMPDIR/gum:$PATH" _ANFS_TEST_TERMINAL=1 _ANFS_TEST_GUM=1 run "$TOOL.jl" rm x </dev/null
  [ "$output" = '  x             removed' ]
  PATH="$BATS_TEST_TMPDIR/gum:$PATH" _ANFS_TEST_TERMINAL=1 _ANFS_TEST_GUM=1 run --separate-stderr "$TOOL.jl" rm x --json </dev/null
  [ "$status" -eq 77 ]
  [ -z "$output" ]
  [[ "$stderr" == "demo: rm deletes x; --json asks nothing: pass -y"* ]]
  run "$TOOL.jl" rm x --json -y </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = '{"item":"x","status":"removed","detail":null}' ]
  # no terminal: the message it always gave
  run "$TOOL.jl" rm x --json </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pass -y to confirm without a terminal" ]]
  # -i with --json: 77 too
  _ANFS_TEST_TERMINAL=1 run "$TOOL.jl" rm -i --json
  [ "$status" -eq 77 ]
}

@test "--json: anfs_summary outside the tool's own run (a library sourced): at once, exit 1 when an item failed" {
  run bash -c "source '$LIB/log.sh'; ANFS_JSON=true; anfs_item a failed; anfs_summary 'Did 1'; anfs_next 'x y'"
  [ "${lines[1]}" = '{"summary":"Did 1","counts":{"failed":1},"exit":1}' ]
  [ "${lines[2]}" = '{"next":"x y"}' ]
  # control characters escaped
  run bash -c "source '$LIB/log.sh'; ANFS_JSON=true; anfs_note \$'a\tb\x01c'"
  [ "$output" = '{"note":"a\tb\u0001c"}' ]
}

@test "--time: each item's step and the command's total in ms on stderr; --json's stdout unchanged; nothing without it (anfs-jk1v0)" {
  _jl_tool
  run --separate-stderr "$TOOL.jl" --time install a old
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "  a             installed" ]
  [ "${lines[2]}" = "  old           kept       still asked for by \"manual\"" ]
  [[ "$stderr" =~ demo:\ time:\ a\ installed\ [0-9]+\ ms ]]
  [[ "$stderr" =~ demo:\ time:\ old\ kept\ [0-9]+\ ms ]]
  [[ "${stderr##*$'\n'}" =~ ^demo:\ time:\ install\ [0-9]+\ ms$ ]]
  # --json: stdout as without --time, every line JSON; the times on stderr
  run --separate-stderr "$TOOL.jl" install a old --json
  local plain="$output"
  run --separate-stderr "$TOOL.jl" --time install a old --json
  [ "$output" = "$plain" ]
  [[ "$stderr" == *"demo: time: a installed "*" ms"* && "$stderr" == *"demo: time: install "*" ms"* ]]
  # ANFS_TIME=1 (anfs.local.env) is the same; without either, no time anywhere
  ANFS_TIME=1 run --separate-stderr "$TOOL.jl" install a
  [[ "$stderr" == *"demo: time: install "* ]]
  run --separate-stderr "$TOOL.jl" install a
  [[ "$stderr" != *"time:"* && "$output" != *" ms"* ]]
  # a tool run by this one times itself too (exported)
  run bash -c 'source "$1/cli.sh"; cli_globals --time x; echo "$ANFS_TIME"; bash -c "echo \$ANFS_TIME"' _ "$LIB"
  [ "$output" = $'true\ntrue' ]
}

@test "_anfs_usec and anfs_ms_since: EPOCHREALTIME with either decimal point" {
  run bash -c 'source "$1/log.sh"; _anfs_usec 12.000345; echo $REPLY; _anfs_usec 12,5; echo $REPLY; anfs_ms_since "$EPOCHREALTIME"; echo $REPLY' _ "$LIB"
  [ "${lines[0]}" = 12000345 ]
  [ "${lines[1]}" = 12500000 ]
  [[ "${lines[2]}" =~ ^[0-9]+$ ]]
}
