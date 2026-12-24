#!/usr/bin/env bats
# cloudinit.sh: a machine's user_data: (inline, a map, a file, user-data.yaml beside a
# machine.yml), its validation, and the NoCloud seed pmm writes at create and attaches at up;
# exec's argv (units/machines/09). qemu and ssh stubbed; bsdtar writes the seed for real.
load helper

setup() {
  setup_pmm
  mkdir -p "$HOME/.tart"
  fake_build deb                 # installed from an ISO: no seed
  fake_cloud_build cloud         # a cloud image's build
  fake_tart_build mac
  P="$T/work/t09"
  mkdir -p "$P"
}

teardown() {
  local f
  for f in "$PMM_STATE_HOME"/run/*/pid "$PMM_STATE_HOME"/run/*/*/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}

# A cloud image <name> (cloud_image:) with a build <key>, and its key pair
fake_cloud_build() {
  local name="$1" key="${2:-cccccccccccccccc}"
  fake_build "$name" "$key"
  printf 'distro: debian\narch: [arm64]\ncloud_image: {arm64: t-cloud}\n' > "$PMM_IMAGES_HOME/$name/image.yml"
  rm -f "$PMM_IMAGES_HOME/$name/preseed.cfg"
  echo "ssh-ed25519 AAAAC3Nz pmm-image-$name" > "$PMM_DATA_HOME/keys/$name/id_ed25519.pub"
  printf -- '- {id: t-cloud, url: https://x/c.qcow2, checksum: "sha256:%s"}\n' "$SHA" >> "$HOME/.config/anfs/isos.yml"
}

project() { printf '%s\n' "$1" > "$P/pmm.yml"; }
in_dir() { cd "$1" && load_machines; }
argv() { grep "^qemu-system" "$PMM_CALLS" | tail -n1; }
seed() { echo "$PMM_DATA_HOME/machines/t09/$1"; }

UD='    user_data: |
      #cloud-config
      users:
        - name: tester
          sudo: ALL=(ALL) NOPASSWD:ALL
          ssh_authorized_keys: [ssh-ed25519 AAAAtester tester]
      packages: [jq]
      write_files: [{path: /etc/t09, content: hi}]
      runcmd: [[touch, /var/tmp/t09]]
      mounts: [[tmpfs, /t09, tmpfs, "size=1m", "0", "0"]]'

@test "user_data: inline, a map, a path from the file's directory, user-data.yaml beside a machine.yml; none" {
  printf '#cloud-config\npackages: [git]\n' > "$P/ud.yaml"
  project "machines:
  a:
    image: cloud
$UD
  b:
    image: cloud
    user_data: {packages: [git], runcmd: [[true]]}
  c:
    image: cloud
    user_data: ud.yaml
  d:
    image: cloud"
  in_dir "$P"
  [ "$(mach_user_data_kind @/t09/a)" = inline ]
  [ "$(mach_user_data @/t09/a | head -n1)" = "#cloud-config" ]
  [ "$(mach_user_data @/t09/a | yq -r '.users[0].name')" = tester ]
  [ "$(mach_user_data_kind @/t09/b)" = map ]
  [ "$(mach_user_data @/t09/b | head -n1)" = "#cloud-config" ]
  [ "$(mach_user_data @/t09/b | yq -r '.packages[0]')" = git ]
  [ "$(mach_user_data_kind @/t09/c)" = "$(cd -P "$P" && pwd)/ud.yaml" ]
  [ "$(mach_user_data @/t09/c)" = "$(cat "$P/ud.yaml")" ]
  [ -z "$(mach_user_data_kind @/t09/d)" ]
  [ -z "$(mach_user_data @/t09/d)" ]
  # a source's machine.yml: a user-data.yaml beside it is its user_data, and user_data: wins
  machine "$PMM_MACHINES_HOME/web" "image: cloud"
  printf '#cloud-config\nruncmd: [[true]]\n' > "$PMM_MACHINES_HOME/web/user-data.yaml"
  load_machines
  [ "$(mach_user_data_kind local/web)" = "$PMM_MACHINES_HOME/web/user-data.yaml" ]
  printf 'image: cloud\nuser_data: {packages: [vim]}\n' > "$PMM_MACHINES_HOME/web/machine.yml"
  [ "$(mach_user_data_kind local/web)" = map ]
}

@test "validate: the header, YAML, the shapes cloud-init takes; an unknown key is a warning; a file that is not there" {
  project "machines:
  ok:
    image: cloud
$UD
  noheader:
    image: cloud
    user_data: |
      packages: [git]
  badyaml:
    image: cloud
    user_data: |
      #cloud-config
      packages: [git
  shapes:
    image: cloud
    user_data: |
      #cloud-config
      packages: git
      users: [{groups: x}]
      write_files: [{content: x}]
      runcmd: {a: b}
  unknown:
    image: cloud
    user_data: |
      #cloud-config
      frobnicate: true
      system_info: {default_user: {name: x}}
  missing:
    image: cloud
    user_data: nope.yaml
  scalar:
    image: cloud
    user_data: [1, 2]"
  in_dir "$P"
  run pmm_validate machine ok
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok ok"* ]]
  run pmm_validate machine noheader
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data is not a #cloud-config document: its first line is #cloud-config"* ]]
  run pmm_validate machine badyaml
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data does not parse as YAML"* ]]
  run pmm_validate machine shapes
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"packages: is a list"* ]]
  [[ "$output" == *"runcmd: is a list"* ]]
  [[ "$output" == *"users: an entry that is a map has a name:"* ]]
  [[ "$output" == *"write_files: each entry is a map with a path:"* ]]
  run pmm_validate machine unknown
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\twarn\t'"user_data: frobnicate: is not a key pmm knows cloud-init by; it is passed on as it is"* ]]
  [[ "$output" == *$'\twarn\t'"user_data: system_info: is deprecated in user-data"* ]]
  run pmm_validate machine missing
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data: "*"/nope.yaml is not there"* ]]
  run pmm_validate machine scalar
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data: is a #cloud-config document: a string"* ]]
}

@test "validate: user_data on an image installed from an ISO, on a tart machine is refused" {
  project "machines:
  iso:
    image: deb
    user_data: {packages: [git]}
  mac:
    image: mac
    user_data: {packages: [git]}"
  in_dir "$P"
  run pmm_validate machine iso
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data: deb installs from an ISO and has no seeded first boot"* ]]
  run pmm_validate machine mac
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data: is not applied on a tart (macOS) machine yet"* ]]
  run cli_run up iso
  [ "$status" -ne 0 ]
  not grep -q qemu-system "$PMM_CALLS"
}

@test "the seed: written at create, instance-id the machine and its build, pmm's login added to user_data, DHCP everywhere, a CIDATA volume" {
  real=$(type -ap bsdtar | grep -v /stubs/ | head -n1)
  [ -n "$real" ] || skip "no bsdtar"
  project "machines:
  box:
    image: cloud
$UD"
  in_dir "$P"
  run cli_run up box
  echo "$output"
  [ "$status" -eq 0 ]
  d=$(seed box)
  [ "$(yq -r '.["instance-id"]' "$d/seed/meta-data")" = box.t09-cccccccccccccccc ]
  [ "$(yq -r '.["local-hostname"]' "$d/seed/meta-data")" = box ]
  [ "$(state_get t09/box .seed)" = box.t09-cccccccccccccccc ]
  u="$d/seed/user-data"
  [ "$(head -n1 "$u")" = "#cloud-config" ]
  # pmm's login is the first user: sudo, no password, the image's key; system_info is not used
  [ "$(yq -r '.users[0].name' "$u")" = pmm ]
  [ "$(yq -r '.users[0].sudo' "$u")" = "ALL=(ALL) NOPASSWD:ALL" ]
  [ "$(yq -r '.users[0].lock_passwd' "$u")" = true ]
  [ "$(yq -r '.users[0].ssh_authorized_keys | join(",")' "$u")" = "ssh-ed25519 AAAAC3Nz pmm-image-cloud" ]
  [ "$(yq -r '.users[1].name' "$u")" = tester ]
  [ "$(yq -r '.users[1].ssh_authorized_keys[0]' "$u")" = "ssh-ed25519 AAAAtester tester" ]
  [ "$(yq -r 'has("system_info") or has("ssh_authorized_keys")' "$u")" = false ]
  [ "$(yq -r '.packages[0]' "$u")" = jq ]
  [ "$(yq -r '.write_files[0].path' "$u")" = /etc/t09 ]
  [ "$(yq -r '.runcmd[0][0]' "$u")" = touch ]
  [ "$(yq -r '.mounts[0][1]' "$u")" = /t09 ]
  [ "$(yq -r '.ethernets.pmm.match.name' "$d/seed/network-config")" = 'e*' ]
  [ "$(yq -r '.ethernets.pmm.dhcp4' "$d/seed/network-config")" = true ]
  # the volume: ISO 9660, labelled CIDATA (NoCloud's label), the three files by their names
  [ "$(dd if="$d/seed.iso" bs=1 skip=$((16 * 2048 + 40)) count=6 2>/dev/null)" = CIDATA ]
  [ "$("$real" -tf "$d/seed.iso" | grep -v '^\.$' | sed 's|^\./||' | sort | paste -sd' ' -)" = "meta-data network-config user-data" ]
  # attached at up, read-only, after the disk; up waits for cloud-init's first boot
  [[ "$(argv)" == *"-drive file=$d/seed.iso,format=raw,if=virtio,readonly=on"* ]]
  # the disk boots first wherever its PCI address is: a cloud image boots by its removable path
  [[ "$(argv)" == *"-drive file=$d/disk.qcow2,format=qcow2,if=none,id=disk0 "*"-device virtio-blk-pci,drive=disk0,bootindex=0"* ]]
  grep -q "ssh timeout .* cloud-init status --wait" "$PMM_CALLS"
}

@test "the seed: user: is the account it makes; a machine with no user_data still gets pmm's login; one from an ISO gets no seed" {
  project "machines:
  plain:
    image: cloud
  admin:
    image: cloud
    user: admin
  iso:
    image: deb"
  in_dir "$P"
  cli_run up plain admin iso >/dev/null
  [ "$(yq -r '.users[0].name' "$(seed plain)/seed/user-data")" = pmm ]
  [ "$(yq -r '.users | length' "$(seed plain)/seed/user-data")" = 1 ]
  [ "$(yq -r '.users[0].name' "$(seed admin)/seed/user-data")" = admin ]
  [ ! -e "$(seed iso)/seed.iso" ]
  [ -z "$(state_get t09/iso .seed)" ]
  grep "^qemu-system" "$PMM_CALLS" | grep "machines/t09/iso/disk" | not grep -q seed.iso
}

@test "reset: a snapshot's disk boots with the recorded instance (the seed made again); onto the build, a fresh disk and a seed with the new build's id" {
  project "machines:
  box:
    image: cloud
$UD"
  in_dir "$P"
  cli_run up box >/dev/null
  d=$(seed box)
  cli_run "snapshot create" box s1 >/dev/null
  cli_run down box >/dev/null
  cli_run reset -y box s1 >/dev/null
  # snapshot.sh copies back the disk and the record: the seed is not among them, and up makes it
  # again from the record's instance-id
  [ ! -e "$d/seed.iso" ]
  : > "$PMM_CALLS"
  cli_run up box >/dev/null
  [ -f "$d/seed.iso" ]
  [ "$(yq -r '.["instance-id"]' "$d/seed/meta-data")" = box.t09-cccccccccccccccc ]
  [[ "$(argv)" == *"file=$d/seed.iso"* ]]
  cli_run down box >/dev/null
  # a new build: reset onto it is a new instance, so user_data runs again
  fake_cloud_build cloud dddddddddddddddd
  cli_run reset -y box >/dev/null
  [ "$(state_get t09/box .seed)" = box.t09-dddddddddddddddd ]
  [ "$(yq -r '.["instance-id"]' "$d/seed/meta-data")" = box.t09-dddddddddddddddd ]
  # changed user_data reaches the seed at the next create, not before
  sed -i.bak 's/packages: \[jq\]/packages: [vim]/' "$P/pmm.yml"
  cli_run up box >/dev/null
  [ "$(yq -r '.packages[0]' "$d/seed/user-data")" = jq ]
  cli_run down box >/dev/null
  cli_run reset -y box >/dev/null
  [ "$(yq -r '.packages[0]' "$d/seed/user-data")" = vim ]
}

@test "seed_user_data: an empty document is pmm's login only; default goes; top-level keys and its own entry are pmm's user's" {
  out=$(printf '' | seed_user_data pmm "k1")
  [ "$(head -n1 <<< "$out")" = "#cloud-config" ]
  [ "$(yq -r '[.users[].name] | join(",")' <<< "$out")" = pmm ]
  [ "$(yq -r '.users[0].ssh_authorized_keys | join(",")' <<< "$out")" = k1 ]
  out=$(printf '#cloud-config\nusers: [default, bob, {name: pmm, groups: [docker], ssh_authorized_keys: [own]}]\nssh_authorized_keys: [top]\n' | seed_user_data pmm $'k1\nk2')
  [ "$(yq -r '[.users[] | .name // .] | join(",")' <<< "$out")" = pmm,bob ]
  [ "$(yq -r '.users[0].ssh_authorized_keys | join(",")' <<< "$out")" = own,top,k1,k2 ]
  [ "$(yq -r '.users[0].groups[0]' <<< "$out")" = docker ]
  [ "$(yq -r '.users[0].sudo' <<< "$out")" = "ALL=(ALL) NOPASSWD:ALL" ]
  [ "$(yq -r 'has("ssh_authorized_keys")' <<< "$out")" = false ]
  [ "$(seed_hostname "t09/Web_1")" = web-1 ]
}

@test "volumes: the seed gives pmm's user the host user's uid (and gid), so it writes them; none without volumes (anfs-i7hy)" {
  mkdir -p "$P/work"
  project "machines:
  vols:
    image: cloud
    volumes: [./work:/workspace]
  novols:
    image: cloud"
  in_dir "$P"
  cli_run up vols novols >/dev/null
  u="$(seed vols)/seed/user-data"
  [ "$(yq -r '.users[0].uid' "$u")" = "$(id -u)" ]
  [ "$(yq -r '.users[0].uid | tag' "$u")" = '!!int' ]
  [ "$(yq -r '.bootcmd[0][0:3] | join(" ")' "$u")" = "cloud-init-per instance pmm-volume-ids" ]
  [ "$(yq -r '.bootcmd[0][7:] | join(" ")' "$u")" = "pmm $(id -u) $(id -g)" ]
  u="$(seed novols)/seed/user-data"
  [ "$(yq -r '.users[0] | has("uid")' "$u")" = false ]
  [ "$(yq -r 'has("bootcmd")' "$u")" = false ]
}

@test "seed_user_data: ids: users: uid, a once-per-instance bootcmd before the document's; the document's own uid: wins" {
  out=$(printf '#cloud-config\nbootcmd: [[echo, hi]]\n' | seed_user_data pmm k1 501:20)
  [ "$(yq -r '.users[0].uid' <<< "$out")" = 501 ]
  [ "$(yq -r '.bootcmd | length' <<< "$out")" = 2 ]
  [ "$(yq -r '.bootcmd[0][6:] | join(" ")' <<< "$out")" = "pmm-volume-ids pmm 501 20" ]
  [ "$(yq -r '.bootcmd[1][0]' <<< "$out")" = echo ]
  out=$(printf '#cloud-config\nusers: [{name: pmm, uid: 7}]\n' | seed_user_data pmm k1 501:20)
  [ "$(yq -r '.users[0].uid' <<< "$out")" = 7 ]
  [ "$(yq -r 'has("bootcmd")' <<< "$out")" = false ]
}

@test "the bootcmd: usermod to a free uid, groupmod to a free gid; a uid or gid the guest has is left (anfs-i7hy)" {
  local b="$T/guest-bin" log="$T/guest.log"
  mkdir -p "$b"
  # a guest: pmm is 1000:1000; uid 777 is bob's; gid 20 is dialout
  cat > "$b/id" <<'S'
#!/bin/sh
case "$1" in -u) echo 1000 ;; -g) echo 1000 ;; -gn) echo pmm ;; esac
S
  cat > "$b/getent" <<'S'
#!/bin/sh
case "$1 $2" in
  "passwd pmm") echo "pmm:x:1000:1000::/home/pmm:/bin/bash" ;;
  "passwd 777") echo "bob:x:777:777::/home/bob:/bin/bash" ;;
  "group 20") echo "dialout:x:20:" ;;
  *) exit 2 ;;
esac
S
  for c in usermod groupmod find; do printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$c" "$log" > "$b/$c"; done
  chmod +x "$b"/*
  PATH="$b:$PATH" sh -c "$SEED_UID_SH" _ pmm 501 20
  [ "$(cat "$log")" = "usermod -u 501 pmm" ]
  : > "$log"
  PATH="$b:$PATH" sh -c "$SEED_UID_SH" _ pmm 501 501
  [ "$(head -n2 "$log")" = $'usermod -u 501 pmm\ngroupmod -g 501 pmm' ]
  grep -q '^find /home/pmm -xdev -gid 1000 -exec chgrp -h 501' "$log"
  : > "$log"
  run env PATH="$b:$PATH" sh -c "$SEED_UID_SH" _ pmm 777 20
  [ "$status" -eq 0 ]
  [[ "$output" == *"uid 777 belongs to bob in this guest: pmm keeps uid 1000"* ]]
  [ ! -s "$log" ]
}
