#!/usr/bin/env bash
# anfs/dsmd: dsmd's service, socket, binary and scope, for its hooks (install.sh). anfs bus
# status's dsmd row (anfs/anfsd's anfs-bus) names the same label, unit and socket file: change
# them in both (packages/dsmd/tests/dsmd.bats reads the row of what install.sh writes).
#
#   anfs_dsmd_paths   ANFS_DSMD_{CONFIG,DATA,STATE,CACHE}_HOME and its settings (anfs_tool_paths
#                     dsmd: ANFS_DSMD_BIN); ANFS_DSMD_SOCKET, the paths register's socket dsmd.sock
#                     (runtime.sockets: $XDG_RUNTIME_DIR/anfs/sockets on Linux, the state base's
#                     sockets/ on macOS), the file dsm's meta.served_by names; ANFS_DSMD_SVC, its
#                     service (lib/anfs/service.sh: io.anfs.dsmd, dsmd.service)
#   anfs_dsmd_bin     the program into REPLY: ANFS_DSMD_BIN (_ANFS_DSMD_FROM=source), else the
#                     release's link ~/.local/bin/dsmd (release); 1 when neither is an executable
#   anfs_dsmd_scope   machine.yml's dsmd.scope into REPLY (host, organisation or space; organisation
#                     when unset); 1 when it is another value, REPLY then organisation (what dsmd
#                     reads it as) and DSMD_SCOPE_ERR the value
#   anfs_dsmd_unit    write its service for the program: <dsmd> serve --socket <ANFS_DSMD_SOCKET>;
#                     1 when there is no program
#
# dsmd makes its socket (mode 0600) and the socket's directory (0700: on Linux the runtime
# directory is a tmpfs, empty at each boot) itself. Functions only, the bash floor. Needs paths.sh
# and service.sh.

# The socket's file in the register's socket activity: dsm's package.yml names it (meta.served_by)
ANFS_DSMD_SOCKET_FILE=dsmd.sock

anfs_dsmd_paths() {
  anfs_tool_paths dsmd
  anfs_path_reply socket "" "name=$ANFS_DSMD_SOCKET_FILE" || {
    echo "anfs: dsmd: $ANFS_PATH_ERROR (the paths register's socket)" >&2
    return 70
  }
  ANFS_DSMD_SOCKET="$REPLY"
  declare -gA ANFS_DSMD_SVC=(
    [label]=io.anfs.dsmd [unit]=dsmd.service [by]=anfs/dsmd
    [desc]="dsmd, the store engine kept resident" [log]="$ANFS_DSMD_STATE_HOME/dsmd.log"
  )
}

anfs_dsmd_bin() {
  _ANFS_DSMD_FROM=""
  if [[ -n "${ANFS_DSMD_BIN:-}" ]]; then
    REPLY="$ANFS_DSMD_BIN" _ANFS_DSMD_FROM=source
    [[ -x "$REPLY" && ! -d "$REPLY" ]]
    return
  fi
  REPLY=""
  [[ -L "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}/dsmd" ]] || return 1
  REPLY=$(readlink -- "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}/dsmd") _ANFS_DSMD_FROM=release
  [[ -x "$REPLY" ]]
}

anfs_dsmd_scope() {
  local v=""
  DSMD_SCOPE_ERR=""
  [[ ! -f "$_ANFS_MACHINE_FILE" ]] || v=$(yq -r '.dsmd.scope // ""' "$_ANFS_MACHINE_FILE" 2>/dev/null) || v=""
  case "$v" in
    "") REPLY=organisation ;;
    host|organisation|space) REPLY="$v" ;;
    *) REPLY=organisation DSMD_SCOPE_ERR="$v"; return 1 ;;
  esac
}

anfs_dsmd_unit() {
  anfs_dsmd_bin || return 1
  anfs_service_write ANFS_DSMD_SVC "$REPLY" serve --socket "$ANFS_DSMD_SOCKET"
}
