#!/usr/bin/env bats
# install.sh: an installer kind (installer: <kind>) installs a root image from its ISO with no
# answer file (anfs-3oay): where a kind is found, its verbs and what it is told, the build key,
# validate, a build with no login of pmm's (no ssh, no steps, no finalize), its test on the host,
# and the serial console's socket. qemu, ssh and socat are stubs (helper.bash)
load helper

setup() {
  setup_images
  mkdir -p "$ANFS_ISO_HOME"
  echo iso > "$ANFS_ISO_HOME/b.iso"
  sleep 1; echo "$SHA" > "$ANFS_ISO_HOME/b.iso.sha256"
  PMM_HOST_ARCH=amd64
  wait_ssh() { echo "wait_ssh $*" >> "$PMM_CALLS"; return 0; }
  # A fixture kind, fix, in the person's own directory. $FIX holds what a test tells it (missing:
  # what check prints; extra: more paths for fingerprint; rc: run's exit) and what it saw
  export FIX="$T/fix"
  mkdir -p "$FIX" "$PMM_CONFIG_HOME/installers"
  cat > "$PMM_CONFIG_HOME/installers/fix" <<'FIX'
#!/usr/bin/env bash
case "$1" in
  check) [[ ! -f "$FIX/missing" ]] || { cat "$FIX/missing"; exit 1; } ;;
  fingerprint) echo "$0"; [[ ! -f "$FIX/extra" ]] || cat "$FIX/extra" ;;
  run)
    env | grep -E '^ANFS_(IMAGE|INSTALL)_' | LC_ALL=C sort > "$FIX/env"
    { pwd -P; [[ -d "$ANFS_INSTALL_WORK" ]] && echo work-is-there; cat "$ANFS_INSTALL_VARS"; } > "$FIX/seen"
    echo secret > "$ANFS_INSTALL_STATE/admin-password"
    echo "fix installed"
    echo "on stderr" >&2
    exit "$(cat "$FIX/rc" 2>/dev/null || echo 0)" ;;
  *) exit 1 ;;
esac
FIX
  chmod +x "$PMM_CONFIG_HOME/installers/fix"
}

# nas: an installer root on t-amd64. [yaml] is added to image.yml
nas() {
  image "$PMM_IMAGES_HOME/nas" "$(printf 'distro: truenas\narch: [amd64]\niso: {amd64: t-amd64}\ninstaller: fix\nvars: {POOL: tank}\n%s' "${1:-}")"
}

v() { load_images; run pmm_validate image "$@"; }

@test "a kind is found by its name: the person's own first, then pmm's, which ships none" {
  [ "$(inst_bin fix)" = "$PMM_CONFIG_HOME/installers/fix" ]
  run inst_bin truenas
  [ "$status" -ne 0 ]
  [ ! -e "$PMM_LIB_DIR/installers" ] || [ -z "$(ls -A "$PMM_LIB_DIR/installers")" ]
  mkdir -p "$T/lib/installers"
  printf '#!/bin/sh\n' > "$T/lib/installers/own"; chmod +x "$T/lib/installers/own"
  PMM_LIB_DIR="$T/lib" inst_bin own
  # a name that is not one, and one that cannot be run, are none
  run inst_bin ../fix
  [ "$status" -ne 0 ]
  chmod -x "$PMM_CONFIG_HOME/installers/fix"
  run inst_bin fix
  [ "$status" -ne 0 ]
}

@test "validate: a good installer image; the kind's check, a missing kind, and what cannot apply" {
  nas
  v nas
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/nas"$'\timage\tok\t'* ]]
  echo "websocat is not installed" > "$FIX/missing"
  v nas
  [ "$status" -ne 0 ]
  [[ "$output" == *"installer fix: websocat is not installed"* ]]
  rm "$FIX/missing"
  # steps cannot run (no login), user: is ignored, an answer file is ignored
  mkdir -p "$PMM_IMAGES_HOME/nas/provision"; echo 'echo x' > "$PMM_IMAGES_HOME/nas/provision/10-x.sh"
  echo 'user: {name: admin}' >> "$PMM_IMAGES_HOME/nas/image.yml"
  echo 'x' > "$PMM_IMAGES_HOME/nas/preseed.cfg"
  v nas
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"provision/10-x.sh: an installer image has no pmm login, so no step can run in it"* ]]
  [[ "$output" == *"user: is ignored: an installer image has no pmm login"* ]]
  [[ "$output" == *"preseed.cfg is ignored"* ]]
  # nothing provides it
  nas 'x: 1'; sed -i.bak 's/installer: fix/installer: truenas/' "$PMM_IMAGES_HOME/nas/image.yml"
  rm -rf "$PMM_IMAGES_HOME/nas/provision" "$PMM_IMAGES_HOME/nas/preseed.cfg"
  v nas
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing provides the 'truenas' installer"* ]]
}

@test "validate: two installers, a cloud image, a bad name, a child of one, a missing fingerprint file" {
  image "$PMM_IMAGES_HOME/a" "$(printf 'distro: debian\narch: [amd64]\niso: {amd64: t-amd64}\ninstaller: fix')"
  v a
  [[ "$output" == *"installer: and distro: debian are two installers"* ]]
  image "$PMM_IMAGES_HOME/b" "$(printf 'arch: [amd64]\ncloud_image: {amd64: t-amd64}\ninstaller: fix')"
  v b
  [[ "$output" == *"installer: and cloud_image: are two kinds of root"* ]]
  image "$PMM_IMAGES_HOME/c" "$(printf 'arch: [amd64]\niso: {amd64: t-amd64}\ninstaller: [fix]')"
  v c
  [[ "$output" == *"installer: is the name of an installer kind"* ]]
  nas
  image "$PMM_IMAGES_HOME/kid" 'from: nas'
  v kid
  [ "$status" -ne 0 ]
  [[ "$output" == *"from: local/nas is installed by the fix installer and has no pmm login: nothing can be built on it"* ]]
  echo "$T/gone" > "$FIX/extra"
  v nas
  [ "$status" -ne 0 ]
  [[ "$output" == *"fingerprint names $T/gone, which is not there"* ]]
}

@test "the build key: the kind's name and what its fingerprint names; no finalize" {
  nas
  load_images
  echo one > "$T/input"
  echo "$T/input" > "$FIX/extra"
  k1=$(build_key local/nas amd64)
  [ "$k1" = "$(build_key local/nas amd64)" ]
  echo two > "$T/input"
  k2=$(build_key local/nas amd64)
  [ "$k2" != "$k1" ]
  # the kind's own file, which it names
  echo '# v2' >> "$PMM_CONFIG_HOME/installers/fix"
  [ "$(build_key local/nas amd64)" != "$k2" ]
  # finalize.sh is not in it
  k3=$(build_key local/nas amd64)
  img_finalize() { echo "$T/other-finalize"; }
  echo x > "$T/other-finalize"
  [ "$(build_key local/nas amd64)" = "$k3" ]
}

@test "build: the ISO as a CD (-no-reboot), the kind run with its contract; no ssh, no steps, no finalize, no key" {
  nas
  load_images
  run cmd_image_build nas
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Installing with the fix installer"* ]]
  [[ "$output" != *"finalize"* ]]
  not grep -q '^wait_ssh' "$PMM_CALLS"
  not grep -q '^ssh ' "$PMM_CALLS"
  # one qemu: the CD, -no-reboot, the serial socket with the log
  [ "$(grep -c '^qemu-system-x86_64' "$PMM_CALLS")" -eq 1 ]
  grep -q -- "-drive file=$ANFS_ISO_HOME/b.iso,media=cdrom,readonly=on -boot order=d -no-reboot" "$PMM_CALLS"
  logs="$PMM_STATE_HOME/logs/nas-amd64"
  grep -q -- "-chardev socket,id=ser0,path=$PMM_SOCK_DIR/.build-nas-amd64.serial,server=on,wait=off,logfile=$logs/install.log -serial chardev:ser0" "$PMM_CALLS"
  # what the kind was told
  e="$FIX/env"
  cat "$e"
  grep -qx 'ANFS_INSTALL_KIND=fix' "$e"
  grep -qx "ANFS_INSTALL_DIR=$PMM_IMAGES_HOME/nas" "$e"
  grep -qx 'ANFS_INSTALL_ARCH=amd64' "$e"
  grep -qx "ANFS_INSTALL_STATE=$PMM_STATE_HOME/installs/nas" "$e"
  grep -qx "ANFS_INSTALL_QMP=$PMM_SOCK_DIR/.build-nas-amd64.qmp" "$e"
  grep -qx "ANFS_INSTALL_SERIAL=$PMM_SOCK_DIR/.build-nas-amd64.serial" "$e"
  grep -qx "ANFS_INSTALL_SERIAL_LOG=$logs/install.log" "$e"
  grep -qx "ANFS_INSTALL_FORWARD=$PMM_STATE_HOME/build/nas-amd64/forward" "$e"
  grep -qx 'ANFS_INSTALL_FIRMWARE=bios' "$e"
  grep -qx "ANFS_INSTALL_TIMEOUT=$PMM_IMAGE_INSTALL_TIMEOUT" "$e"
  grep -q '^ANFS_INSTALL_WORK=/' "$e"
  grep -q '^ANFS_INSTALL_VARS=/' "$e"
  grep -qx 'ANFS_IMAGE_NAME=nas' "$e"
  grep -qx 'ANFS_IMAGE_DISTRO=truenas' "$e"
  grep -qx 'ANFS_IMAGE_USER=' "$e"
  not grep -q 'ANFS_IMAGE_GUEST_' "$e"
  # in the image's directory, with a work directory and the vars as JSON
  [ "$(sed -n 1,2p "$FIX/seen")" = "$(cd "$PMM_IMAGES_HOME/nas" && pwd -P)"$'\n'work-is-there ]
  [ "$(sed -n 3p "$FIX/seen" | yq -p json -r .POOL)" = tank ]
  # its output is the installer's log; the state is kept, 0700, and no ssh key was made
  grep -qx 'fix installed' "$logs/installer.log"
  grep -qx 'on stderr' "$logs/installer.log"
  [ -f "$PMM_STATE_HOME/installs/nas/admin-password" ]
  [ "$(stat -f %Lp "$PMM_STATE_HOME/installs/nas" 2>/dev/null || stat -c %a "$PMM_STATE_HOME/installs/nas")" = 700 ]
  [ ! -e "$PMM_DATA_HOME/keys/nas" ]
  # registered with no user; a machine made from it has no key
  key=$(meta_get nas amd64 .cache_key)
  [ -f "$PMM_DATA_HOME/images/nas/amd64/$key.qcow2" ]
  [ -z "$(meta_get nas amd64 .user)" ]
  build_read nas amd64
  [ -z "$B_SSHKEY" ]
  [ -z "$B_USER" ]
  # the forward command is the build's, gone with its workspace
  [ ! -e "$PMM_STATE_HOME/build/nas-amd64" ]
  # a cache hit after
  run cmd_image_build nas
  [[ "$output" == *"is up to date"* ]]
}

@test "build: a failing kind fails the build with the end of its output, and registers nothing" {
  nas
  load_images
  echo 5 > "$FIX/rc"
  run cmd_image_build nas
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"fix installed"* ]]
  [[ "$output" == *"the fix installer failed (exit 5)"* ]]
  [ -z "$(meta_get nas amd64 .cache_key)" ]
  not ls "$PMM_DATA_HOME"/images/nas/amd64/*.qcow2* 2>/dev/null
}

@test "show: the installer and where it is; no finalize step" {
  nas
  load_images
  run cmd_image_show nas
  echo "$output"
  [[ "$output" == *"fix"*"$PMM_CONFIG_HOME/installers/fix"* || "$output" == *"fix"*"~/.config/anfs/tools/pmm/installers/fix"* ]]
  [[ "$output" != *finalize* ]]
  ANFS_JSON=1 run cmd_image_show nas
  [ "$(yq -p json -r .installer.kind <<< "$output")" = fix ]
}

@test "forward: hostfwd_add on net0 through QMP; prints the port; a taken one is skipped" {
  mkdir -p "$PMM_SOCK_DIR" "$T/sbin"
  python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$PMM_SOCK_DIR/f.qmp"
  # a QMP that refuses the first port and takes the second
  cat > "$T/sbin/socat" <<'STUB'
#!/usr/bin/env bash
in=$(cat); echo "socat $in" >> "$PMM_CALLS"
echo '{"QMP": {"version": {}}}'; echo '{"return": {}}'
if [[ ! -f "$BATS_TEST_TMPDIR/once" ]]; then : > "$BATS_TEST_TMPDIR/once"; echo '{"return": "Could not set up host forwarding rule"}'
else echo '{"return": ""}'; fi
STUB
  chmod +x "$T/sbin/socat"
  inst_forward_script "$T/forward" "$PMM_SOCK_DIR/f.qmp"
  base=$(inst_port_base)
  run env PATH="$T/sbin:$PATH" "$T/forward" 8080
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$output" = "$((base + 1))" ]
  grep -q "hostfwd_add net0 tcp:127.0.0.1:$((base + 1))-:8080" "$PMM_CALLS"
  run "$T/forward" x
  [ "$status" -eq 64 ]
  rm -f "$PMM_SOCK_DIR/f.qmp"
}

@test "test: an installer image's test.sh runs on the host, with the boot's forward, sockets and the install's state" {
  nas
  cat > "$PMM_IMAGES_HOME/nas/test.sh" <<'EOF'
env | grep -E '^ANFS_(IMAGE|TEST|INSTALL)_' | LC_ALL=C sort > "$FIX/test-env"
pwd -P > "$FIX/test-pwd"
echo "ok  on the host"
EOF
  load_images
  cmd_image_build nas >/dev/null
  run test_one local/nas amd64
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"on this host"* ]]
  [[ "$output" == *"  | ok  on the host"* ]]
  [[ "$output" == *"Tested local/nas (amd64)"* ]]
  e="$FIX/test-env"
  grep -q "^ANFS_TEST_FORWARD=$PMM_STATE_HOME/build/test-nas-amd64/forward" "$e"
  grep -qx "ANFS_TEST_QMP=$PMM_SOCK_DIR/.test-nas-amd64.qmp" "$e"
  grep -qx "ANFS_TEST_SERIAL=$PMM_SOCK_DIR/.test-nas-amd64.serial" "$e"
  grep -qx "ANFS_TEST_TIMEOUT=$PMM_IMAGE_SSH_TIMEOUT" "$e"
  grep -qx "ANFS_INSTALL_STATE=$PMM_STATE_HOME/installs/nas" "$e"
  not grep -q 'ANFS_IMAGE_GUEST_' "$e"
  [ "$(cat "$FIX/test-pwd")" = "$(cd "$PMM_IMAGES_HOME/nas" && pwd -P)" ]
  not grep -q '^wait_ssh' "$PMM_CALLS"
  grep -q -- '-snapshot' "$PMM_CALLS"
  [ "$(meta_get nas amd64 .tested_key)" = "$(meta_get nas amd64 .cache_key)" ]
}

@test "qemu_argv_io: the console is a socket beside the QMP one, its output in the log; --console is stdio" {
  QEMU_ARGV=()
  qemu_argv_io false "$T/serial.log" "$T/s/m.qmp"
  [ "${QEMU_ARGV[*]}" = "-monitor none -chardev socket,id=ser0,path=$T/s/m.serial,server=on,wait=off,logfile=$T/serial.log -serial chardev:ser0 -qmp unix:$T/s/m.qmp,server=on,wait=off" ]
  QEMU_ARGV=()
  qemu_argv_io false "$T/a,b.log" "$T/s/m.qmp"
  [[ "${QEMU_ARGV[*]}" == *"logfile=$T/a,,b.log"* ]]
  QEMU_ARGV=()
  qemu_argv_io true "" "$T/s/m.qmp"
  [ "${QEMU_ARGV[*]}" = "-serial mon:stdio -qmp unix:$T/s/m.qmp,server=on,wait=off" ]
}
