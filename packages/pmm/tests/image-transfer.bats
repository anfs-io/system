#!/usr/bin/env bats
# image-transfer.sh and image-export.sh: an export's manifest, import (checksums, the definition
# key, stale and refused, the key), and push/pull over the ssh transport to a fake far host: a
# second HOME on this one, reached by a fake ssh that runs the command there (rsync is the real
# one, through it). The disks are tiny qcow2s (the real qemu-img when installed, else the stub's
# empty files); nothing boots and nothing leaves this host.
# Run: ANFS_TESTS_PMM_PCM=1 timeout 300 bats packages/pmm/tests/image-transfer.bats </dev/null
load helper

setup() {
  setup_images
  local q
  q=$(type -ap qemu-img | grep -v "/tests/stubs/" | head -n 1 || true)
  if [[ -n "$q" ]]; then
    mkdir -p "$T/real"; ln -s "$q" "$T/real/qemu-img"; export PATH="$T/real:$PATH"
  fi
  # the definitions, in a source both hosts have
  add_source s
  image "$T/srcs/s/machines/images/deb" "$(printf 'distro: debian\narch: [arm64]\niso: {arm64: t-arm64}')"
  image "$T/srcs/s/machines/images/app" "from: deb"
  load_images
  build deb
  build app
  export PMM_SSH="$BATS_TEST_DIRNAME/stubs/fake-remote-ssh" PMM_REMOTE_PMM="$PMM"
  far_home
}

# build <name>: what `image build` leaves, under the key the definition has: a tiny disk, its UEFI
# vars, meta.yml, the root's key
build() {
  local name="$1" key d parent=""
  key=$(build_key "s/$name" arm64)
  d="$PMM_DATA_HOME/images/$name/arm64"
  mkdir -p "$d" "$PMM_DATA_HOME/keys/deb"
  if command -v qemu-img >/dev/null && [[ "$(type -p qemu-img)" != */stubs/* ]]; then
    qemu-img create -q -f qcow2 "$d/$key.qcow2" 1M
  else
    echo "disk $name" > "$d/$key.qcow2"
  fi
  echo "vars $name" > "$d/$key-efivars.fd"
  [[ -f "$PMM_DATA_HOME/keys/deb/id_ed25519" ]] || { echo private > "$PMM_DATA_HOME/keys/deb/id_ed25519"; echo public > "$PMM_DATA_HOME/keys/deb/id_ed25519.pub"; }
  [[ "$name" == deb ]] || parent="s/deb"
  meta_write_build "s/$name" arm64 "$key" "$parent"
}

# The far host: another HOME with the same source and ISO catalog, no builds
far_home() {
  export FAR_HOME="$T/far"
  mkdir -p "$FAR_HOME/.config/anfs" "$FAR_HOME/.local/share/anfs/sources" "$FAR_HOME/.local/lib"
  ln -sfn "$HOME/.local/lib/anfs" "$FAR_HOME/.local/lib/anfs"
  ln -sfn "$T/srcs/s" "$FAR_HOME/.local/share/anfs/sources/s"
  cp "$HOME/.config/anfs/user.list" "$HOME/.config/anfs/isos.yml" "$FAR_HOME/.config/anfs/"
}
# far <pmm args>: pmm on the far host
far() { "$PMM_SSH" far "$(printf '%q ' "$PMM" "$@")"; }

@test "export: a manifest beside the qcow2, with the keys, checksums and the root's ssh key" {
  run cli_call "image export" app
  [ "$status" -eq 0 ]
  f="$PMM_DATA_HOME/exports/app-arm64-$(build_key s/app arm64).qcow2"
  m="${f%.qcow2}.manifest.yml"
  [ -f "$f" ] && [ -f "$m" ] && [ -f "${f%.qcow2}-efivars.fd" ]
  [ "$(yq -r .format "$m")" = pmm-export-v1 ]
  [ "$(yq -r .key "$m")" = "$(build_key s/app arm64)" ]
  [ "$(yq -r .definition_key "$m")" = "$(def_key s/app arm64)" ]
  [ "$(yq -r .sha256 "$m")" = "$(_sha256 < "$f")" ]
  [ "$(yq -r .efivars.sha256 "$m")" = "$(_sha256 < "${f%.qcow2}-efivars.fd")" ]
  [ "$(yq -r .ssh_key.name "$m")" = deb ]
  [ "$(yq -r .ssh_key.private "$m" | base64 --decode)" = private ]
  [ "$(stat -f %Lp "$m" 2>/dev/null || stat -c %a "$m")" = 600 ]
  # asked again: the same export is used
  run cli_call "image export" app
  echo "$output"; [[ "$output" == *"exported already"* ]]
  # the definition key needs no build: a child's is its parent's definition's, not its build's
  rm -rf "$PMM_DATA_HOME/images/deb"
  [ "$(def_key s/app arm64)" = "$(yq -r .definition_key "$m")" ]
}

@test "import: a round trip makes the build current with no parent built; the same again is a no-op" {
  cli_call "image export" app >/dev/null
  m="$PMM_DATA_HOME/exports/app-arm64-$(build_key s/app arm64).manifest.yml"
  key=$(build_key s/app arm64)
  cp "${m%.manifest.yml}"* "$T/"
  run far image import "$T/app-arm64-$key.qcow2"
  echo "$output"
  [ "$status" -eq 0 ]
  [ -f "$FAR_HOME/.local/share/pmm/images/app/arm64/$key.qcow2" ]
  [ -f "$FAR_HOME/.local/share/pmm/images/app/arm64/$key-efivars.fd" ]
  [ "$(cat "$FAR_HOME/.local/share/pmm/keys/deb/id_ed25519")" = private ]
  [ "$(yq -r .imported.definition_key "$FAR_HOME/.local/share/pmm/images/app/arm64/meta.yml")" = "$(def_key s/app arm64)" ]
  [ -f "$T/app-arm64-$key.qcow2" ]   # copied, not moved
  # current there: list says built, and build does nothing (deb is not built there)
  run far --json image show app
  [ "$(yq -p json -r '.builds[0].state' <<< "$output")" = built ]
  run far image build app
  [ "$status" -eq 0 ]
  [[ "$output" == *"up to date ($key, imported)"* ]]
  [ ! -d "$FAR_HOME/.local/share/pmm/images/deb" ]
  run far --json image import "$T/app-arm64-$key.qcow2"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"imported":false'* ]]
}

@test "import: a changed definition is refused, -f imports it stale; a bad checksum is refused" {
  cli_call "image export" deb >/dev/null
  key=$(build_key s/deb arm64)
  cp "$PMM_DATA_HOME/exports/deb-arm64-$key"* "$T/"
  f="$T/deb-arm64-$key.qcow2"
  run far image import -n "$f"
  [ "$status" -eq 0 ]
  [ ! -d "$FAR_HOME/.local/share/pmm/images/deb" ]   # -n changes nothing
  # the far host's definition differs (a step it has and the build has not)
  mkdir -p "$T/srcs/s/machines/images/deb/provision"; echo 'echo x' > "$T/srcs/s/machines/images/deb/provision/50-x.sh"
  run far image import "$f"
  [ "$status" -eq 65 ]
  [[ "$output" == *"is not the one the build is of"* ]]
  run far image import -f "$f"
  [ "$status" -eq 0 ]
  run far --json image show deb
  [ "$(yq -p json -r '.builds[0].state' <<< "$output")" = stale ]
  rm -rf "$T/srcs/s/machines/images/deb/provision" "$FAR_HOME/.local/share/pmm/images"
  # a corrupt copy
  echo junk >> "$f"
  run far image import "$f"
  [ "$status" -eq 65 ]
  [[ "$output" == *"checksum"* ]]
  [ ! -f "$FAR_HOME/.local/share/pmm/images/deb/arm64/$key.qcow2" ]
  # no manifest: refused; the wrong --arch: refused
  rm "$T/deb-arm64-$key.manifest.yml"
  run far image import "$f"
  [ "$status" -eq 65 ]
  cp "$PMM_DATA_HOME/exports/deb-arm64-$key"* "$T/"
  run far image import --arch amd64 "$f"
  [ "$status" -eq 65 ]
  # an ISO image's key is in its disk: a different key there refuses it
  mkdir -p "$FAR_HOME/.local/share/pmm/keys/deb"; echo other > "$FAR_HOME/.local/share/pmm/keys/deb/id_ed25519"
  run far image import "$f"
  [ "$status" -eq 65 ]
  [[ "$output" == *"key for deb"* ]]
}

@test "push: export, copy and import over the ssh transport; again, nothing to copy" {
  key=$(build_key s/app arm64)
  run "$PMM" image push -n app far
  [ "$status" -eq 0 ]
  [ ! -d "$PMM_DATA_HOME/exports" ]
  run "$PMM" image push app far
  echo "$output"
  [ "$status" -eq 0 ]
  [ -f "$FAR_HOME/.local/share/pmm/images/app/arm64/$key.qcow2" ]
  [ "$(yq -r .imported.definition_key "$FAR_HOME/.local/share/pmm/images/app/arm64/meta.yml")" = "$(def_key s/app arm64)" ]
  # the inbox is emptied by the import (--move)
  [ -z "$(ls "$FAR_HOME/.cache/pmm/inbox")" ]
  run "$PMM" --json image push app far
  [ "$status" -eq 0 ]
  [[ "$output" == *"has app (arm64) $key already"* ]]
  [[ "$output" == *'"result":'* ]]
}

@test "pull: export there, copy and import here; a later transport is not one yet" {
  # this host is the empty one: pull from a far host that has the builds
  key=$(build_key s/app arm64)
  run "$PMM" image push app far
  [ "$status" -eq 0 ]
  rm -rf "$PMM_DATA_HOME/images" "$PMM_DATA_HOME/exports" "$PMM_DATA_HOME/keys"
  run "$PMM" image pull app far
  echo "$output"
  [ "$status" -eq 0 ]
  [ -f "$PMM_DATA_HOME/images/app/arm64/$key.qcow2" ]
  [ "$(yq -r .imported.from "$PMM_DATA_HOME/images/app/arm64/meta.yml")" = far ]
  [ -z "$(ls "$PMM_CACHE_HOME/inbox")" ]
  run "$PMM" image push app s3://bucket/images
  [ "$status" -eq 69 ]
  run "$PMM" image pull app oci://registry.example/images
  [ "$status" -eq 69 ]
  run "$PMM" image push app ftp://x
  [ "$status" -eq 64 ]
}
