#!/bin/bash
#
# download_dependencies.sh - Install all required packages (idempotent)
#
# Installs: libvirt, qemu-kvm, genisoimage, curl, gnupg, virtinst, terraform.
# Adds the current user to the libvirt group so virsh works without sudo.
# Runs terraform init to pull provider plugins.
#
# Safe to re-run: skips packages/steps that are already present.

set -euo pipefail

HASHICORP_KEYRING="/usr/share/keyrings/hashicorp-archive-keyring.gpg"
HASHICORP_LIST="/etc/apt/sources.list.d/hashicorp.list"
HASHICORP_URL="https://apt.releases.hashicorp.com"

apt_update() {
  sudo apt-get -o Acquire::Retries=3 -o Acquire::http::No-Cache=true -o Acquire::https::No-Cache=true update
}

apt_install() {
  if ! sudo apt-get install -y "$@"; then
    echo "Retrying package install after apt refresh"
    apt_update
    sudo apt-get install -y --fix-missing "$@"
  fi
}

# ---------------------------------------------------------------------------
# System packages
# ---------------------------------------------------------------------------

echo "=== Ensuring base dependencies ==="
apt_update || apt_update
apt_install genisoimage curl gnupg libvirt-daemon-system libvirt-clients qemu-kvm virtinst

echo ""
echo "Ensuring libvirtd is running"
sudo systemctl enable --now libvirtd

# ---------------------------------------------------------------------------
# Libvirt group membership (avoids polkit/sudo prompts for virsh)
# ---------------------------------------------------------------------------

echo ""
if id -nG "$USER" 2>/dev/null | grep -qw libvirt; then
  echo "User $USER already in libvirt group"
else
  echo "Adding $USER to the libvirt group"
  sudo usermod -aG libvirt "$USER"
  echo "NOTE: Log out and back in (or run 'newgrp libvirt') to use virsh without sudo."
fi

# ---------------------------------------------------------------------------
# Libvirt security: allow Terraform provider to manage VMs
# ---------------------------------------------------------------------------

echo ""
QEMU_CONF="/etc/libvirt/qemu.conf"
if grep -q '^security_driver = "none"' "$QEMU_CONF" 2>/dev/null; then
  echo "Libvirt security_driver already set to none"
else
  echo "Setting libvirt security_driver to none (required for Terraform)"
  sudo sed -i '/^#*security_driver/c\security_driver = "none"' "$QEMU_CONF"
  sudo systemctl restart libvirtd
fi

# ---------------------------------------------------------------------------
# Terraform
# ---------------------------------------------------------------------------

echo ""
if ! command -v terraform >/dev/null 2>&1; then
  echo "=== Installing Terraform ==="
  if [ ! -f "$HASHICORP_KEYRING" ]; then
    curl -fsSL "$HASHICORP_URL/gpg" | sudo gpg --dearmor -o "$HASHICORP_KEYRING"
  fi

  if [ ! -f "$HASHICORP_LIST" ]; then
    echo "deb [signed-by=$HASHICORP_KEYRING] $HASHICORP_URL $(. /etc/os-release && echo "$VERSION_CODENAME") main" \
      | sudo tee "$HASHICORP_LIST" > /dev/null
  fi

  apt_update || apt_update
  apt_install terraform
else
  echo "Terraform already installed: $(terraform version -json 2>/dev/null | python3 -c 'import sys,json;print(json.load(sys.stdin)["terraform_version"])' 2>/dev/null || terraform version | head -1)"
fi

# ---------------------------------------------------------------------------
# Terraform init
# ---------------------------------------------------------------------------

echo ""
echo "=== Running terraform init ==="
terraform init

echo ""
echo "All dependencies installed."
echo ""
echo "Next step: ./deploy_infrastructure.sh"
echo "(It handles bridge creation, libvirt setup, and VM provisioning automatically.)"
