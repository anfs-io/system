# anfs/agm — its hooks: the anfs layer's part of core's `anfs upgrade` (anfs-c1d9b)
#
# Core's upgrade names nothing above it: it invokes its callbacks (lib/anfs/callbacks.sh, tool
# anfs), upgrade.started before its steps and the outcome's after them. post_install registers
# `agm __upgrade` for those (lib/anfs/tools/agm/upgrade.sh: dispatch paused and the running work waited for
# before; anfsd restarted when it changed, and dispatch resumed when the before hook paused it,
# after). It registers `agm __routes` with wsm too (space.installed, space.removed: agm's
# projection of the spaces' routes published again, anfs-1e99h Q5). It writes and loads agm's own
# user service, the session watch (io.anfs.agm-watch or anfs-agm-watch.service, running `agm
# __watch`: anfs-1e99h Q8; lib/anfs/service.sh). post_remove takes them away; install_check says,
# for ppm install -n, what post_install puts on the machine.

_AGM_UPGRADE_CALLBACKS=(upgrade.started upgrade.completed upgrade.failed upgrade.rolled-back)

install_check() { agm __watch_check; }

post_install() {
  local c
  local -a on=()
  for c in "${_AGM_UPGRADE_CALLBACKS[@]}"; do on+=(--on "$c"); done
  anfs_callback_register anfs "$_PPM_CURRENT_PACKAGE" "agm __upgrade" "${on[@]}"
  # agm's projection of the spaces' coordinators and routes (anfs-1e99h Q5): published again
  # when wsm installs or removes a space, and now (quietly: nothing without the bus)
  anfs_callback_register wsm "$_PPM_CURRENT_PACKAGE" "agm __routes" --on space.installed --on space.removed
  agm __routes
  agm __watch_install || ppm_fail "anfs/agm: its session watch service could not be loaded"
}

post_remove() {
  # a reinstall only re-links: post_install writes it again
  ${keep_tracker:-false} || agm __watch_uninstall
  anfs_callback_unregister anfs "$_PPM_CURRENT_PACKAGE"
  anfs_callback_unregister wsm "$_PPM_CURRENT_PACKAGE"
}
