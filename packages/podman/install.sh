# podman

install_linux() {
  _podman_subids

  # Podman API socket for docker-compatible clients (dockge, dev containers, testcontainers)
  if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
    _podman_user_bus || return
    # the wants directory enabling makes is ppm's (ppm_dirs_made), so remove takes it away when
    # empty; one that was there before is never touched (anfs-ii85)
    local made=""
    ! declare -F ppm_dirs_missing >/dev/null || made=$(ppm_dirs_missing "$(_podman_wants_rel)")
    systemctl --user enable --now podman.socket
    # shellcheck disable=SC2086
    ! declare -F ppm_dirs_made >/dev/null || ppm_dirs_made $made
  else
    user_message "No systemd user session, so the podman API socket was not enabled.\nRun 'podman system service --time=0 &' when a docker-compatible client needs it."
  fi
}

# What install_linux enabled: the API socket, disabled and stopped; the wants directory the install
# made, and podman-restart.service.d when linking made it (its drop-in is unlinked before this
# runs), when nothing else is in them (anfs-ii85); then the unit dir and ~/.config/systemd when
# empty, whoever made them (anfs's socket units did, before this install: anfs-khyn's run 5).
# Without a user manager, only the drop-in's directory (nothing was enabled).
remove_linux() {
  ! declare -F ppm_prune_dirs >/dev/null || ppm_prune_dirs "$(_podman_unit_rel podman-restart.service.d)"
  command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1 || return 0
  systemctl --user disable --now podman.socket >/dev/null 2>&1 || true
  ! declare -F ppm_prune_dirs >/dev/null || ppm_prune_dirs "$(_podman_wants_rel)"
  ! declare -F anfs_unit_dir_prune >/dev/null ||
    anfs_unit_dir_prune "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
}

# A directory of the user's unit dir, relative to $HOME (where ppm records the directories it made)
_podman_unit_rel() {
  local d="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$1"
  echo "${d#"$HOME"/}"
}

# The user's sockets.target.wants, relative to $HOME
_podman_wants_rel() { _podman_unit_rel sockets.target.wants; }

# The user's D-Bus (anfs-fn05). apt installs dbus-user-session (this package's) while the user's
# systemd manager is already running, which then never gets dbus.socket: no /run/user/<uid>/bus,
# and rootless podman falls back from the systemd cgroup manager to cgroupfs, whose builds fail
# ("sd-bus call: Interactive authentication required") until every session of the user ends (a
# reboot, with lingering). So: the manager re-reads its units and starts the socket, and podman
# must then say systemd. A pod made meanwhile on cgroupfs is pcm's to remake (pcm up).
_podman_user_bus() {
  systemctl --user is-active --quiet dbus.socket 2>/dev/null && return 0
  systemctl --user daemon-reload 2>/dev/null || true
  if systemctl --user start dbus.socket 2>/dev/null; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus"
    podman system migrate >/dev/null 2>&1 || true
    if [[ "$(podman info --format '{{.Host.CgroupManager}}' 2>/dev/null)" == systemd ]]; then
      user_message "Started the user's D-Bus (dbus.socket): dbus-user-session was installed under a running session, and rootless podman needs it"
      return 0
    fi
  fi
  ppm_fail "rootless podman has no user D-Bus (dbus-user-session was installed under a running session): run systemctl --user start dbus.socket, or log out of every session (a reboot), then ppm install anfs/podman"
}

# Rootless podman maps container IDs onto a subordinate range from /etc/subuid and /etc/subgid.
# useradd allocates one only if those files already exist, so an account created before uidmap
# was installed (Debian ships them in uidmap) has none, and podman fails with "newuidmap" or
# "no subuid ranges found". Give the user the next free 65536 IDs, then have podman re-read them.
_podman_subids() {
  local user f start next have_uid=false have_gid=false
  user=$(id -un)
  grep -q "^$user:" /etc/subuid 2>/dev/null && have_uid=true
  grep -q "^$user:" /etc/subgid 2>/dev/null && have_gid=true
  $have_uid && $have_gid && return 0

  # First ID past every range already handed out in either file, 100000 at the least
  start=100000
  for f in /etc/subuid /etc/subgid; do
    [[ -r "$f" ]] || continue
    next=$(awk -F: '$2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ { e = $2 + $3; if (e > m) m = e } END { print m + 0 }' "$f")
    (( next > start )) && start=$next
  done

  local range="$start-$((start + 65535))" args=()
  $have_uid || args+=(--add-subuids "$range")
  $have_gid || args+=(--add-subgids "$range")
  _system_sudo "subordinate IDs for $user" \
    "Rootless podman needs subordinate IDs for $user; run: sudo usermod ${args[*]} $user && podman system migrate" ||
    return 0
  sudo -n usermod "${args[@]}" "$user" || { ppm_fail "usermod ${args[*]} $user failed"; return 0; }
  podman system migrate >/dev/null 2>&1 || true
  user_message "Gave $user subordinate IDs $range for rootless podman"
}

install_macos() {
  # Only the binaries here: the podman machine VM is created and started by pcm the first time a
  # service needs it (pcm_podman_ready), so an install never pays for a VM nobody uses.
  # Clients running in containers get the VM-side API socket from:
  #   podman info --format '{{.Host.RemoteSocket.Path}}'
  :
}
