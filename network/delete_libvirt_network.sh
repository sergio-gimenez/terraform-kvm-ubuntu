#!/bin/bash

# Define the network name dynamically based on the hostname
NETWORK_NAME="k8s-nodes-network-$HOSTNAME"

# Function to check if the network exists
network_exists() {
    virsh net-info "$NETWORK_NAME" &> /dev/null
}

# Stop the network if it exists and is running
if network_exists; then
    echo "Stopping network: $NETWORK_NAME"
    virsh net-destroy "$NETWORK_NAME"
else
    echo "Network $NETWORK_NAME does not exist."
    exit 1
fi

# Undefine the network, removing its configuration
if network_exists; then
    echo "Undefining network: $NETWORK_NAME"
    virsh net-undefine "$NETWORK_NAME"
else
    echo "Network $NETWORK_NAME already undefined."
fi

echo "Network $NETWORK_NAME has been deleted."
