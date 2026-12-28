#!/usr/bin/env bash
# pmm library: exporting a build as one standalone file and its manifest. Sourced by
# ~/.local/bin/pmm; functions only.
#
# An export is three files side by side: <out>.qcow2 (the build flattened: any from: chain under
# it is in it), <out>-efivars.fd (arm64: its UEFI vars) and <out>.manifest.yml, what `image import`
# needs to make the files a build on another host (image-transfer.sh):
#
#   format: pmm-export-v1
#   image, id, arch, backend, user    the build's (id: the resource it was built from)
#   key                               its build key: its disk is <key>.qcow2 wherever it goes
#   resource_key                    the resource's (def_key, build.sh); null when the
#                                     resource changed since the build (an import is stale)
#   tested_key                        the build `image test` last passed, or null
#   built_at, exported_at, compressed
#   file, sha256                      the qcow2's name (beside the manifest) and checksum
#   efivars: {file, sha256}           arm64; null on amd64
#   ssh_key: {name, cloud, private, public}   the root image's key (private: base64). An image
#                                     from an ISO has it in its disk; a cloud image's is given
#                                     at each boot. The manifest is 0600 for it.

PMM_EXPORT_FORMAT=pmm-export-v1

# The manifest beside an exported qcow2
export_manifest() { echo "${1%.qcow2}.manifest.yml"; }

# `pmm image export [-c] [-o file] [--arch A] <image>`: flatten the build (and any from: chain under
# it) into a single qcow2, optionally compressed, plus its UEFI vars for arm64 and its manifest
cmd_image_export() {
  local compress=${CLI_OPT[compress]:-false} out="${CLI_OPT[output]:-}" arch="${CLI_OPT[arch]:-}" id
  id=$(img_canon_or_die "$1")
  arch=$(img_pick_arch "$id" "$arch")
  export_build "$id" "$arch" "$out" "$compress"
  anfs_result image "$id" arch "$arch" key "$EXP_KEY" file "$EXP_FILE" manifest "$EXP_MANIFEST" \
    compressed? "$compress" reused? "$EXP_REUSED"
}

# Export <id>'s <arch> build to <out> (empty: $ANFS_PMM_DATA_HOME/exports/<name>-<arch>-<key>.qcow2).
# An export already there for the same build and compression is kept (EXP_REUSED=true): push and
# pull ask for one each time. Sets EXP_FILE, EXP_MANIFEST, EXP_KEY, EXP_REUSED.
# Usage: export_build <id> <arch> <out|""> <compress true|false>
export_build() {
  local id="$1" arch="$2" out="$3" compress="$4" name bname disk key man defkey="" vars="" root keyf
  name=$(img_name "$id") bname=$(img_bname "$id")
  [[ "$(img_backend "$id")" == qemu ]] || die "export writes qcow2; $id is a $(img_backend "$id") image"
  disk=$(build_disk "$bname" "$arch") || anfs_die_next "pmm image build $id" "$id has no $arch build"
  key=$(meta_get "$bname" "$arch" .cache_key)
  [[ -n "$out" ]] || out="$ANFS_PMM_DATA_HOME/exports/$name-$arch-$key.qcow2"
  man=$(export_manifest "$out")
  EXP_FILE="$out" EXP_MANIFEST="$man" EXP_KEY="$key" EXP_REUSED=false
  if [[ -f "$out" && -f "$man" && "$(yq -r '.key // ""' "$man" 2>/dev/null)" == "$key" &&
        "$(yq -r '.compressed | tostring' "$man" 2>/dev/null)" == "$compress" ]]; then
    EXP_REUSED=true
    anfs_info "$id ($arch) is exported already: $(tilde "$out")"
    return 0
  fi
  [[ ! -e "$out" ]] || confirm "$(tilde "$out") exists; export overwrites it" "Overwrite $(tilde "$out")?"
  mkdir -p "$(dirname "$out")"
  anfs_info "Writing $(tilde "$out")$($compress && echo " (compressed)")"
  rm -f "$man"
  if $compress; then qemu-img convert -c -O qcow2 "$disk" "$out"
  else qemu-img convert -O qcow2 "$disk" "$out"
  fi || die "qemu-img could not write $(tilde "$out")"
  if [[ -f "${disk%.qcow2}-efivars.fd" ]]; then
    cp "${disk%.qcow2}-efivars.fd" "${out%.qcow2}-efivars.fd"
    vars="${out%.qcow2}-efivars.fd"
  fi
  if [[ "$(meta_get "$bname" "$arch" .id)" == "$id" ]] && build_is_current "$id" "$arch" "$key"; then
    defkey=$(def_key "$id" "$arch" 2>/dev/null) || defkey=""
  else
    anfs_warn "$id ($arch): the resource changed since this build; an import of it is stale (pmm image build $name, then export)"
  fi
  root=$(img_name "$(img_root "$id")")
  keyf="$(img_key_dir "$(img_root "$id")")/id_ed25519"
  [[ -f "$keyf" ]] || keyf=$(img_key "$id")
  ( umask 077
    FORMAT="$PMM_EXPORT_FORMAT" IMAGE="$name" ID="$id" ARCH="$arch" BACKEND=qemu USER_="$(meta_get "$bname" "$arch" .user)" \
    KEY="$key" DEFKEY="$defkey" TESTED="$(meta_get "$bname" "$arch" .tested_key)" BUILT="$(meta_get "$bname" "$arch" .built_at)" \
    AT="$(now_iso)" C="$compress" FILE="$(basename "$out")" SUM="$(_sha256 < "$out")" \
    VFILE="$([[ -z "$vars" ]] || basename "$vars")" VSUM="$([[ -z "$vars" ]] || _sha256 < "$vars")" \
    ROOT="$root" CLOUD="$(img_cloud "$id" && echo true || echo false)" \
    PRIV="$(base64 < "$keyf" | tr -d '\n')" PUB="$(cat "$keyf.pub" 2>/dev/null || true)" \
      yq -n '.format = strenv(FORMAT) | .image = strenv(IMAGE) | .id = strenv(ID) | .arch = strenv(ARCH)
             | .backend = strenv(BACKEND) | .user = strenv(USER_) | .key = strenv(KEY)
             | .resource_key = (strenv(DEFKEY) | select(. != "") // null)
             | .tested_key = (strenv(TESTED) | select(. != "") // null)
             | .built_at = strenv(BUILT) | .exported_at = strenv(AT) | .compressed = (strenv(C) == "true")
             | .file = strenv(FILE) | .sha256 = strenv(SUM)
             | .efivars = (strenv(VFILE) | select(. != "") | {"file": ., "sha256": strenv(VSUM)}) // null
             | .ssh_key = {"name": strenv(ROOT), "cloud": (strenv(CLOUD) == "true"), "private": strenv(PRIV), "public": strenv(PUB)}' \
      > "$man.tmp" ) || die "could not write $(tilde "$man")"
  mv "$man.tmp" "$man"
  OUT="$out" AT="$(now_iso)" C="$compress" yq -i \
    '.exports += [{"path": strenv(OUT), "at": strenv(AT), "compressed": (strenv(C) == "true")}]' "$(meta_file "$bname" "$arch")"
  anfs_info "Exported $id ($arch): $(tilde "$out") ($(file_size "$out")), manifest $(tilde "$man")"
}
