#!/usr/bin/env bats
# {{tool}}: its help, list, --json, show, settings and an unknown command, run as a person runs
# them, in a temp HOME with every XDG directory inside it. anfs's libraries: ANFS_TEST_LIB's (a
# core checkout's distro/lib/anfs), else ANFS_LIB's, else the installed anfs's (beside the anfs on
# PATH), given to the tool as ANFS_LIB.
#   bats tests/{{tool}}.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOL="$PKG/home/.local/bin/{{tool}}"
  local lib="${ANFS_TEST_LIB:-${ANFS_LIB:-}}" a
  if [[ -z "$lib" ]] && a=$(command -v anfs); then
    a=$(cd -P "${a%/*}" && pwd -P)/${a##*/}
    while [[ ! -d "${a%/*/*}/lib/anfs" && -L "$a" ]]; do
      a=$(cd -P "${a%/*}" && cd -P "$(dirname "$(readlink "$a")")" && pwd -P)/$(basename "$(readlink "$a")")
    done
    lib="${a%/*/*}/lib/anfs"
  fi
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || skip "anfs's libraries are not at ${lib:-(no anfs)}"
  lib=$(cd -P "$lib" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  mkdir -p "$T/home/.config/anfs/tools/{{tool}}"
  ln -s "$PKG/home/.config/anfs/tools/{{tool}}/{{tool}}.env" "$T/home/.config/anfs/tools/{{tool}}/{{tool}}.env"
  # nothing of the caller's: its settings, its directories, its colour, a harness's
  unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!{{TOOL}}_@}" "${!ANFS_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$lib" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80
  ITEMS="$XDG_DATA_HOME/anfs/tools/{{tool}}/items"
}

# An item <name> whose first line is <description>
item() { mkdir -p "$ITEMS"; printf '%s\n' "$2" > "$ITEMS/$1"; }

# The widest line of $output
widest() { local l w=0; while IFS= read -r l; do (( ${#l} <= w )) || w=${#l}; done <<< "$output"; echo "$w"; }

@test "help: bare, -h and --help differ, within their sizes and 80 columns" {
  run "$TOOL"
  [ "$status" -eq 0 ]
  local bare="$output"
  [[ "$output" == *"{{description}}"* ]]
  (( ${#lines[@]} <= 15 ))
  (( $(widest) <= 80 ))
  run "$TOOL" -h
  [ "$status" -eq 0 ]
  local short="$output"
  (( ${#lines[@]} <= 40 ))
  (( $(widest) <= 80 ))
  run "$TOOL" --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 ))
  (( $(widest) <= 80 ))
  [ "$bare" != "$short" ]
  [ "$short" != "$output" ]
  run "$TOOL" list --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 60 ))
  [[ "$output" == *"{{TOOL}}_STALE_DAYS"* ]]
}

@test "an unknown command is a short error with next:, never the help" {
  run "$TOOL" frobnicate
  [ "$status" -eq 64 ]
  (( ${#lines[@]} <= 3 ))
  [ "${lines[-1]}" = "next: {{tool}} -h" ]
}

@test "list: a row per item, stale past {{TOOL}}_STALE_DAYS; piped, tab-separated" {
  item alpha "The first"
  item beta "The second"
  touch -t 202001010000 "$ITEMS/beta"
  run "$TOOL" list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'alpha\tok\tThe first' ]
  [ "${lines[1]}" = $'beta\tstale\tThe second' ]
  run "$TOOL" ls --status=stale
  [ "$output" = $'beta\tstale\tThe second' ]
}

@test "list on a terminal: a header, and 80 columns at most" {
  item alpha "The first"
  item long "$(printf 'word %.0s' {1..40})"
  _ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=80 run "$TOOL" list
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == ITEM*STATUS*DESCRIPTION ]]
  (( $(widest) <= 80 ))
  [[ "$output" != *$'\e['* ]]
}

@test "list --json: every key, the path whole" {
  item alpha "The first"
  run "$TOOL" list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '.[0].item' <<< "$output")" = alpha ]
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = ok ]
  [ "$(yq -p json -r '.[0].path' <<< "$output")" = "$ITEMS/alpha" ]
}

@test "an empty list: nothing piped, [] in JSON, one line on a terminal" {
  run "$TOOL" list
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$TOOL" list --json
  [ "$output" = "[]" ]
  _ANFS_TABLE=aligned run "$TOOL" list
  [ "$output" = "{{tool}}: no items" ]
}

@test "show: one item; one not there is an error with next:" {
  item alpha "The first"
  run "$TOOL" show alpha
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: alpha" ]
  [ "${lines[1]}" = "Status: ok" ]
  [ "${lines[2]}" = "Description: The first" ]
  [ "${lines[3]}" = "Path: ~/.local/share/anfs/tools/{{tool}}/items/alpha" ]
  # --json: the list's keys, the same values
  run "$TOOL" show alpha --json
  [ "$(yq -p json -r '.description' <<< "$output")" = "The first" ]
  local show
  show=$(yq -p json -o json -I0 '.' <<< "$output")
  run "$TOOL" list --json
  [ "$(yq -p json -o json -I0 '.[0]' <<< "$output")" = "$show" ]
  run "$TOOL" show nope
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "{{tool}}: item 'nope' not found" ]
  [ "${lines[1]}" = "next: {{tool}} list" ]
}

@test "settings: config list shows each, config set writes {{tool}}.local.env" {
  run "$TOOL" config list
  [ "$status" -eq 0 ]
  [[ "$output" == *"{{TOOL}}_STALE_DAYS"*30*default* ]]
  item beta "The second"
  touch -t 202001010000 "$ITEMS/beta"
  run "$TOOL" config set {{TOOL}}_STALE_DAYS=100000
  [ "$status" -eq 0 ]
  grep -qx '{{TOOL}}_STALE_DAYS=100000' "$XDG_CONFIG_HOME/anfs/tools/{{tool}}/{{tool}}.local.env"
  run "$TOOL" list
  [ "$output" = $'beta\tok\tThe second' ]
}
#{{if records}}

@test "install: makes an item and records who asked; manual when no --by" {
  run "$TOOL" install notes --description "Notes"
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"*"installed"*"asked for by manual"* ]]
  [ "$(head -1 "$ITEMS/notes")" = Notes ]
  run "$TOOL" install notes --by onboard
  [[ "$output" == *"notes"*"present"*"asked for by onboard"* ]]
  run "$TOOL" list --json
  [ "$(yq -p json -r '.[0].by | join(",")' <<< "$output")" = "manual,onboard" ]
  run "$TOOL" show notes
  [[ "$output" == *$'\n\nRequested by:\n  - manual\n  - onboard' ]]
}

@test "--by is the caller's label, stored and matched as given; one word" {
  run "$TOOL" install notes --by "x:any/label@1"
  [ "$status" -eq 0 ]
  run "$TOOL" list --json
  [ "$(yq -p json -r '.[0].by[0]' <<< "$output")" = "x:any/label@1" ]
  run "$TOOL" install other --by "two words"
  [ "$status" -eq 64 ]
  [ ! -e "$ITEMS/other" ]
}

@test "remove: drops one claim; the item goes when nobody asks for it" {
  "$TOOL" install notes >/dev/null
  "$TOOL" install notes --by onboard >/dev/null
  run "$TOOL" remove -y notes
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"*"kept"*"still asked for by onboard"* ]]
  [ -f "$ITEMS/notes" ]
  run "$TOOL" rm -y notes --by onboard
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"*"removed"* ]]
  [ ! -e "$ITEMS/notes" ]
  run "$TOOL" rm -y notes
  [ "$status" -eq 1 ]
  [[ "$output" == *"notes"*"failed"*"not installed"* ]]
}

@test "-n: install and remove print the plan and change nothing" {
  run "$TOOL" install notes -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"*"would install"*"asked for by manual"* ]]
  [ ! -e "$ITEMS/notes" ]
  "$TOOL" install notes >/dev/null
  "$TOOL" install notes --by onboard >/dev/null
  local before
  before=$(cat "$ITEMS/notes" "$XDG_STATE_HOME/anfs/tools/{{tool}}/installed/notes.yml"; find "$XDG_DATA_HOME/anfs/tools/{{tool}}" "$XDG_STATE_HOME/anfs/tools/{{tool}}" | sort)
  run "$TOOL" remove notes -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"*"would keep"*"still asked for by onboard"* ]]
  run "$TOOL" remove notes nope --by onboard --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"notes"*"would keep"*"still asked for by manual"* ]]
  [[ "$output" == *"nope"*"would skip"*"not installed"* ]]
  [ "$(cat "$ITEMS/notes" "$XDG_STATE_HOME/anfs/tools/{{tool}}/installed/notes.yml"; find "$XDG_DATA_HOME/anfs/tools/{{tool}}" "$XDG_STATE_HOME/anfs/tools/{{tool}}" | sort)" = "$before" ]
}

@test "remove asks; with no terminal and no -y it stops (77), nothing removed" {
  "$TOOL" install notes >/dev/null
  run "$TOOL" remove notes
  [ "$status" -eq 77 ]
  [ -f "$ITEMS/notes" ]
}

@test "--json: install and remove are JSON Lines, an object per item, the summary with the exit" {
  run --separate-stderr "$TOOL" install notes todo --json
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '{"item":"notes","status":"installed","detail":"asked for by manual"}' ]
  [ "${lines[2]}" = '{"summary":"Installed 2 items","counts":{"installed":2},"exit":0}' ]
  # nothing but JSON on stdout
  yq -p json '.' <<< "$output" >/dev/null
  run --separate-stderr "$TOOL" rm -y notes nope --json
  [ "$status" -eq 1 ]
  [ "${lines[1]}" = '{"item":"nope","status":"failed","detail":"not installed"}' ]
  [[ "${lines[2]}" == '{"summary":'*'"counts":{"removed":1,"failed":1},"exit":1}' ]]
  # --json asks nothing: without -y it is 77, whether or not there is a terminal
  run "$TOOL" rm todo --json
  [ "$status" -eq 77 ]
  [ -f "$ITEMS/todo" ]
}
#{{end}}
