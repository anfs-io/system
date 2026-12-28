#!/usr/bin/env bats
# image-validate.sh: what an image resource must get right
load helper

setup() { setup_images; }

v() { load_images; run pmm_validate image "$@"; }

@test "a good debian image validates" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  v d
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/d"$'\timage\tok\t'* ]]
}

@test "proxmox: amd64 only, answer.toml with [first-boot] from the ISO; a non-amd64 host and no assistant are warnings" {
  pve() {
    image "$_PMM_IMAGES_DIR/$1" "$(printf 'distro: proxmox\narch: [%s]\niso: {amd64: t-amd64, arm64: t-arm64}\nvars: {FQDN: pve.lab}' "$2")"
    printf '[global]\nfqdn = "${FQDN}"\n%s\n' "$3" > "$_PMM_IMAGES_DIR/$1/answer.toml"
  }
  pve good amd64 $'[first-boot]\nsource = "from-iso"'
  _PMM_HOST_ARCH=amd64 v good
  echo "$output"
  [ "$status" -eq 0 ]
  pve arm arm64 $'[first-boot]\nsource = "from-iso"'
  pve nofb amd64 ''
  pve bad amd64 '[first-boot'
  _PMM_HOST_ARCH=arm64 v arm nofb bad
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"arch 'arm64': pmm builds proxmox for amd64 only"* ]]
  [[ "$output" == *"[first-boot] source = \"from-iso\" is required"* ]]
  [[ "$output" == *"answer.toml does not parse as TOML"* ]]
  [[ "$output" == *"a proxmox image builds on an amd64 host only (this one is arm64)"* ]]
  rm "$_PMM_IMAGES_DIR/good/answer.toml"
  v good
  [[ "$output" == *"no answer file: a proxmox image installs with its own answer.toml"* ]]
}

@test "iso: an id per declared arch, in the catalog, with a pinned sha256; inline url and sha256 are gone" {
  printf -- '- {id: loose, url: https://x/l.iso, checksum_url: https://x/SHA256SUMS}\n' >> "$HOME/.config/anfs/isos.yml"
  image "$_PMM_IMAGES_DIR/a" "distro: debian
arch: [arm64, amd64]
iso: {arm64: nosuch}"
  image "$_PMM_IMAGES_DIR/l" "distro: debian
arch: [arm64]
iso: {arm64: loose}"
  image "$_PMM_IMAGES_DIR/old" "distro: debian
arch: [arm64]
iso: {arm64: {url: https://x/a.iso, sha256: $SHA}}"
  v a l old
  [ "$status" -ne 0 ]
  [[ "$output" == *"iso.arm64: no ISO 'nosuch' in the catalog"* ]]
  [[ "$output" == *"iso.amd64 is missing"* ]]
  [[ "$output" == *"iso.arm64: the catalog pins no sha256 for 'loose' on arm64"* ]]
  [[ "$output" == *"iso.arm64: an inline url and sha256 are gone; name a release in the ISO catalog"* ]]
  # and a build says the same instead of installing from an unpinned file
  run cmd_image_build l
  [ "$status" -ne 0 ]
  not grep -q qemu-system "$PMM_CALLS"
}

@test "user.name is an account's name: it reaches a root shell in the guest as it is" {
  image "$_PMM_IMAGES_DIR/a" "$(deb_yml 'user: {name: "dev; id"}')"
  image "$_PMM_IMAGES_DIR/b" "$(deb_yml 'user: {name: Dev}')"
  image "$_PMM_IMAGES_DIR/c" "$(deb_yml 'user: {name: _dev-2}')"
  v a b c
  [ "$status" -ne 0 ]
  [[ "$output" == *"user.name 'dev; id' is not an account's name"* ]]
  [[ "$output" == *"user.name 'Dev' is not an account's name"* ]]
  [[ "$output" == *"local/c"$'\timage\tok\t'* ]]
  [ "$(nrows fail)" -eq 2 ]
}

@test "a root image with no answer file fails; a from: image has none" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  rm "$_PMM_IMAGES_DIR/d/preseed.cfg"
  image "$_PMM_IMAGES_DIR/e" "$(deb_yml)"
  image "$_PMM_IMAGES_DIR/c" "from: e"
  v d
  [ "$status" -ne 0 ]
  [[ "$output" == *"no answer file: a debian image installs with its own preseed.cfg"* ]]
  v c e
  [ "$status" -eq 0 ]
  cp "$_PMM_IMAGES_DIR/e/preseed.cfg" "$_PMM_IMAGES_DIR/c/preseed.cfg"
  v c
  [ "$status" -eq 0 ]
  [[ "$output" == *"preseed.cfg is ignored on a from: image"* ]]
}

@test "an unknown backend and arch; the old shape is said, not ignored" {
  image "$_PMM_IMAGES_DIR/b" "backend: vbox"
  image "$_PMM_IMAGES_DIR/c" "distro: debian
arch: [riscv]"
  image "$_PMM_IMAGES_DIR/o" "$(deb_yml 'memory: 4096
anfs: {sources: host}
scripts: {defaults: false}')"
  mkdir -p "$_PMM_IMAGES_DIR/o/scripts" "$_PMM_IMAGES_DIR/o/provision"
  echo 'echo x' > "$_PMM_IMAGES_DIR/o/scripts/10-x.sh"
  : > "$_PMM_IMAGES_DIR/o/provision/20-empty.sh"
  v b c o
  [ "$status" -ne 0 ]
  [[ "$output" == *"backend 'vbox'"* ]]
  [[ "$output" == *"arch 'riscv'"* ]]
  [[ "$output" == *"memory: is build.memory now"* ]]
  [[ "$output" == *"scripts/ is never run: the steps are in provision/ now"* ]]
  [[ "$output" == *"scripts: is gone"* ]]
  [[ "$output" == *"provision/20-empty.sh is empty"* ]]
  [[ "$output" == *"anfs: is gone: a step holds it now (provision/50-toolkit.anfs"* ]]
  # every file in provision/ is a step now: provision.bats
}

@test "the shipped images validate: every file a build reads is in the image, every ISO in core's catalog" {
  core_source
  # (anfs-dev and anfs-test-macos are the anfs-dev source's images, validated there)
  v core/debian-13 core/fedora-44 core/debian-13-netinst core/fedora-44-netinst
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(nrows ok)" -eq 4 ] && [ "$(nrows fail)" -eq 0 ] && [ "$(nrows warn)" -eq 0 ]
  [ "$(img_steps core/fedora-44-netinst)" = "$(img_dir core/fedora-44-netinst)/provision/10-base.sh" ]
  not grep -rn '^anfs:' "$BATS_TEST_DIRNAME/../../../images"
  # the releases are core's own entries' pinned ones, for each arch, found with no network
  [ "$(img_iso_id core/debian-13-netinst arm64)" = debian-netinst@13.7.0 ]
  [ "$(img_iso_id core/fedora-44-netinst amd64)" = fedora-server-netinst@44 ]
  for i in debian-13-netinst fedora-44-netinst; do for a in arm64 amd64; do
    [[ "$(iso_sha256 "$(img_iso_id "core/$i" "$a")" "$a")" =~ ^[0-9a-f]{64}$ ]]
  done; done
  # the cloud images' too
  for i in debian-13 fedora-44; do for a in arm64 amd64; do
    [[ "$(iso_sha256 "$(img_cloud_id "core/$i" "$a")" "$a")" =~ ^[0-9a-f]{64}$ ]]
  done; done
  [ "$(iso_sha256 debian-netinst@13.7.0 amd64)" = a7ef94ac2fb9a7fec454552abd629b7cc9d5155c886165a45649f5ce6167e355 ]
  # a release it does not pin has no sum here, whatever iso catalog pull found
  [ -z "$(iso_sha256 debian-netinst amd64)" ]
}

@test "an answer file with an unknown variable, and keys a from: image ignores" {
  image "$_PMM_IMAGES_DIR/d" "$(deb_yml)"
  printf 'd-i x string ${NOT_A_VAR}\n' > "$_PMM_IMAGES_DIR/d/preseed.cfg"
  image "$_PMM_IMAGES_DIR/c" "from: e
distro: fedora"
  image "$_PMM_IMAGES_DIR/e" "$(deb_yml)"
  v d c
  [[ "$output" == *"preseed.cfg:1: unknown variable \${NOT_A_VAR}"* ]]
  [[ "$output" == *"distro: is ignored on a from: image"* ]]
}

@test "a from: image's vars: and user: are its root's, and said; build: holds cpus, memory and disk" {
  image "$_PMM_IMAGES_DIR/e" "$(deb_yml 'build: {cpus: 2, memory: 4096, disk: 30G}')"
  image "$_PMM_IMAGES_DIR/c" "from: e
vars: {TIMEZONE: X}
user: {name: bob}
build: {memory: 4096}"
  image "$_PMM_IMAGES_DIR/b" "$(deb_yml 'build: {mem: 1, cpus: lots, disk: big}')"
  image "$_PMM_IMAGES_DIR/l" "$(deb_yml 'build: [2]')"
  v e c
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"local/e"$'\timage\tok\t'* ]]
  [[ "$output" == *"vars: is ignored on a from: image"* ]]
  [[ "$output" == *"user: is ignored on a from: image"* ]]
  [ "$(nrows fail)" -eq 0 ] && [ "$(nrows warn)" -eq 2 ]
  v b l
  echo "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"build.mem is not a setting (cpus, memory, disk)"* ]]
  [[ "$output" == *"build.cpus 'lots' is not a number"* ]]
  [[ "$output" == *"build.disk 'big' is not a size"* ]]
  [[ "$output" == *"build: is a map"* ]]
}

@test "tart: base is required" {
  image "$_PMM_IMAGES_DIR/m" "backend: tart
distro: macos"
  v m
  [ "$status" -ne 0 ]
  [[ "$output" == *"base: is required"* ]]
}
