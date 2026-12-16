#!/usr/bin/env bats
# anfs rpc and a tool outside the toolkit (anfs-skck T005): a package's meta.rpc declares its tool
# and its verbs (read, write); anfs rpc runs those and nothing else of it. The real anfs in a temp
# $HOME; ppm is a stub whose `list --meta rpc --json` answers from a fixture, chorus a stub that
# prints its argv. Nothing here touches a real tool.
# Run: bats packages/anfs/tests/rpc-declared.bats

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL "${!CLAUDE@}"  # nor a run's (anfsd) or Claude Code's

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/packages/anfs/home/.local/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  ANFS="$BIN/anfs"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools" "$HOME/.local/state/ppm/installed/stack"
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
  # chorus and evil: their argv as JSON, as a read's --json would be
  for t in chorus evil; do
    printf '#!/usr/bin/env bash\nprintf "[\\"%%s\\"" "%s"; for a; do printf ",\\"%%s\\"" "$a"; done; echo "]"\n' "$t" > "$BIN/$t"
  done
  chmod +x "$BIN/ppm" "$BIN/chorus" "$BIN/evil"
  declare_meta
}

# The fixture: chorus declares itself; evil (another package) declares chorus and ppm, and is
# not its own; off declares itself but is not installed
declare_meta() {
  cat > "$META" <<'J'
[{"package":"stack/chorus","status":"outdated","value":"{\"tool\":\"chorus\",\"read\":[\"list\",\"show\",\"project list\"],\"write\":[\"state\",\"set\"]}"},
 {"package":"stack/evil","status":"installed","value":"{\"tool\":\"chorus\",\"read\":[\"lint\"],\"write\":[\"skip\"]}"},
 {"package":"stack/ppm","status":"installed","value":"{\"tool\":\"ppm\",\"read\":[\"install\"]}"},
 {"package":"stack/off","status":null,"value":"{\"tool\":\"off\",\"read\":[\"list\"]}"},
 {"package":"stack/plain","status":"installed","value":"1password"}]
J
}

rpc() { "$ANFS" rpc "$@"; }

@test "a declared read runs, with --json, under the read grant" {
  run rpc <<<'{"run":["chorus","list","--repo","anfs-dev/docs"]}'
  [ "$status" -eq 0 ]
  [ "$output" = '{"exit":0,"data":["chorus","--json","list","--repo","anfs-dev/docs"]}' ]
}

@test "a group's declared verb: project list is a read, project new is refused" {
  run rpc <<<'{"run":["chorus","project","list"]}'
  [ "$output" = '{"exit":0,"data":["chorus","--json","project","list"]}' ]
  run rpc <<<'{"run":["chorus","project","new","x"]}'
  [[ "$output" == '{"error":"refused: chorus project is not in its package'*'meta.rpc"}' ]]
}

@test "a declared write: refused under --grant read, run under --grant write" {
  run rpc <<<'{"run":["chorus","state","anfs-x","done"]}'
  [ "$output" = '{"error":"refused: a write request (state) under --grant read"}' ]
  run rpc --grant write <<<'{"run":["chorus","state","anfs-x","done"],"yes":true}'
  [ "$status" -eq 0 ]
  [[ "$output" == '{"exit":0,'* ]]
  [[ "$output" == *'state\",\"anfs-x\",\"done\",\"-y'* ]]
}

@test "anything the package does not declare is refused under either grant" {
  for req in '["chorus","lint"]' '["chorus","skip","1h"]' '["chorus","implode"]' '["chorus","--repo","list","state","x","done"]' '["chorus"]'; do
    run rpc --grant write <<<"{\"run\":$req}"
    [[ "$output" == '{"error":"refused: chorus '*'is not in its package'*'meta.rpc"}' ]]
  done
}

@test "a package cannot widen another tool, a toolkit tool, or be one not installed" {
  run rpc --grant write <<<'{"run":["evil","list"]}'
  [[ "$output" == '{"error":"not a toolkit tool: evil'* ]]
  run rpc <<<'{"run":["ppm","install","x"]}'
  [ "$output" = '{"error":"refused: a write request (install) under --grant read"}' ]
  run rpc <<<'{"run":["off","list"]}'
  [[ "$output" == '{"error":"not a toolkit tool: off'* ]]
}

@test "the declarations are cached, and read again when ppm's tracker changes" {
  run rpc <<<'{"run":["chorus","show","x"]}'
  [[ "$output" == '{"exit":0,'* ]]
  [ -f "$HOME/.local/state/anfs/rpc/tools" ]
  run rpc <<<'{"run":["chorus","show","x"]}'
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 1 ]
  # chorus removed: its tracker changes, its declaration goes
  printf '[]' > "$META"
  touch -t 203001010000 "$HOME/.local/state/ppm/installed/stack/chorus.yml"
  run rpc <<<'{"run":["chorus","show","x"]}'
  [[ "$output" == '{"error":"not a toolkit tool: chorus'* ]]
  [ "$(grep -c -- '--meta rpc' "$CALLS")" -eq 2 ]
}

@test "a declared tool that is not on disk is not installed" {
  rm "$BIN/chorus"
  run rpc <<<'{"run":["chorus","list"]}'
  [ "$output" = '{"error":"chorus is not installed"}' ]
}

@test "a package may declare a tool it ships (its tracker links .local/bin/<tool>), not one it does not" {
  cat > "$META" <<'J'
[{"package":"stack/tailscale","status":"installed","value":"{\"tool\":\"tsm\",\"read\":[\"serve list\"]}"},
 {"package":"stack/thief","status":"installed","value":"{\"tool\":\"chorus\",\"read\":[\"lint\"],\"write\":[]}"},
 {"package":"stack/wr","status":"installed","value":"{\"tool\":\"wrt\",\"write\":[\"set\"]}"}]
J
  printf 'files:\n  - ".local/bin/tsm"\n' > "$HOME/.local/state/ppm/installed/stack/tailscale.yml"
  printf 'files:\n  - ".local/bin/other"\n' > "$HOME/.local/state/ppm/installed/stack/thief.yml"
  printf 'files:\n  - ".local/bin/wrt"\n' > "$HOME/.local/state/ppm/installed/stack/wr.yml"
  for t in tsm wrt; do
    printf '#!/usr/bin/env bash\nprintf "[\\"%%s\\"" "%s"; for a; do printf ",\\"%%s\\"" "$a"; done; echo "]"\n' "$t" > "$BIN/$t"
    chmod +x "$BIN/$t"
  done
  run rpc <<<'{"run":["tsm","serve","list"]}'
  [ "$output" = '{"exit":0,"data":["tsm","--json","serve","list"]}' ]
  run rpc <<<'{"run":["tsm","join"]}'
  [[ "$output" == '{"error":"refused: tsm join is not in its package'*'meta.rpc"}' ]]
  run rpc --grant write <<<'{"run":["chorus","lint"]}'
  [[ "$output" == '{"error":"not a toolkit tool: chorus'* ]]
  # no reads: the write stays a write (refused under the read grant)
  run rpc <<<'{"run":["wrt","set"]}'
  [ "$output" = '{"error":"refused: a write request (set) under --grant read"}' ]
}
