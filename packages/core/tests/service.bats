#!/usr/bin/env bats
# lib/anfs/service.sh's linger (anfs-bfq9): on Linux, loading a unit turns systemd's linger on for
# the user when it is off, so the bus runs without a login: loginctl (polkit's set-self-linger),
# then sudo -n, else the one-line command printed; never a failure, never a prompt; ANFS_LINGER=false
# leaves it alone; macOS untouched. What was tried is recorded in ~/.local/state/anfs/linger for
# anfs bus status. A temp HOME with its XDG homes inside; loginctl, sudo and systemctl are stubs
# (never this machine's linger, sudo or user manager).
# Run: bats packages/core/tests/service.bats </dev/null

load not

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_LINGER
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_SERVICE_OS=linux STUB="$T/stub"
  mkdir -p "$HOME/.config/anfs" "$STUB" "$T/bin" "$T/run"
  # loginctl: show-user answers $STUB/linger (no); enable-linger works when $STUB/polkit is allow
  cat > "$T/bin/loginctl" <<'STUB'
#!/bin/sh
echo "loginctl $*" >> "$STUB/svc.log"
case "$*" in
  *show-user*) cat "$STUB/linger" 2>/dev/null || echo no ;;
  *enable-linger*)
    if [ "$(cat "$STUB/polkit" 2>/dev/null)" = allow ]; then echo yes > "$STUB/linger"
    else echo "Could not enable linger: Access denied" >&2; exit 1; fi ;;
esac
STUB
  # sudo: -n works when $STUB/sudo is ok (as root, enable-linger is allowed)
  cat > "$T/bin/sudo" <<'STUB'
#!/bin/sh
echo "sudo $*" >> "$STUB/svc.log"
if [ "$(cat "$STUB/sudo" 2>/dev/null)" = ok ]; then echo yes > "$STUB/linger"; exit 0; fi
echo "sudo: a password is required" >&2; exit 1
STUB
  # systemctl: daemon-reload fails while $STUB/nomanager is there and linger is off (su -l)
  cat > "$T/bin/systemctl" <<'STUB'
#!/bin/sh
echo "systemctl $*" >> "$STUB/svc.log"
if [ -f "$STUB/nomanager" ] && [ "$(cat "$STUB/linger" 2>/dev/null)" != yes ]; then exit 1; fi
# and its first daemon-reload while $STUB/slow is there (a manager linger only just started)
if [ -f "$STUB/slow" ] && [ "$1" = --user ] && [ "$2" = daemon-reload ] && [ ! -s "$STUB/slow" ]; then echo tried > "$STUB/slow"; exit 1; fi
exit 0
STUB
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  STATE="$HOME/.local/state/anfs/linger"
}

# anfs_service_load of a unit, as a hook calls it (user_message is ppm's, given)
load_unit() {
  bash -c 'source "$1/paths.sh"; source "$1/service.sh"
           user_message() { printf "msg: %s\n" "$*"; }
           declare -A S=([unit]=anfs-test.service [desc]="a test" [by]=core/test)
           anfs_service_write S /bin/true
           anfs_service_load S' _ "$REPO/distro/lib/anfs"
}

@test "linger already on: nothing tried, nothing said, nothing recorded" {
  echo yes > "$STUB/linger"
  run load_unit </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  not grep -q 'enable-linger' "$STUB/svc.log"
  [ ! -e "$STATE" ]
}

@test "polkit allows: loginctl --no-ask-password enable-linger turns it on; no sudo" {
  echo allow > "$STUB/polkit"
  run load_unit </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/linger")" = yes ]
  grep -qx "loginctl --no-ask-password enable-linger $(id -un)" "$STUB/svc.log"
  not grep -q '^sudo' "$STUB/svc.log"
  [[ "$output" == *"msg: linger enabled: the bus runs without a login ($(id -un), loginctl)"* ]] || { echo "$output"; false; }
  [ "$(cut -f1,3 "$STATE")" = "enabled	loginctl" ]
}

@test "polkit refuses, sudo -n works: on through sudo -n" {
  echo ok > "$STUB/sudo"
  run load_unit </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/linger")" = yes ]
  grep -qx "sudo -n loginctl --no-ask-password enable-linger $(id -un)" "$STUB/svc.log"
  [[ "$output" == *"msg: linger enabled: the bus runs without a login ($(id -un), sudo -n)"* ]] || { echo "$output"; false; }
  [ "$(cut -f1,3 "$STATE")" = "enabled	sudo -n" ]
}

@test "both refuse: the one-line command printed, the install not failed, what refused recorded" {
  run load_unit </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB/linger" 2>/dev/null || echo no)" = no ]
  [[ "$output" == *"msg: linger is off, so the bus stops when you log out: sudo loginctl enable-linger $(id -un) (tried: loginctl: Could not enable linger: Access denied; sudo -n: sudo: a password is required)"* ]] || { echo "$output"; false; }
  [ "$(cut -f1,3 "$STATE")" = "refused	loginctl: Could not enable linger: Access denied; sudo -n: sudo: a password is required" ]
  # the next hook of the same install does not try (and say) it again
  : > "$STUB/svc.log"
  run load_unit </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  not grep -q 'enable-linger' "$STUB/svc.log"
}

@test "ANFS_LINGER=false in anfs.env: nothing tried; recorded as the person's choice" {
  echo allow > "$STUB/polkit"
  echo ANFS_LINGER=false > "$HOME/.config/anfs/anfs.local.env"
  run load_unit </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  not grep -q 'enable-linger' "$STUB/svc.log"
  [ "$(cut -f1 "$STATE")" = "optout" ]
}

@test "no user manager (su -l): linger turned on, the manager comes up, the load goes on (anfs-2y2l)" {
  touch "$STUB/nomanager"
  echo ok > "$STUB/sudo"
  run load_unit </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" != *"no systemd user manager"* ]]
  grep -qx 'systemctl --user enable anfs-test.service' "$STUB/svc.log"
  grep -qx 'systemctl --user restart anfs-test.service' "$STUB/svc.log"
}

@test "no user manager yet, linger on already (anfs/linger's install, just before): the load waits for it (anfs-fdl9a)" {
  echo yes > "$STUB/linger"
  touch "$STUB/slow"
  unset XDG_RUNTIME_DIR
  run load_unit </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(grep -c 'daemon-reload' "$STUB/svc.log")" -eq 2 ]
  not grep -q 'enable-linger' "$STUB/svc.log"
  grep -qx 'systemctl --user restart anfs-test.service' "$STUB/svc.log"
}

@test "no user manager and linger refused: the install fails as before, saying how" {
  touch "$STUB/nomanager"
  run load_unit </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not enable anfs-test.service: no systemd user manager"* ]]
  [[ "$output" == *"sudo loginctl enable-linger $(id -un)"* ]]
}

@test "macOS: linger never asked" {
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/launchctl"   # a stub: this HOME is not the user's own (anfs_unit_home_ok)
  chmod +x "$T/bin/launchctl"
  ANFS_SERVICE_OS=macos run bash -c 'source "$1/paths.sh"; source "$1/service.sh"
    _anfs_svc_launchctl() { :; }
    declare -A S=([label]=io.anfs.test [desc]="a test" [by]=core/test [log]=/dev/null)
    anfs_service_write S /bin/true; anfs_service_load S' _ "$REPO/distro/lib/anfs" </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$STUB/svc.log" ] || not grep -q loginctl "$STUB/svc.log"
  [ ! -e "$STATE" ]
}

@test "Linux remove: the unit gone, the empty .wants dir enable made gone, then the unit dir" {
  echo yes > "$STUB/linger"
  run bash -c 'source "$1/paths.sh"; source "$1/service.sh"
    declare -A S=([unit]=anfs-test.service [desc]="a test" [by]=core/test)
    anfs_service_write S /bin/true; anfs_service_load S
    mkdir -p "$ANFS_SVC_UNIT_DIR/default.target.wants"   # what systemctl enable makes (stubbed here)
    anfs_service_remove S' _ "$REPO/distro/lib/anfs" </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$HOME/.config/systemd" ] || { find "$HOME/.config/systemd"; return 1; }
}

@test "unit dir prune: empty dirs go up to \$XDG_CONFIG_HOME, never it nor above; a dir outside it alone" {
  run bash -c 'source "$1/paths.sh"
    export XDG_CONFIG_HOME="$HOME/cfg"
    mkdir -p "$XDG_CONFIG_HOME/systemd/user/default.target.wants"
    anfs_unit_dir_prune "$XDG_CONFIG_HOME/systemd/user"
    [ ! -e "$XDG_CONFIG_HOME/systemd" ] && [ -d "$XDG_CONFIG_HOME" ] || exit 1
    # a unit dir not under $XDG_CONFIG_HOME: only its own empty dirs, nothing above it
    mkdir -p "$HOME/elsewhere/units/sockets.target.wants"
    anfs_unit_dir_prune "$HOME/elsewhere/units"
    [ ! -e "$HOME/elsewhere/units" ] && [ -d "$HOME/elsewhere" ] || exit 2
    # $XDG_CONFIG_HOME itself as the unit dir: never removed
    rmdir "$XDG_CONFIG_HOME"; mkdir -p "$XDG_CONFIG_HOME"
    anfs_unit_dir_prune "$XDG_CONFIG_HOME"; [ -d "$XDG_CONFIG_HOME" ] || exit 3' _ "$REPO/distro/lib/anfs" </dev/null
  [ "$status" -eq 0 ] || { echo "status $status: $output"; find "$HOME"; return 1; }
}
