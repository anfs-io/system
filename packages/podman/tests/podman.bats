#!/usr/bin/env bats
# anfs/podman's Linux hook: the user's D-Bus (anfs-fn05). dbus-user-session is installed while the
# user's systemd manager already runs, which then has no dbus.socket and no /run/user/<uid>/bus,
# and rootless podman falls back to cgroupfs: a build's RUN fails ("sd-bus call: Interactive
# authentication required"). The hook starts the socket, and checks podman's cgroup manager.
# systemctl and podman are stubs that log their argv; never the real ones.
# Run: bats packages/podman/tests/podman.bats </dev/null

load ../../core/tests/not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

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
  # enable makes the wants link (and its directories), disable takes the link away, as systemd does
  enable) w="$XDG_CONFIG_HOME/systemd/user/sockets.target.wants"; mkdir -p "$w"; ln -sf /usr/lib/systemd/user/podman.socket "$w/podman.socket" ;;
  disable) rm -f "$XDG_CONFIG_HOME/systemd/user/sockets.target.wants/podman.socket" ;;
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

# A hook as ppm runs it, with ppm's helpers (lib/ppm/core.sh) and its state in the temp dir
ppm_hook() {
  ANFS_PPM_STATE_HOME="$HOME/.local/state/anfs/tools/ppm" bash -c 'source "$2/../../distro/lib/anfs/paths.sh"
    source "$2/../../distro/lib/ppm/core.sh"
    user_message() { printf "msg: %b\n" "$*"; }; ppm_fail() { printf "FAIL: %s\n" "$*"; return 1; }
    source "$2/install.sh"; _podman_subids() { :; }; "$1"' _ "$1" "$BATS_TEST_DIRNAME/.."
}

@test "remove: podman.socket disabled and stopped; the wants directories the install made are gone (anfs-ii85)" {
  echo active > "$STUB/dbus"
  mkdir -p "$XDG_CONFIG_HOME/systemd"
  run ppm_hook install_linux
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "systemctl --user enable --now podman.socket" "$STUB/log"
  [ -L "$XDG_CONFIG_HOME/systemd/user/sockets.target.wants/podman.socket" ]
  run ppm_hook remove_linux
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx "systemctl --user disable --now podman.socket" "$STUB/log"
  [ ! -e "$XDG_CONFIG_HOME/systemd/user" ]
  [ -d "$XDG_CONFIG_HOME/systemd" ]   # there before
}

@test "remove: the unit dir and ~/.config/systemd anfs made before go once empty; never \$XDG_CONFIG_HOME (anfs-khyn's run 5)" {
  echo active > "$STUB/dbus"
  # anfs's socket units made the unit dir before podman's install, so ppm never recorded it
  mkdir -p "$XDG_CONFIG_HOME/systemd/user/sockets.target.wants"
  ppm_hook install_linux >/dev/null
  run ppm_hook remove_linux
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$XDG_CONFIG_HOME/systemd" ] || { find "$XDG_CONFIG_HOME/systemd"; return 1; }
  [ -d "$XDG_CONFIG_HOME" ]
}

@test "remove: a unit dir holding another unit stays, and so do its parents" {
  echo active > "$STUB/dbus"
  mkdir -p "$XDG_CONFIG_HOME/systemd/user"
  touch "$XDG_CONFIG_HOME/systemd/user/anfs-nats.service"
  ppm_hook install_linux >/dev/null
  ppm_hook remove_linux >/dev/null
  [ -f "$XDG_CONFIG_HOME/systemd/user/anfs-nats.service" ]
  [ ! -e "$XDG_CONFIG_HOME/systemd/user/sockets.target.wants" ]
}

@test "remove: a wants directory holding another unit stays" {
  echo active > "$STUB/dbus"
  ppm_hook install_linux >/dev/null
  touch "$XDG_CONFIG_HOME/systemd/user/sockets.target.wants/other.socket"
  ppm_hook remove_linux >/dev/null
  [ -e "$XDG_CONFIG_HOME/systemd/user/sockets.target.wants/other.socket" ]
}

@test "remove with no user manager: nothing asked of systemd, no failure" {
  touch "$STUB/no-manager"
  run ppm_hook remove_linux
  [ "$status" -eq 0 ]
  not grep -q "disable" "$STUB/log"
}

# --- after a boot: podman-restart.service waits for the host's network (report 970f7839) ---------

DROPIN=.config/systemd/user/podman-restart.service.d/50-anfs.conf

@test "Linux only: the drop-in has the user's podman-restart.service want and wait for podman-user-wait-network-online.service (report 970f7839)" {
  local pkg="$BATS_TEST_DIRNAME/.."
  [ "$(yq -r '.links[] | select(.path == "'"$DROPIN"'") | .platforms | join(",")' "$pkg/package.yml")" = linux ]
  [ "$(grep -v '^#' "$pkg/home/$DROPIN" | sed '/^$/d')" = "$(printf '%s\n' '[Unit]' \
    Wants=podman-user-wait-network-online.service After=podman-user-wait-network-online.service)" ]
}

# ppm's libraries from this clone, as dirs.bats sources them, in this test's shell; the package is
# a copy of this one in an organisation anfs whose source is in the temp dir. config: links only
# (the install's hooks read /etc/subuid); the remove runs remove_linux, with the stubs.
ppm_env() {
  local lib="$BATS_TEST_DIRNAME/../../../distro/lib/ppm" anfs="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export _ANFS_SOURCES_DIR="$XDG_DATA_HOME/anfs/sources"
  GITSRC_LIST="$T/machine.yml" GITSRC_DEFAULT_LIST="" GITSRC_REPOS_DIR="$_ANFS_SOURCES_DIR" GITSRC_LINK_LOCAL=false
  printf 'organizations:\n  anfs: {resolve: auto, sources: {kernel: {origin: "file:///x/kernel.git"}}}\n' > "$GITSRC_LIST"
  ANFS_PPM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/ppm"
  _PPM_INSTALLED_DIR="$ANFS_PPM_STATE_HOME/installed"
  export ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" ANFS_LOG=off
  mkdir -p "$_PPM_INSTALLED_DIR" "$_ANFS_SOURCES_DIR/anfs/kernel/packages"
  cp -R "$BATS_TEST_DIRNAME/.." "$_ANFS_SOURCES_DIR/anfs/kernel/packages/podman"
  CLI_TOOL=ppm
  local f
  for f in sources resolve cli log callbacks link manifest files; do source "$anfs/$f.sh"; done
  source "$lib/core.sh"
  source "$anfs/platform.sh"
  for f in platform packages file installer; do source "$lib/$f.sh"; done
  collect_repos() {
    anfs_sources packages
    REPO_NAMES=("${ANFS_SRC_NAMES[@]}")
    REPO_URLS=("${ANFS_SRC_DIRS[@]}")
  }
  is_repo_name() { _ppm_repos_loaded; anfs_is_source "$1"; }
  update_ppm_if_needed() { :; }
  update_brew_if_needed() { :; }
  brew_missing() { :; }
  cask_missing() { :; }
  system_pkg_missing() { :; }
  platform() { echo "$PLATFORM"; }
  os() { if [[ "$PLATFORM" == macos ]]; then echo macos; else echo linux; fi; }  # the hook run: remove_<os>
  force=false reinstall=false skip_deps=true yes=true dry_run=false
  CLI_OPT[yes]=true  # ppm remove -y
}

@test "ppm install on Linux links the drop-in into the package; ppm remove takes it and the directories it made away (report 970f7839)" {
  echo active > "$STUB/dbus"
  [ "$(command -v systemctl)" = "$T/bin/systemctl" ]
  ppm_env
  PLATFORM=debian config=true
  cmd_install anfs/podman >/dev/null
  [ -L "$HOME/$DROPIN" ]
  [[ "$(readlink "$HOME/$DROPIN")" == *"anfs/kernel/packages/podman/home/$DROPIN" ]] || { readlink "$HOME/$DROPIN"; return 1; }
  grep -q Wants=podman-user-wait-network-online.service "$HOME/$DROPIN"
  config=false
  cmd_remove anfs/podman >/dev/null
  grep -qx "systemctl --user disable --now podman.socket" "$STUB/log"
  [ ! -e "$HOME/$DROPIN" ] && [ ! -L "$HOME/$DROPIN" ]
  [ ! -e "$XDG_CONFIG_HOME/systemd" ] || { find "$XDG_CONFIG_HOME/systemd"; return 1; }
}

@test "ppm install on macOS: no drop-in, no systemd directory (report 970f7839)" {
  ppm_env
  PLATFORM=macos config=true
  cmd_install anfs/podman >/dev/null
  [ ! -e "$HOME/$DROPIN" ] && [ ! -L "$HOME/$DROPIN" ]
  [ ! -e "$XDG_CONFIG_HOME/systemd" ]
}

@test "remove: the drop-in's directory goes when linking made it, and the unit dir anfs made before with it (report 970f7839)" {
  echo active > "$STUB/dbus"
  # anfs's socket units made the unit dir; linking the drop-in made podman-restart.service.d (ppm's
  # record), and the remove unlinked the drop-in before remove_linux
  mkdir -p "$XDG_CONFIG_HOME/systemd/user/podman-restart.service.d" "$HOME/.local/state/anfs/tools/ppm"
  echo .config/systemd/user/podman-restart.service.d > "$HOME/.local/state/anfs/tools/ppm/dirs"
  ppm_hook install_linux >/dev/null
  run ppm_hook remove_linux
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$XDG_CONFIG_HOME/systemd" ] || { find "$XDG_CONFIG_HOME/systemd"; return 1; }
  not grep -q podman-restart "$HOME/.local/state/anfs/tools/ppm/dirs"
}

@test "remove: a drop-in directory the person had stays, with what is in it" {
  echo active > "$STUB/dbus"
  mkdir -p "$XDG_CONFIG_HOME/systemd/user/podman-restart.service.d"
  touch "$XDG_CONFIG_HOME/systemd/user/podman-restart.service.d/10-mine.conf"
  ppm_hook install_linux >/dev/null
  ppm_hook remove_linux >/dev/null
  [ -f "$XDG_CONFIG_HOME/systemd/user/podman-restart.service.d/10-mine.conf" ]
}
