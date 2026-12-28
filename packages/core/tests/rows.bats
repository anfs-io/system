#!/usr/bin/env bats
# lib/anfs/log.sh's plan shape (anfs-gptfs Q11-Q17): an action's plan and run are rows of THING
# CHANGE STATUS DETAIL (anfs_change), the plan ends without asking under -n (anfs_changes_plan), one
# summary and one next (anfs_changes_end), a composed action nests its child's rows
# (anfs_changes_from). A stub tool on the real libraries; nothing is installed.
# Run: bats packages/core/tests/rows.bats

load not

bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home" ANFS_LOG=off
  export ANFS_STATE_HOME="$BATS_TEST_TMPDIR/state"
  unset ANFS_JSON ANFS_QUIET ANFS_VERBOSE NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_TIME
  mkdir -p "$HOME"
  BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$BIN"
  DONE="$BATS_TEST_TMPDIR/done"
  # demo remove: a plan (a row each, one refused when it is "held"), asks, then the run's rows
  cat > "$BIN/demo" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo CLI_VERSION=1
cli_cmd remove "Remove things" --arg "thing..." --changes --opt "-n --dry-run: The plan" --opt "-y --yes: Do not ask"
cmd_remove() {
  local t
  anfs_item_width "\$@"
  for t; do
    if [[ "\$t" == held ]]; then anfs_change "\$t" remove refused "asked for by stack:dev"
    else anfs_change "\$t" remove plan "nothing else asks for it"; fi
  done
  anfs_changes_plan "Would remove \$#" "removes \$*" "Remove?"
  for t; do
    [[ "\$t" != held ]] || { anfs_change "\$t" keep refused "asked for by stack:dev"; continue; }
    echo "\$t" >> "$DONE"
    anfs_change "\$t" remove - "its link" undo="demo install \$t"
  done
  anfs_changes_end "Removed \$#" "demo install \$*"
}
cli_cmd implode "Everything, through demo remove" --changes --opt "-n --dry-run: The plan" --opt "-y --yes: Do not ask"
cmd_implode() {
  anfs_item_width "demo/state" "  alpha"
  anfs_change demo/state remove - "the tool's state"
  anfs_changes_from demo demo/state -- "$BIN/demo" remove alpha beta || return
  anfs_changes_end "Imploded"
}
cli_dispatch "\$@"
SH
  chmod +x "$BIN/demo"
  DEMO="$BIN/demo"
}

@test "-n: the plan's rows under one header, the summary, next the line without -n; nothing asked, nothing done" {
  run --separate-stderr "$DEMO" remove -n alpha beta
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "THING         CHANGE  STATUS   DETAIL" ]
  [ "${lines[1]}" = "alpha         remove  plan     nothing else asks for it" ]
  [ "${lines[2]}" = "beta          remove  plan     nothing else asks for it" ]
  [ "${lines[3]}" = "Would remove 2; nothing is changed (-n)" ]
  [ "${lines[4]}" = "next: demo remove alpha beta" ]
  [ ! -e "$DONE" ]
}

@test "-n: a refused row is 1, so a script stops before the run; it is the plan's, under its one header" {
  run --separate-stderr "$DEMO" remove -n alpha held
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "THING         CHANGE  STATUS   DETAIL" ]
  [ "${lines[1]}" = "alpha         remove  plan     nothing else asks for it" ]
  [ "${lines[2]}" = "held          remove  refused  asked for by stack:dev" ]
  [ "${lines[3]}" = "Would remove 2; nothing is changed (-n)" ]
}

@test "a run: a refused row is the plan's until anfs_changes_plan, the run's after" {
  run --separate-stderr "$DEMO" remove -y alpha held
  [ "$status" -eq 1 ]
  [ "$(grep -c '^THING ' <<< "$output")" -eq 2 ]
  [ "${lines[2]}" = "held          remove  refused  asked for by stack:dev" ]
  [ "${lines[3]}" = "THING         CHANGE  STATUS   DETAIL" ]
  [ "${lines[4]}" = "alpha         remove  done     its link" ]
  [ "${lines[5]}" = "held          keep    refused  asked for by stack:dev" ]
}

@test "a run: the plan printed with -y too, then the run's rows; next the undo; no terminal and no -y is 77" {
  run --separate-stderr "$DEMO" remove -y alpha
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "alpha         remove  plan     nothing else asks for it" ]
  # a blank line, then the run's table (bats's lines leave the blank out)
  [[ "$output" == *$'nothing else asks for it\n\nTHING'* ]]
  [ "${lines[2]}" = "THING         CHANGE  STATUS   DETAIL" ]
  [ "${lines[3]}" = "alpha         remove  done     its link" ]
  [ "${lines[4]}" = "Removed 1" ]
  [ "${lines[5]}" = "next: demo install alpha" ]
  [ "$(cat "$DONE")" = alpha ]
  rm -f "$DONE"
  run --separate-stderr "$DEMO" remove beta </dev/null
  [ "$status" -eq 77 ]
  [ ! -e "$DONE" ]
}

@test "-q: only what failed or was refused; the run's exit 1 when one was" {
  run --separate-stderr "$DEMO" -q remove -y alpha held
  [ "$status" -eq 1 ]
  [ "$output" = "$(printf '%s\n' "held          remove  refused  asked for by stack:dev" "held          keep    refused  asked for by stack:dev")" ]
}

@test "--json: JSON Lines, a row each with every field, then the summary and next; a run's has no plan rows" {
  run --separate-stderr "$DEMO" remove -n --json alpha
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '{"item":"alpha","change":"remove","status":"plan","detail":"nothing else asks for it","tool":"demo","kind":null,"parent":null,"undo":null}' ]
  [ "${lines[1]}" = '{"summary":"Would remove 1; nothing is changed (-n)","counts":{"plan":1},"exit":0}' ]
  [ "${lines[2]}" = '{"next":"demo remove alpha"}' ]
  [ "${#lines[@]}" -eq 3 ]
  run --separate-stderr "$DEMO" remove -y --json alpha
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '{"item":"alpha","change":"remove","status":"done","detail":"its link","tool":"demo","kind":null,"parent":null,"undo":"demo install alpha"}' ]
  [ "${lines[1]}" = '{"summary":"Removed 1","counts":{"done":1},"exit":0}' ]
  [ "${lines[2]}" = '{"next":"demo install alpha"}' ]
  # the plan and the run differ only in their statuses (and what the run says it did)
  run bash -c "diff <('$DEMO' remove -n --json alpha | head -1 | yq -p json -o json -I0 '.item, .change') <('$DEMO' remove -y --json alpha | head -1 | yq -p json -o json -I0 '.item, .change')"
  [ "$status" -eq 0 ]
}

@test "a composed action: the child's rows under their parent, nested on a terminal, tool and parent in --json" {
  run --separate-stderr "$DEMO" implode -n
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "demo/state    remove  plan     the tool's state" ]
  [ "${lines[2]}" = "  alpha       remove  plan     nothing else asks for it" ]
  [ "${lines[3]}" = "  beta        remove  plan     nothing else asks for it" ]
  [ "${lines[4]}" = "Imploded; nothing is changed (-n)" ]
  [ "${lines[5]}" = "next: demo implode" ]
  run --separate-stderr "$DEMO" implode -n --json
  [ "${lines[1]}" = '{"item":"alpha","change":"remove","status":"plan","detail":"nothing else asks for it","tool":"demo","kind":null,"parent":"demo/state","undo":null}' ]
  # the run passes -y to the child (the parent asked)
  run --separate-stderr "$DEMO" implode -y --json
  [ "$status" -eq 0 ]
  [[ "$output" == *'{"item":"beta","change":"remove","status":"done","detail":"its link","tool":"demo","kind":null,"parent":"demo/state","undo":"demo install beta"}'* ]]
  [ "$(cat "$DONE" | tr '\n' ' ')" = "alpha beta " ]
}

@test "anfs_change refuses a change or status outside the shape (70)" {
  run bash -c "source '$LIB/log.sh'; anfs_change x installed done"
  [ "$status" -eq 70 ]
  [[ "$output" == *"change 'installed' is not one of create update remove keep skip run"* ]]
  run bash -c "source '$LIB/log.sh'; anfs_change x remove gone"
  [ "$status" -eq 70 ]
  run bash -c "source '$LIB/log.sh'; anfs_change x remove done d color=red"
  [ "$status" -eq 70 ]
}
