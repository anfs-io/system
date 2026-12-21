#!/usr/bin/env bats
# anfs rpc and a tool outside the toolkit (anfs-skck T005; anfs-73dj6): a package says meta:
# {rpc: true}, and anfs rpc runs the tools it ships (its ppm tracker's .local/bin/<tool>), each
# command under the grant its own cli_cmd declares (--read, else a write). The real anfs in a temp
# $HOME; ppm is a stub whose `list --meta rpc --json` answers from a fixture, chorus a tool on
# cli.sh whose commands print their argv. Nothing here touches a real tool.
# Run: bats packages/anfs/tests/rpc-declared.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/packages/anfs/home/.local/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  ANFS="$BIN/anfs"
  TRACKER="$HOME/.local/state/ppm/installed"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools" "$TRACKER/stack"
  ln -s "$LIB" "$HOME/.local/lib/anfs"
  ln -s "$REPO/packages/anfs/home/.local/bin/anfs" "$ANFS"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON ANFS_STATE_HOME PPM_STATE_HOME
  unset ANFS_RPC ANFS_RPC_TIMEOUT SUDO_ASKPASS
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1
  printf '# Your anfs sources\n' > "$HOME/.config/anfs/user.list"
  : > "$HOME/.config/anfs/system.list"
  META="$BATS_TEST_TMPDIR/meta.json"
  CALLS="$BATS_TEST_TMPDIR/ppm-calls"

  # ppm list --meta rpc --json: the fixture; every call counted
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
echo "\$*" >> "$CALLS"
[[ "\$*" == "list --meta rpc --json" ]] && cat "$META"
SH
  chmod +x "$BIN/ppm"
  for t in chorus evil; do cli_tool "$t"; done
  declare_meta
}

# <tool> on cli.sh: reads list, show, "project list"; writes state, set, lint, "project new"; join
# needs a terminal (--terminal); each prints its argv as JSON
cli_tool() {
  cat > "$BIN/$1" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=$1 CLI_VERSION=0.36.0
argv() { printf '["$1"'; local a; for a in "\$@"; do printf ',"%s"' "\$a"; done; echo "]"; }
cli_cmd list "Items" --read --opt "--repo ID: The store" --opt "--state S: Only these"
cli_cmd show "One" --read --arg "id"
cli_cmd state "Set its state" --arg "id" --arg "state"
cli_cmd set "Set a field" --arg "id" --arg "field"
cli_cmd lint "Check"
cli_cmd implode "Gone"
cli_group project "Projects"
cli_cmd "project list" "Projects" --read
cli_cmd "project new" "A project" --arg "name"
cli_cmd join "Sign in" --terminal --opt "-n --dry-run: Say what would run"
cmd_list() { argv list "\$@" \${CLI_OPT[repo]:+--repo} \${CLI_OPT[repo]:-}; }
cmd_show() { argv show "\$@"; }
cmd_state() { argv state "\$@" \$(\${CLI_OPT[yes]:-false} && echo -y); }
cmd_set() { argv set "\$@"; }
cmd_lint() { argv lint; }
cmd_implode() { argv implode; }
cmd_project_list() { argv project list; }
cmd_project_new() { argv project new "\$@"; }
cmd_join() { argv join "\$@"; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/$1"
}

# A package's tracker: the files it linked
tracks() { local p="$1"; shift; { echo "files:"; printf '  - ".local/bin/%s"\n' "$@"; } > "$TRACKER/$p.yml"; }

# The fixture: stack/chorus says rpc: true and ships chorus; stack/evil says it too but ships none
# of these (its tracker links other); stack/ppm says it of a toolkit tool's name; stack/off is not
# installed; stack/old has the old form, which counts for nothing
declare_meta() {
  cat > "$META" <<'J'
[{"package":"stack/chorus","status":"outdated","value":"true"},
 {"package":"stack/evil","status":"installed","value":"true"},
 {"package":"stack/ppm","status":"installed","value":"true"},
 {"package":"stack/off","status":null,"value":"true"},
 {"package":"stack/old","status":"installed","value":"{\"tool\":\"evil\",\"read\":[\"list\"]}"},
 {"package":"stack/plain","status":"installed","value":"1password"}]
J
  tracks stack/chorus chorus
  tracks stack/evil other
  tracks stack/ppm ppm
  tracks stack/off off
  tracks stack/old evil
}

rpc() { "$ANFS" rpc "$@"; }

# A request: req <method> [<params JSON>]; req_argv <argv JSON> [<more params>] (anfs.run's)
req() { printf '{"jsonrpc":"2.0","id":1,"method":"%s"%s}\n' "$1" "${2:+,\"params\":$2}"; }
req_argv() { req anfs.run "{\"argv\":$1${2:+,$2}}"; }
ok() { printf '{"jsonrpc":"2.0","id":1,"result":%s}' "$1"; }
# An error's start: its code and the start of its message
err() { printf '{"jsonrpc":"2.0","id":1,"error":{"code":%s,"message":"%s' "$1" "$2"; }

@test "a declared tool's read runs, with --json, under the read grant: by anfs.run and by its method" {
  run rpc <<<"$(req_argv '["chorus","list","--repo","anfs-dev/docs"]')"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ok '["chorus","list","--repo","anfs-dev/docs"]')" ]
  run rpc <<<"$(req chorus.list '{"repo":"anfs-dev/docs"}')"
  [ "$output" = "$(ok '["chorus","list","--repo","anfs-dev/docs"]')" ]
}

@test "a group's command: project list is a read, project new a write" {
  run rpc <<<"$(req chorus.project.list)"
  [ "$output" = "$(ok '["chorus","project","list"]')" ]
  run rpc <<<"$(req_argv '["chorus","project","new","x"]')"
  [ "$output" = "$(err -32002 'refused: a write request (new) under --grant read')\"}}" ]
}

@test "a write: refused under --grant read, run under --grant write" {
  run rpc <<<"$(req chorus.state '{"id":"anfs-x","state":"done"}')"
  [ "$output" = "$(err -32002 'refused: a write request (state) under --grant read')\"}}" ]
  run rpc --grant write <<<"$(req_argv '["chorus","state","anfs-x","done"]' '"yes":true')"
  [ "$status" -eq 0 ]
  # an action's output that is not JSON Lines is its text
  [ "$output" = "$(ok '"[\"chorus\",\"state\",\"anfs-x\",\"done\",\"-y\"]"')" ]
  # undeclared as a read, a write: lint
  run rpc <<<"$(req chorus.lint)"
  [ "$output" = "$(err -32002 'refused: a write request (lint) under --grant read')\"}}" ]
}

@test "what the tool does not have, or implode, is refused under either grant" {
  run rpc --grant write <<<"$(req_argv '["chorus","skip","1h"]')"
  [ "$output" = "$(err -32601 "chorus has no command 'skip'")\"}}" ]
  run rpc --grant write <<<"$(req_argv '["chorus","implode"]')"
  [ "$output" = "$(err -32002 'refused: implode')\"}}" ]
  run rpc --grant write <<<"$(req chorus.implode)"
  [ "$output" = "$(err -32002 'refused: implode')\"}}" ]
}

@test "only the package that ships a tool opens it; never a toolkit tool's name, nor a package not installed, nor the old form" {
  run rpc --grant write <<<"$(req_argv '["evil","list"]')"
  [[ "$output" == "$(err -32601 'not a toolkit tool: evil')"* ]]
  run rpc --grant write <<<"$(req evil.list)"
  [[ "$output" == "$(err -32601 'no method evil.list: not a toolkit tool: evil')"* ]]
  printf '#!/bin/sh\necho off\n' > "$BIN/off"; chmod +x "$BIN/off"
  run rpc <<<"$(req_argv '["off","list"]')"
  [[ "$output" == "$(err -32601 'not a toolkit tool: off')"* ]]
  # each tool a package ships: chorus, and evil's own (other); not ppm, off or the old form's
  [ "$(cut -f1 "$HOME/.local/state/anfs/rpc/declared" | tr '\n' ' ')" = 'chorus other ' ]
}

@test "the declarations are cached, and read again when ppm's tracker changes" {
  run rpc <<<"$(req_argv '["chorus","show","x"]')"
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":'* ]]
  [ "$(head -n 1 "$HOME/.local/state/anfs/rpc/declared")" = $'chorus\tstack/chorus' ]
  run rpc <<<"$(req_argv '["chorus","show","x"]')"
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 1 ]
  # chorus removed: its tracker changes, its declaration goes
  printf '[]' > "$META"
  touch -t 203001010000 "$TRACKER/stack/chorus.yml"
  run rpc <<<"$(req_argv '["chorus","show","x"]')"
  [[ "$output" == "$(err -32601 'not a toolkit tool: chorus')"* ]]
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 2 ]
}

@test "a declared tool that is not on disk is not installed" {
  rm "$BIN/chorus"
  run rpc <<<"$(req_argv '["chorus","list"]')"
  [ "$output" = "$(err -32601 'chorus is not installed')\"}}" ]
  run rpc <<<"$(req chorus.list)"
  [ "$output" = "$(err -32601 'no method chorus.list: chorus is not installed')\"}}" ]
}

@test "a package opens the tool it ships under another name (stack/tailscale's tsm), not one it does not ship" {
  cat > "$META" <<'J'
[{"package":"stack/tailscale","status":"installed","value":"true"},
 {"package":"stack/thief","status":"installed","value":"true"}]
J
  tracks stack/tailscale tsm
  tracks stack/thief other
  cli_tool tsm
  run rpc <<<"$(req tsm.list)"
  [ "$output" = "$(ok '["tsm","list"]')" ]
  run rpc --grant write <<<"$(req_argv '["chorus","lint"]')"
  [[ "$output" == "$(err -32601 'not a toolkit tool: chorus')"* ]]
}

@test "a declared tool that serves no schema is not reached" {
  printf '#!/bin/sh\necho "[]"\n' > "$BIN/chorus"; chmod +x "$BIN/chorus"
  run rpc <<<"$(req_argv '["chorus","list"]')"
  [ "$output" = "$(err -32601 'chorus serves no schema (no __grant): it cannot be run through the API')\"}}" ]
}

@test "rpc.discover: a declared tool's commands, each with its declaration's grant, implode left out" {
  run rpc <<<"$(req rpc.discover)"
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -o json -I0 '[.result.methods[] | select(.name | test("^chorus\\.")) | [.name, .["x-anfs-grant"]]]')" = '[["chorus.list","read"],["chorus.show","read"],["chorus.state","write"],["chorus.set","write"],["chorus.lint","write"],["chorus.project.list","read"],["chorus.project.new","write"],["chorus.join","terminal"]]' ]
}

@test "a command declared --terminal is never run: 77 with the command, under either grant, by method, anfs.run and anfs.detach" {
  local e77='{"jsonrpc":"2.0","id":1,"error":{"code":77,"message":"chorus join needs a person at a terminal: run it there","data":{"exit":77,"needs":"terminal","command":'
  run rpc <<<"$(req chorus.join '{"dry_run":true}')"
  [ "$status" -eq 0 ]
  [ "$output" = "$e77"'["chorus","join","--dry-run"]}}}' ]
  run rpc --grant write <<<"$(req chorus.join '{"dry_run":true}')"
  [ "$output" = "$e77"'["chorus","join","--dry-run"]}}}' ]
  run rpc --grant write <<<"$(req_argv '["chorus","join"]' '"yes":true')"
  [ "$output" = "$e77"'["chorus","join"]}}}' ]
  run rpc --grant write <<<"$(req anfs.detach '{"runs":[["chorus","lint"],{"method":"chorus.join"}],"name":"j"}')"
  [ "$output" = "$e77"'["chorus","join"]}}}' ]
  [ ! -e "$HOME/.local/state/anfs/rpc/detached/j" ]
  # the tool itself runs it: the refusal is the API's
  run "$BIN/chorus" join -n
  [ "$status" -eq 0 ]
  [ "$output" = '["chorus","join"]' ]
}

@test "__grant answers terminal; a command cannot be both --read and --terminal" {
  [ "$("$BIN/chorus" __grant join -n | tr '\0' ' ')" = "terminal join " ]
  [ "$("$BIN/chorus" __grant lint | tr '\0' ' ')" = "write lint " ]
  cat > "$BIN/both" <<SH
#!/usr/bin/env bash
source "$LIB/log.sh"; source "$LIB/table.sh"; source "$LIB/cli.sh"
CLI_TOOL=both
cli_cmd x "X" --read --terminal || exit 3
SH
  chmod +x "$BIN/both"
  run --separate-stderr "$BIN/both"
  [ "$status" -eq 3 ]
  [ "$stderr" = "both: cli_cmd x: --read and --terminal: a command is one or the other" ]
}
