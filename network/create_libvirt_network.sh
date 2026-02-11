#!/bin/bash

set -euo pipefail

NETWORK_NAME="${1:-bridged-sna-vlan}"
BRIDGE_NAME="${2:-tf-bridge}"
LIBVIRT_URI="qemu:///system"
VIRSH="virsh -c $LIBVIRT_URI"

if ! $VIRSH net-info "$NETWORK_NAME" >/dev/null 2>&1; then
  echo "Defining libvirt network: $NETWORK_NAME (bridge: $BRIDGE_NAME)"
  # Generate XML on the fly — no static file needed
  $VIRSH net-define /dev/stdin <<EOF
<network>
  <name>$NETWORK_NAME</name>
  <forward mode='bridge'/>
  <bridge name='$BRIDGE_NAME'/>
</network>
EOF
else
  echo "Libvirt network already defined: $NETWORK_NAME"
fi

if [ "$( $VIRSH net-info "$NETWORK_NAME" | awk '/Active:/ {print $2}')" != "yes" ]; then
  echo "Starting libvirt network: $NETWORK_NAME"
  $VIRSH net-start "$NETWORK_NAME"
else
  echo "Libvirt network already active: $NETWORK_NAME"
fi

if [ "$( $VIRSH net-info "$NETWORK_NAME" | awk '/Autostart:/ {print $2}')" != "yes" ]; then
  echo "Enabling autostart for network: $NETWORK_NAME"
  $VIRSH net-autostart "$NETWORK_NAME"
else
  echo "Libvirt network autostart already enabled: $NETWORK_NAME"
fi

echo "Network $NETWORK_NAME is ready."
