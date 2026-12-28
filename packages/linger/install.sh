# anfs/linger — systemd's linger for this user (anfs-fdl9a; lib/anfs/service.sh)
#
# post_install turns linger on when it is off (anfs_service_linger: loginctl, then sudo -n, else
# the one sudo line for the person; never a prompt, never a failure) and records what it did in
# $ANFS_STATE_HOME/linger. post_remove turns it off only when that record says anfs turned it on
# (anfs_service_linger_off): linger the person had before anfs stays on. ANFS_LINGER=false leaves
# it alone both ways. A reinstall (ppm install -r) changes nothing; ppm's implode (and so anfs
# implode) does turn it off. install_check says, for ppm install -n, what post_install would change.
# Nothing on macOS: service.sh's functions are Linux only (anfs_service_os).

_linger_pkg() {
  local f
  for f in paths service; do
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/$f.sh"
  done
}

# For `ppm install -n` (read-only): the change post_install would make, if any
install_check() {
  _linger_pkg
  local user v
  [[ "$(anfs_service_os)" == linux ]] && command -v loginctl >/dev/null 2>&1 || return 0
  [[ "${ANFS_LINGER:-true}" != false ]] || return 0
  user=$(id -un)
  v=$(loginctl show-user "$user" -p Linger --value 2>/dev/null </dev/null) || v=""
  [[ "$v" != yes ]] || return 0
  echo "systemd's linger on for $user, so user services run without a login (loginctl, else sudo -n; ppm remove anfs/linger turns it off)"
}

post_install() {
  _linger_pkg
  anfs_service_linger
}

post_remove() {
  # a reinstall only re-links
  ! ${keep_tracker:-false} || return 0
  _linger_pkg
  anfs_service_linger_off
}
