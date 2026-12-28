# anfs
#
# anfs/core's hooks: the toolkit API's socket (lib/anfs/rpc.sh). post_install writes and
# loads it: a launchd agent on macOS (TCP 127.0.0.1:47100, a token per grant), two systemd user
# sockets on Linux (rpc.sock read, rpc-write.sock write); anfsd's when anfs/anfsd is installed
# (rpc.sh, resident). post_remove unloads and deletes it; the
# tokens stay in $ANFS_STATE_HOME/rpc for a reinstall (anfs implode deletes them).
#
# The lib is the one ppm runs on (_ANFS_LIB_DIR: the installed anfs's).

_anfs_pkg_rpc() {
  # shellcheck source=/dev/null
  source "$_ANFS_LIB_DIR/paths.sh"
  # shellcheck source=/dev/null
  source "$_ANFS_LIB_DIR/rpc.sh"
}

post_install() {
  _anfs_pkg_rpc
  # refused from a HOME other than the user's own (rpc.sh, anfs_unit_home_ok): the install fails
  anfs_rpc_socket_install || return
  local by=""
  ! anfs_rpc_resident || by=" (anfsd's: anfs/anfsd serves it)"
  if [[ "$(_anfs_rpc_os)" == macos ]]; then
    user_message "The toolkit API listens on 127.0.0.1:$ANFS_RPC_PORT${by:- (launchd $ANFS_RPC_LABEL)};" \
                 " a connection's first line is {\"token\":\"...\"}, from \$ANFS_STATE_HOME/rpc/token.read or token.write"
  else
    user_message "The toolkit API listens on \$XDG_RUNTIME_DIR/anfs/rpc.sock (read) and rpc-write.sock (write)$by"
  fi
}

post_remove() {
  _anfs_pkg_rpc
  anfs_rpc_socket_remove
}
