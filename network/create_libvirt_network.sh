#!/bin/bash

# Net 1
#########
# Define the network name based on the hostname
NETWORK_NAME="bridged-sna-vlan"

# Define the network configuration (assumes XML file is named according to the network)
virsh net-define ./network/libvirt_network_files/$NETWORK_NAME.xml

# Start the network
virsh net-start $NETWORK_NAME

# Set the network to autostart
virsh net-autostart $NETWORK_NAME

echo "Network $NETWORK_NAME has been started, defined, and set to autostart."
