# anfs/ui — the dashboard as a user service (anfs-0ha10; lib/anfs/service.sh)
#
# post_install has anfs-ui (this package's home/.local/bin/anfs-ui, the one place the service is
# defined) install the app's bundle on Homebrew's Ruby, write the unit (io.anfs.ui or
# anfs-ui.service, running `anfs-ui __serve`) and load it. post_remove (ppm remove, ppm's implode,
# so anfs implode) unloads and deletes the unit and takes the bundle and the state away; a
# reinstall writes it again. install_check says, for ppm install -n, what post_install puts on the
# machine. The settings (~/.config/anfs/tools/anfs-ui/anfs-ui.local.env) are the person's and stay.

_ui_tool() {
  local bin
  bin="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/home/.local/bin/anfs-ui"
  ANFS_LIB="${_ANFS_LIB_DIR:-${ANFS_LIB:-}}" "$bin" "$@"
}

# For `ppm install -n` (read-only): what post_install would put on the machine
install_check() { _ui_tool __check; }

post_install() {
  _ui_tool __install || { ppm_fail "anfs/ui: the dashboard could not be installed (anfs ui logs)"; return; }
  user_notice "the dashboard is on: http://${ANFS_UI_BIND:-127.0.0.1}:${ANFS_UI_PORT:-9292} (anfs ui status)"
}

post_remove() {
  # a reinstall only re-links: post_install writes it again
  ! ${keep_tracker:-false} || return 0
  _ui_tool __uninstall
  user_notice "the dashboard is off: its service, its gems and its state are taken away"
}
