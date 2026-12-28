#!/usr/bin/env bash
# pmm library: a Proxmox VE root image (distro: proxmox, anfs-6do3). Sourced by ~/.local/bin/pmm;
# functions only.
#
# Proxmox's installer does not read an answer file from its initrd, as Debian's and Fedora's do:
# its automated installation (https://pve.proxmox.com/wiki/Automated_Installation) reads one
# embedded in the ISO by `proxmox-auto-install-assistant prepare-iso --fetch-from iso`. So a
# build of a proxmox root:
#   1. renders the image's answer.toml (${VAR}s, as any answer file) and pmm's first-boot script
#      (defaults/proxmox-first-boot.sh: the user, its key and sudo, qemu-guest-agent, vmbr0 to
#      dhcp, the no-subscription repositories), which answer.toml's [first-boot] (source =
#      "from-iso") runs once on the installed system: pmm's login, as cloud-init's seed is a
#      cloud image's and the preseed's late_command is Debian's
#   2. makes a derived ISO with both in it, cached in $ANFS_PMM_CACHE_HOME/proxmox/<key>.iso, the key
#      a hash of the ISO's pinned sum, the rendered answer and the rendered script: the
#      assistant natively when it is installed (Debian with Proxmox's repo, the lab host), else
#      in a throwaway container (podman, else docker) of Debian trixie with Proxmox's repo
#   3. boots it as a CD (-boot d, -no-reboot) on the empty disk: the "Automated Installation"
#      entry starts after 10 s, and the installer's reboot ends qemu
# amd64 only (validate says so): Proxmox's arm64 build is not what RWS runs.

: "${ANFS_PMM_PROXMOX_CONTAINER_IMAGE:=docker.io/library/debian:trixie}"
# Proxmox's archive key for trixie, checked in the container before apt trusts it (the sha512 as
# fetched 2026-12-17 from enterprise.proxmox.com; Proxmox's wiki publishes it too)
PMM_PROXMOX_KEY_URL=https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg
PMM_PROXMOX_KEY_SHA512=90eb7f053a54ba0d57f67838a522151449a02e6db245b2becb3338dd7f812b516ff77f95a2ade433f8d90f183570be7efade93b23211d2091eeb7ef21fdc918a

# pmm's first-boot script for a proxmox root (a template: ${USER}, ${SSH_PUBKEY})
proxmox_first_boot() { echo "$ANFS_PMM_LIB_HOME/defaults/proxmox-first-boot.sh"; }

# The derived ISO <id> installs from on <arch>, made when it is not in the cache: its path.
# TPL must be loaded (tpl_load). Usage: proxmox_iso <id> <arch> <iso> <workdir>
proxmox_iso() {
  local id="$1" arch="$2" iso="$3" w="$4" key out
  render "$(img_answer_file "$id")" > "$w/answer.toml"
  render "$(proxmox_first_boot)" > "$w/first-boot.sh"
  chmod +x "$w/first-boot.sh"
  key=$( { echo pmm-proxmox-iso-v1; iso_sha256 "$(img_iso_id "$id" "$arch")" "$arch"
           _sha256 < "$w/answer.toml"; _sha256 < "$w/first-boot.sh"; } | _sha256 | cut -c1-16)
  out="$ANFS_PMM_CACHE_HOME/proxmox/$key.iso"
  if [[ -f "$out" ]]; then
    echo "Installer: $(tilde "$out") (cached)" >&2
  else
    mkdir -p "${out%/*}"
    echo "Preparing the installer ISO (proxmox-auto-install-assistant prepare-iso): $(tilde "$out")" >&2
    # its output to stderr: this function's stdout is the ISO's path alone (the caller captures it)
    proxmox_prepare "$iso" "$w" "$out.part" >&2 || { rm -f "$out.part"; return 1; }
    mv "$out.part" "$out"
  fi
  echo "$out"
}

# Run the assistant: <workdir> holds answer.toml and first-boot.sh; the ISO goes to <out>
# Usage: proxmox_prepare <iso> <workdir> <out>
proxmox_prepare() {
  local iso="$1" w="$2" out="$3" rt
  if command -v proxmox-auto-install-assistant >/dev/null; then
    proxmox-auto-install-assistant validate-answer "$w/answer.toml" &&
      proxmox-auto-install-assistant prepare-iso "$iso" --fetch-from iso \
        --answer-file "$w/answer.toml" --on-first-boot "$w/first-boot.sh" --tmp "$w" --output "$out"
    return
  fi
  rt=$(command -v podman || command -v docker) ||
    { warn "a proxmox image needs proxmox-auto-install-assistant (Proxmox's apt repo), or podman or docker to run it in a container"; return 1; }
  # the store's ISO read where it is (read-only); the answer, the script, the assistant's
  # temporary files (--tmp: by default it writes beside the input ISO) and the result in <workdir>
  "$rt" run --rm --network host -v "${iso%/*}:/in:ro" -v "$w:/work" "$ANFS_PMM_PROXMOX_CONTAINER_IMAGE" bash -euc '
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -q >/dev/null && apt-get install -y -q ca-certificates curl >/dev/null
    curl -fsSL "$1" -o /usr/share/keyrings/proxmox-archive-keyring.gpg
    echo "$2  /usr/share/keyrings/proxmox-archive-keyring.gpg" | sha512sum -c --quiet
    echo "deb [signed-by=/usr/share/keyrings/proxmox-archive-keyring.gpg] http://download.proxmox.com/debian/pve trixie pve-no-subscription" \
      > /etc/apt/sources.list.d/pve.list
    apt-get update -q >/dev/null && apt-get install -y -q proxmox-auto-install-assistant xorriso >/dev/null
    proxmox-auto-install-assistant validate-answer /work/answer.toml
    proxmox-auto-install-assistant prepare-iso "/in/$3" --fetch-from iso \
      --answer-file /work/answer.toml --on-first-boot /work/first-boot.sh --tmp /work --output /work/out.iso
  ' _ "$PMM_PROXMOX_KEY_URL" "$PMM_PROXMOX_KEY_SHA512" "${iso##*/}" || return 1
  mv "$w/out.iso" "$out"
}

# Add the installer CD: the derived ISO boots on the empty disk, and its reboot ends qemu
qemu_argv_cd() {
  QEMU_ARGV+=(-drive "file=$1,media=cdrom,readonly=on" -boot order=d -no-reboot)
}
