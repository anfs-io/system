# anfs/agm — its hooks: the anfs layer's part of core's `anfs upgrade` (anfs-c1d9b)
#
# Core's upgrade names nothing above it: it invokes its callbacks (lib/anfs/callbacks.sh, tool
# anfs), upgrade.started before its steps and the outcome's after them. post_install registers
# `agm __upgrade` for those (lib/agm/upgrade.sh: dispatch paused and the running work waited for
# before; anfsd restarted when it changed, and dispatch resumed when the before hook paused it,
# after). post_remove takes the registration away.

_AGM_UPGRADE_CALLBACKS=(upgrade.started upgrade.completed upgrade.failed upgrade.rolled-back)

post_install() {
  local c
  local -a on=()
  for c in "${_AGM_UPGRADE_CALLBACKS[@]}"; do on+=(--on "$c"); done
  anfs_callback_register anfs "$PPM_CURRENT_PACKAGE" "agm __upgrade" "${on[@]}"
}

post_remove() {
  anfs_callback_unregister anfs "$PPM_CURRENT_PACKAGE"
}
