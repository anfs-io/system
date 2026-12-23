#!/usr/bin/env bats
# anfs/linger's hooks (install.sh, anfs-fdl9a): post_install turns systemd's linger on when it is
# off and records it; post_remove (ppm remove, ppm's implode) turns it off only when anfs turned it
# on; on before anfs stays on; ANFS_LINGER=false leaves it alone; a reinstall changes nothing;
# install_check says it for -n; macOS does nothing. A temp HOME with its XDG homes inside;
# loginctl, sudo and systemctl are stubs (never this machine's linger, sudo or user manager).
#   bats packages/linger/tests/linger.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

load ../../core/tests/not

bats_require_minimum_version 1.5.0

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_LINGER
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_SERVICE_OS=linux STUB="$T/stub" ANFS_LIB_DIR="$KERNEL/distro/lib/anfs"
  mkdir -p "$HOME/.config/anfs" "$STUB" "$T/bin" "$T/run"
  # loginctl: show-user answers $STUB/linger (no); enable- and disable-linger work when
  # $STUB/polkit is allow
  cat > "$T/bin/loginctl" <<'STUB'
#!/bin/sh
echo "loginctl $*" >> "$STUB/svc.log"
case "$*" in
  *show-user*) cat "$STUB/linger" 2>/dev/null || echo no ;;
  *able-linger*)
    if [ "$(cat "$STUB/polkit" 2>/dev/null)" = allow ]; then
      case "$*" in *enable-linger*) echo yes ;; *) echo no ;; esac > "$STUB/linger"
    else echo "Could not change linger: Access denied" >&2; exit 1; fi ;;
esac
STUB
  # sudo: -n works when $STUB/sudo is ok (as root, either is allowed)
  cat > "$T/bin/sudo" <<'STUB'
#!/bin/sh
echo "sudo $*" >> "$STUB/svc.log"
if [ "$(cat "$STUB/sudo" 2>/dev/null)" = ok ]; then
  case "$*" in *enable-linger*) echo yes ;; *) echo no ;; esac > "$STUB/linger"; exit 0
fi
echo "sudo: a password is required" >&2; exit 1
STUB
  printf '#!/bin/sh\necho "systemctl $*" >> "$STUB/svc.log"\n' > "$T/bin/systemctl"
  printf '#!/bin/sh\necho "launchctl $*" >> "$STUB/svc.log"\n' > "$T/bin/launchctl"
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH"
  STATE="$HOME/.local/state/anfs/linger"
  ME=$(id -un)
}

# A hook of install.sh as ppm runs it: a subshell with it sourced, ppm's user_notice given; the
# rest of the line is set first (keep_tracker=true: a reinstall; ignore_by=true: ppm's implode)
hook() {
  local h="$1"; shift
  bash -c 'for v in "${@:3}"; do declare "$v"; done
           user_notice() { printf "notice: %s\n" "$*"; }
           source "$1/install.sh"; "$2"' _ "$PKG" "$h" "$@"
}

linger() { cat "$STUB/linger" 2>/dev/null || echo no; }
called() { [ -f "$STUB/svc.log" ] && grep -q -- "$1" "$STUB/svc.log"; }

@test "off before: -n says it, install turns it on (recorded), remove turns it off (the record gone)" {
  echo allow > "$STUB/polkit"
  run hook install_check </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "systemd's linger on for $ME, so user services run without a login (loginctl, else sudo -n; ppm remove anfs/linger turns it off)" ]
  not called enable-linger
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [ "$(linger)" = yes ]
  [[ "$output" == *"notice: linger enabled: the bus runs without a login ($ME, loginctl)"* ]] || { echo "$output"; false; }
  [ "$(cut -f1,3 "$STATE")" = "enabled	loginctl" ]
  # on now: -n has nothing to say
  run hook install_check </dev/null
  [ "$output" = "" ]
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$(linger)" = no ]
  grep -qx "loginctl --no-ask-password disable-linger $ME" "$STUB/svc.log"
  not called '^sudo'
  [[ "$output" == *"notice: linger disabled: anfs had turned it on ($ME, loginctl)"* ]] || { echo "$output"; false; }
  [ ! -e "$STATE" ]
}

@test "install then remove through sudo -n (polkit refuses both)" {
  echo ok > "$STUB/sudo"
  run hook post_install </dev/null
  [ "$(linger)" = yes ]
  [ "$(cut -f1,3 "$STATE")" = "enabled	sudo -n" ]
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$(linger)" = no ]
  grep -qx "sudo -n loginctl --no-ask-password disable-linger $ME" "$STUB/svc.log"
  [[ "$output" == *"linger disabled: anfs had turned it on ($ME, sudo -n)"* ]] || { echo "$output"; false; }
  [ ! -e "$STATE" ]
}

@test "on before anfs: install changes and records nothing, remove leaves it on" {
  echo yes > "$STUB/linger"
  echo allow > "$STUB/polkit"
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  [ ! -e "$STATE" ]
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  [ "$(linger)" = yes ]
  not called 'able-linger'
}

@test "refused: install prints the one line and does not fail; remove has nothing to undo" {
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [ "$(linger)" = no ]
  [[ "$output" == *"notice: linger is off, so the bus stops when you log out: sudo loginctl enable-linger $ME"* ]] || { echo "$output"; false; }
  [ "$(cut -f1 "$STATE")" = refused ]
  : > "$STUB/svc.log"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  not called 'able-linger'
}

@test "remove refused: the one line to turn it off, the record kept for the next remove or implode" {
  echo allow > "$STUB/polkit"
  hook post_install </dev/null >/dev/null
  rm "$STUB/polkit"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$(linger)" = yes ]
  [[ "$output" == *"notice: linger is still on (anfs turned it on): sudo loginctl disable-linger $ME (tried: loginctl: Could not change linger: Access denied; sudo -n: sudo: a password is required)"* ]] || { echo "$output"; false; }
  [ "$(cut -f1 "$STATE")" = enabled ]
}

@test "turned off by the person meanwhile: remove tries nothing and drops the record" {
  echo allow > "$STUB/polkit"
  hook post_install </dev/null >/dev/null
  echo no > "$STUB/linger"
  : > "$STUB/svc.log"
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  not called 'able-linger'
  [ ! -e "$STATE" ]
}

@test "opted out (ANFS_LINGER=false): -n, install and remove leave it alone" {
  echo allow > "$STUB/polkit"
  echo ANFS_LINGER=false > "$HOME/.config/anfs/anfs.local.env"
  run hook install_check </dev/null
  [ "$output" = "" ]
  run hook post_install </dev/null
  [ "$status" -eq 0 ]
  [ "$(cut -f1 "$STATE")" = optout ]
  run hook post_remove </dev/null
  [ "$status" -eq 0 ]
  not called 'able-linger'
  # turned on by anfs before the opt-out: still left alone
  rm "$HOME/.config/anfs/anfs.local.env" "$STATE"
  hook post_install </dev/null >/dev/null
  [ "$(linger)" = yes ]
  echo ANFS_LINGER=false > "$HOME/.config/anfs/anfs.local.env"
  run hook post_remove </dev/null
  [ "$(linger)" = yes ]
  [ "$(cut -f1 "$STATE")" = enabled ]
}

@test "a reinstall (ppm install -r) leaves it on; ppm's implode turns it off" {
  echo allow > "$STUB/polkit"
  hook post_install </dev/null >/dev/null
  run hook post_remove keep_tracker=true </dev/null
  [ "$(linger)" = yes ]
  [ "$(cut -f1 "$STATE")" = enabled ]
  run hook post_remove ignore_by=true </dev/null
  [ "$status" -eq 0 ]
  [ "$(linger)" = no ]
  [ ! -e "$STATE" ]
}

@test "macOS: -n, install and remove do nothing (no loginctl, no record)" {
  echo allow > "$STUB/polkit"
  for h in install_check post_install post_remove; do
    ANFS_SERVICE_OS=macos run hook "$h" </dev/null
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
  done
  [ ! -e "$STUB/svc.log" ]
  [ ! -e "$STATE" ]
}

@test "the bus's packages depend on it: anfs/nats and anfs/anfsd" {
  for p in nats anfsd; do
    yq -e '.depends[] | select(. == "linger")' "$KERNEL/packages/$p/package.yml" >/dev/null || { echo "$p"; false; }
  done
}
