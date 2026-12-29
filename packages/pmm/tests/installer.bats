#!/usr/bin/env bats
# install.sh: an installer kind (installer: <kind>) installs a root image from its ISO with no
# answer file (anfs-3oay): where a kind is found, its verbs and what it is told, the build key,
# validate, a build with no login of pmm's (no ssh, no steps, no finalize), its test on the host,
# and the serial console's socket. qemu, ssh and socat are stubs (helper.bash)
load helper

setup() {
  setup_images
  mkdir -p "$ANFS_CACHE_ISOS_HOME"
  echo iso > "$ANFS_CACHE_ISOS_HOME/b.iso"
  sleep 1; echo "$SHA" > "$ANFS_CACHE_ISOS_HOME/b.iso.sha256"
  _PMM_HOST_ARCH=amd64
  wait_ssh() { echo "wait_ssh $*" >> "$PMM_CALLS"; return 0; }
  # A fixture kind, fix, in the person's own directory. $FIX holds what a test tells it (missing:
  # what check prints; extra: more paths for fingerprint; rc: run's exit) and what it saw
  export FIX="$T/fix"
  mkdir -p "$FIX" "$ANFS_PMM_CONFIG_HOME/installers"
  cat > "$ANFS_PMM_CONFIG_HOME/installers/fix" <<'FIX'
#!/usr/bin/env bash
case "$1" in
  check) [[ ! -f "$FIX/missing" ]] || { cat "$FIX/missing"; exit 1; } ;;
  fingerprint) echo "$0"; [[ ! -f "$FIX/extra" ]] || cat "$FIX/extra" ;;
  run)
    env | grep -E '^ANFS_(PMM_IMAGE|INSTALL)_' | LC_ALL=C sort > "$FIX/env"
    { pwd -P; [[ -d "$ANFS_INSTALL_WORK" ]] && echo work-is-there; cat "$ANFS_INSTALL_VARS"; } > "$FIX/seen"
    echo secret > "$ANFS_INSTALL_STATE/admin-password"
    echo "fix installed"
    echo "on stderr" >&2
    exit "$(cat "$FIX/rc" 2>/dev/null || echo 0)" ;;
  *) exit 1 ;;
esac
FIX
  chmod +x "$ANFS_PMM_CONFIG_HOME/installers/fix"
}

# nas: an installer root on t-amd64. [yaml] is added to image.yml
nas() {
  image "$_PMM_IMAGES_DIR/nas" "$(printf 'distro: truenas\narch: [amd64]\niso: {amd64: t-amd64}\ninstaller: fix\nvars: {POOL: tank}\n%s' "${1:-}")"
}

v() { load_images; run pmm_validate image "$@"; }

@test "a kind is found by its name: the person's own first, then pmm's, which ships none" {
  [ "$(inst_bin fix)" = "$ANFS_PMM_CONFIG_HOME/installers/fix" ]
  run inst_bin truenas
  [ "$status" -ne 0 ]
  [ ! -e "$ANFS_PMM_LIB_HOME/installers" ] || [ -z "$(ls -A "$ANFS_PMM_LIB_HOME/installers")" ]
  mkdir -p "$T/lib/installers"
  printf '#!/bin/sh\n' > "$T/lib/installers/own"; chmod +x "$T/lib/installers/own"
  ANFS_PMM_LIB_HOME="$T/lib" inst_bin own
  # a name that is not one, and one that cannot be run, are none
  run inst_bin ../fix
  [ "$status" -ne 0 ]
  chmod -x "$ANFS_PMM_CONFIG_HOME/installers/fix"
  run inst_bin fix
  [ "$status" -ne 0 ]
}

@test "a kind a package ships is found in the package root, after the person's own (3b5848eb)" {
  # anfs's own root, as a new machine has it: a package's kind is there, not in the home
  local root="$HOME/.local/share/anfs/extensions"
  mkdir -p "$root/.config/anfs/tools/pmm/installers"
  printf '#!/bin/sh\n' > "$root/.config/anfs/tools/pmm/installers/truenas"
  chmod +x "$root/.config/anfs/tools/pmm/installers/truenas"
  run inst_bin truenas
  [ "$status" -ne 0 ]
  ANFS_PACKAGE_ROOT="$root"
  [ "$(inst_bin truenas)" = "$root/.config/anfs/tools/pmm/installers/truenas" ]
  # the person's own wins
  cp "$root/.config/anfs/tools/pmm/installers/truenas" "$ANFS_PMM_CONFIG_HOME/installers/truenas"
  [ "$(inst_bin truenas)" = "$ANFS_PMM_CONFIG_HOME/installers/truenas" ]
  # and validate names it from the root
  rm "$ANFS_PMM_CONFIG_HOME/installers/truenas"
  mv "$ANFS_PMM_CONFIG_HOME/installers/fix" "$root/.config/anfs/tools/pmm/installers/fix"
  nas
  v nas
  [ "$status" -eq 0 ] || { echo "$output"; false; }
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
  mkdir -p "$_PMM_IMAGES_DIR/nas/provision"; echo 'echo x' > "$_PMM_IMAGES_DIR/nas/provision/10-x.sh"
  echo 'user: {name: admin}' >> "$_PMM_IMAGES_DIR/nas/image.yml"
  echo 'x' > "$_PMM_IMAGES_DIR/nas/preseed.cfg"
  v nas
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"provision/10-x.sh: an installer image has no pmm login, so no step can run in it"* ]]
  [[ "$output" == *"user: is ignored: an installer image has no pmm login"* ]]
  [[ "$output" == *"preseed.cfg is ignored"* ]]
  # nothing provides it
  nas 'x: 1'; sed -i.bak 's/installer: fix/installer: truenas/' "$_PMM_IMAGES_DIR/nas/image.yml"
  rm -rf "$_PMM_IMAGES_DIR/nas/provision" "$_PMM_IMAGES_DIR/nas/preseed.cfg"
  v nas
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing provides the 'truenas' installer"* ]]
}

@test "validate: two installers, a cloud image, a bad name, a child of one, a missing fingerprint file" {
  image "$_PMM_IMAGES_DIR/a" "$(printf 'distro: debian\narch: [amd64]\niso: {amd64: t-amd64}\ninstaller: fix')"
  v a
  [[ "$output" == *"installer: and distro: debian are two installers"* ]]
  image "$_PMM_IMAGES_DIR/b" "$(printf 'arch: [amd64]\ncloud_image: {amd64: t-amd64}\ninstaller: fix')"
  v b
  [[ "$output" == *"installer: and cloud_image: are two kinds of root"* ]]
  image "$_PMM_IMAGES_DIR/c" "$(printf 'arch: [amd64]\niso: {amd64: t-amd64}\ninstaller: [fix]')"
  v c
  [[ "$output" == *"installer: is the name of an installer kind"* ]]
  nas
  image "$_PMM_IMAGES_DIR/kid" 'from: nas'
  v kid
  [ "$status" -ne 0 ]
  [[ "$output" == *"from: local/nas is installed by the fix installer and has no pmm login: nothing can be built on it"* ]]
  echo "$T/gone" > "$FIX/extra"
  v nas
  [ "$status" -ne 0 ]
  [[ "$output" == *"fingerprint names $T/gone, which is not there"* ]]
}

@test "validate --staged, the pre-commit hook: a kind this host lacks, or whose check fails here, warns; the work tree fails (c4dbf876)" {
  # the kinds register knows pmm's images (as ppm's installed pmm would say), loaded again
  load ../../core/tests/kinds
  seed_kinds pmm
  _ANFS_KINDS_LOADED="" ANFS_KINDS=()
  source "$ANFS_LIB/validate.sh"
  # a source's image whose kind another package provides, not installed here; a README change staged
  R="$T/repo"
  mkdir -p "$R/images/truenas"
  printf 'distro: truenas\narch: [amd64]\niso: {amd64: t-amd64}\ninstaller: truenas\n' > "$R/images/truenas/image.yml"
  echo "# TrueNAS" > "$R/images/truenas/README.md"
  git -C "$R" init -q
  git -C "$R" add -A
  git -C "$R" -c user.email=t@example.com -c user.name=t commit -qm init
  echo "a path fixed" >> "$R/images/truenas/README.md"
  git -C "$R" add images/truenas/README.md
  cd "$R"
  CLI_OPT[staged]=true
  run pmm_validate image
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\tinstaller\twarn\t'*"nothing provides the 'truenas' installer"* ]]
  [ "$(nrows fail)" -eq 0 ]
  CLI_OPT[staged]=false
  run anfs_validate_hook pre-commit
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing provides the 'truenas' installer"* ]]
  # the kind is here but its check fails on this host: a warn in a tree too
  sed -i.bak 's/installer: truenas/installer: fix/' images/truenas/image.yml && rm images/truenas/image.yml.bak
  git add images/truenas/image.yml
  echo "websocat is not installed" > "$FIX/missing"
  run anfs_validate_hook pre-commit
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"installer fix: websocat is not installed"* ]]
  # the work tree is what a build here needs: both fail
  run pmm_validate image "$R/images/truenas"
  [ "$status" -ne 0 ]
  [[ "$output" == *$'\tinstaller\tfail\t'*"websocat is not installed"* ]]
  rm "$FIX/missing"
  # a rule of the image itself still refuses at the hook
  echo "user: {name: admin}" >> images/truenas/image.yml
  mkdir -p images/truenas/provision; echo 'echo x' > images/truenas/provision/10-x.sh
  git add images/truenas
  run anfs_validate_hook pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *"no step can run in it"* ]]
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
  echo '# v2' >> "$ANFS_PMM_CONFIG_HOME/installers/fix"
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
  grep -q -- "-drive file=$ANFS_CACHE_ISOS_HOME/b.iso,media=cdrom,readonly=on -boot order=d -no-reboot" "$PMM_CALLS"
  logs="$ANFS_PMM_STATE_HOME/logs/nas-amd64"
  grep -q -- "-chardev socket,id=ser0,path=$_PMM_SOCK_DIR/.build-nas-amd64.serial,server=on,wait=off,logfile=$logs/install.log -serial chardev:ser0" "$PMM_CALLS"
  # what the kind was told
  e="$FIX/env"
  cat "$e"
  grep -qx 'ANFS_INSTALL_KIND=fix' "$e"
  grep -qx "ANFS_INSTALL_DIR=$_PMM_IMAGES_DIR/nas" "$e"
  grep -qx 'ANFS_INSTALL_ARCH=amd64' "$e"
  grep -qx "ANFS_INSTALL_STATE=$ANFS_PMM_STATE_HOME/installs/nas" "$e"
  grep -qx "ANFS_INSTALL_QMP=$_PMM_SOCK_DIR/.build-nas-amd64.qmp" "$e"
  grep -qx "ANFS_INSTALL_SERIAL=$_PMM_SOCK_DIR/.build-nas-amd64.serial" "$e"
  grep -qx "ANFS_INSTALL_SERIAL_LOG=$logs/install.log" "$e"
  grep -qx "ANFS_INSTALL_FORWARD=$ANFS_PMM_STATE_HOME/build/nas-amd64/forward" "$e"
  grep -qx 'ANFS_INSTALL_FIRMWARE=bios' "$e"
  grep -qx "ANFS_INSTALL_TIMEOUT=$ANFS_PMM_IMAGE_INSTALL_TIMEOUT" "$e"
  grep -q '^ANFS_INSTALL_WORK=/' "$e"
  grep -q '^ANFS_INSTALL_VARS=/' "$e"
  grep -qx 'ANFS_PMM_IMAGE_NAME=nas' "$e"
  grep -qx 'ANFS_PMM_IMAGE_DISTRO=truenas' "$e"
  grep -qx 'ANFS_PMM_IMAGE_USER=' "$e"
  not grep -q 'ANFS_PMM_IMAGE_GUEST_' "$e"
  # in the image's directory, with a work directory and the vars as JSON
  [ "$(sed -n 1,2p "$FIX/seen")" = "$(cd "$_PMM_IMAGES_DIR/nas" && pwd -P)"$'\n'work-is-there ]
  [ "$(sed -n 3p "$FIX/seen" | yq -p json -r .POOL)" = tank ]
  # its output is the installer's log; the state is kept, 0700, and no ssh key was made
  grep -qx 'fix installed' "$logs/installer.log"
  grep -qx 'on stderr' "$logs/installer.log"
  [ -f "$ANFS_PMM_STATE_HOME/installs/nas/admin-password" ]
  [ "$(stat -f %Lp "$ANFS_PMM_STATE_HOME/installs/nas" 2>/dev/null || stat -c %a "$ANFS_PMM_STATE_HOME/installs/nas")" = 700 ]
  [ ! -e "$BUILDS/nas/.key" ]
  # registered with no user; a machine made from it has no key
  key=$(meta_get nas amd64 .cache_key)
  [ -f "$BUILDS/nas/amd64/$key.qcow2" ]
  [ -z "$(meta_get nas amd64 .user)" ]
  build_read nas amd64
  [ -z "$B_SSHKEY" ]
  [ -z "$B_USER" ]
  # the forward command is the build's, gone with its workspace
  [ ! -e "$ANFS_PMM_STATE_HOME/build/nas-amd64" ]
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
  not ls "$BUILDS"/nas/amd64/*.qcow2* 2>/dev/null
}

@test "show: the installer and where it is; no finalize step" {
  nas
  load_images
  run cmd_image_show nas
  echo "$output"
  [[ "$output" == *"fix"*"$ANFS_PMM_CONFIG_HOME/installers/fix"* || "$output" == *"fix"*"~/.config/anfs/tools/pmm/installers/fix"* ]]
  [[ "$output" != *finalize* ]]
  ANFS_JSON=1 run cmd_image_show nas
  [ "$(yq -p json -r .installer.kind <<< "$output")" = fix ]
}

@test "forward: hostfwd_add on net0 through QMP; prints the port; a taken one is skipped" {
  mkdir -p "$_PMM_SOCK_DIR" "$T/sbin"
  python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$_PMM_SOCK_DIR/f.qmp"
  # a QMP that refuses the first port and takes the second
  cat > "$T/sbin/socat" <<'STUB'
#!/usr/bin/env bash
in=$(cat); echo "socat $in" >> "$PMM_CALLS"
echo '{"QMP": {"version": {}}}'; echo '{"return": {}}'
if [[ ! -f "$BATS_TEST_TMPDIR/once" ]]; then : > "$BATS_TEST_TMPDIR/once"; echo '{"return": "Could not set up host forwarding rule"}'
else echo '{"return": ""}'; fi
STUB
  chmod +x "$T/sbin/socat"
  inst_forward_script "$T/forward" "$_PMM_SOCK_DIR/f.qmp"
  base=$(inst_port_base)
  run env PATH="$T/sbin:$PATH" "$T/forward" 8080
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$output" = "$((base + 1))" ]
  grep -q "hostfwd_add net0 tcp:127.0.0.1:$((base + 1))-:8080" "$PMM_CALLS"
  run "$T/forward" x
  [ "$status" -eq 64 ]
  rm -f "$_PMM_SOCK_DIR/f.qmp"
}

@test "test: an installer image's test.sh runs on the host, with the boot's forward, sockets and the install's state" {
  nas
  cat > "$_PMM_IMAGES_DIR/nas/test.sh" <<'EOF'
env | grep -E '^_?ANFS_(PMM_IMAGE|TEST|INSTALL)_' | LC_ALL=C sort > "$FIX/test-env"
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
  grep -q "^_ANFS_TEST_FORWARD=$ANFS_PMM_STATE_HOME/build/test-nas-amd64/forward" "$e"
  grep -qx "_ANFS_TEST_QMP=$_PMM_SOCK_DIR/.test-nas-amd64.qmp" "$e"
  grep -qx "_ANFS_TEST_SERIAL=$_PMM_SOCK_DIR/.test-nas-amd64.serial" "$e"
  grep -qx "_ANFS_TEST_TIMEOUT=$ANFS_PMM_IMAGE_SSH_TIMEOUT" "$e"
  grep -qx "ANFS_INSTALL_STATE=$ANFS_PMM_STATE_HOME/installs/nas" "$e"
  not grep -q 'ANFS_PMM_IMAGE_GUEST_' "$e"
  [ "$(cat "$FIX/test-pwd")" = "$(cd "$_PMM_IMAGES_DIR/nas" && pwd -P)" ]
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
