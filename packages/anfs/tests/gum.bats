#!/usr/bin/env bats
# lib/anfs/cli.sh with gum: anfs_prompt and -i ask through Charm's gum when it is on PATH and a
# person is at a terminal, the plain prompts otherwise. gum is stubbed: it logs what it was asked
# and answers from a queue. The answers to plain prompts are piped in (ANFS_TEST_TERMINAL=1);
# ANFS_TEST_GUM=1 lets the stub stand in for gum at that terminal. Nothing is installed.
# Run: bats packages/anfs/tests/gum.bats

load not

unset ANFS_WORK ANFS_WORK_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_LOG=off ANFS_TEST_TERMINAL=1 ANFS_TEST_GUM=1
  unset ANFS_JSON
  mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
  STUBS="$BATS_TEST_TMPDIR/bin"
  export GUMLOG="$BATS_TEST_TMPDIR/gum.log" GUMQ="$BATS_TEST_TMPDIR/gum.queue"
  : > "$GUMLOG"; : > "$GUMQ"
  # gum: one line of the queue per call. confirm: yes/no (exit 0/1); abort: exit 130; else the
  # line, | between the picks of a --no-limit
  cat > "$STUBS/gum" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >> "$GUMLOG"
[ "$1" != filter ] || cat > /dev/null
line=$(head -n 1 "$GUMQ"); tail -n +2 "$GUMQ" > "$GUMQ.t"; mv "$GUMQ.t" "$GUMQ"
case "$line" in abort) exit 130 ;; esac
if [ "$1" = confirm ]; then [ "$line" = yes ]; exit; fi
printf '%s\n' "$line" | tr '|' '\n'
SH
  chmod +x "$STUBS/gum"
  export PATH="$STUBS:$PATH"

  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo CLI_VERSION=1.2.3
show() { local k; printf 'args:'; printf ' <%s>' "\$@"; echo; for k in \$(printf '%s\n' "\${!CLI_OPT[@]}" | sort); do printf '%s=%s\n' "\$k" "\${CLI_OPT[\$k]//\$'\n'/,}"; done; }
cli_cmd up "Start a thing" --opt "--share PATH: Share a directory" --arg "thing" --arg "[snapshot]"
cmd_up() { show "\$@"; }
cli_cmd remove "Remove things" --arg "thing..."
cmd_remove() { show "\$@"; }
cli_cmd ask "Ask one question" --arg "type" --arg "[default]" --arg "[choice...]"
cmd_ask() { local t="\$1"; shift; anfs_prompt "\$t" "The question" "\$@"; printf 'REPLY=%s\n' "\${REPLY//\$'\n'/,}"; }
cli_cmd pick "Choose one" --opt "--which W: The answer"
cmd_pick() { anfs_choose --which "Which one" "personal: 1password, my.1password.com" "bitwarden: bitwarden, bitwarden.com" "work: 1password, work.example"; printf 'REPLY=%s\n' "\$REPLY"; }
cli_cmd sure "Confirm"
cmd_sure() { anfs_confirm "it goes" "Go?"; echo went; }
cli_standard
complete_thing() { printf 'alpha\tthe first\nbeta\n'; }
complete_snapshot() { :; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

queue() { printf '%s\n' "$@" > "$GUMQ"; }
asked() { sed -n "${1}p" "$GUMLOG"; }

@test "select: gum choose, the value of the pick; the default preselected, no commas shown" {
  queue "new  start one; and publish it"
  run "$TOOL" ask select local "local: start one here" "new: start one, and publish it"
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = "REPLY=new" ]
  [ "$(asked 1)" = "choose --selected local  start one here --header The question local  start one here new  start one; and publish it" ]
}

@test "multi: gum choose --no-limit, the values of the picks one per line; a long list is gum filter" {
  queue "a|c"
  run "$TOOL" ask multi "b" a "b: bee" c
  [ "${lines[-1]}" = "REPLY=a,c" ]
  [[ "$(asked 1)" == "choose --no-limit --selected b  bee --header The question"* ]]
  queue "k"
  run "$TOOL" ask select "" a b c d e f g h i j k l
  [ "${lines[-1]}" = "REPLY=k" ]
  [ "$(asked 2)" = "filter --header The question" ]
  # past CLI_GUM_CHOOSE_MAX (5) a list is one you type to narrow
  queue "f"
  run "$TOOL" ask select "" a b c d e f
  [ "${lines[-1]}" = "REPLY=f" ]
  [ "$(asked 3)" = "filter --header The question" ]
  queue "e"
  run "$TOOL" ask select "" a b c d e
  [[ "$(asked 4)" == "choose --header The question"* ]]
}

@test "input takes the default as its value; secret is --password; confirm says yes or no" {
  queue "typed"
  run "$TOOL" ask input dflt
  [ "${lines[-1]}" = "REPLY=typed" ]
  [ "$(asked 1)" = "input --header The question --value dflt" ]
  queue "s3cret"
  run "$TOOL" ask secret
  [ "${lines[-1]}" = "REPLY=s3cret" ]
  [ "$(asked 2)" = "input --password --header The question" ]
  queue no
  run "$TOOL" ask confirm no
  [ "${lines[-1]}" = "REPLY=no" ]
  [ "$(asked 3)" = "confirm --default=false The question" ]
}

@test "escape or Ctrl-C in gum is nothing done, exit 1" {
  queue abort
  run "$TOOL" ask select "" a b
  [ "$status" -eq 1 ]
  [[ "$output" == *"demo: nothing done"* ]]
  queue no
  run "$TOOL" sure
  [ "$status" -eq 1 ]
  [[ "$output" != *went* ]]
}

@test "-i with gum: an argument's candidates are a picker, (none) for an optional one, (other) asks" {
  queue "(other)" "gamma" "snap1" "/srv"
  run "$TOOL" up -i
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args: <gamma> <snap1>" ]
  [[ "$output" == *"share=/srv"* ]]
  [ "$(asked 1)" = "choose --header <thing> alpha  the first beta (other)  type another" ]
  [ "$(asked 2)" = "input --header <thing> --value " ]
  [ "$(asked 3)" = "input --header [snapshot] --value " ]
  queue "alpha|beta"
  run "$TOOL" remove -i
  [ "${lines[0]}" = "args: <alpha> <beta>" ]
  [[ "$(sed -n '$p' "$GUMLOG")" == "choose --no-limit --header <thing>..."* ]]
}

@test "no gum on PATH, or no terminal: the plain prompts; -i with no terminal is still 77" {
  local d t keep="$BATS_TEST_TMPDIR/nogum" path=""
  rm "$STUBS/gum"
  # a gum installed on this machine is none here: PATH without its directory (bash and yq kept)
  mkdir -p "$keep"
  for t in bash yq; do ln -sf "$(command -v "$t")" "$keep/$t"; done
  IFS=: read -ra dirs <<< "$PATH"
  for d in "${dirs[@]}"; do [[ -x "$d/gum" ]] || path+="${path:+:}$d"; done
  export PATH="$keep:$path"
  run "$TOOL" ask select local "local: here" "new: there" <<< '2'
  [[ "$output" == *"REPLY=new" ]]
  [[ "$output" == *"  1) local"* ]]
  queue x
  printf '#!/bin/sh\necho "$*" >> "$GUMLOG"\n' > "$STUBS/gum"; chmod +x "$STUBS/gum"
  ANFS_TEST_GUM= run "$TOOL" ask input d <<< 'plain'
  [[ "$output" == *"REPLY=plain" ]]
  [ ! -s "$GUMLOG" ]
  ANFS_TEST_TERMINAL= run "$TOOL" up -i < /dev/null
  [ "$status" -eq 77 ]
}

@test "a named choice shows its label and help, never its value, and answers the value; a question's help is under it" {
  queue "A dog"
  run "$TOOL" ask select cat $'cat\tA cat\tthe usual' $'dog\tA dog\t'
  [ "${lines[-1]}" = "REPLY=dog" ]
  [ "$(asked 1)" = "choose --selected A cat — the usual --header The question A cat — the usual A dog" ]
  queue "Saw|Hammer Pro"
  run "$TOOL" ask multi "" $'demo/hammer\tHammer Pro\t' $'demo/saw\tSaw\t'
  [ "${lines[-1]}" = "REPLY=demo/saw,demo/hammer" ]
  # the plain prompts: the label, the help after it, the question's help on its own line
  rm "$STUBS/gum"
  cat > "$BATS_TEST_TMPDIR/help" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo
anfs_prompt select \$'Which pet?\nSo we know who to feed.' cat \$'cat\tA cat\tthe usual' \$'dog\tA dog\t'
echo "REPLY=\$REPLY"
SH
  chmod +x "$BATS_TEST_TMPDIR/help"
  ANFS_TEST_GUM= run "$BATS_TEST_TMPDIR/help" <<< '2'
  [ "${lines[0]}" = "Which pet?" ]
  [ "${lines[1]}" = "  So we know who to feed." ]
  [ "${lines[2]}" = "  1) A cat — the usual" ]
  [ "${lines[3]}" = "  2) A dog" ]
  [[ "$output" != *"cat)"* && "$output" == *"REPLY=dog" ]]
}

@test "anfs_choose: gum's picker, each option described, the first preselected" {
  queue "bitwarden  bitwarden; bitwarden.com"
  run "$TOOL" pick
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = "REPLY=bitwarden" ]
  [ "$(asked 1)" = "choose --selected personal  1password; my.1password.com --header Which one personal  1password; my.1password.com bitwarden  bitwarden; bitwarden.com work  1password; work.example" ]
}

@test "anfs_choose without gum: a number, a value or the start of one; Enter the first; -y the first unasked" {
  export ANFS_TEST_GUM=0
  run "$TOOL" pick <<< "2"
  [[ "${lines[-1]}" == *"REPLY=bitwarden" ]]
  [[ "$output" == *"  1) personal: 1password, my.1password.com"* && "$output" == *"Choice [1]: "* ]]
  run "$TOOL" pick <<< "work"
  [[ "${lines[-1]}" == *"REPLY=work" ]]
  run "$TOOL" pick <<< "bit"
  [[ "${lines[-1]}" == *"REPLY=bitwarden" ]]
  run "$TOOL" pick <<< ""
  [[ "${lines[-1]}" == *"REPLY=personal" ]]
  run "$TOOL" pick <<< "nosuch"
  [ "$status" -eq 1 ]
  [[ "$output" == *"'nosuch' is not one of 1-3; nothing done"* ]]
  run "$TOOL" pick -y </dev/null
  [[ "${lines[-1]}" == *"REPLY=personal" ]]
  [ ! -s "$GUMLOG" ]
  # nobody at a terminal: refused, naming the option
  ANFS_TEST_TERMINAL=0 run "$TOOL" pick </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"pass --which"* ]]
}
