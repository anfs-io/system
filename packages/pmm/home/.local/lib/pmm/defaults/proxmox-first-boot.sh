#!/usr/bin/env bash
# pmm's login on a Proxmox VE image (distro: proxmox): the script answer.toml's [first-boot] runs
# once, as root, on the installed system's first boot (source = "from-iso", ordering =
# "network-online"; `proxmox-auto-install-assistant prepare-iso --on-first-boot` puts it on the
# ISO). Rendered by pmm (USER and SSH_PUBKEY, as an answer file's variables) before it goes on the ISO; the image cannot
# replace it, as it cannot replace finalize. What it does, and only this:
#   - the no-subscription repositories instead of the enterprise ones (which answer 401 with no
#     subscription), so apt works: pve's, and Ceph's for the Ceph release this PVE ships
#   - sudo and qemu-guest-agent installed
#   - the user, with the image's key and passwordless sudo: how pmm reaches every boot
#   - the network at every boot (pmm-proxmox-net.service): vmbr0 from the installer's static copy
#     of the DHCP answer to dhcp, over the first ethernet NIC, and every other NIC on dhcp: pmm's
#     rule, an image runs DHCP on every interface (a network's reservation keeps addresses fixed)
set -euxo pipefail
exec >>/var/log/pmm-first-boot.log 2>&1
export DEBIAN_FRONTEND=noninteractive

# Repositories: deb822 .sources (PVE 9) or one-line .list files (before); the enterprise ones off
codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
for f in /etc/apt/sources.list.d/pve-enterprise.sources /etc/apt/sources.list.d/ceph.sources; do
  [[ ! -f "$f" ]] || mv "$f" "$f.disabled"
done
for f in /etc/apt/sources.list.d/pve-enterprise.list /etc/apt/sources.list.d/ceph.list; do
  [[ ! -f "$f" ]] || sed -i 's/^deb /# deb /' "$f"
done
cat > /etc/apt/sources.list.d/pve-no-subscription.sources <<SRC
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: $codename
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
SRC
# Ceph's no-subscription repository for the release PVE 9 installs (squid), for pveceph
rel=squid
cat > /etc/apt/sources.list.d/ceph-no-subscription.sources <<SRC
Types: deb
URIs: http://download.proxmox.com/debian/ceph-$rel
Suites: $codename
Components: no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
SRC

for i in 1 2 3 4 5; do apt-get update && break; sleep 10; done
apt-get install -y sudo qemu-guest-agent
systemctl enable --now qemu-guest-agent || true

# The user: the image's key, passwordless sudo
id -u '${USER}' >/dev/null 2>&1 || useradd -m -s /bin/bash '${USER}'
install -d -m 700 -o '${USER}' -g '${USER}' '/home/${USER}/.ssh'
printf '%s\n' '${SSH_PUBKEY}' > '/home/${USER}/.ssh/authorized_keys'
chown '${USER}:${USER}' '/home/${USER}/.ssh/authorized_keys'
chmod 600 '/home/${USER}/.ssh/authorized_keys'
printf '%s ALL=(ALL) NOPASSWD:ALL\n' '${USER}' > '/etc/sudoers.d/90-pmm'
chmod 440 /etc/sudoers.d/90-pmm

# The network, at every boot before ifupdown (pmm-proxmox-net.service): a machine from this image
# has other NICs (MACs, PCI slots, so names) than the build had, and pmm's rule is DHCP on every
# ethernet interface. vmbr0 on dhcp, bridging the first ethernet NIC there is; every other one on
# dhcp (a pmm network's reservation keeps each address fixed). The installer's pinned names
# (.link files by MAC) would name NICs a machine does not have: removed.
cat > /usr/local/sbin/pmm-proxmox-net <<'NET'
#!/usr/bin/env bash
# pmm: vmbr0 on dhcp over the first ethernet NIC, dhcp on the others (pmm-proxmox-net.service)
set -euo pipefail
f=/etc/network/interfaces
mapfile -t nics < <(for d in /sys/class/net/*; do
  n=${d##*/}
  [[ -e "$d/device" && ! -e "$d/bridge" && ! -e "$d/wireless" && "$(cat "$d/type")" == 1 ]] && echo "$n"
done | sort -V)
[[ ${#nics[@]} -gt 0 ]] || exit 0
awk -v first="${nics[0]}" '
  /^iface vmbr0 inet static/ { print "iface vmbr0 inet dhcp"; skip = 1; next }
  skip && /^[ \t]+(address|gateway|netmask)[ \t]/ { next }
  /^[ \t]+bridge-ports[ \t]/ && invmbr { sub(/bridge-ports.*/, "bridge-ports " first) }
  /^iface vmbr0 / { invmbr = 1 } /^iface / && !/^iface vmbr0 / { invmbr = 0 }
  /^[^ \t]/ && !/^iface vmbr0 inet/ { skip = 0 }
  { print }
' "$f" > "$f.pmm"
for n in "${nics[@]:1}"; do
  grep -q "^iface $n " "$f.pmm" || printf '\nauto %s\niface %s inet dhcp\n' "$n" "$n" >> "$f.pmm"
done
cmp -s "$f" "$f.pmm" && rm "$f.pmm" || mv "$f.pmm" "$f"
NET
chmod 755 /usr/local/sbin/pmm-proxmox-net
cat > /etc/systemd/system/pmm-proxmox-net.service <<'UNIT'
[Unit]
Description=pmm: vmbr0 on dhcp over the first NIC, dhcp on the others
DefaultDependencies=no
After=systemd-udev-settle.service local-fs.target
Before=networking.service network-pre.target
Wants=network-pre.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/pmm-proxmox-net

[Install]
WantedBy=multi-user.target
UNIT
rm -f /etc/systemd/network/*pve*.link /usr/local/lib/systemd/network/*pve*.link /usr/local/lib/systemd/network/*nic*.link
systemctl enable pmm-proxmox-net.service
/usr/local/sbin/pmm-proxmox-net
ifreload -a || systemctl restart networking || true
echo "pmm first boot done"
