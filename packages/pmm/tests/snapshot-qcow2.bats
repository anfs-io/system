#!/usr/bin/env bats
# snapshot.sh on real qcow2 disks: snapshots are layers (qcow2 copy-on-write), never copies.
# The machine is made with the stubs, then its build and disk are replaced with small real ones
# and qemu-img is the real one (qemu-io writes and checks the data); nothing boots. Skipped when
# qemu-img or qemu-io is not installed.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pmm/tests/snapshot-qcow2.bats </dev/null
load helper

setup() {
  setup_pmm
  local q io
  q=$(type -ap qemu-img | grep -v "/tests/stubs/" | head -n 1 || true)
  io=$(type -ap qemu-io | head -n 1 || true)
  [[ -n "$q" && -n "$io" ]] || skip "qemu-img and qemu-io are not installed"
  fake_build deb
  KEY=aaaaaaaaaaaaaaaa
  BASE="$PMM_DATA_HOME/images/deb/arm64/$KEY.qcow2"
  cli_call run deb --name web1 --no-start >/dev/null
  REAL="$BATS_TEST_TMPDIR/real"
  mkdir -p "$REAL"
  ln -s "$q" "$REAL/qemu-img"
  ln -s "$io" "$REAL/qemu-io"
  export PATH="$REAL:$PATH"
  DISK="$PMM_DATA_HOME/machines/web1/disk.qcow2"
  rm -f "$BASE" "$DISK"
  qemu-img create -q -f qcow2 "$BASE" 4M
  qemu-io -f qcow2 -c 'write -q -P 0x01 0 256k' "$BASE" >/dev/null
  qemu-img create -q -f qcow2 -b "$BASE" -F qcow2 "$DISK"
}

# put <file> <pattern> <offset>: 64k of the pattern written there through the chain
put() { qemu-io -f qcow2 -c "write -q -P $2 $3 64k" "$1" >/dev/null; }
# has <file> <pattern> <offset>: what is read there through the chain is the pattern
has() {
  local out
  out=$(qemu-io -f qcow2 -c "read -q -P $2 $3 64k" "$1" 2>&1)
  [[ "$out" != *"failed"* && "$out" != *"rror"* ]] || { echo "$1 at $3: $out"; return 1; }
}
inode() { stat -f %i "$1" 2>/dev/null || stat -c %i "$1"; }
layers() { ls "$PMM_DATA_HOME/snapshots/web1/.layers" 2>/dev/null | grep -c 'qcow2$' || true; }
chain_ok() { qemu-img check -q "$1" && qemu-img info --backing-chain "$1" >/dev/null; }

@test "create freezes the disk as a layer (moved, not copied); the machine goes on over it" {
  put "$DISK" 0xaa 0
  before=$(inode "$DISK")
  run cli_call "snapshot create" web1 s1
  [ "$status" -eq 0 ]
  [[ "$output" == "Saved snapshot s1 of web1 (pmm reset web1 s1)" ]]
  [ "$(inode "$(readlink -f "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")")" = "$before" ]
  # the new disk is empty: what it has is the layer's
  [ "$(readlink -f "$(qemu-img info --output=json "$DISK" | yq -p json -r '.["backing-filename"]')")" = "$(readlink -f "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")" ]
  has "$DISK" 0xaa 0
  has "$DISK" 0x01 64k
  chain_ok "$DISK"
  ANFS_JSON=true run cli_call "snapshot list" web1
  [ "$(yq -p json -r '.[] | .name + " " + .build' <<< "$output")" = "s1 $KEY" ]
}

@test "a chain: each snapshot keeps its data; reset to one is a new overlay, instant, the later writes gone" {
  put "$DISK" 0xaa 0
  cli_call "snapshot create" web1 s1 >/dev/null
  put "$DISK" 0xbb 0
  cli_call "snapshot create" web1 s2 >/dev/null
  put "$DISK" 0xcc 0
  has "$DISK" 0xcc 0
  # the second layer stands on the first
  l2=$(readlink -f "$PMM_DATA_HOME/snapshots/web1/s2/disk.qcow2")
  [ "$(readlink -f "$(qemu-img info --output=json "$l2" | yq -p json -r '.["backing-filename"]')")" = "$(readlink -f "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")" ]
  has "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2" 0xaa 0
  has "$PMM_DATA_HOME/snapshots/web1/s2/disk.qcow2" 0xbb 0
  run cli_call reset -y web1 s1
  [ "$status" -eq 0 ]
  [ "$output" = "Reset web1 to s1" ]
  has "$DISK" 0xaa 0
  [ "$(stat -f %z "$DISK" 2>/dev/null || stat -c %s "$DISK")" -lt 1000000 ]
  chain_ok "$DISK"
  # s2 is untouched, and so is its layer
  has "$PMM_DATA_HOME/snapshots/web1/s2/disk.qcow2" 0xbb 0
  # the disk at the reset (0xcc) stood on s2's layer and is gone; s2's is kept
  [ "$(layers)" = 2 ]
  run cli_call reset -y web1 s2
  has "$DISK" 0xbb 0
}

@test "remove never breaks a chain: a layer another snapshot or the disk stands on is kept, the rest go" {
  put "$DISK" 0xaa 0
  cli_call "snapshot create" web1 s1 >/dev/null
  put "$DISK" 0xbb 64k
  cli_call "snapshot create" web1 s2 >/dev/null
  put "$DISK" 0xcc 128k
  # s1 is under s2 and under the disk: its link goes, its layer stays, s2 reads whole
  run cli_call "snapshot remove" -y web1 s1
  [ "$status" -eq 0 ]
  [ "$output" = "Removed snapshot s1 of web1" ]
  [ "$(mach_snapshots web1)" = s2 ]
  [ "$(layers)" = 2 ]
  has "$PMM_DATA_HOME/snapshots/web1/s2/disk.qcow2" 0xaa 0
  has "$PMM_DATA_HOME/snapshots/web1/s2/disk.qcow2" 0xbb 64k
  chain_ok "$PMM_DATA_HOME/snapshots/web1/s2/disk.qcow2"
  has "$DISK" 0xcc 128k
  has "$DISK" 0xaa 0
  chain_ok "$DISK"
  # reset onto s2, then remove it: the disk still stands on both layers
  cli_call reset -y web1 s2 >/dev/null
  cli_call "snapshot remove" -y web1 s2 >/dev/null
  [ "$(layers)" = 2 ]
  has "$DISK" 0xbb 64k
  chain_ok "$DISK"
  # reset without a snapshot is the image's build again, and the layers go
  run cli_call reset -y web1
  [ "$status" -eq 0 ]
  [ ! -e "$PMM_DATA_HOME/snapshots/web1" ]
}

@test "replacing a snapshot of the same name: the new one, the old layer gone when nothing stands on it" {
  put "$DISK" 0xaa 0
  cli_call "snapshot create" web1 s1 >/dev/null
  cli_call reset -y web1 >/dev/null
  put "$DISK" 0xbb 0
  cli_call "snapshot create" -y web1 s1 >/dev/null
  [ "$(layers)" = 1 ]
  has "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2" 0xbb 0
}

@test "a snapshot from before 0.8 (a full copy): listed, reset to, made a layer by moving it" {
  put "$DISK" 0xaa 0
  s="$PMM_DATA_HOME/snapshots/web1/old"
  mkdir -p "$s"
  cp "$DISK" "$PMM_DATA_HOME/machines/web1/state.yml" "$s/"
  cp "$PMM_DATA_HOME/machines/web1/efivars.fd" "$s/"
  before=$(inode "$s/disk.qcow2")
  [ "$(mach_snapshots web1)" = old ]
  put "$DISK" 0xbb 0
  run cli_call reset -y web1 old
  [ "$status" -eq 0 ]
  [ -L "$s/disk.qcow2" ]
  [ "$(inode "$(readlink -f "$s/disk.qcow2")")" = "$before" ]
  has "$DISK" 0xaa 0
  chain_ok "$DISK"
  # and a new one on top of it
  put "$DISK" 0xcc 0
  cli_call "snapshot create" web1 new >/dev/null
  [ "$(mach_snapshots web1 | xargs)" = "new old" ]
  has "$PMM_DATA_HOME/snapshots/web1/new/disk.qcow2" 0xcc 0
  cli_call "snapshot remove" -y web1 old >/dev/null
  has "$PMM_DATA_HOME/snapshots/web1/new/disk.qcow2" 0x01 64k
  chain_ok "$PMM_DATA_HOME/snapshots/web1/new/disk.qcow2"
}

@test "a rename (a project's adoption) moves the layers; the disk is pointed at its layer's new path" {
  put "$DISK" 0xaa 0
  cli_call "snapshot create" web1 s1 >/dev/null
  put "$DISK" 0xbb 64k
  cli_call "snapshot create" web1 s2 >/dev/null
  mach_rename web1 app/web1
  D2="$PMM_DATA_HOME/machines/app/web1/disk.qcow2"
  [ ! -e "$PMM_DATA_HOME/snapshots/web1" ]
  [ "$(mach_snapshots app/web1 | xargs)" = "s1 s2" ]
  has "$D2" 0xaa 0
  has "$D2" 0xbb 64k
  chain_ok "$D2"
  has "$PMM_DATA_HOME/snapshots/app/web1/s2/disk.qcow2" 0xaa 0
  run cli_call reset -y app/web1 s1
  [ "$status" -eq 0 ]
  has "$D2" 0xaa 0
  chain_ok "$D2"
}

# disks <yaml list>: web1's extra disks (disks:, in its record: it was run), made with the real
# qemu-img
disks() {
  V="$1" yq -i '.settings.disks = (strenv(V) | from_yaml)' "$(state_file web1)"
  mach_disks_ensure web1 -/web1
}
putr() { qemu-io -f raw -c "write -q -P $2 $3 64k" "$1" >/dev/null; }
hasr() {
  local out
  out=$(qemu-io -f raw -c "read -q -P $2 $3 64k" "$1" 2>&1)
  [[ "$out" != *"failed"* && "$out" != *"rror"* ]] || { echo "$1 at $3: $out"; return 1; }
}

@test "extra disks are in the snapshot: a qcow2 one a layer beside the disk's, a raw one a copy; reset brings both back" {
  disks '[{name: osd, size: 4M}, {name: tank, size: 1M, format: raw}]'
  X="$PMM_DATA_HOME/machines/web1/disk-osd.qcow2" R="$PMM_DATA_HOME/machines/web1/disk-tank.raw"
  [ -f "$X" ]
  [ -f "$R" ]
  put "$DISK" 0xaa 0; put "$X" 0xa1 0; putr "$R" 0xa2 0
  before=$(inode "$X")
  run cli_call "snapshot create" web1 s1
  [ "$status" -eq 0 ]
  ld="$PMM_DATA_HOME/snapshots/web1/.layers"
  id=$(basename "$(readlink "$PMM_DATA_HOME/snapshots/web1/s1/disk.qcow2")" .qcow2)
  # the osd disk was moved (not copied) to the layer of the same id; the machine goes on over it
  [ "$(inode "$ld/$id+osd.qcow2")" = "$before" ]
  [ "$(readlink -f "$(qemu-img info --output=json "$X" | yq -p json -r '.["backing-filename"]')")" = "$(readlink -f "$ld/$id+osd.qcow2")" ]
  has "$X" 0xa1 0
  chain_ok "$X"
  hasr "$PMM_DATA_HOME/snapshots/web1/s1/disk-tank.raw" 0xa2 0
  # later writes, then a second snapshot over the first
  put "$X" 0xb1 0; putr "$R" 0xb2 0
  cli_call "snapshot create" web1 s2 >/dev/null
  put "$X" 0xc1 0; putr "$R" 0xc2 0
  run cli_call reset -y web1 s1
  [ "$status" -eq 0 ]
  has "$X" 0xa1 0
  hasr "$R" 0xa2 0
  chain_ok "$X"
  run cli_call reset -y web1 s2
  has "$X" 0xb1 0
  hasr "$R" 0xb2 0
  # s1 removed: its layers stay while s2 stands on them, and s2 reads whole
  cli_call "snapshot remove" -y web1 s1 >/dev/null
  [ -f "$ld/$id+osd.qcow2" ]
  has "$X" 0xb1 0
  chain_ok "$X"
  # a reset onto the build: the extra disks are new and empty, and every layer is gone
  cli_call "snapshot remove" -y web1 s2 >/dev/null
  run cli_call reset -y web1
  [ "$status" -eq 0 ]
  [ ! -e "$PMM_DATA_HOME/snapshots/web1" ]
  [ -f "$X" ]
  [ -f "$R" ]
  [ -z "$(qemu-img info --output=json "$X" | yq -p json -r '.["backing-filename"] // ""')" ]
  not has "$X" 0xb1 0
}

@test "an extra disk added after a snapshot stands on nothing; a reset to that snapshot makes it new at the next up" {
  put "$DISK" 0xaa 0
  cli_call "snapshot create" web1 s1 >/dev/null
  disks '[{name: osd, size: 4M}]'
  X="$PMM_DATA_HOME/machines/web1/disk-osd.qcow2"
  put "$X" 0xa1 0
  cli_call "snapshot create" web1 s2 >/dev/null
  chain_ok "$X"
  has "$X" 0xa1 0
  cli_call reset -y web1 s1 >/dev/null
  [ ! -e "$X" ]
  # s1's record is from before disks: (a run machine's settings are in it): said again
  disks '[{name: osd, size: 4M}]'
  [ -f "$X" ]
  not has "$X" 0xa1 0
}

@test "a rename moves the extra disks' layers too; each is pointed at its new place" {
  disks '[{name: osd, size: 4M}]'
  X="$PMM_DATA_HOME/machines/web1/disk-osd.qcow2"
  put "$X" 0xa1 0
  cli_call "snapshot create" web1 s1 >/dev/null
  put "$X" 0xb1 64k
  cli_call "snapshot create" web1 s2 >/dev/null
  mach_rename web1 app/web1
  X2="$PMM_DATA_HOME/machines/app/web1/disk-osd.qcow2"
  has "$X2" 0xa1 0
  has "$X2" 0xb1 64k
  chain_ok "$X2"
  run cli_call reset -y app/web1 s1
  [ "$status" -eq 0 ]
  has "$X2" 0xa1 0
  chain_ok "$X2"
}
