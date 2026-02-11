#!/bin/bash
#
# deploy_infrastructure.sh - Full end-to-end VM deployment (idempotent)
#
# This is the single entry point. It handles everything automatically:
#   1. Ensures user is in the libvirt group
#   2. Creates the host bridge (auto-detects NIC and networking backend)
#   3. Cleans up stale netplan configs from previous attempts
#   4. Creates/starts the libvirt network and storage pool
#   5. Runs terraform apply to provision VMs
#
# Usage:
#   ./deploy_infrastructure.sh              # Auto-approve terraform
#   ./deploy_infrastructure.sh --confirm    # Prompt before terraform apply
#
# Safe to re-run at any time. Every step checks current state first.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRIDGE_NAME="tf-bridge"
LIBVIRT_URI="qemu:///system"
VIRSH="virsh -c $LIBVIRT_URI"
TF_AUTO_APPROVE="-auto-approve"
CONFIG_FILE="./tfvars/config.tfvars"

# Parse libvirt network name from config
LIBVIRT_NETWORK="$(sed -n 's/^libvirt_network_name\s*=\s*"\([^"]*\)".*/\1/p' "$CONFIG_FILE")"
LIBVIRT_NETWORK="${LIBVIRT_NETWORK:-bridged-sna-vlan}"

# Save original args for potential re-exec via sg
ORIG_ARGS=("$@")

# Parse args
while [ $# -gt 0 ]; do
  case "$1" in
    --confirm) TF_AUTO_APPROVE=""; shift ;;
    -h|--help)
      echo "Usage: $0 [--confirm]"
      echo "  --confirm   Prompt before terraform apply (default: auto-approve)"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

# ---------------------------------------------------------------------------
# Step 1: Libvirt group membership
# ---------------------------------------------------------------------------

ensure_libvirt_group() {
  if id -nG "$USER" 2>/dev/null | grep -qw libvirt; then
    echo "[ok] User $USER is in the libvirt group"
    return 0
  fi

  echo "[fix] Adding $USER to the libvirt group"
  sudo usermod -aG libvirt "$USER"

  # Re-exec this script under the new group so virsh/terraform work
  # without requiring the user to log out and back in
  echo "[fix] Re-executing under new group membership"
  exec sg libvirt -c "\"$0\" ${ORIG_ARGS[*]:-}"
}

# ---------------------------------------------------------------------------
# Step 2: Clean up stale configs from previous attempts
# ---------------------------------------------------------------------------

cleanup_stale() {
  # Remove orphan netplan file (from when setup_bridge.sh used netplan on
  # a system that doesn't have netplan installed)
  if [ -f /etc/netplan/99-tf-bridge.yaml ]; then
    if ! command -v netplan >/dev/null 2>&1; then
      echo "[fix] Removing stale /etc/netplan/99-tf-bridge.yaml (netplan not installed)"
      sudo rm -f /etc/netplan/99-tf-bridge.yaml
    fi
  fi
}

# ---------------------------------------------------------------------------
# Step 3: Host bridge
# ---------------------------------------------------------------------------

ensure_bridge() {
  if ip link show "$BRIDGE_NAME" >/dev/null 2>&1 \
     && ip -4 addr show "$BRIDGE_NAME" 2>/dev/null | grep -q 'inet '; then
    echo "[ok] Bridge $BRIDGE_NAME is up"
    return 0
  fi

  echo "[fix] Creating bridge $BRIDGE_NAME"
  "$SCRIPT_DIR/setup_bridge.sh" --auto
}

# ---------------------------------------------------------------------------
# Step 4: Libvirt network
# ---------------------------------------------------------------------------

ensure_libvirt_network() {
  "$SCRIPT_DIR/network/create_libvirt_network.sh" "$LIBVIRT_NETWORK" "$BRIDGE_NAME"
}

# ---------------------------------------------------------------------------
# Step 5: Default storage pool
# ---------------------------------------------------------------------------

ensure_default_pool() {
  if ! $VIRSH pool-info default >/dev/null 2>&1; then
    echo "[fix] Creating libvirt default storage pool"
    sudo mkdir -p /var/lib/libvirt/images
    $VIRSH pool-define-as default dir - - - - /var/lib/libvirt/images 2>/dev/null \
      || sudo $VIRSH pool-define-as default dir - - - - /var/lib/libvirt/images
  else
    echo "[ok] Libvirt default storage pool already defined"
  fi

  local pool_state
  pool_state="$($VIRSH pool-info default | awk -F: '/State:/ {gsub(/ /, "", $2); print $2}')"
  if [ "$pool_state" != "running" ]; then
    echo "[fix] Starting libvirt default storage pool"
    $VIRSH pool-start default 2>/dev/null \
      || sudo $VIRSH pool-start default
  else
    echo "[ok] Libvirt default storage pool already active"
  fi

  local pool_autostart
  pool_autostart="$($VIRSH pool-info default | awk '/Autostart:/ {print $2}')"
  if [ "$pool_autostart" != "yes" ]; then
    echo "[fix] Enabling autostart for default storage pool"
    $VIRSH pool-autostart default 2>/dev/null \
      || sudo $VIRSH pool-autostart default
  else
    echo "[ok] Libvirt default storage pool autostart already enabled"
  fi
}

# ---------------------------------------------------------------------------
# Step 6: Reconcile orphan domains
# ---------------------------------------------------------------------------

# If a previous terraform apply partially succeeded (created a domain in
# libvirt but crashed before writing state), the domain exists in libvirt but
# not in terraform state. Terraform will then fail with "domain already exists".
# Fix: undefine any domain that terraform wants to create but can't.
reconcile_orphan_domains() {
  local config_file="./tfvars/config.tfvars"
  local names
  names="$(grep '^vm_names' "$config_file" | sed 's/.*\[//;s/\].*//;s/"//g;s/,/ /g')" || true

  for name in $names; do
    # Check if domain exists in libvirt
    if $VIRSH dominfo "$name" >/dev/null 2>&1; then
      # Check if terraform knows about it
      if ! terraform state show "libvirt_domain.vm" >/dev/null 2>&1 && \
         ! terraform state list 2>/dev/null | grep -q "libvirt_domain.vm"; then
        echo "[fix] Removing orphan domain '$name' (exists in libvirt but not in terraform state)"
        $VIRSH destroy "$name" 2>/dev/null || true
        $VIRSH undefine "$name" 2>/dev/null || true
      fi
    fi
  done
}

# ---------------------------------------------------------------------------
# Step 7: Terraform
# ---------------------------------------------------------------------------

run_terraform() {
  echo ""
  echo "=== Deploying VMs ==="
  echo ""
  # shellcheck disable=SC2086
  terraform apply -var-file="./tfvars/config.tfvars" $TF_AUTO_APPROVE
}

# ---------------------------------------------------------------------------
# Step 8: Show results
# ---------------------------------------------------------------------------

show_vms() {
  echo ""
  echo "=== Running VMs ==="
  $VIRSH list
  echo ""

  echo "Checking for VM IPs (may take up to 60s for DHCP)..."
  local config_file="./tfvars/config.tfvars"
  local names
  names="$(grep '^vm_names' "$config_file" | sed 's/.*\[//;s/\].*//;s/"//g;s/,/ /g')" || true

  # Resolve a VM's IP: try guest agent first, then domifaddr, then ARP fallback.
  # Guest agent is the most reliable for bridged networks (requires qemu-guest-agent).
  # domifaddr only works with NAT networks or guest agent.
  # ARP lookup is the last resort for bridged networks without guest agent.
  resolve_vm_ip() {
    local name="$1"
    local ip

    # Method 1: QEMU guest agent (most reliable for bridged networks)
    ip="$($VIRSH domifaddr "$name" --source agent 2>/dev/null \
         | awk '/ipv4/ && !/127\.0\.0\.1/ {split($4,a,"/"); print a[1]; exit}')" || true
    if [ -n "$ip" ]; then echo "$ip"; return 0; fi

    # Method 2: domifaddr lease (works with NAT / libvirt DHCP)
    ip="$($VIRSH domifaddr "$name" 2>/dev/null \
         | awk '/ipv4/ {split($4,a,"/"); print a[1]}')" || true
    if [ -n "$ip" ]; then echo "$ip"; return 0; fi

    # Method 3: ARP lookup by MAC (works with bridged networks without guest agent)
    local mac
    mac="$($VIRSH domiflist "$name" 2>/dev/null \
         | awk '/virtio|rtl|e1000/ {print $5}')" || true
    if [ -z "$mac" ]; then return 1; fi

    # Ping the broadcast address to populate ARP cache, then search
    local bcast
    bcast="$(ip -4 addr show "$BRIDGE_NAME" 2>/dev/null \
           | awk '/brd/ {print $4}' | head -1)" || true
    if [ -n "$bcast" ]; then
      ping -c2 -W1 -b "$bcast" >/dev/null 2>&1 || true
    fi
    ip="$(ip neigh show dev "$BRIDGE_NAME" 2>/dev/null \
         | grep -i "$mac" | awk '{print $1}' | head -1)" || true
    if [ -n "$ip" ]; then echo "$ip"; return 0; fi

    return 1
  }

  local found_any=false
  for attempt in $(seq 1 12); do
    for name in $names; do
      local ip
      ip="$(resolve_vm_ip "$name")" || true
      if [ -n "$ip" ]; then
        echo "  $name -> $ip"
        found_any=true
      fi
    done
    if $found_any; then break; fi
    sleep 5
  done

  if ! $found_any; then
    echo "  (no IPs detected yet - VMs may still be booting)"
    echo "  Try:  ip neigh show dev $BRIDGE_NAME"
  fi

  echo ""
  echo "Done. SSH into your VMs with:"
  # Parse usernames from the vm_users block in config.tfvars
  local usernames
  usernames="$(sed -n '/^vm_users/,/^\]/{ s/.*name\s*=\s*"\([^"]*\)".*/\1/p }' "$config_file")" || true
  if [ -n "$usernames" ]; then
    while IFS= read -r uname; do
      echo "  ssh ${uname}@<ip>"
    done <<< "$usernames"
  else
    echo "  ssh <user>@<ip>"
  fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

echo "=== Pre-flight checks ==="
echo ""

ensure_libvirt_group
cleanup_stale
ensure_bridge

echo ""
ensure_libvirt_network

echo ""
ensure_default_pool

echo ""
$VIRSH net-list

echo ""
reconcile_orphan_domains

run_terraform
show_vms
