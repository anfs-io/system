#!/usr/bin/env bats
# A lab's machines (anfs-whxu's Proxmox lab): nested virtualization (nested:, anfs-mh3b) and extra
# disks (disks:, anfs-0hby). qemu and qemu-img are the stubs: the assertions are on their argv;
# nothing boots and no KVM is needed. The host's support is read from files the tests write.
# Run: ANFS_TESTS_PMM_PCM=1 timeout 300 bats packages/pmm/tests/lab.bats </dev/null
load helper

setup() {
  setup_pmm
  fake_build deb
  D="$MACHINES"
  # a host whose support is what the test says: kvm's module parameters, the kernel's command
  # line, Apple's chip and macOS's version
  export _PMM_SYS_MODULE="$T/sysmod" _PMM_PROC_CMDLINE="$T/cmdline"
  mkdir -p "$_PMM_SYS_MODULE"
  echo "BOOT_IMAGE=/vmlinuz root=/dev/sda1" > "$_PMM_PROC_CMDLINE"
  export _PMM_HOST_CPU="Apple M1 Pro" _PMM_MACOS_VERSION=15.5
}

teardown() {
  local f
  for f in "$ANFS_PMM_STATE_HOME"/run/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

argv() { qemu_argv "$@"; echo "${QEMU_ARGV[*]}"; }
kvm_dev() { : > "$T/kvm"; export _PMM_KVM_DEV="$T/kvm"; }
kvm_param() { mkdir -p "$_PMM_SYS_MODULE/$1/parameters"; echo "$2" > "$_PMM_SYS_MODULE/$1/parameters/nested"; }

# --- nested: the host's check -------------------------------------------------------------------

@test "nested on Linux amd64 (kvm): the host CPU is passed through when kvm_amd's or kvm_intel's nested is on" {
  _PMM_HOST_OS=linux _PMM_HOST_ARCH=amd64
  kvm_dev
  kvm_param kvm_amd 1
  run nested_check amd64
  [ "$status" -eq 0 ]
  kvm_param kvm_amd 0
  run nested_check amd64
  [ "$status" -ne 0 ]
  [[ "$output" == *"kvm_amd's nested is off"* ]]
  [[ "$output" == *"options kvm_amd nested=1"*"/etc/modprobe.d/kvm.conf"* ]]
  rm -rf "$_PMM_SYS_MODULE/kvm_amd"
  kvm_param kvm_intel Y
  run nested_check amd64
  [ "$status" -eq 0 ]
  kvm_param kvm_intel N
  run nested_check amd64
  [[ "$output" == *"kvm_intel's nested is off"*"options kvm_intel nested=1"* ]]
  rm -rf "$_PMM_SYS_MODULE/kvm_intel"
  run nested_check amd64
  [ "$status" -ne 0 ]
  [[ "$output" == *"neither kvm_intel nor kvm_amd is loaded"* ]]
  # the argv: -cpu host, as any kvm guest's
  QEMU_NESTED=true run argv amd64 2 2048 /d.qcow2 "" 2222
  [[ "$output" == "qemu-system-x86_64 -machine q35 -accel kvm -cpu host -smp 2"* ]]
}

@test "nested needs hardware acceleration: an emulated guest (tcg) is refused" {
  _PMM_HOST_OS=linux _PMM_HOST_ARCH=amd64 _PMM_KVM_DEV="$T/no-kvm"
  run nested_check amd64
  [ "$status" -ne 0 ]
  [[ "$output" == *"emulated (tcg)"*"$T/no-kvm"* ]]
  _PMM_KVM_DEV="$T/kvm"; : > "$T/kvm"
  run nested_check arm64
  [[ "$output" == *"arm64 guest on an amd64 host is emulated"* ]]
}

@test "nested on Linux arm64 (kvm): kvm-arm.mode=nested on the kernel's command line, then virtualization=on" {
  _PMM_HOST_OS=linux _PMM_HOST_ARCH=arm64
  kvm_dev
  run nested_check arm64
  [ "$status" -ne 0 ]
  [[ "$output" == *"kvm-arm.mode=nested"*"kernel's command line"* ]]
  echo "BOOT_IMAGE=/vmlinuz kvm-arm.mode=nested quiet" > "$_PMM_PROC_CMDLINE"
  run nested_check arm64
  [ "$status" -eq 0 ]
  QEMU_NESTED=true run argv arm64 2 2048 /d.qcow2 /v.fd 2222
  [[ "$output" == "qemu-system-aarch64 -machine virt,highmem=on,virtualization=on -accel kvm -cpu host"* ]]
  run argv arm64 2 2048 /d.qcow2 /v.fd 2222
  [[ "$output" == "qemu-system-aarch64 -machine virt,highmem=on -accel kvm"* ]]
}

@test "nested on macOS (hvf): an M3 or later, macOS 15 and QEMU 11.1; refused otherwise, saying which" {
  run nested_check arm64
  [ "$status" -ne 0 ]
  [[ "$output" == *"M3 or later"*"Apple M1 Pro"* ]]
  _PMM_HOST_CPU="Apple M3 Max"
  PMM_STUB_QEMU_VERSION=10.2.0 run nested_check arm64
  [ "$status" -ne 0 ]
  [[ "$output" == *"QEMU 11.1 or later"*"10.2.0"* ]]
  _PMM_MACOS_VERSION=14.6 PMM_STUB_QEMU_VERSION=11.1.4 run nested_check arm64
  [[ "$output" == *"macOS 15 or later"*"14.6"* ]]
  PMM_STUB_QEMU_VERSION=11.1.4 run nested_check arm64
  [ "$status" -eq 0 ]
  _PMM_HOST_CPU="Apple M4" PMM_STUB_QEMU_VERSION=12.0.0 run nested_check arm64
  [ "$status" -eq 0 ]
  _PMM_HOST_CPU="Intel(R) Core(TM) i9" _PMM_HOST_ARCH=amd64 run nested_check amd64
  [ "$status" -ne 0 ]
  [[ "$output" == *"hvf on an Intel Mac has no nested virtualization"* ]]
  QEMU_NESTED=true run argv arm64 2 2048 /d.qcow2 /v.fd 2222
  [[ "$output" == "qemu-system-aarch64 -machine virt,highmem=on,virtualization=on -accel hvf -cpu host"* ]]
}

# --- nested: a machine's setting ----------------------------------------------------------------

@test "nested: validate takes true or false; show and --json say it; up refuses a host without it, before qemu" {
  machine "$_PMM_MACHINES_DIR/pve" "$(printf 'image: deb\nnested: true')"
  machine "$_PMM_MACHINES_DIR/bad" "$(printf 'image: deb\nnested: yes please')"
  machine "$_PMM_MACHINES_DIR/plain" "image: deb"
  load_machines
  run pmm_validate machine pve
  [ "$status" -eq 0 ]
  run pmm_validate machine bad
  [ "$status" -ne 0 ]
  [[ "$output" == *"nested 'yes please' (true or false)"* ]]
  run cli_run show pve
  [[ "$output" == *$'\nNested: true'* ]]
  ANFS_JSON=true run cli_run show pve
  [ "$(yq -p json -r '.nested' <<< "$output")" = true ]
  run cli_run show plain
  [[ "$output" != *"Nested:"* ]]
  ANFS_JSON=true run cli_run show plain
  [ "$(yq -p json -r '.nested' <<< "$output")" = false ]
  # this host (an M1) has none: refused before anything is made or booted
  run cli_run up pve
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"pve asks for nested virtualization"*"M3 or later"* ]]
  not grep -q "qemu-img create" "$PMM_CALLS"
  not grep -q "qemu-system" "$PMM_CALLS"
  # one that has it: virtualization=on
  _PMM_HOST_OS=linux; kvm_dev
  echo "kvm-arm.mode=nested" > "$_PMM_PROC_CMDLINE"
  run cli_run up pve
  echo "$output"
  [ "$status" -eq 0 ]
  grep -q -- "-machine virt,highmem=on,virtualization=on -accel kvm -cpu host .*file=$D/pve/disk.qcow2" "$PMM_CALLS"
  # the module turned off later: the next up says so
  cli_run down pve >/dev/null
  echo "quiet" > "$_PMM_PROC_CMDLINE"
  run cli_run up pve
  [ "$status" -ne 0 ]
  [[ "$output" == *"kvm-arm.mode=nested"* ]]
}

# --- disks --------------------------------------------------------------------------------------

@test "disks: made beside the machine's disk at create, attached as virtio disks at every up, kept across down" {
  machine "$_PMM_MACHINES_DIR/node" "$(printf 'image: deb\ndisks:\n  - {name: osd, size: 20G}\n  - {name: tank, size: 10G, format: raw}')"
  load_machines
  run cli_run up node
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx "qemu-img create -q -f qcow2 $D/node/disk-osd.qcow2 20G" "$PMM_CALLS"
  grep -qx "qemu-img create -q -f raw $D/node/disk-tank.raw 10G" "$PMM_CALLS"
  [ -f "$D/node/disk-osd.qcow2" ]
  [ -f "$D/node/disk-tank.raw" ]
  # each a virtio disk with its name as the serial (/dev/disk/by-id/virtio-<name>), after the
  # machine's own disk
  # the system disk boots first (bootindex 0), whatever PCI slots the extra disks take
  grep -q -- "file=$D/node/disk.qcow2,format=qcow2,if=none,id=disk0 .*-device virtio-blk-pci,drive=disk0,bootindex=0 -drive file=$D/node/disk-osd.qcow2,format=qcow2,if=none,id=xdisk-osd -device virtio-blk-pci,drive=xdisk-osd,serial=osd -drive file=$D/node/disk-tank.raw,format=raw,if=none,id=xdisk-tank -device virtio-blk-pci,drive=xdisk-tank,serial=tank" "$PMM_CALLS"
  echo data > "$D/node/disk-osd.qcow2"
  cli_run down node >/dev/null
  : > "$PMM_CALLS"
  run cli_run up node
  [ "$status" -eq 0 ]
  # kept: not made again, attached again
  not grep -q "qemu-img create" "$PMM_CALLS"
  [ "$(cat "$D/node/disk-osd.qcow2")" = data ]
  grep -q -- "serial=osd .*serial=tank" "$PMM_CALLS"
  cli_run down node >/dev/null
  # a disk added to the resource is made at the next up; one taken out is not attached, and said
  machine "$_PMM_MACHINES_DIR/node" "$(printf 'image: deb\ndisks:\n  - {name: osd, size: 20G}\n  - {name: wal, size: 2G}')"
  : > "$PMM_CALLS"
  run cli_run up node
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx "qemu-img create -q -f qcow2 $D/node/disk-wal.qcow2 2G" "$PMM_CALLS"
  not grep -q "serial=tank" "$PMM_CALLS"
  [[ "$output" == *"disk-tank.raw is not in its disks: any more"* ]]
  # remove takes them with the machine
  run cli_run remove -y node
  [ "$status" -eq 0 ]
  [ ! -e "$D/node" ]
}

@test "disks: made at create too (pmm install's create, a blank machine's)" {
  machine "$_PMM_MACHINES_DIR/node" "$(printf 'image: deb\ndisks: [{name: osd, size: 8G}]')"
  machine "$_PMM_MACHINES_DIR/blank" "$(printf 'media: [%s]\ndisks: [{name: data, size: 4G}]' "$T/x.iso")"
  : > "$T/x.iso"
  load_machines
  run machine_make node local/node
  [ "$status" -eq 0 ]
  [ -f "$D/node/disk-osd.qcow2" ]
  run machine_make blank local/blank
  echo "$output"
  [ "$status" -eq 0 ]
  [ -f "$D/blank/disk-data.qcow2" ]
  not grep -q qemu-system "$PMM_CALLS"
}

@test "disks: validate the shape" {
  machine "$_PMM_MACHINES_DIR/ok" "$(printf 'image: deb\ndisks: [{name: osd-1, size: 20G}, {name: z_2, size: 512M, format: qcow2}]')"
  machine "$_PMM_MACHINES_DIR/map" "$(printf 'image: deb\ndisks: {osd: 20G}')"
  machine "$_PMM_MACHINES_DIR/bad" "$(printf 'image: deb\ndisks:\n  - 20G\n  - {size: 20G}\n  - {name: Osd, size: 20G}\n  - {name: a, size: 20}\n  - {name: b, size: 1G, format: vmdk}\n  - {name: c, size: 1G, bus: scsi}\n  - {name: d, size: 1G}\n  - {name: d, size: 2G}\n  - {name: abcdefghijklmnopqrstu, size: 1G}\n  - {name: e}')"
  load_machines
  run pmm_validate machine ok
  echo "$output"
  [ "$status" -eq 0 ]
  run pmm_validate machine map
  [[ "$output" == *"disks: is a list"* ]]
  run pmm_validate machine bad
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"disks: '20G' is not a map: {name, size, format}"* ]]
  [[ "$output" == *"disks: an entry has no name"* ]]
  [[ "$output" == *"disks: the name 'Osd'"* ]]
  [[ "$output" == *"disks: a's size '20' (40G, 512M)"* ]]
  [[ "$output" == *"disks: b's format 'vmdk' (qcow2 or raw)"* ]]
  [[ "$output" == *"disks: c's bus: is not a disk setting (name, size, format)"* ]]
  [[ "$output" == *"disks: d is named twice"* ]]
  [[ "$output" == *"disks: the name 'abcdefghijklmnopqrstu'"* ]]
  [[ "$output" == *"disks: e has no size"* ]]
}

@test "disks: show lists them, --json as objects; a tart machine takes neither disks: nor nested:" {
  machine "$_PMM_MACHINES_DIR/node" "$(printf 'image: deb\ndisks: [{name: osd, size: 20G}, {name: tank, size: 10G, format: raw}]')"
  load_machines
  run cli_run show node
  echo "$output"
  [[ "$output" == *$'\nDisks:\n  - osd  (20G, qcow2)\n  - tank  (10G, raw)'* ]]
  machine_make node local/node >/dev/null
  ANFS_JSON=true run cli_run show node
  [ "$(yq -p json -r '.disks[] | .name + " " + .size + " " + .format + " " + .file' <<< "$output" | paste -sd, -)" = "osd 20G qcow2 $D/node/disk-osd.qcow2,tank 10G raw $D/node/disk-tank.raw" ]
  fake_tart_build mac
  machine "$_PMM_MACHINES_DIR/m1" "$(printf 'image: mac\ndisks: [{name: osd, size: 20G}]')"
  machine "$_PMM_MACHINES_DIR/m2" "$(printf 'image: mac\nnested: true')"
  load_machines
  run cli_run up m1
  [ "$status" -ne 0 ]
  [[ "$output" == *"m1 is a tart machine: disks: is qemu's"* ]]
  run cli_run up m2
  [ "$status" -ne 0 ]
  [[ "$output" == *"m2 is a tart machine: nested: is qemu's"* ]]
}
