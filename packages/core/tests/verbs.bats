#!/usr/bin/env bats
# lib/anfs/verbs and cli.sh (anfs-gptfs): a command's last word is a verb of the verbs file,
# which gives its grant and its short form; the tool's first kind's noun (CLI_NOUN) is implicit
# on the command line and in full in the toolkit API. A stub tool on the real libraries; nothing
# is installed, nothing runs but the stub.
# Run: bats packages/core/tests/verbs.bats

load not
bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export ANFS_LOG=off
  unset ANFS_JSON
  mkdir -p "$HOME"
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo CLI_VERSION=1.2.3 CLI_NOUN=widget
said() { printf '%s:' "\$1"; shift; printf ' <%s>' "\$@"; echo; }
cli_cmd "widget list" "List widgets" --arg "[pattern...]"
cmd_list() { said list "\$@"; }
cli_cmd "widget show" "Show a widget" --arg "widget"
cmd_show() { said show "\$@"; }
cli_cmd "widget remove" "Remove widgets" --arg "widget..." --changes --opt "-n, --dry-run: Show the plan"
cmd_remove() { said remove "\$@"; }
cli_cmd "widget cd" "cd into a widget" --arg "widget"
cmd_cd() { said cd "\$@"; }
cli_cmd "widget install" "Install widgets, declared a read" --arg "widget..." --grant read
cmd_install() { said install "\$@"; }
cli_group "widget part" "A widget's parts"
cli_cmd "widget part create" "A part on a widget" --arg "widget" --arg "part"
cmd_part_create() { said part-create "\$@"; }
cli_group gadget "Gadgets"
cli_cmd "gadget list" "List gadgets"
cmd_gadget_list() { said gadget-list "\$@"; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

@test "the implicit noun: typed without it, with it, and by the short form" {
  run "$TOOL" list a
  [ "$status" -eq 0 ]
  [ "$output" = "list: <a>" ]
  run "$TOOL" widget list a
  [ "$output" = "list: <a>" ]
  run "$TOOL" ls a
  [ "$output" = "list: <a>" ]
  run "$TOOL" widget ls
  [ "$output" = "list: <>" ]
  run "$TOOL" rm w1
  [ "$output" = "remove: <w1>" ]
  run "$TOOL" part create w1 p1
  [ "$output" = "part-create: <w1> <p1>" ]
  run "$TOOL" part new w1 p1
  [ "$output" = "part-create: <w1> <p1>" ]
  run "$TOOL" widget part create w1 p1
  [ "$output" = "part-create: <w1> <p1>" ]
  # another noun is typed in full, its short form too
  run "$TOOL" gadget ls
  [ "$output" = "gadget-list: <>" ]
}

@test "the implicit noun in the toolkit API: the method in full, its argv as typed" {
  run "$TOOL" __schema
  [ "$status" -eq 0 ]
  names=$(printf '%s' "$output" | yq -p json -o yaml '.methods[].name')
  [[ "$names" == *demo.widget.list* ]]
  [[ "$names" == *demo.widget.part.create* ]]
  [[ "$names" == *demo.gadget.list* ]]
  [[ "$names" != *"demo.list"* ]]
  printf '%s' "$output" | yq -e -p json '.methods[] | select(.name == "demo.widget.list") | .["x-anfs-command"] == "list"'
  printf '%s' "$output" | yq -e -p json '.methods[] | select(.name == "demo.widget.list") | .["x-anfs-aliases"] | join(",") == "ls"'
  run bash -c "printf '{\"widget\":\"w1\",\"part\":\"p1\"}' | '$TOOL' __argv widget part create | tr '\0' ' '"
  [ "$output" = "ok write  part create w1 p1 " ]
  run bash -c "printf '{\"pattern\":[\"a\"]}' | '$TOOL' __argv widget list | tr '\0' ' '"
  [ "$output" = "ok read  list a " ]
  # the typed name maps too (what anfs rpc sent before the tool declared its noun)
  run bash -c "printf '{}' | '$TOOL' __argv list | tr '\0' ' '"
  [ "$output" = "ok read  list " ]
}

@test "the grant is the verb's: list and show read, remove write, cd a terminal's" {
  g() { "$TOOL" __grant "$@" | tr '\0' ' '; }
  [ "$(g list)" = "read list " ]
  [ "$(g widget list)" = "read list " ]
  [ "$(g ls)" = "read list " ]
  [ "$(g show w1)" = "read show " ]
  [ "$(g rm w1)" = "write remove " ]
  [ "$(g cd w1)" = "terminal cd " ]
  [ "$(g part new w1 p1)" = "write part create " ]
  # a declared read on a write verb stays a read, flagged for the grammar row
  [ "$(g install w1)" = "read install " ]
  run bash -c "'$TOOL' __grammar | tr '\0' '\n' | tr '\037' '|'"
  [[ "$output" == *$'\n'"install|widget install||read|||widget"$'\n'* ]]
  [[ "$output" == *"remove|widget remove|||changes||widget"* ]]
  [[ "$output" == *"list|widget list|||||widget"* ]]
}

@test "the short form is shown in help, and not where a command has the name" {
  run "$TOOL" -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"list"*"ls"* ]]
  cat > "$BATS_TEST_TMPDIR/ls-own" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=own CLI_VERSION=1
cli_cmd list "List"
cmd_list() { echo list; }
cli_cmd ls "Its own ls"
cmd_ls() { echo own-ls; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/ls-own"
  run "$BATS_TEST_TMPDIR/ls-own" ls
  [ "$output" = "own-ls" ]
}

@test "an argument's name is a word: one that is not is refused at load (64)" {
  cat > "$BATS_TEST_TMPDIR/bad" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=bad CLI_VERSION=1
cli_cmd run "Run" --arg "[-- cmd...]"
cmd_run() { :; }
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/bad"
  run "$BATS_TEST_TMPDIR/bad" -h
  [ "$status" -eq 64 ]
  [[ "$output" == *"-- cmd..."* ]]
}

@test "the verbs file: every line has its columns, a known kind, grant and scope; pairs are each other's inverse" {
  local f="$LIB/verbs" verb kind grant dry inv past short scope meaning
  declare -A inverse=()
  while read -r verb kind grant dry inv past short scope meaning; do
    [[ -n "$verb" && "$verb" != \#* ]] || continue
    [[ "$verb" =~ ^[a-z]+$ ]] || { echo "bad verb: $verb"; false; }
    [[ "$kind" == method || "$kind" == action ]] || { echo "$verb: kind $kind"; false; }
    [[ "$grant" == read || "$grant" == write || "$grant" == terminal ]] || { echo "$verb: grant $grant"; false; }
    [[ "$dry" == yes || "$dry" == - ]] || { echo "$verb: -n $dry"; false; }
    [[ "$scope" == standard || "$scope" == own ]] || { echo "$verb: scope $scope"; false; }
    [[ -n "$meaning" ]] || { echo "$verb: no meaning"; false; }
    [[ "$inv" == - ]] || inverse[$verb]=$inv
  done < "$f"
  for verb in "${!inverse[@]}"; do
    inv=${inverse[$verb]}
    [[ -n "${inverse[$inv]:-}" ]] || { echo "$verb's inverse $inv has none"; false; }
  done
  grep -qE '^prune +action +write +yes' "$f"
  grep -qE '^restart +action +write +yes' "$f"
}

# A field error (cli_field_err, anfs-sbfx0): text as a usage error on a terminal; under --json one
# JSON object, stderr's last line
field_tool() {
  FT="$BATS_TEST_TMPDIR/fieldy"
  cat > "$FT" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=fieldy CLI_VERSION=1.2.3 CLI_NOUN=widget
cli_cmd "widget update" "Change a widget" --arg "widget" --arg "assignment..."
cmd_update() {
  case "\$2" in
    state=*) cli_field_err state invalid "a state is one of: draft, done" ;;
    alias=*) cli_field_err --exit 73 alias taken "alias \${2#alias=}: w2 has it already" ;;
  esac
}
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$FT"
}

@test "cli_field_err: a usage error on a terminal, its usage line after the message" {
  field_tool
  run --separate-stderr "$FT" update w1 state=bogus
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"fieldy: a state is one of: draft, done"* ]]
  [[ "$stderr" == *"usage: fieldy"* ]]
  run --separate-stderr "$FT" update w1 alias=x
  [ "$status" -eq 73 ]
  [[ "$stderr" == *"alias x: w2 has it already"* ]]
}

@test "cli_field_err: under --json stderr's last line is the error, its field and code" {
  field_tool
  run --separate-stderr "$FT" update w1 state=bogus --json
  [ "$status" -eq 64 ]
  last=$(printf '%s\n' "$stderr" | tail -n 1)
  [ "$last" = '{"error":"a state is one of: draft, done","field":"state","code":"invalid"}' ]
  run --separate-stderr "$FT" --json update w1 'alias=a "b"'
  [ "$status" -eq 73 ]
  last=$(printf '%s\n' "$stderr" | tail -n 1)
  [ "$last" = '{"error":"alias a \"b\": w2 has it already","field":"alias","code":"taken"}' ]
}
