#!/usr/bin/env bats
# anfs rpc runs a method in no space (anfs-0zvi6 Q12, lib/anfs/rpc.sh's anfs_rpc_no_space): it
# clears ANFS_SPACE and runs from /, so the active space is the method's space param alone (a
# command's shared --space). The real anfs in a temp $HOME; ppm a stub built like a real tool.
# Run: bats packages/core/tests/rpc-space.bats </dev/null

load not
load distro
load kinds

unset ANFS_JOB _ANFS_JOB_SAID ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$REPO/distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  BIN="$HOME/.local/bin"
  local tools="$BATS_TEST_TMPDIR/tools" t
  mkdir -p "$HOME/.local/lib" "$BIN" "$HOME/.config/anfs" "$tools" "$BATS_TEST_TMPDIR/here"
  ln -s "$REPO/distro/bin/anfs" "$BIN/anfs"
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON ANFS_STATE_HOME ANFS_RPC ANFS_RPC_TIMEOUT
  export ANFS_LOG=off GIT_CONFIG_NOSYSTEM=1
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  cat > "$BIN/ppm" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/table.sh"
source "$LIB/cli.sh"
CLI_TOOL=ppm CLI_VERSION=0.2.5
cli_cmd show "Where it runs" --space --grant read
cmd_show() { echo "\${ANFS_SPACE:-none}|\$PWD|\${_ANFS_SPACE_OPT:-none}"; }
cli_dispatch "\$@"
SH
  chmod +x "$BIN/ppm"
  stub_distro
  seed_kinds
  export ANFS_LIB
}

req() { printf '{"jsonrpc":"2.0","id":1,"method":"%s"%s}\n' "$1" "${2:+,\"params\":$2}"; }

@test "a method runs with no ANFS_SPACE, from /; its space param is the command's --space" {
  cd "$BATS_TEST_TMPDIR/here"
  ANFS_SPACE=acme/tech run "$BIN/anfs" rpc <<<"$(req ppm.show)"
  [ "$status" -eq 0 ]
  [ "$output" = '{"jsonrpc":"2.0","id":1,"result":"none|/|none"}' ]
  ANFS_SPACE=acme/tech run "$BIN/anfs" rpc <<<"$(req ppm.show '{"space":"acme/ops"}')"
  [ "$output" = '{"jsonrpc":"2.0","id":1,"result":"none|/|acme/ops"}' ]
}
