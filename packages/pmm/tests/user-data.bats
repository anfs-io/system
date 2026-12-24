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

@test "validate: user_data on an image installed from an ISO is refused; on a tart machine the keys pmm does not apply there are warned about" {
  project "machines:
  iso:
    image: deb
    user_data: {packages: [git]}
  mac:
    image: mac
    user_data: {packages: [git], users: [owner], mounts: [[a, b]], bootcmd: [x]}"
  in_dir "$P"
  run pmm_validate machine iso
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"user_data: deb installs from an ISO and has no seeded first boot"* ]]
  run pmm_validate machine mac
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"warn"*"user_data: bootcmd: is not applied on a tart (macOS) machine (pmm applies users, ssh_authorized_keys, write_files, packages, runcmd"* ]]
  [[ "$output" == *"user_data: mounts: is not applied on a tart"* ]]
  [[ "$output" != *"packages: is not applied"* && "$output" != *"users: is not applied"* ]]
  run cli_run up iso
  [ "$status" -ne 0 ]
  not grep -q qemu-system "$PMM_CALLS"
}

# The macOS half (anfs-qcky): the script a tart machine's first up runs as root, run here with
# macOS's account tools stubbed: users made (an admin, its password), joined to ssh, keys for pmm's
# login, files, Homebrew missing, runcmd in order
@test "tart: the user_data script: users, pmm's login's keys, write_files, packages with the guest's Homebrew or none, runcmd; it runs under sh" {
  local G="$T/guest" stubs="$T/macos"
  mkdir -p "$G" "$stubs"
  for c in sysadminctl dseditgroup createhomedir visudo chown; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$c" "$G" > "$stubs/$c"
  done
  # id: a user is there once sysadminctl made it; dscl: its home under the test's directory
  printf '#!/bin/sh\ngrep -q "sysadminctl -addUser $1 " "%s/calls" 2>/dev/null\n' "$G" > "$stubs/id"
  printf '#!/bin/sh\nmkdir -p "%s/Users/${3##*/}"; echo "NFSHomeDirectory: %s/Users/${3##*/}"\n' "$G" "$G" > "$stubs/dscl"
  chmod +x "$stubs"/*
  doc="#cloud-config
users:
  - default
  - name: owner
    groups: [admin, staff]
    plain_text_passwd: owner
    ssh_authorized_keys: [ssh-ed25519 AAAAown owner]
  - other
ssh_authorized_keys: [ssh-ed25519 AAAAtop top]
write_files:
  - {path: $G/etc/gitconfig, content: \"[safe]\\n\", owner: 'root:root', permissions: '0600'}
  - {path: $G/etc/b64, encoding: b64, content: aGkK}
  - {path: $G/etc/z, encoding: gz, content: x}
packages: [jq, [git, 2.0]]
runcmd:
  - echo one > $G/run1
  - [sh, -c, 'echo \"it''s two\" > $G/run2']
bootcmd: [x]"
  script=$(tart_user_data_script owner "ssh-ed25519 AAAApmm pmm-image-mac" <<< "$doc")
  echo "$script" | tail -n 12
  sh -n <<< "$script"
  # never the host's Homebrew, sudo or account tools: the stubs, then the system's plain tools
  printf '#!/bin/sh\necho "brew $*" >> "%s/calls"\n' "$G" > "$stubs/brew"
  printf '#!/bin/sh\necho "sudo $*" >> "%s/calls"\n' "$G" > "$stubs/sudo"
  printf '#!/bin/sh\necho brewer\n' > "$stubs/stat"
  chmod +x "$stubs"/*
  for c in sudo brew stat sysadminctl dseditgroup dscl visudo chown id createhomedir; do
    [ "$(PATH="$stubs:/usr/bin:/bin" command -v "$c")" = "$stubs/$c" ]
  done
  run env PATH="$stubs:/usr/bin:/bin" UD_BREWS=/nonexistent sh <<< "$script"
  echo "$output"
  [ "$status" -eq 0 ]
  grep -q "sysadminctl -addUser owner -fullName owner -shell /bin/zsh -password owner -admin" "$G/calls"
  grep -q "sysadminctl -addUser other -fullName other -shell /bin/zsh -password .* *$" "$G/calls"
  not grep -q "sysadminctl -addUser other .*-admin" "$G/calls"
  not grep -q "addUser default" "$G/calls"
  grep -q "dseditgroup -o edit -a owner -t user com.apple.access_ssh" "$G/calls"
  [[ "$output" == *"user owner: made, an admin"* && "$output" == *"user other: made"* ]]
  # pmm's login (owner): its own key, the document's top-level ones, the image's; other has none
  [ "$(cat "$G/Users/owner/.ssh/authorized_keys")" = "$(printf 'ssh-ed25519 AAAAown owner\nssh-ed25519 AAAAtop top\nssh-ed25519 AAAApmm pmm-image-mac')" ]
  [ ! -e "$G/Users/other/.ssh/authorized_keys" ]
  [ "$(cat "$G/etc/gitconfig")" = "[safe]" ]
  grep -q "chown root:wheel $G/etc/gitconfig" "$G/calls"
  [ "$(cat "$G/etc/b64")" = hi ]
  [[ "$output" == *"write_files: $G/etc/z: encoding gz is not applied on macOS; skipped"* ]]
  [ ! -e "$G/etc/z" ]
  grep -qx "sudo -H -u brewer $stubs/brew install jq git" "$G/calls"
  not grep -q "^brew " "$G/calls"
  rm "$stubs/brew"
  run env PATH="$stubs:/usr/bin:/bin" UD_BREWS=/nonexistent sh <<< "$(tart_user_data_script owner "" <<< "#cloud-config
packages: [jq]")"
  [[ "$output" == *"packages: no Homebrew in the guest; skipped: jq"* ]]
  [ "$(cat "$G/run1")" = one ] && [ "$(cat "$G/run2")" = "it's two" ]
  [ "$(tart_user_data_login <<< "$doc")" = owner ]
  [ "$(tart_user_data_skipped <<< "$doc")" = bootcmd ]
  # a failing runcmd is said, the rest run, and the script fails
  run env PATH="$stubs:/usr/bin:/bin" UD_BREWS=/nonexistent sh <<< "$(tart_user_data_script owner "" <<< "#cloud-config
runcmd: [[sh, -c, 'exit 3'], [touch, $G/after]]")"
  [ "$status" -eq 1 ]
  [[ "$output" == *"runcmd: 1: exit 3"* ]]
  [ -f "$G/after" ]
}

@test "tart: user_data runs at the first up, as the stock account's root; pmm's login is the first of users: then; not again, nor after a snapshot's reset; again after a reset onto the build" {
  project "machines:
  mac:
    image: mac
    user_data: {users: [{name: tester, groups: admin}], bootcmd: [x]}"
  in_dir "$P"
  cli_run up mac >/dev/null
  run cli_run down mac
  [ "$(state_get t09/mac .user_data)" = applied ]
  [ "$(state_get t09/mac .user)" = tester ]
  [ "$(grep -c 'sudo -A sh -s' "$PMM_CALLS")" = 1 ]
  : > "$PMM_CALLS"
  run cli_run up mac
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ssh tester@"* ]]
  not grep -q 'sudo -A sh -s' "$PMM_CALLS"
  cli_run down mac >/dev/null
  cli_run "snapshot create" t09/mac s1 >/dev/null
  cli_run reset -y t09/mac s1 >/dev/null
  : > "$PMM_CALLS"
  cli_run up mac >/dev/null
  not grep -q 'sudo -A sh -s' "$PMM_CALLS"
  cli_run down mac >/dev/null
  cli_run reset -y t09/mac >/dev/null
  [ "$(state_get t09/mac .user_data)" = pending ]
  [ "$(state_get t09/mac .user)" = owner ]
  : > "$PMM_CALLS"
  run cli_run up mac
  echo "$output"
  [[ "$output" == *"Applying t09/mac's user_data (macOS: users, ssh_authorized_keys, write_files, packages, runcmd); skipped: bootcmd"* ]]
  # it waits for the image's user (tester is not there yet), then logs in as tester
  grep -q 'ssh true' "$PMM_CALLS"
  [ "$(grep -c 'sudo -A sh -s' "$PMM_CALLS")" = 1 ]
  [ "$(cat "$(run_dir t09/mac)/user")" = tester ]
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
