# anfs/updates — the timer that keeps the host up to date (anfs-c1d9b, anfs-x3638; lib/anfs/upgrade.sh, service.sh)
#
# post_install writes the timer (_ANFS_UPGRADE_TIMER, upgrade.sh's: io.anfs.updates, or
# anfs-updates.service and .timer) to run `anfs __upgrade_tick` every _ANFS_UPGRADE_TICK seconds,
# and loads it. post_remove (ppm remove, ppm's implode, so anfs implode) unloads and deletes it, and
# drops an upgrade scheduled for the window (nothing would run it); a reinstall writes it again.
# install_check says, for ppm install -n, what post_install would put on the host. The host's
# update settings (machine.yml's updates:) are the person's and stay.

_updates_pkg() {
  local f
  for f in paths service upgrade; do
    # shellcheck source=/dev/null
    source "$_ANFS_LIB_DIR/$f.sh"
  done
  _ANFS_UPGRADE_TIMER[log]="$ANFS_STATE_HOME/upgrade/timer.log"
}

# The anfs the timer runs, into REPLY: the one on PATH (Homebrew's link, or ~/.local/bin's), else
# this install's own
_updates_anfs() {
  REPLY=$(type -P anfs 2>/dev/null) || REPLY=""
  [[ -n "$REPLY" ]] || REPLY="$_ANFS_DISTRO_BIN/anfs"
}

# For `ppm install -n` (read-only): what post_install would put on the host
install_check() {
  _updates_pkg
  anfs_timer_file _ANFS_UPGRADE_TIMER
  local how="launchd agent"
  [[ "$(anfs_service_os)" == macos ]] || how="systemd user timer"
  echo "a $how every $((_ANFS_UPGRADE_TICK / 60))m ($(anfs_display "$REPLY")): anfs __upgrade_tick looks for upgrades per the host's update settings (anfs updates show); it installs only what was scheduled (ppm remove anfs/updates takes it away)"
}

post_install() {
  _updates_pkg
  _updates_anfs
  mkdir -p -- "$ANFS_STATE_HOME/upgrade"
  anfs_timer_write _ANFS_UPGRADE_TIMER "$REPLY" __upgrade_tick || { ppm_fail "anfs/updates: the timer could not be written"; return; }
  anfs_timer_load _ANFS_UPGRADE_TIMER || { ppm_fail "anfs/updates: the timer could not be loaded"; return; }
  anfs_timer_file _ANFS_UPGRADE_TIMER
  user_notice "the updates timer is on ($(anfs_display "$REPLY")): it looks for upgrades per the host's update settings (anfs updates show) and installs nothing at once"
}

post_remove() {
  # a reinstall only re-links: post_install writes the timer again
  ! ${keep_tracker:-false} || return 0
  _updates_pkg
  anfs_timer_file _ANFS_UPGRADE_TIMER
  local f="$REPLY"
  [[ -f "$f" ]] || return 0
  anfs_timer_remove _ANFS_UPGRADE_TIMER
  if [[ -f "$ANFS_STATE_HOME/upgrade/scheduled" ]]; then
    rm -f -- "$ANFS_STATE_HOME/upgrade/scheduled"
    user_notice "the updates timer is off ($(anfs_display "$f") removed), and the upgrade scheduled for the window with it"
  else
    user_notice "the updates timer is off ($(anfs_display "$f") removed)"
  fi
}
