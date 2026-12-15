#!/bin/bash
# debian-13: the guest agent (for pmm show's addresses); the cloud image has the rest
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q qemu-guest-agent curl ca-certificates
systemctl enable qemu-guest-agent || true
