#!/bin/bash
# fedora-44: the guest agent (for pmm show's addresses); the cloud image has the rest
set -euo pipefail
dnf install -y -q qemu-guest-agent curl ca-certificates
systemctl enable qemu-guest-agent || true
