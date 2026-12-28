#!/usr/bin/env bash
# pmm library: the install ISOs images name. Sourced by ~/.local/bin/pmm; functions only.
#
# A root image names its ISO for each arch by reference (iso.<arch>: debian-netinst@13.7.0): a
# release in the ISO catalog, which is anfs's with the store and the downloader
# (lib/anfs/iso.sh, $ANFS_CACHE_ISOS_HOME; a stick writer and a machine's media use the same files). The
# catalog resolves it its own way ($ANFS_CONFIG_HOME/isos.yml, then the sources in order), so a
# person's catalog can point an id at a mirror. The release's sha256 must be pinned (a fixed
# entry's checksum:, a product's releases:), with no network: it is part of the build's cache
# key, and a different file under the same reference is a different build.

# The id <id>'s root image names for <arch>; nothing when it names none, or still has the inline
# map (url, sha256) that ids replaced
img_iso_id() {
  yq -r ".iso.$2 | select(tag == \"!!str\")" "$(img_yml "$(img_root "$1")")" 2>/dev/null || true
}

# The sha256 the catalog pins for an ISO reference on <arch>, lowercase hex; nothing when it
# pins none. Never the network: a product's release is pinned, or this is nothing.
iso_sha256() {
  local sum
  _ANFS_ISO_OFFLINE=true anfs_iso_release --offline ${2:+--arch "$2"} "$1" 2>/dev/null || return 0
  # a pinned sum only: a product's newest, found by iso catalog pull, may change under the same name
  if _anfs_iso_is_product "$1"; then
    _anfs_iso_pinned "${1%%@*}" "${ANFS_ISO_R[version]}" "${ANFS_ISO_R[arch]}" >/dev/null 2>&1 || return 0
  fi
  sum="${ANFS_ISO_R[sha]}"
  [[ "$sum" =~ ^[0-9a-f]{64}$ ]] && echo "$sum"
  return 0
}

# Print the path of <id>'s ISO for <arch> in the store, downloading and verifying it when needed
iso_fetch() {
  local id="$1" arch="$2" iso file
  iso=$(img_iso_id "$id" "$arch")
  [[ -n "$iso" ]] || anfs_die_next "pmm image validate $id" "$id: iso.$arch names no ISO"
  [[ -n "$(iso_sha256 "$iso" "$arch")" ]] || die "$id: the ISO '$iso' has no pinned sha256 for $arch in the catalog (iso catalog show ${iso%%@*})"
  file=$(anfs_iso_fetch_id --arch "$arch" "$iso") || die "$id: the ISO '$iso' could not be downloaded and verified"
  echo "$file"
}
