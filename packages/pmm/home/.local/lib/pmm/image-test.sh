#!/usr/bin/env bash
# pmm library: testing a build — boot a throwaway copy, run the image's test.sh. Sourced by
# ~/.local/bin/pmm; functions only.

cmd_image_test() {
  local arch="${CLI_OPT[arch]:-}" id
  id=$(img_canon_or_die "$1")
  test_one "$id" "$(img_pick_arch "$id" "$arch")"
}

# Boot <id>'s <arch> build with -snapshot (nothing it does is kept), wait for ssh, run its
# test.sh as root (with the ANFS_PMM_IMAGE_* a step sees, but no files/); records the build as tested
# when it passes
test_one() {
  local id="$1" arch="$2" name disk key script user sshkey port sock w pid rc=0
  name=$(img_bname "$id")
  [[ "$(img_backend "$id")" == tart ]] && { tart_test "$id"; return; }
  disk=$(build_disk "$name" "$arch") || anfs_die_next "pmm image build $id" "$id has no $arch build"
  key=$(meta_get "$name" "$arch" .cache_key)
  script=$(img_test_script "$id") || true
  [[ -n "$script" ]] || { echo "$id has no test.sh; nothing to test"; return 0; }
  # pmm has no login in an installer image: its test runs on the host, against the boot's ports
  [[ -z "$(img_installer "$id")" ]] || { _test_on_host "$id" "$arch" "$disk" "$key" "$script"; return; }
  user=$(img_user "$id")
  sshkey=$(img_key "$id")
  w="$ANFS_PMM_STATE_HOME/build/test-$name-$arch"
  rm -rf "$w"; mkdir -p "$w"
  port=$(free_port)
  echo "$port" > "$w/port"
  sock="$(sock_dir)/.test-$name-$arch.qmp"
  [[ "$arch" == arm64 ]] && { cp "${disk%.qcow2}-efivars.fd" "$w/efivars.fd"; chmod u+w "$w/efivars.fd"; }
  qemu_argv "$arch" "$(img_setting "$id" .build.cpus 2)" "$(img_setting "$id" .build.memory 2048)" "$disk" "$w/efivars.fd" "$port"
  QEMU_ARGV+=(-snapshot)
  if img_cloud "$id"; then
    img_seed "$id" "$w" "pmm-test-$(seed_hostname "$name")-$arch-$key-$(date +%s)" "$sshkey.pub"
    qemu_argv_seed "$w/seed.iso" "$disk"
  fi
  qemu_argv_io false "$w/serial.log" "$sock"
  echo "== test $id ($arch, $key) with $(tilde "$script")"
  "${QEMU_ARGV[@]}" &
  pid=$!
  if wait_ssh "$sshkey" "$port" "$user" "$(img_get "$id" .timeouts.ssh "$ANFS_PMM_IMAGE_SSH_TIMEOUT")" "$pid"; then
    # test.sh is a shell script: the sh provisioner runs it, as it does a .sh step
    guest_ssh_qemu "$w/guest" "$sshkey" "$port" "$user"
    prov_image_env "$id" "$arch"
    PROV_ENV+=("${GUEST_ENV[@]}" ANFS_PMM_IMAGE_FILES=)
    prov_run "$script" || rc=$?
  else
    rc=1
  fi
  qmp "$sock" quit >/dev/null || true
  wait_exit "$pid" 10 || kill -9 "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  rm -rf "$w" "$sock" "$(qemu_serial_sock "$sock")"
  _test_record "$id" "$name" "$arch" "$key" "$rc"
}

# Record <id>'s build as tested when the test passed (rc 0), and say how it went
_test_record() {
  local id="$1" name="$2" arch="$3" key="$4" rc="$5"
  if [[ $rc -eq 0 ]]; then
    meta_set "$name" "$arch" '.tested_key = strenv(v)' "$key"
    echo "Tested $id ($arch)"
  else
    echo "The test of $id ($arch) FAILED"
  fi
  return "$rc"
}

# An installer image's test (install.sh): pmm has no login in it, so test.sh runs on the host, in
# the image's directory, while a throwaway boot of the build (-snapshot) runs. It reaches the guest
# through what it is given: ANFS_PMM_IMAGE_* (what was built; no GUEST ones, no FILES), and
#   _ANFS_TEST_FORWARD   `$_ANFS_TEST_FORWARD <guest port>` forwards a free 127.0.0.1 port to that
#                       port of the guest and prints it (install.sh's forward)
#   _ANFS_TEST_QMP       the boot's QMP socket
#   _ANFS_TEST_SERIAL    its serial console's socket; _ANFS_TEST_SERIAL_LOG the console's log
#   _ANFS_TEST_TIMEOUT   seconds the guest may take to come up (timeouts.ssh): the script waits
#                       for what it tests, pmm cannot tell when the guest is up
#   ANFS_INSTALL_STATE  what the install kept (an admin password), to read, never to print
# Its output is the test's, prefixed as a step's is; a non-zero exit fails the test.
_test_on_host() {
  local id="$1" arch="$2" disk="$3" key="$4" script="$5" name w port sock pid rc=0
  name=$(img_bname "$id")
  w="$ANFS_PMM_STATE_HOME/build/test-$name-$arch"
  rm -rf "$w"; mkdir -p "$w"
  port=$(free_port)
  echo "$port" > "$w/port"
  sock="$(sock_dir)/.test-$name-$arch.qmp"
  [[ "$arch" == arm64 ]] && { cp "${disk%.qcow2}-efivars.fd" "$w/efivars.fd"; chmod u+w "$w/efivars.fd"; }
  qemu_argv "$arch" "$(img_setting "$id" .build.cpus 2)" "$(img_setting "$id" .build.memory 2048)" "$disk" "$w/efivars.fd" "$port"
  QEMU_ARGV+=(-snapshot)
  qemu_argv_io false "$w/serial.log" "$sock"
  inst_forward_script "$w/forward" "$sock"
  prov_image_env "$id" "$arch"
  echo "== test $id ($arch, $key) with $(tilde "$script"), on this host"
  "${QEMU_ARGV[@]}" &
  pid=$!
  # the QMP socket is there once qemu is: the script's first forward needs it
  for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -S "$sock" ]] || ! pid_alive "$pid" || sleep 1; done
  PROV_ENV+=(ANFS_PMM_IMAGE_FILES= "_ANFS_TEST_FORWARD=$w/forward" "_ANFS_TEST_QMP=$sock"
            "_ANFS_TEST_SERIAL=$(qemu_serial_sock "$sock")" "_ANFS_TEST_SERIAL_LOG=$w/serial.log"
            "_ANFS_TEST_TIMEOUT=$(img_get "$id" .timeouts.ssh "$ANFS_PMM_IMAGE_SSH_TIMEOUT")"
            "ANFS_INSTALL_STATE=$(inst_state "$id")")
  _test_host_script "$script" || rc=$?
  qmp "$sock" quit >/dev/null || true
  wait_exit "$pid" 10 || kill -9 "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  rm -rf "$w" "$sock" "$(qemu_serial_sock "$sock")"
  _test_record "$id" "$name" "$arch" "$key" "$rc"
}

# Run test.sh on the host as PROV_ENV says, in the image's directory; its output prefixed as a
# step's is
_test_host_script() {
  local l
  ( cd "$PROV_DIR" && env "${PROV_ENV[@]}" bash "$1" < /dev/null 2>&1 ) |
    while IFS= read -r l || [[ -n "$l" ]]; do printf '  | %s\n' "$l"; done
  return "${PIPESTATUS[0]}"
}
