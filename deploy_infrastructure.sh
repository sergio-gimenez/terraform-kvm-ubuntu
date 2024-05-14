#!/bin/bash

# Automatically set DEVICE based on the hostname of the machine
DEVICE=$(hostname)

echo "Creating the libvirt network in case it is missing"
./network/create_libvirt_network.sh

echo ""
virsh net-list

echo "Deploying the infrastructure for $DEVICE"
terraform apply -var-file="./tfvars/$DEVICE.tfvars"

echo ""
echo "Managing iptables added by libvirt by default"
sudo ./network/manage_iptables.sh
# sudo iptables -L -v && sudo iptables -t nat -L -v

echo ""
virsh list

echo ""
echo "Congratulations, your VM(s) will be accessible soon"
echo "Note: If connectivity between VMs in different nodes is required, don't forget to manage the corresponding routes and iptables rules."
