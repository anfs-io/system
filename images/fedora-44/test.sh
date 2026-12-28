#!/bin/bash
# fedora-44 and what is built on it: runs as root in a throwaway boot of the build, which pmm
# gave a seed (pmm's login only)
set -euo pipefail
test -f /etc/pmm-image && echo "ok  built by pmm: $(tr '\n' ' ' < /etc/pmm-image)"
cloud-init status --wait >/dev/null 2>&1 || [ $? -eq 2 ]
cloud-init status | grep -q 'status: done' && echo "ok  cloud-init ran this boot's seed"
systemctl is-active --quiet sshd && echo "ok  sshd is running"
test -s /etc/ssh/ssh_host_ed25519_key && echo "ok  host keys were generated on this boot"
test -s /etc/machine-id && echo "ok  machine-id was generated on this boot"
rpm -q qemu-guest-agent >/dev/null && echo "ok  qemu-guest-agent installed"
[ "$(getenforce)" = Enforcing ] && echo "ok  SELinux is enforcing"
sudo -n -u "${ANFS_PMM_IMAGE_USER:-pmm}" sudo -n true && echo "ok  ${ANFS_PMM_IMAGE_USER:-pmm} has passwordless sudo"
