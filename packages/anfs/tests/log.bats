#!/usr/bin/env bats
# lib/anfs/log.sh: what a tool says and the log every tool writes; and the options cli.sh gives
# every tool before its command (-d/--debug, --trace).
# Run: bats packages/anfs/tests/

load not

bats_require_minimum_version 1.5.0

setup() {
  LIB="$BATS_TEST_DIRNAME/../home/.local/lib/anfs"
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/state"
  LOG="$ANFS_STATE_HOME/anfs.log"
  unset ANFS_DEBUG ANFS_TRACE ANFS_LOG DEMO_DEBUG NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_QUIET ANFS_VERBOSE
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

@test "debug is always logged, and shown only when debugging is on" {
  run "$TOOL" say debug quiet
  [ -z "$output" ]
  grep -q 'debug: quiet$' "$LOG"
  run "$TOOL" -d say debug loud
  [ "$output" = "demo: debug: loud" ]
  run "$TOOL" --debug say debug loud
  [ "$output" = "demo: debug: loud" ]
}

@test "ANFS_DEBUG is every tool's, <TOOL>_DEBUG one tool's; false and 0 are off" {
  ANFS_DEBUG=1 run "$TOOL" say debug a
  [ "$output" = "demo: debug: a" ]
  DEMO_DEBUG=true run "$TOOL" say debug b
  [ "$output" = "demo: debug: b" ]
  OTHER_DEBUG=true run "$TOOL" say debug c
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
  run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=ppm; anfs_run 'say' -- echo hello; echo rc=\$?; echo \"\$ANFS_RUN_LOG\""
  [ "${lines[0]}" = "rc=0" ]
  [ -z "$stderr" ]
  [[ "${lines[1]}" == "$ANFS_STATE_HOME/runs/ppm-"*.log ]]
  grep -qx hello "${lines[1]}"
  ANFS_VERBOSE=true run bash -c "source '$LIB/log.sh'; anfs_run 'say' -- echo hello"
  [ "$output" = "                hello" ]
}

@test "anfs_run: on failure, the last 10 lines and the log's path, under the thing's line; the exit status kept" {
  run --separate-stderr bash -c "source '$LIB/log.sh'; CLI_TOOL=ppm ANFS_RUN_DEFER=true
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
  ! grep -qE '(^|;)(38|48|9[0-7]|10[0-7])(;|$)' <<< "$output"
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
