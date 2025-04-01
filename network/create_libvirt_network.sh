#!/bin/bash

# Net 1
#########
# Define the network name based on the hostname
NETWORK_NAME="k8s-nodes-network-$HOSTNAME"

# Define the network configuration (assumes XML file is named according to the network)
virsh net-define ./network/libvirt_network_files/$NETWORK_NAME.xml

# Start the network
virsh net-start $NETWORK_NAME

# Set the network to autostart
virsh net-autostart $NETWORK_NAME

echo "Network $NETWORK_NAME has been started, defined, and set to autostart."

# Net 2 (for ARP broadcast, needed for the HA)
#########
# Define the network name based on the hostname
NETWORK_2_NAME="bridged-vlan-47-network"

# Define the network configuration (assumes XML file is named according to the network)
virsh net-define ./network/libvirt_network_files/$NETWORK_2_NAME.xml

# Start the network
virsh net-start $NETWORK_2_NAME

# Set the network to autostart
virsh net-autostart $NETWORK_2_NAME

echo "Network $NETWORK_2_NAME has been started, defined, and set to autostart."
