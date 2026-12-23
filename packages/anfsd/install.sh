# anfsd
#
# anfs/anfsd's hooks: anfsd, the anfs daemon (anfs-io/runtime; anfs/nats's lib/anfs.d/nats/bus.sh). post_install
# fetches the pinned release (pins.yml, lib/anfs/pins.sh) into ~/.local/share/anfsd/<version>/ and
# links it from ~/.local/bin; ANFSD_BIN (anfsd.local.env) runs one built from source instead, and
# is enough while no release is pinned. Then the service is written and loaded (io.anfs.anfsd,
# anfsd.service: after NATS, KillMode=process). post_remove unloads and deletes it and the link;
# ~/.local/state/anfsd (the cursors) stays.
#
# anfsd serves the toolkit API (anfs-rgori): post_install writes $ANFS_STATE_HOME/rpc/resident and
# has anfs/core's lib/anfs/rpc.sh install the socket for it (macOS: its own agent out, anfsd takes
# the port; Linux: the sockets given to anfsd.service) before the service is loaded; post_remove
# deletes the marker and puts anfs rpc's per-connection socket back.

_anfsd_pkg() {
  local here lib f
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  lib="$ANFS_LIB_DIR"
  for f in paths service pins rpc; do
    # shellcheck source=/dev/null
    source "$lib/$f.sh"
  done
  # shellcheck source=/dev/null
  source "$here/../nats/home/.local/lib/anfs.d/nats/bus.sh"
  ANFSD_PKG_DIR="$here"
  anfs_bus_paths
  # anfsd's log is in its own state (nats's bus.sh gives the unit's shape)
  ANFS_BUS_SVC_ANFSD[log]="$ANFSD_STATE_HOME/anfsd.log"
}

# Resident when this anfsd serves the API (`anfsd rpc check`: "anfsd rpc: on"; an older one, or
# ANFSD_RPC=off, says otherwise): the marker, then anfs/core's socket for it; else the marker goes
# and anfs rpc's own socket is put back (when it was resident)
_anfsd_rpc_resident() {
  local was=false
  anfs_rpc_resident && was=true
  if anfs_bus_anfsd_bin && [[ "$("$REPLY" rpc check 2>/dev/null </dev/null)" == "anfsd rpc: on" ]]; then
    mkdir -p "$ANFS_RPC_HOME"
    : > "$ANFS_RPC_HOME/resident"
    anfs_rpc_socket_install
  elif $was; then
    rm -f "$ANFS_RPC_HOME/resident"
    anfs_rpc_socket_install
  fi
}

post_install() {
  _anfsd_pkg
  if anfs_pin_fetch "$ANFSD_PKG_DIR/pins.yml" anfsd anfsd; then
    anfs_pin_link "$REPLY" anfsd || { ppm_fail "$PIN_ERR"; return; }
  elif [[ -n "${ANFSD_BIN:-}" ]]; then
    user_message "No anfsd release installed ($PIN_ERR); the service runs ANFSD_BIN=$ANFSD_BIN"
  else
    ppm_fail "$PIN_ERR; or build anfsd from source and set ANFSD_BIN in ~/.config/anfsd/anfsd.local.env (anfs/anfsd's README)"
    return
  fi
  _anfsd_rpc_resident
  mkdir -p -- "$ANFSD_STATE_HOME"
  chmod 700 "$ANFSD_STATE_HOME"
  if ! anfs_bus_anfsd_unit; then
    ppm_fail "ANFSD_BIN=$ANFSD_BIN is not an executable file"
    return
  fi
  anfs_service_load ANFS_BUS_SVC_ANFSD || { ppm_fail "anfsd's service anfsd.service is not running (above): the install is not done; ppm install anfs/anfsd tries again"; return; }
  user_message "anfsd ships the event log to NATS (${ANFS_BUS_ANFSD_FROM:-release}); anfs bus status"
}

post_remove() {
  _anfsd_pkg
  anfs_service_remove ANFS_BUS_SVC_ANFSD
  anfs_pin_unlink anfsd
  if anfs_rpc_resident; then
    rm -f "$ANFS_RPC_HOME/resident"
    anfs_rpc_socket_install
  fi
}
