#!/bin/bash

set -euo pipefail

NETWORK_NAME="${1:-bridged-sna-vlan}"
LIBVIRT_URI="qemu:///system"
VIRSH="virsh -c $LIBVIRT_URI"

network_exists() {
  $VIRSH net-info "$NETWORK_NAME" >/dev/null 2>&1
}

if ! network_exists; then
  echo "Network $NETWORK_NAME does not exist. Nothing to delete."
  exit 0
fi

# Stop the network if it is running
if [ "$($VIRSH net-info "$NETWORK_NAME" | awk '/Active:/ {print $2}')" = "yes" ]; then
  echo "Stopping network: $NETWORK_NAME"
  $VIRSH net-destroy "$NETWORK_NAME"
else
  echo "Network $NETWORK_NAME already stopped."
fi

# Undefine the network
if network_exists; then
  echo "Undefining network: $NETWORK_NAME"
  $VIRSH net-undefine "$NETWORK_NAME"
fi

echo "Network $NETWORK_NAME has been deleted."
