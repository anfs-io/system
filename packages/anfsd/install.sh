# anfsd
#
# anfs/anfsd's hooks: anfsd, the anfs daemon (anfs-io/runtime; anfs/nats's lib/anfs.d/nats/bus.sh). post_install
# fetches the pinned release (pins.yml, lib/anfs/pins.sh) into ~/.local/share/anfs/tools/anfsd/<version>/ and
# links it from ~/.local/bin; ANFS_ANFSD_BIN (anfsd.local.env) runs one built from source instead, and
# is enough while no release is pinned. Then the service is written and loaded (io.anfs.anfsd,
# anfsd.service: after NATS, KillMode=process). post_remove unloads and deletes it and the link;
# ~/.local/state/anfs/tools/anfsd (the cursors) stays.
#
# anfsd serves the toolkit API (anfs-rgori): post_install writes $ANFS_STATE_HOME/rpc/resident and
# has anfs/core's lib/anfs/rpc.sh install the socket for it (macOS: its own agent out, anfsd takes
# the port; Linux: the sockets given to anfsd.service) before the service is loaded; post_remove
# deletes the marker and puts anfs rpc's per-connection socket back.
#
# The packages' handlers reach anfsd on the bus, never by anfsd asking ppm (anfs-1e99h; anfs-l0jgc
# Q3): post_install registers anfsd_ppm_changed for ppm's callbacks, so each install and remove
# publishes every installed package's meta.schedule into ppm's KV bucket (handler.<org>.<name>,
# {"package","schedule"}; one no longer declared is deleted), through anfs/nats's kv.sh as NATS's
# user ppm; this install publishes them too. post_remove unregisters it.

_anfsd_pkg() {
  local here lib f
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  lib="$_ANFS_LIB_DIR"
  for f in paths service pins rpc; do
    # shellcheck source=/dev/null
    source "$lib/$f.sh"
  done
  # shellcheck source=/dev/null
  declare -F anfs_warn >/dev/null || source "$lib/log.sh"
  # shellcheck source=/dev/null
  declare -F anfs_callback_register >/dev/null || source "$lib/callbacks.sh"
  # shellcheck source=/dev/null
  source "$here/../nats/home/.local/lib/anfs.d/nats/bus.sh"
  # shellcheck source=/dev/null
  source "$here/../nats/home/.local/lib/anfs.d/nats/kv.sh"
  ANFSD_PKG_DIR="$here"
  anfs_bus_paths
  # anfsd's log is in its own state (nats's bus.sh gives the unit's shape)
  ANFS_BUS_SVC_ANFSD[log]="$ANFS_ANFSD_STATE_HOME/anfsd.log"
}

# Resident when this anfsd serves the API (`anfsd rpc check`: "anfsd rpc: on"; an older one, or
# ANFS_ANFSD_RPC=off, says otherwise): the marker, then anfs/core's socket for it; else the marker goes
# and anfs rpc's own socket is put back (when it was resident)
_anfsd_rpc_resident() {
  local was=false
  anfs_rpc_resident && was=true
  if anfs_bus_anfsd_bin && [[ "$("$REPLY" rpc check 2>/dev/null </dev/null)" == "anfsd rpc: on" ]]; then
    mkdir -p "$_ANFS_RPC_DIR"
    : > "$_ANFS_RPC_DIR/resident"
    anfs_rpc_socket_install
  elif $was; then
    rm -f "$_ANFS_RPC_DIR/resident"
    anfs_rpc_socket_install
  fi
}

# Every installed package's meta.schedule into ppm's bucket (handler.<org>.<name>), the keys of
# packages that no longer declare one deleted; a warning (never a failure) when the bus cannot
# take them: the next install or remove publishes them again
_anfsd_handlers_publish() {
  local json line pkg key k
  local -A want=()
  if ! json=$(ANFS_LOG=off ppm list --meta schedule --json </dev/null 2>/dev/null); then
    anfs_warn "anfsd: the packages' handlers not published (ppm list --meta schedule failed)"
    return 0
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    pkg=$(yq -p json -r '.package' <<< "$line")
    key="handler.${pkg/\//.}"
    want[$key]=1
    anfs_kv_put ppm "$key" "$line" ||
      { anfs_warn "anfsd: $pkg's handlers not published to the bus: $ANFS_KV_ERR (the next ppm install or remove publishes them)"; return 0; }
  done < <(yq -p json -o json -I0 '.[] | select(.status == "installed" or .status == "outdated")
    | select(.value != "" and .value != "null" and .value != "false")
    | {"package": .package, "schedule": (.value | from_json)}' <<< "$json" 2>/dev/null)
  local rc=0
  anfs_kv_keys ppm ppm || rc=$?
  (( rc != 2 )) || { anfs_warn "anfsd: the handlers on the bus not read back: $ANFS_KV_ERR"; return 0; }
  for k in "${ANFS_KV_KEYS[@]}"; do
    [[ "$k" == handler.* && -z "${want[$k]:-}" ]] || continue
    anfs_kv_del ppm "$k" || anfs_warn "anfsd: $k not deleted from the bus: $ANFS_KV_ERR"
  done
}

# ppm's callback (package.installed, package.removed): the handlers published again
anfsd_ppm_changed() {
  _anfsd_pkg
  _anfsd_handlers_publish
}

post_install() {
  _anfsd_pkg
  anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" anfsd_ppm_changed
  if anfs_pin_fetch "$ANFSD_PKG_DIR/pins.yml" anfsd anfsd; then
    anfs_pin_link "$REPLY" anfsd || { ppm_fail "$PIN_ERR"; return; }
  elif [[ -n "${ANFS_ANFSD_BIN:-}" ]]; then
    user_message "No anfsd release installed ($PIN_ERR); the service runs ANFS_ANFSD_BIN=$ANFS_ANFSD_BIN"
  else
    ppm_fail "$PIN_ERR; or build anfsd from source and set ANFS_ANFSD_BIN in ~/.config/anfs/tools/anfsd/anfsd.local.env (anfs/anfsd's README)"
    return
  fi
  _anfsd_rpc_resident
  mkdir -p -- "$ANFS_ANFSD_STATE_HOME"
  chmod 700 "$ANFS_ANFSD_STATE_HOME"
  if ! anfs_bus_anfsd_unit; then
    ppm_fail "ANFS_ANFSD_BIN=$ANFS_ANFSD_BIN is not an executable file"
    return
  fi
  anfs_service_load ANFS_BUS_SVC_ANFSD || { ppm_fail "anfsd's service anfsd.service is not running (above): the install is not done; ppm install anfs/anfsd tries again"; return; }
  _anfsd_handlers_publish
  user_message "anfsd ships the event log to NATS (${_ANFS_NATS_ANFSD_FROM:-release}); anfs bus status"
}

post_remove() {
  _anfsd_pkg
  anfs_callback_unregister ppm "$_PPM_CURRENT_PACKAGE"
  anfs_service_remove ANFS_BUS_SVC_ANFSD
  anfs_pin_unlink anfsd
  if anfs_rpc_resident; then
    rm -f "$_ANFS_RPC_DIR/resident"
    anfs_rpc_socket_install
  fi
}
