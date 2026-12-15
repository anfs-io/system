#!/usr/bin/env bats
# core/podman's Linux hook: the user's D-Bus (anfs-fn05). dbus-user-session is installed while the
# user's systemd manager already runs, which then has no dbus.socket and no /run/user/<uid>/bus,
# and rootless podman falls back to cgroupfs: a build's RUN fails ("sd-bus call: Interactive
# authentication required"). The hook starts the socket, and checks podman's cgroup manager.
# systemctl and podman are stubs that log their argv; never the real ones.
# Run: bats packages/podman/tests/podman.bats </dev/null

load ../../anfs/tests/not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL "${!CLAUDE@}"  # nor a run's (anfsd) or Claude Code's

setup() {
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" STUB="$T/stub"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$HOME" "$STUB" "$T/bin"
  # systemctl --user: show-environment answers unless $STUB/no-manager; is-active dbus.socket is
  # $STUB/dbus (active or inactive); start dbus.socket makes it active unless $STUB/no-start
  cat > "$T/bin/systemctl" <<'SH'
#!/usr/bin/env bash
echo "systemctl $*" >> "$STUB/log"
[[ "$1" == --user ]] && shift
case "$1" in
  show-environment) [[ ! -e "$STUB/no-manager" ]] ;;
  is-active) [[ "$(cat "$STUB/dbus" 2>/dev/null || echo inactive)" == active ]] && echo active || { echo inactive; exit 3; } ;;
  start) [[ "$2" != dbus.socket || -e "$STUB/no-start" ]] || echo active > "$STUB/dbus"; [[ ! -e "$STUB/no-start" ]] ;;
  *) exit 0 ;;
esac
SH
  # podman info's cgroup manager: systemd once the bus is up, else cgroupfs
  cat > "$T/bin/podman" <<'SH'
#!/usr/bin/env bash
echo "podman $*" >> "$STUB/log"
if [[ "$1" == info ]]; then
  [[ "$(cat "$STUB/dbus" 2>/dev/null)" == active ]] && echo systemd || echo cgroupfs
fi
exit 0
SH
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  : > "$STUB/log"
}

# install_linux as ppm runs it, with the subordinate IDs left out (they need /etc and sudo)
hook() {
  bash -c 'user_message() { printf "msg: %b\n" "$*"; }; ppm_fail() { printf "FAIL: %s\n" "$*"; return 1; }
           source "$1/install.sh"; _podman_subids() { :; }; install_linux' _ "$BATS_TEST_DIRNAME/.."
}

@test "the user manager runs without dbus.socket (dbus-user-session just installed): it is started, and said" {
  run hook
  [ "$status" -eq 0 ]
  grep -qx "systemctl --user daemon-reload" "$STUB/log"
  grep -qx "systemctl --user start dbus.socket" "$STUB/log"
  [[ "$output" == *"msg: Started the user's D-Bus (dbus.socket)"* ]]
  [[ "$output" != *FAIL* ]]
}

@test "dbus.socket already active: left alone, nothing said" {
  echo active > "$STUB/dbus"
  run hook
  [ "$status" -eq 0 ]
  not grep -q "start dbus.socket" "$STUB/log"
  [[ "$output" != *"D-Bus"* ]]
}

@test "the socket will not start, or podman still says cgroupfs: the install fails, saying what to do" {
  touch "$STUB/no-start"
  run hook
  [[ "$output" == *"FAIL: rootless podman has no user D-Bus"*"systemctl --user start dbus.socket"* ]]
}

@test "no user manager at all (su -l with no lingering): a message, no failure; podman runs on cgroupfs" {
  touch "$STUB/no-manager"
  run hook
  [ "$status" -eq 0 ]
  [[ "$output" == *"No systemd user session"* ]]
  [[ "$output" != *FAIL* ]]
  not grep -q "start dbus.socket" "$STUB/log"
}

@test "Linux only: the drop-in gives host.containers.internal an address pasta maps to the host's loopback (anfs-zwoc)" {
  local pkg="$BATS_TEST_DIRNAME/.." conf=.config/containers/containers.conf.d/50-anfs.conf
  [ "$(yq -r '.links[] | select(.path == "'"$conf"'") | .platforms | join(",")' "$pkg/package.yml")" = linux ]
  grep -qx 'host_containers_internal_ip = "169.254.1.3"' "$pkg/home/$conf"
  grep -qx 'pasta_options = \["--map-host-loopback", "169.254.1.3"\]' "$pkg/home/$conf"
  # not podman's own --map-guest-addr 169.254.1.2, which maps to the host's address
  not grep -q '169.254.1.2"' "$pkg/home/$conf"
}
