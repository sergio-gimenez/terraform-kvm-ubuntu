#!/bin/bash
#
# delete_infrastructure.sh - Tear down VMs and optionally all supporting infra
#
# Usage:
#   ./delete_infrastructure.sh              # Destroy VMs only (auto-approve)
#   ./delete_infrastructure.sh --confirm    # Prompt before destroying
#   ./delete_infrastructure.sh --full       # Destroy everything: VMs + network + bridge
#
# By default, only Terraform-managed resources are destroyed (VMs, volumes,
# cloud-init disks). The host bridge, libvirt network, and storage pool are
# kept so you can re-deploy quickly.
#
# With --full, everything is removed: libvirt network, storage pool, and the
# host bridge (tf-bridge). This returns the host to its pre-deploy state.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRIDGE_NAME="tf-bridge"
LIBVIRT_URI="qemu:///system"
VIRSH="virsh -c $LIBVIRT_URI"
TF_AUTO_APPROVE="-auto-approve"
FULL_TEARDOWN=false
CONFIG_FILE="./tfvars/config.tfvars"

# Parse libvirt network name from config
LIBVIRT_NETWORK="$(sed -n 's/^libvirt_network_name\s*=\s*"\([^"]*\)".*/\1/p' "$CONFIG_FILE")"
LIBVIRT_NETWORK="${LIBVIRT_NETWORK:-bridged-sna-vlan}"

while [ $# -gt 0 ]; do
  case "$1" in
    --confirm) TF_AUTO_APPROVE=""; shift ;;
    --full) FULL_TEARDOWN=true; shift ;;
    -h|--help)
      echo "Usage: $0 [--confirm] [--full]"
      echo "  --confirm   Prompt before terraform destroy (default: auto-approve)"
      echo "  --full      Also remove libvirt network, storage pool, and host bridge"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

echo "=== Destroying infrastructure ==="
echo ""

# Step 1: Terraform destroy (VMs, volumes, cloud-init disks)
# shellcheck disable=SC2086
terraform destroy -var-file="./tfvars/config.tfvars" $TF_AUTO_APPROVE

if ! $FULL_TEARDOWN; then
  echo ""
  echo "Infrastructure destroyed."
  echo "Bridge and libvirt network are still in place for quick re-deployment."
  echo "To re-deploy:       ./deploy_infrastructure.sh"
  echo "To remove everything: ./delete_infrastructure.sh --full"
  exit 0
fi

echo ""
echo "=== Full teardown ==="

# Step 2: Libvirt network
"$SCRIPT_DIR/network/delete_libvirt_network.sh" "$LIBVIRT_NETWORK"

# Step 3: Storage pool
if $VIRSH pool-info default >/dev/null 2>&1; then
  pool_state="$($VIRSH pool-info default | awk -F: '/State:/ {gsub(/ /, "", $2); print $2}')"
  if [ "$pool_state" = "running" ]; then
    echo "[fix] Stopping libvirt default storage pool"
    $VIRSH pool-destroy default 2>/dev/null || true
  fi
  echo "[fix] Removing libvirt default storage pool definition"
  $VIRSH pool-undefine default 2>/dev/null || true
else
  echo "[ok] Libvirt default storage pool already removed"
fi

# Step 4: Host bridge
if ip link show "$BRIDGE_NAME" >/dev/null 2>&1; then
  echo "[fix] Removing bridge $BRIDGE_NAME"

  if command -v nmcli >/dev/null 2>&1; then
    # NetworkManager: delete the bridge connection (which also removes slave connections)
    nmcli connection delete "$BRIDGE_NAME" 2>/dev/null || true
    # Also clean up any slave connections that reference the bridge
    nmcli -t -f NAME,TYPE connection show 2>/dev/null \
      | grep "bridge-slave" \
      | cut -d: -f1 \
      | while IFS= read -r conn; do
          nmcli connection delete "$conn" 2>/dev/null || true
        done
  elif command -v netplan >/dev/null 2>&1; then
    # Netplan
    sudo rm -f /etc/netplan/99-tf-bridge.yaml
    sudo netplan apply 2>/dev/null || true
  else
    # Raw fallback
    sudo ip link set "$BRIDGE_NAME" down 2>/dev/null || true
    sudo ip link delete "$BRIDGE_NAME" 2>/dev/null || true
  fi

  # Verify
  if ip link show "$BRIDGE_NAME" >/dev/null 2>&1; then
    echo "[warn] Bridge $BRIDGE_NAME still exists — may need manual removal"
  else
    echo "[ok] Bridge $BRIDGE_NAME removed"
  fi
else
  echo "[ok] Bridge $BRIDGE_NAME already removed"
fi

echo ""
echo "Full teardown complete. Host returned to pre-deploy state."
echo "To start fresh: ./deploy_infrastructure.sh"
