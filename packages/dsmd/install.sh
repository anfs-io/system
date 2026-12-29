# anfs/dsmd — dsmd, the store engine kept resident (anfs-klmu0; lib/anfs.d/dsmd/dsmd.sh, lib/anfs/service.sh)
#
# post_install takes the program: a pinned release when the package has a pins.yml (lib/anfs/pins.sh:
# fetched into ~/.local/share/anfs/tools/dsmd/<version>/, linked from ~/.local/bin/dsmd), else
# ANFS_DSMD_BIN (dsmd.local.env), which runs one built from source instead of a release too. With
# neither (no release yet, nothing built) it writes no service and says so: the reads run the
# tools, as without dsmd, and `stm install bus` still installs. Then its state directory (0700),
# the service (io.anfs.dsmd, dsmd.service: launchd KeepAlive and ThrottleInterval 10; systemd
# Restart=on-failure, RestartSec=5) running `<dsmd> serve --socket <the register's socket dsmd.sock>`,
# loaded (a running one restarted). post_remove unloads and deletes the service, its state, its
# cache, the socket and the release's link; a reinstall (ppm install -r) only writes it again.
# install_check says, for ppm install -n, the program, the service's file, how it is loaded and
# the scope a read has (machine.yml's dsmd.scope). Nothing here starts a service from a HOME that
# is not the user's own (service.sh's anfs_unit_home_ok) or from a job's sandbox.

_dsmd_pkg() {
  local here lib f
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  lib="$_ANFS_LIB_DIR"
  for f in paths service pins; do
    # shellcheck source=/dev/null
    source "$lib/$f.sh"
  done
  # shellcheck source=/dev/null
  declare -F anfs_warn >/dev/null || source "$lib/log.sh"
  # shellcheck source=/dev/null
  source "$here/home/.local/lib/anfs.d/dsmd/dsmd.sh"
  DSMD_PKG_DIR="$here"
  anfs_dsmd_paths
}

# The program for the service into REPLY (anfs_dsmd_bin's, after a pinned release is fetched and
# linked); 1 with DSMD_ERR when there is none (DSMD_NONE=true: nothing pinned and nothing set)
_dsmd_program() {
  DSMD_ERR="" DSMD_NONE=false
  if [[ -z "${ANFS_DSMD_BIN:-}" && -f "$DSMD_PKG_DIR/pins.yml" ]]; then
    anfs_pin_fetch "$DSMD_PKG_DIR/pins.yml" dsmd dsmd || { DSMD_ERR="$PIN_ERR"; return 1; }
    anfs_pin_link "$REPLY" dsmd || { DSMD_ERR="$PIN_ERR"; return 1; }
  fi
  anfs_dsmd_bin && return 0
  if [[ -n "${ANFS_DSMD_BIN:-}" ]]; then
    DSMD_ERR="ANFS_DSMD_BIN=$ANFS_DSMD_BIN is not an executable file"
  else
    DSMD_NONE=true
    DSMD_ERR="no dsmd release is pinned yet and ANFS_DSMD_BIN is not set (~/.config/anfs/tools/dsmd/dsmd.local.env: a dsmd built from a runtime checkout)"
  fi
  return 1
}

# The scope line, for -n and the install's message
_dsmd_scope_said() {
  if anfs_dsmd_scope; then REPLY="reads see the stores of: $REPLY (machine.yml's dsmd.scope)"
  else REPLY="machine.yml's dsmd.scope is '$DSMD_SCOPE_ERR', not host, organisation or space: dsmd reads it as organisation"
  fi
}

# For `ppm install -n` (read-only): what post_install would do
install_check() {
  _dsmd_pkg
  local how
  anfs_service_file ANFS_DSMD_SVC
  local unit="$REPLY"
  if [[ -z "${ANFS_DSMD_BIN:-}" && -f "$DSMD_PKG_DIR/pins.yml" ]] && anfs_pin_read "$DSMD_PKG_DIR/pins.yml" dsmd; then
    echo "dsmd $PIN_VERSION (release), linked from $(anfs_display "${_ANFS_PACKAGE_BIN:-$_ANFS_BIN_DIR}/dsmd")"
  elif anfs_dsmd_bin; then
    echo "dsmd: $(anfs_display "$REPLY") ($_ANFS_DSMD_FROM)"
  elif [[ -n "${ANFS_DSMD_BIN:-}" ]]; then
    echo "dsmd: ANFS_DSMD_BIN=$ANFS_DSMD_BIN is not an executable file: the install fails"
    return 0
  else
    echo "dsmd: no release pinned and no ANFS_DSMD_BIN: no service written (the reads run the tools)"
    return 0
  fi
  if [[ "$(anfs_service_os)" == macos ]]; then how="launchctl bootstrap gui/$(id -u) (io.anfs.dsmd, KeepAlive)"
  else how="systemctl --user enable dsmd.service and restart it (Restart=on-failure)"
  fi
  echo "its service $(anfs_display "$unit"): serve --socket $(anfs_display "$ANFS_DSMD_SOCKET")"
  echo "loaded: $how"
  _dsmd_scope_said
  echo "$REPLY"
}

post_install() {
  _dsmd_pkg
  if ! _dsmd_program; then
    if $DSMD_NONE; then user_message "dsmd not started: $DSMD_ERR; until it runs, the reads run the tools"; return 0; fi
    ppm_fail "$DSMD_ERR"
    return
  fi
  mkdir -p -- "$ANFS_DSMD_STATE_HOME"
  chmod 700 "$ANFS_DSMD_STATE_HOME"
  anfs_dsmd_unit || { ppm_fail "dsmd's service not written (above)"; return; }
  anfs_service_load ANFS_DSMD_SVC ||
    { ppm_fail "dsmd's service is not running (above): the install is not done; ppm install anfs/dsmd tries again"; return; }
  _dsmd_scope_said
  if [[ -n "$DSMD_SCOPE_ERR" ]]; then anfs_warn "$REPLY"; fi
  user_message "dsmd answers the store engine's reads on $(anfs_display "$ANFS_DSMD_SOCKET") (${_ANFS_DSMD_FROM}); $REPLY; anfs bus status dsmd"
}

post_remove() {
  # a reinstall only writes it again (post_install)
  ! ${keep_tracker:-false} || return 0
  _dsmd_pkg
  anfs_service_remove ANFS_DSMD_SVC || return 0
  anfs_pin_unlink dsmd
  rm -f -- "$ANFS_DSMD_SOCKET"
  rm -rf -- "$ANFS_DSMD_STATE_HOME" "$ANFS_DSMD_CACHE_HOME"
}
