#!/usr/bin/env bats
# A root image from a distro's cloud image (image.yml cloud_image:, units/machines/09): validate,
# the build key, image show, the build (a copy of the cloud image, booted with a seed, its key
# taken out at the end), image test's seed; core's images. qemu and ssh stubbed.
load helper

setup() {
  setup_images
  mkdir -p "$ANFS_CACHE_ISOS_HOME"
  # the cloud image, already in the store and verified (its recorded sum newer than the file)
  echo cloud > "$ANFS_CACHE_ISOS_HOME/c.qcow2"
  sleep 1; echo "$SHA" > "$ANFS_CACHE_ISOS_HOME/c.qcow2.sha256"
  printf -- '- {id: t-cloud, url: https://x/c.qcow2, checksum: "sha256:%s"}\n' "$SHA" >> "$HOME/.config/anfs/isos.yml"
  mkdir -p "$_PMM_IMAGES_DIR/c"
  cloud_yml > "$_PMM_IMAGES_DIR/c/image.yml"
  wait_ssh() { return 0; }
}

cloud_yml() { printf 'distro: debian\narch: [arm64]\ncloud_image: {arm64: t-cloud}\n%s\n' "${1:-}"; }

@test "validate: a cloud image needs no answer file; its id is pinned; not with iso:; an answer file and vars: are warned about" {
  load_images
  run pmm_validate image c
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/c"$'\timage\tok\t'* ]]
  [ -z "$(img_answer_file local/c || true)" ]
  img_cloud local/c
  [ "$(img_cloud_id local/c arm64)" = t-cloud ]
  cloud_yml 'iso: {arm64: t-arm64}' > "$_PMM_IMAGES_DIR/c/image.yml"
  run pmm_validate image c
  [ "$status" -ne 0 ]
  [[ "$output" == *"iso: and cloud_image: are two kinds of root: one of them"* ]]
  printf 'distro: debian\narch: [arm64, amd64]\ncloud_image: {arm64: t-cloud, amd64: nosuch}\nvars: {X: 1}\n' > "$_PMM_IMAGES_DIR/c/image.yml"
  echo x > "$_PMM_IMAGES_DIR/c/preseed.cfg"
  run pmm_validate image c
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"cloud_image.amd64: no image 'nosuch' in the catalog"* ]]
  [[ "$output" == *$'\twarn\t'"preseed.cfg is ignored: a cloud image is not installed"* ]]
  [[ "$output" == *$'\twarn\t'"vars: are an answer file's"* ]]
  printf -- '- {id: t-unpinned, url: https://x/u.qcow2}\n' >> "$HOME/.config/anfs/isos.yml"
  cloud_yml | sed 's/t-cloud/t-unpinned/' > "$_PMM_IMAGES_DIR/c/image.yml"
  rm "$_PMM_IMAGES_DIR/c/preseed.cfg"
  run pmm_validate image c
  [ "$status" -ne 0 ]
  [[ "$output" == *"cloud_image.arm64: the catalog pins no sha256 for 't-unpinned'"* ]]
  # a child of a cloud image is one too: its builds and machines get a seed
  image "$_PMM_IMAGES_DIR/k" "from: c"
  cloud_yml > "$_PMM_IMAGES_DIR/c/image.yml"
  load_images
  img_cloud local/k
}

@test "build key: the cloud image's pinned sum, not its id; show and --json list it" {
  load_images
  k1=$(build_key local/c arm64)
  printf -- '- {id: t-same, url: https://x/c.qcow2, checksum: "sha256:%s"}\n' "$SHA" >> "$HOME/.config/anfs/isos.yml"
  cloud_yml | sed 's/t-cloud/t-same/' > "$_PMM_IMAGES_DIR/c/image.yml"
  [ "$(build_key local/c arm64)" = "$k1" ]
  printf -- '- {id: t-other, url: https://x/o.qcow2, checksum: "sha256:%s"}\n' "${SHA/6e93/0000}" >> "$HOME/.config/anfs/isos.yml"
  cloud_yml | sed 's/t-cloud/t-other/' > "$_PMM_IMAGES_DIR/c/image.yml"
  [ "$(build_key local/c arm64)" != "$k1" ]
  cloud_yml > "$_PMM_IMAGES_DIR/c/image.yml"
  run cli_run "image show" c
  echo "$output"
  [[ "$output" == *"Cloud images:"*"arm64: t-cloud"*"c.qcow2, present"* ]]
  [[ "$output" != *"Answer:"* ]]
  ANFS_JSON=true run cli_run "image show" c
  [ "$(yq -p json -r '.cloud_image.arm64.id' <<< "$output")" = t-cloud ]
  [ "$(yq -p json -r '.cloud_image.arm64.state' <<< "$output")" = present ]
  [ "$(yq -p json -r '.answer' <<< "$output")" = null ]
}

@test "build: a copy of the cloud image grown to the build's disk, booted with a seed of pmm's login; the key goes at the poweroff" {
  load_images
  real=$(type -ap bsdtar | grep -v /stubs/ | head -n1)
  [ -n "$real" ] || skip "no bsdtar"
  _build_cleanup() { :; }   # keep the workspace to inspect it
  mkdir -p "$_PMM_IMAGES_DIR/c/provision"; echo 'echo base' > "$_PMM_IMAGES_DIR/c/provision/10-base.sh"
  printf 'user: {authorized_keys: ["ssh-ed25519 AAAAextra extra"]}\n' >> "$_PMM_IMAGES_DIR/c/image.yml"
  run cmd_image_build c
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"From c.qcow2"*"  10-base.sh"*"  finalize"* ]]
  key=$(meta_get c arm64 .cache_key)
  grep -q "qemu-img convert -q -O qcow2 $ANFS_CACHE_ISOS_HOME/c.qcow2 $BUILDS/c/arm64/$key.qcow2.part" "$PMM_CALLS"
  grep -q "qemu-img resize -q .*/$key.qcow2.part 20G" "$PMM_CALLS"
  not grep -q -- '-kernel' "$PMM_CALLS"
  w="$ANFS_PMM_STATE_HOME/build/c-arm64"
  grep -q -- "-drive file=$w/seed.iso,format=raw,if=virtio,readonly=on" "$PMM_CALLS"
  [ "$(yq -r '.["instance-id"]' "$w/seed/meta-data")" = "pmm-build-c-arm64-$key" ]
  [ "$(yq -r '.users[0].name' "$w/seed/user-data")" = pmm ]
  [ "$(yq -r '.users[0].ssh_authorized_keys | length' "$w/seed/user-data")" = 2 ]
  [ "$(yq -r '.users[0].ssh_authorized_keys[1]' "$w/seed/user-data")" = "ssh-ed25519 AAAAextra extra" ]
  # user.authorized_keys come from the seed, not appended over ssh as an ISO build's are
  not grep -q 'cat >> ~pmm/.ssh/authorized_keys' "$PMM_CALLS"
  # the poweroff takes the image's key out first, in the same login (the script is one argument)
  grep -q "^ssh sudo -n sh -c 'f=.*authorized_keys" "$PMM_CALLS"
  grep -q "^systemctl poweroff || poweroff' sh 'pmm' '" "$PMM_CALLS"
  [ "$(meta_get c arm64 .cloud_image)" = t-cloud ]
  [ -z "$(meta_get c arm64 .iso)" ]
}

@test "build: a child of a cloud image boots its parent's disk with a seed; image test boots with one" {
  load_images
  cmd_image_build c >/dev/null
  image "$_PMM_IMAGES_DIR/k" "from: c"
  mkdir -p "$_PMM_IMAGES_DIR/k/provision"; echo 'echo k' > "$_PMM_IMAGES_DIR/k/provision/50-k.sh"
  load_images
  : > "$PMM_CALLS"
  run cmd_image_build k
  [ "$status" -eq 0 ]
  grep "^qemu-system" "$PMM_CALLS" | grep -q "build/k-arm64/seed.iso"
  printf '#!/usr/bin/env bash\ntrue\n' > "$_PMM_IMAGES_DIR/c/test.sh"
  : > "$PMM_CALLS"
  # test_one stops the guest through QMP; the stub's VM is a sleep
  qmp() { kill "$(cat "$BATS_TEST_TMPDIR/qemu.pid")" 2>/dev/null; }
  run test_one local/c arm64
  echo "$output"
  [ "$status" -eq 0 ]
  grep "^qemu-system" "$PMM_CALLS" | grep -q -- "-snapshot.*test-c-arm64/seed.iso"
}

@test "core's images: debian-13 and fedora-44 from cloud images, the -netinst ones from ISOs; all validate" {
  core_source
  load_images
  run pmm_validate image core/debian-13 core/fedora-44 core/debian-13-netinst core/fedora-44-netinst
  echo "$output"
  [ "$status" -eq 0 ]
  img_cloud core/debian-13
  img_cloud core/fedora-44
  not img_cloud core/debian-13-netinst
  not img_cloud core/fedora-44-netinst
  [ "$(img_cloud_id core/debian-13 arm64)" = debian-13-generic@20261209-2687 ]
  [ "$(img_cloud_id core/fedora-44 amd64)" = fedora-cloud-base@44 ]
  [ "$(img_iso_id core/debian-13-netinst arm64)" = debian-netinst@13.7.0 ]
  for i in debian-13 fedora-44; do for a in arm64 amd64; do
    [[ "$(iso_sha256 "$(img_cloud_id core/$i $a)" $a)" =~ ^[0-9a-f]{64}$ ]]
  done; done
}
