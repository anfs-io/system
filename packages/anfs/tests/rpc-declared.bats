#!/usr/bin/env bats
# anfs rpc and a tool outside the toolkit (anfs-skck T005; anfs-73dj6): a package says meta:
# {rpc: true}, and anfs rpc runs the tools it ships (its ppm tracker's .local/bin/<tool>), each
# command under the grant its own cli_cmd declares (--grant read, else a write). The real anfs in a temp
# $HOME; ppm is a stub whose `list --meta rpc --json` answers from a fixture, chorus a tool on
# cli.sh whose commands print their argv. Nothing here touches a real tool.
# Run: bats packages/anfs/tests/rpc-declared.bats

load not
load distro

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  ANFS="$BIN/anfs"
  TRACKER="$HOME/.local/state/ppm/installed"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools" "$TRACKER/stack" "$TRACKER/core"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$REPO/distro/bin/anfs" "$ANFS"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON ANFS_STATE_HOME PPM_STATE_HOME
  unset ANFS_RPC ANFS_RPC_TIMEOUT SUDO_ASKPASS
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  META="$BATS_TEST_TMPDIR/meta.json"
  CALLS="$BATS_TEST_TMPDIR/ppm-calls"

  # ppm list --meta rpc --json: the fixture; every call counted
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
echo "\$*" >> "$CALLS"
[[ "\$*" == "list --meta rpc --json" ]] && cat "$META"
SH
  chmod +x "$BIN/ppm"
  stub_distro
  for t in chorus evil; do cli_tool "$t"; done
  declare_meta
}

# <tool> on cli.sh: reads list, show, "project list"; writes state, set, lint, "project new"; join
# needs a terminal (--grant terminal); each prints its argv as JSON
cli_tool() {
  cat > "$BIN/$1" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=$1 CLI_VERSION=0.36.0
argv() { printf '["$1"'; local a; for a in "\$@"; do printf ',"%s"' "\$a"; done; echo "]"; }
cli_cmd list "Items" --grant read --opt "--repo ID: The store" --opt "--state S: Only these"
cli_cmd show "One" --grant read --arg "id"
cli_cmd state "Set its state" --arg "id" --arg "state"
cli_cmd set "Set a field" --arg "id" --arg "field"
cli_cmd lint "Check"
cli_cmd implode "Gone"
cli_group project "Projects"
cli_cmd "project list" "Projects" --grant read
cli_cmd "project new" "A project" --arg "name"
cli_cmd join "Sign in" --grant terminal --opt "-n --dry-run: Say what would run"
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

# A request: req <method> [<params JSON>]
req() { printf '{"jsonrpc":"2.0","id":1,"method":"%s"%s}\n' "$1" "${2:+,\"params\":$2}"; }
ok() { printf '{"jsonrpc":"2.0","id":1,"result":%s}' "$1"; }
# An error's start: its code and the start of its message
err() { printf '{"jsonrpc":"2.0","id":1,"error":{"code":%s,"message":"%s' "$1" "$2"; }

@test "a declared tool's read runs, with --json, under the read grant, by its method" {
  run rpc <<<"$(req chorus.list '{"repo":"anfs-dev/docs"}')"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ok '["chorus","list","--repo","anfs-dev/docs"]')" ]
}

@test "a group's command: project list is a read, project new a write" {
  run rpc <<<"$(req chorus.project.list)"
  [ "$output" = "$(ok '["chorus","project","list"]')" ]
  run rpc <<<"$(req chorus.project.new '{"name":"x"}')"
  [ "$output" = "$(err -32002 'refused: a write method (new) under the read grant')\"}}" ]
}

@test "a write: refused under --grant read, run under --grant write" {
  run rpc <<<"$(req chorus.state '{"id":"anfs-x","state":"done"}')"
  [ "$output" = "$(err -32002 'refused: a write method (state) under the read grant')\"}}" ]
  run rpc --grant write <<<"$(req chorus.state '{"id":"anfs-x","state":"done","yes":true}')"
  [ "$status" -eq 0 ]
  # an action's output that is not JSON Lines is its text
  [ "$output" = "$(ok '"[\"chorus\",\"state\",\"anfs-x\",\"done\",\"-y\"]"')" ]
  # undeclared as a read, a write: lint
  run rpc <<<"$(req chorus.lint)"
  [ "$output" = "$(err -32002 'refused: a write method (lint) under the read grant')\"}}" ]
}

@test "what the tool does not have, or implode, is refused under either grant" {
  run rpc --grant write <<<"$(req chorus.skip)"
  [ "$output" = "$(err -32601 "no method chorus.skip: chorus has no command 'skip'")\"}}" ]
  run rpc --grant write <<<"$(req chorus.implode)"
  [ "$output" = "$(err -32002 'refused: implode')\"}}" ]
}

@test "only the package that ships a tool opens it; never a toolkit tool's name, nor a package not installed, nor the old form" {
  run rpc --grant write <<<"$(req evil.list)"
  [[ "$output" == "$(err -32601 'no method evil.list: not a toolkit tool: evil')"* ]]
  printf '#!/bin/sh\necho off\n' > "$BIN/off"; chmod +x "$BIN/off"
  run rpc <<<"$(req off.list)"
  [[ "$output" == "$(err -32601 'no method off.list: not a toolkit tool: off')"* ]]
  # each tool a package ships: chorus, and evil's own (other); not ppm, off or the old form's
  [ "$(cut -f1 "$HOME/.local/state/anfs/rpc/declared" | tr '\n' ' ')" = 'chorus other ' ]
}

@test "the declarations are cached, and read again when ppm's tracker changes" {
  run rpc <<<"$(req chorus.show '{"id":"x"}')"
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":'* ]]
  [ "$(head -n 1 "$HOME/.local/state/anfs/rpc/declared")" = $'chorus\tstack/chorus' ]
  run rpc <<<"$(req chorus.show '{"id":"x"}')"
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 1 ]
  # chorus removed: its tracker changes, its declaration goes
  printf '[]' > "$META"
  touch -t 203001010000 "$TRACKER/stack/chorus.yml"
  run rpc <<<"$(req chorus.show '{"id":"x"}')"
  [[ "$output" == "$(err -32601 'no method chorus.show: not a toolkit tool: chorus')"* ]]
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 2 ]
}

@test "a declared tool that is not on disk is not installed" {
  rm "$BIN/chorus"
  run rpc <<<"$(req chorus.list)"
  [ "$output" = "$(err -32601 'no method chorus.list: chorus is not installed')\"}}" ]
}

@test "a package opens the tool it ships under another name (core/tsm's tsm), not one it does not ship" {
  cat > "$META" <<'J'
[{"package":"core/tsm","status":"installed","value":"true"},
 {"package":"stack/thief","status":"installed","value":"true"}]
J
  tracks core/tsm tsm
  tracks stack/thief other
  cli_tool tsm
  run rpc <<<"$(req tsm.list)"
  [ "$output" = "$(ok '["tsm","list"]')" ]
  run rpc --grant write <<<"$(req chorus.lint)"
  [[ "$output" == "$(err -32601 'no method chorus.lint: not a toolkit tool: chorus')"* ]]
}

@test "a declared tool that serves no schema is not reached" {
  printf '#!/bin/sh\necho "[]"\n' > "$BIN/chorus"; chmod +x "$BIN/chorus"
  run rpc <<<"$(req chorus.list)"
  [ "$output" = "$(err -32601 'no method chorus.list: chorus serves no schema: it cannot be run through the API')\"}}" ]
}

@test "rpc.discover: a declared tool's commands, each with its declaration's grant, implode left out" {
  run rpc <<<"$(req rpc.discover)"
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -o json -I0 '[.result.methods[] | select(.name | test("^chorus\\.")) | [.name, .["x-anfs-grant"]]]')" = '[["chorus.list","read"],["chorus.show","read"],["chorus.state","write"],["chorus.set","write"],["chorus.lint","write"],["chorus.project.list","read"],["chorus.project.new","write"],["chorus.join","terminal"]]' ]
}

@test "a command declared --grant terminal is never run: 77 with the command, under either grant, by method and in anfs.detach" {
  local e77='{"jsonrpc":"2.0","id":1,"error":{"code":77,"message":"chorus join needs a person at a terminal: run it there","data":{"exit":77,"needs":"terminal","command":'
  run rpc <<<"$(req chorus.join '{"dry_run":true}')"
  [ "$status" -eq 0 ]
  [ "$output" = "$e77"'["chorus","join","--dry-run"]}}}' ]
  run rpc --grant write <<<"$(req chorus.join '{"dry_run":true}')"
  [ "$output" = "$e77"'["chorus","join","--dry-run"]}}}' ]
  run rpc --grant write <<<"$(req chorus.join '{"yes":true}')"
  [ "$output" = "$e77"'["chorus","join","-y"]}}}' ]
  run rpc --grant write <<<"$(req anfs.detach '{"calls":[{"method":"chorus.lint"},{"method":"chorus.join"}],"name":"j"}')"
  [ "$output" = "$e77"'["chorus","join"]}}}' ]
  [ ! -e "$HOME/.local/state/anfs/rpc/detached/j" ]
  # the tool itself runs it: the refusal is the API's
  run "$BIN/chorus" join -n
  [ "$status" -eq 0 ]
  [ "$output" = '["chorus","join"]' ]
}

@test "__grant answers terminal; a command cannot be both --grant read and --grant terminal" {
  [ "$("$BIN/chorus" __grant join -n | tr '\0' ' ')" = "terminal join " ]
  [ "$("$BIN/chorus" __grant lint | tr '\0' ' ')" = "write lint " ]
  cat > "$BIN/both" <<SH
#!/usr/bin/env bash
source "$LIB/log.sh"; source "$LIB/table.sh"; source "$LIB/cli.sh"
CLI_TOOL=both
cli_cmd x "X" --grant read --grant terminal || exit 3
SH
  chmod +x "$BIN/both"
  run --separate-stderr "$BIN/both"
  [ "$status" -eq 3 ]
  [ "$stderr" = "both: cli_cmd x: --grant read and --grant terminal: a command is one or the other" ]
  sed -i.bak 's/--grant read --grant terminal/--grant write/' "$BIN/both"
  run --separate-stderr "$BIN/both"
  [ "$status" -eq 3 ]
  [ "$stderr" = "both: cli_cmd x: --grant is read or terminal, not 'write'" ]
}

@test "the reads that changed nothing but carried the write grant are reads (anfs-x11ls: anfsd denies every write to a run)" {
  local d="$BATS_TEST_DIRNAME/../../../distro/bin" p="$BATS_TEST_DIRNAME/../.."
  g() { "$@" | tr '\0' ' ' | cut -d' ' -f1; }
  [ "$(g "$d/anfs" __grant config get X)" = read ]
  [ "$(g "$d/anfs" __grant log)" = read ]
  [ "$(g "$d/anfs" __grant callback list)" = read ]
  [ "$(g "$d/anfs" __grant tool check ppm)" = read ]
  [ "$(g "$d/anfs" __grant report diag)" = read ]
  [ "$(g "$d/anfs" __grant report check)" = read ]
  [ "$(g "$d/ppm" __grant check)" = read ]
  [ "$(g "$d/ppm" __grant config get X)" = read ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant unhandled)" = read ]
  [ "$(g "$p/dsm/home/.local/bin/dsm" __grant lint)" = read ]
  [ "$(g "$p/tsm/home/.local/bin/tsm" __grant info)" = read ]
  [ "$(g "$p/tsm/home/.local/bin/tsm" __grant prereqs)" = read ]
  [ "$(g "$d/ppm" __grant deps x)" = read ]
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant lease holder r)" = read ]
  [ "$(PCM_LIB_DIR="$p/pcm/home/.local/lib/pcm" g "$p/pcm/home/.local/bin/pcm" __grant ps)" = read ]
  [ "$(PCM_LIB_DIR="$p/pcm/home/.local/lib/pcm" g "$p/pcm/home/.local/bin/pcm" __grant outdated)" = read ]
  [ "$(PCM_LIB_DIR="$p/pcm/home/.local/lib/pcm" g "$p/pcm/home/.local/bin/pcm" __grant machine supported)" = read ]
  [ "$(PMM_SOCK_DIR="$BATS_TEST_TMPDIR/sock" PMM_LIB_DIR="$p/pmm/home/.local/lib/pmm" g "$p/pmm/home/.local/bin/pmm" __grant ps)" = read ]
  # a read with a flag that writes is a write with it (wsm id --new)
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant id)" = read ]
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant id --new)" = write ]
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant repo id --new)" = write ]
  # a write stays one
  [ "$(g "$d/anfs" __grant config set X=1)" = write ]
}
