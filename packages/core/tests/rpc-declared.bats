#!/usr/bin/env bats
# anfs rpc and a tool outside the toolkit (anfs-skck T005; anfs-73dj6): a package says meta:
# {rpc: true}, and anfs rpc runs the tools it ships (its ppm tracker's .local/bin/<tool>), each
# command under the grant its own cli_cmd declares (--grant read, else a write). The real anfs in a temp
# $HOME; ppm is a stub whose `list --meta rpc --json` answers from a fixture, notes a tool on
# cli.sh whose commands print their argv. Nothing here touches a real tool.
# Run: bats packages/core/tests/rpc-declared.bats

load not
load distro

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  ANFS="$BIN/anfs"
  TRACKER="$HOME/.local/state/anfs/tools/ppm/installed"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools" "$TRACKER/stack" "$TRACKER/core"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$REPO/distro/bin/anfs" "$ANFS"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON ANFS_STATE_HOME ANFS_PPM_STATE_HOME
  unset ANFS_RPC ANFS_RPC_TIMEOUT SUDO_ASKPASS
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  META="$BATS_TEST_TMPDIR/meta.json"
  CALLS="$BATS_TEST_TMPDIR/ppm-calls"
  SERVED="$BATS_TEST_TMPDIR/served.json"

  # ppm list --meta rpc --json: the fixture; every call counted
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
echo "\$*" >> "$CALLS"
[[ "\$*" == "list --meta rpc --json" ]] && cat "$META"
[[ "\$*" != "list --meta served_by --json" ]] || cat "$SERVED" 2>/dev/null || echo '[]'
SH
  chmod +x "$BIN/ppm"
  stub_distro
  for t in notes evil; do cli_tool "$t"; done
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

# The fixture: stack/notes says rpc: true and ships notes; stack/evil says it too but ships none
# of these (its tracker links other); stack/ppm says it of a toolkit tool's name; stack/off is not
# installed; stack/old has the old form, which counts for nothing
declare_meta() {
  cat > "$META" <<'J'
[{"package":"stack/notes","status":"outdated","value":"true"},
 {"package":"stack/evil","status":"installed","value":"true"},
 {"package":"stack/ppm","status":"installed","value":"true"},
 {"package":"stack/off","status":null,"value":"true"},
 {"package":"stack/old","status":"installed","value":"{\"tool\":\"evil\",\"read\":[\"list\"]}"},
 {"package":"stack/plain","status":"installed","value":"acme"}]
J
  tracks stack/notes notes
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
  run rpc <<<"$(req notes.list '{"repo":"anfs-dev/docs"}')"
  [ "$status" -eq 0 ]
  [ "$output" = "$(ok '["notes","list","--repo","anfs-dev/docs"]')" ]
}

@test "a group's command: project list is a read, project new a write" {
  run rpc <<<"$(req notes.project.list)"
  [ "$output" = "$(ok '["notes","project","list"]')" ]
  run rpc <<<"$(req notes.project.new '{"name":"x"}')"
  [ "$output" = "$(err -32002 'refused: a write method (new) under the read grant')\"}}" ]
}

@test "a write: refused under --grant read, run under --grant write" {
  run rpc <<<"$(req notes.state '{"id":"anfs-x","state":"done"}')"
  [ "$output" = "$(err -32002 'refused: a write method (state) under the read grant')\"}}" ]
  run rpc --grant write <<<"$(req notes.state '{"id":"anfs-x","state":"done","yes":true}')"
  [ "$status" -eq 0 ]
  # an action's output that is not JSON Lines is its text
  [ "$output" = "$(ok '"[\"notes\",\"state\",\"anfs-x\",\"done\",\"-y\"]"')" ]
  # undeclared as a read, a write: lint
  run rpc <<<"$(req notes.lint)"
  [ "$output" = "$(err -32002 'refused: a write method (lint) under the read grant')\"}}" ]
}

@test "what the tool does not have, or implode, is refused under either grant" {
  run rpc --grant write <<<"$(req notes.skip)"
  [ "$output" = "$(err -32601 "no method notes.skip: notes has no command 'skip'")\"}}" ]
  run rpc --grant write <<<"$(req notes.implode)"
  [ "$output" = "$(err -32002 'refused: implode')\"}}" ]
}

@test "only the package that ships a tool opens it; never a toolkit tool's name, nor a package not installed, nor the old form" {
  run rpc --grant write <<<"$(req evil.list)"
  [[ "$output" == "$(err -32601 'no method evil.list: not a toolkit tool: evil')"* ]]
  printf '#!/bin/sh\necho off\n' > "$BIN/off"; chmod +x "$BIN/off"
  run rpc <<<"$(req off.list)"
  [[ "$output" == "$(err -32601 'no method off.list: not a toolkit tool: off')"* ]]
  # each tool a package ships: notes, and evil's own (other); not ppm, off or the old form's
  [ "$(cut -f1 "$HOME/.local/state/anfs/rpc/declared" | tr '\n' ' ')" = 'notes other ' ]
}

@test "the declarations are cached, and read again when ppm's tracker changes" {
  run rpc <<<"$(req notes.show '{"id":"x"}')"
  [[ "$output" == '{"jsonrpc":"2.0","id":1,"result":'* ]]
  [ "$(head -n 1 "$HOME/.local/state/anfs/rpc/declared")" = $'notes\tstack/notes' ]
  run rpc <<<"$(req notes.show '{"id":"x"}')"
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 1 ]
  # notes removed: its tracker goes (ppm's records replaced or removed change their folder's
  # time), its declaration goes
  printf '[]' > "$META"
  rm "$TRACKER/stack/notes.yml"
  touch -t 203001010000 "$TRACKER/stack"
  run rpc <<<"$(req notes.show '{"id":"x"}')"
  [[ "$output" == "$(err -32601 'no method notes.show: not a toolkit tool: notes')"* ]]
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 2 ]
}

@test "a declared tool that is not on disk is not installed" {
  rm "$BIN/notes"
  run rpc <<<"$(req notes.list)"
  [ "$output" = "$(err -32601 'no method notes.list: notes is not installed')\"}}" ]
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
  run rpc --grant write <<<"$(req notes.lint)"
  [[ "$output" == "$(err -32601 'no method notes.lint: not a toolkit tool: notes')"* ]]
}

@test "a declared tool that serves no schema is not reached" {
  printf '#!/bin/sh\necho "[]"\n' > "$BIN/notes"; chmod +x "$BIN/notes"
  run rpc <<<"$(req notes.list)"
  [ "$output" = "$(err -32601 'no method notes.list: notes serves no schema: it cannot be run through the API')\"}}" ]
}

@test "rpc.discover: a declared tool's commands, each with its declaration's grant, implode left out" {
  run rpc <<<"$(req rpc.discover)"
  [ "$status" -eq 0 ]
  [ "$(printf '%s' "$output" | yq -p json -o json -I0 '[.result.methods[] | select(.name | test("^notes\\.")) | [.name, .["x-anfs-grant"]]]')" = '[["notes.list","read"],["notes.show","read"],["notes.state","write"],["notes.set","write"],["notes.lint","write"],["notes.project.list","read"],["notes.project.new","write"],["notes.join","terminal"]]' ]
}

@test "a command declared --grant terminal is never run: 77 with the command, under either grant, by method and in anfs.call.create" {
  local e77='{"jsonrpc":"2.0","id":1,"error":{"code":77,"message":"notes join needs a person at a terminal: run it there","data":{"exit":77,"needs":"terminal","command":'
  run rpc <<<"$(req notes.join '{"dry_run":true}')"
  [ "$status" -eq 0 ]
  [ "$output" = "$e77"'["notes","join","--dry-run"]}}}' ]
  run rpc --grant write <<<"$(req notes.join '{"dry_run":true}')"
  [ "$output" = "$e77"'["notes","join","--dry-run"]}}}' ]
  run rpc --grant write <<<"$(req notes.join '{"yes":true}')"
  [ "$output" = "$e77"'["notes","join","-y"]}}}' ]
  run rpc --grant write <<<"$(req anfs.call.create '{"calls":[{"method":"notes.lint"},{"method":"notes.join"}],"name":"j"}')"
  [ "$output" = "$e77"'["notes","join"]}}}' ]
  [ ! -e "$HOME/.local/state/anfs/rpc/detached/j" ]
  # the tool itself runs it: the refusal is the API's
  run "$BIN/notes" join -n
  [ "$status" -eq 0 ]
  [ "$output" = '["notes","join"]' ]
}

@test "__grant answers terminal; a command cannot be both --grant read and --grant terminal" {
  [ "$("$BIN/notes" __grant join -n | tr '\0' ' ')" = "terminal join " ]
  [ "$("$BIN/notes" __grant lint | tr '\0' ' ')" = "write lint " ]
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
  [ "$(g "$d/anfs" __grant config show X)" = read ]
  [ "$(g "$d/anfs" __grant logs)" = read ]
  [ "$(g "$d/ppm" __grant installation validate)" = read ]
  [ "$(g "$d/ppm" __grant config show X)" = read ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant unhandled)" = read ]
  # agm message (anfs-iwpr3): its reads and its writes
  [ "$(g "$p/agm/home/.local/bin/agm" __grant message list)" = read ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant message show x)" = read ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant message summary)" = read ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant message answer x done)" = write ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant message send hi)" = write ]
  [ "$(g "$p/dsm/home/.local/bin/dsm" __grant validate)" = read ]
  [ "$(g "$p/tsm/home/.local/bin/tsm" __grant info)" = read ]
  [ "$(g "$p/tsm/home/.local/bin/tsm" __grant prereqs)" = read ]
  [ "$(g "$d/ppm" __grant dependency list x)" = read ]
  [ "$(g "$p/agm/home/.local/bin/agm" __grant coordinator show anfs)" = read ]
  [ "$(ANFS_PCM_LIB_HOME="$p/pcm/home/.local/lib/anfs/tools/pcm" g "$p/pcm/home/.local/bin/pcm" __grant ps)" = read ]
  [ "$(ANFS_PCM_LIB_HOME="$p/pcm/home/.local/lib/anfs/tools/pcm" g "$p/pcm/home/.local/bin/pcm" __grant machine show)" = read ]
  [ "$(_PMM_SOCK_DIR="$BATS_TEST_TMPDIR/sock" ANFS_PMM_LIB_HOME="$p/pmm/home/.local/lib/anfs/tools/pmm" g "$p/pmm/home/.local/bin/pmm" __grant ps)" = read ]
  # a read with a flag that writes is a write with it (wsm repo show --new)
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant show x)" = read ]
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant id create x)" = write ]
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant repo show)" = read ]
  [ "$(g "$p/wsm/home/.local/bin/wsm" __grant repo show --new)" = write ]
  # a write stays one
  [ "$(g "$d/anfs" __grant config set X=1)" = write ]
}

# served_by (anfs-klmu0): stack/notes declares a resident server, notesd, keeping two of its
# methods; stack/evil names a notes method too, and a server of its own
declare_served() {
  mkdir -p "$BATS_TEST_TMPDIR/pkgs/notes" "$BATS_TEST_TMPDIR/pkgs/evil"
  touch "$BATS_TEST_TMPDIR/pkgs/notes/package.yml" "$BATS_TEST_TMPDIR/pkgs/evil/package.yml"
  cat > "$SERVED" <<J
[{"package":"stack/notes","status":"installed","dir":"$BATS_TEST_TMPDIR/pkgs/notes","value":"{\\"notesd\\":{\\"socket\\":\\"notesd.sock\\",\\"methods\\":[\\"notes.list\\",\\"notes.show\\"]}}"},
 {"package":"stack/evil","status":"installed","dir":"$BATS_TEST_TMPDIR/pkgs/evil","value":"{\\"evild\\":{\\"socket\\":\\"evild.sock\\",\\"methods\\":[\\"notes.project.list\\",\\"other.list\\"]}}"},
 {"package":"stack/off","status":null,"value":"{\\"offd\\":{\\"socket\\":\\"offd.sock\\",\\"methods\\":[\\"notes.lint\\"]}}"}]
J
}

@test "served_by: a package's resident server keeps its own tools' methods: x-anfs-served-by, and the table's servers with each socket" {
  declare_served
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
  run rpc <<<"$(req rpc.discover)"
  [ "$status" -eq 0 ]
  json=$output
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '[.result.methods[] | select(.["x-anfs-served-by"]) | [.name, .["x-anfs-served-by"]]]')" = '[["notes.list","notesd"],["notes.show","notesd"]]' ]
  # evil names notes' method: notes is not its tool, so nothing; a package not installed counts for nothing
  [ "$(q '[.result.methods[] | select(.name == "notes.project.list" or .name == "notes.lint") | has("x-anfs-served-by")]')" = '[false,false]' ]
  run "$ANFS" __rpctable
  [ "$status" -eq 0 ]
  json=$output
  # only a server a method names; its socket the paths register's (runtime.sockets/<file>)
  [ "$(q '.servers')" = "{\"notesd\":{\"socket\":\"$XDG_RUNTIME_DIR/anfs/sockets/notesd.sock\"}}" ]
  [ "$(q '[.discover.methods[] | select(.name == "notes.list") | .["x-anfs-served-by"]]')" = '["notesd"]' ]
  # the declaring package.yml makes the table stale
  [ "$(q '[.watch[] | select(. == "'"$BATS_TEST_TMPDIR/pkgs/notes/package.yml"'")] | length')" = 1 ]
  # no runtime directory (macOS): the state base's
  json=$(XDG_RUNTIME_DIR= "$ANFS" __rpctable)
  [ "$(q '.servers.notesd.socket')" = "\"$HOME/.local/state/anfs/sockets/notesd.sock\"" ]
}

@test "served_by: none declared is no key on a method and an empty servers; the declaration is cached" {
  run "$ANFS" __rpctable
  [ "$status" -eq 0 ]
  json=$output
  q() { printf '%s' "$json" | yq -p json -o json -I0 "$1"; }
  [ "$(q '.servers')" = '{}' ]
  [ "$(q '[.discover.methods[] | select(has("x-anfs-served-by"))] | length')" = 0 ]
  n=$(grep -c -- '--meta served_by' "$CALLS")
  [ "$n" -ge 1 ]
  "$ANFS" __rpctable >/dev/null
  [ "$(grep -c -- '--meta served_by' "$CALLS")" -eq "$n" ]
  # a package installed since: read again
  declare_served
  touch -t 203001010000 "$TRACKER/stack"
  json=$("$ANFS" __rpctable)
  [ "$(grep -c -- '--meta served_by' "$CALLS")" -gt "$n" ]
  [ "$(q '.servers | keys')" = '["notesd"]' ]
}
